extends Node

const Progress = preload("res://scripts/progress.gd")
const Ordnance = preload("res://scripts/ordnance.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const Earshot = preload("res://scripts/noise.gd")
const Effects = preload("res://scripts/effects.gd")
const BreakableLamps = preload("res://scripts/breakable_lamps.gd")
const Breakables = preload("res://scripts/breakables.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Gear = preload("res://scripts/gear.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Impacts = preload("res://scripts/impacts.gd")
const HitZones = preload("res://scripts/hit_zones.gd")
const ItemIcon = preload("res://scripts/item_icon.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

var agent: CharacterBody3D
var reticle: Label
var feedback: Label
var weapon_label: Label
var shown_drawn := false
var damage_carry := 0.0
var pending := false
# A click a moment early (cooling down, sights still coming up) is not lost.
const SHOT_BUFFER := 0.22
# A press made while the action is still cycling is kept until it has, up to this
# long, so a click a touch early is not thrown away.
const SHOT_GRACE := 0.08
const SHOT_HELD_MAX := 0.55
var pending_time := 0.0
# Recoil still to settle, and its own dice so a miss never changes when a gun jams.
var bloom := 0.0
var spread_rng := RandomNumberGenerator.new()
var spread_ring: Control
var ring_radius := 0.0
var cooldown := 0.0
var feedback_time := 0.0
# Handling comes from the sidearm in hand (weapons.gd).
var weapon_id := Weapons.STARTER
var weapon: Dictionary = Weapons.definition(Weapons.STARTER)
# The weapon as fitted: ammunition grade and accessories applied (gear.gd).
var loadout: Dictionary = Gear.effective(Weapons.STARTER, [])
var rng := RandomNumberGenerator.new()
var forced_draw := -1.0
var jams := 0
var magazine_size := 6
var reload_duration := 1.6
var rounds := 6
var reserve := 24
var reload_remaining := 0.0
var reload_total := 1.6
var ammo_label: Label
# One coloured pip per round in the gun, the next one to fire first.
var pip_row: HBoxContainer
var pip_signature := ""
var reload_requested := false
var hit_flash := 0.0
var impact_mark: MeshInstance3D
var impact_time := 0.0
var shots_fired := 0
# Ammunition accounts. Every round is somewhere: in the magazine, in the spare
# pool of the grade loaded (reserve), on the shelf in another grade, or spent
# (fired, or wasted in a jam). Nothing appears or vanishes without a count.
var grade := Gear.DEFAULT_AMMO
var default_grade := Gear.DEFAULT_AMMO
var shelved: Dictionary = {}
# What each round in the magazine is, oldest first; the last one is fired next. The
# gun can hold a mix. It is kept in step with `rounds` (sync_mag), so anything that
# sets the count directly still leaves a consistent magazine.
var mag_grades: Array = []
# The grade of the round being fired, for the length of one shot.
var shot_grade := ""
# Magazines in the pocket, each a list of grades (bottom first). Present only when the
# safehouse prepared some: then loose rounds do not refill the gun, a magazine does.
var spare_mags: Array = []
var locked := false
var swap_pending := false
# A top-up or an unload takes a moment, and does not refill from the spare pool.
var quick_load := false
var fired_by_grade: Dictionary = {}
var jammed_by_grade: Dictionary = {}
var scope: Control
var target_hits := 0
var last_zone := HitZones.Zone.TORSO

func _ready() -> void:
	agent = get_parent() as CharacterBody3D
	weapon_id = Inventory.active_weapon()
	weapon = Weapons.definition(weapon_id)
	# The magazine and its spares belong to the sidearm; an army weapon has its own rounds.
	var sidearm := Inventory.sidearm_id() if Weapons.heavy(weapon_id) else weapon_id
	loadout = Gear.effective(sidearm, Campaign.gear_fitted)
	default_grade = str(loadout["ammo"])
	grade = default_grade
	Inventory.ensure()
	shelved = Inventory.clean_counts(Inventory.session.get("lots", {}))
	magazine_size = int(loadout["magazine"])
	reload_duration = float(loadout["reload"])
	rounds = magazine_size
	reserve = Campaign.kit_reserve()
	if Campaign.equipment_active("utility_rig"):
		reserve += 8
	reserve += int(Inventory.session.get("rounds", 0))
	load_prepared_magazine()
	if Weapons.heavy(weapon_id):
		loadout = Gear.effective(weapon_id, [])
	var hud := CanvasLayer.new()
	hud.name = "CombatHud"
	hud.layer = 3
	add_child(hud)
	reticle = Label.new()
	reticle.text = "+"
	reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(reticle)
	spread_ring = Control.new()
	spread_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spread_ring.draw.connect(func(): spread_ring.draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.55), 1.5, true))
	hud.add_child(spread_ring)
	spread_ring.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reticle.offset_left = -15
	reticle.offset_right = 15
	reticle.offset_top = -15
	reticle.offset_bottom = 15
	reticle.add_theme_font_size_override("font_size", 23)
	reticle.hide()
	feedback = Label.new()
	feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	FieldHud.dress(feedback, 15, FieldHud.AMBER)
	hud.add_child(feedback)
	feedback.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	feedback.offset_left = -200
	feedback.offset_right = 200
	feedback.offset_top = 30
	feedback.offset_bottom = 54
	ammo_label = Label.new()
	ammo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(ammo_label)
	ammo_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_label.offset_left = -440
	ammo_label.offset_right = -24
	ammo_label.offset_top = -76
	ammo_label.offset_bottom = -18
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	FieldHud.dress(ammo_label, 20, FieldHud.TEXT, true)
	pip_row = HBoxContainer.new()
	pip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pip_row.add_theme_constant_override("separation", 3)
	pip_row.alignment = BoxContainer.ALIGNMENT_END
	hud.add_child(pip_row)
	pip_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	pip_row.offset_left = -440
	pip_row.offset_right = -34
	pip_row.offset_top = -73
	pip_row.offset_bottom = -57
	weapon_label = Label.new()
	weapon_label.name = "WeaponName"
	weapon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_label.text = weapon_text()
	hud.add_child(weapon_label)
	weapon_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon_label.offset_left = -440
	weapon_label.offset_right = -24
	weapon_label.offset_top = -100
	weapon_label.offset_bottom = -78
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	FieldHud.dress(weapon_label, 13, FieldHud.MUTED)
	# The thumbs have the bottom right corner on a phone: the count goes above them.
	if TouchControls.active:
		for widget in [ammo_label, pip_row, weapon_label]:
			widget.offset_top -= 400.0
			widget.offset_bottom -= 400.0
	update_ammo()
	impact_mark = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.045
	sphere.height = 0.09
	impact_mark.mesh = sphere
	var mat := Kinds.flat()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.76, 0.36)
	impact_mark.material_override = mat
	add_child(impact_mark)
	impact_mark.top_level = true
	impact_mark.hide()
	scope = Control.new()
	scope.name = "Scope"
	scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope.draw.connect(draw_scope)
	hud.add_child(scope)
	hud.move_child(scope, 0)
	scope.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scope.hide()

