extends StaticBody3D

const MeshKit = preload("res://scripts/mesh_kit.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

var health := 3
var panel: Node3D
var ring_materials: Array[StandardMaterial3D] = []
var status: Label3D

func _ready() -> void:
	var bounds := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.65, 1.5, 0.2)
	bounds.shape = shape
	bounds.position.y = 0.85
	add_child(bounds)
	build_stand()
	panel = Node3D.new()
	panel.position.y = 0.85
	add_child(panel)
	build_silhouette()
	status = Label3D.new()
	status.position.y = 1.85
	status.font_size = 42
	status.pixel_size = 0.004
	status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(status)
	update_visual()

func flat(colour: Color, rough := 0.8) -> StandardMaterial3D:
	var mat := Kinds.standard()
	mat.albedo_color = colour
	mat.roughness = rough
	return mat

func piece(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, turn := Vector3.ZERO) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = at
	instance.rotation = turn
	parent.add_child(instance)

# A wooden frame on a base plate, so the board is not a slab floating in the room.
func build_stand() -> void:
	var wood := flat(Color(0.3, 0.2, 0.12))
	var iron := flat(Color(0.12, 0.12, 0.13), 0.5)
	piece(self, MeshKit.beveled_box(Vector3(0.7, 0.05, 0.4)), iron, Vector3(0, 0.025, 0))
	for side in [-1.0, 1.0]:
		piece(self, MeshKit.beveled_box(Vector3(0.06, 0.55, 0.06)), wood, Vector3(side * 0.22, 0.32, -0.03))
	piece(self, MeshKit.beveled_box(Vector3(0.56, 0.05, 0.05)), wood, Vector3(0, 0.55, -0.03))

# A paper man-shaped board with scoring rings on both faces; the rings change colour when it is down.
func build_silhouette() -> void:
	var paper := flat(Color(0.78, 0.74, 0.62))
	var edge := flat(Color(0.2, 0.17, 0.12))
	piece(panel, MeshKit.beveled_box(Vector3(0.6, 0.92, 0.04)), paper, Vector3(0, -0.16, 0))
	piece(panel, MeshKit.beveled_box(Vector3(0.62, 0.06, 0.05)), edge, Vector3(0, 0.32, 0))
	var head := SphereMesh.new()
	head.radius = 0.15
	head.height = 0.3
	head.radial_segments = 16
	head.rings = 8
	piece(panel, head, paper, Vector3(0, 0.47, 0), Vector3.ZERO)
	(panel.get_child(panel.get_child_count() - 1) as Node3D).scale = Vector3(1.0, 1.1, 0.16)
	piece(panel, MeshKit.beveled_box(Vector3(0.12, 0.18, 0.04)), paper, Vector3(0, 0.37, 0))
	var ring_colour := [Color(0.7, 0.2, 0.15), Color(0.9, 0.88, 0.8), Color(0.7, 0.2, 0.15), Color(0.9, 0.88, 0.8)]
	var radii := [0.26, 0.2, 0.14, 0.08]
	for face in [1.0, -1.0]:
		for i in range(radii.size()):
			var disc := CylinderMesh.new()
			disc.top_radius = radii[i]
			disc.bottom_radius = radii[i]
			disc.height = 0.004
			disc.radial_segments = 24
			var mat := flat(ring_colour[i])
			if i % 2 == 0:
				ring_materials.append(mat)
			piece(panel, disc, mat, Vector3(0, -0.02, face * (0.022 + 0.001 * i)), Vector3(PI * 0.5, 0, 0))

func receive_hit(amount: int) -> void:
	if health <= 0:
		return
	health = maxi(0, health - amount)
	update_visual()
	if health == 0:
		collision_layer = 0
		panel.rotation.x = PI * 0.5

func update_visual() -> void:
	var tint := Color(0.7, 0.2, 0.15) if health > 0 else Color(0.15, 0.48, 0.37)
	for mat in ring_materials:
		mat.albedo_color = tint
	status.text = "TRAINING TARGET %d/3" % health if health > 0 else "TARGET DOWN"
