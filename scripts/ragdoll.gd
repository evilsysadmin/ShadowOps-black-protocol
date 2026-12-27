extends RefCounted

# A real fall. The posed rig's limbs are lifted onto light rigid bodies, strung
# together with joints, and let go: the body crumples onto whatever is under it
# (floor, steps, furniture), then freezes where it lies so it costs nothing and
# can still be dragged with its guard. Visual only: the guard's own collision and
# gameplay are untouched, and the bodies hit the world but not the living.

const CorpseBake = preload("res://scripts/corpse_bake.gd")
const WORLD_MASK := 1
static var baked_frame := -1
# Nothing the characters collide with: a corpse never blocks the way.
const RAGDOLL_LAYER := 1 << 9
const SETTLE_SECONDS := 3.2
const MAX_SECONDS := 5.0
const SPEED_AT_REST := 0.12

# name -> [mass, capsule radius, capsule length, centre offset (local, along the limb)]
const SEGMENTS := {
	"hips": [6.0, 0.13, 0.14, Vector3(0, 0.0, 0)],
	"torso": [14.0, 0.15, 0.36, Vector3(0, 0.30, 0)],
	"head": [4.0, 0.11, 0.10, Vector3(0, 0.12, 0)],
	"upper_arm_l": [2.0, 0.055, 0.20, Vector3(0, -0.15, 0)],
	"upper_arm_r": [2.0, 0.055, 0.20, Vector3(0, -0.15, 0)],
	"forearm_l": [1.5, 0.05, 0.22, Vector3(0, -0.17, 0)],
	"forearm_r": [1.5, 0.05, 0.22, Vector3(0, -0.17, 0)],
	"thigh_l": [6.0, 0.085, 0.30, Vector3(0, -0.21, 0)],
	"thigh_r": [6.0, 0.085, 0.30, Vector3(0, -0.21, 0)],
	"shin_l": [4.0, 0.07, 0.26, Vector3(0, -0.20, 0)],
	"shin_r": [4.0, 0.07, 0.26, Vector3(0, -0.20, 0)],
}

# Joints: child -> parent, swing and twist limits in degrees.
const LINKS := {
	"torso": ["hips", 25.0, 20.0],
	"head": ["torso", 40.0, 35.0],
	"upper_arm_l": ["torso", 80.0, 40.0],
	"upper_arm_r": ["torso", 80.0, 40.0],
	"forearm_l": ["upper_arm_l", 70.0, 10.0],
	"forearm_r": ["upper_arm_r", 70.0, 10.0],
	"thigh_l": ["hips", 65.0, 25.0],
	"thigh_r": ["hips", 65.0, 25.0],
	"shin_l": ["thigh_l", 70.0, 10.0],
	"shin_r": ["thigh_r", 70.0, 10.0],
}

