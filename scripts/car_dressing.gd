extends RefCounted
## Parked cars: the tile keeps its collision box, the body is a modelled mesh
## (assets/vehicles, built by tools/import_cars.py). The tile's colour paints it.

const MeshData = preload("res://scripts/mesh_data.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
const Breakables = preload("res://scripts/breakables.gd")
const FOLDER := "res://assets/vehicles/"
const MODELS := {
	"sedan": "saloon", "sedan_b": "hatch", "sedan_c": "saloon", "sedan_d": "suv", "sedan_e": "hatch",
	"limo": "limousine", "van": "van",
}
# Everything that is not paint: [colour, roughness, metallic].
const FITTINGS := {
	"glass": [Color(0.040, 0.055, 0.085), 0.08, 0.55],
	"tyre": [Color(0.028, 0.030, 0.036), 0.85, 0.0],
	"trim": [Color(0.33, 0.35, 0.39), 0.35, 0.6],
	"headlight": [Color(0.78, 0.80, 0.76), 0.12, 0.4],
	"tail": [Color(0.42, 0.02, 0.02), 0.2, 0.1],
}

static var cut := {}
static var finishes := {}

static func covers(tile: String) -> bool:
	return MODELS.has(tile)

## A model's surfaces as separate meshes, so each can merge with its like. Read from
## the file itself (the .glb is kept, not imported), as the weapons are.
static func pieces(name: String) -> Array:
	if cut.has(name):
		return cut[name]
	var list := []
	cut[name] = list
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(FOLDER + name + ".glb", state) != OK:
		push_error("Cannot read " + FOLDER + name + ".glb")
		return list
	var scene := document.generate_scene(state)
	for found: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var source: Mesh = found.mesh
		for i in source.get_surface_count():
			var single := MeshData.from_arrays(MeshData.of(source, i))
			list.append([source.surface_get_material(i).resource_name, single])
	scene.free()
	if list.is_empty():
		push_error("No meshes in " + FOLDER + name + ".glb")
	return list

static func finish(name: String, colour: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var key := [name, colour, roughness, metallic]
	if not finishes.has(key):
		var made := Kinds.standard()
		made.albedo_color = colour
		made.roughness = roughness
		made.metallic = metallic
		finishes[key] = made
	return finishes[key]

static func apply(map, tile: String, parts: Array, at: Vector3, side: float, shadows: bool) -> void:
	var paint := "carpaint"
	var body: StaticBody3D
	for part: Dictionary in parts:
		# The hidden box is what stops bullets; it also says what colour the car is.
		if part.get("hidden", false):
			paint = str(part["color"])
			map.spawn(part, at + map.vec(part["at"]), side, shadows)
			if part.get("group", "") == "low_cover":
				body = map.host.get_child(map.host.get_child_count() - 1) as StaticBody3D
	for piece: Array in pieces(MODELS[tile]):
		var root := Node3D.new()
		map.attach(root, Vector3(at.x * side, at.y, at.z), map.art)
		var mesh := MeshInstance3D.new()
		mesh.mesh = piece[1]
		if FITTINGS.has(piece[0]):
			var fitting: Array = FITTINGS[piece[0]]
			mesh.material_override = finish(piece[0], fitting[0], fitting[1], fitting[2])
		else:
			mesh.material_override = finish("paint", map.color(paint), 0.28, 0.2)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mesh)
		map.fusable.append(mesh)
		if piece[0] == "glass" and body != null:
			Breakables.mark(map.host, body, {"kind": "car", "glass": piece[1], "art": map.art, "position": Vector3(at.x * side, at.y, at.z)})
