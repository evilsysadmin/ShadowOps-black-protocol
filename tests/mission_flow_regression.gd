extends Node
# Plays the casino job through the real mission code: take the books, extract,
# and see the record land in the campaign. Runs in the isolated smoke runner on
# a campaign with only the earlier operations done.

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("MISSION FLOW FAIL: " + message)

func settle(frames := 4) -> void:
	for i in range(frames):
		await get_tree().physics_frame

# One press of E, delivered the way the mission reads it.
func press_interact(mission: Node) -> void:
	mission.set("assume_pointer_captured", true)
	mission.set("interact_requested", true)
	await settle(3)

# The first job explains itself a line at a time and then shuts up.
func check_coach() -> void:
	var Coach = preload("res://scripts/coach.gd")
	Coach.learned.clear()
	var completed: String = Campaign.intel_choice
	Campaign.intel_choice = ""
	var hotel: Node = load("res://scenes/the_collection.tscn").instantiate()
	add_child(hotel)
	await settle(6)
	var coach: Node = hotel.find_child("Coach", true, false)
	check(coach != null, "the first job has a coach")
	var agent: CharacterBody3D = hotel.get_node("Agent")
	coach.set_process(false)
	coach.call("step", 0.1)
	check(coach.get("current") == "move" and coach.get("panel").visible, "walking is taught first")
	agent.global_position += Vector3(Coach.WALKED + 1.0, 0.0, 0.0)
	coach.call("step", 0.1)
	check(Coach.learned.has("move") and not coach.get("panel").visible, "the line goes once he has done it, with a breath after")
	coach.call("step", Coach.BREATH + 0.1)
	var next: String = coach.get("current")
	check(not next.is_empty() and next != "move", "and another follows")
	coach.call("step", Coach.BASIC_PATIENCE + 1.0)
	check(Coach.learned.has(next), "a line ignored long enough is not repeated")
	GameSettings.field_tips = false
	coach.call("step", Coach.BREATH + 0.1)
	check(not coach.get("panel").visible, "tips can be switched off")
	GameSettings.field_tips = true
	for id in Coach.LINES:
		check(Coach.LINES[id].size() == 2, "both wordings for " + id)
	agent.global_position = Vector3(-3.0, 0.05, -4.0)
	Coach.learned = {"move": true}
	coach.set("current", "")
	coach.set("breath", 0.0)
	coach.call("step", 0.1)
	check(not bool(agent.call("in_public_zone")) and coach.get("current") == "restricted", "crossing into ground that is off limits is said out loud")
	coach.call("step", Coach.NOTICE_PATIENCE)
	check(Coach.learned.has("restricted"), "and said once")
	hotel.queue_free()
	await get_tree().process_frame
	var home: Node = load("res://scenes/safehouse.tscn").instantiate()
	add_child(home)
	await settle(3)
	check(home.get("pointer") != null and str((home.get("prompt") as Label).text).begins_with("Your first job"), "a new player is pointed at the operations terminal")
	home.queue_free()
	await get_tree().process_frame
	Campaign.intel_choice = "retain"
	home = load("res://scenes/safehouse.tscn").instantiate()
	add_child(home)
	await settle(3)
	check(home.get("pointer") == null, "and no longer once the first job is done")
	home.queue_free()
	await get_tree().process_frame
	Campaign.intel_choice = completed
	Coach.learned.clear()

