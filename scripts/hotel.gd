extends Node3D
# The hotel's layout lives in data/maps/hotel.json. This script adds what the
# map cannot describe: lighting mood, the generated marble floor and the rain.

const LevelMap = preload("res://scripts/level_map.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const RoamingRain = preload("res://scripts/roaming_rain.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
const Entries = preload("res://scripts/entries.gd")
const Operations = preload("res://scripts/operation_catalog.gd")
const MAP_PATH := "res://data/maps/hotel.json"
const RAIN_BOTTOM := 1.53
const RAIN_TOP := 3.32
const RAIN_PERIOD := 12.0
var rain_streaks: Array[Node3D] = []
var rain_time := 0.0

func _ready() -> void:
	var map := LevelMap.read(MAP_PATH)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var sky := Sky.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://scripts/night_sky.gdshader")
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = sky
	env.environment.background_color = Color(0.055, 0.07, 0.095)
	env.environment.fog_sky_affect = 0.1
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.63, 0.72, 0.85)
	env.environment.ambient_light_energy = 0.52
	SurfaceKit.grade(env.environment, "hotel")
	add_child(env)
	var level := LevelMap.new()
	level.build(self, map, LevelMap.read(map.get("tiles", "")), "NoirDetails")
	# After the build, which is when the sky is decided.
	RoamingRain.attach(self, street_rain(), map.get("interiors", []))
	build_floor_inlay(get_node("NoirDetails"), map["floor_inlay"])
	rain_streaks.assign(level.tagged.get("rain", []))
	# Window rain is moved every rendered frame, not every physics tick.
	for streak in rain_streaks:
		streak.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	advance_window_rain(0.0)
	spawn_actors(map)

# Rain falls round the agent (roaming_rain.gd); the roofs keep the rest dry.
static func street_rain() -> CPUParticles3D:
	var rain := CPUParticles3D.new()
	rain.name = "StreetRain"
	# It is carried along with the agent every rendered frame (roaming_rain.gd).
	rain.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rain.position = Vector3(0, 8.0, 19.6)
	# Nothing on a dry night, a thin scatter in drizzle.
	var hard: float = preload("res://scripts/weather.gd").falling()
	rain.emitting = hard > 0.0
	rain.amount = maxi(1, roundi(900.0 * hard))
	rain.lifetime = 0.62
	rain.preprocess = 0.62
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(15.0, 0.4, 15.0)
	rain.direction = Vector3(0.06, -1.0, 0.0)
	rain.spread = 1.0
	rain.initial_velocity_min = 12.0
	rain.initial_velocity_max = 14.0
	rain.gravity = Vector3.ZERO
	rain.visibility_aabb = AABB(Vector3(-17, -10, -17), Vector3(34, 12, 34))
	var drop := QuadMesh.new()
	drop.size = Vector2(0.006, 0.3)
	var streak := Kinds.flat()
	streak.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	streak.albedo_color = Color(0.62, 0.72, 0.88, 0.18)
	drop.material = streak
	rain.mesh = drop
	return rain

func spawn_actors(map: Dictionary) -> void:
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(preload("res://scripts/agent.gd"))
	var front := LevelMap.vec(map["spawn"])
	player.position = Entries.start(Operations.HOTEL, "hotel", front)
	if player.position != front:
		player.rotation.y = Entries.heading(player.position)
	add_child(player)
	var mission := Node3D.new()
	mission.name = "Mission"
	mission.set_script(preload("res://scripts/mission.gd"))
	mission.set("intel_point", LevelMap.vec(map["intel_point"]))
	mission.set("exit_point", LevelMap.vec(map["exit_point"]))
	mission.set("side_entries", map.get("side_objectives", []))
	mission.set("alarm_entries", map.get("alarm_panels", []))
	mission.set("supply_entries", map.get("supplies", []))
	mission.set("door_entries", map.get("doors", []))
	mission.set("stash_entries", map.get("stashes", []))
	add_child(mission)
	var target := StaticBody3D.new()
	target.set_script(preload("res://scripts/training_target.gd"))
	target.position = LevelMap.vec(map["training_target"])
	add_child(target)
	LevelMap.cameras(self, map)
	for entry in map["guards"]:
		add_child(LevelMap.guard(entry))
	for entry in map["civilians"]:
		civilian(entry)

func civilian(entry: Dictionary) -> void:
	add_child(LevelMap.civilian(entry))

# Drawn once a session: it is the same stone every time.
static var marble_cache: ImageTexture

static func marble_texture() -> ImageTexture:
	if marble_cache == null:
		marble_cache = ImageTexture.create_from_image(marble_image())
	return marble_cache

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

func build_floor_inlay(layer: Node3D, spec: Dictionary) -> void:
	var floor_visual := MeshInstance3D.new()
	floor_visual.name = "MarbleInlay"
	var plane := PlaneMesh.new()
	plane.size = Vector2(spec["size"][0], spec["size"][1])
	floor_visual.mesh = plane
	var marble := Kinds.standard()
	marble.albedo_texture = marble_texture()
	marble.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	marble.roughness = 0.36
	marble.metallic = 0.04
	floor_visual.material_override = marble
	floor_visual.position.y = spec["height"]
	floor_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.add_child(floor_visual)
