extends Node3D
# Optional jobs listed in a level file. Each needs the agent to stand still next
# to it for a moment, so doing all of them means picking the moment.

const FieldHud = preload("res://scripts/field_hud_style.gd")

const REACH := 1.9
const STILL := 0.6

var jobs: Array[Dictionary] = []
var active := -1
var progress := 0.0
var checklist: Label
# Shown short by default: the next few jobs and a count. O opens the whole list.
const COMPACT_LINES := 3
var expanded := false

func setup(entries: Array, hud: CanvasLayer) -> void:
	for entry in entries:
		var at := Vector3(entry["at"][0], entry["at"][1], entry["at"][2])
		jobs.append({"label": entry["label"], "action": entry["action"], "at": at, "seconds": float(entry["seconds"]), "done": false, "effect": str(entry.get("effect", "")), "glint": build_glint(at)})
	checklist = Label.new()
	FieldHud.dress(checklist, 14, FieldHud.TEXT, true)
	hud.add_child(checklist)
	checklist.visible = not jobs.is_empty()
	# Right-hand column, under the handler's radio; the left one is full.
	checklist.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	checklist.offset_left = -390
	checklist.offset_right = -24
	checklist.offset_top = 140
	checklist.offset_bottom = 230
	refresh()

# A small lit tag, visible up close, that goes out once the job is done.
func build_glint(at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var chip := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.22, 0.05, 0.16)
	chip.mesh = box
	var glow := StandardMaterial3D.new()
	glow.albedo_color = FieldHud.AMBER
	glow.emission_enabled = true
	glow.emission = FieldHud.AMBER
	glow.emission_energy_multiplier = 1.4
	chip.material_override = glow
	root.add_child(chip)
	var mark := Label3D.new()
	mark.text = "OPTIONAL"
	mark.position.y = 0.3
	mark.pixel_size = 0.004
	mark.font_size = 28
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.modulate = FieldHud.AMBER
	mark.visibility_range_end = 7.0
	root.add_child(mark)
	return root

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_O and is_instance_valid(checklist) and checklist.visible:
		expanded = not expanded
		refresh()

func done_count() -> int:
	return jobs.filter(func(job): return job["done"]).size()

# The unfinished job within arm's reach and in plain view, or -1.
func reachable(player: CharacterBody3D) -> int:
	var eyes := player.global_position + Vector3(0, float(player.call("eye_height")), 0)
	for i in range(jobs.size()):
		var at: Vector3 = jobs[i]["at"]
		if jobs[i]["done"] or eyes.distance_to(at) > REACH:
			continue
		# Stop just short of the tag: it sits on furniture that would hide it.
		var query := PhysicsRayQueryParameters3D.create(eyes, eyes.lerp(at, 0.75))
		query.exclude = [player.get_rid()]
		if player.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			return i
	return -1

# Returns what the prompt should say; "" leaves it to the mission.
func advance(delta: float, player: CharacterBody3D, requested: bool) -> String:
	var here := reachable(player)
	if active >= 0 and (here != active or Vector2(player.velocity.x, player.velocity.z).length() > STILL):
		active = -1
		progress = 0.0
	if active < 0:
		if here < 0:
			return ""
		if requested:
			active = here
		return "[E] " + str(jobs[here]["action"])
	progress += delta
	var job := jobs[active]
	if progress < job["seconds"]:
		return "%s… %d%% — stay still" % [job["action"], int(100.0 * progress / job["seconds"])]
	job["done"] = true
	(job["glint"] as Node3D).hide()
	active = -1
	progress = 0.0
	player.call("play_cue", "objective")
	apply_effect(job["effect"], player)
	refresh()
	return ""

# A few jobs change the level when they are done.
func apply_effect(effect: String, player: Node) -> void:
	if effect == "wipe_footage":
		if get_parent().has_method("wipe_footage"):
			get_parent().call("wipe_footage")
		return
	if effect != "cctv_off":
		return
	var level := get_parent().get_parent()
	for camera in get_tree().get_nodes_in_group("cctv"):
		if level.is_ancestor_of(camera):
			camera.call("receive_hit", 1)
	var mission := get_parent()
	if mission.has_method("show_radio"):
		mission.call("show_radio", "AGENT / Feed cut. The cameras are dark.")

func refresh() -> void:
	var lines: Array[String] = []
	var tape: Array = get_parent().get("footage") if get_parent() != null and get_parent().get("footage") != null else []
	if not tape.is_empty():
		lines.append("● ON TAPE: %d clip%s" % [tape.size(), "" if tape.size() == 1 else "s"])
	var shown_jobs := 0
	var hidden_jobs := 0
	for job in jobs:
		if not expanded and (bool(job["done"]) or shown_jobs >= COMPACT_LINES):
			if not bool(job["done"]):
				hidden_jobs += 1
			continue
		shown_jobs += 1
		lines.append(("✓ " if job["done"] else "○ ") + str(job["label"]))
	if not expanded and hidden_jobs > 0:
		lines.append("+ %d more" % hidden_jobs)
	var header := "OPTIONAL  %d/%d" % [done_count(), jobs.size()]
	header += "  ·  O %s" % ("hides the list" if expanded else "shows all") if jobs.size() > COMPACT_LINES else ""
	checklist.text = header + "\n" + "\n".join(lines)
	checklist.visible = not jobs.is_empty() or not tape.is_empty()
