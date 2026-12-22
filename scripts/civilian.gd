extends StaticBody3D
const SceneGroups = preload("res://scripts/scene_groups.gd")
# Unarmed bystander. Watches the agent, panics at a drawn weapon or gunfire and,
# after a short hesitation, raises the alarm. Never counts as field security.

const VisualRig = preload("res://scripts/character_visual.gd")
const HitZones = preload("res://scripts/hit_zones.gd")
const AIM_RANGE := 6.0
const HEARING_RANGE := 14.0
const NOTICE_RANGE := 3.2
# A briefly raised weapon can be lowered before anyone reacts.
const AIM_GRACE := 0.8
const ALARM_DELAY := 1.2
const EYE_HEIGHT := 1.5

enum Mood { CALM, PANIC, ALARMED }
# Someone with a gun on them runs, shouting, away from it rather than standing with their hands up.
const RUN_SPEED := 4.4
const FLEE_LEASH := 24.0
const TURN_RATE := 9.0
const SCREAM_EVERY := Vector2(1.5, 2.6)
const SCREAMS := ["AAAH!", "Help!", "He's got a gun!", "Don't shoot!", "Call security!", "Somebody help!"]
# Bearings tried in turn: straight away from the threat, then fanning out either side.
const STEER_ANGLES := [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3]

var uniform := Color(0.20, 0.09, 0.11)
var trousers := Color(0.07, 0.07, 0.08)
var look := "clerk"
var greeting := "Good evening."
var home_yaw := 0.0
var mood: Mood = Mood.CALM
var aim_seen := 0.0
var alarm_remaining := 0.0
var heard_shots := 0
# Unarmed and unprotected: a body shot or a limb shot or two puts one down, a head shot at once.
var health := 2
# The fire path reads this on anything it can zone-hit; a bystander wears no plate.
var armored := false
# Set once a guard or another civilian has seen the body.
var found := false
var fleeing := false
var flee_side := 1.0
var scream_clock := 0.0
# Shared by every civilian: when the last cry started, in milliseconds.
static var last_cry := -1000000
const CRY_GAP := 750
var player: CharacterBody3D
var mission: Node
var body: VisualRig
var speech: Label3D

func _ready() -> void:
	add_to_group("civilians")
	player = get_parent().get_node("Agent") as CharacterBody3D
	mission = get_parent().get_node("Mission")
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.8
	collider.shape = shape
	collider.position.y = 0.9
	add_child(collider)
	body = VisualRig.new()
	body.look = look
	body.armed = false
	add_child(body)
	body.merge_parts = true
	body.build(uniform, trousers)
	body.rotation.y = home_yaw
	speech = Label3D.new()
	speech.position.y = 2.05
	speech.font_size = 36
	speech.pixel_size = 0.004
	speech.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	speech.modulate = Color(0.86, 0.92, 0.91)
	add_child(speech)

func _physics_process(delta: float) -> void:
	if health <= 0:
		# The fall runs on its own clock: without it the body stays as it stood.
		body.advance_collapse(delta)
		return
	if not bool(player.get("controls_enabled")):
		return
	var combat: Node = player.get("combat")
	var shots := int(combat.get("shots_fired")) if is_instance_valid(combat) else 0
	if shots > heard_shots:
		heard_shots = shots
		if global_position.distance_to(player.global_position) <= HEARING_RANGE:
			panic()
	if mood == Mood.CALM:
		spot_body()
	flee(delta)
	advance(delta, bool(player.get("aiming")) and sees_agent(AIM_RANGE))

# Time-stepped reaction, separate from perception so it can be tested.
func advance(delta: float, threatened: bool) -> void:
	if mood == Mood.CALM:
		aim_seen = aim_seen + delta if threatened else 0.0
		if aim_seen >= AIM_GRACE:
			panic()
	elif mood == Mood.PANIC:
		alarm_remaining -= delta
		if alarm_remaining <= 0.0:
			mood = Mood.ALARMED
			speech.text = "SECURITY!"
			mission.call("raise_external_alarm", global_position, "AGENT / A civilian raised the alarm.")
	pose(delta)

func panic() -> void:
	if mood != Mood.CALM:
		return
	mood = Mood.PANIC
	alarm_remaining = ALARM_DELAY
	speech.modulate = Color(1.0, 0.64, 0.24)
	flee_side = 1.0 if String(name).hash() % 2 == 0 else -1.0
	scream()

# A shout above their head and, if the agent is close enough to hear it, the sound.
func scream() -> void:
	scream_clock = randf_range(SCREAM_EVERY.x, SCREAM_EVERY.y)
	speech.text = SCREAMS[randi() % SCREAMS.size()] if mood != Mood.ALARMED or randf() < 0.5 else "SECURITY!"
	var audio: Variant = player.get("event_audio") if is_instance_valid(player) else null
	if audio != null and is_instance_valid(audio):
		var reach := global_position.distance_to(player.global_position)
		var loudness := clampf(1.15 - reach / 40.0, 0.0, 1.0)
		if loudness > 0.05 and Time.get_ticks_msec() - last_cry >= CRY_GAP:
			last_cry = Time.get_ticks_msec()
			audio.call("cue", "scream%d" % (absi(String(name).hash()) % 2), loudness, 0.08)

