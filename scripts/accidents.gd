extends Node3D
# Two ways a mark can die that nobody will call murder: something in the glass
# he comes back to, or something heavy hung over a spot on his round. Bodies made
# this way carry "accident": guards go to look but raise nothing, and a client
# who is never asked a question pays extra.

const Earshot = preload("res://scripts/noise.gd")
const Effects = preload("res://scripts/effects.gd")
const SceneGroups = preload("res://scripts/scene_groups.gd")
const REACH := 1.4
# How near the glass or the load's shadow counts.
const BESIDE_GLASS := 4.0
const CRUSH := 1.25
# He settles, and a moment later takes a mouthful.
const SIP_AFTER := 2.5
const HUNG := 2.75
const FALL_SECONDS := 0.45
const CRASH_NOISE := 14.0

var mark: Node3D
var player: CharacterBody3D
# Which stop of his round he drinks at.
var drink_stop := -1
var glass_at := Vector3.INF
var winch_at := Vector3.INF
var under := Vector3.INF
# A chandelier indoors over the tables; a slung pallet anywhere else.
var chandelier := false

var spiked := false
var released := false
var landed := false
var fall_clock := 0.0
var weight: Node3D
var cables: Array[Node3D] = []
var liquid: MeshInstance3D
var labels := {}

func _ready() -> void:
	name = "Accidents"
	player = get_parent().get_node("Agent") as CharacterBody3D
	build_table()
	build_load()
	build_winch()

static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

# What E would do where the agent stands, doing it if asked.
func offer(asked: bool) -> String:
	if not is_instance_valid(mark) or int(mark.get("health")) <= 0:
		return ""
	var at := player.global_position
	if not spiked and flat(at, glass_at) <= REACH:
		if flat(mark.global_position, glass_at) < BESIDE_GLASS:
			return "Not with him standing there"
		if watched():
			return "Somebody is looking"
		if asked:
			spike()
			return ""
		return "[E] Spike his drink"
	if not released and flat(at, winch_at) <= REACH:
		if watched():
			return "Somebody is looking"
		if asked:
			release()
			return ""
		return "[E] Let the load go"
	return ""

func watched() -> bool:
	for guard in SceneGroups.under(get_parent(), ["field_security"]):
		if int(guard.get("health")) > 0 and bool(guard.get("watching")):
			return true
	return false

func spike() -> void:
	spiked = true
	player.call("play_cue", "takedown", 0.4)
	(liquid.material_override as StandardMaterial3D).albedo_color = Color(0.55, 0.62, 0.20)
	hide_label("glass")

func release() -> void:
	released = true
	player.call("play_cue", "latch")
	hide_label("winch")
	for cable in cables:
		cable.visible = false

func _physics_process(delta: float) -> void:
	if not is_instance_valid(mark) or not bool(player.get("controls_enabled")):
		return
	if int(mark.get("health")) <= 0:
		# Back at a checkpoint after it: the load is already on him.
		if not released and str(mark.get_meta("accident", "")) == "load":
			release()
			landed = true
			weight.position.y = 0.0
	elif spiked and drinking():
		kill(mark, "drink")
	if released and not landed:
		fall_clock += delta
		var part := minf(1.0, fall_clock / FALL_SECONDS)
		weight.position.y = HUNG * (1.0 - part * part)
		if part >= 1.0:
			land()

func drinking() -> bool:
	return int(mark.get("mood")) == 0 and bool(mark.get("arrived")) and int(mark.get("stop")) == drink_stop \
		and float(mark.get("at_stop")) >= SIP_AFTER

# Whoever is under it, mark or not.
func land() -> void:
	landed = true
	for person in SceneGroups.under(get_parent(), ["field_security", "civilians"]):
		if int(person.get("health")) > 0 and flat((person as Node3D).global_position, under) <= CRUSH:
			kill(person, "load")
	Effects.dust(get_parent(), under)
	Effects.puff(get_parent(), under)
	player.call("play_cue", "impact")
	player.call("play_cue", "distraction")
	Earshot.emit(get_parent(), under, CRASH_NOISE)

func kill(person: Node, how: String) -> void:
	person.set_meta("accident", how)
	person.call("fall", Vector3.FORWARD)

func hide_label(key: String) -> void:
	(labels[key] as Label3D).visible = false

