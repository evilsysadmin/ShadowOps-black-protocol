extends CanvasLayer
# The field inventory (I): the pack, as a grid of cells, and what is in hand or
# worn. It opens over the action and the action goes on: nothing pauses, but the
# pointer is free to drag things, so the agent stands still while it is open.
# Drag a thing to move it or turn it with R; drop a weapon on IN HAND, armour on
# its slot, a box of rounds on the weapon to load that grade; right-click to use
# it. The number keys still do the numbered things. Every round is counted: in
# the gun, spare, on the shelf in another grade, fired, or jammed.

const FieldHud = preload("res://scripts/field_hud_style.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Gear = preload("res://scripts/gear.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Worn = preload("res://scripts/worn_gear.gd")
const ItemCard = preload("res://scripts/item_card.gd")
const ItemIcon = preload("res://scripts/item_icon.gd")
const BodyLoot = preload("res://scripts/body_loot.gd")
const Pack = preload("res://scripts/pack.gd")
const PackView = preload("res://scripts/pack_view.gd")
const MAX_ROWS := 9
const WIDTH := 400.0

var agent: CharacterBody3D
var panel: PanelContainer
var column: VBoxContainer
var view: Control
var detail: VBoxContainer
var counter_labels: Dictionary = {}
var carry_label: Label
var carry_bar: Control
var actions: Array[Dictionary] = []
var shown := false
var released := false
var signature := ""
var last_overflow := 0
var hovered_item: Dictionary = {}

func _ready() -> void:
	layer = 5
	agent = get_parent() as CharacterBody3D
	panel = PanelContainer.new()
	panel.name = "FieldInventoryPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", FieldHud.surface(FieldHud.ACCENT, 0.94))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE)
	panel.offset_left = 20
	panel.offset_right = 20 + WIDTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	column = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 5)
	panel.add_child(column)
	build_frame()
	panel.hide()

func combat() -> Node:
	return agent.get("combat")

func mission() -> Node:
	return agent.get_parent().get_node_or_null("Mission")

func _process(_delta: float) -> void:
	if not shown:
		return
	# Someone gave the pointer back to the game (a click outside): the pack closes.
	if released and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		close()
		return
	refresh()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if not bool(agent.get("field_mode")) or not bool(agent.get("controls_enabled")):
		return
	if not shown and not TouchControls.engaged():
		return
	# After the job I belongs to the incident review (mission.gd).
	var m := mission()
	if is_instance_valid(m) and int(m.get("stage")) >= 2:
		return
	if event.physical_keycode == KEY_I:
		toggle()
	elif shown and (event.physical_keycode == KEY_DELETE or event.physical_keycode == KEY_BACKSPACE) and not hovered_item.is_empty() and not view.dragging():
		if drop_item(hovered_item):
			hovered_item = {}
			refresh()
		get_viewport().set_input_as_handled()
	elif shown and event.physical_keycode == KEY_R and view.dragging():
		view.turn()
		get_viewport().set_input_as_handled()
	elif shown and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
		choose(event.physical_keycode - KEY_1)

func toggle() -> void:
	if shown:
		close()
		return
	# One list at a time: a body being searched has the keys.
	var m := mission()
	if is_instance_valid(m) and m.get("loot_body") != null:
		return
	shown = true
	signature = ""
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	released = Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	refresh()
	panel.show()

func close() -> void:
	shown = false
	if is_instance_valid(view):
		view.cancel_drag()
	panel.hide()
	if released:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		released = false

# The numbers, as text: where every round is.
func ledger_text() -> String:
	var c := combat()
	var text := "Rounds  in gun %d  ·  spare %d  ·  shelved %d  ·  fired %d  ·  jammed %d" % [int(c.get("rounds")), int(c.get("reserve")), int(c.call("shelf_total")), int(c.call("fired_total")), int(c.call("jammed_total"))]
	if int(c.get("rounds")) > 0:
		text += "\nMagazine, next first: " + str(c.call("mag_text"))
	return text

# One counter of the ledger: a big number over its caption.
func counter(id: String, caption: String, tint: Color) -> Control:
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
	number.text = "0"
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	FieldHud.dress(number, 22, tint)
	stack.add_child(number)
	counter_labels[id] = number
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	FieldHud.dress(label, 11, FieldHud.MUTED)
	stack.add_child(label)
	return box

