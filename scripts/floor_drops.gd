extends Node3D
# Things the agent put down on the floor during a job: a gun, a vest, a box of
# rounds, a lure, a dressing. They stay where they were left until picked up
# again with E; leaving the job without them loses them. Picking up goes through
# the same rules as searching a body (weight, room in the pack).

const BodyLoot = preload("res://scripts/body_loot.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Worn = preload("res://scripts/worn_gear.gd")
const Gear = preload("res://scripts/gear.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Effects = preload("res://scripts/effects.gd")
const Torch = preload("res://scripts/guard_torch.gd")

const REACH := 1.6
const SCATTER := 0.9

# {"item": body-loot style entry, "node": Node3D, "at": Vector3, "known": bool}
var things: Array[Dictionary] = []
# A torch on the floor is a lamp the renderer pays for. Only the nearest few stay
# lit; the rest keep their glinting lens until he comes closer.
const LIT_TORCHES := 4
# How close a round has to pass to a torch on the floor to smash it.
const TORCH_HIT := 0.22
const Earshot = preload("res://scripts/noise.gd")
const BreakableLamps = preload("res://scripts/breakable_lamps.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
var torch_clock := 0.0

func _process(delta: float) -> void:
	torch_clock -= delta
	if torch_clock > 0.0:
		return
	torch_clock = 0.3
	var eye := get_viewport().get_camera_3d()
	if eye != null:
		light_nearest(eye.global_position)

func light_nearest(from: Vector3) -> void:
	var torches: Array = things.filter(func(thing): return str(thing["item"]["kind"]) == "torch" and not bool(thing["item"]["taken"]) and is_instance_valid(thing["node"]))
	torches.sort_custom(func(a, b): return (a["at"] as Vector3).distance_squared_to(from) < (b["at"] as Vector3).distance_squared_to(from))
	for i in torches.size():
		for node in (torches[i]["node"] as Node3D).get_children():
			if node is SpotLight3D or node.has_meta("beam"):
				node.visible = i < LIT_TORCHES

# Put an entry down near a point. The item uses the body loot's own shape:
# {"kind": "weapon"|"gear"|"lot"|"lure"|"health", ...}.
func leave(item: Dictionary, near: Vector3, facing := 0.0) -> Dictionary:
	var spot := near + Vector3(sin(facing), 0.0, cos(facing)) * 0.5
	spot += Vector3(randf_range(-SCATTER, SCATTER) * 0.4, 0.0, randf_range(-SCATTER, SCATTER) * 0.4)
	item = item.duplicate()
	item["taken"] = false
	# Nothing ends up inside a wall.
	if is_inside_tree():
		var up := Vector3(0, 0.4, 0)
		if not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(near + up, spot + up)).is_empty():
			spot = near
	var thing := {"item": item, "at": spot, "node": build(item, spot)}
	things.append(thing)
	return thing

func label_for(item: Dictionary) -> String:
	match str(item["kind"]):
		"weapon":
			return "%s (%s)" % [Weapons.display_name(str(item["weapon"])), Inventory.condition_name(float(item["condition"])).to_lower()]
		"gear":
			return Worn.display_name(str(item["gear"]))
		"lot":
			return "%d rounds" % int(item["amount"])
		"lure":
			return "Noisemaker"
		"torch":
			return "Torch"
	return "Field dressing"

# Kilograms the thing adds to the pack.
func weight_of(item: Dictionary) -> float:
	match str(item["kind"]):
		"weapon":
			return Weapons.weight(str(item["weapon"]))
		"gear":
			return Worn.weight(str(item["gear"]))
		"lot":
			return float(item["amount"]) * Inventory.ROUND_WEIGHT
		"lure":
			return float(item["amount"]) * Inventory.LURE_WEIGHT
		"torch":
			return Inventory.TORCH_WEIGHT
	return Inventory.DRESSING_WEIGHT

func build(item: Dictionary, at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Dropped"
	root.position = at + Vector3(0, 0.03, 0)
	root.rotation.y = randf() * TAU
	add_child(root)
	var tint := Color(0.55, 0.62, 0.68)
	var size := Vector3(0.12, 0.05, 0.12)
	if str(item["kind"]) == "torch":
		lay_torch(root, float(item.get("yaw", 0.0)))
		size = Vector3.ZERO
	match str(item["kind"]):
		"weapon":
			var parts: Array = preload("res://scripts/character_visual.gd").load_weapon_parts(str(Weapons.definition(str(item["weapon"])).get("model", "")))
			if not parts.is_empty():
				# Authored Y up, -Z forward: laid on its side.
				var lying := Node3D.new()
				lying.rotation.z = PI / 2.0
				lying.position.y = 0.012
				lying.scale = Vector3.ONE * 1.5
				root.add_child(lying)
				var host := Node3D.new()
				lying.add_child(host)
				for part in parts:
					var mesh := MeshInstance3D.new()
					mesh.mesh = part["mesh"]
					mesh.transform = part["transform"]
					mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					host.add_child(mesh)
				size = Vector3.ZERO
			else:
				size = Vector3(0.22, 0.04, 0.08)
		"gear":
			tint = Color(0.40, 0.46, 0.34)
			size = Vector3(0.38, 0.07, 0.30)
		"lot":
			tint = Color(0.78, 0.62, 0.28)
			size = Vector3(0.18, 0.06, 0.10)
		"lure":
			tint = Color(0.86, 0.60, 0.26)
			size = Vector3(0.10, 0.10, 0.10)
		"health":
			tint = Color(0.82, 0.30, 0.28)
			size = Vector3(0.16, 0.05, 0.12)
	if size != Vector3.ZERO:
		var mat := Kinds.standard()
		mat.albedo_color = tint
		mat.roughness = 0.7
		var box := MeshInstance3D.new()
		var shape := BoxMesh.new()
		shape.size = size
		box.mesh = shape
		box.material_override = mat
		box.position.y = size.y * 0.5
		root.add_child(box)
	var tag := Label3D.new()
	tag.text = label_for(item)
	tag.position.y = 0.4 + 0.16 * float(things.size() % 3)
	tag.pixel_size = 0.004
	tag.font_size = 26
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color(0.85, 0.88, 0.80)
	tag.visibility_range_end = 6.0
	root.add_child(tag)
	return root

# Still burning on the floor, beam along it.
func lay_torch(root: Node3D, yaw: float) -> void:
	root.rotation.y = yaw
	var metal := Kinds.standard()
	metal.albedo_color = Color(0.09, 0.095, 0.11)
	metal.metallic = 0.6
	metal.roughness = 0.4
	var shell := CylinderMesh.new()
	shell.top_radius = 0.027
	shell.bottom_radius = 0.020
	shell.height = 0.18
	shell.material = metal
	var barrel := MeshInstance3D.new()
	barrel.mesh = shell
	barrel.rotation.x = -PI / 2.0
	barrel.position.y = 0.02
	root.add_child(barrel)
	var glow := Kinds.flat()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.96, 0.84)
	var bulb := SphereMesh.new()
	bulb.radius = 0.028
	bulb.height = 0.056
	bulb.material = glow
	var lens := MeshInstance3D.new()
	lens.mesh = bulb
	lens.position = Vector3(0, 0.025, -0.10)
	root.add_child(lens)
	var reach := Torch.REACH
	if is_inside_tree():
		var from := root.global_position + Vector3(0, 0.12, 0)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - root.global_transform.basis.z * reach))
		if not hit.is_empty():
			reach = maxf(0.4, from.distance_to(hit["position"]))
	var light := SpotLight3D.new()
	light.spot_angle = rad_to_deg(Torch.HALF_ANGLE)
	light.light_color = Color(1.0, 0.93, 0.78)
	light.light_energy = 3.0
	light.spot_range = reach + 1.0
	light.spot_attenuation = 0.7
	light.position = Vector3(0, 0.16, -0.08)
	light.rotation.x = -0.08
	root.add_child(light)
	var beam := MeshInstance3D.new()
	beam.set_meta("beam", true)
	beam.mesh = Torch.shared_cone()
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position = Vector3(0, 0.05, -0.10)
	beam.scale = Vector3.ONE * reach
	root.add_child(beam)

