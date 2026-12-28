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
# Light graphics with the jagged edges taken off: the half-way choice for a
# machine that stutters at full quality. Bloom and the rest stay off.
var smooth_edges := false
const SMOOTH_SCALE := 0.85
# How far the view turns for the same movement of a mouse or a thumb.
var look_sensitivity := 1.0
const LOOK_MIN := 0.3
const LOOK_MAX := 2.5
var invert_look := false
# One-line lessons on the first job.
var field_tips := true
# The alarm and police sirens can be switched off for the player's ears: the
# alarm itself carries on for everybody else.
var siren_sound := true
const SIRENS := "sirens"
const HUSHED_DB := -80.0
# A browser only goes full screen when asked by hand, so it is kept for desktop builds.
var fullscreen := false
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
		var look: Variant = config.get_value("controls", "look_sensitivity", 1.0)
		if look is float or look is int:
			look_sensitivity = clampf(float(look), LOOK_MIN, LOOK_MAX)
		invert_look = config.get_value("controls", "invert_look", false) == true
		field_tips = config.get_value("game", "field_tips", true) == true
		siren_sound = config.get_value("audio", "siren_sound", true) == true
		fullscreen = config.get_value("video", "fullscreen", false) == true
		if config.has_section_key("video", "light_graphics"):
			light_graphics = config.get_value("video", "light_graphics", false) == true
		else:
			light_graphics = integrated_gpu()
		smooth_edges = config.get_value("video", "smooth_edges", false) == true
	else:
		light_graphics = integrated_gpu()
	cheap_text_shadows()
	apply_graphics()
	if fullscreen and not OS.has_feature("web"):
		apply_fullscreen()
	add_child(preload("res://scripts/perf_overlay.gd").new())

# The engine's default puts a one pixel outline round every text shadow, and
# drawing it takes two draw calls a letter: the HUD alone came to several hundred.
# A plain offset shadow looks all but the same and draws with its text.
func cheap_text_shadows() -> void:
	var theme := ThemeDB.get_default_theme()
	theme.set_constant("shadow_outline_size", "Label", 0)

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

# One setting, written beside whatever else the file holds.
func store(section: String, key: String, value: Variant) -> bool:
	var config := ConfigFile.new()
	if FileAccess.file_exists(PATH) and config.load(PATH) != OK:
		return false
	config.set_value(section, key, value)
	if config.save(TEMP_PATH) != OK:
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(TEMP_PATH), ProjectSettings.globalize_path(PATH)) == OK

func save_light_graphics(on: bool) -> bool:
	if not store("video", "light_graphics", on):
		return false
	light_graphics = on
	apply_graphics()
	return true

func save_smooth_edges(on: bool) -> bool:
	if not store("video", "smooth_edges", on):
		return false
	smooth_edges = on
	apply_graphics()
	return true

func save_look_sensitivity(value: float) -> bool:
	if not is_finite(value):
		return false
	look_sensitivity = clampf(value, LOOK_MIN, LOOK_MAX)
	return store("controls", "look_sensitivity", look_sensitivity)

func save_invert_look(on: bool) -> bool:
	invert_look = on
	return store("controls", "invert_look", on)

func save_field_tips(on: bool) -> bool:
	field_tips = on
	return store("game", "field_tips", on)

# A siren player, at the volume it has when it is wanted.
func add_siren(player: Node) -> void:
	player.set_meta("loud_db", player.get("volume_db"))
	player.add_to_group(SIRENS)
	tune_siren(player)

func tune_siren(player: Node) -> void:
	player.set("volume_db", float(player.get_meta("loud_db")) if siren_sound else HUSHED_DB)

func save_siren_sound(on: bool) -> bool:
	siren_sound = on
	if is_inside_tree():
		for player in get_tree().get_nodes_in_group(SIRENS):
			tune_siren(player)
	return store("audio", "siren_sound", on)

func save_fullscreen(on: bool) -> bool:
	fullscreen = on
	apply_fullscreen()
	return store("video", "fullscreen", on)

func apply_fullscreen() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)

# Applies to the running game at once: the window's smoothing and every
# environment already in the tree. New scenes read the flag when they grade.
func apply_graphics() -> void:
	if not is_inside_tree():
		return
	# Phones are always drawn light, whatever the switch says.
	var touch := get_node_or_null("/root/TouchControls")
	var handheld: bool = touch != null and touch.get("active") == true
	var thrifty: bool = light_graphics or handheld
	var smoothed: bool = smooth_edges and not handheld
	get_tree().root.msaa_3d = Viewport.MSAA_DISABLED if thrifty and not smoothed else Viewport.MSAA_2X
	get_tree().root.scaling_3d_scale = (SMOOTH_SCALE if smoothed else LIGHT_SCALE) if thrifty else 1.0
	Engine.physics_ticks_per_second = LIGHT_TICKS if thrifty else FULL_TICKS
	for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var world := node as WorldEnvironment
		if world.environment != null:
			world.environment.glow_enabled = not light_graphics
