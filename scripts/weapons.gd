extends RefCounted
# The weapons an agent can carry. The first is what a freelancer can afford
# with nothing: worn, loud and slow. Better ones are bought in the armory.
# Game numbers only; radii are planar metres (see noise.gd).

const Earshot = preload("res://scripts/noise.gd")
const STARTER := "kyonshang_2000"
const ORDER := ["kyonshang_2000", "harlan_22", "rossetti_38", "service_pistol", "suppressed_pistol", "compact_smg"]
const CATALOG := {
	"kyonshang_2000": {
		"range": 15.0, "precise": 5.0, "kick": 0.007, "weight": 0.5, "name": "Kyonshang P-25", "cost": 0, "magazine": 7, "damage": 1, "cooldown": 0.42, "reload": 1.60,
		"noise": 12.0, "flash": 0.7, "model": "res://assets/weapons/pistol_kyonshang.glb",
		"muzzle": Vector3(0.0, 0.0840, 0.0215), "ext_model": "res://assets/weapons/ext_kyonshang.glb",
		"condition": 0.6,
		"note": "A .25 that fits in a shirt pocket, with a taped grip. Weak and short, but it was what you could get."},
	"harlan_22": {
		"range": 18.0, "precise": 8.0, "kick": 0.004, "weight": 0.5, "name": "Harlan J-22", "cost": 30, "magazine": 8, "damage": 1, "cooldown": 0.30, "reload": 1.50,
		"noise": 10.0, "flash": 0.6, "model": "res://assets/weapons/pistol_harlan.glb",
		"muzzle": Vector3(0.0, 0.0955, 0.0215), "ext_model": "res://assets/weapons/ext_harlan.glb",
		"condition": 0.65,
		"note": "Plated .22 with plastic grips. Quick and fairly quiet; it takes three to put a man down."},
	"rossetti_38": {
		"range": 24.0, "precise": 10.0, "kick": 0.010, "weight": 0.9, "name": "Rossetti 68", "cost": 60, "magazine": 6, "damage": 2, "cooldown": 0.50, "reload": 2.60,
		"noise": 17.0, "flash": 1.4, "model": "res://assets/weapons/revolver_rossetti.glb", "no_magazine": true, "no_suppressor": true,
		"muzzle": Vector3(0.0, 0.1150, 0.0290), "ext_model": "",
		"condition": 0.75,
		"note": "Snub .38 revolver, thirty years in somebody's drawer. Two hits, a great bang and a slow reload."},
	"service_pistol": {
		"range": 30.0, "precise": 15.0, "kick": 0.006, "weight": 0.9, "name": "Orlan DP-9", "cost": 90, "magazine": 10, "damage": 2, "cooldown": 0.26, "reload": 1.20,
		"noise": 14.0, "flash": 1.0, "model": "res://assets/weapons/pistol.glb",
		"muzzle": Vector3(0.0, 0.1560, 0.0235), "ext_model": "res://assets/weapons/ext_service.glb",
		"note": "The Orlan duty pistol, a proper service handgun. Two hits put a guard down."},
	"suppressed_pistol": {
		"range": 26.0, "precise": 13.0, "kick": 0.006, "weight": 1.3, "name": "Orlan DP-9S", "cost": 150, "magazine": 8, "damage": 2, "cooldown": 0.34, "reload": 1.35,
		"noise": 5.0, "flash": 0.35, "model": "res://assets/weapons/pistol_suppressed.glb", "built_in_suppressor": true, "restricted": true,
		"muzzle": Vector3(0.0, 0.2950, 0.0235), "ext_model": "res://assets/weapons/ext_service.glb",
		"note": "The DP-9 with a threaded barrel and a can. Shots barely carry past the room. Not sold openly: Rook's channel only."},
	"compact_smg": {
		"range": 22.0, "precise": 8.0, "kick": 0.008, "weight": 2.6, "name": "Vesko PM-24", "cost": 260, "magazine": 24, "damage": 1, "cooldown": 0.10, "reload": 1.90,
		"noise": 22.0, "flash": 1.3, "auto": true, "model": "res://assets/weapons/smg_compact.glb",
		"support": Vector3(-0.024, -0.095, 0.036), "blade": 0.20,
		"muzzle": Vector3(0.0, 0.2950, 0.0280), "ext_model": "res://assets/weapons/ext_smg.glb",
		"note": "Vesko compact machine pistol with a foregrip. Hold fire to spray; very loud."},
	# Army issue. Never sold: taken off whoever brought it, with what is left in it.
	# They carry their own rounds ("magazine" is a full load) and are not reloaded.
	"field_mg": {
		"range": 40.0, "precise": 14.0, "kick": 0.005, "weight": 5.4, "name": "Dravik MG-6", "cost": 420, "magazine": 100, "damage": 2, "cooldown": 0.09, "reload": 0.0,
		"noise": 30.0, "flash": 1.8, "auto": true, "heavy": true, "model": "res://assets/weapons/mg_field.glb",
		"support": Vector3(-0.030, -0.200, 0.030), "blade": 0.34,
		"muzzle": Vector3(0.0, 0.5750, 0.0360), "ext_model": "",
		"note": "Dravik belt-fed squad gun. Hold fire and nothing stays standing; everyone for streets around hears it."},
	"marksman_rifle": {
		"range": 90.0, "precise": 70.0, "kick": 0.02, "weight": 4.2, "name": "Halde LR-1", "cost": 480, "magazine": 10, "damage": 8, "cooldown": 1.35, "reload": 0.0,
		"noise": 32.0, "flash": 1.5, "heavy": true, "scope_fov": 22.0, "pierces": true, "model": "res://assets/weapons/rifle_marksman.glb",
		"support": Vector3(-0.030, -0.190, 0.020), "blade": 0.34,
		"muzzle": Vector3(0.0, 0.6500, 0.0360), "ext_model": "",
		"note": "Halde long rifle with glass on top. One round, one man, plate or no plate. Aim to look through the scope."},
	"rocket_launcher": {
		"range": 60.0, "precise": 30.0, "kick": 0.02, "weight": 5.6, "name": "Brask RL-70", "cost": 520, "magazine": 2, "damage": 90, "cooldown": 2.2, "reload": 0.0,
		"noise": 34.0, "flash": 2.2, "heavy": true, "blast": 4.5, "model": "res://assets/weapons/launcher_rocket.glb",
		"support": Vector3(-0.030, -0.170, -0.010), "blade": 0.30,
		"muzzle": Vector3(0.0, 0.5550, 0.0650), "ext_model": "",
		"note": "Brask shoulder launcher. Whatever it hits, and whoever stands near it, you included."},
}