# Looking through glass: black all round, and fine lines that stop short of the middle.
func draw_scope() -> void:
	var center := scope.size * 0.5
	var radius := scope.size.y * 0.42
	var width := scope.size.length()
	scope.draw_arc(center, radius + width * 0.5, 0.0, TAU, 128, Color(0.0, 0.0, 0.0, 0.94), width)
	scope.draw_arc(center, radius, 0.0, TAU, 128, Color(0.05, 0.07, 0.08, 1.0), 6.0, true)
	var ink := Color(0.02, 0.02, 0.02, 0.9)
	for way in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		scope.draw_line(center + way * 26.0, center + way * radius * 0.45, ink, 1.0)
		scope.draw_line(center + way * radius * 0.45, center + way * radius, ink, 4.0)

# Rounds left in the army weapon in hand.
func heavy_rounds() -> int:
	return int(Inventory.entry(int(Inventory.session["equipped"])).get("rounds", 0))

func heavy_held() -> bool:
	return Weapons.heavy(weapon_id)

# Automatic weapons keep firing while the button is held and the weapon is raised.
func holding_fire(aiming: bool) -> bool:
	return aiming and bool(weapon.get("auto", false)) and TouchControls.engaged() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

func request_shot() -> void:
	pending = true
	pending_time = clampf(cooldown + SHOT_GRACE, SHOT_BUFFER, SHOT_HELD_MAX)

# Firing without the sights up.
const HIP_STRAY := 0.11          # extra metres of spread for each metre of range
const BLIND_STRAY := 0.04        # and this much more without even looking
# How far below the end of its reach a spent round looks for ground.
const FALL_DEPTH := 4.0
const DOG_GRAZE := 0.6
const SPENT_TINT := Color(1.0, 0.80, 0.50, 0.55)
const HIP_HEIGHT := 1.0          # low enough for a man who has ducked
const HIP_REACH := 6.0

func hipping() -> bool:
	return float(agent.get("hip_left")) > 0.0 and not bool(agent.get("aiming"))

# Off the hip there is no crosshair, and the camera looks past his shoulder. The
# gun goes out level with a man's chest at whoever is in the middle of the view,
# or failing that whoever is square in front of the agent.
func hip_point(camera: Camera3D, muzzle: Vector3) -> Vector3:
	var flat := -camera.global_transform.basis.z
	flat.y = 0.0
	flat = flat.normalized()
	var height := agent.global_position.y + minf(HIP_HEIGHT, float(agent.call("eye_height")))
	# Over cover the gun is held high and shoots nearly level.
	if bool(agent.call("blind_firing")):
		height = agent.global_position.y + maxf(HIP_HEIGHT, float(agent.call("muzzle_height")) - 0.04)
	# Reaching round a corner, the camera is behind the wall: sight from the gun.
	if bool(agent.call("blind_firing")) and bool(agent.get("cover_tall")):
		var level := Vector3(muzzle.x, height, muzzle.z)
		return hip_probe(level, flat).get("position", level + flat * HIP_REACH)
	var view := camera.global_position
	view += flat * maxf(0.0, (muzzle - view).dot(flat))
	view.y = height
	var middle := hip_probe(view, flat)
	if is_man(middle):
		return middle["position"]
	var front := hip_probe(Vector3(muzzle.x, height, muzzle.z), flat)
	if is_man(front):
		return front["position"]
	return middle.get("position", view + flat * HIP_REACH)

func hip_probe(from: Vector3, way: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, from + way * HIP_REACH)
	query.exclude = [agent.get_rid()]
	return agent.get_world_3d().direct_space_state.intersect_ray(query)

static func is_man(hit: Dictionary) -> bool:
	var target: Object = hit.get("collider")
	return is_instance_valid(target) and target.has_method("receive_zone_hit")

# Drawn, but the hand has not yet got it where the sights can come up.
func raising_gun() -> bool:
	if agent.get("weapon_drawn") != true or bool(agent.get("aiming")) or weapon_id == Weapons.UNARMED:
		return false
	var model: Variant = agent.get("model")
	return is_instance_valid(model) and not bool(model.call("gun_ready"))

func request_reload() -> void:
	reload_requested = true

# The stoppage is worked out by hand: the agent's arms, then the sound of the slide.
const RACK_AT := 0.43
var rack_in := -1.0
# Run dry, and after the new magazine the action has still to be worked.
const RACK_SECONDS := 0.65
var rack_seconds := 0.0
var racking := false

func start_clearing(seconds := Gear.JAM_RECOVERY) -> void:
	rack_in = seconds * RACK_AT
	if is_instance_valid(agent.get("model")):
		agent.get("model").call("trigger_clear", seconds)

