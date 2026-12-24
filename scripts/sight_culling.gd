class_name SightCulling
extends Node
# A browser gets no occlusion culling: Godot's web templates are built without it, so
# a level is drawn right through its own walls, about twice the draw calls. This does
# that job here. What the level draws is gathered into squares of floor, and a square
# is left out while no straight line reaches it from the camera or from the agent's
# head. The lines are tested against the same walls Godot's occluders are made of, in
# a physics space of their own, so nothing in the game can touch or be hit by it.
#
# Only drawing changes, and only in the renderer: `visible`, layers and colliders stay
# as the game set them. Scenery added after the level has loaded is always drawn.
#
# People walk about, so they are judged one by one, whenever they arrived: a figure
# is some two dozen draws, and most of a level's people are behind a wall.

# Lets a native run try it: tests/sight_culling and the screenshot comparisons.
static var forced := false

const CELL := 6.0
# Close by, everything is drawn: the camera swings and doors open.
const NEAR := 9.0
# A square stays drawn this long after it was last seen.
const LINGER_MS := 700
# Time a rendered frame may spend on it; a whole view is gone over in a few frames.
const BUDGET_USEC := 2000
# Walls do not move, so a square is looked at again only once an eye has.
const SHIFT := 0.3
# Or once this old, in case something in it has been moved meanwhile.
const STALE_MS := 1200
# What is drawn is in no hurry to be questioned: at worst it is drawn a while
# longer. What is left out is looked at again as soon as an eye moves.
const AGAIN_MS := 250
# Walls are taken this much thinner on every side, so a line that grazes one passes.
const SHRINK := 0.12
const SPACING := 2.2
# A camera this near a wall can see through it (its near plane cuts in), so that
# wall hides nothing until the camera moves off.
const PRESSED := 0.45
# Anything wider than this is part of the shell of the level and always drawn.
const TOO_WIDE := 10.0
# The room a person is given: wide enough for a body lying down, and for a step
# out from behind a corner before the next look.
const PERSON := AABB(Vector3(-1.2, 0.0, -1.2), Vector3(2.4, 2.2, 2.4))
const PEOPLE := ["field_security", "civilians", "targets"]
const PERSON_BUDGET_USEC := 1500
# How often someone's meshes are listed again: they pick things up.
const WARDROBE_MS := 1000
# How long a verdict on a person holds: the box round them allows for it.
const PERSON_DRAWN_MS := 250
const PERSON_HIDDEN_MS := 120
# How often the level is asked who is in it.
const ROLL_CALL_MS := 500
# Heights and reach of the points tried on a person, a different set each look: a
# narrow gap one set misses another finds, well within the time they linger.
const LOOKS := [[[1.75, 1.0], 0.6], [[1.55, 0.5], 0.3], [[1.9, 1.3], 0.9]]

class Cell:
	var box: AABB
	var members: Array[GeometryInstance3D] = []
	var placed: Array[Transform3D] = []
	var samples := PackedVector3Array()
	var last_clear := 0
	var seen_at := 0
	var hidden := false
	# Where the eyes were when this was last settled.
	var from := PackedVector3Array()
	var settled_at := 0
	var due := 0

class Person extends Cell:
	var listed_at := -WARDROBE_MS
	var looks := 0

var walls: Array = []
var folk := {}
var turn := 0
var crowd: Array[Node3D] = []
var called_at := -ROLL_CALL_MS
var level: Node3D
var cells: Array[Cell] = []
var space: RID
var bodies: Array[RID] = []
var shapes: Array[RID] = []
var query := PhysicsRayQueryParameters3D.new()
var around := PhysicsShapeQueryParameters3D.new()
var cursor := 0
var waited := 0
var rays := 0

static func needed() -> bool:
	return forced or OS.has_feature("web")

# `boxes` holds [centre, size] of every wall and slab that hides what is behind it.
static func attach(target: Node3D, boxes: Array) -> void:
	var culling := SightCulling.new()
	culling.name = "SightCulling"
	culling.walls = boxes
	culling.level = target
	target.add_child(culling)

func _ready() -> void:
	process_priority = 1000
	space = PhysicsServer3D.space_create()
	PhysicsServer3D.space_set_active(space, true)
	for wall in joined(walls):
		var size: Vector3 = wall[1]
		var half := (size * 0.5 - Vector3.ONE * SHRINK).max(Vector3.ONE * 0.02)
		var shape := PhysicsServer3D.box_shape_create()
		PhysicsServer3D.shape_set_data(shape, half)
		var body := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_add_shape(body, shape)
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, wall[0]))
		PhysicsServer3D.body_set_space(body, space)
		shapes.append(shape)
		bodies.append(body)
	var reach := PhysicsServer3D.sphere_shape_create()
	PhysicsServer3D.shape_set_data(reach, PRESSED + SHRINK)
	shapes.append(reach)
	around.shape_rid = reach
	walls = []

