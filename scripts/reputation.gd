extends RefCounted

# What a freelancer's name is worth. Making a war of a job follows him: clients
# hold back part of the fee from someone who brings the police, SWAT or the army
# down on their business. Quiet jobs let it cool. Saved apart from the campaign,
# so it can never corrupt it; what was held back comes off available credits.

const SAVE_PATH := "user://reputation.cfg"
const MAX_HEAT := 6
# Share of the fee held back, per point of heat, and the most a client dares.
const CUT_PER_HEAT := 0.10
const MAX_CUT := 0.5
const NAMES := ["Quiet", "Noticed", "Noticed", "Loud", "Loud", "Notorious", "Notorious"]

static var loaded := false
static var heat := 0
static var withheld := 0
# The dead he leaves behind, whether or not anybody came: a name of its own.
const MAX_BLOOD := 20
const BLOOD_PER_CLEAN_JOB := 2
const MAX_WITNESS_NOISE := 2
static var blood := 0
# How well his face is known, from the people who got away able to describe it.
# It goes with him to the next job: senior men place it where he may be.
const MAX_FACE := 3
static var face := 0

# What a client still pays for work that left bodies.
static func body_factor(kills: int, massacre: bool) -> float:
	return 0.25 if massacre else 1.0 - minf(0.15 * float(kills), 0.6)

static func brute_name(value: int) -> String:
	if value <= 0:
		return ""
	return "Heavy-handed" if value < 3 else ("Brute" if value < 8 else "Killer")

static func load_saved() -> void:
	loaded = true
	heat = 0
	withheld = 0
	blood = 0
	face = 0
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	var stored_heat: Variant = config.get_value("reputation", "heat", 0)
	var stored_withheld: Variant = config.get_value("reputation", "withheld", 0)
	if stored_heat is int:
		heat = clampi(stored_heat, 0, MAX_HEAT)
	if stored_withheld is int:
		withheld = maxi(0, stored_withheld)
	var stored_blood: Variant = config.get_value("reputation", "blood", 0)
	if stored_blood is int:
		blood = clampi(stored_blood, 0, MAX_BLOOD)
	var stored_face: Variant = config.get_value("reputation", "face", 0)
	if stored_face is int:
		face = clampi(stored_face, 0, MAX_FACE)

static func ensure() -> void:
	if not loaded:
		load_saved()

static func save() -> bool:
	var config := ConfigFile.new()
	config.set_value("reputation", "heat", heat)
	config.set_value("reputation", "withheld", withheld)
	config.set_value("reputation", "blood", blood)
	config.set_value("reputation", "face", face)
	return config.save(SAVE_PATH) == OK

static func cut_for(value: int) -> float:
	return minf(float(value) * CUT_PER_HEAT, MAX_CUT)

static func name_for(value: int) -> String:
	return NAMES[clampi(value, 0, MAX_HEAT)]

static func held_back() -> int:
	ensure()
	return withheld

# A job is over. "response" is how far the authorities got: 0 nobody came,
# 1 police, 2 SWAT, 3 the army. "fee" is what this job pays (0 on a replay or a
# failure). Returns what changed, for the debrief.
# Killing guards who carried no gun is talked about too.
const MAX_UNARMED_NOISE := 4

static func settle(response: int, dead_civilians: int, alerted: bool, fee: int, unarmed := 0, kills := 0, massacre := false, witnesses := 0, guard_witnesses := 0) -> Dictionary:
	ensure()
	var before := heat
	# A killing is talked about even when nobody came for it.
	# Each one who can describe him is one more person talking.
	var noise := response + dead_civilians * 2 + mini(unarmed + kills, MAX_UNARMED_NOISE) + mini(witnesses, MAX_WITNESS_NOISE)
	if kills + dead_civilians > 0:
		blood = mini(MAX_BLOOD, maxi(blood + kills + dead_civilians, 3 if massacre else 0))
	elif fee > 0:
		blood = maxi(0, blood - BLOOD_PER_CLEAN_JOB)
	if noise > 0:
		heat = mini(MAX_HEAT, heat + noise)
	elif not alerted and fee > 0:
		heat = maxi(0, heat - 1)
	var face_before := face
	if witnesses + guard_witnesses > 0:
		face = mini(MAX_FACE, face + mini(witnesses + guard_witnesses, MAX_WITNESS_NOISE))
	elif fee > 0:
		face = maxi(0, face - 1)
	var cut := roundi(float(fee) * (1.0 - body_factor(kills, massacre) * (1.0 - cut_for(heat))))
	withheld += cut
	save()
	return {"before": before, "after": heat, "cut": cut, "unarmed": unarmed, "kills": kills, "massacre": massacre, "witnesses": witnesses, "face_before": face_before, "face": face}

static func debrief_line(change: Dictionary) -> String:
	var after := int(change["after"])
	var cut := int(change["cut"])
	var known := int(change.get("face", 0))
	var known_before := int(change.get("face_before", 0))
	if after == 0 and int(change["before"]) == 0 and known == known_before:
		return ""
	var line := "Reputation: %s" % name_for(after)
	if int(change.get("kills", 0)) > 0:
		line += " · known as a %s" % brute_name(blood).to_lower() if brute_name(blood) != "Heavy-handed" else " · known as heavy-handed"
		line += " — you killed everyone" if bool(change.get("massacre", false)) else " — you left %d dead" % int(change["kills"])
	elif int(change.get("unarmed", 0)) > 0:
		line += " — you shot unarmed men"
	elif after > int(change["before"]):
		line += " — word of this gets around"
	elif after < int(change["before"]):
		line += " — the noise is dying down"
	if cut > 0:
		line += " · client held back %d" % cut
	var described := int(change.get("witnesses", 0))
	if described > 0:
		line += " · %d %s describe your face" % [described, "person can" if described == 1 else "people can"]
	if known > known_before:
		line += " · senior guards will know your face next time: cover it"
	elif known < known_before:
		line += " · your face is being forgotten"
	return line
