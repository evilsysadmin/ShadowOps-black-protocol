extends RefCounted
# Work done once when the game is exported (tools/bake.gd) instead of on every
# player's machine at load time: the drawn textures, the synthesized cues and the
# far-away versions of the authored meshes. In the browser they were most of the
# freeze.
# Nothing baked is committed. Running from source ignores it and does the work
# on the spot, so an edited sound is never hidden by a stale file.

const SOUNDS := "sounds/"
const IMAGES := "images/"
const DETAIL := "detail.res"

static var folder := "res://baked/"
static var active := OS.has_feature("template")
# While baking, every mesh put through with_lods leaves its levels here.
static var recording := false
static var table: Dictionary = {}
static var table_read := false

static func sound(key: String) -> AudioStreamWAV:
	var path := folder + SOUNDS + key + ".res"
	if not active or not ResourceLoader.exists(path):
		return null
	return load(path) as AudioStreamWAV

static func image_path(key: String) -> String:
	return folder + IMAGES + key.replace(":", "_") + ".res"

# The pictures of one texture set, mipmaps included.
static func images(key: String) -> Array:
	var path := image_path(key)
	if not active or not ResourceLoader.exists(path):
		return []
	return load(path).get_meta("images", [])

# One [vertex count, {edge length: indices}] per surface, or nothing.
static func detail(part: String) -> Array:
	if not active or part.is_empty():
		return []
	if not table_read:
		table_read = true
		var path := folder + DETAIL
		if ResourceLoader.exists(path):
			table = load(path).get_meta("table", {})
	return table.get(part, [])

# Indices only mean anything for the very vertices they were made from.
static func fits(known: Array, importer: ImporterMesh) -> bool:
	if known.size() != importer.get_surface_count():
		return false
	for surface in importer.get_surface_count():
		if int(known[surface][0]) != importer.get_surface_arrays(surface)[Mesh.ARRAY_VERTEX].size():
			return false
	return true

static func record(part: String, importer: ImporterMesh) -> void:
	var surfaces: Array = []
	for surface in importer.get_surface_count():
		var levels := {}
		for level in importer.get_surface_lod_count(surface):
			levels[importer.get_surface_lod_size(surface, level)] = importer.get_surface_lod_indices(surface, level)
		surfaces.append([importer.get_surface_arrays(surface)[Mesh.ARRAY_VERTEX].size(), levels])
	table[part] = surfaces

static func forget() -> void:
	table = {}
	table_read = false
