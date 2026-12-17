extends Node3D

const MeshKit = preload("res://scripts/mesh_kit.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")

const STONE := Color(0.36, 0.38, 0.37)
const WOOD := Color(0.21, 0.13, 0.085)
const BRASS := Color(0.64, 0.45, 0.24)
const TEAL := Color(0.075, 0.22, 0.22)
const PLASTER := Color(0.45, 0.44, 0.40)
const DARK := Color(0.09, 0.12, 0.14)
const WARM := Color(1.0, 0.72, 0.41)
const NIGHT := Color(0.035, 0.065, 0.11)
const INK := Color(0.045, 0.07, 0.10)
const IVORY := Color(0.70, 0.66, 0.55)
var art_details: Node3D
var mesh_cache: Dictionary = {}
var material_cache: Dictionary = {}
var luminous_cache: Dictionary = {}
const RAIN_BOTTOM := 1.53
const RAIN_TOP := 3.32
const RAIN_PERIOD := 12.0
var rain_streaks: Array[Node3D] = []
var rain_time := 0.0

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.055, 0.07, 0.095)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.63, 0.72, 0.85)
	env.environment.ambient_light_energy = 0.52
	SurfaceKit.grade(env.environment)
	add_child(env)
	build_shell()
	build_reception()
	build_lounge()
	build_cover_objects()
	build_corridor()
	build_noir_details()
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(preload("res://scripts/agent.gd"))
	player.position = Vector3(0, 0.05, 9)
	add_child(player)
	var mission := Node3D.new()
	mission.name = "Mission"
	mission.set_script(preload("res://scripts/mission.gd"))
	add_child(mission)
	var target := StaticBody3D.new()
	target.set_script(preload("res://scripts/training_target.gd"))
	target.position = Vector3(2.6, 0, -6.8)
	add_child(target)
	var guard := CharacterBody3D.new()
	guard.name = "Guard"
	guard.set_script(preload("res://scripts/guard.gd"))
	guard.position = Vector3(0.8, 0.05, -6.0)
	add_child(guard)
	build_civilians()

func build_civilians() -> void:
	# Behind the desk, facing the lobby; off the guard's patrol line.
	civilian("Receptionist", Vector3(-3.2, 0.0, -5.6), PI, Color(0.24, 0.08, 0.10), "agent", "Good evening. Checking in?")
	civilian("Guest", Vector3(3.3, 0.0, -1.6), PI * 0.5, Color(0.30, 0.25, 0.17), "rook", "Terrible weather tonight.")

func civilian(node_name: String, at: Vector3, yaw: float, tint: Color, profile: String, greeting: String) -> void:
	var person := StaticBody3D.new()
	person.name = node_name
	person.set_script(preload("res://scripts/civilian.gd"))
	person.position = at
	person.set("home_yaw", yaw)
	person.set("uniform", tint)
	person.set("profile", profile)
	person.set("greeting", greeting)
	add_child(person)