# How long this reload takes, and how much of its end is the rack. A revolver
# has nothing to work.
func begin_reload(seconds: float) -> void:
	var factor := (1.0 - Inventory.reload_cut()) * Progress.reload_factor() * arm_slowdown(HitZones.ARM_RELOAD)
	rack_seconds = RACK_SECONDS * factor if rounds == 0 and not bool(weapon.get("no_magazine", false)) else 0.0
	racking = false
	reload_total = seconds * factor + rack_seconds
	reload_remaining = reload_total
	agent.call("play_cue", "reload")

# The part of a reload the free hand spends on the magazine.
func changing_magazine() -> bool:
	return reload_remaining > rack_seconds

func reload_progress() -> float:
	if reload_remaining <= 0.0:
		return 0.0
	return clampf(1.0 - (reload_remaining - rack_seconds) / maxf(reload_total - rack_seconds, 0.01), 0.0, 1.0)

# The sidearm's name, its state, and the ammunition fitted.
func weapon_text() -> String:
	if weapon_id == Weapons.UNARMED:
		return "BARE HANDS · search someone for a weapon"
	var text := Weapons.display_name(weapon_id).to_upper()
	text += " · " + Inventory.condition_name(Inventory.active_condition()).to_upper()
	var out: bool = is_instance_valid(agent) and agent.get("weapon_drawn") == true
	var kit := "ARMY" if heavy_held() else str(Gear.tag(loadout))
	return "%s · %s · %s" % [text, kit, "DRAWN" if out else "HOLSTERED"]

# Draw a different weapon from what is carried.
func swap_weapon(id: String) -> void:
	weapon_id = id
	weapon = Weapons.definition(id)
	refit()
	if heavy_held():
		reload_remaining = 0.0
		rack_seconds = 0.0
		racking = false
		swap_pending = false
		quick_load = false
		cooldown = 0.4
		if is_instance_valid(weapon_label):
			weapon_label.text = weapon_text()
		update_ammo()
		return
	# A smaller magazine gives its extra rounds back to the spare pool: none vanish.
	dump_spares()
	sync_mag()
	while rounds > magazine_size:
		var back := str(mag_grades.pop_front())
		rounds -= 1
		add_rounds(back, 1)
	reload_remaining = 0.0
	rack_seconds = 0.0
	racking = false
	cooldown = 0.4
	if is_instance_valid(weapon_label):
		weapon_label.text = weapon_text()
	update_ammo()

# The magazine drawn as coloured pips, the round that fires next on the right.
func update_pips() -> void:
	if not is_instance_valid(pip_row):
		return
	sync_mag()
	var signature := ",".join(PackedStringArray(mag_grades.map(func(id): return str(id))))
	if signature == pip_signature:
		return
	pip_signature = signature
	for child in pip_row.get_children():
		pip_row.remove_child(child)
		child.queue_free()
	for id in mag_grades:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(7, 16)
		pip.color = ItemIcon.grade_tint(str(id))
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip_row.add_child(pip)

func update_ammo() -> void:
	if is_instance_valid(pip_row):
		pip_row.visible = not heavy_held()
	if heavy_held():
		ammo_label.text = "AMMO  %02d / %02d  ·  NO RELOAD" % [heavy_rounds(), Weapons.full_load(weapon_id)]
		ammo_label.modulate = FieldHud.CRITICAL if heavy_rounds() <= 0 else FieldHud.TEXT
		return
	update_pips()
	if weapon_id == Weapons.UNARMED:
		ammo_label.text = "NO WEAPON"
		ammo_label.modulate = FieldHud.AMBER
		return
	if locked:
		ammo_label.text = "AMMO  %02d  ·  MAGS %d" % [rounds, spare_mags.size()]
		if reserve + shelf_total() > 0:
			ammo_label.text += "  +%d loose" % (reserve + shelf_total())
	else:
		ammo_label.text = "AMMO  %02d / %02d" % [rounds, reserve]
		if shelf_total() > 0:
			ammo_label.text += "  +%d" % shelf_total()
	if rounds > 0 and (mixed_magazine() or next_grade() != default_grade):
		ammo_label.text += "  NEXT " + Gear.short_name(next_grade()).to_upper()
	if reload_remaining > 0.0:
		ammo_label.text += "  RELOADING"
	ammo_label.modulate = FieldHud.AMBER if reload_remaining > 0.0 or rounds == 0 else Color.WHITE

