extends Node3D
const Typography = preload("res://scripts/typography.gd")
const SceneGroups = preload("res://scripts/scene_groups.gd")

const SceneAmbience = preload("res://scripts/scene_ambience.gd")
const Jobs = preload("res://scripts/job_board.gd")
const Operations = preload("res://scripts/operation_catalog.gd")
const Handler = preload("res://scripts/handler_dialogue.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const IncidentLog = preload("res://scripts/incident_log.gd")
const FieldOverlay = preload("res://scripts/field_overlay.gd")
const SideObjectives = preload("res://scripts/side_objectives.gd")
const Alarm = preload("res://scripts/alarm.gd")
const PoliceResponse = preload("res://scripts/police_response.gd")
const Reputation = preload("res://scripts/reputation.gd")
const Session = preload("res://scripts/session.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const Score = preload("res://scripts/score.gd")
const Windows = preload("res://scripts/windows.gd")
const TraceWatch = preload("res://scripts/trace_watch.gd")
const Earshot = preload("res://scripts/noise.gd")
const FirstAid = preload("res://scripts/first_aid.gd")
const LampWatch = preload("res://scripts/lamp_watch.gd")
const Doors = preload("res://scripts/doors.gd")
const Shuffle = preload("res://scripts/shuffle.gd")
const Checkpoint = preload("res://scripts/checkpoint.gd")
const Challenges = preload("res://scripts/challenges.gd")
const MissionTrace = preload("res://scripts/mission_trace.gd")
const DebriefScreen = preload("res://scripts/debrief_screen.gd")
const Progress = preload("res://scripts/progress.gd")
var trace := MissionTrace.new()
var debrief_screen: CanvasLayer
var debrief_shown := false
const GuardRoutines = preload("res://scripts/guard_routines.gd")
const FieldRecords = preload("res://scripts/field_records.gd")
const Practice = preload("res://scripts/practice.gd")
const Footage = preload("res://scripts/footage.gd")
const AwarenessHud = preload("res://scripts/awareness_hud.gd")
var side_entries: Array = []
var alarm_entries: Array = []
var alarm: Node3D
var police: Node3D
# What could end in a call to the police: a body somebody came across, or a
# bystander who saw or heard enough to shout for security.
var body_found := false
var witnessed := false
# Cameras that have a clear clip of the agent this job (by camera name).
var footage: Array[String] = []
var side: Node3D
var supply_entries: Array = []
var supplies: Node3D
var drops: Node3D
var doors: Node3D
var door_entries: Array = []
const BodyDrag = preload("res://scripts/body_drag.gd")
const Melee = preload("res://scripts/melee.gd")
const KitchenKnives = preload("res://scripts/kitchen_knives.gd")
const BodyLoot = preload("res://scripts/body_loot.gd")
const LootPanel = preload("res://scripts/loot_panel.gd")
const Inventory = preload("res://scripts/inventory.gd")
var drag := BodyDrag.new()
# Seconds after a theft before anybody misses what went.
var noticed_in := 40.0
var melee := Melee.new()
var melee_requested := ""
var knives := KitchenKnives.new()
var stash_entries: Array = []
# The backs of the parked vehicles, which take a body as well as any cupboard.
var boot_entries: Array = []
var failure_veil: ColorRect
var overlay: Control
var incident_log := IncidentLog.new()
const Hideout = preload("res://scripts/hideout.gd")
const GuardNet = preload("res://scripts/guard_net.gd")
const RadioCheck = preload("res://scripts/radio_check.gd")
const NavGrid = preload("res://scripts/nav_grid.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
var guard_net := GuardNet.new()
# The RF jammer: one go a job, and while it lasts nothing of theirs gets out on air.
const JAM_SECONDS := 20.0
var jam_left := 0.0
var jam_used := false
var radio_checks := RadioCheck.new()
# How long the gun has been on a man, and whether somebody has talked.
const HOLD_UP_TIME := 0.6
var held_man: Node3D
var held_for := 0.0
var informed := false
var net_label: Label
var net_heard := 0
var incident_panel: Label
var radio_label: Label
var radio_remaining := 0.0
const INTRO_DURATION := 2.8
const INTRO_FADE := 0.65
var intro_remaining := 0.0
var intro_card: PanelContainer
var intro_title: Label
var intro_subtitle: Label
const RADIO_DURATION := 5.0

enum Stage { RECOVER, EXTRACT, COMPLETE, FAILED, DEBRIEF }
enum IntelDecision { UNDECIDED, SHARE, RETAIN }
var intel_decision: IntelDecision = IntelDecision.UNDECIDED
var campaign_replay := false
# What this job did to the agent's name, once it is over.
var reputation_change: Dictionary = {}
var favour_assignment := false
var favour_condition_met := false
var relay_entry_route := ""
var record_failed := false
var specialization_save_failed := false
var decision_label: Label
var report_label: Label
var elapsed_seconds := 0.0
var final_field_report: Dictionary = {}

var intel_point := Vector3(-3.65, 1.38, -3.92)
var exit_point := Vector3(0, 0.65, 9)
# Where outsiders called to the site turn up, when that is not the way out.
var arrival_point := Vector3.INF
var operation_id := Operations.HOTEL
const REACH := 1.85
var stage: Stage = Stage.RECOVER
var player: CharacterBody3D
var intel: Node3D
var exit: Node3D
var objective: Label
var security_label: Label
var alert_announced := false
# A site cannot stay on its toes for ever. Give everybody the slip for this long
# and it stands down: still sharper than it was, and who saw him still knows him.
const CALM_AFTER := 60.0
var coffee: Node3D
var insider: Node3D
var stood_down := false
var quiet_for := 0.0
var prompt: Label
var interact_requested := false
# Catching a baton: one man at a time, and pressing early leaves him open.
const COUNTER_BUSY := 0.9
const COUNTER_FUMBLE := 0.8
const FUMBLE_RANGE := 3.0
var counter_wait := 0.0
var search_requested := false
# What the job just done taught, for the last screen.
var lesson: Dictionary = {}
var challenges: Dictionary = {}
# {points, before}: this run's score and the one there was to beat (-1: none).
var score_card: Dictionary = {}
var loot_body: Node3D
var loot_index := 0
var loot_panel: PanelContainer
var loot_notice := ""
var loot_notice_remaining := 0.0
var score: Score
var windows: Windows
var failure_reason := "Agent incapacitated"
# A quiet contract is done on the spot: how far along, and when it next clinks.
const CLINK_EVERY := 1.6
var work_done := 0.0
var clink_in := 0.0

func _ready() -> void:
	player = get_parent().get_node("Agent") as CharacterBody3D
	var ambience := SceneAmbience.new()
	ambience.name = "SceneAmbience"
	ambience.profile = SceneAmbience.profile_for(operation_id)
	ambience.position = Vector3(0, 2.4, -3.0)
	add_child(ambience)
	score = Score.new()
	score.name = "Score"
	add_child(score)
	campaign_replay = not favour_assignment and Campaign.operation_completed(operation_id)
	var site_map: Dictionary = LevelMap.read(Operations.map_for(operation_id))
	boot_entries = LevelMap.boots(site_map)
	add_child(knives)
	knives.setup(site_map)
	intel = marker(intel_point, "PACKAGE" if favour_assignment else Operations.item_name(operation_id), Color(0.90, 0.30, 0.24) if operation_id in Operations.CONTRACTS or Jobs.is_job(operation_id) else Color(0.28, 0.85, 0.78), false)
	exit = marker(exit_point, "EXTRACTION", Color(0.93, 0.72, 0.31), true)
	exit.hide()
	var hud := CanvasLayer.new()
	hud.layer = 2
	# Red edges close in when the agent goes down; behind every label.
	failure_veil = ColorRect.new()
	failure_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	failure_veil.color = Color(0.32, 0.03, 0.03, 0.34)
	hud.add_child(failure_veil)
	failure_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	failure_veil.hide()
	add_child(hud)
	# First, so every written panel stays on top of the markers.
	overlay = FieldOverlay.new()
	overlay.set("player", player)
	hud.add_child(overlay)
	add_child(melee)
	melee.setup(player)
	side = SideObjectives.new()
	add_child(side)
	if Jobs.is_job(operation_id):
		var at: Vector3 = Jobs.offer(operation_id)["at"]
		side_entries = side_entries.filter(func(job): return LevelMap.vec(job["at"]).distance_to(at) > 1.0)
	side.call("setup", side_entries, hud)
	alarm = Alarm.new()
	alarm.name = "Alarm"
	add_child(alarm)
	var consoles := side_entries.filter(func(job): return job.get("effect", "") == "alarm_off")
	alarm.call("setup", alarm_entries, consoles[0] if not consoles.is_empty() else {}, hud)
	police = PoliceResponse.new()
	police.name = "Police"
	add_child(police)
	police.call("setup", self, player, hud)
	if preload("res://scripts/site_intel.gd").has(operation_id):
		place_tip_beacons()
	drops = preload("res://scripts/floor_drops.gd").new()
	drops.name = "Drops"
	add_child(drops)
	coffee = preload("res://scripts/coffee.gd").new()
	coffee.name = "Coffee"
	coffee.call("setup", self, player)
	add_child(coffee)
	insider = preload("res://scripts/insider.gd").new()
	insider.name = "Insider"
	insider.call("setup", self, player)
	add_child(insider)
	supplies = FirstAid.new()
	supplies.name = "Supplies"
	add_child(supplies)
	supplies.call("setup", supply_entries)
	doors = Doors.new()
	doors.name = "Doors"
	add_child(doors)
	doors.set("player", player)
	doors.call("setup", door_entries)
	windows = Windows.new()
	windows.name = "Windows"
	add_child(windows)
	# A side job on the same ground has no map of its own and no windows.
	if not favour_assignment:
		windows.setup(LevelMap.read(Operations.map_for(operation_id)).get("windows", []))
	# Once the level has lit itself.
	var lamp_watch := LampWatch.new()
	lamp_watch.name = "LampWatch"
	add_child(lamp_watch)
	lamp_watch.watch.call_deferred(get_parent())
	var trace_watch := TraceWatch.new()
	trace_watch.name = "TraceWatch"
	trace_watch.windows = windows
	trace_watch.doors = doors
	trace_watch.mission = self
	add_child(trace_watch)
	# Once the guards are on the site.
	bring_dog.call_deferred()
	var routines := GuardRoutines.new()
	routines.name = "Routines"
	routines.doors = doors
	add_child(routines)
	# The first time through the first job.
	if operation_id == Operations.COLLECTION and not favour_assignment and not campaign_replay:
		var coach := preload("res://scripts/coach.gd").new()
		coach.name = "Coach"
		coach.mission = self
		add_child(coach)
	objective = Label.new()
	objective.position = Vector2(24, 20)
	# Narrow enough to leave the top centre to the alarm and police notices.
	objective.size.x = 370
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	FieldHud.dress(objective, 16, FieldHud.ACCENT, true)
	hud.add_child(objective)
	security_label = Label.new()
	security_label.position = Vector2(24, 147)
	FieldHud.dress(security_label, 14, FieldHud.MUTED)
	security_label.text = "SECURITY | No full alert recorded"
	# Silence is the normal case; the line appears when it stops being true.
	security_label.hide()
	hud.add_child(security_label)
	objective.resized.connect(place_security_label)
	prompt = Label.new()
	hud.add_child(prompt)
	loot_panel = LootPanel.new()
	hud.add_child(loot_panel)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -280
	prompt.offset_right = 280
	# Clear of the exposure bar, which sits along the very bottom edge.
	prompt.offset_top = -124
	prompt.offset_bottom = -74
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	FieldHud.dress(prompt, 20, FieldHud.TEXT)
	prompt.add_theme_color_override("font_shadow_color", Color.BLACK)
	prompt.add_theme_constant_override("shadow_offset_x", 2)
	prompt.add_theme_constant_override("shadow_offset_y", 2)
	decision_label = Label.new()
	decision_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(decision_label)
	decision_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	decision_label.offset_left = -240
	decision_label.offset_right = 240
	decision_label.offset_top = -122
	decision_label.offset_bottom = 122
	decision_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	decision_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	decision_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	FieldHud.dress(decision_label, 20, FieldHud.TEXT, true)
	decision_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	decision_label.add_theme_constant_override("shadow_offset_x", 2)
	decision_label.add_theme_constant_override("shadow_offset_y", 2)
	decision_label.hide()
	report_label = Label.new()
	report_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(report_label)
	report_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	report_label.offset_left = -390
	report_label.offset_right = -24
	report_label.offset_top = 24
	report_label.offset_bottom = 160
	report_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	report_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	FieldHud.dress(report_label, 16, FieldHud.TEXT, true)
	report_label.hide()
	radio_label = Label.new()
	radio_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(radio_label)
	radio_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	radio_label.offset_left = -450
	radio_label.offset_right = -24
	radio_label.offset_top = 24
	radio_label.offset_bottom = 120
	radio_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Typography.typed(radio_label)
	radio_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	FieldHud.dress(radio_label, 14, FieldHud.ACCENT, true)
	radio_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	radio_label.add_theme_constant_override("shadow_offset_x", 2)
	radio_label.add_theme_constant_override("shadow_offset_y", 2)
	if favour_assignment:
		show_radio(Campaign.relay_recorded_route.to_upper() + " / Recover my package. " + Campaign.favour_assignment_condition())
	elif operation_id == Operations.NIGHT_VISIT:
		show_radio("AGENT / Somebody is in the flat. Bag first, then the fire escape.")
	elif operation_id == Operations.VILLA:
		show_radio("HANDLER / Varga's drive is in the study, behind the hall. His security chief carries the key, or work the lock. Your boat is at the jetty on the far side, so do not come back the way you went in.")
	elif operation_id == Operations.EMBASSY:
		show_radio("HANDLER / It is a reception: the front gate is open and the ground floor is for guests. Keep the gun away. The list is in the cipher room at the back. The security chief has the key; a guard's jacket or the garden window would do too.")
	elif operation_id == Operations.FEAST:
		show_radio("HANDLER / The whole town is in the square, so walk with it. Keep the gun away. The deeds are in the notary's safe at the back of the palazzo; his steward carries the key. A car waits in the lane behind.")
	elif operation_id == Operations.DOCKS:
		show_radio("HANDLER / The manifest is in the harbour master's office, in the admin block on the far side of the yard. The foreman carries the key; the records keyholder carries another. Or work the lock. Mind the cameras.")
	elif Operations.OPENERS.has(operation_id):
		show_radio(Operations.OPENER[operation_id]["radio"])
	elif Operations.is_quiet(operation_id):
		show_radio(Operations.quiet_of(operation_id)["radio"])
	elif Jobs.is_job(operation_id):
		show_radio(Jobs.offer(operation_id)["radio"])
	elif operation_id == Operations.CONTRACT:
		show_radio("AGENT / Ferrant. Pale suit, one bodyguard. He never stays anywhere long, and if he bolts it is for his car out front.")
	elif operation_id == Operations.CASINO:
		show_radio("HANDLER / The Corvo family keeps the real books in the counting room safe. Quiet in, quiet out.")
	elif operation_id == Operations.RELAY:
		relay_entry_route = Campaign.relay_route()
		var route := relay_entry_route
		var sender := "HANDLER" if route == "handler" else ("ROOK" if route == "rook" else "AGENT")
		show_radio(sender + " / Locate the relay drive and return to the entry point.")
	else:
		show_radio(Handler.deployment_message(operation_id == Operations.ARCHIVE, Campaign.intel_choice))
	build_guard_net(hud)
	build_operation_intro(hud)
	if Practice.active:
		loot_notice = "PRACTICE RUN  ·  nothing is kept"
		loot_notice_remaining = 6.0
	# One thing at a time: the title, then the handler. The job list starts folded.
	radio_label.hide()
	side.call("fold")
	build_incident_panel(hud)
	refresh_objective()
	# Back from the checkpoint: put things right once the whole level is in.
	if Checkpoint.resume and Checkpoint.has_for(get_parent()):
		keep_place(Checkpoint.kept)
		Shuffle.apply.call_deferred(self, int(Checkpoint.kept.get("run", 0)))
		restore_checkpoint.call_deferred()
	else:
		keep_place({})
		Checkpoint.clear()
		Shuffle.apply.call_deferred(self, Shuffle.draw())
	Checkpoint.resume = false

# Bottom left, clear of the health bar and narrower than the intro card's margin.
func build_guard_net(hud: CanvasLayer) -> void:
	net_label = Label.new()
	net_label.name = "GuardNet"
	net_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	net_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	FieldHud.dress(net_label, 14, FieldHud.TEXT)
	net_label.add_theme_stylebox_override("normal", FieldHud.surface(FieldHud.AMBER, 0.82))
	hud.add_child(net_label)
	net_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	net_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	net_label.offset_left = 24
	net_label.offset_right = 344
	net_label.offset_bottom = -92
	net_label.offset_top = -92
	if TouchControls.active:
		# The stick lives in that corner.
		net_label.offset_bottom = -340
		net_label.offset_top = -340
	net_label.hide()

func use_jammer() -> void:
	if not Campaign.owns_equipment("rf_jammer"):
		return
	if jam_used:
		show_radio("AGENT / The jammer is flat. One go a job.")
		return
	jam_used = true
	jam_left = JAM_SECONDS
	show_radio("AGENT / Jammer on. Their radios and phones are dead for a while.")
	player.call("play_cue", "squelch")

func jammed() -> bool:
	return jam_left > 0.0

# Where somebody is, as a direction finder would put it: from where he looks.
func bearing_to(spot: Vector3) -> String:
	var view := player.get_viewport().get_camera_3d()
	var offset := spot - player.global_position
	var local := (view.global_transform.basis if view != null else player.global_transform.basis).inverse() * offset
	var angle := rad_to_deg(atan2(local.x, -local.z))
	var side := "ahead" if absf(angle) <= 45.0 else ("behind you" if absf(angle) >= 135.0 else ("to your right" if angle > 0.0 else "to your left"))
	return "%d m %s" % [roundi(Vector2(offset.x, offset.z).length()), side]

func advance_guard_net(delta: float) -> void:
	if not bool(player.get("controls_enabled")):
		return
	jam_left = maxf(0.0, jam_left - delta)
	guard_net.advance(delta, get_parent())
	if jammed():
		net_label.text = "RF JAMMER · %d s\nTheir radios and phones are dead." % ceili(jam_left)
		net_label.show()
		net_heard = guard_net.exchanges_started
		return
	# Their private channel stays private unless the hideout has a scanner.
	if guard_net.text.is_empty() or not Hideout.hears_guard_net():
		net_label.hide()
		return
	var talker := guard_net.speaker_node()
	var heading := "INTERCEPT · GUARD NET" if talker == null else "INTERCEPT · " + bearing_to(talker.global_position)
	net_label.text = "%s\n%s / %s" % [heading, guard_net.speaker, guard_net.text]
	net_label.show()
	if guard_net.exchanges_started > net_heard:
		net_heard = guard_net.exchanges_started
		player.call("play_cue", "squelch")

func build_incident_panel(hud: CanvasLayer) -> void:
	incident_panel = Label.new()
	incident_panel.name = "IncidentReview"
	incident_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	incident_panel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	FieldHud.dress(incident_panel, 17, FieldHud.TEXT, true)
	incident_panel.add_theme_stylebox_override("normal", FieldHud.surface(FieldHud.CRITICAL, 0.97))
	hud.add_child(incident_panel)
	incident_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	incident_panel.offset_left = -360
	incident_panel.offset_right = 360
	incident_panel.offset_top = -230
	incident_panel.offset_bottom = 230
	incident_panel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	incident_panel.hide()

func toggle_incident_review() -> void:
	if stage != Stage.COMPLETE and stage != Stage.FAILED and stage != Stage.DEBRIEF:
		return
	if incident_panel.visible:
		incident_panel.hide()
		return
	incident_log.observe(elapsed_seconds, get_parent())
	incident_panel.text = incident_log.compose(Operations.title_for(operation_id), elapsed_seconds, stage == Stage.FAILED)
	incident_panel.show()

static func intro_heading(operation: String, is_favour: bool) -> String:
	return "RETURN FAVOUR" if is_favour else Operations.title_for(operation)

static func intro_context(operation: String, is_favour: bool, intel_choice: String, route: String, replay: bool) -> String:
	var context := "HOTEL / ARRIVAL"
	if is_favour:
		context = "CONTACT ASSIGNMENT / " + route.to_upper()
	elif operation == Operations.NIGHT_VISIT:
		context = "YOUR FLAT / 3 AM"
	elif Operations.OPENERS.has(operation):
		context = Operations.OPENER[operation]["context"]
	elif operation == Operations.VILLA:
		context = "SALT VILLA / COAST ROAD"
	elif operation == Operations.EMBASSY:
		context = "VARESIAN EMBASSY / RECEPTION NIGHT"
	elif operation == Operations.FEAST:
		context = "SAN AURELIO / THE SOUTH GATE"
	elif operation == Operations.DOCKS:
		context = "PIER NINE / SOUTH GATE"
	elif operation == Operations.CASINO:
		context = "GILDED LILY / SERVICE ENTRANCE"
	elif Operations.is_quiet(operation):
		context = Operations.quiet_of(operation)["context"]
	elif Jobs.is_job(operation):
		context = Jobs.offer(operation)["context"]
	elif operation == Operations.CONTRACT:
		context = "GILDED LILY / A PAID JOB"
	elif operation == Operations.ARCHIVE:
		context = "RESTRICTED ARCHIVE / " + ("SERVICE ACCESS" if intel_choice == "share" else "MAIN ACCESS")
	elif operation == Operations.RELAY:
		match route:
			"handler":
				context = "COMMUNICATIONS / WEST ACCESS"
			"rook":
				context = "COMMUNICATIONS / EAST ACCESS"
			_:
				context = "COMMUNICATIONS / SOUTH ACCESS"
	return context + (" / REPLAY" if replay and not is_favour else "")

func build_operation_intro(hud: CanvasLayer) -> void:
	intro_card = PanelContainer.new()
	intro_card.name = "OperationTitle"
	intro_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_card.add_theme_stylebox_override("panel", FieldHud.surface(FieldHud.ACCENT, 0.92))
	hud.add_child(intro_card)
	# Upper third: clear of the agent standing at screen centre, the health
	# bar and the controls hint in the corners.
	intro_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	intro_card.offset_left = -240
	intro_card.offset_right = 240
	intro_card.offset_top = 186
	intro_card.offset_bottom = 268
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 3)
	intro_card.add_child(lines)
	intro_title = Label.new()
	intro_title.text = intro_heading(operation_id, favour_assignment)
	intro_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	FieldHud.dress(intro_title, 29, FieldHud.TEXT)
	lines.add_child(intro_title)
	intro_subtitle = Label.new()
	var route := Campaign.relay_recorded_route if favour_assignment else relay_entry_route
	intro_subtitle.text = intro_context(operation_id, favour_assignment, Campaign.intel_choice, route, campaign_replay)
	intro_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	FieldHud.dress(intro_subtitle, 14, FieldHud.ACCENT)
	lines.add_child(intro_subtitle)
	intro_remaining = INTRO_DURATION

func hide_operation_intro() -> void:
	intro_remaining = 0.0
	if is_instance_valid(intro_card):
		intro_card.hide()
	if radio_remaining > 0.0:
		radio_label.show()

func advance_operation_intro(delta: float) -> void:
	if intro_remaining <= 0.0 or not is_instance_valid(intro_card):
		return
	intro_remaining = maxf(0.0, intro_remaining - maxf(delta, 0.0))
	if intro_remaining <= 0.0:
		hide_operation_intro()
	else:
		intro_card.modulate.a = minf(1.0, intro_remaining / INTRO_FADE)

# A tip-off marks every side job in the level, readable through walls.
func place_tip_beacons() -> void:
	for entry in side_entries:
		var beacon := marker(LevelMap.vec(entry["at"]) + Vector3(0, 0.3, 0), str(entry.get("label", "")), Color(0.55, 0.9, 0.6), false)
		for child in beacon.get_children():
			var label := child as Label3D
			if label != null:
				label.no_depth_test = true
				label.font_size = 28
				label.font = Typography.HEADING
				label.position.y = 0.6

func marker(at: Vector3, title: String, tint: Color, floor_marker: bool) -> Node3D:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var mesh := MeshInstance3D.new()
	var geometry := BoxMesh.new()
	geometry.size = Vector3(1.45, 0.035, 1.45) if floor_marker else Vector3(0.22, 0.06, 0.16)
	mesh.mesh = geometry
	mesh.position.y = -0.62 if floor_marker else 0.0
	var mat := Kinds.standard()
	mat.albedo_color = tint
	mat.emission_enabled = true
	mat.emission = tint
	mesh.material_override = mat
	root.add_child(mesh)
	var label := Label3D.new()
	label.text = title
	label.position.y = 0.45
	label.font_size = 38
	label.font = Typography.HEADING
	label.pixel_size = 0.004
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = tint
	root.add_child(label)
	return root

# The corner stacks downwards: the objective, the F1 reminder, then the alert line.
# The reminder is the agent's, so it is moved out of the way from here.
func place_security_label() -> void:
	var top := objective.position.y + objective.size.y + 6.0
	var agent := get_parent().get_node_or_null("Agent")
	var hud: CanvasLayer = agent.get("field_hud") if agent != null else null
	var hint: Label = hud.get_node_or_null("ControlsHint") if hud != null else null
	if hint != null and hint.visible:
		hint.position.y = top
		top += hint.get_combined_minimum_size().y + 4.0
	security_label.position.y = top

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if debrief_open():
		# Nothing underneath is chosen blind: put the screen away first.
		if event.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_I]:
			debrief_screen.hide()
		elif event.physical_keycode == KEY_R:
			return_to_safehouse()
		if event.physical_keycode != KEY_I:
			return
	if event.physical_keycode == KEY_N:
		GameSettings.save_siren_sound(not GameSettings.siren_sound)
		show_radio("SIRENS ON  ·  N to mute them" if GameSettings.siren_sound else "SIRENS MUTED  ·  N to hear them again")
		return
	if event.physical_keycode == KEY_I:
		toggle_incident_review()
		return
	# The review covers the debrief; no blind choices underneath it.
	if incident_panel.visible and event.physical_keycode != KEY_R:
		return
	if stage == Stage.DEBRIEF:
		if favour_assignment:
			match event.physical_keycode:
				KEY_1:
					resolve_favour_outcome("served")
				KEY_2:
					resolve_favour_outcome("diverted")
				KEY_3:
					resolve_favour_outcome("retained")
				KEY_R:
					return_to_safehouse()
			return
		if event.physical_keycode == KEY_1:
			resolve_intel(IntelDecision.SHARE)
		elif event.physical_keycode == KEY_2:
			resolve_intel(IntelDecision.RETAIN)
		return
	if stage == Stage.COMPLETE and not favour_assignment and Campaign.has_skill_point():
		var skill := ""
		match event.physical_keycode:
			KEY_3:
				skill = "resilience"
			KEY_4:
				skill = "infiltration"
			KEY_5:
				skill = "mobility"
		if not skill.is_empty():
			specialization_save_failed = not Campaign.choose_specialization(skill)
			refresh_objective()
			return
	if event.physical_keycode == KEY_V and stage == Stage.FAILED:
		show_debrief()
	elif event.physical_keycode == KEY_C and stage == Stage.FAILED and Checkpoint.has_for(get_parent()):
		resume_from_checkpoint()
	elif event.physical_keycode == KEY_T and stage == Stage.FAILED:
		retry_operation()
	elif event.physical_keycode == KEY_R and (stage == Stage.COMPLETE or stage == Stage.FAILED):
		return_to_safehouse()
	elif loot_body == null and pointer_captured() and event.physical_keycode in [KEY_1, KEY_2] and (stage == Stage.RECOVER or stage == Stage.EXTRACT):
		melee_requested = "garrote" if event.physical_keycode == KEY_1 else "knife"
	elif event.physical_keycode == KEY_E and pointer_captured():
		interact_requested = true
	elif event.physical_keycode == KEY_Y and pointer_captured() and (stage == Stage.RECOVER or stage == Stage.EXTRACT):
		use_jammer()
	elif event.physical_keycode == KEY_G and pointer_captured():
		search_requested = true
	elif loot_body != null and pointer_captured() and event.physical_keycode == KEY_T:
		loot_everything()
	elif loot_body != null and pointer_captured() and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
		loot_slot(event.physical_keycode - KEY_1)

# The keys that currently do something on the debrief, for touch screens.
func touch_choices() -> Array:
	if debrief_open():
		return [["Continue", KEY_SPACE], ["Safehouse", KEY_R]]
	if incident_panel.visible:
		return [["Close report", KEY_I], ["Safehouse", KEY_R]]
	var result: Array = []
	if stage == Stage.DEBRIEF:
		if favour_assignment:
			result = [["1 · Honour", KEY_1], ["2 · Divert", KEY_2], ["3 · Retain", KEY_3], ["Leave", KEY_R]]
		else:
			result = [["1 · Share file", KEY_1], ["2 · Retain file", KEY_2]]
	elif stage == Stage.COMPLETE or stage == Stage.FAILED:
		if stage == Stage.COMPLETE and not favour_assignment and Campaign.has_skill_point():
			result = [["3 · Resilience", KEY_3], ["4 · Infiltration", KEY_4], ["5 · Mobility", KEY_5]]
		if stage == Stage.FAILED:
			if Checkpoint.has_for(get_parent()):
				result.append(["Checkpoint", KEY_C])
			result.append(["Try again", KEY_T])
			result.append(["Route", KEY_V])
		result.append(["Safehouse", KEY_R])
	if not result.is_empty() and report_label.visible and report_label.text.contains("[I]"):
		result.append(["Enemy report", KEY_I])
	return result

func open_loot(body: Node3D, index: int) -> void:
	if player.get("field_inventory") != null:
		player.get("field_inventory").call("close")
	loot_body = body
	loot_index = index
	# Silent, but still nothing a bystander would take for minding your own business.
	player.call("act_openly")
	refresh_loot()

func close_loot() -> void:
	loot_body = null
	if is_instance_valid(loot_panel):
		loot_panel.hide()

func refresh_loot() -> void:
	if loot_body == null or not is_instance_valid(loot_panel):
		return
	var kind := str(loot_body.get("kind"))
	var weight := Inventory.carried_weight(BodyLoot.spare_rounds(player), BodyLoot.spare_lures(player))
	loot_panel.call("show_items", "SEARCHING  ·  %s" % ("HEAVY GUARD" if kind == "heavy" else "GUARD"), BodyLoot.items(loot_body, loot_index), str(player.get("combat").get("weapon_id")),
		"Carrying %.1f / %.1f kg" % [weight, Inventory.capacity()], weight, Inventory.capacity())

func loot_slot(shown: int) -> void:
	# The panel lists only what is left, so key N is the Nth row shown.
	var slot: int = int(loot_panel.call("slot_for", shown)) if is_instance_valid(loot_panel) else shown
	if slot < 0:
		return
	var note := BodyLoot.take(loot_body, loot_index, slot, player)
	if not note.is_empty():
		loot_notice = note
		loot_notice_remaining = 3.0
		player.call("act_openly")
	refresh_loot()

func loot_everything() -> void:
	var note := BodyLoot.take_all(loot_body, loot_index, player)
	if not note.is_empty():
		loot_notice = note
		loot_notice_remaining = 3.0
		player.call("act_openly")
	refresh_loot()

func return_to_safehouse() -> void:
	var result := SceneTransition.request("res://scenes/safehouse.tscn", return_failed)
	if result != OK:
		return_failed(result)

# A failed run changes nothing in the campaign, so the same job can start again.
func retry_path() -> String:
	var scene := get_tree().current_scene
	return scene.scene_file_path if is_instance_valid(scene) else ""

func retry_operation() -> void:
	var result := SceneTransition.request(retry_path(), return_failed)
	if result != OK:
		return_failed(result)

func return_failed(_result: int) -> void:
	prompt.text = "Unable to leave the operation. Press R to return to the safehouse."

var ticks_run := 0

# The navigation grid takes most of a second on a big site: it is built as the
# level opens, not on the first shot. The second tick, when physics has every wall.
func warm_navigation() -> void:
	if ticks_run >= 2:
		return
	ticks_run += 1
	if ticks_run == 2:
		NavGrid.for_level(get_parent())

func _physics_process(delta: float) -> void:
	warm_navigation()
	advance_score(delta)
	if stage == Stage.COMPLETE or stage == Stage.FAILED or stage == Stage.DEBRIEF:
		interact_requested = false
		return
	elapsed_seconds += delta
	advance_autosave(delta)
	advance_loss(delta)
	incident_log.observe(elapsed_seconds, get_parent())
	trace.advance(delta, get_parent(), player)
	if stage != Stage.RECOVER or alert_announced or bool(player.get("aiming")) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or interact_requested:
		hide_operation_intro()
	else:
		advance_operation_intro(delta)
	advance_radio(delta)
	advance_guard_net(delta)
	if stage in [Stage.RECOVER, Stage.EXTRACT] and int(player.get("health")) > 0:
		advance_calm(delta)
	if stage in [Stage.RECOVER, Stage.EXTRACT] and bool(player.get("controls_enabled")):
		radio_checks.advance(delta, self)
		advance_hold_up(delta, aimed_man())
	refresh_overlay()
	var opening := advance_counter(delta)
	melee.advance(delta)
	var mark := takedown_target() if not melee.busy() and not drag.active() else null
	if melee.busy():
		interact_requested = false
		search_requested = false
	if is_instance_valid(mark) and mark.get("surrendered") != true and not melee_requested.is_empty() and pointer_captured():
		if finishers().has(melee_requested):
			if melee_requested == "garrote":
				melee.strangle(mark)
			else:
				melee.stab(mark)
			mark = null
	melee_requested = ""
	if is_instance_valid(mark) and interact_requested and pointer_captured():
		perform_takedown(mark)
		mark = null
		interact_requested = false
	if is_instance_valid(mark) and search_requested and pointer_captured() and lift_keys(mark):
		search_requested = false
	# A downed guard can be dragged out of sight; E picks one up and puts it down.
	if drag.active():
		var motion := Vector3(player.velocity.x, 0, player.velocity.z)
		var toward_agent: Vector3 = player.global_position - drag.carried.global_position
		toward_agent.y = 0.0
		# Standing still, the body stays where it lies instead of swinging round.
		drag.follow(player, motion if motion.length() > 0.2 else toward_agent, delta)
	drag.advance(delta)
	player.set("dragging", drag.active())
	player.set("haul_at", drag.carried.global_position if drag.active() else Vector3.INF)
	var body_target := drag.target(player.global_position, security_roster() + contract_targets()) if not drag.active() else null
	var roster := security_roster()
	var loot_target: Node3D = BodyLoot.target(player.global_position, roster) if not drag.active() and loot_body == null else null
	loot_notice_remaining = maxf(0.0, loot_notice_remaining - delta)
	# With nobody to search, G is a boot for a door.
	var kick := search_requested and pointer_captured() and loot_body == null and loot_target == null
	if search_requested:
		search_requested = false
		if loot_body != null:
			close_loot()
		elif loot_target != null and pointer_captured():
			open_loot(loot_target, roster.find(loot_target))
	if loot_body != null:
		# Only the agent ends a search (G or Esc), walking off the body or picking
		# one up. Being seen or shot never closes it: that is the player's call.
		var gap: Vector3 = loot_body.global_position - player.global_position
		gap.y = 0.0
		if not is_instance_valid(loot_body) or gap.length() > BodyLoot.REACH + 0.9 or drag.active():
			close_loot()
		loot_target = null
	follow_contract()
	var target := intel_point if stage == Stage.RECOVER else exit_point
	# Nothing to pick up on a contract: the man has to be put down.
	var reachable := can_reach(target) and not (stage == Stage.RECOVER and contract_target() != null)
	prompt.text = ""
	# A thing on the floor that is nearer than the body gets E first.
	if body_target != null and not drag.active():
		var lying: int = drops.call("nearest", player.global_position)
		if lying >= 0 and (drops.get("things")[lying]["at"] as Vector3).distance_to(player.global_position) < body_target.global_position.distance_to(player.global_position):
			body_target = null
	# A call waiting for him takes E before anything on the floor.
	if not is_instance_valid(mark) and interact_requested and pointer_captured() and radio_checks.answer(self):
		interact_requested = false
	var cupboard := drag.stash_near(player.global_position, stash_entries) if drag.active() else Vector3.INF
	var boot := drag.stash_near(player.global_position, boot_entries) if drag.active() and cupboard == Vector3.INF else Vector3.INF
	# A man wanted alive goes in the van at the way out and nowhere else.
	if drag.active() and drag.carried == contract_target() and Jobs.kind_of(operation_id) == "kidnap":
		cupboard = Vector3.INF
		boot = exit_point if can_reach(exit_point) else Vector3.INF
	# Hauling him up to a shut door, E is for the door: he keeps hold and goes through.
	var at_shut_door := drag.active() and cupboard == Vector3.INF and boot == Vector3.INF and bool(doors.call("opens_for", player.global_position))
	if not is_instance_valid(mark) and interact_requested and pointer_captured() and (drag.active() or body_target != null) and not at_shut_door:
		if drag.active():
			if cupboard != Vector3.INF or boot != Vector3.INF:
				drag.stash(drag.carried)
				player.call("play_cue", "takedown")
			else:
				drag.release()
			player.set("dragging", false)
		else:
			drag.grab(body_target)
		interact_requested = false
		reachable = false
		body_target = null
	if melee.busy():
		prompt.text = "Hold him..."
		reachable = false
	elif is_instance_valid(mark):
		# A guard within arm's reach comes before anything on the desk.
		var verb := "[E] Question him" if mark.get("surrendered") == true and mark.get("questioned") != true else "[E] Knock out"
		# Nobody who has given up is finished off.
		if mark.get("surrendered") != true:
			var tools := finishers()
			verb += ("  ·  [1] Garrote" if tools.has("garrote") else "") + ("  ·  [2] Knife" if tools.has("knife") else "")
		prompt.text = verb + ("  ·  [G] Lift his key" if can_lift(mark) else "")
		interact_requested = false
		reachable = false
	elif radio_checks.answerable():
		prompt.text = "[E] Answer the radio for him  ·  %d s" % ceili(radio_checks.left)
		interact_requested = false
		reachable = false
	elif drag.active():
		prompt.text = "[E] Stash body" if cupboard != Vector3.INF else (("[E] Load him into the van" if drag.carried == contract_target() else "[E] Load body into the back") if boot != Vector3.INF else "[E] Drop body")
		if not at_shut_door:
			interact_requested = false
		reachable = false
	elif body_target != null and not reachable:
		prompt.text = "[E] Drag body" + ("   [G] Search body" if loot_target != null else "")
		interact_requested = false
	elif is_instance_valid(held_man) and held_for > 0.0:
		prompt.text = "Keep the gun on him..."
	elif reachable:
		prompt.text = ("[E] Recover package" if favour_assignment else Operations.recover_prompt(operation_id)) if stage == Stage.RECOVER else "[E] Extract"
	if prompt.text.is_empty() and loot_notice_remaining > 0.0:
		prompt.text = loot_notice
	elif loot_target != null and not reachable and body_target == null:
		prompt.text = "[G] Search body"
	var fighting := under_fire()
	if fighting and not bool(side.get("fighting")):
		player.call("close_help")
	side.call("set_fighting", fighting)
	var asked := interact_requested and pointer_captured()
	if not is_instance_valid(mark) and (drag.active() or body_target != null) and int(side.get("active")) < 0:
		# His hands are spoken for, or about to be: nothing else may claim E.
		if at_shut_door:
			prompt.text = doors.call("offer", player, asked, false, delta)
	elif not is_instance_valid(mark) and not reachable:
		var rigs := get_parent().get_node_or_null("Accidents")
		var offer: String = rigs.call("offer", asked) if rigs != null else ""
		if offer.is_empty() and not door_before_task():
			offer = side.call("advance", delta, player, asked)
		if not offer.is_empty():
			prompt.text = offer
		else:
			var left: String = drops.call("offer", player, asked)
			if left.is_empty():
				left = knives.offer(player, asked, finishers().has("knife"))
			if left.is_empty():
				left = coffee.call("offer", asked)
			if left.is_empty():
				left = insider.call("offer", asked)
			var rail := get_parent().get_node_or_null("Wardrobe")
			if left.is_empty() and rail != null:
				left = rail.call("offer", player, asked)
			var aid: String = supplies.call("offer", player, asked) if left.is_empty() else ""
			if not left.is_empty():
				prompt.text = left
			elif not aid.is_empty():
				prompt.text = aid
			else:
				var held := Input.is_physical_key_pressed(KEY_E) and pointer_captured()
				var at_window := windows.offer(player, asked, held, delta)
				var at_door: String = at_window if not at_window.is_empty() else doors.call("offer", player, asked, held, delta, kick)
				if not at_door.is_empty():
					prompt.text = at_door
				else:
					# Nothing else in reach: E may be the camera.
					var camera := get_parent().get_node_or_null("Surveillance")
					if camera != null:
						prompt.text = camera.call("offer", asked)
					# Nothing at all to do here: he may see to himself.
					var own: String = supplies.call("patch", player, asked, delta)
					if not own.is_empty():
						prompt.text = own
	# A wire or a wheel is not picked up: E is held on the spot until it is done.
	if reachable and stage == Stage.RECOVER and Operations.is_quiet(operation_id):
		var holding := Input.is_physical_key_pressed(KEY_E) and pointer_captured()
		interact_requested = work_quietly(delta, holding)
		var share := roundi(100.0 * work_done / float(Operations.quiet_of(operation_id)["seconds"]))
		prompt.text = "%s… %d%%" % [Operations.quiet_of(operation_id)["working"], share] if holding else Operations.recover_prompt(operation_id)
	if interact_requested and reachable and pointer_captured():
		player.call("play_cue", "objective")
		if stage == Stage.RECOVER:
			stage = Stage.EXTRACT
			trace.mark_objective(player.global_position)
			show_radio(Operations.OPENER[operation_id]["taken"] if Operations.OPENERS.has(operation_id) else Operations.quiet_of(operation_id)["done"] if Operations.is_quiet(operation_id) else "AGENT / Bag's mine. Fire escape." if operation_id == Operations.NIGHT_VISIT else "AGENT / Package secured. Return to extraction." if favour_assignment else ("AGENT / I have the list. Out through the garden." if operation_id == Operations.EMBASSY else "AGENT / Deeds in my coat. Out the back." if operation_id == Operations.FEAST else "AGENT / Drive is mine. Now the boat." if operation_id == Operations.VILLA else "AGENT / Manifest secured. Back to the gate." if operation_id == Operations.DOCKS else "AGENT / Books secured. Out the way we came." if operation_id == Operations.CASINO else ("AGENT / Relay drive secured. Return to extraction." if operation_id == Operations.RELAY else Handler.recovered_message(operation_id == Operations.ARCHIVE, Campaign.intel_choice))))
			intel.hide()
			exit.show()
			save_checkpoint()
		else:
			incident_log.observe(elapsed_seconds, get_parent())
			trace.clock = 0.0
			trace.advance(0.0, get_parent(), player)
			final_field_report = measure_field_report()
			# Getting out is what makes the loot yours.
			var combat: Node = player.get("combat")
			combat.call("stow_to_default")
			if player.get("blade_found") == true and not Campaign.owns_equipment("knife"):
				Inventory.blade = true
			Inventory.commit(BodyLoot.spare_default(player), BodyLoot.spare_lures(player), combat.get("shelved"), combat.get("fired_by_grade"))
			# Whatever the cameras kept of the agent goes out into the world with them.
			if not campaign_replay and not favour_assignment and operation_id != Operations.NIGHT_VISIT:
				Footage.file(operation_id, footage.size())
			if Practice.active:
				stage = Stage.COMPLETE
			elif favour_assignment:
				favour_condition_met = Campaign.favour_assignment_qualifies(final_field_report)
				stage = Stage.DEBRIEF if favour_condition_met else Stage.COMPLETE
			elif operation_id == Operations.NIGHT_VISIT:
				# Whoever came for the agent is dealt with, and what they had on tape goes with them.
				record_failed = not Footage.clear()
				stage = Stage.COMPLETE
			elif Jobs.is_job(operation_id):
				record_failed = not Campaign.record_job(final_field_report, operation_id, accident_bonus())
				stage = Stage.COMPLETE
			elif Operations.OPENERS.has(operation_id):
				record_failed = not Campaign.record_opener(final_field_report, operation_id)
				stage = Stage.COMPLETE
			elif operation_id in Operations.CONTRACTS:
				record_failed = not Campaign.record_contract(final_field_report, operation_id)
				stage = Stage.COMPLETE
			elif operation_id == Operations.EMBASSY:
				record_failed = not Campaign.record_embassy(final_field_report)
				stage = Stage.COMPLETE
			elif operation_id == Operations.FEAST:
				record_failed = not Campaign.record_feast(final_field_report)
				stage = Stage.COMPLETE
			elif operation_id == Operations.VILLA:
				record_failed = not Campaign.record_villa(final_field_report)
				stage = Stage.COMPLETE
			elif operation_id == Operations.DOCKS:
				record_failed = not Campaign.record_docks(final_field_report)
				stage = Stage.COMPLETE
			elif operation_id == Operations.CASINO:
				record_failed = not Campaign.record_casino(final_field_report)
				stage = Stage.COMPLETE
			elif operation_id == Operations.RELAY:
				record_failed = not Campaign.record_relay(final_field_report, relay_entry_route)
				stage = Stage.COMPLETE
			elif operation_id == Operations.ARCHIVE:
				record_failed = not Campaign.record_archive(final_field_report)
				stage = Stage.COMPLETE
			else:
				stage = Stage.DEBRIEF
			if not Practice.active and not record_failed and not favour_assignment and operation_id != Operations.NIGHT_VISIT:
				lesson = Progress.award(operation_id, final_field_report, accident_bonus() > 1.0, side.call("done_labels"))
				if not final_field_report.is_empty():
					challenges = Challenges.award(operation_id, {"seconds": int(elapsed_seconds), "guard_down": final_field_report.get("guard_down", true),
						"extras_done": side.call("done_count"), "extras_total": side.jobs.size(), "accident": accident_bonus() > 1.0})
					lesson["xp"] = int(lesson["xp"]) + int(challenges["xp"])
					lesson["level"] = Progress.level()
			if not final_field_report.is_empty():
				var seen_times: int = trace.seen.filter(func(mark): return mark["kind"] == "spotted").size()
				var points := maxi(0, FieldRecords.score(final_field_report, seen_times, Challenges.par(operation_id), side.call("done_count"), side.jobs.size()) - 1000 * guards_killed())
				score_card = {"points": points, "before": -1}
				# A favour, the first night and a one-off contract have no run to beat.
				if not Practice.active and not favour_assignment and operation_id != Operations.NIGHT_VISIT and not Jobs.is_job(operation_id):
					FieldRecords.keep(operation_id, job_rating(), side.call("done_count"), side.jobs.size())
					score_card["before"] = FieldRecords.keep_score(operation_id, points, int(elapsed_seconds))
			settle_reputation(true)
			if stage == Stage.COMPLETE:
				Session.at_safehouse()
			side.checklist.hide()
			player.set("controls_enabled", false)
			exit.hide()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		refresh_objective()
		if stage == Stage.EXTRACT:
			prompt.text = ""
	# A swing on its way comes before anything else on the line.
	if is_instance_valid(opening) and stage in [Stage.RECOVER, Stage.EXTRACT]:
		prompt.text = "[E] Counter!"
	interact_requested = false

# Once per job: how loud it got, and what that costs out of the fee.
func settle_reputation(paid: bool) -> void:
	if not reputation_change.is_empty():
		return
	var dead := 0
	for person in get_tree().get_nodes_in_group("civilians"):
		if is_ancestor_of(person) and int(person.get("health")) <= 0 and not person.is_in_group("targets"):
			dead += 1
	var fee := 0
	if paid and not Practice.active and not record_failed and not campaign_replay and not favour_assignment and not final_field_report.is_empty():
		fee = Campaign.reward_for_completion(true, final_field_report, Operations.pay_scale(operation_id) * Operations.noise_factor(operation_id, final_field_report) * accident_bonus() * (Progress.pay_factor() if Jobs.is_job(operation_id) else 1.0) * Jobs.terms_factor(operation_id, final_field_report))
	var response: int = police.call("reached") if is_instance_valid(police) else 0
	reputation_change = Reputation.settle(response, dead, bool(security_summary()["alerted"]), fee, unarmed_shot(), guards_killed(), massacre(), face_witnesses(), guard_witnesses())

func face_witnesses() -> int:
	return get_tree().get_nodes_in_group("civilians").filter(func(member: Node) -> bool: return get_parent().is_ancestor_of(member) and bool(member.call("can_describe"))).size()

# Security who saw his bare face and are still able to talk about it.
func guard_witnesses() -> int:
	return security_roster().filter(func(member: Node) -> bool: return member.get("saw_face") == true and not bool(member.call("killed"))).size()

# The site's own security he killed; officers who came for him are another matter.
func guards_killed() -> int:
	return security_roster().filter(func(member: Node) -> bool: return not member.has_meta("reinforcement") and bool(member.call("killed"))).size()

func massacre() -> bool:
	var count := int(security_summary()["count"])
	return count >= 2 and guards_killed() >= count

# The rating a report earns, less what the bodies take off it.
func job_rating() -> int:
	var earned := FieldRecords.rating(final_field_report)
	if guards_killed() > 0:
		earned = mini(earned, 0 if massacre() else 1)
	return earned

func rating_hint(earned: int) -> String:
	if guards_killed() > 0:
		return "a butcher's job" if massacre() else "bodies left behind"
	return FieldRecords.HINTS[earned]

# Guards with no gun who were killed for it, by shot, blade or wire. A man
# knocked out is only out cold, and an accident is nobody's doing.
func unarmed_shot() -> int:
	var count := 0
	for member in security_roster():
		if member.get("baton") == true and bool(member.call("killed")):
			count += 1
	return count

func resolve_favour_outcome(outcome: String) -> void:
	if not favour_assignment or stage != Stage.DEBRIEF or not favour_condition_met:
		return
	record_failed = not Campaign.complete_favour_assignment(final_field_report, outcome)
	if not record_failed:
		stage = Stage.COMPLETE
	refresh_objective()

func resolve_intel(choice: IntelDecision) -> void:
	if stage != Stage.DEBRIEF or intel_decision != IntelDecision.UNDECIDED:
		return
	var key := ""
	if choice == IntelDecision.SHARE:
		key = "share"
	elif choice == IntelDecision.RETAIN:
		key = "retain"
	else:
		return
	if not campaign_replay and not Campaign.record_intel(key, final_field_report):
		record_failed = true
	intel_decision = choice
	stage = Stage.COMPLETE
	Session.at_safehouse()
	refresh_objective()

func save_checkpoint() -> void:
	Checkpoint.take(self)
	if not Checkpoint.kept.is_empty():
		keep_place(Checkpoint.kept)
		loot_notice = "Checkpoint saved"
		loot_notice_remaining = 3.0

func restore_checkpoint() -> void:
	Checkpoint.apply(self)
	var still_open := bool(Checkpoint.kept.get("open", false))
	if still_open:
		# Picked up mid job: there is nothing to go back to if he dies now.
		Checkpoint.clear()
	else:
		stage = Stage.EXTRACT
		intel.hide()
		exit.show()
	hide_operation_intro()
	refresh_objective()
	loot_notice = "Back where you were" if still_open else "Back at the checkpoint"
	loot_notice_remaining = 3.0

# What a reload would come back to. Practice runs are thrown away anyway.
func keep_place(snapshot: Dictionary) -> void:
	if not Practice.active:
		Session.keep_mission(get_parent().scene_file_path, Campaign.selected_operation, Campaign.selected_relay_route, snapshot)

# Every few seconds while nobody is after him: a reload is not a way out of a fight.
const AUTOSAVE_SECONDS := 5.0
var autosave_in := AUTOSAVE_SECONDS

func advance_autosave(delta: float) -> void:
	autosave_in -= delta
	if autosave_in > 0.0:
		return
	autosave_in = AUTOSAVE_SECONDS
	if stage in [Stage.RECOVER, Stage.EXTRACT] and int(player.get("health")) > 0 and not hunted():
		var taken := Checkpoint.snapshot(self)
		if not taken.is_empty():
			keep_place(taken)

func resume_from_checkpoint() -> void:
	Checkpoint.resume = true
	var result := SceneTransition.request(retry_path(), return_failed)
	if result != OK:
		Checkpoint.resume = false
		return_failed(result)

func agent_incapacitated() -> void:
	if stage == Stage.COMPLETE or stage == Stage.FAILED or stage == Stage.DEBRIEF:
		return
	stage = Stage.FAILED
	settle_reputation(false)
	# Reloading now is the same as choosing from the failure screen.
	keep_place(Checkpoint.kept if Checkpoint.has_for(get_parent()) else {})
	player.call("play_cue", "failure")
	interact_requested = false
	player.set("controls_enabled", false)
	side.checklist.hide()
	intel.hide()
	exit.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh_objective()

# Headless runs have no pointer to capture; the flow regression sets the override.
var assume_pointer_captured := false

func pointer_captured() -> bool:
	return assume_pointer_captured or TouchControls.engaged()

# A side task beside a shut door used to take the prompt, and the door could
# not be opened or picked from there.
func door_before_task() -> bool:
	if int(side.get("active")) >= 0:
		return false
	var job: int = side.call("reachable", player)
	return job >= 0 and bool(doors.call("nearer_than", player.global_position, side.get("jobs")[job]["at"]))

func can_reach(target: Vector3) -> bool:
	var origin := player.global_position + Vector3(0, float(player.call("eye_height")), 0)
	if origin.distance_to(target) > REACH:
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func refresh_objective() -> void:
	compose_objective()
	# Heading on one line, instruction under it.
	objective.text = objective.text.replace(" | ", "\n")
	if stage == Stage.COMPLETE and not debrief_shown:
		show_debrief()

# Once per job, over the written report: Space puts it away.
func show_debrief() -> void:
	debrief_shown = true
	if debrief_screen == null:
		debrief_screen = DebriefScreen.new()
		debrief_screen.name = "DebriefScreen"
		add_child(debrief_screen)
	debrief_screen.call("open", get_parent(), debrief_facts())

func debrief_open() -> bool:
	return debrief_screen != null and debrief_screen.visible

func debrief_facts() -> Dictionary:
	var combat: Node = player.get("combat")
	var shots := int(combat.get("shots_fired"))
	var security := security_summary()
	var stats: Array = [["TIME", DebriefScreen.clock(int(elapsed_seconds))]]
	stats.append(["SHOTS", "0" if shots == 0 else "%d  ·  %d%% on target" % [shots, roundi(100.0 * float(combat.get("target_hits")) / float(shots))]])
	stats.append(["DAMAGE TAKEN", str(maxi(0, int(player.get("maximum_health")) - int(player.get("health"))))])
	stats.append(["GUARDS DOWN", "%d of %d" % [security["down"], security["count"]]])
	if not side.jobs.is_empty():
		stats.append(["OPTIONAL", "%d of %d" % [side.call("done_count"), side.jobs.size()]])
	stats.append(["TIMES SEEN", str(trace.seen.filter(func(mark): return mark["kind"] == "spotted").size())])
	for result in challenges.get("results", []):
		var word := "—"
		if result["met"]:
			word = "+%d XP" % Challenges.XP if result["new"] else "done before"
		stats.append([result["name"], word])
	var bodies: Array = []
	for member in security_roster() + contract_targets():
		# A man put away in a cupboard is nowhere to be marked.
		if int(member.get("health")) <= 0 and member.get("stashed") != true:
			bodies.append(MissionTrace.flat((member as Node3D).global_position))
	var failed := stage == Stage.FAILED
	var rating := -1 if failed or final_field_report.is_empty() else job_rating()
	return {"failed": failure_reason if failed else "",
		"title": "RETURN FAVOUR" if favour_assignment else Operations.title_for(operation_id), "rating": rating, "hint": "" if rating < 0 else rating_hint(rating),
		"score": {} if failed else score_card,
		"stats": stats, "path": trace.path, "seen": trace.seen, "taken": trace.taken,
		"exit": MissionTrace.flat(exit_point), "bodies": bodies}

const FAILURE_TINT := Color(1.0, 0.46, 0.40)

func compose_objective() -> void:
	# A failed run reads as one: red heading and text, calm teal otherwise.
	var failed := stage == Stage.FAILED
	objective.add_theme_color_override("font_color", FAILURE_TINT if failed else FieldHud.ACCENT)
	decision_label.add_theme_color_override("font_color", FAILURE_TINT if failed else FieldHud.TEXT)
	if stage == Stage.DEBRIEF or stage == Stage.COMPLETE or stage == Stage.FAILED:
		hide_operation_intro()
		clear_radio()
		net_label.hide()
		security_label.hide()
		refresh_report()
	match stage:
		Stage.RECOVER:
			objective.text = ("RETURN FAVOUR | Recover the package. " + Campaign.favour_assignment_condition()) if favour_assignment else Operations.recover_objective(operation_id)
		Stage.EXTRACT:
			objective.text = "PACKAGE SECURED | Return to extraction" if favour_assignment else Operations.secured_objective(operation_id)
		Stage.DEBRIEF:
			if favour_assignment:
				objective.text = "PACKAGE EXTRACTED | Conflicting loyalties"
				prompt.text = "Choose permanently · R to leave without saving"
				decision_label.text = "%s offers to buy the package. Your sponsor expects delivery.\n\n[1] Honour agreement — settle debt\n[2] Divert to %s — +%d credits, sponsor -2, rival +1\n[3] Retain package — +1 leverage, sponsor -1" % [Campaign.favour_rival_name(), Campaign.favour_rival_name(), Campaign.FAVOUR_DIVERSION_REWARD]
				if record_failed:
					decision_label.text += "\nSave failed — retry a decision or leave."
				decision_label.show()
				return
			objective.text = "EXTRACTION COMPLETE | Incoming secure transmission"
			prompt.text = "Choose who controls the information"
			decision_label.text = "HANDLER: We need the full file. Can I count on you?\n\n[1] Share the file — earn trust\n[2] Retain the file — gain leverage, lose trust"
			if campaign_replay:
				decision_label.text += "\nReplay — campaign decision will not change"
			decision_label.show()
		Stage.COMPLETE:
			if favour_assignment:
				objective.text = "RETURN FAVOUR | Extraction complete"
				decision_label.text = "Conditions not met. Debt remains outstanding."
				if favour_condition_met:
					decision_label.text = Campaign.favour_outcome_summary()
				decision_label.show()
				prompt.text = "Press R to return to safehouse"
				return
			objective.text = Operations.complete_objective(operation_id)
			if Jobs.is_job(operation_id) and accident_bonus() > 1.0:
				objective.text = "JOB COMPLETE | Nobody will ever ask (+50%)"
			if record_failed:
				decision_label.text = "Operation complete locally — campaign save unavailable"
			else:
				decision_label.text = "CAMPAIGN | HANDLER TRUST  %+d   |   LEVERAGE  %+d" % [Campaign.handler_trust(), Campaign.independent_leverage()]
				if campaign_replay:
					decision_label.text += "\nReplay — original campaign record preserved"
				if Operations.OPENERS.has(operation_id) and not final_field_report.is_empty():
					var verdict: String = "loud" if bool(final_field_report["alerted"]) else "clean"
					decision_label.text = Operations.OPENER[operation_id][verdict]
			if not lesson.is_empty():
				var extra := " (%d from extras)" % lesson["extra"] if int(lesson["extra"]) > 0 else ""
				decision_label.text += "\n\n+%d XP%s  ·  %s%s" % [lesson["xp"], extra, "LEVEL UP  ·  " if int(lesson["level"]) > int(lesson["before"]) else "", Progress.summary()]
			if Campaign.has_skill_point():
				decision_label.text += "\n\n1 skill point — choose your specialization:\n[3] Resilience (+20 health)  [4] Infiltration (faster crouch)\n[5] Mobility (faster sprint)"
				if specialization_save_failed:
					decision_label.text += "\nSave failed — try the selection again"
			elif not Campaign.specialization.is_empty():
				decision_label.text += "\nSpecialization: " + Campaign.specialization.capitalize() + " (active next deployment)"
			decision_label.show()
			prompt.text = "Mission complete — press R to return to safehouse"
		Stage.FAILED:
			objective.text = "OPERATION FAILED | " + failure_reason
			failure_veil.show()
			var choices := "[C] From the checkpoint      [T] Start over\n[V] See the route      [R] Return to safehouse" if Checkpoint.has_for(get_parent()) else "[T] Try again      [V] See the route      [R] Return to safehouse"
			# A touch screen has buttons for these, under the words.
			decision_label.text = "COMPROMISED" if TouchControls.active else "COMPROMISED\n\n" + choices
			decision_label.show()
			prompt.text = ""
			stage_failure()

# Seconds he is left to be seen falling before the words come up.
const FAILURE_PAUSE := 1.4

# Low on the screen and late, so the fall is what is watched.
func stage_failure() -> void:
	overlay.hide()
	var awareness := get_parent().get_node_or_null("Agent/HUD/Awareness")
	if awareness == null:
		awareness = get_parent().find_child("Awareness", true, false)
	if awareness != null:
		awareness.hide()
	radio_label.hide()
	for banner in [alarm.get("banner") if is_instance_valid(alarm) else null, police.get("banner") if is_instance_valid(police) else null]:
		if banner != null:
			banner.hide()
	if decision_label.offset_top > 0.0:
		return
	decision_label.offset_left = -280
	decision_label.offset_right = 280
	decision_label.offset_top = 120
	decision_label.offset_bottom = 250
	decision_label.add_theme_font_size_override("font_size", 26)
	Typography.title(decision_label, 26)
	decision_label.modulate.a = 0.0
	failure_veil.color.a = 0.22
	failure_veil.modulate.a = 0.0
	var fade := create_tween().set_parallel(true)
	fade.tween_property(failure_veil, "modulate:a", 1.0, 0.8)
	fade.tween_property(decision_label, "modulate:a", 1.0, 0.5).set_delay(FAILURE_PAUSE)

# Somebody is shooting at the agent or hunting them after an alert.
func under_fire() -> bool:
	var reading: Dictionary = AwarenessHud.worst(security_roster())
	var state := int(reading["state"])
	return state == AwarenessHud.Guard.GuardState.ALERT or state == AwarenessHud.Guard.GuardState.COVER or (state == AwarenessHud.Guard.GuardState.SEARCH and bool(reading["hunting"]))

# The music follows the most aware man on site, and the klaxon.
func advance_score(delta: float) -> void:
	if stage == Stage.COMPLETE or stage == Stage.FAILED or stage == Stage.DEBRIEF:
		score.held = 0.0
		score.advance(delta, 0.0, false, false)
		return
	var reading: Dictionary = AwarenessHud.worst(security_roster())
	var state := int(reading["state"])
	var fighting := state == AwarenessHud.Guard.GuardState.ALERT or state == AwarenessHud.Guard.GuardState.COVER or bool(alarm.get("ringing"))
	score.advance(delta, float(reading["level"]), bool(reading["hunting"]), fighting)

# The baton man whose swing can be caught right now.
func counter_target() -> Node3D:
	for member in security_roster():
		if member.has_method("counterable") and bool(member.call("counterable")):
			return member as Node3D
	return null

# E on a swing on its way puts the man down. Returns whoever is still on offer.
func advance_counter(delta: float) -> Node3D:
	counter_wait = maxf(0.0, counter_wait - delta)
	var man := counter_target() if counter_wait <= 0.0 and not drag.active() else null
	if not interact_requested or not pointer_captured():
		return man
	if man != null and bool(man.call("countered", player.global_position)):
		interact_requested = false
		counter_wait = COUNTER_BUSY
		player.call("catch_swing", man.global_position)
		return null
	for member in security_roster():
		if member.get("baton") == true and int(member.get("health")) > 0 and member.get("state") == AwarenessHud.Guard.GuardState.ALERT and player.global_position.distance_to((member as Node3D).global_position) <= FUMBLE_RANGE:
			counter_wait = maxf(counter_wait, COUNTER_FUMBLE)
	return man

# The guard the agent could drop from where they stand, if any.
func takedown_target() -> Node3D:
	var origin := player.global_position + Vector3(0, float(player.call("eye_height")), 0)
	for member in security_roster() + contract_targets():
		if not member.has_method("open_to_takedown") or not bool(member.call("open_to_takedown", player.global_position)):
			continue
		# Not through a wall or a door frame.
		var query := PhysicsRayQueryParameters3D.create(origin, (member as Node3D).global_position + Vector3(0, 1.0, 0))
		query.exclude = [player.get_rid()]
		if get_world_3d().direct_space_state.intersect_ray(query).get("collider") == member:
			return member as Node3D
	return null

# The man under the sights, near enough to be told to drop it.
func aimed_man() -> Node3D:
	if not bool(player.get("aiming")):
		return null
	var combat: Node = player.get("combat")
	if str(combat.get("weapon_id")) == "unarmed":
		return null
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var middle := get_viewport().get_visible_rect().size * 0.5
	var from := camera.project_ray_origin(middle)
	var query := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(middle) * 12.0)
	query.exclude = [player.get_rid()]
	var man: Variant = get_world_3d().direct_space_state.intersect_ray(query).get("collider")
	if not man is Node3D or not (man as Node3D).has_method("can_hold_up"):
		return null
	if player.global_position.distance_to((man as Node3D).global_position) > (man as Node3D).get("HOLD_UP_RANGE"):
		return null
	return man as Node3D

