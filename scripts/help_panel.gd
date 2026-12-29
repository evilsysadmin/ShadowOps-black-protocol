extends CenterContainer
# The key list, kept off the screen until F1 asks for it. It does not pause the
# game: a glance, and F1 again.

const FieldHud = preload("res://scripts/field_hud_style.gd")
const Typography = preload("res://scripts/typography.gd")

const FIELD := [
	["WASD", "Move"], ["Shift", "Sprint (loud)"], ["Ctrl / V", "Sneak (hold / toggle)"], ["Space", "Jump / over cover"], ["Shift in cover", "Dash to the cover you look at"],
	["C", "Cover"], ["Q", "Swap shoulder"], ["E", "Use / knock out / counter / drag"], ["1 / 2", "Garrote / knife, once you have one"], ["Y", "RF jammer, once you have one"], ["G", "Search body"],
	["RMB", "Aim"], ["LMB", "Fire (loud)"], ["LMB without aiming", "Hip fire: quick and wild"], ["RMB on a lone guard", "Hold him up"], ["R", "Reload (quicker before dry)"], ["X", "Change weapon"],
	["H", "Holster / draw"], ["L", "Torch"], ["Hold F", "Aim lure, release"], ["B", "Use dressing"],
	["I", "Inventory"], ["Z", "Put on looted gear"], ["M", "Tactical map"], ["O", "Optional jobs"],
	["P", "Binoculars: mark guards"], ["J", "Disguise / balaclava"],
	["N", "Mute sirens"], ["F3", "Performance"], ["Esc", "Pause"],
]
const PAD := [
	["L stick", "Move"], ["R stick", "Look"], ["L3", "Sprint (loud)"], ["B", "Sneak"], ["Y", "Jump / over cover"],
	["LB", "Cover (tap)"], ["R3", "Swap shoulder"], ["A", "Use / knock out / drag"], ["RB", "Search body"],
	["LT", "Aim"], ["RT", "Fire (loud)"], ["X", "Reload"], ["◄", "Change weapon"], ["►", "Holster / draw"],
	["▲ hold", "Aim lure, release"], ["▼", "Use dressing"], ["Back", "Tactical map"], ["Start", "Pause"],
	["LB + A", "Disguise / balaclava"], ["LB + B / X", "Garrote / knife"], ["LB + R3", "RF jammer"], ["LB + Y", "Torch"],
	["LB + ▲", "Binoculars"], ["LB + ▼", "Put on looted gear"], ["LB + ◄", "Inventory"], ["LB + ►", "Optional jobs"],
]
const SAFEHOUSE := [["WASD", "Move"], ["Mouse", "Look"], ["E", "Interact"], ["Esc", "Pause"]]

var field := true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", FieldHud.surface(FieldHud.ACCENT, 0.96))
	add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	frame.add_child(column)
	var heading := Label.new()
	heading.text = "CONTROLS"
	FieldHud.dress(heading, 24, FieldHud.TEXT)
	column.add_child(heading)
	var keys := GridContainer.new()
	keys.name = "Keys"
	keys.columns = 4 if field else 2
	keys.add_theme_constant_override("h_separation", 14)
	keys.add_theme_constant_override("v_separation", 6)
	column.add_child(keys)
	fill(keys)
	var close := Label.new()
	close.text = "F1 to close"
	FieldHud.dress(close, 13, FieldHud.MUTED)
	column.add_child(close)
	hide()

# Written for whatever is in his hands: redone if that changes between looks.
var listed_pad := false

func fill(keys: GridContainer) -> void:
	listed_pad = field and Gamepad.active
	for old in keys.get_children():
		keys.remove_child(old)
		old.queue_free()
	for binding in bindings():
		var tag := Label.new()
		tag.text = String(binding[0])
		tag.custom_minimum_size.x = 70
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		FieldHud.dress(tag, 13, FieldHud.ACCENT, true)
		keys.add_child(tag)
		var action := Label.new()
		action.text = String(binding[1])
		action.custom_minimum_size.x = 170
		FieldHud.dress(action, 15, FieldHud.TEXT)
		keys.add_child(action)

# A menu that stops the game has the screen to itself.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		hide()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and visible and listed_pad != (field and Gamepad.active):
		var keys := find_child("Keys", true, false) as GridContainer
		if keys != null:
			fill(keys)

func bindings() -> Array:
	if field and Gamepad.active:
		return PAD
	return FIELD if field else SAFEHOUSE
