extends Node
# Ways in leave a trace. A window left up, or a door that should be locked left
# standing open, is seen by a guard who comes to look, takes a partner, shuts
# it and keeps his eyes open. Shutting it first (or climbing through while
# sneaking) leaves nothing to find.

const LampWatch = preload("res://scripts/lamp_watch.gd")
const CHECK_EVERY := 0.5
const SETTLE := 1.0
const NOTICE_SIGHT := 14.0
const NOTICE_NEAR := 4.0
const AT_IT := 2.3
const PARTNER_RANGE := 30.0
const SPOTTED := {
	"window": ["That window was latched.", "Who opened that window?"],
	"door": ["That door was locked.", "I locked that. I know I did."],
}
const FOUND := {
	"window": "Catch is forced. We've got company.",
	"door": "Lock's been worked. Eyes open.",
}

var windows: Node
var doors: Node
var mission: Node
var traces: Dictionary = {}
var clock := 0.0

# What is showing now, as {key, kind, at, across, entry}.
func open_traces() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for i in range(windows.windows.size() if windows != null else 0):
		var window: Dictionary = windows.windows[i]
		if bool(window["ajar"]):
			found.append({"key": "window%d" % i, "kind": "window", "at": window["at"], "across": window["across"], "entry": window})
	for i in range(doors.doors.size() if doors != null else 0):
		var door: Dictionary = doors.doors[i]
		if bool(door["was_locked"]) and not bool(door["locked"]) and bool(door["by_player"]) and float(door["open"]) > 0.5:
			found.append({"key": "door%d" % i, "kind": "door", "at": door["at"], "across": (door["root"] as Node3D).global_basis.z, "entry": door})
	return found

func _physics_process(delta: float) -> void:
	clock += delta
	if clock >= CHECK_EVERY:
		step(clock)
		clock = 0.0

func step(elapsed: float) -> void:
	var showing := open_traces()
	var keys := showing.map(func(trace): return trace["key"])
	for key in traces.keys():
		if key not in keys:
			traces.erase(key)
	for trace in showing:
		var state: Dictionary = traces.get_or_add(trace["key"], {"age": 0.0, "guard": null})
		state["age"] = float(state["age"]) + elapsed
		var guard: Variant = state["guard"]
		if guard != null and is_instance_valid(guard) and int(guard.get("health")) > 0:
			if LampWatch.flat_gap(guard.global_position, trace["at"]) <= AT_IT:
				shut(trace, guard)
			elif not guard.call("can_check_lamp"):
				# Something more pressing took him off it; it can be found again.
				state["guard"] = null
		elif float(state["age"]) >= SETTLE:
			state["guard"] = send(trace)

func free_guards() -> Array:
	return get_tree().get_nodes_in_group("field_security").filter(func(guard): return int(guard.get("health")) > 0 and not guard.get("disarmed") and guard.call("can_check_lamp"))

# Where to stand to look at it from one side.
static func spot_beside(trace: Dictionary, from: Vector3, off: float) -> Vector3:
	var across: Vector3 = trace["across"]
	var side := signf((from - Vector3(trace["at"])).dot(across))
	return Vector3(trace["at"]) + across * (side if side != 0.0 else 1.0) * off

func notices(guard: Node3D, trace: Dictionary) -> bool:
	var target := spot_beside(trace, guard.global_position, 0.3) + Vector3(0, 1.6, 0)
	var to := target - guard.global_position
	to.y = 0.0
	var away := to.length()
	if away > NOTICE_SIGHT or (away > NOTICE_NEAR and (guard.get("facing") as Vector3).dot(to / away) < 0.4):
		return false
	var eye := guard.global_position + Vector3(0, 1.6, 0)
	var query := PhysicsRayQueryParameters3D.create(eye, target)
	query.exclude = [(guard as CollisionObject3D).get_rid()]
	return guard.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func send(trace: Dictionary) -> Node3D:
	var free := free_guards()
	var first: Node3D = null
	for guard: Node3D in free:
		if notices(guard, trace) and (first == null or LampWatch.flat_gap(guard.global_position, trace["at"]) < LampWatch.flat_gap(first.global_position, trace["at"])):
			first = guard
	if first == null:
		return null
	var spot := spot_beside(trace, first.global_position, 1.1)
	spot.y = first.global_position.y
	first.call("check_lamp", spot, "lamp")
	first.call("say", SPOTTED[trace["kind"]][absi(String(first.name).hash()) % 2], 2.8)
	var second: Node3D = null
	for guard: Node3D in free:
		if guard != first and LampWatch.flat_gap(guard.global_position, first.global_position) <= PARTNER_RANGE and (second == null or LampWatch.flat_gap(guard.global_position, first.global_position) < LampWatch.flat_gap(second.global_position, first.global_position)):
			second = guard
	if second != null:
		var along: Vector3 = (trace["across"] as Vector3).cross(Vector3.UP)
		second.call("check_lamp", spot + along * 1.8, "lamp_partner")
	if mission != null:
		mission.call("note_breach", str(trace["kind"]))
	return first

func shut(trace: Dictionary, guard: Node) -> void:
	var entry: Dictionary = trace["entry"]
	if trace["kind"] == "window":
		entry["ajar"] = false
		windows.call("show_state", entry)
	else:
		entry["by_player"] = false
	guard.set("ever_alerted", true)
	guard.call("say", FOUND[trace["kind"]], 3.0)
	traces.erase(trace["key"])