func build_shell() -> void:
	box(Vector3(0, -0.15, 0), Vector3(12, 0.3, 24), STONE)
	box(Vector3(0, 4.3, 0), Vector3(12, 0.2, 24), DARK)
	for side in [-1.0, 1.0]:
		box(Vector3(side * 6, 2.1, 0), Vector3(0.3, 4.2, 24), PLASTER)
		box(Vector3(side * 5.80, 0.56, 0), Vector3(0.10, 1.12, 24), WOOD, false)
		box(Vector3(side * 5.73, 1.13, 0), Vector3(0.10, 0.055, 24), BRASS, false)
		box(Vector3(side * 5.70, 3.88, 0), Vector3(0.16, 0.12, 24), WOOD, false)
		for z in [-9.0, -3.0, 3.0, 9.0]:
			box(Vector3(side * 5.45, 2.1, z), Vector3(0.65, 4.2, 0.65), WOOD)
			box(Vector3(side * 5.06, 2.15, z), Vector3(0.10, 0.85, 0.16), BRASS, false)
			box(Vector3(side * 4.98, 2.17, z), Vector3(0.08, 0.52, 0.22), WARM, false, true)
			lamp(Vector3(side * 4.65, 2.50, z), 5.6, 1.55)
	box(Vector3(0, 2.1, -12), Vector3(12, 4.2, 0.3), WOOD)
	box(Vector3(0, 2.1, 12), Vector3(12, 4.2, 0.3), DARK)
	for x in range(-5, 6):
		box(Vector3(float(x), 0.006, 0), Vector3(0.012, 0.008, 23.7), Color(0.23, 0.25, 0.25), false)
	for z in range(-11, 12):
		box(Vector3(0, 0.007, float(z)), Vector3(11.7, 0.008, 0.012), Color(0.23, 0.25, 0.25), false)
	box(Vector3(0, 0.018, 0.8), Vector3(2.5, 0.028, 19.5), Color(0.23, 0.095, 0.11), false)
	for side in [-1.0, 1.0]:
		box(Vector3(side * 1.16, 0.034, 0.8), Vector3(0.035, 0.008, 19.3), BRASS, false)
	for z in [-6.0, 1.0, 8.0]:
		box(Vector3(0, 4.07, z), Vector3(4.2, 0.14, 0.46), WOOD, false)
		box(Vector3(0, 3.98, z), Vector3(3.5, 0.04, 0.14), WARM, false, true)
		lamp(Vector3(0, 3.7, z), 7.2, 2.6, z == 1.0)

func build_reception() -> void:
	box(Vector3(-3.65, 0.56, -4.7), Vector3(3.1, 1.12, 1.1), WOOD)
	box(Vector3(-3.65, 1.15, -4.7), Vector3(3.32, 0.12, 1.28), STONE)
	box(Vector3(-3.65, 0.53, -4.10), Vector3(2.72, 0.72, 0.06), DARK, false)
	box(Vector3(-3.65, 0.91, -4.06), Vector3(2.72, 0.03, 0.04), BRASS, false)
	box(Vector3(-3.95, 1.22, -4.8), Vector3(0.38, 0.05, 0.26), DARK, false)
	box(Vector3(-3.95, 1.43, -4.9), Vector3(0.48, 0.31, 0.06), DARK, false)
	box(Vector3(-3.95, 1.43, -4.86), Vector3(0.43, 0.26, 0.018), Color(0.20, 0.49, 0.47), false, true)
	add_hotel_sign("RECEPTION", Vector3(-3.65, 2.38, -6.4), 50)
	box(Vector3(-3.65, 1.7, -6.65), Vector3(3.4, 3.4, 0.20), WOOD)
	for x in [-4.8, -3.65, -2.5]:
		box(Vector3(x, 1.4, -6.51), Vector3(0.022, 1.8, 0.04), BRASS, false)

func build_lounge() -> void:
	for z in [1.5, 4.2]:
		box(Vector3(4.0, 0.34, z), Vector3(1.2, 0.68, 1.9), TEAL)
		box(Vector3(4.48, 0.81, z), Vector3(0.25, 0.82, 1.9), TEAL)
		for side in [-1.0, 1.0]:
			box(Vector3(4.0, 0.67, z + side * 0.82), Vector3(1.22, 0.36, 0.24), TEAL)
		for offset in [-0.34, 0.34]:
			box(Vector3(3.95, 0.70, z + offset), Vector3(0.79, 0.16, 0.62), Color(0.12, 0.31, 0.30), false)
	box(Vector3(2.75, 0.22, 2.85), Vector3(0.85, 0.44, 1.15), WOOD)
	box(Vector3(2.75, 0.47, 2.85), Vector3(1.0, 0.08, 1.3), STONE)
	box(Vector3(2.75, 0.53, 2.85), Vector3(0.32, 0.03, 0.24), Color(0.48, 0.42, 0.29), false)
	for z in [6.9, -7.6]:
		plant(Vector3(4.8, 0.0, z))

