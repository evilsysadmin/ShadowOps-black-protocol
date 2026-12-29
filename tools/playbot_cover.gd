extends RefCounted
# How the bot fights from cover: where to get behind something, when to come up
# over it, and when to get away from it. It only says what it wants done; the
# playbot and the duel bench press the keys.

# scripts/ordnance.gd Kind.ROCKET: nobody outruns one.
const ROCKET := 1
# Down behind it between looks, and how long a look lasts.
const DOWN := 0.8
const UP := 1.6
const SEEK := 6.0

var up := false
var clock := 0.0
var health_before := -1

func decide(agent: CharacterBody3D, delta: float, rounds: int, blind := false) -> Dictionary:
	var here := agent.global_position
	for thing in agent.get_tree().get_nodes_in_group("ordnance"):
		var lands: Vector3 = thing.get("to")
		var away := (here - lands) * Vector3(1, 0, 1)
		if int(thing.get("kind")) != ROCKET and away.length() < float(thing.get("radius")) + 0.8:
			return {"flee": away.normalized() if away.length() > 0.1 else agent.global_transform.basis.z}
	if agent.get("cover_active") != true:
		return {"cover": true}
	var health := int(agent.get("health"))
	# Hit while up: get down.
	if health_before >= 0 and health < health_before and up:
		up = false
		clock = 0.0
	health_before = health
	clock += delta
	if rounds <= 0:
		up = false
		return {"reload": true}
	if clock > (UP if up else DOWN):
		up = not up
		clock = 0.0
	if blind:
		return {"fire": true}
	return {"aim": up, "fire": up and clock > 0.35}

# Where to stand so that something is between him and the man shooting:
# {spot, body}, or empty.
func find_spot(agent: CharacterBody3D, threat: Vector3) -> Dictionary:
	var space := agent.get_world_3d().direct_space_state
	var best := {}
	var nearest := SEEK
	for body: Node3D in agent.get_tree().get_nodes_in_group("low_cover"):
		var middle := body.global_position
		var gap := Vector2(middle.x - agent.global_position.x, middle.z - agent.global_position.z).length()
		var away := (middle - threat) * Vector3(1, 0, 1)
		if gap >= nearest or away.length() < 4.0:
			continue
		away = away.normalized()
		var from := Vector3(middle.x, agent.global_position.y + 0.7, middle.z)
		var query := PhysicsRayQueryParameters3D.create(from + away * 3.0, from)
		query.exclude = [agent.get_rid()]
		var hit := space.intersect_ray(query)
		if hit.get("collider") != body:
			continue
		var spot: Vector3 = hit["position"] + away * 0.55
		spot.y = agent.global_position.y
		nearest = gap
		best = {"spot": spot, "body": body}
	return best
