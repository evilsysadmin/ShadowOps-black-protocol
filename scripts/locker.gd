extends Control
# The safehouse locker: everything the agent keeps between jobs, laid out as a
# small armoury. A weapon rack, a kit shelf and a supply crate, each thing with
# its own art; pick one and its card opens on the right with what can be done:
# take it out next job, clean it, sell it to the fence, or leave it behind.

const ScreenDress = preload("res://scripts/screen_dress.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Inventory = preload("res://scripts/inventory.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const Fence = preload("res://scripts/fence.gd")
const Gear = preload("res://scripts/gear.gd")
const LockerTile = preload("res://scripts/locker_tile.gd")
const WallPanel = preload("res://scripts/locker_panel.gd")
const SAFEHOUSE := "res://scenes/safehouse.tscn"
const WEAPON_ART := "res://assets/ui/weapon_icons/"
const GEAR_ART := "res://assets/ui/gear_icons/"
const RACK_SLOTS := 4

var transitioning := false
var content: VBoxContainer
var detail: VBoxContainer
var weight_label: Label
var credits_label: Label
var weight_bar: ProgressBar
var status: Label
var mag_index := 0        # which magazine of the weapon is being filled: 0 in the gun, 1.. spares
var picked := ""          # "w:<uid>", "g:<uid>", "s:<kind>" or "l:<grade>"
var tiles: Dictionary = {}

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Inventory.load_saved()
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.040, 0.060, 0.070)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ScreenDress.apply(self)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)
	# Header: the name of the room, what is in the till, what is on the back.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	page.add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	line(titles, "SHADOWOPS / SAFEHOUSE", 14, FieldHud.ACCENT)
	line(titles, "EQUIPMENT LOCKER", 32, Color(0.94, 0.94, 0.90))
	var money := VBoxContainer.new()
	money.custom_minimum_size.x = 330
	head.add_child(money)
	credits_label = line(money, "", 18, FieldHud.ACCENT)
	credits_label.name = "Credits"
	credits_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weight_label = line(money, "", 15, FieldHud.AMBER)
	weight_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weight_bar = FieldHud.health_bar()
	weight_bar.custom_minimum_size.y = 8
	money.add_child(weight_bar)
	# Body: the wall on the left, the card of whatever is picked on the right.
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	page.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	content = VBoxContainer.new()
	content.name = "Content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 340
	card.add_theme_stylebox_override("panel", FieldHud.surface(FieldHud.ACCENT, 0.95))
	body.add_child(card)
	# The card scrolls: a weapon with magazines and its buttons can be taller than a small screen.
	var card_scroll := ScrollContainer.new()
	card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(card_scroll)
	detail = VBoxContainer.new()
	detail.name = "Detail"
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 6)
	card_scroll.add_child(detail)
	# Footer.
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	page.add_child(foot)
	status = line(foot, "", 15, FieldHud.MUTED)
	status.name = "Status"
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back := Button.new()
	back.text = "Return to safehouse"
	back.custom_minimum_size = Vector2(240, 42)
	back.pressed.connect(go_back)
	foot.add_child(back)
	back.grab_focus()
	refresh()

# ---------------------------------------------------------------- the wall

func refresh() -> void:
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	tiles.clear()
	var carried := Inventory.stored_weight()
	var limit := Inventory.capacity()
	credits_label.text = "Credits %d" % Campaign.available_credits()
	weight_label.text = "Load %.1f / %.1f kg" % [carried, limit]
	weight_bar.max_value = limit
	weight_bar.value = minf(carried, limit)
	weight_label.add_theme_color_override("font_color", FieldHud.CRITICAL if carried > limit + 0.0001 else FieldHud.AMBER)
	build_rack()
	build_shelf()
	build_crate()
	if carried > limit + 0.0001:
		line(content, "Over the limit: leave something behind before the next job or you will not be able to pick anything else up.", 15, FieldHud.CRITICAL)
	if picked == "" or not tiles.has(picked):
		picked = first_key()
	for key in tiles:
		(tiles[key] as LockerTile).set_picked(key == picked)
	build_detail()

func first_key() -> String:
	for key in tiles:
		return str(key)
	return ""

