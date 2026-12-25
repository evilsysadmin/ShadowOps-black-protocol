extends RefCounted
# The gun coming up in his hands. The view jumps and settles again; a second shot
# before it has settled goes off higher, so long bursts have to be held down.
# It turns the camera, and the camera is what aims.

# Radians of climb for each metre of a weapon's own "kick".
const PER_KICK := 3.4
const MAX_CLIMB := 0.085
# How fast the view gets there, and how fast it comes back.
const SNAP := 38.0
const SETTLE := 8.0

var climb := 0.0
var drift := 0.0
var shown := Vector2.ZERO
var rng := RandomNumberGenerator.new()

func kick(weapon_kick: float, steady := false) -> void:
	var amount := weapon_kick * PER_KICK * (0.7 if steady else 1.0)
	climb = minf(MAX_CLIMB, climb + amount)
	drift = clampf(drift + amount * rng.randf_range(-0.45, 0.45), -MAX_CLIMB * 0.4, MAX_CLIMB * 0.4)

# The turn to give the camera: x is up, y is sideways.
func advance(delta: float) -> Vector2:
	var back := exp(-SETTLE * delta)
	climb *= back
	drift *= back
	shown = shown.lerp(Vector2(climb, drift), 1.0 - exp(-SNAP * delta))
	if shown.length() < 0.0001 and climb < 0.0001:
		shown = Vector2.ZERO
	return shown
