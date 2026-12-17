extends RefCounted

# Deterministic dialogue grounded only in the canonical campaign record.
static func relationship(choice: String) -> String:
	match choice:
		"share":
			return "You handed over the hotel file. I can work with that."
		"retain":
			return "You kept the hotel file. I respect initiative. I dislike surprises."
	return "We have no field history yet. Let's start with a clean operation."

static func assessment(report: Dictionary) -> String:
	if report.is_empty():
		return "The operation is on record, but the detailed field report is unavailable."
	if bool(report["alerted"]):
		if int(report["damage"]) > 0:
			return "Security went to full alert and you took damage. Discretion is not an optional accessory."
		return "Security went to full alert. At least you returned without damage."
	if int(report["shots"]) == 0 and int(report["damage"]) == 0 and not bool(report["guard_down"]):
		return "No shots, no damage, no full alert. Finally, someone who understands the job."
	if int(report["shots"]) > 0:
		return "%d shots recorded. No full alert, at least. Review your approach." % int(report["shots"])
	return "No full alert recorded. Review the field report before the next deployment."

static func deployment_message(archive: bool, choice: String) -> String:
	if not archive:
		return "HANDLER / Keep a low profile. The file is in the manager's office, west wing."
	if choice == "share":
		return "HANDLER / You're at the service access. Recover the ledger."
	return "AGENT / Independent lead confirmed. Locate the archive ledger."

static func recovered_message(archive: bool, choice: String) -> String:
	if archive and choice != "share":
		return "AGENT / Ledger secured. Time to leave."
	return "HANDLER / " + ("Ledger" if archive else "File") + " secured. Proceed to extraction."

static func negotiation_offer(choice: String) -> String:
	if choice == "share":
		return "We have a workable relationship. I want a formal agreement on how we handle future intelligence."
	return "You kept the hotel file. We need to establish terms before this becomes a rather expensive misunderstanding."

static func negotiation_reply(agreement: String) -> String:
	match agreement:
		"coordinate":
			return "Agreed. We coordinate intelligence from now on. I expect transparency."
		"autonomy":
			return "You want autonomy? Fine. But don't mistake independence for a blank cheque."
	return "No agreement recorded."

# Optional conversation, not an agreement or a reputation transaction.
const ATTITUDES := ["professional", "diplomatic", "sarcastic", "aggressive"]

static func attitude_prompt(attitude: String) -> String:
	match attitude:
		"professional":
			return "Give me your assessment of the hotel operation."
		"diplomatic":
			return "How do you think we can work better together?"
		"sarcastic":
			return "So, did I pass your charming little performance review?"
		"aggressive":
			return "Spare me the lecture. Tell me where we stand."
	return ""

static func attitude_reply(attitude: String, choice: String, report: Dictionary) -> String:
	if not ATTITUDES.has(attitude):
		return ""
	if choice not in ["share", "retain"]:
		return "We have no field history yet."
	var shared := choice == "share"
	var response := ""
	match attitude:
		"professional":
			response = "The file you shared established a working channel." if shared else "You retained the file. That complicates coordination."
		"diplomatic":
			response = "Sharing the file was a useful first step. Keep the channel open." if shared else "We can still work together, but we need clear terms on the file you retained."
		"sarcastic":
			response = "A medal? No. You did share the file, which is a promising departure from office politics." if shared else "You kept the file. Shall I send you a congratulatory invoice for the paperwork?"
		"aggressive":
			response = "You shared the file. That gives us common ground, not a licence to issue orders." if shared else "You kept the file. Don't confuse leverage with authority."
	return response + " " + assessment(report)

# Only a confirmed permanent agreement applies this one-time modifier.
static func attitude_trust(attitude: String) -> int:
	match attitude:
		"professional", "diplomatic":
			return 1
		"aggressive":
			return -1
	return 0
