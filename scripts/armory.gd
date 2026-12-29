extends Control

const ScreenDress = preload("res://scripts/screen_dress.gd")
const Typography = preload("res://scripts/typography.gd")
const HandlerDialogue = preload("res://scripts/handler_dialogue.gd")
const VisualRig = preload("res://scripts/character_visual.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Gear = preload("res://scripts/gear.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Brokers = preload("res://scripts/brokers.gd")
const WeaponInspector = preload("res://scripts/weapon_inspector.gd")
var rook_viewport: SubViewport
var rook_rig: VisualRig
var rook_caption: Label
var rook_reaction := ""
var rook_elapsed := 0.0
const ROOK_REACTION_DURATION := 1.6
const ITEMS := ["light_armor", "utility_rig", "garrote", "knife", "glasses", "moustache", "beard", "wig", "balaclava", "rf_jammer", "suit", "quiet_kit"]
const NAMES := {"rf_jammer": "RF jammer", "light_armor": "Light armor", "utility_rig": "Utility rig", "quiet_kit": "Independent movement kit", "garrote": "Garrote", "knife": "Fighting knife", "glasses": "Plain glasses", "moustache": "False moustache", "beard": "False beard", "wig": "Wig", "balaclava": "Balaclava", "suit": "Tailored suit"}
const EFFECTS := {"rf_jammer": "[Y] Once a job: 20 s with no radio and no mobile signal for them. Wired alarms still ring", "light_armor": "+15 maximum field health", "utility_rig": "+8 reserve rounds per deployment", "quiet_kit": "+0.25 crouch speed in the field", "garrote": "[1] from behind: silent, a couple of seconds, no blood", "knife": "[2] from behind: silent and at once, stains the uniform", "suit": "Jeans got you this far. Wear the part from now on", "glasses": "[J] Disguise +1. At 2, witnesses describe the wrong man", "moustache": "[J] Disguise +1. Pairs with the glasses", "beard": "[J] Disguise +2. Witnesses describe somebody else", "wig": "[J] Disguise +2. The more you wear, the closer a veteran must look", "balaclava": "[J] No face for witnesses or cameras, and nobody mistakes you for a guest"}
var panel: VBoxContainer
var balance: Label
var status: Label
var rook_status: Label
var contract_button: Button
var contract_confirmation: ConfirmationDialog
var rook_attitude_picker: OptionButton
var rook_attitude_preview: Label
var pending_contract_attitude := ""
var buttons: Dictionary = {}
const WEAPON_ICONS := "res://assets/ui/weapon_icons/"
var weapon_buttons: Dictionary = {}
var inspect_buttons: Dictionary = {}
var inspector: WeaponInspector
var shop: CenterContainer
var gear_buttons: Dictionary = {}
var pending := ""
var confirmation: ConfirmationDialog
var transitioning := false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.045, 0.065, 0.075)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ScreenDress.apply(self)
	var center := CenterContainer.new()
	shop = center
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shell := HBoxContainer.new()
	shell.add_theme_constant_override("separation", 28)
	center.add_child(shell)
	if Campaign.independent_supplier_available():
		build_rook_feed(shell)
	# The way out stays below the list, whatever its length.
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	shell.add_child(column)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620, 590)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	panel = VBoxContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_constant_override("separation", 9)
	scroll.add_child(panel)
	line("SHADOWOPS / EQUIPMENT DIVISION", 17, FieldHud.ACCENT)
	line("ARMORY", 34, FieldHud.TEXT)
	balance = line("", 20, FieldHud.AMBER)
	var dealing := ""
	for id in Weapons.ORDER:
		var broker := Brokers.of(id)
		if str(broker["id"]) != dealing:
			dealing = str(broker["id"])
			line(str(broker["name"]), 17, FieldHud.ACCENT)
			line(str(broker["line"]), 15, FieldHud.MUTED)
		weapon_buttons[id] = item_card(Weapons.display_name(id), "%s\n%s" % [Weapons.CATALOG[id]["note"], Weapons.stats_line(id)], press_weapon.bind(id), WEAPON_ICONS + id + ".png")
		inspect_buttons[id] = inspect_button(weapon_buttons[id], id)
	line("AMMUNITION", 17, FieldHud.ACCENT)
	for id in Gear.ORDER:
		if id == "suppressor":
			line("ACCESSORIES", 17, FieldHud.ACCENT)
		var detail := Gear.stats_line(id)
		gear_buttons[id] = item_card(Gear.display_name(id), "%s\n%s" % [Gear.definition(id)["note"], detail] if detail != "" else str(Gear.definition(id)["note"]), press_gear.bind(id))
	line("FIELD EQUIPMENT", 17, FieldHud.ACCENT)
	for item in ITEMS:
		if item == "quiet_kit":
			line("INDEPENDENT SUPPLIER / ROOK", 17, FieldHud.AMBER)
			rook_status = line("", 15, FieldHud.MUTED)
		buttons[item] = item_card(NAMES[item], EFFECTS[item], request_purchase.bind(item))
	rook_attitude_picker = OptionButton.new()
	rook_attitude_picker.add_item("Contract approach: Neutral")
	for attitude in HandlerDialogue.ATTITUDES:
		rook_attitude_picker.add_item(attitude.capitalize())
	rook_attitude_picker.item_selected.connect(on_rook_attitude_selected)
	panel.add_child(rook_attitude_picker)
	rook_attitude_preview = line("", 15, FieldHud.MUTED)
	contract_button = Button.new()
	contract_button.custom_minimum_size.y = 40
	contract_button.pressed.connect(request_contract)
	panel.add_child(contract_button)
	contract_confirmation = ConfirmationDialog.new()
	contract_confirmation.title = "Rook / Silent Archive"
	contract_confirmation.canceled.connect(clear_contract_attitude)
	contract_confirmation.confirmed.connect(accept_contract)
	add_child(contract_confirmation)
	status = line("", 16, FieldHud.AMBER)
	var back := Button.new()
	back.text = "Return to safehouse"
	back.custom_minimum_size.y = 44
	back.pressed.connect(go_back)
	column.add_child(back)
	confirmation = ConfirmationDialog.new()
	confirmation.title = "Permanent equipment purchase"
	confirmation.confirmed.connect(commit_purchase)
	confirmation.canceled.connect(clear_pending)
	add_child(confirmation)
	inspector = WeaponInspector.new()
	add_child(inspector)
	inspector.closed.connect(leave_inspection)
	refresh()
	back.grab_focus()

