extends CharacterBody3D
const Progress = preload("res://scripts/progress.gd")
const HelpPanel = preload("res://scripts/help_panel.gd")
const SceneGroups = preload("res://scripts/scene_groups.gd")

const NavGrid = preload("res://scripts/nav_grid.gd")
const Breakables = preload("res://scripts/breakables.gd")
const WALK_SPEED := 2.3
const RUN_SPEED := 5.6
const ACCELERATION := 16.0
# How quickly ground speed closes on what is asked (per second, exponential).
const START_EASE := 14.0
const STOP_EASE := 18.0
# A jump asked just before landing, or just after walking off, still happens.
const JUMP_BUFFER := 0.12
const COYOTE_TIME := 0.1
const PITCH_MIN := -0.65
const PITCH_MAX := 0.55
# A hard landing dips the camera, then it settles.
const LANDING_DIP := 0.07
# A standing hop clears about a metre: low crates and rails, not walls.
const JUMP_SPEED := 4.3
const LANDING_MIN_AIR := 0.3
const SENSITIVITY := 0.003
const CAMERA_WALK_DISTANCE := 2.65
const CAMERA_AIM_DISTANCE := 1.9
const CAMERA_SPRINT_DISTANCE := 2.85
const CAMERA_WALK_FOV := 70.0
const CAMERA_AIM_FOV := 55.0
const CAMERA_SPRINT_FOV := 74.0
const CAMERA_CROUCH_DISTANCE := 2.25
const CAMERA_CROUCH_FOV := 65.0
const CAMERA_COVER_DISTANCE := 2.05
const CAMERA_COVER_FOV := 62.0
const CAMERA_WALK_SHOULDER := 0.62
const CAMERA_AIM_SHOULDER := 0.98
const CAMERA_CROUCH_SHOULDER := 0.50
const CAMERA_COVER_SHOULDER := 0.46
const SUIT := Color(0.125, 0.160, 0.210)
const TROUSERS := Color(0.100, 0.128, 0.168)
# Before the suit: a washed-out army tee and jeans.
const TEE := Color(0.285, 0.300, 0.215)
const JEANS := Color(0.135, 0.215, 0.345)
const VisualRig = preload("res://scripts/character_visual.gd")
const Weapons = preload("res://scripts/weapons.gd")
const PublicZones = preload("res://scripts/public_zones.gd")
const Disguise = preload("res://scripts/disguise.gd")
const Recoil = preload("res://scripts/recoil.gd")
var recoil := Recoil.new()
const FieldHud = preload("res://scripts/field_hud_style.gd")
var pivot: Node3D
# Where the camera really hangs: it follows the mouse every drawn frame, not
# every physics tick, while `pivot` keeps the logical height, side and pitch.
var view: Node3D
var jump_queued := 0.0
var pending_yaw := 0.0
var pending_pitch := 0.0
var model: VisualRig
var camera: Camera3D
var shoulder := 1.0
# Aiming from a doorway or a corner can put a wall in front of that shoulder:
# the camera then borrows the other one until the way is clear again.
var borrowed_shoulder := false
var shoulder_clear_for := 0.0
const SHOULDER_RETURN := 0.4
const SHOULDER_LOOK := 2.6
# Shot down: the body drops and the camera leaves the shoulder to look at it.
var fallen := false
var field_hud: CanvasLayer
var death_clock := 0.0
var death_yaw := 0.0
var death_focus := Vector3.ZERO
var controls_enabled := true
var field_mode := true
const EventAudio = preload("res://scripts/event_audio.gd")
const Inventory = preload("res://scripts/inventory.gd")
const GuardTorch = preload("res://scripts/guard_torch.gd")
var event_audio: EventAudio
var combat: Node
var pause_menu: CanvasLayer
var field_inventory: CanvasLayer
var tactical_map: CanvasLayer
# Set by the mission while a body is being dragged: slow and quiet-footed work.
var dragging := false
# Where the man being dragged is: the agent faces him and backs away with him.
var haul_at := Vector3.INF
# The man he has on the end of the wire, and where he has been told to look.
var strangling: Node3D
# A knife picked up in a kitchen: his until the job is over.
var blade_found := false
var face_at := Vector3.ZERO
var face_left := 0.0
# Seconds left in which something just done (a takedown, a rifled pocket) gives him away.
var openly_remaining := 0.0
# While a kick lasts he squares up to the door he is kicking.
var kick_left := 0.0
# The sights wander while they are up, in a slow figure of eight.
const SWAY_MOVING := 1.4
const SWAY_WOUNDED := 0.006
var sway_clock := 0.0
var sway_part := 0.0
var kick_at := Vector3.ZERO
# Climbing through a window: a set path, with no say from the keys until over.
const VAULT_RISE := 0.95
# Legs drawn up clear this much of the obstacle by themselves.
const VAULT_TUCK := 0.38
const VAULT_LOWEST := 0.35
var vault_elapsed := -1.0
var vault_length := 1.0
var vault_from := Vector3.ZERO
var vault_to := Vector3.ZERO
# How high he has to lift himself for what is in the way.
var vault_rise := 0.0
# H puts the weapon away or brings it out; raising the sights always brings it out.
var weapon_drawn := false
var aiming := false
# A shot off the hip: for this long he squares up and holds the gun out, without
# the sights or the camera coming in.
const HIP_SECONDS := 0.45
var hip_left := 0.0
var boom: SpringArm3D
const Binoculars = preload("res://scripts/binoculars.gd")
var binoculars: CanvasLayer
var body_collider: CollisionShape3D
var body_capsule: CapsuleShape3D
var crouched := false
# V latches the sneak; Ctrl still works while held. Shift lets go of it.
var sneak_latched := false
var stance_label: Label
var cover_active := false
# Which way along the cover he faces: +1 to the right as seen from behind.
var cover_side := 1.0
var cover_gap := 0.0
var cover_tall := false
# +1 or -1 while he is leaning out past a corner, to the right or left of the wall.
var peek_side := 0.0
var peek_home := Vector3.ZERO
var peek_goal := Vector3.ZERO
var shoulder_before := 1.0
var blind_side := 1.0
var cover_requested := false
var cover_normal := Vector3.ZERO
var cover_body: StaticBody3D
# C reaches a few steps out and slides him in; pulling back walks him out; Space
# takes him over the top.
const COVER_REACH := 2.4
const COVER_STAND := 0.42
const COVER_CLOSE := 1.0
# How far round from facing the wall he turns: nearly side-on, a shoulder to it.
const COVER_SIDE_ON := 1.25
# Blind fire goes over anything up to this height, the gun held this far above it.
const BLIND_OVER := 1.45
const BLIND_CLEAR := 0.16
# A wall: he stands to it, leans out past its end to aim and reaches round it blind.
const PEEK_REACH := 1.1
const TALL_AT := 1.55
const PEEK_OUT := 0.34
const PEEK_SPEED := 3.2
const BLIND_REACH := 0.75
const TUCK_SPEED := 4.6
const TUCK_SECONDS := 0.8
# From cover, looking at another piece and asking to run crosses to it, bent low.
const DASH_REACH := 11.0
const DASH_NEAR := 2.0
const DASH_SPEED := 4.6
# He will go round things to get there, but not on a tour.
const DASH_DETOUR := 1.7
const DASH_LOOK := [0.0, 6.0, -6.0, 12.0, -12.0]
var dash_requested := false
var dash_route: Array[Vector3] = []
var dash_body: StaticBody3D
var dash_normal := Vector3.ZERO
var dash_left := 0.0
var dash_seen := false
# Whether there is anywhere to come down over what he is behind.
var over_seen := false
var dash_check := 0.0
const BACK_OFF_SECONDS := 0.18
# A blow to the body: for a moment he is slower and his sights wander.
const DAZE_SECONDS := 1.8
const DAZE_SWAY := 2.5
const DAZE_PACE := 0.8
var daze := 0.0
var tuck_body: StaticBody3D
var tuck_normal := Vector3.ZERO
var tuck_to := Vector3.ZERO
var tuck_left := 0.0
var back_off := 0.0
var cover_label: Label
var cover_feedback_remaining := 0.0
const COVER_FEEDBACK_SECONDS := 1.5
const LURE_CHARGES := 3
const LURE_RANGE := 12.0
var distraction_charges := LURE_CHARGES
# Lures the job did not pay for: thrown first, and not taken home.
var free_lures := 0
var weight_label: Label
var weight_refresh := 0.0
var distraction_requested := false
var lure_marker: MeshInstance3D
var lure_marker_remaining := 0.0
var sprint_noise_remaining := 0.0
const SPRINT_NOISE_EVERY := 0.25
const Earshot = preload("res://scripts/noise.gd")
const ThrownLure = preload("res://scripts/thrown_lure.gd")
const HitZones = preload("res://scripts/hit_zones.gd")
const Effects = preload("res://scripts/effects.gd")
var distraction_label: Label
var help_panel: CenterContainer
var distraction_feedback_remaining := 0.0
const DISTRACTION_FEEDBACK_SECONDS := 1.5
const MAX_HEALTH := 100
var maximum_health := MAX_HEALTH
var health := MAX_HEALTH
const HEAD_GRAZE := 0.7
var head_grazed := false
# Wounds from called shots: a leg slows the agent, an arm spoils handling.
var leg_wounds := 0
var arm_wounded := false
var landing_dip := 0.0
var crouch_speed := 1.25
var sprint_speed := RUN_SPEED
var air_time := 0.0
var jump_was_held := false
var health_label: Label
var health_meter: ProgressBar
var damage_overlay: ColorRect
# A round that creased his head: red closing in from the edges, ears ringing.
const GRAZE_SECONDS := 5.0
var graze_overlay: TextureRect
var graze_left := 0.0
# A stun grenade in the face: the view goes white and clears slowly.
const DAZZLE_SECONDS := 3.4
var dazzle_overlay: ColorRect
var dazzle_left := 0.0
var damage_flash := 0.0
const ScreenGrade = preload("res://scripts/screen_grade.gd")
const NightSight = preload("res://scripts/night_sight.gd")
var screen_grade: ScreenGrade
var distress := 0.0
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.12

