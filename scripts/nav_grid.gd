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
	# Most of the ground has nothing near it: only ask the physics where
	# something solid could be in reach.
	var near := near_something(level, moving)
	var width := grid.region.size.x
	for x in range(grid.region.position.x, grid.region.end.x):
		for y in range(grid.region.position.y, grid.region.end.y):
			if not near.is_empty() and near[(y - first.y) * width + x - first.x] == 0:
				continue
			query.transform.origin = Vector3(x * CELL, 0.95, y * CELL)
			if not space.intersect_shape(query, 1).is_empty():
				grid.set_point_solid(Vector2i(x, y))
	label_pieces()

# One byte a cell, set where a solid body's bounds come within a guard's reach.
# Empty if a shape turns up whose bounds are not known: then every cell is asked.
func near_something(level: Node3D, moving: Array[RID]) -> PackedByteArray:
	var width := grid.region.size.x
	var near := PackedByteArray()
	near.resize(width * grid.region.size.y)
	var margin := CELL_RADIUS + 0.1
	for node in level.find_children("*", "PhysicsBody3D", true, false):
		var body := node as PhysicsBody3D
		if body.collision_layer & query.collision_mask == 0 or body.get_rid() in moving:
			continue
		for owner: int in body.get_shape_owners():
			if body.is_shape_owner_disabled(owner):
				continue
			for index in body.shape_owner_get_shape_count(owner):
				var half := half_of(body.shape_owner_get_shape(owner, index))
				if half == Vector3.ZERO:
					return PackedByteArray()
				var place := body.global_transform * body.shape_owner_get_transform(owner)
				var bounds := place * AABB(-half, half * 2.0)
				# The floor underfoot and anything overhead cannot be bumped into.
				if bounds.end.y < 0.95 - shape.height * 0.5 - 0.01 or bounds.position.y > 0.95 + shape.height * 0.5 + 0.01:
					continue
				var from := Vector2i(((Vector2(bounds.position.x, bounds.position.z) - Vector2.ONE * margin) / CELL).floor()).max(grid.region.position)
				var to := Vector2i(((Vector2(bounds.end.x, bounds.end.z) + Vector2.ONE * margin) / CELL).ceil()).min(grid.region.end - Vector2i.ONE)
				for y in range(from.y, to.y + 1):
					var row := (y - grid.region.position.y) * width - grid.region.position.x
					for x in range(from.x, to.x + 1):
						near[row + x] = 1
	return near

static func half_of(solid: Shape3D) -> Vector3:
	if solid is BoxShape3D:
		return (solid as BoxShape3D).size * 0.5
	if solid is CapsuleShape3D:
		var capsule := solid as CapsuleShape3D
		return Vector3(capsule.radius, capsule.height * 0.5, capsule.radius)
	if solid is CylinderShape3D:
		var cylinder := solid as CylinderShape3D
		return Vector3(cylinder.radius, cylinder.height * 0.5, cylinder.radius)
	if solid is SphereShape3D:
		return Vector3.ONE * (solid as SphereShape3D).radius
	return Vector3.ZERO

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
# Written out longhand: an array of neighbours per cell was a good part of the
# wait on a big map.
func label_pieces() -> void:
	var width := grid.region.size.x
	var height := grid.region.size.y
	var total := width * height
	var free := PackedByteArray()
	free.resize(total)
	var first := grid.region.position
	for y in height:
		for x in width:
			if not grid.is_point_solid(Vector2i(first.x + x, first.y + y)):
				free[y * width + x] = 1
	pieces = PackedInt32Array()
	pieces.resize(total)
	var open := PackedInt32Array()
	open.resize(total)
	var piece := 0
	# A cell is struck off "free" as it is numbered.
	for start in total:
		if free[start] == 0:
			continue
		piece += 1
		free[start] = 0
		pieces[start] = piece
		open[0] = start
		var waiting := 1
		while waiting > 0:
			waiting -= 1
			var at := open[waiting]
			var x := at % width
			var next := at - 1
			if x > 0 and free[next] == 1:
				free[next] = 0
				pieces[next] = piece
				open[waiting] = next
				waiting += 1
			next = at + 1
			if x < width - 1 and free[next] == 1:
				free[next] = 0
				pieces[next] = piece
				open[waiting] = next
				waiting += 1
			next = at - width
			if next >= 0 and free[next] == 1:
				free[next] = 0
				pieces[next] = piece
				open[waiting] = next
				waiting += 1
			next = at + width
			if next < total and free[next] == 1:
				free[next] = 0
				pieces[next] = piece
				open[waiting] = next
				waiting += 1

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
