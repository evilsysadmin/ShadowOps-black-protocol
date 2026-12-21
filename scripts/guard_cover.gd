extends RefCounted
# Where a guard goes to get out of the line of fire. Finds a reachable spot a
# threat cannot see, plus a spot beside it to lean out and shoot from.

const NavGrid = preload("res://scripts/nav_grid.gd")

const ANGLES := 16
const RINGS: Array[float] = [1.5, 3.0, 4.5, 6.0, 7.0]
const EYE := 1.55
const KNEEL := 0.7
const PEEK_STEP := 1.1
# Cover that also holds if the shooter shifts this far sideways is worth a detour.
const SHIFT := 2.5
const TAKEN_GAP := 1.4
const FLANK_ANGLE := 0.6

# {"cover": Vector3, "peek": Vector3 or INF}, or {} when nowhere will do.
# "closer": only cover this much nearer the threat than before (bounding forward).
# "flank": only cover well to the side of where the guard is now, as seen from the threat.
static func find(guard: Node3D, threat: Vector3, reach: float, closer_than := INF, flank := false) -> Dictionary:
	var level := guard.get_parent() as Node3D
	var navigator: RefCounted = NavGrid.for_level(level)
	var space := guard.get_world_3d().direct_space_state
	var excluded: Array[RID] = []
	for body in level.find_children("*", "CharacterBody3D", true, false):
		excluded.append((body as CharacterBody3D).get_rid())
	var here := guard.global_position
	var taken := taken_spots(guard)
	var bearing := Vector2(here.x - threat.x, here.z - threat.z).normalized()
	var best := {}
	var best_score := INF
	for ring: float in RINGS:
		if ring > reach:
			break
		for step in ANGLES:
			var angle := TAU * float(step) / float(ANGLES)
			var point := here + Vector3(cos(angle), 0.0, sin(angle)) * ring
			if not walkable(navigator, here, point):
				continue
			var from_threat := point.distance_to(threat)
			if from_threat < 2.0:
				continue
			if closer_than == INF and from_threat < here.distance_to(threat) - 1.0:
				continue
			if closer_than != INF and from_threat > closer_than - 1.5:
				continue
			if flank:
				var side := Vector2(point.x - threat.x, point.z - threat.z).normalized()
				if absf(bearing.cross(side)) < FLANK_ANGLE:
					continue
			if is_taken(taken, point):
				continue
			if not hidden_from(space, excluded, threat, point):
				continue
			var peek := peek_point(navigator, space, excluded, threat, point)
			var score := ring - (3.0 if peek.is_finite() else 0.0)
			# Real cover keeps hiding him when the shooter moves a few steps.
			if shifted_cover(space, excluded, threat, point):
				score -= 1.5
			if score < best_score:
				best_score = score
				best = {"cover": point, "peek": peek}
	return best

# Where squadmates are already hiding or heading to.
static func taken_spots(guard: Node3D) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var level := guard.get_parent()
	if level == null:
		return spots
	for other in level.get_children():
		if other == guard or not other.has_method("take_cover"):
			continue
		var spot: Vector3 = other.get("cover_point")
		if spot.is_finite() and int(other.get("health")) > 0:
			spots.append(spot)
	return spots

static func is_taken(spots: Array[Vector3], point: Vector3) -> bool:
	for spot in spots:
		if spot.distance_to(point) < TAKEN_GAP:
			return true
	return false

# Still out of sight with the threat a few metres to either side.
static func shifted_cover(space: PhysicsDirectSpaceState3D, excluded: Array[RID], threat: Vector3, point: Vector3) -> bool:
	var across := Vector3(point.z - threat.z, 0.0, threat.x - point.x).normalized() * SHIFT
	return hidden_from(space, excluded, threat + across, point) and hidden_from(space, excluded, threat - across, point)

static func walkable(navigator: RefCounted, from: Vector3, point: Vector3) -> bool:
	var cell := Vector2i(roundi(point.x / NavGrid.CELL), roundi(point.z / NavGrid.CELL))
	var grid: AStarGrid2D = navigator.get("grid")
	if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell):
		return false
	return bool(navigator.call("clear_line", from, point))

# Neither a standing nor a kneeling guard there can be seen from the threat.
static func hidden_from(space: PhysicsDirectSpaceState3D, excluded: Array[RID], threat: Vector3, point: Vector3) -> bool:
	var eye := threat + Vector3(0, EYE, 0)
	for height: float in [1.2, KNEEL]:
		var query := PhysicsRayQueryParameters3D.create(eye, point + Vector3(0, height, 0))
		query.exclude = excluded
		query.collision_mask = 1
		if space.intersect_ray(query).is_empty():
			return false
	return true

# A spot a step from the cover with a clear shot at the threat.
static func peek_point(navigator: RefCounted, space: PhysicsDirectSpaceState3D, excluded: Array[RID], threat: Vector3, point: Vector3) -> Vector3:
	for step in 8:
		var angle := TAU * float(step) / 8.0
		var candidate := point + Vector3(cos(angle), 0.0, sin(angle)) * PEEK_STEP
		if not walkable(navigator, point, candidate):
			continue
		if not hidden_from(space, excluded, threat, candidate):
			return candidate
	return Vector3.INF
