extends Node3D
# A guard dog. It walks at its handler's heel, and it smells and hears a
# stranger however dark it is and whatever he is wearing, though not through a
# wall. It growls first: there is a moment to back away. Something thrown draws
# it off, and a round close by sends it running.

const Earshot = preload("res://scripts/noise.gd")
const NavGrid = preload("res://scripts/nav_grid.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

# How near is too near: standing or creeping, walking, running.
const SCENT := 4.5
const HEARD_WALKING := 6.5
const HEARD_RUNNING := 10.0
# The growl before the bark.
const WARNING := 2.0
const BARK_EVERY := 2.2
const BARK_CARRY := 14.0
const SNIFF := 9.0
const LURE_REACH := 11.0
const HEEL := 1.1
const WALK := 1.7
const TROT := 3.6
# The figure is Quaternius' CC0 husky (assets/animals), worn in a shepherd's coat.
const MODEL := "res://assets/animals/dog.glb"
const MODEL_SCALE := 0.29
const COAT := {"Material": Color(0.075, 0.06, 0.05), "Material.001": Color(0.42, 0.27, 0.13),
	"Material.002": Color(0.03, 0.025, 0.02), "Material.003": Color(0.5, 0.36, 0.2), "Material.006": Color(0.10, 0.07, 0.05)}
# Where in the "Attack" clip it is crouched with its head low: the growl.
const CROUCH := 0.45

enum Mood { HEEL, GROWL, BARK, LURED, GONE }

var handler: Node3D
var player: CharacterBody3D
var mood := Mood.HEEL
var clock := 0.0
var lost := 0.0
var route: Array = []
var lure_at := Vector3.ZERO
var player_of_clips: AnimationPlayer
var lunge := 0.0
var word: Label3D
var word_left := 0.0

# One dog to a site, with a man who walks a round. None on the first job, where
# the player is still learning what a guard sees.
static func bring(mission: Node) -> Node3D:
	if str(mission.get("operation_id")) in ["the_collection", "the_errand", "unexpected_guest", "night_visit"]:
		return null
	var walkers: Array = mission.call("security_roster").filter(func(man: Node) -> bool:
		return man.get("kind") == "patrol" and not man.has_meta("reinforcement") and (man.get("patrol_points") as Array).size() >= 2)
	if walkers.is_empty():
		return null
	walkers.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	var dog: Node3D = load("res://scripts/guard_dog.gd").new()
	dog.name = "GuardDog"
	dog.set("handler", walkers[walkers.size() * 3 / 4])
	var level := mission.get_parent()
	dog.set("player", level.get_node("Agent"))
	level.add_child(dog)
	dog.global_position = (dog.get("handler") as Node3D).global_position
	return dog

func _ready() -> void:
	add_to_group("guard_dogs")
	build()

static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func handler_up() -> bool:
	return is_instance_valid(handler) and int(handler.get("health")) > 0

# The middle of it, for a bullet to find.
func middle() -> Vector3:
	return global_position + Vector3(0, 0.55, 0)

func smells() -> bool:
	if int(player.get("health")) <= 0 or not bool(player.get("field_mode")) or bool(player.call("in_public_zone")):
		return false
	var at := player.global_position
	if absf(at.y - global_position.y) > 1.6:
		return false
	var pace := Vector2(player.velocity.x, player.velocity.z).length()
	var reach := SCENT
	if pace > 0.5 and not bool(player.get("crouched")):
		reach = HEARD_RUNNING if pace > float(player.get("WALK_SPEED")) + 0.4 else HEARD_WALKING
	if flat(at, global_position) > reach:
		return false
	var query := PhysicsRayQueryParameters3D.create(middle(), at + Vector3(0, 0.6, 0))
	var past: Array[RID] = [player.get_rid()]
	if is_instance_valid(handler):
		past.append((handler as CollisionObject3D).get_rid())
	query.exclude = past
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _physics_process(delta: float) -> void:
	if is_instance_valid(player) and bool(player.get("controls_enabled")):
		step(delta)

func step(delta: float) -> void:
	word_left = maxf(0.0, word_left - delta)
	word.visible = word_left > 0.0
	var pace := 0.0
	match mood:
		Mood.GONE:
			clock += delta
			pace = walk_route(TROT, delta)
			if clock > 5.0:
				hide()
				set_physics_process(false)
		Mood.LURED:
			pace = walk_route(TROT, delta)
			if route.is_empty():
				clock += delta
				if clock >= SNIFF:
					mood = Mood.HEEL
			# Nose in the thing: he must all but tread on it.
			if flat(player.global_position, global_position) < 1.2 and smells():
				growl()
		Mood.HEEL:
			pace = heel(delta)
			if smells():
				growl()
		Mood.GROWL:
			face(player.global_position)
			if smells():
				lost = 0.0
				clock += delta
				if clock >= WARNING:
					mood = Mood.BARK
					bark()
			else:
				lost += delta
				if lost > 1.0:
					mood = Mood.HEEL
		Mood.BARK:
			face(player.global_position)
			if smells():
				lost = 0.0
				clock += delta
				if clock >= BARK_EVERY:
					bark()
			else:
				lost += delta
				if lost > 3.0:
					mood = Mood.HEEL
	animate(delta, pace)

func heel(delta: float) -> float:
	if not is_instance_valid(handler):
		return 0.0
	var away := flat(handler.global_position, global_position)
	if away <= HEEL:
		route.clear()
		return 0.0
	if route.is_empty() or (route.back() as Vector3).distance_to(handler.global_position) > 1.0:
		route = way_to(handler.global_position)
	return walk_route(TROT if away > 3.0 else WALK, delta)

func way_to(point: Vector3) -> Array:
	return NavGrid.for_level(get_parent()).call("way", global_position, point)

func walk_route(speed: float, delta: float) -> float:
	while not route.is_empty() and flat(route[0], global_position) < 0.15:
		route.pop_front()
	if route.is_empty():
		return 0.0
	var next: Vector3 = route[0]
	var towards := Vector3(next.x - global_position.x, 0.0, next.z - global_position.z)
	global_position += towards.normalized() * minf(speed * delta, towards.length())
	face(next)
	return speed

func face(point: Vector3) -> void:
	var towards := point - global_position
	if Vector2(towards.x, towards.z).length() > 0.05:
		rotation.y = atan2(-towards.x, -towards.z)

func say(text: String, seconds: float) -> void:
	word.text = text
	word_left = seconds
	word.visible = true

func sound(key: String) -> void:
	player.call("play_cue", key, clampf(1.2 - flat(player.global_position, global_position) / 18.0, 0.2, 1.0))

func growl() -> void:
	mood = Mood.GROWL
	clock = 0.0
	lost = 0.0
	route.clear()
	say("Grrrr...", WARNING)
	sound("growl")

# Heard all round; the handler is pointed straight at what it has found.
func bark() -> void:
	clock = 0.0
	lunge = player_of_clips.get_animation("Attack").length
	say("WOOF! WOOF!", 1.4)
	sound("bark")
	Earshot.emit(get_parent(), global_position, BARK_CARRY)
	if handler_up() and bool(handler.call("hear_noise", player.global_position)):
		handler.call("say", "What is it, boy?", 2.0)

# Something thrown has landed: it has to go and see.
func lure(at: Vector3) -> bool:
	if mood == Mood.GONE or flat(at, global_position) > LURE_REACH:
		return false
	mood = Mood.LURED
	clock = 0.0
	lure_at = at
	route = way_to(at)
	say("*sniff sniff*", 2.0)
	return true

func scare(from: Vector3) -> void:
	if mood == Mood.GONE:
		return
	mood = Mood.GONE
	clock = 0.0
	var away := global_position - from
	away.y = 0.0
	route = way_to(global_position + away.normalized() * 14.0)
	say("YIPE!", 1.6)
	sound("bark")

# --- The figure ---------------------------------------------------------------

# The clips leave out the bones they do not move, and a bone left out keeps the
# last clip's pose (the rig's feet hang loose, so it shows). Each clip is given
# the rest pose for those.
static func key_every_bone(clips: AnimationPlayer, skeleton: Skeleton3D) -> void:
	var moved := {}
	for title in clips.get_animation_list():
		var clip := clips.get_animation(title)
		for t in clip.get_track_count():
			moved[[clip.track_get_path(t), clip.track_get_type(t)]] = true
	for title in clips.get_animation_list():
		var clip := clips.get_animation(title)
		for key: Array in moved:
			if clip.find_track(key[0], key[1]) >= 0:
				continue
			var rest := skeleton.get_bone_rest(skeleton.find_bone((key[0] as NodePath).get_concatenated_subnames()))
			var track := clip.add_track(key[1])
			clip.track_set_path(track, key[0])
			match key[1]:
				Animation.TYPE_POSITION_3D:
					clip.position_track_insert_key(track, 0.0, rest.origin)
				Animation.TYPE_ROTATION_3D:
					clip.rotation_track_insert_key(track, 0.0, rest.basis.get_rotation_quaternion())
				Animation.TYPE_SCALE_3D:
					clip.scale_track_insert_key(track, 0.0, rest.basis.get_scale())
		if title != "Attack":
			clip.loop_mode = Animation.LOOP_LINEAR

func build() -> void:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(MODEL, state) != OK:
		push_error("Cannot read " + MODEL)
		return
	var figure: Node3D = document.generate_scene(state)
	figure.name = "Figure"
	# It looks along -z; the model was made looking the other way.
	figure.rotation.y = PI
	figure.scale = Vector3.ONE * MODEL_SCALE
	add_child(figure)
	for piece: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in piece.mesh.get_surface_count():
			var was := piece.mesh.surface_get_material(i)
			var material := Kinds.standard()
			material.albedo_color = COAT.get(was.resource_name, COAT["Material"])
			material.roughness = 0.95
			piece.set_surface_override_material(i, material)
	player_of_clips = figure.find_children("*", "AnimationPlayer", true, false)[0]
	key_every_bone(player_of_clips, figure.find_children("*", "Skeleton3D", true, false)[0])
	player_of_clips.play("Idle")
	word = Label3D.new()
	word.position = Vector3(0, 1.25, 0)
	word.font_size = 34
	word.pixel_size = 0.0034
	word.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	word.modulate = Color(1.0, 0.72, 0.28)
	word.outline_size = 8
	word.visible = false
	add_child(word)

func animate(delta: float, pace: float) -> void:
	lunge = maxf(0.0, lunge - delta)
	var clip := "Idle"
	var speed := 1.0
	if pace > WALK + 0.1:
		clip = "Gallop"
		speed = pace / 3.0
	elif pace > 0.0:
		clip = "Walk"
		speed = pace
	elif mood == Mood.GROWL or mood == Mood.BARK:
		clip = "Attack"
	elif mood == Mood.LURED:
		clip = "Eating"
	if player_of_clips.current_animation != clip:
		player_of_clips.play(clip, 0.2)
	player_of_clips.speed_scale = speed
	# Crouched while it growls; a lunge through the whole clip with each bark.
	if clip == "Attack":
		var length := player_of_clips.get_animation(clip).length
		player_of_clips.seek(fposmod(CROUCH + length - lunge, length) if lunge > 0.0 else CROUCH, true)
