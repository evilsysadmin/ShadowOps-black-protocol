extends RefCounted
# A body that has stopped moving is some fifty separate little meshes, each its
# own draw call. After a bad night that is most of the frame, so it is baked into
# a handful: everything matt and untextured into one surface, coloured per vertex,
# and the rest one surface per material. A rougher copy takes over at a distance.

# A rough piece keeps about this much of its triangles; the engine draws it in
# place of the full one once an edge this long is under a pixel.
const MeshData = preload("res://scripts/mesh_data.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
const ROUGH_SHARE := 0.3
const ROUGH_EDGE := 0.007
# Smaller pieces are not worth simplifying: doing it costs more than drawing them.
const WORTH_SIMPLIFYING := 600

static var matt: StandardMaterial3D
# [mesh, surface] -> its simplified indices. Only the big shared figure meshes are
# kept here; the little ones are made fresh per figure and are not simplified.
static var rough_cache := {}

static func bake(root: Node3D) -> void:
	if matt == null:
		matt = Kinds.standard()
		Kinds.paint(matt, true)
		matt.roughness = 0.82
	var into := root.global_transform.affine_inverse()
	# Material -> [vertices, normals, uvs, colours, indices, rough indices]
	var groups := {}
	var baked: Array = []
	for piece: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if piece.mesh == null or not piece.is_visible_in_tree() or piece.material_overlay != null:
			continue
		var whole := true
		for surface in piece.mesh.get_surface_count():
			if not piece.get_active_material(surface) is StandardMaterial3D:
				whole = false
		if not whole:
			continue
		var place: Transform3D = into * piece.global_transform
		var turn := Transform3D(place.basis.inverse().transposed(), Vector3.ZERO)
		var mirrored := place.basis.determinant() < 0.0
		for surface in piece.mesh.get_surface_count():
			var material := piece.get_active_material(surface) as StandardMaterial3D
			var plain := material.albedo_texture == null and material.normal_texture == null and material.metallic < 0.05 and not Kinds.glows(material) and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED
			var key: Material = matt if plain else material
			if not groups.has(key):
				groups[key] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedColorArray(), PackedInt32Array(), PackedInt32Array()]
			var group: Array = groups[key]
			var painted: bool = Kinds.painted(material) and Kinds.tinted(material)
			var ready: Array = ready_piece(piece.mesh, surface, material.albedo_color if plain else Color.WHITE, mirrored, painted)
			var base: int = group[0].size()
			group[0].append_array(place * (ready[0] as PackedVector3Array))
			group[1].append_array(turn * (ready[1] as PackedVector3Array))
			group[2].append_array(ready[2])
			group[3].append_array(ready[3])
			for slot in [4, 5]:
				var from: PackedInt32Array = ready[slot]
				var onto: PackedInt32Array = group[slot]
				var at := onto.size()
				onto.resize(at + from.size())
				for i in from.size():
					onto[at + i] = base + from[i]
				group[slot] = onto
		baked.append(piece)
	if baked.is_empty():
		return
	var mesh := ArrayMesh.new()
	for material: Material in groups:
		var group: Array = groups[material]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = group[0]
		arrays[Mesh.ARRAY_NORMAL] = group[1]
		arrays[Mesh.ARRAY_TEX_UV] = group[2]
		if material == matt or Kinds.painted(material as StandardMaterial3D):
			arrays[Mesh.ARRAY_COLOR] = group[3]
		arrays[Mesh.ARRAY_INDEX] = group[4]
		var lods := {}
		if (group[5] as PackedInt32Array).size() < (group[4] as PackedInt32Array).size():
			lods[ROUGH_EDGE] = group[5]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	for piece: MeshInstance3D in baked:
		piece.visible = false
	var corpse := MeshInstance3D.new()
	corpse.name = "Corpse"
	corpse.mesh = mesh
	corpse.set_meta("pieces", baked)
	root.add_child(corpse)