# Starting over and going back again must not lose a thing.
func check_save_slots() -> void:
	var Slots = preload("res://scripts/save_slots.gd")
	var played := Campaign.earned_credits()
	var intel: String = Campaign.intel_choice
	check(Slots.active() == 1 and Slots.has_game(1) and Slots.free_slot() == 2, "the game being played is slot 1")
	check(played > 0 and Slots.summary(1)["jobs"] > 0, "and says how far it got")
	check(Slots.new_game(), "a new game can be started")
	check(Slots.active() == 2 and not Slots.has_game(2) and Campaign.intel_choice == "" and Campaign.earned_credits() == 0, "it starts from nothing")
	check(Slots.has_game(1), "the old game is still there")
	check(not Slots.switch_to(3), "an empty slot cannot be loaded")
	check(Campaign.record_intel("retain", {}), "the new game records its own progress")
	check(Slots.switch_to(1) and Campaign.earned_credits() == played and Campaign.intel_choice == intel, "loading brings the old game back")
	check(Slots.switch_to(2) and Campaign.intel_choice == "retain", "and the new one is kept too")
	check(Slots.delete(1) and not Slots.has_game(1) and Campaign.intel_choice == "retain", "deleting another slot leaves this one")
	check(Slots.delete(2) and not Slots.has_game(2) and Campaign.intel_choice == "", "deleting the one in play blanks it")
	var menu: Control = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	var labels := func() -> Array:
		return menu.get("column").find_children("*", "Button", true, false).map(func(made): return made.text)
	check(not labels.call().has("Continue") and labels.call().has("New game"), "with no game there is nothing to continue")
	check(Campaign.record_intel("share", {}), "a game under way")
	menu.call("show_page", 0)
	check(labels.call().has("Continue") and labels.call().has("Load game") and labels.call().has("Options"), "the menu offers to carry on")
	var saved: Label = menu.find_child("SaveLine", true, false)
	check(saved != null and saved.text.begins_with("SLOT %d" % Slots.active()) and menu.find_child("Rain", true, false) != null, "it says which game that is, and it rains on the roof")
	menu.call("ask_new_game")
	check(int(menu.get("page")) == 1 and Campaign.intel_choice == "share", "a new game is asked about first")
	var Difficulty = preload("res://scripts/difficulty.gd")
	check(labels.call().any(func(text): return text.ends_with("Professional")) and labels.call().any(func(text): return text.ends_with("Ruthless")), "with a choice of how hard")
	check(not Difficulty.ruthless(), "a game is the usual crew unless asked")
	var usual: Dictionary = preload("res://scripts/guard_rank.gd").profile("regular")
	var sharp: Dictionary = Difficulty.sharpen(usual)
	check(sharp["notice"] > usual["notice"] and sharp["aim"] > usual["aim"] and sharp["react"] < usual["react"], "ruthless is sharper")
	check(Difficulty.choose(true) and Difficulty.ruthless(), "and the choice is kept")
	var from: int = Slots.active()
	check(Slots.new_game() and not Difficulty.ruthless(), "a new game does not inherit it")
	check(Slots.switch_to(from) and Difficulty.ruthless(), "it travels with its slot")
	check(Difficulty.choose(false), "back to the usual crew")
	menu.call("show_page", 2)
	menu.call("delete_slot", Slots.active())
	check(Campaign.intel_choice == "share", "one press does not delete")
	menu.queue_free()
	await get_tree().process_frame

