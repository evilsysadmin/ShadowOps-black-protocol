extends Control
# The armory's close look at one weapon: the model itself, large, turned by
# dragging, with the maker's marks near enough to read.

signal closed

const VisualRig = preload("res://scripts/character_visual.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Typography = preload("res://scripts/typography.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")

const FOV := 28.0
const FILL := 0.86
const MIN_ZOOM := 1.0
const MAX_ZOOM := 4.0
const MAX_TILT := 1.2
const DRAG_TURN := 0.008
const IDLE_TURN := 0.35

var weapon_id := ""
var yaw := 0.0
var tilt := 0.0
var zoom := 1.0
var pan := Vector2.ZERO
var idle := true

var view: SubViewport
var frame: SubViewportContainer
var tilt_pivot: Node3D
var yaw_pivot: Node3D
var model: Node3D
var camera: Camera3D
var bounds := AABB()
var title: Label
var note: Label
var stats: Label
var close_button: Button
var fingers: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.030, 0.043, 0.052)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	title = label(column, 34, FieldHud.TEXT)
	Typography.title(title, 34)
	note = label(column, 17, FieldHud.MUTED)
	build_stage(column)
	stats = label(column, 17, FieldHud.AMBER)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(bar)
	button(bar, "< Previous", step.bind(-1))
	button(bar, "Zoom -", zoom_by.bind(1.0 / 1.35))
	button(bar, "Zoom +", zoom_by.bind(1.35))
	button(bar, "Next >", step.bind(1))
	close_button = button(bar, "Close", close)
	visible = false
	set_process(false)

func label(parent: Control, size: int, tint: Color) -> Label:
	var made := Label.new()
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", tint)
	parent.add_child(made)
	return made

func button(parent: Control, text: String, on_press: Callable) -> Button:
	var made := Button.new()
	made.text = text
	made.custom_minimum_size = Vector2(150, 48)
	made.pressed.connect(on_press)
	parent.add_child(made)
	return made

func build_stage(parent: Control) -> void:
	frame = SubViewportContainer.new()
	frame.stretch = true
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	frame.mouse_default_cursor_shape = Control.CURSOR_DRAG
	frame.gui_input.connect(handle)
	frame.resized.connect(place_camera)
	parent.add_child(frame)
	view = SubViewport.new()
	view.own_world_3d = true
	view.gui_disable_input = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	frame.add_child(view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.085, 0.105, 0.120)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.58, 0.64)
	env.ambient_light_energy = 0.55
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	for setup in [[Vector3(-35, 50, 0), 2.0, Color(1.0, 0.94, 0.84)], [Vector3(-20, -130, 0), 1.0, Color(0.45, 0.80, 0.92)], [Vector3(25, 110, 0), 0.7, Color(0.9, 0.9, 1.0)]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = setup[0]
		light.light_energy = setup[1]
		light.light_color = setup[2]
		view.add_child(light)
	# Turned by hand every frame, so never physics-interpolated.
	tilt_pivot = Node3D.new()
	tilt_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.add_child(tilt_pivot)
	yaw_pivot = Node3D.new()
	tilt_pivot.add_child(yaw_pivot)
	model = Node3D.new()
	yaw_pivot.add_child(model)
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.01
	view.add_child(camera)

func open(id: String) -> void:
	if not Weapons.known(id):
		return
	visible = true
	set_process(true)
	show_weapon(id)
	close_button.grab_focus()

func show_weapon(id: String) -> void:
	weapon_id = id
	for child in model.get_children():
		model.remove_child(child)
		child.queue_free()
	bounds = AABB()
	var first := true
	for part in VisualRig.load_weapon_parts(Weapons.CATALOG[id]["model"]):
		var mesh := MeshInstance3D.new()
		mesh.name = part["name"]
		mesh.mesh = part["mesh"]
		mesh.transform = part["transform"]
		VisualRig.finish_part(mesh, str(part["name"]))
		model.add_child(mesh)
		var box: AABB = part["transform"] * part["mesh"].get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	model.position = -bounds.get_center()
	title.text = Weapons.display_name(id)
	note.text = str(Weapons.CATALOG[id]["note"])
	stats.text = Weapons.stats_line(id)
	reset_view()

# Side on, muzzle to the right, a little turned so the slide and grip catch light.
func reset_view() -> void:
	yaw = -0.25
	tilt = -0.12
	zoom = MIN_ZOOM
	pan = Vector2.ZERO
	idle = true
	fingers.clear()
	turn()
	place_camera()

# Previous and next run through the whole catalogue, not only what is on sale.
func step(direction: int) -> void:
	var order: Array = Weapons.CATALOG.keys()
	show_weapon(order[posmod(order.find(weapon_id) + direction, order.size())])

func turn() -> void:
	yaw_pivot.rotation.y = yaw
	tilt_pivot.rotation.z = tilt

func drag(amount: Vector2) -> void:
	idle = false
	yaw = wrapf(yaw + amount.x * DRAG_TURN, -PI, PI)
	tilt = clampf(tilt - amount.y * DRAG_TURN, -MAX_TILT, MAX_TILT)
	turn()

func zoom_by(factor: float) -> void:
	idle = false
	zoom = clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
	slide(Vector2.ZERO)

# Moves the view across the weapon, only as far as zooming has pushed it off screen.
func slide(amount: Vector2) -> void:
	var height := maxf(frame.size.y, 1.0)
	var metres := 2.0 * distance() * tan(deg_to_rad(FOV) * 0.5) / height
	var reach := bounds.get_longest_axis_size() * 0.5 * (1.0 - 1.0 / zoom)
	pan += Vector2(-amount.x, amount.y) * metres
	pan = pan.limit_length(reach)
	place_camera()

func distance() -> float:
	var aspect := maxf(frame.size.x, 1.0) / maxf(frame.size.y, 1.0)
	var length := maxf(bounds.size.x, bounds.size.z)
	var span := maxf(length / aspect, bounds.size.y)
	return span / (2.0 * tan(deg_to_rad(FOV) * 0.5) * FILL * zoom) + minf(bounds.size.x, bounds.size.z) * 0.5

# The camera looks along -X, so the screen's right is -Z.
func place_camera() -> void:
	if camera == null or bounds.size == Vector3.ZERO:
		return
	var aim := Vector3(0.0, pan.y, -pan.x)
	camera.position = aim + Vector3(distance(), 0.0, 0.0)
	camera.rotation = Vector3(0.0, PI / 2.0, 0.0)

# One finger or the left button turns it; the right button slides it; two
# fingers pinch and slide. The wheel zooms.
func handle(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			fingers[event.index] = event.position
		else:
			fingers.erase(event.index)
	elif event is InputEventScreenDrag:
		if fingers.size() == 2 and fingers.has(event.index):
			var other := Vector2.ZERO
			for index in fingers:
				if index != event.index:
					other = fingers[index]
			var before: Vector2 = fingers[event.index]
			var spread := before.distance_to(other)
			if spread > 1.0:
				zoom_by(event.position.distance_to(other) / spread)
			slide((event.position - before) * 0.5)
		fingers[event.index] = event.position
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / 1.15)
	elif event is InputEventMouseMotion and fingers.size() < 2:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			drag(event.relative)
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			slide(event.relative)

func _process(delta: float) -> void:
	if idle:
		# A slow sway either side of the profile, never edge on.
		yaw = -0.25 + sin(Time.get_ticks_msec() * 0.001 * IDLE_TURN * 2.0) * IDLE_TURN
		turn()

func close() -> void:
	if not visible:
		return
	visible = false
	set_process(false)
	fingers.clear()
	closed.emit()
