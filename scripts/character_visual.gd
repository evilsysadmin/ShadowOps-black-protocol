extends Node3D

const MeshKit = preload("res://scripts/mesh_kit.gd")
# Lightweight procedural visual rig, independent of the character collider.
var hips: Node3D
var torso: Node3D
var thighs: Array[Node3D] = []
var knees: Array[Node3D] = []
var ankles: Array[Node3D] = []
const UPPER_LEG := 0.42
const LOWER_LEG := 0.365
const ANKLE_FLOOR_HEIGHT := 0.09
const FOOT_MAX_HEIGHT_DELTA := 0.12
const FOOT_MIN_NORMAL_Y := 0.995
var foot_anchors: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var foot_planted: Array[bool] = [false, false]
var foot_released: Array[bool] = [false, false]
var foot_weights: Array[float] = [0.0, 0.0]
var foot_ik_blend := 0.0
var shoulders: Array[Node3D] = []
var elbows: Array[Node3D] = []
var phase := 0.0
var idle_phase := 0.0
var stride := 0.0
var run_blend := 0.0
var cover_blend := 0.0
var brake_blend := 0.0
var turn_blend := 0.0
var previous_speed := 0.0
var previous_world_travel := Vector2.ZERO
# Local visual-space travel: X is right, negative Y is forward.
var gait_direction := Vector2(0.0, -1.0)
var stance := 0.0
var aim_blend := 0.0
var shot_pose := 0.0
var reload_pose := 0.0
var reload_visual_progress := 0.0
var impact_pose := 0.0
var impact_direction := Vector2.ZERO
const COLLAPSE_DURATION := 0.55
var collapsing := false
var collapse_elapsed := 0.0
var collapse_side := 1.0
var collapse_pitch := 0.0
var collapse_start_hips := Vector3.ZERO
var collapse_joints: Array[Node3D] = []
var collapse_rest: Array[Vector3] = []
var held_prop: Node3D
var outfit: Node3D
var head: Node3D
var tailoring: Node3D
var visual_profile := "agent"
# Set before build() to dress the rig with Blender-authored meshes: "agent",
# "guard", "clerk", "guest", "handler" or "rook". Empty keeps the procedural rig.
var look := ""
const NECK_LIFT := 0.03
const AUTHORED_SKIN := Color(0.58, 0.39, 0.29)
const AUTHORED_HAIR := Color(0.075, 0.060, 0.048)
const AUTHORED_FILES := ["res://assets/characters/agent.glb", "res://assets/characters/wardrobe.glb"]
const SUIT_PARTS := ["Chest", "Shirt", "Tie", "LapelL", "LapelR", "PocketL", "PocketR", "Button0",
	"Button1", "Pelvis", "Neck", "Head", "Ears", "Hair"]
const LIMB_PARTS := ["UpperArm", "Forearm", "Cuff", "Hand", "Thigh", "Shin", "Shoe", "Sole"]
# Torso and head pieces swapped per look, plus skin and hair colours.
const LOOKS := {
	"agent": {"drop": [], "add": [], "limb_add": []},
	"guard": {"drop": ["Shirt", "Tie", "LapelL", "LapelR", "PocketL", "PocketR", "Button0", "Button1", "Hair"],
		"add": ["Vest", "StrapL", "StrapR", "CollarL", "CollarR", "Pouch0", "Pouch1", "Pouch2", "Radio",
			"Badge", "Belt", "Cap", "Brim", "Crop"], "limb_add": ["Boot"],
		"skin": Color(0.46, 0.30, 0.22), "plain_cuffs": true},
	"clerk": {"drop": ["Hair"], "add": ["Bun", "NameBadge"], "limb_add": [],
		"skin": Color(0.72, 0.52, 0.41), "hair": Color(0.20, 0.08, 0.035)},
	"guest": {"drop": ["Tie", "PocketL", "PocketR"], "add": ["CoatSkirt", "Scarf", "ScarfEnd"], "limb_add": [],
		"skin": Color(0.64, 0.46, 0.36), "hair": Color(0.36, 0.34, 0.31)},
	"handler": {"drop": [], "add": ["Glasses"], "limb_add": [],
		"skin": Color(0.65, 0.46, 0.35), "hair": Color(0.36, 0.36, 0.35)},
	"rook": {"drop": ["Tie", "LapelL", "LapelR", "PocketL", "PocketR", "Button0", "Button1"],
		"add": ["Beard", "Zip", "FlapL", "FlapR"], "limb_add": [],
		"skin": Color(0.56, 0.37, 0.27), "hair": Color(0.13, 0.09, 0.065), "shirt": Color(0.075, 0.080, 0.085)},
}
static var authored_meshes: Dictionary = {}
var mouth: MeshInstance3D
var mouth_rest := 0.011
var jaw: Node3D
var eyes: Array[Node3D] = []
var brows: Array[MeshInstance3D] = []
var brow_rest: Array[Vector3] = []
var facial_clock := 0.0
const BLINK_PERIOD := 4.7

