extends RefCounted
# Losing yourself among people. On a level with "crowd_cover", a man walking
# quietly, empty handed, in the middle of a few calm bystanders is one more of
# them: a guard has to be close to pick him out, even if he was hunting him.

# How near they must be, how many of them, and how close a guard must come.
const RADIUS := 3.0
const NEEDED := 3
const PICKED_OUT := 4.0

static func around(level: Node, at: Vector3) -> int:
	var count := 0
	for person in level.get_tree().get_nodes_in_group("civilians"):
		if person.get_parent() != level or int(person.get("health")) <= 0 or int(person.get("mood")) != 0:
			continue
		var offset: Vector3 = (person as Node3D).global_position - at
		if Vector2(offset.x, offset.z).length() <= RADIUS:
			count += 1
	return count

static func hides(level: Node, agent: Node3D) -> bool:
	if level == null or not level.is_inside_tree() or not level.get_meta("crowd_cover", false):
		return false
	if agent.has_method("conspicuous") and bool(agent.call("conspicuous")):
		return false
	return around(level, agent.global_position) >= NEEDED
