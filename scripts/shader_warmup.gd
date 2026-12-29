class_name ShaderWarmup
extends Node
# A browser builds each shader the first time something uses it, and stops the
# picture while it does: a new corner, the first shot or the police arriving each
# cost a hitch. This draws what the site needs while the loading curtain is up,
# including everything still hidden and stand-ins for what turns up later.
# A shader depends on the kind of material and of mesh, not on where they stand,
# so on light graphics one of each is drawn on a stage high above the site. Lamps
# that cast shadows add shaders of their own, so full graphics still looks down
# on every place.

const Police = preload("res://scripts/police_response.gd")
const Effects = preload("res://scripts/effects.gd")
const LevelMap = preload("res://scripts/level_map.gd")
# Side of the square looked down on in one frame, and the height it is seen from;
# the camera sees rather more than the square, so nothing on its edge is missed.
const TILE := 24.0
const HEIGHT := 18.0
const MAX_TILES := 24
const STAND_INS := ["police", "swat", "soldier", "gunner", "sniper", "juggernaut", "rocketeer"]
# Far enough up that no lamp of the site reaches, and the site is out of sight.
const STAGE := Vector3(0, 200, 0)
# What of a material changes the shader built for it; colours and numbers do not.
const FEATURES := ["transparency", "blend_mode", "cull_mode", "depth_draw_mode", "no_depth_test", "shading_mode",
	"diffuse_mode", "specular_mode", "disable_ambient_light", "disable_receive_shadows", "vertex_color_use_as_albedo",
	"vertex_color_is_srgb", "emission_enabled", "emission_operator", "normal_enabled", "rim_enabled", "clearcoat_enabled",
	"anisotropy_enabled", "ao_enabled", "refraction_enabled", "detail_enabled", "heightmap_enabled",
	"subsurf_scatter_enabled", "backlight_enabled", "uv1_triplanar", "uv1_world_triplanar", "uv2_triplanar",
	"texture_filter", "texture_repeat", "billboard_mode", "billboard_keep_scale", "grow", "fixed_size",
	"use_point_size", "use_particle_trails", "proximity_fade_enabled", "distance_fade_mode", "alpha_antialiasing_mode"]
const TEXTURES := ["albedo_texture", "normal_texture", "emission_texture", "roughness_texture", "metallic_texture"]

static var forced := false
# One material of each kind seen, held so that its shader is not thrown away
# with the level and built again on the next job.
static var kept := {}

var level: Node3D
# Told the share of the drawing that is done, 0 to 1.
var progress: Callable
var frames_drawn := 0
var revealed: Array[Node3D] = []
var stand_ins: Array[Node] = []

static func needed() -> bool:
	return forced or OS.has_feature("web")

# Awaited by whoever holds the curtain; the tree may be paused.
static func run(target: Node3D, on_progress := Callable()) -> void:
	var warm := ShaderWarmup.new()
	warm.level = target
	warm.progress = on_progress
	target.add_child(warm)
	await warm.draw_everything()
	warm.queue_free()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func draw_everything() -> void:
	var tiles: Array[Vector2] = []
	if GameSettings.light_graphics:
		tiles.append(Vector2(STAGE.x, STAGE.z))
	else:
		tiles = squares()
	if tiles.is_empty():
		return
	var tree := get_tree()
	var before := level.get_viewport().get_camera_3d()
	var camera := Camera3D.new()
	camera.fov = 90.0
	add_child(camera)
	camera.make_current()
	for culler in level.find_children("*", "SightCulling", true, false):
		culler.call("reveal_all")
	add_stand_ins()
	reveal(level)
	var above := HEIGHT
	var stage: Node3D
	if GameSettings.light_graphics:
		stage = set_stage(samples())
		above += STAGE.y
		camera.far = HEIGHT + 20.0
	# A surface needs a different shader under a lamp, under a torch and under
	# both than it does as the site is lit, so each square is drawn four times.
	var lamp := OmniLight3D.new()
	lamp.omni_range = TILE * 1.5
	lamp.light_energy = 0.1
	var torch := SpotLight3D.new()
	torch.spot_range = TILE * 2.0
	torch.spot_angle = 75.0
	torch.light_energy = 0.1
	add_child(lamp)
	add_child(torch)
	var passes := [[false, false], [true, false], [false, true], [true, true]]
	# On the stage a second frame, in case the first one only sends the meshes.
	var frames := 2 if stage != null else 1
	var total := tiles.size() * passes.size() * frames
	for lit in passes:
		lamp.visible = lit[0]
		torch.visible = lit[1]
		for tile in tiles:
			camera.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(tile.x, above, tile.y))
			camera.reset_physics_interpolation()
			lamp.global_position = Vector3(tile.x - 2.0, above - HEIGHT + 4.0, tile.y)
			torch.global_transform = Transform3D(camera.global_transform.basis, Vector3(tile.x + 2.0, above - HEIGHT + 10.0, tile.y))
			for frame in frames:
				if progress.is_valid():
					progress.call(float(frames_drawn) / total)
				await tree.process_frame
				frames_drawn += 1
	if stage != null:
		stage.queue_free()
	for node in revealed:
		if is_instance_valid(node):
			node.visible = false
	revealed.clear()
	for node in stand_ins:
		if is_instance_valid(node):
			node.queue_free()
	stand_ins.clear()
	if is_instance_valid(before):
		before.make_current()
	await tree.process_frame