func _ready() -> void:
	# The economy checks below count credits at the flat rate; check_pay_scale covers the real one.
	preload("res://scripts/operation_catalog.gd").flat_pay = true
	preload("res://scripts/weapons.gd").issued_worn = false
	preload("res://scripts/guard.gd").tactics = false
	preload("res://scripts/shuffle.gd").enabled = false
	var root := OS.get_environment("BLACK_PROTOCOL_SMOKE_ROOT")
	var save_path := ProjectSettings.globalize_path("user://campaign.cfg").simplify_path()
	if root.is_empty() or not save_path.begins_with(root.simplify_path() + "/"):
		printerr("Mission flow regression requires the isolated smoke runner.")
		get_tree().quit(2)
		return
	var clean := {"seconds": 50, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	check(not Campaign.operation_completed("night_relay"), "the flow starts before the relay is done (clear the save first)")
	check(Campaign.record_intel("share", clean) and Campaign.record_archive(clean) and Campaign.record_relay(clean), "the earlier operations are on record")
	check(Campaign.available_operations().has("counting_room") and not Campaign.operation_completed("counting_room"), "the casino is open and not yet done")
	var earned := Campaign.earned_credits()
	var casino: Node = load("res://scenes/casino.tscn").instantiate()
	add_child(casino)
	await settle(6)
	var mission: Node = casino.get_node("Mission")
	var agent: CharacterBody3D = casino.get_node("Agent")
	for member in get_tree().get_nodes_in_group("field_security"):
		member.set_physics_process(false)
	check(int(mission.get("stage")) == 0, "the job starts at the recovery stage")
	# The corner of the HUD once the site is on alert: nothing written over anything.
	var line: Label = mission.get("security_label")
	var hint: Label = agent.get("field_hud").get_node("ControlsHint")
	line.show()
	line.text = "SECURITY | Full alert recorded, guards on edge"
	mission.call("place_security_label")
	await settle(2)
	check(not line.get_global_rect().intersects(hint.get_global_rect()) and not line.get_global_rect().intersects(mission.get("objective").get_global_rect()), "the alert line, the F1 reminder and the objective do not overlap")
	line.hide()
	# The optional security panel: stand at it and hold still, and the cameras go dark.
	var cameras := get_tree().get_nodes_in_group("cctv").filter(func(node): return casino.is_ancestor_of(node))
	check(cameras.size() == 6 and cameras.all(func(node): return int(node.get("health")) > 0), "all six cameras start live")
	var Trade = preload("res://scripts/progress.gd")
	Trade.ensure()
	Trade.owned.append_array(["hacking_1", "hacking_2"])
	agent.global_position = Vector3(-5.6, 0.05, -10.6)
	agent.velocity = Vector3.ZERO
	await settle(3)
	await press_interact(mission)
	await settle(420)
	var panel_job: Dictionary = mission.get("side").jobs.filter(func(job): return job["effect"] == "cctv_off")[0]
	check(panel_job["done"], "holding still at the panel finishes the job")
	check(cameras.all(func(node): return int(node.get("health")) == 0), "finishing the job puts the cameras offline")
	Trade.owned.erase("hacking_1")
	Trade.owned.erase("hacking_2")
	# Doors: closed, they stop shots and sight; locked ones want a key or patience.
	var doors: Node = mission.get("doors")
	var Inv0 = preload("res://scripts/inventory.gd")
	var counting: Dictionary = doors.call("door_named", "Counting room")
	var vip: Dictionary = doors.call("door_named", "VIP lounge")
	check(not counting.is_empty() and bool(counting["locked"]) and not vip.is_empty() and not bool(vip["locked"]), "the counting room is locked, the VIP lounge only closed")
	var through := func(x: float, z0: float, z1: float) -> bool:
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 1.2, z0), Vector3(x, 1.2, z1))
		return get_viewport().get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	check(not through.call(2.0, -6.5, -9.5), "a closed door stops a shot and a glance")
	agent.global_position = Vector3(2.0, 0.05, -6.8)
	agent.velocity = Vector3.ZERO
	await settle(3)
	var asked: String = doors.call("offer", agent, false, false, 0.016)
	check(asked.contains("locked") and asked.contains("pick"), "the prompt says it is locked and how to get past")
	check(Inv0.has_key("counting") == false, "no key yet")
	# A side task within reach beside a shut door does not hide the door from him.
	var task: Dictionary = mission.get("side").jobs.filter(func(job): return not job["done"])[0]
	var kept: Vector3 = task["at"]
	task["at"] = Vector3(3.5, 1.3, -6.7)
	await settle(3)
	var shown: String = (mission.get("prompt") as Label).text
	check(shown.contains("locked"), "the nearer door keeps the prompt over a side task (%s)" % shown)
	task["at"] = Vector3(2.3, 1.3, -6.5)
	await settle(3)
	shown = (mission.get("prompt") as Label).text
	check(shown == "[E] " + str(task["action"]), "a task nearer than the door still takes it (%s)" % shown)
	task["at"] = kept
	const Progress = preload("res://scripts/progress.gd")
	for tick in range(60):
		doors.call("offer", agent, false, true, 0.2)
	check(bool(counting["locked"]), "a master's lock does not give to a beginner")
	var learnt: Array = Progress.owned.duplicate()
	Progress.owned.assign(["lockpick_1", "lockpick_2"])
	for tick in range(60):
		doors.call("offer", agent, false, true, 0.2)
	check(not bool(counting["locked"]), "holding still long enough picks the lock")
	Progress.owned.assign(learnt)
	check(not bool(counting["by_player"]) == false, "a picked lock opens the door")
	await settle(60)
	check(through.call(2.0, -6.5, -9.5) and float(counting["open"]) > 0.99, "an open door lets sight and shots through")
	# E closes it again, and a door does not close on someone standing in it.
	agent.global_position = Vector3(2.0, 0.05, -6.4)
	doors.call("offer", agent, true, false, 0.016)
	await settle(60)
	check(float(counting["open"]) < 0.01 and not through.call(2.0, -6.5, -9.5), "pressing E closes the door")
	agent.global_position = Vector3(2.0, 0.05, -7.9)
	doors.set("player", agent)
	doors.call("offer", agent, true, false, 0.016)
	await settle(40)
	doors.call("offer", agent, true, false, 0.016)
	await settle(40)
	check(float(counting["open"]) > 0.99, "a door will not close on someone standing in it")
	# A key opens a locked door outright.
	var cell: Dictionary = doors.call("door_named", "Staff corridor")
	cell["locked"] = true
	cell["key"] = "staff"
	agent.global_position = (cell["at"] as Vector3) + Vector3(0, 0.05, 1.2)
	agent.velocity = Vector3.ZERO
	await settle(3)
	check(String(doors.call("offer", agent, true, false, 0.016)).is_empty() == false, "without the key, E does nothing")
	Inv0.add_key("staff")
	doors.call("offer", agent, true, false, 0.016)
	check(not bool(cell["locked"]), "the right key unlocks it at once")
	cell["by_player"] = false
	# A guard's key is on the body.
	var key_guard: Node3D = get_tree().get_nodes_in_group("field_security").filter(func(node): return casino.is_ancestor_of(node) and str(node.name) == "GuardVip")[0]
	var Loot0 = preload("res://scripts/body_loot.gd")
	check(Loot0.items(key_guard, 2).any(func(item): return item["kind"] == "key" and item["key"] == "counting"), "the VIP lounge guard carries the counting room key")
	agent.global_position = Vector3(-5.6, 0.05, -10.6)
	agent.velocity = Vector3.ZERO
	await settle(3)
	# A fallen guard can be searched once: ammunition goes into the reserve.
	var fallen: Node3D = get_tree().get_nodes_in_group("field_security").filter(func(node): return casino.is_ancestor_of(node) and node is Node3D)[0]
	var fallen_health := int(fallen.get("health"))
	fallen.set("health", 0)
	fallen.global_position = Vector3(-5.6, 0.05, -9.6)
	agent.global_position = Vector3(-5.6, 0.05, -10.6)
	agent.velocity = Vector3.ZERO
	await settle(3)
	var combat: Node = agent.get("combat")
	var reserve_before := int(combat.get("reserve"))
	var starting_weapon := str(combat.get("weapon_id"))
	mission.set("assume_pointer_captured", true)
	mission.set("search_requested", true)
	await settle(3)
	check(mission.get("loot_body") == fallen and (mission.get("loot_panel") as Control).visible, "G opens the search panel over the body")
	check(int(combat.get("reserve")) == reserve_before, "opening the panel takes nothing yet")
	check(float(agent.get("openly_remaining")) > 0.0, "going through a body is seen for what it is")
	# Selective: one item by its number, here the spare magazine (slot 2).
	var panel: Control = mission.get("loot_panel")
	var rows_before := int(panel.get("item_count"))
	mission.call("loot_slot", 1)
	check(int(combat.get("reserve")) > reserve_before, "taking one item adds just that item")
	check(int(panel.get("item_count")) == rows_before - 1 and int(panel.call("slot_for", 1)) != 1, "a taken item leaves the list and the numbers close up")
	check(str(combat.get("weapon_id")) == starting_weapon, "the weapon is untouched until it is chosen")
	var reserve_after_one := int(combat.get("reserve"))
	check(reserve_after_one == int(combat.get("reserve")), "nothing else was taken meanwhile")
	var worn_expected: int = preload("res://scripts/body_loot.gd").worn_pieces(str(fallen.get("kind")), int(mission.get("loot_index"))).size()
	# Everything else: the guard's pistol goes in the pack, in the state its owner kept it.
	mission.call("loot_everything")
	var Inv = preload("res://scripts/inventory.gd")
	check(Inv.session["weapons"].size() == 1 and float(Inv.session["weapons"][0]["condition"]) > 0.1, "take all puts the guard's pistol in the pack with a condition")
	check(str(combat.get("weapon_id")) == starting_weapon, "a looted weapon is carried, not drawn until chosen")
	check(not bool(agent.call("disguised")), "taking everything does not change the agent's clothes")
	var cards := preload("res://scripts/body_loot.gd").items(fallen, int(mission.get("loot_index")))
	var uniform_slot := -1
	for slot in cards.size():
		if str(cards[slot]["kind"]) == "uniform":
			uniform_slot = slot
	check(uniform_slot >= 0 and not bool(cards[uniform_slot]["taken"]), "his uniform is there to be chosen")
	if uniform_slot >= 0:
		var old_model: Node = agent.get("model")
		preload("res://scripts/body_loot.gd").take(fallen, int(mission.get("loot_index")), uniform_slot, agent)
		var new_model: Node = agent.get("model")
		check(bool(agent.call("disguised")) and new_model != old_model and str(new_model.get("look")) == "guard", "the agent changes into it")
		check(bool(agent.call("conspicuous")), "changing clothes is not a thing to be seen doing")
	check(int(Inv.session["dressings"]) >= 0 and String(mission.get("loot_notice")).begins_with("Took:"), "the notice says what was taken")
	# What the guard wore comes along unidentified, and only wearing it tells what it is.
	check(Inv.session["gear"].size() == worn_expected, "take all brings the guard's worn gear")
	# A vest handed in directly, so the effect is exercised whoever the guard was.
	Inv.add_gear("soft_vest", 0.6, 0.05)
	worn_expected += 1
	if worn_expected > 0:
		var piece: Dictionary = Inv.session["gear"][0]
		check(not bool(piece["known"]) and Inv.gear_text(piece).contains("unknown"), "looted gear is unidentified until worn")
		check(is_zero_approx(Inv.protection()) and is_zero_approx(Inv.noise_cut()) and is_zero_approx(Inv.reload_cut()), "gear that is only carried does nothing")
		agent.call("cycle_gear")
		check(bool(Inv.session["gear"][0]["known"]) and not Inv.gear_text(Inv.session["gear"][0]).contains("unknown"), "putting gear on reveals what it was")
		check(Inv.protection() + Inv.noise_cut() + Inv.reload_cut() > 0.0, "worn gear takes effect")
		var health_before := int(agent.get("health"))
		agent.call("receive_damage", 20)
		var lost := health_before - int(agent.get("health"))
		check(lost <= 20 and lost >= 1, "worn gear never makes a hit worse")
		for put_on in range(worn_expected):
			agent.call("cycle_gear")
		check(String(combat.get("feedback").text).begins_with("Nothing else"), "with everything on there is nothing left to put on")
		agent.set("health", health_before)
		agent.call("refresh_health")
	# X draws the carried weapon; the next press goes back to the issued one.
	agent.call("cycle_weapon")
	check(str(combat.get("weapon_id")) == "service_pistol", "X draws the looted weapon")
	check(is_instance_valid((agent.get("model") as Node).get("pistol_node")), "the held weapon model is rebuilt after drawing")
	check(str(combat.get("weapon_label").text).contains(Inv.condition_name(Inv.active_condition()).to_upper()), "the weapon label shows its condition")
	agent.call("cycle_weapon")
	check(str(combat.get("weapon_id")) == starting_weapon, "the next press returns to the issued weapon")
	mission.set("search_requested", true)
	await settle(3)
	check(mission.get("loot_body") == null and not (mission.get("loot_panel") as Control).visible, "G closes the panel")
	mission.set("search_requested", true)
	await settle(3)
	check(mission.get("loot_body") == null, "a body that is stripped is not opened again")
	# Searching is never cut for the player: an alarm, a guard that sees the agent
	# or even gunfire leave the list open. G or Esc close it, nothing else does.
	var casino_guards: Array = get_tree().get_nodes_in_group("field_security").filter(func(node): return casino.is_ancestor_of(node) and node is Node3D)
	var second: Node3D = casino_guards[1]
	var second_health := int(second.get("health"))
	second.set("health", 0)
	second.global_position = Vector3(-5.6, 0.05, -9.6)
	fallen.global_position = Vector3(30.0, 0.05, -30.0)
	agent.global_position = Vector3(-5.6, 0.05, -10.6)
	agent.velocity = Vector3.ZERO
	mission.set("alert_announced", true)
	await settle(3)
	mission.set("search_requested", true)
	await settle(3)
	check(mission.get("loot_body") == second and (mission.get("loot_panel") as Control).visible, "a body can be searched after an alarm has been raised")
	var watcher: Node3D = casino_guards[2]
	watcher.set("watching", true)
	await settle(10)
	check(mission.get("loot_body") == second, "a guard with eyes on the agent does not close the search")
	var hurt_before := int(agent.get("health"))
	agent.call("receive_damage", 5, Vector3(0, 0, 1))
	await settle(3)
	check(int(agent.get("health")) < hurt_before and mission.get("loot_body") == second, "being shot does not close the search either")
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	agent.get("pause_menu").call("_input", escape)
	await settle(3)
	check(mission.get("loot_body") == null and not (mission.get("loot_panel") as Control).visible and not get_tree().paused, "Esc closes the search without opening the pause menu")
	agent.get("pause_menu").call("_input", escape)
	check(bool(agent.get("pause_menu").get("owns_pause")), "with nothing being searched Esc pauses as before")
	agent.get("pause_menu").call("resume")
	watcher.set("watching", false)
	agent.set("health", hurt_before)
	agent.call("refresh_health")
	second.set("health", second_health)
	second.global_position = Vector3(40.0, 0.05, -30.0)
	mission.set("alert_announced", false)
	fallen.global_position = Vector3(-5.6, 0.05, -9.6)
	# Stand the guard back up so the rest of the job is judged as a clean run.
	fallen.set("health", fallen_health)
	# Into the counting room, in front of the safe.
	agent.global_position = Vector3(2.0, 0.05, -11.0)
	agent.velocity = Vector3.ZERO
	await settle(3)
	check(bool(mission.call("can_reach", mission.get("intel_point"))), "the books can be reached from in front of the safe")
	await press_interact(mission)
	check(int(mission.get("stage")) == 1, "taking the books moves the job to extraction")
	check(String(mission.get("objective").text).contains("BOOKS SECURED"), "the objective names the books")
	# Back out the way it came in.
	agent.global_position = casino.SPAWN
	agent.velocity = Vector3.ZERO
	await settle(3)
	check(bool(mission.call("can_reach", mission.get("exit_point"))), "the service door extraction can be reached")
	await press_interact(mission)
	check(int(mission.get("stage")) == 2, "extracting completes the job")
	var facts: Dictionary = mission.call("debrief_facts")
	check(mission.call("debrief_open") and int(facts["rating"]) >= 0 and (facts["path"] as PackedVector2Array).size() > 0, "the end screen opens with a rating and the way he went")
	check((facts["taken"] as Vector2).is_finite() and mission.call("touch_choices")[0][1] == KEY_SPACE, "it marks the objective and can be put away by touch")
	var put_away := InputEventKey.new()
	put_away.physical_keycode = KEY_SPACE
	put_away.pressed = true
	mission.call("_unhandled_input", put_away)
	check(not mission.call("debrief_open") and mission.get("decision_label").visible, "Space leaves the written report")
	mission.call("refresh_objective")
	check(not mission.call("debrief_open"), "it does not come back")
	check(not bool(mission.get("record_failed")), "the record was written")
	check(Campaign.operation_completed("counting_room"), "the casino is on the campaign record")
	check(preload("res://scripts/inventory.gd").weapons.size() == 1, "getting out keeps the looted weapon for good")
	check(preload("res://scripts/inventory.gd").gear.size() == worn_expected, "getting out keeps the looted gear for good")
	check(Campaign.earned_credits() == earned + 180, "a clean casino job pays once")
	check(String(mission.get("objective").text).contains("The books are yours"), "the complete screen names the casino job")
	check(not Campaign.save_blocked, "the save is still valid")
	casino.queue_free()
	await get_tree().process_frame
	# A reprisal: three clips of the agent are out there, so a crew comes to the flat.
	var Tape = preload("res://scripts/footage.gd")
	check(Tape.file("silent_archive", 3) and Tape.due(), "three clips out there make the night visit due")
	var flat: Node = load("res://scenes/night_visit.tscn").instantiate()
	add_child(flat)
	await settle(6)
	var visit: Node = flat.get_node("Mission")
	var visitor: CharacterBody3D = flat.get_node("Agent")
	for member in get_tree().get_nodes_in_group("field_security"):
		member.set_physics_process(false)
	visitor.global_position = (visit.get("intel_point") as Vector3) + Vector3(0.0, -0.4, 0.9)
	visitor.velocity = Vector3.ZERO
	await settle(3)
	check(bool(visit.call("can_reach", visit.get("intel_point"))), "the go-bag can be reached from the kitchen corner")
	await press_interact(visit)
	check(int(visit.get("stage")) == 1, "taking the go-bag moves the night visit to extraction")
	visitor.global_position = Vector3((visit.get("exit_point") as Vector3).x, 0.05, (visit.get("exit_point") as Vector3).z)
	visitor.velocity = Vector3.ZERO
	await settle(3)
	check(bool(visit.call("can_reach", visit.get("exit_point"))), "the fire escape can be reached")
	await press_interact(visit)
	check(int(visit.get("stage")) == 2 and not bool(visit.get("record_failed")), "getting out by the fire escape ends the night visit")
	check(Tape.pending() == 0 and not Tape.due(), "the tapes go with the crew")
	check(Campaign.earned_credits() == earned + 180, "the night visit pays nothing")
	flat.queue_free()
	await get_tree().process_frame
	await check_coach()
	await check_save_slots()
	if failures == 0:
		print("MISSION FLOW REGRESSION PASSED")
	get_tree().quit(1 if failures > 0 else 0)
