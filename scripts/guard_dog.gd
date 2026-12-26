extends Node3D
# A guard dog. It walks at its handler's heel, and it smells and hears a
# stranger however dark it is and whatever he is wearing, though not through a
# wall. It growls first: there is a moment to back away. Something thrown draws
# it off, and a round close by sends it running.

const Earshot = preload("res://scripts/noise.gd")
const NavGrid = preload("res://scripts/nav_grid.gd")
const MeshKit = preload("res://scripts/mesh_kit.gd")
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

enum Mood { HEEL, GROWL, BARK, LURED, GONE }

var handler: Node3D
var player: CharacterBody3D
var mood := Mood.HEEL
var clock := 0.0
var lost := 0.0
var route: Array = []
var lure_at := Vector3.ZERO
var phase := 0.0
var age := 0.0
var body: Node3D
var head: Node3D
var tail: Node3D
var legs: Array[Node3D] = []
var word: Label3D
var word_left := 0.0

# One dog to a site, with a man who walks a round. None on the first job, where
# the player is still learning what a guard sees.
static func bring(mission: Node) -> Node3D:
	if str(mission.get("operation_id")) in ["unexpected_guest", "night_visit"]:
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
	age += delta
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

func coat(tint: Color) -> StandardMaterial3D:
	var material := Kinds.standard()
	material.albedo_color = tint
	material.roughness = 0.95
	return material

func part(parent: Node3D, mesh: Mesh, material: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.position = at
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)
	return piece

func joint(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node

static func taper(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	return mesh

static func ball(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 6
	return mesh

# A shepherd dog, lofted: tan with a black saddle and mask. It looks along -z.
func build() -> void:
	var tan := coat(Color(0.33, 0.21, 0.11))
	var black := coat(Color(0.055, 0.045, 0.04))
	body = joint(self, Vector3.ZERO)
	part(body, MeshKit.loft([[-0.40, 0.075, 0.44, 0.64, 0.07], [-0.30, 0.140, 0.33, 0.70, 0.12], [-0.08, 0.130, 0.37, 0.68, 0.11],
		[0.16, 0.100, 0.43, 0.65, 0.09], [0.32, 0.115, 0.38, 0.63, 0.10], [0.42, 0.060, 0.46, 0.58, 0.05]]), tan)
	part(body, MeshKit.loft([[-0.33, 0.080, 0.60, 0.72, 0.06], [-0.10, 0.128, 0.54, 0.70, 0.09], [0.18, 0.105, 0.55, 0.668, 0.08], [0.36, 0.070, 0.54, 0.645, 0.05]]), black)
	# Shoulders and haunches, so the legs grow out of it.
	for side in [-1.0, 1.0]:
		var shoulder := part(body, ball(0.085), tan, Vector3(side * 0.075, 0.49, -0.25))
		shoulder.scale = Vector3(0.75, 1.35, 1.0)
		var haunch := part(body, ball(0.105), tan, Vector3(side * 0.062, 0.52, 0.27))
		haunch.scale = Vector3(0.72, 1.25, 1.15)
	var chest := part(body, ball(0.11), tan, Vector3(0, 0.52, -0.33))
	chest.scale = Vector3(1.05, 1.35, 0.85)
	var neck := joint(body, Vector3(0, 0.60, -0.30))
	neck.rotation.x = 0.75
	part(neck, MeshKit.loft([[-0.27, 0.060, -0.062, 0.062, 0.055], [-0.12, 0.070, -0.075, 0.080, 0.065], [0.02, 0.095, -0.11, 0.095, 0.085]]), tan)
	head = joint(body, Vector3(0, 0.80, -0.46))
	part(head, MeshKit.loft([[-0.12, 0.062, -0.058, 0.062, 0.050], [-0.02, 0.088, -0.075, 0.085, 0.072], [0.07, 0.065, -0.06, 0.065, 0.055]]), tan)
	part(head, MeshKit.loft([[-0.27, 0.030, -0.055, -0.008, 0.020], [-0.20, 0.038, -0.062, 0.006, 0.026], [-0.11, 0.050, -0.066, 0.022, 0.034]]), black)
	part(head, ball(0.022), black, Vector3(0, -0.010, -0.275))
	var skull := part(head, ball(0.078), tan, Vector3(0, 0.008, 0.015))
	skull.scale = Vector3(1.08, 1.02, 1.15)
	for side in [-1.0, 1.0]:
		var ear := part(head, taper(0.002, 0.040, 0.115), black, Vector3(side * 0.055, 0.125, 0.0))
		ear.rotation.z = -side * 0.22
		ear.scale.z = 0.45
		part(head, ball(0.011), black, Vector3(side * 0.052, 0.028, -0.098))
	tail = joint(body, Vector3(0, 0.58, 0.40))
	part(tail, MeshKit.loft([[0.0, 0.040, -0.040, 0.040, 0.035], [0.17, 0.045, -0.085, 0.000, 0.040], [0.36, 0.012, -0.175, -0.145, 0.012]]), black)
	for spot in [Vector3(-0.095, 0.47, -0.26), Vector3(0.095, 0.47, -0.26), Vector3(-0.095, 0.48, 0.28), Vector3(0.095, 0.48, 0.28)]:
		var hip := joint(self, spot)
		var rear: bool = spot.z > 0.0
		var upper := part(hip, taper(0.066 if rear else 0.055, 0.036, 0.25), tan, Vector3(0, -0.11, 0.025 if rear else 0.0))
		upper.rotation.x = -0.28 if rear else 0.0
		var lower := part(hip, taper(0.035, 0.028, 0.24), tan, Vector3(0, -0.33, 0.035 if rear else 0.0))
		lower.rotation.x = 0.18 if rear else 0.0
		var paw := part(hip, ball(0.044), tan, Vector3(0, -0.447, -0.015))
		paw.scale = Vector3(1.0, 0.65, 1.35)
		legs.append(hip)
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
	phase += delta * pace * 6.5
	var swing := 0.55 * minf(1.0, pace / WALK)
	# Diagonal pairs move together.
	for i in legs.size():
		legs[i].rotation.x = sin(phase + (0.0 if i in [0, 3] else PI)) * swing
	var tense := mood in [Mood.GROWL, Mood.BARK]
	# Head low and tail stiff when it has found something; a hop with each bark.
	head.position.y = 0.72 if tense else 0.80
	head.rotation.x = 0.12 if tense else 0.0
	tail.rotation.y = 0.0 if tense else sin(age * 5.0) * 0.35
	tail.rotation.x = -0.35 if tense else 0.0
	body.position.y = absf(sin(age * 14.0)) * 0.035 if mood == Mood.BARK and word_left > 0.5 else 0.0
