extends Node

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
	check(SceneTransition.request("res://scenes/safehouse.tscn") == OK, "a change back to the safehouse is accepted")
	await settle()
	check(get_tree().current_scene.scene_file_path == "res://scenes/safehouse.tscn" and not get_tree().paused, "the safehouse is reachable again")
	if failures == 0:
		print("TRANSITION REGRESSION PASSED")
	get_tree().quit(1 if failures > 0 else 0)
