extends "res://scripts/site_moment.gd"
# The ambassador's toast. At a set hour, and again every few minutes, the guests
# gather and part of the security comes to stand and listen: for as long as he
# talks, their posts are empty.

# Seconds before the first toast, between one and the next, of notice given and
# of speech.
const FIRST := 80.0
const EVERY := 150.0
const NOTICE := 20.0
const LENGTH := 35.0
const LINES := ["Friends of Varesia...", "...a small country with a long memory.", "To those who came, and those who were paid to.",
	"I am told I speak too long.", "Charge your glasses."]
const LAST_LINE := "TO VARESIA!"

# Guests who cross the room for it, and everyone who turns to listen.
var movers: Array = []
var audience: Array = []
var speaker: Node3D

func _ready() -> void:
	first = FIRST
	every = EVERY
	notice = NOTICE
	length = LENGTH
	super._ready()
	var level := get_parent()
	speaker = level.get_node_or_null(str(plan.get("speaker", ""))) as Node3D
	for entry in plan.get("movers", []):
		var guest := level.get_node_or_null(str(entry[0]))
		if guest != null:
			movers.append({"node": guest, "spot": Vector3(entry[1], 0.0, entry[2]), "stroll": []})
			audience.append(guest)
	for member in level.get_children():
		if member != speaker and member.has_method("wander") and not audience.has(member) and speaker != null \
				and (member as Node3D).position.distance_to(speaker.position) <= float(plan.get("room", 9.0)):
			audience.append(member)

# Nobody toasts from the floor, or through a panic.
func fit() -> bool:
	if speaker == null or int(speaker.get("health")) <= 0 or int(speaker.get("mood")) != 0:
		return false
	return super.fit()

func say(who: Node, line: String) -> void:
	var bubble := who.get("speech") as Label3D
	if bubble != null:
		bubble.text = line

func call_them() -> void:
	super.call_them()
	radio("AGENT / Glasses are filling. The ambassador toasts in %d seconds, and security likes to listen." % int(NOTICE))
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

func begin() -> void:
	radio("AGENT / He has started. Their eyes are on him.")

func during(_delta: float) -> void:
	var line := int((LENGTH - remaining) / LENGTH * LINES.size())
	say(speaker, LAST_LINE if remaining <= 3.0 else LINES[clampi(line, 0, LINES.size() - 1)])

func face_point() -> Vector3:
	return speaker.global_position

func lead() -> void:
	super.lead()
	for guest in audience:
		if int(guest.get("mood")) != 0 or int(guest.get("health")) <= 0:
			continue
		var to: Vector3 = speaker.global_position - (guest as Node3D).global_position
		guest.set("home_yaw", atan2(-to.x, -to.z))

# Back to their rounds. Guests who came in stay: it is a party.
func finish() -> void:
	super.finish()
	for mover in movers:
		var old: Array = mover["stroll"]
		if not old.is_empty():
			var back: Array[Vector3] = []
			back.assign(old)
			(mover["node"] as Node).set("stroll", back)
			(mover["node"] as Node).set("stroll_next", 0)
			((mover["node"] as Node).get("stroll_path") as Array).clear()
			mover["stroll"] = []
