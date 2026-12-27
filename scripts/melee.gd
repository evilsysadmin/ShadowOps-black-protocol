extends Node3D
# The two ways of finishing a man that he does not wake from. The wire takes a
# couple of seconds out in the open with both hands busy and leaves his clothes
# clean; the knife is over at once and ruins them. Both are silent. (E, the bare
# handed knock out, is the third: see guard.take_down.)

const Effects = preload("res://scripts/effects.gd")
const GARROTE_SECONDS := 2.2
const BLADE_SECONDS := 0.65
# How close behind him the agent stands to get the wire over.
const BEHIND := 0.42

var agent: CharacterBody3D
var man: Node3D
var left := 0.0
var health_at_start := 0
var blade_left := 0.0
var wire: Array[MeshInstance3D] = []
var grips: Array[MeshInstance3D] = []
var blade: Node3D

func setup(who: CharacterBody3D) -> void:
	agent = who
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.78, 0.80, 0.84)
	steel.metallic = 0.7
	steel.roughness = 0.3
	steel.emission_enabled = true
	steel.emission = Color(0.12, 0.13, 0.15)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.25, 0.14, 0.07)
	for i in 2:
		var strand := CylinderMesh.new()
		strand.top_radius = 0.006
		strand.bottom_radius = 0.006
		strand.height = 1.0
		strand.radial_segments = 5
		strand.rings = 1
		wire.append(piece(strand, steel, self))
		var handle := CylinderMesh.new()
		handle.top_radius = 0.02
		handle.bottom_radius = 0.02
		handle.height = 0.11
		handle.radial_segments = 8
		handle.rings = 1
		grips.append(piece(handle, wood, self))
	blade = Node3D.new()
	add_child(blade)
	var edge := PrismMesh.new()
	edge.size = Vector3(0.036, 0.19, 0.008)
	var point := piece(edge, steel, blade)
	point.position = Vector3(0, -0.15, 0)
	point.rotation.x = PI
	var haft := BoxMesh.new()
	haft.size = Vector3(0.028, 0.11, 0.022)
	piece(haft, wood, blade)
	show_wire(false)
	blade.visible = false

func piece(mesh: Mesh, material: Material, under: Node3D) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.material_override = material
	under.add_child(made)
	return made

func busy() -> bool:
	return man != null

# Gets the wire round his neck. False if he is not there to be taken.
func strangle(target: Node3D) -> bool:
	if busy() or target == null or not bool(target.call("open_to_takedown", agent.global_position)):
		return false
	man = target
	left = GARROTE_SECONDS
	health_at_start = int(agent.get("health"))
	man.set("held", true)
	agent.set("strangling", man)
	agent.call("play_cue", "takedown", 0.3)
	return true

func stab(target: Node3D) -> bool:
	if busy() or target == null:
		return false
	var from := agent.global_position
	var at := target.global_position + Vector3(0, 1.35, 0)
	if not bool(target.call("finish_by_hand", from, "stabbed")):
		return false
	Effects.burst(agent.get_parent(), at, Color(0.45, 0.02, 0.02), 14, 1.6, 0.45, 0.035, 6.0)
	blade_left = BLADE_SECONDS
	agent.call("face", target.global_position, BLADE_SECONDS)
	agent.call("play_cue", "takedown")
	return true

# Returns true on the frame a strangling is finished.
func advance(delta: float) -> bool:
	blade_left = maxf(0.0, blade_left - delta)
	place_blade()
	if man == null:
		return false
	if not is_instance_valid(man) or int(man.get("health")) <= 0:
		let_go()
		return false
	# Anything that gets to the agent breaks his grip.
	if int(agent.get("health")) < health_at_start:
		let_go()
		return false
	left -= delta
	agent.call("act_openly", 0.4)
	var ahead: Vector3 = man.get("facing")
	var behind := man.global_position - Vector3(ahead.x, 0.0, ahead.z).normalized() * BEHIND
	behind.y = agent.global_position.y
	agent.global_position = agent.global_position.lerp(behind, 1.0 - exp(-14.0 * delta))
	agent.call("face", man.global_position, 0.2)
	draw_wire()
	if left > 0.0:
		return false
	var done := man
	var finished := bool(done.call("finish_by_hand", agent.global_position, "strangled"))
	let_go()
	return finished

func let_go() -> void:
	if man != null and is_instance_valid(man):
		man.set("held", false)
	man = null
	left = 0.0
	agent.set("strangling", null)
	show_wire(false)

func show_wire(on: bool) -> void:
	for part in wire + grips:
		part.visible = on

# Hand, throat, hand.
func draw_wire() -> void:
	var model: Node3D = agent.get("model")
	var ahead: Vector3 = man.get("facing")
	var throat := man.global_position + Vector3(0, 1.47, 0) + ahead * 0.09
	for i in 2:
		var hand: Vector3 = model.call("palm", i)
		var run := throat - hand
		var strand: MeshInstance3D = wire[i]
		strand.visible = run.length() > 0.02
		if strand.visible:
			var y := run.normalized()
			var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD).normalized()
			strand.global_transform = Transform3D(Basis(x, y * run.length(), x.cross(y)), hand + run * 0.5)
		grips[i].visible = true
		grips[i].global_position = hand

func place_blade() -> void:
	blade.visible = blade_left > 0.0
	if not blade.visible:
		return
	var model: Node3D = agent.get("model")
	var forearm: Node3D = (model.get("elbows") as Array)[1]
	blade.global_transform = Transform3D(forearm.global_transform.basis.orthonormalized(), model.call("palm", 1))
