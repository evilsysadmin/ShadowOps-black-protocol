extends RefCounted
# How sharp the security is. It belongs to the game being played, so it travels
# with its save slot. There is the usual crew and a harder one; nothing softer.

const PATH := "user://difficulty.cfg"
# What "ruthless" does to each figure of a man's profile.
const SHARPER := {"notice": 1.3, "sight": 1.1, "aim": 1.15, "react": 0.65, "freeze": 0.5, "radio_delay": 0.6, "search": 1.3}
const HARDER_HITS := 1.25

static func ruthless() -> bool:
	var config := ConfigFile.new()
	return config.load(PATH) == OK and config.get_value("difficulty", "ruthless", false) == true

static func choose(harder: bool) -> bool:
	var config := ConfigFile.new()
	config.set_value("difficulty", "ruthless", harder)
	return config.save(PATH) == OK

static func sharpen(profile: Dictionary) -> Dictionary:
	var own := profile.duplicate()
	for stat in SHARPER:
		own[stat] = float(own[stat]) * float(SHARPER[stat])
	return own