func build(uniform: Color, trousers: Color, security := false, equipment := "", profile := "agent") -> void:
	visual_profile = "security" if security else (profile if profile in ["handler", "rook"] else "agent")
	var cloth := make_material(uniform)
	var pants := make_material(trousers)
	# A thin edge light separates figures from dark rooms; cloth only, since
	# on the small facial forms it reads as rings around the eyes.
	for fabric in [cloth, pants]:
		fabric.rim_enabled = true
		fabric.rim = 0.45
		fabric.rim_tint = 0.5
	var skin := make_material(Color(0.65, 0.46, 0.35) if visual_profile == "handler" else Color(0.58, 0.39, 0.29))
	var hair := make_material(Color(0.25, 0.25, 0.24) if visual_profile == "handler" else Color(0.075, 0.060, 0.048))
	if visual_profile == "rook":
		hair.albedo_color = Color(0.13, 0.09, 0.065)
	var leather := make_material(Color(0.055, 0.065, 0.07))
	var trim := make_material(Color(0.28, 0.32, 0.34))
	var shirt := make_material(Color(0.55, 0.57, 0.56))
	leather.roughness = 0.48
	trim.metallic = 0.30
	trim.roughness = 0.55
	hips = joint(self, Vector3(0, 0.89, 0))
	torso = joint(hips, Vector3.ZERO)
	# One continuous pelvis and chest instead of stacked balls.
	loft(torso, [[0.13, 0.180, 0.128, 0.0], [0.02, 0.198, 0.140, 0.0], [-0.08, 0.130, 0.100, 0.0]], pants)
	loft(torso, [[0.66, 0.072, 0.072, 0.0], [0.62, 0.150, 0.105, 0.0], [0.55, 0.268, 0.142, 0.0], [0.45, 0.262, 0.158, 0.0], [0.30, 0.205, 0.140, 0.0], [0.16, 0.180, 0.125, 0.0], [0.11, 0.182, 0.128, 0.0]], cloth)
	cuboid(torso, Vector3(0, 0.13, 0), Vector3(0.372, 0.05, 0.264), leather)
	cuboid(torso, Vector3(0, 0.13, -0.15), Vector3(0.075, 0.047, 0.025), trim)
	ellipsoid(torso, Vector3(0, 0.62, 0), Vector3(0.14, 0.19, 0.14), skin)
	var dark := make_material(Color(0.12, 0.10, 0.09))
	head = joint(torso, Vector3(0, 0.76, 0))
	head.name = "Head"
	build_face(skin, hair, dark)
	tailoring = joint(torso, Vector3.ZERO)
	tailoring.name = "Tailoring"
	for side in [-1.0, 1.0]:
		# Subtle fitted shoulder panel and seam; attached to torso, not collider.
		cuboid(tailoring, Vector3(side * 0.18, 0.32, 0.147), Vector3(0.015, 0.24, 0.012), dark)
	if security:
		cuboid(torso, Vector3(-0.13, 0.45, -0.157), Vector3(0.075, 0.09, 0.02), trim)
		cuboid(torso, Vector3(0, 0.37, 0.17), Vector3(0.29, 0.28, 0.08), leather)
		cuboid(torso, Vector3(0, 0.832, -0.14), Vector3(0.22, 0.025, 0.13), leather)
		ellipsoid(torso, Vector3(0, 0.85, 0), Vector3(0.29, 0.11, 0.29), cloth)
		cuboid(tailoring, Vector3(0.13, 0.46, -0.158), Vector3(0.065, 0.035, 0.018), trim)
		cuboid(tailoring, Vector3(-0.15, 0.25, -0.147), Vector3(0.085, 0.052, 0.025), leather)
	elif visual_profile == "rook":
		# Field jacket and high-neck knit instead of the handler's suit and tie.
		ellipsoid(tailoring, Vector3(0, 0.57, -0.01), Vector3(0.23, 0.15, 0.23), leather)
		cuboid(tailoring, Vector3(0, 0.39, -0.166), Vector3(0.023, 0.34, 0.025), trim)
		for side in [-1.0, 1.0]:
			cuboid(tailoring, Vector3(side * 0.135, 0.38, -0.151), Vector3(0.12, 0.12, 0.035), cloth)
			cuboid(tailoring, Vector3(side * 0.135, 0.44, -0.173), Vector3(0.13, 0.035, 0.022), leather)
	else:
		cuboid(torso, Vector3(0, 0.49, -0.155), Vector3(0.115, 0.20, 0.025), shirt)
		for side in [-1.0, 1.0]:
			var lapel := joint(torso, Vector3(side * 0.085, 0.47, -0.164))
			lapel.rotation.z = side * 0.28
			cuboid(lapel, Vector3.ZERO, Vector3(0.065, 0.21, 0.025), leather)
		cuboid(torso, Vector3(0, 0.43, -0.178), Vector3(0.036, 0.17, 0.025), dark)
		for y in [0.23, 0.30]:
			ellipsoid(tailoring, Vector3(0.028, y, -0.162), Vector3(0.020, 0.020, 0.012), trim)
		for side in [-1.0, 1.0]:
			cuboid(tailoring, Vector3(side * 0.128, 0.245, -0.149), Vector3(0.105, 0.026, 0.020), leather)
	for side in [-1.0, 1.0]:
		var thigh := joint(hips, Vector3(side * 0.125, 0, 0))
		thighs.append(thigh)
		loft(thigh, [[0.04, 0.080, 0.090, 0.0], [-0.05, 0.108, 0.115, 0.0], [-0.22, 0.090, 0.098, 0.0], [-0.40, 0.068, 0.074, 0.0], [-0.46, 0.055, 0.060, 0.0]], pants)
		var knee := joint(thigh, Vector3(0, -UPPER_LEG, 0))
		knees.append(knee)
		loft(knee, [[0.045, 0.060, 0.064, 0.0], [-0.01, 0.070, 0.076, 0.0], [-0.11, 0.076, 0.086, 0.010], [-0.25, 0.058, 0.062, 0.004], [-0.37, 0.052, 0.054, 0.0]], pants)
		var ankle := joint(knee, Vector3(0, -LOWER_LEG, 0))
		ankles.append(ankle)
		cuboid(ankle, Vector3(0, -0.028, -0.055), Vector3(0.155, 0.085, 0.29), leather)
		cuboid(ankle, Vector3(0, -0.047, 0.018), Vector3(0.14, 0.10, 0.11), leather)
		cuboid(ankle, Vector3(0, -0.07, -0.055), Vector3(0.160, 0.035, 0.300), leather)
		var shoulder := joint(torso, Vector3(side * 0.265, 0.49, 0))
		shoulders.append(shoulder)
		var arm := joint(shoulder, Vector3(side * 0.030, 0, 0))
		loft(arm, [[0.065, 0.040, 0.055, 0.0], [0.020, 0.082, 0.094, 0.0], [-0.12, 0.072, 0.078, 0.0], [-0.27, 0.055, 0.060, 0.0], [-0.33, 0.048, 0.052, 0.0]], cloth)
		var elbow := joint(shoulder, Vector3(side * 0.035, -0.29, 0))
		elbows.append(elbow)
		loft(elbow, [[0.04, 0.050, 0.054, 0.0], [-0.04, 0.066, 0.070, 0.0], [-0.20, 0.046, 0.050, 0.0], [-0.25, 0.044, 0.046, 0.0]], cloth)
		cuboid(elbow, Vector3(0, -0.243, 0), Vector3(0.094, 0.028, 0.100), shirt)
		ellipsoid(elbow, Vector3(0, -0.30, 0), Vector3(0.105, 0.15, 0.115), skin)
		ellipsoid(elbow, Vector3(-side * 0.043, -0.28, -0.027), Vector3(0.038, 0.075, 0.054), skin)
		cuboid(elbow, Vector3(side * 0.061, -0.228, 0.014), Vector3(0.014, 0.024, 0.024), trim)
	# Stylized presentation-only prop, attached to the hand rig.
	held_prop = joint(elbows[1], Vector3(0, -0.33, -0.035))
	cuboid(held_prop, Vector3(0, -0.075, 0), Vector3(0.065, 0.22, 0.10), trim)
	cuboid(held_prop, Vector3(0, 0.015, 0.025), Vector3(0.065, 0.10, 0.09), leather)
	held_prop.hide()
	outfit = joint(torso, Vector3.ZERO)
	outfit.name = "FieldOutfit"
	match equipment:
		"light_armor":
			cuboid(outfit, Vector3(0, 0.36, -0.19), Vector3(0.36, 0.32, 0.095), leather)
			cuboid(outfit, Vector3(0, 0.36, 0.18), Vector3(0.37, 0.34, 0.09), leather)
			for side in [-1.0, 1.0]:
				cuboid(outfit, Vector3(side * 0.16, 0.55, 0), Vector3(0.065, 0.055, 0.34), trim)
		"utility_rig":
			for side in [-1.0, 1.0]:
				cuboid(outfit, Vector3(side * 0.17, 0.19, 0.05), Vector3(0.14, 0.15, 0.15), leather)
			cuboid(outfit, Vector3(0, 0.28, 0.22), Vector3(0.27, 0.27, 0.16), leather)
		"quiet_kit":
			for side in [-1.0, 1.0]:
				cuboid(outfit, Vector3(side * 0.19, 0.24, 0.04), Vector3(0.075, 0.14, 0.19), trim)
			cuboid(outfit, Vector3(0, 0.50, 0.18), Vector3(0.18, 0.10, 0.07), leather)
	if not look.is_empty():
		apply_authored(cloth, pants)

