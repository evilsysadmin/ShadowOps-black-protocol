extends RefCounted
# Where the agent is hard to make out: no burning lamp reaches him. Shooting a
# lamp or pulling a fuse makes more of it.

# A spot is lit within this share of a lamp's range; past it the glow is faint.
const SHARE := 0.75
# Dimmer lights are mood, not something to be seen by.
const MIN_ENERGY := 0.5
# What darkness does to a watcher: how far he sees, and how fast he makes sense
# of what he sees. Close up it hides nothing.
const SIGHT := 0.6
const NOTICE := 0.6
const CLOSE := 2.2

# A level with no lamps at all says nothing about where it is dark.
static func covers(level: Node, at: Vector3) -> bool:
	if not level.has_meta("light_sources"):
		level.set_meta("light_sources", level.find_children("*", "OmniLight3D", true, false))
	var lamps: Array = level.get_meta("light_sources")
	if lamps.is_empty():
		return false
	for lamp in lamps:
		if not is_instance_valid(lamp) or not lamp.visible or lamp.light_energy < MIN_ENERGY:
			continue
		var offset: Vector3 = lamp.global_position - at
		if absf(offset.y) < 7.0 and Vector2(offset.x, offset.z).length() < lamp.omni_range * SHARE:
			return false
	return true

# Whether the dark hides the agent: not while he is carrying a light.
static func hides(level: Node, agent: Node3D) -> bool:
	return agent.get("torch_on") != true and covers(level, agent.global_position)

# How far a watcher who would see "reach" metres in the light sees into this.
static func reach(distance: float, shadowed: bool) -> float:
	return maxf(distance * SIGHT, minf(CLOSE, distance)) if shadowed else distance
