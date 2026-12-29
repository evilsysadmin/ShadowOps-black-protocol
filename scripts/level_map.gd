extends RefCounted
# Builds a level's static scenery from data: a map file places reusable tiles
# from a tile library. Format: docs/maps.md.

const Typography = preload("res://scripts/typography.gd")
const MeshData = preload("res://scripts/mesh_data.gd")
const MeshKit = preload("res://scripts/mesh_kit.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const Paintings = preload("res://scripts/paintings.gd")
const WaterShader = preload("res://scripts/water.gdshader")
# A palette entry with "water": open sea, a lit pool or a small basin.
const WATERS := {
	"sea": {"sheen": Color(0.10, 0.17, 0.30), "steepness": 0.42, "waves_per_metre": 0.42, "speed": 0.45, "glow": 0.0, "caustics": 0.0},
	"pool": {"sheen": Color(0.22, 0.52, 0.60), "steepness": 0.12, "waves_per_metre": 1.3, "speed": 0.55, "glow": 0.85, "caustics": 0.6},
	"basin": {"sheen": Color(0.20, 0.42, 0.50), "steepness": 0.16, "waves_per_metre": 2.4, "speed": 0.9, "glow": 0.3, "caustics": 0.3},
}
var water_cache := {}
const StreetGlow = preload("res://scripts/street_glow.gd")
const Weather = preload("res://scripts/weather.gd")
const GroundDressing = preload("res://scripts/ground_dressing.gd")
const ContainerDressing = preload("res://scripts/container_dressing.gd")
const CarDressing = preload("res://scripts/car_dressing.gd")
const Breakables = preload("res://scripts/breakables.gd")
# Stacks of boxes that come apart under fire.
const BREAKS := ["crate_stack"]
const WallDressing = preload("res://scripts/wall_dressing.gd")
const BreakableLamps = preload("res://scripts/breakable_lamps.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
const SHAPES := ["box", "wall", "lamp", "sign", "neon", "cylinder", "leaf", "foliage", "lathe", "loft", "soft", "drape", "canvas"]
const SIGN_COLOR := Color(0.90, 0.77, 0.54)
const DOOR_HEIGHT := 3.0
# What counts as waist-high cover: how far off the floor it may start, how high
# it reaches, how wide it is, and when a thin run is a boundary instead.
const COVER_FOOT := 0.35
const COVER_LOW := 0.76
const COVER_HIGH := 1.55
const COVER_WIDE := 0.9
const COVER_RUN := 3.5
const COVER_DEEP := 0.45
# Small boxes sharing a material are fused per square of floor this wide: fewer
# draw calls, while each result stays local enough for the per-mesh light limit.
const CHUNK := 6.0
# Clutter up to this size is grouped over squares twice as wide: it covers few
# pixels, so the extra lamps reaching it cost little and the draws saved are many.
const CLUTTER := 2.0
# On light graphics, render-only trim goes further: it is grouped over the wider
# squares whatever its size, and long thin mouldings join in. A browser pays for
# every draw, and a strip of moulding meets hardly more lamps fused than alone.
# Solid blocks keep the small squares: they fill the picture, lamp by lamp.
const TRIM_LONG := 10.0
const TRIM_THIN := 1.0
# On light graphics, render-only clutter further off than this is not drawn: a
# browser cannot tell what is hidden behind walls, so it would draw all of it,
# and at this range in the dark it is a few pixels.
const CLUTTER_SIGHT := 32.0
const LAMP_FADE_BEGIN := 34.0
const LAMP_FADE_LENGTH := 10.0

var palette := {}
var tiles := {}
var host: Node3D
var art: Node3D
var tagged := {}
var fusable: Array[MeshInstance3D] = []
var mesh_cache := {}
var material_cache := {}
var luminous_cache := {}
# Floor footprints of what stands on the floor, for the soft contact shading
# that grounds it. Each is [centre x, floor y, centre z, width, depth].
var shade_rects: Array = []
# Walls and slabs hide what is behind them from the renderer (Compatibility has no
# other way to skip a room nobody can see): big, opaque, solid, fixed boxes are
# gathered per square of floor into occluders. Needs rendering/occlusion_culling.
const OCCLUDER_CELL := 24.0
const OCCLUDER_MIN_WALL := Vector3(0.0, 2.0, 2.5)
const OCCLUDER_MIN_SLAB := 4.0
var occluders := {}
var occluder_boxes: Array = []
const SHADE_MARGIN := 0.6
const SHADE_ALPHA := 0.40
const SHADE_MIN_HEIGHT := 0.3
const SHADE_MAX_BOTTOM := 0.15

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
	for entry in map.get("arrival", []) + map.get("place", []):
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
	elif not kinds[0] in ["sign", "canvas"] and not colors.has(entry.get("color")):
		found.append("%s: unknown color \"%s\"" % [where, entry.get("color")])
	if kinds[0] == "wall" and entry.get("at") is Array and (entry["at"] as Array).size() == 3:
		var end: Array = entry["wall"].get("to", [])
		if end.size() != 2 or (not is_equal_approx(end[0], entry["at"][0]) and not is_equal_approx(end[1], entry["at"][2])):
			found.append("%s: a wall runs along x or z, to [x, z]: %s" % [where, entry])

# A bystander from a map's "civilians" list: name, post, facing, cloth and greeting.
static func civilian(entry: Dictionary) -> StaticBody3D:
	var person := StaticBody3D.new()
	person.name = entry["name"]
	person.set_script(load("res://scripts/civilian.gd"))
	person.position = vec(entry["at"])
	person.set("home_yaw", deg_to_rad(entry["yaw_degrees"]))
	var tint: Array = entry["uniform"]
	person.set("uniform", Color(tint[0], tint[1], tint[2]))
	person.set("look", entry["look"])
	person.set("greeting", entry["greeting"])
	var places: Array[Vector3] = []
	for point in entry.get("stroll", []):
		places.append(Vector3(point[0], entry["at"][1], point[1]))
	person.set("stroll", places)
	return person

# CCTV from a map's "cameras" list. A level short of light budget keeps the beam
# and drops the spotlight (cast_light false).
static func cameras(host: Node, map: Dictionary, cast_light := false) -> void:
	for entry in map.get("cameras", []):
		var camera := StaticBody3D.new()
		camera.name = entry["name"]
		camera.set_script(preload("res://scripts/security_camera.gd"))
		camera.position = vec(entry["at"])
		camera.set("base_yaw", entry["yaw"])
		camera.set("sweep_time", entry.get("phase", 0.0))
		camera.set("cast_light", cast_light)
		host.add_child(camera)

# A guard from a map's "guards" list: name, post and patrol loop.
static func guard(entry: Dictionary) -> CharacterBody3D:
	var sentry := CharacterBody3D.new()
	sentry.name = entry["name"]
	sentry.set_script(load("res://scripts/guard.gd"))
	sentry.set("kind", entry.get("kind", "patrol"))
	sentry.set("rank", entry.get("rank", ""))
	sentry.position = vec(entry["at"])
	var patrol: Array[Vector3] = []
	for point in entry["patrol"]:
		patrol.append(Vector3(point[0], 0, point[1]))
	sentry.set("patrol_points", patrol)
	# Keys this guard carries, for whoever searches the body.
	sentry.set_meta("keys", entry.get("keys", []))
	# The one man with a gun on a site whose security carry batons.
	if entry.get("armed", false):
		sentry.set_meta("armed", true)
	return sentry

# How far behind a parked vehicle's middle its back doors are.
const BOOTS := {"van": 3.4, "limo": 3.4, "truck_box": 5.6, "truck_trailer": 4.5}

# Where to stand to load a body into each vehicle on the site, as stash points.
static func boots(map: Dictionary) -> Array:
	var found: Array = []
	for entry in map.get("place", []):
		if BOOTS.has(entry.get("tile", "")):
			var at: Array = entry["at"]
			found.append([at[0], float(at[1]) + 0.05, float(at[2]) + float(BOOTS[entry["tile"]])])
	return found

static func vec(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])

# Gathered while placing, so each light can be matched to its glowing fixture.
var lamp_list: Array = []
# Floor slabs as [footprint, top, color], for what gets strewn on the ground.
var floor_slabs: Array = []
var glow_list: Array = []
# Solid wall runs, and where signs hang, for dressing the outdoor faces.
var wall_runs: Array = []
var sign_spots: Array = []

func build(target: Node3D, map: Dictionary, library: Dictionary, art_layer: String) -> void:
	Weather.roll()
	target.set_meta("public_zones", map.get("public", []))
	target.set_meta("private_zones", map.get("private", []))
	target.set_meta("service_zones", map.get("service", []))
	target.set_meta("baton_site", str(map.get("security", "")) == "baton")
	for problem in problems(map, library):
		push_error("Level data: " + problem)
	host = target
	target.set_meta("glow_materials", luminous_cache)
	palette = library.get("palette", {})
	tiles = library.get("tiles", {})
	art = Node3D.new()
	art.name = art_layer
	host.add_child(art)
	# "arrival" is what stands where the agent gets out: his car and the yard's clutter.
	for entry in map.get("arrival", []) + map.get("place", []):
		place(entry)
	WallDressing.apply(self, wall_runs, map.get("interiors", []), sign_spots)
	GroundDressing.apply(self, floor_slabs, map.get("interiors", []), bool(map.get("rain", false)))
	wall_runs = []
	sign_spots = []
	floor_slabs = []
	fuse()
	build_contact_shade()
	build_occluders()
	BreakableLamps.register(host, lamp_list, glow_list)
	StreetGlow.dress(host, map.get("interiors", []))
	lamp_list = []
	glow_list = []

# "repeat" steps copies along a vector; "mirror_x" adds the twin across x = 0.
func place(entry: Dictionary) -> void:
	var repeat: Dictionary = entry.get("repeat", {"count": 1, "step": [0, 0, 0]})
	var sides := [1.0, -1.0] if entry.get("mirror_x", false) else [1.0]
	for i in range(int(repeat["count"])):
		var origin := vec(entry["at"]) + vec(repeat["step"]) * float(i)
		for side in sides:
			if entry.has("tile") and CarDressing.covers(str(entry["tile"])):
				CarDressing.apply(self, str(entry["tile"]), tiles.get(entry["tile"], []), origin, side, entry.get("shadows", false))
			elif entry.has("tile") and str(entry["tile"]) in BREAKS:
				crate(tiles.get(entry["tile"], []), origin, side, entry.get("shadows", false))
			elif entry.has("tile"):
				for part in tiles.get(entry["tile"], []):
					spawn(part, origin + vec(part["at"]), side, entry.get("shadows", false))
				if str(entry["tile"]).begins_with("container_"):
					ContainerDressing.apply(self, str(entry["tile"]), origin, side)
			else:
				spawn(entry, origin, side, entry.get("shadows", false))

# A tile that can be broken keeps its drawn parts to itself, so they can all go.
func crate(parts: Array, origin: Vector3, side: float, shadows: bool) -> void:
	var layer := Node3D.new()
	layer.set_meta("one_piece", true)
	art.add_child(layer)
	var whole := art
	art = layer
	var body: StaticBody3D
	var size := Vector3.ZERO
	var tint := Color.WHITE
	for part: Dictionary in parts:
		spawn(part, origin + vec(part["at"]), side, shadows)
		if part.get("group", "") == "low_cover":
			body = host.get_child(host.get_child_count() - 1) as StaticBody3D
			size = vec(part["box"])
			tint = color(part["color"])
	art = whole
	if body != null:
		Breakables.mark(host, body, {"kind": "crate", "layer": layer, "height": size.y, "color": tint})

func spawn(part: Dictionary, at: Vector3, side: float, shadows: bool) -> void:
	var position := Vector3(at.x * side, at.y, at.z)
	var parent: Node3D = art if part.get("art", false) else host
	var node: Node3D
	if part.has("wall"):
		wall(part, position, side, parent)
		return
	if part.has("box"):
		node = box(part, position, parent)
		if waist_high(part, position, node):
			node.add_to_group("low_cover")
	elif part.has("lathe"):
		node = lathe(part, position, parent)
	elif part.has("loft"):
		node = loft(part, position, parent)
	elif part.has("soft") or part.has("drape"):
		node = cloth(part, position, parent)
	elif part.has("lamp"):
		var light := OmniLight3D.new()
		light.light_color = color(part["color"])
		light.light_energy = part["lamp"]["energy"]
		light.omni_range = part["lamp"]["range"]
		if part["color"] in ["moon", "window_fill"]:
			light.add_to_group("off_grid")
		# A shadowed lamp draws everything it lights a second time.
		light.shadow_enabled = shadows and not GameSettings.light_graphics
		# A lamp far behind the camera lights nothing anyone sees; let it go dark.
		light.distance_fade_enabled = true
		light.distance_fade_begin = LAMP_FADE_BEGIN
		light.distance_fade_length = LAMP_FADE_LENGTH
		node = light
		attach(node, position, parent)
		var pool: Node3D = null
		if part["lamp"].get("pool", false):
			light_pool(position, part["lamp"]["range"], part["lamp"]["energy"], color(part["color"]), parent)
			pool = parent.get_child(parent.get_child_count() - 1)
		lamp_list.append([light, pool])
	elif part.has("canvas"):
		node = Node3D.new()
		attach(node, position, parent)
		var picture := Paintings.hang(Vector2(part["canvas"][0], part["canvas"][1]), position)
		if part.has("turn"):
			picture.rotation = vec(part["turn"])
		node.add_child(picture)
		if not part.has("tag") and not part.has("name"):
			fusable.append(picture)
	elif part.has("neon"):
		node = neon(part)
		attach(node, position, parent)
		sign_spots.append(position)
	elif part.has("sign"):
		sign_spots.append(position)
		var label := Label3D.new()
		label.text = part["sign"]
		label.font_size = int(part["size"])
		label.font = Typography.HEADING
		label.pixel_size = 0.006
		label.modulate = SIGN_COLOR
		label.add_to_group("lit_signs")
		label.outline_size = 0
		if part.has("turn"):
			label.rotation = vec(part["turn"])
		# A double sided label reads mirrored from behind, so each side gets its own.
		label.double_sided = false
		var back := label.duplicate() as Label3D
		back.rotation = Vector3(0.0, PI, 0.0)
		label.add_child(back)
		node = label
		attach(node, position, parent)
	else:
		var shape := prop(part)
		# Plain props (stains, drums, leaves) are fused like the small boxes.
		if part.has("tag") or part.has("name") or part.has("group"):
			node = shape
			attach(node, position, parent)
		else:
			node = Node3D.new()
			attach(node, position, parent)
			node.add_child(shape)
			fusable.append(shape)
	if part.has("name"):
		node.name = part["name"]
	if part.has("tag"):
		if not tagged.has(part["tag"]):
			tagged[part["tag"]] = []
		tagged[part["tag"]].append(node)

# A lit tube sign: bright lettering with a soft rim, the wall washed in its
# colour and the wet ground catching it.
# A lantern that only looks lit: no light of its own, so it costs no budget.
func wall_lamp(at: Vector3, face: Vector3, tint: Color) -> void:
	var lantern := Node3D.new()
	lantern.position = at
	lantern.set_meta("wall_face", face)
	lantern.set_meta("tint", tint)
	host.add_child(lantern)
	lamp_list.append([lantern, null])

func neon(part: Dictionary) -> Label3D:
	var tint := color(part["color"])
	var label := Label3D.new()
	label.text = part["neon"]
	label.font_size = int(part["size"])
	label.font = Typography.HEADING
	label.pixel_size = 0.006
	label.modulate = tint.lightened(0.45)
	label.outline_size = maxi(8, int(part["size"]) / 7)
	label.outline_modulate = Color(tint.r, tint.g, tint.b, 0.55)
	label.double_sided = false
	if part.has("turn"):
		label.rotation = vec(part["turn"])
	label.add_to_group("lit_signs")
	StreetGlow.light_sign(label, tint, float(String(part["neon"]).length()) * float(part["size"]) * 0.0036)
	return label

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
		# The default is 64 sides and 4 rings: a bin or a lamp post needs a fraction of that.
		cylinder.radial_segments = clampi(int(8.0 + maxf(cylinder.top_radius, cylinder.bottom_radius) * 24.0), 12, 32)
		cylinder.rings = 1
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
	mesh.material_override = coat(part)
	if part.has("foliage"):
		# Leaves are flat cards, lit from either side.
		var leaves := material(part["color"]).duplicate() as StandardMaterial3D
		leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
		Kinds.paint(leaves)
		leaves.normal_enabled = false
		leaves.albedo_texture = null
		mesh.material_override = leaves
	return mesh

# Solid furniture that stops a round at the waist is something to get behind,
# whether or not the tile says so: counters, desks, sofas, drums, stalls. Long
# thin runs are sills, fences and quay edges, and nobody is meant to go over them.
static func waist_high(part: Dictionary, position: Vector3, node: Node3D) -> bool:
	if not node is StaticBody3D or part.has("tilt_x") or node.is_in_group("low_cover"):
		return false
	var size := vec(part["box"])
	var bottom := position.y - size.y * 0.5
	var top := position.y + size.y * 0.5
	var long := maxf(size.x, size.z)
	if bottom > COVER_FOOT or top < COVER_LOW or top > COVER_HIGH or long < COVER_WIDE:
		return false
	return long <= COVER_RUN or minf(size.x, size.z) >= COVER_DEEP

# Art is render-only. Other boxes collide unless "solid" is false.
func box(part: Dictionary, position: Vector3, parent: Node3D) -> Node3D:
	var solid: bool = part.get("solid", true) and not part.get("art", false)
	var dimensions := vec(part["box"])
	var top := position.y + dimensions.y * 0.5
	if dimensions.y <= GroundDressing.SLAB and top <= GroundDressing.HIGHEST_TOP and dimensions.x * dimensions.z > 1.0:
		floor_slabs.append([Rect2(position.x - dimensions.x * 0.5, position.z - dimensions.z * 0.5, dimensions.x, dimensions.z), top, str(part.get("color", ""))])
	if part.get("glow", false) and not part.get("hidden", false):
		glow_list.append(AABB(position - dimensions * 0.5, dimensions))
	var root := Node3D.new()
	if solid:
		root = StaticBody3D.new()
	attach(root, position, parent)
	root.rotation.x = part.get("tilt_x", 0.0)
	if part.has("group"):
		root.add_to_group(part["group"])
	if solid and not part.get("glow", false) and not part.has("tilt_x") and dimensions.y >= SHADE_MIN_HEIGHT:
		var bottom := position.y - dimensions.y * 0.5
		if bottom <= SHADE_MAX_BOTTOM and bottom >= -0.3:
			shade_rects.append([position.x, bottom, position.z, dimensions.x, dimensions.z])
	if solid and occludes(part, dimensions):
		collect_occluder(position, dimensions)
	if not part.get("hidden", false):
		var mesh := MeshInstance3D.new()
		if not mesh_cache.has(dimensions):
			mesh_cache[dimensions] = MeshKit.beveled_box(dimensions)
		mesh.mesh = mesh_cache[dimensions]
		mesh.material_override = coat(part)
		if not solid:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mesh)
		# Animated or addressed boxes stay on their own; so do large ones.
		var trim := GameSettings.light_graphics and not solid and maxf(dimensions.x, dimensions.z) <= TRIM_LONG and minf(dimensions.x, dimensions.z) <= TRIM_THIN
		if not part.has("tag") and not part.has("name") and (trim or maxf(dimensions.x, dimensions.z) <= CHUNK):
			fusable.append(mesh)
	if solid:
		var collider := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = dimensions
		collider.shape = bounds
		root.add_child(collider)
	return root

