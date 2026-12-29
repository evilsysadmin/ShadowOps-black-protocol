extends CanvasLayer
# On a phone there is no pointer lock and no keyboard, so this draws a stick and
# buttons and feeds the same input events the keyboard and mouse would.
# Menus are ordinary Controls and take taps without any of this.

const FieldHud = preload("res://scripts/field_hud_style.gd")
const Typography = preload("res://scripts/typography.gd")
const Weapons = preload("res://scripts/weapons.gd")

const STICK_RADIUS := 100.0
# Push this far past the rim, as a share of the radius, and the walk is a run.
const RUN_PUSH := 1.4
const LOOK_SCALE := 1.6
# A tap on FIRE with the gun drawn but low raises it and shoots; this long to get there.
const QUEUED_SHOT := 1.5

var active := false
var move := Vector2.ZERO
var pad: Control
var fingers: Dictionary = {}
var toggled: Dictionary = {}
var buttons: Dictionary = {}
var stick_origin := Vector2.ZERO
var stick_at := Vector2.ZERO
var running := false
var more := false
var shot_queued := 0.0
var trigger_down := false
var scene_id := 0
# A thumb cannot place a sight the way a mouse can: with the gun up, the view
# leans towards a man who is already nearly under it. Radians, and a rate.
const ASSIST_CONE := 0.09
const ASSIST_PULL := 5.0
const ASSIST_REACH := 30.0
# The label of what USE is doing, kept while the thumb stays on it.
var holding_label := ""

func _ready() -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	active = OS.get_cmdline_user_args().has("--touch") or on_a_phone()
	set_process(active)
	set_process_input(active)
	if not active:
		return
	pad = Control.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.draw.connect(draw_pad)
	# Phone screens are wider than 16:9: use the width, and spend less per frame.
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	get_tree().root.msaa_3d = Viewport.MSAA_DISABLED
	get_tree().root.scaling_3d_scale = 0.75

# No JavaScriptBridge: the hosting policy forbids eval. An iPad says it is a Mac,
# so a web page on a touch screen that is not a desktop system counts too.
static func on_a_phone() -> bool:
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	return OS.has_feature("web_macos") and DisplayServer.is_touchscreen_available()

# The mouse is "in the game" when captured; a touch screen always is.
func engaged() -> bool:
	return active or Gamepad.active or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

