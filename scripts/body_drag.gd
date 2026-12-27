extends RefCounted

# Dragging a downed guard out of a patrol route, by the arms. Slow work, but a
# body round a corner is a body nobody trips over. The mission decides when E
# means "drag" or "drop"; this only knows who is close and where the body goes.

const REACH := 1.8
# Hips to hauler: his own length of arm and spine, and the reach of the hands.
const TRAIL := 1.65
const LIFT_SECONDS := 0.35
const LAY_SECONDS := 0.3
const Ragdoll = preload("res://scripts/ragdoll.gd")
const DragPose = preload("res://scripts/drag_pose.gd")
const CorpseBake = preload("res://scripts/corpse_bake.gd")
# The agent's pace with a body in tow.
const DRAG_SPEED := 1.3

var carried: Node3D
# The carried man's ragdoll, if he fell as one, and how far up he has been taken.
var limbs: Node3D
var taken_from := {}
var lift := 0.0
var ground_covered := 0.0
# Whoever was just let go of, on the way down to the floor.
var setting_down := {}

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
	if body == carried:
		if limbs != null:
			CorpseBake.bake(limbs)
			limbs = null
		carried = null
	body.global_position = Vector3(0.0, -40.0, 0.0)
	body.reset_physics_interpolation()
	return true

func grab(body: Node3D) -> bool:
	if carried != null or body == null or int(body.get("health")) > 0:
		return false
	carried = body
	limbs = ragdoll_of(body)
	if limbs != null:
		if setting_down.get("limbs") == limbs:
			setting_down = {}
		else:
			CorpseBake.unbake(limbs)
		Ragdoll.freeze(limbs)
		taken_from = DragPose.read(limbs)
		lift = 0.0
		ground_covered = 0.0
	return true

# A man who fell by pose alone (no physics) has no limbs to take hold of.
static func ragdoll_of(body: Node3D) -> Node3D:
	var rig: Variant = body.get("body")
	if not rig is Node3D:
		return null
	var found: Variant = (rig as Node3D).get("ragdoll")
	return found if found is Node3D and is_instance_valid(found) and (found as Node3D).has_meta("offsets") else null

func release() -> void:
	if active() and limbs != null:
		put_down()
		var from := DragPose.read(limbs)
		var ahead := (from["torso"] as Transform3D).basis.y
		ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
		var floor_at := Vector3(carried.global_position.x, carried.global_position.y, carried.global_position.z)
		setting_down = {"limbs": limbs, "from": from, "to": DragPose.laid(limbs.get_meta("offsets"), floor_at, ahead), "share": 0.0}
	limbs = null
	carried = null

# Every frame, whether or not anyone is being carried.
func advance(delta: float) -> void:
	if setting_down.is_empty():
		return
	if not is_instance_valid(setting_down["limbs"]):
		setting_down = {}
		return
	setting_down["share"] = float(setting_down["share"]) + delta / LAY_SECONDS
	DragPose.apply(setting_down["limbs"], DragPose.between(setting_down["from"], setting_down["to"], setting_down["share"]))
	if float(setting_down["share"]) >= 1.0:
		put_down()

# Finishes whoever is still on the way down.
func put_down() -> void:
	if not setting_down.is_empty() and is_instance_valid(setting_down["limbs"]):
		DragPose.apply(setting_down["limbs"], setting_down["to"])
		CorpseBake.bake(setting_down["limbs"])
	setting_down = {}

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
	# Walls pull him in; his own limbs, or another man's, are not a wall.
	query.collision_mask = 0xffffffff & ~Ragdoll.RAGDOLL_LAYER
	if not agent.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		wanted = agent.global_position - Vector3(heading.x, 0, heading.z).normalized() * 0.45
		wanted.y = ground
	var before := carried.global_position
	carried.global_position = before.lerp(wanted, clampf(delta * 12.0, 0.0, 1.0))
	if limbs != null:
		# His head always comes toward the hands that have him.
		var ahead := Vector3(agent.global_position.x - carried.global_position.x, 0.0, agent.global_position.z - carried.global_position.z)
		if ahead.length() < 0.05:
			return
		ground_covered += Vector2(carried.global_position.x - before.x, carried.global_position.z - before.z).length()
		lift = minf(1.0, lift + delta / LIFT_SECONDS)
		var pose := DragPose.hauled(limbs.get_meta("offsets"), carried.global_position, ahead.normalized(), ground_covered)
		DragPose.apply(limbs, DragPose.between(taken_from, pose, lift))
		return
	var flat := Vector3(heading.x, 0.0, heading.z)
	if flat.length() > 0.01:
		var yaw := atan2(flat.x, flat.z)
		carried.rotation.y = lerp_angle(carried.rotation.y, yaw, clampf(delta * 8.0, 0.0, 1.0))