# The nearest torch on the floor that a line passes through, as {thing, point};
# empty if none.
func torch_aimed(from: Vector3, to: Vector3) -> Dictionary:
	var found := {}
	var best := INF
	for thing in things:
		if str(thing["item"]["kind"]) != "torch" or bool(thing["item"]["taken"]) or not is_instance_valid(thing["node"]):
			continue
		var centre: Vector3 = (thing["node"] as Node3D).global_position + Vector3(0, 0.02, 0)
		if centre.distance_to(Geometry3D.get_closest_point_to_segment(centre, from, to)) <= TORCH_HIT and from.distance_to(centre) < best:
			best = from.distance_to(centre)
			found = {"thing": thing, "point": centre}
	return found

# Shot out: the light and its beam go, the dead barrel stays where it lay, and
# there is nothing left worth picking up.
func smash_torch(thing: Dictionary) -> void:
	thing["item"]["taken"] = true
	thing["item"]["broken"] = true
	var dark := Kinds.standard()
	dark.albedo_color = Color(0.05, 0.05, 0.055)
	dark.roughness = 0.3
	for node in (thing["node"] as Node3D).get_children():
		if node is SpotLight3D or node is Label3D or node.has_meta("beam"):
			node.visible = false
			node.queue_free()
		elif node is MeshInstance3D and (node as MeshInstance3D).mesh is SphereMesh:
			(node as MeshInstance3D).material_override = dark
	var at: Vector3 = (thing["node"] as Node3D).global_position
	Effects.sparks(get_parent().get_parent(), at + Vector3(0, 0.05, 0), Vector3.UP)
	Earshot.emit(get_parent().get_parent(), Vector3(at.x, 0.0, at.z), BreakableLamps.GLASS)

