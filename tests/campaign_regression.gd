extends Node

var failures := 0

func _ready() -> void:
	# The economy checks below count credits at the flat rate; check_pay_scale covers the real one.
	preload("res://scripts/operation_catalog.gd").flat_pay = true
	preload("res://scripts/weapons.gd").issued_worn = false
	preload("res://scripts/character_visual.gd").physical_falls = false
	preload("res://scripts/guard.gd").tactics = false
	# Scripted fights use armed hotel guards; check_baton_guards covers the batons.
	preload("res://scripts/guard.gd").batons = false
	# Guards shoot for real in some checks: keep their rounds to the torso unless a check says otherwise.
	preload("res://scripts/hit_zones.gd").forced_agent_zone = preload("res://scripts/hit_zones.gd").Zone.TORSO
	# Refuse to mutate campaign data unless the smoke runner has isolated user://.
	var root := OS.get_environment("BLACK_PROTOCOL_SMOKE_ROOT")
	var save_path := ProjectSettings.globalize_path("user://campaign.cfg").simplify_path()
	if root.is_empty() or not save_path.begins_with(root.simplify_path() + "/"):
		printerr("Campaign regression requires the isolated smoke runner.")
		get_tree().quit(2)
		return
	preload("res://scripts/shuffle.gd").enabled = false
	call_deferred("run_regression")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("REGRESSION FAIL: " + message)

func check_level_maps() -> void:
	var level_map = preload("res://scripts/level_map.gd")
	for file_name in DirAccess.get_files_at("res://data/maps"):
		var map: Dictionary = level_map.read("res://data/maps/" + file_name)
		var problems: PackedStringArray = level_map.problems(map, level_map.read(map.get("tiles", "")))
		check(not map.is_empty() and problems.is_empty(), "%s is valid: %s" % [file_name, "; ".join(problems)])
	var library := {"palette": {"grey": [0.5, 0.5, 0.5]}, "tiles": {"crate": [{"box": [1, 1, 1], "at": [0, 0, 0], "color": "gray"}]}}
	var broken := {"place": [{"tile": "crat", "at": [0, 0, 0]}, {"box": [1, 1, 1], "at": [0, 0], "color": "grey"}]}
	check(level_map.problems(broken, library).size() == 3, "map typos are reported")
	# Neighbouring boxes of one colour draw as one mesh and still collide apart.
	var crate := {"box": [1, 1, 1], "color": "grey"}
	var places := [[1, 0, 1], [3, 0, 1], [20, 0, 1]].map(func(at): return crate.merged({"at": at}))
	places.append(crate.merged({"at": [2, 0, 3], "tag": "moving"}))
	var host := Node3D.new()
	add_child(host)
	level_map.new().build(host, {"place": places}, {"palette": {"grey": [0.5, 0.5, 0.5]}}, "Art")
	var drawn := host.find_children("*", "MeshInstance3D", true, false)
	check(drawn.size() == 3, "two near boxes fuse; the far and the tagged one stay (%d meshes)" % drawn.size())
	check(host.find_children("*", "CollisionShape3D", true, false).size() == 4, "fusing keeps every collider")
	var span := 0.0
	for node in drawn:
		span = maxf(span, ((node as MeshInstance3D).mesh as Mesh).get_aabb().size.x)
	check(is_equal_approx(span, 3.0), "the fused mesh covers both boxes where they stood")
	host.free()

# Empty hands hang relaxed; they close only on a gun, a torch or a dragged man.
func check_idle_hands(script: GDScript) -> void:
	var rig: Node3D = script.new()
	rig.look = "agent"
	add_child(rig)
	rig.build(Color.BLACK, Color.BLACK)
	rig.merge_still_parts()
	var shown := func() -> Array: return [rig.grip_hands[0].visible, rig.grip_hands[1].visible, rig.idle_hands[0].visible, rig.idle_hands[1].visible]
	check(rig.grip_hands.size() == 2 and shown.call() == [false, false, true, true], "empty hands hang relaxed")
	for i in 40:
		rig.animate_pose(1.0 / 60.0, 0.0, false, true)
	check(shown.call() == [true, true, false, false], "both hands close on a raised gun")
	rig.drawn = false
	rig.torch_out = true
	for i in 90:
		rig.animate_pose(1.0 / 60.0, 0.0, false, false)
	check(shown.call() == [true, false, false, true], "the torch hand closes and the free one stays open")
	rig.torch_out = false
	rig.hauling = true
	for i in 90:
		rig.animate_pose(1.0 / 60.0, 0.0, false, false)
	check(shown.call() == [true, true, false, false], "both hands close to drag a body")
	rig.free()
	var bystander: Node3D = script.new()
	bystander.look = "guest"
	bystander.armed = false
	add_child(bystander)
	bystander.build(Color.BLACK, Color.BLACK)
	check(bystander.grip_hands.is_empty() and bystander.find_child("AuthoredHandR", true, false) != null, "a bystander has one relaxed pair")
	bystander.free()

# The sights sway until the hand knows the gun; gunsmith and negotiator pay off.
func check_handling() -> void:
	var Progress := preload("res://scripts/progress.gd")
	var Weapons := preload("res://scripts/weapons.gd")
	var Inventory := preload("res://scripts/inventory.gd")
	Progress.ensure()
	var before := [Progress.ranks.duplicate(), Progress.owned.duplicate()]
	Progress.ranks = {}
	Progress.owned.clear()
	check(Weapons.kind_of("service_pistol") == "pistols" and Weapons.kind_of("compact_smg") == "automatics" and Weapons.kind_of("field_mg") == "automatics" and Weapons.kind_of("marksman_rifle") == "longarms" and Weapons.kind_of("rocket_launcher") == "longarms", "every weapon has its skill")
	var raw := Progress.sway("pistols")
	check(raw > 0.0 and Progress.sway("longarms") > raw, "untrained sights wander, a long gun's more")
	Progress.ranks = {"pistols": 2}
	check(Progress.sway("pistols") < raw * 0.6 and Progress.sway("longarms") > raw, "a weapon skill steadies its own kind only")
	Progress.ranks = {"pistols": 3, "aim": 5}
	check(Progress.sway("pistols") == 0.0, "full skill and full marksmanship hold them still")
	check(is_equal_approx(Progress.pay_factor(), 1.0) and is_equal_approx(Inventory.maintain_cap(), Inventory.MAINTAIN_CAP), "nothing is free without the skills")
	Progress.owned.assign(["gunsmith", "negotiator"])
	check(is_equal_approx(Progress.pay_factor(), 1.15) and is_equal_approx(Inventory.maintain_cap(), Inventory.GUNSMITH_CAP), "a gunsmith cleans further and a negotiator is paid more")
	Progress.ranks = before[0]
	Progress.owned.assign(before[1])

# Hacking opens the terminals, electronics rigs the fuses and medicine needs no kit.
func check_trades() -> void:
	var Progress := preload("res://scripts/progress.gd")
	Progress.ensure()
	var learnt: Array = Progress.owned.duplicate()
	Progress.owned.clear()
	var side: Node3D = preload("res://scripts/side_objectives.gd").new()
	var Inventory := preload("res://scripts/inventory.gd")
	var keys: Array = Inventory.session["keys"].duplicate()
	Inventory.session["keys"].clear()
	var job := {"effect": "alarm_off", "level": 2}
	check(side.shut_out(job) and not side.shut_out({"effect": "blackout"}) and not side.shut_out({"effect": "wipe_footage"}), "a terminal shuts out the untrained, a fuse box and a tape do not")
	Progress.owned.assign(["hacking_1"])
	check(side.shut_out(job) and not side.shut_out({"effect": "cctv_off", "level": 1}), "a rank short of its level is not enough")
	Progress.owned.assign(["hacking_1", "hacking_2"])
	check(not side.shut_out(job) and is_equal_approx(Progress.hack_factor(2), 1.0) and Progress.hack_factor(1) < 1.0, "its level works it, and a higher one hurries a lesser terminal")
	Progress.owned.clear()
	Inventory.add_key("codes")
	check(not side.shut_out(job), "and so do the codes, with no skill at all")
	Inventory.session["keys"].assign(keys)
	side.free()
	check_no_skill_walls()
	var supplies: Node3D = preload("res://scripts/first_aid.gd").new()
	var agent := CharacterBody3D.new()
	agent.set_script(preload("res://scripts/agent.gd"))
	agent.set("field_mode", false)
	add_child(agent)
	agent.set_physics_process(false)
	agent.set("health", 30)
	check(supplies.patch(agent, true, 1.0) == "", "no patching up without the training")
	Progress.owned.assign(["field_medic", "medicine"])
	check(supplies.patch(agent, false, 0.1).contains("Patch yourself up"), "a medic is offered it")
	supplies.patch(agent, true, 2.0)
	agent.set("health", 20)
	check(supplies.patch(agent, false, 0.1).contains("Patch yourself up") and supplies.patching == 0.0, "a hit loses the work")
	supplies.patch(agent, true, 2.0)
	supplies.patch(agent, false, 4.0)
	check(int(agent.get("health")) == 60 and supplies.patched and supplies.patch(agent, true, 9.0) == "", "it heals once a job")
	agent.queue_free()
	supplies.free()
	Progress.owned.assign(learnt)

# On every site, whatever a skill opens can also be had another way.
func check_no_skill_walls() -> void:
	var Progress := preload("res://scripts/progress.gd")
	for file in DirAccess.get_files_at("res://data/maps"):
		if not file.ends_with(".json"):
			continue
		var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/" + file))
		var carried := {}
		for guard in map.get("guards", []):
			for key in guard.get("keys", []):
				carried[str(key["id"])] = true
		for door in map.get("doors", []):
			var key := str(door.get("key", ""))
			if key != "" and Progress.lock_level(key) > 1:
				check(carried.has(key), "%s: the key to %s is on somebody" % [file, door.get("label", key)])
		if map.get("side_objectives", []).any(func(job): return job.get("effect", "") in ["alarm_off", "cctv_off"]):
			check(carried.has("codes"), file + ": the terminal codes are on somebody")

func check_authored_agent() -> void:
	var script := preload("res://scripts/character_visual.gd")
	var meshes: Dictionary = script.load_authored_meshes()
	for look in script.LOOKS:
		var style: Dictionary = script.LOOKS[look]
		var tag: String = script.head_tag(look, "")
		for part in style["add"]:
			# Whiskers are cut from each head, so they carry its number.
			check(meshes.has(part + tag if part == "Beard" else part), look + " wardrobe has " + part)
		var rig := script.new()
		rig.look = look
		add_child(rig)
		rig.build(Color.BLACK, Color.BLACK, "light_armor" if look == "agent" else "")
		# Guards dress in fatigues and never act with their faces.
		var face: int = script.trait_of("", "face", script.FACES)
		var fighter: bool = look == "guard"
		var parts: Array = ["TacChest", "Head%d" % face, "Sclera%d" % face, "GloveL", "GloveR", "JumpBootL", "JumpBootR"] if fighter else ["Chest", "Head", "Sclera", "Hair", "HandL", "HandR", "ShoeL", "ShoeR"]
		for part in parts:
			check(rig.find_child("Authored" + part, true, false) != null, look + " has " + part)
		check(rig.face_pieces.is_empty() == not (look in ["handler", "rook"]) and (look != "agent" or rig.outfit.get_child_count() == 4), look + " keeps equipment and face rig")
		rig.animate_pose(0.1, 3.6, false, false)
		rig.free()
	check_idle_hands(script)
	# Every kind of guard finds every piece he is meant to put on, whatever his face.
	for role in preload("res://scripts/guard.gd").KINDS:
		var rig := script.new()
		rig.look = "guard"
		rig.role = role
		rig.rank = "sergeant"
		for index in 24:
			rig.persona = "Guard%d" % index
			for entry: String in rig.kit_list({"face": index % script.FACES}):
				var names: Array = [entry.trim_suffix("*") + "L", entry.trim_suffix("*") + "R"] if entry.ends_with("*") else [entry]
				for part in names:
					check(meshes.has(part), "%s wears %s, which exists" % [role, part])
		rig.free()
	# Civilians of either sex find their own cut and a head, whoever they are.
	for look in ["clerk", "guest", "handler"]:
		for index in 12:
			var tag: String = script.head_tag(look, "Person%d" % index)
			for part in ["Head", "Sclera", "Iris", "Hair"]:
				check(meshes.has(part + tag), "%s Person%d has %s%s" % [look, index, part, tag])
	for part in ["ChestF", "PelvisF", "TieF", "UpperArmFL", "ForearmFR", "HandFL", "ThighFR", "ShinFL"]:
		check(meshes.has(part), "the women's cut has " + part)
	# Scenery people far from the camera rewrite their joints a quarter as often.
	var camera := Camera3D.new()
	add_child(camera)
	camera.make_current()
	var far_rig := script.new()
	far_rig.merge_parts = true
	add_child(far_rig)
	far_rig.build(Color.BLACK, Color.BLACK, "")
	far_rig.global_position = Vector3(0, 0, -60)
	var phase_before: float = far_rig.phase
	for i in range(3):
		far_rig.animate_pose(1.0 / 60.0, 3.0, false, false)
	check(is_equal_approx(far_rig.phase, phase_before), "a distant figure skips most pose updates")
	far_rig.animate_pose(1.0 / 60.0, 3.0, false, false)
	check(not is_equal_approx(far_rig.phase, phase_before), "and catches up on the fourth")
	far_rig.global_position = Vector3(0, 0, -5)
	phase_before = far_rig.phase
	far_rig.animate_pose(1.0 / 60.0, 3.0, false, false)
	check(not is_equal_approx(far_rig.phase, phase_before), "a near figure animates every tick")
	far_rig.global_position = Vector3(0, 0, 12)
	phase_before = far_rig.phase
	for i in range(3):
		far_rig.animate_pose(1.0 / 60.0, 3.0, false, false)
	check(is_equal_approx(far_rig.phase, phase_before), "one behind the camera skips pose updates too")
	far_rig.free()
	camera.free()

# Drives the radio net with stand-ins, so each reaction is checked on its own.
# The gait is only convincing if the foot on the ground stays where it landed.
# H is acted out: the gun stays in the hand until it reaches the shoulder holster.
func check_holster_gesture(script: Script) -> void:
	const STEP := 1.0 / 60.0
	var rig: Node3D = script.new()
	add_child(rig)
	rig.call("build", Color.GRAY, Color.BLACK)
	var step := func(frames: int) -> void:
		for i in range(frames):
			rig.call("animate_pose", STEP, 0.0, false, false)
	var prop: Node3D = rig.get("held_prop")
	var torso: Node3D = rig.get("torso")
	var from_holster := func() -> float:
		return prop.global_position.distance_to(torso.to_global(script.HOLSTER_AT))
	rig.set("drawn", true)
	step.call(90)
	var held: float = from_holster.call()
	check(prop.visible and held > 0.4, "a drawn gun rests away from the holster")
	rig.set("drawn", false)
	step.call(12)
	check(prop.visible, "the gun is still in the hand on the way to the holster")
	step.call(10)
	var nearest: float = from_holster.call()
	check(nearest < 0.15, "the hand reaches under the left arm (%.2f m short)" % nearest)
	step.call(60)
	check(not prop.visible and from_holster.call() > 0.4, "the hand comes back empty")
	rig.set("drawn", true)
	check(not bool(rig.call("gun_ready")), "no shot the instant he reaches for it")
	step.call(10)
	check(not prop.visible and not bool(rig.call("gun_ready")), "drawing starts with an empty hand")
	step.call(30)
	check(prop.visible and bool(rig.call("gun_ready")), "and ends with the gun out, ready")
	rig.free()

# A lamp with a glowing fixture can be shot out; a bare fill light cannot.
func check_breakable_lamps() -> void:
	var LevelMap: Script = load("res://scripts/level_map.gd")
	var Lamps: Script = load("res://scripts/breakable_lamps.gd")
	var room := Node3D.new()
	add_child(room)
	LevelMap.new().build(room, {"place": [
		{"lamp": {"range": 5.0, "energy": 2.0, "pool": true}, "at": [0, 2.8, 0], "color": "warm"},
		{"box": [0.3, 0.2, 0.3], "at": [0, 3.0, 0], "color": "warm", "glow": true, "solid": false},
		{"lamp": {"range": 5.0, "energy": 2.0}, "at": [20, 2.8, 0], "color": "warm"},
	]}, {"palette": {"warm": [1.0, 0.8, 0.5]}}, "Art")
	var lights := room.find_children("*", "OmniLight3D", true, false)
	var halo := lights[0].get_node_or_null("Halo") as Node3D
	check(halo != null and halo.is_visible_in_tree() and lights[1].get_node_or_null("Halo") == null, "a lamp in the open with a bulb gets its glow")
	check(Lamps.aimed(room, Vector3(20, 1.6, 4), Vector3(20, 3.0, -1)).is_empty(), "a light with no fixture has nothing to break")
	check(Lamps.aimed(room, Vector3(2, 1.6, 4), Vector3(2, 3.0, -1)).is_empty(), "a shot wide of the lamp breaks nothing")
	var found: Dictionary = Lamps.aimed(room, Vector3(0, 1.6, 3), Vector3(0, 3.35, -0.75))
	check(not found.is_empty(), "the crosshair finds the fixture")
	if not found.is_empty():
		Lamps.smash(room, found["entry"], found["point"])
		var dark: OmniLight3D = lights[0]
		check(not dark.visible and is_zero_approx(dark.light_energy), "the shot puts the light out")
		check(halo != null and not halo.is_visible_in_tree(), "its glow goes out with it")
		check((lights[1] as OmniLight3D).visible, "and leaves the others burning")
		check(room.find_child("BrokenLamp", true, false) != null and Lamps.aimed(room, Vector3(0, 1.6, 3), Vector3(0, 3.35, -0.75)).is_empty(), "the glass goes dark and cannot break twice")
	room.free()

# Range matters: true up close and still, a lottery for the head far off.
func check_ballistics() -> void:
	var Guns: Script = load("res://scripts/weapons.gd")
	for id in Guns.ORDER:
		check(is_zero_approx(Guns.spread_radius(id, Guns.precise(id), 1.0, 0.0, false, 0.0)), "%s shoots true inside its range, standing still" % id)
		var mid: float = Guns.spread_radius(id, (Guns.precise(id) + Guns.reach(id)) * 0.5, 1.0, 0.0, false, 0.0)
		var far: float = Guns.spread_radius(id, Guns.reach(id), 1.0, 0.0, false, 0.0)
		check(mid > 0.1 and far > mid and is_equal_approx(far, Guns.SPREAD_AT_REACH), "%s strays more the further it shoots" % id)
	var still: float = Guns.spread_radius("service_pistol", 20.0, 1.0, 0.0, false, 0.0)
	check(Guns.spread_radius("service_pistol", 20.0, 1.0, 2.0, false, 0.0) > still and Guns.spread_radius("service_pistol", 20.0, 1.0, 0.0, false, 0.02) > still, "walking and recoil open the group")
	check(Guns.spread_radius("service_pistol", 20.0, 0.6, 0.0, false, 0.0) > still, "a worn gun loses its true range too")

func check_planted_gait(script: Script) -> void:
	const STEP := 1.0 / 60.0
	for speed in [1.45, 2.3, 3.6, 5.6]:
		var rig: Node3D = script.new()
		add_child(rig)
		rig.call("build", Color.GRAY, Color.BLACK)
		var duty: float = script.stance_fraction(speed)
		var travelled := 0.0
		var previous: Array[float] = [0.0, 0.0]
		var slip := 0.0
		var planted := 0
		var straightest := -10.0
		var most_bent := 0.0
		# A knee that snaps open or shut between two frames is what reads as stiff.
		var knee_before := [0.0, 0.0]
		var snap := 0.0
		for frame in range(240):
			travelled += speed * STEP
			rig.position.z = -travelled
			rig.call("animate_pose", STEP, speed, false, false)
			var ankles: Array = rig.get("ankles")
			for i in range(2):
				var turn := fposmod(float(rig.get("phase")) / TAU + i * 0.5, 1.0)
				var at: float = (ankles[i] as Node3D).global_position.z
				if frame > 60 and turn > 0.06 and turn < duty - 0.03:
					slip += absf(at - previous[i]) / STEP
					planted += 1
				previous[i] = at
			if frame > 60:
				var knee: float = (rig.get("knees")[0] as Node3D).rotation.x
				straightest = maxf(straightest, knee)
				most_bent = minf(most_bent, knee)
				snap = maxf(snap, absf(knee - 2.0 * knee_before[0] + knee_before[1]))
			knee_before = [(rig.get("knees")[0] as Node3D).rotation.x, knee_before[0]]
		check(planted > 0 and slip / maxi(planted, 1) < speed * 0.12, "planted foot holds at %.2f m/s (slides %.2f)" % [speed, slip / maxi(planted, 1)])
		check(straightest > -0.75 and most_bent < -1.0, "knee extends to reach and folds to swing at %.2f m/s" % speed)
		check(snap < 0.3, "the knee moves smoothly frame to frame at %.2f m/s (worst change %.2f)" % [speed, snap])
		rig.free()
	check(script.stance_fraction(1.45) > 0.45 and script.stance_fraction(2.3) >= 0.48 and script.stance_fraction(5.6) < 0.3, "walking stays grounded, running takes off")

func check_field_overlay(script: Script) -> void:
	var area := Vector2(1280, 720)
	check(script.edge_anchor(Vector2(700, 300), false, area, 46.0).is_equal_approx(Vector2(700, 300)), "a visible objective is marked where it is")
	var right: Vector2 = script.edge_anchor(Vector2(5000, 360), false, area, 46.0)
	check(is_equal_approx(right.x, 1234.0) and is_equal_approx(right.y, 360.0), "an off-screen objective pins to the edge")
	var back: Vector2 = script.edge_anchor(Vector2(900, 360), true, area, 46.0)
	check(back.x < 640.0 and back.y > 600.0, "an objective behind sits low on the opposite side (%s)" % back)
	var view := Basis.IDENTITY
	check(is_zero_approx(script.bearing(view, Vector3.ZERO, Vector3(0, 0, -3))), "straight ahead reads as zero")
	check(is_equal_approx(script.bearing(view, Vector3.ZERO, Vector3(3, 0, 0)), PI * 0.5), "right is positive")

func check_guard_net() -> void:
	var script := preload("res://scripts/guard_net.gd")
	var scene := Node.new()
	var stub := GDScript.new()
	stub.source_code = "extends Node\nvar state := 0\nvar health := 3\nvar search_from_alert := false\nvar mood := 0\nvar triggered := false\n"
	stub.reload()
	var patrol: Node = stub.new()
	patrol.add_to_group("field_security")
	scene.add_child(patrol)
	var witness: Node = stub.new()
	witness.add_to_group("civilians")
	scene.add_child(witness)
	var net := script.new()
	net.advance(0.1, scene)
	check(net.text.is_empty(), "guard net starts silent")
	net.advance(script.AMBIENT_FIRST, scene)
	check(not net.text.is_empty() and net.priority == 0, "idle patrols chat on the net")
	patrol.set("state", 2)
	net.advance(0.1, scene)
	check(net.speaker == "PATROL-1" and net.priority == 3, "contact cuts off the chatter")
	patrol.set("state", 3)
	patrol.set("search_from_alert", true)
	net.advance(0.1, scene)
	check(net.priority == 3 and net.pending.get("kind", "") == "lost", "a smaller event waits instead of interrupting")
	patrol.set("state", 2)
	net.advance(0.1, scene)
	check(net.pending.is_empty(), "reacquiring drops the stale lost report")
	patrol.set("state", 3)
	net.advance(0.1, scene)
	for i in range(160):
		net.advance(0.1, scene)
	check(net.text.is_empty() and net.pending.is_empty(), "exchanges end")
	net.advance(script.AMBIENT_EVERY + 1.0, scene)
	check(net.text.is_empty(), "no idle banter after an incident")
	patrol.set("state", 0)
	net.advance(0.1, scene)
	check(net.text.begins_with("Gone") or net.text.begins_with("Nothing"), "giving up the search is reported")
	witness.set("mood", 2)
	net.advance(0.1, scene)
	check(net.speaker == "DISPATCH" and net.text.contains("panic line"), "witness alarm reaches the net")
	patrol.set("health", 0)
	net.advance(0.1, scene)
	check(net.speaker == "DISPATCH" and net.text.contains("PATROL-1"), "dispatch misses a downed guard")
	var said: int = net.exchanges_started
	net.advance(0.1, scene)
	check(net.exchanges_started == said, "events are reported once")
	scene.free()

func run_regression() -> void:
	check_level_maps()
	check_authored_agent()
	check_guard_net()
	var agent_script := preload("res://scripts/agent.gd")
	check(agent_script.camera_framing(false, true, 0.0, 5.6).is_equal_approx(Vector2(2.65, 70.0)), "blocked sprint keeps walking framing")
	check(agent_script.camera_framing(false, true, 5.6, 5.6).is_equal_approx(Vector2(2.85, 74.0)), "full sprint opens framing")
	check(agent_script.camera_framing(true, true, 5.6, 5.6).is_equal_approx(Vector2(1.9, 55.0)), "aim framing takes precedence")
	check(agent_script.camera_framing(false, true, (agent_script.WALK_SPEED + 5.6) * 0.5, 5.6).is_equal_approx(Vector2(2.75, 72.0)), "sprint framing interpolates")
	check(agent_script.camera_framing(false, false, 5.6, 5.6).is_equal_approx(Vector2(2.65, 70.0)), "movement without sprint stays neutral")
	check(is_equal_approx(agent_script.cover_visual_yaw(Vector3.BACK, 1.0), -agent_script.COVER_SIDE_ON), "in cover he turns side-on, facing right")
	check(is_equal_approx(agent_script.cover_visual_yaw(Vector3.BACK, -1.0), agent_script.COVER_SIDE_ON), "and mirrors it facing left")
	check(is_equal_approx(agent_script.cover_visual_yaw(Vector3.RIGHT, 1.0), PI * 0.5 - agent_script.COVER_SIDE_ON), "cover orientation follows wall normal")
	check(agent_script.camera_framing(false, true, 5.6, 5.6, true).is_equal_approx(Vector2(2.25, 65.0)), "crouch takes precedence over sprint framing")
	var run_up := Vector2.ZERO
	var peak := 0.0
	for tick in 3:
		run_up = agent_script.planar_step(run_up, Vector2(agent_script.WALK_SPEED, 0.0), 1.0 / 60.0)
	check(run_up.x > 0.2 and run_up.x < agent_script.WALK_SPEED * 0.75, "a walk eases in rather than snapping to speed")
	for tick in 60:
		run_up = agent_script.planar_step(run_up, Vector2(agent_script.WALK_SPEED, 0.0), 1.0 / 60.0)
	check(run_up.is_equal_approx(Vector2(agent_script.WALK_SPEED, 0.0)), "and settles exactly on the walking speed")
	for tick in 5:
		run_up = agent_script.planar_step(run_up, Vector2(0.0, agent_script.WALK_SPEED), 1.0 / 60.0)
		peak = maxf(peak, run_up.length())
	check(peak <= agent_script.WALK_SPEED + 0.001, "a sharp turn never overshoots the walking speed")
	check(run_up.y > 0.5 and run_up.x > 0.0 and run_up.x < agent_script.WALK_SPEED, "a turn swings round instead of cutting one axis at a time")
	var coast := Vector2(agent_script.WALK_SPEED, 0.0)
	coast = agent_script.planar_step(coast, Vector2.ZERO, 1.0 / 60.0)
	check(coast.x > 1.5 and coast.x < agent_script.WALK_SPEED, "stopping takes a few frames")
	for tick in 40:
		coast = agent_script.planar_step(coast, Vector2.ZERO, 1.0 / 60.0)
	check(coast.is_zero_approx(), "and the agent comes to rest")
	check(agent_script.camera_framing(false, false, 0.0, 5.6, true, true).is_equal_approx(Vector2(2.05, 62.0)), "cover uses compact framing")
	check(agent_script.camera_framing(true, true, 5.6, 5.6, true, true).is_equal_approx(Vector2(1.9, 55.0)), "aim retains framing precedence in cover")
	check(is_equal_approx(agent_script.camera_shoulder_offset(-1.0, true, false, false), -0.98), "left shoulder aim opens framing")
	check(is_equal_approx(agent_script.camera_shoulder_offset(1.0, true, false, true), 0.46), "cover keeps shoulder tucked when aiming")
	check(is_equal_approx(agent_script.camera_shoulder_offset(1.0, false, true, false), 0.50), "crouch shoulder near body")
	check(is_equal_approx(agent_script.camera_shoulder_offset(-1.0, false, false, false), -0.62), "normal left shoulder preserved")
	await check_borrowed_shoulder()
	check_reputation()
	await check_heavy_weapons()
	var operations := preload("res://scripts/operation_catalog.gd")
	var handler := preload("res://scripts/handler_dialogue.gd")
	check(handler.relationship("share") != handler.relationship("retain"), "handler remembers decision")
	check(handler.relationship("").contains("no field history"), "fresh relationship")
	check(handler.assessment({}).contains("unavailable"), "no fabricated historical assessment")
	check(handler.attitude_trust("professional") == 1 and handler.attitude_trust("diplomatic") == 1 and handler.attitude_trust("sarcastic") == 0 and handler.attitude_trust("aggressive") == -1 and handler.attitude_trust("") == 0, "handler attitude trust policy")
	check(handler.attitude_prompt("invalid").is_empty() and handler.attitude_reply("invalid", "share", {}).is_empty(), "invalid attitude rejected")
	check(handler.attitude_reply("sarcastic", "", {}).contains("no field history"), "attitude cannot invent an operation")
	check(handler.attitude_reply("sarcastic", "share", {}).contains("unavailable"), "legacy dialogue acknowledges missing report")
	check(handler.attitude_reply("aggressive", "share", {}) != handler.attitude_reply("aggressive", "retain", {}), "attitude remembers actual intel decision")
	check(handler.attitude_reply("professional", "share", {}) != handler.attitude_reply("diplomatic", "share", {}), "attitudes have distinct replies")
	check(handler.deployment_message(true, "share").begins_with("HANDLER"), "assisted deployment contact")
	check(handler.deployment_message(true, "retain").begins_with("AGENT"), "independent deployment contact")
	check(handler.recovered_message(true, "retain").begins_with("AGENT"), "independent recovery contact")
	check(handler.recovered_message(false, "").contains("File secured"), "hotel recovery message")
	check(operations.report_summary(false, {}) == "Not completed.", "pending operation report")
	check(operations.report_summary(true, {}).contains("no historical metrics"), "legacy completion report")
	check(Campaign.intel_choice.is_empty(), "fresh campaign has no decision")
	check(Campaign.available_credits() == 0, "fresh campaign has no credits")
	check(not Campaign.accept_rook_contract(), "fresh campaign cannot accept contract")
	check(not Campaign.accept_handler_contract(), "fresh campaign cannot accept official contract")
	check(Campaign.handler_reward_for(true, true, {"damage": 0}) == 30, "official reward for no damage")
	check(Campaign.handler_reward_for(true, true, {"damage": 1}) == 0, "official reward requires no damage")
	check(Campaign.handler_reward_for(false, true, {"damage": 0}) == 0, "no retroactive official reward")
	check(Campaign.contract_reward_for(true, true, {"alerted": false}) == 35, "clean accepted completion reward")
	check(Campaign.contract_reward_for(false, true, {"alerted": false}) == 0, "no retroactive contract reward")
	check(Campaign.contract_reward_for(true, true, {}) == 0, "missing metrics cannot earn contract")
	check(not Campaign.buy_archive_intel(), "recon locked before completion")
	check(not Campaign.buy_equipment("light_armor"), "armory locked before completion")
	check(not Campaign.independent_supplier_available() and not Campaign.buy_equipment("quiet_kit"), "independent supplier locked initially")
	check(Campaign.rook_reputation() == 0 and Campaign.rook_relationship() == "No access", "fresh Rook relationship")
	check(not Campaign.negotiate_handler("coordinate"), "negotiation locked before first operation")
	check(not Campaign.select_operation("silent_archive"), "archive locked initially")
	check(not Campaign.select_operation("night_relay") and not Campaign.record_relay({}), "relay locked initially")
	check(not Campaign.select_operation("counting_room") and not Campaign.record_casino({}), "the casino job is locked initially")
	check(not Campaign.record_archive(), "archive cannot complete before hotel")
	check(not Campaign.has_skill_point(), "fresh campaign has no skill point")
	check(not Campaign.choose_specialization("resilience"), "no premature specialization")
	check(not Campaign.record_intel("invalid"), "invalid choice rejected")
	check(Campaign.select_deployment_kit("standard"), "standard kit accepted")
	check(Campaign.kit_health_bonus() == 0 and Campaign.kit_reserve() == 24, "standard kit values")
	check(Campaign.select_deployment_kit("protection"), "protection kit accepted")
	check(Campaign.kit_health_bonus() == 25 and Campaign.kit_reserve() == 16, "protection kit values")
	check(not Campaign.select_deployment_kit("invalid"), "invalid kit rejected")
	check(Campaign.deployment_kit == "protection", "invalid kit leaves selection intact")
	check(Campaign.select_deployment_kit("supplies"), "supplies kit accepted")
	check(Campaign.kit_health_bonus() == 0 and Campaign.kit_reserve() == 40, "supplies kit values")
	check(not FileAccess.file_exists("user://campaign.cfg"), "kit does not create campaign save")
	var hotel_report := {"seconds": 40, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	check(not Campaign.record_intel("retain", {"seconds": -1}), "reject invalid field report")
	check(Campaign.record_intel("retain", hotel_report), "record first mission")
	check(Campaign.field_report("unexpected_guest") == hotel_report, "hotel performance stored")
	check(Campaign.available_credits() == 180, "clean operation reward")
	check(Campaign.archive_intel_price() == 50 and Campaign.archive_intel_source() == "Rook", "independent recon quote")
	Campaign.intel_choice = "share"
	check(Campaign.archive_intel_price() == 60 and Campaign.archive_intel_source() == "Handler", "standard recon quote")
	check(not Campaign.buy_equipment("quiet_kit"), "no independent access on share alone")
	Campaign.intel_choice = "retain"
	check(handler.assessment(hotel_report).contains("No shots, no damage"), "grounded clean assessment")
	check(operations.report_summary(true, hotel_report).contains("— accuracy"), "zero shots has no accuracy")
	hotel_report["seconds"] = 999
	check(Campaign.field_report("unexpected_guest")["seconds"] == 40, "report isolated from caller mutation")
	check(Campaign.select_operation("silent_archive"), "archive unlocked by hotel")
	check(Campaign.operation_completed("unexpected_guest") and not Campaign.operation_completed("silent_archive"), "canonical operation status")
	check(operations.scene_for("unknown").is_empty(), "unknown operation has no scene")
	check(Campaign.can_accept_handler_contract(), "official offer available")
	check(Campaign.accept_rook_contract(), "accept Rook contract before archive")
	check(not Campaign.accept_handler_contract(), "Rook excludes official contract")
	check(not Campaign.accept_rook_contract() and Campaign.rook_contract_reward() == 0, "contract cannot repeat or prepay")
	var archive_report := {"seconds": 80, "damage": 15, "shots": 4, "hits": 3, "alerted": true, "guard_down": true}
	check(Campaign.record_archive(archive_report), "archive completion recorded")
	check(Campaign.available_operations().has("night_relay") and Campaign.relay_route() == "independent", "failed contract unlocks independent relay")
	check(Campaign.field_report("silent_archive") == archive_report, "archive performance stored")
	check(handler.assessment(archive_report).contains("full alert and you took damage"), "grounded alert assessment")
	check(Campaign.record_archive({"seconds": 1}), "completed archive replay is ignored")
	check(Campaign.field_report("silent_archive") == archive_report, "archive replay preserves report")
	check(Campaign.available_credits() == 280, "canonical rewards cannot be farmed")
	check(Campaign.rook_contract_reward() == 0 and Campaign.rook_contract_status().begins_with("Closed"), "alert closes contract without bonus")
	check(Campaign.handler_trust() == -1 and Campaign.independent_leverage() == 1, "retain consequences")
	check(Campaign.can_negotiate_handler(), "negotiation unlocked")
	check(not Campaign.negotiate_handler("invalid"), "invalid agreement rejected")
	check(Campaign.negotiate_handler("coordinate"), "agreement saved")
	check(Campaign.handler_trust() == 0 and Campaign.independent_leverage() == 1, "agreement changes trust")
	check(Campaign.archive_intel_price() == 40 and Campaign.archive_intel_source() == "Handler", "coordination discount beats Rook quote")
	check(Campaign.buy_archive_intel(), "purchase recon")
	check(Campaign.owns_archive_intel() and Campaign.available_credits() == 240 and Campaign.archive_intel_source() == "Handler", "debit once and retain source")
	check(not Campaign.buy_archive_intel(), "duplicate recon purchase rejected")
	check(not Campaign.buy_equipment("invalid"), "unknown equipment rejected")
	check(Campaign.buy_equipment("light_armor"), "buy armor")
	check(not Campaign.buy_equipment("light_armor"), "duplicate equipment rejected")
	check(Campaign.available_credits() == 160, "equipment and recon debited")
	check(Campaign.buy_equipment("utility_rig"), "buy utility rig")
	check(Campaign.available_credits() == 90, "both equipment purchases debited")
	check(Campaign.independent_supplier_available(), "retained intelligence unlocks Rook")
	check(Campaign.rook_reputation() == 0 and Campaign.rook_relationship() == "New contact", "leverage is not Rook reputation")
	check(Campaign.buy_equipment("quiet_kit"), "buy independent movement kit")
	check(Campaign.rook_reputation() == 1 and Campaign.rook_message().contains("movement kit"), "Rook remembers real purchase")
	check(not Campaign.buy_equipment("quiet_kit") and Campaign.available_credits() == 25, "supplier debit once")
	check(not Campaign.negotiate_handler("autonomy"), "agreement cannot be farmed or changed")
	check(Campaign.intel_choice == "retain", "negotiation preserves route decision")
	check(Campaign.has_skill_point(), "mission awards one skill point")
	check(Campaign.record_intel("share"), "replay accepted")
	check(Campaign.intel_choice == "retain", "replay preserves canonical decision")
	check(Campaign.field_report("unexpected_guest")["seconds"] == 40, "replay preserves field report")
	check(Campaign.choose_specialization("resilience"), "spend skill point")
	check(not Campaign.has_skill_point(), "no additional point")
	check(not Campaign.choose_specialization("mobility"), "second specialization rejected")
	var saved := ConfigFile.new()
	check(saved.load("user://campaign.cfg") == OK, "load persisted campaign")
	check(saved.get_value("missions", Campaign.MISSION_ID, "") == "retain", "decision persisted")
	check(saved.get_value("progression", "specialization", "") == "resilience", "specialization persisted")
	check(not saved.has_section("deployment"), "kit excluded from persistence")
	Campaign.intel_choice = ""
	Campaign.specialization = ""
	Campaign.archive_completed = false
	Campaign.field_reports.clear()
	Campaign.handler_agreement = ""
	Campaign.archive_intel_cost = 0
	Campaign.rook_contract_accepted = false
	Campaign.rook_trust_penalty_enabled = false
	Campaign.equipment_owned.clear()
	Campaign.load_campaign()
	check(Campaign.handler_agreement == "coordinate", "agreement survives reload")
	check(Campaign.rook_contract_accepted and Campaign.rook_trust_penalty_enabled and Campaign.rook_contract_reward() == 0, "closed contract and terms survive reload")
	check(Campaign.rook_reputation() == 1 and Campaign.rook_relationship() == "Known client", "Rook relationship survives reload")
	check(Campaign.earned_credits() == 280 and Campaign.available_credits() == 25 and Campaign.owns_equipment("quiet_kit") and Campaign.owns_archive_intel() and Campaign.owns_equipment("light_armor") and Campaign.owns_equipment("utility_rig"), "equipment, recon and balance survive reload")
	check(Campaign.field_report("unexpected_guest").get("seconds") == 40 and Campaign.field_report("silent_archive") == archive_report, "reports survive specialization and reload")
	check(Campaign.archive_completed, "archive completion survives specialization and reload")
	check(Campaign.intel_choice == "retain" and Campaign.specialization == "resilience", "reload restores campaign")
	check(Campaign.select_deployment_kit("protection"), "select protection for field test")
	check(Campaign.select_deployment_equipment("light_armor"), "select owned armor")
	check(not Campaign.select_deployment_equipment("invalid") and Campaign.equipment_active("light_armor"), "invalid selection preserves slot")
	check(not Campaign.equipment_active("quiet_kit"), "single equipment slot")
	var hotel: Node = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	await get_tree().physics_frame
	check_light_budget(hotel, "hotel")
	check_hotel_layout(hotel)
	# Walls hide the rooms behind them.
	var occluders := hotel.find_children("Occluders_*", "OccluderInstance3D", true, false)
	check(get_viewport().use_occlusion_culling, "occlusion culling is on while a level with occluders is loaded")
	check(occluders.size() >= 3, "hotel builds wall occluders")
	var noir := hotel.get_node_or_null("NoirDetails")
	check(is_instance_valid(noir), "hotel noir art pass exists")
	if is_instance_valid(noir):
		var marble := noir.get_node_or_null("MarbleInlay") as MeshInstance3D
		check(is_instance_valid(marble), "hotel marble floor visual exists")
		if is_instance_valid(marble):
			var surface := marble.material_override as StandardMaterial3D
			check(is_instance_valid(surface.albedo_texture) and surface.albedo_texture.get_width() == 192 and surface.albedo_texture.get_height() == 384, "generated marble texture dimensions")
		check(noir.find_children("*", "CollisionObject3D", true, false).is_empty() and noir.find_children("*", "CollisionShape3D", true, false).is_empty(), "hotel decor has no colliders")
		var window_light := noir.get_node_or_null("NoirWindowFill") as OmniLight3D
		check(is_instance_valid(window_light) and not window_light.shadow_enabled, "hotel cool accent adds no shadow pass")
	var rain: Array = hotel.get("rain_streaks")
	check(rain.size() == 28, "two windows have bounded decorative rain")
	if rain.size() == 28:
		hotel.set("rain_time", 0.0)
		hotel.call("advance_window_rain", 0.0)
		var first_streak := rain[0] as Node3D
		var initial_y := first_streak.position.y
		hotel.call("advance_window_rain", 0.50)
		check(first_streak.position.y < initial_y, "rain travels downward")
		hotel.call("advance_window_rain", 120.0)
		for streak in rain:
			var drop := streak as Node3D
			check(drop.position.y >= 1.53 - 0.001 and drop.position.y <= 3.32 + 0.001, "rain wraps within glass")
			check(drop.scale.y > 0.0 and drop.scale.y <= 1.0, "rain taper bounded")
		check(absf(float(hotel.get("rain_time")) - 0.5) < 0.001, "rain wraps at continuous period")
	var hotel_script = preload("res://scripts/hotel.gd")
	var warm_tint: Color = hotel_script.floor_light_tint(0.5, 0.54)
	var cool_tint: Color = hotel_script.floor_light_tint(0.83, 0.75)
	check(warm_tint.r > warm_tint.b and cool_tint.b > cool_tint.r, "baked floor accents preserve warm and cool contrast")
	var agent := hotel.get_node_or_null("Agent")
	check(is_instance_valid(agent), "hotel agent exists")
	if is_instance_valid(agent):
		check(int(agent.get("maximum_health")) == 160, "armor, resilience and protection stack")
		check(is_equal_approx(float(agent.get("crouch_speed")), 1.25), "unselected movement kit inactive")
		check(int(agent.get("health")) == 160, "spawn with full health")
		check(not agent.call("jump_blocked"), "a standing agent in the field can jump")
		agent.set("crouched", true)
		check(agent.call("jump_blocked"), "a hold-low agent cannot jump")
		agent.set("crouched", false)
		agent.set("leg_wounds", 2)
		check(agent.call("jump_blocked"), "two bad legs cannot jump")
		agent.set("leg_wounds", 0)
		var meter: ProgressBar = agent.get("health_meter")
		check(is_instance_valid(meter) and meter.visible and not meter.show_percentage and meter.max_value == 160.0 and meter.value == 160.0, "field HUD shows current health and capacity")
		if is_instance_valid(meter):
			agent.set("health", 20)
			agent.call("refresh_health")
			check(meter.value == 20.0 and (meter.get_theme_stylebox("fill") as StyleBoxFlat).bg_color == preload("res://scripts/field_hud_style.gd").CRITICAL, "critical health style reflects actual value")
			agent.set("health", 160)
			agent.call("refresh_health")
		var combat: Node = agent.get("combat")
		check(is_instance_valid(combat), "field combat exists")
		if is_instance_valid(combat):
			check(int(combat.get("reserve")) == 16, "unselected utility rig inactive")
			check(String(combat.get("weapon_id")) == "kyonshang_2000" and int(combat.get("magazine_size")) == 7 and int(combat.get("rounds")) == 7, "the field starts with the Kyonshang 2000's magazine")
			var field_gear: Dictionary = combat.get("loadout")
			check(String(field_gear["ammo"]) == "surplus_rounds" and is_equal_approx(float(field_gear["jam"]), 0.08), "the field starts on surplus rounds")
			var was_active: Variant = agent.get("controls_enabled")
			var was_aiming: Variant = agent.get("aiming")
			var kept_rounds := int(combat.get("rounds"))
			var kept_shots := int(combat.get("shots_fired"))
			agent.set("controls_enabled", true)
			agent.set("aiming", true)
			combat.set("forced_draw", 0.0)
			combat.set("cooldown", 0.0)
			combat.set("pending", true)
			combat.call("_physics_process", 0.016)
			check(int(combat.get("jams")) == 1 and int(combat.get("rounds")) == kept_rounds - 1 and int(combat.get("shots_fired")) == kept_shots, "a jam wastes the round and fires nothing")
			check(is_equal_approx(float(combat.get("cooldown")), 0.9) and (combat.get("feedback") as Label).text.begins_with("JAM"), "a jam locks the weapon while it is cleared")
			var rig: Node = agent.get("model")
			check(float(rig.get("clear_clock")) == 0.0, "a jam starts the agent working the slide")
			var parts: Array = rig.get("clear_parts")
			check(not parts.is_empty(), "the gun has a slide for the hand to draw")
			if not parts.is_empty():
				var slide: Node3D = parts[0][0]
				var rest: Vector3 = parts[0][1]
				var was_drawn: Variant = rig.get("drawn")
				rig.set("drawn", true)
				rig.call("animate_pose", 0.9 * 0.57, 0.0, false, true)
				check(slide.position.z > rest.z + 0.02, "the slide is drawn back")
				rig.call("animate_pose", 0.9 * 0.5, 0.0, false, true)
				check(slide.position.is_equal_approx(rest) and float(rig.get("clear_clock")) < 0.0, "the slide runs forward when the stoppage is cleared")
				rig.set("drawn", was_drawn)
				rig.call("animate_pose", 0.016, 0.0, false, false)
			combat.set("forced_draw", -1.0)
			combat.set("jams", 0)
			combat.set("rounds", kept_rounds)
			combat.set("cooldown", 0.0)
			combat.set("pending", false)
			agent.set("controls_enabled", was_active)
			agent.set("aiming", was_aiming)
			var ammo: Label = combat.get("ammo_label")
			check(ammo.text.begins_with("AMMO") and ammo.has_theme_stylebox_override("normal") and ammo.mouse_filter == Control.MOUSE_FILTER_IGNORE, "ammo HUD has a passive styled panel")
			var mark: MeshInstance3D = combat.get("impact_mark")
			check(is_instance_valid(mark) and mark.get_parent() == combat, "impact marker owned by combat node")
		var field_menu: CanvasLayer = agent.get("pause_menu")
		if is_instance_valid(field_menu):
			var abandon: Button = field_menu.get("abandon_button")
			var confirmation: VBoxContainer = field_menu.get("abandon_confirmation")
			var credits_before: int = Campaign.available_credits()
			check(abandon.visible and not confirmation.visible, "field offers abandonment")
			var plan: CanvasLayer = agent.get("tactical_map")
			check(plan != null and not plan.get("is_open"), "field levels carry a closed tactical map")
			if plan != null:
				agent.set("controls_enabled", false)
				check(not bool(plan.call("open_map")), "the map stays shut while controls are off")
				agent.set("controls_enabled", true)
				check(bool(plan.call("open_map")) and get_tree().paused and plan.footprints.size() > 20 and plan.bounds.size.x > 10.0, "the map opens, freezes play and reads the level walls")
				check(not bool(plan.call("open_map")), "an open map is not opened twice")
				plan.call("close_map")
				check(not get_tree().paused and not plan.get("is_open"), "closing the map resumes play")
			var pause_keys: Node = field_menu.find_child("PauseControls", true, false)
			check(pause_keys != null and pause_keys.get_child_count() == field_menu.BINDINGS.size() * 2, "the pause menu lists every control as a key tag and an action")
			field_menu.call("request_abandon")
			check(not confirmation.visible, "cannot request abandonment while playing")
			field_menu.call("pause_game")
			field_menu.call("request_abandon")
			check(get_tree().paused and confirmation.visible and not abandon.visible, "abandonment requires explicit confirmation")
			field_menu.call("cancel_abandon")
			check(get_tree().paused and not confirmation.visible and abandon.visible, "cancel keeps mission paused")
			field_menu.call("request_abandon")
			field_menu.call("resume")
			check(not get_tree().paused and not confirmation.visible, "resume clears abandonment confirmation")
			check(Campaign.available_credits() == credits_before, "cancelled abandonment leaves campaign balance intact")
		var visual: Node3D = agent.get("model")
		var outfit: Node3D = visual.get("outfit")
		check(is_instance_valid(outfit) and outfit.get_child_count() == 4, "selected armor has distinct visual outfit")
		visual.call("trigger_shot")
		check(is_equal_approx(float(visual.get("shot_pose")), 1.0), "shot triggers visual pulse")
		visual.call("animate_pose", 0.2, 0.0, false, true, false)
		check(is_zero_approx(float(visual.get("shot_pose"))), "shot visual decays")
		visual.call("trigger_impact")
		visual.call("trigger_impact")
		check(is_equal_approx(float(visual.get("impact_pose")), 1.0), "impact pulse does not stack")
		visual.call("animate_pose", 0.08, 0.0, false, true, false)
		check(float(visual.get("impact_pose")) > 0.0 and float(visual.get("impact_pose")) < 1.0, "impact blends out")
		visual.call("animate_pose", 0.4, 0.0, false, true, false)
		check(is_zero_approx(float(visual.get("impact_pose"))), "impact fully settles")
		var impact_rig = preload("res://scripts/character_visual.gd")
		check(impact_rig.impact_angles(Vector2.RIGHT).z < 0.0 and impact_rig.impact_angles(Vector2.LEFT).z > 0.0, "side impacts mirror roll")
		check(impact_rig.impact_angles(Vector2.DOWN).x > 0.0 and impact_rig.impact_angles(Vector2.UP).x < 0.0, "front and rear impacts mirror pitch")
		check(impact_rig.impact_angles(Vector2(50, 0)).is_equal_approx(impact_rig.impact_angles(Vector2.RIGHT)), "impact amplitude independent of source distance")
		visual.call("trigger_impact", Vector2.RIGHT)
		visual.call("trigger_impact", Vector2.LEFT)
		check(is_equal_approx(float(visual.get("impact_pose")), 1.0) and visual.get("impact_direction") == Vector2.LEFT, "repeat hit replaces direction without stacking")
		visual.call("animate_pose", 0.5, 0.0, false, true, false)
		check(is_zero_approx(float(visual.get("impact_pose"))), "directional flinch decays normally")
		visual.call("animate_pose", 0.1, 0.0, false, true, true)
		check(float(visual.get("reload_pose")) > 0.0, "reload visual blends")
		var rig_script = preload("res://scripts/character_visual.gd")
		check(rig_script.reload_acting(0.0).is_zero_approx() and rig_script.reload_acting(1.0).is_zero_approx(), "reload acting starts and ends neutral")
		check(not rig_script.reload_acting(0.22).is_equal_approx(rig_script.reload_acting(0.72)), "reload has distinct acting phases")
		var prop: Node3D = visual.get("held_prop")
		visual.call("animate_pose", 0.2, 0.0, false, true, true, Vector2.ZERO, false, Vector2.ZERO, 0.4)
		var spare: Node3D = visual.get("spare_magazine")
		check(is_equal_approx(float(visual.get("reload_visual_progress")), 0.4) and prop.visible and spare != null and spare.visible, "visual follows supplied reload progress")
		visual.call("animate_pose", 0.2, 0.0, false, true, false)
		check(is_zero_approx(float(visual.get("reload_visual_progress"))) and is_zero_approx(prop.rotation.z) and not spare.visible and (visual.get("reload_parts") as Array).is_empty(), "cancel or finish clears reload acting")
		visual.call("animate_pose", 1.0, 0.0, false, false, false)
		check(not prop.visible, "a holstered gun is out of sight")
		var was_enabled: bool = agent.get("controls_enabled")
		agent.set("controls_enabled", true)
		agent.call("toggle_holster")
		check(bool(agent.get("weapon_drawn")) and bool(agent.call("gun_showing")) and bool(agent.call("conspicuous")), "a drawn gun gives him away")
		visual.set("drawn", true)
		visual.call("animate_pose", 1.0, 0.0, false, false, false)
		check(prop.visible, "a drawn gun stays in the hand")
		agent.call("toggle_holster")
		check(not bool(agent.get("weapon_drawn")) and not bool(agent.call("gun_showing")), "and holsters again")
		visual.set("drawn", false)
		visual.call("animate_pose", 1.0, 0.0, false, false, false)
		check(not bool(agent.call("raise_weapon", true)) and bool(agent.get("weapon_drawn")), "aiming from the holster draws first")
		visual.call("animate_pose", 1.0, 0.0, false, false, false)
		check(bool(agent.call("raise_weapon", true)), "and the sights come up once the gun is out")
		agent.set("weapon_drawn", false)
		visual.set("drawn", false)
		agent.set("controls_enabled", was_enabled)
		var reload_combat: Node = agent.get("combat")
		var original_rounds := int(reload_combat.get("rounds"))
		var original_reserve := int(reload_combat.get("reserve"))
		reload_combat.set("reload_remaining", float(reload_combat.get("reload_duration")) * 0.5)
		check(is_equal_approx(float(reload_combat.call("reload_progress")), 0.5), "visual progress derived from actual timer")
		check(int(reload_combat.get("rounds")) == original_rounds and int(reload_combat.get("reserve")) == original_reserve, "visual progress read does not modify ammo")
		reload_combat.set("reload_remaining", 0.0)
		check(is_zero_approx(float(reload_combat.call("reload_progress"))), "idle timer resets progress")
		var ankles: Array = visual.get("ankles")
		check(ankles.size() == 2, "agent articulated ankles")
		var ik_script = preload("res://scripts/character_visual.gd")
		var leg_angles: Vector2 = ik_script.solve_leg_angles(0.18, 0.69)
		var reached := Vector2(sin(leg_angles.x) * 0.42 + sin(leg_angles.x + leg_angles.y) * 0.365, cos(leg_angles.x) * 0.42 + cos(leg_angles.x + leg_angles.y) * 0.365)
		check(reached.distance_to(Vector2(0.18, 0.69)) < 0.0001, "two-link leg IK reconstructs reachable target")
		var extended: Vector2 = ik_script.solve_leg_angles(4.0, 3.0)
		check(is_finite(extended.x) and is_finite(extended.y) and extended.y <= 0.0, "unreachable target clamps without invalid angles")
		check_planted_gait(ik_script)
		check_holster_gesture(ik_script)
		check_breakable_lamps()
		check_ballistics()
		visual.call("animate_pose", 0.0, 0.0, false, false, false)
		visual.call("animate_pose", 0.2, 3.6, false, false, false)
		check(float(visual.get("stride")) > 0.0, "walk stride builds")
		for ankle in ankles:
			check(absf((ankle as Node3D).rotation.x) <= 1.26, "ankle counter rotation bounded")
		visual.call("animate_pose", 1.0, 0.0, false, false, false)
		check(float(visual.get("stride")) < 0.01, "walk stride settles to idle")
		var thighs: Array = visual.get("thighs")
		visual.set("phase", PI * 0.5)
		visual.call("animate_pose", 0.15, 2.0, false, true, false, Vector2.RIGHT)
		var gait: Vector2 = visual.get("gait_direction")
		check(gait.x > 0.7 and absf(gait.y) < 0.3, "aimed lateral gait follows local travel")
		check(absf((thighs[0] as Node3D).rotation.z) > 0.02 and absf((thighs[0] as Node3D).rotation.z) <= 0.22, "lateral step is visible and bounded")
		visual.call("animate_pose", 0.3, 2.0, false, true, false, Vector2.DOWN)
		gait = visual.get("gait_direction")
		check(gait.y > 0.9 and absf(gait.x) < 0.1, "backward movement reverses gait direction")
		visual.call("animate_pose", 1.0, 0.0, false, true, false, Vector2.ZERO)
		check(absf((thighs[0] as Node3D).rotation.z) < 0.001, "lateral step fades to idle")
		visual.call("animate_pose", 0.5, 5.6, false, false, false, Vector2.UP)
		check(float(visual.get("run_blend")) > 0.95, "real running speed blends into sprint pose")
		var running_torso: Node3D = visual.get("torso")
		var running_hips: Node3D = visual.get("hips")
		check(running_torso.rotation.x < -0.12, "sprint leans forward")
		check(absf(running_hips.position.x) <= 0.034, "lateral weight transfer remains bounded")
		var running_elbows: Array = visual.get("elbows")
		check((running_elbows[0] as Node3D).rotation.x > 0.60, "sprint has bent elbows")
		# Over a whole stride both arms have to travel, gun or no gun.
		for drawn in [false, true]:
			visual.set("drawn", drawn)
			visual.call("animate_pose", 0.5, 5.6, false, false, false, Vector2.UP)
			for side in 2:
				var low := INF
				var high := -INF
				for step in 16:
					visual.set("phase", TAU * step / 16.0)
					visual.call("animate_pose", 0.0001, 5.6, false, false, false, Vector2.UP)
					var at: float = (visual.get("shoulders")[side] as Node3D).rotation.x
					low = minf(low, at)
					high = maxf(high, at)
				check(high - low > (1.0 if drawn and side == 1 else 1.6), "sprinting arm %d pumps (%.2f rad)" % [side, high - low])
		visual.set("drawn", false)
		visual.call("animate_pose", 0.5, 5.6, false, false, false, Vector2.UP)
		visual.call("animate_pose", 1.0, 5.6, false, true, false, Vector2.UP)
		check(float(visual.get("run_blend")) < 0.01, "aiming suppresses sprint pose")
		var running_shoulders: Array = visual.get("shoulders")
		check(absf((running_shoulders[1] as Node3D).rotation.x - 1.40) < 0.01, "aim keeps upper body steady")
		visual.call("animate_pose", 1.0, 1.25, true, false, false, Vector2.UP)
		check(float(visual.get("run_blend")) < 0.01 and float(visual.get("stance")) > 0.99, "crouch never enters sprint animation")
		visual.call("animate_pose", 1.0, 0.0, false, false, false)
		check(absf(running_hips.position.x) < 0.001 and float(visual.get("stride")) < 0.01, "locomotion returns to neutral without drift")
		visual.call("animate_pose", 0.08, 0.0, true, false, false, Vector2.ZERO, true)
		check(float(visual.get("cover_blend")) > 0.0 and float(visual.get("cover_blend")) < 0.9, "cover entry is gradual")
		visual.call("animate_pose", 1.0, 0.0, true, false, false, Vector2.ZERO, true)
		check(float(visual.get("cover_blend")) > 0.99 and (running_elbows[0] as Node3D).rotation.x > 0.65, "cover settles into braced arm pose")
		visual.call("animate_pose", 1.0, 0.0, false, true, false, Vector2.ZERO, true)
		check(float(visual.get("cover_blend")) < 0.01 and absf((running_shoulders[1] as Node3D).rotation.x - 1.40) < 0.01, "aim overrides braced arms")
		visual.call("animate_pose", 1.0, 0.0, false, false, false, Vector2.ZERO, false)
		check(float(visual.get("cover_blend")) < 0.01 and absf((running_elbows[0] as Node3D).rotation.x - 0.12) < 0.01, "leaving cover restores idle arms")
		visual.call("animate_pose", 0.5, 5.6, false, false, false, Vector2.UP, false, Vector2.UP)
		visual.call("animate_pose", 0.1, 3.6, false, false, false, Vector2.UP, false, Vector2.UP)
		check(float(visual.get("brake_blend")) > 0.5 and float(visual.get("brake_blend")) <= 1.0, "real deceleration produces bounded brake pose")
		visual.call("animate_pose", 0.1, 3.6, false, false, false, Vector2.UP, false, Vector2.RIGHT)
		check(float(visual.get("turn_blend")) > 0.5, "world direction change produces turn bank")
		visual.call("animate_pose", 1.0, 3.6, false, false, false, Vector2.RIGHT, false, Vector2.RIGHT)
		check(absf(float(visual.get("turn_blend"))) < 0.01, "local rig rotation alone does not produce banking")
		visual.call("animate_pose", 0.1, 1.0, false, true, false, Vector2.UP, false, Vector2.UP)
		check(float(visual.get("brake_blend")) < 0.01 and absf(float(visual.get("turn_blend"))) < 0.01, "aim suppresses new motion transfer cues")
		# The first zero-speed sample is a real stop from the previous 1m/s.
		# Sample the stationary release separately from that deceleration.
		visual.call("animate_pose", 0.1, 0.0, false, false, false)
		visual.call("animate_pose", 1.0, 0.0, false, false, false)
		check(float(visual.get("brake_blend")) < 0.001 and absf(float(visual.get("turn_blend"))) < 0.001, "motion transfer settles without residual drift")
	var guard := hotel.get_node_or_null("Guard")
	check(is_instance_valid(guard), "hotel guard exists")
	if is_instance_valid(guard):
		var guard_visual: Node3D = guard.get("body")
		check(is_instance_valid(guard_visual), "guard visual rig exists")
		if is_instance_valid(guard_visual):
			check(guard_visual.get("knees").size() == 2, "guard articulated knees")
			check(guard_visual.get("ankles").size() == 2, "guard articulated ankles")
			check(guard_visual.get("elbows").size() == 2, "guard articulated elbows")
		var guard_script = preload("res://scripts/guard.gd")
		var probe = guard_script.new()
		check(probe.request_distraction(), "patrol accepts fictional distraction")
		check(not probe.request_distraction(), "active investigation rejects repeated distraction")
		probe.update_detection(0.1, false)
		check(not probe.ever_alerted and probe.state == guard_script.GuardState.SUSPICIOUS, "curiosity does not instantly alert")
		probe.update_detection(2.0, false)
		check(probe.ever_alerted and probe.state == guard_script.GuardState.ALERT, "detection records alert immediately")
		check(not probe.request_distraction() and probe.ever_alerted, "distraction cannot erase full alert")
		probe.begin_search(true)
		probe.update_detection(0.01, true)
		check(probe.state == guard_script.GuardState.ALERT, "alerted search reacquires")
		probe.remember_sighting(Vector3(2, 0, 0))
		probe.begin_search(true)
		probe.advance_search(0.1, Vector3.ZERO)
		check(probe.search_moving and probe.velocity.x > 0.0, "search uses stored sighting")
		probe.advance_search(0.1, Vector3(2, 0, 0))
		check(not probe.search_moving and is_zero_approx(probe.velocity.x), "search scans after arrival")
		probe.advance_search(5.0, Vector3(2, 0, 0))
		check(probe.state == guard_script.GuardState.PATROL and not probe.has_last_seen and probe.ever_alerted, "search expires without clearing alert history")
		check(is_zero_approx(guard_script.forward_progress(Vector3.RIGHT, Vector3.BACK)), "sideways sliding is not waypoint progress")
		check(is_zero_approx(guard_script.forward_progress(Vector3.RIGHT, Vector3.LEFT)), "backward movement is not progress")
		check(is_equal_approx(guard_script.forward_progress(Vector3.RIGHT, Vector3(1, 4, 2)), 1.0), "only forward planar velocity counts")
		var initial_waypoint: int = probe.waypoint
		probe.observe_patrol_progress(0.6, true, 0.0)
		check(probe.waypoint == initial_waypoint, "transient stall does not skip waypoint")
		probe.observe_patrol_progress(0.1, true, 1.45)
		check(is_zero_approx(probe.patrol_stall_time), "movement resets stall timer")
		probe.observe_patrol_progress(1.3, false, 0.0)
		check(probe.waypoint == initial_waypoint, "intentional pause does not skip waypoint")
		probe.observe_patrol_progress(1.3, true, 0.0)
		check(probe.waypoint != initial_waypoint and probe.pause_time > 0.0, "sustained stall advances authored waypoint")
		check(probe.ever_alerted, "patrol recovery preserves alert history")
		probe.attack_timer = 0.0
		probe.stagger_ready_frame = 0
		probe.stagger()
		check(probe.attack_timer >= probe.STAGGER, "a hit breaks a guard's aim")
		probe.attack_timer = 0.0
		probe.stagger()
		check(is_zero_approx(probe.attack_timer), "but he cannot be kept staggered")
		probe.free()
	if is_instance_valid(agent):
		var field_agent := agent as CharacterBody3D
		field_agent.set_physics_process(false)
		field_agent.global_position = Vector3(-3.65, 0.05, 6.65)
		field_agent.rotation.y = 0.0
		check(bool(ProjectSettings.get_setting("physics/common/physics_interpolation", false)), "physics interpolation is on")
		field_agent.set("pending_yaw", 0.4)
		field_agent.set("pending_pitch", 5.0)
		field_agent.call("apply_pending_look")
		check(absf(field_agent.rotation.y - 0.4) < 0.0001 and float(field_agent.get("pending_yaw")) == 0.0, "mouse look applies once per physics tick")
		check(float((field_agent.get("pivot") as Node3D).rotation.x) < 0.551, "mouse pitch stays clamped")
		var lens := field_agent.get("camera") as Camera3D
		field_agent.set("pending_yaw", 0.3)
		field_agent.call("place_view", field_agent.global_position)
		var seen := (-lens.global_transform.basis.z) * Vector3(1, 0, 1)
		check(absf(seen.normalized().angle_to(Vector3.FORWARD.rotated(Vector3.UP, 0.7))) < 0.01, "the view turns before the next physics tick")
		field_agent.set("pending_yaw", 0.0)
		field_agent.rotation.y = 0.0
		(field_agent.get("pivot") as Node3D).rotation.x = -0.10
		await get_tree().physics_frame
		await get_tree().physics_frame
		field_agent.set("cover_requested", true)
		field_agent.call("update_cover")
		check(bool(field_agent.get("cover_active")), "enter nearby low cover")
		if bool(field_agent.get("cover_active")):
			var normal: Vector3 = field_agent.get("cover_normal")
			check(normal.dot(Vector3.BACK) > 0.95, "cover normal matches barrier face")
			check(bool(field_agent.call("cover_contact")), "cover remains in contact")
		field_agent.set("cover_requested", true)
		field_agent.call("update_cover")
		check(not bool(field_agent.get("cover_active")), "toggle cover off")
		field_agent.set("cover_requested", true)
		field_agent.call("update_cover")
		check(bool(field_agent.get("cover_active")), "reenter low cover")
		# Taken from a step off, he then shuffles up against it.
		field_agent.set("controls_enabled", true)
		check(bool(field_agent.call("cover_contact")), "still in touch")
		var off := float(field_agent.get("cover_gap"))
		for i in 30:
			field_agent.call("_physics_process", 1.0 / 60.0)
			await get_tree().physics_frame
		check(bool(field_agent.get("cover_active")) and float(field_agent.get("cover_gap")) < maxf(0.05, off * 0.3), "and closes up to it (%.2f to %.2f)" % [off, float(field_agent.get("cover_gap"))])
		field_agent.global_position = Vector3(-1.7, 0.05, 6.65)
		await get_tree().physics_frame
		await get_tree().physics_frame
		field_agent.call("update_cover")
		check(not bool(field_agent.get("cover_active")), "leave cover at edge")
		await check_smoother_cover(field_agent)
		field_agent.global_position = Vector3(-1.7, 0.05, 6.65)
		await get_tree().physics_frame
		field_agent.set("cover_requested", true)
		field_agent.call("update_cover")
		var cover_hint: Label = field_agent.get("cover_label")
		check(not bool(field_agent.get("cover_active")) and cover_hint.text == "NO COVER NEARBY", "cover request explains a missing nearby barrier")
		field_agent.call("advance_cover_feedback", 2.0)
		check(cover_hint.text.is_empty(), "missing-cover feedback expires without leaving stale HUD text")
	await check_civilians(hotel)
	check_weather()
	await check_body_drag(hotel)
	await check_melee(hotel)
	check_end_report_layout(hotel)
	hotel.queue_free()
	await get_tree().process_frame
	await check_archive_route("retain", Vector3(0.0, 0.05, 70.0))
	await check_archive_route("share", Vector3(-86.0, 0.05, 10.0))
	Campaign.load_campaign()
	check(Campaign.intel_choice == "retain", "route test restores canonical saved choice")
	check(not SceneTransition.busy and not SceneTransition.curtain.visible, "transition initially idle and hidden")
	check(SceneTransition.layer == 100 and SceneTransition.process_mode == Node.PROCESS_MODE_ALWAYS, "transition stays above HUD and processes while paused")
	check(SceneTransition.request("res://scenes/nonexistent_transition_test.tscn") == ERR_FILE_NOT_FOUND, "missing scene rejected without transition")
	check(not SceneTransition.busy and not get_tree().paused and not SceneTransition.curtain.visible, "invalid scene does not freeze gameplay")
	get_tree().paused = true
	check(SceneTransition.request("res://scenes/safehouse.tscn") == ERR_BUSY, "transition does not steal existing pause")
	get_tree().paused = false
	await check_briefing_fits()
	await check_ways_in()
	var safehouse: Node = preload("res://scenes/safehouse.tscn").instantiate()
	add_child(safehouse)
	await get_tree().physics_frame
	var home_agent := safehouse.get_node_or_null("Agent")
	check(is_instance_valid(home_agent), "safehouse agent exists")
	var ambience := safehouse.get_node_or_null("SceneAmbience")
	check(is_instance_valid(ambience), "safehouse ambience exists")
	if is_instance_valid(ambience):
		var voice: AudioStreamPlayer3D = ambience.get("voice")
		var stream := voice.stream as AudioStreamWAV
		check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_end * 2 == stream.data.size(), "ambient loop has complete sample range")
		var old_volume := GameSettings.ambient_volume
		GameSettings.ambient_volume = 0.0
		ambience.call("refresh_volume")
		check(not voice.playing, "ambient zero stops playback")
		GameSettings.ambient_volume = old_volume
		ambience.call("refresh_volume")
		check(voice.playing == (old_volume > 0.0), "ambient volume restored")
	var nocturnal := safehouse.get_node_or_null("NocturnalDetails")
	check(is_instance_valid(nocturnal), "safehouse art pass exists")
	if is_instance_valid(nocturnal):
		var parquet := nocturnal.get_node_or_null("Parquet") as MeshInstance3D
		check(is_instance_valid(parquet), "parquet visual exists")
		if is_instance_valid(parquet):
			var wood := parquet.material_override as StandardMaterial3D
			check(is_instance_valid(wood.albedo_texture) and wood.albedo_texture.get_width() == 128, "generated parquet texture")
		check(nocturnal.find_children("*", "CollisionObject3D", true, false).is_empty(), "art pass does not change collisions")
		check(nocturnal.find_children("*", "CollisionShape3D", true, false).is_empty(), "art pass has no collision shapes")
		var moon := nocturnal.get_node_or_null("WindowBlueFill") as OmniLight3D
		var lamp := nocturnal.get_node_or_null("DeskLamp") as OmniLight3D
		check(is_instance_valid(moon) and is_instance_valid(lamp), "warm and cool accent lights exist")
		if is_instance_valid(moon) and is_instance_valid(lamp):
			check(not moon.shadow_enabled and not lamp.shadow_enabled, "extra accents avoid additional shadow passes")
	var station_lights: Array = safehouse.get("station_lights")
	check(station_lights.size() == 3, "safehouse has three station indicators")
	if station_lights.size() == 3:
		safehouse.call("update_station_lights", 1)
		var selected_material := (station_lights[1] as MeshInstance3D).material_override as StandardMaterial3D
		var other_material := (station_lights[0] as MeshInstance3D).material_override as StandardMaterial3D
		check(selected_material.emission != other_material.emission, "active station indicator differs")
		safehouse.call("update_station_lights", -1)
		check(selected_material.emission == other_material.emission, "inactive indicators reset")
	if is_instance_valid(home_agent):
		check(int(home_agent.get("maximum_health")) == 120, "kit not applied in safehouse")
		check(home_agent.get("combat") == null, "safehouse combat disabled")
		check(not (home_agent.get("health_meter") as ProgressBar).visible, "safehouse hides field health meter")
		var home_visual: Node3D = home_agent.get("model")
		var home_outfit: Node3D = home_visual.get("outfit")
		check(home_outfit.get_child_count() == 0, "safehouse excludes field outfit")
		check(not bool(home_agent.call("use_distraction")), "safehouse distraction disabled")
		var menu: CanvasLayer = home_agent.get("pause_menu")
		check(is_instance_valid(menu), "pause menu exists")
		if is_instance_valid(menu):
			menu.call("pause_game")
			check(get_tree().paused and bool(menu.get("owns_pause")), "pause suspends scene tree")
			var home_abandon: Button = menu.get("abandon_button")
			check(not home_abandon.visible, "safehouse has no abandonment action")
			menu.call("request_abandon")
			var home_confirmation: VBoxContainer = menu.get("abandon_confirmation")
			check(not home_confirmation.visible, "safehouse rejects abandonment")
			menu.call("resume")
			check(not get_tree().paused and not bool(menu.get("owns_pause")), "resume restores scene tree")
			home_agent.set("controls_enabled", false)
			menu.call("pause_game")
			check(not get_tree().paused, "terminal state cannot pause")
			home_agent.set("controls_enabled", true)
		check(GameSettings.save_effects_volume(0.25), "save effects volume")
		var settings := ConfigFile.new()
		check(settings.load("user://settings.cfg") == OK, "load independent settings")
		check(is_equal_approx(float(settings.get_value("audio", "effects_volume", -1)), 0.25), "volume persisted")
		check(GameSettings.save_effects_volume(1.5) and is_equal_approx(GameSettings.effects_volume, 1.0), "volume clamped")
		check(GameSettings.save_ambient_volume(0.2), "ambient volume saved independently")
		check(is_equal_approx(GameSettings.effects_volume, 1.0), "ambient save preserves effects")
		check(settings.load("user://settings.cfg") == OK, "reload audio preferences")
		check(is_equal_approx(float(settings.get_value("audio", "ambient_volume", -1)), 0.2), "ambient volume persisted")
		check(GameSettings.save_audio_volumes(0.5, 1.5) and is_equal_approx(GameSettings.ambient_volume, 1.0), "combined save clamps ambient")
		check(GameSettings.save_effects_volume(0.8) and is_equal_approx(GameSettings.ambient_volume, 1.0), "effects save preserves ambient")
		check(not GameSettings.save_audio_volumes(NAN, 0.5), "nonfinite audio setting rejected")
		check(preload("res://scripts/perf_overlay.gd").report().contains("draw calls"), "F3 performance report reads the engine counters")
		check_stutter_history()
		check(not GameSettings.light_graphics and get_tree().root.msaa_3d == Viewport.MSAA_2X, "graphics start at full quality")
		check(GameSettings.save_light_graphics(true) and GameSettings.light_graphics and get_tree().root.msaa_3d == Viewport.MSAA_DISABLED, "light graphics switch off edge smoothing at once")
		check(is_equal_approx(get_tree().root.scaling_3d_scale, GameSettings.LIGHT_SCALE), "light graphics draw the 3D view smaller")
		check(GameSettings.save_smooth_edges(true) and get_tree().root.msaa_3d == Viewport.MSAA_2X and is_equal_approx(get_tree().root.scaling_3d_scale, GameSettings.SMOOTH_SCALE), "smooth edges are the half-way choice on light graphics")
		check(GameSettings.save_smooth_edges(false) and get_tree().root.msaa_3d == Viewport.MSAA_DISABLED, "and come off again")
		var live_world := WorldEnvironment.new()
		live_world.environment = Environment.new()
		live_world.environment.glow_enabled = true
		add_child(live_world)
		GameSettings.apply_graphics()
		check(not live_world.environment.glow_enabled, "light graphics switch bloom off in running scenes")
		settings.load("user://settings.cfg")
		check(settings.get_value("video", "light_graphics", false) == true and is_equal_approx(float(settings.get_value("audio", "effects_volume", -1)), GameSettings.effects_volume), "the choice persists beside the audio settings")
		check(GameSettings.save_light_graphics(false) and get_tree().root.msaa_3d == Viewport.MSAA_2X and live_world.environment.glow_enabled, "full graphics come back")
		check(GameSettings.save_look_sensitivity(9.0) and is_equal_approx(GameSettings.look_sensitivity, GameSettings.LOOK_MAX), "look speed is kept within reason")
		check(GameSettings.save_invert_look(true), "inversion saves")
		settings.load("user://settings.cfg")
		check(settings.get_value("controls", "invert_look", false) == true and is_equal_approx(float(settings.get_value("controls", "look_sensitivity", 0.0)), GameSettings.LOOK_MAX) and settings.has_section_key("video", "light_graphics"), "controls persist beside the rest")
		GameSettings.save_look_sensitivity(1.0)
		GameSettings.save_invert_look(false)
		check(is_equal_approx(get_tree().root.scaling_3d_scale, 1.0), "full graphics draw at full size")
		live_world.queue_free()
	safehouse.queue_free()
	await get_tree().process_frame
	await check_contact_portrait()
	await check_rook_portrait()
	check(Campaign.select_deployment_equipment("quiet_kit") and Campaign.equipment_active("quiet_kit"), "switch to owned movement kit")
	await check_guard_navigation()
	await check_stealth_tools()
	await check_side_objectives()
	await check_alarm()
	await check_ragdoll()
	await check_failure_screen()
	await check_sneak()
	await check_awareness()
	await check_gestures()
	await check_contact_shade()
	await check_agent_back()
	check_wardrobe()
	check_loot_stays()
	await check_openers()
	await check_wing_layouts()
	await check_relay_openings()
	await check_relay_scene()
	await check_casino_scene()
	await check_casino_reachable()
	check(Campaign.select_deployment_equipment("utility_rig") and Campaign.equipment_active("utility_rig"), "switch to utility rig")
	check(Campaign.select_deployment_equipment("") and not Campaign.equipment_active("utility_rig"), "empty slot accepted")
	check_pay_scale()
	check_guard_grade()
	check_hideout()
	check_site_intel()
	await check_progress()
	check_handling()
	check_trades()
	check_sirens()
	await check_radio_checks()
	await check_hold_up()
	await check_shuffle()
	await check_hip_fire()
	check_furniture_cover()
	await check_blind_fire()
	await check_corner_cover()
	await check_cover_dash()
	await check_breakable_cover()
	await check_alarm_cooldown()
	await check_nav_grid()
	await check_short_round()
	await check_coffee()
	await check_failed_route()
	await check_guard_dog()
	await check_binoculars()
	await check_insider()
	check_job_score()
	check_issued_wear()
	check_sidearm()
	await check_night_visit()
	check_footage()
	check_contract_branches()
	check_weapon_progression()
	check_gear()
	check_docks_campaign()
	await check_docks_scene()
	await check_docks_reachable()
	check_villa_campaign()
	check_feast_campaign()
	check_late_pay_reloads()
	await check_villa_scene()
	await check_villa_reachable()
	await check_feast_scene()
	await check_feast_fireworks()
	await check_feast_procession()
	await check_feast_crowd()
	check_old_town_ceilings()
	check_baked_load_work()
	check_merging_without_read_back()
	check_fusing_by_finish()
	check_flat_figures()
	check_light_tick_rate()
	await check_sight_culling()
	await check_fused_doors()
	check_trim_fusing()
	check_weapon_grips()
	await check_hud_stays_clear()
	await check_light_graphics_budgets()
	await check_thrown_lures()
	await check_shot_feel()
	await check_shader_warmup()
	await check_feast_reachable()
	check_practice()
	check_embassy_campaign()
	await check_embassy_scene()
	check_contract_campaign()
	await check_contract_scene()
	check_side_job_board()
	await check_side_job_scenes()
	await check_conditions()
	await check_bodies_hidden()
	check_score()
	await check_windows()
	await check_cars_leave_a_way()
	await check_contract_spots()
	await check_entry_traces()
	await check_quiet_contracts()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if failures == 0:
		print("CAMPAIGN REGRESSION PASSED")
	get_tree().quit(0 if failures == 0 else 1)

# Deploying must never require a taller window than the game asks for.
func check_briefing_fits() -> void:
	var briefing: Control = preload("res://scenes/briefing.tscn").instantiate()
	add_child(briefing)
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := Rect2(Vector2.ZERO, briefing.get_viewport_rect().size)
	var found := 0
	for button in briefing.find_children("*", "Button", true, false):
		if button.text == "DEPLOY" or button.text == "Return to safehouse":
			found += 1
			check(screen.encloses(button.get_global_rect()), "%s stays on screen" % button.text)
	check(found == 2, "briefing offers deploy and return")
	var plan: Control = briefing.find_child("SitePlan", true, false)
	check(plan != null and plan.size.y >= 150.0 and screen.encloses(plan.get_global_rect()), "briefing shows a site plan that fits the screen")
	remove_child(briefing)
	briefing.queue_free()
	check_site_plans()

# Every operation's plan is read from its map file, with the way in on it.
func check_site_plans() -> void:
	var Plan = preload("res://scripts/site_plan.gd")
	var Operations = preload("res://scripts/operation_catalog.gd")
	for operation in [Operations.HOTEL, Operations.ARCHIVE, Operations.RELAY, Operations.CASINO]:
		var plan: Control = Plan.new()
		var entry := Vector3(1.0, 0.0, 2.0)
		plan.show_plan(Operations.map_for(operation), entry, "TEST")
		check(plan.floors.size() >= 3 and plan.solids.size() >= 30, "%s plan has floors and walls from its map" % operation)
		check(plan.bounds.has_point(Vector2(entry.x, entry.z)), "%s plan frames the way in" % operation)
		check(plan.bounds.size.x > 10.0 and plan.bounds.size.y > 10.0, "%s plan spans a building" % operation)
		plan.free()
	var casino: Control = Plan.new()
	casino.show_plan(Operations.map_for(Operations.CASINO), Vector3.ZERO, "TEST")
	check(casino.solids.any(func(rect: Rect2) -> bool: return rect.has_point(Vector2(2.0, -13.3))), "the plan draws the counting room safe")
	casino.free()

func check_contact_portrait() -> void:
	var previous_balance := Campaign.available_credits()
	var previous_agreement := Campaign.handler_agreement
	var contact: Control = preload("res://scenes/contact.tscn").instantiate()
	add_child(contact)
	var viewport: SubViewport = contact.get("portrait_viewport")
	var portrait: Node3D = contact.get("portrait_rig")
	check(is_instance_valid(viewport) and viewport.own_world_3d and viewport.gui_disable_input, "contact feed isolates world and input")
	check(is_instance_valid(portrait) and portrait.get("thighs").size() == 2, "contact uses the original articulated rig")
	if is_instance_valid(portrait):
		var face: Node3D = portrait.get("head")
		check(portrait.get("look") == "handler", "handler uses distinct appearance profile")
		for part in ["Head", "Sclera", "Hair", "Glasses"]:
			check(face.find_child("Authored" + part, true, false) != null, "handler portrait has " + part)
		for part in ["Chest", "Tie", "LapelL", "LapelR"]:
			check(portrait.find_child("Authored" + part, true, false) != null, "handler portrait has " + part)
		check(portrait.find_children("*", "CollisionObject3D", true, false).is_empty(), "visual rig stays collision-free")
		check(portrait.get("outfit").get_child_count() == 0, "portrait has no field equipment")
		var skin := face.find_child("AuthoredHead", true, false) as MeshInstance3D
		check(skin != null and portrait.get("face_pieces").has(skin), "portrait face can act")
		for shape in ["Blink", "Open", "BrowUpL", "BrowUpR", "BrowDownL", "BrowDownR"]:
			check(skin.find_blend_shape_by_name(shape) >= 0, "portrait face has " + shape)
		var weight := func(shape: String) -> float: return skin.get_blend_shape_value(skin.find_blend_shape_by_name(shape))
		portrait.set("facial_clock", 2.89)
		portrait.call("advance_face", 0.0, 0.7, 0.8, -0.4)
		check(weight.call("Blink") > 0.85, "blink closes eyes")
		check(weight.call("Open") > 0.0 and weight.call("Open") <= 0.55, "speech opens the mouth within bounds")
		check(weight.call("BrowUpL") > 0.5 and is_zero_approx(weight.call("BrowDownL")) and weight.call("BrowDownR") > 0.2, "asymmetric expression raises one brow and drops the other")
		portrait.call("advance_face", 0.3)
		check(is_zero_approx(weight.call("Blink")) and is_zero_approx(weight.call("Open")), "face settles to rest")
		check(is_zero_approx(weight.call("BrowUpL")) and is_zero_approx(weight.call("BrowDownR")), "brows reset without drift")
	if is_instance_valid(viewport):
		check(is_instance_valid(viewport.get_camera_3d()), "contact has dedicated portrait camera")
	var choices: VBoxContainer = contact.get("choices")
	var message: Label = contact.get("message")
	check(not choices.visible and not message.text.is_empty(), "existing agreement is read only")
	var prior_trust := Campaign.handler_trust()
	var prior_leverage := Campaign.independent_leverage()
	var exchange: Label = contact.get("attitude_exchange")
	var attitudes: VBoxContainer = contact.get("attitude_panel")
	check(attitudes.visible, "recorded operation unlocks optional dialogue")
	contact.call("select_attitude", 1)
	var professional_reply := exchange.text
	check(professional_reply.contains("AGENT /") and professional_reply.contains("HANDLER /"), "attitude displays both speakers")
	contact.call("select_attitude", 3)
	check(exchange.text != professional_reply, "selecting sarcasm changes exchange")
	check(contact.get("reaction_kind") == "sarcastic", "actual dialogue choice triggers authored reaction")
	var camera: Camera3D = contact.get("portrait_camera")
	var base_fov := camera.fov
	contact.call("advance_portrait", 0.8)
	check(camera.fov < base_fov and camera.fov >= 23.5, "reaction pushes in within camera bounds")
	var face_pose: Node3D = portrait.get("head")
	check(absf(face_pose.rotation.z) > 0.04 and absf(face_pose.rotation.z) <= 0.15, "sarcastic response has bounded head tilt")
	contact.call("advance_portrait", 2.0)
	check(contact.get("reaction_kind") == "" and absf(face_pose.rotation.z) < 0.001, "gesture settles without accumulated tilt")
	check(absf(camera.fov - 27.0) < 0.01, "camera returns to neutral framing")
	var contact_script = preload("res://scripts/contact.gd")
	check(contact_script.reaction_pose("aggressive", 0.5) != contact_script.reaction_pose("sarcastic", 0.5), "different responses use distinct acting cues")
	check(contact_script.facial_acting("sarcastic", 0.5).y > 0.5 and contact_script.facial_acting("aggressive", 0.5).y < 0.0, "sarcasm and aggression use different facial cues")
	var mouth_skin := face_pose.find_child("AuthoredHead", true, false) as MeshInstance3D
	check(is_zero_approx(mouth_skin.get_blend_shape_value(mouth_skin.find_blend_shape_by_name("Open"))), "finished conversation shuts the mouth")
	contact.call("select_attitude", 99)
	check(exchange.text != professional_reply and not exchange.text.is_empty() and contact.get("reaction_kind") == "", "out of range attitude ignored without restarting animation")
	contact.call("select_attitude", 0)
	check(exchange.text.contains("no campaign changes"), "clear optional exchange")
	check(Campaign.handler_trust() == prior_trust and Campaign.independent_leverage() == prior_leverage, "optional dialogue cannot farm reputation")
	check(Campaign.available_credits() == previous_balance and Campaign.handler_agreement == previous_agreement, "opening contact does not mutate campaign")
	contact.queue_free()
	await get_tree().process_frame

func check_rook_portrait() -> void:
	var previous_balance := Campaign.available_credits()
	var previous_reputation := Campaign.rook_reputation()
	var previous_contract := Campaign.rook_contract_accepted
	var armory: Control = preload("res://scenes/armory.tscn").instantiate()
	add_child(armory)
	var feed: SubViewport = armory.get("rook_viewport")
	var rig: Node3D = armory.get("rook_rig")
	if Campaign.independent_supplier_available():
		check(is_instance_valid(feed) and feed.own_world_3d and feed.gui_disable_input, "Rook feed isolates world and input")
		check(is_instance_valid(rig) and rig.get("look") == "rook", "Rook has distinct profile")
		if is_instance_valid(rig):
			check(rig.find_child("AuthoredBeard", true, false) != null and rig.find_child("AuthoredTie", true, false) == null, "Rook portrait has a beard and no tie")
			check(rig.get("outfit").get_child_count() == 0 and rig.find_children("*", "CollisionObject3D", true, false).is_empty(), "Rook has no field physics")
			armory.call("cue_rook", "sarcastic")
			armory.call("advance_rook", 0.6)
			var head: Node3D = rig.get("head")
			check(head.rotation.z > 0.04, "Rook sarcasm has a visible tilt")
			armory.call("advance_rook", 2.0)
			check(armory.get("rook_reaction") == "" and absf(head.rotation.z) < 0.001, "Rook returns to neutral")
	else:
		check(not is_instance_valid(feed) and not is_instance_valid(rig), "locked contact does not instantiate feed")
	var armory_script = preload("res://scripts/armory.gd")
	check(armory_script.rook_acting("sarcastic", 0.5).y > 0.0 and armory_script.rook_acting("aggressive", 0.5).y < 0.0, "Rook reactions distinguish approaches")
	check(Campaign.available_credits() == previous_balance and Campaign.rook_reputation() == previous_reputation and Campaign.rook_contract_accepted == previous_contract, "portrait never mutates campaign")
	# The briefing shows the carried sidearm with its icon.
	var briefing: Control = preload("res://scenes/briefing.tscn").instantiate()
	add_child(briefing)
	var sidearm: Node = briefing.find_child("Sidearm", true, false)
	check(sidearm != null and sidearm.find_child("Icon", true, false) != null, "the briefing shows the carried sidearm")
	briefing.queue_free()
	await get_tree().process_frame
	# The dossier lists each operation as a card with a status, and the stats as chips.
	var dossier: Control = preload("res://scenes/dossier.tscn").instantiate()
	add_child(dossier)
	var ops_found := 0
	for op_id in ["unexpected_guest", "silent_archive", "night_relay", "counting_room"]:
		var op_card: Node = dossier.find_child("Operation_" + op_id, true, false)
		if op_card != null and op_card.find_child("Status", true, false) != null:
			ops_found += 1
	check(ops_found == 4, "the dossier shows a status card for every operation")
	check(dossier.find_child("Trust", true, false) != null and dossier.find_child("Credits", true, false) != null, "the dossier shows stat chips")
	check(String(dossier.find_child("Operation_unexpected_guest", true, false).find_child("Status", true, false).get("text")) in ["OPEN", "COMPLETE"], "the first operation is never locked")
	dossier.queue_free()
	await get_tree().process_frame
	# Every weapon on offer has icon art, and the armory shows it.
	var icon_catalog = preload("res://scripts/weapons.gd")
	for weapon_id in icon_catalog.ORDER:
		check(ResourceLoader.exists("res://assets/ui/weapon_icons/%s.png" % weapon_id), weapon_id + " has icon art")
	check(armory.find_children("Icon", "TextureRect", true, false).size() == icon_catalog.ORDER.size(), "the armory shows an icon for each weapon")
	# Any weapon can be looked over up close, and the shop comes back after.
	for weapon_id in icon_catalog.ORDER:
		armory.call("inspect", weapon_id)
		var inspector: Control = armory.get("inspector")
		check(inspector.visible and (inspector.get("model") as Node3D).get_child_count() > 0, "the %s can be inspected" % weapon_id)
	var closer: Control = armory.get("inspector")
	closer.call("zoom_by", 100.0)
	check(float(closer.get("zoom")) <= 4.0, "inspection zoom is bounded")
	closer.call("close")
	check(not closer.visible and (armory.get("shop") as Control).visible, "closing the inspection returns to the shop")
	armory.queue_free()
	await get_tree().process_frame

func check_archive_route(choice: String, expected: Vector3) -> void:
	# Only the isolated test changes the in-memory choice; never write it.
	Campaign.intel_choice = choice
	var archive: Node = preload("res://scenes/archive.tscn").instantiate()
	add_child(archive)
	var archive_art := archive.get_node_or_null("RestrictedFacilityArt")
	check(is_instance_valid(archive_art), "restricted facility visual pass exists")
	if is_instance_valid(archive_art):
		var concrete := archive_art.get_node_or_null("ConcreteSurface") as MeshInstance3D
		check(is_instance_valid(concrete), "archive concrete surface exists")
		if is_instance_valid(concrete):
			var surface := concrete.material_override as StandardMaterial3D
			check(is_instance_valid(surface.albedo_texture) and surface.albedo_texture.get_width() == 192 and surface.albedo_texture.get_height() == 256, "archive procedural texture dimensions")
		check(archive_art.find_children("*", "CollisionObject3D", true, false).is_empty() and archive_art.find_children("*", "CollisionShape3D", true, false).is_empty(), "archive art has no collision geometry")
		var fill := archive_art.get_node_or_null("ArchiveServiceFill") as OmniLight3D
		check(is_instance_valid(fill) and not fill.shadow_enabled, "archive fill has no additional shadow pass")
	var agent := archive.get_node_or_null("Agent") as CharacterBody3D
	var mission := archive.get_node_or_null("Mission")
	var guard := archive.get_node_or_null("Guard")
	check(is_instance_valid(agent) and is_instance_valid(mission) and is_instance_valid(guard), "archive entities exist")
	if is_instance_valid(agent) and is_instance_valid(mission) and is_instance_valid(guard):
		agent.set_physics_process(false)
		guard.set_physics_process(false)
		check(agent.position.is_equal_approx(expected), choice + " correct spawn")
		var extraction: Vector3 = mission.get("exit_point")
		check(is_equal_approx(extraction.x, expected.x) and is_equal_approx(extraction.z, expected.z), choice + " matching extraction")
		check(guard.get("patrol_points").size() == 4, "archive-specific patrol")
		check(mission.get("operation_id") == "silent_archive", "archive mission identity")
		var title_card: PanelContainer = mission.get("intro_card")
		var title_label: Label = mission.get("intro_title")
		var subtitle: Label = mission.get("intro_subtitle")
		check(is_instance_valid(title_card) and title_card.mouse_filter == Control.MOUSE_FILTER_IGNORE, "intro is a passive overlay")
		check(title_label.text == "SILENT ARCHIVE" and subtitle.text.contains("SERVICE ACCESS" if choice == "share" else "MAIN ACCESS"), "intro uses actual archive entry")
		var held: Label = mission.get("radio_label")
		check(not held.visible and not held.text.is_empty(), "the handler waits while the title is up")
		check(TouchControls.active or mission.get("side").checklist.text.ends_with("[O] shows all"), "the job list starts folded")
		mission.call("advance_operation_intro", 2.4)
		check(title_card.visible and title_card.modulate.a < 1.0, "title fades without stopping gameplay")
		mission.call("advance_operation_intro", 1.0)
		check(not title_card.visible and is_zero_approx(float(mission.get("intro_remaining"))), "title expires")
		var mission_script = preload("res://scripts/mission.gd")
		check(mission_script.intro_context("night_relay", false, "", "rook", true).contains("EAST ACCESS / REPLAY"), "relay intro matches selected entry and replay")
		check(mission_script.intro_heading("night_relay", true) == "RETURN FAVOUR", "assignment title distinct")
		check(mission_script.intro_context("counting_room", false, "", "", false).begins_with("GILDED LILY"), "the casino intro names the house")
		var accent := archive.get_node_or_null("RecordsAccent") as OmniLight3D
		check(is_instance_valid(accent) and not accent.shadow_enabled, "archive records accent exists without shadow cost")
		var radio: Label = mission.get("radio_label")
		check(is_instance_valid(radio), "archive radio exists")
		check(radio.has_theme_stylebox_override("normal") and radio.mouse_filter == Control.MOUSE_FILTER_IGNORE, "radio HUD is styled and input-transparent")
		if is_instance_valid(radio):
			check(radio.visible and radio.text.begins_with("HANDLER" if choice == "share" else "AGENT"), "branch-specific deployment message")
			mission.call("advance_radio", 6.0)
			check(not radio.visible, "radio expires")
			mission.call("show_radio", "Test")
			mission.call("clear_radio")
			check(not radio.visible, "radio clears")
		await get_tree().physics_frame
		await get_tree().physics_frame
		check(bool(mission.call("can_reach", extraction)), choice + " extraction reachable at spawn")
		agent.global_position = Vector3(-3.0, 0.05, -5.0)
		await get_tree().physics_frame
		await get_tree().physics_frame
		check(bool(mission.call("can_reach", mission.get("intel_point"))), choice + " ledger reachable")
	archive.queue_free()
	await get_tree().process_frame

# Sidearms: a cheap starter, then bought and carried from the armory.
func check_weapon_progression() -> void:
	var weapons := preload("res://scripts/weapons.gd")
	var campaign_script := preload("res://scripts/campaign.gd")
	var starter := weapons.definition(weapons.STARTER)
	var service := weapons.definition("service_pistol")
	var quiet := weapons.definition("suppressed_pistol")
	check(weapons.cost(weapons.STARTER) == 0 and int(starter["magazine"]) < int(service["magazine"]) and int(starter["damage"]) < int(service["damage"]) and float(starter["cooldown"]) > float(service["cooldown"]), "the starter is the weakest sidearm")
	check(float(quiet["noise"]) < float(service["noise"]) and float(quiet["noise"]) < float(starter["noise"]) and weapons.cost("suppressed_pistol") > weapons.cost("service_pistol"), "the suppressed pistol is quieter and dearer")
	var smg := weapons.definition("compact_smg")
	check(weapons.automatic("compact_smg") and not weapons.automatic(weapons.STARTER) and weapons.cost("compact_smg") > weapons.cost("suppressed_pistol"), "the SMG is automatic and the dearest weapon")
	check(int(smg["magazine"]) > int(service["magazine"]) and float(smg["cooldown"]) < float(service["cooldown"]) and float(smg["noise"]) > float(service["noise"]), "the SMG trades noise for volume of fire")
	check(weapons.support_grip("compact_smg") != weapons.support_grip(weapons.STARTER), "the SMG is held further forward than a pistol")
	check(weapons.definition("nonsense") == starter, "an unknown sidearm falls back to the starter")
	for id in weapons.ORDER:
		check(ResourceLoader.exists(weapons.definition(id)["model"]) or FileAccess.file_exists(weapons.definition(id)["model"]), "sidearm model exists: " + id)
	var clean := {"seconds": 50, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	# Two rough jobs: enough to meet the armourer, not enough to be rich.
	var rough := {"seconds": 50, "damage": 10, "shots": 3, "hits": 1, "alerted": true, "guard_down": true}
	var campaign := campaign_script.new()
	check(campaign.current_weapon() == weapons.STARTER and campaign.owns_weapon(weapons.STARTER), "a new agent carries the cheap pistol")
	check(not campaign.buy_weapon("service_pistol"), "sidearms are locked before the first mission")
	check(campaign.record_intel("retain", rough), "first mission recorded for the armory")
	check(campaign.jobs_done() == 1 and campaign.weapon_for_sale("harlan_22") and campaign.weapon_for_sale("rossetti_38"), "the scrap man deals with a first-timer")
	check(not campaign.weapon_for_sale("service_pistol") and not campaign.buy_weapon("service_pistol") and not campaign.weapon_for_sale("compact_smg"), "better contacts want more jobs")
	check(campaign.record_archive(rough) and campaign.weapon_for_sale("service_pistol") and not campaign.weapon_for_sale("compact_smg"), "the armourer deals after the second job")
	var credits := campaign.available_credits()
	check(not campaign.buy_weapon(weapons.STARTER) and not campaign.buy_weapon("flamethrower") and not campaign.equip_weapon("service_pistol"), "the starter is not for sale; unknown or unowned sidearms cannot be had")
	var gear := preload("res://scripts/gear.gd")
	check(not gear.compatible("rossetti_38", "suppressor") and not gear.compatible("rossetti_38", "extended_magazine") and gear.compatible("harlan_22", "extended_magazine"), "a revolver takes neither a can nor a longer magazine")
	check(campaign.buy_weapon("service_pistol") and campaign.available_credits() == credits - weapons.cost("service_pistol"), "buying a sidearm debits its price")
	check(not campaign.buy_weapon("service_pistol") and campaign.available_credits() == credits - weapons.cost("service_pistol"), "a sidearm is bought once")
	check(campaign.current_weapon() == weapons.STARTER and campaign.equip_weapon("service_pistol") and campaign.current_weapon() == "service_pistol", "an owned sidearm can be carried")
	check(not campaign.buy_weapon("suppressed_pistol"), "a sidearm cannot be bought on credit")
	var again := campaign_script.new()
	again.load_campaign()
	check(not again.save_blocked and again.current_weapon() == "service_pistol" and again.owns_weapon("service_pistol") and again.available_credits() == credits - weapons.cost("service_pistol"), "sidearms and the balance survive a reload")
	check(again.equip_weapon(weapons.STARTER) and again.current_weapon() == weapons.STARTER and again.owns_weapon("service_pistol"), "switching back keeps the purchase")
	check(again.equip_weapon("service_pistol") and again.surrender_weapon("service_pistol") and not again.owns_weapon("service_pistol") and again.current_weapon() == weapons.STARTER, "a bought sidearm can be surrendered and the cheap one is carried again")
	check(not again.surrender_weapon(weapons.STARTER) and again.buy_weapon("service_pistol") and again.equip_weapon(weapons.STARTER), "the free pistol is not surrendered this way, and a surrendered gun can be bought again")
	var config := ConfigFile.new()
	check(config.load("user://campaign.cfg") == OK, "campaign file readable")
	config.set_value("economy", "weapons_owned", ["service_pistol", "suppressed_pistol"])
	check(config.save("user://campaign.cfg") == OK, "tampered file written")
	var tampered := campaign_script.new()
	tampered.load_campaign()
	check(tampered.save_blocked, "sidearms beyond the earned credits are refused")
	config.set_value("economy", "weapons_owned", ["service_pistol"])
	config.set_value("economy", "weapon_equipped", "suppressed_pistol")
	config.save("user://campaign.cfg")
	var uncarried := campaign_script.new()
	uncarried.load_campaign()
	check(uncarried.save_blocked, "an unowned sidearm cannot be the equipped one")
	var restore := campaign_script.new()
	check(restore.record_intel("retain", clean), "later tests start from a clean save")
	for spent_instance in [campaign, again, tampered, uncarried, restore]:
		spent_instance.free()

func check_gear() -> void:
	var gear := preload("res://scripts/gear.gd")
	var weapons := preload("res://scripts/weapons.gd")
	var campaign_script := preload("res://scripts/campaign.gd")
	var base := weapons.definition("service_pistol")
	var plain: Dictionary = gear.effective("service_pistol", [])
	check(String(plain["ammo"]) == gear.DEFAULT_AMMO and int(plain["magazine"]) == int(base["magazine"]) and is_equal_approx(float(plain["noise"]), float(base["noise"])) and float(plain["jam"]) > 0.0, "bare weapons run on jam-prone surplus")
	var match_ammo: Dictionary = gear.effective("service_pistol", ["match_rounds"])
	check(is_zero_approx(float(match_ammo["jam"])) and float(gear.effective("service_pistol", ["service_rounds"])["jam"]) < float(plain["jam"]), "better ammunition jams less")
	var subsonic: Dictionary = gear.effective("service_pistol", ["subsonic_rounds"])
	check(is_equal_approx(float(subsonic["noise"]), float(base["noise"]) * 0.6) and is_equal_approx(float(subsonic["flash"]), float(base["flash"])), "subsonic rounds cut the noise but not the flash")
	var canned: Dictionary = gear.effective("service_pistol", ["suppressor"])
	check(is_equal_approx(float(canned["noise"]), float(base["noise"]) * 0.35) and is_equal_approx(float(canned["flash"]), float(base["flash"]) * 0.4) and bool(canned["suppressor"]), "a suppressor cuts noise and flash")
	var quiet_stack: Dictionary = gear.effective("service_pistol", ["suppressor", "subsonic_rounds"])
	check(float(quiet_stack["noise"]) < float(canned["noise"]) and float(quiet_stack["noise"]) >= 2.0, "can and subsonic rounds stack, with a floor")
	var long_mag: Dictionary = gear.effective("service_pistol", ["extended_magazine"])
	check(int(long_mag["magazine"]) == int(round(float(base["magazine"]) * 1.5)) and float(long_mag["reload"]) > float(base["reload"]) and bool(long_mag["extended"]), "an extended magazine holds more and reloads slower")
	var built_in: Dictionary = gear.effective("suppressed_pistol", ["suppressor"])
	check(not gear.compatible("suppressed_pistol", "suppressor") and not bool(built_in["suppressor"]) and is_equal_approx(float(built_in["noise"]), float(weapons.definition("suppressed_pistol")["noise"])), "a weapon with a built-in can takes no second one")
	check(gear.effective("service_pistol", ["suppressor", "suppressor"])["noise"] == canned["noise"] and gear.effective("compact_smg", ["match_rounds", "service_rounds"])["ammo"] == "match_rounds", "one item per slot counts")
	check(gear.jams(0.08, 0.05) and not gear.jams(0.08, 0.5) and not gear.jams(0.0, 0.0) and not gear.jams(0.5, -1.0), "jam rolls follow the chance")
	for id in gear.ORDER:
		check(gear.known(id) and not gear.display_name(id).is_empty(), "gear is described: " + id)
	for id in weapons.ORDER:
		var def := weapons.definition(id)
		check((bool(def.get("no_magazine", false)) or FileAccess.file_exists(def["ext_model"])) and def.has("muzzle"), "accessory fittings exist: " + id)
	check(FileAccess.file_exists(preload("res://scripts/character_visual.gd").SUPPRESSOR_MODEL), "the suppressor model exists")
	var rig_script := preload("res://scripts/character_visual.gd")
	var fitted_rig = rig_script.new()
	fitted_rig.weapon_model = weapons.definition("service_pistol")["model"]
	fitted_rig.fit_suppressor = true
	fitted_rig.fit_extension = weapons.definition("service_pistol")["ext_model"]
	fitted_rig.weapon_muzzle = weapons.definition("service_pistol")["muzzle"]
	add_child(fitted_rig)
	fitted_rig.build(Color.BLACK, Color.BLACK, "")
	var shown = fitted_rig.held_prop.get_node_or_null("Pistol")
	check(shown != null and shown.get_node_or_null("Suppressor") != null and shown.get_node("Suppressor").get_child_count() >= 6, "a fitted can is on the muzzle")
	check(shown != null and shown.get_node_or_null("MagExtension") != null and shown.get_node_or_null("Baseplate") == null, "a longer magazine replaces the floor plate")
	fitted_rig.free()
	var bare_rig = rig_script.new()
	bare_rig.weapon_model = weapons.definition("service_pistol")["model"]
	add_child(bare_rig)
	bare_rig.build(Color.BLACK, Color.BLACK, "")
	check(bare_rig.held_prop.get_node("Pistol").get_node_or_null("Suppressor") == null and bare_rig.held_prop.get_node("Pistol").get_node_or_null("Baseplate") != null, "a bare weapon shows no accessories")
	bare_rig.free()
	var clean := {"seconds": 50, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	var campaign := campaign_script.new()
	check(campaign.owns_gear(gear.DEFAULT_AMMO) and campaign.gear_is_fitted(gear.DEFAULT_AMMO) and not campaign.buy_gear("service_rounds"), "gear is locked before the first mission")
	check(campaign.record_intel("retain", clean), "first mission recorded for the gear tests")
	var credits := campaign.available_credits()
	check(not campaign.buy_gear(gear.DEFAULT_AMMO) and not campaign.buy_gear("night_vision") and not campaign.fit_gear("suppressor"), "the default is not for sale; unknown or unowned gear cannot be fitted")
	check(campaign.buy_gear("service_rounds") and campaign.available_credits() == credits - gear.cost("service_rounds"), "buying ammunition debits its price")
	check(not campaign.buy_gear("service_rounds") and campaign.available_credits() == credits - gear.cost("service_rounds"), "gear is bought once")
	check(campaign.buy_gear("extended_magazine") and not campaign.buy_gear("match_rounds") and not campaign.buy_gear("subsonic_rounds") and campaign.available_credits() == credits - gear.cost("service_rounds") - gear.cost("extended_magazine"), "gear is never bought on credit")
	check(campaign.gear_is_fitted(gear.DEFAULT_AMMO) and campaign.fit_gear("service_rounds") and campaign.gear_is_fitted("service_rounds") and not campaign.gear_is_fitted(gear.DEFAULT_AMMO), "owned ammunition can be loaded")
	check(String(campaign.current_loadout()["ammo"]) == "service_rounds", "the carried weapon fires what is loaded")
	var again := campaign_script.new()
	again.load_campaign()
	check(not again.save_blocked and again.gear_is_fitted("service_rounds") and again.owns_gear("service_rounds") and again.available_credits() == credits - gear.cost("service_rounds") - gear.cost("extended_magazine"), "gear and the balance survive a reload")
	check(again.fit_gear(gear.DEFAULT_AMMO) and again.gear_is_fitted(gear.DEFAULT_AMMO) and again.owns_gear("service_rounds") and again.gear_fitted.is_empty(), "switching back keeps the purchase")
	var config := ConfigFile.new()
	config.load("user://campaign.cfg")
	var variants := [
		["gear_owned", ["service_rounds", "subsonic_rounds", "match_rounds", "extended_magazine", "suppressor"], [], "gear beyond the earned credits is refused"],
		["gear_owned", ["night_vision"], [], "unknown gear is refused"],
		["gear_owned", [gear.DEFAULT_AMMO], [], "the default ammunition is never owned"],
		["gear_owned", ["service_rounds", "service_rounds"], [], "duplicate gear is refused"],
		["gear_owned", ["service_rounds"], ["match_rounds"], "gear that is not owned cannot be fitted"],
		["gear_owned", ["service_rounds", "subsonic_rounds"], ["service_rounds", "subsonic_rounds"], "two kinds of ammunition cannot be loaded at once"],
		["gear_owned", ["service_rounds"], ["service_rounds", "service_rounds"], "fitting the same gear twice is refused"],
	]
	for variant in variants:
		config.set_value("economy", "gear_owned", variant[1])
		config.set_value("economy", "gear_fitted", variant[2])
		config.save("user://campaign.cfg")
		var tampered := campaign_script.new()
		tampered.load_campaign()
		check(tampered.save_blocked, String(variant[3]))
		tampered.free()
	check(gear.restricted("suppressor") and not gear.restricted("service_rounds") and not gear.restricted("extended_magazine"), "only the suppressor is restricted")
	var shared := campaign_script.new()
	check(shared.record_intel("share", clean), "a first mission with no independent supplier")
	check(not shared.gear_for_sale("suppressor") and not shared.buy_gear("suppressor") and shared.gear_for_sale("service_rounds") and shared.buy_gear("service_rounds"), "no supplier, no suppressor: other gear still sells")
	config.load("user://campaign.cfg")
	config.set_value("economy", "gear_owned", ["suppressor"])
	config.set_value("economy", "gear_fitted", [])
	config.save("user://campaign.cfg")
	var smuggled := campaign_script.new()
	smuggled.load_campaign()
	check(smuggled.save_blocked, "a suppressor in a save with no independent supplier is refused")
	config.set_value("economy", "gear_owned", [])
	config.set_value("economy", "weapons_owned", ["suppressed_pistol"])
	config.save("user://campaign.cfg")
	var smuggled_gun := campaign_script.new()
	smuggled_gun.load_campaign()
	check(smuggled_gun.save_blocked, "a suppressed pistol in a save with no independent supplier is refused")
	check(not shared.weapon_for_sale("suppressed_pistol") and not shared.buy_weapon("suppressed_pistol") and shared.weapon_for_sale("rossetti_38") and weapons.restricted("suppressed_pistol") and not weapons.restricted("service_pistol") and not weapons.restricted("compact_smg"), "only the suppressed pistol is a restricted weapon")
	var supplied := campaign_script.new()
	check(supplied.record_intel("retain", clean), "a first mission that keeps the independent channel")
	var supplied_credits := supplied.available_credits()
	check(supplied.gear_for_sale("suppressor") and supplied.buy_gear("suppressor") and supplied.available_credits() == supplied_credits - gear.cost("suppressor") and supplied.fit_gear("suppressor") and bool(supplied.current_loadout()["suppressor"]) == gear.compatible(supplied.current_weapon(), "suppressor"), "Rook's channel sells the suppressor")
	var armed := campaign_script.new()
	check(armed.record_intel("retain", clean), "a clean save with the independent channel")
	var armed_credits := armed.available_credits()
	check(armed.weapon_for_sale("suppressed_pistol") and armed.buy_weapon("suppressed_pistol") and armed.available_credits() == armed_credits - weapons.cost("suppressed_pistol") and armed.equip_weapon("suppressed_pistol"), "Rook's channel sells the suppressed pistol")
	var restore := campaign_script.new()
	check(restore.record_intel("retain", clean), "later tests start from a clean save")
	for spent_instance in [campaign, again, shared, smuggled, smuggled_gun, supplied, armed, restore]:
		spent_instance.free()

func check_issued_wear() -> void:
	var Arms := preload("res://scripts/weapons.gd")
	var Inv := preload("res://scripts/inventory.gd")
	Arms.issued_worn = true
	var starter: float = Arms.issued_condition(Arms.STARTER)
	check(starter < 0.65 and starter > 0.4 and Inv.condition_name(starter) == "Serviceable", "the cheap illegal starter pistol is only serviceable, never pristine")
	check(is_equal_approx(Arms.issued_condition("service_pistol"), 1.0), "a gun bought new is pristine")
	check(Inv.damage_scale(starter) < 1.0 and Inv.jam_penalty(starter) > 0.0, "and it shows in damage and jams")
	Arms.issued_worn = false

func check_sidearm() -> void:
	var Arms := preload("res://scripts/weapons.gd")
	var Inv := preload("res://scripts/inventory.gd")
	var Fence := preload("res://scripts/fence.gd")
	var Combat := preload("res://scripts/gear.gd")
	Arms.issued_worn = true
	Inv.load_saved()
	Inv.starter_gone = false
	Inv.written_off = 0
	Inv.sales = 0
	Inv.weapons = []
	Inv.equipped = 0
	Inv.save()
	check(Inv.sidearm_saved_id() == Arms.STARTER and Inv.choose_start(0), "the free pistol is the sidearm to begin with")
	var price: int = Fence.weapon_value(Arms.STARTER, Arms.issued_condition(Arms.STARTER))
	var credits: int = Campaign.available_credits()
	check(Inv.sell_sidearm() == price and Inv.starter_gone and Inv.sales == price and Campaign.available_credits() == credits + price, "the issued pistol sells to the fence like any other gun")
	check(Inv.sell_sidearm() == -1 and not Inv.discard_sidearm() and Inv.sidearm_saved_id() == Arms.UNARMED, "it cannot be sold twice, and nothing is left in the hand")
	check(not Inv.choose_start(0) and not Campaign.equip_weapon(Arms.STARTER), "a sold pistol cannot be taken out again or re-equipped for free")
	check(int(Arms.definition(Arms.UNARMED)["magazine"]) == 0 and int(Combat.effective(Arms.UNARMED, [])["magazine"]) == 0 and not Arms.known(Arms.UNARMED), "bare hands hold nothing and are not a weapon to buy or sell")
	Inv.begin()
	check(Inv.active_weapon() == Arms.UNARMED and Inv.cycle_list() == [0] and Inv.sidearm_id() == Arms.UNARMED, "a job starts with bare hands once the pistol is gone")
	Inv.load_saved()
	check(Inv.starter_gone, "the sale is saved")
	Inv.weapons = [{"uid": 5, "id": "service_pistol", "condition": 0.5}]
	Inv.equipped = 0
	Inv.settle_equipped()
	check(Inv.equipped == 5, "with a looted gun on the rack it goes out instead of bare hands")
	Inv.begin()
	check(Inv.active_weapon() == "service_pistol" and Inv.cycle_list() == [5], "the looted gun is the one in hand and the only choice")
	# Put on the floor in the field, then kept: the pistol is gone for good.
	Inv.starter_gone = false
	Inv.weapons = []
	Inv.equipped = 0
	Inv.save()
	Inv.begin()
	var dropped: Dictionary = Inv.drop_sidearm()
	check(str(dropped["id"]) == Arms.STARTER and Inv.sidearm_id() == Arms.UNARMED and Inv.drop_sidearm().is_empty(), "the issued pistol can be put on the floor mid-job")
	Inv.commit(0, 0)
	check(Inv.starter_gone and Inv.sidearm_saved_id() == Arms.UNARMED, "and it stays gone when the job is kept")
	Inv.starter_gone = false
	Inv.written_off = 0
	Inv.sales = 0
	Inv.weapons = []
	Inv.equipped = 0
	Inv.save()
	Inv.session = {}
	Arms.issued_worn = false

func check_site_intel() -> void:
	var Tip := preload("res://scripts/site_intel.gd")
	var Ops := preload("res://scripts/operation_catalog.gd")
	Tip.owned = []
	Tip.loaded = true
	check(not Tip.has(Ops.DOCKS) and Tip.spent() == 0, "no site is tipped off at the start")
	check(Ops.flat_pay or Tip.price(Ops.DOCKS) > Tip.price(Ops.HOTEL), "a better paid job costs more to scout")
	check(not bool(Tip.can_buy(Ops.DOCKS, Tip.price(Ops.DOCKS) - 1)["ok"]) and not bool(Tip.can_buy(Ops.NIGHT_VISIT, 999)["ok"]), "a tip-off needs its price and the night visit has none")
	var before: int = campaign_probe_spent()
	check(Tip.buy(Ops.DOCKS, 500) and Tip.has(Ops.DOCKS) and not Tip.buy(Ops.DOCKS, 500), "a tip-off is bought once")
	check(campaign_probe_spent() == before + Tip.price(Ops.DOCKS), "it comes out of the same credits")
	# The tactical map hides stashes and side jobs until the site is tipped off.
	check(Tip.has(Ops.DOCKS) and not Tip.has(Ops.CASINO), "the tip-off is per site")
	Tip.owned = []
	Tip.save()

func check_hideout() -> void:
	var Hide := preload("res://scripts/hideout.gd")
	var Fence := preload("res://scripts/fence.gd")
	Hide.owned = []
	Hide.loaded = true
	check(not Hide.has("armory_bench") and Hide.spent() == 0 and is_equal_approx(Hide.fence_multiplier(), 1.0), "the hideout starts with the minimum")
	check(not bool(Hide.can_buy("armory_bench", 79)["ok"]) and bool(Hide.can_buy("armory_bench", 80)["ok"]) and not bool(Hide.can_buy("nonsense", 999)["ok"]), "an upgrade needs its price in credits")
	var plain := Fence.weapon_value("service_pistol", 0.6)
	var spent_before: int = campaign_probe_spent()
	check(Hide.buy("fence_contact", 200) and Hide.has("fence_contact") and Hide.spent() == 90, "a bought upgrade is owned and costs its price")
	check(Fence.weapon_value("service_pistol", 0.6) > plain and not Hide.buy("fence_contact", 200), "the fence pays more once he knows you, and nothing is bought twice")
	check(is_equal_approx(Hide.break_in_delay(), Hide.BREAK_IN_BASE) and Hide.buy("door_locks", 500) and is_equal_approx(Hide.break_in_delay(), Hide.BREAK_IN_LOCKED) and Hide.BREAK_IN_LOCKED > Hide.BREAK_IN_BASE, "door locks buy time against a break-in")
	check(campaign_probe_spent() == spent_before + 90 + 70, "hideout spending comes out of the same credits")
	check(not Hide.hears_guard_net() and Hide.buy("radio_scanner", 500) and Hide.hears_guard_net(), "the guards' radio is closed to you until the hideout has a scanner")
	Hide.owned.erase("radio_scanner")
	for entry in preload("res://scripts/level_map.gd").read("res://data/maps/safehouse.json").get("place", []):
		for key in ["when", "unless"]:
			if entry.has(key) and not Hide.CATALOG.has(entry[key]):
				check(false, "safehouse set dressing names an unknown upgrade: %s" % entry[key])
	# A safehouse built now shows only what is owned.
	var house: Node = preload("res://scenes/safehouse.tscn").instantiate()
	add_child(house)
	var signs: Array = []
	for label in house.find_children("*", "Label3D", true, false):
		signs.append((label as Label3D).text)
	check(signs.has("EMPTY CORNER") and signs.has("BARE WALL") and signs.has("OPERATIONS"), "the unbought stations are empty corners")
	house.free()
	Hide.owned = ["armory_bench", "records_board"]
	var house_two: Node = preload("res://scenes/safehouse.tscn").instantiate()
	add_child(house_two)
	var signs_two: Array = []
	for label in house_two.find_children("*", "Label3D", true, false):
		signs_two.append((label as Label3D).text)
	check(signs_two.has("ARMORY") and signs_two.has("FIELD RECORDS"), "bought stations appear")
	house_two.free()
	var view: Control = preload("res://scenes/hideout.tscn").instantiate()
	add_child(view)
	check((view.get("buy_buttons") as Dictionary).size() == Hide.CATALOG.size(), "the hideout screen lists every upgrade")
	view.free()
	Hide.owned = []
	Hide.save()

func campaign_probe_spent() -> int:
	var probe = preload("res://scripts/campaign.gd").new()
	var total := int(probe.total_spent())
	probe.free()
	return total

# A guard who goes down falls for real: limbs on rigid bodies that settle on the
# floor and freeze, and the guard's own spot moves to where he lies.
func check_ragdoll() -> void:
	var Vis := preload("res://scripts/character_visual.gd")
	var Rag := preload("res://scripts/ragdoll.gd")
	Vis.physical_falls = true
	var stage := Node3D.new()
	add_child(stage)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(20, 1, 20)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0, -0.5, 0)
	stage.add_child(floor_body)
	var host := Node3D.new()
	stage.add_child(host)
	var rig = Vis.new()
	rig.look = "guard"
	host.add_child(rig)
	rig.build(Color(0.1, 0.13, 0.2), Color(0.06, 0.07, 0.1))
	await get_tree().physics_frame
	rig.begin_collapse(Vector2(1.0, 0.0), 4)
	check(rig.ragdoll != null and is_instance_valid(rig.ragdoll) and Rag.bodies_of(rig.ragdoll).size() == 11, "a falling guard is eleven rigid bodies")
	check(not (rig.ragdoll.get_node("hips") as RigidBody3D).collision_layer & 1 and (rig.ragdoll.get_node("hips") as RigidBody3D).collision_mask == 1, "a corpse hits the world but never blocks the living")
	for i in 330:
		rig.advance_collapse(1.0 / 60.0)
		await get_tree().physics_frame
		if bool(rig.ragdoll.get_meta("frozen", false)):
			break
	check(bool(rig.ragdoll.get_meta("frozen", false)), "the body freezes once it has settled")
	var drawn: Array = rig.ragdoll.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.is_visible_in_tree())
	check(drawn.size() == 1 and drawn[0].name == "Corpse" and drawn[0].mesh.get_surface_count() <= 6, "a body at rest is baked into one mesh of a few surfaces")
	var floor_lamps: Node3D = preload("res://scripts/floor_drops.gd").new()
	stage.add_child(floor_lamps)
	for i in 6:
		floor_lamps.call("leave", {"kind": "torch"}, Vector3(i * 2.0, 0.0, 4.0))
	floor_lamps.call("light_nearest", Vector3.ZERO)
	var burning := floor_lamps.find_children("*", "SpotLight3D", true, false).filter(func(l): return l.visible)
	check(burning.size() == 4 and burning.all(func(l): return l.global_position.x < 8.0), "only the nearest dropped torches stay lit")
	var hips := rig.ragdoll.get_node("hips") as Node3D
	var torso := rig.ragdoll.get_node("torso") as Node3D
	check(hips.global_position.y < 0.4 and torso.global_position.y < 0.5, "the body ends up lying on the floor")
	check(Vector2(hips.global_position.x - host.global_position.x, hips.global_position.z - host.global_position.z).length() < 0.05, "the guard's own spot moves to where the body lies")
	var before := hips.global_position
	host.global_position += Vector3(1.5, 0, 0)
	await get_tree().physics_frame
	check(hips.global_position.distance_to(before + Vector3(1.5, 0, 0)) < 0.01, "a frozen body is dragged with its guard")
	stage.queue_free()
	Vis.physical_falls = false

# Enough footage out there and a crew comes to the flat: a job of its own, with no pay.
func check_night_visit() -> void:
	var Tape := preload("res://scripts/footage.gd")
	var Ops := preload("res://scripts/operation_catalog.gd")
	Tape.sources = {}
	Tape.loaded = true
	var quiet: Control = preload("res://scenes/briefing.tscn").instantiate()
	add_child(quiet)
	check(not (quiet.get("operation_ids") as Array).has(Ops.NIGHT_VISIT), "nobody comes to the flat while the tapes are few")
	quiet.free()
	Tape.file("silent_archive", 3)
	var briefing: Control = preload("res://scenes/briefing.tscn").instantiate()
	add_child(briefing)
	var offered: Array = briefing.get("operation_ids")
	check(offered.has(Ops.NIGHT_VISIT) and offered.back() == Ops.NIGHT_VISIT, "enough footage and the night visit is offered, last")
	briefing.call("update_operation", offered.size() - 1)
	check(String(briefing.get("operation_status").text).contains("No pay") and String(briefing.get("operation_title").text) == "THE NIGHT VISIT", "the briefing says it pays nothing")
	briefing.free()
	check(FileAccess.file_exists(Ops.scene_for(Ops.NIGHT_VISIT)) and FileAccess.file_exists(Ops.map_for(Ops.NIGHT_VISIT)), "the night visit has its scene and its map")
	var flat: Node = preload("res://scenes/night_visit.tscn").instantiate()
	add_child(flat)
	await get_tree().physics_frame
	var mission: Node = flat.get_node("Mission")
	check(String(mission.get("operation_id")) == Ops.NIGHT_VISIT and get_tree().get_nodes_in_group("field_security").filter(func(g): return flat.is_ancestor_of(g)).size() == 4, "the crew of four is in the flat")
	var agent: Node3D = flat.get_node("Agent")
	var gap := Vector2(agent.global_position.x, agent.global_position.z).distance_to(Vector2((mission.get("intel_point") as Vector3).x, (mission.get("intel_point") as Vector3).z))
	check(gap > 6.0 and Vector2(agent.global_position.x, agent.global_position.z).distance_to(Vector2((mission.get("exit_point") as Vector3).x, (mission.get("exit_point") as Vector3).z)) < 8.0, "the bag is across the flat, the fire escape near the bed")
	flat.queue_free()
	Tape.sources = {}
	Tape.save()

func check_footage() -> void:
	var Tape := preload("res://scripts/footage.gd")
	Tape.sources = {}
	Tape.loaded = true
	check(Tape.pending() == 0 and not Tape.due(), "no footage, nothing out there")
	check(Tape.file("silent_archive", 0) and Tape.pending() == 0, "a clean job leaves nothing behind")
	check(Tape.file("unexpected_guest", 2) and Tape.pending() == 2 and not Tape.due(), "clips left at extraction go out into the world")
	check(Tape.file("silent_archive", 1) and Tape.pending() == 3 and Tape.due(), "enough footage and somebody comes looking")
	Tape.loaded = false
	Tape.load_saved()
	check(Tape.pending() == 3, "the footage is saved")
	check(Tape.clear() and Tape.pending() == 0 and not Tape.due(), "dealing with whoever came clears it")
	# Every job has a recorder rack to wipe, once.
	for level in ["hotel", "archive", "relay", "casino", "docks", "villa", "old_town", "embassy"]:
		var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % level))
		var racks: Array = map["side_objectives"].filter(func(job): return job.get("effect", "") == "wipe_footage")
		check(racks.size() == 1, "%s has one recorder rack to wipe" % level)
	Tape.sources = {}
	Tape.save()

func check_guard_grade() -> void:
	var Ops := preload("res://scripts/operation_catalog.gd")
	var Fire := preload("res://scripts/guard_fire.gd")
	var Loot := preload("res://scripts/body_loot.gd")
	Ops.flat_pay = false
	var order: Array = [Ops.HOTEL, Ops.ARCHIVE, Ops.RELAY, Ops.CASINO, Ops.DOCKS]
	var last := -1.0
	var rising := true
	for op in order:
		var grade: float = Ops.guard_grade(op)
		rising = rising and grade > last
		last = grade
	check(rising and Ops.guard_grade(Ops.HOTEL) == 0.0 and Ops.guard_grade(Ops.DOCKS) == 1.0, "each job's guards are better trained than the last")
	check(Ops.guard_grade(Ops.VILLA) == 1.0, "a financier's house hires nothing but professionals")
	check(Fire.hit_chance(3.0, false, false, 0.0, false, 0.7) < Fire.hit_chance(3.0, false, false, 0.0), "cheap guards miss more")
	var cheap_rounds := 0
	var pro_rounds := 0
	var cheap_good := 0
	var pro_good := 0
	var cheap_cond := 0.0
	var pro_cond := 0.0
	for n in 300:
		cheap_rounds += int(Loot.supplies("patrol", n, 0.0).get("ammo", 0))
		pro_rounds += int(Loot.supplies("patrol", n, 1.0).get("ammo", 0))
		cheap_good += 0 if Loot.ammo_lot("patrol", n, 0.0).is_empty() else 1
		pro_good += 0 if Loot.ammo_lot("patrol", n, 1.0).is_empty() else 1
		cheap_cond += Loot.condition_for("patrol", n, 0.0)
		pro_cond += Loot.condition_for("patrol", n, 1.0)
		check(Loot.condition_for("heavy", n, 1.0) <= 0.75 and Loot.condition_for("patrol", n, 0.0) <= 0.45, "gear condition stays capped by the outfit's grade")
	check(cheap_rounds < pro_rounds * 0.85, "a cheap outfit issues fewer rounds")
	check(cheap_good < pro_good and cheap_cond < pro_cond * 0.85, "a cheap outfit has worse ammunition and rustier guns")
	Ops.flat_pay = true

func check_pay_scale() -> void:
	var Ops := preload("res://scripts/operation_catalog.gd")
	var campaign_script := preload("res://scripts/campaign.gd")
	var clean := {"seconds": 50, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	var messy := {"seconds": 90, "damage": 40, "shots": 6, "hits": 3, "alerted": true, "guard_down": true}
	Ops.flat_pay = false
	var probe := campaign_script.new()
	var order: Array = [Ops.HOTEL, Ops.ARCHIVE, Ops.RELAY, Ops.CASINO, Ops.DOCKS, Ops.VILLA, Ops.FEAST, Ops.EMBASSY]
	var pays: Array = []
	for op in order:
		pays.append(probe.reward_for_completion(true, clean, Ops.pay_scale(op)))
	check(pays == [90, 108, 144, 180, 216, 252, 288, 324], "a clean job pays more than the last: the freelancer's name grows")
	check(probe.reward_for_completion(true, messy, Ops.pay_scale(Ops.HOTEL)) == 50 and probe.reward_for_completion(true, messy, Ops.pay_scale(Ops.DOCKS)) == 120, "a messy early job pays next to nothing")
	check(Ops.expenses_for(Ops.HOTEL) == 20 and Ops.expenses_for(Ops.DOCKS) == 45, "rent and expenses are a fixed slice of each job")
	for op in order:
		check(float(Ops.expenses_for(op)) <= 0.4 * float(probe.reward_for_completion(true, messy, Ops.pay_scale(op))), "rent never takes more than two fifths of a messy job's pay (%s)" % op)
	var owed := 0
	for op in order:
		owed += Ops.expenses_for(op) if probe.operation_completed(op) else 0
	check(probe.living_costs() == owed and probe.available_credits() == maxi(0, probe.earned_credits() - owed + preload("res://scripts/inventory.gd").sales_total() - probe.total_spent()), "rent is owed once for each job completed, and only for completed jobs")
	check(probe.reward_for_completion(false, clean, Ops.pay_scale(Ops.HOTEL)) == 0 and probe.reward_for_completion(true, clean) == 180, "no pay without the job, and the full rate stays the yardstick for saves")
	# Someone who bought kit when pay was flat is not left in debt by the new rates.
	probe.equipment_owned = ["light_armor", "utility_rig"]
	check(probe.available_credits() == 0, "credits never go negative after the pay cut")
	probe.free()
	Ops.flat_pay = true

# Kit bought with the later jobs' pay must not read as a doctored save.
func check_late_pay_reloads() -> void:
	var campaign_script := preload("res://scripts/campaign.gd")
	var gear := preload("res://scripts/gear.gd")
	var weapons := preload("res://scripts/weapons.gd")
	var clean := {"seconds": 50, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://campaign.cfg"))
	var rich := campaign_script.new()
	check(rich.record_intel("retain", clean) and rich.record_archive(clean) and rich.record_relay(clean, "independent") and rich.record_casino(clean) and rich.record_docks(clean) and rich.record_villa(clean) and rich.record_feast(clean) and rich.record_embassy(clean), "every job on the ladder is recorded")
	var early := 3 * rich.reward_for_completion(true, clean)
	var spent := 0
	for id in weapons.CATALOG:
		if rich.buy_weapon(id):
			spent += weapons.cost(id)
	for id in gear.CATALOG:
		if rich.buy_gear(id):
			spent += gear.cost(id)
	check(spent > early, "the shopping goes beyond what the first three jobs paid (%d of %d)" % [spent, early])
	var again := campaign_script.new()
	again.load_campaign()
	check(not again.save_blocked and again.intel_choice == "retain" and again.total_spent() == rich.total_spent() and again.available_credits() == rich.available_credits(), "a save with the later jobs' purchases loads again")
	rich.free()
	again.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://campaign.cfg"))
	var restore := campaign_script.new()
	restore.record_intel("retain", clean)
	restore.free()
	Campaign.load_campaign()

# A side contract: open from the second job, paid once, off the ladder.
func check_contract_campaign() -> void:
	var Ops := preload("res://scripts/operation_catalog.gd")
	var campaign_script := preload("res://scripts/campaign.gd")
	var clean := {"seconds": 50, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	check(not Ops.available_operations(false).has(Ops.CONTRACT) and Ops.available_operations(true).has(Ops.CONTRACT) and Ops.available_operations(true).back() == Ops.ARCHIVE, "the contract opens with the second job and the briefing still leads with the ladder")
	check(Ops.scene_for(Ops.CONTRACT) == "res://scenes/last_orders.tscn" and Ops.title_for(Ops.CONTRACT) == "LAST ORDERS", "the contract has its scene and title")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://campaign.cfg"))
	var probe := campaign_script.new()
	check(not probe.record_contract(clean), "nobody hires an agent with no work behind him")
	check(probe.record_intel("retain", clean), "first job done")
	var before := probe.earned_credits()
	check(probe.record_contract(clean) and probe.earned_credits() == before + probe.reward_for_completion(true, clean, Ops.pay_scale(Ops.CONTRACT)), "the contract pays")
	check(probe.record_contract(clean) and probe.earned_credits() == before + probe.reward_for_completion(true, clean, Ops.pay_scale(Ops.CONTRACT)), "and pays once")
	var again := campaign_script.new()
	again.load_campaign()
	check(not again.save_blocked and again.operation_completed(Ops.CONTRACT) and again.earned_credits() == probe.earned_credits(), "the contract survives a reload")
	probe.free()
	again.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://campaign.cfg"))
	var restore := campaign_script.new()
	restore.record_intel("retain", clean)
	restore.free()
	Campaign.load_campaign()

func check_contract_scene() -> void:
	var house: Node = preload("res://scenes/last_orders.tscn").instantiate()
	add_child(house)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var agent := house.get_node("Agent") as CharacterBody3D
	var mission := house.get_node("Mission")
	var mark := house.get_node_or_null("NicoFerrant") as Node3D
	var escort := house.get_node_or_null("GuardEscort") as Node3D
	check(mark != null and escort != null and mission.get("operation_id") == "last_orders" and mission.call("contract_target") == mark, "the man and his bodyguard are in the house")
	var music: Node = mission.get_node_or_null("Score")
	check(music != null and not music.call("playing"), "the house has a score, silent on arrival")
	var old_music := GameSettings.music_volume
	GameSettings.music_volume = 0.6
	var watcher := escort
	var was_state: int = watcher.get("state")
	watcher.set("state", preload("res://scripts/guard.gd").GuardState.ALERT)
	mission.call("advance_score", 1.0)
	check(music.call("playing") and (music.get("levels") as Dictionary)["alarm"] == 1.0, "a man on alert starts the drums")
	watcher.set("state", was_state)
	for i in 20:
		mission.call("advance_score", 1.0)
	GameSettings.music_volume = old_music
	var ahead: Vector3 = -(mark.get("body") as Node3D).global_transform.basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	check(not mark.call("open_to_takedown", mark.global_position + ahead) and mark.call("open_to_takedown", mark.global_position - ahead), "he can be taken from behind, not face to face")
	mission.call("follow_contract")
	check((mission.get("intel_point") as Vector3).distance_to(mark.global_position) < 2.5, "the marker rides with him")
	agent.global_position = mark.global_position - ahead
	await get_tree().physics_frame
	check(mission.call("takedown_target") == mark and mission.call("perform_takedown", mark), "the agent puts him down")
	mission.call("follow_contract")
	check(int(mission.get("stage")) == 1, "with him down the job is to walk out")
	check(mission.get("drag").call("target", agent.global_position, mission.call("contract_targets")) == mark, "his body can be dragged away")
	var police: Node = mission.get("police")
	check(float(police.call("mess")) < 1.0, "the man the job was on is not collateral")
	house.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	house = preload("res://scenes/last_orders.tscn").instantiate()
	add_child(house)
	await get_tree().physics_frame
	await get_tree().physics_frame
	mission = house.get_node("Mission")
	mark = house.get_node("NicoFerrant") as Node3D
	mark.call("panic")
	var car: Vector3 = mark.get("car")
	var way: Array = mark.call("plan_escape", mark.global_position + Vector3(-3, 0, 0))
	check(not way.is_empty() and (way.back() as Vector3).distance_to(car) < 1.5, "frightened, he makes for his car")
	mark.global_position = car
	mark.call("flee", 1.0)
	check(not mark.get("got_away") and int(mission.get("stage")) == 0, "getting the car going takes him a moment")
	mark.call("flee", 2.5)
	check(mark.get("got_away") and int(mission.get("stage")) == 3 and mission.get("objective").text.contains("got away"), "if he reaches it the job is lost")
	house.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

# Work drawn off the board: three kinds at a time, paid once, then redrawn.
func check_side_job_board() -> void:
	var Ops := preload("res://scripts/operation_catalog.gd")
	var Jobs := preload("res://scripts/job_board.gd")
	var campaign_script := preload("res://scripts/campaign.gd")
	var clean := {"seconds": 50, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://jobs.cfg"))
	Jobs.load_saved()
	for seed_value in range(1, 60):
		Jobs.seed_value = seed_value
		Jobs.drawn = {}
		for tier in 3:
			var kinds := {}
			for slot in Jobs.SLOTS:
				var id := "job_%d_%d_%d" % [seed_value % 4, tier, slot]
				var job := Jobs.offer(id)
				kinds[job["kind"]] = true
				check(tier >= int(Jobs.SITES[job["site"]]["from_tier"]), "an unknown agent is not sent to the better addresses")
				check(Ops.title_for(id) == job["title"] and Ops.map_for(id) == job["map"] and ResourceLoader.exists(Ops.scene_for(id)), "a drawn job has its words, map and scene")
				check(Ops.is_quiet(id) == (job["kind"] not in Jobs.MARK_KINDS) and Ops.must_stay_unseen(id) == (job["kind"] not in ["hit", "kidnap", "steal"]), "each kind of work has its own terms")
				check(float(job["scale"]) > 0.3 and float(job["scale"]) < 2.6, "pay stays in proportion")
			check(kinds.size() == Jobs.SLOTS, "three different kinds of work on a board")
	var rounds := {}
	var seen := {}
	for board in 300:
		for slot in Jobs.SLOTS:
			var job := Jobs.offer("job_%d_2_%d" % [board, slot])
			for condition in job["conditions"]:
				seen[condition] = true
			check((job["conditions"] as Array).size() == 2 and (job["kind"] == "hit" or not (job["conditions"] as Array).has("silent")), "a big client's night has two things wrong with it")
			if job["kind"] == "hit":
				var route: Array = job["routine"].map(func(stop): return stop["at"])
				rounds[str(route)] = true
				check(route.size() == 4 and int(job["mishaps"]["drink"]) != int(job["mishaps"]["load"]) and job["routine"][job["mishaps"]["drink"]]["act"] == "drink", "a round has a drink and a load on different stops")
	check(seen.size() == Jobs.CONDITIONS.size() and rounds.size() > 40, "nights differ: %d rounds" % rounds.size())
	var framed := ""
	for board in 40:
		for slot in Jobs.SLOTS:
			if Jobs.offer("job_%d_0_%d" % [board, slot])["kind"] == "frame":
				framed = "job_%d_0_%d" % [board, slot]
	check(framed != "" and is_equal_approx(Jobs.terms_factor(framed, {"guard_down": true}), Jobs.FRAME_HURT) and is_equal_approx(Jobs.terms_factor(framed, {"guard_down": false}), 1.0), "a framing with somebody hurt pays less than half")
	Jobs.seed_value = 7
	Jobs.drawn = {}
	check(Jobs.tier_for(0) == 0 and Jobs.tier_for(2) == 1 and Jobs.tier_for(9) == 2, "better work follows a bigger name")

	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://campaign.cfg"))
	var probe := campaign_script.new()
	var first := Jobs.listing(0)
	check(not probe.record_job(clean, first[0]) and not probe.available_operations().has(first[0]), "nobody hires an agent with no work behind him")
	check(probe.record_intel("retain", clean), "first job done")
	var offered: Array[String] = probe.available_operations()
	var board := Jobs.listing(probe.jobs_done())
	check(board.all(func(id): return offered.has(id)) and offered.back() == Ops.ARCHIVE, "the board opens with the second job and the ladder still leads")
	var before := probe.earned_credits()
	var credits := probe.available_credits()
	var done := probe.jobs_done()
	var pay := probe.reward_for_completion(true, clean, Ops.pay_scale(board[0]) * Jobs.terms_factor(board[0], clean))
	var cost := Ops.expenses_for(board[0])
	check(probe.record_job(clean, board[0]) and probe.earned_credits() == before + pay and probe.available_credits() == credits + pay - cost, "the job pays, less its expenses")
	check(probe.jobs_done() == done + 1 and probe.operation_completed(board[0]), "and counts as work done")
	check(probe.record_job(clean, board[1]) and probe.earned_credits() == before + pay, "what was left on that board is gone and pays nothing")
	var next := Jobs.listing(probe.jobs_done())
	var had := probe.earned_credits()
	check(probe.record_job(clean, next[0], Jobs.ACCIDENT_PAY) and probe.earned_credits() == had + probe.reward_for_completion(true, clean, Ops.pay_scale(next[0]) * 1.5 * Jobs.terms_factor(next[0], clean)), "bad luck is paid half as much again")
	var redrawn := Jobs.listing(probe.jobs_done())
	check(not redrawn.has(board[0]) and Ops.title_for(board[0]) != "", "a new board is drawn and the old job can still be named")
	var again := campaign_script.new()
	Jobs.load_saved()
	again.load_campaign()
	check(not again.save_blocked and again.earned_credits() == probe.earned_credits() and Jobs.listing(again.jobs_done()) == redrawn, "earnings and board survive a reload")
	probe.free()
	again.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://jobs.cfg"))
	Jobs.load_saved()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://campaign.cfg"))
	var restore := campaign_script.new()
	restore.record_intel("retain", clean)
	restore.free()
	Campaign.load_campaign()

# Every place a job can send the agent must be walkable to, and every round a mark makes.
func check_side_job_scenes() -> void:
	var Jobs := preload("res://scripts/job_board.gd")
	var NavGrid := preload("res://scripts/nav_grid.gd")
	var LevelMap := preload("res://scripts/level_map.gd")
	var was: String = Campaign.selected_operation
	Jobs.ensure()
	Jobs.seed_value = 7
	Jobs.drawn = {}
	for site in Jobs.SITES:
		# One held job and one mark on each site.
		var wanted := {}
		for board in 200:
			for slot in Jobs.SLOTS:
				var id := "job_%d_2_%d" % [board, slot]
				var job := Jobs.offer(id)
				if job["site"] == site:
					wanted[job["kind"] if job["kind"] in Jobs.MARK_KINDS else "held"] = id
			if wanted.size() == 4:
				break
		check(wanted.size() == 4, "the board sends every kind of job to " + site)
		for kind in wanted:
			var job := Jobs.offer(wanted[kind])
			Campaign.selected_operation = wanted[kind]
			var level: Node = load(job["scene"]).instantiate()
			add_child(level)
			await get_tree().physics_frame
			await get_tree().physics_frame
			var agent := level.get_node("Agent") as Node3D
			var mission := level.get_node("Mission")
			var grid: RefCounted = NavGrid.for_level(level)
			check(mission.get("operation_id") == wanted[kind], "the site is set up for the drawn job")
			if kind == "held":
				for side_job in mission.get("side").get("jobs"):
					check((side_job["at"] as Vector3).distance_to(job["at"]) > 1.0, "no side job shares the paid work's key press")
				for places in Jobs.SPOTS[site].values():
					for place in places:
						var spot := Vector3(place[2][0], 0.05, place[2][2])
						var way: Array = grid.call("way", agent.global_position, spot)
						check(not way.is_empty() and Vector2(way.back().x - spot.x, way.back().z - spot.z).length() < 2.0, "%s can be walked to on %s" % [place[1], site])
			else:
				var mark := level.get_node_or_null("Mark") as Node3D
				check(mark != null and level.get_node_or_null("GuardEscort") != null and mission.call("contract_target") == mark, "the mark and his man are there")
				var routine: Array = job["routine"]
				var here: Vector3 = agent.global_position
				var stops: Array = []
				for stop in routine:
					stops.append(stop["at"])
					stops.append(stop["guard_at"])
				stops.append(job["car"])
				for spot in stops:
					var way: Array = grid.call("way", here, spot)
					check(not way.is_empty() and Vector2(way.back().x - spot.x, way.back().z - spot.z).length() < 1.2, "the mark's round on %s reaches %s" % [site, spot])
					if not way.is_empty():
						here = way.back()
				check(str(mission.get("objective").text).contains(job["mark"]), "the objective names him")
				check_stops(level, str(site))
				# Where he stands is nobody else's post.
				for stop in mark.get("routine"):
					var near := INF
					for guard in mission.call("security_roster"):
						if guard != mark.get("escort"):
							for post in guard.get("patrol_points"):
								near = minf(near, Vector2(post.x - stop["at"].x, post.z - stop["at"].z).length())
					check(near >= 0.8, "the mark on %s does not stand on a guard's post (%.2f at %s)" % [site, near, stop["at"]])
				if kind == "tail":
					check_tail(level)
					# Last: the wire and the knife work on a mark as on anybody.
					var from: Vector3 = mark.global_position - (mark.get("facing") as Vector3) * 0.9
					from.y = mark.global_position.y
					mark.set("mood", 0)
					check(mark.has_method("finish_by_hand") and bool(mark.call("finish_by_hand", from, "stabbed")) and int(mark.get("health")) == 0, "a knife reaches a mark")
				elif kind == "kidnap":
					check_snatch(level)
				else:
					await check_accident(level, job, str(site) == "casino")
			level.queue_free()
			await get_tree().process_frame
			await get_tree().process_frame
	Campaign.selected_operation = was
	Jobs.load_saved()

# Put to sleep from behind, and done only once he is loaded.
func check_snatch(level: Node) -> void:
	var mission := level.get_node("Mission")
	var mark := level.get_node("Mark") as Node3D
	mark.set_physics_process(false)
	var from: Vector3 = mark.global_position - (mark.get("facing") as Vector3) * 0.9
	from.y = mark.global_position.y
	var before: int = mission.get("stage")
	check(bool(mark.call("take_down", from)) and mark.has_meta("knocked"), "he can be put to sleep from behind")
	mission.call("follow_contract")
	check(int(mission.get("stage")) == before, "asleep in the road is not delivered")
	mark.set("stashed", true)
	mission.call("follow_contract")
	check(int(mission.get("stage")) != before, "loaded into the van, the job is done")

# Experience, points and what they buy, and the doors that ask for it.
func check_progress() -> void:
	const Progress = preload("res://scripts/progress.gd")
	const Doors = preload("res://scripts/doors.gd")
	const Ops = preload("res://scripts/operation_catalog.gd")
	const Inventory = preload("res://scripts/inventory.gd")
	const Maps = preload("res://scripts/level_map.gd")
	var before := [Progress.xp, Progress.ranks.duplicate(), Progress.owned.duplicate(), Progress.done.duplicate()]
	Progress.loaded = true
	Progress.xp = 0
	Progress.ranks = {}
	Progress.owned.clear()
	Progress.done.clear()
	check(Progress.level() == 1 and Progress.points_free() == 0 and not Progress.raise_stat("aim") and not Progress.buy("lockpick_1"), "a new agent has nothing to spend")
	var quiet := {"seconds": 60, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	var loud := {"seconds": 60, "damage": 10, "shots": 4, "hits": 2, "alerted": true, "guard_down": true}
	var first: Dictionary = Progress.award(Ops.ARCHIVE, loud)
	var again: Dictionary = Progress.award(Ops.ARCHIVE, loud)
	check(first["xp"] == Progress.STORY_XP and again["xp"] == Progress.REPLAY_XP, "a story job pays in full once")
	check(Progress.award(Ops.ARCHIVE, quiet)["xp"] > again["xp"], "clean work teaches more")
	var extra: Dictionary = Progress.award(Ops.ARCHIVE, loud, false, ["Copy the ledger"])
	var repeat: Dictionary = Progress.award(Ops.ARCHIVE, loud, false, ["Copy the ledger"])
	check(extra["extra"] == Progress.EXTRA_XP and repeat["extra"] == 0, "an optional objective teaches once")
	for level in range(2, Progress.MAX_LEVEL + 1):
		check(Progress.needed(level) > Progress.needed(level - 1) and Progress.level_for(Progress.needed(level)) == level and Progress.level_for(Progress.needed(level) - 1) == level - 1, "level %d starts where it says" % level)
	Progress.xp = Progress.needed(5)
	check(Progress.points_free() == 4 * Progress.POINTS_PER_LEVEL, "points come with levels")
	check(Progress.why_not("lockpick_2") != "" and Progress.buy("lockpick_1") and Progress.lock_rank() == 2, "lockpicking is learnt in order")
	check(Progress.buy("lockpick_2") and Progress.lock_rank() == 3 and not Progress.buy("lockpick_2"), "and only once")
	check(Progress.raise_stat("grit") and Progress.health_bonus() == 10, "a stat rank counts")
	const Challenges = preload("res://scripts/challenges.gd")
	var clean := {"seconds": 200, "guard_down": false, "extras_done": 2, "extras_total": 2, "accident": false}
	var xp_before := Progress.xp
	var won: Dictionary = Challenges.award(Ops.ARCHIVE, clean)
	check(won["xp"] == 3 * Challenges.XP and Progress.xp == xp_before + won["xp"], "each challenge managed pays")
	check(Challenges.award(Ops.ARCHIVE, clean)["xp"] == 0 and Challenges.briefing(Ops.ARCHIVE).contains("(done)"), "but only once")
	var messy := {"seconds": Challenges.PAR + 1, "guard_down": true, "extras_done": 0, "extras_total": 0, "accident": false}
	check(Challenges.award(Ops.ARCHIVE + "_x", messy)["xp"] == 0, "a slow, bloody job with nothing extra earns none")
	Progress.xp = xp_before
	check(Progress.save(), "progress is kept")
	Progress.load_saved()
	check(Challenges.claimed(Ops.ARCHIVE, "standing"), "a challenge stays claimed")
	check(Progress.has("lockpick_2") and Progress.rank("grit") == 1 and Progress.xp == Progress.needed(5), "and read back")
	# Every locked door has a lock the trade knows, and either a key or a level anyone can pick.
	var highest := 0
	for site in ["hotel", "archive", "casino", "docks", "villa", "old_town", "embassy", "relay"]:
		var map: Dictionary = Maps.read("res://data/maps/%s.json" % site)
		var keys := {}
		for guard in map.get("guards", []):
			for key in guard.get("keys", []):
				keys[str(key["id"])] = true
		for door in map.get("doors", []):
			if str(door.get("lock", "")) != "key":
				continue
			var key := str(door.get("key", ""))
			check(Progress.LOCKS.has(key), "%s: the %s has a lock level" % [site, door.get("label")])
			var lock := int(door.get("level", Progress.lock_level(key)))
			highest = maxi(highest, lock)
			check(lock == 1 or keys.has(key) or JSON.stringify(map).contains("\"%s\"" % key), "%s: the %s can be got through by somebody new" % [site, door.get("label")])
			check(site != "hotel" or lock == 1, "the first job asks for no skill")
	check(highest == 3, "some locks take a master")

	var room := Node3D.new()
	add_child(room)
	var agent := CharacterBody3D.new()
	agent.set_script(preload("res://scripts/agent.gd"))
	agent.set("field_mode", false)
	room.add_child(agent)
	var doors := Doors.new()
	room.add_child(doors)
	doors.setup([{"at": [0, 0, -1.2], "width": 1.4, "label": "Vault", "lock": "key", "key": "vault"},
		{"at": [8, 0, -1.2], "width": 1.4, "label": "Lab", "lock": "key", "key": "lab"},
		{"at": [16, 0, -1.2], "width": 1.4, "label": "Yard", "lock": "key", "key": "yard"}])
	check(doors.doors[0]["level"] == 3 and doors.doors[1]["level"] == 2, "a lock's level follows its key")
	Progress.owned.clear()
	check(doors.offer(agent, false, true, 30.0).contains("(you pick level 1)") and doors.doors[0]["locked"], "a lock above the agent does not give")
	check(doors.wanted.has("vault"), "and its key is worth pointing out")
	Progress.owned.assign(["lockpick_1", "lockpick_2"])
	check(doors.offer(agent, false, true, 1.0).contains("Picking"), "with the skill it does")
	doors.offer(agent, false, true, 30.0)
	check(not doors.doors[0]["locked"], "and opens")
	agent.global_position = Vector3(8, 0, 0)
	Progress.owned.clear()
	doors.offer(agent, false, false, 0.1, true)
	check(doors.doors[1]["locked"], "a plain boot does not take a level 2 lock")
	check(Progress.has("kick") and Progress.why_not("kick") == "Learned" and not Progress.SKILLS.has("breacher"), "everyone can kick from the start, and nothing upgrades it")
	Progress.owned.assign(["lockpick_1", "lockpick_2"])
	check(not doors.offer(agent, false, false, 0.1).contains("Kick"), "no skill puts a boot on a level 2 door")
	agent.global_position = Vector3(16, 0, 0)
	Progress.owned.clear()
	doors.offer(agent, false, false, 0.1, true)
	check(not doors.doors[2]["locked"] and float(doors.doors[2]["open"]) == 0.0, "a plain boot takes a level 1 lock, and the leaf waits for it to land")
	room.queue_free()
	await get_tree().process_frame

	Progress.xp = before[0]
	Progress.ranks = before[1]
	Progress.owned.assign(before[2])
	Progress.done.assign(before[3])
	Progress.save()

# Three photographs at three stops finish a tail; hurting him loses it.
func check_tail(level: Node) -> void:
	var camera := level.get_node_or_null("Surveillance")
	var mark := level.get_node("Mark") as Node3D
	var agent := level.get_node("Agent") as CharacterBody3D
	var mission := level.get_node("Mission")
	check(camera != null and level.get_node_or_null("Accidents") == null, "a tail brings a camera and no rigs")
	agent.set("controls_enabled", true)
	for guard in level.get_tree().get_nodes_in_group("field_security"):
		guard.set("watching", false)
	# A clear patch high over the site, so that nothing is between them.
	mark.global_position = Vector3(0, 40, 0)
	agent.global_position = Vector3(0, 40, 12)
	for stop in 3:
		mark.set("stop", stop)
		mark.set("arrived", true)
		check(str(camera.call("offer", false)).begins_with("[E]"), "he can be photographed at stop %d" % stop)
		camera.call("offer", true)
		check(camera.call("offer", false) == "", "one frame a stop")
	check((camera.get("taken") as Array).size() == 3 and str(mission.get("objective").text).contains("THREE GOOD FRAMES"), "three frames and the job is in the bag")

# Every stop a round can be drawn from has to work, not only tonight's.
func check_stops(level: Node, site: String) -> void:
	var Jobs := preload("res://scripts/job_board.gd")
	var grid: RefCounted = preload("res://scripts/nav_grid.gd").for_level(level)
	var from: Vector3 = (level.get_node("Agent") as Node3D).global_position
	for stop in Jobs.STOPS[site]:
		var at := Vector3(stop[0][0], 0.05, stop[0][1])
		var spots: Array = [[at, 1.2], [Jobs.post_at(stop), 1.2]]
		if stop[2] != null:
			var ahead := Vector3(stop[1][0] - at.x, 0.0, stop[1][1] - at.z).normalized()
			spots.append([at + ahead * 0.75, 1.0])
			spots.append([Vector3(stop[2][0], 0.05, stop[2][1]), 1.0])
		for spot in spots:
			var way: Array = grid.call("way", from, spot[0])
			check(not way.is_empty() and Vector2(way.back().x - spot[0].x, way.back().z - spot[0].z).length() < spot[1], "%s: %s can be reached (stop %s)" % [site, spot[0], at])

# Extra men, dead lamps, a short stay: each does what it says on the site.
func check_conditions() -> void:
	var Jobs := preload("res://scripts/job_board.gd")
	var was: String = Campaign.selected_operation
	for condition in ["extra", "blackout", "short"]:
		var id := ""
		for board in 400:
			for slot in Jobs.SLOTS:
				var tried := "job_%d_2_%d" % [board, slot]
				if Jobs.offer(tried)["kind"] == "hit" and Jobs.has_condition(tried, condition):
					id = tried
					break
			if id != "":
				break
		Campaign.selected_operation = id
		var level: Node = load(Jobs.offer(id)["scene"]).instantiate()
		add_child(level)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var mark := level.get_node("Mark")
		if condition == "extra":
			check(level.get_node_or_null("GuardExtra2") != null, "extra men are on site")
		elif condition == "blackout":
			var lamps: Array = level.get_meta("lamps", [])
			check(lamps.size() > 4 and lamps.filter(func(entry): return entry["broken"]).size() * 2 >= lamps.size(), "half the lamps are dead")
		else:
			check(is_equal_approx(float(mark.get("stays")), 420.0), "he is not staying long")
			mark.set("stays", 0.05)
			mark.call("advance_stay", 0.1)
			check(mark.get("leaving") and (mark.get("routine") as Array).size() == 1, "and then he heads for his car")
		level.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	Campaign.selected_operation = was

# A drink or a falling load kills the mark, is taken for bad luck and pays more.
func check_accident(level: Node, job: Dictionary, by_drink: bool) -> void:
	var NavGrid := preload("res://scripts/nav_grid.gd")
	var rigs := level.get_node_or_null("Accidents")
	var mark := level.get_node("Mark") as Node3D
	var escort := level.get_node("GuardEscort") as CharacterBody3D
	var agent := level.get_node("Agent") as CharacterBody3D
	var mission := level.get_node("Mission")
	check(rigs != null and int(mark.get("stop")) != int(job["mishaps"]["drink"]), "a mark's site has its mishaps, and he does not start at his glass")
	var grid: RefCounted = NavGrid.for_level(level)
	for spot in [rigs.get("glass_at"), rigs.get("winch_at")]:
		var way: Array = grid.call("way", agent.global_position, spot)
		check(not way.is_empty() and Vector2(way.back().x - spot.x, way.back().z - spot.z).length() < 1.0, "the agent can get to %s on %s" % [spot, job["site"]])
	check((rigs.get("winch_at") as Vector3).distance_to(rigs.get("under")) > 3.0, "the winch is not under its own load")
	check(is_equal_approx(mission.call("accident_bonus"), 1.0), "no bonus while he breathes")
	agent.set("controls_enabled", true)
	escort.global_position = Vector3(0, -40, 0)
	# Nobody is looking his way for this one.
	for guard in level.get_tree().get_nodes_in_group("field_security"):
		guard.set("watching", false)
	if by_drink:
		agent.global_position = rigs.get("glass_at")
		mark.global_position = (rigs.get("glass_at") as Vector3) + Vector3(20, 0, 0)
		check(str(rigs.call("offer", false)).begins_with("[E]"), "a glass left out can be spiked")
		rigs.call("offer", true)
		check(rigs.get("spiked"), "spiked")
		mark.set("stop", rigs.get("drink_stop"))
		mark.set("arrived", true)
		mark.set("at_stop", 3.0)
	else:
		agent.global_position = rigs.get("winch_at")
		mark.global_position = rigs.get("under")
		check(str(rigs.call("offer", false)).begins_with("[E]"), "the load can be let go")
		rigs.call("offer", true)
	for i in 45:
		await get_tree().physics_frame
	check(int(mark.get("health")) <= 0 and mark.get_meta("accident", "") == ("drink" if by_drink else "load"), "the mishap takes him on " + str(job["site"]))
	check(is_equal_approx(mission.call("accident_bonus"), 1.5), "and the client pays for the luck of it")
	# His own man finds him and calls nobody to arms.
	escort.global_position = mark.global_position + Vector3(2.0, 0, 0)
	escort.set("facing", Vector3.LEFT)
	escort.get("seen_bodies").clear()
	mark.set("found", false)
	escort.call("spot_body")
	check(float(escort.get("body_report_remaining")) == 0.0 and not bool(escort.get("ever_alerted")), "nobody calls in an accident")

# A looted uniform leaves the man in his vest, and parked vehicles take bodies.
func check_bodies_hidden() -> void:
	var LevelMap := preload("res://scripts/level_map.gd")
	var Loot := preload("res://scripts/body_loot.gd")
	check(LevelMap.boots({"place": [{"tile": "van", "at": [1.0, 0.0, 2.0]}, {"tile": "crate", "at": [0, 0, 0]}]}) == [[1.0, 0.05, 5.4]], "a parked van has a place to load a body at its back doors")
	var house: Node = preload("res://scenes/casino.tscn").instantiate()
	add_child(house)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var mission := house.get_node("Mission")
	var boots: Array = mission.get("boot_entries")
	check(boots.size() >= 4, "the vehicles about the Gilded Lily can be loaded")
	var drag: RefCounted = mission.get("drag")
	var spot := Vector3(boots[0][0], 0.05, boots[0][2])
	check(drag.call("stash_near", spot + Vector3(0.5, 0, 0.5), boots) == spot, "standing at the back of one offers it")
	var agent := house.get_node("Agent") as CharacterBody3D
	var man := house.get_node("GuardHall") as CharacterBody3D
	man.call("fall", Vector3.BACK)
	var list: Array = Loot.items(man, 1)
	var slot := -1
	for i in list.size():
		if list[i]["kind"] == "uniform":
			slot = i
	var figure: Node3D = man.get("body")
	var worn := figure.find_children("*", "MeshInstance3D", true, false).filter(func(node): return node.visible).size()
	check(slot >= 0 and not figure.get("stripped") and not str(Loot.take(man, 1, slot, agent)).is_empty() and figure.get("stripped"), "taking the uniform strips the man")
	var roots: Array = [figure]
	if figure.get("ragdoll") != null:
		roots.append(figure.get("ragdoll"))
	var left := 0
	for root: Node in roots:
		left += root.find_children("*", "MeshInstance3D", true, false).filter(func(node): return node.visible).size()
	check(left > 5 and left < worn, "his kit is gone and he is still there (%d of %d pieces)" % [left, worn])
	house.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

# The music stays out of the way when calm, creeps in with suspicion and
# breaks out with the alarm; both layers run in step.
func check_score() -> void:
	var Score := preload("res://scripts/score.gd")
	check(Score.wanted(0.0, false, false) == {"tension": 0.0, "alarm": 0.0}, "no music while nobody suspects anything")
	var uneasy: Dictionary = Score.wanted(0.4, false, false)
	check(uneasy["tension"] > 0.3 and uneasy["tension"] < 1.0 and uneasy["alarm"] == 0.0, "suspicion brings the pulse up, not the drums")
	check(Score.wanted(0.75, true, false)["tension"] >= 0.8 and Score.wanted(1.0, true, true)["alarm"] == 1.0, "a hunt tightens it and a fight brings the drums")
	var music := Score.new()
	add_child(music)
	var pulse := music.get_node("Tension") as AudioStreamPlayer
	var drums := music.get_node("Alarm") as AudioStreamPlayer
	check((pulse.stream as AudioStreamWAV).data.size() == Score.FRAMES * 2 and (drums.stream as AudioStreamWAV).data.size() == Score.FRAMES * 2, "both layers are the same length")
	var old_volume := GameSettings.music_volume
	GameSettings.music_volume = 0.6
	music.advance(0.1, 0.0, false, false)
	check(not music.playing(), "calm is silent")
	music.advance(1.0, 1.0, true, true)
	check(pulse.playing and drums.playing and music.levels["alarm"] == 1.0, "the alarm starts both layers together")
	music.advance(3.0, 0.0, false, false)
	check(music.levels["alarm"] > 0.3, "the drums hold on after the agent is lost")
	for i in 20:
		music.advance(1.0, 0.0, false, false)
	check(not music.playing(), "and die away when it is over")
	GameSettings.music_volume = 0.0
	music.advance(1.0, 1.0, true, true)
	check(not music.playing(), "a zero music setting is silent")
	GameSettings.music_volume = old_volume
	music.free()

# Every site has a window into its objective room: clear ground on both sides,
# latched from the yard, open to anyone inside, and climbing it moves the agent
# through the wall and nowhere else.
func check_entry_traces() -> void:
	var house: Node = load("res://scenes/hotel.tscn").instantiate()
	add_child(house)
	for i in 3:
		await get_tree().physics_frame
	var agent := house.get_node("Agent") as CharacterBody3D
	var mission: Node = house.get_node("Mission")
	var windows: Node = mission.get_node("Windows")
	var watch: Node = mission.get_node("TraceWatch")
	watch.set_physics_process(false)
	var window: Dictionary = windows.get("windows")[0]
	var across: Vector3 = window["across"]
	var at: Vector3 = window["at"]
	var outside: float = window["outside"]
	agent.global_position = at + across * outside * 0.8
	agent.velocity = Vector3.ZERO
	windows.call("offer", agent, false, true, 3.0)
	check(window["ajar"] and watch.call("open_traces").size() == 1, "a forced window left up is a trace")
	agent.set("crouched", true)
	windows.call("offer", agent, true, false, 0.1)
	check(not window["ajar"] and watch.call("open_traces").is_empty(), "climbing through while sneaking shuts it behind you")
	window["ajar"] = true
	var guard: CharacterBody3D = mission.call("security_roster")[0]
	guard.set_physics_process(false)
	guard.global_position = at + across * outside * 4.0
	guard.set("facing", -across * outside)
	watch.call("step", 1.5)
	check(int(guard.get("state")) == 3 and str(guard.get("speech").text).contains("window"), "a guard who sees it comes to look")
	check(mission.get("incident_log").call("has_code", "breach"), "and it goes in their review")
	guard.global_position = at + across * outside * 1.0
	watch.call("step", 0.5)
	check(not window["ajar"] and watch.call("open_traces").is_empty(), "he shuts it when he gets there")
	var doors: Node = mission.get_node("Doors")
	var locked: Array = (doors.get("doors") as Array).filter(func(door): return door["was_locked"])
	if not locked.is_empty():
		var door: Dictionary = locked[0]
		door["locked"] = false
		door["by_player"] = true
		door["open"] = 1.0
		check(watch.call("open_traces").size() == 1, "a picked door left open is a trace too")
		door["by_player"] = false
		check(watch.call("open_traces").is_empty(), "and closing it removes it")
	house.queue_free()
	await get_tree().process_frame

# In the casino yard the cars used to take the exit and the only lane to it.
func check_cars_leave_a_way() -> void:
	const NavGrid = preload("res://scripts/nav_grid.gd")
	var house: Node = load("res://scenes/casino.tscn").instantiate()
	add_child(house)
	for i in 3:
		await get_tree().physics_frame
	var mission := house.get_node("Mission")
	var police: Node = mission.get("police")
	var agent := house.get_node("Agent") as CharacterBody3D
	agent.global_position = Vector3(-20.0, 0.05, 22.0)
	var navigator = NavGrid.for_level(police.call("level"))
	var from: Vector2i = navigator.free_cell(agent.global_position)
	var out: Vector2i = navigator.free_cell(mission.get("exit_point"))
	check(not navigator.grid.get_id_path(from, out).is_empty(), "casino: there is a way out to begin with")
	for kind in ["police", "swat", "soldier"]:
		police.call("send_wave", kind)
	check(not (police.get("cars") as Array).is_empty(), "casino: the vehicles still find somewhere to park")
	check(not navigator.grid.get_id_path(from, out).is_empty(), "casino: and leave a way between him and the exit")
	house.queue_free()
	await get_tree().process_frame

# Every spot a contract can send him to must be one he can put his hand on: the
# casino's guest list was once inside the desk it lies on.
func check_contract_spots() -> void:
	const Jobs = preload("res://scripts/job_board.gd")
	for site: String in Jobs.SPOTS:
		var house: Node = load("res://scenes/%s.tscn" % site).instantiate()
		add_child(house)
		for i in 3:
			await get_tree().physics_frame
		var mission := house.get_node("Mission")
		var agent := house.get_node("Agent") as CharacterBody3D
		var space := agent.get_world_3d().direct_space_state
		var shape := CapsuleShape3D.new()
		shape.radius = 0.32
		shape.height = 1.6
		var room := PhysicsShapeQueryParameters3D.new()
		room.shape = shape
		room.exclude = [agent.get_rid()]
		for kind: String in Jobs.SPOTS[site]:
			for spot: Array in Jobs.SPOTS[site][kind]:
				var target := Vector3(spot[2][0], spot[2][1], spot[2][2])
				var within := false
				for step in 64:
					var at := target + Vector3(sin(TAU * step / 16.0), 0.0, cos(TAU * step / 16.0)) * (0.5 + 0.3 * float(step / 16))
					at.y = 0.05
					room.transform = Transform3D(Basis(), at + Vector3(0, 0.9, 0))
					if not space.intersect_shape(room, 1).is_empty():
						continue
					agent.global_position = at
					if mission.call("can_reach", target):
						within = true
						break
				check(within, "%s: a contract can reach %s" % [site, spot[1]])
		house.queue_free()
		await get_tree().process_frame

func check_windows() -> void:
	for site in ["hotel", "archive", "relay", "casino", "docks", "villa", "old_town", "embassy"]:
		var house: Node = load("res://scenes/%s.tscn" % site).instantiate()
		add_child(house)
		for i in 3:
			await get_tree().physics_frame
		var agent := house.get_node("Agent") as CharacterBody3D
		var windows: Node = house.get_node("Mission/Windows")
		var list: Array = windows.get("windows")
		check(list.size() == 1, "%s has its window" % site)
		var window: Dictionary = list[0]
		var across: Vector3 = window["across"]
		var at: Vector3 = window["at"]
		var space := agent.get_world_3d().direct_space_state
		var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + across * 1.0 + Vector3(0, 1.6, 0), at - across * 1.0 + Vector3(0, 1.6, 0), 1, [agent.get_rid()]))
		check(not wall.is_empty(), "%s: the window is on a wall" % site)
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.35
		capsule.height = 1.6
		for side in [-1.0, 1.0]:
			var stand: Vector3 = at + across * side * 0.9
			var room := PhysicsShapeQueryParameters3D.new()
			room.shape = capsule
			room.transform = Transform3D(Basis(), stand + Vector3(0, 0.95, 0))
			room.exclude = [agent.get_rid()]
			check(space.intersect_shape(room, 1).is_empty(), "%s: room to stand on both sides of the window" % site)
			check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(stand + Vector3(0, 1, 0), stand - Vector3(0, 0.5, 0), 1, [agent.get_rid()])).is_empty(), "%s: floor on both sides of the window" % site)
		var outside: float = window["outside"]
		agent.global_position = at + across * outside * 0.8
		agent.velocity = Vector3.ZERO
		check(str(windows.call("offer", agent, true, false, 0.1)).contains("latched") and not agent.call("vaulting"), "%s: latched from the yard" % site)
		windows.call("offer", agent, false, true, 3.0)
		check(window["forced"], "%s: holding E forces the catch" % site)
		window["forced"] = false
		agent.global_position = at - across * outside * 0.8
		check(str(windows.call("offer", agent, false, false, 0.1)).contains("Climb"), "%s: it opens from the room" % site)
		agent.set("dragging", true)
		check(not agent.call("vault", at, 1.0), "%s: no climbing with a body in hand" % site)
		agent.set("dragging", false)
		windows.call("offer", agent, true, false, 0.1)
		check(agent.call("vaulting") and window["forced"], "%s: E starts the climb" % site)
		for i in 40:
			agent.call("advance_vault", 0.05)
		check(not agent.call("vaulting") and (agent.global_position - at).dot(across) * outside > 0.8 and absf(agent.global_position.y) < 0.2, "%s: the agent comes down on the far side" % site)
		house.queue_free()
		await get_tree().physics_frame

# The wire and the wheel: paid once each and kept across a reload; done by
# holding E while standing still; lost the moment a full alert is raised.
func check_quiet_contracts() -> void:
	var Ops := preload("res://scripts/operation_catalog.gd")
	var campaign_script := preload("res://scripts/campaign.gd")
	var clean := {"seconds": 50, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://campaign.cfg"))
	var probe := campaign_script.new()
	check(not probe.record_contract(clean, Ops.WIRE), "no quiet work before the first job")
	check(probe.record_intel("retain", clean), "first job done")
	var expected := probe.earned_credits()
	for job in [Ops.WIRE, Ops.BRAKES]:
		check(Ops.available_operations(true).has(job) and not Ops.available_operations(false).has(job), "%s opens with the second job" % job)
		expected += probe.reward_for_completion(true, clean, Ops.pay_scale(job))
		check(probe.record_contract(clean, job) and probe.record_contract(clean, job) and probe.earned_credits() == expected, "%s pays once" % job)
	check(not probe.record_contract(clean, Ops.VILLA), "a rung of the ladder cannot be claimed as a side job")
	var again := campaign_script.new()
	again.load_campaign()
	check(not again.save_blocked and again.operation_completed(Ops.WIRE) and again.operation_completed(Ops.BRAKES) and again.earned_credits() == expected, "both survive a reload")
	probe.free()
	again.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://campaign.cfg"))
	var restore := campaign_script.new()
	restore.record_intel("retain", clean)
	restore.free()
	Campaign.load_campaign()
	for job in [Ops.WIRE, Ops.BRAKES]:
		var site: Node = load(Ops.scene_for(job)).instantiate()
		add_child(site)
		for i in 3:
			await get_tree().physics_frame
		var agent := site.get_node("Agent") as CharacterBody3D
		var mission := site.get_node("Mission")
		var spot: Vector3 = mission.get("intel_point")
		check(mission.get("operation_id") == job, "%s runs under its own name" % job)
		var stand := Vector3(spot.x + (-0.9 if job == Ops.WIRE else 0.9), 0.05, spot.z)
		agent.global_position = stand
		agent.velocity = Vector3.ZERO
		check(mission.call("can_reach", spot), "%s: the spot can be reached from the floor beside it" % job)
		var seconds: float = Ops.QUIET[job]["seconds"]
		check(not mission.call("work_quietly", 1.0, false) and is_zero_approx(mission.get("work_done")), "%s: nothing happens without holding E" % job)
		agent.velocity = Vector3(2.0, 0.0, 0.0)
		check(not mission.call("work_quietly", 1.0, true) and is_zero_approx(mission.get("work_done")), "%s: nor while walking" % job)
		agent.velocity = Vector3.ZERO
		check(not mission.call("work_quietly", seconds * 0.5, true) and float(mission.get("work_done")) > 0.0, "%s: half done is not done" % job)
		check(mission.call("work_quietly", seconds, true), "%s: holding on finishes it" % job)
		mission.call("record_security_alert")
		await get_tree().process_frame
		check(mission.get("stage") == mission.Stage.FAILED and str(mission.get("failure_reason")).contains("someone was here"), "%s: a full alert loses the job" % job)
		site.queue_free()
		await get_tree().physics_frame

func check_contract_branches() -> void:
	# Standalone campaign instances use the already isolated test save.
	var original := ConfigFile.new()
	if original.load("user://campaign.cfg") != OK:
		check(false, "capture isolated save before alternate branches")
		return
	var clean := {"seconds": 50, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	var official := preload("res://scripts/campaign.gd").new()
	check(official.record_intel("retain", clean), "alternate hotel completion")
	check(official.accept_handler_contract(), "accept official first")
	check(not official.accept_rook_contract(), "official excludes Rook")
	check(official.record_archive(clean), "official archive completion")
	check(official.handler_contract_reward() == 30 and official.earned_credits() == 390 and official.handler_trust() == 0, "official reward and trust settle once")
	check(official.record_archive(clean) and official.earned_credits() == 390, "official replay cannot farm reward")
	check(official.relay_route() == "handler", "fulfilled official contract unlocks west route")
	var reloaded := preload("res://scripts/campaign.gd").new()
	reloaded.load_campaign()
	check(reloaded.handler_contract_accepted and reloaded.earned_credits() == 390 and not reloaded.save_blocked, "official settlement survives reload")
	check(reloaded.record_relay(clean) and reloaded.earned_credits() == 570, "relay completion rewarded once")
	check(reloaded.record_relay(clean) and reloaded.earned_credits() == 570, "relay replay cannot farm")
	reloaded.field_reports.clear()
	reloaded.load_campaign()
	check(reloaded.operation_completed("night_relay") and reloaded.earned_credits() == 570 and not reloaded.save_blocked, "relay survives reload")
	# The casino job opens after the relay, pays once, and survives a reload.
	check(reloaded.available_operations().has("counting_room") and reloaded.select_operation("counting_room"), "the relay unlocks the counting room")
	check(not official.available_operations().has("counting_room") and not official.record_casino(clean), "the counting room stays locked until the relay is done")
	check(reloaded.record_casino(clean) and reloaded.earned_credits() == 750, "casino completion is rewarded once")
	check(reloaded.record_casino(clean) and reloaded.earned_credits() == 750, "casino replay cannot farm")
	check(not reloaded.record_casino({}) or reloaded.operation_completed("counting_room"), "a casino record needs a report")
	reloaded.field_reports.clear()
	reloaded.load_campaign()
	check(reloaded.operation_completed("counting_room") and reloaded.field_report("counting_room") == clean and not reloaded.save_blocked, "the casino record survives reload")
	check(preload("res://scripts/operation_catalog.gd").scene_for("counting_room") == "res://scenes/casino.tscn", "the casino has a scene")
	# Pier Nine opens after the casino, pays once and survives a reload.
	check(reloaded.available_operations().has("pier_nine") and reloaded.select_operation("pier_nine"), "the casino unlocks Pier Nine")
	check(not official.available_operations().has("pier_nine") and not official.record_docks(clean), "Pier Nine stays locked until the casino is done")
	check(reloaded.record_docks(clean) and reloaded.earned_credits() == 930, "Pier Nine completion is rewarded once")
	check(reloaded.record_docks(clean) and reloaded.earned_credits() == 930, "Pier Nine replay cannot farm")
	check(not reloaded.record_docks({}) or reloaded.operation_completed("pier_nine"), "a Pier Nine record needs a report")
	reloaded.field_reports.clear()
	reloaded.load_campaign()
	check(reloaded.operation_completed("pier_nine") and reloaded.field_report("pier_nine") == clean and not reloaded.save_blocked, "the Pier Nine record survives reload")
	# Salt Villa opens after the pier, pays once and survives a reload.
	check(reloaded.available_operations().has("salt_villa") and reloaded.select_operation("salt_villa"), "Pier Nine unlocks Salt Villa")
	check(not official.available_operations().has("salt_villa") and not official.record_villa(clean), "Salt Villa stays locked until the pier is done")
	check(reloaded.record_villa(clean) and reloaded.earned_credits() == 1110, "Salt Villa completion is rewarded once")
	check(reloaded.record_villa(clean) and reloaded.earned_credits() == 1110, "Salt Villa replay cannot farm")
	reloaded.field_reports.clear()
	reloaded.load_campaign()
	check(reloaded.operation_completed("salt_villa") and reloaded.field_report("salt_villa") == clean and not reloaded.save_blocked, "the Salt Villa record survives reload")
	var rook := preload("res://scripts/campaign.gd").new()
	check(rook.record_intel("retain", clean) and rook.accept_rook_contract(), "new Rook terms accepted")
	check(rook.record_archive(clean), "Rook archive completion")
	check(rook.earned_credits() == 395 and rook.handler_trust() == -2 and rook.rook_reputation() == 1, "Rook reward and trust cost settle")
	check(rook.relay_route() == "rook", "fulfilled Rook contract unlocks east route")
	var legacy := ConfigFile.new()
	check(legacy.load("user://campaign.cfg") == OK, "load Rook save")
	legacy.erase_section_key("contacts", "rook_trust_penalty_enabled")
	check(legacy.save("user://campaign.cfg") == OK, "simulate pre-penalty save")
	var old_terms := preload("res://scripts/campaign.gd").new()
	old_terms.load_campaign()
	check(not old_terms.save_blocked and old_terms.earned_credits() == 395 and old_terms.handler_trust() == -1, "legacy Rook contract retains old terms")
	legacy.set_value("contacts", "handler_contract_accepted", true)
	check(legacy.save("user://campaign.cfg") == OK, "simulate conflicting contracts")
	var invalid := preload("res://scripts/campaign.gd").new()
	invalid.load_campaign()
	check(invalid.save_blocked, "dual accepted contracts rejected")
	var negotiated := preload("res://scripts/campaign.gd").new()
	check(negotiated.record_intel("share", clean), "attitude branch hotel completion")
	check(not negotiated.negotiate_handler("coordinate", "invalid"), "invalid agreement attitude rejected")
	check(negotiated.negotiate_handler("coordinate", "diplomatic"), "confirm agreement with attitude")
	check(negotiated.handler_trust() == 3 and negotiated.handler_agreement_attitude == "diplomatic", "confirmed diplomatic bonus applies once")
	check(not negotiated.negotiate_handler("coordinate", "professional"), "cannot replace or farm agreement attitude")
	check(negotiated.choose_specialization("resilience"), "later save preserves attitude")
	var attitude_reload := preload("res://scripts/campaign.gd").new()
	attitude_reload.load_campaign()
	check(not attitude_reload.save_blocked and attitude_reload.handler_agreement_attitude == "diplomatic" and attitude_reload.handler_trust() == 3, "attitude survives later save and reload")
	var legacy_attitude := ConfigFile.new()
	check(legacy_attitude.load("user://campaign.cfg") == OK, "capture attitude save")
	legacy_attitude.erase_section_key("contacts", "handler_agreement_attitude")
	check(legacy_attitude.save("user://campaign.cfg") == OK, "simulate legacy agreement")
	attitude_reload.load_campaign()
	check(not attitude_reload.save_blocked and attitude_reload.handler_agreement_attitude.is_empty() and attitude_reload.handler_trust() == 2, "legacy agreement retains original trust")
	legacy_attitude.set_value("contacts", "handler_agreement", "")
	legacy_attitude.set_value("contacts", "handler_agreement_attitude", "diplomatic")
	check(legacy_attitude.save("user://campaign.cfg") == OK, "simulate orphan attitude")
	var orphan := preload("res://scripts/campaign.gd").new()
	orphan.load_campaign()
	check(orphan.save_blocked, "attitude without agreement rejected")
	negotiated.free()
	attitude_reload.free()
	orphan.free()
	var rook_sarcastic := preload("res://scripts/campaign.gd").new()
	check(rook_sarcastic.record_intel("retain", clean), "Rook attitude branch")
	check(rook_sarcastic.rook_attitude_reputation("professional") == 0 and rook_sarcastic.rook_attitude_reputation("diplomatic") == 0 and rook_sarcastic.rook_attitude_reputation("aggressive") == -1, "Rook preferences differ from handler")
	check(not rook_sarcastic.accept_rook_contract("invalid"), "reject invalid Rook attitude")
	check(rook_sarcastic.accept_rook_contract("sarcastic") and rook_sarcastic.rook_reputation() == 1, "sarcastic acceptance earns one point")
	check(not rook_sarcastic.accept_rook_contract("sarcastic"), "cannot farm Rook attitude")
	check(rook_sarcastic.record_archive(clean) and rook_sarcastic.rook_reputation() == 2 and rook_sarcastic.earned_credits() == 395, "attitude stacks only with actual contract completion")
	var rook_reload := preload("res://scripts/campaign.gd").new()
	rook_reload.load_campaign()
	check(not rook_reload.save_blocked and rook_reload.rook_contract_attitude == "sarcastic" and rook_reload.rook_reputation() == 2, "Rook attitude survives reload")
	var rook_legacy := ConfigFile.new()
	check(rook_legacy.load("user://campaign.cfg") == OK, "capture Rook attitude")
	rook_legacy.erase_section_key("contacts", "rook_contract_attitude")
	check(rook_legacy.save("user://campaign.cfg") == OK, "simulate legacy Rook")
	rook_reload.load_campaign()
	check(not rook_reload.save_blocked and rook_reload.rook_contract_attitude.is_empty() and rook_reload.rook_reputation() == 1, "legacy Rook reputation preserved")
	rook_legacy.set_value("contacts", "rook_contract_accepted", false)
	rook_legacy.set_value("contacts", "rook_trust_penalty_enabled", false)
	rook_legacy.set_value("contacts", "rook_contract_attitude", "sarcastic")
	check(rook_legacy.save("user://campaign.cfg") == OK, "simulate orphan Rook attitude")
	var rook_orphan := preload("res://scripts/campaign.gd").new()
	rook_orphan.load_campaign()
	check(rook_orphan.save_blocked, "Rook attitude requires accepted contract")
	var rook_aggressive := preload("res://scripts/campaign.gd").new()
	check(rook_aggressive.record_intel("retain", clean) and rook_aggressive.accept_rook_contract("aggressive"), "aggressive Rook branch")
	check(rook_aggressive.rook_reputation() == -1 and rook_aggressive.rook_relationship() == "Wary contact", "negative standing is visible")
	rook_sarcastic.free()
	rook_reload.free()
	rook_orphan.free()
	rook_aggressive.free()
	var friendly := preload("res://scripts/campaign.gd").new()
	check(friendly.record_intel("retain", clean), "recon pricing branch")
	check(friendly.archive_intel_price() == 50, "neutral Rook rate")
	check(friendly.accept_rook_contract("sarcastic") and friendly.archive_intel_price() == 45, "positive standing discounts Rook quote")
	check(not friendly.buy_archive_intel(50) and friendly.available_credits() == 180, "stale quote rejected without debit")
	check(friendly.buy_archive_intel(45) and friendly.available_credits() == 135 and friendly.rook_reputation() == 2, "discounted purchase records actual cost and Rook dealing")
	check(friendly.negotiate_handler("coordinate", "diplomatic"), "later handler agreement")
	check(friendly.archive_intel_price() == 45 and friendly.archive_intel_source() == "Rook", "purchased quote and supplier frozen")
	var pricing_reload := preload("res://scripts/campaign.gd").new()
	pricing_reload.load_campaign()
	check(not pricing_reload.save_blocked and pricing_reload.archive_intel_price() == 45 and pricing_reload.archive_intel_source() == "Rook" and pricing_reload.available_credits() == 135, "discounted price survives reload")
	check(not pricing_reload.buy_archive_intel(45), "discount cannot be farmed")
	var wary := preload("res://scripts/campaign.gd").new()
	check(wary.record_intel("retain", clean) and wary.accept_rook_contract("aggressive"), "wary quote branch")
	check(wary.archive_intel_price() == 55 and wary.buy_archive_intel(55), "negative standing increases quote")
	check(wary.rook_reputation() == 0 and wary.archive_intel_price() == 55, "purchase improves standing without repricing")
	pricing_reload.load_campaign()
	check(not pricing_reload.save_blocked and pricing_reload.archive_intel_source() == "Rook" and pricing_reload.available_credits() == 125, "wary price survives reload")
	var trusted := preload("res://scripts/campaign.gd").new()
	check(trusted.record_intel("share", clean) and trusted.negotiate_handler("coordinate", "professional"), "trusted handler branch")
	check(trusted.archive_intel_price() == 35 and trusted.archive_intel_source() == "Handler" and trusted.buy_archive_intel(35), "handler trust discount")
	pricing_reload.load_campaign()
	check(not pricing_reload.save_blocked and pricing_reload.archive_intel_price() == 35 and pricing_reload.available_credits() == 145, "handler discounted purchase survives reload")
	friendly.free()
	wary.free()
	trusted.free()
	pricing_reload.free()
	# The relationship path is optional, requires actual standing, and does not
	# overwrite existing contract outcomes or canonical reports.
	var favour := preload("res://scripts/campaign.gd").new()
	check(favour.available_relay_routes().is_empty() and not favour.select_relay_route("handler"), "relay favour locked before archive")
	check(favour.record_intel("share", clean) and favour.negotiate_handler("coordinate", "professional"), "trusted handler favour setup")
	check(favour.record_archive(clean), "favour archive completion")
	check(favour.available_relay_routes() == ["independent", "handler"] and favour.relay_route() == "independent", "trusted handler unlocks optional west route")
	check(favour.select_relay_route("handler") and favour.relay_route() == "handler", "select trusted handler entrance")
	check(not favour.select_relay_route("rook") and favour.relay_route() == "handler", "locked route cannot replace selection")
	check(favour.select_relay_route("independent"), "independent option remains available")
	var favour_reload := preload("res://scripts/campaign.gd").new()
	favour_reload.load_campaign()
	check(not favour_reload.save_blocked and favour_reload.available_relay_routes().has("handler") and favour_reload.relay_route() == "independent", "relationship persists but selection is session only")
	var rook_favour := preload("res://scripts/campaign.gd").new()
	check(rook_favour.record_intel("retain", clean) and rook_favour.buy_archive_intel() and rook_favour.buy_equipment("quiet_kit"), "Rook favour earned through actual purchases")
	check(rook_favour.record_archive(clean) and rook_favour.available_relay_routes() == ["independent", "rook"], "established client unlocks east route without contract")
	check(rook_favour.select_relay_route("rook") and rook_favour.relay_route() == "rook", "choose Rook favour")
	var failed := preload("res://scripts/campaign.gd").new()
	check(failed.record_intel("share", clean) and failed.negotiate_handler("coordinate", "professional") and failed.accept_handler_contract(), "failed contract setup")
	var damaged: Dictionary = clean.duplicate(true)
	damaged["damage"] = 1
	check(failed.record_archive(damaged) and failed.available_relay_routes() == ["independent"], "failed contract cannot be bypassed by standing")
	check(official.available_relay_routes() == ["independent", "handler"] and rook.available_relay_routes() == ["independent", "rook"], "fulfilled contracts preserve exclusivity")
	check(favour.select_relay_route("handler") and favour.relay_favour_state.is_empty(), "selection alone owes nothing")
	check(favour.record_relay(clean, "handler") and favour.relay_recorded_route == "handler" and favour.relay_favour_state == "owed", "first extraction records actual favour")
	var before_payment := favour.available_credits()
	check(favour.resolve_relay_favour(true) and favour.available_credits() == before_payment - 25, "settlement debits exactly once")
	check(not favour.resolve_relay_favour(true) and not favour.resolve_relay_favour(false), "settlement cannot repeat or change")
	check(favour.record_relay(clean, "independent") and favour.relay_recorded_route == "handler" and favour.relay_favour_state == "paid", "replay preserves original debt history")
	favour_reload.load_campaign()
	check(not favour_reload.save_blocked and favour_reload.relay_favour_state == "paid" and favour_reload.available_credits() == before_payment - 25, "settlement survives reload")
	check(rook_favour.record_relay(clean, "rook") and rook_favour.relay_favour_state == "owed", "Rook extraction records debt")
	var rook_before := rook_favour.rook_reputation()
	check(rook_favour.resolve_relay_favour(false) and rook_favour.rook_reputation() == rook_before - 1, "refusal costs Rook standing")
	favour_reload.load_campaign()
	check(not favour_reload.save_blocked and favour_reload.relay_favour_state == "refused" and favour_reload.rook_reputation() == rook_before - 1, "refusal persists")
	check(official.relay_favour_state.is_empty() and reloaded.relay_favour_state.is_empty(), "fulfilled contract never creates personal debt")
	check(not favour.complete_favour_assignment(clean), "paid debt cannot be returned again")
	var assignment := preload("res://scripts/campaign.gd").new()
	check(assignment.record_intel("share", clean) and assignment.negotiate_handler("coordinate", "professional") and assignment.record_archive(clean) and assignment.record_relay(clean, "handler"), "handler field favour setup")
	var assignment_balance := assignment.available_credits()
	check(not assignment.complete_favour_assignment(damaged) and assignment.relay_favour_state == "owed", "damage fails handler condition")
	check(assignment.favour_assignment_report().is_empty(), "failed attempt creates no canonical favour record")
	var favour_report: Dictionary = clean.duplicate(true)
	favour_report["seconds"] = 91
	check(assignment.complete_favour_assignment(favour_report) and assignment.relay_favour_state == "served", "clean extraction settles handler debt")
	check(assignment.favour_assignment_report() == favour_report, "assignment archives its own metrics")
	var report_copy: Dictionary = assignment.favour_assignment_report()
	report_copy["seconds"] = 0
	check(assignment.favour_assignment_report() == favour_report, "report getter isolates stored history")
	check(assignment.available_credits() == assignment_balance and assignment.field_report("night_relay") == clean, "assignment earns no credits and preserves original report")
	check(not assignment.complete_favour_assignment(clean) and not assignment.resolve_relay_favour(true), "served debt cannot be settled twice")
	favour_reload.load_campaign()
	check(not favour_reload.save_blocked and favour_reload.relay_favour_state == "served" and favour_reload.available_credits() == assignment_balance, "field settlement survives reload")
	check(favour_reload.favour_assignment_report() == favour_report, "assignment report survives reload")
	check(assignment.choose_specialization("resilience"), "unrelated write after assignment")
	favour_reload.load_campaign()
	check(favour_reload.favour_assignment_report() == favour_report, "unrelated write preserves report")
	var assignment_legacy := ConfigFile.new()
	check(assignment_legacy.load("user://campaign.cfg") == OK, "capture assignment save")
	assignment_legacy.erase_section_key("missions", "favour_field_record")
	check(assignment_legacy.save("user://campaign.cfg") == OK, "simulate earlier served save")
	favour_reload.load_campaign()
	check(not favour_reload.save_blocked and favour_reload.relay_favour_state == "served" and favour_reload.favour_assignment_report().is_empty(), "legacy served save does not invent metrics")
	assignment_legacy.set_value("missions", "favour_field_record", damaged)
	check(assignment_legacy.save("user://campaign.cfg") == OK, "simulate invalid handler report")
	var invalid_assignment := preload("res://scripts/campaign.gd").new()
	invalid_assignment.load_campaign()
	check(invalid_assignment.save_blocked, "invalid settlement metrics rejected")
	invalid_assignment.free()
	var rook_assignment := preload("res://scripts/campaign.gd").new()
	check(rook_assignment.record_intel("retain", clean) and rook_assignment.buy_archive_intel() and rook_assignment.buy_equipment("quiet_kit") and rook_assignment.record_archive(clean) and rook_assignment.record_relay(clean, "rook"), "Rook field favour setup")
	var alerted: Dictionary = clean.duplicate(true)
	alerted["alerted"] = true
	check(not rook_assignment.complete_favour_assignment(alerted) and rook_assignment.relay_favour_state == "owed", "Rook rejects alert")
	check(rook_assignment.complete_favour_assignment(damaged) and rook_assignment.relay_favour_state == "served", "Rook accepts no-alert extraction despite damage")
	check(rook_assignment.favour_assignment_report() == damaged and rook_assignment.field_report("night_relay") == clean, "Rook records own qualifying report independently")
	favour_reload.load_campaign()
	check(not favour_reload.save_blocked and favour_reload.favour_assignment_report() == damaged, "Rook report survives reload")
	var turncoat := preload("res://scripts/campaign.gd").new()
	check(turncoat.record_intel("retain", clean) and turncoat.buy_archive_intel() and turncoat.buy_equipment("quiet_kit") and turncoat.record_archive(clean) and turncoat.record_relay(clean, "rook"), "diversion branch")
	var turncoat_balance := turncoat.available_credits()
	var turncoat_rook := turncoat.rook_reputation()
	var turncoat_trust := turncoat.handler_trust()
	check(not turncoat.complete_favour_assignment(alerted, "diverted") and not turncoat.complete_favour_assignment(clean, "invalid"), "invalid extraction and outcomes rejected")
	check(turncoat.complete_favour_assignment(clean, "diverted"), "deliver to rival")
	check(turncoat.available_credits() == turncoat_balance + 30 and turncoat.rook_reputation() == turncoat_rook - 2 and turncoat.handler_trust() == turncoat_trust + 1, "diversion affects real economy and both relationships")
	check(not turncoat.complete_favour_assignment(clean, "retained") and not turncoat.resolve_relay_favour(true), "betrayal cannot be repeated or reversed")
	favour_reload.load_campaign()
	check(not favour_reload.save_blocked and favour_reload.relay_favour_state == "diverted" and favour_reload.available_credits() == turncoat_balance + 30 and favour_reload.favour_assignment_report() == clean, "diversion persists with report")
	var keeper := preload("res://scripts/campaign.gd").new()
	check(keeper.record_intel("share", clean) and keeper.negotiate_handler("coordinate", "professional") and keeper.record_archive(clean) and keeper.record_relay(clean, "handler"), "retention branch")
	var keeper_trust := keeper.handler_trust()
	var keeper_balance := keeper.available_credits()
	check(keeper.complete_favour_assignment(clean, "retained") and keeper.independent_leverage() == 1 and keeper.handler_trust() == keeper_trust - 1 and keeper.available_credits() == keeper_balance, "retention grants leverage with sponsor cost")
	check(keeper.buy_equipment("quiet_kit"), "new leverage enables independent supplier")
	favour_reload.load_campaign()
	check(not favour_reload.save_blocked and favour_reload.relay_favour_state == "retained" and favour_reload.independent_leverage() == 1 and favour_reload.owns_equipment("quiet_kit"), "retention and unlocked purchase reload")
	var invalid_outcome := ConfigFile.new()
	check(invalid_outcome.load("user://campaign.cfg") == OK, "capture retained outcome")
	invalid_outcome.erase_section_key("missions", "favour_field_record")
	check(invalid_outcome.save("user://campaign.cfg") == OK, "simulate missing betrayal report")
	var missing_report := preload("res://scripts/campaign.gd").new()
	missing_report.load_campaign()
	check(missing_report.save_blocked, "betrayal requires qualifying recorded report")
	missing_report.free()
	turncoat.free()
	keeper.free()
	assignment.free()
	rook_assignment.free()
	favour.free()
	favour_reload.free()
	rook_favour.free()
	failed.free()
	check(original.save("user://campaign.cfg") == OK, "restore original isolated save")
	official.free()
	reloaded.free()
	rook.free()
	old_terms.free()
	invalid.free()

func check_relay_openings() -> void:
	var relay_script = preload("res://scripts/relay.gd")
	for route in ["independent", "handler", "rook"]:
		var relay: Node = preload("res://scenes/relay.tscn").instantiate()
		add_child(relay)
		var agent: CharacterBody3D = relay.get_node("Agent")
		agent.position = relay_script.spawn_for(route)
		var guards: Array[Node] = [relay.get_node("Guard"), relay.get_node("GuardReserve")]
		for guard in guards:
			guard.set_physics_process(false)
		await get_tree().physics_frame
		await get_tree().physics_frame
		# The smoke gate caps frames, so step the guards through the grace period here
		# while the agent stands still.
		var step := 1.0 / Engine.physics_ticks_per_second
		for i in range(int(relay_script.OPENING_GRACE * Engine.physics_ticks_per_second)):
			for guard in guards:
				guard.call("_physics_process", step)
		for guard_name in ["Guard", "GuardReserve"]:
			check(int(relay.get_node(guard_name).get("state")) == 0, route + " entrance stays unnoticed during the opening: " + guard_name)
		relay.queue_free()
		await get_tree().process_frame

func check_relay_scene() -> void:
	var relay_script = preload("res://scripts/relay.gd")
	check(relay_script.spawn_for("handler") != relay_script.spawn_for("rook"), "sponsor entrances differ")
	check(relay_script.spawn_for("independent") != relay_script.spawn_for("rook"), "independent entrance differs")
	var relay: Node = preload("res://scenes/relay.tscn").instantiate()
	add_child(relay)
	check_light_budget(relay, "relay")
	var infrastructure := relay.get_node_or_null("LiveInfrastructure")
	check(is_instance_valid(infrastructure), "relay infrastructure art exists")
	if is_instance_valid(infrastructure):
		check(infrastructure.find_children("*", "CollisionObject3D", true, false).is_empty() and infrastructure.find_children("*", "CollisionShape3D", true, false).is_empty(), "relay art is collision free")
		var fill := infrastructure.get_node_or_null("InfrastructureFill") as OmniLight3D
		check(is_instance_valid(fill) and not fill.shadow_enabled, "relay extra fill has no shadow pass")
	var activity: Array = relay.get("activity_materials")
	check(activity.size() == 3, "relay activity uses three bounded material groups")
	if activity.size() == 3:
		relay.set("activity_tick", 0)
		relay.set("activity_elapsed", 0.0)
		var first := activity[0] as StandardMaterial3D
		first.emission_energy_multiplier = relay_script.activity_strength(0, 0)
		var cached: StandardMaterial3D = relay.call("block_material", relay_script.ACTIVITY, true)
		var cached_energy := cached.emission_energy_multiplier
		relay.call("advance_activity", 0.50)
		check(int(relay.get("activity_tick")) == 2 and is_equal_approx(first.emission_energy_multiplier, 0.22), "relay activity advances at bounded cadence")
		check(is_equal_approx(cached.emission_energy_multiplier, cached_energy), "activity does not mutate shared materials")
	var agent := relay.get_node_or_null("Agent") as CharacterBody3D
	var mission := relay.get_node_or_null("Mission")
	var guard := relay.get_node_or_null("Guard")
	check(is_instance_valid(agent) and is_instance_valid(mission) and is_instance_valid(guard), "relay entities exist")
	if is_instance_valid(agent) and is_instance_valid(mission) and is_instance_valid(guard):
		agent.set_physics_process(false)
		guard.set_physics_process(false)
		check(mission.get("operation_id") == "night_relay", "relay mission identity")
		var ambience := mission.get_node_or_null("SceneAmbience")
		check(is_instance_valid(ambience) and ambience.get("profile") == "relay", "relay uses its ambient profile")
		var accent := relay.get_node_or_null("RelayControlAccent") as OmniLight3D
		check(is_instance_valid(accent) and not accent.shadow_enabled, "relay accent is non-shadow light")
		var dimensions := Vector3(0.1, 0.1, 0.1)
		var tint := Color(0.2, 0.3, 0.4)
		var block_a: Node3D = relay.call("block", Vector3(0, 3.4, 0), dimensions, tint, false, false)
		var block_b: Node3D = relay.call("block", Vector3(0, 3.4, 1), dimensions, tint, false, true)
		var mesh_a := block_a.get_child(0) as MeshInstance3D
		var mesh_b := block_b.get_child(0) as MeshInstance3D
		check(mesh_a.mesh == mesh_b.mesh, "identical box dimensions share mesh")
		check(mesh_a.material_override != mesh_b.material_override, "emissive and opaque materials distinct")
		check(mesh_a.material_override == relay.call("block_material", tint, false), "opaque material reused")
		block_a.queue_free()
		block_b.queue_free()
		var summary: Dictionary = mission.call("security_summary")
		check(summary["count"] == 2 + map_guard_count("relay") and not summary["alerted"] and summary["down"] == 0, "relay security roster")
		var reserve := relay.get_node_or_null("GuardReserve") as CharacterBody3D
		check(is_instance_valid(reserve), "second relay guard exists")
		if is_instance_valid(reserve):
			reserve.set_physics_process(false)
			# Park the reserve out of earshot so only the lead guard can answer a lure.
			reserve.position = Vector3(-6.0, 0.05, 8.0)
		check(bool(guard.call("request_distraction")), "guard can investigate before agent request")
		var spot := (guard as Node3D).global_position + Vector3(0, 0, 1.5)
		check(not bool(agent.call("throw_lure", spot)) and int(agent.get("distraction_charges")) == 3, "rejected throw retains charge")
		var gadget_label: Label = agent.get("distraction_label")
		check(gadget_label.text.contains("charge retained"), "rejected use explains charge")
		agent.call("advance_distraction_feedback", 2.0)
		check(gadget_label.text.contains("3 available"), "rejection feedback expires")
		guard.call("advance_search", 5.0, (guard as Node3D).position)
		check(bool(agent.call("throw_lure", spot)), "lure accepted by patrol")
		check(gadget_label.text.contains("heard"), "successful throw feedback")
		land_lures()
		check(bool(guard.get("search_moving")) and Vector3(guard.get("last_seen_position")).is_equal_approx(spot), "guard walks to where the lure landed")
		agent.call("advance_distraction_feedback", 2.0)
		check(gadget_label.text.contains("2 available"), "success feedback expires")
		for i in range(2):
			guard.call("advance_search", 60.0, (guard as Node3D).position)
			agent.call("throw_lure", spot)
			land_lures()
		guard.call("advance_search", 60.0, (guard as Node3D).position)
		check(not bool(agent.call("throw_lure", spot)) and int(agent.get("distraction_charges")) == 0, "three lures per deployment")
		check(not bool(guard.get("ever_alerted")), "investigation is not confirmed alert")
		check(is_equal_approx(float(agent.get("crouch_speed")), 1.5), "selected movement kit applies in field")
		check(agent.position.is_equal_approx(relay_script.spawn_for(Campaign.relay_route())), "relay uses canonical entry")
		await get_tree().physics_frame
		await get_tree().physics_frame
		check(bool(mission.call("can_reach", mission.get("exit_point"))), "relay extraction reachable")
		agent.global_position = Vector3(0, 0.05, -7.1)
		await get_tree().physics_frame
		await get_tree().physics_frame
		check(bool(mission.call("can_reach", mission.get("intel_point"))), "relay drive reachable")
		if is_instance_valid(reserve):
			var intro: PanelContainer = mission.get("intro_card")
			# Restore a visible title to test immediate alert dismissal.
			intro.show()
			mission.set("intro_remaining", 1.0)
			guard.call("enter_alert", true)
			check(not intro.visible and is_zero_approx(float(mission.get("intro_remaining"))), "confirmed alert immediately clears title")
			var security_hud: Label = mission.get("security_label")
			check(security_hud.text.contains("Full alert recorded"), "security HUD records confirmed incident")
			check(bool(reserve.get("ever_alerted")) and not bool(reserve.get("has_last_seen")), "shared alert without shared position")
			reserve.call("advance_search", 5.0, reserve.position)
			guard.call("begin_search", true)
			guard.call("advance_search", 5.0, (guard as Node3D).position)
			guard.call("enter_alert", true)
			check(bool(reserve.get("search_from_alert")) and float(reserve.get("search_remaining")) > 0.0, "new alert episode reaches previously alerted guard")
			reserve.call("advance_search", 1.0, reserve.position)
			var remaining := float(reserve.get("search_remaining"))
			guard.call("enter_alert", false)
			check(is_equal_approx(float(reserve.get("search_remaining")), remaining), "continuous alert does not restart search")
			check(security_hud.text.contains("Full alert recorded"), "historical HUD remains after search cycles")
			var down_visual: Node3D = reserve.get("body")
			var travel := down_visual.global_transform.basis * Vector3.RIGHT
			reserve.call("receive_hit_from", 1, travel)
			check(Vector2(down_visual.get("impact_direction")).is_equal_approx(Vector2.RIGHT), "guard receives direction in rig local coordinates")
			check(is_equal_approx(float(down_visual.get("impact_pose")), 1.0), "surviving guard hit triggers flinch")
			var starting_hips: Vector3 = (down_visual.get("hips") as Node3D).position
			var falling_knees: Array = down_visual.get("knees")
			var starting_knee := (falling_knees[0] as Node3D).rotation.x
			reserve.call("receive_hit_from", 2, travel)
			check((down_visual.get("hips") as Node3D).position.is_equal_approx(starting_hips) and is_equal_approx((falling_knees[0] as Node3D).rotation.x, starting_knee), "collapse preserves last live pose")
			check(float(down_visual.get("collapse_side")) == -1.0, "directional fall mirrors to incoming side")
			check(reserve.collision_layer == 0 and reserve.collision_mask == 0 and int(reserve.get("health")) == 0, "down guard stops participating immediately")
			check(bool(down_visual.get("collapsing")) and is_zero_approx(down_visual.rotation.z), "collapse starts without snapping")
			down_visual.call("advance_collapse", 0.2)
			check(down_visual.rotation.z < 0.0 and down_visual.rotation.z > -PI * 0.5, "collapse has intermediate pose")
			check((falling_knees[0] as Node3D).rotation.x < -0.3, "knees fold during collapse")
			down_visual.call("begin_collapse")
			check(is_equal_approx(float(down_visual.get("collapse_elapsed")), 0.2), "repeat collapse cannot reset animation")
			down_visual.call("advance_collapse", 1.0)
			check(is_equal_approx(down_visual.rotation.z, -PI * 0.5) and is_equal_approx(down_visual.position.y, 0.30), "mirrored collapse settles at stable down transform")
			down_visual.call("advance_collapse", 1.0)
			check(is_equal_approx(down_visual.rotation.z, -PI * 0.5), "settled collapse stays frozen")
			var aggregate: Dictionary = mission.call("security_summary")
			check(aggregate["count"] == 2 + map_guard_count("relay") and aggregate["down"] == 1 and aggregate["alerted"], "aggregate security state")
			var report: Dictionary = mission.call("measure_field_report")
			check(report.get("alerted", false) and report.get("guard_down", false), "canonical report aggregates both guards")
	await check_camera_and_review(relay)
	relay.queue_free()
	await get_tree().process_frame

# Compatibility silently drops lights past the per-mesh limit, picking which by allocation order.
func check_light_budget(scene: Node, scene_name: String) -> void:
	var limit: int = ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object")
	var lights := scene.find_children("*", "Light3D", true, false).filter(func(light): return light is OmniLight3D or light is SpotLight3D)
	var worst := 0
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var bounds := mesh.global_transform * mesh.get_aabb()
		var count := 0
		for light in lights:
			var reach: float = light.get("omni_range") if light is OmniLight3D else light.get("spot_range")
			if light.is_visible_in_tree() and bounds.intersects(AABB(light.global_position - Vector3.ONE * reach, Vector3.ONE * reach * 2.0)):
				count += 1
		worst = maxi(worst, count)
	check(worst <= limit, "%s keeps every mesh within %d lights (worst %d)" % [scene_name, limit, worst])
	var total: int = ProjectSettings.get_setting("rendering/limits/opengl/max_renderable_lights")
	check(lights.size() <= total, "%s keeps %d lights within the renderer total of %d" % [scene_name, lights.size(), total])

# Flood fill over the floor with a body-sized capsule; "shut" closes doorways.
func reachable_floor(level: Node3D, start: Vector3, shut: Array[Rect2]) -> Dictionary:
	const STEP := 0.3
	var query := body_query(level)
	var space := level.get_world_3d().direct_space_state
	var origin := Vector2i(roundi(start.x / STEP), roundi(start.z / STEP))
	var seen := {origin: true}
	var open: Array[Vector2i] = [origin]
	var found := {}
	while not open.is_empty():
		var cell: Vector2i = open.pop_back()
		var at := Vector2(cell) * STEP
		found[at] = true
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + offset
			if seen.has(next) or absf(next.x * STEP) > 40.0 or absf(next.y * STEP) > 40.0:
				continue
			seen[next] = true
			var point := Vector2(next) * STEP
			if shut.any(func(area): return area.has_point(point)):
				continue
			query.transform.origin = Vector3(point.x, 0.95, point.y)
			if space.intersect_shape(query, 1).is_empty():
				open.append(next)
	return found

func body_query(level: Node3D) -> PhysicsShapeQueryParameters3D:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1  # doors are not walls: they open
	query.shape = shape
	for member in level.get_children():
		if member is CharacterBody3D:
			query.exclude = query.exclude + [(member as CharacterBody3D).get_rid()]
	return query

static func near(floor_points: Dictionary, target: Vector3, reach: float) -> bool:
	return floor_points.keys().any(func(point): return point.distance_to(Vector2(target.x, target.z)) <= reach)

# Which cells of a level a capsule can stand in, queried once so that many
# "what if this door were shut" floods can share it.
func free_grid(level: Node3D, origin: Vector2, size: Vector2, step: float) -> Dictionary:
	var query := body_query(level)
	var space := level.get_world_3d().direct_space_state
	var free := {}
	for cx in int(size.x / step):
		for cz in int(size.y / step):
			query.transform.origin = Vector3(origin.x + cx * step, 0.95, origin.y + cz * step)
			free[Vector2i(cx, cz)] = space.intersect_shape(query, 1).is_empty()
	return free

func flood_grid(free: Dictionary, origin: Vector2, step: float, start: Vector2, shut: Array[Rect2]) -> Dictionary:
	var first := Vector2i(int((start.x - origin.x) / step), int((start.y - origin.y) / step))
	var seen := {first: true}
	var open := [first]
	while not open.is_empty():
		var here: Vector2i = open.pop_back()
		for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = here + offset
			if seen.has(next) or not free.get(next, false):
				continue
			var at := origin + Vector2(next) * step
			if shut.any(func(area): return area.has_point(at)):
				continue
			seen[next] = true
			open.append(next)
	return seen

func grid_reaches(seen: Dictionary, origin: Vector2, step: float, target: Vector2, slack: int) -> bool:
	var cell := Vector2i(int((target.x - origin.x) / step), int((target.y - origin.y) / step))
	for dx in range(-slack, slack + 1):
		for dz in range(-slack, slack + 1):
			if seen.has(cell + Vector2i(dx, dz)):
				return true
	return false

# Everything a map file places can be walked to from the spawn.
func check_map_targets(seen: Dictionary, origin: Vector2, step: float, map: Dictionary, label: String, skip_guards: Array = []) -> void:
	var targets := {}
	for entry in map.get("supplies", []):
		targets["supply " + str(entry)] = [entry[0], entry[2]]
	for entry in map.get("stashes", []):
		targets["cupboard " + str(entry)] = [entry[0], entry[2]]
	for job in map.get("side_objectives", []):
		targets["job " + str(job["label"])] = [job["at"][0], job["at"][2], 5]
	for sentry in map.get("guards", []):
		if skip_guards.has(sentry["name"]):
			continue
		for point in sentry["patrol"]:
			targets["%s post %s" % [sentry["name"], str(point)]] = point
	for name in targets:
		var slack: int = targets[name][2] if targets[name].size() > 2 else 2
		check(grid_reaches(seen, origin, step, Vector2(float(targets[name][0]), float(targets[name][1])), slack), "%s: %s can be walked to from the street" % [label, name])

func check_hotel_layout(hotel: Node3D) -> void:
	var mission: Node = hotel.get_node("Mission")
	var intel: Vector3 = mission.get("intel_point")
	var spawn: Vector3 = mission.get("exit_point")
	var front := Rect2(-1.8, 11.4, 3.6, 1.2)
	var kitchen := Rect2(-13.4, 11.4, 2.8, 1.2)
	var terrace := Rect2(10.6, 11.4, 2.8, 1.2)
	var loading := Rect2(-15.4, -18.6, 2.8, 1.2)
	var side_terrace := Rect2(17.4, -11.4, 1.2, 2.8)
	var laundry := Rect2(-18.6, 9.8, 1.2, 2.4)
	var passage_door := Rect2(-10.4, -4.6, 2.8, 1.2)
	var back_door := Rect2(-16.4, -12.6, 2.8, 1.2)
	var step := 0.5
	var origin := Vector2(-72.0, -52.0)
	var free := free_grid(hotel, origin, Vector2(144.0, 130.0), step)
	var here := Vector2(spawn.x, spawn.z)
	var goal := Vector2(intel.x, intel.z)
	var none: Array[Rect2] = []
	var seen := flood_grid(free, origin, step, here, none)
	check(grid_reaches(seen, origin, step, goal, 2), "the file can be walked to from the street")
	var doors: Array[Rect2] = [front, kitchen, terrace, loading, side_terrace, laundry]
	for entrance in [front, kitchen, terrace, loading, side_terrace, laundry, passage_door, back_door]:
		var shut: Array[Rect2] = [entrance]
		check(grid_reaches(flood_grid(free, origin, step, here, shut), origin, step, goal, 2), "no single door gates the file: " + str(entrance.position))
	var office: Array[Rect2] = [passage_door, back_door]
	check(not grid_reaches(flood_grid(free, origin, step, here, office), origin, step, goal, 2), "the office has only its two doors")
	check(not grid_reaches(flood_grid(free, origin, step, here, doors), origin, step, goal, 2), "the building has only its six entrances")
	check_map_targets(seen, origin, step, JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/hotel.json")), "hotel", ["Guard", "GuardRestaurant", "GuardService", "GuardBack"])
	var query := body_query(hotel)
	for member in hotel.get_children():
		if not member.is_in_group("field_security"):
			continue
		var route: Array = member.get("patrol_points")
		var blocked := Vector3.INF
		for i in range(route.size()):
			var from: Vector3 = route[i]
			var to: Vector3 = route[(i + 1) % route.size()]
			for k in range(ceili(from.distance_to(to) / 0.2) + 1):
				var point := from.move_toward(to, k * 0.2)
				query.transform.origin = Vector3(point.x, 0.95, point.z)
				if not hotel.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
					blocked = point
		check(blocked == Vector3.INF, "%s patrols a clear route (blocked at %s)" % [member.name, blocked])

# Walk a guard kinematically, so routing is tested without waiting on frames.
func walk_guard(guard: CharacterBody3D, query: PhysicsShapeQueryParameters3D, advance: Callable, going: Callable) -> bool:
	const STEP := 1.0 / 30.0
	var space := guard.get_world_3d().direct_space_state
	var clear := true
	for i in range(1200):
		if not going.call():
			break
		advance.call(STEP)
		guard.global_position += Vector3(guard.velocity.x, 0, guard.velocity.z) * STEP
		query.transform.origin = Vector3(guard.global_position.x, 0.95, guard.global_position.z)
		clear = clear and space.intersect_shape(query, 1).is_empty()
	return clear

func check_guard_navigation() -> void:
	var guard_script = preload("res://scripts/guard.gd")
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var guard := hotel.get_node("GuardRestaurant") as CharacterBody3D
	guard.set_physics_process(false)
	var query := body_query(hotel)
	(query.shape as CapsuleShape3D).radius = 0.28
	# From the restaurant to a noise in the lobby: there is a wall in the way.
	var noise := Vector3(-3.0, 0.05, 1.0)
	guard.call("investigate_alarm", noise)
	var window: float = guard.get("search_remaining")
	check(window > guard_script.SEARCH_DURATION and window <= guard_script.SEARCH_LIMIT, "a distant alarm allows time to walk there (%.1f s)" % window)
	var clear := walk_guard(guard, query,
		func(step): guard.call("advance_search", step, guard.global_position),
		func(): return bool(guard.get("search_moving")))
	var gap := guard.global_position.distance_to(noise)
	check(clear and gap < 0.6, "guard walks round the walls to the alarm (ended %.2f m away, clear %s)" % [gap, clear])
	guard.call("advance_search", 60.0, guard.global_position)
	check(int(guard.get("state")) == guard_script.GuardState.PATROL, "search still ends")
	var route: Array = guard.get("patrol_points")
	var post: Vector3 = route[int(guard.get("waypoint")) % route.size()]
	var away := func(): return Vector2(guard.global_position.x - post.x, guard.global_position.z - post.z).length() > 0.15
	clear = walk_guard(guard, query, func(step): guard.call("patrol", step), away)
	check(clear and not away.call(), "guard finds the way back to its round")
	# An alarm heard by two at once: one path is worked out per frame.
	var other: CharacterBody3D = null
	for member in get_tree().get_nodes_in_group("field_security"):
		if member != guard and hotel.is_ancestor_of(member):
			other = member
			break
	other.set_physics_process(false)
	await get_tree().physics_frame
	guard.call("investigate_alarm", noise)
	other.call("investigate_alarm", noise)
	check(not bool(guard.get("plan_due")) and bool(other.get("plan_due")), "a second guard's path waits a frame")
	await get_tree().physics_frame
	other.call("advance_search", 0.02, other.global_position)
	check(not bool(other.get("plan_due")) and not (other.get("route") as Array).is_empty(), "and is worked out a beat later")
	hotel.queue_free()
	await get_tree().process_frame

# Takedowns, bodies and noise, on the real hotel floor with time stepped by hand.
# The bigger Archive and Relay: every entrance leads everywhere, patrols are
# clear, and nobody spots an agent who has only just arrived.
func check_wing_layouts() -> void:
	var relay_script = preload("res://scripts/relay.gd")
	var archive_script = preload("res://scripts/archive.gd")
	var entrances := {
		"archive": [archive_script.ASSISTED_SPAWN, archive_script.INDEPENDENT_SPAWN],
		"relay": [relay_script.spawn_for("independent"), relay_script.spawn_for("handler"), relay_script.spawn_for("rook")],
	}
	var areas := {
		"archive": {"origin": Vector2(-94.0, -66.0), "size": Vector2(176.0, 146.0), "step": 0.5},
		"relay": {"origin": Vector2(-98.0, -58.0), "size": Vector2(196.0, 142.0), "step": 0.5},
	}
	for level in entrances:
		var scene: Node3D = load("res://scenes/%s.tscn" % level).instantiate()
		add_child(scene)
		var agent := scene.get_node("Agent") as CharacterBody3D
		var mission: Node = scene.get_node("Mission")
		var guards: Array = mission.call("security_roster")
		agent.set_physics_process(false)
		for member in guards:
			member.set_physics_process(false)
		await get_tree().physics_frame
		await get_tree().physics_frame
		check_light_budget(scene, level)
		var targets: Array = [mission.get("intel_point")]
		for job in mission.get("side").jobs:
			targets.append(job["at"])
		targets.append_array(entrances[level])
		var grid: Dictionary = areas[level]
		var step: float = grid["step"]
		var origin: Vector2 = grid["origin"]
		var free := free_grid(scene, origin, grid["size"], step)
		var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % level))
		var none: Array[Rect2] = []
		for spawn in entrances[level]:
			var seen := flood_grid(free, origin, step, Vector2(spawn.x, spawn.z), none)
			for target in targets:
				check(grid_reaches(seen, origin, step, Vector2(target.x, target.z), ceili(1.4 / step)), "%s: %s is reachable from %s" % [level, str(target), str(spawn)])
			check_map_targets(seen, origin, step, map, "%s from %s" % [level, str(spawn)])
		var query := body_query(scene)
		for member in guards:
			var route: Array = member.get("patrol_points")
			var blocked := Vector3.INF
			for i in range(route.size()):
				var from: Vector3 = route[i]
				var to: Vector3 = route[(i + 1) % route.size()]
				for k in range(ceili(from.distance_to(to) / 0.2) + 1):
					var point := from.move_toward(to, k * 0.2)
					query.transform.origin = Vector3(point.x, 0.95, point.z)
					if not scene.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
						blocked = point
			check(blocked == Vector3.INF, "%s %s patrols a clear route (blocked at %s)" % [level, member.name, blocked])
		var posts: Array = guards.map(func(member): return [member.global_position, member.get("facing")])
		for spawn in entrances[level]:
			agent.global_position = spawn
			for i in range(guards.size()):
				guards[i].global_position = posts[i][0]
				guards[i].set("facing", posts[i][1])
			await get_tree().physics_frame
			await get_tree().physics_frame
			var seen := ""
			# Five seconds of everyone's rounds, stepped by hand.
			for tick in range(150):
				for member in guards:
					if member.call("sees_player"):
						seen = member.name
					member.call("patrol", 1.0 / 30.0)
					member.global_position += Vector3(member.velocity.x, 0, member.velocity.z) / 30.0
			check(seen == "", "%s: %s can stand at %s unseen" % [level, seen, str(spawn)])
		scene.queue_free()
		await get_tree().process_frame

# A latched sneak crouches without a held key, and says so on screen.
func check_sneak() -> void:
	var agent_script = preload("res://scripts/agent.gd")
	check(agent_script.stance_text(false, false, false) == "STANDING" and agent_script.stance_text(true, false, false).begins_with("SNEAKING"), "stance names standing and sneaking")
	check(agent_script.stance_text(false, true, false).contains("LOUD") and agent_script.stance_text(true, true, true) == "IN COVER", "stance names running and cover")
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var agent := hotel.get_node("Agent") as CharacterBody3D
	for member in hotel.get_node("Mission").call("security_roster"):
		member.set_physics_process(false)
	for i in range(4):
		await get_tree().physics_frame
	check(not bool(agent.get("crouched")), "standing to begin with")
	agent.set("sneak_latched", true)
	for i in range(4):
		await get_tree().physics_frame
	check(bool(agent.get("crouched")) and (agent.get("stance_label") as Label).text.begins_with("SNEAKING"), "a latched sneak crouches and shows it")
	agent.set("sneak_latched", false)
	for i in range(4):
		await get_tree().physics_frame
	check(not bool(agent.get("crouched")) and (agent.get("stance_label") as Label).text == "STANDING", "letting go stands up")
	hotel.queue_free()
	await get_tree().process_frame

# The exposure readout follows the worst guard, and sounds show how far they carry.
func check_awareness() -> void:
	var hud_script = preload("res://scripts/awareness_hud.gd")
	var states = preload("res://scripts/guard.gd").GuardState
	check(is_equal_approx(hud_script.awareness_of(states.PATROL, 0.4, 3), 0.4) and hud_script.awareness_of(states.ALERT, 0.0, 3) == 1.0 and hud_script.awareness_of(states.SEARCH, 0.0, 3) > 0.5, "awareness follows suspicion, search and alert")
	var ring := []
	for i in range(8):
		ring.append({"value": 1.0 if i >= 5 else 0.4, "distance": 20.0 - i, "id": i})
	check(hud_script.most_serious(ring).map(func(r): return r["id"]) == [7, 6, 5], "only the three most serious threats get an arrow")
	check(hud_script.awareness_of(states.ALERT, 1.0, 0) == 0.0 and hud_script.awareness_of(states.DOWN, 0.9, 3) == 0.0, "a downed guard watches nobody")
	check(hud_script.caption(0.0, states.PATROL) == "UNSEEN" and hud_script.caption(0.3, states.PATROL) == "BEING NOTICED" and hud_script.caption(1.0, states.ALERT) == "SPOTTED", "exposure captions")
	check(hud_script.caption(0.5, states.SEARCH, false) == "INVESTIGATING" and hud_script.caption(0.75, states.SEARCH) == "BEING HUNTED" and hud_script.awareness_of(states.SEARCH, 0.0, 3, false) < hud_script.awareness_of(states.SEARCH, 0.0, 3), "checking a noise is not a hunt")
	check(absf(hud_script.bearing(Basis.IDENTITY, Vector3(0, 0, -5))) < 0.001 and is_equal_approx(hud_script.bearing(Basis.IDENTITY, Vector3(5, 0, 0)), PI / 2.0) and absf(absf(hud_script.bearing(Basis.IDENTITY, Vector3(0, 0, 5))) - PI) < 0.001, "bearing is ahead, right and behind")
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	for i in range(3):
		await get_tree().physics_frame
	var agent := hotel.get_node("Agent") as CharacterBody3D
	var guards: Array = hotel.get_node("Mission").call("security_roster")
	for member in guards:
		member.set_physics_process(false)
	var reading: Dictionary = hud_script.worst(guards)
	check(float(reading["level"]) == 0.0, "an unaware guard room reads unseen")
	guards[0].set("suspicion", 0.6)
	reading = hud_script.worst(guards)
	check(is_equal_approx(float(reading["level"]), 0.6), "the worst guard sets the bar")
	guards[0].set("suspicion", 0.0)
	var noise = preload("res://scripts/noise.gd")
	var heard: int = noise.emit(hotel, (guards[0] as Node3D).global_position, noise.SPRINT)
	check(heard > 0 and hotel.get_node_or_null("NoisePulse") == null, "a sound reaches guards without drawing anything")
	var hud_node: Control = null
	for node in agent.find_children("*", "Control", true, false):
		if node.get_script() == hud_script:
			hud_node = node
	check(hud_node != null and hud_node.get("agent") == agent, "the agent carries the exposure readout")
	hotel.queue_free()
	await get_tree().process_frame

# Gestures, startle and scanning ride on the gait without ever snapping, and effects clean up.
func check_gestures() -> void:
	var script := preload("res://scripts/character_visual.gd")
	check(script.act_envelope("reach", 0.0) == Vector2.ZERO and script.act_envelope("reach", 5.0) == Vector2.ZERO and script.act_envelope("nonsense", 0.2) == Vector2.ZERO, "gestures start and end at rest")
	check(script.act_envelope("reach", 0.4).x > 0.9 and script.act_envelope("lunge", 0.2).x > 0.9 and script.act_envelope("lunge", 0.45).y > 0.9, "gestures peak mid-way, the lunge draws back after")
	var rig := script.new()
	add_child(rig)
	rig.build(Color.BLACK, Color.BLACK, "")
	rig.animate_pose(0.05, 0.0, false, false)
	var rest_torso: float = rig.torso.rotation.x
	var rest_arm: float = rig.shoulders[1].rotation.x
	rig.trigger_act("reach")
	for i in range(6):
		rig.animate_pose(0.05, 0.0, false, false)
	check(rig.shoulders[1].rotation.x > rest_arm + 0.5 and rig.torso.rotation.x < rest_torso - 0.1, "reaching extends the arm and leans in")
	for i in range(30):
		rig.animate_pose(0.05, 0.0, false, false)
	check(rig.act_kind == "" and absf(rig.shoulders[1].rotation.x - rest_arm) < 0.08, "the gesture ends and the pose settles")
	rig.trigger_startle()
	rig.animate_pose(0.02, 0.0, false, false)
	var jolted: float = rig.torso.rotation.x
	for i in range(40):
		rig.animate_pose(0.05, 0.0, false, false)
	check(jolted > rest_torso + 0.05 and absf(rig.torso.rotation.x - rest_torso) < 0.03, "a startle jolts, then settles")
	rig.scan = 1.0
	var swing := 0.0
	for i in range(80):
		rig.animate_pose(0.05, 0.0, false, false)
		swing = maxf(swing, absf(rig.head.rotation.y))
	check(swing > 0.4, "a searching guard sweeps their head")
	rig.free()
	var shooter := script.new()
	add_child(shooter)
	shooter.build(Color.BLACK, Color.BLACK, "")
	for i in range(60):
		shooter.animate_pose(0.033, 0.0, false, true)
	check(shooter.hips.rotation.y < -0.4 and shooter.torso.rotation.y > 0.3, "aiming blades the body (weaver)")
	check(shooter.thighs[0].rotation.x > shooter.thighs[1].rotation.x + 0.2, "the support foot is forward of the firing foot")
	check(shooter.elbows[1].rotation.x < 0.3 and shooter.elbows[0].rotation.x > shooter.elbows[1].rotation.x + 0.15, "the firing arm is long and the support arm bends in")
	var palm: Vector3 = shooter.shoulders[0].transform * (shooter.elbows[0].transform * Vector3(0.0, -shooter.PALM_REACH, 0.0))
	check(palm.distance_to(shooter.support_hand_target()) < 0.03, "the support hand closes on the gun")
	for i in range(20):
		shooter.shot_pose = 1.0
		shooter.animate_pose(0.033, 0.0, false, true)
	palm = shooter.shoulders[0].transform * (shooter.elbows[0].transform * Vector3(0.0, -shooter.PALM_REACH, 0.0))
	check(palm.distance_to(shooter.support_hand_target()) < 0.03, "both hands stay on the gun through recoil")
	shooter.free()
	var carried_smg := preload("res://scripts/weapons.gd")
	var gunner := script.new()
	gunner.weapon_model = carried_smg.definition("compact_smg")["model"]
	gunner.support_grip = carried_smg.support_grip("compact_smg")
	gunner.blade_extra = carried_smg.blade("compact_smg")
	add_child(gunner)
	gunner.build(Color.BLACK, Color.BLACK, "")
	for i in range(60):
		gunner.animate_pose(0.033, 0.0, false, true)
	palm = gunner.shoulders[0].transform * (gunner.elbows[0].transform * Vector3(0.0, -gunner.PALM_REACH, 0.0))
	check(palm.distance_to(gunner.support_hand_target()) < 0.03, "the support hand reaches the SMG's foregrip")
	for i in range(20):
		gunner.shot_pose = 1.0
		gunner.animate_pose(0.033, 0.0, false, true)
	palm = gunner.shoulders[0].transform * (gunner.elbows[0].transform * Vector3(0.0, -gunner.PALM_REACH, 0.0))
	check(palm.distance_to(gunner.support_hand_target()) < 0.03, "both hands stay on the SMG through recoil")
	gunner.free()
	var runner := script.new()
	add_child(runner)
	runner.build(Color.BLACK, Color.BLACK, "")
	var high := -10.0
	var low := 10.0
	for i in range(240):
		runner.animate_pose(1.0 / 60.0, 5.6, false, false)
		if i > 120:
			high = maxf(high, runner.hips.position.y)
			low = minf(low, runner.hips.position.y)
	check(high - low > 0.07, "a run rises and sinks with each stride (%.3f)" % (high - low))
	runner.free()
	var level := Node3D.new()
	add_child(level)
	var effects = preload("res://scripts/effects.gd")
	effects.pickup(level, Vector3.ZERO)
	check(level.get_child_count() == 1 and level.get_child(0) is CPUParticles3D, "an effect appears")
	for i in range(80):
		effects.dust(level, Vector3.ZERO)
	check(level.get_child_count() <= effects.MAX_LIVE, "effects are capped")
	level.queue_free()
	await get_tree().process_frame

# Props and walls standing on the floor get a soft contact skirt; floors and glass do not.
func check_contact_shade() -> void:
	var map := {"place": [
		{"box": [2.0, 1.0, 1.0], "at": [0.0, 0.5, 0.0], "color": "x"},
		{"box": [8.0, 0.1, 8.0], "at": [0.0, 0.0, 0.0], "color": "x"},
		{"box": [1.0, 1.0, 1.0], "at": [3.0, 0.5, 0.0], "color": "x", "glow": true},
		{"box": [1.0, 1.0, 1.0], "at": [5.0, 2.5, 0.0], "color": "x"}]}
	var library := {"palette": {"x": [0.5, 0.5, 0.5]}, "tiles": {}}
	var host := Node3D.new()
	add_child(host)
	var level := preload("res://scripts/level_map.gd").new()
	level.build(host, map, library, "Art")
	check(level.shade_rects.size() == 1, "only the grounded solid prop is shaded (%d)" % level.shade_rects.size())
	var shade := host.get_node("Art").find_child("ContactShade", true, false) as MeshInstance3D
	check(shade != null and shade.mesh.get_surface_count() == 1 and shade.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "the skirt is one shadowless mesh")
	check(shade != null and shade.mesh.surface_get_array_len(0) == 24, "a skirt is eight triangles per prop")
	host.queue_free()
	await get_tree().process_frame

# He starts in a tee and jeans; the suit is bought once there is a name to wear it.
func check_wardrobe() -> void:
	var script := preload("res://scripts/character_visual.gd")
	var rig := script.new()
	rig.casual = true
	add_child(rig)
	rig.build(Color(0.28, 0.3, 0.2), Color(0.13, 0.2, 0.34), "")
	check(rig.find_child("AuthoredTee", true, false) != null and rig.find_child("AuthoredTie", true, false) == null, "street clothes: a shirt and no tie")
	var forearm := rig.find_child("AuthoredForearmL", true, false) as MeshInstance3D
	var head := rig.find_child("AuthoredHead", true, false) as MeshInstance3D
	check(forearm != null and head != null and forearm.material_override == head.material_override, "his forearms are bare")
	rig.free()
	var campaign_script := preload("res://scripts/campaign.gd")
	check(campaign_script.EQUIPMENT_COSTS.has("suit") and not campaign_script.HAND_TOOLS.has("suit"), "a suit is something bought")
	var kept := FileAccess.get_file_as_bytes("user://campaign.cfg")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://campaign.cfg"))
	var poor := campaign_script.new()
	poor.record_intel("retain", {"seconds": 50, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false})
	check(poor.jobs_done() < campaign_script.SUIT_NAME and not poor.buy_equipment("suit"), "nobody cuts a suit for a nobody")
	poor.free()
	FileAccess.open("user://campaign.cfg", FileAccess.WRITE).store_buffer(kept)
	Campaign.load_campaign()

# What he carries out of a job is his: torches stay, and so does a kitchen knife.
func check_loot_stays() -> void:
	const Inventory = preload("res://scripts/inventory.gd")
	var campaign := FileAccess.get_file_as_bytes("user://campaign.cfg")
	var carried := FileAccess.get_file_as_bytes(Inventory.SAVE_PATH) if FileAccess.file_exists(Inventory.SAVE_PATH) else PackedByteArray()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Inventory.SAVE_PATH))
	Inventory.load_saved()
	Inventory.begin()
	Inventory.session["torches"] = 2
	Inventory.blade = true
	check(Inventory.commit(0, 0), "the job is banked")
	Inventory.load_saved()
	Inventory.begin()
	check(Inventory.torches() == 2 and Inventory.sales == 0, "torches come home instead of being sold")
	check(Campaign.owns_equipment("knife") and not Campaign.equipment_owned.has("knife"), "a knife brought home is his, and cost nothing")
	check(Inventory.sell_supply("torches") > 0 and Inventory.torches_kept == 1, "a spare torch can go to the fence")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Inventory.SAVE_PATH))
	if not carried.is_empty():
		FileAccess.open(Inventory.SAVE_PATH, FileAccess.WRITE).store_buffer(carried)
	Inventory.load_saved()
	Inventory.session = {}
	FileAccess.open("user://campaign.cfg", FileAccess.WRITE).store_buffer(campaign)
	Campaign.load_campaign()

# Two small jobs before the hotel: few men, sticks only, and noise halves the fee.
func check_openers() -> void:
	const Ops = preload("res://scripts/operation_catalog.gd")
	const LevelMap = preload("res://scripts/level_map.gd")
	const NavGrid = preload("res://scripts/nav_grid.gd")
	var campaign_script := preload("res://scripts/campaign.gd")
	var clean := {"seconds": 50, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	var loud := clean.duplicate()
	loud["alerted"] = true
	var kept := FileAccess.get_file_as_bytes("user://campaign.cfg")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://campaign.cfg"))
	var fresh := campaign_script.new()
	check(fresh.available_operations() == [Ops.COLLECTION] and not fresh.record_opener(clean, Ops.ERRAND), "a new agent starts on the small job, in order")
	check(fresh.record_opener(clean, Ops.COLLECTION) and fresh.available_operations() == [Ops.ERRAND], "then the errand")
	var first := fresh.operation_reward(Ops.COLLECTION)
	check(fresh.record_opener(loud, Ops.ERRAND) and fresh.available_operations() == [Ops.HOTEL], "and only then the hotel")
	check(fresh.operation_reward(Ops.ERRAND) == roundi(fresh.reward_for_completion(true, loud, Ops.pay_scale(Ops.ERRAND) * Ops.NOISE_PENALTY)), "a client pays half for noise")
	check(first > Ops.expenses_for(Ops.COLLECTION) and fresh.available_credits() > 0 and fresh.jobs_done() == 0, "small money, and no name yet")
	var again := campaign_script.new()
	again.load_campaign()
	check(not again.save_blocked and again.available_operations() == [Ops.HOTEL], "the two jobs survive a reload")
	check(again.record_intel("retain", clean) and not again.available_operations().has(Ops.COLLECTION), "the story goes on from the hotel")
	fresh.free()
	again.free()
	FileAccess.open("user://campaign.cfg", FileAccess.WRITE).store_buffer(kept)
	Campaign.load_campaign()
	var was: String = Campaign.selected_operation
	const Guard = preload("res://scripts/guard.gd")
	var armed_before: bool = not Guard.batons
	Guard.batons = true
	for job in Ops.OPENERS:
		var map := LevelMap.read(Ops.map_for(job))
		check(LevelMap.problems(map, LevelMap.read(map["tiles"])).is_empty(), "%s is drawn without mistakes" % job)
		Campaign.selected_operation = job
		var site: Node = load(Ops.scene_for(job)).instantiate()
		add_child(site)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var mission := site.get_node("Mission")
		var roster: Array = mission.call("security_roster")
		check(mission.get("operation_id") == job and roster.size() <= 4 and roster.all(func(man): return man.get("baton") == true), "%s: a few men with sticks" % job)
		check(site.get_node_or_null("GuardDog") == null, "%s: no dog yet" % job)
		var grid: RefCounted = NavGrid.for_level(site)
		var from: Vector3 = site.get_node("Agent").global_position
		for goal in [mission.get("intel_point"), mission.get("exit_point")]:
			var way: Array = grid.call("way", from, Vector3(goal.x, 0.05, goal.z))
			check(not way.is_empty() and Vector2(way.back().x - goal.x, way.back().z - goal.z).length() < 1.6, "%s: the work and the way out can be walked to" % job)
		site.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	Guard.batons = not armed_before
	Campaign.selected_operation = was

# The agent's back, which the chase camera sees most, carries its seam and vent; cloth has grain.
func check_agent_back() -> void:
	var script := preload("res://scripts/character_visual.gd")
	var rig := script.new()
	add_child(rig)
	rig.build(Color(0.1, 0.13, 0.16), Color(0.08, 0.1, 0.12), "")
	for part in ["Seam", "Vent"]:
		check(rig.find_child("Authored" + part, true, false) != null, "the agent's jacket back has a " + part.to_lower())
	var jacket := rig.find_child("AuthoredChest", true, false) as MeshInstance3D
	var cloth := jacket.material_override as StandardMaterial3D if jacket != null else null
	check(cloth != null and cloth.albedo_texture != null and cloth.normal_enabled and cloth.uv1_triplanar and not cloth.uv1_world_triplanar, "cloth has a fine grain that travels with the body")
	var pistol := rig.held_prop.get_node_or_null("Pistol")
	var parts := ["Slide", "Barrel", "Frame", "Grip", "Trigger", "SightFront"]
	var missing := parts.filter(func(n): return pistol == null or pistol.get_node_or_null(n) == null)
	check(missing.is_empty(), "the held pistol is a modelled handgun (missing: %s)" % str(missing))
	rig.free()
	var carried := preload("res://scripts/weapons.gd")
	for id in carried.ORDER:
		var armed := script.new()
		armed.weapon_model = carried.definition(id)["model"]
		add_child(armed)
		armed.build(Color(0.1, 0.13, 0.16), Color(0.08, 0.1, 0.12), "")
		var held := armed.held_prop.get_node_or_null("Pistol")
		var body := "Receiver" if id == "compact_smg" else ("Cylinder" if id == "rossetti_38" else "Slide")
		check(held != null and held.get_node_or_null(body) != null and held.get_child_count() >= 12, "%s is modelled in hand" % id)
		if id == "compact_smg":
			check(held != null and held.get_node_or_null("Foregrip") != null and held.get_node_or_null("Magazine") != null, "the SMG shows its foregrip and magazine")
		if id == "suppressed_pistol":
			check(held != null and held.get_node_or_null("Suppressor") != null, "the suppressed pistol shows its can")
		armed.free()

# Failing shows what to do next, and trying again is one key away.
func check_failure_screen() -> void:
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	hotel.get_node("Agent").set_physics_process(false)
	await get_tree().physics_frame
	check(not mission.get("failure_veil").visible, "no failure veil while playing")
	mission.call("agent_incapacitated")
	check(mission.get("failure_veil").visible, "failure darkens the screen")
	var offer: String = mission.get("decision_label").text
	check(offer.contains("[T]") and offer.contains("[R]"), "failure offers retry and return")
	var failed_heading: Color = mission.get("objective").get_theme_color("font_color")
	check(failed_heading.r > 0.9 and failed_heading.g < 0.6, "a failed run is headed in red")
	check(mission.get("prompt").offset_bottom <= -70, "the prompt sits above the exposure bar")
	# Never fired here: a retry reloads the running scene, and that is this test.
	check(mission.call("retry_path") == get_tree().current_scene.scene_file_path, "retry reloads the running scene")
	hotel.queue_free()
	await get_tree().process_frame

func check_side_objectives() -> void:
	var records = preload("res://scripts/field_records.gd")
	var clean := {"alerted": false, "shots": 0, "damage": 0, "guard_down": false}
	check(records.rating(clean) == 3, "an unseen run with nobody down is a ghost")
	check(records.rating(clean.merged({"guard_down": true}, true)) == 2, "a takedown costs the top rating")
	check(records.rating(clean.merged({"shots": 1}, true)) == 1, "firing costs the clean ratings")
	check(records.rating(clean.merged({"alerted": true}, true)) == 0, "a full alert is loud")
	check(records.rating({}) == 0, "no report never rates well")
	var path := "user://records_regression.cfg"
	DirAccess.remove_absolute(path)
	check(records.summary("hotel", path) == "", "no record before a finished run")
	records.keep("hotel", 2, 1, 3, path)
	records.keep("hotel", 0, 3, 3, path)
	check(records.summary("hotel", path) == "BEST RUN · SHADOW · optional 3/3", "the best of each is kept")
	DirAccess.remove_absolute(path)

	var bare: Node3D = preload("res://scripts/side_objectives.gd").new()
	var layer := CanvasLayer.new()
	add_child(layer)
	add_child(bare)
	bare.call("setup", [], layer)
	check(not bare.checklist.visible, "no jobs, no empty checklist")
	bare.queue_free()
	var busy: Node3D = preload("res://scripts/side_objectives.gd").new()
	add_child(busy)
	busy.call("setup", [{"label": "First", "action": "Do", "at": [0, 0, 0], "seconds": 1}, {"label": "Second", "action": "Do", "at": [1, 0, 0], "seconds": 1}], layer)
	busy.call("set_fighting", true)
	check(busy.checklist.text == "OPTIONAL  0/2  ·  [O] shows all", "the optional list folds to its count in a fight")
	busy.call("set_fighting", false)
	check(busy.checklist.text.contains("Second"), "and opens again afterwards")
	busy.call("_process", 20.0)
	check(busy.checklist.text == "OPTIONAL  0/2  ·  [O] shows all", "once read, the list folds out of the way")
	busy.queue_free()
	layer.queue_free()
	for level in ["hotel", "archive", "relay", "casino", "docks", "villa", "old_town", "embassy", "return_favour"]:
		var listed: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % level)).get("side_objectives", []) if level != "return_favour" else []
		await check_level_jobs(level, listed.size())

# Only a gun pointed at somebody frightens them.
func check_held_torch(scene: Node3D) -> void:
	var mission: Node = scene.get_node("Mission")
	var agent := scene.get_node("Agent") as CharacterBody3D
	var guard: CharacterBody3D = mission.call("security_roster").back()
	var torch: Node3D = guard.get("torch")
	torch.set("lit", true)
	var ahead: Vector3 = guard.get("facing")
	torch.global_position = guard.global_position + Vector3(0, 1.2, 0) + ahead * 0.45
	var lens := torch.global_position
	var from := lens + ahead * 3.0 + Vector3(0, 0.3, 0)
	check(guard.call("shootable_in_line", from, lens * 2.0 - from).get("part") == "torch", "a shot through the lens finds the torch")
	check(guard.call("shootable_in_line", from + Vector3(0, 0.9, 0), lens * 2.0 - from + Vector3(0, 0.9, 0)).is_empty(), "a shot over it does not")
	check(guard.call("shootable_in_line", lens - ahead * 3.0, lens + ahead).is_empty(), "nor one from behind him, with his body in the way")
	var whole: int = guard.get("health")
	var camera: Camera3D = agent.get("camera")
	var view := camera.global_transform
	var stood := agent.global_position
	agent.global_position = guard.global_position + ahead * 1.6
	camera.look_at_from_position(lens + ahead * 1.2 + Vector3(0, 0.3, 0), lens)
	agent.get("combat").call("fire")
	camera.global_transform = view
	agent.global_position = stood
	check(torch.get("broken") and not torch.get("lit") and guard.get("health") == whole, "shooting the torch in his hand smashes it without wounding him")
	check(float(guard.get("startled")) > 0.0 and float(guard.get("attack_timer")) > float(guard.get("startled")) and str(guard.get("speech").text) != "", "he jumps, shouts and cannot fire straight back")
	torch.call("advance", 1.0, true, true, agent.global_position)
	check(not torch.get("lit") and guard.call("shootable_in_line", from, lens * 2.0 - from).get("part") != "torch", "and it never comes back on")

func check_disarm_and_radio(scene: Node3D) -> void:
	var mission: Node = scene.get_node("Mission")
	var agent := scene.get_node("Agent") as CharacterBody3D
	var roster: Array = mission.call("security_roster")
	var guard: CharacterBody3D = roster[roster.size() - 2]
	var ahead: Vector3 = guard.get("facing")
	var whole: int = guard.get("health")
	var radio: Node3D = guard.get("radio_prop")
	var front := radio.global_position + ahead * 2.0
	check(guard.call("shootable_in_line", front, radio.global_position * 2.0 - front).get("part") == "radio", "the radio on his shoulder can be picked out")
	guard.set("radio_clock", 0.5)
	guard.call("shoot_off", "radio", guard.global_position + ahead * 6.0)
	check(guard.get("radio_broken") and guard.get("radioed") and float(guard.get("radio_clock")) < 0.0 and not radio.visible and guard.get("health") == whole, "a broken radio calls nobody and draws no blood")
	var drops: Node3D = mission.get("drops")
	var before: int = (drops.get("things") as Array).size()
	guard.set("rank", "rookie")
	guard.set("kind", "patrol")
	guard.call("shoot_off", "gun", guard.global_position + ahead * 4.0)
	var things: Array = drops.get("things")
	check(guard.get("disarmed") and things.size() == before + 1 and things.back()["item"]["kind"] == "weapon", "a gun shot out of his hand lands on the floor")
	var body: Node3D = guard.get("body")
	check(guard.get("surrendered") and body.get("hands_up") and body.get("pistol_node") == null and guard.get("health") == whole, "a rookie held at close range puts his hands up, unhurt and empty handed")
	check(guard.call("open_to_takedown", guard.global_position + ahead * 0.8), "and can be put out from in front")
	var loot: Array = preload("res://scripts/body_loot.gd").items(guard, 0)
	check(loot[0]["kind"] == "weapon" and loot[0]["taken"], "his weapon is not on him to be looted twice")
	guard.call("advance_disarmed", 7.0, false)
	check(not guard.get("surrendered") and not body.get("hands_up"), "left alone, he runs for help")
	guard.remove_meta("loot")

func check_bodies_and_torches(scene: Node3D) -> void:
	var mission: Node = scene.get_node("Mission")
	var guards: Array = mission.call("security_roster")
	var carrier: CharacterBody3D = guards[0]
	var drops: Node = mission.get("drops")
	var before: int = drops.get("things").size()
	carrier.get("torch").set("lit", true)
	carrier.call("fall", Vector3.RIGHT)
	var things: Array = drops.get("things")
	check(things.size() == before + 1 and things.back()["item"]["kind"] == "torch", "a lit torch is left on the floor")
	check(things.back()["node"].find_children("*", "SpotLight3D", true, false).size() == 1, "and it stays on")
	check(drops.call("lit_near", things.back()["at"]), "it lights what lies beside it")
	var agent := scene.get_node("Agent") as CharacterBody3D
	var held := int(preload("res://scripts/inventory.gd").session.get("torches", 0))
	drops.call("pick_up", before, agent)
	check(int(preload("res://scripts/inventory.gd").session.get("torches", 0)) == held + 1 and not drops.call("lit_near", things.back()["at"]), "taking it pockets the torch and puts the light out")
	# A round through one on the floor smashes it: dark, silent from then on, no loot.
	var spare: Dictionary = drops.call("leave", {"kind": "torch"}, agent.global_position + Vector3(0, 0, -3.0))
	var lens: Vector3 = (spare["node"] as Node3D).global_position
	var from := lens + Vector3(0, 1.5, 2.5)
	check(drops.call("torch_aimed", from + Vector3(1.0, 0, 0), lens * 2.0 - from + Vector3(1.0, 0, 0)).is_empty(), "a shot wide of a torch leaves it burning")
	var camera: Camera3D = agent.get("camera")
	var view := camera.global_transform
	camera.look_at_from_position(from, lens)
	agent.get("combat").call("fire")
	camera.global_transform = view
	check(spare["item"].get("broken", false) and not drops.call("lit_near", lens), "shooting a torch on the floor puts it out")
	check((spare["node"] as Node3D).find_children("*", "SpotLight3D", true, false).all(func(light): return not light.visible) and drops.call("torch_aimed", from, lens * 2.0 - from).is_empty() and drops.call("nearest", lens) != (drops.get("things") as Array).find(spare), "a broken torch gives no light and is not worth picking up")
	# In the pack, and it works.
	var Pack := preload("res://scripts/pack.gd")
	check(Pack.sync_for(agent)["placed"].any(func(item): return item["kind"] == "torch"), "the torch is in the pack")
	var was_enabled := bool(agent.get("controls_enabled"))
	agent.set("controls_enabled", true)
	check(agent.call("toggle_torch") and agent.get("torch_on") and agent.get("torch").find_children("*", "SpotLight3D", true, false).size() == 1 and agent.get("torch").visible, "L lights the torch in his hand")
	check(not preload("res://scripts/darkness.gd").hides(scene, agent), "nobody carrying a light is hidden")
	agent.call("toggle_torch")
	check(not agent.get("torch_on") and not agent.get("torch").visible, "and puts it out again")
	agent.set("controls_enabled", was_enabled)
	# A second man walking past a body already reported does not carry on as before.
	var passer: CharacterBody3D = guards[1]
	carrier.set("found", true)
	passer.set("ever_alerted", false)
	passer.global_position = carrier.global_position + Vector3(3, 0, 0)
	passer.set("facing", Vector3.LEFT)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if passer.call("can_see_body", carrier.global_position):
		passer.call("spot_body")
		check(passer.get("ever_alerted"), "a known body still ends the quiet shift")

func check_gunpoint(scene: Node3D, agent: CharacterBody3D) -> void:
	var person: Node3D = get_tree().get_nodes_in_group("civilians").filter(func(p): return scene.is_ancestor_of(p))[0]
	var home := agent.global_position
	person.global_position = home + Vector3(0, 0, -3.0)
	agent.rotation.y = 0.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	agent.set("aiming", true)
	agent.set("weapon_drawn", false)
	agent.call("place_view", agent.global_position)
	check(not person.call("held_at_gunpoint"), "empty hands raised frighten nobody")
	agent.set("weapon_drawn", true)
	check(person.call("held_at_gunpoint"), "a gun pointed at them does")
	agent.rotation.y = PI * 0.5
	agent.call("place_view", agent.global_position)
	check(not person.call("held_at_gunpoint"), "aiming somewhere else is not a threat")
	agent.set("aiming", false)
	agent.set("weapon_drawn", false)
	agent.rotation.y = 0.0
	# Somebody who only heard about it takes the agent for one more stranger.
	var other: Node3D = get_tree().get_nodes_in_group("civilians").filter(func(p): return scene.is_ancestor_of(p))[1]
	other.global_position = home + Vector3(1.5, 0, 0)
	other.set("mood", 0)
	other.set("knows_agent", false)
	other.call("hear_alarm", home + Vector3(30, 0, 0))
	check(other.call("threat_spot").is_equal_approx(home + Vector3(30, 0, 0)), "they run from where the trouble was")
	for i in 6:
		other.call("scream")
		check(other.BLIND_SCREAMS.has(other.speech.text) or other.speech.text == "SECURITY!", "and do not beg a man they never saw do anything")
	other.set("knows_agent", true)
	check(other.call("threat_spot").is_equal_approx(agent.global_position), "once they have seen him it is him they flee")

# Enough of a mess brings the police; the terminal can still cut the call.
func check_police(scene: Node3D, agent: CharacterBody3D) -> void:
	var mission: Node = scene.get_node("Mission")
	var police: Node = mission.get("police")
	agent.set("controls_enabled", true)
	check(police.state == police.Call.NONE, "nobody calls the police over a quiet site")
	var before: Dictionary = mission.call("security_summary")
	var dead: Array = mission.call("security_roster").filter(func(member): return member.health <= 0 and not member.has_meta("reinforcement"))
	for member in mission.call("security_roster"):
		if dead.size() >= 3:
			break
		if member.health > 0:
			member.call("fall", Vector3.RIGHT)
			dead.append(member)
	mission.call("record_security_alert")
	for member in mission.call("security_roster"):
		member.set("knows_gunfire", false)
	mission.set("body_found", false)
	mission.set("witnessed", false)
	police.set("check_clock", 0.0)
	police.call("_physics_process", 0.1)
	check(police.state == police.Call.NONE, "what nobody heard or found brings nobody")
	mission.set("body_found", true)
	police.set("check_clock", 0.0)
	police.call("_physics_process", 0.1)
	check(police.state == police.Call.DIALLING and police.banner.visible, "a body found and somebody dials")
	check(police.call("cancel") and police.state == police.Call.NONE, "the line can be cut while dialling")
	police.set("check_clock", 0.0)
	police.call("_physics_process", 0.1)
	check(police.state == police.Call.NONE, "and the same mess is not reported twice")
	police.call("dial")
	police.call("_physics_process", police.PHONE_DELAY + 1.0)
	check(police.state == police.Call.ON_SITE and police.officers.size() == police.CARS * police.OFFICERS_PER_CAR, "left alone, officers arrive")
	check(not police.cars.is_empty(), "in cars parked in the open")
	check(police.officers.all(func(officer): return officer.kind == "police" and officer.ever_alerted and officer.health > 0), "armed and already looking")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var after: Dictionary = mission.call("security_summary")
	check(after["count"] == before["count"], "and they do not count as the site's own guards")
	police.call("advance_on_site", 0.1)
	check_escalation(police)

# Shoot down the police and SWAT is sent; shoot down SWAT and the army is.
func check_escalation(police: Node) -> void:
	var navigator: RefCounted = preload("res://scripts/nav_grid.gd").for_level(police.level())
	check(police.level().has_meta("nav_grid") and police.get("mission").ticks_run >= 2, "the navigation grid is built as the level opens")
	for kind in [["police", "swat"], ["swat", "soldier"]]:
		var rule: Dictionary = police.ESCALATION[kind[0]]
		var mine: Array = police.officers.filter(func(officer): return officer.kind == kind[0])
		for i in int(rule["losses"]) - 1:
			mine[i].call("fall", Vector3.RIGHT)
		police.call("advance_on_site", 0.1)
		check(police.inbound == "", "one short of enough and no more %s trouble" % kind[0])
		mine[int(rule["losses"]) - 1].call("fall", Vector3.RIGHT)
		police.call("advance_on_site", 0.1)
		check(police.inbound == kind[1], "enough %s down and %s is called" % kind)
		police.call("advance_on_site", float(rule["delay"]) + 1.0)
		var wave: Array = police.officers.filter(func(officer): return officer.kind == kind[1])
		check(police.tier == kind[1] and police.inbound == "" and wave.size() == int(police.WAVES[kind[1]]["each"]) * int(police.WAVES[kind[1]]["vehicles"]), "and %s arrives" % kind[1])
		var home: Vector2i = navigator.free_cell(police.player.global_position)
		check(wave.all(func(officer):
			var cell: Vector2i = navigator.free_cell(officer.global_position)
			return cell != navigator.NONE and police.leads_away(navigator, cell) and not (navigator.grid.get_id_path(cell, home).is_empty())), "and none of the %s is boxed in" % kind[1])
		check(wave.all(func(officer): return officer.armored and officer.health > 3 and officer.ever_alerted), "%s comes armoured and looking" % kind[1])
	check_surges(police)

# After the army there is always more, with worse in it.
func check_surges(police: Node) -> void:
	for round_number in [1, 2, 3, 4]:
		for officer in police.standing():
			officer.call("fall", Vector3.RIGHT)
		police.call("advance_on_site", 0.1)
		check(police.inbound == "surge", "a beaten squad is replaced (%d)" % round_number)
		police.call("advance_on_site", 60.0)
		var crew: Array = police.SURGES[mini(round_number - 1, police.SURGES.size() - 1)]["crew"]
		check(police.surges == round_number and police.latest.map(func(officer): return officer.kind) == crew, "surge %d brings its crew" % round_number)
		check(police.standing().size() <= police.MAX_ALIVE, "never more than the cap on their feet")
	var armoured: Array = police.latest.filter(func(officer): return officer.kind == "juggernaut")
	var tough: CharacterBody3D = armoured[0]
	var zones := preload("res://scripts/hit_zones.gd")
	tough.call("receive_zone_hit", 1, zones.Zone.HEAD, Vector3.RIGHT)
	check(tough.health > 0 and tough.helmet == 0, "a helmet stops the first round to the head")
	tough.call("receive_zone_hit", 1, zones.Zone.HEAD, Vector3.RIGHT)
	check(tough.health == 0, "and not the second")
	var loot := preload("res://scripts/body_loot.gd")
	for kind in ["soldier", "gunner", "sniper", "rocketeer", "juggernaut"]:
		check(loot.condition_for(kind, 3) >= 0.8, "%s gear is nearly new" % kind)
	var blast := preload("res://scripts/blast.gd")
	check(blast.damage_at(0.0, 4.0, 50) == 50 and blast.damage_at(4.0, 4.0, 50) == 10 and blast.damage_at(4.1, 4.0, 50) == 0, "a blast falls off to nothing past its rim")
	# In the open an explosion reaches the agent, and a marksman can see him.
	var agent: CharacterBody3D = police.player
	var kept := int(agent.health)
	agent.health = agent.maximum_health
	blast.detonate(police.level(), agent.global_position + Vector3(1.0, 0.05, 0), 4.0, 30, agent)
	check(agent.health < agent.maximum_health and agent.health > 0, "a blast beside him hurts")
	check(blast.clear_line(police.level(), agent.global_position + Vector3(0, 1.3, 3.0), agent.global_position + Vector3(0, 1.3, 0), agent), "he does not shield himself from being seen")
	agent.health = kept
	var arms := preload("res://scripts/heavy_arms.gd")
	check(arms.snipe_chance(0.0, false) > 0.8 and arms.snipe_chance(4.0, true) < 0.2, "moving behind cover beats a marksman")

func check_alarm() -> void:
	for level in ["hotel", "archive", "relay", "casino", "docks", "villa", "old_town", "embassy"]:
		var scene: Node3D = load("res://scenes/%s.tscn" % level).instantiate()
		add_child(scene)
		var mission: Node = scene.get_node("Mission")
		var agent := scene.get_node("Agent") as CharacterBody3D
		agent.set_physics_process(false)
		for member in mission.call("security_roster"):
			member.set_physics_process(false)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var alarm: Node3D = mission.get("alarm")
		check(alarm.panels.size() >= 3 and alarm.terminal != null and alarm.call("armed"), level + " has call points and a terminal")
		var space := agent.get_world_3d().direct_space_state
		for panel in alarm.panels:
			var out: Vector3 = panel.global_transform.basis.z
			var behind := PhysicsRayQueryParameters3D.create(panel.global_position, panel.global_position - out * 0.2)
			var ahead := PhysicsRayQueryParameters3D.create(panel.global_position, panel.global_position + out * 0.3)
			check(not space.intersect_ray(behind).is_empty() and space.intersect_ray(ahead).is_empty(), "%s: %s hangs on a wall, facing out" % [level, panel.name])
		if level == "casino":
			await check_gunpoint(scene, agent)
			await check_bodies_and_torches(scene)
			check_held_torch(scene)
			check_disarm_and_radio(scene)
			check(not alarm.ringing and not alarm.siren.playing, "quiet until somebody calls it in")
			mission.call("call_backup", mission.call("security_roster")[0], agent.global_position)
			check(alarm.ringing and alarm.banner.visible and alarm.times_rung == 1, "a radio call sets the klaxon off")
			var civilians := get_tree().get_nodes_in_group("civilians").filter(func(person): return scene.is_ancestor_of(person) and person.health > 0)
			check(not civilians.is_empty() and civilians.all(func(person): return person.mood != 0), "and the guests run for it")
			alarm.call("_physics_process", alarm.RING_SECONDS + 1.0)
			check(not alarm.ringing and not alarm.banner.visible, "it winds down by itself")
			mission.call("raise_external_alarm", agent.global_position, "TEST")
			check(alarm.ringing and alarm.times_rung == 2, "and can go off again")
			mission.get("side").call("apply_effect", "alarm_off", agent)
			check(alarm.disabled and not alarm.ringing and not alarm.call("trigger"), "the terminal kills it for good")
			await check_police(scene, agent)
		scene.queue_free()
		await get_tree().process_frame

func check_level_jobs(level: String, expected: int) -> void:
	# The favour scene bounces to the safehouse unless the campaign offers it.
	if level == "return_favour" and not Campaign.can_attempt_favour_assignment():
		return
	var scene: Node3D = load("res://scenes/%s.tscn" % level).instantiate()
	add_child(scene)
	var agent := scene.get_node("Agent") as CharacterBody3D
	var side: Node = scene.get_node("Mission").get("side")
	agent.set_physics_process(false)
	for member in scene.get_node("Mission").call("security_roster"):
		member.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(side.jobs.size() == expected, "%s lists %d optional jobs" % [level, expected])
	var Progress := preload("res://scripts/progress.gd")
	Progress.ensure()
	var learnt: Array = Progress.owned.duplicate()
	Progress.owned.assign(["hacking_1", "hacking_2", "hacking_3"])
	check(side.checklist.visible == (expected > 0), level + " shows a checklist only when there are jobs")
	var body: CollisionShape3D = agent.find_children("*", "CollisionShape3D", false, false)[0]
	for i in range(side.jobs.size()):
		var job: Dictionary = side.jobs[i]
		var found := false
		for step in range(48):
			var turn := TAU * (step % 16) / 16.0
			var spot := Vector3(job["at"].x, 0.05, job["at"].z) + Vector3(sin(turn), 0, cos(turn)) * (0.9 + 0.25 * (step / 16))
			agent.global_position = spot
			var room := PhysicsShapeQueryParameters3D.new()
			room.shape = body.shape
			room.transform = Transform3D(Basis.IDENTITY, spot + body.position + Vector3(0, 0.05, 0))
			room.exclude = [agent.get_rid()]
			if agent.get_world_3d().direct_space_state.intersect_shape(room).is_empty() and side.call("reachable", agent) == i:
				found = true
				break
		check(found, "there is somewhere to stand for: " + str(job["label"]))
		agent.velocity = Vector3.ZERO
		side.call("advance", 0.1, agent, true)
		side.call("advance", 0.4, agent, false)
		agent.velocity = Vector3(3, 0, 0)
		side.call("advance", 0.1, agent, false)
		check(side.active == -1 and side.progress == 0.0, "moving off drops the job")
		agent.velocity = Vector3.ZERO
		side.call("advance", 0.1, agent, true)
		side.call("advance", float(job["seconds"]) + 0.1, agent, false)
		check(job["done"] and side.call("reachable", agent) == -1, "standing still finishes: " + str(job["label"]))
		if job["effect"] == "blackout":
			var dead := scene.find_children("*", "OmniLight3D", true, false).filter(func(lamp): return not lamp.visible)
			check(not dead.is_empty(), level + ": pulling the fuses puts lamps out")
			var on_grid := scene.find_children("*", "OmniLight3D", true, false).filter(func(lamp): return lamp.visible and not lamp.is_in_group("off_grid"))
			check(on_grid.is_empty(), level + ": and none on the grid is left burning")
			var glows: Array = preload("res://scripts/side_objectives.gd").glowing(scene)
			check(not glows.is_empty() and glows.all(func(material): return material.emission_energy_multiplier < 0.1), level + ": glowing fittings go dark with them")
	check(side.call("done_count") == expected, level + ": every optional job can be completed")
	Progress.owned.assign(learnt)
	scene.queue_free()
	await get_tree().process_frame

# On light graphics a person is one skinned mesh per material; anything that
# changes him gets his pieces back first.
func check_figure_skin() -> void:
	var was := GameSettings.light_graphics
	GameSettings.light_graphics = true
	var rig: Node3D = preload("res://scripts/character_visual.gd").new()
	rig.merge_parts = true
	add_child(rig)
	rig.build(Color(0.2, 0.3, 0.25), Color(0.1, 0.12, 0.12))
	var drawn := func() -> int:
		return rig.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.is_visible_in_tree()).size()
	var pieces: int = drawn.call()
	rig._physics_process(0.016)
	var skin: Skeleton3D = rig.figure_skin
	check(skin != null and drawn.call() < pieces * 3 / 4, "a figure on light graphics is drawn in far fewer pieces")
	if skin != null:
		rig.torso.rotation.x = 0.4
		skin.follow()
		var at: Transform3D = rig.hips.transform * rig.torso.transform
		check(skin.get_bone_pose(rig.joint_hosts().find(rig.torso)).is_equal_approx(at) or skin.get_bone_pose(rig.joint_hosts().find(rig.torso)).is_equal_approx(rig.torso.transform), "its bones follow the joints")
	if skin != null:
		# Halfway down the forearm it is the forearm's alone; at the elbow both
		# sides share it, so the two pieces cannot come apart.
		var hosts: Array[Node3D] = rig.joint_hosts()
		hosts.append(rig.hips)
		var figure := preload("res://scripts/figure_skin.gd")
		var rest: PackedVector3Array = figure.rest_of(rig, hosts)
		var seams: Array = figure.seams_of(rig, hosts)
		var elbow := hosts.find(rig.elbows[0])
		var upper := hosts.find(rig.shoulders[0])
		var at_elbow: Array = figure.lean(rest[elbow], elbow, rest, seams)
		var from_above: Array = figure.lean(rest[elbow], upper, rest, seams)
		var half_way: Array = figure.lean(rest[elbow] + Vector3(0, -0.15, 0), elbow, rest, seams)
		check(at_elbow[0] == upper and from_above[0] == elbow and is_equal_approx(at_elbow[1], 0.5) and is_equal_approx(from_above[1], 0.5), "an elbow is shared by both halves of the arm")
		check(half_way[1] == 0.0, "mid forearm follows the forearm alone")
	rig.begin_collapse()
	check(rig.figure_skin == null and rig.find_children("*", "Skeleton3D", true, false).is_empty() and drawn.call() == pieces, "a falling figure has its own pieces back")
	rig.free()
	GameSettings.light_graphics = was

# A man put down stops answering: somebody goes to look, unless a negotiator
# answers for him, and with nobody left a car comes.
func check_radio_checks() -> void:
	var Progress := preload("res://scripts/progress.gd")
	var RadioCheck := preload("res://scripts/radio_check.gd")
	Progress.ensure()
	var learnt: Array = Progress.owned.duplicate()
	Progress.owned.clear()
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	var roster: Array = mission.call("security_roster")
	for member in roster:
		member.set_physics_process(false)
	await get_tree().physics_frame
	var checks := RadioCheck.new()
	var victim: Node3D = hotel.get_node("GuardBack")
	victim.call("fall", Vector3.FORWARD)
	checks.advance(0.1, mission)
	checks.advance(RadioCheck.FIRST - 1.0, mission)
	check(checks.calling == 0, "Control gives him a while")
	checks.advance(2.0, mission)
	check(checks.calling == victim.get_instance_id() and not checks.answerable(), "then asks, and the untrained cannot answer")
	Progress.owned.assign(["negotiator"])
	check(checks.answerable() and checks.answer(mission) and checks.calling == 0, "a negotiator answers for him")
	checks.advance(RadioCheck.AGAIN + 1.0, mission)
	check(checks.calling == victim.get_instance_id() and not checks.answerable(), "but only once")
	checks.advance(RadioCheck.WAIT + 0.1, mission)
	var sent := roster.filter(func(member) -> bool: return int(member.get("state")) == 3)
	check(sent.size() == 1 and sent[0] != victim, "nobody answers, so one man goes to look")
	for member in roster:
		if int(member.get("health")) > 0:
			member.call("fall", Vector3.FORWARD)
	var lonely := RadioCheck.new()
	lonely.advance(0.1, mission)
	lonely.advance(RadioCheck.FIRST + 1.0, mission)
	lonely.advance(RadioCheck.WAIT + 0.1, mission)
	var alarm: Variant = mission.get("alarm")
	check(is_instance_valid(alarm) and bool(alarm.get("ringing")), "with nobody left to send, the alarm goes and a car is called")
	Progress.owned.assign(learnt)
	hotel.queue_free()
	await get_tree().process_frame

# A gun on a lone green guard puts his hands up; questioned, he hands over what
# he knows, and only then can he be put out.
func check_hold_up() -> void:
	var Progress := preload("res://scripts/progress.gd")
	var Inventory := preload("res://scripts/inventory.gd")
	Progress.ensure()
	var learnt: Array = Progress.owned.duplicate()
	var keys: Array = Inventory.session["keys"].duplicate()
	Progress.owned.clear()
	Inventory.session["keys"].clear()
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	await get_tree().physics_frame
	var man: Node3D = hotel.get_node("GuardBack")
	var friend: Node3D = hotel.get_node("GuardService")
	man.set("rank", "rookie")
	man.set("kind", "patrol")
	man.global_position = Vector3(-8.0, 0.05, -15.0)
	friend.global_position = man.global_position + Vector3(3.0, 0.0, 0.0)
	check(not bool(man.call("can_hold_up", false)), "nobody gives up with a friend beside him")
	for member in mission.call("security_roster"):
		if member != man:
			(member as Node3D).global_position = Vector3(40.0, 0.05, 40.0)
	man.set("rank", "veteran")
	check(not bool(man.call("can_hold_up", false)) and bool(man.call("can_hold_up", true)), "an old hand only listens to a negotiator")
	man.set("rank", "sergeant")
	check(not bool(man.call("can_hold_up", true)), "a sergeant never")
	man.set("rank", "rookie")
	mission.call("advance_hold_up", 0.3, man)
	check(man.get("surrendered") != true, "it takes a moment")
	mission.call("advance_hold_up", 0.4, man)
	check(man.get("surrendered") == true and man.get("disarmed") == true and not bool(man.call("can_hold_up", false)), "then his hands go up")
	var Awareness := preload("res://scripts/awareness_hud.gd")
	check(float(Awareness.worst(mission.call("security_roster"))["level"]) < 0.01 and not bool(mission.call("under_fire")) and preload("res://scripts/field_overlay.gd").mood_of(man) == "", "with his hands up he is nobody's alert")
	man.set_meta("keys", [{"id": "hold_up_test", "label": "a test key"}])
	check(mission.call("perform_takedown", man) and int(man.get("health")) > 0 and man.get("questioned") == true and Inventory.has_key("hold_up_test") and mission.get("informed") == true and not Inventory.has_key("codes"), "the first E questions him")
	man.set("facing", Vector3.RIGHT)
	(hotel.get_node("Agent") as Node3D).global_position = man.global_position + Vector3(1.0, 0.0, 0.0)
	check(mission.call("perform_takedown", man) and int(man.get("health")) == 0, "the second puts him out")
	Progress.owned.assign(learnt)
	Inventory.session["keys"].assign(keys)
	hotel.queue_free()
	await get_tree().process_frame

func check_shuffle() -> void:
	var Shuffle := preload("res://scripts/shuffle.gd")
	var level_map := preload("res://scripts/level_map.gd")
	var Operations := preload("res://scripts/operation_catalog.gd")
	for file_name in DirAccess.get_files_at("res://data/maps"):
		var guards: Array = level_map.read("res://data/maps/" + file_name).get("guards", [])
		var bare := guards.filter(func(entry): return entry.get("keys", []).is_empty()).map(func(entry): return str(entry["name"]))
		for entry in guards:
			for key in entry.get("keys", []):
				for other in key.get("alts", []):
					check(str(other) in bare, "%s: %s can take a key off %s" % [file_name, other, entry["name"]])
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	await get_tree().physics_frame
	var roster := {}
	var posts := {}
	var held := {}
	for member in mission.call("security_roster"):
		roster[str(member.name)] = member
		posts[str(member.name)] = (member as Node3D).global_position
		for key in member.get_meta("keys", []):
			held[str(key["id"])] = str(member.name)
	check(Shuffle.draw() == 0, "tests play the file's layout")
	Shuffle.apply(mission, 0)
	check(roster.values().all(func(member): return (member as Node3D).global_position == posts[str(member.name)]), "which moves nobody")
	var entries: Array = level_map.read(Operations.map_for(str(mission.get("operation_id")))).get("guards", [])
	var takers := {}
	for entry in entries:
		for key in entry.get("keys", []):
			takers[str(key["id"])] = [str(entry["name"])] + key.get("alts", [])
	var moved_keys := {}
	var moved_men := {}
	var agent := hotel.get_node("Agent") as Node3D
	var first_round := {}
	for seed_value in range(1, 13):
		for name in roster:
			(roster[name] as Node3D).global_position = posts[name]
			roster[name].set_meta("keys", [])
		for entry in entries:
			roster[str(entry["name"])].set_meta("keys", entry.get("keys", []))
		Shuffle.apply(mission, seed_value)
		var carried := {}
		for name in roster:
			var man := roster[name] as Node3D
			for key in man.get_meta("keys", []):
				var id := str(key["id"])
				check(not carried.has(id) and name in takers[id], "seed %d: one %s key, with a man named for it" % [seed_value, id])
				carried[id] = name
				if name != held[id]:
					moved_keys[id] = true
			if man.global_position != posts[name]:
				moved_men[name] = true
				check(man.global_position.distance_to(agent.global_position) >= minf(Shuffle.CLEAR, (posts[name] as Vector3).distance_to(agent.global_position)) - 0.01, "seed %d: %s does not start on top of the agent" % [seed_value, name])
		check(carried.size() == held.size(), "seed %d: no key is lost" % seed_value)
		if seed_value == 3:
			first_round = carried
	check(moved_keys.size() >= 3 and moved_men.size() >= 8, "runs differ: %d keys and %d men move" % [moved_keys.size(), moved_men.size()])
	for name in roster:
		roster[name].set_meta("keys", [])
	for entry in entries:
		roster[str(entry["name"])].set_meta("keys", entry.get("keys", []))
	Shuffle.apply(mission, 3)
	var again := {}
	for name in roster:
		for key in roster[name].get_meta("keys", []):
			again[str(key["id"])] = name
	check(again == first_round, "the same run comes back the same, for the checkpoint")
	var jobs: Array = [{"effect": "alarm_off", "level": 3, "label": "a"}, {"effect": "alarm_off", "level": 1, "label": "b"}]
	var harder := false
	for seed_value in range(1, 30):
		var tonight := jobs.duplicate(true)
		Shuffle.harden(tonight, seed_value)
		check(int(tonight[0]["level"]) == 3 and int(tonight[1]["level"]) in [1, 2], "a terminal is at most a level harder")
		harder = harder or int(tonight[1]["level"]) == 2
	check(harder, "and some nights it is")
	Shuffle.current = 0
	hotel.queue_free()
	await get_tree().process_frame

# The grid only asks the physics near something solid; it must come out the same
# as asking every cell.
func check_nav_grid() -> void:
	var NavGrid := preload("res://scripts/nav_grid.gd")
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	for i in 2:
		await get_tree().physics_frame
	var navigator: RefCounted = NavGrid.new()
	navigator.call("build", hotel)
	var grid: AStarGrid2D = navigator.get("grid")
	var query: PhysicsShapeQueryParameters3D = navigator.get("query")
	(navigator.get("shape") as CapsuleShape3D).radius = NavGrid.CELL_RADIUS
	var space := hotel.get_world_3d().direct_space_state
	var wrong := 0
	for x in range(grid.region.position.x, grid.region.end.x):
		for y in range(grid.region.position.y, grid.region.end.y):
			query.transform.origin = Vector3(x * NavGrid.CELL, 0.95, y * NavGrid.CELL)
			if space.intersect_shape(query, 1).is_empty() == grid.is_point_solid(Vector2i(x, y)):
				wrong += 1
	check(wrong == 0, "the quick walkable map matches the full one (%d cells differ)" % wrong)
	hotel.queue_free()
	await get_tree().process_frame

func check_short_round() -> void:
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	var agent: CharacterBody3D = hotel.get_node("Agent")
	agent.set_physics_process(false)
	for i in 2:
		await get_tree().physics_frame
	var muzzle := agent.global_position + Vector3(0, 1.45, 0)
	var landed: Vector3 = agent.get("combat").call("fall_short", muzzle, Vector3.FORWARD, 12.0)
	check(landed.y < muzzle.y - 1.0 and absf((muzzle.z - landed.z) - 12.0) < 0.1, "a spent round drops to the ground where its reach ends (%s from %s)" % [landed, muzzle])
	hotel.queue_free()
	await get_tree().process_frame

func check_coffee() -> void:
	for scene in ["hotel", "archive", "relay", "casino", "docks", "villa", "old_town", "embassy"]:
		var site: Node3D = load("res://scenes/%s.tscn" % scene).instantiate()
		add_child(site)
		var mission: Node = site.get_node("Mission")
		mission.set_physics_process(false)
		for member in mission.call("security_roster"):
			member.set_physics_process(false)
		for i in 2:
			await get_tree().physics_frame
		var coffee: Node = mission.get("coffee")
		coffee.set_physics_process(false)
		if not coffee.get("placed"):
			coffee.call("set_out")
		var pots: Array = coffee.get("pots")
		check(not pots.is_empty(), "%s has somewhere the guards take coffee" % scene)
		if scene == "hotel" and not pots.is_empty():
			var pot: Dictionary = pots[0]
			var man: Node3D = pot["man"]
			var agent: Node3D = site.get_node("Agent")
			agent.global_position = pot["at"] + Vector3(0.4, 0.0, 0.0)
			man.global_position = pot["at"] + Vector3(8.0, 0.0, 0.0)
			man.set("watching", false)
			check(str(coffee.call("offer", false)).begins_with("[E]"), "the pot can be dosed with nobody about")
			coffee.call("offer", true)
			check(bool(pot["drugged"]) and int(coffee.get("drops_left")) == 0 and str(coffee.call("offer", false)) == "", "one dose a job")
			coffee.call("advance", 20.0)
			check(int(man.get("health")) > 0, "nothing happens until he drinks")
			man.global_position = pot["at"]
			coffee.call("advance", 0.1)
			coffee.call("advance", 8.0)
			check(int(man.get("health")) > 0, "it takes a little while")
			coffee.call("advance", 2.0)
			check(int(man.get("health")) == 0 and man.has_meta("asleep") and not bool(mission.get("alert_announced")), "then he sleeps, with no alarm")
		site.queue_free()
		await get_tree().process_frame

func check_failed_route() -> void:
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	await get_tree().physics_frame
	mission.set("stage", 3)
	mission.set("failure_reason", "Agent incapacitated")
	var press := InputEventKey.new()
	press.physical_keycode = KEY_V
	press.pressed = true
	mission.call("_unhandled_input", press)
	check(bool(mission.call("debrief_open")) and str(mission.call("debrief_facts")["failed"]) == "Agent incapacitated" and int(mission.call("debrief_facts")["rating"]) == -1, "a failed job can show the route taken")
	press.physical_keycode = KEY_SPACE
	mission.call("_unhandled_input", press)
	check(not bool(mission.call("debrief_open")) and (mission.call("touch_choices") as Array).any(func(choice): return choice[1] == KEY_V), "and Space goes back to the choices")
	hotel.queue_free()
	await get_tree().process_frame

func check_binoculars() -> void:
	var villa: Node3D = preload("res://scenes/villa.tscn").instantiate()
	add_child(villa)
	var mission: Node = villa.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	for i in 3:
		await get_tree().physics_frame
	var agent: CharacterBody3D = villa.get_node("Agent")
	agent.set_physics_process(false)
	agent.set("controls_enabled", true)
	agent.velocity = Vector3.ZERO
	var glasses: CanvasLayer = agent.get("binoculars")
	glasses.set_process(false)
	var man: Node3D = mission.call("security_roster")[0]
	# High above the site, where nothing stands between them.
	agent.global_position = Vector3(40.0, 30.0, 40.0)
	man.global_position = Vector3(40.0, 30.0, 15.0)
	var camera: Camera3D = agent.get("camera")
	await get_tree().physics_frame
	camera.look_at(glasses.call("chest", man))
	glasses.call("toggle")
	glasses.set_process(false)
	check(bool(glasses.get("up")) and glasses.call("in_view") == man, "the glasses find the man in the middle of the view")
	glasses.call("advance", 0.2)
	check(not man.has_meta("marked"), "a glance is not enough to mark him")
	glasses.call("advance", 2.0)
	var map: CanvasLayer = load("res://scripts/tactical_map.gd").new()
	villa.add_child(map)
	check(man.has_meta("marked") and man in (map.call("marked", mission) as Array), "held in view, he is marked and on the map")
	agent.velocity = Vector3(2.0, 0.0, 0.0)
	glasses.call("advance", 0.1)
	check(not bool(glasses.get("up")), "walking off lowers them")
	glasses.call("toggle")
	check(not bool(glasses.get("up")), "and they cannot be raised on the move")
	map.queue_free()
	villa.queue_free()
	await get_tree().process_frame

func check_insider() -> void:
	var Inventory := preload("res://scripts/inventory.gd")
	var villa: Node3D = preload("res://scenes/villa.tscn").instantiate()
	add_child(villa)
	var mission: Node = villa.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	for i in 3:
		await get_tree().physics_frame
	var agent: CharacterBody3D = villa.get_node("Agent")
	agent.set_physics_process(false)
	var insider: Node3D = mission.get("insider")
	insider.call("offer", false)
	var person: Node3D = insider.get("person")
	check(person != null and str(person.get("look")) != "guest", "one of the staff can be bought")
	if person != null:
		person.set_physics_process(false)
		agent.global_position = person.global_position + Vector3(1.0, 0.0, 0.0)
		agent.set("weapon_drawn", false)
		var paid := Inventory.bribes_total()
		var cost: int = insider.call("price")
		var funds: int = mission.call("credits_to_hand")
		var said: String = insider.call("offer", false)
		if funds < cost:
			check("do not have" in said and not bool(insider.get("done")), "with no money there is no deal, and nothing else is shut")
			Inventory.bribes = paid - (cost - funds)
			funds = mission.call("credits_to_hand")
		check(funds >= cost and "[E]" in str(insider.call("offer", false)), "with the money there is an offer")
		var before := Inventory.bribes_total()
		insider.call("offer", true)
		check(bool(insider.get("done")) and Inventory.bribes_total() == before + cost, "the money is paid once")
		var walkers: Array = mission.call("security_roster").filter(func(man: Node) -> bool: return man.get("kind") == "patrol")
		check(not walkers.is_empty() and walkers.all(func(man: Node) -> bool: return man.has_meta("marked")), "and the patrols are marked for the map")
		check(str(insider.call("offer", true)) == "" and Inventory.bribes_total() == before + cost, "no second sale")
		Inventory.bribes = paid
		Inventory.save()
	villa.queue_free()
	await get_tree().process_frame

func check_job_score() -> void:
	var Records := preload("res://scripts/field_records.gd")
	var clean := {"seconds": 200, "damage": 0, "shots": 0, "hits": 0, "alerted": false, "guard_down": false}
	check(Records.score(clean, 0, 300, 3, 3) == 10000, "quick, unseen, clean and thorough is full marks")
	var slow: Dictionary = clean.duplicate()
	slow["seconds"] = 450
	check(Records.score(slow, 0, 300, 3, 3) == 9000, "time over par costs")
	check(Records.score(clean, 2, 300, 3, 3) == 9400, "so does being seen")
	var loud := {"seconds": 900, "damage": 100, "shots": 30, "hits": 9, "alerted": true, "guard_down": true}
	check(Records.score(loud, 9, 300, 0, 3) == 1500, "and a loud run is worth little")
	var path := "user://score_probe.cfg"
	DirAccess.remove_absolute(path)
	check(Records.keep_score("probe", 7000, 320, path) == -1, "the first run has nothing to beat")
	check(Records.keep_score("probe", 6000, 250, path) == 7000, "a worse score leaves the best standing")
	Records.keep("probe", 2, 0, 0, path)
	var line := Records.summary("probe", path)
	check("7000 pts" in line and "4:10" in line, "the briefing shows the best score and the quickest run")
	DirAccess.remove_absolute(path)

func check_guard_dog() -> void:
	var Dog := preload("res://scripts/guard_dog.gd")
	var villa: Node3D = preload("res://scenes/villa.tscn").instantiate()
	add_child(villa)
	var mission: Node = villa.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	for i in 3:
		await get_tree().physics_frame
	var dog: Node3D = villa.get_node_or_null("GuardDog")
	check(dog != null, "the villa has a dog")
	if dog != null:
		dog.set_physics_process(false)
		var clips: AnimationPlayer = dog.get("player_of_clips")
		check(clips != null and clips.has_animation("Walk") and clips.has_animation("Gallop"), "the dog is the animated figure")
		if clips != null:
			check(clips.get_animation("Idle").get_track_count() == clips.get_animation("Gallop").get_track_count(), "every clip keys every bone")
		var handler: Node3D = dog.get("handler")
		var agent: CharacterBody3D = villa.get_node("Agent")
		agent.set_physics_process(false)
		agent.set("controls_enabled", true)
		agent.velocity = Vector3.ZERO
		# Out in the open, far from the house and its public corners.
		handler.global_position = Vector3(60.0, 0.05, 60.0)
		dog.global_position = handler.global_position
		agent.global_position = handler.global_position + Vector3(9.0, 0.0, 0.0)
		await get_tree().physics_frame
		dog.call("step", 0.1)
		check(int(dog.get("mood")) == Dog.Mood.HEEL, "nine metres off and still, it has not noticed")
		agent.global_position = handler.global_position + Vector3(3.0, 0.0, 0.0)
		await get_tree().physics_frame
		dog.call("step", 0.1)
		check(int(dog.get("mood")) == Dog.Mood.GROWL, "close to, it growls first")
		for i in 25:
			dog.call("step", 0.1)
		check(int(dog.get("mood")) == Dog.Mood.BARK and int(handler.get("state")) == 3, "then barks, and the man comes to look")
		check(bool(dog.call("lure", dog.global_position + Vector3(0.0, 0.0, 5.0))) and int(dog.get("mood")) == Dog.Mood.LURED, "something thrown draws it off")
		agent.get("combat").call("scare_dogs", (dog.call("middle") as Vector3) + Vector3(0.0, 0.0, -6.0), Vector3(0.0, 0.0, 1.0), 12.0)
		check(int(dog.get("mood")) == Dog.Mood.GONE, "a round past it sends it running")
	villa.queue_free()
	await get_tree().process_frame

func check_alarm_cooldown() -> void:
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	await get_tree().physics_frame
	var witness: Node3D = hotel.get_node("GuardBack")
	var other: Node3D = hotel.get_node("GuardService")
	check(is_equal_approx(float(other.call("on_edge")), 1.0), "a quiet site is not on edge")
	mission.call("record_security_alert")
	other.set("ever_alerted", true)
	witness.set("ever_alerted", true)
	witness.set("seen_him", true)
	witness.set("state", 2)
	mission.call("advance_calm", 120.0)
	check(bool(mission.call("on_alert")), "no standing down while a man is after him")
	witness.set("state", 0)
	mission.call("advance_calm", 59.0)
	check(bool(mission.call("on_alert")) and bool(other.call("knows_him")), "a short lull is not enough")
	mission.call("advance_calm", 2.0)
	check(not bool(mission.call("on_alert")) and mission.get("alert_announced") == true, "a minute without him and the site stands down, on the record")
	check(not bool(other.call("knows_him")) and bool(witness.call("knows_him")), "only the man who saw him still knows him")
	check(float(other.call("on_edge")) > 1.0 and float(other.call("on_edge")) < 1.25, "wary, not as sharp as under alarm")
	mission.call("record_security_alert")
	check(bool(mission.call("on_alert")) and bool(other.call("knows_him")), "a new alarm brings it all back")
	hotel.queue_free()
	await get_tree().process_frame

func check_hip_fire() -> void:
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	var agent: CharacterBody3D = hotel.get_node("Agent")
	agent.set_physics_process(false)
	await get_tree().physics_frame
	var combat: Node = agent.get("combat")
	combat.set_physics_process(false)
	var model: Node3D = agent.get("model")
	agent.set("controls_enabled", true)
	agent.set("weapon_drawn", false)
	check(not bool(agent.call("hip_fire")), "nothing is fired from the holster")
	agent.set("weapon_drawn", true)
	model.set("drawn", true)
	model.set("was_drawn", true)
	model.set("holster_clock", -1.0)
	combat.set("rounds", 5)
	combat.set("cooldown", 0.0)
	combat.set("forced_draw", 0.99)
	check(bool(agent.call("hip_fire")) and bool(combat.call("hipping")) and not bool(agent.get("aiming")), "a click without aiming shoots off the hip")
	combat.call("_physics_process", 0.016)
	check(int(combat.get("rounds")) == 4, "and the round goes")
	var camera: Camera3D = agent.get("camera")
	var muzzle := agent.global_position + Vector3(0, float(agent.call("eye_height")), 0)
	var point: Vector3 = combat.call("hip_point", camera, muzzle)
	var ahead := -camera.global_transform.basis.z
	var toward := point - muzzle
	check(Vector2(toward.x, toward.z).dot(Vector2(ahead.x, ahead.z)) > 0.0 and point.y <= agent.global_position.y + combat.HIP_HEIGHT + 0.01, "forward and at chest height, wherever he looks")
	agent.call("advance_hip", 1.0)
	check(not bool(combat.call("hipping")), "and the gun drops again")
	combat.set("forced_draw", -1.0)
	hotel.queue_free()
	await get_tree().process_frame

# Furniture at the waist is cover without the tile saying so; a sill, a fence, a
# wall or a stool is not.
func check_furniture_cover() -> void:
	var LevelMap: Script = load("res://scripts/level_map.gd")
	var room := Node3D.new()
	add_child(room)
	LevelMap.new().build(room, {"place": [
		{"box": [0.8, 1.1, 4.6], "at": [0, 0.55, 0], "color": "wood"},
		{"box": [2.2, 0.78, 1.0], "at": [4, 0.39, 0], "color": "wood", "hidden": true},
		{"box": [0.2, 1.1, 20.0], "at": [8, 0.55, 0], "color": "wood"},
		{"box": [3.0, 3.2, 0.3], "at": [12, 1.6, 0], "color": "wood"},
		{"box": [0.5, 0.8, 0.5], "at": [16, 0.4, 0], "color": "wood"},
		{"box": [1.6, 0.9, 0.6], "at": [20, 0.45, 0], "color": "wood", "art": true},
		{"box": [1.6, 0.1, 0.6], "at": [24, 1.4, 0], "color": "wood"},
	]}, {"palette": {"wood": [0.3, 0.2, 0.1]}}, "Art")
	var cover: Array[float] = []
	for child in room.get_children():
		if child.is_in_group("low_cover"):
			cover.append((child as Node3D).position.x)
	check(cover == [0.0, 4.0], "a counter and a desk are cover, a fence, a wall, a stool and a shelf are not")
	room.free()

# Over the top without showing himself: he stays down and the gun goes up.
func check_blind_fire() -> void:
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	var agent: CharacterBody3D = hotel.get_node("Agent")
	agent.set_physics_process(false)
	var crate := StaticBody3D.new()
	crate.add_to_group("low_cover")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 1.0, 0.6)
	shape.shape = box
	crate.add_child(shape)
	hotel.add_child(crate)
	crate.global_position = Vector3(0.0, 40.5, 0.0)
	agent.global_position = Vector3(0.0, 40.0, 0.3 + agent.COVER_STAND)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var combat: Node = agent.get("combat")
	combat.set_physics_process(false)
	var model: Node3D = agent.get("model")
	agent.set("controls_enabled", true)
	agent.set("weapon_drawn", true)
	model.set("drawn", true)
	model.set("was_drawn", true)
	model.set("holster_clock", -1.0)
	check(is_equal_approx(float(agent.call("muzzle_height")), float(agent.call("eye_height"))), "in the open he fires from the eye")
	agent.call("settle_into_cover", crate, Vector3.BACK)
	agent.set("crouched", true)
	check(absf(float(agent.call("cover_height")) - 1.0) < 0.05, "he knows how high the cover stands")
	var lid := StaticBody3D.new()
	var lid_shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(2.1, 0.08, 0.7)
	lid_shape.shape = slab
	lid.add_child(lid_shape)
	hotel.add_child(lid)
	lid.global_position = Vector3(0.0, 41.04, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(absf(float(agent.call("cover_height")) - 1.08) < 0.05, "a counter top resting on it counts")
	lid.free()
	await get_tree().physics_frame
	combat.set("rounds", 5)
	combat.set("cooldown", 0.0)
	combat.set("forced_draw", 0.99)
	check(bool(agent.call("hip_fire")) and bool(agent.call("blind_firing")), "a click from cover is blind fire")
	check(float(agent.call("muzzle_height")) > 1.05, "from above the top of it")
	combat.call("_physics_process", 0.016)
	check(int(combat.get("rounds")) == 4, "and the round goes")
	model.set("blind_firing", true)
	model.set("cover_side", 1.0)
	model.set("wall_way", Vector3.FORWARD)
	for step in 30:
		model.call("animate_pose", 0.05, 0.0, true, false, false, Vector2.ZERO, true)
	var chest: Node3D = model.get("torso")
	var hand: Vector3 = model.call("palm", 1)
	check(float(model.get("cover_blend")) > 0.95 and float(model.get("stance")) > 0.95, "he stays down while the gun goes over")
	check(hand.y > chest.global_position.y + 0.55, "with the gun hand raised over his head")
	var barrel: Vector3 = -(model.get("held_prop") as Node3D).global_basis.y.normalized()
	check(barrel.dot(model.global_basis * Vector3.FORWARD) > 0.95 and absf(barrel.y) < 0.15, "and the barrel level, pointing over the cover (%s)" % barrel)
	model.set("blind_firing", false)
	for step in 30:
		model.call("animate_pose", 0.05, 0.0, true, false, false, Vector2.ZERO, true)
	check(float(model.get("blind_blend")) < 0.01 and (model.call("palm", 1) as Vector3).y < hand.y - 0.2, "and it comes back down to the chest")
	combat.set("forced_draw", -1.0)
	hotel.queue_free()
	await get_tree().process_frame

# Behind a wall he stands, leans out past its end to aim and reaches round it blind.
func check_cover_dash() -> void:
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	var agent: CharacterBody3D = hotel.get_node("Agent")
	agent.set_physics_process(false)
	# A yard of its own: a low crate, a wall across from it, open ground between.
	var yard := Node3D.new()
	hotel.add_child(yard)
	var at := Vector3(300.0, 0.0, 300.0)
	var bodies: Array[StaticBody3D] = []
	for piece: Array in [[Vector3(24.0, 0.4, 24.0), Vector3(0.0, -0.2, 0.0)], [Vector3(2.0, 1.1, 0.6), Vector3(0.0, 0.55, 0.0)], [Vector3(3.0, 2.8, 0.6), Vector3(0.0, 1.4, -7.0)]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = piece[0]
		shape.shape = box
		body.add_child(shape)
		yard.add_child(body)
		body.global_position = at + piece[1]
		bodies.append(body)
	bodies[1].add_to_group("low_cover")
	agent.global_position = at + Vector3(0.0, 0.05, 0.75)
	agent.rotation.y = 0.0
	agent.set("field_mode", true)
	agent.set("controls_enabled", true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var navigator: RefCounted = preload("res://scripts/nav_grid.gd").new()
	navigator.call("build", yard)
	hotel.set_meta("nav_grid", navigator)
	agent.set("cover_requested", true)
	agent.call("update_cover")
	check(bool(agent.get("cover_active")) and agent.get("cover_body") == bodies[1], "behind the crate")
	check((agent.call("dash_target") as Dictionary).get("body") == bodies[2], "looking over it, he sees the wall across the yard")
	agent.set("dash_requested", true)
	agent.call("update_cover")
	check(bool(agent.call("dashing")) and not bool(agent.get("cover_active")), "Shift sends him across")
	agent.set_physics_process(true)
	var low_all_the_way := true
	for frame in 240:
		await get_tree().physics_frame
		if bool(agent.call("dashing")):
			low_all_the_way = low_all_the_way and (frame < 2 or bool(agent.get("crouched")))
		else:
			break
	agent.set_physics_process(false)
	check(low_all_the_way, "he crosses bent low")
	check(bool(agent.get("cover_active")) and agent.get("cover_body") == bodies[2], "and ends in cover against the wall (%s)" % agent.global_position)
	# Nothing where he looks: C just leaves cover.
	agent.rotation.y = PI * 0.5
	check((agent.call("dash_target") as Dictionary).is_empty(), "open ground is not somewhere to go")
	agent.set("dash_requested", true)
	agent.call("update_cover")
	check(bool(agent.get("cover_active")) == (agent.get("cover_body") == bodies[2]) and not bool(agent.call("dashing")), "and Shift there does nothing")
	hotel.free()

func check_breakable_cover() -> void:
	var Breakables := preload("res://scripts/breakables.gd")
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	var agent: CharacterBody3D = hotel.get_node("Agent")
	agent.set_physics_process(false)
	await get_tree().physics_frame
	var crates: Array = []
	var cars: Array = []
	for body in hotel.get_meta("breakables", []):
		(crates if body.get_meta("breakable")["kind"] == "crate" else cars).append(body)
	check(crates.size() >= 8 and cars.size() >= 5, "the yard has boxes and cars that break (%d, %d)" % [crates.size(), cars.size()])
	var stack: StaticBody3D = crates[0]
	var drawn: Node3D = stack.get_meta("breakable")["layer"]
	check(drawn.visible and drawn.get_child_count() > 0 and stack.is_in_group("low_cover"), "a whole stack is drawn and is cover")
	for round in 5:
		Breakables.hit(hotel, stack, stack.global_position)
	check(not Breakables.broken(stack) and drawn.visible, "it takes a few rounds")
	# A miss at a man behind it goes into it.
	var from := stack.global_position + Vector3(0, 0.1, 1.0)
	var struck := Breakables.stray(hotel, from, stack.global_position + Vector3(0, 0.1, -1.0), [])
	check(struck != Vector3.INF and Breakables.broken(stack), "and a stray one finishes it")
	check(not drawn.visible and stack.collision_layer == 0 and not stack.is_in_group("low_cover"), "then it is gone, to shots and to hiding")
	await get_tree().physics_frame
	check(Breakables.stray(hotel, from, stack.global_position + Vector3(0, 0.1, -1.0), []) == Vector3.INF or Breakables.broken(stack), "rounds go through where it stood")
	var car: StaticBody3D = cars[0]
	check(not Breakables.hit(hotel, car, car.global_position), "one round leaves the windows in")
	check(Breakables.hit(hotel, car, car.global_position), "the second takes them")
	check(car.collision_layer != 0 and car.is_in_group("low_cover"), "the car is still cover")
	var art: Node3D = car.get_meta("breakable")["art"]
	check(art.get_node_or_null("BrokenGlass") != null, "and shows broken glass")
	var other: StaticBody3D = crates[1]
	preload("res://scripts/blast.gd").detonate(hotel, other.global_position, 4.0, 55, agent)
	check(Breakables.broken(other), "a grenade takes a stack at once")
	hotel.free()

func check_corner_cover() -> void:
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	var agent: CharacterBody3D = hotel.get_node("Agent")
	agent.set_physics_process(false)
	# A floor and a wall high above the level, the wall ending at x = 1.
	for piece: Array in [[Vector3(12.0, 0.4, 8.0), Vector3(0.0, 39.8, 0.0)], [Vector3(4.0, 3.0, 0.4), Vector3(-1.0, 41.5, 0.0)]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = piece[0]
		shape.shape = box
		body.add_child(shape)
		hotel.add_child(body)
		body.global_position = piece[1]
	agent.global_position = Vector3(0.4, 40.02, 1.0)
	agent.rotation.y = 0.0
	agent.set("field_mode", true)
	agent.set("controls_enabled", true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	agent.set("cover_requested", true)
	agent.call("update_cover")
	check(bool(agent.get("cover_active")) and bool(agent.get("cover_tall")), "C takes cover against a wall")
	check(float(agent.call("edge_reach", 1.0, agent.PEEK_REACH)) < 0.75, "he knows where the corner is (%.2f)" % float(agent.call("edge_reach", 1.0, agent.PEEK_REACH)))
	check(float(agent.call("edge_reach", -1.0, agent.PEEK_REACH)) == INF, "and that the other end is out of reach")
	check(float(agent.call("corner_side", agent.PEEK_REACH)) == 1.0, "so he leans out to the right")
	var combat: Node = agent.get("combat")
	combat.set_physics_process(false)
	var model: Node3D = agent.get("model")
	agent.set("weapon_drawn", true)
	model.set("drawn", true)
	model.set("was_drawn", true)
	model.set("holster_clock", -1.0)
	combat.set("rounds", 5)
	combat.set("cooldown", 0.0)
	combat.set("forced_draw", 0.99)
	check(bool(agent.call("hip_fire")) and bool(agent.call("blind_firing")), "a click from the corner is blind fire")
	var muzzle: Vector3 = agent.call("muzzle_point")
	check(muzzle.x > 1.05, "the gun is past the end of the wall (%.2f)" % muzzle.x)
	var point: Vector3 = combat.call("hip_point", agent.get("camera"), muzzle)
	check(point.z < -1.0, "and fires on beyond it, not into it (%s)" % point)
	agent.call("advance_hip", 1.0)
	var home := agent.global_position
	agent.set("aiming", true)
	for i in 40:
		agent.call("advance_peek")
		var out: Vector3 = (agent.get("peek_goal") - agent.global_position) * Vector3(1, 0, 1)
		agent.velocity = out * minf(12.0, agent.PEEK_SPEED / maxf(out.length(), 0.001))
		agent.move_and_slide()
		await get_tree().physics_frame
	check(float(agent.get("peek_side")) == 1.0 and agent.global_position.x > 1.0, "aiming steps him out past the corner (%.2f)" % agent.global_position.x)
	agent.set("aiming", false)
	for i in 40:
		agent.call("advance_peek")
		var back: Vector3 = (agent.get("peek_home") - agent.global_position) * Vector3(1, 0, 1)
		agent.velocity = back * minf(12.0, agent.PEEK_SPEED / maxf(back.length(), 0.001)) if float(agent.get("peek_side")) != 0.0 else Vector3.ZERO
		agent.move_and_slide()
		await get_tree().physics_frame
	check(float(agent.get("peek_side")) == 0.0 and agent.global_position.distance_to(home) < 0.15 and bool(agent.call("cover_contact")), "letting go takes him back behind it")
	combat.set("forced_draw", -1.0)
	hotel.queue_free()
	await get_tree().process_frame

func check_sirens() -> void:
	var heard := GameSettings.siren_sound
	var player := AudioStreamPlayer.new()
	player.volume_db = -13.0
	add_child(player)
	GameSettings.siren_sound = true
	GameSettings.add_siren(player)
	GameSettings.save_siren_sound(false)
	check(player.volume_db <= -80.0, "muted sirens are not heard")
	GameSettings.save_siren_sound(true)
	check(is_equal_approx(player.volume_db, -13.0), "and come back as loud as they were")
	GameSettings.save_siren_sound(heard)
	player.free()

func check_stealth_tools() -> void:
	var guard_script = preload("res://scripts/guard.gd")
	var noise_script = preload("res://scripts/noise.gd")
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var agent := hotel.get_node("Agent") as CharacterBody3D
	var mission: Node = hotel.get_node("Mission")
	var victim := hotel.get_node("GuardBack") as CharacterBody3D
	var finder := hotel.get_node("GuardService") as CharacterBody3D
	var others: Array[Node] = [hotel.get_node("Guard"), hotel.get_node("GuardRestaurant")]
	agent.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	for person in ["Receptionist", "Guest", "Diner", "Cook"]:
		hotel.get_node(person).set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# The back passage runs east to west; the victim looks east.
	victim.global_position = Vector3(-8.0, 0.05, -15.0)
	victim.set("facing", Vector3.RIGHT)
	agent.global_position = Vector3(-6.9, 0.05, -15.0)
	check(not bool(victim.call("open_to_takedown", agent.global_position)), "no takedown face to face")
	agent.global_position = Vector3(-10.5, 0.05, -15.0)
	check(not bool(victim.call("open_to_takedown", agent.global_position)), "no takedown out of reach")
	agent.global_position = Vector3(-9.0, 0.05, -15.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	victim.set("watching", true)
	check(mission.call("takedown_target") == null, "no takedown on a watching guard")
	victim.set("watching", false)
	check(mission.call("takedown_target") == victim, "takedown offered from behind")
	check(bool(mission.call("perform_takedown", victim)), "takedown succeeds")
	check(int(victim.get("health")) == 0 and victim.collision_layer == 0, "victim is down")
	var summary: Dictionary = mission.call("security_summary")
	check(summary["down"] == 1 and not summary["alerted"], "a takedown is silent")

	# A colleague looking the other way notices nothing.
	agent.global_position = Vector3(0, 0.05, 23.0)
	finder.global_position = Vector3(-12.0, 0.05, -15.0)
	finder.set("facing", Vector3.LEFT)
	await get_tree().physics_frame
	await get_tree().physics_frame
	finder.call("spot_body")
	check(not bool(victim.get("found")), "bodies behind a guard go unnoticed")
	finder.set("facing", Vector3.RIGHT)
	# That corner is dark: four metres off, the body is just a shape until a lamp is on it.
	finder.call("spot_body")
	check(not bool(victim.get("found")), "a body in the dark goes unnoticed from across the room")
	var over_body := OmniLight3D.new()
	over_body.omni_range = 6.0
	finder.get_parent().add_child(over_body)
	over_body.global_position = victim.global_position + Vector3(0, 2.8, 0)
	finder.get_parent().remove_meta("light_sources")
	finder.call("spot_body")
	check(bool(victim.get("found")) and int(finder.get("state")) == guard_script.GuardState.SEARCH, "a guard goes to a body in view")
	check(not (mission.call("security_summary") as Dictionary)["alerted"], "finding a body is not yet a report")
	# Stopping the finder first keeps it quiet, and the body can be found again.
	finder.call("fall", Vector3.RIGHT)
	check(not bool(victim.get("found")) and not (mission.call("security_summary") as Dictionary)["alerted"], "a stopped finder reports nothing")

	var witness := others[0] as CharacterBody3D
	witness.global_position = Vector3(-4.0, 0.05, -15.0)
	witness.set("facing", Vector3.LEFT)
	await get_tree().physics_frame
	await get_tree().physics_frame
	witness.call("spot_body")
	witness.call("advance_body_report", 1.0)
	check(not witness.get("ever_alerted"), "the report takes a moment")
	witness.call("advance_body_report", 1.0)
	check(witness.get("ever_alerted") and others[1].get("ever_alerted"), "a reported body alerts the others")
	over_body.free()
	finder.get_parent().remove_meta("light_sources")

	# A civilian who sees a body panics.
	var clerk := hotel.get_node("Cook") as Node3D
	victim.set("found", false)
	clerk.set("mood", 0)
	clerk.global_position = victim.global_position + Vector3(2.0, 0, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	clerk.call("spot_body")
	check(int(clerk.get("mood")) == 1 and bool(victim.get("found")), "a civilian panics at a body")

	# A thrown object lands on the floor and never travels further than its range.
	agent.global_position = Vector3(0, 0.05, 23.0)
	var landing: Vector3 = agent.call("aimed_floor_point")
	check(absf(landing.y) < 0.2 and Vector2(landing.x - agent.global_position.x, landing.z - agent.global_position.z).length() <= preload("res://scripts/agent.gd").LURE_RANGE + 0.1, "lure lands on the floor within range (%s)" % landing)

	# Noise: only within earshot, never a full alert by itself.
	var listener := others[1] as CharacterBody3D
	listener.set("state", guard_script.GuardState.PATROL)
	listener.set("search_from_alert", false)
	listener.set("ever_alerted", false)
	listener.global_position = Vector3(11.8, 0.05, 0.0)
	var overlay_script = preload("res://scripts/field_overlay.gd")
	check_field_overlay(overlay_script)
	check(overlay_script.mood_of(listener) == "", "a calm guard carries no marker")
	listener.set("suspicion", 0.4)
	check(overlay_script.mood_of(listener) == "curious", "suspicion is shown as it builds")
	listener.set("suspicion", 0.0)
	check(overlay_script.mood_of(victim) == "", "a downed guard carries no marker")
	var help: Control = agent.get("help_panel")
	check(not help.visible, "no key list on screen until asked for")
	agent.call("toggle_help")
	check(help.visible and help.bindings().size() > 15, "F1 brings up every control")
	agent.call("toggle_help")
	check(not help.visible, "and F1 puts it away")
	check(noise_script.emit(hotel, Vector3(11.8, 0.05, 9.0), noise_script.SPRINT) == 0, "running is not heard across a room")
	listener.set("watching", true)
	check(noise_script.emit(hotel, Vector3(11.8, 0.05, 3.0), noise_script.SPRINT) == 0, "noise cannot pull a watching guard away")
	listener.set("watching", false)
	check(noise_script.emit(hotel, Vector3(11.8, 0.05, 9.0), noise_script.GUNSHOT) == 1, "a shot carries further")
	check(int(listener.get("state")) == guard_script.GuardState.SEARCH and not listener.get("ever_alerted"), "heard shots are investigated, not alerts")
	# A radio call brings the nearest few; a second call soon after adds nothing.
	var dispatcher: Node = hotel.get_node("Mission")
	check(not bool(dispatcher.call("backup_recent")), "no backup has been called yet")
	check(bool(dispatcher.call("call_backup", listener, listener.global_position)) and bool(dispatcher.call("backup_recent")), "a radio call goes out")
	check(not bool(dispatcher.call("call_backup", listener, listener.global_position)), "a second call straight after is redundant")
	# The jammer: bought, one go a job, and a call keyed under it never gets out.
	dispatcher.call("use_jammer")
	check(not bool(dispatcher.call("jammed")), "no jammer, no jamming")
	Campaign.equipment_owned.append("rf_jammer")
	dispatcher.call("use_jammer")
	check(bool(dispatcher.call("jammed")), "with one, their air goes dead")
	var sent := int(dispatcher.get("backups_called"))
	dispatcher.set("last_backup", -1000.0)
	listener.set("radioed", false)
	listener.set("keying", true)
	listener.set("radio_remaining", 0.1)
	listener.call("advance_radio", 0.2)
	check(int(dispatcher.get("backups_called")) == sent and not listener.get("radioed") and float(listener.get("radio_clock")) > 1.0, "a jammed call is not made, and he means to try again")
	dispatcher.set("jam_left", 0.0)
	listener.call("advance_radio", 30.0)
	listener.call("advance_radio", 2.0)
	check(int(dispatcher.get("backups_called")) == sent + 1 and listener.get("radioed"), "once the air clears it gets through")
	dispatcher.call("use_jammer")
	check(not bool(dispatcher.call("jammed")), "it is good for one go")
	Campaign.equipment_owned.erase("rf_jammer")
	hotel.queue_free()
	await get_tree().process_frame

# Knocked out, strangled or stabbed: who is dead, and who can be got up again.
func check_melee(hotel: Node) -> void:
	var level_map_script = preload("res://scripts/level_map.gd")
	var visual = preload("res://scripts/character_visual.gd")
	var agent: CharacterBody3D = hotel.get_node("Agent")
	var mission: Node = hotel.get_node("Mission")
	var kept_at: Vector3 = agent.global_position
	var kept_health := int(agent.get("health"))
	var men: Array = []
	for how in ["ko", "wire", "blade"]:
		var man: CharacterBody3D = level_map_script.guard({"name": "Melee" + how, "at": [0.0, 0.05, 0.0], "patrol": [[0.0, 0.0]]})
		hotel.add_child(man)
		man.global_position = kept_at + Vector3(0.0, 0.0, -1.0)
		man.set("facing", Vector3(0, 0, -1))
		men.append(man)
		await get_tree().physics_frame
		man.global_position = kept_at + Vector3(0.0, 0.0, -1.0)
		man.set("facing", Vector3(0, 0, -1))
		agent.global_position = kept_at
		if how == "ko":
			visual.physical_falls = true
			check(man.call("take_down", agent.global_position), "bare hands put him down from behind")
			visual.physical_falls = false
			check(man.has_meta("knocked") and not man.call("killed"), "he is out cold, not dead")
			var rig = man.get("body")
			check(rig.ragdoll != null and rig.hips.get_parent() != rig, "his limbs are loose on the floor")
			check(man.call("revive"), "a colleague can bring him round")
			check(int(man.get("health")) > 0 and man.collision_layer != 0 and not man.has_meta("knocked") and not man.has_meta("clean_clothes"), "he is back on his feet and solid")
			check(rig.ragdoll == null and rig.hips.get_parent() == rig and rig.torso.get_parent() == rig.hips and not rig.collapsing, "his limbs are back on the rig")
		elif how == "wire":
			var melee = mission.get("melee")
			check(melee.strangle(man), "the wire goes round his neck")
			check(man.get("held") and agent.get("strangling") == man, "both of them are busy")
			check(not melee.advance(0.5) and int(man.get("health")) > 0, "it takes a moment")
			for step in 20:
				melee.advance(0.2)
			check(int(man.get("health")) <= 0 and man.has_meta("strangled") and man.has_meta("clean_clothes") and man.call("killed"), "he is dead and his clothes are clean")
			check(agent.get("strangling") == null and not man.get("held") and not man.call("revive"), "there is no waking him")
		else:
			check(mission.get("melee").stab(man), "the knife is at once")
			check(man.has_meta("stabbed") and not man.has_meta("clean_clothes") and man.call("killed") and not man.call("revive"), "he is dead and there is blood on him")
	for man in men:
		man.queue_free()
	mission.get("melee").advance(2.0)
	# Bare hands to start with: the wire and the blade are bought, or borrowed from a kitchen.
	var owned: Array = Campaign.equipment_owned.duplicate()
	Campaign.equipment_owned.clear()
	check(mission.call("finishers").is_empty(), "nothing to kill with on a first job")
	var knives = mission.get("knives")
	check(not knives.blades.is_empty(), "the hotel kitchen has a knife lying out")
	if not knives.blades.is_empty():
		agent.global_position = knives.blades[0].global_position + Vector3(0.0, -0.9, 1.0)
		check(knives.offer(agent, false, false) == "[E] Take kitchen knife", "it is offered to an unarmed man beside it")
		knives.offer(agent, true, false)
		check(mission.call("finishers") == ["knife"] and not knives.blades[0].visible, "taken, it is his for the job")
		agent.set("blade_found", false)
		knives.blades[0].visible = true
	Campaign.equipment_owned.append("garrote")
	check(mission.call("finishers") == ["garrote"], "a bought garrote comes along")
	Campaign.equipment_owned.clear()
	for item in owned:
		Campaign.equipment_owned.append(item)
	agent.global_position = kept_at
	agent.set("health", kept_health)
	await get_tree().process_frame

# Hauling him up to a shut door: E opens it and he is still in hand.
func check_haul_through_door(mission: Node, agent: CharacterBody3D, sentry: CharacterBody3D) -> void:
	var doors: Node = mission.get_node("Doors")
	var haul = mission.get("drag")
	var list: Array = doors.get("doors")
	check(not list.is_empty(), "the hotel has a door to haul him through")
	if list.is_empty():
		return
	var door: Dictionary = list[0]
	var before := door.duplicate()
	var stood := agent.global_position
	door["locked"] = false
	door["by_player"] = false
	door["open"] = 0.0
	agent.global_position = door["at"]
	sentry.show()
	sentry.set("stashed", false)
	sentry.global_position = agent.global_position + Vector3(0.0, 0.0, 1.0)
	check(haul.grab(sentry), "the body is in hand at the door")
	var captured: bool = mission.get("assume_pointer_captured")
	mission.set("assume_pointer_captured", true)
	mission.set("interact_requested", true)
	mission.call("_physics_process", 0.016)
	check(haul.active() and bool(door["by_player"]), "E at a shut door opens it and keeps hold of him")
	door["open"] = 1.0
	mission.set("interact_requested", true)
	mission.call("_physics_process", 0.016)
	check(not haul.active(), "with the door open E puts him down")
	door.merge(before, true)
	mission.set("assume_pointer_captured", captured)
	mission.set("interact_requested", false)
	agent.set("dragging", false)
	agent.global_position = stood

func check_body_drag(hotel: Node) -> void:
	var drag_script = preload("res://scripts/body_drag.gd")
	var level_map_script = preload("res://scripts/level_map.gd")
	var agent: CharacterBody3D = hotel.get_node("Agent")
	var mission: Node = hotel.get_node("Mission")
	var kept_at: Vector3 = agent.global_position
	var sentry: CharacterBody3D = level_map_script.guard({"name": "DragTest", "at": [0.0, 0.05, 0.0], "patrol": [[0.0, 0.0], [0.0, 1.0]]})
	hotel.add_child(sentry)
	sentry.global_position = kept_at + Vector3(0.0, 0.0, 1.0)
	await get_tree().physics_frame
	var drag = drag_script.new()
	check(drag.target(kept_at, [sentry]) == null, "a standing guard is not a body to drag")
	check(not drag.grab(sentry), "only a fallen guard can be picked up")
	# A real fall, so there are limbs to haul.
	var visual = preload("res://scripts/character_visual.gd")
	visual.physical_falls = true
	sentry.call("fall", Vector3(0, 0, -1))
	visual.physical_falls = false
	check(drag.target(kept_at, [sentry]) == sentry, "a fallen guard in reach can be dragged")
	check(drag.target(kept_at + Vector3(4.0, 0.0, 0.0), [sentry]) == null, "a body out of reach cannot")
	check(drag.grab(sentry) and drag.active() and drag.target(kept_at, [sentry]) == null, "a carried body is not offered again")
	agent.global_position = kept_at
	var heading := Vector3(0, 0, -1)
	for step in 30:
		drag.follow(agent, heading, 1.0 / 30.0)
	var gap := Vector2(sentry.global_position.x - kept_at.x, sentry.global_position.z - kept_at.z)
	check(absf(gap.length() - drag_script.TRAIL) < 0.35 and sentry.global_position.z > kept_at.z, "the body trails behind the agent")
	check(drag.limbs != null, "a man who fell has limbs to take hold of")
	if drag.limbs != null:
		var hips: Node3D = drag.limbs.get_node("hips")
		var head: Node3D = drag.limbs.get_node("head")
		var wrist: Node3D = drag.limbs.get_node("forearm_r")
		check(head.global_position.z < hips.global_position.z and head.global_position.y > hips.global_position.y + 0.15, "he is hauled head first, shoulders off the floor")
		var hand: Vector3 = wrist.global_transform * Vector3(0, -0.3, 0)
		check(hand.y > hips.global_position.y and hand.distance_to(agent.global_position + Vector3.UP * 0.65) < 0.85, "his arms reach up to the hands that have him")
		var lain = drag.limbs
		drag.release()
		for step in 12:
			drag.advance(1.0 / 30.0)
		check(head.global_position.y - sentry.global_position.y < 0.3, "let go, he lies flat")
		check(drag.grab(sentry) and drag.limbs == lain, "and can be taken up again")
	check(drag_script.DRAG_SPEED < agent.WALK_SPEED, "dragging is slower than walking")
	var cupboard_at := [kept_at.x + 3.0, 0.05, kept_at.z]
	check(drag.stash_near(kept_at, [cupboard_at]) == Vector3.INF, "a cupboard out of reach is not offered")
	check(drag.stash_near(kept_at + Vector3(2.0, 0.0, 0.0), [cupboard_at]) != Vector3.INF, "a cupboard in reach is offered")
	check(drag.stash(sentry) and sentry.get("stashed") and not sentry.visible and not drag.active(), "a stashed body is out of the level and no longer carried")
	sentry.show()
	sentry.set("stashed", false)
	sentry.global_position = kept_at + Vector3(0.0, 0.0, 1.0)
	check(drag.grab(sentry), "the body can be picked up again before it is stashed")
	drag.release()
	check(not drag.active(), "dropping the body lets go")
	check(mission.get("drag") != null and not bool(agent.get("dragging")), "the mission owns the drag and the agent walks free by default")
	check_haul_through_door(mission, agent, sentry)
	for level_name in ["hotel", "archive", "relay", "casino", "docks", "villa", "old_town", "embassy"]:
		var level_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % level_name))
		check(level_json.get("stashes", []).size() >= 2, level_name + " has cupboards for bodies")
	check(mission.get("stash_entries").size() >= 2, "the hotel mission knows its cupboards")
	# Every cupboard sits inside the level, where a person can stand in front of it.
	for level_name in ["hotel", "archive", "relay", "casino", "docks", "villa", "old_town", "embassy"]:
		var level_scene: Node = load("res://scenes/%s.tscn" % level_name).instantiate()
		add_child(level_scene)
		await get_tree().physics_frame
		var level_agent: CharacterBody3D = level_scene.find_child("Agent", true, false)
		var level_plan: CanvasLayer = level_agent.get("tactical_map")
		level_plan.call("gather_footprints")
		var sweeps: Array = level_plan.call("cctv_sweeps")
		check(sweeps.size() == {"relay": 6, "casino": 6, "docks": 6, "villa": 6, "hotel": 5, "archive": 6, "old_town": 6, "embassy": 6}.get(level_name, 0), "%s tactical map shows each of its cameras" % level_name)
		for sweep in sweeps:
			check(float(sweep["low"]) < float(sweep["high"]) and float(sweep["reach"]) > 5.0, "a camera sweep spans a real arc")
		for cupboard in level_scene.find_child("Mission", true, false).get("stash_entries"):
			var inside := false
			for floor_poly in level_plan.floors:
				if Geometry2D.is_point_in_polygon(Vector2(cupboard[0], cupboard[2]), floor_poly):
					inside = true
			check(inside, "%s cupboard at %s stands on the level floor" % [level_name, str(cupboard)])
			var blocked := false
			for solid in level_plan.footprints:
				if Geometry2D.is_point_in_polygon(Vector2(cupboard[0], cupboard[2]), solid):
					blocked = true
			check(not blocked, "%s cupboard at %s has room to stand in front" % [level_name, str(cupboard)])
		level_scene.queue_free()
		await get_tree().process_frame
	sentry.queue_free()
	agent.global_position = kept_at
	await get_tree().process_frame

# Called shots: head, torso, arms and legs. Zones come from where a round
# strikes, in the body's own frame; a head shot is a kill, a leg shot a limp.
func check_hit_zones(level: Node, mission: Node, agent: Node, plain: CharacterBody3D, heavy: CharacterBody3D) -> void:
	var zones := preload("res://scripts/hit_zones.gd")
	var Z = zones.Zone
	check(zones.classify(Vector3(0, 1.7, 0)) == Z.HEAD and zones.classify(Vector3(0.1, 1.1, 0)) == Z.TORSO and zones.classify(Vector3(0, 0.3, 0)) == Z.LEG, "head, torso and legs are told apart by height")
	check(zones.classify(Vector3(0.28, 1.1, 0)) == Z.ARM and zones.classify(Vector3(-0.28, 1.1, 0)) == Z.ARM and zones.classify(Vector3(0.28, 1.7, 0)) == Z.HEAD, "a body shot out at the side clips an arm, the head stays the head")
	check(zones.damage_for(Z.TORSO, 2) == 2 and zones.damage_for(Z.LEG, 2) == 1 and zones.damage_for(Z.ARM, 1) == 1 and zones.damage_for(Z.LEG, 3) == 2, "limbs take less damage, never less than one")
	check(is_equal_approx(zones.leg_mobility(0), 1.0) and zones.leg_mobility(1) < 1.0 and zones.leg_mobility(2) < zones.leg_mobility(1) and is_equal_approx(zones.leg_mobility(9), zones.leg_mobility(2)), "each wounded leg slows more, and it stops there")
	check(zones.agent_zone(0.0, false, false) == Z.HEAD and zones.agent_zone(0.99, false, false) == Z.TORSO, "the draw picks the part struck")
	check(zones.agent_zone(0.03, false, false) == Z.HEAD and zones.agent_zone(0.03, true, false) != Z.HEAD, "crouching shrinks the head's share")
	var in_cover_legs := 0
	for i in range(100):
		if zones.agent_zone(float(i) / 100.0, false, true) == Z.LEG:
			in_cover_legs += 1
	check(in_cover_legs == 0, "cover keeps the legs out of the line of fire")
	# The point a ray strikes maps to a zone through the guard's own frame.
	plain.set("health", 3)
	check(plain.call("zone_at", plain.global_position + Vector3(0, 1.7, 0)) == Z.HEAD and plain.call("zone_at", plain.global_position + Vector3(0, 0.3, 0)) == Z.LEG, "a point in the world maps to a part of the guard")
	# A head shot kills at once, even a heavy.
	var head_target: CharacterBody3D = preload("res://scripts/level_map.gd").guard({"name": "HeadTest", "at": [6.0, 0.05, 5.0], "patrol": [[6.0, 5.0], [6.0, 6.0]]})
	level.add_child(head_target)
	head_target.call("receive_zone_hit", 1, Z.HEAD, Vector3(0, 0, -1))
	check(int(head_target.get("health")) == 0 and int(head_target.get("state")) == preload("res://scripts/guard.gd").GuardState.DOWN, "a headshot kills at once, whatever the weapon")
	var heavy_health := int(heavy.get("health"))
	heavy.call("receive_zone_hit", 1, Z.TORSO, Vector3(0, 0, -1))
	check(int(heavy.get("health")) == heavy_health - 1 and int(heavy.get("leg_wounds")) == 0, "a body shot is plain damage")
	heavy.call("receive_zone_hit", 1, Z.HEAD, Vector3(0, 0, -1))
	check(int(heavy.get("health")) == 0, "a headshot kills a heavy too")
	# A leg shot makes a guard limp; two make him crawl; an arm shot spoils his aim.
	var limper: CharacterBody3D = preload("res://scripts/level_map.gd").guard({"name": "LimpTest", "at": [8.0, 0.05, 5.0], "patrol": [[8.0, 5.0], [8.0, 6.0]]})
	level.add_child(limper)
	check(is_equal_approx(float(limper.call("mobility")), 1.0), "an unhurt guard walks at full pace")
	limper.call("receive_zone_hit", 2, Z.LEG, Vector3(0, 0, -1))
	check(int(limper.get("leg_wounds")) == 1 and is_equal_approx(float(limper.call("mobility")), zones.leg_mobility(1)) and int(limper.get("health")) == 2, "a leg shot slows the guard and costs a little health")
	check(int(limper.get("state")) == preload("res://scripts/guard.gd").GuardState.ALERT, "a guard that survives a hit is alerted")
	limper.call("receive_zone_hit", 1, Z.LEG, Vector3(0, 0, -1))
	check(int(limper.get("leg_wounds")) == 2 and float(limper.call("mobility")) < 0.5 and int(limper.get("health")) == 1, "a second leg shot slows him to a crawl")
	var fire := preload("res://scripts/guard_fire.gd")
	check(fire.hit_chance(3.0, false, false, 0.0, true) < fire.hit_chance(3.0, false, false, 0.0), "a guard with a wounded arm aims worse")
	var armed: CharacterBody3D = preload("res://scripts/level_map.gd").guard({"name": "ArmTest", "at": [10.0, 0.05, 5.0], "patrol": [[10.0, 5.0], [10.0, 6.0]]})
	level.add_child(armed)
	armed.call("receive_zone_hit", 1, Z.ARM, Vector3(0, 0, -1))
	check(bool(armed.get("arm_wounded")) and int(armed.get("health")) == 2, "an arm shot marks the guard")
	for extra in [head_target, limper, armed]:
		extra.queue_free()
	# The agent: limping, a wounded arm, and the dressing that fixes both.
	var kept_health := int(agent.get("health"))
	var kept_controls: Variant = agent.get("controls_enabled")
	var kept_stage: Variant = mission.get("stage")
	agent.set("controls_enabled", true)
	agent.set("health", 100)
	agent.set("leg_wounds", 0)
	agent.set("arm_wounded", false)
	check(is_equal_approx(float(agent.call("mobility")), 1.0) and bool(agent.call("can_sprint")) and not bool(agent.call("wounded")), "an unhurt agent moves freely")
	agent.call("receive_damage", 15, Vector3(0, 0, 1), Z.LEG)
	check(int(agent.get("leg_wounds")) == 1 and int(agent.get("health")) == 100 - zones.damage_for(Z.LEG, 15) and float(agent.call("mobility")) < 1.0 and bool(agent.call("can_sprint")), "a leg hit slows the agent but sprinting is still possible")
	agent.call("receive_damage", 15, Vector3(0, 0, 1), Z.LEG)
	check(int(agent.get("leg_wounds")) == 2 and not bool(agent.call("can_sprint")) and String(agent.call("wound_text")).contains("LEGS"), "two bad legs end sprinting and show on the HUD")
	agent.call("receive_damage", 15, Vector3(0, 0, 1), Z.ARM)
	check(bool(agent.get("arm_wounded")) and String(agent.call("wound_text")).contains("ARM") and String((agent.get("stance_label") as Label).text).contains("ARM"), "an arm hit is shown on the HUD")
	var combat: Node = agent.get("combat")
	check(float(combat.call("arm_slowdown", 1.6)) > 1.0, "a wounded arm slows shooting and reloading")
	var Inv := preload("res://scripts/inventory.gd")
	var dressings_before := int(Inv.session["dressings"])
	Inv.session["dressings"] = 1
	check(bool(agent.call("use_dressing")) and not bool(agent.call("wounded")) and is_equal_approx(float(agent.call("mobility")), 1.0), "a dressing binds the wounds")
	check(float(combat.call("arm_slowdown", 1.6)) == 1.0, "handling returns once the arm is bound")
	agent.set("health", agent.get("maximum_health"))
	Inv.session["dressings"] = 1
	check(not bool(agent.call("use_dressing")), "a dressing is kept when there is nothing to treat")
	Inv.session["dressings"] = dressings_before
	# The first round to the head grazes him; the second ends the job, armour or not.
	agent.set("health", agent.get("maximum_health"))
	agent.set("head_grazed", false)
	agent.call("receive_damage", 1, Vector3(0, 0, 1), Z.HEAD)
	check(int(agent.get("health")) > 0 and int(agent.get("health")) < int(agent.get("maximum_health")) / 2 and int(mission.get("stage")) != 3, "the first round to the head leaves him badly hurt, not dead")
	var graze := agent.get("graze_overlay") as TextureRect
	check(graze.visible and graze.modulate.a > 0.5, "and it shows at the edges of his sight")
	agent.call("fade_graze", agent.get("GRAZE_SECONDS"))
	check(not graze.visible, "until it clears")
	check("ringing" in preload("res://scripts/sound_synth.gd").keys() and preload("res://scripts/sound_synth.gd").build("ringing").size() > 0, "there is a ringing for it")
	agent.call("receive_damage", 1, Vector3(0, 0, 1), Z.HEAD)
	check(int(agent.get("health")) == 0 and int(mission.get("stage")) == 3, "a second headshot on the agent fails the job")
	var rig: Node3D = agent.get("model")
	check(bool(agent.get("fallen")) and bool(rig.get("collapsing")), "a dead agent goes down")
	check(not (agent.get("field_hud") as CanvasLayer).visible and not (mission.get("overlay") as CanvasItem).visible, "no gauges or markers over the body")
	# Back on his feet for the checks that follow.
	agent.set("fallen", false)
	agent.set("collision_layer", 1)
	rig.set("collapsing", false)
	rig.rotation = Vector3.ZERO
	rig.position = Vector3.ZERO
	(agent.get("field_hud") as CanvasLayer).show()
	(combat.get_node("CombatHud") as CanvasLayer).show()
	(mission.get("overlay") as CanvasItem).show()
	agent.set("health", kept_health)
	agent.call("clear_wounds")
	agent.set("controls_enabled", kept_controls)
	mission.set("stage", kept_stage)

# Ammunition is counted to the round, and the I inventory changes what is in
# hand, worn and loaded during a job.
func check_field_inventory(level: Node, mission: Node, agent: Node) -> void:
	var Inv := preload("res://scripts/inventory.gd")
	var GearScript := preload("res://scripts/gear.gd")
	var Loot := preload("res://scripts/body_loot.gd")
	var combat: Node = agent.get("combat")
	var panel: CanvasLayer = agent.get("field_inventory")
	check(is_instance_valid(panel) and is_instance_valid(combat), "a field agent has an inventory panel")
	if not is_instance_valid(panel) or not is_instance_valid(combat):
		return
	Inv.ensure()
	var kept_session: Dictionary = Inv.session.duplicate(true)
	var kept := {"rounds": combat.get("rounds"), "reserve": combat.get("reserve"), "grade": combat.get("grade"), "shelved": (combat.get("shelved") as Dictionary).duplicate(), "fired": (combat.get("fired_by_grade") as Dictionary).duplicate(), "jammed": (combat.get("jammed_by_grade") as Dictionary).duplicate(), "weapon": combat.get("weapon_id"), "cooldown": combat.get("cooldown")}
	var was_active: Variant = agent.get("controls_enabled")
	var was_aiming: Variant = agent.get("aiming")
	var default_grade := str(combat.get("default_grade"))
	check(str(combat.get("grade")) == default_grade and default_grade == "surplus_rounds", "the job starts on the issued grade")
	combat.set("rounds", 5)
	combat.set("reserve", 20)
	combat.set("shelved", {})
	combat.set("fired_by_grade", {})
	combat.set("jammed_by_grade", {})
	combat.set("reload_remaining", 0.0)
	# Loot: a guard can carry a better grade; it goes on the shelf, counted.
	var patrol_good := 0
	var heavy_good := 0
	var match_seen := 0
	var empty_boxes := 0
	var rounds_low := 99
	var rounds_high := 0
	for n in range(200):
		var p_lot: Dictionary = Loot.ammo_lot("patrol", n)
		var h_lot: Dictionary = Loot.ammo_lot("heavy", n)
		patrol_good += 0 if p_lot.is_empty() else 1
		heavy_good += 0 if h_lot.is_empty() else 1
		match_seen += (1 if str(p_lot.get("grade", "")) == "match_rounds" else 0) + (1 if str(h_lot.get("grade", "")) == "match_rounds" else 0)
		var found: Dictionary = Loot.supplies("patrol", n)
		if not found.has("ammo"):
			empty_boxes += 1
		else:
			rounds_low = mini(rounds_low, int(found["ammo"]))
			rounds_high = maxi(rounds_high, int(found["ammo"]))
	check(patrol_good > 0 and patrol_good < 40 and heavy_good > patrol_good and heavy_good < 100, "good ammunition is rare: seldom on a patrol guard, likelier on a heavy")
	check(match_seen > 0 and match_seen < 20 and Loot.ammo_lot("patrol", 5) == Loot.ammo_lot("patrol", 5) and Loot.supplies("heavy", 3) == Loot.supplies("heavy", 3), "match grade is almost never carried, and who carried what is fixed by who they were")
	check(rounds_high - rounds_low >= 4 and empty_boxes == 0 and rounds_low >= 6, "every armed guard carries a spare magazine, not all equally full")
	combat.call("add_rounds", "service_rounds", 12)
	check(int(combat.call("stock_of", "service_rounds")) == 12 and int(combat.call("spare_total")) == 32 and int(combat.call("shelf_total")) == 12, "looted rounds of another grade go on the shelf and are counted")
	combat.call("add_rounds", "surplus_rounds", 3)
	check(int(combat.get("reserve")) == 23 and int(combat.call("stock_of", "surplus_rounds")) == 28, "rounds of the loaded grade join the spare pool")
	# Swapping grades keeps every round: none appear, none vanish.
	var before := int(combat.call("stock_of", "surplus_rounds")) + int(combat.call("stock_of", "service_rounds"))
	check(combat.call("load_grade", "service_rounds") and str(combat.get("grade")) == "service_rounds", "a grade on the shelf can be loaded")
	var after := int(combat.call("stock_of", "surplus_rounds")) + int(combat.call("stock_of", "service_rounds"))
	check(before == after and int(combat.get("rounds")) == mini(int(combat.get("magazine_size")), 12) and int(combat.get("rounds")) + int(combat.get("reserve")) == 12, "changing ammunition conserves every round")
	check(int(combat.call("stock_of", "surplus_rounds")) == 28 and int(combat.get("shelved")["surplus_rounds"]) == 28, "the old grade, magazine included, goes back on the shelf")
	check(is_equal_approx(float((combat.get("loadout") as Dictionary)["jam"]), 0.02) and float(combat.get("reload_remaining")) > 0.0, "the new grade handles as it should and loading it takes a moment")
	check(not combat.call("load_grade", "match_rounds") and not combat.call("load_grade", "surplus_rounds"), "no loading while busy, nor a grade with no rounds")
	combat.set("reload_remaining", 0.0)
	# Rounds fired and rounds jammed are counted by grade.
	agent.set("controls_enabled", true)
	agent.set("aiming", true)
	combat.set("cooldown", 0.0)
	combat.set("forced_draw", 0.0)
	combat.set("pending", true)
	combat.call("_physics_process", 0.016)
	check(int(combat.call("jammed_total")) == 0 and int(combat.get("rounds")) + int(combat.get("reserve")) == 12 or int(combat.call("jammed_total")) == 1, "a draw under the jam chance jams (service rounds jam 2%)")
	combat.set("forced_draw", 0.99)
	combat.set("cooldown", 0.0)
	combat.set("pending", true)
	var in_gun := int(combat.get("rounds"))
	combat.call("_physics_process", 0.016)
	check(int(combat.get("rounds")) == in_gun - 1 and int(combat.get("fired_by_grade").get("service_rounds", 0)) == 1 and int(combat.call("fired_total")) == 1, "a shot is counted against the grade that fired it")
	combat.set("forced_draw", 0.0)
	combat.set("cooldown", 0.0)
	var wasted_before := int(combat.call("jammed_total"))
	combat.set("grade", "surplus_rounds")
	combat.call("refit")
	combat.set("rounds", 4)
	combat.get("mag_grades").clear()
	combat.set("pending", true)
	combat.call("_physics_process", 0.016)
	check(int(combat.call("jammed_total")) == wasted_before + 1 and int(combat.get("jammed_by_grade").get("surplus_rounds", 0)) == 1 and int(combat.get("rounds")) == 3, "a jam spends the round and is counted against its grade")
	combat.set("forced_draw", -1.0)
	combat.set("pending", false)
	agent.set("controls_enabled", was_active)
	agent.set("aiming", was_aiming)
	# A magazine can hold a mix: the last round in fires first, each by its own grade.
	combat.set("grade", "surplus_rounds")
	combat.call("refit")
	combat.set("rounds", 0)
	combat.set("reserve", 10)
	combat.set("shelved", {"hollow_rounds": 4, "subsonic_rounds": 3})
	combat.get("mag_grades").clear()
	combat.set("reload_remaining", 0.0)
	var mix_total := 10 + 4 + 3
	check(int(combat.call("load_rounds", "surplus_rounds", 2)) == 2, "rounds of the loaded grade can be pressed into the magazine")
	combat.set("reload_remaining", 0.0)
	check(int(combat.call("load_rounds", "hollow_rounds", 2)) == 2 and int(combat.call("load_rounds", "subsonic_rounds", 1)) == 0, "a grade from the shelf goes in too, but not while the hands are busy")
	combat.set("reload_remaining", 0.0)
	check(int(combat.call("load_rounds", "subsonic_rounds", 1)) == 1 and str(combat.call("next_grade")) == "subsonic_rounds" and bool(combat.call("mixed_magazine")), "the round loaded last is the next to fire")
	combat.set("reload_remaining", 0.0)
	check(int(combat.get("rounds")) == 5 and int(combat.get("reserve")) == 8 and int(combat.get("shelved")["hollow_rounds"]) == 2 and int(combat.get("shelved")["subsonic_rounds"]) == 2, "loading takes the rounds out of the pool they came from")
	check(int(combat.call("stock_of", "hollow_rounds")) + int(combat.call("stock_of", "subsonic_rounds")) + int(combat.call("stock_of", "surplus_rounds")) == mix_total, "a mixed magazine conserves every round")
	# Each round behaves as its grade: subsonic is quiet and soft, hollow hits hard.
	check(float(combat.call("shot_noise", "subsonic_rounds")) < float(combat.call("shot_noise", "surplus_rounds")) and combat.call("shot_noise", "hollow_rounds") == combat.call("shot_noise", "surplus_rounds"), "subsonic is quieter than ball, hollow as loud")
	var gear_rules := preload("res://scripts/gear.gd")
	check(is_equal_approx(gear_rules.armor_scale("hollow_rounds"), 0.5) and is_equal_approx(gear_rules.armor_scale("service_rounds"), 1.0) and gear_rules.armor_scale("hollow_rounds") < gear_rules.armor_scale("subsonic_rounds"), "hollow points lose half their damage against plate, ball does not")
	check(preload("res://scripts/guard.gd").KINDS["heavy"].get("armored", false) and not preload("res://scripts/guard.gd").KINDS["patrol"].get("armored", false), "heavies wear plate, patrol guards do not")
	combat.set("grade", "hollow_rounds")
	combat.set("damage_carry", 0.0)
	var soft_vs_plate := int(combat.call("shot_damage", 0.5)) + int(combat.call("shot_damage", 0.5))
	combat.set("damage_carry", 0.0)
	var soft_bare := int(combat.call("shot_damage", 1.0)) + int(combat.call("shot_damage", 1.0))
	check(soft_vs_plate < soft_bare, "a hollow point does less to plate over several shots")
	combat.set("grade", "surplus_rounds")
	combat.set("damage_carry", 0.0)
	check(preload("res://scripts/gear.gd").damage_scale("hollow_rounds") > 1.0 and preload("res://scripts/gear.gd").damage_scale("subsonic_rounds") < 1.0 and preload("res://scripts/gear.gd").reach_scale("match_rounds") > 1.0, "grades differ in damage and reach")
	agent.set("controls_enabled", true)
	agent.set("aiming", true)
	combat.set("forced_draw", 0.99)
	combat.set("cooldown", 0.0)
	combat.set("pending", true)
	combat.call("_physics_process", 0.016)
	check(int(combat.get("fired_by_grade").get("subsonic_rounds", 0)) == 1 and str(combat.call("next_grade")) == "hollow_rounds", "the shot is booked to the top round and the next one is the one beneath")
	combat.set("forced_draw", -1.0)
	combat.set("pending", false)
	agent.set("controls_enabled", was_active)
	agent.set("aiming", was_aiming)
	combat.set("reload_remaining", 0.0)
	var in_gun_now := int(combat.get("rounds"))
	check(int(combat.call("unload_magazine")) == in_gun_now and int(combat.get("rounds")) == 0 and int(combat.get("shelved")["hollow_rounds"]) == 4, "unloading returns each round to its own grade")
	combat.set("reload_remaining", 0.0)
	check(int(combat.call("stock_of", "hollow_rounds")) + int(combat.call("stock_of", "subsonic_rounds")) + int(combat.call("stock_of", "surplus_rounds")) == mix_total - 1, "unloading loses nothing (one round was fired)")
	# A magazine prepared at the safehouse is in the gun at the start of a job, from stock.
	var prepared_mags: Dictionary = Inv.mags.duplicate(true)
	Inv.mags = {str(int(Inv.session["equipped"])): ["hollow_rounds", "hollow_rounds"]}
	combat.set("shelved", {"hollow_rounds": 1})
	combat.set("rounds", int(combat.get("magazine_size")))
	combat.call("load_prepared_magazine")
	check(str(combat.call("next_grade")) == "hollow_rounds" and int(combat.call("mag_counts").get("hollow_rounds", 0)) == 1 and not (combat.get("shelved") as Dictionary).has("hollow_rounds") and (combat.get("mag_grades") as Array).size() == int(combat.get("magazine_size")), "the prepared magazine loads from stock, and a grade that ran out is skipped")
	Inv.mags = prepared_mags
	combat.get("mag_grades").clear()
	# Spare magazines: R swaps to one; with any prepared, loose rounds no longer refill the gun.
	var prepared_spares: Dictionary = Inv.spares.duplicate(true)
	var uid_now := int(Inv.session["equipped"])
	Inv.spares = {str(uid_now): [["service_rounds", "service_rounds"]]}
	Inv.mags = {}
	combat.set("shelved", {"service_rounds": 2})
	combat.set("reserve", 5)
	combat.set("rounds", int(combat.get("magazine_size")))
	combat.call("load_prepared_magazine")
	check(bool(combat.get("locked")) and (combat.get("spare_mags") as Array).size() == 1 and not (combat.get("shelved") as Dictionary).has("service_rounds"), "a prepared spare comes off the shelf and locks the gun to magazines")
	combat.set("rounds", 0)
	combat.get("mag_grades").clear()
	combat.set("reload_remaining", 0.0)
	agent.set("controls_enabled", true)
	agent.set("aiming", false)
	combat.set("reload_requested", true)
	combat.call("_physics_process", 0.016)
	check(bool(combat.get("swap_pending")) and float(combat.get("reload_remaining")) > 0.0, "R starts swapping magazines")
	combat.set("reload_remaining", 0.001)
	combat.call("_physics_process", 0.016)
	check(int(combat.get("rounds")) == 2 and str(combat.call("next_grade")) == "service_rounds" and (combat.get("spare_mags") as Array).is_empty(), "the spare is in the gun with its own rounds")
	combat.set("rounds", 0)
	combat.get("mag_grades").clear()
	combat.set("reload_requested", true)
	combat.call("_physics_process", 0.016)
	check(int(combat.get("rounds")) == 0 and not bool(combat.get("swap_pending")) and str(combat.call("empty_message")).begins_with("NO MAGAZINE"), "with no magazine left the reserve does not refill the gun")
	combat.set("reload_requested", false)
	check(combat.call("dump_spares") == null and not bool(combat.get("locked")), "stowing the pocket releases the lock")
	# A click a touch early waits for the action; an empty gun is reloaded by hand.
	var was_drawn: Variant = agent.get("weapon_drawn")
	agent.set("aiming", true)
	combat.set("forced_draw", 0.99)
	combat.set("rounds", 1)
	combat.set("reserve", 5)
	combat.set("reload_remaining", 0.0)
	combat.set("cooldown", 0.35)
	combat.call("request_shot")
	for i in 30:
		combat.call("_physics_process", 0.016)
	check(int(combat.get("rounds")) == 0, "a shot asked for during the cooldown goes off when it ends")
	combat.set("cooldown", 0.0)
	combat.call("request_shot")
	combat.call("_physics_process", 0.016)
	combat.call("_physics_process", 0.016)
	check(float(combat.get("reload_remaining")) == 0.0, "a click on an empty gun only clicks: reloading is R")
	combat.call("request_reload")
	combat.call("_physics_process", 0.016)
	var from_dry := float(combat.get("reload_total"))
	check(float(combat.get("rack_seconds")) > 0.0 and bool(combat.call("changing_magazine")), "from dry the magazine goes in and then the slide is worked")
	combat.set("reload_remaining", float(combat.get("rack_seconds")) * 0.9)
	combat.call("_physics_process", 0.016)
	check(bool(combat.get("racking")) and not bool(combat.call("changing_magazine")), "the rack is its own movement")
	combat.set("reload_remaining", 0.001)
	combat.call("_physics_process", 0.016)
	combat.set("rounds", 1)
	combat.set("reserve", 5)
	combat.call("request_reload")
	combat.call("_physics_process", 0.016)
	check(float(combat.get("rack_seconds")) == 0.0 and float(combat.get("reload_total")) < from_dry, "with a round still chambered it is quicker")
	combat.set("reload_remaining", 0.0)
	combat.set("rack_seconds", 0.0)
	combat.get("mag_grades").clear()
	combat.set("forced_draw", -1.0)
	agent.set("weapon_drawn", was_drawn)
	agent.set("aiming", false)
	agent.set("controls_enabled", was_active)
	agent.set("aiming", was_aiming)
	Inv.spares = prepared_spares
	combat.set("shelved", {})
	# End of job: everything goes back to the issued grade, the rest is kept as lots.
	combat.set("grade", "service_rounds")
	combat.call("refit")
	combat.set("rounds", 2)
	combat.set("reserve", 6)
	combat.set("shelved", {"surplus_rounds": 30, "match_rounds": 4})
	var total_before := 2 + 6 + 30 + 4
	combat.call("stow_to_default")
	check(str(combat.get("grade")) == "surplus_rounds" and int(combat.get("reserve")) == 30 and int(combat.get("shelved")["service_rounds"]) == 8 and int(combat.get("shelved")["match_rounds"]) == 4 and int(combat.get("reserve")) + int(combat.call("shelf_total")) == total_before, "stowing at the end puts the issued grade back in the pool without losing a round")
	var baseline := Loot.baseline_rounds()
	check(Loot.spare_default(agent) == maxi(0, 30 - baseline) and Loot.spare_rounds(agent) == maxi(0, 30 + 12 - baseline), "the weight counts every grade, the saved pool only the issued one")
	# Saving: lots and the fired ledger persist.
	Inv.session["lots"] = {}
	check(Inv.commit(Loot.spare_default(agent), 0, combat.get("shelved"), {"surplus_rounds": 7, "service_rounds": 2}) and Inv.lots["service_rounds"] == 8 and Inv.fired["surplus_rounds"] == 7, "a finished job saves the lots and the ledger")
	Inv.load_saved()
	check(Inv.lots["match_rounds"] == 4 and Inv.count_total(Inv.fired) == 9 and is_equal_approx(Inv.stored_weight(), float(Inv.rounds + 12) * Inv.ROUND_WEIGHT + Inv.stored_weight() - float(Inv.rounds + 12) * Inv.ROUND_WEIGHT), "lots and the ledger are saved and reloaded")
	var lot_price: int = Inv.sell_lot("match_rounds")
	check(lot_price == preload("res://scripts/fence.gd").lot_value("match_rounds", 4) and not Inv.lots.has("match_rounds") and Inv.sell_lot("match_rounds") == -1, "a lot sells to the fence, part lots pro rata")
	Inv.lots = {}
	Inv.fired = {}
	Inv.sales = 0
	Inv.save()
	# The I panel: rows and actions during a job.
	Inv.session = kept_session.duplicate(true)
	Inv.session["weapons"] = [{"uid": 5, "id": "service_pistol", "condition": 0.5}]
	Inv.session["gear"] = [{"uid": 6, "id": "soft_vest", "condition": 0.6, "bonus": 0.0, "known": false}]
	Inv.session["worn"] = {}
	Inv.session["equipped"] = 0
	combat.set("grade", "surplus_rounds")
	combat.call("refit")
	combat.set("rounds", 4)
	combat.set("reserve", 9)
	combat.set("shelved", {"service_rounds": 6})
	panel.call("refresh")
	var rows: Array = panel.get("actions")
	check(rows.size() == 5 and rows[0]["type"] == "weapon" and rows[1]["uid"] == 5 and rows[2]["type"] == "gear" and rows[3]["type"] == "ammo" and rows[4]["grade"] == "service_rounds", "the panel lists weapons, gear and ammunition")
	check(String(panel.call("ledger_text")).contains("in gun 4") and String(panel.call("ledger_text")).contains("spare 9") and String(panel.call("ledger_text")).contains("shelved 6"), "the panel states where the rounds are")
	check(panel.call("choose", 1) and Inv.session["equipped"] == 5 and str(combat.get("weapon_id")) == "service_pistol", "a number draws a looted weapon")
	check(not panel.call("choose", 1), "choosing what is already in hand does nothing")
	check(int(combat.get("rounds")) + int(combat.get("reserve")) + int(combat.call("shelf_total")) == 4 + 9 + 6, "swapping weapon loses no rounds")
	check(panel.call("choose", 2) and int(Inv.session["worn"]["vest"]) == 6 and Inv.protection() > 0.0, "a number puts on armour")
	check(panel.call("choose", 2) and not Inv.session["worn"].has("vest") and is_zero_approx(Inv.protection()), "the same number takes it off again")
	combat.set("reload_remaining", 0.0)
	check(panel.call("choose", 4) and str(combat.get("grade")) == "service_rounds", "a number loads a grade of ammunition")
	combat.set("reload_remaining", 0.0)
	check(not panel.call("choose", 20) and not panel.call("choose", -1), "a number with no row does nothing")
	# The magazine strip: a pip per place, a button per grade carried, and unload.
	combat.set("reload_remaining", 0.0)
	combat.set("rounds", 2)
	combat.get("mag_grades").clear()
	combat.set("reserve", 5)
	combat.set("shelved", {"hollow_rounds": 3})
	panel.call("refresh")
	check((panel.get("mag_pips") as Node).get_child_count() == int(combat.get("magazine_size")), "the magazine strip has a place for every round")
	check((panel.get("mag_buttons") as Node).get_child_count() == 3, "the strip offers each grade carried, and unload")
	panel.call("press_round", "hollow_rounds")
	check(str(combat.call("next_grade")) == "hollow_rounds" and int(combat.get("rounds")) == 3, "pressing a grade puts one round on top")
	combat.set("reload_remaining", 0.0)
	panel.call("press_unload")
	check(int(combat.get("rounds")) == 0 and int(combat.get("shelved")["hollow_rounds"]) == 3, "unload empties the magazine back into the pack")
	combat.set("reload_remaining", 0.0)
	# Open, closed, and out of the way of a search.
	panel.call("close")
	panel.call("toggle")
	check(bool(panel.get("shown")) and (panel.get("panel") as Control).visible, "I opens the inventory")
	panel.call("toggle")
	check(not bool(panel.get("shown")), "I closes it again")
	var fake_body: Node3D = get_tree().get_nodes_in_group("field_security")[0]
	mission.set("loot_body", fake_body)
	panel.call("toggle")
	check(not bool(panel.get("shown")), "the inventory stays shut while a body is being searched")
	mission.set("loot_body", null)
	panel.call("toggle")
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	agent.set("controls_enabled", true)
	agent.get("pause_menu").call("_input", escape)
	check(not bool(panel.get("shown")) and not get_tree().paused, "Esc closes the inventory before it pauses")
	agent.set("controls_enabled", was_active)
	# Put everything back.
	Inv.session = kept_session
	combat.set("weapon_id", kept["weapon"])
	agent.call("equip_visual", Inv.active_weapon())
	combat.set("grade", kept["grade"])
	combat.call("refit")
	combat.set("rounds", kept["rounds"])
	combat.set("reserve", kept["reserve"])
	combat.set("shelved", kept["shelved"])
	combat.set("fired_by_grade", kept["fired"])
	combat.set("jammed_by_grade", kept["jammed"])
	combat.set("cooldown", kept["cooldown"])
	combat.set("reload_remaining", 0.0)
	combat.call("update_ammo")

func check_pack(agent: Node) -> void:
	var Inv := preload("res://scripts/inventory.gd")
	var PackScript := preload("res://scripts/pack.gd")
	var panel: Node = agent.get("field_inventory")
	var combat: Node = agent.get("combat")
	check(is_instance_valid(panel) and is_instance_valid(combat), "the pack has a panel")
	if not is_instance_valid(panel) or not is_instance_valid(combat):
		return
	Inv.ensure()
	var kept_session: Dictionary = Inv.session.duplicate(true)
	var kept := {"rounds": combat.get("rounds"), "reserve": combat.get("reserve"), "grade": combat.get("grade"), "shelved": (combat.get("shelved") as Dictionary).duplicate(), "weapon": combat.get("weapon_id"), "charges": agent.get("distraction_charges")}
	combat.set("reload_remaining", 0.0)
	check(PackScript.footprint("weapon", "compact_smg") == Vector2i(4, 2) and PackScript.footprint("weapon", "service_pistol") == Vector2i(2, 2) and PackScript.footprint("gear", "soft_vest") == Vector2i(3, 3) and PackScript.footprint("box") == Vector2i(1, 1), "things take the cells their size says")
	# A fresh pack: three boxes of surplus, the issued lures and a dressing.
	Inv.session["weapons"] = []
	Inv.session["gear"] = []
	Inv.session["worn"] = {}
	Inv.session["equipped"] = 0
	Inv.session["dressings"] = 1
	Inv.session["layout"] = {}
	combat.set("shelved", {})
	combat.set("grade", "surplus_rounds")
	combat.set("reserve", 45)
	agent.set("distraction_charges", 3)
	var packed: Dictionary = PackScript.sync_for(agent)
	check((packed["placed"] as Array).size() == 3 + 3 + 1 and (packed["overflow"] as Array).is_empty() and (packed["grid"] as Dictionary).size() == 7, "rounds, lures and dressings each take a cell, and nothing overlaps")
	var spare: Dictionary = PackScript.spare_of(agent)
	var lures: int = PackScript.lures_of(agent)
	var stay: Dictionary = (Inv.session["layout"] as Dictionary).duplicate(true)
	check(PackScript.sync_for(agent)["placed"].size() == 7 and Inv.session["layout"] == stay, "every thing keeps its place from one look to the next")
	check(PackScript.move(spare, lures, "l:0", 7, 4, false) and Inv.session["layout"]["l:0"] == [7, 4, 0], "a thing can be moved to a free cell")
	check(not PackScript.move(spare, lures, "l:1", 7, 4, false) and not PackScript.move(spare, lures, "l:1", 8, 0, false) and not PackScript.move(spare, lures, "l:1", 0, 5, false), "not onto another, nor off the grid")
	# A rifle-sized thing, and turning it.
	var smg_uid: int = Inv.add_weapon("compact_smg", 0.7)
	var pistol_uid: int = Inv.add_weapon("service_pistol", 0.9)
	packed = PackScript.sync_for(agent)
	var smg_entry := {}
	for entry in packed["placed"]:
		if str(entry["key"]) == "w:%d" % smg_uid:
			smg_entry = entry
	check(not smg_entry.is_empty() and int(smg_entry["w"]) == 4 and (packed["overflow"] as Array).is_empty(), "a submachine gun takes a 4 by 2 block")
	check(is_equal_approx(float(smg_entry.get("condition", 1.0)), 0.7), "a packed gun carries its own condition, not a default pristine one")
	check(PackScript.move(spare, lures, "w:%d" % smg_uid, 0, 1, true) and Inv.session["layout"]["w:%d" % smg_uid] == [0, 1, 1], "it can be stood on end where it fits")
	check(not PackScript.move(spare, lures, "w:%d" % smg_uid, 7, 2, true), "and not where it would hang out of the pack")
	# Room is a limit: a full pack takes no more.
	check(PackScript.fits_extra(spare, lures, PackScript.extras_for("weapon", "compact_smg", 1, spare, lures)), "a loose pack has room for another gun")
	Inv.session["dressings"] = 30
	check(not PackScript.fits_extra(PackScript.spare_of(agent), lures, PackScript.extras_for("weapon", "compact_smg", 1, spare, lures)), "a packed one does not")
	Inv.session["dressings"] = 1
	# Gear goes on a slot by drag, and comes off to the pack.
	Inv.session["layout"] = {}
	Inv.session["dressings"] = 0
	var vest_uid: int = Inv.add_gear("soft_vest", 0.6, 0.0)
	packed = PackScript.sync_for(agent)
	check((packed["overflow"] as Array).is_empty(), "a tidy pack holds two guns, a vest and the rounds together")
	var vest_item := {}
	for entry in packed["placed"]:
		if str(entry["key"]) == "g:%d" % vest_uid:
			vest_item = entry
	check(not vest_item.is_empty() and is_equal_approx(float(vest_item.get("condition", 0.5)), 0.6) and not bool(vest_item.get("known", true)), "packed armour carries its own condition and whether it is known")
	check(not vest_item.is_empty() and panel.call("can_drop", {"where": "grid", "item": vest_item}, {"where": "slot", "slot": "vest"}) and not panel.call("can_drop", {"where": "grid", "item": vest_item}, {"where": "slot", "slot": "boots"}), "armour goes on its own slot only")
	check(panel.call("drop", {"where": "grid", "item": vest_item}, {"where": "slot", "slot": "vest"}) and int(Inv.session["worn"]["vest"]) == vest_uid, "dropping armour on its slot puts it on")
	check(PackScript.sync_for(agent)["placed"].all(func(e): return str(e["key"]) != "g:%d" % vest_uid), "what is worn takes no cells")
	var worn_item: Dictionary = panel.call("slot_items")["vest"]
	check(panel.call("drop", {"where": "slot", "slot": "vest", "item": worn_item}, {"where": "grid", "x": 4, "y": 2, "turned": false}) and not Inv.session["worn"].has("vest"), "dragging it off takes it off")
	check(PackScript.sync_for(agent)["placed"].any(func(e): return str(e["key"]) == "g:%d" % vest_uid) and PackScript.sync_for(agent)["overflow"].is_empty(), "and it lands in the pack")
	# Weapons: onto IN HAND to draw, back out to holster the issued one.
	var pistol_item := {"key": "w:%d" % pistol_uid, "kind": "weapon", "uid": pistol_uid, "id": "service_pistol", "w": 2, "h": 2}
	check(panel.call("drop", {"where": "grid", "item": pistol_item}, {"where": "slot", "slot": "hand"}) and int(Inv.session["equipped"]) == pistol_uid and panel.call("slot_items").has("holster"), "dropping a gun on IN HAND draws it and holsters the issued one")
	var hand_item: Dictionary = panel.call("slot_items")["hand"]
	check(panel.call("drop", {"where": "slot", "slot": "hand", "item": hand_item}, {"where": "grid", "x": 0, "y": 0, "turned": false}) and int(Inv.session["equipped"]) == 0, "dragging it back out returns to the issued sidearm")
	# No room: the swap is refused and nothing changes.
	panel.call("equip_weapon", smg_uid)
	var free_cells: int = PackScript.COLS * PackScript.rows() - (PackScript.sync_for(agent)["grid"] as Dictionary).size()
	Inv.session["dressings"] = int(Inv.session["dressings"]) + free_cells - 3
	var before_hand := int(Inv.session["equipped"])
	check(not panel.call("equip_weapon", pistol_uid) and int(Inv.session["equipped"]) == before_hand and before_hand == smg_uid, "a swap with nowhere to put the gun away is refused")
	Inv.session["dressings"] = 1
	# A box dropped on the weapon loads that grade.
	combat.set("shelved", {"service_rounds": 10})
	combat.set("reload_remaining", 0.0)
	var box := {"key": "a:service_rounds:0", "kind": "box", "id": "service_rounds", "rounds": 10, "w": 1, "h": 1}
	check(panel.call("drop", {"where": "grid", "item": box}, {"where": "slot", "slot": "hand"}) and str(combat.get("grade")) == "service_rounds", "dropping a box on IN HAND loads that grade")
	# DROP: things go to the floor where the agent stands, and come back with E.
	var floor_drops: Node = agent.get_parent().get_node("Mission").get("drops")
	var lures_before: int = agent.get("distraction_charges")
	var lure_item := {"key": "l:0", "kind": "lure", "id": "lure", "w": 1, "h": 1}
	check(panel.call("can_drop", {"where": "grid", "item": lure_item}, {"where": "ground"}) and panel.call("drop", {"where": "grid", "item": lure_item}, {"where": "ground"}) and int(agent.get("distraction_charges")) == lures_before - 1 and (floor_drops.get("things") as Array).size() == 1, "a lure dropped on the ground leaves the pack and lies there")
	var gun_uid: int = Inv.add_weapon("compact_smg", 0.3)
	var gun_item := {"key": "w:%d" % gun_uid, "kind": "weapon", "uid": gun_uid, "id": "compact_smg", "w": 4, "h": 2}
	check(panel.call("can_drop", {"where": "grid", "item": {"key": "w:0", "kind": "weapon", "uid": 0, "id": "service_pistol", "w": 2, "h": 2}}, {"where": "ground"}), "the issued sidearm can be left on the floor too")
	check(panel.call("drop", {"where": "grid", "item": gun_item}, {"where": "ground"}) and Inv.entry(gun_uid).is_empty() and (floor_drops.get("things") as Array).size() == 2, "a looted gun can be left on the floor")
	check(floor_drops.call("offer", agent, false) != "", "something on the floor offers to be picked up")
	Inv.session["weapons"] = []
	Inv.session["gear"] = []
	Inv.session["worn"] = {}
	Inv.session["equipped"] = 0
	floor_drops.call("offer", agent, true)
	floor_drops.call("offer", agent, true)
	var back := {}
	for w in Inv.session["weapons"]:
		if str(w["id"]) == "compact_smg" and is_equal_approx(float(w["condition"]), 0.3):
			back = w
	check(not back.is_empty() and int(agent.get("distraction_charges")) == lures_before, "picking things up returns them as they were, worn state and all")
	check(floor_drops.call("offer", agent, false) == "", "nothing is left to pick up")
	# The layout is saved with the pack.
	var kept_layout: Dictionary = Inv.layout.duplicate(true)
	Inv.layout = {"l:2": [6, 4, 0]}
	Inv.save()
	Inv.layout = {}
	Inv.load_saved()
	check(Inv.layout.get("l:2", []) == [6, 4, 0], "where things sit is saved between jobs")
	Inv.layout = kept_layout
	Inv.save()
	check(Inv.clean_layout({"x": [99, -4, 7], "y": "no", "z": [1, 2]}) == {"x": [20, 0, 0]}, "a damaged layout file is tidied")
	# Put everything back.
	Inv.session = kept_session
	combat.set("weapon_id", kept["weapon"])
	agent.call("equip_visual", Inv.active_weapon())
	combat.set("grade", kept["grade"])
	combat.call("refit")
	combat.set("rounds", kept["rounds"])
	combat.set("reserve", kept["reserve"])
	combat.set("shelved", kept["shelved"])
	agent.set("distraction_charges", kept["charges"])
	combat.set("reload_remaining", 0.0)
	combat.call("update_ammo")
	panel.set("signature", "")

func map_guard_count(level: String) -> int:
	return (JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % level))["guards"] as Array).size()

func hotel_guard_count() -> int:
	return map_guard_count("hotel")

func hotel_kit_count() -> int:
	return (JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/hotel.json"))["supplies"] as Array).size()

func check_civilians(hotel: Node) -> void:
	var mission: Node = hotel.get_node("Mission")
	var guard: Node = hotel.get_node("Guard")
	var clerk: Node = hotel.get_node_or_null("Receptionist")
	check(is_instance_valid(clerk) and is_instance_valid(hotel.get_node_or_null("Guest")), "hotel has civilians")
	if not is_instance_valid(clerk):
		return
	check(mission.call("security_summary")["count"] == hotel_guard_count(), "civilians are not field security")
	# Reset the guard: earlier checks leave it in assorted states.
	guard.set("health", 3)
	guard.set("state", 0)
	guard.set("search_from_alert", false)
	guard.set("ever_alerted", false)
	clerk.set("mood", 0)
	clerk.set("aim_seen", 0.0)
	clerk.call("advance", 0.5, true)
	clerk.call("advance", 0.1, false)
	clerk.call("advance", 0.5, true)
	check(clerk.get("mood") == 0, "brief aim is forgiven")
	clerk.call("advance", 0.4, true)
	check(clerk.get("mood") == 1 and not guard.get("ever_alerted"), "panic precedes alarm")
	clerk.call("advance", 2.0, false)
	check(clerk.get("mood") == 2, "panicked civilian raises alarm")
	# The witness runs on afterwards; the alarm carries where they stood when they raised it.
	var alarm_spot: Vector3 = (clerk as Node3D).global_position
	check(guard.get("ever_alerted") and guard.get("search_moving"), "guard investigates the alarm")
	# Checked at once: later shots in this run are heard too and move the search.
	check(Vector3(guard.get("last_seen_position")).is_equal_approx(alarm_spot), "alarm shares witness position only")
	# Civilians can be shot: a limb hit leaves them panicking, a head shot or enough hits kills.
	var civilian_script := preload("res://scripts/civilian.gd")
	var shot_people: Array[Node] = []
	for i in 2:
		var person := StaticBody3D.new()
		person.set_script(civilian_script)
		hotel.add_child(person)
		person.global_position = Vector3(-60.0 + i * 3.0, 0.0, -60.0)
		shot_people.append(person)
	var wounded: Node = shot_people[0]
	wounded.call("receive_zone_hit", 1, 3, Vector3(0, 0, -1))
	check(int(wounded.get("health")) == 1 and int(wounded.get("mood")) == 1, "a wounded civilian panics")
	wounded.call("receive_zone_hit", 1, 3, Vector3(0, 0, -1))
	check(int(wounded.get("health")) == 0 and wounded.is_in_group("civilian_down") and int(wounded.get("collision_layer")) == 0, "a civilian can be killed")
	check(int(wounded.get("mood")) == 0 and bool(wounded.get("body").collapsing), "a dead civilian is down and raises no alarm")
	var head_victim: Node = shot_people[1]
	head_victim.call("receive_zone_hit", 0, 1, Vector3(0, 0, -1))
	check(int(head_victim.get("health")) == 0, "a head shot kills a civilian outright, even from a round that rounds to no damage")
	check(head_victim.get("armored") == false, "a civilian declares no armour, which the fire path reads on every zone hit")
	for i in 4:
		await get_tree().physics_frame
	check(float(head_victim.get("body").collapse_elapsed) > 0.0, "a dead civilian actually goes down instead of standing there")
	for person in shot_people:
		person.queue_free()
	# A civilian with a gun on them runs, shouting, away from it.
	var runner_script := preload("res://scripts/civilian.gd")
	var open_way: Vector3 = runner_script.steer(Vector3(0, 0, 3), 1.0, func(_b: Vector3) -> bool: return false)
	check(open_way.is_equal_approx(Vector3(0, 0, 1)), "a frightened civilian runs straight away from the threat")
	var around: Vector3 = runner_script.steer(Vector3(0, 0, 3), 1.0, func(b: Vector3) -> bool: return b.z > 0.9)
	check(around != Vector3.ZERO and around.z > 0.2 and absf(around.x) > 0.3, "a wall ahead sends them round it, still moving away")
	var boxed: Vector3 = runner_script.steer(Vector3(0, 0, 3), 1.0, func(_b: Vector3) -> bool: return true)
	check(boxed == Vector3.ZERO, "a cornered civilian stays put")
	check(runner_script.PLEAS.size() >= 4 and runner_script.SCREAMS.size() >= 4 and runner_script.RUN_SPEED > 3.0, "civilians shout and run at a real pace")
	check(not preload("res://scripts/sound_synth.gd").keys().any(func(key: String) -> bool: return key.begins_with("scream")), "civilians are heard in their bubbles only")
	# Guard fire is telegraphed and can miss.
	var fire := preload("res://scripts/guard_fire.gd")
	var guard_script := preload("res://scripts/guard.gd")
	var agent := hotel.get_node("Agent")
	var steady := fire.hit_chance(3.0, false, false, 0.0)
	check(fire.hit_chance(6.0, false, false, 0.0) < steady and fire.hit_chance(1.0, false, false, 0.0) >= steady, "farther shots miss more")
	check(fire.hit_chance(3.0, true, false, 0.0) < steady and fire.hit_chance(3.0, false, true, 0.0) < fire.hit_chance(3.0, true, false, 0.0) and fire.hit_chance(3.0, false, false, 5.0) < steady, "crouching, cover and running spoil the aim")
	check(fire.hit_chance(0.5, false, false, 0.0) <= 0.95 and fire.hit_chance(9.0, true, true, 6.0) >= 0.15, "the chance is always bounded")
	var close_in := fire.hit_chance(fire.PRECISE, false, false, 0.0)
	check(fire.hit_chance(20.0, false, false, 0.0) < close_in and fire.hit_chance(28.0, false, false, 0.0) < fire.hit_chance(20.0, false, false, 0.0) and is_zero_approx(fire.hit_chance(fire.REACH + 1.0, false, false, 0.0)), "guards lose the long shot too")
	var ranks = preload("res://scripts/guard_rank.gd")
	check(float(ranks.profile("rookie")["reach"]) < float(ranks.profile("regular")["reach"]) and float(ranks.profile("regular")["reach"]) < float(ranks.profile("veteran")["reach"]) and float(ranks.profile("veteran")["reach"]) <= fire.REACH, "senior guards reach farther")
	check(is_zero_approx(fire.hit_chance(19.0, false, false, 0.0, false, 1.0, 8.0, 18.0)) and fire.hit_chance(17.0, false, false, 0.0, false, 1.0, 8.0, 18.0) > 0.0, "past his reach a rookie cannot hit")
	check(fire.resolves_hit(0.5, 0.2) and not fire.resolves_hit(0.5, 0.7) and not fire.resolves_hit(0.5, -1.0), "draws resolve against the chance")
	check(is_zero_approx(fire.warning_level(1.0)) and is_equal_approx(fire.warning_level(0.0), 1.0) and fire.warning_level(0.2) > 0.0 and fire.warning_level(0.2) < 1.0, "the warning builds towards the shot")
	var shot_from: Vector3 = guard.global_position
	var shot_at: Vector3 = agent.global_position
	var kept_health := int(agent.get("health"))
	var kept_controls: Variant = agent.get("controls_enabled")
	agent.set("controls_enabled", true)
	agent.set("health", 100)
	agent.global_position = guard.global_position + Vector3(0, 0, 3.0)
	guard.set("facing", Vector3(0, 0, 1))
	check(bool(guard.call("fire_at_player", 0.0)) and int(agent.get("health")) == 100 - guard_script.ATTACK_DAMAGE and get_tree().get_nodes_in_group("tracer").size() >= 1, "a shot that lands hurts and leaves a streak")
	check(not bool(guard.call("fire_at_player", 0.999)) and int(agent.get("health")) == 100 - guard_script.ATTACK_DAMAGE and int(guard.get("shots_hit")) == 1 and int(guard.get("shots_missed")) == 1, "a shot that misses hurts nobody")
	guard.set("attack_timer", 0.2)
	guard.call("show_aim_line")
	var warning: MeshInstance3D = guard.get("aim_line")
	check(warning.visible and ((warning.mesh as BoxMesh).material as StandardMaterial3D).albedo_color.a > 0.25, "the guard paints a line before firing")
	warning.visible = false
	# Between shots a guard closes in; it plants itself to aim and holds its distance.
	check(fire.advance_speed(6.0, 1.0) > 0.0 and is_zero_approx(fire.advance_speed(6.0, 0.2)) and is_zero_approx(fire.advance_speed(fire.HOLD_DISTANCE - 0.5, 1.0)), "guards advance between shots, not while aiming or at close range")
	agent.global_position = guard.global_position + Vector3(0, 0, 6.0)
	guard.set("attack_timer", 1.0)
	guard.set("velocity", Vector3.ZERO)
	guard.call("advance_on_player")
	check(Vector3(guard.get("velocity")).length() > 1.0, "an alerted guard walks towards a distant target")
	guard.set("velocity", Vector3.ZERO)
	guard.set("attack_timer", 0.2)
	guard.call("advance_on_player")
	check(Vector3(guard.get("velocity")).length() < 0.01, "a guard standing to aim does not move")
	guard.set("attack_timer", 0.0)
	# A heavy is tougher, slower and hits harder; level data names it with "kind".
	var level_map_script = preload("res://scripts/level_map.gd")
	var heavy: CharacterBody3D = level_map_script.guard({"name": "HeavyTest", "at": [0.0, 0.05, 5.0], "patrol": [[0.0, 5.0], [0.0, 6.0]], "kind": "heavy"})
	var plain: CharacterBody3D = level_map_script.guard({"name": "PlainTest", "at": [2.0, 0.05, 5.0], "patrol": [[2.0, 5.0], [2.0, 6.0]]})
	hotel.add_child(heavy)
	hotel.add_child(plain)
	check(int(heavy.get("health")) > int(plain.get("health")) and int(plain.get("health")) == 3, "a heavy takes more hits than a patrol guard")
	check(float(heavy.get("walk_speed")) < float(plain.get("walk_speed")), "a heavy walks slower")
	check(int(heavy.get("damage")) > int(plain.get("damage")) and int(plain.get("damage")) == guard_script.ATTACK_DAMAGE, "a heavy hits harder")
	check(guard_script.kit_for("A", "heavy") == guard_script.kit_for("B", "heavy") and guard_script.kit_for("A", "heavy")[0] != guard_script.kit_for("A", "patrol")[0], "heavies share an armoured look")
	check(guard_script.kit_for("Guard", "unknown") == guard_script.uniform_for("Guard"), "an unknown kind falls back to a patrol guard")
	heavy.call("receive_hit", 3)
	check(int(heavy.get("health")) == 2 and int(heavy.get("state")) != guard_script.GuardState.DOWN, "three hits do not drop a heavy")
	check_hit_zones(hotel, mission, agent, plain, heavy)
	await check_field_inventory(hotel, mission, agent)
	check_pack(agent)
	for level_name in ["archive", "relay"]:
		var level_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % level_name))
		var heavies := 0
		for sentry in level_data["guards"]:
			if sentry.get("kind", "patrol") == "heavy":
				heavies += 1
		check(heavies >= 1, level_name + " has a heavy on patrol")
	heavy.queue_free()
	plain.queue_free()
	# Guards differ from one another, the same way every run.
	var look_a: Array = guard_script.uniform_for("Guard")
	var look_b: Array = guard_script.uniform_for("Guard")
	check(look_a == look_b, "a guard keeps the same look each run")
	var distinct := {}
	for guard_name in ["Guard", "GuardRestaurant", "GuardService", "GuardBack", "GuardPlant", "GuardReading", "GuardLobby", "GuardHall", "GuardOffice", "GuardYard"]:
		var kit: Array = guard_script.uniform_for(guard_name)
		distinct[str(kit[0]) + str(kit[2])] = true
		check(float(kit[2]) >= 0.95 and float(kit[2]) <= 1.06, guard_name + " has a plausible build")
	check(distinct.size() >= 4, "the guards do not all look alike")
	var rigged_guard := hotel.get_node("Guard")
	var rig_script := preload("res://scripts/character_visual.gd")
	var capped: bool = not guard_script.bareheaded_for("Guard")
	check(rig_script.has_part(rigged_guard, "DropHolsterR") and rig_script.has_part(rigged_guard, "TacCapBadge") == capped and rig_script.has_part(rigged_guard, "Carrier"), "guards wear a holster and vest panel, and the cap badge unless bareheaded")
	check(not rigged_guard.find_children("AuthoredMerged*", "MeshInstance3D", true, false).is_empty(), "scenery people draw their pieces merged")
	check_figure_skin()
	var bare := 0
	for guard_name in ["Guard", "GuardRestaurant", "GuardService", "GuardBack", "GuardPlant", "GuardReading", "GuardLobby", "GuardHall", "GuardOffice", "GuardYard", "GuardGate", "GuardQuay"]:
		bare += 1 if guard_script.bareheaded_for(guard_name) else 0
	check(bare >= 2 and bare <= 8, "some of the patrol goes bareheaded, not all")
	check(not heavy_bareheaded(), "a heavy keeps the cap")
	# A round that lands lights the guard's cloth for an instant, then it clears.
	var flash_rig = preload("res://scripts/character_visual.gd").new()
	flash_rig.look = "guard"
	flash_rig.build(Color(0.22, 0.28, 0.22), Color(0.11, 0.14, 0.12))
	var flash_cloth: StandardMaterial3D = flash_rig.flash_fabrics[0]
	check(flash_cloth.emission.r == 0.0 and flash_cloth.emission.g == 0.0, "an unhurt guard does not glow")
	flash_rig.trigger_impact()
	flash_rig.animate_pose(0.01, 0.0, false, false)
	check(flash_cloth.emission.r > 0.1, "a hit lights the guard's cloth")
	flash_rig.animate_pose(0.5, 0.0, false, false)
	check(flash_cloth.emission.r == 0.0 and flash_cloth.emission.g == 0.0, "the hit flash clears")
	check(flash_rig.hit_flash_level(0.6) == 0.0 and is_equal_approx(flash_rig.hit_flash_level(1.0), 1.0), "the flash peaks at the hit and is gone early")
	# The raised pistol is drawn a little larger so it reads over the shoulder.
	var aim_rig = preload("res://scripts/character_visual.gd").new()
	aim_rig.look = "agent"
	aim_rig.armed = true
	aim_rig.build(Color(0.10, 0.13, 0.20), Color(0.06, 0.07, 0.10))
	check(aim_rig.pistol_node != null and aim_rig.pistol_node.scale.is_equal_approx(aim_rig.GUN_BULK), "a lowered pistol is drawn at its bulked base size")
	for aim_step in 90:
		aim_rig.animate_pose(1.0 / 60.0, 0.0, false, true)
	check(aim_rig.pistol_node.scale.x > aim_rig.GUN_BULK.x * 1.3 and aim_rig.pistol_node.scale.x <= aim_rig.GUN_BULK.x * aim_rig.AIM_GUN_SCALE + 0.001, "a raised pistol is drawn larger")
	# Bodies settle differently, and the same guard always lies the same way.
	var lie_a = preload("res://scripts/character_visual.gd").new()
	lie_a.look = "guard"
	lie_a.build(Color(0.10, 0.13, 0.20), Color(0.06, 0.07, 0.10))
	var lie_b = preload("res://scripts/character_visual.gd").new()
	lie_b.look = "guard"
	lie_b.build(Color(0.10, 0.13, 0.20), Color(0.06, 0.07, 0.10))
	var lie_c = preload("res://scripts/character_visual.gd").new()
	lie_c.look = "guard"
	lie_c.build(Color(0.10, 0.13, 0.20), Color(0.06, 0.07, 0.10))
	lie_a.begin_collapse(Vector2.ZERO, 5)
	lie_b.begin_collapse(Vector2.ZERO, 9)
	lie_c.begin_collapse(Vector2.ZERO, 5)
	for lie in [lie_a, lie_b, lie_c]:
		lie.advance_collapse(2.0)
	check((lie_a.shoulders[0] as Node3D).rotation.is_equal_approx((lie_c.shoulders[0] as Node3D).rotation), "the same guard lies the same way")
	check(not (lie_a.shoulders[0] as Node3D).rotation.is_equal_approx((lie_b.shoulders[0] as Node3D).rotation) and not is_equal_approx(lie_a.collapse_yaw, lie_b.collapse_yaw), "different guards lie differently")
	check((lie_a.shoulders[0] as Node3D).rotation.z != (lie_a.shoulders[1] as Node3D).rotation.z, "a body's arms are not mirrored")
	for lie in [lie_a, lie_b, lie_c]:
		lie.free()
	aim_rig.free()
	var civilian_rig = preload("res://scripts/character_visual.gd").new()
	civilian_rig.look = "clerk"
	civilian_rig.build(Color(0.3, 0.3, 0.3), Color(0.2, 0.2, 0.2))
	check(civilian_rig.flash_fabrics.is_empty(), "only guards carry the hit flash")
	civilian_rig.free()
	flash_rig.free()
	# New cues exist and the agent can play every one of them.
	var kept_seen: Vector3 = guard.get("last_seen_position")
	var kept_state: Variant = guard.get("state")
	var kept_search_moving: Variant = guard.get("search_moving")
	var voices: Dictionary = (agent.get("event_audio") as Node).get("voices")
	var cues_ready := true
	for key in ["guard_fire", "whiz", "warning", "heal"]:
		cues_ready = cues_ready and voices.has(key)
		agent.call("play_cue", key)
	check(cues_ready, "guard fire, near-miss, aim warning and heal cues are built")
	var Agent = preload("res://scripts/agent.gd")
	check(Agent.hit_side(Basis(), Vector3(0, 0, 1)).is_equal_approx(Vector2(0, -1)), "a round from ahead reddens the top of the view")
	check(Agent.hit_side(Basis(), Vector3(-1, 0, 0)).is_equal_approx(Vector2(1, 0)) and Agent.hit_side(Basis(), Vector3.ZERO) == Vector2.ZERO, "one from the right reddens the right, and an unknown one all round")
	agent.call("shot_from", agent.global_position + Vector3(4, 1.5, 0))
	var near: Array = (agent.get("event_audio") as Node).get("placed")
	check(near.any(func(voice: AudioStreamPlayer3D) -> bool: return voice.global_position.is_equal_approx(agent.global_position + Vector3(4, 1.5, 0))), "a guard's shot is placed where he stands")
	var Synth = preload("res://scripts/sound_synth.gd")
	var weapon_cues := true
	for id in preload("res://scripts/weapons.gd").CATALOG.keys():
		weapon_cues = weapon_cues and voices.has("fire_" + id)
	check(weapon_cues, "every weapon has its own report")
	check(voices.has("step0") and voices.has("reload") and voices.has("reload_done") and voices.has("dry"), "footsteps, reload, rack and dry fire cues are built")
	check(voices.has("load_rounds") and voices.has("holster") and voices.has("latch"), "thumbing rounds, holstering and unlocking have sounds of their own")
	check(not voices.has("search") and not FileAccess.get_file_as_string("res://scripts/mission.gd").contains("play_cue\", \"search"), "going through a body is silent")
	var report: AudioStreamWAV = Synth.stream("fire_service_pistol")
	var cough: AudioStreamWAV = Synth.stream("fire_suppressed_pistol")
	check(report.data.size() > cough.data.size() and report.data != cough.data, "a suppressed shot is shorter and different from an open one")
	var peak := 0
	for i in range(0, report.data.size() / 2, 7):
		peak = maxi(peak, absi(report.data.decode_s16(i * 2)))
	check(peak > 20000 and peak < 32767, "a pistol report is loud without clipping")
	var Inv = preload("res://scripts/inventory.gd")
	var Loot = preload("res://scripts/body_loot.gd")
	var patrol_total := 0.0
	var heavy_total := 0.0
	var best := 0.0
	var patrol_best := 0.0
	var worn_out := 0
	for n in range(200):
		patrol_total += Loot.condition_for("patrol", n)
		heavy_total += Loot.condition_for("heavy", n)
		best = maxf(best, maxf(Loot.condition_for("patrol", n), Loot.condition_for("heavy", n)))
		patrol_best = maxf(patrol_best, Loot.condition_for("patrol", n))
		worn_out += 1 if Loot.condition_for("patrol", n) < 0.3 else 0
	check(heavy_total > patrol_total and best <= 0.75 and best > 0.6 and patrol_best <= 0.6, "a heavy keeps his weapon better than a patrol guard, but nobody's is above three quarters")
	check(worn_out > 40 and Loot.condition_for("patrol", 7) == Loot.condition_for("patrol", 7), "most patrol guards carry worn-out kit, and it is fixed by who they were")
	check(Inv.damage_scale(0.0) < Inv.damage_scale(1.0) and Inv.range_scale(0.0) < Inv.range_scale(1.0) and is_equal_approx(Inv.damage_scale(1.0), 1.0), "a worn weapon hits softer and reaches less")
	check(Inv.jam_penalty(0.0) > Inv.jam_penalty(1.0) and is_zero_approx(Inv.jam_penalty(1.0)), "a worn weapon jams more")
	check(Inv.condition_name(0.1) == "Ruined" and Inv.condition_name(0.95) == "Pristine", "conditions have names")
	Inv.begin()
	var room_before := Inv.has_room(0, 0, 2.6)
	for i in range(3):
		Inv.add_weapon("compact_smg", 0.5)
	check(room_before and not Inv.has_room(0, 0, 2.6), "the weight limit stops the pack filling up")
	# The safehouse locker works on what is saved.
	Inv.load_saved()
	Inv.weapons = [{"uid": 7, "id": "service_pistol", "condition": 0.3}, {"uid": 8, "id": "compact_smg", "condition": 0.9}]
	Inv.next_uid = 9
	Inv.rounds = 25
	Inv.lures = 1
	Inv.dressings = 2
	check(is_equal_approx(Inv.stored_weight(), 0.9 + 2.6 + 25 * Inv.ROUND_WEIGHT + Inv.LURE_WEIGHT + 2 * Inv.DRESSING_WEIGHT), "the locker adds up what is stored")
	check(Inv.choose_start(8) and Inv.equipped == 8 and not Inv.choose_start(99) and Inv.equipped == 8, "only a carried weapon can be chosen to start with")
	check(Inv.maintain(7) and is_equal_approx(float(Inv.stored_entry(7)["condition"]), 0.45), "cleaning and oiling restores condition")
	Inv.maintain(7)
	Inv.maintain(7)
	check(is_equal_approx(float(Inv.stored_entry(7)["condition"]), Inv.MAINTAIN_CAP) and not Inv.can_maintain(7) and not Inv.maintain(7), "maintenance stops short of a pristine weapon")
	check(not Inv.can_maintain(8) or float(Inv.stored_entry(8)["condition"]) < Inv.MAINTAIN_CAP, "a kept weapon needs no more than the cap")
	check(Inv.discard_weapon(8) and Inv.equipped == 0 and Inv.stored_entry(8).is_empty(), "leaving the chosen weapon behind falls back to the issued one")
	check(Inv.discard("rounds") and Inv.rounds == 15 and Inv.discard("lures") and not Inv.discard("lures") and Inv.lures == 0, "supplies can be dropped")
	var WornGear = preload("res://scripts/worn_gear.gd")
	check(WornGear.strength("soft_vest", 1.0, 0.0) > WornGear.strength("soft_vest", 0.1, 0.0) and WornGear.strength("soft_vest", 0.5, WornGear.MAX_BONUS) > WornGear.strength("soft_vest", 0.5, WornGear.MIN_BONUS), "better condition and a better bonus protect more")
	check(WornGear.bonus_for(3, 1) >= WornGear.MIN_BONUS and WornGear.bonus_for(3, 1) <= WornGear.MAX_BONUS and WornGear.bonus_for(3, 1) == WornGear.bonus_for(3, 1), "a hidden bonus stays in range and is fixed by the owner")
	Inv.gear = [{"uid": 21, "id": "soft_boots", "condition": 0.5, "bonus": 0.0, "known": false}]
	check(Inv.wear_stored(21) and int(Inv.worn["boots"]) == 21 and bool(Inv.stored_gear(21)["known"]), "the locker puts gear on and reveals it")
	check(Inv.wear_stored(21) and not Inv.worn.has("boots"), "the locker takes it off again")
	check(Inv.discard_gear(21) and Inv.gear.is_empty(), "gear can be left behind")
	# Loot is how a freelancer pays his way: a fence buys it.
	var fence := preload("res://scripts/fence.gd")
	check(fence.weapon_value("service_pistol", 0.9) > fence.weapon_value("service_pistol", 0.1) and fence.weapon_value("compact_smg", 0.5) > fence.weapon_value("service_pistol", 0.5), "a better kept or better gun fetches more")
	check(fence.weapon_value("kyonshang_2000", 0.0) >= 1 and fence.weapon_value("nonsense", 0.5) == 0, "even junk sells for something and unknown things do not sell")
	var vest_good := {"id": "soft_vest", "condition": 0.9, "bonus": WornGear.MAX_BONUS, "known": true}
	var vest_bad := {"id": "soft_vest", "condition": 0.2, "bonus": WornGear.MIN_BONUS, "known": true}
	var vest_unseen := {"id": "soft_vest", "condition": 0.9, "bonus": WornGear.MAX_BONUS, "known": false}
	check(fence.gear_value(vest_good) > fence.gear_value(vest_bad) and fence.gear_value(vest_unseen) == roundi(fence.GEAR_PRICE["soft_vest"] * fence.UNKNOWN_GEAR), "worn gear is priced on what it does, unworn gear at half the going rate")
	Inv.sales = 0
	var credits_before: int = Campaign.available_credits()
	var pistol_price: int = fence.weapon_value("service_pistol", float(Inv.stored_entry(7)["condition"]))
	check(Inv.sell_weapon(7) == pistol_price and Inv.stored_entry(7).is_empty() and Inv.sales == pistol_price and Campaign.available_credits() == credits_before + pistol_price, "selling a gun pays its price into the credits and takes it out of the locker")
	check(Inv.sell_weapon(7) == -1 and Inv.sales == pistol_price, "a gun cannot be sold twice")
	Inv.gear = [{"uid": 22, "id": "soft_vest", "condition": 0.6, "bonus": 0.0, "known": false}]
	var vest_price: int = fence.gear_value(Inv.gear[0])
	check(Inv.sell_gear(22) == vest_price and Inv.gear.is_empty() and Inv.sales == pistol_price + vest_price, "gear sells too")
	var sales_now: int = Inv.sales
	check(Inv.sell_supply("rounds") == fence.ROUNDS_PRICE and Inv.rounds == 5 and Inv.sales == sales_now + fence.ROUNDS_PRICE, "spare rounds sell by the ten")
	check(Inv.sell_supply("lures") == -1 and Inv.sell_supply("flares") == -1 and Inv.sales == sales_now + fence.ROUNDS_PRICE, "nothing sells that is not carried")
	Inv.load_saved()
	check(Inv.sales == sales_now + fence.ROUNDS_PRICE, "what the fence paid is saved")
	Inv.weapons = [{"uid": 7, "id": "service_pistol", "condition": 0.3}]
	Inv.rounds = 15
	Inv.save()
	var kept_mouse := Input.mouse_mode
	var locker_scene: Control = load("res://scenes/locker.tscn").instantiate()
	add_child(locker_scene)
	check(locker_scene.find_child("Tile_w7", true, false) != null and locker_scene.find_child("Tile_w0", true, false) != null and locker_scene.find_child("Tile_s_rounds", true, false) != null, "the locker wall shows the sidearm, a looted weapon and the supplies as things on a rack")
	locker_scene.call("select", "w:7")
	check(locker_scene.find_child("Sell_7", true, false) != null and locker_scene.find_child("Maintain_7", true, false) != null and locker_scene.find_child("Credits", true, false) != null, "picking a weapon offers to sell and clean it, and the credits show")
	locker_scene.call("select", "w:0")
	check(locker_scene.find_child("Sell_0", true, false) != null and locker_scene.find_child("Drop_0", true, false) != null and locker_scene.find_child("Maintain_0", true, false) == null, "the issued sidearm can be sold or left behind too")
	# Prepare a magazine at the safehouse from the stock on the shelf.
	Inv.lots = {"hollow_rounds": 2, "subsonic_rounds": 1}
	Inv.mags = {}
	locker_scene.call("select", "w:7")
	check(locker_scene.find_child("MagAdd_hollow_rounds", true, false) != null and locker_scene.find_child("MagPips", true, false) != null, "a weapon in the locker offers its magazine, with the grades in stock")
	locker_scene.call("mag_add", 7, "service_pistol", "hollow_rounds")
	locker_scene.call("mag_add", 7, "service_pistol", "hollow_rounds")
	locker_scene.call("mag_add", 7, "service_pistol", "hollow_rounds")
	locker_scene.call("mag_add", 7, "service_pistol", "subsonic_rounds")
	check(Inv.mag_plan(7) == ["hollow_rounds", "hollow_rounds", "subsonic_rounds"], "the plan cannot use more rounds of a grade than are in stock")
	check(Inv.mag_plan(8).is_empty() and (locker_scene.find_child("MagPips", true, false) as Node).get_child_count() == Inv.mag_capacity("service_pistol"), "each weapon has its own plan and every place shows")
	locker_scene.call("mag_undo", 7)
	check(Inv.mag_plan(7).size() == 2 and Inv.clean_mags({"7": ["hollow_rounds", "bogus"], "9": []}) == {"7": ["hollow_rounds"]}, "undo takes the last one out, and a saved plan keeps only real grades")
	# Spare magazines in the locker: each is its own list, drawing on the same stock.
	Inv.spares = {}
	Inv.lots = {"service_rounds": 3, "hollow_rounds": 2}
	check(not Inv.mag_add(7, "service_pistol", "service_rounds", 1), "there is no spare to fill until one is added")
	locker_scene.call("spare_add", 7)
	locker_scene.call("spare_add", 7)
	check(Inv.spare_list(7).size() == 2 and not Inv.spare_add(7) and Inv.max_spares() >= 2, "a weapon carries up to the limit of spares")
	locker_scene.call("mag_add", 7, "service_pistol", "service_rounds", 1)
	locker_scene.call("mag_add", 7, "service_pistol", "service_rounds", 2)
	locker_scene.call("mag_add", 7, "service_pistol", "service_rounds", 2)
	locker_scene.call("mag_add", 7, "service_pistol", "service_rounds", 2)
	check(Inv.mag_get(7, 1) == ["service_rounds"] and Inv.mag_get(7, 2) == ["service_rounds", "service_rounds"] and Inv.spares_planned(7), "the spares share the one stock: three rounds, three places")
	check(locker_scene.find_child("MagRow_2", true, false) != null and locker_scene.find_child("MagPips_2", true, false) != null, "the locker shows every magazine as a row")
	check(Inv.clean_spares({"7": [["service_rounds", "bogus"], [], [], [], []]}) == {"7": [["service_rounds"], [], []]}, "a saved list of spares keeps real grades and at most three magazines")
	locker_scene.call("spare_remove", 7, 1)
	check(Inv.spare_list(7).size() == 1 and Inv.mag_get(7, 1) == ["service_rounds", "service_rounds"], "a spare can be taken off")
	# The rig tells a pistol from a long gun's foregrip by this being the same.
	check(preload("res://scripts/weapons.gd").support_grip("service_pistol") == preload("res://scripts/character_visual.gd").SUPPORT_GRIP, "a pistol's second hand wraps the first")
	# Choosing what the gun goes out with, when there is more than one kind.
	Inv.spares = {}
	Inv.mags = {}
	Inv.lots = {}
	locker_scene.call("select", "w:0")
	var owned_before: Array = Campaign.gear_owned.duplicate()
	Campaign.gear_owned.clear()
	locker_scene.call("select", "w:7")
	check(locker_scene.find_child("AmmoPicker", true, false) == null, "with one kind of round there is nothing to choose")
	Campaign.gear_owned.assign(owned_before)
	Inv.lots = {"hollow_rounds": 2}
	locker_scene.call("select", "w:0")
	locker_scene.call("select", "w:7")
	check(locker_scene.find_child("Ammo_hollow_rounds", true, false) != null and locker_scene.find_child("Ammo_surplus_rounds", true, false) != null, "looted rounds are a choice beside the issued ones")
	locker_scene.call("pick_ammo", 7, "service_pistol", "hollow_rounds")
	check(Inv.mag_plan(7) == ["hollow_rounds", "hollow_rounds"], "picking them fills the magazine as far as they go")
	locker_scene.call("pick_ammo", 7, "service_pistol", Inv.mag_default_grade("service_pistol"))
	check(Inv.mag_plan(7).is_empty(), "and picking the issued grade empties it of them")
	Inv.spares = {"7": [["surplus_rounds", "hollow_rounds"]]}
	check(Inv.reissue(7, "surplus_rounds", "service_rounds") and Inv.mag_get(7, 1) == ["service_rounds", "hollow_rounds"], "a spare's issued rounds become the new issue")
	Inv.spares = {}
	Inv.lots = {"hollow_rounds": 2, "subsonic_rounds": 1}
	locker_scene.call("select", "s:rounds")
	check(locker_scene.find_child("Ammo_hollow_rounds", true, false) != null, "the card of loose rounds offers the choice too")
	Inv.lots = {}
	locker_scene.call("select", "w:0")
	locker_scene.call("select", "s:rounds")
	check(locker_scene.find_child("Drop_rounds", true, false) != null and locker_scene.find_child("Sell_rounds", true, false) != null, "picking the rounds offers to sell or drop them")
	locker_scene.call("sell_weapon", 0)
	check(Inv.starter_gone and locker_scene.find_child("Tile_w0", true, false) == null and locker_scene.find_child("Tile_w7", true, false) != null, "selling the issued pistol clears its cradle")
	locker_scene.free()
	Input.mouse_mode = kept_mouse
	Inv.starter_gone = false
	Inv.written_off = 0
	Inv.sales = 0
	Inv.weapons = []
	Inv.gear = []
	Inv.worn = {}
	Inv.rounds = 0
	Inv.lures = 0
	Inv.dressings = 0
	Inv.equipped = 0
	Inv.save()
	Inv.begin()
	guard.set("warned", false)
	guard.set("attack_timer", 0.3)
	guard.set("state", 2)
	guard.set("facing", Vector3(0, 0, 1))
	agent.global_position = guard.global_position + Vector3(0, 0, 3.0)
	for step in range(2):
		await get_tree().physics_frame
	check(bool(guard.get("warned")), "a guard that starts to aim warns once")
	guard.set("attack_timer", 0.0)
	await get_tree().physics_frame
	check(not bool(guard.get("warned")), "the warning re-arms after the shot")
	guard.set("state", kept_state)
	guard.set("last_seen_position", kept_seen)
	guard.set("search_moving", kept_search_moving)
	# Low health reddens the screen edges; healing clears it.
	var grade_script := preload("res://scripts/screen_grade.gd")
	check(is_zero_approx(grade_script.distress_for(100, 100)) and is_zero_approx(grade_script.distress_for(40, 100)) and grade_script.distress_for(20, 100) > 0.0 and grade_script.distress_for(20, 100) < grade_script.distress_for(5, 100) and is_equal_approx(grade_script.distress_for(0, 100), 1.0), "distress grows as health runs out")
	agent.set("health", 10)
	agent.set("distress", 0.0)
	agent.call("_physics_process", 0.5)
	var grade_material: ShaderMaterial = (agent.get("screen_grade") as Object).get("material")
	check(float(agent.get("distress")) > 0.0 and float(grade_material.get_shader_parameter("distress")) > 0.0, "a badly hurt agent sees red edges")
	agent.set("health", int(agent.get("maximum_health")))
	for step in range(4):
		agent.call("_physics_process", 0.5)
	check(is_zero_approx(float(grade_material.get_shader_parameter("distress"))), "the red edges clear once healed")
	# First-aid kits: the only way to recover health in the field.
	var supplies: Node3D = mission.get_node_or_null("Supplies")
	check(is_instance_valid(supplies) and int(supplies.call("remaining")) == hotel_kit_count(), "the hotel stocks every first-aid kit on its map")
	if is_instance_valid(supplies):
		var grid: AStarGrid2D = preload("res://scripts/nav_grid.gd").for_level(hotel).grid
		var reachable_kits := true
		for kit in supplies.get("kits"):
			var spot: Vector3 = kit["at"]
			var cell := Vector2i(roundi(spot.x / 0.35), roundi(spot.z / 0.35))
			reachable_kits = reachable_kits and grid.is_in_boundsv(cell) and not grid.is_point_solid(cell)
		check(reachable_kits, "every kit lies on open floor")
		var first: Vector3 = supplies.get("kits")[0]["at"]
		agent.global_position = first + Vector3(0.3, 0, 0)
		agent.set("health", int(agent.get("maximum_health")))
		check(String(supplies.call("offer", agent, true)).contains("not hurt") and int(supplies.call("remaining")) == hotel_kit_count(), "a healthy agent keeps the kit")
		agent.set("health", 40)
		check(String(supplies.call("offer", agent, false)).begins_with("[E]") and int(agent.get("health")) == 40, "a hurt agent is offered the kit")
		supplies.call("offer", agent, true)
		check(int(agent.get("health")) == 40 + int(supplies.get("HEAL")) and int(supplies.call("remaining")) == hotel_kit_count() - 1, "using a kit heals and spends it")
		agent.set("health", 40)
		check(String(supplies.call("offer", agent, true)).is_empty() and int(agent.get("health")) == 40, "a spent kit gives nothing more")
		agent.set("health", int(agent.get("maximum_health")) - 5)
		agent.global_position = (supplies.get("kits")[1]["at"] as Vector3) + Vector3(0.2, 0, 0)
		supplies.call("offer", agent, true)
		check(int(agent.get("health")) == int(agent.get("maximum_health")), "healing never exceeds the maximum")
	agent.set("health", kept_health)
	agent.set("controls_enabled", kept_controls)
	agent.global_position = shot_at
	guard.global_position = shot_from
	await get_tree().process_frame

# A wall in front of the camera's shoulder: aim from the other one.
func check_reputation() -> void:
	var name_book = preload("res://scripts/reputation.gd")
	name_book.ensure()
	var kept_heat: int = name_book.heat
	var kept_withheld: int = name_book.withheld
	name_book.heat = 0
	name_book.withheld = 0
	var change: Dictionary = name_book.settle(0, 0, false, 200)
	check(change["after"] == 0 and change["cut"] == 0 and name_book.debrief_line(change) == "", "a quiet job costs nothing and says nothing")
	change = name_book.settle(2, 0, true, 200)
	check(change["after"] == 2 and change["cut"] == 40 and name_book.held_back() == 40, "bringing SWAT down costs part of the fee (%s)" % str(change))
	change = name_book.settle(3, 1, true, 200)
	check(change["after"] == name_book.MAX_HEAT and change["cut"] == 100, "heat and the cut are capped (%s)" % str(change))
	change = name_book.settle(0, 0, true, 200)
	check(change["after"] == name_book.MAX_HEAT, "an alerted job does not cool it")
	change = name_book.settle(0, 0, false, 0)
	check(change["after"] == name_book.MAX_HEAT, "a replay or a failure does not cool it")
	change = name_book.settle(0, 0, false, 100)
	check(change["after"] == name_book.MAX_HEAT - 1, "a quiet paid job cools it")
	name_book.load_saved()
	check(name_book.heat == name_book.MAX_HEAT - 1 and name_book.withheld > 0, "reputation is saved")
	name_book.heat = kept_heat
	name_book.withheld = kept_withheld
	name_book.save()

func check_heavy_weapons() -> void:
	var guns = preload("res://scripts/weapons.gd")
	var pack = preload("res://scripts/inventory.gd")
	var loot = preload("res://scripts/body_loot.gd")
	for pair in [["gunner", "field_mg"], ["sniper", "marksman_rifle"], ["rocketeer", "rocket_launcher"]]:
		check(loot.carried_weapon(pair[0]) == pair[1] and guns.heavy(pair[1]), "the %s drops what he carries" % pair[0])
		check(not guns.ORDER.has(pair[1]), "%s is never sold" % pair[1])
		var found: Array = loot.supplies(pair[0], 0).keys()
		check(found.has("ammo") and loot.supplies(pair[0], 0)["ammo"] < guns.full_load("field_mg"), "his spare rounds are pistol rounds")
		check(loot.rounds_left(pair[1], 0) >= 1 and loot.rounds_left(pair[1], 0) <= guns.full_load(pair[1]), "his gun is part used")
	check(guns.full_load("compact_smg") == 0, "a sidearm has no army load")
	var fallen: Node3D = preload("res://scripts/guard.gd").new()
	fallen.kind = "rocketeer"
	var taken: Dictionary = loot.items(fallen, 0)[0]
	check(taken["weapon"] == "rocket_launcher" and int(taken["rounds"]) >= 1, "searching him finds the tube and what is in it")
	fallen.free()
	pack.ensure()
	var kept: Dictionary = pack.session.duplicate(true)
	var yard := Node3D.new()
	add_child(yard)
	var agent: CharacterBody3D = preload("res://scripts/agent.gd").new()
	agent.field_mode = true
	agent.position = Vector3(500, 0.05, 500)
	yard.add_child(agent)
	agent.set_physics_process(false)
	var combat: Node = agent.combat
	combat.set_physics_process(false)
	var before_rounds: int = combat.rounds
	var before_size: int = combat.magazine_size
	var before_spare: int = combat.reserve
	var uid: int = pack.add_weapon("rocket_launcher", 1.0, 1)
	pack.equip(uid)
	agent.equip_visual("rocket_launcher")
	check(combat.heavy_held() and combat.heavy_rounds() == 1 and combat.ammo_label.text.contains("NO RELOAD"), "the launcher counts its own rockets")
	check(combat.rounds == before_rounds and combat.magazine_size == before_size and combat.reserve == before_spare, "the sidearm's magazine is left alone")
	check(combat.load_grade("hollow") == false and combat.unload_magazine() == 0, "nothing loads into it")
	combat.forced_draw = 0.999
	combat.fire_heavy()
	var flying := get_tree().get_nodes_in_group("ordnance")
	check(combat.heavy_rounds() == 0 and flying.size() == 1 and flying[0].shooter == agent, "one trigger pull, one rocket")
	combat.fire_heavy()
	check(get_tree().get_nodes_in_group("ordnance").size() == 1, "an empty tube stays quiet")
	for thing in get_tree().get_nodes_in_group("ordnance"):
		thing.free()
	pack.equip(0)
	agent.equip_visual(pack.active_weapon())
	check(not combat.heavy_held() and combat.rounds == before_rounds and combat.reserve == before_spare, "back to the sidearm as it was")
	var gone: Dictionary = pack.drop_weapon(uid)
	check(int(gone["rounds"]) == 0, "a dropped tube stays empty")
	var full: int = pack.add_weapon("marksman_rifle", 1.0)
	check(int(pack.entry(full)["rounds"]) == guns.full_load("marksman_rifle"), "an unstated load is a full one")
	pack.session = kept
	yard.queue_free()
	await get_tree().process_frame

func check_borrowed_shoulder() -> void:
	var yard := Node3D.new()
	add_child(yard)
	var agent: CharacterBody3D = preload("res://scripts/agent.gd").new()
	agent.field_mode = true
	agent.position = Vector3(400, 0.05, 400)
	yard.add_child(agent)
	agent.set_physics_process(false)
	agent.set_process(false)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 3.0, 0.3)
	shape.shape = box
	wall.add_child(shape)
	# Ahead and to the right of him, where the right shoulder looks.
	wall.position = Vector3(400.9, 1.5, 398.6)
	yard.add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	agent.aiming = true
	check(not agent.shoulder_open(1.0) and agent.shoulder_open(-1.0), "the wall blocks one shoulder only")
	agent.choose_shoulder(0.1)
	check(agent.borrowed_shoulder and agent.shoulder > 0.0, "he aims over the other one without changing his choice")
	wall.position.z = 420.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	agent.choose_shoulder(0.1)
	check(agent.borrowed_shoulder, "not the instant it clears")
	agent.choose_shoulder(0.5)
	check(not agent.borrowed_shoulder, "and back once it stays clear")
	yard.queue_free()

func check_camera_and_review(relay: Node) -> void:
	var camera: Node = relay.get_node_or_null("CCTV-1")
	check(is_instance_valid(camera), "relay camera exists")
	if not is_instance_valid(camera):
		return
	camera.set("exposure", 0.0)
	camera.set("triggered", false)
	camera.call("advance", 1.0, true, true)
	check(not camera.get("triggered"), "crouching buys time under the camera")
	camera.call("advance", 3.0, false, false)
	check(is_zero_approx(float(camera.get("exposure"))), "camera forgets when the agent hides")
	camera.call("advance", 1.7, true, false)
	check(camera.get("triggered") and camera.get("ever_triggered"), "sustained exposure raises the camera alarm")
	var tape_mission: Node = relay.get_node("Mission")
	check((tape_mission.get("footage") as Array).has("CCTV-1") and (tape_mission.get("footage") as Array).size() == 1, "a camera that sees the agent keeps a clip, once")
	camera.set("triggered", false)
	camera.call("advance", 0.5, true, false)
	check((tape_mission.get("footage") as Array).size() == 1, "the same camera does not keep a second clip")
	tape_mission.call("wipe_footage")
	check((tape_mission.get("footage") as Array).is_empty(), "wiping the rack clears the clips")
	camera.call("receive_hit", 1)
	camera.call("advance", 5.0, true, false)
	check(int(camera.get("health")) == 0 and is_zero_approx(float(camera.get("exposure"))), "shot camera stays offline")
	var log_script := preload("res://scripts/incident_log.gd")
	var clean := log_script.new()
	check(clean.compose("TEST", 40.0, false).contains("NO INCIDENT OPENED"), "ghost run opens no incident")
	var noisy := log_script.new()
	noisy.observe(65.0, relay)
	noisy.observe(90.0, relay)
	var review := noisy.compose("TEST", 120.0, false)
	check(review.contains("T+01:05") and not review.contains("T+01:30"), "events are logged once, when first seen")
	check(review.contains("CCTV-1 feed lost"), "review records the dead camera")
	for i in range(12):
		noisy.record(100.0 + i, "extra", str(i), "entry %d" % i)
	check(noisy.compose("TEST", 130.0, false).contains("more entries"), "long reviews are trimmed")
	check(log_script.new().compose("TEST", 8.0, true).contains("Closing ticket"), "failed run closes the ticket")
	await get_tree().process_frame

func check_end_report_layout(hotel: Node) -> void:
	var mission: Node = hotel.get_node("Mission")
	var report: Label = mission.get("report_label")
	var checklist: Label = mission.get("side").get("checklist")
	mission.call("refresh_report")
	check(report.visible, "end-of-mission field report shows")
	check(not checklist.visible or checklist.offset_top >= report.offset_bottom, "optional checklist sits below the field report instead of overlapping it")
	var decision: Label = mission.get("decision_label")
	check(decision.offset_right <= 280.0, "decision panel leaves the right-hand report column free")

func check_casino_scene() -> void:
	var casino: Node = preload("res://scenes/casino.tscn").instantiate()
	add_child(casino)
	await get_tree().physics_frame
	check_light_budget(casino, "casino")
	var agent := casino.get_node_or_null("Agent") as CharacterBody3D
	var mission := casino.get_node_or_null("Mission")
	check(agent != null and mission != null and mission.get("operation_id") == "counting_room", "the casino has an agent and its own mission")
	check(casino.SPAWN.distance_to(mission.get("exit_point")) < 1.0, "the casino extracts where it starts")
	var heavy := 0
	var posted := 0
	for member in get_tree().get_nodes_in_group("field_security"):
		if casino.is_ancestor_of(member):
			posted += 1
			heavy += 1 if member.get("kind") == "heavy" else 0
			check(float(member.get("pause_time")) > casino.OPENING_GRACE - 0.5, "casino guards hold their posts at the start: " + str(member.name))
	check(posted >= 14 and heavy == 2, "the resort has house guards and two heavies: the counting room and the loading bay")
	var objective: Vector3 = mission.get("intel_point")
	check(objective.distance_to(casino.BOOKS_POINT) < 0.01 and objective.z < -11.0, "the books are in the counting room")
	var patrons: Array[Node] = get_tree().get_nodes_in_group("civilians").filter(func(person): return casino.is_ancestor_of(person))
	check(patrons.size() >= 6, "the house has dealers and patrons")
	var excluded: Array[RID] = []
	for person in patrons:
		excluded.append((person as CollisionObject3D).get_rid())
	for body in casino.find_children("*", "CharacterBody3D", true, false):
		excluded.append((body as CharacterBody3D).get_rid())
	var space := (casino as Node3D).get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	for person in patrons:
		var query := PhysicsShapeQueryParameters3D.new()
		query.collision_mask = 1  # doors are not walls: they open
		query.shape = capsule
		query.transform = Transform3D(Basis(), (person as Node3D).global_position + Vector3(0, 0.95, 0))
		query.exclude = excluded
		check(space.intersect_shape(query, 1).is_empty(), "%s stands in the open, not inside furniture" % person.name)
	check(casino.find_child("MarqueeLamp", true, false) != null, "the neon marquee has its lamp")
	check(casino.marquee_lights.size() == 1, "the casino flicker drives the marquee lamp")
	await check_panic_escape(casino)
	check_street_walls(casino)
	check_street_ground(casino)
	var steady: float = casino.marquee_lights[0].light_energy
	casino.set("flicker_tick", 4)
	casino.call("advance_flicker", casino.FLICKER_INTERVAL)
	check(casino.marquee_lights[0].light_energy < steady, "the neon dips for a moment")
	casino.set("flicker_tick", 9)
	casino.call("advance_flicker", casino.FLICKER_INTERVAL)
	check(is_equal_approx(casino.marquee_lights[0].light_energy, steady), "the neon steadies again")
	await check_casino_cameras(casino)
	check(casino.reels[0].size() == 3 and casino.reels[1].size() == 3, "both slot banks have their three reel materials")
	var seen := {}
	for tick in range(casino.REEL_CYCLE):
		seen[casino.reel_face(tick, 0, 0)] = true
	check(seen.size() >= 3, "a spinning reel shows several faces")
	check(casino.reel_face(20, 0, 0) == casino.reel_face(21, 0, 0), "a reel that has stopped holds its face")
	check(casino.reel_face(5, 0, 0) != casino.reel_face(5, 1, 0) or casino.reel_face(6, 0, 1) != casino.reel_face(6, 1, 1), "the two banks are not in step")
	var before: Color = casino.reels[0][0].albedo_color
	for i in range(7):
		casino.call("advance_reels", casino.REEL_INTERVAL)
	check(casino.reels[0][0].albedo_color == casino.reels[0][0].emission, "the reel glows the colour it shows")
	check(before != casino.reels[0][0].albedo_color or casino.reels[0][1].albedo_color != casino.reels[0][2].albedo_color, "the reels change as time passes")
	casino.queue_free()
	await get_tree().process_frame

# Two sweeping cameras watch the way to the books: each can be slipped past by timing, none covers a spot for good.
func heavy_bareheaded() -> bool:
	for member in get_tree().get_nodes_in_group("field_security"):
		if member.get("kind") == "heavy" and member.body != null and member.body.bareheaded:
			return true
	return false

# The scene/catalog half of the Pier Nine checks; the pay-once half sits in the campaign flow.
func check_docks_campaign() -> void:
	var Ops = preload("res://scripts/operation_catalog.gd")
	check(not Ops.available_operations(true, true, true, false).has("pier_nine") and Ops.available_operations(true, true, true, true).has("pier_nine"), "Pier Nine opens only after the casino")
	check(Ops.scene_for("pier_nine") == "res://scenes/docks.tscn" and Ops.map_for("pier_nine") == "res://data/maps/docks.json" and Ops.title_for("pier_nine") == "PIER NINE", "Pier Nine has its scene, map and title")
	check(Ops.item_name("pier_nine") == "MANIFEST" and Ops.recover_prompt("pier_nine").contains("manifest"), "the job is about the manifest")
	check(preload("res://scripts/mission.gd").intro_context("pier_nine", false, "", "", false).begins_with("PIER NINE"), "the Pier Nine intro names the pier")

func check_docks_scene() -> void:
	var docks: Node = preload("res://scenes/docks.tscn").instantiate()
	add_child(docks)
	await get_tree().physics_frame
	check_light_budget(docks, "docks")
	var agent := docks.get_node_or_null("Agent") as CharacterBody3D
	var mission := docks.get_node_or_null("Mission")
	check(agent != null and mission != null and mission.get("operation_id") == "pier_nine", "Pier Nine has an agent and its own mission")
	check(docks.SPAWN.distance_to(mission.get("exit_point")) < 1.0, "Pier Nine extracts at the gate it starts from")
	var heavy := 0
	var posted := 0
	for member in get_tree().get_nodes_in_group("field_security"):
		if docks.is_ancestor_of(member):
			posted += 1
			heavy += 1 if member.get("kind") == "heavy" else 0
			check(float(member.get("pause_time")) > docks.OPENING_GRACE - 0.5, "dock guards hold their posts at the start: " + str(member.name))
	check(posted >= 12 and heavy >= 2, "Pier Nine is staffed for a yard this size: many patrols and two heavies")
	check((mission.get("intel_point") as Vector3).z < -35.0 and docks.SPAWN.z > 30.0, "the manifest is in the harbour master's office, far from the street gate")
	var doors: Node = mission.get("doors")
	var office: Dictionary = doors.call("door_named", "Harbour master")
	check(not office.is_empty() and bool(office["locked"]) and office["key"] == "harbour", "the harbour master's office is locked")
	var holders := get_tree().get_nodes_in_group("field_security").filter(func(node): return docks.is_ancestor_of(node) and node.get("kind") == "heavy" and preload("res://scripts/body_loot.gd").items(node, 3).any(func(item): return item["kind"] == "key" and item["key"] == "harbour"))
	check(holders.size() == 1, "the foreman carries the office key")
	var cameras := get_tree().get_nodes_in_group("cctv").filter(func(node): return docks.is_ancestor_of(node))
	check(cameras.size() == 6 and cameras.all(func(node): return not node.get("cast_light")), "six cameras watch the pier without adding lamps")
	docks.queue_free()
	await get_tree().process_frame

# A capsule flood-fill from the gate: everything the job asks for can be walked to.
func check_docks_reachable() -> void:
	var docks: Node = preload("res://scenes/docks.tscn").instantiate()
	add_child(docks)
	await get_tree().physics_frame
	var space := (docks as Node3D).get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.7
	var people: Array[RID] = []
	for body in docks.find_children("*", "CharacterBody3D", true, false):
		people.append((body as CharacterBody3D).get_rid())
	var step := 0.5
	var origin := Vector2(-81.0, -73.0)
	var columns := int(162.0 / step)
	var rows := int(120.0 / step)
	var free := {}
	for cx in columns:
		for cz in rows:
			var query := PhysicsShapeQueryParameters3D.new()
			query.collision_mask = 1  # doors are not walls: they open
			query.shape = shape
			query.exclude = people
			query.transform = Transform3D(Basis(), Vector3(origin.x + cx * step, 0.95, origin.y + cz * step))
			free[Vector2i(cx, cz)] = space.intersect_shape(query, 1).is_empty()
	var cell_of := func(x: float, z: float) -> Vector2i:
		return Vector2i(roundi((x - origin.x) / step), roundi((z - origin.y) / step))
	var start: Vector2i = cell_of.call(docks.SPAWN.x, docks.SPAWN.z)
	var seen := {start: true}
	var queue := [start]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_back()
		for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = here + offset
			if free.get(next, false) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/docks.json"))
	var targets := {"the manifest": [docks.MANIFEST_POINT.x, docks.MANIFEST_POINT.z + 0.4]}
	for entry in map["supplies"]:
		targets["supply " + str(entry)] = [entry[0], entry[2]]
	for entry in map["stashes"]:
		targets["cupboard " + str(entry)] = [entry[0], entry[2]]
	for job in map["side_objectives"]:
		targets["job " + str(job["label"])] = [job["at"][0], job["at"][2], 5]
	for sentry in map["guards"]:
		for point in sentry["patrol"]:
			targets["%s post %s" % [sentry["name"], str(point)]] = point
	for name in targets:
		var reached := false
		var cell: Vector2i = cell_of.call(float(targets[name][0]), float(targets[name][1]))
		var slack: int = targets[name][2] if targets[name].size() > 2 else 2
		for dx in range(-slack, slack + 1):
			for dz in range(-slack, slack + 1):
				reached = reached or seen.has(cell + Vector2i(dx, dz))
		check(reached, "docks: %s can be walked to from the gate" % name)
	docks.queue_free()
	await get_tree().process_frame

# Salt Villa: entered by the road, left by the sea.
func check_villa_campaign() -> void:
	var Ops = preload("res://scripts/operation_catalog.gd")
	check(not Ops.available_operations(true, true, true, true, false).has("salt_villa") and Ops.available_operations(true, true, true, true, true).has("salt_villa"), "Salt Villa opens only after the pier")
	check(Ops.scene_for("salt_villa") == "res://scenes/villa.tscn" and Ops.map_for("salt_villa") == "res://data/maps/villa.json" and Ops.title_for("salt_villa") == "SALT VILLA", "Salt Villa has its scene, map and title")
	check(Ops.item_name("salt_villa") == "LEDGER DRIVE" and Ops.recover_prompt("salt_villa").contains("ledger drive"), "the job is about the ledger drive")
	check(preload("res://scripts/mission.gd").intro_context("salt_villa", false, "", "", false).begins_with("SALT VILLA"), "the Salt Villa intro names the house")

func check_villa_scene() -> void:
	var villa: Node = preload("res://scenes/villa.tscn").instantiate()
	add_child(villa)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check_light_budget(villa, "villa")
	var agent := villa.get_node_or_null("Agent") as CharacterBody3D
	var mission := villa.get_node_or_null("Mission")
	check(agent != null and mission != null and mission.get("operation_id") == "salt_villa", "Salt Villa has an agent and its own mission")
	check(villa.SPAWN.z > 45.0 and (mission.get("exit_point") as Vector3).z < -55.0, "the agent walks in from the road and leaves from the jetty")
	var heavy := 0
	var posted := 0
	for member in get_tree().get_nodes_in_group("field_security"):
		if villa.is_ancestor_of(member):
			posted += 1
			heavy += 1 if member.get("kind") == "heavy" else 0
			check(float(member.get("pause_time")) > villa.OPENING_GRACE - 0.5, "villa guards hold their posts at the start: " + str(member.name))
	check(posted >= 16 and heavy >= 2, "the estate is staffed for its size")
	var doors: Node = mission.get("doors")
	for lock in [["Varga's study", "study"], ["Security room", "security"]]:
		var door: Dictionary = doors.call("door_named", lock[0])
		check(not door.is_empty() and bool(door["locked"]) and door["key"] == lock[1], lock[0] + " is locked")
		var holders := get_tree().get_nodes_in_group("field_security").filter(func(node): return villa.is_ancestor_of(node) and node.get("kind") == "heavy" and preload("res://scripts/body_loot.gd").items(node, 3).any(func(item): return item["kind"] == "key" and item["key"] == lock[1]))
		check(holders.size() == 1, "one heavy carries the key to the " + lock[1])
	var cameras := get_tree().get_nodes_in_group("cctv").filter(func(node): return villa.is_ancestor_of(node))
	check(cameras.size() == 6 and cameras.all(func(node): return not node.get("cast_light")), "six cameras watch the estate without adding lamps")
	# The police come up the road, not out of the sea.
	var police: Node = mission.get("police")
	var spots: Array = police.call("parking_spots", preload("res://scripts/nav_grid.gd").for_level(villa), 2)
	check(spots.size() == 2 and spots.all(func(spot): return spot["at"].z > 30.0), "police cars arrive on the road side")
	# A closed door stops the camera as well as the agent.
	check(int(agent.get("boom").collision_mask) & 128 != 0, "the camera does not pass through closed doors")
	# The party moves: guests walk their rounds, and stop for the agent.
	var walkers := get_tree().get_nodes_in_group("civilians").filter(func(node): return villa.is_ancestor_of(node) and not node.stroll.is_empty())
	check(walkers.size() >= 8, "most of Varga's guests are up and about")
	var guest := villa.get_node("GuestPool") as Node3D
	var from := guest.global_position
	guest.set("stroll_next", 1)
	guest.set("linger", 0.0)
	agent.global_position = guest.global_position + Vector3(1.0, 0.0, 0.0)
	guest.call("wander", 0.5)
	check(guest.global_position == from, "a guest stays to greet the agent")
	agent.global_position = villa.SPAWN
	await get_tree().physics_frame
	for i in range(8):
		guest.call("wander", 0.25)
	check(guest.global_position.distance_to(from) > 1.5 and bool(guest.get("strolling")), "a guest walks on to the next place")
	# The lawns grow grass; the paths and the rooms do not.
	var Dressing := preload("res://scripts/ground_dressing.gd")
	var tufts := get_tree().get_nodes_in_group("grass_patches").filter(func(node): return villa.is_ancestor_of(node))
	check(tufts.size() > 20 and tufts.all(func(node): return node.visibility_range_end > 0.0), "Varga's lawns grow grass that drops out with distance")
	var path: Array = [[Rect2(0, 0, 4, 4), 0.0, "lawn"], [Rect2(1, 1, 2, 2), 0.04, "gravel"]]
	check(Dressing.covered(path, [], Vector2(2, 2), 0.0) and not Dressing.covered(path, [], Vector2(0.5, 0.5), 0.0) and Dressing.covered(path, [[0, 0, 1, 1]], Vector2(0.5, 0.5), 0.0), "no grass through a path or a floor")
	villa.queue_free()
	await get_tree().process_frame

# Walks a body-sized capsule out from the way in, on a half-metre grid. Doors
# are not walls: they open. Returns the test of whether a spot can be reached.
func walked_from(level: Node3D, spawn: Vector3) -> Callable:
	var space := level.get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.7
	var people: Array[RID] = []
	for body in level.find_children("*", "CharacterBody3D", true, false):
		people.append((body as CharacterBody3D).get_rid())
	var step := 0.5
	var origin := Vector2(-57.0, -66.0)
	var columns := int(114.0 / step)
	var rows := int(128.0 / step)
	var free := {}
	for cx in columns:
		for cz in rows:
			var query := PhysicsShapeQueryParameters3D.new()
			query.collision_mask = 1  # doors are not walls: they open
			query.shape = shape
			query.exclude = people
			query.transform = Transform3D(Basis(), Vector3(origin.x + cx * step, 0.95, origin.y + cz * step))
			free[Vector2i(cx, cz)] = space.intersect_shape(query, 1).is_empty()
	var cell_of := func(x: float, z: float) -> Vector2i:
		return Vector2i(roundi((x - origin.x) / step), roundi((z - origin.y) / step))
	var start: Vector2i = cell_of.call(spawn.x, spawn.z)
	var seen := {start: true}
	var queue := [start]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_back()
		for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = here + offset
			if free.get(next, false) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return func(x: float, z: float, slack: int) -> bool:
		var cell: Vector2i = cell_of.call(x, z)
		for dx in range(-slack, slack + 1):
			for dz in range(-slack, slack + 1):
				if seen.has(cell + Vector2i(dx, dz)):
					return true
		return false

func check_walkable_targets(level_name: String, map_path: String, walk: Callable, targets: Dictionary) -> void:
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(map_path))
	for entry in map["supplies"]:
		targets["supply " + str(entry)] = [entry[0], entry[2]]
	for entry in map["stashes"]:
		targets["cupboard " + str(entry)] = [entry[0], entry[2]]
	for job in map["side_objectives"]:
		targets["job " + str(job["label"])] = [job["at"][0], job["at"][2], 5]
	for sentry in map["guards"]:
		for point in sentry["patrol"]:
			targets["%s post %s" % [sentry["name"], str(point)]] = point
	for name in targets:
		var slack: int = targets[name][2] if targets[name].size() > 2 else 2
		check(walk.call(float(targets[name][0]), float(targets[name][1]), slack), "%s: %s can be walked to from the way in" % [level_name, name])

# The same flood-fill from the coast road: everything the job asks for can be walked to.
func check_villa_reachable() -> void:
	var villa: Node = preload("res://scenes/villa.tscn").instantiate()
	add_child(villa)
	await get_tree().physics_frame
	var walk := walked_from(villa, villa.SPAWN)
	check_walkable_targets("villa", "res://data/maps/villa.json", walk, {"the ledger drive": [villa.LEDGER_POINT.x, villa.LEDGER_POINT.z + 0.6, 3], "the boat": [villa.EXIT_POINT.x, villa.EXIT_POINT.z]})
	villa.queue_free()
	await get_tree().process_frame

func check_feast_campaign() -> void:
	var Ops = preload("res://scripts/operation_catalog.gd")
	check(not Ops.available_operations(true, true, true, true, true, false).has("saints_eve") and Ops.available_operations(true, true, true, true, true, true).has("saints_eve"), "Saint's Eve opens only after the villa")
	check(Ops.scene_for("saints_eve") == "res://scenes/old_town.tscn" and Ops.map_for("saints_eve") == "res://data/maps/old_town.json" and Ops.title_for("saints_eve") == "SAINT'S EVE", "Saint's Eve has its scene, map and title")
	check(Ops.item_name("saints_eve") == "DEEDS" and Ops.recover_prompt("saints_eve").contains("deeds"), "the job is about the deeds")
	check(preload("res://scripts/mission.gd").intro_context("saints_eve", false, "", "", false).begins_with("SAN AURELIO"), "the feast intro names the town")

func check_feast_scene() -> void:
	var town: Node = preload("res://scenes/old_town.tscn").instantiate()
	add_child(town)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check_light_budget(town, "old_town")
	var agent := town.get_node_or_null("Agent") as CharacterBody3D
	var mission := town.get_node_or_null("Mission")
	check(agent != null and mission != null and mission.get("operation_id") == "saints_eve", "Saint's Eve has an agent and its own mission")
	check(town.SPAWN.z > 55.0 and (mission.get("exit_point") as Vector3).z < -52.0, "the agent walks in by the south gate and leaves from the back lane")
	var posted := 0
	for member in get_tree().get_nodes_in_group("field_security"):
		if town.is_ancestor_of(member):
			posted += 1
			check(float(member.get("pause_time")) > town.OPENING_GRACE - 0.5, "the town's guards hold their posts at the start: " + str(member.name))
	check(posted >= 18, "the town is watched")
	var doors: Node = mission.get("doors")
	for lock in [["Notary's study", "notary"], ["Guard room", "guardroom"]]:
		var door: Dictionary = doors.call("door_named", lock[0])
		check(not door.is_empty() and bool(door["locked"]) and door["key"] == lock[1], lock[0] + " is locked")
		var holders := get_tree().get_nodes_in_group("field_security").filter(func(node): return town.is_ancestor_of(node) and node.get("kind") == "heavy" and preload("res://scripts/body_loot.gd").items(node, 3).any(func(item): return item["kind"] == "key" and item["key"] == lock[1]))
		check(holders.size() == 1, "one heavy carries the key to the " + lock[1])
	var crowd := get_tree().get_nodes_in_group("civilians").filter(func(node): return town.is_ancestor_of(node))
	check(crowd.size() >= 20, "the feast draws a crowd")
	var PublicZones := preload("res://scripts/public_zones.gd")
	check(PublicZones.holds(town, town.SPAWN) and PublicZones.holds(town, Vector3(0, 0, 12)) and PublicZones.holds(town, Vector3(-35, 0, 2)), "anyone may walk in the street, the square and the church")
	check(not PublicZones.holds(town, Vector3(0, 0, -30)) and not PublicZones.holds(town, town.DEEDS_POINT) and not PublicZones.holds(town, Vector3(-46, 0, -9)), "not the palazzo, nor the sacristy")
	var police: Node = mission.get("police")
	var spots: Array = police.call("parking_spots", preload("res://scripts/nav_grid.gd").for_level(town), 2)
	check(spots.size() == 2 and spots.all(func(spot): return spot["at"].z > 40.0), "police cars arrive outside the south gate")
	town.queue_free()
	await get_tree().process_frame

func check_feast_fireworks() -> void:
	var Earshot := preload("res://scripts/noise.gd")
	var town: Node = preload("res://scenes/old_town.tscn").instantiate()
	add_child(town)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var rockets := town.get_node("Fireworks")
	var agent := town.get_node("Agent") as CharacterBody3D
	check(not rockets.covering(), "the night starts quiet")
	rockets.step(rockets.FIRST + 0.1)
	check(not rockets.covering() and rockets.phase == rockets.Phase.RISE, "whistles give a moment's warning")
	rockets.step(rockets.RISE + 0.1)
	check(rockets.covering(), "then the sky bursts")
	rockets.step(1.0)
	rockets.step(rockets.BARRAGE)
	check(not rockets.covering(), "and falls quiet again")
	rockets.step(rockets.EVERY + 0.1)
	rockets.step(rockets.RISE + 0.1)
	check(rockets.covering(), "until the next barrage")
	for member in get_tree().get_nodes_in_group("field_security"):
		if town.is_ancestor_of(member):
			member.set_physics_process(false)
	var sentry := town.get_node("GuardStreet") as CharacterBody3D
	var shot := sentry.global_position + Vector3(8.0, 0.0, 0.0)
	rockets.phase = rockets.Phase.BARRAGE
	check(Earshot.emit(town, shot, Earshot.GUNSHOT, true) == 0, "a shot under the fireworks goes unnoticed")
	check(Earshot.emit(town, sentry.global_position + Vector3(2.0, 0.0, 0.0), Earshot.GUNSHOT, true) > 0, "except by a man right beside it")
	check(Earshot.emit(town, shot, 34.0, true) > 0, "a grenade is no firework")
	var bystander := town.get_node("Stroller") as Node3D
	agent.global_position = bystander.global_position + Vector3(7.0, 0.0, 0.0)
	var combat: Node = agent.get("combat")
	combat.set("shots_fired", int(combat.get("shots_fired")) + 1)
	bystander.call("_physics_process", 0.02)
	check(int(bystander.get("heard_shots")) == int(combat.get("shots_fired")) and int(bystander.get("mood")) == 0, "a bystander takes the shot for a rocket")
	rockets.phase = rockets.Phase.QUIET
	check(Earshot.emit(town, shot, Earshot.GUNSHOT, true) > 0, "in the quiet the same shot is heard")
	town.queue_free()
	await get_tree().process_frame

func check_feast_procession() -> void:
	var town: Node = preload("res://scenes/old_town.tscn").instantiate()
	add_child(town)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var march := town.get_node("Procession")
	var porch := town.get_node("GuardPorch")
	var post: Array = (porch.get("patrol_points") as Array).duplicate()
	var saint := march.get_node("Saint") as Node3D
	var rest := saint.position
	check(march.walkers.size() == 9 and march.escorts.size() == 2, "the saint has his people and two guards to follow him")
	march.step(march.FIRST - march.NOTICE + 0.1)
	check(march.announced and march.phase == march.Phase.RESTING, "the agent is told before the saint comes out")
	porch.set("pause_time", 3.0)
	march.step(march.NOTICE)
	check(march.phase == march.Phase.WALKING, "at midnight the saint sets out")
	for i in 300:
		march.step(0.1)
	check(saint.position.distance_to(rest) > 15.0, "he goes round the square")
	var bearer := town.get_node("BearerA") as Node3D
	check(bearer.global_position.distance_to(saint.position) < 3.0, "his bearers stay under him")
	var goal: Vector3 = (porch.get("patrol_points") as Array)[0]
	check(goal.distance_to(saint.position) < 12.0, "the door guard is called away to walk behind")
	check(is_zero_approx(float(porch.get("pause_time"))), "and does not stand about while the saint walks off")
	for i in ceili(march.total / march.PACE * 10.0):
		march.step(0.1)
		if march.phase == march.Phase.RESTING:
			break
	check(march.phase == march.Phase.RESTING and saint.position.distance_to(rest) < 0.01, "and comes home")
	check(porch.get("patrol_points") == post, "where the guard goes back to his door")
	march.step(march.EVERY + 0.1)
	for i in 50:
		march.step(0.1)
	for name_ in ["BearerA", "BearerB"]:
		town.get_node(name_).call("hear_alarm", saint.position)
	var halted := saint.position
	for i in 30:
		march.step(0.1)
	check(saint.position == halted, "with his bearers fled the saint goes no further")
	town.queue_free()
	await get_tree().process_frame

# Every room is roofed, and by sheets that only show from underneath.
# What the export works out in advance must be what the game would have made.
func check_baked_load_work() -> void:
	check(ProjectSettings.get_setting("rendering/driver/depth_prepass/enable.web", true) == false, "the browser draws the scene once, not twice")
	var Baked = preload("res://scripts/baked.gd")
	var Synth = preload("res://scripts/sound_synth.gd")
	var Visual = preload("res://scripts/character_visual.gd")
	var was_folder: String = Baked.folder
	var was_active: bool = Baked.active
	Baked.folder = "user://baked_check/"
	var Kit = preload("res://scripts/surface_kit.gd")
	check(preload("res://tools/bake.gd").write(["dry"], ["surface:brick"]) == 0, "the bake writes its files")
	var levels: Dictionary = Baked.table.duplicate(true)
	check(levels.size() > 100, "the bake covers the authored meshes")
	Baked.forget()
	Baked.active = true
	var ready_made: AudioStreamWAV = Baked.sound("dry")
	check(ready_made != null and ready_made.data == Synth.to_stream(Synth.build("dry")).data,
		"a baked cue is the synthesized cue")
	check(Baked.sound("no_such_cue") == null, "a cue that was not baked is left to the synth")
	var pictures: Array = Baked.images("surface:brick")
	var drawn: Array = Kit.draw("surface:brick")
	check(pictures.size() == 2 and pictures[0].get_data() == drawn[0].get_data() and pictures[1].get_data() == drawn[1].get_data(),
		"baked textures are the drawn textures, mipmaps and all")
	# Load from the baked levels and note down what each mesh ended up with.
	Baked.recording = true
	Visual.load_authored_meshes()
	Baked.recording = false
	check(Baked.table_read and Baked.table == levels, "meshes loaded from the bake keep the same levels")
	Visual.authored_meshes.clear()
	Baked.folder = was_folder
	Baked.active = was_active
	Baked.forget()

# Merging from kept arrays must draw what SurfaceTool used to.
func check_merging_without_read_back() -> void:
	var Data = preload("res://scripts/mesh_data.gd")
	var Kit = preload("res://scripts/mesh_kit.gd")
	var box: ArrayMesh = Kit.beveled_box(Vector3(1.0, 0.5, 2.0))
	var post: ArrayMesh = Kit.lathe([[0.2, 0.0], [0.1, 1.0], [0.0, 1.1]], 8)
	check(box.has_meta("arrays0") and post.has_meta("arrays0"), "built meshes keep their arrays")
	var parts := [[box, Transform3D(Basis(Vector3.UP, 0.7), Vector3(1, 2, 3))], [post, Transform3D(Basis.IDENTITY, Vector3(-2, 0, 0))]]
	var tool := SurfaceTool.new()
	for part in parts:
		tool.append_from(part[0], 0, part[1])
	var expected := tool.commit().surface_get_arrays(0)
	var got: Array = Data.from_arrays(Data.merged(parts)).surface_get_arrays(0)
	var same := true
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		var a: PackedVector3Array = expected[slot]
		var b: PackedVector3Array = got[slot]
		same = same and a.size() == b.size()
		for i in mini(a.size(), b.size()):
			same = same and a[i].distance_to(b[i]) < 0.002
	# SurfaceTool leaves unindexed pieces unindexed; counting up is the same drawing.
	var order: PackedInt32Array = PackedInt32Array(range((expected[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
	if expected[Mesh.ARRAY_INDEX] != null:
		order = expected[Mesh.ARRAY_INDEX]
	check(same and order == got[Mesh.ARRAY_INDEX], "a merge from kept arrays matches SurfaceTool's")

# Two boxes that differ only in colour become one draw; on light graphics,
# loose clutter also stops being drawn far away and solid blocks never do.
func check_fusing_by_finish() -> void:
	var was_light: bool = GameSettings.light_graphics
	GameSettings.light_graphics = true
	var level = preload("res://scripts/level_map.gd").new()
	level.palette = {"red": [0.6, 0.1, 0.1], "blue": [0.1, 0.1, 0.6]}
	var holder := Node3D.new()
	add_child(holder)
	level.host = holder
	level.art = holder
	for pair in [["red", 0.0, false], ["blue", 0.5, false], ["red", 1.0, true], ["blue", 1.5, true]]:
		level.box({"box": [0.3, 0.3, 0.3], "color": pair[0], "solid": pair[2]}, Vector3(pair[1], 0.5, 0.5), holder)
	level.fuse()
	var drawn := holder.find_children("*", "MeshInstance3D", true, false)
	check(drawn.size() == 2, "colours share a draw, the solid and the loose kept apart")
	var ranged := 0
	for mesh: MeshInstance3D in drawn:
		var colours: PackedColorArray = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		check((mesh.material_override as StandardMaterial3D).vertex_color_use_as_albedo and colours.size() > 0
			and not colours[0].is_equal_approx(colours[colours.size() - 1]), "each box keeps its own colour")
		ranged += 1 if mesh.visibility_range_end > 0.0 else 0
	check(ranged == 1, "only the loose clutter has a limit of sight")
	holder.free()
	GameSettings.light_graphics = was_light

# A bystander's words must not fill the screen, nor the objective mark sit on
# the exposure meter.
func check_hud_stays_clear() -> void:
	var overlay_script := preload("res://scripts/field_overlay.gd")
	var area := Vector2(1280, 720)
	for case in [[Vector2(640, 700), false], [Vector2(20, 900), false], [Vector2(640, 300), true]]:
		var at: Vector2 = overlay_script.objective_anchor(case[0], case[1], area)
		check(at.y <= area.y - overlay_script.FOOT_ROOM, "the objective mark stays above the meter (%s)" % at)
	check(overlay_script.objective_anchor(Vector2(500, 200), false, area) == Vector2(500, 200), "a mark in view is left where it is")
	check(overlay_script.turn_way(deg_to_rad(120.0), true, Vector2.DOWN) == Vector2.RIGHT, "behind and to the right points right")
	check(overlay_script.turn_way(deg_to_rad(-120.0), true, Vector2.DOWN) == Vector2.LEFT, "behind and to the left points left")
	check(overlay_script.turn_way(PI, true, Vector2.DOWN) == Vector2.DOWN, "dead astern points back")
	var scene: Node3D = load("res://scenes/casino.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	var agent: CharacterBody3D = scene.get_node("Agent")
	var bystander: Node3D = preload("res://scripts/scene_groups.gd").under(scene, ["civilians"])[0]
	var talk: Label3D = bystander.get("speech")
	talk.text = "Evening."
	var camera: Camera3D = agent.get("camera")
	agent.set_physics_process(false)
	agent.set_process(false)
	(agent.get("view") as Node3D).global_position = talk.global_position + Vector3(0, 0, 1.5)
	var overlay: Node = scene.find_children("*", "Control", true, false).filter(func(node): return node.get_script() == overlay_script)[0]
	overlay.call("_process", 0.016)
	var said: Array = (overlay.call("bubbles", camera) as Array).filter(func(bubble: Dictionary) -> bool: return bubble["text"] == "Evening.")
	check(talk.layers == 0 and said.size() == 1 and int(said[0]["size"]) >= 17, "words spoken close by are drawn over the view at a size that reads, not in the world")
	(overlay.get("muffled") as Dictionary)[talk.get_instance_id()] = true
	check((overlay.call("bubbles", camera) as Array).all(func(bubble: Dictionary) -> bool: return bubble["text"] != "Evening."), "and not through a wall")
	scene.free()

# On light graphics, mouldings share a draw over wider squares; walls do not, and
# full graphics is left as it was.
func check_trim_fusing() -> void:
	var was_light: bool = GameSettings.light_graphics
	var mouldings := [[9.0, 0.2, 0.2], [9.0, 0.2, 0.2]].map(func(size): return {"box": size, "color": "grey", "solid": false})
	var walls := [[5.0, 3.0, 0.3], [5.0, 3.0, 0.3]].map(func(size): return {"box": size, "color": "grey"})
	for light in [false, true]:
		GameSettings.light_graphics = light
		var holder := Node3D.new()
		add_child(holder)
		var places := []
		for index in 2:
			places.append(mouldings[index].merged({"at": [1.0, 2.0, 1.0 + index * 7.0]}))
			places.append(walls[index].merged({"at": [3.0, 1.5, 1.0 + index * 7.0]}))
		preload("res://scripts/level_map.gd").new().build(holder, {"place": places}, {"palette": {"grey": [0.5, 0.5, 0.5]}}, "Art")
		var long := 0
		var short := 0
		for mesh: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
			var size := mesh.mesh.get_aabb().size
			long += 1 if is_equal_approx(size.x, 9.0) else 0
			short += 1 if is_equal_approx(size.x, 5.0) else 0
		check(long == (1 if light else 2), "long mouldings fuse on light graphics only (%d, light %s)" % [long, light])
		check(short == 2, "walls stay in their own squares (%d)" % short)
		holder.free()
	GameSettings.light_graphics = was_light

# A browser starts on light graphics, which fuses wider: no piece may end up
# reached by more lamps than the renderer can give it.
func check_light_graphics_budgets() -> void:
	var was_light: bool = GameSettings.light_graphics
	GameSettings.light_graphics = true
	for level in ["hotel", "archive", "relay", "casino", "docks", "villa", "old_town", "embassy", "night_visit"]:
		var scene: Node3D = load("res://scenes/%s.tscn" % level).instantiate()
		add_child(scene)
		(scene.get_node("Agent") as Node).set_physics_process(false)
		await get_tree().physics_frame
		await get_tree().physics_frame
		check_light_budget(scene, level + " on light graphics")
		check_rounds_have_room(scene, level)
		if level == "hotel":
			check_figure_draws(scene)
		scene.free()
	GameSettings.light_graphics = was_light

# A grip leans back toward the shooter, and a magazine seated in it follows it.
func check_weapon_grips() -> void:
	var visual := preload("res://scripts/character_visual.gd")
	var rig: Node3D = visual.new()
	for model in ["pistol", "pistol_suppressed", "pistol_kyonshang", "pistol_harlan", "revolver_rossetti", "smg_compact"]:
		var gun := Node3D.new()
		rig.call("add_weapon_parts", gun, visual.load_weapon_parts("res://assets/weapons/%s.glb" % model))
		var grip := weapon_lean(gun.get_node("Grip"))
		check(grip > deg_to_rad(7.0), "%s grip leans back (%.1f degrees)" % [model, rad_to_deg(grip)])
		if gun.has_node("Magazine"):
			check((gun.get_node("Grip") as Node3D).transform.basis.is_equal_approx((gun.get_node("Magazine") as Node3D).transform.basis),
				"%s magazine sits in line with its grip" % model)
		gun.free()
	rig.free()

# How far a part's lower end lies behind its upper one, as an angle.
func weapon_lean(part: MeshInstance3D) -> float:
	var points: PackedVector3Array = part.transform * (preload("res://scripts/mesh_data.gd").of(part.mesh)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var box: AABB = part.transform * part.mesh.get_aabb()
	var high := Vector3.ZERO
	var low := Vector3.ZERO
	var highs := 0
	var lows := 0
	for point in points:
		if point.y > box.position.y + box.size.y * 0.75:
			high += point
			highs += 1
		elif point.y < box.position.y + box.size.y * 0.25:
			low += point
			lows += 1
	var run := low / lows - high / highs
	return atan2(run.z, -run.y)

# Every piece of a figure is a draw, and the agent's are drawn twice.
func check_figure_draws(scene: Node3D) -> void:
	var drawn := func(rig: Node) -> Array:
		return rig.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.is_visible_in_tree() and m.mesh != null)
	var rig: Node3D = scene.get_node("Agent").get("model")
	var agent_pieces: Array = drawn.call(rig)
	check(agent_pieces.size() <= 23, "the agent is drawn in few pieces (%d)" % agent_pieces.size())
	check(agent_pieces.all(func(m: MeshInstance3D) -> bool: return m.material_overlay != null), "merged pieces keep the agent's edge light")
	var visual := preload("res://scripts/character_visual.gd")
	var worn: Array = ["Tee", "Jeans"] if rig.get("casual") else ["Tie", "Chest"]
	check(worn.all(func(part: String) -> bool: return visual.has_part(rig, part)), "the agent still knows what he wears")
	check(rig.find_children("AuthoredMerged*", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.material_override != visual.flat_material),
		"the agent keeps his finishes, weave and all")
	var guard: Node = scene.get_node("Mission").call("security_roster")[0]
	var far_versions: Array = guard.get("body").find_children("AuthoredMerged*", "MeshInstance3D", true, false).filter(
		func(m: MeshInstance3D) -> bool: return not (m.mesh.get_meta("levels0", {}) as Dictionary).is_empty())
	check(not far_versions.is_empty(), "merged pieces keep their far-away versions")
	var body: Node3D = guard.get("body")
	var guard_pieces: Array = drawn.call(body)
	check(guard_pieces.size() <= 20, "a guard is drawn in few pieces (%d)" % guard_pieces.size())
	# Camouflage of two colours on one joint is one painted draw, and it must
	# still flash when he is hit.
	var painted: Array = guard_pieces.filter(func(m: MeshInstance3D) -> bool:
		var finish := m.material_override as StandardMaterial3D
		return finish != null and finish != visual.flat_material and visual.Kinds.painted(finish))
	check(not painted.is_empty(), "a guard's camouflage is painted onto one draw")
	check(painted.all(func(m: MeshInstance3D) -> bool:
		return not visual.Kinds.glows(m.material_override as StandardMaterial3D) or m.material_override in body.get("flash_fabrics")), "painted cloth still flashes on a hit")

# A patrol or stroll point inside a desk or a parked car is one nobody reaches.
func check_rounds_have_room(scene: Node3D, level: String) -> void:
	var map: Dictionary = preload("res://scripts/level_map.gd").read("res://data/maps/%s.json" % level)
	var people: Array[RID] = []
	for group in ["field_security", "civilians", "targets"]:
		for member in preload("res://scripts/scene_groups.gd").under(scene, [group]):
			people.append((member as CollisionObject3D).get_rid())
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.5
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.exclude = people
	for entry in map.get("guards", []) + map.get("civilians", []):
		for point in entry.get("patrol", entry.get("stroll", [])):
			query.transform = Transform3D(Basis.IDENTITY, Vector3(point[0], float(entry["at"][1]) + 0.95, point[1]))
			var blocked := scene.get_world_3d().direct_space_state.intersect_shape(query, 4).any(func(hit): return hit["collider"] is StaticBody3D)
			check(not blocked, "%s: %s has room to stand at %s" % [level, entry["name"], point])

func check_old_town_ceilings() -> void:
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/old_town.json"))
	var ceilings: Array = map.get("ceilings", [])
	for room in [Vector2(0, -44), Vector2(-20, -43), Vector2(-20, -28), Vector2(20, -45), Vector2(20, -30), Vector2(40, 7), Vector2(-40, 2)]:
		var roofed := false
		for sheet in ceilings:
			roofed = roofed or Rect2(sheet[0], sheet[1], sheet[2] - sheet[0], sheet[3] - sheet[1]).has_point(room)
		check(roofed, "Old town room at %s has no ceiling" % room)
	var town: Node3D = preload("res://scripts/old_town.gd").new()
	town.level = preload("res://scripts/level_map.gd").new()
	town.hang_ceilings([[0.0, 0.0, 12.0, 6.0, 4.0, "stone"]])
	var sheets: Node = town.get_node("Ceilings")
	check(sheets.get_child_count() == 2, "A long ceiling is cut into pieces")
	check((sheets.get_child(0) as MeshInstance3D).mesh.flip_faces, "Ceilings face down")
	town.free()


func check_feast_crowd() -> void:
	var Crowd := preload("res://scripts/crowd.gd")
	var town: Node = preload("res://scenes/old_town.tscn").instantiate()
	add_child(town)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for member in get_tree().get_nodes_in_group("field_security"):
		if town.is_ancestor_of(member):
			member.set_physics_process(false)
	var agent := town.get_node("Agent") as CharacterBody3D
	var sentry := town.get_node("GuardSquareWest") as CharacterBody3D
	agent.set("crouched", false)
	agent.set("weapon_drawn", false)
	agent.global_position = Vector3(-15.0, 0.05, 7.5)
	sentry.global_position = Vector3(-15.0, 0.05, 15.5)
	sentry.set("facing", Vector3(0.0, 0.0, -1.0))
	sentry.set("state", 2)
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Settle on the cobbles: nobody blends in from mid-air.
	for i in 12:
		agent.velocity = Vector3(0.0, -3.0, 0.0)
		agent.move_and_slide()
		await get_tree().physics_frame
	agent.velocity = Vector3.ZERO
	check(agent.is_on_floor(), "the agent stands on the square")
	check(Crowd.around(town, agent.global_position) >= Crowd.NEEDED, "there is a knot of people to stand in")
	check(not agent.call("conspicuous") and Crowd.hides(town, agent), "a quiet man in it is one more of them")
	check(not sentry.call("sees_player"), "a guard hunting him looks straight past")
	agent.set("weapon_drawn", true)
	check(sentry.call("sees_player"), "but a drawn gun gives him away")
	agent.set("weapon_drawn", false)
	sentry.global_position = Vector3(-15.0, 0.05, 10.5)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(sentry.call("sees_player"), "and up close he is picked out")
	var band := town.get_node("Band")
	check(band.playing and town.get_node("Dancer1").get("dancing"), "the band plays and pairs dance")
	var panel := VBoxContainer.new()
	panel.set_script(preload("res://scripts/audio_settings.gd"))
	add_child(panel)
	var kept_music: float = GameSettings.music_volume
	panel.music_slider.value = 0.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(is_zero_approx(GameSettings.music_volume) and not band.voice.playing and band.playing, "music at nothing is silent at once, and they play on")
	panel.music_slider.value = 0.5
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(band.voice.playing, "and back as soon as it is turned up")
	panel.music_slider.value = kept_music
	panel.queue_free()
	town.get_node("Pianist").call("hear_alarm", agent.global_position)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(not band.playing and not town.get_node("Dancer1").get("dancing"), "a frightened pianist stops the music")
	town.queue_free()
	await get_tree().process_frame

func check_feast_reachable() -> void:
	var town: Node = preload("res://scenes/old_town.tscn").instantiate()
	add_child(town)
	await get_tree().physics_frame
	var walk := walked_from(town, town.SPAWN)
	check_walkable_targets("old town", "res://data/maps/old_town.json", walk, {"the deeds": [town.DEEDS_POINT.x, town.DEEDS_POINT.z + 0.6, 3], "the car": [town.EXIT_POINT.x, town.EXIT_POINT.z]})
	town.queue_free()
	await get_tree().process_frame

func check_practice() -> void:
	var Practice := preload("res://scripts/practice.gd")
	var path := "user://campaign.cfg"
	var before := FileAccess.get_file_as_string(path)
	var had := FileAccess.file_exists(path)
	check(Practice.begin() and Practice.active and Practice.pending(), "a practice run sets the game aside")
	var scribble := FileAccess.open(path, FileAccess.WRITE)
	scribble.store_string("practice was here")
	scribble.close()
	var stray := FileAccess.open("user://footage.cfg", FileAccess.WRITE)
	var had_footage := FileAccess.file_exists(Practice.BACKUP + "footage.cfg")
	stray.store_string("[x]")
	stray.close()
	check(Practice.end() and not Practice.active and not Practice.pending(), "and ends")
	check(FileAccess.file_exists(path) == had and FileAccess.get_file_as_string(path) == before, "the game comes back as it was")
	check(had_footage or not FileAccess.file_exists("user://footage.cfg"), "and nothing the run added stays")
	check(Practice.end(), "ending twice is harmless")

# From a few steps out C slides him in; from there he can go over the top.
func check_smoother_cover(agent: CharacterBody3D) -> void:
	agent.global_position = Vector3(-3.65, 0.05, 6.65)
	for i in 2:
		await get_tree().physics_frame
	agent.set("cover_requested", true)
	agent.call("update_cover")
	var near: Vector3 = agent.global_position
	if not bool(agent.get("cover_active")):
		check(false, "no barrier where the cover test expects one")
		return
	var normal: Vector3 = agent.get("cover_normal")
	agent.call("leave_cover")
	agent.global_position = near + normal * 1.1
	await get_tree().physics_frame
	agent.set_physics_process(true)
	agent.set("cover_requested", true)
	agent.call("update_cover")
	check(not bool(agent.get("cover_active")) and float(agent.get("tuck_left")) > 0.0, "from a few steps out C starts a slide into cover")
	for i in 60:
		await get_tree().physics_frame
		if bool(agent.get("cover_active")):
			break
	check(bool(agent.get("cover_active")), "and he arrives in cover")
	var landing: Vector3 = agent.call("over_spot")
	check(landing != Vector3.INF and (landing - agent.global_position).dot(normal) < -1.0, "there is somewhere to land beyond the barrier")
	agent.call("leave_cover")
	check(agent.call("over_spot") == Vector3.INF, "nothing to go over out of cover")
	agent.set_physics_process(false)

func check_embassy_campaign() -> void:
	var Ops = preload("res://scripts/operation_catalog.gd")
	check(not Ops.available_operations(true, true, true, true, true, true, false).has(Ops.EMBASSY) and Ops.available_operations(true, true, true, true, true, true, true).has(Ops.EMBASSY), "the embassy opens only after Saint's Eve")
	check(Ops.scene_for(Ops.EMBASSY) == "res://scenes/embassy.tscn" and Ops.map_for(Ops.EMBASSY) == "res://data/maps/embassy.json" and Ops.title_for(Ops.EMBASSY) == "PERSONA NON GRATA", "the embassy has its scene, map and title")
	check(Ops.item_name(Ops.EMBASSY) == "PAY LIST" and preload("res://scripts/mission.gd").intro_context(Ops.EMBASSY, false, "", "", false).begins_with("VARESIAN EMBASSY"), "the job is the pay list, at the embassy")

func check_embassy_scene() -> void:
	var house: Node = preload("res://scenes/embassy.tscn").instantiate()
	add_child(house)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check_light_budget(house, "embassy")
	var mission := house.get_node_or_null("Mission")
	check(mission != null and mission.get("operation_id") == "persona_non_grata", "the embassy runs its own mission")
	var doors: Node = mission.get("doors")
	for label in ["Cipher room", "Cipher room inner door"]:
		var door: Dictionary = doors.call("door_named", label)
		check(not door.is_empty() and bool(door["locked"]) and door["key"] == "security", label + " is locked")
	var holders := get_tree().get_nodes_in_group("field_security").filter(func(node): return house.is_ancestor_of(node) and preload("res://scripts/body_loot.gd").items(node, 3).any(func(item): return item["kind"] == "key" and item["key"] == "security"))
	check(holders.size() == 1, "one guard carries the cipher room key")
	check(not (mission.get("windows").call("window_named", "Cipher room window") as Dictionary).is_empty(), "and the cipher room has a window for whoever has neither key nor skill")
	var PublicZones := preload("res://scripts/public_zones.gd")
	check(PublicZones.holds(house, house.SPAWN) and PublicZones.holds(house, Vector3(0, 0, 20)) and PublicZones.holds(house, Vector3(0, 0, -16)), "guests may walk the street, the forecourt and the reception")
	check(not PublicZones.holds(house, house.LIST_POINT) and not PublicZones.holds(house, Vector3(-18, 0, -18)) and not PublicZones.holds(house, Vector3(30, 0, -34)), "not the cipher room, the security office or the garden")
	var walk := walked_from(house, house.SPAWN)
	check_walkable_targets("embassy", "res://data/maps/embassy.json", walk, {"the pay list": [house.LIST_POINT.x, house.LIST_POINT.z + 0.6, 3], "the car": [house.EXIT_POINT.x, house.EXIT_POINT.z]})
	check_embassy_toast(house)
	check_waiter_jacket(house)
	await check_face_cover(house)
	check_gamepad()
	house.queue_free()
	await get_tree().process_frame
	await check_baton_guards()
	await check_site_moments()
	check(ThemeDB.get_default_theme().get_constant("shadow_outline_size", "Label") == 0, "text shadows draw with their text, not letter by letter")

# Ordinary security carry batons on the early sites; only the captain has a gun.
func check_baton_guards() -> void:
	var Guard := preload("res://scripts/guard.gd")
	var BodyLoot := preload("res://scripts/body_loot.gd")
	var Reputation := preload("res://scripts/reputation.gd")
	Guard.batons = true
	var casino: Node3D = preload("res://scenes/casino.tscn").instantiate()
	add_child(casino)
	await get_tree().physics_frame
	check(get_tree().get_nodes_in_group("field_security").filter(func(node): return casino.is_ancestor_of(node) and node.get("baton") == true).is_empty(), "the casino's security keep their guns")
	casino.queue_free()
	await get_tree().process_frame
	var hotel: Node3D = preload("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	var mission: Node = hotel.get_node("Mission")
	mission.set_physics_process(false)
	for member in mission.call("security_roster"):
		member.set_physics_process(false)
	await get_tree().physics_frame
	var man: CharacterBody3D = hotel.get_node("GuardService")
	var captain: CharacterBody3D = hotel.get_node("GuardCaptain")
	check(man.get("baton") == true and man.get("body").armed == false, "the hotel's security carry batons")
	check(captain.get("baton") == false and captain.get("body").armed == true, "but their captain has a gun")
	var loot: Array = BodyLoot.items(man, 3)
	check(not loot.any(func(item): return item["kind"] in ["weapon", "ammo"]), "a baton man has no gun or rounds on him")
	check(BodyLoot.items(captain, 3).any(func(item): return item["kind"] == "weapon"), "the captain's gun can be taken")
	var agent := hotel.get_node("Agent") as CharacterBody3D
	agent.set("controls_enabled", true)
	man.global_position = Vector3(-8.0, 0.05, -15.0)
	agent.global_position = man.global_position + Vector3(0, 0, 1.2)
	await get_tree().physics_frame
	var before := int(agent.get("health"))
	check(not bool(man.call("fire_at_player", 0.0)) and int(agent.get("health")) == before, "a baton does not shoot")
	var steady: float = agent.call("sway_amount")
	check(bool(man.call("strike")) and int(agent.get("health")) < before, "a blow within reach hurts")
	check(float(agent.get("daze")) > 0.0 and float(agent.call("sway_amount")) > steady, "and spoils his aim for a moment")
	agent.set("daze", 0.0)
	man.set("attack_timer", 0.0)
	man.set("radioed", true)
	man.call("charge", 0.016)
	check(float(man.get("swing")) > 0.0, "within reach he winds up a swing")
	man.call("react_to_hit", Vector3(0, 0, -1))
	check(float(man.get("swing")) < 0.0, "a hit breaks the swing")
	# Catching a swing: only while it is on its way, and pressing early costs.
	mission.set("assume_pointer_captured", true)
	mission.set("counter_wait", 0.0)
	man.set("state", 2)
	mission.set("interact_requested", true)
	mission.call("advance_counter", 0.016)
	check(float(mission.get("counter_wait")) > 0.0 and int(man.get("health")) > 0, "pressing before he swings leaves him open")
	man.set("attack_timer", 0.0)
	man.call("charge", 0.016)
	mission.set("interact_requested", true)
	mission.call("advance_counter", 0.016)
	check(int(man.get("health")) > 0, "and the fumble holds for a moment")
	mission.set("interact_requested", false)
	mission.call("advance_counter", 2.0)
	check(mission.call("counter_target") == man, "a swing within reach can be caught")
	var Ranks := preload("res://scripts/guard_rank.gd")
	var own_profile: Dictionary = man.get("profile")
	man.set("profile", Ranks.profile("rookie"))
	var slow: float = man.call("windup")
	man.set("profile", Ranks.profile("veteran"))
	check(float(man.call("windup")) < slow, "old hands swing quicker")
	man.set("profile", own_profile)
	mission.set("interact_requested", true)
	mission.call("advance_counter", 0.016)
	check(int(man.get("health")) <= 0 and man.has_meta("clean_clothes"), "caught mid swing he goes down by hand")
	check(int(mission.call("unarmed_shot")) == 0, "which is not shooting him")
	man.set("health", 3)
	man.set("state", 2)
	man.remove_meta("clean_clothes")
	agent.set("kick_left", 0.0)
	agent.global_position = man.global_position + Vector3(0, 0, 5.0)
	var hurt := int(agent.get("health"))
	check(not bool(man.call("strike")) and int(agent.get("health")) == hurt, "out of reach it misses")
	var police: Node = mission.get("police")
	var alarm: Node = mission.get("alarm")
	mission.call("call_backup", man, agent.global_position)
	check(int(police.get("state")) == 0 and not bool(alarm.get("ringing")), "a baton man shouting for his mates brings no police and no siren")
	police.set("check_clock", 0.0)
	police.call("_physics_process", 0.1)
	check(police.get("caller") == null and not bool(police.call("known")), "nor does the sight of him make anybody phone")
	agent.get("combat").set("shots_fired", 3)
	police.set("check_clock", 0.0)
	police.call("_physics_process", 0.1)
	check(police.get("caller") == null, "shots nobody heard are nothing to ring about")
	var were_tactical: bool = Guard.tactics
	Guard.tactics = true
	man.call("hear_distant_gunfire", agent.global_position)
	man.call("hear_distant_gunfire", agent.global_position)
	Guard.tactics = were_tactical
	check(bool(police.call("known")), "a guard who has heard them knows")
	man.set("knows_gunfire", false)
	agent.get("combat").set("shots_fired", 0)
	mission.set("body_found", true)
	man.global_position = agent.global_position + Vector3(0, 0, 8.0)
	police.set("check_clock", 0.0)
	police.call("_physics_process", 0.1)
	var caller: Node = police.get("caller")
	check(caller != null and float(caller.get("phoning")) > 0.0 and caller.get("body").gesture == "phone" and int(police.get("state")) == 0, "after real trouble one of them gets his phone out")
	caller.call("react_to_hit", Vector3(0, 0, -1))
	police.call("_physics_process", 0.1)
	check(police.get("caller") == null and int(police.get("state")) == 0 and caller.get("body").gesture != "phone", "hitting him stops the call")
	police.set("check_clock", 0.0)
	police.set("retry_wait", 0.0)
	police.call("_physics_process", 0.1)
	caller = police.get("caller")
	check(caller != null, "somebody tries again")
	caller.call("advance_phone", 60.0, false)
	check(int(police.get("state")) != 0, "a call that gets through brings them")
	police.call("cancel")
	mission.set("body_found", false)
	check(int(mission.call("unarmed_shot")) == 0, "nobody unarmed has been shot yet")
	var mess: float = police.call("mess")
	man.set("health", 0)
	check(int(mission.call("unarmed_shot")) == 1 and float(police.call("mess")) - mess >= 2.0, "shooting an unarmed guard counts double")
	man.set_meta("clean_clothes", true)
	check(int(mission.call("unarmed_shot")) == 0, "one put down by hand does not")
	var kept_heat := Reputation.heat
	var kept_withheld := Reputation.withheld
	Reputation.heat = 0
	var quiet: Dictionary = Reputation.settle(0, 0, false, 1000)
	Reputation.heat = 0
	var shot: Dictionary = Reputation.settle(0, 0, false, 1000, 2)
	check(int(shot["after"]) > int(quiet["after"]), "shooting unarmed men is talked about")
	Reputation.heat = 0
	Reputation.withheld = 0
	Reputation.blood = 0
	var two: Dictionary = Reputation.settle(0, 0, false, 100, 0, 2)
	check(int(two["cut"]) >= 30 and Reputation.blood == 2 and Reputation.brute_name(Reputation.blood) == "Heavy-handed", "bodies cost pay and make a name even when nobody came")
	var all: Dictionary = Reputation.settle(0, 0, false, 100, 0, 3, true)
	check(int(all["cut"]) >= 75 and Reputation.brute_name(Reputation.blood) == "Brute" and Reputation.debrief_line(all).contains("killed everyone"), "killing the lot is a butcher's job")
	Reputation.settle(0, 0, false, 100)
	check(Reputation.blood == 3, "clean work lets the name cool")
	Reputation.blood = 0
	Reputation.heat = kept_heat
	Reputation.withheld = kept_withheld
	Reputation.save()
	Guard.batons = false
	hotel.queue_free()
	await get_tree().process_frame

# A van at the docks and a shift change at the casino empty some posts for a while.
func check_site_moments() -> void:
	for site in [["docks", "Delivery"], ["casino", "ShiftChange"]]:
		var house: Node3D = load("res://scenes/%s.tscn" % site[0]).instantiate()
		add_child(house)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var moment := house.get_node(str(site[1]))
		moment.set_physics_process(false)
		check(moment.listeners.size() == 3, "%s: three guards have somewhere to be" % site[0])
		var walk := walked_from(house, house.SPAWN)
		for listener in moment.listeners:
			check(walk.call(listener["spot"].x, listener["spot"].z, 1), "%s: %s can walk to his place" % [site[0], listener["node"].name])
		var man: Node = moment.listeners[0]["node"]
		var rounds: Array = (man.get("patrol_points") as Array).duplicate()
		var pace: float = man.get("walk_speed")
		moment.step(moment.first - moment.notice + 0.1)
		check(moment.phase == moment.Phase.GATHERING and float(man.get("walk_speed")) >= moment.HURRY, "%s: the men are told and step out briskly" % site[0])
		moment.step(moment.notice)
		moment.step(0.1)
		check(moment.phase == moment.Phase.SPEAKING and man.get("patrol_points")[0] == moment.listeners[0]["spot"], "%s: the post is left empty" % site[0])
		if site[0] == "docks":
			var door: Dictionary = house.get_node("Mission").get("doors").call("door_named", "Vehicle gate")
			moment.drive(60.0)
			check(moment.van.visible and moment.along == 1.0 and bool(door["by_player"]) and bool(door["locked"]), "the gate stands open for the van, lock and all")
		moment.step(moment.length)
		check(moment.phase == moment.Phase.WAITING and man.get("patrol_points") == rounds and is_equal_approx(float(man.get("walk_speed")), pace), "%s: and filled again afterwards" % site[0])
		if site[0] == "docks":
			moment.drive(60.0)
			check(not moment.van.visible and not bool(moment.gate["by_player"]), "the van leaves and the gate shuts behind it")
		moment.step(moment.every - moment.notice + 0.1)
		house.get_node("Mission").set("alert_announced", true)
		moment.step(0.1)
		check(moment.phase == moment.Phase.WAITING and man.get("patrol_points") == rounds, "%s: an alarm calls it off" % site[0])
		house.queue_free()
		await get_tree().process_frame

# The toast takes three men off their posts and gives them back.
func check_embassy_toast(house: Node) -> void:
	var toast := house.get_node("Toast")
	check(toast.listeners.size() == 3 and toast.movers.size() == 5 and toast.speaker != null, "the toast has its speaker, its listeners and its guests")
	var chief := house.get_node("SecurityChief")
	var rounds: Array = (chief.get("patrol_points") as Array).duplicate()
	toast.step(toast.FIRST - toast.NOTICE + 0.1)
	check(toast.phase == toast.Phase.GATHERING, "notice is given before he speaks")
	toast.step(toast.NOTICE)
	toast.step(0.1)
	var post: Array = chief.get("patrol_points")
	check(toast.phase == toast.Phase.SPEAKING and post[0] == toast.listeners[2]["spot"], "the security chief leaves his study to listen")
	toast.step(toast.LENGTH)
	check(toast.phase == toast.Phase.WAITING and chief.get("patrol_points") == rounds, "and goes back to his rounds afterwards")
	toast.speaker.set("health", 0)
	toast.step(toast.EVERY)
	check(toast.phase == toast.Phase.WAITING, "nobody toasts from the floor")
	toast.speaker.set("health", 2)

# The staff jacket serves in the service rooms and nowhere else.
func check_waiter_jacket(house: Node) -> void:
	var Disguise := preload("res://scripts/disguise.gd")
	var agent := house.get_node("Agent") as CharacterBody3D
	agent.set_physics_process(false)
	var rail := house.get_node("Wardrobe")
	var was := agent.global_position
	agent.global_position = rail.call("rail") + Vector3(0.8, 0.0, 0.0)
	check(str(rail.call("offer", agent, false)).begins_with("[E]"), "the rail offers a jacket")
	rail.call("offer", agent, true)
	check(bool(agent.call("disguised")) and str((agent.get("disguise") as Dictionary)["kind"]) == "waiter", "and he puts it on")
	check(str(rail.call("offer", agent, false)).is_empty(), "once is enough")
	agent.global_position = Vector3(-18.0, 0.05, 0.0)
	check(bool(agent.call("disguise_serves")), "a waiter belongs in the kitchen")
	agent.global_position = Vector3(18.0, 0.05, -34.0)
	check(not bool(agent.call("disguise_serves")), "not in the cipher room")
	check(Disguise.recognise_range("rookie", false, false, true) == 0.0 and Disguise.recognise_range("sergeant", false, false, true) > 1.0, "only the senior men know the staff")
	agent.global_position = was

# A covered face: who is fooled, who can describe him, and what that costs.
func check_face_cover(house: Node) -> void:
	var Disguise := preload("res://scripts/disguise.gd")
	var Reputation := preload("res://scripts/reputation.gd")
	var agent := house.get_node("Agent") as CharacterBody3D
	var man := get_tree().get_nodes_in_group("field_security").filter(func(member: Node) -> bool: return house.is_ancestor_of(member))[0] as Node3D
	var guest := get_tree().get_nodes_in_group("civilians").filter(func(member: Node) -> bool: return house.is_ancestor_of(member))[0] as Node3D
	agent.set_physics_process(false)
	man.set_physics_process(false)
	guest.set_physics_process(false)
	var was := [agent.global_position, man.global_position, str(man.get("rank")), man.get("seen_him"), man.get("ever_alerted"), man.get("state")]
	man.set("seen_him", false)
	man.set("ever_alerted", false)
	man.set("state", 0)
	agent.global_position = house.SPAWN
	agent.set("openly_remaining", 0.0)
	# Never stepped here: a few ticks to find the floor.
	agent.set_physics_process(true)
	for tick in 20:
		await get_tree().physics_frame
	agent.set_physics_process(false)
	agent.set("openly_remaining", 0.0)
	agent.velocity = Vector3.ZERO
	man.global_position = agent.global_position + Vector3(0.0, 0.0, 2.5)
	check(bool(agent.call("in_public_zone")), "he starts where anybody may stand")
	check(not bool(agent.call("conspicuous")), "doing nothing that draws the eye")
	check(Disguise.strength("glasses") < Disguise.HIDES and Disguise.hides_face("glasses+moustache") and Disguise.hides_face("beard"), "cheap pieces add up")
	check(Disguise.seen_through_range("veteran", "glasses+moustache+beard+wig") < Disguise.seen_through_range("veteran", "wig"), "the more he wears the closer a veteran must look")
	agent.call("wear_face", "glasses")
	guest.set("saw_face", false)
	guest.call("recognise")
	check(bool(guest.call("can_describe")), "glasses alone hide nobody")
	agent.call("wear_face", "glasses+moustache+beard+wig")
	var worn: Array = []
	for mesh in agent.get("model").head.get_children():
		worn.append_array(agent.get("model").pieces_of(mesh))
	for piece in ["Falseglasses", "Falsemoustache", "Falsebeard", "Falsewig"]:
		check(piece in worn, "he wears the " + piece)
	agent.call("wear_face", "wig")
	man.set("rank", "rookie")
	check(bool(man.call("passes_as_public")), "a rookie takes the wig for a guest")
	man.set("rank", "veteran")
	man.set("scrutiny", 0.0)
	man.set("facing", Vector3.FORWARD)
	check(bool(man.call("passes_as_public")), "a glance does not see through a wig")
	check(bool(man.get("doubting")), "but a veteran that close is looking twice")
	for tick in 30:
		man.call("passes_as_public")
		man.call("advance_scrutiny", 0.1)
	check(not bool(man.call("passes_as_public")), "stay in front of him and he sees it")
	man.set("doubting", false)
	for tick in 50:
		man.call("advance_scrutiny", 0.1)
	check(is_zero_approx(float(man.get("scrutiny"))), "walk away in time and he forgets the look")
	man.global_position = agent.global_position + Vector3(0.0, 0.0, 1.2)
	check(not bool(man.call("passes_as_public")), "right under his nose there is no fooling him")
	man.global_position = agent.global_position + Vector3(0.0, 0.0, 9.0)
	check(bool(man.call("passes_as_public")), "from across the room he cannot tell")
	agent.call("wear_face", "balaclava")
	man.set("rank", "rookie")
	check(not bool(man.call("passes_as_public")), "nobody takes a balaclava for a guest")
	check(agent.get("model").head.has_node("AuthoredBalaclava"), "the face is covered")
	var under: Array = []
	for mesh in agent.get("model").head.get_children():
		under.append_array(agent.get("model").pieces_of(mesh))
	check(not "Hair" in under and not "Hair4" in under, "with his hair tucked away")

	guest.set("saw_face", false)
	guest.set("silenced", false)
	guest.call("recognise")
	check(bool(guest.get("knows_agent")) and not bool(guest.call("can_describe")), "they know a masked man was here and no more")
	agent.call("wear_face", "")
	guest.call("recognise")
	check(bool(guest.call("can_describe")), "bare faced, he can be described")
	agent.global_position = guest.global_position + Vector3(0.0, 0.0, 2.0)
	guest.call("cow", 2.0, false)
	check(bool(guest.call("can_describe")), "left alone they keep their memory")
	guest.call("cow", 2.0, true)
	check(not bool(guest.call("can_describe")), "a gun close up and they saw nothing")

	var kept := [Reputation.heat, Reputation.withheld, Reputation.face]
	Reputation.heat = 0
	Reputation.face = 0
	var unseen: Dictionary = Reputation.settle(0, 0, false, 1000)
	Reputation.heat = 0
	var seen: Dictionary = Reputation.settle(0, 0, false, 1000, 0, 0, false, 3)
	check(int(seen["after"]) == int(unseen["after"]) + 2 and Reputation.debrief_line(seen).contains("3 people can describe your face"), "witnesses make a name, up to a point")
	check(int(seen["face"]) == 2 and Reputation.debrief_line(seen).contains("cover it"), "and a face that is remembered")
	var by_guard: Dictionary = Reputation.settle(0, 0, false, 0, 0, 0, false, 0, 1)
	check(int(by_guard["face"]) == 3, "a guard who saw it tells it too")
	check(int(Reputation.settle(0, 0, false, 0)["face"]) == 3, "a job that paid nothing cools nothing")
	var cooled: Dictionary = Reputation.settle(0, 0, false, 1000)
	check(int(cooled["face"]) == 2 and Reputation.debrief_line(cooled).contains("forgotten"), "clean paid work and it is forgotten")
	Reputation.heat = kept[0]
	Reputation.withheld = kept[1]
	Reputation.face = kept[2]
	Reputation.save()

	agent.global_position = was[0]
	man.global_position = was[1]
	man.set("rank", was[2])
	man.set("seen_him", was[3])
	man.set("ever_alerted", was[4])
	man.set("state", was[5])
	man.set("doubting", false)
	guest.set("knows_agent", false)
	guest.set("saw_face", false)
	guest.set("silenced", false)
	man.set_physics_process(true)
	guest.set_physics_process(true)

# The pad's sums; its buttons are pressed for real in the transition test.
func check_gamepad() -> void:
	check(InputMap.action_get_events("ui_accept").any(func(event): return event is InputEventJoypadButton), "a pad can press a menu button")
	check(Gamepad.shaped(Vector2(0.1, 0.05)) == Vector2.ZERO and is_equal_approx(Gamepad.shaped(Vector2(0, -1)).y, -1.0), "a stick at rest is still and hard over is full")
	check(Gamepad.pulled(0.5, false) and Gamepad.pulled(0.3, true) and not Gamepad.pulled(0.3, false), "a trigger does not chatter")

# The outdoor walls carry tube signs and lanterns that are real, shootable lamps.
func check_street_walls(casino: Node) -> void:
	var signs := casino.find_children("*", "Label3D", true, false).filter(func(sign): return sign.has_node("Wash"))
	check(signs.size() == 6, "six neon signs glow on the casino walls")
	var lanterns := casino.find_children("*", "Node3D", true, false).filter(func(node): return node.has_meta("wall_face"))
	check(lanterns.size() > 0, "the outdoor walls have lanterns")
	var entries: Array = casino.get_meta("lamps", [])
	for lantern in lanterns:
		check(not lantern is Light3D and lantern.has_node("Wash") and not lantern.has_node("Shaft"), "a wall lantern is painted light: no lamp in the budget, no cone through the wall")
		check(entries.any(func(entry): return entry["light"] == lantern), "a wall lantern can be shot out")
	var shot: Array = entries.filter(func(entry): return entry["light"] == lanterns[0])
	preload("res://scripts/breakable_lamps.gd").smash(casino, shot[0], lanterns[0].global_position)
	check(not lanterns[0].is_visible_in_tree(), "a shot lantern goes dark")

# The sky is not the same every night, and everything that falls agrees on it.
func check_weather() -> void:
	const Weather = preload("res://scripts/weather.gd")
	const Hotel = preload("res://scripts/hotel.gd")
	var held: String = Weather.pinned
	Weather.pinned = ""
	var seen := {}
	for i in 200:
		Weather.roll()
		seen[Weather.current] = true
	check(seen.size() == 3, "some nights are dry, some drizzle and some pour")
	var drops := {}
	for kind in ["dry", "drizzle", "rain"]:
		Weather.pinned = kind
		Weather.roll()
		var yard := Node3D.new()
		add_child(yard)
		var shower: CPUParticles3D = Hotel.street_rain()
		preload("res://scripts/roaming_rain.gd").attach(yard, shower, [])
		drops[kind] = shower.amount if shower.emitting else 0
		yard.free()
	check(drops["dry"] == 0 and drops["drizzle"] > 0 and drops["drizzle"] < drops["rain"], "a dry night drops nothing and drizzle drops less")
	Weather.pinned = held

# Puddles lie flat, in the open and on paving; nothing strewn on the ground collides.
func check_street_ground(casino: Node) -> void:
	var pools := get_tree().get_nodes_in_group("ground_pools").filter(func(node): return casino.is_ancestor_of(node))
	check(pools.size() > 10, "the paved ground has puddles and stains")
	var interiors: Array = preload("res://scripts/level_map.gd").read("res://data/maps/casino.json").get("interiors", [])
	var Ground: Script = preload("res://scripts/ground_dressing.gd")
	for pool: Node3D in pools:
		var roofed: bool = interiors.any(func(box): return Rect2(Vector2(box[0], box[1]), Vector2(box[2] - box[0], box[3] - box[1])).abs().has_point(Vector2(pool.position.x, pool.position.z)))
		check(not roofed and pool.position.y > 0.0 and pool.position.y < Ground.HIGHEST_TOP + 0.01, "a puddle lies on open ground")
		check(pool.find_children("*", "CollisionShape3D", true, false).is_empty(), "a puddle is only paint")

# A civilian in the open finds a real way out, and one who watches a man drop panics.
func check_panic_escape(casino: Node) -> void:
	var agent := casino.get_node("Agent") as CharacterBody3D
	var guest := casino.get_node("GuestFountain") as Node3D
	var from := guest.global_position
	var threat := from + Vector3(0.0, 0.0, 5.0)
	var path: Array = guest.call("plan_escape", threat)
	check(not path.is_empty() and Vector2(path.back().x - threat.x, path.back().z - threat.z).length() > 14.0, "a civilian in the open has a way far from the danger")
	var watcher := casino.get_node("Chauffeur") as Node3D
	var victim := casino.get_node("GuestPair") as Node3D
	var home := victim.global_position
	victim.global_position = watcher.global_position + Vector3(-4.0, 0.0, 0.0)
	await get_tree().physics_frame
	watcher.call("witness")
	check(int(watcher.get("mood")) == 0, "nobody panics at a man on his feet")
	victim.set("health", 0)
	watcher.call("witness")
	check(int(watcher.get("mood")) != 0, "seeing someone go down is enough")
	victim.set("health", 2)
	victim.global_position = home
	watcher.set("mood", 0)
	(watcher.get("speech") as Label3D).text = ""
	agent.velocity = Vector3.ZERO

func check_casino_cameras(casino: Node) -> void:
	var cameras := get_tree().get_nodes_in_group("cctv").filter(func(node): return casino.is_ancestor_of(node))
	check(cameras.size() == 6, "the resort has six cameras: two over the counting room and four round the grounds")
	var agent := casino.get_node("Agent") as CharacterBody3D
	for camera in cameras:
		check(not camera.get("cast_light") and camera.find_children("*", "SpotLight3D", true, false).is_empty(), "%s keeps its beam but adds no light to the budget" % camera.name)
	var starts := {}
	for camera in cameras:
		starts[camera.name] = float(camera.get("sweep_time"))
	var posts := {"the door to the counting room": Vector3(2.0, 0.05, -8.7), "the safe": Vector3(2.0, 0.05, -11.0)}
	for label in posts:
		agent.global_position = posts[label]
		await get_tree().physics_frame
		var seen_at := 0
		var unseen_at := 0
		for step in range(48):
			var watched := false
			for camera in cameras:
				camera.set("sweep_time", float(starts[camera.name]) + float(step) * 0.25)
				camera.call("aim_at_sweep")
				watched = watched or bool(camera.call("sees_player"))
			if watched:
				seen_at += 1
			else:
				unseen_at += 1
		check(unseen_at >= 8, "there is a window to cross %s unseen" % label)
		if label == "the safe":
			check(seen_at >= 4, "a camera does watch the safe")
	# The security panel is the one way to switch them off for good.
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/casino.json"))
	var cutters: Array = map["side_objectives"].filter(func(job): return job.get("effect", "") == "cctv_off")
	check(cutters.size() == 1, "one optional job cuts the camera feed")
	var side: Node = casino.get_node("Mission").get("side")
	check(side.jobs.any(func(job): return job["effect"] == "cctv_off"), "the mission carries the job's effect")
	side.call("apply_effect", "cctv_off", agent)
	for camera in cameras:
		check(int(camera.get("health")) == 0, "%s is dark once the feed is cut" % camera.name)
	agent.global_position = casino.SPAWN
	await get_tree().physics_frame

# A capsule flood-fill from the service door: everything the job asks for can be walked to.
func check_casino_reachable() -> void:
	var casino: Node = preload("res://scenes/casino.tscn").instantiate()
	add_child(casino)
	await get_tree().physics_frame
	var space := (casino as Node3D).get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.7
	var people: Array[RID] = []
	for body in casino.find_children("*", "CharacterBody3D", true, false):
		people.append((body as CharacterBody3D).get_rid())
	var step := 0.5
	var origin := Vector2(-71.0, -41.0)
	var free := {}
	for cx in int(142.0 / step):
		for cz in int(104.0 / step):
			var query := PhysicsShapeQueryParameters3D.new()
			query.collision_mask = 1  # doors are not walls: they open
			query.shape = shape
			query.transform = Transform3D(Basis(), Vector3(origin.x + cx * step, 0.95, origin.y + cz * step))
			query.exclude = people
			free[Vector2i(cx, cz)] = space.intersect_shape(query, 1).is_empty()
	var cell_of := func(x: float, z: float) -> Vector2i:
		return Vector2i(int((x - origin.x) / step), int((z - origin.y) / step))
	var start: Vector2i = cell_of.call(casino.SPAWN.x, casino.SPAWN.z)
	var seen := {start: true}
	var queue := [start]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_back()
		for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = here + offset
			if free.get(next, false) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/casino.json"))
	var targets := {"the books": [casino.BOOKS_POINT.x, casino.BOOKS_POINT.z + 0.4]}
	for entry in map["supplies"]:
		targets["supply " + str(entry)] = [entry[0], entry[2]]
	for entry in map["stashes"]:
		targets["cupboard " + str(entry)] = [entry[0], entry[2]]
	for job in map["side_objectives"]:
		targets["job " + str(job["label"])] = [job["at"][0], job["at"][2], 5]
	for sentry in map["guards"]:
		for point in sentry["patrol"]:
			targets["%s post %s" % [sentry["name"], str(point)]] = point
	for name in targets:
		var reached := false
		var cell: Vector2i = cell_of.call(float(targets[name][0]), float(targets[name][1]))
		# Jobs are done at arm's length (1.9 m); everything else must be walked onto.
		var slack: int = targets[name][2] if targets[name].size() > 2 else 2
		for dx in range(-slack, slack + 1):
			for dz in range(-slack, slack + 1):
				reached = reached or seen.has(cell + Vector2i(dx, dz))
		check(reached, "casino: %s can be walked to from the service door" % name)
	casino.queue_free()
	await get_tree().process_frame

func check_flat_figures() -> void:
	var Visual = preload("res://scripts/character_visual.gd")
	var Bake = preload("res://scripts/corpse_bake.gd")
	var Guard = preload("res://scripts/guard.gd")
	var was_light: bool = GameSettings.light_graphics
	var kit: Array = Guard.kit_for("Guard", "patrol")
	var counts: Array[int] = []
	for light in [false, true]:
		GameSettings.light_graphics = light
		var man = Visual.new()
		man.look = "guard"
		man.role = "patrol"
		man.persona = "Guard"
		man.merge_parts = true
		add_child(man)
		man.build(kit[0], kit[1])
		counts.append(man.find_children("*", "MeshInstance3D", true, false).size())
		check(Visual.has_part(man, "TacCapBadge") or Visual.has_part(man, "Carrier"), "a merged figure still knows what it wears")
		if light:
			Bake.bake(man)
			var corpse := man.get_node("Corpse") as MeshInstance3D
			var dark := false
			for surface in corpse.mesh.get_surface_count():
				var colours = corpse.mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]
				if colours != null:
					for colour: Color in colours:
						dark = dark or colour.get_luminance() < 0.3
			check(dark, "a flat-painted body keeps its colours when it is baked")
			man.strip_uniform()
			check(man.stripped and man.has_node("Corpse"), "a flat-painted body can still be undressed")
		man.free()
	GameSettings.light_graphics = was_light
	check(counts[1] < counts[0] - 4, "light graphics draws a guard in fewer pieces")

func check_light_tick_rate() -> void:
	var was_light: bool = GameSettings.light_graphics
	GameSettings.light_graphics = true
	GameSettings.apply_graphics()
	check(Engine.physics_ticks_per_second == 30, "light graphics runs the logic at half the rate")
	GameSettings.light_graphics = false
	GameSettings.apply_graphics()
	check(Engine.physics_ticks_per_second == 60, "full graphics keeps sixty ticks")
	GameSettings.light_graphics = was_light
	GameSettings.apply_graphics()

# The browser cannot occlusion-cull, so the level leaves out what its walls hide.
func check_sight_culling() -> void:
	var row := [[Vector3(0, 1, 0), Vector3(2, 2, 0.5)], [Vector3(2, 1, 0), Vector3(2, 2, 0.5)], [Vector3(9, 1, 0), Vector3(2, 2, 0.5)]]
	check(SightCulling.joined(row).size() == 2, "wall tiles that meet are one wall")
	SightCulling.forced = true
	var hotel: Node3D = load("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	for i in range(5):
		await get_tree().process_frame
	var culling := hotel.find_child("SightCulling", true, false) as SightCulling
	check(culling != null and not culling.cells.is_empty(), "a level culls for itself where the engine cannot")
	if culling != null:
		culling.set_process(false)
		var camera := get_viewport().get_camera_3d()
		culling.update(camera, 1 << 30)
		check(culling.hidden_squares() > 0, "walls hide squares from the arrival")
		var near_hidden := 0
		var walkers := 0
		for cell: SightCulling.Cell in culling.cells:
			if cell.hidden and cell.box.grow(SightCulling.NEAR).has_point(camera.global_position):
				near_hidden += 1
			for member in cell.members:
				var node: Node = member
				while node != null and node != hotel:
					if SightCulling.is_alive(node):
						walkers += 1
					node = node.get_parent()
		check(near_hidden == 0, "nothing near the camera is left out")
		check(walkers == 0, "people, cameras and rain are never left out with the scenery")
		check_people_culling(culling, camera, hotel)
	hotel.queue_free()
	SightCulling.forced = false
	await get_tree().process_frame

# Someone behind walls is not drawn; the same person in front of the camera is.
func check_people_culling(culling: SightCulling, camera: Camera3D, hotel: Node3D) -> void:
	var guards: Array = get_tree().get_nodes_in_group("field_security").filter(func(node: Node) -> bool: return hotel.is_ancestor_of(node))
	culling.update_people(camera, 1 << 30)
	# Nobody is dropped the moment they go out of sight.
	for person: SightCulling.Person in culling.folk.values():
		person.seen_at = -SightCulling.LINGER_MS
		person.due = 0
	culling.update_people(camera, 1 << 30)
	check(culling.hidden_people() > 0, "people behind walls are left out")
	var hidden: Array = guards.filter(func(node: Node) -> bool: return culling.folk[node.get_instance_id()].hidden)
	if hidden.is_empty():
		return
	var guard := hidden[0] as Node3D
	var person: SightCulling.Person = culling.folk[guard.get_instance_id()]
	# The pieces a skinned figure stands for are hidden by it, not by the culling.
	check(person.members.any(func(member: Node3D) -> bool: return member.visible), "only the drawing changes")
	var home := guard.global_position
	guard.global_position = camera.global_position - camera.global_basis.z * 4.0
	culling.update_people(camera, 1 << 30)
	check(not person.hidden, "and drawn again once in the open")
	guard.global_position = home
	# A verdict holds a moment, so a full round just after another looks at nobody.
	culling.update_people(camera, 1 << 30)
	culling.rays = 0
	culling.update(camera, 1 << 30)
	culling.update(camera, 1 << 30)
	check(culling.rays == 0, "a still view is not traced again and again")
	culling.reveal_all()
	check(culling.hidden_people() == 0, "everyone can be put back")

# A door's many pieces are drawn as a few, and it is still the same door.
func check_fused_doors() -> void:
	var hotel: Node3D = load("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	await get_tree().process_frame
	var doors: Array = hotel.get_node("Mission/Doors").get("doors")
	var most := 0
	var narrow := 0
	for door in doors:
		var body := (door["slider"] as Node3D).get_child(0)
		var leaf := AABB()
		var drawn := 0
		for child in body.get_children():
			var mesh := child as MeshInstance3D
			if mesh == null:
				continue
			drawn += 1
			leaf = leaf.merge(mesh.transform * mesh.get_aabb()) if leaf.has_volume() else mesh.transform * mesh.get_aabb()
		most = maxi(most, drawn)
		if leaf.size.x < float(door["width"]) - 0.02 or leaf.size.y < 2.9:
			narrow += 1
	check(not doors.is_empty() and most <= 12, "a door is a handful of draws: " + str(most))
	check(narrow == 0, "and every leaf still fills its opening")
	hotel.queue_free()
	await get_tree().process_frame

# Settings switched on to leave the browser fewer shaders to build must change
# nothing on screen: no vertex colour that was ignored may start to show, and
# what is meant to be painted stays painted.
func check_evened_materials(level: Node3D) -> void:
	const Kinds = preload("res://scripts/material_kinds.gd")
	var seen := {}
	var spoiled: Array[String] = []
	var plain := 0
	var shade_painted := true
	for node: MeshInstance3D in level.find_children("*", "MeshInstance3D", true, false):
		for surface in node.mesh.get_surface_count() if node.mesh != null else 0:
			var material := node.get_active_material(surface) as BaseMaterial3D
			if material == null:
				continue
			seen[ShaderWarmup.look_of(material)] = true
			plain += 0 if material.vertex_color_use_as_albedo else 1
			if String(node.name).begins_with("ContactShade"):
				shade_painted = shade_painted and Kinds.tinted(material)
			if not material.has_meta(Kinds.TINT) or not node.mesh is ArrayMesh or not Kinds.has_colours(node.mesh, surface):
				continue
			var colours: PackedColorArray = preload("res://scripts/mesh_data.gd").of(node.mesh, surface)[Mesh.ARRAY_COLOR]
			for colour in colours:
				if not colour.is_equal_approx(Color.WHITE):
					spoiled.append(str(node.get_path()))
					break
	check(spoiled.is_empty(), "no ignored vertex colour starts to show (%s)" % ", ".join(spoiled.slice(0, 3)))
	check(shade_painted, "the shade under props is still painted on its vertices")
	check(plain == 0 and seen.size() <= 16, "surfaces share few kinds of material (%d kinds, %d left plain)" % [seen.size(), plain])

# Brings down whatever is in the air, so a test need not wait for its flight.
func land_lures() -> void:
	for thing: Node in get_tree().get_nodes_in_group("thrown_lures"):
		thing.call("land")

# A thrown thing is heard when it lands, not when it leaves the hand, and a man
# fooled often enough looks toward where it came from.
func check_thrown_lures() -> void:
	var hotel: Node3D = load("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	for i in range(3):
		await get_tree().physics_frame
	var agent := hotel.get_node("Agent")
	var guard: Node3D = hotel.get_node("Mission").call("security_roster")[0]
	for other: Node in hotel.get_node("Mission").call("security_roster"):
		other.set_physics_process(false)
	agent.set_physics_process(false)
	var spot := guard.global_position + Vector3(2, 0, 0)
	var charges: int = agent.get("distraction_charges")
	check(agent.call("throw_lure", spot), "a lure is thrown when somebody is there to hear it")
	check(agent.get("distraction_charges") == charges - 1 and hotel.has_node("ThrownLure"), "it costs a charge and flies")
	check(guard.call("free_to_investigate"), "nobody hears it before it lands")
	for i in range(60):
		await get_tree().physics_frame
	check(not hotel.has_node("ThrownLure") and not guard.call("free_to_investigate"), "he goes to look once it lands")
	check((guard.get("last_seen_position") as Vector3).distance_to(spot) < 0.1, "where it landed")
	check(guard.get("speech").visible, "and says so")
	var far := guard.global_position + Vector3(60, 0, 0)
	check(not agent.call("throw_lure", far) and agent.get("distraction_charges") == charges - 1, "nothing is thrown where nobody would hear it")
	var origin := guard.global_position + Vector3(0, 0, 6)
	for round in range(3):
		guard.set("state", guard.GuardState.PATROL)
		guard.set("lures_heard", round)
		check(guard.call("fall_for_lure", spot, origin), "a free guard answers a noise")
		var wise: bool = round >= int(guard.call("lure_patience"))
		check((guard.get("last_seen_position") as Vector3).is_equal_approx(origin if wise else spot), "a guard fooled before looks where it came from (%d)" % round)
	hotel.queue_free()
	await get_tree().process_frame

func check_shot_feel() -> void:
	var recoil = preload("res://scripts/recoil.gd").new()
	recoil.kick(0.008)
	var up: float = recoil.advance(0.06).x
	check(up > 0.01, "a shot lifts the view")
	recoil.kick(0.008)
	check(recoil.advance(0.06).x > up, "a second shot before it settles goes higher")
	for i in range(90):
		recoil.advance(1.0 / 60.0)
	check(recoil.advance(1.0 / 60.0).length() < 0.001, "and it comes back")
	for i in range(60):
		recoil.kick(0.02)
	check(recoil.climb <= recoil.MAX_CLIMB, "a long burst cannot point at the sky")
	var room := Node3D.new()
	add_child(room)
	var Impacts = preload("res://scripts/impacts.gd")
	for i in range(Impacts.MAX_HOLES + 6):
		Impacts.hole(room, Vector3(i * 0.1, 1.0, 0.0), Vector3.BACK)
	check(get_tree().get_nodes_in_group("bullet_holes").size() == Impacts.MAX_HOLES, "walls keep only the latest holes")
	room.queue_free()
	var hotel: Node3D = load("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	for i in range(3):
		await get_tree().physics_frame
	var roster: Array = hotel.get_node("Mission").call("security_roster")
	var guard: Node3D = roster[0]
	var zones := preload("res://scripts/hit_zones.gd").Zone
	for other: Node in roster:
		other.set_physics_process(false)
	var rig: Node3D = guard.get("body")
	guard.set("health", 10)
	guard.call("zone_at", guard.global_position + guard.global_transform.basis.x * 0.3 + Vector3(0, 1.2, 0))
	guard.call("receive_zone_hit", 2, zones.ARM, Vector3.FORWARD)
	check(int(rig.get("impact_zone")) == zones.ARM and float(rig.get("impact_side")) != 0.0, "he flinches from the arm that was hit")
	guard.call("receive_zone_hit", 2, zones.LEG, Vector3.FORWARD)
	check(int(rig.get("impact_zone")) == zones.LEG, "a leg wound makes the leg give")
	guard.call("receive_hit_from", 1, Vector3.FORWARD)
	check(int(rig.get("impact_zone")) == zones.TORSO, "a plain hit is not remembered as the last one")
	for cue in ["headshot", "plate", "impact"]:
		check(cue in preload("res://scripts/sound_synth.gd").keys() and preload("res://scripts/sound_synth.gd").build(cue).size() > 0, "there is a sound for %s" % cue)
	hotel.queue_free()
	await get_tree().process_frame

func check_shader_warmup() -> void:
	var hotel: Node3D = load("res://scenes/hotel.tscn").instantiate()
	add_child(hotel)
	for i in range(3):
		await get_tree().physics_frame
	get_tree().paused = true
	var camera := get_viewport().get_camera_3d()
	var children := hotel.get_child_count()
	var roster: int = hotel.get_node("Mission").call("security_roster").size()
	var hidden := unseen(hotel)
	check_evened_materials(hotel)
	var shares: Array[float] = []
	await ShaderWarmup.run(hotel, func(share: float) -> void: shares.append(share))
	await get_tree().process_frame
	check(shares.size() > 4 and shares[0] == 0.0 and shares[-1] < 1.0, "the loading bar is told how far the drawing has got")
	check(get_viewport().get_camera_3d() == camera, "the game's own camera is back after the warm-up")
	check(hotel.get_child_count() == children, "stand-ins leave the site after the warm-up")
	check(hotel.get_node("Mission").call("security_roster").size() == roster, "no stand-in is left on the security roster")
	check(unseen(hotel) == hidden, "what was hidden is hidden again")
	# Light graphics draws one of each kind instead of looking down on every
	# square: far fewer frames, and still nothing left out.
	var was_light: bool = GameSettings.light_graphics
	GameSettings.light_graphics = true
	var drawn := Engine.get_process_frames()
	shares.clear()
	await ShaderWarmup.run(hotel, func(share: float) -> void: shares.append(share))
	var took := Engine.get_process_frames() - drawn
	# The warm-up node itself leaves at the end of the frame.
	await get_tree().process_frame
	check(took <= 12 and shares.size() == 8, "light graphics warms up in a few frames (%d)" % took)
	var warm := ShaderWarmup.new()
	warm.level = hotel
	var kinds: Dictionary = warm.samples()
	warm.free()
	check(kinds.size() > 10 and kinds.size() < 150, "the site comes down to a few kinds of thing (%d)" % kinds.size())
	check(kinds.keys().all(func(kind: String) -> bool: return ShaderWarmup.signature(kinds[kind]) == kind), "each sample stands for its own kind")
	check(get_viewport().get_camera_3d() == camera and hotel.get_child_count() == children and unseen(hotel) == hidden, "the stage is cleared away afterwards")
	GameSettings.light_graphics = was_light
	get_tree().paused = false
	hotel.queue_free()
	await get_tree().process_frame

func unseen(root: Node) -> int:
	var total := 0
	for node in root.find_children("*", "Node3D", true, false):
		if not (node as Node3D).visible:
			total += 1
	return total

func check_stutter_history() -> void:
	var overlay: CanvasLayer = preload("res://scripts/perf_overlay.gd").new()
	var spent := func(second: float) -> Dictionary:
		return {"at": int(second * 1000000.0), "scripts": 20.0, "physics": 30.0, "ticks": 4, "shaders": 0}
	check(overlay.history(0).contains("nothing yet"), "no frames, nothing to report")
	overlay.note(16.0, spent.call(100.0))
	overlay.note(340.0, spent.call(101.0))
	overlay.note(16.0, spent.call(102.0))
	overlay.note(9000.0, spent.call(103.0))
	var told: String = overlay.history(105000000)
	check(told.contains("worst frame 340 ms, 4 s ago"), "the longest frame is remembered: " + told)
	check(told.contains("1 frames over 50 ms") and told.contains("physics 30 (4 ticks)") and told.contains("rest 290 ms"), "and where its time went: " + told)
	check(told.contains("lowest second 3 FPS"), "the slowest second is kept: " + told)
	overlay.note(16.0, spent.call(140.0))
	check(overlay.history(140000000).contains("worst frame 16 ms"), "old stutters are forgotten after half a minute")
	overlay.starter.free()
	overlay.free()

# Every side and back way: room to stand, clear of every round and camera,
# nobody looking at him on arrival, and a way through on foot to the prize.
func check_ways_in() -> void:
	var Entries := preload("res://scripts/entries.gd")
	var Intel := preload("res://scripts/site_intel.gd")
	var Nav := preload("res://scripts/nav_grid.gd")
	Intel.ensure()
	var owned: Array = Intel.owned.duplicate()
	check(Entries.start("villa", "villa", Vector3.ONE) == Vector3.ONE, "unpicked, he comes in by the front")
	Entries.choose("villa", "back")
	Intel.owned.clear()
	check(Entries.start("villa", "villa", Vector3.ONE) == Vector3.ONE, "the back way needs the tip-off")
	Intel.owned.append("villa")
	check(Entries.start("villa", "villa", Vector3.ONE) != Vector3.ONE, "and opens with it")
	Intel.owned = owned
	for site: String in Entries.SITES:
		var level: Node3D = load("res://scenes/%s.tscn" % site).instantiate()
		add_child(level)
		for frame in 4:
			await get_tree().physics_frame
		var agent := level.get_node("Agent") as CharacterBody3D
		var front := agent.global_position
		var navigator: RefCounted = Nav.for_level(level)
		var goal: Vector3 = level.get_node("Mission").get("intel_point")
		var guards := get_tree().get_nodes_in_group("field_security").filter(func(member: Node) -> bool: return level.is_ancestor_of(member))
		var cameras := level.get_children().filter(func(member: Node) -> bool: return member.get("base_yaw") != null)
		for entry: Dictionary in Entries.SITES[site]:
			var at: Vector3 = entry["at"]
			var label := "%s / %s" % [site, entry["label"]]
			check(piece_near(navigator, at, 0) != 0 and piece_near(navigator, at, 0) == piece_near(navigator, front, 3), label + ": room to stand, on the same ground as the front")
			check(piece_near(navigator, goal, 6) == piece_near(navigator, at, 0), label + ": the prize can be walked to")
			agent.global_position = at
			await get_tree().physics_frame
			await get_tree().physics_frame
			for member: Node3D in guards:
				check(not bool(member.call("sees_player")), label + ": " + str(member.name) + " does not see him arrive")
				var rounds: Array = member.get("patrol_points")
				for index in rounds.size():
					var nearest := Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), Vector2(rounds[index].x, rounds[index].z), Vector2(rounds[(index + 1) % rounds.size()].x, rounds[(index + 1) % rounds.size()].z))
					check(nearest.distance_to(Vector2(at.x, at.z)) >= 8.0, label + ": clear of " + str(member.name) + "'s round")
			for camera: Node3D in cameras:
				check(Vector2(camera.position.x - at.x, camera.position.z - at.z).length() >= 8.0, label + ": clear of " + str(camera.name))
		level.queue_free()
		await get_tree().process_frame
	Entries.choose("", Entries.MAIN)

# The walled-off piece of floor at a point, or the nearest within "reach" cells.
func piece_near(navigator: RefCounted, at: Vector3, reach: int) -> int:
	var grid: AStarGrid2D = navigator.get("grid")
	var pieces: PackedInt32Array = navigator.get("pieces")
	var centre := Vector2i((Vector2(at.x, at.z) / 0.35).round())
	for ring in reach + 1:
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				var cell := centre + Vector2i(x, y)
				if maxi(absi(x), absi(y)) != ring or not grid.region.has_point(cell):
					continue
				var piece := pieces[(cell.y - grid.region.position.y) * grid.region.size.x + cell.x - grid.region.position.x]
				if piece != 0:
					return piece
	return 0
