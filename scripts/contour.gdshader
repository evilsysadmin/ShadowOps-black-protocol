shader_type spatial;
// Additive silhouette edge, so a dark suit stays readable in any room.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec3 edge_color : source_color = vec3(0.50, 0.70, 1.0);
uniform float strength = 0.55;
uniform float falloff = 2.6;
// A faint lift on the whole body and a little more where it faces up, as if
// the room's glow caught shoulders and head: a dark suit keeps its volume.
uniform vec3 fill_color : source_color = vec3(0.10, 0.14, 0.22);
uniform float fill = 0.10;
uniform float top_light = 0.16;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), falloff);
	float facing_up = clamp(dot(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), 0.0, 1.0);
	ALBEDO = edge_color * edge * strength + fill_color * (fill + top_light * facing_up);
}
