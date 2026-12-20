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
	panel.add_theme_stylebox_override("panel", FieldHud.surface(FieldHud.ACCENT, 0.90))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE)
	panel.offset_left = 24
	panel.offset_right = 520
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

# The numbers, as text: where every round is.
func ledger_text() -> String:
	var c := combat()
	return "Rounds  in gun %d  ·  spare %d  ·  shelved %d  ·  fired %d  ·  jammed %d" % [int(c.get("rounds")), int(c.get("reserve")), int(c.call("shelf_total")), int(c.call("fired_total")), int(c.call("jammed_total"))]

func refresh() -> void:
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	actions.clear()
	Inventory.ensure()
	var c := combat()
	line("INVENTORY  ·  I or Esc to close  ·  the job goes on", 14, FieldHud.ACCENT)
	line(ledger_text(), 14, FieldHud.AMBER)
	line("Weight %.1f / %.1f kg" % [Inventory.carried_weight(preload("res://scripts/body_loot.gd").spare_rounds(agent), int(agent.get("distraction_charges")) - Inventory.LURE_BASE if int(agent.get("distraction_charges")) > Inventory.LURE_BASE else 0), Inventory.capacity()], 13, FieldHud.MUTED)
	line("WEAPONS", 13, FieldHud.MUTED)
	var in_hand := int(Inventory.session["equipped"])
	add_row({"type": "weapon", "uid": 0}, "%s  (issued)" % Weapons.display_name(Campaign.current_weapon()), in_hand == 0, "")
	for w in Inventory.session["weapons"]:
		var cond := float(w["condition"])
		add_row({"type": "weapon", "uid": int(w["uid"])}, "%s  ·  %s  (hits %d%%)" % [Weapons.display_name(str(w["id"])), Inventory.condition_name(cond), roundi(Inventory.damage_scale(cond) * 100.0)], in_hand == int(w["uid"]), "")
	if not Inventory.session["gear"].is_empty():
		line("WORN GEAR", 13, FieldHud.MUTED)
		for g in Inventory.session["gear"]:
			var on := int(Inventory.session["worn"].get(Worn.slot_of(str(g["id"])), 0)) == int(g["uid"])
			add_row({"type": "gear", "uid": int(g["uid"])}, Inventory.gear_text(g), on, "WORN")
	line("AMMUNITION", 13, FieldHud.MUTED)
	for id in c.call("grades_held"):
		var loaded: bool = id == str(c.get("grade"))
		var fired := int(c.get("fired_by_grade").get(id, 0))
		var jammed := int(c.get("jammed_by_grade").get(id, 0))
		var counts := ("mag %d  ·  spare %d" % [int(c.get("rounds")), int(c.get("reserve"))]) if loaded else "%d on the shelf" % int(c.get("shelved").get(id, 0))
		var text := "%s  ·  %s  ·  fired %d%s" % [Gear.display_name(id), counts, fired, ("  (%d jammed)" % jammed) if jammed > 0 else ""]
		add_row({"type": "ammo", "grade": id}, text, loaded, "LOADED")

func add_row(action: Dictionary, text: String, active: bool, tag: String) -> void:
	if actions.size() >= MAX_ROWS:
		return
	actions.append(action)
	var marker := (tag if not tag.is_empty() else "IN HAND") if active else ""
	line("[%d]  %s%s" % [actions.size(), text, ("   ◄ " + marker) if active else ""], 15, FieldHud.ACCENT if active else FieldHud.TEXT)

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
