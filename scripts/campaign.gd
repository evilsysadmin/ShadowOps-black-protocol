extends Node

const Reputation = preload("res://scripts/reputation.gd")
const SAVE_PATH := "user://campaign.cfg"
const TEMP_PATH := "user://campaign.tmp"
const SCHEMA := 1
const MISSION_ID := "unexpected_guest"
var intel_choice := ""
var archive_completed := false
var relay_recorded_route := ""
var relay_favour_state := ""
var favour_field_record: Dictionary = {}
const RELAY_FAVOUR_COST := 25
const FAVOUR_DIVERSION_REWARD := 30
const FAVOUR_OUTCOMES := ["served", "diverted", "retained"]
var handler_agreement := ""
var handler_agreement_attitude := ""
const HandlerDialogue = preload("res://scripts/handler_dialogue.gd")
var archive_intel_cost := 0
var rook_contract_accepted := false
var rook_contract_attitude := ""
var rook_trust_penalty_enabled := false
var handler_contract_accepted := false
const HANDLER_CONTRACT_REWARD := 30
const ROOK_CONTRACT_REWARD := 35
var equipment_owned: Array[String] = []
const Weapons = preload("res://scripts/weapons.gd")
const Jobs = preload("res://scripts/job_board.gd")
const Brokers = preload("res://scripts/brokers.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Hideout = preload("res://scripts/hideout.gd")
const SiteIntel = preload("res://scripts/site_intel.gd")
const Gear = preload("res://scripts/gear.gd")
# Bought sidearms; the starter is always owned and never stored. An empty
# equipped id means the starter.
var weapons_owned: Array[String] = []
var weapon_equipped := ""
# Ammunition grades and accessories bought, and the ones currently fitted (one per slot).
var gear_owned: Array[String] = []
var gear_fitted: Array[String] = []
const EQUIPMENT_COSTS := {"light_armor": 80, "utility_rig": 70, "quiet_kit": 65, "garrote": 40, "knife": 35, "suit": 120, "glasses": 15, "moustache": 10, "beard": 25, "wig": 40, "balaclava": 30, "rf_jammer": 90}
# Carried on every job once bought; they take no equipment slot.
const HAND_TOOLS := ["garrote", "knife", "glasses", "moustache", "beard", "wig", "balaclava", "rf_jammer"]
# Jobs behind him before a tailor believes he can pay: a name, not just money.
const SUIT_NAME := 3
const INTEL_STANDARD_COST := 60
const INTEL_COORDINATED_COST := 40
const INTEL_ROOK_COST := 50
const INTEL_HANDLER_TRUST_COST := 35
const INTEL_ROOK_FRIENDLY_COST := 45
const INTEL_ROOK_WARY_COST := 55
const ROOK_INTEL_COSTS := [INTEL_ROOK_COST, INTEL_ROOK_FRIENDLY_COST, INTEL_ROOK_WARY_COST]
const HANDLER_AGREEMENTS := ["coordinate", "autonomy"]
var field_reports: Dictionary = {}
var specialization := ""
const SPECIALIZATIONS := ["resilience", "infiltration", "mobility"]
var save_blocked := false

func _ready() -> void:
	load_campaign()

func load_campaign() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK or config.get_value("meta", "schema", 0) != SCHEMA:
		save_blocked = true
		return
	var saved: Variant = config.get_value("missions", MISSION_ID, "")
	if not saved is String or not saved in ["", "share", "retain"]:
		save_blocked = true
		return
	var saved_skill: Variant = config.get_value("progression", "specialization", "")
	if not saved_skill is String or (saved_skill != "" and not SPECIALIZATIONS.has(saved_skill)) or (saved == "" and saved_skill != ""):
		save_blocked = true
		return
	var archive: Variant = config.get_value("missions", "silent_archive", false)
	if not archive is bool or (archive and saved == ""):
		save_blocked = true
		return
	var reports: Variant = config.get_value("missions", "field_reports", {})
	if not reports is Dictionary:
		save_blocked = true
		return
	for operation in reports:
		if operation in Operations.OPENERS:
			# Before the story, so they need no decision behind them.
			if (operation == Operations.ERRAND and not reports.has(Operations.COLLECTION)) or not valid_field_report(reports[operation]):
				save_blocked = true
				return
			continue
		var side_job: bool = operation in Operations.CONTRACTS
		if (not side_job and operation != MISSION_ID and operation != "silent_archive" and operation != "night_relay" and operation != "counting_room" and operation != "pier_nine" and operation != "salt_villa" and operation != "saints_eve" and operation != "persona_non_grata") or ((side_job or operation == MISSION_ID) and saved == "") or (operation in ["silent_archive", "night_relay", "counting_room", "pier_nine", "salt_villa", "saints_eve", "persona_non_grata"] and not archive) or (operation == "counting_room" and not reports.has("night_relay")) or (operation == "pier_nine" and not reports.has("counting_room")) or (operation == "salt_villa" and not reports.has("pier_nine")) or (operation == "saints_eve" and not reports.has("salt_villa")) or (operation == "persona_non_grata" and not reports.has("saints_eve")) or not valid_field_report(reports[operation]):
			save_blocked = true
			return
	var agreement: Variant = config.get_value("contacts", "handler_agreement", "")
	if not agreement is String or (agreement != "" and (saved == "" or not HANDLER_AGREEMENTS.has(agreement))):
		save_blocked = true
		return
	var attitude: Variant = config.get_value("contacts", "handler_agreement_attitude", "")
	if not attitude is String or (attitude != "" and (agreement == "" or not HandlerDialogue.ATTITUDES.has(attitude))):
		save_blocked = true
		return
	var favour_state: Variant = config.get_value("contacts", "relay_favour_state", "")
	if not favour_state is String or not favour_state in ["", "owed", "paid", "refused", "served", "diverted", "retained"]:
		save_blocked = true
		return
	var paid: Variant = config.get_value("economy", "archive_intel_cost", 0)
	if not paid is int or not paid in [0, INTEL_STANDARD_COST, INTEL_COORDINATED_COST, INTEL_ROOK_COST, INTEL_HANDLER_TRUST_COST, INTEL_ROOK_FRIENDLY_COST, INTEL_ROOK_WARY_COST] or (paid != 0 and saved == "") or (paid in [INTEL_COORDINATED_COST, INTEL_HANDLER_TRUST_COST] and agreement != "coordinate") or (paid in ROOK_INTEL_COSTS and saved != "retain" and agreement != "autonomy" and favour_state != "retained"):
		save_blocked = true
		return
	if paid == INTEL_HANDLER_TRUST_COST and HandlerDialogue.attitude_trust(attitude) != 1:
		save_blocked = true
		return
	var owned: Variant = config.get_value("economy", "equipment_owned", [])
	if not owned is Array:
		save_blocked = true
		return
	var validated: Array[String] = []
	var spent := int(paid)
	for item in owned:
		if not item is String or not EQUIPMENT_COSTS.has(item) or validated.has(item) or (item == "quiet_kit" and saved != "retain" and agreement != "autonomy" and favour_state != "retained"):
			save_blocked = true
			return
		validated.append(item)
		spent += int(EQUIPMENT_COSTS[item])
	var armed: Variant = config.get_value("economy", "weapons_owned", [])
	if not armed is Array or (not armed.is_empty() and saved == ""):
		save_blocked = true
		return
	var validated_weapons: Array[String] = []
	for id in armed:
		if not id is String or id == Weapons.STARTER or not Weapons.known(id) or validated_weapons.has(id):
			save_blocked = true
			return
		if Weapons.restricted(id) and saved != "retain" and agreement != "autonomy" and favour_state != "retained":
			save_blocked = true
			return
		validated_weapons.append(id)
		spent += Weapons.cost(id)
	var equipped: Variant = config.get_value("economy", "weapon_equipped", "")
	if not equipped is String or (equipped != "" and not validated_weapons.has(equipped)):
		save_blocked = true
		return
	var kit: Variant = config.get_value("economy", "gear_owned", [])
	if not kit is Array or (not kit.is_empty() and saved == ""):
		save_blocked = true
		return
	var validated_gear: Array[String] = []
	for id in kit:
		if not id is String or id == Gear.DEFAULT_AMMO or not Gear.known(id) or validated_gear.has(id):
			save_blocked = true
			return
		if Gear.restricted(id) and saved != "retain" and agreement != "autonomy" and favour_state != "retained":
			save_blocked = true
			return
		validated_gear.append(id)
		spent += Gear.cost(id)
	var fitted_gear: Array[String] = []
	var fitted: Variant = config.get_value("economy", "gear_fitted", [])
	if not fitted is Array or not valid_gear_fit(validated_gear, fitted, fitted_gear):
		save_blocked = true
		return
	var contract: Variant = config.get_value("contacts", "rook_contract_accepted", false)
	if not contract is bool or (contract and (saved == "" or (saved != "retain" and agreement != "autonomy"))):
		save_blocked = true
		return
	var rook_attitude: Variant = config.get_value("contacts", "rook_contract_attitude", "")
	if not rook_attitude is String or (rook_attitude != "" and (not contract or not HandlerDialogue.ATTITUDES.has(rook_attitude))):
		save_blocked = true
		return
	var penalty: Variant = config.get_value("contacts", "rook_trust_penalty_enabled", false)
	if not penalty is bool or (penalty and not contract):
		save_blocked = true
		return
	var official_contract: Variant = config.get_value("contacts", "handler_contract_accepted", false)
	if not official_contract is bool or (official_contract and (saved == "" or contract)):
		save_blocked = true
		return
	var recorded_route: Variant = config.get_value("missions", "relay_recorded_route", "")
	if not recorded_route is String or not recorded_route in ["", "independent", "handler", "rook"]:
		save_blocked = true
		return
	if (recorded_route != "" and not reports.has("night_relay")) or (favour_state != "" and (recorded_route not in ["handler", "rook"] or contract or official_contract)):
		save_blocked = true
		return
	if favour_state != "":
		var valid_handler: bool = recorded_route == "handler" and saved == "share" and agreement == "coordinate" and HandlerDialogue.attitude_trust(attitude) == 1
		var valid_rook: bool = recorded_route == "rook" and (saved == "retain" or agreement == "autonomy") and validated.has("quiet_kit") and paid in ROOK_INTEL_COSTS
		if not valid_handler and not valid_rook:
			save_blocked = true
			return
	var assignment_report: Variant = config.get_value("missions", "favour_field_record", {})
	if not assignment_report is Dictionary:
		save_blocked = true
		return
	if not valid_favour_outcome_report(favour_state, recorded_route, assignment_report):
		save_blocked = true
		return
	if favour_state == "paid":
		spent += RELAY_FAVOUR_COST
	# Everything that could have paid for what is owned: every completed job, at no
	# less than the flat rate older saves were paid, and whatever the fence bought.
	# Leave a source out and a perfectly honest save reads as tampered with.
	var earnings := reward_for_completion(saved != "", reports.get(MISSION_ID, {}), maxf(1.0, Operations.pay_scale(MISSION_ID)))
	earnings += reward_for_completion(archive, reports.get(Operations.ARCHIVE, {}), maxf(1.0, Operations.pay_scale(Operations.ARCHIVE)))
	for operation in [Operations.RELAY, Operations.CASINO, Operations.DOCKS, Operations.VILLA, Operations.FEAST, Operations.EMBASSY] + Operations.CONTRACTS + Operations.OPENERS:
		earnings += reward_for_completion(reports.has(operation), reports.get(operation, {}), maxf(1.0, Operations.pay_scale(operation)))
	earnings += maxi(0, Inventory.sales_total())
	earnings += Jobs.earned()
	earnings += contract_reward_for(contract, archive, reports.get("silent_archive", {}))
	earnings += handler_reward_for(official_contract, archive, reports.get("silent_archive", {}))
	if favour_state == "diverted":
		earnings += FAVOUR_DIVERSION_REWARD
	if spent > earnings:
		save_blocked = true
		return
	rook_contract_accepted = contract
	rook_contract_attitude = rook_attitude
	rook_trust_penalty_enabled = penalty
	handler_contract_accepted = official_contract
	equipment_owned = validated
	weapons_owned = validated_weapons
	weapon_equipped = equipped
	gear_owned = validated_gear
	gear_fitted = fitted_gear
	archive_intel_cost = paid
	handler_agreement = agreement
	handler_agreement_attitude = attitude
	field_reports = reports.duplicate(true)
	archive_completed = archive
	relay_recorded_route = recorded_route
	relay_favour_state = favour_state
	favour_field_record = assignment_report.duplicate(true)
	intel_choice = saved
	specialization = saved_skill

func record_intel(choice: String, report: Dictionary = {}) -> bool:
	if not choice in ["share", "retain"] or save_blocked:
		return false
	if not intel_choice.is_empty():
		return true
	var reports := reports_with(MISSION_ID, report)
	if not report.is_empty() and reports.is_empty():
		return false
	return write_campaign(choice, specialization, archive_completed, reports, handler_agreement)

func has_skill_point() -> bool:
	return not save_blocked and not intel_choice.is_empty() and specialization.is_empty()

func choose_specialization(value: String) -> bool:
	if not has_skill_point() or not SPECIALIZATIONS.has(value):
		return false
	return write_campaign(intel_choice, value, archive_completed, field_reports, handler_agreement)

func write_campaign(choice: String, skill: String, completed_archive: bool, reports: Dictionary, agreement: String, intel_cost: int = -1, new_equipment: Variant = null, contract: Variant = null, official_contract: Variant = null, new_attitude: Variant = null, new_rook_attitude: Variant = null, new_relay_route: Variant = null, new_favour_state: Variant = null, new_favour_report: Variant = null, new_weapons: Variant = null, new_weapon_equipped: Variant = null, new_gear: Variant = null, new_gear_fitted: Variant = null) -> bool:
	var attitude: String = handler_agreement_attitude if new_attitude == null else str(new_attitude)
	if attitude != "" and (agreement == "" or not HandlerDialogue.ATTITUDES.has(attitude)):
		return false
	var official_accepted := handler_contract_accepted if official_contract == null else bool(official_contract)
	var accepted := rook_contract_accepted if contract == null else bool(contract)
	var rook_attitude: String = rook_contract_attitude if new_rook_attitude == null else str(new_rook_attitude)
	if rook_attitude != "" and (not accepted or not HandlerDialogue.ATTITUDES.has(rook_attitude)):
		return false
	var penalty := rook_trust_penalty_enabled or (accepted and not rook_contract_accepted)
	var paid := archive_intel_cost if intel_cost == -1 else intel_cost
	var owned: Array[String] = equipment_owned.duplicate()
	if new_equipment != null:
		owned.assign(new_equipment)
	var armed: Array[String] = weapons_owned.duplicate()
	if new_weapons != null:
		armed.assign(new_weapons)
	var equipped: String = weapon_equipped if new_weapon_equipped == null else str(new_weapon_equipped)
	var kit: Array[String] = gear_owned.duplicate()
	if new_gear != null:
		kit.assign(new_gear)
	var fitted: Array[String] = []
	if not valid_gear_fit(kit, gear_fitted if new_gear_fitted == null else new_gear_fitted, fitted):
		return false
	var recorded_route: String = relay_recorded_route if new_relay_route == null else str(new_relay_route)
	var favour_state: String = relay_favour_state if new_favour_state == null else str(new_favour_state)
	var assignment_report: Dictionary = favour_field_record if new_favour_report == null else new_favour_report
	if not valid_favour_outcome_report(favour_state, recorded_route, assignment_report):
		return false
	var config := ConfigFile.new()
	config.set_value("meta", "schema", SCHEMA)
	config.set_value("missions", MISSION_ID, choice)
	config.set_value("missions", "silent_archive", completed_archive)
	config.set_value("missions", "field_reports", reports)
	config.set_value("missions", "relay_recorded_route", recorded_route)
	config.set_value("missions", "favour_field_record", assignment_report)
	config.set_value("contacts", "relay_favour_state", favour_state)
	config.set_value("progression", "specialization", skill)
	config.set_value("contacts", "handler_agreement", agreement)
	config.set_value("contacts", "handler_agreement_attitude", attitude)
	config.set_value("contacts", "rook_contract_accepted", accepted)
	config.set_value("contacts", "rook_contract_attitude", rook_attitude)
	config.set_value("contacts", "rook_trust_penalty_enabled", penalty)
	config.set_value("contacts", "handler_contract_accepted", official_accepted)
	config.set_value("economy", "archive_intel_cost", paid)
	config.set_value("economy", "equipment_owned", owned)
	config.set_value("economy", "weapons_owned", armed)
	config.set_value("economy", "weapon_equipped", equipped)
	config.set_value("economy", "gear_owned", kit)
	config.set_value("economy", "gear_fitted", fitted)
	if config.save(TEMP_PATH) != OK:
		return false
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(TEMP_PATH), ProjectSettings.globalize_path(SAVE_PATH)) != OK:
		return false
	intel_choice = choice
	specialization = skill
	archive_completed = completed_archive
	relay_recorded_route = recorded_route
	relay_favour_state = favour_state
	favour_field_record = assignment_report.duplicate(true)
	rook_contract_accepted = accepted
	rook_contract_attitude = rook_attitude
	rook_trust_penalty_enabled = penalty
	handler_contract_accepted = official_accepted
	equipment_owned = owned
	weapons_owned = armed
	weapon_equipped = equipped
	gear_owned = kit
	gear_fitted = fitted
	archive_intel_cost = paid
	handler_agreement = agreement
	handler_agreement_attitude = attitude
	field_reports = reports.duplicate(true)
	return true

