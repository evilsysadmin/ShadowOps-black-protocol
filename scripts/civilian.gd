extends StaticBody3D
const Earshot = preload("res://scripts/noise.gd")
const SceneGroups = preload("res://scripts/scene_groups.gd")
# Unarmed bystander. Watches the agent, panics at a drawn weapon or gunfire and,
# after a short hesitation, raises the alarm. Never counts as field security.

const VisualRig = preload("res://scripts/character_visual.gd")
const HitZones = preload("res://scripts/hit_zones.gd")
const Disguise = preload("res://scripts/disguise.gd")
const NavGrid = preload("res://scripts/nav_grid.gd")
const AIM_RANGE := 6.0
# How far off the sights (radians) still counts as being aimed at.
const AIM_CONE := 0.3
# How far off they can make out an armed man.
const SEE_RANGE := 18.0
const BODY_SIGHT := 11.0
const BODY_CLOSE := 3.5
const HEARING_RANGE := 14.0
const NOTICE_RANGE := 3.2
# A briefly raised weapon can be lowered before anyone reacts.
const AIM_GRACE := 0.8
const ALARM_DELAY := 1.2
const EYE_HEIGHT := 1.5
# A party guest's amble, and how long they stop at each place before moving on.
const STROLL_SPEED := 1.05
const LINGER := Vector2(4.0, 11.0)
# Room left to anyone standing in the way.
const PERSONAL_SPACE := 0.85

enum Mood { CALM, PANIC, ALARMED }
# Someone with a gun on them runs, shouting, away from it rather than standing with their hands up.
const RUN_SPEED := 4.4
# How far off someone being killed in plain view is still unmistakable.
const WITNESS_RANGE := 24.0
# How far they try to get from the danger, nearest choice last.
const ESCAPE_DISTANCES := [90.0, 65.0, 45.0, 30.0, 18.0, 11.0]
const ESCAPE_BEARINGS := [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4, PI]
# Under this the agent is on them again and they pick another way out.
const TOO_CLOSE := 6.0
const REPLAN_EVERY := 2.0
# Arriving is not enough while the agent is still this close: they run on.
const SAFE_DISTANCE := 55.0
# No way out: looking again costs a whole-map search, so not straight away.
const CORNERED_WAIT := 7.0
# One search per physics frame, or a whole room planning at once stutters.
const CorpseBake = preload("res://scripts/corpse_bake.gd")
static var planned_frame := -1
# Time spent looking for ways out on the current tick, shared by everybody.
const SEARCH_BUDGET_USEC := 3000
static var search_frame := -1
static var search_spent := 0
# Where this one's own search has got to.
var searched := 0
var ways_tried := 0
const TURN_RATE := 9.0
const SCREAM_EVERY := Vector2(1.5, 2.6)
const SCREAMS := ["AAAH!", "Help!", "NOOO!", "He's got a gun!", "Run! RUN!", "Oh my God!", "Call security!", "Call the police!", "Somebody help!"]
# With the gun right on them.
const PLEAS := ["DON'T DO THIS!", "PLEASE! STOP!", "NOOO!", "Please, no...", "Don't shoot!", "I didn't see anything!", "I have kids!", "Take what you want!"]
# For those who never saw who did it.
const BLIND_SCREAMS := ["AAAH!", "Help!", "NOOO!", "What was that?!", "Run! RUN!", "Oh my God!", "Call security!", "Call the police!", "Somebody help!"]
# Bearings tried in turn: straight away from the threat, then fanning out either side.
const STEER_ANGLES := [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3]

