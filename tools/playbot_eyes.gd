extends RefCounted
# What the guards would see, asked with their own rules: how far in light and in
# shadow, which way they face, what is in the way, where a patrol is about to be,
# and whether a man strolling in a public place gets a second look at all.

const Darkness = preload("res://scripts/darkness.gd")
const PublicZones = preload("res://scripts/public_zones.gd")
const Guard = preload("res://scripts/guard.gd")
const Lens = preload("res://scripts/security_camera.gd")
const Civilian = preload("res://scripts/civilian.gd")

var level: Node3D
var agent: CharacterBody3D
var mission: Node

func setup(on: Node3D, who: CharacterBody3D, job: Node) -> void:
	level = on
	agent = who
	mission = job

func men() -> Array:
	return mission.call("security_roster").filter(func(guard): return int(guard.get("health")) > 0 and guard.get("surrendered") != true)

static func hunting(guard: Node) -> bool:
	var state := int(guard.get("state"))
	return state in [Guard.GuardState.ALERT, Guard.GuardState.COVER] or (state == Guard.GuardState.SEARCH and guard.get("search_from_alert") == true)

# Where a man will be and look in "ahead" seconds, if he keeps to his round.
func foresee(guard: Node3D, ahead: float) -> Array:
	var at := guard.global_position
	var facing: Vector3 = guard.get("facing")
	var points: Array = guard.get("patrol_points")
	if ahead <= 0.0 or int(guard.get("state")) != Guard.GuardState.PATROL or points.size() < 2:
		return [at, facing]
	var left := ahead * float(guard.get("walk_speed")) - 0.4
	var next := int(guard.get("waypoint"))
	for step in points.size():
		var to: Vector3 = points[next % points.size()]
		var way := Vector3(to.x - at.x, 0.0, to.z - at.z)
		var gap := way.length()
		if left <= 0.0 or gap < 0.01:
			break
		facing = way.normalized()
		at += facing * minf(left, gap)
		left -= gap
		next += 1
	return [at, facing]

# A man upright, gun away, where anyone may be: nobody looks twice until the
# place has heard an alarm.
func blends(guard: Node, at: Vector3, upright: bool) -> bool:
	if not upright or (guard != null and guard.get("ever_alerted") == true) or mission.get("alert_announced") == true:
		return false
	return agent.get("weapon_drawn") != true and agent.get("dragging") != true and PublicZones.holds(level, at)

# 0 unseen, up to 1 for right under his nose.
func risk(guard: Node3D, at: Vector3, crouched: bool, ahead := 0.0, moving := true) -> float:
	var seer: Array = foresee(guard, ahead)
	var from: Vector3 = seer[0]
	var facing: Vector3 = seer[1]
	var offset := at - from
	offset.y = 0.0
	var gap := offset.length()
	if gap > 30.0 or absf(at.y - from.y) > 3.0:
		return 0.0
	if blends(guard, at, not crouched):
		return 0.0
	var state := int(guard.get("state"))
	var fighting := state in [Guard.GuardState.ALERT, Guard.GuardState.COVER]
	var keyed := state == Guard.GuardState.SEARCH or int(guard.get("shots_heard")) > 0
	# Veterans and a nervous house see further than the book says.
	var keen := float(guard.get("profile")["sight"]) * float(guard.call("on_edge"))
	var reach := Guard.SIGHT_FIGHT if fighting else Guard.SIGHT_HUNT if keyed else (Guard.SIGHT_ROUND_LOW if crouched else Guard.SIGHT_ROUND) * keen
	if Darkness.covers(level, at) and agent.get("torch_on") != true:
		reach = (Guard.DARK_FIGHT if fighting else Guard.DARK_HUNT if keyed else Guard.DARK_ROUND * keen) * (Guard.DARK_LOW if crouched else 1.0)
		# Moving in the dark is still a shape.
		if moving:
			reach = maxf(reach, (Guard.SHAPE_SIGHT_LOW if crouched else Guard.SHAPE_SIGHT) * keen)
	var torch: Variant = guard.get("torch")
	if torch != null and torch.lit and torch.covers(offset, facing):
		reach = maxf(reach, 14.0)
	reach += 1.0
	if gap > reach:
		return 0.0
	# A margin on his cone: heads turn.
	if not fighting and gap > 0.9 and Vector3(facing.x, 0.0, facing.z).normalized().dot(offset / gap) < 0.4:
		return 0.0
	var query := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.15 if guard.get("ducked") == true else 1.65, 0), at + Vector3(0, 0.88 if crouched else 1.45, 0))
	query.exclude = [agent.get_rid(), (guard as CollisionObject3D).get_rid()]
	if not level.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return 0.0
	return clampf(1.0 - gap / (reach + 4.0), 0.15, 1.0)

