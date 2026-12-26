extends RefCounted
const Kinds = preload("res://scripts/material_kinds.gd")
# Small one-shot particle effects. Purely visual: nothing here touches gameplay,
# and every effect frees itself.

const MAX_LIVE := 24

static func burst(level: Node, at: Vector3, tint: Color, amount: int, speed: float, life: float, size: float, gravity: float, direction := Vector3.UP, spread := 180.0, glow := false, radius := 0.0) -> CPUParticles3D:
	if not level is Node3D or not (level as Node3D).is_inside_tree():
		return null
	# A long firefight must not pile up effects.
	var live := 0
	for child in level.get_children():
		if child is CPUParticles3D and child.is_in_group("fx"):
			live += 1
	if live >= MAX_LIVE:
		return null
	var particles := CPUParticles3D.new()
	particles.add_to_group("fx")
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = amount
	particles.lifetime = life
	if radius > 0.0:
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		particles.emission_sphere_radius = radius
	particles.direction = direction
	particles.spread = spread
	particles.initial_velocity_min = speed * 0.5
	particles.initial_velocity_max = speed
	particles.gravity = Vector3(0, gravity, 0)
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.2
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	var material := Kinds.flat()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	Kinds.paint(material)
	if glow:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.disable_fog = true
	material.albedo_color = tint
	mesh.material = material
	particles.mesh = mesh
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	particles.color_ramp = fade
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Placed before it enters the tree: a particle system moved afterwards can
	# keep emitting from the origin.
	particles.position = (level as Node3D).to_local(at)
	particles.local_coords = true
	level.add_child(particles)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
	return particles

# Soft pale puff kicked up by a running step.
static func dust(level: Node, at: Vector3) -> void:
	burst(level, at + Vector3(0, 0.05, 0), Color(0.62, 0.66, 0.70, 0.45), 3, 0.9, 0.45, 0.06, -0.6, Vector3.UP, 70.0)

# A spent round hitting the ground: a taller spurt than a footstep, and grit.
static func short_round(level: Node, at: Vector3) -> void:
	burst(level, at + Vector3(0, 0.05, 0), Color(0.62, 0.58, 0.50, 0.65), 18, 2.6, 0.75, 0.11, -3.5, Vector3.UP, 32.0)
	burst(level, at + Vector3(0, 0.05, 0), Color(1.0, 0.85, 0.55, 1.0), 4, 2.6, 0.25, 0.025, -9.0, Vector3.UP, 60.0, true)

# Rises off the agent when a job is done.
static func pickup(level: Node, at: Vector3) -> void:
	burst(level, at, Color(0.45, 0.95, 0.88, 0.9), 26, 1.6, 1.0, 0.032, 1.4, Vector3.UP, 55.0, true, 0.45)

# Heavier cloud where a guard goes down.
static func puff(level: Node, at: Vector3) -> void:
	burst(level, at + Vector3(0, 0.2, 0), Color(0.55, 0.58, 0.60, 0.55), 12, 1.4, 0.7, 0.14, -0.8, Vector3.UP, 85.0, false, 0.25)

# Where a round lands.
static func sparks(level: Node, at: Vector3, normal: Vector3) -> void:
	burst(level, at, Color(1.0, 0.78, 0.38, 1.0), 10, 3.6, 0.35, 0.035, -9.0, normal if normal.length_squared() > 0.01 else Vector3.UP, 50.0, true)

# A short bright burst at a muzzle, thrown forward.
static func muzzle_flash(level: Node, at: Vector3, direction: Vector3, strength := 1.0) -> void:
	burst(level, at, Color(1.0, 0.86, 0.50, 1.0), maxi(2, int(round(8.0 * strength))), 3.0 * strength, 0.14, 0.07 * strength, 0.0, direction, 22.0, true)

const MAX_TRACERS := 10

# A bullet's path for a moment: a thin bright streak from muzzle to the point it ends.
static func tracer(level: Node, from: Vector3, to: Vector3, tint := Color(1.0, 0.82, 0.45), life := 0.07) -> MeshInstance3D:
	if not level is Node3D or not (level as Node3D).is_inside_tree() or from.distance_to(to) < 0.1:
		return null
	var live := 0
	for child in level.get_children():
		if child.is_in_group("tracer"):
			live += 1
	if live >= MAX_TRACERS:
		return null
	var streak := MeshInstance3D.new()
	streak.add_to_group("tracer")
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.03, 0.03, 1.0)
	var material := Kinds.flat()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.disable_fog = true
	material.albedo_color = tint
	mesh.material = material
	streak.mesh = mesh
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streak.top_level = true
	level.add_child(streak)
	var direction := (to - from).normalized()
	var up := Vector3.UP if absf(direction.y) < 0.95 else Vector3.RIGHT
	streak.global_transform = Transform3D(Basis.looking_at(direction, up).scaled(Vector3(1, 1, from.distance_to(to))), (from + to) * 0.5)
	var timer := level.get_tree().create_timer(life)
	# Bound to the streak itself, so it is dropped if the streak is gone first.
	timer.timeout.connect(streak.queue_free)
	return streak