# Only what is drawn, opaque, still and big enough to matter hides things.
func occludes(part: Dictionary, size: Vector3) -> bool:
	if part.get("hidden", false) or part.get("glow", false) or part.has("tilt_x") or part.has("tag") or part.has("name") or part.has("group"):
		return false
	var wall: bool = size.y >= OCCLUDER_MIN_WALL.y and maxf(size.x, size.z) >= OCCLUDER_MIN_WALL.z
	var slab: bool = size.y < 0.8 and size.x >= OCCLUDER_MIN_SLAB and size.z >= OCCLUDER_MIN_SLAB
	return wall or slab

func collect_occluder(centre: Vector3, size: Vector3) -> void:
	occluder_boxes.append([centre, size])
	var cell := Vector2i((Vector2(centre.x, centre.z) / OCCLUDER_CELL).floor())
	if not occluders.has(cell):
		occluders[cell] = [PackedVector3Array(), PackedInt32Array()]
	var verts: PackedVector3Array = occluders[cell][0]
	var indices: PackedInt32Array = occluders[cell][1]
	var base := verts.size()
	for i in range(8):
		verts.append(centre + Vector3(size.x * (0.5 if i & 1 else -0.5), size.y * (0.5 if i & 2 else -0.5), size.z * (0.5 if i & 4 else -0.5)))
	for face in OCCLUDER_FACES:
		indices.append(base + face)

