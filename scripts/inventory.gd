extends RefCounted

# What the agent carries between jobs. Loot is permanent, but only once the
# agent gets out: a job that fails changes nothing, like the rest of the
# campaign. Weight, not slots, limits it. Looted weapons keep a condition:
# what the last owner did to them, and what firing does to them since.
# Saved apart from the campaign, so it can never corrupt it.

const Weapons = preload("res://scripts/weapons.gd")
const Worn = preload("res://scripts/worn_gear.gd")
const Fence = preload("res://scripts/fence.gd")
const Gear = preload("res://scripts/gear.gd")
const SAVE_PATH := "user://inventory.cfg"
const TEMP_PATH := "user://inventory.cfg.tmp"
const BASE_CAPACITY := 7.0
const RIG_CAPACITY := 4.0
const ROUND_WEIGHT := 0.012
const LURE_WEIGHT := 0.2
const DRESSING_WEIGHT := 0.1
const DRESSING_HEAL := 15
const LURE_BASE := 3
const TORCH_WEIGHT := 0.4
const WEAR_PER_SHOT := 0.003
const MAX_COUNT := 99

# Saved state.
static var weapons: Array = []   # {"uid": int, "id": String, "condition": float}
static var rounds := 0           # spare rounds beyond the job's issued kit
static var lures := 0            # lures beyond the issued three
static var dressings := 0
static var equipped := 0         # uid of the carried weapon in hand; 0 = the issued one
static var gear: Array = []      # {"uid", "id", "condition", "bonus", "known"}: armour, boots, gloves
static var worn: Dictionary = {} # slot -> uid of the gear put on
static var next_uid := 1
static var lots: Dictionary = {}  # grade id -> spare rounds of a grade other than the one issued
static var fired: Dictionary = {} # grade id -> rounds fired on completed jobs (the ledger)
# The magazine prepared at the safehouse for each weapon (by uid, 0 the issued sidearm):
# grades from the bottom up, the last one fires first. Whatever the plan does not
# fill is topped up with the issued grade when the job starts.
static var mags: Dictionary = {}
static var layout: Dictionary = {} # pack key -> [x, y, turned]: where each thing sits (see pack.gd)
static var sales := 0            # credits made selling looted kit to the fence
static var written_off := 0      # what a surrendered bought weapon had counted as spent (see Campaign.surrender_weapon)
static var bribes := 0           # credits paid out to people on the inside, job by job
static var starter_gone := false # the free sidearm has been sold or left behind
static var torches_kept := 0     # guards' torches carried home
static var blade := false        # a knife that came home from a job: owned, never bought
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
	gear = []
	worn = {}
	next_uid = 1
	sales = 0
	written_off = 0
	bribes = 0
	starter_gone = false
	torches_kept = 0
	blade = false
	lots = {}
	fired = {}
	layout = {}
	mags = {}
	spares = {}
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	sales = maxi(0, int(config.get_value("economy", "sales", 0)))
	written_off = maxi(0, int(config.get_value("economy", "written_off", 0)))
	bribes = maxi(0, int(config.get_value("economy", "bribes", 0)))
	starter_gone = bool(config.get_value("carry", "starter_gone", false))
	torches_kept = clampi(int(config.get_value("carry", "torches", 0)), 0, MAX_COUNT)
	blade = bool(config.get_value("carry", "blade", false))
	lots = clean_counts(config.get_value("carry", "lots", {}))
	fired = clean_counts(config.get_value("ledger", "fired", {}))
	layout = clean_layout(config.get_value("carry", "layout", {}))
	mags = clean_mags(config.get_value("carry", "mags", {}))
	spares = clean_spares(config.get_value("carry", "spares", {}))
	for entry in config.get_value("carry", "weapons", []):
		if not entry is Dictionary or not Weapons.known(str(entry.get("id", ""))):
			continue
		var uid := int(entry.get("uid", 0))
		if uid <= 0 or weapons.any(func(w): return int(w["uid"]) == uid):
			continue
		var loaded := {"uid": uid, "id": str(entry["id"]), "condition": clampf(float(entry.get("condition", 0.5)), 0.0, 1.0)}
		if Weapons.heavy(str(entry["id"])):
			loaded["rounds"] = clampi(int(entry.get("rounds", 0)), 0, Weapons.full_load(str(entry["id"])))
		weapons.append(loaded)
		next_uid = maxi(next_uid, uid + 1)
	for entry in config.get_value("carry", "gear", []):
		if not entry is Dictionary or not Worn.known(str(entry.get("id", ""))):
			continue
		var gear_uid := int(entry.get("uid", 0))
		if gear_uid <= 0 or gear.any(func(g): return int(g["uid"]) == gear_uid) or weapons.any(func(w): return int(w["uid"]) == gear_uid):
			continue
		gear.append({"uid": gear_uid, "id": str(entry["id"]), "condition": clampf(float(entry.get("condition", 0.5)), 0.0, 1.0), "bonus": clampf(float(entry.get("bonus", 0.0)), Worn.MIN_BONUS, Worn.MAX_BONUS), "known": bool(entry.get("known", false))})
		next_uid = maxi(next_uid, gear_uid + 1)
	var on = config.get_value("carry", "worn", {})
	if on is Dictionary:
		for slot in on:
			var item := stored_gear(int(on[slot]))
			if Worn.SLOTS.has(str(slot)) and not item.is_empty() and Worn.slot_of(str(item["id"])) == str(slot):
				worn[str(slot)] = int(item["uid"])
	rounds = clampi(int(config.get_value("carry", "rounds", 0)), 0, MAX_COUNT * 10)
	lures = clampi(int(config.get_value("carry", "lures", 0)), 0, MAX_COUNT)
	dressings = clampi(int(config.get_value("carry", "dressings", 0)), 0, MAX_COUNT)
	var wanted := int(config.get_value("carry", "equipped", 0))
	equipped = wanted if weapons.any(func(w): return int(w["uid"]) == wanted) else 0
	settle_equipped()

