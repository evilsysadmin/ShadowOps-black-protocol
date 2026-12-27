extends Control
# How exposed the agent is: one bar for the worst guard's awareness, and an
# arrow at the edge of the view toward every guard who is making you out but is
# not on screen. Read-only; it never changes what guards do.

const Disguise = preload("res://scripts/disguise.gd")
const Crowd = preload("res://scripts/crowd.gd")
const Darkness = preload("res://scripts/darkness.gd")
const Guard = preload("res://scripts/guard.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")

# Edge arrows drawn at most: in a firefight a ring of fifteen says nothing.
const MAX_ARROWS := 3

var agent: CharacterBody3D
var pulse := 0.0

# Awareness of one guard, 0 (patrolling) to 1 (alert). A guard searching after an
# alert stays high: they are hunting you even though suspicion has drained. One
# who is only checking a noise or a fuse box ranks below that.
static func awareness_of(state: int, suspicion: float, health: int, hunting := true) -> float:
	if health <= 0 or state == Guard.GuardState.DOWN:
		return 0.0
	if state == Guard.GuardState.ALERT:
		return 1.0
	if state == Guard.GuardState.COVER:
		return 0.9
	if state == Guard.GuardState.SEARCH:
		return 0.75 if hunting else maxf(0.5, clampf(suspicion, 0.0, 1.0))
	return clampf(suspicion, 0.0, 1.0)

static func caption(level: float, state: int, hunting := true) -> String:
	if state == Guard.GuardState.ALERT:
		return "SPOTTED"
	if state == Guard.GuardState.COVER or (state == Guard.GuardState.SEARCH and hunting):
		return "BEING HUNTED"
	if state == Guard.GuardState.SEARCH:
		return "INVESTIGATING"
	if level > 0.0:
		return "BEING NOTICED"
	return "UNSEEN"

static func tint_for(level: float, state: int) -> Color:
	if state == Guard.GuardState.ALERT:
		return FieldHud.CRITICAL
	if level > 0.0:
		return FieldHud.AMBER
	return FieldHud.ACCENT

# What the ground you stand on allows: [line, colour].
static func standing(public: bool, blown: bool, odd: bool, shadowed := false, worn := "", doubted := false, crowded := false) -> Array:
	if blown:
		return ["COVER BLOWN", FieldHud.CRITICAL]
	var shade := "  ·  IN SHADOW" if shadowed else ""
	if crowded:
		shade += "  ·  IN THE CROWD"
	if not worn.is_empty():
		if doubted:
			return ["HE DOUBTS THAT FACE", FieldHud.AMBER]
		if odd:
			return ["DRESSED AS %s  ·  SUSPICIOUS%s" % [worn, shade], FieldHud.AMBER]
		return ["DRESSED AS %s%s" % [worn, shade], FieldHud.ACCENT]
	if not public:
		return ["RESTRICTED AREA" + shade, FieldHud.AMBER]
	if odd:
		return ["PUBLIC AREA  ·  SUSPICIOUS" + shade, FieldHud.AMBER]
	return ["PUBLIC AREA" + shade, FieldHud.ACCENT]

# Compass angle of an offset relative to where the camera looks: 0 ahead,
# positive to the right, +-PI behind.
static func bearing(camera_basis: Basis, offset: Vector3) -> float:
	var local := camera_basis.inverse() * offset
	return atan2(local.x, -local.z)

# The worst guard: level 0..1 and that guard's state.
static func worst(guards: Array) -> Dictionary:
	var level := 0.0
	var state := int(Guard.GuardState.PATROL)
	var hunting := false
	for guard in guards:
		# Hands up: he is no threat to anybody, whatever he is still staring at.
		if guard.get("surrendered") == true:
			continue
		var guard_state := int(guard.get("state"))
		var after_alert: bool = guard.get("search_from_alert") == true
		var value := awareness_of(guard_state, float(guard.get("suspicion")), int(guard.get("health")), after_alert)
		if value > level:
			level = value
			state = guard_state
			hunting = after_alert
	return {"level": level, "state": state, "hunting": hunting}

# The threats worth an arrow: most aware first, nearest breaking the tie.
static func most_serious(readings: Array, limit := MAX_ARROWS) -> Array:
	var ordered := readings.duplicate()
	ordered.sort_custom(func(a, b): return a["value"] > b["value"] if not is_equal_approx(a["value"], b["value"]) else a["distance"] < b["distance"])
	return ordered.slice(0, limit)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(delta: float) -> void:
	pulse += delta
	queue_redraw()