func _physics_process(delta: float) -> void:
	hit_flash = maxf(0.0, hit_flash - delta)
	kill_flash = maxf(0.0, kill_flash - delta)
	impact_time = maxf(0.0, impact_time - delta)
	impact_mark.visible = impact_time > 0.0
	# Amber for a hit, a heavier red cross for a man down.
	reticle.text = "✕" if kill_flash > 0.0 else ("×" if hit_flash > 0.0 else "+")
	reticle.modulate = Color(1.0, 0.25, 0.20) if kill_flash > 0.0 else (Color(1.0, 0.70, 0.32) if hit_flash > 0.0 else Color.WHITE)
	cooldown = maxf(0.0, cooldown - delta)
	if rack_in > 0.0:
		rack_in -= delta
		if rack_in <= 0.0 and (reload_remaining <= 0.0 or racking) and agent.get("weapon_drawn") == true:
			agent.call("play_cue", "reload_done")
	bloom = move_toward(bloom, 0.0, delta * Weapons.SETTLE)
	feedback_time = maxf(0.0, feedback_time - delta)
	if feedback_time <= 0.0:
		feedback.text = ""
	var active := bool(agent.get("controls_enabled"))
	var aiming: bool = agent.get("aiming")
	if is_instance_valid(weapon_label) and shown_drawn != (agent.get("weapon_drawn") == true):
		shown_drawn = not shown_drawn
		weapon_label.text = weapon_text()
	reticle.visible = aiming and active
	scope.visible = aiming and active and weapon.has("scope_fov")
	if scope.visible:
		scope.queue_redraw()
	update_spread_ring(aiming and active)
	if not active:
		pending = false
		reload_requested = false
		reload_remaining = 0.0
		rack_seconds = 0.0
		racking = false
		update_ammo()
		return
	if reload_remaining > 0.0:
		reload_remaining = maxf(0.0, reload_remaining - delta)
		if rack_seconds > 0.0 and not racking and reload_remaining > 0.0 and reload_remaining <= rack_seconds:
			racking = true
			start_clearing(rack_seconds)
		if reload_remaining <= 0.0:
			var thumbed := quick_load
			if swap_pending:
				swap_pending = false
				swap_magazine()
			elif quick_load:
				quick_load = false
			else:
				var transferred := mini(magazine_size - rounds, reserve)
				sync_mag()
				rounds += transferred
				reserve -= transferred
				for i in transferred:
					mag_grades.append(grade)
			# A rack has already been heard.
			if not thumbed and not racking:
				agent.call("play_cue", "reload_done")
			rack_seconds = 0.0
			racking = false
	elif reload_requested and heavy_held():
		notice("NO RELOAD FOR ARMY ISSUE")
	elif reload_requested and locked and not spare_mags.is_empty():
		begin_reload(reload_duration * 0.8)
		swap_pending = true
	elif reload_requested and not locked and rounds < magazine_size and reserve > 0:
		begin_reload(reload_duration)
	elif (pending or holding_fire(aiming or hipping())) and (aiming or hipping()) and cooldown <= 0.0:
		pending = false
		if heavy_held():
			fire_heavy()
		elif rounds > 0:
			# The round on top of the magazine decides how this shot behaves.
			var round_grade := next_grade()
			mag_grades.pop_back()
			rounds -= 1
			var draw := forced_draw if forced_draw >= 0.0 else rng.randf()
			if Gear.jams(float(Gear.definition(round_grade)["jam"]) + Inventory.jam_penalty(Inventory.active_condition()), draw):
				# A jam wastes the round and makes no report, only a click.
				jams += 1
				jammed_by_grade[round_grade] = int(jammed_by_grade.get(round_grade, 0)) + 1
				agent.call("play_cue", "dry")
				feedback.text = "JAM — CLEARING"
				feedback_time = Gear.JAM_RECOVERY
				cooldown = Gear.JAM_RECOVERY
				start_clearing()
			else:
				shots_fired += 1
				fired_by_grade[round_grade] = int(fired_by_grade.get(round_grade, 0)) + 1
				Inventory.wear()
				agent.call("play_cue", "fire_" + weapon_id)
				shot_grade = round_grade
				fire()
				shot_grade = ""
				kick_view()
				bloom = minf(Weapons.MAX_BLOOM, bloom + Weapons.kick(weapon_id))
				var noise := shot_noise(round_grade)
				Earshot.emit(agent.get_parent(), agent.global_position, noise, noise >= Earshot.SHOT_FROM)
				cooldown = float(weapon["cooldown"]) * arm_slowdown(HitZones.ARM_COOLDOWN)
		else:
			feedback.text = empty_message()
			agent.call("play_cue", "dry")
			feedback_time = 0.65
	# Nor is one made while the gun is still coming up out of the holster.
	if not (pending and raising_gun()):
		pending_time -= delta
	if pending_time <= 0.0:
		pending = false
	reload_requested = false
	update_ammo()

const KILL_FLASH := 0.4
var kill_flash := 0.0

# The shot comes back at him: the view climbs, steadier from a crouch.
func kick_view() -> void:
	var recoil: RefCounted = agent.get("recoil")
	if recoil != null:
		recoil.call("kick", Weapons.kick(weapon_id) * Progress.aim_factor(), bool(agent.get("crouched")))

# One trigger pull of an army weapon: its own rounds, no grades and no fittings.
func fire_heavy() -> void:
	var held := Inventory.entry(int(Inventory.session["equipped"]))
	if int(held.get("rounds", 0)) <= 0:
		notice("EMPTY — ARMY ISSUE, NO SPARE ROUNDS")
		agent.call("play_cue", "dry")
		cooldown = 0.4
		return
	held["rounds"] = int(held["rounds"]) - 1
	var draw := forced_draw if forced_draw >= 0.0 else rng.randf()
	if Gear.jams(Inventory.jam_penalty(Inventory.active_condition()), draw):
		jams += 1
		agent.call("play_cue", "dry")
		feedback.text = "JAM — CLEARING"
		feedback_time = Gear.JAM_RECOVERY
		cooldown = Gear.JAM_RECOVERY
		start_clearing()
		return
	shots_fired += 1
	Inventory.wear()
	agent.call("play_cue", "fire_" + weapon_id)
	if weapon.has("blast"):
		launch()
	else:
		fire()
	kick_view()
	bloom = minf(Weapons.MAX_BLOOM, bloom + Weapons.kick(weapon_id))
	Earshot.emit(agent.get_parent(), agent.global_position, float(loadout["noise"]), true)
	cooldown = float(weapon["cooldown"]) * arm_slowdown(HitZones.ARM_COOLDOWN)

# A rocket leaves the shoulder for whatever is under the crosshair.
func launch() -> void:
	var camera: Camera3D = agent.get("camera")
	var center := camera.get_viewport().get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(center)
	var endpoint := origin + camera.project_ray_normal(center) * Weapons.reach(weapon_id)
	var query := PhysicsRayQueryParameters3D.create(origin, endpoint)
	query.exclude = [agent.get_rid()]
	var hit := agent.get_world_3d().direct_space_state.intersect_ray(query)
	var target: Vector3 = hit.get("position", endpoint)
	var muzzle := agent.global_position + Vector3(0, float(agent.call("eye_height")), 0)
	var along := (target - muzzle).normalized()
	feedback.text = ""
	Effects.muzzle_flash(agent.get_parent(), muzzle + along * 0.9, along, float(loadout["flash"]))
	Ordnance.send(agent.get_parent() as Node3D, Ordnance.Kind.ROCKET, muzzle, target + along * 0.05, float(weapon["blast"]), int(weapon["damage"]), agent, agent)