# With no sidearm left, a looted weapon is the one taken out rather than bare hands.
static func settle_equipped() -> void:
	if equipped == 0 and not weapons.is_empty() and sidearm_saved_id() == Weapons.UNARMED:
		equipped = int(weapons[0]["uid"])

# The sidearm the next job starts with: the campaign's carried weapon, unless the free one
# is gone, in which case there is none.
static func sidearm_saved_id() -> String:
	var id := Campaign.current_weapon()
	return Weapons.UNARMED if id == Weapons.STARTER and starter_gone else id

static func starter_is_gone() -> bool:
	if not loaded:
		load_saved()
	return starter_gone

# The same during a job, where it may have been put on the floor.
static func sidearm_id() -> String:
	ensure()
	if bool(session["sidearm_gone"]):
		return Weapons.UNARMED
	var id := Campaign.current_weapon()
	return Weapons.UNARMED if id == Weapons.STARTER and bool(session["starter_gone"]) else id

# Start a job: work on a copy of what is saved.
static func has_blade() -> bool:
	if not loaded:
		load_saved()
	return blade

static func begin() -> void:
	if not loaded:
		load_saved()
	session = {
		"weapons": weapons.duplicate(true), "dressings": dressings, "equipped": equipped,
		"rounds": rounds, "lures": lures, "next_uid": next_uid, "lots": lots.duplicate(),
		"gear": gear.duplicate(true), "worn": worn.duplicate(), "layout": layout.duplicate(true),
		"keys": [],   # keys open one job's doors, so they are never kept
		"starter_gone": starter_gone, "torches": torches_kept, "sidearm_gone": false, "lost_sidearm": "",
	}

static func ensure() -> void:
	if session.is_empty():
		begin()

static func capacity() -> float:
	return BASE_CAPACITY + (RIG_CAPACITY if Campaign.equipment_active("utility_rig") else 0.0)

# A saved pack layout: only short keys with three small integers.
static func clean_layout(source: Variant) -> Dictionary:
	var result := {}
	if not source is Dictionary:
		return result
	for key in source:
		var spot = source[key]
		if str(key).length() <= 40 and spot is Array and spot.size() == 3:
			result[str(key)] = [clampi(int(spot[0]), 0, 20), clampi(int(spot[1]), 0, 20), 1 if int(spot[2]) == 1 else 0]
	return result

