extends RefCounted
# Original procedural geometry that avoids raw primitives: chamfered boxes that
# catch light on their edges.

const BEVEL := 0.022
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

# A clump of small leaf cards filling a box or a cone, as one mesh. Seeded by its
# size, so the same plant comes out every run.
static func foliage(size: Vector3, form := "box") -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = hash([size, form])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := int(clampf((size.x * size.y + size.z * size.y + size.x * size.z) * 170.0, 80.0, 1600.0))
	for i in range(count):
		var at := Vector3(random.randf() - 0.5, random.randf() - 0.5, random.randf() - 0.5)
		# Crowd the leaves toward the surface, where they can be seen.
		var reach := maxf(absf(at.x), maxf(absf(at.y), absf(at.z)))
		at *= lerpf(1.0, 0.5 / maxf(reach, 0.01), random.randf() * 0.7)
		if form == "cone":
			var taper := clampf(0.5 - at.y, 0.08, 1.0)
			at.x *= taper
			at.z *= taper
		at *= size
		var outward := (at / size + Vector3(0, 0.25, 0)).normalized()
		var side := outward.cross(Vector3(random.randf() - 0.5, random.randf() - 0.5, random.randf() - 0.5)).normalized()
		var along := outward.cross(side).normalized()
		var long := random.randf_range(0.06, 0.11)
		var shade := random.randf_range(0.65, 1.2)
		tool.set_color(Color(shade, shade, shade))
		for corner in [at - along * long, at + side * long * 0.55, at + along * long, at - along * long, at + along * long, at - side * long * 0.55]:
			tool.set_normal(outward)
			tool.add_vertex(corner)
	return tool.commit()
