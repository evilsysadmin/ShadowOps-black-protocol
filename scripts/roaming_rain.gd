extends Node
# Rain for a yard too wide for one shower: the drops fall round the agent, and
# stop while the agent is under a roof ("interiors" are x0, z0, x1, z1 boxes).

var rain: CPUParticles3D
var interiors: Array[Rect2] = []
var follow: Node3D

static func attach(level: Node, shower: CPUParticles3D, boxes: Array) -> Node:
	var roaming: Node = (load("res://scripts/roaming_rain.gd") as GDScript).new()
	roaming.name = "RoamingRain"
	roaming.rain = shower
	for box in boxes:
		roaming.interiors.append(Rect2(Vector2(box[0], box[1]), Vector2(box[2] - box[0], box[3] - box[1])).abs())
	level.add_child(shower)
	# A dry night drops nothing. Switched off here, once it is in the tree: a
	# shower told anything about emitting before that complains.
	if preload("res://scripts/weather.gd").falling() <= 0.0:
		shower.emitting = false
	level.add_child(roaming)
	return roaming

func covered(x: float, z: float) -> bool:
	for box in interiors:
		if box.has_point(Vector2(x, z)):
			return true
	return false

func _process(_delta: float) -> void:
	if follow == null:
		follow = get_parent().get_node_or_null("Agent") as Node3D
	if rain == null or follow == null:
		return
	var at := follow.global_position
	rain.global_position = Vector3(at.x, 8.0, at.z)
	rain.visible = not covered(at.x, at.z)