const OCCLUDER_FACES := [0, 1, 3, 0, 3, 2, 4, 6, 7, 4, 7, 5, 0, 4, 5, 0, 5, 1, 2, 3, 7, 2, 7, 6, 0, 2, 6, 0, 6, 4, 1, 5, 7, 1, 7, 3]

# Occlusion culling is on only while a level with occluders is in the tree. Left on
# in a scene without any (the safehouse), the renderer can keep the last level's
# depth buffer and cull everything: a blank room behind the HUD.
static var occluder_users := 0

static func occluder_entered(instance: Node) -> void:
	occluder_users += 1
	instance.get_viewport().use_occlusion_culling = true

static func occluder_exiting(instance: Node) -> void:
	occluder_users = maxi(0, occluder_users - 1)
	if occluder_users == 0:
		instance.get_viewport().use_occlusion_culling = false

func build_occluders() -> void:
	for cell in occluders:
		var occluder := ArrayOccluder3D.new()
		occluder.set_arrays(occluders[cell][0], occluders[cell][1])
		var instance := OccluderInstance3D.new()
		instance.name = "Occluders_%d_%d" % [cell.x, cell.y]
		instance.occluder = occluder
		instance.tree_entered.connect(occluder_entered.bind(instance))
		instance.tree_exiting.connect(occluder_exiting.bind(instance))
		host.add_child(instance)
	occluders.clear()
	# Where the engine cannot cull by these, the level does it itself.
	if SightCulling.needed() and not occluder_boxes.is_empty():
		SightCulling.attach(host, occluder_boxes)
	occluder_boxes = []

