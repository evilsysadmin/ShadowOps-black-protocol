extends Node
# The camera work of a tail: three photographs of the mark, each at a different
# stop of his round, from far enough off that he does not know he is in them.

const SceneGroups = preload("res://scripts/scene_groups.gd")
const FRAMES_WANTED := 3
const NEAREST := 3.0
const FARTHEST := 16.0
# Inside this, and in front of him, he sees the camera come up.
const HIS_EYE := 9.0
const HIS_CONE := 0.5

var mark: Node3D
# The stops already in the roll.
var taken: Array[int] = []

func _ready() -> void:
	name = "Surveillance"

# What E would do where the agent stands, doing it if asked.
func offer(asked: bool) -> String:
	var agent := get_parent().get_node("Agent") as CharacterBody3D
	if not is_instance_valid(mark) or int(mark.get("health")) <= 0 or taken.size() >= FRAMES_WANTED:
		return ""
	if bool(mark.get("leaving")) or int(mark.get("mood")) != 0 or not bool(mark.get("arrived")):
		return ""
	var stop: int = mark.get("stop")
	var toward := agent.global_position - mark.global_position
	var gap := Vector2(toward.x, toward.z).length()
	if taken.has(stop) or gap < NEAREST or gap > FARTHEST or not in_view(agent):
		return ""
	for guard in SceneGroups.under(get_parent(), ["field_security"]):
		if int(guard.get("health")) > 0 and bool(guard.get("watching")):
			return "Somebody is looking"
	var ahead: Vector3 = -(mark.get("body") as Node3D).global_transform.basis.z
	if gap < HIS_EYE and Vector2(ahead.x, ahead.z).normalized().dot(Vector2(toward.x, toward.z).normalized()) > HIS_CONE:
		return "He is looking your way"
	if not asked:
		return "[E] Photograph him (%d/%d)" % [taken.size(), FRAMES_WANTED]
	taken.append(stop)
	agent.call("play_cue", "latch", 0.7)
	flash()
	var mission := get_parent().get_node("Mission")
	if taken.size() >= FRAMES_WANTED:
		mission.call("mark_done", "AGENT / Three good frames. He never knew. Walk.")
	else:
		mission.call("show_radio", "AGENT / Got one. %d to go, somewhere else." % (FRAMES_WANTED - taken.size()))
	return ""

# The shutter, as seen by whoever holds the camera.
func flash() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	var white := ColorRect.new()
	white.color = Color(1.0, 1.0, 1.0, 0.6)
	white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(white)
	white.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	var fade := layer.create_tween()
	fade.tween_property(white, "color:a", 0.0, 0.3)
	fade.tween_callback(layer.queue_free)

func in_view(agent: CharacterBody3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(agent.global_position + Vector3(0, float(agent.call("eye_height")), 0), mark.global_position + Vector3(0, 1.4, 0))
	query.exclude = [agent.get_rid(), (mark as CollisionObject3D).get_rid()]
	return agent.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