var uniform := Color(0.20, 0.09, 0.11)
var trousers := Color(0.07, 0.07, 0.08)
var look := "clerk"
var greeting := "Good evening."
# Whose face they wear; their node name unless told otherwise.
var persona := ""
var home_yaw := 0.0
var mood: Mood = Mood.CALM
var aim_seen := 0.0
var alarm_remaining := 0.0
var heard_shots := 0
# Whether they have seen the agent as the danger. Otherwise all they know is
# where the trouble was, and he is just another man.
var knows_agent := false
# Whether they got a look at his actual face, and whether a gun under their nose
# has since persuaded them that they did not.
var saw_face := false
var silenced := false
var cowed := 0.0
# Seconds under the sights, and how close, before they swear they saw nothing.
const COW_SECONDS := 1.5
const COW_RANGE := 4.0
var danger := Vector3.INF
# Unarmed and unprotected: a body shot or a limb shot or two puts one down, a head shot at once.
var health := 2
# The fire path reads this on anything it can zone-hit; a bystander wears no plate.
var armored := false
# Set once a guard or another civilian has seen the body.
var found := false
var fleeing := false
var flee_side := 1.0
# Corner points still to run through; empty once there, or when there is no way.
var escape: Array[Vector3] = []
var plan_clock := 0.0
var escaped := false
# Places they drift between while nothing is wrong; empty for those who stay put.
var stroll: Array[Vector3] = []
var stroll_next := 0
var stroll_path: Array[Vector3] = []
var linger := 0.0
var strolling := false
# Walking in the procession (see procession.gd): the pace, or -1 when not in it.
var march := -1.0
# Turning and hopping to the band (see feast_band.gd).
var dancing := false
var dance_clock := 0.0
var held_up := 0.0
# Instance ids of the people seen on their feet, to notice one of them dropping.
var standing := {}
var scream_clock := 0.0
var player: CharacterBody3D
var mission: Node
var body: VisualRig
var speech: Label3D

func _ready() -> void:
	add_to_group("civilians")
	player = get_parent().get_node("Agent") as CharacterBody3D
	mission = get_parent().get_node("Mission")
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.8
	collider.shape = shape
	collider.position.y = 0.9
	add_child(collider)
	body = VisualRig.new()
	body.look = look
	body.persona = persona if persona != "" else String(name)
	body.armed = false
	add_child(body)
	body.merge_parts = true
	body.build(uniform, trousers)
	body.rotation.y = home_yaw
	CorpseBake.warm(body)
	speech = Label3D.new()
	speech.position.y = 2.05
	speech.font_size = 36
	speech.pixel_size = 0.004
	speech.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	speech.modulate = Color(0.86, 0.92, 0.91)
	add_child(speech)

# How often a bystander looks about them for trouble.
const LOOK_EVERY := 0.2
var look_clock := 0.0

func _physics_process(delta: float) -> void:
	if health <= 0:
		# The fall runs on its own clock: without it the body stays as it stood.
		body.advance_collapse(delta)
		return
	if not bool(player.get("controls_enabled")):
		return
	var combat: Node = player.get("combat")
	var shots := int(combat.get("shots_fired")) if is_instance_valid(combat) else 0
	if shots > heard_shots:
		heard_shots = shots
		var earshot: float = Earshot.NEAR if Earshot.drowned(get_parent()) else HEARING_RANGE
		if global_position.distance_to(player.global_position) <= earshot:
			if not knows_agent:
				danger = player.global_position
			panic()
	look_clock -= delta
	if mood == Mood.CALM and look_clock <= 0.0:
		look_clock = LOOK_EVERY
		witness()
		spot_body()
		spot_mask()
	if mood != Mood.CALM:
		look_for_agent()
	flee(delta)
	wander(delta)
	var threatened := held_at_gunpoint()
	cow(delta, threatened)
	advance(delta, threatened)

# A gun in hand, sights up and pointed their way. Empty hands, or aiming at
# something else across the room, frightens nobody.
func held_at_gunpoint() -> bool:
	if not bool(player.get("aiming")) or not bool(player.call("gun_showing")):
		return false
	var lens := player.get("camera") as Camera3D
	var to := global_position + Vector3(0, 1.2, 0) - lens.global_position
	var ahead := -lens.global_transform.basis.z
	if absf(Vector2(ahead.x, ahead.z).angle_to(Vector2(to.x, to.z))) > AIM_CONE:
		return false
	return sees_agent(AIM_RANGE)

# Time-stepped reaction, separate from perception so it can be tested.
func advance(delta: float, threatened: bool) -> void:
	if mood == Mood.CALM:
		aim_seen = aim_seen + delta if threatened else 0.0
		if aim_seen >= AIM_GRACE:
			recognise()
			panic()
	elif mood == Mood.PANIC:
		alarm_remaining -= delta
		if alarm_remaining <= 0.0:
			mood = Mood.ALARMED
			speech.text = "SECURITY!"
			mission.set("witnessed", true)
			mission.call("raise_external_alarm", global_position, "AGENT / A civilian raised the alarm.")
	pose(delta)

