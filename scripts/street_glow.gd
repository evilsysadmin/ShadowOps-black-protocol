extends RefCounted
# Night air round the outdoor lamps: a halo at the bulb, a cone of lit rain under
# it and its broken reflection on the wet ground. All additive and unshaded, so
# they cost no lights. They hang from the lamp's own light: shoot the lamp out
# and they go with it.

# Height a light has to hang at to count as a street lamp.
const LOWEST := 2.0
const HIGHEST := 9.0
const GROUND := 0.052
# Additive quads are cheap, but light graphics still draws them less far.
const FADE_OUT := 70.0
const FADE_OUT_LIGHT := 40.0

const HALO := """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color;
uniform float strength = 0.55;
void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	centre += normalize(CAMERA_POSITION_WORLD - centre) * 0.45;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(centre, 1.0));
}
void fragment() {
	float away = length(UV - vec2(0.5)) * 2.0;
	float glow = pow(max(1.0 - away, 0.0), 2.6);
	ALBEDO = tint * glow * strength;
	ALPHA = 1.0;
}
"""

const CONE := """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color;
uniform float strength = 0.45;
uniform float drop = 4.0;
uniform float falling = 1.0;
varying float fallen;
varying vec3 local;
varying vec3 to_eye;
float hash(float n) { return fract(sin(n * 91.3458) * 47453.5453); }
void vertex() {
	fallen = clamp(0.5 - VERTEX.y / drop, 0.0, 1.0);
	local = VERTEX;
	to_eye = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	// Thickest down the middle, nothing at the silhouette. Worked out from the
	// shape itself: an unshaded material cannot count on NORMAL here.
	float facing = pow(abs(dot(normalize(local.xz), normalize(to_eye.xz))), 3.0);
	float shaft = facing * pow(1.0 - fallen, 1.2) * smoothstep(0.0, 0.08, fallen);
	float column = floor(atan(local.x, local.z) * 22.0);
	float fall = fract(local.y * 0.55 + TIME * (1.7 + hash(column + 3.0)) + hash(column) * 9.0);
	float streak = step(0.72, hash(column + 11.0)) * smoothstep(0.86, 1.0, fall);
	ALBEDO = tint * shaft * (strength * mix(0.7, 1.0, falling) + streak * 0.35 * falling);
	ALPHA = 1.0;
}
"""

const REFLECTION := """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords, fog_disabled;
uniform vec3 tint : source_color;
uniform float strength = 0.55;
uniform float ground = 0.05;
uniform float width = 1.1;
varying vec2 spot;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	vec2 toward = CAMERA_POSITION_WORLD.xz - base.xz;
	float away = length(toward);
	toward /= max(away, 0.001);
	vec2 across = vec2(-toward.y, toward.x);
	// A mirror image stretches from under the lamp toward whoever is looking.
	float reach = min(away * 0.85, 11.0);
	vec2 at = base.xz + toward * (UV.y * reach - 0.4) + across * (UV.x - 0.5) * width;
	VERTEX = vec3(at.x, ground, at.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
	spot = at;
}
void fragment() {
	float side = pow(max(1.0 - abs(UV.x - 0.5) * 2.0, 0.0), 2.0);
	float length_fade = smoothstep(0.0, 0.12, UV.y) * pow(1.0 - UV.y, 1.3);
	float ripple = noise(spot * vec2(3.1, 3.1) + vec2(TIME * 0.15, 0.0));
	float broken = smoothstep(0.30, 0.75, ripple) * 0.85 + 0.15;
	ALBEDO = tint * side * length_fade * broken * strength;
	ALPHA = 1.0;
}
"""

const WASH := """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color;
uniform float strength = 0.5;
void fragment() {
	vec2 away = (UV - vec2(0.5, 0.42)) * vec2(2.0, 1.75);
	float soft = pow(max(1.0 - length(away), 0.0), 2.0);
	ALBEDO = tint * soft * strength;
	ALPHA = 1.0;
}
"""

static var shaders := {}

static func material(source: String, tint: Color) -> ShaderMaterial:
	if not shaders.has(source):
		var shader := Shader.new()
		shader.code = source
		shaders[source] = shader
	var made := ShaderMaterial.new()
	made.shader = shaders[source]
	made.set_shader_parameter("tint", tint)
	return made

