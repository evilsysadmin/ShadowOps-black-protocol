extends Control

const HandlerDialogue = preload("res://scripts/handler_dialogue.gd")
const ITEMS := ["light_armor", "utility_rig", "quiet_kit"]
const NAMES := {"light_armor": "Light armor", "utility_rig": "Utility rig", "quiet_kit": "Independent movement kit"}
const EFFECTS := {"light_armor": "+15 maximum field health", "utility_rig": "+8 reserve rounds per deployment", "quiet_kit": "+0.25 crouch speed in the field"}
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
var pending := ""
var confirmation: ConfirmationDialog
var transitioning := false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.045, 0.065, 0.075)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = VBoxContainer.new()
	panel.custom_minimum_size.x = 570
	panel.add_theme_constant_override("separation", 9)
	center.add_child(panel)
	line("SHADOWOPS / EQUIPMENT DIVISION", 18)
	line("ARMORY", 34)
	balance = line("", 22)
	for item in ITEMS:
		if item == "quiet_kit":
			line("INDEPENDENT SUPPLIER / ROOK", 18)
			rook_status = line("", 16)
		line(NAMES[item] + " — " + EFFECTS[item], 20)
		var button := Button.new()
		button.custom_minimum_size.y = 42
		button.pressed.connect(request_purchase.bind(item))
		panel.add_child(button)
		buttons[item] = button
	rook_attitude_picker = OptionButton.new()
	rook_attitude_picker.add_item("Contract approach: Neutral")
	for attitude in HandlerDialogue.ATTITUDES:
		rook_attitude_picker.add_item(attitude.capitalize())
	rook_attitude_picker.item_selected.connect(preview_rook_attitude)
	panel.add_child(rook_attitude_picker)
	rook_attitude_preview = line("", 16)
	contract_button = Button.new()
	contract_button.custom_minimum_size.y = 40
	contract_button.pressed.connect(request_contract)
	panel.add_child(contract_button)
	contract_confirmation = ConfirmationDialog.new()
	contract_confirmation.title = "Rook / Silent Archive"
	contract_confirmation.canceled.connect(clear_contract_attitude)
	contract_confirmation.confirmed.connect(accept_contract)
	add_child(contract_confirmation)
	status = line("", 17)
	var back := Button.new()
	back.text = "Return to safehouse"
	back.custom_minimum_size.y = 44
	back.pressed.connect(go_back)
	panel.add_child(back)
	confirmation = ConfirmationDialog.new()
	confirmation.title = "Permanent equipment purchase"
	confirmation.confirmed.connect(commit_purchase)
	confirmation.canceled.connect(clear_pending)
	add_child(confirmation)
	refresh()
	back.grab_focus()

func line(content: String, size: int) -> Label:
	var label := Label.new()
	label.text = content
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	panel.add_child(label)
	return label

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
	for item in ITEMS:
		var button: Button = buttons[item]
		var price := int(Campaign.EQUIPMENT_COSTS[item])
		var owned := Campaign.owns_equipment(item)
		button.text = "Owned · select in deployment briefing" if owned else "Purchase · %d credits" % price
		button.disabled = owned or Campaign.save_blocked or Campaign.intel_choice.is_empty() or Campaign.available_credits() < price
		if item == "quiet_kit" and not Campaign.independent_supplier_available():
			button.text = "Locked · requires independent leverage"
			button.disabled = true
	if Campaign.save_blocked:
		status.text = "Campaign save unavailable."
	elif Campaign.intel_choice.is_empty():
		status.text = "Complete Unexpected Guest to unlock purchases."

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

func clear_pending() -> void:
	pending = ""

func commit_purchase() -> void:
	var item := pending
	clear_pending()
	if not Campaign.buy_equipment(item):
		status.text = "Purchase failed. No credits spent."
		return
	status.text = "Equipment acquired."
	refresh()

func selected_rook_attitude(index: int) -> String:
	if index <= 0 or index > HandlerDialogue.ATTITUDES.size():
		return ""
	return HandlerDialogue.ATTITUDES[index - 1]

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

func _unhandled_input(event: InputEvent) -> void:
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
