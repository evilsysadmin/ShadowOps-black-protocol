extends RefCounted
# Work outside the story. Three offers sit on the board, each drawn from the
# game's own seed, the number of side jobs already settled and how known the
# agent is. Settling one redraws the board. An id carries everything needed to
# draw its offer again: job_<board>_<tier>_<slot>.

const SAVE_PATH := "user://jobs.cfg"
const TEMP_PATH := "user://jobs.cfg.tmp"
const PREFIX := "job_"
const SLOTS := 3

# Jobs finished (any kind) before clients offer the next grade of work.
const TIER_JOBS := [0, 2, 5]
const TIER_GRADE := [0.15, 0.5, 0.85]
const PAY_BASE := {"copy": 0.5, "wire": 0.6, "sabotage": 0.7, "hit": 0.8, "tail": 0.7, "steal": 0.75, "frame": 0.8, "kidnap": 0.85}
# The work that is a man with a round to walk, and not a thing on a table.
const MARK_KINDS := ["hit", "tail", "kidnap"]
# Taking and planting are done where the other work already stands.
const BORROWED := {"steal": ["copy"], "frame": ["sabotage", "copy"]}
# What is left of a framing fee when somebody got hurt on the night.
const FRAME_HURT := 0.4
const PAY_PER_TIER := 0.35

const SITES := {
	"casino": {"name": "THE GILDED LILY", "scene": "res://scenes/job_casino.tscn", "map": "res://data/maps/casino.json", "from_tier": 0},
	"archive": {"name": "THE ARCHIVE", "scene": "res://scenes/job_archive.tscn", "map": "res://data/maps/archive.json", "from_tier": 0},
	"docks": {"name": "PIER NINE", "scene": "res://scenes/job_docks.tscn", "map": "res://data/maps/docks.json", "from_tier": 1},
	"relay": {"name": "THE RELAY STATION", "scene": "res://scenes/job_relay.tscn", "map": "res://data/maps/relay.json", "from_tier": 0},
	"villa": {"name": "SALT VILLA", "scene": "res://scenes/job_villa.tscn", "map": "res://data/maps/villa.json", "from_tier": 1},
	"old_town": {"name": "THE OLD TOWN", "scene": "res://scenes/job_old_town.tscn", "map": "res://data/maps/old_town.json", "from_tier": 1},
}