static func covered(at: Vector3, interiors: Array) -> bool:
	for box in interiors:
		if Rect2(Vector2(box[0], box[1]), Vector2(box[2] - box[0], box[3] - box[1])).abs().has_point(Vector2(at.x, at.z)):
			return true
	return false

# Dresses the level's shootable lamps that stand in the open.
static func dress(level: Node3D, interiors: Array) -> void:
	for entry in level.get_meta("lamps", []):
		var light := entry["light"] as Node3D
		var at := light.position
		if entry.get("dressed", false) or covered(at, interiors) or at.y < LOWEST or at.y > HIGHEST:
			continue
		entry["dressed"] = true
		var box: AABB = entry["boxes"][0]
		var bulb := box.get_center() - at
		var tint: Color = (light as OmniLight3D).light_color if light is OmniLight3D else light.get_meta("tint")
		var halo := QuadMesh.new()
		halo.size = Vector2(2.2, 2.2)
		hang(light, "Halo", halo, material(HALO, tint), bulb, 4.0)
		# A cone against a wall would cut through it; the wash does that job there.
		if not light.has_meta("wall_face"):
			var cone := CylinderMesh.new()
			cone.top_radius = 0.14
			cone.bottom_radius = clampf(at.y * 0.55, 1.0, 2.8)
			cone.height = maxf(at.y - GROUND, 1.0)
			cone.radial_segments = 24
			cone.rings = 1
			cone.cap_top = false
			cone.cap_bottom = false
			var shaft := material(CONE, tint)
			shaft.set_shader_parameter("drop", cone.height)
			shaft.set_shader_parameter("falling", preload("res://scripts/weather.gd").falling())
			hang(light, "Shaft", cone, shaft, Vector3(bulb.x, -cone.height * 0.5, bulb.z), 4.0)
		var sheet := PlaneMesh.new()
		sheet.size = Vector2.ONE
		sheet.subdivide_depth = 1
		var mirror := material(REFLECTION, tint)
		mirror.set_shader_parameter("ground", GROUND)
		hang(light, "Reflection", sheet, mirror, Vector3(bulb.x, -at.y + GROUND, bulb.z), 14.0)
		if light.has_meta("wall_face"):
			var face: Vector3 = light.get_meta("wall_face")
			var patch := QuadMesh.new()
			patch.size = Vector2(2.6, 3.4)
			var wash := material(WASH, tint)
			# No real light behind it, so the painted pool carries the wall.
			wash.set_shader_parameter("strength", 0.72)
			hang(light, "Wash", patch, wash, -face * 0.185 + Vector3(0.0, -0.45, 0.0), 1.0)
			(light.get_node("Wash") as Node3D).rotation.y = atan2(face.x, face.z)

static func hang(light: Node3D, title: String, mesh: Mesh, finish: Material, at: Vector3, spread: float) -> void:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = mesh
	part.material_override = finish
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shaders move vertices; keep them from being culled with the flat mesh.
	part.extra_cull_margin = spread
	part.visibility_range_end = FADE_OUT_LIGHT if GameSettings.light_graphics else FADE_OUT
	light.add_child(part)

# The glow a tube sign throws back on its wall, and its reflection below.
static func light_sign(sign: Node3D, tint: Color, width: float) -> void:
	var patch := QuadMesh.new()
	patch.size = Vector2(width + 2.2, 2.6)
	var wash := material(WASH, tint)
	wash.set_shader_parameter("strength", 0.62)
	hang(sign, "Wash", patch, wash, Vector3(0.0, -0.1, -0.02), 1.0)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE
	sheet.subdivide_depth = 1
	var mirror := material(REFLECTION, tint)
	mirror.set_shader_parameter("ground", GROUND)
	mirror.set_shader_parameter("strength", 0.45)
	mirror.set_shader_parameter("width", clampf(width, 1.0, 4.0))
	# The sheet is placed in world space from its node, so it can ride the sign.
	hang(sign, "Reflection", sheet, mirror, Vector3(0.0, 0.0, 0.5), 14.0)
