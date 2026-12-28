extends Node3D
# Real doors, listed in a level's file. A door is closed until someone opens it:
# it blocks the way, sight and shots. The agent opens one with E. A locked one
# needs its key (taken off a guard) or a few seconds of picking, held still.
# Guards have keys to everything and walk through, opening doors as they go.

const Inventory = preload("res://scripts/inventory.gd")
const MeshKit = preload("res://scripts/mesh_kit.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const MeshData = preload("res://scripts/mesh_data.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
const Progress = preload("res://scripts/progress.gd")
const Earshot = preload("res://scripts/noise.gd")

const LAYER_BIT := 128          # physics layer 8: only the agent collides with it
const HEIGHT := 3.0
const THICKNESS := 0.1
const GUARD_OPEN := 1.9
const HOLD_OPEN := 1.1          # a door will not close on anyone this close
const PICK_STILL := 0.6
const SPEED := 2.6

var doors: Array[Dictionary] = []
# Keys to locks the agent has found too good for him: worth knowing who has them.
var wanted: Dictionary = {}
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
	# A hole left in a door would hang in the air once it opened.
	body.set_meta("no_marks", true)
	body.collision_layer = LAYER_BIT
	body.collision_mask = 0
	slider.add_child(body)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, HEIGHT, THICKNESS)
	collider.shape = shape
	collider.position.y = HEIGHT * 0.5
	body.add_child(collider)
	var style := door_style(entry, width, leaf_color)
	dress_leaf(body, width, style, leaf_color, trim_color)
	dress_casing(root, width, style, leaf_color, trim_color)
	fuse(body)
	fuse(root)
	# The lock plate: red while locked, green once it is not.
	var plate := MeshInstance3D.new()
	var plate_box := BoxMesh.new()
	plate_box.size = Vector3(0.09, 0.09, THICKNESS + 0.04)
	plate.mesh = plate_box
	plate.position = Vector3(-width * 0.40, 1.34, 0.0)
	var lamp_material := Kinds.standard()
	lamp_material.emission_enabled = true
	plate.material_override = lamp_material
	var locked := str(entry.get("lock", "")) == "key"
	body.add_child(plate)
	plate.visible = locked
	var key := str(entry.get("key", ""))
	var lock := int(entry.get("level", Progress.lock_level(key)))
	# One red plate for each level of the lock.
	for pip in range(1, lock):
		var more := plate.duplicate() as MeshInstance3D
		more.position.y -= 0.13 * pip
		body.add_child(more)
	var door := {
		"root": root, "slider": slider, "collider": collider, "plate": lamp_material, "plate_mesh": plate,
		"at": at, "width": width, "label": str(entry.get("label", "Door")), "key": str(entry.get("key", "")),
		"locked": locked, "was_locked": locked, "level": lock, "open": 0.0, "by_player": false, "picking": 0.0, "slide": float(entry.get("slide", 1.0)),
	}
	paint_plate(door)
	return door

static func tint(value: Variant, fallback: Color) -> Color:
	if value is Array and (value as Array).size() >= 3:
		return Color(value[0], value[1], value[2])
	return fallback

