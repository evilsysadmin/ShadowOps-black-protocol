extends CharacterBody3D

var patrol_points: Array[Vector3] = [Vector3(0.8, 0.0, -6.0), Vector3(0.8, 0.0, 2.0)]
const SPEED := 1.45
var player: CharacterBody3D
var mission: Node
var waypoint := 1
var suspicion := 0.0
var health := 3
# Wounds from called shots: legs slow the guard, an arm spoils the aim.
var leg_wounds := 0
var arm_wounded := false
# Put away in a cupboard by the agent: gone from the level for good.
var stashed := false
# What sort of sentry this is: "patrol" or "heavy" (see KINDS). Set before the
# guard enters the tree; the level data names it with "kind".
var kind := "patrol"
var walk_speed := SPEED
var damage := ATTACK_DAMAGE
# 0 = the cheapest outfit, 1 = a professional crew. Set by the mission from the job.
var grade := 1.0
const KINDS := {
	"patrol": {"health": 3, "speed": 1.45, "damage": 15},
	# Armoured and slow: a tough fight, answered by going round or by a takedown from behind.
	"heavy": {"health": 5, "speed": 1.2, "damage": 24, "uniform": Color(0.38, 0.14, 0.12), "trousers": Color(0.12, 0.09, 0.09), "build": 1.07},
}
const OperationCatalog = preload("res://scripts/operation_catalog.gd")
const VisualRig = preload("res://scripts/character_visual.gd")
const NavGrid = preload("res://scripts/nav_grid.gd")
const Effects = preload("res://scripts/effects.gd")
const HitZones = preload("res://scripts/hit_zones.gd")
var body: VisualRig
var status: Label3D
var pause_time := 0.0
var patrol_stall_time := 0.0
const PATROL_STALL_LIMIT := 1.2
var facing := Vector3.BACK
enum GuardState { PATROL, SUSPICIOUS, ALERT, SEARCH, DOWN }
var state: GuardState = GuardState.PATROL
var attack_timer := 0.0
var search_remaining := 0.0
var ever_alerted := false
var search_from_alert := false
var last_seen_position := Vector3.ZERO
var has_last_seen := false
var search_moving := false
const SEARCH_DURATION := 4.0
# A guard with far to walk searches for longer, up to this.
const SEARCH_LIMIT := 20.0
var route: Array[Vector3] = []
var route_goal := Vector3.INF
# Set while the agent is in view; noises never pull a watching guard away.
var watching := false
# On a downed guard: somebody has already seen the body.
var found := false
var body_report_remaining := 0.0
var reported_body: Node3D
const BODY_SIGHT := 7.0
const BODY_REPORT_DELAY := 1.8
const TAKEDOWN_REACH := 1.3
const ATTACK_INTERVAL := 1.35
const ATTACK_DAMAGE := 15
const GuardFire = preload("res://scripts/guard_fire.gd")
# The red line a guard paints on the agent just before firing.
var aim_line: MeshInstance3D
var rng := RandomNumberGenerator.new()
var forced_draw := -1.0
var shots_hit := 0
var last_zone := HitZones.Zone.TORSO
var shots_missed := 0
var warned := false

func _ready() -> void:
	add_to_group("field_security")
	var job := get_parent().get_node_or_null("Mission") if get_parent() else null
	if job != null and job.get("operation_id") != null:
		grade = OperationCatalog.guard_grade(str(job.get("operation_id")))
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
	body.look = "guard"
	body.bareheaded = kind == "patrol" and bareheaded_for(String(name))
	add_child(body)
	var spec: Dictionary = KINDS.get(kind, KINDS["patrol"])
	health = int(spec["health"])
	walk_speed = float(spec["speed"])
	damage = int(spec["damage"])
	var kit := kit_for(String(name), kind)
	body.build(kit[0], kit[1])
	# A little height between guards, so a patrol is not four copies.
	body.scale = Vector3.ONE * float(kit[2])
	aim_line = MeshInstance3D.new()
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(0.012, 0.012, 1.0)
	var line_material := StandardMaterial3D.new()
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	line_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_material.albedo_color = Color(1.0, 0.18, 0.12, 0.0)
	line_mesh.material = line_material
	aim_line.mesh = line_mesh
	aim_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_line.top_level = true
	aim_line.visible = false
	add_child(aim_line)
	status = Label3D.new()
	status.position.y = 2.05
	status.font_size = 42
	status.pixel_size = 0.004
	status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(status)
	update_status()

