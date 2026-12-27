extends RefCounted
# How cleanly a job was done, and the best run of each operation. Kept apart
# from the campaign save: it is a score, not a story decision.

const PATH := "user://records.cfg"
const NAMES := ["LOUD", "OPERATIVE", "SHADOW", "GHOST"]
const HINTS := [
	"the full alarm went up",
	"no full alert",
	"no alert, no shots, not a scratch",
	"nobody saw, nobody fell",
]

# 3 is a perfect run. A missing report counts as the worst.
static func rating(report: Dictionary) -> int:
	if report.is_empty() or bool(report.get("alerted", true)):
		return 0
	if int(report.get("shots", 1)) > 0 or int(report.get("damage", 1)) > 0:
		return 1
	return 2 if bool(report.get("guard_down", true)) else 3

# A number to beat, out of ten thousand: quick, unseen, everyone left standing,
# nothing fired and every optional job. Being hit and the full alarm take away.
static func score(report: Dictionary, times_seen: int, par: int, side_done: int, side_total: int) -> int:
	if report.is_empty():
		return 0
	var points := 4000.0
	points += 2000.0 * clampf(2.0 - float(report.get("seconds", par * 2)) / float(maxi(1, par)), 0.0, 1.0)
	points += maxf(0.0, 1500.0 - 300.0 * times_seen)
	points += 0.0 if bool(report.get("guard_down", true)) else 1000.0
	points += 500.0 if int(report.get("shots", 1)) == 0 else 0.0
	points += 1000.0 * (1.0 if side_total == 0 else float(side_done) / float(side_total))
	points -= 5.0 * int(report.get("damage", 0))
	points -= 2000.0 if bool(report.get("alerted", true)) else 0.0
	return clampi(roundi(points / 10.0) * 10, 0, 10000)

# Keeps the highest score and the quickest way out, each on its own. Returns the
# score there was to beat, or -1 the first time.
static func keep_score(operation: String, points: int, seconds: int, path := PATH) -> int:
	var file := ConfigFile.new()
	if FileAccess.file_exists(path) and file.load(path) != OK:
		return -1
	var before := int(file.get_value(operation, "score", -1))
	file.set_value(operation, "score", maxi(points, before))
	var quickest := int(file.get_value(operation, "seconds", 0))
	file.set_value(operation, "seconds", seconds if quickest <= 0 else mini(seconds, quickest))
	file.save(path)
	return before

# Keeps the better rating and the fuller side tally, each on its own.
static func keep(operation: String, earned: int, side_done: int, side_total: int, path := PATH) -> bool:
	var file := ConfigFile.new()
	if FileAccess.file_exists(path) and file.load(path) != OK:
		return false
	file.set_value(operation, "rating", maxi(earned, int(file.get_value(operation, "rating", 0))))
	file.set_value(operation, "side", maxi(side_done, int(file.get_value(operation, "side", 0))))
	file.set_value(operation, "side_total", side_total)
	return file.save(path) == OK

static func summary(operation: String, path := PATH) -> String:
	var file := ConfigFile.new()
	if file.load(path) != OK or not file.has_section(operation):
		return ""
	var best := clampi(int(file.get_value(operation, "rating", 0)), 0, NAMES.size() - 1)
	var line := "BEST RUN · " + str(NAMES[best])
	var points := int(file.get_value(operation, "score", -1))
	var seconds := int(file.get_value(operation, "seconds", 0))
	if points >= 0:
		line += " · %d pts" % points
	if seconds > 0:
		line += " · %d:%02d" % [seconds / 60, seconds % 60]
	var total := int(file.get_value(operation, "side_total", 0))
	if total > 0:
		line += " · optional %d/%d" % [int(file.get_value(operation, "side", 0)), total]
	return line