# Swaps the procedural body for the authored one, keeping the animated face
# parts, the held prop and the selected equipment.
func apply_authored(cloth: StandardMaterial3D, pants: StandardMaterial3D) -> void:
	seat_face_features(LOOKS[look])
	var keep: Array[Node] = [held_prop, outfit, mouth]
	keep.append_array(eyes)
	keep.append_array(brows)
	for mesh in find_children("*", "MeshInstance3D", true, false):
		if not keep.any(func(node: Node) -> bool: return node == mesh or node.is_ancestor_of(mesh)):
			mesh.get_parent().remove_child(mesh)
			mesh.free()
	var style: Dictionary = LOOKS[look]
	var tints := {"jacket": cloth, "trousers": pants}
	for surface in ["skin", "hair", "shirt"]:
		if style.has(surface):
			tints[surface] = make_material(style[surface])
	if style.get("plain_cuffs", false):
		tints["shirt"] = cloth
	for part in SUIT_PARTS:
		if not part in style["drop"]:
			attach_part(part, head if part in ["Head", "Ears", "Hair"] else torso, tints)
	for part in style["add"]:
		attach_part(part, head if part in ["Cap", "Brim", "Crop", "Bun", "Glasses", "Beard"] else torso, tints)
	for i in range(2):
		var tag := "L" if i == 0 else "R"
		var joints := {"UpperArm": shoulders[i], "Forearm": elbows[i], "Cuff": elbows[i], "Hand": elbows[i],
			"Thigh": thighs[i], "Shin": knees[i], "Shoe": ankles[i], "Sole": ankles[i], "Boot": ankles[i]}
		for part in LIMB_PARTS + style["limb_add"]:
			attach_part(part + tag, joints[part], tints)

