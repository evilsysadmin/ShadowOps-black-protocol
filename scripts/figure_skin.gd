extends Skeleton3D
# On light graphics a person is drawn as one skinned mesh per material instead of
# twenty-odd separate pieces: every draw call saved counts on a laptop's browser.
# The pieces stay where they are, hidden, and the joints still move them; each
# bone only copies its joint. release() puts the pieces back before anything
# changes them (a fall, a ragdoll, a body being stripped).

const MeshData = preload("res://scripts/mesh_data.gd")
const NAME := "Skinned"

# Outfits repeat: the same pieces on the same joints are the same mesh.
static var cache: Dictionary = {}

var rig: Node3D
var joints: Array[Node3D] = []
var hidden_pieces: Array[MeshInstance3D] = []
var posed: Array[Transform3D] = []

# Returns null when there is nothing worth joining.
static func attach(figure: Node3D, hosts: Array[Node3D], skipped: Array) -> Skeleton3D:
	# Material -> [[piece, bone], ...]
	var groups := {}
	for bone in hosts.size():
		for child in hosts[bone].get_children():
			var piece := child as MeshInstance3D
			if piece == null or not str(piece.name).begins_with("Authored") or piece in skipped or not piece.visible or piece.material_overlay != null:
				continue
			var mesh := piece.mesh as ArrayMesh
			if mesh == null or mesh.get_surface_count() != 1 or mesh.get_blend_shape_count() > 0:
				continue
			var material := piece.get_active_material(0)
			if material == null:
				continue
			if not groups.has(material):
				groups[material] = []
			groups[material].append([piece, bone])
	var worth := false
	for material in groups:
		worth = worth or groups[material].size() > 1
	if not worth:
		return null
	var made: Skeleton3D = load("res://scripts/figure_skin.gd").new()
	made.name = NAME
	made.rig = figure
	made.joints = hosts
	var skin := Skin.new()
	for bone in hosts.size():
		made.add_bone("joint%d" % bone)
		skin.add_bind(bone, Transform3D.IDENTITY)
	figure.add_child(made)
	for material: Material in groups:
		var members: Array = groups[material]
		if members.size() < 2:
			continue
		var drawn := MeshInstance3D.new()
		drawn.mesh = joined(members)
		drawn.material_override = material
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for member in members:
			var piece: MeshInstance3D = member[0]
			if piece.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			piece.visible = false
			made.hidden_pieces.append(piece)
		drawn.skin = skin
		made.add_child(drawn)
		drawn.skeleton = NodePath("..")
	made.follow()
	return made

# Each piece in its joint's own space, tied wholly to that joint's bone.
static func joined(members: Array) -> ArrayMesh:
	var key := ""
	for member in members:
		var piece: MeshInstance3D = member[0]
		key += "%d@%s:%d;" % [piece.mesh.get_instance_id(), piece.transform, member[1]]
	if cache.has(key):
		return cache[key]
	var parts: Array = members.map(func(member: Array) -> Array: return [member[0].mesh, member[0].transform])
	# The merge keeps the far-away versions the pieces already have.
	var flat: ArrayMesh = load("res://scripts/character_visual.gd").merged_with_lods(parts)
	var arrays := MeshData.of(flat).duplicate()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for member in members:
		var count := (MeshData.of(member[0].mesh)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for vertex in count:
			bones.append_array([member[1], 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], flat.get_meta("levels0", {}))
	MeshData.keep(mesh, 0, arrays)
	cache[key] = mesh
	return mesh

func _ready() -> void:
	# After whatever posed the figure this tick.
	process_physics_priority = 100

func _physics_process(_delta: float) -> void:
	if is_visible_in_tree():
		follow()

func follow() -> void:
	posed.resize(joints.size())
	for bone in joints.size():
		var joint := joints[bone]
		var at := joint.transform
		var above := joint.get_parent() as Node3D
		while above != rig and above != null:
			at = above.transform * at
			above = above.get_parent() as Node3D
		if at != posed[bone]:
			posed[bone] = at
			set_bone_pose_position(bone, at.origin)
			set_bone_pose_rotation(bone, at.basis.get_rotation_quaternion())
			set_bone_pose_scale(bone, at.basis.get_scale())

func release() -> void:
	for piece in hidden_pieces:
		if is_instance_valid(piece):
			piece.visible = true
	hidden_pieces.clear()
	get_parent().remove_child(self)
	queue_free()
