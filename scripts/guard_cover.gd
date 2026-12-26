extends RefCounted
# Where a guard goes to get out of the line of fire. Finds a reachable spot a
# threat cannot see, plus a spot beside it to lean out and shoot from.

const NavGrid = preload("res://scripts/nav_grid.gd")

const ANGLES := 16
const RINGS: Array[float] = [1.5, 3.0, 4.5, 6.0, 7.0, 8.5, 10.0]
# The shooter's eyes: a little high when judging cover, as they really are when
# picking where to shoot from.
const EYE := 1.55
const AIM_EYE := 1.45
# Past the first spot with a line, so stopping a hair short still has the shot.
const PEEK_MARGIN := 0.18
# A guard's eyes standing, and how tall he is ducked: what cover has to hide.
const STANDING_EYE := 1.65
const DUCK_HEIGHT := 1.3
# Sideways offset and height of each point of a ducked man that must be hidden.
const DUCKED_POINTS: Array[Vector2] = [Vector2(0.0, 1.22), Vector2(0.0, 0.6), Vector2(-0.3, 1.0), Vector2(0.3, 1.0)]
# How far to step out for a shot, smallest first: show no more than it takes.
const PEEK_STEPS: Array[float] = [0.3, 0.45, 0.6, 0.75, 0.9, 1.1, 1.35]
# A way round that is this much longer than the straight distance is not cover.
const DETOUR := 1.8
# Where he might turn a corner on the way: distances out, in this many directions.
const CORNER_RINGS: Array[float] = [2.0, 4.0]
const CORNER_ANGLES := 12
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
	# Every character stands directly under the level. Walking the whole tree for
	# them cost more than the search itself, once for each guard taking cover.
	for body in level.get_children():
		if body is CharacterBody3D:
			excluded.append((body as CharacterBody3D).get_rid())
	var here := guard.global_position
	var taken := taken_spots(guard)
	var bearing := Vector2(here.x - threat.x, here.z - threat.z).normalized()
	var best := {}
	var best_score := INF
	var corners: Array[Vector3] = []
	for ring: float in RINGS:
		if ring > reach:
			break
		for step in ANGLES:
			var angle := TAU * float(step) / float(ANGLES)
			var point := here + Vector3(cos(angle), 0.0, sin(angle)) * ring
			if not open_floor(navigator, point):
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
			# Nothing from here on can beat what he already has.
			if ring - 8.5 >= best_score:
				continue
			if is_taken(taken, point):
				continue
			if not hidden_from(space, excluded, threat, point):
				continue
			var length := ring
			if not bool(navigator.call("clear_line", here, point)):
				if corners.is_empty():
					corners = corner_points(navigator, here)
				length = detour(navigator, corners, here, point, ring)
				if length == INF:
					continue
			var peek := peek_point(navigator, space, excluded, threat, point)
			var score := length
			if peek.is_finite():
				# Rising where he is beats stepping out to shoot.
				score -= 7.0 if peek == point else 6.0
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

static func open_floor(navigator: RefCounted, point: Vector3) -> bool:
	var cell := Vector2i(roundi(point.x / NavGrid.CELL), roundi(point.z / NavGrid.CELL))
	var grid: AStarGrid2D = navigator.get("grid")
	return grid.is_in_boundsv(cell) and not grid.is_point_solid(cell)

static func walkable(navigator: RefCounted, from: Vector3, point: Vector3) -> bool:
	return open_floor(navigator, point) and bool(navigator.call("clear_line", from, point))

# Spots he can walk straight to, to turn from. "here" keeps the list non-empty.
static func corner_points(navigator: RefCounted, here: Vector3) -> Array[Vector3]:
	var found: Array[Vector3] = [here]
	for ring in CORNER_RINGS:
		for step in CORNER_ANGLES:
			var angle := TAU * float(step) / float(CORNER_ANGLES)
			var point := here + Vector3(cos(angle), 0.0, sin(angle)) * ring
			if walkable(navigator, here, point):
				found.append(point)
	return found

# How far it is round one corner; INF if there is no short way. A route search
# over the whole site is far too dear to run for every candidate.
static func detour(navigator: RefCounted, corners: Array[Vector3], from: Vector3, point: Vector3, straight: float) -> float:
	var limit := straight * DETOUR + 1.0
	for corner in corners:
		var length := from.distance_to(corner) + corner.distance_to(point)
		if length <= limit and bool(navigator.call("clear_line", corner, point)):
			return length
	return INF

static func blocked(space: PhysicsDirectSpaceState3D, excluded: Array[RID], from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = excluded
	query.collision_mask = 1
	return not space.intersect_ray(query).is_empty()

# Nothing of a ducked guard there can be seen from the threat.
static func hidden_from(space: PhysicsDirectSpaceState3D, excluded: Array[RID], threat: Vector3, point: Vector3) -> bool:
	var eye := threat + Vector3(0, EYE, 0)
	var across := Vector3(point.z - threat.z, 0.0, threat.x - point.x).normalized()
	for probe in DUCKED_POINTS:
		if not blocked(space, excluded, eye, point + across * probe.x + Vector3(0, probe.y, 0)):
			return false
	return true

# Where to shoot from, showing as little as possible: straight up over low
# cover, else the smallest step sideways that gives him a line. INF if neither.
static func peek_point(navigator: RefCounted, space: PhysicsDirectSpaceState3D, excluded: Array[RID], threat: Vector3, point: Vector3) -> Vector3:
	var eye := threat + Vector3(0, AIM_EYE, 0)
	if not blocked(space, excluded, point + Vector3(0, STANDING_EYE, 0), eye):
		return point
	var across := Vector3(point.z - threat.z, 0.0, threat.x - point.x).normalized()
	for step in PEEK_STEPS:
		for side: float in [1.0, -1.0]:
			var candidate := point + across * side * step
			if not blocked(space, excluded, candidate + Vector3(0, STANDING_EYE, 0), eye) and walkable(navigator, point, candidate):
				var further := candidate + across * side * PEEK_MARGIN
				return further if walkable(navigator, candidate, further) else candidate
	return Vector3.INF