func advance_hold_up(delta: float, man: Node3D) -> void:
	if man == null or not bool(man.call("can_hold_up", Progress.has("negotiator"))):
		held_man = null
		held_for = 0.0
		return
	if man != held_man:
		held_man = man
		held_for = 0.0
	held_for += delta
	if held_for >= HOLD_UP_TIME:
		man.call("hold_up", player.global_position)
		held_man = null
		held_for = 0.0

# He hands over what he carries and says where things are kept. A negotiator
# gets the terminal codes out of him too.
func question(man: Node3D) -> void:
	man.set("questioned", true)
	var got: PackedStringArray = []
	for key in man.get_meta("keys", []):
		if not Inventory.has_key(str(key["id"])):
			Inventory.add_key(str(key["id"]))
			got.append(str(key["label"]))
	man.set_meta("keys", [])
	if Progress.has("negotiator") and not Inventory.has_key("codes"):
		Inventory.add_key("codes")
		got.append("the terminal codes")
	if not informed and not preload("res://scripts/site_intel.gd").has(operation_id):
		place_tip_beacons()
	informed = true
	show_radio("HIM / \"All right, all right. I'll mark your map.\"" + ("" if got.is_empty() else "  AGENT / Got %s." % ", ".join(got)))
	player.call("play_cue", "latch", 0.4)

