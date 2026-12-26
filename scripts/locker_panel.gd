extends PanelContainer
# A section of the locker wall: dark steel with a pegboard of holes, so the rack,
# the shelf and the crates read as fixtures rather than as list rows.

const HOLE := 22.0

func _init() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.105, 0.115, 1.0)
	style.border_color = Color(0.20, 0.29, 0.31, 1.0)
	style.set_border_width_all(2)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 12.0
	add_theme_stylebox_override("panel", style)

func _draw() -> void:
	var dot := Color(0.03, 0.05, 0.055, 0.9)
	var lip := Color(0.14, 0.20, 0.22, 0.9)
	var y := HOLE * 0.6
	while y < size.y:
		var x := HOLE * 0.6
		while x < size.x:
			draw_circle(Vector2(x, y), 2.6, lip)
			draw_circle(Vector2(x, y), 2.0, dot)
			x += HOLE
		y += HOLE
	# a steel rail along the top edge
	draw_rect(Rect2(0, 0, size.x, 6), Color(0.17, 0.23, 0.25, 1.0))
	draw_rect(Rect2(0, 6, size.x, 1), Color(0.02, 0.03, 0.04, 0.9))
