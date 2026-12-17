extends CanvasLayer
# Vignette and grain over the 3D view, under the HUD. Ignores input.

const SHADER = preload("res://scripts/screen_grade.gdshader")

func _ready() -> void:
	layer = 0
	name = "ScreenGrade"
	var veil := ColorRect.new()
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = SHADER
	veil.material = material
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