func section(title: String, note: String) -> HFlowContainer:
	var wall := WallPanel.new()
	content.add_child(wall)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	wall.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var name_label := line(head, title, 15, FieldHud.ACCENT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line(head, note, 13, FieldHud.MUTED).autowrap_mode = TextServer.AUTOWRAP_OFF
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 10)
	column.add_child(flow)
	return flow

func tile(flow: HFlowContainer, key: String, node_name: String) -> LockerTile:
	var t := LockerTile.new()
	t.name = node_name
	t.pressed.connect(select.bind(key))
	flow.add_child(t)
	tiles[key] = t
	return t

func weapon_art(id: String) -> Texture2D:
	return art_texture(WEAPON_ART + id + ".png")

func gear_art(name: String) -> Texture2D:
	return art_texture(GEAR_ART + name + ".png")

# The imported texture when the project has imported it; otherwise the PNG itself, read
# from disk, so a checkout that has not been through the editor's import still shows its art.
static var art_cache: Dictionary = {}
static func art_texture(path: String) -> Texture2D:
	if art_cache.has(path):
		return art_cache[path]
	var found: Texture2D = null
	if ResourceLoader.exists(path):
		found = load(path) as Texture2D
	if found == null:
		var disk := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(disk):
			var image := Image.load_from_file(disk)
			if image != null and not image.is_empty():
				found = ImageTexture.create_from_image(image)
	art_cache[path] = found
	return found

func condition_tint(condition: float) -> Color:
	if condition < 0.35:
		return FieldHud.CRITICAL
	if condition < 0.65:
		return FieldHud.AMBER
	return FieldHud.ACCENT

# The sidearm is the first thing on the rack while it is still owned.
func rack_entries() -> Array:
	var list: Array = []
	var sidearm := Inventory.sidearm_saved_id()
	if sidearm != Weapons.UNARMED:
		list.append({"uid": 0, "id": sidearm, "condition": Weapons.issued_condition(sidearm)})
	for w in Inventory.weapons:
		list.append({"uid": int(w["uid"]), "id": str(w["id"]), "condition": float(w["condition"])})
	return list

func build_rack() -> void:
	var flow := section("WEAPON RACK", "taken out on the next job: the marked one")
	var entries := rack_entries()
	for w in entries:
		var uid := int(w["uid"])
		var id := str(w["id"])
		var condition := float(w["condition"])
		var starts := Inventory.equipped == uid
		var t := tile(flow, "w:%d" % uid, "Tile_w%d" % uid)
		t.custom_minimum_size = Vector2(196, 138)
		t.art = weapon_art(id)
		t.title = Weapons.display_name(id)
		t.sub = "%s  ·  %.1f kg" % [Inventory.condition_name(condition), Weapons.weight(id)]
		t.bar = condition
		t.bar_tint = condition_tint(condition)
		if starts:
			t.badge = "NEXT JOB"
		elif uid == 0:
			t.badge = "ISSUED"
			t.badge_tint = FieldHud.MUTED
	var cradles := maxi(RACK_SLOTS, entries.size() + 1)
	for i in range(entries.size(), cradles):
		var empty := LockerTile.new()
		empty.vacant = true
		empty.custom_minimum_size = Vector2(196, 138)
		empty.disabled = true
		empty.title = "NO WEAPON  ·  bare hands" if entries.is_empty() and i == 0 else ""
		flow.add_child(empty)

func build_shelf() -> void:
	var flow := section("KIT SHELF", "worn pieces are on you when a job starts")
	if Inventory.gear.is_empty():
		line(flow, "Nothing but what you stand in. Armour, boots and gloves come off the people you search (G).", 14, FieldHud.MUTED).custom_minimum_size.x = 560
		return
	for g in Inventory.gear:
		var uid := int(g["uid"])
		var id := str(g["id"])
		var on := int(Inventory.worn.get(Inventory.Worn.slot_of(id), 0)) == uid
		var t := tile(flow, "g:%d" % uid, "Tile_g%d" % uid)
		t.custom_minimum_size = Vector2(160, 138)
		t.art = gear_art(id)
		t.title = Inventory.Worn.display_name(id)
		var known := bool(g["known"])
		t.sub = Inventory.condition_name(float(g["condition"])) if known else "unproven"
		t.bar = float(g["condition"]) if known else -1.0
		t.bar_tint = condition_tint(float(g["condition"]))
		if on:
			t.badge = "WORN"