func credits_to_hand() -> int:
	return Campaign.available_credits()

func perform_takedown(mark: Node3D) -> bool:
	if mark.get("surrendered") == true and mark.get("questioned") != true:
		question(mark)
		return true
	if not bool(mark.call("take_down", player.global_position)):
		return false
	player.call("play_cue", "takedown")
	return true

# What he has to kill with. Bare hands only put a man to sleep.
func finishers() -> Array[String]:
	var tools: Array[String] = []
	if Campaign.owns_equipment("garrote"):
		tools.append("garrote")
	if Campaign.owns_equipment("knife") or player.get("blade_found") == true:
		tools.append("knife")
	return tools

# With the hands for it, his keys can be had without him ever knowing.
func can_lift(mark: Node3D) -> bool:
	return Progress.has("pickpocket") and mark.get_meta("keys", []).any(func(key): return not Inventory.has_key(str(key["id"])))

func lift_keys(mark: Node3D) -> bool:
	if not can_lift(mark):
		return false
	for key in mark.get_meta("keys", []):
		Inventory.add_key(str(key["id"]))
		show_radio("AGENT / %s. He felt nothing." % str(key["label"]))
	mark.set_meta("keys", [])
	player.call("play_cue", "latch", 0.4)
	player.call("act_openly", 0.8)
	return true

