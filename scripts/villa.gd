extends Node3D
# Salt Villa: a financier's estate above the sea, the night of his party. The road
# and the gate to the south, the house in the middle with a locked study, the pool
# to the west, a yard to the east, and at the far end an olive grove and the
# boathouse that is the way out. You walk in one end and leave by the other.

const Agent = preload("res://scripts/agent.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const Mission = preload("res://scripts/mission.gd")
const Operations = preload("res://scripts/operation_catalog.gd")
const SecurityCamera = preload("res://scripts/security_camera.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const Entries = preload("res://scripts/entries.gd")
const MAP_PATH := "res://data/maps/villa.json"
const SPAWN := Vector3(0.0, 0.05, 52.0)
# The ledger drive, on the desk in Varga's study, behind its lock.
const LEDGER_POINT := Vector3(-4.0, 1.05, -20.6)
# The boat waiting at the end of the jetty.
const EXIT_POINT := Vector3(40.0, 0.9, -61.6)
# Where anyone called to the estate turns up: the gate, not the sea.
const ARRIVAL_POINT := Vector3(0.0, 1.2, 46.0)
const OPENING_GRACE := 5.0

var level := LevelMap.new()
# Set by a side job run on this ground (see job_site.gd); empty for the story.
var job_id := ""
var objective_at := Vector3.INF

func _ready() -> void:
	build_environment()
	var map := LevelMap.read(MAP_PATH)
	level.build(self, map, LevelMap.read(map.get("tiles", "")), "Fittings")
	spawn_people(map)

func build_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var night := ShaderMaterial.new()
	night.shader = preload("res://scripts/night_sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = night
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.52, 0.72)
	env.ambient_light_energy = 0.62
	env.fog_enabled = true
	env.fog_light_color = Color(0.07, 0.10, 0.19)
	env.fog_light_energy = 0.6
	env.fog_density = 0.004
	env.fog_sky_affect = 0.0
	SurfaceKit.grade(env, "villa")
	env.tonemap_exposure = 1.1
	world.environment = env
	add_child(world)
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.rotation_degrees = Vector3(-44.0, 148.0, 0.0)
	moon.light_color = Color(0.66, 0.75, 1.0)
	moon.light_energy = 0.55
	add_child(moon)

func spawn_people(map: Dictionary) -> void:
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(Agent)
	player.position = Entries.start(Operations.VILLA if job_id.is_empty() else job_id, "villa", SPAWN)
	if player.position != SPAWN:
		player.rotation.y = Entries.heading(player.position)
	add_child(player)
	var mission := Node3D.new()
	mission.name = "Mission"
	mission.set_script(Mission)
	mission.operation_id = Operations.VILLA if job_id.is_empty() else job_id
	mission.intel_point = LEDGER_POINT if job_id.is_empty() else objective_at
	# A side job leaves the way it came.
	mission.exit_point = EXIT_POINT if job_id.is_empty() else Vector3(SPAWN.x, 0.9, SPAWN.z)
	mission.arrival_point = ARRIVAL_POINT
	mission.side_entries = map.get("side_objectives", [])
	mission.alarm_entries = map.get("alarm_panels", [])
	mission.supply_entries = map.get("supplies", [])
	mission.door_entries = map.get("doors", [])
	mission.stash_entries = map.get("stashes", [])
	add_child(mission)
	for entry in map.get("cameras", []):
		var camera := StaticBody3D.new()
		camera.name = str(entry.name)
		camera.set_script(SecurityCamera)
		camera.position = LevelMap.vec(entry.at)
		camera.base_yaw = float(entry.yaw)
		camera.sweep_time = float(entry.phase)
		# The estate is lit by lamps; the beam alone marks each camera.
		camera.cast_light = false
		add_child(camera)
	for entry in map.get("guards", []):
		var guard := LevelMap.guard(entry)
		# Nobody notices anything until the player has had a look round.
		guard.pause_time = OPENING_GRACE
		add_child(guard)
	for entry in map.get("civilians", []):
		add_child(LevelMap.civilian(entry))
	var boat := Label3D.new()
	boat.text = "YOUR BOAT"
	boat.position = Vector3(40.0, 2.4, -63.6)
	boat.font_size = 56
	boat.pixel_size = 0.006
	boat.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	boat.visible = job_id.is_empty()
	add_child(boat)
	populate()
	level.fuse_children(self)

# Who else is here tonight, besides the house.
func populate() -> void:
	pass