func _exit_tree() -> void:
	for body in bodies:
		PhysicsServer3D.free_rid(body)
	for shape in shapes:
		PhysicsServer3D.free_rid(shape)
	PhysicsServer3D.free_rid(space)
	bodies.clear()
	shapes.clear()

# A wall laid as a row of tiles is one wall: boxes that meet end to end, and agree on
# everything else, become one box, so more of what is behind it is settled at once.
static func joined(boxes: Array) -> Array:
	var result := boxes
	for axis in [0, 2]:
		var rows := {}
		for wall in result:
			var centre: Vector3 = wall[0]
			var size: Vector3 = wall[1]
			centre[axis] = 0.0
			size[axis] = 0.0
			var key := [centre.snapped(Vector3.ONE * 0.01), size.snapped(Vector3.ONE * 0.01)]
			if not rows.has(key):
				rows[key] = []
			rows[key].append(wall)
		result = []
		for row: Array in rows.values():
			row.sort_custom(func(a: Array, b: Array) -> bool: return a[0][axis] < b[0][axis])
			var run: Array = row[0].duplicate()
			for index in range(1, row.size()):
				var wall: Array = row[index]
				var end: float = run[0][axis] + run[1][axis] * 0.5
				if wall[0][axis] - wall[1][axis] * 0.5 <= end + 0.02:
					var start: float = minf(run[0][axis] - run[1][axis] * 0.5, wall[0][axis] - wall[1][axis] * 0.5)
					end = maxf(end, wall[0][axis] + wall[1][axis] * 0.5)
					var centre: Vector3 = run[0]
					var size: Vector3 = run[1]
					centre[axis] = (start + end) * 0.5
					size[axis] = end - start
					run = [centre, size]
				else:
					result.append(run)
					run = wall.duplicate()
			result.append(run)
	return result

# Everything the level draws and will not move about, by square of floor.
func gather() -> void:
	var squares := {}
	var pending: Array[Node] = [level]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		# People walk, cameras sweep and processions go by; rain follows the agent.
		if is_alive(node):
			continue
		pending.append_array(node.get_children())
		var drawn := node as GeometryInstance3D
		# A margin says a shader moves its corners (the lamps' glows and floor
		# reflections): where it ends up is anyone's guess, so it is left alone.
		if drawn == null or drawn.extra_cull_margin > 0.0:
			continue
		var box := drawn.global_transform * drawn.get_aabb()
		if maxf(box.size.x, box.size.z) > TOO_WIDE:
			continue
		var centre := box.get_center()
		var key := Vector2i((Vector2(centre.x, centre.z) / CELL).floor())
		var cell: Cell = squares.get(key)
		if cell == null:
			cell = Cell.new()
			cell.box = box
			squares[key] = cell
		else:
			cell.box = cell.box.merge(box)
		cell.members.append(drawn)
		cell.placed.append(drawn.global_transform)
	for cell: Cell in squares.values():
		cell.samples = sample_points(cell.box)
		cells.append(cell)

# Things that travel on their own. Doors only swing on the spot, and the stale
# re-check lets go of them once they have.
const ALIVE := ["character_visual.gd", "civilian.gd", "contract_target.gd", "procession.gd",
	"feast_band.gd", "fireworks.gd", "security_camera.gd", "training_target.gd"]

static func is_alive(node: Node) -> bool:
	if node is CharacterBody3D or node is RigidBody3D or node is CPUParticles3D or node is GPUParticles3D:
		return true
	var script := node.get_script() as Script
	return script != null and ALIVE.has(script.resource_path.get_file())

