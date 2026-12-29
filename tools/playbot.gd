extends SceneTree
# Plays one job with the keys and mouse a person has, unattended and faster than
# real time. It plays for stealth: strolls where anyone may with the gun away,
# creeps and waits where it may not, throws a lure when a man will not move,
# takes down only who is in the way and puts him somewhere dark, and when the
# hunt is on it breaks sight and hides before it fights. It reads the map and the
# guards' minds, so what it manages is not what a person will: use it to find
# what is broken or impossible, not to tune how hard the game is.
#
#   godot --headless --fixed-fps 60 --path . --script tools/playbot.gd -- \
#     --touch --op=<operation or job_b_t_s> [--ghost] [--limit=seconds] [--seed=n]
# --seed lays the keys and rounds out the same way again, to compare two bots.
#
# --ghost freezes the guards: it only asks whether doors, keys, the objective and
# the way out all work. A frozen man can block a walker's route (false alarm).
# Point XDG_DATA_HOME somewhere empty: it plays on whatever save it finds.
# Prints one line, "BOT {json}".

const CELL := 0.35
var frames := 0
var clock := 0.0
var limit := 600.0
var ghost := false
var op := ""
var level: Node
var agent: CharacterBody3D
var mission: Node
var nav: RefCounted
var grid: AStarGrid2D
var weighted: Array[Vector2i] = []
var path: Array[Vector3] = []
var held := {}
var taps: Array = []
var replan_in := 0.0
var last_spot := Vector3.ZERO
var still_for := 0.0
var stuck: Array = []
var alerts: Array = []
var raised := {}
var seen_alert := {}
var takedowns := 0
var opened := 0
var picked := 0
var shots_taken := 0.0
var last_health := 0
var fire_in := 0.0
var use_in := 0.0
var goal_note := ""
var blocked_doors := 0
var trail: Array = []
var eyes: RefCounted
var lures := 0
var drags := 0
var waits := 0
var evades := 0
var trail_in := 0.0
var hip_shots := 0
var holdups := 0
var questioned := 0
var hands_up := {}
var fired_before := 0
var hits_before := 0
var aimed_shots := 0
var aimed_hits := 0
var hip_hits := 0
var quarry: Node3D
var misses: Array = []
var hurt: Array = []
var hit_at := -10.0
# Catching a baton, with a person's reflexes: seeing it, then pressing.
const REACTION := Vector2(0.28, 0.55)
var swing_seen := -1.0
var reaction := 0.0
var swinging: Node
var offered := false
var swings := 0
var caught := 0

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--op="):
			op = argument.substr(5)
		if argument == "--ghost":
			ghost = true
		if argument.begins_with("--limit="):
			limit = float(argument.substr(8))
		if argument.begins_with("--seed="):
			seed(int(argument.substr(7)))

func setup() -> void:
	var Operations = load("res://scripts/operation_catalog.gd")
	var campaign := root.get_node("Campaign")
	campaign.selected_operation = op
	var scene: String = ""
	if op.begins_with("job_"):
		var Jobs = load("res://scripts/job_board.gd")
		Jobs.ensure()
		Jobs.seed_value = 7
		Jobs.drawn = {}
		scene = Jobs.offer(op)["scene"]
	else:
		scene = Operations.scene_for(op)
	level = load(scene).instantiate()
	root.add_child(level)
	current_scene = level
	agent = level.get_node("Agent")
	mission = level.get_node("Mission")

func _process(_delta: float) -> bool:
	frames += 1
	if frames == 2:
		setup()
	return false

func _physics_process(delta: float) -> bool:
	if level == null or frames < 10:
		return false
	if nav == null:
		eyes = load("res://tools/playbot_eyes.gd").new()
		eyes.setup(level, agent, mission)
		build_grid()
		last_health = agent.get("health")
		return false
	for code in taps:
		key(code, false)
	taps.clear()
	clock += delta
	var stage: int = mission.get("stage")
	if stage in [2, 4]:
		return report("COMPLETE")
	if stage == 3:
		return report("FAILED: " + str(mission.get("failure_reason")))
	if clock >= limit:
		return report("TIMEOUT")
	if not bool(agent.get("controls_enabled")):
		return false
	watch()
	if ghost:
		# The guards are statues. Only the place itself is being tested.
		for guard in mission.call("security_roster"):
			guard.set_physics_process(false)
	think(delta)
	return false

# ---------------------------------------------------------------- senses
func guards() -> Array:
	return mission.call("security_roster").filter(func(guard): return int(guard.get("health")) > 0)

func watch() -> void:
	var fired: int = agent.get("combat").get("shots_fired")
	var landed: int = agent.get("combat").get("target_hits")
	if fired > fired_before:
		if float(agent.get("hip_left")) > 0.0:
			hip_shots += fired - fired_before
			hip_hits += landed - hits_before
		else:
			aimed_shots += fired - fired_before
			aimed_hits += landed - hits_before
			if landed == hits_before and misses.size() < 6 and is_instance_valid(quarry):
				var muzzle := agent.global_position + Vector3(0, float(agent.call("eye_height")), 0)
				var line := PhysicsRayQueryParameters3D.create(muzzle, quarry.global_position + Vector3(0, 1.25, 0))
				line.exclude = [agent.get_rid()]
				var hit := agent.get_world_3d().direct_space_state.intersect_ray(line)
				var camera: Camera3D = agent.get("camera")
				var off := (quarry.global_position + Vector3(0, 1.25, 0) - camera.global_position).angle_to(-camera.global_transform.basis.z)
				misses.append({"gap": snappedf(muzzle.distance_to(quarry.global_position), 0.1), "off_deg": snappedf(rad_to_deg(off), 0.1),
					"in_way": "-" if hit.is_empty() or hit["collider"] == quarry else String((hit["collider"] as Node).name),
					"aiming": agent.get("aiming"), "ducked": quarry.get("ducked"), "spread": snappedf(float(agent.get("combat").call("spread_at", muzzle.distance_to(quarry.global_position))), 0.01)})
	fired_before = fired
	hits_before = landed
	for man in mission.call("security_roster"):
		if man.get("surrendered") == true and not hands_up.has(man.name):
			hands_up[man.name] = true
			holdups += 1
		if man.get("questioned") == true and hands_up.get(man.name, false):
			hands_up[man.name] = false
			questioned += 1
	note_alarm()
	var health: int = agent.get("health")
	if health < last_health:
		shots_taken += last_health - health
		hit_at = clock
		if hurt.size() < 40:
			hurt.append([snappedf(clock, 0.1), last_health - health, goal_note, shooter_gap()])
	last_health = health
	for guard in guards():
		if int(guard.get("state")) == 2 and not seen_alert.has(guard.get_instance_id()):
			seen_alert[guard.get_instance_id()] = true
			if alerts.size() < 8:
				alerts.append({"t": int(clock), "guard": String(guard.name), "gap": snappedf(guard.global_position.distance_to(agent.global_position), 0.1),
					"at": spot(agent.global_position), "crouched": agent.get("crouched"), "sees": guard.get("watching")})

func spot(at: Vector3) -> Array:
	return [snappedf(at.x, 0.1), snappedf(at.z, 0.1)]