# The first thing on the site of each kind that needs a shader of its own.
func samples() -> Dictionary:
	var found := {}
	for node in level.find_children("*", "GeometryInstance3D", true, false):
		var kind := signature(node as GeometryInstance3D)
		if kind != "" and not found.has(kind):
			found[kind] = node
	return found

static func signature(node: GeometryInstance3D) -> String:
	var parts: Array = [node.get_class(), look_of(node.material_override), look_of(node.material_overlay)]
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = (node as MeshInstance3D).mesh
		if mesh == null:
			return ""
	elif node is MultiMeshInstance3D:
		var many := (node as MultiMeshInstance3D).multimesh
		if many == null or many.mesh == null:
			return ""
		mesh = many.mesh
		parts.append_array([many.use_colors, many.use_custom_data])
	elif node is CPUParticles3D:
		mesh = (node as CPUParticles3D).mesh
	elif node is Label3D:
		var label := node as Label3D
		parts.append_array([label.billboard, label.no_depth_test, label.shaded, label.double_sided, label.fixed_size, label.alpha_cut])
	if mesh != null:
		for surface in mesh.get_surface_count():
			var format: Variant = (mesh as ArrayMesh).surface_get_format(surface) if mesh is ArrayMesh else mesh.get_class()
			var material: Material = mesh.surface_get_material(surface)
			if node is MeshInstance3D:
				material = (node as MeshInstance3D).get_active_material(surface)
			parts.append_array([format, look_of(material)])
	return str(parts)

static func look_of(material: Material) -> String:
	if material == null:
		return "-"
	var kind := material.get_class()
	if material is ShaderMaterial:
		var shader := (material as ShaderMaterial).shader
		kind += str(shader.get_instance_id()) if shader != null else ""
	elif material is BaseMaterial3D:
		for property: String in FEATURES:
			kind += ",%s" % str(material.get(property))
		for property: String in TEXTURES:
			kind += "1" if material.get(property) != null else "0"
	if material.next_pass != null:
		kind += "+" + look_of(material.next_pass)
	if not kept.has(kind):
		kept[kind] = material
	return kind

# A copy of each sample, shrunk to its place in a grid.
func set_stage(found: Dictionary) -> Node3D:
	var stage := Node3D.new()
	stage.name = "Stage"
	add_child(stage)
	var columns := maxi(1, ceili(sqrt(float(found.size()))))
	var cell := TILE / columns
	var place := 0
	for source: GeometryInstance3D in found.values():
		var copy := copy_of(source)
		copy.visible = true
		copy.visibility_range_begin = 0.0
		copy.visibility_range_end = 0.0
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(copy)
		# Told to emit only once in the tree: a shower that was switched off (a dry
		# night) complains if it is switched on before that.
		if copy is CPUParticles3D:
			(copy as CPUParticles3D).emitting = true
		var bounds := copy.get_aabb()
		var size := minf(1.0, cell * 0.8 / maxf(bounds.get_longest_axis_size(), 0.001))
		var spot := STAGE + Vector3((place % columns + 0.5) * cell - TILE * 0.5, 0.0, (place / columns + 0.5) * cell - TILE * 0.5)
		copy.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * size), spot - bounds.get_center() * size)
		copy.reset_physics_interpolation()
		place += 1
	return stage