# Where each kind of work can be done: the ground the house's own side jobs
# stand on, so every one of them can be walked to.
const SPOTS := {
	"casino": {
		"copy": [["CHIP LEDGER", "the chip ledger", [14.5, 1.06, -12.0]], ["PHONE BOOK", "the owner's phone book", [-12.0, 1.0, -12.5]], ["GUEST LIST", "the guest list", [-7.0, 1.0, 13.0]]],
		"wire": [["HIGH TABLE", "the high-stakes table", [-18.2, 1.0, 1.9]], ["BALLROOM", "the ballroom stage", [52.0, 1.3, -6.0]]],
		"sabotage": [["THE LIMOUSINE", "the owner's limousine", [14.5, 0.9, 22.0]], ["GENERATORS", "the generators", [37.0, 1.2, -29.8]]],
	},
	"archive": {
		"copy": [["BANK INDEX", "the bank index", [-4.4, 1.22, 3.12]], ["VISITOR BOOK", "the visitor book", [16.0, 1.0, 62.4]], ["ACCESS LOG", "the access log", [-18.72, 1.35, -7.6]], ["MANIFEST", "the transfer manifest", [52.0, 1.0, -6.7]]],
		"wire": [["STAFF LINE", "the staff phone line", [-58.0, 1.0, -6.4]]],
		"sabotage": [["COURIER VAN", "the courier's van", [75.0, 1.35, 41.0]]],
	},
	"docks": {
		"copy": [["CARGO SEALS", "the cargo seals", [-14.2, 1.2, 7.3]], ["DOCKET", "the shipping docket", [65.3, 1.2, -25.5]]],
		"wire": [["HARBOUR RADIO", "the harbourmaster's radio", [-40.9, 1.0, -34.0]], ["THE TRAWLER", "the trawler's wheelhouse", [-33.0, 0.9, -61.0]]],
		"sabotage": [["FUEL PUMP", "the fuel pump", [69.4, 1.0, -44.0]]],
	},
	"relay": {
		"copy": [["MAINTENANCE LOG", "the maintenance log", [-7.5, 0.94, -9.38]], ["GATE ROSTER", "the gate roster", [18.0, 1.0, 67.4]], ["DEPOT MANIFEST", "the depot manifest", [-52.0, 1.0, 29.7]]],
		"wire": [["BARRACKS RADIO", "the barracks radio", [-58.0, 1.0, -24.7]], ["DISH FEED", "the dish feed", [-74.0, 1.3, 25.0]]],
		"sabotage": [["UPLINK TRUNK", "the uplink trunk", [19.72, 1.35, -7.0]], ["PUMP LOG", "the fuel pump", [62.0, 1.0, 50.4]]],
	},
	"villa": {
		"copy": [["GUEST LIST", "the guest list", [4.8, 1.0, 4.0]], ["THE LEDGER", "the accountant's ledger", [-16.0, 1.2, -22.0]]],
		"wire": [["GRAND PIANO", "the grand piano", [-18.0, 1.15, 0.0]]],
		"sabotage": [["CHASE BOAT", "the chase boat", [42.7, 0.9, -57.0]]],
	},
	"old_town": {
		"copy": [["DONATION BOOK", "the donation book", [-48.0, 1.1, -8.6]], ["NOTARY'S DIARY", "the notary's diary", [21.0, 1.2, -26.0]]],
		"wire": [["MAYOR'S TABLE", "the mayor's table", [23.0, 0.9, -1.5]]],
		"sabotage": [["GUARDS' WINE", "the guards' wine", [-20.0, 1.1, -27.0]]],
	},
}

