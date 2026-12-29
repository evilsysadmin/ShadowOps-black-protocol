extends RefCounted

# The player's hideout. A freelancer with no name starts with the minimum: a cheap
# laptop, a cot and a footlocker. Everything else is earned and bought, a piece at a
# time, out of the same credits as the kit. Saved apart from the campaign, so it can
# never corrupt it; what it costs is subtracted from available credits.

const SAVE_PATH := "user://hideout.cfg"
const TEMP_PATH := "user://hideout.cfg.tmp"

# id -> name, cost, what it does. Order is the order they are offered.
const CATALOG := {
	"records_board": {"name": "Records board", "cost": 60, "text": "A corkboard and a lamp: the field records station. Your own jobs, filed."},
	"armory_bench": {"name": "Armory bench", "cost": 80, "text": "A vise, a bench and a rack: the armory station. Buy and fit kit here."},
	"fence_contact": {"name": "Fence contact", "cost": 90, "text": "A fence who knows your face. He pays 15% more for what you bring him."},
	"door_locks": {"name": "Door locks", "cost": 70, "text": "Real locks and a chain. If a crew ever comes for you, they need longer to get in: you wake up with time to move."},
	"radio_scanner": {"name": "Radio scanner", "cost": 110, "text": "A scanner tuned to the security firms' private channels. Without it their radio is just noise: with it, you hear the guard net on a job, and where whoever is talking stands."},
}
const FENCE_BONUS := 1.15
# Seconds the crew holds back at the start of the night visit, before and after the locks.
const BREAK_IN_BASE := 4.0
const BREAK_IN_LOCKED := 11.0

# The guards' private net is not for everyone: it takes a scanner.
static func hears_guard_net() -> bool:
	return has("radio_scanner")

static func break_in_delay() -> float:
	return BREAK_IN_LOCKED if has("door_locks") else BREAK_IN_BASE

static var owned: Array = []
static var loaded := false

static func load_saved() -> void:
	loaded = true
	owned = []
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	var stored: Variant = config.get_value("hideout", "owned", [])
	if stored is Array:
		for id in stored:
			if CATALOG.has(str(id)) and not owned.has(str(id)):
				owned.append(str(id))

static func ensure() -> void:
	if not loaded:
		load_saved()

static func has(id: String) -> bool:
	ensure()
	return owned.has(id)

static func cost(id: String) -> int:
	return int(CATALOG[id]["cost"]) if CATALOG.has(id) else 0

# Credits already put into the place.
static func spent() -> int:
	ensure()
	var total := 0
	for id in owned:
		total += cost(str(id))
	return total

static func fence_multiplier() -> float:
	return FENCE_BONUS if has("fence_contact") else 1.0

# {"ok": bool, "why": String}
static func can_buy(id: String, credits: int) -> Dictionary:
	if not CATALOG.has(id):
		return {"ok": false, "why": "Unknown upgrade."}
	if has(id):
		return {"ok": false, "why": "Already yours."}
	if credits < cost(id):
		return {"ok": false, "why": "Short by %d credits." % (cost(id) - credits)}
	return {"ok": true, "why": ""}

static func buy(id: String, credits: int) -> bool:
	if not bool(can_buy(id, credits)["ok"]):
		return false
	owned.append(id)
	if save():
		return true
	owned.erase(id)
	return false

static func save() -> bool:
	var config := ConfigFile.new()
	config.set_value("hideout", "owned", owned.duplicate())
	if config.save(TEMP_PATH) != OK:
		return false
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	if dir.file_exists("hideout.cfg"):
		dir.remove("hideout.cfg")
	return dir.rename("hideout.cfg.tmp", "hideout.cfg") == OK
