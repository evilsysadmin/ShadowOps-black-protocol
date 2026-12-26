extends RefCounted
# Original procedural geometry that avoids raw primitives: chamfered boxes that
# catch light on their edges.

const BEVEL := 0.022
const MeshData = preload("res://scripts/mesh_data.gd")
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
	return MeshData.commit(tool)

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

# A body lofted along z: each section is [z, half_width, y_bottom, y_top, corner_radius]
# and becomes a rounded rectangle; consecutive sections are skinned together and the
# two ends are capped. Smooth along the sides, flat on the caps. Car bodies, hulls.
static func loft(sections: Array, corner_segments := 3) -> ArrayMesh:
	var rings: Array = []
	var centres: Array[Vector3] = []
	for section in sections:
		var z := float(section[0])
		var hw := float(section[1])
		var y0 := float(section[2])
		var y1 := float(section[3])
		var r := minf(float(section[4]), minf(hw, (y1 - y0) * 0.5) - 0.0005)
		r = maxf(r, 0.0005)
		var ring: Array[Vector3] = []
		# Corners counter-clockwise from the lower right.
		var corner_centres := [Vector2(hw - r, y0 + r), Vector2(-(hw - r), y0 + r), Vector2(-(hw - r), y1 - r), Vector2(hw - r, y1 - r)]
		# Order: lower right (−90°→0), upper right (0→90), upper left (90→180), lower left (180→270)
		var order := [0, 3, 2, 1]
		var from_angles := [-PI * 0.5, 0.0, PI * 0.5, PI]
		for k in range(4):
			var centre: Vector2 = corner_centres[order[k]]
			for step in range(corner_segments + 1):
				var angle: float = from_angles[k] + (PI * 0.5) * float(step) / float(corner_segments)
				ring.append(Vector3(centre.x + cos(angle) * r, centre.y + sin(angle) * r, z))
		rings.append(ring)
		centres.append(Vector3(0.0, (y0 + y1) * 0.5, z))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	var count: int = (rings[0] as Array).size()
	for s in range(rings.size() - 1):
		var a: Array = rings[s]
		var b: Array = rings[s + 1]
		var centre := (centres[s] + centres[s + 1]) * 0.5
		for i in range(count):
			var j := (i + 1) % count
			loft_triangle(tool, a[i], a[j], b[j], centre)
			loft_triangle(tool, a[i], b[j], b[i], centre)
	tool.set_smooth_group(-1)
	for end in range(2):
		var ring: Array = rings[0] if end == 0 else rings[rings.size() - 1]
		var centre: Vector3 = centres[0] if end == 0 else centres[centres.size() - 1]
		var outward := centre + Vector3(0, 0, -1.0 if end == 0 else 1.0)
		for i in range(count):
			loft_triangle(tool, ring[i], ring[(i + 1) % count], centre, outward, true)
	tool.generate_normals()
	return MeshData.commit(tool)

# Godot front faces wind clockwise seen from outside, so the geometric normal
# (counter-clockwise rule) must point inward; "outward" is a point beyond the face.
static func loft_triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3, cap := false) -> void:
	var cross := (b - a).cross(c - a)
	var mid := (a + b + c) / 3.0
	var out := (inside - mid) if cap else (mid - inside)
	if cross.dot(out) > 0.0:
		var swap := b
		b = c
		c = swap
	tool.add_vertex(a)
	tool.add_vertex(b)
	tool.add_vertex(c)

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
	return MeshData.commit(tool)

# A turned shape: "profile" is [[radius, height], ...] from bottom to top, swept
# round the vertical axis. Smooth where the profile bends gently, hard where it
# turns sharply (repeat a point to make a crisp ring). End the profile on the axis
# (radius 0) to close it. Lamp posts, stools, pedestals, bowls, shades.
const LATHE_CREASE := 0.55
# A stuffed thing: a box with everything rounded off (a smaller "boxy" squares it
# up) and a few creases. Pillows, bags, mattresses.
static func cushion(size: Vector3, boxy := 0.4, creases := 0.0, seed_value := 1) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 5.0
	var rings := 10
	var around := 18
	var half := size * 0.5
	var points: Array[Vector3] = []
	for i in range(rings + 1):
		var lat := -PI * 0.5 + PI * float(i) / rings
		for j in range(around + 1):
			var lon := TAU * float(j % around) / around
			var point := Vector3(bulge(cos(lat), boxy) * bulge(cos(lon), boxy) * half.x, bulge(sin(lat), boxy) * half.y, bulge(cos(lat), boxy) * bulge(sin(lon), boxy) * half.z)
			points.append(point * (1.0 + noise.get_noise_3dv(point) * creases))
	return grid_mesh(points, around + 1)