# Where a mark can be found of an evening: [where he stands, what he faces, the
# winch for a load hung over him or null, where his man waits (else behind him)].
# A round is drawn from these. A stop with a winch can also take a spiked glass.
const STOPS := {
	"casino": [
		[[33.0, -10.6], [34.8, -12.2], null, [30.8, -10.2]],
		[[-44.1, -8.1], [-56.0, -8.1], null, [-25.0, 6.5]],
		[[-30.0, -24.0], [-30.0, -38.0], null, [-24.0, -17.0]],
		[[-16.0, 6.0], [-18.2, 2.35], [-12.5, 4.0], [-16.0, -1.6]],
		[[24.0, 1.5], [20.1, 1.5], [28.0, 1.5]],
		[[45.0, 9.2], [51.0, 9.2], [49.0, 9.2]],
		[[-50.0, 8.0], [-56.0, 8.0], [-46.0, 8.0]],
		[[-2.0, 13.6], [-5.5, 10.1], [1.5, 15.6]],
		[[20.0, -20.0], [18.1, -20.0], [24.0, -20.0]],
		[[-50.0, -20.0], [-50.0, -16.1], [-46.0, -20.0]],
	],
	"archive": [
		[[7.0, 11.2], [7.0, 20.0], null],
		[[-28.0, 12.0], [-34.0, 12.0], null],
		[[34.0, 9.0], [34.0, 13.9], [38.0, 9.0]],
		[[-7.0, 11.2], [-7.0, 9.1], [-3.0, 11.2]],
		[[9.0, 1.0], [9.0, -0.9], [13.0, 1.0]],
		[[-22.0, 24.0], [-25.9, 20.1], [-18.0, 24.0]],
		[[22.0, 24.0], [25.9, 20.1], [26.0, 24.0]],
		[[-58.0, 0.0], [-63.8, 0.0], [-54.0, 0.0]],
		[[34.0, 40.0], [28.0, 40.0], [38.0, 40.0]],
		[[-40.0, -34.0], [-40.0, -37.0], [-36.0, -34.0]],
	],
	"docks": [
		[[-37.8, 13.1], [-44.0, 13.1], null],
		[[-37.8, -4.6], [-44.0, -4.6], null],
		[[27.5, 7.3], [34.0, 7.3], [27.5, 11.0]],
		[[-37.8, 1.5], [-38.8, 2.5], [-33.8, 1.5]],
		[[-2.3, 19.2], [0.2, 16.7], [1.7, 19.2]],
		[[14.0, -39.0], [14.0, -33.0], [18.0, -39.0]],
		[[-25.5, -21.0], [-23.0, -18.5], [-21.5, -21.0]],
		[[34.0, 24.0], [37.8, 20.2], [38.0, 24.0]],
		[[55.0, -38.5], [52.1, -38.5], [59.0, -38.5]],
		[[-16.0, -38.4], [-16.0, -32.4], [-12.0, -38.4]],
	],
	"relay": [
		[[-10.0, -8.4], [-10.0, -9.9], [-10.0, -4.4]],
		[[10.0, -2.4], [8.1, -2.4], [14.0, -2.4]],
		[[-6.6, 12.4], [-6.6, 10.1], [-2.6, 12.4]],
		[[-9.5, 36.0], [-9.5, 30.0], [-5.5, 36.0]],
		[[9.5, 36.0], [9.5, 30.0], [13.5, 36.0]],
		[[-30.0, -4.0], [-24.0, -4.0], [-26.0, -4.0]],
		[[24.0, -8.0], [20.1, -8.0], [28.0, -8.0]],
		[[-62.0, 40.0], [-62.0, 38.1], [-58.0, 40.0]],
		[[40.0, -2.0], [40.0, -4.7], [44.0, -2.0]],
		[[-42.0, 35.6], [-44.9, 35.6], [-38.0, 35.6]],
	],
	"villa": [
		[[-9.0, 13.0], [-4.7, 13.0], [-5.5, 15.0]],
		[[9.0, 30.0], [9.0, 33.8], [13.0, 30.0]],
		[[-29.5, 18.0], [-29.5, 24.0], [-25.5, 18.0]],
		[[-28.5, -4.0], [-22.5, -4.0], [-24.5, -4.0]],
		[[-8.0, -5.0], [-6.1, -6.9], [-4.0, -5.0]],
		[[13.0, -14.5], [13.0, -12.1], [17.0, -14.5]],
		[[26.0, -5.0], [27.9, -5.0], [26.0, -1.0]],
		[[7.0, -37.0], [7.0, -31.0], [11.0, -37.0]],
		[[14.0, -2.0], [14.0, 4.0], [18.0, -2.0]],
		[[-15.4, 1.4], [-15.4, 5.8], [-11.9, 3.4]],
	],
	"old_town": [
		[[-18.0, 17.0], [-20.0, 19.0], [-14.0, 17.0]],
		[[16.0, -8.0], [16.0, -14.0], [20.0, -8.0]],
		[[-13.0, -18.5], [-13.0, -21.8], [-9.0, -18.5]],
		[[5.0, -33.0], [5.0, -35.8], [9.0, -33.0]],
		[[-9.0, -39.0], [-11.8, -39.0], [-5.0, -39.0]],
		[[6.6, -10.4], [6.6, -16.4], [10.6, -10.4]],
		[[-5.0, 10.6], [1.0, 10.6], [-1.0, 10.6]],
		[[3.0, 17.6], [7.2, 21.8], [6.5, 19.6]],
		[[8.0, 3.6], [8.0, 9.6], [12.0, 3.6]],
		[[-33.0, -24.0], [-33.0, -20.0], [-29.0, -24.0]],
	],
}
const CARS := {"casino": [18.7, 0.05, 21.0], "archive": [73.0, 0.05, 41.0], "docks": [-43.75, 0.05, 13.6],
	"relay": [-46.0, 0.05, 40.0], "villa": [-18.0, 0.05, 30.0], "old_town": [-30.0, 0.05, 54.0]}
