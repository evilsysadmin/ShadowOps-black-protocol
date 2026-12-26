extends Node
# Writes what scripts/baked.gd reads. Run before exporting:
#   godot --headless --path . res://tools/bake.tscn

const Baked = preload("res://scripts/baked.gd")
const SoundSynth = preload("res://scripts/sound_synth.gd")
const Score = preload("res://scripts/score.gd")
const CharacterVisual = preload("res://scripts/character_visual.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")

func _ready() -> void:
	var failed := write(SoundSynth.keys(), SurfaceKit.baked_keys())
	if failed > 0:
		push_error("Bake failed for %d files" % failed)
	else:
		print("BAKED %d sounds, %d texture sets and %d meshes into %s" % [SoundSynth.keys().size(), SurfaceKit.baked_keys().size(), Baked.table.size(), Baked.folder])
	Baked.forget()
	get_tree().quit(1 if failed > 0 else 0)

static func write(sounds: Array, pictures: Array) -> int:
	var failed := 0
	DirAccess.make_dir_recursive_absolute(Baked.folder + Baked.SOUNDS)
	DirAccess.make_dir_recursive_absolute(Baked.folder + Baked.IMAGES)
	for key in pictures:
		var drawn := Resource.new()
		var images := SurfaceKit.draw(key)
		drawn.set_meta("images", images)
		if images.is_empty() or ResourceSaver.save(drawn, Baked.image_path(key), ResourceSaver.FLAG_COMPRESS) != OK:
			failed += 1
	for key in sounds:
		var stream := SoundSynth.to_stream(SoundSynth.build(key))
		if ResourceSaver.save(stream, Baked.folder + Baked.SOUNDS + key + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
			failed += 1
	for layer: String in Score.LAYERS:
		Score.cache.clear()
		if ResourceSaver.save(Score.make_loop(layer), Baked.folder + Baked.SOUNDS + "score_" + layer + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
			failed += 1
	Score.cache.clear()
	Baked.forget()
	Baked.recording = true
	CharacterVisual.authored_meshes.clear()
	CharacterVisual.load_authored_meshes()
	Baked.recording = false
	var holder := Resource.new()
	holder.set_meta("table", Baked.table)
	if ResourceSaver.save(holder, Baked.folder + Baked.DETAIL, ResourceSaver.FLAG_COMPRESS) != OK:
		failed += 1
	CharacterVisual.authored_meshes.clear()
	return failed
