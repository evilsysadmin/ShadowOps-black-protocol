extends RefCounted
# Seniority of a guard: how quickly they notice, how steady they stay under fire
# and what they do about it. Game numbers only. A level may name a rank for a
# guard ("rank" in the map); otherwise it follows from the job's guard grade.

const ORDER := ["rookie", "regular", "veteran", "sergeant"]

# notice: suspicion build-up. sight: viewing range while unaware.
# aim: multiplies the shot skill. precise: metres the shot holds true. reach: metres past which it cannot hit. pace: walking speed. react: delay before the first shot after alert.
# freeze: seconds frozen before ducking into cover. hold/radio_delay/peeks: cover routine.
# interval: seconds between shots standing his ground. burst: shots per peek. bounds: moves up cover to cover. advances: presses in with no cover.
# approach: goes to look at unseen gunfire after the hold. search: how long a hunt lasts.
# flanks: after the first move, shifts to cover on the other side of the threat.
# rally: shouts orders that bring squadmates onto the same threat.
# blind: wild shots over the cover at where the agent was last, per hold (rookies panic, veterans suppress).
const RANKS := {
	"rookie": {"tag": "ROOKIE", "notice": 0.8, "sight": 0.9, "aim": 0.85, "precise": 8.0, "reach": 18.0, "pace": 1.0, "interval": 0.9, "react": 1.0, "freeze": 0.3,
		"hold": 2.2, "radio_delay": 0.3, "peeks": 3, "burst": 2, "cover_range": 5.0, "bounds": false,
		"advances": false, "flanks": false, "approach": false, "search": 0.7, "rally": false, "blind": 1},
	"regular": {"tag": "", "notice": 1.0, "sight": 1.0, "aim": 1.0, "precise": 10.0, "reach": 22.0, "pace": 1.0, "interval": 0.9, "react": 0.7, "freeze": 0.12,
		"hold": 1.9, "radio_delay": 0.8, "peeks": 3, "burst": 2, "cover_range": 6.0, "bounds": false,
		"advances": false, "flanks": false, "approach": true, "search": 1.0, "rally": false, "blind": 0},
	"veteran": {"tag": "VET", "notice": 1.15, "sight": 1.08, "aim": 1.05, "precise": 12.0, "reach": 28.0, "pace": 1.0, "interval": 1.0, "react": 0.5, "freeze": 0.05,
		"hold": 1.8, "radio_delay": 0.6, "peeks": 3, "burst": 2, "cover_range": 7.0, "bounds": true,
		"advances": true, "flanks": true, "approach": true, "search": 1.3, "rally": false, "blind": 2},
	"sergeant": {"tag": "SGT", "notice": 1.15, "sight": 1.08, "aim": 1.05, "precise": 12.0, "reach": 28.0, "pace": 1.0, "interval": 1.0, "react": 0.45, "freeze": 0.0,
		"hold": 1.6, "radio_delay": 0.4, "peeks": 3, "burst": 2, "cover_range": 7.0, "bounds": true,
		"advances": true, "flanks": true, "approach": true, "search": 1.3, "rally": true, "blind": 3},
}

static func profile(rank: String) -> Dictionary:
	return RANKS.get(rank, RANKS["regular"])

# How far each man strays either way from the figures of his rank. Narrow enough
# on aim that the best rookie still shoots worse than the worst veteran.
const SPREAD := {"notice": 0.15, "sight": 0.08, "aim": 0.10, "precise": 0.20, "pace": 0.07, "react": 0.20,
	"freeze": 0.30, "hold": 0.20, "radio_delay": 0.25, "search": 0.15, "cover_range": 0.10}

# One man's own figures. No two guards of a rank are quite the same.
static func individual(rank: String, dice: RandomNumberGenerator) -> Dictionary:
	var own: Dictionary = profile(rank).duplicate()
	for stat in SPREAD:
		own[stat] = float(own[stat]) * dice.randf_range(1.0 - float(SPREAD[stat]), 1.0 + float(SPREAD[stat]))
	return own

# Heavies and anyone called "Lead" or "Captain" run the others. Everyone else is
# drawn from the grade: cheap jobs hire rookies, a professional crew is veterans.
# A level can still pick a rank by hand. Under flat pay (tests) nobody gets one.
static func rank_for(guard_name: String, grade: float, kind: String, explicit := "", flat := false) -> String:
	if RANKS.has(explicit):
		return explicit
	if flat:
		return "regular"
	var lowered := guard_name.to_lower()
	if kind == "heavy" or lowered.contains("lead") or lowered.contains("captain") or lowered.contains("sergeant"):
		return "sergeant"
	# Golden-ratio spread, so names that differ by a digit still land far apart.
	var roll := fposmod(float(absi(guard_name.hash())) * 0.6180339887, 1.0)
	var rookie := 0.75 * pow(1.0 - clampf(grade, 0.0, 1.0), 1.5)
	var veteran := 0.7 * pow(clampf(grade, 0.0, 1.0), 1.5)
	if roll < rookie:
		return "rookie"
	if roll >= 1.0 - veteran:
		return "veteran"
	return "regular"

static func tag(rank: String) -> String:
	return String(profile(rank)["tag"])
