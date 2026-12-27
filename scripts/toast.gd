extends Node3D
# The ambassador's toast. At a set hour, and again every few minutes, the guests
# gather and part of the security comes to stand and listen: for as long as he
# talks, their posts are empty.

enum Phase { WAITING, GATHERING, SPEAKING }

# Seconds before the first toast, between one and the next, of notice given and
# of speech.
const FIRST := 80.0
const EVERY := 150.0
const NOTICE := 20.0
const LENGTH := 35.0
# Close enough to their place to stop and turn to him.
const ARRIVED := 0.7
const LINES := ["Friends of Varesia...", "...a small country with a long memory.", "To those who came, and those who were paid to.",
	"I am told I speak too long.", "Charge your glasses."]
const LAST_LINE := "TO VARESIA!"

# Set by the level: the map's "toast" block.
var plan: Dictionary = {}
var phase: int = Phase.WAITING
var remaining := FIRST
# {node, spot, post}: guards, with the rounds they left.
var listeners: Array = []
# Guests who cross the room for it, and everyone who turns to listen.
var movers: Array = []
var audience: Array = []
var speaker: Node3D

func _ready() -> void:
	var level := get_parent()
	speaker = level.get_node_or_null(str(plan.get("speaker", ""))) as Node3D
	for entry in plan.get("guards", []):
		var guard := level.get_node_or_null(str(entry[0]))
		if guard != null:
			listeners.append({"node": guard, "spot": Vector3(entry[1], 0.0, entry[2]), "post": []})
	for entry in plan.get("movers", []):
		var guest := level.get_node_or_null(str(entry[0]))
		if guest != null:
			movers.append({"node": guest, "spot": Vector3(entry[1], 0.0, entry[2]), "stroll": []})
			audience.append(guest)
	for member in level.get_children():
		if member != speaker and member.has_method("wander") and not audience.has(member) and speaker != null \
				and (member as Node3D).position.distance_to(speaker.position) <= float(plan.get("room", 9.0)):
			audience.append(member)

func _physics_process(delta: float) -> void:
	var player := get_parent().get_node_or_null("Agent")
	if player == null or not bool(player.get("controls_enabled")):
		return
	step(delta)

# Time-stepped, so a test can run the clock.
func step(delta: float) -> void:
	if not speaker_fit():
		if phase != Phase.WAITING:
			finish()
		return
	remaining -= delta
	match phase:
		Phase.WAITING:
			if remaining <= NOTICE:
				call_them()
		Phase.GATHERING:
			lead()
			if remaining <= 0.0:
				phase = Phase.SPEAKING
				remaining = LENGTH
				radio("AGENT / He has started. Their eyes are on him.")
		Phase.SPEAKING:
			lead()
			var line := int((LENGTH - remaining) / LENGTH * LINES.size())
			say(speaker, LAST_LINE if remaining <= 3.0 else LINES[clampi(line, 0, LINES.size() - 1)])
			if remaining <= 0.0:
				finish()

# Nobody toasts from the floor, or through a panic.
func speaker_fit() -> bool:
	if speaker == null or int(speaker.get("health")) <= 0 or int(speaker.get("mood")) != 0:
		return false
	var mission := get_parent().get_node_or_null("Mission")
	return mission == null or mission.get("alert_announced") != true or mission.get("stood_down") == true

func radio(line: String) -> void:
	var mission := get_parent().get_node_or_null("Mission")
	if mission != null:
		mission.call("show_radio", line)

func say(who: Node, line: String) -> void:
	var bubble := who.get("speech") as Label3D
	if bubble != null:
		bubble.text = line

func call_them() -> void:
	phase = Phase.GATHERING
	radio("AGENT / Glasses are filling. The ambassador toasts in %d seconds, and security likes to listen." % int(NOTICE))
	for listener in listeners:
		var guard: Node = listener["node"]
		listener["post"] = (guard.get("patrol_points") as Array).duplicate() if free_to_go(guard) else []
	for mover in movers:
		var guest: Node = mover["node"]
		if int(guest.get("mood")) != 0 or int(guest.get("health")) <= 0:
			continue
		mover["stroll"] = (guest.get("stroll") as Array).duplicate()
		var spot: Array[Vector3] = [mover["spot"]]
		guest.set("stroll", spot)
		guest.set("stroll_next", 0)
		(guest.get("stroll_path") as Array).clear()
		guest.set("linger", 0.0)

# Still on an ordinary round, with nothing on his mind.
func free_to_go(guard: Node) -> bool:
	return int(guard.get("health")) > 0 and int(guard.get("state")) == 0 and not bool(guard.get("ever_alerted"))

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
		if Vector2(goal.x - guard.global_position.x, goal.z - guard.global_position.z).length() < ARRIVED:
			guard.call("face_toward", speaker.global_position)
			guard.set("pause_time", maxf(float(guard.get("pause_time")), 0.4))
	for guest in audience:
		if int(guest.get("mood")) != 0 or int(guest.get("health")) <= 0:
			continue
		var to: Vector3 = speaker.global_position - (guest as Node3D).global_position
		guest.set("home_yaw", atan2(-to.x, -to.z))

func send_back(listener: Dictionary) -> void:
	var post: Array = listener["post"]
	if post.is_empty():
		return
	var spots: Array[Vector3] = []
	spots.assign(post)
	(listener["node"] as Node).set("patrol_points", spots)
	(listener["node"] as Node).set("waypoint", 0)
	listener["post"] = []

# Back to their rounds. Guests who came in stay: it is a party.
func finish() -> void:
	phase = Phase.WAITING
	remaining = EVERY
	for listener in listeners:
		send_back(listener)
	for mover in movers:
		var old: Array = mover["stroll"]
		if not old.is_empty():
			var back: Array[Vector3] = []
			back.assign(old)
			(mover["node"] as Node).set("stroll", back)
			(mover["node"] as Node).set("stroll_next", 0)
			((mover["node"] as Node).get("stroll_path") as Array).clear()
			mover["stroll"] = []
