extends Node3D
# Midnight on Saint's Eve. The bells ring and the saint goes round the square on
# his bearers' shoulders, the faithful behind him. The guards posted at the
# palazzo door and the west side fall in at the back, and any other guard he
# passes stops to watch: the door is there for whoever wants it.

const LevelMap = preload("res://scripts/level_map.gd")
const SoundSynth = preload("res://scripts/sound_synth.gd")

enum Phase { RESTING, WALKING }

# Seconds before the first midnight and between one round and the next.
const FIRST := 75.0
const EVERY := 120.0
# Warning enough to get into place by the door.
const NOTICE := 20.0
const PACE := 0.85
# Guards this close to the saint stop to watch him pass.
const WATCH_RANGE := 9.0
# He waits for anybody standing right in front of him.
const ROOM_AHEAD := 2.4
# Bearers he cannot do without.
const BEARERS_NEEDED := 3

var phase: int = Phase.RESTING
var remaining := FIRST
var announced := false
# How far round the route the saint has got.
var travelled := 0.0
var route: Array[Vector3] = []
var lengths: Array[float] = []
var total := 0.0
# Set by the level: the map's "procession" block and its tile library.
var plan: Dictionary = {}
var library: Dictionary = {}

var float_node: Node3D
# {node, back, side, bearer}: each keeps their place along the route.
var walkers: Array = []
# {node, back, side, post}: guards, with the rounds they left.
var escorts: Array = []
var voice: AudioStreamPlayer

func _ready() -> void:
	for point in plan.get("route", []):
		route.append(Vector3(point[0], 0.0, point[1]))
	for i in route.size():
		var length := route[i].distance_to(route[(i + 1) % route.size()])
		lengths.append(length)
		total += length
	float_node = Node3D.new()
	float_node.name = "Saint"
	add_child(float_node)
	var builder := LevelMap.new()
	builder.build(float_node, {"place": [{"tile": plan["tile"], "at": [0, 0, 0]}]}, library, "Fittings")
	for entry in plan.get("people", []):
		var person := get_parent().get_node_or_null(str(entry[0]))
		if person != null:
			walkers.append({"node": person, "back": float(entry[1]), "side": float(entry[2]), "bearer": bool(entry[3])})
	var place := 0
	for name_ in plan.get("escort", []):
		var guard := get_parent().get_node_or_null(str(name_))
		if guard != null:
			escorts.append({"node": guard, "back": 6.0 + 1.1 * place, "side": 0.0, "post": []})
			place += 1
	voice = AudioStreamPlayer.new()
	add_child(voice)
	settle()

# Where a distance along the route falls, and which way it runs there.
func point_at(distance: float) -> Vector3:
	var left := fposmod(distance, total)
	for i in route.size():
		if left <= lengths[i]:
			return route[i].lerp(route[(i + 1) % route.size()], left / maxf(lengths[i], 0.001))
		left -= lengths[i]
	return route[0]

func heading_at(distance: float) -> Vector3:
	var step := point_at(distance + 0.3) - point_at(distance - 0.3)
	return step.normalized() if step.length() > 0.01 else Vector3.BACK

func place_for(member: Dictionary) -> Vector3:
	var along: float = travelled - float(member["back"])
	var ahead := heading_at(along)
	return point_at(along) + Vector3(ahead.z, 0.0, -ahead.x) * float(member["side"])

# Everyone stood in their places beside the resting saint.
func settle() -> void:
	travelled = 0.0
	var ahead := heading_at(0.0)
	float_node.position = point_at(0.0)
	float_node.rotation.y = atan2(ahead.x, ahead.z)
	for walker in walkers:
		var person: Node3D = walker["node"]
		if int(person.get("mood")) != 0 or int(person.get("health")) <= 0:
			continue
		person.global_position = place_for(walker)
		person.set("march", 0.0)
		person.set("home_yaw", atan2(-ahead.x, -ahead.z))
		(person.get("body") as Node3D).rotation.y = atan2(-ahead.x, -ahead.z)

func _physics_process(delta: float) -> void:
	var player := get_parent().get_node_or_null("Agent")
	if player == null or not bool(player.get("controls_enabled")):
		return
	step(delta)