# The weapon as fitted, with the grade now loaded instead of the issued one.
func refit() -> void:
	if heavy_held():
		loadout = Gear.effective(weapon_id, [])
		return
	var fitted: Array = Campaign.gear_fitted.filter(func(id): return not Gear.is_ammo(str(id)))
	fitted.append(grade)
	loadout = Gear.effective(weapon_id, fitted)
	magazine_size = int(loadout["magazine"])
	reload_duration = float(loadout["reload"])

func shelf_total() -> int:
	return Inventory.count_total(shelved)

# Every round carried that is not in the magazine.
func spare_total() -> int:
	return reserve + shelf_total() + spare_mag_total()

# Rounds in the magazines in the pocket.
func spare_mag_total() -> int:
	var total := 0
	for plan in spare_mags:
		total += (plan as Array).size()
	return total

# Rounds of one grade, wherever they are.
func stock_of(id: String) -> int:
	var pocket := 0
	for plan in spare_mags:
		pocket += (plan as Array).count(id)
	return int(shelved.get(id, 0)) + int(mag_counts().get(id, 0)) + pocket + (reserve if id == grade else 0)

func fired_total() -> int:
	return Inventory.count_total(fired_by_grade)

func jammed_total() -> int:
	return Inventory.count_total(jammed_by_grade)

# Grades with rounds to hand, the loaded one first.
func grades_held() -> Array:
	var list: Array = []
	if rounds + reserve > 0 or shelved.is_empty():
		list.append(grade)
	for id in Gear.ORDER:
		if Gear.is_ammo(id) and id != grade and int(shelved.get(id, 0)) > 0:
			list.append(id)
	return list

# Pick up rounds of a grade: they join the pool if it is the one loaded.
func add_rounds(id: String, amount: int) -> void:
	if amount <= 0:
		return
	if id == grade:
		reserve += amount
	else:
		shelved[id] = int(shelved.get(id, 0)) + amount
	update_ammo()

# Spare rounds leaving the pack (dropped on the ground): returns how many went.
func remove_rounds(id: String, amount: int) -> int:
	var held := reserve if id == grade else int(shelved.get(id, 0))
	var taken := mini(maxi(amount, 0), held)
	if id == grade:
		reserve -= taken
	else:
		shelved[id] = held - taken
		if int(shelved[id]) <= 0:
			shelved.erase(id)
	update_ammo()
	return taken

# Unload, put the rounds back with their grade, and load another. It takes a moment.
func load_grade(id: String) -> bool:
	if id == grade or heavy_held() or reload_remaining > 0.0 or int(shelved.get(id, 0)) <= 0:
		return false
	shelve_magazine()
	shelved[grade] = int(shelved.get(grade, 0)) + reserve
	reserve = int(shelved[id])
	shelved.erase(id)
	grade = id
	refit()
	if is_instance_valid(weapon_label):
		weapon_label.text = weapon_text()
	rounds = mini(magazine_size, reserve)
	reserve -= rounds
	mag_grades.clear()
	sync_mag()
	shelved = Inventory.clean_counts(shelved)
	rack_seconds = 0.0
	reload_total = reload_duration * 0.6 * (1.0 - Inventory.reload_cut()) * Progress.reload_factor()
	reload_remaining = reload_total
	agent.call("play_cue", "reload")
	notice("LOADED · %s" % Gear.display_name(id).to_upper())
	update_ammo()
	return true

# At the end of a job everything goes back to the issued grade, so the saved
# kit is one pool of that grade and a shelf of the rest.
func stow_to_default() -> void:
	dump_spares()
	if grade == default_grade:
		# Anything else still in the magazine goes back on the shelf in its own grade.
		sync_mag()
		var kept: Array = []
		for id in mag_grades:
			if str(id) == default_grade:
				kept.append(id)
			else:
				shelved[str(id)] = int(shelved.get(str(id), 0)) + 1
		mag_grades = kept
		rounds = kept.size()
		shelved = Inventory.clean_counts(shelved)
		return
	shelve_magazine()
	shelved[grade] = int(shelved.get(grade, 0)) + reserve
	reserve = int(shelved.get(default_grade, 0))
	shelved.erase(default_grade)
	grade = default_grade
	shelved = Inventory.clean_counts(shelved)
	refit()
	if is_instance_valid(weapon_label):
		weapon_label.text = weapon_text()
	update_ammo()

# ---- the magazine as a stack of grades ----

# The magazine prepared at the safehouse goes in on top of issued rounds. A grade
# that is no longer in stock is skipped, never invented.
func load_prepared_magazine() -> void:
	var top: Array = []
	for id in Inventory.mag_plan(int(Inventory.session.get("equipped", 0))):
		if top.size() >= magazine_size:
			break
		if str(id) == default_grade:
			top.append(str(id))
		elif int(shelved.get(str(id), 0)) > 0:
			shelved[str(id)] = int(shelved[str(id)]) - 1
			top.append(str(id))
	mag_grades = []
	for i in range(magazine_size - top.size()):
		mag_grades.append(default_grade)
	mag_grades.append_array(top)
	# Spare magazines: stock comes off the shelf, issued rounds out of the kit reserve; what is
	# no longer there is left out. Any spare at all means loose rounds stop refilling the gun.
	spare_mags = []
	var uid := int(Inventory.session.get("equipped", 0))
	for plan in Inventory.spare_list(uid):
		var filled: Array = []
		for id in plan:
			if filled.size() >= magazine_size:
				break
			if str(id) == default_grade:
				if reserve > 0:
					reserve -= 1
					filled.append(str(id))
			elif int(shelved.get(str(id), 0)) > 0:
				shelved[str(id)] = int(shelved[str(id)]) - 1
				filled.append(str(id))
		if not filled.is_empty():
			spare_mags.append(filled)
	locked = Inventory.spares_planned(uid)
	shelved = Inventory.clean_counts(shelved)

