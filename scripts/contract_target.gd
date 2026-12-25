extends "res://scripts/civilian.gd"
# The man a contract is on. He keeps to a routine round the house (a drink, the
# tables, a smoke, a phone call), takes a bodyguard with him who waits where he
# is told, and bolts for his car the moment anything frightens him. A takedown
# from behind is silent; reaching the car gets him away for good.

const Effects = preload("res://scripts/effects.gd")
const TAKEDOWN_REACH := 1.3
# How close to his post counts as there.
const ARRIVE := 0.3
# Getting a car door open and the engine going: the last chance to stop him.
const CAR_SECONDS := 3.0
const ESCORT_TRAIL := 2.0
const ESCORT_EVERY := 0.4
# A man with somewhere to be: brisker than a guest ambling.
const PACE := 1.25

# Stops in order: {at, face, seconds, act, line, guard_at, guard_face}.
var routine: Array = []
var stop := 0
var at_stop := 0.0
var arrived := false
var car := Vector3.INF
var car_wait := 0.0
# How long he means to be here; past it he walks to his car and is gone.
var stays := INF
var here_for := 0.0
var leaving := false
var got_away := false
var stashed := false
var escort: CharacterBody3D
var escort_clock := 0.0

func _ready() -> void:
	super()
	add_to_group("targets")

func open_to_takedown(from: Vector3) -> bool:
	if health <= 0 or mood != Mood.CALM or got_away:
		return false
	var offset := from - global_position
	if absf(offset.y) > 0.6:
		return false
	offset.y = 0.0
	var distance := offset.length()
	var ahead := -body.global_transform.basis.z
	return distance > 0.01 and distance <= TAKEDOWN_REACH and Vector3(ahead.x, 0.0, ahead.z).normalized().dot(offset / distance) < -0.3

func take_down(from: Vector3) -> bool:
	if not open_to_takedown(from):
		return false
	Effects.puff(get_parent(), global_position)
	fall(global_position - from)
	return true

func fall(incoming_world: Vector3) -> void:
	put_down_props()
	super(incoming_world)

func put_down_props() -> void:
	if body != null:
		body.gesture = ""
		body.put_out()

func panic() -> void:
	if mood == Mood.CALM:
		put_down_props()
	super()

func _physics_process(delta: float) -> void:
	if got_away:
		return
	super(delta)
	if health > 0 and bool(player.get("controls_enabled")):
		advance_stay(delta)
		advance_escort(delta)

func advance_stay(delta: float) -> void:
	if leaving or not is_finite(stays) or mood != Mood.CALM:
		return
	var before := stays - here_for
	here_for += delta
	var left := stays - here_for
	if before > 120.0 and left <= 120.0:
		mission.call("show_radio", "HANDLER / Two minutes, and he is leaving.")
	if left <= 0.0:
		leave()

# Time to go home: straight to the car, his man with him.
func leave() -> void:
	leaving = true
	mission.call("show_radio", "HANDLER / He is calling it a night. Stop him before the car.")
	var post := car + Vector3(1.6, 0.0, 0.0)
	routine = [{"at": car, "face": car + Vector3(0.0, 1.0, 3.0), "seconds": CAR_SECONDS, "act": "", "line": "", "guard_at": post, "guard_face": post + Vector3(6.0, 0.0, 0.0)}]
	stop = 0
	arrived = false
	at_stop = 0.0
	stroll_path.clear()
	put_down_props()

