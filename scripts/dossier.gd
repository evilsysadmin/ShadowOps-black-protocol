extends Control

const Operations = preload("res://scripts/operation_catalog.gd")
const Handler = preload("res://scripts/handler_dialogue.gd")
const SAFEHOUSE := "res://scenes/safehouse.tscn"
var transitioning := false
var favour_confirmation: ConfirmationDialog
var pending_favour_pay := false
var favour_status: Label
var relationship_summary: Label
var economy_summary: Label
var favour_pay: Button
var favour_refuse: Button
var favour_assignment_button: Button

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.055, 0.085, 0.10)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 630
	panel.add_theme_constant_override("separation", 7)
	center.add_child(panel)
	line(panel, "SHADOWOPS / CLASSIFIED FIELD RECORDS", 18, Color(0.50, 0.80, 0.75))
	line(panel, "AGENT DOSSIER", 36, Color(0.94, 0.94, 0.90))
	relationship_summary = line(panel, "", 20, Color(0.75, 0.89, 0.85))
	economy_summary = line(panel, "", 19, Color(0.75, 0.64, 0.43))
	refresh_summary()
	if Campaign.save_blocked:
		line(panel, "Campaign file unavailable or incompatible.", 18, Color(1.0, 0.5, 0.4))
	line(panel, "HANDLER / SECURE MESSAGE", 17, Color(0.50, 0.80, 0.75))
	line(panel, Handler.relationship(Campaign.intel_choice), 18, Color(0.85, 0.89, 0.89))
	for operation in [Operations.HOTEL, Operations.ARCHIVE, Operations.RELAY]:
		var completed := Campaign.operation_completed(operation)
		line(panel, Operations.title_for(operation), 24, Color(0.75, 0.64, 0.43))
		if not Campaign.available_operations().has(operation):
			line(panel, "Locked — complete the preceding operation.", 18, Color(0.64, 0.68, 0.70))
		else:
			var report := Campaign.field_report(operation)
			line(panel, Operations.report_summary(completed, report), 19, Color(0.85, 0.89, 0.89))
			if completed:
				line(panel, "%s · %d credits earned" % [Handler.assessment(report), Campaign.operation_reward(operation)], 16, Color(0.66, 0.83, 0.80))
			if operation == Operations.ARCHIVE:
				var contract := Campaign.archive_contract_summary()
				if not contract.is_empty():
					line(panel, contract, 16, Color(0.75, 0.64, 0.43))
	if not Campaign.relay_recorded_route.is_empty():
		line(panel, "Recorded relay entrance: " + Campaign.relay_recorded_route.capitalize(), 17, Color(0.66, 0.83, 0.80))
	if not Campaign.relay_favour_state.is_empty():
		build_favour_panel(panel)
	if Campaign.relay_favour_state in Campaign.FAVOUR_OUTCOMES:
		line(panel, "RETURN FAVOUR / " + Campaign.relay_recorded_route.to_upper(), 22, Color(0.75, 0.64, 0.43))
		line(panel, Campaign.favour_assignment_condition(), 17, Color(0.66, 0.83, 0.80))
		line(panel, Operations.report_summary(true, Campaign.favour_assignment_report()), 19, Color(0.85, 0.89, 0.89))
		line(panel, Campaign.favour_outcome_summary(), 16, Color(0.66, 0.83, 0.80))
	line(panel, "Only the first recorded successful completion is archived.", 16, Color(0.64, 0.68, 0.70))
	if not Campaign.intel_choice.is_empty():
		var contact := Button.new()
		contact.text = "Secure conversation" if Campaign.handler_agreement.is_empty() else "Review handler agreement"
		contact.custom_minimum_size.y = 40
		contact.pressed.connect(open_contact)
		panel.add_child(contact)
	var back := Button.new()
	back.text = "Return to safehouse"
	back.custom_minimum_size.y = 44
	back.pressed.connect(go_back)
	panel.add_child(back)
	back.grab_focus()

func build_favour_panel(parent: VBoxContainer) -> void:
	favour_status = Label.new()
	favour_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(favour_status)
	favour_pay = Button.new()
	favour_pay.text = "Settle favour (%d credits)" % Campaign.RELAY_FAVOUR_COST
	favour_pay.pressed.connect(request_favour.bind(true))
	parent.add_child(favour_pay)
	favour_assignment_button = Button.new()
	favour_assignment_button.text = "Return favour in the field · " + Campaign.favour_assignment_condition()
	favour_assignment_button.pressed.connect(launch_favour_assignment)
	parent.add_child(favour_assignment_button)
	favour_refuse = Button.new()
	favour_refuse.text = "Refuse repayment (-1 relationship)"
	favour_refuse.pressed.connect(request_favour.bind(false))
	parent.add_child(favour_refuse)
	favour_confirmation = ConfirmationDialog.new()
	favour_confirmation.title = "Permanent contact decision"
	favour_confirmation.confirmed.connect(commit_favour)
	add_child(favour_confirmation)
	refresh_favour()

func refresh_summary() -> void:
	relationship_summary.text = "Trust %+d   ·   Leverage %+d   ·   %s" % [Campaign.handler_trust(), Campaign.independent_leverage(), Campaign.specialization.capitalize() if not Campaign.specialization.is_empty() else "Unassigned"]
	economy_summary.text = "Operational credits: %d · Rook: %s (%+d)" % [Campaign.available_credits(), Campaign.rook_relationship(), Campaign.rook_reputation()]

func refresh_favour() -> void:
	refresh_summary()
	favour_status.text = Campaign.relay_favour_message()
	var owed := Campaign.relay_favour_state == "owed" and not Campaign.save_blocked
	favour_assignment_button.visible = Campaign.can_attempt_favour_assignment()
	favour_pay.visible = owed
	favour_refuse.visible = owed
	favour_pay.disabled = Campaign.available_credits() < Campaign.RELAY_FAVOUR_COST

func launch_favour_assignment() -> void:
	if transitioning or not Campaign.can_attempt_favour_assignment():
		return
	transitioning = true
	if SceneTransition.request("res://scenes/return_favour.tscn", assignment_failed) != OK:
		assignment_failed(ERR_CANT_OPEN)

func assignment_failed(_result: int) -> void:
	transitioning = false
	favour_status.text += "\nUnable to load assignment."

func request_favour(pay: bool) -> void:
	if transitioning or Campaign.relay_favour_state != "owed" or Campaign.save_blocked:
		return
	pending_favour_pay = pay
	favour_confirmation.dialog_text = "Pay %d credits to settle this favour permanently?" % Campaign.RELAY_FAVOUR_COST if pay else "Refuse permanently? This costs one point of relationship with the sponsoring contact."
	favour_confirmation.popup_centered()

func commit_favour() -> void:
	var success := Campaign.resolve_relay_favour(pending_favour_pay)
	refresh_favour()
	if not success:
		favour_status.text += "\nUnable to save decision. No changes made."

func line(parent: VBoxContainer, message: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and (not is_instance_valid(favour_confirmation) or not favour_confirmation.visible):
		get_viewport().set_input_as_handled()
		go_back()

func go_back() -> void:
	if transitioning:
		return
	transitioning = true
	if SceneTransition.request(SAFEHOUSE, navigation_failed) != OK:
		transitioning = false

func open_contact() -> void:
	if transitioning:
		return
	transitioning = true
	if SceneTransition.request("res://scenes/contact.tscn", navigation_failed) != OK:
		transitioning = false

func navigation_failed(_result: int) -> void:
	transitioning = false