# The overlay only reads; the mission decides what it is allowed to show.
func refresh_overlay() -> void:
	overlay.set("guards", security_roster())
	if is_instance_valid(doors):
		overlay.set("wanted_keys", doors.get("wanted"))
	var playing := stage == Stage.RECOVER or stage == Stage.EXTRACT
	overlay.set("objective", (intel_point if stage == Stage.RECOVER else exit_point) if playing else FieldOverlay.OBJECTIVE_HIDDEN)
	overlay.set("objective_name", ("TARGET" if contract_target() != null else "OBJECTIVE") if stage == Stage.RECOVER else "EXIT")
	overlay.set("objective_tint", FieldHud.ACCENT if stage == Stage.RECOVER else FieldHud.AMBER)

# --- contracts ---------------------------------------------------------------

# One frame of work on a quiet contract; true on the frame it is finished. It
# only counts standing still, it looks as bad as it is, and a noisy one is heard.
func work_quietly(delta: float, holding: bool) -> bool:
	var job: Dictionary = Operations.quiet_of(operation_id)
	var still: bool = Vector2(player.velocity.x, player.velocity.z).length() < Doors.PICK_STILL
	if not holding or not still:
		clink_in = 0.0
		return false
	player.call("act_openly", 0.3)
	work_done = minf(work_done + delta / Progress.hand_factor(), float(job["seconds"]))
	if float(job["noise"]) > 0.0:
		clink_in -= delta
		if clink_in <= 0.0:
			clink_in = CLINK_EVERY
			Earshot.emit(get_parent(), player.global_position, float(job["noise"]))
			player.call("play_cue", "latch", 0.6)
	return work_done >= float(job["seconds"])