# A sweeping camera: short and narrow, and it takes a couple of seconds to be sure.
func lens(camera: Node3D, at: Vector3, ahead: float) -> float:
	if int(camera.get("health")) <= 0:
		return 0.0
	var offset := at - camera.global_position
	offset.y = 0.0
	var gap := offset.length()
	if gap > Lens.RANGE + 0.5 or gap < 0.01 or absf(camera.global_position.y - at.y) > 4.5:
		return 0.0
	var yaw := float(camera.get("base_yaw")) + sin((float(camera.get("sweep_time")) + ahead) * Lens.SWEEP_SPEED) * Lens.SWEEP
	if Vector3(-sin(yaw), 0.0, -cos(yaw)).dot(offset / gap) < cos(Lens.HALF_ANGLE + 0.12):
		return 0.0
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, at + Vector3(0, 1.0, 0))
	query.exclude = [agent.get_rid(), (camera as CollisionObject3D).get_rid()]
	return 0.0 if not level.get_world_3d().direct_space_state.intersect_ray(query).is_empty() else 0.6

func cameras() -> Array:
	return level.get_tree().get_nodes_in_group("cctv").filter(func(camera): return level.is_ancestor_of(camera))

# The worst of everyone, now and a moment from now.
func exposure(at: Vector3, crouched: bool, times := [0.0, 1.5, 3.0], moving := true, skip: Node = null) -> float:
	var worst := 0.0
	for guard in men():
		if guard == skip or guard.global_position.distance_to(at) > 36.0:
			continue
		for ahead in times:
			worst = maxf(worst, risk(guard, at, crouched, ahead, moving))
	if not blends(null, at, not crouched):
		for camera in cameras():
			for ahead in times:
				worst = maxf(worst, lens(camera, at, ahead))
	return worst

# Who is the trouble at that spot.
func watcher(at: Vector3, crouched: bool) -> Node3D:
	var worst := 0.0
	var found: Node3D = null
	for guard in men():
		for ahead in [0.0, 1.5, 3.0]:
			var value := risk(guard, at, crouched, ahead)
			if value > worst:
				worst = value
				found = guard
	return found

# Bystanders who have not taken fright yet: one of them sees a man go down from
# any way round, a long way off, and is on the phone a second later.
func bystanders() -> Array:
	return level.get_tree().get_nodes_in_group("civilians").filter(func(person): return level.is_ancestor_of(person) and int(person.get("health")) > 0 and int(person.get("mood")) == Civilian.Mood.CALM)

# Would one of them see this man fall where he stands?
func seen_to_fall(man: Node3D) -> bool:
	return bystanders().any(func(person): return in_sight(person, man.global_position + Vector3(0, 1.3, 0), Civilian.WITNESS_RANGE, man))

# Would one of them come across a body left lying there?
func body_shows(at: Vector3) -> bool:
	return bystanders().any(func(person): return in_sight(person, at + Vector3(0, 0.25, 0), Civilian.BODY_SIGHT, null))

func in_sight(person: Node3D, target: Vector3, reach: float, past: Node3D) -> bool:
	var from := person.global_position + Vector3(0, Civilian.EYE_HEIGHT, 0)
	if from.distance_to(target) > reach + 0.5:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, target)
	query.exclude = [agent.get_rid(), (person as CollisionObject3D).get_rid()]
	if past != null:
		query.exclude = query.exclude + [(past as CollisionObject3D).get_rid()]
	return level.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
