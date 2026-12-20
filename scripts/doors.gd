extends Node3D
# Real doors, listed in a level's file. A door is closed until someone opens it:
# it blocks the way, sight and shots. The agent opens one with E. A locked one
# needs its key (taken off a guard) or a few seconds of picking, held still.
# Guards have keys to everything and walk through, opening doors as they go.

const Inventory = preload("res://scripts/inventory.gd")

const LAYER_BIT := 128          # physics layer 8: only the agent collides with it
const HEIGHT := 3.0
const THICKNESS := 0.1
const GUARD_OPEN := 1.9
const HOLD_OPEN := 1.1          # a door will not close on anyone this close
const PICK_SECONDS := 4.5
const PICK_STILL := 0.6
const SPEED := 2.6

var doors: Array[Dictionary] = []
var player: Node3D

func setup(entries: Array) -> void:
	for entry in entries:
		doors.append(build(entry))

func build(entry: Dictionary) -> Dictionary:
	var at := Vector3(entry["at"][0], entry["at"][1], entry["at"][2])
	var width: float = entry["width"]
	var leaf_color := tint(entry.get("leaf"), Color(0.30, 0.20, 0.13))
	var trim_color := tint(entry.get("trim"), Color(0.55, 0.42, 0.24))
	var root := Node3D.new()
	root.name = "Door_" + str(entry.get("label", "")).replace(" ", "")
	root.position = at
	root.rotation_degrees.y = float(entry.get("turn", 0))
	add_child(root)
	var slider := Node3D.new()
	root.add_child(slider)
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_BIT
	body.collision_mask = 0
	slider.add_child(body)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, HEIGHT, THICKNESS)
	collider.shape = shape
	collider.position.y = HEIGHT * 0.5
	body.add_child(collider)
	var panel := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(width, HEIGHT, THICKNESS)
	panel.mesh = slab
	panel.position.y = HEIGHT * 0.5
	panel.material_override = plain(leaf_color, 0.55, 0.0)
	body.add_child(panel)
	# Raised panels and a pull on each face keep it from reading as a slab.
	var trim := plain(trim_color, 0.35, 0.6)
	for face in [-1.0, 1.0]:
		for y in [0.75, 2.2]:
			var inset := MeshInstance3D.new()
			var inset_box := BoxMesh.new()
			inset_box.size = Vector3(width * 0.74, 0.9 if y < 1.0 else 1.25, 0.02)
			inset.mesh = inset_box
			inset.position = Vector3(0, y if y < 1.0 else 2.0, face * (THICKNESS * 0.5 + 0.005))
			inset.material_override = plain(leaf_color.darkened(0.25), 0.6, 0.0)
			body.add_child(inset)
		var pull := MeshInstance3D.new()
		var pull_box := BoxMesh.new()
		pull_box.size = Vector3(0.05, 0.3, 0.05)
		pull.mesh = pull_box
		pull.position = Vector3(-width * 0.40, 1.1, face * (THICKNESS * 0.5 + 0.03))
		pull.material_override = trim
		body.add_child(pull)
	# The lock plate: red while locked, green once it is not.
	var plate := MeshInstance3D.new()
	var plate_box := BoxMesh.new()
	plate_box.size = Vector3(0.09, 0.09, THICKNESS + 0.04)
	plate.mesh = plate_box
	plate.position = Vector3(-width * 0.40, 1.34, 0.0)
	var lamp_material := StandardMaterial3D.new()
	lamp_material.emission_enabled = true
	plate.material_override = lamp_material
	var locked := str(entry.get("lock", "")) == "key"
	body.add_child(plate)
	plate.visible = locked
	var door := {
		"root": root, "slider": slider, "collider": collider, "plate": lamp_material, "plate_mesh": plate,
		"at": at, "width": width, "label": str(entry.get("label", "Door")), "key": str(entry.get("key", "")),
		"locked": locked, "open": 0.0, "by_player": false, "picking": 0.0, "slide": float(entry.get("slide", 1.0)),
	}
	paint_plate(door)
	return door

static func tint(value: Variant, fallback: Color) -> Color:
	if value is Array and (value as Array).size() >= 3:
		return Color(value[0], value[1], value[2])
	return fallback

