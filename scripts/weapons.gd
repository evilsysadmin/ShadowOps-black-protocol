extends RefCounted
# The sidearms an agent can carry. The first is what a freelancer can afford
# with nothing: worn, loud and slow. Better ones are bought in the armory.
# Game numbers only; radii are planar metres (see noise.gd).

const STARTER := "kyonshang_2000"
const ORDER := ["kyonshang_2000", "service_pistol", "suppressed_pistol"]
const CATALOG := {
	"kyonshang_2000": {
		"name": "Kyonshang 2000", "cost": 0, "magazine": 7, "damage": 1, "cooldown": 0.42, "reload": 1.60,
		"noise": 16.0, "flash": 1.0, "model": "res://assets/weapons/pistol_kyonshang.glb",
		"note": "Entry-tier export pistol with a taped grip. Slow and loud, but it was cheap, and it will do for now."},
	"service_pistol": {
		"name": "Service pistol", "cost": 90, "magazine": 10, "damage": 2, "cooldown": 0.26, "reload": 1.20,
		"noise": 14.0, "flash": 1.0, "model": "res://assets/weapons/pistol.glb",
		"note": "A proper duty handgun. Two hits put a guard down."},
	"suppressed_pistol": {
		"name": "Suppressed pistol", "cost": 150, "magazine": 8, "damage": 2, "cooldown": 0.34, "reload": 1.35,
		"noise": 5.0, "flash": 0.35, "model": "res://assets/weapons/pistol_suppressed.glb",
		"note": "Threaded barrel and a can. Shots barely carry past the room."},
}

static func known(id: String) -> bool:
	return CATALOG.has(id)

# Unknown ids fall back to the starter, so a bad value can never leave the agent unarmed.
static func definition(id: String) -> Dictionary:
	return CATALOG[id] if CATALOG.has(id) else CATALOG[STARTER]

static func cost(id: String) -> int:
	return int(definition(id)["cost"])

static func display_name(id: String) -> String:
	return String(definition(id)["name"])

static func stats_line(id: String) -> String:
	var weapon := definition(id)
	var hits := int(ceil(3.0 / float(weapon["damage"])))
	return "%d rounds · %d hits to drop a guard · %.2fs between shots · heard %d m" % [int(weapon["magazine"]), hits, float(weapon["cooldown"]), int(weapon["noise"])]