func attach_part(part: String, host: Node3D, tints: Dictionary) -> void:
	var meshes := load_authored_meshes()
	if not meshes.has(part):
		push_warning("Missing character part: " + part)
		return
	var mesh := MeshInstance3D.new()
	mesh.name = "Authored" + part
	mesh.mesh = meshes[part]
	# Deployment colours still come from the rig's caller.
	var surface: String = mesh.mesh.surface_get_material(0).resource_name
	mesh.material_override = tints.get(surface)
	host.add_child(mesh)

# The animated eyes, brows and mouth sit on the authored face, which is
# narrower than the old stacked forms and stands on a visible neck.
func seat_face_features(style: Dictionary) -> void:
	head.position.y += NECK_LIFT
	var skin: Color = style.get("skin", AUTHORED_SKIN)
	var sclera := make_material(Color(0.47, 0.42, 0.39))
	var brow_colour := make_material(style.get("hair", AUTHORED_HAIR))
	for eye in eyes:
		eye.position.z = -0.088
		eye.scale = Vector3(0.82, 1.0, 1.0)
		var white := eye.get_child(0) as MeshInstance3D
		white.material_override = sclera
		white.scale.y *= 0.86
	for i in range(brows.size()):
		brows[i].position.z = -0.099
		brows[i].scale = Vector3(0.039, 0.0078, 0.010)
		brows[i].material_override = brow_colour
		brow_rest[i] = brows[i].position
	mouth.position = Vector3(0, -0.024, -0.119)
	mouth_rest = 0.0048
	mouth.scale = Vector3(0.036, mouth_rest, 0.007)
	mouth.material_override = make_material(Color(skin.r * 0.72, skin.g * 0.50, skin.b * 0.50))

# Read at runtime: the editor's scene importer logs a thumbnail error on clean
# headless imports, which the smoke gate rightly treats as a failure.
static func load_authored_meshes() -> Dictionary:
	if not authored_meshes.is_empty():
		return authored_meshes
	for path in AUTHORED_FILES:
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(path, state) != OK:
			push_error("Cannot read " + path)
			continue
		var source := document.generate_scene(state)
		for part in source.find_children("*", "", true, false):
			var found: Mesh = null
			if part is MeshInstance3D:
				found = part.mesh
			elif part is ImporterMeshInstance3D:
				found = part.mesh.get_mesh()
			if found != null:
				authored_meshes[str(part.name)] = found
		source.free()
	return authored_meshes

# Sculpted layered forms within the original head envelope. Original stylized art.
func build_face(skin: StandardMaterial3D, hair: StandardMaterial3D, dark: StandardMaterial3D) -> void:
	var shadow := make_material(skin.albedo_color.darkened(0.14))
	var highlight := make_material(skin.albedo_color.lightened(0.08))
	var iris := make_material(Color(0.22, 0.27, 0.26))
	var sclera := make_material(Color(0.65, 0.63, 0.57))
	ellipsoid(head, Vector3(0, 0.018, 0.012), Vector3(0.225, 0.255, 0.219), skin)
	jaw = joint(head, Vector3(0, -0.035, 0.025))
	jaw.name = "Jaw"
	ellipsoid(jaw, Vector3(0, -0.030, -0.041), Vector3(0.175, 0.15, 0.18), skin)
	ellipsoid(jaw, Vector3(0, -0.067, -0.068), Vector3(0.105, 0.065, 0.112), highlight)
	if visual_profile == "rook":
		ellipsoid(head, Vector3(0, 0.108, 0.022), Vector3(0.226, 0.085, 0.222), hair)
		# Close-trimmed beard follows the articulated jaw.
		ellipsoid(jaw, Vector3(0, -0.060, -0.066), Vector3(0.14, 0.076, 0.105), hair)
	else:
		ellipsoid(head, Vector3(0, 0.088, 0.025), Vector3(0.229, 0.135, 0.225), hair)
	ellipsoid(head, Vector3(0, 0.005, 0.078), Vector3(0.21, 0.19, 0.095), hair)
	ellipsoid(head, Vector3(0, -0.020, -0.112), Vector3(0.049, 0.078, 0.067), highlight)
	ellipsoid(head, Vector3(0, -0.049, -0.117), Vector3(0.065, 0.025, 0.041), skin)
	mouth = ellipsoid(jaw, Vector3(0, -0.047, -0.129), Vector3(0.072, 0.011, 0.012), dark)
	mouth.name = "Mouth"
	for side in [-1.0, 1.0]:
		ellipsoid(head, Vector3(side * 0.111, -0.004, 0.005), Vector3(0.034, 0.067, 0.042), skin)
		ellipsoid(head, Vector3(side * 0.116, -0.004, -0.010), Vector3(0.014, 0.037, 0.018), shadow)
		ellipsoid(head, Vector3(side * 0.046, 0.024, -0.091), Vector3(0.059, 0.036, 0.034), shadow)
		var eye := joint(head, Vector3(side * 0.046, 0.023, -0.109))
		eye.name = "EyeLeft" if side < 0.0 else "EyeRight"
		eyes.append(eye)
		ellipsoid(eye, Vector3.ZERO, Vector3(0.035, 0.013, 0.013), sclera)
		ellipsoid(eye, Vector3(0, 0, -0.009), Vector3(0.012, 0.012, 0.008), iris)
		var brow := ellipsoid(head, Vector3(side * 0.046, 0.045, -0.106), Vector3(0.047, 0.012, 0.018), hair)
		brows.append(brow)
		brow_rest.append(brow.position)
		ellipsoid(head, Vector3(side * 0.070, -0.033, -0.065), Vector3(0.072, 0.06, 0.085), skin)
		if visual_profile == "handler":
			ellipsoid(head, Vector3(side * 0.095, 0.067, 0.020), Vector3(0.037, 0.078, 0.12), hair)

