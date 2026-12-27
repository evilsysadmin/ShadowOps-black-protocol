extends RefCounted
# The pictures on the walls. One atlas holds six canvases (tools/build_paintings.py)
# and where a picture hangs decides which of them it shows.

const MeshData := preload("res://scripts/mesh_data.gd")
const Kinds := preload("res://scripts/material_kinds.gd")
const ATLAS := preload("res://assets/textures/paintings.png")
const ACROSS := 3
const DOWN := 2
# A gallery's own lamps: enough that a picture reads in a dim room.
const PICTURE_LIGHT := 0.12

static var shared: StandardMaterial3D
static var cache := {}

static func which(at: Vector3) -> int:
	return posmod(roundi(at.x * 1.3 + at.z * 0.7 + at.y), ACROSS * DOWN)

static func material() -> StandardMaterial3D:
	if shared == null:
		shared = Kinds.standard()
		shared.albedo_texture = ATLAS
		shared.roughness = 0.8
		shared.emission_enabled = true
		shared.emission_texture = ATLAS
		shared.emission = Color.BLACK
		shared.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		shared.emission_energy_multiplier = PICTURE_LIGHT
		Kinds.light_up(shared)
	return shared

static func hang(size: Vector2, at: Vector3) -> MeshInstance3D:
	var cell := which(at)
	var key := [cell, size]
	if not cache.has(key):
		cache[key] = canvas(size, cell)
	var picture := MeshInstance3D.new()
	picture.mesh = cache[key]
	picture.material_override = material()
	picture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return picture

# Two faces back to back, so it shows whichever wall it is hung on.
static func canvas(size: Vector2, cell: int) -> ArrayMesh:
	var from := Vector2(float(cell % ACROSS) / ACROSS, float(cell / ACROSS) / DOWN)
	var span := Vector2(1.0 / ACROSS, 1.0 / DOWN)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for face: float in [1.0, -1.0]:
		var base := points.size()
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			points.append(Vector3((corner.x - 0.5) * size.x * face, (0.5 - corner.y) * size.y, 0.012 * face))
			normals.append(Vector3(0, 0, face))
			uvs.append(from + corner * span)
		for step in [0, 1, 2, 0, 2, 3]:
			indices.append(base + step)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return MeshData.from_arrays(arrays)
