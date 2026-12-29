extends RefCounted
const SceneGroups = preload("res://scripts/scene_groups.gd")
# The guards' radio net, overheard by the agent. It only watches what guards,
# witnesses and cameras already do; it never changes behaviour, rewards or saves.

# Mirrors of guard.gd / civilian.gd values, read through get().
const SUSPICIOUS := 1
const ALERT := 2
const SEARCH := 3
const COVER := 5
const WITNESS_ALARMED := 2

const AMBIENT_FIRST := 7.0
const AMBIENT_EVERY := 22.0
const REPEAT_COOLDOWN := 12.0
const LINE_GAP := 0.25
# A remark waiting for the air goes stale after this long.
const PENDING_LIFE := 7.0

# Each exchange is a list of lines; "{who}" is the patrol or camera involved.
const AMBIENT := [
	["DISPATCH: Patrol, radio check.", "{who}: Loud and clear. Sadly."],
	["{who}: Who is covering me at six?", "DISPATCH: The rota says you.", "{who}: I am me.", "DISPATCH: Then you're covered."],
	["{who}: The side door is sticking again.", "DISPATCH: Open a ticket.", "{who}: I did. In March.", "DISPATCH: Then it's a known issue."],
	["DISPATCH: Report anything unusual.", "{who}: Define unusual.", "DISPATCH: Anything that creates paperwork."],
	["{who}: The coffee machine is down.", "DISPATCH: Severity?", "{who}: I may cry.", "DISPATCH: Sev one. Escalating."],
	["DISPATCH: All cameras are green.", "{who}: Are they recording?", "DISPATCH: ...They're green."],
	["{who}: Quiet night.", "DISPATCH: Do not say that word.", "{who}: Which one? Night?"],
]

# kind: [priority, variants]. Higher priority cuts off whatever is on air.
const EVENTS := {
	"suspicion": [1, [["{who}: Hang on. Something moved."], ["{who}: Did that shadow just do something?"]]],
	"clear": [1, [["{who}: Nothing there.", "DISPATCH: Closing it. Root cause: the building."],
		["{who}: False alarm.", "DISPATCH: Third this week. I'm muting it."]]],
	"noise": [2, [["{who}: Heard something. Checking.", "DISPATCH: If it's the pipes again, don't log it."],
		["{who}: Noise on my side.", "DISPATCH: Define noise.", "{who}: The kind you walk toward."]]],
	"lost": [2, [["{who}: Lost visual. Searching."], ["{who}: They were right here.", "DISPATCH: Were they, or is it flapping?"]]],
	"gave_up": [2, [["{who}: Gone. Resuming patrol.", "DISPATCH: Marking it cannot reproduce."],
		["{who}: Nothing. Back to my route.", "DISPATCH: Fine. Nobody sleeps tonight, though."]]],
	"blind": [2, [["DISPATCH: We lost {who}.", "DISPATCH: Probably DNS."]]],
	"contact": [3, [["{who}: Contact! Armed intruder!", "DISPATCH: Copy. We never scheduled this drill."],
		["{who}: Intruder! Right in front of me!", "DISPATCH: All units, converge."]]],
	"witness": [3, [["DISPATCH: Someone is on the panic line. Move."]]],
	"camera": [3, [["DISPATCH: {who} has a live one. Go."]]],
	"cover": [3, [["{who}: Taking cover! Shots!", "DISPATCH: Say again? Shots where?"],
		["{who}: Somebody's shooting in here!", "DISPATCH: Do not engage. Repeat, do not engage."]]],
	"backup": [3, [["{who}: Shots fired! Request backup!", "DISPATCH: Copy. All units, respond."],
		["{who}: Armed intruder, I need help!", "DISPATCH: Help is coming. Slowly, but it's coming."]]],
	"hit": [3, [["{who}: Taking fire!"]]],
	"found": [4, [["DISPATCH: {who} is on the floor. Somebody did that.", "DISPATCH: All units. This is not a drill. Probably."]]],
	"down": [4, [["DISPATCH: {who}, respond.", "DISPATCH: {who}? ...That is not like them."],
		["DISPATCH: {who}, check in.", "DISPATCH: ...Somebody wake the manager."]]],
}

var speaker := ""
var text := ""
var exchanges_started := 0
var queue: Array[String] = []
var priority := 0
var pending: Dictionary = {}
var remaining := 0.0
var clock := 0.0
var next_ambient := AMBIENT_FIRST
var incident := false
var memory: Dictionary = {}
var names: Dictionary = {}
var last_said: Dictionary = {}
var turns: Dictionary = {}
static var ambient_turn := 0

func advance(delta: float, scene: Node) -> void:
	clock += delta
	for member in SceneGroups.under(scene, ["field_security", "civilians", "cctv"]):
		if member.is_in_group("field_security"):
			watch_guard(member)
		elif member.is_in_group("civilians"):
			watch_witness(member)
		elif member.is_in_group("cctv"):
			watch_camera(member)
	if remaining > 0.0:
		remaining -= delta
		if remaining <= 0.0:
			speak_next()
	if not incident and remaining <= 0.0 and clock >= next_ambient:
		start_ambient()

