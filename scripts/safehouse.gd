extends Node3D

const MeshKit = preload("res://scripts/mesh_kit.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")

# Scene-local immutable resources shared by identical decorative and solid blocks.
var box_mesh_cache: Dictionary = {}
var opaque_material_cache: Dictionary = {}
var emissive_material_cache: Dictionary = {}

const TERMINAL := Vector3(0, 1.25, -3.0)
const DOSSIER := Vector3(2.65, 1.25, -3.6)
const ARMORY := Vector3(-2.65, 1.25, -3.6)
const LOCKERS := Vector3(2.95, 1.25, 1.0)
const BED := Vector3(-2.2, 1.25, 1.5)
const Hideout = preload("res://scripts/hideout.gd")
const WALL := Color(0.19, 0.22, 0.25)
# Same paint as the walls but smooth: the plaster texture stretched across a 10 m slab reads as smears.
const CEILING := Color(0.185, 0.215, 0.245)
const WOOD := Color(0.29, 0.19, 0.13)
const METAL := Color(0.13, 0.17, 0.19)
const BRASS := Color(0.60, 0.43, 0.23)
const TEAL := Color(0.24, 0.70, 0.64)
const AMBER := Color(0.92, 0.65, 0.29)
const NIGHT_GLASS := Color(0.035, 0.075, 0.12)
const INK := Color(0.055, 0.075, 0.085)
const PAPER := Color(0.72, 0.69, 0.57)
var art_details: Node3D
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
	block(Vector3(0, 0.52, -3.65), Vector3(2.5, 1.04, 0.95), METAL)
	block(Vector3(0, 1.08, -3.65), Vector3(2.65, 0.10, 1.05), WOOD)
	block(Vector3(0, 1.38, -3.75), Vector3(0.85, 0.5, 0.12), METAL, false)
	block(Vector3(0, 1.38, -3.68), Vector3(0.75, 0.4, 0.02), Color(0.18, 0.65, 0.62), false, true)
	block(Vector3(-2.9, 0.36, 1.5), Vector3(1.1, 0.72, 2.4), Color(0.18, 0.27, 0.28))
	block(Vector3(-3.38, 0.86, 1.5), Vector3(0.22, 0.7, 2.4), Color(0.18, 0.27, 0.28))
	block(Vector3(2.95, 0.95, -1.4), Vector3(1.1, 1.9, 1.6), METAL)
	block(Vector3(2.95, 0.95, 1.0), Vector3(1.1, 1.9, 1.6), METAL)
	block(Vector3(0, 0.02, 0), Vector3(2.8, 0.03, 4.0), Color(0.11, 0.19, 0.20), false)
	for z in [-2.5, 2.5]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 2.85, z)
		light.light_color = Color(1.0, 0.78, 0.52)
		light.light_energy = 1.9
		light.shadow_enabled = z < 0.0
		light.omni_range = 7.0
		add_child(light)
		block(Vector3(0, 3.04, z), Vector3(2.0, 0.08, 0.15), Color(1.0, 0.78, 0.52), false, true)
	block(Vector3(2.65, 0.52, -4.25), Vector3(1.55, 1.04, 0.8), METAL)
	block(Vector3(2.65, 1.18, -4.32), Vector3(1.35, 0.26, 0.10), Color(0.18, 0.55, 0.52), false, true)
	block(Vector3(-2.65, 0.52, -4.25), Vector3(1.55, 1.04, 0.8), METAL)
	block(Vector3(-2.65, 1.16, -4.25), Vector3(1.4, 0.2, 0.55), Color(0.36, 0.40, 0.35), false)
	var armory_sign := Label3D.new()
	armory_sign.text = "ARMORY" if Hideout.has("armory_bench") else "EMPTY CORNER"
	armory_sign.position = Vector3(-2.65, 2.05, -4.72)
	armory_sign.font_size = 36
	armory_sign.pixel_size = 0.004
	add_child(armory_sign)
	var dossier_sign := Label3D.new()
	dossier_sign.text = "FIELD RECORDS" if Hideout.has("records_board") else "BARE WALL"
	dossier_sign.position = Vector3(2.65, 2.05, -4.72)
	dossier_sign.font_size = 36
	dossier_sign.pixel_size = 0.004
	add_child(dossier_sign)
	var sign_label := Label3D.new()
	sign_label.text = "OPERATIONS"
	sign_label.position = Vector3(0, 2.25, -4.75)
	sign_label.font_size = 54
	sign_label.pixel_size = 0.006
	add_child(sign_label)
	build_visual_details()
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
	hud.add_child(dossier)
	prompt = Label.new()
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -260
	prompt.offset_right = 260
	prompt.offset_top = -70
	prompt.offset_bottom = -20
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_font_size_override("font_size", 22)