# A turned shape (see MeshKit.lathe), render-only, fused like a small box.
var lathe_cache := {}
func lathe(part: Dictionary, position: Vector3, parent: Node3D) -> Node3D:
	var root := Node3D.new()
	attach(root, position, parent)
	if part.has("turn"):
		root.rotation = vec(part["turn"])
	var key := str([part["lathe"], part.get("segments", 14)])
	if not lathe_cache.has(key):
		lathe_cache[key] = MeshKit.lathe(part["lathe"], int(part.get("segments", 14)))
	var mesh := MeshInstance3D.new()
	mesh.mesh = lathe_cache[key]
	mesh.material_override = coat(part)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh)
	if not part.has("tag") and not part.has("name"):
		fusable.append(mesh)
	return root

# A body lofted along z (see MeshKit.loft), render-only, fused like a small box.
var loft_cache := {}
# Bedding, bags and covers: "soft" is a stuffed shape, "drape" a sheet over one.
# Both are render-only.
func cloth(part: Dictionary, position: Vector3, parent: Node3D) -> Node3D:
	var mesh := MeshInstance3D.new()
	if part.has("soft"):
		mesh.mesh = MeshKit.cushion(vec(part["soft"]), float(part.get("boxy", 0.4)), float(part.get("creases", 0.0)), int(part.get("seed", 1)))
	else:
		var size: Array = part["drape"]
		mesh.mesh = MeshKit.drape(size[0], size[1], size[2], float(part.get("rumple", 0.02)), int(part.get("seed", 1)), bool(part.get("hang_x", true)), bool(part.get("hang_z", true)))
	var material_here := coat(part)
	if part.has("drape") and material_here is StandardMaterial3D:
		material_here = material_here.duplicate()
		(material_here as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = material_here
	# Bedding lies on what already casts the shadow: no second pass for it.
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.rotation = vec(part.get("turn", [0, 0, 0]))
	attach(mesh, position, parent)
	return mesh

func loft(part: Dictionary, position: Vector3, parent: Node3D) -> Node3D:
	var root := Node3D.new()
	attach(root, position, parent)
	if part.has("turn"):
		root.rotation = vec(part["turn"])
	var key := str([part["loft"], part.get("segments", 3)])
	if not loft_cache.has(key):
		loft_cache[key] = MeshKit.loft(part["loft"], int(part.get("segments", 3)))
	var mesh := MeshInstance3D.new()
	mesh.mesh = loft_cache[key]
	mesh.material_override = coat(part)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh)
	if not part.has("tag") and not part.has("name"):
		fusable.append(mesh)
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
	if not part.get("art", false) and not part.get("hidden", false) and absf(start.y) < 0.2:
		var end := Vector3(to, start.y, start.z) if along_x else Vector3(start.x, start.y, to)
		wall_runs.append({"from": start, "to": end, "height": height, "thickness": thickness, "color": part.get("color", ""), "doors": cuts.duplicate()})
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

