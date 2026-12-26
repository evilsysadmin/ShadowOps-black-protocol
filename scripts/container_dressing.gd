extends RefCounted
# What makes a ribbed block read as a shipping container: the steel frame and
# corner castings, door gear, stencilled numbers and rust. Render-only, and
# chosen from a hash of where it stands so the yard looks the same every visit.

const LENGTH := 6.0
const HEIGHT := 2.6
const DEPTH := 2.4
# The painted skin of the ribbed sides, just proud of the ribs.
const SKIN := 1.262
const READ_RANGE := 40.0
# Invented carriers.
const OWNERS := ["VRGU", "KSTU", "NDHU", "OMRU", "TLXU"]
const LINES := ["NORDHAV", "KESTREL", "VARGA LINES", "OMERTA"]

# "tile" is container_x_<colour> or container_z_<colour>; the doors are on the
# +x or +z end.
static func apply(map, tile: String, at: Vector3, side: float) -> void:
	var turned := tile.begins_with("container_z_")
	var origin := Vector3(at.x * side, at.y, at.z)
	var roll := absi(hash(Vector3i(roundi(origin.x * 2.0), roundi(origin.y * 2.0), roundi(origin.z * 2.0))))
	# x runs along the container, z across it.
	var put := func(x: float, y: float, z: float, long: float, tall: float, deep: float, color: String) -> void:
		var offset := Vector3(z, y, x) if turned else Vector3(x, y, z)
		var size := [deep, tall, long] if turned else [long, tall, deep]
		map.spawn({"box": size, "color": color, "art": true}, origin + offset, 1.0, false)
	var end := LENGTH * 0.5
	var flank := DEPTH * 0.5
	for x in [-end + 0.06, end - 0.06]:
		for z in [-flank + 0.06, flank - 0.06]:
			put.call(x, HEIGHT * 0.5, z, 0.16, HEIGHT, 0.16, "container_dark")
			for y in [0.09, HEIGHT - 0.03]:
				put.call(x, y, z, 0.21, 0.17, 0.21, "gunmetal")
	for face in [-1.0, 1.0]:
		for y in [0.09, HEIGHT - 0.08]:
			put.call(0.0, y, face * (flank + 0.035), LENGTH, 0.15, 0.05, "container_dark")
		stencil(map, origin, turned, face, absi(roll + int(face) * 7919))
		# Rust bleeding down from the top rail.
		for i in 2 + (roll >> 3) % 3:
			var spot := -2.4 + float((roll >> (i * 4)) % 48) * 0.1
			var drop := 0.35 + float((roll >> (i * 3)) % 9) * 0.09
			put.call(spot, HEIGHT - 0.16 - drop * 0.5, face * (flank + 0.047), 0.035 + float(i % 2) * 0.03, drop, 0.008, "rust")
	# Door gear: two more rods, their keepers and handles, and the plate.
	for z in [-0.82, 0.82]:
		put.call(end + 0.05, HEIGHT * 0.5, z, 0.05, HEIGHT - 0.35, 0.045, "steel")
		put.call(end + 0.07, 1.05, z * 0.72, 0.035, 0.05, 0.42, "steel")
	for z in [-0.82, -0.18, 0.18, 0.82]:
		for y in [0.3, HEIGHT - 0.3]:
			put.call(end + 0.075, y, z, 0.04, 0.09, 0.11, "gunmetal")
	put.call(end + 0.05, 1.82, 0.5, 0.012, 0.4, 0.3, "ivory")
	for line in 4:
		put.call(end + 0.058, 1.95 - float(line) * 0.09, 0.5, 0.006, 0.025, 0.22 - float(line % 2) * 0.07, "container_dark")
	if roll % 3 == 0:
		put.call(end + 0.05, 0.55, 0.0, 0.012, 0.14, 1.9, "hazard")

# The owner's code and number on each side, and on some the line's name across
# it. Real lettering, lit like the steel it is painted on, and dropped at range.
static func stencil(map, origin: Vector3, turned: bool, face: float, roll: int) -> void:
	var code := "%s %03d %03d %d" % [OWNERS[roll % OWNERS.size()], (roll >> 2) % 1000, (roll >> 7) % 1000, roll % 10]
	lettering(map, origin, turned, face, Vector2(1.5 * face, 1.98), code, 44)
	if posmod(roll, 4) == 0:
		lettering(map, origin, turned, face, Vector2(-0.7 * face, 1.25), LINES[(roll >> 4) % LINES.size()], 110)

static func lettering(map, origin: Vector3, turned: bool, face: float, spot: Vector2, text: String, size: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.004
	label.modulate = Color(0.82, 0.80, 0.72)
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.visibility_range_end = READ_RANGE
	var offset := Vector3(face * SKIN, spot.y, spot.x) if turned else Vector3(spot.x, spot.y, face * SKIN)
	label.rotation.y = (PI * 0.5 * face) if turned else (0.0 if face > 0.0 else PI)
	map.attach(label, origin + offset, map.art)
	label.add_to_group("container_lettering")
