extends Node3D

const MeshKit = preload("res://scripts/mesh_kit.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")

# Scene-local immutable resources shared by identical decorative and solid blocks.
var box_mesh_cache: Dictionary = {}
var opaque_material_cache: Dictionary = {}

const TERMINAL := Vector3(0, 1.25, -3.0)
const DOSSIER := Vector3(2.65, 1.25, -3.6)
const ARMORY := Vector3(-2.65, 1.25, -3.6)
const LOCKERS := Vector3(2.95, 1.25, 1.0)
const BED := Vector3(-2.2, 1.25, 1.5)
const Hideout = preload("res://scripts/hideout.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const Reputation = preload("res://scripts/reputation.gd")
const SET_MAP := "res://data/maps/safehouse.json"
const PLATE := Color(0.06, 0.09, 0.10)
const TAPE := Color(0.45, 0.42, 0.30)
const WALL := Color(0.34, 0.34, 0.33)
# Flat paint: the joists across it give it its scale.
const CEILING := Color(0.185, 0.215, 0.245)
const WOOD := Color(0.29, 0.19, 0.13)
const BRASS := Color(0.60, 0.43, 0.23)
const TEAL := Color(0.24, 0.70, 0.64)
const AMBER := Color(0.92, 0.65, 0.29)
const INK := Color(0.055, 0.075, 0.085)
const PAPER := Color(0.72, 0.69, 0.57)
var station_lights: Array[MeshInstance3D] = []
var active_station_index := -2
var player: CharacterBody3D
var prompt: Label
var requested := false

func _ready() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.06, 0.08, 0.11)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.66, 0.76, 0.88)
	world.environment.ambient_light_energy = 0.38
	SurfaceKit.grade(world.environment)
	add_child(world)
	block(Vector3(0, -0.15, 0), Vector3(8, 0.3, 10), WOOD)
	block(Vector3(0, 3.2, 0), Vector3(8, 0.2, 10), CEILING)
	for side in [-1.0, 1.0]:
		block(Vector3(side * 4, 1.6, 0), Vector3(0.2, 3.2, 10), WALL)
		block(Vector3(0, 1.6, side * 5), Vector3(8, 3.2, 0.2), WALL)
	for z in [-2.5, 2.5]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 2.7, z)
		light.light_color = Color(1.0, 0.78, 0.52)
		light.light_energy = 1.9
		light.shadow_enabled = z < 0.0
		light.omni_range = 7.0
		add_child(light)
	build_set()
	# What a station is called: stencilled on a plate once it exists, scrawled on
	# a taped-up note while it is still only a plan.
	wall_sign("ARMORY" if Hideout.has("armory_bench") else "EMPTY CORNER", -2.65, 2.28, Hideout.has("armory_bench"))
	wall_sign("FIELD RECORDS" if Hideout.has("records_board") else "BARE WALL", 2.65, 2.28, Hideout.has("records_board"))
	wall_sign("OPERATIONS", 0.0, 2.84, true)
	build_station_lights()
	build_nocturnal_details()
	var ambience := preload("res://scripts/scene_ambience.gd").new()
	ambience.name = "SceneAmbience"
	ambience.position = Vector3(0, 2.5, -3.2)
	add_child(ambience)
	player = CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(preload("res://scripts/agent.gd"))
	player.set("field_mode", false)
	player.position = Vector3(0, 0.05, 2)
	add_child(player)
	var hud := CanvasLayer.new()
	hud.layer = 2
	add_child(hud)
	var dossier := Label.new()
	dossier.position = Vector2(24, 90)
	dossier.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dossier.text = "CAMPAIGN | Trust %+d | Leverage %+d" % [Campaign.handler_trust(), Campaign.independent_leverage()]
	if not Campaign.specialization.is_empty():
		dossier.text += " | " + Campaign.specialization.capitalize()
	Reputation.ensure()
	if Reputation.heat > 0:
		dossier.text += " | Name: %s (clients hold back %d%%)" % [Reputation.name_for(Reputation.heat), roundi(Reputation.cut_for(Reputation.heat) * 100.0)]
	hud.add_child(dossier)
	prompt = Label.new()
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -420
	prompt.offset_right = 420
	prompt.offset_top = -70
	prompt.offset_bottom = -20
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_font_size_override("font_size", 22)

