extends Node3D

# Scene-local immutable resources shared by identical decorative and solid blocks.
var box_mesh_cache: Dictionary = {}
var opaque_material_cache: Dictionary = {}
var emissive_material_cache: Dictionary = {}

const WALL := Color(0.18, 0.21, 0.24)
const FLOOR := Color(0.27, 0.28, 0.29)
const RACK := Color(0.12, 0.16, 0.19)
const LIGHT := Color(0.65, 0.82, 0.75)
const DRIVE_POINT := Vector3(0, 1.15, -8.0)
@export var favour_assignment := false
const FAVOUR_PACKAGE := Vector3(0, 1.15, 5.5)
const AMBER := Color(0.92, 0.58, 0.23)
const PANEL := Color(0.075, 0.10, 0.12)
const TRIM := Color(0.29, 0.34, 0.35)

static func spawn_for(route: String) -> Vector3:
	match route:
		"handler":
			return Vector3(-6.0, 0.05, -4.0)
		"rook":
			return Vector3(6.0, 0.05, -5.5)
	return Vector3(0, 0.05, 8.0)

func _ready() -> void:
	if favour_assignment and not Campaign.can_attempt_favour_assignment():
		get_tree().change_scene_to_file.call_deferred("res://scenes/safehouse.tscn")
		return
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.035, 0.05, 0.06)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = LIGHT
	world.environment.ambient_light_energy = 0.48
	add_child(world)
	block(Vector3(0, -0.15, 0), Vector3(16, 0.3, 20), FLOOR)
	block(Vector3(0, 3.7, 0), Vector3(16, 0.2, 20), WALL)
	for side in [-1.0, 1.0]:
		block(Vector3(side * 8, 1.8, 0), Vector3(0.2, 3.6, 20), WALL)
		block(Vector3(0, 1.8, side * 10), Vector3(16, 3.6, 0.2), WALL)
		for z in [-3.0, 1.0, 5.0]:
			block(Vector3(side * 3.5, 1.15, z), Vector3(1.3, 2.3, 2.6), RACK)
			for y in [0.5, 1.0, 1.5, 2.0]:
				block(Vector3(side * 3.5, y, z + 1.31), Vector3(1.1, 0.06, 0.03), LIGHT, false, true)
		var cover := block(Vector3(side * 2.2, 0.54, -6.0), Vector3(1.6, 1.08, 0.6), RACK)
		cover.add_to_group("low_cover")
	block(Vector3(0, 0.5, -8.7), Vector3(2.4, 1.0, 0.8), RACK)
	for z in [-7.0, 0.0, 7.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, 3.2, z)
		lamp.light_color = LIGHT
		lamp.light_energy = 2.8
		lamp.shadow_enabled = z == 0.0
		lamp.omni_range = 10.0
		add_child(lamp)
		block(Vector3(0, 3.53, z), Vector3(4, 0.08, 0.18), LIGHT, false, true)
	build_visual_details()
	var route := Campaign.relay_recorded_route if favour_assignment else Campaign.relay_route()
	var spawn := spawn_for(route)
	signage("RELAY CONTROL", Vector3(0, 2.3, -9.7))
	signage("WEST ACCESS" if route == "handler" else ("EAST ACCESS" if route == "rook" else "SOUTH ACCESS"), spawn + Vector3(0, 2.1, 0))
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(preload("res://scripts/agent.gd"))
	player.position = spawn
	add_child(player)
	var mission := Node3D.new()
	mission.name = "Mission"
	mission.set_script(preload("res://scripts/mission.gd"))
	mission.set("operation_id", "night_relay")
	mission.set("favour_assignment", favour_assignment)
	mission.set("intel_point", FAVOUR_PACKAGE if favour_assignment else DRIVE_POINT)
	mission.set("exit_point", Vector3(spawn.x, 0.65, spawn.z))
	add_child(mission)
	var guard := CharacterBody3D.new()
	guard.name = "Guard"
	guard.set_script(preload("res://scripts/guard.gd"))
	guard.position = Vector3(0, 0.05, -4)
	var patrol: Array[Vector3] = [Vector3(0, 0, -4), Vector3(0, 0, 6), Vector3(1.5, 0, 6), Vector3(0, 0, 6)]
	guard.set("patrol_points", patrol)
	add_child(guard)
	var reserve := CharacterBody3D.new()
	reserve.name = "GuardReserve"
	reserve.set_script(preload("res://scripts/guard.gd"))
	reserve.position = Vector3(-6.0, 0.05, -7.0)
	var reserve_patrol: Array[Vector3] = [Vector3(-6, 0, -7), Vector3(-6, 0, 6)]
	reserve.set("patrol_points", reserve_patrol)
	add_child(reserve)

