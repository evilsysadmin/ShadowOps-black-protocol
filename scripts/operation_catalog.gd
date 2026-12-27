extends RefCounted

# Work outside the story; its ids and words are drawn, not listed here.
const Jobs = preload("res://scripts/job_board.gd")

const HOTEL := "unexpected_guest"
const ARCHIVE := "silent_archive"
const RELAY := "night_relay"
const CASINO := "counting_room"
const DOCKS := "pier_nine"
const VILLA := "salt_villa"
const FEAST := "saints_eve"
const EMBASSY := "persona_non_grata"
# The reprisal: not part of the campaign ladder. It arrives when enough footage of the agent is out there.
const NIGHT_VISIT := "night_visit"
# A side contract on the Gilded Lily: not a rung of the ladder, open from the second job.
const CONTRACT := "last_orders"

# Two more side contracts where nobody must ever know: a full alert loses the job.
const WIRE := "open_line"
const BRAKES := "loose_wheel"
const CONTRACTS := [CONTRACT, WIRE, BRAKES]

# Where he starts: two small jobs for people who cannot afford better, ahead of
# the hotel. No locks worth the name, a handful of men with batons.
const COLLECTION := "the_collection"
const ERRAND := "the_errand"
const OPENERS := [COLLECTION, ERRAND]
# What a client takes off when the whole street heard about it.
const NOISE_PENALTY := 0.5
const OPENER := {
	COLLECTION: {
		"title": "THE COLLECTION", "item": "CASH BOX", "context": "OSSORIO MOTORS / AFTER CLOSING",
		"scene": "res://scenes/the_collection.tscn", "map": "res://data/maps/garage.json",
		"prompt": "[E] Take the cash box",
		"recover": "THE COLLECTION | Take the cash box from the office",
		"secured": "GOT THE BOX | Back to your car",
		"complete": "DONE | The widow gets her money",
		"radio": "AGENT / Office is in the back corner of the workshop. Three men with sticks. I have had worse shifts. Don't shoot anybody.",
		"taken": "AGENT / Got it. Now walk. Do not run.",
		"description": "A widow on your street lent a mechanic her savings and got a slammed door for it. She cannot pay much. The cash box is in the office at the back of his workshop, and three of his men sit up with it, with batons. You have been a soldier, not a thief: go in quiet, by the roller door or round the side, take the box and get back to your car.",
		"clean": "CLIENT / Nobody saw you? Bless you. Here, it is all I can manage.",
		"loud": "CLIENT / The whole street heard. I have police at my door asking about a box. You get half.",
	},
	ERRAND: {
		"title": "THE ERRAND", "item": "LEDGER", "context": "BAR AURELIO / LAST ORDERS",
		"scene": "res://scenes/the_errand.tscn", "map": "res://data/maps/back_room.json",
		"prompt": "[E] Take the debt book",
		"recover": "THE ERRAND | Take the debt book from the back room",
		"secured": "GOT THE BOOK | Back to your car",
		"complete": "DONE | Nobody owes the bar a thing",
		"radio": "AGENT / Book is in the back room. The front is a bar: walk in like you drink there. The alley has a door too.",
		"taken": "AGENT / That's the book. Out, and finish nobody's drink.",
		"description": "The man who runs the back room of Bar Aurelio lends at a rate that eats people, and writes every one of them down. One of them wants the book to disappear. The bar is open and nobody minds a man who walks in with his gun out of sight; past the staff door or through the alley is another matter.",
		"clean": "CLIENT / He still thinks he mislaid it. That is worth every coin.",
		"loud": "CLIENT / I asked for a book, not a riot. He knows somebody came for it. Half.",
	},
}

static func noise_factor(operation: String, report: Dictionary) -> float:
	return NOISE_PENALTY if OPENERS.has(operation) and bool(report.get("alerted", false)) else 1.0