func send_key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func send_mouse(button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	# Mid screen, where nothing of the HUD can swallow the click.
	event.position = get_viewport().get_visible_rect().size * 0.5
	Input.parse_input_event(event)

func tap_key(code: Key) -> void:
	send_key(code, true)
	send_key(code, false)

func scene_node(node_name: String) -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null(node_name) if is_instance_valid(scene) else null

func agent() -> Node:
	return scene_node("Agent")

func mission() -> Node:
	return scene_node("Mission")

func playing() -> bool:
	var player := agent()
	return is_instance_valid(player) and not get_tree().paused and bool(player.get("controls_enabled"))

func inventory() -> Node:
	var player := agent()
	if not is_instance_valid(player):
		return null
	var pack: Variant = player.get("field_inventory")
	return pack if is_instance_valid(pack) and bool(pack.get("shown")) else null

func map_open() -> bool:
	var player := agent()
	if not is_instance_valid(player):
		return false
	var map: Variant = player.get("tactical_map")
	return is_instance_valid(map) and bool(map.get("is_open"))

# What the line on screen offers, as {"key", "label"} for each [E], [G], [1] or [2].
static func offers(text: String) -> Array:
	var found: Array = []
	var tag := RegEx.create_from_string("\\[(E|G|1|2)\\]")
	var marks := tag.search_all(text)
	for i in marks.size():
		var mark: RegExMatch = marks[i]
		var end: int = marks[i + 1].get_start() if i + 1 < marks.size() else text.length()
		var label := text.substr(mark.get_end(), end - mark.get_end()).split("  ·")[0].split("\n")[0].strip_edges()
		if text.substr(0, mark.get_start()).to_lower().contains("hold"):
			label = "Hold " + label
		found.append({"key": {"E": KEY_E, "G": KEY_G, "1": KEY_1, "2": KEY_2}[mark.get_string(1)], "label": label})
	return found

# The prompt label of whoever runs this scene: the mission, or the safehouse.
func prompt_label() -> Label:
	var owner_node: Node = mission()
	if not is_instance_valid(owner_node):
		owner_node = get_tree().current_scene
	if not is_instance_valid(owner_node):
		return null
	var prompt: Variant = owner_node.get("prompt")
	return prompt if prompt is Label else null

# Debrief decisions are numbered keys; here they become buttons.
func choices() -> Array:
	var job := mission()
	if not is_instance_valid(job) or get_tree().paused:
		return []
	return job.call("touch_choices")

func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	var id := scene.get_instance_id() if is_instance_valid(scene) else 0
	if id != scene_id:
		scene_id = id
		release_all()
	# While playing, a finger must not also be a mouse: it would fire and aim.
	var mouse_wanted := not playing() or inventory() != null
	if Input.emulate_mouse_from_touch != mouse_wanted:
		Input.emulate_mouse_from_touch = mouse_wanted
	if (not playing() or inventory() != null) and (not toggled.is_empty() or move != Vector2.ZERO or running):
		release_all()
	advance_queued_shot(delta)
	assist_aim(delta)
	layout()
	tidy_hud()
	pad.queue_redraw()

func advance_queued_shot(delta: float) -> void:
	if shot_queued <= 0.0:
		return
	shot_queued -= delta
	if playing() and bool(agent().get("aiming")):
		shot_queued = 0.0
		send_mouse(MOUSE_BUTTON_LEFT, true)
		if fingers.values().has("fire"):
			trigger_down = true
		else:
			send_mouse(MOUSE_BUTTON_LEFT, false)

# The turn (yaw, pitch) from the view to the nearest chest inside the cone, or
# nothing: somebody standing, in reach and with nothing in the way.
func assist_target(player: Node3D) -> Vector2:
	var camera: Camera3D = player.get("camera")
	var from := camera.global_position
	var ahead := -camera.global_transform.basis.z
	var space := player.get_world_3d().direct_space_state
	var best := ASSIST_CONE
	var turn := Vector2.ZERO
	for group in ["field_security", "targets"]:
		for member in get_tree().get_nodes_in_group(group):
			var man := member as Node3D
			if man == null or int(man.get("health")) <= 0 or not man.visible or player.global_position.distance_to(man.global_position) > ASSIST_REACH:
				continue
			var chest := man.global_position + Vector3(0, 0.75 if man.get("ducked") == true else 1.25, 0)
			var way := (chest - from).normalized()
			var off := ahead.angle_to(way)
			if off >= best:
				continue
			var query := PhysicsRayQueryParameters3D.create(from, chest)
			query.exclude = [player.get_rid()]
			if space.intersect_ray(query).get("collider") != man:
				continue
			best = off
			turn = Vector2(wrapf(atan2(-way.x, -way.z) - atan2(-ahead.x, -ahead.z), -PI, PI), asin(way.y) - asin(ahead.y))
	return turn

func assist_aim(delta: float) -> void:
	if not playing() or not bool(agent().get("aiming")):
		return
	var player: Node3D = agent()
	var turn := assist_target(player) * (1.0 - exp(-ASSIST_PULL * delta))
	if turn == Vector2.ZERO:
		return
	player.set("pending_yaw", float(player.get("pending_yaw")) + turn.x)
	player.set("pending_pitch", float(player.get("pending_pitch")) + turn.y)

# Key hints on the HUD mean nothing here, and the corners belong to the thumbs.
func tidy_hud() -> void:
	var prompt := prompt_label()
	if is_instance_valid(prompt):
		prompt.modulate.a = 0.0 if playing() and prompt.text.begins_with("[") else 1.0
	var player := agent()
	if not is_instance_valid(player):
		return
	for name_of in ["distraction_label", "weight_label"]:
		var label: Variant = player.get(name_of)
		if is_instance_valid(label):
			label.modulate.a = 0.0

# Rebuilt every frame from what can be done right now.
func layout() -> void:
	buttons.clear()
	var area := pad.size
	var options := choices()
	if not options.is_empty():
		row(options.map(func(option): return {"id": "choice%d" % int(option[1]), "label": option[0], "key": option[1]}), area.y - 92.0)
		return
	if map_open():
		buttons["map"] = {"rect": Rect2(area.x * 0.5 - 130.0, area.y - 92.0, 260.0, 72.0), "label": "CLOSE MAP"}
		return
	if not playing():
		return
	var pack := inventory()
	if pack != null:
		var tools := [{"id": "bag", "label": "CLOSE", "key": KEY_I}, {"id": "use_item", "label": "USE", "key": KEY_NONE},
			{"id": "drop", "label": "DROP", "key": KEY_DELETE}, {"id": "turn", "label": "TURN", "key": KEY_R}]
		row(tools, area.y - 80.0, 150.0, 64.0)
		return
	var player := agent()
	var field := bool(player.get("field_mode"))
	var job := mission()
	circle("pause", Vector2(area.x * 0.5 + 170.0, 48.0), 32.0, "II")
	if field:
		circle("map", Vector2(area.x * 0.5 + 90.0, 48.0), 32.0, "MAP")
		circle("bag", Vector2(area.x * 0.5 + 10.0, 48.0), 32.0, "BAG")
		circle("more", Vector2(area.x * 0.5 - 70.0, 48.0), 32.0, "MORE")
	var looting := is_instance_valid(job) and job.get("loot_body") != null
	context_buttons(area, looting)
	if looting:
		var take: Array = []
		for i in mini(int(job.get("loot_panel").get("item_count")), 9):
			take.append({"id": "take%d" % (i + 1), "label": "TAKE %d" % (i + 1), "key": KEY_1 + i})
		take.append({"id": "take_all", "label": "ALL", "key": KEY_T})
		take.append({"id": "loot_close", "label": "DONE", "key": KEY_G})
		row(take, area.y - 80.0, 108.0, 64.0, Vector2(300.0, area.x - 20.0))
		return
	if not field:
		return
	var right := area.x
	if str(player.get("combat").get("weapon_id")) != Weapons.UNARMED:
		circle("fire", Vector2(right - 118.0, area.y - 172.0), 76.0, "FIRE")
		circle("aim", Vector2(right - 112.0, area.y - 340.0), 60.0, "AIM")
		circle("reload", Vector2(right - 250.0, area.y - 340.0), 46.0, "RELOAD")
	circle("crouch", Vector2(right - 272.0, area.y - 100.0), 52.0, "SNEAK")
	circle("jump", Vector2(right - 280.0, area.y - 222.0), 50.0, "JUMP")
	circle("cover", Vector2(right - 390.0, area.y - 100.0), 50.0, "COVER")
	if more:
		var lures := int(player.get("distraction_charges"))
		var extra := [["holster", "HOLSTER"], ["torch", "TORCH"], ["weapon", "SWAP GUN"], ["lure", "LURE %d" % lures],
			["shoulder", "SIDE"], ["dressing", "BANDAGE"], ["gear", "GEAR"], ["jobs", "JOBS"], ["glasses", "GLASSES"]]
		if player.has_method("face_choices") and player.call("face_choices").size() > 1:
			extra.append(["face", "DISGUISE"])
		if Campaign.owns_equipment("rf_jammer"):
			extra.append(["jam", "JAMMER"])
		for i in extra.size():
			var at := Vector2(area.x * 0.5 - 250.0 + 135.0 * (i % 4), 100.0 + 74.0 * floorf(i / 4.0))
			buttons[extra[i][0]] = {"rect": Rect2(at, Vector2(125.0, 64.0)), "label": extra[i][1]}

# The offers on the prompt line, stacked in the middle above the bottom edge.
func context_buttons(area: Vector2, looting: bool) -> void:
	var prompt := prompt_label()
	var found: Array = offers(prompt.text) if is_instance_valid(prompt) else []
	var y := area.y - (170.0 if looting else 100.0)
	var held := fingers.values().has("use")
	if held and not found.any(func(offer): return offer["key"] == KEY_E):
		found.append({"key": KEY_E, "label": holding_label})
	for offer in found:
		var id := "use" if offer["key"] == KEY_E else "search"
		buttons[id] = {"rect": Rect2(area.x * 0.5 - 190.0, y, 330.0, 72.0), "label": offer["label"]}
		y -= 84.0

func row(entries: Array, y: float, width := 250.0, height := 68.0, span := Vector2.ZERO) -> void:
	if span == Vector2.ZERO:
		span = Vector2(20.0, pad.size.x - 20.0)
	width = minf(width, (span.y - span.x) / entries.size() - 10.0)
	var x := (span.x + span.y - (width + 10.0) * entries.size() + 10.0) * 0.5
	for entry in entries:
		buttons[entry["id"]] = {"rect": Rect2(x, y, width, height), "label": entry["label"], "key": entry["key"]}
		x += width + 10.0

func circle(id: String, centre: Vector2, radius: float, label: String) -> void:
	buttons[id] = {"rect": Rect2(centre - Vector2(radius, radius), Vector2(radius, radius) * 2.0), "label": label, "round": true}

func button_at(at: Vector2) -> String:
	for id in buttons:
		var button: Dictionary = buttons[id]
		var rect: Rect2 = button["rect"]
		if button.has("round"):
			# A little slack: thumbs are not cursors.
			if at.distance_to(rect.get_center()) <= rect.size.x * 0.5 + 8.0:
				return id
		elif rect.has_point(at):
			return id
	return ""

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_down(event.index, event.position)
		else:
			touch_up(event.index)
	elif event is InputEventScreenDrag:
		drag(event.index, event.position, event.relative)

func touch_down(finger: int, at: Vector2) -> void:
	var id := button_at(at)
	if not id.is_empty():
		fingers[finger] = id
		press(id)
		get_viewport().set_input_as_handled()
		return
	if not playing() or inventory() != null:
		return
	if at.x < pad.size.x * 0.4 and at.y > pad.size.y * 0.3 and not fingers.values().has("stick"):
		fingers[finger] = "stick"
		stick_origin = at
		stick_at = at
	else:
		fingers[finger] = "look"

func drag(finger: int, at: Vector2, relative: Vector2) -> void:
	var role: String = fingers.get(finger, "")
	if role == "stick":
		stick_at = at
		var push := (at - stick_origin) / STICK_RADIUS
		move = push.limit_length()
		set_running(push.length() > RUN_PUSH)
	elif role == "look" or role == "lure" or role == "fire":
		var motion := InputEventMouseMotion.new()
		motion.relative = relative * LOOK_SCALE
		Input.parse_input_event(motion)

func set_running(on: bool) -> void:
	if on != running:
		running = on
		send_key(KEY_SHIFT, on)

func touch_up(finger: int) -> void:
	var role: String = fingers.get(finger, "")
	fingers.erase(finger)
	match role:
		"stick":
			move = Vector2.ZERO
			set_running(false)
		"lure":
			send_key(KEY_F, false)
			more = false
		"use":
			send_key(KEY_E, false)
		"jump":
			send_key(KEY_SPACE, false)
		"fire":
			if trigger_down:
				trigger_down = false
				send_mouse(MOUSE_BUTTON_LEFT, false)

func press(id: String) -> void:
	var button: Dictionary = buttons[id]
	if button.has("key") and id != "use_item":
		tap_key(button["key"])
		return
	match id:
		"pause":
			release_all()
			tap_key(KEY_ESCAPE)
		"use":
			holding_label = button["label"]
			send_key(KEY_E, true)
		"search":
			tap_key(KEY_G)
		"use_item":
			use_picked()
		"map":
			release_all()
			tap_key(KEY_M)
		"bag":
			release_all()
			tap_key(KEY_I)
		"more":
			more = not more
		"jump":
			send_key(KEY_SPACE, true)
		"cover":
			tap_key(KEY_C)
		"reload":
			tap_key(KEY_R)
		"crouch":
			tap_key(KEY_V)
		"lure":
			send_key(KEY_F, true)
		"fire":
			fire()
		"aim":
			set_aim(not toggled.has("aim"))
		"holster", "torch", "weapon", "shoulder", "dressing", "gear", "jobs", "glasses", "face", "jam":
			more = false
			tap_key({"holster": KEY_H, "torch": KEY_L, "weapon": KEY_X, "shoulder": KEY_Q,
				"dressing": KEY_B, "gear": KEY_Z, "jobs": KEY_O, "glasses": KEY_P, "face": KEY_J, "jam": KEY_Y}[id])

# With the gun up the trigger follows the thumb, so an automatic keeps firing.
func fire() -> void:
	if toggled.has("aim") and bool(agent().get("aiming")):
		trigger_down = true
		send_mouse(MOUSE_BUTTON_LEFT, true)
		return
	# As with a click: a gun that is put away only comes out on the first tap.
	var drawn := bool(agent().get("weapon_drawn"))
	set_aim(true)
	if drawn:
		shot_queued = QUEUED_SHOT

# USE in the pack does what a right click does, on the thing last touched.
func use_picked() -> void:
	var pack := inventory()
	if pack == null:
		return
	var view: Control = pack.get("view")
	var picked: Dictionary = view.get("picked")
	if not picked.is_empty():
		view.set("picked", {})
		view.emit_signal("quick", picked)

func set_aim(on: bool) -> void:
	if on == toggled.has("aim"):
		return
	if on:
		toggled["aim"] = true
	else:
		toggled.erase("aim")
		shot_queued = 0.0
	send_mouse(MOUSE_BUTTON_RIGHT, on)

func release_all() -> void:
	for finger in fingers.keys():
		if fingers[finger] in ["lure", "use", "jump", "fire"]:
			touch_up(finger)
	set_aim(false)
	set_running(false)
	fingers.clear()
	move = Vector2.ZERO
	more = false

func lit(id: String) -> bool:
	if toggled.has(id) or fingers.values().has(id):
		return true
	if id == "more":
		return more
	var player := agent()
	return id == "crouch" and is_instance_valid(player) and bool(player.get("sneak_latched"))

func draw_pad() -> void:
	var font: Font = Typography.HEADING
	if playing() and inventory() == null:
		var held: bool = fingers.values().has("stick")
		var home := stick_origin if held else Vector2(180.0, pad.size.y - 205.0)
		pad.draw_circle(home, STICK_RADIUS, Color(0.03, 0.06, 0.075, 0.32))
		pad.draw_arc(home, STICK_RADIUS, 0.0, TAU, 48, Color(FieldHud.ACCENT, 0.5), 2.0, true)
		pad.draw_circle(home + move * STICK_RADIUS, 38.0, Color(FieldHud.AMBER if running else FieldHud.ACCENT, 0.55 if held else 0.28))
		if running:
			pad.draw_string(font, home + Vector2(-STICK_RADIUS, -STICK_RADIUS - 12.0), "RUN", HORIZONTAL_ALIGNMENT_CENTER, STICK_RADIUS * 2.0, 20, FieldHud.AMBER)
	for id in buttons:
		var button: Dictionary = buttons[id]
		var rect: Rect2 = button["rect"]
		var on := lit(id)
		var solid: bool = button.has("key") or id in ["use", "search"]
		var fill := Color(FieldHud.ACCENT, 0.75) if on else Color(0.03, 0.06, 0.075, 0.92 if solid else 0.5)
		var ink := Color(0.03, 0.09, 0.09) if on else FieldHud.TEXT
		if button.has("round"):
			pad.draw_circle(rect.get_center(), rect.size.x * 0.5, fill)
			pad.draw_arc(rect.get_center(), rect.size.x * 0.5, 0.0, TAU, 40, Color(FieldHud.ACCENT, 0.8), 2.0, true)
		else:
			pad.draw_rect(rect, fill)
			pad.draw_rect(rect, FieldHud.ACCENT, false, 2.0)
		var size_px := 22 if not button.has("round") else (22 if rect.size.x > 90.0 else 17)
		var label: String = button["label"]
		while size_px > 13 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > rect.size.x - 10.0:
			size_px -= 1
		pad.draw_string(font, Vector2(rect.position.x + 4.0, rect.get_center().y + size_px * 0.35), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 8.0, size_px, ink)
