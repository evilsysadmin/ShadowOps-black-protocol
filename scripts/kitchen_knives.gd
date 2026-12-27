extends Node3D
# A kitchen always has a knife lying out. Taking one gives the agent a blade for
# this job only, free, if he can get into the kitchen and is not seen doing it.
# Where they lie comes from the map: one to a kitchen, on the island's board if
# there is one and otherwise on a counter.

const Kinds = preload("res://scripts/material_kinds.gd")
const REACH := 1.7
# Counters and islands this close together are the same kitchen.
const SAME_KITCHEN := 12.0
const ON_TILE := {"kitchen_island": Vector3(0.9, 1.0, 0.25), "kitchen_counter": Vector3(0.1, 0.985, 0.6)}

var blades: Array[Node3D] = []

static func spots(map: Dictionary) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for tile: String in ON_TILE:
		for entry: Dictionary in map.get("place", []):
			if str(entry.get("tile", "")) != tile:
				continue
			var at: Array = entry["at"]
			var spot: Vector3 = Vector3(at[0], at[1], at[2]) + ON_TILE[tile]
			if not found.any(func(other: Vector3) -> bool: return other.distance_to(spot) < SAME_KITCHEN):
				found.append(spot)
	return found

func setup(map: Dictionary) -> void:
	var steel := Kinds.standard()
	steel.albedo_color = Color(0.80, 0.82, 0.86)
	steel.metallic = 0.7
	steel.roughness = 0.3
	steel.emission_enabled = true
	steel.emission = Color(0.14, 0.15, 0.17)
	var black := Kinds.standard()
	black.albedo_color = Color(0.06, 0.05, 0.05)
	for spot in spots(map):
		var root := Node3D.new()
		root.position = spot
		root.rotation.y = 0.7
		add_child(root)
		for part: Array in [[Vector3(0.042, 0.006, 0.20), Vector3(0, 0, -0.09), steel], [Vector3(0.028, 0.018, 0.11), Vector3(0, 0.006, 0.065), black]]:
			var box := BoxMesh.new()
			box.size = part[0]
			var mesh := MeshInstance3D.new()
			mesh.mesh = box
			mesh.position = part[1]
			mesh.material_override = part[2]
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mesh)
		blades.append(root)

func within_reach(from: Vector3) -> int:
	for i in blades.size():
		var gap := blades[i].global_position - from
		if blades[i].visible and absf(gap.y) < 1.5 and Vector2(gap.x, gap.z).length() <= REACH:
			return i
	return -1

# The prompt for one in reach; [E] takes it. Nobody needs two.
func offer(player: Node3D, asked: bool, armed: bool) -> String:
	var index := -1 if armed else within_reach(player.global_position)
	if index < 0:
		return ""
	if not asked:
		return "[E] Take kitchen knife"
	blades[index].visible = false
	player.set("blade_found", true)
	player.call("act_openly", 0.8)
	player.call("play_cue", "latch", 0.4)
	return ""