# A lattice over the square's box, no coarser than a doorway is wide.
static func sample_points(box: AABB) -> PackedVector3Array:
	var points := PackedVector3Array()
	var across := clampi(ceili(box.size.x / SPACING) + 1, 2, 6)
	var deep := clampi(ceili(box.size.z / SPACING) + 1, 2, 6)
	var high := 2 if box.size.y < 2.5 else 3
	for level_index in range(high):
		# Tops first: they show over low walls and furniture.
		var y := box.end.y - box.size.y * float(level_index) / float(high - 1)
		for i in range(across):
			for k in range(deep):
				points.append(Vector3(box.position.x + box.size.x * float(i) / float(across - 1), y,
					box.position.z + box.size.z * float(k) / float(deep - 1)))
	return points

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if cells.is_empty():
		# Let the level finish building itself first.
		waited += 1
		if waited < 3:
			return
		gather()
		update(camera, 1 << 30)
		update_people(camera, 1 << 30)
		return
	update(camera, BUDGET_USEC)
	update_people(camera, PERSON_BUDGET_USEC)

# Goes on from where it stopped, until the time runs out or every square was looked at.
# What is out of the picture is left drawable (the engine skips it anyway), so a
# quick turn of the camera never shows a hole.
func update(camera: Camera3D, budget_usec: int) -> void:
	var state := PhysicsServer3D.space_get_direct_state(space)
	var eyes := look_from(camera, state)
	var planes := camera.get_frustum()
	var now := Time.get_ticks_msec()
	var until := Time.get_ticks_usec() + budget_usec
	rays = 0
	for step in range(cells.size()):
		if step % 8 == 0 and Time.get_ticks_usec() >= until:
			return
		var cell := cells[cursor]
		cursor = (cursor + 1) % cells.size()
		# The two cheap answers first: a level has hundreds of squares.
		if cell.hidden:
			if settled(cell, eyes) and now - cell.settled_at < STALE_MS:
				continue
		elif now < cell.due:
			continue
		cell.due = now + AGAIN_MS
		if not in_view(cell.box, planes):
			if cell.hidden:
				draw(cell, true)
			cell.from.clear()
			continue
		if in_sight(cell, eyes, state):
			cell.seen_at = now
			if cell.hidden:
				draw(cell, true)
			settle(cell, eyes, now)
		elif not cell.hidden:
			if now - cell.seen_at >= LINGER_MS:
				draw(cell, false)
				settle(cell, eyes, now)
		else:
			release_movers(cell)
			settle(cell, eyes, now)

# The camera and the agent's head; walls the camera is pressed against hide nothing.
func look_from(camera: Camera3D, state: PhysicsDirectSpaceState3D) -> PackedVector3Array:
	var eyes := PackedVector3Array([camera.global_position])
	var agent := level.get_node_or_null("Agent") as Node3D
	if agent != null:
		eyes.append(agent.global_position + Vector3.UP * 1.6)
	around.transform = Transform3D(Basis.IDENTITY, eyes[0])
	var pressed: Array[RID] = []
	for touch in state.intersect_shape(around, 16):
		pressed.append(touch["rid"])
	query.exclude = pressed
	return eyes

# Goes round the people in the level, a few each frame.
func update_people(camera: Camera3D, budget_usec: int) -> void:
	var now := Time.get_ticks_msec()
	if now - called_at >= ROLL_CALL_MS:
		called_at = now
		crowd.clear()
		for group in PEOPLE:
			for node in get_tree().get_nodes_in_group(group):
				if node is Node3D and level.is_ancestor_of(node):
					crowd.append(node)
	if crowd.is_empty():
		return
	var state := PhysicsServer3D.space_get_direct_state(space)
	var eyes := look_from(camera, state)
	var planes := camera.get_frustum()
	var until := Time.get_ticks_usec() + budget_usec
	for step in range(crowd.size()):
		if step % 4 == 0 and Time.get_ticks_usec() >= until:
			return
		turn = (turn + 1) % crowd.size()
		if is_instance_valid(crowd[turn]):
			judge(crowd[turn], eyes, planes, state, now)

func judge(body: Node3D, eyes: PackedVector3Array, planes: Array[Plane], state: PhysicsDirectSpaceState3D, now: int) -> void:
	var person: Person = folk.get(body.get_instance_id())
	if person == null:
		person = Person.new()
		person.seen_at = now
		folk[body.get_instance_id()] = person
	# A verdict holds a while; a hidden one only while nothing has moved far.
	if now < person.due and (not person.hidden or (settled(person, eyes) and person.box.position.distance_squared_to(body.global_position + PERSON.position) < SHIFT * SHIFT)):
		return
	person.box = AABB(body.global_position + PERSON.position, PERSON.size)
	if now - person.listed_at >= WARDROBE_MS:
		list_meshes(person, body)
		person.listed_at = now
		if person.hidden:
			draw(person, false)
	var shown := true
	if in_view(person.box, planes):
		person.samples = person_samples(body.global_position, person.looks)
		person.looks += 1
		person.last_clear %= person.samples.size()
		if in_sight(person, eyes, state):
			person.seen_at = now
		else:
			shown = now - person.seen_at < LINGER_MS
	if shown == person.hidden:
		draw(person, shown)
	person.from = eyes
	person.due = now + (PERSON_DRAWN_MS if shown else PERSON_HIDDEN_MS)

