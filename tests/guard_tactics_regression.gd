extends Node
# Guards by seniority: how they take cover, shout and call for help. Runs a small
# arena with a wall, a stand-in agent and a stand-in mission, driving the guards
# frame by frame so the checks do not depend on the clock.

const Guard = preload("res://scripts/guard.gd")
const PublicZones = preload("res://scripts/public_zones.gd")
const Rank = preload("res://scripts/guard_rank.gd")
const Voice = preload("res://scripts/guard_voice.gd")
const Cover = preload("res://scripts/guard_cover.gd")
const Earshot = preload("res://scripts/noise.gd")
const NightSight = preload("res://scripts/night_sight.gd")
const Doors = preload("res://scripts/doors.gd")
const Routines = preload("res://scripts/guard_routines.gd")
const LampWatch = preload("res://scripts/lamp_watch.gd")
const STEP := 1.0 / 60.0

const AGENT_SOURCE := """extends CharacterBody3D
var controls_enabled := true
var crouched := false
var cover_active := false
var hits := 0
var blending := false
var face_cover := ""
var dazzled := 0.0
func dazzle(strength, _at) -> void:
	dazzled = strength
func blends_in() -> bool:
	return blending
func eye_height() -> float:
	return 1.6
func play_cue(_name) -> void:
	pass
func receive_damage(_amount, _from, _zone) -> void:
	hits += 1
"""
const MISSION_SOURCE := """extends Node
var operation_id := "hotel"
var calls := 0
var recent := false
var alert_announced := false
var last_at := Vector3.ZERO
func notify_security_alert(_source) -> void:
	pass
func raise_external_alarm(_at, _message) -> void:
	pass
func backup_recent() -> bool:
	return recent
func call_backup(_source, at) -> bool:
	calls += 1
	recent = true
	last_at = at
	return true
"""

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("REGRESSION FAIL: " + message)

func _ready() -> void:
	Guard.tactics = true
	check_ranks()
	check_voice()
	await check_arena()
	if failures > 0:
		printerr("GUARD TACTICS REGRESSION FAILED: %d" % failures)
		get_tree().quit(1)
		return
	print("GUARD TACTICS REGRESSION PASSED")
	get_tree().quit(0)

func check_ranks() -> void:
	var cheap := {"rookie": 0, "regular": 0, "veteran": 0, "sergeant": 0}
	var pro := cheap.duplicate()
	for n in 300:
		cheap[Rank.rank_for("Sentry%d" % n, 0.0, "patrol")] += 1
		pro[Rank.rank_for("Sentry%d" % n, 1.0, "patrol")] += 1
	check(cheap["rookie"] > 150 and cheap["veteran"] == 0, "a cheap outfit hires rookies and no veterans (%s)" % cheap)
	check(pro["veteran"] > 150 and pro["rookie"] == 0, "a professional crew is mostly veterans (%s)" % pro)
	check(cheap["regular"] > 20 and pro["regular"] > 20, "ordinary guards are in every crew (%s %s)" % [cheap, pro])
	check(Rank.rank_for("Anyone", 0.5, "heavy") == "sergeant" and Rank.rank_for("CleanerLead", 0.0, "patrol") == "sergeant", "heavies and leads run the others")
	check(Rank.rank_for("Anyone", 1.0, "heavy", "rookie") == "rookie", "a map can name a rank by hand")
	check(Rank.rank_for("Sentry3", 1.0, "patrol", "", true) == "regular", "flat pay keeps everyone ordinary")
	check_individuals(Rank)
	var rookie := Rank.profile("rookie")
	var regular := Rank.profile("regular")
	var veteran := Rank.profile("veteran")
	var sergeant := Rank.profile("sergeant")
	check(float(rookie["notice"]) < float(regular["notice"]) and float(regular["notice"]) < float(veteran["notice"]), "seniority sharpens the eye")
	check(float(rookie["react"]) > float(regular["react"]) and float(regular["react"]) > float(veteran["react"]), "seniority speeds the reaction")
	check(float(rookie["interval"]) == 0.9 and float(regular["interval"]) == 0.9 and float(veteran["interval"]) == 1.0, "juniors keep the trigger busy standing their ground")
	check(float(rookie["hold"]) < float(regular["hold"]) and float(regular["hold"]) < float(veteran["hold"]), "seniority lengthens the hiding")
	check(int(rookie["peeks"]) > int(regular["peeks"]) and int(regular["peeks"]) > int(veteran["peeks"]), "and fewer looks out from behind it")
	check(bool(rookie["approach"]) and not bool(veteran["approach"]) and not bool(sergeant["approach"]) and bool(sergeant["rally"]) and not bool(veteran["rally"]), "rookies go to look, old hands stay put and only sergeants rally")
	var cop := Rank.posture(rookie, "police")
	check(not bool(cop["approach"]) and not bool(cop["advances"]) and int(cop["peeks"]) == 1, "even a green policeman holds and leaves it to SWAT")
	for kind: String in ["swat", "soldier", "gunner", "juggernaut"]:
		var assault := Rank.posture(veteran, kind)
		check(bool(assault["approach"]) and bool(assault["advances"]) and bool(assault["flanks"]) and bool(assault["bounds"]), "%s come forward" % kind)
	check(Rank.posture(veteran, "patrol") == veteran, "plain security keep to their rank")
	for voice: String in ["police", "regular", "veteran", "sergeant"]:
		check(Voice.line(voice, "dug_in", 7, 0) != "", "%s says why he is staying put" % voice)

func check_voice() -> void:
	for rank in Rank.ORDER:
		for situation in ["lamp", "lamp_partner", "halt", "distant", "startle", "cover", "gunfire", "radio", "hit", "mate_down", "answer", "peek"]:
			check(Voice.line(rank, situation, 7, 0) != "", "%s has something to say when: %s" % [rank, situation])
	check(Voice.line("rookie", "gunfire", 3, 0) != Voice.line("sergeant", "gunfire", 3, 0), "a rookie and a sergeant do not shout the same")
	check(Voice.line("rookie", "cover", 3, 0) == Voice.line("rookie", "cover", 3, 0), "the same guard says the same thing the same time")

# A shot from far off stops a man; a second one leaves him in no doubt.
func check_far_shots(arena: Node3D, agent: CharacterBody3D) -> void:
	agent.global_position = Vector3(0, 0.05, -6.0)
	var far := add_guard(arena, "FarEars", "rookie", Vector3(0, 0.05, 30.0))
	var shot := Earshot.GUNSHOT
	check(Earshot.emit(arena, agent.global_position, shot, true) == 1 and int(far.get("state")) == Guard.GuardState.PATROL and far.listening > 0.0, "the first far shot only makes him listen")
	check(far.speech.text != "", "and wonder aloud")
	Earshot.emit(arena, agent.global_position, shot, true)
	check(int(far.get("state")) == Guard.GuardState.COVER and far.shots_heard == 2, "the second sends him to cover")
	drive(far, 8.0, func() -> bool: return far.radioed)
	check(far.radioed, "and onto the radio")
	far.free()
	var deaf := add_guard(arena, "OutOfRange", "regular", Vector3(0, 0.05, 80.0))
	check(Earshot.emit(arena, agent.global_position, shot, true) == 0, "beyond its carry a shot is nothing")
	deaf.free()