# What set the place off, in the words the player was given.
func note_alarm() -> void:
	if raised.is_empty() and mission.get("alert_announced") == true:
		var heard: Array = (mission.get("incident_log").get("entries") as Array).slice(-3).map(func(entry): return str(entry["text"]))
		raised = {"t": int(clock), "at": spot(agent.global_position), "radio": (mission.get("radio_label") as Label).text, "log": heard, "doing": goal_note}

# ---------------------------------------------------------------- the floor
func build_grid() -> void:
	var NavGrid = load("res://scripts/nav_grid.gd")
	nav = NavGrid.for_level(level)
	var source: AStarGrid2D = nav.get("grid")
	grid = AStarGrid2D.new()
	grid.region = source.region
	grid.cell_size = source.cell_size
	grid.diagonal_mode = source.diagonal_mode
	grid.update()
	for x in range(source.region.position.x, source.region.end.x):
		for y in range(source.region.position.y, source.region.end.y):
			if source.is_point_solid(Vector2i(x, y)):
				grid.set_point_solid(Vector2i(x, y))
	shut_doors()

# Vehicles that pull up later stand on floor the copy still thinks is free.
var parked := 0
func mind_the_cars() -> void:
	var police: Node = mission.get("police")
	if police == null or (police.get("cars") as Array).size() == parked:
		return
	parked = (police.get("cars") as Array).size()
	var source: AStarGrid2D = nav.get("grid")
	for x in range(source.region.position.x, source.region.end.x):
		for y in range(source.region.position.y, source.region.end.y):
			grid.set_point_solid(Vector2i(x, y), source.is_point_solid(Vector2i(x, y)))
	door_cells.clear()
	shut_doors()
	replan_in = 0.0

func can_open(door: Dictionary) -> bool:
	var Progress = load("res://scripts/progress.gd")
	return not bool(door["locked"]) or bool(mission.get("doors").call("has_key", door)) or int(door["level"]) <= Progress.lock_rank()

var door_cells := {}
func shut_doors() -> void:
	var doors: Node = mission.get("doors")
	if doors == null:
		return
	blocked_doors = 0
	for index in (doors.get("doors") as Array).size():
		var door: Dictionary = doors.get("doors")[index]
		if not door_cells.has(index):
			var turned: Basis = (door["root"] as Node3D).global_transform.basis
			var cells: Array[Vector2i] = []
			var half: float = door["width"] * 0.5 + 0.3
			var along := -half
			while along <= half:
				for thick in [-0.35, 0.0, 0.35]:
					var at: Vector3 = door["at"] + turned.x * along + turned.z * thick
					var cell := Vector2i(roundi(at.x / CELL), roundi(at.z / CELL))
					if grid.region.has_point(cell) and not grid.is_point_solid(cell):
						cells.append(cell)
				along += 0.2
			door_cells[index] = cells
		var shut := not can_open(door)
		if shut:
			blocked_doors += 1
		for cell in door_cells[index]:
			grid.set_point_solid(cell, shut)

func weigh_danger() -> void:
	for cell in weighted:
		grid.set_point_weight_scale(cell, 1.0)
	weighted.clear()
	if ghost:
		return
	var low := not upright_is_fine()
	var floor_y := agent.global_position.y
	for guard in eyes.men():
		if guard.global_position.distance_to(agent.global_position) > 40.0:
			continue
		for ahead in [0.0, 3.0]:
			var seer: Array = eyes.foresee(guard, ahead)
			var from: Vector3 = seer[0]
			var facing: Vector3 = seer[1]
			var flat := Vector3(facing.x, 0.0, facing.z).normalized()
			var reach := 1.5
			while reach <= 19.0:
				var spread := -1.1
				while spread <= 1.1:
					var at := from + flat.rotated(Vector3.UP, spread) * reach
					at.y = floor_y
					var risk: float = eyes.risk(guard, at, low, ahead)
					if risk > 0.0:
						paint(at, 1.0 + 30.0 * risk)
					spread += 1.3 / reach
				reach += 1.3
		# Brushing past his back is not free either.
		paint(guard.global_position, 8.0)
	for camera in eyes.cameras():
		if int(camera.get("health")) <= 0:
			continue
		for ahead in [0.0, 1.5, 3.0]:
			var reach := 1.5
			while reach <= 9.0:
				var turn := -0.45
				while turn <= 0.45:
					var yaw := float(camera.get("base_yaw")) + sin((float(camera.get("sweep_time")) + ahead) * 0.55) * 0.6 + turn
					var at: Vector3 = camera.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * reach
					at.y = floor_y
					if eyes.lens(camera, at, ahead) > 0.0 and not eyes.blends(null, at, not low):
						paint(at, 10.0)
					turn += 0.3
				reach += 1.3

func paint(at: Vector3, weight: float) -> void:
	for x in range(-1, 2):
		for y in range(-1, 2):
			var cell := Vector2i(roundi(at.x / CELL) + x, roundi(at.z / CELL) + y)
			if grid.region.has_point(cell) and weight > grid.get_point_weight_scale(cell):
				grid.set_point_weight_scale(cell, weight)
				weighted.append(cell)

# How far the nearest man with eyes on him stands.
func shooter_gap() -> int:
	var nearest := 99.0
	for guard in guards():
		if guard.get("watching") == true:
			nearest = minf(nearest, guard.global_position.distance_to(agent.global_position))
	return int(nearest)

# Hit in the last few seconds: hiding has not worked.
func under_fire() -> bool:
	return clock - hit_at < 3.0

# Somewhere anyone may stroll, before anything has gone off.
func upright_is_fine() -> bool:
	return mission.get("alert_announced") != true and load("res://scripts/public_zones.gd").holds(level, agent.global_position) \
		and agent.get("weapon_drawn") != true and agent.get("dragging") != true

func route(to: Vector3, slack := 2.5) -> Array[Vector3]:
	var found: Array[Vector3] = []
	var a: Vector2i = nav.call("free_cell", agent.global_position)
	var b: Vector2i = nav.call("free_cell", to)
	if not grid.region.has_point(a) or not grid.region.has_point(b):
		return found
	var was_solid := grid.is_point_solid(a)
	if was_solid:
		grid.set_point_solid(a, false)
	var cells := grid.get_id_path(a, b, true)
	if was_solid:
		grid.set_point_solid(a, true)
	if cells.is_empty():
		return found
	# A partial path that ends far from the goal is no path.
	if Vector2(cells[-1] - b).length() * CELL > slack:
		return found
	for i in range(1, cells.size()):
		found.append(Vector3(cells[i].x * CELL, 0.0, cells[i].y * CELL))
	found.append(Vector3(to.x, 0.0, to.z))
	return found

# ---------------------------------------------------------------- hands
func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func hold(code: Key, down: bool) -> void:
	if held.get(code, false) != down:
		held[code] = down
		key(code, down)

func tap(code: Key) -> void:
	key(code, true)
	taps.append(code)

func mouse(button: MouseButton, down: bool) -> void:
	if held.get(100 + button, false) == down:
		return
	held[100 + button] = down
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = Vector2(640, 360)
	Input.parse_input_event(event)
	Input.flush_buffered_events()

