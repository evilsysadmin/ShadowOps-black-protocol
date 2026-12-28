extends Node3D
# The band in the square: a tarantella that carries across it until somebody
# gives the musicians a reason to stop. The pairs in front of them dance.

const SoundSynth = preload("res://scripts/sound_synth.gd")
const LOUDNESS := 0.9

var voice: AudioStreamPlayer3D
var playing := true

func _ready() -> void:
	voice = AudioStreamPlayer3D.new()
	var tune: AudioStreamWAV = SoundSynth.stream("tarantella")
	tune.loop_mode = AudioStreamWAV.LOOP_FORWARD
	tune.loop_end = tune.data.size() / 2
	voice.stream = tune
	voice.unit_size = 7.0
	voice.max_distance = 55.0
	add_child(voice)
	set_playing(true)

func set_playing(on: bool) -> void:
	playing = on
	var volume := GameSettings.music_volume * LOUDNESS
	if on and volume > 0.0:
		voice.volume_db = linear_to_db(volume)
		voice.play()
	else:
		voice.stop()
	for person in get_tree().get_nodes_in_group("civilians"):
		if person.get_parent() == get_parent() and person.has_meta("dancer"):
			person.set("dancing", on)

func _physics_process(_delta: float) -> void:
	if not playing:
		return
	# A frightened pianist ends the evening.
	var pianist := get_parent().get_node_or_null("Pianist")
	if pianist != null and (int(pianist.get("mood")) != 0 or int(pianist.get("health")) <= 0):
		set_playing(false)
		return
	# The slider is heard at once, down to silence and back.
	var volume := GameSettings.music_volume * LOUDNESS
	if volume <= 0.0:
		voice.stop()
		return
	voice.volume_db = linear_to_db(volume)
	if not voice.playing:
		voice.play()
