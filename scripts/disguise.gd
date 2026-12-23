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
const NAMES := {"patrol": "GUARD", "heavy": "GUARD", "police": "POLICE", "swat": "SWAT"}

static func recognise_range(rank: String, stained: bool, alarmed: bool) -> float:
	var reach: float = RECOGNISE.get(rank, RECOGNISE["regular"])
	return reach * (STAINED if stained else 1.0) * (ALARMED if alarmed else 1.0)

static func title(found: Dictionary) -> String:
	return NAMES.get(str(found.get("kind", "patrol")), "SOLDIER")
