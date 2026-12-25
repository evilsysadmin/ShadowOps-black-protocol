extends Node
# Drives a mission with screen touches only. Run with `-- --touch`.

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("REGRESSION FAIL: " + message)

func frames(count := 6) -> void:
	for i in range(count):
		await get_tree().physics_frame

func touch(finger: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = get_viewport().get_final_transform() * at
	event.pressed = down
	Input.parse_input_event(event)
	await frames()

func push(finger: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = get_viewport().get_final_transform() * at
	Input.parse_input_event(event)
	await frames(20)

func tap(id: String) -> void:
	check(TouchControls.buttons.has(id), "button %s is offered" % id)
	if not TouchControls.buttons.has(id):
		return
	var at: Vector2 = (TouchControls.buttons[id]["rect"] as Rect2).get_center()
	await touch(1, at, true)
	await touch(1, at, false)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	var save_path := ProjectSettings.globalize_path("user://campaign.cfg").simplify_path()
	var root := OS.get_environment("BLACK_PROTOCOL_SMOKE_ROOT")
	if root.is_empty() or not save_path.begins_with(root.simplify_path() + "/") or not TouchControls.active:
		printerr("Touch regression requires the isolated smoke runner and --touch.")
		get_tree().quit(2)
		return
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	get_tree().root.add_child(hotel)
	get_tree().current_scene = hotel
	var agent: CharacterBody3D = hotel.get_node("Agent")
	var mission: Node3D = hotel.get_node("Mission")
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	await frames(20)

	var start := agent.global_position
	await touch(2, Vector2(170, 500), true)
	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.position = get_viewport().get_final_transform() * Vector2(170, 380)
	Input.parse_input_event(drag)
	await frames(30)
	check(agent.global_position.z < start.z - 0.5, "pushing the stick walks forward")
	await touch(2, Vector2(170, 380), false)
	check(TouchControls.move == Vector2.ZERO, "lifting the thumb stops")

	await touch(2, Vector2(180, 500), true)
	await push(2, Vector2(180, 320))
	check(Input.is_physical_key_pressed(KEY_SHIFT), "pushing past the rim runs")
	await touch(2, Vector2(180, 320), false)
	check(not Input.is_physical_key_pressed(KEY_SHIFT), "lifting the thumb stops running")
	check(not Input.emulate_mouse_from_touch, "a finger is not also a mouse while playing")

	await tap("crouch")
	await frames(20)
	check(bool(agent.get("crouched")), "crouch button holds the stance")
	await tap("crouch")
	await frames(20)
	check(not bool(agent.get("crouched")), "second tap stands up")

	var combat: Node = agent.get("combat")
	var rounds := int(combat.get("rounds"))
	await tap("fire")
	await frames(60)
	check(bool(agent.get("aiming")), "fire with the gun put away takes it out")
	check(int(combat.get("rounds")) == rounds, "without shooting")
	await tap("fire")
	await frames(60)
	check(int(combat.get("rounds")) == rounds - 1, "with the gun up, fire shoots")
	await tap("aim")
	await frames(20)
	await tap("fire")
	await frames(60)
	check(int(combat.get("rounds")) == rounds - 2, "gun drawn but low: one tap raises it and shoots")
	await tap("aim")
	check(not bool(agent.get("aiming")), "aim releases")

	await tap("more")
	await tap("holster")
	await frames(30)
	check(bool(agent.get("weapon_drawn")) == false, "the drawer puts the gun away")

	await tap("bag")
	check(bool(agent.get("field_inventory").get("shown")), "bag button opens the pack")
	check(Input.emulate_mouse_from_touch, "in the pack a finger is a pointer")
	await tap("bag")
	check(not bool(agent.get("field_inventory").get("shown")), "and closes it")

	await tap("map")
	check(get_tree().paused, "map button opens the map")
	await tap("map")
	check(not get_tree().paused, "and closes it")

	var offered: Array = TouchControls.offers("[E] Drag body   [G] Search body")
	check(offered.size() == 2 and offered[0]["label"] == "Drag body" and offered[1]["key"] == KEY_G, "both offers on a prompt get a button")
	check(TouchControls.offers("Door: locked  ·  find the key, or hold [E] to pick it")[0]["label"] == "Hold to pick it", "a hold says so")

	var list: Control = mission.get("side").get("checklist")
	var gun: Control = agent.get("combat").get("weapon_label")
	check(list.visible and not list.get_global_rect().intersects(gun.get_global_rect()), "the optional list stays clear of the gun and its count")

	check(mission.call("touch_choices").is_empty(), "no decisions while playing")
	await tap("pause")
	check(get_tree().paused, "pause button pauses")
	agent.get("pause_menu").call("resume")
	await frames()

	# With the gun up, the view leans onto a man nearly under it, and only then.
	var man: Node3D = mission.call("security_roster")[0]
	agent.global_position = start
	agent.velocity = Vector3.ZERO
	await frames(20)
	var camera: Camera3D = agent.get("camera")
	var ahead := -camera.global_transform.basis.z
	var flat := Vector3(ahead.x, 0, ahead.z).normalized()
	man.global_position = Vector3(camera.global_position.x, start.y, camera.global_position.z) + flat.rotated(Vector3.UP, 0.06) * 4.0
	await frames(6)
	var before: Vector2 = TouchControls.assist_target(agent)
	check(absf(before.x) > 0.02, "a man just off the sight is found")
	var yaw := agent.rotation.y
	await frames(20)
	check(is_equal_approx(agent.rotation.y, yaw), "nothing moves the view with the gun down")
	await tap("aim")
	await frames(90)
	check(TouchControls.assist_target(agent).length() < 0.02, "aiming settles onto his chest")
	await tap("aim")
	man.global_position = Vector3(0.0, -40.0, 0.0)

	# Look speed and inversion, as set in the options.
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(0.0, 10.0)
	agent.set("pending_pitch", 0.0)
	agent.call("_unhandled_input", motion)
	var plain: float = agent.get("pending_pitch")
	check(plain < 0.0, "dragging down looks down")
	GameSettings.look_sensitivity = 2.0
	GameSettings.invert_look = true
	agent.set("pending_pitch", 0.0)
	agent.call("_unhandled_input", motion)
	check(is_equal_approx(float(agent.get("pending_pitch")), -2.0 * plain), "speed and inversion apply to the drag")
	GameSettings.look_sensitivity = 1.0
	GameSettings.invert_look = false
	agent.set("pending_pitch", 0.0)

	mission.set("stage", mission.Stage.DEBRIEF)
	agent.set("controls_enabled", false)
	mission.call("refresh_objective")
	await frames()
	await tap("choice%d" % KEY_2)
	check(int(mission.get("stage")) == mission.Stage.COMPLETE, "a debrief decision can be tapped")
	check(Campaign.intel_choice == "retain", "the tapped decision is the one recorded")
	check(TouchControls.buttons.has("choice%d" % KEY_R), "leaving is offered afterwards")

	if failures == 0:
		print("TOUCH REGRESSION PASSED")
	get_tree().quit(1 if failures > 0 else 0)
