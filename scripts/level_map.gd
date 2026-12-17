extends RefCounted
# Builds a level's static scenery from data: a map file places reusable tiles
# from a tile library. Format: docs/maps.md.

const MeshKit = preload("res://scripts/mesh_kit.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const SHAPES := ["box", "lamp", "sign", "cylinder", "leaf"]
const SIGN_COLOR := Color(0.90, 0.77, 0.54)

var palette := {}
var tiles := {}
var host: Node3D
var art: Node3D
var tagged := {}
var mesh_cache := {}
var material_cache := {}
var luminous_cache := {}

static func read(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		return data
	push_error("Level data is missing or not a JSON object: " + path)
	return {}

# Every mistake in a map and its library, so a typo is reported and not silently skipped.
static func problems(map: Dictionary, library: Dictionary) -> PackedStringArray:
	var found := PackedStringArray()
	var colors: Dictionary = library.get("palette", {})
	var known: Dictionary = library.get("tiles", {})
	for name in known:
		for part in known[name]:
			check_entry(part, colors, {}, "tile " + str(name), found)
	for entry in map.get("place", []):
		check_entry(entry, colors, known, "map", found)
	return found

static func check_entry(entry: Dictionary, colors: Dictionary, known: Dictionary, where: String, found: PackedStringArray) -> void:
	var kinds := SHAPES.filter(func(kind): return entry.has(kind))
	if entry.has("tile"):
		kinds.append("tile")
	if kinds.size() != 1:
		found.append("%s: an entry needs exactly one of %s or tile: %s" % [where, ", ".join(SHAPES), entry])
		return
	if not entry.get("at") is Array or (entry["at"] as Array).size() != 3:
		found.append("%s: \"at\" must be [x, y, z]: %s" % [where, entry])
	if kinds[0] == "tile":
		if not known.has(entry["tile"]):
			found.append("%s: unknown tile \"%s\"" % [where, entry["tile"]])
	elif kinds[0] != "sign" and not colors.has(entry.get("color")):
		found.append("%s: unknown color \"%s\"" % [where, entry.get("color")])

static func vec(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])

func build(target: Node3D, map: Dictionary, library: Dictionary, art_layer: String) -> void:
	for problem in problems(map, library):
		push_error("Level data: " + problem)
	host = target
	palette = library.get("palette", {})
	tiles = library.get("tiles", {})
	art = Node3D.new()
	art.name = art_layer
	host.add_child(art)
	for entry in map.get("place", []):
		place(entry)

# "repeat" steps copies along a vector; "mirror_x" adds the twin across x = 0.
func place(entry: Dictionary) -> void:
	var repeat: Dictionary = entry.get("repeat", {"count": 1, "step": [0, 0, 0]})
	var sides := [1.0, -1.0] if entry.get("mirror_x", false) else [1.0]
	for i in range(int(repeat["count"])):
		var origin := vec(entry["at"]) + vec(repeat["step"]) * float(i)
		for side in sides:
			if entry.has("tile"):
				for part in tiles.get(entry["tile"], []):
					spawn(part, origin + vec(part["at"]), side, entry.get("shadows", false))
			else:
				spawn(entry, origin, side, entry.get("shadows", false))

func spawn(part: Dictionary, at: Vector3, side: float, shadows: bool) -> void:
	var position := Vector3(at.x * side, at.y, at.z)
	var parent: Node3D = art if part.get("art", false) else host
	var node: Node3D
	if part.has("box"):
		node = box(part, position, parent)
	elif part.has("lamp"):
		var light := OmniLight3D.new()
		light.light_color = color(part["color"])
		light.light_energy = part["lamp"]["energy"]
		light.omni_range = part["lamp"]["range"]
		light.shadow_enabled = shadows
		node = light
		attach(node, position, parent)
	elif part.has("sign"):
		var label := Label3D.new()
		label.text = part["sign"]
		label.font_size = int(part["size"])
		label.pixel_size = 0.006
		label.modulate = SIGN_COLOR
		label.outline_size = 0
		node = label
		attach(node, position, parent)
	else:
		node = prop(part)
		attach(node, position, parent)
	if part.has("name"):
		node.name = part["name"]
	if part.has("tag"):
		if not tagged.has(part["tag"]):
			tagged[part["tag"]] = []
		tagged[part["tag"]].append(node)

func attach(node: Node3D, position: Vector3, parent: Node3D) -> void:
	node.position = position
	parent.add_child(node)

func prop(part: Dictionary) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	if part.has("cylinder"):
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = part["cylinder"]["top"]
		cylinder.bottom_radius = part["cylinder"]["bottom"]
		cylinder.height = part["cylinder"]["height"]
		mesh.mesh = cylinder
	else:
		var sphere := SphereMesh.new()
		sphere.radial_segments = 12
		sphere.rings = 6
		mesh.mesh = sphere
		mesh.scale = vec(part["leaf"]["scale"])
		mesh.rotation = vec(part["leaf"]["turn"])
	mesh.material_override = material(part["color"])
	return mesh

# Art is render-only. Other boxes collide unless "solid" is false.
func box(part: Dictionary, position: Vector3, parent: Node3D) -> Node3D:
	var solid: bool = part.get("solid", true) and not part.get("art", false)
	var dimensions := vec(part["box"])
	var root := Node3D.new()
	if solid:
		root = StaticBody3D.new()
	attach(root, position, parent)
	root.rotation.x = part.get("tilt_x", 0.0)
	if part.has("group"):
		root.add_to_group(part["group"])
	if not part.get("hidden", false):
		var mesh := MeshInstance3D.new()
		if not mesh_cache.has(dimensions):
			mesh_cache[dimensions] = MeshKit.beveled_box(dimensions)
		mesh.mesh = mesh_cache[dimensions]
		mesh.material_override = material(part["color"], part.get("glow", false))
		if not solid:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mesh)
	if solid:
		var collider := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = dimensions
		collider.shape = bounds
		root.add_child(collider)
	return root

# A palette entry is [r, g, b] or {"rgb": [...], "roughness": x, "metallic": y}.
func color(key: String) -> Color:
	var entry: Variant = palette.get(key, [1.0, 0.0, 1.0])
	var rgb: Array = entry["rgb"] if entry is Dictionary else entry
	return Color(rgb[0], rgb[1], rgb[2])

func material(key: String, glow := false) -> StandardMaterial3D:
	var cache := luminous_cache if glow else material_cache
	if cache.has(key):
		return cache[key] as StandardMaterial3D
	var entry: Variant = palette.get(key)
	var tuned: Dictionary = entry if entry is Dictionary else {}
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color(key)
	mat.roughness = tuned.get("roughness", 0.68)
	mat.metallic = tuned.get("metallic", 0.0)
	if glow:
		mat.emission_enabled = true
		mat.emission = color(key)
		mat.emission_energy_multiplier = 0.8
	else:
		SurfaceKit.finish(mat)
	cache[key] = mat
	return mat
