extends RefCounted
# Control expects to hear from every man on the floor. A guard put down stops
# answering: somebody is sent to the spot, and with nobody left to send, a car
# is. A negotiator can answer for him, once.

const Progress = preload("res://scripts/progress.gd")

const FIRST := 30.0
const AGAIN := 75.0
const WAIT := 8.0
const RETRY := 10.0

# Instance id -> what Control knows of a man who is down.
var men := {}
var calling := 0
var left := 0.0

static func covers_for_him() -> bool:
	return Progress.has("negotiator")

func advance(delta: float, mission: Node) -> void:
	var quiet := site_is_quiet(mission)
	for guard in mission.call("security_roster"):
		var id: int = guard.get_instance_id()
		if int(guard.get("health")) <= 0 and not men.has(id):
			# Somebody else's officers are not on this radio.
			men[id] = {"guard": guard, "at": (guard as Node3D).global_position, "in": FIRST, "answered": false, "done": guard.has_meta("reinforcement")}
	if not quiet:
		# Everybody is already up and looking: Control has other things to ask.
		calling = 0
		return
	if calling != 0:
		left -= delta
		if left <= 0.0:
			var man: Dictionary = men[calling]
			calling = 0
			send_somebody(man, mission)
		return
	for id in men:
		var man: Dictionary = men[id]
		if man["done"] or not is_instance_valid(man["guard"]):
			continue
		if bool(man["guard"].get("found")):
			man["done"] = true
			continue
		man["in"] = float(man["in"]) - delta
		if float(man["in"]) <= 0.0:
			calling = id
			left = WAIT
			mission.call("show_radio", "CONTROL / %s, check in." % who(mission, id))
			mission.get("player").call("play_cue", "squelch")
			return

func site_is_quiet(mission: Node) -> bool:
	var alarm: Variant = mission.get("alarm")
	if is_instance_valid(alarm) and bool(alarm.get("ringing")):
		return false
	for guard in mission.call("security_roster"):
		if int(guard.get("health")) > 0 and guard.get("surrendered") != true and int(guard.get("state")) in [2, 5]:
			return false
	return true

func who(mission: Node, id: int) -> String:
	return str(mission.get("guard_net").get("names").get(id, "Patrol"))

func answerable() -> bool:
	if calling == 0 or not covers_for_him() or not men.has(calling):
		return false
	var man: Dictionary = men[calling]
	return not man["answered"] and is_instance_valid(man["guard"]) and not bool(man["guard"].get("radio_broken"))

func answer(mission: Node) -> bool:
	if not answerable():
		return false
	var man: Dictionary = men[calling]
	man["answered"] = true
	man["in"] = AGAIN
	calling = 0
	mission.call("show_radio", "AGENT / \"All quiet. Battery's dying.\"  CONTROL / Copy. Change it.")
	mission.get("player").call("play_cue", "squelch")
	return true

# Nobody answered: the nearest free man goes to where he was.
func send_somebody(man: Dictionary, mission: Node) -> void:
	var at: Vector3 = man["at"]
	var nearest: Node3D = null
	var standing := 0
	for guard in mission.call("security_roster"):
		if int(guard.get("health")) <= 0 or bool(guard.get("disarmed")):
			continue
		standing += 1
		if not bool(guard.call("can_check_lamp")):
			continue
		if nearest == null or (guard as Node3D).global_position.distance_squared_to(at) < nearest.global_position.distance_squared_to(at):
			nearest = guard
	if nearest != null:
		man["done"] = true
		mission.call("show_radio", "CONTROL / No answer. Somebody go and look.")
		nearest.call("check_lamp", at, "Checking on him.")
	elif standing > 0:
		man["in"] = RETRY
	else:
		for other in men.values():
			other["done"] = true
		mission.call("raise_external_alarm", at, "CONTROL / Nobody on the floor is answering. Sending a car.")