# Materials that differ only in colour can share one, with the colour painted on
# the vertices instead: a place with hundreds of colours has a few dozen finishes,
# and each finish is one draw per square of floor.
var finish_cache := {}

# The shared material for this one's finish, or nothing if it must stay itself.
func finish_of(material: Material) -> StandardMaterial3D:
	var plain := material as StandardMaterial3D
	if plain == null or plain.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or Kinds.glows(plain) 			or Kinds.tinted(plain) or plain.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return null
	# Gloss is rounded off: nobody can tell 0.60 from 0.68 at night, and each
	# difference would cost a draw on every square it appears in.
	var finish := [snappedf(plain.roughness, 0.3), snappedf(plain.metallic, 0.5), plain.albedo_texture,
		plain.normal_enabled, plain.normal_texture, snappedf(plain.normal_scale, 0.25), plain.uv1_triplanar,
		plain.uv1_world_triplanar, plain.uv1_scale, plain.cull_mode]
	if not finish_cache.has(finish):
		var shared := plain.duplicate() as StandardMaterial3D
		shared.albedo_color = Color.WHITE
		Kinds.paint(shared, true)
		finish_cache[finish] = shared
	return finish_cache[finish]

# Merges the meshes collected in "fusable" by layer, finish, shadow and square.
# Colliders stay where they are; only what is drawn changes.
func fuse() -> void:
	var groups := {}
	for mesh in fusable:
		var root := mesh.get_parent() as Node3D
		var layer := root.get_parent() as Node3D
		var size := mesh.get_aabb().size
		var trim := GameSettings.light_graphics and not root is StaticBody3D
		var cell := CHUNK * 2.0 if trim or maxf(size.x, size.z) <= CLUTTER else CHUNK
		# Solid blocks are the building itself: hiding one would open a hole.
		var spare := not root is StaticBody3D and maxf(size.x, maxf(size.y, size.z)) <= CLUTTER
		# Something that breaks is merged into itself, however it lies on the squares.
		var square := Vector2i.ZERO if layer.has_meta("one_piece") else Vector2i((Vector2(root.position.x, root.position.z) / cell).floor())
		var finish := finish_of(mesh.material_override)
		var key := [layer, finish if finish != null else mesh.material_override, mesh.cast_shadow, cell, square, spare]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mesh)
	for key in groups:
		var members: Array = groups[key]
		if members.size() < 2:
			if key[5]:
				limit_sight(members[0], 0.0)
			continue
		var painted := finish_of((members[0] as MeshInstance3D).material_override) != null
		var parts: Array = members.map(func(mesh: MeshInstance3D) -> Array:
			var part := [mesh.mesh, (mesh.get_parent() as Node3D).transform * mesh.transform]
			if painted:
				part.append((mesh.material_override as StandardMaterial3D).albedo_color)
			return part)
		var fused := MeshInstance3D.new()
		fused.mesh = MeshData.from_arrays(MeshData.merged(parts))
		fused.material_override = key[1]
		fused.cast_shadow = key[2]
		(key[0] as Node3D).add_child(fused)
		if key[5]:
			# Measured from the middle of the group, so allow for its width.
			limit_sight(fused, float(key[3]) * 0.7)
		for mesh: MeshInstance3D in members:
			var root := mesh.get_parent() as Node3D
			root.remove_child(mesh)
			mesh.free()
			# Render-only boxes have nothing left to hold.
			if root.get_child_count() == 0:
				root.get_parent().remove_child(root)
				root.free()
	fusable.clear()