func record_archive(report: Dictionary = {}) -> bool:
	if save_blocked or intel_choice.is_empty():
		return false
	if archive_completed:
		return true
	var reports := reports_with("silent_archive", report)
	if not report.is_empty() and reports.is_empty():
		return false
	return write_campaign(intel_choice, specialization, true, reports, handler_agreement)

func valid_field_report(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 6:
		return false
	for key in ["seconds", "damage", "shots", "hits"]:
		var number: Variant = value.get(key)
		if not number is int or number < 0:
			return false
	if value["hits"] > value["shots"]:
		return false
	return value.get("alerted") is bool and value.get("guard_down") is bool

func reports_with(operation: String, report: Dictionary) -> Dictionary:
	var reports := field_reports.duplicate(true)
	if not report.is_empty():
		if not valid_field_report(report):
			return {}
		reports[operation] = report.duplicate(true)
	return reports

func field_report(operation: String) -> Dictionary:
	var report: Dictionary = field_reports.get(operation, {})
	return report.duplicate(true)

func can_negotiate_handler() -> bool:
	return not save_blocked and not intel_choice.is_empty() and handler_agreement.is_empty()

func negotiate_handler(choice: String, attitude := "") -> bool:
	if not can_negotiate_handler() or not HANDLER_AGREEMENTS.has(choice) or (attitude != "" and not HandlerDialogue.ATTITUDES.has(attitude)):
		return false
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, choice, -1, null, null, null, attitude)

