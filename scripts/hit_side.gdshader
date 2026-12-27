shader_type canvas_item;

// The red of a hit, heavier on the side it came from. COLOR.a is the strength
// of the flash; `from` points across the screen toward the shooter.
uniform vec2 from = vec2(0.0);

void fragment() {
	float side = 0.4;
	if (length(from) > 0.0) {
		side = smoothstep(-0.05, 0.5, dot(UV - vec2(0.5), from));
	}
	COLOR.a = min(COLOR.a * mix(0.3, 2.0, side), 1.0);
}