func build_crate() -> void:
	var flow := section("SUPPLY CRATE", "")
	supply_tile(flow, "s:rounds", "rounds_box", "Spare rounds", Inventory.rounds, Color.WHITE)
	supply_tile(flow, "s:lures", "lure", "Noisemakers", Inventory.lures, Color.WHITE)
	supply_tile(flow, "s:dressings", "dressing", "Field dressings", Inventory.dressings, Color.WHITE)
	supply_tile(flow, "s:torches", "torch", "Torches", Inventory.torches_kept, Color.WHITE)
	for grade in Inventory.lots:
		var tint := Color.WHITE.lerp(preload("res://scripts/item_icon.gd").grade_tint(str(grade)), 0.55)
		supply_tile(flow, "l:" + str(grade), "rounds_box", Gear.display_name(str(grade)), int(Inventory.lots[grade]), tint)
	var total_fired := Inventory.count_total(Inventory.fired)
	var ledger := "Rounds in stock %d  (%d issued-grade, %d other)  ·  fired on finished jobs %d" % [Inventory.rounds + Inventory.count_total(Inventory.lots), Inventory.rounds, Inventory.count_total(Inventory.lots), total_fired]
	if total_fired > 0:
		var parts: Array[String] = []
		for grade in Inventory.fired:
			parts.append("%s %d" % [Gear.display_name(str(grade)).replace(" rounds", "").to_lower(), int(Inventory.fired[grade])])
		ledger += " (" + ", ".join(parts) + ")"
	var ledger_label := line(flow.get_parent(), ledger, 13, FieldHud.MUTED)
	ledger_label.name = "AmmoLedger"

func supply_tile(flow: HFlowContainer, key: String, art_name: String, label: String, amount: int, tint: Color) -> void:
	if amount <= 0 and not key in ["s:rounds", "s:lures", "s:dressings"]:
		return
	var t := tile(flow, key, "Tile_" + key.replace(":", "_"))
	t.custom_minimum_size = Vector2(150, 122)
	t.art = gear_art(art_name)
	t.art_tint = tint if amount > 0 else Color(1, 1, 1, 0.35)
	t.title = label
	t.count = amount
	t.sub = "%.1f kg" % (float(amount) * supply_unit(key, amount))
	t.disabled = false

func supply_unit(key: String, _amount: int) -> float:
	match key:
		"s:lures":
			return Inventory.LURE_WEIGHT
		"s:dressings":
			return Inventory.DRESSING_WEIGHT
		"s:torches":
			return Inventory.TORCH_WEIGHT
	return Inventory.ROUND_WEIGHT

# ---------------------------------------------------------------- the card

func select(key: String) -> void:
	if not tiles.has(key):
		return
	if key != picked:
		mag_index = 0
	picked = key
	for other in tiles:
		(tiles[other] as LockerTile).set_picked(other == key)
	build_detail()

func build_detail() -> void:
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	if picked == "":
		line(detail, "Nothing is kept here yet.", 18, FieldHud.TEXT)
		line(detail, "What you carry out of a job is yours: search the fallen (G), and what you bring back lands on this wall to keep, wear or sell.", 14, FieldHud.MUTED)
		return
	var kind := picked.substr(0, 1)
	var rest := picked.substr(2)
	match kind:
		"w":
			detail_weapon(int(rest))
		"g":
			detail_gear(int(rest))
		"s":
			detail_supply(rest)
		"l":
			detail_lot(rest)

func hero(texture: Texture2D, tint := Color.WHITE) -> void:
	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.105, 0.115, 1.0)
	style.border_color = Color(0.20, 0.29, 0.31, 1.0)
	style.set_border_width_all(1)
	frame.add_theme_stylebox_override("panel", style)
	detail.add_child(frame)
	var picture := TextureRect.new()
	picture.texture = texture
	picture.modulate = tint
	picture.custom_minimum_size = Vector2(0, 170)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(picture)