# How a mark is dressed tonight: [rig, suit, what the client calls it].
const LOOKS := [["collector", Color(0.56, 0.58, 0.62), "a pale suit"], ["collector", Color(0.12, 0.14, 0.24), "a navy suit"],
	["collector", Color(0.42, 0.29, 0.17), "a brown suit"], ["handler", Color(0.22, 0.24, 0.26), "glasses and a grey suit"],
	["handler", Color(0.74, 0.72, 0.66), "glasses and a cream suit"], ["guest", Color(0.62, 0.52, 0.38), "a camel coat and scarf"],
	["guest", Color(0.34, 0.08, 0.10), "a wine-red coat and scarf"]]
# A round stays in one quarter of the site: the load and the rest of it are
# picked from the stops nearest his drink.
const NEAR_LOADS := 3
const NEAR_REST := 5
# A death nobody asks about is worth this much more.
const ACCIDENT_PAY := 1.5
# What can make a night harder, what it adds to the fee, and how it is told.
const CONDITIONS := {
	"extra": {"pay": 1.25, "tell": "extra men on site (+25%)"},
	"blackout": {"pay": 1.1, "tell": "grid fault, half the lights are out (+10%)"},
	"short": {"pay": 1.2, "tell": "he is only staying seven minutes (+20%)", "kinds": ["hit", "tail", "kidnap"]},
	"silent": {"pay": 1.0, "tell": "not one shot: 30% more, or they pay 60%", "kinds": ["hit"]},
}
# Paid at the end, on what the agent actually did.
const SILENT_KEPT := 1.3
const SILENT_BROKEN := 0.6
const LINES := ["Five minutes.", "Not here. Later.", "I said tonight.", "Who counts these things?"]
const MARKS := ["Aldo Brandt", "Cesare Lupo", "Milan Reuk", "Tomas Ibarra", "Piet Aker", "Renzo Valli", "Anton Sorel", "Oskar Dieng"]

const CLIENTS := {
	"copy": [["A rival bookkeeper", "wants to know what the other side writes down"], ["A widow's lawyer", "needs proof that will never be handed over willingly"], ["An insurance man", "pays for figures he can deny having seen"]],
	"wire": [["A union organiser", "wants to hear what is said when he is not in the room"], ["A claims adjuster", "cannot ask a judge"], ["A jealous partner", "in business, or so he says"]],
	"sabotage": [["A haulier", "lost his licence and remembers who took it"], ["A competitor", "wants one bad night for them"], ["A tenant", "was put out on the street and has saved up"]],
	"tail": [["A wife's solicitor", "needs to know who he meets"], ["A newspaper man", "pays for faces, not rumours"], ["A nervous partner", "wants proof before moving against him"]],
	"steal": [["A dealer", "has a buyer waiting and no questions"], ["A sacked foreman", "says they owe him and will not pay"], ["A collector", "was refused the sale and remembers it"]],
	"frame": [["A councillor", "needs a rival explaining himself for a month"], ["A business partner", "wants the blame to fall somewhere else"], ["An ex-wife's brother", "has waited a long time for this"]],
	"kidnap": [["A moneylender", "wants a long talk about a debt"], ["A family", "was robbed and wants him to say where it went"], ["A quiet man with a van", "does not say who he works for"]],
	"hit": [["The families of three debtors", "have pooled what is left to see him stop"], ["A former partner", "was sold out and wants it settled"], ["A woman who gives no name", "says the law had its chance"]],
}

# "settled" counts side jobs done; "gross" and "costs" are what they paid and took.
static var loaded := false
static var seed_value := 0
static var settled := 0
static var gross := 0
static var costs := 0
static var drawn := {}

