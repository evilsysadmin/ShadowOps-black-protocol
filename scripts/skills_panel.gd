extends Control
# The agent's sheet: level, the four stats and the skills, and where the points
# go. Laid over whatever screen asked for it; Esc or Close takes it away.

signal closed

const Progress = preload("res://scripts/progress.gd")
const Typography = preload("res://scripts/typography.gd")
const INK := Color(0.035, 0.05, 0.06, 0.97)
const TEAL := Color(0.45, 0.92, 0.84)
const AMBER := Color(0.95, 0.72, 0.36)
const DIM := Color(0.62, 0.68, 0.70)

var header: Label
var rows: VBoxContainer
var stat_buttons: Dictionary = {}
var skill_buttons: Dictionary = {}

func _ready() -> void:
	name = "SkillsPanel"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = INK
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	header = label("", 26, TEAL)
	header.add_theme_font_override("font", Typography.HEADING)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(header)
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(110, 44)
	close.pressed.connect(shut)
	top.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)
	refresh()

func label(text: String, size: int, color: Color) -> Label:
	var made := Label.new()
	made.text = text
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", color)
	return made

func row(title: String, tell: String, button_text: String, enabled: bool, action: Callable, bright: bool) -> Button:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	rows.add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	line.add_child(words)
	words.add_child(label(title, 19, AMBER if bright else Color.WHITE))
	var small := label(tell, 14, DIM)
	small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(small)
	var button := Button.new()
	button.text = button_text
	button.disabled = not enabled
	button.custom_minimum_size = Vector2(170, 42)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	line.add_child(button)
	return button

func refresh() -> void:
	header.text = "THE AGENT  ·  " + Progress.summary()
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	rows.add_child(label("STATS", 15, TEAL))
	var free := Progress.points_free()
	for stat in Progress.STATS:
		var rank := Progress.rank(stat)
		var full: bool = rank >= Progress.STAT_RANKS
		var title := "%s   %s%s" % [Progress.STATS[stat]["name"], "■".repeat(rank), "□".repeat(Progress.STAT_RANKS - rank)]
		stat_buttons[stat] = row(title, Progress.STATS[stat]["tell"], "Full" if full else "Train (1 point)", not full and free > 0, _train.bind(stat), rank > 0)
	rows.add_child(label("WEAPONS", 15, TEAL))
	for kind in Progress.WEAPON_SKILLS:
		var rank := Progress.rank(kind)
		var full: bool = rank >= Progress.WEAPON_RANKS
		var title := "%s   %s%s" % [Progress.WEAPON_SKILLS[kind]["name"], "■".repeat(rank), "□".repeat(Progress.WEAPON_RANKS - rank)]
		stat_buttons[kind] = row(title, Progress.WEAPON_SKILLS[kind]["tell"], "Full" if full else "Train (1 point)", not full and free > 0, _train.bind(kind), rank > 0)
	rows.add_child(label("SKILLS", 15, TEAL))
	for skill in Progress.SKILLS:
		var entry: Dictionary = Progress.SKILLS[skill]
		var why := Progress.why_not(skill)
		var text := "Learn (%d point%s)" % [entry["cost"], "" if int(entry["cost"]) == 1 else "s"] if why == "" else why
		skill_buttons[skill] = row(entry["name"], entry["tell"], text, why == "", _learn.bind(skill), Progress.has(skill))

func _train(stat: String) -> void:
	if Progress.raise_stat(stat):
		refresh()

func _learn(skill: String) -> void:
	if Progress.buy(skill):
		refresh()

func shut() -> void:
	closed.emit()
	queue_free()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ESCAPE, KEY_K]:
		get_viewport().set_input_as_handled()
		shut()