func actions() -> VBoxContainer:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_child(spacer)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	detail.add_child(column)
	return column

func act(column: Container, node_name: String, text: String, callback: Callable, disabled := false) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.disabled = disabled
	button.custom_minimum_size.y = 38
	button.pressed.connect(callback)
	column.add_child(button)
	return button

func detail_weapon(uid: int) -> void:
	var stored := Inventory.stored_entry(uid)
	var id := str(stored["id"]) if uid != 0 else Inventory.sidearm_saved_id()
	var condition := float(stored["condition"]) if uid != 0 else Weapons.issued_condition(id)
	if id == Weapons.UNARMED or (uid != 0 and stored.is_empty()):
		return
	var starts := Inventory.equipped == uid
	hero(weapon_art(id))
	line(detail, Weapons.display_name(id), 24, FieldHud.TEXT)
	line(detail, "%s  ·  %.1f kg%s" % [Inventory.condition_name(condition), Weapons.weight(id), "  ·  ISSUED" if uid == 0 else ""], 15, condition_tint(condition))
	var wear := FieldHud.health_bar()
	wear.custom_minimum_size.y = 8
	wear.max_value = 1.0
	wear.value = condition
	var fill := StyleBoxFlat.new()
	fill.bg_color = condition_tint(condition)
	wear.add_theme_stylebox_override("fill", fill)
	detail.add_child(wear)
	line(detail, Weapons.stats_line(id), 14, FieldHud.MUTED)
	line(detail, "Hits %d%%  ·  range %d%%  ·  jams +%d%%" % [roundi(Inventory.damage_scale(condition) * 100.0), roundi(Inventory.range_scale(condition) * 100.0), roundi(Inventory.jam_penalty(condition) * 100.0)], 14, FieldHud.MUTED)
	line(detail, str(Weapons.definition(id).get("note", "")), 13, FieldHud.MUTED)
	if starts:
		line(detail, "Goes out with you on the next job.", 14, FieldHud.ACCENT)
	ammo_picker(uid, id)
	mag_editor(uid, id)
	var column := actions()
	if not starts:
		act(column, "StartIssued" if uid == 0 else "Start_%d" % uid, "Take on next job", choose.bind(uid))
	if uid != 0:
		act(column, "Maintain_%d" % uid, "Clean and oil", maintain.bind(uid), not Inventory.can_maintain(uid))
	act(column, "Sell_%d" % uid, "Sell to the fence · %d cr" % Fence.weapon_value(id, condition), sell_weapon.bind(uid))
	act(column, "Drop_%d" % uid, "Leave behind", discard_weapon.bind(uid))

# Which rounds the next job goes out with, shown when there is a choice. A grade
# bought from the armorer is issued for the whole job; a looted one, of which
# there is only what was picked up, fills the magazine in the gun.
func ammo_picker(uid: int, weapon_id: String) -> void:
	if Weapons.heavy(weapon_id) or weapon_id == Weapons.UNARMED:
		return
	var bought: Array = Gear.ORDER.filter(func(id): return Gear.is_ammo(id) and Campaign.owns_gear(id) and Gear.compatible(weapon_id, id))
	var looted: Array = Gear.ORDER.filter(func(id): return Gear.is_ammo(id) and not id in bought and int(Inventory.lots.get(id, 0)) > 0)
	if bought.size() + looted.size() < 2:
		return
	var current := Inventory.mag_default_grade(weapon_id)
	var plan := Inventory.mag_get(uid, 0)
	if not plan.is_empty() and str(plan[0]) in looted and plan.count(plan[0]) == plan.size():
		current = str(plan[0])
	line(detail, "AMMO FOR THE NEXT JOB", 12, FieldHud.ACCENT)
	var flow := HFlowContainer.new()
	flow.name = "AmmoPicker"
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	detail.add_child(flow)
	var ItemIcon = preload("res://scripts/item_icon.gd")
	for id in bought + looted:
		var label := Gear.short_name(str(id)) + ("  x%d" % int(Inventory.lots[id]) if id in looted else "")
		var button := act(flow, "Ammo_" + str(id), label, pick_ammo.bind(uid, weapon_id, str(id)))
		button.custom_minimum_size.y = 32
		button.add_theme_color_override("font_color", ItemIcon.grade_tint(str(id)))
		if str(id) == current:
			var box := StyleBoxFlat.new()
			box.bg_color = Color(FieldHud.ACCENT, 0.22)
			box.border_color = FieldHud.ACCENT
			box.set_border_width_all(2)
			box.set_content_margin_all(8)
			for state in ["normal", "hover", "pressed"]:
				button.add_theme_stylebox_override(state, box)
			button.add_theme_color_override("font_color", FieldHud.TEXT)
			button.set_meta("chosen", true)

