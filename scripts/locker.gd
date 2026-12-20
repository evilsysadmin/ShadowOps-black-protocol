extends Control
# The safehouse locker: everything the agent carries between jobs. Loot is
# permanent, so this is where it is looked over: weights, conditions, what to
# leave behind, and which gun goes out next.

const Weapons = preload("res://scripts/weapons.gd")
const Inventory = preload("res://scripts/inventory.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const Fence = preload("res://scripts/fence.gd")
const SAFEHOUSE := "res://scenes/safehouse.tscn"

var transitioning := false
var content: VBoxContainer
var weight_label: Label
var credits_label: Label
var weight_bar: ProgressBar
var status: Label

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Inventory.load_saved()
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
	panel.custom_minimum_size.x = 700
	panel.add_theme_constant_override("separation", 8)
	center.add_child(panel)
	line(panel, "SHADOWOPS / PERSONAL LOCKER", 18, FieldHud.ACCENT)
	line(panel, "CARRIED GEAR", 36, Color(0.94, 0.94, 0.90))
	credits_label = line(panel, "", 18, FieldHud.ACCENT)
	credits_label.name = "Credits"
	weight_label = line(panel, "", 18, FieldHud.AMBER)
	weight_bar = FieldHud.health_bar()
	weight_bar.custom_minimum_size.y = 10
	panel.add_child(weight_bar)
	content = VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)
	status = line(panel, "", 16, FieldHud.MUTED)
	status.name = "Status"
	var back := Button.new()
	back.text = "Return to safehouse"
	back.custom_minimum_size.y = 44
	back.pressed.connect(go_back)
	panel.add_child(back)
	back.grab_focus()
	refresh()