const CorpseBake = preload("res://scripts/corpse_bake.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

func _ready() -> void:
	# Closed doors sit on physics layer 8, which only the agent collides with.
	collision_mask |= 128
	if field_mode:
		# A job works on a copy of the inventory; it is kept only on extraction.
		Inventory.begin()
		distraction_charges += int(Inventory.session["lures"])
		free_lures = Progress.extra_lures()
		distraction_charges += free_lures
	match Campaign.specialization:
		"resilience":
			maximum_health += 20
		"infiltration":
			crouch_speed = 1.65
		"mobility":
			sprint_speed = 6.4
	if field_mode:
		maximum_health += Campaign.kit_health_bonus() + Progress.health_bonus()
		if Campaign.equipment_active("light_armor"):
			maximum_health += 15
		if Campaign.equipment_active("quiet_kit"):
			crouch_speed += 0.25
	health = maximum_health
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	collider.shape = capsule
	collider.position.y = 0.9
	body_collider = collider
	body_capsule = capsule
	add_child(collider)
	build_model()
	pivot = Node3D.new()
	pivot.position = Vector3(0.62, 1.63, 0)
	pivot.rotation.x = -0.10
	add_child(pivot)
	boom = SpringArm3D.new()
	boom.spring_length = CAMERA_WALK_DISTANCE
	boom.margin = 0.15
	boom.add_excluded_object(get_rid())
	# Closed doors are solid to the camera too, or it sits in the leaf and sees only that.
	boom.collision_mask |= 128
	var camera_shape := SphereShape3D.new()
	camera_shape.radius = 0.13
	boom.shape = camera_shape
	view = Node3D.new()
	view.top_level = true
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(view)
	view.add_child(boom)
	camera = Camera3D.new()
	camera.fov = CAMERA_WALK_FOV
	camera.current = true
	boom.add_child(camera)
	place_view(global_position)
	if field_mode:
		event_audio = EventAudio.new()
		add_child(event_audio)
		combat = Node.new()
		combat.set_script(preload("res://scripts/combat.gd"))
		add_child(combat)
		build_lure_marker()
		binoculars = Binoculars.new()
		binoculars.name = "Binoculars"
		add_child(binoculars)
		add_child(NightSight.new(self))
	screen_grade = ScreenGrade.new()
	add_child(screen_grade)
	var hud := CanvasLayer.new()
	field_hud = hud
	add_child(hud)
	var label := Label.new()
	label.position = Vector2(24, 18)
	label.text = "BLACK PROTOCOL  /  FIELD OPERATIONS"
	if not field_mode:
		label.text = "BLACK PROTOCOL  /  SAFEHOUSE"
	FieldHud.dress(label, 15, FieldHud.ACCENT)
	# No key list on screen: a small reminder of where to find it.
	var controls := Label.new()
	controls.name = "ControlsHint"
	controls.position = Vector2(24, 88 if field_mode else 42)
	controls.text = "F1  help"
	controls.visible = not TouchControls.active
	FieldHud.dress(controls, 12, FieldHud.MUTED)
	hud.add_child(controls)
	help_panel = HelpPanel.new()
	help_panel.name = "Help"
	help_panel.field = field_mode
	hud.add_child(label)
	# Its own layer, so it covers whatever else is on the screen.
	var help_layer := CanvasLayer.new()
	help_layer.layer = 4
	add_child(help_layer)
	help_layer.add_child(help_panel)
	# In the field the objective takes that corner.
	label.visible = not field_mode
	health_label = Label.new()
	health_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(health_label)
	health_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	health_label.offset_left = 24
	health_label.offset_top = -76
	health_label.offset_bottom = -32
	health_label.offset_right = 244
	FieldHud.dress(health_label, 20, FieldHud.TEXT, true)
	health_meter = FieldHud.health_bar()
	health_meter.name = "HealthMeter"
	hud.add_child(health_meter)
	health_meter.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	health_meter.offset_left = 24
	health_meter.offset_right = 244
	health_meter.offset_top = -26
	health_meter.offset_bottom = -18
	health_meter.max_value = maximum_health
	health_meter.visible = field_mode
	refresh_health()
	cover_label = Label.new()
	cover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	FieldHud.dress(cover_label, 14, FieldHud.TEXT)
	hud.add_child(cover_label)
	cover_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	cover_label.offset_left = -220
	cover_label.offset_right = 220
	cover_label.offset_top = -100
	cover_label.offset_bottom = -78
	if field_mode:
		stance_label = Label.new()
		stance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		FieldHud.dress(stance_label, 14, FieldHud.MUTED)
		hud.add_child(stance_label)
		stance_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		stance_label.offset_left = 24
		stance_label.offset_top = -94
		stance_label.offset_bottom = -72
		stance_label.text = stance_text(false, false, false)
	if field_mode:
		var awareness := Control.new()
		awareness.set_script(preload("res://scripts/awareness_hud.gd"))
		awareness.set("agent", self)
		awareness.name = "Awareness"
		hud.add_child(awareness)
	distraction_label = Label.new()
	distraction_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	distraction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	FieldHud.dress(distraction_label, 14, FieldHud.TEXT)
	hud.add_child(distraction_label)
	distraction_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	distraction_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	distraction_label.offset_left = -420
	distraction_label.offset_right = -24
	distraction_label.offset_top = -132
	distraction_label.offset_bottom = -108
	distraction_label.visible = field_mode
	refresh_distraction()
	weight_label = Label.new()
	weight_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weight_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	FieldHud.dress(weight_label, 14, FieldHud.MUTED)
	hud.add_child(weight_label)
	weight_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	weight_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	weight_label.offset_left = -420
	weight_label.offset_right = -24
	weight_label.offset_top = -158
	weight_label.offset_bottom = -134
	weight_label.visible = field_mode
	cover_label.visible = field_mode
	health_label.visible = field_mode
	damage_overlay = ColorRect.new()
	damage_overlay.color = Color(0.75, 0.08, 0.06, 0.0)
	damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lean := ShaderMaterial.new()
	lean.shader = preload("res://scripts/hit_side.gdshader")
	damage_overlay.material = lean
	hud.add_child(damage_overlay)
	damage_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	graze_overlay = TextureRect.new()
	graze_overlay.texture = graze_vignette()
	graze_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	graze_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	graze_overlay.visible = false
	hud.add_child(graze_overlay)
	# Under the gauges, which have to stay readable.
	hud.move_child(graze_overlay, 0)
	graze_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dazzle_overlay = ColorRect.new()
	dazzle_overlay.color = Color(0.96, 0.97, 1.0, 1.0)
	dazzle_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dazzle_overlay.visible = false
	hud.add_child(dazzle_overlay)
	# Under the readouts: it is the world he cannot see.
	hud.move_child(dazzle_overlay, 0)
	dazzle_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_menu = CanvasLayer.new()
	pause_menu.set_script(preload("res://scripts/pause_menu.gd"))
	add_child(pause_menu)
	if field_mode:
		field_inventory = CanvasLayer.new()
		field_inventory.set_script(preload("res://scripts/field_inventory.gd"))
		add_child(field_inventory)
		tactical_map = CanvasLayer.new()
		tactical_map.set_script(preload("res://scripts/tactical_map.gd"))
		add_child(tactical_map)
	if not TouchControls.active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# Whose clothes he is in; empty in his own.
var disguise: Dictionary = {}

func disguised() -> bool:
	return not disguise.is_empty()

# What he has over his face: nothing, his false pieces or a balaclava.
var face_cover := ""

# Bare, then every false piece he owns at once, then the balaclava.
func face_choices() -> Array[String]:
	var choices: Array[String] = [""]
	var pieces := Disguise.SOFT.filter(func(piece: String) -> bool: return Campaign.owns_equipment(piece))
	if not pieces.is_empty():
		choices.append("+".join(PackedStringArray(pieces)))
	if Campaign.owns_equipment(Disguise.BALACLAVA):
		choices.append(Disguise.BALACLAVA)
	return choices

func change_face() -> bool:
	var choices := face_choices()
	if choices.size() < 2:
		return false
	var was := face_cover
	wear_face(choices[(choices.find(face_cover) + 1) % choices.size()])
	act_openly(Disguise.FACE_SECONDS)
	play_cue("holster")
	# A different face, changed where nobody could see it: he is a stranger again
	# to all but the old hands.
	if not (Disguise.hides_face(was) or Disguise.hides_face(face_cover)):
		return true
	for member in get_tree().get_nodes_in_group("field_security"):
		if get_parent().is_ancestor_of(member) and member.get("watching") != true and str(member.get("rank")) in ["rookie", "regular"]:
			member.set("seen_him", false)
	return true

func wear_face(cover: String) -> void:
	face_cover = cover
	remove_child(model)
	model.queue_free()
	build_model()
	model.drawn = weapon_drawn

# Change into a uniform taken off somebody. It takes a moment, and looks it.
func wear_uniform(found: Dictionary) -> void:
	disguise = found
	remove_child(model)
	model.queue_free()
	build_model()
	model.drawn = weapon_drawn
	act_openly(Disguise.CHANGE_SECONDS)
	play_cue("holster")

func build_model() -> void:
	model = VisualRig.new()
	model.weapon_model = Weapons.definition(Inventory.active_weapon())["model"]
	model.support_grip = Weapons.support_grip(Inventory.active_weapon())
	model.blade_extra = Weapons.blade(Inventory.active_weapon())
	var carried: Dictionary = Weapons.definition(Inventory.active_weapon())
	var fitted: Dictionary = preload("res://scripts/gear.gd").effective(Inventory.active_weapon(), [] if Weapons.heavy(Inventory.active_weapon()) else Campaign.gear_fitted)
	model.fit_suppressor = bool(fitted["suppressor"])
	model.fit_extension = str(carried["ext_model"]) if bool(fitted["extended"]) else ""
	model.weapon_muzzle = carried["muzzle"]
	model.face_cover = face_cover
	add_child(model)
	if disguised():
		dress_as_them()
	else:
		var gear := Campaign.deployment_equipment if field_mode and Campaign.equipment_active(Campaign.deployment_equipment) else ""
		model.casual = not Campaign.owns_equipment("suit")
		model.build(TEE if model.casual else SUIT, JEANS if model.casual else TROUSERS, gear)
	model.merge_still_parts()
	if not model.merge_parts:
		model.skin_still_parts(true)
	add_contour()
	# Or the first time he goes down costs a long frame.
	if field_mode:
		CorpseBake.warm(model)

# The same man, in the cut and colours of the one he took them from.
func dress_as_them() -> void:
	# The staff jacket goes on over his own face.
	if Disguise.is_staff(disguise):
		model.build(disguise["uniform"], disguise["trousers"])
		return
	var kind := str(disguise["kind"])
	var rank := str(disguise["rank"])
	model.look = "guard"
	model.role = kind
	model.rank = rank
	model.own_colouring = true
	model.merge_parts = true
	model.vest_tint = disguise["vest"]
	model.cap_tint = disguise["cap"]
	model.plate_tint = disguise["plate"]
	model.build(disguise["uniform"], disguise["trousers"])
	match kind:
		"police":
			model.add_police()
		"swat":
			model.add_swat()
		"soldier", "gunner", "sniper", "rocketeer", "juggernaut":
			model.add_soldier()
		_:
			model.add_rank(rank)

# What the agent is doing to be heard and seen, in words and a colour.
static func stance_text(is_crouched: bool, is_running: bool, in_cover: bool) -> String:
	if in_cover:
		return "IN COVER"
	if is_crouched:
		return "SNEAKING · quiet, hard to spot"
	if is_running:
		return "RUNNING · LOUD"
	return "STANDING"

func refresh_stance(is_running: bool) -> void:
	stance_label.text = stance_text(crouched, is_running, cover_active)
	if dashing():
		stance_label.text = "DASHING · low, not silent"
	if wounded():
		stance_label.text += " · " + wound_text()
	var tint := FieldHud.AMBER if is_running else (FieldHud.ACCENT if crouched or cover_active else FieldHud.MUTED)
	stance_label.add_theme_color_override("font_color", tint)

# Only the player gets the edge highlight; guards must still hide in the dark.
func add_contour() -> void:
	var contour := ShaderMaterial.new()
	contour.shader = preload("res://scripts/contour.gdshader")
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = contour

func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if field_mode and event.physical_keycode == KEY_R and TouchControls.engaged():
			combat.request_reload()
		elif field_mode and event.physical_keycode == KEY_C and TouchControls.engaged():
			cover_requested = true
		elif field_mode and event.physical_keycode == KEY_SHIFT and TouchControls.engaged():
			dash_requested = true
		elif field_mode and event.physical_keycode == KEY_V and TouchControls.engaged():
			sneak_latched = not sneak_latched
		elif event.physical_keycode == KEY_Q:
			# He picks what he sees, borrowed or not.
			shoulder *= -1.0 if not borrowed_shoulder else 1.0
			borrowed_shoulder = false
		elif field_mode and event.physical_keycode == KEY_H:
			toggle_holster()
		elif field_mode and event.physical_keycode == KEY_J:
			change_face()
		elif field_mode and event.physical_keycode == KEY_L:
			toggle_torch()
		elif field_mode and event.physical_keycode == KEY_P:
			binoculars.toggle()
		elif event.physical_keycode == KEY_F1:
			toggle_help()
		elif field_mode and event.physical_keycode == KEY_X and TouchControls.engaged():
			cycle_weapon()
		elif field_mode and event.physical_keycode == KEY_B and TouchControls.engaged():
			use_dressing()
		elif field_mode and event.physical_keycode == KEY_Z and TouchControls.engaged():
			cycle_gear()
	elif event is InputEventKey and not event.pressed and field_mode and event.physical_keycode == KEY_F:
		if TouchControls.engaged():
			distraction_requested = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE and field_mode:
		binoculars.toggle()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if binoculars != null and binoculars.up:
			# A click puts the glasses away; it does not fire.
			binoculars.lower()
		elif not TouchControls.engaged():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif field_mode and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			combat.request_shot()
		elif field_mode and controls_enabled and not weapon_drawn and not dragging and health > 0 and str(combat.get("weapon_id")) != Weapons.UNARMED:
			# A click with the gun put away only takes it out.
			toggle_holster()
		elif field_mode:
			hip_fire()
	elif event is InputEventMouseMotion and TouchControls.engaged():
		var sensitivity := SENSITIVITY * GameSettings.look_sensitivity * (0.65 if field_mode and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) else 1.0)
		# Through glass the same hand movement covers far less ground.
		if (aiming or glassing()) and camera.fov < CAMERA_AIM_FOV:
			sensitivity *= camera.fov / CAMERA_AIM_FOV
		# Looking is applied once per physics tick so the interpolated body and
		# camera turn in even steps instead of whatever the event timing gives.
		pending_yaw -= event.relative.x * sensitivity
		pending_pitch -= event.relative.y * sensitivity * (-1.0 if GameSettings.invert_look else 1.0)

