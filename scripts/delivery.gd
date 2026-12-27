extends "res://scripts/site_moment.gd"
# A van comes up the road, the vehicle gate opens for it, and part of the guard
# comes over to unload. While it is there the gate stands open.

const CarDressing = preload("res://scripts/car_dressing.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

const SPEED := 3.2
# The driver waits for anyone this close ahead of him.
const WAIT_FOR := 3.4
# The gate starts to open when the van is this close to it.
const GATE_REACH := 9.0

var van: Node3D
var bulk: CollisionShape3D
var start := Vector3.ZERO
var stop := Vector3.ZERO
# How far along its way in the van is, 0 at the road and 1 parked.
var along := 0.0
var leaving := false
var gate: Dictionary = {}

func _ready() -> void:
	super._ready()
	var way: Dictionary = plan.get("van", {})
	var from: Array = way.get("from", [0, 0])
	var to: Array = way.get("to", [0, 0])
	start = Vector3(from[0], 0.0, from[1])
	stop = Vector3(to[0], 0.0, to[1])
	build_van()
	park(false)

func build_van() -> void:
	van = Node3D.new()
	van.name = "Van"
	add_child(van)
	var finishes := {
		"paint": coat(Color(0.62, 0.64, 0.66), 0.35, 0.2), "tyre": coat(Color(0.02, 0.02, 0.022), 0.9, 0.0),
		"glass": coat(Color(0.06, 0.09, 0.12), 0.08, 0.7), "trim": coat(Color(0.55, 0.57, 0.6), 0.25, 0.9),
		"headlight": coat(Color(1.0, 0.94, 0.80), 0.3, 0.0, 2.0), "tail": coat(Color(0.9, 0.05, 0.03), 0.3, 0.0, 1.0),
	}
	for piece: Array in CarDressing.pieces("van"):
		var mesh := MeshInstance3D.new()
		mesh.mesh = piece[1]
		mesh.material_override = finishes[piece[0]]
		van.add_child(mesh)
	# Solid: it stops bullets and can be hidden behind.
	var body := StaticBody3D.new()
	bulk = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.96, 2.0, 4.42)
	bulk.shape = shape
	bulk.position.y = 1.05
	body.add_child(bulk)
	van.add_child(body)

func coat(colour: Color, rough: float, metal: float, glow := 0.0) -> StandardMaterial3D:
	var material := Kinds.standard()
	material.albedo_color = colour
	material.roughness = rough
	material.metallic = metal
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = colour
		material.emission_energy_multiplier = glow
	return material

func find_gate() -> void:
	if gate.is_empty():
		var mission := get_parent().get_node_or_null("Mission")
		if mission != null and mission.get("doors") != null:
			gate = mission.get("doors").call("door_named", str(plan.get("gate", "")))

func hold_gate(open: bool) -> void:
	find_gate()
	if not gate.is_empty():
		gate["by_player"] = open

func park(shown: bool) -> void:
	van.visible = shown
	bulk.disabled = not shown
	van.position = start.lerp(stop, along)
	# Its nose is along -Z: in on the way in, and it backs out.
	var heading := stop - start
	van.rotation.y = atan2(-heading.x, -heading.z)

# Nobody is run over: it stands until the way is clear.
func blocked() -> bool:
	var player := get_parent().get_node_or_null("Agent") as Node3D
	if player == null:
		return false
	var ahead := (start - stop if leaving else stop - start).normalized()
	var offset := player.global_position - van.position
	offset.y = 0.0
	var forward := offset.dot(ahead)
	return forward > 0.0 and forward < WAIT_FOR + 1.0 and (offset - ahead * forward).length() < 1.6

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	var player := get_parent().get_node_or_null("Agent")
	if player != null and bool(player.get("controls_enabled")):
		drive(delta)

# The van and the gate follow the clock of the moment.
func drive(delta: float) -> void:
	var wanted := phase != Phase.WAITING
	leaving = not wanted and along > 0.0
	if not wanted and along <= 0.0:
		return
	if not blocked():
		along = move_toward(along, 1.0 if wanted else 0.0, delta * SPEED / maxf(start.distance_to(stop), 0.1))
	park(wanted or along > 0.0)
	find_gate()
	if gate.is_empty():
		return
	var near: bool = van.position.distance_to(gate["at"]) <= GATE_REACH
	# Open while it unloads, and for as long as the van is in the gateway.
	hold_gate(phase == Phase.SPEAKING or (along > 0.0 and near))

func face_point() -> Vector3:
	return stop
