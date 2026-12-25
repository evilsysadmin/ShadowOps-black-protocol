extends RefCounted
# Sets a site up for the side job being deployed: what the objective is and,
# when the job is a man, puts him and his bodyguard in the place.

const Jobs = preload("res://scripts/job_board.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const ContractTarget = preload("res://scripts/contract_target.gd")
const Accidents = preload("res://scripts/accidents.gd")
const LOOK := Color(0.56, 0.58, 0.62)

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
	if job["kind"] != "hit":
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
	target.set("uniform", LOOK)
	target.set("trousers", LOOK.darkened(0.2))
	target.set("look", "collector")
	target.set("greeting", "")
	target.set("routine", routine)
	target.set("car", job["car"])
	target.set("escort", escort)
	level.add_child(target)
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
