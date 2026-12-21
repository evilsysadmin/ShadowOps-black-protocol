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

# Hand-authored surfaces (assets/textures, built by tools/build_surface_textures.py):
# name -> [metres per texture repeat, normal strength]. RGB is a neutral albedo that
# the palette colour tints; A is a height map the normal map is derived from.
const SURFACES := {
	"wood_planks": [1.2, 0.9], "brick": [1.0, 1.6], "concrete": [2.0, 0.8], "paving": [1.5, 1.2],
	"asphalt": [1.5, 0.7], "marble": [1.5, 0.5], "carpet": [1.0, 0.7], "felt": [0.5, 0.5],
	"metal": [1.0, 0.4], "corrugated": [1.0, 1.5], "plaster": [2.0, 0.25], "tile": [1.0, 0.6],
	"wallpaper": [1.0, 0.7], "cardboard": [0.6, 0.6], "linen": [0.4, 0.5],
}
# Palette key -> surface. Anything not listed keeps the generic grain below.
const SURFACE_OF := {
	"wood": "wood_planks", "walnut": "wood_planks", "mahogany": "wood_planks", "desk": "wood_planks",
	"brick": "brick", "facade": "brick",
	"stone": "paving", "paving": "paving", "quay": "paving", "quay_edge": "paving", "vault_stone": "paving",
	"asphalt": "asphalt",
	"concrete": "concrete", "relay_floor": "concrete", "relay_wall": "concrete",
	"plaster": "plaster",
	"marble": "marble", "marble_dark": "marble",
	"carpet": "carpet", "velvet": "felt", "cushion": "felt", "felt": "felt", "felt_blue": "felt",
	"steel": "metal", "pipe": "metal", "gunmetal": "metal", "safe_steel": "metal", "cabinet": "metal", "crane": "metal",
	"corrugated": "corrugated", "corrugated_blue": "corrugated",
	"container_red": "corrugated", "container_blue": "corrugated", "container_green": "corrugated",
	"container_yellow": "corrugated", "container_grey": "corrugated", "container_dark": "corrugated",
	"tile": "tile", "paper_wall": "wallpaper", "vip_wall": "wallpaper", "cardboard": "cardboard", "linen": "linen",
}

static func surface_images(name: String) -> Image:
	var path := "res://assets/textures/%s.png" % name
	var found: Image = null
	if ResourceLoader.exists(path):
		var texture := load(path) as Texture2D
		if texture != null:
			found = texture.get_image()
			if found != null and found.is_compressed():
				found.decompress()
	if found == null:
		var disk := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(disk):
			found = Image.load_from_file(disk)
	return found

# [albedo, normal] for a hand-authored surface, built once.
static func surface_maps(name: String) -> Array:
	var key := "surface:" + name
	if cache.has(key):
		return cache[key]
	var source := surface_images(name)
	if source == null or source.is_empty():
		cache[key] = []
		return cache[key]
	source.convert(Image.FORMAT_RGBA8)
	var bytes := source.get_data()
	var count := bytes.size() / 4
	var albedo_bytes := PackedByteArray()
	albedo_bytes.resize(count * 3)
	var height_bytes := PackedByteArray()
	height_bytes.resize(count * 4)
	for i in range(count):
		albedo_bytes[i * 3] = bytes[i * 4]
		albedo_bytes[i * 3 + 1] = bytes[i * 4 + 1]
		albedo_bytes[i * 3 + 2] = bytes[i * 4 + 2]
		var height := bytes[i * 4 + 3]
		height_bytes[i * 4] = height
		height_bytes[i * 4 + 1] = height
		height_bytes[i * 4 + 2] = height
		height_bytes[i * 4 + 3] = 255
	var albedo := Image.create_from_data(source.get_width(), source.get_height(), false, Image.FORMAT_RGB8, albedo_bytes)
	albedo.generate_mipmaps()
	var normal := Image.create_from_data(source.get_width(), source.get_height(), false, Image.FORMAT_RGBA8, height_bytes)
	normal.bump_map_to_normal_map(float(SURFACES[name][1]) * 3.0)
	normal.generate_mipmaps(true)
	cache[key] = [ImageTexture.create_from_image(albedo), ImageTexture.create_from_image(normal)]
	return cache[key]

static func surface_for(key: String, entry: Variant = null) -> String:
	if entry is Dictionary and (entry as Dictionary).has("surface"):
		return str((entry as Dictionary)["surface"])
	return SURFACE_OF.get(key, "")

# World-space triplanar mapping: only for static scenery, it would swim on actors.
static func finish(material: StandardMaterial3D, surface := "") -> void:
	var tint := material.albedo_color
	if surface != "" and SURFACES.has(surface):
		var authored := surface_maps(surface)
		if not authored.is_empty():
			material.albedo_texture = authored[0]
			material.normal_enabled = true
			material.normal_texture = authored[1]
			material.normal_scale = 1.0
			material.uv1_triplanar = true
			material.uv1_world_triplanar = true
			material.uv1_scale = Vector3.ONE / float(SURFACES[surface][0])
			material.albedo_color = Color(minf(tint.r * 1.14, 1.0), minf(tint.g * 1.14, 1.0), minf(tint.b * 1.14, 1.0), tint.a)
			return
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
