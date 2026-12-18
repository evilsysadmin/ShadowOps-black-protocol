extends CanvasLayer
# Vignette and grain over the 3D view, under the HUD. Ignores input.

const SHADER = preload("res://scripts/screen_grade.gdshader")
# Below this share of maximum health the edges start to redden.
const HURT_BELOW := 0.40

var material: ShaderMaterial

# 0 while healthy, rising to 1 as health runs out.
static func distress_for(health: int, maximum: int) -> float:
	if maximum <= 0:
		return 0.0
	return pow(clampf(1.0 - float(health) / (float(maximum) * HURT_BELOW), 0.0, 1.0), 0.7)

func set_distress(amount: float) -> void:
	material.set_shader_parameter("distress", clampf(amount, 0.0, 1.0))

func _ready() -> void:
	layer = 0
	name = "ScreenGrade"
	var veil := ColorRect.new()
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = ShaderMaterial.new()
	material.shader = SHADER
	veil.material = material
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
