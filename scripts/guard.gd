extends CharacterBody3D
const Progress = preload("res://scripts/progress.gd")
const Disguise = preload("res://scripts/disguise.gd")
const Reputation = preload("res://scripts/reputation.gd")
const SceneGroups = preload("res://scripts/scene_groups.gd")

var patrol_points: Array[Vector3] = [Vector3(0.8, 0.0, -6.0), Vector3(0.8, 0.0, 2.0)]
const SPEED := 1.45
var player: CharacterBody3D
var mission: Node
var waypoint := 1
var suspicion := 0.0
var health := 3
var full_health := 3
# Somebody has a wire round his neck: he does nothing but fight it.
var held := false
var choke_clock := 0.0
var collision_kept := Vector2i.ZERO
# The knocked out colleague he means to shake awake, and how long he has been at it.
var waking: Node3D
var wake_clock := 0.0
const WAKE_REACH := 3.2
const WAKE_SECONDS := 2.5
# Wears plate over the torso: soft rounds (hollow points) do far less there.
var armored := false
# Wounds from called shots: legs slow the guard, an arm spoils the aim.
var leg_wounds := 0
var arm_wounded := false
# Put away in a cupboard by the agent: gone from the level for good.
var stashed := false
# What sort of sentry this is: "patrol" or "heavy" (see KINDS). Set before the
# guard enters the tree; the level data names it with "kind".
var kind := "patrol"
var walk_speed := SPEED
var damage := ATTACK_DAMAGE
# Head hits the helmet still stops.
var helmet := 0
# A special weapon, if the kind carries one (heavy_arms.gd).
var arms: Node3D
# 0 = the cheapest outfit, 1 = a professional crew. Set by the mission from the job.
var grade := 1.0
const KINDS := {
	"patrol": {"health": 3, "speed": 1.45, "damage": 15},
	# Armoured and slow: a tough fight, answered by going round or by a takedown from behind.
	"police": {"health": 3, "speed": 1.7, "damage": 18, "uniform": Color(0.075, 0.11, 0.24), "trousers": Color(0.045, 0.055, 0.10), "build": 1.02, "tag": "POLICE", "reach": 26.0},
	# What comes when the police are not enough: plates, an automatic and longer bursts.
	"swat": {"armored": true, "health": 4, "speed": 1.8, "damage": 18, "uniform": Color(0.045, 0.048, 0.055), "trousers": Color(0.035, 0.037, 0.042), "build": 1.05, "tag": "SWAT", "weapon": "compact_smg", "burst": 2, "arms": "flash"},
	"soldier": {"armored": true, "health": 5, "speed": 1.8, "damage": 22, "uniform": Color(0.17, 0.21, 0.11), "trousers": Color(0.13, 0.15, 0.09), "build": 1.05, "tag": "ARMY", "weapon": "compact_smg", "burst": 2, "arms": "grenade"},
	# The army's heavier hands (see heavy_arms.gd).
	"gunner": {"armored": true, "health": 6, "speed": 1.3, "damage": 12, "uniform": Color(0.17, 0.21, 0.11), "trousers": Color(0.13, 0.15, 0.09), "build": 1.10, "tag": "MG", "weapon": "field_mg", "arms": "volley", "rounds": 7},
	"sniper": {"health": 3, "speed": 1.5, "damage": 14, "uniform": Color(0.22, 0.20, 0.13), "trousers": Color(0.14, 0.13, 0.09), "build": 0.98, "tag": "SNIPER", "weapon": "marksman_rifle", "arms": "snipe"},
	"rocketeer": {"armored": true, "health": 4, "speed": 1.5, "damage": 16, "uniform": Color(0.17, 0.21, 0.11), "trousers": Color(0.13, 0.15, 0.09), "build": 1.05, "tag": "RPG", "weapon": "rocket_launcher", "arms": "rocket"},
	# Plate head to foot and a helmet that takes the first round to the head.
	"juggernaut": {"armored": true, "health": 10, "speed": 1.15, "damage": 22, "uniform": Color(0.07, 0.085, 0.07), "trousers": Color(0.05, 0.06, 0.05), "build": 1.14, "tag": "ASSAULT", "weapon": "compact_smg", "burst": 2, "arms": "grenade", "helmet": 1},
	"heavy": {"armored": true, "health": 5, "speed": 1.2, "damage": 24, "uniform": Color(0.38, 0.14, 0.12), "trousers": Color(0.12, 0.09, 0.09), "build": 1.07},
}
const OperationCatalog = preload("res://scripts/operation_catalog.gd")
const GuardRank = preload("res://scripts/guard_rank.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const HeavyArms = preload("res://scripts/heavy_arms.gd")
const Breakables = preload("res://scripts/breakables.gd")
const Weapons = preload("res://scripts/weapons.gd")
const GuardVoice = preload("res://scripts/guard_voice.gd")
const GuardCover = preload("res://scripts/guard_cover.gd")
const CorpseBake = preload("res://scripts/corpse_bake.gd")
const VisualRig = preload("res://scripts/character_visual.gd")
const MeshData = preload("res://scripts/mesh_data.gd")
const NavGrid = preload("res://scripts/nav_grid.gd")
const Effects = preload("res://scripts/effects.gd")
const HitZones = preload("res://scripts/hit_zones.gd")
const GuardTorch = preload("res://scripts/guard_torch.gd")
const BodyLoot = preload("res://scripts/body_loot.gd")
const Darkness = preload("res://scripts/darkness.gd")
const Crowd = preload("res://scripts/crowd.gd")
var torch: GuardTorch
# How long a man stands flinching after his torch bursts in his hand.
const STARTLED := 1.2
# How close a round has to pass to each thing to take it.
const LENS_HIT := 0.14
const GUN_HIT := 0.09
const RADIO_HIT := 0.075
const SURRENDER_RANGE := 9.0
# How long he keeps his hands up with nobody in sight before he bolts.
const SURRENDER_PATIENCE := 6.0
# A gun held on a man who is on his own, and not yet fighting, puts his hands up.
const HOLD_UP_RANGE := 5.0
const HOLD_UP_ALONE := 10.0
# Somebody has him covered while a drawn gun is this near.
const COVERED_RANGE := 6.0
var questioned := false
var startled := 0.0
var disarmed := false
var surrendered := false
var unwatched := 0.0
var refuge := Vector3.ZERO
var flight_time := 0.0
var radio_broken := false
var radio_prop: Node3D
var body: VisualRig
var status: Label3D
var pause_time := 0.0
# Seconds of walking since the last breather, and how many he has had.
var walked := 0.0
var breathers := 0
var patrol_stall_time := 0.0
const PATROL_STALL_LIMIT := 1.2
var facing := Vector3.BACK
enum GuardState { PATROL, SUSPICIOUS, ALERT, SEARCH, DOWN, COVER }
enum Tactic { RUN, HOLD, PEEK }
# Under fire a guard ducks, shouts and calls for help instead of charging in.
# The regressions switch it off to keep their scripted fights simple.
static var tactics := true
# Likewise for the sites whose security carry batons: most scripted fights want guns.
static var batons := true
# Seniority: a level may name it; otherwise it follows from the job's grade.
var rank := ""
var profile := GuardRank.profile("regular")
var tactic := Tactic.RUN
var tactic_time := 0.0
var cover_point := Vector3.INF
var peek_point := Vector3.INF
# Close enough to the agent to wonder whose face is in that uniform.
var doubting := false
# No cover anywhere near: he gave ground and stands weapon up instead of kneeling in the open.
var open_cover := false
# Where the danger is, and whether the agent was actually seen there.
var threat := Vector3.INF
var threat_seen := false
var from_gunfire := false
var hold_timer := 0.0
# How long the agent has sat behind something out of this man's sight, and
# whether he has set off to dig him out.
var dug_watch := 0.0
var pushing := false
var push_left := 0.0
var cover_age := 0.0
var cover_cooldown := 0.0
var cover_wait := 0.0
var exposed_time := 0.0
var peeks_done := 0
var just_moved := false
var burst_left := 0
var weapon_up := false
var cautious := false
# The radio: a call takes a moment and is lost if the guard is hit or downed.
var radio_clock := -1.0
var radio_remaining := 0.0
var keying := false
var radioed := false
var shots_heard := 0
var shots_at_call := 0
var shot_memory := 0.0
var listening := 0.0
var challenge_wait := 0.0
var speech: Label3D
var speech_remaining := 0.0
var bark_turn := 0
const COVER_RUN := 2.8
const PEEK_PACE := 2.0
const RADIO_TIME := 1.5
# A man with a baton calls the police on his own phone, and only for real
# trouble: it takes him this long, and anyone who reaches him stops it.
const PHONE_SECONDS := 7.0
const PHONE_BROKEN_BY := 2.6
var phoning := 0.0
var gesture_before_phone := ""
# He heard a shot, or was shot and lived: something he can tell the police.
var knows_gunfire := false
const COVER_LIMIT := 25.0
# Assault men do not wait out a man who has dug in where they cannot see him:
# after this long, one or two of them come round after him while the rest cover.
const PUSH_AFTER := 8.0
const PUSH_SECONDS := 9.0
const PUSHERS := 2
const PUSH_PACE := 1.7
const PUSH_STOP := 2.5
# A man who will not go out after him stays behind his cover this much longer.
const DUG_IN_LIMIT := 45.0
# How far a man standing in the light is made out: by a guard fighting, hunting
# or going about his round. In shadow the second set applies.
const SIGHT_FIGHT := 30.0
const SIGHT_HUNT := 22.0
const SIGHT_ROUND := 18.0
const SIGHT_ROUND_LOW := 12.0
const DARK_FIGHT := 8.0
const DARK_HUNT := 5.0
const DARK_ROUND := 3.3
# Low in the shadow he is harder to pick out, however hard they are looking.
const DARK_LOW := 0.7
# Recognition takes longer the further off he is: full speed within NEAR_LOOK,
# down to FAR_SHARE of it at SIGHT_ROUND.
const NEAR_LOOK := 5.5
const FAR_SHARE := 0.15
# In the dark a man who keeps still is not there. One who moves is a shape,
# seen this far off (less when creeping): enough to be challenged.
const SHAPE_SIGHT := 11.0
const SHAPE_SIGHT_LOW := 6.0
const SHAPE_MOVING := 0.6
# How fast a shape that keeps moving turns into an intruder.
const SHAPE_NOTICE := 0.35
const CHALLENGE_EVERY := 6.0
# Shots stay on his mind this long, and count up while they do.
const SHOT_MEMORY := 30.0
# More shots than this since his last call and he calls again.
const SHOTS_PER_CALL := 4
const UNSEEN_PATIENCE := 12.0
const COVER_FIRE_INTERVAL := 1.25
# Caught in the open behind his cover: this long before he moves.
const EXPOSED_LIMIT := 1.2
# How close the cover has to be to lean on, and the arm goes up this long before
# a blind shot.
const PRESS_REACH := 1.1
const PRESS_TURN := 1.25
const BLIND_LIFT := 0.3
const PEEK_LOOK := 0.7
const COVER_WIDEN := 1.6
var state: GuardState = GuardState.PATROL
var attack_timer := 0.0
var search_remaining := 0.0
var ever_alerted := false
# He has had the agent in front of him with no doubt who he was.
var seen_him := false
# He got a look at the face under it all, and can say what it looks like.
var saw_face := false
# He is placing a face he has had described to him.
var placing := false
var search_from_alert := false
var last_seen_position := Vector3.ZERO
var has_last_seen := false
var search_moving := false
# Time spent looking about, on top of the walk there.
var search_linger := 0.0
const LAMP_LINGER := 9.0
const SEARCH_DURATION := 4.0
# A guard with far to walk searches for longer, up to this.
const SEARCH_LIMIT := 20.0
var route: Array[Vector3] = []
var route_goal := Vector3.INF
# Set while the agent is in view; noises never pull a watching guard away.
var watching := false
# On a downed guard: somebody has already seen the body.
var found := false
var body_report_remaining := 0.0
var reported_body: Node3D
const BODY_SIGHT := 12.0
# Unlit, it is just a shape until close.
const BODY_SIGHT_DARK := 4.2
var seen_bodies := {}
# Looking over the floor for bodies a few times a second is as good as every
# frame, and with a crowd on site and several down it is far cheaper.
const BODY_CHECK_EVERY := 0.2
var body_check_clock := 0.0
# The pace of a man who knows something is wrong.
const WARY_PACE := 1.3
const BODY_REPORT_DELAY := 1.8
# The man who found a body stays near it for a while after the call, looking
# outward, before he goes back to his round.
const SCENE_WATCH := 28.0
var scene_post := Vector3.INF
var scene_remaining := 0.0
var scene_turn := 0.0
# Ordinary security carry a baton and no gun (the map's "security": "baton").
# They call it in, shout, and run a man down from two sides.
var baton := false
const BATON_RUN := 4.3
const BATON_REACH := 1.7
# How long the baton is in the air: the moment to beat it. Old hands are quicker.
const BATON_WINDUP := 0.42
const TOUCH_GRACE := 1.3
const BATON_REST := 1.3
# Further than this from a man with a gun, they would rather get behind something.
const BATON_CHARGE := 14.0
# Share of a guard's ordinary damage that a blow does.
const BATON_HARM := 0.8
# Time left of a swing on its way (below zero when none is), and its whole length.
var swing := -1.0
var swing_time := BATON_WINDUP
const TAKEDOWN_REACH := 1.3
const ATTACK_INTERVAL := 1.2
const ATTACK_DAMAGE := 15
const GuardFire = preload("res://scripts/guard_fire.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
# The red line a guard paints on the agent just before firing.
var aim_line: MeshInstance3D
var rng := RandomNumberGenerator.new()
var forced_draw := -1.0
# Metres past which his shots cannot hit.
var gun_reach := 30.0
var shots_hit := 0
var last_zone := HitZones.Zone.TORSO
var shots_missed := 0
var warned := false
# Blind fire: wild shots over the cover at where the agent was last seen. They
# never hit; they pin the agent down and tell everyone where the fight is.
var blind_left := 0
var blind_clock := 0.0
var blind_raise := 0.0
var blind_shots := 0
var blind_rng := RandomNumberGenerator.new()
const STAND_HEIGHT := 1.8
var hitbox: CollisionShape3D
# Down behind something: a smaller target, with lower eyes.
var ducked := false

# The collider follows the pose, so what hides the man hides him from bullets too.
func set_ducked(low: bool) -> void:
	if low == ducked or hitbox == null:
		return
	ducked = low
	var height := GuardCover.DUCK_HEIGHT if low else STAND_HEIGHT
	(hitbox.shape as CapsuleShape3D).height = height
	hitbox.position.y = height * 0.5

func _ready() -> void:
	blind_rng.seed = absi(name.hash()) + 7
	add_to_group("field_security")
	var job := get_parent().get_node_or_null("Mission") if get_parent() else null
	if job != null and job.get("operation_id") != null:
		grade = OperationCatalog.guard_grade(str(job.get("operation_id")))
	player = get_parent().get_node("Agent") as CharacterBody3D
	mission = get_parent().get_node("Mission")
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = STAND_HEIGHT
	collider.shape = shape
	collider.position.y = STAND_HEIGHT * 0.5
	add_child(collider)
	hitbox = collider
	body = VisualRig.new()
	body.look = "guard"
	body.role = kind
	body.persona = String(name)
	body.bareheaded = kind == "patrol" and bareheaded_for(String(name))
	baton = batons and kind in ["patrol", "heavy"] and bool(get_parent().get_meta("baton_site", false)) and not has_meta("armed")
	body.armed = not baton
	body.baton = baton
	add_child(body)
	var spec: Dictionary = KINDS.get(kind, KINDS["patrol"])
	health = int(spec["health"])
	full_health = health
	armored = bool(spec.get("armored", false))
	helmet = int(spec.get("helmet", 0))
	walk_speed = float(spec["speed"])
	damage = int(spec["damage"])
	rank = GuardRank.rank_for(String(name), grade, kind, rank, OperationCatalog.flat_pay)
	# His own figures within that rank, rolled afresh for each job. Tests under
	# flat pay keep the rank's figures so their fights play out the same.
	if OperationCatalog.flat_pay:
		profile = GuardRank.profile(rank)
	else:
		var dice := RandomNumberGenerator.new()
		dice.randomize()
		profile = GuardRank.individual(rank, dice)
	profile = GuardRank.posture(profile, kind)
	# Issued army kit and plate carry the full distance; a beat guard's pistol does not.
	var armed := spec.has("weapon") or kind == "heavy"
	gun_reach = float(spec.get("reach", GuardFire.REACH if armed else float(profile["reach"])))
	walk_speed *= float(profile["pace"])
	if Difficulty.ruthless():
		profile = Difficulty.sharpen(profile)
		damage = roundi(damage * Difficulty.HARDER_HITS)
	if spec.has("burst"):
		profile = profile.duplicate()
		profile["burst"] = int(profile["burst"]) + int(spec["burst"])
	if spec.has("weapon"):
		var issued: Dictionary = Weapons.definition(spec["weapon"])
		body.weapon_model = str(issued["model"])
		body.weapon_muzzle = issued["muzzle"]
		body.support_grip = Weapons.support_grip(spec["weapon"])
		body.blade_extra = Weapons.blade(spec["weapon"])
	var kit := kit_for(String(name), kind)
	var gear := gear_tints_for(String(name), kind, kit[0])
	body.vest_tint = gear[0]
	body.cap_tint = gear[1]
	body.plate_tint = gear[2]
	body.merge_parts = true
	body.rank = rank
	body.build(kit[0], kit[1])
	match kind:
		"police":
			body.add_police()
		"swat":
			body.add_swat()
		"soldier", "gunner", "sniper", "rocketeer", "juggernaut":
			body.add_soldier()
		_:
			body.add_rank(rank)
	# A little height between guards, so a patrol is not four copies.
	body.scale = Vector3.ONE * float(kit[2])
	CorpseBake.warm(body)
	aim_line = MeshInstance3D.new()
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(0.012, 0.012, 1.0)
	var line_material := Kinds.flat()
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	line_material.disable_fog = true
	line_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_material.albedo_color = Color(1.0, 0.18, 0.12, 0.0)
	line_mesh.material = line_material
	aim_line.mesh = line_mesh
	aim_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_line.top_level = true
	aim_line.visible = false
	add_child(aim_line)
	status = Label3D.new()
	status.position.y = 2.05
	status.font_size = 42
	status.pixel_size = 0.004
	status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(status)
	speech = Label3D.new()
	speech.position.y = 2.42
	speech.font_size = 36
	speech.pixel_size = 0.0038
	speech.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	speech.modulate = Color(1.0, 0.96, 0.82)
	speech.outline_size = 8
	speech.visible = false
	add_child(speech)
	if spec.has("arms"):
		arms = HeavyArms.new()
		add_child(arms)
		arms.setup(self, str(spec["arms"]), int(spec.get("rounds", 1)))
	torch = GuardTorch.new()
	add_child(torch)
	clip_radio()
	update_status()

func _physics_process(delta: float) -> void:
	aim_line.visible = false
	body.torch_out = torch.lit and health > 0
	if body.torch_out:
		torch.follow(body.torch_hand())
	torch.advance(delta, state == GuardState.SEARCH, health > 0, player.global_position)
	if health <= 0:
		if arms != null:
			arms.stand_down()
		velocity = Vector3.ZERO
		body.advance_collapse(delta)
		status.position.y = lerpf(2.05, 0.65, body.collapse_elapsed / body.COLLAPSE_DURATION)
		return
	if held:
		choke_clock += delta
		velocity = Vector3.ZERO
		speech.visible = false
		body.choking = true
		body.rotation.y = 0.0
		body.cover_armed = false
		body.animate_pose(delta, 0.0, false, false)
		return
	body.choking = false
	if not bool(player.get("controls_enabled")):
		velocity = Vector3.ZERO
		body.animate_pose(delta, 0.0, false, false)
		return
	attack_timer = maxf(0.0, attack_timer - delta)
	cover_cooldown = maxf(0.0, cover_cooldown - delta)
	listening = maxf(0.0, listening - delta)
	challenge_wait = maxf(0.0, challenge_wait - delta)
	if shot_memory > 0.0:
		shot_memory -= delta
		if shot_memory <= 0.0:
			shots_heard = 0
			shots_at_call = 0
	advance_speech(delta)
	var visible := sees_player() and not passes_as_public()
	advance_scrutiny(delta)
	watching = visible
	if visible and (state == GuardState.ALERT or state == GuardState.COVER):
		seen_him = true
		if not Disguise.hides_face(str(player.get("face_cover"))):
			saw_face = true
	advance_body_report(delta)
	# Lining up a heavy weapon roots him to the spot.
	var lining_up: bool = startled <= 0.0 and not disarmed and arms != null and arms.advance(delta)
	if startled > 0.0:
		# Glass in his fingers: for a moment he neither moves, looks nor shoots.
		startled -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		weapon_up = false
	elif lining_up:
		velocity.x = 0.0
		velocity.z = 0.0
		weapon_up = true
		face_player()
	elif phoning > 0.0:
		advance_phone(delta, visible)
	elif disarmed:
		advance_disarmed(delta, visible)
	elif state == GuardState.COVER:
		advance_cover(delta, visible)
	else:
		advance_exposed(delta, visible)
	# Perception uses "facing" at once; the body takes a moment to turn.
	rotation.y = lerp_angle(rotation.y, atan2(-facing.x, -facing.z), 1.0 - exp(-9.0 * delta))
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	# A guard shot in the leg limps: everything he commands is slower.
	var limp := mobility()
	velocity.x *= limp
	velocity.z *= limp
	var patrol_commanded := not visible and state in [GuardState.PATROL, GuardState.SUSPICIOUS] and Vector2(velocity.x, velocity.z).length() > 0.1
	var commanded_motion := Vector3(velocity.x, 0, velocity.z)
	move_and_slide()
	var actual_motion := get_real_velocity()
	var actual_speed := Vector2(actual_motion.x, actual_motion.z).length()
	observe_patrol_progress(delta, patrol_commanded, forward_progress(commanded_motion, actual_motion))
	body.scan = move_toward(body.scan, scan_target(), delta * 3.0)
	var ducking := state == GuardState.COVER and tactic == Tactic.HOLD and not weapon_up and not open_cover
	set_ducked(ducking)
	press_into_cover(delta, ducking, visible)
	body.baton_swing = 0.0 if swing < 0.0 else 1.0 - swing / swing_time
	body.baton_out = baton and phoning <= 0.0 and not disarmed and state in [GuardState.ALERT, GuardState.SEARCH]
	# Leaning on cover the gun stays by his chest; only a blind shot moves it.
	var aiming := not baton and startled <= 0.0 and not disarmed and ((state == GuardState.ALERT and visible) or weapon_up or lining_up or not body.cover_armed and (blind_raise > 0.0 or wary()))
	body.animate_pose(delta, actual_speed, ducking, aiming, false, Vector2.UP, body.cover_armed)
	update_status()

# Everything a guard does while not hiding: patrol, notice, search, shoot.
func advance_exposed(delta: float, visible: bool) -> void:
	body_check_clock -= delta
	if body_check_clock <= 0.0 and not visible and state != GuardState.ALERT:
		body_check_clock = BODY_CHECK_EVERY
		spot_body()
	if visible:
		remember_sighting(player.global_position)
		velocity.x = 0.0
		velocity.z = 0.0
		face_player()
		# The beam finds a crouched man as fast as a standing one.
		update_detection(delta, bool(player.get("crouched")) and not torch_flushes())
		if state == GuardState.ALERT:
			if consider_cover(delta):
				return
			if baton:
				charge(delta)
				return
			if attack_timer <= 0.0:
				fire_at_player()
				attack_timer = float(profile["interval"])
				warned = false
			elif attack_timer <= GuardFire.TELEGRAPH:
				show_aim_line()
				if not warned:
					warned = true
					player.call("play_cue", "warning")
			if not tactics or bool(profile["advances"]):
				advance_on_player()
	elif state != GuardState.ALERT and sees_shape():
		challenge(delta)
	elif state == GuardState.ALERT:
		swing = -1.0
		# A baton man who has lost sight of him goes looking; hiding gains nothing.
		if baton or not (tactics and take_cover(last_seen_position if has_last_seen else global_position + facing * 3.0, false)):
			begin_search(true)
	elif state == GuardState.SEARCH:
		if baton:
			advance_radio(delta)
		advance_search(delta, global_position)
	else:
		suspicion = maxf(0.0, suspicion - delta * 0.3)
		state = GuardState.SUSPICIOUS if suspicion > 0.0 else GuardState.PATROL
		if doubting:
			look_twice()
		else:
			patrol(delta)

var advance_goal := Vector3.INF

# Which side of a man he comes at, so two of them split.
func flank_side() -> float:
	return 1.0 if absi(String(name).hash()) % 2 == 0 else -1.0

# Run at him, getting on the radio on the way, and swing when in reach.
func charge(delta: float) -> void:
	threat = player.global_position
	if radio_clock < 0.0 and not radioed and not radio_broken:
		radio_clock = float(profile["radio_delay"])
	advance_radio(delta)
	if swing >= 0.0:
		swing -= delta
		face_player()
		if swing < 0.0:
			strike()
		return
	var gap := player.global_position - global_position
	gap.y = 0.0
	if gap.length() <= BATON_REACH and attack_timer <= 0.0:
		swing_time = windup()
		swing = swing_time
		player.call("play_cue", "warning")
		return
	if gap.length() > BATON_REACH - 0.4:
		var goal := player.global_position
		if gap.length() > 3.5:
			goal += gap.normalized().cross(Vector3.UP) * 2.2 * flank_side()
		go_to(goal, BATON_RUN * float(profile["pace"]), 0.2)
	face_player()

func windup() -> float:
	var quickness := clampf(float(profile["react"]) / 0.7, 0.8, 1.35)
	return BATON_WINDUP * quickness * (TOUCH_GRACE if TouchControls.active else 1.0)

# His swing is on its way and near enough to be caught.
func counterable() -> bool:
	if not baton or disarmed or surrendered or health <= 0 or swing < 0.0:
		return false
	var gap := player.global_position - global_position
	return Vector2(gap.x, gap.z).length() <= BATON_REACH + 0.3 and absf(gap.y) <= 1.0

# Caught mid swing and put down by hand: out cold, not dead by a bullet.
func countered(from: Vector3) -> bool:
	if not counterable():
		return false
	swing = -1.0
	set_meta("clean_clothes", true)
	set_meta("knocked", true)
	Effects.puff(get_parent(), global_position)
	fall(global_position - from)
	return true

# The blow lands if he is still there and nothing solid is between them.
func strike() -> bool:
	swing = -1.0
	attack_timer = BATON_REST
	var gap := player.global_position - global_position
	if Vector2(gap.x, gap.z).length() > BATON_REACH + 0.3 or absf(gap.y) > 1.0:
		return false
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.35, 0), player.global_position + Vector3(0, float(player.call("eye_height")) * 0.8, 0))
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.get("collider") != player:
		return false
	shots_hit += 1
	player.call("receive_damage", maxi(1, int(round(float(damage) * BATON_HARM * lerpf(0.8, 1.0, grade)))), gap, HitZones.Zone.TORSO)
	player.call("daze_hit")
	player.call("play_cue", "takedown")
	return true