# Pose is normalized and written from rest every frame, never accumulated.
# Only the portrait invokes speech acting; ordinary field poses are unaffected.
static func blink_amount(clock: float) -> float:
	var slot := fposmod(clock, BLINK_PERIOD)
	if slot < 2.8 or slot > 2.98:
		return 0.0
	return sin((slot - 2.8) / 0.18 * PI)

func advance_face(delta: float, speech := 0.0, left_brow := 0.0, right_brow := 0.0) -> void:
	facial_clock = fposmod(facial_clock + maxf(delta, 0.0), BLINK_PERIOD)
	var openness := 1.0 - 0.94 * blink_amount(facial_clock)
	for eye in eyes:
		eye.scale.y = openness
	var amount := clampf(speech, 0.0, 1.0)
	jaw.rotation.x = amount * 0.12
	mouth.scale.y = mouth_rest + 0.021 * amount
	for i in range(brows.size()):
		var lift := clampf(left_brow if i == 0 else right_brow, -1.0, 1.0)
		brows[i].position = brow_rest[i] + Vector3(0, lift * 0.018, 0)
		brows[i].rotation.z = lift * (0.16 if i == 0 else -0.16)

func trigger_shot() -> void:
	shot_pose = 1.0

func trigger_impact(local_travel := Vector2.ZERO) -> void:
	if not collapsing:
		impact_pose = 1.0
		impact_direction = local_travel.normalized() if local_travel.length_squared() > 0.0001 else Vector2.ZERO

# Incoming travel in the visual rig's local X/Z plane. No physical impulse.
static func impact_angles(direction: Vector2) -> Vector3:
	if direction.length_squared() < 0.0001:
		return Vector3(0.16, 0.0, 0.12)
	var travel := direction.normalized()
	return Vector3(travel.y * 0.20, travel.x * 0.065, -travel.x * 0.19)

func begin_collapse(local_travel := Vector2.ZERO) -> void:
	if collapsing:
		return
	collapsing = true
	clear_foot_contacts()
	collapse_elapsed = 0.0
	shot_pose = 0.0
	impact_pose = 0.0
	impact_direction = Vector2.ZERO
	# Preserve the actual last pose rather than snapping to an upright rig.
	var travel := local_travel.normalized()
	collapse_side = -1.0 if travel.x > 0.25 else 1.0
	collapse_pitch = travel.y * 0.12
	collapse_start_hips = hips.position
	collapse_joints.clear()
	collapse_rest.clear()
	collapse_joints.append(torso)
	collapse_joints.append(head)
	for i in range(2):
		for limb in [thighs[i], knees[i], ankles[i], shoulders[i], elbows[i]]:
			collapse_joints.append(limb)
	for limb in collapse_joints:
		collapse_rest.append(limb.rotation)
	held_prop.hide()

static func collapse_ease(progress: float) -> float:
	var p := clampf(progress, 0.0, 1.0)
	return p * p * (3.0 - 2.0 * p)

# Staged visual-only collapse: bend first, rotate, then settle.
# The owner has already disabled gameplay and collision.
func advance_collapse(delta: float) -> void:
	if not collapsing or collapse_elapsed >= COLLAPSE_DURATION:
		return
	collapse_elapsed = minf(COLLAPSE_DURATION, collapse_elapsed + maxf(delta, 0.0))
	var progress := collapse_elapsed / COLLAPSE_DURATION
	var roll := collapse_ease((progress - 0.12) / 0.88)
	var blend := collapse_ease(progress)
	var fold := sin(progress * PI)
	rotation.z = collapse_side * PI * 0.5 * roll
	position.y = 0.30 * roll
	hips.position = collapse_start_hips.lerp(Vector3(0, 0.89, 0), blend)
	hips.position.y -= 0.15 * fold
	for i in range(collapse_joints.size()):
		var target := Vector3.ZERO
		var gesture := Vector3.ZERO
		if i == 0:
			gesture.x = (-0.16 + collapse_pitch) * fold
		elif i == 1:
			gesture.x = 0.10 * fold
		else:
			var channel := (i - 2) % 5
			var side_index := floori(float(i - 2) / 5.0)
			match channel:
				0:
					gesture.x = (0.50 if side_index == 0 else 0.34) * fold
				1:
					gesture.x = -0.85 * fold
				2:
					gesture.x = 0.22 * fold
				3:
					target.x = 0.25
					gesture.z = (0.12 if side_index == 0 else -0.12) * fold
				4:
					target.x = 0.30
					gesture.x = 0.35 * fold
		collapse_joints[i].rotation = collapse_rest[i].lerp(target, blend) + gesture
	if collapse_elapsed >= COLLAPSE_DURATION:
		stride = 0.0
		run_blend = 0.0
		cover_blend = 0.0
		brake_blend = 0.0
		turn_blend = 0.0
		previous_speed = 0.0
		previous_world_travel = Vector2.ZERO
		stance = 0.0
		aim_blend = 0.0
		reload_pose = 0.0
		reload_visual_progress = 0.0
		held_prop.rotation = Vector3.ZERO
		# Exact stable endpoints, with no residual floating-point oscillation.
		hips.position = Vector3(0, 0.89, 0)
		torso.rotation = Vector3.ZERO
		head.rotation = Vector3.ZERO
		for i in range(2):
			thighs[i].rotation = Vector3.ZERO
			knees[i].rotation = Vector3.ZERO
			ankles[i].rotation = Vector3.ZERO
			shoulders[i].rotation = Vector3(0.25, 0, 0)
			elbows[i].rotation = Vector3(0.30, 0, 0)