func plain(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := Kinds.standard()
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

# Where everyone who can work a door is, gathered once a tick: asked of the tree
# door by door, it was the same few dozen people over and over.
func whereabouts() -> Dictionary:
	var living: Array[Vector3] = []
	var fallen: Array[Vector3] = []
	var fleeing: Array[Vector3] = []
	for member in get_tree().get_nodes_in_group("field_security"):
		if not member is Node3D: continue
		if int(member.get("health")) > 0:
			living.append((member as Node3D).global_position)
		else:
			fallen.append((member as Node3D).global_position)
	for man in get_tree().get_nodes_in_group("targets"):
		if int(man.get("health")) > 0:
			living.append((man as Node3D).global_position)
	for person in get_tree().get_nodes_in_group("civilians"):
		if person.get("fleeing") == true:
			fleeing.append((person as Node3D).global_position)
	return {"living": living, "fallen": fallen, "fleeing": fleeing}

# "living_only" asks who can open it; otherwise who it must not shut on.
# Measured flat and written out: a call for every person at every door cost
# more than the doors did.
func someone_near(door: Dictionary, radius: float, living_only: bool, present: Dictionary) -> bool:
	var middle: Vector3 = door["at"]
	var within := radius * radius
	for at: Vector3 in present["living"]:
		var x := at.x - middle.x
		var z := at.z - middle.z
		if x * x + z * z <= within: return true
	if living_only and bool(door["locked"]):
		return false
	for at: Vector3 in present["fleeing" if living_only else "fallen"]:
		var x := at.x - middle.x
		var z := at.z - middle.z
		if x * x + z * z <= within: return true
	return false

func _physics_process(delta: float) -> void:
	var present := whereabouts()
	for door in doors:
		if float(door.get("stall", 0.0)) > 0.0:
			door["stall"] = float(door["stall"]) - delta
			continue
		var wanted := bool(door["by_player"]) or someone_near(door, GUARD_OPEN, true, present)
		if not wanted and (someone_near(door, HOLD_OPEN, false, present) or (is_instance_valid(player) and gap(door, player.global_position) <= HOLD_OPEN)):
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

# A shut door in reach that E would open as it is: not locked, or he has the key.
func opens_for(from: Vector3) -> bool:
	var index := nearest(from)
	if index < 0:
		return false
	var door := doors[index]
	if float(door["open"]) > 0.5 or bool(door["by_player"]):
		return false
	return not bool(door["locked"]) or has_key(door)

# A shut door closer to him than a spot: E at the two of them means the door.
func nearer_than(from: Vector3, spot: Vector3) -> bool:
	var index := nearest(from)
	if index < 0 or float(doors[index]["open"]) > 0.5:
		return false
	var at: Vector3 = doors[index]["at"]
	return Vector2(at.x - from.x, at.z - from.z).length() < Vector2(spot.x - from.x, spot.z - from.z).length()

# The prompt for a door in reach. "asked" is a fresh E press; "held" is E being
# held, which is how a lock is picked. Returns "" when no door is close.
func offer(player: Node3D, asked: bool, held: bool, delta: float, kicked := false) -> String:
	var index := nearest(player.global_position)
	for i in range(doors.size()):
		if i != index:
			doors[i]["picking"] = 0.0
	if index < 0:
		return ""
	var door := doors[index]
	# Held open for somebody else: there is nothing to do to it.
	if bool(door["locked"]) and float(door["open"]) > 0.5:
		return ""
	if bool(door["locked"]):
		if has_key(door):
			if asked:
				unlock(door, player, "latch")
				door["by_player"] = true
				return ""
			return "[E] Unlock the %s (you have the key)" % str(door["label"]).to_lower()
		var label := str(door["label"])
		var lock: int = door["level"]
		var held_by := "a guard carries the key" if lock <= Progress.lock_rank() else "his key is marked"
		var whose := held_by if carried(str(door["key"])) else "find the key"
		var kick := ""
		if lock <= Progress.KICK_LEVEL:
			if kicked:
				breach(door, player)
				return ""
			kick = "  ·  [G] Kick it in"
		if lock > Progress.lock_rank():
			door["picking"] = 0.0
			wanted[str(door["key"])] = true
			return "%s: locked, level %d (you pick level %d)  ·  %s%s" % [label, lock, Progress.lock_rank(), whose, kick]
		var still: bool = Vector2(player.velocity.x, player.velocity.z).length() < PICK_STILL
		var seconds := Progress.pick_seconds(lock)
		if held and still:
			if player.has_method("act_openly"):
				player.call("act_openly", 0.3)
			door["picking"] = float(door["picking"]) + delta
			if float(door["picking"]) >= seconds:
				unlock(door, player, "latch")
				door["by_player"] = true
				return ""
			return "Picking the lock… %d%%" % roundi(100.0 * float(door["picking"]) / seconds)
		door["picking"] = maxf(0.0, float(door["picking"]) - delta * 2.0)
		return "%s: locked, level %d  ·  %s, or hold [E] to pick it%s" % [label, lock, whose, kick]
	if asked:
		door["by_player"] = not bool(door["by_player"]) if float(door["open"]) > 0.5 or bool(door["by_player"]) else true
		player.call("play_cue", "step0", 0.5)
		return ""
	return "[E] %s the %s" % ["Close" if float(door["open"]) > 0.5 else "Open", str(door["label"]).to_lower()]

# Whether somebody on the site has this key on him.
func carried(id: String) -> bool:
	for member in get_tree().get_nodes_in_group("field_security"):
		for key in member.get_meta("keys", []):
			if str(key["id"]) == id:
				return true
	return false

func unlock(door: Dictionary, player: Node3D, cue: String) -> void:
	door["locked"] = false
	door["picking"] = 0.0
	paint_plate(door)
	player.call("play_cue", cue)

# A boot by the lock: heard across the building, and the leaf gives as it lands.
const KICK_LANDS := 0.24

func breach(door: Dictionary, player: Node3D) -> void:
	door["locked"] = false
	door["picking"] = 0.0
	paint_plate(door)
	door["stall"] = KICK_LANDS
	door["by_player"] = true
	if player.has_method("kick_door"):
		player.call("kick_door", door["at"])
	if player.has_method("act_openly"):
		player.call("act_openly", 1.0)
	Earshot.emit(player.get_parent(), player.global_position, Progress.BREACH_NOISE)

# For tests and the tactical view.
func door_named(label: String) -> Dictionary:
	for door in doors:
		if str(door["label"]) == label:
			return door
	return {}

# --- how a door looks ---------------------------------------------------------
# "wood" for warm leaves, "steel" for service doors, "gate" for the wide ones.
# The grain follows the leaf as it slides (object-space mapping).
var leaf_materials := {}
var piece_meshes := {}

func door_style(entry: Dictionary, width: float, leaf_color: Color) -> String:
	if entry.has("style"):
		return str(entry["style"])
	if width >= 2.9:
		return "gate"
	return "wood" if leaf_color.r > leaf_color.b * 1.4 else "steel"

func surfaced(tint: Color, surface: String, roughness: float, metallic: float, scale_m: float) -> StandardMaterial3D:
	var key := [tint, surface, roughness, metallic]
	if leaf_materials.has(key):
		return leaf_materials[key]
	var material := plain(tint, roughness, metallic)
	SurfaceKit.finish(material, surface)
	material.uv1_world_triplanar = false
	material.uv1_scale = Vector3.ONE / scale_m
	leaf_materials[key] = material
	return material

func piece(parent: Node3D, size: Vector3, at: Vector3, material: Material, bevel := 0.012) -> MeshInstance3D:
	if not piece_meshes.has([size, bevel]):
		piece_meshes[[size, bevel]] = MeshKit.beveled_box(size, bevel)
	var mesh := MeshInstance3D.new()
	mesh.mesh = piece_meshes[[size, bevel]]
	mesh.position = at
	mesh.material_override = material
	parent.add_child(mesh)
	return mesh

func rod(parent: Node3D, radius: float, length: float, at: Vector3, material: Material, along := "z") -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = length
	cylinder.radial_segments = 10
	cylinder.rings = 1
	var mesh := MeshInstance3D.new()
	mesh.mesh = cylinder
	mesh.position = at
	if along == "z":
		mesh.rotation.x = PI * 0.5
	elif along == "x":
		mesh.rotation.z = PI * 0.5
	mesh.material_override = material
	parent.add_child(mesh)

# A leaf is a score of rails, panels and hinges that all move together: those of
# one material running the same way are drawn as one. The grain is laid by where a
# corner sits in its mesh, so each group is given its own origin: left on a shared
# one it would run straight from stile to panel and the joinery would vanish.
const GRAIN_STEP := Vector3(0.37, 0.61, 0.23)

func fuse(holder: Node3D) -> void:
	var groups := {}
	for child in holder.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null:
			continue
		var size := (mesh.transform * mesh.get_aabb()).size
		var key := [mesh.material_override, size.y > size.x]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mesh)
	var index := 0
	for key in groups:
		var members: Array = groups[key]
		if members.size() < 2:
			continue
		index += 1
		var origin := GRAIN_STEP * float(index)
		var parts: Array = members.map(func(mesh: MeshInstance3D) -> Array:
			return [mesh.mesh, Transform3D(mesh.transform.basis, mesh.transform.origin - origin)])
		var fused := MeshInstance3D.new()
		fused.mesh = MeshData.from_arrays(MeshData.merged(parts))
		fused.material_override = key[0]
		fused.position = origin
		holder.add_child(fused)
		for mesh: MeshInstance3D in members:
			holder.remove_child(mesh)
			mesh.free()