func handler_trust() -> int:
	var trust := 1 if intel_choice == "share" else (-1 if intel_choice == "retain" else 0)
	return trust + favour_relationship_delta("handler") + HandlerDialogue.attitude_trust(handler_agreement_attitude) + (1 if handler_agreement == "coordinate" else (-1 if handler_agreement == "autonomy" else 0)) + (1 if handler_contract_reward() > 0 else 0) - (1 if rook_trust_penalty_enabled and rook_contract_reward() > 0 else 0)

func independent_leverage() -> int:
	return (1 if intel_choice == "retain" else 0) + (1 if handler_agreement == "autonomy" else 0) + (1 if relay_favour_state == "retained" else 0)

# Deployment kit is session-local, independent of permanent progression.
var deployment_kit := "standard"
var deployment_equipment := ""
const KITS := ["standard", "protection", "supplies"]

func select_deployment_kit(kit: String) -> bool:
	if not KITS.has(kit):
		return false
	deployment_kit = kit
	return true

func kit_health_bonus() -> int:
	return 25 if deployment_kit == "protection" else 0

func kit_reserve() -> int:
	return 40 if deployment_kit == "supplies" else (16 if deployment_kit == "protection" else 24)

const Operations = preload("res://scripts/operation_catalog.gd")
var selected_operation := Operations.HOTEL

