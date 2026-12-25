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
const PAY_BASE := {"copy": 0.5, "wire": 0.6, "sabotage": 0.7, "hit": 0.8}
const PAY_PER_TIER := 0.35

const SITES := {
	"casino": {"name": "THE GILDED LILY", "scene": "res://scenes/job_casino.tscn", "map": "res://data/maps/casino.json", "from_tier": 0},
	"archive": {"name": "THE ARCHIVE", "scene": "res://scenes/job_archive.tscn", "map": "res://data/maps/archive.json", "from_tier": 0},
	"docks": {"name": "PIER NINE", "scene": "res://scenes/job_docks.tscn", "map": "res://data/maps/docks.json", "from_tier": 1},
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
}

# A mark's evening: where he stops, what he faces, and his car.
const ROUNDS := {
	"casino": {"car": [18.7, 0.05, 21.0], "stops": [
		[[33.0, -10.6], [34.8, -12.2], "drink", [30.8, -10.2]], [[-16.0, 6.0], [-18.2, 2.35], "", [-16.0, -1.6]], [[-44.1, -8.1], [-56.0, -8.1], "smoke", [-25.0, 6.5]], [[-30.0, -24.0], [-30.0, -38.0], "call", [-24.0, -17.0]]]},
	"archive": {"car": [73.0, 0.05, 41.0], "stops": [
		[[-7.0, 11.2], [-7.0, 20.0], "smoke"], [[-28.0, 12.0], [-34.0, 12.0], "call"], [[34.0, 9.0], [34.0, 16.0], ""], [[7.0, 11.2], [7.0, 20.0], "drink"]]},
	"docks": {"car": [-43.75, 0.05, 13.6], "stops": [
		[[-37.8, 13.1], [-44.0, 13.1], "smoke"], [[-2.3, -12.0], [-2.3, -20.0], "call"], [[27.5, 7.3], [34.0, 7.3], ""], [[-37.8, -4.6], [-44.0, -4.6], "drink"]]},
}
# How bad luck can find him: the stop he has a drink at, the stop that has
# something heavy over it, and where the line holding that is made off.
const MISHAPS := {
	"casino": {"drink": 0, "load": 1, "winch": [-12.5, 4.0], "chandelier": true},
	"archive": {"drink": 3, "load": 2, "winch": [38.0, 9.0], "chandelier": false},
	"docks": {"drink": 3, "load": 2, "winch": [27.5, 11.0], "chandelier": false},
}
# A death nobody asks about is worth this much more.
const ACCIDENT_PAY := 1.5
const LINES := ["Five minutes.", "Not here. Later.", "I said tonight.", "Who counts these things?"]
const MARKS := ["Aldo Brandt", "Cesare Lupo", "Milan Reuk", "Tomas Ibarra", "Piet Aker", "Renzo Valli", "Anton Sorel", "Oskar Dieng"]

