extends Node3D
# The reprisal: somebody saw your face on a tape and has come to your flat.
# The layout is data/maps/night_visit.json; this adds the night, the lamps and the people.

const Typography = preload("res://scripts/typography.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const RoamingRain = preload("res://scripts/roaming_rain.gd")
const MAP_PATH := "res://data/maps/night_visit.json"
const Hideout = preload("res://scripts/hideout.gd")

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
	env.environment.background_color = Color(0.04, 0.05, 0.08)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.55, 0.72)
	env.environment.ambient_light_energy = 0.42
	SurfaceKit.grade(env.environment, "night_visit")
	add_child(env)
	var rain := preload("res://scripts/hotel.gd").street_rain()
	rain.position = Vector3(-9.0, 8.0, -4.0)
	RoamingRain.attach(self, rain, map.get("interiors", []))
	var level := LevelMap.new()
	level.build(self, map, LevelMap.read(map.get("tiles", "")), "Fittings")
	# One lamp is left on in the main room; the bedroom has only the street light.
	for lamp in [[Vector3(3.0, 2.6, 0.0), Color(1.0, 0.72, 0.45), 1.5, 7.0], [Vector3(-5.0, 2.6, 2.0), Color(0.55, 0.68, 0.95), 0.5, 6.0], [Vector3(-9.6, 2.2, -4.5), Color(0.85, 0.5, 0.35), 0.9, 5.0]]:
		var light := OmniLight3D.new()
		light.position = lamp[0]
		light.light_color = lamp[1]
		light.light_energy = lamp[2]
		light.omni_range = lamp[3]
		add_child(light)
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(preload("res://scripts/agent.gd"))
	player.position = LevelMap.vec(map["spawn"])
	add_child(player)
	var mission := Node3D.new()
	mission.name = "Mission"
	mission.set_script(preload("res://scripts/mission.gd"))
	mission.set("operation_id", "night_visit")
	mission.set("intel_point", LevelMap.vec(map["intel_point"]))
	mission.set("exit_point", LevelMap.vec(map["exit_point"]))
	mission.set("side_entries", map.get("side_objectives", []))
	mission.set("supply_entries", map.get("supplies", []))
	mission.set("door_entries", map.get("doors", []))
	mission.set("stash_entries", map.get("stashes", []))
	add_child(mission)
	for entry in map["guards"]:
		var sentry := LevelMap.guard(entry)
		# The agent wakes to the sound; the crew holds its posts a while (longer behind real locks).
		sentry.set("pause_time", Hideout.break_in_delay())
		add_child(sentry)
	var sign_label := Label3D.new()
	sign_label.text = "FIRE ESCAPE"
	sign_label.position = Vector3(-9.8, 2.1, -4.5)
	sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_label.font_size = 36
	sign_label.font = Typography.HEADING
	sign_label.pixel_size = 0.004
	sign_label.visibility_range_begin = 4.0
	add_child(sign_label)
	LevelMap.new().fuse_children(self)
