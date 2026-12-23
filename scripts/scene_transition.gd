extends CanvasLayer

const FADE_OUT := 0.18
const FADE_IN := 0.26
var busy := false
var curtain: ColorRect
# Loading blocks the picture for a moment; say so, or a black screen reads as a hang.
var notice: Label

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	curtain = ColorRect.new()
	curtain.name = "TransitionCurtain"
	curtain.color = Color(0.018, 0.027, 0.035, 0.0)
	curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	notice = Label.new()
	notice.text = "LOADING…"
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice.add_theme_font_size_override("font_size", 22)
	notice.add_theme_color_override("font_color", Color(0.86, 0.92, 0.91))
	curtain.add_child(notice)
	notice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	notice.hide()
	curtain.hide()

# Accept only one navigation request. The source stays alive on failure.
func request(scene_path: String, on_failure: Callable = Callable()) -> Error:
	if busy or get_tree().paused:
		return ERR_BUSY
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path, "PackedScene"):
		return ERR_FILE_NOT_FOUND
	busy = true
	get_tree().paused = true
	curtain.show()
	run_transition.call_deferred(scene_path, on_failure)
	return OK

func _input(_event: InputEvent) -> void:
	if busy:
		get_viewport().set_input_as_handled()

func fade_to(alpha: float, duration: float) -> void:
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(curtain, "color:a", alpha, duration)
	await tween.finished

func run_transition(scene_path: String, on_failure: Callable) -> void:
	await fade_to(1.0, FADE_OUT)
	notice.show()
	# Allow the opaque curtain to reach a frame before synchronous loading.
	await get_tree().process_frame
	await get_tree().process_frame
	var before := get_tree().current_scene
	var result := get_tree().change_scene_to_file(scene_path)
	if result == OK:
		# SceneTree.scene_changed only exists from Godot 4.5; the swap lands at
		# the end of the frame on every 4.x, so wait for the new scene to be ready.
		for frame in range(300):
			await get_tree().process_frame
			var now := get_tree().current_scene
			if now != before and is_instance_valid(now) and now.is_node_ready():
				break
		# A level leaves work for its first physics ticks (the guards' map of the
		# place takes a second or two in a browser). Run them under the curtain,
		# not as a freeze in the first moment of play.
		get_tree().paused = false
		for tick in range(3):
			await get_tree().physics_frame
		await get_tree().process_frame
		get_tree().paused = true
		# Destination _ready has completed; keep it covered for a frame.
		await get_tree().process_frame
		await get_tree().process_frame
	else:
		if on_failure.is_valid():
			on_failure.call(result)
	notice.hide()
	await fade_to(0.0, FADE_IN)
	curtain.hide()
	busy = false
	get_tree().paused = false
