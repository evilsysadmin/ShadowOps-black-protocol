extends RefCounted

# A fallen guard's uniform. Among his own side it is a pass into the places a
# stranger is challenged, until somebody who would know the face gets close
# enough to look: the more senior, the sooner.

const RECOGNISE := {"rookie": 1.5, "regular": 3.0, "veteran": 5.0, "sergeant": 6.5}
# Blood on the cloth, and a site already on edge, both make people look twice.
const STAINED := 1.8
const ALARMED := 2.0
# A man who does not quite know the face is slower to make up his mind.
const DOUBT := 0.6
# How long changing takes, during which nobody takes him for anything but odd.
const CHANGE_SECONDS := 3.0
const NAMES := {"patrol": "GUARD", "heavy": "GUARD", "police": "POLICE", "swat": "SWAT", "waiter": "WAITER"}
# A waiter's jacket is not a uniform: it only serves in the service rooms, and
# only the senior men know the staff well enough to look twice.
const STAFF_LOOK := {"rookie": 0.0, "regular": 0.0, "veteran": 1.6, "sergeant": 2.5}

# Things to hide a face with, bought at the locker. Soft pieces are worn
# together and add up: from HIDES points a witness describes the wrong man, and
# every point over that brings a veteran closer before he sees through it. A
# balaclava tells nobody who he is and everybody what he is.
const BALACLAVA := "balaclava"
const SOFT := ["glasses", "moustache", "beard", "wig"]
const WEIGHT := {"glasses": 1, "moustache": 1, "beard": 2, "wig": 2}
const HIDES := 2
const SEEN_THROUGH := {"veteran": 3.5, "sergeant": 5.0}
const SEEN_THROUGH_STEP := 0.35
# How near a man of each rank places a face that has been going round, by how
# well it is known. Each point of false face takes one off that.
const PLACED := [{}, {"sergeant": 4.0}, {"veteran": 4.0, "sergeant": 6.0}, {"regular": 4.0, "veteran": 6.0, "sergeant": 8.0}]
# How long pulling one on takes, during which anybody watching wonders.
const FACE_SECONDS := 1.5
# How near a man in a balaclava gets before an ordinary person screams.
const MASK_SEEN := 10.0

static func strength(cover: String) -> int:
	var total := 0
	for piece: String in cover.split("+", false):
		total += int(WEIGHT.get(piece, 0))
	return total

static func hides_face(cover: String) -> bool:
	return cover == BALACLAVA or strength(cover) >= HIDES

static func placed_range(rank: String, known: int, cover: String) -> float:
	if cover == BALACLAVA:
		return 0.0
	var level := clampi(known - strength(cover), 0, PLACED.size() - 1)
	return float(PLACED[level].get(rank, 0.0))

# How close a man of this rank has to be to know it for a false face.
static func seen_through_range(rank: String, cover: String) -> float:
	var points := strength(cover)
	if points == 0 or not SEEN_THROUGH.has(rank):
		return 0.0
	return float(SEEN_THROUGH[rank]) - SEEN_THROUGH_STEP * maxi(0, points - HIDES)

static func waiter() -> Dictionary:
	return {"kind": "waiter", "rank": "regular", "stained": false, "uniform": Color(0.70, 0.68, 0.62), "trousers": Color(0.05, 0.05, 0.07)}

static func is_staff(found: Dictionary) -> bool:
	return str(found.get("kind", "")) == "waiter"

static func recognise_range(rank: String, stained: bool, alarmed: bool, staff := false) -> float:
	var looks: Dictionary = STAFF_LOOK if staff else RECOGNISE
	var reach: float = looks.get(rank, looks["regular"])
	return reach * (STAINED if stained else 1.0) * (ALARMED if alarmed else 1.0)

static func title(found: Dictionary) -> String:
	return NAMES.get(str(found.get("kind", "patrol")), "SOLDIER")
