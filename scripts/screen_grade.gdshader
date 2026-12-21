shader_type canvas_item;
// A light finishing pass over the whole picture: darker corners to hold the eye
// on the agent, and a little grain so flat shading and gradients do not band.

uniform float vignette = 0.32;
uniform float grain = 0.020;
// 0..1: edges close in red and pulse when the agent is badly hurt.
uniform float distress = 0.0;

// A hash without sin(): the classic sin(dot()) * 43758 form loses precision on
// integrated GPUs and draws flickering horizontal stripes over the whole picture.
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 centred = UV - vec2(0.5);
	// Corners fall off, the centre stays untouched.
	float dark = smoothstep(0.30, 0.78, length(centred * vec2(1.0, 0.85))) * vignette;
	float speckle = (hash(floor(FRAGCOORD.xy) + vec2(fract(TIME * 7.0) * 100.0)) - 0.5) * grain;
	float alpha = clamp(dark + abs(speckle), 0.0, 1.0);
	vec3 tone = vec3(speckle > 0.0 ? speckle / max(alpha, 0.0001) : 0.0);
	float pulse = 0.5 + 0.5 * sin(TIME * 3.2);
	float blood = smoothstep(0.26, 0.74, length(centred * vec2(1.0, 0.85))) * distress * (0.50 + 0.22 * pulse);
	float shown = clamp(alpha + blood, 0.0, 1.0);
	vec3 colour = (tone * alpha + vec3(0.55, 0.02, 0.02) * blood) / max(shown, 0.0001);
	COLOR = vec4(colour, shown);
}
