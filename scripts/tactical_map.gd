extends CanvasLayer

# A top-down map of the level, read from the walls and furniture the level
# actually collides with, so every map gets one without extra data. M opens it
# and freezes the operation while it is up; it shows the layout, the
# objective, the exit and the agent, and no guard but those marked through the
# binoculars.

const Typography = preload("res://scripts/typography.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const SiteIntel = preload("res://scripts/site_intel.gd")
const WALL := Color(0.24, 0.36, 0.40)
const WALL_EDGE := Color(0.42, 0.62, 0.64)
const FLOOR := Color(0.075, 0.115, 0.135)
const PUBLIC := Color(0.16, 0.45, 0.30, 0.45)
const CCTV := Color(0.95, 0.45, 0.35)
const MAP_SIZE := Vector2(780.0, 600.0)
const MARGIN := 18.0
const HEADER := 40.0
const FOOTER := 44.0

var agent: CharacterBody3D
var is_open := false
var owns_pause := false
var canvas: Control
var footprints: Array = []
var floors: Array = []
var bounds := Rect2()

func _ready() -> void:
	agent = get_parent() as CharacterBody3D
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 15
	canvas = Control.new()
	canvas.name = "MapCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(draw_map)
	add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.hide()

func mission() -> Node:
	return agent.get_parent().get_node_or_null("Mission")

# The corners, on the floor plan, of every solid that a person would walk into.
func gather_footprints() -> void:
	var plan := plan_of(agent.get_parent())
	footprints = plan["footprints"]
	floors = plan["floors"]
	bounds = plan["bounds"]

static func plan_of(level: Node) -> Dictionary:
	var solid: Array = []
	var ground: Array = []
	var low := INF
	var high := -INF
	var left := INF
	var right := -INF
	for found in level.find_children("*", "CollisionShape3D", true, false):
		var shape := found as CollisionShape3D
		if shape == null or shape.disabled or not shape.shape is BoxShape3D or shape.get_parent() is CharacterBody3D:
			continue
		var size: Vector3 = (shape.shape as BoxShape3D).size
		var centre: Vector3 = shape.global_position
		var bottom := centre.y - size.y * 0.5
		var top := centre.y + size.y * 0.5
		var corners := PackedVector2Array()
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var at: Vector3 = shape.global_transform * Vector3(corner.x * size.x * 0.5, 0.0, corner.y * size.z * 0.5)
			corners.append(Vector2(at.x, at.z))
			left = minf(left, at.x)
			right = maxf(right, at.x)
			low = minf(low, at.z)
			high = maxf(high, at.z)
		if top < 0.3 and size.x * size.z > 4.0:
			ground.append(corners)
		elif top > 0.9 and bottom < 1.6:
			solid.append(corners)
	var area := Rect2(left, low, right - left, high - low) if left < right and low < high else Rect2()
	return {"footprints": solid, "floors": ground, "bounds": area}

func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_M:
		get_viewport().set_input_as_handled()
		if is_open:
			close_map()
		else:
			open_map()
	elif is_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_map()

func can_open() -> bool:
	if is_open or get_tree().paused or not bool(agent.get("controls_enabled")) or not bool(agent.get("field_mode")):
		return false
	var mission_node := mission()
	return mission_node != null and int(mission_node.get("stage")) in [0, 1]

func open_map() -> bool:
	if not can_open():
		return false
	if footprints.is_empty():
		gather_footprints()
	is_open = true
	owns_pause = true
	get_tree().paused = true
	canvas.show()
	canvas.queue_redraw()
	return true

func close_map() -> void:
	if not is_open:
		return
	is_open = false
	canvas.hide()
	if owns_pause:
		owns_pause = false
		get_tree().paused = false

func _process(_delta: float) -> void:
	if is_open:
		canvas.queue_redraw()

func _exit_tree() -> void:
	if owns_pause:
		get_tree().paused = false

# World (x, z) to a point on the screen, north (-z) up.
func to_screen(world: Vector2, scale: float, origin: Vector2) -> Vector2:
	return origin + (world - bounds.position) * scale

func map_scale() -> float:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return 1.0
	return minf((MAP_SIZE.x - MARGIN * 2.0) / bounds.size.x, (MAP_SIZE.y - HEADER - FOOTER) / bounds.size.y)

func draw_map() -> void:
	var view := canvas.size
	canvas.draw_rect(Rect2(Vector2.ZERO, view), Color(0.012, 0.025, 0.032, 0.94))
	var frame := Rect2((view - MAP_SIZE) * 0.5 - Vector2(0, 8), MAP_SIZE)
	canvas.draw_rect(frame, Color(0.035, 0.06, 0.075, 0.96))
	canvas.draw_rect(Rect2(frame.position, Vector2(3, frame.size.y)), FieldHud.ACCENT)
	var font := ThemeDB.fallback_font
	canvas.draw_string(Typography.HEADING, frame.position + Vector2(18, 24), "SHADOWOPS / TACTICAL MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, FieldHud.ACCENT)
	var scale := map_scale()
	var plan := Vector2(bounds.size.x, bounds.size.y) * scale
	var origin := frame.position + Vector2((MAP_SIZE.x - plan.x) * 0.5, HEADER + (MAP_SIZE.y - HEADER - FOOTER - plan.y) * 0.5)
	for outline in floors:
		var shape := PackedVector2Array()
		for point in outline:
			shape.append(to_screen(point, scale, origin))
		canvas.draw_colored_polygon(shape, FLOOR)
	draw_public(scale, origin)
	for outline in footprints:
		var shape := PackedVector2Array()
		for point in outline:
			shape.append(to_screen(point, scale, origin))
		canvas.draw_colored_polygon(shape, WALL)
		shape.append(shape[0])
		canvas.draw_polyline(shape, WALL_EDGE, 1.0)
	var mission_node := mission()
	if mission_node != null:
		draw_markers(mission_node, scale, origin, font)
	draw_agent(scale, origin)
	draw_legend(frame, font)

# Where anyone may walk, washed in green, with its booths cut back out.
func draw_public(scale: float, origin: Vector2) -> void:
	var mission_node := mission()
	if mission_node == null:
		return
	var level := mission_node.get_parent()
	var shown := Rect2(bounds.position, bounds.size)
	for key in ["public_zones", "private_zones"]:
		for entry in level.get_meta(key, []):
			var area := Rect2(entry[0], entry[1], entry[2] - entry[0], entry[3] - entry[1]).intersection(shown)
			if area.has_area():
				var corner := to_screen(area.position, scale, origin)
				canvas.draw_rect(Rect2(corner, to_screen(area.end, scale, origin) - corner), PUBLIC if key == "public_zones" else FLOOR)

func flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)

# Cameras are fixtures a person can see on the walls, so the map may show where
# each one looks: the yaw range its beam sweeps, from its first to its last edge.
func cctv_sweeps() -> Array:
	var found: Array = []
	for node in get_tree().get_nodes_in_group("cctv"):
		var camera := node as Node3D
		if camera == null or not agent.get_parent().is_ancestor_of(camera):
			continue
		var reach: float = camera.get("RANGE")
		var spread: float = float(camera.get("SWEEP")) + float(camera.get("HALF_ANGLE"))
		var yaw: float = camera.get("base_yaw")
		found.append({"at": flat(camera.global_position), "low": yaw - spread, "high": yaw + spread, "reach": reach, "offline": int(camera.get("health")) <= 0})
	return found

func draw_cctv(scale: float, origin: Vector2, font: Font) -> void:
	for sweep in cctv_sweeps():
		var at := to_screen(sweep["at"], scale, origin)
		var tint := Color(CCTV.r, CCTV.g, CCTV.b, 0.35 if sweep["offline"] else 1.0)
		# A yaw of zero looks north (-z); a larger yaw turns towards -x.
		var from_angle: float = -PI * 0.5 - float(sweep["high"])
		var to_angle: float = -PI * 0.5 - float(sweep["low"])
		var radius: float = float(sweep["reach"]) * scale * 0.7
		if not sweep["offline"]:
			var fan := PackedVector2Array([at])
			for step in range(13):
				var angle := lerpf(from_angle, to_angle, float(step) / 12.0)
				fan.append(at + Vector2(cos(angle), sin(angle)) * radius)
			canvas.draw_colored_polygon(fan, Color(CCTV.r, CCTV.g, CCTV.b, 0.13))
			canvas.draw_arc(at, radius, from_angle, to_angle, 20, Color(CCTV.r, CCTV.g, CCTV.b, 0.55), 1.0)
		canvas.draw_rect(Rect2(at - Vector2(4, 4), Vector2(8, 8)), tint)
		canvas.draw_string(font, at + Vector2(7, -5), "CCTV", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)

func draw_markers(mission_node: Node, scale: float, origin: Vector2, font: Font) -> void:
	draw_cctv(scale, origin, font)
	for supply in mission_node.get("supply_entries"):
		var at := to_screen(flat(LevelMap.vec(supply)), scale, origin)
		canvas.draw_rect(Rect2(at - Vector2(5, 1.5), Vector2(10, 3)), Color(0.55, 0.9, 0.6))
		canvas.draw_rect(Rect2(at - Vector2(1.5, 5), Vector2(3, 10)), Color(0.55, 0.9, 0.6))
	# Stashes and side jobs are only on the map with a tip-off for the site.
	var informed: bool = mission_node.get("informed") == true
	var tipped := informed or SiteIntel.has(str(mission_node.get("operation_id")))
	# Who has a key on him is something only a man from here would know.
	if informed:
		for member in mission_node.call("security_roster"):
			if int(member.get("health")) > 0 and not (member.get_meta("keys", []) as Array).is_empty():
				var holder := to_screen(flat((member as Node3D).global_position), scale, origin)
				canvas.draw_circle(holder, 3.5, FieldHud.AMBER)
				canvas.draw_string(font, holder + Vector2(6, 4), "KEY", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, FieldHud.AMBER)
	if tipped:
		for stash in mission_node.get("stash_entries"):
			var cupboard := to_screen(flat(LevelMap.vec(stash)), scale, origin)
			canvas.draw_rect(Rect2(cupboard - Vector2(4, 4), Vector2(8, 8)), Color(0.62, 0.72, 0.9), false, 1.5)
		for entry in mission_node.get("side_entries"):
			var at := to_screen(flat(LevelMap.vec(entry["at"])), scale, origin)
			canvas.draw_arc(at, 4.5, 0.0, TAU, 16, Color(0.55, 0.9, 0.6), 1.5)
			canvas.draw_string(font, at + Vector2(8, 4), str(entry.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.9, 0.6, 0.85))
	for man: Node3D in marked(mission_node):
		var spot := to_screen(flat(man.global_position), scale, origin)
		var facing := flat(-man.global_basis.z).normalized()
		canvas.draw_line(spot, spot + facing * 11.0, CCTV, 2.0)
		canvas.draw_circle(spot, 4.0, CCTV)
		if man.is_in_group("guard_dogs"):
			canvas.draw_string(font, spot + Vector2(6, 4), "DOG", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CCTV)
	var exit_at := to_screen(flat(mission_node.get("exit_point")), scale, origin)
	canvas.draw_rect(Rect2(exit_at - Vector2(6, 6), Vector2(12, 12)), FieldHud.ACCENT, false, 2.0)
	canvas.draw_string(font, exit_at + Vector2(10, 4), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, FieldHud.ACCENT)
	if int(mission_node.get("stage")) == 0:
		var goal := to_screen(flat(mission_node.get("intel_point")), scale, origin)
		var diamond := PackedVector2Array([goal + Vector2(0, -9), goal + Vector2(9, 0), goal + Vector2(0, 9), goal + Vector2(-9, 0)])
		canvas.draw_colored_polygon(diamond, FieldHud.AMBER)
		canvas.draw_string(font, goal + Vector2(13, 4), "OBJECTIVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, FieldHud.AMBER)

# The living men (and dog) the agent has picked out through the glasses.
func marked(mission_node: Node) -> Array:
	var found: Array = mission_node.call("security_roster").filter(func(man: Node) -> bool:
		return man.has_meta("marked") and int(man.get("health")) > 0)
	for dog in get_tree().get_nodes_in_group("guard_dogs"):
		if mission_node.get_parent().is_ancestor_of(dog) and dog.has_meta("marked") and dog.visible:
			found.append(dog)
	return found

# A wedge for the agent, pointing the way the camera looks.
func draw_agent(scale: float, origin: Vector2) -> void:
	var at := to_screen(flat(agent.global_position), scale, origin)
	var look := Vector2(0, -1)
	var camera: Camera3D = agent.get("camera")
	if camera != null:
		var forward := -camera.global_transform.basis.z
		var flat_forward := Vector2(forward.x, forward.z)
		if flat_forward.length() > 0.01:
			look = flat_forward.normalized()
	var side := Vector2(-look.y, look.x)
	var wedge := PackedVector2Array([at + look * 11.0, at - look * 7.0 + side * 7.0, at - look * 3.0, at - look * 7.0 - side * 7.0])
	canvas.draw_colored_polygon(wedge, Color(0.95, 0.97, 0.95))
	canvas.draw_polyline(PackedVector2Array([wedge[0], wedge[1], wedge[2], wedge[3], wedge[0]]), FieldHud.ACCENT, 1.5)

func draw_legend(frame: Rect2, font: Font) -> void:
	var at := frame.position + Vector2(18, frame.size.y - 26)
	var lines := ["Green: public  ·  Arrow: you  ·  Diamond: objective  ·  Square: exit  ·  +: first aid  ·  M or ESC: close",
		"Red dot: marked through binoculars (P)  ·  Red fan: camera sweep  ·  With a tip-off: box cupboard, ring side job"]
	for i in lines.size():
		canvas.draw_string(font, at + Vector2(0, 16 * i), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, FieldHud.MUTED)
