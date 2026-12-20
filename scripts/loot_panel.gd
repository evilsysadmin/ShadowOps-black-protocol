extends PanelContainer

# The list shown over a body being searched. Plain text rows, numbered, so the
# keys are on screen: a number takes that item, T takes everything, G closes.

const FieldHud = preload("res://scripts/field_hud_style.gd")
const BodyLoot = preload("res://scripts/body_loot.gd")

var title_label: Label
var rows: VBoxContainer
var footer: Label
var status_label: Label

func _ready() -> void:
	name = "LootPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", FieldHud.surface(FieldHud.ACCENT, 0.86))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE)
	offset_left = -470
	offset_right = -24
	offset_top = -40
	offset_bottom = -20
	# Long rows push the panel out to the left, never off the right edge.
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 5)
	add_child(column)
	title_label = Label.new()
	FieldHud.dress(title_label, 16, FieldHud.ACCENT)
	column.add_child(title_label)
	rows = VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 3)
	column.add_child(rows)
	status_label = Label.new()
	FieldHud.dress(status_label, 13, FieldHud.AMBER)
	column.add_child(status_label)
	footer = Label.new()
	footer.text = "[T] Take all   ·   [G] or Esc to close"
	FieldHud.dress(footer, 13, FieldHud.MUTED)
	column.add_child(footer)
	hide()

func show_items(title: String, list: Array, current_weapon: String, status := "") -> void:
	title_label.text = title
	for child in rows.get_children():
		child.queue_free()
	status_label.text = status
	var number := 1
	for item in list:
		var row := Label.new()
		var gone := bool(item["taken"])
		row.text = ("    taken  ·  " if gone else "[%d]  " % number) + BodyLoot.describe(item, current_weapon)
		FieldHud.dress(row, 15, FieldHud.MUTED if gone else FieldHud.TEXT)
		rows.add_child(row)
		number += 1
	show()