func available_operations() -> Array[String]:
	# Nobody hands a hotel job to a man who has never stolen anything.
	if intel_choice.is_empty():
		for opener in Operations.OPENERS:
			if not field_reports.has(opener):
				return [opener] as Array[String]
	var result := Operations.available_operations(not intel_choice.is_empty(), archive_completed, field_reports.has(Operations.RELAY), field_reports.has(Operations.CASINO), field_reports.has(Operations.DOCKS), field_reports.has(Operations.VILLA), field_reports.has(Operations.FEAST))
	if not intel_choice.is_empty():
		# The board sits ahead of the story, like the other side work.
		var offers := Jobs.listing(jobs_done())
		for index in offers.size():
			result.insert(1 + index, offers[index])
	return result

func select_operation(operation: String) -> bool:
	if not available_operations().has(operation):
		return false
	selected_operation = operation
	return true

# Earned credits are derived from canonical completions, never from replay counts.
func operation_completed(operation: String) -> bool:
	if Jobs.is_job(operation):
		return Jobs.is_settled(operation)
	match operation:
		Operations.HOTEL:
			return not intel_choice.is_empty()
		Operations.ARCHIVE:
			return archive_completed
		Operations.RELAY:
			return field_reports.has(Operations.RELAY)
		Operations.CASINO:
			return field_reports.has(Operations.CASINO)
		Operations.DOCKS:
			return field_reports.has(Operations.DOCKS)
		Operations.VILLA:
			return field_reports.has(Operations.VILLA)
		Operations.FEAST:
			return field_reports.has(Operations.FEAST)
		Operations.EMBASSY:
			return field_reports.has(Operations.EMBASSY)
		Operations.CONTRACT, Operations.WIRE, Operations.BRAKES, Operations.COLLECTION, Operations.ERRAND:
			return field_reports.has(operation)
	return false

func operation_reward(operation: String) -> int:
	return reward_for_completion(operation_completed(operation), field_report(operation), Operations.pay_scale(operation) * Operations.noise_factor(operation, field_report(operation)))

# scale 1.0 is the full rate. Saves are checked against it: pay used to be
# flat, so a save made then must never read as having overspent.
func reward_for_completion(completed: bool, report: Dictionary, scale := 1.0) -> int:
	if not completed:
		return 0
	var reward := 100
	if not report.is_empty():
		if not bool(report["alerted"]):
			reward += 40
		if int(report["damage"]) == 0:
			reward += 20
		if int(report["shots"]) == 0 and not bool(report["guard_down"]):
			reward += 20
	return roundi(float(reward) * scale)