# ---------------------------------------------------------------- the player
# True on the tick he presses for it. Each swing on offer is counted once.
func answer_swing(delta: float) -> bool:
	if is_instance_valid(swinging) and int(swinging.get("health")) <= 0 and swinging.has_meta("clean_clothes"):
		caught += 1
		swinging = null
	var man: Node3D = mission.call("counter_target")
	if man == null:
		swing_seen = -1.0
		offered = false
		return false
	if man != swinging or not offered:
		offered = true
		swinging = man
		swings += 1
		swing_seen = 0.0
		reaction = randf_range(REACTION.x, REACTION.y)
	if swing_seen < 0.0:
		return false
	swing_seen += delta
	if swing_seen < reaction:
		return false
	swing_seen = -1.0
	tap(KEY_E)
	return true

# Behind something while the rounds are coming in, and away from anything thrown.
# True while it has the controls; in cover and due a look, fight() takes over.
var shelter_rules: RefCounted
var wants := {}
var sheltered := 0
var fled := 0
var hopping := 0

func shelter(delta: float) -> bool:
	wants = {}
	if ghost or agent.get("weapon_drawn") != true:
		return false
	if shelter_rules == null:
		shelter_rules = load("res://tools/playbot_cover.gd").new()
	var covered: bool = agent.get("cover_active") == true
	var men := guards().filter(func(guard): return int(guard.get("state")) in [2, 5] and guard.get("surrendered") != true)
	if men.is_empty() or not under_fire():
		# Quiet for a while: up and on with the job.
		if covered and (men.is_empty() or clock - hit_at > 6.0):
			tap(KEY_C)
		return false
	wants = shelter_rules.decide(agent, delta, int(agent.get("combat").get("rounds")))
	if wants.has("flee"):
		fled += 1
		if covered:
			tap(KEY_C)
		var way: Vector3 = wants["flee"]
		agent.rotation.y = atan2(-way.x, -way.z)
		mouse(MOUSE_BUTTON_LEFT, false)
		mouse(MOUSE_BUTTON_RIGHT, false)
		hold(KEY_W, true)
		return true
	if wants.has("reload"):
		mouse(MOUSE_BUTTON_LEFT, false)
		if hopping % 60 == 0:
			tap(KEY_R)
		hopping += 1
		return true
	if not wants.has("cover"):
		return false
	var threat: Node3D = men[0]
	for man: Node3D in men:
		if man.global_position.distance_to(agent.global_position) < threat.global_position.distance_to(agent.global_position):
			threat = man
	var place: Dictionary = shelter_rules.find_spot(agent, threat.global_position)
	# Only what is a couple of steps away: further off, shooting back is better.
	if place.is_empty() or (place["spot"] as Vector3).distance_to(agent.global_position) > 3.5:
		return false
	mouse(MOUSE_BUTTON_LEFT, false)
	mouse(MOUSE_BUTTON_RIGHT, false)
	var gap: Vector3 = ((place["spot"] as Vector3) - agent.global_position) * Vector3(1, 0, 1)
	hopping += 1
	if gap.length() > 0.3:
		agent.rotation.y = atan2(-gap.x, -gap.z)
		hold(KEY_W, true)
		return true
	var toward: Vector3 = ((place["body"] as Node3D).global_position - agent.global_position) * Vector3(1, 0, 1)
	agent.rotation.y = atan2(-toward.x, -toward.z)
	hold(KEY_W, false)
	if hopping % 20 == 0:
		sheltered += 1
		tap(KEY_C)
	return true

func fight() -> bool:
	var camera: Camera3D = agent.get("camera")
	var best: Node3D = null
	# No use firing past what the gun carries: the round just drops.
	var crowd: int = eyes.men().filter(func(guard): return eyes.hunting(guard) and guard.global_position.distance_to(agent.global_position) < 18.0).size()
	var combat: Node = agent.get("combat")
	var near: float = minf(30.0, load("res://scripts/weapons.gd").reach(str(combat.get("weapon_id"))) * float(combat.call("range_factor")))
	for guard in guards():
		if int(guard.get("state")) not in [2, 5] and not ghost:
			continue
		# A man with his hands up is nobody to shoot.
		if guard.get("surrendered") == true:
			continue
		# Shoot it out only when cornered: he has eyes on him and is on top of
		# him, or is the only one left to deal with.
		if not ghost and (guard.get("watching") != true or (guard.global_position.distance_to(agent.global_position) > 7.0 and crowd > 1 and not under_fire())):
			continue
		if ghost and guard != mission.call("contract_target"):
			continue
		# Wanted breathing.
		if kind() == "kidnap" and guard == mission.call("contract_target"):
			continue
		var gap: float = guard.global_position.distance_to(agent.global_position)
		if gap >= near:
			continue
		var query := PhysicsRayQueryParameters3D.create(agent.global_position + Vector3(0, 1.5, 0), guard.global_position + Vector3(0, 1.2, 0))
		query.exclude = [agent.get_rid()]
		if agent.get_world_3d().direct_space_state.intersect_ray(query).get("collider") == guard:
			best = guard
			near = gap
	if best == null:
		mouse(MOUSE_BUTTON_LEFT, false)
		mouse(MOUSE_BUTTON_RIGHT, false)
		return false
	if not ghost and use_in <= 0.0 and "Knock out" in (mission.get("prompt") as Label).text:
		use_in = 0.6
		takedowns += 1
		tap(KEY_E)
		return true
	quarry = best
	goal_note = "fighting"
	if agent.get("cover_active") == true and wants.get("aim") == false:
		mouse(MOUSE_BUTTON_LEFT, false)
		mouse(MOUSE_BUTTON_RIGHT, false)
		hold(KEY_W, false)
		return true
	hold(KEY_W, false)
	hold(KEY_SHIFT, false)
	hold(KEY_E, false)
	hold(KEY_A, false)
	# Met at arm's length there is no time for sights: off the hip.
	var hip := near < 2.5 and bool(agent.get("weapon_drawn")) and int(load("res://scripts/weapons.gd").definition(str(combat.get("weapon_id"))).get("damage", 1)) >= 2
	hold(KEY_CTRL, not hip)
	mouse(MOUSE_BUTTON_RIGHT, not hip)
	# A man ducked behind cover is a lower mark. Upright and close enough to
	# place it, the head ends it with one round.
	var sure: bool = not hip and float(combat.call("spread_at", near)) < 0.2
	var chest := best.global_position + Vector3(0, 0.85 if best.get("ducked") == true else 1.6 if sure else 1.25, 0)
	var want := chest - camera.global_position
	var have := -camera.global_transform.basis.z
	agent.rotate_y(wrapf(atan2(-want.x, -want.z) - atan2(-have.x, -have.z), -PI, PI) * 0.5)
	var pivot: Node3D = agent.get("pivot")
	pivot.rotation.x = clampf(pivot.rotation.x + (atan2(want.y, Vector2(want.x, want.z).length()) - atan2(have.y, Vector2(have.x, have.z).length())) * 0.5, -1.0, 1.0)
	fire_in -= 1.0 / 60.0
	if fire_in <= 0.0:
		# Half a second to get on him, then a shot every 0.4 s.
		var down: bool = held.get(101, false)
		mouse(MOUSE_BUTTON_LEFT, not down)
		fire_in = 0.08 if not down else 0.35
	if int(agent.get("combat").get("rounds")) <= 0:
		tap(KEY_R)
	return true