# Alerted guards press forward between shots instead of standing like turrets.
func advance_on_player() -> void:
	var gap := player.global_position - global_position
	gap.y = 0.0
	var pace := GuardFire.advance_speed(gap.length(), attack_timer)
	if pace <= 0.0:
		return
	if advance_goal == Vector3.INF or advance_goal.distance_to(player.global_position) > 1.0:
		advance_goal = player.global_position
		route.clear()
	var heading := steer(global_position, advance_goal) - global_position
	heading.y = 0.0
	if heading.length() < 0.05:
		return
	velocity.x = heading.normalized().x * pace
	velocity.z = heading.normalized().z * pace

# Uniform colours and build by name, so every guard keeps the same look each run.
const UNIFORMS := [
	[Color(0.22, 0.28, 0.22), Color(0.11, 0.14, 0.12)],
	[Color(0.19, 0.24, 0.32), Color(0.10, 0.12, 0.16)],
	[Color(0.25, 0.25, 0.26), Color(0.11, 0.11, 0.12)],
	[Color(0.30, 0.27, 0.19), Color(0.13, 0.12, 0.10)]]
const BUILDS := [1.0, 0.97, 1.04]

static func uniform_for(guard_name: String) -> Array:
	var seed := absi(guard_name.hash())
	var pair: Array = UNIFORMS[seed % UNIFORMS.size()]
	return [pair[0], pair[1], BUILDS[(seed / UNIFORMS.size()) % BUILDS.size()]]