func sync_mag() -> void:
	while mag_grades.size() > rounds:
		mag_grades.pop_front()
	while mag_grades.size() < rounds:
		mag_grades.push_front(grade)

# How many rounds of each grade are in the gun.
func mag_counts() -> Dictionary:
	sync_mag()
	var counts := {}
	for id in mag_grades:
		counts[str(id)] = int(counts.get(str(id), 0)) + 1
	return counts

# "2 Hollow · 3 Surplus", the next round's grade first.
func mag_text() -> String:
	var parts: Array[String] = []
	var order: Array = []
	for i in range(mag_grades.size() - 1, -1, -1):
		if not order.has(str(mag_grades[i])):
			order.append(str(mag_grades[i]))
	var counts := mag_counts()
	for id in order:
		parts.append("%d %s" % [int(counts[id]), Gear.short_name(str(id))])
	return " · ".join(parts)

func mixed_magazine() -> bool:
	return mag_counts().size() > 1

# The grade of the round that fires next.
func next_grade() -> String:
	sync_mag()
	return str(mag_grades.back()) if not mag_grades.is_empty() else grade

# One shot's report: the weapon's, as fitted, scaled to this round.
func shot_noise(id: String) -> float:
	var base := float(loadout["noise"])
	return maxf(2.0, base * Gear.noise_scale(id) / maxf(Gear.noise_scale(grade), 0.01)) if base > 2.0 else base

# The magazine's contents back on the shelf, each in its own grade.
func shelve_magazine() -> void:
	for id in mag_counts():
		shelved[str(id)] = int(shelved.get(str(id), 0)) + int(mag_counts()[id])
	mag_grades.clear()
	rounds = 0

# Loose rounds of one grade, not in the gun: the spare pool if it is the grade loaded.
func loose_of(id: String) -> int:
	return reserve if id == grade else int(shelved.get(id, 0))

# Put the next spare magazine in; the one that was in the gun goes to the pocket with what is left.
func swap_magazine() -> void:
	if spare_mags.is_empty():
		return
	sync_mag()
	var incoming: Array = spare_mags.pop_front()
	var outgoing: Array = mag_grades.duplicate()
	mag_grades = incoming
	rounds = incoming.size()
	if not outgoing.is_empty():
		spare_mags.append(outgoing)
	update_pips()

# Every round in a pocket magazine back loose, each in its own grade.
func dump_spares() -> void:
	for plan in spare_mags:
		for id in plan:
			if str(id) == grade:
				reserve += 1
			else:
				shelved[str(id)] = int(shelved.get(str(id), 0)) + 1
	spare_mags = []
	locked = false
	shelved = Inventory.clean_counts(shelved)

func empty_message() -> String:
	if weapon_id == Weapons.UNARMED:
		return "NOTHING TO SHOOT WITH"
	if locked:
		if not spare_mags.is_empty():
			return "EMPTY — R FOR THE NEXT MAGAZINE"
		return "NO MAGAZINE — LOAD ROUNDS (I)" if reserve + shelf_total() > 0 else "NO AMMO"
	return "EMPTY — R TO RELOAD" if reserve > 0 else "NO AMMO"

# Press rounds of one grade onto the top of the magazine; the last one in fires first.
func load_rounds(id: String, count := 1) -> int:
	if reload_remaining > 0.0 or weapon_id == Weapons.UNARMED or heavy_held() or not Gear.is_ammo(id):
		return 0
	var n := mini(mini(count, magazine_size - rounds), loose_of(id))
	if n <= 0:
		return 0
	sync_mag()
	if id == grade:
		reserve -= n
	else:
		shelved[id] = int(shelved.get(id, 0)) - n
		shelved = Inventory.clean_counts(shelved)
	for i in n:
		mag_grades.append(id)
	rounds += n
	quick_load = true
	rack_seconds = 0.0
	reload_total = 0.3 * n * (1.0 - Inventory.reload_cut()) * Progress.reload_factor()
	reload_remaining = reload_total
	agent.call("play_cue", "load_rounds")
	notice("%d × %s ON TOP" % [n, Gear.short_name(id).to_upper()])
	update_ammo()
	return n

# Empty the magazine back into the pack, each round in its own grade.
func unload_magazine() -> int:
	if reload_remaining > 0.0 or rounds <= 0 or heavy_held():
		return 0
	sync_mag()
	var n := rounds
	for id in mag_grades:
		if str(id) == grade:
			reserve += 1
		else:
			shelved[str(id)] = int(shelved.get(str(id), 0)) + 1
	mag_grades.clear()
	rounds = 0
	quick_load = true
	rack_seconds = 0.0
	reload_total = 0.4 * (1.0 - Inventory.reload_cut()) * Progress.reload_factor()
	reload_remaining = reload_total
	agent.call("play_cue", "load_rounds")
	notice("UNLOADED · %d ROUNDS" % n)
	update_ammo()
	return n

# A wounded arm makes every handling time longer.
func arm_slowdown(factor: float) -> float:
	return factor if bool(agent.get("arm_wounded")) else 1.0

func notice(text: String) -> void:
	feedback.text = text
	feedback_time = 1.2

# Damage for this shot. A worn weapon does less; the fraction builds up, so a
# ruined pistol still drops a guard, only after more hits.
func shot_damage(armor_factor := 1.0) -> int:
	var load_scale: float = 1.0 if heavy_held() else Gear.damage_scale(shot_grade if not shot_grade.is_empty() else grade)
	damage_carry += float(weapon["damage"]) * Inventory.damage_scale(Inventory.active_condition()) * load_scale * armor_factor
	var whole := floori(damage_carry + 0.0001)
	damage_carry -= float(whole)
	return whole