# ---------------------------------------------------------------- staying alive
var patch_in := 0.0
var dressed := 0
var kits_used := 0
var looted := 0
var guns := 0
var searched := {}
var emptied: Array[Vector3] = []
var swap_in := 0.0

func health_missing() -> int:
	return int(agent.get("maximum_health")) - int(agent.get("health"))

# A dressing goes on at once, fight or no fight.
func patch_up() -> void:
	patch_in -= 1.0 / 60.0
	if patch_in > 0.0 or (health_missing() < 15 and agent.call("wounded") != true):
		return
	if int(load("res://scripts/inventory.gd").session.get("dressings", 0)) > 0:
		patch_in = 1.0
		dressed += 1
		tap(KEY_B)

# How much better one gun is than another for him: reach first, then bite.
func worth(id: String) -> float:
	var Weapons = load("res://scripts/weapons.gd")
	var made: Dictionary = Weapons.definition(id)
	if id == Weapons.UNARMED or made.has("blast"):
		return 0.0
	return float(Weapons.reach(id)) * 10.0 + float(made.get("damage", 1))

func best_carried() -> String:
	var Inventory = load("res://scripts/inventory.gd")
	var best: String = Inventory.sidearm_id()
	for carried in Inventory.session.get("weapons", []):
		if worth(str(carried["id"])) > worth(best):
			best = str(carried["id"])
	return best

# Takes the better gun in hand as soon as he has one.
func arm_up() -> void:
	swap_in -= 1.0 / 60.0
	var combat: Node = agent.get("combat")
	if ghost or swap_in > 0.0 or float(combat.get("reload_remaining")) > 0.0 or worth(str(combat.get("weapon_id"))) >= worth(best_carried()):
		return
	swap_in = 0.6
	tap(KEY_X)

func kit_wanted() -> Vector3:
	var aid: Node = mission.get("supplies")
	if ghost or aid == null or health_missing() < 40:
		return Vector3.INF
	var here := agent.global_position
	var best := Vector3.INF
	var near := 40.0
	for kit in aid.get("kits"):
		var at: Vector3 = kit["at"]
		if not kit["used"] and at.distance_to(here) < near and not route(at, 1.2).is_empty():
			best = at
			near = at.distance_to(here)
	return best

# What is lying about, when nobody is after him: a kit in reach, a better gun,
# the pockets of whoever he has put down nearby.
var reach_for: Node3D
var reach_time := 0.0
func help_himself(delta: float, prompt: String, hunted: bool) -> bool:
	if "Use first-aid kit" in prompt and use_in <= 0.0:
		use_in = 0.8
		kits_used += 1
		tap(KEY_E)
		return true
	if hunted:
		return false
	var here := agent.global_position
	if "Pick up" in prompt and use_in <= 0.0:
		var drops: Object = mission.get("drops")
		var index: int = drops.call("nearest", here)
		if index >= 0:
			var item: Dictionary = drops.get("things")[index]["item"]
			var kind := str(item["kind"])
			if (kind == "weapon" and worth(str(item["weapon"])) > worth(best_carried())) or kind == "health":
				use_in = 0.8
				guns += 1 if kind == "weapon" else 0
				tap(KEY_E)
				return true
	if "[G] Search body" in prompt and use_in <= 0.0 and not emptied.any(func(spot_): return spot_.distance_to(here) < 1.5):
		emptied.append(here)
		use_in = 0.6
		looted += 1
		tap(KEY_G)
		return true
	if reach_for == null:
		for man in mission.call("security_roster"):
			if int(man.get("health")) <= 0 and man.get("stashed") != true and not searched.has(man.get_instance_id()) \
					and man.global_position.distance_to(here) < 7.0 and nav.call("clear_line", here, man.global_position):
				reach_for = man
				reach_time = 6.0
				searched[man.get_instance_id()] = true
				break
	if reach_for != null:
		reach_time -= delta
		var gap := reach_for.global_position.distance_to(here)
		if reach_time <= 0.0 or reach_for.get("stashed") == true or gap < 0.7:
			reach_for = null
			return false
		goal_note = "searching " + String(reach_for.name)
		path = route(reach_for.global_position, 0.8)
		walk(delta)
		return true
	return false

func goal() -> Vector3:
	var mark: Node3D = mission.call("contract_target")
	var kit := kit_wanted()
	if kit != Vector3.INF:
		goal_note = "first aid"
		return kit
	if int(mission.get("stage")) == 1:
		goal_note = "exit"
		return mission.get("exit_point")
	if mark != null and int(mark.get("health")) > 0:
		var ahead: Vector3 = -(mark.get("body") as Node3D).global_transform.basis.z
		var back := 5.0 if level.has_node("Surveillance") else 0.8
		goal_note = "mark"
		return mark.global_position - Vector3(ahead.x, 0, ahead.z).normalized() * back
	goal_note = "objective"
	return stand_at(mission.get("intel_point"))

# A spot to stand from which the thing on the desk can be taken.
var stands := {}
var hopeless := {}
func stand_at(target: Vector3) -> Vector3:
	if stands.has(target):
		return stands[target]
	# Nothing to be had while the same doors are shut.
	if hopeless.get(target, -1) == blocked_doors:
		return target
	var space := agent.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.5
	var spots: Array[Vector3] = []
	for x in range(-9, 10):
		for z in range(-9, 10):
			var at := Vector3(target.x + x * 0.18, agent.global_position.y, target.z + z * 0.18)
			var eyes := at + Vector3(0, float(agent.call("eye_height")), 0)
			if eyes.distance_to(target) > 1.6:
				continue
			var shape := PhysicsShapeQueryParameters3D.new()
			shape.shape = capsule
			shape.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.85, 0))
			shape.exclude = [agent.get_rid()]
			if not space.intersect_shape(shape, 1).is_empty():
				continue
			var query := PhysicsRayQueryParameters3D.create(eyes, target)
			query.exclude = [agent.get_rid()]
			if space.intersect_ray(query).is_empty():
				spots.append(at)
	var best := target
	var shortest := INF
	for at in spots:
		var way := route(at, 0.5)
		var score: float = way.size() * CELL + at.distance_to(Vector3(target.x, at.y, target.z)) * 12.0
		if not way.is_empty() and score < shortest:
			shortest = score
			best = at
	if best != target:
		stands[target] = best
	else:
		hopeless[target] = blocked_doors
	return best

# A man with the key to a door the agent cannot open.
func key_holder() -> Node3D:
	var doors: Node = mission.get("doors")
	var wanted := {}
	for door in doors.get("doors"):
		if not can_open(door):
			wanted[str(door["key"])] = true
	var best: Node3D = null
	var near := INF
	for man in mission.call("security_roster"):
		var carried: Array = man.get_meta("keys", [])
		if not carried.any(func(k): return wanted.has(str(k["id"])) and not load("res://scripts/inventory.gd").has_key(str(k["id"]))):
			continue
		var gap: float = man.global_position.distance_to(agent.global_position)
		if gap < near and not route(man.global_position).is_empty():
			best = man
			near = gap
	return best

