shader_type canvas_item;

// Turned down on screens full of small print.
uniform float strength = 1.0;

// Thin slanted rain over the menu picture: two layers of streaks, one nearer and
// faster than the other. Cheap enough for an integrated GPU.

float chance(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

float layer(vec2 uv, float columns, float speed, float length_of, float share) {
	float x = (uv.x + uv.y * 0.12) * columns;
	float column = floor(x);
	float y = uv.y * (1.0 / length_of) - TIME * speed * (0.85 + 0.3 * chance(vec2(column, 3.0))) + chance(vec2(column, 7.0));
	vec2 cell = vec2(column, floor(y));
	if (chance(cell) > share) {
		return 0.0;
	}
	float thin = 1.0 - smoothstep(0.02, 0.10, abs(fract(x) - 0.5));
	float along = fract(y);
	return thin * smoothstep(0.0, 0.7, along) * (1.0 - smoothstep(0.9, 1.0, along));
}

void fragment() {
	float near = layer(UV, 90.0, 3.6, 0.16, 0.22);
	float far = layer(UV + vec2(0.37, 0.0), 190.0, 4.2, 0.07, 0.30);
	COLOR = vec4(0.70, 0.80, 0.92, (near * 0.20 + far * 0.11) * strength);
}
