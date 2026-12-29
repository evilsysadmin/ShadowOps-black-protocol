extends Node
# A pad on the desk. Its sticks and buttons become the keys and clicks the game
# already reads, so nothing downstream has to know which hand is on what.
# Held, LB turns the face buttons and the d-pad into a second set.

const DEADZONE := 0.18
# Mouse pixels a second with the right stick hard over.
const LOOK_SPEED := Vector2(1500.0, 950.0)
# A trigger pulled this far is down, and let go below this is up.
const TRIGGER_DOWN := 0.45
const TRIGGER_UP := 0.25

const PLAY := {
	JOY_BUTTON_A: KEY_E, JOY_BUTTON_B: KEY_V, JOY_BUTTON_X: KEY_R, JOY_BUTTON_Y: KEY_SPACE,
	JOY_BUTTON_RIGHT_SHOULDER: KEY_G, JOY_BUTTON_RIGHT_STICK: KEY_Q,
	JOY_BUTTON_DPAD_UP: KEY_F, JOY_BUTTON_DPAD_DOWN: KEY_B,
	JOY_BUTTON_DPAD_LEFT: KEY_X, JOY_BUTTON_DPAD_RIGHT: KEY_H,
	JOY_BUTTON_BACK: KEY_M, JOY_BUTTON_START: KEY_ESCAPE,
}
const SHIFTED := {
	JOY_BUTTON_A: KEY_J, JOY_BUTTON_B: KEY_1, JOY_BUTTON_X: KEY_2, JOY_BUTTON_Y: KEY_L,
	JOY_BUTTON_DPAD_UP: KEY_P, JOY_BUTTON_DPAD_DOWN: KEY_Z,
	JOY_BUTTON_DPAD_LEFT: KEY_I, JOY_BUTTON_DPAD_RIGHT: KEY_O,
	JOY_BUTTON_BACK: KEY_F1, JOY_BUTTON_RIGHT_STICK: KEY_Y,
}
# A choice on screen (the debrief, a search) is numbered: these pick it.
const CHOOSING := {
	JOY_BUTTON_DPAD_LEFT: KEY_1, JOY_BUTTON_DPAD_RIGHT: KEY_2, JOY_BUTTON_DPAD_DOWN: KEY_3,
	JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_X: KEY_R,
}

# A pad has been touched more lately than the keys or the mouse.
var active := false
var move := Vector2.ZERO
# What each held button is holding down, so the right thing is let go.
var holding := {}
var shifting := false
var shift_used := false
var sprinting := false
var aiming := false
var firing := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Menus are ordinary Controls: the engine gives the d-pad to them already,
	# and these two let a pad press and back out.
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var press := InputEventJoypadButton.new()
		press.button_index = pair[1]
		press.device = -1
		InputMap.action_add_event(pair[0], press)

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		active = true
		button(event.button_index, event.pressed)
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) > 0.5:
			active = true
	elif (event is InputEventKey or event is InputEventMouseButton) and not event.has_meta("pad") and not TouchControls.active:
		active = false

func send_key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.set_meta("pad", true)
	Input.parse_input_event(event)

