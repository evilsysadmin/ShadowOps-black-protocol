extends CanvasLayer
# The first job teaches by doing: one short line at a time, about whatever is in
# front of him, gone once he has done it. It never stops the game.

const FieldHud = preload("res://scripts/field_hud_style.gd")
const AwarenessHud = preload("res://scripts/awareness_hud.gd")
const Weapons = preload("res://scripts/weapons.gd")

# Steps already learned this run of the program: a retry does not repeat them.
static var learned := {}

# Seconds a line may stay up, in total, before it is taken as read.
const BASIC_PATIENCE := 30.0
const MOMENT_PATIENCE := 20.0
const BREATH := 1.2
# Nothing to do about this one but read it.
const NOTICE_PATIENCE := 10.0
const WALKED := 2.5

# [keys, thumbs]
const LINES := {
	"move": ["WASD moves. The mouse looks around.", "Left thumb moves. Drag on the right to look."],
	"sneak": ["V crouches: harder to see. They hear running, not walking.", "SNEAK crouches: harder to see. They hear running, not walking."],
	"run": ["Hold Shift to run. Running is loud.", "Push the stick past its ring to run. Running is loud."],
	"takedown": ["He has not seen you. E knocks him out; 1 and 2 kill.", "He has not seen you. Tap a button to put him down quietly."],
	"drag": ["A body raises the alarm. E drags him out of sight.", "A body raises the alarm. Tap to drag him out of sight."],
	"cover": ["C takes cover behind this.", "COVER gets you behind this."],
	"restricted": ["Off limits now: a guard who sees you will challenge you. Stay out of sight.", "Off limits now: a guard who sees you will challenge you. Stay out of sight."],
	"lure": ["Hold F, aim and let go: a thrown lure draws a guard away.", "MORE, then hold LURE: it draws a guard away."],
	"shoot": ["Hold right mouse to aim, left to fire. A shot carries far.", "AIM, then FIRE. A shot carries far."],
}
const BASICS := ["move", "sneak", "run"]
# What is in front of him comes before what can wait, the most urgent first.
const MOMENTS := ["takedown", "drag", "shoot", "restricted", "lure", "cover"]

var mission: Node
var panel: PanelContainer
var label: Label
var current := ""
var shown := {}
var breath := 0.0
var start := Vector3.INF
var lures_before := 0
var shots_before := 0

func _ready() -> void:
	layer = 2
	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := FieldHud.surface(FieldHud.ACCENT, 0.9)
	box.content_margin_left = 16.0
	box.content_margin_right = 16.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", box)
	add_child(panel)
	# Under the touch buttons along the top, clear of the objective and radio.
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -184.0
	panel.offset_right = 184.0
	panel.offset_top = 100.0
	label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = 336.0
	FieldHud.dress(label, 17, FieldHud.TEXT)
	panel.add_child(label)
	panel.hide()

func _process(delta: float) -> void:
	step(delta)

# No lessons while he is down, out of the job or being shot at.
func quiet() -> bool:
	var agent: Node = mission.get("player")
	var stage: int = mission.get("stage")
	if not GameSettings.field_tips or int(agent.get("health")) <= 0 or not bool(agent.get("controls_enabled")):
		return false
	if stage != mission.Stage.RECOVER and stage != mission.Stage.EXTRACT:
		return false
	var alarm: Variant = mission.get("alarm")
	if is_instance_valid(alarm) and bool(alarm.get("ringing")):
		return false
	# Their notices have the top of the screen.
	for source in [alarm, mission.get("police")]:
		var banner: Variant = source.get("banner") if is_instance_valid(source) else null
		if is_instance_valid(banner) and (banner as Label).visible:
			return false
	var state: int = AwarenessHud.worst(mission.call("security_roster"))["state"]
	return state != AwarenessHud.Guard.GuardState.ALERT and state != AwarenessHud.Guard.GuardState.COVER