func pick_ammo(uid: int, weapon_id: String, grade: String) -> void:
	var title := Gear.display_name(grade).to_lower()
	if not Campaign.owns_gear(grade):
		done(Inventory.mag_fill(uid, weapon_id, grade), "Magazine loaded with %s." % title)
		return
	var old := Inventory.mag_default_grade(weapon_id)
	var ok: bool = grade == old or Campaign.fit_gear(grade)
	done(ok and Inventory.reissue(uid, old, grade), "%s from now on." % title.capitalize())

# The weapon marked for the next job, for the cards of loose rounds.
func next_job_picker() -> void:
	var uid: int = Inventory.equipped
	var stored := Inventory.stored_entry(uid)
	ammo_picker(uid, str(stored["id"]) if uid != 0 and not stored.is_empty() else Inventory.sidearm_saved_id())

# The magazines this weapon takes out: the one in the gun and up to two spares (three with
# a utility rig). Pick one, then press rounds of what is in stock onto it: the last one in
# fires first. The gun's gaps are filled with the issued grade; a spare is only what you
# put in it, and with any spare prepared loose rounds stop refilling the gun on their own.
func mag_editor(uid: int, weapon_id: String) -> void:
	if Weapons.heavy(weapon_id):
		var left := int(Inventory.stored_entry(uid).get("rounds", 0))
		line(detail, "Army issue: %d rounds left in it, and nobody sells more." % left, 13, FieldHud.ACCENT if left > 0 else FieldHud.CRITICAL)
		return
	var ItemIcon = preload("res://scripts/item_icon.gd")
	var size := Inventory.mag_capacity(weapon_id)
	var default_grade := Inventory.mag_default_grade(weapon_id)
	var spare_count := Inventory.spare_list(uid).size()
	mag_index = clampi(mag_index, 0, spare_count)
	line(detail, "MAGAZINES FOR THE NEXT JOB  ·  last in fires first", 12, FieldHud.ACCENT)
	for index in range(spare_count + 1):
		var row := HBoxContainer.new()
		row.name = "MagRow_%d" % index
		row.add_theme_constant_override("separation", 6)
		detail.add_child(row)
		var pick := Button.new()
		pick.name = "MagPick_%d" % index
		pick.text = ("IN GUN" if index == 0 else "SPARE %d" % index) + ("  <" if index == mag_index else "")
		pick.custom_minimum_size = Vector2(84, 24)
		pick.focus_mode = Control.FOCUS_NONE
		pick.add_theme_font_size_override("font_size", 11)
		pick.pressed.connect(mag_pick.bind(index))
		row.add_child(pick)
		var pips := HBoxContainer.new()
		pips.name = "MagPips" if index == 0 else "MagPips_%d" % index
		pips.add_theme_constant_override("separation", 3)
		row.add_child(pips)
		var plan := Inventory.mag_get(uid, index)
		if index == 0:
			for i in range(maxi(0, size - plan.size())):
				pips.add_child(mag_pip(ItemIcon.grade_tint(default_grade).darkened(0.55)))
		else:
			for i in range(maxi(0, size - plan.size())):
				pips.add_child(mag_pip(Color(0.16, 0.2, 0.22)))
		for id in plan:
			pips.add_child(mag_pip(ItemIcon.grade_tint(str(id))))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	detail.add_child(flow)
	var plan := Inventory.mag_get(uid, mag_index)
	var grades: Array = [default_grade]
	for id in Gear.ORDER:
		if Gear.is_ammo(id) and id != default_grade and int(Inventory.lots.get(id, 0)) > 0:
			grades.append(id)
	for id in grades:
		var left := Inventory.mag_available(uid, weapon_id, str(id))
		var label := "+ %s" % Gear.short_name(str(id)) + ("" if str(id) == default_grade else "  %d" % left)
		var button := act(flow, "MagAdd_" + str(id), label, mag_add.bind(uid, weapon_id, str(id), mag_index), plan.size() >= size or left <= 0)
		button.custom_minimum_size.y = 30
		button.add_theme_color_override("font_color", ItemIcon.grade_tint(str(id)))
	act(flow, "MagUndo", "Take last out", mag_undo.bind(uid, mag_index), plan.is_empty()).custom_minimum_size.y = 30
	act(flow, "MagClear", "Clear", mag_clear.bind(uid, mag_index), plan.is_empty()).custom_minimum_size.y = 30
	if spare_count < Inventory.max_spares():
		act(flow, "SpareAdd", "+ Spare magazine", spare_add.bind(uid)).custom_minimum_size.y = 30
	if mag_index > 0:
		act(flow, "SpareRemove", "Remove this spare", spare_remove.bind(uid, mag_index)).custom_minimum_size.y = 30