static func load_saved() -> void:
	loaded = true
	seed_value = 0
	settled = 0
	gross = 0
	costs = 0
	drawn = {}
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	for key in ["seed", "settled", "gross", "costs"]:
		var stored: Variant = config.get_value("board", key, 0)
		if not stored is int or stored < 0:
			return
	seed_value = config.get_value("board", "seed", 0)
	settled = config.get_value("board", "settled", 0)
	gross = config.get_value("board", "gross", 0)
	costs = config.get_value("board", "costs", 0)

static func ensure() -> void:
	if not loaded:
		load_saved()

static func save() -> bool:
	var config := ConfigFile.new()
	config.set_value("board", "seed", seed_value)
	config.set_value("board", "settled", settled)
	config.set_value("board", "gross", gross)
	config.set_value("board", "costs", costs)
	if config.save(TEMP_PATH) != OK:
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(TEMP_PATH), ProjectSettings.globalize_path(SAVE_PATH)) == OK

static func count() -> int:
	ensure()
	return settled

static func earned() -> int:
	ensure()
	return gross

static func spent_on_living() -> int:
	ensure()
	return costs

static func is_job(operation: String) -> bool:
	return operation.begins_with(PREFIX)

static func tier_for(jobs_done: int) -> int:
	var tier := 0
	for index in TIER_JOBS.size():
		if jobs_done >= int(TIER_JOBS[index]):
			tier = index
	return tier

# The offers on the table now.
static func listing(jobs_done: int) -> Array[String]:
	ensure()
	if seed_value == 0:
		seed_value = 1 + randi() % 1000000
		save()
	var ids: Array[String] = []
	for slot in SLOTS:
		ids.append("%s%d_%d_%d" % [PREFIX, settled, tier_for(jobs_done), slot])
	return ids

# A job drawn on an earlier board is history: it can be replayed but not paid.
static func is_settled(operation: String) -> bool:
	ensure()
	return is_job(operation) and int(parts(operation)[0]) < settled

static func settle(operation: String, pay: int, expenses: int) -> bool:
	ensure()
	if not is_job(operation) or pay < 0 or expenses < 0:
		return false
	if is_settled(operation):
		return true
	var before := [settled, gross, costs]
	settled += 1
	gross += pay
	costs += mini(expenses, pay)
	if save():
		return true
	settled = before[0]
	gross = before[1]
	costs = before[2]
	return false

# board, tier, slot
static func parts(operation: String) -> Array[int]:
	var fields := operation.trim_prefix(PREFIX).split("_")
	var result: Array[int] = [0, 0, 0]
	for index in mini(3, fields.size()):
		result[index] = maxi(0, int(fields[index]))
	result[1] = mini(result[1], TIER_JOBS.size() - 1)
	result[2] = mini(result[2], SLOTS - 1)
	return result

static func offer(operation: String) -> Dictionary:
	ensure()
	if not drawn.has(operation):
		var where := parts(operation)
		drawn[operation] = draw(where[0], where[1], where[2])
	return drawn[operation]