func limit_sight(mesh: MeshInstance3D, slack: float) -> void:
	if GameSettings.light_graphics:
		mesh.visibility_range_end = CLUTTER_SIGHT + slack

# A palette entry is [r, g, b] or {"rgb": [...], "roughness": x, "metallic": y}.
func color(key: String) -> Color:
	var entry: Variant = palette.get(key, [1.0, 0.0, 1.0])
	var rgb: Array = entry["rgb"] if entry is Dictionary else entry
	return Color(rgb[0], rgb[1], rgb[2])

# Open-air lamps leave a warm wet-looking pool on the ground. Decals do not exist
# in the Compatibility renderer, so this is a flat additive quad: no light cost.
const POOL_FLOOR := 0.045
var pool_meshes := {}
var pool_materials := {}
static var pool_fade: GradientTexture2D

func light_pool(at: Vector3, reach: float, energy: float, tint: Color, parent: Node3D) -> void:
	var radius := reach * 0.7
	if pool_fade == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.65, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.5, 0.5, 0.5, 1), Color(0.12, 0.12, 0.12, 1), Color(0, 0, 0, 1)])
		pool_fade = GradientTexture2D.new()
		pool_fade.gradient = ramp
		pool_fade.fill = GradientTexture2D.FILL_RADIAL
		pool_fade.fill_from = Vector2(0.5, 0.5)
		pool_fade.fill_to = Vector2(1.0, 0.5)
		pool_fade.width = 128
		pool_fade.height = 128
	if not pool_meshes.has(radius):
		var quad := PlaneMesh.new()
		quad.size = Vector2(radius * 2.0, radius * 2.0)
		pool_meshes[radius] = quad
	var key := tint.to_html()
	if not pool_materials.has(key):
		var glow := Kinds.flat()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		glow.disable_fog = true
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.cull_mode = BaseMaterial3D.CULL_DISABLED
		glow.albedo_texture = pool_fade
		glow.albedo_color = Color(tint.r, tint.g, tint.b, 1.0) * 0.55
		glow.no_depth_test = false
		pool_materials[key] = glow
	var spot := MeshInstance3D.new()
	spot.mesh = pool_meshes[radius]
	spot.material_override = pool_materials[key]
	spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spot.position = Vector3(at.x, POOL_FLOOR, at.z)
	spot.add_to_group("lamp_pools")
	parent.add_child(spot)