func build_cover_objects() -> void:
	# Two clearly defined low barriers with real collision.
	for z in [-0.6, 5.8]:
		var barrier := box(Vector3(-3.65, 0.54, z), Vector3(2.4, 1.08, 0.5), WOOD)
		barrier.add_to_group("low_cover")
		box(Vector3(-3.65, 1.10, z), Vector3(2.48, 0.08, 0.58), BRASS, false)

func build_corridor() -> void:
	for side in [-1.0, 1.0]:
		box(Vector3(side * 3.9, 2.1, -8.8), Vector3(3.8, 4.2, 0.30), WOOD)
		box(Vector3(side * 1.94, 1.5, -8.8), Vector3(0.14, 3.0, 0.46), BRASS, false)
	box(Vector3(0, 3.6, -8.8), Vector3(4.0, 1.2, 0.30), WOOD)
	add_hotel_sign("GUEST ROOMS", Vector3(0, 3.54, -8.61), 52)
	box(Vector3(0, 1.12, -11.82), Vector3(1.8, 2.24, 0.10), DARK)
	box(Vector3(0, 1.12, -11.74), Vector3(0.04, 2.24, 0.03), BRASS, false)
	add_hotel_sign("01  /  PRIVATE", Vector3(0, 2.48, -11.68), 34)
	lamp(Vector3(0, 2.8, -10.3), 4.5, 2.2)

# Deterministic original stone artwork; no external textures or dependencies.
static func marble_image() -> Image:
	var image := Image.create(192, 384, false, Image.FORMAT_RGB8)
	for y in range(384):
		for x in range(192):
			var u := float(x) / 192.0
			var v := float(y) / 384.0
			var drift := sin(u * 17.0 + v * 13.0) * 0.31 + sin(u * 39.0 - v * 29.0) * 0.08
			var vein := pow(absf(sin(u * 31.0 + v * 47.0 + drift * 5.0)), 22.0)
			var cloud := sin(u * 23.0 + v * 21.0) * sin(v * 37.0 - u * 11.0) * 0.045
			var tile_x := floori(float(x) / 16.0)
			var tile_y := floori(float(y) / 16.0)
			var tile := float((tile_x * 13 + tile_y * 7) % 5) * 0.011
			var tone := 0.37 + cloud + tile - vein * 0.10
			var tint := floor_light_tint(u, v)
			image.set_pixel(x, y, Color(tone + tint.r, tone * 1.025 + tint.g, tone * 1.015 + tint.b))
	image.generate_mipmaps()
	return image

# Approximate reflected light pools baked into the floor texture, not SSR.
# UV maps to the marble plane; keep the central carpet and wall edges subdued.
static func floor_light_tint(u: float, v: float) -> Color:
	var warm_pool := 0.0
	var cool_pool := 0.0
	for center in [0.25, 0.54, 0.84]:
		var dz := (v - float(center)) / 0.055
		var dx := (u - 0.5) / 0.29
		warm_pool += exp(-(dx * dx + dz * dz)) * 0.055
	for center in [0.50, 0.75]:
		var dz := (v - float(center)) / 0.084
		var dx := (u - 0.83) / 0.13
		cool_pool += exp(-(dx * dx + dz * dz)) * 0.075
	return Color(warm_pool + cool_pool * 0.25, warm_pool * 0.68 + cool_pool * 0.62, warm_pool * 0.28 + cool_pool, 1.0)

func _process(delta: float) -> void:
	advance_window_rain(delta)

func advance_window_rain(delta: float) -> void:
	rain_time = fposmod(rain_time + maxf(delta, 0.0), RAIN_PERIOD)
	for i in range(rain_streaks.size()):
		# Integer cycles over the 12-second period keep the wrap continuous.
		var cycles := 6 + i % 4
		var offset := float((i * 17) % 29) / 29.0
		var progress := fposmod(rain_time * float(cycles) / RAIN_PERIOD + offset, 1.0)
		var streak := rain_streaks[i]
		streak.position.y = lerpf(RAIN_TOP, RAIN_BOTTOM, progress)
		# Taper away at the window boundary before each reset.
		streak.scale.y = maxf(0.001, minf(progress, 1.0 - progress) * 9.0)
		streak.scale.y = minf(streak.scale.y, 1.0)

