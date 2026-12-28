extends VBoxContainer

var effects_slider: HSlider
var ambient_slider: HSlider
var music_slider: HSlider
var status: Label

func _ready() -> void:
	effects_slider = add_volume_row("Effects", GameSettings.effects_volume)
	ambient_slider = add_volume_row("Ambience", GameSettings.ambient_volume)
	music_slider = add_volume_row("Music", GameSettings.music_volume)
	var actions := HBoxContainer.new()
	add_child(actions)
	var apply := Button.new()
	apply.text = "Save audio"
	apply.pressed.connect(_save)
	actions.add_child(apply)
	status = Label.new()
	actions.add_child(status)
	var sirens := CheckButton.new()
	sirens.name = "SirenSound"
	sirens.text = "Hear alarm and police sirens  (N in the field)"
	sirens.button_pressed = GameSettings.siren_sound
	sirens.toggled.connect(func(on: bool) -> void:
		status.text = "Saved" if GameSettings.save_siren_sound(on) else "Save failed"
	)
	add_child(sirens)
	var light := CheckButton.new()
	light.name = "LightGraphics"
	light.text = "Light graphics (faster: softer picture, no bloom)"
	light.button_pressed = GameSettings.light_graphics
	light.toggled.connect(func(on: bool) -> void:
		status.text = "Saved" if GameSettings.save_light_graphics(on) else "Save failed"
	)
	add_child(light)
	var smooth := CheckButton.new()
	smooth.name = "SmoothEdges"
	smooth.text = "Smooth edges with light graphics (a little slower)"
	smooth.button_pressed = GameSettings.smooth_edges
	# Greyed out with full graphics, which smooth them anyway; phones are
	# always drawn light.
	smooth.disabled = not GameSettings.light_graphics
	smooth.visible = not TouchControls.active
	smooth.toggled.connect(func(on: bool) -> void:
		status.text = "Saved" if GameSettings.save_smooth_edges(on) else "Save failed"
	)
	light.toggled.connect(func(on: bool) -> void:
		smooth.disabled = not on
	)
	add_child(smooth)
	add_look_controls()
	if TouchControls.active:
		enlarge(self)

# Sliders and ticks a thumb can hit, in words a phone can show.
func enlarge(host: Node) -> void:
	for child in host.get_children():
		if child is HSlider:
			child.custom_minimum_size = Vector2(240, 44)
		elif child is Button:
			child.custom_minimum_size.y = 46
		if child is Button or child is Label:
			child.add_theme_font_size_override("font_size", 20)
		enlarge(child)

# How the view answers the hand. These take effect and are kept at once.
func add_look_controls() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var title := Label.new()
	title.text = "Look speed"
	title.custom_minimum_size.x = 92
	row.add_child(title)
	var slider := HSlider.new()
	slider.name = "LookSpeed"
	slider.min_value = GameSettings.LOOK_MIN
	slider.max_value = GameSettings.LOOK_MAX
	slider.step = 0.1
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 140
	slider.value = GameSettings.look_sensitivity
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size.x = 48
	value_label.text = "%d%%" % roundi(slider.value * 100.0)
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = "%d%%" % roundi(value * 100.0)
		if not GameSettings.save_look_sensitivity(value):
			status.text = "Save failed"
	)
	var switches := HBoxContainer.new()
	switches.add_theme_constant_override("separation", 18)
	add_child(switches)
	var invert := CheckButton.new()
	invert.name = "InvertLook"
	invert.text = "Invert look up / down"
	invert.button_pressed = GameSettings.invert_look
	invert.toggled.connect(func(on: bool) -> void:
		if not GameSettings.save_invert_look(on):
			status.text = "Save failed"
	)
	switches.add_child(invert)
	var tips := CheckButton.new()
	tips.name = "FieldTips"
	tips.text = "First-job tips"
	tips.button_pressed = GameSettings.field_tips
	tips.toggled.connect(func(on: bool) -> void:
		if not GameSettings.save_field_tips(on):
			status.text = "Save failed"
	)
	switches.add_child(tips)
	var Difficulty := preload("res://scripts/difficulty.gd")
	var ruthless := CheckButton.new()
	ruthless.name = "Ruthless"
	ruthless.text = "Ruthless security (from the next job)"
	ruthless.button_pressed = Difficulty.ruthless()
	ruthless.toggled.connect(func(on: bool) -> void:
		if not Difficulty.choose(on):
			status.text = "Save failed"
	)
	add_child(ruthless)
	# A phone is already full screen.
	if TouchControls.active:
		return
	var full := CheckButton.new()
	full.name = "FullScreen"
	full.text = "Full screen"
	full.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	full.toggled.connect(func(on: bool) -> void:
		if not GameSettings.save_fullscreen(on):
			status.text = "Save failed"
	)
	switches.add_child(full)

func add_volume_row(caption: String, initial: float) -> HSlider:
	var row := HBoxContainer.new()
	add_child(row)
	var title := Label.new()
	title.text = caption
	title.custom_minimum_size.x = 92
	row.add_child(title)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 140
	slider.value = initial
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size.x = 48
	value_label.text = "%d%%" % roundi(initial * 100.0)
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = "%d%%" % roundi(value * 100.0)
		if is_instance_valid(status):
			status.text = "Unsaved"
	)
	return slider

func _save() -> void:
	status.text = "Saved" if GameSettings.save_audio_volumes(effects_slider.value, ambient_slider.value, music_slider.value) else "Save failed"
