extends Control

const ScreenDress = preload("res://scripts/screen_dress.gd")
const Progress = preload("res://scripts/progress.gd")
const SkillsPanel = preload("res://scripts/skills_panel.gd")
const Typography = preload("res://scripts/typography.gd")
const HOTEL_SCENE := "res://scenes/hotel.tscn"
const ARCHIVE_SCENE := "res://scenes/archive.tscn"
const Checkpoint = preload("res://scripts/checkpoint.gd")
const Jobs = preload("res://scripts/job_board.gd")
const Entries = preload("res://scripts/entries.gd")
const Operations = preload("res://scripts/operation_catalog.gd")
const Footage = preload("res://scripts/footage.gd")
const FieldRecords = preload("res://scripts/field_records.gd")
const Challenges = preload("res://scripts/challenges.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const ArchiveLevel = preload("res://scripts/archive.gd")
const RelayLevel = preload("res://scripts/relay.gd")
const CasinoLevel = preload("res://scripts/casino.gd")
const ContractLevel = preload("res://scripts/last_orders.gd")
const DocksLevel = preload("res://scripts/docks.gd")
const VillaLevel = preload("res://scripts/villa.gd")
const FeastLevel = preload("res://scripts/old_town.gd")
const EmbassyLevel = preload("res://scripts/embassy.gd")
const SiteIntel = preload("res://scripts/site_intel.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const Weapons = preload("res://scripts/weapons.gd")
const WEAPON_ICONS := "res://assets/ui/weapon_icons/"
const SAFEHOUSE_SCENE := "res://scenes/safehouse.tscn"
var transitioning := false
var error_label: Label
var operation_selection: OptionButton
var operation_ids: Array[String] = []
var operation_title: Label
var operation_description: Label
var operation_status: Label
var relay_route_picker: OptionButton
var relay_route_ids: Array[String] = []
var intel_button: Button
var intel_confirmation: ConfirmationDialog
var pending_intel_price := -1
var way_picker: OptionButton
var way_ids: Array[String] = []
var way_operation := ""
var site_intel_button: Button
var site_intel_confirmation: ConfirmationDialog
var kit_selection: OptionButton
var equipment_selection: OptionButton
var equipment_ids: Array[String] = [""]
var kit_description: Label
var agent_status: Label
var specialization_row: HBoxContainer
var sheet_button: Button
var specialization_selection: OptionButton
var site_plan: Control

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var background := ColorRect.new()
	background.color = Color(0.055, 0.085, 0.10)
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ScreenDress.apply(self)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 56)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)
	add_line(page, "SHADOWOPS / OPERATIONS DIVISION", 18, Color(0.50, 0.80, 0.75))
	# The mission on the left, the agent on the right, the way out always below.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(columns)
	var panel := add_column(columns, "Mission", 1.25)
	var loadout := add_column(columns, "Loadout", 1.0)
	operation_ids = Campaign.available_operations()
	# Enough footage of the agent out there and somebody comes looking: a job of its own.
	if Footage.due():
		operation_ids.append(Operations.NIGHT_VISIT)
	operation_selection = OptionButton.new()
	for operation in operation_ids:
		operation_selection.add_item(Operations.title_for(operation))
	panel.add_child(operation_selection)
	operation_title = add_line(panel, "", 36, Color(0.94, 0.94, 0.90))
	add_line(panel, "BRIEFING  /  CLASSIFIED", 16, Color(0.75, 0.64, 0.43))
	operation_description = add_line(panel, "", 20, Color(0.85, 0.89, 0.89))
	operation_status = add_line(panel, "", 17, Color(0.75, 0.64, 0.43))
	relay_route_picker = OptionButton.new()
	relay_route_picker.custom_minimum_size.y = 36
	relay_route_picker.fit_to_longest_item = false
	relay_route_picker.clip_text = true
	relay_route_ids = Campaign.available_relay_routes()
	for route in relay_route_ids:
		var name := "South / Independent" if route == "independent" else ("West / Handler" if route == "handler" else "East / Rook")
		relay_route_picker.add_item(name + " · " + Campaign.relay_route_reason(route))
	if not relay_route_ids.is_empty():
		var previous_route := relay_route_ids.find(Campaign.relay_route())
		relay_route_picker.select(maxi(0, previous_route))
	relay_route_picker.item_selected.connect(preview_relay_route)
	panel.add_child(relay_route_picker)
	way_picker = OptionButton.new()
	way_picker.name = "WayIn"
	way_picker.custom_minimum_size.y = 36
	way_picker.fit_to_longest_item = false
	way_picker.clip_text = true
	way_picker.item_selected.connect(preview_way)
	panel.add_child(way_picker)
	intel_button = Button.new()
	intel_button.clip_text = true
	intel_button.pressed.connect(request_intel)
	panel.add_child(intel_button)
	intel_confirmation = ConfirmationDialog.new()
	intel_confirmation.confirmed.connect(purchase_intel)
	intel_confirmation.canceled.connect(clear_intel_quote)
	add_child(intel_confirmation)
	site_intel_button = Button.new()
	site_intel_button.clip_text = true
	site_intel_button.pressed.connect(request_site_intel)
	panel.add_child(site_intel_button)
	site_intel_confirmation = ConfirmationDialog.new()
	site_intel_confirmation.confirmed.connect(purchase_site_intel)
	add_child(site_intel_confirmation)
	operation_selection.item_selected.connect(update_operation)
	var initial := operation_ids.size() - (2 if Footage.due() else 1)
	operation_selection.select(initial)
	update_operation(initial)
	agent_status = add_line(loadout, "", 17, Color(0.66, 0.83, 0.80))
	refresh_agent_status()
	if Campaign.has_skill_point():
		build_specialization_row(loadout)
	sheet_button = Button.new()
	sheet_button.pressed.connect(open_sheet)
	loadout.add_child(sheet_button)
	refresh_sheet_button()
	add_line(loadout, "DEPLOYMENT KIT", 16, Color(0.75, 0.64, 0.43))
	kit_selection = OptionButton.new()
	kit_selection.add_item("Standard")
	kit_selection.add_item("Protection")
	kit_selection.add_item("Supplies")
	kit_selection.custom_minimum_size.y = 36
	loadout.add_child(kit_selection)
	kit_description = add_line(loadout, "", 16, Color(0.68, 0.83, 0.80))
	kit_selection.item_selected.connect(update_kit_description)
	kit_selection.select(0)
	update_kit_description(0)
	var slot_items := Campaign.equipment_owned.filter(func(item: String) -> bool: return not Campaign.HAND_TOOLS.has(item) and item != "suit")
	if not slot_items.is_empty():
		equipment_selection = OptionButton.new()
		equipment_selection.add_item("Equipment slot: none")
		for item in slot_items:
			equipment_ids.append(item)
			match item:
				"light_armor":
					equipment_selection.add_item("Light armor (+15 health)")
				"utility_rig":
					equipment_selection.add_item("Utility rig (+8 reserve rounds)")
				"quiet_kit":
					equipment_selection.add_item("Movement kit (+0.25 crouch speed)")
		var previous := equipment_ids.find(Campaign.deployment_equipment)
		equipment_selection.select(previous if previous >= 0 else 1)
		loadout.add_child(equipment_selection)
	var audio_settings := VBoxContainer.new()
	audio_settings.set_script(preload("res://scripts/audio_settings.gd"))
	loadout.add_child(HSeparator.new())
	# Rarely touched, and the pause menu has it too: folded away so the site plan gets the room.
	var audio_toggle := Button.new()
	audio_toggle.toggle_mode = true
	audio_toggle.text = "Audio and graphics settings  +"
	audio_toggle.toggled.connect(func(open: bool) -> void:
		audio_settings.visible = open
		audio_toggle.text = "Audio and graphics settings  " + ("−" if open else "+"))
	loadout.add_child(audio_toggle)
	audio_settings.visible = false
	loadout.add_child(audio_settings)
	site_plan = Control.new()
	site_plan.set_script(preload("res://scripts/site_plan.gd"))
	site_plan.name = "SitePlan"
	site_plan.custom_minimum_size.y = 150
	site_plan.size_flags_vertical = Control.SIZE_EXPAND_FILL
	site_plan.resized.connect(site_plan.queue_redraw)
	loadout.add_child(site_plan)
	update_site_plan(operation_ids[operation_selection.selected])
	build_sidearm_card(panel)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	actions.alignment = BoxContainer.ALIGNMENT_END
	page.add_child(actions)
	error_label = add_line(actions, "", 16, Color(1.0, 0.4, 0.35))
	error_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back := Button.new()
	back.text = "Return to safehouse"
	back.custom_minimum_size = Vector2(240, 46)
	back.pressed.connect(_go.bind(SAFEHOUSE_SCENE))
	actions.add_child(back)
	var deploy := Button.new()
	deploy.text = "DEPLOY"
	deploy.custom_minimum_size = Vector2(240, 46)
	deploy.pressed.connect(_deploy)
	mark_primary(deploy)
	actions.add_child(deploy)
	deploy.grab_focus()