# What a part is finished in: water if its palette entry says so, else paint.
func coat(part: Dictionary) -> Material:
	var key: String = part["color"]
	var entry: Variant = palette.get(key)
	if not (entry is Dictionary and entry.has("water")):
		return material(key, part.get("glow", false))
	if not water_cache.has(key):
		var water := ShaderMaterial.new()
		water.shader = WaterShader
		water.set_shader_parameter("deep", color(key))
		var kind: Dictionary = WATERS[entry["water"]]
		for name in kind:
			water.set_shader_parameter(name, kind[name])
		water_cache[key] = water
	return water_cache[key]

func material(key: String, glow := false) -> StandardMaterial3D:
	var cache := luminous_cache if glow else material_cache
	if cache.has(key):
		return cache[key] as StandardMaterial3D
	var entry: Variant = palette.get(key)
	var tuned: Dictionary = entry if entry is Dictionary else {}
	var mat := Kinds.standard()
	mat.albedo_color = color(key)
	mat.roughness = tuned.get("roughness", 0.68)
	mat.metallic = tuned.get("metallic", 0.0)
	if glow:
		mat.emission_enabled = true
		mat.emission = color(key)
		mat.emission_energy_multiplier = 0.8
	else:
		SurfaceKit.finish(mat, SurfaceKit.surface_for(key, entry))
	Kinds.settle(mat)
	cache[key] = mat
	return mat