# Back to separate pieces, so a body can be changed. True if it had been baked.
static func unbake(root: Node3D) -> bool:
	var corpse := root.get_node_or_null("Corpse")
	if corpse == null:
		return false
	for piece in corpse.get_meta("pieces", []):
		if is_instance_valid(piece):
			piece.visible = true
	root.remove_child(corpse)
	corpse.queue_free()
	return true

# Simplifying a figure's big meshes takes a tenth of a second the first time:
# better paid while the level loads than as the first body comes to rest.
static func warm(root: Node3D) -> void:
	for piece: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := piece.mesh as ArrayMesh
		if mesh == null:
			continue
		for surface in mesh.get_surface_count():
			if mesh.surface_get_array_index_len(surface) >= WORTH_SIMPLIFYING * 3 and not rough_cache.has([mesh, surface]):
				var source := MeshData.of(mesh, surface)
				rough_cache[[mesh, surface]] = rough_of(mesh, surface, source, source[Mesh.ARRAY_INDEX])

# `painted` pieces already carry their colour on the vertices.
static func ready_piece(mesh: Mesh, surface: int, colour: Color, mirrored: bool, painted := false) -> Array:
	var source := MeshData.of(mesh, surface)
	var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var uvs := PackedVector2Array()
	if source[Mesh.ARRAY_TEX_UV] != null:
		uvs = source[Mesh.ARRAY_TEX_UV]
	uvs.resize(points.size())
	var colours := PackedColorArray()
	colours.resize(points.size())
	colours.fill(colour)
	if painted and source[Mesh.ARRAY_COLOR] != null:
		colours = source[Mesh.ARRAY_COLOR]
	var indices := PackedInt32Array()
	if source[Mesh.ARRAY_INDEX] != null:
		indices = source[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices = PackedInt32Array(range(points.size()))
	var rough := indices
	if indices.size() >= WORTH_SIMPLIFYING * 3:
		var key := [mesh, surface]
		if not rough_cache.has(key):
			rough_cache[key] = rough_of(mesh, surface, source, indices)
		rough = rough_cache[key]
	if mirrored:
		indices = flipped(indices)
		rough = flipped(rough)
	return [points, source[Mesh.ARRAY_NORMAL], uvs, colours, indices, rough]

static func flipped(indices: PackedInt32Array) -> PackedInt32Array:
	var out := indices.duplicate()
	for i in range(0, out.size() - 2, 3):
		out[i + 1] = indices[i + 2]
		out[i + 2] = indices[i + 1]
	return out

# A figure's meshes already carry their far-away versions (worked out at export,
# or put together from those when merged), so pick from them: working them out
# again was most of the wait the first time a level was loaded.
static func rough_of(mesh: Mesh, surface: int, source: Array, indices: PackedInt32Array) -> PackedInt32Array:
	var key := "levels%d" % surface
	if not mesh.has_meta(key):
		return simplified(source, indices)
	var best := indices
	var spare := indices
	for fewer: PackedInt32Array in (mesh.get_meta(key) as Dictionary).values():
		if fewer.size() >= indices.size() * ROUGH_SHARE:
			if fewer.size() < best.size():
				best = fewer
		elif spare == indices or fewer.size() > spare.size():
			spare = fewer
	# None near the share wanted: the finest of the rougher ones will do.
	return best if best != indices else spare

# The coarsest of the engine's own simplifications that is still near the share
# wanted; pieces it cannot simplify are kept as they are.
static func simplified(source: Array, indices: PackedInt32Array) -> PackedInt32Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = source[Mesh.ARRAY_VERTEX]
	arrays[Mesh.ARRAY_NORMAL] = source[Mesh.ARRAY_NORMAL]
	arrays[Mesh.ARRAY_INDEX] = indices
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(25.0, 60.0, [])
	var best := indices
	for level in importer.get_surface_lod_count(0):
		var fewer := importer.get_surface_lod_indices(0, level)
		if fewer.size() >= indices.size() * ROUGH_SHARE and fewer.size() < best.size():
			best = fewer
	return best