# Furniture and clutter are level data (tools/build_safehouse.py). Entries tagged
# "when" or "unless" follow what has been bought for the hideout.
func build_set() -> void:
	var map := LevelMap.read(SET_MAP)
	var shown: Array = []
	for entry in map.get("place", []):
		if entry.has("when") and not Hideout.has(entry["when"]):
			continue
		if entry.has("unless") and Hideout.has(entry["unless"]):
			continue
		shown.append(entry)
	map["place"] = shown
	LevelMap.new().build(self, map, LevelMap.read(map.get("tiles", "")), "SafehouseSet")

func wall_sign(text: String, x: float, y: float, fixed: bool) -> void:
	var width := 0.11 * float(text.length()) + 0.14
	block(Vector3(x, y, -4.885), Vector3(width, 0.22, 0.02), PLATE if fixed else PAPER, false)
	for side in [-1.0, 1.0]:
		var corner := Vector3(x + side * (width * 0.5 - 0.05), y + 0.075 * (1.0 if fixed else 1.45), -4.872)
		block(corner, Vector3(0.025, 0.025, 0.008) if fixed else Vector3(0.11, 0.06, 0.006), BRASS if fixed else TAPE, false)
	var label := Label3D.new()
	label.text = text
	label.position = Vector3(x, y, -4.868)
	label.font_size = 30
	label.pixel_size = 0.0045
	label.outline_size = 0
	label.double_sided = false
	label.modulate = PAPER if fixed else INK
	add_child(label)

func build_station_lights() -> void:
	for x in [-2.65, 0.0, 2.65]:
		var marker := MeshInstance3D.new()
		var shape := BoxMesh.new()
		shape.size = Vector3(0.18, 0.022, 0.016)
		marker.mesh = shape
		var material := StandardMaterial3D.new()
		material.albedo_color = TEAL
		material.emission_enabled = true
		material.emission = TEAL
		marker.material_override = material
		# A little lamp under each station's name.
		marker.position = Vector3(x, 2.13 if x != 0.0 else 2.705, -4.875)
		add_child(marker)
		station_lights.append(marker)
	var accent := OmniLight3D.new()
	accent.name = "OperationsAccent"
	accent.position = Vector3(0, 2.15, -3.9)
	accent.light_color = TEAL
	accent.light_energy = 0.45
	accent.omni_range = 3.5
	add_child(accent)

# Original generated floor texture: deterministic, no network or asset imports.
static func parquet_image() -> Image:
	var image := Image.create(128, 160, false, Image.FORMAT_RGB8)
	for y in range(160):
		for x in range(128):
			var row := floori(float(y) / 8.0)
			var plank := floori(float(x + (row % 3) * 13) / 39.0)
			var longitudinal := (x + (row % 3) * 13) % 39
			var grain := float((y * 17 + floori(float(x) / 7.0) * 11 + row * 23) % 19) / 19.0
			var tone := float((row * 13 + plank * 7) % 9) * 0.009
			var wood := Color(0.30 + tone + grain * 0.035, 0.19 + tone * 0.7 + grain * 0.022, 0.115 + tone * 0.45)
			if y % 8 == 0 or longitudinal == 0:
				wood = wood.darkened(0.48)
			image.set_pixel(x, y, wood)
	image.generate_mipmaps()
	return image

func build_nocturnal_details() -> void:
	# Presentation-only: no new StaticBody3D or physics shapes.
	var art_details := Node3D.new()
	art_details.name = "NocturnalDetails"
	add_child(art_details)
	var floor_visual := MeshInstance3D.new()
	floor_visual.name = "Parquet"
	var plane := PlaneMesh.new()
	plane.size = Vector2(7.78, 9.78)
	floor_visual.mesh = plane
	var wood_material := StandardMaterial3D.new()
	wood_material.albedo_texture = ImageTexture.create_from_image(parquet_image())
	# Laid three times over, so a board is the size of a board.
	wood_material.uv1_scale = Vector3(3.0, 3.0, 1.0)
	wood_material.albedo_color = Color(0.82, 0.80, 0.80)
	wood_material.roughness = 0.62
	wood_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	floor_visual.material_override = wood_material
	floor_visual.position.y = 0.001
	floor_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art_details.add_child(floor_visual)
	var moon := OmniLight3D.new()
	moon.name = "WindowBlueFill"
	moon.position = Vector3(-3.30, 2.25, 1.4)
	moon.light_color = Color(0.43, 0.64, 0.94)
	moon.light_energy = 0.92
	moon.omni_range = 4.6
	art_details.add_child(moon)
	var desk_light := OmniLight3D.new()
	desk_light.name = "DeskLamp"
	desk_light.position = Vector3(0.95, 1.46, -3.80)
	desk_light.light_color = Color(1.0, 0.75, 0.42)
	desk_light.light_energy = 0.8
	desk_light.omni_range = 1.8
	art_details.add_child(desk_light)

