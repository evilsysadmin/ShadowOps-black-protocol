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
# Which walled-off piece of the floor each free cell belongs to (0 is solid).
var pieces := PackedInt32Array()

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
	label_pieces()

# Something solid turned up after the grid was made (a parked car).
func block(centre: Vector3, half: Vector2) -> void:
	var margin := 0.35
	var spacing := grid.cell_size.x
	var x := centre.x - half.x - margin
	while x <= centre.x + half.x + margin:
		var z := centre.z - half.y - margin
		while z <= centre.z + half.y + margin:
			var cell := Vector2i(floori((x - grid.offset.x) / spacing), floori((z - grid.offset.y) / spacing))
			if grid.region.has_point(cell):
				grid.set_point_solid(cell)
			z += spacing * 0.5
		x += spacing * 0.5
	# The labels are left as they were: relabelling stalls the frame, and a car
	# parked in the open does not wall anything off.

# Flood fill once, so an unreachable spot is known without searching for it.
func label_pieces() -> void:
	var width := grid.region.size.x
	var height := grid.region.size.y
	var solid := PackedByteArray()
	solid.resize(width * height)
	for x in width:
		for y in height:
			solid[y * width + x] = 1 if grid.is_point_solid(grid.region.position + Vector2i(x, y)) else 0
	pieces = PackedInt32Array()
	pieces.resize(width * height)
	var piece := 0
	var open := PackedInt32Array()
	for first in width * height:
		if solid[first] == 1 or pieces[first] != 0:
			continue
		piece += 1
		pieces[first] = piece
		open.append(first)
		while not open.is_empty():
			var at := open[open.size() - 1]
			open.resize(open.size() - 1)
			var x := at % width
			for next in [at - 1 if x > 0 else -1, at + 1 if x < width - 1 else -1, at - width, at + width]:
				if next >= 0 and next < solid.size() and solid[next] == 0 and pieces[next] == 0:
					pieces[next] = piece
					open.append(next)

func piece_of(cell: Vector2i) -> int:
	var local := cell - grid.region.position
	return pieces[local.y * grid.region.size.x + local.x]

# True when both cells are on the same stretch of floor.
func joined(a: Vector2i, b: Vector2i) -> bool:
	return piece_of(a) == piece_of(b)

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
	var cells: Array[Vector2i] = []
	var gaps := PackedFloat32Array()
	for x in range(-4, 5):
		for y in range(-4, 5):
			var cell := centre + Vector2i(x, y)
			if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell):
				continue
			cells.append(cell)
			gaps.append(Vector2(cell.x * CELL - point.x, cell.y * CELL - point.z).length_squared())
	# Nearest first, so the straight-line check, the dear part, is usually made once
	# rather than for all eighty-one.
	var nearest := NONE
	while not cells.is_empty():
		var best := 0
		for i in range(1, gaps.size()):
			if gaps[i] < gaps[best]:
				best = i
		var cell := cells[best]
		if clear_line(point, Vector3(cell.x * CELL, point.y, cell.y * CELL)):
			return cell
		if nearest == NONE:
			nearest = cell
		cells.remove_at(best)
		gaps.remove_at(best)
	return nearest

# Corner points from "from" to "to". A clear straight line is just [to].
func route(from: Vector3, to: Vector3) -> Array[Vector3]:
	var direct: Array[Vector3] = [to]
	if clear_line(from, to):
		return direct
	var start := free_cell(from)
	var finish := free_cell(to)
	if start == NONE or finish == NONE or not joined(start, finish):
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
	if start == NONE or finish == NONE or not joined(start, finish):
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
		var stride := 1
		var limit := cells.size()
		while reach + stride < limit:
			if clear_line(anchor, cells[reach + stride]):
				reach += stride
				stride *= 2
			else:
				limit = reach + stride
				stride = maxi(1, stride / 4)
				if limit - reach <= 1:
					break
		anchor = cells[reach]
		kept.append(anchor)
		next = reach + 1
	return kept