func _physics_process(delta: float) -> void:
	aim_line.visible = false
	if health <= 0:
		velocity = Vector3.ZERO
		body.advance_collapse(delta)
		status.position.y = lerpf(2.05, 0.65, body.collapse_elapsed / body.COLLAPSE_DURATION)
		return
	if not bool(player.get("controls_enabled")):
		velocity = Vector3.ZERO
		body.animate_pose(delta, 0.0, false, false)
		return
	attack_timer = maxf(0.0, attack_timer - delta)
	var visible := sees_player()
	watching = visible
	advance_body_report(delta)
	if not visible and state != GuardState.ALERT:
		spot_body()
	if visible:
		remember_sighting(player.global_position)
		velocity.x = 0.0
		velocity.z = 0.0
		face_player()
		update_detection(delta, bool(player.get("crouched")))
		if state == GuardState.ALERT:
			if attack_timer <= 0.0:
				fire_at_player()
				attack_timer = ATTACK_INTERVAL
				warned = false
			elif attack_timer <= GuardFire.TELEGRAPH:
				show_aim_line()
				if not warned:
					warned = true
					player.call("play_cue", "warning")
			advance_on_player()
	elif state == GuardState.ALERT:
		begin_search(true)
	elif state == GuardState.SEARCH:
		advance_search(delta, global_position)
	else:
		suspicion = maxf(0.0, suspicion - delta * 0.3)
		state = GuardState.SUSPICIOUS if suspicion > 0.0 else GuardState.PATROL
		patrol(delta)
	# Perception uses "facing" at once; the body takes a moment to turn.
	rotation.y = lerp_angle(rotation.y, atan2(-facing.x, -facing.z), 1.0 - exp(-9.0 * delta))
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	# A guard shot in the leg limps: everything he commands is slower.
	var limp := mobility()
	velocity.x *= limp
	velocity.z *= limp
	var patrol_commanded := not visible and state in [GuardState.PATROL, GuardState.SUSPICIOUS] and Vector2(velocity.x, velocity.z).length() > 0.1
	var commanded_motion := Vector3(velocity.x, 0, velocity.z)
	move_and_slide()
	var actual_motion := get_real_velocity()
	var actual_speed := Vector2(actual_motion.x, actual_motion.z).length()
	observe_patrol_progress(delta, patrol_commanded, forward_progress(commanded_motion, actual_motion))
	body.scan = move_toward(body.scan, scan_target(), delta * 3.0)
	body.animate_pose(delta, actual_speed, false, state == GuardState.ALERT and visible)
	update_status()

var advance_goal := Vector3.INF

# Alerted guards press forward between shots instead of standing like turrets.
func advance_on_player() -> void:
	var gap := player.global_position - global_position
	gap.y = 0.0
	var pace := GuardFire.advance_speed(gap.length(), attack_timer)
	if pace <= 0.0:
		return
	if advance_goal == Vector3.INF or advance_goal.distance_to(player.global_position) > 1.0:
		advance_goal = player.global_position
		route.clear()
	var heading := steer(global_position, advance_goal) - global_position
	heading.y = 0.0
	if heading.length() < 0.05:
		return
	velocity.x = heading.normalized().x * pace
	velocity.z = heading.normalized().z * pace

# Uniform colours and build by name, so every guard keeps the same look each run.
const UNIFORMS := [
	[Color(0.22, 0.28, 0.22), Color(0.11, 0.14, 0.12)],
	[Color(0.19, 0.24, 0.32), Color(0.10, 0.12, 0.16)],
	[Color(0.25, 0.25, 0.26), Color(0.11, 0.11, 0.12)],
	[Color(0.30, 0.27, 0.19), Color(0.13, 0.12, 0.10)]]