# Lifts the rig's limbs into a ragdoll under "host" (the guard) and gives the torso
# a shove. Returns the node that holds the bodies.
static func drop(rig: Node3D, host: Node3D, push: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Ragdoll"
	host.add_child(root)
	root.set_meta("age", 0.0)
	var nodes := {
		"hips": rig.hips, "torso": rig.torso, "head": rig.head,
		"upper_arm_l": rig.shoulders[0], "upper_arm_r": rig.shoulders[1],
		"forearm_l": rig.elbows[0], "forearm_r": rig.elbows[1],
		"thigh_l": rig.thighs[0], "thigh_r": rig.thighs[1],
		"shin_l": rig.knees[0], "shin_r": rig.knees[1],
	}
	# Everything is measured before anything moves.
	var world := {}
	var scale := {}
	for key in nodes:
		var j: Node3D = nodes[key]
		world[key] = j.global_transform
		scale[key] = j.global_transform.basis.get_scale()
	var bodies := {}
	for key in nodes:
		var spec: Array = SEGMENTS[key]
		var rb := RigidBody3D.new()
		rb.name = key
		rb.mass = spec[0]
		rb.collision_layer = RAGDOLL_LAYER
		rb.collision_mask = WORLD_MASK
		rb.linear_damp = 1.6
		rb.angular_damp = 4.0
		var grip := PhysicsMaterial.new()
		grip.friction = 1.0
		grip.bounce = 0.0
		rb.physics_material_override = grip
		rb.can_sleep = true
		rb.continuous_cd = true
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = spec[1]
		capsule.height = maxf(spec[2] + 2.0 * spec[1], 2.0 * spec[1] + 0.01)
		shape.shape = capsule
		shape.position = spec[3]
		rb.add_child(shape)
		root.add_child(rb)
		var xf: Transform3D = world[key]
		rb.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
		bodies[key] = rb
	# Where each joint sits on the one it hangs from, for posing him by hand later.
	var offsets := {}
	for key in LINKS:
		var parent: RigidBody3D = bodies[LINKS[key][0]]
		offsets[key] = parent.global_transform.affine_inverse() * (bodies[key] as RigidBody3D).global_position
	root.set_meta("offsets", offsets)
	# How each joint hung on the rig, should he ever get up again.
	var rest := []
	for key in ["hips", "torso", "head", "upper_arm_l", "upper_arm_r", "forearm_l", "forearm_r", "thigh_l", "thigh_r", "shin_l", "shin_r"]:
		var j: Node3D = nodes[key]
		rest.append([j, j.get_parent(), j.transform])
	root.set_meta("rest", rest)
	# Deepest joints first, so a limb is never carried away inside its parent.
	for key in ["forearm_l", "forearm_r", "shin_l", "shin_r", "head", "upper_arm_l", "upper_arm_r", "thigh_l", "thigh_r", "torso", "hips"]:
		var j: Node3D = nodes[key]
		j.reparent(bodies[key], false)
		j.transform = Transform3D(Basis.from_scale(scale[key]), Vector3.ZERO)
	for key in LINKS:
		var link: Array = LINKS[key]
		var child: RigidBody3D = bodies[key]
		var parent: RigidBody3D = bodies[link[0]]
		var pin := ConeTwistJoint3D.new()
		pin.name = "Joint_" + key
		root.add_child(pin)
		# Twist runs along the limb: x points down it, or up it for the head and torso.
		var along := (child.global_transform.basis.y if key in ["torso", "head"] else -child.global_transform.basis.y).normalized()
		var side := child.global_transform.basis.x.normalized()
		side = (side - along * side.dot(along)).normalized()
		pin.global_transform = Transform3D(Basis(along, side, along.cross(side)), child.global_position)
		pin.node_a = pin.get_path_to(parent)
		pin.node_b = pin.get_path_to(child)
		pin.set("swing_span", deg_to_rad(float(link[1])))
		pin.set("twist_span", deg_to_rad(float(link[2])))
	var torso_body: RigidBody3D = bodies["torso"]
	torso_body.apply_central_impulse(push * torso_body.mass)
	(bodies["hips"] as RigidBody3D).apply_central_impulse(push * 0.5 * (bodies["hips"] as RigidBody3D).mass)
	return root

static func bodies_of(root: Node3D) -> Array:
	var found: Array = []
	for child in root.get_children():
		if child is RigidBody3D:
			found.append(child)
	return found

# Called every physics frame: once the body has stopped (or time is up) it freezes.
static func advance(root: Node3D, delta: float) -> bool:
	var age: float = float(root.get_meta("age")) + delta
	root.set_meta("age", age)
	if bool(root.get_meta("frozen", false)):
		return true
	var moving := false
	for rb in bodies_of(root):
		if (rb as RigidBody3D).linear_velocity.length() > SPEED_AT_REST:
			moving = true
	# Baking a body costs a few milliseconds: several that settle together take turns.
	if ((age >= SETTLE_SECONDS and not moving) or age >= MAX_SECONDS) and Engine.get_physics_frames() != baked_frame:
		baked_frame = Engine.get_physics_frames()
		freeze(root)
		CorpseBake.bake(root)
		return true
	return false

# Hands the limbs back to the rig and clears the ragdoll away.
static func restore(root: Node3D) -> void:
	CorpseBake.unbake(root)
	for entry: Array in root.get_meta("rest", []):
		var j: Node3D = entry[0]
		j.reparent(entry[1], false)
		j.transform = entry[2]
	root.get_parent().remove_child(root)
	root.queue_free()

static func freeze(root: Node3D) -> void:
	if bool(root.get_meta("frozen", false)):
		return
	for rb in bodies_of(root):
		(rb as RigidBody3D).freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		(rb as RigidBody3D).freeze = true
	root.set_meta("frozen", true)
	# The guard's own spot (where he is searched from, dragged from) moves to where
	# the body ended up; the bodies stay put in the world.
	var host := root.get_parent() as Node3D
	var hips := root.get_node_or_null("hips") as Node3D
	if host != null and hips != null and not root.has_meta("keep_host"):
		var shift := Vector3(hips.global_position.x - host.global_position.x, 0.0, hips.global_position.z - host.global_position.z)
		host.global_position += shift
		root.global_position -= shift
