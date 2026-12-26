extends Node3D
# The site alarm: red call points on the walls, one klaxon, and a terminal in
# the security corner that can shut the whole thing off.

const SoundSynth = preload("res://scripts/sound_synth.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

const RING_SECONDS := 60.0
const FLASH_HZ := 1.6

var panels: Array[Node3D] = []
var ringing := false
var disabled := false
var remaining := 0.0
var times_rung := 0
var clock := 0.0
var siren: AudioStreamPlayer
var banner: Label
var terminal: Node3D
var lamp: StandardMaterial3D
var halo: StandardMaterial3D
var screen: StandardMaterial3D
var mark: Label3D

# Panels come from the level file; the terminal is where its hacking job is.
func setup(entries: Array, console: Dictionary, hud: CanvasLayer) -> void:
	build_materials()
	for entry in entries:
		panels.append(build_panel(vector(entry["at"]), facing(entry.get("face", [0, 1]))))
	if not console.is_empty():
		terminal = build_terminal(vector(console["at"]), facing(console.get("face", [0, 1])))
	siren = AudioStreamPlayer.new()
	var loop := SoundSynth.stream("siren").duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	siren.stream = loop
	siren.volume_db = -13.0
	add_child(siren)
	GameSettings.add_siren(siren)
	banner = Label.new()
	FieldHud.dress(banner, 15, Color(1.0, 0.36, 0.28), true)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	# A small notice along the top edge; the middle of the screen is for the fight.
	banner.offset_left = -230
	banner.offset_right = 230
	banner.offset_top = 8
	banner.offset_bottom = 34
	if TouchControls.active:
		# Under the row of buttons.
		banner.offset_top = 92
		banner.offset_bottom = 122
	banner.hide()

static func vector(at: Array) -> Vector3:
	return Vector3(at[0], at[1], at[2])

static func facing(face: Array) -> Vector3:
	return Vector3(face[0], 0, face[1])

func armed() -> bool:
	return not panels.is_empty() and not disabled

# True when this call is the one that sets it off.
func trigger() -> bool:
	if not armed():
		return false
	var first := not ringing
	ringing = true
	remaining = RING_SECONDS
	if first:
		times_rung += 1
		clock = 0.0
		siren.play()
		banner.text = "ALARM" + ("  ·  the security terminal can cut it" if terminal != null else "") + ("" if TouchControls.active else "  ·  [N] sound")
		banner.show()
		if mark != null:
			mark.show()
		flash()
	return first

func silence() -> void:
	if not ringing:
		return
	ringing = false
	remaining = 0.0
	siren.stop()
	banner.hide()
	if mark != null:
		mark.hide()
	lamp.emission_energy_multiplier = 0.25
	halo.albedo_color.a = 0.0

# Hacked: it stops and it will not ring again.
func disable() -> void:
	silence()
	disabled = true
	if screen != null:
		screen.albedo_color = Color(0.04, 0.05, 0.05)
		screen.emission = Color(0.02, 0.03, 0.03)

func _physics_process(delta: float) -> void:
	if not ringing:
		return
	clock += delta
	remaining -= delta
	if remaining <= 0.0:
		silence()
		return
	flash()

func flash() -> void:
	var beat := 0.5 + 0.5 * cos(clock * TAU * FLASH_HZ)
	lamp.emission_energy_multiplier = 0.4 + 3.2 * beat
	halo.albedo_color.a = 0.55 * beat
	banner.modulate.a = 0.55 + 0.45 * beat

func build_materials() -> void:
	lamp = Kinds.standard()
	lamp.albedo_color = Color(0.8, 0.06, 0.03)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.12, 0.05)
	lamp.emission_energy_multiplier = 0.25
	# A painted glow: a real light on every panel would break the light budget.
	var fall := Gradient.new()
	fall.set_color(0, Color(1.0, 0.16, 0.08, 1.0))
	fall.set_color(1, Color(1.0, 0.1, 0.05, 0.0))
	var disc := GradientTexture2D.new()
	disc.gradient = fall
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	halo = Kinds.flat()
	halo.albedo_texture = disc
	halo.albedo_color = Color(1, 1, 1, 0.0)
	halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo.cull_mode = BaseMaterial3D.CULL_DISABLED
	halo.disable_fog = true

func paint(colour: Color, rough := 0.55) -> StandardMaterial3D:
	var material := Kinds.standard()
	material.albedo_color = colour
	material.roughness = rough
	return material

func box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.position = at
	mesh.material_override = material
	parent.add_child(mesh)
	return mesh

# A thing fixed to a wall, its front along `face`.
func mount(label: String, at: Vector3, face: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = label
	add_child(root)
	root.position = at
	root.rotation.y = atan2(face.x, face.z)
	return root

func build_panel(at: Vector3, face: Vector3) -> Node3D:
	var root := mount("AlarmPanel%d" % panels.size(), at, face)
	var red := paint(Color(0.55, 0.05, 0.04))
	var dark := paint(Color(0.08, 0.08, 0.08))
	var white := paint(Color(0.85, 0.84, 0.80))
	box(root, Vector3(0.30, 0.36, 0.09), Vector3.ZERO, red)
	box(root, Vector3(0.20, 0.20, 0.02), Vector3(0, -0.03, 0.052), white)
	box(root, Vector3(0.07, 0.07, 0.04), Vector3(0, -0.03, 0.07), dark)
	box(root, Vector3(0.13, 0.10, 0.11), Vector3(0, 0.25, 0.01), lamp)
	box(root, Vector3(0.035, 0.6, 0.035), Vector3(0, 0.62, -0.03), dark)
	var glow := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.7, 1.7)
	glow.mesh = quad
	glow.material_override = halo
	glow.position = Vector3(0, 0.25, 0.09)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow)
	var word := Label3D.new()
	word.text = "ALARM"
	word.pixel_size = 0.0018
	word.font_size = 36
	word.position = Vector3(0, 0.12, 0.052)
	word.visibility_range_end = 14.0
	root.add_child(word)
	return root

func build_terminal(at: Vector3, face: Vector3) -> Node3D:
	var root := mount("AlarmTerminal", at, face)
	var casing := paint(Color(0.16, 0.18, 0.19))
	var dark := paint(Color(0.07, 0.07, 0.08))
	screen = paint(Color(0.10, 0.55, 0.34))
	screen.emission_enabled = true
	screen.emission = Color(0.10, 0.60, 0.36)
	box(root, Vector3(0.66, 0.52, 0.10), Vector3(0, 0.06, -0.02), casing)
	box(root, Vector3(0.50, 0.30, 0.02), Vector3(0, 0.13, 0.035), screen)
	box(root, Vector3(0.52, 0.05, 0.20), Vector3(0, -0.17, 0.08), dark)
	box(root, Vector3(0.05, 0.03, 0.02), Vector3(0.24, -0.08, 0.04), lamp)
	# Findable through walls while the klaxon is going.
	mark = Label3D.new()
	mark.text = "ALARM TERMINAL"
	mark.pixel_size = 0.0012
	mark.fixed_size = true
	mark.font_size = 24
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.no_depth_test = true
	mark.modulate = Color(1.0, 0.5, 0.35)
	mark.position = Vector3(0, 0.55, 0.05)
	mark.hide()
	root.add_child(mark)
	return root