# Wear and ammunition shorten the gun's true range with its reach.
# A dog the round passes close to wants no more of it.
func scare_dogs(muzzle: Vector3, along: Vector3, length: float) -> void:
	var end := muzzle + along * length
	for dog in get_tree().get_nodes_in_group("guard_dogs"):
		if agent.get_parent().is_ancestor_of(dog):
			var middle: Vector3 = dog.call("middle")
			if middle.distance_to(Geometry3D.get_closest_point_to_segment(middle, muzzle, end)) <= DOG_GRAZE:
				dog.call("scare", muzzle)

# A round that runs out of reach drops and kicks up dust: the player sees where
# his shot died instead of wondering whether he missed. Returns where it landed.
func fall_short(muzzle: Vector3, along: Vector3, reach: float) -> Vector3:
	var spent := muzzle + along * reach
	var down := PhysicsRayQueryParameters3D.create(spent, spent + Vector3.DOWN * FALL_DEPTH)
	down.exclude = [agent.get_rid()]
	var ground := agent.get_world_3d().direct_space_state.intersect_ray(down)
	var level := agent.get_parent()
	var last := muzzle + along * reach * 0.75
	if ground.is_empty():
		Effects.tracer(level, last, spent + Vector3.DOWN * 0.6, SPENT_TINT, 0.16)
		return spent + Vector3.DOWN * 0.6
	var at: Vector3 = ground["position"]
	Effects.tracer(level, last, at, SPENT_TINT, 0.16)
	Effects.short_round(level, at)
	agent.call("play_cue", "impact", 0.2)
	return at

func range_factor() -> float:
	var load_scale: float = 1.0 if heavy_held() else Gear.reach_scale(shot_grade if not shot_grade.is_empty() else grade)
	return Inventory.range_scale(Inventory.active_condition()) * load_scale

func spread_at(distance: float) -> float:
	var motion: Vector3 = agent.get("velocity")
	return Weapons.spread_radius(weapon_id, distance, range_factor(), Vector2(motion.x, motion.z).length(), bool(agent.get("crouched")), bloom, bool(agent.get("arm_wounded"))) * Progress.aim_factor()

# A ring round the crosshair showing where the next round may land.
func update_spread_ring(sighting: bool) -> void:
	ring_radius = 0.0
	if sighting:
		var camera: Camera3D = agent.get("camera")
		var view := camera.get_viewport().get_visible_rect().size
		var origin := camera.project_ray_origin(view * 0.5)
		var query := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(view * 0.5) * 40.0)
		query.exclude = [agent.get_rid()]
		var hit := agent.get_world_3d().direct_space_state.intersect_ray(query)
		var distance := agent.global_position.distance_to(hit.get("position", origin + camera.project_ray_normal(view * 0.5) * 40.0))
		var stray := spread_at(distance)
		if stray > 0.03:
			ring_radius = stray / (maxf(distance, 1.0) * tan(deg_to_rad(camera.fov) * 0.5)) * view.y * 0.5
	spread_ring.visible = ring_radius > 3.0
	spread_ring.queue_redraw()

# What a line passes through on the nearest guard, as {guard, part, point};
# empty if nothing.
func carried_target(from: Vector3, to: Vector3) -> Dictionary:
	var found := {}
	var best := INF
	for member in get_tree().get_nodes_in_group("field_security"):
		if not agent.get_parent().is_ancestor_of(member) or not member.has_method("shootable_in_line"):
			continue
		var hit: Dictionary = member.call("shootable_in_line", from, to)
		if not hit.is_empty() and from.distance_to(hit["point"]) < best:
			best = from.distance_to(hit["point"])
			found = hit
			found["guard"] = member
	return found

