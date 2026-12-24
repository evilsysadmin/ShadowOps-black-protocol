extends MeshInstance3D
# Something small thrown to make a noise where the thrower is not: it flies in an
# arc, and only when it lands does anyone hear it.

const Kinds = preload("res://scripts/material_kinds.gd")
const Effects = preload("res://scripts/effects.gd")
const SPEED := 15.0
const SHORTEST := 0.25
const LONGEST := 0.7

static var can: CylinderMesh

var from := Vector3.ZERO
var to := Vector3.ZERO
var flight := SHORTEST
var age := 0.0
# Called once, with where it landed.
var landed: Callable

static func flight_time(a: Vector3, b: Vector3) -> float:
	return clampf(a.distance_to(b) / SPEED, SHORTEST, LONGEST)

static func throw(parent: Node, start: Vector3, spot: Vector3, on_landing: Callable) -> Node3D:
	var thing := load("res://scripts/thrown_lure.gd").new() as MeshInstance3D
	thing.name = "ThrownLure"
	thing.set("from", start)
	thing.set("to", spot)
	thing.set("flight", flight_time(start, spot))
	thing.set("landed", on_landing)
	thing.add_to_group("thrown_lures")
	parent.add_child(thing)
	thing.global_position = start
	return thing

func _ready() -> void:
	if can == null:
		can = CylinderMesh.new()
		can.top_radius = 0.035
		can.bottom_radius = 0.035
		can.height = 0.11
		can.radial_segments = 8
		can.rings = 1
		var tin := Kinds.standard()
		tin.albedo_color = Color(0.62, 0.65, 0.68)
		tin.metallic = 0.6
		tin.roughness = 0.35
		can.material = tin
	mesh = can
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _physics_process(delta: float) -> void:
	age += delta
	var along := clampf(age / flight, 0.0, 1.0)
	# The longer the throw, the higher it goes.
	var rise := 4.0 * along * (1.0 - along) * (0.35 + from.distance_to(to) * 0.08)
	global_position = from.lerp(to, along) + Vector3(0, rise, 0)
	rotate_object_local(Vector3.RIGHT, delta * 14.0)
	if along >= 1.0:
		land()

# Ends the flight where it was aimed, wherever it has got to.
func land() -> void:
	if not is_physics_processing():
		return
	set_physics_process(false)
	remove_from_group("thrown_lures")
	Effects.dust(get_parent(), to)
	if landed.is_valid():
		landed.call(to)
	queue_free()