# True when a torch nobody has picked up is lighting this spot.
func lit_near(at: Vector3) -> bool:
	return things.any(func(thing): return str(thing["item"]["kind"]) == "torch" and not bool(thing["item"]["taken"]) and Vector2(thing["at"].x - at.x, thing["at"].z - at.z).length() < 3.5)

func nearest(from: Vector3) -> int:
	var best := -1
	var best_gap := REACH
	for i in range(things.size()):
		if bool(things[i]["item"]["taken"]):
			continue
		var gap: Vector3 = Vector3(things[i]["at"]) - from
		gap.y = 0.0
		if gap.length() < best_gap:
			best = i
			best_gap = gap.length()
	return best

# The prompt for something in reach; [E] takes it back into the pack.
func offer(player: Node3D, asked: bool) -> String:
	var index := nearest(player.global_position)
	if index < 0:
		return ""
	var item: Dictionary = things[index]["item"]
	if not asked:
		if str(item["kind"]) == "torch":
			return "[E] Take torch  ·  L to use, fences for %d" % Inventory.TORCH_PRICE
		return "[E] Pick up %s  ·  %.1f kg" % [label_for(item), weight_of(item)]
	var note := pick_up(index, player)
	if not note.is_empty() and is_instance_valid(player.get("combat")):
		(player.get("combat") as Node).call("notice", note)
	return ""

func pick_up(index: int, player: Node3D) -> String:
	var thing: Dictionary = things[index]
	var holder := Node3D.new()
	holder.set_meta("loot", [thing["item"]])
	var note := BodyLoot.take(holder, 0, 0, player)
	holder.free()
	if bool(thing["item"]["taken"]):
		# Armour keeps what the agent already learned about it.
		if str(thing["item"]["kind"]) == "gear" and bool(thing["item"].get("known", false)):
			var latest: Dictionary = Inventory.session["gear"].back()
			latest["known"] = true
		(thing["node"] as Node3D).queue_free()
		Effects.dust(get_parent(), thing["at"])
	return note
