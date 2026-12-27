extends RefCounted
# What the agent has learned. Jobs pay experience, experience makes levels, a
# level gives points, and points buy ranks in a stat or a skill outright.
# Nothing here makes a job easier until it has been bought.

const SAVE_PATH := "user://progress.cfg"
const MAX_LEVEL := 15
const POINTS_PER_LEVEL := 2
const STAT_RANKS := 5
const Operations = preload("res://scripts/operation_catalog.gd")
const Jobs = preload("res://scripts/job_board.gd")

const STATS := {
	"aim": {"name": "Marksmanship", "tell": "Less spread and kick (6% a rank), and a steadier aim with everything"},
	"stealth": {"name": "Stealth", "tell": "Guards take longer to make you out (6% a rank)"},
	"grit": {"name": "Toughness", "tell": "+10 health a rank"},
	"legs": {"name": "Mobility", "tell": "Move 3% faster a rank"},
}
# Handling each kind of weapon, a point a rank. Sights sway until the hand
# knows the gun: full rank and full marksmanship hold them dead still.
const WEAPON_RANKS := 3
const WEAPON_SKILLS := {
	"pistols": {"name": "Pistols", "tell": "Steadier sights with handguns"},
	"automatics": {"name": "Automatics", "tell": "Steadier sights with machine pistols and squad guns"},
	"longarms": {"name": "Long arms", "tell": "Steadier sights with rifles and launchers"},
}
# Radians the sights wander in untrained hands.
const SWAY := {"pistols": 0.010, "automatics": 0.013, "longarms": 0.016}
const SWAY_PER_SKILL := 0.22
const SWAY_PER_AIM := 0.07

# "level" is the agent's level it takes; "needs" a skill that comes first.
# A skill that costs nothing is one he has from the start.
const SKILLS := {
	"kick": {"name": "Kick", "cost": 0, "level": 1, "needs": "", "tell": "[G] kicks in a level 1 lock: instant, and very loud"},
	"lockpick_1": {"name": "Lockpicking I", "cost": 1, "level": 2, "needs": "", "tell": "Pick level 2 locks"},
	"lockpick_2": {"name": "Lockpicking II", "cost": 2, "level": 5, "needs": "lockpick_1", "tell": "Pick level 3 locks"},
	"quick_fingers": {"name": "Quick fingers", "cost": 1, "level": 3, "needs": "lockpick_1", "tell": "Locks and hand work take 30% less time"},
	"pickpocket": {"name": "Pickpocket", "cost": 2, "level": 3, "needs": "", "tell": "[G] behind an unaware guard takes his keys and leaves him on his feet"},
	"soft_step": {"name": "Soft step", "cost": 2, "level": 3, "needs": "", "tell": "Running and landing carry 40% less far"},
	"quick_reload": {"name": "Quick reload", "cost": 1, "level": 2, "needs": "", "tell": "Reload 25% faster"},
	"field_medic": {"name": "Field medic", "cost": 1, "level": 2, "needs": "", "tell": "A first-aid kit or a dressing gives back 20 more"},
	"medicine": {"name": "Medicine", "cost": 2, "level": 3, "needs": "field_medic", "tell": "Once a job, patch yourself up with no kit: 5 seconds standing still"},
	"hacking_1": {"name": "Hacking I", "cost": 1, "level": 2, "needs": "", "tell": "Hack level 1 terminals without their codes"},
	"hacking_2": {"name": "Hacking II", "cost": 1, "level": 4, "needs": "hacking_1", "tell": "Level 2 terminals; level 1 ones go much quicker"},
	"hacking_3": {"name": "Hacking III", "cost": 2, "level": 7, "needs": "hacking_2", "tell": "Level 3 terminals; lesser ones go much quicker"},
	"electronics": {"name": "Electronics", "cost": 2, "level": 3, "needs": "", "tell": "A rigged fuse box or generator stays dead 2 minutes and passes for a fault: nobody comes"},
	"deep_pockets": {"name": "Deep pockets", "cost": 1, "level": 3, "needs": "", "tell": "Two more lures every job"},
	"strong_back": {"name": "Strong back", "cost": 1, "level": 2, "needs": "", "tell": "Drag a body 40% faster"},
	"gunsmith": {"name": "Gunsmith", "cost": 2, "level": 3, "needs": "", "tell": "Cleaning a stored weapon takes it to 90%, not 70%, twice as fast"},
	"negotiator": {"name": "Negotiator", "cost": 2, "level": 3, "needs": "", "tell": "Jobs and the fence pay 15% more; inside staff talk for free; answer a downed guard's radio, once each"},
}

