extends RefCounted

# Searching a fallen guard. What a body carries is fixed by who it was, not
# rolled, so a replayed job always pays the same. G searches, once per body.

const REACH := 1.5
const LURE_CAP := 6

# What this guard was carrying. Patrols carry a spare magazine, now and then
# a noisemaker or a field dressing; heavies carry more of everything.
static func contents(kind: String, index: int) -> Dictionary:
	if kind == "heavy":
		return {"ammo": 12, "health": 15}
	match index % 3:
		0:
			return {"ammo": 8}
		1:
			return {"ammo": 6, "lure": 1}
		_:
			return {"ammo": 6, "health": 15}

# The nearest fallen guard in reach that nobody has searched yet.
static func target(from: Vector3, roster: Array) -> Node3D:
	var best: Node3D = null
	var best_distance := REACH
	for member in roster:
		if not is_instance_valid(member) or int(member.get("health")) > 0 or bool(member.get_meta("searched", false)):
			continue
		var offset: Vector3 = (member as Node3D).global_position - from
		if absf(offset.y) > 0.8:
			continue
		offset.y = 0.0
		if offset.length() < best_distance:
			best_distance = offset.length()
			best = member as Node3D
	return best

# Hand the contents to the agent and mark the body searched. Returns the text
# for the pickup notice, or "" if there was nothing to take.
static func search(body: Node3D, index: int, agent: Node3D) -> String:
	if body == null or bool(body.get_meta("searched", false)):
		return ""
	body.set_meta("searched", true)
	var found := contents(str(body.get("kind")), index)
	var parts: Array[String] = []
	var combat: Node = agent.get("combat")
	if found.has("ammo") and is_instance_valid(combat):
		combat.set("reserve", int(combat.get("reserve")) + int(found["ammo"]))
		combat.call("update_ammo")
		parts.append("+%d rounds" % int(found["ammo"]))
	if found.has("lure"):
		var charges := mini(int(agent.get("distraction_charges")) + int(found["lure"]), LURE_CAP)
		agent.set("distraction_charges", charges)
		agent.call("refresh_distraction")
		parts.append("+%d lure" % int(found["lure"]))
	if found.has("health"):
		var hurt := int(agent.get("health")) < int(agent.get("maximum_health"))
		if hurt:
			agent.set("health", mini(int(agent.get("maximum_health")), int(agent.get("health")) + int(found["health"])))
			agent.call("refresh_health")
			parts.append("+%d health" % int(found["health"]))
		else:
			parts.append("field dressing (you are not hurt)")
	return "Searched: " + ", ".join(parts)
