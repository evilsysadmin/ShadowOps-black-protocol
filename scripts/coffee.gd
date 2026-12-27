extends Node3D
# The night shift's coffee: a pot left where a man stops on his round. A few
# drops in it and he sleeps it off: no blood, no noise and no skill needed.

const SceneGroups = preload("res://scripts/scene_groups.gd")
const NavGrid = preload("res://scripts/nav_grid.gd")
# How near the agent must stand to doctor the pot, and the man to drink from it.
const REACH := 1.5
const SIP := 1.7
# Not under his nose.
const BESIDE := 4.0
# From the cup to the floor; he says so a little before.
const DOZE := 9.0
const WOBBLE := 3.5
const POTS := 2

var player: CharacterBody3D
var mission: Node
var drops_left := 1
# {man, at, drugged, clock, warned, liquid, label}
var pots: Array[Dictionary] = []
var placed := false

func setup(job: Node, agent: CharacterBody3D) -> void:
	mission = job
	player = agent

static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

# Set out once the guards are on the site: by name, so a job always has its pots
# in the same places.
func set_out() -> void:
	placed = true
	var drinkers: Array = mission.call("security_roster").filter(func(man: Node) -> bool:
		return man.get("kind") == "patrol" and not man.has_meta("reinforcement") and (man.get("patrol_points") as Array).size() >= 2)
	drinkers.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	var navigator: RefCounted = NavGrid.for_level(get_parent().get_parent())
	for i in mini(POTS, drinkers.size()):
		var man: Node3D = drinkers[i * drinkers.size() / mini(POTS, drinkers.size())]
		var path: Array = man.get("patrol_points")
		var along: Vector3 = (path[1] - path[0]).normalized()
		# Just off his line at the start of it, where there is floor to stand it on.
		var cell: Vector2i = navigator.call("free_cell", path[0] + along.cross(Vector3.UP) * 0.7)
		if cell == NavGrid.NONE:
			continue
		var at := Vector3(cell.x * NavGrid.CELL, 0.0, cell.y * NavGrid.CELL)
		if flat(at, path[0]) > SIP - 0.2:
			continue
		pots.append(build(man, at))

func build(man: Node3D, at: Vector3) -> Dictionary:
	var stool := Node3D.new()
	stool.position = at
	add_child(stool)
	piece(stool, tube(0.16, 0.04), Vector3(0, 0.62, 0), Color(0.20, 0.12, 0.07))
	piece(stool, tube(0.03, 0.60), Vector3(0, 0.30, 0), Color(0.12, 0.12, 0.13), 0.7)
	piece(stool, tube(0.065, 0.24), Vector3(-0.04, 0.76, 0), Color(0.55, 0.12, 0.09), 0.5)
	piece(stool, tube(0.045, 0.05), Vector3(-0.04, 0.90, 0), Color(0.62, 0.64, 0.66), 0.8)
	var liquid := piece(stool, tube(0.035, 0.085), Vector3(0.09, 0.68, 0.03), Color(0.85, 0.84, 0.80))
	var label := Label3D.new()
	label.text = "COFFEE"
	label.position = Vector3(0, 1.15, 0)
	label.font_size = 30
	label.pixel_size = 0.0028
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.96, 0.78, 0.36)
	label.outline_size = 8
	label.visibility_range_end = 10.0
	stool.add_child(label)
	return {"man": man, "at": at, "drugged": false, "clock": -1.0, "warned": false, "liquid": liquid, "label": label}

static func tube(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	mesh.rings = 1
	return mesh

func piece(parent: Node3D, shape: Mesh, at: Vector3, tint: Color, metal := 0.0) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.metallic = metal
	material.roughness = 0.45
	mesh.material_override = material
	mesh.position = at
	parent.add_child(mesh)
	return mesh

func watched() -> bool:
	for man in mission.call("security_roster"):
		if int(man.get("health")) > 0 and bool(man.get("watching")):
			return true
	return false

# What E would do where the agent stands, doing it if asked.
func offer(asked: bool) -> String:
	if drops_left <= 0:
		return ""
	for pot in pots:
		var man: Node3D = pot["man"]
		if pot["drugged"] or int(man.get("health")) <= 0 or flat(player.global_position, pot["at"]) > REACH:
			continue
		if flat(man.global_position, pot["at"]) < BESIDE:
			return "Not with him standing there"
		if watched():
			return "Somebody is looking"
		if asked:
			drug(pot)
			return ""
		return "[E] Slip drops in the coffee (one dose)"
	return ""

func drug(pot: Dictionary) -> void:
	pot["drugged"] = true
	drops_left -= 1
	player.call("play_cue", "takedown", 0.4)
	(pot["label"] as Label3D).text = "DOSED"
	(pot["label"] as Label3D).modulate = Color(0.55, 0.85, 0.45)

func _physics_process(delta: float) -> void:
	if not placed:
		set_out()
	if is_instance_valid(player) and bool(player.get("controls_enabled")):
		advance(delta)

func advance(delta: float) -> void:
	for pot in pots:
		if not pot["drugged"]:
			continue
		var man: Node3D = pot["man"]
		if int(man.get("health")) <= 0:
			continue
		if float(pot["clock"]) < 0.0:
			if bool(man.call("at_ease")) and flat(man.global_position, pot["at"]) <= SIP:
				pot["clock"] = 0.0
				(pot["liquid"] as MeshInstance3D).hide()
				man.call("say", "Coffee. Finally.", 2.2)
			continue
		pot["clock"] = float(pot["clock"]) + delta
		if not pot["warned"] and float(pot["clock"]) >= DOZE - WOBBLE:
			pot["warned"] = true
			man.call("say", "Can't... keep my eyes...", 2.6)
		if float(pot["clock"]) >= DOZE:
			doze(man)

# Out cold, not hurt: whoever finds him thinks he nodded off.
func doze(man: Node3D) -> void:
	man.set_meta("asleep", true)
	man.set_meta("clean_clothes", true)
	man.call("fall", Vector3.FORWARD)
