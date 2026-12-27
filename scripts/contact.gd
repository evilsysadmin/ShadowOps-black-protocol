extends Control

const ScreenDress = preload("res://scripts/screen_dress.gd")
const Typography = preload("res://scripts/typography.gd")
const Handler = preload("res://scripts/handler_dialogue.gd")
const VisualRig = preload("res://scripts/character_visual.gd")
var portrait_viewport: SubViewport
var portrait_rig: VisualRig
var portrait_camera: Camera3D
var portrait_caption: Label
var reaction_kind := ""
var reaction_elapsed := 0.0
var reaction_duration := 0.0
const BASE_FOV := 27.0
const FieldHud = preload("res://scripts/field_hud_style.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
var panel: VBoxContainer
var message: Label
var status: Label
var choices: VBoxContainer
var return_button: Button
var transitioning := false
var pending_choice := ""
var selected_attitude := ""
var pending_attitude := ""
var confirmation: ConfirmationDialog
var contract_button: Button
var contract_confirmation: ConfirmationDialog
var attitude_panel: VBoxContainer
var attitude_picker: OptionButton
var attitude_exchange: Label

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.035, 0.065, 0.08)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ScreenDress.apply(self)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shell := HBoxContainer.new()
	shell.add_theme_constant_override("separation", 32)
	center.add_child(shell)
	build_portrait(shell)
	panel = VBoxContainer.new()
	panel.custom_minimum_size.x = 620
	panel.add_theme_constant_override("separation", 14)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shell.add_child(panel)
	add_line("SHADOWOPS / ENCRYPTED CHANNEL", 18, Color(0.50, 0.80, 0.75))
	add_line("HANDLER", 34, Color(0.94, 0.94, 0.90))
	message = add_line("", 20, Color(0.85, 0.89, 0.89))
	Typography.typed(message)
	status = add_line("", 18, Color(0.66, 0.83, 0.80))
	build_attitudes()
	choices = VBoxContainer.new()
	choices.add_theme_constant_override("separation", 10)
	panel.add_child(choices)
	add_choice("Coordinate intelligence (+1 trust)", "coordinate")
	add_choice("Keep operational autonomy (-1 trust, +1 leverage)", "autonomy")
	contract_button = Button.new()
	contract_button.custom_minimum_size.y = 44
	contract_button.pressed.connect(request_contract)
	panel.add_child(contract_button)
	contract_confirmation = ConfirmationDialog.new()
	contract_confirmation.title = "Exclusive official contract"
	contract_confirmation.dialog_text = "Accept the official contract? Complete Silent Archive without damage for 30 credits and +1 trust. This permanently excludes Rook's contract."
	contract_confirmation.confirmed.connect(commit_contract)
	add_child(contract_confirmation)
	return_button = Button.new()
	return_button.text = "Return to field records"
	return_button.custom_minimum_size.y = 44
	return_button.pressed.connect(go_back)
	panel.add_child(return_button)
	confirmation = ConfirmationDialog.new()
	confirmation.title = "Permanent campaign choice"
	confirmation.confirmed.connect(commit_choice)
	confirmation.canceled.connect(clear_pending)
	add_child(confirmation)
	refresh()
	return_button.grab_focus()