const VESTS := [
	Color(0.15, 0.18, 0.12), Color(0.07, 0.10, 0.19), Color(0.30, 0.26, 0.17),
	Color(0.05, 0.05, 0.055), Color(0.20, 0.21, 0.22)]
# The panel across the back: a grey ID plate, a dull orange one, a pale one, or taped over.
const PLATES := [Color(0.50, 0.55, 0.58), Color(0.55, 0.30, 0.12), Color(0.78, 0.78, 0.74), Color(0.10, 0.10, 0.11)]

# Vest, back panel and cap colours: the cap follows the uniform, the rest is the crew's own choice.
static func gear_tints_for(guard_name: String, guard_kind: String, uniform: Color) -> Array:
	if guard_kind != "patrol":
		return [Color(0.07, 0.045, 0.04), uniform.darkened(0.5), Color(0.38, 0.34, 0.30)]
	# Names that differ by a digit hash close together: scramble before picking.
	var mixed := (absi(guard_name.hash()) * 2654435761) % 4294967296
	return [VESTS[(mixed >> 7) % VESTS.size()], uniform.darkened(0.45), PLATES[(mixed >> 17) % PLATES.size()]]

# About a third of the patrol goes without the cap.
static func bareheaded_for(guard_name: String) -> bool:
	return (absi(guard_name.hash()) / 7) % 3 == 0

# Heavies share one armoured look; everyone else varies by name.
static func kit_for(guard_name: String, guard_kind: String) -> Array:
	var spec: Dictionary = KINDS.get(guard_kind, KINDS["patrol"])
	if spec.has("uniform"):
		return [spec["uniform"], spec["trousers"], float(spec["build"])]
	return uniform_for(guard_name)

func muzzle_point() -> Vector3:
	return global_position + Vector3(0, 1.3, 0) + facing * 0.7

func target_point() -> Vector3:
	return player.global_position + Vector3(0, float(player.call("eye_height")) * 0.8, 0)

# Just before the shot a red line shows where it will go, brightening as it nears.
func show_aim_line() -> void:
	var from := muzzle_point()
	var to := target_point()
	var length := from.distance_to(to)
	if length < 0.2:
		return
	var direction := (to - from).normalized()
	var up := Vector3.UP if absf(direction.y) < 0.95 else Vector3.RIGHT
	aim_line.global_transform = Transform3D(Basis.looking_at(direction, up).scaled(Vector3(1, 1, length)), (from + to) * 0.5)
	var material := (aim_line.mesh as BoxMesh).material as StandardMaterial3D
	material.albedo_color.a = 0.25 + 0.75 * GuardFire.warning_level(attack_timer)
	aim_line.visible = true

# One shot at the agent. It can miss, and a miss still cracks past: the streak
# ends beside the agent. Returns whether it hit.
func fire_at_player(draw := -1.0) -> bool:
	if baton:
		return false
	var level := get_parent()
	var from := muzzle_point()
	var to := target_point()
	body.trigger_shot()
	Effects.muzzle_flash(level, from, facing)
	player.call("shot_from", muzzle_point()) if player.has_method("shot_from") else player.call("play_cue", "guard_fire")
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	var speed := Vector2(player.velocity.x, player.velocity.z).length() if player is CharacterBody3D else 0.0
	var chance := GuardFire.hit_chance(flat, bool(player.get("crouched")), bool(player.get("cover_active")), speed, arm_wounded, lerpf(0.7, 1.0, grade) * float(profile["aim"]), float(profile["precise"]), gun_reach)
	var spraying: bool = arms != null and arms.weapon == "volley"
	if arms != null:
		arms.on_shot()
		if spraying:
			chance *= HeavyArms.VOLLEY_AIM
	var roll := draw if draw >= 0.0 else (forced_draw if forced_draw >= 0.0 else rng.randf())
	if GuardFire.resolves_hit(chance, roll):
		shots_hit += 1
		Effects.tracer(level, from, to)
		# Where it lands: spread evenly over the hit band, so a forced low draw is a body shot.
		var zone_draw := clampf(1.0 - roll / maxf(chance, 0.01), 0.0, 0.9999)
		var zone := HitZones.zone_for_shot(zone_draw, bool(player.get("crouched")), bool(player.get("cover_active")))
		# A sprayed round is never the aimed one that ends it.
		if spraying and zone == HitZones.Zone.HEAD:
			zone = HitZones.Zone.TORSO
		last_zone = zone
		player.call("receive_damage", maxi(1, int(round(float(damage) * lerpf(0.8, 1.0, grade)))), player.global_position - global_position, zone)
		return true
	shots_missed += 1
	var direction := (to - from).normalized()
	var side := direction.cross(Vector3.UP).normalized() * (0.7 if roll >= 0.5 else -0.7)
	# Missing a man in cover puts the round into the cover.
	if player.get("cover_active") == true and level is Node3D:
		var skip: Array[RID] = [get_rid(), (player as CollisionObject3D).get_rid()]
		var at := Breakables.stray(level, from, player.global_position + Vector3(0, 0.6, 0) + side * 0.35, skip)
		if at != Vector3.INF:
			Effects.tracer(level, from, at)
			player.call("play_cue", "whiz")
			return false
	var past := to + side + direction * 1.5
	Effects.tracer(level, from, past)
	Effects.sparks(level, past, -direction)
	player.call("play_cue", "whiz")
	return false

# How much a guard sweeps their head: one hunting the agent looks all around
# where he lost him; on the way there, or over a mere noise, he only glances.
func scan_target() -> float:
	if state != GuardState.SEARCH:
		return 0.0
	return 0.35 if search_moving or not search_from_alert else 1.0

# Once the alarm has gone off anywhere on the site every guard is sharper for the
# rest of the job: they notice faster and see a little further. Stood down, less
# so, but never back to where he started.
const EDGE_BONUS := 0.25
const WARY_BONUS := 0.10
func on_edge() -> float:
	if not is_instance_valid(mission) or mission.get("alert_announced") != true:
		return 1.0
	return 1.0 + (WARY_BONUS if mission.get("stood_down") == true else EDGE_BONUS)

func site_on_alert() -> bool:
	return is_instance_valid(mission) and mission.get("alert_announced") == true and mission.get("stood_down") != true

# He knows who he is looking for: he saw him, or the alarm that told him is still on.
func knows_him() -> bool:
	return seen_him or (ever_alerted and not (is_instance_valid(mission) and mission.get("stood_down") == true))

# A stranger strolling where anyone may is not worth a second look, until this
# guard has heard an alarm: from then on he knows who he is looking for. A
# uniform gets further, but not past a man close enough to see whose face is in it.
# A glance does not see through a disguise or a false face. A man who stays in
# view, close enough, gets looked at twice; the senior ones come over to do it.
# Right under a guard's nose there is no fooling him.
const NOSE := 1.4
const DOUBLE_TAKE := {"rookie": 4.0, "regular": 3.0, "veteran": 2.2, "sergeant": 1.6}
const COMES_OVER := ["veteran", "sergeant"]
const COMES_OVER_PACE := 0.6
const STANDS_AT := 1.8
const LOOKS_TWICE := ["Hold on... do I know you?", "Wait. What's your name?", "Haven't seen you before."]
var scrutiny := 0.0
var query_wait := 0.0

func advance_scrutiny(delta: float) -> void:
	query_wait = maxf(0.0, query_wait - delta)
	if doubting:
		scrutiny = minf(1.0, scrutiny + delta / float(DOUBLE_TAKE.get(rank, DOUBLE_TAKE["regular"])))
	else:
		scrutiny = maxf(0.0, scrutiny - delta * 0.25)

func look_twice() -> void:
	face_player()
	var comes: bool = rank in COMES_OVER and scrutiny > 0.35 and gap_to_agent() > STANDS_AT
	var pace := walk_speed * COMES_OVER_PACE if comes else 0.0
	velocity.x = facing.x * pace
	velocity.z = facing.z * pace
	if scrutiny > 0.2 and query_wait <= 0.0:
		query_wait = 8.0
		say(LOOKS_TWICE[String(name).hash() % LOOKS_TWICE.size()], 2.4)

func passes_as_public() -> bool:
	doubting = false
	if knows_him() or state == GuardState.ALERT or state == GuardState.COVER:
		return false
	var dressed := agent_disguised()
	var worn: Dictionary = player.get("disguise") if dressed else {}
	var staff := Disguise.is_staff(worn)
	var cover := str(player.get("face_cover"))
	# Nobody takes a man in a balaclava for a guest, or for one of their own.
	if cover == Disguise.BALACLAVA:
		return false
	# Once there is trouble only a colleague's uniform still buys anything.
	if site_on_alert() and (not dressed or staff):
		return false
	if not (player.has_method("blends_in") and bool(player.call("blends_in"))):
		return false
	# How near he has to be to tell, by the uniform, the false face or the
	# description going round, whichever gives most away.
	var uniform := 0.0
	if dressed and not bool(player.call("in_public_zone")):
		uniform = Disguise.recognise_range(rank, bool(worn.get("stained", false)), site_on_alert(), staff)
	Reputation.ensure()
	var placed := Disguise.placed_range(rank, Reputation.face, cover)
	var gap := gap_to_agent()
	if gap >= maxf(uniform, maxf(Disguise.seen_through_range(rank, cover), placed)):
		return true
	doubting = sees_player()
	# A described face in plain view takes no second look; one dressed up does.
	if (dressed or not cover.is_empty()) and gap >= NOSE and scrutiny < 1.0:
		return true
	if doubting and gap < placed and not placing:
		placing = true
		speak("placed")
	return false