func send_mouse(which: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = which
	event.pressed = down
	event.set_meta("pad", true)
	event.position = get_viewport().get_visible_rect().size * 0.5
	Input.parse_input_event(event)

func hold(id: int, code: Key) -> void:
	holding[id] = code
	send_key(code, true)

func let_go(id: int) -> void:
	if holding.has(id):
		send_key(holding[id], false)
		holding.erase(id)

func button(id: int, down: bool) -> void:
	if not down:
		if id == JOY_BUTTON_LEFT_SHOULDER and shifting:
			shifting = false
			# Tapped on its own it is cover.
			if not shift_used and TouchControls.playing():
				send_key(KEY_C, true)
				send_key(KEY_C, false)
		let_go(id)
		return
	if not TouchControls.playing():
		# The map and the pack are still closed from here; menus take the rest.
		if id == JOY_BUTTON_START:
			hold(id, KEY_ESCAPE)
		return
	if TouchControls.map_open():
		if id in [JOY_BUTTON_BACK, JOY_BUTTON_B]:
			hold(id, KEY_M)
		return
	if TouchControls.inventory() != null:
		if id in [JOY_BUTTON_B, JOY_BUTTON_BACK]:
			hold(id, KEY_I)
		return
	var job := TouchControls.mission()
	if is_instance_valid(job) and job.get("loot_body") != null:
		var looting := {JOY_BUTTON_A: KEY_T, JOY_BUTTON_B: KEY_G, JOY_BUTTON_RIGHT_SHOULDER: KEY_G}
		if looting.has(id):
			hold(id, looting[id])
		return
	if not TouchControls.choices().is_empty():
		if CHOOSING.has(id):
			hold(id, CHOOSING[id])
		return
	if id == JOY_BUTTON_LEFT_SHOULDER:
		shifting = true
		shift_used = false
	elif id == JOY_BUTTON_LEFT_STICK:
		sprinting = not sprinting
		send_key(KEY_SHIFT, sprinting)
	elif shifting and SHIFTED.has(id):
		shift_used = true
		hold(id, SHIFTED[id])
	elif PLAY.has(id):
		hold(id, PLAY[id])

# A stick's push with the slack taken out of the middle.
static func shaped(raw: Vector2) -> Vector2:
	var push := raw.length()
	if push <= DEADZONE:
		return Vector2.ZERO
	return raw / push * minf(1.0, (push - DEADZONE) / (1.0 - DEADZONE))

func release_all() -> void:
	for id in holding.keys():
		let_go(id)
	move = Vector2.ZERO
	shifting = false
	if sprinting:
		sprinting = false
		send_key(KEY_SHIFT, false)
	if aiming:
		aiming = false
		send_mouse(MOUSE_BUTTON_RIGHT, false)
	if firing:
		firing = false
		send_mouse(MOUSE_BUTTON_LEFT, false)

static func pulled(value: float, was: bool) -> bool:
	return value > (TRIGGER_UP if was else TRIGGER_DOWN)

func _process(delta: float) -> void:
	var pads := Input.get_connected_joypads()
	if not active or pads.is_empty():
		return
	if not TouchControls.playing() or TouchControls.inventory() != null or TouchControls.map_open():
		if aiming or firing or sprinting or move != Vector2.ZERO:
			release_all()
		return
	var pad: int = pads[0]
	move = shaped(Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y)))
	if sprinting and move == Vector2.ZERO:
		sprinting = false
		send_key(KEY_SHIFT, false)
	var aim := pulled(Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT), aiming)
	if aim != aiming:
		aiming = aim
		send_mouse(MOUSE_BUTTON_RIGHT, aim)
	var fire := pulled(Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT), firing)
	if fire != firing:
		firing = fire
		send_mouse(MOUSE_BUTTON_LEFT, fire)
	look(shaped(Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))), delta)

func look(stick: Vector2, delta: float) -> void:
	if stick != Vector2.ZERO:
		var motion := InputEventMouseMotion.new()
		# Gentle near the middle, for laying a sight; full speed at the rim.
		motion.relative = stick * stick.length() * LOOK_SPEED * delta
		motion.set_meta("pad", true)
		Input.parse_input_event(motion)
	# A thumb cannot place a sight as a mouse can: the same small pull as on a phone.
	var player := TouchControls.agent()
	if aiming and bool(player.get("aiming")):
		var turn := TouchControls.assist_target(player as Node3D) * (1.0 - exp(-TouchControls.ASSIST_PULL * delta))
		player.set("pending_yaw", float(player.get("pending_yaw")) + turn.x)
		player.set("pending_pitch", float(player.get("pending_pitch")) + turn.y)
