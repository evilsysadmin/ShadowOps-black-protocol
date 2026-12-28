extends Control
# The front door: carry on, start over, pick another game or change settings.

const Typography = preload("res://scripts/typography.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const SaveSlots = preload("res://scripts/save_slots.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const Practice = preload("res://scripts/practice.gd")
const Session = preload("res://scripts/session.gd")
const Checkpoint = preload("res://scripts/checkpoint.gd")
const Operations = preload("res://scripts/operation_catalog.gd")
# Every story job, for trying one out without playing up to it (F2 on the front page).
const JOBS := [Operations.HOTEL, Operations.ARCHIVE, Operations.RELAY, Operations.CASINO, Operations.DOCKS, Operations.VILLA, Operations.FEAST, Operations.EMBASSY]
const SAFEHOUSE := "res://scenes/safehouse.tscn"
const BACKDROP := "res://assets/ui/menu_backdrop.jpg"
const RAIN := preload("res://scripts/menu_rain.gdshader")
const RED := Color(0.86, 0.15, 0.11)

enum Page { MAIN, NEW_GAME, LOAD, OPTIONS, PRACTICE }

var column: VBoxContainer
var page := Page.MAIN
var notice: Label
var title: Label
# The slot whose "Delete" has been pressed once.
var doomed := 0

func _ready() -> void:
	# Whatever a practice run changed is undone before anything is shown.
	var restored := Practice.end()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var picture := TextureRect.new()
	if ResourceLoader.exists(BACKDROP):
		picture.texture = load(BACKDROP)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rain := ColorRect.new()
	rain.name = "Rain"
	rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var falling := ShaderMaterial.new()
	falling.shader = RAIN
	rain.material = falling
	add_child(rain)
	rain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := TextureRect.new()
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(0.01, 0.02, 0.03, 0.94), Color(0.01, 0.02, 0.03, 0.66), Color(0.01, 0.02, 0.03, 0.0)])
	fade.gradient.offsets = PackedFloat32Array([0.0, 0.34, 0.68])
	shade.texture = fade
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	margin.offset_right = 620
	margin.add_theme_constant_override("margin_left", 72)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 40)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	margin.add_child(stack)
	var eyebrow := Label.new()
	eyebrow.text = "S H A D O W O P S"
	FieldHud.dress(eyebrow, 17, RED)
	stack.add_child(eyebrow)
	title = Label.new()
	Typography.title(title, 92)
	title.add_theme_constant_override("line_spacing", -22)
	title.add_theme_color_override("font_color", FieldHud.TEXT)
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.6))
	title.add_theme_constant_override("shadow_offset_y", 4)
	stack.add_child(title)
	var rule := ColorRect.new()
	rule.color = RED
	rule.custom_minimum_size = Vector2(72, 4)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stack.add_child(rule)
	var gap := Control.new()
	gap.custom_minimum_size.y = 20
	stack.add_child(gap)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	stack.add_child(column)
	notice = Label.new()
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	FieldHud.dress(notice, 15, FieldHud.AMBER)
	stack.add_child(notice)
	show_page(Page.MAIN)
	if not restored:
		notice.text = "Could not put your game back after practising."

func button(text: String, action: Callable, host: Control = null) -> Button:
	var made := Button.new()
	made.text = text
	made.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# Thumbs need more than a cursor does.
	made.custom_minimum_size = Vector2(360, 60 if TouchControls.active else 46)
	made.add_theme_font_size_override("font_size", 26)
	Typography.title(made, 26)
	made.add_theme_color_override("font_color", Color(FieldHud.TEXT, 0.72))
	made.add_theme_color_override("font_disabled_color", Color(FieldHud.MUTED, 0.45))
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		made.add_theme_color_override(state, Color.WHITE)
	# No boxes: a red bar and a wash of light mark the one in hand.
	for state in ["normal", "disabled", "hover", "pressed", "focus"]:
		var lit: bool = state in ["hover", "pressed", "focus"]
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.55, 0.70, 0.85, 0.11 if lit else 0.0)
		box.border_color = RED if lit else Color(1, 1, 1, 0.14)
		box.border_width_left = 4 if lit else 1
		box.content_margin_left = 18.0 if lit else 21.0
		box.content_margin_right = 12.0
		made.add_theme_stylebox_override(state, box)
	# The mouse and the keys point at the same entry.
	made.mouse_entered.connect(func() -> void:
		if not made.disabled:
			made.grab_focus())
	made.pressed.connect(action)
	if host == null:
		made.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		column.add_child(made)
	else:
		host.add_child(made)
	return made

func line(text: String, size := 17, tint: Color = FieldHud.TEXT) -> Label:
	var made := Label.new()
	made.text = text
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.custom_minimum_size.x = 460
	FieldHud.dress(made, size, tint)
	column.add_child(made)
	return made