func agent_disguised() -> bool:
	return is_instance_valid(player) and player.has_method("disguised") and bool(player.call("disguised"))

# A curious guard must identify the player; a recently alerted guard can reacquire immediately.
func update_detection(delta: float, player_crouched: bool) -> void:
	if state == GuardState.ALERT or (state == GuardState.SEARCH and search_from_alert):
		enter_alert(false)
		return
	var murk := Darkness.NOTICE if agent_shadowed() and not torch_flushes() else 1.0
	# With shots in his ears he is looking for whoever fired them.
	var keyed_up := 2.5 if shots_heard > 0 else 1.0
	if agent_disguised() and not knows_him():
		murk *= Disguise.DOUBT
	suspicion = minf(1.0, suspicion + delta * (0.24 if player_crouched else 0.55) * murk * float(profile["notice"]) * on_edge() * keyed_up * recognition(gap_to_agent()) * Progress.notice_factor())
	state = GuardState.SUSPICIOUS
	search_from_alert = false
	if suspicion >= 1.0:
		enter_alert(true)

func gap_to_agent() -> float:
	if not is_inside_tree() or not is_instance_valid(player):
		return 0.0
	return player.global_position.distance_to(global_position)

static func recognition(distance: float) -> float:
	return lerpf(1.0, FAR_SHARE, clampf((distance - NEAR_LOOK) / (SIGHT_ROUND - NEAR_LOOK), 0.0, 1.0))

func enter_alert(reset_attack: bool) -> void:
	var new_alert := state != GuardState.ALERT and state != GuardState.COVER and not (state == GuardState.SEARCH and search_from_alert)
	state = GuardState.ALERT
	ever_alerted = true
	suspicion = 1.0
	cautious = false
	if reset_attack:
		attack_timer = ATTACK_INTERVAL * float(profile["react"])
	elif new_alert:
		# Even a man already hunting raises the gun before it goes off.
		attack_timer = maxf(attack_timer, GuardFire.TELEGRAPH + 0.2)
	if new_alert:
		cover_wait = float(profile["freeze"])
		if tactics:
			speak("startle")
	if new_alert and is_instance_valid(body):
		body.trigger_startle()
	if new_alert and is_instance_valid(mission):
		mission.call("notify_security_alert", self)

# A shared alert changes readiness, not personal perception or remembered positions.
func receive_security_alert(at := Vector3.INF, known := false) -> void:
	if health <= 0 or state == GuardState.ALERT or state == GuardState.COVER or (state == GuardState.SEARCH and search_from_alert):
		return
	ever_alerted = true
	# A shout from close by: he did not see anything, so he ducks and asks.
	if tactics and at.is_finite():
		take_cover(at, not known)
		return
	has_last_seen = false
	begin_search(true)
	attack_timer = ATTACK_INTERVAL
	if is_instance_valid(status):
		update_status()

func investigate_alarm(at: Vector3) -> void:
	if health <= 0 or state == GuardState.ALERT or state == GuardState.COVER or (state == GuardState.SEARCH and search_from_alert):
		return
	receive_security_alert()
	remember_sighting(at)
	search_moving = true
	plan_search_time()
	if is_instance_valid(status):
		update_status()

# Fictional gadget: only an unoccupied guard bites, and alert history stays.
func request_distraction(at := Vector3.INF) -> bool:
	if health <= 0 or state not in [GuardState.PATROL, GuardState.SUSPICIOUS]:
		return false
	if at.is_finite():
		return hear_noise(at)
	begin_search(false)
	if is_instance_valid(status):
		update_status()
	return true

# Lines for a noise nearby, and for working out that somebody is making them.
const LURE_LINES := {
	"rookie": ["W-what was that?", "Someone there?"],
	"veteran": ["Noise. Checking.", "Heard that."],
	"sergeant": ["I'll look into that.", "Stay sharp. Checking."],
	"": ["Hm? What was that?", "What was that noise?"],
}
const SEEN_THROUGH := ["That was thrown... from over there!", "Nice try. You're back that way!", "Again? Who's throwing things?"]
# Noises of this kind he has gone to look at.
var lures_heard := 0

# How many times he goes where the thing landed before he works out where it
# came from: a green man twice, anyone who has been around once.
func lure_patience() -> int:
	return 2 if rank in ["", "rookie", "regular"] and kind not in ["police", "swat", "soldier", "gunner", "sniper", "rocketeer", "juggernaut"] else 1

func free_to_investigate() -> bool:
	return health > 0 and not watching and state in [GuardState.PATROL, GuardState.SUSPICIOUS]

# Something thrown from "origin" has landed at "at" within his hearing.
func fall_for_lure(at: Vector3, origin: Vector3) -> bool:
	var wise := lures_heard >= lure_patience()
	if not free_to_investigate() or not request_distraction(origin if wise else at):
		return false
	var lines: Array = SEEN_THROUGH if wise else LURE_LINES.get(rank, LURE_LINES[""])
	say(lines[(String(name).hash() + lures_heard) % lines.size()], 2.4)
	lures_heard += 1
	return true

# Walks over to look. Not a sighting: it never raises the alarm by itself, and
# suspicion is left alone so noise cannot reset a guard who is making you out.
func hear_noise(at: Vector3) -> bool:
	if health <= 0 or watching or state == GuardState.ALERT or state == GuardState.COVER:
		return false
	if state == GuardState.SEARCH and search_moving and last_seen_position.distance_to(at) < 1.0:
		return true
	if state != GuardState.SEARCH:
		search_from_alert = false
	state = GuardState.SEARCH
	remember_sighting(at)
	search_moving = true
	search_remaining = SEARCH_DURATION
	search_linger = 0.0
	route.clear()
	plan_search_time()
	if is_instance_valid(status):
		update_status()
	return true

# Free to go and see why a light is out.
func can_check_lamp() -> bool:
	return not watching and (state in [GuardState.PATROL, GuardState.SUSPICIOUS] or (state == GuardState.SEARCH and not search_from_alert and search_linger <= 0.0))

# He walks over slowly, torch in hand, and sweeps the place.
func check_lamp(spot: Vector3, line: String) -> void:
	if health <= 0 or not can_check_lamp():
		return
	speak(line)
	state = GuardState.SEARCH
	search_from_alert = false
	remember_sighting(spot)
	search_moving = true
	cautious = true
	search_linger = LAMP_LINGER
	search_remaining = SEARCH_LIMIT
	route.clear()
	plan_search_time()
	if is_instance_valid(status):
		update_status()

# A silent takedown needs an unaware guard, within reach, from behind.
func open_to_takedown(from: Vector3) -> bool:
	if health <= 0 or ((watching or state == GuardState.ALERT) and not surrendered):
		return false
	var offset := from - global_position
	if absf(offset.y) > 0.6:
		return false
	offset.y = 0.0
	var distance := offset.length()
	# A man with his hands up can be put out from any side.
	return distance > 0.01 and distance <= TAKEDOWN_REACH and (surrendered or facing.dot(offset / distance) < -0.3)

func take_down(from: Vector3) -> bool:
	if not open_to_takedown(from):
		return false
	# No blood on a man put down by hand: his clothes are worth more. He is out
	# cold, and a colleague can bring him round.
	set_meta("clean_clothes", true)
	set_meta("knocked", true)
	Effects.puff(get_parent(), global_position)
	fall(global_position - from)
	return true

# The wire or the knife: he does not get up again. "how" is "strangled" or
# "stabbed"; only the blade leaves blood on him.
func finish_by_hand(from: Vector3, how: String) -> bool:
	if health <= 0 or (not held and not open_to_takedown(from)):
		return false
	held = false
	body.choking = false
	set_meta(how, true)
	if how == "strangled":
		set_meta("clean_clothes", true)
	Effects.puff(get_parent(), global_position)
	fall(global_position - from)
	return true

# Dead by somebody's hand, as opposed to out cold, asleep or unlucky.
func killed() -> bool:
	return health <= 0 and not has_meta("accident") and (has_meta("strangled") or not has_meta("clean_clothes"))

# Shaken awake: back on his feet, shaken and looking for whoever did it.
func revive() -> bool:
	if health > 0 or not has_meta("knocked") or bool(get("stashed")):
		return false
	remove_meta("knocked")
	remove_meta("clean_clothes")
	health = maxi(1, ceili(full_health * 0.5))
	body.stand_up()
	if collision_kept != Vector2i.ZERO:
		collision_layer = collision_kept.x
		collision_mask = collision_kept.y
	set("found", false)
	status.position.y = 2.05
	cautious = true
	ever_alerted = true
	last_seen_position = global_position
	has_last_seen = true
	begin_search(false)
	say("Somebody jumped me!", 2.6)
	update_status()
	return true

func fall(incoming_world: Vector3) -> void:
	hang_up()
	health = 0
	state = GuardState.DOWN
	keying = false
	weapon_up = false
	if is_instance_valid(speech):
		speech.visible = false
	if collision_layer != 0:
		collision_kept = Vector2i(collision_layer, collision_mask)
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	held = false
	waking = null
	# Whoever this guard had found has not been reported yet.
	if body_report_remaining > 0.0 and is_instance_valid(reported_body):
		reported_body.set("found", false)
	body_report_remaining = 0.0
	var local_travel := body.global_transform.basis.inverse() * incoming_world
	body.begin_collapse(Vector2(local_travel.x, local_travel.z), int(absf(global_position.x * 73.0 + global_position.z * 131.0)) + get_index())
	drop_torch()
	update_status()

# Small things on him that a careful shot takes without wounding him: the torch
# or the gun in his hand, the radio on his shoulder. Returns {part, point} for
# the one this line passes through, or nothing. From behind, he is in the way.
func shootable_in_line(from: Vector3, to: Vector3) -> Dictionary:
	if health <= 0 or facing.dot((from - global_position).normalized()) < -0.2:
		return {}
	var parts: Array = []
	if torch != null and torch.lit:
		parts.append(["torch", torch.global_position, LENS_HIT])
	if not disarmed and not Weapons.heavy(BodyLoot.carried_weapon(kind)) and body.held_prop.visible and is_instance_valid(body.pistol_node):
		parts.append(["gun", body.pistol_node.global_position, GUN_HIT])
	if not radio_broken and is_instance_valid(radio_prop):
		parts.append(["radio", radio_prop.global_position, RADIO_HIT])
	var found := {}
	var best := INF
	for part in parts:
		var at: Vector3 = part[1]
		var off := at.distance_to(Geometry3D.get_closest_point_to_segment(at, from, to))
		if off <= float(part[2]) and off < best:
			best = off
			found = {"part": part[0], "point": at}
	return found

# It bursts in his hand or on his shoulder. No wound, but he jumps and loses
# whatever he was doing; then he does what the loss leaves him.
func shoot_off(part: String, shooter: Vector3) -> void:
	if health <= 0:
		return
	var at := Vector3.INF
	var line := ""
	match part:
		"torch":
			if torch.broken:
				return
			at = torch.global_position
			torch.broken = true
			torch.lit = false
			torch.visible = false
			body.torch_out = false
			line = ["JESUS!", "WHAT THE—!", "AH! MY HAND!"][absi(String(name).hash()) % 3]
		"gun":
			if disarmed:
				return
			at = body.pistol_node.global_position
			lose_gun(shooter)
			line = "MY GUN!"
		"radio":
			if radio_broken:
				return
			at = radio_prop.global_position
			radio_broken = true
			radioed = true
			radio_clock = -1.0
			radio_prop.visible = false
			line = "MY RADIO!"
	Effects.sparks(get_parent(), at, facing)
	body.trigger_startle()
	startled = STARTLED
	burst_left = 0
	keying = false
	say(line, 2.4)
	if disarmed:
		threat = shooter
		if state != GuardState.ALERT and state != GuardState.COVER:
			enter_alert(true)
		give_up_or_run(shooter)
	elif state != GuardState.COVER and not (tactics and take_cover(shooter, not watching)):
		enter_alert(true)
	# Last, so that going for cover or raising the alarm does not rearm him early.
	attack_timer = maxf(attack_timer, STARTLED + GuardFire.TELEGRAPH)
	update_status()

# His weapon goes on the floor, the worse for the hit, and off his own body.
func lose_gun(shooter: Vector3, harm := 0.2) -> void:
	disarmed = true
	set_meta("disarmed", true)
	weapon_up = false
	swing = -1.0
	blind_left = 0
	if arms != null:
		arms.stand_down()
	body.lose_weapon()
	if not baton and is_instance_valid(mission) and mission.get("drops") != null:
		var weapon := BodyLoot.carried_weapon(kind)
		var condition := maxf(0.1, BodyLoot.condition_for(kind, get_index(), grade) - harm)
		var away := global_position - shooter
		var yaw := atan2(away.x, away.z) + randf_range(-0.8, 0.8)
		(mission.get("drops") as Node3D).call("leave", {"kind": "weapon", "weapon": weapon, "condition": condition}, global_position, yaw)

