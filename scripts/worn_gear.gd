extends RefCounted

# Things a guard wears that the agent can put on: armour, boots, gloves. When
# one is picked up nobody knows how it was treated or what it is really worth;
# that is only learned by wearing it. The hidden figure is a per-item bonus
# (it can be negative) on top of what the kind of item and its condition give.

const CATALOG := {
	"soft_vest": {"slot": "vest", "name": "Soft body armour", "weight": 2.2, "base": 0.30, "effect": "stops %d%% of each hit"},
	"soft_boots": {"slot": "boots", "name": "Soft-soled boots", "weight": 0.9, "base": 0.35, "effect": "%d%% quieter on the move"},
	"shooting_gloves": {"slot": "gloves", "name": "Shooting gloves", "weight": 0.2, "base": 0.20, "effect": "reloads %d%% faster"},
}
const SLOTS := ["vest", "boots", "gloves"]
const MIN_BONUS := -0.06
const MAX_BONUS := 0.10
const VEST_WEAR := 0.02

static func known(id: String) -> bool:
	return CATALOG.has(id)

static func slot_of(id: String) -> String:
	return str(CATALOG[id]["slot"]) if CATALOG.has(id) else ""

static func display_name(id: String) -> String:
	return str(CATALOG[id]["name"]) if CATALOG.has(id) else id

static func weight(id: String) -> float:
	return float(CATALOG[id]["weight"]) if CATALOG.has(id) else 0.0

# The real effect, 0..~0.45: the kind's base scaled by condition, plus the bonus.
static func strength(id: String, condition: float, bonus: float) -> float:
	if not CATALOG.has(id):
		return 0.0
	return maxf(0.0, float(CATALOG[id]["base"]) * (0.4 + 0.6 * clampf(condition, 0.0, 1.0)) + clampf(bonus, MIN_BONUS, MAX_BONUS))

# What the agent can tell by looking, before wearing it.
static func unknown_text(id: String) -> String:
	return "%s  ·  condition and worth unknown  ·  %.1f kg" % [display_name(id), weight(id)]

# What the agent knows once it has worn it.
static func known_text(id: String, condition: float, bonus: float, state_name: String) -> String:
	return "%s  ·  %s  ·  %s  ·  %.1f kg" % [display_name(id), state_name, str(CATALOG[id]["effect"]) % roundi(strength(id, condition, bonus) * 100.0), weight(id)]

# A hidden bonus fixed by who wore it, so a replayed job is the same.
static func bonus_for(index: int, salt: int) -> float:
	var spread := fposmod(float(index * 7 + salt) * 0.7548777 + 0.31, 1.0)
	return MIN_BONUS + (MAX_BONUS - MIN_BONUS) * spread
