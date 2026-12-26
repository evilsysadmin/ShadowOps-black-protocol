extends Node
# Poses the agent aiming, as in play, and writes him to /tmp/menu_agent.glb for
# tools/render_menu_backdrop.py.
const Rig = preload("res://scripts/character_visual.gd")
const Agent = preload("res://scripts/agent.gd")
const Weapons = preload("res://scripts/weapons.gd")

func _ready() -> void:
	var model: Node3D = Rig.new()
	var carried: Dictionary = Weapons.definition("service_pistol")
	model.set("weapon_model", carried["model"])
	model.set("support_grip", Weapons.support_grip("service_pistol"))
	model.set("blade_extra", Weapons.blade("service_pistol"))
	model.set("weapon_muzzle", carried["muzzle"])
	add_child(model)
	model.call("build", Agent.SUIT, Agent.TROUSERS)
	model.set("drawn", true)
	for i in 90:
		model.call("animate_pose", 1.0 / 30.0, 0.0, false, true, false)
		await get_tree().process_frame
	prune(model)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var failed := document.append_from_scene(model, state)
	if failed == OK:
		failed = document.write_to_filesystem(state, "/tmp/menu_agent.glb")
	get_tree().quit(failed)

# Hidden pieces would be exported as if worn.
func prune(node: Node) -> void:
	for child in node.get_children():
		if child is Node3D and not child.visible:
			node.remove_child(child)
			child.free()
		else:
			prune(child)
