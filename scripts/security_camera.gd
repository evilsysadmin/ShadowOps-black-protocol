extends StaticBody3D
# Sweeping CCTV. Its light cone is the tell: stay out of it, hide, or shoot it.
# Separate from field security, so guard reports and rewards are unchanged.

const Footage = preload("res://scripts/footage.gd")
const Darkness = preload("res://scripts/darkness.gd")

const RANGE := 9.0
const HALF_ANGLE := 0.45
const SWEEP := 0.60
const SWEEP_SPEED := 0.55
const PITCH := 0.38
# Seconds inside the cone before the alarm; crouching buys time, not invisibility.
const STANDING_EXPOSURE := 1.6
const CROUCHED_EXPOSURE := 2.6
const CALM_COLOR := Color(0.45, 0.85, 0.70)
const WARN_COLOR := Color(1.0, 0.68, 0.22)
const ALARM_COLOR := Color(1.0, 0.22, 0.18)

var base_yaw := 0.0
var sweep_time := 0.0
var exposure := 0.0
var triggered := false
var ever_triggered := false
# Set once this camera has a usable clip of the agent.
var clip_made := false
var health := 1
var player: CharacterBody3D
var mission: Node
# A level that is short of light budget can keep the visible beam and drop the
# spotlight behind it.
var cast_light := true
var cone: Node3D
var beam_material: StandardMaterial3D
var status: Label3D

func _ready() -> void:
	add_to_group("cctv")
	player = get_parent().get_node("Agent") as CharacterBody3D
	mission = get_parent().get_node("Mission")
	var size := Vector3(0.28, 0.22, 0.46)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.62, 0.66, 0.68)
	mesh.material_override = material
	add_child(mesh)
	var collider := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = size
	collider.shape = bounds
	add_child(collider)
	if cast_light:
		var spot := SpotLight3D.new()
		spot.spot_range = RANGE
		spot.spot_angle = rad_to_deg(HALF_ANGLE)
		spot.light_energy = 5.0
		spot.shadow_enabled = false
		cone = spot
	else:
		cone = Node3D.new()
	cone.position.z = -0.30
	add_child(cone)
	build_beam()
	status = Label3D.new()
	status.position.y = 0.32
	status.font_size = 36
	status.pixel_size = 0.004
	status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(status)
	aim_at_sweep()
	refresh()

# Faint visible volume: a light alone is unreadable on a dark floor.
func build_beam() -> void:
	var length := RANGE * 0.85
	var shape := CylinderMesh.new()
	shape.top_radius = 0.02
	shape.bottom_radius = length * tan(HALF_ANGLE)
	shape.height = length
	shape.cap_top = false
	shape.cap_bottom = false
	var beam := MeshInstance3D.new()
	beam.mesh = shape
	beam.rotation.x = PI * 0.5
	beam.position.z = -length * 0.5
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam_material = StandardMaterial3D.new()
	beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_material.disable_fog = true
	beam_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = beam_material
	cone.add_child(beam)
	beam.position.z += 0.30

func _physics_process(delta: float) -> void:
	if health <= 0 or not bool(player.get("controls_enabled")):
		return
	sweep_time += delta
	aim_at_sweep()
	var murk := Darkness.NOTICE if Darkness.covers(get_parent(), player.global_position) else 1.0
	advance(delta * murk if exposure < 1.0 else delta, sees_player() and not passes_as_public(), bool(player.get("crouched")))

func aim_at_sweep() -> void:
	rotation = Vector3(-PITCH, base_yaw + sin(sweep_time * SWEEP_SPEED) * SWEEP, 0.0)

func advance(delta: float, visible_target: bool, crouched: bool) -> void:
	if health <= 0:
		return
	if visible_target:
		exposure = minf(1.0, exposure + delta / (CROUCHED_EXPOSURE if crouched else STANDING_EXPOSURE))
	else:
		exposure = maxf(0.0, exposure - delta * 0.5)
	if exposure >= Footage.CLIP_EXPOSURE and not clip_made and mission.has_method("record_clip"):
		clip_made = true
		mission.call("record_clip", String(name))
	if exposure >= 1.0 and not triggered:
		triggered = true
		ever_triggered = true
		mission.call("raise_external_alarm", player.global_position, "AGENT / The camera has made me.")
	elif exposure <= 0.0:
		triggered = false
	refresh()

func passes_as_public() -> bool:
	if is_instance_valid(mission) and mission.get("alert_announced") == true:
		return false
	return player.has_method("blends_in") and bool(player.call("blends_in"))

func sees_player() -> bool:
	var origin := cone.global_position
	var target := player.global_position + Vector3(0, float(player.call("eye_height")), 0)
	var offset := target - origin
	if offset.length() > Darkness.reach(RANGE, Darkness.covers(get_parent(), player.global_position)) or (-global_transform.basis.z).angle_to(offset) > HALF_ANGLE:
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider") == player

func receive_hit(amount: int) -> void:
	if health <= 0 or amount <= 0:
		return
	health = 0
	exposure = 0.0
	refresh()

func refresh() -> void:
	var tint := CALM_COLOR
	status.text = "CCTV"
	if health <= 0:
		status.text = "OFFLINE"
		tint = Color(0.55, 0.62, 0.64)
	elif triggered:
		status.text = "CCTV ALARM"
		tint = ALARM_COLOR
	elif exposure > 0.0:
		status.text = "CCTV %d%%" % int(exposure * 100.0)
		tint = WARN_COLOR
	status.modulate = tint
	if cone is Light3D:
		(cone as Light3D).light_color = tint
	beam_material.albedo_color = Color(tint.r, tint.g, tint.b, 0.045)
	cone.visible = health > 0