# Once they know somebody has been, there is nothing left to sell.
func blow_quiet_job() -> void:
	if not Operations.must_stay_unseen(operation_id) or (stage != Stage.RECOVER and stage != Stage.EXTRACT):
		return
	failure_reason = "They know someone was here"
	agent_incapacitated()

func contract_targets() -> Array[Node]:
	var result: Array[Node] = []
	for member in SceneGroups.under(get_parent(), ["targets"]):
		if not member.is_queued_for_deletion():
			result.append(member)
	return result

# The man this job is on, or null on any other kind of job.
func contract_target() -> Node3D:
	var found := contract_targets()
	return null if found.is_empty() else found[0] as Node3D

# The marker rides above him; the job turns round the moment he is down.
func follow_contract() -> void:
	var mark := contract_target()
	if mark == null or stage != Stage.RECOVER:
		return
	if Jobs.kind_of(operation_id) == "kidnap":
		follow_snatch(mark)
		return
	if int(mark.get("health")) <= 0:
		if get_parent().has_node("Surveillance"):
			failure_reason = "They wanted him breathing"
			agent_incapacitated()
			return
		mark_done(("AGENT / Shocking luck for %s. Walk, do not run." if mark.has_meta("accident") else "AGENT / %s is done. Walk, do not run.") % mark_name())
		return
	intel_point = mark.global_position + Vector3(0, 2.35, 0)
	intel.global_position = intel_point
	# The overlay marks him; the thing-on-a-desk marker would sit on top of it.
	intel.hide()