# What rent and expenses took from the jobs completed so far.
func living_costs() -> int:
	var total := 0
	for operation in [Operations.HOTEL, Operations.ARCHIVE, Operations.RELAY, Operations.CASINO, Operations.DOCKS, Operations.VILLA, Operations.FEAST, Operations.EMBASSY] + Operations.CONTRACTS + Operations.OPENERS:
		if operation_completed(operation):
			total += Operations.expenses_for(operation)
	return total + Jobs.spent_on_living()

func earned_credits() -> int:
	return operation_reward(Operations.HOTEL) + operation_reward(Operations.ARCHIVE) + operation_reward(Operations.RELAY) + operation_reward(Operations.CASINO) + operation_reward(Operations.DOCKS) + operation_reward(Operations.VILLA) + operation_reward(Operations.FEAST) + operation_reward(Operations.EMBASSY) + (Operations.CONTRACTS + Operations.OPENERS).reduce(func(total: int, job: String) -> int: return total + operation_reward(job), 0) + rook_contract_reward() + handler_contract_reward() + (FAVOUR_DIVERSION_REWARD if relay_favour_state == "diverted" else 0) + Jobs.earned()

# Everything bought or paid for so far.
func total_spent() -> int:
	var spent := archive_intel_cost
	for item in equipment_owned:
		spent += int(EQUIPMENT_COSTS[item])
	for id in weapons_owned:
		spent += Weapons.cost(id)
	for id in gear_owned:
		spent += Gear.cost(id)
	return spent + Hideout.spent() + SiteIntel.spent() + (RELAY_FAVOUR_COST if relay_favour_state == "paid" else 0)

func available_credits() -> int:
	# Someone who bought kit when pay was flat is never left in debt by the lower rates.
	return maxi(0, earned_credits() - living_costs() + Inventory.sales_total() - total_spent() - Reputation.held_back() - Inventory.bribes_total())

func archive_intel_price() -> int:
	# Ownership freezes the historical price and supplier, not today's standing.
	if owns_archive_intel():
		return archive_intel_cost
	if handler_agreement == "coordinate":
		if HandlerDialogue.attitude_trust(handler_agreement_attitude) == 1 and handler_trust() >= 2:
			return INTEL_HANDLER_TRUST_COST
		return INTEL_COORDINATED_COST
	if independent_supplier_available():
		if rook_reputation() > 0:
			return INTEL_ROOK_FRIENDLY_COST
		if rook_reputation() < 0:
			return INTEL_ROOK_WARY_COST
		return INTEL_ROOK_COST
	return INTEL_STANDARD_COST

func archive_intel_source() -> String:
	return "Rook" if archive_intel_price() in ROOK_INTEL_COSTS else "Handler"

func archive_intel_quote_note() -> String:
	if owns_archive_intel():
		return "Recorded purchase price"
	match archive_intel_price():
		INTEL_HANDLER_TRUST_COST:
			return "Handler trust discount"
		INTEL_ROOK_FRIENDLY_COST:
			return "Rook relationship discount"
		INTEL_ROOK_WARY_COST:
			return "Rook wary-contact surcharge"
		INTEL_COORDINATED_COST:
			return "Coordination agreement rate"
	return "Standard supplier rate"

func owns_archive_intel() -> bool:
	return archive_intel_cost > 0

func buy_archive_intel(expected_price := -1) -> bool:
	var price := archive_intel_price()
	if expected_price != -1 and expected_price != price:
		return false
	if save_blocked or intel_choice.is_empty() or owns_archive_intel() or available_credits() < price:
		return false
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, price)

func owns_equipment(item: String) -> bool:
	# A knife brought home from a job is as good as a bought one, and cost nothing.
	return equipment_owned.has(item) or (item == "knife" and Inventory.has_blade())

func independent_supplier_available() -> bool:
	return not save_blocked and independent_leverage() > 0

func buy_equipment(item: String) -> bool:
	if save_blocked or intel_choice.is_empty() or not EQUIPMENT_COSTS.has(item) or owns_equipment(item):
		return false
	if item == "quiet_kit" and not independent_supplier_available():
		return false
	if item == "suit" and jobs_done() < SUIT_NAME:
		return false
	if available_credits() < int(EQUIPMENT_COSTS[item]):
		return false
	var next_owned: Array[String] = equipment_owned.duplicate()
	next_owned.append(item)
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, -1, next_owned)

func owns_weapon(id: String) -> bool:
	return id == Weapons.STARTER or weapons_owned.has(id)

# What the agent is carrying: the equipped sidearm, or the starter.
func current_weapon() -> String:
	return weapon_equipped if weapons_owned.has(weapon_equipped) else Weapons.STARTER

# How many jobs the agent has finished: what the better brokers ask about.
func jobs_done() -> int:
	var done := 0
	for operation in [Operations.HOTEL, Operations.ARCHIVE, Operations.RELAY, Operations.CASINO, Operations.DOCKS, Operations.VILLA, Operations.FEAST, Operations.EMBASSY] + Operations.CONTRACTS:
		if operation_completed(operation):
			done += 1
	return done + Jobs.count()

# A broker deals only with a name he has heard enough of; restricted weapons
# also need an independent supplier.
func weapon_for_sale(id: String) -> bool:
	return Weapons.known(id) and Brokers.jobs_missing(id, jobs_done()) == 0 and (not Weapons.restricted(id) or independent_supplier_available())

func buy_weapon(id: String) -> bool:
	if save_blocked or intel_choice.is_empty() or not weapon_for_sale(id) or owns_weapon(id) or available_credits() < Weapons.cost(id):
		return false
	var next_owned: Array[String] = weapons_owned.duplicate()
	next_owned.append(id)
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, -1, null, null, null, null, null, null, null, null, next_owned)