func build_visual_details() -> void:
	# All decorative additions are render-only; the authored collision layout stays intact.
	for side in [-1.0, 1.0]:
		block(Vector3(side * 7.86, 0.16, 0), Vector3(0.035, 0.25, 19.6), TRIM, false)
		block(Vector3(side * 7.84, 2.85, 0), Vector3(0.05, 0.12, 19.6), PANEL, false)
		block(Vector3(side * 1.08, 0.008, 0), Vector3(0.045, 0.012, 15.6), AMBER, false)
		for z in [-3.0, 1.0, 5.0]:
			for y in [0.35, 0.72, 1.09, 1.46, 1.83]:
				block(Vector3(side * 3.5, y, z - 1.31), Vector3(1.05, 0.25, 0.025), PANEL, false)
				block(Vector3(side * 3.5 - 0.29, y, z - 1.33), Vector3(0.08, 0.035, 0.018), AMBER, false, true)
				block(Vector3(side * 3.5 + 0.22, y, z - 1.33), Vector3(0.20, 0.025, 0.018), LIGHT, false, true)
			for edge in [-0.59, 0.59]:
				block(Vector3(side * 3.5 + edge, 1.15, z - 1.32), Vector3(0.04, 2.25, 0.035), TRIM, false)
	for z in range(-9, 10, 2):
		block(Vector3(0, 0.004, float(z)), Vector3(15.7, 0.008, 0.018), PANEL, false)
	block(Vector3(0, 1.38, -9.48), Vector3(2.8, 0.72, 0.06), PANEL, false)
	for x in [-0.88, 0.0, 0.88]:
		block(Vector3(x, 1.38, -9.43), Vector3(0.78, 0.49, 0.025), Color(0.15, 0.52, 0.46), false, true)
		for y in [1.29, 1.40, 1.51]:
			block(Vector3(x, y, -9.41), Vector3(0.55, 0.018, 0.01), LIGHT, false, true)
	var accent := OmniLight3D.new()
	accent.name = "RelayControlAccent"
	accent.position = Vector3(0, 2.45, -8.8)
	accent.light_color = AMBER
	accent.light_energy = 0.85
	accent.omni_range = 4.0
	add_child(accent)

func signage(content: String, at: Vector3) -> void:
	var label := Label3D.new()
	label.text = content
	label.position = at
	label.font_size = 42
	label.pixel_size = 0.005
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)

func block(at: Vector3, dimensions: Vector3, tint: Color, solid := true, glow := false) -> Node3D:
	var root := Node3D.new()
	if solid:
		root = StaticBody3D.new()
	root.position = at
	add_child(root)
	var mesh := MeshInstance3D.new()
	if not box_mesh_cache.has(dimensions):
		var geometry := BoxMesh.new()
		geometry.size = dimensions
		box_mesh_cache[dimensions] = geometry
	mesh.mesh = box_mesh_cache[dimensions]
	mesh.material_override = block_material(tint, glow)
	root.add_child(mesh)
	if solid:
		var collider := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = dimensions
		collider.shape = bounds
		root.add_child(collider)
	return root

func block_material(tint: Color, glow: bool) -> StandardMaterial3D:
	var materials := emissive_material_cache if glow else opaque_material_cache
	if materials.has(tint):
		return materials[tint] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.82 if tint == FLOOR else 0.48
	mat.metallic = 0.25 if tint == RACK or tint == TRIM else 0.0
	if glow:
		mat.emission_enabled = true
		mat.emission = tint
	materials[tint] = mat
	return mat