# Wanted alive: asleep, hauled to the way out and loaded.
func follow_snatch(mark: Node3D) -> void:
	if int(mark.get("health")) > 0:
		intel_point = mark.global_position + Vector3(0, 2.35, 0)
		intel.global_position = intel_point
		intel.hide()
		return
	if not mark.has_meta("knocked") or mark.has_meta("strangled") or mark.has_meta("stabbed"):
		failure_reason = "They wanted him alive"
		agent_incapacitated()
		return
	if bool(mark.get("stashed")):
		mark_done("AGENT / %s is in the van. Go." % mark_name())
		return
	intel.hide()
	exit.show()

# Theft does not stay secret for long.
func advance_loss(delta: float) -> void:
	if stage != Stage.EXTRACT or noticed_in <= 0.0 or Jobs.kind_of(operation_id) != "steal":
		return
	noticed_in -= delta
	if noticed_in > 0.0:
		return
	show_radio("AGENT / They have noticed it is gone.")
	for member in security_roster():
		if member.has_method("investigate_alarm"):
			member.call("investigate_alarm", Jobs.offer(operation_id)["at"])

func mark_name() -> String:
	return str(Jobs.offer(operation_id)["mark"]) if Jobs.is_job(operation_id) else "Ferrant"

# The work on the mark is over, whichever it was: all that is left is the way out.
func mark_done(line: String) -> void:
	if stage != Stage.RECOVER:
		return
	stage = Stage.EXTRACT
	trace.mark_objective(player.global_position)
	player.call("play_cue", "objective")
	show_radio(line)
	intel.hide()
	exit.show()
	refresh_objective()
	save_checkpoint()

