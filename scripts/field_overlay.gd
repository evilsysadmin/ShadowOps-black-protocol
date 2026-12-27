extends Control
# What the player needs to read at a glance, drawn over the world: where the
# objective is, which guards are catching on, and from which side.

const Inventory = preload("res://scripts/inventory.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const AwarenessHud = preload("res://scripts/awareness_hud.gd")

# Mirrors of guard.gd values, read through get().
const ALERT := 2
const SEARCH := 3
const COVER := 5

const EDGE := 46.0
const MARK_HEIGHT := 2.55
const SceneGroups := preload("res://scripts/scene_groups.gd")
const ARC_RADIUS := 156.0
const OBJECTIVE_HIDDEN := Vector3.INF

var player: CharacterBody3D
var guards: Array[Node] = []
var objective := OBJECTIVE_HIDDEN
var objective_name := ""
# Keys worth pointing out: see doors.gd.
var wanted_keys: Dictionary = {}
var objective_tint := FieldHud.ACCENT
var search_spans: Dictionary = {}
var walled: Dictionary = {}
# What people are saying or wearing over their heads: {label, owner, size}.
var talkers: Array[Dictionary] = []
# Those with a wall in the way, by label.
var muffled: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

# A search behind a wall is not something the agent can see.
func _physics_process(_delta: float) -> void:
	walled.clear()
	if not is_instance_valid(player) or not player.is_inside_tree():
		return
	var camera: Camera3D = player.get("camera")
	if not is_instance_valid(camera) or not camera.is_inside_tree():
		return
	var space := player.get_world_3d().direct_space_state
	muffled.clear()
	for talker in talkers:
		var label: Variant = talker["label"]
		if not is_instance_valid(label) or not label.visible or label.text.is_empty():
			continue
		var query := PhysicsRayQueryParameters3D.create(camera.global_position, label.global_position)
		query.exclude = [player.get_rid()]
		# Somebody standing in front does not hide the words; a wall or a door does.
		if space.intersect_ray(query).get("collider") is StaticBody3D:
			muffled[label.get_instance_id()] = true
	for guard in guards:
		if is_instance_valid(guard) and mood_of(guard) == "searching":
			var head: Vector3 = (guard as Node3D).global_position + Vector3(0, 1.6, 0)
			var query := PhysicsRayQueryParameters3D.create(camera.global_position, head)
			query.exclude = [player.get_rid(), (guard as CollisionObject3D).get_rid()]
			if not space.intersect_ray(query).is_empty():
				walled[guard.get_instance_id()] = true

func _process(_delta: float) -> void:
	talkers.clear()
	for guard in guards:
		if is_instance_valid(guard):
			# The floating tag stays only for searches; the rest is drawn here.
			var label: Label3D = guard.get("status")
			if is_instance_valid(label):
				label.visible = int(guard.get("health")) > 0 and int(guard.get("state")) in [SEARCH, COVER]
				listen(label, TAG_SIZE)
			listen(guard.get("speech"), SPEECH_SIZE)
	# Bystanders talk too, and they are the ones he walks right up to.
	if is_instance_valid(player):
		for bystander in SceneGroups.under(player.get_parent(), ["civilians", "targets"]):
			listen(bystander.get("speech"), SPEECH_SIZE)
	queue_redraw()

# Words drawn in the world came out a few pixels tall, and softer still at three
# quarters resolution: the camera no longer draws them, this overlay does.
const SPEECH_SIZE := 17
const TAG_SIZE := 14
const TAG_FADE_FROM := 20.0
const TAG_FADE_TO := 32.0

func listen(label: Label3D, size_: int) -> void:
	if not is_instance_valid(label):
		return
	label.layers = 0
	talkers.append({"label": label, "size": size_})

# Where each line goes on the screen, the nearest first; a line that would sit on
# another is moved up above it.
func bubbles(camera: Camera3D) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for talker in talkers:
		var label: Variant = talker["label"]
		if not is_instance_valid(label) or not label.is_inside_tree() or not label.is_visible_in_tree() or label.text.is_empty() or muffled.has(label.get_instance_id()):
			continue
		var gap: float = camera.global_position.distance_to(label.global_position)
		if gap >= TAG_FADE_TO or camera.is_position_behind(label.global_position):
			continue
		var at: Vector2 = camera.unproject_position(label.global_position)
		if not Rect2(Vector2.ZERO, size).has_point(at):
			continue
		var tint: Color = label.modulate
		tint.a = clampf(1.0 - (gap - TAG_FADE_FROM) / (TAG_FADE_TO - TAG_FADE_FROM), 0.0, 1.0)
		found.append({"at": at, "text": label.text, "tint": tint, "size": FieldHud.sized(talker["size"]), "gap": gap})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["gap"] < b["gap"])
	var taken: Array[Rect2] = []
	var font := get_theme_default_font()
	for bubble in found:
		var extent := font.get_string_size(bubble["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, bubble["size"])
		var box := Rect2(bubble["at"] - Vector2(extent.x * 0.5 + 6.0, extent.y), extent + Vector2(12.0, 4.0))
		for other in taken:
			if box.intersects(other):
				box.position.y = other.position.y - box.size.y - 1.0
		taken.append(box)
		bubble["box"] = box
	return found

# One plate and one pass of the letters: an outline would draw every letter twice.
func draw_talk(camera: Camera3D) -> void:
	var font := get_theme_default_font()
	for bubble in bubbles(camera):
		var box: Rect2 = bubble["box"]
		var tint: Color = bubble["tint"]
		draw_rect(box, Color(0.02, 0.03, 0.04, 0.68 * tint.a))
		draw_string(font, Vector2(box.position.x + 6.0, box.position.y + font.get_ascent(bubble["size"]) + 1.0), bubble["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, bubble["size"], tint)

# The exposure meter sits along the bottom; the objective mark stays above it.
const FOOT_ROOM := 118.0

static func objective_anchor(screen: Vector2, behind: bool, area: Vector2) -> Vector2:
	var at := edge_anchor(screen, behind, area, EDGE)
	at.y = minf(at.y, area.y - FOOT_ROOM)
	return at

# Where an off-screen point's marker sits: on the border, toward the point.
static func edge_anchor(screen: Vector2, behind: bool, area: Vector2, margin: float) -> Vector2:
	var centre := area * 0.5
	var offset := screen - centre
	# A point behind the camera projects mirrored; flip it and keep it low.
	if behind:
		offset = -offset
		offset.y = absf(offset.y) + area.y
	var half := centre - Vector2(margin, margin)
	if not behind and absf(offset.x) <= half.x and absf(offset.y) <= half.y:
		return screen
	var scale_to_edge := minf(half.x / maxf(absf(offset.x), 0.001), half.y / maxf(absf(offset.y), 0.001))
	return centre + offset * scale_to_edge

# Angle of a world point around the player as seen by the camera: zero is
# straight ahead, positive is to the right.
static func bearing(view: Basis, from: Vector3, to: Vector3) -> float:
	var local := view.inverse() * (to - from)
	return atan2(local.x, -local.z)

# How worried a guard looks: "", "curious", "searching" or "alert".
static func mood_of(guard: Node) -> String:
	if int(guard.get("health")) <= 0 or guard.get("surrendered") == true:
		return ""
	var state := int(guard.get("state"))
	if state == ALERT:
		return "alert"
	if state == COVER:
		return "alert"
	if state == SEARCH:
		return "searching"
	return "curious" if float(guard.get("suspicion")) > 0.0 else ""

func _draw() -> void:
	if not is_instance_valid(player):
		return
	var camera: Camera3D = player.get("camera")
	if not is_instance_valid(camera) or not camera.is_inside_tree():
		return
	draw_talk(camera)
	if not bool(player.get("controls_enabled")):
		return
	draw_objective(camera)
	var serious := serious_guards()
	for guard in guards:
		if is_instance_valid(guard):
			draw_guard(camera, guard, serious.has(guard.get_instance_id()))
	draw_keys(camera)

# Who has the key to a door the agent could not pick, while he can be seen.
const KEY_RANGE := 30.0

func carries_wanted(guard: Node) -> bool:
	return guard.get_meta("keys", []).any(func(key): return wanted_keys.has(str(key["id"])) and not Inventory.has_key(str(key["id"])))

func draw_keys(camera: Camera3D) -> void:
	if wanted_keys.is_empty():
		return
	for guard in guards:
		if not is_instance_valid(guard) or not carries_wanted(guard):
			continue
		var head := (guard as Node3D).global_position + Vector3(0, 2.3 if int(guard.get("health")) > 0 else 0.6, 0)
		if camera.is_position_behind(head) or camera.global_position.distance_to(head) > KEY_RANGE:
			continue
		var query := PhysicsRayQueryParameters3D.create(camera.global_position, head)
		query.exclude = [player.get_rid(), (guard as CollisionObject3D).get_rid()]
		if player.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			text_at(camera.unproject_position(head) + Vector2(0, -16), "KEY", 14, FieldHud.AMBER)

# The few guards who get a full marker; a whole garrison on alert gets dots.
func serious_guards() -> Dictionary:
	var readings := []
	for guard in guards:
		if not is_instance_valid(guard) or mood_of(guard).is_empty():
			continue
		var rank: float = {"alert": 3.0, "searching": 2.0, "curious": 1.0}[mood_of(guard)]
		readings.append({"value": rank + (1.0 if bool(guard.get("watching")) else 0.0), "distance": player.global_position.distance_to((guard as Node3D).global_position), "id": guard.get_instance_id()})
	var picked := {}
	for reading in AwarenessHud.most_serious(readings):
		picked[reading["id"]] = true
	return picked

func draw_objective(camera: Camera3D) -> void:
	if not objective.is_finite():
		return
	var behind := camera.is_position_behind(objective)
	var projected := camera.unproject_position(objective + Vector3(0, 0.75, 0))
	var at := objective_anchor(projected, behind, size)
	var metres := player.global_position.distance_to(objective)
	var line := "%s  %d m" % [objective_name, roundi(metres)]
	# In view it is a diamond on the spot; out of view, an arrow for which way to turn.
	if not behind and Rect2(Vector2.ZERO, size).has_point(projected):
		diamond(at, 8.0, objective_tint, true)
	else:
		arrow(at, turn_way(bearing(camera.global_transform.basis, player.global_position, objective), behind, at - size * 0.5), objective_tint)
		if behind:
			line += "  ·  BEHIND"
	text_at(at + Vector2(0, 28), line, 13, objective_tint)

# Which way an arrow points for something out of view: toward the side to turn to
# when it is behind, straight down only when it is dead astern.
static func turn_way(angle: float, behind: bool, outward: Vector2) -> Vector2:
	if not behind:
		return outward.normalized()
	if absf(angle) > deg_to_rad(165.0):
		return Vector2.DOWN
	return Vector2.RIGHT if angle > 0.0 else Vector2.LEFT

func arrow(at: Vector2, way: Vector2, tint: Color) -> void:
	var side := way.orthogonal() * 10.0
	var points := PackedVector2Array([at + way * 13.0, at - way * 7.0 + side, at - way * 7.0 - side])
	draw_colored_polygon(points, tint)
	points.append(points[0])
	draw_polyline(points, Color(0, 0, 0, 0.8), 2.0, true)

func draw_guard(camera: Camera3D, guard: Node, full := true) -> void:
	var mood := mood_of(guard)
	if mood.is_empty():
		search_spans.erase(guard.get_instance_id())
		return
	var body := guard as Node3D
	var tint := FieldHud.CRITICAL if mood == "alert" else FieldHud.AMBER
	var suspicion := clampf(float(guard.get("suspicion")), 0.0, 1.0)
	# Somebody who has eyes on the agent is flagged around the crosshair.
	if full and bool(guard.get("watching")):
		var turn := bearing(camera.global_transform.basis, player.global_position, body.global_position) - PI * 0.5
		var spread := 0.16 + 0.30 * suspicion
		draw_arc(size * 0.5, ARC_RADIUS, turn - spread, turn + spread, 20, Color(0, 0, 0, 0.6), 9.0, true)
		draw_arc(size * 0.5, ARC_RADIUS, turn - spread, turn + spread, 20, tint, 5.0, true)
	var head := body.global_position + Vector3(0, MARK_HEIGHT, 0)
	var behind := camera.is_position_behind(head)
	var projected := camera.unproject_position(head)
	var on_screen := not behind and Rect2(Vector2.ZERO, size).has_point(projected)
	# Calm searches out of view stay out of the way.
	if mood == "searching" and walled.has(guard.get_instance_id()):
		return
	# Off screen is the edge arrows' job (awareness_hud.gd), which caps them.
	if not on_screen:
		return
	var at := projected
	if not full:
		diamond(at, 5.0, tint, true)
		return
	diamond(at, 13.0, tint, mood == "alert")
	match mood:
		"curious":
			draw_rect(Rect2(at + Vector2(-13, 17), Vector2(26, 4)), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(at + Vector2(-13, 17), Vector2(26 * suspicion, 4)), tint)
		"searching":
			# The ring runs down with the time the guard keeps looking.
			var id := guard.get_instance_id()
			var left := float(guard.get("search_remaining"))
			search_spans[id] = maxf(left, float(search_spans.get(id, 0.001)))
			var share := left / float(search_spans[id])
			draw_arc(at, 18.0, -PI * 0.5, -PI * 0.5 + TAU * share, 32, tint, 2.5, true)
	text_at(at + Vector2(0, 6), "!" if mood == "alert" else "?", 17, Color(0.06, 0.05, 0.04) if mood == "alert" else tint)

func diamond(at: Vector2, radius: float, tint: Color, filled: bool) -> void:
	var points := PackedVector2Array([at + Vector2(0, -radius), at + Vector2(radius, 0), at + Vector2(0, radius), at + Vector2(-radius, 0)])
	draw_colored_polygon(points, tint if filled else Color(0.035, 0.06, 0.075, 0.85))
	points.append(points[0])
	draw_polyline(points, tint, 2.0, true)

func text_at(at: Vector2, line: String, font_size: int, tint: Color) -> void:
	var font := ThemeDB.fallback_font
	font_size = FieldHud.sized(font_size)
	var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var origin := at - Vector2(width * 0.5, 0)
	draw_string_outline(font, origin, line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.8))
	draw_string(font, origin, line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, tint)
