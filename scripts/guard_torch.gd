extends Node3D
const Kinds = preload("res://scripts/material_kinds.gd")
# A guard's hand torch. He switches it on where no lamp reaches and while he is
# searching; whoever stands in the beam is seen, crouched or not.

const REACH := 13.0
# How far down the beam its bearer makes anybody out, and how near the light
# gives a crouching man away: past that it is too thin to do either well.
const SEES := 9.0
const FLUSHES := 6.0
const HALF_ANGLE := 0.40
const MOUNT := Vector3(-0.17, 1.36, -0.22)
# A spot counts as dark when no lamp has it within this share of its range.
const LAMP_SHARE := 1.0
# Past these distances from the agent the light is dropped, then the beam too.
const LIT_DISTANCE := 24.0
const DRAW_DISTANCE := 40.0

static var cone_mesh: ArrayMesh
static var cone_material: ShaderMaterial

var beam: MeshInstance3D
var light: SpotLight3D
var lit := false
# Shot out of his hand: it never comes back on.
var broken := false
var length := REACH
# How far ahead it lets its bearer make things out: to the first wall.
var throw := REACH
var check_clock := 0.0
var lamps: Array = []
var gathered := false

func _init() -> void:
	name = "Torch"
	position = MOUNT
	rotation.x = -0.10
	light = SpotLight3D.new()
	light.spot_angle = rad_to_deg(HALF_ANGLE)
	light.light_color = Color(1.0, 0.93, 0.78)
	light.light_energy = 3.2
	light.spot_attenuation = 0.7
	light.shadow_enabled = false
	add_child(light)
	# The lens itself: a glint that shows who is carrying, even head on.
	var lens := MeshInstance3D.new()
	var bulb := SphereMesh.new()
	bulb.radius = 0.028
	bulb.height = 0.056
	bulb.radial_segments = 8
	bulb.rings = 4
	var glow := Kinds.flat()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.96, 0.84)
	bulb.material = glow
	lens.mesh = bulb
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lens)
	beam = MeshInstance3D.new()
	beam.mesh = shared_cone()
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	visible = false

# The lens leads the hand that holds it, but never pokes through a wall.
func follow(hand: Vector3) -> void:
	var guard := get_parent() as CollisionObject3D
	var lens := hand - guard.global_transform.basis.z * 0.12
	var chest := guard.global_position + Vector3(0, hand.y - guard.global_position.y, 0)
	var query := PhysicsRayQueryParameters3D.create(chest, lens)
	query.exclude = [guard.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	global_position = lens if hit.is_empty() else (hit["position"] as Vector3).move_toward(chest, 0.05)

# A beam in damp air has no rim: it thins out towards its silhouette, and nearly
# vanishes when seen down its own axis, where the flat cone read as a glass dome.
const BEAM := """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float strength = 1.5;
varying vec3 local;
varying vec3 to_eye;
void vertex() {
	local = VERTEX;
	to_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
}
void fragment() {
	float facing = pow(abs(dot(normalize(local.xy + vec2(1e-5)), normalize(to_eye.xy + vec2(1e-5)))), 2.0);
	float sideways = 1.0 - 0.85 * smoothstep(0.70, 0.97, abs(normalize(to_eye).z));
	ALBEDO = COLOR.rgb * COLOR.a * facing * sideways * strength;
	ALPHA = 1.0;
}
"""

# A unit-long open cone along -Z, bright at the lens and gone at the far end.
static func shared_cone() -> ArrayMesh:
	if cone_mesh != null:
		return cone_mesh
	var shader := Shader.new()
	shader.code = BEAM
	cone_material = ShaderMaterial.new()
	cone_material.shader = shader
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radius := tan(HALF_ANGLE * 0.8)
	var sides := 20
	for i in sides:
		tool.set_color(Color(1.0, 0.93, 0.76, 0.17))
		tool.add_vertex(Vector3.ZERO)
		for step in [i, i + 1]:
			var angle := TAU * float(step) / float(sides)
			tool.set_color(Color(1.0, 0.93, 0.76, 0.0))
			tool.add_vertex(Vector3(cos(angle) * radius, sin(angle) * radius, -1.0))
	tool.set_material(cone_material)
	cone_mesh = tool.commit()
	return cone_mesh

# Called every physics tick by the guard carrying it.
func advance(delta: float, searching: bool, alive: bool, viewer: Vector3) -> void:
	if not alive or broken:
		lit = false
		visible = false
		return
	check_clock -= delta
	if check_clock > 0.0:
		return
	check_clock = 0.2
	var guard := get_parent() as CollisionObject3D
	lit = searching or in_dark(guard.get_parent(), guard.global_position)
	var away := viewer.distance_to(guard.global_position)
	visible = lit and away < DRAW_DISTANCE
	light.visible = away < LIT_DISTANCE
	if not visible:
		return
	# A wall in front cuts the beam short instead of letting it shine through.
	var ahead := -global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(global_position, global_position + ahead * REACH)
	query.exclude = [guard.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	length = REACH if hit.is_empty() else maxf(0.4, global_position.distance_to(hit["position"]))
	throw = length
	beam.scale = Vector3.ONE * length
	light.spot_range = length + 1.0

# A level with no lamps at all says nothing about where it is dark.
func in_dark(level: Node, at: Vector3) -> bool:
	if not gathered:
		gathered = true
		lamps = level.find_children("*", "OmniLight3D", true, false)
	if lamps.is_empty():
		return false
	for lamp in lamps:
		if is_instance_valid(lamp) and lamp.visible:
			var offset: Vector3 = lamp.global_position - at
			if absf(offset.y) < 7.0 and Vector2(offset.x, offset.z).length() < lamp.omni_range * LAMP_SHARE:
				return false
	return true

# True when a point this far from the guard falls inside the lit beam.
func covers(offset: Vector3, facing: Vector3) -> bool:
	var flat := Vector3(offset.x, 0, offset.z)
	if not lit or flat.length() > SEES or flat.length() < 0.1:
		return false
	return facing.dot(flat.normalized()) >= cos(HALF_ANGLE)
