extends MeshInstance3D
# What the dark keeps from the agent: away from the lamps, the further off a
# thing is the less of it can be made out, down to a shape against a shadow.
# It follows the same lamps the guards go by, and a torch lifts it where its
# beam falls. Drawn before the glows and labels, which stay bright.

const Darkness = preload("res://scripts/darkness.gd")
# Distances from the agent over which the dark closes in, and how much it takes.
const CLEAR := 6.0
const LOST := 18.0
const DEPTH := 0.86
# Metres of floor per texel of the map of what is lit.
const TEXEL := 0.5
const TORCHES := 8
const CHECK_EVERY := 0.4

const SHADE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest;
uniform sampler2D lit_map : filter_linear, repeat_disable;
uniform vec2 map_origin;
uniform vec2 map_size;
uniform vec3 eye;
uniform float clear_to;
uniform float lost_at;
uniform float depth_of_dark;
uniform int torch_count;
uniform vec4 torch_at[8];
uniform vec4 torch_to[8];
void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}
void fragment() {
	float depth = texture(depth_map, SCREEN_UV).x;
	vec4 view = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	float away = length(world.xz - eye.xz);
	float shade = smoothstep(clear_to, lost_at, away) * depth_of_dark;
	// The sky is its own light.
	if (away > 140.0) {
		shade = 0.0;
	}
	vec2 spot = (world.xz - map_origin) / map_size;
	float lit = 0.0;
	if (spot.x > 0.0 && spot.x < 1.0 && spot.y > 0.0 && spot.y < 1.0) {
		lit = texture(lit_map, spot).r;
	}
	for (int i = 0; i < torch_count; i++) {
		vec3 to = world - torch_at[i].xyz;
		float far = length(to);
		float inside = smoothstep(torch_to[i].w, torch_to[i].w + 0.05, dot(to / max(far, 0.001), torch_to[i].xyz));
		lit = max(lit, inside * (1.0 - smoothstep(torch_at[i].w * 0.8, torch_at[i].w, far)));
	}
	ALBEDO = vec3(0.004, 0.006, 0.012);
	ALPHA = shade * (1.0 - lit);
}
"""

var agent: Node3D
var material: ShaderMaterial
var check_clock := 0.0
var signature := ""

func _init(watcher: Node3D = null) -> void:
	name = "NightSight"
	agent = watcher
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	var shader := Shader.new()
	shader.code = SHADE
	material = ShaderMaterial.new()
	material.shader = shader
	material.render_priority = -100
	material.set_shader_parameter("clear_to", CLEAR)
	material.set_shader_parameter("lost_at", LOST)
	material.set_shader_parameter("depth_of_dark", DEPTH)
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# It covers the screen wherever it stands.
	custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	top_level = true
	visible = false

func _process(delta: float) -> void:
	if agent == null or not agent.is_inside_tree():
		return
	var level := agent.get_parent()
	check_clock -= delta
	if check_clock <= 0.0:
		check_clock = CHECK_EVERY
		survey(level)
	if not visible:
		return
	material.set_shader_parameter("eye", agent.global_position)
	var at := PackedVector4Array()
	var to := PackedVector4Array()
	var carriers: Array = [agent]
	carriers.append_array(get_tree().get_nodes_in_group("field_security"))
	for carrier in carriers:
		var torch: Variant = carrier.get("torch")
		if at.size() >= TORCHES or torch == null or not torch.lit or not torch.visible:
			continue
		var from: Vector3 = torch.global_position
		var ahead: Vector3 = -torch.global_transform.basis.z
		at.append(Vector4(from.x, from.y, from.z, float(torch.throw) + 1.5))
		to.append(Vector4(ahead.x, ahead.y, ahead.z, cos(torch.HALF_ANGLE * 1.1)))
	material.set_shader_parameter("torch_count", at.size())
	at.resize(TORCHES)
	to.resize(TORCHES)
	material.set_shader_parameter("torch_at", at)
	material.set_shader_parameter("torch_to", to)

# The lamps burning now, as discs on a floor map. Redrawn only when one changes.
func survey(level: Node) -> void:
	Darkness.covers(level, Vector3.ZERO)
	var burning: Array = []
	var mark := ""
	for lamp in level.get_meta("light_sources", []):
		if is_instance_valid(lamp) and lamp.visible and lamp.light_energy >= Darkness.MIN_ENERGY and lamp.is_inside_tree():
			var reach: float = lamp.omni_range * Darkness.SHARE
			burning.append(Vector3(lamp.global_position.x, lamp.global_position.z, reach))
			mark += "%d," % lamp.get_instance_id()
	# A level with no lamps at all says nothing about where it is dark.
	visible = not (level.get_meta("light_sources", []) as Array).is_empty()
	if not visible or mark == signature:
		return
	signature = mark
	var area := lit_area(burning)
	var image := lit_map(burning, area)
	material.set_shader_parameter("lit_map", ImageTexture.create_from_image(image))
	material.set_shader_parameter("map_origin", area.position)
	material.set_shader_parameter("map_size", area.size)

static func lit_area(burning: Array) -> Rect2:
	if burning.is_empty():
		return Rect2(0, 0, TEXEL, TEXEL)
	var area := Rect2(burning[0].x, burning[0].y, 0, 0)
	for disc: Vector3 in burning:
		area = area.merge(Rect2(disc.x - disc.z, disc.y - disc.z, disc.z * 2.0, disc.z * 2.0))
	return area.grow(TEXEL)

static func lit_map(burning: Array, area: Rect2) -> Image:
	var size := Vector2i((area.size / TEXEL).ceil()).max(Vector2i.ONE)
	var image := Image.create(size.x, size.y, false, Image.FORMAT_L8)
	for disc: Vector3 in burning:
		var centre: Vector2 = (Vector2(disc.x, disc.y) - area.position) / area.size * Vector2(size)
		var radius: Vector2 = Vector2(size) * disc.z / area.size
		for row in range(maxi(0, int(centre.y - radius.y)), mini(size.y, int(centre.y + radius.y) + 1)):
			var off := (row + 0.5 - centre.y) / maxf(radius.y, 0.001)
			if absf(off) >= 1.0:
				continue
			var half := radius.x * sqrt(1.0 - off * off)
			var from := maxi(0, int(centre.x - half))
			var span := mini(size.x, int(centre.x + half) + 1) - from
			if span > 0:
				image.fill_rect(Rect2i(from, row, span, 1), Color.WHITE)
	return image