# First sight of anything only records it; lines come from later changes.
func watch_guard(guard: Node) -> void:
	var id := guard.get_instance_id()
	var now := {"state": int(guard.get("state")), "health": int(guard.get("health")),
		"from_alert": bool(guard.get("search_from_alert")), "found": guard.get("found") == true,
		"keying": guard.get("keying") == true}
	if not names.has(id):
		names[id] = "PATROL-%d" % (names.size() + 1)
		memory[id] = now
		return
	var before: Dictionary = memory[id]
	memory[id] = now
	var who: String = names[id]
	if now["health"] <= 0:
		if before["health"] > 0:
			incident = true
			silence(who)
			say("down", who)
		elif now["found"] and not before["found"]:
			say("found", who)
		return
	var state: int = now["state"]
	var was: int = before["state"]
	if state == ALERT:
		incident = true
	if state == COVER:
		incident = true
	if now["keying"] and not before["keying"]:
		say("backup", who)
	if now["health"] < before["health"]:
		say("hit", who)
	elif state == COVER and was != COVER:
		say("cover", who)
	elif state == was:
		return
	elif state == ALERT and was == SEARCH and before["from_alert"]:
		# Found again: a waiting "lost visual" would now be wrong.
		if pending.get("who", "") == who:
			pending = {}
	elif state == ALERT:
		say("contact", who)
	elif state == SEARCH and was == ALERT:
		say("lost", who)
	elif state == SEARCH and not now["from_alert"]:
		say("noise", who)
	elif state == SUSPICIOUS and was < SUSPICIOUS:
		say("suspicion", who)
	elif was == SEARCH and state < ALERT:
		say("gave_up" if before["from_alert"] else "clear", who)

func watch_witness(person: Node) -> void:
	var id := person.get_instance_id()
	var alarmed := int(person.get("mood")) == WITNESS_ALARMED
	if alarmed and memory.get(id, true) == false:
		incident = true
		say("witness", str(person.name))
	memory[id] = alarmed

func watch_camera(camera: Node) -> void:
	var id := camera.get_instance_id()
	var now := {"triggered": bool(camera.get("triggered")), "dead": int(camera.get("health")) <= 0}
	var before: Dictionary = memory.get(id, now)
	memory[id] = now
	var who := str(camera.name).to_upper()
	if now["triggered"] and not before["triggered"]:
		incident = true
		say("camera", who)
	if now["dead"] and not before["dead"]:
		say("blind", who)

func say(kind: String, who: String) -> void:
	var key := kind + "/" + who
	if clock - float(last_said.get(key, -REPEAT_COOLDOWN)) < REPEAT_COOLDOWN:
		return
	var weight: int = EVENTS[kind][0]
	last_said[key] = clock
	# Only bigger news cuts in; anything else waits its turn, newest first.
	if remaining > 0.0 and weight <= priority:
		if pending.is_empty() or pending["who"] == who or weight >= int(pending["weight"]):
			pending = {"kind": kind, "who": who, "weight": weight, "at": clock}
		return
	if pending.get("who", "") == who:
		pending = {}
	play(kind, who)

func play(kind: String, who: String) -> void:
	var weight: int = EVENTS[kind][0]
	var variants: Array = EVENTS[kind][1]
	var turn := int(turns.get(kind, 0))
	turns[kind] = turn + 1
	start(variants[turn % variants.size()], who, weight)

func start_ambient() -> void:
	var patrols: Array[String] = []
	for id in names:
		if int(memory[id]["health"]) > 0:
			patrols.append(names[id])
	if patrols.is_empty():
		return
	start(AMBIENT[ambient_turn % AMBIENT.size()], patrols[ambient_turn % patrols.size()], 0)
	ambient_turn += 1

func start(lines: Array, who: String, weight: int) -> void:
	queue.clear()
	for line in lines:
		queue.append(str(line).replace("{who}", who))
	priority = weight
	exchanges_started += 1
	speak_next()

func speak_next() -> void:
	if queue.is_empty():
		clear()
		var waiting := pending
		pending = {}
		if not waiting.is_empty() and clock - float(waiting["at"]) <= PENDING_LIFE:
			play(waiting["kind"], waiting["who"])
		return
	var line: String = queue.pop_front()
	var split := line.find(": ")
	speaker = line.substr(0, split)
	text = line.substr(split + 2)
	remaining = duration_of(text)

# The patrol on air, if it is one of them: what a direction finder points at.
func speaker_node() -> Node3D:
	for id in names:
		if names[id] == speaker:
			return instance_from_id(id) as Node3D
	return null

# A downed guard does not finish their sentence.
func silence(who: String) -> void:
	queue = queue.filter(func(line: String) -> bool: return not line.begins_with(who + ":"))
	if pending.get("who", "") == who:
		pending = {}
	if speaker == who:
		clear()

func clear() -> void:
	queue.clear()
	speaker = ""
	text = ""
	priority = 0
	remaining = 0.0
	next_ambient = clock + AMBIENT_EVERY

static func duration_of(line: String) -> float:
	return clampf(1.6 + line.length() * 0.045, 2.2, 4.5) + LINE_GAP