static func person_samples(at: Vector3, look: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	var heights: Array = LOOKS[look % LOOKS.size()][0]
	var reach: float = LOOKS[look % LOOKS.size()][1]
	for height: float in heights:
		for offset in [Vector2.ZERO, Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]:
			points.append(at + Vector3(offset.x * reach, height, offset.y * reach))
	return points

# Only what is solid: a torch beam or a speech bubble may show round a corner.
static func list_meshes(person: Person, body: Node3D) -> void:
	person.members.clear()
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or mesh.mesh.get_surface_count() == 0 or mesh.extra_cull_margin > 0.0:
			continue
		var finish := mesh.get_active_material(0) as StandardMaterial3D
		if finish != null and finish.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not finish.no_depth_test:
			person.members.append(mesh)

static func settle(cell: Cell, eyes: PackedVector3Array, now: int) -> void:
	cell.from = eyes
	cell.settled_at = now

static func in_view(box: AABB, planes: Array[Plane]) -> bool:
	var centre := box.get_center()
	var half := box.size * 0.5
	for plane in planes:
		# The planes face outwards.
		if plane.distance_to(centre) > half.dot(plane.normal.abs()):
			return false
	return true

func settled(cell: Cell, eyes: PackedVector3Array) -> bool:
	if cell.from.size() != eyes.size():
		return false
	for index in range(eyes.size()):
		if cell.from[index].distance_squared_to(eyes[index]) > SHIFT * SHIFT:
			return false
	return true

func in_sight(cell: Cell, eyes: PackedVector3Array, state: PhysicsDirectSpaceState3D) -> bool:
	var doubtful := PackedInt32Array()
	for index in range(eyes.size()):
		var eye := eyes[index]
		if cell.box.grow(NEAR).has_point(eye):
			return true
		# One wall across all eight corners hides the whole box: its shadow has no
		# holes. Walls differing from corner to corner need a closer look.
		var wall := RID()
		var single := true
		query.from = eye
		for corner in range(8):
			query.to = cell.box.get_endpoint(corner)
			rays += 1
			var hit := state.intersect_ray(query)
			if hit.is_empty():
				return true
			if corner == 0:
				wall = hit["rid"]
			elif wall != hit["rid"]:
				single = false
		if not single:
			doubtful.append(index)
	if doubtful.is_empty():
		return false
	var count := cell.samples.size()
	for offset in range(count):
		# The point that was clear last time is most likely clear now.
		var sample := (cell.last_clear + offset) % count
		for index in doubtful:
			query.from = eyes[index]
			query.to = cell.samples[sample]
			rays += 1
			if state.intersect_ray(query).is_empty():
				cell.last_clear = sample
				return true
	return false

# Puts everything back on screen, to be judged again from where the eyes are then.
func reveal_all() -> void:
	for cell in cells:
		if cell.hidden:
			draw(cell, true)
		cell.from.clear()
		cell.due = 0
	for person: Person in folk.values():
		if person.hidden:
			draw(person, true)
		person.due = 0

func draw(cell: Cell, shown: bool) -> void:
	cell.hidden = not shown
	for member in cell.members:
		if is_instance_valid(member) and member.is_inside_tree():
			RenderingServer.instance_set_visible(member.get_instance(), shown and member.is_visible_in_tree())

# Something that has moved since the level loaded (a door, a shoved prop) no longer
# belongs to its square: it is drawn from now on.
func release_movers(cell: Cell) -> void:
	for index in range(cell.members.size() - 1, -1, -1):
		var member := cell.members[index]
		if is_instance_valid(member) and member.is_inside_tree():
			if member.global_transform.is_equal_approx(cell.placed[index]):
				continue
			RenderingServer.instance_set_visible(member.get_instance(), member.is_visible_in_tree())
		cell.members.remove_at(index)
		cell.placed.remove_at(index)

func hidden_squares() -> int:
	var count := 0
	for cell in cells:
		if cell.hidden:
			count += 1
	return count

func hidden_people() -> int:
	var count := 0
	for person: Person in folk.values():
		if person.hidden:
			count += 1
	return count