# An isolated, presentation-only camera feed. No field agent, physics or save writes.
func build_portrait(parent: HBoxContainer) -> void:
	var frame := VBoxContainer.new()
	frame.custom_minimum_size.x = 300
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.add_theme_constant_override("separation", 8)
	parent.add_child(frame)
	var channel := Label.new()
	channel.text = "SECURE CHANNEL  /  01"
	channel.add_theme_color_override("font_color", Color(0.50, 0.80, 0.75))
	frame.add_child(channel)
	var display := SubViewportContainer.new()
	display.custom_minimum_size = Vector2(300, 330)
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.stretch = true
	frame.add_child(display)
	portrait_viewport = SubViewport.new()
	portrait_viewport.size = Vector2i(300, 330)
	portrait_viewport.own_world_3d = true
	portrait_viewport.gui_disable_input = true
	portrait_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	display.add_child(portrait_viewport)
	var stage := Node3D.new()
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	portrait_viewport.add_child(stage)
	var environment_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.025, 0.05, 0.065)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.40, 0.53, 0.59)
	env.ambient_light_energy = 0.32
	environment_node.environment = env
	stage.add_child(environment_node)
	portrait_rig = VisualRig.new()
	portrait_rig.look = "handler"
	stage.add_child(portrait_rig)
	portrait_rig.build(Color(0.12, 0.17, 0.21), Color(0.08, 0.11, 0.13))
	portrait_rig.rotation.y = -0.18
	var key := OmniLight3D.new()
	key.position = Vector3(-1.0, 2.3, -1.6)
	key.light_color = Color(0.73, 0.87, 0.98)
	key.light_energy = 1.8
	key.omni_range = 4.0
	stage.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(1.0, 1.8, 0.7)
	rim.light_color = Color(0.26, 0.80, 0.73)
	rim.light_energy = 1.3
	rim.omni_range = 3.0
	stage.add_child(rim)
	portrait_camera = Camera3D.new()
	portrait_camera.position = Vector3(0.12, 1.58, -1.95)
	portrait_camera.fov = BASE_FOV
	stage.add_child(portrait_camera)
	portrait_camera.look_at(Vector3(0.0, 1.40, 0.0))
	portrait_camera.current = true
	portrait_caption = Label.new()
	portrait_caption.text = "HANDLER  /  REMOTE CONTACT"
	FieldHud.dress(portrait_caption, 15, FieldHud.ACCENT, true)
	frame.add_child(portrait_caption)
	build_feed_backdrop(stage)

func _process(delta: float) -> void:
	if is_instance_valid(portrait_rig) and is_visible_in_tree() and not transitioning:
		advance_portrait(delta)

# Camera-facing background, independent of the actual campaign world.
func build_feed_backdrop(stage: Node3D) -> void:
	var wall := MeshInstance3D.new()
	wall.name = "FeedBackdrop"
	var geometry := BoxMesh.new()
	geometry.size = Vector3(3.2, 2.8, 0.08)
	wall.mesh = geometry
	var material := Kinds.standard()
	material.albedo_color = Color(0.045, 0.075, 0.09)
	material.roughness = 0.92
	wall.material_override = material
	wall.position = Vector3(0, 1.4, 0.85)
	stage.add_child(wall)
	var strip_mesh := BoxMesh.new()
	strip_mesh.size = Vector3(0.026, 1.8, 0.035)
	var strip_mat := Kinds.standard()
	strip_mat.albedo_color = Color(0.13, 0.37, 0.36)
	strip_mat.emission_enabled = true
	strip_mat.emission = strip_mat.albedo_color
	strip_mat.emission_energy_multiplier = 0.35
	for x in [-0.69, 0.72]:
		var strip := MeshInstance3D.new()
		strip.mesh = strip_mesh
		strip.material_override = strip_mat
		strip.position = Vector3(x, 1.5, 0.79)
		stage.add_child(strip)

# These are authored acting cues, not inferred emotions or changes to reputation.
func start_reaction(kind: String) -> void:
	if not kind in ["professional", "diplomatic", "sarcastic", "aggressive", "agreement", "contract"]:
		reaction_kind = ""
		reaction_duration = 0.0
		reaction_elapsed = 0.0
		portrait_caption.text = "HANDLER  /  REMOTE CONTACT"
		return
	reaction_kind = kind
	reaction_elapsed = 0.0
	reaction_duration = 1.8
	portrait_caption.text = "HANDLER  /  RESPONDING"