# What is done on the spot, by holding E: how long, how far it can be heard
# every couple of seconds, and what the screens say about it.
const QUIET := {
	WIRE: {
		"title": "OPEN LINE", "item": "LISTENING POST", "seconds": 5.0, "noise": 0.0,
		"scene": "res://scenes/open_line.tscn", "map": "res://data/maps/archive.json",
		"prompt": "Hold [E] to plant the wire", "working": "Planting the wire",
		"context": "RESTRICTED ARCHIVE / A PAID JOB",
		"radio": "AGENT / Reading room, under the far table. If they ever think somebody was here, they will sweep for it and I do not get paid.",
		"done": "AGENT / It is listening. Out, and nobody the wiser.",
		"description": "A claims adjuster wants to hear what gets said in the archive's reading room, and he is not the kind who can ask a judge. Get in, fix the wire under the reading table and leave. It is worth something only while nobody suspects it: one full alert and they sweep the room, and there is no fee.",
		"recover": "OPERATION: OPEN LINE | Plant the wire in the reading room",
		"secured": "WIRE IN PLACE | Leave the way you came",
		"complete": "OPERATION COMPLETE | The room is talking",
	},
	BRAKES: {
		"title": "LOOSE WHEEL", "item": "FOREMAN'S CAR", "seconds": 7.0, "noise": 6.0,
		"scene": "res://scenes/loose_wheel.tscn", "map": "res://data/maps/docks.json",
		"prompt": "Hold [E] to slacken the wheel", "working": "Working the wheel nuts",
		"context": "PIER NINE / A PAID JOB",
		"radio": "AGENT / Grey saloon by the admin block. The wrench will be heard, so pick the moment. It has to look like bad luck.",
		"done": "AGENT / Two nuts finger tight. Gone before he finds his keys.",
		"description": "A haulier who lost his licence to the Pier Nine foreman wants the man to have a bad drive home. Slacken a front wheel on his saloon outside the admin block and leave. The work is noisy and takes a while, and it has to pass for an accident: one full alert and somebody checks the car, and there is no fee.",
		"recover": "OPERATION: LOOSE WHEEL | Slacken the wheel on the foreman's car",
		"secured": "WHEEL LOOSE | Leave the way you came",
		"complete": "OPERATION COMPLETE | He will not get far",
	},
}

# Work done on the spot by holding E.
static func is_quiet(operation: String) -> bool:
	return QUIET.has(operation) or (Jobs.is_job(operation) and Jobs.offer(operation)["kind"] not in ["hit", "tail"])

static func quiet_of(operation: String) -> Dictionary:
	return Jobs.offer(operation) if Jobs.is_job(operation) else QUIET[operation]

# Work that is worth nothing once they know somebody has been.
static func must_stay_unseen(operation: String) -> bool:
	return Jobs.offer(operation)["unseen"] if Jobs.is_job(operation) else QUIET.has(operation)

# A freelancer with no name is paid like one. The early commissions are cheap
# work for clients who do not know him; the money comes with the reputation the
# earlier jobs built, so each job pays more than the last.
const PAY_SCALE := {COLLECTION: 0.35, ERRAND: 0.4, HOTEL: 0.5, ARCHIVE: 0.6, RELAY: 0.8, CASINO: 1.0, DOCKS: 1.2, VILLA: 1.4, FEAST: 1.6, EMBASSY: 1.8, CONTRACT: 0.9, WIRE: 0.9, BRAKES: 1.1}

# Rent and expenses come out of each completed job's pay, once per operation
# (a replay never costs or pays twice). A fixed slice, never more than two fifths
# of the poorest pay for that job: the squeeze is felt but it is not a simulator.
const EXPENSES := {COLLECTION: 10, ERRAND: 12, HOTEL: 20, ARCHIVE: 24, RELAY: 30, CASINO: 40, DOCKS: 45, VILLA: 50, FEAST: 55, EMBASSY: 60, CONTRACT: 30, WIRE: 30, BRAKES: 35}

# How professional the other side is, 0 to 1. The first client's building is watched
# by a rent-a-cop outfit: poor aim, thin rounds, kit held together with tape. Each
# later target pays for better. Tests that count the flat rate see full grade.
const GUARD_GRADE := {COLLECTION: 0.0, ERRAND: 0.0, HOTEL: 0.0, ARCHIVE: 0.25, RELAY: 0.5, CASINO: 0.75, DOCKS: 1.0, VILLA: 1.0, FEAST: 1.0, EMBASSY: 1.0, CONTRACT: 0.5, WIRE: 0.5, BRAKES: 0.75}

static func grade_of(operation: String) -> float:
	return float(Jobs.offer(operation)["grade"]) if Jobs.is_job(operation) else float(GUARD_GRADE.get(operation, 1.0))

static func guard_grade(operation: String) -> float:
	return 1.0 if flat_pay else grade_of(operation)

# One line for the briefing: who is on the other side.
static func guard_note(operation: String) -> String:
	var grade := grade_of(operation)
	if grade < 0.2:
		return "Security: a rent-a-cop outfit. Tired guns, thin rounds. Mostly rookies: they panic."
	if grade < 0.45:
		return "Security: a cheap contractor. Mostly pistols, patched kit. Jumpy, few old hands."
	if grade < 0.7:
		return "Security: a regional firm. Some training, some corners cut. A few veterans among them."
	if grade < 0.95:
		return "Security: the family's own muscle. Better kept, better shots. Expect veterans."
	return "Security: professionals. Well armed, well paid. Veterans who cover each other and call it in."