# How good the lock is on each kind of door, by the key that opens it.
const LOCKS := {"yard": 1, "service": 1, "staff": 1, "laundry": 1, "pump": 1,
	"cold": 2, "stacks": 2, "lab": 2, "spa": 1, "office": 1, "records": 2, "guardroom": 2,
	"counting": 3, "vault": 3, "security": 3, "study": 3, "server": 3, "bunker": 3, "harbour": 3, "notary": 3}
const PICK_SECONDS := [4.5, 6.0, 8.0]
# A boot takes a level 1 lock and nothing better, whatever he learns.
const KICK_LEVEL := 1
# Each rank a hacker has over a terminal's level takes this much off the time.
const HACK_QUICKER := 0.6
const BREACH_NOISE := 22.0

const STORY_XP := 200
const REPLAY_XP := 40
const CONTRACT_XP := 90
const JOB_XP := 80
const JOB_TIER_XP := 30
# Each optional objective: once ever on story work, every time on a side job.
const EXTRA_XP := 25
const JOB_EXTRA_XP := 10
const UNSEEN_BONUS := 0.3
const NO_SHOT_BONUS := 0.2
const ACCIDENT_BONUS := 0.3

static var loaded := false
static var xp := 0
static var ranks: Dictionary = {}
static var owned: Array[String] = []
# Story work already paid in full, so that a replay pays as one.
static var done: Array[String] = []

static func ensure() -> void:
	if not loaded:
		load_saved()

static func load_saved() -> void:
	loaded = true
	xp = 0
	ranks = {}
	owned = []
	done = []
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		# A game from before there was experience is credited for what it has done.
		for operation in Campaign.field_reports:
			if not operation in Operations.CONTRACTS:
				done.append(str(operation))
				xp += STORY_XP
		return
	xp = maxi(0, int(config.get_value("agent", "xp", 0)))
	var saved_done: Variant = config.get_value("agent", "done", [])
	if saved_done is Array:
		for operation in saved_done:
			done.append(str(operation))
	var saved_ranks: Variant = config.get_value("agent", "ranks", {})
	if saved_ranks is Dictionary:
		for stat in STATS.keys() + WEAPON_SKILLS.keys():
			ranks[stat] = clampi(int(saved_ranks.get(stat, 0)), 0, top_rank(stat))
	var saved_skills: Variant = config.get_value("agent", "skills", [])
	if saved_skills is Array:
		for skill in saved_skills:
			if SKILLS.has(str(skill)) and not owned.has(str(skill)):
				owned.append(str(skill))
	# More spent than was ever earned is not a record to honour.
	if points_free() < 0:
		ranks = {}
		owned = []

static func save() -> bool:
	var config := ConfigFile.new()
	config.set_value("agent", "xp", xp)
	config.set_value("agent", "done", done)
	config.set_value("agent", "ranks", ranks)
	config.set_value("agent", "skills", owned)
	return config.save(SAVE_PATH) == OK

# Total experience it takes to stand at a level.
static func needed(level_number: int) -> int:
	return 100 * (level_number - 1) + 25 * (level_number - 1) * (level_number - 2)

static func level_for(total: int) -> int:
	var level_number := 1
	while level_number < MAX_LEVEL and total >= needed(level_number + 1):
		level_number += 1
	return level_number

static func level() -> int:
	ensure()
	return level_for(xp)

static func points_free() -> int:
	var spent := 0
	for stat in ranks:
		spent += int(ranks[stat])
	for skill in owned:
		spent += int(SKILLS[skill]["cost"])
	return (level() - 1) * POINTS_PER_LEVEL - spent

static func rank(stat: String) -> int:
	ensure()
	return int(ranks.get(stat, 0))

static func has(skill: String) -> bool:
	ensure()
	return owned.has(skill) or (SKILLS.has(skill) and int(SKILLS[skill]["cost"]) == 0)

static func top_rank(stat: String) -> int:
	return WEAPON_RANKS if WEAPON_SKILLS.has(stat) else STAT_RANKS

