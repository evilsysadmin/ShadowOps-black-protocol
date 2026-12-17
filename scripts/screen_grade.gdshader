shader_type canvas_item;
// A light finishing pass over the whole picture: darker corners to hold the eye
// on the agent, and a little grain so flat shading and gradients do not band.

uniform float vignette = 0.32;
uniform float grain = 0.020;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 centred = UV - vec2(0.5);
	// Corners fall off, the centre stays untouched.
	float dark = smoothstep(0.30, 0.78, length(centred * vec2(1.0, 0.85))) * vignette;
	float speckle = (hash(floor(FRAGCOORD.xy) + vec2(fract(TIME * 7.0) * 100.0)) - 0.5) * grain;
	float alpha = clamp(dark + abs(speckle), 0.0, 1.0);
	vec3 tone = vec3(speckle > 0.0 ? speckle / max(alpha, 0.0001) : 0.0);
	COLOR = vec4(tone, alpha);
}