# A saved {uid: [grade, ...]} table of prepared magazines: known grades only.
static func clean_mags(source: Variant) -> Dictionary:
	var result := {}
	if not source is Dictionary:
		return result
	for key in source:
		var plan: Array = []
		if source[key] is Array:
			for id in source[key]:
				if plan.size() < 60 and Gear.is_ammo(str(id)):
					plan.append(str(id))
		if not plan.is_empty() and str(key).length() <= 12:
			result[str(key)] = plan
	return result

# ---- the prepared magazine ----

# Spare magazines carried for each weapon: a list of magazines, each a list of grades
# from the bottom up. Whoever prepares any spare has chosen what to carry, and loose
# rounds no longer refill the gun by themselves.
static var spares: Dictionary = {}
const SPARE_BASE := 2

static func max_spares() -> int:
	return SPARE_BASE + (1 if Campaign.equipment_active("utility_rig") else 0)

static func clean_spares(source: Variant) -> Dictionary:
	var result := {}
	if not source is Dictionary:
		return result
	for key in source:
		var list: Array = []
		if source[key] is Array:
			for entry in source[key]:
				var plan: Array = []
				if entry is Array:
					for id in entry:
						if plan.size() < 30 and Gear.is_ammo(str(id)):
							plan.append(str(id))
				if list.size() < 3:
					list.append(plan)
		if not list.is_empty() and str(key).length() <= 12:
			result[str(key)] = list
	return result

static func spare_list(uid: int) -> Array:
	return (spares.get(str(uid), []) as Array).duplicate(true)

# True once any spare magazine has rounds in it.
static func spares_planned(uid: int) -> bool:
	for plan in spare_list(uid):
		if not (plan as Array).is_empty():
			return true
	return false

# Magazine 0 is the one in the gun, 1 and up the spares.
static func mag_get(uid: int, index := 0) -> Array:
	if index <= 0:
		return mag_plan(uid)
	var list := spare_list(uid)
	return (list[index - 1] as Array).duplicate() if index - 1 < list.size() else []

static func mag_put(uid: int, index: int, plan: Array) -> void:
	if index <= 0:
		if plan.is_empty():
			mags.erase(str(uid))
		else:
			mags[str(uid)] = plan
		return
	var list := spare_list(uid)
	if index - 1 < list.size():
		list[index - 1] = plan
		spares[str(uid)] = list

static func mag_plan(uid: int) -> Array:
	return (mags.get(str(uid), []) as Array).duplicate()

static func mag_capacity(weapon_id: String) -> int:
	return int(Gear.effective(weapon_id, Campaign.gear_fitted)["magazine"])

static func mag_default_grade(weapon_id: String) -> String:
	return str(Gear.effective(weapon_id, Campaign.gear_fitted)["ammo"])

# How many rounds of a grade the whole plan for this weapon uses.
static func planned_of(uid: int, grade: String) -> int:
	var total := mag_plan(uid).count(grade)
	for plan in spare_list(uid):
		total += (plan as Array).count(grade)
	return total

# Rounds of a grade that the plan has not yet used up (the issued grade is endless in the gun,
# and what the spares use of it comes out of the kit reserve on the job).
static func mag_available(uid: int, weapon_id: String, grade: String) -> int:
	if grade == mag_default_grade(weapon_id):
		return 99
	return maxi(0, int(lots.get(grade, 0)) - planned_of(uid, grade))

static func mag_add(uid: int, weapon_id: String, grade: String, index := 0) -> bool:
	if not loaded:
		load_saved()
	var plan := mag_get(uid, index)
	if index > spare_list(uid).size() or not Gear.is_ammo(grade) or plan.size() >= mag_capacity(weapon_id) or mag_available(uid, weapon_id, grade) <= 0:
		return false
	plan.append(grade)
	mag_put(uid, index, plan)
	return save()

static func mag_undo(uid: int, index := 0) -> bool:
	if not loaded:
		load_saved()
	var plan := mag_get(uid, index)
	if plan.is_empty():
		return false
	plan.pop_back()
	mag_put(uid, index, plan)
	return save()

