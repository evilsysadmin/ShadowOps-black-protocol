extends Control
# The front door: carry on, start over, pick another game or change settings.

const Typography = preload("res://scripts/typography.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const SaveSlots = preload("res://scripts/save_slots.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const SAFEHOUSE := "res://scenes/safehouse.tscn"
const BACKDROP := "res://assets/ui/menu_backdrop.jpg"

enum Page { MAIN, NEW_GAME, LOAD, OPTIONS }

var column: VBoxContainer
var page := Page.MAIN
var notice: Label
# The slot whose "Delete" has been pressed once.
var doomed := 0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var picture := TextureRect.new()
	if ResourceLoader.exists(BACKDROP):
		picture.texture = load(BACKDROP)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	# The night shot is darker than a backdrop wants to be.
	picture.modulate = Color(1.3, 1.3, 1.3)
	add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := TextureRect.new()
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(0.02, 0.035, 0.05, 0.9), Color(0.02, 0.035, 0.05, 0.55), Color(0.02, 0.035, 0.05, 0.0)])
	fade.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	shade.texture = fade
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	margin.offset_right = 620
	margin.add_theme_constant_override("margin_left", 72)
	margin.add_theme_constant_override("margin_top", 56)
	margin.add_theme_constant_override("margin_bottom", 40)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	margin.add_child(stack)
	var eyebrow := Label.new()
	eyebrow.text = "SHADOWOPS"
	FieldHud.dress(eyebrow, 18, FieldHud.MUTED)
	stack.add_child(eyebrow)
	var title := Label.new()
	title.text = "BLACK PROTOCOL"
	Typography.title(title, 62)
	title.add_theme_font_size_override("font_size", 62)
	title.add_theme_color_override("font_color", FieldHud.TEXT)
	stack.add_child(title)
	var rule := ColorRect.new()
	rule.color = Color(0.80, 0.12, 0.10)
	rule.custom_minimum_size = Vector2(120, 4)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stack.add_child(rule)
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	stack.add_child(gap)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	stack.add_child(column)
	notice = Label.new()
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	FieldHud.dress(notice, 15, FieldHud.AMBER)
	stack.add_child(notice)
	show_page(Page.MAIN)

func button(text: String, action: Callable, host: Control = null) -> Button:
	var made := Button.new()
	made.text = text
	made.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# Thumbs need more than a cursor does.
	made.custom_minimum_size = Vector2(360, 64 if TouchControls.active else 48)
	made.add_theme_font_size_override("font_size", 22)
	Typography.title(made, 22)
	for state in ["normal", "hover", "pressed", "focus"]:
		var lit: bool = state != "normal"
		var box := FieldHud.surface(FieldHud.ACCENT if lit else FieldHud.MUTED, 0.95 if lit else 0.6)
		box.content_margin_left = 20.0
		made.add_theme_stylebox_override(state, box)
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
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	notice.text = ""
	var first: Button = null
	match page:
		Page.MAIN:
			if SaveSlots.has_game(SaveSlots.active()):
				first = button("Continue", play)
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

func play() -> void:
	var result := SceneTransition.request(SAFEHOUSE)
	if result != OK:
		notice.text = "Could not open the safehouse."

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and page != Page.MAIN:
		get_viewport().set_input_as_handled()
		doomed = 0
		show_page(Page.MAIN)
