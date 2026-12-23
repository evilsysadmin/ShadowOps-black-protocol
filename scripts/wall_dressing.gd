extends RefCounted
# Life on the outdoor walls: plinth and coping, pilasters, and in the bays
# between them lanterns, drainpipes, posters, vents and cable runs. Render-only.
# A lantern is painted light, not a lamp (the renderer has no budget for dozens
# more), so it hides nobody and betrays nobody, but it can be shot out. Placed
# from a hash of the spot, so a level looks the same every visit.

# Wall colours that only ever face the weather.
const OUTDOOR := ["brick", "facade", "corrugated", "corrugated_blue", "plaster", "stone", "stucco"]
# A private estate grows things on its walls where a street pastes posters.
const ESTATE := ["stucco", "stone"]
const BAY := 5.0
const FACE_PROBE := 0.8
const LANTERN_HEIGHT := 2.65
const LANTERN_GLOW := Color(1.0, 0.74, 0.42)
const POSTERS := ["paper", "wine", "teal", "cardboard", "ivory"]

# walls: {from: Vector3, to: Vector3, height, thickness, color, doors: [[a, b]]},
# "from" to "to" along x or z; door spans are measured along that axis.
static func apply(map, walls: Array, interiors: Array, signs: Array) -> void:
	for run in walls:
		var from: Vector3 = run["from"]
		var to: Vector3 = run["to"]
		var length := from.distance_to(to)
		if length < 1.5 or float(run["height"]) < 2.6 or not str(run["color"]) in OUTDOOR:
			continue
		var along := (to - from) / length
		var normal := Vector3(along.z, 0.0, -along.x)
		var faces: Array = []
		for side in [1.0, -1.0]:
			var face: Vector3 = normal * side
			var probe: Vector3 = (from + to) * 0.5 + face * (float(run["thickness"]) * 0.5 + FACE_PROBE)
			if not covered(probe, interiors):
				faces.append(face)
		if faces.is_empty():
			continue
		if float(run["height"]) <= 5.0:
			strip(map, run, along, 0.0, length, float(run["height"]) + 0.06, 0.12, Vector3.ZERO, float(run["thickness"]) + 0.12, "stone")
		for face in faces:
			dress(map, run, along, face, length, signs)

static func covered(at: Vector3, interiors: Array) -> bool:
	for box in interiors:
		if Rect2(Vector2(box[0], box[1]), Vector2(box[2] - box[0], box[3] - box[1])).abs().has_point(Vector2(at.x, at.z)):
			return true
	return false

# Distance along the run of its doorways, as [from, to] measured from its start.
static func openings(run: Dictionary, along: Vector3) -> Array:
	var from: Vector3 = run["from"]
	var found: Array = []
	for door in run["doors"]:
		var a: float = (door[0] - from.x) * along.x if absf(along.x) > 0.5 else (door[0] - from.z) * along.z
		var b: float = (door[1] - from.x) * along.x if absf(along.x) > 0.5 else (door[1] - from.z) * along.z
		found.append([minf(a, b), maxf(a, b)])
	found.sort_custom(func(a, b): return a[0] < b[0])
	return found

static func blocked(run: Dictionary, along: Vector3, start: float, end: float) -> bool:
	for door in openings(run, along):
		if start < door[1] and end > door[0]:
			return true
	return false

# A box on the wall: "distance" along the run, "off" out from it.
static func piece(map, run: Dictionary, along: Vector3, distance: float, height: float, off: Vector3, size: Vector3, color: String, extra := {}) -> void:
	var at: Vector3 = run["from"] + along * distance + Vector3(0.0, height, 0.0) + off
	var turned := absf(along.x) < 0.5
	var part := {"box": [size.z if turned else size.x, size.y, size.x if turned else size.z], "color": color, "art": true}
	part.merge(extra)
	map.spawn(part, at, 1.0, false)

# A long low band, cut into lengths short enough to be fused.
static func strip(map, run: Dictionary, along: Vector3, start: float, end: float, height: float, tall: float, off: Vector3, deep: float, color: String) -> void:
	var cursor := start
	while cursor < end - 0.01:
		var next := minf(cursor + BAY, end)
		piece(map, run, along, (cursor + next) * 0.5, height, off, Vector3(next - cursor, tall, deep), color)
		cursor = next

static func dress(map, run: Dictionary, along: Vector3, face: Vector3, length: float, signs: Array) -> void:
	var half := float(run["thickness"]) * 0.5
	var height := float(run["height"])
	var cursor := 0.0
	for door in openings(run, along) + [[length, length]]:
		if door[0] - cursor > 0.05:
			strip(map, run, along, cursor, door[0], 0.19, 0.38, face * (half + 0.025), 0.05, "stone")
		cursor = maxf(cursor, door[1])
	var at := 0.0
	while at < length - 0.5:
		var centre := minf(at + BAY * 0.5, (at + length) * 0.5)
		var post: Vector3 = run["from"] + along * (at + 0.17) + face * half
		if not blocked(run, along, at - 0.4, at + 0.4) and not near_sign(post, signs, 2.0):
			piece(map, run, along, at + 0.17, height * 0.5, face * (half + 0.045), Vector3(0.34, height, 0.09), "stone")
		at += BAY
		var room := minf(BAY, length - (at - BAY))
		if room < 3.0 or blocked(run, along, centre - 1.2, centre + 1.2):
			continue
		var spot: Vector3 = run["from"] + along * centre + face * half
		if near_sign(spot, signs):
			continue
		var roll := posmod(hash(Vector2i(roundi(spot.x * 3.0 + face.x * 7.0), roundi(spot.z * 3.0 + face.z * 7.0))), 100)
		if roll < 22:
			lantern(map, run, along, face, centre, half)
		elif roll < 36:
			drainpipe(map, run, along, face, centre, half, height)
		elif roll < 54:
			if map.palette.has("stucco") and str(run["color"]) in ESTATE:
				ivy(map, run, along, face, centre, half, height, roll)
			else:
				posters(map, run, along, face, centre, half, roll)
		elif roll < 68:
			vent(map, run, along, face, centre, half)
		elif roll < 80:
			cables(map, run, along, face, centre, half, height)

