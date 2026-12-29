extends RefCounted
# Cover that does not last: a stack of boxes comes apart under fire, a car's
# windows burst. What breaks is marked on its own collision body.

const Effects = preload("res://scripts/effects.gd")
const Impacts = preload("res://scripts/impacts.gd")
const Earshot = preload("res://scripts/noise.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
const SoundSynth = preload("res://scripts/sound_synth.gd")

# Rounds a stack of boxes takes, and a car before its glass goes.
const CRATE := 6
const CAR := 2
# How far the breaking is heard, in planar metres.
const NOISE := 8.0
const LIST := "breakables"

static var crazed: StandardMaterial3D

# layer holds the crate's drawn parts; a car gives its window mesh instead.
static func mark(level: Node3D, body: StaticBody3D, entry: Dictionary) -> void:
	entry["health"] = CRATE if entry["kind"] == "crate" else CAR
	body.set_meta("breakable", entry)
	# A hole left in a box would hang in the air once the box had gone.
	if entry["kind"] == "crate":
		body.set_meta("no_marks", true)
	var known: Array = level.get_meta(LIST, [])
	known.append(body)
	level.set_meta(LIST, known)

static func broken(body: Object) -> bool:
	return is_instance_valid(body) and body.has_meta("breakable") and int(body.get_meta("breakable")["health"]) <= 0

# A round (or worse) into something. True if that is what broke it.
static func hit(level: Node3D, body: Object, at: Vector3, power := 1) -> bool:
	if not is_instance_valid(body) or not body.has_meta("breakable"):
		return false
	var entry: Dictionary = body.get_meta("breakable")
	if int(entry["health"]) <= 0:
		return false
	entry["health"] = int(entry["health"]) - power
	if entry["kind"] == "crate":
		Effects.burst(level, at, Color(0.55, 0.40, 0.22, 1.0), 9, 2.2, 0.55, 0.045, -7.0, Vector3.UP, 110.0, false, 0.6)
	if int(entry["health"]) > 0:
		return false
	if entry["kind"] == "crate":
		shatter(level, body as StaticBody3D, entry)
	else:
		burst_glass(level, body as StaticBody3D, entry)
	Earshot.emit(level, Vector3((body as Node3D).global_position.x, 0.0, (body as Node3D).global_position.z), NOISE)
	return true

static func shatter(level: Node3D, body: StaticBody3D, entry: Dictionary) -> void:
	var middle := body.global_position
	(entry["layer"] as Node3D).visible = false
	body.collision_layer = 0
	body.collision_mask = 0
	body.remove_from_group("low_cover")
	# What is left of it, flat on the floor.
	var card := Kinds.standard()
	card.albedo_color = entry["color"]
	card.roughness = 0.9
	var floor_y := middle.y - float(entry["height"]) * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(middle.x * 131.0 + middle.z * 17.0)) + 1
	for i in 7:
		var flap := MeshInstance3D.new()
		var slab := BoxMesh.new()
		slab.size = Vector3(rng.randf_range(0.3, 0.75), 0.03, rng.randf_range(0.18, 0.5))
		flap.mesh = slab
		flap.material_override = card
		flap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flap.name = "Debris%d" % i
		level.add_child(flap)
		flap.global_position = Vector3(middle.x + rng.randf_range(-0.6, 0.6), floor_y + 0.02 + 0.012 * i, middle.z + rng.randf_range(-0.6, 0.6))
		flap.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.12, 0.12))
	Effects.burst(level, middle, Color(0.55, 0.40, 0.22, 1.0), 34, 3.4, 0.9, 0.09, -8.0, Vector3.UP, 130.0, false, 0.5)
	Effects.burst(level, middle, Color(0.45, 0.38, 0.28, 0.5), 14, 1.2, 1.1, 0.25, 0.3, Vector3.UP, 90.0, false, 0.6)
	sound(level, middle, "splinter")

static func burst_glass(level: Node3D, body: StaticBody3D, entry: Dictionary) -> void:
	if crazed == null:
		crazed = Kinds.standard()
		crazed.albedo_color = Color(0.62, 0.70, 0.72, 0.55)
		crazed.roughness = 0.9
		crazed.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		crazed.albedo_texture = cracks()
		crazed.uv1_triplanar = true
		crazed.uv1_scale = Vector3.ONE * 1.7
		crazed.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The car's own windows, a hair proud of them: dark holes and white breaks.
	var panes := MeshInstance3D.new()
	panes.mesh = entry["glass"]
	panes.material_override = crazed
	panes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panes.name = "BrokenGlass"
	(entry["art"] as Node3D).add_child(panes)
	panes.position = entry["position"]
	panes.scale = Vector3(1.008, 1.004, 1.008)
	var roof: Vector3 = panes.global_position + Vector3(0, 1.25, 0)
	Effects.burst(level, roof, Color(0.85, 0.93, 0.95, 0.9), 40, 3.0, 0.8, 0.035, -9.0, Vector3.UP, 150.0, true, 0.6)
	sound(level, roof, "glass")

# White breaks radiating from a few knocks, over a dark pane.
static func cracks() -> ImageTexture:
	var size := 128
	var picture := Image.create(size, size, false, Image.FORMAT_RGBA8)
	picture.fill(Color(0.02, 0.025, 0.03, 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for knock in 4:
		var centre := Vector2(rng.randf_range(0, size), rng.randf_range(0, size))
		for ray in 11:
			var at := centre
			var way := Vector2.RIGHT.rotated(TAU * ray / 11.0 + rng.randf_range(-0.2, 0.2))
			for step in rng.randi_range(18, 54):
				at += way.rotated(rng.randf_range(-0.45, 0.45))
				picture.set_pixel(posmod(int(at.x), size), posmod(int(at.y), size), Color(0.80, 0.88, 0.90, 1.0))
	picture.generate_mipmaps()
	return ImageTexture.create_from_image(picture)

static func sound(level: Node3D, at: Vector3, key: String) -> void:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = SoundSynth.stream(key)
	voice.unit_size = 10.0
	level.add_child(voice)
	voice.global_position = at
	voice.finished.connect(voice.queue_free)
	voice.play()

# A round that missed the man behind something goes into what he is behind.
# Returns where it struck, or INF if nothing was in the way.
static func stray(level: Node3D, from: Vector3, to: Vector3, skip: Array[RID]) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = skip
	var struck := level.get_world_3d().direct_space_state.intersect_ray(query)
	if struck.is_empty() or not struck["collider"] is StaticBody3D:
		return Vector3.INF
	var at: Vector3 = struck["position"]
	Impacts.surface(level, at, struck["normal"], not (struck["collider"] as Node).has_meta("no_marks"))
	hit(level, struck["collider"], at)
	return at

# An explosion takes what stands near it all at once.
static func blast(level: Node3D, at: Vector3, radius: float) -> void:
	for body in level.get_meta(LIST, []):
		if is_instance_valid(body) and (body as Node3D).global_position.distance_to(at) <= radius * 0.8:
			hit(level, body, (body as Node3D).global_position, CRATE)
