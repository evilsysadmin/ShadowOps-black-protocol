extends Node
# A browser builds about a dozen shader programs for every combination of
# material settings, and the player waits for all of them behind the loading
# curtain. Settings that change nothing on screen are switched on everywhere, so
# that fewer combinations are left. It happens at the end of the frame a node
# arrives in, before anything has been built for it.
#
# What was switched on only to even things out is noted on the material, so code
# that asks whether a material glows or is painted gets the answer it had before.
# A vertex without a colour of its own is white, so taking vertex colours changes
# nothing: the game has no coloured mesh under a material meant to ignore it.

# Flat colour takes no light, so lamps are told to leave it alone: a lamp on it
# would cost programs of its own for a picture that does not change.
const UNLIT_LAYER := 1 << 19
const GLOW := "evened_glow"
const TINT := "evened_tint"
const SRGB := "evened_srgb"

var waiting: Array[Node] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(on_node_added)

func on_node_added(node: Node) -> void:
	if not (node is GeometryInstance3D or node is Light3D):
		return
	if waiting.is_empty():
		settle_waiting.call_deferred()
	waiting.append(node)

func settle_waiting() -> void:
	var batch := waiting
	waiting = []
	for node in batch:
		if is_instance_valid(node):
			settle_node(node)

static func has_colours(mesh: Mesh, surface: int) -> bool:
	return mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR != 0

static func settle_node(node: Node) -> void:
	if node is Light3D:
		(node as Light3D).light_cull_mask &= ~UNLIT_LAYER
		return
	if node is Label3D:
		if not (node as Label3D).shaded:
			(node as Label3D).layers = UNLIT_LAYER
		return
	if not node is GeometryInstance3D:
		return
	var geometry := node as GeometryInstance3D
	var used: Array[Material] = []
	var mesh: Mesh = null
	if geometry is MeshInstance3D:
		mesh = (geometry as MeshInstance3D).mesh
	elif geometry is MultiMeshInstance3D and (geometry as MultiMeshInstance3D).multimesh != null:
		mesh = (geometry as MultiMeshInstance3D).multimesh.mesh
	elif geometry is CPUParticles3D:
		mesh = (geometry as CPUParticles3D).mesh
	if mesh != null:
		for surface in mesh.get_surface_count():
			if geometry is MeshInstance3D:
				used.append((geometry as MeshInstance3D).get_active_material(surface))
			elif geometry.material_override != null:
				used.append(geometry.material_override)
			else:
				used.append(mesh.surface_get_material(surface))
	elif geometry.material_override != null:
		used.append(geometry.material_override)
	if geometry.material_overlay != null:
		used.append(geometry.material_overlay)
	var unlit := not used.is_empty()
	for entry in used:
		var material := entry as BaseMaterial3D
		if material == null:
			unlit = false
			continue
		settle(material)
		unlit = unlit and material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and material.next_pass == null
	if unlit:
		geometry.layers = UNLIT_LAYER

# A new material that starts out evened. Materials are built for as soon as they
# are put on a mesh, so settling one afterwards is too late to save its programs.
static func standard() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	settle(material)
	return material

# The same for one that takes no light.
static func flat() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	settle(material)
	return material

static func settle(material: BaseMaterial3D) -> void:
	if not material.vertex_color_use_as_albedo:
		material.vertex_color_use_as_albedo = true
		material.set_meta(TINT, true)
	# The web renderer works in sRGB already and reads this one way or the other alike.
	if not material.vertex_color_is_srgb:
		material.vertex_color_is_srgb = true
		material.set_meta(SRGB, true)
	if material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		if material.has_meta(GLOW):
			material.emission_enabled = false
			material.remove_meta(GLOW)
		return
	# A black glow and a rim of no strength add nothing to the colour.
	if not material.emission_enabled and material.emission == Color.BLACK:
		material.emission_enabled = true
		material.set_meta(GLOW, true)
	if material.normal_enabled and material.uv1_triplanar and not material.rim_enabled:
		material.rim_enabled = true
		material.rim = 0.0

# For a material whose vertex colours are wanted: says so, so that nothing takes
# it for one that only had them switched on.
static func paint(material: BaseMaterial3D, srgb := false) -> void:
	material.vertex_color_use_as_albedo = true
	material.remove_meta(TINT)
	if srgb:
		material.vertex_color_is_srgb = true
		material.remove_meta(SRGB)

# For a material that is meant to glow even while its glow is black, such as
# cloth that flashes when its wearer is hit.
static func light_up(material: BaseMaterial3D) -> void:
	material.emission_enabled = true
	material.remove_meta(GLOW)

static func glows(material: BaseMaterial3D) -> bool:
	return material.emission_enabled and (not material.has_meta(GLOW) or material.emission != Color.BLACK)

# Painted on its vertices: their colours are sRGB and are the colour shown.
static func painted(material: BaseMaterial3D) -> bool:
	return material.vertex_color_is_srgb and not material.has_meta(SRGB)

static func tinted(material: BaseMaterial3D) -> bool:
	return material.vertex_color_use_as_albedo and not material.has_meta(TINT)