func panic() -> void:
	if mood != Mood.CALM:
		return
	mood = Mood.PANIC
	alarm_remaining = ALARM_DELAY
	speech.modulate = Color(1.0, 0.64, 0.24)
	flee_side = 1.0 if String(name).hash() % 2 == 0 else -1.0
	plan_clock = float(absi(String(name).hash()) % 40) / 100.0
	scream()

# The klaxon: nobody left to run and tell, so just run.
func hear_alarm(at: Vector3) -> void:
	if health <= 0 or mood != Mood.CALM:
		return
	danger = at
	panic()
	mood = Mood.ALARMED

# What they are running from.
func threat_spot() -> Vector3:
	if knows_agent or not danger.is_finite():
		return player.global_position
	return danger

# Only what they see with their own eyes tells them who it is: a gun in plain
# view, in front of them.
func look_for_agent() -> void:
	if knows_agent or not bool(player.call("gun_showing")):
		return
	var to := player.global_position - global_position
	var ahead := -body.global_transform.basis.z
	if Vector2(ahead.x, ahead.z).dot(Vector2(to.x, to.z).normalized()) > -0.2 and sees_agent(SEE_RANGE):
		recognise()

# Now they know which man it is. What he looks like depends on what he is wearing.
func recognise() -> void:
	knows_agent = true
	if not Disguise.hides_face(str(player.get("face_cover"))):
		saw_face = true

# A balaclava indoors needs no gun to be alarming.
func spot_mask() -> void:
	if mood != Mood.CALM or str(player.get("face_cover")) != Disguise.BALACLAVA:
		return
	var to := player.global_position - global_position
	var ahead := -body.global_transform.basis.z
	if Vector2(ahead.x, ahead.z).dot(Vector2(to.x, to.z).normalized()) > 0.2 and sees_agent(Disguise.MASK_SEEN):
		recognise()
		panic()

# Somebody who can describe him, held up close: in a moment they cannot.
func cow(delta: float, threatened: bool) -> void:
	if not saw_face or silenced or not threatened or global_position.distance_to(player.global_position) > COW_RANGE:
		cowed = 0.0
		return
	cowed += delta
	if cowed >= COW_SECONDS:
		silenced = true
		speech.text = "I SAW NOTHING! NOTHING!"
		scream_clock = SCREAM_EVERY.y * 2.0

# Whether they will be giving somebody a description of him.
func can_describe() -> bool:
	return health > 0 and saw_face and not silenced

# A shout in a bubble above their head. No voice: the synthesized cry bleated.
func scream() -> void:
	scream_clock = randf_range(SCREAM_EVERY.x, SCREAM_EVERY.y)
	var close := knows_agent and is_instance_valid(player) and global_position.distance_to(player.global_position) < TOO_CLOSE
	var lines: Array = PLEAS if close else (SCREAMS if knows_agent else BLIND_SCREAMS)
	speech.text = lines[randi() % lines.size()] if close or mood != Mood.ALARMED or randf() < 0.6 else "SECURITY!"

# The bearing to run on, or ZERO when every way is blocked. `blocked` takes a unit
# bearing and says whether a step that way would hit something or leave the floor.
static func steer(away: Vector3, side: float, blocked: Callable) -> Vector3:
	var flat := Vector3(away.x, 0.0, away.z)
	if flat.length() < 0.01:
		flat = Vector3(0.0, 0.0, -1.0)
	flat = flat.normalized()
	for angle in STEER_ANGLES:
		var bearing := flat.rotated(Vector3.UP, float(angle) * side)
		if not bool(blocked.call(bearing)):
			return bearing
	return Vector3.ZERO

func bearing_blocked(bearing: Vector3, step: float) -> bool:
	# Tested from a hand's width up, so the floor under the feet is not a wall.
	if test_move(global_transform.translated(Vector3.UP * 0.08), bearing * step):
		return true
	# No floor a couple of paces on: a quay edge, a stairwell.
	var ahead := global_position + bearing * (step * 4.0 + 0.4)
	var query := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * 0.8, ahead + Vector3.DOWN * 1.2)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