# The same board always deals the same three: three different kinds of work,
# spread over the sites a client of this grade can send anyone to.
static func draw(board: int, tier: int, slot: int) -> Dictionary:
	var deck := RandomNumberGenerator.new()
	deck.seed = hash("%d:%d:%d" % [seed_value, board, tier])
	var kinds := shuffled(PAY_BASE.keys(), deck)
	var sites := shuffled(SITES.keys().filter(func(site): return int(SITES[site]["from_tier"]) <= tier), deck)
	var kind: String = kinds[slot]
	var site: String = sites[slot % sites.size()]
	var own := RandomNumberGenerator.new()
	own.seed = hash("%d:%d:%d:%d" % [seed_value, board, tier, slot])
	var client: Array = CLIENTS[kind][own.randi() % CLIENTS[kind].size()]
	var conditions := draw_conditions(kind, tier, own)
	# Marks are paid for at every grade; better clients pay better for all of it.
	var scale := snappedf(float(PAY_BASE[kind]) * (1.0 + PAY_PER_TIER * tier) * own.randf_range(0.92, 1.12), 0.05)
	for condition in conditions:
		scale = snappedf(scale * float(CONDITIONS[condition]["pay"]), 0.05)
	var job := {"kind": kind, "site": site, "tier": tier, "grade": float(TIER_GRADE[tier]), "scale": scale,
		"expenses": roundi(scale * 25.0), "conditions": conditions, "scene": SITES[site]["scene"], "map": SITES[site]["map"],
		"context": "%s / A PAID JOB" % SITES[site]["name"],
		# Only a mark may be taken loudly: the rest is worth nothing once they know.
		"unseen": kind not in ["hit", "kidnap", "steal"]}
	if kind in MARK_KINDS:
		describe_hit(job, client, MARKS[own.randi() % MARKS.size()], own)
		job["look"] = LOOKS[own.randi() % LOOKS.size()]
		if kind == "tail":
			describe_tail(job, client)
		elif kind == "kidnap":
			describe_kidnap(job, client)
		job["description"] += " He is in %s." % job["look"][2]
	else:
		var places: Array = []
		for source: String in BORROWED.get(kind, [kind]):
			places.append_array(SPOTS[site][source])
		describe_work(job, client, places[own.randi() % places.size()])
	if not conditions.is_empty():
		var told := " · ".join(conditions.map(func(condition): return str(CONDITIONS[condition]["tell"])))
		job["description"] += "\nTONIGHT: %s." % told
	return job

# A first client keeps it simple; the better the name, the more there is wrong.
static func draw_conditions(kind: String, tier: int, deck: RandomNumberGenerator) -> Array:
	var pool := CONDITIONS.keys().filter(func(key): return not CONDITIONS[key].has("kinds") or kind in CONDITIONS[key]["kinds"])
	var count := deck.randi() % 2 if tier == 0 else tier
	return shuffled(pool, deck).slice(0, count)

static func has_condition(operation: String, condition: String) -> bool:
	return is_job(operation) and (offer(operation)["conditions"] as Array).has(condition)

# What keeping, or breaking, the client's terms does to the fee.
static func terms_factor(operation: String, report: Dictionary) -> float:
	var factor := 1.0
	if kind_of(operation) == "frame" and bool(report.get("guard_down", false)):
		factor *= FRAME_HURT
	if has_condition(operation, "silent"):
		factor *= SILENT_KEPT if int(report.get("shots", 0)) == 0 else SILENT_BROKEN
	return factor

# What sort of work this is, or nothing when it is not off the board.
static func kind_of(operation: String) -> String:
	return str(offer(operation)["kind"]) if is_job(operation) else ""

static func shuffled(items: Array, deck: RandomNumberGenerator) -> Array:
	var result := items.duplicate()
	for index in range(result.size() - 1, 0, -1):
		var other := deck.randi() % (index + 1)
		var held: Variant = result[index]
		result[index] = result[other]
		result[other] = held
	return result