var chasing_key: Node3D
func plan() -> void:
	shut_doors()
	weigh_danger()
	var to := goal()
	path = route(to, 1.0 if goal_note == "objective" else 2.5)
	if path.is_empty() and Vector2(to.x - agent.global_position.x, to.z - agent.global_position.z).length() > 2.0:
		chasing_key = key_holder()
		if chasing_key != null:
			goal_note = "key on " + String(chasing_key.name)
			var back: Vector3 = chasing_key.get("facing")
			path = route(chasing_key.global_position - back.normalized() * 0.8)
		else:
			goal_note += " (no way)"
	else:
		chasing_key = null

func think(delta: float) -> void:
	use_in -= delta
	trail_in -= delta
	holster_in -= delta
	if trail_in <= 0.0:
		trail_in = 10.0
		trail.append([int(clock), spot(agent.global_position), goal_note])
	mind_the_cars()
	patch_up()
	arm_up()
	if answer_swing(delta):
		return
	if shelter(delta):
		lure_aim = 0.0
		return
	if fight():
		lure_aim = 0.0
		return
	var prompt: String = (mission.get("prompt") as Label).text
	var here := agent.global_position
	var hunted: bool = not ghost and eyes.men().any(func(guard): return (int(guard.get("state")) in [2, 5] and guard.global_position.distance_to(here) < 28.0) \
			or (guard.get("watching") == true and float(guard.get("suspicion")) > 0.2))
	var low: bool = not ghost and not upright_is_fine() and eyes.men().any(func(guard): return guard.global_position.distance_to(here) < 24.0)
	hold(KEY_CTRL, low)
	hold(KEY_SHIFT, false)

	# The gun stays out of sight until it is needed.
	if not ghost and not hunted and agent.get("weapon_drawn") == true and covering <= 0.0 and not hands_waiting() and holster_in <= 0.0:
		holster_in = 1.5
		tap(KEY_H)

	# A downed man with a key: rifle him.
	if mission.get("loot_body") != null:
		tap(KEY_T)
		if use_in <= 0.0:
			use_in = 0.5
			tap(KEY_G)
		return
	for man in mission.call("security_roster"):
		if int(man.get("health")) <= 0 and not man.get_meta("keys", []).is_empty() and man.global_position.distance_to(here) < 1.4 and use_in <= 0.0 \
				and man.get_meta("keys").any(func(k): return not load("res://scripts/inventory.gd").has_key(str(k["id"]))):
			use_in = 1.0
			tap(KEY_G)
			return

	if "Answer the radio" in prompt and use_in <= 0.0:
		use_in = 0.6
		tap(KEY_E)
		return
	if "Question him" in prompt and use_in <= 0.0:
		use_in = 0.6
		tap(KEY_E)
		return
	if "Knock out" in prompt and (not ghost or mission.call("takedown_target") in [chasing_key, mission.call("contract_target")]):
		var mark: Node3D = mission.call("contract_target")
		var man: Node3D = mission.call("takedown_target")
		var on_mark: bool = mark != null and man == mark
		# Only who is in the way or carries what is wanted, and only unwatched.
		var wanted: bool = man != null and (on_mark or man == chasing_key or man == victim or in_the_way(man))
		# About to shout and within arm's reach: nothing is left to lose.
		var onto_him: bool = not ghost and man != null and man.get("watching") == true and float(man.get("suspicion")) > 0.25
		if (wanted or onto_him) and not (on_mark and level.has_node("Surveillance")) and use_in <= 0.0 and (ghost or onto_him or eyes.exposure(here, true, [0.0, 1.0], false, man) <= 0.0) \
				and (ghost or onto_him or not onlooker(man, delta)):
			use_in = 0.6
			takedowns += 1
			tap(KEY_E)
			body_to_hide = man if not on_mark or kind() == "kidnap" else null
			reaching_for = 0.0
			return
	if "Photograph him" in prompt and use_in <= 0.0:
		use_in = 0.5
		tap(KEY_E)
		return
	if not ghost and evade(delta, hunted):
		return
	# A body nobody means to carry anywhere keeps him from doing anything else.
	if not ghost and agent.get("dragging") == true and body_to_hide == null and use_in <= 0.0:
		use_in = 0.6
		tap(KEY_E)
		return
	var quarry_down: Node3D = mission.call("contract_target")
	if kind() == "kidnap" and body_to_hide == null and quarry_down != null and int(quarry_down.get("health")) <= 0 and quarry_down.get("stashed") != true:
		body_to_hide = quarry_down
		reaching_for = 0.0
	if (not ghost or kind() == "kidnap") and tidy_up(delta, prompt):
		return
	if not ghost and help_himself(delta, prompt, hunted):
		return
	var to := goal()
	var near := Vector2(to.x - here.x, to.z - here.z).length()
	if near < 3.5 and goal_note in ["objective", "exit"] and "[E]" in prompt and not ("takedown" in prompt) and not ("Close the" in prompt) and not ("Open the" in prompt) and not ("body" in prompt):
		hold(KEY_W, false)
		if "old" in prompt.get_slice("[E]", 0).to_lower() or prompt.begins_with("Hold"):
			hold(KEY_E, true)
		elif use_in <= 0.0:
			use_in = 0.6
			hold(KEY_E, false)
			tap(KEY_E)
		return
	if "…" in prompt and near < 3.0:
		hold(KEY_W, false)
		hold(KEY_E, true)
		return
	# Doors in the way.
	if ("[E] Open the" in prompt or "[E] Unlock" in prompt) and use_in <= 0.0 and door_ahead():
		use_in = 0.8
		opened += 1
		tap(KEY_E)
	if ("to pick it" in prompt or "Picking the lock" in prompt) and door_ahead():
		hold(KEY_W, false)
		if not held.get(KEY_E, false):
			picked += 1
		hold(KEY_E, true)
		return
	hold(KEY_E, false)

	if not ghost and hold_up(delta):
		return
	# Somebody standing where he has to go, alone and looking away: take him.
	victim = null if ghost else prey()
	if victim != null and not (in_the_way(victim) and eyes.exposure(victim.global_position, true, [0.0, 2.0], false, victim) <= 0.0 and not eyes.seen_to_fall(victim)):
		victim = null
	if victim != null:
		goal_note = "behind " + String(victim.name)
		var spine: Vector3 = victim.get("facing")
		path = route(victim.global_position - Vector3(spine.x, 0, spine.z).normalized() * 0.9)
		replan_in = 0.3
		# Walking is silent and faster than he is.
		hold(KEY_CTRL, low or eyes.exposure(here, false, [0.0, 1.5, 3.0], true, victim) > 0.0)
		walk(delta)
		return
	replan_in -= delta
	if replan_in <= 0.0:
		replan_in = 1.0
		plan()
	if ghost:
		hold(KEY_CTRL, false)
		hold(KEY_SHIFT, path.size() > 30)
	elif hold_back(delta, low):
		return
	walk(delta)

var holster_in := 0.0
var victim: Node3D

func kind() -> String:
	return load("res://scripts/job_board.gd").kind_of(op) if op.begins_with("job_") else ""

# Somebody would see him go down: wait for them to move off. Where being seen
# only costs money, not the job, patience runs out in the end.
var witnessed_for := 0.0
func onlooker(man: Node3D, delta: float) -> bool:
	if not eyes.seen_to_fall(man):
		witnessed_for = 0.0
		return false
	witnessed_for += delta
	return witnessed_for < 30.0 or load("res://scripts/operation_catalog.gd").must_stay_unseen(op)

