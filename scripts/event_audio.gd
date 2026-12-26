extends Node
# Layered, synthesized cues (see sound_synth.gd). Original sound design, not
# recordings of real weapons. Each cue has a small pool of voices so a fast
# burst or two footfalls in a row do not cut each other off.

const SoundSynth = preload("res://scripts/sound_synth.gd")
const POOL := 3
var voices: Dictionary = {}
var next_voice: Dictionary = {}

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
