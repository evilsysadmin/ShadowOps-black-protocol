extends Control
# A small silhouette drawn in code, so a row can be read at a glance without
# art assets: weapon outlines, armour, boots, gloves, rounds, noisemaker,
# dressing, key. Everything is drawn in a 56 x 40 box and scaled to the control.

const SIZE := Vector2(56, 40)
const GRADE_TINT := {
	"surplus_rounds": Color(0.62, 0.62, 0.56),
	"service_rounds": Color(0.92, 0.94, 0.90),
	"hollow_rounds": Color(0.95, 0.50, 0.38),
	"subsonic_rounds": Color(0.45, 0.70, 1.00),
	"match_rounds": Color(1.00, 0.82, 0.35),
}

var kind := "unknown"
var tint := Color(0.86, 0.92, 0.91)
var count := 1
var dim := false
var turned := false   # a quarter turn, for things stood on end in the pack

static func make(icon_kind: String, icon_tint: Color, stack := 1) -> Control:
	var icon: Control = (load("res://scripts/item_icon.gd") as GDScript).new()
	icon.set("kind", icon_kind)
	icon.set("tint", icon_tint)
	icon.set("count", stack)
	return icon

# Which silhouette a weapon id gets.
static func kind_for_weapon(id: String) -> String:
	match id:
		"compact_smg", "field_mg", "marksman_rifle", "rocket_launcher":
			return "smg"
		"suppressed_pistol":
			return "pistol_can"
	return "pistol"

static func grade_tint(grade: String) -> Color:
	return GRADE_TINT.get(grade, Color(0.8, 0.8, 0.8))

func _init() -> void:
	custom_minimum_size = Vector2(58, 42)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	if turned:
		var spin := minf(size.x / SIZE.y, size.y / SIZE.x)
		draw_set_transform_matrix(Transform2D().translated(size * 0.5) * Transform2D(PI * 0.5, Vector2(spin, spin), 0.0, Vector2.ZERO) * Transform2D().translated(-SIZE * 0.5))
	else:
		var fit := minf(size.x / SIZE.x, size.y / SIZE.y)
		draw_set_transform(Vector2((size.x - SIZE.x * fit) * 0.5, (size.y - SIZE.y * fit) * 0.5), 0.0, Vector2(fit, fit))
	var c := tint if not dim else tint.darkened(0.45)
	var edge := c.darkened(0.45)
	match kind:
		"pistol", "pistol_can":
			_pistol(c, edge, kind == "pistol_can")
		"smg":
			_smg(c, edge)
		"vest":
			_vest(c, edge)
		"boots":
			_boots(c, edge)
		"gloves":
			_gloves(c, edge)
		"mag":
			_mag(c, edge)
		"rounds":
			_rounds(c, edge)
		"lure":
			_lure(c, edge)
		"dressing":
			_dressing(c, edge)
		"torch":
			_torch(c, edge)
		"key":
			_key(c, edge)
		_:
			_unknown(c)

func _poly(points: Array, fill: Color, edge: Color) -> void:
	var pts := PackedVector2Array(points)
	draw_colored_polygon(pts, fill)
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	draw_polyline(closed, edge, 1.5, true)

func _pistol(c: Color, edge: Color, can: bool) -> void:
	var barrel_end := 50.0
	if can:
		draw_rect(Rect2(42, 11, 12, 7), c.darkened(0.25))
		draw_rect(Rect2(42, 11, 12, 7), edge, false, 1.5)
		barrel_end = 42.0
	# slide, frame, grip, trigger guard
	_poly([Vector2(6, 10), Vector2(barrel_end, 10), Vector2(barrel_end, 19), Vector2(6, 19)], c, edge)
	_poly([Vector2(8, 19), Vector2(30, 19), Vector2(29, 24), Vector2(24, 24), Vector2(22, 28), Vector2(8, 28)], c.darkened(0.15), edge)
	_poly([Vector2(8, 19), Vector2(19, 19), Vector2(22, 36), Vector2(11, 36)], c.darkened(0.30), edge)
	draw_rect(Rect2(12, 12, 14, 2), edge)
	draw_circle(Vector2(31, 23), 0.1, edge)

func _smg(c: Color, edge: Color) -> void:
	_poly([Vector2(2, 12), Vector2(10, 12), Vector2(10, 22), Vector2(2, 20)], c.darkened(0.3), edge)
	_poly([Vector2(10, 10), Vector2(46, 10), Vector2(46, 20), Vector2(10, 22)], c, edge)
	draw_rect(Rect2(46, 13, 9, 4), c.darkened(0.2))
	draw_rect(Rect2(46, 13, 9, 4), edge, false, 1.5)
	_poly([Vector2(20, 22), Vector2(28, 22), Vector2(29, 38), Vector2(21, 38)], c.darkened(0.25), edge)
	_poly([Vector2(32, 20), Vector2(36, 20), Vector2(36, 28), Vector2(32, 28)], c.darkened(0.3), edge)
	_poly([Vector2(11, 22), Vector2(17, 22), Vector2(15, 33), Vector2(10, 33)], c.darkened(0.3), edge)
	draw_rect(Rect2(14, 7, 20, 3), edge)