# Where the support hand closes on a weapon, in the held prop's frame.
const DEFAULT_SUPPORT := Vector3(-0.052, -0.012, 0.052)

static func support_grip(id: String) -> Vector3:
	return definition(id).get("support", DEFAULT_SUPPORT)

# Extra chest turn so the support hand can reach a foregrip.
static func blade(id: String) -> float:
	return float(definition(id).get("blade", 0.0))

# Restricted weapons are not sold over the counter; they need an independent supplier.
static func restricted(id: String) -> bool:
	return bool(definition(id).get("restricted", false))

static func automatic(id: String) -> bool:
	return bool(definition(id).get("auto", false))

# Army issue with its own rounds (see "magazine"), outside the sidearm's ammunition.
static func heavy(id: String) -> bool:
	return bool(definition(id).get("heavy", false))

# Rounds a heavy weapon holds when full; 0 for everything else.
static func full_load(id: String) -> int:
	return int(definition(id)["magazine"]) if heavy(id) else 0

static func known(id: String) -> bool:
	return CATALOG.has(id)

# Unknown ids fall back to the starter, so a bad value can never leave the agent unarmed.
# Issued kit is not factory fresh: the Kyonshang is a cheap, illegal import with
# a taped grip, so it starts well short of pristine. Anything else is new.
# Test flag: scripted fights assume a gun at full strength.
static var issued_worn := true

