extends PanelContainer

# The list shown over a body being searched. Each item is a card with its icon,
# the number to press, what it does and how it compares with what is in hand.
# A number takes that item, T takes everything, G or Esc closes.

const FieldHud = preload("res://scripts/field_hud_style.gd")
const ItemCard = preload("res://scripts/item_card.gd")
const Inventory = preload("res://scripts/inventory.gd")

var title_label: Label
var rows: VBoxContainer
var footer: HBoxContainer
var status_label: Label
var weight_bar: Control
var item_count := 0

func _ready() -> void:
	name = "LootPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := FieldHud.surface(FieldHud.ACCENT, 0.90)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	add_theme_stylebox_override("panel", style)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE)
	offset_left = -490
	offset_right = -24
	offset_top = -40
	offset_bottom = -20
	# Long rows push the panel out to the left, never off the right edge.
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	title_label = Label.new()
	FieldHud.dress(title_label, 17, FieldHud.ACCENT)
	column.add_child(title_label)
	column.add_child(HSeparator.new())
	rows = VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 4)
	column.add_child(rows)
	status_label = Label.new()
	FieldHud.dress(status_label, 12, FieldHud.AMBER)
	column.add_child(status_label)
	weight_bar = ItemCard.bar(0.0, FieldHud.ACCENT)
	column.add_child(weight_bar)
	footer = HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", 6)
	column.add_child(footer)
	for entry in [[["T"], "Take all"], [["G", "Esc"], "Close"]]:
		for key in entry[0]:
			footer.add_child(ItemCard.keycap(key, false))
		var label := Label.new()
		label.text = entry[1]
		FieldHud.dress(label, 13, FieldHud.MUTED)
		footer.add_child(label)
	hide()

# Which body slot each shown number stands for.
var slots: Array[int] = []

func slot_for(number_index: int) -> int:
	return slots[number_index] if number_index >= 0 and number_index < slots.size() else -1

# weight / capacity (kg) draw the carry bar; status is the line above it.
func show_items(title: String, list: Array, current_weapon: String, status := "", weight := -1.0, capacity := 0.0) -> void:
	title_label.text = title
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	status_label.text = status
	var held_condition := Inventory.active_condition()
	# What has been taken is gone from the list; the number keys follow what is shown.
	slots.clear()
	var open_items: Array = []
	for index in list.size():
		if not bool(list[index]["taken"]):
			slots.append(index)
			open_items.append(list[index])
	var number := 1
	for item in open_items:
		var spec := ItemCard.loot_spec(item, current_weapon, held_condition)
		spec["state"] = "normal"
		spec["key"] = str(number)
		spec["compact"] = open_items.size() > 4
		rows.add_child(ItemCard.build(spec))
		number += 1
	if open_items.is_empty():
		var empty := Label.new()
		empty.text = "Nothing left on him."
		FieldHud.dress(empty, 14, FieldHud.MUTED)
		rows.add_child(empty)
	item_count = open_items.size()
	if weight >= 0.0 and capacity > 0.0:
		weight_bar.show()
		var ratio := weight / capacity
		weight_bar.set("value", clampf(ratio, 0.0, 1.0))
		var fill := StyleBoxFlat.new()
		fill.bg_color = FieldHud.CRITICAL if ratio > 0.9 else (FieldHud.AMBER if ratio > 0.7 else FieldHud.ACCENT)
		weight_bar.add_theme_stylebox_override("fill", fill)
	else:
		weight_bar.hide()
	show()