# Looking through the field glasses.
func glassing() -> bool:
	return binoculars != null and binoculars.up

func apply_pending_look() -> void:
	if pending_yaw != 0.0:
		rotate_y(pending_yaw)
		pending_yaw = 0.0
	if pending_pitch != 0.0:
		pivot.rotation.x = clampf(pivot.rotation.x + pending_pitch, PITCH_MIN, PITCH_MAX)
		pending_pitch = 0.0

# Looking must not wait for the next tick: mouse movement not yet given to the
# body is added here, so the picture turns on the very next frame.
func place_view(origin: Vector3) -> void:
	if not is_instance_valid(view) or not view.is_inside_tree():
		return
	var yaw := Basis(Vector3.UP, pending_yaw) * global_transform.basis.orthonormalized()
	var pitch := clampf(pivot.rotation.x + pending_pitch, PITCH_MIN, PITCH_MAX)
	view.global_transform = Transform3D(yaw * Basis(Vector3.RIGHT, pitch), origin + yaw * pivot.position)

func _process(delta: float) -> void:
	if fallen:
		death_view(delta)
	else:
		place_view(get_global_transform_interpolated().origin)
		var turn := recoil.advance(delta)
		advance_sway(delta)
		camera.rotation = Vector3(turn.x, turn.y, 0.0) + aim_sway()

func advance_sway(delta: float) -> void:
	var sighting := aiming and is_instance_valid(combat)
	sway_part = move_toward(sway_part, 1.0 if sighting else 0.0, delta * 1.5)
	sway_clock = sway_clock + delta if sway_part > 0.0 else 0.0

# How far the sights stray now, in radians: the hand on this kind of gun, lower
# from a crouch, worse on the move and with a holed arm.
func sway_amount() -> float:
	var amount := Progress.sway(Weapons.kind_of(str(combat.get("weapon_id"))))
	if Vector2(velocity.x, velocity.z).length() > 0.3:
		amount *= SWAY_MOVING
	if arm_wounded:
		amount += SWAY_WOUNDED
	if daze > 0.0:
		amount *= 1.0 + (DAZE_SWAY - 1.0) * daze / DAZE_SECONDS
	return amount * (0.5 if crouched else 1.0)

func aim_sway() -> Vector3:
	if sway_part <= 0.0 or not is_instance_valid(combat):
		return Vector3.ZERO
	var reach := sway_amount() * sway_part
	return Vector3(sin(sway_clock * 2.3) * 0.7 * reach, sin(sway_clock * 1.15) * reach, 0.0)

# Where the body is: the hips once it is falling, else about waist height.
func body_spot() -> Vector3:
	var hips: Node3D = null
	if model.ragdoll != null and is_instance_valid(model.ragdoll):
		hips = model.ragdoll.get_node_or_null("hips") as Node3D
	return hips.global_position if hips != null else global_position + Vector3(0, 0.5, 0)

# Back and up, turning slowly round him. The spring arm keeps it out of walls.
func death_view(delta: float) -> void:
	death_clock += delta
	death_focus = death_focus.lerp(body_spot(), 1.0 - exp(-4.0 * delta))
	var ease := smoothstep(0.0, 1.8, death_clock)
	var turn := Basis(Vector3.UP, death_yaw + death_clock * 0.16) * Basis(Vector3.RIGHT, lerpf(-0.2, -0.7, ease))
	view.global_transform = Transform3D(turn, death_focus + Vector3(0, 0.3, 0))
	boom.spring_length = lerpf(boom.spring_length, 3.4, 1.0 - exp(-3.0 * delta))
	camera.fov = lerpf(camera.fov, 62.0, 1.0 - exp(-3.0 * delta))

# The round that ends it, travelling along "incoming_world".
func go_down(incoming_world: Vector3) -> void:
	if fallen:
		return
	fallen = true
	aiming = false
	velocity = Vector3.ZERO
	death_clock = 0.0
	death_yaw = global_rotation.y + 0.6
	death_focus = global_position + Vector3(0, 1.2, 0)
	# His own capsule would fling the falling limbs off him.
	collision_layer = 0
	advance_torch()
	# The dead read no gauges.
	field_hud.hide()
	if combat != null:
		combat.get_node("CombatHud").hide()
	# No edge highlight on a body.
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = null
	var travel := model.global_transform.basis.inverse() * incoming_world
	model.begin_collapse(Vector2(travel.x, travel.z), int(absf(global_position.x * 13.0 + global_position.z * 7.0)))
	get_parent().get_node("Mission").call("agent_incapacitated")