func piece(parent: Node3D, shape: Mesh, at: Vector3, tint: Color, metal := 0.0, rough := 0.8, glow := false) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.metallic = metal
	material.roughness = rough
	if tint.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow:
		material.emission_enabled = true
		material.emission = tint
		material.emission_energy_multiplier = 1.6
	mesh.material_override = material
	mesh.position = at
	parent.add_child(mesh)
	return mesh

static func box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh

static func tube(radius: float, height: float, top := -1.0) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0.0 else top
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 1
	return mesh

func tag(key: String, text: String, at: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.font_size = 30
	label.pixel_size = 0.0028
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.96, 0.78, 0.36)
	label.outline_size = 8
	label.visibility_range_end = 14.0
	add_child(label)
	labels[key] = label

func build_table() -> void:
	var table := Node3D.new()
	table.position = glass_at
	add_child(table)
	var wood := Color(0.16, 0.09, 0.05)
	piece(table, tube(0.17, 0.03), Vector3(0, 0.015, 0), wood)
	piece(table, tube(0.03, 0.88), Vector3(0, 0.46, 0), Color(0.55, 0.45, 0.24), 0.8, 0.35)
	piece(table, tube(0.24, 0.035), Vector3(0, 0.92, 0), wood, 0.1, 0.4)
	liquid = piece(table, tube(0.028, 0.06, 0.036), Vector3(0.04, 0.975, 0.02), Color(0.72, 0.38, 0.10), 0.0, 0.15)
	piece(table, tube(0.031, 0.11, 0.043), Vector3(0.04, 0.995, 0.02), Color(0.78, 0.90, 0.95, 0.30), 0.0, 0.05)
	# The bottle it was poured from.
	piece(table, tube(0.038, 0.17), Vector3(-0.08, 1.025, -0.04), Color(0.10, 0.22, 0.12, 0.85), 0.0, 0.1)
	piece(table, tube(0.012, 0.08), Vector3(-0.08, 1.15, -0.04), Color(0.10, 0.22, 0.12, 0.85), 0.0, 0.1)
	tag("glass", "HIS GLASS", glass_at + Vector3(0, 1.5, 0))

