extends RefCounted
# Where the player is, kept on disk: closing or reloading the tab must not cost
# him the job he is in the middle of. It is one of a game's files, so each slot
# has its own and a practice run leaves it as it found it.

const FILE := "session.cfg"

# A job under way: its scene, what was picked to get there and, once there is
# anything worth keeping, a snapshot of it.
static func keep_mission(scene: String, operation: String, route: String, snapshot: Dictionary) -> bool:
	var config := ConfigFile.new()
	config.set_value("session", "scene", scene)
	config.set_value("session", "operation", operation)
	config.set_value("session", "route", route)
	config.set_value("session", "snapshot", snapshot)
	return config.save("user://" + FILE) == OK

static func at_safehouse() -> bool:
	return keep_mission("", "", "", {})

# Nothing at all when this game has never been anywhere.
static func read(folder := "user://") -> Dictionary:
	var config := ConfigFile.new()
	if not FileAccess.file_exists(folder.path_join(FILE)) or config.load(folder.path_join(FILE)) != OK:
		return {}
	var scene: Variant = config.get_value("session", "scene", "")
	var operation: Variant = config.get_value("session", "operation", "")
	var route: Variant = config.get_value("session", "route", "")
	var snapshot: Variant = config.get_value("session", "snapshot", {})
	if not (scene is String and operation is String and route is String and snapshot is Dictionary):
		return {}
	# A job that no longer exists leaves him at the safehouse.
	if scene != "" and not ResourceLoader.exists(scene, "PackedScene"):
		scene = ""
	if not snapshot.is_empty() and snapshot.get("scene") != scene:
		snapshot = {}
	return {"scene": scene, "operation": operation, "route": route, "snapshot": snapshot}

static func in_mission(folder := "user://") -> bool:
	return str(read(folder).get("scene", "")) != ""
