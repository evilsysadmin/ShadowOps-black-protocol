extends RefCounted

# Searching a fallen guard. A body is a short list of things; the agent takes
# them one at a time or all at once. What a guard carries is fixed by who it
# was, not rolled, so a replayed job always pays the same. A taken weapon is a
# swap: the agent's own sidearm is left on the body, and can be taken back.

const Weapons = preload("res://scripts/weapons.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Gear = preload("res://scripts/gear.gd")
const Worn = preload("res://scripts/worn_gear.gd")
const Pack = preload("res://scripts/pack.gd")
const REACH := 1.5

# Kinds that are issued the automatic and the better kit.
static func elite(kind: String) -> bool:
	return kind in ["heavy", "swat"] or military(kind)

# Army issue: looked after, and worth the trouble it takes to get at it.
static func military(kind: String) -> bool:
	return kind in ["soldier", "gunner", "sniper", "rocketeer", "juggernaut"]

# The sidearm a guard of this kind carries.
static func carried_weapon(kind: String) -> String:
	match kind:
		"gunner":
			return "field_mg"
		"sniper":
			return "marksman_rifle"
		"rocketeer":
			return "rocket_launcher"
	return "compact_smg" if elite(kind) else "service_pistol"

# What is still in an army weapon taken off a body: part used, never empty.
static func rounds_left(weapon: String, index: int) -> int:
	return maxi(1, int(ceil(float(Weapons.full_load(weapon)) * (0.4 + 0.6 * roll(weapon, index, 3)))))

# A stable pseudo-random roll in [0, 1) for this guard and purpose: it looks
# random from guard to guard but a replayed job is identical.
static func roll(kind: String, index: int, salt: int) -> float:
	return float(hash("%s:%d:%d" % [kind, index, salt]) % 1000) / 1000.0

# What this guard was carrying besides the weapon.
static func supplies(kind: String, index: int, grade := 1.0) -> Dictionary:
	var found := {}
	# Everyone issued a gun carries a spare magazine for it. The security firm
	# skimps: how full it is depends on the man, and a cheap outfit's less so.
	# Spare rounds are pistol-calibre: an army weapon's own ammunition stays in it.
	var issued := carried_weapon(kind)
	var magazine := float(Weapons.definition("compact_smg" if Weapons.heavy(issued) else issued)["magazine"])
	found["ammo"] = maxi(1, int(round(magazine * (0.6 + 0.4 * roll(kind, index, 2)) * lerpf(0.65, 1.0, grade))))
	if elite(kind):
		found["health"] = 15
		return found
	match index % 3:
		1:
			found["lure"] = 1
		2:
			found["health"] = 15
	return found

# Good ammunition is rare. The guns are there to be seen, and the firm does not
# pay for rounds that will never be fired, so nearly everyone carries only
# the issued surplus. A heavy is likelier to have something decent, a patrol
# guard seldom, and match grade is almost never found on anyone.
# {} if he carries only common rounds.
static func ammo_lot(kind: String, index: int, grade := 1.0) -> Dictionary:
	# A cheap outfit has even less good ammunition lying about.
	var draw := roll(kind, index, 7) / lerpf(0.4, 1.0, grade)
	var amount := 4 + int(roll(kind, index, 8) * 5.0)
	if elite(kind):
		if draw < 0.05:
			return {"grade": "match_rounds", "amount": 4 + int(roll(kind, index, 8) * 3.0)}
		if draw < 0.16:
			return {"grade": "hollow_rounds", "amount": amount}
		if draw < 0.30:
			return {"grade": "service_rounds", "amount": amount}
		return {}
	if draw < 0.10:
		return {"grade": "service_rounds", "amount": amount}
	if draw < 0.14:
		return {"grade": "subsonic_rounds", "amount": amount}
	return {}

# How well the last owner kept it. The security firms skimp on maintenance, so
# nobody's gear is in good shape: a patrol guard's is usually ruined or worn
# and at best serviceable, a heavy's a little better, and nothing is ever above
# three quarters. Mostly low, with the odd lucky find (the roll is squared).
static func condition_for(kind: String, index: int, grade := 1.0) -> float:
	var luck := roll(kind, index, 11)
	if military(kind):
		return 0.82 + 0.18 * luck
	luck *= luck
	var base := 0.40 + 0.35 * luck if elite(kind) else 0.15 + 0.45 * luck
	return base * lerpf(0.75, 1.0, grade)

# What the guard was wearing that is worth having: [id, salt] pairs.
static func worn_pieces(kind: String, index: int) -> Array:
	if elite(kind):
		return [["soft_vest", 1], ["shooting_gloves", 2]]
	match index % 4:
		0:
			return [["soft_boots", 3]]
		2:
			return [["soft_vest", 4]]
	return []

# The body's list, made the first time it is searched and kept after that.
static func items(body: Node3D, index: int) -> Array:
	if not body.has_meta("loot"):
		var kind := str(body.get("kind"))
		var grade := float(body.get("grade")) if body.get("grade") != null else 1.0
		var gunless: bool = body.get("baton") == true
		var list: Array = [] if gunless else [{"kind": "weapon", "weapon": carried_weapon(kind), "condition": condition_for(kind, index, grade), "taken": body.has_meta("disarmed")}]
		if not list.is_empty() and Weapons.heavy(str(list[0]["weapon"])):
			list[0]["rounds"] = rounds_left(str(list[0]["weapon"]), index)
		var found := supplies(kind, index, grade)
		# No gun, nothing to feed it.
		if gunless:
			found.erase("ammo")
		for item_kind in ["ammo", "lure", "health"]:
			if found.has(item_kind):
				list.append({"kind": item_kind, "amount": int(found[item_kind]), "taken": false})
		var lot := {} if gunless else ammo_lot(kind, index, grade)
		if not lot.is_empty():
			list.append({"kind": "lot", "grade": str(lot["grade"]), "amount": int(lot["amount"]), "taken": false})
		for key in body.get_meta("keys", []):
			list.append({"kind": "key", "key": str(key["id"]), "label": str(key["label"]), "taken": false})
		for piece in worn_pieces(kind, index):
			list.append({"kind": "gear", "gear": str(piece[0]), "condition": condition_for(kind, index + int(piece[1]), grade), "bonus": Worn.bonus_for(index, int(piece[1])), "taken": false})
		if body.has_method("take_down"):
			list.append({"kind": "uniform", "stained": not body.has_meta("clean_clothes"), "taken": false})
		body.set_meta("loot", list)
	return body.get_meta("loot")

# Still worth opening: anything not yet taken.
static func has_fresh(body: Node3D, index: int) -> bool:
	for item in items(body, index):
		if not bool(item["taken"]):
			return true
	return false

static func describe(item: Dictionary, _current_weapon := "") -> String:
	match str(item["kind"]):
		"weapon":
			var id := str(item["weapon"])
			var state := float(item["condition"])
			return "%s  ·  %s  (hits %d%%, range %d%%)  ·  %.1f kg" % [Weapons.display_name(id), Inventory.condition_name(state), roundi(Inventory.damage_scale(state) * 100.0), roundi(Inventory.range_scale(state) * 100.0), Weapons.weight(id)]
		"ammo":
			return "Spare magazine  ·  +%d rounds  ·  %.1f kg" % [int(item["amount"]), float(item["amount"]) * Inventory.ROUND_WEIGHT]
		"lot":
			return "%s  ·  +%d rounds  ·  %s  ·  %.1f kg" % [Gear.display_name(str(item["grade"])), int(item["amount"]), Gear.stats_line(str(item["grade"])), float(item["amount"]) * Inventory.ROUND_WEIGHT]
		"lure":
			return "Noisemaker  ·  +%d lure  ·  %.1f kg" % [int(item["amount"]), Inventory.LURE_WEIGHT * float(item["amount"])]
		"health":
			return "Field dressing  ·  +1 dressing  ·  %.1f kg" % Inventory.DRESSING_WEIGHT
		"gear":
			return Worn.unknown_text(str(item["gear"]))
		"key":
			if str(item["key"]) == "codes":
				return "Codes  ·  works the security terminals on this job"
			return "Key  ·  %s  ·  opens a door on this job" % str(item["label"])
		"uniform":
			return "Uniform  ·  pass as one of them%s" % ("  ·  blood on it" if bool(item["stained"]) else "")
	return ""

# The nearest fallen guard in reach with something left to take.
static func target(from: Vector3, roster: Array) -> Node3D:
	var best: Node3D = null
	var best_distance := REACH
	for i in range(roster.size()):
		var member = roster[i]
		if not is_instance_valid(member) or int(member.get("health")) > 0:
			continue
		var offset: Vector3 = (member as Node3D).global_position - from
		if absf(offset.y) > 0.8:
			continue
		offset.y = 0.0
		if offset.length() < best_distance and has_fresh(member as Node3D, i):
			best_distance = offset.length()
			best = member as Node3D
	return best

# Everything it takes to look like this man from across a room.
static func uniform_of(body: Node3D, stained: bool) -> Dictionary:
	var guard: Script = load("res://scripts/guard.gd")
	var kind := str(body.get("kind"))
	var kit: Array = guard.kit_for(String(body.name), kind)
	var tints: Array = guard.gear_tints_for(String(body.name), kind, kit[0])
	return {"kind": kind, "rank": str(body.get("rank")), "stained": stained, "uniform": kit[0], "trousers": kit[1],
		"vest": tints[0], "cap": tints[1], "plate": tints[2]}

# What the agent is carrying beyond the issued kit, for the weight limit.
static func baseline_rounds() -> int:
	return Campaign.kit_reserve() + (8 if Campaign.equipment_active("utility_rig") else 0)

# Every spare round on the agent, of any grade, beyond the issued reserve.
static func spare_rounds(agent: Node3D) -> int:
	return maxi(0, int(agent.get("combat").call("spare_total")) - baseline_rounds())

# The issued-grade spare rounds only (once the other grades are on the shelf).
static func spare_default(agent: Node3D) -> int:
	return maxi(0, int(agent.get("combat").get("reserve")) - baseline_rounds())

static func spare_lures(agent: Node3D) -> int:
	return maxi(0, int(agent.get("distraction_charges")) - Inventory.LURE_BASE - int(agent.get("free_lures")))

# Take one entry. Returns the notice for what happened ("" if nothing).
static func take(body: Node3D, index: int, slot: int, agent: Node3D) -> String:
	var list := items(body, index)
	if slot < 0 or slot >= list.size() or bool(list[slot]["taken"]):
		return ""
	var item: Dictionary = list[slot]
	# Worn, not carried: no weight and no room in the pack.
	if str(item["kind"]) == "uniform":
		item["taken"] = true
		agent.call("wear_uniform", uniform_of(body, bool(item["stained"])))
		var figure: Variant = body.get("body")
		if figure != null:
			figure.strip_uniform()
		return "Changed clothes. Seniors know their own faces: keep your distance"
	var combat: Node = agent.get("combat")
	var weight := 0.0
	match str(item["kind"]):
		"weapon":
			weight = Weapons.weight(str(item["weapon"]))
		"ammo":
			weight = float(item["amount"]) * Inventory.ROUND_WEIGHT
		"lot":
			weight = float(item["amount"]) * Inventory.ROUND_WEIGHT
		"lure":
			weight = float(item["amount"]) * Inventory.LURE_WEIGHT
		"health":
			weight = Inventory.DRESSING_WEIGHT
		"gear":
			weight = Worn.weight(str(item["gear"]))
	if not Inventory.has_room(spare_rounds(agent), spare_lures(agent), weight):
		var now: float = Inventory.carried_weight(spare_rounds(agent), spare_lures(agent))
		return "Too heavy: %.1f kg on top of %.1f / %.1f kg. Drop something first" % [weight, now, Inventory.capacity()]
	var id_taken := ""
	var amount_taken := int(item.get("amount", 1))
	match str(item["kind"]):
		"weapon":
			id_taken = str(item["weapon"])
		"gear":
			id_taken = str(item["gear"])
		"lot":
			id_taken = str(item["grade"])
	if not Pack.fits_extra(Pack.spare_of(agent), Pack.lures_of(agent), Pack.extras_for(str(item["kind"]), id_taken, amount_taken, Pack.spare_of(agent), Pack.lures_of(agent))):
		return "No room in the pack: Esc, then I to make space"
	match str(item["kind"]):
		"weapon":
			var id := str(item["weapon"])
			Inventory.add_weapon(id, float(item["condition"]), int(item.get("rounds", -1)))
			item["taken"] = true
			return "Took the %s (%s)" % [Weapons.display_name(id), Inventory.condition_name(float(item["condition"])).to_lower()]
		"ammo":
			combat.set("reserve", int(combat.get("reserve")) + int(item["amount"]))
			combat.call("update_ammo")
			item["taken"] = true
			return "+%d rounds" % int(item["amount"])
		"lot":
			combat.call("add_rounds", str(item["grade"]), int(item["amount"]))
			item["taken"] = true
			return "+%d %s (I to load)" % [int(item["amount"]), Gear.display_name(str(item["grade"])).to_lower()]
		"lure":
			agent.set("distraction_charges", int(agent.get("distraction_charges")) + int(item["amount"]))
			agent.call("refresh_distraction")
			item["taken"] = true
			return "+%d lure" % int(item["amount"])
		"health":
			Inventory.session["dressings"] = int(Inventory.session["dressings"]) + 1
			item["taken"] = true
			return "+1 field dressing"
		"torch":
			Inventory.session["torches"] = int(Inventory.session.get("torches", 0)) + 1
			item["taken"] = true
			return "+1 torch (L to switch it on)"
		"key":
			Inventory.add_key(str(item["key"]))
			item["taken"] = true
			return "Took the %s key" % str(item["label"]).to_lower()
		"gear":
			var gear_id := str(item["gear"])
			Inventory.add_gear(gear_id, float(item["condition"]), float(item["bonus"]))
			item["taken"] = true
			return "Took the %s (Z to put it on)" % Worn.display_name(gear_id).to_lower()
	return ""

# Everything that fits, heaviest first so a rifle is not crowded out by rounds.
static func take_all(body: Node3D, index: int, agent: Node3D) -> String:
	var notes: Array[String] = []
	var refused := false
	var list := items(body, index)
	for slot in range(list.size()):
		# Changing clothes is a choice of its own, never part of emptying pockets.
		if bool(list[slot]["taken"]) or str(list[slot]["kind"]) == "uniform":
			continue
		var note := take(body, index, slot, agent)
		if note.begins_with("Too heavy") or note.begins_with("No room"):
			refused = true
		elif not note.is_empty():
			notes.append(note)
	var text := "Took: " + "; ".join(notes) if not notes.is_empty() else ""
	if refused:
		text += ("  ·  " if not text.is_empty() else "") + "Too heavy or no room: some left behind"
	return text
