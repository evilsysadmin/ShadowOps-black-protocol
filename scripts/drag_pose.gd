extends RefCounted
# Where the limbs of a downed man go while he is being dragged, and as he is set
# down. The ragdoll's bodies are frozen and placed by hand along its own joints:
# on his back, head toward whoever has him, arms up to their hands, heels on the
# floor. A pose is {segment name: Transform3D in the world}.

# Child, its parent: parents first, so each is placed before what hangs from it.
const ORDER := [["torso", "hips"], ["head", "torso"], ["upper_arm_l", "torso"], ["upper_arm_r", "torso"],
	["forearm_l", "upper_arm_l"], ["forearm_r", "upper_arm_r"], ["thigh_l", "hips"], ["thigh_r", "hips"],
	["shin_l", "thigh_l"], ["shin_r", "thigh_r"]]
# How high the hips ride, and where the hauling hands are from them.
const HIPS_HIGH := 0.17
const HIPS_LOW := 0.13
const GRIP_AHEAD := 1.05
const GRIP_HEIGHT := 0.62

# The frame of a man lying on his back with his head toward "ahead", his spine
# raised "pitch" from the floor: y up the spine, -z out of his chest.
static func lying(ahead: Vector3, pitch: float) -> Basis:
	var y := (ahead * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
	var x := Vector3.UP.cross(ahead).normalized()
	return Basis(x, y, x.cross(y))

# A limb hangs down its own -y: this points it along "way".
static func toward(way: Vector3, side: Vector3) -> Basis:
	var y := -way.normalized()
	var x := (side - y * side.dot(y)).normalized()
	return Basis(x, y, x.cross(y))

# "at" is the floor under his hips, "ahead" the level way from him to whoever
# hauls, "clock" the ground covered, which sets the loose parts swinging.
static func hauled(offsets: Dictionary, at: Vector3, ahead: Vector3, clock: float) -> Dictionary:
	var sway := sin(clock * 5.2)
	var hips := at + Vector3.UP * HIPS_HIGH
	var grip := at + ahead * GRIP_AHEAD + Vector3.UP * GRIP_HEIGHT
	var side := Vector3.UP.cross(ahead).normalized()
	var bases := {
		"hips": lying(ahead, 0.22).rotated(ahead, sway * 0.035),
		"torso": lying(ahead, 0.52).rotated(ahead, sway * 0.06),
		# Lolling back between his own arms.
		"head": lying(ahead, 0.10).rotated(ahead, -sway * 0.16),
	}
	var pose := {"hips": Transform3D(bases["hips"], hips)}
	for link: Array in ORDER:
		var part: String = link[0]
		var parent: Transform3D = pose[link[1]]
		var origin := parent.origin + parent.basis * (offsets[part] as Vector3)
		var basis: Basis
		if bases.has(part):
			basis = bases[part]
		elif part.begins_with("upper_arm") or part.begins_with("forearm"):
			# Each arm reaches for its own wrist, a little apart.
			var mine := grip + side * (0.09 if part.ends_with("_r") else -0.09)
			basis = toward(mine - origin, side)
		else:
			var left := part.ends_with("_l")
			var lag := sin(clock * 5.2 + (0.0 if left else 2.1))
			var drop := -0.14 if part.begins_with("thigh") else -0.05
			var way := (-ahead + Vector3.UP * drop).rotated(Vector3.UP, (0.09 if left else -0.09) + lag * 0.045)
			basis = toward(way, side)
		pose[part] = Transform3D(basis, origin)
	return pose

# Let go of: flat on his back, arms where they fell.
static func laid(offsets: Dictionary, at: Vector3, ahead: Vector3) -> Dictionary:
	var side := Vector3.UP.cross(ahead).normalized()
	var pose := {"hips": Transform3D(lying(ahead, 0.0), at + Vector3.UP * HIPS_LOW)}
	for link: Array in ORDER:
		var part: String = link[0]
		var parent: Transform3D = pose[link[1]]
		var origin := parent.origin + parent.basis * (offsets[part] as Vector3)
		origin.y = maxf(origin.y, at.y + 0.06)
		var basis := lying(ahead, 0.0)
		var left := part.ends_with("_l")
		if part == "head":
			basis = lying(ahead, 0.0).rotated(ahead, 0.55)
		elif part.begins_with("upper_arm") or part.begins_with("forearm"):
			var out := side * (-1.0 if left else 1.0)
			var reach := ahead * (0.45 if left else -0.75) + out * (0.9 if part.begins_with("upper_arm") else 0.5)
			basis = toward(Vector3(reach.x, -0.05, reach.z), side)
		elif part.begins_with("thigh") or part.begins_with("shin"):
			basis = toward((-ahead).rotated(Vector3.UP, 0.14 if left else -0.14), side)
		pose[part] = Transform3D(basis, origin)
	return pose

static func apply(root: Node3D, pose: Dictionary) -> void:
	for part: String in pose:
		(root.get_node(part) as Node3D).global_transform = pose[part]

static func read(root: Node3D) -> Dictionary:
	var pose := {"hips": (root.get_node("hips") as Node3D).global_transform}
	for link: Array in ORDER:
		pose[link[0]] = (root.get_node(link[0]) as Node3D).global_transform
	return pose

static func between(from: Dictionary, to: Dictionary, share: float) -> Dictionary:
	var pose := {}
	var t := smoothstep(0.0, 1.0, clampf(share, 0.0, 1.0))
	for part: String in to:
		pose[part] = (from[part] as Transform3D).interpolate_with(to[part], t)
	return pose
