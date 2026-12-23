extends Node
# What guards do when nothing is happening: two who meet stop and talk, some stop
# for a smoke, now and then one relieves another and they swap rounds, and a door
# left open gets shut. Anything more urgent takes a man straight out of it.

const Guard = preload("res://scripts/guard.gd")
const Darkness = preload("res://scripts/darkness.gd")

const TICK := 0.2
const CHAT_REACH := 3.4
const CHAT_SECONDS := 9.0
const CHAT_REST := 75.0
const SMOKE_SECONDS := 11.0
# Seconds between one man's smokes, at random within these.
const SMOKE_EVERY := Vector2(35.0, 90.0)
const RELIEF_EVERY := Vector2(70.0, 120.0)
# A relief is only worth walking for between posts this far apart.
const RELIEF_GAP := Vector2(7.0, 35.0)
const RELIEF_PATIENCE := 45.0
const DOOR_SIGHT := 14.0
const DOOR_NEAR := 4.0
const DOOR_DARK := 6.0
# Open this long before anyone minds: he may be only passing through.
const DOOR_AFTER := 2.5
const DOOR_PATIENCE := 30.0

const CHATS := [
	["Any coffee left?", "You drank it.", "I had one cup."],
	["Long night.", "They're all long.", "This one's longer."],
	["Boss in yet?", "Upstairs. In a mood.", "Keep walking, then."],
	["You catch the match?", "Don't tell me.", "You won't like it."],
	["My feet are killing me.", "Get better boots.", "On this pay?"],
	["Hear anything about Friday?", "Only that it's off.", "Again?"],
]

var doors: Node3D
var rng := RandomNumberGenerator.new()
var tasks: Array[Dictionary] = []
# By guard instance id: seconds before he does it again.
var chat_rest := {}
var smoke_wait := {}
var relief_wait := 0.0
var door_open_for := {}
var clock := 0.0

func _ready() -> void:
	rng.seed = 20
	relief_wait = rng.randf_range(RELIEF_EVERY.x, RELIEF_EVERY.y)

func _physics_process(delta: float) -> void:
	clock += delta
	if clock >= TICK:
		step(clock)
		clock = 0.0

func step(elapsed: float) -> void:
	for id in chat_rest:
		chat_rest[id] = float(chat_rest[id]) - elapsed
	for task in tasks.duplicate():
		advance(task, elapsed)
	var free: Array = get_tree().get_nodes_in_group("field_security").filter(func(guard): return guard.call("idle_for_routine") and not busy(guard) and not guard.has_meta("escort"))
	watch_doors(free, elapsed)
	start_chats(free)
	start_smokes(free, elapsed)
	start_relief(free, elapsed)

func busy(guard: Node) -> bool:
	return tasks.any(func(task): return task["guards"].has(guard))

func task_of(guard: Node) -> String:
	for task in tasks:
		if task["guards"].has(guard):
			return str(task["kind"])
	return ""

static func flat_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func clear_between(from: Node3D, at: Vector3, others: Array = []) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from.global_position + Vector3(0, 1.55, 0), at)
	var skip: Array[RID] = [(from as CollisionObject3D).get_rid()]
	for other: CollisionObject3D in others:
		skip.append(other.get_rid())
	query.exclude = skip
	return from.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func finish(task: Dictionary) -> void:
	tasks.erase(task)
	for guard in task["guards"]:
		if is_instance_valid(guard):
			guard.call("end_routine")

# A man who is no longer at ease has dropped it. One sent to look into a locked
# door is searching, which is the point, so only a real alarm stops that.
func dropped(task: Dictionary) -> bool:
	for guard in task["guards"]:
		if not is_instance_valid(guard):
			return true
		if task.get("searching", false):
			if int(guard.get("health")) <= 0 or int(guard.get("state")) in [Guard.GuardState.ALERT, Guard.GuardState.COVER]:
				return true
		elif not guard.call("at_ease"):
			return true
	return false