const BUILDS := [1.0, 0.97, 1.04]

static func uniform_for(guard_name: String) -> Array:
	var seed := absi(guard_name.hash())
	var pair: Array = UNIFORMS[seed % UNIFORMS.size()]
	return [pair[0], pair[1], BUILDS[(seed / UNIFORMS.size()) % BUILDS.size()]]

# About a third of the patrol goes without the cap.
static func bareheaded_for(guard_name: String) -> bool:
	return (absi(guard_name.hash()) / 7) % 3 == 0

# Heavies share one armoured look; everyone else varies by name.
static func kit_for(guard_name: String, guard_kind: String) -> Array:
	var spec: Dictionary = KINDS.get(guard_kind, KINDS["patrol"])
	if spec.has("uniform"):
		return [spec["uniform"], spec["trousers"], float(spec["build"])]
	return uniform_for(guard_name)

func muzzle_point() -> Vector3:
	return global_position + Vector3(0, 1.3, 0) + facing * 0.7

func target_point() -> Vector3:
	return player.global_position + Vector3(0, float(player.call("eye_height")) * 0.8, 0)

# Just before the shot a red line shows where it will go, brightening as it nears.
func show_aim_line() -> void:
	var from := muzzle_point()
	var to := target_point()
	var length := from.distance_to(to)
	if length < 0.2:
		return
	var direction := (to - from).normalized()
	var up := Vector3.UP if absf(direction.y) < 0.95 else Vector3.RIGHT
	aim_line.global_transform = Transform3D(Basis.looking_at(direction, up).scaled(Vector3(1, 1, length)), (from + to) * 0.5)
	var material := (aim_line.mesh as BoxMesh).material as StandardMaterial3D
	material.albedo_color.a = 0.25 + 0.75 * GuardFire.warning_level(attack_timer)
	aim_line.visible = true

# One shot at the agent. It can miss, and a miss still cracks past: the streak
# ends beside the agent. Returns whether it hit.
func fire_at_player(draw := -1.0) -> bool:
	var level := get_parent()
	var from := muzzle_point()
	var to := target_point()
	body.trigger_shot()
	Effects.muzzle_flash(level, from, facing)
	player.call("play_cue", "guard_fire")
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	var speed := Vector2(player.velocity.x, player.velocity.z).length() if player is CharacterBody3D else 0.0
	var chance := GuardFire.hit_chance(flat, bool(player.get("crouched")), bool(player.get("cover_active")), speed, arm_wounded, lerpf(0.7, 1.0, grade))
	var roll := draw if draw >= 0.0 else (forced_draw if forced_draw >= 0.0 else rng.randf())
	if GuardFire.resolves_hit(chance, roll):
		shots_hit += 1
		Effects.tracer(level, from, to)
		# Where it lands: spread evenly over the hit band, so a forced low draw is a body shot.
		var zone_draw := clampf(1.0 - roll / maxf(chance, 0.01), 0.0, 0.9999)
		var zone := HitZones.zone_for_shot(zone_draw, bool(player.get("crouched")), bool(player.get("cover_active")))
		last_zone = zone
		player.call("receive_damage", maxi(1, int(round(float(damage) * lerpf(0.8, 1.0, grade)))), player.global_position - global_position, zone)
		return true
	shots_missed += 1
	var direction := (to - from).normalized()
	var side := direction.cross(Vector3.UP).normalized() * (0.7 if roll >= 0.5 else -0.7)
	var past := to + side + direction * 1.5
	Effects.tracer(level, from, past)
	Effects.sparks(level, past, -direction)
	player.call("play_cue", "whiz")
	return false

# How much a guard sweeps their head: a searching guard standing at the last
# sighting looks all around, one walking there only glances about.
func scan_target() -> float:
	if state != GuardState.SEARCH:
		return 0.0
	return 0.35 if search_moving else 1.0

# A curious guard must identify the player; a recently alerted guard can reacquire immediately.
func update_detection(delta: float, player_crouched: bool) -> void:
	if state == GuardState.ALERT or (state == GuardState.SEARCH and search_from_alert):
		enter_alert(false)
		return
	suspicion = minf(1.0, suspicion + delta * (0.24 if player_crouched else 0.55))
	state = GuardState.SUSPICIOUS
	search_from_alert = false
	if suspicion >= 1.0:
		enter_alert(true)

