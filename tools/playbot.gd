extends SceneTree
# Plays one job with the keys and mouse a person has, unattended and faster than
# real time. It reads the map and the guards' minds, so it finds what cannot be
# finished, not what is no fun. As a stealth player it is poor: do not tune
# difficulty by it.
#
#   godot --headless --fixed-fps 60 --path . --script tools/playbot.gd -- \
#     --touch --op=<operation or job_b_t_s> [--ghost] [--limit=seconds]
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

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--op="):
			op = argument.substr(5)
		if argument == "--ghost":
			ghost = true
		if argument.begins_with("--limit="):
			limit = float(argument.substr(8))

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
	var health: int = agent.get("health")
	if health < last_health:
		shots_taken += last_health - health
		if hurt.size() < 12:
			hurt.append([snappedf(clock, 0.1), last_health - health])
	last_health = health
	for guard in guards():
		if int(guard.get("state")) == 2 and not seen_alert.has(guard.get_instance_id()):
			seen_alert[guard.get_instance_id()] = true
			if alerts.size() < 8:
				alerts.append({"t": int(clock), "guard": String(guard.name), "gap": snappedf(guard.global_position.distance_to(agent.global_position), 0.1),
					"at": spot(agent.global_position), "crouched": agent.get("crouched"), "sees": guard.get("watching")})

func spot(at: Vector3) -> Array:
	return [snappedf(at.x, 0.1), snappedf(at.z, 0.1)]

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
	for guard in guards():
		var from: Vector3 = guard.global_position
		if from.distance_to(agent.global_position) > 45.0:
			continue
		var facing: Vector3 = guard.get("facing")
		var ahead := Vector2(facing.x, facing.z).normalized()
		for x in range(-28, 29, 1):
			for y in range(-28, 29, 1):
				var off := Vector2(x, y) * 0.5
				var gap := off.length()
				if gap > 14.0:
					continue
				var cone := gap > 0.1 and ahead.dot(off / gap) > 0.45
				var weight := 1.0
				if cone:
					weight = 14.0 if gap < 8.0 else 6.0
				elif gap < 2.0:
					weight = 2.0
				if weight <= 1.0:
					continue
				var cell := Vector2i(roundi((from.x + off.x) / CELL), roundi((from.z + off.y) / CELL))
				if grid.region.has_point(cell):
					grid.set_point_weight_scale(cell, maxf(weight, grid.get_point_weight_scale(cell)))
					weighted.append(cell)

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
func fight() -> bool:
	var camera: Camera3D = agent.get("camera")
	var best: Node3D = null
	# No use firing past what the gun carries: the round just drops.
	var combat: Node = agent.get("combat")
	var near: float = minf(30.0, load("res://scripts/weapons.gd").reach(str(combat.get("weapon_id"))) * float(combat.call("range_factor")))
	for guard in guards():
		if int(guard.get("state")) not in [2, 5] and not ghost:
			continue
		# A man with his hands up is nobody to shoot.
		if guard.get("surrendered") == true:
			continue
		if ghost and guard != mission.call("contract_target"):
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
	quarry = best
	goal_note = "fighting"
	hold(KEY_W, false)
	hold(KEY_SHIFT, false)
	hold(KEY_E, false)
	hold(KEY_A, false)
	# Met at arm's length there is no time for sights: off the hip.
	var hip := near < 4.5 and bool(agent.get("weapon_drawn"))
	hold(KEY_CTRL, not hip)
	mouse(MOUSE_BUTTON_RIGHT, not hip)
	# A man ducked behind cover is a lower mark.
	var chest := best.global_position + Vector3(0, 0.85 if best.get("ducked") == true else 1.25, 0)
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

func goal() -> Vector3:
	var mark: Node3D = mission.call("contract_target")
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
	if trail_in <= 0.0:
		trail_in = 30.0
		trail.append([int(clock), spot(agent.global_position), goal_note])
	if fight():
		return
	var prompt: String = (mission.get("prompt") as Label).text
	var here := agent.global_position
	var close := guards().any(func(guard): return guard.global_position.distance_to(here) < 22.0)
	hold(KEY_CTRL, close)
	hold(KEY_SHIFT, not close and path.size() > 30)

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

	# Hands.
	if "Question him" in prompt and use_in <= 0.0:
		use_in = 0.6
		tap(KEY_E)
		return
	if "Silent takedown" in prompt and (not ghost or mission.call("takedown_target") == chasing_key):
		var mark: Node3D = mission.call("contract_target")
		var on_mark: bool = mark != null and mission.call("takedown_target") == mark
		if not (on_mark and level.has_node("Surveillance")) and use_in <= 0.0:
			use_in = 0.6
			takedowns += 1
			tap(KEY_E)
		return
	if "Photograph him" in prompt and use_in <= 0.0:
		use_in = 0.5
		tap(KEY_E)
		return
	var to := goal()
	var near := Vector2(to.x - here.x, to.z - here.z).length()
	if near < 3.5 and goal_note in ["objective", "exit"] and "[E]" in prompt and not ("takedown" in prompt) and not ("Close the" in prompt) and not ("Open the" in prompt):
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
	if not ghost and back_off(delta):
		return
	var victim: Node3D = null if ghost else prey()
	if victim != null:
		goal_note = "behind " + String(victim.name)
		var spine: Vector3 = victim.get("facing")
		path = route(victim.global_position - Vector3(spine.x, 0, spine.z).normalized() * 0.9)
		replan_in = 0.3
		# Walking is silent and faster than he is; crouching is not.
		hold(KEY_SHIFT, false)
		hold(KEY_CTRL, guards().any(func(other): return other != victim and watched_by(other, agent.global_position)))
		walk(delta)
		return
	replan_in -= delta
	if replan_in <= 0.0:
		replan_in = 1.0
		plan()
	# Let him walk past: stop short of a cone, but not for ever.
	var ahead := false
	for i in [4, 9, 15, 22, 30]:
		if path.size() > i and watched(path[i]):
			ahead = true
	if ghost:
		ahead = false
		hold(KEY_CTRL, false)
		hold(KEY_SHIFT, path.size() > 30)
	if ahead and waited < 25.0 and not watched(here):
		waited += delta
		waiting_total += delta
		hold(KEY_W, false)
		hold(KEY_A, false)
		still_for = 0.0
		return
	if not ahead:
		waited = 0.0
	walk(delta)

