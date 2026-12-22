extends RefCounted
# What the agent does that guards can hear. Radii are planar metres; walls do
# not muffle. Nothing on screen shows how far a sound carries: making noise is
# a gamble.

const GUNSHOT := 14.0
const SPRINT := 4.5
const LURE := 9.0

# gunfire: guards who hear it take cover and call it in instead of walking over.
static func emit(level: Node, at: Vector3, radius: float, gunfire := false) -> int:
	var heard := 0
	for member in level.get_children():
		if member is Node3D and member.is_in_group("field_security"):
			var offset := (member as Node3D).global_position - at
			if Vector2(offset.x, offset.z).length() <= radius and bool(member.call("hear_gunfire" if gunfire else "hear_noise", at)):
				heard += 1
	return heard
