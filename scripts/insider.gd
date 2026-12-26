extends Node3D
# Somebody on the payroll who would rather be on yours. One of the staff will
# tell where the patrols are, and pass on a spare key if a guard holds one, for
# a price; a negotiator gets it out of them for nothing. Never the only way in.

const Inventory = preload("res://scripts/inventory.gd")
const Progress = preload("res://scripts/progress.gd")
const Operations = preload("res://scripts/operation_catalog.gd")
# Near enough to talk without being overheard.
const REACH := 2.2
const BASE_PRICE := 25

var player: CharacterBody3D
var mission: Node
var person: Node3D
var tag: Label3D
var placed := false
var done := false

func setup(job: Node, agent: CharacterBody3D) -> void:
	mission = job
	player = agent

# The same job has the same person on the take.
func set_out() -> void:
	placed = true
	var staff: Array = get_tree().get_nodes_in_group("civilians").filter(func(one: Node) -> bool:
		return one.get_parent() == mission.get_parent() and str(one.get("look")) != "guest")
	if staff.is_empty():
		return
	staff.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	person = staff[absi(str(mission.get("operation_id")).hash()) % staff.size()]
	tag = Label3D.new()
	tag.text = "PSST"
	tag.position.y = 2.3
	tag.font_size = 30
	tag.pixel_size = 0.003
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color(0.96, 0.78, 0.36)
	tag.outline_size = 8
	tag.visibility_range_end = 12.0
	person.add_child(tag)

func price() -> int:
	if Progress.has("negotiator"):
		return 0
	return maxi(5, roundi(BASE_PRICE * Operations.pay_scale(str(mission.get("operation_id"))) / 5.0) * 5)

# A key a guard carries and the agent does not have, or nothing.
func spare_key() -> Dictionary:
	for man in mission.call("security_roster"):
		for key: Dictionary in man.get_meta("keys", []):
			if not Inventory.has_key(str(key["id"])):
				return key
	return {}

# Still on their feet, calm, and nobody shouting about an intruder.
func open_to_it() -> bool:
	return is_instance_valid(person) and int(person.get("health")) > 0 and int(person.get("mood")) == 0 and not bool(mission.call("hunted"))

func offer(asked: bool) -> String:
	if not placed:
		set_out()
	if done or not open_to_it():
		if is_instance_valid(tag):
			tag.hide()
		return ""
	tag.show()
	var away := player.global_position - person.global_position
	if absf(away.y) > 1.5 or Vector2(away.x, away.z).length() > REACH or bool(player.call("gun_showing")):
		return ""
	var cost := price()
	var goods := "the patrols and a spare key" if not spare_key().is_empty() else "the patrols"
	if cost > 0 and mission.call("credits_to_hand") < cost:
		return "They would talk for %d cr. You do not have it." % cost
	if asked and (cost == 0 or Inventory.pay_bribe(cost)):
		deliver(true)
		return ""
	return "[E] Talk them round: %s" % goods if cost == 0 else "[E] Slip them %d cr: %s" % [cost, goods]

# What was bought: the patrols go on the map, and the key into the pocket.
func deliver(spoken: bool) -> void:
	if not placed:
		set_out()
	done = true
	if is_instance_valid(tag):
		tag.hide()
	for man in mission.call("security_roster"):
		if man.get("kind") == "patrol" and int(man.get("health")) > 0:
			man.set_meta("marked", true)
	if not spoken:
		return
	var key := spare_key()
	var got := ""
	if not key.is_empty():
		Inventory.add_key(str(key["id"]))
		got = "  AGENT / Got %s." % key["label"]
	(person.get("speech") as Label3D).text = "Not a word to anyone."
	mission.call("show_radio", "STAFF / \"That is where they walk. You never saw me.\"" + got)
	player.call("play_cue", "latch", 0.4)
