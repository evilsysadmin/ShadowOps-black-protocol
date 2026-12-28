extends RefCounted
# One point to come back to: kept the moment the job's prize is in hand, so
# dying on the way out costs the way out and not the whole job. It remembers what
# the agent carried and what he had already done to the place. Guards still
# standing go back to their rounds, and whoever had been called in has not been.

const Inventory = preload("res://scripts/inventory.gd")
const Reputation = preload("res://scripts/reputation.gd")
const Shuffle = preload("res://scripts/shuffle.gd")

# Lives only while the game is open; a finished or abandoned job drops it.
static var kept: Dictionary = {}
static var resume := false

const AGENT_FIELDS := ["health", "leg_wounds", "distraction_charges", "weapon_drawn", "blade_found"]
const COMBAT_FIELDS := ["rounds", "reserve", "grade", "mag_grades", "spare_mags", "shelved",
	"fired_by_grade", "jammed_by_grade", "shots_fired", "target_hits", "jams"]
const BODY_META := ["loot", "clean_clothes", "disarmed", "civilian_find", "accident", "asleep", "knocked", "stabbed", "strangled"]

static func clear() -> void:
	kept = {}
	resume = false

static func has_for(level: Node) -> bool:
	return not kept.is_empty() and kept["scene"] == level.scene_file_path

static func copy(value: Variant) -> Variant:
	return value.duplicate(true) if value is Array or value is Dictionary else value

static func take(mission: Node) -> void:
	var taken := snapshot(mission)
	if not taken.is_empty():
		kept = taken

# The level as it stands, in plain values that can be written to disk.
static func snapshot(mission: Node) -> Dictionary:
	var player: Node3D = mission.get("player")
	var combat: Node = player.get("combat")
	if not is_instance_valid(combat):
		return {}
	Reputation.ensure()
	var agent := {}
	for field in AGENT_FIELDS:
		agent[field] = copy(player.get(field))
	var weapon := {"weapon_id": combat.get("weapon_id")}
	for field in COMBAT_FIELDS:
		weapon[field] = copy(combat.get(field))
	var down := {}
	var alerted: Array[String] = []
	var seen: Array[String] = []
	var faces: Array[String] = []
	for member in people(mission):
		if member.get("ever_alerted") == true:
			alerted.append(str(member.name))
		if member.get("seen_him") == true:
			seen.append(str(member.name))
		if member.get("saw_face") == true:
			faces.append(str(member.name))
		if int(member.get("health")) > 0:
			continue
		var metas := {}
		for key in BODY_META:
			if member.has_meta(key):
				metas[key] = copy(member.get_meta(key))
		down[str(member.name)] = {"at": (member as Node3D).global_position, "turn": (member as Node3D).rotation.y,
			"stashed": member.get("stashed") == true, "found": member.get("found") == true, "meta": metas}
	var jobs: Array[String] = []
	for job in mission.get("side").get("jobs"):
		if job["done"]:
			jobs.append(str(job["label"]))
	var unlocked: Array[int] = []
	var doors: Array = mission.get("doors").get("doors")
	for i in doors.size():
		if not bool(doors[i]["locked"]):
			unlocked.append(i)
	var used: Array[int] = []
	var kits: Array = mission.get("supplies").get("kits")
	for i in kits.size():
		if kits[i]["used"]:
			used.append(i)
	var log: RefCounted = mission.get("incident_log")
	return {
		"scene": mission.get_parent().scene_file_path,
		# Taken before the prize was in hand: the job carries on, not the way out.
		"open": mission.get("stage") == mission.Stage.RECOVER,
		"run": Shuffle.current,
		"position": player.global_position, "turn": player.rotation.y,
		"agent": agent, "weapon": weapon, "disguise": copy(player.get("disguise")), "face": player.get("face_cover"),
		"inventory": Inventory.session.duplicate(true),
		"down": down, "alerted": alerted, "seen_him": seen, "saw_face": faces, "stood_down": mission.get("stood_down"), "jobs": jobs, "unlocked": unlocked, "used": used, "drops": mission.get("coffee").get("drops_left"), "insider": mission.get("insider").get("done"),
		"elapsed": mission.get("elapsed_seconds"), "announced": mission.get("alert_announced"),
		"footage": copy(mission.get("footage")),
		"log": log.get("entries").duplicate(true), "seen": log.get("seen").duplicate(),
		"heat": Reputation.heat, "withheld": Reputation.withheld, "blood": Reputation.blood, "known_face": Reputation.face,
		"trace": mission.get("trace").snapshot(),
	}