func _vest(c: Color, edge: Color) -> void:
	_poly([Vector2(14, 5), Vector2(23, 5), Vector2(28, 12), Vector2(33, 5), Vector2(42, 5), Vector2(48, 12), Vector2(44, 17), Vector2(44, 36), Vector2(12, 36), Vector2(12, 17), Vector2(8, 12)], c, edge)
	draw_line(Vector2(28, 12), Vector2(28, 36), edge, 1.5)
	for y in [22.0, 29.0]:
		draw_line(Vector2(15, y), Vector2(41, y), edge, 1.2)

func _boots(c: Color, edge: Color) -> void:
	_poly([Vector2(16, 4), Vector2(30, 4), Vector2(31, 22), Vector2(50, 26), Vector2(51, 36), Vector2(14, 36)], c, edge)
	draw_rect(Rect2(14, 33, 37, 3), edge)
	draw_line(Vector2(17, 11), Vector2(30, 11), edge, 1.2)

func _gloves(c: Color, edge: Color) -> void:
	_poly([Vector2(16, 36), Vector2(14, 20), Vector2(18, 20), Vector2(18, 8), Vector2(23, 8), Vector2(23, 18), Vector2(25, 4), Vector2(30, 4), Vector2(30, 18), Vector2(33, 6), Vector2(38, 6), Vector2(37, 20), Vector2(41, 12), Vector2(45, 14), Vector2(41, 28), Vector2(40, 36)], c, edge)
	draw_line(Vector2(16, 31), Vector2(40, 31), edge, 1.5)

func _cartridge(x: float, c: Color, edge: Color) -> void:
	draw_rect(Rect2(x, 15, 8, 20), c.darkened(0.2))
	draw_rect(Rect2(x, 15, 8, 20), edge, false, 1.2)
	_poly([Vector2(x, 15), Vector2(x + 1.5, 6), Vector2(x + 6.5, 6), Vector2(x + 8, 15)], c, edge)
	draw_line(Vector2(x, 31), Vector2(x + 8, 31), edge, 1.2)

func _rounds(c: Color, edge: Color) -> void:
	var n := clampi(count, 1, 3)
	var start := 28.0 - (float(n) * 11.0 - 3.0) * 0.5
	for i in range(n):
		_cartridge(start + float(i) * 11.0, c, edge)

func _mag(c: Color, edge: Color) -> void:
	_poly([Vector2(18, 4), Vector2(38, 4), Vector2(40, 36), Vector2(16, 36)], c.darkened(0.3), edge)
	for i in range(4):
		draw_rect(Rect2(22, 8 + i * 6, 12, 3), c)
	draw_rect(Rect2(16, 33, 24, 3), edge)

func _lure(c: Color, edge: Color) -> void:
	_poly([Vector2(8, 15), Vector2(20, 15), Vector2(30, 7), Vector2(30, 33), Vector2(20, 25), Vector2(8, 25)], c, edge)
	for r in [7.0, 12.0]:
		draw_arc(Vector2(32, 20), r, -0.9, 0.9, 10, c, 1.8, true)
	draw_arc(Vector2(32, 20), 17.0, -0.9, 0.9, 10, c.darkened(0.35), 1.8, true)

func _dressing(c: Color, edge: Color) -> void:
	_poly([Vector2(8, 12), Vector2(48, 12), Vector2(48, 30), Vector2(8, 30)], c, edge)
	var red := Color(0.90, 0.28, 0.24) if not dim else Color(0.5, 0.2, 0.18)
	draw_rect(Rect2(24, 15, 8, 12), red)
	draw_rect(Rect2(20, 19, 16, 4), red)
	draw_line(Vector2(8, 16), Vector2(48, 16), edge, 1.0)

func _torch(c: Color, edge: Color) -> void:
	_poly([Vector2(6, 16), Vector2(30, 16), Vector2(38, 10), Vector2(42, 10), Vector2(42, 30), Vector2(38, 30), Vector2(30, 24), Vector2(6, 24)], c.darkened(0.25), edge)
	draw_rect(Rect2(14, 17, 3, 6), c)
	for end in [Vector2(52, 8), Vector2(54, 20), Vector2(52, 32)]:
		draw_line(Vector2(45, 20).lerp(end, 0.2), end, c, 1.8, true)

func _key(c: Color, edge: Color) -> void:
	draw_arc(Vector2(16, 20), 8.0, 0.0, TAU, 20, c, 4.0, true)
	draw_rect(Rect2(23, 18, 28, 4), c)
	draw_rect(Rect2(41, 22, 4, 8), c)
	draw_rect(Rect2(47, 22, 4, 6), c)

func _unknown(c: Color) -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(19, 33), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, c)