static func expenses_for(operation: String) -> int:
	if flat_pay:
		return 0
	return int(Jobs.offer(operation)["expenses"]) if Jobs.is_job(operation) else int(EXPENSES.get(operation, 0))

# The purchase and settlement tests count credits against a flat rate; they set this.
static var flat_pay := false

static func pay_scale(operation: String) -> float:
	if flat_pay:
		return 1.0
	return float(Jobs.offer(operation)["scale"]) if Jobs.is_job(operation) else float(PAY_SCALE.get(operation, 1.0))

static func available_operations(first_complete: bool, second_complete := false, third_complete := false, fourth_complete := false, fifth_complete := false, sixth_complete := false, seventh_complete := false) -> Array[String]:
	var result: Array[String] = [HOTEL]
	if first_complete:
		# Ahead of the ladder, so the briefing still opens on the next rung.
		result.append_array(CONTRACTS)
		result.append(ARCHIVE)
		if second_complete:
			result.append(RELAY)
			if third_complete:
				result.append(CASINO)
				if fourth_complete:
					result.append(DOCKS)
					if fifth_complete:
						result.append(VILLA)
						if sixth_complete:
							result.append(FEAST)
							if seventh_complete:
								result.append(EMBASSY)
	return result

static func title_for(operation: String) -> String:
	if OPENER.has(operation):
		return OPENER[operation]["title"]
	if Jobs.is_job(operation):
		return Jobs.offer(operation)["title"]
	if is_quiet(operation):
		return quiet_of(operation)["title"]
	if operation == CONTRACT:
		return "LAST ORDERS"
	if operation == NIGHT_VISIT:
		return "THE NIGHT VISIT"
	if operation == FEAST:
		return "SAINT'S EVE"
	if operation == EMBASSY:
		return "PERSONA NON GRATA"
	if operation == VILLA:
		return "SALT VILLA"
	if operation == DOCKS:
		return "PIER NINE"
	if operation == CASINO:
		return "THE COUNTING ROOM"
	if operation == RELAY:
		return "NIGHT RELAY"
	return "SILENT ARCHIVE" if operation == ARCHIVE else "UNEXPECTED GUEST"

# Sites whose security carry no guns, bar the man in charge.
const BATON_BRIEF := " Security here carry batons and a radio; only the captain has a gun. Shooting an unarmed man brings the police fast and costs you."

static func description_for(operation: String, intel_choice: String, relay_route := "independent") -> String:
	if OPENER.has(operation):
		return OPENER[operation]["description"]
	if Jobs.is_job(operation):
		return Jobs.offer(operation)["description"]
	if is_quiet(operation):
		return quiet_of(operation)["description"]
	if operation == CONTRACT:
		return "Nico Ferrant collects for the Corvo family, and somebody he collected from has pooled what is left to see him stop. He spends the evening at the Gilded Lily: a drink at the ballroom bar, the VIP lounge, a cigarette out by the pool, a call in the back yard, then round again. His bodyguard goes where he goes and waits where he is told. Catch him at the right moment and walk out the way you came. Frighten him and he runs for his car."
	if operation == NIGHT_VISIT:
		return "Your face was on the tapes. Somebody has gone through the footage, found where you sleep and sent a crew to tidy up. They are already in the flat. Grab your go-bag from the kitchen corner and get out by the fire escape, or put the crew down. People who do this for a living carry better kit than any guard you have met."
	if operation == EMBASSY:
		return "The deeds were paid for by somebody: a commercial attache at the Varesian embassy, who keeps the list of everyone on his payroll in the cipher room. Tonight the ambassador receives. Walk in with the guests, or find your own way, take the list and leave by the car in the lane behind the garden. The security chief carries the cipher room key; the room also has a window. His Excellency likes a toast, and security likes to listen. The staff jackets hang in the kitchen."
	if operation == FEAST:
		return "Varga's ledger shows what the money was for: half the old town, bought on paper from people who do not know it yet. The notary signs at midnight, while the square follows the saint. The deeds are in his safe at the back of the Palazzo Ruvo. Walk in with the crowd by the south gate, gun out of sight, take the deeds and leave by the car in the lane behind the palazzo. The steward carries the study key."
	if operation == VILLA:
		return "The manifest names a buyer: Anselm Varga, who keeps his ledger on a drive in the study of his house above the sea. Tonight he has guests. Walk up the coast road to the party, take the drive and leave by the boathouse at the far end of the estate. The head of security carries the study key."
	if operation == DOCKS:
		return "The Corvo family moves more than slot money. Their trawler is loading at Pier Nine tonight, and the harbour master's office, deep in the admin block, holds the cargo manifest. The yard is wide, with patrols, cameras and cranes: slip through the gate, take the manifest and leave the way you came. The foreman has the office key."
	if operation == CASINO:
		return "The Corvo family skims the Gilded Lily and keeps a second set of books in the counting room. Enter by the service door, take the books from the safe and leave the way you came. The house has its own muscle."
	if operation == RELAY:
		match relay_route:
			"handler":
				return "Official access confirmed. Recover the relay drive and extract from the west entrance." + BATON_BRIEF
			"rook":
				return "Rook arranged a maintenance entrance. Recover the relay drive and extract from the east entrance." + BATON_BRIEF
		return "No sponsor support. Recover the relay drive and return to the south entrance." + BATON_BRIEF
	if operation == ARCHIVE:
		if intel_choice == "share":
			return "Your handler supplied access intelligence. Recover the archive ledger and return to extraction." + BATON_BRIEF
		return "You retained the hotel file. Use your independent lead to recover the archive ledger and return to extraction." + BATON_BRIEF
	return "Recover the intelligence file from the manager's office in the hotel's west wing and return to extraction. Avoid unnecessary confrontation. A security patrol may compromise the operation." + BATON_BRIEF

