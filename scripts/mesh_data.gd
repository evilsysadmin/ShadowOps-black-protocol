extends RefCounted
# A copy of each mesh's arrays kept on this side of the graphics card. Asking a
# mesh for them in a browser reads them back from the card and stalls the frame,
# and the game merges meshes while it loads, when police arrive and when a body
# comes to rest. Build meshes through here and nothing is ever read back.

static func keep(mesh: Mesh, surface: int, arrays: Array) -> void:
	mesh.set_meta("arrays%d" % surface, arrays)

# The arrays of one surface; read back once only if nobody kept them.
static func of(mesh: Mesh, surface := 0) -> Array:
	var key := "arrays%d" % surface
	if not mesh.has_meta(key):
		# Built-in shapes can work theirs out again without asking the card.
		var shape := mesh as PrimitiveMesh
		mesh.set_meta(key, shape.get_mesh_arrays() if shape != null else mesh.surface_get_arrays(surface))
	return mesh.get_meta(key)

static func from_arrays(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if arrays[Mesh.ARRAY_VERTEX] == null or (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		return mesh
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	keep(mesh, 0, arrays)
	return mesh

# SurfaceTool.commit(), remembering what went in.
static func commit(tool: SurfaceTool) -> ArrayMesh:
	return from_arrays(tool.commit_to_arrays())

# The first surface of several meshes as one, each moved into place: what
# SurfaceTool.append_from does, without reading anything back.
# `parts` is [[mesh, transform], ...]; a third element paints that part, as a
# vertex colour. A fourth says the paint is a material's colour moved onto the
# vertices, for a material with vertex_color_is_srgb, and whether that material
# showed the colours already there: that shading is light, not paint, so the two
# are mixed as light and stored as paint. If it did not show them, they are
# painted over.
static func merged(parts: Array) -> Array:
	# A shape that came out with no faces at all has nothing to add.
	parts = parts.filter(func(part: Array) -> bool: return (part[0] as Mesh).get_surface_count() > 0)
	var sources: Array = []
	var has_uv := false
	var has_colour := false
	var has_tangent := true
	for part in parts:
		var arrays := of(part[0])
		sources.append(arrays)
		has_uv = has_uv or arrays[Mesh.ARRAY_TEX_UV] != null
		has_colour = has_colour or part.size() > 2 or arrays[Mesh.ARRAY_COLOR] != null
		has_tangent = has_tangent and arrays[Mesh.ARRAY_TANGENT] != null
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	var tangents := PackedFloat32Array()
	var indices := PackedInt32Array()
	for n in parts.size():
		var arrays: Array = sources[n]
		var place: Transform3D = parts[n][1]
		var turn := Transform3D(place.basis, Vector3.ZERO)
		var base := points.size()
		var added: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var count := added.size()
		points.append_array(place * added)
		normals.append_array(turn * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		if has_uv:
			var from := PackedVector2Array()
			if arrays[Mesh.ARRAY_TEX_UV] != null:
				from = arrays[Mesh.ARRAY_TEX_UV]
			from.resize(count)
			uvs.append_array(from)
		if has_colour:
			var tint: Color = parts[n][2] if parts[n].size() > 2 else Color.WHITE
			var from := PackedColorArray()
			if arrays[Mesh.ARRAY_COLOR] != null and (parts[n].size() < 4 or parts[n][3]):
				from = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
				if parts[n].size() > 3:
					var lit := tint.srgb_to_linear()
					for v in from.size():
						from[v] = (from[v] * lit).linear_to_srgb()
				elif tint != Color.WHITE:
					for v in from.size():
						from[v] *= tint
			else:
				from.resize(count)
				from.fill(tint)
			colours.append_array(from)
		if has_tangent:
			var from: PackedFloat32Array = (arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).duplicate()
			for v in count:
				var along := place.basis * Vector3(from[v * 4], from[v * 4 + 1], from[v * 4 + 2])
				from[v * 4] = along.x
				from[v * 4 + 1] = along.y
				from[v * 4 + 2] = along.z
			tangents.append_array(from)
		var own := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			own = arrays[Mesh.ARRAY_INDEX]
		var at := indices.size()
		if own.is_empty():
			indices.resize(at + count)
			for i in count:
				indices[at + i] = base + i
		else:
			indices.resize(at + own.size())
			for i in own.size():
				indices[at + i] = base + own[i]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_INDEX] = indices
	if has_uv:
		out[Mesh.ARRAY_TEX_UV] = uvs
	if has_colour:
		out[Mesh.ARRAY_COLOR] = colours
	if has_tangent:
		out[Mesh.ARRAY_TANGENT] = tangents
	return out
