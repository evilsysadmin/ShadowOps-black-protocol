extends Node
# Engine screenshots of a level from where the player would stand, for judging
# visuals. Driven by scripts/scene-shot.sh; never part of the smoke run.
#   SHOTS="scene|x,y,z|yaw_degrees|name;scene|..."   SHOT_OUT=<dir>   SHOT_OPEN=1 (doors open)   SHOT_HUD=1 (keep the HUD)   SHOT_NOOCC=1 (no occluders)   SHOT_TORCH=1   SHOT_OWNED=id,id (hideout upgrades bought)   SHOT_ROCKETS=1 (fireworks overhead)   SHOT_HELP=1 (the F1 key list)   SHOT_MARCH=seconds (the procession that far round)   SHOT_TOUCH=1 (phone controls, at phone shape; SHOT_MORE=1 the drawer, SHOT_PACK=1 the pack)   Scenes with no agent (menus) are shot as they open.

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("SHOT_OUT")
	var owned := OS.get_environment("SHOT_OWNED")
	if not owned.is_empty():
		var hideout := preload("res://scripts/hideout.gd")
		hideout.ensure()
		hideout.owned = Array(owned.split(","))
	for spec in OS.get_environment("SHOTS").split(";"):
		var fields := spec.split("|")
		var scene: Node = load("res://scenes/%s.tscn" % fields[0]).instantiate()
		var touch := OS.get_environment("SHOT_TOUCH") == "1"
		if touch:
			get_tree().root.add_child(scene)
			get_tree().current_scene = scene
		else:
			add_child(scene)
		for i in range(6):
			await get_tree().process_frame
		# A menu has nobody to place: shoot it as it opens.
		if scene.get_node_or_null("Agent") == null:
			for i in range(40):
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, fields[3]])
			scene.queue_free()
			for i in range(3):
				await get_tree().process_frame
			continue
		var at := fields[1].split_floats(",")
		var agent := scene.get_node("Agent") as Node3D
		agent.global_position = Vector3(at[0], at[1], at[2])
		agent.rotation.y = deg_to_rad(float(fields[2]))
		# SHOT_TORCH=1: with a guard's torch switched on.
		if OS.get_environment("SHOT_TORCH") == "1":
			preload("res://scripts/inventory.gd").ensure()
			preload("res://scripts/inventory.gd").session["torches"] = 1
			agent.set("controls_enabled", true)
			agent.call("toggle_torch")
		agent.set("controls_enabled", touch)
		if OS.get_environment("SHOT_OPEN") == "1":
			var doors := scene.find_child("Doors", true, false)
			if doors != null:
				for door in doors.get("doors"):
					door["by_player"] = true
		if OS.get_environment("SHOT_NOOCC") == "1":
			for node in scene.find_children("Occluders_*", "OccluderInstance3D", true, false):
				node.free()
		for i in range(30):
			await get_tree().process_frame
		if OS.get_environment("SHOT_MORE") == "1":
			TouchControls.more = true
		if OS.get_environment("SHOT_PACK") == "1":
			agent.get("field_inventory").call("toggle")
		if OS.get_environment("SHOT_HUD") != "1" and not touch:
			hide_ui(scene)
		for i in range(6):
			await get_tree().process_frame
		if OS.get_environment("SHOT_HELP") == "1":
			agent.call("toggle_help")
			for i in range(8):
				await get_tree().process_frame
		var march := scene.get_node_or_null("Procession")
		if march != null and OS.get_environment("SHOT_MARCH") != "":
			march.call("set_out")
			for i in range(int(float(OS.get_environment("SHOT_MARCH")) * 10.0)):
				march.call("step", 0.1)
			for i in range(8):
				await get_tree().process_frame
		var rockets := scene.get_node_or_null("Fireworks")
		if rockets != null and OS.get_environment("SHOT_ROCKETS") == "1":
			rockets.call("open_fire")
			for i in range(30):
				rockets.call("step", 0.06)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, fields[3]])
		scene.queue_free()
		for i in range(3):
			await get_tree().process_frame
	get_tree().quit(0)

func hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
		return
	for child in node.get_children():
		hide_ui(child)