func hands_waiting() -> bool:
	return mission.call("security_roster").any(func(man): return man.get("surrendered") == true and man.get("questioned") != true and int(man.get("health")) > 0 \
		and man.global_position.distance_to(agent.global_position) < 8.0)

func in_the_way(man: Node3D) -> bool:
	for i in range(0, mini(path.size(), 30), 3):
		if Vector2(path[i].x - man.global_position.x, path[i].z - man.global_position.z).length() < 4.0:
			return true
	return false

# Is the next stretch watched? Then wait for the man to turn; if he will not,
# throw something past him; in the end go anyway.
var push_for := 0.0
var lure_aim := 0.0
var lure_at := Vector3.ZERO
var checked_in := 0.0
var blocked_at := Vector3.INF
func hold_back(delta: float, low: bool) -> bool:
	if lure_aim > 0.0:
		lure_aim -= delta
		face(lure_at)
		hold(KEY_W, false)
		if lure_aim <= 0.0:
			lures += 1
			tap(KEY_F)
			waited = 0.0
		return true
	# A patrol coming up on where he crouches: get out of its way first.
	if step_aside(delta, low):
		return true
	push_for -= delta
	if push_for > 0.0:
		return false
	checked_in -= delta
	if checked_in <= 0.0:
		checked_in = 0.25
		blocked_at = Vector3.INF
		var here := agent.global_position
		for i in [4, 9, 14]:
			if path.size() > i:
				var at := Vector3(path[i].x, here.y, path[i].z)
				if eyes.exposure(at, low, [0.0, 1.2, 2.4]) > 0.0:
					blocked_at = at
					break
		# Already in sight where he stands: better to get out of it than to wait.
		if blocked_at != Vector3.INF and eyes.exposure(here, low, [0.0], false) > 0.0:
			blocked_at = Vector3.INF
	if blocked_at == Vector3.INF:
		waited = maxf(0.0, waited - delta)
		return false
	if waited <= 0.0:
		waits += 1
	waited += delta
	waiting_total += delta
	hold(KEY_W, false)
	hold(KEY_A, false)
	still_for = 0.0
	if waited > 9.0 and int(agent.get("distraction_charges")) > 0:
		var man: Node3D = eyes.watcher(blocked_at, low)
		if man != null and man.global_position.distance_to(agent.global_position) < 12.0:
			var away := man.global_position - agent.global_position
			away.y = 0.0
			lure_at = man.global_position + away.normalized() * 2.5
			lure_aim = 0.5
			return true
	# Where one glimpse loses the job he is in no hurry at all.
	if waited > (60.0 if load("res://scripts/operation_catalog.gd").must_stay_unseen(op) else 20.0):
		waited = 0.0
		push_for = 5.0
	return true

var aside := Vector3.INF
var aside_in := 0.0
var aside_at := 0.0
func step_aside(delta: float, low: bool) -> bool:
	# Something else took over since: that spot is stale.
	if clock - aside_at > 0.3:
		aside = Vector3.INF
	aside_at = clock
	aside_in -= delta
	var here := agent.global_position
	if aside_in <= 0.0:
		aside_in = 0.4
		if aside == Vector3.INF and eyes.exposure(here, low, [0.0], false) <= 0.0 and eyes.exposure(here, low, [1.2, 2.4], false) > 0.0:
			for ring in [1.5, 2.5, 4.0, 6.0]:
				for step in 12:
					var at: Vector3 = here + Vector3(ring, 0, 0).rotated(Vector3.UP, TAU * step / 12.0)
					var cell := Vector2i(roundi(at.x / CELL), roundi(at.z / CELL))
					if not grid.region.has_point(cell) or grid.is_point_solid(cell) or eyes.exposure(at, true, [0.0, 1.5, 3.0], false) > 0.0:
						continue
					var way := route(at, 0.4)
					if not way.is_empty() and way.size() * CELL < ring * 2.0 + 1.0:
						aside = at
						path = way
						break
				if aside != Vector3.INF:
					break
	if aside == Vector3.INF:
		return false
	if Vector2(aside.x - here.x, aside.z - here.z).length() < 0.5 or path.is_empty():
		aside = Vector3.INF
		replan_in = 0.0
		return false
	hold(KEY_CTRL, true)
	walk(delta)
	return true

# A man put down where others walk is a man found: drag him to a cupboard, or
# failing that somewhere dark.
var body_to_hide: Node3D
var body_spot := Vector3.INF
var hauling_for := 0.0
var reaching_for := 0.0
func tidy_up(delta: float, prompt: String) -> bool:
	if body_to_hide == null:
		return false
	if int(body_to_hide.get("health")) > 0 or body_to_hide.get("stashed") == true:
		body_to_hide = null
		return false
	var here := agent.global_position
	var taken: bool = kind() == "kidnap" and body_to_hide == mission.call("contract_target")
	if agent.get("dragging") != true:
		if body_to_hide.global_position.distance_to(here) > 3.0 or (not taken and not body_to_hide.get_meta("keys", []).is_empty()):
			# His keys first; if he has drifted off reach, leave him.
			if body_to_hide.global_position.distance_to(here) > 3.0:
				body_to_hide = null
			return false
		if "Drag body" in prompt:
			if use_in <= 0.0:
				use_in = 0.6
				body_spot = mission.get("exit_point") if taken else hiding_place(body_to_hide.global_position)
				if body_spot == Vector3.INF:
					body_to_hide = null
					return false
				drags += 1
				hauling_for = 600.0 if taken else 25.0
				tap(KEY_E)
			return true
		reaching_for += delta
		if reaching_for > 8.0 and not taken:
			body_to_hide = null
			return false
		# What he dropped lies on top of him and takes the key first.
		if "Pick up" in prompt and use_in <= 0.0:
			use_in = 0.8
			tap(KEY_E)
		path = route(body_to_hide.global_position, 1.0)
		walk(delta)
		return true
	hauling_for -= delta
	goal_note = "hiding a body"
	var gap := Vector2(body_spot.x - here.x, body_spot.z - here.z).length()
	if ("Load him" in prompt) if taken else ("Stash body" in prompt or gap < 0.8 or hauling_for <= 0.0):
		if use_in <= 0.0:
			use_in = 0.6
			tap(KEY_E)
			body_to_hide = null
		return true
	replan_in -= delta
	if replan_in <= 0.0 or path.is_empty():
		replan_in = 1.0
		path = route(body_spot, 1.5)
	# With him in hand, E at a shut door opens it.
	if ("[E] Open the" in prompt or "[E] Unlock" in prompt) and use_in <= 0.0 and door_ahead():
		use_in = 0.8
		tap(KEY_E)
	walk(delta)
	return true

func hiding_place(from: Vector3) -> Vector3:
	for entry in mission.get("stash_entries"):
		var at := Vector3(entry[0], from.y, entry[2])
		if at.distance_to(from) < 16.0 and not route(at, 1.5).is_empty():
			return at
	var Darkness = load("res://scripts/darkness.gd")
	for ring in [3.0, 5.0, 8.0]:
		for step in 12:
			var at := from + Vector3(ring, 0, 0).rotated(Vector3.UP, TAU * step / 12.0)
			var cell := Vector2i(roundi(at.x / CELL), roundi(at.z / CELL))
			if grid.region.has_point(cell) and not grid.is_point_solid(cell) and Darkness.covers(level, at) and not eyes.body_shows(at) and not route(at, 0.5).is_empty():
				return at
	return Vector3.INF