func _physics_process(delta: float) -> void:
	apply_pending_look()
	damage_flash = move_toward(damage_flash, 0.0, delta * 1.8)
	damage_overlay.color.a = damage_flash
	fade_graze(delta)
	fade_dazzle(delta)
	var fear := ScreenGrade.distress_for(health, maximum_health) if field_mode and health > 0 else 0.0
	distress = move_toward(distress, fear, delta * 1.5)
	screen_grade.set_distress(distress)
	if fallen:
		model.advance_collapse(delta)
		return
	if vaulting():
		advance_vault(delta)
		return
	var axes := Vector2.ZERO
	aiming = raise_weapon(field_mode and controls_enabled and TouchControls.engaged() and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))
	advance_hip(delta)
	if controls_enabled and TouchControls.engaged():
		axes = Vector2(
			float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))
		).limit_length()
		if TouchControls.active:
			axes = (axes + TouchControls.move).limit_length()
		axes = (axes + Gamepad.move).limit_length()
	refresh_weight(delta)
	advance_distraction_feedback(delta)
	advance_cover_feedback(delta)
	advance_lure_marker(delta)
	if distraction_requested:
		distraction_requested = false
		if TouchControls.engaged():
			use_distraction()
	update_cover()
	if sneak_latched and Input.is_physical_key_pressed(KEY_SHIFT):
		sneak_latched = false
	var captured := TouchControls.engaged()
	update_stance(controls_enabled and (tuck_left > 0.0 or dashing() or cover_active and not aiming and not cover_tall or ((captured and Input.is_physical_key_pressed(KEY_CTRL)) or sneak_latched)), delta)
	var sprint := Input.is_physical_key_pressed(KEY_SHIFT) and not crouched and can_sprint()
	if field_mode and is_instance_valid(stance_label):
		refresh_stance(sprint and Vector2(velocity.x, velocity.z).length() > WALK_SPEED * Progress.pace() + 0.2)
	var speed := crouch_speed if crouched else (2.0 if aiming else (sprint_speed if sprint else WALK_SPEED))
	if dragging:
		speed = minf(speed, preload("res://scripts/body_drag.gd").DRAG_SPEED * Progress.drag_factor())
	if strangling != null:
		speed = 0.0
	daze = maxf(0.0, daze - delta)
	speed *= mobility() * Progress.pace() * (DAZE_PACE if daze > 0.0 else 1.0)
	var direction := transform.basis * Vector3(axes.x, 0, axes.y)
	if cover_active:
		back_off = back_off + delta if peek_side == 0.0 and direction.length_squared() > 0.25 and direction.normalized().dot(cover_normal) > 0.7 else 0.0
		if back_off >= BACK_OFF_SECONDS:
			leave_cover()
	var tuck := advance_tuck(direction, delta)
	if tuck != Vector3.ZERO:
		direction = tuck.normalized()
	var dash := advance_dash(direction, delta)
	if dash != Vector3.ZERO:
		direction = dash.normalized()
		tuck = dash
	advance_peek()
	if cover_active:
		direction = direction.slide(cover_normal)
		# At the end of a wall he stops; he does not wander out past it.
		if cover_tall and peek_side == 0.0:
			var way := direction.dot(cover_right())
			if absf(way) > 0.1 and not wall_behind(cover_right() * signf(way) * 0.2):
				direction = Vector3.ZERO
				velocity.x = 0.0
				velocity.z = 0.0
		var lateral_velocity := Vector3(velocity.x, 0, velocity.z).slide(cover_normal)
		velocity.x = lateral_velocity.x
		velocity.z = lateral_velocity.z
		speed = minf(speed, 1.65)
	var planar := planar_step(Vector2(velocity.x, velocity.z), Vector2(direction.x, direction.z) * speed, delta)
	velocity.x = planar.x
	velocity.z = planar.y
	if tuck != Vector3.ZERO:
		velocity.x = tuck.x
		velocity.z = tuck.z
	elif peek_side != 0.0:
		var out := ((peek_goal if aiming else peek_home) - global_position) * Vector3(1, 0, 1)
		var step := out * minf(12.0, PEEK_SPEED / maxf(out.length(), 0.001))
		velocity.x = step.x
		velocity.z = step.z
	elif cover_active and back_off <= 0.0 and cover_gap > 0.02:
		# Taken from a step off, he closes up until his shoulder is on it.
		var close := -cover_normal * minf(2.4, cover_gap * 9.0)
		velocity.x += close.x
		velocity.z += close.z
	if not is_on_floor():
		velocity.y -= 9.8 * delta
		air_time += delta
	else:
		velocity.y = 0.0
	var jump_held := controls_enabled and captured and Input.is_physical_key_pressed(KEY_SPACE)
	jump_queued = JUMP_BUFFER if jump_held and not jump_was_held else maxf(0.0, jump_queued - delta)
	# Over the top from cover, if there is somewhere to come down.
	if jump_held and not jump_was_held and cover_active and not aiming and not dragging and leg_wounds < HitZones.MAX_LEG_WOUNDS:
		var landing := over_spot()
		if landing != Vector3.INF and vault(landing, 0.65):
			jump_queued = 0.0
			jump_was_held = true
			return
	var footing := is_on_floor() or (air_time <= COYOTE_TIME and velocity.y <= 0.0)
	if jump_queued > 0.0 and footing and not jump_blocked():
		velocity.y = JUMP_SPEED * lerpf(0.75, 1.0, mobility())
		air_time = 0.0
		jump_queued = 0.0
	jump_was_held = jump_held
	move_and_slide()
	if is_on_floor() and air_time > 0.0:
		if air_time >= LANDING_MIN_AIR and field_mode:
			Earshot.emit(get_parent(), global_position, Earshot.SPRINT * (1.0 - Inventory.noise_cut()) * Progress.noise_factor())
			play_cue("step1", 0.9 * (1.0 - Inventory.noise_cut()))
			Effects.dust(get_parent(), global_position)
			landing_dip = LANDING_DIP * clampf(air_time / 0.6, 0.4, 1.0)
		air_time = 0.0
	if cover_active and peek_side == 0.0 and not cover_contact():
		leave_cover()
	if dragging and haul_at != Vector3.INF:
		var behind := global_transform.basis.inverse() * (haul_at - global_position)
		if Vector2(behind.x, behind.z).length() > 0.05:
			model.rotation.y = lerp_angle(model.rotation.y, atan2(-behind.x, -behind.z), 1.0 - exp(-10.0 * delta))
	elif aiming or (hip_left > 0.0 and not blind_firing()):
		model.rotation.y = lerp_angle(model.rotation.y, 0.0, 1.0 - exp(-(32.0 if hip_left > 0.0 else 22.0) * delta))
	elif cover_active:
		var local_wall := transform.basis.inverse() * cover_normal
		# He faces the way he is edging along, and stays that way when he stops.
		var along := direction.dot((-cover_normal).rotated(Vector3.UP, -PI * 0.5))
		if absf(along) > 0.3:
			cover_side = signf(along)
		if blind_firing() and cover_tall:
			cover_side = blind_side
		model.cover_side = cover_side
		model.wall_way = model.global_basis.orthonormalized().inverse() * -cover_normal
		model.rotation.y = lerp_angle(model.rotation.y, cover_visual_yaw(local_wall, cover_side), 1.0 - exp(-10.0 * delta))
	elif direction.length_squared() > 0.01:
		var local_direction := transform.basis.inverse() * direction
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-local_direction.x, -local_direction.z), 1.0 - exp(-18.0 * delta))
	if kick_left > 0.0:
		kick_left -= delta
		var toward := global_transform.basis.inverse() * (kick_at - global_position)
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-toward.x, -toward.z), 1.0 - exp(-30.0 * delta))
	if face_left > 0.0:
		face_left -= delta
		var there := global_transform.basis.inverse() * (face_at - global_position)
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-there.x, -there.z), 1.0 - exp(-24.0 * delta))
	model.strangling = strangling != null
	advance_torch()
	var actual_motion := get_real_velocity()
	var planar_motion := Vector3(actual_motion.x, 0.0, actual_motion.z)
	var actual_speed := planar_motion.length()
	advance_sprint_noise(delta, actual_speed)
	update_camera_shoulder(delta)
	var framing := camera_framing(aiming, sprint and controls_enabled and not cover_active and TouchControls.engaged(), actual_speed, sprint_speed, crouched, cover_active)
	var camera_blend := 1.0 - exp(-15.0 * delta)
	# A scoped weapon narrows the view far past the ordinary sights.
	if aiming:
		framing.y = float(Weapons.definition(Inventory.active_weapon()).get("scope_fov", framing.y))
	if glassing():
		framing = Vector2(0.0, Binoculars.FOV)
	boom.spring_length = lerpf(boom.spring_length, framing.x, camera_blend)
	camera.fov = lerpf(camera.fov, framing.y, camera_blend)
	advance_flinch(delta)
	# Use the model's orientation, not the camera or requested input.
	var local_motion := model.global_transform.basis.inverse() * planar_motion
	var reloading := is_instance_valid(combat) and bool(combat.call("changing_magazine")) and controls_enabled
	var reload_progress := float(combat.call("reload_progress")) if reloading else 0.0
	# Blind fire keeps him down: only the gun arm goes over the top, or round the end.
	model.blind_firing = blind_firing()
	model.blind_round = model.blind_firing and cover_tall
	if model.blind_round:
		model.edge_way = model.global_basis.orthonormalized().inverse() * (cover_right() * blind_side)
	model.peek_lean = signf(peek_goal.direction_to(peek_home).dot(-global_basis.x)) if peek_side != 0.0 else 0.0
	model.animate_pose(delta, actual_speed, crouched, aiming or (hip_left > 0.0 and not model.blind_firing), reloading, Vector2(local_motion.x, local_motion.z), cover_active, Vector2(planar_motion.x, planar_motion.z), reload_progress)
	advance_footsteps(actual_speed)
	place_view(global_position)

# Ground speed eases towards the wanted velocity as one vector, so a change of
# direction swings round instead of cutting each axis on its own. Starting is a
# touch slower than stopping, which gives the body some weight; the linear floor
# makes sure it settles instead of trailing off for ever.
static func planar_step(current: Vector2, wanted: Vector2, delta: float) -> Vector2:
	var starting := wanted.length_squared() > current.length_squared()
	var rate := START_EASE if starting else STOP_EASE
	var gap := wanted - current
	var step := gap * (1.0 - exp(-rate * delta))
	var floor_step := ACCELERATION * 0.5 * delta
	if step.length() < floor_step:
		step = gap.limit_length(floor_step)
	return current + step

# The character faces the obstacle with a modest shoulder bias. This is purely
# visual: neither the collision body nor the aiming/camera direction rotates.
static func cover_visual_yaw(local_normal: Vector3, side: float) -> float:
	var normal := Vector2(local_normal.x, local_normal.z)
	if normal.length_squared() < 0.001:
		return 0.0
	return atan2(normal.x, normal.y) - signf(side) * COVER_SIDE_ON

# The camera opens up slightly only during actual sprint movement.
# Aim always wins, and a blocked sprint does not widen the camera.
static func camera_framing(is_aiming: bool, is_sprinting: bool, actual_speed: float, top_speed: float, is_crouched := false, in_cover := false) -> Vector2:
	if is_aiming:
		return Vector2(CAMERA_AIM_DISTANCE, CAMERA_AIM_FOV)
	if in_cover:
		return Vector2(CAMERA_COVER_DISTANCE, CAMERA_COVER_FOV)
	if is_crouched:
		return Vector2(CAMERA_CROUCH_DISTANCE, CAMERA_CROUCH_FOV)
	var weight := 0.0
	if is_sprinting:
		weight = clampf((actual_speed - WALK_SPEED) / maxf(top_speed - WALK_SPEED, 0.01), 0.0, 1.0)
	return Vector2(lerpf(CAMERA_WALK_DISTANCE, CAMERA_SPRINT_DISTANCE, weight), lerpf(CAMERA_WALK_FOV, CAMERA_SPRINT_FOV, weight))

static func camera_shoulder_offset(side: float, is_aiming: bool, is_crouched: bool, in_cover: bool) -> float:
	var distance := CAMERA_WALK_SHOULDER
	if in_cover:
		distance = CAMERA_COVER_SHOULDER
	elif is_aiming:
		distance = CAMERA_AIM_SHOULDER
	elif is_crouched:
		distance = CAMERA_CROUCH_SHOULDER
	return signf(side) * distance

# Whether the camera would see past the level from over that shoulder.
func shoulder_open(side: float) -> bool:
	var space := get_world_3d().direct_space_state
	var basis := global_transform.basis.orthonormalized()
	var origin := global_position + Vector3(0, pivot.position.y, 0)
	var over := origin + basis.x * camera_shoulder_offset(side, aiming, crouched, cover_active)
	var forward := -(basis * Basis(Vector3.RIGHT, pivot.rotation.x)).z
	var skip: Array[RID] = [get_rid()]
	for group in ["field_security", "civilians"]:
		for body in get_tree().get_nodes_in_group(group):
			skip.append((body as CollisionObject3D).get_rid())
	for line in [[origin, over], [over - forward * CAMERA_AIM_DISTANCE * 0.6, over + forward * SHOULDER_LOOK]]:
		var query := PhysicsRayQueryParameters3D.create(line[0], line[1])
		query.collision_mask = collision_mask
		query.exclude = skip
		if not space.intersect_ray(query).is_empty():
			return false
	return true

func choose_shoulder(delta: float) -> void:
	# Cover has its own tucked framing, and walking about needs no swapping.
	if not aiming or cover_active:
		borrowed_shoulder = false
		return
	if not borrowed_shoulder:
		if not shoulder_open(shoulder) and shoulder_open(-shoulder):
			borrowed_shoulder = true
			shoulder_clear_for = 0.0
		return
	# Back to his own side once it has stayed clear for a moment.
	shoulder_clear_for = shoulder_clear_for + delta if shoulder_open(shoulder) else 0.0
	if shoulder_clear_for >= SHOULDER_RETURN:
		borrowed_shoulder = false

