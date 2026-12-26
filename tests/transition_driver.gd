extends Node
const Checkpoint = preload("res://scripts/checkpoint.gd")

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("TRANSITION FAIL: " + message)

func settle() -> void:
	# The curtain fades in real time, so wait on its state, not on a frame count.
	for i in range(6000):
		await get_tree().process_frame
		if not SceneTransition.busy:
			return

# Take the prize, die on the way out, come back to that moment.
func check_checkpoint(level: Node) -> void:
	var mission: Node = level.get_node("Mission")
	var agent: CharacterBody3D = level.get_node("Agent")
	var guard: Node3D = mission.call("security_roster")[0]
	var guard_name := str(guard.name)
	check(not Checkpoint.has_for(level), "there is no checkpoint before the objective")
	guard.call("fall", Vector3.FORWARD)
	agent.global_position = mission.get("intel_point") + Vector3(0.0, -1.0, 0.3)
	agent.get("combat").set("rounds", 3)
	agent.get("combat").set("shots_fired", 5)
	agent.set("health", 41)
	mission.set("elapsed_seconds", 90.0)
	mission.set("assume_pointer_captured", true)
	mission.set("interact_requested", true)
	for i in range(4):
		await get_tree().physics_frame
	check(int(mission.get("stage")) == 1 and Checkpoint.has_for(level), "securing the objective saves a checkpoint")
	var at := agent.global_position
	mission.call("agent_incapacitated")
	check(mission.get("decision_label").text.contains("[C]") and mission.call("touch_choices").any(func(choice): return choice[1] == KEY_C), "failure offers the checkpoint")
	mission.call("resume_from_checkpoint")
	await settle()
	var again := get_tree().current_scene
	for i in range(4):
		await get_tree().physics_frame
	var back: Node = again.get_node("Mission")
	var man: CharacterBody3D = again.get_node("Agent")
	check(again != level and int(back.get("stage")) == 1, "the level comes back with the objective already secured")
	check(man.global_position.distance_to(at) < 0.5 and int(man.get("health")) == 41, "the agent is where and how he was")
	check(int(man.get("combat").get("rounds")) == 3 and int(man.get("combat").get("shots_fired")) == 5, "so are his magazine and the shot count")
	check(float(back.get("elapsed_seconds")) >= 90.0, "the clock carries on")
	var fallen: Array = back.call("security_roster").filter(func(member): return str(member.name) == guard_name)
	check(fallen.size() == 1 and int(fallen[0].get("health")) == 0, "a man already down stays down")
	check(not back.get("intel").visible and back.get("exit").visible, "only the way out is marked")
	back.call("agent_incapacitated")
	back.call("retry_operation")
	await settle()
	var fresh := get_tree().current_scene
	for i in range(4):
		await get_tree().physics_frame
	check(int(fresh.get_node("Mission").get("stage")) == 0 and not Checkpoint.has_for(fresh), "starting over forgets the checkpoint")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(5):
		await get_tree().process_frame
	check(SceneTransition.request("res://scenes/hotel.tscn") == OK, "a change into a level is accepted")
	await settle()
	var first := get_tree().current_scene
	check(first != null and first.scene_file_path == "res://scenes/hotel.tscn", "the level is the current scene")
	check(not get_tree().paused and not SceneTransition.curtain.visible, "playing resumes after the change")
	check(SceneTransition.last_load.begins_with("last load") and SceneTransition.last_load.contains("shaders"), "the load says where its time went")
	check(first.has_meta(preload("res://scripts/nav_grid.gd").META), "the guards' map was built behind the curtain")
	var mission: Node = first.get_node("Mission")
	mission.call("agent_incapacitated")
	mission.call("retry_operation")
	await settle()
	var second := get_tree().current_scene
	check(second != first and second.scene_file_path == "res://scenes/hotel.tscn", "retry builds the same level again")
	check(int(second.get_node("Mission").get("stage")) == 0, "the retried operation starts from the beginning")
	check(not get_tree().paused and not SceneTransition.curtain.visible, "playing resumes after the retry")
	await check_checkpoint(second)
	check(SceneTransition.request("res://scenes/safehouse.tscn") == OK, "a change back to the safehouse is accepted")
	await settle()
	check(get_tree().current_scene.scene_file_path == "res://scenes/safehouse.tscn" and not get_tree().paused, "the safehouse is reachable again")
	# From the safehouse's pause screen back to the front door.
	var agent := get_tree().current_scene.get_node("Agent")
	var pause: Node = agent.find_children("*", "CanvasLayer", true, false).filter(func(node): return node.has_method("to_main_menu"))[0]
	pause.call("pause_game")
	pause.call("to_main_menu")
	await settle()
	check(get_tree().current_scene.scene_file_path == "res://scenes/main_menu.tscn" and not get_tree().paused, "the pause screen leads to the main menu")
	if failures == 0:
		print("TRANSITION REGRESSION PASSED")
	get_tree().quit(1 if failures > 0 else 0)