static func reaction_pose(kind: String, progress: float) -> Vector3:
	var p := clampf(progress, 0.0, 1.0)
	var envelope := sin(p * PI)
	match kind:
		"professional", "agreement", "contract":
			return Vector3(0.12 * sin(p * TAU) * envelope, 0.0, 0.06 * envelope)
		"diplomatic":
			return Vector3(0.075 * sin(p * TAU) * envelope, 0.025 * envelope, 0.10 * envelope)
		"sarcastic":
			return Vector3(-0.035 * envelope, 0.15 * envelope, -0.035 * envelope)
		"aggressive":
			return Vector3(-0.10 * envelope, -0.08 * envelope, -0.075 * envelope)
	return Vector3.ZERO

# Silent procedural speech motion, not audio-driven lip synchronization.
static func facial_acting(kind: String, progress: float) -> Vector3:
	var p := clampf(progress, 0.0, 1.0)
	var envelope := sin(p * PI)
	var syllable := absf(sin(p * TAU * 5.0 + 0.25 * sin(p * TAU * 2.0)))
	var speech := envelope * (0.12 + 0.88 * syllable)
	match kind:
		"professional", "agreement", "contract":
			return Vector3(speech * 0.65, 0.18 * envelope, 0.18 * envelope)
		"diplomatic":
			return Vector3(speech * 0.75, 0.45 * envelope, 0.45 * envelope)
		"sarcastic":
			return Vector3(speech * 0.60, 0.82 * envelope, -0.14 * envelope)
		"aggressive":
			return Vector3(speech * 0.90, -0.65 * envelope, -0.65 * envelope)
	return Vector3.ZERO

func advance_portrait(delta: float) -> void:
	var dt := maxf(delta, 0.0)
	portrait_rig.animate_pose(dt, 0.0, false, false)
	# Reset axes not owned by the locomotion rig before applying additive acting.
	portrait_rig.head.rotation.z = 0.0
	var face := Vector3.ZERO
	if reaction_duration > 0.0:
		reaction_elapsed = minf(reaction_elapsed + dt, reaction_duration)
		var progress := reaction_elapsed / reaction_duration
		var pose := reaction_pose(reaction_kind, progress)
		face = facial_acting(reaction_kind, progress)
		portrait_rig.head.rotation.x += pose.x
		portrait_rig.head.rotation.z += pose.y
		portrait_rig.torso.rotation.x += pose.z
		portrait_rig.shoulders[1].rotation.x += 0.25 * sin(progress * PI)
		portrait_rig.elbows[1].rotation.x += 0.40 * sin(progress * PI)
		if reaction_elapsed >= reaction_duration:
			start_reaction("")
			face = Vector3.ZERO
	portrait_rig.advance_face(dt, face.x, face.y, face.z)
	var target_fov := 23.5 if reaction_duration > 0.0 else BASE_FOV
	portrait_camera.fov = lerpf(portrait_camera.fov, target_fov, 1.0 - exp(-5.5 * dt))