# A bought weapon leaves the kit for good (sold or left behind). The caller settles the
# credits: the cost it had counted as spent comes back through Inventory.written_off.
func surrender_weapon(id: String) -> bool:
	if save_blocked or id == Weapons.STARTER or not weapons_owned.has(id):
		return false
	var next_owned: Array[String] = weapons_owned.duplicate()
	next_owned.erase(id)
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, -1, null, null, null, null, null, null, null, null, next_owned, "")

func equip_weapon(id: String) -> bool:
	if id == Weapons.STARTER and Inventory.starter_is_gone():
		return false
	if save_blocked or not owns_weapon(id):
		return false
	if current_weapon() == id:
		return true
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, -1, null, null, null, null, null, null, null, null, null, "" if id == Weapons.STARTER else id)

# Fitted gear must be owned, known, and at most one item per slot.
static func valid_gear_fit(owned: Array, fitted: Array, out: Array[String]) -> bool:
	var slots: Array[String] = []
	for id in fitted:
		if not id is String or not owned.has(id) or out.has(id) or slots.has(Gear.slot(id)):
			return false
		slots.append(Gear.slot(id))
		out.append(id)
	return true

func owns_gear(id: String) -> bool:
	return id == Gear.DEFAULT_AMMO or gear_owned.has(id)

func gear_is_fitted(id: String) -> bool:
	if id == Gear.DEFAULT_AMMO:
		return not gear_fitted.any(func(other: String) -> bool: return Gear.is_ammo(other))
	return gear_fitted.has(id)

# What the carried weapon is like with the fitted gear (see gear.gd).
func current_loadout() -> Dictionary:
	return Gear.effective(current_weapon(), gear_fitted)

# Restricted gear is only for sale through an independent supplier.
func gear_for_sale(id: String) -> bool:
	return Gear.known(id) and (not Gear.restricted(id) or independent_supplier_available())

func buy_gear(id: String) -> bool:
	if save_blocked or intel_choice.is_empty() or not gear_for_sale(id) or owns_gear(id) or available_credits() < Gear.cost(id):
		return false
	var next_owned: Array[String] = gear_owned.duplicate()
	next_owned.append(id)
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, -1, null, null, null, null, null, null, null, null, null, null, next_owned)

# Fit an owned item, replacing what is in its slot; the default ammunition simply empties the slot.
func fit_gear(id: String) -> bool:
	if save_blocked or not owns_gear(id) or not Gear.known(id):
		return false
	var next: Array[String] = []
	for other in gear_fitted:
		if Gear.slot(other) != Gear.slot(id):
			next.append(other)
	if id != Gear.DEFAULT_AMMO:
		next.append(id)
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, -1, null, null, null, null, null, null, null, null, null, null, null, next)

func remove_gear(id: String) -> bool:
	if save_blocked or not gear_fitted.has(id):
		return false
	var next: Array[String] = gear_fitted.duplicate()
	next.erase(id)
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, -1, null, null, null, null, null, null, null, null, null, null, null, next)

# Rook's standing derives from recorded dealings, not general leverage.
static func rook_attitude_reputation(attitude: String) -> int:
	match attitude:
		"sarcastic":
			return 1
		"aggressive":
			return -1
	return 0

static func rook_attitude_reply(attitude: String) -> String:
	match attitude:
		"professional":
			return "Straight to business. Fine by me."
		"diplomatic":
			return "Save the charm for the embassy. Let's talk terms."
		"sarcastic":
			return "A sense of humour. Finally, someone worth dealing with."
		"aggressive":
			return "Try that tone elsewhere. I don't work for you."
	return ""

func rook_reputation() -> int:
	return rook_attitude_reputation(rook_contract_attitude) + favour_relationship_delta("rook") + (1 if owns_equipment("quiet_kit") else 0) + (1 if archive_intel_cost in ROOK_INTEL_COSTS else 0) + (1 if rook_contract_reward() > 0 else 0)

func rook_relationship() -> String:
	if not independent_supplier_available():
		return "No access"
	if rook_reputation() >= 2:
		return "Established client"
	if rook_reputation() == 1:
		return "Known client" if owns_equipment("quiet_kit") or archive_intel_cost in ROOK_INTEL_COSTS or rook_contract_reward() > 0 else "Known contact"
	if rook_reputation() < 0:
		return "Wary contact"
	return "New contact"

func rook_message() -> String:
	if not independent_supplier_available():
		return "Bring something to the table before we talk business."
	if rook_reputation() >= 2:
		return "We have an established relationship. That matters."
	if rook_reputation() < 0:
		return "I remember your attitude. Business only."
	if rook_contract_reward() > 0:
		return "The archive stayed quiet. You delivered on our agreement."
	if owns_equipment("quiet_kit"):
		return "You bought my movement kit. I hope it earns its keep."
	if archive_intel_cost in ROOK_INTEL_COSTS:
		return "You bought my reconnaissance. The information is yours."
	if not rook_contract_attitude.is_empty():
		return rook_attitude_reply(rook_contract_attitude)
	return "I trade in access, not loyalty. My reconnaissance offers are in the briefing."

func can_accept_rook_contract() -> bool:
	return independent_supplier_available() and not intel_choice.is_empty() and not archive_completed and not rook_contract_accepted and not handler_contract_accepted

func accept_rook_contract(attitude := "") -> bool:
	if not can_accept_rook_contract() or (attitude != "" and not HandlerDialogue.ATTITUDES.has(attitude)):
		return false
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, -1, null, true, null, null, attitude)

func contract_reward_for(accepted: bool, completed: bool, report: Dictionary) -> int:
	if not accepted or not completed or report.is_empty():
		return 0
	return ROOK_CONTRACT_REWARD if not bool(report.get("alerted", true)) else 0

func rook_contract_reward() -> int:
	return contract_reward_for(rook_contract_accepted, archive_completed, field_report(Operations.ARCHIVE))

