extends Node3D
# Saint's Eve: a hill town on the night of its patron saint. The agent comes in
# with the crowd by the south gate, the square is full of people, and the deeds
# are in the notary's safe at the back of the Palazzo Ruvo. The way out is a car
# in the lane behind it. You walk in one end and leave by the other.

const Typography = preload("res://scripts/typography.gd")
const Agent = preload("res://scripts/agent.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const Mission = preload("res://scripts/mission.gd")
const Operations = preload("res://scripts/operation_catalog.gd")
const SecurityCamera = preload("res://scripts/security_camera.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const Entries = preload("res://scripts/entries.gd")
const MAP_PATH := "res://data/maps/old_town.json"
const SPAWN := Vector3(0.0, 0.05, 61.0)
# The sealed deeds, in the notary's safe at the back of the palazzo.
const DEEDS_POINT := Vector3(18.5, 1.05, -49.6)
# The car that waits in the back lane.
const EXIT_POINT := Vector3(45.2, 0.9, -57.0)
# Anyone the town calls for comes up the road to the south gate.
const ARRIVAL_POINT := Vector3(0.0, 1.2, 58.0)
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
	env.ambient_light_color = Color(0.56, 0.52, 0.66)
	env.ambient_light_energy = 0.62
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.09, 0.16)
	env.fog_light_energy = 0.6
	env.fog_density = 0.004
	env.fog_sky_affect = 0.0
	SurfaceKit.grade(env, "old_town")
	env.tonemap_exposure = 1.1
	world.environment = env
	add_child(world)
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.rotation_degrees = Vector3(-46.0, -34.0, 0.0)
	moon.light_color = Color(0.66, 0.75, 1.0)
	moon.light_energy = 0.55
	add_child(moon)

func spawn_people(map: Dictionary) -> void:
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(Agent)
	player.position = Entries.start(Operations.FEAST if job_id.is_empty() else job_id, "old_town", SPAWN)
	if player.position != SPAWN:
		player.rotation.y = Entries.heading(player.position)
	add_child(player)
	var mission := Node3D.new()
	mission.name = "Mission"
	mission.set_script(Mission)
	mission.operation_id = Operations.FEAST if job_id.is_empty() else job_id
	mission.intel_point = DEEDS_POINT if job_id.is_empty() else objective_at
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
		# The town is lit by lamps; the beam alone marks each camera.
		camera.cast_light = false
		add_child(camera)
	for entry in map.get("guards", []):
		var guard := LevelMap.guard(entry)
		# Nobody notices anything until the player has had a look round.
		guard.pause_time = OPENING_GRACE
		add_child(guard)
	for entry in map.get("civilians", []):
		add_child(LevelMap.civilian(entry))
	var car := Label3D.new()
	car.text = "YOUR CAR"
	car.position = Vector3(47.5, 2.4, -57.0)
	car.font_size = 56
	car.font = Typography.HEADING
	car.pixel_size = 0.006
	car.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	car.visible = job_id.is_empty()
	add_child(car)
	populate()
	level.fuse_children(self)
	hang_ceilings(map.get("ceilings", []))
	var procession := Node3D.new()
	procession.name = "Procession"
	procession.set_script(preload("res://scripts/procession.gd"))
	procession.set("plan", map.get("procession", {}))
	procession.set("library", LevelMap.read(map.get("tiles", "")))
	add_child(procession)
	set_meta("crowd_cover", true)
	for name_ in map.get("dancers", []):
		var dancer := get_node_or_null(str(name_))
		if dancer != null:
			dancer.set_meta("dancer", true)
	var band := Node3D.new()
	band.name = "Band"
	band.set_script(preload("res://scripts/feast_band.gd"))
	var stage: Array = map.get("band", [9.0, 1.2, -12.6])
	band.position = LevelMap.vec(stage)
	add_child(band)
	var rockets := Node3D.new()
	rockets.name = "Fireworks"
	rockets.set_script(preload("res://scripts/fireworks.gd"))
	var spots: Array = []
	for spot in map.get("fireworks", []):
		spots.append(LevelMap.vec(spot))
	if not spots.is_empty():
		rockets.set("spots", spots)
	add_child(rockets)

# Sheets that face down: from underneath they close a room, from above (a camera
# that has risen past them) they are not there. Cut small, so each stays within
# the lights a single mesh can take.
func hang_ceilings(entries: Array) -> void:
	var sheets := Node3D.new()
	sheets.name = "Ceilings"
	add_child(sheets)
	for entry in entries:
		var from := Vector2(entry[0], entry[1])
		var size := Vector2(entry[2], entry[3]) - from
		var nx := ceili(size.x / 6.0)
		var nz := ceili(size.y / 6.0)
		var sheet := PlaneMesh.new()
		sheet.size = Vector2(size.x / nx, size.y / nz)
		sheet.orientation = PlaneMesh.FACE_Y
		sheet.flip_faces = true
		sheet.material = level.material(str(entry[5]))
		for i in nx:
			for j in nz:
				var piece := MeshInstance3D.new()
				piece.mesh = sheet
				piece.position = Vector3(from.x + sheet.size.x * (i + 0.5), float(entry[4]), from.y + sheet.size.y * (j + 0.5))
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				sheets.add_child(piece)

# Who else is here tonight, besides the house.
func populate() -> void:
	pass
