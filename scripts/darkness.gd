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
# Where a wall is looked for: above head height, so that only something taller
# than a man counts, and not in the lamp's own fitting.
const OVERHEAD := 2.1
const FITTING := 1.0

# Side of the squares the lamps are filed by. Every watcher asks about the dark on
# every tick, and going through every lamp on a large site each time is what cost.
const BUCKET := 8.0
const LAMPS := "light_sources"
const FILED := "light_buckets"

# A level with no lamps at all says nothing about where it is dark.
static func covers(level: Node, at: Vector3) -> bool:
	if not level.has_meta(LAMPS):
		var found := level.find_children("*", "OmniLight3D", true, false)
		level.set_meta(LAMPS, found)
		level.set_meta(FILED, filed(found))
	if (level.get_meta(LAMPS) as Array).is_empty():
		return false
	var buckets: Dictionary = level.get_meta(FILED)
	for lamp in buckets.get(Vector2i(floori(at.x / BUCKET), floori(at.z / BUCKET)), []):
		if not is_instance_valid(lamp) or not lamp.visible or lamp.light_energy < MIN_ENERGY:
			continue
		var offset: Vector3 = lamp.global_position - at
		if absf(offset.y) < 7.0 and Vector2(offset.x, offset.z).length() < lamp.omni_range * SHARE and not walled_off(level, at, lamp.global_position):
			return false
	return true

# A lamp on the far side of a wall lights nothing here.
static func walled_off(level: Node, at: Vector3, lamp: Vector3) -> bool:
	var place := level as Node3D
	if place == null or not place.is_inside_tree():
		return false
	var from := at + Vector3(0, OVERHEAD, 0)
	var hit := place.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, lamp))
	return hit.get("collider") is StaticBody3D and (hit["position"] as Vector3).distance_to(lamp) > FITTING

# Each lamp under every square its light reaches into. Lamps stay where they are;
# whether one is burning is looked at when asked.
static func filed(lamps: Array) -> Dictionary:
	var buckets := {}
	for lamp: OmniLight3D in lamps:
		var at := lamp.global_position
		var reach_of := lamp.omni_range * SHARE
		for x in range(floori((at.x - reach_of) / BUCKET), floori((at.x + reach_of) / BUCKET) + 1):
			for z in range(floori((at.z - reach_of) / BUCKET), floori((at.z + reach_of) / BUCKET) + 1):
				var square := Vector2i(x, z)
				if not buckets.has(square):
					buckets[square] = []
				buckets[square].append(lamp)
	return buckets

# Whether the dark hides the agent: not while he is carrying a light.
static func hides(level: Node, agent: Node3D) -> bool:
	return agent.get("torch_on") != true and covers(level, agent.global_position)

# How far a watcher who would see "reach" metres in the light sees into this.
static func reach(distance: float, shadowed: bool) -> float:
	return maxf(distance * SIGHT, minf(CLOSE, distance)) if shadowed else distance
