extends RefCounted
# The dressing the screens between jobs share with the main menu: a night sky
# with rain behind, and buttons without boxes, marked by a red bar.

const FieldHud = preload("res://scripts/field_hud_style.gd")
const RAIN = preload("res://scripts/menu_rain.gdshader")
const RED := Color(0.86, 0.15, 0.11)

# Call right after adding the screen's flat backdrop, before anything else.
static func apply(screen: Control) -> void:
	var sky := TextureRect.new()
	sky.name = "Sky"
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade := GradientTexture2D.new()
	fade.fill_from = Vector2(0.0, 0.0)
	fade.fill_to = Vector2(0.0, 1.0)
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(0.075, 0.115, 0.170), Color(0.030, 0.045, 0.065), Color(0.012, 0.016, 0.022)])
	fade.gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	sky.texture = fade
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rain := ColorRect.new()
	rain.name = "Rain"
	rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var falling := ShaderMaterial.new()
	falling.shader = RAIN
	rain.material = falling
	# Behind small print it has to stay in the background.
	falling.set_shader_parameter("strength", 0.55)
	screen.add_child(rain)
	rain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.theme = theme()

static func theme() -> Theme:
	var made := Theme.new()
	for kind in ["Button", "OptionButton"]:
		made.set_color("font_color", kind, Color(FieldHud.TEXT, 0.80))
		made.set_color("font_disabled_color", kind, Color(FieldHud.MUTED, 0.45))
		for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			made.set_color(state, kind, Color.WHITE)
		for state in ["normal", "disabled", "hover", "pressed", "focus"]:
			var lit: bool = state in ["hover", "pressed", "focus"]
			var box := StyleBoxFlat.new()
			box.bg_color = Color(0.55, 0.70, 0.85, 0.14 if lit else (0.02 if state == "disabled" else 0.06))
			box.border_color = RED if lit else Color(1, 1, 1, 0.20)
			box.border_width_left = 4 if lit else 2
			box.content_margin_left = 14.0 if lit else 16.0
			box.content_margin_right = 26.0 if kind == "OptionButton" else 14.0
			box.content_margin_top = 6.0
			box.content_margin_bottom = 6.0
			made.set_stylebox(state, kind, box)
	return made