# Old hands only listen to somebody who knows how to talk to them; a sergeant
# never. Nobody gives up with a friend close by.
func can_hold_up(negotiator: bool) -> bool:
	if health <= 0 or disarmed or surrendered or kind not in ["patrol", "police"]:
		return false
	if state not in [GuardState.PATROL, GuardState.SUSPICIOUS, GuardState.SEARCH]:
		return false
	if rank not in (["", "rookie", "regular", "veteran"] if negotiator or baton else ["", "rookie", "regular"]):
		return false
	for other in SceneGroups.under(get_parent(), ["field_security"]):
		if other != self and int(other.get("health")) > 0 and global_position.distance_to((other as Node3D).global_position) < HOLD_UP_ALONE:
			return false
	return true

# The gun goes on the floor, unharmed, and he turns round with his hands up.
func hold_up(by: Vector3) -> void:
	lose_gun(by, 0.0)
	surrendered = true
	unwatched = 0.0
	state = GuardState.ALERT
	threat = by
	radio_clock = -1.0
	burst_left = 0
	keying = false
	body.hands_up = true
	face_toward(by)
	say("DON'T SHOOT!", 2.4)
	update_status()

# A green hand with a gun in front of him puts his hands up; the rest, and anyone
# far enough off to chance it, run for help.
func give_up_or_run(shooter: Vector3) -> void:
	var close := global_position.distance_to(shooter) <= SURRENDER_RANGE
	if close and rank in ["", "rookie", "regular"] and kind in ["patrol", "police", "heavy"]:
		surrendered = true
		unwatched = 0.0
		state = GuardState.ALERT
		body.hands_up = true
	else:
		run_for_help()

func run_for_help() -> void:
	if surrendered:
		say("GET HELP! HELP!", 2.4)
	surrendered = false
	body.hands_up = false
	var from := threat if threat != Vector3.INF else global_position + facing * 3.0
	var found := GuardCover.find(self, from, float(profile["cover_range"]) * COVER_WIDEN) if is_inside_tree() else {}
	refuge = found["cover"] if not found.is_empty() else (fall_back_point(from) if is_inside_tree() else global_position)
	flight_time = 0.0
	route.clear()
	state = GuardState.COVER
	open_cover = false
	set_tactic(Tactic.RUN)
	if not radioed and not radio_broken:
		radio_clock = 0.8

# With nothing to shoot back with: hands up while somebody has him covered, else
# to cover and on the radio.
func advance_disarmed(delta: float, visible: bool) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	weapon_up = false
	if surrendered:
		if visible:
			unwatched = 0.0
			remember_sighting(player.global_position)
			threat = player.global_position
			face_player()
		elif player.get("weapon_drawn") == true and global_position.distance_to(player.global_position) <= COVERED_RANGE:
			unwatched = 0.0
		else:
			unwatched += delta
		if unwatched > SURRENDER_PATIENCE:
			run_for_help()
		return
	if tactic == Tactic.RUN:
		flight_time += delta
		if go_to(refuge, COVER_RUN, 0.2) or flight_time > 8.0:
			set_tactic(Tactic.HOLD)
		return
	face_toward(threat)
	advance_radio(delta)

# The handset on his left shoulder: how he calls it in, and something to shoot.
func clip_radio() -> void:
	radio_prop = Node3D.new()
	radio_prop.name = "Radio"
	body.torso.add_child(radio_prop)
	radio_prop.position = Vector3(-0.15, 0.47, -0.145)
	var shell := Kinds.standard()
	shell.albedo_color = Color(0.11, 0.12, 0.13)
	shell.roughness = 0.45
	var glow := Kinds.flat()
	glow.albedo_color = Color(0.2, 1.0, 0.35)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# The case and aerial are one draw.
	var case_box := BoxMesh.new()
	case_box.size = Vector3(0.056, 0.105, 0.036)
	var aerial := BoxMesh.new()
	aerial.size = Vector3(0.010, 0.085, 0.010)
	var lamp := BoxMesh.new()
	lamp.size = Vector3(0.012, 0.012, 0.006)
	var cased := MeshData.from_arrays(MeshData.merged([[case_box, Transform3D.IDENTITY], [aerial, Transform3D(Basis.IDENTITY, Vector3(-0.016, 0.092, 0.0))]]))
	for piece in [[cased, Vector3.ZERO, shell], [lamp, Vector3(0.012, 0.028, -0.020), glow]]:
		var part := MeshInstance3D.new()
		part.mesh = piece[0]
		part.position = piece[1]
		part.material_override = piece[2]
		radio_prop.add_child(part)
	# Too small to see from across a room.
	(radio_prop.get_child(1) as MeshInstance3D).visibility_range_end = VisualRig.DETAIL_RANGE

# A torch in his hand stays on where it lands, and can be picked up.
func drop_torch() -> void:
	if torch == null or not torch.lit or not is_instance_valid(mission) or mission.get("drops") == null:
		return
	var beside := global_position + facing.cross(Vector3.UP) * -0.7
	(mission.get("drops") as Node3D).call("leave", {"kind": "torch", "yaw": rotation.y + randf_range(-0.7, 0.7)}, beside, rotation.y + PI)
	torch.lit = false
	torch.visible = false
	# It is on the floor now; a man who comes round does not have another.
	torch.broken = true