func update_camera_shoulder(delta: float) -> void:
	# The spring arm handles rear clearance; independently check the lateral pivot.
	# Aim outside cover opens the shoulder; inside cover keep it near the body.
	choose_shoulder(delta)
	var target := camera_shoulder_offset(-shoulder if borrowed_shoulder else shoulder, aiming, crouched, cover_active)
	var desired := lerpf(pivot.position.x, target, 1.0 - exp(-15.0 * delta))
	var origin := global_position + Vector3(0, pivot.position.y, 0)
	var offset := global_transform.basis.x * desired
	if offset.length_squared() > 0.0001:
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(origin, origin + offset)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var point: Vector3 = hit.get("position")
			desired = signf(desired) * maxf(0.0, origin.distance_to(point) - 0.15)
		# A center ray can miss a nearby corner that clips the camera sphere.
		var sweep := PhysicsShapeQueryParameters3D.new()
		sweep.shape = boom.shape
		sweep.transform = Transform3D(Basis.IDENTITY, origin)
		sweep.motion = global_transform.basis.x * desired
		sweep.exclude = [get_rid()]
		sweep.collision_mask = query.collision_mask
		sweep.margin = 0.02
		if sweep.motion.length_squared() > 0.0001:
			var fractions := space.cast_motion(sweep)
			if fractions.size() == 2:
				desired *= clampf(fractions[0], 0.0, 1.0)
	pivot.position.x = desired

func update_cover() -> void:
	if not field_mode or not controls_enabled:
		leave_cover()
		cover_requested = false
		dash_requested = false
		return
	if cover_requested:
		cover_requested = false
		if cover_active or tuck_left > 0.0 or dashing():
			leave_cover()
		else:
			var origin := global_position + Vector3(0, 0.75, 0)
			var forward := -global_transform.basis.z
			var query := PhysicsRayQueryParameters3D.create(origin, origin + forward * COVER_REACH)
			query.exclude = [get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(query)
			var obstacle := hit.get("collider") as StaticBody3D
			var tall := is_instance_valid(obstacle) and not ray_hit(origin + Vector3(0, TALL_AT - 0.75, 0), forward * COVER_REACH).is_empty()
			if is_instance_valid(obstacle) and (tall or obstacle.is_in_group("low_cover")):
				var normal: Vector3 = hit.get("normal", Vector3.ZERO)
				normal.y = 0.0
				if normal.length_squared() > 0.5:
					var at: Vector3 = hit.get("position")
					if origin.distance_to(at) <= COVER_CLOSE:
						settle_into_cover(obstacle, normal.normalized())
					else:
						tuck_body = obstacle
						tuck_normal = normal.normalized()
						tuck_to = Vector3(at.x, global_position.y, at.z) + tuck_normal * COVER_STAND
						tuck_left = TUCK_SECONDS
			if not cover_active and tuck_left <= 0.0:
				show_cover_feedback()
	if dash_requested:
		dash_requested = false
		# Asked to run from cover, looking at more of it.
		if cover_active and not aiming and not start_dash() and not dash_target().is_empty():
			show_cover_feedback("NO WAY ACROSS")
	if cover_active:
		if peek_side == 0.0 and not cover_contact():
			var gone := Breakables.broken(cover_body)
			leave_cover()
			if gone:
				show_cover_feedback("COVER GONE")
		elif cover_feedback_remaining <= 0.0:
			# Looking for somewhere to go is a few rays: not worth casting every frame.
			dash_check -= get_physics_process_delta_time()
			if dash_check <= 0.0:
				dash_check = 0.15
				dash_seen = not dash_target().is_empty()
				over_seen = not cover_tall and over_spot() != Vector3.INF
			var hint := "IN COVER | RMB lean out · LMB blind fire · " if cover_tall else "IN COVER | RMB aim · LMB blind fire · "
			if over_seen:
				hint += "Space over · "
			hint += "Shift dash across · C exit" if dash_seen else "C exit"
			var short := "IN COVER · run to dash" if dash_seen else "IN COVER"
			cover_label.text = short if TouchControls.active else hint
			cover_label.modulate = Color.WHITE
	elif cover_feedback_remaining <= 0.0:
		cover_label.text = ""

# Cover worth crossing to, where he is looking: {body, normal, spot}, or empty.
func dash_target() -> Dictionary:
	if not cover_active or not is_inside_tree():
		return {}
	var origin := global_position + Vector3(0, 0.75, 0)
	var ahead := -global_transform.basis.z
	var space := get_world_3d().direct_space_state
	for turn: float in DASH_LOOK:
		var way := ahead.rotated(Vector3.UP, deg_to_rad(turn))
		var query := PhysicsRayQueryParameters3D.create(origin, origin + way * DASH_REACH)
		# He can see over what is low, not through what is tall.
		query.exclude = [get_rid()]
		if not cover_tall and is_instance_valid(cover_body):
			query.exclude = [get_rid(), cover_body.get_rid()]
		var hit := space.intersect_ray(query)
		var obstacle := hit.get("collider") as StaticBody3D
		if not is_instance_valid(obstacle) or obstacle == cover_body:
			continue
		var at: Vector3 = hit["position"]
		var normal: Vector3 = hit["normal"]
		normal.y = 0.0
		if origin.distance_to(at) < DASH_NEAR or normal.length_squared() < 0.5 or normal.normalized().dot(-way) < 0.2:
			continue
		if not obstacle.is_in_group("low_cover") and ray_hit(origin + Vector3(0, TALL_AT - 0.75, 0), way * DASH_REACH).is_empty():
			continue
		normal = normal.normalized()
		return {"body": obstacle, "normal": normal, "spot": Vector3(at.x, global_position.y, at.z) + normal * COVER_STAND}
	return {}

func dashing() -> bool:
	return not dash_route.is_empty()

# Sets off for the cover he is looking at. False if there is none to go to.
func start_dash() -> bool:
	var target := dash_target()
	if target.is_empty():
		return false
	var spot: Vector3 = target["spot"]
	var path: Array[Vector3] = NavGrid.for_level(get_parent()).way(global_position, spot)
	if path.is_empty():
		return false
	if path.back().distance_to(spot) < 0.8:
		path[path.size() - 1] = spot
	else:
		path.append(spot)
	var length := 0.0
	var from := global_position
	for point in path:
		length += from.distance_to(point)
		from = point
	if length > global_position.distance_to(spot) * DASH_DETOUR + 1.5:
		return false
	leave_cover()
	dash_route = path
	dash_body = target["body"]
	dash_normal = target["normal"]
	dash_left = length / (DASH_SPEED * 0.5) + 0.6
	return true

# Velocity for this frame of the crossing. Pulling back or raising the gun calls
# it off where he is.
func advance_dash(wanted: Vector3, delta: float) -> Vector3:
	if dash_route.is_empty():
		return Vector3.ZERO
	var gap := (dash_route[0] - global_position) * Vector3(1, 0, 1)
	while gap.length() < 0.2 and dash_route.size() > 1:
		dash_route.remove_at(0)
		gap = (dash_route[0] - global_position) * Vector3(1, 0, 1)
	dash_left -= delta
	if aiming or dash_left <= 0.0 or not is_instance_valid(dash_body) or (wanted.length_squared() > 0.25 and wanted.normalized().dot(gap.normalized()) < -0.5):
		dash_route.clear()
		return Vector3.ZERO
	if gap.length() < 0.12 or (dash_route.size() == 1 and gap.length() < COVER_CLOSE and is_on_wall()):
		dash_route.clear()
		settle_into_cover(dash_body, dash_normal)
		if not cover_contact():
			leave_cover()
		return Vector3.ZERO
	var pace := DASH_SPEED * mobility() * Progress.pace() * (DAZE_PACE if daze > 0.0 else 1.0)
	return gap.normalized() * minf(pace, gap.length() / delta)

func show_cover_feedback(text := "NO COVER NEARBY") -> void:
	cover_feedback_remaining = COVER_FEEDBACK_SECONDS
	cover_label.text = text
	cover_label.modulate = Color(1.0, 0.78, 0.40)

func advance_cover_feedback(delta: float) -> void:
	if cover_feedback_remaining <= 0.0:
		return
	cover_feedback_remaining = maxf(0.0, cover_feedback_remaining - delta)
	if cover_feedback_remaining <= 0.0 and not cover_active:
		cover_label.text = ""
		cover_label.modulate = Color.WHITE

func cover_contact() -> bool:
	if not is_instance_valid(cover_body):
		return false
	var origin := global_position + Vector3(0, 0.75, 0)
	var query := PhysicsRayQueryParameters3D.create(origin, origin - cover_normal * 1.05)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	# A long wall is built of several pieces; low cover is the one thing he chose.
	if cover_tall and hit.get("collider") is StaticBody3D:
		cover_body = hit["collider"]
	if hit.get("collider") != cover_body:
		return false
	cover_tall = not ray_hit(global_position + Vector3(0, TALL_AT, 0), -cover_normal * 1.05).is_empty()
	cover_gap = maxf(0.0, origin.distance_to(hit["position"]) - COVER_STAND)
	return true

func settle_into_cover(obstacle: StaticBody3D, normal: Vector3) -> void:
	cover_side = shoulder
	cover_body = obstacle
	cover_normal = normal
	cover_gap = 0.0
	cover_active = true
	back_off = 0.0
	peek_side = 0.0
	cover_tall = not ray_hit(global_position + Vector3(0, TALL_AT, 0), -normal * (COVER_CLOSE + 0.4)).is_empty()

func ray_hit(from: Vector3, way: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, from + way)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)

# Right of the cover as he faces it.
func cover_right() -> Vector3:
	return (-cover_normal).rotated(Vector3.UP, -PI * 0.5)

# Is there still wall in front of a spot this far along from him?
func wall_behind(offset: Vector3) -> bool:
	return not ray_hit(global_position + offset + Vector3(0, 1.0, 0), -cover_normal * (COVER_STAND + cover_gap + 0.35)).is_empty()

# How far along the wall its end is on this side, if it is within reach and
# there is room to step past it; INF otherwise.
func edge_reach(side: float, reach: float) -> float:
	var along := cover_right() * side
	for step in range(1, int(reach / 0.05) + 1):
		var distance := float(step) * 0.05
		if not wall_behind(along * distance):
			var room := ray_hit(global_position + Vector3(0, 1.0, 0), along * (distance + PEEK_OUT + body_capsule.radius))
			return distance if room.is_empty() else INF
	return INF

# The side with a corner in reach, the way he faces first; 0 if neither.
func corner_side(reach: float) -> float:
	for side: float in [cover_side, -cover_side]:
		if edge_reach(side, reach) < INF:
			return side
	return 0.0

# Aiming from behind a wall steps him out past its corner; letting go takes him back.
func advance_peek() -> void:
	if not cover_active or not cover_tall:
		return
	if peek_side == 0.0:
		if not aiming:
			return
		var side := corner_side(PEEK_REACH)
		if side == 0.0:
			show_cover_feedback("MOVE TO THE CORNER")
			return
		peek_side = side
		cover_side = side
		peek_home = global_position
		peek_goal = global_position + cover_right() * side * (edge_reach(side, PEEK_REACH) + PEEK_OUT)
		shoulder_before = shoulder
		# The camera looks over the shoulder on the open side.
		shoulder = 1.0 if (cover_right() * side).dot(global_basis.x) >= 0.0 else -1.0
	elif not aiming and ((peek_home - global_position) * Vector3(1, 0, 1)).length() < 0.08:
		end_peek()