func art_box(at: Vector3, dimensions: Vector3, tint: Color, glow := false) -> Node3D:
	return box(at, dimensions, tint, false, glow, true, art_details)

func build_noir_details() -> void:
	art_details = Node3D.new()
	art_details.name = "NoirDetails"
	add_child(art_details)
	var floor_visual := MeshInstance3D.new()
	floor_visual.name = "MarbleInlay"
	var plane := PlaneMesh.new()
	plane.size = Vector2(11.68, 23.68)
	floor_visual.mesh = plane
	var marble := StandardMaterial3D.new()
	marble.albedo_texture = ImageTexture.create_from_image(marble_image())
	marble.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	marble.roughness = 0.36
	marble.metallic = 0.04
	floor_visual.material_override = marble
	floor_visual.position.y = 0.002
	floor_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art_details.add_child(floor_visual)
	# Recessed-looking ceiling coffers between the existing light bars.
	for z in [-9.0, -2.5, 4.5, 10.0]:
		for side in [-1.0, 1.0]:
			art_box(Vector3(side * 3.40, 4.12, z), Vector3(3.10, 0.07, 2.45), WOOD)
			art_box(Vector3(side * 3.40, 4.076, z), Vector3(2.85, 0.03, 2.20), DARK)
			for edge in [-1.0, 1.0]:
				art_box(Vector3(side * 3.40 + edge * 1.39, 4.05, z), Vector3(0.035, 0.022, 2.15), BRASS)
	# Wall-mounted window illusion: original distant city and rain streaks.
	# The wall behind remains completely solid.
	for z in [0.0, 6.0]:
		art_box(Vector3(5.78, 2.43, z), Vector3(0.08, 2.18, 3.90), NIGHT, true)
		for i in range(9):
			var offset := -1.72 + float(i) * 0.41
			var height := 0.48 + float((i * 11) % 6) * 0.17
			art_box(Vector3(5.725, 1.39 + height * 0.5, z + offset), Vector3(0.025, height, 0.34), INK)
			for j in range(3):
				var level := 1.53 + float(j) * 0.20
				if level < 1.39 + height - 0.06 and (i + j) % 3 != 0:
					art_box(Vector3(5.705, level, z + offset - 0.07), Vector3(0.012, 0.048, 0.045), WARM, true)
		for i in range(14):
			var streak_z: float = z - 1.78 + float(i) * 0.255
			var streak := art_box(Vector3(5.69, RAIN_TOP, streak_z), Vector3(0.009, 0.18 + float(i % 3) * 0.035, 0.012), Color(0.17, 0.27, 0.36))
			streak.rotation.x = 0.13
			rain_streaks.append(streak)
		for edge in [-1.0, 0.0, 1.0]:
			art_box(Vector3(5.65, 2.43, z + edge * 1.96), Vector3(0.12, 2.25, 0.08), WOOD)
		for y in [1.32, 2.43, 3.54]:
			art_box(Vector3(5.65, y, z), Vector3(0.12, 0.08, 4.0), BRASS)
	advance_window_rain(0.0)
	var window_light := OmniLight3D.new()
	window_light.name = "NoirWindowFill"
	window_light.position = Vector3(5.0, 2.7, 5.7)
	window_light.light_color = Color(0.40, 0.62, 0.91)
	window_light.light_energy = 0.9
	window_light.omni_range = 5.2
	window_light.shadow_enabled = false
	art_details.add_child(window_light)
	# Reception panel fluting and trim, strictly attached to existing furniture.
	for i in range(13):
		art_box(Vector3(-4.89 + float(i) * 0.205, 0.51, -4.053), Vector3(0.032, 0.62, 0.028), WOOD)
	art_box(Vector3(-3.65, 0.18, -4.025), Vector3(2.76, 0.055, 0.025), BRASS)
	art_box(Vector3(-3.65, 0.88, -4.025), Vector3(2.76, 0.025, 0.025), WARM, true)
	for x in [-4.54, -2.77]:
		art_box(Vector3(x, 1.235, -4.78), Vector3(0.32, 0.025, 0.25), IVORY)
		art_box(Vector3(x, 1.254, -4.78), Vector3(0.23, 0.012, 0.17), DARK)
	# The intel interaction point and approach stay unobstructed.
	art_box(Vector3(-3.05, 1.245, -4.83), Vector3(0.24, 0.025, 0.30), BRASS)
	art_box(Vector3(-3.05, 1.265, -4.83), Vector3(0.19, 0.020, 0.24), DARK)
	for i in range(10):
		art_box(Vector3(-5.0 + float(i) * 0.30, 1.55, -6.51), Vector3(0.035, 1.15, 0.045), BRASS if i % 3 == 0 else DARK)
	# Lounge upholstery piping, magazine and table trim.
	for z in [1.5, 4.2]:
		for side in [-1.0, 1.0]:
			art_box(Vector3(3.412, 0.49, z + side * 0.58), Vector3(0.012, 0.025, 0.49), Color(0.21, 0.40, 0.36))
		art_box(Vector3(3.405, 0.17, z), Vector3(0.02, 0.035, 1.70), BRASS)
	art_box(Vector3(2.75, 0.522, 2.85), Vector3(0.91, 0.012, 1.19), DARK)
	art_box(Vector3(2.73, 0.538, 2.55), Vector3(0.29, 0.025, 0.23), IVORY)

