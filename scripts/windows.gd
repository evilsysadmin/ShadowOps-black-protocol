extends Node3D
const Kinds = preload("res://scripts/material_kinds.gd")
# A second way in: sash windows, listed in a map file. The wall behind stays
# solid; the agent climbs from one side to the other. Latched from the inside,
# so from the yard the catch has to be forced first (hold E, standing still),
# and from the room it simply opens. Guards and civilians never use them, but
# they notice one left up (trace_watch.gd): climbing through while sneaking
# takes longer and pulls it down behind you.

const REACH_ACROSS := 1.25
const REACH_ALONG := 0.9
const LANDING := 0.9          # how far from the middle of the wall the agent ends up
const FORCE_SECONDS := 2.0
const CLIMB_SECONDS := 1.5
const QUIET_SECONDS := 2.2
const STILL := 0.6
const WIDTH := 1.3
const SILL := 1.0
const TOP := 2.35

var windows: Array[Dictionary] = []

func setup(entries: Array) -> void:
	for entry in entries:
		windows.append(build(entry))

func build(entry: Dictionary) -> Dictionary:
	var turned := int(entry.get("turn", 0)) == 90
	var root := Node3D.new()
	root.name = "Window_" + str(entry["label"]).replace(" ", "")
	root.position = Vector3(entry["at"][0], 0.0, entry["at"][1])
	root.rotation_degrees.y = 90.0 if turned else 0.0
	add_child(root)
	var window := {
		"root": root, "at": root.position, "label": str(entry["label"]),
		# The direction through the wall, and which way along it is the open air.
		"across": Vector3(1, 0, 0) if turned else Vector3(0, 0, 1), "outside": float(entry["outside"]),
		"half": float(entry.get("half", 0.15)), "forced": false, "ajar": false, "progress": 0.0,
		"shut": [], "open": [],
	}
	var frame := matte(Color(0.20, 0.15, 0.11), 0.0)
	var warm := matte(Color(0.55, 0.40, 0.20), 0.55)
	var night := matte(Color(0.07, 0.11, 0.17), 0.25)
	var hole := matte(Color(0.01, 0.01, 0.015), 0.0)
	for side in [-1.0, 1.0]:
		# Local z is "through the wall" whichever way the wall runs; turned
		# windows have their local z along world x.
		var z: float = side * (float(window["half"]) + 0.015)
		var middle := (SILL + TOP) * 0.5
		var tall := TOP - SILL
		for jamb in [-1.0, 1.0]:
			slab(root, Vector3(0.09, tall + 0.18, 0.07), Vector3(jamb * (WIDTH * 0.5 + 0.045), middle, z), frame)
		slab(root, Vector3(WIDTH + 0.18, 0.09, 0.07), Vector3(0, TOP + 0.045, z), frame)
		slab(root, Vector3(WIDTH + 0.3, 0.08, 0.2), Vector3(0, SILL - 0.04, z + side * 0.04), frame)
		# Seen from the yard the room is lit; seen from the room it is night out there.
		var glass: StandardMaterial3D = warm if side == float(window["outside"]) else night
		window["shut"].append(slab(root, Vector3(WIDTH, tall, 0.02), Vector3(0, middle, z - side * 0.005), glass))
		window["shut"].append(slab(root, Vector3(0.05, tall, 0.03), Vector3(0, middle, z + side * 0.008), frame))
		window["shut"].append(slab(root, Vector3(WIDTH, 0.05, 0.03), Vector3(0, middle, z + side * 0.008), frame))
		window["open"].append(slab(root, Vector3(WIDTH, tall, 0.02), Vector3(0, middle, z - side * 0.005), hole))
		window["open"].append(slab(root, Vector3(WIDTH, tall * 0.3, 0.02), Vector3(0, TOP - tall * 0.15, z + side * 0.012), glass))
		window["open"].append(slab(root, Vector3(WIDTH, 0.06, 0.04), Vector3(0, TOP - tall * 0.3, z + side * 0.016), frame))
	show_state(window)
	return window

func matte(color: Color, glow: float) -> StandardMaterial3D:
	var material := Kinds.standard()
	material.albedo_color = color
	material.roughness = 0.7
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material

func slab(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = at
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	return mesh

func show_state(window: Dictionary) -> void:
	for mesh: MeshInstance3D in window["shut"]:
		mesh.visible = not bool(window["ajar"])
	for mesh: MeshInstance3D in window["open"]:
		mesh.visible = bool(window["ajar"])

# Which window the agent is standing at, or -1.
func nearest(from: Vector3) -> int:
	for i in range(windows.size()):
		var offset: Vector3 = from - Vector3(windows[i]["at"])
		var across: Vector3 = windows[i]["across"]
		var depth := absf(offset.dot(across))
		var along := absf(offset.dot(Vector3(across.z, 0.0, across.x)))
		if depth <= REACH_ACROSS and along <= REACH_ALONG and absf(offset.y) < 1.0:
			return i
	return -1

# The prompt for a window in reach; "" when there is none. "asked" is a fresh E
# press and "held" is E held down, as for doors.
func offer(player: Node3D, asked: bool, held: bool, delta: float) -> String:
	var index := nearest(player.global_position)
	for i in range(windows.size()):
		if i != index:
			windows[i]["progress"] = 0.0
	if index < 0 or bool(player.call("vaulting")):
		return ""
	var window := windows[index]
	if bool(player.get("dragging")):
		return "Too narrow to take him through"
	var across: Vector3 = window["across"]
	var side := signf((player.global_position - Vector3(window["at"])).dot(across))
	if not bool(window["forced"]) and side == float(window["outside"]):
		var still: bool = Vector2(player.velocity.x, player.velocity.z).length() < STILL
		if held and still:
			player.call("act_openly", 0.3)
			window["progress"] = float(window["progress"]) + delta
			if float(window["progress"]) >= FORCE_SECONDS:
				window["forced"] = true
				window["ajar"] = true
				show_state(window)
				player.call("play_cue", "latch")
				return ""
			return "Forcing the catch… %d%%" % roundi(100.0 * float(window["progress"]) / FORCE_SECONDS)
		window["progress"] = maxf(0.0, float(window["progress"]) - delta * 2.0)
		return "%s: latched  ·  hold [E] to force it" % str(window["label"])
	if asked:
		var landing: Vector3 = Vector3(window["at"]) - across * side * LANDING
		landing.y = player.global_position.y
		var quiet := bool(player.get("crouched"))
		if bool(player.call("vault", landing, QUIET_SECONDS if quiet else CLIMB_SECONDS)):
			window["forced"] = true
			window["ajar"] = not quiet
			show_state(window)
		return ""
	return "[E] Climb through and shut it behind you" if bool(player.get("crouched")) else "[E] Climb through the window  ·  sneak to shut it after"

# For tests.
func window_named(label: String) -> Dictionary:
	for window in windows:
		if str(window["label"]) == label:
			return window
	return {}