# The frame round the opening: two jambs and a head, standing a little proud of the
# wall on both faces so the door reads as a door and not as a darker patch of wall.
func dress_casing(root: Node3D, width: float, style: String, leaf_color: Color, trim_color: Color) -> void:
	if style == "gate":
		return
	var tone := trim_color.darkened(0.12) if style == "wood" else leaf_color.lightened(0.2)
	var casing := surfaced(tone, "wood_planks" if style == "wood" else "metal", 0.4, 0.25 if style == "wood" else 0.3, 1.2)
	var depth := 0.24
	var face := 0.11
	for side in [-1.0, 1.0]:
		piece(root, Vector3(face, HEIGHT + 0.1, depth), Vector3(side * (width * 0.5 + face * 0.5), (HEIGHT + 0.1) * 0.5, 0.0), casing, 0.01)
	piece(root, Vector3(width + face * 2.0, face, depth), Vector3(0.0, HEIGHT + face * 0.5, 0.0), casing, 0.01)

func dress_leaf(body: Node3D, width: float, style: String, leaf_color: Color, trim_color: Color) -> void:
	var t := THICKNESS * 0.5
	var metal := surfaced(trim_color, "metal", 0.32, 0.75, 1.0)
	var latch := -width * 0.5 + 0.16 if width < 2.9 else -width * 0.5 + 0.3
	match style:
		"wood":
			var timber := surfaced(leaf_color, "wood_planks", 0.55, 0.0, 1.2)
			var panel_wood := surfaced(leaf_color.darkened(0.22), "wood_planks", 0.5, 0.0, 0.9)
			var edge := surfaced(leaf_color.lightened(0.06), "wood_planks", 0.5, 0.0, 1.2)
			piece(body, Vector3(width, HEIGHT, THICKNESS), Vector3(0, HEIGHT * 0.5, 0), timber, 0.01)
			var inner := width - 0.36
			for face in [-1.0, 1.0]:
				var z: float = face * (t + 0.01)
				# stiles and rails stand slightly proud; panels sit inside them
				for rail_y in [0.12, 1.12, 2.0, 2.88]:
					piece(body, Vector3(width - 0.04, 0.17 if rail_y < 2.5 else 0.2, 0.02), Vector3(0, rail_y, z), edge, 0.006)
				for stile_x in [-1.0, 1.0]:
					piece(body, Vector3(0.17, HEIGHT - 0.06, 0.02), Vector3(stile_x * (width * 0.5 - 0.11), HEIGHT * 0.5, z), edge, 0.006)
				for rect in [[0.62, 0.82], [1.58, 0.74]]:
					piece(body, Vector3(inner, rect[1], 0.018), Vector3(0, rect[0] + 0.14, face * (t + 0.003)), panel_wood, 0.01)
					piece(body, Vector3(inner - 0.1, rect[1] - 0.1, 0.012), Vector3(0, rect[0] + 0.14, face * (t + 0.014)), timber, 0.01)
				rod(body, 0.036, 0.016, Vector3(latch, 1.05, face * (t + 0.014)), metal)
				piece(body, Vector3(0.16, 0.026, 0.03), Vector3(latch + 0.07, 1.05, face * (t + 0.034)), metal, 0.006)
				piece(body, Vector3(0.05, 0.14, 0.006), Vector3(latch, 1.3, face * (t + 0.012)), metal, 0.003)
			for hinge_y in [0.35, 1.5, 2.65]:
				rod(body, 0.02, 0.12, Vector3(width * 0.5 - 0.01, hinge_y, 0), metal, "y")
		"steel":
			var painted := surfaced(leaf_color, "metal", 0.5, 0.3, 1.0)
			var rib := surfaced(leaf_color.lightened(0.07), "metal", 0.45, 0.3, 1.0)
			var plate := surfaced(trim_color.darkened(0.15), "metal", 0.3, 0.8, 1.0)
			var glass := plain(Color(0.05, 0.08, 0.09), 0.1, 0.0)
			piece(body, Vector3(width, HEIGHT, THICKNESS), Vector3(0, HEIGHT * 0.5, 0), painted, 0.012)
			for face in [-1.0, 1.0]:
				var z: float = face * (t + 0.008)
				# pressed stiffener ribs
				for rib_x in [-0.22, 0.22]:
					piece(body, Vector3(0.07, HEIGHT - 0.5, 0.016), Vector3(rib_x * width, HEIGHT * 0.5 + 0.1, z), rib, 0.006)
				piece(body, Vector3(width - 0.1, 0.07, 0.016), Vector3(0, 2.7, z), rib, 0.006)
				piece(body, Vector3(width - 0.08, 0.34, 0.022), Vector3(0, 0.2, face * (t + 0.011)), plate, 0.008)
				# a small wired-glass light high in the leaf
				if width < 2.2:
					piece(body, Vector3(0.3, 0.52, 0.02), Vector3(width * 0.05, 1.95, face * (t + 0.01)), plate, 0.008)
					piece(body, Vector3(0.2, 0.42, 0.024), Vector3(width * 0.05, 1.95, face * (t + 0.012)), glass, 0.004)
				rod(body, 0.03, 0.016, Vector3(latch, 1.05, face * (t + 0.012)), plate)
				piece(body, Vector3(0.15, 0.024, 0.026), Vector3(latch + 0.06, 1.05, face * (t + 0.03)), plate, 0.005)
				piece(body, Vector3(0.06, 0.2, 0.012), Vector3(latch, 1.28, face * (t + 0.01)), plate, 0.004)
			piece(body, Vector3(0.34, 0.09, 0.07), Vector3(-width * 0.5 + 0.35, 2.85, t + 0.05), plate, 0.01)
			for hinge_y in [0.35, 1.5, 2.65]:
				rod(body, 0.022, 0.13, Vector3(width * 0.5 - 0.01, hinge_y, 0), plate, "y")
		_:
			var sheet := surfaced(leaf_color, "corrugated", 0.55, 0.3, 1.0)
			var frame := surfaced(leaf_color.darkened(0.25), "metal", 0.5, 0.4, 1.0)
			var stripe := plain(trim_color, 0.5, 0.1)
			piece(body, Vector3(width, HEIGHT, THICKNESS), Vector3(0, HEIGHT * 0.5, 0), sheet, 0.008)
			for face in [-1.0, 1.0]:
				var z: float = face * (t + 0.02)
				for rail_y in [0.1, 1.5, 2.9]:
					piece(body, Vector3(width, 0.2, 0.04), Vector3(0, rail_y, z), frame, 0.01)
				for side in [-1.0, 1.0]:
					piece(body, Vector3(0.18, HEIGHT, 0.04), Vector3(side * (width * 0.5 - 0.09), HEIGHT * 0.5, z), frame, 0.01)
				piece(body, Vector3(width - 0.4, 0.1, 0.012), Vector3(0, 0.35, face * (t + 0.008)), stripe, 0.003)
				rod(body, 0.025, 0.5, Vector3(-width * 0.5 + 0.45, 1.1, face * (t + 0.07)), frame, "y")
