extends RefCounted
# One shared row for the search list and the inventory: a keycap with the number
# to press, a drawn icon, the name, a few stat chips, a condition bar and a tag.
# The panels only describe each item (see loot_spec and the inventory's own
# specs); how it looks lives here.

const Earshot = preload("res://scripts/noise.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const ItemIcon = preload("res://scripts/item_icon.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Gear = preload("res://scripts/gear.gd")
const Worn = preload("res://scripts/worn_gear.gd")
const Inventory = preload("res://scripts/inventory.gd")

const GOOD := Color(0.52, 0.88, 0.58)
const BAD := Color(1.0, 0.55, 0.40)
const NEUTRAL := Color(0.68, 0.76, 0.78)
const CARD_WIDTH := 430.0

static func condition_tint(condition: float) -> Color:
	if condition < 0.25:
		return FieldHud.CRITICAL
	if condition < 0.45:
		return Color(1.0, 0.62, 0.35)
	if condition < 0.65:
		return FieldHud.AMBER
	return FieldHud.ACCENT

static func keycap(text: String, lit: bool) -> Control:
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.custom_minimum_size = Vector2(26, 26)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.20, 0.23) if lit else Color(0.08, 0.12, 0.14)
	style.border_color = FieldHud.ACCENT if lit else Color(0.38, 0.48, 0.50)
	style.set_border_width_all(1)
	style.border_width_bottom = 3
	style.set_corner_radius_all(4)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 1.0
	cap.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	FieldHud.dress(label, 15, FieldHud.TEXT if lit else FieldHud.MUTED)
	cap.add_child(label)
	return cap

static func chip(text: String, tint: Color) -> Control:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(tint.r, tint.g, tint.b, 0.16)
	style.border_color = Color(tint.r, tint.g, tint.b, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	box.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = text
	FieldHud.dress(label, 12, tint)
	box.add_child(label)
	return box

static func bar(value: float, tint: Color) -> Control:
	var meter := ProgressBar.new()
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.show_percentage = false
	meter.min_value = 0.0
	meter.max_value = 1.0
	meter.value = clampf(value, 0.0, 1.0)
	meter.custom_minimum_size = Vector2(0, 5)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.0, 0.0, 0.0, 0.45)
	var fill := StyleBoxFlat.new()
	fill.bg_color = tint
	meter.add_theme_stylebox_override("background", track)
	meter.add_theme_stylebox_override("fill", fill)
	return meter

# spec: key (String, "" for none), state ("normal" | "active" | "taken"),
# icon (Control), title, sub, chips [[text, Color]], bar (-1 for none), bar_tint,
# tag, tag_tint.
static func build(spec: Dictionary) -> Control:
	# compact: the sub line sits beside the title (the inventory has many rows).
	var state := str(spec.get("state", "normal"))
	var active := state == "active"
	var gone := state == "taken"
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(float(spec.get("width", CARD_WIDTH)), 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.19, 0.20, 0.92) if active else Color(0.06, 0.10, 0.12, 0.72)
	style.border_color = FieldHud.ACCENT if active else Color(0.22, 0.31, 0.34, 0.8)
	style.set_border_width_all(1)
	style.border_width_left = 4 if active else 1
	style.set_corner_radius_all(4)
	style.content_margin_left = 8.0
	style.content_margin_right = 10.0
	style.content_margin_top = 3.0 if bool(spec.get("compact", false)) else 5.0
	style.content_margin_bottom = style.content_margin_top
	card.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var key_text := str(spec.get("key", ""))
	var slot := CenterContainer.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.custom_minimum_size = Vector2(28, 0)
	if not key_text.is_empty() and not gone:
		slot.add_child(keycap(key_text, active))
	row.add_child(slot)
	var icon: Control = spec.get("icon")
	if icon != null:
		icon.set("dim", gone)
		row.add_child(icon)
	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)
	row.add_child(text_col)
	var compact := bool(spec.get("compact", false))
	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 8)
	text_col.add_child(title_row)
	var title := Label.new()
	title.text = str(spec.get("title", ""))
	FieldHud.dress(title, 16, FieldHud.MUTED if gone else (FieldHud.ACCENT if active else FieldHud.TEXT))
	title_row.add_child(title)
	var sub := str(spec.get("sub", ""))
	if not sub.is_empty():
		var sub_label := Label.new()
		sub_label.text = sub
		FieldHud.dress(sub_label, 12, FieldHud.MUTED)
		if compact:
			title_row.add_child(sub_label)
		else:
			text_col.add_child(sub_label)
	var chips: Array = spec.get("chips", [])
	if not chips.is_empty() and not gone:
		var flow := HFlowContainer.new()
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 2)
		for entry in chips:
			flow.add_child(chip(str(entry[0]), entry[1]))
		text_col.add_child(flow)
	if float(spec.get("bar", -1.0)) >= 0.0 and not gone:
		text_col.add_child(bar(float(spec["bar"]), spec.get("bar_tint", FieldHud.ACCENT)))
	var tag_text := ("TAKEN" if gone else str(spec.get("tag", "")))
	if not tag_text.is_empty():
		var tag := Label.new()
		tag.text = tag_text
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		FieldHud.dress(tag, 12, FieldHud.MUTED if gone else spec.get("tag_tint", FieldHud.AMBER))
		row.add_child(tag)
	return card

