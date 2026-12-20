extends RefCounted
# Where a round lands on a body, and what that does. One capsule collider per
# character carries the shot; the zone comes from where on it the ray struck,
# measured in the character's own frame so facing does not matter.
# Game numbers only.

enum Zone { TORSO, HEAD, ARM, LEG }

# Heights above the feet, in metres, on the 1.8 m capsule.
const HEAD_FROM := 1.46
const LEG_TO := 0.82
# Past this sideways offset from the spine a body shot clips an arm.
const ARM_FROM := 0.20

# Fraction of the weapon's damage that a limb shot deals (never less than 1).
const LIMB_DAMAGE := 0.5

# Walking speed left with one and with two wounded legs; the second stops sprinting.
const LEG_MOBILITY := [1.0, 0.65, 0.4]
const MAX_LEG_WOUNDS := 2
# A wounded arm spoils handling: shots come slower, reloads drag, a guard aims worse.
const ARM_COOLDOWN := 1.6
const ARM_RELOAD := 1.3
const ARM_AIM_PENALTY := 0.18

# Share of the shots that land on the agent which strike each part.
const AGENT_HEAD := 0.05
const AGENT_LEGS := 0.20
const AGENT_ARMS := 0.15

static func classify(local_point: Vector3) -> int:
	if local_point.y >= HEAD_FROM:
		return Zone.HEAD
	if local_point.y < LEG_TO:
		return Zone.LEG
	if absf(local_point.x) >= ARM_FROM:
		return Zone.ARM
	return Zone.TORSO

static func label(zone: int) -> String:
	match zone:
		Zone.HEAD:
			return "HEADSHOT"
		Zone.LEG:
			return "LEG SHOT"
		Zone.ARM:
			return "ARM SHOT"
	return "TARGET HIT"

# Damage a hit to this zone deals, before the head is treated as a kill.
static func damage_for(zone: int, amount: int) -> int:
	if zone == Zone.ARM or zone == Zone.LEG:
		return maxi(1, ceili(float(amount) * LIMB_DAMAGE))
	return amount

static func leg_mobility(wounds: int) -> float:
	return LEG_MOBILITY[clampi(wounds, 0, MAX_LEG_WOUNDS)]

# Which part a guard's shot strikes, from a draw in [0, 1). A crouched agent
# presents less head and an agent in cover only shows the head and arms over it,
# so the legs are safe there.
static func agent_zone(draw: float, crouched: bool, in_cover: bool) -> int:
	var head := AGENT_HEAD * (0.4 if crouched else 1.0)
	var legs := 0.0 if in_cover else AGENT_LEGS
	if draw < head:
		return Zone.HEAD
	if draw < head + legs:
		return Zone.LEG
	if draw < head + legs + AGENT_ARMS:
		return Zone.ARM
	return Zone.TORSO

# Tests that let guards shoot for real pin the part struck, so a stray round
# cannot wound or kill the agent at random. -1 leaves it to the draw.
static var forced_agent_zone := -1

static func zone_for_shot(draw: float, crouched: bool, in_cover: bool) -> int:
	if forced_agent_zone >= 0:
		return forced_agent_zone
	return agent_zone(draw, crouched, in_cover)
