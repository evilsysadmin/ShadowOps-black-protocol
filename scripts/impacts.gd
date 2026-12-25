extends RefCounted
# What a round does to what it lands on: a man bleeds, plate rings, a wall
# chips and keeps the hole.

const Effects = preload("res://scripts/effects.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

const MAX_HOLES := 24

static var hole_mesh: QuadMesh

# "along" is the way the round was travelling: the spray follows it out.
static func flesh(level: Node, at: Vector3, along: Vector3, heavy := false) -> void:
	var way := (along.normalized() + Vector3(0, 0.35, 0)).normalized()
	Effects.burst(level, at, Color(0.36, 0.02, 0.02, 0.92), 16 if heavy else 9, 2.6 if heavy else 1.7, 0.45, 0.032, -7.0, way, 38.0)

static func plate(level: Node, at: Vector3, normal: Vector3) -> void:
	Effects.sparks(level, at, normal)

static func surface(level: Node, at: Vector3, normal: Vector3, keeps_mark: bool) -> void:
	Effects.sparks(level, at, normal)
	Effects.burst(level, at + normal * 0.04, Color(0.56, 0.54, 0.50, 0.55), 6, 0.8, 0.5, 0.05, -0.5, normal if normal.length_squared() > 0.01 else Vector3.UP, 45.0)
	if keeps_mark:
		hole(level, at, normal)

static func hole(level: Node, at: Vector3, normal: Vector3) -> MeshInstance3D:
	if not level is Node3D or not (level as Node3D).is_inside_tree() or normal.length_squared() < 0.5:
		return null
	if hole_mesh == null:
		hole_mesh = QuadMesh.new()
		hole_mesh.size = Vector2(0.075, 0.075)
		var dark := GradientTexture2D.new()
		dark.width = 32
		dark.height = 32
		dark.fill = GradientTexture2D.FILL_RADIAL
		dark.fill_from = Vector2(0.5, 0.5)
		dark.fill_to = Vector2(0.5, 0.0)
		dark.gradient = Gradient.new()
		dark.gradient.offsets = PackedFloat32Array([0.0, 0.45, 0.75, 1.0])
		dark.gradient.colors = PackedColorArray([Color(0.01, 0.01, 0.01, 1.0), Color(0.03, 0.028, 0.025, 0.95), Color(0.22, 0.20, 0.18, 0.55), Color(0, 0, 0, 0)])
		var paint := Kinds.flat()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.albedo_texture = dark
		Kinds.paint(paint)
		hole_mesh.material = paint
	# The oldest hole makes way for the newest.
	var holes: Array = level.get_children().filter(func(child): return child.is_in_group("bullet_holes"))
	if holes.size() >= MAX_HOLES:
		level.remove_child(holes[0])
		holes[0].queue_free()
	var mark := MeshInstance3D.new()
	mark.add_to_group("bullet_holes")
	mark.mesh = hole_mesh
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.visibility_range_end = 30.0
	level.add_child(mark)
	var up := Vector3.RIGHT if absf(normal.y) > 0.9 else Vector3.UP
	mark.global_transform = Transform3D(Basis.looking_at(-normal, up), at + normal * 0.012)
	mark.reset_physics_interpolation()
	return mark
