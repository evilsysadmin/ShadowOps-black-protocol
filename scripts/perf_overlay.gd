extends CanvasLayer
# F3 shows what the frame costs, so a slow machine can report numbers: frames per
# second, the worst recent processor frame and physics tick, draw calls and
# triangles. Read from the engine's own counters; costs nothing while hidden.

const REFRESH := 0.5
var label: Label
var elapsed := 0.0

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = Vector2(12, 12)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.8))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	visible = false
	set_process(false)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		visible = not visible
		set_process(visible)
		elapsed = REFRESH
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < REFRESH:
		return
	elapsed = 0.0
	label.text = report()

static func report() -> String:
	var tick := 1000.0 / float(Engine.physics_ticks_per_second)
	# The engine reports the worst of the last second, and its frame figure
	# includes handing the drawing over, not just the scripts.
	return "%d FPS  ·  frame %.1f ms\nworst cpu frame %.1f ms  ·  worst physics tick %.1f of %.1f ms\ndraw calls %d  ·  objects %d  ·  triangles %dk\nlight graphics: %s  ·  F3 hides" % [
		Engine.get_frames_per_second(), 1000.0 / maxf(1.0, float(Engine.get_frames_per_second())),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, tick,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
		"on" if GameSettings.light_graphics else "off"]