func can_see_body(at: Vector3) -> bool:
	var origin := global_position + Vector3(0, 1.65, 0)
	var target := at + Vector3(0, 0.25, 0)
	# Cheapest tests first: most bodies on a big site are nowhere near him.
	var away := origin.distance_to(target)
	if away > BODY_SIGHT:
		return false
	var horizontal := Vector3(target.x - origin.x, 0, target.z - origin.z)
	if horizontal.length() > 0.65 and facing.dot(horizontal.normalized()) < 0.35:
		return false
	# A body left in the dark is found from much closer.
	if away > BODY_SIGHT_DARK and Darkness.covers(get_parent(), at) and not torch_lights(at):
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.exclude = [get_rid(), player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

# His own beam on it, or a dropped torch lying beside it.
func torch_lights(at: Vector3) -> bool:
	if torch != null and torch.covers(at - global_position, facing):
		return true
	var drops: Node = mission.get("drops") if is_instance_valid(mission) else null
	return drops != null and drops.call("lit_near", at)

# Walk to a fallen colleague, then call it in unless stopped first. A body
# somebody else reported still ends the quiet shift for whoever walks past it.
func spot_body() -> void:
	for member in SceneGroups.under(get_parent(), ["field_security", "civilian_down"]):
		if member == self:
			continue
		var id: int = member.get_instance_id()
		# A civilian's find has not reached anyone on duty yet.
		var handled := bool(member.get("found")) and not member.has_meta("civilian_find")
		if int(member.get("health")) > 0 or (handled and seen_bodies.has(id)):
			continue
		var at := (member as Node3D).global_position
		if not can_see_body(at):
			continue
		seen_bodies[id] = true
		# Asleep on the job: a kick and a word, not a call to arms.
		if member.has_meta("asleep"):
			member.set("found", true)
			say("Asleep? On my shift?!", 2.4)
			hear_noise(at)
			return
		# It looks like bad luck: worth a look, not a call to arms.
		if member.has_meta("accident"):
			member.set("found", true)
			speak("accident")
			hear_noise(at)
			return
		speak("mate_down")
		if handled:
			ever_alerted = true
			hear_noise(at)
			continue
		member.remove_meta("civilian_find")
		member.set("found", true)
		reported_body = member as Node3D
		body_report_remaining = BODY_REPORT_DELAY
		if member.has_meta("knocked"):
			waking = member as Node3D
			wake_clock = 0.0
		hear_noise(at)
		return

# Close enough and left in peace, he brings a knocked out man round.
func advance_waking(delta: float) -> void:
	if waking == null:
		return
	if not is_instance_valid(waking) or int(waking.get("health")) > 0 or bool(waking.get("stashed")):
		waking = null
		return
	var carried: Variant = mission.get("drag").get("carried") if is_instance_valid(mission) and mission.get("drag") != null else null
	if carried == waking or global_position.distance_to(waking.global_position) > WAKE_REACH:
		wake_clock = 0.0
		return
	wake_clock += delta
	if wake_clock >= WAKE_SECONDS:
		waking.call("revive")
		waking = null

func advance_body_report(delta: float) -> void:
	advance_waking(delta)
	if body_report_remaining <= 0.0 or health <= 0:
		return
	body_report_remaining = maxf(0.0, body_report_remaining - delta)
	if body_report_remaining <= 0.0 and is_instance_valid(reported_body) and is_instance_valid(mission) and not radio_broken:
		var words := "DISPATCH / Civilian down, shots fired. All units." if reported_body.is_in_group("civilian_down") else "DISPATCH / Officer down. All units."
		if baton:
			words = "SECURITY / Man down! Somebody is in here."
		# Somebody left lying there is trouble enough to phone about.
		mission.set("body_found", true)
		mission.call("raise_external_alarm", reported_body.global_position, words)
		var away := global_position - reported_body.global_position
		away.y = 0.0
		scene_post = reported_body.global_position + (away.normalized() if away.length() > 0.1 else Vector3.RIGHT) * 2.2
		scene_remaining = SCENE_WATCH
		cautious = true

func begin_search(from_alert: bool) -> void:
	state = GuardState.SEARCH
	search_from_alert = from_alert
	search_remaining = SEARCH_DURATION * float(profile["search"])
	search_linger = 0.0
	cautious = false
	search_moving = from_alert and has_last_seen
	velocity.x = 0.0
	velocity.z = 0.0
	route.clear()
	study_spot()
	plan_search_time()

# A noise or a dead lamp, not a man he has seen: he stares at it, then glances
# to either side, long enough to be crept up on. Only a hunt turns him round.
const LOOK_AT_IT := 7.0
const STARE := 3.0
const GLANCE := 0.6
var studied := Vector3.ZERO
var study_clock := 0.0

func study_spot() -> void:
	studied = facing
	study_clock = 0.0

# An alarm reaches the whole site in one frame, and a path across it costs some
# milliseconds: only one guard works his out per frame, the rest a beat later.
static var path_frame := -1
var plan_due := false

# Allow for the walk there, then a moment to look around.
func plan_search_time() -> void:
	plan_due = false
	if not search_moving or not is_inside_tree():
		return
	route_goal = last_seen_position
	if Engine.get_physics_frames() == path_frame:
		plan_due = true
		route.clear()
		search_remaining = SEARCH_LIMIT * float(profile["search"])
		return
	path_frame = Engine.get_physics_frames()
	route = NavGrid.for_level(get_parent()).route(global_position, route_goal)
	var length := 0.0
	var from := global_position
	for point in route:
		length += Vector2(point.x - from.x, point.z - from.z).length()
		from = point
	search_remaining = clampf(length / walk_speed + 2.5, SEARCH_DURATION, SEARCH_LIMIT) * float(profile["search"])
	# He goes slowly with a torch: the walk takes longer and the looking comes after.
	if search_linger > 0.0:
		search_remaining = length / (walk_speed * 0.8) + search_linger

# The next point to walk to on the way to "goal", around walls where needed.
func steer(at: Vector3, goal: Vector3) -> Vector3:
	if not is_inside_tree():
		return goal
	if route.is_empty() or not route_goal.is_equal_approx(goal):
		route_goal = goal
		route = NavGrid.for_level(get_parent()).route(at, goal)
	while route.size() > 1 and Vector2(route[0].x - at.x, route[0].z - at.z).length() < 0.2:
		route.remove_at(0)
	return route[0]

func remember_sighting(at: Vector3) -> void:
	last_seen_position = at
	has_last_seen = true

# Uses only the last visible position, never the hidden player's current position.
func advance_search(delta: float, at: Vector3) -> void:
	search_remaining = maxf(0.0, search_remaining - delta)
	if search_remaining <= 0.0:
		state = GuardState.PATROL
		suspicion = 0.0
		search_from_alert = false
		search_moving = false
		has_last_seen = false
		velocity.x = 0.0
		velocity.z = 0.0
		route.clear()
		return
	if search_moving and plan_due:
		plan_search_time()
		if plan_due:
			velocity.x = 0.0
			velocity.z = 0.0
			return
	if search_moving:
		var offset := last_seen_position - at
		offset.y = 0.0
		if offset.length() > 0.45 and search_remaining > 1.5:
			var heading := steer(at, last_seen_position) - at
			heading.y = 0.0
			# The end of the route can fall short of a target inside furniture.
			if heading.length() > 0.05:
				facing = heading.normalized()
				var pace := walk_speed * (0.8 if cautious else 1.0)
				velocity.x = facing.x * pace
				velocity.z = facing.z * pace
				return
		search_moving = false
		study_spot()
		if not search_from_alert and search_linger <= 0.0:
			search_remaining = maxf(search_remaining, LOOK_AT_IT)
	velocity.x = 0.0
	velocity.z = 0.0
	if search_from_alert:
		facing = facing.rotated(Vector3.UP, delta * 1.4)
		return
	if studied == Vector3.ZERO:
		study_spot()
	study_clock += delta
	facing = studied.rotated(Vector3.UP, sin(maxf(0.0, study_clock - STARE) * 0.9) * GLANCE)

func face_player() -> void:
	var direction := player.global_position - global_position
	direction.y = 0.0
	if direction.length_squared() > 0.001:
		facing = direction.normalized()

# Standing over the scene: go to the post, then turn slowly one way and the other.
func hold_scene(delta: float) -> void:
	scene_remaining = maxf(0.0, scene_remaining - delta)
	var offset := scene_post - global_position
	offset.y = 0.0
	if offset.length() > 0.5:
		var heading := steer(global_position, scene_post) - global_position
		heading.y = 0.0
		if heading.length() > 0.05:
			facing = heading.normalized()
			velocity.x = facing.x * walk_speed * 0.8
			velocity.z = facing.z * walk_speed * 0.8
			return
	velocity.x = 0.0
	velocity.z = 0.0
	scene_turn += delta
	facing = facing.rotated(Vector3.UP, sin(scene_turn * 0.9) * delta * 1.6)

# Nobody strolls after an alarm or a body: the gun stays up.
func wary() -> bool:
	return ever_alerted and health > 0 and state == GuardState.PATROL

func patrol(delta: float) -> void:
	if scene_remaining > 0.0 and scene_post != Vector3.INF:
		hold_scene(delta)
		return
	if off_duty(delta):
		return
	if pause_time > 0.0:
		pause_time -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		return
	if patrol_points.size() < 2:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var target: Vector3 = patrol_points[waypoint % patrol_points.size()]
	var offset := target - global_position
	offset.y = 0.0
	if offset.length() < 0.15:
		waypoint = (waypoint + 1) % patrol_points.size()
		if wary():
			pause_time = 0.2
		elif strolling():
			breathe(0.8)
		else:
			pause_time = 0.8
		velocity.x = 0.0
		velocity.z = 0.0
		return
	if strolling():
		walked += delta
		# Part way along he stops, his back to where he came from.
		if walked >= BREATHER_EVERY.x + (BREATHER_EVERY.y - BREATHER_EVERY.x) * whim():
			breathe(0.0)
			velocity.x = 0.0
			velocity.z = 0.0
			return
	var heading := steer(global_position, target) - global_position
	heading.y = 0.0
	facing = heading.normalized()
	var pace := walk_speed * (WARY_PACE if wary() else 1.0)
	velocity.x = facing.x * pace
	velocity.z = facing.z * pace

# A calm man on an ordinary round stands about now and then, which is when he
# can be caught up with. Not one minding somebody, and not once he is uneasy.
const BREATHER_EVERY := Vector2(7.0, 13.0)
const BREATHER_SECONDS := Vector2(2.5, 4.5)

func strolling() -> bool:
	return at_ease() and not wary() and not has_meta("escort")

# Uneven from man to man and from stop to stop, and the same every run.
func whim() -> float:
	return fposmod(float(absi(String(name).hash()) % 97) / 97.0 + float(breathers) * 0.618, 1.0)

func breathe(at_least: float) -> void:
	pause_time = maxf(at_least, lerpf(BREATHER_SECONDS.x, BREATHER_SECONDS.y, whim()))
	walked = 0.0
	breathers += 1

# --- Off duty (see guard_routines.gd) -------------------------------------

var easy_time := 0.0
var easy_face := Vector3.INF
var errand := Vector3.INF

# Nothing on his mind and nothing to report.
func at_ease() -> bool:
	return health > 0 and state == GuardState.PATROL and not watching and suspicion <= 0.0 and shots_heard == 0 and body_report_remaining <= 0.0 and scene_remaining <= 0.0

# Only the site's own men idle about, and not once the alarm has gone.
func idle_for_routine() -> bool:
	return kind in ["patrol", "heavy"] and at_ease() and not wary() and on_edge() <= 1.0

func stand_easy(seconds: float, face: Vector3) -> void:
	easy_time = seconds
	easy_face = face
	errand = Vector3.INF

func go_on_errand(to: Vector3) -> void:
	errand = to
	easy_time = 0.0

func light_up() -> void:
	if body != null:
		body.smoking = true

func end_routine() -> void:
	easy_time = 0.0
	errand = Vector3.INF
	if body != null:
		body.put_out()

# Standing about or going somewhere off the round. Returns whether it took the step.
func off_duty(delta: float) -> bool:
	if suspicion > 0.0 or wary():
		return false
	if easy_time > 0.0:
		easy_time -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		var to := easy_face - global_position
		to.y = 0.0
		if easy_face.is_finite() and to.length() > 0.1:
			facing = to.normalized()
		return true
	if errand == Vector3.INF:
		return false
	velocity.x = 0.0
	velocity.z = 0.0
	if Vector2(errand.x - global_position.x, errand.z - global_position.z).length() > 0.3:
		var heading := steer(global_position, errand) - global_position
		heading.y = 0.0
		if heading.length() > 0.05:
			facing = heading.normalized()
			velocity.x = facing.x * walk_speed
			velocity.z = facing.z * walk_speed
	return true

# Sideways sliding or backward displacement is not progress toward the waypoint.
static func forward_progress(commanded: Vector3, actual: Vector3) -> float:
	var direction := Vector3(commanded.x, 0, commanded.z).normalized()
	return maxf(0.0, direction.dot(Vector3(actual.x, 0, actual.z)))

# Recover a stalled authored waypoint without teleporting or bypassing collisions.
func observe_patrol_progress(delta: float, commanded: bool, progress_speed: float) -> void:
	if not commanded or progress_speed >= walk_speed * mobility() * 0.2 or patrol_points.size() < 2:
		patrol_stall_time = 0.0
		return
	patrol_stall_time += maxf(0.0, delta)
	if patrol_stall_time >= PATROL_STALL_LIMIT:
		waypoint = (waypoint + 1) % patrol_points.size()
		pause_time = 0.8
		patrol_stall_time = 0.0
		route.clear()
		velocity.x = 0.0
		velocity.z = 0.0

func sees_player() -> bool:
	var origin := global_position + Vector3(0, 1.15 if ducked else GuardCover.STANDING_EYE, 0)
	var target := player.global_position + Vector3(0, float(player.call("eye_height")), 0)
	var offset := target - origin
	var hostile := state == GuardState.ALERT or state == GuardState.SEARCH or state == GuardState.COVER
	# If the agent can see him across a lit hall, he can see the agent.
	var crouching := bool(player.get("crouched"))
	var fighting := state == GuardState.ALERT or state == GuardState.COVER
	var hunting := state == GuardState.SEARCH or shots_heard > 0
	var keen := float(profile["sight"]) * on_edge()
	var sight_range := SIGHT_FIGHT if fighting else SIGHT_HUNT if hunting else (SIGHT_ROUND_LOW if crouching else SIGHT_ROUND) * keen
	# Darkness only ever shortens it, so out of range needs no look at the lamps.
	if offset.length() > maxf(sight_range, GuardTorch.SEES):
		return false
	if agent_shadowed():
		sight_range = (DARK_FIGHT if fighting else DARK_HUNT if hunting else DARK_ROUND * keen) * (DARK_LOW if crouching else 1.0)
	if torch != null and torch.covers(offset, facing):
		sight_range = maxf(sight_range, GuardTorch.SEES)
	if offset.length() > sight_range:
		return false
	var horizontal := Vector3(offset.x, 0, offset.z)
	if not (state == GuardState.ALERT or state == GuardState.COVER) and out_of_view(horizontal):
		return false
	# One face among many, unless he is close enough to pick it out.
	if offset.length() > Crowd.PICKED_OUT and Crowd.hides(get_parent(), player):
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider") == player

# Ahead of him, or at his side and all but touching: never at his back, however
# close. Two bodies touch at 0.64 m, so a plain "too close to miss" covered it.
func out_of_view(flat: Vector3) -> bool:
	var bearing := facing.dot(flat.normalized())
	return bearing < 0.5 and (flat.length() > 0.65 or bearing < -0.3)

# Something moving where no lamp reaches: not him to the eye, but somebody.
func sees_shape() -> bool:
	if not is_inside_tree() or not is_instance_valid(player) or not agent_shadowed() or passes_as_public():
		return false
	if Vector2(player.velocity.x, player.velocity.z).length() < SHAPE_MOVING:
		return false
	var offset := player.global_position - global_position
	var far := SHAPE_SIGHT_LOW if bool(player.get("crouched")) else SHAPE_SIGHT
	if offset.length() > far * float(profile["sight"]) * on_edge():
		return false
	var flat := Vector3(offset.x, 0, offset.z)
	if out_of_view(flat):
		return false
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, GuardCover.STANDING_EYE, 0), player.global_position + Vector3(0, float(player.call("eye_height")), 0))
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider") == player

# "Hey! Halt!": he goes to see, and one that keeps moving gives itself away.
func challenge(delta: float) -> void:
	var at := player.global_position
	if challenge_wait <= 0.0:
		challenge_wait = CHALLENGE_EVERY
		speak("halt")
		hear_noise(at)
	remember_sighting(at)
	var away := at - global_position
	away.y = 0.0
	if away.length() > 0.1:
		facing = away.normalized()
	velocity.x = 0.0
	velocity.z = 0.0
	var low := DARK_LOW if bool(player.get("crouched")) else 1.0
	suspicion = minf(1.0, suspicion + delta * SHAPE_NOTICE * low * float(profile["notice"]) * on_edge() * (2.5 if shots_heard > 0 else 1.0) * recognition(away.length()) * Progress.notice_factor())
	if suspicion >= 1.0:
		enter_alert(true)
	elif state == GuardState.PATROL:
		state = GuardState.SUSPICIOUS

func agent_shadowed() -> bool:
	return is_instance_valid(player) and get_parent() != null and Darkness.hides(get_parent(), player)

func torch_on_agent() -> bool:
	return torch != null and torch.covers(player.global_position - global_position, facing)

# Full in the beam: caught, crouched or not, as if the lights were on.
func torch_flushes() -> bool:
	return torch_on_agent() and gap_to_agent() <= GuardTorch.FLUSHES

func receive_hit(amount: int) -> void:
	receive_hit_from(amount, Vector3.ZERO)

func mobility() -> float:
	return HitZones.leg_mobility(leg_wounds)

# Where on the guard a point in the world sits, as a part of the body.
func zone_at(world_point: Vector3) -> int:
	# Kept for the flinch: which side of him the round went in.
	wound_point = world_point
	var local := to_local(world_point)
	if ducked:
		local.y *= STAND_HEIGHT / GuardCover.DUCK_HEIGHT
	return HitZones.classify(local)

var wound_point := Vector3.ZERO
var wound_zone := HitZones.Zone.TORSO
var wound_side := 0.0

# A round that struck a known part. A head shot kills outright; limbs take
# less damage but leave a mark that lasts.
func receive_zone_hit(amount: int, zone: int, incoming_world: Vector3) -> void:
	if health <= 0:
		return
	knows_gunfire = true
	# A head shot kills whatever the round is worth: soft or worn ammunition that
	# rounds to no damage elsewhere on the body still ends it here.
	if zone == HitZones.Zone.HEAD:
		if helmet > 0:
			helmet -= 1
			Effects.sparks(get_parent(), global_position + Vector3(0, 1.75, 0), -incoming_world.normalized())
			shout("HELMET HELD!")
			wound_zone = zone
			receive_hit_from(1, incoming_world)
			wound_zone = HitZones.Zone.TORSO
			return
		fall(incoming_world)
		return
	wound_side = signf(body.to_local(wound_point).x)
	if amount <= 0:
		# A round too worn to wound still lands: he jolts and knows he is shot at.
		wound_zone = zone
		react_to_hit(incoming_world)
		wound_zone = HitZones.Zone.TORSO
		wound_side = 0.0
		return
	if zone == HitZones.Zone.LEG:
		leg_wounds = mini(HitZones.MAX_LEG_WOUNDS, leg_wounds + 1)
	elif zone == HitZones.Zone.ARM:
		arm_wounded = true
	wound_zone = zone
	receive_hit_from(HitZones.damage_for(zone, amount), incoming_world)
	wound_zone = HitZones.Zone.TORSO
	wound_side = 0.0