# Independent supplier feed is only instantiated when the contact is accessible.
func build_rook_feed(parent: HBoxContainer) -> void:
	var column := VBoxContainer.new()
	column.name = "RookFeed"
	column.custom_minimum_size.x = 310
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(column)
	var heading := Label.new()
	heading.text = "INDEPENDENT CHANNEL  /  02"
	FieldHud.dress(heading, 15, FieldHud.AMBER, true)
	column.add_child(heading)
	var display := SubViewportContainer.new()
	display.custom_minimum_size = Vector2(310, 350)
	display.stretch = true
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(display)
	rook_viewport = SubViewport.new()
	rook_viewport.own_world_3d = true
	rook_viewport.gui_disable_input = true
	rook_viewport.size = Vector2i(310, 350)
	rook_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	display.add_child(rook_viewport)
	var stage := Node3D.new()
	# Animated from _process, so it must not be physics-interpolated.
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rook_viewport.add_child(stage)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.045, 0.032)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.48, 0.43)
	env.ambient_light_energy = 0.35
	world.environment = env
	stage.add_child(world)
	rook_rig = VisualRig.new()
	rook_rig.look = "rook"
	stage.add_child(rook_rig)
	rook_rig.build(Color(0.24, 0.19, 0.13), Color(0.12, 0.13, 0.12))
	rook_rig.rotation.y = 0.23
	var key := OmniLight3D.new()
	key.position = Vector3(0.9, 2.2, -1.5)
	key.light_color = Color(1.0, 0.73, 0.43)
	key.light_energy = 1.7
	key.omni_range = 4.0
	stage.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-0.9, 1.9, 0.7)
	rim.light_color = Color(0.38, 0.62, 0.68)
	rim.light_energy = 1.0
	rim.omni_range = 3.0
	stage.add_child(rim)
	var camera := Camera3D.new()
	camera.position = Vector3(-0.15, 1.55, -1.93)
	camera.fov = 28.0
	stage.add_child(camera)
	camera.look_at(Vector3(0, 1.40, 0))
	camera.current = true
	rook_caption = Label.new()
	rook_caption.text = "ROOK  /  PRIVATE SUPPLIER"
	FieldHud.dress(rook_caption, 15, FieldHud.AMBER, true)
	column.add_child(rook_caption)

func cue_rook(kind: String) -> void:
	if not is_instance_valid(rook_rig):
		return
	rook_reaction = kind
	rook_elapsed = 0.0
	rook_caption.text = "ROOK  /  RESPONDING" if not kind.is_empty() else "ROOK  /  PRIVATE SUPPLIER"