static func bulge(value: float, power: float) -> float:
	return signf(value) * pow(absf(value), power)

# A cloth laid over something "w" by "d": flat and rumpled on top, hanging
# "drop" down past the edges named in "sides" (x, z: -1, 1 or 0 for both).
static func drape(w: float, d: float, drop: float, rumple := 0.02, seed_value := 1, hang_x := true, hang_z := true) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 3.2
	var out_x := drop if hang_x else 0.0
	var out_z := drop if hang_z else 0.0
	var columns := 18
	var rows := 24
	var points: Array[Vector3] = []
	for i in range(rows + 1):
		var v := lerpf(-d * 0.5 - out_z, d * 0.5 + out_z, float(i) / rows)
		for j in range(columns + 1):
			var u := lerpf(-w * 0.5 - out_x, w * 0.5 + out_x, float(j) / columns)
			var past_x := maxf(absf(u) - w * 0.5, 0.0)
			var past_z := maxf(absf(v) - d * 0.5, 0.0)
			var past := maxf(past_x, past_z)
			# Over the edge it falls, standing a little proud in folds.
			var fold := noise.get_noise_2d(u * 2.4, v * 2.4)
			var point := Vector3(signf(u) * minf(absf(u), w * 0.5 + 0.012 + absf(fold) * past * 0.35), -past, signf(v) * minf(absf(v), d * 0.5 + 0.012 + absf(fold) * past * 0.35))
			point.y += (absf(noise.get_noise_2d(u, v)) * 2.0 + noise.get_noise_2d(u * 3.0, v * 3.0) * 0.6) * rumple * (1.0 if past == 0.0 else 0.4)
			points.append(point)
	return grid_mesh(points, columns + 1)

# A smooth-shaded sheet from rows of points, seen from the outside.
static func grid_mesh(points: Array[Vector3], across: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for point in points:
		tool.set_uv(Vector2(point.x, point.z))
		tool.add_vertex(point)
	for row in range(points.size() / across - 1):
		for column in range(across - 1):
			var a := row * across + column
			var b := a + 1
			var c := a + across
			var d := c + 1
			for index in [a, b, c, b, d, c]:
				tool.add_index(index)
	tool.generate_normals()
	return MeshData.commit(tool)

static func lathe(profile: Array, segments := 14) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := profile.size() - 1
	var normals: Array[Vector2] = []
	for i in range(count):
		var d := Vector2(float(profile[i + 1][0]) - float(profile[i][0]), float(profile[i + 1][1]) - float(profile[i][1]))
		normals.append(Vector2(d.y, -d.x).normalized() if d.length() > 0.00001 else Vector2.RIGHT)
	for i in range(count):
		var near := [i, i + 1]
		var edge_normals: Array[Vector2] = []
		for end in range(2):
			var n := normals[i]
			var other := i - 1 if end == 0 else i + 1
			if other >= 0 and other < count and normals[other].dot(n) > LATHE_CREASE:
				n = (n + normals[other]).normalized()
			edge_normals.append(n)
		for step in range(segments):
			var a0 := TAU * float(step) / float(segments)
			var a1 := TAU * float(step + 1) / float(segments)
			var corners := []
			for pair in [[0, a0], [0, a1], [1, a1], [1, a0]]:
				var point: Array = profile[near[pair[0]]]
				var angle: float = pair[1]
				var radius := float(point[0])
				var normal2: Vector2 = edge_normals[pair[0]]
				corners.append([
					Vector3(cos(angle) * radius, float(point[1]), sin(angle) * radius),
					Vector3(cos(angle) * normal2.x, normal2.y, sin(angle) * normal2.x),
				])
			for tri in [[0, 1, 2], [0, 2, 3]]:
				var a: Array = corners[tri[0]]
				var b: Array = corners[tri[1]]
				var c: Array = corners[tri[2]]
				var flat: Vector3 = ((b[0] - a[0]) as Vector3).cross((c[0] - a[0]) as Vector3)
				if flat.length_squared() < 1e-10:
					continue
				var order := [a, b, c]
				if flat.dot(a[1] + b[1] + c[1]) > 0.0:
					order = [a, c, b]
				for vertex in order:
					tool.set_normal(vertex[1])
					tool.add_vertex(vertex[0])
	return MeshData.commit(tool)
