extends CanvasLayer
# The field inventory (I): what is carried, and what is in hand, worn or loaded.
# It opens over the action and the action goes on: nothing pauses. A number
# key does that row: draw a weapon, put on or take off a piece of gear, load a
# grade of ammunition. Every round is counted: in the gun, spare, on the shelf
# in another grade, fired, or jammed.

const FieldHud = preload("res://scripts/field_hud_style.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Gear = preload("res://scripts/gear.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Worn = preload("res://scripts/worn_gear.gd")
const ItemCard = preload("res://scripts/item_card.gd")
const ItemIcon = preload("res://scripts/item_icon.gd")
const BodyLoot = preload("res://scripts/body_loot.gd")
const MAX_ROWS := 9

var agent: CharacterBody3D
var panel: PanelContainer
var column: VBoxContainer
var actions: Array[Dictionary] = []
var shown := false

func _ready() -> void:
	layer = 5
	agent = get_parent() as CharacterBody3D
	panel = PanelContainer.new()
	panel.name = "FieldInventoryPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", FieldHud.surface(FieldHud.ACCENT, 0.92))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE)
	panel.offset_left = 24
	panel.offset_right = 500
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	column = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	panel.hide()

func combat() -> Node:
	return agent.get("combat")

func _process(_delta: float) -> void:
	# The counts move while the panel is up (a shot, a reload): keep them honest.
	if shown:
		refresh()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if not bool(agent.get("field_mode")) or not bool(agent.get("controls_enabled")) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	# After the job I belongs to the incident review (mission.gd).
	var m := mission()
	if is_instance_valid(m) and int(m.get("stage")) >= 2:
		return
	if event.physical_keycode == KEY_I:
		toggle()
	elif shown and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
		choose(event.physical_keycode - KEY_1)

func mission() -> Node:
	return agent.get_parent().get_node_or_null("Mission")

func toggle() -> void:
	if shown:
		close()
		return
	# One list at a time: a body being searched has the keys.
	var m := mission()
	if is_instance_valid(m) and m.get("loot_body") != null:
		return
	shown = true
	refresh()
	panel.show()

func close() -> void:
	shown = false
	panel.hide()

func line(text: String, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = text
	FieldHud.dress(label, size, tint)
	column.add_child(label)
	return label

func section(text: String) -> void:
	var label := line(text, 12, FieldHud.MUTED)
	label.add_theme_constant_override("line_spacing", 0)

# The numbers, as text: where every round is.
func ledger_text() -> String:
	var c := combat()
	return "Rounds  in gun %d  ·  spare %d  ·  shelved %d  ·  fired %d  ·  jammed %d" % [int(c.get("rounds")), int(c.get("reserve")), int(c.call("shelf_total")), int(c.call("fired_total")), int(c.call("jammed_total"))]

# One counter of the ledger: a big number over its caption.
func counter(value: int, caption: String, tint: Color) -> Control:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.10, 0.12, 0.8)
	style.border_color = Color(tint.r, tint.g, tint.b, 0.5)
	style.border_width_bottom = 2
	style.set_corner_radius_all(3)
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	box.add_theme_stylebox_override("panel", style)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", -2)
	box.add_child(stack)
	var number := Label.new()
	number.text = str(value)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	FieldHud.dress(number, 22, tint)
	stack.add_child(number)
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	FieldHud.dress(label, 11, FieldHud.MUTED)
	stack.add_child(label)
	return box

func header() -> void:
	var bar := HBoxContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", 6)
	column.add_child(bar)
	var title := Label.new()
	title.text = "INVENTORY"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	FieldHud.dress(title, 17, FieldHud.ACCENT)
	bar.add_child(title)
	var note := Label.new()
	note.text = "the job goes on"
	FieldHud.dress(note, 12, FieldHud.MUTED)
	bar.add_child(note)
	for key in ["I", "Esc"]:
		bar.add_child(ItemCard.keycap(key, false))

func ledger() -> void:
	var c := combat()
	var counters := HBoxContainer.new()
	counters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counters.add_theme_constant_override("separation", 4)
	column.add_child(counters)
	var jammed := int(c.call("jammed_total"))
	counters.add_child(counter(int(c.get("rounds")), "IN GUN", FieldHud.ACCENT))
	counters.add_child(counter(int(c.get("reserve")), "SPARE", FieldHud.TEXT))
	counters.add_child(counter(int(c.call("shelf_total")), "SHELVED", ItemIcon.grade_tint("subsonic_rounds")))
	counters.add_child(counter(int(c.call("fired_total")), "FIRED", FieldHud.AMBER))
	counters.add_child(counter(jammed, "JAMMED", FieldHud.CRITICAL if jammed > 0 else FieldHud.MUTED))