# Everyone whose fate is worth remembering: the site's security and the marks.
static func people(mission: Node) -> Array:
	var found: Array = []
	for member in mission.call("security_roster") + mission.call("contract_targets"):
		if not member.has_meta("reinforcement") and not member in found:
			found.append(member)
	return found

# Put a freshly opened level back the way it was.
static func apply(mission: Node) -> void:
	var player: CharacterBody3D = mission.get("player")
	var combat: Node = player.get("combat")
	Inventory.session = kept["inventory"].duplicate(true)
	if str(combat.get("weapon_id")) != str(kept["weapon"]["weapon_id"]):
		combat.call("swap_weapon", str(kept["weapon"]["weapon_id"]))
	for field in COMBAT_FIELDS:
		var value: Variant = copy(kept["weapon"][field])
		if value is Array:
			(combat.get(field) as Array).assign(value)
		else:
			combat.set(field, value)
	combat.call("update_ammo")
	for field in AGENT_FIELDS:
		player.set(field, copy(kept["agent"][field]))
	if str(kept.get("face", "")) != "":
		player.call("wear_face", str(kept["face"]))
	if not (kept["disguise"] as Dictionary).is_empty():
		player.call("wear_uniform", copy(kept["disguise"]))
	player.global_position = kept["position"]
	player.rotation.y = kept["turn"]
	player.reset_physics_interpolation()
	player.call("place_view", player.global_position)
	for member in people(mission):
		if str(member.name) in kept["alerted"]:
			member.set("ever_alerted", true)
		if str(member.name) in kept.get("seen_him", []):
			member.set("seen_him", true)
		if str(member.name) in kept.get("saw_face", []):
			member.set("saw_face", true)
		if not kept["down"].has(str(member.name)):
			continue
		var body: Dictionary = kept["down"][str(member.name)]
		(member as Node3D).global_position = body["at"]
		(member as Node3D).rotation.y = body["turn"]
		if member.has_method("fall"):
			member.call("fall", Vector3.FORWARD)
		else:
			member.set("health", 0)
		for key in body["meta"]:
			member.set_meta(key, copy(body["meta"][key]))
		member.set("found", body["found"])
		if body["stashed"]:
			mission.get("drag").call("stash", member)
		(member as Node3D).reset_physics_interpolation()
	var doors: Node = mission.get("doors")
	for i in kept["unlocked"]:
		var door: Dictionary = doors.get("doors")[i]
		door["locked"] = false
		doors.call("paint_plate", door)
	var supplies: Node = mission.get("supplies")
	mission.get("coffee").set("drops_left", kept.get("drops", 1))
	if kept.get("insider", false):
		mission.get("insider").call("deliver", false)
	for i in kept["used"]:
		var kit: Dictionary = supplies.get("kits")[i]
		kit["used"] = true
		(kit["node"] as Node3D).hide()
	var side: Node = mission.get("side")
	for job in side.get("jobs"):
		if str(job["label"]) in kept["jobs"]:
			job["done"] = true
			(job["glint"] as Node3D).hide()
			# Only what stays done: a tripped fuse box has long since been reset.
			if str(job["effect"]) in ["alarm_off", "wipe_footage", "cctv_off"]:
				side.call("apply_effect", job["effect"], player, job["at"])
	side.call("refresh")
	(mission.get("footage") as Array).assign(copy(kept["footage"]))
	var log: RefCounted = mission.get("incident_log")
	log.get("entries").assign(kept["log"].duplicate(true))
	log.set("seen", kept["seen"].duplicate())
	mission.get("trace").restore(kept["trace"])
	mission.set("elapsed_seconds", kept["elapsed"])
	mission.set("alert_announced", kept["announced"])
	mission.set("stood_down", kept.get("stood_down", false))
	if kept["announced"] and kept.get("stood_down", false):
		var calm: Label = mission.get("security_label")
		calm.text = "SECURITY | Alert stood down · guards still wary"
		calm.show()
	elif kept["announced"]:
		var label: Label = mission.get("security_label")
		label.text = "SECURITY | Full alert recorded, guards on edge"
		label.show()
	# Dying had already cost him his name; going back takes that back too.
	Reputation.ensure()
	Reputation.heat = kept["heat"]
	Reputation.withheld = kept["withheld"]
	Reputation.blood = kept.get("blood", 0)
	Reputation.face = kept.get("known_face", 0)
	Reputation.save()
