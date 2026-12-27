extends CanvasLayer
# A pair of field glasses: P raises them. Whoever is held in the middle of the
# view for a moment is marked, and the tactical map shows where he is from then
# on. They come down the moment the agent does anything else.

const Darkness = preload("res://scripts/darkness.gd")
const Typography = preload("res://scripts/typography.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")

const FOV := 15.0
const REACH := 75.0
# How far off the middle of the view still counts, in degrees.
const CENTRE := 3.0
# Seconds to make a man out, in the light and in the dark.
const FIX := 0.7
const FIX_DARK := 1.8
# Faster than this he cannot hold them steady.
const STEADY := 0.6

var agent: CharacterBody3D
var up := false
var target: Node3D
var held := 0.0
var health_then := 0
var mask: TextureRect
var mark: Control

func _ready() -> void:
	agent = get_parent() as CharacterBody3D
	layer = 8
	mask = TextureRect.new()
	mask.name = "Mask"
	mask.texture = lenses()
	mask.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mask)
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark = Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.draw.connect(draw_readout)
	add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(false)

# Black all round two overlapping circles; small, and stretched to the screen.
static func lenses() -> ImageTexture:
	var image := Image.create(320, 180, false, Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			var at := Vector2(x + 0.5, y + 0.5)
			var near := minf(at.distance_to(Vector2(118, 90)), at.distance_to(Vector2(202, 90)))
			image.set_pixel(x, y, Color(0.0, 0.0, 0.0, clampf((near - 74.0) / 12.0, 0.0, 1.0)))
	return ImageTexture.create_from_image(image)

func moving() -> bool:
	return Vector2(agent.velocity.x, agent.velocity.z).length() > STEADY

func can_raise() -> bool:
	return bool(agent.get("field_mode")) and bool(agent.get("controls_enabled")) and int(agent.get("health")) > 0 \
		and not bool(agent.get("dragging")) and not bool(agent.get("aiming")) and not moving()

func toggle() -> void:
	if up:
		lower()
	elif can_raise():
		raise()

func raise() -> void:
	up = true
	target = null
	held = 0.0
	health_then = int(agent.get("health"))
	visible = true
	set_process(true)

func lower() -> void:
	up = false
	target = null
	held = 0.0
	visible = false
	set_process(false)

func _process(delta: float) -> void:
	advance(delta)

func advance(delta: float) -> void:
	if not up:
		return
	if moving() or bool(agent.get("aiming")) or int(agent.get("health")) < health_then or not bool(agent.get("controls_enabled")) or bool(agent.get("dragging")):
		lower()
		return
	var found := in_view()
	if found != target:
		target = found
		held = 0.0
	if target != null and not target.has_meta("marked"):
		held += delta / fix_time(target)
		if held >= 1.0:
			target.set_meta("marked", true)
			agent.call("play_cue", "latch", 0.7)
	mark.queue_redraw()

func fix_time(man: Node3D) -> float:
	var torch: Variant = man.get("torch")
	var lit: bool = torch != null and bool(torch.get("lit"))
	return FIX_DARK if not lit and Darkness.covers(agent.get_parent(), man.global_position) else FIX

func watched() -> Array:
	var found: Array = []
	var mission := agent.get_parent().get_node_or_null("Mission")
	if mission != null:
		found.append_array(mission.call("security_roster"))
	for dog in get_tree().get_nodes_in_group("guard_dogs"):
		if agent.get_parent().is_ancestor_of(dog):
			found.append(dog)
	return found

static func chest(man: Node3D) -> Vector3:
	return man.global_position + Vector3(0, 0.55 if man.is_in_group("guard_dogs") else 1.2, 0)

# Whoever is nearest the middle of the glass and not behind something.
func in_view() -> Node3D:
	var camera: Camera3D = agent.get("camera")
	var from := camera.global_position
	var ahead := -camera.global_basis.z
	var best: Node3D = null
	var nearest := deg_to_rad(CENTRE)
	for man: Node3D in watched():
		if not man.visible or (man.get("health") != null and int(man.get("health")) <= 0):
			continue
		var to := chest(man) - from
		if to.length() > REACH or ahead.angle_to(to) >= nearest:
			continue
		var query := PhysicsRayQueryParameters3D.create(from, chest(man))
		query.exclude = [agent.get_rid()]
		var hit := agent.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit["collider"] != man:
			continue
		best = man
		nearest = ahead.angle_to(to)
	return best

func describe(man: Node3D) -> String:
	if man.is_in_group("guard_dogs"):
		return "DOG"
	var rank := str(man.get("rank"))
	return str(man.get("kind")).to_upper() + ("" if rank.is_empty() else " · " + rank.to_upper())

func draw_readout() -> void:
	var view := mark.size
	var middle := view * 0.5
	var tint := Color(FieldHud.ACCENT, 0.75)
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		mark.draw_line(middle + way * 8.0, middle + way * 22.0, tint, 1.0)
	var line := "P to lower"
	if target != null:
		var far := (agent.get("camera") as Camera3D).global_position.distance_to(chest(target))
		line = "%s · %d m" % [describe(target), roundi(far)]
		if target.has_meta("marked"):
			mark.draw_string(Typography.HEADING, middle + Vector2(-60, 52), "MARKED", HORIZONTAL_ALIGNMENT_CENTER, 120, 16, FieldHud.AMBER)
		else:
			mark.draw_rect(Rect2(middle + Vector2(-40, 38), Vector2(80, 5)), Color(tint, 0.3))
			mark.draw_rect(Rect2(middle + Vector2(-40, 38), Vector2(80.0 * minf(held, 1.0), 5)), FieldHud.AMBER)
	mark.draw_string(Typography.HEADING, middle + Vector2(-160, -36), line, HORIZONTAL_ALIGNMENT_CENTER, 320, 15, FieldHud.TEXT)
