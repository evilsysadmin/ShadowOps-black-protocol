extends Node3D

const Typography = preload("res://scripts/typography.gd")
const MeshKit = preload("res://scripts/mesh_kit.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const RoamingRain = preload("res://scripts/roaming_rain.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
const MAP_PATH := "res://data/maps/archive.json"

# Scene-local immutable resources shared by identical decorative and solid blocks.
var box_mesh_cache: Dictionary = {}
var opaque_material_cache: Dictionary = {}
var emissive_material_cache: Dictionary = {}

const STONE := Color(0.21, 0.25, 0.28)
const STEEL := Color(0.14, 0.19, 0.22)
const LIGHT := Color(0.57, 0.82, 0.87)
const PAPER := Color(0.63, 0.59, 0.47)
const FOLDER := Color(0.35, 0.30, 0.23)
const BRONZE := Color(0.61, 0.47, 0.29)
const GRAPHITE := Color(0.075, 0.10, 0.12)
const CONDUIT := Color(0.34, 0.38, 0.39)
const SAFETY_AMBER := Color(0.90, 0.59, 0.20)
var archive_art: Node3D
# Outside the walls: the west service gate for the shared route, the main gate for the independent one.
const ASSISTED_SPAWN := Vector3(-86.0, 0.05, 10.0)
const INDEPENDENT_SPAWN := Vector3(0.0, 0.05, 70.0)
const LEDGER_POINT := Vector3(-3.0, 1.10, -5.75)

# What job is on tonight, and where it points; a contract run in the same building changes both.
var job_id := "silent_archive"
var objective_at := LEDGER_POINT

func _ready() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	var sky := Sky.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://scripts/night_sky.gdshader")
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = sky
	world.environment.background_color = Color(0.04, 0.06, 0.08)
	world.environment.fog_sky_affect = 0.1
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = LIGHT
	world.environment.ambient_light_energy = 0.68
	SurfaceKit.grade(world.environment, "archive")
	add_child(world)
	# Walls, floors and furniture come from the map; the vault's fine detail is below.
	var map := LevelMap.read(MAP_PATH)
	LevelMap.new().build(self, map, LevelMap.read(map.get("tiles", "")), "Fittings")
	var spawn_point := ASSISTED_SPAWN if Campaign.intel_choice == "share" else INDEPENDENT_SPAWN
	var rain := preload("res://scripts/hotel.gd").street_rain()
	rain.position = Vector3(spawn_point.x, 8.0, spawn_point.z)
	RoamingRain.attach(self, rain, map.get("interiors", []))
	for z in [-6.0, 0.0, 6.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 3.0, z)
		light.light_color = LIGHT
		light.light_energy = 2.8
		light.shadow_enabled = z == 0.0 and not GameSettings.light_graphics
		light.omni_range = 9.0
		add_child(light)
		block(Vector3(0, 3.32, z), Vector3(3.0, 0.07, 0.17), LIGHT, false, true)
	build_visual_details()
	build_restricted_facility_art()
	build_concrete(map["concrete"])
	var assisted := Campaign.intel_choice == "share"
	var spawn := ASSISTED_SPAWN if assisted else INDEPENDENT_SPAWN
	add_wayfinding(assisted)
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(preload("res://scripts/agent.gd"))
	player.position = spawn
	add_child(player)
	var mission := Node3D.new()
	mission.name = "Mission"
	mission.set_script(preload("res://scripts/mission.gd"))
	mission.set("operation_id", job_id)
	mission.set("intel_point", objective_at)
	mission.set("exit_point", Vector3(spawn.x, 0.65, spawn.z))
	mission.set("side_entries", map.get("side_objectives", []))
	mission.set("alarm_entries", map.get("alarm_panels", []))
	mission.set("supply_entries", map.get("supplies", []))
	mission.set("door_entries", map.get("doors", []))
	mission.set("stash_entries", map.get("stashes", []))
	add_child(mission)
	var guard := CharacterBody3D.new()
	guard.name = "Guard"
	guard.set_script(preload("res://scripts/guard.gd"))
	guard.position = Vector3(0, 0.05, -6)
	var route: Array[Vector3] = [Vector3(0, 0, -6), Vector3(0, 0, 5), Vector3(2, 0, 5), Vector3(0, 0, 5)]
	guard.set("patrol_points", route)
	add_child(guard)
	LevelMap.cameras(self, map)
	for entry in map["guards"]:
		add_child(LevelMap.guard(entry))
	populate()
	var fuser := LevelMap.new()
	fuser.fuse_children(self)
	fuser.fuse_children(archive_art)

# Who else is here tonight, besides the house.
func populate() -> void:
	pass

func build_visual_details() -> void:
	# Archive shelves remain solid; thin face panels and labels are decorative only.
	for x in [-4.4, 4.4]:
		for z in [-1.8, 1.8]:
			var front: float = x - signf(x) * 0.51
			for y in [0.4, 1.0, 1.6]:
				for i in range(5):
					var file_z: float = z - 0.96 + float(i) * 0.48
					var tint := PAPER if i % 2 == 0 else FOLDER
					block(Vector3(front, y + 0.23, file_z), Vector3(0.035, 0.35, 0.39), tint, false)
					block(Vector3(front - signf(x) * 0.024, y + 0.27, file_z), Vector3(0.012, 0.055, 0.22), BRONZE, false)
			for edge in [-1.20, 1.20]:
				block(Vector3(front, 1.05, z + edge), Vector3(0.045, 2.08, 0.06), STEEL, false)
	for z in range(-8, 9, 2):
		block(Vector3(0, 0.004, float(z)), Vector3(13.7, 0.008, 0.025), STEEL, false)
	block(Vector3(-3.0, 1.02, -6.4), Vector3(1.84, 0.025, 0.77), FOLDER, false)
	block(Vector3(-3.58, 1.06, -6.37), Vector3(0.34, 0.04, 0.27), PAPER, false)
	var accent := OmniLight3D.new()
	accent.name = "RecordsAccent"
	accent.position = Vector3(-3.0, 2.45, -6.4)
	accent.light_color = Color(1.0, 0.74, 0.43)
	accent.light_energy = 0.75
	accent.omni_range = 3.8
	add_child(accent)

# Deterministic concrete surface with panel joints, aggregate and scuffing.
static func concrete_image() -> Image:
	var image := Image.create(192, 256, false, Image.FORMAT_RGB8)
	for y in range(256):
		for x in range(192):
			var aggregate := float((x * 73 + y * 151 + x * y * 17) % 37) / 37.0
			var cloud := sin(float(x) * 0.071 + float(y) * 0.023) * sin(float(y) * 0.043) * 0.025
			var tone := 0.25 + aggregate * 0.045 + cloud
			if x % 48 == 0 or y % 64 == 0:
				tone *= 0.64
			image.set_pixel(x, y, Color(tone * 0.91, tone, tone * 1.04))
	image.generate_mipmaps()
	return image

# The same concrete over the wing floors, at the vault's grain.
func build_concrete(rects: Array) -> void:
	var vault := archive_art.get_node("ConcreteSurface") as MeshInstance3D
	for rect in rects:
		var surface := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(rect[2], rect[3])
		surface.mesh = plane
		var material := vault.material_override.duplicate() as StandardMaterial3D
		material.uv1_scale = Vector3(plane.size.x / 13.72, plane.size.y / 17.72, 1.0)
		surface.material_override = material
		surface.position = Vector3(rect[0], 0.002, rect[1])
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		archive_art.add_child(surface)

func art_block(at: Vector3, dimensions: Vector3, tint: Color, glow := false) -> Node3D:
	return block(at, dimensions, tint, false, glow, archive_art)

func art_sign(message: String, at: Vector3, yaw: float, size: int = 36) -> void:
	var label := Label3D.new()
	label.text = message
	label.position = at
	label.rotation.y = yaw
	label.font_size = size
	label.pixel_size = 0.004
	label.modulate = Color(0.74, 0.81, 0.82)
	label.outline_size = 0
	archive_art.add_child(label)

func build_restricted_facility_art() -> void:
	archive_art = Node3D.new()
	archive_art.name = "RestrictedFacilityArt"
	add_child(archive_art)
	var floor_visual := MeshInstance3D.new()
	floor_visual.name = "ConcreteSurface"
	var plane := PlaneMesh.new()
	plane.size = Vector2(13.72, 17.72)
	floor_visual.mesh = plane
	var concrete := Kinds.standard()
	concrete.albedo_texture = ImageTexture.create_from_image(concrete_image())
	concrete.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	concrete.roughness = 0.94
	floor_visual.material_override = concrete
	floor_visual.position.y = 0.002
	floor_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	archive_art.add_child(floor_visual)
	# Overhead cable trays and cross braces remain above the playable volume.
	for side in [-1.0, 1.0]:
		art_block(Vector3(side * 2.7, 3.21, 0), Vector3(0.33, 0.12, 17.5), GRAPHITE)
		for edge in [-1.0, 1.0]:
			art_block(Vector3(side * 2.7 + edge * 0.125, 3.12, 0), Vector3(0.035, 0.07, 17.5), CONDUIT)
		for z in [-6.0, -3.0, 0.0, 3.0, 6.0]:
			art_block(Vector3(side * 2.7, 3.36, z), Vector3(0.55, 0.13, 0.12), STEEL)
		# Wall expansion joints, electrical conduits and ventilation panels.
		for z in [-6.2, 0.0, 8.0]:
			art_block(Vector3(side * 6.80, 1.95, z), Vector3(0.06, 1.22, 1.05), GRAPHITE)
			for i in range(7):
				art_block(Vector3(side * 6.755, 1.52 + float(i) * 0.14, z), Vector3(0.025, 0.045, 0.88), CONDUIT)
		# Continuous edge guides are decorative, not stealth cues.
		art_block(Vector3(side * 1.42, 0.009, 0), Vector3(0.045, 0.008, 16.8), SAFETY_AMBER)
	# Recessed-looking shelf end plates distinguish each storage bank.
	for side in [-1.0, 1.0]:
		for z in [-1.8, 1.8]:
			var x: float = side * 4.4
			var end_z: float = z + 1.268
			art_block(Vector3(x, 1.08, end_z), Vector3(0.88, 1.96, 0.025), GRAPHITE)
			art_block(Vector3(x, 1.76, end_z + 0.019), Vector3(0.67, 0.27, 0.018), CONDUIT)
			var bank := "A" if side < 0.0 else "B"
			art_sign(bank + ("-01" if z < 0.0 else "-02"), Vector3(x, 1.76, end_z + 0.033), 0.0, 34)
			for i in range(5):
				art_block(Vector3(x - 0.27 + float(i) * 0.135, 0.45, end_z + 0.020), Vector3(0.05, 0.31, 0.015), BRONZE)
	# Restricted records wall: plaque, filing drawers and amber task light fixture.
	art_block(Vector3(-3.0, 2.25, -8.83), Vector3(3.1, 0.68, 0.055), GRAPHITE)
	art_sign("RESTRICTED  /  RECORDS DIVISION", Vector3(-3.0, 2.25, -8.79), 0.0, 38)
	for x in [-3.66, -3.0, -2.34]:
		art_block(Vector3(x, 0.53, -5.937), Vector3(0.57, 0.65, 0.026), GRAPHITE)
		art_block(Vector3(x, 0.65, -5.915), Vector3(0.23, 0.045, 0.023), CONDUIT)
	art_block(Vector3(-3.0, 3.16, -6.4), Vector3(1.15, 0.08, 0.25), GRAPHITE)
	art_block(Vector3(-3.0, 3.105, -6.4), Vector3(0.92, 0.025, 0.12), SAFETY_AMBER, true)
	var fill := OmniLight3D.new()
	fill.name = "ArchiveServiceFill"
	fill.position = Vector3(5.9, 2.65, 5.7)
	fill.light_color = Color(0.38, 0.59, 0.78)
	fill.light_energy = 0.72
	fill.omni_range = 4.4
	fill.shadow_enabled = false
	archive_art.add_child(fill)

func add_wayfinding(assisted: bool) -> void:
	var entry := Label3D.new()
	entry.text = "SERVICE ACCESS" if assisted else "MAIN ACCESS"
	entry.position = (ASSISTED_SPAWN if assisted else INDEPENDENT_SPAWN) + Vector3(0, 2.15, 0)
	entry.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	entry.font_size = 36
	entry.font = Typography.HEADING
	entry.pixel_size = 0.004
	entry.visibility_range_begin = 4.5
	add_child(entry)
	var records := Label3D.new()
	records.text = "RECORDS / B-02"
	records.position = Vector3(-3.0, 1.72, -6.9)
	records.font_size = 48
	records.font = Typography.HEADING
	records.pixel_size = 0.006
	add_child(records)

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
	mat.roughness = 0.92 if tint == PAPER or tint == FOLDER else 0.72
	mat.metallic = 0.2 if tint == STEEL or tint == BRONZE else 0.0
	if glow:
		mat.emission_enabled = true
		mat.emission = tint
	else:
		SurfaceKit.finish(mat)
	materials[tint] = mat
	return mat
