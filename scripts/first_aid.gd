extends Node3D
# First-aid kits listed in a level file. Guards shoot for real now, so a kit on
# the floor is the only way to get health back during a job. One use each.

const Effects = preload("res://scripts/effects.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

const REACH := 1.5
const HEAL := 40
# Medicine: patching himself up with nothing but what is in his pockets.
const PATCH_SECONDS := 5.0
const PATCH_HEAL := 40
const PATCH_STILL := 0.3
const Progress = preload("res://scripts/progress.gd")

var kits: Array[Dictionary] = []
var patched := false
var patching := 0.0
var patch_health := 0

func setup(entries: Array) -> void:
	for entry in entries:
		var at := Vector3(entry[0], entry[1], entry[2])
		kits.append({"at": at, "node": build_kit(at), "used": false})

func build_kit(at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "FirstAidKit"
	root.position = at + Vector3(0, 0.09, 0)
	add_child(root)
	var shell := Kinds.standard()
	shell.albedo_color = Color(0.86, 0.88, 0.86)
	shell.roughness = 0.6
	var cross := Kinds.standard()
	cross.albedo_color = Color(0.78, 0.10, 0.10)
	cross.emission_enabled = true
	cross.emission = Color(0.78, 0.10, 0.10)
	cross.emission_energy_multiplier = 0.5
	root.add_child(piece(Vector3(0.40, 0.18, 0.28), Vector3.ZERO, shell))
	root.add_child(piece(Vector3(0.19, 0.012, 0.06), Vector3(0, 0.096, 0), cross))
	root.add_child(piece(Vector3(0.06, 0.012, 0.19), Vector3(0, 0.096, 0), cross))
	var tag := Label3D.new()
	tag.text = "FIRST AID"
	tag.position.y = 0.55
	tag.pixel_size = 0.004
	tag.font_size = 28
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color(0.55, 0.95, 0.80)
	tag.visibility_range_end = 7.0
	root.add_child(tag)
	return root

func piece(size: Vector3, at: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = at
	return mesh

func nearest(from: Vector3) -> int:
	var best := -1
	var best_gap := REACH
	for i in range(kits.size()):
		if kits[i]["used"]:
			continue
		var gap: Vector3 = Vector3(kits[i]["at"]) - from
		gap.y = 0.0
		if gap.length() < best_gap:
			best = i
			best_gap = gap.length()
	return best

# The prompt for a kit in reach. Using it needs the agent to be hurt.
func offer(player: Node3D, asked: bool) -> String:
	var index := nearest(player.global_position)
	if index < 0:
		return ""
	var health := int(player.get("health"))
	var most := int(player.get("maximum_health"))
	var wounded := bool(player.call("wounded"))
	if health >= most and not wounded:
		return "First-aid kit · you are not hurt"
	if not asked:
		return "[E] Use first-aid kit (+%d health, binds wounds)" % (HEAL + Progress.heal_bonus())
	use(index, player)
	return ""

# Once a job, with the Medicine skill and no kit in reach. A press starts it;
# moving off or being hit loses the work, not the chance.
func patch(player: CharacterBody3D, asked: bool, delta: float) -> String:
	var hurt := int(player.get("health")) > 0 and (int(player.get("health")) < int(player.get("maximum_health")) or bool(player.call("wounded")))
	if patched or not hurt or not Progress.has("medicine"):
		patching = 0.0
		return ""
	var still := Vector2(player.velocity.x, player.velocity.z).length() < PATCH_STILL
	if patching > 0.0 and (not still or int(player.get("health")) < patch_health):
		patching = 0.0
	if patching <= 0.0:
		if not asked or not still:
			return "[E] Patch yourself up (hold still)"
		patch_health = int(player.get("health"))
	patching += delta / Progress.hand_factor()
	player.call("act_openly", 0.3)
	if patching < PATCH_SECONDS:
		return "Patching up… %d%% — stay still" % int(100.0 * patching / PATCH_SECONDS)
	patched = true
	patching = 0.0
	player.set("health", mini(int(player.get("maximum_health")), int(player.get("health")) + PATCH_HEAL))
	player.call("clear_wounds")
	player.call("play_cue", "heal")
	return ""

func use(index: int, player: Node3D) -> void:
	kits[index]["used"] = true
	(kits[index]["node"] as Node3D).hide()
	player.set("health", mini(int(player.get("maximum_health")), int(player.get("health")) + HEAL + Progress.heal_bonus()))
	player.call("clear_wounds")
	player.call("play_cue", "heal")
	Effects.pickup(get_parent().get_parent(), player.global_position + Vector3(0, 0.9, 0))

func remaining() -> int:
	return kits.filter(func(kit): return not kit["used"]).size()
