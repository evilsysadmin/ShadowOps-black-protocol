extends Node
# Layered, synthesized cues (see sound_synth.gd). Original sound design, not
# recordings of real weapons. Each cue has a small pool of voices so a fast
# burst or two footfalls in a row do not cut each other off.

const SoundSynth = preload("res://scripts/sound_synth.gd")
const POOL := 3
var voices: Dictionary = {}
var next_voice: Dictionary = {}
# Voices placed in the world, for sounds whose direction matters.
const PLACED := 4
# Metres at which a placed sound plays at full strength; it thins out beyond.
const PLACED_REACH := 12.0
var placed: Array[AudioStreamPlayer3D] = []
var next_placed := 0

func _ready() -> void:
	for key in SoundSynth.keys():
		build_cue(key)
	# The old generic name stays valid: it is the service pistol's report.
	voices["fire"] = voices["fire_service_pistol"]
	next_voice["fire"] = 0

func build_cue(key: String) -> void:
	var stream := SoundSynth.stream(key)
	var pool: Array = []
	for i in range(POOL):
		var voice := AudioStreamPlayer.new()
		voice.stream = stream
		add_child(voice)
		pool.append(voice)
	voices[key] = pool
	next_voice[key] = 0

# Play a cue. `loudness` scales it (soft footsteps, say) and `vary` nudges the
# pitch so a repeated sound does not repeat exactly.
func cue(key: String, loudness := 1.0, vary := 0.03) -> void:
	if not voices.has(key) and key.begins_with("fire_"):
		key = "fire"
	var pool: Array = voices.get(key, [])
	if pool.is_empty() or GameSettings.effects_volume <= 0.0:
		return
	var index: int = next_voice[key]
	next_voice[key] = (index + 1) % pool.size()
	var voice := pool[index] as AudioStreamPlayer
	if not is_instance_valid(voice):
		return
	voice.volume_db = linear_to_db(maxf(GameSettings.effects_volume * loudness, 0.0001))
	voice.pitch_scale = 1.0 + randf_range(-vary, vary)
	voice.play()

# The same cue coming from a point, so the ear can tell which way it is.
func cue_at(key: String, at: Vector3, loudness := 1.0, vary := 0.03) -> void:
	if GameSettings.effects_volume <= 0.0 or not voices.has(key):
		return
	if placed.size() < PLACED:
		var made := AudioStreamPlayer3D.new()
		made.top_level = true
		made.unit_size = PLACED_REACH
		made.max_db = 0.0
		made.panning_strength = 1.6
		add_child(made)
		placed.append(made)
	var voice := placed[next_placed % placed.size()]
	next_placed += 1
	voice.stream = (voices[key][0] as AudioStreamPlayer).stream
	voice.global_position = at
	voice.volume_db = linear_to_db(maxf(GameSettings.effects_volume * loudness, 0.0001))
	voice.pitch_scale = 1.0 + randf_range(-vary, vary)
	voice.play()