# Stats and weapon skills are both trained a rank at a time.
static func raise_stat(stat: String) -> bool:
	ensure()
	if not (STATS.has(stat) or WEAPON_SKILLS.has(stat)) or rank(stat) >= top_rank(stat) or points_free() < 1:
		return false
	ranks[stat] = rank(stat) + 1
	return save()

# Why a skill cannot be bought right now, or "" if it can.
static func why_not(skill: String) -> String:
	ensure()
	var entry: Dictionary = SKILLS[skill]
	if has(skill):
		return "Learned"
	var first := str(entry["needs"])
	if first != "" and not owned.has(first):
		return "Needs %s" % SKILLS[first]["name"]
	if level() < int(entry["level"]):
		return "Needs level %d" % entry["level"]
	if points_free() < int(entry["cost"]):
		return "Needs %d point%s" % [entry["cost"], "" if int(entry["cost"]) == 1 else "s"]
	return ""

static func buy(skill: String) -> bool:
	if not SKILLS.has(skill) or why_not(skill) != "":
		return false
	owned.append(skill)
	return save()

# What a finished job teaches. Returns what was gained and the levels crossed.
static func award(operation: String, report: Dictionary, accident := false, extras: Array = []) -> Dictionary:
	ensure()
	var base := 0
	if Jobs.is_job(operation):
		base = JOB_XP + JOB_TIER_XP * int(Jobs.offer(operation)["tier"])
	elif operation in Operations.CONTRACTS or operation in Operations.OPENERS:
		base = CONTRACT_XP
	elif done.has(operation):
		base = REPLAY_XP
	else:
		base = STORY_XP
		done.append(operation)
	var share := 1.0
	if not report.is_empty():
		if not bool(report.get("alerted", true)):
			share += UNSEEN_BONUS
		if int(report.get("shots", 1)) == 0:
			share += NO_SHOT_BONUS
	if accident:
		share += ACCIDENT_BONUS
	var before := level()
	var found := 0
	for label in extras:
		if Jobs.is_job(operation):
			found += JOB_EXTRA_XP
		elif not done.has("%s#%s" % [operation, label]):
			found += EXTRA_XP
			done.append("%s#%s" % [operation, label])
	var gained := roundi(base * share) + found
	xp += gained
	save()
	return {"xp": gained, "extra": found, "before": before, "level": level()}

static func summary() -> String:
	var at := level()
	var line := "LEVEL %d" % at
	if at < MAX_LEVEL:
		line += "  ·  XP %d / %d" % [xp, needed(at + 1)]
	var free := points_free()
	if free > 0:
		line += "  ·  %d point%s to spend" % [free, "" if free == 1 else "s"]
	return line

# --- what it all does ---------------------------------------------------------
static func lock_level(key: String) -> int:
	return int(LOCKS.get(key, 1))

# The best lock the agent can pick.
static func lock_rank() -> int:
	return 1 + (1 if has("lockpick_1") else 0) + (1 if has("lockpick_2") else 0)

static func hack_rank() -> int:
	return int(has("hacking_1")) + int(has("hacking_2")) + int(has("hacking_3"))

static func hack_factor(terminal: int) -> float:
	return pow(HACK_QUICKER, maxi(0, hack_rank() - terminal))

static func hand_factor() -> float:
	return 0.7 if has("quick_fingers") else 1.0

static func pick_seconds(lock: int) -> float:
	return PICK_SECONDS[clampi(lock, 1, PICK_SECONDS.size()) - 1] * hand_factor()

static func aim_factor() -> float:
	return 1.0 - 0.06 * rank("aim")

static func sway(kind: String) -> float:
	return float(SWAY.get(kind, 0.0)) * maxf(0.0, 1.0 - SWAY_PER_SKILL * rank(kind) - SWAY_PER_AIM * rank("aim"))

static func pay_factor() -> float:
	return 1.15 if has("negotiator") else 1.0

static func notice_factor() -> float:
	return 1.0 - 0.06 * rank("stealth")

static func health_bonus() -> int:
	return 10 * rank("grit")

static func pace() -> float:
	return 1.0 + 0.03 * rank("legs")

static func noise_factor() -> float:
	return 0.6 if has("soft_step") else 1.0

static func reload_factor() -> float:
	return 0.75 if has("quick_reload") else 1.0

static func heal_bonus() -> int:
	return 20 if has("field_medic") else 0

static func extra_lures() -> int:
	return 2 if has("deep_pockets") else 0

static func drag_factor() -> float:
	return 1.4 if has("strong_back") else 1.0
