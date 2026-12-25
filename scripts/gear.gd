extends RefCounted
# Ammunition grades and weapon accessories, bought in the armory and fitted to
# whatever the agent carries. Game numbers only, not real ballistics. Surplus
# rounds are what a freelancer starts with: cheap, and not always reliable.

const Weapons = preload("res://scripts/weapons.gd")

const DEFAULT_AMMO := "surplus_rounds"
const ORDER := ["surplus_rounds", "service_rounds", "hollow_rounds", "subsonic_rounds", "match_rounds", "suppressor", "extended_magazine"]
const SLOT_AMMO := "ammo"
const JAM_RECOVERY := 0.9
const CATALOG := {
	"surplus_rounds": {
		"name": "Surplus rounds", "slot": "ammo", "cost": 0, "jam": 0.08,
		"note": "Old ball ammunition sold by the crate. It fires, mostly."},
	"service_rounds": {
		"name": "Service rounds", "slot": "ammo", "cost": 60, "jam": 0.02,
		"note": "Clean factory ball. A jam is rare."},
	"hollow_rounds": {
		"name": "Hollow rounds", "slot": "ammo", "cost": 90, "jam": 0.04, "damage_scale": 1.5, "reach_scale": 0.8, "armor_scale": 0.5,
		"note": "Expand on impact: half again the damage, but half of it against plate, less reach, and a few jams."},
	"subsonic_rounds": {
		"name": "Subsonic rounds", "slot": "ammo", "cost": 110, "jam": 0.02, "noise_scale": 0.6, "damage_scale": 0.8, "reach_scale": 0.8, "armor_scale": 0.75,
		"note": "Slow loads that crack less: shots carry about half as far. They hit softer and fall short."},
	"match_rounds": {
		"name": "Match rounds", "slot": "ammo", "cost": 180, "jam": 0.0, "damage_scale": 1.1, "reach_scale": 1.25,
		"note": "Hand-checked lots, picked round by round. They never jam and carry further."},
	"suppressor": {
		"name": "Suppressor", "slot": "muzzle", "cost": 120, "noise_scale": 0.35, "flash_scale": 0.4, "restricted": true,
		"note": "Screws onto the muzzle. Quiet, with almost no flash. Nobody sells these openly: only Rook's channel."},
	"extended_magazine": {
		"name": "Extended magazine", "slot": "magazine", "cost": 80, "magazine_scale": 1.5, "reload_add": 0.25,
		"note": "Half again as many rounds, a little slower to reload."},
}

static func known(id: String) -> bool:
	return CATALOG.has(id)

static func definition(id: String) -> Dictionary:
	return CATALOG.get(id, CATALOG[DEFAULT_AMMO])

static func cost(id: String) -> int:
	return int(definition(id)["cost"])

static func display_name(id: String) -> String:
	return str(definition(id)["name"])

# "Subsonic", for a line that has room for one word.
static func short_name(id: String) -> String:
	return display_name(id).replace(" rounds", "")

# What one round of this grade does to a shot, beside the weapon's own numbers.
static func damage_scale(id: String) -> float:
	return float(definition(id).get("damage_scale", 1.0))

static func reach_scale(id: String) -> float:
	return float(definition(id).get("reach_scale", 1.0))

# Share of the damage that survives a torso hit on someone in plate.
static func armor_scale(id: String) -> float:
	return float(definition(id).get("armor_scale", 1.0))

static func noise_scale(id: String) -> float:
	return float(definition(id).get("noise_scale", 1.0))

# Restricted gear is not sold over the counter; it needs an independent supplier.
static func restricted(id: String) -> bool:
	return bool(definition(id).get("restricted", false))

static func slot(id: String) -> String:
	return str(definition(id)["slot"])

static func is_ammo(id: String) -> bool:
	return known(id) and slot(id) == SLOT_AMMO