# Seen, or hunted: get out of everyone's sight, preferably into the dark, and
# stay down until they give it up.
var hide_at := Vector3.INF
var bad_spots: Array[Vector3] = []
var spotted_at := Vector3.ZERO
var hide_for := 0.0
var calm_for := 0.0
var hides := 0
var look_in := 0.0
func evade(delta: float, hunted: bool) -> bool:
	if hunted:
		if hide_for <= 0.0:
			evades += 1
			hide_at = Vector3.INF
			spotted_at = agent.global_position
			bad_spots.clear()
			hide_for = 45.0
			poor_ducks.clear()
		calm_for = 0.0
	elif hide_for > 0.0:
		calm_for += delta
		if calm_for > 3.0:
			hide_for = 0.0
	if hide_for <= 0.0:
		return false
	hide_for -= delta
	goal_note = "hiding"
	var here := agent.global_position
	# Only a man who has made him up is worth running from: at a mere second
	# look he creeps back, which is quiet and small.
	var seen: bool = eyes.men().any(func(guard): return guard.get("watching") == true and int(guard.get("state")) in [2, 5])
	# Hit where he thought he was safe: it is not, so leave it.
	if under_fire() and hide_at != Vector3.INF and Vector2(hide_at.x - here.x, hide_at.z - here.z).length() < 1.5:
		bad_spots.append(hide_at)
		hide_at = Vector3.INF
		look_in = 0.0
	look_in -= delta
	var doubted: bool = not seen and eyes.men().any(func(guard): return guard.get("watching") == true)
	# A second look is a couple of seconds: the nearest wall, not the best hole.
	if doubted:
		var spot_ := duck_spot()
		if spot_ != Vector3.INF:
			hide_at = spot_
			path = route(hide_at)
			look_in = 0.6
	if look_in <= 0.0:
		look_in = 1.0
		if hide_at == Vector3.INF or eyes.exposure(hide_at, true, [0.0, 2.0], false) > 0.0:
			weigh_danger()
			hide_at = bolt_hole()
		if hide_at != Vector3.INF:
			path = route(hide_at)
	hold(KEY_E, false)
	hold(KEY_A, false)
	still_for = 0.0 if hide_at == Vector3.INF else still_for
	var there := hide_at != Vector3.INF and Vector2(hide_at.x - here.x, hide_at.z - here.z).length() < (0.35 if doubted else 0.6)
	# Running is loud, which no longer matters once they are looking at him.
	hold(KEY_SHIFT, seen and not there)
	hold(KEY_CTRL, not seen or there)
	if there or hide_at == Vector3.INF:
		hold(KEY_W, false)
		hold(KEY_S, false)
	else:
		if ("[E] Open the" in (mission.get("prompt") as Label).text) and use_in <= 0.0 and door_ahead():
			use_in = 0.8
			tap(KEY_E)
		walk(delta)
	replan_in = 0.0
	return true

func bolt_hole() -> Vector3:
	var Darkness = load("res://scripts/darkness.gd")
	var here := agent.global_position
	var threats: Array = eyes.men().filter(func(guard): return eyes.hunting(guard) or guard.get("watching") == true)
	var candidates: Array = []
	for ring in [3.0, 5.0, 8.0, 11.0, 15.0, 20.0, 26.0]:
		for step in 14:
			var at := here + Vector3(ring, 0, 0).rotated(Vector3.UP, TAU * step / 14.0 + ring)
			var cell := Vector2i(roundi(at.x / CELL), roundi(at.z / CELL))
			if not grid.region.has_point(cell) or grid.is_point_solid(cell) or eyes.exposure(at, true, [0.0, 2.0], false) > 0.0:
				continue
			var closest := 30.0
			for guard in threats:
				closest = minf(closest, guard.global_position.distance_to(at))
			if closest < 6.0 or bad_spots.any(func(spot_): return spot_.distance_to(at) < 4.0):
				continue
			if threats.any(func(guard): return guard.global_position.distance_to(at) < 30.0 and sight(guard, at)):
				continue
			candidates.append([ring + (0.0 if Darkness.covers(level, at) else 8.0) - closest * 0.6 - minf(spotted_at.distance_to(at), 20.0) * 0.5, at])
	candidates.sort_custom(func(a, b): return a[0] < b[0])
	for entry in candidates.slice(0, 8):
		if not route(entry[1], 0.8).is_empty():
			return entry[1]
	return Vector3.INF

# The closest floor where nobody now looking at him still can.
var duck_at := Vector3.INF
var poor_ducks: Array[Vector3] = []
func duck_spot() -> Vector3:
	var lookers: Array = eyes.men().filter(func(guard): return guard.get("watching") == true)
	var here := agent.global_position
	var unseen := func(at: Vector3) -> bool: return not lookers.any(func(guard): return eyes.risk(guard, at, true, 0.0, false) > 0.0)
	# There already and still looked at: whatever the sums said, it is no cover.
	if duck_at != Vector3.INF and Vector2(duck_at.x - here.x, duck_at.z - here.z).length() < 0.4:
		poor_ducks.append(duck_at)
		duck_at = Vector3.INF
	# The one already chosen stands as long as it still hides him.
	if duck_at != Vector3.INF and unseen.call(duck_at):
		return duck_at
	duck_at = Vector3.INF
	for ring in [0.8, 1.4, 2.0, 3.0, 4.0, 5.5]:
		var far := -1.0
		for step in 16:
			var at := here + Vector3(ring, 0, 0).rotated(Vector3.UP, TAU * step / 16.0)
			var cell := Vector2i(roundi(at.x / CELL), roundi(at.z / CELL))
			at.y = here.y
			if not grid.region.has_point(cell) or grid.is_point_solid(cell) or not unseen.call(at) or poor_ducks.any(func(tried): return tried.distance_to(at) < 1.0):
				continue
			var way := route(at, 0.4)
			if way.is_empty() or way.size() * CELL > ring * 1.8 + 0.8:
				continue
			var gap: float = lookers.reduce(func(low, guard): return minf(low, guard.global_position.distance_to(at)), 99.0)
			if gap > far:
				far = gap
				duck_at = at
		if duck_at != Vector3.INF:
			break
	return duck_at

