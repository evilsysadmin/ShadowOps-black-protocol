extends Node3D
# The Gilded Lily: walls, floors, tables and guards come from data/maps/casino.json;
# this script adds the night, the neon and the mission around them.

const SurfaceKit = preload("res://scripts/surface_kit.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const MAP_PATH := "res://data/maps/casino.json"

const SPAWN := Vector3(15.0, 0.05, 13.2)
const BOOKS_POINT := Vector3(2.0, 1.15, -12.35)
const WARM := Color(1.0, 0.78, 0.52)
# Guards hold their posts this long, so the alley is never watched on arrival.
const OPENING_GRACE := 5.0
const FLICKER_INTERVAL := 0.18

var marquee_lights: Array[OmniLight3D] = []
var flicker_elapsed := 0.0
var flicker_tick := 0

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
	world.environment.background_color = Color(0.04, 0.03, 0.05)
	world.environment.fog_sky_affect = 0.1
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = WARM
	world.environment.ambient_light_energy = 0.62
	SurfaceKit.grade(world.environment)
	add_child(world)
	var map := LevelMap.read(MAP_PATH)
	LevelMap.new().build(self, map, LevelMap.read(map.get("tiles", "")), "Fittings")
	add_child(alley_rain())
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(preload("res://scripts/agent.gd"))
	player.position = SPAWN
	add_child(player)
	var mission := Node3D.new()
	mission.name = "Mission"
	mission.set_script(preload("res://scripts/mission.gd"))
	mission.set("operation_id", "counting_room")
	mission.set("intel_point", BOOKS_POINT)
	mission.set("exit_point", Vector3(SPAWN.x, 0.65, SPAWN.z))
	mission.set("side_entries", map.get("side_objectives", []))
	mission.set("supply_entries", map.get("supplies", []))
	mission.set("stash_entries", map.get("stashes", []))
	add_child(mission)
	for entry in map["guards"]:
		var sentry := LevelMap.guard(entry)
		sentry.set("pause_time", OPENING_GRACE)
		add_child(sentry)
	for entry in map.get("civilians", []):
		add_child(LevelMap.civilian(entry))
	var entrance := Label3D.new()
	entrance.text = "SERVICE ENTRANCE"
	entrance.position = SPAWN + Vector3(0, 2.1, -3.0)
	entrance.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	entrance.font_size = 36
	entrance.pixel_size = 0.004
	entrance.visibility_range_begin = 4.5
	add_child(entrance)
	# The front's neon breathes: a lamp dips for a moment a few times a minute.
	var marquee := find_child("MarqueeLamp", true, false) as OmniLight3D
	if marquee != null:
		marquee_lights.append(marquee)
	LevelMap.new().fuse_children(self)

# The hotel's rain, moved over the alley.
static func alley_rain() -> CPUParticles3D:
	var rain := preload("res://scripts/hotel.gd").street_rain()
	rain.position = Vector3(0, 8.0, 13.0)
	rain.emission_box_extents = Vector3(19.5, 0.4, 3.0)
	return rain

func _process(delta: float) -> void:
	advance_flicker(delta)

func advance_flicker(delta: float) -> void:
	if marquee_lights.is_empty():
		return
	flicker_elapsed += maxf(0.0, delta)
	if flicker_elapsed < FLICKER_INTERVAL:
		return
	flicker_elapsed = fmod(flicker_elapsed, FLICKER_INTERVAL)
	flicker_tick = (flicker_tick + 1) % 16
	# Mostly steady, with one short dip per cycle: a restrained neon stutter.
	var level := 0.55 if flicker_tick in [5, 6] else 1.0
	for light in marquee_lights:
		light.light_energy = 1.6 * level