static func mag_clear(uid: int, index := 0) -> bool:
	if not loaded:
		load_saved()
	if mag_get(uid, index).is_empty():
		return false
	mag_put(uid, index, [])
	return save()

# The gun's magazine filled with one grade, as far as the stock goes.
static func mag_fill(uid: int, weapon_id: String, grade: String) -> bool:
	if not loaded:
		load_saved()
	mag_put(uid, 0, [])
	var plan: Array = []
	for i in mini(mag_capacity(weapon_id), mag_available(uid, weapon_id, grade)):
		plan.append(grade)
	mag_put(uid, 0, plan)
	return save()

# Another grade is issued from now on: what a magazine plan meant as issued rounds
# is the new one, and the gun's own magazine is all of it.
static func reissue(uid: int, old: String, new: String) -> bool:
	if not loaded:
		load_saved()
	for index in range(1, spare_list(uid).size() + 1):
		mag_put(uid, index, mag_get(uid, index).map(func(id): return new if str(id) == old else str(id)))
	mag_put(uid, 0, [])
	return save()

static func spare_add(uid: int) -> bool:
	if not loaded:
		load_saved()
	var list := spare_list(uid)
	if list.size() >= max_spares():
		return false
	list.append([])
	spares[str(uid)] = list
	return save()

static func spare_remove(uid: int, index: int) -> bool:
	if not loaded:
		load_saved()
	var list := spare_list(uid)
	if index < 1 or index > list.size():
		return false
	list.remove_at(index - 1)
	if list.is_empty():
		spares.erase(str(uid))
	else:
		spares[str(uid)] = list
	return save()

# A saved {grade: count} table with only known grades and positive counts.
static func clean_counts(source: Variant) -> Dictionary:
	var result := {}
	if not source is Dictionary:
		return result
	for grade in source:
		var count := clampi(int(source[grade]), 0, MAX_COUNT * 10)
		if Gear.is_ammo(str(grade)) and count > 0:
			result[str(grade)] = count
	return result

static func count_total(table: Dictionary) -> int:
	var total := 0
	for grade in table:
		total += int(table[grade])
	return total

# Weight of everything carried: looted weapons, spare rounds, lures, dressings.
static func carried_weight(spare_rounds: int, spare_lures: int) -> float:
	ensure()
	var total := float(spare_rounds) * ROUND_WEIGHT + float(spare_lures) * LURE_WEIGHT + float(session["dressings"]) * DRESSING_WEIGHT
	total += float(torches()) * TORCH_WEIGHT
	for w in session["weapons"]:
		total += Weapons.weight(str(w["id"]))
	for g in session["gear"]:
		total += Worn.weight(str(g["id"]))
	return total

# Torches taken off guards: carried for the job, sold to the fence after it.
static func torches() -> int:
	return int(session.get("torches", 0))

static func has_room(spare_rounds: int, spare_lures: int, extra: float) -> bool:
	return carried_weight(spare_rounds, spare_lures) + extra <= capacity() + 0.0001

# left: rounds in an army weapon; -1 for a full load. Ignored for everything else.
static func add_weapon(id: String, condition: float, left := -1) -> int:
	ensure()
	var uid := int(session["next_uid"])
	session["next_uid"] = uid + 1
	var added := {"uid": uid, "id": id, "condition": clampf(condition, 0.0, 1.0)}
	if Weapons.heavy(id):
		added["rounds"] = Weapons.full_load(id) if left < 0 else mini(left, Weapons.full_load(id))
	session["weapons"].append(added)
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
	return str(w["id"]) if not w.is_empty() else sidearm_id()

# The issued weapon's own state when nothing looted is in hand (Weapons.issued_condition).
static func active_condition() -> float:
	ensure()
	var w := entry(int(session["equipped"]))
	return float(w["condition"]) if not w.is_empty() else Weapons.issued_condition(sidearm_id())

# Issued weapon first, then what has been looted.
static func cycle_list() -> Array:
	ensure()
	var list: Array = []
	if sidearm_id() != Weapons.UNARMED or session["weapons"].is_empty():
		list.append(0)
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