# Somebody going down in plain view is enough, however far the sound carries.
func witness() -> void:
	var origin := global_position + Vector3(0, EYE_HEIGHT, 0)
	for member in SceneGroups.under(get_parent(), ["field_security", "civilians"]):
		if member == self:
			continue
		var id := member.get_instance_id()
		var alive := int(member.get("health")) > 0
		var was: bool = standing.get(id, false)
		standing[id] = alive
		if alive or not was or member.has_meta("accident"):
			continue
		var target := (member as Node3D).global_position + Vector3(0, 1.3, 0)
		if origin.distance_to(target) > WITNESS_RANGE:
			continue
		var query := PhysicsRayQueryParameters3D.create(origin, target)
		query.exclude = [get_rid(), (member as CollisionObject3D).get_rid()]
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			# Seen by a civilian only: the staff still have to find out.
			if not bool(member.get("found")):
				member.set_meta("civilian_find", true)
			member.set("found", true)
			danger = (member as Node3D).global_position
			panic()
			return

# The furthest place from the danger that can actually be walked to.
func plan_escape(threat: Vector3) -> Array[Vector3]:
	searched = 0
	ways_tried = 0
	var found: Array[Vector3] = []
	while not search_escape(threat, found):
		pass
	return found

# Looks for that place one route at a time, since each can take milliseconds and
# a room full of people all want one at once. True when the search is over, with
# the way out, if there is one, in "found".
func search_escape(threat: Vector3, found: Array[Vector3]) -> bool:
	var navigator := NavGrid.for_level(get_parent())
	var away := global_position - threat
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.BACK
	var now := Vector2(global_position.x - threat.x, global_position.z - threat.z).length()
	while searched < ESCAPE_DISTANCES.size() * ESCAPE_BEARINGS.size():
		var distance := float(ESCAPE_DISTANCES[searched / ESCAPE_BEARINGS.size()])
		var angle := float(ESCAPE_BEARINGS[searched % ESCAPE_BEARINGS.size()])
		searched += 1
		var target := global_position + away.rotated(Vector3.UP, angle * flee_side) * distance
		# Not a way out if it ends no further from the danger.
		if Vector2(target.x - threat.x, target.z - threat.z).length() < now + 4.0:
			continue
		if navigator.call("free_cell", target) == NavGrid.NONE:
			continue
		var path: Array[Vector3] = navigator.call("way", global_position, target)
		ways_tried += 1
		if not path.is_empty() and not passes_by(path, threat, now):
			found.assign(path)
		elif ways_tried < 4:
			return false
		break
	searched = 0
	ways_tried = 0
	return true

# One turn at the search, if there is still time for one on this tick.
func plan_on(threat: Vector3) -> void:
	var frame := Engine.get_physics_frames()
	if frame != search_frame:
		search_frame = frame
		search_spent = 0
	if search_spent >= SEARCH_BUDGET_USEC:
		return
	var began := Time.get_ticks_usec()
	var found: Array[Vector3] = []
	# Somebody with somewhere of their own to go says so in plan_escape.
	var done := true
	if has_own_way_out():
		found = plan_escape(threat)
	else:
		done = search_escape(threat, found)
	search_spent += Time.get_ticks_usec() - began
	if done:
		escape = found
		plan_clock = REPLAN_EVERY if not escape.is_empty() else CORNERED_WAIT

func has_own_way_out() -> bool:
	return false

# Whether a way out would take them back past the danger.
func passes_by(path: Array[Vector3], threat: Vector3, now: float) -> bool:
	var from := global_position
	var limit := minf(now, TOO_CLOSE) - 0.5
	for point in path:
		var closest := Geometry2D.get_closest_point_to_segment(Vector2(threat.x, threat.z), Vector2(from.x, from.z), Vector2(point.x, point.z))
		if closest.distance_to(Vector2(threat.x, threat.z)) < limit:
			return true
		from = point
	return false

