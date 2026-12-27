extends Node3D
# Optional jobs listed in a level file. Each needs the agent to stand still next
# to it for a moment, so doing all of them means picking the moment.

const Progress = preload("res://scripts/progress.gd")
const Inventory = preload("res://scripts/inventory.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

const REACH := 1.9
const STILL := 0.6
# Power cut: every lamp on the site that runs off the grid goes dead, and the
# nearest idle guard comes to see about it. A big venue has its own generators,
# which take longer to get going again than a fuse box takes to reset.
const BLACKOUT_SECONDS := 45.0
const GENERATOR_SECONDS := 75.0
const FUSE_CALL := 35.0
const GENERATOR_CALL := 60.0
# What is left of a glowing fitting or screen with no power.
const DEAD_GLOW := 0.04
const DEAD_TINT := 0.3
const DEAD_SIGN := 0.3
# The light that bounces about a lit place goes with the lamps.
const DEAD_AMBIENT := 0.45
# Rigged by somebody who knows how, it fails like a fault and stays failed.
const RIGGED_SECONDS := 120.0
# Terminals: hacked by somebody good enough for their level, or worked by anybody
# holding the site's codes, which one of its guards carries. No job is shut to an
# agent for want of a skill.
const TERMINALS := ["alarm_off", "cctv_off"]
const CODES := "codes"

var jobs: Array[Dictionary] = []
var active := -1
var progress := 0.0
var checklist: Label
# Shown short by default: the next few jobs and a count. O opens the whole list.
const COMPACT_LINES := 3
# A phone keeps the gun and its count under this list, so it stays shorter there.
const TOUCH_LINES := 1
var expanded := false
# The list is read once on arrival and again after a job; the rest of the time it
# is only in the way, so it folds to its count. Touch screens keep their one line,
# having no key to open it again.
const READ_SECONDS := 14.0
const AFTER_JOB_SECONDS := 6.0
var reading := READ_SECONDS
# While guards are on the agent only the count stays up.
var fighting := false

func set_fighting(value: bool) -> void:
	if value == fighting:
		return
	fighting = value
	if is_instance_valid(checklist):
		refresh()

func setup(entries: Array, hud: CanvasLayer) -> void:
	for entry in entries:
		var at := Vector3(entry["at"][0], entry["at"][1], entry["at"][2])
		jobs.append({"label": entry["label"], "action": entry["action"], "at": at, "seconds": float(entry["seconds"]), "done": false, "effect": str(entry.get("effect", "")), "level": int(entry.get("level", 1)), "source": str(entry.get("source", "fuses")), "glint": build_glint(at)})
		# A generator is part of the level; only a fuse box needs hanging on the wall.
		if str(entry.get("effect", "")) == "blackout" and str(entry.get("source", "fuses")) == "fuses":
			var face: Array = entry.get("face", [0, 1])
			build_cabinet(at, Vector3(face[0], 0, face[1]))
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
	# A phone's bigger print needs the whole right column for the radio, and has
	# the left one free above the stick.
	if TouchControls.active:
		checklist.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		checklist.offset_left = 24
		checklist.offset_right = 390
		checklist.offset_top = 170
		checklist.offset_bottom = 260
	refresh()

# Straight to the count, without the first reading.
func fold() -> void:
	reading = 0.0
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
	var glow := Kinds.standard()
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

func _process(delta: float) -> void:
	if reading > 0.0:
		reading -= delta
		if reading <= 0.0:
			refresh()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_O and is_instance_valid(checklist) and checklist.visible:
		expanded = not expanded
		refresh()

func done_labels() -> Array:
	return jobs.filter(func(job): return job["done"]).map(func(job): return str(job["label"]))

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

# Whether a terminal is still shut to him: too good for his hacking, and he has
# not got the codes.
func shut_out(job: Dictionary) -> bool:
	return str(job["effect"]) in TERMINALS and Progress.hack_rank() < int(job.get("level", 1)) and not Inventory.has_key(CODES)

# Returns what the prompt should say; "" leaves it to the mission.
func advance(delta: float, player: CharacterBody3D, requested: bool) -> String:
	var here := reachable(player)
	if active >= 0 and (here != active or Vector2(player.velocity.x, player.velocity.z).length() > STILL):
		active = -1
		progress = 0.0
	if active < 0:
		if here < 0:
			return ""
		if shut_out(jobs[here]):
			# The overlay picks out whoever has them, as it does for a door key.
			var doors: Variant = get_parent().get("doors") if get_parent() != null else null
			if is_instance_valid(doors):
				doors.wanted[CODES] = true
			var rank := Progress.hack_rank()
			return "%s: level %d terminal (%s)  ·  a guard carries the codes" % [jobs[here]["action"], jobs[here]["level"], "you hack level %d" % rank if rank > 0 else "no Hacking"]
		if requested:
			active = here
		return "[E] " + str(jobs[here]["action"])
	var quicker := Progress.hack_factor(int(jobs[active]["level"])) if str(jobs[active]["effect"]) in TERMINALS else 1.0
	progress += delta / (Progress.hand_factor() * quicker)
	if player.has_method("act_openly"):
		player.call("act_openly", 0.3)
	var job := jobs[active]
	if progress < job["seconds"]:
		return "%s… %d%% — stay still" % [job["action"], int(100.0 * progress / job["seconds"])]
	job["done"] = true
	(job["glint"] as Node3D).hide()
	active = -1
	progress = 0.0
	player.call("play_cue", "objective")
	apply_effect(job["effect"], player, job["at"], job["source"])
	reading = AFTER_JOB_SECONDS
	refresh()
	return ""

# A few jobs change the level when they are done.
func apply_effect(effect: String, player: Node, at := Vector3.ZERO, source := "fuses") -> void:
	if effect == "blackout":
		blackout(at, source == "generator")
		return
	if effect == "alarm_off":
		var owner_mission := get_parent()
		var klaxon: Node = owner_mission.get("alarm")
		if is_instance_valid(klaxon):
			klaxon.call("disable")
		var police: Node = owner_mission.get("police")
		var cut: bool = is_instance_valid(police) and police.call("cancel")
		if owner_mission.has_method("show_radio"):
			owner_mission.call("show_radio", "AGENT / Line cut. That call never got out." if cut else "AGENT / Alarm system is dead. They can shout all they like.")
		return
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

# The grey box on the wall that says where the fuses are.
func build_cabinet(at: Vector3, face: Vector3) -> void:
	var root := Node3D.new()
	root.name = "FuseBox"
	add_child(root)
	root.position = at - face * 0.07 + Vector3(0, -0.08, 0)
	root.rotation.y = atan2(face.x, face.z)
	var paint := Kinds.standard()
	paint.albedo_color = Color(0.27, 0.30, 0.30)
	paint.roughness = 0.6
	var dark := Kinds.standard()
	dark.albedo_color = Color(0.09, 0.10, 0.10)
	var warning := Kinds.standard()
	warning.albedo_color = Color(0.86, 0.66, 0.10)
	for piece in [[Vector3(0.52, 0.66, 0.14), Vector3.ZERO, paint], [Vector3(0.44, 0.56, 0.02), Vector3(0, 0, 0.075), dark],
			[Vector3(0.40, 0.52, 0.02), Vector3(0, 0, 0.088), paint], [Vector3(0.14, 0.10, 0.01), Vector3(0, 0.12, 0.101), warning],
			[Vector3(0.04, 0.12, 0.03), Vector3(0.14, -0.10, 0.11), dark], [Vector3(0.05, 1.0, 0.05), Vector3(-0.16, 0.82, -0.03), dark]]:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = piece[0]
		mesh.mesh = box
		mesh.position = piece[1]
		mesh.material_override = piece[2]
		root.add_child(mesh)

# Cuts the power for a while: lamps, their painted pools and every glowing
# fitting. Guards' torches come on by themselves once the lamps are gone, and one
# man walks over to look.
func blackout(at: Vector3, generator := false) -> void:
	var mission := get_parent()
	var level := mission.get_parent()
	var dead: Array[Node3D] = []
	var candidates := level.find_children("*", "OmniLight3D", true, false)
	candidates.append_array(get_tree().get_nodes_in_group("lamp_pools").filter(func(pool): return level.is_ancestor_of(pool)))
	for node in candidates:
		var lamp := node as Node3D
		# Moonlight and the glow through a window do not run off the grid.
		if lamp.visible and not lamp.is_in_group("off_grid"):
			lamp.visible = false
			dead.append(lamp)
	var dimmed := {}
	for material: StandardMaterial3D in glowing(level):
		dimmed[material] = [material.emission_energy_multiplier, material.albedo_color]
		material.emission_energy_multiplier = DEAD_GLOW
		material.albedo_color = material.albedo_color.darkened(1.0 - DEAD_TINT)
	var boards := {}
	for board: Label3D in get_tree().get_nodes_in_group("lit_signs").filter(func(node): return level.is_ancestor_of(node)):
		boards[board] = [board.modulate, board.outline_modulate]
		board.modulate = board.modulate.darkened(1.0 - DEAD_SIGN)
		board.outline_modulate = board.outline_modulate.darkened(1.0 - DEAD_SIGN)
	var rooms := {}
	for world: WorldEnvironment in level.find_children("*", "WorldEnvironment", true, false):
		rooms[world.environment] = world.environment.ambient_light_energy
		world.environment.ambient_light_energy *= DEAD_AMBIENT
	# One outage, answered here: the lamp watch is not to send a pair to each bulb.
	var watch := mission.get_node_or_null("LampWatch")
	if watch != null:
		watch.call("power_cut")
	var power := Timer.new()
	power.one_shot = true
	add_child(power)
	power.timeout.connect(func():
		for lamp in dead:
			if is_instance_valid(lamp):
				lamp.visible = true
		for material: StandardMaterial3D in dimmed:
			material.emission_energy_multiplier = dimmed[material][0]
			material.albedo_color = dimmed[material][1]
		for board in boards:
			if is_instance_valid(board):
				board.modulate = boards[board][0]
				board.outline_modulate = boards[board][1]
		for environment: Environment in rooms:
			environment.ambient_light_energy = rooms[environment]
		power.queue_free())
	var rigged := Progress.has("electronics")
	power.start(RIGGED_SECONDS if rigged else GENERATOR_SECONDS if generator else BLACKOUT_SECONDS)
	if rigged:
		if mission.has_method("show_radio"):
			mission.call("show_radio", "AGENT / Rigged. It will read as a fault for a good while.")
		return
	var reach_of_call := GENERATOR_CALL if generator else FUSE_CALL
	var nearest: Node3D = null
	for member in get_tree().get_nodes_in_group("field_security"):
		var guard := member as Node3D
		if level.is_ancestor_of(guard) and int(guard.get("health")) > 0 and guard.global_position.distance_to(at) <= reach_of_call:
			if nearest == null or guard.global_position.distance_to(at) < nearest.global_position.distance_to(at):
				if int(guard.get("state")) <= 1:
					nearest = guard
	if nearest != null:
		nearest.call("request_distraction", Vector3(at.x, 0.0, at.z))
	if mission.has_method("show_radio"):
		mission.call("show_radio", "AGENT / Generator's down. Somebody will go and look." if generator else "AGENT / Fuses out. Somebody will come to check the box.")

# The materials that only shine because there is current: the level's own, and
# those of whatever detail a scene's script added.
static func glowing(level: Node) -> Array:
	var found: Array = (level.get_meta("glow_materials", {}) as Dictionary).values()
	var extra: Variant = level.get("emissive_material_cache")
	if extra is Dictionary:
		found.append_array((extra as Dictionary).values())
	return found

func refresh() -> void:
	var lines: Array[String] = []
	var tape: Array = get_parent().get("footage") if get_parent() != null and get_parent().get("footage") != null else []
	if not tape.is_empty():
		lines.append("• ON TAPE: %d clip%s" % [tape.size(), "" if tape.size() == 1 else "s"])
	var shown_jobs := 0
	var hidden_jobs := 0
	var folded := not expanded and (fighting or (reading <= 0.0 and not TouchControls.active))
	var limit := TOUCH_LINES if TouchControls.active else COMPACT_LINES
	for job in jobs:
		if folded:
			continue
		if not expanded and (bool(job["done"]) or shown_jobs >= limit):
			if not bool(job["done"]):
				hidden_jobs += 1
			continue
		shown_jobs += 1
		var locked := not bool(job["done"]) and shut_out(job)
		lines.append(("× " if job["done"] else "• ") + str(job["label"]) + ("  (codes or Hacking %d)" % job["level"] if locked else ""))
	if not expanded and hidden_jobs > 0:
		lines.append("+ %d more" % hidden_jobs)
	var header := "OPTIONAL  %d/%d" % [done_count(), jobs.size()]
	header += "  ·  [O] %s" % ("hides the list" if expanded else "shows all") if (folded or jobs.size() > limit) and not TouchControls.active else ""
	checklist.text = "\n".join([header] + lines)
	# As tall as what it says: an empty panel is clutter too.
	checklist.offset_bottom = checklist.offset_top
	checklist.visible = not jobs.is_empty() or not tape.is_empty()