# A weapon leaves the pack for the floor. In hand, the issued sidearm comes back.
static func drop_weapon(uid: int) -> Dictionary:
	ensure()
	var gone := entry(uid)
	if gone.is_empty():
		return {}
	session["weapons"].erase(gone)
	if int(session["equipped"]) == uid:
		session["equipped"] = 0
	return gone

# The issued sidearm leaves the hand for the floor. It comes back as an ordinary looted
# weapon if it is picked up again; a bought one is surrendered when the job is kept.
static func drop_sidearm() -> Dictionary:
	ensure()
	var id := sidearm_id()
	if id == Weapons.UNARMED:
		return {}
	var gone := {"id": id, "condition": Weapons.issued_condition(id)}
	session["sidearm_gone"] = true
	if id == Weapons.STARTER:
		session["starter_gone"] = true
	else:
		session["lost_sidearm"] = id
	if int(session["equipped"]) == 0 and not session["weapons"].is_empty():
		session["equipped"] = int(session["weapons"][0]["uid"])
	return gone

# Armour leaves the pack (or the body) for the floor.
static func drop_gear(uid: int) -> Dictionary:
	ensure()
	var gone := gear_entry(uid)
	if gone.is_empty():
		return {}
	session["gear"].erase(gone)
	var slot := Worn.slot_of(str(gone["id"]))
	if int(session["worn"].get(slot, 0)) == uid:
		session["worn"].erase(slot)
	return gone

static func has_key(id: String) -> bool:
	ensure()
	return not id.is_empty() and session["keys"].has(id)

static func add_key(id: String) -> void:
	ensure()
	if not session["keys"].has(id):
		session["keys"].append(id)

# Worn gear in a job (the session copy).
static func add_gear(id: String, condition: float, bonus: float) -> int:
	ensure()
	var uid := int(session["next_uid"])
	session["next_uid"] = uid + 1
	session["gear"].append({"uid": uid, "id": id, "condition": clampf(condition, 0.0, 1.0), "bonus": clampf(bonus, Worn.MIN_BONUS, Worn.MAX_BONUS), "known": false})
	return uid

static func gear_entry(uid: int) -> Dictionary:
	ensure()
	for g in session["gear"]:
		if int(g["uid"]) == uid:
			return g
	return {}

static func stored_gear(uid: int) -> Dictionary:
	for g in gear:
		if int(g["uid"]) == uid:
			return g
	return {}

# What is on, per slot; {} if nothing.
static func worn_entry(slot: String) -> Dictionary:
	ensure()
	return gear_entry(int(session["worn"].get(slot, 0)))

# Put something on (replacing what is in its slot) and learn what it is.
static func wear_gear(uid: int) -> bool:
	var g := gear_entry(uid)
	if g.is_empty():
		return false
	session["worn"][Worn.slot_of(str(g["id"]))] = uid
	g["known"] = true
	return true

static func worn_strength(slot: String) -> float:
	var g := worn_entry(slot)
	return 0.0 if g.is_empty() else Worn.strength(str(g["id"]), float(g["condition"]), float(g["bonus"]))

# Share of each hit the armour stops, how much quieter the agent moves, and how much faster a reload is.
static func protection() -> float:
	return minf(0.6, worn_strength("vest"))

static func noise_cut() -> float:
	return minf(0.6, worn_strength("boots"))

static func reload_cut() -> float:
	return minf(0.4, worn_strength("gloves"))

# Armour wears out where it is hit.
static func wear_vest() -> void:
	var g := worn_entry("vest")
	if not g.is_empty():
		g["condition"] = maxf(0.0, float(g["condition"]) - Worn.VEST_WEAR)