func show_page(next: Page) -> void:
	page = next
	# The front page wears the title like a poster; the others need the room.
	var front := page == Page.MAIN
	title.text = "BLACK\nPROTOCOL" if front else "BLACK PROTOCOL"
	title.add_theme_font_size_override("font_size", 92 if front else 52)
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	notice.text = ""
	var first: Button = null
	match page:
		Page.MAIN:
			var waiting := Session.read()
			if SaveSlots.has_game(SaveSlots.active()) or not waiting.is_empty():
				first = button("Continue", play)
				var found := SaveSlots.describe(SaveSlots.active()).replace("  ·  current", "")
				if str(waiting.get("scene", "")) != "":
					found += "\nIn the middle of: " + Operations.title_for(str(waiting["operation"]))
				elif not SaveSlots.has_game(SaveSlots.active()):
					found = "At the safehouse"
				var saved := line(found, 14, FieldHud.MUTED)
				saved.name = "SaveLine"
				var indent := StyleBoxEmpty.new()
				indent.content_margin_left = 22.0
				saved.add_theme_stylebox_override("normal", indent)
			var fresh := button("New game", ask_new_game)
			if first == null:
				first = fresh
			button("Load game", func() -> void: show_page(Page.LOAD))
			button("Options", func() -> void: show_page(Page.OPTIONS))
			# A browser tab is closed by the browser.
			if not OS.has_feature("web"):
				button("Quit", func() -> void: get_tree().quit())
		Page.NEW_GAME:
			line("Start a new game?")
			if SaveSlots.has_game(SaveSlots.active()) and SaveSlots.free_slot() == 0:
				line("All %d slots are taken. Delete one in Load game first." % SaveSlots.COUNT, 15, FieldHud.AMBER)
				first = button("Load game", func() -> void: show_page(Page.LOAD))
			else:
				if SaveSlots.has_game(SaveSlots.active()):
					line("Your current game stays in slot %d." % SaveSlots.active(), 15, FieldHud.MUTED)
				line("Ruthless security notices sooner, shoots sooner and hurts more.", 15, FieldHud.MUTED)
				first = button("Start  ·  Professional", start_new.bind(false))
				button("Start  ·  Ruthless", start_new.bind(true))
			var back := button("Back", func() -> void: show_page(Page.MAIN))
			if first == null:
				first = back
		Page.LOAD:
			for slot in range(1, SaveSlots.COUNT + 1):
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 8)
				column.add_child(row)
				var taken := SaveSlots.has_game(slot)
				var pick := button(SaveSlots.describe(slot), load_slot.bind(slot), row)
				pick.custom_minimum_size = Vector2(410, 58 if TouchControls.active else 44)
				pick.add_theme_font_size_override("font_size", 17)
				pick.disabled = not taken
				if taken:
					var drop := button("Sure?" if doomed == slot else "Delete", delete_slot.bind(slot), row)
					drop.custom_minimum_size = Vector2(100, 58 if TouchControls.active else 44)
					drop.add_theme_font_size_override("font_size", 17)
					if first == null:
						first = pick
			var back := button("Back", func() -> void: show_page(Page.MAIN))
			if first == null:
				first = back
		Page.PRACTICE:
			line("Practice any job. Nothing you do there is kept.", 15, FieldHud.MUTED)
			for job in JOBS:
				var pick := button(Operations.title_for(job), practise.bind(job))
				pick.custom_minimum_size.y = 40
				pick.add_theme_font_size_override("font_size", 20)
				if first == null:
					first = pick
			button("Back", func() -> void: show_page(Page.MAIN))
		Page.OPTIONS:
			var audio := VBoxContainer.new()
			audio.custom_minimum_size.x = 420
			audio.set_script(preload("res://scripts/audio_settings.gd"))
			column.add_child(audio)
			first = button("Back", func() -> void: show_page(Page.MAIN))
	if first != null:
		first.grab_focus()

func ask_new_game() -> void:
	show_page(Page.NEW_GAME)

func start_new(ruthless := false) -> void:
	if SaveSlots.new_game() and Difficulty.choose(ruthless):
		play()
	else:
		notice.text = "Could not start a new game."

func load_slot(slot: int) -> void:
	doomed = 0
	if SaveSlots.switch_to(slot):
		play()
	else:
		notice.text = "Could not load that game."

# A first press asks; the second does it.
func delete_slot(slot: int) -> void:
	if doomed != slot:
		doomed = slot
		show_page(Page.LOAD)
		return
	doomed = 0
	var done := SaveSlots.delete(slot)
	show_page(Page.LOAD)
	if not done:
		notice.text = "Could not delete that game."

# Back to wherever he was: the job he was in the middle of, or the safehouse.
func play() -> void:
	var waiting := Session.read()
	var scene := str(waiting.get("scene", ""))
	if scene == "":
		if SceneTransition.request(SAFEHOUSE) != OK:
			notice.text = "Could not open the safehouse."
		return
	Campaign.selected_operation = waiting["operation"]
	Campaign.selected_relay_route = waiting["route"]
	Checkpoint.clear()
	if not (waiting["snapshot"] as Dictionary).is_empty():
		Checkpoint.kept = waiting["snapshot"]
		Checkpoint.resume = true
	if SceneTransition.request(scene) != OK:
		notice.text = "Could not open the job."

func practise(operation: String) -> void:
	if not Practice.begin():
		notice.text = "Could not set your game aside."
		return
	# Some jobs read how the first one ended.
	if Campaign.intel_choice.is_empty():
		Campaign.intel_choice = "retain"
	if SceneTransition.request(Operations.scene_for(operation)) != OK:
		Practice.end()
		notice.text = "Could not open that job."

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2 and page == Page.MAIN:
		get_viewport().set_input_as_handled()
		show_page(Page.PRACTICE)
		return
	if event.is_action_pressed("ui_cancel") and page != Page.MAIN:
		get_viewport().set_input_as_handled()
		doomed = 0
		show_page(Page.MAIN)
