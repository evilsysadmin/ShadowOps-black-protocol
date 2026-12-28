extends Node3D
# Pier Nine: a 145 x 95 m harbour (gate and forecourt, admin block, a container yard, two warehouses, quay with cranes, piers and a fuel depot) comes
# from data/maps/docks.json; this script adds the night, the rain and the mission.

const Typography = preload("res://scripts/typography.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const RoamingRain = preload("res://scripts/roaming_rain.gd")
const Entries = preload("res://scripts/entries.gd")
const MAP_PATH := "res://data/maps/docks.json"

const SPAWN := Vector3(-56.0, 0.05, 35.0)
const MANIFEST_POINT := Vector3(-46.0, 1.15, -39.9)
# Guards hold their posts this long, so the gate is never watched on arrival.
const OPENING_GRACE := 5.0

# What job is on tonight, and where it points; a contract run in the same yard changes both.
var job_id := "pier_nine"
var objective_at := MANIFEST_POINT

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
	world.environment.background_color = Color(0.03, 0.045, 0.07)
	world.environment.fog_sky_affect = 0.1
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.46, 0.56, 0.74)
	world.environment.ambient_light_energy = 0.80
	# A little harbour haze: it softens the far end of the quay and costs nothing.
	world.environment.fog_enabled = true
	world.environment.fog_light_color = Color(0.10, 0.14, 0.20)
	world.environment.fog_density = 0.010
	SurfaceKit.grade(world.environment, "docks")
	# The harbour is mostly dark surfaces: open the exposure so guards and bodies read.
	world.environment.tonemap_exposure = 1.6
	add_child(world)
	# A cold moon from over the water. A sun-type light is not part of the lamp budget.
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.55, 0.68, 0.95)
	moon.light_energy = 0.55
	moon.shadow_enabled = false
	moon.rotation_degrees = Vector3(-52, 20, 0)
	add_child(moon)
	var map := LevelMap.read(MAP_PATH)
	var level := LevelMap.new()
	level.build(self, map, LevelMap.read(map.get("tiles", "")), "Fittings")
	RoamingRain.attach(self, yard_rain(), map.get("interiors", []))
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(preload("res://scripts/agent.gd"))
	player.position = Entries.start(job_id, "docks", SPAWN)
	if player.position != SPAWN:
		player.rotation.y = Entries.heading(player.position)
	add_child(player)
	var mission := Node3D.new()
	mission.name = "Mission"
	mission.set_script(preload("res://scripts/mission.gd"))
	mission.set("operation_id", job_id)
	mission.set("intel_point", objective_at)
	mission.set("exit_point", Vector3(SPAWN.x, 0.65, SPAWN.z))
	mission.set("side_entries", map.get("side_objectives", []))
	mission.set("alarm_entries", map.get("alarm_panels", []))
	mission.set("supply_entries", map.get("supplies", []))
	mission.set("door_entries", map.get("doors", []))
	mission.set("stash_entries", map.get("stashes", []))
	add_child(mission)
	for entry in map.get("cameras", []):
		var camera := StaticBody3D.new()
		camera.name = entry["name"]
		camera.set_script(preload("res://scripts/security_camera.gd"))
		camera.position = LevelMap.vec(entry["at"])
		camera.set("base_yaw", entry["yaw"])
		camera.set("sweep_time", entry.get("phase", 0.0))
		camera.set("cast_light", false)
		add_child(camera)
	for entry in map["guards"]:
		var sentry := LevelMap.guard(entry)
		sentry.set("pause_time", OPENING_GRACE)
		add_child(sentry)
	for entry in map.get("civilians", []):
		add_child(LevelMap.civilian(entry))
	var gate := Label3D.new()
	gate.text = "SOUTH GATE"
	gate.position = SPAWN + Vector3(0, 2.4, 1.2)
	gate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	gate.font_size = 36
	gate.font = Typography.HEADING
	gate.pixel_size = 0.004
	gate.visibility_range_begin = 4.5
	add_child(gate)
	populate()
	LevelMap.new().fuse_children(self)
	# Last, so it is not fused with the scenery.
	var moment := Node3D.new()
	moment.name = "Delivery"
	moment.set_script(preload("res://scripts/delivery.gd"))
	moment.set("plan", map.get("moment", {}))
	add_child(moment)

# Who else is here tonight, besides the house.
func populate() -> void:
	pass

# The hotel's rain, over the open yard (the buildings keep their own roofs).
static func yard_rain() -> CPUParticles3D:
	var rain := preload("res://scripts/hotel.gd").street_rain()
	rain.position = Vector3(SPAWN.x, 8.0, SPAWN.z)
	rain.emission_box_extents = Vector3(15.0, 0.4, 15.0)
	rain.amount = 900
	rain.visibility_aabb = AABB(Vector3(-17, -10, -17), Vector3(34, 12, 34))
	return rain
