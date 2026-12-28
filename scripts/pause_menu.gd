extends CanvasLayer

const Typography = preload("res://scripts/typography.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const BINDINGS := [["WASD", "Move"], ["Shift", "Sprint (loud)"], ["Ctrl / V", "Sneak"], ["C", "Cover"], ["Q", "Swap shoulder"], ["E", "Use / knock out / drag"], ["1 / 2", "Garrote / knife (if carried)"], ["Hold F", "Aim lure"], ["RMB", "Aim"], ["LMB", "Fire (loud)"], ["R", "Reload"], ["M", "Tactical map"], ["F1", "All controls"]]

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
	overlay.color = Color(0.015, 0.03, 0.04, 0.96)
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Scrolls if a screen is ever too small: nothing here may be out of reach.
	var scroll := ScrollContainer.new()
	scroll.name = "PauseScroll"
	overlay.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var frame := PanelContainer.new()
	var frame_style := FieldHud.surface(FieldHud.ACCENT, 0.97)
	frame_style.content_margin_left = 26.0
	frame_style.content_margin_right = 26.0
	frame_style.content_margin_top = 20.0
	frame_style.content_margin_bottom = 22.0
	frame.add_theme_stylebox_override("panel", frame_style)
	center.add_child(frame)
	# Keys on the left, settings and the ways out on the right: side by side they
	# fit a wide screen, which one long column did not.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	frame.add_child(columns)
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 460
	panel.add_theme_constant_override("separation", 12)
	columns.add_child(panel)
	var eyebrow := Label.new()
	eyebrow.text = "SHADOWOPS / FIELD"
	eyebrow.add_theme_font_size_override("font_size", 14)
	eyebrow.add_theme_color_override("font_color", FieldHud.ACCENT)
	panel.add_child(eyebrow)
	var heading := Label.new()
	heading.text = "OPERATION PAUSED"
	heading.add_theme_font_size_override("font_size", 32)
	Typography.title(heading, 32)
	heading.add_theme_color_override("font_color", FieldHud.TEXT)
	panel.add_child(heading)
	var details := Label.new()
	details.text = "Simulation suspended." if TouchControls.active else "Simulation suspended. ESC to resume."
	details.add_theme_color_override("font_color", FieldHud.MUTED)
	panel.add_child(details)
	if bool(agent.get("field_mode")) and not TouchControls.active:
		panel.add_child(HSeparator.new())
		var keys := GridContainer.new()
		keys.name = "PauseControls"
		keys.columns = 4
		keys.add_theme_constant_override("h_separation", 10)
		keys.add_theme_constant_override("v_separation", 6)
		panel.add_child(keys)
		# Two bindings a row: a key tag, then what it does.
		for binding in BINDINGS:
			var tag := Label.new()
			tag.text = String(binding[0])
			tag.custom_minimum_size.x = 66
			tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			FieldHud.dress(tag, 13, FieldHud.ACCENT, true)
			var tag_style := FieldHud.surface(FieldHud.ACCENT, 0.9)
			tag_style.border_width_left = 0
			tag_style.border_width_bottom = 2
			tag_style.content_margin_left = 6.0
			tag_style.content_margin_right = 6.0
			tag_style.content_margin_top = 3.0
			tag_style.content_margin_bottom = 3.0
			tag.add_theme_stylebox_override("normal", tag_style)
			keys.add_child(tag)
			var action := Label.new()
			action.text = String(binding[1])
			action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			action.add_theme_font_size_override("font_size", 15)
			action.add_theme_color_override("font_color", FieldHud.TEXT)
			keys.add_child(action)
		var controls := VBoxContainer.new()
		controls.custom_minimum_size.x = 520
		controls.add_theme_constant_override("separation", 12)
		columns.add_child(controls)
		panel = controls
	var audio := VBoxContainer.new()
	audio.set_script(preload("res://scripts/audio_settings.gd"))
	panel.add_child(audio)
	resume_button = Button.new()
	resume_button.text = "Resume"
	resume_button.custom_minimum_size.y = 48
	resume_button.pressed.connect(resume)
	panel.add_child(resume_button)
	# Between jobs everything is saved, so leaving for the front door costs nothing.
	if not bool(agent.get("field_mode")):
		var menu := Button.new()
		menu.name = "MainMenuButton"
		menu.text = "Main menu"
		menu.custom_minimum_size.y = 42
		menu.pressed.connect(to_main_menu)
		panel.add_child(menu)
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
	abandon_message.add_theme_color_override("font_color", FieldHud.AMBER)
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
		# With a body being searched, Esc puts the list away first, so a search
		# interrupted by gunfire ends in one key press and the fight goes on.
		var inventory: Node = agent.get("field_inventory")
		if is_instance_valid(inventory) and bool(inventory.get("shown")):
			inventory.call("close")
			return
		var mission := agent.get_parent().get_node_or_null("Mission")
		if is_instance_valid(mission) and mission.get("loot_body") != null:
			mission.call("close_loot")
			return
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

func to_main_menu() -> void:
	if not owns_pause or bool(agent.get("field_mode")):
		return
	# A scene change is refused while the tree is paused.
	resume()
	if SceneTransition.request("res://scenes/main_menu.tscn") != OK:
		push_warning("Unable to open the main menu.")
		pause_game()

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