func advance(task: Dictionary, elapsed: float) -> void:
	if dropped(task):
		finish(task)
		return
	task["time"] = float(task["time"]) + elapsed
	match str(task["kind"]):
		"chat":
			var lines: Array = task["lines"]
			var said := int(task["said"])
			if said < lines.size() and float(task["time"]) >= 0.3 + 2.8 * said:
				task["guards"][said % 2].call("say", lines[said], 2.6)
				task["said"] = said + 1
			if float(task["time"]) >= CHAT_SECONDS:
				finish(task)
		"smoke":
			if float(task["time"]) >= SMOKE_SECONDS:
				finish(task)
		"relief":
			advance_relief(task)
		"door":
			advance_door(task)

func start_chats(free: Array) -> void:
	for i in free.size():
		var one: Node3D = free[i]
		if busy(one) or float(chat_rest.get(one.get_instance_id(), 0.0)) > 0.0:
			continue
		for j in range(i + 1, free.size()):
			var other: Node3D = free[j]
			if busy(other) or float(chat_rest.get(other.get_instance_id(), 0.0)) > 0.0:
				continue
			if flat_gap(one.global_position, other.global_position) > CHAT_REACH or not clear_between(one, other.global_position + Vector3(0, 1.55, 0), [other]):
				continue
			begin_chat(one, other, CHATS[rng.randi() % CHATS.size()])
			break

func begin_chat(one: Node3D, other: Node3D, lines: Array) -> void:
	chat_rest[one.get_instance_id()] = CHAT_REST
	chat_rest[other.get_instance_id()] = CHAT_REST
	one.call("stand_easy", CHAT_SECONDS, other.global_position)
	other.call("stand_easy", CHAT_SECONDS, one.global_position)
	tasks.append({"kind": "chat", "guards": [one, other], "time": 0.0, "said": 0, "lines": lines})

# About one in three smokes.
static func smokes(guard_name: String) -> bool:
	return (absi(guard_name.hash()) / 11) % 3 == 0

func start_smokes(free: Array, elapsed: float) -> void:
	for guard: Node3D in free:
		if busy(guard) or not smokes(String(guard.name)) or guard.get("torch").lit:
			continue
		var id := guard.get_instance_id()
		if not smoke_wait.has(id):
			smoke_wait[id] = rng.randf_range(SMOKE_EVERY.x * 0.3, SMOKE_EVERY.y)
		smoke_wait[id] = float(smoke_wait[id]) - elapsed
		if float(smoke_wait[id]) <= 0.0:
			begin_smoke(guard)

func begin_smoke(guard: Node3D) -> void:
	smoke_wait[guard.get_instance_id()] = rng.randf_range(SMOKE_EVERY.x, SMOKE_EVERY.y)
	guard.call("stand_easy", SMOKE_SECONDS, Vector3.INF)
	guard.call("light_up")
	tasks.append({"kind": "smoke", "guards": [guard], "time": 0.0})

func start_relief(free: Array, elapsed: float) -> void:
	relief_wait -= elapsed
	if relief_wait > 0.0:
		return
	var walkers := free.filter(func(guard): return not busy(guard) and (guard.get("patrol_points") as Array).size() >= 2)
	if walkers.is_empty():
		return
	var first: Node3D = walkers[rng.randi() % walkers.size()]
	var others := walkers.filter(func(guard):
		var gap := flat_gap(first.global_position, guard.global_position)
		return guard != first and gap >= RELIEF_GAP.x and gap <= RELIEF_GAP.y and absf(first.global_position.y - guard.global_position.y) < 1.0)
	if others.is_empty():
		relief_wait = 10.0
		return
	relief_wait = rng.randf_range(RELIEF_EVERY.x, RELIEF_EVERY.y)
	begin_relief(first, others[rng.randi() % others.size()])

# "first" walks over to take "other" off his round.
func begin_relief(first: Node3D, other: Node3D) -> void:
	first.call("go_on_errand", other.global_position)
	tasks.append({"kind": "relief", "guards": [first, other], "time": 0.0, "met": -1.0})

