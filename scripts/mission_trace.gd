extends RefCounted
# Where the agent went, and where he was when somebody had eyes on him. Kept
# for the screen at the end of the job; nothing in the game reads it back.

const SceneGroups = preload("res://scripts/scene_groups.gd")

const EVERY := 0.25
# A step shorter than this adds nothing to the line.
const STRIDE := 0.8
# How sure a man has to be before it counts as having noticed something.
const NOTICED := 0.35

var path := PackedVector2Array()
# {at, from, kind}: "spotted" or "noticed", the agent's spot and the watcher's.
var seen: Array = []
var taken := Vector2.INF
var clock := 0.0
var watchers: Dictionary = {}

static func flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)

func advance(delta: float, level: Node, player: Node3D) -> void:
	clock -= delta
	if clock > 0.0:
		return
	clock = EVERY
	var here := flat(player.global_position)
	if path.is_empty() or path[-1].distance_to(here) >= STRIDE:
		path.append(here)
	for member in SceneGroups.under(level, ["field_security", "civilians", "cctv"]):
		var watcher := member as Node3D
		var level_now := watching(watcher)
		var was := int(watchers.get(str(watcher.name), 0))
		watchers[str(watcher.name)] = level_now
		if level_now > was:
			seen.append({"at": here, "from": flat(watcher.global_position), "kind": "spotted" if level_now == 2 else "noticed"})

# 0 nothing, 1 something caught his eye, 2 he has seen the agent.
func watching(watcher: Node3D) -> int:
	if watcher.is_in_group("cctv"):
		return 2 if watcher.get("ever_triggered") == true and int(watcher.get("health")) > 0 else 0
	if int(watcher.get("health")) <= 0:
		return 0
	if watcher.is_in_group("civilians"):
		return 2 if int(watcher.get("mood")) == 2 else 0
	var state := int(watcher.get("state"))
	# A man alerted by a noise or a shout has not seen anybody yet.
	if (state == 2 or state == 5) and bool(watcher.call("sees_player")):
		return 2
	# Already counted as having seen him, and still after him.
	if int(watchers.get(str(watcher.name), 0)) == 2 and state != 0:
		return 2
	return 1 if state == 1 and float(watcher.get("suspicion")) >= NOTICED else 0

func mark_objective(at: Vector3) -> void:
	taken = flat(at)

func snapshot() -> Dictionary:
	return {"path": path.duplicate(), "seen": seen.duplicate(true), "taken": taken, "watchers": watchers.duplicate()}

func restore(kept: Dictionary) -> void:
	path = (kept["path"] as PackedVector2Array).duplicate()
	seen = (kept["seen"] as Array).duplicate(true)
	taken = kept["taken"]
	watchers = {}