func plant(at: Vector3) -> void:
	var pot := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.29
	cylinder.bottom_radius = 0.22
	cylinder.height = 0.55
	pot.mesh = cylinder
	pot.material_override = material(BRASS)
	pot.position = at + Vector3(0, 0.275, 0)
	add_child(pot)
	box(at + Vector3(0, 0.26, 0), Vector3(0.43, 0.52, 0.43), BRASS, true, false, false)
	for i in range(7):
		var angle := float(i) * TAU / 7.0
		var leaf := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radial_segments = 12
		sphere.rings = 6
		leaf.mesh = sphere
		leaf.scale = Vector3(0.20, 0.68, 0.10)
		leaf.rotation = Vector3(0.4, angle, 0.44)
		leaf.position = at + Vector3(cos(angle) * 0.21, 0.86 + float(i % 3) * 0.08, sin(angle) * 0.21)
		leaf.material_override = material(Color(0.11, 0.31, 0.19))
		add_child(leaf)

func material(color: Color, glow := false) -> StandardMaterial3D:
	var cache := luminous_cache if glow else material_cache
	if cache.has(color):
		return cache[color] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.43 if color == BRASS else 0.68
	mat.metallic = 0.55 if color == BRASS else 0.0
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.8
	else:
		SurfaceKit.finish(mat)
	cache[color] = mat
	return mat

func box(at: Vector3, dimensions: Vector3, color: Color, solid := true, glow := false, visible_mesh := true, parent: Node3D = null) -> Node3D:
	var root := Node3D.new()
	if solid:
		root = StaticBody3D.new()
	root.position = at
	if parent == null:
		add_child(root)
	else:
		parent.add_child(root)
	if visible_mesh:
		var mesh := MeshInstance3D.new()
		if not mesh_cache.has(dimensions):
			mesh_cache[dimensions] = MeshKit.beveled_box(dimensions)
		mesh.mesh = mesh_cache[dimensions]
		mesh.material_override = material(color, glow)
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

func lamp(at: Vector3, radius: float, energy: float, shadows := false) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = WARM
	light.light_energy = energy
	light.omni_range = radius
	light.shadow_enabled = shadows
	add_child(light)

func add_hotel_sign(message: String, at: Vector3, size: int) -> void:
	var label := Label3D.new()
	label.text = message
	label.position = at
	label.font_size = size
	label.pixel_size = 0.006
	label.modulate = Color(0.90, 0.77, 0.54)
	label.outline_size = 0
	add_child(label)