func build_visual_details() -> void:
	# Render-only details, attached to the existing walls and furniture.
	for side in [-1.0, 1.0]:
		block(Vector3(side * 3.87, 0.18, 0), Vector3(0.04, 0.25, 9.7), WOOD, false)
		block(Vector3(side * 3.86, 2.65, 0), Vector3(0.04, 0.08, 9.7), BRASS, false)
		block(Vector3(side * 1.34, 0.04, 0), Vector3(0.045, 0.01, 3.92), BRASS, false)
	for z in [-1.4, 1.0]:
		for offset in [-0.37, 0.37]:
			block(Vector3(2.39, 0.97, z + offset), Vector3(0.035, 1.65, 0.69), WALL, false)
			block(Vector3(2.36, 0.97, z + offset + 0.21), Vector3(0.04, 0.22, 0.035), BRASS, false)
	# The lockers' ends face the room: vent slats and a number plate, so the
	# view from the doorway is not a flat slab.
	for z in [-0.58, 1.82]:
		for i in range(6):
			block(Vector3(2.95, 1.50 + i * 0.065, z), Vector3(0.72, 0.022, 0.03), Color(0.045, 0.055, 0.060), false)
		block(Vector3(2.95, 1.10, z), Vector3(0.30, 0.12, 0.03), BRASS, false)
		block(Vector3(2.95, 0.07, z), Vector3(1.0, 0.12, 0.03), Color(0.045, 0.055, 0.060), false)
	# A pinboard over the lockers: cards and one red thread, no real data.
	block(Vector3(3.86, 2.52, 0), Vector3(0.04, 0.86, 2.3), BRASS, false)
	block(Vector3(3.84, 2.52, 0), Vector3(0.04, 0.78, 2.22), Color(0.30, 0.22, 0.16), false)
	var cards := [[-0.8, 2.72, 0.30, 0.22], [-0.35, 2.60, 0.26, 0.30], [0.12, 2.74, 0.34, 0.20], [0.62, 2.56, 0.24, 0.28], [-0.55, 2.38, 0.30, 0.18], [0.35, 2.36, 0.28, 0.20]]
	for card in cards:
		block(Vector3(3.82, card[1], card[0]), Vector3(0.03, card[3], card[2]), Color(0.78, 0.76, 0.68), false)
	block(Vector3(3.80, 2.54, -0.20), Vector3(0.02, 0.012, 1.05), Color(0.70, 0.12, 0.10), false)
	for z in [0.82, 1.5, 2.18]:
		block(Vector3(-2.85, 0.76, z), Vector3(0.83, 0.10, 0.59), Color(0.22, 0.34, 0.34), false)
	# Operations board: abstract charts, not fictional campaign statistics.
	block(Vector3(0, 2.72, -4.84), Vector3(2.65, 0.50, 0.08), METAL, false)
	for x in [-0.84, 0.0, 0.84]:
		block(Vector3(x, 2.72, -4.78), Vector3(0.73, 0.37, 0.025), Color(0.10, 0.26, 0.27), false, true)
		for y in [2.62, 2.72, 2.82]:
			block(Vector3(x, y, -4.76), Vector3(0.52, 0.018, 0.01), TEAL, false, true)
	for x in [-2.65, 0.0, 2.65]:
		block(Vector3(x, 1.40, -4.83), Vector3(1.40, 0.055, 0.03), BRASS, false)
		var marker := MeshInstance3D.new()
		var shape := BoxMesh.new()
		shape.size = Vector3(0.40, 0.045, 0.035)
		marker.mesh = shape
		var material := StandardMaterial3D.new()
		material.albedo_color = TEAL
		material.emission_enabled = true
		material.emission = TEAL
		marker.material_override = material
		marker.position = Vector3(x, 1.48, -4.80)
		add_child(marker)
		station_lights.append(marker)
	var accent := OmniLight3D.new()
	accent.name = "OperationsAccent"
	accent.position = Vector3(0, 2.15, -3.9)
	accent.light_color = TEAL
	accent.light_energy = 0.7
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

func detail(at: Vector3, dimensions: Vector3, tint: Color, glow := false) -> void:
	block(at, dimensions, tint, false, glow, art_details)