# Time-stepped, so a test can walk the saint round.
func step(delta: float) -> void:
	if phase == Phase.RESTING:
		remaining -= delta
		if remaining <= NOTICE and not announced:
			announced = true
			radio("AGENT / The church is lighting candles. The saint comes out shortly, and the door guards walk with him.")
		if remaining <= 0.0:
			set_out()
		return
	var moving := bearers_ready() and not blocked_ahead()
	if moving:
		travelled += PACE * delta
		if travelled >= total:
			come_home()
			return
	var ahead := heading_at(travelled)
	float_node.position = point_at(travelled)
	float_node.rotation.y = lerp_angle(float_node.rotation.y, atan2(ahead.x, ahead.z), 1.0 - exp(-4.0 * delta))
	lead_walkers(delta, moving)
	lead_escorts()
	draw_eyes()

func set_out() -> void:
	phase = Phase.WALKING
	travelled = 0.0
	for escort in escorts:
		var guard: Node = escort["node"]
		escort["post"] = (guard.get("patrol_points") as Array).duplicate() if free_to_go(guard) else []
	if GameSettings.effects_volume > 0.0:
		voice.stream = SoundSynth.stream("bells")
		voice.volume_db = linear_to_db(GameSettings.effects_volume)
		voice.play()
	radio("AGENT / Midnight. The saint is coming out, and the door guards walk with him.")

func radio(line: String) -> void:
	var mission := get_parent().get_node_or_null("Mission")
	if mission != null:
		mission.call("show_radio", line)

func come_home() -> void:
	phase = Phase.RESTING
	remaining = EVERY
	announced = false
	for escort in escorts:
		send_back(escort)
	settle()

func bearers_ready() -> bool:
	var fit := 0
	for walker in walkers:
		var person: Node = walker["node"]
		if walker["bearer"] and int(person.get("mood")) == 0 and int(person.get("health")) > 0:
			fit += 1
	return fit >= BEARERS_NEEDED

func blocked_ahead() -> bool:
	var player := get_parent().get_node_or_null("Agent") as Node3D
	if player == null:
		return false
	var to := player.global_position - float_node.global_position
	to.y = 0.0
	return to.length() < ROOM_AHEAD and to.normalized().dot(heading_at(travelled)) > 0.5

func lead_walkers(delta: float, moving: bool) -> void:
	for walker in walkers:
		var person: Node3D = walker["node"]
		# Anyone frightened has left the procession for good.
		if int(person.get("mood")) != 0 or int(person.get("health")) <= 0:
			person.set("march", -1.0)
			continue
		var goal := place_for(walker)
		var before := person.global_position
		person.global_position = before.move_toward(goal, PACE * 1.8 * delta)
		var walked := person.global_position - before
		person.set("march", PACE if walked.length() > PACE * 0.3 * delta else 0.0)
		var face := walked if walked.length() > 0.001 else heading_at(travelled - float(walker["back"]))
		if not moving and walked.length() <= 0.001:
			face = heading_at(travelled - float(walker["back"]))
		var body := person.get("body") as Node3D
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-face.x, -face.z), 1.0 - exp(-6.0 * delta))
		person.set("home_yaw", body.rotation.y)

# Still on an ordinary round, with nothing on his mind.
func free_to_go(guard: Node) -> bool:
	return int(guard.get("health")) > 0 and int(guard.get("state")) == 0 and not bool(guard.get("ever_alerted"))

func lead_escorts() -> void:
	for escort in escorts:
		if (escort["post"] as Array).is_empty():
			continue
		var guard: Node = escort["node"]
		if not free_to_go(guard):
			send_back(escort)
			continue
		var goal := place_for(escort)
		var spot: Array[Vector3] = [goal, goal]
		guard.set("patrol_points", spot)
		# No dawdling: a man walking behind the saint does not stop for breath.
		guard.set("walked", 0.0)
		guard.set("easy_time", 0.0)
		guard.set("pause_time", 0.0)

func send_back(escort: Dictionary) -> void:
	var post: Array = escort["post"]
	if post.is_empty():
		return
	var spots: Array[Vector3] = []
	spots.assign(post)
	(escort["node"] as Node).set("patrol_points", spots)
	(escort["node"] as Node).set("waypoint", 0)
	escort["post"] = []

# The others stop what they are doing and watch him go by.
func draw_eyes() -> void:
	var at := float_node.global_position
	for guard in get_tree().get_nodes_in_group("field_security"):
		if not get_parent().is_ancestor_of(guard) or not free_to_go(guard) or is_escort(guard):
			continue
		if (guard as Node3D).global_position.distance_to(at) > WATCH_RANGE:
			continue
		guard.call("face_toward", at)
		guard.set("pause_time", maxf(float(guard.get("pause_time")), 0.4))

func is_escort(guard: Node) -> bool:
	for escort in escorts:
		if escort["node"] == guard and not (escort["post"] as Array).is_empty():
			return true
	return false
