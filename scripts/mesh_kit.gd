extends RefCounted
# Original procedural geometry that avoids raw primitives: chamfered boxes that
# catch light on their edges and smooth lofted forms for bodies.

const BEVEL := 0.022
const SIDES := 18
# Below 1.0 squares off the cross-section, so torsos are not tubes.
const ROUNDNESS := 0.82

static func beveled_box(size: Vector3, bevel := BEVEL) -> ArrayMesh:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.45)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Three vertices per corner, each carrying its face normal; the strips
	# between them interpolate into a rounded-looking edge.
	var points := {}
	for x in [-1, 1]:
		for y in [-1, 1]:
			for z in [-1, 1]:
				var s := Vector3(x, y, z)
				for axis in range(3):
					var p := s * (h - Vector3(b, b, b))
					p[axis] = s[axis] * h[axis]
					var n := Vector3.ZERO
					n[axis] = s[axis]
					points[[x, y, z, axis]] = [p, n]
	for axis in range(3):
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side in [-1, 1]:
			var face := []
			for pair in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var key := [0, 0, 0, axis]
				key[axis] = side
				key[u] = pair[0]
				key[v] = pair[1]
				face.append(points[key])
			add_quad(tool, face)
		# Edges running along this axis join the two neighbouring faces.
		for a in [-1, 1]:
			for c in [-1, 1]:
				var low := [0, 0, 0, u]
				low[axis] = -1
				low[u] = a
				low[v] = c
				var high := low.duplicate()
				high[axis] = 1
				var other_high := high.duplicate()
				other_high[3] = v
				var other_low := low.duplicate()
				other_low[3] = v
				add_quad(tool, [points[low], points[high], points[other_high], points[other_low]])
	for x in [-1, 1]:
		for y in [-1, 1]:
			for z in [-1, 1]:
				add_triangle(tool, points[[x, y, z, 0]], points[[x, y, z, 1]], points[[x, y, z, 2]])
	return tool.commit()

static func add_quad(tool: SurfaceTool, corners: Array) -> void:
	add_triangle(tool, corners[0], corners[1], corners[2])
	add_triangle(tool, corners[0], corners[2], corners[3])

# The solid is convex and centred, which is enough to orient every triangle
# (Godot front faces wind clockwise seen from outside).
static func add_triangle(tool: SurfaceTool, a: Array, b: Array, c: Array) -> void:
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var pc: Vector3 = c[0]
	var order := [a, b, c]
	if (pb - pa).cross(pc - pa).dot(pa + pb + pc) > 0.0:
		order = [a, c, b]
	for vertex in order:
		tool.set_normal(vertex[1])
		tool.add_vertex(vertex[0])

# Rings run top to bottom as [y, half_width, half_depth, z_offset].
static func loft(rings: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in rings:
		for i in range(SIDES):
			var angle := TAU * float(i) / float(SIDES)
			var c := cos(angle)
			var s := sin(angle)
			var x: float = signf(c) * pow(absf(c), ROUNDNESS) * ring[1]
			var z: float = signf(s) * pow(absf(s), ROUNDNESS) * ring[2] + ring[3]
			tool.add_vertex(Vector3(x, ring[0], z))
	var top := rings.size() * SIDES
	tool.add_vertex(Vector3(0, rings[0][0], rings[0][3]))
	tool.add_vertex(Vector3(0, rings[-1][0], rings[-1][3]))
	for r in range(rings.size() - 1):
		for i in range(SIDES):
			var j := (i + 1) % SIDES
			var a := r * SIDES + i
			var b := r * SIDES + j
			var d := a + SIDES
			var e := b + SIDES
			for index in [a, d, b, b, d, e]:
				tool.add_index(index)
	var last := (rings.size() - 1) * SIDES
	for i in range(SIDES):
		var j := (i + 1) % SIDES
		for index in [top, i, j, top + 1, last + j, last + i]:
			tool.add_index(index)
	tool.generate_normals()
	return tool.commit()
