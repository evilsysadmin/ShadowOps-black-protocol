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

const REACH := 1.6
const SCATTER := 0.9

# {"item": body-loot style entry, "node": Node3D, "at": Vector3, "known": bool}
var things: Array[Dictionary] = []

# Put an entry down near a point. The item uses the body loot's own shape:
# {"kind": "weapon"|"gear"|"lot"|"lure"|"health", ...}.
func leave(item: Dictionary, near: Vector3, facing := 0.0) -> Dictionary:
	var spot := near + Vector3(sin(facing), 0.0, cos(facing)) * 0.5
	spot += Vector3(randf_range(-SCATTER, SCATTER) * 0.4, 0.0, randf_range(-SCATTER, SCATTER) * 0.4)
	item = item.duplicate()
	item["taken"] = false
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
	return Inventory.DRESSING_WEIGHT

func build(item: Dictionary, at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Dropped"
	root.position = at + Vector3(0, 0.03, 0)
	root.rotation.y = randf() * TAU
	add_child(root)
	var tint := Color(0.55, 0.62, 0.68)
	var size := Vector3(0.12, 0.05, 0.12)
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
		var mat := StandardMaterial3D.new()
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
