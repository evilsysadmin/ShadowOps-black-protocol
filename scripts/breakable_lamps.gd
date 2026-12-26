extends RefCounted
# Lamps that can be shot out. A lamp is shootable when it has a glowing fixture
# of its own to aim at; the invisible fill lights of a level are left alone.

const Earshot = preload("res://scripts/noise.gd")
const Effects = preload("res://scripts/effects.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

# How far a glowing piece may sit from a light and still be its fixture, and the
# largest piece that counts: a lit window is not a bulb.
const FIXTURE_REACH := 0.9
const FIXTURE_SIZE := 4.0
# Forgiveness round a fixture: a bulb is a few pixels across the yard.
const MARGIN := 0.08
# How far the glass is heard, in planar metres.
const GLASS := 7.0

# lamps: [light, pool or null]; glows: AABBs in the level's own space.
static func register(level: Node3D, lamps: Array, glows: Array) -> void:
	var entries: Array = level.get_meta("lamps", [])
	var fixtures := {}
	for glow: AABB in glows:
		if glow.get_longest_axis_size() > FIXTURE_SIZE:
			continue
		var nearest := -1
		var best := FIXTURE_REACH
		for i in lamps.size():
			var at: Vector3 = (lamps[i][0] as Node3D).position
			var away := at.distance_to(at.clamp(glow.position, glow.end))
			if away <= best:
				best = away
				nearest = i
		if nearest >= 0:
			if not fixtures.has(nearest):
				fixtures[nearest] = []
			fixtures[nearest].append(glow)
	for i in fixtures:
		entries.append({"light": lamps[i][0], "pool": lamps[i][1], "boxes": fixtures[i], "broken": false})
	level.set_meta("lamps", entries)

# The first whole fixture a line crosses, as {entry, point}; empty if none.
static func aimed(level: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	var start := level.to_local(from)
	var finish := level.to_local(to)
	var found := {}
	var nearest := INF
	for entry in level.get_meta("lamps", []):
		if entry["broken"]:
			continue
		for box: AABB in entry["boxes"]:
			var at: Variant = box.grow(MARGIN).intersects_segment(start, finish)
			if at != null and start.distance_to(at) < nearest:
				nearest = start.distance_to(at)
				found = {"entry": entry, "point": level.to_global(at)}
	return found

static func smash(level: Node3D, entry: Dictionary, at: Vector3) -> void:
	put_out(level, entry)
	Effects.sparks(level, at, Vector3.DOWN)
	Earshot.emit(level, Vector3(at.x, 0.0, at.z), GLASS)

# Dead for the night, without a sound: what a fault in the grid leaves too.
static func put_out(level: Node3D, entry: Dictionary) -> void:
	entry["broken"] = true
	var lamp := entry["light"] as Node3D
	# Out for good: a fuse box coming back on must not relight broken glass.
	lamp.visible = false
	if lamp is OmniLight3D:
		(lamp as OmniLight3D).light_energy = 0.0
		(lamp as OmniLight3D).omni_range = 0.001
	if is_instance_valid(entry["pool"]):
		(entry["pool"] as Node).queue_free()
	var dead := Kinds.standard()
	dead.albedo_color = Color(0.05, 0.05, 0.055)
	dead.roughness = 0.3
	for box: AABB in entry["boxes"]:
		var shell := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = box.size * 1.04 + Vector3.ONE * 0.008
		shell.mesh = mesh
		shell.material_override = dead
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.name = "BrokenLamp"
		level.add_child(shell)
		shell.position = box.get_center()