# Calm: walk to the next stop, stay a while doing what he does there, move on.
func wander(delta: float) -> void:
	strolling = false
	if mood != Mood.CALM or routine.is_empty():
		return
	var here: Dictionary = routine[stop]
	var at: Vector3 = here["at"]
	if arrived:
		at_stop += delta
		if leaving:
			# The door, the engine: the same last chance as when he bolts.
			if at_stop >= CAR_SECONDS:
				get_clean_away()
			return
		if at_stop >= float(here["seconds"]):
			put_down_props()
			arrived = false
			at_stop = 0.0
			stop = (stop + 1) % routine.size()
			stroll_path.clear()
		return
	if Vector2(at.x - global_position.x, at.z - global_position.z).length() <= ARRIVE:
		settle(here)
		return
	if stroll_path.is_empty():
		if Engine.get_physics_frames() == planned_frame:
			return
		planned_frame = Engine.get_physics_frames()
		stroll_path = NavGrid.for_level(get_parent()).call("way", global_position, at)
		if stroll_path.is_empty():
			settle(here)
			return
	while not stroll_path.is_empty() and Vector2(stroll_path[0].x - global_position.x, stroll_path[0].z - global_position.z).length() < 0.2:
		stroll_path.remove_at(0)
	if stroll_path.is_empty():
		settle(here)
		return
	var ahead := Vector3(stroll_path[0].x - global_position.x, 0.0, stroll_path[0].z - global_position.z)
	var bearing := ahead.normalized()
	global_position += bearing * minf(PACE * delta, ahead.length())
	strolling = true
	body.rotation.y = lerp_angle(body.rotation.y, atan2(-bearing.x, -bearing.z), 1.0 - exp(-TURN_RATE * delta))

func settle(here: Dictionary) -> void:
	arrived = true
	at_stop = 0.0
	var face: Vector3 = here["face"]
	home_yaw = atan2(-(face.x - global_position.x), -(face.z - global_position.z))
	var act := str(here.get("act", ""))
	body.smoking = act == "smoke"
	body.gesture = act if act in ["drink", "call"] else ""

# He does not turn to greet strangers: his mind is on what he is doing.
func pose(delta: float) -> void:
	if strolling:
		body.animate_pose(delta, PACE, false, false)
		speech.text = ""
		return
	if mood != Mood.CALM:
		super(delta)
		return
	body.animate_pose(delta, 0.0, false, false)
	body.rotation.y = lerp_angle(body.rotation.y, home_yaw, 1.0 - exp(-5.0 * delta))
	var talking := arrived and at_stop < 5.0
	speech.text = str((routine[stop] as Dictionary).get("line", "")) if talking else ""

func has_own_way_out() -> bool:
	return car.is_finite()

# Frightened, there is one place he wants to be.
func plan_escape(threat: Vector3) -> Array[Vector3]:
	if car.is_finite():
		var path: Array[Vector3] = NavGrid.for_level(get_parent()).call("way", global_position, car)
		if not path.is_empty():
			return path
	return super(threat)

func flee(delta: float) -> void:
	if mood != Mood.CALM and car.is_finite() and Vector2(car.x - global_position.x, car.z - global_position.z).length() < 1.2:
		fleeing = false
		escape.clear()
		car_wait += delta
		speech.text = "START, DAMN IT!"
		if car_wait >= CAR_SECONDS:
			get_clean_away()
		return
	super(delta)

func get_clean_away() -> void:
	got_away = true
	visible = false
	collision_layer = 0
	collision_mask = 0
	mission.call("target_escaped")

# His man trails him between stops and takes up the post he is given at each.
func advance_escort(delta: float) -> void:
	if not is_instance_valid(escort) or routine.is_empty():
		return
	escort_clock -= delta
	if escort_clock > 0.0:
		return
	escort_clock = ESCORT_EVERY
	# He has to keep up with the man he is paid to watch.
	escort.set("walk_speed", maxf(float(escort.get("walk_speed")), PACE * 1.3))
	if mood != Mood.CALM or not bool(escort.call("at_ease")) or bool(escort.call("wary")):
		return
	var here: Dictionary = routine[stop]
	var post: Vector3 = here["guard_at"]
	var look: Vector3 = here["guard_face"]
	if not arrived:
		var ahead := -body.global_transform.basis.z
		post = global_position - Vector3(ahead.x, 0.0, ahead.z).normalized() * ESCORT_TRAIL
		look = global_position
	post.y = escort.global_position.y
	if Vector2(post.x - escort.global_position.x, post.z - escort.global_position.z).length() > 0.7:
		escort.call("go_on_errand", post)
	else:
		escort.call("stand_easy", ESCORT_EVERY * 2.0, look)