func step(delta: float) -> void:
	if not is_instance_valid(mission):
		return
	if not quiet():
		current = ""
		panel.hide()
		return
	var agent: CharacterBody3D = mission.get("player")
	if start == Vector3.INF:
		start = agent.global_position
	if not current.is_empty() and done(current, agent):
		learn(current)
	breath = maxf(0.0, breath - delta)
	var next := choose(agent) if breath <= 0.0 else ""
	if next != current:
		current = next
		if next == "lure":
			lures_before = int(agent.get("distraction_charges"))
		elif next == "shoot":
			shots_before = int(agent.get("combat").get("shots_fired"))
		if not next.is_empty():
			label.text = LINES[next][1 if TouchControls.active else 0]
	panel.visible = not current.is_empty()
	if current.is_empty():
		return
	shown[current] = float(shown.get(current, 0.0)) + delta
	var patience := BASIC_PATIENCE if current in BASICS else (NOTICE_PATIENCE if current == "restricted" else MOMENT_PATIENCE)
	if float(shown[current]) >= patience:
		learn(current)

func learn(id: String) -> void:
	learned[id] = true
	if current == id:
		current = ""
		breath = BREATH
		panel.hide()

func choose(agent: CharacterBody3D) -> String:
	# Walking comes before anything else can be of use.
	if not learned.has("move"):
		return "move"
	for id in MOMENTS:
		if not learned.has(id) and at_hand(id, agent):
			return id
	for id in BASICS:
		if not learned.has(id):
			return id
	return ""

func at_hand(id: String, agent: CharacterBody3D) -> bool:
	var prompt: String = (mission.get("prompt") as Label).text
	match id:
		"takedown":
			return prompt.begins_with("[E] Knock out")
		"drag":
			return prompt.begins_with("[E] Drag body")
		"shoot":
			return bool(agent.get("weapon_drawn")) and str(agent.get("combat").get("weapon_id")) != Weapons.UNARMED
		"lure":
			if int(agent.get("distraction_charges")) <= 0:
				return false
			for guard in mission.call("security_roster"):
				var apart: float = agent.global_position.distance_to((guard as Node3D).global_position)
				if int(guard.get("health")) > 0 and apart > 5.0 and apart < 14.0 and clear_to(agent, guard):
					return true
			return false
		"cover":
			var origin := agent.global_position + Vector3(0, 0.75, 0)
			var query := PhysicsRayQueryParameters3D.create(origin, origin - agent.global_transform.basis.z * 1.0)
			query.exclude = [agent.get_rid()]
			var obstacle := agent.get_world_3d().direct_space_state.intersect_ray(query).get("collider") as StaticBody3D
			return obstacle != null and obstacle.is_in_group("low_cover")
		"restricted":
			# Only where the ground is marked out at all, and not in one of their jackets.
			var site := agent.get_parent()
			return not (site.get_meta("public_zones", []) as Array).is_empty() and not bool(agent.call("in_public_zone")) and not bool(agent.call("disguised"))
	return false

func clear_to(agent: CharacterBody3D, guard: Node3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(agent.global_position + Vector3(0, 1.4, 0), guard.global_position + Vector3(0, 1.2, 0))
	query.exclude = [agent.get_rid()]
	return agent.get_world_3d().direct_space_state.intersect_ray(query).get("collider") == guard

func done(id: String, agent: CharacterBody3D) -> bool:
	match id:
		"move":
			return agent.global_position.distance_to(start) > WALKED
		"sneak":
			return bool(agent.get("crouched"))
		"run":
			return not bool(agent.get("crouched")) and Vector2(agent.velocity.x, agent.velocity.z).length() > agent.get("WALK_SPEED") + 0.6
		"takedown":
			# He was on offer a moment ago and somebody is on the floor now.
			return (mission.call("security_roster") as Array).any(func(guard: Node) -> bool: return int(guard.get("state")) == AwarenessHud.Guard.GuardState.DOWN)
		"drag":
			return bool(agent.get("dragging"))
		"cover":
			return bool(agent.get("cover_active"))
		"lure":
			return int(agent.get("distraction_charges")) < lures_before
		"shoot":
			return int(agent.get("combat").get("shots_fired")) > shots_before
	return false
