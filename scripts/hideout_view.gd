extends Control

# The bed. Sit down with the laptop and a pencil and decide what the place gets next.

const Typography = preload("res://scripts/typography.gd")
const Hideout = preload("res://scripts/hideout.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const SAFEHOUSE := "res://scenes/safehouse.tscn"
var transitioning := false
var credits_label: Label
var list: VBoxContainer
var notice: Label
var buy_buttons: Dictionary = {}

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.055, 0.085, 0.10)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 640
	panel.add_theme_constant_override("separation", 8)
	center.add_child(panel)
	line(panel, "SHADOWOPS / THE PLACE", 18, FieldHud.ACCENT)
	line(panel, "HIDEOUT", 36, Color(0.94, 0.94, 0.90))
	line(panel, "A cot, a cheap laptop and a footlocker. Nobody gives a nameless freelancer more. Fix the place up as the work pays.", 17, FieldHud.MUTED)
	credits_label = line(panel, "", 20, FieldHud.AMBER)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	panel.add_child(list)
	notice = line(panel, "", 16, FieldHud.CRITICAL)
	var back := Button.new()
	back.text = "Back to the room"
	back.pressed.connect(go_back)
	panel.add_child(back)
	refresh()

func refresh() -> void:
	var credits := Campaign.available_credits()
	credits_label.text = "%d credits free after rent" % credits
	for child in list.get_children():
		child.queue_free()
	buy_buttons.clear()
	for id in Hideout.CATALOG:
		var info: Dictionary = Hideout.CATALOG[id]
		var mine := Hideout.has(id)
		var frame := PanelContainer.new()
		frame.name = "Upgrade_" + id
		frame.add_theme_stylebox_override("panel", FieldHud.surface(FieldHud.ACCENT if mine else FieldHud.AMBER, 0.92))
		list.add_child(frame)
		var column := VBoxContainer.new()
		frame.add_child(column)
		var head := HBoxContainer.new()
		column.add_child(head)
		var title := line(head, str(info["name"]), 22, FieldHud.TEXT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var button := Button.new()
		button.name = "Buy"
		button.text = "INSTALLED" if mine else "Buy for %d" % int(info["cost"])
		button.disabled = mine or not bool(Hideout.can_buy(id, credits)["ok"])
		button.pressed.connect(buy.bind(id))
		head.add_child(button)
		buy_buttons[id] = button
		line(column, str(info["text"]), 16, FieldHud.MUTED)

func buy(id: String) -> void:
	var check := Hideout.can_buy(id, Campaign.available_credits())
	if not bool(check["ok"]):
		notice.text = str(check["why"])
		return
	if not Hideout.buy(id, Campaign.available_credits()):
		notice.text = "Could not save. Nothing changed."
		return
	notice.text = ""
	refresh()

func line(parent: Container, message: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	Typography.title(label, font_size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		go_back()

func go_back() -> void:
	if transitioning:
		return
	transitioning = true
	if SceneTransition.request(SAFEHOUSE, navigation_failed) != OK:
		transitioning = false

func navigation_failed(_result: int) -> void:
	transitioning = false