func flee(delta: float) -> void:
	fleeing = false
	if mood == Mood.CALM:
		return
	var threat := threat_spot()
	var gap := Vector2(global_position.x - threat.x, global_position.z - threat.z).length()
	plan_clock -= delta
	if escape.is_empty() and plan_clock <= 0.0 and (not escaped or gap < SAFE_DISTANCE):
		plan_on(threat)
	while not escape.is_empty() and Vector2(escape[0].x - global_position.x, escape[0].z - global_position.z).length() < 0.2:
		escape.remove_at(0)
		escaped = escape.is_empty()
	var step := RUN_SPEED * delta
	var bearing := Vector3.ZERO
	if not escape.is_empty():
		bearing = Vector3(escape[0].x - global_position.x, 0.0, escape[0].z - global_position.z)
		step = minf(step, bearing.length())
		bearing = bearing.normalized()
	elif gap < TOO_CLOSE:
		# No way out on the floor plan: back off as far as the room allows.
		bearing = steer(global_position - threat, flee_side, func(b: Vector3) -> bool: return bearing_blocked(b, RUN_SPEED * delta))
	if bearing == Vector3.ZERO:
		# Cornered or out of the way: they beg while the agent is near, but the
		# shouting is for those still running.
		scream_clock -= delta
		if scream_clock <= 0.0 and gap < TOO_CLOSE * 1.5:
			scream()
		return
	global_position += bearing * step
	fleeing = true
	body.rotation.y = lerp_angle(body.rotation.y, atan2(-bearing.x, -bearing.z), 1.0 - exp(-TURN_RATE * delta))
	scream_clock -= delta
	if scream_clock <= 0.0:
		scream()

# Between places while calm. They stop to say hello when the agent comes close,
# and wait rather than walk through anybody.
func wander(delta: float) -> void:
	strolling = false
	if mood == Mood.CALM and march >= 0.0:
		strolling = march > 0.0
		return
	if mood != Mood.CALM or stroll.is_empty():
		return
	var to_agent := player.global_position - global_position
	if Vector2(to_agent.x, to_agent.z).length() <= NOTICE_RANGE:
		return
	if linger > 0.0:
		linger -= delta
		return
	if stroll_path.is_empty():
		if Engine.get_physics_frames() == planned_frame:
			return
		planned_frame = Engine.get_physics_frames()
		stroll_path = NavGrid.for_level(get_parent()).call("way", global_position, stroll[stroll_next])
		if stroll_path.is_empty():
			end_leg()
			return
	while not stroll_path.is_empty() and Vector2(stroll_path[0].x - global_position.x, stroll_path[0].z - global_position.z).length() < 0.2:
		stroll_path.remove_at(0)
	if stroll_path.is_empty():
		end_leg()
		return
	var ahead := Vector3(stroll_path[0].x - global_position.x, 0.0, stroll_path[0].z - global_position.z)
	var step := minf(STROLL_SPEED * delta, ahead.length())
	var bearing := ahead.normalized()
	for other in SceneGroups.under(get_parent(), ["field_security", "civilians"]):
		if other == self or int(other.get("health")) <= 0:
			continue
		var gap: Vector3 = (other as Node3D).global_position - global_position
		gap.y = 0.0
		if gap.length() < PERSONAL_SPACE and gap.dot(bearing) > 0.0:
			# Step round on their right; two walkers meeting each take their own.
			bearing = bearing.rotated(Vector3.UP, -1.35)
			held_up += delta
			if held_up > 3.0 or bearing_blocked(bearing, step):
				if held_up > 1.5:
					stroll_path.clear()
					end_leg()
					linger = 1.0
					held_up = 0.0
				return
			break
	global_position += bearing * step
	strolling = true
	body.rotation.y = lerp_angle(body.rotation.y, atan2(-bearing.x, -bearing.z), 1.0 - exp(-TURN_RATE * delta))

# Arrived, or no way there: stand a while facing the way they came, then go on.
func end_leg() -> void:
	held_up = 0.0
	stroll_next = (stroll_next + 1) % stroll.size()
	linger = randf_range(LINGER.x, LINGER.y)
	home_yaw = body.rotation.y

