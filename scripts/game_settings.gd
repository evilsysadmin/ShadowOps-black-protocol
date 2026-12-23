extends Node

const PATH := "user://settings.cfg"
const TEMP_PATH := "user://settings.tmp"
var effects_volume := 0.8
var ambient_volume := 0.35
var music_volume := 0.6
# Cheaper rendering for weak graphics: the 3D view at three quarters of the
# resolution (the HUD stays sharp), no edge smoothing, no bloom.
var light_graphics := false
const LIGHT_SCALE := 0.75
# The game's logic costs a browser more than a frame at sixty ticks, and a slow
# frame then owes several of them. Interpolation keeps motion smooth at thirty.
const LIGHT_TICKS := 30
const FULL_TICKS := 60

func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(PATH) == OK:
		var value: Variant = config.get_value("audio", "effects_volume", 0.8)
		if value is float or value is int:
			effects_volume = clampf(float(value), 0.0, 1.0)
		var ambient: Variant = config.get_value("audio", "ambient_volume", 0.35)
		if ambient is float or ambient is int:
			ambient_volume = clampf(float(ambient), 0.0, 1.0)
		var music: Variant = config.get_value("audio", "music_volume", 0.6)
		if music is float or music is int:
			music_volume = clampf(float(music), 0.0, 1.0)
		if config.has_section_key("video", "light_graphics"):
			light_graphics = config.get_value("video", "light_graphics", false) == true
		else:
			light_graphics = integrated_gpu()
	else:
		light_graphics = integrated_gpu()
	apply_graphics()
	add_child(preload("res://scripts/perf_overlay.gd").new())

# First run, before the player has chosen: laptops with shared-memory graphics
# start on the light profile (no edge smoothing, no bloom). The name is all the
# Compatibility renderer reports, so this is a guess the setting overrides.
const INTEGRATED_NAMES := ["intel", "uhd", "iris", "llvmpipe", "radeon graphics", "radeon(tm) graphics", "vega", "mesa dri"]

func integrated_gpu() -> bool:
	# A browser hides which card it is drawing with and costs more per draw than
	# a native build, so it starts light; a strong machine can switch it off.
	if OS.has_feature("web"):
		return true
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	for name in INTEGRATED_NAMES:
		if adapter.contains(name):
			return true
	return false

func save_effects_volume(value: float) -> bool:
	return save_audio_volumes(value, ambient_volume)

func save_ambient_volume(value: float) -> bool:
	return save_audio_volumes(effects_volume, value)

# A music level below zero means "leave it as it is".
func save_audio_volumes(effects: float, ambient: float, music := -1.0) -> bool:
	if not is_finite(effects) or not is_finite(ambient) or not is_finite(music):
		return false
	var config := ConfigFile.new()
	if FileAccess.file_exists(PATH) and config.load(PATH) != OK:
		return false
	var bounded := clampf(effects, 0.0, 1.0)
	var bounded_ambient := clampf(ambient, 0.0, 1.0)
	config.set_value("audio", "effects_volume", bounded)
	config.set_value("audio", "ambient_volume", bounded_ambient)
	var bounded_music := music_volume if music < 0.0 else clampf(music, 0.0, 1.0)
	config.set_value("audio", "music_volume", bounded_music)
	if config.save(TEMP_PATH) != OK:
		return false
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(TEMP_PATH), ProjectSettings.globalize_path(PATH)) != OK:
		return false
	effects_volume = bounded
	ambient_volume = bounded_ambient
	music_volume = bounded_music
	return true

func save_light_graphics(on: bool) -> bool:
	var config := ConfigFile.new()
	if FileAccess.file_exists(PATH) and config.load(PATH) != OK:
		return false
	config.set_value("video", "light_graphics", on)
	if config.save(TEMP_PATH) != OK:
		return false
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(TEMP_PATH), ProjectSettings.globalize_path(PATH)) != OK:
		return false
	light_graphics = on
	apply_graphics()
	return true

# Applies to the running game at once: the window's smoothing and every
# environment already in the tree. New scenes read the flag when they grade.
func apply_graphics() -> void:
	if not is_inside_tree():
		return
	# Phones are always drawn light, whatever the switch says.
	var touch := get_node_or_null("/root/TouchControls")
	var thrifty: bool = light_graphics or (touch != null and touch.get("active") == true)
	get_tree().root.msaa_3d = Viewport.MSAA_DISABLED if thrifty else Viewport.MSAA_2X
	get_tree().root.scaling_3d_scale = LIGHT_SCALE if thrifty else 1.0
	Engine.physics_ticks_per_second = LIGHT_TICKS if thrifty else FULL_TICKS
	for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var world := node as WorldEnvironment
		if world.environment != null:
			world.environment.glow_enabled = not light_graphics
