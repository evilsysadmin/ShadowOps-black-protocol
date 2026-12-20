extends RefCounted
# What the agent does that guards can hear. Radii are planar metres; walls do
# not muffle.

const GUNSHOT := 14.0
const SPRINT := 4.5
const LURE := 9.0

# gunfire: guards who hear it take cover and call it in instead of walking over.
static func emit(level: Node, at: Vector3, radius: float, gunfire := false) -> int:
	var heard := 0
	show_pulse(level, at, radius)
	for member in level.get_children():
		if member is Node3D and member.is_in_group("field_security"):
			var offset := (member as Node3D).global_position - at
			if Vector2(offset.x, offset.z).length() <= radius and bool(member.call("hear_gunfire" if gunfire else "hear_noise", at)):
				heard += 1
	return heard

# A ring that spreads along the floor to the radius guards can hear, so the
# agent sees how far a sound carried. Purely visual.
static func show_pulse(level: Node, at: Vector3, radius: float) -> void:
	if not level is Node3D or not (level as Node3D).is_inside_tree():
		return
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.07
	mesh.outer_radius = radius
	mesh.rings = 48
	mesh.ring_segments = 4
	ring.mesh = mesh
	ring.scale = Vector3(0.05, 0.05, 0.05)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.95, 0.72, 0.40, 0.55)
	material.no_depth_test = true
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.name = "NoisePulse"
	level.add_child(ring)
	ring.global_position = Vector3(at.x, 0.12, at.z)
	ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var tween := ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3.ONE, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.7)
	tween.chain().tween_callback(ring.queue_free)
