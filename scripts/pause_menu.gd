extends CanvasLayer

var agent: CharacterBody3D
var overlay: ColorRect
var resume_button: Button
var owns_pause := false
var abandon_button: Button
var abandon_confirmation: VBoxContainer
var abandon_message: Label
var cancel_abandon_button: Button

func _ready() -> void:
	agent = get_parent() as CharacterBody3D
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	overlay = ColorRect.new()
	overlay.color = Color(0.025, 0.045, 0.055, 0.94)
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 440
	panel.add_theme_constant_override("separation", 18)
	center.add_child(panel)
	var heading := Label.new()
	heading.text = "OPERATION PAUSED"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 32)
	panel.add_child(heading)
	var details := Label.new()
	details.text = "Simulation suspended." if TouchControls.active else "Simulation suspended. ESC to resume."
	details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(details)
	if bool(agent.get("field_mode")) and not TouchControls.active:
		var keys := Label.new()
		keys.name = "PauseControls"
		keys.text = "WASD move · Shift sprint (loud) · Ctrl crouch · C cover · Q shoulder\nE interact / takedown · hold F lure · RMB aim · LMB fire · R reload"
		keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		keys.add_theme_font_size_override("font_size", 14)
		keys.add_theme_color_override("font_color", Color(0.68, 0.76, 0.78))
		panel.add_child(keys)
	var audio := VBoxContainer.new()
	audio.set_script(preload("res://scripts/audio_settings.gd"))
	panel.add_child(audio)
	resume_button = Button.new()
	resume_button.text = "Resume"
	resume_button.custom_minimum_size.y = 48
	resume_button.pressed.connect(resume)
	panel.add_child(resume_button)
	abandon_button = Button.new()
	abandon_button.text = "Abandon operation"
	abandon_button.custom_minimum_size.y = 42
	abandon_button.pressed.connect(request_abandon)
	panel.add_child(abandon_button)
	abandon_button.visible = bool(agent.get("field_mode"))
	abandon_confirmation = VBoxContainer.new()
	abandon_confirmation.add_theme_constant_override("separation", 8)
	panel.add_child(abandon_confirmation)
	abandon_message = Label.new()
	abandon_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	abandon_confirmation.add_child(abandon_message)
	var choices := HBoxContainer.new()
	abandon_confirmation.add_child(choices)
	cancel_abandon_button = Button.new()
	cancel_abandon_button.text = "Keep playing"
	cancel_abandon_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_abandon_button.pressed.connect(cancel_abandon)
	choices.add_child(cancel_abandon_button)
	var confirm_button := Button.new()
	confirm_button.text = "Return to safehouse"
	confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_button.pressed.connect(confirm_abandon)
	choices.add_child(confirm_button)
	abandon_confirmation.hide()
	overlay.hide()

func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel") or event.is_echo():
		return
	if owns_pause:
		get_viewport().set_input_as_handled()
		if abandon_confirmation.visible:
			cancel_abandon()
		else:
			resume()
	elif not get_tree().paused and bool(agent.get("controls_enabled")):
		get_viewport().set_input_as_handled()
		pause_game()

func pause_game() -> void:
	if owns_pause or get_tree().paused or not bool(agent.get("controls_enabled")):
		return
	owns_pause = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	overlay.show()
	resume_button.grab_focus()

func resume() -> void:
	if not owns_pause:
		return
	cancel_abandon()
	owns_pause = false
	overlay.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false

func can_abandon() -> bool:
	return owns_pause and get_tree().paused and bool(agent.get("field_mode")) and bool(agent.get("controls_enabled"))

func request_abandon() -> void:
	if not can_abandon():
		return
	abandon_button.hide()
	abandon_message.text = "Discard this deployment?\nPreviously saved campaign progress is kept."
	abandon_confirmation.show()
	cancel_abandon_button.grab_focus()

func cancel_abandon() -> void:
	if not abandon_confirmation.visible:
		return
	abandon_confirmation.hide()
	abandon_button.visible = bool(agent.get("field_mode"))
	if owns_pause and abandon_button.visible:
		abandon_button.grab_focus()

func confirm_abandon() -> void:
	if not can_abandon() or not abandon_confirmation.visible:
		return
	# No completion or failure is recorded. The pause owner releases the tree on exit.
	var result := get_tree().change_scene_to_file("res://scenes/safehouse.tscn")
	if result != OK:
		abandon_message.text = "Unable to return to the safehouse. Try again or keep playing."

func _exit_tree() -> void:
	if owns_pause:
		get_tree().paused = false