func update_station_lights(active: int) -> void:
	if active_station_index == active:
		return
	active_station_index = active
	for i in range(station_lights.size()):
		var material := station_lights[i].material_override as StandardMaterial3D
		material.emission = AMBER if i == active else TEAL
		material.albedo_color = material.emission

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		requested = true

func _physics_process(_delta: float) -> void:
	var origin := player.global_position + Vector3(0, 1.25, 0)
	var operations_distance := origin.distance_to(TERMINAL)
	var dossier_distance := origin.distance_to(DOSSIER)
	var armory_distance := origin.distance_to(ARMORY)
	var locker_distance := origin.distance_to(LOCKERS)
	var bed_distance := origin.distance_to(BED)
	var destination := ""
	var active_station := -1
	var has_bench := Hideout.has("armory_bench")
	var has_board := Hideout.has("records_board")
	prompt.text = "Approach operations, your locker or the bed"
	if has_bench or has_board:
		prompt.text = "Approach operations, field records, armory, your locker or the bed"
	if bed_distance <= 1.5 and bed_distance < minf(locker_distance, operations_distance):
		prompt.text = "[E] The bed: fit out the place"
		destination = "res://scenes/hideout.tscn"
	elif locker_distance <= 1.45 and locker_distance < minf(minf(operations_distance, dossier_distance), armory_distance):
		prompt.text = "[E] Footlocker" if not has_bench else "[E] Locker"
		destination = "res://scenes/locker.tscn"
	elif armory_distance <= 1.65 and armory_distance < minf(operations_distance, dossier_distance):
		if has_bench:
			active_station = 0
			prompt.text = "[E] Armory"
			destination = "res://scenes/armory.tscn"
		else:
			prompt.text = "An empty corner. Buy a bench from the bed."
	elif dossier_distance <= 1.65 and dossier_distance < operations_distance:
		if has_board:
			active_station = 2
			prompt.text = "[E] Field records"
			destination = "res://scenes/dossier.tscn"
		else:
			prompt.text = "Bare wall. Pin up a board from the bed."
	elif operations_distance <= 1.65:
		active_station = 1
		prompt.text = "[E] Operations terminal"
		destination = "res://scenes/briefing.tscn"
	update_station_lights(active_station)
	if requested and not destination.is_empty() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		requested = false
		var result := SceneTransition.request(destination, navigation_failed)
		if result != OK:
			navigation_failed(result)
		return
	requested = false

func navigation_failed(_result: int) -> void:
	prompt.text = "Unable to open station. Try again."

func block(at: Vector3, dimensions: Vector3, tint: Color, solid := true) -> void:
	var root := Node3D.new()
	if solid:
		root = StaticBody3D.new()
	root.position = at
	add_child(root)
	var mesh := MeshInstance3D.new()
	if not box_mesh_cache.has(dimensions):
		box_mesh_cache[dimensions] = MeshKit.beveled_box(dimensions)
	mesh.mesh = box_mesh_cache[dimensions]
	mesh.material_override = block_material(tint)
	if not solid:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh)
	if solid:
		var collider := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = dimensions
		collider.shape = bounds
		root.add_child(collider)

func block_material(tint: Color) -> StandardMaterial3D:
	if opaque_material_cache.has(tint):
		return opaque_material_cache[tint] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.85 if tint == WOOD or tint == WALL else 0.6
	mat.metallic = 0.25 if tint == BRASS else 0.0
	var surface := ""
	if tint == WOOD:
		surface = "wood_planks"
	elif tint == WALL:
		surface = "brick"
	# The ceiling stays flat paint: any grain reads as cloud overhead.
	if tint != CEILING:
		SurfaceKit.finish(mat, surface)
	opaque_material_cache[tint] = mat
	return mat