func watchers() -> Array:
	var result := []
	if agent == null or not is_inside_tree():
		return result
	for member in get_tree().get_nodes_in_group("field_security"):
		if member is Node3D and not member.is_queued_for_deletion() and member.get("suspicion") != null and member.get("state") != null:
			result.append(member)
	return result

func _draw() -> void:
	if agent == null or not is_instance_valid(agent):
		return
	var guards := watchers()
	var reading := worst(guards)
	var level := float(reading["level"])
	var state := int(reading["state"])
	var tint := tint_for(level, state)
	var font := ThemeDB.fallback_font
	var width := 220.0
	var base := Vector2((size.x - width) * 0.5, size.y - 58.0)
	draw_string(font, base + Vector2(0, 12), "EXPOSURE  " + caption(level, state, bool(reading["hunting"])), HORIZONTAL_ALIGNMENT_CENTER, width, FieldHud.sized(13), tint)
	if agent.has_method("in_public_zone") and agent.get("field_mode") == true:
		var blown := guards.any(func(guard): return guard.has_method("knows_him") and guard.call("knows_him") and int(guard.get("health")) > 0)
		var worn := ""
		if agent.has_method("disguised") and agent.call("disguised") and (bool(agent.call("in_public_zone")) or bool(agent.call("disguise_serves"))):
			worn = Disguise.title(agent.get("disguise"))
		var doubted := guards.any(func(guard): return guard.get("doubting") == true and int(guard.get("health")) > 0)
		var line := standing(bool(agent.call("in_public_zone")), blown, bool(agent.call("conspicuous")), Darkness.hides(agent.get_parent(), agent as Node3D), worn, doubted, Crowd.hides(agent.get_parent(), agent as Node3D))
		draw_string(font, base + Vector2(-90, -10 if TouchControls.active else -6), str(line[0]), HORIZONTAL_ALIGNMENT_CENTER, width + 180, FieldHud.sized(12), line[1])
	var track := Rect2(base + Vector2(0, 18), Vector2(width, 9 if TouchControls.active else 6))
	draw_rect(track, Color(0.035, 0.060, 0.075, 0.9))
	draw_rect(Rect2(track.position, Vector2(track.size.x * level, track.size.y)), tint)
	draw_rect(track, Color(tint.r, tint.g, tint.b, 0.55), false, 1.0)
	var camera := agent.get("camera") as Camera3D
	if camera == null:
		return
	var centre := size * 0.5
	var radius := Vector2(size.x * 0.22, size.y * 0.34)
	var offscreen := []
	for guard in guards:
		if guard.get("surrendered") == true:
			continue
		var guard_state := int(guard.get("state"))
		var value := awareness_of(guard_state, float(guard.get("suspicion")), int(guard.get("health")), guard.get("search_from_alert") == true)
		if value <= 0.0:
			continue
		var head := (guard as Node3D).global_position + Vector3(0, 1.7, 0)
		if not camera.is_position_behind(head):
			var screen := camera.unproject_position(head)
			if Rect2(Vector2(40, 40), size - Vector2(80, 80)).has_point(screen):
				continue
		offscreen.append({"value": value, "state": guard_state, "head": head, "distance": head.distance_to(agent.global_position)})
	for reading_out in most_serious(offscreen):
		var value: float = reading_out["value"]
		var guard_state: int = reading_out["state"]
		var head: Vector3 = reading_out["head"]
		var angle := bearing(camera.global_transform.basis, head - camera.global_position)
		var direction := Vector2(sin(angle), -cos(angle))
		var side := Vector2(-direction.y, direction.x)
		var position := centre + direction * radius
		var colour := tint_for(value, guard_state)
		var flicker := 0.75 + 0.25 * sin(pulse * (9.0 if guard_state == Guard.GuardState.ALERT else 5.0))
		colour.a = clampf(0.30 + value * 0.65, 0.0, 1.0) * flicker
		var scale := 0.8 + value * 0.6
		var points := PackedVector2Array([
			position + direction * 13.0 * scale,
			position - direction * 7.0 * scale + side * 9.0 * scale,
			position - direction * 2.0 * scale,
			position - direction * 7.0 * scale - side * 9.0 * scale])
		draw_colored_polygon(points, colour)
