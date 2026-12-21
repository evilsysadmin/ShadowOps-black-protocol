extends RefCounted

# Site intel: a permanent tip-off about one site, bought in the briefing. It tells
# you where everything worth taking is: the objective, the side jobs and the
# stashes show on the site plan, on the tactical map and as beacons in the level.
# Without it the map shows the layout, the way out and the objective only.
# Saved apart from the campaign, like the hideout; what it costs comes out of
# available credits.

const Operations = preload("res://scripts/operation_catalog.gd")
const SAVE_PATH := "user://site_intel.cfg"
const TEMP_PATH := "user://site_intel.cfg.tmp"
const BASE_PRICE := 40

static var owned: Array = []
static var loaded := false

static func load_saved() -> void:
	loaded = true
	owned = []
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	var stored: Variant = config.get_value("intel", "owned", [])
	if stored is Array:
		for id in stored:
			if not owned.has(str(id)):
				owned.append(str(id))

static func ensure() -> void:
	if not loaded:
		load_saved()

static func has(operation: String) -> bool:
	ensure()
	return owned.has(operation)

# The better the job pays, the more a tip-off costs.
static func price(operation: String) -> int:
	return maxi(5, roundi(float(BASE_PRICE) * Operations.pay_scale(operation) / 5.0) * 5)

static func spent() -> int:
	ensure()
	var total := 0
	for id in owned:
		total += price(str(id))
	return total

# {"ok": bool, "why": String}
static func can_buy(operation: String, credits: int) -> Dictionary:
	if operation == Operations.NIGHT_VISIT:
		return {"ok": false, "why": "Nobody sells tips on a crew coming for you."}
	if has(operation):
		return {"ok": false, "why": "Already yours."}
	if credits < price(operation):
		return {"ok": false, "why": "Short by %d credits." % (price(operation) - credits)}
	return {"ok": true, "why": ""}

static func buy(operation: String, credits: int) -> bool:
	if not bool(can_buy(operation, credits)["ok"]):
		return false
	owned.append(operation)
	if save():
		return true
	owned.erase(operation)
	return false

static func save() -> bool:
	var config := ConfigFile.new()
	config.set_value("intel", "owned", owned.duplicate())
	if config.save(TEMP_PATH) != OK:
		return false
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	if dir.file_exists("site_intel.cfg"):
		dir.remove("site_intel.cfg")
	return dir.rename("site_intel.cfg.tmp", "site_intel.cfg") == OK
