extends Control

const ScreenDress = preload("res://scripts/screen_dress.gd")
const Typography = preload("res://scripts/typography.gd")
const Operations = preload("res://scripts/operation_catalog.gd")
const Handler = preload("res://scripts/handler_dialogue.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const FieldRecords = preload("res://scripts/field_records.gd")
const SAFEHOUSE := "res://scenes/safehouse.tscn"
var transitioning := false
var favour_confirmation: ConfirmationDialog
var pending_favour_pay := false
var favour_status: Label
var stat_chips: Dictionary = {}
var favour_pay: Button
var favour_refuse: Button
var favour_assignment_button: Button

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.055, 0.085, 0.10)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ScreenDress.apply(self)
	var scroll := ScrollContainer.new()
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 700
	panel.add_theme_constant_override("separation", 8)
	center.add_child(panel)
	line(panel, "SHADOWOPS / CLASSIFIED FIELD RECORDS", 18, FieldHud.ACCENT)
	line(panel, "AGENT DOSSIER", 36, Color(0.94, 0.94, 0.90))
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	panel.add_child(chips)
	for key in ["trust", "leverage", "role", "credits", "rook"]:
		var chip := Label.new()
		chip.name = key.capitalize()
		FieldHud.dress(chip, 15, FieldHud.TEXT, true)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chips.add_child(chip)
		stat_chips[key] = chip
	refresh_summary()
	if Campaign.save_blocked:
		line(panel, "Campaign file unavailable or incompatible.", 18, FieldHud.CRITICAL)
	var message := card(panel, FieldHud.ACCENT)
	line(message, "HANDLER / SECURE MESSAGE", 15, FieldHud.ACCENT)
	line(message, Handler.relationship(Campaign.intel_choice), 18, FieldHud.TEXT)
	for operation in Operations.OPENERS + [Operations.HOTEL, Operations.ARCHIVE, Operations.RELAY, Operations.CASINO, Operations.DOCKS, Operations.VILLA, Operations.FEAST, Operations.EMBASSY] + Operations.CONTRACTS:
		var completed := Campaign.operation_completed(operation)
		var open := Campaign.available_operations().has(operation)
		var tint := FieldHud.ACCENT if completed else (FieldHud.AMBER if open else FieldHud.MUTED)
		var entry := card(panel, tint)
		entry.name = "Operation_" + operation
		var head := HBoxContainer.new()
		entry.add_child(head)
		var title := line(head, Operations.title_for(operation), 22, FieldHud.AMBER if open else FieldHud.MUTED)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var status := Label.new()
		status.name = "Status"
		status.text = "COMPLETE" if completed else ("OPEN" if open else "LOCKED")
		FieldHud.dress(status, 14, tint)
		head.add_child(status)
		if not open:
			line(entry, "Locked — complete the preceding operation.", 17, FieldHud.MUTED)
		else:
			var report := Campaign.field_report(operation)
			line(entry, Operations.report_summary(completed, report), 18, FieldHud.TEXT)
			var best := FieldRecords.summary(operation)
			if not best.is_empty():
				line(entry, best, 16, FieldHud.ACCENT)
			if completed:
				line(entry, "%s · %d credits earned (%d after rent)" % [Handler.assessment(report), Campaign.operation_reward(operation), Campaign.operation_reward(operation) - Operations.expenses_for(operation)], 16, Color(0.66, 0.83, 0.80))
			if operation == Operations.ARCHIVE:
				var contract := Campaign.archive_contract_summary()
				if not contract.is_empty():
					line(entry, contract, 16, FieldHud.AMBER)
	if not Campaign.relay_recorded_route.is_empty():
		line(panel, "Recorded relay entrance: " + Campaign.relay_recorded_route.capitalize(), 16, Color(0.66, 0.83, 0.80))
	if not Campaign.relay_favour_state.is_empty():
		build_favour_panel(panel)
	if Campaign.relay_favour_state in Campaign.FAVOUR_OUTCOMES:
		var repay := card(panel, FieldHud.AMBER)
		line(repay, "RETURN FAVOUR / " + Campaign.relay_recorded_route.to_upper(), 20, FieldHud.AMBER)
		line(repay, Campaign.favour_assignment_condition(), 17, Color(0.66, 0.83, 0.80))
		line(repay, Operations.report_summary(true, Campaign.favour_assignment_report()), 18, FieldHud.TEXT)
		line(repay, Campaign.favour_outcome_summary(), 16, Color(0.66, 0.83, 0.80))
	line(panel, "Only the first recorded successful completion is archived.", 15, FieldHud.MUTED)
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
	stat_chips["trust"].text = "TRUST  %+d" % Campaign.handler_trust()
	stat_chips["leverage"].text = "LEVERAGE  %+d" % Campaign.independent_leverage()
	stat_chips["role"].text = Campaign.specialization.to_upper() if not Campaign.specialization.is_empty() else "UNASSIGNED"
	stat_chips["credits"].text = "CREDITS  %d" % Campaign.available_credits()
	stat_chips["rook"].text = "ROOK  %s (%+d)" % [Campaign.rook_relationship().to_upper(), Campaign.rook_reputation()]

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

# A framed block that groups one section's lines, edged in the section's colour.
func card(parent: VBoxContainer, tint: Color) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", FieldHud.surface(tint, 0.92))
	parent.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	frame.add_child(column)
	return column

func line(parent: Container, message: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	Typography.title(label, font_size)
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
