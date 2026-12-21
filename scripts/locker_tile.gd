extends Button
# One thing in the safehouse locker: a cradle on the weapon rack, a slot on the
# kit shelf or a crate of supplies. Drawn art, a name, a state and a wear bar;
# selecting it opens its card on the right.

const FieldHud = preload("res://scripts/field_hud_style.gd")

var art: Texture2D
var art_tint := Color.WHITE
var title := ""
var sub := ""
var badge := ""
var badge_tint := FieldHud.ACCENT
var bar := -1.0          # wear, 0..1; negative draws no bar
var bar_tint := FieldHud.ACCENT
var count := -1          # a stack size, shown over the art
var picked := false
var vacant := false      # an empty cradle

func _init() -> void:
	flat = true
	toggle_mode = false
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(176, 138)
	clip_text = true

func set_picked(value: bool) -> void:
	picked = value
	queue_redraw()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var lit := is_hovered() or has_focus()
	var base := Color(0.045, 0.075, 0.09, 0.0 if vacant else 0.86)
	if vacant:
		base = Color(0.03, 0.05, 0.06, 0.45)
	elif lit:
		base = Color(0.07, 0.11, 0.13, 0.92)
	draw_rect(rect, base)
	var edge := FieldHud.ACCENT if picked else (Color(0.40, 0.52, 0.55, 0.75) if lit else Color(0.20, 0.28, 0.31, 0.85))
	draw_rect(rect, edge, false, 3.0 if picked else 1.5)
	if picked:
		draw_rect(Rect2(0, 0, 4, size.y), FieldHud.ACCENT)
	var font := get_theme_default_font()
	if vacant:
		draw_string(font, Vector2(0, size.y * 0.5 + 5), "EMPTY CRADLE" if title == "" else title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color(0.42, 0.52, 0.55, 0.8))
		# the bracket the gun would sit in
		draw_line(Vector2(size.x * 0.2, size.y * 0.7), Vector2(size.x * 0.8, size.y * 0.7), Color(0.25, 0.33, 0.36, 0.7), 2.0)
		return
	var footer := 50.0 if bar >= 0.0 else 36.0
	if art != null:
		var room := Rect2(8, 6, size.x - 16, size.y - footer - 8)
		var scale := minf(room.size.x / art.get_width(), room.size.y / art.get_height())
		var drawn := Vector2(art.get_width(), art.get_height()) * scale
		var at := room.position + (room.size - drawn) * 0.5
		draw_texture_rect(art, Rect2(at, drawn), false, art_tint if not disabled else art_tint.darkened(0.5))
	if count >= 0:
		var text := "x%d" % count
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_rect(Rect2(size.x - width - 14, 6, width + 10, 22), Color(0.02, 0.04, 0.05, 0.85))
		draw_string(font, Vector2(size.x - width - 9, 22), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, FieldHud.TEXT)
	if badge != "":
		var width := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_rect(Rect2(6, 6, width + 10, 18), Color(badge_tint.r * 0.25, badge_tint.g * 0.25, badge_tint.b * 0.25, 0.92))
		draw_rect(Rect2(6, 6, width + 10, 18), badge_tint, false, 1.0)
		draw_string(font, Vector2(11, 19), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, badge_tint)
	draw_string(font, Vector2(8, size.y - footer + 17), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 14, FieldHud.TEXT)
	if sub != "":
		draw_string(font, Vector2(8, size.y - footer + 33), sub, HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 12, FieldHud.MUTED)
	if bar >= 0.0:
		draw_rect(Rect2(8, size.y - 8, size.x - 16, 4), Color(0.02, 0.04, 0.05, 0.9))
		draw_rect(Rect2(8, size.y - 8, (size.x - 16) * clampf(bar, 0.0, 1.0), 4), bar_tint)

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER or what == NOTIFICATION_MOUSE_EXIT or what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT:
		queue_redraw()