func build_frame() -> void:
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
	note.text = "the pointer is free; the job goes on"
	FieldHud.dress(note, 11, FieldHud.MUTED)
	bar.add_child(note)
	for key in ["I", "Esc"]:
		bar.add_child(ItemCard.keycap(key, false))
	var counters := HBoxContainer.new()
	counters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counters.add_theme_constant_override("separation", 4)
	column.add_child(counters)
	counters.add_child(counter("gun", "IN GUN", FieldHud.ACCENT))
	counters.add_child(counter("spare", "SPARE", FieldHud.TEXT))
	counters.add_child(counter("shelved", "SHELVED", ItemIcon.grade_tint("subsonic_rounds")))
	counters.add_child(counter("fired", "FIRED", FieldHud.AMBER))
	counters.add_child(counter("jammed", "JAMMED", FieldHud.MUTED))
	build_magazine()
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	carry_label = Label.new()
	FieldHud.dress(carry_label, 12, FieldHud.MUTED)
	row.add_child(carry_label)
	carry_bar = ItemCard.bar(0.0, FieldHud.ACCENT)
	carry_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carry_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(carry_bar)
	view = PackView.new()
	view.judge = Callable(self, "can_drop")
	view.hovered.connect(show_detail)
	view.dropped.connect(drop)
	view.quick.connect(use_quick)
	column.add_child(view)
	detail = VBoxContainer.new()
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.custom_minimum_size = Vector2(0, 84)
	column.add_child(detail)
	show_detail({})

# The magazine of the gun in hand: its rounds as coloured pips (next to fire on the
# right), a button per grade carried to press one more on top, and UNLOAD.
var mag_pips: HBoxContainer
var mag_buttons: HBoxContainer
var mag_spares: HBoxContainer
var mag_note: Label
var mag_signature := ""

func build_magazine() -> void:
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	var caption := Label.new()
	caption.text = "MAGAZINE"
	FieldHud.dress(caption, 12, FieldHud.ACCENT)
	head.add_child(caption)
	mag_pips = HBoxContainer.new()
	mag_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mag_pips.add_theme_constant_override("separation", 3)
	mag_pips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(mag_pips)
	mag_note = Label.new()
	FieldHud.dress(mag_note, 11, FieldHud.MUTED)
	head.add_child(mag_note)
	mag_spares = HBoxContainer.new()
	mag_spares.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mag_spares.add_theme_constant_override("separation", 10)
	column.add_child(mag_spares)
	mag_buttons = HBoxContainer.new()
	mag_buttons.add_theme_constant_override("separation", 4)
	column.add_child(mag_buttons)

func update_magazine() -> void:
	var c := combat()
	var holding: bool = str(c.get("weapon_id")) != Weapons.UNARMED
	var loose := {}
	for id in c.call("grades_held"):
		loose[str(id)] = int(c.call("loose_of", str(id)))
	var heavy: bool = c.call("heavy_held")
	var left: int = c.call("heavy_rounds") if heavy else 0
	var signature := var_to_str([heavy, left, c.get("mag_grades").duplicate(), (c.get("spare_mags") as Array).duplicate(true), loose, int(c.get("magazine_size")), holding, float(c.get("reload_remaining")) > 0.0])
	if signature == mag_signature:
		return
	mag_signature = signature
	for child in mag_pips.get_children():
		mag_pips.remove_child(child)
		child.queue_free()
	for child in mag_buttons.get_children():
		mag_buttons.remove_child(child)
		child.queue_free()
	for child in mag_spares.get_children():
		mag_spares.remove_child(child)
		child.queue_free()
	if heavy:
		mag_note.text = "%d rounds left · army issue, no reload" % left
		return
	c.call("sync_mag")
	var size := int(c.get("magazine_size"))
	var grades: Array = c.get("mag_grades")
	# Empty places first, so the next round to fire is always at the right-hand end.
	for i in range(maxi(0, size - grades.size())):
		mag_pips.add_child(mag_pip(Color(0.16, 0.2, 0.22)))
	for id in grades:
		mag_pips.add_child(mag_pip(ItemIcon.grade_tint(str(id))))
	mag_note.text = ("next: %s" % Gear.short_name(str(c.call("next_grade")))) if grades.size() > 0 else "empty"
	var pocket: Array = c.get("spare_mags")
	if not pocket.is_empty() or bool(c.get("locked")):
		var spare_caption := Label.new()
		spare_caption.text = "SPARE MAGS  (R swaps)" if not pocket.is_empty() else "NO SPARE MAGAZINE: load rounds by hand"
		FieldHud.dress(spare_caption, 11, FieldHud.MUTED)
		mag_spares.add_child(spare_caption)
		for plan in pocket:
			var group := HBoxContainer.new()
			group.add_theme_constant_override("separation", 2)
			for id in plan:
				group.add_child(mag_pip(ItemIcon.grade_tint(str(id))))
			mag_spares.add_child(group)
	if not holding:
		return
	for id in loose:
		var count: int = loose[id]
		if count <= 0 or grades.size() >= size:
			continue
		mag_buttons.add_child(mag_button("+ %s  %d" % [Gear.short_name(str(id)), count], ItemIcon.grade_tint(str(id)), func(): press_round(str(id))))
	if grades.size() > 0:
		mag_buttons.add_child(mag_button("UNLOAD", FieldHud.MUTED, func(): press_unload()))

