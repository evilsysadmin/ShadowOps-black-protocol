// Overcast city night: gradient, a moon behind cloud and two rows of rooftops.
shader_type sky;

uniform vec3 zenith : source_color = vec3(0.020, 0.032, 0.070);
uniform vec3 horizon : source_color = vec3(0.155, 0.125, 0.170);
uniform vec3 moon_direction = vec3(-0.42, 0.52, -0.74);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float soft_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

// Blocks of random height around the horizon; some windows are still lit.
vec3 skyline(vec3 colour, vec2 at, float columns, float base, float spread, vec3 wall, float lit) {
	float x = at.x * columns;
	float id = floor(x);
	float height = base + spread * hash(vec2(id, columns));
	if (at.y > height) {
		return colour;
	}
	vec2 pane = vec2(fract(x) * 5.0, at.y * 130.0);
	vec2 cell = floor(pane);
	vec2 inside = fract(pane);
	float on = step(1.0 - lit, hash(cell + vec2(id * 7.0, columns)))
		* step(0.3, inside.x) * step(inside.x, 0.7) * step(0.35, inside.y) * step(inside.y, 0.75)
		* step(at.y, height - 0.012);
	return mix(wall, vec3(0.62, 0.46, 0.22), on * 0.8);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = max(dir.y, 0.0);
	vec3 colour = mix(horizon, zenith, pow(up, 0.45));
	vec3 moon = normalize(moon_direction);
	float near_moon = max(dot(dir, moon), 0.0);
	colour += vec3(0.11, 0.13, 0.19) * pow(near_moon, 24.0);
	colour = mix(colour, vec3(0.72, 0.76, 0.84), smoothstep(0.99935, 0.99950, near_moon));
	vec2 plane = dir.xz / (up + 0.18);
	float cloud = soft_noise(plane * 1.7) * 0.6 + soft_noise(plane * 4.3) * 0.3 + soft_noise(plane * 9.0) * 0.1;
	float cover = smoothstep(0.42, 0.78, cloud);
	colour = mix(colour, horizon * 0.8 + vec3(0.05, 0.06, 0.09) * pow(near_moon, 6.0), cover * 0.75);
	vec2 stars = floor(vec2(atan(dir.x, dir.z) * 160.0, dir.y * 160.0));
	colour += vec3(0.55) * step(0.9965, hash(stars)) * (1.0 - cover) * smoothstep(0.12, 0.35, up);
	// One turn around the horizon is one unit, so the columns meet at the seam.
	vec2 around = vec2(atan(dir.x, dir.z) / TAU + 0.5, dir.y);
	colour = skyline(colour, around, 90.0, 0.07, 0.11, vec3(0.055, 0.062, 0.100), 0.10);
	colour = skyline(colour, around, 57.0, 0.035, 0.075, vec3(0.030, 0.036, 0.060), 0.14);
	COLOR = colour;
}
