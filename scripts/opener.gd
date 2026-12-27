extends Node3D
# The small jobs he starts on: a yard, a bar, a handful of men with sticks.
# Everything about the ground is in the map; a subclass says which.

const Agent = preload("res://scripts/agent.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const Mission = preload("res://scripts/mission.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
# Longer than elsewhere: this is where the controls are learned.
const OPENING_GRACE := 9.0

var level := LevelMap.new()

func operation() -> String:
	return ""

func map_path() -> String:
	return ""

func _ready() -> void:
	build_environment()
	var map := LevelMap.read(map_path())
	level.build(self, map, LevelMap.read(map.get("tiles", "")), "Fittings")
	spawn_people(map)
	level.fuse_children(self)
	hang_ceilings(map.get("ceilings", []))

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
	env.ambient_light_color = Color(0.54, 0.54, 0.66)
	env.ambient_light_energy = 0.66
	env.fog_enabled = true
	env.fog_light_color = Color(0.10, 0.10, 0.15)
	env.fog_light_energy = 0.6
	env.fog_density = 0.004
	env.fog_sky_affect = 0.0
	SurfaceKit.grade(env, "old_town")
	env.tonemap_exposure = 1.12
	world.environment = env
	add_child(world)
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.rotation_degrees = Vector3(-48.0, -30.0, 0.0)
	moon.light_color = Color(0.66, 0.75, 1.0)
	moon.light_energy = 0.55
	add_child(moon)

func spawn_people(map: Dictionary) -> void:
	var player := CharacterBody3D.new()
	player.name = "Agent"
	player.set_script(Agent)
	player.position = LevelMap.vec(map["spawn"])
	add_child(player)
	var mission := Node3D.new()
	mission.name = "Mission"
	mission.set_script(Mission)
	mission.operation_id = operation()
	mission.intel_point = LevelMap.vec(map["intel_point"])
	mission.exit_point = LevelMap.vec(map["exit_point"])
	mission.arrival_point = LevelMap.vec(map["spawn"])
	mission.side_entries = map.get("side_objectives", [])
	mission.alarm_entries = map.get("alarm_panels", [])
	mission.supply_entries = map.get("supplies", [])
	mission.door_entries = map.get("doors", [])
	mission.stash_entries = map.get("stashes", [])
	add_child(mission)
	for entry in map.get("guards", []):
		var guard := LevelMap.guard(entry)
		# Nobody notices anything until the player has had a look round.
		guard.pause_time = OPENING_GRACE
		add_child(guard)
	for entry in map.get("civilians", []):
		add_child(LevelMap.civilian(entry))

# Sheets that face down: they close a room from underneath and are not there
# for a camera that has risen past them.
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