# Somebody is making up his mind: get behind something until he gives up.
var hide_for := 0.0
var hides := 0
func back_off(delta: float) -> bool:
	var worried: Node3D = null
	for guard in guards():
		if bool(guard.get("watching")) and float(guard.get("suspicion")) > 0.15 and int(guard.get("state")) != 2:
			worried = guard
	if worried != null and hide_for <= 0.0:
		var here := agent.global_position
		var best := Vector3.INF
		var near := INF
		for ring in [2.0, 3.5, 5.0, 7.0, 9.0, 12.0]:
			for step in 16:
				var at := here + Vector3(ring, 0, 0).rotated(Vector3.UP, TAU * step / 16.0)
				var cell := Vector2i(roundi(at.x / CELL), roundi(at.z / CELL))
				if not grid.region.has_point(cell) or grid.is_point_solid(cell) or (sight(worried, at) and at.distance_to(worried.global_position) < 13.0):
					continue
				var way := route(at)
				if way.is_empty() or way.size() * CELL >= near:
					continue
				near = way.size() * CELL
				best = at
		if best != Vector3.INF:
			hides += 1
			hide_for = 8.0
			path = route(best)
	if hide_for <= 0.0:
		return false
	hide_for -= delta
	goal_note = "hiding"
	hold(KEY_SHIFT, false)
	hold(KEY_CTRL, true)
	hold(KEY_E, false)
	still_for = 0.0
	walk(delta)
	replan_in = 0.0
	return true

func watched_by(guard: Node3D, at: Vector3) -> bool:
	var off := Vector2(at.x - guard.global_position.x, at.z - guard.global_position.z)
	var facing: Vector3 = guard.get("facing")
	return off.length() < 13.0 and Vector2(facing.x, facing.z).normalized().dot(off.normalized()) > 0.5 and sight(guard, at)

var waited := 0.0
var waiting_total := 0.0
# Could he see a crouched man standing there? Asked of the walls, not the map.
func sight(guard: Node3D, at: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(guard.global_position + Vector3(0, 1.55, 0), Vector3(at.x, agent.global_position.y + 0.85, at.z))
	query.exclude = [agent.get_rid(), (guard as CollisionObject3D).get_rid()]
	return agent.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func watched(at: Vector3) -> bool:
	return guards().any(func(guard): return watched_by(guard, at))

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
	var man: Node3D = prey()
	if man == null or not man.has_method("can_hold_up") or not bool(man.call("can_hold_up", false)) \
			or man.global_position.distance_to(agent.global_position) > 4.5 or not sight(man, agent.global_position):
		covering = 0.0
		mouse(MOUSE_BUTTON_RIGHT, false)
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
	var summary: Dictionary = mission.call("security_summary")
	print("BOT ", JSON.stringify({"op": op, "run": load("res://scripts/shuffle.gd").current, "ghost": ghost, "outcome": outcome, "seconds": int(clock), "alerted": summary.get("alerted"), "takedowns": takedowns, "shots": agent.get("combat").get("shots_fired"), "downed": mission.call("security_roster").filter(func(g): return int(g.get("health")) <= 0).size(),
		"guards": mission.call("security_roster").size(), "waited": int(waiting_total), "hides": hides,
		"doors": opened, "picks": picked, "locked_for_him": blocked_doors, "damage": int(shots_taken), "health": agent.get("health"),
		"hip_shots": hip_shots, "hip_hits": hip_hits, "aimed": [aimed_hits, aimed_shots], "misses": misses, "hurt": hurt, "holdups": holdups, "questioned": questioned, "alerts": alerts, "stuck": stuck, "last_goal": goal_note, "end": {"at": spot(agent.global_position), "objective": [mission.get("intel_point").x, mission.get("intel_point").y, mission.get("intel_point").z], "prompt": (mission.get("prompt") as Label).text, "reach": mission.call("can_reach", mission.get("intel_point")), "level": load("res://scripts/progress.gd").lock_rank(), "tail": tail_state()}, "trail": trail}))
	return true