static func describe_work(job: Dictionary, client: Array, place: Array) -> void:
	var item: String = place[0]
	var thing: String = place[1]
	var kind: String = job["kind"]
	var verb: String = {"copy": "Photograph", "wire": "Wire", "sabotage": "Tamper with", "steal": "Take", "frame": "Plant evidence at"}[kind]
	var title: String = {"copy": "COPY", "wire": "WIRE", "sabotage": "ACCIDENT", "steal": "THEFT", "frame": "FRAME"}[kind]
	job["at"] = Vector3(place[2][0], place[2][1], place[2][2])
	job["title"] = "%s / %s" % [title, item]
	job["item"] = item
	job["seconds"] = {"copy": 4.0, "wire": 5.0, "sabotage": 7.0, "steal": 6.0, "frame": 6.0}[kind]
	# Tools on metal carry.
	job["noise"] = 6.0 if kind == "sabotage" else 0.0
	job["prompt"] = "Hold [E] to %s %s" % [verb.to_lower(), thing]
	job["working"] = {"copy": "Photographing", "wire": "Fitting the wire", "sabotage": "Working on it", "steal": "Packing it up", "frame": "Planting it"}[kind]
	job["radio"] = "AGENT / The job is %s. If they ever think somebody was here, nobody pays." % thing
	job["done"] = "AGENT / Done. Out, and nobody the wiser."
	job["description"] = "%s %s. %s %s and leave. One full alert and the whole thing is worth nothing." % [client[0], client[1], verb, thing]
	job["recover"] = "SIDE JOB: %s | %s %s" % [title, verb, thing]
	job["secured"] = "DONE | Leave the way you came"
	job["complete"] = "JOB COMPLETE | %s" % {"copy": "The copy is sold", "wire": "Somebody is listening", "sabotage": "It will look like bad luck", "steal": "Somebody is poorer tonight", "frame": "Somebody is in for a bad month"}[kind]

	if kind == "steal":
		job["radio"] = "AGENT / Take %s. It will be missed soon, so do not linger." % thing
		job["done"] = "AGENT / Got it. Walk before they count."
		job["description"] = "%s %s. Take %s and walk out with it. Less than a minute after it goes, they will notice." % [client[0], client[1], thing]
		job["secured"] = "DONE | Get out before it is missed"
	elif kind == "frame":
		job["radio"] = "AGENT / Something of somebody else's goes to %s. Nobody sees, nobody gets hurt." % thing
		job["done"] = "AGENT / It's there. Somebody will find it."
		job["description"] = "%s %s. Plant the evidence at %s and leave. One full alert and it is worthless; knock anybody down and they pay less than half." % [client[0], client[1], thing]

# The stops of one night's round, in the order he walks them, and which of them
# has his drink and which has the load over it.
static func draw_round(site: String, own: RandomNumberGenerator) -> Dictionary:
	var pool: Array = STOPS[site]
	var rigged: Array = range(pool.size()).filter(func(index): return pool[index][2] != null)
	var drink: int = rigged[own.randi() % rigged.size()]
	var from := Vector2(pool[drink][0][0], pool[drink][0][1])
	var nearest := func(a: int, b: int) -> bool:
		return from.distance_to(Vector2(pool[a][0][0], pool[a][0][1])) < from.distance_to(Vector2(pool[b][0][0], pool[b][0][1]))
	var loads: Array = rigged.filter(func(index): return index != drink)
	loads.sort_custom(nearest)
	var hung: int = loads[own.randi() % NEAR_LOADS]
	var rest: Array = range(pool.size()).filter(func(index): return index != drink and index != hung)
	rest.sort_custom(nearest)
	var chosen: Array = [drink, hung] + shuffled(rest.slice(0, NEAR_REST), own).slice(0, 2)
	# Walked round their middle, so that he does not cross his own path.
	var middle := Vector2.ZERO
	for index in chosen:
		middle += Vector2(pool[index][0][0], pool[index][0][1]) / chosen.size()
	chosen.sort_custom(func(a: int, b: int) -> bool:
		return (Vector2(pool[a][0][0], pool[a][0][1]) - middle).angle() < (Vector2(pool[b][0][0], pool[b][0][1]) - middle).angle())
	return {"order": chosen, "drink": chosen.find(drink), "load": chosen.find(hung)}

# Where his man waits at a stop: the place it names, or a few steps back.
static func post_at(stop: Array) -> Vector3:
	if stop.size() > 3:
		return Vector3(stop[3][0], 0.05, stop[3][1])
	var back := Vector3(stop[0][0] - stop[1][0], 0.0, stop[0][1] - stop[1][1]).normalized()
	return Vector3(stop[0][0], 0.05, stop[0][1]) + back * 2.2

