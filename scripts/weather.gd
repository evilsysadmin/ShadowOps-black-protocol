extends RefCounted
# What the sky is doing on this job, rolled every time a level is built. The
# streets stay wet either way: it has always just rained in this town.

const DRY := "dry"
const DRIZZLE := "drizzle"
const RAIN := "rain"
# How hard it comes down, 0 to 1.
const FALL := {DRY: 0.0, DRIZZLE: 0.4, RAIN: 1.0}

static var current := RAIN
# Tests and captures pin the sky.
static var pinned := ""

static func roll() -> void:
	if pinned != "":
		current = pinned
		return
	var die := randf()
	current = DRY if die < 0.45 else (DRIZZLE if die < 0.70 else RAIN)

static func falling() -> float:
	return float(FALL[current])