# The one button that starts the mission is filled, the rest stay quiet.
func mark_primary(button: Button) -> void:
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = FieldHud.ACCENT.lightened(0.15) if state == "hover" else (FieldHud.ACCENT.darkened(0.2) if state == "pressed" else FieldHud.ACCENT)
		style.set_corner_radius_all(3)
		button.add_theme_stylebox_override(state, style)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color(0.03, 0.09, 0.09))
	button.add_theme_font_size_override("font_size", 19)

# A framed column that scrolls when its contents outgrow the screen.
func add_column(parent: HBoxContainer, column_name: String, share: float) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.name = column_name
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = share
	var style := FieldHud.surface(FieldHud.ACCENT, 0.72)
	style.set_content_margin_all(18.0)
	frame.add_theme_stylebox_override("panel", style)
	parent.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	frame.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 9)
	scroll.add_child(box)
	return box

func update_operation(index: int) -> void:
	var operation := operation_ids[index]
	operation_title.text = Operations.title_for(operation)
	relay_route_picker.visible = operation == Operations.RELAY and relay_route_ids.size() > 1
	operation_description.text = Operations.description_for(operation, Campaign.intel_choice, previewed_relay_route())
	if operation == Operations.NIGHT_VISIT:
		way_picker.visible = false
		operation_status.text = "INCOMING / %d clips of you are out there\nNo pay. The crew carries better kit than any guard you have met, and what they carry is yours. Win and the tapes go with them." % Footage.pending()
		update_site_plan(operation)
		intel_button.visible = false
		site_intel_button.visible = false
		return
	var completed := Campaign.operation_completed(operation)
	operation_status.text = "REPLAY — original campaign record preserved." if completed else "SIDE JOB — the board is redrawn after each one" if Jobs.is_job(operation) else "NEW OPERATION"
	var haggled := Progress.pay_factor() if Jobs.is_job(operation) else 1.0
	var top_pay := Campaign.reward_for_completion(true, {"alerted": false, "damage": 0, "shots": 0, "guard_down": false}, Operations.pay_scale(operation) * haggled)
	operation_status.text += "\n" + Operations.guard_note(operation)
	if Footage.pending() > 0:
		operation_status.text += "\nYour face is on %d clip%s out there. Wipe the recorder racks to keep it off the street." % [Footage.pending(), "" if Footage.pending() == 1 else "s"]
	operation_status.text += "\nPays %d credits, or up to %d for a clean job, less %d for rent and expenses. Loot is yours to keep or sell." % [roundi(100.0 * Operations.pay_scale(operation) * haggled), top_pay, Operations.expenses_for(operation)]
	if operation == Operations.RELAY and not completed and Campaign.relay_uses_favour(previewed_relay_route()):
		operation_status.text += "\nPersonal favour: your contact will expect repayment after successful extraction."
	var lock := hardest_lock(operation)
	if lock > 1:
		operation_status.text += "\nLocks up to level %d, and you pick level %d%s." % [lock, Progress.lock_rank(), "" if Progress.lock_rank() >= lock else ": bring the skill or take the keys"]
	var best := FieldRecords.summary(operation)
	if not best.is_empty():
		operation_status.text += "\n" + best
	operation_status.text += "\n" + Challenges.briefing(operation)
	update_ways(operation)
	update_site_plan(operation)
	update_site_intel(operation)
	intel_button.visible = operation == Operations.ARCHIVE
	if operation == Operations.ARCHIVE:
		if Campaign.rook_contract_accepted:
			operation_status.text += "\nRook: " + Campaign.rook_contract_status()
		elif Campaign.handler_contract_accepted:
			operation_status.text += "\nHandler: " + Campaign.handler_contract_status()
		if Campaign.owns_archive_intel():
			operation_description.text += "\nRecon: records at the far end, guard patrols the central aisle."
			intel_button.text = "Recon acquired from %s for %d · balance %d" % [Campaign.archive_intel_source(), Campaign.archive_intel_price(), Campaign.available_credits()]
			intel_button.tooltip_text = Campaign.archive_intel_quote_note()
			intel_button.disabled = true
		else:
			intel_button.text = "%s recon (%d credits) · balance %d" % [Campaign.archive_intel_source(), Campaign.archive_intel_price(), Campaign.available_credits()]
			intel_button.tooltip_text = Campaign.archive_intel_quote_note()
			intel_button.disabled = Campaign.save_blocked or Campaign.available_credits() < Campaign.archive_intel_price()