func rook_contract_status() -> String:
	if rook_contract_accepted:
		if not archive_completed:
			return "Accepted: complete Silent Archive without full alert."
		if rook_contract_reward() > 0:
			return "Fulfilled: +35 credits, +1 Rook reputation" + (", -1 handler trust." if rook_trust_penalty_enabled else ".")
		return "Closed: the first completion did not meet the condition."
	if handler_contract_accepted:
		return "Unavailable: official contract already accepted."
	if archive_completed:
		return "Closed: Silent Archive already completed."
	if can_accept_rook_contract():
		return "Available: +35 credits, +1 Rook reputation, -1 handler trust on success."
	return "Locked: independent access required."

func can_accept_handler_contract() -> bool:
	return not save_blocked and not intel_choice.is_empty() and not archive_completed and not rook_contract_accepted and not handler_contract_accepted

func accept_handler_contract() -> bool:
	if not can_accept_handler_contract():
		return false
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, -1, null, null, true)

func handler_reward_for(accepted: bool, completed: bool, report: Dictionary) -> int:
	if not accepted or not completed or report.is_empty():
		return 0
	return HANDLER_CONTRACT_REWARD if report.get("damage", -1) == 0 else 0

func handler_contract_reward() -> int:
	return handler_reward_for(handler_contract_accepted, archive_completed, field_report(Operations.ARCHIVE))

func handler_contract_status() -> String:
	if handler_contract_accepted:
		if not archive_completed:
			return "Accepted: complete Silent Archive without damage."
		if handler_contract_reward() > 0:
			return "Fulfilled: +30 credits and +1 trust."
		return "Closed: first completion did not meet the condition."
	if rook_contract_accepted:
		return "Unavailable: Rook contract already accepted."
	if archive_completed:
		return "Closed: Silent Archive already completed."
	if can_accept_handler_contract():
		return "Available: +30 credits and +1 trust for no damage."
	return "Locked: complete Unexpected Guest."

func archive_contract_summary() -> String:
	if rook_contract_accepted:
		return "Rook: " + rook_contract_status()
	if handler_contract_accepted:
		return "Handler: " + handler_contract_status()
	return ""

# Session-only deployment choice, never changes a canonical field report.
var selected_relay_route := ""

func available_relay_routes() -> Array[String]:
	var routes: Array[String] = []
	if save_blocked or not archive_completed:
		return routes
	routes.append("independent")
	if handler_contract_reward() > 0:
		routes.append("handler")
	elif rook_contract_reward() > 0:
		routes.append("rook")
	elif not handler_contract_accepted and not rook_contract_accepted:
		# Relationship favours are an alternative to signing a contract, not
		# a way to bypass failed or mutually exclusive contract outcomes.
		if handler_agreement == "coordinate" and handler_trust() >= 3:
			routes.append("handler")
		if independent_supplier_available() and rook_reputation() >= 2:
			routes.append("rook")
	return routes

func relay_route_reason(route: String) -> String:
	if not available_relay_routes().has(route):
		return "Unavailable"
	match route:
		"handler":
			return "Fulfilled official contract" if handler_contract_reward() > 0 else "Handler favour: trusted relationship"
		"rook":
			return "Fulfilled Rook contract" if rook_contract_reward() > 0 else "Rook favour: established client"
	return "No sponsor required"

func select_relay_route(route: String) -> bool:
	if not available_relay_routes().has(route):
		return false
	selected_relay_route = route
	return true

func relay_route() -> String:
	var routes := available_relay_routes()
	if routes.has(selected_relay_route):
		return selected_relay_route
	# Keep the original default for completed sponsor contracts.
	if handler_contract_reward() > 0 and routes.has("handler"):
		return "handler"
	if rook_contract_reward() > 0 and routes.has("rook"):
		return "rook"
	return "independent"

func relay_uses_favour(route: String) -> bool:
	return route in ["handler", "rook"] and available_relay_routes().has(route) and not handler_contract_accepted and not rook_contract_accepted

# The casino job has no sponsor and no route: one clean record, kept once.
func record_casino(report: Dictionary) -> bool:
	if save_blocked or not operation_completed(Operations.RELAY) or not valid_field_report(report):
		return false
	if operation_completed(Operations.CASINO):
		return true
	var reports := reports_with(Operations.CASINO, report)
	return write_campaign(intel_choice, specialization, archive_completed, reports, handler_agreement)

# The first jobs, in order; each pays once.
func record_opener(report: Dictionary, operation: String) -> bool:
	if save_blocked or not valid_field_report(report) or not operation in Operations.OPENERS:
		return false
	if operation == Operations.ERRAND and not operation_completed(Operations.COLLECTION):
		return false
	if operation_completed(operation):
		return true
	var reports := reports_with(operation, report)
	return write_campaign(intel_choice, specialization, archive_completed, reports, handler_agreement)

# A side contract: paid once, and nothing on the ladder waits on it.
func record_contract(report: Dictionary, operation := Operations.CONTRACT) -> bool:
	if save_blocked or intel_choice.is_empty() or not valid_field_report(report) or not operation in Operations.CONTRACTS:
		return false
	if operation_completed(operation):
		return true
	var reports := reports_with(operation, report)
	return write_campaign(intel_choice, specialization, archive_completed, reports, handler_agreement)

# A job off the board is paid once, at what it was offered for.
func record_job(report: Dictionary, operation: String, bonus := 1.0) -> bool:
	if save_blocked or intel_choice.is_empty() or not valid_field_report(report) or not Jobs.is_job(operation):
		return false
	var haggled: float = bonus * load("res://scripts/progress.gd").pay_factor()
	return Jobs.settle(operation, reward_for_completion(true, report, Operations.pay_scale(operation) * haggled * Jobs.terms_factor(operation, report)), Operations.expenses_for(operation))

