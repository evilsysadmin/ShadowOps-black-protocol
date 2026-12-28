extends RefCounted
# Several games side by side. The files in user:// are always the game being
# played; the others wait in their own folder. Changing game copies the one in
# play away first and gives up if that fails, so no game is lost on the way.
# Settings belong to the machine, not to a game, and are left alone.

const Inventory = preload("res://scripts/inventory.gd")
const Hideout = preload("res://scripts/hideout.gd")
const SiteIntel = preload("res://scripts/site_intel.gd")
const Footage = preload("res://scripts/footage.gd")
const Reputation = preload("res://scripts/reputation.gd")
const Checkpoint = preload("res://scripts/checkpoint.gd")
const Jobs = preload("res://scripts/job_board.gd")
const Progress = preload("res://scripts/progress.gd")
const Session = preload("res://scripts/session.gd")

const FILES := ["campaign.cfg", "reputation.cfg", "records.cfg", "inventory.cfg", "footage.cfg", "hideout.cfg", "site_intel.cfg", "jobs.cfg", "progress.cfg", "difficulty.cfg", "session.cfg"]
const COUNT := 5
const ROOT := "user://saves"
const INDEX := "user://saves/index.cfg"

static func folder(slot: int) -> String:
	return "%s/slot%d" % [ROOT, slot]

# A player from before there were slots is playing slot 1.
static func active() -> int:
	var config := ConfigFile.new()
	if config.load(INDEX) != OK:
		return 1
	return clampi(int(config.get_value("slots", "active", 1)), 1, COUNT)

static func set_active(slot: int) -> bool:
	DirAccess.make_dir_recursive_absolute(ROOT)
	var config := ConfigFile.new()
	config.set_value("slots", "active", slot)
	return config.save(INDEX) == OK

# Where a slot's files are now.
static func place(slot: int) -> String:
	return "user://" if slot == active() else folder(slot) + "/"

static func has_game(slot: int) -> bool:
	var at := place(slot)
	# A difficulty picked and nothing done yet is not a game to keep; a job half
	# done is.
	return FILES.any(func(file: String) -> bool: return not file in ["difficulty.cfg", Session.FILE] and FileAccess.file_exists(at.path_join(file))) or Session.in_mission(at)

# The first empty slot other than the one in play, or 0 when all are taken.
static func free_slot() -> int:
	for slot in range(1, COUNT + 1):
		if slot != active() and not has_game(slot):
			return slot
	return 0

# Make "to" hold exactly the game files of "from".
static func mirror(from: String, to: String) -> bool:
	if to != "user://" and DirAccess.make_dir_recursive_absolute(to) != OK:
		return false
	# Everything is copied aside before anything is replaced.
	var staged: Array[String] = []
	for file in FILES:
		if FileAccess.file_exists(from.path_join(file)):
			if DirAccess.copy_absolute(from.path_join(file), to.path_join(file) + ".new") != OK:
				for done in staged:
					DirAccess.remove_absolute(to.path_join(done) + ".new")
				return false
			staged.append(file)
	for file in FILES:
		var target := to.path_join(file)
		if file in staged:
			if DirAccess.rename_absolute(target + ".new", target) != OK:
				return false
		elif FileAccess.file_exists(target) and DirAccess.remove_absolute(target) != OK:
			return false
	return true

# Keep a copy of the game in play in its own folder.
static func store() -> bool:
	return mirror("user://", folder(active()))

static func switch_to(slot: int) -> bool:
	if slot < 1 or slot > COUNT:
		return false
	if slot == active():
		return true
	if not has_game(slot) or not store():
		return false
	if not mirror(folder(slot), "user://") or not set_active(slot):
		return false
	reload()
	return true

# A blank game. The one in play, if it has anything in it, stays in its slot.
static func new_game() -> bool:
	if not has_game(active()):
		reload()
		return true
	var slot := free_slot()
	if slot == 0 or not store():
		return false
	for file in FILES:
		var live := "user://".path_join(file)
		if FileAccess.file_exists(live) and DirAccess.remove_absolute(live) != OK:
			return false
	if not set_active(slot):
		return false
	reload()
	return true

static func delete(slot: int) -> bool:
	var places: Array[String] = [folder(slot) + "/"]
	if slot == active():
		places.append("user://")
	var clean := true
	for at in places:
		for file in FILES:
			if FileAccess.file_exists(at.path_join(file)):
				clean = DirAccess.remove_absolute(at.path_join(file)) == OK and clean
	if slot == active():
		reload()
	return clean

# Drop everything held in memory and read the game in play from disk.
static func reload() -> void:
	var fresh: Node = (Campaign.get_script() as GDScript).new()
	for property in fresh.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			Campaign.set(property["name"], fresh.get(property["name"]))
	fresh.free()
	# The campaign checks what was spent against what side jobs paid.
	Jobs.load_saved()
	Campaign.load_campaign()
	Progress.load_saved()
	Inventory.loaded = false
	Inventory.session = {}
	Inventory.load_saved()
	Hideout.load_saved()
	SiteIntel.load_saved()
	Footage.load_saved()
	Reputation.load_saved()
	Checkpoint.clear()

# What a slot holds, in a line: {jobs, when} or nothing for an empty one.
static func summary(slot: int) -> Dictionary:
	if not has_game(slot):
		return {}
	var at := place(slot)
	var jobs := 0
	var config := ConfigFile.new()
	if config.load(at.path_join("campaign.cfg")) == OK:
		var reports: Variant = config.get_value("missions", "field_reports", {})
		if reports is Dictionary:
			jobs = reports.size()
		if str(config.get_value("missions", "unexpected_guest", "")) != "":
			jobs = maxi(jobs, 1)
	var latest := 0
	for file in FILES:
		if FileAccess.file_exists(at.path_join(file)):
			latest = maxi(latest, int(FileAccess.get_modified_time(at.path_join(file))))
	return {"jobs": jobs, "when": latest}

static func describe(slot: int) -> String:
	var found := summary(slot)
	if found.is_empty():
		return "SLOT %d  ·  empty" % slot
	var local: int = int(found["when"]) + int(Time.get_time_zone_from_system()["bias"]) * 60
	var date := Time.get_datetime_dict_from_unix_time(local)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var jobs: int = found["jobs"]
	return "SLOT %d  ·  %d job%s done  ·  %d %s %02d:%02d%s" % [slot, jobs, "" if jobs == 1 else "s",
		date["day"], months[date["month"] - 1], date["hour"], date["minute"], "  ·  current" if slot == active() else ""]
