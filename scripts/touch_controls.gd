extends CanvasLayer
# On a phone there is no pointer lock and no keyboard, so this draws a stick and
# a few buttons and feeds the same input events the keyboard and mouse would.
# Menus are ordinary Controls and take taps without any of this.

const FieldHud = preload("res://scripts/field_hud_style.gd")

const STICK_RADIUS := 92.0
const LOOK_SCALE := 1.7

var active := false
var move := Vector2.ZERO
var pad: Control
var fingers: Dictionary = {}
var toggled: Dictionary = {}
var buttons: Dictionary = {}
var stick_origin := Vector2.ZERO
var stick_at := Vector2.ZERO
var scene_id := 0

func _ready() -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	active = OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.get_cmdline_user_args().has("--touch")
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

# The mouse is "in the game" when captured; a touch screen always is.
func engaged() -> bool:
	return active or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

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
	Input.parse_input_event(event)

func tap_key(code: Key) -> void:
	send_key(code, true)
	send_key(code, false)

func scene_node(node_name: String) -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null(node_name) if is_instance_valid(scene) else null

func agent() -> Node:
	return scene_node("Agent")

func playing() -> bool:
	var player := agent()
	return is_instance_valid(player) and not get_tree().paused and bool(player.get("controls_enabled"))

# What the prompt on screen offers to do, if it is something E does.
func context_action() -> String:
	var owner_node: Node = scene_node("Mission")
	if not is_instance_valid(owner_node):
		owner_node = get_tree().current_scene
	if not is_instance_valid(owner_node):
		return ""
	var prompt: Variant = owner_node.get("prompt")
	if prompt is Label and prompt.text.begins_with("[E] "):
		return prompt.text.trim_prefix("[E] ")
	return ""

# Debrief decisions are numbered keys; here they become buttons.
func choices() -> Array:
	var mission := scene_node("Mission")
	if not is_instance_valid(mission) or get_tree().paused:
		return []
	return mission.call("touch_choices")

func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	var id := scene.get_instance_id() if is_instance_valid(scene) else 0
	if id != scene_id:
		scene_id = id
		release_all()
	layout()
	if not playing() and (not toggled.is_empty() or move != Vector2.ZERO):
		release_all()
	pad.queue_redraw()

# Rebuilt every frame from what can be done right now.
func layout() -> void:
	buttons.clear()
	var area := pad.size
	var right := area.x
	var options := choices()
	if not options.is_empty():
		var width := minf(250.0, (area.x - 40.0) / options.size() - 12.0)
		var x := (area.x - (width + 12.0) * options.size() + 12.0) * 0.5
		for option in options:
			buttons["choice%d" % int(option[1])] = {"rect": Rect2(x, area.y - 92.0, width, 68.0), "label": option[0], "key": option[1]}
			x += width + 12.0
		return
	if not playing():
		return
	circle("pause", Vector2(right * 0.5 + 130.0, 46.0), 30.0, "II")
	var action := context_action()
	if not action.is_empty():
		buttons["use"] = {"rect": Rect2(area.x * 0.5 - 200.0, area.y - 98.0, 400.0, 76.0), "label": action}
	circle("run", Vector2(330.0, area.y - 120.0), 42.0, "RUN")
	if not bool(agent().get("field_mode")):
		return
	circle("aim", Vector2(right - 92.0, area.y - 320.0), 54.0, "AIM")
	if toggled.has("aim"):
		circle("fire", Vector2(right - 110.0, area.y - 180.0), 66.0, "FIRE")
		circle("reload", Vector2(right - 96.0, area.y - 440.0), 40.0, "RELOAD")
	circle("crouch", Vector2(right - 236.0, area.y - 250.0), 48.0, "CROUCH")
	circle("lure", Vector2(right - 260.0, area.y - 130.0), 48.0, "LURE")
	circle("cover", Vector2(right - 380.0, area.y - 120.0), 44.0, "COVER")
	circle("shoulder", Vector2(right - 222.0, area.y - 370.0), 34.0, "SIDE")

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
	if not playing():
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
		move = ((at - stick_origin) / STICK_RADIUS).limit_length()
	elif role == "look" or role == "lure" or role == "fire":
		var motion := InputEventMouseMotion.new()
		motion.relative = relative * LOOK_SCALE
		Input.parse_input_event(motion)

func touch_up(finger: int) -> void:
	var role: String = fingers.get(finger, "")
	fingers.erase(finger)
	if role == "stick":
		move = Vector2.ZERO
	elif role == "lure":
		send_key(KEY_F, false)

func press(id: String) -> void:
	if id.begins_with("choice"):
		tap_key(buttons[id]["key"])
		return
	match id:
		"pause":
			release_all()
			tap_key(KEY_ESCAPE)
		"use":
			tap_key(KEY_E)
		"cover":
			tap_key(KEY_C)
		"reload":
			tap_key(KEY_R)
		"shoulder":
			tap_key(KEY_Q)
		"lure":
			send_key(KEY_F, true)
		"fire":
			send_mouse(MOUSE_BUTTON_LEFT, true)
			send_mouse(MOUSE_BUTTON_LEFT, false)
		"aim", "run", "crouch":
			set_toggle(id, not toggled.has(id))

func set_toggle(id: String, on: bool) -> void:
	if on:
		toggled[id] = true
	else:
		toggled.erase(id)
	match id:
		"aim":
			send_mouse(MOUSE_BUTTON_RIGHT, on)
		"run":
			send_key(KEY_SHIFT, on)
		"crouch":
			send_key(KEY_CTRL, on)

func release_all() -> void:
	for id in toggled.keys():
		set_toggle(id, false)
	if fingers.values().has("lure"):
		send_key(KEY_F, false)
	fingers.clear()
	move = Vector2.ZERO

func draw_pad() -> void:
	var font := ThemeDB.fallback_font
	if playing():
		var held: bool = fingers.values().has("stick")
		var home := stick_origin if held else Vector2(170.0, pad.size.y - 205.0)
		pad.draw_circle(home, STICK_RADIUS, Color(0.03, 0.06, 0.075, 0.32))
		pad.draw_arc(home, STICK_RADIUS, 0.0, TAU, 48, Color(FieldHud.ACCENT, 0.5), 2.0, true)
		pad.draw_circle(home + move * STICK_RADIUS, 36.0, Color(FieldHud.ACCENT, 0.5 if held else 0.28))
	for id in buttons:
		var button: Dictionary = buttons[id]
		var rect: Rect2 = button["rect"]
		var lit: bool = toggled.has(id) or fingers.values().has(id)
		var fill := Color(FieldHud.ACCENT, 0.75) if lit else Color(0.03, 0.06, 0.075, 1.0 if id == "use" or id.begins_with("choice") else 0.55)
		var ink := Color(0.03, 0.09, 0.09) if lit else FieldHud.TEXT
		if button.has("round"):
			pad.draw_circle(rect.get_center(), rect.size.x * 0.5, fill)
			pad.draw_arc(rect.get_center(), rect.size.x * 0.5, 0.0, TAU, 40, Color(FieldHud.ACCENT, 0.8), 2.0, true)
		else:
			pad.draw_rect(rect, fill)
			pad.draw_rect(rect, FieldHud.ACCENT, false, 2.0)
		var size_px := 22 if not button.has("round") else (17 if rect.size.x > 80.0 else 14)
		var label: String = button["label"]
		while size_px > 12 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > rect.size.x - 10.0:
			size_px -= 1
		pad.draw_string(font, Vector2(rect.position.x, rect.get_center().y + size_px * 0.35), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size_px, ink)
