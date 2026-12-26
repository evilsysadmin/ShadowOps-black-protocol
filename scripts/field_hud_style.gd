extends RefCounted

# Shared, input-transparent presentation for field overlays.
const Typography = preload("res://scripts/typography.gd")
const TEXT := Color(0.86, 0.92, 0.91)
const ACCENT := Color(0.49, 0.83, 0.77)
const MUTED := Color(0.68, 0.76, 0.78)
const AMBER := Color(0.95, 0.72, 0.40)
const CRITICAL := Color(1.0, 0.40, 0.32)

static func surface(tint: Color, opacity := 0.88) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.060, 0.075, opacity)
	style.border_color = Color(tint.r, tint.g, tint.b, 0.68)
	style.border_width_left = 3
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 7.0
	style.content_margin_bottom = 7.0
	return style

# A phone held at arm's length shows this HUD at about a tenth of a millimetre a
# unit: the small print grows there, the headings are big enough already.
const PHONE_GROWTH := 1.3
const PHONE_FLOOR := 17
const PHONE_HEADING := 22

static func sized(font_size: int) -> int:
	if not TouchControls.active or font_size >= PHONE_HEADING:
		return font_size
	return maxi(PHONE_FLOOR, roundi(font_size * PHONE_GROWTH))

static func dress(label: Label, font_size: int, tint: Color, framed := false) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", sized(font_size))
	Typography.title(label, font_size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	if framed:
		label.add_theme_stylebox_override("normal", surface(tint))

static func health_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.035, 0.060, 0.075, 0.90)
	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", fill)
	return bar