# Pier Nine follows the casino: no sponsor, no route, one clean record.
func record_docks(report: Dictionary) -> bool:
	if save_blocked or not operation_completed(Operations.CASINO) or not valid_field_report(report):
		return false
	if operation_completed(Operations.DOCKS):
		return true
	var reports := reports_with(Operations.DOCKS, report)
	return write_campaign(intel_choice, specialization, archive_completed, reports, handler_agreement)

# Salt Villa follows the pier: the manifest is what named the buyer.
func record_villa(report: Dictionary) -> bool:
	if save_blocked or not operation_completed(Operations.DOCKS) or not valid_field_report(report):
		return false
	if operation_completed(Operations.VILLA):
		return true
	var reports := reports_with(Operations.VILLA, report)
	return write_campaign(intel_choice, specialization, archive_completed, reports, handler_agreement)

# Saint's Eve follows the villa: the ledger is what gives away the deeds.
func record_feast(report: Dictionary) -> bool:
	if save_blocked or not operation_completed(Operations.VILLA) or not valid_field_report(report):
		return false
	if operation_completed(Operations.FEAST):
		return true
	var reports := reports_with(Operations.FEAST, report)
	return write_campaign(intel_choice, specialization, archive_completed, reports, handler_agreement)

# The embassy follows the feast: somebody paid for those deeds.
func record_embassy(report: Dictionary) -> bool:
	if save_blocked or not operation_completed(Operations.FEAST) or not valid_field_report(report):
		return false
	if operation_completed(Operations.EMBASSY):
		return true
	var reports := reports_with(Operations.EMBASSY, report)
	return write_campaign(intel_choice, specialization, archive_completed, reports, handler_agreement)

func record_relay(report: Dictionary, entry_route := "") -> bool:
	if save_blocked or not archive_completed or not valid_field_report(report):
		return false
	if operation_completed(Operations.RELAY):
		return true
	var route: String = relay_route() if entry_route.is_empty() else entry_route
	if not available_relay_routes().has(route):
		return false
	var reports := reports_with(Operations.RELAY, report)
	var favour_state := "owed" if relay_uses_favour(route) else ""
	return write_campaign(intel_choice, specialization, archive_completed, reports, handler_agreement, -1, null, null, null, null, null, route, favour_state)

func relay_favour_message() -> String:
	if relay_favour_state.is_empty():
		return ""
	var contact := "Handler" if relay_recorded_route == "handler" else "Rook"
	match relay_favour_state:
		"owed":
			return contact + ": I arranged your access. I expect something in return."
		"paid":
			return contact + ": Account settled. We can do business again."
		"refused":
			return contact + ": I will remember that you refused to return the favour."
		"served":
			return contact + ": You delivered the package. We are even."
		"diverted":
			return contact + ": You sold my package to the other side. I will not forget that."
		"retained":
			return contact + ": You kept my package. Consider our relationship changed."
	return ""

func can_attempt_favour_assignment() -> bool:
	return not save_blocked and relay_favour_state == "owed" and operation_completed(Operations.RELAY) and relay_recorded_route in ["handler", "rook"]

func favour_assignment_condition() -> String:
	return "Extract without taking damage." if relay_recorded_route == "handler" else "Extract without triggering full alert."

static func favour_report_meets_condition(route: String, report: Dictionary) -> bool:
	match route:
		"handler":
			return int(report.get("damage", -1)) == 0
		"rook":
			return not bool(report.get("alerted", true))
	return false

func valid_favour_outcome_report(outcome: String, route: String, report: Dictionary) -> bool:
	if report.is_empty():
		# Older served saves did not record metrics; new betrayals always do.
		return outcome not in ["diverted", "retained"]
	return outcome in FAVOUR_OUTCOMES and valid_field_report(report) and favour_report_meets_condition(route, report)

func favour_relationship_delta(contact: String) -> int:
	if relay_recorded_route == contact:
		if relay_favour_state == "diverted":
			return -2
		if relay_favour_state in ["refused", "retained"]:
			return -1
	elif relay_favour_state == "diverted" and contact in ["handler", "rook"]:
		return 1
	return 0

func favour_rival_name() -> String:
	return "Rook" if relay_recorded_route == "handler" else "Handler"

func favour_outcome_summary() -> String:
	match relay_favour_state:
		"served":
			return "Delivered to sponsor · debt settled · no credit reward"
		"diverted":
			return "Delivered to " + favour_rival_name() + " · +%d credits · sponsor -2, rival +1 relationship" % FAVOUR_DIVERSION_REWARD
		"retained":
			return "Package retained · +1 independent leverage · sponsor -1 relationship"
	return ""

func favour_assignment_report() -> Dictionary:
	return favour_field_record.duplicate(true)

func favour_assignment_qualifies(report: Dictionary) -> bool:
	return can_attempt_favour_assignment() and valid_field_report(report) and favour_report_meets_condition(relay_recorded_route, report)

func complete_favour_assignment(report: Dictionary, outcome := "served") -> bool:
	if not FAVOUR_OUTCOMES.has(outcome) or not favour_assignment_qualifies(report):
		return false
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, -1, null, null, null, null, null, null, outcome, report)

func resolve_relay_favour(pay: bool) -> bool:
	if save_blocked or relay_favour_state != "owed":
		return false
	if pay and available_credits() < RELAY_FAVOUR_COST:
		return false
	return write_campaign(intel_choice, specialization, archive_completed, field_reports, handler_agreement, -1, null, null, null, null, null, null, "paid" if pay else "refused")

func select_deployment_equipment(item: String) -> bool:
	if not item.is_empty() and not owns_equipment(item):
		return false
	deployment_equipment = item
	return true

func equipment_active(item: String) -> bool:
	return deployment_equipment == item and owns_equipment(item)