func refresh() -> void:
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	var carried := Inventory.stored_weight()
	var limit := Inventory.capacity()
	credits_label.text = "Credits %d   ·   what a fence pays for looted kit goes straight onto this" % Campaign.available_credits()
	weight_label.text = "Weight %.1f / %.1f kg" % [carried, limit]
	weight_bar.max_value = limit
	weight_bar.value = minf(carried, limit)
	weight_label.add_theme_color_override("font_color", FieldHud.CRITICAL if carried > limit + 0.0001 else FieldHud.AMBER)
	var starts_issued := Inventory.equipped == 0
	var issued := card(content, FieldHud.ACCENT if starts_issued else FieldHud.MUTED)
	issued.name = "Issued"
	var head := HBoxContainer.new()
	issued.add_child(head)
	var title := line(head, "ISSUED  " + Weapons.display_name(Campaign.current_weapon()), 20, FieldHud.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag(head, "STARTS WITH YOU" if starts_issued else "", FieldHud.ACCENT)
	line(issued, Weapons.stats_line(Campaign.current_weapon()), 15, FieldHud.MUTED)
	if not starts_issued:
		var take := Button.new()
		take.name = "StartIssued"
		take.text = "Take the issued sidearm"
		take.pressed.connect(choose.bind(0))
		issued.add_child(take)
	if Inventory.weapons.is_empty() and Inventory.gear.is_empty():
		line(content, "Nothing looted yet. Search fallen guards in the field (G): what you carry out is yours to keep, wear or sell.", 16, FieldHud.MUTED)
	for w in Inventory.weapons:
		build_weapon(w)
	for g in Inventory.gear:
		build_gear(g)
	var supplies := card(content, FieldHud.MUTED)
	supplies.name = "Supplies"
	line(supplies, "SUPPLIES", 15, FieldHud.ACCENT)
	supply_row(supplies, "rounds", "Spare rounds", Inventory.rounds, Inventory.ROUND_WEIGHT, "Drop 10")
	supply_row(supplies, "lures", "Lures", Inventory.lures, Inventory.LURE_WEIGHT, "Drop 1")
	supply_row(supplies, "dressings", "Field dressings", Inventory.dressings, Inventory.DRESSING_WEIGHT, "Drop 1")
	for grade in Inventory.lots:
		lot_row(supplies, str(grade), int(Inventory.lots[grade]))
	var total_fired := Inventory.count_total(Inventory.fired)
	var ledger := "Rounds in stock %d (%d issued-grade, %d other grades)  ·  fired on finished jobs %d" % [Inventory.rounds + Inventory.count_total(Inventory.lots), Inventory.rounds, Inventory.count_total(Inventory.lots), total_fired]
	if total_fired > 0:
		var parts: Array[String] = []
		for grade in Inventory.fired:
			parts.append("%s %d" % [preload("res://scripts/gear.gd").display_name(str(grade)).replace(" rounds", "").to_lower(), int(Inventory.fired[grade])])
		ledger += " (" + ", ".join(parts) + ")"
	line(supplies, ledger, 14, FieldHud.MUTED).name = "AmmoLedger"
	if carried > limit + 0.0001:
		line(content, "Over the limit: drop something before the next job or you will not be able to pick anything else up.", 15, FieldHud.CRITICAL)

func build_weapon(w: Dictionary) -> void:
	var uid := int(w["uid"])
	var id := str(w["id"])
	var condition := float(w["condition"])
	var starts := Inventory.equipped == uid
	var entry := card(content, FieldHud.ACCENT if starts else FieldHud.AMBER)
	entry.name = "Weapon_%d" % uid
	var head := HBoxContainer.new()
	entry.add_child(head)
	var title := line(head, "%s · %s" % [Weapons.display_name(id), Inventory.condition_name(condition)], 20, FieldHud.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag(head, "STARTS WITH YOU" if starts else "%.1f kg" % Weapons.weight(id), FieldHud.ACCENT if starts else FieldHud.MUTED)
	line(entry, "%s\nHits %d%% · range %d%% · jams +%d%%" % [Weapons.stats_line(id), roundi(Inventory.damage_scale(condition) * 100.0), roundi(Inventory.range_scale(condition) * 100.0), roundi(Inventory.jam_penalty(condition) * 100.0)], 15, FieldHud.MUTED)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	entry.add_child(row)
	if not starts:
		var take := Button.new()
		take.name = "Start_%d" % uid
		take.text = "Take on next job"
		take.pressed.connect(choose.bind(uid))
		row.add_child(take)
	var clean := Button.new()
	clean.name = "Maintain_%d" % uid
	clean.text = "Clean and oil"
	clean.disabled = not Inventory.can_maintain(uid)
	clean.pressed.connect(maintain.bind(uid))
	row.add_child(clean)
	var sell := Button.new()
	sell.name = "Sell_%d" % uid
	sell.text = "Sell · %d cr" % Fence.weapon_value(id, condition)
	sell.pressed.connect(sell_weapon.bind(uid))
	row.add_child(sell)
	var drop := Button.new()
	drop.name = "Drop_%d" % uid
	drop.text = "Leave behind"
	drop.pressed.connect(discard_weapon.bind(uid))
	row.add_child(drop)

func build_gear(g: Dictionary) -> void:
	var uid := int(g["uid"])
	var on := int(Inventory.worn.get(Inventory.Worn.slot_of(str(g["id"])), 0)) == uid
	var entry := card(content, FieldHud.ACCENT if on else FieldHud.AMBER)
	entry.name = "Gear_%d" % uid
	var head := HBoxContainer.new()
	entry.add_child(head)
	var title := line(head, Inventory.Worn.display_name(str(g["id"])), 20, FieldHud.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag(head, "WORN" if on else "%.1f kg" % Inventory.Worn.weight(str(g["id"])), FieldHud.ACCENT if on else FieldHud.MUTED)
	line(entry, Inventory.gear_text(g) if bool(g["known"]) else "Condition and worth unknown until you put it on.", 15, FieldHud.MUTED)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	entry.add_child(row)
	var wear := Button.new()
	wear.name = "Wear_%d" % uid
	wear.text = "Take off" if on else "Put on"
	wear.pressed.connect(wear_gear.bind(uid))
	row.add_child(wear)
	var sell := Button.new()
	sell.name = "SellGear_%d" % uid
	sell.text = "Sell · %d cr%s" % [Fence.gear_value(g), "" if bool(g["known"]) else " (unvouched: wear it to learn its worth)"]
	sell.pressed.connect(sell_gear.bind(uid))
	row.add_child(sell)
	var drop := Button.new()
	drop.name = "DropGear_%d" % uid
	drop.text = "Leave behind"
	drop.pressed.connect(discard_gear.bind(uid))
	row.add_child(drop)

func wear_gear(uid: int) -> void:
	status.text = "Saved." if Inventory.wear_stored(uid) else "Unable to save the locker."
	refresh()

func discard_gear(uid: int) -> void:
	status.text = "Left behind." if Inventory.discard_gear(uid) else "Unable to save the locker."
	refresh()

func supply_row(parent: VBoxContainer, kind: String, label: String, amount: int, unit: float, drop_text: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var name_label := line(row, "%s  %d  (%.1f kg)" % [label, amount, float(amount) * unit], 17, FieldHud.TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sell := Button.new()
	sell.name = "Sell_" + kind
	sell.text = "Sell · %d cr" % Fence.supply_value(kind)
	sell.disabled = amount <= 0
	sell.pressed.connect(sell_supply.bind(kind))
	row.add_child(sell)
	var drop := Button.new()
	drop.name = "Drop_" + kind
	drop.text = drop_text
	drop.disabled = amount <= 0
	drop.pressed.connect(discard_supply.bind(kind))
	row.add_child(drop)

func lot_row(parent: VBoxContainer, grade: String, amount: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var name_label := line(row, "%s  %d  (%.1f kg)" % [preload("res://scripts/gear.gd").display_name(grade), amount, float(amount) * Inventory.ROUND_WEIGHT], 17, FieldHud.TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sell := Button.new()
	sell.name = "SellLot_" + grade
	sell.text = "Sell %d · %d cr" % [mini(Inventory.LOT_STEP, amount), Fence.lot_value(grade, mini(Inventory.LOT_STEP, amount))]
	sell.pressed.connect(sell_lot.bind(grade))
	row.add_child(sell)
	var drop := Button.new()
	drop.name = "DropLot_" + grade
	drop.text = "Drop %d" % mini(Inventory.LOT_STEP, amount)
	drop.pressed.connect(discard_lot.bind(grade))
	row.add_child(drop)

func sell_lot(grade: String) -> void:
	var price := Inventory.sell_lot(grade)
	status.text = "Sold for %d credits." % price if price >= 0 else "Unable to save the locker."
	refresh()

func discard_lot(grade: String) -> void:
	status.text = "Left behind." if Inventory.discard_lot(grade) else "Unable to save the locker."
	refresh()

func choose(uid: int) -> void:
	if Inventory.choose_start(uid):
		status.text = "Saved: that is what you take on the next job."
	else:
		status.text = "Unable to save the locker."
	refresh()

func maintain(uid: int) -> void:
	status.text = "Cleaned and oiled." if Inventory.maintain(uid) else "Unable to save the locker."
	refresh()

func discard_weapon(uid: int) -> void:
	status.text = "Left behind." if Inventory.discard_weapon(uid) else "Unable to save the locker."
	refresh()

func sell_weapon(uid: int) -> void:
	var price := Inventory.sell_weapon(uid)
	status.text = "Sold for %d credits." % price if price >= 0 else "Unable to save the locker."
	refresh()

func sell_gear(uid: int) -> void:
	var price := Inventory.sell_gear(uid)
	status.text = "Sold for %d credits." % price if price >= 0 else "Unable to save the locker."
	refresh()

func sell_supply(kind: String) -> void:
	var price := Inventory.sell_supply(kind)
	status.text = "Sold for %d credits." % price if price >= 0 else "Unable to save the locker."
	refresh()

func discard_supply(kind: String) -> void:
	status.text = "Left behind." if Inventory.discard(kind) else "Unable to save the locker."
	refresh()

# A short label that keeps its width on the right of a card's heading.
func tag(parent: Container, message: String, tint: Color) -> Label:
	var label := line(parent, message, 14, tint)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label

func card(parent: VBoxContainer, tint: Color) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", FieldHud.surface(tint, 0.92))
	parent.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	frame.add_child(column)
	return column

func line(parent: Container, message: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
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
