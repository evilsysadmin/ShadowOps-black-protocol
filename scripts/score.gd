extends Node
# The score: two layers of original synthesis, the same length and started
# together so they stay in step. A low pulse and a creeping figure come up as
# somebody grows suspicious; drums and a driving bass break in with the alarm.
# Calm is left to the sound of the place.

const RATE := 11025
# Four bars at 100 beats a minute.
const BEAT := 0.6
const BEATS := 16
const FRAMES := 105840
const RISE := 1.6
const FALL := 0.22
# The alarm layer stays on this long after the last man loses the agent.
const HOLD := 6.0
const SILENT := 0.01

static var cache := {}
const Baked = preload("res://scripts/baked.gd")
const LAYERS := ["tension", "alarm"]

var voices := {}
var levels := {"tension": 0.0, "alarm": 0.0}
var held := 0.0

# How loud each layer wants to be: how aware the most aware guard is, whether
# they are hunting, and whether there is a fight or a klaxon going.
static func wanted(awareness: float, hunting: bool, fighting: bool) -> Dictionary:
	var tension := 0.0
	if awareness > 0.08:
		tension = clampf(0.25 + awareness, 0.0, 1.0)
	if hunting:
		tension = maxf(tension, 0.8)
	if fighting:
		tension = 0.55
	return {"tension": tension, "alarm": 1.0 if fighting else 0.0}

# Midi note to hertz.
static func pitch(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)

# One decaying tone added into the loop, wrapping round the end.
static func tone(mix: PackedFloat32Array, at: float, note: int, length: float, gain: float, decay: float, bright := 0.0) -> void:
	var from := int(at * RATE)
	var hz := pitch(note)
	for i in range(int(length * RATE)):
		var t := float(i) / RATE
		var wave := sin(TAU * hz * t)
		if bright > 0.0:
			wave += bright * sin(TAU * hz * 2.0 * t) + bright * 0.5 * sin(TAU * hz * 3.0 * t)
		# A short attack and release, so nothing clicks.
		var edge := minf(1.0, minf(t / 0.008, (length - t) / 0.03))
		mix[(from + i) % FRAMES] += wave * gain * exp(-t * decay) * edge

# A drum: a falling thump, or a burst of noise, or both.
static func hit(mix: PackedFloat32Array, at: float, thump: float, hiss: float, length: float, decay: float, rng: RandomNumberGenerator) -> void:
	var from := int(at * RATE)
	var phase := 0.0
	var last := 0.0
	for i in range(int(length * RATE)):
		var t := float(i) / RATE
		phase += TAU * (45.0 + 90.0 * exp(-t * 30.0)) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		# The difference of two samples keeps the hiss high and thin.
		var crack := (noise - last) * 0.5
		last = noise
		mix[(from + i) % FRAMES] += (sin(phase) * thump + crack * hiss) * exp(-t * decay) * minf(1.0, (length - t) / 0.01)

static func compose(layer: String) -> PackedFloat32Array:
	var mix := PackedFloat32Array()
	mix.resize(FRAMES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1086
	if layer == "tension":
		# A heartbeat, a held low D with a minor second leaning on it, and a
		# figure that never quite resolves.
		for beat in range(0, BEATS, 2):
			hit(mix, beat * BEAT, 0.34, 0.0, 0.28, 14.0, rng)
			hit(mix, beat * BEAT + 0.22, 0.2, 0.0, 0.24, 16.0, rng)
		for bar in range(4):
			tone(mix, bar * 4 * BEAT, 38, 4 * BEAT, 0.12, 0.25, 0.3)
			tone(mix, bar * 4 * BEAT, 39 if bar % 2 == 1 else 45, 4 * BEAT, 0.05, 0.4)
		var figure := [62, 65, 64, 61]
		for step in range(BEATS * 2):
			tone(mix, step * BEAT * 0.5, figure[(step / 2) % 4] + (12 if step % 8 == 7 else 0), 0.22, 0.055 if step % 2 == 0 else 0.03, 11.0, 0.2)
	else:
		for beat in range(BEATS):
			hit(mix, beat * BEAT, 0.5, 0.0, 0.3, 13.0, rng)
			if beat % 2 == 1:
				hit(mix, beat * BEAT, 0.1, 0.5, 0.22, 18.0, rng)
		for step in range(BEATS * 4):
			hit(mix, step * BEAT * 0.25, 0.0, 0.16 if step % 4 == 2 else 0.08, 0.06, 60.0, rng)
		# Sixteenths on the bass, lifting a step each half.
		var line := [38, 38, 50, 38, 38, 41, 38, 39]
		for step in range(BEATS * 4):
			tone(mix, step * BEAT * 0.25, line[step % 8] + (1 if step >= BEATS * 2 else 0), 0.14, 0.17, 12.0, 0.45)
		for bar in range(4):
			for note in [62, 63, 69]:
				tone(mix, bar * 4 * BEAT + (2.5 * BEAT if bar % 2 == 1 else 0.0), note, 0.5, 0.07, 5.0, 0.5)
		# Headroom: the layers add up to more than full scale otherwise.
		for i in FRAMES:
			mix[i] *= 0.82
	return mix

static func make_loop(layer: String) -> AudioStreamWAV:
	if cache.has(layer):
		return cache[layer]
	var ready_made := Baked.sound("score_" + layer)
	if ready_made != null:
		cache[layer] = ready_made
		return ready_made
	var mix := compose(layer)
	var samples := PackedByteArray()
	samples.resize(FRAMES * 2)
	for i in range(FRAMES):
		samples.encode_s16(i * 2, roundi(clampf(mix[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = samples
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = FRAMES
	cache[layer] = stream
	return stream

func _ready() -> void:
	for layer: String in levels:
		var voice := AudioStreamPlayer.new()
		voice.name = layer.capitalize()
		# Written while the level loads, not at the moment somebody spots the agent.
		voice.stream = make_loop(layer)
		add_child(voice)
		voices[layer] = voice

func playing() -> bool:
	return (voices["tension"] as AudioStreamPlayer).playing

# Called every frame by the mission with what the guards currently know.
func advance(delta: float, awareness: float, hunting: bool, fighting: bool) -> void:
	held = HOLD if fighting else maxf(0.0, held - delta)
	var want := wanted(awareness, hunting, fighting or held > 0.0)
	var loudest := 0.0
	for layer: String in levels:
		var rate := RISE if float(want[layer]) > float(levels[layer]) else FALL
		levels[layer] = move_toward(float(levels[layer]), float(want[layer]), rate * delta)
		loudest = maxf(loudest, float(levels[layer]))
	var volume := GameSettings.music_volume
	var sounding := loudest > SILENT and volume > 0.0
	for layer: String in voices:
		var voice := voices[layer] as AudioStreamPlayer
		voice.volume_db = linear_to_db(maxf(float(levels[layer]) * volume, 0.0001))
		if sounding and not voice.playing:
			voice.play()
		elif not sounding and voice.playing:
			voice.stop()