# How a looted or carried weapon compares with the one in hand: damage over
# time, worn down by condition. Close scores read as a match.
static func weapon_score(id: String, condition: float) -> float:
	var def := Weapons.definition(id)
	return float(def["damage"]) * Inventory.damage_scale(condition) / maxf(0.05, float(def["cooldown"]))

static func versus(id: String, condition: float, held_id: String, held_condition: float) -> Array:
	var mine := weapon_score(held_id, held_condition)
	var theirs := weapon_score(id, condition)
	if id == held_id and absf(condition - held_condition) < 0.1:
		return ["= what you hold", NEUTRAL]
	if theirs > mine * 1.12:
		return ["▲ out-guns yours", GOOD]
	if theirs < mine * 0.88:
		return ["▼ weaker than yours", BAD]
	return ["≈ about even", NEUTRAL]

static func weapon_chips(id: String, condition: float) -> Array:
	var def := Weapons.definition(id)
	var out: Array = []
	out.append(["%d rounds" % int(def["magazine"]), NEUTRAL])
	if def.has("blast"):
		out.append(["explosive", BAD])
	else:
		out.append(["%d hits" % int(ceil(3.0 / float(def["damage"]))), NEUTRAL])
	out.append(["AUTO" if Weapons.automatic(id) else "%.2fs" % float(def["cooldown"]), NEUTRAL])
	out.append(["heard %d m" % Earshot.heard_at(float(def["noise"])), BAD if float(def["noise"]) >= 20.0 else (GOOD if float(def["noise"]) <= 8.0 else NEUTRAL)])
	out.append(["%.1f kg" % float(def["weight"]), NEUTRAL])
	return out

static func gear_icon_kind(id: String) -> String:
	match Worn.slot_of(id):
		"vest":
			return "vest"
		"boots":
			return "boots"
		"gloves":
			return "gloves"
	return "unknown"

# Gear that has not been worn: the kind shows, what it is worth does not.
static func gear_spec(id: String, known: bool, condition: float, bonus: float) -> Dictionary:
	var spec := {"icon": ItemIcon.make(gear_icon_kind(id), FieldHud.TEXT), "title": Worn.display_name(id)}
	var chips: Array = [["%.1f kg" % Worn.weight(id), NEUTRAL]]
	if known:
		var effect := str(Worn.CATALOG[id]["effect"]) % roundi(Worn.strength(id, condition, bonus) * 100.0)
		chips.push_front([effect, GOOD])
		spec["sub"] = Inventory.condition_name(condition)
		spec["bar"] = condition
		spec["bar_tint"] = condition_tint(condition)
	else:
		chips.push_front(["? worth unknown until worn", FieldHud.AMBER])
		spec["sub"] = "Slot: " + Worn.slot_of(id)
	spec["chips"] = chips
	return spec

