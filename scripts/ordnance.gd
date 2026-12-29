extends Node3D
# Something on its way: a grenade lobbed to a spot and left to cook, or a rocket
# flying straight until it meets something. The ground is marked where it will
# go off, so there is always time to move.

const Blast = preload("res://scripts/blast.gd")
const Effects = preload("res://scripts/effects.gd")
const Earshot = preload("res://scripts/noise.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

enum Kind { GRENADE, ROCKET, FLASH }

const FLIGHT := 0.95
const ARC := 2.4
const FUSE := 1.5
# A stun grenade cooks for less.
const FLASH_FUSE := 1.0
const ROCKET_SPEED := 17.0
const BLAST_NOISE := 34.0

var kind: Kind = Kind.GRENADE
var player: CharacterBody3D
var shooter: CollisionObject3D
var from := Vector3.ZERO
var to := Vector3.ZERO
var radius := 4.0
var damage := 55
var age := 0.0
var mark: MeshInstance3D
var shell: MeshInstance3D
var trail_clock := 0.0

static func send(level: Node3D, what: Kind, start: Vector3, target: Vector3, blast_radius: float, blast_damage: int, agent: CharacterBody3D, owner_body: CollisionObject3D = null) -> Node3D:
	var thing: Node3D = load("res://scripts/ordnance.gd").new()
	thing.kind = what
	thing.from = start
	thing.to = target
	thing.radius = blast_radius
	thing.damage = blast_damage
	thing.player = agent
	thing.shooter = owner_body
	level.add_child(thing)
	return thing

func _ready() -> void:
	add_to_group("ordnance")
	var metal := Kinds.standard()
	metal.albedo_color = Color(0.12, 0.16, 0.10)
	metal.emission_enabled = true
	metal.emission = Color(1.0, 0.25, 0.1)
	metal.emission_energy_multiplier = 1.6 if kind == Kind.ROCKET else 0.6
	shell = MeshInstance3D.new()
	if kind != Kind.ROCKET:
		var ball := SphereMesh.new()
		ball.radius = 0.09
		ball.height = 0.18
		ball.radial_segments = 8
		ball.rings = 4
		shell.mesh = ball
	else:
		var tube := BoxMesh.new()
		tube.size = Vector3(0.11, 0.11, 0.55)
		shell.mesh = tube
	shell.material_override = metal
	shell.top_level = true
	add_child(shell)
	shell.global_position = from
	if kind == Kind.ROCKET and from.distance_to(to) > 0.1:
		shell.look_at(to, Vector3.UP)
	var paint := Kinds.flat()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	paint.disable_fog = true
	# Red means get off it; white means look away or get behind something.
	var warning := Color(0.55, 0.75, 1.0) if kind == Kind.FLASH else Color(1.0, 0.14, 0.08)
	paint.albedo_color = Color(warning, 0.6)
	var ring := TorusMesh.new()
	ring.inner_radius = radius - 0.12
	ring.outer_radius = radius
	ring.rings = 40
	ring.ring_segments = 4
	mark = MeshInstance3D.new()
	mark.mesh = ring
	mark.material_override = paint
	mark.scale.y = 0.08
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.top_level = true
	add_child(mark)
	# A wash inside the rim, so it reads as ground to get off and not a stray line.
	var wash := CylinderMesh.new()
	wash.top_radius = radius
	wash.bottom_radius = radius
	wash.height = 0.02
	wash.radial_segments = 40
	wash.rings = 1
	var faint := paint.duplicate() as StandardMaterial3D
	faint.albedo_color = Color(warning, 0.09)
	var inside := MeshInstance3D.new()
	inside.mesh = wash
	inside.material_override = faint
	inside.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The rim is squashed flat by its parent's scale; the wash already is.
	inside.scale.y = 1.0 / mark.scale.y
	mark.add_child(inside)
	mark.global_position = ground_under(to) + Vector3(0, 0.07, 0)

func ground_under(at: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3(0, 1.0, 0), at + Vector3(0, -4.0, 0))
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else at

func _physics_process(delta: float) -> void:
	age += delta
	var paint := mark.material_override as StandardMaterial3D
	paint.albedo_color.a = 0.35 + 0.45 * absf(sin(age * 11.0))
	if kind != Kind.ROCKET:
		var share := clampf(age / FLIGHT, 0.0, 1.0)
		shell.global_position = from.lerp(to, share) + Vector3(0, ARC * 4.0 * share * (1.0 - share), 0)
		if age >= FLIGHT + (FLASH_FUSE if kind == Kind.FLASH else FUSE):
			explode(to)
		return
	var here := shell.global_position
	var heading := (to - from).normalized()
	var next := here + heading * ROCKET_SPEED * delta
	var query := PhysicsRayQueryParameters3D.create(here, next)
	if is_instance_valid(shooter):
		query.exclude = [shooter.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		explode(hit["position"] - heading * 0.1)
		return
	shell.global_position = next
	trail_clock -= delta
	if trail_clock <= 0.0:
		trail_clock = 0.06
		Effects.burst(get_parent(), here, Color(0.55, 0.52, 0.48, 0.6), 3, 0.4, 0.5, 0.11, 0.6)
	if from.distance_to(next) >= from.distance_to(to):
		explode(to)

func explode(at: Vector3) -> void:
	set_physics_process(false)
	if kind == Kind.FLASH:
		Blast.dazzle(get_parent() as Node3D, at, radius, player)
		queue_free()
		return
	var by_player := is_instance_valid(shooter) and shooter == player
	Blast.detonate(get_parent() as Node3D, at, radius, damage, player, by_player)
	if by_player:
		Earshot.emit(get_parent() as Node3D, at, BLAST_NOISE, true)
	queue_free()
