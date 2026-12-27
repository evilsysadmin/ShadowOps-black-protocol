extends RefCounted

# What the agent can get for looted kit. A freelancer with no name is paid
# badly and issued junk, so what comes off the bodies of the people he works
# against is how he gets better kit and pays his way: keep it, or sell it to a
# fence. A fence knows what a thing is worth by looking at it, except gear
# nobody has worn: he cannot vouch for that and offers half the going price.
# Game numbers only.

const Weapons = preload("res://scripts/weapons.gd")
const Worn = preload("res://scripts/worn_gear.gd")
const Hideout = preload("res://scripts/hideout.gd")

# What the fence pays for a gun in good order; a ruined one fetches a quarter.
const WEAPON_FLOOR := 0.25
const WEAPON_SPREAD := 0.50
const UNKNOWN_GEAR := 0.5
const LOT_PRICE := {"surplus_rounds": 3, "service_rounds": 6, "hollow_rounds": 8, "subsonic_rounds": 10, "match_rounds": 16}  # per ten rounds
const GEAR_PRICE := {"soft_vest": 70, "soft_boots": 35, "shooting_gloves": 30}
const ROUNDS_PRICE := 4      # per ten rounds
const LURE_PRICE := 5
const DRESSING_PRICE := 8
const TORCH_PRICE := 6

# A fence who knows your face pays more.
static func bumped(price: int) -> int:
	return roundi(float(price) * Hideout.fence_multiplier() * load("res://scripts/progress.gd").pay_factor())

static func weapon_value(id: String, condition: float) -> int:
	if not Weapons.known(id):
		return 0
	# A guard's gun is worth something even when its catalogue price is nothing.
	var base := maxf(float(Weapons.cost(id)), 20.0)
	return bumped(maxi(1, roundi(base * (WEAPON_FLOOR + WEAPON_SPREAD * clampf(condition, 0.0, 1.0)))))

# Known gear is priced on what it really does, hidden bonus included.
static func gear_value(g: Dictionary) -> int:
	var id := str(g.get("id", ""))
	if not GEAR_PRICE.has(id):
		return 0
	var price := float(GEAR_PRICE[id])
	if not bool(g.get("known", false)):
		return bumped(maxi(1, roundi(price * UNKNOWN_GEAR)))
	var base := float(Worn.CATALOG[id]["base"])
	var real := Worn.strength(id, float(g.get("condition", 0.5)), float(g.get("bonus", 0.0)))
	return bumped(maxi(1, roundi(price * real / base)))

static func supply_value(kind: String) -> int:
	match kind:
		"rounds":
			return bumped(ROUNDS_PRICE)
		"lures":
			return bumped(LURE_PRICE)
		"dressings":
			return bumped(DRESSING_PRICE)
		"torches":
			return bumped(TORCH_PRICE)
	return 0

# A fence pays by the ten; a part lot is paid in proportion, never less than 1.
static func lot_value(grade: String, count: int) -> int:
	if count <= 0 or not LOT_PRICE.has(grade):
		return 0
	return bumped(maxi(1, roundi(float(LOT_PRICE[grade]) * float(count) / 10.0)))
