extends RefCounted
# Builds a level's static scenery from data: a map file places reusable tiles
# from a tile library. Format: docs/maps.md.

const MeshKit = preload("res://scripts/mesh_kit.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const SHAPES := ["box", "wall", "lamp", "sign", "cylinder", "leaf", "foliage"]
const SIGN_COLOR := Color(0.90, 0.77, 0.54)
const DOOR_HEIGHT := 3.0
# Small boxes sharing a material are fused per square of floor this wide: fewer
# draw calls, while each result stays local enough for the per-mesh light limit.
const CHUNK := 6.0

var palette := {}
var tiles := {}
var host: Node3D
var art: Node3D
var tagged := {}
var fusable: Array[MeshInstance3D] = []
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
	if kinds[0] == "wall" and entry.get("at") is Array and (entry["at"] as Array).size() == 3:
		var end: Array = entry["wall"].get("to", [])
		if end.size() != 2 or (not is_equal_approx(end[0], entry["at"][0]) and not is_equal_approx(end[1], entry["at"][2])):
			found.append("%s: a wall runs along x or z, to [x, z]: %s" % [where, entry])

# A guard from a map's "guards" list: name, post and patrol loop.
static func guard(entry: Dictionary) -> CharacterBody3D:
	var sentry := CharacterBody3D.new()
	sentry.name = entry["name"]
	sentry.set_script(load("res://scripts/guard.gd"))
	sentry.position = vec(entry["at"])
	var patrol: Array[Vector3] = []
	for point in entry["patrol"]:
		patrol.append(Vector3(point[0], 0, point[1]))
	sentry.set("patrol_points", patrol)
	return sentry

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
	fuse()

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
	if part.has("wall"):
		wall(part, position, side, parent)
		return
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
		if part.has("turn"):
			label.rotation = vec(part["turn"])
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
		if part.has("turn"):
			mesh.rotation = vec(part["turn"])
	elif part.has("foliage"):
		mesh.mesh = MeshKit.foliage(vec(part["foliage"]), part.get("form", "box"))
	else:
		var sphere := SphereMesh.new()
		sphere.radial_segments = 12
		sphere.rings = 6
		mesh.mesh = sphere
		mesh.scale = vec(part["leaf"]["scale"])
		mesh.rotation = vec(part["leaf"]["turn"])
	mesh.material_override = material(part["color"])
	if part.has("foliage"):
		# Leaves are flat cards, lit from either side.
		var leaves := material(part["color"]).duplicate() as StandardMaterial3D
		leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
		leaves.vertex_color_use_as_albedo = true
		leaves.normal_enabled = false
		leaves.albedo_texture = null
		mesh.material_override = leaves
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
		# Animated or addressed boxes stay on their own; so do large ones.
		if not part.has("tag") and not part.has("name") and maxf(dimensions.x, dimensions.z) <= CHUNK:
			fusable.append(mesh)
	if solid:
		var collider := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = dimensions
		collider.shape = bounds
		root.add_child(collider)
	return root

# A straight wall from "at" (its base) to "to", cut by door openings. Openings
# are given as the coordinate along the wall; a lintel closes the top of each.
func wall(part: Dictionary, start: Vector3, side: float, parent: Node3D) -> void:
	var spec: Dictionary = part["wall"]
	var along_x := is_equal_approx(start.z, spec["to"][1])
	var from: float = start.x if along_x else start.z
	var to: float = spec["to"][0] * side if along_x else spec["to"][1]
	var height: float = spec["height"]
	var thickness: float = spec.get("thickness", 0.3)
	var cuts: Array = []
	for door in spec.get("doors", []):
		var centre: float = door["at"] * (side if along_x else 1.0)
		cuts.append([centre - door["width"] * 0.5, centre + door["width"] * 0.5])
	cuts.sort_custom(func(a, b): return a[0] < b[0])
	var piece := func(a: float, b: float, bottom: float, top: float) -> void:
		if b - a < 0.01 or top - bottom < 0.01:
			return
		var size := Vector3(b - a, top - bottom, thickness) if along_x else Vector3(thickness, top - bottom, b - a)
		var middle := (a + b) * 0.5
		var centre := Vector3(middle if along_x else start.x, start.y + (bottom + top) * 0.5, start.z if along_x else middle)
		var segment := part.duplicate()
		segment["box"] = [size.x, size.y, size.z]
		box(segment, centre, parent)
	var cursor := minf(from, to)
	for cut in cuts:
		piece.call(cursor, cut[0], 0.0, height)
		piece.call(cut[0], cut[1], minf(DOOR_HEIGHT - start.y, height), height)
		cursor = cut[1]
	piece.call(cursor, maxf(from, to), 0.0, height)

# Fuses the render-only boxes a level script built by hand: a plain Node3D
# holding one small mesh. Solid blocks, lights and anything scripted stay put.
func fuse_children(layer: Node3D) -> void:
	for root in layer.get_children():
		if root.get_class() != "Node3D" or root.get_script() != null or root.get_child_count() != 1:
			continue
		var mesh := root.get_child(0) as MeshInstance3D
		if mesh == null or mesh.mesh == null or mesh.material_override == null:
			continue
		var size := mesh.get_aabb().size
		if maxf(size.x, size.z) <= CHUNK:
			fusable.append(mesh)
	fuse()

# Merges the meshes collected in "fusable" by layer, material, shadow and square.
# Colliders stay where they are; only what is drawn changes.
func fuse() -> void:
	var groups := {}
	for mesh in fusable:
		var root := mesh.get_parent() as Node3D
		var layer := root.get_parent() as Node3D
		var square := Vector2i((Vector2(root.position.x, root.position.z) / CHUNK).floor())
		var key := [layer, mesh.material_override, mesh.cast_shadow, square]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mesh)
	for key in groups:
		var members: Array = groups[key]
		if members.size() < 2:
			continue
		var tool := SurfaceTool.new()
		for mesh: MeshInstance3D in members:
			var root := mesh.get_parent() as Node3D
			tool.append_from(mesh.mesh, 0, root.transform * mesh.transform)
		var fused := MeshInstance3D.new()
		fused.mesh = tool.commit()
		fused.material_override = key[1]
		fused.cast_shadow = key[2]
		(key[0] as Node3D).add_child(fused)
		for mesh: MeshInstance3D in members:
			var root := mesh.get_parent() as Node3D
			root.remove_child(mesh)
			mesh.free()
			# Render-only boxes have nothing left to hold.
			if root.get_child_count() == 0:
				root.get_parent().remove_child(root)
				root.free()
	fusable.clear()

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
