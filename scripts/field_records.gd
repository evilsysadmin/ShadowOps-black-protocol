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
	var total := int(file.get_value(operation, "side_total", 0))
	if total > 0:
		line += " · optional %d/%d" % [int(file.get_value(operation, "side", 0)), total]
	return line