# The same round, watched instead of ended.
static func describe_tail(job: Dictionary, client: Array) -> void:
	var mark: String = job["mark"]
	var surname := mark.get_slice(" ", 1)
	var place := str(SITES[job["site"]]["name"]).capitalize()
	job["title"] = "TAIL / %s" % surname.to_upper()
	job["radio"] = "AGENT / %s. Three photographs, at three stops. They want him breathing and none the wiser." % mark
	job["description"] = "%s %s: photograph %s at three stops of his round at %s. Stay out of his eye. Lay a finger on him, or raise one full alert, and it is worth nothing." % [client[0], client[1], mark, place]
	job["recover"] = "SIDE JOB: TAIL | Photograph %s at three stops" % mark
	job["secured"] = "THREE GOOD FRAMES | Walk out the way you came"
	job["complete"] = "JOB COMPLETE | The pictures are sold"
	job["prompt"] = ""

# The same round again, and this time he goes home with the agent.
static func describe_kidnap(job: Dictionary, client: Array) -> void:
	var mark: String = job["mark"]
	var surname := mark.get_slice(" ", 1)
	var place := str(SITES[job["site"]]["name"]).capitalize()
	job["title"] = "SNATCH / %s" % surname.to_upper()
	job["radio"] = "AGENT / %s, alive. Put him to sleep and get him to the van, the way you came in." % mark
	job["description"] = "%s %s: bring in %s from %s, breathing. Knock him out from behind, drag him to the way you came in and load him. If he dies, nobody pays." % [client[0], client[1], mark, place]
	job["recover"] = "SIDE JOB: SNATCH | Knock out %s and drag him to your way out" % mark
	job["secured"] = "HE IS IN THE VAN | Get in and go"
	job["complete"] = "JOB COMPLETE | Delivered, breathing"
	job["prompt"] = ""

static func describe_hit(job: Dictionary, client: Array, mark: String, own: RandomNumberGenerator) -> void:
	var site: String = job["site"]
	var night := draw_round(site, own)
	var stops: Array = []
	for index in night["order"].size():
		var stop: Array = STOPS[site][night["order"][index]]
		var at := Vector3(stop[0][0], 0.05, stop[0][1])
		var face := Vector3(stop[1][0], 1.0, stop[1][1])
		var act: String = ["smoke", "call", ""][own.randi() % 3]
		if index == int(night["drink"]):
			act = "drink"
		elif index == int(night["load"]):
			act = ""
		var post := post_at(stop)
		stops.append({"at": at, "face": face, "seconds": own.randf_range(20.0, 32.0), "act": act,
			"line": LINES[index % LINES.size()], "guard_at": post, "guard_face": post + (post - at).normalized() * 6.0})
	var hung: Array = STOPS[site][night["order"][night["load"]]]
	var under: Vector3 = stops[night["load"]]["at"]
	# Indoors at the Lily it is a chandelier; out of doors, a slung pallet.
	var indoors := site == "casino" and under.x > -20.0 and under.x < 56.0 and under.z > -14.0 and under.z < 10.0
	job["mishaps"] = {"drink": night["drink"], "load": night["load"], "winch": hung[2], "chandelier": indoors}
	var surname := mark.get_slice(" ", 1)
	job["mark"] = mark
	job["routine"] = stops
	job["car"] = Vector3(CARS[site][0], CARS[site][1], CARS[site][2])
	job["at"] = stops[0]["at"]
	job["title"] = "MARK / %s" % surname.to_upper()
	job["item"] = mark.to_upper()
	job["radio"] = "AGENT / %s. One man with him, and he bolts for his car. Bad luck pays half as much again: his glass, or a load over his head." % mark
	job["description"] = "%s %s: %s is at %s tonight, going his rounds with a bodyguard. Catch him at the right moment and walk out the way you came. Frighten him and he runs for his car. Make it look like bad luck and they pay half as much again." % [client[0], client[1], mark, str(SITES[job["site"]]["name"]).capitalize()]
	job["recover"] = "SIDE JOB: MARK | Eliminate %s" % mark
	job["secured"] = "%s IS DONE | Walk out the way you came" % surname.to_upper()
	job["complete"] = "JOB COMPLETE | The client can sleep"