static func issued_condition(id: String) -> float:
	return float(definition(id).get("condition", 1.0)) if issued_worn else 1.0

# Nothing in hand: what is left when the sidearm has been sold or left behind and
# nothing looted has taken its place. Not in the catalogue, so it is never sold or bought.
const UNARMED := "hands"
const UNARMED_DEF := {
	"range": 0.0, "weight": 0.0, "name": "Bare hands", "cost": 0, "magazine": 0, "damage": 0, "cooldown": 0.5, "reload": 0.0,
	"noise": 2.0, "flash": 0.0, "model": "", "muzzle": Vector3.ZERO, "ext_model": "",
	"note": "Nothing to shoot with. Search someone who has something."}

static func definition(id: String) -> Dictionary:
	if id == UNARMED:
		return UNARMED_DEF
	return CATALOG[id] if CATALOG.has(id) else CATALOG[STARTER]

# Effective range in metres, as new. Shots that would land further fall short.
static func reach(id: String) -> float:
	return float(definition(id).get("range", 25.0))

# Ballistics. A round goes exactly where the sights are only up close, standing,
# and between recoils. SPREAD_AT_REACH is the error radius in metres a still
# shooter has at the gun's full range; the rest are angles in radians.
const SPREAD_AT_REACH := 0.45
const MOVING_SPREAD := 0.012
const WOUNDED_SPREAD := 0.010
const MAX_BLOOM := 0.035
# Bloom shed per second.
const SETTLE := 0.045

# How close the gun still shoots true, as new.
static func precise(id: String) -> float:
	return float(definition(id).get("precise", 10.0))

# Recoil left behind by one shot.
# Which weapon skill steadies it.
static func kind_of(id: String) -> String:
	var entry := definition(id)
	if bool(entry.get("auto", false)):
		return "automatics"
	return "longarms" if bool(entry.get("heavy", false)) else "pistols"

static func kick(id: String) -> float:
	return float(definition(id).get("kick", 0.0))

# Radius of the circle a round lands in, "distance" metres out. "scale" is the
# wear and ammunition factor that also shortens the gun's reach.
static func spread_radius(id: String, distance: float, scale: float, speed: float, crouched: bool, bloom: float, wounded := false) -> float:
	var near := precise(id) * scale
	var far := reach(id) * scale
	var falloff := clampf((distance - near) / maxf(far - near, 0.1), 0.0, 1.0)
	var unsteady := MOVING_SPREAD * clampf(speed / 2.0, 0.0, 1.0) + bloom + (WOUNDED_SPREAD if wounded else 0.0)
	return SPREAD_AT_REACH * falloff + distance * unsteady * (0.7 if crouched else 1.0)

static func weight(id: String) -> float:
	return float(definition(id).get("weight", 1.0))

static func cost(id: String) -> int:
	return int(definition(id)["cost"])

static func display_name(id: String) -> String:
	return String(definition(id)["name"])

static func stats_line(id: String) -> String:
	if id == UNARMED:
		return "Nothing to shoot with"
	var weapon := definition(id)
	if heavy(id):
		var what := "explodes, %d m across" % roundi(float(weapon["blast"]) * 2.0) if weapon.has("blast") else ("through plate" if weapon.get("pierces", false) else "full auto")
		return "%d rounds, no reload · %s · true to %d m of %d · heard %d m" % [int(weapon["magazine"]), what, int(precise(id)), int(reach(id)), Earshot.heard_at(float(weapon["noise"]))]
	var hits := int(ceil(3.0 / float(weapon["damage"])))
	var rate := "full auto" if automatic(id) else "%.2fs between shots" % float(weapon["cooldown"])
	return "%d rounds · %d hits to drop a guard · %s · true to %d m of %d · heard %d m" % [int(weapon["magazine"]), hits, rate, int(precise(id)), int(reach(id)), Earshot.heard_at(float(weapon["noise"]))]
