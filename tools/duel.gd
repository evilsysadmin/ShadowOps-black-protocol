extends SceneTree
# A firefight on a bench, to put a number on how hard the guards are: the agent
# in a yard with a few crates against one kind of response, played by the bot's
# hands, many times over.
#
#   godot --headless --fixed-fps 60 --path . --script tools/duel.gd -- --touch \
#     --enc=police|security|swat|army --how=open|cover|blind [--n=10]
#
# Point XDG_DATA_HOME somewhere empty: it plays on whatever save it finds, and
# with an empty one that is the starting pistol. Prints one line, "DUEL {json}".

const Yard := Vector3(300.0, 0.0, 300.0)
const LIMIT := 60.0
const PUSH_AFTER := 6.0
const SIDES := {
	"police": [["police", ""], ["police", ""], ["police", ""]],
	"security": [["patrol", "regular"], ["patrol", "regular"], ["patrol", "regular"]],
	"swat": [["swat", "veteran"], ["swat", "veteran"], ["swat", "veteran"], ["swat", "veteran"]],
	"army": [["soldier", "veteran"], ["soldier", "veteran"], ["gunner", "veteran"]],
}

var enc := "police"
var how := "cover"
var runs := 10
var frames := 0
var done := 0
# Loaded once the autoloads are up: preloading them would not compile.
var LevelMap: GDScript
var NavGrid: GDScript
var level: Node
var agent: CharacterBody3D
var men: Array = []
var tactics: RefCounted
var held := {}
var taps: Array = []
var clock := 0.0
var fire_in := 0.0
var reload_in := 0.0
var shots_before := 0
var unseen := 0.0
var pushing := false
var results: Array = []

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--enc="):
			enc = argument.substr(6)
		if argument.begins_with("--how="):
			how = argument.substr(6)
		if argument.begins_with("--n="):
			runs = int(argument.substr(4))

func box(parent: Node3D, size: Vector3, at: Vector3, low := false) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = size
	shape.shape = solid
	body.add_child(shape)
	parent.add_child(body)
	body.global_position = Yard + at
	if low:
		body.add_to_group("low_cover")