func enter_alert(reset_attack: bool) -> void:
	var new_alert := state != GuardState.ALERT and not (state == GuardState.SEARCH and search_from_alert)
	state = GuardState.ALERT
	ever_alerted = true
	suspicion = 1.0
	if reset_attack:
		attack_timer = ATTACK_INTERVAL
	if new_alert and is_instance_valid(body):
		body.trigger_startle()
	if new_alert and is_instance_valid(mission):
		mission.call("notify_security_alert", self)

# A shared alert changes readiness, not personal perception or remembered positions.
func receive_security_alert() -> void:
	if health <= 0 or state == GuardState.ALERT or (state == GuardState.SEARCH and search_from_alert):
		return
	ever_alerted = true
	has_last_seen = false
	begin_search(true)
	attack_timer = ATTACK_INTERVAL
	if is_instance_valid(status):
		update_status()

func investigate_alarm(at: Vector3) -> void:
	if health <= 0 or state == GuardState.ALERT or (state == GuardState.SEARCH and search_from_alert):
		return
	receive_security_alert()
	remember_sighting(at)
	search_moving = true
	plan_search_time()
	if is_instance_valid(status):
		update_status()

# Fictional gadget: only an unoccupied guard bites, and alert history stays.
func request_distraction(at := Vector3.INF) -> bool:
	if health <= 0 or state not in [GuardState.PATROL, GuardState.SUSPICIOUS]:
		return false
	if at.is_finite():
		return hear_noise(at)
	begin_search(false)
	if is_instance_valid(status):
		update_status()
	return true

# Walks over to look. Not a sighting: it never raises the alarm by itself, and
# suspicion is left alone so noise cannot reset a guard who is making you out.
func hear_noise(at: Vector3) -> bool:
	if health <= 0 or watching or state == GuardState.ALERT:
		return false
	if state == GuardState.SEARCH and search_moving and last_seen_position.distance_to(at) < 1.0:
		return true
	if state != GuardState.SEARCH:
		search_from_alert = false
	state = GuardState.SEARCH
	remember_sighting(at)
	search_moving = true
	search_remaining = SEARCH_DURATION
	route.clear()
	plan_search_time()
	if is_instance_valid(status):
		update_status()
	return true

# A silent takedown needs an unaware guard, within reach, from behind.
func open_to_takedown(from: Vector3) -> bool:
	if health <= 0 or watching or state == GuardState.ALERT:
		return false
	var offset := from - global_position
	if absf(offset.y) > 0.6:
		return false
	offset.y = 0.0
	var distance := offset.length()
	return distance > 0.01 and distance <= TAKEDOWN_REACH and facing.dot(offset / distance) < -0.3

func take_down(from: Vector3) -> bool:
	if not open_to_takedown(from):
		return false
	Effects.puff(get_parent(), global_position)
	fall(global_position - from)
	return true

func fall(incoming_world: Vector3) -> void:
	health = 0
	state = GuardState.DOWN
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	# Whoever this guard had found has not been reported yet.
	if body_report_remaining > 0.0 and is_instance_valid(reported_body):
		reported_body.set("found", false)
	body_report_remaining = 0.0
	var local_travel := body.global_transform.basis.inverse() * incoming_world
	body.begin_collapse(Vector2(local_travel.x, local_travel.z), int(absf(global_position.x * 73.0 + global_position.z * 131.0)) + get_index())
	update_status()

