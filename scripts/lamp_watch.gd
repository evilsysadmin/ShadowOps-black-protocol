extends Node
# A lamp that goes out is noticed. Whoever can see that it has, walks over with
# his torch, says so, and takes the nearest free man with him.

const Darkness = preload("res://scripts/darkness.gd")
const CHECK_EVERY := 0.5
# Out this long before anyone minds, so that a flicker is only a flicker.
const SETTLE := 1.5
# Smaller lights are sparks, signs and screens, not what a man walks by.
const LAMP_RANGE := 4.0
# Seen going out ahead of him this far, or all round him this close.
const NOTICE_SIGHT := 18.0
const NOTICE_NEAR := 7.0
const PARTNER_RANGE := 30.0
# Lamps this close to one another are a single outage.
const SAME_OUTAGE := 10.0
# The second man takes up a place this far to the side of the first.
const ABREAST := 2.5

var lamps: Array[Dictionary] = []
var clock := 0.0

# Takes stock of what is burning now; only those can later be found out.
func watch(level: Node) -> void:
	lamps.clear()
	for lamp in level.find_children("*", "OmniLight3D", true, false):
		var light := lamp as OmniLight3D
		if light.omni_range >= LAMP_RANGE and burning(light):
			lamps.append({"lamp": light, "out": 0.0, "handled": false})

static func burning(lamp: OmniLight3D) -> bool:
	return lamp.visible and lamp.light_energy >= Darkness.MIN_ENERGY

# The whole grid going is not something to go and look at lamp by lamp.
func power_cut() -> void:
	for entry in lamps:
		entry["handled"] = true

func _physics_process(delta: float) -> void:
	clock += delta
	if clock >= CHECK_EVERY:
		step(clock)
		clock = 0.0

func step(elapsed: float) -> void:
	for entry in lamps:
		if not is_instance_valid(entry["lamp"]):
			continue
		if burning(entry["lamp"]):
			entry["out"] = 0.0
			entry["handled"] = false
		else:
			entry["out"] = float(entry["out"]) + elapsed
	for entry in lamps:
		if entry["handled"] or float(entry["out"]) < SETTLE or not is_instance_valid(entry["lamp"]):
			continue
		send_to((entry["lamp"] as OmniLight3D).global_position)

# Two men to the spot, if anyone has noticed; otherwise it waits for someone to.
func send_to(lamp_at: Vector3) -> void:
	var free: Array = get_tree().get_nodes_in_group("field_security").filter(func(guard): return int(guard.get("health")) > 0 and guard.call("can_check_lamp"))
	var first: Node3D = null
	for guard: Node3D in free:
		if notices(guard, lamp_at) and (first == null or flat_gap(guard.global_position, lamp_at) < flat_gap(first.global_position, lamp_at)):
			first = guard
	if first == null:
		return
	for entry in lamps:
		if is_instance_valid(entry["lamp"]) and float(entry["out"]) > 0.0 and flat_gap((entry["lamp"] as Node3D).global_position, lamp_at) <= SAME_OUTAGE:
			entry["handled"] = true
	var spot := Vector3(lamp_at.x, first.global_position.y, lamp_at.z)
	var second: Node3D = null
	for guard: Node3D in free:
		if guard != first and flat_gap(guard.global_position, first.global_position) <= PARTNER_RANGE and (second == null or flat_gap(guard.global_position, first.global_position) < flat_gap(second.global_position, first.global_position)):
			second = guard
	var toward := spot - first.global_position
	toward.y = 0.0
	first.call("check_lamp", spot, "lamp")
	if second != null:
		second.call("check_lamp", spot + toward.normalized().cross(Vector3.UP) * ABREAST, "lamp_partner")

static func flat_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func notices(guard: Node3D, lamp_at: Vector3) -> bool:
	var to := lamp_at - guard.global_position
	to.y = 0.0
	var away := to.length()
	if away > NOTICE_SIGHT:
		return false
	if away > NOTICE_NEAR and (guard.get("facing") as Vector3).dot(to / away) < 0.3:
		return false
	var eye := guard.global_position + Vector3(0, 1.6, 0)
	# Short of the fitting, which may sit in the wall or post that carries it.
	var query := PhysicsRayQueryParameters3D.create(eye, lamp_at.move_toward(eye, 0.8))
	query.exclude = [(guard as CollisionObject3D).get_rid()]
	return guard.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
