extends RefCounted
# No two runs the same: who carries each key, where each man starts his round and
# which way he walks it, and how hard the security terminals are tonight. A key
# only ever moves to a man the level's file names for it ("alts"), and those are
# men who can be reached with every door still locked, so nothing shuts a job.
# A key the handler says who carries has no alts, and stays where the radio puts it.
# A checkpoint keeps the run it was taken in.

const Operations = preload("res://scripts/operation_catalog.gd")
const LevelMap = preload("res://scripts/level_map.gd")

# Tests pin the layout the files describe.
static var enabled := true
# The run in play; 0 is the file's own layout.
static var current := 0

# A man is not moved to start any closer to the agent than this, unless his post already was.
const CLEAR := 18.0
const HARDEN_CHANCE := 0.34
const TOP_LEVEL := 3

static func draw() -> int:
	return randi_range(1, 0x7ffffff) if enabled else 0

static func dice(seed_value: int, salt: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%s" % [seed_value, salt])
	return rng

static func apply(mission: Node, seed_value: int) -> void:
	current = seed_value
	var operation := str(mission.get("operation_id"))
	# The first night teaches the game: it stays as written.
	if seed_value == 0 or operation == Operations.NIGHT_VISIT or bool(mission.get("favour_assignment")):
		return
	var roster := {}
	for member in mission.call("security_roster"):
		roster[str(member.name)] = member
	move_keys(roster, LevelMap.read(Operations.map_for(operation)).get("guards", []), seed_value)
	var player: Node3D = mission.get("player")
	for member in roster.values():
		move_round(member, player.global_position, seed_value)
	var side: Node = mission.get("side")
	if is_instance_valid(side):
		harden(side.get("jobs"), seed_value)
		side.call("refresh")

# Each key stays with its man or goes to one of the others named for it.
static func move_keys(roster: Dictionary, entries: Array, seed_value: int) -> void:
	for entry in entries:
		var holder: Node = roster.get(str(entry.get("name", "")))
		if holder == null:
			continue
		for key in entry.get("keys", []):
			var takers: Array = [holder]
			for other in key.get("alts", []):
				var man: Node = roster.get(str(other))
				if man != null and (man.get_meta("keys", []) as Array).is_empty():
					takers.append(man)
			var taker: Node = takers[dice(seed_value, str(entry["name"]) + str(key["id"])).randi_range(0, takers.size() - 1)]
			if taker == holder:
				continue
			var kept: Array = (holder.get_meta("keys", []) as Array).filter(func(one): return str(one["id"]) != str(key["id"]))
			holder.set_meta("keys", kept)
			taker.set_meta("keys", (taker.get_meta("keys", []) as Array) + [key])

static func move_round(member: Node, agent_at: Vector3, seed_value: int) -> void:
	var points: Variant = member.get("patrol_points")
	if points == null or (points as Array).size() < 2 or member.get("scene_post") != Vector3.INF:
		return
	var man := member as CharacterBody3D
	var rng := dice(seed_value, str(man.name))
	var round_points: Array[Vector3] = []
	round_points.assign(points)
	if rng.randi_range(0, 1) == 1:
		round_points.reverse()
	var start := rng.randi_range(0, round_points.size() - 1)
	var from := Vector3(round_points[start].x, man.global_position.y, round_points[start].z)
	var next := (start + 1) % round_points.size()
	if from.distance_to(agent_at) < minf(CLEAR, man.global_position.distance_to(agent_at)):
		return
	man.set("patrol_points", round_points)
	man.set("waypoint", next)
	man.global_position = from
	man.call("face_toward", Vector3(round_points[next].x, from.y, round_points[next].z))
	man.reset_physics_interpolation()

# Some nights a terminal is a level harder. The codes still open it.
static func harden(jobs: Array, seed_value: int) -> void:
	for job in jobs:
		if str(job["effect"]) in ["alarm_off", "cctv_off"] and dice(seed_value, str(job["label"])).randf() < HARDEN_CHANCE:
			job["level"] = mini(int(job["level"]) + 1, TOP_LEVEL)