# The bearing to run on, or ZERO when every way is blocked. `blocked` takes a unit
# bearing and says whether a step that way would hit something or leave the floor.
static func steer(away: Vector3, side: float, blocked: Callable) -> Vector3:
	var flat := Vector3(away.x, 0.0, away.z)
	if flat.length() < 0.01:
		flat = Vector3(0.0, 0.0, -1.0)
	flat = flat.normalized()
	for angle in STEER_ANGLES:
		var bearing := flat.rotated(Vector3.UP, float(angle) * side)
		if not bool(blocked.call(bearing)):
			return bearing
	return Vector3.ZERO

func bearing_blocked(bearing: Vector3, step: float) -> bool:
	# Tested from a hand's width up, so the floor under the feet is not a wall.
	if test_move(global_transform.translated(Vector3.UP * 0.08), bearing * step):
		return true
	# No floor a couple of paces on: a quay edge, a stairwell.
	var ahead := global_position + bearing * (step * 4.0 + 0.4)
	var query := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * 0.8, ahead + Vector3.DOWN * 1.2)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func flee(delta: float) -> void:
	fleeing = false
	if mood == Mood.CALM:
		return
	var away := global_position - player.global_position
	away.y = 0.0
	if away.length() > FLEE_LEASH:
		return
	var step := RUN_SPEED * delta
	var bearing := steer(away, flee_side, func(b: Vector3) -> bool: return bearing_blocked(b, step))
	if bearing == Vector3.ZERO:
		return
	global_position += bearing * step
	fleeing = true
	body.rotation.y = lerp_angle(body.rotation.y, atan2(-bearing.x, -bearing.z), 1.0 - exp(-TURN_RATE * delta))
	scream_clock -= delta
	if scream_clock <= 0.0:
		scream()

func pose(delta: float) -> void:
	var cowering := mood != Mood.CALM
	if fleeing:
		# Running: the normal gait, upright, arms pumping.
		body.animate_pose(delta, RUN_SPEED, false, false)
		return
	# Stay upright: a crouched clerk would vanish behind the desk.
	body.animate_pose(delta, 0.0, false, false)
	if cowering:
		# Hands up; animate_pose rewrites joints from rest every frame.
		for i in range(body.shoulders.size()):
			body.shoulders[i].rotation.x = 2.3
			body.elbows[i].rotation.x = 0.7
		return
	var offset := player.global_position - global_position
	var near := Vector2(offset.x, offset.z).length() <= NOTICE_RANGE
	var yaw := atan2(-offset.x, -offset.z) if near else home_yaw
	body.rotation.y = lerp_angle(body.rotation.y, yaw, 1.0 - exp(-5.0 * delta))
	speech.text = greeting if near else ""

func receive_hit(amount: int) -> void:
	receive_hit_from(amount, Vector3.ZERO)

# Where on the body a point in the world sits (same zones as the guards).
func zone_at(world_point: Vector3) -> int:
	return HitZones.classify(to_local(world_point))

func receive_zone_hit(amount: int, zone: int, incoming_world: Vector3) -> void:
	if health <= 0:
		return
	# A head shot kills whatever the round is worth: soft or worn ammunition that
	# rounds to no damage elsewhere on the body still ends it here.
	if zone == HitZones.Zone.HEAD:
		fall(incoming_world)
		return
	if amount <= 0:
		return
	receive_hit_from(HitZones.damage_for(zone, amount), incoming_world)

func receive_hit_from(amount: int, incoming_world: Vector3) -> void:
	if health <= 0 or amount <= 0:
		return
	health = maxi(0, health - amount)
	if health == 0:
		fall(incoming_world)
	else:
		panic()

func fall(incoming_world: Vector3) -> void:
	health = 0
	# Dead people raise no alarm; the body does that for them.
	mood = Mood.CALM
	collision_layer = 0
	collision_mask = 0
	speech.visible = false
	add_to_group("civilian_down")
	var local_travel := body.global_transform.basis.inverse() * incoming_world
	body.begin_collapse(Vector2(local_travel.x, local_travel.z), int(absf(global_position.x * 73.0 + global_position.z * 131.0)) + get_index())

# Anyone lying on the floor nearby is reason enough to scream.
func spot_body() -> void:
	var origin := global_position + Vector3(0, EYE_HEIGHT, 0)
	for member in SceneGroups.under(get_parent(), ["field_security", "civilian_down"]):
		if int(member.get("health")) > 0 or bool(member.get("found")):
			continue
		var target := (member as Node3D).global_position + Vector3(0, 0.25, 0)
		if origin.distance_to(target) > AIM_RANGE:
			continue
		var query := PhysicsRayQueryParameters3D.create(origin, target)
		query.exclude = [get_rid()]
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			member.set("found", true)
			panic()
			return

func sees_agent(reach: float) -> bool:
	var origin := global_position + Vector3(0, EYE_HEIGHT, 0)
	var target := player.global_position + Vector3(0, float(player.call("eye_height")), 0)
	if origin.distance_to(target) > reach:
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider") == player
