extends RefCounted

# What the agent carries between jobs. Loot is permanent, but only once the
# agent gets out: a job that fails changes nothing, like the rest of the
# campaign. Weight, not slots, limits it. Looted weapons keep a condition:
# what the last owner did to them, and what firing does to them since.
# Saved apart from the campaign, so it can never corrupt it.

const Weapons = preload("res://scripts/weapons.gd")
const SAVE_PATH := "user://inventory.cfg"
const TEMP_PATH := "user://inventory.cfg.tmp"
const BASE_CAPACITY := 7.0
const RIG_CAPACITY := 4.0
const ROUND_WEIGHT := 0.012
const LURE_WEIGHT := 0.2
const DRESSING_WEIGHT := 0.1
const DRESSING_HEAL := 15
const LURE_BASE := 3
const WEAR_PER_SHOT := 0.003
const MAX_COUNT := 99

# Saved state.
static var weapons: Array = []   # {"uid": int, "id": String, "condition": float}
static var rounds := 0           # spare rounds beyond the job's issued kit
static var lures := 0            # lures beyond the issued three
static var dressings := 0
static var equipped := 0         # uid of the carried weapon in hand; 0 = the issued one
static var next_uid := 1
# The job in progress works on a copy; commit() makes it stick.
static var session: Dictionary = {}
static var loaded := false

static func load_saved() -> void:
	loaded = true
	weapons = []
	rounds = 0
	lures = 0
	dressings = 0
	equipped = 0
	next_uid = 1
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	for entry in config.get_value("carry", "weapons", []):
		if not entry is Dictionary or not Weapons.known(str(entry.get("id", ""))):
			continue
		var uid := int(entry.get("uid", 0))
		if uid <= 0 or weapons.any(func(w): return int(w["uid"]) == uid):
			continue
		weapons.append({"uid": uid, "id": str(entry["id"]), "condition": clampf(float(entry.get("condition", 0.5)), 0.0, 1.0)})
		next_uid = maxi(next_uid, uid + 1)
	rounds = clampi(int(config.get_value("carry", "rounds", 0)), 0, MAX_COUNT * 10)
	lures = clampi(int(config.get_value("carry", "lures", 0)), 0, MAX_COUNT)
	dressings = clampi(int(config.get_value("carry", "dressings", 0)), 0, MAX_COUNT)
	var wanted := int(config.get_value("carry", "equipped", 0))
	equipped = wanted if weapons.any(func(w): return int(w["uid"]) == wanted) else 0

# Start a job: work on a copy of what is saved.
static func begin() -> void:
	if not loaded:
		load_saved()
	session = {
		"weapons": weapons.duplicate(true), "dressings": dressings, "equipped": equipped,
		"rounds": rounds, "lures": lures, "next_uid": next_uid,
	}

static func ensure() -> void:
	if session.is_empty():
		begin()

static func capacity() -> float:
	return BASE_CAPACITY + (RIG_CAPACITY if Campaign.equipment_active("utility_rig") else 0.0)

# Weight of everything carried: looted weapons, spare rounds, lures, dressings.
static func carried_weight(spare_rounds: int, spare_lures: int) -> float:
	ensure()
	var total := float(spare_rounds) * ROUND_WEIGHT + float(spare_lures) * LURE_WEIGHT + float(session["dressings"]) * DRESSING_WEIGHT
	for w in session["weapons"]:
		total += Weapons.weight(str(w["id"]))
	return total

static func has_room(spare_rounds: int, spare_lures: int, extra: float) -> bool:
	return carried_weight(spare_rounds, spare_lures) + extra <= capacity() + 0.0001

static func add_weapon(id: String, condition: float) -> int:
	ensure()
	var uid := int(session["next_uid"])
	session["next_uid"] = uid + 1
	session["weapons"].append({"uid": uid, "id": id, "condition": clampf(condition, 0.0, 1.0)})
	return uid

static func entry(uid: int) -> Dictionary:
	ensure()
	for w in session["weapons"]:
		if int(w["uid"]) == uid:
			return w
	return {}

# The weapon in hand: a looted one if equipped, else the issued sidearm.
static func active_weapon() -> String:
	ensure()
	var w := entry(int(session["equipped"]))
	return str(w["id"]) if not w.is_empty() else Campaign.current_weapon()

# 1.0 for issued weapons.
static func active_condition() -> float:
	ensure()
	var w := entry(int(session["equipped"]))
	return float(w["condition"]) if not w.is_empty() else 1.0