func receive_hit_from(amount: int, incoming_world: Vector3) -> void:
	if health <= 0 or amount <= 0:
		return
	health = maxi(0, health - amount)
	if health == 0:
		fall(incoming_world)
	else:
		react_to_hit(incoming_world)

# A hit breaks a man's aim for a moment, though not again straight away.
const STAGGER := 0.35
const STAGGER_REST := 1.5
var stagger_ready_frame := 0

func stagger() -> void:
	var now := Engine.get_physics_frames()
	if now < stagger_ready_frame:
		return
	stagger_ready_frame = now + int(STAGGER_REST * Engine.physics_ticks_per_second)
	attack_timer = maxf(attack_timer, STAGGER)
	warned = false

# He is hit and still standing.
func react_to_hit(incoming_world: Vector3) -> void:
	hang_up()
	stagger()
	swing = -1.0
	var local_travel := body.global_transform.basis.inverse() * incoming_world
	body.trigger_impact(Vector2(local_travel.x, local_travel.z), wound_zone, wound_side)
	if surrendered:
		run_for_help()
	# A surviving hit is an actual alert, even before the next physics tick.
	if state == GuardState.COVER:
		# A call in progress is cut off; he keys the mic again once he can.
		if keying:
			keying = false
			radio_clock = 1.2
		speak("hit")
		# Winged while leaning out: straight back down.
		if tactic == Tactic.PEEK:
			burst_left = 0
			set_tactic(Tactic.RUN)
	elif state != GuardState.ALERT:
		enter_alert(true)
	update_status()

# His tag gives nothing away that the eye could not: none over a distant man in
# the dark.
const TAG_SEEN := 10.0

func update_status() -> void:
	if status == null:
		return
	status.visible = gap_to_agent() < TAG_SEEN or not is_inside_tree() or (torch != null and torch.lit) or not Darkness.covers(get_parent(), global_position)
	if not status.visible:
		return
	if health == 0:
		status.text = "DOWN"
		status.modulate = Color(0.55, 0.65, 0.65)
	elif phoning > 0.0:
		status.text = "ON THE PHONE"
		status.modulate = Color(0.55, 0.75, 1.0)
	elif state == GuardState.COVER:
		status.text = rank_prefix() + ("CALLING IT IN" if keying else ("LEANING OUT" if tactic == Tactic.PEEK else "TAKING COVER"))
		status.modulate = Color(1.0, 0.42, 0.22)
	elif surrendered:
		status.text = "SURRENDERED"
		status.modulate = Color(0.75, 0.85, 1.0)
	elif body_report_remaining > 0.0:
		status.text = "OFFICER DOWN!"
		status.modulate = Color(1.0, 0.26, 0.20)
	elif state == GuardState.ALERT:
		status.text = rank_prefix() + ("ALERT" if leg_wounds == 0 else "ALERT · LIMPING")
		status.modulate = Color(1.0, 0.26, 0.20)
	elif state == GuardState.SEARCH:
		status.text = rank_prefix() + (("CHECKING LAST SIGHTING" if search_moving else "SEARCHING") if search_from_alert else "INVESTIGATING")
		status.modulate = Color(1.0, 0.78, 0.28)
	elif listening > 0.0:
		status.text = rank_prefix() + "LISTENING"
		status.modulate = Color(1.0, 0.78, 0.28)
	elif suspicion > 0.0:
		status.text = "SUSPICION %d%%" % int(suspicion * 100.0)
		status.modulate = Color(1.0, 0.64, 0.24)
	else:
		status.text = rank_prefix() + "PATROL"
		status.modulate = Color(0.55, 0.85, 0.65)

func rank_prefix() -> String:
	var tag: String = KINDS.get(kind, {}).get("tag", GuardRank.tag(rank))
	return "" if tag == "" else tag + " · "

# --- Under fire -----------------------------------------------------------

# A fresh alert with the agent in view: after a beat to react, look for cover
# instead of standing in the open. Someone right on top of him is fought.
func consider_cover(delta: float) -> bool:
	if not tactics:
		return false
	# A baton only takes cover from a gun he cannot reach.
	if baton and (player.get("weapon_drawn") != true or gap_to_agent() <= BATON_CHARGE):
		return false
	cover_wait = maxf(0.0, cover_wait - delta)
	if cover_wait > 0.0 or cover_cooldown > 0.0:
		return false
	var gap := player.global_position - global_position
	gap.y = 0.0
	if gap.length() < 2.5:
		return false
	return take_cover(player.global_position, false)

# Move to somewhere "at" cannot see. Unseen means shots or a shout he only heard:
# he ducks, shouts and asks what is going on, and has no sighting of anyone.
func take_cover(at: Vector3, unseen: bool) -> bool:
	if not is_inside_tree() or health <= 0:
		return false
	var found := GuardCover.find(self, at, float(profile["cover_range"]))
	# Nothing close: anything is better than standing in the open.
	if found.is_empty():
		found = GuardCover.find(self, at, float(profile["cover_range"]) * COVER_WIDEN)
	open_cover = false
	if found.is_empty():
		if not unseen:
			cover_cooldown = 2.0
			return false
		# Nowhere to hide: back away from where it came from and cover that
		# direction on his feet. Kneeling in the open is not cover.
		found = {"cover": fall_back_point(at), "peek": Vector3.INF}
		open_cover = true
	cover_point = found["cover"]
	peek_point = found["peek"]
	threat = at
	threat_seen = not unseen
	from_gunfire = unseen
	if threat_seen:
		remember_sighting(at)
	state = GuardState.COVER
	set_tactic(Tactic.RUN)
	hold_timer = 0.0
	cover_age = 0.0
	pushing = false
	peeks_done = 0
	just_moved = false
	exposed_time = 0.0
	keying = false
	route.clear()
	advance_goal = Vector3.INF
	if radio_clock < 0.0 and not radioed:
		radio_clock = float(profile["radio_delay"]) * (0.5 if health < 3 else 1.0)
	speak("gunfire" if unseen else "cover")
	update_status()
	return true

# A spot a few metres further from the threat, on a clear line, else where he stands.
func fall_back_point(from_threat: Vector3) -> Vector3:
	var away := global_position - from_threat
	away.y = 0.0
	if away.length() < 0.1:
		away = -facing
	away = away.normalized()
	var space := get_world_3d().direct_space_state
	var chest := global_position + Vector3(0, 1.0, 0)
	for distance in [6.0, 4.0, 2.5]:
		var target: Vector3 = global_position + away * distance
		var query := PhysicsRayQueryParameters3D.create(chest, target + Vector3(0, 1.0, 0) + away * 0.5)
		query.exclude = [get_rid()]
		if space.intersect_ray(query).is_empty():
			return target
	return global_position

func set_tactic(next: Tactic) -> void:
	tactic = next
	tactic_time = 0.0

func advance_cover(delta: float, visible: bool) -> void:
	cover_age += delta
	tactic_time += delta
	weapon_up = false
	velocity.x = 0.0
	velocity.z = 0.0
	# Near enough to run at: no more hiding.
	if baton and visible and gap_to_agent() <= BATON_CHARGE:
		cover_point = Vector3.INF
		peek_point = Vector3.INF
		enter_alert(false)
		state = GuardState.ALERT
		return
	if pushing or wants_to_push(delta, visible):
		advance_push(delta, visible)
		if is_instance_valid(status):
			update_status()
		return
	match tactic:
		Tactic.RUN:
			var arrived := go_to(cover_point, COVER_RUN, 0.08) or tactic_time > 6.0
			if arrived:
				set_tactic(Tactic.HOLD)
				var patience := 2.0 if from_gunfire and not bool(profile["approach"]) else 1.0
				hold_timer = float(profile["hold"]) * patience * rng.randf_range(0.85, 1.2)
				blind_left = 0 if baton else int(profile["blind"])
				blind_clock = blind_rng.randf_range(0.8, 1.6)
		Tactic.HOLD:
			if visible and not baton:
				return_fire(delta)
			else:
				exposed_time = 0.0
				face_toward(threat)
				blind_fire(delta)
				# Blind fire goes over the top: the gun comes up, the man does not.
				weapon_up = open_cover
			# He keys the mic from where nobody can see him, not in the open.
			if keying or not visible:
				advance_radio(delta)
			if not keying and not visible:
				hold_timer -= delta
				if hold_timer <= 0.0:
					end_hold()
		Tactic.PEEK:
			weapon_up = true
			if visible:
				remember_sighting(player.global_position)
				threat = player.global_position
				threat_seen = true
				face_player()
				if attack_timer <= 0.0 and burst_left > 0:
					fire_at_player()
					burst_left -= 1
					attack_timer = 0.6
					warned = false
				elif attack_timer <= GuardFire.TELEGRAPH and burst_left > 0:
					show_aim_line()
					if not warned:
						warned = true
						player.call("play_cue", "warning")
				if burst_left <= 0 and attack_timer <= float(profile["duck_at"]):
					set_tactic(Tactic.RUN)
			else:
				var there := go_to(peek_point, PEEK_PACE, 0.06)
				if there:
					face_toward(threat)
				# A moment to look; nothing there to shoot at, back behind the cover.
				if (there and tactic_time > PEEK_LOOK) or tactic_time > 4.0:
					set_tactic(Tactic.RUN)
	if cover_age > (COVER_LIMIT if bool(profile["approach"]) else DUG_IN_LIMIT) and not keying:
		give_up_cover()
	if is_instance_valid(status):
		update_status()

func wants_to_push(delta: float, visible: bool) -> bool:
	if GuardRank.POSTURES.get(kind) != GuardRank.ASSAULT:
		return false
	if visible or player.get("cover_active") != true:
		dug_watch = maxf(0.0, dug_watch - delta * 0.5)
		return false
	dug_watch += delta
	if dug_watch < PUSH_AFTER or tactic != Tactic.HOLD or health <= 1 or keying or not threat.is_finite() or pushers() >= PUSHERS:
		return false
	pushing = true
	push_left = PUSH_SECONDS
	open_cover = false
	route.clear()
	set_tactic(Tactic.RUN)
	shout("MOVING UP!")
	return true

func pushers() -> int:
	var count := 0
	for mate in get_tree().get_nodes_in_group("field_security"):
		if mate != self and mate.get("pushing") == true and int(mate.get("state")) == GuardState.COVER and int(mate.get("health")) > 0:
			count += 1
	return count

# Out from behind his cover and at the spot the shots come from, gun up: he
# fires as soon as he has a line, and can be shot on the way.
func advance_push(delta: float, visible: bool) -> void:
	push_left -= delta
	weapon_up = true
	var arrived := go_to(threat, PUSH_PACE * (0.5 if visible else 1.0), PUSH_STOP)
	if visible:
		remember_sighting(player.global_position)
		threat = player.global_position
		threat_seen = true
		face_player()
		if attack_timer <= 0.0:
			fire_at_player()
			attack_timer = COVER_FIRE_INTERVAL
			warned = false
		elif attack_timer <= GuardFire.TELEGRAPH:
			show_aim_line()
			if not warned:
				warned = true
				player.call("play_cue", "warning")
	if push_left > 0.0 and (visible or not arrived):
		return
	pushing = false
	dug_watch = 0.0
	if not take_cover(threat, false):
		give_up_cover()

# Which way the cover he is ducked behind lies, or zero if nothing is in reach.
func cover_way() -> Vector3:
	var toward := (threat - global_position) * Vector3(1, 0, 1)
	if toward.length_squared() < 0.01:
		return Vector3.ZERO
	var hit := feel(toward.normalized(), 0.6)
	if hit.is_empty() or hit["collider"] is CharacterBody3D:
		return Vector3.ZERO
	var way: Vector3 = -(hit["normal"] as Vector3) * Vector3(1, 0, 1)
	return way.normalized() if way.length_squared() > 0.25 else Vector3.ZERO

func feel(way: Vector3, height: float) -> Dictionary:
	var from := global_position + Vector3(0, height, 0)
	var query := PhysicsRayQueryParameters3D.create(from, from + way * PRESS_REACH)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)

# Ducked behind something he sits side-on to it, facing the end he will lean
# out of. A rookie only turns to it to stick the gun over the top.
func press_into_cover(delta: float, ducking: bool, visible: bool) -> void:
	var way := Vector3.ZERO
	if ducking and not baton and not disarmed and is_inside_tree() and threat != Vector3.INF:
		way = cover_way()
	var coming := blind_left > 0 and blind_clock < BLIND_LIFT and not keying and not visible
	var over := way != Vector3.ZERO and (blind_raise > 0.0 or coming) and feel(way, 1.45).is_empty()
	var pressed := way != Vector3.ZERO and (bool(profile["hugs"]) or over)
	var side := 0.0
	var yaw := 0.0
	if pressed:
		if bool(profile["hugs"]):
			var right := way.rotated(Vector3.UP, -PI * 0.5)
			var lean := (peek_point - global_position).dot(right) if peek_point.is_finite() else 0.0
			side = signf(lean) if absf(lean) > 0.2 else (1.0 if absi(name.hash()) % 2 == 0 else -1.0)
		yaw = wrapf(atan2(-way.x, -way.z) - rotation.y - side * PRESS_TURN, -PI, PI)
	body.rotation.y = lerp_angle(body.rotation.y, yaw, 1.0 - exp(-10.0 * delta))
	body.cover_armed = pressed
	body.cover_side = side
	if pressed:
		body.wall_way = body.global_basis.orthonormalized().inverse() * way
	body.blind_firing = pressed and over

