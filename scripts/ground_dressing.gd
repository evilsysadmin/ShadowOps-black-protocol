extends RefCounted
# Life on the paved ground in the open: puddles that catch the lamps, manholes,
# drain grates, stains, cracks and litter. All render-only and flat, placed from
# a hash of the spot so a level looks the same every visit.

const PAVED := ["asphalt", "paving", "quay", "relay_floor", "concrete", "marble"]
const STEP := 4.0
# A floor is a slab no thicker than this with its top no higher than that.
const SLAB := 0.35
const HIGHEST_TOP := 0.15
const PUDDLE_FADE := 45.0
const PUDDLE_FADE_LIGHT := 28.0

const PUDDLE := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform float ripples = 0.0;
uniform float wet = 1.0;
varying vec3 world;
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float ragged = noise(world.xz * 1.3) * 0.7 + noise(world.xz * 3.7) * 0.3;
	// Stretched so the ragged edge always closes inside the quad.
	float out_from_middle = length(UV * 2.0 - 1.0) * 1.3 + (ragged - 0.5) * 1.0;
	// A stain fades out; water stops at an edge.
	float body = 1.0 - smoothstep(mix(0.25, 0.70, wet), mix(0.90, 0.80, wet), out_from_middle);
	ALBEDO = vec3(0.012, 0.014, 0.018);
	ROUGHNESS = mix(0.95, 0.07, wet);
	SPECULAR = mix(0.1, 0.7, wet);
	// No screen reflections here, so the water mirrors a painted night: sky
	// darkening upwards and the lit windows of a skyline low down.
	vec2 drop = world.xz * 2.4;
	vec2 cell = floor(drop);
	float age = fract(TIME * 0.9 + hash(cell));
	vec2 from_drop = fract(drop) - 0.5;
	float spread = length(from_drop);
	float ring = smoothstep(0.05, 0.0, abs(spread - age * 0.45)) * (1.0 - age) * ripples;
	vec3 mirrored = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	mirrored.xz += from_drop * ring * 0.35;
	mirrored = normalize(mirrored);
	float up = clamp(mirrored.y, 0.0, 1.0);
	vec3 night = mix(vec3(0.15, 0.16, 0.22), vec3(0.030, 0.036, 0.070), smoothstep(0.05, 0.75, up));
	night += vec3(0.06, 0.07, 0.11) * noise(mirrored.xz * 5.0 / (up + 0.3));
	vec2 window = vec2(atan(mirrored.x, mirrored.z) * 38.0, up * 55.0);
	float lit = step(0.93, hash(floor(window))) * (1.0 - smoothstep(0.30, 0.45, up)) * smoothstep(0.06, 0.12, up);
	night += vec3(0.9, 0.6, 0.25) * lit;
	float glance = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float shore = smoothstep(0.55, 0.72, out_from_middle) * body;
	EMISSION = (night * (0.30 + 0.70 * glance) + vec3(0.10, 0.13, 0.20) * (ring * 0.6 + shore * 0.35)) * wet;
	ALPHA = body * mix(0.26, 0.78, wet);
}
"""

static var shader: Shader

static func finish(wet: float, ripples: float) -> ShaderMaterial:
	if shader == null:
		shader = Shader.new()
		shader.code = PUDDLE
	var made := ShaderMaterial.new()
	made.shader = shader
	made.set_shader_parameter("wet", wet)
	made.set_shader_parameter("ripples", ripples)
	return made

# floors: [Rect2, top, color]; interiors: [x0, z0, x1, z1] roofed areas.
static func apply(map, floors: Array, interiors: Array, raining: bool) -> void:
	var water := finish(1.0, 1.0 if raining else 0.0)
	var stain := finish(0.0, 0.0)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE
	var done := {}
	for slab in floors:
		if not slab[2] in PAVED:
			continue
		var area: Rect2 = slab[0]
		for x in range(int(ceil(area.position.x / STEP)), int(floor(area.end.x / STEP)) + 1):
			for z in range(int(ceil(area.position.y / STEP)), int(floor(area.end.y / STEP)) + 1):
				var cell := Vector2i(x, z)
				if done.has(cell):
					continue
				done[cell] = true
				var roll := posmod(hash(cell), 100)
				if roll >= 50:
					continue
				var nudge := Vector2(posmod(hash(cell + Vector2i(91, 7)), 100), posmod(hash(cell + Vector2i(13, 57)), 100)) / 100.0 - Vector2(0.5, 0.5)
				var spot := Vector2(cell) * STEP + nudge * STEP * 0.6
				var turn := float(posmod(hash(cell + Vector2i(5, 3)), 628)) / 100.0
				if roll < 15:
					var size := 2.8 + float(roll % 5) * 0.55
					pool(map, floors, interiors, sheet, water, spot, Vector2(size, size * 0.6), turn)
				elif roll < 23:
					var size := 1.0 + float(roll % 4) * 0.4
					pool(map, floors, interiors, sheet, stain, spot, Vector2(size, size * 0.8), turn)
				else:
					var top := ground(floors, interiors, spot, 0.6)
					if is_nan(top):
						continue
					if roll < 28:
						manhole(map, spot, top)
					elif roll < 32:
						grate(map, spot, top, roll % 2 == 0)
					elif roll < 42:
						litter(map, spot, top, roll, turn)
					else:
						crack(map, spot, top, roll, turn)

# Height of the paved ground under a square of this reach, or NAN if any corner
# is roofed, unpaved or on another level.
static func ground(floors: Array, interiors: Array, spot: Vector2, reach: float) -> float:
	var found := NAN
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var at: Vector2 = spot + corner * reach
		for box in interiors:
			if Rect2(Vector2(box[0], box[1]), Vector2(box[2] - box[0], box[3] - box[1])).abs().has_point(at):
				return NAN
		var top := -INF
		var paved := false
		for slab in floors:
			if (slab[0] as Rect2).has_point(at) and float(slab[1]) > top:
				top = slab[1]
				paved = slab[2] in PAVED
		if not paved or (not is_nan(found) and absf(top - found) > 0.015):
			return NAN
		found = top if is_nan(found) else maxf(found, top)
	return found

static func pool(map, floors: Array, interiors: Array, sheet: PlaneMesh, material: Material, spot: Vector2, size: Vector2, turn: float) -> void:
	var top := ground(floors, interiors, spot, size.x * 0.5)
	if is_nan(top):
		return
	var part := MeshInstance3D.new()
	part.mesh = sheet
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visibility_range_end = PUDDLE_FADE_LIGHT if GameSettings.light_graphics else PUDDLE_FADE
	part.position = Vector3(spot.x, top + 0.006, spot.y)
	part.rotation.y = turn
	part.scale = Vector3(size.x, 1.0, size.y)
	part.add_to_group("ground_pools")
	map.art.add_child(part)

# A flat box lying on the ground, turned by "turn".
static func flat(map, spot: Vector2, height: float, size: Vector3, color: String, turn := 0.0) -> void:
	map.spawn({"box": [size.x, size.y, size.z], "color": color, "art": true}, Vector3(spot.x, height, spot.y), 1.0, false)
	(map.art.get_child(map.art.get_child_count() - 1) as Node3D).rotation.y = turn

static func disc(map, spot: Vector2, height: float, radius: float, color: String) -> void:
	map.spawn({"cylinder": {"top": radius, "bottom": radius, "height": 0.006}, "color": color, "art": true}, Vector3(spot.x, height, spot.y), 1.0, false)

static func manhole(map, spot: Vector2, top: float) -> void:
	disc(map, spot, top + 0.004, 0.44, "gunmetal")
	disc(map, spot, top + 0.008, 0.36, "steel")
	disc(map, spot, top + 0.012, 0.30, "gunmetal")
	for i in 3:
		flat(map, spot + Vector2(0.0, (float(i) - 1.0) * 0.14), top + 0.017, Vector3(0.36, 0.004, 0.04), "steel")

static func grate(map, spot: Vector2, top: float, across: bool) -> void:
	var turn := PI * 0.5 if across else 0.0
	flat(map, spot, top + 0.004, Vector3(0.9, 0.006, 0.42), "dark", turn)
	var along := Vector2(cos(turn), -sin(turn))
	for i in 6:
		flat(map, spot + along * ((float(i) - 2.5) * 0.14), top + 0.01, Vector3(0.045, 0.006, 0.36), "steel", turn)

static func litter(map, spot: Vector2, top: float, roll: int, turn: float) -> void:
	var tones := ["paper", "ivory", "cardboard", "paper"]
	for i in 3 + roll % 3:
		var away := Vector2.from_angle(turn + float(i) * 2.4) * (0.12 + float(i) * 0.13)
		flat(map, spot + away, top + 0.004 + float(i) * 0.001, Vector3(0.17 - float(i % 3) * 0.035, 0.004, 0.11), tones[(roll + i) % tones.size()], turn + float(i) * 1.3)

static func crack(map, spot: Vector2, top: float, roll: int, turn: float) -> void:
	var at := spot - Vector2.from_angle(turn) * 0.45
	var heading := turn
	for i in 4:
		heading += float((roll * (i + 3)) % 9 - 4) * 0.16
		var next := at + Vector2.from_angle(heading) * 0.3
		flat(map, (at + next) * 0.5, top + 0.003, Vector3(0.32, 0.003, 0.022 - float(i) * 0.003), "dark", -heading)
		at = next