# Issued weapon first, then what has been looted.
static func cycle_list() -> Array:
	ensure()
	var list: Array = [0]
	for w in session["weapons"]:
		list.append(int(w["uid"]))
	return list

static func equip(uid: int) -> void:
	ensure()
	session["equipped"] = uid if not entry(uid).is_empty() else 0

static func wear(shots := 1) -> void:
	var w := entry(int(session["equipped"]))
	if not w.is_empty():
		w["condition"] = maxf(0.0, float(w["condition"]) - WEAR_PER_SHOT * float(shots))

# Extra chance of a jam from the weapon's state.
static func jam_penalty(condition: float) -> float:
	return clampf(1.0 - condition, 0.0, 1.0) * 0.30

# Worn weapons hit softer and carry less far.
static func damage_scale(condition: float) -> float:
	return 0.55 + 0.45 * clampf(condition, 0.0, 1.0)

static func range_scale(condition: float) -> float:
	return 0.50 + 0.50 * clampf(condition, 0.0, 1.0)

static func condition_name(condition: float) -> String:
	if condition < 0.25:
		return "Ruined"
	if condition < 0.45:
		return "Worn"
	if condition < 0.65:
		return "Serviceable"
	if condition < 0.85:
		return "Well kept"
	return "Pristine"

# A job was completed: keep what was gained, and what is left of the spares.
static func commit(spare_rounds: int, spare_lures: int) -> bool:
	ensure()
	weapons = session["weapons"].duplicate(true)
	dressings = clampi(int(session["dressings"]), 0, MAX_COUNT)
	equipped = int(session["equipped"])
	next_uid = int(session["next_uid"])
	rounds = clampi(spare_rounds, 0, MAX_COUNT * 10)
	lures = clampi(spare_lures, 0, MAX_COUNT)
	return save()

# What is stored between jobs, for the safehouse locker. These work on the saved
# state itself (no job is running there) and write it straight back.
const MAINTAIN_STEP := 0.15
const MAINTAIN_CAP := 0.70

static func stored_weight() -> float:
	if not loaded:
		load_saved()
	var total := float(rounds) * ROUND_WEIGHT + float(lures) * LURE_WEIGHT + float(dressings) * DRESSING_WEIGHT
	for w in weapons:
		total += Weapons.weight(str(w["id"]))
	return total

static func stored_entry(uid: int) -> Dictionary:
	for w in weapons:
		if int(w["uid"]) == uid:
			return w
	return {}

# The weapon taken on the next job: a carried one, or 0 for the issued sidearm.
static func choose_start(uid: int) -> bool:
	if not loaded:
		load_saved()
	if uid != 0 and stored_entry(uid).is_empty():
		return false
	equipped = uid
	return save()

static func discard_weapon(uid: int) -> bool:
	if not loaded:
		load_saved()
	var index := -1
	for i in range(weapons.size()):
		if int(weapons[i]["uid"]) == uid:
			index = i
	if index < 0:
		return false
	weapons.remove_at(index)
	if equipped == uid:
		equipped = 0
	return save()

# kind: "rounds", "lures" or "dressings". Rounds go in tens, the rest singly.
static func discard(kind: String) -> bool:
	if not loaded:
		load_saved()
	match kind:
		"rounds":
			if rounds <= 0:
				return false
			rounds = maxi(0, rounds - 10)
		"lures":
			if lures <= 0:
				return false
			lures -= 1
		"dressings":
			if dressings <= 0:
				return false
			dressings -= 1
		_:
			return false
	return save()

# Clean and oil. Free, but no amount of it makes a wreck as good as a kept gun.
static func can_maintain(uid: int) -> bool:
	if not loaded:
		load_saved()
	var w := stored_entry(uid)
	return not w.is_empty() and float(w["condition"]) < MAINTAIN_CAP - 0.0001

static func maintain(uid: int) -> bool:
	if not can_maintain(uid):
		return false
	var w := stored_entry(uid)
	w["condition"] = minf(MAINTAIN_CAP, float(w["condition"]) + MAINTAIN_STEP)
	return save()

static func save() -> bool:
	var config := ConfigFile.new()
	config.set_value("carry", "weapons", weapons)
	config.set_value("carry", "rounds", rounds)
	config.set_value("carry", "lures", lures)
	config.set_value("carry", "dressings", dressings)
	config.set_value("carry", "equipped", equipped)
	if config.save(TEMP_PATH) != OK:
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(TEMP_PATH), ProjectSettings.globalize_path(SAVE_PATH)) == OK