static func rook_acting(kind: String, progress: float) -> Vector3:
	var p := clampf(progress, 0.0, 1.0)
	var envelope := sin(p * PI)
	var speech := envelope * (0.25 + 0.55 * absf(sin(p * TAU * 4.0)))
	match kind:
		"sarcastic":
			return Vector3(speech, 0.75 * envelope, 0.20 * envelope)
		"aggressive":
			return Vector3(speech, -0.65 * envelope, -0.45 * envelope)
		"diplomatic":
			return Vector3(speech, -0.10 * envelope, 0.45 * envelope)
		"professional", "contract":
			return Vector3(speech, 0.15 * envelope, 0.15 * envelope)
	return Vector3.ZERO

func _process(delta: float) -> void:
	if is_instance_valid(rook_rig) and is_visible_in_tree() and not transitioning:
		advance_rook(delta)

func advance_rook(delta: float) -> void:
	var dt := maxf(delta, 0.0)
	rook_rig.animate_pose(dt, 0.0, false, false)
	rook_rig.head.rotation.z = 0.0
	var face := Vector3.ZERO
	if not rook_reaction.is_empty():
		rook_elapsed = minf(rook_elapsed + dt, ROOK_REACTION_DURATION)
		var progress := rook_elapsed / ROOK_REACTION_DURATION
		face = rook_acting(rook_reaction, progress)
		var envelope := sin(progress * PI)
		rook_rig.head.rotation.z = face.y * 0.14
		rook_rig.shoulders[0].rotation.x += 0.25 * envelope
		rook_rig.elbows[0].rotation.x += 0.35 * envelope
		if rook_elapsed >= ROOK_REACTION_DURATION:
			cue_rook("")
			face = Vector3.ZERO
	rook_rig.advance_face(dt, face.x, face.y, face.z)

func line(content: String, size: int, tint := Color(1, 1, 1)) -> Label:
	var label := Label.new()
	label.text = content
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	Typography.title(label, size)
	if tint != Color(1, 1, 1):
		label.add_theme_color_override("font_color", tint)
	panel.add_child(label)
	return label

# One item: what it is and does on the left, the buy button on the right.
func item_card(title: String, effect: String, on_press: Callable, icon_path := "") -> Button:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", FieldHud.surface(FieldHud.ACCENT, 0.9))
	panel.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	# Side-view art rendered from the weapon's own model (tools/render_weapon_icons.gd).
	if icon_path != "" and ResourceLoader.exists(icon_path):
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.texture = load(icon_path)
		icon.custom_minimum_size = Vector2(170, 128)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	var name_label := Label.new()
	name_label.text = title
	name_label.add_theme_font_size_override("font_size", 20)
	name_label.add_theme_color_override("font_color", FieldHud.TEXT)
	text.add_child(name_label)
	var effect_label := Label.new()
	effect_label.text = effect
	effect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect_label.custom_minimum_size.x = 200
	effect_label.add_theme_font_size_override("font_size", 15)
	effect_label.add_theme_color_override("font_color", FieldHud.MUTED)
	text.add_child(effect_label)
	var button := Button.new()
	button.custom_minimum_size = Vector2(230, 46)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(on_press)
	row.add_child(button)
	return button

# Under the buy button: a look at the weapon itself, owned or not.
func inspect_button(buy: Button, id: String) -> Button:
	var row := buy.get_parent()
	var stack := VBoxContainer.new()
	stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stack.add_theme_constant_override("separation", 6)
	row.add_child(stack)
	buy.reparent(stack, false)
	var button := Button.new()
	button.text = "Inspect"
	button.custom_minimum_size = Vector2(230, 40)
	button.pressed.connect(inspect.bind(id))
	stack.add_child(button)
	return button

func inspect(id: String) -> void:
	if transitioning or not Weapons.known(id):
		return
	shop.visible = false
	inspector.open(id)

func leave_inspection() -> void:
	shop.visible = true
	var button: Button = inspect_buttons.get(inspector.weapon_id)
	if button != null:
		button.grab_focus()

