extends Node

const VisualRig = preload("res://scripts/character_visual.gd")
var output_dir: String

func _ready() -> void:
	call_deferred("capture_suite")

func capture_suite() -> void:
	output_dir = OS.get_environment("BLACK_PROTOCOL_CAPTURE_DIR")
	if output_dir.is_empty() or OS.get_environment("BLACK_PROTOCOL_SMOKE_ROOT").is_empty():
		push_error("Visual QA requires an isolated smoke root and capture directory")
		get_tree().quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(output_dir) != OK:
		get_tree().quit(1)
		return
	# Fixture is in memory only; do not write campaign data.
	Campaign.intel_choice = "retain"
	for scene_name in ["safehouse", "hotel", "archive", "relay", "contact", "armory"]:
		var scene: Node = load("res://scenes/%s.tscn" % scene_name).instantiate()
		add_child(scene)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		for i in range(12):
			await get_tree().process_frame
		scene.process_mode = Node.PROCESS_MODE_DISABLED
		if not await capture_frame("scene-" + scene_name):
			get_tree().quit(1)
			return
		remove_child(scene)
		scene.queue_free()
		await get_tree().process_frame
	var stage := Node3D.new()
	add_child(stage)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.055, 0.075, 0.095)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.7, 0.8, 0.9)
	environment.ambient_light_energy = 0.65
	world.environment = environment
	stage.add_child(world)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8.0, 8.0)
	floor_mesh.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.22, 0.25, 0.28)
	floor_mesh.material_override = material
	stage.add_child(floor_mesh)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-55, -30, 0)
	key.light_energy = 1.4
	key.shadow_enabled = true
	stage.add_child(key)
	var rig := VisualRig.new()
	rig.authored = true
	stage.add_child(rig)
	rig.build(Color(0.105, 0.135, 0.16), Color(0.085, 0.105, 0.12))
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(3.0, 1.65, -3.2)
	camera.fov = 34.0
	camera.look_at(Vector3(0, 0.85, 0))
	camera.current = true
	# Controlled still poses, not recordings of gameplay.
	for pose in ["idle", "walk", "sprint", "cover", "reload", "foot-ik"]:
		rig.clear_foot_contacts()
		var speed := 0.0
		if pose == "walk" or pose == "foot-ik":
			speed = 3.6
		elif pose == "sprint":
			speed = 5.6
		for i in range(30):
			rig.animate_pose(1.0 / 60.0, speed, pose == "cover", false, pose == "reload", Vector2.UP, pose == "cover", Vector2.UP * speed, 0.45)
		rig.phase = PI * 1.5
		rig.animate_pose(0.0, speed, pose == "cover", false, pose == "reload", Vector2.UP, pose == "cover", Vector2.UP * speed, 0.45)
		if pose == "foot-ik":
			var samples: Array[Dictionary] = []
			for foot in rig.ankles:
				var p := foot.global_position
				samples.append({"position": Vector3(p.x, 0, p.z), "normal": Vector3.UP})
			rig.apply_flat_ground_ik(0.2, true, 0.0, samples)
		if not await capture_frame("pose-" + pose):
			get_tree().quit(1)
			return
	print("VISUAL CAPTURE SUITE PASSED")
	get_tree().quit(0)

func capture_frame(name: String) -> bool:
	# Wait for completed draws, not merely scene construction.
	for i in range(3):
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.get_width() < 640 or image.get_height() < 360:
		push_error("Missing or undersized viewport image: " + name)
		return false
	# Detect blank output without making assertions about artistic quality.
	var min_luma := 1.0
	var max_luma := 0.0
	for x in range(0, image.get_width(), 16):
		for y in range(0, image.get_height(), 16):
			var luma := image.get_pixel(x, y).get_luminance()
			min_luma = minf(min_luma, luma)
			max_luma = maxf(max_luma, luma)
	if max_luma - min_luma < 0.06:
		push_error("Blank or nearly uniform capture: " + name)
		return false
	var result := image.save_png(output_dir.path_join(name + ".png"))
	if result != OK:
		push_error("Cannot save capture: " + name)
		return false
	print("CAPTURED " + name)
	return true
