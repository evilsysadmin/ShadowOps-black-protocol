extends RefCounted
# Where a stranger may walk without being challenged. A map lists rectangles
# [x0, z0, x1, z1] under "public", and carves booths and back rooms out of them
# under "private". Anywhere else on a job is restricted.

static func covers(open: Array, closed: Array, at: Vector3) -> bool:
	return any_holds(open, at) and not any_holds(closed, at)

static func any_holds(rects: Array, at: Vector3) -> bool:
	for rect in rects:
		if at.x >= float(rect[0]) and at.z >= float(rect[1]) and at.x <= float(rect[2]) and at.z <= float(rect[3]):
			return true
	return false

static func holds(level: Node, at: Vector3) -> bool:
	if level == null:
		return false
	return covers(level.get_meta("public_zones", []), level.get_meta("private_zones", []), at)