func refresh() -> void:
	balance.text = "Available credits: %d" % Campaign.available_credits()
	rook_status.text = "Rook · %s (%+d)\n%s" % [Campaign.rook_relationship(), Campaign.rook_reputation(), Campaign.rook_message()]
	if not Campaign.rook_contract_attitude.is_empty():
		rook_status.text += "\nRecorded approach: " + Campaign.rook_contract_attitude.capitalize()
	rook_attitude_picker.visible = Campaign.can_accept_rook_contract()
	rook_attitude_preview.visible = rook_attitude_picker.visible
	preview_rook_attitude(rook_attitude_picker.selected)
	contract_button.text = Campaign.rook_contract_status()
	contract_button.disabled = not Campaign.can_accept_rook_contract()
	for id in Weapons.ORDER:
		var weapon_button: Button = weapon_buttons[id]
		var cost := Weapons.cost(id)
		if id == Weapons.STARTER and Inventory.starter_is_gone():
			weapon_button.text = "Sold"
			weapon_button.disabled = true
		elif Campaign.current_weapon() == id:
			weapon_button.text = "Carried"
			weapon_button.disabled = true
		elif Campaign.owns_weapon(id):
			weapon_button.text = "Carry this one"
			weapon_button.disabled = Campaign.save_blocked
		elif not Campaign.weapon_for_sale(id):
			var more := Brokers.jobs_missing(id, Campaign.jobs_done())
			weapon_button.text = "Locked" if more == 0 else "%d more job%s" % [more, "" if more == 1 else "s"]
			weapon_button.tooltip_text = "Requires independent leverage" if more == 0 else "Finish more jobs to meet this contact"
			weapon_button.disabled = true
		else:
			weapon_button.text = "Purchase · %d credits" % cost
			weapon_button.disabled = Campaign.save_blocked or Campaign.intel_choice.is_empty() or Campaign.available_credits() < cost
	for id in Gear.ORDER:
		var gear_button: Button = gear_buttons[id]
		var price := Gear.cost(id)
		gear_button.tooltip_text = ""
		if not Campaign.owns_gear(id) and not Campaign.gear_for_sale(id):
			gear_button.text = "Locked"
			gear_button.tooltip_text = "Requires independent leverage"
			gear_button.disabled = true
		elif not Campaign.owns_gear(id):
			gear_button.text = "Purchase · %d credits" % price
			gear_button.disabled = Campaign.save_blocked or Campaign.intel_choice.is_empty() or Campaign.available_credits() < price
		elif not Gear.compatible(Campaign.current_weapon(), id):
			gear_button.text = "Not for this weapon"
			gear_button.disabled = true
		elif Gear.is_ammo(id):
			gear_button.text = "Loaded" if Campaign.gear_is_fitted(id) else "Load these"
			gear_button.disabled = Campaign.save_blocked or Campaign.gear_is_fitted(id)
		else:
			gear_button.text = "Fitted · remove" if Campaign.gear_is_fitted(id) else "Fit to weapon"
			gear_button.disabled = Campaign.save_blocked
	for item in ITEMS:
		var button: Button = buttons[item]
		var price := int(Campaign.EQUIPMENT_COSTS[item])
		var owned := Campaign.owns_equipment(item)
		button.text = "Owned" if owned else "Purchase · %d credits" % price
		button.disabled = owned or Campaign.save_blocked or Campaign.intel_choice.is_empty() or Campaign.available_credits() < price
		if item == "quiet_kit" and not Campaign.independent_supplier_available():
			button.text = "Locked"
			button.tooltip_text = "Requires independent leverage"
			button.disabled = true
		if item == "suit" and not owned and Campaign.jobs_done() < Campaign.SUIT_NAME:
			button.text = "After %d jobs" % Campaign.SUIT_NAME
			button.tooltip_text = "Nobody cuts a suit for a nobody"
			button.disabled = true
	if Campaign.save_blocked:
		status.text = "Campaign save unavailable."
	elif Campaign.intel_choice.is_empty():
		status.text = "Complete Unexpected Guest to unlock purchases."
	elif status.text.is_empty():
		status.text = "The weapon you carry is chosen here; field equipment is chosen in the deployment briefing."

func request_purchase(item: String) -> void:
	if transitioning or not ITEMS.has(item) or Campaign.owns_equipment(item):
		return
	if item == "quiet_kit" and not Campaign.independent_supplier_available():
		return
	if Campaign.save_blocked or Campaign.available_credits() < int(Campaign.EQUIPMENT_COSTS[item]):
		return
	pending = item
	confirmation.dialog_text = "Purchase %s for %d credits?" % [NAMES[item], Campaign.EQUIPMENT_COSTS[item]]
	confirmation.popup_centered()

# Owned sidearms are swapped at once; new ones ask first.
func press_weapon(id: String) -> void:
	if transitioning or not Weapons.known(id):
		return
	if Campaign.owns_weapon(id):
		status.text = "%s in hand." % Weapons.display_name(id) if Campaign.equip_weapon(id) else "Unable to change weapon."
		refresh()
		return
	if Campaign.save_blocked or not Campaign.weapon_for_sale(id) or Campaign.available_credits() < Weapons.cost(id):
		return
	pending = "weapon:" + id
	confirmation.dialog_text = "Purchase the %s for %d credits?" % [Weapons.display_name(id), Weapons.cost(id)]
	confirmation.popup_centered()