# Paid on top when the mark's death passes for bad luck and nobody was wise to
# anyone being there.
func accident_bonus() -> float:
	var mark := contract_target()
	if mark == null or not mark.has_meta("accident") or bool(security_summary()["alerted"]):
		return 1.0
	return Jobs.ACCIDENT_PAY

# Out of the gate in his own car: there is no job left to do.
func target_escaped() -> void:
	if stage != Stage.RECOVER:
		return
	failure_reason = "%s got away" % mark_name()
	agent_incapacitated()

func security_roster() -> Array[Node]:
	var result: Array[Node] = []
	for member in SceneGroups.under(get_parent(), ["field_security"]):
		if not member.is_queued_for_deletion():
			result.append(member)
	return result

# A guard found a way in that had been left showing.
func note_breach(kind: String) -> void:
	incident_log.record(elapsed_seconds, "breach", kind, "Site security finds a %s that should be shut." % kind)

func record_security_alert() -> void:
	hide_operation_intro()
	quiet_for = 0.0
	if not alert_announced or stood_down:
		alert_announced = true
		stood_down = false
		if is_instance_valid(security_label):
			security_label.show()
			security_label.text = "SECURITY | Full alert recorded, guards on edge"
			security_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.32))
		blow_quiet_job.call_deferred()

