extends RefCounted

# What the cameras kept of you. Every camera that gets a clear look at the agent
# records a clip. A job that ends with clips unwiped leaves them out in the world,
# and the people they belong to will come to look for whoever is on them. That is
# a reprisal: a job of its own to play, never a fine. Saved apart from the campaign.

const SAVE_PATH := "user://footage.cfg"
const TEMP_PATH := "user://footage.cfg.tmp"
# Enough of your face on tape and somebody comes to the door.
const DUE_AT := 3
# How much of the exposure bar a camera needs to see before it has a usable clip.
const CLIP_EXPOSURE := 0.55

static var out_there := 0          # clips of the agent still in the wrong hands
static var sources: Dictionary = {} # operation id -> clips left from that job
static var loaded := false

static func load_saved() -> void:
	loaded = true
	out_there = 0
	sources = {}
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	var stored: Variant = config.get_value("footage", "sources", {})
	if stored is Dictionary:
		for key in stored:
			var count := int(stored[key])
			if count > 0:
				sources[str(key)] = mini(count, 99)
	out_there = total()

static func ensure() -> void:
	if not loaded:
		load_saved()

static func total() -> int:
	var sum := 0
	for key in sources:
		sum += int(sources[key])
	return sum

static func pending() -> int:
	ensure()
	return total()

# A job's leftover clips go out into the world.
static func file(operation: String, clips: int) -> bool:
	ensure()
	if clips <= 0:
		return true
	var kept := sources.duplicate()
	sources[operation] = mini(99, int(sources.get(operation, 0)) + clips)
	out_there = total()
	if save():
		return true
	sources = kept
	out_there = total()
	return false

static func due() -> bool:
	return pending() >= DUE_AT

# Somebody who came looking is dealt with: what they had goes away with them.
static func clear() -> bool:
	ensure()
	var kept := sources.duplicate()
	sources = {}
	out_there = 0
	if save():
		return true
	sources = kept
	out_there = total()
	return false

static func save() -> bool:
	var config := ConfigFile.new()
	config.set_value("footage", "sources", sources.duplicate())
	if config.save(TEMP_PATH) != OK:
		return false
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	if dir.file_exists("footage.cfg"):
		dir.remove("footage.cfg")
	return dir.rename("footage.cfg.tmp", "footage.cfg") == OK
