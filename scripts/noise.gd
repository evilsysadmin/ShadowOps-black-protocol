extends RefCounted
# What the agent does that guards can hear. Radii are planar metres; walls do
# not muffle. Nothing on screen shows how far a sound carries: making noise is
# a gamble.

const GUNSHOT := 14.0
const SPRINT := 4.5
const LURE := 9.0

# A gun's own figure is how loud it is, not where the sound stops. Within REPORT
# times that a guard knows a shot when he hears one; out to CARRY times it is a
# bang that could be anything, until it happens again.
const REPORT := 1.8
const CARRY := 4.5
# Below this figure a weapon is not taken for gunfire at all.
const SHOT_FROM := 9.0

# Fireworks drown everything short of a blast, except for whoever is right there.
const DROWNED_BELOW := 30.0
const NEAR := 4.0

static func drowned(level: Node) -> bool:
	var rockets := level.get_node_or_null("Fireworks") if level != null else null
	return rockets != null and bool(rockets.call("covering"))

# The distance to quote for a weapon: how far off it is known for what it is.
static func heard_at(loudness: float) -> int:
	return int(loudness * REPORT) if loudness >= SHOT_FROM else int(loudness)

# gunfire: guards who hear it take cover and call it in instead of walking over.
static func emit(level: Node, at: Vector3, radius: float, gunfire := false) -> int:
	var heard := 0
	var masked := radius < DROWNED_BELOW and drowned(level)
	for member in level.get_children():
		if member is Node3D and member.is_in_group("field_security"):
			var offset := (member as Node3D).global_position - at
			var away := Vector2(offset.x, offset.z).length()
			if masked and away > NEAR:
				continue
			var answered := false
			if not gunfire:
				answered = away <= radius and bool(member.call("hear_noise", at))
			elif away <= radius * REPORT:
				answered = bool(member.call("hear_gunfire", at))
			elif away <= radius * CARRY and member.has_method("hear_distant_gunfire"):
				answered = bool(member.call("hear_distant_gunfire", at))
			if answered:
				heard += 1
	return heard
