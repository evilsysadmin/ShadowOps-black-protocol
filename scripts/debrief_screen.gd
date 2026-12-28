extends CanvasLayer
# The end of a job on one screen: how clean it was, and the way it went on the
# plan of the place, with a mark wherever somebody had eyes on the agent.

const Typography = preload("res://scripts/typography.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const FieldRecords = preload("res://scripts/field_records.gd")
const TacticalMap = preload("res://scripts/tactical_map.gd")

const SPOTTED := Color(1.0, 0.30, 0.24)
const NOTICED := Color(1.0, 0.72, 0.28)
const ROUTE := Color(0.45, 0.95, 0.88)
const DOWN := Color(0.72, 0.76, 0.80)
const EDGE := 36.0
const SIDE := 340.0

# title, rating (-1 none), score ({points, before}), stats ([label, value]), path, seen, taken, exit, bodies
# and, for a job that went wrong, failed (why).
var facts: Dictionary = {}
var plan: Dictionary = {}
var canvas: Control

func _ready() -> void:
	layer = 6
	canvas = Control.new()
	canvas.name = "DebriefCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(draw_screen)
	add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func open(level: Node, report: Dictionary) -> void:
	plan = TacticalMap.plan_of(level)
	facts = report
	show()
	canvas.queue_redraw()

static func clock(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]

# The part of the plan worth showing: where he went, not the whole county.
func shown_area() -> Rect2:
	var path: PackedVector2Array = facts.get("path", PackedVector2Array())
	if path.is_empty():
		return plan["bounds"]
	var area := Rect2(path[0], Vector2.ZERO)
	for point in path:
		area = area.expand(point)
	for mark in facts.get("seen", []):
		area = area.expand(mark["at"]).expand(mark["from"])
	area = area.expand(facts["exit"]).grow(9.0)
	return area

func text(at: Vector2, words: String, size: int, tint: Color, heading := false, width := -1.0) -> void:
	canvas.draw_string(Typography.HEADING if heading else ThemeDB.fallback_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, width, size, tint)

func draw_screen() -> void:
	var view := canvas.size
	canvas.draw_rect(Rect2(Vector2.ZERO, view), Color(0.012, 0.022, 0.030, 1.0))
	var failed := str(facts.get("failed", ""))
	text(Vector2(EDGE, 52), "MISSION COMPLETE" if failed.is_empty() else "HOW IT WENT WRONG", 32, ROUTE if failed.is_empty() else SPOTTED, true)
	text(Vector2(EDGE, 76), str(facts.get("title", "")) + ("" if failed.is_empty() else "  ·  " + failed), 16, FieldHud.MUTED)
	# On a touch screen the buttons take the foot of the screen.
	var foot := 112.0 if TouchControls.active else 76.0
	var frame := Rect2(EDGE, 94, view.x - SIDE - EDGE * 3.0, view.y - 94 - foot)
	draw_plan(frame)
	draw_side(Vector2(frame.end.x + EDGE, 94))
	if not TouchControls.active:
		text(Vector2(EDGE, view.y - 28), "[Space] %s        [R] Safehouse" % ("Continue" if failed.is_empty() else "Back"), 18, FieldHud.TEXT, true)

func draw_side(at: Vector2) -> void:
	var earned := int(facts.get("rating", -1))
	var y := at.y
	if earned >= 0:
		for tier in range(FieldRecords.NAMES.size() - 1, -1, -1):
			var lit := tier == earned
			var row := Rect2(at.x, y, SIDE, 58.0 if lit else 30.0)
			canvas.draw_rect(row, Color(0.10, 0.22, 0.22, 0.95) if lit else Color(0.05, 0.075, 0.09, 0.9))
			if lit:
				canvas.draw_rect(Rect2(row.position, Vector2(4, row.size.y)), ROUTE)
				text(Vector2(at.x + 16, y + 30), str(FieldRecords.NAMES[tier]), 28, ROUTE, true)
				text(Vector2(at.x + 16, y + 49), str(facts.get("hint", FieldRecords.HINTS[tier])), 13, FieldHud.TEXT)
				draw_score(Vector2(at.x + SIDE - 130.0, y))
			else:
				text(Vector2(at.x + 16, y + 21), str(FieldRecords.NAMES[tier]), 15, Color(0.45, 0.52, 0.56), true)
			y += row.size.y + 4.0
		y += 16.0
	for line in facts.get("stats", []):
		text(Vector2(at.x, y + 16), str(line[0]), 14, FieldHud.MUTED)
		text(Vector2(at.x + 150, y + 16), str(line[1]), 17, FieldHud.TEXT, true, SIDE - 150)
		canvas.draw_line(Vector2(at.x, y + 24), Vector2(at.x + SIDE, y + 24), Color(1, 1, 1, 0.08), 1.0)
		y += 31.0

# The number, on the right of the rating, and what there was to beat.
func draw_score(at: Vector2) -> void:
	var card: Dictionary = facts.get("score", {})
	if card.is_empty():
		return
	var points := int(card["points"])
	var before := int(card.get("before", -1))
	text(at + Vector2(0, 30), str(points), 28, FieldHud.TEXT, true, 118.0)
	var note := "POINTS" if before < 0 else ("NEW BEST" if points > before else "BEST %d" % before)
	text(at + Vector2(0, 49), note, 13, FieldHud.AMBER if before >= 0 and points > before else FieldHud.MUTED, false, 118.0)

func draw_plan(frame: Rect2) -> void:
	canvas.draw_rect(frame, Color(0.035, 0.06, 0.075, 1.0))
	var area := shown_area()
	if not area.has_area():
		return
	var scale := minf(frame.size.x / area.size.x, frame.size.y / area.size.y)
	var origin := frame.get_center() - area.get_center() * scale
	var clip := PackedVector2Array([frame.position, Vector2(frame.end.x, frame.position.y), frame.end, Vector2(frame.position.x, frame.end.y)])
	for layer_name in ["floors", "footprints"]:
		for outline in plan[layer_name]:
			var shape := PackedVector2Array()
			for point in outline:
				shape.append(origin + point * scale)
			for piece in Geometry2D.intersect_polygons(shape, clip):
				if piece.size() > 2 and not Geometry2D.triangulate_polygon(piece).is_empty():
					canvas.draw_colored_polygon(piece, TacticalMap.FLOOR if layer_name == "floors" else TacticalMap.WALL)
	var path: PackedVector2Array = facts.get("path", PackedVector2Array())
	# Dim where he began, bright where he ended.
	for i in range(path.size() - 1):
		var tint := ROUTE
		tint.a = lerpf(0.35, 1.0, float(i) / maxf(path.size() - 1, 1.0))
		canvas.draw_line(origin + path[i] * scale, origin + path[i + 1] * scale, tint, 2.5, true)
	for body in facts.get("bodies", []):
		var spot: Vector2 = origin + body * scale
		canvas.draw_line(spot - Vector2(4, 4), spot + Vector2(4, 4), DOWN, 2.0)
		canvas.draw_line(spot - Vector2(4, -4), spot + Vector2(4, -4), DOWN, 2.0)
	for mark in facts.get("seen", []):
		var spot: Vector2 = origin + mark["at"] * scale
		var eye: Vector2 = origin + mark["from"] * scale
		var tint := SPOTTED if mark["kind"] == "spotted" else NOTICED
		canvas.draw_line(eye, spot, Color(tint, 0.55), 1.0, true)
		canvas.draw_circle(eye, 3.0, tint)
		canvas.draw_arc(spot, 7.0, 0.0, TAU, 20, tint, 2.0, true)
	if not path.is_empty():
		var start := origin + path[0] * scale
		canvas.draw_circle(start, 5.0, ROUTE)
		text(start + Vector2(-24, 5), "IN", 13, ROUTE, true)
	var taken: Vector2 = facts.get("taken", Vector2.INF)
	if taken.is_finite():
		var spot := origin + taken * scale
		canvas.draw_colored_polygon(PackedVector2Array([spot + Vector2(0, -8), spot + Vector2(8, 0), spot + Vector2(0, 8), spot + Vector2(-8, 0)]), ROUTE)
		text(spot + Vector2(11, 5), "OBJECTIVE", 13, ROUTE, true)
	# Where it ended.
	if str(facts.get("failed", "")) != "" and not path.is_empty():
		var last := origin + path[path.size() - 1] * scale
		canvas.draw_line(last - Vector2(8, 8), last + Vector2(8, 8), SPOTTED, 4.0)
		canvas.draw_line(last - Vector2(8, -8), last + Vector2(8, -8), SPOTTED, 4.0)
	var way_out: Vector2 = origin + facts["exit"] * scale
	canvas.draw_rect(Rect2(way_out - Vector2(7, 7), Vector2(14, 14)), ROUTE, false, 2.0)
	text(way_out + Vector2(11, -6), "OUT", 13, ROUTE, true)
	var key := frame.position + Vector2(14, frame.size.y - 14)
	canvas.draw_arc(key + Vector2(5, -4), 5.0, 0.0, TAU, 16, SPOTTED, 2.0)
	text(key + Vector2(16, 0), "seen", 13, FieldHud.TEXT)
	canvas.draw_arc(key + Vector2(75, -4), 5.0, 0.0, TAU, 16, NOTICED, 2.0)
	text(key + Vector2(86, 0), "noticed", 13, FieldHud.TEXT)
	canvas.draw_line(key + Vector2(162, -8), key + Vector2(170, 0), DOWN, 2.0)
	canvas.draw_line(key + Vector2(162, 0), key + Vector2(170, -8), DOWN, 2.0)
	text(key + Vector2(178, 0), "man down", 13, FieldHud.TEXT)
