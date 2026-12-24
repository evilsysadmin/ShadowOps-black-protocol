class_name ShaderWarmup
extends Node
# A browser builds each shader the first time something uses it, and stops the
# picture while it does: a new corner, the first shot or the police arriving each
# cost a hitch. This draws the whole site once while the loading curtain is up:
# every place, everything still hidden, and stand-ins for what turns up later.

const Police = preload("res://scripts/police_response.gd")
const Effects = preload("res://scripts/effects.gd")
const LevelMap = preload("res://scripts/level_map.gd")
# Side of the square looked down on in one frame, and the height it is seen from;
# the camera sees rather more than the square, so nothing on its edge is missed.
const TILE := 24.0
const HEIGHT := 18.0
const MAX_TILES := 24
const STAND_INS := ["police", "swat", "soldier", "gunner", "sniper", "juggernaut", "rocketeer"]

static var forced := false

var level: Node3D
# Told the share of the drawing that is done, 0 to 1.
var progress: Callable
var frames_drawn := 0
var revealed: Array[Node3D] = []
var stand_ins: Array[Node] = []

static func needed() -> bool:
	return forced or OS.has_feature("web")

# Awaited by whoever holds the curtain; the tree may be paused.
static func run(target: Node3D, on_progress := Callable()) -> void:
	var warm := ShaderWarmup.new()
	warm.level = target
	warm.progress = on_progress
	target.add_child(warm)
	await warm.draw_everything()
	warm.queue_free()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func draw_everything() -> void:
	var tiles := squares()
	if tiles.is_empty():
		return
	var tree := get_tree()
	var before := level.get_viewport().get_camera_3d()
	var camera := Camera3D.new()
	camera.fov = 90.0
	add_child(camera)
	camera.make_current()
	for culler in level.find_children("*", "SightCulling", true, false):
		culler.call("reveal_all")
	add_stand_ins()
	reveal(level)
	# A surface needs a different shader under a lamp, under a torch and under
	# both than it does as the site is lit, so each square is drawn four times.
	var lamp := OmniLight3D.new()
	lamp.omni_range = TILE * 1.5
	lamp.light_energy = 0.1
	var torch := SpotLight3D.new()
	torch.spot_range = TILE * 2.0
	torch.spot_angle = 75.0
	torch.light_energy = 0.1
	add_child(lamp)
	add_child(torch)
	var passes := [[false, false], [true, false], [false, true], [true, true]]
	var total := tiles.size() * passes.size()
	for lit in passes:
		lamp.visible = lit[0]
		torch.visible = lit[1]
		for tile in tiles:
			if progress.is_valid():
				progress.call(float(frames_drawn) / total)
			camera.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(tile.x, HEIGHT, tile.y))
			camera.reset_physics_interpolation()
			lamp.global_position = Vector3(tile.x - 2.0, 4.0, tile.y)
			torch.global_transform = Transform3D(camera.global_transform.basis, Vector3(tile.x + 2.0, 10.0, tile.y))
			await tree.process_frame
			frames_drawn += 1
	for node in revealed:
		if is_instance_valid(node):
			node.visible = false
	revealed.clear()
	for node in stand_ins:
		if is_instance_valid(node):
			node.queue_free()
	stand_ins.clear()
	if is_instance_valid(before):
		before.make_current()
	await tree.process_frame

# The middle of every square of ground that has something on it.
func squares() -> Array[Vector2]:
	var side := TILE
	while true:
		var found := {}
		for node in level.find_children("*", "MeshInstance3D", true, false):
			var at: Vector3 = (node as Node3D).global_position
			found[Vector2i(floori(at.x / side), floori(at.z / side))] = true
		if found.size() <= MAX_TILES:
			var middles: Array[Vector2] = []
			for key in found:
				middles.append((Vector2(key) + Vector2(0.5, 0.5)) * side)
			return middles
		side *= 1.5
	return []

# Muzzle flashes, marks and the way out are hidden until they are needed.
func reveal(node: Node) -> void:
	for child in node.get_children():
		if child == self:
			continue
		if child is Node3D and not (child as Node3D).visible:
			(child as Node3D).visible = true
			revealed.append(child)
		reveal(child)

# What is not on the site yet: effects, the vehicles and whoever steps out of them.
func add_stand_ins() -> void:
	var agent := level.get_node_or_null("Agent") as Node3D
	if agent == null or level.get_node_or_null("Mission") == null:
		return
	var at := agent.global_position
	var seen := level.get_child_count()
	Effects.sparks(level, at + Vector3(1, 1, -2), Vector3.UP)
	Effects.puff(level, at + Vector3(-1, 0, -2))
	Effects.pickup(level, at + Vector3(0, 1, -2))
	for i in range(seen, level.get_child_count()):
		var burst := level.get_child(i)
		# Particles stand still in a paused tree and would not be drawn at all.
		burst.process_mode = Node.PROCESS_MODE_ALWAYS
		stand_ins.append(burst)
	var streak := Effects.tracer(level, at + Vector3(-2, 1, -3), at + Vector3(2, 1, -3), Color(1.0, 0.82, 0.45), 30.0)
	if streak != null:
		stand_ins.append(streak)
	var motor := Police.new()
	add_child(motor)
	motor.build_materials()
	var parked := 0.0
	for kind in ["police", "swat", "soldier"]:
		motor.build_car(at + Vector3(parked, 0, -6), 0.0, kind)
		parked += 3.0
	for i in STAND_INS.size():
		var spot := at + Vector3(float(i) - 3.0, 0.05, -3.5)
		var officer := LevelMap.guard({"name": "Warmup%d" % i, "kind": STAND_INS[i], "at": [spot.x, spot.y, spot.z], "patrol": [[spot.x, spot.z]]})
		officer.set_meta("reinforcement", true)
		level.add_child(officer)
		stand_ins.append(officer)
