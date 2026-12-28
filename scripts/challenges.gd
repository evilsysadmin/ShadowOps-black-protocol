extends RefCounted
# Ways of doing a job that are worth something on top of getting it done. Each
# pays experience once for that job, however often it is played again.

const Progress = preload("res://scripts/progress.gd")
const Jobs = preload("res://scripts/job_board.gd")

const XP := 40
# Seconds allowed to be quick. A man who has to be waited for takes longer.
const PAR := 300
const JOB_PAR := {"hit": 360, "tail": 480, "kidnap": 420}

static func par(operation: String) -> int:
	if Jobs.is_job(operation):
		return int(JOB_PAR.get(str(Jobs.offer(operation)["kind"]), PAR))
	return PAR

static func offered(operation: String) -> Array[Dictionary]:
	var list: Array[Dictionary] = [
		{"id": "standing", "name": "NOBODY DOWN", "tell": "leave every guard standing"},
		{"id": "swift", "name": "IN AND OUT", "tell": "done inside %d minutes" % (par(operation) / 60)},
		{"id": "thorough", "name": "THE LOT", "tell": "every optional objective"},
	]
	if Jobs.is_job(operation) and str(Jobs.offer(operation)["kind"]) == "hit":
		list.append({"id": "accident", "name": "BAD LUCK", "tell": "the mark has an accident"})
	return list

# facts: seconds, guard_down, extras_done, extras_total, accident.
static func met(id: String, operation: String, facts: Dictionary) -> bool:
	match id:
		"standing":
			return not bool(facts.get("guard_down", true))
		"swift":
			return int(facts.get("seconds", PAR * 10)) <= par(operation)
		"thorough":
			return int(facts.get("extras_total", 0)) > 0 and int(facts.get("extras_done", 0)) >= int(facts.get("extras_total", 0))
		"accident":
			return bool(facts.get("accident", false))
	return false

static func key(operation: String, id: String) -> String:
	return "%s!%s" % [operation, id]

static func claimed(operation: String, id: String) -> bool:
	Progress.ensure()
	return Progress.done.has(key(operation, id))

# Pays what was newly managed. Returns every challenge with how it went, and the
# experience it came to.
static func award(operation: String, facts: Dictionary) -> Dictionary:
	Progress.ensure()
	var results: Array[Dictionary] = []
	var gained := 0
	for entry in offered(operation):
		var managed := met(entry["id"], operation, facts)
		var fresh := managed and not claimed(operation, entry["id"])
		if fresh:
			Progress.done.append(key(operation, entry["id"]))
			gained += XP
		results.append({"name": entry["name"], "met": managed, "new": fresh})
	if gained > 0:
		Progress.xp += gained
		Progress.save()
	return {"results": results, "xp": gained}

# For the briefing, before anybody sets out.
static func briefing(operation: String) -> String:
	var parts: Array[String] = []
	for entry in offered(operation):
		parts.append(str(entry["tell"]) + (" (done)" if claimed(operation, entry["id"]) else ""))
	return "Challenges, +%d XP each: %s." % [XP, " · ".join(parts)]
