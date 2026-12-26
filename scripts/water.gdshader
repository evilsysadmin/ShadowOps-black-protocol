shader_type spatial;
// Night water: moving ripples that break up the moon and the lamps, a paler
// sheen at grazing angles, and for a lit pool a glow with light webbing in it.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.012, 0.045, 0.085);
uniform vec3 sheen : source_color = vec3(0.10, 0.17, 0.30);
uniform float steepness = 0.35;
uniform float waves_per_metre = 0.45;
uniform float speed = 0.5;
uniform float glow = 0.0;
uniform float caustics = 0.0;

varying vec3 world_at;
varying float facing_up;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

// Three sets of ripples drifting across each other, so no pattern repeats.
float height(vec2 p, float t) {
	float h = value_noise(p + vec2(t * 0.9, t * 0.35));
	h += 0.5 * value_noise(p * 2.13 + vec2(-t * 1.1, t * 0.8));
	h += 0.25 * value_noise(p * 4.7 + vec2(t * 0.5, -t * 1.7));
	return h;
}

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing_up = step(0.5, normalize(MODEL_NORMAL_MATRIX * NORMAL).y);
}

void fragment() {
	vec2 p = world_at.xz * waves_per_metre;
	float t = TIME * speed;
	float here = height(p, t);
	const float REACH = 0.12;
	vec3 slope = vec3((here - height(p + vec2(REACH, 0.0), t)) / REACH, 1.0, (here - height(p + vec2(0.0, REACH), t)) / REACH);
	// Far ripples are finer than a pixel and only shimmer: flatten them.
	float calm = 1.0 / (1.0 + length(VERTEX) * 0.025);
	slope.xz *= steepness * calm * facing_up;
	vec3 tilted = normalize(mat3(VIEW_MATRIX) * normalize(slope));
	NORMAL = mix(NORMAL, tilted, facing_up);
	float grazing = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// Crests catch a little more of the sky than troughs do.
	float crest = smoothstep(0.95, 1.45, here) * calm;
	// Bright webbing where two drifting patterns cross their middle.
	float web = 0.0;
	if (caustics > 0.0) {
		float a = value_noise(world_at.xz * 1.7 + vec2(t * 0.7, -t * 0.4));
		float b = value_noise(world_at.xz * 2.1 + vec2(-t * 0.5, t * 0.6));
		web = pow(1.0 - abs(a - b), 9.0) * caustics;
	}
	ALBEDO = deep;
	ROUGHNESS = 0.09;
	METALLIC = 0.1;
	SPECULAR = 0.7;
	EMISSION = sheen * (grazing * 0.55 + crest * 0.12) + deep * glow + sheen * web;
}