# Describe a carried piece the way the agent would see it.
static func gear_text(g: Dictionary) -> String:
	if not bool(g["known"]):
		return Worn.unknown_text(str(g["id"]))
	return Worn.known_text(str(g["id"]), float(g["condition"]), float(g["bonus"]), condition_name(float(g["condition"])))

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
static func commit(spare_rounds: int, spare_lures: int, spare_lots: Dictionary = {}, fired_now: Dictionary = {}) -> bool:
	ensure()
	lots = clean_counts(spare_lots)
	for grade in clean_counts(fired_now):
		fired[grade] = int(fired.get(grade, 0)) + int(fired_now[grade])
	weapons = session["weapons"].duplicate(true)
	dressings = clampi(int(session["dressings"]), 0, MAX_COUNT)
	equipped = int(session["equipped"])
	starter_gone = bool(session["starter_gone"])
	var lost := str(session["lost_sidearm"])
	if lost != "" and Campaign.surrender_weapon(lost):
		written_off += Weapons.cost(lost)
	next_uid = int(session["next_uid"])
	gear = session["gear"].duplicate(true)
	worn = session["worn"].duplicate()
	layout = clean_layout(session.get("layout", {}))
	rounds = clampi(spare_rounds, 0, MAX_COUNT * 10)
	lures = clampi(spare_lures, 0, MAX_COUNT)
	torches_kept = clampi(int(session.get("torches", 0)), 0, MAX_COUNT)
	return save()

# What is stored between jobs, for the safehouse locker. These work on the saved
# state itself (no job is running there) and write it straight back.
const MAINTAIN_STEP := 0.15
const MAINTAIN_CAP := 0.70
const GUNSMITH_CAP := 0.90

static func stored_weight() -> float:
	if not loaded:
		load_saved()
	var total := float(rounds + count_total(lots)) * ROUND_WEIGHT + float(lures) * LURE_WEIGHT + float(dressings) * DRESSING_WEIGHT + float(torches_kept) * TORCH_WEIGHT
	for w in weapons:
		total += Weapons.weight(str(w["id"]))
	for g in gear:
		total += Worn.weight(str(g["id"]))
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
	if uid == 0 and sidearm_saved_id() == Weapons.UNARMED:
		return false
	equipped = uid
	return save()

# The sidearm, from the locker: sold to the fence or left behind. Hands are all that is left
# if nothing looted is carried: that is the player's lookout.
static func sell_sidearm() -> int:
	if not loaded:
		load_saved()
	var id := sidearm_saved_id()
	if id == Weapons.UNARMED:
		return -1
	var price := Fence.weapon_value(id, Weapons.issued_condition(id))
	var kept := sales
	sales += price
	if not discard_sidearm():
		sales = kept
		return -1
	return price

static func discard_sidearm() -> bool:
	if not loaded:
		load_saved()
	var id := sidearm_saved_id()
	if id == Weapons.UNARMED:
		return false
	var was_equipped := equipped
	if id == Weapons.STARTER:
		starter_gone = true
	else:
		written_off += Weapons.cost(id)
		if not Campaign.surrender_weapon(id):
			written_off -= Weapons.cost(id)
			return false
	if equipped == 0:
		settle_equipped()
	if save():
		return true
	if id == Weapons.STARTER:
		starter_gone = false
	equipped = was_equipped
	return false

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
		"torches":
			if torches_kept <= 0:
				return false
			torches_kept -= 1
		_:
			return false
	return save()

# The locker's gear: wearing or leaving it works on the saved state.
static func wear_stored(uid: int) -> bool:
	if not loaded:
		load_saved()
	var g := stored_gear(uid)
	if g.is_empty():
		return false
	var slot := Worn.slot_of(str(g["id"]))
	if int(worn.get(slot, 0)) == uid:
		worn.erase(slot)
	else:
		worn[slot] = uid
		g["known"] = true
	return save()

static func discard_gear(uid: int) -> bool:
	if not loaded:
		load_saved()
	for i in range(gear.size()):
		if int(gear[i]["uid"]) == uid:
			var slot := Worn.slot_of(str(gear[i]["id"]))
			if int(worn.get(slot, 0)) == uid:
				worn.erase(slot)
			gear.remove_at(i)
			return save()
	return false

# Clean and oil. Free, but no amount of it makes a wreck as good as a kept gun.
static func can_maintain(uid: int) -> bool:
	if not loaded:
		load_saved()
	var w := stored_entry(uid)
	return not w.is_empty() and float(w["condition"]) < maintain_cap() - 0.0001

static func gunsmith() -> bool:
	return load("res://scripts/progress.gd").has("gunsmith")

static func maintain_cap() -> float:
	return GUNSMITH_CAP if gunsmith() else MAINTAIN_CAP