func build_nocturnal_details() -> void:
	# Presentation-only: no new StaticBody3D or physics shapes.
	art_details = Node3D.new()
	art_details.name = "NocturnalDetails"
	add_child(art_details)
	var floor_visual := MeshInstance3D.new()
	floor_visual.name = "Parquet"
	var plane := PlaneMesh.new()
	plane.size = Vector2(7.78, 9.78)
	floor_visual.mesh = plane
	var wood_material := StandardMaterial3D.new()
	wood_material.albedo_texture = ImageTexture.create_from_image(parquet_image())
	wood_material.roughness = 0.85
	wood_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	floor_visual.material_override = wood_material
	floor_visual.position.y = 0.003
	floor_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art_details.add_child(floor_visual)
	# Rug inlay and seams. Preserve the existing flat walkable floor.
	for side in [-1.0, 1.0]:
		detail(Vector3(0, 0.039, side * 1.91), Vector3(2.6, 0.006, 0.025), BRASS)
		detail(Vector3(side * 1.23, 0.039, 0), Vector3(0.02, 0.006, 3.80), Color(0.27, 0.35, 0.33))
	# Shallow architectural illusion, not an actual opening in the wall.
	detail(Vector3(-3.865, 2.18, 1.40), Vector3(0.035, 1.25, 2.88), NIGHT_GLASS, true)
	for i in range(7):
		var height := 0.29 + float((i * 13) % 5) * 0.115
		var z := 0.23 + float(i) * 0.39
		detail(Vector3(-3.827, 1.57 + height * 0.5, z), Vector3(0.025, height, 0.32), INK)
		for j in range(2):
			if height > 0.37 + float(j) * 0.17:
				detail(Vector3(-3.81, 1.73 + float(j) * 0.17, z - 0.06), Vector3(0.008, 0.045, 0.045), AMBER, true)
	for z in [-0.08, 1.4, 2.88]:
		detail(Vector3(-3.775, 2.18, z), Vector3(0.10, 1.35, 0.07), METAL)
	for y in [1.50, 2.18, 2.86]:
		detail(Vector3(-3.775, y, 1.4), Vector3(0.10, 0.07, 3.03), METAL)
	var moon := OmniLight3D.new()
	moon.name = "WindowBlueFill"
	moon.position = Vector3(-3.30, 2.25, 1.4)
	moon.light_color = Color(0.43, 0.64, 0.94)
	moon.light_energy = 0.92
	moon.omni_range = 4.6
	art_details.add_child(moon)
	# A working desk: keyboard, paper folder, monitor detail and warm lamp.
	detail(Vector3(0, 1.145, -3.35), Vector3(0.57, 0.03, 0.19), INK)
	for i in range(8):
		for j in range(3):
			detail(Vector3(-0.23 + float(i) * 0.065, 1.164, -3.40 + float(j) * 0.049), Vector3(0.042, 0.007, 0.030), WALL)
	for i in range(4):
		detail(Vector3(-0.16, 1.26 + float(i) * 0.067, -3.664), Vector3(0.27 - float(i % 2) * 0.07, 0.018, 0.007), NIGHT_GLASS)
	detail(Vector3(0.19, 1.39, -3.664), Vector3(0.18, 0.19, 0.007), NIGHT_GLASS)
	detail(Vector3(-0.92, 1.145, -3.48), Vector3(0.36, 0.025, 0.27), PAPER)
	detail(Vector3(-0.92, 1.161, -3.46), Vector3(0.24, 0.007, 0.17), Color(0.36, 0.30, 0.22))
	detail(Vector3(0.98, 1.15, -3.85), Vector3(0.29, 0.04, 0.24), BRASS)
	detail(Vector3(0.98, 1.37, -3.90), Vector3(0.045, 0.43, 0.045), METAL)
	detail(Vector3(0.98, 1.59, -3.82), Vector3(0.32, 0.10, 0.24), METAL)
	detail(Vector3(0.98, 1.535, -3.82), Vector3(0.27, 0.018, 0.19), AMBER, true)
	var desk_light := OmniLight3D.new()
	desk_light.name = "DeskLamp"
	desk_light.position = Vector3(0.98, 1.48, -3.80)
	desk_light.light_color = Color(1.0, 0.75, 0.42)
	desk_light.light_energy = 0.65
	desk_light.omni_range = 1.8
	art_details.add_child(desk_light)
	# Records and armory have recognizable silhouettes at a glance.
	for i in range(5):
		detail(Vector3(2.55 + float(i) * 0.14, 1.98, -1.60), Vector3(0.11, 0.16 + float(i % 3) * 0.035, 0.31), PAPER if i % 2 == 0 else INK)
	for x in [-3.02, -2.29]:
		detail(Vector3(x, 1.27, -4.25), Vector3(0.075, 0.026, 0.53), INK)
	detail(Vector3(-2.65, 1.17, -3.962), Vector3(0.31, 0.075, 0.065), BRASS)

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

func block(at: Vector3, dimensions: Vector3, tint: Color, solid := true, glow := false, parent: Node3D = null) -> void:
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

func block_material(tint: Color, glow: bool) -> StandardMaterial3D:
	var materials := emissive_material_cache if glow else opaque_material_cache
	if materials.has(tint):
		return materials[tint] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.85 if tint == WOOD else 0.6
	mat.metallic = 0.25 if tint == METAL or tint == BRASS else 0.0
	if glow:
		mat.emission_enabled = true
		mat.emission = tint
	else:
		var surface := ""
		if tint == WOOD:
			surface = "wood_planks"
		elif tint == WALL:
			surface = "plaster"
		elif tint == METAL:
			surface = "metal"
		SurfaceKit.finish(mat, surface)
	materials[tint] = mat
	return mat