# The previous direction is world-space so rotating the visual model cannot
# manufacture a turn. Only actual displacement drives these cosmetic cues.
func update_motion_transfer(delta: float, speed: float, world_travel: Vector2, enabled: bool) -> void:
	var dt := maxf(delta, 0.0)
	var braking := 0.0
	var turning := 0.0
	if enabled and dt > 0.0001 and previous_speed > 0.2:
		braking = clampf((previous_speed - speed) / dt / 16.0, 0.0, 1.0) * clampf(previous_speed / 3.6, 0.0, 1.0)
		if speed > 0.2 and previous_world_travel.length_squared() > 0.001 and world_travel.length_squared() > 0.001:
			var angle := previous_world_travel.angle_to(world_travel.normalized())
			turning = clampf(angle / dt / 6.0, -1.0, 1.0) * clampf(speed / 3.6, 0.0, 1.0)
	# Fast attack and a slower release make a brief change visible across frames.
	var brake_rate := 18.0 if braking > brake_blend else 8.0
	brake_blend = lerpf(brake_blend, braking, 1.0 - exp(-brake_rate * dt))
	turn_blend = lerpf(turn_blend, turning, 1.0 - exp(-(18.0 if absf(turning) > absf(turn_blend) else 9.0) * dt))
	previous_speed = maxf(speed, 0.0)
	previous_world_travel = world_travel.normalized() if speed > 0.2 else Vector2.ZERO

# Authored stylized acting curves, not a physical weapon-handling simulation.
# Every channel returns to zero at both endpoints.
static func reload_acting(progress: float) -> Vector4:
	var p := clampf(progress, 0.0, 1.0)
	var envelope := sin(p * PI)
	var first := sin(clampf(p / 0.45, 0.0, 1.0) * PI)
	var second := sin(clampf((p - 0.32) / 0.58, 0.0, 1.0) * PI)
	return Vector4(0.32 * envelope, 0.42 * first + 0.17 * envelope, 0.55 * second + 0.12 * envelope, 0.18 * envelope)