static func maintain(uid: int) -> bool:
	if not can_maintain(uid):
		return false
	var w := stored_entry(uid)
	w["condition"] = minf(maintain_cap(), float(w["condition"]) + MAINTAIN_STEP * (2.0 if gunsmith() else 1.0))
	return save()

# Credits made selling loot. They add to what the campaign has earned.
static func sales_total() -> int:
	if not loaded:
		load_saved()
	return sales - written_off

static func bribes_total() -> int:
	if not loaded:
		load_saved()
	return bribes

# Money handed over in the field is gone, whatever becomes of the job.
static func pay_bribe(cost: int) -> bool:
	if not loaded:
		load_saved()
	bribes += cost
	if save():
		return true
	bribes -= cost
	return false

# Sell a stored weapon or piece of gear, or one lot of supplies, to the fence.
# Returns the credits it fetched, or -1 if nothing was sold or it could not be saved.
static func sell_weapon(uid: int) -> int:
	if not loaded:
		load_saved()
	var w := stored_entry(uid)
	if w.is_empty():
		return -1
	var price := Fence.weapon_value(str(w["id"]), float(w["condition"]))
	var kept := sales
	sales += price
	if not discard_weapon(uid):
		sales = kept
		return -1
	return price

static func sell_gear(uid: int) -> int:
	if not loaded:
		load_saved()
	var g := stored_gear(uid)
	if g.is_empty():
		return -1
	var price := Fence.gear_value(g)
	var kept := sales
	sales += price
	if not discard_gear(uid):
		sales = kept
		return -1
	return price

static func sell_supply(kind: String) -> int:
	if not loaded:
		load_saved()
	var price := Fence.supply_value(kind)
	var kept := sales
	sales += price
	if price <= 0 or not discard(kind):
		sales = kept
		return -1
	return price

# Rounds a fence takes in one go.
const LOT_STEP := 10

# Sell up to ten rounds of a stored grade. Returns the credits, or -1.
static func sell_lot(grade: String) -> int:
	if not loaded:
		load_saved()
	var have := int(lots.get(grade, 0))
	if have <= 0:
		return -1
	var count := mini(LOT_STEP, have)
	var price := Fence.lot_value(grade, count)
	var kept_lots := lots.duplicate()
	var kept_sales := sales
	lots[grade] = have - count
	lots = clean_counts(lots)
	sales += price
	if not save():
		lots = kept_lots
		sales = kept_sales
		return -1
	return price

static func discard_lot(grade: String) -> bool:
	if not loaded:
		load_saved()
	var have := int(lots.get(grade, 0))
	if have <= 0:
		return false
	lots[grade] = have - mini(LOT_STEP, have)
	lots = clean_counts(lots)
	return save()

# Take a worn piece off.
static func remove_gear(uid: int) -> bool:
	var g := gear_entry(uid)
	if g.is_empty():
		return false
	var slot := Worn.slot_of(str(g["id"]))
	if int(session["worn"].get(slot, 0)) != uid:
		return false
	session["worn"].erase(slot)
	return true

static func save() -> bool:
	var config := ConfigFile.new()
	config.set_value("carry", "weapons", weapons)
	config.set_value("carry", "rounds", rounds)
	config.set_value("carry", "lures", lures)
	config.set_value("carry", "dressings", dressings)
	config.set_value("carry", "equipped", equipped)
	config.set_value("carry", "gear", gear)
	config.set_value("carry", "worn", worn)
	config.set_value("economy", "sales", sales)
	config.set_value("economy", "written_off", written_off)
	config.set_value("economy", "bribes", bribes)
	config.set_value("carry", "starter_gone", starter_gone)
	config.set_value("carry", "torches", torches_kept)
	config.set_value("carry", "blade", blade)
	config.set_value("carry", "lots", lots)
	config.set_value("carry", "layout", layout)
	config.set_value("carry", "mags", mags)
	config.set_value("carry", "spares", spares)
	config.set_value("ledger", "fired", fired)
	if config.save(TEMP_PATH) != OK:
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(TEMP_PATH), ProjectSettings.globalize_path(SAVE_PATH)) == OK
