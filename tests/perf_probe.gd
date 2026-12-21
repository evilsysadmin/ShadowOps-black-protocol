extends Node
# Where the frame budget goes in a level: node, mesh, light and draw-call counts, from
# where the player starts. Driven by scripts/perf-probe.sh; never part of the smoke run.
#   PROBE="hotel;archive"

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	for scene_name in OS.get_environment("PROBE").split(";"):
		var scene: Node = load("res://scenes/%s.tscn" % scene_name).instantiate()
		add_child(scene)
		for i in range(40):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		report(scene_name, scene)
		scene.queue_free()
		for i in range(3):
			await get_tree().process_frame
	get_tree().quit(0)

func walk(node: Node, acc: Dictionary) -> void:
	acc["nodes"] += 1
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		acc["meshes"] += 1
		if mi.mesh != null:
			acc["mesh_ids"][mi.mesh.get_instance_id()] = true
			acc["surfaces"] += mi.mesh.get_surface_count()
			for s in range(mi.mesh.get_surface_count()):
				var m := mi.get_active_material(s)
				if m != null:
					acc["mat_ids"][m.get_instance_id()] = true
					if m is StandardMaterial3D and (m as StandardMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
						acc["transparent"] += 1
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			acc["shadow_casters"] += 1
	elif node is MultiMeshInstance3D:
		acc["multimesh"] += 1
	elif node is OmniLight3D:
		acc["omni"] += 1
		if (node as Light3D).shadow_enabled:
			acc["omni_shadow"] += 1
	elif node is SpotLight3D:
		acc["spot"] += 1
		if (node as Light3D).shadow_enabled:
			acc["spot_shadow"] += 1
	elif node is DirectionalLight3D:
		acc["dir"] += 1
		if (node as Light3D).shadow_enabled:
			acc["dir_shadow"] += 1
	elif node is CollisionShape3D:
		acc["colliders"] += 1
	elif node is GPUParticles3D or node is CPUParticles3D:
		acc["particles"] += 1
	for c in node.get_children():
		walk(c, acc)

func report(name: String, scene: Node) -> void:
	var acc := {"nodes": 0, "meshes": 0, "mesh_ids": {}, "mat_ids": {}, "surfaces": 0, "transparent": 0,
		"shadow_casters": 0, "multimesh": 0, "omni": 0, "omni_shadow": 0, "spot": 0, "spot_shadow": 0,
		"dir": 0, "dir_shadow": 0, "colliders": 0, "particles": 0}
	walk(scene, acc)
	var rs := RenderingServer
	var out := "PERF %s nodes=%d meshes=%d unique_meshes=%d surfaces=%d materials=%d transparent_surfaces=%d" % [
		name, acc["nodes"], acc["meshes"], acc["mesh_ids"].size(), acc["surfaces"], acc["mat_ids"].size(), acc["transparent"]]
	out += " shadow_casters=%d multimesh=%d omni=%d(shadow %d) spot=%d(shadow %d) dir=%d(shadow %d) colliders=%d particles=%d" % [
		acc["shadow_casters"], acc["multimesh"], acc["omni"], acc["omni_shadow"], acc["spot"], acc["spot_shadow"],
		acc["dir"], acc["dir_shadow"], acc["colliders"], acc["particles"]]
	out += " draw_calls=%d objects=%d primitives=%d" % [
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
	print(out)