func animate_pose(delta: float, speed: float, crouched: bool, aiming: bool, reloading := false, travel := Vector2(0.0, -1.0), in_cover := false, world_travel := Vector2.ZERO, reload_progress := 0.0) -> void:
	var blend := 1.0 - exp(-12.0 * delta)
	update_motion_transfer(delta, speed, world_travel, not crouched and not aiming and not reloading and not in_cover and not collapsing)
	# Only confirmed cover requests the braced pose; aim and reload take priority.
	var cover_target := 1.0 if in_cover and not aiming and not reloading else 0.0
	cover_blend = lerpf(cover_blend, cover_target, 1.0 - exp(-9.0 * delta))
	# Speed is actual planar movement, not the held sprint key.
	var running := clampf((speed - 3.6) / 2.0, 0.0, 1.0) if not crouched and not aiming and not reloading else 0.0
	run_blend = lerpf(run_blend, running, blend)
	var stride_speed := lerpf(3.6, 2.1, stance)
	stride = lerpf(stride, clampf(speed / stride_speed, 0.0, 1.25), blend)
	if speed > 0.05 and travel.length_squared() > 0.0001:
		gait_direction = gait_direction.lerp(travel.normalized(), blend)
	stance = lerpf(stance, 1.0 if crouched else 0.0, blend)
	aim_blend = lerpf(aim_blend, 1.0 if aiming and not reloading else 0.0, blend)
	shot_pose = move_toward(shot_pose, 0.0, delta * 7.0)
	impact_pose = move_toward(impact_pose, 0.0, delta * 3.8)
	reload_pose = lerpf(reload_pose, 1.0 if reloading else 0.0, blend)
	# The combat timer is authoritative; there is no independent animation clock.
	reload_visual_progress = clampf(reload_progress, 0.0, 1.0) if reloading else 0.0
	var reload_act := reload_acting(reload_visual_progress) * reload_pose
	held_prop.rotation.z = reload_act.w
	held_prop.visible = aim_blend > 0.15 or reload_pose > 0.15 or shot_pose > 0.0
	# Longer steps at sprint speed; cadence remains tied to actual travel.
	phase = fmod(phase + delta * speed * lerpf(2.1, 1.85, run_blend), TAU)
	idle_phase = fmod(idle_phase + delta * 1.7, TAU)
	var idle_weight := (1.0 - clampf(stride, 0.0, 1.0)) * (1.0 - aim_blend * 0.8) * (1.0 - reload_pose)
	var free_upper := (1.0 - aim_blend) * (1.0 - reload_pose)
	var brace := cover_blend * free_upper
	var bob := lerpf(0.020, 0.038, run_blend) * lerpf(1.0, 0.50, stance) * (1.0 - 0.35 * brace)
	hips.position.y = lerpf(0.89, 0.49, stance) + absf(sin(phase)) * stride * bob + sin(idle_phase) * idle_weight * 0.006
	# Small weight transfer instead of a rigid central pivot; stays in collider envelope.
	hips.position.x = sin(phase) * stride * lerpf(0.018, 0.026, run_blend) * free_upper * (1.0 - stance * 0.55)
	torso.rotation.x = lerpf(0.0, -0.72, stance) - stride * lerpf(0.035, 0.14, run_blend) * (1.0 - aim_blend * 0.75) + sin(idle_phase) * idle_weight * 0.012
	torso.rotation.z = -sin(phase) * stride * lerpf(0.025, 0.035, run_blend) * free_upper
	torso.rotation.y = sin(phase) * stride * lerpf(0.045, 0.085, run_blend) * free_upper
	# Stay low and slightly forward without translating into the wall.
	torso.rotation.x -= 0.08 * brace
	torso.rotation.y *= 1.0 - 0.55 * brace
	# Absorb a stop with the knees; bank slightly into a direction change.
	var transfer := free_upper * (1.0 - stance) * (1.0 - cover_blend)
	var brake := brake_blend * transfer
	var bank := turn_blend * transfer
	hips.position.y -= 0.035 * brake
	torso.rotation.x += 0.12 * brake
	torso.rotation.z += 0.10 * bank
	# Short, non-stacking recoil of the visual torso; no movement or aim penalty.
	head.rotation.y = sin(idle_phase * 0.52) * idle_weight * 0.045
	head.rotation.x = sin(idle_phase * 0.7) * idle_weight * 0.018
	# A small downward glance and torso turn accompany the timed visual gesture.
	head.rotation.x += reload_act.w * 0.6
	torso.rotation.y += reload_act.w * 0.45
	var flinch := impact_pose * impact_pose
	var impact := impact_angles(impact_direction) * flinch
	torso.rotation += impact
	# Restrained counter-motion of the head, not a change to aim direction.
	head.rotation.x -= impact.x * 0.30
	head.rotation.y -= impact.y * 0.40
	for i in range(2):
		var cycle := phase + float(i) * PI
		var swing := sin(cycle) * stride
		var forward_swing := -gait_direction.y * swing
		var side_swing := gait_direction.x * swing
		thighs[i].rotation.x = lerpf(0.0, 1.0, stance) + forward_swing * lerpf(lerpf(0.55, 0.72, run_blend), 0.24, stance)
		# Small lateral steps keep feet separated even in crouched cover.
		thighs[i].rotation.z = clampf(side_swing * lerpf(0.18, 0.12, stance), -0.22, 0.22)
		var knee_lift := maxf(0.0, sin(cycle)) * stride * lerpf(0.25 + 0.25 * absf(gait_direction.y), 0.73, run_blend)
		knees[i].rotation.x = lerpf(0.0, -1.9, stance) - knee_lift - 0.16 * brake
		thighs[i].rotation.x += 0.08 * brake
		# Counter-rotate the foot against the lower leg for a less rigid silhouette.
		ankles[i].rotation.x = clampf(-(thighs[i].rotation.x + knees[i].rotation.x) * 0.55, -0.45, 0.55)
		ankles[i].rotation.z = -thighs[i].rotation.z * 0.65
		var arm_swing := -forward_swing * lerpf(0.32, 0.56, run_blend) * lerpf(1.0, 0.55, stance)
		shoulders[i].rotation.x = lerpf(arm_swing, 0.95, aim_blend) + 0.12 * brake
		shoulders[i].rotation.z = clampf(-side_swing * 0.10 * free_upper, -0.13, 0.13)
		var bent_elbow := lerpf(0.12, 0.68, run_blend)
		elbows[i].rotation.x = lerpf(bent_elbow + maxf(0.0, -forward_swing) * 0.32, 0.62, aim_blend)
		shoulders[i].rotation.x += shot_pose * 0.12 + reload_pose * 0.32 + reload_act.x
		elbows[i].rotation.x += shot_pose * 0.10 + reload_pose * 0.38 + (reload_act.y if i == 0 else reload_act.z)
		shoulders[i].rotation.z += (0.12 if i == 0 else -0.07) * reload_act.x
		# Tucked arms and a stable, asymmetric braced stance.
		shoulders[i].rotation.x = lerpf(shoulders[i].rotation.x, 0.42 if i == 0 else 0.29, brace)
		elbows[i].rotation.x = lerpf(elbows[i].rotation.x, 0.70 if i == 0 else 0.58, brace)
		shoulders[i].rotation.z += impact.z * (0.32 if i == 0 else 0.24)

# Two-link sagittal IK for the existing leg joints. Input coordinates are
# forward distance and positive downward distance from the hip joint.
static func solve_leg_angles(forward: float, down: float) -> Vector2:
	var target := Vector2(forward, maxf(down, 0.01))
	var distance := clampf(target.length(), absf(UPPER_LEG - LOWER_LEG) + 0.002, UPPER_LEG + LOWER_LEG - 0.002)
	var hip_offset := acos(clampf((UPPER_LEG * UPPER_LEG + distance * distance - LOWER_LEG * LOWER_LEG) / (2.0 * UPPER_LEG * distance), -1.0, 1.0))
	var bend := acos(clampf((distance * distance - UPPER_LEG * UPPER_LEG - LOWER_LEG * LOWER_LEG) / (2.0 * UPPER_LEG * LOWER_LEG), -1.0, 1.0))
	return Vector2(atan2(target.x, target.y) + hip_offset, -bend)

