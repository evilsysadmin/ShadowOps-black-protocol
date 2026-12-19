extends RefCounted

# Dragging a downed guard out of a patrol route, by the arms. Slow work, but a
# body round a corner is a body nobody trips over. The mission decides when E
# means "drag" or "drop"; this only knows who is close and where the body goes.

const REACH := 1.5
const TRAIL := 0.95
# The agent's pace with a body in tow.
const DRAG_SPEED := 1.3

var carried: Node3D

# The nearest fallen guard within reach, one that is not already being dragged.
func target(from: Vector3, roster: Array) -> Node3D:
	var best: Node3D = null
	var best_distance := REACH
	for member in roster:
		if not is_instance_valid(member) or int(member.get("health")) > 0 or member == carried:
			continue
		var offset: Vector3 = (member as Node3D).global_position - from
		if absf(offset.y) > 0.8:
			continue
		offset.y = 0.0
		if offset.length() < best_distance:
			best_distance = offset.length()
			best = member as Node3D
	return best

# How close to a cupboard the agent must stand to put a body in it.
const STASH_REACH := 1.5

# The cupboard in reach, as the point to stand at, or Vector3.INF if none.
func stash_near(from: Vector3, stashes: Array) -> Vector3:
	for entry in stashes:
		var spot := Vector3(entry[0], from.y, entry[2])
		if Vector2(spot.x - from.x, spot.z - from.z).length() <= STASH_REACH:
			return spot
	return Vector3.INF

# Out of sight for good: nobody comes across a body in a cupboard.
func stash(body: Node3D) -> bool:
	if body == null or int(body.get("health")) > 0:
		return false
	body.set("stashed", true)
	body.hide()
	body.global_position = Vector3(0.0, -40.0, 0.0)
	body.reset_physics_interpolation()
	if body == carried:
		carried = null
	return true

func grab(body: Node3D) -> bool:
	if carried != null or body == null or int(body.get("health")) > 0:
		return false
	carried = body
	return true

func release() -> void:
	carried = null

func active() -> bool:
	return carried != null and is_instance_valid(carried)

# Where the body lies, trailing behind the agent as they walk.
static func trail_point(agent_position: Vector3, heading: Vector3, ground: float) -> Vector3:
	var flat := Vector3(heading.x, 0.0, heading.z)
	if flat.length() < 0.01:
		flat = Vector3.FORWARD
	var behind := agent_position - flat.normalized() * TRAIL
	behind.y = ground
	return behind

# Called every physics frame while dragging. A wall between the agent and the
# trailing spot pulls the body in close instead of through the wall.
func follow(agent: Node3D, heading: Vector3, delta: float) -> void:
	if not active():
		carried = null
		return
	var ground := carried.global_position.y
	var wanted := trail_point(agent.global_position, heading, ground)
	var query := PhysicsRayQueryParameters3D.create(agent.global_position + Vector3(0, 0.6, 0), wanted + Vector3(0, 0.6, 0))
	query.exclude = [agent.get_rid()]
	if not agent.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		wanted = agent.global_position - Vector3(heading.x, 0, heading.z).normalized() * 0.45
		wanted.y = ground
	carried.global_position = carried.global_position.lerp(wanted, clampf(delta * 12.0, 0.0, 1.0))
	var flat := Vector3(heading.x, 0.0, heading.z)
	if flat.length() > 0.01:
		var yaw := atan2(flat.x, flat.z)
		carried.rotation.y = lerp_angle(carried.rotation.y, yaw, clampf(delta * 8.0, 0.0, 1.0))