func can_see_body(at: Vector3) -> bool:
	var origin := global_position + Vector3(0, 1.65, 0)
	var target := at + Vector3(0, 0.25, 0)
	if origin.distance_to(target) > BODY_SIGHT:
		return false
	var horizontal := Vector3(target.x - origin.x, 0, target.z - origin.z)
	if horizontal.length() > 0.65 and facing.dot(horizontal.normalized()) < 0.5:
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.exclude = [get_rid(), player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

# Walk to a fallen colleague, then call it in unless stopped first.
func spot_body() -> void:
	for member in get_parent().get_children():
		if member == self or not member.is_in_group("field_security"):
			continue
		if int(member.get("health")) > 0 or bool(member.get("found")):
			continue
		var at := (member as Node3D).global_position
		if not can_see_body(at):
			continue
		member.set("found", true)
		reported_body = member as Node3D
		body_report_remaining = BODY_REPORT_DELAY
		hear_noise(at)
		return

func advance_body_report(delta: float) -> void:
	if body_report_remaining <= 0.0 or health <= 0:
		return
	body_report_remaining = maxf(0.0, body_report_remaining - delta)
	if body_report_remaining <= 0.0 and is_instance_valid(reported_body) and is_instance_valid(mission):
		mission.call("raise_external_alarm", reported_body.global_position, "DISPATCH / Officer down. All units.")

func begin_search(from_alert: bool) -> void:
	state = GuardState.SEARCH
	search_from_alert = from_alert
	search_remaining = SEARCH_DURATION
	search_moving = from_alert and has_last_seen
	velocity.x = 0.0
	velocity.z = 0.0
	route.clear()
	plan_search_time()

# Allow for the walk there, then a moment to look around.
func plan_search_time() -> void:
	if not search_moving or not is_inside_tree():
		return
	route_goal = last_seen_position
	route = NavGrid.for_level(get_parent()).route(global_position, route_goal)
	var length := 0.0
	var from := global_position
	for point in route:
		length += Vector2(point.x - from.x, point.z - from.z).length()
		from = point
	search_remaining = clampf(length / walk_speed + 2.5, SEARCH_DURATION, SEARCH_LIMIT)

# The next point to walk to on the way to "goal", around walls where needed.
func steer(at: Vector3, goal: Vector3) -> Vector3:
	if not is_inside_tree():
		return goal
	if route.is_empty() or not route_goal.is_equal_approx(goal):
		route_goal = goal
		route = NavGrid.for_level(get_parent()).route(at, goal)
	while route.size() > 1 and Vector2(route[0].x - at.x, route[0].z - at.z).length() < 0.2:
		route.remove_at(0)
	return route[0]

func remember_sighting(at: Vector3) -> void:
	last_seen_position = at
	has_last_seen = true

# Uses only the last visible position, never the hidden player's current position.
func advance_search(delta: float, at: Vector3) -> void:
	search_remaining = maxf(0.0, search_remaining - delta)
	if search_remaining <= 0.0:
		state = GuardState.PATROL
		suspicion = 0.0
		search_from_alert = false
		search_moving = false
		has_last_seen = false
		velocity.x = 0.0
		velocity.z = 0.0
		route.clear()
		return
	if search_moving:
		var offset := last_seen_position - at
		offset.y = 0.0
		if offset.length() > 0.45 and search_remaining > 1.5:
			var heading := steer(at, last_seen_position) - at
			heading.y = 0.0
			# The end of the route can fall short of a target inside furniture.
			if heading.length() > 0.05:
				facing = heading.normalized()
				velocity.x = facing.x * walk_speed
				velocity.z = facing.z * walk_speed
				return
		search_moving = false
	velocity.x = 0.0
	velocity.z = 0.0
	facing = facing.rotated(Vector3.UP, delta * 1.4)

func face_player() -> void:
	var direction := player.global_position - global_position
	direction.y = 0.0
	if direction.length_squared() > 0.001:
		facing = direction.normalized()

func patrol(delta: float) -> void:
	if pause_time > 0.0:
		pause_time -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		return
	if patrol_points.size() < 2:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var target: Vector3 = patrol_points[waypoint % patrol_points.size()]
	var offset := target - global_position
	offset.y = 0.0
	if offset.length() < 0.15:
		waypoint = (waypoint + 1) % patrol_points.size()
		pause_time = 0.8
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var heading := steer(global_position, target) - global_position
	heading.y = 0.0
	facing = heading.normalized()
	velocity.x = facing.x * walk_speed
	velocity.z = facing.z * walk_speed

# Sideways sliding or backward displacement is not progress toward the waypoint.
static func forward_progress(commanded: Vector3, actual: Vector3) -> float:
	var direction := Vector3(commanded.x, 0, commanded.z).normalized()
	return maxf(0.0, direction.dot(Vector3(actual.x, 0, actual.z)))

# Recover a stalled authored waypoint without teleporting or bypassing collisions.
func observe_patrol_progress(delta: float, commanded: bool, progress_speed: float) -> void:
	if not commanded or progress_speed >= walk_speed * mobility() * 0.2 or patrol_points.size() < 2:
		patrol_stall_time = 0.0
		return
	patrol_stall_time += maxf(0.0, delta)
	if patrol_stall_time >= PATROL_STALL_LIMIT:
		waypoint = (waypoint + 1) % patrol_points.size()
		pause_time = 0.8
		patrol_stall_time = 0.0
		route.clear()
		velocity.x = 0.0
		velocity.z = 0.0

func sees_player() -> bool:
	var origin := global_position + Vector3(0, 1.65, 0)
	var target := player.global_position + Vector3(0, float(player.call("eye_height")), 0)
	var offset := target - origin
	var sight_range := 6.5 if state == GuardState.ALERT or state == GuardState.SEARCH else (3.8 if bool(player.get("crouched")) else 5.5)
	if offset.length() > sight_range:
		return false
	var horizontal := Vector3(offset.x, 0, offset.z)
	if state != GuardState.ALERT and horizontal.length() > 0.65 and facing.dot(horizontal.normalized()) < 0.5:
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider") == player

func receive_hit(amount: int) -> void:
	receive_hit_from(amount, Vector3.ZERO)

func mobility() -> float:
	return HitZones.leg_mobility(leg_wounds)

# Where on the guard a point in the world sits, as a part of the body.
func zone_at(world_point: Vector3) -> int:
	var local := to_local(world_point)
	return HitZones.classify(local)

# A round that struck a known part. A head shot kills outright; limbs take
# less damage but leave a mark that lasts.
func receive_zone_hit(amount: int, zone: int, incoming_world: Vector3) -> void:
	if health <= 0 or amount <= 0:
		return
	if zone == HitZones.Zone.HEAD:
		fall(incoming_world)
		return
	if zone == HitZones.Zone.LEG:
		leg_wounds = mini(HitZones.MAX_LEG_WOUNDS, leg_wounds + 1)
	elif zone == HitZones.Zone.ARM:
		arm_wounded = true
	receive_hit_from(HitZones.damage_for(zone, amount), incoming_world)

func receive_hit_from(amount: int, incoming_world: Vector3) -> void:
	if health <= 0 or amount <= 0:
		return
	var local_travel := body.global_transform.basis.inverse() * incoming_world
	health = maxi(0, health - amount)
	if health == 0:
		fall(incoming_world)
	else:
		body.trigger_impact(Vector2(local_travel.x, local_travel.z))
		# A surviving hit is an actual alert, even before the next physics tick.
		if state != GuardState.ALERT:
			enter_alert(true)
		update_status()

func update_status() -> void:
	if health == 0:
		status.text = "DOWN"
		status.modulate = Color(0.55, 0.65, 0.65)
	elif body_report_remaining > 0.0:
		status.text = "OFFICER DOWN!"
		status.modulate = Color(1.0, 0.26, 0.20)
	elif state == GuardState.ALERT:
		status.text = "ALERT" if leg_wounds == 0 else "ALERT · LIMPING"
		status.modulate = Color(1.0, 0.26, 0.20)
	elif state == GuardState.SEARCH:
		status.text = ("CHECKING LAST SIGHTING" if search_moving else "SEARCHING") if search_from_alert else "INVESTIGATING"
		status.modulate = Color(1.0, 0.78, 0.28)
	elif suspicion > 0.0:
		status.text = "SUSPICION %d%%" % int(suspicion * 100.0)
		status.modulate = Color(1.0, 0.64, 0.24)
	else:
		status.text = "PATROL"
		status.modulate = Color(0.55, 0.85, 0.65)