static func copy_of(source: GeometryInstance3D) -> GeometryInstance3D:
	if source is MeshInstance3D:
		var mesh := MeshInstance3D.new()
		mesh.mesh = (source as MeshInstance3D).mesh
		for surface in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(surface, (source as MeshInstance3D).get_surface_override_material(surface))
		mesh.material_override = source.material_override
		mesh.material_overlay = source.material_overlay
		return mesh
	if source is MultiMeshInstance3D:
		var many := MultiMeshInstance3D.new()
		many.multimesh = (source as MultiMeshInstance3D).multimesh
		many.material_override = source.material_override
		many.material_overlay = source.material_overlay
		return many
	# Without its script or groups: it is only here to be drawn.
	var other := source.duplicate(0) as GeometryInstance3D
	if other is CPUParticles3D:
		# Particles stand still in a paused tree and would not be drawn at all.
		other.process_mode = Node.PROCESS_MODE_ALWAYS
		(other as CPUParticles3D).preprocess = (other as CPUParticles3D).lifetime
	return other

# The middle of every square of ground that has something on it.
func squares() -> Array[Vector2]:
	var side := TILE
	while true:
		var found := {}
		for node in level.find_children("*", "MeshInstance3D", true, false):
			var at: Vector3 = (node as Node3D).global_position
			found[Vector2i(floori(at.x / side), floori(at.z / side))] = true
		if found.size() <= MAX_TILES:
			var middles: Array[Vector2] = []
			for key in found:
				middles.append((Vector2(key) + Vector2(0.5, 0.5)) * side)
			return middles
		side *= 1.5
	return []

# Muzzle flashes, marks and the way out are hidden until they are needed.
func reveal(node: Node) -> void:
	for child in node.get_children():
		if child == self:
			continue
		if child is Node3D and not (child as Node3D).visible:
			(child as Node3D).visible = true
			revealed.append(child)
		reveal(child)

# What is not on the site yet: effects, the vehicles and whoever steps out of them.
func add_stand_ins() -> void:
	var agent := level.get_node_or_null("Agent") as Node3D
	if agent == null or level.get_node_or_null("Mission") == null:
		return
	var at := agent.global_position
	var seen := level.get_child_count()
	Effects.sparks(level, at + Vector3(1, 1, -2), Vector3.UP)
	Effects.puff(level, at + Vector3(-1, 0, -2))
	Effects.pickup(level, at + Vector3(0, 1, -2))
	for i in range(seen, level.get_child_count()):
		var burst := level.get_child(i)
		# Particles stand still in a paused tree and would not be drawn at all.
		burst.process_mode = Node.PROCESS_MODE_ALWAYS
		stand_ins.append(burst)
	var streak := Effects.tracer(level, at + Vector3(-2, 1, -3), at + Vector3(2, 1, -3), Color(1.0, 0.82, 0.45), 30.0)
	if streak != null:
		stand_ins.append(streak)
	var motor := Police.new()
	add_child(motor)
	motor.build_materials()
	var parked := 0.0
	for kind in ["police", "swat", "soldier"]:
		motor.build_car(at + Vector3(parked, 0, -6), 0.0, kind)
		parked += 3.0
	for i in STAND_INS.size():
		var spot := at + Vector3(float(i) - 3.0, 0.05, -3.5)
		var officer := LevelMap.guard({"name": "Warmup%d" % i, "kind": STAND_INS[i], "at": [spot.x, spot.y, spot.z], "patrol": [[spot.x, spot.z]]})
		officer.set_meta("reinforcement", true)
		level.add_child(officer)
		stand_ins.append(officer)
