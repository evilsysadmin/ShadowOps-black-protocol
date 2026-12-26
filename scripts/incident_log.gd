extends RefCounted
const SceneGroups = preload("res://scripts/scene_groups.gd")
# The opposition's side of the story: watches what their people and systems
# could actually have noticed and writes it up as a post-incident review.
# Presentation only; never changes rewards, saves or field reports.

const MAX_LINES := 8

var entries: Array[Dictionary] = []
var seen: Dictionary = {}
var guard_names: Dictionary = {}

func record(at: float, code: String, source: String, text: String) -> void:
	var key := code + "/" + source
	if seen.has(key):
		return
	seen[key] = true
	entries.append({"at": at, "code": code, "source": source, "text": text})

func has_code(code: String) -> bool:
	for entry in entries:
		if entry["code"] == code:
			return true
	return false

# Each event is logged once per source, however long the state lasts.
func observe(at: float, scene: Node) -> void:
	for member in SceneGroups.under(scene, ["field_security", "civilian_down", "civilians", "cctv"]):
		if member.is_in_group("field_security"):
			observe_guard(at, member)
		elif member.is_in_group("civilian_down"):
			record(at, "casualty", str(member.name), "%s: civilian down." % str(member.name))
		elif member.is_in_group("civilians") and int(member.get("mood")) == 2:
			record(at, "witness", str(member.name), "%s reports an armed individual." % str(member.name))
		elif member.is_in_group("cctv"):
			var camera := str(member.name).to_upper()
			if bool(member.get("ever_triggered")):
				record(at, "camera", camera, "%s: person detected in restricted zone." % camera)
			if int(member.get("health")) <= 0:
				record(at, "blind", camera, "%s feed lost. Ticket opened, priority LOW." % camera)

func observe_guard(at: float, guard: Node) -> void:
	var id := guard.get_instance_id()
	if not guard_names.has(id):
		guard_names[id] = "PATROL-%d" % (guard_names.size() + 1)
	var who: String = guard_names[id]
	var state := int(guard.get("state"))
	var health := int(guard.get("health"))
	var from_alert := bool(guard.get("search_from_alert"))
	if state == 1:
		record(at, "movement", who, "%s thinks something moved. Not escalated." % who)
	elif state == 2:
		record(at, "contact", who, "%s: visual contact with intruder." % who)
	elif state == 5:
		record(at, "cover", who, "%s takes cover and calls it in. Staying put until help arrives." % who)
	elif state == 3 and not from_alert:
		record(at, "noise", who, "%s investigates a noise. Probably the pipes." % who)
	elif state == 3 and seen.has("contact/" + who):
		record(at, "lost", who, "%s lost visual." % who)
	if health <= 0:
		record(at, "down", who, "%s has stopped answering the radio." % who)
		if guard.get("found") == true:
			record(at, "found", who, "%s found on the floor. Silence explained." % who)
	elif health < 3:
		record(at, "fire", who, "%s reports taking fire." % who)

func severity(failed: bool) -> String:
	if failed:
		return "SEV-2 · intruder stopped on site"
	if has_code("down"):
		return "SEV-1 · asset lost, officer down"
	if has_code("contact") or has_code("witness") or has_code("camera") or has_code("fire"):
		return "SEV-2 · asset lost, intruder seen"
	if not entries.is_empty():
		return "SEV-3 · unexplained activity"
	return "NO INCIDENT OPENED"

# [root cause, action item]; the first matching finding wins.
func findings(failed: bool) -> Array[String]:
	if failed:
		return ["Intruder met the patrol head on.", "None. Patrol requests a raise."]
	if has_code("witness"):
		return ["Front desk outperformed the patrol.", "Put reception on the on-call rota."]
	if has_code("camera"):
		return ["The camera worked as designed. Nobody expected that.", "Find out who tested it."]
	if has_code("down"):
		return ["Single officer, no backup, no check-in policy.", "Hire a second radio. And an officer."]
	if has_code("contact") or has_code("fire"):
		return ["Contact was made. Containment did not follow.", "Schedule a meeting about containment."]
	if has_code("blind"):
		return ["A dead camera was filed as low priority.", "Re-triage the ticket. Next sprint."]
	if not entries.is_empty():
		return ["Anomalies closed without follow-up.", "Stop blaming the pipes."]
	return ["Unknown. The logs show nothing at all.", "Inventory: assume someone borrowed it."]

static func stamp(seconds: float) -> String:
	var total := int(seconds)
	return "T+%02d:%02d" % [total / 60, total % 60]

func compose(operation: String, seconds: float, failed: bool) -> String:
	var lines: Array[String] = []
	lines.append("INTERCEPTED // POST-INCIDENT REVIEW")
	lines.append("%s · %s" % [operation, severity(failed)])
	lines.append("")
	var shown := entries.size()
	for i in range(entries.size()):
		# Keep the opening and the ending of a noisy run.
		if shown > MAX_LINES and i >= 3 and i < shown - (MAX_LINES - 3):
			if i == 3:
				lines.append("   … %d more entries" % (shown - MAX_LINES))
			continue
		lines.append("%s  %s" % [stamp(entries[i]["at"]), entries[i]["text"]])
	if failed:
		lines.append("%s  Intruder down. Closing ticket." % stamp(seconds))
	elif entries.is_empty():
		lines.append("--:--  Nothing to report.")
		lines.append("Next shift  Item missing from inventory.")
	else:
		lines.append("%s  Asset confirmed missing." % stamp(seconds))
	var found := findings(failed)
	lines.append("")
	lines.append("ROOT CAUSE: " + found[0])
	lines.append("ACTION ITEM: " + found[1])
	lines.append("This review is blameless. Management disagrees.")
	lines.append("")
	lines.append("[I] Close")
	return "\n".join(lines)
