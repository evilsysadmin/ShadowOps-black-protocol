extends RefCounted
# One jog cycle, sampled from "Jog_Fwd_Loop" of the Universal Animation Library
# by Quaternius (CC0 1.0, https://quaternius.com/packs/universalanimationlibrary.html).
# Joint angles and ankle path of one leg and the arm on the same side; the other
# side is the same half a cycle later. Sample 0 is that foot landing.
# Radians and metres, scaled to our legs.

# Share of the cycle the source keeps that foot on the ground.
const TOE_OFF := 0.20
const ANKLE_X := [0.449, 0.244, 0.049, -0.133, -0.331, -0.480, -0.547, -0.581, -0.593, -0.605, -0.625, -0.643, -0.652, -0.493, -0.233, -0.054, 0.072, 0.183, 0.283, 0.360, 0.408, 0.433, 0.447, 0.453]
const ANKLE_Y := [0.060, 0.027, 0.036, 0.053, 0.059, 0.179, 0.250, 0.290, 0.309, 0.332, 0.362, 0.387, 0.399, 0.314, 0.250, 0.247, 0.248, 0.254, 0.268, 0.280, 0.279, 0.246, 0.185, 0.115]
const FOOT_PITCH := [0.595, -0.100, -0.312, -0.534, -0.668, -0.955, -0.560, -0.604, -0.631, -0.550, -0.454, -0.371, -0.334, -0.334, -0.382, -0.643, -0.823, -0.460, -0.093, 0.195, 0.390, 0.506, 0.567, 0.591]
const BOB := [-0.014, -0.076, -0.122, -0.123, -0.074, -0.009, 0.049, 0.085, 0.095, 0.087, 0.068, 0.034, -0.015, -0.076, -0.122, -0.123, -0.074, -0.009, 0.049, 0.085, 0.095, 0.087, 0.068, 0.034]
const LEAN := [0.346, 0.334, 0.312, 0.305, 0.324, 0.353, 0.376, 0.381, 0.374, 0.361, 0.347, 0.332, 0.319, 0.305, 0.296, 0.300, 0.309, 0.318, 0.326, 0.332, 0.337, 0.341, 0.343, 0.345]
const ARM := [-1.390, -1.311, -1.130, -0.895, -0.690, -0.552, -0.437, -0.310, -0.186, -0.080, 0.005, 0.069, 0.107, 0.067, -0.147, -0.552, -0.908, -1.119, -1.235, -1.304, -1.348, -1.374, -1.386, -1.389]
const ARM_OUT := [0.797, 0.823, 0.842, 0.821, 0.797, 0.791, 0.783, 0.749, 0.694, 0.638, 0.588, 0.549, 0.520, 0.589, 0.748, 0.883, 0.953, 0.982, 0.978, 0.959, 0.929, 0.891, 0.848, 0.805]
const ELBOW := [1.386, 1.392, 1.405, 1.426, 1.452, 1.481, 1.512, 1.544, 1.573, 1.599, 1.620, 1.633, 1.639, 1.639, 1.639, 1.639, 1.639, 1.639, 1.628, 1.591, 1.539, 1.483, 1.430, 1.391]
const CHEST_YAW := [-0.685, -0.594, -0.385, -0.126, 0.122, 0.316, 0.461, 0.561, 0.629, 0.672, 0.696, 0.706, 0.709, 0.593, 0.345, 0.074, -0.147, -0.315, -0.446, -0.540, -0.605, -0.648, -0.672, -0.682]

# Value of a table at "at" cycles, curved through the samples.
static func at(table: Array, cycle: float) -> float:
	var n := table.size()
	var x := fposmod(cycle, 1.0) * n
	var i := int(x) % n
	return cubic_interpolate(float(table[i]), float(table[(i + 1) % n]), float(table[(i - 1 + n) % n]), float(table[(i + 2) % n]), x - floorf(x))

# Our gait plants a foot for "duty" of its cycle; the source for TOE_OFF. This
# maps one onto the other so landings and toe-offs coincide.
static func source_cycle(turn: float, duty: float) -> float:
	if turn < duty:
		return turn / duty * TOE_OFF
	return lerpf(TOE_OFF, 1.0, (turn - duty) / (1.0 - duty))

# The trunk and arms repeat every step, so their mapping keeps both steps alike.
static func body_cycle(turn: float, duty: float) -> float:
	var half := fposmod(turn, 0.5)
	var plant := minf(duty, 0.45)
	var cycle := half / plant * TOE_OFF if half < plant else lerpf(TOE_OFF, 0.5, (half - plant) / (0.5 - plant))
	return cycle + (0.5 if fposmod(turn, 1.0) >= 0.5 else 0.0)