func build_load() -> void:
	weight = Node3D.new()
	weight.position = under + Vector3(0, HUNG, 0)
	add_child(weight)
	var iron := Color(0.12, 0.12, 0.13)
	if chandelier:
		var brass := Color(0.72, 0.55, 0.22)
		for ring in [[0.62, 0.18], [0.38, 0.48]]:
			var torus := TorusMesh.new()
			torus.inner_radius = float(ring[0]) - 0.05
			torus.outer_radius = float(ring[0])
			piece(weight, torus, Vector3(0, float(ring[1]), 0), brass, 0.85, 0.3)
			for i in 8:
				var turn := TAU * i / 8.0
				var spot := Vector3(cos(turn), 0, sin(turn)) * (float(ring[0]) - 0.025)
				piece(weight, tube(0.014, 0.10), spot + Vector3(0, float(ring[1]) + 0.07, 0), Color(0.92, 0.88, 0.78))
				piece(weight, tube(0.018, 0.05, 0.002), spot + Vector3(0, float(ring[1]) + 0.145, 0), Color(1.0, 0.72, 0.36), 0.0, 1.0, true)
				piece(weight, tube(0.004, 0.11, 0.022), spot + Vector3(0, float(ring[1]) - 0.09, 0), Color(0.82, 0.92, 1.0, 0.55), 0.2, 0.05)
		piece(weight, tube(0.045, 0.62), Vector3(0, 0.34, 0), brass, 0.85, 0.3)
		for i in 4:
			var turn := TAU * i / 4.0
			var arm := piece(weight, box(Vector3(0.62, 0.025, 0.025)), Vector3(cos(turn), 0, sin(turn)) * 0.3 + Vector3(0, 0.18, 0), brass, 0.85, 0.3)
			arm.rotation.y = -turn
	else:
		var plank := Color(0.46, 0.31, 0.16)
		for x in [-0.42, 0.0, 0.42]:
			show_up(piece(weight, box(Vector3(0.36, 0.05, 1.3)), Vector3(x, 0.12, 0), plank))
		for z in [-0.55, 0.55]:
			show_up(piece(weight, box(Vector3(1.2, 0.09, 0.12)), Vector3(0, 0.05, z), plank.darkened(0.25)))
		for spot in [[-0.28, 0.0, -0.22, 0.56], [0.32, 0.0, 0.10, 0.48], [-0.05, 0.56, -0.05, 0.42]]:
			var side := float(spot[3])
			var at := Vector3(float(spot[0]), 0.145 + float(spot[1]) + side * 0.5, float(spot[2]))
			show_up(piece(weight, box(Vector3.ONE * side), at, Color(0.56, 0.40, 0.21)))
			show_up(piece(weight, box(Vector3(side + 0.02, 0.06, side + 0.02)), at, iron.lightened(0.25), 0.3, 0.5))
		# Hazard bands round the pallet's edge: the eye finds them before the crates.
		for i in 8:
			var along := -0.525 + 0.15 * i
			var paint := Color(0.95, 0.68, 0.08) if i % 2 == 0 else Color(0.05, 0.05, 0.05)
			for edge in [-0.665, 0.665]:
				show_up(piece(weight, box(Vector3(0.15, 0.11, 0.012)), Vector3(along, 0.07, edge), paint), 0.7)
				show_up(piece(weight, box(Vector3(0.012, 0.11, 0.15)), Vector3(signf(edge) * 0.605, 0.07, along), paint), 0.7)
	# Slings up to the hook, and the line that holds it all.
	var hook := under + Vector3(0, HUNG + 1.75, 0)
	for corner in [Vector3(-0.55, 0, -0.55), Vector3(0.55, 0, -0.55), Vector3(-0.55, 0, 0.55), Vector3(0.55, 0, 0.55)]:
		cables.append(strand(under + corner * (0.8 if chandelier else 1.0) + Vector3(0, HUNG + 0.18, 0), hook, iron))
	cables.append(strand(hook, hook + Vector3(0, 0.9, 0), iron))
	piece(self, box(Vector3(0.30, 0.12, 0.30)), hook + Vector3(0, 0.95, 0), iron, 0.7, 0.4)
	# A work lamp by the hook, so what hangs there can be seen at night.
	var lamp := OmniLight3D.new()
	lamp.position = under + Vector3(0.9, HUNG + 1.1, 0.9)
	lamp.light_color = Color(1.0, 0.76, 0.48)
	lamp.light_energy = 0.9
	lamp.omni_range = 4.0
	add_child(lamp)
	# Where it will come down, chalked on the floor.
	var mark_ring := TorusMesh.new()
	mark_ring.inner_radius = CRUSH - 0.08
	mark_ring.outer_radius = CRUSH - 0.04
	var ring := piece(self, mark_ring, under + Vector3(0, 0.015, 0), Color(0.96, 0.78, 0.36, 0.45))
	ring.scale.y = 0.1

# The hook's lamp is above the load, so from the floor every face of it would be
# black. A little light of its own keeps its shapes readable without another lamp.
func show_up(mesh: MeshInstance3D, strength := 0.28) -> void:
	var material := mesh.material_override as StandardMaterial3D
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = strength

func strand(from: Vector3, to: Vector3, tint: Color) -> MeshInstance3D:
	var mesh := piece(self, tube(0.012, from.distance_to(to)), from.lerp(to, 0.5), tint, 0.7, 0.4)
	var along := (to - from).normalized()
	if along.cross(Vector3.UP).length() > 0.001:
		mesh.transform.basis = Basis(Vector3.UP.cross(along).normalized(), Vector3.UP.angle_to(along))
	return mesh

func build_winch() -> void:
	var winch := Node3D.new()
	winch.position = winch_at
	add_child(winch)
	var iron := Color(0.14, 0.14, 0.15)
	piece(winch, box(Vector3(0.36, 0.04, 0.36)), Vector3(0, 0.02, 0), iron, 0.6, 0.5)
	piece(winch, box(Vector3(0.09, 1.0, 0.09)), Vector3(0, 0.52, 0), iron, 0.6, 0.5)
	var drum := piece(winch, tube(0.11, 0.22), Vector3(0, 1.0, 0), Color(0.55, 0.40, 0.14), 0.7, 0.4)
	drum.rotation.z = PI / 2.0
	piece(winch, box(Vector3(0.03, 0.26, 0.03)), Vector3(0.14, 1.09, 0), Color(0.62, 0.12, 0.10))
	tag("winch", "WINCH", winch_at + Vector3(0, 1.5, 0))
