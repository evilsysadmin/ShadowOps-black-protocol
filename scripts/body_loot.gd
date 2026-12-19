extends RefCounted

# Searching a fallen guard. A body is a short list of things; the agent takes
# them one at a time or all at once. What a guard carries is fixed by who it
# was, not rolled, so a replayed job always pays the same. A taken weapon is a
# swap: the agent's own sidearm is left on the body, and can be taken back.

const Weapons = preload("res://scripts/weapons.gd")
const REACH := 1.5
const LURE_CAP := 6

# The sidearm a guard of this kind carries.
static func carried_weapon(kind: String) -> String:
	return "compact_smg" if kind == "heavy" else "service_pistol"

# What this guard was carrying besides the weapon.
static func supplies(kind: String, index: int) -> Dictionary:
	if kind == "heavy":
		return {"ammo": 12, "health": 15}
	match index % 3:
		0:
			return {"ammo": 8}
		1:
			return {"ammo": 6, "lure": 1}
		_:
			return {"ammo": 6, "health": 15}

# The body's list, made the first time it is searched and kept after that.
static func items(body: Node3D, index: int) -> Array:
	if not body.has_meta("loot"):
		var list: Array = [{"kind": "weapon", "weapon": carried_weapon(str(body.get("kind"))), "taken": false, "spent": false}]
		var found := supplies(str(body.get("kind")), index)
		for kind in ["ammo", "lure", "health"]:
			if found.has(kind):
				list.append({"kind": kind, "amount": int(found[kind]), "taken": false, "spent": false})
		body.set_meta("loot", list)
	return body.get_meta("loot")

# Still worth opening: anything not yet taken (a weapon already swapped once
# stays listed to swap back, but does not make the body worth searching again).
static func has_fresh(body: Node3D, index: int) -> bool:
	for item in items(body, index):
		if not bool(item["taken"]) and not bool(item["spent"]):
			return true
	return false

static func describe(item: Dictionary, current_weapon: String) -> String:
	match str(item["kind"]):
		"weapon":
			var id := str(item["weapon"])
			if bool(item["spent"]):
				return "%s  ·  swap back" % Weapons.display_name(id)
			return "%s  ·  swap for your %s" % [Weapons.display_name(id), Weapons.display_name(current_weapon)]
		"ammo":
			return "Spare magazine  ·  +%d rounds" % int(item["amount"])
		"lure":
			return "Noisemaker  ·  +%d lure" % int(item["amount"])
		"health":
			return "Field dressing  ·  +%d health" % int(item["amount"])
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

# Take one entry. Returns the notice for what happened ("" if nothing).
static func take(body: Node3D, index: int, slot: int, agent: Node3D) -> String:
	var list := items(body, index)
	if slot < 0 or slot >= list.size() or bool(list[slot]["taken"]):
		return ""
	var item: Dictionary = list[slot]
	var combat: Node = agent.get("combat")
	match str(item["kind"]):
		"weapon":
			var id := str(item["weapon"])
			var old := str(agent.call("equip_weapon", id))
			item["weapon"] = old
			item["spent"] = true
			return "Took the %s, left your %s" % [Weapons.display_name(id), Weapons.display_name(old)]
		"ammo":
			combat.set("reserve", int(combat.get("reserve")) + int(item["amount"]))
			combat.call("update_ammo")
			item["taken"] = true
			return "+%d rounds" % int(item["amount"])
		"lure":
			agent.set("distraction_charges", mini(int(agent.get("distraction_charges")) + int(item["amount"]), LURE_CAP))
			agent.call("refresh_distraction")
			item["taken"] = true
			return "+%d lure" % int(item["amount"])
		"health":
			if int(agent.get("health")) >= int(agent.get("maximum_health")):
				return "You are not hurt"
			agent.set("health", mini(int(agent.get("maximum_health")), int(agent.get("health")) + int(item["amount"])))
			agent.call("refresh_health")
			item["taken"] = true
			return "+%d health" % int(item["amount"])
	return ""

# Everything that is not a swap-back.
static func take_all(body: Node3D, index: int, agent: Node3D) -> String:
	var notes: Array[String] = []
	var list := items(body, index)
	for slot in range(list.size()):
		if bool(list[slot]["taken"]) or bool(list[slot]["spent"]):
			continue
		var note := take(body, index, slot, agent)
		if not note.is_empty():
			notes.append(note)
	return "Took: " + "; ".join(notes) if not notes.is_empty() else ""
