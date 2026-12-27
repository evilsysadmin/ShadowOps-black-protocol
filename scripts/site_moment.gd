extends Node3D
# Something that happens on a site at a set time, and again every few minutes,
# and takes men off their posts for as long as it lasts. On its own it is a
# shift change; toast.gd and delivery.gd build on it. The map says who goes
# where.

enum Phase { WAITING, GATHERING, SPEAKING }

# Close enough to their place to stop and turn.
const ARRIVED := 0.7
# The pace of a man with somewhere to be.
const HURRY := 1.9
# Seconds between one remark and the next while they stand about.
const CHATTER_EVERY := 4.5

# Set by the level: the map's block for it.
var plan: Dictionary = {}
var first := 75.0
var every := 170.0
var notice := 20.0
var length := 35.0
var phase: int = Phase.WAITING
var remaining := 75.0
# {node, spot, post}: guards, with the rounds they left.
var listeners: Array = []
var chatter_clock := 0.0
var chatter_turn := 0

func _ready() -> void:
	first = float(plan.get("first", first))
	every = float(plan.get("every", every))
	notice = float(plan.get("notice", notice))
	length = float(plan.get("length", length))
	remaining = first
	for entry in plan.get("guards", []):
		var guard := get_parent().get_node_or_null(str(entry[0]))
		if guard != null:
			listeners.append({"node": guard, "spot": Vector3(entry[1], 0.0, entry[2]), "post": []})

func _physics_process(delta: float) -> void:
	var player := get_parent().get_node_or_null("Agent")
	if player == null or not bool(player.get("controls_enabled")):
		return
	step(delta)

# Time-stepped, so a test can run the clock.
func step(delta: float) -> void:
	if not fit():
		if phase != Phase.WAITING:
			finish()
		return
	remaining -= delta
	match phase:
		Phase.WAITING:
			if remaining <= notice:
				call_them()
		Phase.GATHERING:
			lead()
			if remaining <= 0.0:
				phase = Phase.SPEAKING
				remaining = length
				begin()
		Phase.SPEAKING:
			lead()
			during(delta)
			if remaining <= 0.0:
				finish()

# Nothing of the sort goes on while the place is up in arms.
func fit() -> bool:
	var mission := get_parent().get_node_or_null("Mission")
	return mission == null or mission.get("alert_announced") != true or mission.get("stood_down") == true

func radio(line: String) -> void:
	var mission := get_parent().get_node_or_null("Mission")
	if mission != null and not line.is_empty():
		mission.call("show_radio", line)

func call_them() -> void:
	phase = Phase.GATHERING
	radio(str(plan.get("notice_line", "")))
	for listener in listeners:
		var guard: Node = listener["node"]
		listener["post"] = (guard.get("patrol_points") as Array).duplicate() if free_to_go(guard) else []
		if not (listener["post"] as Array).is_empty():
			guard.set("pause_time", 0.0)
			listener["pace"] = guard.get("walk_speed")
			guard.set("walk_speed", maxf(float(listener["pace"]), HURRY))

func begin() -> void:
	radio(str(plan.get("start_line", "")))
	chatter_clock = 1.0

# What the men say to each other while they are there.
func during(delta: float) -> void:
	var lines: Array = plan.get("chatter", [])
	if lines.is_empty():
		return
	chatter_clock -= delta
	if chatter_clock > 0.0:
		return
	chatter_clock = CHATTER_EVERY
	for i in listeners.size():
		var listener: Dictionary = listeners[(chatter_turn + i) % listeners.size()]
		if (listener["post"] as Array).is_empty():
			continue
		(listener["node"] as Node).call("say", str(lines[chatter_turn % lines.size()]), 2.8)
		break
	chatter_turn += 1

# Still on an ordinary round, with nothing on his mind.
func free_to_go(guard: Node) -> bool:
	return int(guard.get("health")) > 0 and int(guard.get("state")) == 0 and not bool(guard.get("ever_alerted"))

# Where they turn to once they are there.
func face_point() -> Vector3:
	var at: Array = plan.get("face", [0, 0])
	return Vector3(at[0], 0.0, at[1])

func lead() -> void:
	for listener in listeners:
		if (listener["post"] as Array).is_empty():
			continue
		var guard: Node3D = listener["node"]
		if not free_to_go(guard):
			send_back(listener)
			continue
		var goal: Vector3 = listener["spot"]
		var spot: Array[Vector3] = [goal, goal]
		guard.set("patrol_points", spot)
		# No dawdling on the way: he has somewhere to be.
		guard.set("walked", 0.0)
		guard.set("easy_time", 0.0)
		if Vector2(goal.x - guard.global_position.x, goal.z - guard.global_position.z).length() < ARRIVED:
			guard.call("face_toward", face_point())
			guard.set("pause_time", maxf(float(guard.get("pause_time")), 0.4))

func send_back(listener: Dictionary) -> void:
	var post: Array = listener["post"]
	if post.is_empty():
		return
	var spots: Array[Vector3] = []
	spots.assign(post)
	(listener["node"] as Node).set("walk_speed", listener["pace"])
	(listener["node"] as Node).set("patrol_points", spots)
	(listener["node"] as Node).set("waypoint", 0)
	listener["post"] = []

func finish() -> void:
	phase = Phase.WAITING
	remaining = every
	for listener in listeners:
		send_back(listener)