func mag_pick(index: int) -> void:
	mag_index = index
	refresh()

func spare_add(uid: int) -> void:
	var ok := Inventory.spare_add(uid)
	if ok:
		mag_index = Inventory.spare_list(uid).size()
	done(ok, "Spare magazine added.")

func spare_remove(uid: int, index: int) -> void:
	var ok := Inventory.spare_remove(uid, index)
	mag_index = 0
	done(ok, "Spare magazine removed.")

func mag_pip(tint: Color) -> ColorRect:
	var pip := ColorRect.new()
	pip.custom_minimum_size = Vector2(9, 20)
	pip.color = tint
	return pip

func mag_add(uid: int, weapon_id: String, grade: String, index := 0) -> void:
	done(Inventory.mag_add(uid, weapon_id, grade, index), "Loaded into the magazine.")

func mag_undo(uid: int, index := 0) -> void:
	done(Inventory.mag_undo(uid, index), "Taken out.")

func mag_clear(uid: int, index := 0) -> void:
	done(Inventory.mag_clear(uid, index), "Magazine cleared.")

func detail_gear(uid: int) -> void:
	var g := Inventory.stored_gear(uid)
	if g.is_empty():
		return
	var id := str(g["id"])
	var on := int(Inventory.worn.get(Inventory.Worn.slot_of(id), 0)) == uid
	var known := bool(g["known"])
	hero(gear_art(id))
	line(detail, Inventory.Worn.display_name(id), 24, FieldHud.TEXT)
	line(detail, "%s  ·  %.1f kg%s" % [Inventory.condition_name(float(g["condition"])) if known else "Unproven", Inventory.Worn.weight(id), "  ·  WORN" if on else ""], 15, condition_tint(float(g["condition"])) if known else FieldHud.MUTED)
	line(detail, Inventory.gear_text(g) if known else "Condition and worth unknown until you put it on.", 14, FieldHud.MUTED)
	var column := actions()
	act(column, "Wear_%d" % uid, "Take off" if on else "Put on", wear_gear.bind(uid))
	act(column, "SellGear_%d" % uid, "Sell to the fence · %d cr%s" % [Fence.gear_value(g), "" if known else " (a guess: wear it to learn)"], sell_gear.bind(uid))
	act(column, "DropGear_%d" % uid, "Leave behind", discard_gear.bind(uid))