static func report_summary(completed: bool, report: Dictionary) -> String:
	if not completed:
		return "Not completed."
	if report.is_empty():
		return "Completed — no historical metrics available."
	var shots := int(report["shots"])
	var accuracy := "—" if shots == 0 else "%d%%" % roundi(100.0 * float(report["hits"]) / float(shots))
	var security := "Full alert" if report["alerted"] else "No full alert"
	security += " / at least one guard down" if report["guard_down"] else " / no guards down"
	return "%d s · %d damage · %d shots · %s accuracy\n%s" % [report["seconds"], report["damage"], shots, accuracy, security]

# What the mission screens call the thing being recovered, per operation.
static func item_name(operation: String) -> String:
	if OPENER.has(operation):
		return OPENER[operation]["item"]
	if Jobs.is_job(operation):
		return Jobs.offer(operation)["item"]
	if is_quiet(operation):
		return quiet_of(operation)["item"]
	match operation:
		CONTRACT:
			return "NICO FERRANT"
		NIGHT_VISIT:
			return "GO-BAG"
		ARCHIVE:
			return "LEDGER"
		RELAY:
			return "DRIVE"
		CASINO:
			return "BOOKS"
		DOCKS:
			return "MANIFEST"
		VILLA:
			return "LEDGER DRIVE"
		FEAST:
			return "DEEDS"
		EMBASSY:
			return "PAY LIST"
	return "INTEL"

static func recover_prompt(operation: String) -> String:
	if OPENER.has(operation):
		return OPENER[operation]["prompt"]
	if Jobs.is_job(operation):
		return Jobs.offer(operation)["prompt"]
	if is_quiet(operation):
		return quiet_of(operation)["prompt"]
	if operation == FEAST:
		return "[E] Take the sealed deeds"
	if operation == EMBASSY:
		return "[E] Take the pay list"
	if operation == VILLA:
		return "[E] Take the ledger drive"
	if operation == DOCKS:
		return "[E] Take the manifest"
	return "[E] Take the books" if operation == CASINO else "[E] Recover " + item_name(operation).to_lower()

static func recover_objective(operation: String) -> String:
	if OPENER.has(operation):
		return OPENER[operation]["recover"]
	if Jobs.is_job(operation):
		return Jobs.offer(operation)["recover"]
	if is_quiet(operation):
		return quiet_of(operation)["recover"]
	match operation:
		CONTRACT:
			return "OPERATION: LAST ORDERS | Eliminate Nico Ferrant"
		NIGHT_VISIT:
			return "THE NIGHT VISIT | Reach your go-bag in the kitchen corner"
		RELAY:
			return "OPERATION: NIGHT RELAY | Recover the drive"
		ARCHIVE:
			return "OPERATION: SILENT ARCHIVE | Recover the ledger"
		CASINO:
			return "OPERATION: THE COUNTING ROOM | Take the books from the safe"
		DOCKS:
			return "OPERATION: PIER NINE | Take the manifest from the harbour master's office"
		VILLA:
			return "OPERATION: SALT VILLA | Take the ledger drive from Varga's study"
		FEAST:
			return "OPERATION: SAINT'S EVE | Take the deeds from the notary's safe"
		EMBASSY:
			return "OPERATION: PERSONA NON GRATA | Take the pay list from the cipher room"
	return "OPERATION: UNEXPECTED GUEST | Recover the intel from the manager's office"