func add_line(content: String, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	Typography.title(label, size)
	label.add_theme_color_override("font_color", tint)
	panel.add_child(label)
	return label

func add_choice(content: String, choice: String) -> void:
	var button := Button.new()
	button.text = content
	button.custom_minimum_size.y = 46
	button.pressed.connect(request_choice.bind(choice))
	choices.add_child(button)

func build_attitudes() -> void:
	attitude_panel = VBoxContainer.new()
	attitude_panel.add_theme_constant_override("separation", 6)
	panel.add_child(attitude_panel)
	var row := HBoxContainer.new()
	attitude_panel.add_child(row)
	var title := Label.new()
	title.text = "Review hotel operation"
	row.add_child(title)
	attitude_picker = OptionButton.new()
	attitude_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attitude_picker.add_item("Choose an attitude…")
	for attitude in Handler.ATTITUDES:
		attitude_picker.add_item(attitude.capitalize())
	attitude_picker.item_selected.connect(select_attitude)
	row.add_child(attitude_picker)
	attitude_exchange = Label.new()
	attitude_exchange.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	attitude_exchange.add_theme_font_size_override("font_size", 17)
	attitude_exchange.add_theme_color_override("font_color", Color(0.75, 0.87, 0.88))
	attitude_exchange.text = "Optional exchange · no campaign changes"
	attitude_panel.add_child(attitude_exchange)

func select_attitude(index: int) -> void:
	if transitioning or not attitude_panel.visible or index < 0 or index > Handler.ATTITUDES.size():
		return
	selected_attitude = "" if index == 0 else Handler.ATTITUDES[index - 1]
	if index == 0:
		attitude_exchange.text = "Optional exchange · no campaign changes"
		start_reaction("")
		return
	attitude_exchange.text = "AGENT / " + Handler.attitude_prompt(selected_attitude) + "\nHANDLER / " + Handler.attitude_reply(selected_attitude, Campaign.intel_choice, Campaign.field_report("unexpected_guest"))
	if Campaign.can_negotiate_handler():
		attitude_exchange.text += "\nIf used in agreement: trust %+d" % Handler.attitude_trust(selected_attitude)
	start_reaction(selected_attitude)

func refresh() -> void:
	attitude_panel.visible = not Campaign.save_blocked and Campaign.operation_completed("unexpected_guest")
	choices.visible = Campaign.can_negotiate_handler()
	contract_button.text = Campaign.handler_contract_status()
	contract_button.disabled = not Campaign.can_accept_handler_contract()
	status.text = "Trust %+d   ·   Leverage %+d" % [Campaign.handler_trust(), Campaign.independent_leverage()]
	if Campaign.save_blocked:
		message.text = "Campaign file unavailable. No agreement can be saved."
	elif Campaign.intel_choice.is_empty():
		message.text = "Complete Unexpected Guest before negotiating an agreement."
	elif Campaign.handler_agreement.is_empty():
		message.text = Handler.negotiation_offer(Campaign.intel_choice)
	else:
		message.text = Handler.negotiation_reply(Campaign.handler_agreement)
		status.text += "   ·   Agreement recorded"
		if not Campaign.handler_agreement_attitude.is_empty():
			status.text += " (" + Campaign.handler_agreement_attitude.capitalize() + ")"

func request_choice(choice: String) -> void:
	if transitioning or not Campaign.can_negotiate_handler() or not Campaign.HANDLER_AGREEMENTS.has(choice):
		return
	pending_choice = choice
	pending_attitude = selected_attitude
	var base_trust := 1 if choice == "coordinate" else -1
	var attitude_name := "Neutral" if pending_attitude.is_empty() else pending_attitude.capitalize()
	var trust_delta := base_trust + Handler.attitude_trust(pending_attitude)
	confirmation.dialog_text = "Confirm %s?\nAttitude: %s (%+d trust)\nTotal: %+d trust, %+d leverage.\nThis agreement and its attitude are permanent." % [choice, attitude_name, Handler.attitude_trust(pending_attitude), trust_delta, 0 if choice == "coordinate" else 1]
	confirmation.popup_centered()

func clear_pending() -> void:
	pending_choice = ""
	pending_attitude = ""

func commit_choice() -> void:
	var choice := pending_choice
	var attitude := pending_attitude
	clear_pending()
	if not Campaign.negotiate_handler(choice, attitude):
		refresh()
		status.text += "   ·   Unable to save agreement"
		return
	refresh()
	# Remove the now-obsolete prospective trust modifier after commitment.
	select_attitude(attitude_picker.selected)
	start_reaction("agreement")
	return_button.grab_focus()

func request_contract() -> void:
	if not transitioning and Campaign.can_accept_handler_contract():
		contract_confirmation.popup_centered()

func commit_contract() -> void:
	var success := Campaign.accept_handler_contract()
	refresh()
	if not success:
		status.text += " · Unable to accept contract"
	else:
		start_reaction("contract")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not confirmation.visible and not contract_confirmation.visible:
		get_viewport().set_input_as_handled()
		go_back()

func go_back() -> void:
	if transitioning:
		return
	transitioning = true
	if SceneTransition.request("res://scenes/dossier.tscn", navigation_failed) != OK:
		transitioning = false

func navigation_failed(_result: int) -> void:
	transitioning = false
