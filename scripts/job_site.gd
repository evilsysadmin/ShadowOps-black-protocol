extends RefCounted
# Sets a site up for the side job being deployed: what the objective is and,
# when the job is a man, puts him and his bodyguard in the place.

const Jobs = preload("res://scripts/job_board.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const ContractTarget = preload("res://scripts/contract_target.gd")
const Accidents = preload("res://scripts/accidents.gd")
const BreakableLamps = preload("res://scripts/breakable_lamps.gd")
# Extra men stand no nearer the way in than this, nor on top of the work.
const CLEAR_OF_ENTRY := 30.0
const CLEAR_OF_WORK := 8.0
const EXTRA_MEN := 3
# Seven minutes, when he is not staying.
const SHORT_STAY := 420.0
const Surveillance = preload("res://scripts/surveillance.gd")

static func dress(level: Node) -> void:
	var operation: String = Campaign.selected_operation
	if not Jobs.is_job(operation):
		return
	level.set("job_id", operation)
	level.set("objective_at", Jobs.offer(operation)["at"])

static func populate(level: Node) -> void:
	var operation: String = level.get("job_id")
	if not Jobs.is_job(operation):
		return
	var job := Jobs.offer(operation)
	if (job["conditions"] as Array).has("blackout"):
		black_out(level)
	if (job["conditions"] as Array).has("extra"):
		reinforce(level, job)
	if job["kind"] not in Jobs.MARK_KINDS:
		return
	var routine: Array = job["routine"]
	var mishaps: Dictionary = job["mishaps"]
	# He starts just past his drink, so there is time to get to the glass first.
	var first := (int(mishaps["drink"]) + 1) % routine.size()
	var post: Vector3 = routine[first]["guard_at"]
	# A better class of mark keeps a better man.
	var seasoned := int(job["tier"]) > 0
	var escort := LevelMap.guard({"name": "GuardEscort", "kind": "heavy" if seasoned else "patrol", "rank": "veteran" if seasoned else "regular",
		"at": [post.x, post.y, post.z], "patrol": [[post.x, post.z]]})
	escort.set_meta("escort", true)
	level.add_child(escort)
	var target := StaticBody3D.new()
	target.name = "Mark"
	target.set_script(ContractTarget)
	target.position = routine[first]["at"]
	target.set("stop", first)
	var dress_of: Array = job["look"]
	target.set("uniform", dress_of[1])
	target.set("trousers", (dress_of[1] as Color).darkened(0.35))
	target.set("look", dress_of[0])
	target.set("persona", job["mark"])
	target.set("greeting", "")
	target.set("routine", routine)
	target.set("car", job["car"])
	target.set("escort", escort)
	if (job["conditions"] as Array).has("short"):
		target.set("stays", SHORT_STAY)
	level.add_child(target)
	if job["kind"] == "tail":
		var camera := Surveillance.new()
		camera.mark = target
		level.add_child(camera)
		return
	if job["kind"] == "kidnap":
		return
	var rigs := Accidents.new()
	rigs.mark = target
	rigs.drink_stop = int(mishaps["drink"])
	var drink: Dictionary = routine[rigs.drink_stop]
	var ahead: Vector3 = drink["face"] - drink["at"]
	rigs.glass_at = drink["at"] + Vector3(ahead.x, 0.0, ahead.z).normalized() * 0.75
	rigs.under = routine[int(mishaps["load"])]["at"]
	rigs.winch_at = Vector3(mishaps["winch"][0], 0.05, mishaps["winch"][1])
	rigs.chandelier = bool(mishaps["chandelier"])
	rigs.glass_at.y = 0.05
	level.add_child(rigs)

# Every other bulb on the site is dead before anyone arrives.
static func black_out(level: Node3D) -> void:
	var lamps: Array = level.get_meta("lamps", [])
	for index in range(0, lamps.size(), 2):
		BreakableLamps.put_out(level, lamps[index])

# The men nearest the work, on stops of the round that nobody is using tonight.
static func reinforce(level: Node3D, job: Dictionary) -> void:
	var entry := (level.get_node("Agent") as Node3D).position
	var work: Vector3 = job["at"]
	var taken: Array = []
	for stop in job.get("routine", []):
		taken.append(stop["at"])
	var free: Array = []
	for stop in Jobs.STOPS[job["site"]]:
		var at := Vector3(stop[0][0], 0.05, stop[0][1])
		if stop[2] != null and at.distance_to(entry) > CLEAR_OF_ENTRY and at.distance_to(work) > CLEAR_OF_WORK and not taken.has(at):
			free.append(stop)
	free.sort_custom(func(a, b): return work.distance_to(Vector3(a[0][0], 0.05, a[0][1])) < work.distance_to(Vector3(b[0][0], 0.05, b[0][1])))
	for index in mini(EXTRA_MEN, free.size()):
		var stop: Array = free[index]
		var heavy := index == 0 and int(job["tier"]) > 1
		level.add_child(LevelMap.guard({"name": "GuardExtra%d" % index, "kind": "heavy" if heavy else "patrol", "rank": "veteran" if heavy else "regular",
			"at": [stop[0][0], 0.05, stop[0][1]], "patrol": [[stop[0][0], stop[0][1]], [stop[2][0], stop[2][1]]]}))
