extends Node
# Renders a side-view icon of every weapon in the catalogue from its own model:
#   godot --rendering-driver opengl3 --path . res://tools/render_weapon_icons.tscn
# Output goes to assets/ui/weapon_icons/<weapon id>.png. Run it by hand after a
# weapon model changes; the game only reads the PNGs.

const VisualRig = preload("res://scripts/character_visual.gd")
const WeaponCatalog = preload("res://scripts/weapons.gd")
const OUTPUT := "res://assets/ui/weapon_icons/"
const SIZE := Vector2i(384, 288)
const FILL := 0.86

func _ready() -> void:
	call_deferred("render_all")

func render_all() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	for id in WeaponCatalog.CATALOG:
		await render_icon(id)
	print("WEAPON ICONS WRITTEN")
	get_tree().quit(0)

func render_icon(id: String) -> void:
	var view := SubViewport.new()
	view.size = SIZE
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.58, 0.64)
	env.ambient_light_energy = 0.3
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	for setup in [[Vector3(-35, 50, 0), 2.3, Color(1.0, 0.94, 0.84)], [Vector3(-20, -130, 0), 1.0, Color(0.45, 0.80, 0.92)], [Vector3(25, 20, 0), 0.5, Color(0.9, 0.9, 1.0)]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = setup[0]
		light.light_energy = setup[1]
		light.light_color = setup[2]
		view.add_child(light)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.62, 0.68, 0.72)
	metal.metallic = 0.3
	metal.roughness = 0.38
	var root := Node3D.new()
	view.add_child(root)
	var box := AABB()
	var first := true
	for part in VisualRig.load_weapon_parts(WeaponCatalog.CATALOG[id]["model"]):
		var mesh := MeshInstance3D.new()
		mesh.mesh = part["mesh"]
		mesh.transform = part["transform"]
		# The lettering and the grip panels keep their own tone, or they vanish.
		var part_name := str(part["name"])
		if not (part_name.begins_with("Mark") or part_name.begins_with("DotMark") or part_name.begins_with("Panel") or part_name.begins_with("Badge")):
			mesh.material_override = metal
		root.add_child(mesh)
		var bounds: AABB = part["transform"] * part["mesh"].get_aabb()
		box = bounds if first else box.merge(bounds)
		first = false
	# Seen from the weapon's side with the muzzle to the right.
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.add_child(cam)
	var centre := box.get_center()
	# A little off the true side so the planes of the slide and grip catch the light.
	cam.position = centre + Vector3(2.0, 0.55, -0.55)
	cam.look_at(centre, Vector3.UP)
	var right := cam.global_transform.basis.x
	var up := cam.global_transform.basis.y
	var spread := Vector2.ZERO
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for i in range(8):
		var corner := box.get_endpoint(i)
		low = Vector2(minf(low.x, corner.dot(right)), minf(low.y, corner.dot(up)))
		high = Vector2(maxf(high.x, corner.dot(right)), maxf(high.y, corner.dot(up)))
	spread = high - low
	var aspect := float(SIZE.x) / float(SIZE.y)
	cam.size = maxf(spread.y, spread.x / aspect) / FILL
	cam.current = true
	for i in range(4):
		await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path(OUTPUT + id + ".png"))
	view.queue_free()