func end_peek() -> void:
	if peek_side != 0.0:
		shoulder = shoulder_before
	peek_side = 0.0

# One step of the slide into cover: the ground velocity it wants, or zero once
# he has arrived, given up, or been pulled the other way.
func advance_tuck(wanted: Vector3, delta: float) -> Vector3:
	if tuck_left <= 0.0:
		return Vector3.ZERO
	if not is_instance_valid(tuck_body) or (wanted.length_squared() > 0.25 and wanted.normalized().dot(tuck_normal) > 0.5):
		tuck_left = 0.0
		return Vector3.ZERO
	tuck_left -= delta
	var gap := (tuck_to - global_position) * Vector3(1, 0, 1)
	if gap.length() < 0.07 or tuck_left <= 0.0:
		tuck_left = 0.0
		settle_into_cover(tuck_body, tuck_normal)
		if not cover_contact():
			leave_cover()
		return Vector3.ZERO
	return gap.normalized() * minf(TUCK_SPEED, gap.length() / delta)

# Where he lands going over what he is hiding behind, or INF if the far side is
# walled off, taken, or has no floor.
func over_spot() -> Vector3:
	if not cover_active:
		return Vector3.INF
	var space := get_world_3d().direct_space_state
	var standing := CapsuleShape3D.new()
	standing.radius = body_capsule.radius
	standing.height = 1.8
	for step in [1.3, 1.6, 1.9, 2.2, 2.5]:
		var spot: Vector3 = global_position - cover_normal * float(step)
		var over := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.45, 0), spot + Vector3(0, 1.45, 0))
		over.exclude = [get_rid()]
		if not space.intersect_ray(over).is_empty():
			return Vector3.INF
		var floor_query := PhysicsRayQueryParameters3D.create(spot + Vector3(0, 0.5, 0), spot + Vector3(0, -0.6, 0))
		floor_query.exclude = [get_rid()]
		var ground := space.intersect_ray(floor_query)
		if ground.is_empty():
			continue
		var room := PhysicsShapeQueryParameters3D.new()
		room.shape = standing
		room.transform = Transform3D(Basis.IDENTITY, Vector3(spot.x, (ground["position"] as Vector3).y + 0.95, spot.z))
		room.exclude = [get_rid()]
		if space.intersect_shape(room, 1).is_empty():
			return Vector3(spot.x, (ground["position"] as Vector3).y + 0.02, spot.z)
	return Vector3.INF

# How high the thing he is behind stands above his feet: the tallest of it
# straight across from him, since a car rises behind its near panel.
func cover_height() -> float:
	if not cover_active or not is_inside_tree():
		return 0.0
	var highest := 0.0
	for depth in [0.04, 0.12, 0.5, 0.9, 1.3]:
		var across := global_position - cover_normal * (COVER_STAND + float(depth))
		var query := PhysicsRayQueryParameters3D.create(across + Vector3(0, 2.4, 0), across + Vector3(0, 0.05, 0))
		query.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			continue
		var top := (hit["position"] as Vector3).y - global_position.y
		# A counter top or a lid is its own piece, resting on what he chose.
		if hit["collider"] == cover_body or (hit["collider"] is StaticBody3D and top <= BLIND_OVER):
			highest = maxf(highest, top)
	return highest

# Firing over the top without showing himself.
func blind_firing() -> bool:
	if not cover_active or aiming or hip_left <= 0.0:
		return false
	if cover_tall:
		return peek_side == 0.0 and edge_reach(blind_side, BLIND_REACH) < INF
	var height := cover_height()
	return height > 0.0 and height <= BLIND_OVER

# The point his rounds leave from: the hand, when it is round the corner.
func muzzle_point() -> Vector3:
	if cover_tall and blind_firing():
		return global_position + cover_right() * blind_side * (edge_reach(blind_side, BLIND_REACH) + 0.14) + Vector3(0, muzzle_height(), 0)
	return global_position + Vector3(0, muzzle_height(), 0)

# How high his rounds leave from.
func muzzle_height() -> float:
	return maxf(eye_height(), cover_height() + BLIND_CLEAR) if blind_firing() and not cover_tall else eye_height()

func leave_cover() -> void:
	end_peek()
	cover_tall = false
	tuck_left = 0.0
	dash_route.clear()
	dash_seen = false
	dash_check = 0.0
	back_off = 0.0
	cover_active = false
	cover_body = null
	cover_normal = Vector3.ZERO
	if is_instance_valid(cover_label):
		cover_label.text = ""
		cover_label.modulate = Color.WHITE

func update_stance(want_crouch: bool, delta: float) -> void:
	if want_crouch:
		crouched = true
	elif crouched and can_stand():
		crouched = false
	var height := CROUCH_HEIGHT if crouched else STAND_HEIGHT
	if not is_equal_approx(body_capsule.height, height):
		body_capsule.height = height
		body_collider.position.y = height * 0.5
	var blend := 1.0 - exp(-12.0 * delta)
	landing_dip = lerpf(landing_dip, 0.0, 1.0 - exp(-7.0 * delta))
	pivot.position.y = lerpf(pivot.position.y, (1.02 if crouched else 1.63) - landing_dip, blend)

func can_stand() -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = body_capsule.radius
	shape.height = STAND_HEIGHT - CROUCH_HEIGHT + shape.radius * 2.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0, (STAND_HEIGHT + CROUCH_HEIGHT) * 0.5 - shape.radius, 0))
	query.exclude = [get_rid()]
	query.collision_mask = collision_mask
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func mobility() -> float:
	return HitZones.leg_mobility(leg_wounds)

# Not while the sights are up, and only with a hand free.
func toggle_holster() -> void:
	if not controls_enabled or aiming or dragging or health <= 0:
		return
	weapon_drawn = not weapon_drawn
	play_cue("holster")

# A torch taken off a guard. It lights his way and gives him away: nobody
# carrying one is hidden by the dark.
var torch_on := false
var torch: GuardTorch

func toggle_torch() -> bool:
	if not controls_enabled or health <= 0 or (not torch_on and Inventory.torches() <= 0):
		return false
	torch_on = not torch_on
	if torch == null:
		torch = GuardTorch.new()
		add_child(torch)
		# His own is what he sees by, seen from behind: it needs more than a guard's.
		torch.light.light_energy = 18.0
		torch.light.spot_angle += 6.0
		torch.light.spot_attenuation = 0.4
	play_cue("latch", 0.5)
	advance_torch()
	return true

# Held out in the free hand, pointing the way he faces; on his sights when aiming.
func advance_torch() -> void:
	if torch_on and (Inventory.torches() <= 0 or health <= 0):
		torch_on = false
	var showing := torch_on and not dragging
	model.torch_out = showing
	model.hauling = dragging
	if torch == null:
		return
	torch.lit = showing
	torch.visible = showing
	if not showing:
		return
	var ahead := -(camera.global_transform.basis.z if aiming else model.global_transform.basis.z)
	if not aiming:
		ahead = (ahead + Vector3.DOWN * 0.22).normalized()
	var hand := model.torch_hand()
	var chest := Vector3(global_position.x, hand.y, global_position.z)
	var lens := hand + Vector3(ahead.x, 0.0, ahead.z).normalized() * 0.12
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(chest, lens)
	query.exclude = [get_rid()]
	var near := space.intersect_ray(query)
	if not near.is_empty():
		lens = (near["position"] as Vector3).move_toward(chest, 0.05)
	torch.global_transform = Transform3D(Basis.looking_at(ahead), lens)
	query = PhysicsRayQueryParameters3D.create(lens, lens + ahead * GuardTorch.REACH)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	torch.length = GuardTorch.REACH if hit.is_empty() else maxf(0.4, lens.distance_to(hit["position"]))
	# The axis dips to the floor a few paces out, but the beam's upper half goes
	# on: what it lets him see ends at a wall, not at that spot.
	var level_ahead := Vector3(ahead.x, 0.0, ahead.z).normalized()
	query = PhysicsRayQueryParameters3D.create(lens, lens + level_ahead * GuardTorch.REACH)
	query.exclude = [get_rid()]
	var wall := space.intersect_ray(query)
	torch.throw = GuardTorch.REACH if wall.is_empty() else lens.distance_to(wall["position"])
	# Down the sights the cone would fog the view.
	torch.beam.visible = not aiming
	torch.beam.scale = Vector3.ONE * torch.length
	# Reaching well past where it lands, or the range fade eats the pool of light.
	torch.light.spot_range = maxf(torch.length * 1.6 + 2.0, torch.throw + 3.0)

# Nothing fires from the holster: asking for the sights draws the gun first, and
# they only come up once it is in the hand.
func raise_weapon(wanted: bool) -> bool:
	# Both hands are on the wire.
	if strangling != null:
		model.drawn = false
		return false
	if wanted:
		weapon_drawn = true
	model.drawn = weapon_drawn and (not dragging or wanted)
	return wanted and (str(combat.get("weapon_id")) == Weapons.UNARMED or model.gun_ready())

# Click without aiming: quick and wild, for a man met round a corner. Army
# weapons are too much to loose off like that.
func hip_fire() -> bool:
	if not field_mode or not controls_enabled or not weapon_drawn or health <= 0 or fallen or dragging or strangling != null or vaulting():
		return false
	if str(combat.get("weapon_id")) == Weapons.UNARMED or bool(combat.call("heavy_held")) or not model.gun_ready():
		return false
	if cover_active and cover_tall and not aiming and peek_side == 0.0:
		var side := corner_side(BLIND_REACH)
		if side == 0.0:
			show_cover_feedback("MOVE TO THE CORNER")
			return false
		blind_side = side
	hip_left = HIP_SECONDS
	combat.call("request_shot")
	return true

# The gun stays out while an automatic is still firing from there.
func advance_hip(delta: float) -> void:
	hip_left = maxf(0.0, hip_left - delta)
	if hip_left <= 0.0:
		return
	if aiming or not weapon_drawn or dragging:
		hip_left = 0.0
	elif bool((combat.get("weapon") as Dictionary).get("auto", false)) and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		hip_left = HIP_SECONDS

func vaulting() -> bool:
	return vault_elapsed >= 0.0

func vault(to: Vector3, seconds: float) -> bool:
	if vaulting() or fallen or dragging:
		return false
	if cover_active:
		leave_cover()
	vault_from = global_position
	vault_to = to
	vault_length = maxf(seconds, 0.1)
	vault_elapsed = 0.0
	measure_vault()
	velocity = Vector3.ZERO
	aiming = false
	act_openly(seconds)
	play_cue("step1", 0.6)
	return true

