extends CanvasLayer
# F3 shows what the frame costs, so a slow machine can report numbers: frames per
# second, the worst recent processor frame and physics tick, draw calls and
# triangles, read from the engine's own counters. A stutter is over before anybody
# can reach for a screenshot, so the last half minute is always being noted, open
# or not: the average and lowest rate and the longest frame, with where it went.

const REFRESH := 0.5
const KEPT_SECONDS := 30
const SLOW_MS := 50.0
# Longer than this is a tab put aside, not a frame.
const AWAY_MS := 5000.0

# Runs before everything else, so the scripts in between can be timed.
class Starter extends Node:
	var frame_began := 0
	var tick_began := 0

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = -1000000
		process_physics_priority = -1000000

	func _process(_delta: float) -> void:
		frame_began = Time.get_ticks_usec()

	func _physics_process(_delta: float) -> void:
		tick_began = Time.get_ticks_usec()

var label: Label
var elapsed := 0.0
var starter := Starter.new()
# One entry a second: {"second", "frames", "ms", "slow", "worst"}.
var seconds: Array[Dictionary] = []
var last_frame := 0
var tick_usec := 0
var ticks := 0
# The browser page, where the export's shell counts the shaders being built.
var page: JavaScriptObject
var shaders_seen := 0

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000000
	process_physics_priority = 1000000
	add_child(starter)
	if OS.has_feature("web"):
		page = JavaScriptBridge.get_interface("window")
	label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Below the mission panel, on its own backing so a screenshot can be read.
	label.position = Vector2(12, 150)
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color(0, 0, 0, 0.75)
	backing.set_content_margin_all(8)
	label.add_theme_stylebox_override("normal", backing)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.8))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	visible = false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		visible = not visible
		elapsed = REFRESH
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	# A browser stops drawing a hidden tab; the gap is not a stutter.
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		last_frame = 0

func _physics_process(_delta: float) -> void:
	tick_usec += Time.get_ticks_usec() - starter.tick_began
	ticks += 1

func _process(delta: float) -> void:
	measure(Time.get_ticks_usec())
	if not visible:
		return
	elapsed += delta
	if elapsed < REFRESH:
		return
	elapsed = 0.0
	label.text = report() + "\n" + history(Time.get_ticks_usec())
	var loading := get_node_or_null("/root/SceneTransition")
	if loading != null and str(loading.get("last_load")) != "":
		label.text += "\n" + str(loading.get("last_load"))

# Notes the frame that has just gone by.
func measure(now: int) -> void:
	var shaders := shader_count()
	var spent := {"at": now, "scripts": (now - starter.frame_began) / 1000.0, "physics": tick_usec / 1000.0,
		"ticks": ticks, "shaders": shaders - shaders_seen}
	shaders_seen = shaders
	tick_usec = 0
	ticks = 0
	var loading := get_node_or_null("/root/SceneTransition")
	# Loading has its own screen and is not play.
	if loading != null and loading.get("busy") == true:
		last_frame = 0
		return
	var before := last_frame
	last_frame = now
	if before > 0:
		note((now - before) / 1000.0, spent)

func note(ms: float, spent: Dictionary) -> void:
	if ms > AWAY_MS:
		return
	var second := int(spent["at"]) / 1000000
	if seconds.is_empty() or seconds.back()["second"] != second:
		seconds.append({"second": second, "frames": 0, "ms": 0.0, "slow": 0, "worst": {}})
		while seconds.front()["second"] <= second - KEPT_SECONDS:
			seconds.pop_front()
	var entry: Dictionary = seconds.back()
	entry["frames"] += 1
	entry["ms"] += ms
	if ms > SLOW_MS:
		entry["slow"] += 1
	if (entry["worst"] as Dictionary).is_empty() or ms > float(entry["worst"]["total"]):
		spent["total"] = ms
		entry["worst"] = spent

func history(now: int) -> String:
	var frames := 0
	var total := 0.0
	var slow := 0
	var lowest := INF
	var worst := {}
	for entry in seconds:
		if int(entry["second"]) <= now / 1000000 - KEPT_SECONDS:
			continue
		frames += int(entry["frames"])
		total += float(entry["ms"])
		slow += int(entry["slow"])
		lowest = minf(lowest, 1000.0 * int(entry["frames"]) / float(entry["ms"]))
		if worst.is_empty() or float(entry["worst"]["total"]) > float(worst["total"]):
			worst = entry["worst"]
	if frames == 0:
		return "last %d s: nothing yet" % KEPT_SECONDS
	var rest := maxf(0.0, float(worst["total"]) - float(worst["scripts"]) - float(worst["physics"]))
	var text := "last %d s: average %d FPS  ·  lowest second %d FPS  ·  %d frames over %d ms" % [
		KEPT_SECONDS, roundi(1000.0 * frames / total), roundi(lowest), slow, int(SLOW_MS)]
	text += "\nworst frame %d ms, %d s ago:\nscripts %d  ·  physics %d (%d ticks)  ·  drawing and the rest %d ms" % [
		roundi(float(worst["total"])), (now - int(worst["at"])) / 1000000,
		roundi(float(worst["scripts"])), roundi(float(worst["physics"])), int(worst["ticks"]), roundi(rest)]
	if page != null:
		text += "  ·  %d new shaders" % int(worst["shaders"])
	return text

func shader_count() -> int:
	if page == null:
		return 0
	var count: Variant = page.bpShaderLinks
	return int(count) if count != null else 0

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
		("on, smooth edges" if GameSettings.smooth_edges else "on") if GameSettings.light_graphics else "off"]