# The search list's rows. current_id / current_condition: the weapon in hand.
static func loot_spec(item: Dictionary, held_id: String, held_condition: float) -> Dictionary:
	var spec := {}
	match str(item["kind"]):
		"weapon":
			var id := str(item["weapon"])
			var cond := float(item["condition"])
			spec = {"icon": ItemIcon.make(ItemIcon.kind_for_weapon(id), FieldHud.TEXT), "title": Weapons.display_name(id),
				"sub": "%s  ·  hits %d%%  ·  range %d%%" % [Inventory.condition_name(cond), roundi(Inventory.damage_scale(cond) * 100.0), roundi(Inventory.range_scale(cond) * 100.0)],
				"bar": cond, "bar_tint": condition_tint(cond)}
			var chips := weapon_chips(id, cond)
			if Weapons.heavy(id) and item.has("rounds"):
				chips[0] = ["%d rounds left" % int(item["rounds"]), GOOD if int(item["rounds"]) > 0 else BAD]
			chips.push_front(versus(id, cond, held_id, held_condition))
			spec["chips"] = chips
		"ammo":
			spec = {"icon": ItemIcon.make("mag", ItemIcon.grade_tint(Gear.DEFAULT_AMMO)), "title": "Spare magazine",
				"chips": [["+%d rounds" % int(item["amount"]), GOOD], ["%.1f kg" % (float(item["amount"]) * Inventory.ROUND_WEIGHT), NEUTRAL]]}
		"lot":
			var grade := str(item["grade"])
			var chips: Array = [["+%d rounds" % int(item["amount"]), GOOD]]
			var def := Gear.definition(grade)
			chips.append(["never jams" if float(def.get("jam", 0.0)) <= 0.0 else "jams %d%%" % roundi(float(def["jam"]) * 100.0), GOOD if float(def.get("jam", 0.0)) <= 0.03 else BAD])
			if def.has("damage_scale"):
				chips.append(["%d%% damage" % roundi(float(def["damage_scale"]) * 100.0), GOOD if float(def["damage_scale"]) >= 1.0 else BAD])
			if def.has("reach_scale"):
				chips.append(["%d%% reach" % roundi(float(def["reach_scale"]) * 100.0), GOOD if float(def["reach_scale"]) >= 1.0 else BAD])
			if def.has("armor_scale"):
				chips.append(["%d%% vs plate" % roundi(float(def["armor_scale"]) * 100.0), BAD])
			if def.has("noise_scale"):
				chips.append(["%d%% noise" % roundi(float(def["noise_scale"]) * 100.0), ItemIcon.grade_tint(grade)])
			chips.append(["%.1f kg" % (float(item["amount"]) * Inventory.ROUND_WEIGHT), NEUTRAL])
			spec = {"icon": ItemIcon.make("rounds", ItemIcon.grade_tint(grade), 3), "title": Gear.display_name(grade), "sub": "Ammunition lot  ·  load it with I", "chips": chips}
		"lure":
			spec = {"icon": ItemIcon.make("lure", FieldHud.AMBER), "title": "Noisemaker",
				"chips": [["+%d lure" % int(item["amount"]), GOOD], ["%.1f kg" % (Inventory.LURE_WEIGHT * float(item["amount"])), NEUTRAL]]}
		"health":
			spec = {"icon": ItemIcon.make("dressing", FieldHud.TEXT), "title": "Field dressing",
				"chips": [["+1 dressing", GOOD], ["binds wounds", NEUTRAL], ["%.1f kg" % Inventory.DRESSING_WEIGHT, NEUTRAL]]}
		"torch":
			spec = {"icon": ItemIcon.make("torch", FieldHud.AMBER), "title": "Guard's torch",
				"chips": [["L switches it on", GOOD], ["gives you away in the dark", BAD], ["%.1f kg" % Inventory.TORCH_WEIGHT, NEUTRAL]]}
		"gear":
			spec = gear_spec(str(item["gear"]), false, float(item.get("condition", 0.5)), float(item.get("bonus", 0.0)))
		"uniform":
			var bloody := bool(item["stained"])
			spec = {"icon": ItemIcon.make("vest", FieldHud.ACCENT), "title": "His uniform", "sub": "Change into it  ·  T leaves it",
				"chips": [["pass as one of them", GOOD], ["blood on it" if bloody else "clean", BAD if bloody else GOOD], ["seniors know faces", NEUTRAL]]}
		"key":
			spec = {"icon": ItemIcon.make("key", FieldHud.AMBER), "title": "Key  ·  %s" % str(item["label"]), "chips": [["opens a door on this job", NEUTRAL]]}
	return spec
