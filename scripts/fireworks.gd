extends Node3D
# The feast's rockets. Every so often a few go up over the rooftops and then the
# sky bursts for a while. While it does, nobody can tell a shot, a breaking lamp
# or running feet from the noise overhead (see noise.gd). Eyes work as ever.

const SoundSynth = preload("res://scripts/sound_synth.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

enum Phase { QUIET, RISE, BARRAGE }

# Seconds: until the first rockets, between one barrage and the next, the
# whistles that warn of it and how long the bangs go on.
const FIRST := 40.0
const EVERY := 45.0
const RISE := 2.5
const BARRAGE := 10.0

const BURSTS := 6
const SPARKS := 110
const SPARK_LIFE := 1.8
const BURST_EVERY := 0.4
const COLOURS := [Color(1.0, 0.72, 0.24), Color(1.0, 0.24, 0.18), Color(0.30, 0.90, 0.72),
	Color(0.55, 0.55, 1.0), Color(1.0, 0.92, 0.80)]

var phase: int = Phase.QUIET
var remaining := FIRST
# Where the rockets go off, from the map.
var spots: Array = [Vector3(0.0, 20.0, -48.0)]
var announced := false

var dice := RandomNumberGenerator.new()
var sparks: MultiMeshInstance3D
var bursts: Array = []
var next_burst := 0
var burst_clock := 0.0
var voices: Array = []
var next_voice := 0
var environment: Environment
var night_colour := Color.WHITE
var night_energy := 1.0
var flash := 0.0
var flash_colour := Color.WHITE

func _ready() -> void:
	dice.seed = 1509
	build_sparks()
	for i in 4:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)
	for node in get_parent().get_children():
		if node is WorldEnvironment:
			environment = (node as WorldEnvironment).environment
			night_colour = environment.ambient_light_color
			night_energy = environment.ambient_light_energy

func build_sparks() -> void:
	var dot := SphereMesh.new()
	dot.radius = 0.17
	dot.height = 0.34
	dot.radial_segments = 6
	dot.rings = 3
	var glow := Kinds.flat()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	Kinds.paint(glow)
	glow.disable_fog = true
	dot.material = glow
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = dot
	many.instance_count = BURSTS * SPARKS
	sparks = MultiMeshInstance3D.new()
	sparks.multimesh = many
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.custom_aabb = AABB(Vector3(-80.0, 0.0, -100.0), Vector3(160.0, 60.0, 200.0))
	add_child(sparks)
	for i in BURSTS:
		bursts.append({"age": INF, "at": Vector3.ZERO, "colour": Color.WHITE, "ways": []})
		for k in SPARKS:
			hide_spark(i * SPARKS + k)

func covering() -> bool:
	return phase == Phase.BARRAGE

func _physics_process(delta: float) -> void:
	var player := get_parent().get_node_or_null("Agent")
	if player == null or not bool(player.get("controls_enabled")):
		return
	step(delta)

# Time-stepped, so a test can run the night forward.
func step(delta: float) -> void:
	remaining -= delta
	if remaining <= 0.0:
		match phase:
			Phase.QUIET:
				rise()
			Phase.RISE:
				open_fire()
			Phase.BARRAGE:
				phase = Phase.QUIET
				remaining = EVERY
	if phase == Phase.BARRAGE:
		burst_clock -= delta
		if burst_clock <= 0.0 and remaining > 0.4:
			burst_clock += BURST_EVERY * dice.randf_range(0.6, 1.3)
			burst()
	advance_sparks(delta)

# The whistles: a moment's warning before it gets loud.
func rise() -> void:
	phase = Phase.RISE
	remaining = RISE
	play("firework_rise", 0.8)

func open_fire() -> void:
	phase = Phase.BARRAGE
	remaining = BARRAGE
	burst_clock = 0.0
	if not announced:
		announced = true
		var mission := get_parent().get_node_or_null("Mission")
		if mission != null:
			mission.call("show_radio", "AGENT / Rockets. While that lasts, nobody can tell a shot from a firework.")

func burst() -> void:
	var slot: Dictionary = bursts[next_burst]
	next_burst = (next_burst + 1) % BURSTS
	var spot: Vector3 = spots[dice.randi() % spots.size()]
	slot["at"] = spot + Vector3(dice.randf_range(-6.0, 6.0), dice.randf_range(-2.0, 3.0), dice.randf_range(-6.0, 6.0))
	slot["colour"] = COLOURS[dice.randi() % COLOURS.size()]
	slot["age"] = 0.0
	var ways: Array = []
	for k in SPARKS:
		var way := Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
		ways.append(way * dice.randf_range(5.2, 7.8))
	slot["ways"] = ways
	flash = 1.0
	flash_colour = slot["colour"]
	play("firework", dice.randf_range(0.7, 1.0))

func advance_sparks(delta: float) -> void:
	for i in BURSTS:
		var slot: Dictionary = bursts[i]
		if float(slot["age"]) == INF:
			continue
		slot["age"] = float(slot["age"]) + delta
		var age: float = slot["age"]
		if age >= SPARK_LIFE:
			slot["age"] = INF
			for k in SPARKS:
				hide_spark(i * SPARKS + k)
			continue
		# Out fast, slowed by the air, then sagging as they burn down.
		var reach := 1.0 - exp(-3.0 * age)
		var sag := Vector3(0.0, -1.1 * age * age, 0.0)
		var size := 1.0 - age / SPARK_LIFE
		var shade: Color = (slot["colour"] as Color) * (0.5 + 0.9 * size)
		for k in SPARKS:
			var at: Vector3 = slot["at"] + (slot["ways"][k] as Vector3) * reach + sag
			sparks.multimesh.set_instance_transform(i * SPARKS + k, Transform3D(Basis().scaled(Vector3.ONE * (0.6 + 1.2 * size)), at))
			sparks.multimesh.set_instance_color(i * SPARKS + k, shade)
	# The burst lights the night for an instant.
	flash = maxf(0.0, flash - delta * 3.5)
	if environment != null:
		environment.ambient_light_color = night_colour.lerp(flash_colour, flash * 0.45)
		environment.ambient_light_energy = night_energy + flash * 0.3

func hide_spark(index: int) -> void:
	sparks.multimesh.set_instance_transform(index, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))

func play(key: String, loudness: float) -> void:
	if GameSettings.effects_volume <= 0.0 or voices.is_empty():
		return
	var voice := voices[next_voice] as AudioStreamPlayer
	next_voice = (next_voice + 1) % voices.size()
	voice.stream = SoundSynth.stream(key)
	voice.volume_db = linear_to_db(maxf(GameSettings.effects_volume * loudness, 0.0001))
	voice.pitch_scale = 1.0 + dice.randf_range(-0.12, 0.12)
	voice.play()