# A shot over the cover at the last known spot. The streak stops at whatever it
# hits first, it can only miss, and the sound carries.
func blind_fire(delta: float) -> void:
	blind_raise = maxf(0.0, blind_raise - delta)
	if blind_left <= 0 or keying or threat == Vector3.INF or not is_inside_tree():
		return
	blind_clock -= delta
	if blind_clock > 0.0:
		return
	blind_left -= 1
	blind_clock = blind_rng.randf_range(1.4, 2.4)
	blind_raise = 0.5
	var level := get_parent()
	# From the hand held over the top, if that is where the gun is.
	var from: Vector3 = body.call("palm", 1) + facing * 0.2 if body.blind_firing else muzzle_point()
	var aim := threat + Vector3(blind_rng.randf_range(-1.8, 1.8), 1.0 + blind_rng.randf_range(-0.3, 0.5), blind_rng.randf_range(-1.8, 1.8))
	var query := PhysicsRayQueryParameters3D.create(from, aim)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = hit["position"] if not hit.is_empty() else aim
	body.trigger_shot()
	Effects.muzzle_flash(level, from, facing)
	Effects.tracer(level, from, end)
	if not hit.is_empty():
		Effects.sparks(level, end, (from - end).normalized())
	player.call("shot_from", muzzle_point()) if player.has_method("shot_from") else player.call("play_cue", "guard_fire")
	blind_shots += 1
	if player.global_position.distance_to(end) < 3.5:
		player.call("play_cue", "whiz")

# Seen while hiding: shoot back from where he is, slowly; if the spot is
# compromised for too long, look for another.
func return_fire(delta: float) -> void:
	remember_sighting(player.global_position)
	threat = player.global_position
	threat_seen = true
	face_player()
	weapon_up = true
	exposed_time += delta
	if attack_timer <= 0.0:
		fire_at_player()
		attack_timer = COVER_FIRE_INTERVAL
		warned = false
	elif attack_timer <= GuardFire.TELEGRAPH:
		show_aim_line()
		if not warned:
			warned = true
			player.call("play_cue", "warning")
	if exposed_time > EXPOSED_LIMIT:
		exposed_time = 0.0
		if not take_cover(player.global_position, false):
			# No better spot: stand and fight until one opens up.
			state = GuardState.ALERT
			cover_cooldown = 3.0
			cover_wait = 0.0

# The pause behind cover is over. Veterans move up to nearer cover, everyone
# else leans out for a shot, and after enough tries the guard goes to look.
func end_hold() -> void:
	# Nothing to lean out with: he waits a while, then goes to look.
	if baton:
		if cover_age < UNSEEN_PATIENCE:
			hold_timer = 2.0
		else:
			give_up_cover()
		return
	# A man with one hit left does not lean out to trade shots: he stays down,
	# calls it in and waits for the others.
	if health <= 1 and cover_age < COVER_LIMIT - 4.0:
		hold_timer = 2.5
		speak("hurt")
		return
	if from_gunfire and not bool(profile["approach"]):
		# A rookie does not go and look: he waits for somebody senior, for a while.
		if cover_age < UNSEEN_PATIENCE * 2.0:
			hold_timer = 2.0
			speak("dug_in")
		else:
			give_up_cover()
		return
	if peeks_done >= int(profile["peeks"]):
		# He has had his look. Going after him is somebody else's job.
		if not bool(profile["approach"]) and cover_age < DUG_IN_LIMIT:
			hold_timer = 3.0
			speak("dug_in")
		else:
			give_up_cover()
		return
	# Between shots a veteran changes place: round to the side, so the shooter has
	# two angles to deal with, or up to nearer cover. Never to a spot he cannot
	# shoot from, and never twice running.
	# A man who has dug in gets gone round at once.
	var pinned: bool = player.get("cover_active") == true
	if not just_moved and (peeks_done > 0 or pinned):
		if bool(profile["flanks"]) and (peeks_done == 1 or peeks_done == 0 and pinned) and move_up(INF, true):
			return
		if bool(profile["bounds"]) and peeks_done > 0 and move_up(global_position.distance_to(threat), false):
			return
	if peek_point.is_finite():
		just_moved = false
		peeks_done += 1
		burst_left = int(profile["burst"])
		attack_timer = maxf(attack_timer, GuardFire.TELEGRAPH + 0.35)
		warned = false
		route.clear()
		set_tactic(Tactic.PEEK)
		speak("peek")
		hold_timer = float(profile["hold"]) * 0.6
		return
	# Safe but blind here: find somewhere he can fight from.
	if just_moved or not move_up(INF, false):
		give_up_cover()

# A stun grenade has gone off: the assault men stop waiting.
func rush() -> void:
	if health > 0 and state == GuardState.COVER and tactic == Tactic.HOLD and GuardRank.POSTURES.get(kind) == GuardRank.ASSAULT:
		hold_timer = 0.0

# Move to another piece of cover with a shot from it. False if there is none.
func move_up(closer_than: float, flank: bool) -> bool:
	var spot := GuardCover.find(self, threat, float(profile["cover_range"]), closer_than, flank)
	if spot.is_empty() or not (spot["peek"] as Vector3).is_finite() or (spot["cover"] as Vector3).distance_to(cover_point) < 0.5:
		return false
	cover_point = spot["cover"]
	peek_point = spot["peek"]
	route.clear()
	just_moved = true
	set_tactic(Tactic.RUN)
	speak("peek")
	return true

# Enough hiding: go and look at where it came from, weapon up, taking it slowly.
func give_up_cover() -> void:
	open_cover = false
	var at := threat
	cover_point = Vector3.INF
	peek_point = Vector3.INF
	weapon_up = false
	keying = false
	route.clear()
	if not at.is_finite():
		state = GuardState.PATROL
		return
	remember_sighting(at)
	begin_search(threat_seen)
	if not threat_seen:
		search_moving = true
		plan_search_time()
	cautious = true
	update_status()

# Walk toward a point; true once there (or nowhere further to go).
func go_to(point: Vector3, pace: float, close := 0.3) -> bool:
	var offset := point - global_position
	offset.y = 0.0
	if offset.length() < close:
		return true
	var heading := steer(global_position, point) - global_position
	heading.y = 0.0
	if heading.length() < 0.05:
		return true
	facing = heading.normalized()
	velocity.x = facing.x * pace
	velocity.z = facing.z * pace
	return false

func face_toward(point: Vector3) -> void:
	var direction := point - global_position
	direction.y = 0.0
	if direction.length_squared() > 0.01:
		facing = direction.normalized()

# --- Telephone --------------------------------------------------------------

func start_phone() -> void:
	gesture_before_phone = body.gesture
	body.gesture = "phone"
	phoning = PHONE_SECONDS
	keying = false
	swing = -1.0
	route.clear()
	say("I'M CALLING THE COPS!", 2.6)
	update_status()

func hang_up() -> void:
	if phoning <= 0.0:
		return
	phoning = 0.0
	body.gesture = gesture_before_phone
	update_status()

func advance_phone(delta: float, visible: bool) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	weapon_up = false
	# With the agent on top of him he has something better to do with his hands.
	if visible and gap_to_agent() <= PHONE_BROKEN_BY:
		hang_up()
		return
	if visible:
		face_player()
	phoning -= delta
	if phoning > 0.0:
		return
	phoning = 0.0
	body.gesture = gesture_before_phone
	if signal_jammed():
		say("NO SIGNAL!", 2.0)
		update_status()
		return
	var police: Node = mission.get("police") if is_instance_valid(mission) else null
	if police != null:
		police.call("phoned")
	say("THEY'RE ON THEIR WAY!", 2.6)
	update_status()

# --- Radio ----------------------------------------------------------------

func signal_jammed() -> bool:
	return is_instance_valid(mission) and mission.has_method("jammed") and bool(mission.call("jammed"))

func advance_radio(delta: float) -> void:
	if radioed or not is_instance_valid(mission):
		return
	if keying:
		radio_remaining -= delta
		if radio_remaining <= 0.0:
			keying = false
			if not baton and signal_jammed():
				# Nothing but noise: he tries again once the air clears.
				radio_clock = float(mission.get("jam_left")) + 1.0
				say("...STATIC?!", 2.0)
				return
			radioed = true
			radio_clock = -1.0
			shots_at_call = shots_heard
			mission.call("call_backup", self, threat)
		return
	if radio_clock < 0.0:
		return
	radio_clock -= delta
	if radio_clock > 0.0:
		return
	# Somebody already called it in: no need to repeat.
	if bool(mission.call("backup_recent")):
		radioed = true
		radio_clock = -1.0
		shots_at_call = shots_heard
		return
	keying = true
	radio_remaining = RADIO_TIME
	if baton:
		say("OI! OVER HERE!", 2.4)
	else:
		speak("radio")

# Backup was called: go and see, cautiously. Not a sighting of the agent.
func answer_backup(at: Vector3) -> void:
	if health <= 0 or state == GuardState.ALERT or state == GuardState.COVER:
		return
	speak("answer")
	remember_sighting(at)
	begin_search(true)
	search_moving = true
	plan_search_time()
	cautious = true
	update_status()

# --- Shouting -------------------------------------------------------------

func speak(situation: String) -> void:
	if not is_instance_valid(speech) or health <= 0:
		return
	if speech_remaining > 1.6 and situation != "hit":
		return
	var voice := "soldier" if kind in ["gunner", "sniper", "rocketeer", "juggernaut"] else (kind if GuardVoice.LINES.has(kind) else (rank if rank != "" else "regular"))
	var text := GuardVoice.line(voice, situation, String(name).hash(), bark_turn)
	bark_turn += 1
	if text == "":
		return
	speech.text = text
	speech.visible = true
	speech_remaining = 2.8

# A line of his own, over whatever he was saying.
func shout(text: String) -> void:
	if not is_instance_valid(speech) or health <= 0:
		return
	speech.text = text
	speech.visible = true
	speech_remaining = 2.0

func say(text: String, seconds: float) -> void:
	shout(text)
	speech_remaining = seconds

func advance_speech(delta: float) -> void:
	if speech_remaining <= 0.0:
		return
	speech_remaining -= delta
	if speech_remaining <= 0.0 and is_instance_valid(speech):
		speech.visible = false

# A shot he heard but did not see: he does not run toward it. He ducks,
# shouts and radios, and goes to look only later (see take_cover).
func hear_gunfire(at: Vector3) -> bool:
	if not tactics:
		return hear_noise(at)
	if health <= 0:
		return false
	knows_gunfire = true
	if watching or state == GuardState.ALERT:
		return false
	note_shot()
	if state == GuardState.COVER:
		keep_down(at)
		return false
	return take_cover(at, true)

# A bang from far off. The first is only worth stopping and turning toward; by
# the second there is no doubt what it is.
func hear_distant_gunfire(at: Vector3) -> bool:
	if not tactics:
		return false
	if health <= 0:
		return false
	if watching or state == GuardState.ALERT:
		knows_gunfire = true
		return false
	note_shot()
	# One far bang could be anything; the second is a shot.
	if shots_heard >= 2 or ever_alerted:
		knows_gunfire = true
	if state == GuardState.COVER:
		keep_down(at)
		return true
	if shots_heard < 2 and not ever_alerted:
		listening = 3.0
		pause_time = maxf(pause_time, listening)
		face_toward(at)
		speak("distant")
		update_status()
		return true
	return take_cover(at, true)

func note_shot() -> void:
	shots_heard += 1
	shot_memory = SHOT_MEMORY
	listening = 0.0

# Already behind something while the shooting goes on: stay with it, look where
# it now comes from, and get on the radio again if it will not stop.
func keep_down(at: Vector3) -> void:
	if not threat_seen:
		threat = at
	cover_age = minf(cover_age, UNSEEN_PATIENCE * 0.5)
	if radioed and shots_heard - shots_at_call >= SHOTS_PER_CALL and is_instance_valid(mission) and not bool(mission.call("backup_recent")):
		radioed = false
		radio_clock = 0.3
	elif not radioed and not keying and radio_clock > 0.3:
		radio_clock = 0.3