# An accessory only fits a weapon that can take it.
static func compatible(weapon_id: String, id: String) -> bool:
	if not known(id):
		return false
	var weapon := Weapons.definition(weapon_id)
	# A revolver takes neither a can nor a longer magazine.
	if id == "suppressor" and (bool(weapon.get("built_in_suppressor", false)) or bool(weapon.get("no_suppressor", false))):
		return false
	if id == "extended_magazine" and bool(weapon.get("no_magazine", false)):
		return false
	return true

# What a weapon is like with the given gear fitted. Incompatible gear is ignored.
static func effective(weapon_id: String, fitted: Array) -> Dictionary:
	var weapon := Weapons.definition(weapon_id)
	var ammo := DEFAULT_AMMO
	var noise_scale := 1.0
	var flash_scale := 1.0
	var magazine_scale := 1.0
	var reload_add := 0.0
	var suppressor := false
	var extended := false
	var seen_slots: Array[String] = []
	var accessories: Array[String] = []
	for id in fitted:
		if id is String and known(id) and compatible(weapon_id, id) and not seen_slots.has(slot(id)):
			seen_slots.append(slot(id))
			if is_ammo(id):
				ammo = id
			else:
				accessories.append(id)
	for id in [ammo] + accessories:
		var def := definition(id)
		noise_scale *= float(def.get("noise_scale", 1.0))
		flash_scale *= float(def.get("flash_scale", 1.0))
		magazine_scale *= float(def.get("magazine_scale", 1.0))
		reload_add += float(def.get("reload_add", 0.0))
		suppressor = suppressor or id == "suppressor"
		extended = extended or id == "extended_magazine"
	return {
		"ammo": ammo,
		"magazine": int(round(float(weapon["magazine"]) * magazine_scale)),
		"reload": float(weapon["reload"]) + reload_add,
		"noise": maxf(2.0, float(weapon["noise"]) * noise_scale),
		"flash": float(weapon["flash"]) * flash_scale,
		"jam": float(definition(ammo)["jam"]),
		"suppressor": suppressor,
		"extended": extended,
	}

# A jam is decided by a draw in [0, 1) supplied by the caller.
static func jams(chance: float, draw: float) -> bool:
	return chance > 0.0 and draw >= 0.0 and draw < chance

static func stats_line(id: String) -> String:
	var def := definition(id)
	var parts: Array[String] = []
	if def.has("jam"):
		parts.append("never jams" if float(def["jam"]) <= 0.0 else "jams %d%% of shots" % int(round(float(def["jam"]) * 100.0)))
	if def.has("damage_scale"):
		parts.append("%d%% damage" % int(round(float(def["damage_scale"]) * 100.0)))
	if def.has("reach_scale"):
		parts.append("%d%% reach" % int(round(float(def["reach_scale"]) * 100.0)))
	if def.has("armor_scale"):
		parts.append("%d%% vs plate" % int(round(float(def["armor_scale"]) * 100.0)))
	if def.has("noise_scale"):
		parts.append("%d%% of the noise" % int(round(float(def["noise_scale"]) * 100.0)))
	if def.has("flash_scale"):
		parts.append("%d%% of the flash" % int(round(float(def["flash_scale"]) * 100.0)))
	if def.has("magazine_scale"):
		parts.append("+%d%% rounds" % int(round((float(def["magazine_scale"]) - 1.0) * 100.0)))
	if def.has("reload_add"):
		parts.append("+%.2fs reload" % float(def["reload_add"]))
	return " · ".join(parts)

# A short tag for the HUD, e.g. "MATCH · CAN · EXT MAG".
static func tag(loadout: Dictionary) -> String:
	var parts: Array[String] = [display_name(str(loadout["ammo"])).replace(" rounds", "").to_upper()]
	if bool(loadout["suppressor"]):
		parts.append("CAN")
	if bool(loadout["extended"]):
		parts.append("EXT MAG")
	return " · ".join(parts)