func setup() -> void:
	seed(1000 + done)
	LevelMap = load("res://scripts/level_map.gd")
	NavGrid = load("res://scripts/nav_grid.gd")
	root.get_node("Campaign").selected_operation = "hotel"
	level = load("res://scenes/hotel.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	# Broad daylight on the yard: with no lamps counted, nowhere is in shadow.
	level.set_meta("light_sources", [])
	level.set_meta("light_buckets", {})
	var mission := level.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.free()
	for person in get_nodes_in_group("civilians"):
		person.free()
	# The level's own cover is nowhere near; keep the search to the yard.
	for body in get_nodes_in_group("low_cover"):
		body.remove_from_group("low_cover")
	var yard := Node3D.new()
	level.add_child(yard)
	box(yard, Vector3(40.0, 0.4, 40.0), Vector3(0, -0.2, 0))
	box(yard, Vector3(2.4, 1.1, 0.5), Vector3(0, 0.55, 0), true)
	for x in [-4.0, 4.0]:
		box(yard, Vector3(2.0, 1.1, 0.6), Vector3(x, 0.55, -7.0), true)
		box(yard, Vector3(2.0, 2.6, 0.6), Vector3(x * 1.7, 1.3, -10.0))
	box(yard, Vector3(2.0, 1.1, 0.6), Vector3(0, 0.55, -8.5), true)
	agent = level.get_node("Agent")

func begin() -> void:
	var yard := level.get_child(level.get_child_count() - 1) as Node3D
	var navigator: RefCounted = NavGrid.new()
	navigator.call("build", yard)
	level.set_meta(NavGrid.META, navigator)
	agent.global_position = Yard + (Vector3(4.0, 0.05, 1.0) if how == "open" else Vector3(0.0, 0.05, 0.75))
	agent.rotation.y = 0.0
	agent.set("field_mode", true)
	agent.set("controls_enabled", true)
	agent.set("weapon_drawn", true)
	agent.get("combat").set("reserve", 300)
	men = []
	var side: Array = SIDES[enc]
	for i in side.size():
		var at := Yard + Vector3((i - (side.size() - 1) * 0.5) * 3.0, 0.0, -11.0)
		var man: CharacterBody3D = LevelMap.guard({"name": "Duel%d" % i, "kind": side[i][0], "rank": side[i][1], "armed": true, "at": [at.x, 0.05, at.z], "patrol": [[at.x, at.z], [at.x, at.z + 1.0]]})
		level.add_child(man)
		man.get("rng").seed = 100 * done + i + 1
		if side[i][0] != "police" and side[i][0] != "patrol":
			man.set("grade", 1.0)
		man.set("ever_alerted", true)
		man.call("investigate_alarm", agent.global_position)
		men.append(man)
	tactics = load("res://tools/playbot_cover.gd").new()
	shots_before = int(agent.get("combat").get("shots_fired"))
	clock = 0.0
	unseen = 0.0
	pushing = false

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func hold(code: Key, down: bool) -> void:
	if held.get(code, false) != down:
		held[code] = down
		key(code, down)

func tap(code: Key) -> void:
	key(code, true)
	taps.append(code)

func mouse(button: MouseButton, down: bool) -> void:
	if held.get(100 + button, false) == down:
		return
	held[100 + button] = down
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = Vector2(640, 360)
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func standing() -> Array:
	return men.filter(func(man): return is_instance_valid(man) and int(man.get("health")) > 0 and man.get("surrendered") != true)

# The nearest man he could put a round into if he stood up.
func mark() -> Node3D:
	var best: Node3D = null
	var near := 60.0
	var space := agent.get_world_3d().direct_space_state
	for man: Node3D in standing():
		var gap := man.global_position.distance_to(agent.global_position)
		var query := PhysicsRayQueryParameters3D.create(agent.global_position + Vector3(0, 1.6, 0), man.global_position + Vector3(0, 1.2, 0))
		query.exclude = [agent.get_rid()]
		if gap < near and space.intersect_ray(query).get("collider") == man:
			near = gap
			best = man
	return best

func face(point: Vector3, pitch := true) -> void:
	var camera: Camera3D = agent.get("camera")
	var want := point - camera.global_position
	var have := -camera.global_transform.basis.z
	agent.rotate_y(wrapf(atan2(-want.x, -want.z) - atan2(-have.x, -have.z), -PI, PI) * 0.35)
	if pitch:
		var pivot: Node3D = agent.get("pivot")
		pivot.rotation.x = clampf(pivot.rotation.x + (atan2(want.y, Vector2(want.x, want.z).length()) - atan2(have.y, Vector2(have.x, have.z).length())) * 0.35, -1.0, 1.0)

func play(delta: float) -> void:
	var combat: Node = agent.get("combat")
	var rounds := int(combat.get("rounds"))
	var man := mark()
	var wants := {"aim": true, "fire": true}
	hold(KEY_W, false)
	reload_in -= delta
	unseen = 0.0 if man != null else unseen + delta
	if unseen > PUSH_AFTER:
		pushing = true
	if man != null and man.global_position.distance_to(agent.global_position) < 11.0:
		pushing = false
	if pushing and not standing().is_empty():
		if agent.get("cover_active") == true:
			tap(KEY_C)
		var toward: Vector3 = ((standing()[0] as Node3D).global_position - agent.global_position) * Vector3(1, 0, 1)
		agent.rotation.y = atan2(-toward.x, -toward.z)
		mouse(MOUSE_BUTTON_LEFT, false)
		mouse(MOUSE_BUTTON_RIGHT, false)
		hold(KEY_W, true)
		return
	if how != "open":
		wants = tactics.decide(agent, delta, rounds, how == "blind")
	if wants.has("flee"):
		if agent.get("cover_active") == true:
			tap(KEY_C)
		var way: Vector3 = wants["flee"]
		agent.rotation.y = atan2(-way.x, -way.z)
		hold(KEY_W, true)
		mouse(MOUSE_BUTTON_RIGHT, false)
		mouse(MOUSE_BUTTON_LEFT, false)
		return
	if wants.has("cover"):
		mouse(MOUSE_BUTTON_LEFT, false)
		mouse(MOUSE_BUTTON_RIGHT, false)
		var them: Vector3 = standing()[0].global_position
		var place: Dictionary = tactics.find_spot(agent, them)
		if place.is_empty():
			wants = {"aim": true, "fire": true}
		else:
			var spot: Vector3 = place["spot"]
			var gap := (spot - agent.global_position) * Vector3(1, 0, 1)
			if gap.length() > 0.3:
				agent.rotation.y = atan2(-gap.x, -gap.z)
				hold(KEY_W, true)
			else:
				var toward: Vector3 = ((place["body"] as Node3D).global_position - agent.global_position) * Vector3(1, 0, 1)
				agent.rotation.y = atan2(-toward.x, -toward.z)
				if Engine.get_physics_frames() % 20 == 0:
					tap(KEY_C)
			return
	if rounds <= 0 or wants.has("reload"):
		mouse(MOUSE_BUTTON_LEFT, false)
		if reload_in <= 0.0:
			reload_in = 1.0
			tap(KEY_R)
		return
	if man != null:
		face(man.global_position + Vector3(0, 0.85 if man.get("ducked") == true else 1.25, 0))
	mouse(MOUSE_BUTTON_RIGHT, bool(wants.get("aim", false)))
	fire_in -= delta
	if not bool(wants.get("fire", false)) or man == null:
		mouse(MOUSE_BUTTON_LEFT, false)
	elif fire_in <= 0.0:
		var down: bool = held.get(101, false)
		mouse(MOUSE_BUTTON_LEFT, not down)
		fire_in = 0.08 if not down else 0.35

func finish(outcome: String) -> void:
	for id in held.keys():
		if held[id]:
			if int(id) >= 100 and int(id) < 110:
				mouse(int(id) - 100, false)
			else:
				hold(id, false)
	results.append({"outcome": outcome, "seconds": snappedf(clock, 0.1), "hurt": int(agent.get("maximum_health")) - maxi(0, int(agent.get("health"))),
		"down": men.size() - standing().size(), "of": men.size(), "shots": int(agent.get("combat").get("shots_fired")) - shots_before, "hits": int(agent.get("combat").get("target_hits"))})
	level.free()
	level = null
	done += 1
	frames = 0

func _process(_delta: float) -> bool:
	if level == null:
		if done >= runs:
			report()
			return true
		setup()
	return false

func report() -> void:
	var count := func(what: String) -> int: return results.filter(func(r): return r["outcome"] == what).size()
	var mean := func(field: String) -> float: return snappedf(results.reduce(func(sum, r): return sum + float(r[field]), 0.0) / results.size(), 0.1)
	print("DUEL ", JSON.stringify({"enc": enc, "how": how, "n": results.size(), "won": count.call("won"), "died": count.call("died"), "timeout": count.call("timeout"),
		"seconds": mean.call("seconds"), "hurt": mean.call("hurt"), "down": mean.call("down"), "shots": mean.call("shots"), "hits": mean.call("hits")}))

func _physics_process(delta: float) -> bool:
	if level == null:
		return false
	frames += 1
	if frames < 10:
		return false
	if frames == 10:
		begin()
		return false
	for code in taps:
		key(code, false)
	taps.clear()
	clock += delta
	if int(agent.get("health")) <= 0:
		finish("died")
	elif standing().is_empty():
		finish("won")
	elif clock >= LIMIT:
		finish("timeout")
	else:
		play(delta)
	return false