const CLIENTS := {
	"copy": [["A rival bookkeeper", "wants to know what the other side writes down"], ["A widow's lawyer", "needs proof that will never be handed over willingly"], ["An insurance man", "pays for figures he can deny having seen"]],
	"wire": [["A union organiser", "wants to hear what is said when he is not in the room"], ["A claims adjuster", "cannot ask a judge"], ["A jealous partner", "in business, or so he says"]],
	"sabotage": [["A haulier", "lost his licence and remembers who took it"], ["A competitor", "wants one bad night for them"], ["A tenant", "was put out on the street and has saved up"]],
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
	# Marks are paid for at every grade; better clients pay better for all of it.
	var scale := snappedf(float(PAY_BASE[kind]) * (1.0 + PAY_PER_TIER * tier) * own.randf_range(0.92, 1.12), 0.05)
	var job := {"kind": kind, "site": site, "tier": tier, "grade": float(TIER_GRADE[tier]), "scale": scale,
		"expenses": roundi(scale * 25.0), "scene": SITES[site]["scene"], "map": SITES[site]["map"],
		"context": "%s / A PAID JOB" % SITES[site]["name"],
		# Only a mark may be taken loudly: the rest is worth nothing once they know.
		"unseen": kind != "hit"}
	if kind == "hit":
		describe_hit(job, client, MARKS[own.randi() % MARKS.size()], own)
	else:
		var places: Array = SPOTS[site][kind]
		describe_work(job, client, places[own.randi() % places.size()])
	return job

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
	var verb: String = {"copy": "Photograph", "wire": "Wire", "sabotage": "Tamper with"}[kind]
	var title: String = {"copy": "COPY", "wire": "WIRE", "sabotage": "ACCIDENT"}[kind]
	job["at"] = Vector3(place[2][0], place[2][1], place[2][2])
	job["title"] = "%s / %s" % [title, item]
	job["item"] = item
	job["seconds"] = {"copy": 4.0, "wire": 5.0, "sabotage": 7.0}[kind]
	# Tools on metal carry.
	job["noise"] = 6.0 if kind == "sabotage" else 0.0
	job["prompt"] = "Hold [E] to %s %s" % [verb.to_lower(), thing]
	job["working"] = {"copy": "Photographing", "wire": "Fitting the wire", "sabotage": "Working on it"}[kind]
	job["radio"] = "AGENT / The job is %s. If they ever think somebody was here, nobody pays." % thing
	job["done"] = "AGENT / Done. Out, and nobody the wiser."
	job["description"] = "%s %s. %s %s and leave. One full alert and the whole thing is worth nothing." % [client[0], client[1], verb, thing]
	job["recover"] = "SIDE JOB: %s | %s %s" % [title, verb, thing]
	job["secured"] = "DONE | Leave the way you came"
	job["complete"] = "JOB COMPLETE | %s" % {"copy": "The copy is sold", "wire": "Somebody is listening", "sabotage": "It will look like bad luck"}[kind]

static func describe_hit(job: Dictionary, client: Array, mark: String, own: RandomNumberGenerator) -> void:
	var round_of: Dictionary = ROUNDS[job["site"]]
	var stops: Array = []
	for index in round_of["stops"].size():
		var stop: Array = round_of["stops"][index]
		var at := Vector3(stop[0][0], 0.05, stop[0][1])
		var face := Vector3(stop[1][0], 1.0, stop[1][1])
		# His man waits a few steps back the way they came, watching behind him.
		var back := Vector3(at.x - face.x, 0.0, at.z - face.z).normalized()
		# Some rooms have a proper place for him to wait.
		var post := at + back * 2.2
		if stop.size() > 3:
			post = Vector3(stop[3][0], 0.05, stop[3][1])
		stops.append({"at": at, "face": face, "seconds": own.randf_range(20.0, 32.0), "act": stop[2],
			"line": LINES[index % LINES.size()], "guard_at": post, "guard_face": post + back * 6.0})
	var surname := mark.get_slice(" ", 1)
	job["mark"] = mark
	job["routine"] = stops
	job["mishaps"] = MISHAPS[job["site"]]
	job["car"] = Vector3(round_of["car"][0], round_of["car"][1], round_of["car"][2])
	job["at"] = stops[0]["at"]
	job["title"] = "MARK / %s" % surname.to_upper()
	job["item"] = mark.to_upper()
	job["radio"] = "AGENT / %s. One man with him, and he bolts for his car. Bad luck pays half as much again: his glass, or a load over his head." % mark
	job["description"] = "%s %s: %s is at %s tonight, going his rounds with a bodyguard. Catch him at the right moment and walk out the way you came. Frighten him and he runs for his car. Make it look like bad luck and they pay half as much again." % [client[0], client[1], mark, str(SITES[job["site"]]["name"]).capitalize()]
	job["recover"] = "SIDE JOB: MARK | Eliminate %s" % mark
	job["secured"] = "%s IS DONE | Walk out the way you came" % surname.to_upper()
	job["complete"] = "JOB COMPLETE | The client can sleep"