func plain(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material

func paint_plate(door: Dictionary) -> void:
	var color := Color(0.95, 0.22, 0.18) if bool(door["locked"]) else Color(0.35, 0.90, 0.55)
	var material: StandardMaterial3D = door["plate"]
	material.albedo_color = color
	material.emission = color
	material.emission_energy_multiplier = 1.2

# Horizontal distance from a point to the door's middle.
static func gap(door: Dictionary, from: Vector3) -> float:
	var offset: Vector3 = Vector3(door["at"]) - from
	offset.y = 0.0
	return offset.length()

func someone_near(door: Dictionary, radius: float, living_only: bool) -> bool:
	for member in get_tree().get_nodes_in_group("field_security"):
		if not member is Node3D:
			continue
		if living_only and int(member.get("health")) <= 0:
			continue
		if gap(door, (member as Node3D).global_position) <= radius:
			return true
	return false

func _physics_process(delta: float) -> void:
	for door in doors:
		var wanted := bool(door["by_player"]) or someone_near(door, GUARD_OPEN, true)
		if not wanted and (someone_near(door, HOLD_OPEN, false) or (is_instance_valid(player) and gap(door, player.global_position) <= HOLD_OPEN)):
			wanted = float(door["open"]) > 0.0
		var target := 1.0 if wanted else 0.0
		door["open"] = move_toward(float(door["open"]), target, delta * SPEED)
		var slider: Node3D = door["slider"]
		slider.position.x = float(door["open"]) * (float(door["width"]) - 0.06) * float(door["slide"])
		(door["collider"] as CollisionShape3D).disabled = float(door["open"]) > 0.3
		if not wanted:
			door["by_player"] = false

func nearest(from: Vector3) -> int:
	var best := -1
	var best_gap := INF
	for i in range(doors.size()):
		var reach := 1.5 + float(doors[i]["width"]) * 0.25
		var here := gap(doors[i], from)
		if here <= reach and here < best_gap:
			best = i
			best_gap = here
	return best

func has_key(door: Dictionary) -> bool:
	return Inventory.has_key(str(door["key"]))

# The prompt for a door in reach. "asked" is a fresh E press; "held" is E being
# held, which is how a lock is picked. Returns "" when no door is close.
func offer(player: Node3D, asked: bool, held: bool, delta: float) -> String:
	var index := nearest(player.global_position)
	for i in range(doors.size()):
		if i != index:
			doors[i]["picking"] = 0.0
	if index < 0:
		return ""
	var door := doors[index]
	if bool(door["locked"]):
		if has_key(door):
			if asked:
				unlock(door, player, "reload_done")
				door["by_player"] = true
				return ""
			return "[E] Unlock the %s (you have the key)" % str(door["label"]).to_lower()
		var still: bool = Vector2(player.velocity.x, player.velocity.z).length() < PICK_STILL
		if held and still:
			door["picking"] = float(door["picking"]) + delta
			if float(door["picking"]) >= PICK_SECONDS:
				unlock(door, player, "reload_done")
				door["by_player"] = true
				return ""
			return "Picking the lock… %d%%" % roundi(100.0 * float(door["picking"]) / PICK_SECONDS)
		door["picking"] = maxf(0.0, float(door["picking"]) - delta * 2.0)
		return "%s: locked  ·  find the key, or hold [E] to pick it" % str(door["label"])
	if asked:
		door["by_player"] = not bool(door["by_player"]) if float(door["open"]) > 0.5 or bool(door["by_player"]) else true
		player.call("play_cue", "step0", 0.5)
		return ""
	return "[E] %s the %s" % ["Close" if float(door["open"]) > 0.5 else "Open", str(door["label"]).to_lower()]

func unlock(door: Dictionary, player: Node3D, cue: String) -> void:
	door["locked"] = false
	door["picking"] = 0.0
	paint_plate(door)
	player.call("play_cue", cue)

# For tests and the tactical view.
func door_named(label: String) -> Dictionary:
	for door in doors:
		if str(door["label"]) == label:
			return door
	return {}