func bring_dog() -> void:
	preload("res://scripts/guard_dog.gd").bring(self)

func on_alert() -> bool:
	return alert_announced and not stood_down

# Somebody is still after him, or somebody is on the way.
func hunted() -> bool:
	if is_instance_valid(police) and int(police.get("state")) != 0:
		return true
	for member in security_roster():
		if int(member.get("health")) <= 0 or member.get("surrendered") == true:
			continue
		var state := int(member.get("state"))
		if state == 2 or state == 5 or (state == 3 and member.get("search_from_alert") == true):
			return true
		if float(member.get("body_report_remaining")) > 0.0 or (member.get("watching") == true and float(member.get("suspicion")) > 0.0):
			return true
	return false

func advance_calm(delta: float) -> void:
	if not on_alert():
		return
	quiet_for = 0.0 if hunted() else quiet_for + delta
	if quiet_for >= CALM_AFTER:
		stand_down()

func stand_down() -> void:
	stood_down = true
	if is_instance_valid(alarm):
		alarm.call("silence")
	show_radio("CONTROL / Nothing more. Back to your rounds, and stay sharp.")
	if is_instance_valid(security_label):
		security_label.show()
		security_label.text = "SECURITY | Alert stood down · guards still wary"
		security_label.add_theme_color_override("font_color", Color(1.0, 0.76, 0.35))

# Seconds a backup call keeps further calls from being made.
const BACKUP_COOLDOWN := 25.0
# A call brings the nearest few within this distance; the rest of the site only goes on edge.
const BACKUP_RESPONDERS := 4
const BACKUP_RANGE := 45.0
# How far a guard's shout carries. A sergeant's carries further.
const SHOUT_RANGE := 16.0
var last_backup := -1000.0
var backups_called := 0

func notify_security_alert(source: Node) -> void:
	record_security_alert()
	var tactical: bool = preload("res://scripts/guard.gd").tactics
	var origin := (source as Node3D).global_position if source is Node3D else Vector3.ZERO
	var seen_at: Vector3 = source.get("last_seen_position") if source != null and source.get("has_last_seen") == true else origin
	var reach := SHOUT_RANGE * (1.5 if source != null and source.get("rank") == "sergeant" else 1.0)
	for member in security_roster():
		if member == source or not member.has_method("receive_security_alert"):
			continue
		if not tactical:
			member.call("receive_security_alert")
			continue
		# Without the radio only those within earshot of the shout know.
		var offset: Vector3 = (member as Node3D).global_position - origin
		if Vector2(offset.x, offset.z).length() <= reach:
			member.call("receive_security_alert", seen_at, source != null and source.get("rank") == "sergeant")

func backup_recent() -> bool:
	return elapsed_seconds - last_backup < BACKUP_COOLDOWN

# A guard got a call through: everyone else goes to see, cautiously.
func call_backup(source: Node, at: Vector3) -> bool:
	if backup_recent():
		return false
	last_backup = elapsed_seconds
	backups_called += 1
	record_security_alert()
	# A man with a baton is only shouting for his mates, who come to beat the
	# intruder: no siren and no police until there is real trouble (they phone).
	var unarmed: bool = is_instance_valid(source) and source.get("baton") == true
	# Whoever heard the shot has now told the others.
	if is_instance_valid(source) and source.get("knows_gunfire") == true:
		witnessed = true
	if unarmed:
		show_radio("SECURITY / Intruder! Get over here!")
	else:
		show_radio("DISPATCH / Shots fired. Nearest units respond.")
		sound_alarm(at)
	# The few closest (and not too far) come to look; everyone else only goes on edge.
	var candidates: Array[Node] = []
	for member in security_roster():
		if member != source and int(member.get("health")) > 0:
			candidates.append(member)
	candidates.sort_custom(func(a: Node, b: Node) -> bool: return planar_gap(a, at) < planar_gap(b, at))
	var sent := 0
	for member in candidates:
		if sent < BACKUP_RESPONDERS and planar_gap(member, at) <= BACKUP_RANGE and member.has_method("answer_backup"):
			member.call("answer_backup", at)
			sent += 1
		elif member.has_method("receive_security_alert"):
			member.call("receive_security_alert")
	return true

func planar_gap(member: Node, at: Vector3) -> float:
	var offset: Vector3 = (member as Node3D).global_position - at
	return Vector2(offset.x, offset.z).length()

# Witness and camera alarms send guards to what was actually reported.
# A camera has a usable clip of the agent's face.
func record_clip(camera_name: String) -> void:
	if footage.has(camera_name):
		return
	footage.append(camera_name)
	show_radio("AGENT / %s has my face on tape." % camera_name)
	if is_instance_valid(side):
		side.call("refresh")

# The recorder rack is wiped: what the cameras kept so far is gone.
func wipe_footage() -> void:
	var count := footage.size()
	footage.clear()
	show_radio("AGENT / Recordings wiped. Nothing of me on tape." if count > 0 else "AGENT / Rack wiped. There was nothing of me on it.")
	if is_instance_valid(side):
		side.call("refresh")

# Sets the klaxon off if the site still has one. Whoever calls this has already
# told the guards; this is for everybody else.
func sound_alarm(at: Vector3) -> void:
	if not is_instance_valid(alarm) or not alarm.call("trigger"):
		return
	var level := get_parent()
	for person in get_tree().get_nodes_in_group("civilians"):
		if level.is_ancestor_of(person) and person.has_method("hear_alarm"):
			person.call("hear_alarm", at)

func raise_external_alarm(at: Vector3, message: String) -> void:
	record_security_alert()
	show_radio(message)
	for member in security_roster():
		if member.has_method("investigate_alarm"):
			member.call("investigate_alarm", at)
	sound_alarm(at)

func security_summary() -> Dictionary:
	var roster := security_roster()
	var alerted := false
	var down := 0
	var on_site := 0
	for member in roster:
		# Officers called in are not part of the job's security.
		if member.has_meta("reinforcement"):
			continue
		on_site += 1
		alerted = alerted or bool(member.get("ever_alerted"))
		if int(member.get("health")) <= 0:
			down += 1
	return {"count": on_site, "alerted": alerted, "down": down}

func measure_field_report() -> Dictionary:
	var combat: Node = player.get("combat")
	var security := security_summary()
	if int(security["count"]) == 0 or not is_instance_valid(combat):
		return {}
	return {
		"seconds": int(elapsed_seconds),
		"damage": maxi(0, int(player.get("maximum_health")) - int(player.get("health"))),
		"shots": int(combat.get("shots_fired")),
		"hits": int(combat.get("target_hits")),
		"alerted": bool(security["alerted"]),
		"guard_down": int(security["down"]) > 0
	}

func refresh_report() -> void:
	var combat: Node = player.get("combat")
	var shots := int(combat.get("shots_fired"))
	var hits := int(combat.get("target_hits"))
	var damage := maxi(0, int(player.get("maximum_health")) - int(player.get("health")))
	var summary := security_summary()
	var security := "Unavailable"
	if int(summary["count"]) > 0:
		security = "Alerted" if bool(summary["alerted"]) else "No full alert"
		security += " / %d of %d guards down" % [summary["down"], summary["count"]]
	var accuracy := "—" if shots == 0 else "%d%%" % roundi(100.0 * float(hits) / float(shots))
	report_label.text = "FIELD REPORT\nElapsed: %d s · Damage: %d\nShots: %d · Target accuracy: %s\nSecurity: %s" % [int(elapsed_seconds), damage, shots, accuracy, security]
	if operation_id == Operations.ARCHIVE and stage == Stage.COMPLETE and not record_failed:
		var contract := Campaign.archive_contract_summary()
		if not contract.is_empty():
			report_label.text += "\n" + ("Archived contract: " if campaign_replay else "Contract: ") + contract
			report_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if stage != Stage.FAILED and not final_field_report.is_empty():
		var earned := job_rating()
		report_label.text += "\nRating: %s — %s" % [FieldRecords.NAMES[earned], rating_hint(earned)]
		if not side.jobs.is_empty():
			report_label.text += "\nOptional: %d of %d" % [side.call("done_count"), side.jobs.size()]
	if not reputation_change.is_empty():
		var standing := Reputation.debrief_line(reputation_change)
		if not standing.is_empty():
			report_label.text += "\n" + standing
	if not footage.is_empty():
		report_label.text += "\nOn tape: %d clip%s of you" % [footage.size(), "" if footage.size() == 1 else "s"]
	report_label.text += "\n[I] Intercepted enemy report"
	report_label.show()
	stack_side_checklist()

# The report grows with rating/contract lines; the optional checklist sits right under it
# instead of at a fixed spot where the two used to overlap.
func stack_side_checklist() -> void:
	var checklist: Label = side.get("checklist")
	if checklist == null:
		return
	var height := report_label.get_combined_minimum_size().y
	report_label.offset_bottom = report_label.offset_top + height
	checklist.offset_top = report_label.offset_bottom + 8.0
	checklist.offset_bottom = checklist.offset_top

func show_radio(message: String) -> void:
	radio_label.text = message
	radio_remaining = RADIO_DURATION
	radio_label.visible = intro_remaining <= 0.0

func advance_radio(delta: float) -> void:
	# It waits its turn behind the title, without losing reading time.
	if radio_remaining <= 0.0 or intro_remaining > 0.0:
		return
	radio_remaining = maxf(0.0, radio_remaining - delta)
	if radio_remaining <= 0.0:
		clear_radio()

func clear_radio() -> void:
	radio_remaining = 0.0
	radio_label.hide()
