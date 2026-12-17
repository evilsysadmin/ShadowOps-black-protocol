extends RefCounted
# What the agent does that guards can hear. Radii are planar metres; walls do
# not muffle.

const GUNSHOT := 14.0
const SPRINT := 4.5
const LURE := 9.0

static func emit(level: Node, at: Vector3, radius: float) -> int:
	var heard := 0
	for member in level.get_children():
		if member is Node3D and member.is_in_group("field_security"):
			var offset := (member as Node3D).global_position - at
			if Vector2(offset.x, offset.z).length() <= radius and bool(member.call("hear_noise", at)):
				heard += 1
	return heard