# A soft dark skirt on the floor round everything that stands on it, so props
# and walls sit in the room and do not float over it. One mesh per square of
# floor; unshaded, so it never counts against the light limit.
func build_contact_shade() -> void:
	if shade_rects.is_empty():
		return
	var squares := {}
	for rect in shade_rects:
		var key := Vector2i((Vector2(rect[0], rect[2]) / (CHUNK * 2.0)).floor())
		if not squares.has(key):
			squares[key] = []
		squares[key].append(rect)
	var shade := Kinds.flat()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	Kinds.paint(shade)
	shade.cull_mode = BaseMaterial3D.CULL_DISABLED
	shade.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for key in squares:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for rect in squares[key]:
			add_shade_ring(tool, rect)
		var instance := MeshInstance3D.new()
		instance.name = "ContactShade"
		instance.mesh = tool.commit()
		instance.material_override = shade
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		art.add_child(instance)

static func add_shade_ring(tool: SurfaceTool, rect: Array) -> void:
	var y: float = float(rect[1]) + 0.025
	var half_x: float = float(rect[3]) * 0.5
	var half_z: float = float(rect[4]) * 0.5
	var inner := [Vector3(rect[0] - half_x, y, rect[2] - half_z), Vector3(rect[0] + half_x, y, rect[2] - half_z), Vector3(rect[0] + half_x, y, rect[2] + half_z), Vector3(rect[0] - half_x, y, rect[2] + half_z)]
	var outer := [Vector3(rect[0] - half_x - SHADE_MARGIN, y, rect[2] - half_z - SHADE_MARGIN), Vector3(rect[0] + half_x + SHADE_MARGIN, y, rect[2] - half_z - SHADE_MARGIN), Vector3(rect[0] + half_x + SHADE_MARGIN, y, rect[2] + half_z + SHADE_MARGIN), Vector3(rect[0] - half_x - SHADE_MARGIN, y, rect[2] + half_z + SHADE_MARGIN)]
	var dark := Color(0.0, 0.0, 0.0, SHADE_ALPHA)
	var clear := Color(0.0, 0.0, 0.0, 0.0)
	for i in range(4):
		var j := (i + 1) % 4
		for corner in [[inner[i], dark], [outer[i], clear], [outer[j], clear], [inner[i], dark], [outer[j], clear], [inner[j], dark]]:
			tool.set_color(corner[1])
			tool.set_normal(Vector3.UP)
			tool.add_vertex(corner[0])