func advance_relief(task: Dictionary) -> void:
	var first: Node3D = task["guards"][0]
	var other: Node3D = task["guards"][1]
	if float(task["met"]) < 0.0:
		if flat_gap(first.global_position, other.global_position) <= 2.2 and clear_between(first, other.global_position + Vector3(0, 1.55, 0), [other]):
			task["met"] = task["time"]
			first.call("stand_easy", 6.0, other.global_position)
			other.call("stand_easy", 6.0, first.global_position)
			first.call("say", "Your break. I've got this round.", 2.6)
		elif float(task["time"]) > RELIEF_PATIENCE:
			finish(task)
		else:
			first.call("go_on_errand", other.global_position)
		return
	var since := float(task["time"]) - float(task["met"])
	if since >= 2.8 and not task.get("answered", false):
		task["answered"] = true
		other.call("say", "About time. All yours.", 2.6)
	if since >= 5.5:
		swap_rounds(first, other)
		finish(task)

static func swap_rounds(one: Node, other: Node) -> void:
	var round_one: Array[Vector3] = one.get("patrol_points")
	var at_one: int = one.get("waypoint")
	one.set("patrol_points", other.get("patrol_points"))
	one.set("waypoint", other.get("waypoint"))
	other.set("patrol_points", round_one)
	other.set("waypoint", at_one)

# A door the agent left standing open, seen by somebody with nothing better to do.
func watch_doors(free: Array, elapsed: float) -> void:
	if not is_instance_valid(doors):
		return
	var list: Array = doors.get("doors")
	for i in list.size():
		var door: Dictionary = list[i]
		if not door["by_player"] or float(door["open"]) < 0.5:
			door_open_for.erase(i)
			continue
		door_open_for[i] = float(door_open_for.get(i, 0.0)) + elapsed
		if float(door_open_for[i]) < DOOR_AFTER or tasks.any(func(task): return task["kind"] == "door" and task["door"] == i):
			continue
		var at: Vector3 = door["at"]
		var best: Node3D = null
		for guard: Node3D in free:
			if not busy(guard) and sees_door(guard, at) and (best == null or flat_gap(guard.global_position, at) < flat_gap(best.global_position, at)):
				best = guard
		if best != null:
			begin_door(best, i)

func sees_door(guard: Node3D, at: Vector3) -> bool:
	var to := at - guard.global_position
	if absf(to.y) > 1.5:
		return false
	to.y = 0.0
	var away := to.length()
	if away > DOOR_SIGHT or (away > DOOR_DARK and Darkness.covers(guard.get_parent(), at)):
		return false
	if away > DOOR_NEAR and (guard.get("facing") as Vector3).dot(to / away) < 0.5:
		return false
	var eye := guard.global_position + Vector3(0, 1.55, 0)
	return clear_between(guard, (at + Vector3(0, 1.4, 0)).move_toward(eye, 0.4))

func begin_door(guard: Node3D, index: int) -> void:
	var door: Dictionary = (doors.get("doors") as Array)[index]
	var at: Vector3 = door["at"]
	var side := guard.global_position - at
	side.y = 0.0
	var post := at + side.normalized() * 1.2
	post.y = guard.global_position.y
	var locked: bool = door.get("was_locked", false)
	if locked:
		# That one is never left like that: he goes over with his torch and looks about.
		guard.call("check_lamp", post, "door_locked")
	else:
		guard.call("speak", "door")
		guard.call("go_on_errand", post)
	tasks.append({"kind": "door", "guards": [guard], "time": 0.0, "door": index, "searching": locked})

func advance_door(task: Dictionary) -> void:
	var guard: Node3D = task["guards"][0]
	var door: Dictionary = (doors.get("doors") as Array)[task["door"]]
	if not door["by_player"]:
		finish(task)
		return
	if flat_gap(guard.global_position, door["at"]) <= 1.8:
		door["by_player"] = false
		if door.get("was_locked", false):
			door["locked"] = true
			doors.call("paint_plate", door)
		else:
			guard.call("stand_easy", 1.5, door["at"])
		tasks.erase(task)
	elif float(task["time"]) > DOOR_PATIENCE:
		finish(task)