# Where the agent comes in, which the briefing may show: the way in is known, what waits inside is not.
func site_entry(operation: String) -> Vector3:
	return Entries.start(operation, Entries.site_of(Operations.map_for(operation)), front_entry(operation))

# The ways into this job's ground; the ones only a tip-off knows stay locked.
func update_ways(operation: String) -> void:
	var options := Entries.options(Entries.site_of(Operations.map_for(operation)))
	way_picker.visible = not options.is_empty()
	way_picker.clear()
	way_ids.clear()
	way_operation = operation
	var picked := Entries.chosen if Entries.chosen_for == operation else Entries.MAIN
	for entry: Dictionary in options:
		var usable := Entries.open(entry, operation)
		way_ids.append(str(entry["id"]))
		way_picker.add_item("Way in: %s%s" % [entry["label"], "" if usable else " (needs site intel)"])
		way_picker.set_item_disabled(way_picker.item_count - 1, not usable)
		if usable and str(entry["id"]) == picked:
			way_picker.select(way_picker.item_count - 1)

func preview_way(index: int) -> void:
	Entries.choose(way_operation, way_ids[index])
	update_site_plan(way_operation)

func front_entry(operation: String) -> Vector3:
	if Jobs.is_job(operation):
		match Jobs.offer(operation)["site"]:
			"casino":
				return CasinoLevel.SPAWN
			"docks":
				return DocksLevel.SPAWN
			"villa":
				return VillaLevel.SPAWN
			"old_town":
				return FeastLevel.SPAWN
			"relay":
				return RelayLevel.spawn_for("")
		return ArchiveLevel.ASSISTED_SPAWN if Campaign.intel_choice == "share" else ArchiveLevel.INDEPENDENT_SPAWN
	match operation:
		Operations.WIRE:
			return ArchiveLevel.ASSISTED_SPAWN if Campaign.intel_choice == "share" else ArchiveLevel.INDEPENDENT_SPAWN
		Operations.BRAKES:
			return DocksLevel.SPAWN
		Operations.CONTRACT:
			return CasinoLevel.SPAWN
		Operations.VILLA:
			return VillaLevel.SPAWN
		Operations.FEAST:
			return FeastLevel.SPAWN
		Operations.EMBASSY:
			return EmbassyLevel.SPAWN
		Operations.DOCKS:
			return DocksLevel.SPAWN
		Operations.CASINO:
			return CasinoLevel.SPAWN
		Operations.RELAY:
			return RelayLevel.spawn_for(previewed_relay_route())
		Operations.ARCHIVE:
			return ArchiveLevel.ASSISTED_SPAWN if Campaign.intel_choice == "share" else ArchiveLevel.INDEPENDENT_SPAWN
	return LevelMap.vec(LevelMap.read(Operations.map_for(operation))["spawn"])