var waited := 0.0
var waiting_total := 0.0
# Could he see a crouched man standing there? Asked of the walls, not the map.
func sight(guard: Node3D, at: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(guard.global_position + Vector3(0, 1.55, 0), Vector3(at.x, agent.global_position.y + 0.85, at.z))
	query.exclude = [agent.get_rid(), (guard as CollisionObject3D).get_rid()]
	return agent.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

# A man near enough, not yet looking for anyone, with his back to us.
func prey() -> Node3D:
	var here := agent.global_position
	for guard in guards():
		if int(guard.get("state")) > 1 or (guard == mission.call("contract_target") and level.has_node("Surveillance")):
			continue
		var off := Vector2(here.x - guard.global_position.x, here.z - guard.global_position.z)
		var facing: Vector3 = guard.get("facing")
		if off.length() < 8.0 and Vector2(facing.x, facing.z).normalized().dot(off.normalized()) < -0.5 and nav.call("clear_line", here, guard.global_position):
			return guard
	return null

# A man alone and near enough is told to drop it rather than crept up on.
var covering := 0.0
func hold_up(delta: float) -> bool:
	# Hands already up: walk over and ask him, the gun still on him.
	for other in guards():
		if other.get("surrendered") == true and other.get("questioned") != true and other.global_position.distance_to(agent.global_position) < 6.0:
			goal_note = "going to question " + String(other.name)
			mouse(MOUSE_BUTTON_RIGHT, false)
			path = route(other.global_position, 1.5)
			hold(KEY_SHIFT, false)
			walk(delta)
			return true
	# Only asked for: at gun point a man often shouts before he complies.
	if "--holdup" not in OS.get_cmdline_user_args():
		return false
	var man: Node3D = prey()
	if man == null or not man.has_method("can_hold_up") or not bool(man.call("can_hold_up", false)) \
			or man.global_position.distance_to(agent.global_position) > 4.5 or not sight(man, agent.global_position):
		covering = 0.0
		mouse(MOUSE_BUTTON_RIGHT, false)
		return false
	if covering == 0.0 and (not in_the_way(man) or eyes.exposure(agent.global_position, false, [0.0, 2.0, 4.0], false, man) > 0.0):
		return false
	covering += delta
	if covering > 5.0:
		mouse(MOUSE_BUTTON_RIGHT, false)
		return false
	goal_note = "holding up " + String(man.name)
	for code in [KEY_W, KEY_A, KEY_D, KEY_S, KEY_SHIFT, KEY_E]:
		hold(code, false)
	mouse(MOUSE_BUTTON_RIGHT, true)
	face(man.global_position + Vector3(0, 1.25, 0))
	still_for = 0.0
	return true

# Turns the view until the middle of it is on this.
func face(point: Vector3) -> void:
	var camera: Camera3D = agent.get("camera")
	var want := point - camera.global_position
	var have := -camera.global_transform.basis.z
	agent.rotate_y(wrapf(atan2(-want.x, -want.z) - atan2(-have.x, -have.z), -PI, PI) * 0.5)
	var pivot: Node3D = agent.get("pivot")
	pivot.rotation.x = clampf(pivot.rotation.x + (atan2(want.y, Vector2(want.x, want.z).length()) - atan2(have.y, Vector2(have.x, have.z).length())) * 0.5, -1.0, 1.0)

# Is the nearest door on the way we are going?
func door_ahead() -> bool:
	var doors: Node = mission.get("doors")
	var index: int = doors.call("nearest", agent.global_position)
	if index < 0:
		return false
	var door: Dictionary = doors.get("doors")[index]
	var at: Vector3 = door["at"]
	for i in mini(path.size(), 14):
		if Vector2(path[i].x - at.x, path[i].z - at.z).length() < float(door["width"]) * 0.5 + 0.6:
			return true
	return false

var side_step := 0.0
var jam := 0
func walk(delta: float) -> void:
	var here := agent.global_position
	while not path.is_empty() and Vector2(path[0].x - here.x, path[0].z - here.z).length() < 0.3:
		path.remove_at(0)
	if path.is_empty():
		hold(KEY_W, false)
		return
	var next := path[mini(2, path.size() - 1)]
	if not nav.call("clear_line", here, next):
		next = path[0]
	agent.rotation.y = atan2(-(next.x - here.x), -(next.z - here.z))
	hold(KEY_W, true)
	still_for += delta
	if still_for >= 4.0:
		if here.distance_to(last_spot) < 0.6:
			if stuck.size() < 6:
				var doors: Node = mission.get("doors")
				var d: int = doors.call("nearest", here)
				var info := "-"
				if d >= 0:
					var door: Dictionary = doors.get("doors")[d]
					info = "%s locked=%s level=%s open=%s at=%s key=%s" % [door.get("label", door.get("key")), door["locked"], door["level"], door.get("open"), spot(door["at"]), door["key"]]
				var ahead := PhysicsRayQueryParameters3D.create(here + Vector3(0, 0.6, 0), Vector3(next.x, here.y + 0.6, next.z))
				ahead.exclude = [agent.get_rid()]
				var hit := agent.get_world_3d().direct_space_state.intersect_ray(ahead)
				var what := "-"
				if not hit.is_empty():
					what = str((hit["collider"] as Node).get_path())
				stuck.append({"door": info, "into": what,"t": int(clock), "at": spot(here), "toward": spot(next), "goal": goal_note, "prompt": (mission.get("prompt") as Label).text})
			side_step = 0.8
			jam += 1
		last_spot = here
		still_for = 0.0
	side_step -= delta
	hold(KEY_A, side_step > 0.0 and jam % 2 == 0)
	hold(KEY_D, side_step > 0.0 and jam % 2 == 1)
	if side_step > 0.4:
		hold(KEY_W, false)
		hold(KEY_S, true)
	else:
		hold(KEY_S, false)

func tail_state() -> Array:
	var camera := level.get_node_or_null("Surveillance")
	var mark: Node3D = mission.call("contract_target")
	if camera == null or mark == null:
		return []
	return [camera.get("taken"), spot(mark.global_position), mark.get("arrived"), mark.get("mood"), mark.get("leaving")]

func report(outcome: String) -> bool:
	note_alarm()
	var summary: Dictionary = mission.call("security_summary")
	print("BOT ", JSON.stringify({"op": op, "run": load("res://scripts/shuffle.gd").current, "ghost": ghost, "outcome": outcome, "seconds": int(clock), "alerted": summary.get("alerted"), "takedowns": takedowns, "cover": sheltered, "fled": fled, "shots": agent.get("combat").get("shots_fired"), "downed": mission.call("security_roster").filter(func(g): return int(g.get("health")) <= 0).size(),
		"guards": mission.call("security_roster").size(), "waited": int(waiting_total), "hides": hides,
		"doors": opened, "picks": picked, "locked_for_him": blocked_doors, "damage": int(shots_taken), "health": agent.get("health"),
		"dressed": dressed, "kits": kits_used, "looted": looted, "guns": guns, "weapon": agent.get("combat").get("weapon_id"), "lures": lures, "drags": drags, "waits": waits, "evades": evades, "swings": swings, "caught": caught, "blows": mission.call("security_roster").filter(func(g): return g.get("baton") == true).reduce(func(sum, g): return sum + int(g.get("shots_hit")), 0), "hip_shots": hip_shots, "hip_hits": hip_hits, "aimed": [aimed_hits, aimed_shots], "misses": misses, "hurt": hurt, "holdups": holdups, "questioned": questioned, "alerts": alerts, "raised": raised, "stuck": stuck, "last_goal": goal_note, "end": {"at": spot(agent.global_position), "objective": [mission.get("intel_point").x, mission.get("intel_point").y, mission.get("intel_point").z], "prompt": (mission.get("prompt") as Label).text, "reach": mission.call("can_reach", mission.get("intel_point")), "level": load("res://scripts/progress.gd").lock_rank(), "tail": tail_state()}, "trail": trail}))
	return true

