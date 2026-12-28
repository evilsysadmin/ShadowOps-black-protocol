extends Skeleton3D
# A person is drawn as one skinned mesh per material instead of twenty-odd
# separate pieces: fewer draw calls, and cloth and skin bend at the joints
# rather than sliding over one another like a doll's. The pieces stay where
# they are, hidden, and the joints still move them; each bone only copies its
# joint. release() puts the pieces back before anything changes them (a fall,
# a ragdoll, a body being stripped).

const MeshData = preload("res://scripts/mesh_data.gd")
const NAME := "Skinned"
# How far above and below an elbow or knee the two sides share the bend.
const ELBOW_BAND := 0.055
const KNEE_BAND := 0.070
# A limb's head is held partly by the trunk, and the trunk around it goes partly
# with the limb: [band on the limb, reach on the trunk, most the trunk gives].
const SHOULDER_HOLD := [0.060, 0.090, 0.30]
const HIP_HOLD := [0.090, 0.110, 0.45]
# The foot of the neck stays in the collar when the head turns: how far below the
# head joint it starts to hold, and where it is wholly the trunk's.
const NECK_HOLD := [0.120, 0.165]

# Outfits repeat: the same pieces on the same joints are the same mesh.
static var cache: Dictionary = {}

var rig: Node3D
var joints: Array[Node3D] = []
var hidden_pieces: Array[MeshInstance3D] = []
var posed: Array[Transform3D] = []
# The player moves every frame, not every tick: his bones follow what is drawn.
var every_frame := false

# Where each joint is when nothing is bent, in the figure's own space.
static func rest_of(figure: Node3D, hosts: Array[Node3D]) -> PackedVector3Array:
	var out := PackedVector3Array()
	for joint in hosts:
		var at := Vector3.ZERO
		var node := joint
		while node != figure and node != null:
			at += node.position
			node = node.get_parent() as Node3D
		out.append(at)
	return out

# [limb bone, bone above it, "hinge" or "root", settings]
static func seams_of(figure: Node3D, hosts: Array[Node3D]) -> Array:
	var out: Array = []
	var torso := hosts.find(figure.get("torso"))
	out.append([hosts.find(figure.get("head")), torso, "neck", NECK_HOLD])
	for side in 2:
		var shoulder := hosts.find(figure.get("shoulders")[side])
		var elbow := hosts.find(figure.get("elbows")[side])
		var thigh := hosts.find(figure.get("thighs")[side])
		var knee := hosts.find(figure.get("knees")[side])
		out.append([elbow, shoulder, "hinge", ELBOW_BAND])
		out.append([knee, thigh, "hinge", KNEE_BAND])
		out.append([shoulder, torso, "root", SHOULDER_HOLD])
		out.append([thigh, torso, "root", HIP_HOLD])
	return out

# The other bone a vertex leans on, and how much: [bone, weight].
static func lean(at: Vector3, bone: int, rest: PackedVector3Array, seams: Array) -> Array:
	for seam: Array in seams:
		var limb: int = seam[0]
		var above: int = seam[1]
		if bone != limb and bone != above:
			continue
		var centre := rest[limb]
		if seam[2] == "neck":
			var span: Array = seam[3]
			var stays := smoothstep(span[0], span[1], centre.y - at.y) if bone == limb else 0.0
			if stays > 0.0:
				return [above, stays]
			continue
		if seam[2] == "hinge":
			var band: float = seam[3]
			# Only by height: two surfaces that meet move together.
			if absf(at.y - centre.y) >= band or Vector2(at.x - centre.x, at.z - centre.z).length() > 0.16:
				continue
			var down := smoothstep(0.0, 1.0, (centre.y + band - at.y) / (2.0 * band))
			return [above, 1.0 - down] if bone == limb else [limb, down]
		var hold: Array = seam[3]
		if bone == limb:
			var held := 0.5 * smoothstep(0.0, 1.0, (at.y - (centre.y - hold[0])) / (2.0 * hold[0]))
			if held > 0.0:
				return [above, held]
		elif at.x * centre.x > 0.0:
			var near := at.distance_to(centre)
			var given: float = hold[2] * (1.0 - smoothstep(hold[1] * 0.4, hold[1], near))
			if given > 0.0:
				return [limb, given]
	return [bone, 0.0]

# Returns null when there is nothing worth joining.
static func attach(figure: Node3D, hosts: Array[Node3D], skipped: Array, smooth := false) -> Skeleton3D:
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
	if groups.is_empty():
		return null
	var made: Skeleton3D = load("res://scripts/figure_skin.gd").new()
	made.name = NAME
	made.every_frame = smooth
	made.rig = figure
	made.joints = hosts
	var rest := rest_of(figure, hosts)
	var seams := seams_of(figure, hosts)
	var skin := Skin.new()
	for bone in hosts.size():
		made.add_bone("joint%d" % bone)
		skin.add_bind(bone, Transform3D(Basis.IDENTITY, -rest[bone]))
	figure.add_child(made)
	for material: Material in groups:
		var members: Array = groups[material]
		var drawn := MeshInstance3D.new()
		drawn.mesh = joined(members, rest, seams)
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

# The pieces stood where their joints rest, each vertex tied to its joint's bone
# and, near a joint, partly to the bone on the other side of it.
static func joined(members: Array, rest: PackedVector3Array, seams: Array) -> ArrayMesh:
	var key := "%s|" % [rest]
	for member in members:
		var piece: MeshInstance3D = member[0]
		key += "%d@%s:%d;" % [piece.mesh.get_instance_id(), piece.transform, member[1]]
	if cache.has(key):
		return cache[key]
	var parts: Array = members.map(func(member: Array) -> Array: return [member[0].mesh, member[0].transform])
	# The merge keeps the far-away versions the pieces already have.
	var flat: ArrayMesh = load("res://scripts/character_visual.gd").merged_with_lods(parts)
	var arrays := MeshData.of(flat).duplicate()
	var points: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	bones.resize(points.size() * 4)
	weights.resize(points.size() * 4)
	var vertex := 0
	for member in members:
		var bone: int = member[1]
		var count := (MeshData.of(member[0].mesh)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for i in count:
			points[vertex] += rest[bone]
			var shared: Array = lean(points[vertex], bone, rest, seams)
			bones[vertex * 4] = bone
			bones[vertex * 4 + 1] = shared[0]
			weights[vertex * 4] = 1.0 - shared[1]
			weights[vertex * 4 + 1] = shared[1]
			vertex += 1
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	var levels: Dictionary = flat.get_meta("levels0", {})
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], levels)
	MeshData.keep(mesh, 0, arrays)
	mesh.set_meta("levels0", levels)
	cache[key] = mesh
	return mesh

func _ready() -> void:
	# After whatever posed the figure this tick.
	process_physics_priority = 100
	process_priority = 100
	set_process(every_frame)
	set_physics_process(not every_frame)

func _physics_process(_delta: float) -> void:
	if is_visible_in_tree():
		follow()

func _process(_delta: float) -> void:
	if is_visible_in_tree():
		follow()

func follow() -> void:
	posed.resize(joints.size())
	var drawn := every_frame and is_inside_tree()
	var into := rig.get_global_transform_interpolated().affine_inverse() if drawn else Transform3D.IDENTITY
	for bone in joints.size():
		var joint := joints[bone]
		var at := joint.transform
		if drawn:
			at = into * joint.get_global_transform_interpolated()
		else:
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