static func secured_objective(operation: String) -> String:
	if OPENER.has(operation):
		return OPENER[operation]["secured"]
	if Jobs.is_job(operation):
		return Jobs.offer(operation)["secured"]
	if is_quiet(operation):
		return quiet_of(operation)["secured"]
	match operation:
		CONTRACT:
			return "FERRANT IS DONE | Walk out the way you came"
		NIGHT_VISIT:
			return "GO-BAG SECURED | Out by the fire escape"
		RELAY:
			return "DRIVE SECURED | Return to extraction"
		ARCHIVE:
			return "LEDGER SECURED | Return to extraction"
		CASINO:
			return "BOOKS SECURED | Back out through the service door"
		DOCKS:
			return "MANIFEST SECURED | Back to the gate"
		VILLA:
			return "DRIVE SECURED | Reach the boat on the jetty"
		FEAST:
			return "DEEDS SECURED | To the car in the back lane"
		EMBASSY:
			return "LIST SECURED | To the car behind the garden"
	return "INTEL SECURED | Return to the starting area"

static func complete_objective(operation: String) -> String:
	if OPENER.has(operation):
		return OPENER[operation]["complete"]
	if Jobs.is_job(operation):
		return Jobs.offer(operation)["complete"]
	if is_quiet(operation):
		return quiet_of(operation)["complete"]
	match operation:
		CONTRACT:
			return "OPERATION COMPLETE | Ferrant has collected his last debt"
		NIGHT_VISIT:
			return "OPERATION COMPLETE | Nobody is coming for you now"
		RELAY:
			return "OPERATION COMPLETE | Relay drive recovered"
		ARCHIVE:
			return "OPERATION COMPLETE | Ledger recovered"
		CASINO:
			return "OPERATION COMPLETE | The books are yours"
		DOCKS:
			return "OPERATION COMPLETE | The manifest is yours"
		VILLA:
			return "OPERATION COMPLETE | Gone by sea with Varga's ledger"
		FEAST:
			return "OPERATION COMPLETE | The town keeps its houses"
		EMBASSY:
			return "OPERATION COMPLETE | Every name on the payroll is yours"
	return "OPERATION COMPLETE | Intel recovered and agent extracted"

static func scene_for(operation: String) -> String:
	if OPENER.has(operation):
		return OPENER[operation]["scene"]
	if Jobs.is_job(operation):
		return Jobs.offer(operation)["scene"]
	if is_quiet(operation):
		return quiet_of(operation)["scene"]
	match operation:
		NIGHT_VISIT:
			return "res://scenes/night_visit.tscn"
		HOTEL:
			return "res://scenes/hotel.tscn"
		ARCHIVE:
			return "res://scenes/archive.tscn"
		RELAY:
			return "res://scenes/relay.tscn"
		CASINO:
			return "res://scenes/casino.tscn"
		CONTRACT:
			return "res://scenes/last_orders.tscn"
		DOCKS:
			return "res://scenes/docks.tscn"
		VILLA:
			return "res://scenes/villa.tscn"
		FEAST:
			return "res://scenes/old_town.tscn"
		EMBASSY:
			return "res://scenes/embassy.tscn"
	return ""

# The map file each operation is built from.
static func map_for(operation: String) -> String:
	if OPENER.has(operation):
		return OPENER[operation]["map"]
	if Jobs.is_job(operation):
		return Jobs.offer(operation)["map"]
	if is_quiet(operation):
		return quiet_of(operation)["map"]
	match operation:
		NIGHT_VISIT:
			return "res://data/maps/night_visit.json"
		ARCHIVE:
			return "res://data/maps/archive.json"
		RELAY:
			return "res://data/maps/relay.json"
		CASINO, CONTRACT:
			return "res://data/maps/casino.json"
		DOCKS:
			return "res://data/maps/docks.json"
		VILLA:
			return "res://data/maps/villa.json"
		FEAST:
			return "res://data/maps/old_town.json"
		EMBASSY:
			return "res://data/maps/embassy.json"
	return "res://data/maps/hotel.json"