func mag_pip(tint: Color) -> ColorRect:
	var pip := ColorRect.new()
	pip.custom_minimum_size = Vector2(8, 18)
	pip.color = tint
	pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pip

func mag_button(text: String, tint: Color, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", tint)
	button.pressed.connect(action)
	return button

func press_round(id: String) -> void:
	if int(combat().call("load_rounds", id, 1)) > 0:
		refresh()

func press_unload() -> void:
	if int(combat().call("unload_magazine")) > 0:
		refresh()

func update_counters() -> void:
	update_magazine()
	var c := combat()
	var jammed := int(c.call("jammed_total"))
	counter_labels["gun"].text = str(int(c.get("rounds")))
	counter_labels["spare"].text = str(int(c.get("reserve")))
	counter_labels["shelved"].text = str(int(c.call("shelf_total")))
	counter_labels["fired"].text = str(int(c.call("fired_total")))
	counter_labels["jammed"].text = str(jammed)
	counter_labels["jammed"].add_theme_color_override("font_color", FieldHud.CRITICAL if jammed > 0 else FieldHud.MUTED)
	var weight: float = Inventory.carried_weight(BodyLoot.spare_rounds(agent), BodyLoot.spare_lures(agent))
	var capacity: float = Inventory.capacity()
	carry_label.text = "Carrying %.1f / %.1f kg" % [weight, capacity]
	var ratio := weight / maxf(0.1, capacity)
	carry_bar.set("value", clampf(ratio, 0.0, 1.0))
	var fill := StyleBoxFlat.new()
	fill.bg_color = FieldHud.CRITICAL if ratio > 0.9 else (FieldHud.AMBER if ratio > 0.7 else FieldHud.ACCENT)
	carry_bar.add_theme_stylebox_override("fill", fill)

# ---- what the player sees of each thing ----

func weapon_item(uid: int) -> Dictionary:
	var id := Inventory.sidearm_id() if uid == 0 else str(Inventory.entry(uid).get("id", ""))
	var size := Pack.footprint("weapon", id)
	return {"key": "w:%d" % uid, "kind": "weapon", "uid": uid, "id": id, "w": size.x, "h": size.y, "condition": Weapons.issued_condition(id) if uid == 0 else float(Inventory.entry(uid).get("condition", 0.5))}

func gear_item(g: Dictionary) -> Dictionary:
	var size := Pack.footprint("gear", str(g["id"]))
	return {"key": "g:%d" % int(g["uid"]), "kind": "gear", "uid": int(g["uid"]), "id": str(g["id"]), "w": size.x, "h": size.y, "known": bool(g["known"]), "condition": float(g["condition"]), "bonus": float(g["bonus"])}

# Equipment slots: what is in hand, holstered and worn.
func slot_items() -> Dictionary:
	var out := {}
	var in_hand := int(Inventory.session["equipped"])
	var sidearm := Inventory.sidearm_id() != Weapons.UNARMED
	if in_hand != 0 or sidearm:
		out["hand"] = weapon_item(in_hand)
	if in_hand != 0 and sidearm:
		out["holster"] = weapon_item(0)
	for slot in Worn.SLOTS:
		var uid := int(Inventory.session["worn"].get(slot, 0))
		if uid != 0 and not Inventory.gear_entry(uid).is_empty():
			out[slot] = gear_item(Inventory.gear_entry(uid))
	return out

# The numbered things, as before: weapons, then gear, then grades of ammunition.
func build_actions() -> void:
	actions.clear()
	var c := combat()
	if Inventory.sidearm_id() != Weapons.UNARMED:
		actions.append({"type": "weapon", "uid": 0, "key": "w:0"})
	for w in Inventory.session["weapons"]:
		actions.append({"type": "weapon", "uid": int(w["uid"]), "key": "w:%d" % int(w["uid"])})
	for g in Inventory.session["gear"]:
		actions.append({"type": "gear", "uid": int(g["uid"]), "key": "g:%d" % int(g["uid"])})
	for id in c.call("grades_held"):
		actions.append({"type": "ammo", "grade": id, "key": "a:%s:0" % id})
	if Inventory.torches() > 0:
		actions.append({"type": "torch", "key": "t:0"})
	while actions.size() > MAX_ROWS:
		actions.pop_back()

func refresh() -> void:
	Inventory.ensure()
	update_counters()
	build_actions()
	var packed := Pack.sync_for(agent)
	var slots := slot_items()
	var badges := {}
	for i in range(actions.size()):
		badges[str(actions[i]["key"])] = i + 1
	last_overflow = (packed["overflow"] as Array).size()
	# Rebuild the view only when something moved, and never under a hand that is dragging.
	var now := var_to_str([packed["placed"], packed["overflow"], slots, badges])
	if now != signature and not view.dragging():
		signature = now
		view.set_state(packed["placed"], packed["overflow"], slots, badges)
		if view.hover_key.is_empty():
			show_detail({})

# ---- what is under the pointer ----

func show_detail(item: Dictionary) -> void:
	hovered_item = item
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	if item.is_empty():
		var hint := Label.new()
		hint.text = "Drag to move  ·  R turns what you hold\nDrop on IN HAND / a slot to use it  ·  right-click uses\nAmmo: right-click swaps the grade  ·  Shift+right-click adds 1 round on top  ·  Shift+right-click IN HAND unloads\nNumber keys: " + ", ".join(numbered_hint())
		if TouchControls.active:
			hint.text = "Drag to move  ·  tap a thing, then USE or DROP\nDrop on IN HAND or a slot to use it  ·  TURN while dragging"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size = Vector2(WIDTH - 24.0, 0)
		FieldHud.dress(hint, 12, FieldHud.MUTED)
		detail.add_child(hint)
		return
	var held_id := Inventory.active_weapon()
	var held_condition := Inventory.active_condition()
	var spec := {}
	match str(item["kind"]):
		"weapon":
			spec = ItemCard.loot_spec({"kind": "weapon", "weapon": str(item["id"]), "condition": float(item.get("condition", 1.0)), "taken": false}, held_id, held_condition)
			if int(item["uid"]) == int(Inventory.session["equipped"]):
				spec["chips"][0] = ["in hand", FieldHud.ACCENT]
		"gear":
			spec = ItemCard.gear_spec(str(item["id"]), bool(item.get("known", false)), float(item.get("condition", 0.5)), float(item.get("bonus", 0.0)))
		"box":
			spec = ItemCard.loot_spec({"kind": "lot", "grade": str(item["id"]), "amount": int(item.get("rounds", Pack.BOX)), "taken": false}, held_id, held_condition)
			spec["sub"] = "Box of %d  ·  drop it on IN HAND or right-click to load" % int(item.get("rounds", Pack.BOX))
		"lure":
			spec = ItemCard.loot_spec({"kind": "lure", "amount": 1, "taken": false}, held_id, held_condition)
		"dressing":
			spec = ItemCard.loot_spec({"kind": "health", "amount": 1, "taken": false}, held_id, held_condition)
		"torch":
			spec = ItemCard.loot_spec({"kind": "torch", "taken": false}, held_id, held_condition)
	spec["width"] = WIDTH - 24.0
	spec["compact"] = true
	detail.add_child(ItemCard.build(spec))

func numbered_hint() -> Array:
	var out: Array = []
	for i in range(mini(actions.size(), 4)):
		out.append("%d" % (i + 1))
	return out

# ---- doing things ----

# A snapshot of what an action can change, so one that leaves no room can be undone.
func snapshot() -> Dictionary:
	return {"equipped": int(Inventory.session["equipped"]), "worn": (Inventory.session["worn"] as Dictionary).duplicate(), "gear": (Inventory.session["gear"] as Array).duplicate(true)}

func restore(saved: Dictionary) -> void:
	Inventory.session["equipped"] = saved["equipped"]
	Inventory.session["worn"] = saved["worn"]
	Inventory.session["gear"] = saved["gear"]
	agent.call("equip_visual", Inventory.active_weapon())

# Run a change, and take it back if it would leave something with no room.
func with_room(change: Callable) -> bool:
	var saved := snapshot()
	var before := (Pack.sync_for(agent)["overflow"] as Array).size()
	var done: bool = change.call()
	if not done:
		return false
	if (Pack.sync_for(agent)["overflow"] as Array).size() > before:
		restore(saved)
		combat().call("notice", "No room to stow that: make space first")
		return false
	return true

func equip_weapon(uid: int) -> bool:
	var c := combat()
	if uid == int(Inventory.session["equipped"]) or float(c.get("reload_remaining")) > 0.0:
		return false
	if uid != 0 and Inventory.entry(uid).is_empty():
		return false
	return with_room(func():
		Inventory.equip(uid)
		agent.call("equip_visual", Inventory.active_weapon())
		return true)

func set_gear(uid: int, want_on: bool) -> bool:
	var piece := Inventory.gear_entry(uid)
	if piece.is_empty():
		return false
	var on := int(Inventory.session["worn"].get(Worn.slot_of(str(piece["id"])), 0)) == uid
	if on == want_on:
		return false
	var done := with_room(func():
		if want_on:
			return Inventory.wear_gear(uid)
		return Inventory.remove_gear(uid))
	if done:
		combat().call("notice", ("Put on: " + Inventory.gear_text(Inventory.gear_entry(uid))) if want_on else "Took off: " + Worn.display_name(str(piece["id"])))
		agent.call("play_cue", "holster")
	return done

# One numbered action (a number key, or a right click).
func do_action(action: Dictionary) -> bool:
	match str(action["type"]):
		"weapon":
			return equip_weapon(int(action["uid"]))
		"gear":
			var piece := Inventory.gear_entry(int(action["uid"]))
			if piece.is_empty():
				return false
			var on := int(Inventory.session["worn"].get(Worn.slot_of(str(piece["id"])), 0)) == int(action["uid"])
			return set_gear(int(action["uid"]), not on)
		"ammo":
			return bool(combat().call("load_grade", str(action["grade"])))
		"mag_add":
			return int(combat().call("load_rounds", str(action["grade"]), 1)) > 0
		"unload":
			return int(combat().call("unload_magazine")) > 0
		"torch":
			return bool(agent.call("toggle_torch"))
	return false

# One row's action, by its position (0-based).
func choose(index: int) -> bool:
	if index < 0 or index >= actions.size():
		return false
	var done := do_action(actions[index])
	if done:
		refresh()
	return done

func action_for_item(item: Dictionary) -> Dictionary:
	match str(item["kind"]):
		"weapon":
			return {"type": "weapon", "uid": int(item["uid"])}
		"gear":
			return {"type": "gear", "uid": int(item["uid"])}
		"box":
			return {"type": "ammo", "grade": str(item["id"])}
		"torch":
			return {"type": "torch"}
	return {}

# Right click: use the thing. A weapon in hand goes back to the issued one.
func use_quick(found: Dictionary) -> void:
	var item: Dictionary = found["item"]
	var action := action_for_item(item)
	var shifted := Input.is_key_pressed(KEY_SHIFT)
	if str(found["where"]) == "slot" and str(found["slot"]) == "hand":
		action = {"type": "unload"} if shifted else {"type": "weapon", "uid": 0}
	elif shifted and str(action.get("type", "")) == "ammo":
		action["type"] = "mag_add"
	if not action.is_empty() and do_action(action):
		refresh()

# What can be left on the floor: anything carried except the issued sidearm.
func can_leave(item: Dictionary) -> bool:
	if item.is_empty():
		return false
	var m := mission()
	if not is_instance_valid(m) or m.get("drops") == null:
		return false
	match str(item["kind"]):
		"weapon":
			return not (int(item["uid"]) == int(Inventory.session["equipped"]) and float(combat().get("reload_remaining")) > 0.0)
		"gear":
			return not Inventory.gear_entry(int(item["uid"])).is_empty()
		"box", "lure", "dressing", "torch":
			return true
	return false

# Put a thing down at the agent's feet, to be picked up again with E.
func drop_item(item: Dictionary) -> bool:
	if not can_leave(item):
		return false
	var c := combat()
	var entry := {}
	match str(item["kind"]):
		"weapon":
			var gone := Inventory.drop_sidearm() if int(item["uid"]) == 0 else Inventory.drop_weapon(int(item["uid"]))
			if gone.is_empty():
				return false
			agent.call("equip_visual", Inventory.active_weapon())
			entry = {"kind": "weapon", "weapon": str(gone["id"]), "condition": float(gone["condition"])}
			if gone.has("rounds"):
				entry["rounds"] = int(gone["rounds"])
		"gear":
			var gone := Inventory.drop_gear(int(item["uid"]))
			if gone.is_empty():
				return false
			entry = {"kind": "gear", "gear": str(gone["id"]), "condition": float(gone["condition"]), "bonus": float(gone["bonus"]), "known": bool(gone["known"])}
		"box":
			var removed := int(c.call("remove_rounds", str(item["id"]), int(item.get("rounds", Pack.BOX))))
			if removed <= 0:
				return false
			entry = {"kind": "lot", "grade": str(item["id"]), "amount": removed}
		"lure":
			if int(agent.get("distraction_charges")) <= 0:
				return false
			agent.set("distraction_charges", int(agent.get("distraction_charges")) - 1)
			agent.call("refresh_distraction")
			entry = {"kind": "lure", "amount": 1}
		"dressing":
			if int(Inventory.session["dressings"]) <= 0:
				return false
			Inventory.session["dressings"] = int(Inventory.session["dressings"]) - 1
			entry = {"kind": "health", "amount": 1}
		"torch":
			if Inventory.torches() <= 0:
				return false
			Inventory.session["torches"] = Inventory.torches() - 1
			entry = {"kind": "torch"}
	var facing := float(agent.rotation.y) + PI
	var thing: Dictionary = mission().get("drops").call("leave", entry, agent.global_position, facing)
	c.call("notice", "Dropped: %s" % str(mission().get("drops").call("label_for", thing["item"])))
	agent.call("play_cue", "step1", 0.35)
	signature = ""
	return true

# Would this drop do something? (Room for a swap is only known when it is tried.)
func can_drop(source: Dictionary, target: Dictionary) -> bool:
	var item: Dictionary = source["item"]
	var where := str(target["where"])
	if where == "ground":
		return can_leave(item)
	if where == "grid":
		if str(source["where"]) == "slot":
			return str(source["slot"]) != "holster" and not (str(source["slot"]) == "hand" and int(item["uid"]) == 0)
		var packed := Pack.sync_for(agent)
		for stored in packed["placed"] + packed["overflow"]:
			if str(stored["key"]) == str(item["key"]):
				return Pack.free_at(packed["grid"], Pack.extent(item, bool(target.get("turned", false))), int(target["x"]), int(target["y"]), str(item["key"]))
		return false
	if where == "slot":
		match str(target["slot"]):
			"hand":
				if str(item["kind"]) == "weapon":
					return int(item["uid"]) != int(Inventory.session["equipped"])
				return str(item["kind"]) == "box"
			"vest", "boots", "gloves":
				return str(item["kind"]) == "gear" and Worn.slot_of(str(item["id"])) == str(target["slot"]) and str(source["where"]) != "slot"
	return false

# A drop, from a drag. source: {"where", "item", "slot"}; target: {"where", "x", "y", "turned", "slot"}.
func drop(source: Dictionary, target: Dictionary) -> bool:
	var item: Dictionary = source["item"]
	var done := false
	match str(target["where"]):
		"ground":
			done = drop_item(item)
		"grid":
			if str(source["where"]) == "slot":
				var spot := {"x": int(target["x"]), "y": int(target["y"]), "turned": bool(target.get("turned", false))}
				if str(item["kind"]) == "weapon":
					done = str(source["slot"]) == "hand" and int(item["uid"]) != 0 and equip_weapon(0)
				elif str(item["kind"]) == "gear":
					done = set_gear(int(item["uid"]), false)
				if done:
					Pack.move(Pack.spare_of(agent), Pack.lures_of(agent), str(item["key"]), int(spot["x"]), int(spot["y"]), bool(spot["turned"]))
			else:
				done = Pack.move(Pack.spare_of(agent), Pack.lures_of(agent), str(item["key"]), int(target["x"]), int(target["y"]), bool(target.get("turned", false)))
		"slot":
			var action := action_for_item(item)
			match str(target["slot"]):
				"hand":
					if str(item["kind"]) == "weapon" or str(item["kind"]) == "box":
						done = do_action(action)
				"vest", "boots", "gloves":
					if str(item["kind"]) == "gear" and Worn.slot_of(str(item["id"])) == str(target["slot"]):
						done = do_action({"type": "gear", "uid": int(item["uid"])})
	if done:
		signature = ""
		refresh()
	return done