func update_site_plan(operation: String) -> void:
	if site_plan != null:
		var title := "SITE PLAN / " + Operations.title_for(operation)
		site_plan.show_plan(Operations.map_for(operation), site_entry(operation), title + (" · TIP-OFF" if SiteIntel.has(operation) else ""), site_tips(operation))

# The best lock on the ground this job is run on.
func hardest_lock(operation: String) -> int:
	var hardest := 0
	for door in LevelMap.read(Operations.map_for(operation)).get("doors", []):
		if str(door.get("lock", "")) == "key":
			hardest = maxi(hardest, int(door.get("level", Progress.lock_level(str(door.get("key", ""))))))
	return hardest

# What a tip-off shows: the main objective and every side job, if the intel is bought.
func site_tips(operation: String) -> Array:
	if not SiteIntel.has(operation):
		return []
	var tips: Array = []
	var goal := main_objective_point(operation)
	if goal != Vector3.INF:
		tips.append({"at": Vector2(goal.x, goal.z), "label": "OBJECTIVE", "main": true})
	for entry in LevelMap.read(Operations.map_for(operation)).get("side_objectives", []):
		var at := LevelMap.vec(entry["at"])
		tips.append({"at": Vector2(at.x, at.z), "label": str(entry.get("label", "")), "main": false})
	return tips