# Finds how high the thing in the way stands and where a hand goes on it: the
# near edge of whatever is highest between here and there.
func measure_vault() -> void:
	var tops: Array[Vector3] = []
	var highest := 0.0
	var space := get_world_3d().direct_space_state
	for step in range(1, 12):
		var at := vault_from.lerp(vault_to, step / 12.0)
		var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, vault_from.y + 1.45, at.z), Vector3(at.x, vault_from.y + 0.1, at.z))
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			tops.append(hit["position"])
			highest = maxf(highest, (hit["position"] as Vector3).y - vault_from.y)
	vault_rise = clampf(highest - VAULT_TUCK, VAULT_LOWEST, VAULT_RISE)
	model.vault_hand = Vector3.INF
	for top in tops:
		if top.y - vault_from.y >= highest - 0.08:
			var along := (vault_to - vault_from).normalized()
			# The left hand, a little out to its own side of the line he takes.
			model.vault_hand = top + along * 0.08 - along.cross(Vector3.UP).normalized() * 0.24
			break

func advance_vault(delta: float) -> void:
	if not vaulting():
		return
	vault_elapsed += delta
	var along := clampf(vault_elapsed / vault_length, 0.0, 1.0)
	# Up quickly and held there while he is over it.
	global_position = vault_from.lerp(vault_to, smoothstep(0.0, 1.0, along)) + Vector3(0, pow(maxf(0.0, sin(PI * along)), 0.6) * vault_rise, 0)
	var heading := transform.basis.inverse() * (vault_to - vault_from)
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-heading.x, -heading.z), 1.0 - exp(-14.0 * delta))
	act_openly(0.3)
	model.vault_phase = along if along < 1.0 else -1.0
	model.animate_pose(delta, 0.0, true, false, false, Vector2.ZERO, false, Vector2.ZERO, 0.0)
	place_view(global_position)
	if along >= 1.0:
		global_position = vault_to
		velocity = Vector3.ZERO
		vault_elapsed = -1.0
		play_cue("step0", 0.8)

# Do something no passer-by would: for that long a public place is no cover.
func act_openly(seconds := 1.5) -> void:
	openly_remaining = maxf(openly_remaining, seconds)

func gun_showing() -> bool:
	return weapon_drawn and not dragging and is_instance_valid(combat) and str(combat.get("weapon_id")) != Weapons.UNARMED

func conspicuous() -> bool:
	if openly_remaining > 0.0 or gun_showing() or aiming or crouched or cover_active or dragging or not is_on_floor():
		return true
	if is_instance_valid(combat) and float(combat.get("reload_remaining")) > 0.0:
		return true
	return Vector2(velocity.x, velocity.z).length() > WALK_SPEED + 0.4

func in_public_zone() -> bool:
	return PublicZones.holds(get_parent(), global_position)

# Just another face: somewhere open to anyone, or dressed as one of theirs, and
# doing nothing odd either way.
func blends_in() -> bool:
	return field_mode and (in_public_zone() or disguise_serves()) and not conspicuous()

# Whether what he is wearing explains him being here.
func disguise_serves() -> bool:
	if not disguised():
		return false
	return not Disguise.is_staff(disguise) or PublicZones.any_holds(get_parent().get_meta("service_zones", []), global_position)

# Two bad legs cannot run at all.
func can_sprint() -> bool:
	return leg_wounds < HitZones.MAX_LEG_WOUNDS

# What stops a jump besides the ground: low profile, cover, a body in tow, the sights up, a ruined leg.
func jump_blocked() -> bool:
	return not field_mode or crouched or cover_active or tuck_left > 0.0 or dragging or aiming or leg_wounds >= HitZones.MAX_LEG_WOUNDS or health <= 0

func wounded() -> bool:
	return leg_wounds > 0 or arm_wounded

# Binding up wounds: dressings and first-aid kits both do it.
func clear_wounds() -> void:
	leg_wounds = 0
	arm_wounded = false
	refresh_health()

func wound_text() -> String:
	var parts: Array[String] = []
	if leg_wounds >= HitZones.MAX_LEG_WOUNDS:
		parts.append("LEGS HIT")
	elif leg_wounds > 0:
		parts.append("LEG HIT")
	if arm_wounded:
		parts.append("ARM HIT")
	return " · ".join(parts)

# Where on the screen a round travelling this way came from: up is ahead of the
# camera, down is behind it. Zero when there is no telling.
static func hit_side(view: Basis, travel: Vector3) -> Vector2:
	var back := view.inverse() * -travel
	return Vector2(back.x, back.z).normalized()

# A guard's shot sounds from where he stands.
func shot_from(at: Vector3) -> void:
	if is_instance_valid(event_audio):
		event_audio.cue_at("guard_fire", at)

func receive_damage(amount: int, incoming_world := Vector3.ZERO, zone := HitZones.Zone.TORSO) -> void:
	if not field_mode or not controls_enabled or amount <= 0:
		return
	(damage_overlay.material as ShaderMaterial).set_shader_parameter("from", hit_side(camera.global_transform.basis, incoming_world))
	if zone == HitZones.Zone.HEAD:
		# No armour covers the head. The first round there of a job only grazes:
		# badly hurt, still standing. The second ends it.
		health = 0 if head_grazed else maxi(1, health - roundi(maximum_health * HEAD_GRAZE))
		head_grazed = true
		play_cue("damage")
		damage_flash = 0.30
		refresh_health()
		if health == 0:
			go_down(incoming_world)
			return
		model.trigger_impact(Vector2(0.0, 1.0))
		graze_left = GRAZE_SECONDS
		fade_graze(0.0)
		play_cue("ringing")
		var mission := get_parent().get_node_or_null("Mission")
		if mission != null and mission.has_method("show_radio"):
			mission.call("show_radio", "AGENT / That one creased my skull. Not twice.")
		return
	if zone == HitZones.Zone.LEG:
		leg_wounds = mini(HitZones.MAX_LEG_WOUNDS, leg_wounds + 1)
	elif zone == HitZones.Zone.ARM:
		arm_wounded = true
	amount = HitZones.damage_for(zone, amount)
	# Armour takes its share of each hit, and wears where it is struck.
	var armour := Inventory.protection()
	if armour > 0.0:
		amount = maxi(1, roundi(float(amount) * (1.0 - armour)))
		Inventory.wear_vest()
	health = maxi(0, health - amount)
	var local_travel := model.global_transform.basis.inverse() * incoming_world
	model.trigger_impact(Vector2(local_travel.x, local_travel.z))
	play_cue("damage")
	damage_flash = 0.30
	refresh_health()
	if health == 0:
		go_down(incoming_world)

# Put on the next carried piece that is not already on. Wearing it is how the
# agent learns what it was worth.
func cycle_gear() -> void:
	if not field_mode or not is_instance_valid(combat):
		return
	Inventory.ensure()
	var pick := 0
	for g in Inventory.session["gear"]:
		if int(Inventory.session["worn"].get(Inventory.Worn.slot_of(str(g["id"])), 0)) != int(g["uid"]):
			pick = int(g["uid"])
			break
	if pick == 0:
		combat.call("notice", "Nothing else to put on")
		return
	Inventory.wear_gear(pick)
	combat.call("notice", "Put on: " + Inventory.gear_text(Inventory.gear_entry(pick)))
	play_cue("holster")

# Draw the next weapon being carried (the issued one first, then looted ones).
func cycle_weapon() -> void:
	if not field_mode or not is_instance_valid(combat) or float(combat.get("reload_remaining")) > 0.0:
		return
	var list: Array = Inventory.cycle_list()
	if list.size() < 2:
		combat.call("notice", "NO OTHER WEAPON CARRIED")
		return
	var at := list.find(int(Inventory.session["equipped"]))
	Inventory.equip(int(list[(at + 1) % list.size()]))
	equip_visual(Inventory.active_weapon())

# Show and ready the weapon in Inventory.active_weapon().
func equip_visual(id: String) -> void:
	combat.call("swap_weapon", id)
	var carried: Dictionary = Weapons.definition(id)
	var fitted: Dictionary = preload("res://scripts/gear.gd").effective(id, [] if Weapons.heavy(id) else Campaign.gear_fitted)
	model.change_weapon(str(carried["model"]), Weapons.support_grip(id), Weapons.blade(id), carried["muzzle"],
		str(carried["ext_model"]) if bool(fitted["extended"]) else "", bool(fitted["suppressor"]))
	play_cue("reload_done")

# Use a field dressing from what is carried.
func use_dressing() -> bool:
	if not field_mode or int(Inventory.session["dressings"]) <= 0 or (health >= maximum_health and not wounded()) or health <= 0:
		return false
	Inventory.session["dressings"] = int(Inventory.session["dressings"]) - 1
	health = mini(maximum_health, health + Inventory.DRESSING_HEAL + Progress.heal_bonus())
	clear_wounds()
	play_cue("heal")
	return true

# One footfall each time the gait cycle passes a heel strike (every half turn).
var last_step_half := 0
func advance_footsteps(actual_speed: float) -> void:
	var half := floori(model.phase / PI)
	if half == last_step_half:
		return
	last_step_half = half
	if actual_speed < 0.8 or not is_on_floor() or not is_instance_valid(event_audio):
		return
	var loudness := 0.25 if crouched else (0.55 if actual_speed < WALK_SPEED * Progress.pace() + 0.6 else 1.0)
	if dragging:
		loudness = 0.45
	event_audio.cue("step%d" % randi_range(0, 2), loudness * (1.0 - Inventory.noise_cut()), 0.06)

# A bullet cracking past makes the view jolt for a moment.
var flinch := 0.0
var flinch_clock := 0.0
const FLINCH_TIME := 0.22

# He steps inside the swing, turns to the man and drops him.
func catch_swing(at: Vector3) -> void:
	kick_at = at
	kick_left = 0.5
	daze = 0.0
	play_cue("takedown")

func daze_hit() -> void:
	if health <= 0 or fallen:
		return
	daze = DAZE_SECONDS
	flinch = FLINCH_TIME

func advance_flinch(delta: float) -> void:
	if flinch <= 0.0:
		if camera.h_offset != 0.0 or camera.v_offset != 0.0:
			camera.h_offset = 0.0
			camera.v_offset = 0.0
		return
	flinch = maxf(0.0, flinch - delta)
	flinch_clock += delta
	var strength := flinch / FLINCH_TIME
	camera.h_offset = sin(flinch_clock * 71.0) * 0.07 * strength
	camera.v_offset = cos(flinch_clock * 83.0) * 0.06 * strength

func kick_door(at: Vector3) -> void:
	kick_at = at
	kick_left = VisualRig.ACT_SECONDS["kick"]
	act_openly(1.0)
	if is_instance_valid(model):
		model.trigger_act("kick")
	if is_instance_valid(event_audio):
		event_audio.cue("takedown", 1.0)

# Turns him to something for a moment, whatever his feet are doing.
func face(at: Vector3, seconds: float) -> void:
	face_at = at
	face_left = seconds