# Owned ammunition and accessories are loaded or fitted at once; new ones ask first.
func press_gear(id: String) -> void:
	if transitioning or not Gear.known(id):
		return
	if Campaign.owns_gear(id):
		if not Gear.compatible(Campaign.current_weapon(), id):
			return
		var done := Campaign.remove_gear(id) if Campaign.gear_is_fitted(id) and not Gear.is_ammo(id) else Campaign.fit_gear(id)
		status.text = "%s %s." % [Gear.display_name(id), "ready" if done else "could not be changed"]
		refresh()
		return
	if Campaign.save_blocked or not Campaign.gear_for_sale(id) or Campaign.available_credits() < Gear.cost(id):
		return
	pending = "gear:" + id
	confirmation.dialog_text = "Purchase %s for %d credits?" % [Gear.display_name(id).to_lower(), Gear.cost(id)]
	confirmation.popup_centered()

func clear_pending() -> void:
	pending = ""

func commit_purchase() -> void:
	var item := pending
	clear_pending()
	if item.begins_with("gear:"):
		var gear_id := item.trim_prefix("gear:")
		if not Campaign.buy_gear(gear_id):
			status.text = "Purchase failed. No credits spent."
		elif Gear.compatible(Campaign.current_weapon(), gear_id) and Campaign.fit_gear(gear_id):
			status.text = "%s acquired and fitted." % Gear.display_name(gear_id)
		else:
			status.text = "%s acquired." % Gear.display_name(gear_id)
		refresh()
		return
	if item.begins_with("weapon:"):
		var id := item.trim_prefix("weapon:")
		if not Campaign.buy_weapon(id) or not Campaign.equip_weapon(id):
			status.text = "Purchase failed. No credits spent." if not Campaign.owns_weapon(id) else "Bought, but could not be carried."
		else:
			status.text = "%s acquired and in hand." % Weapons.display_name(id)
		refresh()
		return
	if not Campaign.buy_equipment(item):
		status.text = "Purchase failed. No credits spent."
		return
	status.text = "Equipment acquired."
	refresh()

func selected_rook_attitude(index: int) -> String:
	if index <= 0 or index > HandlerDialogue.ATTITUDES.size():
		return ""
	return HandlerDialogue.ATTITUDES[index - 1]

func on_rook_attitude_selected(index: int) -> void:
	if transitioning or not Campaign.can_accept_rook_contract() or index < 0 or index > HandlerDialogue.ATTITUDES.size():
		return
	preview_rook_attitude(index)
	cue_rook(selected_rook_attitude(index))

func preview_rook_attitude(index: int) -> void:
	var attitude := selected_rook_attitude(index)
	rook_attitude_preview.text = "On acceptance: Rook reputation %+d" % Campaign.rook_attitude_reputation(attitude)
	if not attitude.is_empty():
		rook_attitude_preview.text += " · " + Campaign.rook_attitude_reply(attitude)

func request_contract() -> void:
	if not transitioning and Campaign.can_accept_rook_contract():
		pending_contract_attitude = selected_rook_attitude(rook_attitude_picker.selected)
		var approach := "Neutral" if pending_contract_attitude.is_empty() else pending_contract_attitude.capitalize()
		contract_confirmation.dialog_text = "Accept the one-time contract?\nApproach: %s (%+d Rook reputation immediately).\nAvoid full alert on the first successful archive completion to earn 35 credits and +1 Rook reputation, at the cost of -1 handler trust.\nThis permanently excludes the official contract. Replays cannot change the outcome." % [approach, Campaign.rook_attitude_reputation(pending_contract_attitude)]
		contract_confirmation.popup_centered()

func clear_contract_attitude() -> void:
	pending_contract_attitude = ""

func accept_contract() -> void:
	var attitude := pending_contract_attitude
	clear_contract_attitude()
	if not Campaign.accept_rook_contract(attitude):
		status.text = "Unable to accept contract."
		return
	status.text = "Rook contract accepted."
	refresh()
	cue_rook("contract")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and inspector.visible:
		get_viewport().set_input_as_handled()
		inspector.close()
		return
	if event.is_action_pressed("ui_cancel") and not confirmation.visible and not contract_confirmation.visible:
		get_viewport().set_input_as_handled()
		go_back()

func go_back() -> void:
	if transitioning:
		return
	transitioning = true
	if SceneTransition.request("res://scenes/safehouse.tscn", navigation_failed) != OK:
		transitioning = false

func navigation_failed(_result: int) -> void:
	transitioning = false