func main_objective_point(operation: String) -> Vector3:
	if Jobs.is_job(operation):
		return Jobs.offer(operation)["at"]
	if Operations.OPENERS.has(operation):
		return LevelMap.vec(LevelMap.read(Operations.map_for(operation))["intel_point"])
	match operation:
		Operations.WIRE:
			return preload("res://scripts/open_line.gd").SPOT
		Operations.BRAKES:
			return preload("res://scripts/loose_wheel.gd").SPOT
		Operations.ARCHIVE:
			return ArchiveLevel.LEDGER_POINT
		Operations.RELAY:
			return RelayLevel.DRIVE_POINT
		Operations.CASINO:
			return CasinoLevel.BOOKS_POINT
		Operations.CONTRACT:
			# Where his evening starts.
			return ContractLevel.ROUTINE[0]["at"]
		Operations.DOCKS:
			return DocksLevel.MANIFEST_POINT
		Operations.VILLA:
			return VillaLevel.LEDGER_POINT
		Operations.FEAST:
			return FeastLevel.DEEDS_POINT
		Operations.EMBASSY:
			return EmbassyLevel.LIST_POINT
		Operations.HOTEL:
			var map := LevelMap.read(Operations.map_for(operation))
			return LevelMap.vec(map["intel_point"]) if map.has("intel_point") else Vector3.INF
	return Vector3.INF

func update_site_intel(operation: String) -> void:
	# Nobody sells tips on a job that will be gone by tomorrow.
	site_intel_button.visible = not Jobs.is_job(operation)
	if Jobs.is_job(operation):
		return
	var price := SiteIntel.price(operation)
	if SiteIntel.has(operation):
		site_intel_button.text = "Site intel acquired: objective, side jobs and stashes are marked"
		site_intel_button.disabled = true
	else:
		site_intel_button.text = "Buy site intel (%d credits) · balance %d" % [price, Campaign.available_credits()]
		site_intel_button.tooltip_text = "A permanent tip-off on where everything is: objective, side jobs and stashes, on the plan, the map and in the level."
		site_intel_button.disabled = Campaign.save_blocked or Campaign.available_credits() < price

func request_site_intel() -> void:
	var operation := operation_ids[operation_selection.selected]
	if transitioning or not bool(SiteIntel.can_buy(operation, Campaign.available_credits())["ok"]):
		return
	site_intel_confirmation.dialog_text = "Buy a permanent tip-off on %s for %d credits?\nThe objective, side jobs and stashes get marked." % [Operations.title_for(operation), SiteIntel.price(operation)]
	site_intel_confirmation.popup_centered()

func purchase_site_intel() -> void:
	var operation := operation_ids[operation_selection.selected]
	if transitioning or not SiteIntel.buy(operation, Campaign.available_credits()):
		error_label.text = "Unable to buy the tip-off."
		return
	error_label.text = ""
	update_operation(operation_selection.selected)

func previewed_relay_route() -> String:
	var index := relay_route_picker.selected
	if index >= 0 and index < relay_route_ids.size():
		return relay_route_ids[index]
	return Campaign.relay_route()

func preview_relay_route(_index: int) -> void:
	if operation_ids[operation_selection.selected] == Operations.RELAY:
		update_operation(operation_selection.selected)

func request_intel() -> void:
	if transitioning or operation_ids[operation_selection.selected] != Operations.ARCHIVE or Campaign.owns_archive_intel():
		return
	pending_intel_price = Campaign.archive_intel_price()
	intel_confirmation.dialog_text = "Buy permanent archive reconnaissance from %s for %d credits?\n%s" % [Campaign.archive_intel_source(), pending_intel_price, Campaign.archive_intel_quote_note()]
	intel_confirmation.popup_centered()

func clear_intel_quote() -> void:
	pending_intel_price = -1

func purchase_intel() -> void:
	var quoted := pending_intel_price
	clear_intel_quote()
	if transitioning or quoted < 0 or operation_ids[operation_selection.selected] != Operations.ARCHIVE:
		return
	if not Campaign.buy_archive_intel(quoted):
		error_label.text = "Unable to purchase reconnaissance."
		return
	error_label.text = ""
	update_operation(operation_selection.selected)