func play_cue(key: String, loudness := 1.0) -> void:
	if key == "whiz":
		flinch = FLINCH_TIME
	if key in ["takedown", "objective"]:
		act_openly()
	if key.begins_with("fire") and is_instance_valid(model):
		var force := Weapons.kick(str(combat.get("weapon_id"))) if is_instance_valid(combat) else 0.007
		model.trigger_shot(clampf(force / 0.007, 0.8, 2.4))
	elif key == "objective" and is_instance_valid(model):
		model.trigger_act("reach")
		Effects.pickup(get_parent(), global_position + Vector3(0, 1.1, 0))
	elif key == "takedown" and is_instance_valid(model):
		model.trigger_act("lunge")
	if is_instance_valid(event_audio):
		event_audio.cue(key, loudness)

# Strong at once, then ebbing with a slow throb.
func fade_graze(delta: float) -> void:
	graze_left = maxf(0.0, graze_left - delta)
	graze_overlay.visible = graze_left > 0.0
	if graze_overlay.visible:
		var part := graze_left / GRAZE_SECONDS
		graze_overlay.modulate.a = minf(1.0, part * 1.6) * (0.85 + 0.15 * sin((GRAZE_SECONDS - graze_left) * TAU * 1.4))

# Blinded by a stun grenade: half as long if he had his back to it.
func dazzle(strength: float, at: Vector3) -> void:
	if not field_mode or not controls_enabled or health <= 0 or fallen:
		return
	var toward := (at - global_position) * Vector3(1, 0, 1)
	var looking := -camera.global_transform.basis.z * Vector3(1, 0, 1)
	if looking.normalized().dot(toward.normalized()) < -0.2:
		strength *= 0.5
	dazzle_left = maxf(dazzle_left, DAZZLE_SECONDS * strength)
	daze = maxf(daze, dazzle_left)
	flinch = FLINCH_TIME
	hip_left = 0.0
	play_cue("ringing")
	fade_dazzle(0.0)

func fade_dazzle(delta: float) -> void:
	dazzle_left = maxf(0.0, dazzle_left - delta)
	dazzle_overlay.visible = dazzle_left > 0.0
	if dazzle_overlay.visible:
		dazzle_overlay.color.a = minf(1.0, dazzle_left / 1.6) * 0.97

static func graze_vignette() -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.42, 0.72, 1.0])
	ramp.colors = PackedColorArray([Color(0.45, 0.0, 0.0, 0.0), Color(0.45, 0.0, 0.0, 0.0), Color(0.42, 0.0, 0.0, 0.72), Color(0.16, 0.0, 0.0, 0.97)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = 256
	texture.height = 144
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.12, 0.5)
	return texture

func refresh_health() -> void:
	health_label.text = "HEALTH %d / %d" % [health, maximum_health]
	if is_instance_valid(stance_label) and field_mode:
		refresh_stance(false)
	health_label.modulate = FieldHud.CRITICAL if health <= 30 else Color.WHITE
	if is_instance_valid(health_meter):
		health_meter.max_value = maximum_health
		health_meter.value = health
		var fill := health_meter.get_theme_stylebox("fill") as StyleBoxFlat
		fill.bg_color = FieldHud.CRITICAL if health <= 30 else FieldHud.ACCENT

func eye_height() -> float:
	return 0.88 if crouched else 1.45


func toggle_help() -> void:
	if is_instance_valid(help_panel):
		help_panel.visible = not help_panel.visible

func close_help() -> void:
	if is_instance_valid(help_panel):
		help_panel.hide()

# What the agent carries against what they can: always on the field HUD, since
# weight is what stops a pickup.
func refresh_weight(delta: float) -> void:
	if not field_mode or not is_instance_valid(weight_label):
		return
	weight_refresh -= delta
	if weight_refresh > 0.0:
		return
	weight_refresh = 0.4
	var Loot := preload("res://scripts/body_loot.gd")
	var load_kg: float = Inventory.carried_weight(Loot.spare_rounds(self), Loot.spare_lures(self))
	var limit: float = Inventory.capacity()
	var ratio := load_kg / maxf(0.1, limit)
	weight_label.text = "LOAD %.1f / %.1f kg%s" % [load_kg, limit, "  ·  FULL" if ratio > 0.97 else ""]
	weight_label.add_theme_color_override("font_color", FieldHud.CRITICAL if ratio > 0.9 else (FieldHud.AMBER if ratio > 0.7 else FieldHud.MUTED))

func refresh_distraction() -> void:
	distraction_label.text = "LURE [hold F] · %d available" % distraction_charges if distraction_charges > 0 else "LURE · spent"
	distraction_label.modulate = Color(0.75, 0.89, 0.85) if distraction_charges > 0 else Color(0.65, 0.69, 0.70)

func show_distraction_feedback(accepted: bool) -> void:
	distraction_feedback_remaining = DISTRACTION_FEEDBACK_SECONDS
	distraction_label.text = "LURE · they heard it" if accepted else "LURE · nobody free within earshot (charge retained)"
	distraction_label.modulate = Color(0.55, 0.90, 0.72) if accepted else Color(1.0, 0.78, 0.40)

func advance_distraction_feedback(delta: float) -> void:
	if distraction_feedback_remaining <= 0.0:
		return
	distraction_feedback_remaining = maxf(0.0, distraction_feedback_remaining - delta)
	if distraction_feedback_remaining <= 0.0:
		refresh_distraction()

func build_lure_marker() -> void:
	lure_marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.26
	ring.outer_radius = 0.36
	lure_marker.mesh = ring
	var material := Kinds.flat()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.45, 0.92, 0.78)
	lure_marker.material_override = material
	lure_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lure_marker)
	lure_marker.top_level = true
	lure_marker.hide()

func tint_lure_marker(tint: Color) -> void:
	(lure_marker.material_override as StandardMaterial3D).albedo_color = tint

# While F is held the ring previews the landing spot; after a throw it lingers.
func advance_lure_marker(delta: float) -> void:
	if not is_instance_valid(lure_marker):
		return
	lure_marker_remaining = maxf(0.0, lure_marker_remaining - delta)
	var previewing := controls_enabled and distraction_charges > 0 and TouchControls.engaged() and Input.is_physical_key_pressed(KEY_F)
	if previewing:
		var spot := aimed_floor_point()
		lure_marker.global_position = spot + Vector3(0, 0.05, 0)
		# Green when somebody would hear it land, amber when nobody is near.
		var heard := free_listener(spot) != null
		tint_lure_marker(Color(0.45, 0.95, 0.72) if heard else Color(1.0, 0.72, 0.30))
	lure_marker.visible = previewing or lure_marker_remaining > 0.0

# Where a thrown object aimed with the camera would come to rest.
func aimed_floor_point() -> Vector3:
	var view := camera.global_transform
	var far := view.origin - view.basis.z * (LURE_RANGE + boom.spring_length)
	var space := get_world_3d().direct_space_state
	var sight := PhysicsRayQueryParameters3D.create(view.origin, far)
	sight.exclude = [get_rid()]
	var seen: Vector3 = space.intersect_ray(sight).get("position", far)
	# The throw leaves the hand, so it cannot pass through what the camera sees round.
	var hand := global_position + Vector3(0, eye_height(), 0)
	var offset := seen - hand
	offset = offset.limit_length(LURE_RANGE)
	var throw := PhysicsRayQueryParameters3D.create(hand, hand + offset)
	throw.exclude = [get_rid()]
	var block := space.intersect_ray(throw)
	var reach: Vector3 = block.get("position", hand + offset)
	reach -= offset.normalized() * 0.3
	var fall := PhysicsRayQueryParameters3D.create(reach, reach + Vector3.DOWN * 8.0)
	fall.exclude = [get_rid()]
	return space.intersect_ray(fall).get("position", Vector3(reach.x, global_position.y, reach.z))

func use_distraction() -> bool:
	if not field_mode or not controls_enabled or distraction_charges <= 0:
		return false
	return throw_lure(aimed_floor_point())

# Guards within earshot of a landing spot, nearest first.
func lure_listeners(at: Vector3) -> Array[Node3D]:
	var listeners: Array[Node3D] = []
	for member in SceneGroups.under(get_parent(), ["field_security"]):
		if member is Node3D and not member.is_queued_for_deletion():
			var offset := (member as Node3D).global_position - at
			if Vector2(offset.x, offset.z).length() <= Earshot.LURE:
				listeners.append(member as Node3D)
	listeners.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	return listeners

# The nearest of them who has nothing better to do.
func free_listener(at: Vector3) -> Node3D:
	for guard in lure_listeners(at):
		if bool(guard.call("free_to_investigate")):
			return guard
	return null

# Thrown only when somebody is there to hear it; he hears it when it lands.
func throw_lure(at: Vector3) -> bool:
	act_openly()
	if not field_mode or not controls_enabled or distraction_charges <= 0:
		return false
	if free_listener(at) == null and not dog_near(at):
		show_distraction_feedback(false)
		return false
	distraction_charges -= 1
	free_lures = maxi(0, free_lures - 1)
	show_distraction_feedback(true)
	if is_instance_valid(model):
		model.trigger_act("toss")
	if is_instance_valid(lure_marker):
		tint_lure_marker(Color(0.45, 0.95, 0.72))
		lure_marker.global_position = at + Vector3(0, 0.05, 0)
		lure_marker_remaining = 2.0
	var hand := global_position + Vector3(0, eye_height() - 0.2, 0)
	ThrownLure.throw(get_parent(), hand, at, lure_landed.bind(global_position))
	return true

# "origin" is where it was thrown from, which a man fooled before looks toward.
func lure_landed(at: Vector3, origin: Vector3) -> void:
	play_cue("distraction", clampf(1.2 - global_position.distance_to(at) / 20.0, 0.35, 1.0))
	var guard := free_listener(at)
	if guard != null:
		guard.call("fall_for_lure", at, origin)
	for dog in get_tree().get_nodes_in_group("guard_dogs"):
		if get_parent().is_ancestor_of(dog):
			dog.call("lure", at)

func dog_near(at: Vector3) -> bool:
	return get_tree().get_nodes_in_group("guard_dogs").any(func(dog: Node) -> bool:
		return get_parent().is_ancestor_of(dog) and dog.visible and at.distance_to((dog as Node3D).global_position) <= float(dog.get("LURE_REACH")))

# Running carries; walking and crouching do not.
func advance_sprint_noise(delta: float, speed: float) -> void:
	openly_remaining = maxf(0.0, openly_remaining - delta)
	sprint_noise_remaining = maxf(0.0, sprint_noise_remaining - delta)
	if not field_mode or not controls_enabled or (crouched and not dashing()) or speed <= WALK_SPEED * Progress.pace() + 0.4 or sprint_noise_remaining > 0.0:
		return
	sprint_noise_remaining = SPRINT_NOISE_EVERY
	# Bent low he is quieter than at a run, but not silent.
	Earshot.emit(get_parent(), global_position, Earshot.SPRINT * (0.5 if dashing() else 1.0) * (1.0 - Inventory.noise_cut()) * Progress.noise_factor())
	Effects.dust(get_parent(), global_position)
