extends RefCounted
# How a guard's shot resolves. Fire is telegraphed, then can miss: distance,
# crouching, cover and running all spoil the aim. Game numbers only.

const TELEGRAPH := 0.45
const RUNNING_SPEED := 3.6
const NEAR := 2.0
const FAR := 6.5
# Their sidearms obey the same law as his: true out to PRECISE metres, then
# worse all the way to the man's reach, and nothing past it. REACH is what the
# best armed of them get; rank and file reach less (see guard_rank.gd).
const PRECISE := 10.0
const REACH := 30.0
const AT_REACH := 0.25

# skill: 1 for a trained crew, down to ~0.7 for a rent-a-cop (see OperationCatalog.GUARD_GRADE).
static func hit_chance(distance: float, crouched: bool, in_cover: bool, speed: float, arm_wounded := false, skill := 1.0, precise := PRECISE, reach := REACH) -> float:
	var chance := lerpf(0.92, 0.55, clampf((distance - NEAR) / (FAR - NEAR), 0.0, 1.0))
	if crouched:
		chance -= 0.12
	if in_cover:
		chance -= 0.28
	if speed > RUNNING_SPEED:
		chance -= 0.10
	if arm_wounded:
		chance -= 0.18
	return clampf(chance * skill, 0.15 * skill, 0.95) * range_factor(distance, precise, reach)

static func range_factor(distance: float, precise := PRECISE, reach := REACH) -> float:
	if distance > reach:
		return 0.0
	return lerpf(1.0, AT_REACH, clampf((distance - precise) / maxf(reach - precise, 0.1), 0.0, 1.0))

# The roll is a draw in [0, 1) supplied by the caller.
static func resolves_hit(chance: float, draw: float) -> bool:
	return draw >= 0.0 and draw < chance

# 0 when the telegraph has just begun, 1 at the shot.
static func warning_level(attack_timer: float) -> float:
	if attack_timer > TELEGRAPH:
		return 0.0
	return clampf(1.0 - attack_timer / TELEGRAPH, 0.0, 1.0)

# An alerted guard closes in between shots, then plants itself to aim.
const HOLD_DISTANCE := 3.8
const ADVANCE_SPEED := 2.4

static func advance_speed(distance: float, attack_timer: float) -> float:
	if distance <= HOLD_DISTANCE or attack_timer <= TELEGRAPH:
		return 0.0
	return ADVANCE_SPEED
