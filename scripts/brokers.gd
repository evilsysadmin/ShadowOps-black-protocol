extends RefCounted
# Who sells what. A freelancer with no name buys old iron from the scrap man;
# the better contacts open up as finished jobs make the agent worth knowing.

const LIST := [
	{"id": "sal", "name": "SAL / THE SCRAP MAN", "jobs": 0, "line": "Old iron, no questions, no returns.",
		"weapons": ["kyonshang_2000", "harlan_22", "rossetti_38"]},
	{"id": "vera", "name": "VERA / ARMOURER", "jobs": 2, "line": "Proper handguns, for people who keep coming back alive.",
		"weapons": ["service_pistol"]},
	# Rook also needs independent leverage (see Weapons.restricted).
	{"id": "rook", "name": "ROOK / PRIVATE CHANNEL", "jobs": 0, "line": "What is not sold openly.",
		"weapons": ["suppressed_pistol"]},
	{"id": "mote", "name": "MOTE / ARMY SURPLUS", "jobs": 4, "line": "Sells by the crate, to people with a record.",
		"weapons": ["compact_smg"]},
]

# The contact who deals in a weapon; empty for what nobody sells.
static func of(weapon_id: String) -> Dictionary:
	for broker in LIST:
		if weapon_id in broker["weapons"]:
			return broker
	return {}

# Finished jobs still needed before that contact will deal.
static func jobs_missing(weapon_id: String, jobs_done: int) -> int:
	return maxi(0, int(of(weapon_id).get("jobs", 0)) - jobs_done)
