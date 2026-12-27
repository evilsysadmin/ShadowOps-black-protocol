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