static func near_sign(spot: Vector3, signs: Array, clear := 2.8) -> bool:
	for at: Vector3 in signs:
		if Vector2(at.x - spot.x, at.z - spot.z).length() < clear:
			return true
	return false

static func lantern(map, run: Dictionary, along: Vector3, face: Vector3, centre: float, half: float) -> void:
	var out := face * (half + 0.2)
	piece(map, run, along, centre, LANTERN_HEIGHT + 0.06, face * (half + 0.09), Vector3(0.05, 0.05, 0.18), "gunmetal")
	piece(map, run, along, centre, LANTERN_HEIGHT + 0.17, out, Vector3(0.27, 0.06, 0.25), "gunmetal")
	piece(map, run, along, centre, LANTERN_HEIGHT - 0.16, out, Vector3(0.14, 0.05, 0.12), "gunmetal")
	var at: Vector3 = run["from"] + along * centre + out + Vector3(0.0, LANTERN_HEIGHT, 0.0)
	map.wall_lamp(at, face, LANTERN_GLOW)
	piece(map, run, along, centre, LANTERN_HEIGHT, out, Vector3(0.18, 0.27, 0.15), "warm", {"glow": true})

static func drainpipe(map, run: Dictionary, along: Vector3, face: Vector3, centre: float, half: float, height: float) -> void:
	piece(map, run, along, centre, height * 0.5, face * (half + 0.09), Vector3(0.11, height, 0.11), "pipe")
	for level in [0.5, height * 0.55, height - 0.35]:
		piece(map, run, along, centre, level, face * (half + 0.055), Vector3(0.2, 0.07, 0.11), "gunmetal")
	piece(map, run, along, centre, height - 0.12, face * (half + 0.12), Vector3(0.24, 0.2, 0.22), "gunmetal")

static func posters(map, run: Dictionary, along: Vector3, face: Vector3, centre: float, half: float, roll: int) -> void:
	for i in 2 + roll % 2:
		var shift := (float(i) - 1.0) * 0.66
		var lift := 1.55 + float((roll + i * 5) % 7) * 0.035
		var tone: String = POSTERS[(roll + i * 3) % POSTERS.size()]
		piece(map, run, along, centre + shift, lift, face * (half + 0.008), Vector3(0.56, 0.78, 0.012), tone)
		piece(map, run, along, centre + shift, lift + 0.2, face * (half + 0.017), Vector3(0.42, 0.14, 0.006), "dark" if tone in ["paper", "ivory", "cardboard"] else "ivory")
		for line in 3:
			piece(map, run, along, centre + shift, lift - 0.05 - float(line) * 0.09, face * (half + 0.017), Vector3(0.4 - float(line) * 0.07, 0.025, 0.006), "gunmetal")

# A climber that has had a few summers: thick at the foot, straggling upward.
static func ivy(map, run: Dictionary, along: Vector3, face: Vector3, centre: float, half: float, height: float, roll: int) -> void:
	var tones := ["green", "lawn", "green"]
	var reach := minf(height - 0.2, 2.9)
	for i in 190:
		var seed := absi(hash(Vector2i(roll * 131 + i, roundi(centre * 7.0))))
		var up := pow(float(seed % 1000) / 1000.0, 1.6)
		var across := (float((seed / 1000) % 1000) / 1000.0 - 0.5) * 2.6 * (1.0 - up * 0.65)
		var size := 0.12 + float((seed / 7) % 5) * 0.022
		piece(map, run, along, centre + across, 0.12 + up * reach, face * (half + 0.02 + float(seed % 4) * 0.012), Vector3(size, size * 0.55, 0.014), tones[seed % tones.size()])
		var leaf := map.art.get_child(map.art.get_child_count() - 1) as Node3D
		leaf.rotate(face.normalized(), float(seed % 157) * 0.02 - 1.57)

static func vent(map, run: Dictionary, along: Vector3, face: Vector3, centre: float, half: float) -> void:
	piece(map, run, along, centre, 2.3, face * (half + 0.14), Vector3(0.82, 0.52, 0.28), "steel")
	for slat in 4:
		piece(map, run, along, centre, 2.15 + float(slat) * 0.1, face * (half + 0.29), Vector3(0.66, 0.035, 0.02), "gunmetal")
	piece(map, run, along, centre + 0.3, 1.45, face * (half + 0.03), Vector3(0.05, 1.2, 0.05), "gunmetal")

static func cables(map, run: Dictionary, along: Vector3, face: Vector3, centre: float, half: float, height: float) -> void:
	var high := minf(height - 0.55, 3.2)
	piece(map, run, along, centre, high, face * (half + 0.03), Vector3(3.4, 0.045, 0.045), "gunmetal")
	piece(map, run, along, centre - 0.6, (high + 1.5) * 0.5, face * (half + 0.03), Vector3(0.045, high - 1.5, 0.045), "gunmetal")
	piece(map, run, along, centre - 0.6, 1.35, face * (half + 0.075), Vector3(0.42, 0.55, 0.15), "cabinet")
	piece(map, run, along, centre - 0.5, 1.4, face * (half + 0.155), Vector3(0.05, 0.12, 0.012), "brass")