func _deploy() -> void:
	var operation := operation_ids[operation_selection.selected]
	if operation == Operations.NIGHT_VISIT and Footage.due():
		_go(Operations.scene_for(operation))
		return
	if not Campaign.select_operation(operation):
		error_label.text = "Operation unavailable."
		return
	if operation == Operations.RELAY and not Campaign.select_relay_route(previewed_relay_route()):
		error_label.text = "Entry route unavailable."
		return
	# A new deployment never resumes another job on the same ground.
	Checkpoint.clear()
	_go(Operations.scene_for(operation))

func refresh_agent_status() -> void:
	var skill := Campaign.specialization.capitalize() if not Campaign.specialization.is_empty() else "Unassigned"
	agent_status.text = "AGENT STATUS\nTrust: %+d    Leverage: %+d    Specialization: %s" % [Campaign.handler_trust(), Campaign.independent_leverage(), skill]
	if Campaign.has_skill_point():
		agent_status.text += " · 1 unspent point"

func refresh_sheet_button() -> void:
	sheet_button.text = "Agent  ·  " + Progress.summary()

func open_sheet() -> void:
	var sheet := SkillsPanel.new()
	sheet.closed.connect(refresh_sheet_button)
	var layer := CanvasLayer.new()
	layer.layer = 8
	sheet.closed.connect(layer.queue_free)
	layer.add_child(sheet)
	add_child(layer)

func build_specialization_row(panel: VBoxContainer) -> void:
	specialization_row = HBoxContainer.new()
	specialization_row.add_theme_constant_override("separation", 8)
	panel.add_child(specialization_row)
	specialization_selection = OptionButton.new()
	specialization_selection.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	specialization_selection.add_item("Resilience (+20 health)")
	specialization_selection.add_item("Infiltration (faster crouch)")
	specialization_selection.add_item("Mobility (faster sprint)")
	specialization_selection.select(0)
	specialization_row.add_child(specialization_selection)
	var apply_button := Button.new()
	apply_button.text = "Confirm permanent choice"
	apply_button.pressed.connect(_choose_specialization)
	specialization_row.add_child(apply_button)

func _choose_specialization() -> void:
	if transitioning or not Campaign.has_skill_point():
		return
	var index := specialization_selection.selected
	if index < 0 or index >= Campaign.SPECIALIZATIONS.size():
		return
	if not Campaign.choose_specialization(Campaign.SPECIALIZATIONS[index]):
		error_label.text = "Unable to save specialization. Try again."
		return
	error_label.text = ""
	specialization_row.hide()
	refresh_agent_status()

func update_kit_description(index: int) -> void:
	match index:
		0:
			kit_description.text = "Balanced kit · 24 reserve rounds"
		1:
			kit_description.text = "+25 maximum health · 16 reserve rounds"
		2:
			kit_description.text = "40 reserve rounds · no health bonus"

# The weapon the agent will carry, with the same side-view art as the armory.
func build_sidearm_card(panel: VBoxContainer) -> void:
	var carried: String = Campaign.weapon_equipped if Weapons.known(Campaign.weapon_equipped) else Weapons.STARTER
	add_line(panel, "SIDEARM", 16, Color(0.75, 0.64, 0.43))
	var row := HBoxContainer.new()
	row.name = "Sidearm"
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var art := WEAPON_ICONS + carried + ".png"
	if ResourceLoader.exists(art):
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.texture = load(art)
		icon.custom_minimum_size = Vector2(150, 112)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	add_line(text, Weapons.display_name(carried), 22, Color(0.94, 0.94, 0.90))
	add_line(text, Weapons.stats_line(carried), 15, Color(0.68, 0.83, 0.80))

func add_line(parent: BoxContainer, message: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	Typography.title(label, font_size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not intel_confirmation.visible:
		get_viewport().set_input_as_handled()
		_go(SAFEHOUSE_SCENE)

func _go(scene_path: String) -> void:
	if transitioning:
		return
	if scene_path != SAFEHOUSE_SCENE:
		var equipped := "" if not is_instance_valid(equipment_selection) else equipment_ids[equipment_selection.selected]
		if not Campaign.select_deployment_equipment(equipped):
			error_label.text = "Equipment selection unavailable."
			return
		if not Campaign.select_deployment_kit(Campaign.KITS[kit_selection.selected]):
			error_label.text = "Invalid deployment kit."
			return
	transitioning = true
	var result := SceneTransition.request(scene_path, navigation_failed)
	if result != OK:
		navigation_failed(result)

func navigation_failed(result: int) -> void:
	transitioning = false
	error_label.text = "Unable to load destination (%d)." % result
