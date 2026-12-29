extends RefCounted
# A running stride, keyed by hand after the joint angles of human runners.
# "turn" counts one leg's cycle from its landing; the other side is half a
# cycle later. The planted part of the stride is solved on the floor by the rig;
# these keys shape everything that moves through the air.

# The recovery leg at even steps from toe-off to the next landing, in degrees:
# the thigh from vertical (forward positive) and how far the knee is folded.
# The heel comes up under the seat, the knee drives through, the shin reaches.
const SWING_THIGH := [-18.0, -24.0, -6.0, 22.0, 44.0, 52.0, 43.0, 30.0]
const SWING_KNEE := [28.0, 70.0, 108.0, 116.0, 96.0, 62.0, 32.0, 22.0]
# The ankle against the shin through the same recovery, in radians, between the
# pose it leaves the floor with and the one it lands with.
const SWING_ANKLE := [-0.34, -0.30, -0.08]

# Lean of the trunk and its turn against the hips, radians.
const LEAN := 0.31
const LEAN_PULSE := 0.055
const TWIST := 0.34
# The hips turn against the shoulders, and the trunk sways over each landing.
const HIP_TWIST := 0.11
const SWAY := 0.055
# Rise and fall of the hips: lowest over the planted foot, highest in the air.
const SINK := 0.048
# Upper arm from vertical in the world, and the elbow that goes with it.
const ARM_MIDDLE := -0.12
const ARM_SWING := 0.95
const ARM_LEAD := 0.32
const ELBOW_MIDDLE := 1.42
const ELBOW_SWING := 0.42
const ELBOW_OUT := 0.24
# The arm with a gun in it pumps less, and keeps its elbow open enough that the
# muzzle never swings up at the sky.
const GUN_SWING := 0.62
const GUN_ELBOW := 0.62
const GUN_ELBOW_SWING := 0.16
# Height the heel has risen to when the toes leave the floor.
const PUSH_LIFT := 0.14

# A curve through evenly spaced keys that do not repeat.
static func key(table: Array, s: float) -> float:
	var last := table.size() - 1
	var x := clampf(s, 0.0, 1.0) * last
	var i := mini(int(x), last - 1)
	return cubic_interpolate(float(table[i]), float(table[i + 1]), float(table[maxi(i - 1, 0)]), float(table[mini(i + 2, last)]), x - i)

# Thigh and knee rotations of the recovery leg, "s" from toe-off to landing. The
# keys are bent at both ends to meet the legs as the floor leaves and takes them.
static func swing_leg(s: float, off: Vector2, land: Vector2) -> Vector2:
	var at := Vector2(deg_to_rad(key(SWING_THIGH, s)), -deg_to_rad(key(SWING_KNEE, s)))
	var first := Vector2(deg_to_rad(SWING_THIGH[0]), -deg_to_rad(SWING_KNEE[0]))
	var last := Vector2(deg_to_rad(SWING_THIGH[-1]), -deg_to_rad(SWING_KNEE[-1]))
	return at + (off - first).lerp(land - last, s)

static func swing_ankle(s: float, off: float, land: float) -> float:
	return key([off, SWING_ANKLE[0], SWING_ANKLE[1], SWING_ANKLE[2], land], s)

# How far forward the arm on a leg's side is, -1 to 1: forward as that leg
# trails, back as it reaches.
static func arm(turn: float) -> float:
	return cos(TAU * (turn - ARM_LEAD))
