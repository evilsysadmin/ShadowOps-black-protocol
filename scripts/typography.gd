extends RefCounted

# Three typefaces (assets/fonts). The interface and speech bubbles use the
# project default (Barlow, set in project.godot); headings and painted signs use
# Oswald; whatever comes over the radio is typed.
const HEADING = preload("res://assets/fonts/oswald.woff2")
const TYPED = preload("res://assets/fonts/courier.woff2")

# Text this large in a menu is a title.
const TITLE_SIZE := 24

static func title(label: Control, size: int) -> void:
	if size >= TITLE_SIZE:
		label.add_theme_font_override("font", HEADING)

static func typed(label: Control) -> void:
	label.add_theme_font_override("font", TYPED)
