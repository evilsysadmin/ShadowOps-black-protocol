extends RefCounted
# Walkable floor as a grid, sampled once from the level's static collision, so
# guards can walk around walls and furniture instead of pushing into them.

const CELL := 0.35
# Cells keep a little more room than a guard needs; straight lines a little less,
# so a guard already brushing a wall does not start "inside" it.
const CELL_RADIUS := 0.36
const LINE_RADIUS := 0.31
const META := "nav_grid"
const NONE := Vector2i(1 << 30, 1 << 30)

var space: PhysicsDirectSpaceState3D
var query := PhysicsShapeQueryParameters3D.new()
var shape := CapsuleShape3D.new()
var grid := AStarGrid2D.new()

# One grid per level, built on first use.
static func for_level(level: Node3D) -> RefCounted:
	if not level.has_meta(META):
		var navigator: RefCounted = load("res://scripts/nav_grid.gd").new()
		navigator.call("build", level)
		level.set_meta(META, navigator)
	return level.get_meta(META)

func build(level: Node3D) -> void:
	space = level.get_world_3d().direct_space_state
	shape.height = 1.8
	query.shape = shape
	# Doors are not walls to a guard: they have keys and open as they pass.
	query.collision_mask = 1
	var moving: Array[RID] = []
	for body in level.find_children("*", "CharacterBody3D", true, false):
		moving.append((body as CharacterBody3D).get_rid())
	# Bystanders move too: where one stood at first is not a wall.
	for body in level.find_children("*", "StaticBody3D", true, false):
		if body.is_in_group("civilians"):
			moving.append((body as StaticBody3D).get_rid())
	query.exclude = moving
	var low := Vector2.INF
	var high := -Vector2.INF
	for node in level.find_children("*", "CollisionShape3D", true, false):
		var collider := node as CollisionShape3D
		if collider.shape is BoxShape3D:
			var centre := Vector2(collider.global_position.x, collider.global_position.z)
			var half := Vector2(collider.shape.size.x, collider.shape.size.z) * 0.5
			low = low.min(centre - half)
			high = high.max(centre + half)
	if low.x > high.x:
		return
	var first := Vector2i((low / CELL).floor())
	grid.region = Rect2i(first, Vector2i((high / CELL).ceil()) - first + Vector2i.ONE)
	grid.cell_size = Vector2(CELL, CELL)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	shape.radius = CELL_RADIUS
	for x in range(grid.region.position.x, grid.region.end.x):
		for y in range(grid.region.position.y, grid.region.end.y):
			query.transform.origin = Vector3(x * CELL, 0.95, y * CELL)
			if not space.intersect_shape(query, 1).is_empty():
				grid.set_point_solid(Vector2i(x, y))

func clear_line(from: Vector3, to: Vector3) -> bool:
	shape.radius = LINE_RADIUS
	query.transform.origin = Vector3(from.x, 0.95, from.z)
	query.motion = Vector3(to.x - from.x, 0.0, to.z - from.z)
	var fraction := space.cast_motion(query)
	query.motion = Vector3.ZERO
	return fraction[0] >= 1.0

# The closest free cell, preferring one on the same side of any wall.
func free_cell(point: Vector3) -> Vector2i:
	var centre := Vector2i(roundi(point.x / CELL), roundi(point.z / CELL))
	var best := NONE
	var best_score := INF
	for x in range(-4, 5):
		for y in range(-4, 5):
			var cell := centre + Vector2i(x, y)
			if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell):
				continue
			var at := Vector3(cell.x * CELL, point.y, cell.y * CELL)
			var score := at.distance_squared_to(point) + (0.0 if clear_line(point, at) else 100.0)
			if score < best_score:
				best = cell
				best_score = score
	return best

# Corner points from "from" to "to". A clear straight line is just [to].
func route(from: Vector3, to: Vector3) -> Array[Vector3]:
	var direct: Array[Vector3] = [to]
	if clear_line(from, to):
		return direct
	var start := free_cell(from)
	var finish := free_cell(to)
	if start == NONE or finish == NONE:
		return direct
	var cells: Array[Vector3] = []
	for cell in grid.get_id_path(start, finish):
		cells.append(Vector3(cell.x * CELL, from.y, cell.y * CELL))
	if cells.is_empty():
		return direct
	if clear_line(cells.back(), to):
		cells.append(to)
	return corners(from, cells)

# Like route(), but empty when there is no walkable way at all.
func way(from: Vector3, to: Vector3) -> Array[Vector3]:
	var none: Array[Vector3] = []
	var start := free_cell(from)
	var finish := free_cell(to)
	if start == NONE or finish == NONE:
		return none
	var cells: Array[Vector3] = []
	for cell in grid.get_id_path(start, finish):
		cells.append(Vector3(cell.x * CELL, from.y, cell.y * CELL))
	if cells.is_empty():
		return none
	return corners(from, cells)

# Keep only the corners: from each anchor, jump to the farthest visible cell.
func corners(from: Vector3, cells: Array[Vector3]) -> Array[Vector3]:
	var kept: Array[Vector3] = []
	var anchor := from
	var next := 0
	while next < cells.size():
		var reach := next
		for candidate in range(cells.size() - 1, next, -1):
			if clear_line(anchor, cells[candidate]):
				reach = candidate
				break
		anchor = cells[reach]
		kept.append(anchor)
		next = reach + 1
	return kept
