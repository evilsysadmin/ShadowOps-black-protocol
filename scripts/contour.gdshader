shader_type spatial;
// Additive silhouette edge, so a dark suit stays readable in any room.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec3 edge_color : source_color = vec3(0.50, 0.70, 1.0);
uniform float strength = 0.55;
uniform float falloff = 2.6;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), falloff);
	ALBEDO = edge_color * edge * strength;
}