func pose(delta: float) -> void:
	if strolling:
		body.animate_pose(delta, STROLL_SPEED, false, false)
		speech.text = ""
		return
	var cowering := mood != Mood.CALM
	if fleeing:
		# Running: the normal gait, upright, arms pumping.
		body.animate_pose(delta, RUN_SPEED, false, false)
		return
	# Stay upright: a crouched clerk would vanish behind the desk.
	body.animate_pose(delta, 0.0, false, false)
	body.position.y = 0.0
	if not cowering and dancing:
		dance_clock += delta
		var step := dance_clock * TAU / 0.81
		body.position.y = absf(sin(step)) * 0.07
		body.rotation.y = home_yaw + sin(step * 0.25) * 0.9
		for i in range(body.shoulders.size()):
			body.shoulders[i].rotation.x = 0.9 + 0.3 * sin(step + PI * i)
			body.elbows[i].rotation.x = 1.0
		speech.text = ""
		return
	if cowering:
		# Hands up; animate_pose rewrites joints from rest every frame.
		for i in range(body.shoulders.size()):
			body.shoulders[i].rotation.x = 2.3
			body.elbows[i].rotation.x = 0.7
		return
	var offset := player.global_position - global_position
	var near := Vector2(offset.x, offset.z).length() <= NOTICE_RANGE
	var yaw := atan2(-offset.x, -offset.z) if near else home_yaw
	body.rotation.y = lerp_angle(body.rotation.y, yaw, 1.0 - exp(-5.0 * delta))
	speech.text = greeting if near else ""

func receive_hit(amount: int) -> void:
	receive_hit_from(amount, Vector3.ZERO)

# Where on the body a point in the world sits (same zones as the guards).
func zone_at(world_point: Vector3) -> int:
	return HitZones.classify(to_local(world_point))

func receive_zone_hit(amount: int, zone: int, incoming_world: Vector3) -> void:
	if health <= 0:
		return
	# A head shot kills whatever the round is worth: soft or worn ammunition that
	# rounds to no damage elsewhere on the body still ends it here.
	if zone == HitZones.Zone.HEAD:
		fall(incoming_world)
		return
	if amount <= 0:
		return
	receive_hit_from(HitZones.damage_for(zone, amount), incoming_world)

func receive_hit_from(amount: int, incoming_world: Vector3) -> void:
	if health <= 0 or amount <= 0:
		return
	health = maxi(0, health - amount)
	if health == 0:
		fall(incoming_world)
	else:
		recognise()
		panic()

func fall(incoming_world: Vector3) -> void:
	health = 0
	# Dead people raise no alarm; the body does that for them.
	mood = Mood.CALM
	collision_layer = 0
	collision_mask = 0
	speech.visible = false
	add_to_group("civilian_down")
	var local_travel := body.global_transform.basis.inverse() * incoming_world
	body.begin_collapse(Vector2(local_travel.x, local_travel.z), int(absf(global_position.x * 73.0 + global_position.z * 131.0)) + get_index())

# Anyone lying on the floor nearby is reason enough to scream.
# The nearest body in view.
func spot_body() -> void:
	var origin := global_position + Vector3(0, EYE_HEIGHT, 0)
	var ahead := -body.global_transform.basis.z
	var seen: Node3D = null
	var best := BODY_SIGHT
	for member in SceneGroups.under(get_parent(), ["field_security", "civilian_down"]):
		if int(member.get("health")) > 0 or member.has_meta("accident"):
			continue
		var target := (member as Node3D).global_position + Vector3(0, 0.25, 0)
		var away := origin.distance_to(target)
		if away > best:
			continue
		# Beyond a few paces they have to be looking that way.
		if away > BODY_CLOSE and Vector2(ahead.x, ahead.z).dot(Vector2(target.x - origin.x, target.z - origin.z).normalized()) < -0.1:
			continue
		var query := PhysicsRayQueryParameters3D.create(origin, target)
		query.exclude = [get_rid()]
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			seen = member
			best = away
	if seen == null:
		return
	var known := bool(seen.get("found")) and not seen.has_meta("civilian_find")
	if not known:
		seen.set_meta("civilian_find", true)
	seen.set("found", true)
	danger = seen.global_position
	panic()
	# Somebody on duty has it already: just get away from it.
	if known:
		mood = Mood.ALARMED

func sees_agent(reach: float) -> bool:
	var origin := global_position + Vector3(0, EYE_HEIGHT, 0)
	var target := player.global_position + Vector3(0, float(player.call("eye_height")), 0)
	if origin.distance_to(target) > reach:
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider") == player
