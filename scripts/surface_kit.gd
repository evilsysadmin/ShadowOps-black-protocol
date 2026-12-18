extends RefCounted
# Shared surface grain and colour grading. Textures are generated once from
# noise, so there are no binary assets.

const TEXTURE_SIZE := 256

static var cache := {}

static func noise_image(key: String, frequency: float, stretch := 1) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = key.hash()
	noise.frequency = frequency
	noise.fractal_octaves = 4
	var image := noise.get_seamless_image(TEXTURE_SIZE, maxi(1, TEXTURE_SIZE / stretch))
	image.resize(TEXTURE_SIZE, TEXTURE_SIZE, Image.INTERPOLATE_BILINEAR)
	return image

static func textures(kind: String) -> Array:
	if cache.has(kind):
		return cache[kind]
	var wood := kind == "wood"
	var source := noise_image(kind, 0.02 if wood else 0.035, 8 if wood else 1)
	var albedo := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGB8)
	var floor_tone := 0.68 if wood else 0.90
	for y in range(TEXTURE_SIZE):
		for x in range(TEXTURE_SIZE):
			var tone := lerpf(floor_tone, 1.0, source.get_pixel(x, y).r)
			albedo.set_pixel(x, y, Color(tone, tone, tone))
	albedo.generate_mipmaps()
	var normal := noise_image(kind + "-bump", 0.09 if not wood else 0.03, 6 if wood else 1)
	normal.convert(Image.FORMAT_RGBA8)
	normal.bump_map_to_normal_map(2.2)
	normal.generate_mipmaps(true)
	cache[kind] = [ImageTexture.create_from_image(albedo), ImageTexture.create_from_image(normal)]
	return cache[kind]

# Fine woven grain for worn cloth. Mapped in the object's own space, so it
# travels with the sleeve or trouser leg instead of swimming past it.
static func cloth(material: StandardMaterial3D) -> void:
	if not cache.has("weave"):
		var source := noise_image("weave", 0.16)
		var albedo := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGB8)
		for y in range(TEXTURE_SIZE):
			for x in range(TEXTURE_SIZE):
				var tone := lerpf(0.84, 1.0, source.get_pixel(x, y).r)
				albedo.set_pixel(x, y, Color(tone, tone, tone))
		albedo.generate_mipmaps()
		var normal := noise_image("weave-bump", 0.30)
		normal.convert(Image.FORMAT_RGBA8)
		normal.bump_map_to_normal_map(2.4)
		normal.generate_mipmaps(true)
		cache["weave"] = [ImageTexture.create_from_image(albedo), ImageTexture.create_from_image(normal)]
	var maps: Array = cache["weave"]
	material.albedo_texture = maps[0]
	material.normal_enabled = true
	material.normal_texture = maps[1]
	material.normal_scale = 0.4
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 3.2
	material.albedo_color = material.albedo_color.lightened(0.05)

# World-space triplanar mapping: only for static scenery, it would swim on actors.
static func finish(material: StandardMaterial3D) -> void:
	var tint := material.albedo_color
	var wood := tint.r > tint.b * 1.5 and tint.r < 0.4
	var maps := textures("wood" if wood else "grain")
	material.albedo_texture = maps[0]
	material.normal_enabled = true
	material.normal_texture = maps[1]
	material.normal_scale = 0.18 if wood else 0.14
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * (0.9 if wood else 0.55)
	# Grain darkens on average; compensate so scenes keep their exposure.
	material.albedo_color = tint.lightened(0.08 if wood else 0.02)

static func grade(environment: Environment) -> void:
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.18
	environment.tonemap_white = 2.5
	environment.glow_enabled = not GameSettings.light_graphics
	environment.glow_intensity = 0.7
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 0.9
	environment.fog_enabled = true
	environment.fog_light_color = environment.background_color.lightened(0.12)
	environment.fog_density = 0.012
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = 1.05