# In the dark a still man is nobody; a moving one is challenged and, if he
# keeps moving, found out.
func check_shapes(arena: Node3D, agent: CharacterBody3D) -> void:
	var lamp := OmniLight3D.new()
	lamp.omni_range = 5.0
	lamp.position = Vector3(400, 3, 400)
	arena.add_child(lamp)
	arena.remove_meta("light_sources")
	agent.global_position = Vector3(10.0, 0.05, -4.0)
	var post := add_guard(arena, "Sentry", "regular", Vector3(10.0, 0.05, 6.0))
	post.facing = Vector3.FORWARD
	await get_tree().physics_frame
	await get_tree().physics_frame
	agent.velocity = Vector3.ZERO
	check(not bool(post.call("sees_player")) and not bool(post.call("sees_shape")), "keeping still in the dark he is not there")
	# Creeping right up to his back in the dark, moving all the way into contact.
	for low in [false, true]:
		for gap in [0.641, 1.0, 1.25]:
			agent.global_position = post.global_position - post.facing * gap
			agent.velocity = post.facing * 2.0
			agent.set("crouched", low)
			await get_tree().physics_frame
			await get_tree().physics_frame
			check(not bool(post.call("sees_shape")) and not bool(post.call("sees_player")) and bool(post.call("open_to_takedown", agent.global_position)),
				"moving %.3f m behind him in the dark (crouched %s) he can be knocked out" % [gap, low])
	agent.set("crouched", false)
	agent.velocity = Vector3.ZERO
	# Crouching in the shadow counts whether they are on their round, hunting or shooting.
	for case in [[Guard.GuardState.PATROL, 2.8, "on the round"], [Guard.GuardState.SEARCH, 4.3, "searching"], [Guard.GuardState.ALERT, 7.0, "in a fight"]]:
		agent.global_position = Vector3(10.0, 0.05, 6.0 - float(case[1]))
		await get_tree().physics_frame
		await get_tree().physics_frame
		post.set("state", case[0])
		agent.crouched = false
		var upright := bool(post.call("sees_player"))
		agent.crouched = true
		check(upright and not bool(post.call("sees_player")), "crouched in the dark he is harder to see %s" % case[2])
		agent.crouched = false
	post.set("state", Guard.GuardState.PATROL)
	agent.global_position = Vector3(10.0, 0.05, -4.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	agent.velocity = Vector3(1.5, 0, 0)
	check(bool(post.call("sees_shape")), "moving, he is a shape")
	post.call("advance_exposed", STEP, false)
	check(int(post.get("state")) == Guard.GuardState.SEARCH and post.speech.text != "" and not post.ever_alerted, "the shape is challenged, not yet raised as an intruder")
	for i in int(20.0 / STEP):
		post.call("advance_exposed", STEP, false)
		if post.ever_alerted:
			break
	check(post.ever_alerted, "one that keeps moving is found out")
	agent.velocity = Vector3.ZERO
	post.free()
	lamp.free()
	arena.remove_meta("light_sources")

func box(host: Node3D, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = size
	shape.shape = volume
	body.add_child(shape)
	body.position = at
	host.add_child(body)

func script_from(source: String) -> GDScript:
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	return script

const DRESSED_SOURCE := """extends CharacterBody3D
var disguise := {}
var controls_enabled := true
var crouched := false
var health := 100
func disguised() -> bool:
	return not disguise.is_empty()
func in_public_zone() -> bool:
	return false
func blends_in() -> bool:
	return disguised()
func eye_height() -> float:
	return 1.6
func play_cue(_name) -> void:
	pass
"""

func make_arena() -> Node3D:
	var arena := Node3D.new()
	add_child(arena)
	box(arena, Vector3(40, 0.2, 40), Vector3(0, -0.1, 0))
	box(arena, Vector3(3, 2.5, 0.4), Vector3(0, 1.25, 0))
	var agent := CharacterBody3D.new()
	agent.name = "Agent"
	agent.set_script(script_from(AGENT_SOURCE))
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	collider.shape = capsule
	collider.position.y = 0.9
	agent.add_child(collider)
	agent.position = Vector3(0, 0.05, -6.0)
	arena.add_child(agent)
	var mission := Node.new()
	mission.name = "Mission"
	mission.set_script(script_from(MISSION_SOURCE))
	arena.add_child(mission)
	return arena

func add_guard(arena: Node3D, guard_name: String, rank: String, at: Vector3) -> CharacterBody3D:
	var guard := CharacterBody3D.new()
	guard.name = guard_name
	guard.set_script(load("res://scripts/guard.gd"))
	guard.set("rank", rank)
	guard.position = at
	arena.add_child(guard)
	guard.set_physics_process(false)
	guard.rng.seed = 11
	return guard

# Runs one guard for a number of fixed steps, stopping early when "until" is true.
func drive(guard: CharacterBody3D, seconds: float, until: Callable = Callable()) -> void:
	for i in int(seconds / STEP):
		guard._physics_process(STEP)
		if until.is_valid() and bool(until.call()):
			return

# The duel bench: a guard alerted at 5 m in the open (his sight is short) against an agent standing
# still. Seniority must show in how soon and how often he hits.
# The agent's own eyes in the dark: the map of what the lamps leave lit.
func check_night_sight() -> void:
	var burning := [Vector3(0.0, 0.0, 4.0), Vector3(20.0, 0.0, 2.0)]
	var area := NightSight.lit_area(burning)
	var image := NightSight.lit_map(burning, area)
	var lit := func(x: float, z: float) -> bool:
		var spot := (Vector2(x, z) - area.position) / area.size * Vector2(image.get_size())
		return image.get_pixelv(Vector2i(spot)).r > 0.5
	check(lit.call(0.0, 0.0) and lit.call(3.5, 0.0) and lit.call(20.0, 1.5), "the floor under a lamp stays in plain view")
	check(not lit.call(10.0, 0.0) and not lit.call(3.5, 3.5), "the floor between lamps does not")
	check(Earshot.heard_at(16.0) > 16 and Earshot.heard_at(5.0) == 5, "a loud gun is quoted further than its figure, a suppressed one is not")

# A lamp goes dark: the man who sees it goes, and takes another with him.
func check_lamp_watch(arena: Node3D, agent: CharacterBody3D) -> void:
	agent.global_position = Vector3(-30, 0.05, -30)
	var lamp := OmniLight3D.new()
	lamp.omni_range = 7.0
	lamp.light_energy = 2.0
	lamp.position = Vector3(10, 3, -4)
	arena.add_child(lamp)
	var first := add_guard(arena, "Near", "regular", Vector3(10, 0.05, 6.0))
	first.facing = Vector3.FORWARD
	var second := add_guard(arena, "Mate", "veteran", Vector3(14.0, 0.05, 10.0))
	second.facing = Vector3.BACK
	var watch: Node = LampWatch.new()
	arena.add_child(watch)
	watch.set_physics_process(false)
	watch.watch(arena)
	await get_tree().physics_frame
	await get_tree().physics_frame
	watch.step(5.0)
	check(int(first.get("state")) == Guard.GuardState.PATROL, "a burning lamp is nobody's business")
	lamp.visible = false
	watch.step(0.5)
	check(int(first.get("state")) == Guard.GuardState.PATROL, "nor is a flicker")
	watch.step(1.5)
	check(int(first.get("state")) == Guard.GuardState.SEARCH and int(second.get("state")) == Guard.GuardState.SEARCH, "a lamp gone out brings two men")
	check(first.speech.text != "" and second.speech.text != "" and not first.ever_alerted, "they talk about it, without raising the alarm")
	check(first.cautious and first.search_linger > 0.0, "and go slowly, to look around")
	first.set("state", Guard.GuardState.PATROL)
	watch.step(5.0)
	check(int(first.get("state")) == Guard.GuardState.PATROL, "the same outage is only answered once")
	watch.free()
	first.free()
	second.free()
	lamp.free()
	arena.remove_meta("light_sources")

# Off duty: a chat, a smoke, a change of round and a door left open.
func check_routines(arena: Node3D, agent: CharacterBody3D) -> void:
	agent.global_position = Vector3(-30, 0.05, -30)
	var first := add_guard(arena, "Talker", "regular", Vector3(10, 0.05, 6.0))
	var second := add_guard(arena, "Listener", "veteran", Vector3(12.0, 0.05, 6.0))
	var doors: Node3D = Doors.new()
	arena.add_child(doors)
	doors.set("player", agent)
	doors.call("setup", [{"at": [10, 0, -4], "width": 1.6, "label": "Store", "lock": "key", "key": "store"}])
	var routines: Node = Routines.new()
	routines.doors = doors
	arena.add_child(routines)
	routines.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	routines.step(0.2)
	check(routines.task_of(first) == "chat" and first.easy_time > 0.0 and second.easy_time > 0.0, "two who meet stop to talk")
	for i in 40:
		routines.step(0.25)
	check(routines.task_of(first) == "" and first.easy_time == 0.0, "and then get back to it")
	routines.step(0.2)
	check(routines.task_of(first) == "", "not again straight away")
	routines.begin_smoke(first)
	first.body.animate_pose(0.1, 0.0, false, false)
	check(first.body.cigarette != null and first.easy_time > 0.0, "a smoke is a lit cigarette and a man standing still")
	first.call("enter_alert", true)
	routines.step(0.2)
	check(routines.task_of(first) == "" and first.body.cigarette == null and not first.body.smoking, "an alarm ends it at once")
	first.set("state", Guard.GuardState.PATROL)
	first.ever_alerted = false
	first.suspicion = 0.0
	first.patrol_points = [Vector3(10, 0, 6), Vector3(10, 0, 8)] as Array[Vector3]
	second.patrol_points = [Vector3(20, 0, 6), Vector3(20, 0, 8)] as Array[Vector3]
	routines.begin_relief(first, second)
	for i in 30:
		routines.step(0.25)
	check(first.patrol_points[0].x == 20.0 and second.patrol_points[0].x == 10.0, "a relief swaps the two rounds")
	var door: Dictionary = doors.door_named("Store")
	first.global_position = Vector3(10, 0.05, 2.0)
	second.global_position = Vector3(30, 0.05, 30)
	first.facing = Vector3.FORWARD
	door["locked"] = false
	door["by_player"] = true
	door["open"] = 1.0
	await get_tree().physics_frame
	for i in 14:
		routines.step(0.25)
	check(routines.task_of(first) == "door" and int(first.state) == Guard.GuardState.SEARCH and first.speech.text != "", "a locked door standing open is looked into")
	first.global_position = Vector3(10, 0.05, -2.8)
	routines.step(0.25)
	check(not door["by_player"] and door["locked"], "and shut and locked again")
	routines.free()
	doors.free()
	first.free()
	second.free()

const DUEL_SECONDS := 12.0
const DUEL_RUNS := 6

func duel(arena: Node3D, agent: CharacterBody3D, rank: String, seed_value: int) -> Dictionary:
	agent.global_position = Vector3(14.0, 0.05, -2.5)
	agent.set("hits", 0)
	var shooter := add_guard(arena, "Duel%s%d" % [rank, seed_value], rank, Vector3(14.0, 0.05, 2.5))
	shooter.rng.seed = seed_value
	# The bench compares ranks, so it takes the rank's own figures: outside flat
	# pay every guard rolls his around them, enough to swap two close ranks.
	shooter.set("profile", Rank.profile(rank))
	await get_tree().physics_frame
	await get_tree().physics_frame
	shooter.call("enter_alert", true)
	var first := -1.0
	var elapsed := 0.0
	while elapsed < DUEL_SECONDS:
		shooter._physics_process(STEP)
		elapsed += STEP
		if first < 0.0 and int(agent.get("hits")) > 0:
			first = elapsed
	var result := {"first": first if first >= 0.0 else DUEL_SECONDS, "hits": int(agent.get("hits"))}
	shooter.free()
	return result

func check_duels(arena: Node3D, agent: CharacterBody3D) -> void:
	var table := {}
	for rank in Rank.ORDER:
		var first := 0.0
		var hits := 0.0
		for run in DUEL_RUNS:
			var outcome: Dictionary = await duel(arena, agent, rank, 100 + run * 7)
			first += float(outcome["first"])
			hits += float(outcome["hits"])
		table[rank] = {"first": first / DUEL_RUNS, "hits": hits / DUEL_RUNS}
	print("DUEL BENCH (5 m, open ground, %d s): %s" % [int(DUEL_SECONDS), table])
	check(float(table["rookie"]["hits"]) > 0.0, "even a rookie can hit a man standing still")
	check(float(table["veteran"]["first"]) < float(table["rookie"]["first"]), "a veteran gets the first hit in sooner than a rookie")
	check(float(table["veteran"]["hits"]) > float(table["rookie"]["hits"]), "a veteran hits more often than a rookie")
	check(float(table["sergeant"]["hits"]) >= float(table["regular"]["hits"]), "a sergeant is no worse a shot than a regular")
	check(float(table["veteran"]["hits"]) < 30.0, "and nobody is a machine gun")
	# The bench fires hundreds of tracers in no time; let their timers run out here.
	await get_tree().create_timer(2.0).timeout

# Out of the lamplight he is seen from closer and made out more slowly; a torch
# or a lit lamp takes that away.
# Walked right up to from behind, the two bodies all but touching: he has seen
# nothing and can be knocked out. At his shoulder he does feel somebody there.
func check_at_his_back(arena: Node3D, agent: CharacterBody3D) -> void:
	var home := agent.global_position
	var man := add_guard(arena, "AtHisBack", "regular", Vector3(-12.0, 0.05, 12.0))
	man.facing = Vector3.FORWARD
	await get_tree().physics_frame
	for gap in [0.641, 0.9, 1.25]:
		agent.global_position = man.global_position - man.facing * gap
		await get_tree().physics_frame
		await get_tree().physics_frame
		check(not bool(man.call("sees_player")), "%.3f m behind him the agent is not seen" % gap)
	agent.global_position = man.global_position + Vector3(0.641, 0, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(bool(man.call("sees_player")), "pressed against his shoulder he notices")
	man.free()
	agent.global_position = home
	await get_tree().physics_frame

# A man sent to look at a noise keeps his eyes on the spot and glances to either
# side: whoever threw it can walk up behind him.
func check_looking_into_it(arena: Node3D, agent: CharacterBody3D) -> void:
	var home := agent.global_position
	agent.global_position = Vector3(30.0, 0.05, 30.0)
	var man := add_guard(arena, "LookingIntoIt", "regular", Vector3(-12.0, 0.05, 12.0))
	man.facing = Vector3.FORWARD
	await get_tree().physics_frame
	man.hear_noise(man.global_position + Vector3(0, 0, -0.3))
	man.advance_search(0.1, man.global_position)
	var arrived: Vector3 = man.facing
	var widest := 0.0
	var seconds := 0.0
	var behind := true
	while man.state == Guard.GuardState.SEARCH and seconds < 30.0:
		man.advance_search(0.1, man.global_position)
		seconds += 0.1
		widest = maxf(widest, arrived.angle_to(man.facing))
		behind = behind and man.open_to_takedown(man.global_position - arrived * 1.0)
	check(seconds >= 6.0, "he spends a while over it (%.1f s)" % seconds)
	check(widest > 0.3 and widest < 0.8, "he glances aside without turning round (%.2f rad)" % widest)
	check(behind, "his back stays open for as long as he looks")
	man.free()
	agent.global_position = home
	await get_tree().physics_frame

func check_darkness(arena: Node3D, agent: CharacterBody3D) -> void:
	var Darkness: Script = load("res://scripts/darkness.gd")
	var lamp := OmniLight3D.new()
	lamp.omni_range = 5.0
	lamp.position = Vector3(400, 3, 400)
	arena.add_child(lamp)
	arena.remove_meta("light_sources")
	check(Darkness.covers(arena, Vector3.ZERO) and not Darkness.covers(arena, Vector3(402, 0, 400)), "away from every lamp is shadow, under one is not")
	lamp.visible = false
	check(Darkness.covers(arena, Vector3(402, 0, 400)), "a lamp that is out leaves the spot dark")
	check(is_equal_approx(Darkness.reach(5.5, true), 3.3) and is_equal_approx(Darkness.reach(5.5, false), 5.5) and is_equal_approx(Darkness.reach(2.0, true), 2.0), "darkness shortens sight, but not at arm's length")
	lamp.visible = true
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 4.0, 4.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(401, 2, 400)
	arena.add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(Darkness.covers(arena, Vector3(402, 0, 400)), "a lamp behind a wall lights nothing")
	check(not Darkness.covers(arena, Vector3(400.2, 0, 400)), "and still lights its own side")
	wall.free()
	lamp.free()
	arena.remove_meta("light_sources")

# A torch finds a crouched man further off than the naked eye, and only in its beam.
func check_torch(arena: Node3D, agent: CharacterBody3D) -> void:
	var home := agent.global_position
	# One lamp far away: everywhere else in the arena is dark.
	var lamp := OmniLight3D.new()
	lamp.omni_range = 5.0
	lamp.position = Vector3(400, 3, 400)
	arena.add_child(lamp)
	arena.remove_meta("light_sources")
	var bearer := add_guard(arena, "Torchman", "regular", Vector3(10.0, 0.05, 4.0))
	agent.global_position = Vector3(10.0, 0.05, -3.0)
	agent.set("crouched", true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	bearer.facing = Vector3.FORWARD
	bearer.torch.lit = false
	check(not bool(bearer.call("sees_player")), "a crouched man seven metres off is not seen in the dark")
	bearer.torch.lit = true
	check(bool(bearer.call("sees_player")) and bool(bearer.call("torch_on_agent")), "the torch beam finds him")
	check(not bool(bearer.call("torch_flushes")), "at seven metres it does not flush him out of his crouch")
	agent.global_position = Vector3(10.0, 0.05, -1.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(bool(bearer.call("torch_flushes")), "five metres down the beam he is caught")
	agent.global_position = Vector3(10.0, 0.05, -7.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(not bool(bearer.call("sees_player")), "eleven metres off in the dark the beam is too thin to find him")
	agent.global_position = Vector3(10.0, 0.05, -3.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	bearer.body.torch_out = true
	for i in range(40):
		bearer.body.animate_pose(1.0 / 60.0, 0.0, false, false)
	bearer.torch.follow(bearer.body.torch_hand())
	var lens: Vector3 = bearer.torch.global_position - bearer.global_position
	check(bearer.torch.global_position.distance_to(bearer.body.torch_hand()) < 0.2 and lens.y > 0.9 and lens.y < 1.3, "the torch is in his hand, not on his shoulder (%.2f m up)" % lens.y)
	bearer.facing = Vector3.RIGHT
	check(not bool(bearer.call("torch_on_agent")), "a beam pointed elsewhere finds nothing")
	bearer.torch.advance(1.0, false, false, agent.global_position)
	check(not bearer.torch.lit and not bearer.torch.visible, "a fallen guard's torch goes out")
	agent.set("crouched", false)
	bearer.free()
	agent.global_position = home
	await get_tree().physics_frame

# Public ground on a real map: the lobby is open to anyone, the offices and booths are not.
	lamp.free()
	arena.remove_meta("light_sources")

func check_zones() -> void:
	var map: Dictionary = preload("res://scripts/level_map.gd").read("res://data/maps/hotel.json")
	var open: Array = map.get("public", [])
	var closed: Array = map.get("private", [])
	check(PublicZones.covers(open, closed, Vector3(0, 0, 0)), "the hotel lobby is public")
	check(not PublicZones.covers(open, closed, Vector3(-14, 0, -9)), "the manager's office is not")
	check(not PublicZones.covers(open, closed, Vector3(-23, 0, 60)), "nor is the gatehouse inside the public drive")

# Someone who blends in is looked past, until the guard has heard an alarm.
func check_blending(arena: Node3D, agent: CharacterBody3D) -> void:
	var home := agent.global_position
	var doorman := add_guard(arena, "Doorman", "regular", Vector3(10.0, 0.05, 4.0))
	agent.global_position = Vector3(10.0, 0.05, 0.5)
	await get_tree().physics_frame
	await get_tree().physics_frame
	doorman.facing = Vector3.FORWARD
	agent.set("blending", true)
	check(bool(doorman.call("sees_player")) and bool(doorman.call("passes_as_public")), "a guest in a public place is seen but passes")
	drive(doorman, 1.0)
	check(float(doorman.get("suspicion")) == 0.0 and int(doorman.get("state")) == Guard.GuardState.PATROL, "and draws no suspicion")
	# A face that has been described is placed by men who should know it.
	var Known := preload("res://scripts/reputation.gd")
	Known.ensure()
	var kept_face := Known.face
	Known.face = 3
	check(not bool(doorman.call("passes_as_public")), "a well known face does not pass, even where anyone may be")
	agent.set("face_cover", "beard+wig+glasses")
	check(bool(doorman.call("passes_as_public")), "enough false face and he is just a guest again")
	agent.set("face_cover", "")
	Known.face = 1
	check(bool(doorman.call("passes_as_public")), "once seen, only a sergeant would place him")
	Known.face = kept_face
	doorman.facing = Vector3.FORWARD
	agent.set("blending", false)
	drive(doorman, 0.5)
	check(float(doorman.get("suspicion")) > 0.0, "acting oddly gets noticed")
	agent.set("blending", true)
	doorman.ever_alerted = true
	check(not bool(doorman.call("passes_as_public")), "after an alarm there is no blending in")
	agent.set("blending", false)
	doorman.free()
	agent.global_position = home
	await get_tree().physics_frame

func check_arena() -> void:
	var arena := make_arena()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var agent: CharacterBody3D = arena.get_node("Agent")
	var mission: Node = arena.get_node("Mission")
	await check_at_his_back(arena, agent)
	await check_looking_into_it(arena, agent)
	await check_darkness(arena, agent)
	await check_torch(arena, agent)
	check_zones()
	await check_blending(arena, agent)
	var start := Vector3(-3.2, 0.05, -0.5)

	# Cover: somewhere the agent cannot see, reachable on foot.
	var probe := add_guard(arena, "Probe", "regular", start)
	var found := Cover.find(probe, agent.global_position, 7.0)
	check(not found.is_empty(), "there is cover behind the wall")
	if not found.is_empty():
		var space := probe.get_world_3d().direct_space_state
		check(Cover.hidden_from(space, [], agent.global_position, found["cover"]), "the cover really hides him")
		check(found["cover"].distance_to(agent.global_position) >= start.distance_to(agent.global_position) - 1.0, "he never runs at the shooter to hide")
	probe.free()

	# Squadmates do not pile into the same hole, and a veteran can be sent round to the side.
	var first_man := add_guard(arena, "FirstMan", "regular", start)
	check(bool(first_man.call("take_cover", agent.global_position, false)), "the first man finds cover")
	var second_man := add_guard(arena, "SecondMan", "regular", start + Vector3(0.4, 0, 0))
	var other := Cover.find(second_man, agent.global_position, 7.0)
	check(not other.is_empty() and other["cover"].distance_to(first_man.cover_point) >= Cover.TAKEN_GAP, "the second man picks another spot than the first")
	first_man.free()
	second_man.free()
	var wing := add_guard(arena, "Wing", "veteran", start)
	var around := Cover.find(wing, agent.global_position, 7.0, INF, true)
	check(not around.is_empty(), "there is cover to the side too")
	if not around.is_empty():
		var now := Vector2(start.x - agent.global_position.x, start.z - agent.global_position.z).normalized()
		var then := Vector2(around["cover"].x - agent.global_position.x, around["cover"].z - agent.global_position.z).normalized()
		check(absf(now.cross(then)) >= Cover.FLANK_ANGLE, "a flank is a different angle on the threat")
	check(not bool(Rank.profile("veteran")["flanks"]) and bool(Rank.posture(Rank.profile("veteran"), "swat")["flanks"]), "security do not flank; SWAT do")
	wing.free()
	# Under fire a guard looks across the room, so he does not crouch in plain view of someone 15 m off.
	var watcher := add_guard(arena, "Watcher", "regular", Vector3(10.0, 0.05, 6.0))
	watcher.set("state", Guard.GuardState.ALERT)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(watcher.call("sees_player") as bool, "a lit man across the room is seen by an alert guard")
	var lamp := OmniLight3D.new()
	lamp.omni_range = 5.0
	lamp.position = Vector3(400, 3, 400)
	arena.add_child(lamp)
	arena.remove_meta("light_sources")
	check(not (watcher.call("sees_player") as bool), "the same man in the dark is not")
	lamp.free()
	arena.remove_meta("light_sources")
	watcher.free()

	# A regular alerted in the open ducks behind cover rather than standing and firing.
	var regular := add_guard(arena, "Regular", "regular", start)
	regular.call("enter_alert", true)
	drive(regular, 3.0, func() -> bool: return int(regular.get("state")) == Guard.GuardState.COVER)
	check(int(regular.get("state")) == Guard.GuardState.COVER, "an alerted guard takes cover")
	check(regular.speech.visible and regular.speech.text != "", "he shouts as he goes")
	drive(regular, 4.0, func() -> bool: return int(regular.get("tactic")) == Guard.Tactic.HOLD)
	check(int(regular.get("tactic")) == Guard.Tactic.HOLD and regular.global_position.distance_to(regular.cover_point) < 0.6, "he gets there (%s tactic %d at %s cover %s)" % [regular.state, regular.tactic, regular.global_position, regular.cover_point])
	check(agent.hits == 0, "nobody was shot while he was ducking")
	check(not (regular.call("sees_player") as bool), "and now he cannot see the agent")

	# The radio: keyed after a moment, and only a finished call brings backup.
	drive(regular, 3.0, func() -> bool: return regular.keying)
	check(regular.keying and regular.status.text.contains("CALLING"), "he keys the radio from cover")
	check(int(mission.get("calls")) == 0, "a call is not through until it finishes")
	regular.call("receive_hit_from", 1, Vector3.ZERO)
	check(not regular.keying and int(regular.health) == 2, "being hit cuts the call off")
	drive(regular, 6.0, func() -> bool: return int(mission.get("calls")) > 0)
	check(int(mission.get("calls")) == 1 and regular.radioed, "he gets the call out afterwards")
	check(mission.get("last_at").distance_to(agent.global_position) < 1.0, "backup is sent to where the agent was")

	# Rest of the routine: leans out to shoot a few times, then goes to look.
	drive(regular, 20.0, func() -> bool: return int(regular.get("state")) == Guard.GuardState.SEARCH)
	check(int(regular.get("state")) == Guard.GuardState.SEARCH and regular.cautious, "after hiding he goes to look, carefully")
	regular.free()

	# Blind fire: seniority decides who sprays over the cover; it never hurts.
	check(int(Rank.profile("regular")["blind"]) == 0 and int(Rank.profile("rookie")["blind"]) >= 1 and int(Rank.profile("sergeant")["blind"]) > int(Rank.profile("veteran")["blind"]), "rookies panic, regulars hold, sergeants suppress")
	var spray := add_guard(arena, "Spray", "veteran", start)
	spray.call("enter_alert", true)
	drive(spray, 4.0, func() -> bool: return int(spray.get("tactic")) == Guard.Tactic.HOLD)
	var before: int = agent.hits
	drive(spray, 6.0, func() -> bool: return int(spray.get("blind_shots")) >= 2)
	check(int(spray.get("blind_shots")) >= 1, "a veteran in cover fires blind at where the agent was (%d)" % int(spray.get("blind_shots")))
	# Each man rolls his own figures, so he may also get a real look at the
	# agent and aim a shot: every hit must be one of those, none a blind one.
	check(agent.hits - before == int(spray.get("shots_hit")), "blind fire never hits")
	spray.free()
	var calm := add_guard(arena, "Calm", "regular", start)
	calm.call("enter_alert", true)
	drive(calm, 10.0, func() -> bool: return int(calm.get("tactic")) == Guard.Tactic.HOLD)
	drive(calm, 3.0)
	check(int(calm.get("blind_shots")) == 0, "a regular keeps his head down")
	calm.free()

	# Old hands sit side-on to low cover; a rookie only turns to it to stick
	# the gun over the top.
	var sill := Vector3(300.0, 0.0, 300.0)
	box(arena, Vector3(2.0, 1.0, 0.4), sill + Vector3(0, 0.5, 0))
	for rank: String in ["veteran", "rookie"]:
		var man := add_guard(arena, "Sill" + rank, rank, sill + Vector3(0, 0.05, 0.75))
		man.set_physics_process(false)
		man.set("facing", Vector3.FORWARD)
		man.rotation.y = 0.0
		man.set("threat", sill + Vector3(0, 0, -8.0))
		await get_tree().physics_frame
		await get_tree().physics_frame
		var rig: Node3D = man.get("body")
		check((man.call("cover_way") as Vector3).dot(Vector3.FORWARD) > 0.95, "he feels the cover in front of him")
		for i in 40:
			man.call("press_into_cover", 0.05, true, false)
		var veteran := rank == "veteran"
		check(bool(rig.get("cover_armed")) == veteran and (absf(rig.rotation.y) > 1.0) == veteran, "%s sits %s" % [rank, "side-on" if veteran else "facing it"])
		man.set("blind_left", 1)
		man.set("blind_clock", 0.1)
		man.call("press_into_cover", 0.05, true, false)
		check(bool(rig.get("cover_armed")) and bool(rig.get("blind_firing")), "%s lifts the gun over before firing blind" % rank)
		man.set("blind_left", 0)
		man.call("press_into_cover", 0.05, false, false)
		check(not bool(rig.get("cover_armed")) and not bool(rig.get("blind_firing")), "and lets go of the cover when he stands")
		man.free()
	# SWAT dig a man out: a stun grenade once he has sat in cover a moment, and
	# nothing while he is on the move.
	var yard := Vector3(300.0, 0.0, 340.0)
	box(arena, Vector3(30.0, 0.2, 30.0), yard + Vector3(0, -0.1, 0))
	var digger := add_guard(arena, "Digger", "regular", yard + Vector3(0, 0.05, 10.0))
	digger.set_physics_process(false)
	digger.set("kind", "swat")
	var mortar := preload("res://scripts/heavy_arms.gd").new()
	digger.add_child(mortar)
	mortar.setup(digger, "flash")
	mortar.rest = 0.0
	var quarry := arena.get_node("Agent") as CharacterBody3D
	var was := quarry.global_position
	quarry.global_position = yard + Vector3(0, 0.05, 0)
	digger.set("state", Guard.GuardState.COVER)
	digger.set("threat", quarry.global_position)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for i in 20:
		mortar.advance(0.2)
	check(get_tree().get_nodes_in_group("ordnance").is_empty(), "nothing is thrown at a man in the open")
	quarry.set("cover_active", true)
	mortar.advance(1.0)
	check(get_tree().get_nodes_in_group("ordnance").is_empty(), "nor the moment he ducks")
	mortar.advance(2.0)
	var thrown := get_tree().get_nodes_in_group("ordnance")
	check(thrown.size() == 1 and digger.speech.text == "FLASH OUT!", "dug in, he gets a stun grenade and a warning")
	if thrown.size() == 1:
		var can: Node = thrown[0]
		var unhurt := int(quarry.get("hits"))
		can.set_physics_process(false)
		can.call("_physics_process", 1.0)
		check(float(quarry.get("dazzled")) == 0.0, "there is time to move before it goes off")
		can.call("_physics_process", 1.2)
		check(float(quarry.get("dazzled")) > 0.7 and int(quarry.get("hits")) == unhurt, "it blinds and does not wound (%.2f)" % float(quarry.get("dazzled")))
	await get_tree().process_frame
	digger.set("tactic", Guard.Tactic.HOLD)
	digger.set("hold_timer", 3.0)
	digger.call("rush")
	check(float(digger.get("hold_timer")) == 0.0, "and the assault men come on")
	# Left unseen behind it, they stop waiting and come round, two at a time.
	var squad: Array = [digger]
	for i in 2:
		var mate := add_guard(arena, "Digger%d" % i, "regular", yard + Vector3(2.0 * (i + 1), 0.05, 10.0))
		mate.set("kind", "swat")
		mate.set("state", Guard.GuardState.COVER)
		squad.append(mate)
	for mate in squad:
		mate.add_to_group("field_security")
		mate.set("health", 4)
		mate.set("tactic", Guard.Tactic.HOLD)
		mate.set("threat", quarry.global_position)
	check(not bool(squad[0].call("wants_to_push", 1.0, false)), "not straight away")
	check(bool(squad[0].call("wants_to_push", Guard.PUSH_AFTER, false)), "a man dug in out of sight is gone after")
	check(bool(squad[1].call("wants_to_push", Guard.PUSH_AFTER + 1.0, false)), "by a second man too")
	check(not bool(squad[2].call("wants_to_push", Guard.PUSH_AFTER + 1.0, false)), "while the third covers")
	squad[0].call("advance_push", 1.0 / 30.0, false)
	var heading: Vector3 = squad[0].velocity
	var toward: Vector3 = (quarry.global_position - squad[0].global_position) * Vector3(1, 0, 1)
	check(heading.length() > 1.0 and heading.normalized().dot(toward.normalized()) > 0.7 and squad[0].get("weapon_up") == true, "gun up, he closes the distance")
	squad[1].set("pushing", false)
	squad[2].set("dug_watch", 0.0)
	check(not bool(squad[2].call("wants_to_push", Guard.PUSH_AFTER + 1.0, true)), "a man who can see him has no need to move")
	squad[2].set("kind", "police")
	check(not bool(squad[2].call("wants_to_push", Guard.PUSH_AFTER + 1.0, false)), "police hold and wait")
	squad[2].free()
	squad[1].free()
	quarry.set("cover_active", false)
	quarry.set("dazzled", 0.0)
	quarry.global_position = was
	digger.free()

	check(float(Rank.profile("rookie")["duck_at"]) < float(Rank.profile("veteran")["duck_at"]), "a rookie stays up longer after his shots")

	# After the alarm the whole site is on edge.
	var edgy := add_guard(arena, "Edgy", "regular", start)
	check(is_equal_approx(float(edgy.call("on_edge")), 1.0), "before any alarm guards are at normal sharpness")
	mission.set("alert_announced", true)
	check(float(edgy.call("on_edge")) > 1.2, "after the alarm guards notice more")
	mission.set("alert_announced", false)
	edgy.free()

	# The agent is nowhere near: the guard has eyes only for the body.
	agent.global_position = Vector3(18, 0.05, -18.0)
	# The man who finds a body stays by it for a while.
	var victim := add_guard(arena, "Victim", "regular", Vector3(-6.0, 0.05, 4.0))
	victim.set("health", 0)
	var finder := add_guard(arena, "Finder", "regular", Vector3(-6.0, 0.05, 6.5))
	finder.set("facing", Vector3(0, 0, -1))
	drive(finder, 6.0, func() -> bool: return float(finder.get("scene_remaining")) > 0.0)
	check(float(finder.get("scene_remaining")) > 0.0, "he calls it in and takes a post by the body")
	drive(finder, 8.0)
	check(finder.global_position.distance_to(victim.global_position) < 4.0, "he is still by the body a while later (%.1f m)" % finder.global_position.distance_to(victim.global_position))
	finder.free()
	victim.free()

	# A round too worn to wound still tells him he is being shot at.
	var grazed := add_guard(arena, "Grazed", "regular", start)
	var whole := int(grazed.get("health"))
	grazed.call("receive_zone_hit", 0, preload("res://scripts/hit_zones.gd").Zone.TORSO, Vector3.FORWARD)
	check(int(grazed.get("health")) == whole and int(grazed.get("state")) != Guard.GuardState.PATROL, "a hit too soft to wound still alerts him")
	grazed.free()

	# A calm patrol stands about part way along its round, long enough to be caught.
	var stroller := add_guard(arena, "Stroller", "regular", start)
	var round: Array[Vector3] = [start, start + Vector3(40.0, 0.0, 0.0)]
	stroller.patrol_points = round
	stroller.waypoint = 1
	stroller.breathers = 0
	stroller.walked = 0.0
	var stood := 0.0
	var longest := 0.0
	for tick in range(60 * 30):
		stroller.call("patrol", 1.0 / 60.0)
		if Vector2(stroller.velocity.x, stroller.velocity.z).length() < 0.01:
			stood += 1.0 / 60.0
			longest = maxf(longest, stood)
		else:
			stood = 0.0
	check(longest >= 2.4 and longest <= 4.6, "a calm patrol stops now and then (%.1f s)" % longest)
	stroller.free()

	# Downed mid-call: no call, no backup.
	mission.set("calls", 0)
	mission.set("recent", false)
	var doomed := add_guard(arena, "Doomed", "regular", start)
	doomed.call("enter_alert", true)
	drive(doomed, 8.0, func() -> bool: return doomed.keying)
	check(doomed.keying, "the doomed guard starts a call")
	doomed.call("receive_zone_hit", 3, preload("res://scripts/hit_zones.gd").Zone.HEAD, Vector3.FORWARD)
	drive(doomed, 4.0)
	check(int(mission.get("calls")) == 0 and not doomed.radioed, "a guard put down mid-call never gets backup out")
	doomed.free()

	# Gunfire he only hears: no running to it. A rookie goes to look; a veteran stays put.
	agent.global_position = Vector3(0, 0.05, -6.0)
	var rookie := add_guard(arena, "Rookie", "rookie", Vector3(-3.2, 0.05, 5.0))
	var veteran := add_guard(arena, "Veteran", "veteran", Vector3(3.2, 0.05, 5.0))
	var heard := Earshot.emit(arena, agent.global_position, Earshot.GUNSHOT, true)
	check(heard == 2, "both guards hear the shot")
	check(int(rookie.get("state")) == Guard.GuardState.COVER and int(veteran.get("state")) == Guard.GuardState.COVER, "gunfire sends them to cover, not toward it")
	check(not rookie.ever_alerted and not veteran.ever_alerted, "a shot heard is not a sighting")
	check(rookie.speech.text != "" and veteran.speech.text != "" and rookie.speech.text != veteran.speech.text, "each reacts in his own words")
	drive(rookie, 10.0, func() -> bool: return int(rookie.get("state")) == Guard.GuardState.SEARCH or rookie.peeks_done > 0)
	drive(veteran, 10.0)
	check(int(rookie.get("state")) == Guard.GuardState.SEARCH or rookie.peeks_done > 0, "a rookie leans out or goes to look")
	check(int(veteran.get("state")) == Guard.GuardState.COVER and veteran.peeks_done == 0, "a veteran keeps his head down and waits")
	drive(veteran, 4.0, func() -> bool: return veteran.ducked)
	var box := veteran.hitbox.shape as CapsuleShape3D
	check(veteran.ducked and box.height < 1.4, "ducked behind cover he is a smaller target, not a standing one")
	check(veteran.call("zone_at", veteran.global_position + Vector3(0, 1.15, 0)) == preload("res://scripts/hit_zones.gd").Zone.HEAD, "a round at the top of a ducked man is a head shot")
	drive(veteran, 30.0, func() -> bool: return int(veteran.get("state")) != Guard.GuardState.COVER)
	check(int(veteran.get("state")) != Guard.GuardState.COVER, "but not for ever")

	# A uniform gets the agent past them, but not under a senior man's nose.
	var stranger := arena.get_node("Agent") as CharacterBody3D
	var plain: Script = stranger.get_script()
	stranger.set_script(script_from(DRESSED_SOURCE))
	for case in [["rookie", 3.0, false, true], ["veteran", 3.0, false, false], ["veteran", 8.0, false, true], ["veteran", 8.0, true, false]]:
		stranger.global_position = Vector3(8.0, 0.05, -6.0)
		var passerby := add_guard(arena, "Watch%s%d%s" % [case[0], int(case[1]), case[2]], case[0], Vector3(8.0, 0.05, -6.0 + float(case[1])))
		passerby.set("player", stranger)
		stranger.set("disguise", {"kind": "patrol", "stained": case[2]})
		# How near each rank can tell, once he has had his second look.
		passerby.set("scrutiny", 1.0)
		check(passerby.passes_as_public() == case[3], "a %s %d m off, stained %s: passes %s" % [case[0], int(case[1]), case[2], case[3]])
		stranger.set("disguise", {})
		check(not passerby.passes_as_public(), "in his own clothes he is challenged where he may not be")
		passerby.free()
	stranger.set_script(plain)

	# Juniors lean out for two rounds at a time.
	for rank in ["rookie", "regular"]:
		agent.global_position = Vector3(8.0, 0.05, -6.0)
		var pair := add_guard(arena, "Pair" + rank, rank, Vector3(8.0, 0.05, 2.0))
		pair.set("state", Guard.GuardState.COVER)
		pair.cover_point = pair.global_position
		pair.peek_point = pair.global_position
		pair.threat = agent.global_position
		pair.call("end_hold")
		var rounds := 0
		for i in int(4.0 / STEP):
			pair.attack_timer -= STEP
			pair.call("advance_cover", STEP, true)
			if pair.tactic != Guard.Tactic.PEEK:
				break
			rounds = pair.shots_hit + pair.shots_missed
		check(rounds == 2, "a %s fires twice each time he leans out (%d)" % [rank, rounds])
		pair.free()

	# A wounded man stays down instead of leaning out.
	agent.global_position = Vector3(-3.2, 0.05, 6.0)
	var hurt := add_guard(arena, "Hurt", "veteran", start)
	hurt.health = 1
	hurt.call("enter_alert", true)
	drive(hurt, 14.0)
	check(int(hurt.get("state")) == Guard.GuardState.COVER and hurt.peeks_done == 0, "a man with one hit left stays in cover and does not lean out")
	hurt.free()
	agent.global_position = Vector3(0, 0.05, -6.0)

	# With nothing to hide behind he gives ground and stays on his feet, never kneeling in the open.
	agent.global_position = Vector3(0, 0.05, -6.0)
	var exposed := add_guard(arena, "Exposed", "regular", Vector3(0, 0.05, 6.0))
	exposed.profile = exposed.profile.duplicate(true)
	exposed.profile["cover_range"] = 0.4
	var gave := bool(exposed.call("take_cover", agent.global_position, true))
	check(gave and exposed.open_cover and int(exposed.get("state")) == Guard.GuardState.COVER, "with no cover he still reacts, in the open")
	check(exposed.cover_point.distance_to(agent.global_position) > exposed.global_position.distance_to(agent.global_position), "he backs away from the threat")
	drive(exposed, 5.0, func() -> bool: return int(exposed.get("tactic")) == Guard.Tactic.HOLD)
	drive(exposed, 0.2)
	check(exposed.weapon_up, "he holds the open ground weapon up, not crouched")
	exposed.free()
	check(int(mission.get("calls")) >= 1, "somebody radioed in the shots")
	rookie.free()
	veteran.free()

	# A quiet noise still draws a guard over to look; backup calls bring the rest.
	var walker := add_guard(arena, "Walker", "regular", Vector3(8.0, 0.05, 8.0))
	check(Earshot.emit(arena, Vector3(8.0, 0.05, 4.0), Earshot.SPRINT, false) == 1 and int(walker.get("state")) == Guard.GuardState.SEARCH, "a footstep is investigated, not hidden from")
	walker.set("state", Guard.GuardState.PATROL)
	walker.call("answer_backup", Vector3(0, 0.05, -4.0))
	check(int(walker.get("state")) == Guard.GuardState.SEARCH and walker.cautious and walker.search_moving, "a backup call sends the others, slowly")
	walker.free()

	await check_duels(arena, agent)

	check_far_shots(arena, agent)
	check_night_sight()
	await check_shapes(arena, agent)
	await check_lamp_watch(arena, agent)
	await check_routines(arena, agent)

	# Seniority also shows in how fast somebody is noticed.
	agent.global_position = Vector3(0, 0.05, -2.5)
	var slow := add_guard(arena, "SlowEyes", "rookie", Vector3(8.0, 0.05, 8.0))
	var sharp := add_guard(arena, "SharpEyes", "veteran", Vector3(-8.0, 0.05, 8.0))
	check(slow.body.torso.get_node_or_null("RankKit") == null and sharp.body.torso.get_node_or_null("RankKit") != null, "a veteran's uniform shows his rank and a rookie's does not")
	check(sharp.body.torso.get_node("RankKit").get_child_count() == 1, "his brass is one draw")
	var arm := Node3D.new()
	sharp.body.build_baton(arm)
	check(arm.find_children("*", "MeshInstance3D", true, false).size() == 1, "a baton is one draw")
	arm.free()
	slow.call("update_detection", 0.5, false)
	sharp.call("update_detection", 0.5, false)
	check(float(slow.get("suspicion")) < float(sharp.get("suspicion")), "a rookie takes longer to make you out")
	check(float(slow.get("attack_timer")) == 0.0, "no shot before alert")
	slow.call("enter_alert", true)
	sharp.call("enter_alert", true)
	check(float(slow.get("attack_timer")) > float(sharp.get("attack_timer")), "a rookie is slower to shoot")
	slow.free()
	sharp.free()
	arena.queue_free()
	await get_tree().process_frame

# No two guards of a rank are the same, and the ranks still mean something.
func check_individuals(Rank: Script) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var one: Dictionary = Rank.individual("rookie", dice)
	var other: Dictionary = Rank.individual("rookie", dice)
	check(one["aim"] != other["aim"] and one["react"] != other["react"] and one["peeks"] == other["peeks"], "two rookies differ in their figures, not in their habits")
	check(Rank.profile("rookie")["aim"] == 0.85, "rolling a man leaves the rank's table alone")
	var bounded := true
	var best_rookie := 0.0
	var worst_veteran := 9.0
	for i in 200:
		var rookie: Dictionary = Rank.individual("rookie", dice)
		var veteran: Dictionary = Rank.individual("veteran", dice)
		best_rookie = maxf(best_rookie, float(rookie["aim"]))
		worst_veteran = minf(worst_veteran, float(veteran["aim"]))
		for stat in Rank.SPREAD:
			var base := float(Rank.profile("rookie")[stat])
			bounded = bounded and absf(float(rookie[stat]) - base) <= base * float(Rank.SPREAD[stat]) + 0.0001
	check(bounded and best_rookie < worst_veteran, "the spread stays bounded and no rookie out-shoots a veteran")