func carry_line() -> void:
	var weight: float = Inventory.carried_weight(BodyLoot.spare_rounds(agent), BodyLoot.spare_lures(agent))
	var capacity: float = Inventory.capacity()
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var label := Label.new()
	label.text = "Carrying %.1f / %.1f kg" % [weight, capacity]
	FieldHud.dress(label, 12, FieldHud.MUTED)
	row.add_child(label)
	var ratio := weight / maxf(0.1, capacity)
	var meter := ItemCard.bar(ratio, FieldHud.CRITICAL if ratio > 0.9 else (FieldHud.AMBER if ratio > 0.7 else FieldHud.ACCENT))
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(meter)

func refresh() -> void:
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	actions.clear()
	Inventory.ensure()
	var c := combat()
	header()
	ledger()
	carry_line()
	section("WEAPONS")
	var in_hand := int(Inventory.session["equipped"])
	var issued := Campaign.current_weapon()
	add_card({"type": "weapon", "uid": 0}, {"icon": ItemIcon.make(ItemIcon.kind_for_weapon(issued), FieldHud.TEXT), "title": Weapons.display_name(issued), "sub": "issued",
		"chips": ItemCard.weapon_chips(issued, 1.0).slice(0, 3)}, in_hand == 0, "IN HAND")
	for w in Inventory.session["weapons"]:
		var cond := float(w["condition"])
		var id := str(w["id"])
		add_card({"type": "weapon", "uid": int(w["uid"])}, {"icon": ItemIcon.make(ItemIcon.kind_for_weapon(id), FieldHud.TEXT), "title": Weapons.display_name(id),
			"sub": "%s  ·  hits %d%%" % [Inventory.condition_name(cond), roundi(Inventory.damage_scale(cond) * 100.0)],
			"chips": ItemCard.weapon_chips(id, cond).slice(0, 3), "bar": cond, "bar_tint": ItemCard.condition_tint(cond)}, in_hand == int(w["uid"]), "IN HAND")
	if not Inventory.session["gear"].is_empty():
		section("GEAR")
		for g in Inventory.session["gear"]:
			var on := int(Inventory.session["worn"].get(Worn.slot_of(str(g["id"])), 0)) == int(g["uid"])
			var spec := ItemCard.gear_spec(str(g["id"]), bool(g["known"]), float(g["condition"]), float(g["bonus"]))
			add_card({"type": "gear", "uid": int(g["uid"])}, spec, on, "WORN")
	section("AMMUNITION")
	for id in c.call("grades_held"):
		var loaded: bool = id == str(c.get("grade"))
		var fired := int(c.get("fired_by_grade").get(id, 0))
		var jammed := int(c.get("jammed_by_grade").get(id, 0))
		var chips: Array = []
		if loaded:
			chips.append(["mag %d" % int(c.get("rounds")), FieldHud.ACCENT])
			chips.append(["spare %d" % int(c.get("reserve")), ItemCard.NEUTRAL])
		else:
			chips.append(["%d on the shelf" % int(c.get("shelved").get(id, 0)), ItemCard.NEUTRAL])
		chips.append(["fired %d" % fired, FieldHud.AMBER])
		if jammed > 0:
			chips.append(["%d jammed" % jammed, FieldHud.CRITICAL])
		add_card({"type": "ammo", "grade": id}, {"icon": ItemIcon.make("rounds", ItemIcon.grade_tint(id), 3), "title": Gear.display_name(id), "chips": chips}, loaded, "LOADED")

func add_card(action: Dictionary, spec: Dictionary, active: bool, tag: String) -> void:
	if actions.size() >= MAX_ROWS:
		return
	actions.append(action)
	spec["key"] = str(actions.size())
	spec["state"] = "active" if active else "normal"
	spec["compact"] = true
	spec["tag"] = tag if active else ""
	spec["tag_tint"] = FieldHud.ACCENT
	column.add_child(ItemCard.build(spec))

# One row's action, by its position (0-based).
func choose(index: int) -> bool:
	if index < 0 or index >= actions.size():
		return false
	var action := actions[index]
	var c := combat()
	var done := false
	match str(action["type"]):
		"weapon":
			var uid := int(action["uid"])
			if uid != int(Inventory.session["equipped"]) and float(c.get("reload_remaining")) <= 0.0:
				Inventory.equip(uid)
				agent.call("equip_visual", Inventory.active_weapon())
				done = true
		"gear":
			var uid := int(action["uid"])
			var piece := Inventory.gear_entry(uid)
			if not piece.is_empty():
				if int(Inventory.session["worn"].get(Worn.slot_of(str(piece["id"])), 0)) == uid:
					done = Inventory.remove_gear(uid)
					c.call("notice", "Took off: " + Worn.display_name(str(piece["id"])))
				else:
					done = Inventory.wear_gear(uid)
					c.call("notice", "Put on: " + Inventory.gear_text(Inventory.gear_entry(uid)))
				agent.call("play_cue", "reload_done", 0.6)
		"ammo":
			done = bool(c.call("load_grade", str(action["grade"])))
	if done:
		refresh()
	return done
