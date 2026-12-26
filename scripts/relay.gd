extends Node3D

const Typography = preload("res://scripts/typography.gd")
const MeshKit = preload("res://scripts/mesh_kit.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const RoamingRain = preload("res://scripts/roaming_rain.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
const MAP_PATH := "res://data/maps/relay.json"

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
# Set by a side job run on this ground (see job_site.gd); empty for the story.
var job_id := ""
var objective_at := Vector3.INF
const FAVOUR_PACKAGE := Vector3(0, 1.15, 5.5)
const AMBER := Color(0.92, 0.58, 0.23)
const PANEL := Color(0.075, 0.10, 0.12)
const TRIM := Color(0.29, 0.34, 0.35)
const ACTIVITY := Color(0.17, 0.67, 0.52)
const CABLE := Color(0.19, 0.28, 0.33)
const ACTIVITY_INTERVAL := 0.24
# Guards hold their posts this long, so no entrance is spotted before the player moves.
const OPENING_GRACE := 5.0
var relay_art: Node3D
var activity_materials: Array[StandardMaterial3D] = []
var activity_elapsed := 0.0
var activity_tick := 0

static func spawn_for(route: String) -> Vector3:
	match route:
		"handler":
			return Vector3(-90.0, 0.05, 8.0)
		"rook":
			return Vector3(90.0, 0.05, 8.0)
	return Vector3(0, 0.05, 76.0)

func _ready() -> void:
	if favour_assignment and not Campaign.can_attempt_favour_assignment():
		get_tree().change_scene_to_file.call_deferred("res://scenes/safehouse.tscn")
		return
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	# Only the yard sees it.
	var sky := Sky.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://scripts/night_sky.gdshader")
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = sky
	world.environment.background_color = Color(0.035, 0.05, 0.06)
	world.environment.fog_sky_affect = 0.1
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = LIGHT
	world.environment.ambient_light_energy = 0.7
	SurfaceKit.grade(world.environment, "relay")
	add_child(world)
	# Walls, floors and furniture come from the map; the hall's fine detail is below.
	var map := LevelMap.read(MAP_PATH)
	LevelMap.new().build(self, map, LevelMap.read(map.get("tiles", "")), "Fittings")
	RoamingRain.attach(self, yard_rain(), map.get("interiors", []))
	for z in [-7.0, 0.0, 7.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, 3.2, z)
		lamp.light_color = LIGHT
		lamp.light_energy = 2.8
		lamp.shadow_enabled = z == 0.0 and not GameSettings.light_graphics
		lamp.omni_range = 10.0
		add_child(lamp)
		block(Vector3(0, 3.53, z), Vector3(4, 0.08, 0.18), LIGHT, false, true)
	build_visual_details()
	build_live_infrastructure()
	var route := "" if not job_id.is_empty() else (Campaign.relay_recorded_route if favour_assignment else Campaign.relay_route())
	var spawn := spawn_for(route)
	signage("RELAY CONTROL", Vector3(0, 2.3, -9.7))
	signage("WEST ACCESS" if route == "handler" else ("EAST ACCESS" if route == "rook" else "SOUTH ACCESS"), spawn + Vector3(0, 2.1, 0), 4.5)
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(preload("res://scripts/agent.gd"))
	player.position = spawn
	add_child(player)
	var mission := Node3D.new()
	mission.name = "Mission"
	mission.set_script(preload("res://scripts/mission.gd"))
	mission.set("operation_id", "night_relay" if job_id.is_empty() else job_id)
	mission.set("favour_assignment", favour_assignment)
	mission.set("intel_point", objective_at if not job_id.is_empty() else (FAVOUR_PACKAGE if favour_assignment else DRIVE_POINT))
	mission.set("exit_point", Vector3(spawn.x, 0.65, spawn.z))
	# The favour is someone else's errand: nothing optional on the side.
	mission.set("side_entries", [] if favour_assignment else map.get("side_objectives", []))
	mission.set("alarm_entries", map.get("alarm_panels", []))
	mission.set("supply_entries", map.get("supplies", []))
	mission.set("door_entries", map.get("doors", []))
	mission.set("stash_entries", map.get("stashes", []))
	add_child(mission)
	var guard := CharacterBody3D.new()
	guard.name = "Guard"
	guard.set_script(preload("res://scripts/guard.gd"))
	guard.position = Vector3(0, 0.05, -4)
	var patrol: Array[Vector3] = [Vector3(0, 0, -4), Vector3(0, 0, 6), Vector3(1.5, 0, 6), Vector3(0, 0, 6)]
	guard.set("patrol_points", patrol)
	guard.set("pause_time", OPENING_GRACE)
	add_child(guard)
	var reserve := CharacterBody3D.new()
	reserve.name = "GuardReserve"
	reserve.set_script(preload("res://scripts/guard.gd"))
	reserve.position = Vector3(-6.0, 0.05, 6.0)
	var reserve_patrol: Array[Vector3] = [Vector3(-6, 0, 6), Vector3(-6, 0, -7)]
	reserve.set("patrol_points", reserve_patrol)
	reserve.set("pause_time", OPENING_GRACE)
	add_child(reserve)
	LevelMap.cameras(self, map)
	for entry in map["guards"]:
		add_child(LevelMap.guard(entry))
	populate()
	# Decorative boxes share materials, so they draw in a few batches.
	var fuser := LevelMap.new()
	fuser.fuse_children(self)
	fuser.fuse_children(relay_art)
	build_camera()

# Who else is here tonight, besides the station.
func populate() -> void:
	pass

# The hotel's rain, moved over the yard.
static func yard_rain() -> CPUParticles3D:
	var rain := preload("res://scripts/hotel.gd").street_rain()
	rain.position = Vector3(0, 8.0, 17.2)
	rain.emission_box_extents = Vector3(15.0, 0.4, 15.0)
	return rain

func build_visual_details() -> void:
	# All decorative additions are render-only; the authored collision layout stays intact.
	for side in [-1.0, 1.0]:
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

# Decorative status lamps use three private materials, not gameplay state.
# No dynamic lights, per-indicator timers or mutation of the shared cache.
func _process(delta: float) -> void:
	advance_activity(delta)

func advance_activity(delta: float) -> void:
	if activity_materials.is_empty():
		return
	activity_elapsed += maxf(0.0, delta)
	if activity_elapsed < ACTIVITY_INTERVAL:
		return
	var steps := floori(activity_elapsed / ACTIVITY_INTERVAL)
	activity_elapsed = fmod(activity_elapsed, ACTIVITY_INTERVAL)
	activity_tick = (activity_tick + steps) % 12
	for i in range(activity_materials.size()):
		activity_materials[i].emission_energy_multiplier = activity_strength(activity_tick, i)

static func activity_strength(tick: int, group: int) -> float:
	var slot := posmod(tick + group * 4, 12)
	# Slow, restrained asymmetric activity rather than a strobe.
	return 0.22 if slot in [2, 3, 7] else 0.75

func art_block(at: Vector3, dimensions: Vector3, tint: Color, glow := false) -> Node3D:
	return block(at, dimensions, tint, false, glow, relay_art)

func activity_lamp(at: Vector3, group: int) -> void:
	var housing := art_block(at, Vector3(0.036, 0.035, 0.019), ACTIVITY)
	var mesh := housing.get_child(0) as MeshInstance3D
	mesh.material_override = activity_materials[group]

func build_live_infrastructure() -> void:
	relay_art = Node3D.new()
	relay_art.name = "LiveInfrastructure"
	add_child(relay_art)
	for i in range(3):
		var mat := Kinds.standard()
		mat.albedo_color = ACTIVITY.darkened(0.48)
		mat.emission_enabled = true
		mat.emission = ACTIVITY
		mat.emission_energy_multiplier = activity_strength(0, i)
		activity_materials.append(mat)
	# Overhead trunks and branch cable trays.
	for side in [-1.0, 1.0]:
		art_block(Vector3(side * 3.5, 3.38, 0), Vector3(0.44, 0.12, 19.0), PANEL)
		for edge in [-1.0, 1.0]:
			art_block(Vector3(side * 3.5 + edge * 0.19, 3.28, 0), Vector3(0.035, 0.10, 19.0), TRIM)
		for z in [-3.0, 1.0, 5.0]:
			var x: float = side * 3.5
			# Cable riser attached above the solid cabinet.
			art_block(Vector3(x, 2.77, z), Vector3(0.15, 0.93, 0.17), CABLE)
			art_block(Vector3(x, 2.34, z), Vector3(0.47, 0.08, 0.28), TRIM)
			# Additional module detail on the south-facing cabinet end.
			for i in range(4):
				var y := 0.38 + float(i) * 0.45
				art_block(Vector3(x, y, z + 1.337), Vector3(1.02, 0.30, 0.022), PANEL)
				for k in range(4):
					art_block(Vector3(x - 0.34 + float(k) * 0.105, y, z + 1.353), Vector3(0.064, 0.12, 0.010), TRIM)
				for k in range(3):
					activity_lamp(Vector3(x + 0.18 + float(k) * 0.105, y + 0.045, z + 1.361), (i + k) % 3)
			# Inward-facing ventilation and handles visible from the central aisle.
			var inner_x: float = x - side * 0.672
			art_block(Vector3(inner_x, 1.17, z), Vector3(0.025, 1.86, 2.26), PANEL)
			for k in range(8):
				art_block(Vector3(inner_x - side * 0.021, 0.53 + float(k) * 0.16, z), Vector3(0.012, 0.045, 1.76), TRIM)
			art_block(Vector3(inner_x - side * 0.027, 1.24, z + 0.98), Vector3(0.028, 0.27, 0.06), TRIM)
		# Decorative raised-floor perimeter markers.
		for z in [-7.0, -3.0, 1.0, 5.0, 8.0]:
			art_block(Vector3(side * 6.95, 0.012, z), Vector3(0.55, 0.012, 0.065), TRIM)
	# Abstract signal bars on control wall, deliberately not invented game data.
	for i in range(3):
		var x := -0.88 + float(i) * 0.88
		for k in range(6):
			var height := 0.035 + float((i * 3 + k * 5) % 7) * 0.024
			art_block(Vector3(x - 0.27 + float(k) * 0.105, 1.21 + height * 0.5, -9.385), Vector3(0.045, height, 0.012), ACTIVITY, true)
	var fill := OmniLight3D.new()
	fill.name = "InfrastructureFill"
	fill.position = Vector3(6.6, 2.9, 4.0)
	fill.light_color = Color(0.33, 0.63, 0.79)
	fill.light_energy = 0.65
	fill.omni_range = 4.5
	fill.shadow_enabled = false
	relay_art.add_child(fill)

# Watches the drive console from the north-east corner, sweeping the aisle.
func build_camera() -> void:
	var camera := StaticBody3D.new()
	camera.name = "CCTV-1"
	camera.set_script(preload("res://scripts/security_camera.gd"))
	camera.position = Vector3(2.6, 3.1, -9.6)
	camera.set("base_yaw", PI - 0.43)
	add_child(camera)

func signage(content: String, at: Vector3, hide_within := 0.0) -> void:
	var label := Label3D.new()
	label.text = content
	label.position = at
	label.font_size = 42
	label.font = Typography.HEADING
	label.pixel_size = 0.005
	label.visibility_range_begin = hide_within
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)

func block(at: Vector3, dimensions: Vector3, tint: Color, solid := true, glow := false, parent: Node3D = null) -> Node3D:
	var root := Node3D.new()
	if solid:
		root = StaticBody3D.new()
	root.position = at
	if parent == null:
		add_child(root)
	else:
		parent.add_child(root)
	var mesh := MeshInstance3D.new()
	if not box_mesh_cache.has(dimensions):
		box_mesh_cache[dimensions] = MeshKit.beveled_box(dimensions)
	mesh.mesh = box_mesh_cache[dimensions]
	mesh.material_override = block_material(tint, glow)
	if not solid:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var mat := Kinds.standard()
	mat.albedo_color = tint
	mat.roughness = 0.82 if tint == FLOOR else 0.48
	mat.metallic = 0.25 if tint == RACK or tint == TRIM else 0.0
	if glow:
		mat.emission_enabled = true
		mat.emission = tint
	else:
		SurfaceKit.finish(mat)
	materials[tint] = mat
	return mat