func clear_foot_contacts() -> void:
	for i in range(2):
		foot_planted[i] = false
		foot_released[i] = false
		foot_weights[i] = 0.0
	foot_ik_blend = 0.0

# First controlled experiment: upright, nearly straight forward walking.
# The owner probes static terrain in its physics step. An empty sample means
# there is no trustworthy support, never an invented floor.
static func valid_foot_sample(hit: Dictionary, reference_y: float) -> bool:
	if not hit.has("position") or not hit.has("normal"):
		return false
	var point: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	return absf(point.y - reference_y) <= FOOT_MAX_HEIGHT_DELTA and normal.dot(Vector3.UP) >= FOOT_MIN_NORMAL_Y

# The solver is sagittal, so lateral disagreement and excessive longitudinal
# correction must fade out rather than drag the leg towards a stale anchor.
static func foot_anchor_weight(lateral_error: float, forward_error: float) -> float:
	var lateral := 1.0 - smoothstep(0.035, 0.14, absf(lateral_error))
	var longitudinal := 1.0 - smoothstep(0.18, 0.34, absf(forward_error))
	return lateral * longitudinal

func foot_probe_position(index: int) -> Vector3:
	return foot_anchors[index] if foot_planted[index] else ankles[index].global_position

func apply_flat_ground_ik(delta: float, enabled: bool, ground_y: float, samples: Array[Dictionary]) -> void:
	if not enabled or collapsing:
		clear_foot_contacts()
		return
	var dt := maxf(delta, 0.0)
	var has_support := false
	for i in range(2):
		var support := sin(phase + float(i) * PI) <= 0.0
		if not support:
			foot_released[i] = false
		elif not foot_released[i] and i < samples.size() and valid_foot_sample(samples[i], ground_y):
			has_support = true
	foot_ik_blend = lerpf(foot_ik_blend, 1.0 if has_support else 0.0, 1.0 - exp(-10.0 * dt))
	# Keep a little knee flexion available only when a support sample exists.
	hips.position.y -= 0.055 * foot_ik_blend
	for i in range(2):
		var cycle := phase + float(i) * PI
		var support := sin(cycle) <= 0.0
		var current := ankles[i].global_position
		var valid := support and not foot_released[i] and i < samples.size() and valid_foot_sample(samples[i], ground_y)
		if not valid:
			# Once support is lost, wait for the next swing before replanting.
			if support:
				foot_released[i] = true
			foot_planted[i] = false
			foot_weights[i] = 0.0
			continue
		var point: Vector3 = samples[i]["position"]
		if not foot_planted[i]:
			foot_anchors[i] = Vector3(point.x, point.y + ANKLE_FLOOR_HEIGHT, point.z)
			foot_planted[i] = true
		else:
			# Retain the planted horizontal coordinates. Only sample height changes.
			foot_anchors[i].y = move_toward(foot_anchors[i].y, point.y + ANKLE_FLOOR_HEIGHT, dt * 0.6)
		# Fade in/out inside the support phase, never drag a swinging foot.
		var weight := clampf(-sin(cycle) * 3.0, 0.0, 1.0) if support else 0.0
		var anchor := hips.to_local(foot_anchors[i])
		var hip := thighs[i].position
		var current_local := hips.to_local(current)
		var reach_weight := foot_anchor_weight(anchor.x - hip.x, anchor.z - current_local.z)
		foot_weights[i] = weight * foot_ik_blend * reach_weight
		if reach_weight <= 0.0:
			foot_released[i] = true
			foot_planted[i] = false
		if foot_weights[i] <= 0.0:
			continue
		# Limit correction to 20cm; unreachable anchors degrade gracefully.
		var target_z := clampf(anchor.z, current_local.z - 0.20, current_local.z + 0.20)
		var angles := solve_leg_angles(hip.z - target_z, hip.y - anchor.y)
		var mix_weight := foot_weights[i]
		thighs[i].rotation.x = lerpf(thighs[i].rotation.x, angles.x, mix_weight)
		thighs[i].rotation.z = lerpf(thighs[i].rotation.z, 0.0, mix_weight)
		knees[i].rotation.x = lerpf(knees[i].rotation.x, angles.y, mix_weight)
		ankles[i].rotation.x = lerpf(ankles[i].rotation.x, -thighs[i].rotation.x - knees[i].rotation.x, mix_weight)
		ankles[i].rotation.z = lerpf(ankles[i].rotation.z, -thighs[i].rotation.z, mix_weight)

func joint(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node

func make_material(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.83
	return mat

func ellipsoid(parent: Node3D, at: Vector3, dimensions: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var geometry := SphereMesh.new()
	geometry.radial_segments = 16
	geometry.rings = 8
	mesh.mesh = geometry
	mesh.scale = dimensions
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	return mesh

func loft(parent: Node3D, rings: Array, mat: StandardMaterial3D) -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = MeshKit.loft(rings)
	mesh.material_override = mat
	parent.add_child(mesh)

func cuboid(parent: Node3D, at: Vector3, dimensions: Vector3, mat: StandardMaterial3D) -> void:
	var mesh := MeshInstance3D.new()
	# Generous chamfer so shoes and trim do not read as bricks.
	mesh.mesh = MeshKit.beveled_box(dimensions, 0.028)
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