func fire() -> void:
	var camera: Camera3D = agent.get("camera")
	var center := camera.get_viewport().get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(center)
	var far := maxf(40.0, Weapons.reach(weapon_id))
	var endpoint := origin + camera.project_ray_normal(center) * far
	var query := PhysicsRayQueryParameters3D.create(origin, endpoint)
	query.exclude = [agent.get_rid()]
	var space := agent.get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	var aim_point: Vector3 = hit.get("position", endpoint)
	var from_hip := hipping()
	if from_hip:
		aim_point = hip_point(camera, agent.call("muzzle_point"))
	# A lamp under the crosshair is what he is aiming at, collider or not.
	var level := agent.get_parent() as Node3D
	var lamp := {} if from_hip else BreakableLamps.aimed(level, origin, aim_point + camera.project_ray_normal(center) * 0.2)
	if not lamp.is_empty():
		aim_point = lamp["point"]
	# So is a torch somebody dropped.
	var drops := level.get_node_or_null("Mission/Drops")
	var torch: Dictionary = drops.call("torch_aimed", origin, aim_point + camera.project_ray_normal(center) * 0.3) if drops != null and lamp.is_empty() and not from_hip else {}
	if not torch.is_empty():
		aim_point = torch["point"]
	# Or something small on a guard: his torch, his gun, his radio.
	var carried: Dictionary = carried_target(origin, aim_point + camera.project_ray_normal(center) * 0.3) if lamp.is_empty() and torch.is_empty() and not from_hip else {}
	if not carried.is_empty():
		aim_point = carried["point"]
	var muzzle: Vector3 = agent.call("muzzle_point")
	# The round strays from the sights with range, movement and recoil.
	var stray := spread_at(muzzle.distance_to(aim_point))
	if from_hip:
		stray += muzzle.distance_to(aim_point) * (HIP_STRAY + (BLIND_STRAY if bool(agent.call("blind_firing")) else 0.0)) * Progress.aim_factor()
	var length := muzzle.distance_to(aim_point) + 0.05
	if stray > 0.001:
		var forward := (aim_point - muzzle).normalized()
		var side := forward.cross(Vector3.UP).normalized()
		var turn := spread_rng.randf() * TAU
		aim_point += (side * cos(turn) + side.cross(forward) * sin(turn)) * stray * sqrt(spread_rng.randf())
		# A wide round carries on to whatever is behind.
		length = far
		lamp = BreakableLamps.aimed(level, muzzle, muzzle + (aim_point - muzzle).normalized() * (muzzle.distance_to(aim_point) + 0.2))
		if drops != null and lamp.is_empty():
			torch = drops.call("torch_aimed", muzzle, muzzle + (aim_point - muzzle).normalized() * (muzzle.distance_to(aim_point) + 0.3))
		if lamp.is_empty() and torch.is_empty():
			carried = carried_target(muzzle, muzzle + (aim_point - muzzle).normalized() * (muzzle.distance_to(aim_point) + 0.3))
	# Resolve from the character as well, so the camera cannot fire through cover.
	var shot := PhysicsRayQueryParameters3D.create(muzzle, muzzle + (aim_point - muzzle).normalized() * length)
	shot.exclude = [agent.get_rid()]
	var impact := space.intersect_ray(shot)
	# No caption for the outcome: the world shows it. Only clear older notices.
	feedback.text = ""
	# Beyond the weapon's reach (shorter when worn) the round falls short.
	var reach := Weapons.reach(weapon_id) * range_factor()
	var spent := muzzle.distance_to(impact.get("position")) > reach if not impact.is_empty() else length > reach
	if not impact.is_empty() and muzzle.distance_to(impact.get("position")) > reach:
		impact = {}
	# Something small broke within reach, so this one did not fall short.
	for small: Dictionary in [lamp, torch, carried]:
		if not small.is_empty() and muzzle.distance_to(small["point"]) <= reach:
			spent = false
	# A round that takes it goes no further.
	if not carried.is_empty():
		var lens: Vector3 = carried["point"]
		var carrier: Node3D = carried["guard"]
		if muzzle.distance_to(lens) <= reach and (impact.is_empty() or impact.get("collider") == carrier or muzzle.distance_to(impact.get("position")) >= muzzle.distance_to(lens) - 0.35):
			carrier.call("shoot_off", str(carried["part"]), muzzle)
			target_hits += 1
			agent.call("play_cue", "glass" if carried["part"] == "torch" else "hit")
			impact = {}
	var along := (aim_point - muzzle).normalized()
	Effects.muzzle_flash(agent.get_parent(), muzzle + along * 0.6 + Vector3(0, -0.15, 0), along, float(loadout["flash"]))
	if spent and impact.is_empty():
		fall_short(muzzle, along, reach)
	scare_dogs(muzzle, along, muzzle.distance_to(impact["position"]) if not impact.is_empty() else reach)
	if not impact.is_empty():
		var position_hit: Vector3 = impact.get("position")
		impact_mark.global_position = position_hit
		impact_mark.reset_physics_interpolation()
		impact_time = 0.14
		impact_mark.show()
		var target: Object = impact.get("collider")
		if is_instance_valid(target) and target.has_method("receive_zone_hit"):
			var alive := int(target.get("health")) > 0
			var zone: int = target.call("zone_at", position_hit)
			# Plate over the torso blunts soft rounds; head, arms and legs are bare.
			var plated: bool = target.get("armored") == true and zone == HitZones.Zone.TORSO
			var armor_factor: float = Gear.armor_scale(shot_grade if not shot_grade.is_empty() else grade) if plated and not heavy_held() else 1.0
			var helmeted := zone == HitZones.Zone.HEAD and int(target.get("helmet") if target.get("helmet") != null else 0) > 0
			target.call("receive_zone_hit", shot_damage(armor_factor), zone, position_hit - muzzle)
			target_hits += 1
			last_zone = zone
			var killed := alive and int(target.get("health")) <= 0
			if plated or helmeted:
				Impacts.plate(agent.get_parent(), position_hit, impact.get("normal", Vector3.UP))
				agent.call("play_cue", "plate")
			else:
				Impacts.flesh(agent.get_parent(), position_hit, along, zone == HitZones.Zone.HEAD)
				agent.call("play_cue", "headshot" if killed and zone == HitZones.Zone.HEAD else "hit")
			hit_flash = 0.30 if zone == HitZones.Zone.HEAD else 0.18
			if killed:
				kill_flash = KILL_FLASH
		elif is_instance_valid(target) and target.has_method("receive_hit"):
			if target.has_method("receive_hit_from"):
				target.call("receive_hit_from", shot_damage(), position_hit - muzzle)
			else:
				target.call("receive_hit", shot_damage())
			target_hits += 1
			agent.call("play_cue", "hit")
			hit_flash = 0.18
		else:
			var solid := target is StaticBody3D and not target.has_meta("no_marks")
			Impacts.surface(agent.get_parent(), position_hit, impact.get("normal", Vector3.UP), solid)
			Breakables.hit(agent.get_parent() as Node3D, target, position_hit)
			agent.call("play_cue", "impact", clampf(1.0 - muzzle.distance_to(position_hit) / 40.0, 0.25, 0.8))
	# Nothing in the way and within reach: the glass goes.
	if not lamp.is_empty() and muzzle.distance_to(lamp["point"]) <= reach and (impact.is_empty() or muzzle.distance_to(impact.get("position")) >= muzzle.distance_to(lamp["point"]) - 0.2):
		BreakableLamps.smash(level, lamp["entry"], lamp["point"])
		agent.call("play_cue", "glass")
	if not torch.is_empty() and muzzle.distance_to(torch["point"]) <= reach and (impact.is_empty() or muzzle.distance_to(impact.get("position")) >= muzzle.distance_to(torch["point"]) - 0.35):
		drops.call("smash_torch", torch["thing"])
		agent.call("play_cue", "glass")
	feedback_time = 0.65