func detail_supply(kind: String) -> void:
	var data := {"rounds": ["rounds_box", "Spare rounds", Inventory.rounds, Inventory.ROUND_WEIGHT, "Drop 10", "Rounds of the issued grade, topping up the magazine on a job."],
		"lures": ["lure", "Noisemakers", Inventory.lures, Inventory.LURE_WEIGHT, "Drop 1", "Thrown to draw a guard off a post. Three come with every job; these are extra."],
		"dressings": ["dressing", "Field dressings", Inventory.dressings, Inventory.DRESSING_WEIGHT, "Drop 1", "Closes wounds in the field and restores some health."],
		"torches": ["torch", "Torches", Inventory.torches_kept, Inventory.TORCH_WEIGHT, "Drop 1", "Taken off guards. L switches one on in the field."]}
	var info: Array = data[kind]
	hero(gear_art(str(info[0])))
	line(detail, str(info[1]), 24, FieldHud.TEXT)
	line(detail, "%d in stock  ·  %.1f kg" % [int(info[2]), float(int(info[2])) * float(info[3])], 15, FieldHud.AMBER)
	line(detail, str(info[5]), 14, FieldHud.MUTED)
	if kind == "rounds":
		next_job_picker()
	var column := actions()
	act(column, "Sell_" + kind, "Sell to the fence · %d cr" % Fence.supply_value(kind), sell_supply.bind(kind), int(info[2]) <= 0)
	act(column, "Drop_" + kind, "Leave behind  ·  " + str(info[4]).to_lower(), discard_supply.bind(kind), int(info[2]) <= 0)

func detail_lot(grade: String) -> void:
	var amount := int(Inventory.lots.get(grade, 0))
	hero(gear_art("rounds_box"), Color.WHITE.lerp(preload("res://scripts/item_icon.gd").grade_tint(grade), 0.55))
	line(detail, Gear.display_name(grade), 24, FieldHud.TEXT)
	line(detail, "%d in stock  ·  %.1f kg" % [amount, float(amount) * Inventory.ROUND_WEIGHT], 15, FieldHud.AMBER)
	line(detail, "Looted rounds: pick them below for the gun, or load them from the pack in the field.", 14, FieldHud.MUTED)
	next_job_picker()
	var column := actions()
	var step := mini(Inventory.LOT_STEP, amount)
	act(column, "SellLot_" + grade, "Sell %d to the fence · %d cr" % [step, Fence.lot_value(grade, step)], sell_lot.bind(grade), amount <= 0)
	act(column, "DropLot_" + grade, "Leave behind  ·  drop %d" % step, discard_lot.bind(grade), amount <= 0)

# ---------------------------------------------------------------- doing things

func done(ok: bool, message: String) -> void:
	status.text = message if ok else "Unable to save the locker."
	refresh()

func wear_gear(uid: int) -> void:
	done(Inventory.wear_stored(uid), "Saved.")

func discard_gear(uid: int) -> void:
	done(Inventory.discard_gear(uid), "Left behind.")

func sell_lot(grade: String) -> void:
	var price := Inventory.sell_lot(grade)
	done(price >= 0, "Sold for %d credits." % price)

func discard_lot(grade: String) -> void:
	done(Inventory.discard_lot(grade), "Left behind.")

func choose(uid: int) -> void:
	done(Inventory.choose_start(uid), "That is what you take on the next job.")

func maintain(uid: int) -> void:
	done(Inventory.maintain(uid), "Cleaned and oiled.")

func discard_weapon(uid: int) -> void:
	var ok := Inventory.discard_sidearm() if uid == 0 else Inventory.discard_weapon(uid)
	done(ok, "Left behind. " + gone_note(uid))

func sell_weapon(uid: int) -> void:
	var price := Inventory.sell_sidearm() if uid == 0 else Inventory.sell_weapon(uid)
	done(price >= 0, "Sold for %d credits. %s" % [price, gone_note(uid)])

# Selling the last gun is allowed: the player decides, and lives with it.
func gone_note(_uid: int) -> String:
	if rack_entries().is_empty():
		return "Nothing left on the rack: you go out unarmed."
	return ""

func sell_gear(uid: int) -> void:
	var price := Inventory.sell_gear(uid)
	done(price >= 0, "Sold for %d credits." % price)

func sell_supply(kind: String) -> void:
	var price := Inventory.sell_supply(kind)
	done(price >= 0, "Sold for %d credits." % price)

func discard_supply(kind: String) -> void:
	done(Inventory.discard(kind), "Left behind.")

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
