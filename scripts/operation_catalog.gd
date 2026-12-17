extends RefCounted

const HOTEL := "unexpected_guest"
const ARCHIVE := "silent_archive"
const RELAY := "night_relay"

static func available_operations(first_complete: bool, second_complete := false) -> Array[String]:
	var result: Array[String] = [HOTEL]
	if first_complete:
		result.append(ARCHIVE)
		if second_complete:
			result.append(RELAY)
	return result

static func title_for(operation: String) -> String:
	if operation == RELAY:
		return "NIGHT RELAY"
	return "SILENT ARCHIVE" if operation == ARCHIVE else "UNEXPECTED GUEST"

static func description_for(operation: String, intel_choice: String, relay_route := "independent") -> String:
	if operation == RELAY:
		match relay_route:
			"handler":
				return "Official access confirmed. Recover the relay drive and extract from the west entrance."
			"rook":
				return "Rook arranged a maintenance entrance. Recover the relay drive and extract from the east entrance."
		return "No sponsor support. Recover the relay drive and return to the south entrance."
	if operation == ARCHIVE:
		if intel_choice == "share":
			return "Your handler supplied access intelligence. Recover the archive ledger and return to extraction."
		return "You retained the hotel file. Use your independent lead to recover the archive ledger and return to extraction."
	return "Recover the intelligence file from the manager's office in the hotel's west wing and return to extraction. Avoid unnecessary confrontation. A security patrol may compromise the operation."

static func report_summary(completed: bool, report: Dictionary) -> String:
	if not completed:
		return "Not completed."
	if report.is_empty():
		return "Completed — no historical metrics available."
	var shots := int(report["shots"])
	var accuracy := "—" if shots == 0 else "%d%%" % roundi(100.0 * float(report["hits"]) / float(shots))
	var security := "Full alert" if report["alerted"] else "No full alert"
	security += " / at least one guard down" if report["guard_down"] else " / no guards down"
	return "%d s · %d damage · %d shots · %s accuracy\n%s" % [report["seconds"], report["damage"], shots, accuracy, security]

static func scene_for(operation: String) -> String:
	match operation:
		HOTEL:
			return "res://scenes/hotel.tscn"
		ARCHIVE:
			return "res://scenes/archive.tscn"
		RELAY:
			return "res://scenes/relay.tscn"
	return ""
