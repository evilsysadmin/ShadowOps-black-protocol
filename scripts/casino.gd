extends Node3D
# The Gilded Lily: walls, floors, tables and guards come from data/maps/casino.json;
# this script adds the night, the neon and the mission around them.

const Typography = preload("res://scripts/typography.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const RoamingRain = preload("res://scripts/roaming_rain.gd")
const Entries = preload("res://scripts/entries.gd")
const MAP_PATH := "res://data/maps/casino.json"

const SPAWN := Vector3(40.0, 0.05, 53.5)
const BOOKS_POINT := Vector3(2.0, 1.15, -12.35)
const WARM := Color(1.0, 0.78, 0.52)
# Guards hold their posts this long, so the alley is never watched on arrival.
const OPENING_GRACE := 5.0
const FLICKER_INTERVAL := 0.18
# The slot reels spin and stop one after another. Every machine in a bank
# shares three materials, so the whole show costs six colour changes a tick.
const REEL_INTERVAL := 0.14
const REEL_CYCLE := 40
const REEL_FACES := [Color(1.0, 0.72, 0.28), Color(1.0, 0.18, 0.2), Color(0.35, 0.95, 0.45), Color(0.95, 0.95, 0.9), Color(0.25, 0.55, 1.0)]
const REEL_BANK_SHIFT := 17

# What job is on tonight, and where it points; a contract run in the same house changes both.
var job_id := "counting_room"
var objective_at := BOOKS_POINT

var marquee_lights: Array[OmniLight3D] = []
var flicker_elapsed := 0.0
var flicker_tick := 0
var reels: Array = [[], []]
var reel_elapsed := 0.0
var reel_tick := 0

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
	SurfaceKit.grade(world.environment, "casino")
	add_child(world)
	var map := LevelMap.read(MAP_PATH)
	var level := LevelMap.new()
	level.build(self, map, LevelMap.read(map.get("tiles", "")), "Fittings")
	RoamingRain.attach(self, alley_rain(), map.get("interiors", []))
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(preload("res://scripts/agent.gd"))
	player.position = Entries.start(job_id, "casino", SPAWN)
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
	# The casino is at its light budget, so its cameras keep the beam and drop the spotlight.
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
	populate()
	var entrance := Label3D.new()
	entrance.text = "SERVICE ENTRANCE"
	entrance.position = SPAWN + Vector3(0, 2.1, -3.0)
	entrance.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	entrance.font_size = 36
	entrance.font = Typography.HEADING
	entrance.pixel_size = 0.004
	entrance.visibility_range_begin = 4.5
	add_child(entrance)
	# The front's neon breathes: a lamp dips for a moment a few times a minute.
	var marquee := find_child("MarqueeLamp", true, false) as OmniLight3D
	if marquee != null:
		marquee_lights.append(marquee)
	for bank in range(2):
		for reel in range(3):
			var key := "reel_%s%d" % ["a" if bank == 0 else "b", reel]
			var found := level.luminous_cache.get(key) as StandardMaterial3D
			if found != null:
				reels[bank].append(found)
	advance_reels(REEL_INTERVAL)
	LevelMap.new().fuse_children(self)
	# Last, so it is not fused with the scenery.
	var moment := Node3D.new()
	moment.name = "ShiftChange"
	moment.set_script(preload("res://scripts/site_moment.gd"))
	moment.set("plan", map.get("moment", {}))
	add_child(moment)

# Who else is here tonight, besides the house.
func populate() -> void:
	pass

# The hotel's rain, moved over the alley.
static func alley_rain() -> CPUParticles3D:
	var rain := preload("res://scripts/hotel.gd").street_rain()
	rain.position = Vector3(SPAWN.x, 8.0, SPAWN.z)
	rain.emission_box_extents = Vector3(15.0, 0.4, 15.0)
	rain.amount = 900
	rain.visibility_aabb = AABB(Vector3(-17, -10, -17), Vector3(34, 12, 34))
	return rain

func _process(delta: float) -> void:
	advance_flicker(delta)
	advance_reels(delta)

# The face a reel shows: it blurs through the colours while it spins, then
# settles, the first reel first, and holds a moment before the next spin.
static func reel_face(tick: int, bank: int, reel: int) -> Color:
	var phase := (tick + bank * REEL_BANK_SHIFT) % REEL_CYCLE
	var stops := 14 + reel * 6
	var settled := (bank * 2 + reel * 3 + (tick + bank * REEL_BANK_SHIFT) / REEL_CYCLE) % REEL_FACES.size()
	if phase >= stops:
		return REEL_FACES[settled]
	return REEL_FACES[(tick + reel * 2) % REEL_FACES.size()]

func advance_reels(delta: float) -> void:
	reel_elapsed += maxf(0.0, delta)
	if reel_elapsed < REEL_INTERVAL:
		return
	reel_elapsed = fmod(reel_elapsed, REEL_INTERVAL)
	reel_tick += 1
	for bank in range(reels.size()):
		for reel in range(reels[bank].size()):
			var face := reel_face(reel_tick, bank, reel)
			var material: StandardMaterial3D = reels[bank][reel]
			material.albedo_color = face
			material.emission = face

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
