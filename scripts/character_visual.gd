extends Node3D

const HitZones = preload("res://scripts/hit_zones.gd")
const RunCycle := preload("res://scripts/run_cycle.gd")
const MeshKit = preload("res://scripts/mesh_kit.gd")
const SurfaceKit = preload("res://scripts/surface_kit.gd")
const Baked = preload("res://scripts/baked.gd")
const MeshData = preload("res://scripts/mesh_data.gd")
# Articulated visual rig, independent of the character collider. Bodies are
# authored meshes; joints and animation are code.
var hips: Node3D
var torso: Node3D
var thighs: Array[Node3D] = []
var knees: Array[Node3D] = []
var ankles: Array[Node3D] = []
const UPPER_LEG := 0.42
const LOWER_LEG := 0.365
const ANKLE_FLOOR_HEIGHT := 0.09
const HIP_HEIGHT := 0.89
const CROUCH_HIP_HEIGHT := 0.53
# Furthest a planted foot travels under the hips; the legs cannot reach more.
const STANCE_REACH := 0.60
const WALK_REACH := 0.95
# A runner covers more ground per contact than a jogger's shuffle.
const RUN_REACH := 0.62
var shoulders: Array[Node3D] = []
var elbows: Array[Node3D] = []
var phase := 0.0
var idle_phase := 0.0
var stride := 0.0
var run_blend := 0.0
var cover_blend := 0.0
# The shoulder he has to the cover (+1 faces right, left shoulder to it), and
# whether the gun is going over the top unsighted.
var cover_side := 1.0
# Where the cover is from him, in his own frame.
var wall_way := Vector3.FORWARD
var blind_firing := false
# Carries a gun in cover without the draw gesture (guards).
var cover_armed := false
var blind_blend := 0.0
# Blind fire round the end of a wall instead of over the top, and which way the
# end is. While leaning out to aim, which side he leans to.
var blind_round := false
var edge_way := Vector3.RIGHT
var peek_lean := 0.0
var lean_blend := 0.0
var brake_blend := 0.0
var turn_blend := 0.0
var previous_speed := 0.0
var previous_world_travel := Vector2.ZERO
# Local visual-space travel: X is right, negative Y is forward.
var gait_direction := Vector2(0.0, -1.0)
var stance := 0.0
var aim_blend := 0.0
# Set while the weapon is out without being aimed: it rides low in the firing hand.
var drawn := false
var drawn_blend := 0.0
# Putting the gun away or taking it out: the hand visits the shoulder holster
# under the left arm. Negative while there is no gesture running.
var holster_clock := -1.0
var was_drawn := false
# A guard searching in the dark carries his torch in the free hand, held out.
var torch_out := false
# On a cigarette break: the left hand goes to the mouth and back.
var smoking := false
var smoke_blend := 0.0
var smoke_clock := 0.0
var cigarette: Node3D
# Something in the right hand with a bystander's routine: "drink", "call" or none.
var gesture := ""
var gesture_blend := 0.0
var gesture_clock := 0.0
var held_thing: Node3D
var held_kind := ""
var fumes: CPUParticles3D
var torch_blend := 0.0
var torch_prop: MeshInstance3D
const HOLSTER_SECONDS := 0.75
# Drawing is the hurried half of the pair: nothing fires until it is done.
const DRAW_SECONDS := 0.36
# How much of the source cycle's bounce, lean, shoulder twist and flared elbows
# our suited agent keeps: at full strength it is a jogger in the park.
# Where the grip disappears into the jacket, in torso space.
const HOLSTER_AT := Vector3(-0.15, 0.38, -0.115)
var shot_pose := 0.0
# Going over something: how far along (-1 when not) and where the hand rests.
var vault_phase := -1.0
var vault_hand := Vector3.INF
var reload_pose := 0.0
var reload_visual_progress := 0.0
var impact_pose := 0.0
var impact_direction := Vector2.ZERO
# A short gesture on top of the walk: "reach" to take something, "lunge" to
# take a guard down. Startle is the jolt of being found; scan is how much a
# searching guard sweeps their head about.
const ACT_SECONDS := {"reach": 0.9, "lunge": 0.65, "toss": 0.5, "kick": 0.7}
var act_kind := ""
var act_time := 0.0
var startle := 0.0
var scan := 0.0
var scan_clock := 0.0
const COLLAPSE_DURATION := 0.55
const Ragdoll = preload("res://scripts/ragdoll.gd")
# Real physics fall for guards (off in the tests that read the scripted collapse).
static var physical_falls := true
var ragdoll: Node3D
var collapsing := false
var collapse_elapsed := 0.0
var collapse_side := 1.0
var collapse_pitch := 0.0
var collapse_start_hips := Vector3.ZERO
var collapse_joints: Array[Node3D] = []
var collapse_rest: Array[Vector3] = []
# Where each joint ends up: every body settles a little differently, never as a doll.
var collapse_final: Array[Vector3] = []
var collapse_yaw := 0.0
var collapse_tilt := 0.0
var collapse_drift := Vector3.ZERO
var held_prop: Node3D
var pistol_node: Node3D
# Seen over the shoulder a handgun is a few pixels: it grows a little as it comes up.
const AIM_GUN_SCALE := 1.4
# The guns are modelled slim; from the shoulder camera a slim slide reads as a tube.
# Width and height are bulked so the silhouette reads as a handgun from behind and above.
const GUN_BULK := Vector3(1.7, 1.05, 1.1)
var outfit: Node3D
var head: Node3D
# Set before build(): "agent", "guard", "clerk", "guest", "handler" or "rook".
var look := "agent"
# The agent before he can afford to look the part: tee, jeans and old issue boots.
var casual := false
# "balaclava", false pieces joined by "+", or nothing; set before build().
var face_cover := ""
const UNDER_WOOL := ["Hair", "Beard", "Moustache", "Goatee", "Bun", "Glasses"]
const WIG_HAIR := Color(0.46, 0.30, 0.12)
const BOOT_LEATHER := Color(0.135, 0.085, 0.052)
# Set before build(): a guard without the peaked cap, so a patrol is not four caps.
var bareheaded := false
# Set before build(): somebody else's clothes on this particular skin and hair.
var own_colouring := false
# glTF of the sidearm in hand; set before build().
var weapon_model := DEFAULT_WEAPON_MODEL
# Civilians never draw a weapon: skip its sixteen-odd parts entirely.
var armed := true
# Security without a gun: a baton in the right hand, raised when there is trouble.
var baton := false
var baton_out := false
var baton_swing := 0.0
# An armed man in a suit has two right hands and two left: the pair that closes
# on a grip and the pair that hangs idle. Only one of each is ever shown.
var grip_hands: Array[MeshInstance3D] = []
var idle_hands: Array[MeshInstance3D] = []
# Both hands are on something heavy: a body being dragged.
var hauling := false
var haul_blend := 0.0
# Both ends of the garrote: the hands that pull it, and the neck it is round.
var strangling := false
var choking := false
var wire_blend := 0.0
var choke_blend := 0.0
var choke_time := 0.0
# Given up: both hands where they can be seen.
var hands_up := false
var surrender_blend := 0.0
# Accessories shown on the weapon, set before build: a can at the muzzle, a longer magazine.
const SUPPRESSOR_MODEL := "res://assets/weapons/suppressor.glb"
var fit_suppressor := false
var fit_extension := ""
var weapon_muzzle := Vector3.ZERO
# Where the support hand closes on the carried weapon; set before build, from the catalog.
var support_grip := SUPPORT_GRIP
# Extra chest turn for a weapon the support hand has to reach further along.
var blade_extra := 0.0
# Joint height that leaves a visible neck under the authored head.
const HEAD_HEIGHT := 0.79
const AUTHORED_SKIN := Color(0.58, 0.39, 0.29)
const AUTHORED_HAIR := Color(0.075, 0.060, 0.048)
const DEFAULT_WEAPON_MODEL := "res://assets/weapons/pistol.glb"
# Where the pistol's grip sits in the held prop, so the fist closes on it.
const PISTOL_HOLD := Vector3(-0.028, -0.012, -0.028)
# How far that is from where the catalog's foregrips are measured from.
const HOLD_SHIFT := PISTOL_HOLD - Vector3(0.0, 0.045, -0.020)
const LONG_ARM_MODELS := ["mg_field.glb", "rifle_marksman.glb", "launcher_rocket.glb"]
const LONG_ARM_BULK := Vector3(1.25, 1.1, 1.1)
# Held like a handgun, but cocked by a handle: there is no slide to draw back.
const HANDLE_MODELS := ["smg_compact.glb"]
const AUTHORED_FILES := ["res://assets/characters/agent.glb", "res://assets/characters/wardrobe.glb",
	"res://assets/characters/tactical.glb"]
# Set before build() on a guard: what he is, which decides what he wears; and his
# rank, which only shows on the patrol's chest.
const CorpseBake = preload("res://scripts/corpse_bake.gd")
const Kinds = preload("res://scripts/material_kinds.gd")
var role := "patrol"
var rank := ""
# Joints of the two bodies (see tools/human_body.py): guards and civilians are
# cut from the same man's and woman's mesh and hang from the same places.
const SHOULDER := Vector3(0.215, 0.53, 0.0)
const SHOULDER_WOMAN := Vector3(0.185, 0.52, 0.0)
const ELBOW := Vector3(0.020, -0.29, 0.0)
const HIP_HALF := 0.11
const HIP_HALF_WOMAN := 0.103
const FACES := 4
# Heads nobody else is issued: the agent's, the handler's and the supplier's.
const OWN_FACES := {"agent": "4", "handler": "5", "rook": "6"}
const WOMEN := ["clerk"]
const HAIR_EASE := 1.035

# The staff are women; so is a share of the guests, by name.
static func is_woman(kind: String, who: String) -> bool:
	if kind in WOMEN:
		return true
	return kind == "guest" and who != "" and (who.contains("Widow") or trait_of(who, "woman", 5) < 2)
# The skins that suit each of the four heads.
const FACE_SKINS := [[0, 1, 5], [3, 4, 3], [5, 1, 0], [0, 2, 1]]
# Who wears a helmet, and which of them fight in camouflage.
const HELMETED := ["swat", "soldier", "gunner", "sniper", "rocketeer", "juggernaut"]
const CAMOUFLAGED := ["soldier", "gunner", "sniper", "rocketeer", "juggernaut"]
const SUIT_PARTS := ["Chest", "Shirt", "Tie", "LapelL", "LapelR", "PocketL", "PocketR", "Button0",
	"Button1", "Seam", "Vent", "Pelvis", "ShirtCollar", "JacketCollar"]
const LIMB_PARTS := ["UpperArm", "Forearm", "Cuff", "Hand", "Thigh", "Shin", "Shoe", "Sole"]
# Pieces too small to read at range or to matter in a shadow: they stop casting
# one and drop out beyond DETAIL_RANGE metres, which trims the draw calls of
# every figure that is not close to the camera.
const DETAIL_PARTS := ["GloveCuffL", "GloveCuffR", "ChinStrap", "GoggleStrap", "KneeStrapL", "KneeStrapR",
	"Lace0L", "Lace0R", "Lace1L", "Lace1R", "Lace2L", "Lace2R", "Sclera0", "Sclera1", "Sclera2", "Sclera3",
	"Iris0", "Iris1", "Iris2", "Iris3", "TacCapBadge", "CargoFlapL", "CargoFlapR", "Button0", "Button1", "Seam", "Vent", "PocketL", "PocketR", "ShirtCollar",
	"CuffL", "CuffR", "SoleL", "SoleR", "Tie", "Zip", "FlapL", "FlapR", "NameBadge", "Badge",
	"Glasses", "Sclera", "Iris", "Buckle", "JeansFly", "JeansPocketL", "JeansPocketR", "JeansPatchL", "JeansPatchR"]
const DETAIL_RANGE := 15.0
# Torso and head pieces swapped per look, plus skin and hair colours.
const LOOKS := {
	"agent": {"drop": [], "add": [], "limb_add": [], "hair": Color(0.115, 0.078, 0.052)},
	# A guard's clothes are chosen by kit_list(); only his colouring comes from here.
	"guard": {"drop": [], "add": [], "limb_add": [], "skin": Color(0.46, 0.30, 0.22)},
	"clerk": {"drop": [], "add": ["Bun", "NameBadge"], "limb_add": [],
		"skin": Color(0.72, 0.52, 0.41), "hair": Color(0.20, 0.08, 0.035)},
	# No tie and an open neck: the contract's man is the one in a full suit.
	"guest": {"drop": ["Tie", "PocketL", "PocketR"], "add": [], "limb_add": [],
		"skin": Color(0.64, 0.46, 0.36), "hair": Color(0.36, 0.34, 0.31)},
	# A contract's man: the full suit, so he reads at a glance among coats and waistcoats.
	"collector": {"drop": [], "add": [], "limb_add": [],
		"skin": Color(0.64, 0.46, 0.36), "hair": Color(0.05, 0.04, 0.035)},
	"handler": {"drop": [], "add": ["Glasses"], "limb_add": [],
		"skin": Color(0.65, 0.46, 0.35), "hair": Color(0.36, 0.36, 0.35)},
	"rook": {"drop": ["Tie", "LapelL", "LapelR", "PocketL", "PocketR", "Button0", "Button1", "ShirtCollar",
		"JacketCollar"],
		"add": ["Beard", "Zip", "FlapL", "FlapR"], "limb_add": [],
		"skin": Color(0.56, 0.37, 0.27), "hair": Color(0.13, 0.09, 0.065), "shirt": Color(0.075, 0.080, 0.085)},
}
# Who the figure is, if anyone in particular: the same name always gets the same
# face, and no two people on a site need share one. Empty keeps the look as drawn.
var persona := ""
const SKINS: Array[Color] = [Color(0.74, 0.55, 0.43), Color(0.66, 0.47, 0.36), Color(0.56, 0.38, 0.27),
	Color(0.46, 0.30, 0.22), Color(0.33, 0.21, 0.15), Color(0.70, 0.50, 0.40)]
const HAIRS: Array[Color] = [Color(0.05, 0.04, 0.035), Color(0.13, 0.085, 0.055), Color(0.24, 0.13, 0.06),
	Color(0.42, 0.29, 0.13), Color(0.36, 0.34, 0.32), Color(0.30, 0.09, 0.04)]

# A stable draw in [0, count) for one trait of one person.
static func trait_of(who: String, part: String, count: int) -> int:
	return absi((who + "/" + part).md5_text().substr(0, 7).hex_to_int()) % count

# The look with this person's own colouring, whiskers and spectacles.
static func persona_style(kind: String, who: String) -> Dictionary:
	var style: Dictionary = LOOKS[kind].duplicate(true)
	if who == "":
		return style
	style["skin"] = SKINS[trait_of(who, "skin", SKINS.size())]
	var hair: Color = HAIRS[trait_of(who, "hair", HAIRS.size())]
	# Nobody with the darkest skin here goes fair or ginger.
	if (style["skin"] as Color).r < 0.40:
		hair = HAIRS[trait_of(who, "hair", 2)]
	style["hair"] = hair
	# The clerk's bun marks a woman's figure: no whiskers there.
	if not is_woman(kind, who):
		var whiskers := trait_of(who, "whiskers", 10)
		if whiskers == 0:
			style["add"].append("Beard")
		elif whiskers <= 2:
			style["moustache"] = true
		elif whiskers <= 4:
			style["goatee"] = true
	if trait_of(who, "glasses", 6) == 0 and not style["add"].has("Glasses"):
		style["add"].append("Glasses")
	return style

static var authored_meshes: Dictionary = {}
# The jacket skirt is cloth: morph targets let it ride over the driving thigh,
# give way to the trailing one and stream behind at a run.
const HEM_TOP := 0.14
const HEM_BOTTOM := -0.06
const HEM_SHAPES := ["kick_l", "kick_r", "trail_l", "trail_r", "tail"]
static var hem_cache: Dictionary = {}
var hem_pieces: Array[MeshInstance3D] = []
static var weapon_parts: Dictionary = {}
# The pieces of a portrait's face that can blink, talk and frown (morph targets).
var face_pieces: Array[MeshInstance3D] = []
var facial_clock := 0.0
# Cloth that lights up for an instant when a round lands (guards only).
var flash_fabrics: Array[StandardMaterial3D] = []
# A guard's vest and cap are a colour of their own, so a crew is not four copies of one kit.
var vest_tint := Color(-1, 0, 0)
var cap_tint := Color(-1, 0, 0)
var plate_tint := Color(-1, 0, 0)
const HIT_FLASH := Color(1.0, 0.80, 0.62)
const BLINK_PERIOD := 4.7
# How far the mouth opens for the loudest syllable.
const SPEECH_OPEN := 0.55

func build(uniform: Color, trousers: Color, equipment := "") -> void:
	var fighting := look == "guard"
	var woman := is_woman(look, persona)
	grip_hands.clear()
	idle_hands.clear()
	var style: Dictionary = persona_style(look, persona)
	if not fighting:
		style["head"] = head_tag(look, persona)
		# A face from one of three peoples keeps a skin that suits it.
		if persona != "" and str(style["head"]) != OWN_FACES.get(look, ""):
			var people := int(str(style["head"]).right(1))
			style["skin"] = SKINS[FACE_SKINS[people][trait_of(persona, "skin", 3)]]
			if (style["skin"] as Color).r < 0.40:
				style["hair"] = HAIRS[trait_of(persona, "hair", 2)]
	if fighting:
		style["face"] = trait_of(persona, "face", FACES)
		style["skin"] = SKINS[FACE_SKINS[style["face"]][trait_of(persona, "skin", 3)]]
		style["hair"] = style.get("hair", AUTHORED_HAIR)
		if (style["skin"] as Color).r < 0.40:
			style["hair"] = HAIRS[trait_of(persona, "hair", 2)]
	if own_colouring:
		style["skin"] = AUTHORED_SKIN
		style["hair"] = AUTHORED_HAIR
	var cloth := make_material(uniform)
	var pants := make_material(trousers)
	SurfaceKit.cloth(cloth)
	SurfaceKit.cloth(pants)
	if fighting and role in CAMOUFLAGED:
		SurfaceKit.camouflage(cloth)
		SurfaceKit.camouflage(pants)
	# A thin edge light separates figures from dark rooms; cloth only, since
	# on the small facial forms it reads as rings around the eyes.
	for fabric in [cloth, pants]:
		fabric.rim_enabled = true
		fabric.rim = 0.45
		fabric.rim_tint = 0.5
		if look == "guard":
			Kinds.light_up(fabric)
			fabric.emission = Color.BLACK
			flash_fabrics.append(fabric)
	var leather := make_material(Color(0.055, 0.065, 0.07))
	var trim := make_material(Color(0.28, 0.32, 0.34))
	leather.roughness = 0.48
	trim.metallic = 0.30
	trim.roughness = 0.55
	hips = joint(self, Vector3(0, 0.89, 0))
	torso = joint(hips, Vector3.ZERO)
	head = joint(torso, Vector3(0, HEAD_HEIGHT, 0))
	head.name = "Head"
	for side in [-1.0, 1.0]:
		var thigh := joint(hips, Vector3(side * (HIP_HALF_WOMAN if woman else HIP_HALF), 0, 0))
		thighs.append(thigh)
		var knee := joint(thigh, Vector3(0, -UPPER_LEG, 0))
		knees.append(knee)
		ankles.append(joint(knee, Vector3(0, -LOWER_LEG, 0)))
		var mirror := Vector3(side, 1, 1)
		var shoulder := joint(torso, (SHOULDER_WOMAN if woman else SHOULDER) * mirror)
		shoulders.append(shoulder)
		elbows.append(joint(shoulder, ELBOW * mirror))
	if fighting:
		dress_fighter(style, cloth, pants)
	elif casual:
		dress_casual(style, cloth, pants)
	else:
		dress(style, cloth, pants)
	# Stylized presentation-only prop, attached to the hand rig.
	held_prop = joint(elbows[1], Vector3(0, -0.33, -0.035))
	if armed:
		build_pistol(held_prop)
	held_prop.hide()
	if baton:
		build_baton(elbows[1])
	outfit = joint(torso, Vector3.ZERO)
	outfit.name = "FieldOutfit"
	match equipment:
		"light_armor":
			# Moulded plates that follow the chest, not slabs standing off it.
			var plate := make_material(Color(0.095, 0.115, 0.125))
			plate.roughness = 0.62
			plate.metallic = 0.12
			slab(outfit, Vector3(0, 0.41, -0.172), Vector3(0.26, 0.29, 0.070), plate, 0.034)
			slab(outfit, Vector3(0, 0.39, 0.115), Vector3(0.27, 0.31, 0.070), plate, 0.034)
			for side in [-1.0, 1.0]:
				cuboid(outfit, Vector3(side * 0.13, 0.578, -0.025), Vector3(0.065, 0.040, 0.25), trim)
		"utility_rig":
			for side in [-1.0, 1.0]:
				cuboid(outfit, Vector3(side * 0.17, 0.19, 0.05), Vector3(0.14, 0.15, 0.15), leather)
			cuboid(outfit, Vector3(0, 0.28, 0.17), Vector3(0.27, 0.27, 0.16), leather)
		"quiet_kit":
			for side in [-1.0, 1.0]:
				cuboid(outfit, Vector3(side * 0.175, 0.24, 0.0), Vector3(0.075, 0.14, 0.19), trim)
			cuboid(outfit, Vector3(0, 0.46, 0.125), Vector3(0.18, 0.10, 0.07), leather)

# Rank shows on the uniform, so a crew can be read at a glance: veterans wear a
# chest rig and brass shoulder boards, a sergeant a second bar and a red cap band.
func add_rank(held: String) -> void:
	if held != "veteran" and held != "sergeant":
		return
	var kit := joint(torso, Vector3.ZERO)
	kit.name = "RankKit"
	var brass := make_material(Color(0.78, 0.60, 0.22))
	brass.metallic = 0.55
	brass.roughness = 0.4
	# Stripes that lie on the shoulder straps, all the brass in one draw.
	var meshes := load_authored_meshes()
	var stripes: Array = []
	for part: String in (["RankBar1", "RankBar2"] if held == "sergeant" else ["RankBar1"]):
		var cut: Mesh = meshes[part]
		stripes.append([cut, Transform3D.IDENTITY])
	var boards := MeshInstance3D.new()
	boards.mesh = MeshData.from_arrays(MeshData.merged(stripes))
	boards.material_override = brass
	kit.add_child(boards)
	if held == "sergeant" and not bareheaded:
		var band := make_material(Color(0.62, 0.10, 0.09))
		var around := MeshInstance3D.new()
		around.name = "RankBand"
		if role == "patrol":
			around.mesh = meshes["CapBand"]
		else:
			var ring := CylinderMesh.new()
			ring.top_radius = 0.110
			ring.bottom_radius = 0.112
			ring.height = 0.022
			ring.radial_segments = 20
			ring.cap_top = false
			ring.cap_bottom = false
			around.mesh = ring
			around.position = Vector3(0, 0.104, -0.006)
		around.material_override = band
		head.add_child(around)

# Pieces of a fighter's kit and the joint each hangs from; a trailing "*" means one per side.
const KIT_HEAD := ["Helmet", "HelmetGear", "ChinStrap", "GoggleLens", "Goggles", "GoggleStrap", "GhillieHood", "Visor"]
const KIT_LIMBS := {"TacArm": "shoulder", "Pauldron": "shoulder", "TacSleeve": "elbow", "Glove": "elbow",
	"GloveCuff": "elbow", "Cargo": "thigh", "CargoPocket": "thigh", "CargoFlap": "thigh", "JuggLeg": "thigh",
	"Greave": "knee", "KneeCap": "knee", "KneeStrap": "knee", "JuggShin": "knee", "JumpBoot": "ankle",
	"JumpSole": "ankle", "Lace0": "ankle", "Lace1": "ankle", "Lace2": "ankle"}

# What this guard puts on, by what he is.
func kit_list(style: Dictionary) -> Array:
	var face: int = style["face"]
	var kit: Array = ["TacChest", "TacPelvis", "TacCollar", "Head%d" % face, "Sclera%d" % face, "Iris%d" % face,
		"Carrier", "CarrierWebbing", "TacRadio", "BattleBelt", "DropHolsterR"]
	for stem in ["TacArm", "TacSleeve", "Glove", "GloveCuff", "Cargo", "CargoPocket", "CargoFlap", "Greave",
		"KneeCap", "KneeStrap", "JumpBoot", "JumpSole", "Lace0", "Lace1", "Lace2"]:
		kit.append(stem + "*")
	if role != "patrol" and role != "police" or rank in ["veteran", "sergeant"]:
		kit.append_array(["MagPouches", "BeltPouches"])
	if not role in HELMETED:
		kit.append("TacHair%d" % face)
		if role == "patrol" and not bareheaded:
			kit.append_array(["TacCap", "TacBrim", "TacCapBadge"])
		return kit
	kit.append_array(["Helmet", "HelmetGear", "ChinStrap"])
	# Balaclavas and goggles hide most of what would tell two of them apart, so not all of them wear both.
	if role == "juggernaut":
		kit.append_array(["Balaclava%d" % face, "Visor", "JuggChest", "JuggCollar", "JuggApron", "Pauldron*", "JuggLeg*", "JuggShin*"])
		return kit
	if role == "swat" or trait_of(persona, "mask", 3) == 0:
		kit.append("Balaclava%d" % face)
	if trait_of(persona, "goggles", 2) == 0:
		kit.append_array(["GoggleLens", "Goggles", "GoggleStrap"])
	match role:
		"soldier":
			kit.append("AssaultPack")
		"gunner":
			kit.append("AmmoBelt")
		"sniper":
			kit.append_array(["GhillieHood", "GhillieCape"])
		"rocketeer":
			kit.append("RocketRack")
	return kit

func dress_fighter(style: Dictionary, cloth: StandardMaterial3D, pants: StandardMaterial3D) -> void:
	var tints := {"jacket": cloth, "trousers": pants}
	for surface in ["skin", "hair"]:
		tints[surface] = make_material(style[surface])
	(tints["skin"] as StandardMaterial3D).roughness = 0.62
	var webbing := Color(0.085, 0.09, 0.075)
	match role:
		"patrol":
			webbing = vest_tint if vest_tint.r >= 0.0 else webbing
		"police":
			webbing = Color(0.04, 0.05, 0.09)
		"swat":
			webbing = Color(0.032, 0.034, 0.040)
		"juggernaut":
			webbing = Color(0.080, 0.095, 0.075)
		_:
			webbing = Color(0.170, 0.150, 0.095)
	var armour := make_material(webbing)
	armour.roughness = 0.72
	tints["armor"] = armour
	tints["pouch"] = make_material(webbing.lightened(0.07))
	var shell := make_material(Color(0.035, 0.037, 0.044) if role == "swat" else Color(0.115, 0.135, 0.085))
	shell.roughness = 0.6
	tints["helmet"] = shell
	# Face shields and goggles are glass: the eyes show through.
	var glass := make_material(Color(0.16, 0.26, 0.30, 0.55))
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.6
	glass.roughness = 0.06
	tints["lens"] = glass
	# Dark, but not so black that the face under it is lost.
	tints["mask"] = make_material(Color(0.115, 0.12, 0.135) if role == "swat" else Color(0.17, 0.18, 0.125))
	# Patrol and police work bare-handed.
	if not role in HELMETED:
		tints["glove"] = tints["skin"]
	if cap_tint.r >= 0.0:
		tints["cap"] = make_material(cap_tint)
	if role == "police":
		tints["cap"] = make_material(Color(0.035, 0.05, 0.12))
	var scrim := make_material(Color(0.24, 0.22, 0.12))
	scrim.cull_mode = BaseMaterial3D.CULL_DISABLED
	tints["ghillie"] = scrim
	if plate_tint.r >= 0.0:
		tints["metal"] = make_material(plate_tint)
	var wanted := kit_list(style)
	for i in range(2):
		var hosts := {"shoulder": shoulders[i], "elbow": elbows[i], "thigh": thighs[i], "knee": knees[i], "ankle": ankles[i]}
		for entry: String in wanted:
			if not entry.ends_with("*"):
				continue
			var stem := entry.trim_suffix("*")
			if role in HELMETED or not stem.begins_with("GloveCuff"):
				attach_part(stem + ("L" if i == 0 else "R"), hosts[KIT_LIMBS[stem]], tints)
	for part: String in wanted:
		if part.ends_with("*"):
			continue
		if part == "DropHolsterR":
			attach_part(part, thighs[1], tints)
		elif part.begins_with("Head") or part.begins_with("Sclera") or part.begins_with("Iris") or part.begins_with("TacHair") or part.begins_with("Balaclava") or part.begins_with("TacCap") or part == "TacBrim" or part in KIT_HEAD:
			attach_part(part, head, tints)
		else:
			attach_part(part, torso, tints)
	merge_all()

# Once his uniform is on somebody else: a vest, shorts and socks. Each piece of
# the issued kit is either the man under it, recoloured, or it is gone.
const UNDRESSED := {"TacChest": "vest", "TacPelvis": "shorts", "Cargo": "shorts", "TacArm": "skin",
	"TacSleeve": "skin", "Glove": "skin", "Greave": "skin", "JumpBoot": "sock", "JumpSole": "sock"}
const STILL_HIS := ["Head", "Sclera", "Iris", "TacHair", "Beard", "Moustache", "Goatee"]
const NOT_BODY := ["CargoFlap", "CargoPocket", "GloveCuff"]
var stripped := false

static func pieces_of(mesh: Node) -> Array:
	if not str(mesh.name).begins_with("Authored"):
		return []
	return mesh.get_meta("parts", [str(mesh.name).trim_prefix("Authored")])

func strip_uniform() -> void:
	if stripped:
		return
	stripped = true
	release_skin()
	# A ragdoll carries the limbs off with it, and bakes under its own root.
	var roots: Array[Node3D] = [self]
	if ragdoll != null and is_instance_valid(ragdoll):
		roots.append(ragdoll)
	var baked: Array[Node3D] = []
	var meshes: Array = []
	var words: Array = []
	for root in roots:
		if CorpseBake.unbake(root):
			baked.append(root)
		unmerge(root)
		meshes.append_array(root.find_children("*", "MeshInstance3D", true, false))
		words.append_array(root.find_children("*", "Label3D", true, false))
	var paint := {"vest": make_material(Color(0.66, 0.65, 0.60)), "shorts": make_material(Color(0.19, 0.23, 0.33)),
		"sock": make_material(Color(0.13, 0.12, 0.12))}
	for mesh: MeshInstance3D in meshes:
		for part: String in pieces_of(mesh):
			if part.begins_with("Head"):
				paint["skin"] = mesh.material_override
	for mesh: MeshInstance3D in meshes:
		var wear := ""
		var keep := false
		for part: String in pieces_of(mesh):
			keep = keep or STILL_HIS.any(func(stem: String) -> bool: return part.begins_with(stem))
			if NOT_BODY.any(func(stem: String) -> bool: return part.begins_with(stem)):
				continue
			for stem: String in UNDRESSED:
				if part.begins_with(stem):
					wear = UNDRESSED[stem]
		if keep:
			continue
		if wear == "" or paint.get(wear) == null:
			mesh.visible = false
		else:
			mesh.material_override = paint[wear]
	for word: Label3D in words:
		word.visible = false
	for root in baked:
		CorpseBake.bake(root)

# A police officer is read by the lettering and a flat peaked cap with a white band.
func add_police() -> void:
	var cap := make_material(Color(0.035, 0.05, 0.12))
	var band := make_material(Color(0.82, 0.84, 0.86))
	var silver := make_material(Color(0.75, 0.77, 0.80))
	silver.metallic = 0.8
	silver.roughness = 0.3
	var crown := CylinderMesh.new()
	crown.top_radius = 0.136
	crown.bottom_radius = 0.108
	crown.height = 0.048
	crown.radial_segments = 20
	var top := MeshInstance3D.new()
	top.mesh = crown
	top.material_override = cap
	top.position = Vector3(0, 0.140, -0.008)
	head.add_child(top)
	var ring := CylinderMesh.new()
	ring.top_radius = 0.109
	ring.bottom_radius = 0.105
	ring.height = 0.030
	ring.radial_segments = 20
	var trim := MeshInstance3D.new()
	trim.mesh = ring
	trim.material_override = band
	trim.position = Vector3(0, 0.103, -0.008)
	head.add_child(trim)
	var peak := make_material(Color(0.02, 0.022, 0.03))
	slab(head, Vector3(0, 0.087, -0.118), Vector3(0.140, 0.014, 0.060), peak, 0.006)
	cuboid(head, Vector3(0, 0.118, -0.122), Vector3(0.032, 0.036, 0.010), silver)
	cuboid(torso, Vector3(-0.075, 0.44, -0.214), Vector3(0.045, 0.058, 0.010), silver)
	back_lettering("POLICE", 0.150, 0.37)

# The unit's name across the plates, front and back.
func back_lettering(unit: String, back: float, height: float) -> void:
	for face in [[back, 0.0, 0.0030], [-0.224, PI, 0.0015]]:
		var word := Label3D.new()
		word.text = unit
		word.font_size = 40
		word.outline_size = 0
		word.pixel_size = face[2]
		word.modulate = Color(0.91, 0.93, 0.96)
		word.position = Vector3(0, height, face[0])
		word.rotation.y = face[1]
		torso.add_child(word)

func add_swat() -> void:
	back_lettering("SWAT", 0.150, 0.38)

func add_soldier() -> void:
	# A long barrel and a shoulder stock make a rifle of the issued automatic.
	if is_instance_valid(pistol_node) and not long_arm():
		var steel := gun_steel()
		# The prop's own frame: -Z forward, +Y up.
		cuboid(pistol_node, Vector3(0, 0.028, -0.27), Vector3(0.024, 0.024, 0.37), steel)
		cuboid(pistol_node, Vector3(0, 0.012, 0.17), Vector3(0.034, 0.055, 0.17), steel)
		cuboid(pistol_node, Vector3(0, -0.004, 0.26), Vector3(0.040, 0.095, 0.035), steel)

func gun_steel() -> StandardMaterial3D:
	var steel := make_material(Color(0.07, 0.075, 0.08))
	steel.metallic = 0.6
	steel.roughness = 0.4
	return steel

# Hangs the authored meshes of this look on the joints.
func dress(style: Dictionary, cloth: StandardMaterial3D, pants: StandardMaterial3D) -> void:
	var tints := {"jacket": cloth, "trousers": pants}
	tints["skin"] = make_material(style.get("skin", AUTHORED_SKIN))
	(tints["skin"] as StandardMaterial3D).roughness = 0.62
	tints["hair"] = make_material(style.get("hair", AUTHORED_HAIR))
	# Lapels and seams are the coat's own cloth, a shade apart so they still read.
	var facing := cloth.duplicate() as StandardMaterial3D
	var tone := cloth.albedo_color
	facing.albedo_color = tone.lightened(0.07) if tone.get_luminance() < 0.15 else tone.darkened(0.16)
	tints["lapel"] = facing
	if style.has("shirt"):
		tints["shirt"] = make_material(style["shirt"])
	if style.get("plain_cuffs", false):
		tints["shirt"] = cloth
	if vest_tint.r >= 0.0:
		tints["vest"] = make_material(vest_tint)
	if cap_tint.r >= 0.0:
		tints["cap"] = make_material(cap_tint)
	if plate_tint.r >= 0.0:
		tints["metal"] = make_material(plate_tint)
	for part in SUIT_PARTS:
		if not part in style["drop"]:
			attach_part(fitted(part), torso, tints, part)
	# The head with its own eyes and hair, and whatever whiskers this one wears.
	var on_head: Array = ["Head", "Sclera", "Iris", "Hair"]
	if "Beard" in style["add"]:
		on_head.append("Beard")
	if style.get("moustache", false):
		on_head.append("Moustache")
	if style.get("goatee", false):
		on_head.append("Goatee")
	for part: String in on_head:
		attach_part(part + str(style["head"]), head, tints, part)
	# Her cut sits a hair's breadth too close at the brow, where skin shows through it.
	var cut := head.get_node_or_null("AuthoredHair") as Node3D
	if cut != null and str(style["head"]).begins_with("F"):
		cut.scale *= HAIR_EASE
	for part in style["add"]:
		if part != "Beard":
			attach_part(part, head if part in ["Bun", "Glasses"] else torso, tints)
	for i in range(2):
		var tag := "L" if i == 0 else "R"
		var joints := {"UpperArm": shoulders[i], "Forearm": elbows[i], "Cuff": elbows[i], "Hand": elbows[i],
			"Thigh": thighs[i], "Shin": knees[i], "Shoe": ankles[i], "Sole": ankles[i]}
		for part in LIMB_PARTS + style["limb_add"]:
			if part == "Hand":
				attach_hand(tag, joints[part], tints)
			elif not part in style["drop"]:
				attach_part(fitted(part, tag), joints[part], tints, part + tag)
	show_hands()
	merge_all()

# Street clothes on the suit's own limbs: a fitted tee tucked into jeans, bare
# forearms, and the boots he kept.
const CASUAL_TORSO := ["Tee", "TeeNeck", "Belt", "Buckle", "Jeans", "JeansFly", "JeansPocketL", "JeansPocketR",
	"JeansPatchL", "JeansPatchR"]
func dress_casual(style: Dictionary, cloth: StandardMaterial3D, pants: StandardMaterial3D) -> void:
	var tints := {"jacket": cloth, "trousers": pants}
	tints["skin"] = make_material(style.get("skin", AUTHORED_SKIN))
	(tints["skin"] as StandardMaterial3D).roughness = 0.62
	tints["hair"] = make_material(style.get("hair", AUTHORED_HAIR))
	tints["leather"] = make_material(BOOT_LEATHER)
	tints["sole"] = make_material(Color(0.045, 0.036, 0.030))
	var bare := tints.duplicate()
	bare["jacket"] = tints["skin"]
	for part: String in CASUAL_TORSO:
		attach_part(part, torso, tints)
	for part in ["Head", "Sclera", "Iris", "Hair"]:
		attach_part(part + str(style["head"]), head, tints, part)
	for i in range(2):
		var tag := "L" if i == 0 else "R"
		attach_part("UpperArm" + tag, shoulders[i], bare)
		attach_part("TeeSleeve" + tag, shoulders[i], tints)
		attach_part("Forearm" + tag, elbows[i], bare)
		attach_hand(tag, elbows[i], tints)
		attach_part("Thigh" + tag, thighs[i], tints)
		attach_part("Shin" + tag, knees[i], tints)
		attach_part("JumpBoot" + tag, ankles[i], tints, "Shoe" + tag)
		attach_part("JumpSole" + tag, ankles[i], tints, "Sole" + tag)
		# A touch wider than a soldier's blouse needs, so the jeans stay inside.
		for worn: String in ["AuthoredShoe", "AuthoredSole"]:
			(ankles[i].get_node(worn + tag) as MeshInstance3D).scale = Vector3(1.09, 1.0, 1.05)
	show_hands()
	merge_all()

# One mesh for every guard's baton: it was seven draws a man, a third of all
# that the figures on a level cost.
static var baton_mesh: ArrayMesh
static var baton_finish: StandardMaterial3D

func build_baton(elbow: Node3D) -> void:
	var stick := joint(elbow, Vector3(0, -0.33, -0.035))
	stick.name = "Baton"
	if baton_mesh == null:
		var steel := Color(0.36, 0.38, 0.43)
		var grip := Color(0.09, 0.09, 0.10)
		# A telescopic baton, from the hand down: pommel, taped grip, two tubes and a knob.
		var parts: Array = [
			rod(0.095, 0.022, 0.02, grip), rod(0.008, 0.030, 0.02, steel), rod(-0.030, 0.012, 0.12, grip),
			rod(-0.095, 0.022, 0.012, steel), rod(-0.205, 0.017, 0.21, steel), rod(-0.355, 0.013, 0.10, steel),
			rod(-0.418, 0.021, 0.028, steel),
		]
		baton_mesh = MeshData.from_arrays(MeshData.merged(parts))
		baton_finish = Kinds.standard()
		baton_finish.metallic = 0.45
		baton_finish.roughness = 0.36
		Kinds.paint(baton_finish, true)
	var mesh := MeshInstance3D.new()
	mesh.mesh = baton_mesh
	mesh.material_override = baton_finish
	stick.add_child(mesh)

# One length of it, ready to be merged with the rest.
static func rod(at: float, radius: float, length: float, color: Color) -> Array:
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = length
	tube.radial_segments = 8
	tube.rings = 1
	return [tube, Transform3D(Basis.IDENTITY, Vector3(0, at, -0.02)), color]

# Somebody who never holds anything has only idle hands.
func attach_hand(tag: String, elbow: Node3D, tints: Dictionary) -> void:
	if not armed and not baton:
		attach_part(fitted("OpenHand", tag), elbow, tints, "Hand" + tag)
		return
	attach_part(fitted("Hand", tag), elbow, tints, "Hand" + tag)
	attach_part(fitted("OpenHand", tag), elbow, tints, "OpenHand" + tag)
	grip_hands.append(elbow.get_node("AuthoredHand" + tag))
	# Closed round a grip the hand reads small: grown about the palm, so it stays put.
	grip_hands[-1].scale = Vector3.ONE * GRIP_HAND_SCALE
	grip_hands[-1].position = Vector3(0, -PALM_REACH, 0) * (1.0 - GRIP_HAND_SCALE)
	idle_hands.append(elbow.get_node("AuthoredOpenHand" + tag))

var baton_blend := 0.0

# Held up in front while there is trouble; a swing goes up over the shoulder and
# comes down as baton_swing reaches 1.
func baton_pose(blend: float) -> void:
	baton_blend = lerpf(baton_blend, 1.0 if baton and baton_out else 0.0, blend)
	if baton_blend <= 0.01 or shoulders.size() < 2:
		return
	var lift := 0.55
	var bend := 1.45
	if baton_swing > 0.0:
		var up := clampf(baton_swing / 0.7, 0.0, 1.0)
		var down := clampf((baton_swing - 0.7) / 0.3, 0.0, 1.0)
		lift = lerpf(lerpf(0.55, 2.7, up), 1.0, down)
		bend = lerpf(lerpf(1.45, 1.0, up), 0.35, down)
	shoulders[1].rotation.x = lerpf(shoulders[1].rotation.x, lift, baton_blend)
	elbows[1].rotation.x = lerpf(elbows[1].rotation.x, bend, baton_blend)

# A hand closes only when there is something in it. The left one also goes to
# the gun to steady it, reload it or clear it.
func show_hands() -> void:
	if grip_hands.size() < 2:
		return
	var both := hauling or strangling or choking or act_kind == "lunge" or act_kind == "kick" or reload_pose > 0.15 or clear_clock >= 0.0
	var closed: Array[bool] = [both or aim_blend > 0.15 or torch_blend > 0.15,
		both or baton_out or (held_prop != null and held_prop.visible)]
	for i in 2:
		grip_hands[i].visible = closed[i]
		idle_hands[i].visible = not closed[i]

# Which head a figure wears: the three with a face of their own, or one of the crowd's.
static func head_tag(kind: String, who: String) -> String:
	if OWN_FACES.has(kind) and (kind != "handler" or who == ""):
		return OWN_FACES[kind]
	if is_woman(kind, who):
		return "F%d" % (0 if who == "" else trait_of(who, "face", 3))
	return "C%d" % (0 if who == "" else trait_of(who, "face", FACES))

# A woman's own cut of a piece where there is one (an F before the side).
func fitted(part: String, side := "") -> String:
	var hers := part + "F" + side
	return hers if is_woman(look, persona) and load_authored_meshes().has(hers) else part + side

func merge_all() -> void:
	cover_face()
	if merge_parts:
		for host in joint_hosts():
			merge_authored(host)

# Set by the scenery's people (guards, civilians), who are drawn by the dozen: the
# figure keeps its joints, only its pieces are merged. Portraits keep named pieces.
var merge_parts := false

const FigureSkin = preload("res://scripts/figure_skin.gd")
var figure_skin: Skeleton3D
var skin_tried := false

# Built on the first tick, when the figure is fully dressed.
func _physics_process(_delta: float) -> void:
	if skin_tried or not merge_parts or collapsing or stripped:
		return
	skin_still_parts()

# smooth: follow every drawn frame, for the one figure the camera never leaves.
func skin_still_parts(smooth := false) -> void:
	skin_tried = true
	var hosts := joint_hosts()
	hosts.append(hips)
	var skipped: Array = []
	skipped.append_array(hem_pieces)
	skipped.append_array(face_pieces)
	skipped.append_array(grip_hands)
	skipped.append_array(idle_hands)
	figure_skin = FigureSkin.attach(self, hosts, skipped, smooth)

func release_skin() -> void:
	skin_tried = true
	if is_instance_valid(figure_skin):
		figure_skin.release()
	figure_skin = null

# The player's own figure keeps the pieces that move by themselves (his jacket's
# hem, his face); of the rest, those with one finish are one draw. He is always on
# screen and close, so unlike the crowd he keeps his cloth's weave. He is drawn
# twice over, for his edge light, so every piece saved counts double.
func merge_still_parts() -> void:
	for host in joint_hosts():
		merge_authored(host, false)

func joint_hosts() -> Array[Node3D]:
	var hosts: Array[Node3D] = [torso, head]
	hosts.append_array(shoulders)
	hosts.append_array(elbows)
	hosts.append_array(thighs)
	hosts.append_array(knees)
	hosts.append_array(ankles)
	return hosts

# What a surface is like, colour aside. Pieces that match are one draw that looks
# the same, with each one's colour painted on its vertices.
const FINISH := ["albedo_texture", "normal_enabled", "normal_texture", "normal_scale", "roughness", "metallic",
	"metallic_specular", "rim_enabled", "rim", "rim_tint", "emission_enabled", "emission", "transparency",
	"shading_mode", "cull_mode", "uv1_scale", "uv1_triplanar"]
# Per figure: a guard's cloth flashes when he is hit, and only his.
var finishes := {}

static func finish_of(material: Material) -> Variant:
	var plain := material as StandardMaterial3D
	if plain == null or plain.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or Kinds.painted(plain):
		return material
	return FINISH.map(func(property: String) -> Variant: return plain.get(property))

func painted_finish(source: StandardMaterial3D, finish: Variant) -> StandardMaterial3D:
	if not finishes.has(finish):
		var painted := source.duplicate() as StandardMaterial3D
		painted.albedo_color = Color.WHITE
		Kinds.paint(painted, true)
		finishes[finish] = painted
		if source in flash_fabrics:
			flash_fabrics.append(painted)
	return finishes[finish]

# True when the rig wears the piece, merged into a group or standing alone.
static func has_part(root: Node, part: String) -> bool:
	if root.find_child("Authored" + part, true, false) != null:
		return true
	for node in root.find_children("AuthoredMerged*", "MeshInstance3D", true, false):
		if part in node.get_meta("parts", []):
			return true
	return false

# On light graphics the cloth weave and the different finishes are dropped and
# each piece's colour is painted on its vertices, so everything on one joint is
# one draw. Camouflage keeps its own pattern.
static var flat_material: StandardMaterial3D

static func flat_finish() -> StandardMaterial3D:
	if flat_material == null:
		flat_material = Kinds.standard()
		Kinds.paint(flat_material, true)
		flat_material.roughness = 0.75
	return flat_material

static func flattens(material: Material) -> bool:
	var plain := material as StandardMaterial3D
	if plain == null or plain == flat_material or plain.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or Kinds.glows(plain) 			or plain.metallic > 0.3 or plain.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return false
	return not (SurfaceKit.cache.has("camouflage") and plain.albedo_texture == SurfaceKit.cache["camouflage"][0])

# The colour a piece looks from a few steps off, weave included.
static func paint_of(mesh: MeshInstance3D) -> Color:
	var material := mesh.get_active_material(0) as StandardMaterial3D
	var tint := material.albedo_color
	if material.albedo_texture != null:
		tint = Color(tint.r * 0.92, tint.g * 0.92, tint.b * 0.92)
	return tint

static func unmerge(root: Node3D) -> void:
	for merged: MeshInstance3D in root.find_children("AuthoredMerged*", "MeshInstance3D", true, false):
		var host := merged.get_parent()
		for piece: Array in merged.get_meta("pieces_of", []):
			var mesh := MeshInstance3D.new()
			mesh.name = piece[0]
			mesh.mesh = piece[1]
			mesh.transform = piece[2]
			mesh.material_override = piece[3]
			mesh.cast_shadow = piece[4]
			mesh.visibility_range_end = piece[5]
			host.add_child(mesh)
		host.remove_child(merged)
		merged.queue_free()

# A figure is some forty authored pieces; the ones that ride the same joint, have
# the same finish and fade at the same range are one draw call. Only the draw
# changes: the joints still move them.
func merge_authored(host: Node3D, may_flatten := true) -> void:
	var groups := {}
	for child in host.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null or not str(mesh.name).begins_with("Authored") or str(mesh.name).begins_with("AuthoredMerged") or mesh.mesh == null or mesh.get_active_material(0) == null:
			continue
		if mesh.mesh.get_surface_count() != 1 or mesh in hem_pieces or mesh in face_pieces or mesh in grip_hands or mesh in idle_hands:
			continue
		var look_of: Material = mesh.get_active_material(0)
		var key := [finish_of(look_of), mesh.cast_shadow, mesh.visibility_range_end]
		if GameSettings.light_graphics:
			# Small details ride along with their joint: fewer draws beats
			# hiding them a few metres sooner.
			key = [flat_finish() if may_flatten and flattens(look_of) else finish_of(look_of), 0, 0.0]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mesh)
	for key in groups:
		var members: Array = groups[key]
		if members.size() < 2:
			continue
		var flat: bool = key[0] is Material and key[0] == flat_material
		var first: Material = members[0].get_active_material(0)
		# Several colours of one finish: each is painted onto its own piece.
		var tinted: bool = not flat and members.any(func(m: MeshInstance3D) -> bool: return m.get_active_material(0) != first)
		var signature := "tinted:" if tinted else ""
		for mesh: MeshInstance3D in members:
			var paint := Color.BLACK
			if flat:
				paint = paint_of(mesh)
			elif tinted:
				var own := mesh.get_active_material(0) as StandardMaterial3D
				paint = own.albedo_color
				signature += "%d:" % int(Kinds.tinted(own))
			signature += "%d@%s%s;" % [mesh.mesh.get_instance_id(), mesh.transform, paint]
		if not merged_cache.has(signature):
			var parts: Array = members.map(func(mesh: MeshInstance3D) -> Array:
				if flat:
					return [mesh.mesh, mesh.transform, paint_of(mesh)]
				if tinted:
					var own := mesh.get_active_material(0) as StandardMaterial3D
					return [mesh.mesh, mesh.transform, own.albedo_color, Kinds.tinted(own)]
				return [mesh.mesh, mesh.transform])
			merged_cache[signature] = merged_with_lods(parts)
		var merged := MeshInstance3D.new()
		merged.name = "AuthoredMerged%d" % host.get_child_count()
		merged.set_meta("parts", members.map(func(m): return str(m.name).trim_prefix("Authored")))
		# Enough to put the pieces back if the body is ever undressed.
		merged.set_meta("pieces_of", members.map(func(m: MeshInstance3D) -> Array:
			return [m.name, m.mesh, m.transform, m.material_override, m.cast_shadow, m.visibility_range_end]))
		merged.mesh = merged_cache[signature]
		merged.material_override = key[0] if flat else (painted_finish(first, key[0]) if tinted else first)
		merged.cast_shadow = key[1]
		merged.visibility_range_end = key[2]
		if flat or GameSettings.light_graphics:
			var casts: bool = members.any(func(m: MeshInstance3D) -> bool: return m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var always: bool = members.any(func(m: MeshInstance3D) -> bool: return m.visibility_range_end <= 0.0)
			merged.visibility_range_end = 0.0 if always else members.map(func(m: MeshInstance3D) -> float: return m.visibility_range_end).max()
		host.add_child(merged)
		for mesh: MeshInstance3D in members:
			host.remove_child(mesh)
			mesh.free()

# Over whatever head was just put on: the same face, hidden two different ways.
func cover_face() -> void:
	if face_cover == "" or head == null or head.has_node("FaceCover"):
		return
	var skull := head.get_node_or_null("AuthoredHead") as MeshInstance3D
	if skull == null:
		return
	var marker := Node3D.new()
	marker.name = "FaceCover"
	head.add_child(marker)
	if face_cover == "balaclava":
		for child in head.get_children():
			if UNDER_WOOL.any(func(piece: String) -> bool: return str(child.name).begins_with("Authored" + piece)):
				head.remove_child(child)
				face_pieces.erase(child)
				child.free()
		var mask := MeshInstance3D.new()
		mask.name = "AuthoredBalaclava"
		mask.mesh = knitted(skull.mesh, head.get_node_or_null("AuthoredSclera") as MeshInstance3D)
		var wool := make_material(Color(0.028, 0.030, 0.036))
		wool.roughness = 0.95
		mask.material_override = wool
		head.add_child(mask)
		return
	# False pieces over his own face, in the wig's colour when he wears one.
	var pieces := face_cover.split("+", false)
	var own := head.get_node_or_null("AuthoredHair") as MeshInstance3D
	var colour: Material = own.material_override if own != null else make_material(AUTHORED_HAIR)
	if "wig" in pieces:
		colour = make_material(WIG_HAIR)
		if own != null:
			head.remove_child(own)
			face_pieces.erase(own)
			own.free()
	var meshes := load_authored_meshes()
	var tag := head_tag(look, persona)
	var parts := {"wig": "HairC1", "moustache": "Moustache" + tag, "beard": "Beard" + tag, "glasses": "Glasses"}
	for piece: String in pieces:
		var part: String = parts.get(piece, "")
		if not meshes.has(part):
			continue
		var surface: String = (meshes[part] as Mesh).surface_get_material(0).resource_name
		var tints := {surface: colour if surface == "hair" else (meshes[part] as Mesh).surface_get_material(0)}
		attach_part(part, head, tints, "False" + piece)

# The head again, a few millimetres out, with a slot left open for the eyes.
static func knitted(source: Mesh, eyes: MeshInstance3D) -> ArrayMesh:
	var from := source.surface_get_arrays(0)
	var points: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = from[Mesh.ARRAY_NORMAL]
	var order: PackedInt32Array = from[Mesh.ARRAY_INDEX] if from[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
	var slot := eyes.mesh.get_aabb().grow(0.006) if eyes != null else AABB()
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	for first in range(0, order.size(), 3):
		var face: Array = []
		for corner in 3:
			var i := order[first + corner]
			face.append([points[i], normals[i]])
		# The face looks down -z. A triangle over the slot is cut to its edges.
		var middle: Vector3 = (face[0][0] + face[1][0] + face[2][0]) / 3.0
		var keep: Array = [face]
		if eyes != null and middle.z < slot.end.z + 0.02:
			keep = outside(face, slot.position.x, slot.end.x, slot.position.y, slot.end.y + 0.004)
		for shape: Array in keep:
			for k in range(1, shape.size() - 1):
				for corner: Array in [shape[0], shape[k], shape[k + 1]]:
					out.set_normal(corner[1])
					out.add_vertex((corner[0] as Vector3) + (corner[1] as Vector3) * 0.0045)
	return out.commit()

# A polygon of [point, normal] less a rectangle seen from the front, as polygons.
static func outside(face: Array, left: float, right: float, low: float, high: float) -> Array:
	var across := halves(face, 0, left)
	var rest := halves(across[1], 0, right)
	var middle := halves(rest[0], 1, low)
	var above := halves(middle[1], 1, high)
	return [across[0], rest[1], middle[0], above[1]].filter(func(shape: Array) -> bool: return shape.size() > 2)

# The parts of a polygon below and above a value on one axis.
static func halves(shape: Array, axis: int, at: float) -> Array:
	var under: Array = []
	var over: Array = []
	for i in shape.size():
		var a: Array = shape[i]
		var b: Array = shape[(i + 1) % shape.size()]
		var from: float = (a[0] as Vector3)[axis] - at
		var to: float = (b[0] as Vector3)[axis] - at
		(under if from <= 0.0 else over).append(a)
		if from * to < 0.0:
			var share := from / (from - to)
			var cut := [(a[0] as Vector3).lerp(b[0], share), (a[1] as Vector3).lerp(b[1], share).normalized()]
			under.append(cut)
			over.append(cut)
	return [under, over]

func attach_part(part: String, host: Node3D, tints: Dictionary, as_name := "") -> void:
	var meshes := load_authored_meshes()
	if not meshes.has(part):
		push_warning("Missing character part: " + part)
		return
	var mesh := MeshInstance3D.new()
	mesh.name = "Authored" + (part if as_name == "" else as_name)
	mesh.mesh = meshes[part]
	# Deployment colours still come from the rig's caller.
	var surface: String = mesh.mesh.surface_get_material(0).resource_name
	mesh.material_override = tints.get(surface)
	# Only figures that keep named pieces: merged crowds stay rigid.
	if not merge_parts and look != "guard" and not casual and host == torso and mesh.mesh.get_aabb().position.y < HEM_TOP:
		mesh.mesh = cloth_mesh(part, mesh.mesh)
		hem_pieces.append(mesh)
	if part in DETAIL_PARTS or as_name in DETAIL_PARTS:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visibility_range_end = DETAIL_RANGE
	host.add_child(mesh)
	if not merge_parts and (mesh.mesh as ArrayMesh).get_blend_shape_count() > 0 and host == head:
		face_pieces.append(mesh)

# The pistol is authored with Y up and -Z forward; the held prop's own frame
# runs forward along -Y with up along -Z (the forearm's axes while aiming).
func build_pistol(host: Node3D) -> void:
	if weapon_model == "":
		return
	var parts := load_weapon_parts(weapon_model)
	var pistol := Node3D.new()
	pistol.name = "Pistol"
	pistol.rotation.x = -PI / 2.0
	pistol.position = PISTOL_HOLD
	pistol.scale = gun_bulk()
	pistol_node = pistol
	host.add_child(pistol)
	add_weapon_parts(pistol, parts)
	# Accessories: a longer magazine replaces the floor plate, a can goes on the muzzle.
	if fit_extension != "":
		var plate := pistol.get_node_or_null("Baseplate")
		if plate != null:
			plate.free()
		add_weapon_parts(pistol, load_weapon_parts(fit_extension))
	if fit_suppressor:
		var can := Node3D.new()
		can.name = "Suppressor"
		# Authoring axes (y forward, z up) to the exported ones.
		can.position = Vector3(weapon_muzzle.x, weapon_muzzle.z, -weapon_muzzle.y)
		pistol.add_child(can)
		add_weapon_parts(can, load_weapon_parts(SUPPRESSOR_MODEL))

# Army weapons are authored at their real size; handguns are bulked up to read at all.
func long_arm() -> bool:
	return weapon_model.get_file() in LONG_ARM_MODELS

func gun_bulk() -> Vector3:
	return LONG_ARM_BULK if long_arm() else GUN_BULK

# Put a different weapon in the hand: rebuilds the held prop and the grips.
# The gun is shot out of his hand, or taken off him.
func lose_weapon() -> void:
	armed = false
	baton = false
	baton_out = false
	var stick := elbows[1].find_child("Baton", false, false) if elbows.size() > 1 else null
	if stick != null:
		stick.free()
	end_clear()
	end_reload()
	if is_instance_valid(pistol_node):
		pistol_node.free()
		pistol_node = null

func change_weapon(model_path: String, grip: Vector3, blade: float, muzzle: Vector3, extension: String, suppressor: bool) -> void:
	weapon_model = model_path
	support_grip = grip
	blade_extra = blade
	weapon_muzzle = muzzle
	fit_extension = extension
	fit_suppressor = suppressor
	end_clear()
	end_reload()
	if is_instance_valid(pistol_node):
		pistol_node.free()
		pistol_node = null
	if armed and is_instance_valid(held_prop):
		build_pistol(held_prop)

func add_weapon_parts(host: Node3D, parts: Array) -> void:
	for part in parts:
		var mesh := MeshInstance3D.new()
		mesh.name = part["name"]
		mesh.mesh = part["mesh"]
		mesh.transform = part["transform"]
		finish_part(mesh, str(part["name"]))
		# A handgun's fittings are a few centimetres: no shadow, and gone at range.
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visibility_range_end = DETAIL_RANGE
		host.add_child(mesh)

# Slides read as blued steel against a matte polymer frame: a flat grey slab
# looks like a toy. Each model's grip is already leaned back as it was built
# (tools/build_weapons.py), so no part is turned here.
static var steel_finish: StandardMaterial3D

static func finish_part(mesh: MeshInstance3D, part_name: String) -> void:
	if part_name.begins_with("Slide") and not plated(mesh):
		if steel_finish == null:
			steel_finish = Kinds.standard()
			steel_finish.albedo_color = Color(0.3, 0.32, 0.36)
			steel_finish.metallic = 0.4
			steel_finish.metallic_specular = 0.7
			steel_finish.roughness = 0.38
		mesh.material_override = steel_finish

# A plated slide keeps its own shine.
static func plated(mesh: MeshInstance3D) -> bool:
	var own := mesh.mesh.surface_get_material(0) if mesh.mesh != null else null
	return own != null and own.resource_name == "chrome"

static func load_weapon_parts(path: String) -> Array:
	if weapon_parts.has(path):
		return weapon_parts[path]
	var found_parts := []
	weapon_parts[path] = found_parts
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		push_error("Cannot read " + path)
		return found_parts
	var source := document.generate_scene(state)
	for part in source.find_children("*", "", true, false):
		var found: Mesh = null
		if part is MeshInstance3D:
			found = part.mesh
		elif part is ImporterMeshInstance3D:
			found = part.mesh.get_mesh()
		if found != null:
			found_parts.append({"name": str(part.name), "mesh": found, "transform": part.transform})
	source.free()
	return found_parts

# Read at runtime: the editor's scene importer logs a thumbnail error on clean
# headless imports, which the smoke gate rightly treats as a failure.
# The same mesh with simpler versions for when it is far or small on screen. The
# engine picks one per frame, so a figure across the yard costs a fraction of one
# beside the camera (a head alone is 4,200 triangles) and looks the same.
# `source` is a Mesh or, straight from a glTF, an ImporterMesh, which keeps the
# morph targets of a face where the CPU can read them even with nothing drawing.
# `part` names a mesh whose levels may have been worked out at export time.
static func with_lods(source: Resource, part := "") -> ArrayMesh:
	var importer := ImporterMesh.new()
	var imported := source as ImporterMesh
	var known := Baked.detail(part)
	if imported == null:
		var plain := source as Mesh
		for surface in plain.get_surface_count():
			var levels: Dictionary = known[surface][1] if surface < known.size() else {}
			importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, MeshData.of(plain, surface), [], levels, plain.surface_get_material(surface), "part%d" % surface)
	else:
		for index in imported.get_blend_shape_count():
			importer.add_blend_shape(imported.get_blend_shape_name(index))
		if imported.get_blend_shape_count() > 0:
			importer.set_blend_shape_mode(imported.get_blend_shape_mode())
		for surface in imported.get_surface_count():
			var morphs: Array = []
			for index in imported.get_blend_shape_count():
				morphs.append(imported.get_surface_blend_shape_arrays(surface, index))
			var levels: Dictionary = known[surface][1] if surface < known.size() else {}
			importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, imported.get_surface_arrays(surface), morphs, levels, imported.get_surface_material(surface), "part%d" % surface)
	if known.is_empty():
		importer.generate_lods(25.0, 60.0, [])
	elif not Baked.fits(known, importer):
		push_warning("Stale baked detail for " + part)
		return with_lods(source)
	if Baked.recording and not part.is_empty():
		Baked.record(part, importer)
	var made := importer.get_mesh()
	for surface in importer.get_surface_count():
		MeshData.keep(made, surface, importer.get_surface_arrays(surface))
		var levels := {}
		for level in importer.get_surface_lod_count(surface):
			levels[importer.get_surface_lod_size(surface, level)] = importer.get_surface_lod_indices(surface, level)
		made.set_meta("levels%d" % surface, levels)
	return made

# How many far-away versions a merged piece gets.
const MERGED_LEVELS := 4

# A merged piece's far-away versions are put together from those its pieces
# already have: working them out again for every outfit was most of the wait
# the first time a level was loaded.
static func merged_with_lods(parts: Array) -> ArrayMesh:
	parts = parts.filter(func(part: Array) -> bool: return (part[0] as Mesh).get_surface_count() > 0)
	var arrays := MeshData.merged(parts)
	var sizes := {}
	for part in parts:
		for size: float in (part[0] as Mesh).get_meta("levels0", {}):
			sizes[size] = true
	var steps: Array = sizes.keys()
	steps.sort()
	if steps.size() > MERGED_LEVELS:
		var spread := []
		for i in MERGED_LEVELS:
			spread.append(steps[roundi(float(i) * (steps.size() - 1) / (MERGED_LEVELS - 1))])
		steps = spread
	var levels := {}
	for step: float in steps:
		var indices := PackedInt32Array()
		var base := 0
		for part in parts:
			var source := MeshData.of(part[0])
			var count := (source[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			# This piece's coarsest version no rougher than the step, or all of it.
			var own := PackedInt32Array()
			var best := 0.0
			var known: Dictionary = (part[0] as Mesh).get_meta("levels0", {})
			for size: float in known:
				if size <= step and size > best:
					best = size
					own = known[size]
			if own.is_empty():
				own = source[Mesh.ARRAY_INDEX] if source[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(count))
			var at := indices.size()
			indices.resize(at + own.size())
			for i in own.size():
				indices[at + i] = base + own[i]
			base += count
		if indices.size() < (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size():
			levels[step] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], levels)
	MeshData.keep(mesh, 0, arrays)
	mesh.set_meta("levels0", levels)
	return mesh

static var merged_cache: Dictionary = {}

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
		# Faces that move are taken from the parsed file, not the built scene: a
		# headless engine cannot read morph targets back from a mesh it never drew.
		var moving := {}
		for node: GLTFNode in state.nodes:
			if node.mesh >= 0 and (state.meshes[node.mesh] as GLTFMesh).mesh.get_blend_shape_count() > 0:
				moving[node.resource_name] = (state.meshes[node.mesh] as GLTFMesh).mesh
		for part in source.find_children("*", "", true, false):
			var found: Resource = null
			if part is MeshInstance3D or part is ImporterMeshInstance3D:
				found = moving.get(str(part.name), part.mesh)
			if found != null:
				authored_meshes[str(part.name)] = with_lods(found, str(part.name))
		source.free()
	return authored_meshes

# How far one morph target moves a point of the torso, in the torso's own frame
# (front is -z). Nothing above the waist moves.
static func hem_offset(shape: int, at: Vector3) -> Vector3:
	var low := 1.0 - smoothstep(HEM_BOTTOM, HEM_TOP, at.y)
	var left := clampf(0.5 - at.x / 0.14, 0.0, 1.0)
	var front := clampf(0.5 - at.z / 0.14, 0.0, 1.0)
	# A moving leg also needs room beside it: the skirt widens on its side.
	var wide := 0.016 * signf(at.x) * clampf(absf(at.x) / 0.10, 0.0, 1.0)
	match shape:
		0:
			return (Vector3(0.0, 0.035, -0.095) * front + Vector3(wide, 0.0, 0.0)) * low * left
		1:
			return (Vector3(0.0, 0.035, -0.095) * front + Vector3(wide, 0.0, 0.0)) * low * (1.0 - left)
		2:
			return (Vector3(0.0, 0.012, 0.042) * (1.0 - front) + Vector3(wide, 0.0, 0.0)) * low * left
		3:
			return (Vector3(0.0, 0.012, 0.042) * (1.0 - front) + Vector3(wide, 0.0, 0.0)) * low * (1.0 - left)
	return Vector3(0.0, 0.014, 0.022) * low * (1.0 - front)

static func cloth_mesh(part: String, source: ArrayMesh) -> ArrayMesh:
	if hem_cache.has(part):
		return hem_cache[part]
	var cloth := ArrayMesh.new()
	for shape_name in HEM_SHAPES:
		cloth.add_blend_shape(shape_name)
	cloth.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for surface in source.get_surface_count():
		var arrays := MeshData.of(source, surface)
		var shapes: Array[Array] = []
		for index in HEM_SHAPES.size():
			var moved: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
			for v in moved.size():
				moved[v] += hem_offset(index, moved[v])
			var shape := []
			shape.resize(Mesh.ARRAY_MAX)
			shape[Mesh.ARRAY_VERTEX] = moved
			shape[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
			shape[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
			shapes.append(shape)
		cloth.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)
		MeshData.keep(cloth, surface, arrays)
		cloth.surface_set_material(surface, source.surface_get_material(surface))
	hem_cache[part] = cloth
	return cloth

# Drives the skirt from the thighs, measured against the leaning torso.
func sway_hem(gait_weight: float) -> void:
	if hem_pieces.is_empty():
		return
	var weights := [0.0, 0.0, 0.0, 0.0, run_blend * gait_weight * (0.75 + 0.25 * sin(phase * 2.0))]
	for i in range(2):
		var bend := thighs[i].rotation.x - torso.rotation.x
		weights[i] = sin(clampf(bend, 0.0, 1.25))
		weights[2 + i] = sin(clampf(-bend, 0.0, 1.0))
	for piece in hem_pieces:
		if is_instance_valid(piece):
			for index in weights.size():
				piece.set_blend_shape_value(index, weights[index])

# Pose is normalized and written from rest every frame, never accumulated.
# Only the portrait invokes speech acting; ordinary field poses are unaffected.
static func blink_amount(clock: float) -> float:
	var slot := fposmod(clock, BLINK_PERIOD)
	if slot < 2.8 or slot > 2.98:
		return 0.0
	return sin((slot - 2.8) / 0.18 * PI)

func advance_face(delta: float, speech := 0.0, left_brow := 0.0, right_brow := 0.0) -> void:
	facial_clock = fposmod(facial_clock + maxf(delta, 0.0), BLINK_PERIOD)
	var left := clampf(left_brow, -1.0, 1.0)
	var right := clampf(right_brow, -1.0, 1.0)
	# Weights run past what a face would do at rest only for the lids, which must shut.
	var wanted := {"Blink": blink_amount(facial_clock), "Open": clampf(speech, 0.0, 1.0) * SPEECH_OPEN,
		"BrowUpL": maxf(left, 0.0), "BrowDownL": maxf(-left, 0.0),
		"BrowUpR": maxf(right, 0.0), "BrowDownR": maxf(-right, 0.0)}
	for piece in face_pieces:
		for shape: String in wanted:
			var index := piece.find_blend_shape_by_name(shape)
			if index >= 0:
				piece.set_blend_shape_value(index, wanted[shape])

# How hard the gun in this pair of hands comes back.
var shot_force := 1.0

func trigger_shot(force := 1.0) -> void:
	shot_pose = 1.0
	shot_force = force

func trigger_act(kind: String) -> void:
	if ACT_SECONDS.has(kind) and not collapsing:
		act_kind = kind
		act_time = 0.0

# --- A reload -----------------------------------------------------------------
# The gun comes in by the chest and lets the old magazine fall; the free hand
# drops to the belt for a fresh one, seats it and draws the slide back. A
# revolver is fed at its cylinder. Timed by the combat clock, not its own.
const BELT_AT := Vector3(-0.19, 0.07, -0.12)
# Where the free hand is, and when: the moments between are travelled.
const RELOAD_PATH := [[0.0, "hold"], [0.24, "belt"], [0.32, "belt"], [0.50, "under"], [0.60, "seat"],
	[0.71, "slide"], [0.80, "pulled"], [0.86, "slide"], [1.0, "hold"]]
# What is moved while reloading: [node, where it rests]
var reload_parts: Array = []
var spare_magazine: MeshInstance3D

func end_reload() -> void:
	for part in reload_parts:
		if is_instance_valid(part[0]):
			part[0].position = part[1]
			part[0].visible = true
	reload_parts.clear()
	if is_instance_valid(spare_magazine):
		spare_magazine.hide()

func begin_reload_parts() -> void:
	for child in pistol_node.get_children():
		if child is MeshInstance3D and child != spare_magazine:
			reload_parts.append([child, (child as Node3D).position])
	if not is_instance_valid(spare_magazine):
		spare_magazine = MeshInstance3D.new()
		spare_magazine.name = "SpareMagazine"
		if is_revolver():
			# A speed loader: six rounds in a ring.
			var loader := CylinderMesh.new()
			loader.top_radius = 0.012
			loader.bottom_radius = 0.012
			loader.height = 0.03
			spare_magazine.mesh = loader
			spare_magazine.rotation.x = PI / 2.0
		else:
			var box := BoxMesh.new()
			box.size = Vector3(0.015, 0.095, 0.032)
			spare_magazine.mesh = box
			spare_magazine.rotation.x = 0.22
		var steel := Kinds.standard()
		steel.albedo_color = Color(0.45, 0.46, 0.50)
		steel.metallic = 0.5
		steel.roughness = 0.4
		spare_magazine.material_override = steel
		spare_magazine.visibility_range_end = DETAIL_RANGE
		pistol_node.add_child(spare_magazine)

func is_revolver() -> bool:
	return is_instance_valid(pistol_node) and pistol_node.get_node_or_null("Cylinder") != null

# Where a named point of the path is, in torso space.
func reload_point(point: String, chain: Transform3D) -> Vector3:
	if point == "hold":
		return support_hand_target()
	if point == "belt":
		return BELT_AT
	if is_revolver():
		var drum := pistol_node.get_node("Cylinder") as MeshInstance3D
		var middle: Vector3 = (drum.transform * drum.mesh.get_aabb()).get_center()
		return chain * (middle + (Vector3(-0.09, -0.04, 0.05) if point == "under" else Vector3(-0.045, -0.005, 0.03)))
	if point == "under":
		return chain * Vector3(0.0, -0.245, 0.075)
	if point == "seat":
		return chain * Vector3(0.0, -0.165, 0.055)
	var slide := Vector3(-0.02, 0.03, 0.05)
	for part in reload_parts:
		if is_instance_valid(part[0]) and String(part[0].name) in ["Slide", "Handle", "Bolt", "Latch"]:
			var bounds: AABB = Transform3D(part[0].basis, part[1]) * (part[0] as MeshInstance3D).mesh.get_aabb()
			slide = Vector3(bounds.position.x, bounds.get_center().y, bounds.end.z - 0.02)
	return chain * (slide + Vector3(0, 0, SLIDE_TRAVEL if point == "pulled" else 0.0))

func act_reload() -> void:
	var done := reload_visual_progress
	if done <= 0.0 or collapsing or reload_pose < 0.01 or not is_instance_valid(pistol_node) or shoulders.size() < 2:
		end_reload()
		return
	if reload_parts.is_empty():
		begin_reload_parts()
	held_prop.visible = true
	var presented := smoothstep(0.0, 0.14, done) * (1.0 - smoothstep(0.88, 1.0, done)) * reload_pose
	solve_arm(1, CLEAR_AT, Vector3(0.7, -0.7, 0.1), presented)
	cant_gun(presented)
	var chain := shoulders[1].transform * elbows[1].transform * held_prop.transform * pistol_node.transform
	var from: Array = RELOAD_PATH[0]
	var to: Array = RELOAD_PATH[-1]
	for index in range(1, RELOAD_PATH.size()):
		if done <= float(RELOAD_PATH[index][0]):
			from = RELOAD_PATH[index - 1]
			to = RELOAD_PATH[index]
			break
	var along := smoothstep(float(from[0]), float(to[0]), done)
	var start: String = from[1]
	var finish: String = to[1]
	var target := reload_point(start, chain).lerp(reload_point(finish, chain), along)
	var busy := smoothstep(0.0, 0.10, done) * (1.0 - smoothstep(0.90, 1.0, done)) * reload_pose
	solve_arm(0, target, Vector3(-0.6, -0.75, 0.0), busy)
	move_reload_parts(done, chain, target)

# The old magazine drops out, the new one rides up in the hand, the slide moves.
func move_reload_parts(done: float, chain: Transform3D, hand: Vector3) -> void:
	var handled := long_arm() or weapon_model.get_file() in HANDLE_MODELS
	var pulled := smoothstep(0.71, 0.80, done) * (1.0 - smoothstep(0.82, 0.86, done))
	var travelling: Array = HANDLE_PARTS if handled else SLIDE_PARTS
	for part in reload_parts:
		if not is_instance_valid(part[0]):
			continue
		var node := part[0] as Node3D
		var part_name := String(node.name)
		var rest: Vector3 = part[1]
		if not handled and not is_revolver() and part_name.begins_with("Baseplate"):
			var fall := clampf((done - 0.08) / 0.16, 0.0, 1.0)
			node.position = rest + Vector3(0, -0.22 * fall * fall, 0)
			node.visible = fall < 1.0 or done >= 0.60
			if done >= 0.60:
				node.position = rest
		elif part_name != "SlideStop" and travelling.any(func(prefix): return part_name.begins_with(prefix)):
			node.position = rest + Vector3(0, 0, SLIDE_TRAVEL * pulled)
	# Seen whole as it drops out of the grip, then in the fingers from the belt
	# until the new one is home.
	var dropping := not handled and not is_revolver() and done >= 0.08 and done < 0.24
	spare_magazine.visible = dropping or (done >= 0.26 and done < 0.60)
	if dropping:
		var fall := (done - 0.08) / 0.16
		spare_magazine.position = Vector3(0.0, -0.07 - 0.22 * fall * fall, 0.02)
	else:
		spare_magazine.position = chain.affine_inverse() * hand + Vector3(0, 0.075, -0.01)

# --- A stoppage -----------------------------------------------------------
# A slap to the foot of the magazine, then the slide drawn back and let fly.
const CLEAR_AT := Vector3(0.22, 0.45, -0.34)
# Muzzle forward and a touch up and inward, the top rolled toward the free hand.
const CLEAR_AIM := Vector3(-0.28, 0.16, -0.95)
const CLEAR_CANT := 0.75
const SLIDE_TRAVEL := 0.045
# What travels with the hand: a pistol's slide and all that rides on it, or the
# handle of a longer gun.
const SLIDE_PARTS := ["Slide", "Extractor", "FrontSerration", "SightFront", "SightRear", "Dot"]
const HANDLE_PARTS := ["Handle", "Bolt", "Latch"]
var clear_clock := -1.0
var clear_seconds := 1.0
# [node, where it rests]
var clear_parts: Array = []

func trigger_clear(seconds: float) -> void:
	end_clear()
	if collapsing or not is_instance_valid(pistol_node) or shoulders.size() < 2:
		return
	clear_clock = 0.0
	clear_seconds = seconds
	var prefixes: Array = HANDLE_PARTS if long_arm() or weapon_model.get_file() in HANDLE_MODELS else SLIDE_PARTS
	for child in pistol_node.get_children():
		var part_name := String(child.name)
		if child is MeshInstance3D and part_name != "SlideStop" and prefixes.any(func(prefix): return part_name.begins_with(prefix)):
			clear_parts.append([child, (child as Node3D).position])

func end_clear() -> void:
	clear_clock = -1.0
	for part in clear_parts:
		if is_instance_valid(part[0]):
			part[0].position = part[1]
	clear_parts.clear()

# The gun rolled in front of him so the free hand can get at it.
func cant_gun(weight: float) -> void:
	var forward := CLEAR_AIM.normalized()
	var top := Vector3(-sin(CLEAR_CANT), cos(CLEAR_CANT), 0.0)
	top = (top - forward * top.dot(forward)).normalized()
	var wanted := Basis((-forward).cross(-top), -forward, -top)
	var local := (shoulders[1].basis * elbows[1].basis).orthonormalized().inverse() * wanted
	held_prop.basis = Basis(held_prop.basis.get_rotation_quaternion().slerp(local.get_rotation_quaternion(), weight))

# x: how much the arms have left the aim. y: hand from magazine (0) to slide (1).
# z: how far the slide is drawn. w: the slap.
static func clear_curve(done: float) -> Vector4:
	var t := clampf(done, 0.0, 1.0)
	return Vector4(smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.80, 1.0, t)), smoothstep(0.24, 0.42, t),
		smoothstep(0.43, 0.59, t) * (1.0 - smoothstep(0.62, 0.66, t)), sin(clampf((t - 0.10) / 0.14, 0.0, 1.0) * PI))

func clear_jam(delta: float) -> void:
	if clear_clock < 0.0:
		return
	clear_clock += delta
	if clear_clock >= clear_seconds or collapsing or not is_instance_valid(pistol_node):
		end_clear()
		return
	var act := clear_curve(clear_clock / clear_seconds)
	for part in clear_parts:
		part[0].position = part[1] + Vector3(0, 0, SLIDE_TRAVEL * act.z)
	held_prop.visible = true
	# The gun comes in beside the chest, rolled over to show the free hand its slide.
	solve_arm(1, CLEAR_AT, Vector3(0.7, -0.7, 0.1), act.x)
	cant_gun(act.x)
	head.rotation.x -= 0.24 * act.x
	head.rotation.y -= 0.20 * act.x
	var grip := Vector3(0.0, -0.13, 0.04)
	var slide := Vector3(-0.02, 0.03, 0.05)
	for part in clear_parts:
		var mesh := part[0] as MeshInstance3D
		if String(mesh.name) in ["Slide", "Handle", "Bolt", "Latch"]:
			var bounds: AABB = Transform3D(mesh.basis, part[1]) * mesh.mesh.get_aabb()
			slide = Vector3(bounds.position.x, bounds.get_center().y, bounds.end.z - 0.02)
	var hand := grip.lerp(slide, act.y) + Vector3(0, 0.035 * act.w - 0.04 * (1.0 - act.y) * (1.0 - act.w), SLIDE_TRAVEL * act.z)
	var chain := shoulders[1].transform * elbows[1].transform * held_prop.transform * pistol_node.transform
	solve_arm(0, chain * hand, Vector3(-0.6, -0.75, 0.0), act.x)

func trigger_startle() -> void:
	startle = 1.0

# How far into a gesture: x is the reach out (arms forward, body leaning in),
# y the draw back. Both ease in and out, so a gesture never snaps.
static func act_envelope(kind: String, seconds: float) -> Vector2:
	var length: float = ACT_SECONDS.get(kind, 0.0)
	if length <= 0.0 or seconds < 0.0 or seconds >= length:
		return Vector2.ZERO
	var t := seconds / length
	if kind == "lunge":
		return Vector2(smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.35, 0.55, t)), smoothstep(0.3, 0.5, t) * (1.0 - smoothstep(0.7, 1.0, t)))
	return Vector2(smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.62, 1.0, t)), 0.0)

# Brightest right at the hit, gone in a fraction of a second, well before the
# stagger itself settles.
static func hit_flash_level(impact: float) -> float:
	return clampf((impact - 0.65) / 0.35, 0.0, 1.0)

func apply_hit_flash() -> void:
	if flash_fabrics.is_empty():
		return
	var level := hit_flash_level(impact_pose)
	var glow := HIT_FLASH * (0.20 * level)
	for fabric in flash_fabrics:
		fabric.emission = glow

# Where the last round took him, so the body answers from there.
var impact_zone := HitZones.Zone.TORSO
# Which side of him it was, in the rig's own x (-1, 0 or 1).
var impact_side := 0.0

func trigger_impact(local_travel := Vector2.ZERO, zone := HitZones.Zone.TORSO, side := 0.0) -> void:
	if not collapsing:
		impact_zone = zone
		impact_side = side
		impact_pose = 1.0
		impact_direction = local_travel.normalized() if local_travel.length_squared() > 0.0001 else Vector2.ZERO

# Incoming travel in the visual rig's local X/Z plane. No physical impulse.
static func impact_angles(direction: Vector2) -> Vector3:
	if direction.length_squared() < 0.0001:
		return Vector3(0.16, 0.0, 0.12)
	var travel := direction.normalized()
	return Vector3(travel.y * 0.20, travel.x * 0.065, -travel.x * 0.19)

func begin_collapse(local_travel := Vector2.ZERO, pose_seed := 0) -> void:
	if collapsing:
		return
	release_skin()
	collapsing = true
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
	roll_final_pose(pose_seed)
	held_prop.hide()
	if physical_falls and look in ["guard", "agent"] and is_inside_tree() and get_parent() != null and get_parent() is Node3D:
		var shove := global_transform.basis * Vector3(local_travel.x, 0.0, local_travel.y).normalized() * 0.4 if local_travel.length() > 0.01 else Vector3.ZERO
		ragdoll = Ragdoll.drop(self, get_parent(), shove + Vector3(0, 0.25, 0))
		# A guard's own spot follows his body, to be searched; the agent's camera
		# must not jump when his comes to rest.
		if look == "agent" or own_colouring:
			ragdoll.set_meta("keep_host", true)

# A stable, seeded resting pose: twisted torso, head lolled, arms flung out
# unevenly, one knee drawn up. The same guard always lies the same way.
func roll_final_pose(pose_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("collapse:%d" % pose_seed)
	collapse_final.clear()
	collapse_yaw = rng.randf_range(-0.55, 0.55)
	collapse_tilt = rng.randf_range(-0.22, 0.22)
	collapse_drift = Vector3(rng.randf_range(-0.12, 0.12), 0.0, rng.randf_range(-0.12, 0.12))
	collapse_final.append(Vector3(rng.randf_range(-0.12, 0.22), rng.randf_range(-0.45, 0.45), rng.randf_range(-0.16, 0.16)))
	collapse_final.append(Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.7, 0.7), rng.randf_range(-0.35, 0.35)))
	for i in range(2):
		var splay := rng.randf_range(0.04, 0.34) * (1.0 if i == 0 else -1.0)
		var tuck := rng.randf() < 0.5
		# thigh, knee, ankle, shoulder, elbow
		collapse_final.append(Vector3(rng.randf_range(-0.15, 0.75 if tuck else 0.25), rng.randf_range(-0.2, 0.2), splay))
		collapse_final.append(Vector3(-rng.randf_range(0.35, 1.1) if tuck else -rng.randf_range(0.05, 0.4), 0.0, 0.0))
		collapse_final.append(Vector3(rng.randf_range(-0.35, 0.35), 0.0, rng.randf_range(-0.12, 0.12)))
		collapse_final.append(Vector3(rng.randf_range(-0.4, 1.0), 0.0, (1.0 if i == 0 else -1.0) * rng.randf_range(0.15, 0.95)))
		collapse_final.append(Vector3(rng.randf_range(0.1, 1.0), 0.0, 0.0))

static func collapse_ease(progress: float) -> float:
	var p := clampf(progress, 0.0, 1.0)
	return p * p * (3.0 - 2.0 * p)

# Back on his feet: the limbs return to the rig as they were before the fall.
func stand_up() -> void:
	if not collapsing:
		return
	if ragdoll != null and is_instance_valid(ragdoll):
		Ragdoll.restore(ragdoll)
		ragdoll = null
	collapsing = false
	collapse_elapsed = 0.0
	rotation.x = 0.0
	rotation.z = 0.0
	position.y = 0.0
	hips.position = collapse_start_hips
	for i in range(collapse_joints.size()):
		collapse_joints[i].rotation = collapse_rest[i]
	held_prop.show()

# Staged visual-only collapse: bend first, rotate, then settle.
# The owner has already disabled gameplay and collision.
func advance_collapse(delta: float) -> void:
	if ragdoll != null and is_instance_valid(ragdoll):
		collapse_elapsed = COLLAPSE_DURATION
		Ragdoll.advance(ragdoll, delta)
		return
	if not collapsing or collapse_elapsed >= COLLAPSE_DURATION:
		return
	collapse_elapsed = minf(COLLAPSE_DURATION, collapse_elapsed + maxf(delta, 0.0))
	var progress := collapse_elapsed / COLLAPSE_DURATION
	var roll := collapse_ease((progress - 0.12) / 0.88)
	var blend := collapse_ease(progress)
	var fold := sin(progress * PI)
	rotation.z = collapse_side * PI * 0.5 * roll
	rotation.y = collapse_yaw * roll
	rotation.x = collapse_tilt * roll
	position.y = 0.30 * roll
	hips.position = collapse_start_hips.lerp(Vector3(collapse_drift.x, 0.89, collapse_drift.z), blend)
	hips.position.y -= 0.15 * fold
	for i in range(collapse_joints.size()):
		var target: Vector3 = collapse_final[i] if i < collapse_final.size() else Vector3.ZERO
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
					gesture.z = (0.12 if side_index == 0 else -0.12) * fold
				4:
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
		hips.position = Vector3(collapse_drift.x, 0.89, collapse_drift.z)
		for i in range(collapse_joints.size()):
			collapse_joints[i].rotation = collapse_final[i] if i < collapse_final.size() else Vector3.ZERO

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

# A figure far from the camera is a few pixels tall, and one well off to the side
# or behind it is not in the picture: the joints of either are rewritten a quarter
# as often, with the time it missed, which no one can see.
const FAR_POSE := 35.0
# Always posed this close, whichever way the camera faces.
const NEAR_POSE := 6.0
# Cosine of the angle off the view's centre line past which nothing is on screen:
# 80 degrees, well outside the corner of a wide picture.
const OFF_SCREEN := 0.17
const FAR_POSE_EVERY := 4
var far_skipped := 0
var far_delta := 0.0

func in_plain_sight(camera: Camera3D) -> bool:
	var offset := global_position + Vector3(0, 1.0, 0) - camera.global_position
	var away := offset.length_squared()
	if away >= FAR_POSE * FAR_POSE:
		return false
	return away < NEAR_POSE * NEAR_POSE or offset.normalized().dot(-camera.global_transform.basis.z) > OFF_SCREEN

func pose_can_wait(delta: float) -> bool:
	if collapsing or not is_inside_tree():
		return false
	var camera := get_viewport().get_camera_3d()
	if camera == null or in_plain_sight(camera):
		far_skipped = 0
		far_delta = 0.0
		return false
	far_skipped += 1
	far_delta += delta
	return far_skipped < FAR_POSE_EVERY

func animate_pose(delta: float, speed: float, crouched: bool, aiming: bool, reloading := false, travel := Vector2(0.0, -1.0), in_cover := false, world_travel := Vector2.ZERO, reload_progress := 0.0) -> void:
	if merge_parts and pose_can_wait(delta):
		return
	if far_delta > 0.0:
		delta = far_delta
		far_delta = 0.0
		far_skipped = 0
	var blend := 1.0 - exp(-12.0 * delta)
	update_motion_transfer(delta, speed, world_travel, not crouched and not aiming and not reloading and not in_cover and not collapsing)
	# Only confirmed cover requests the braced pose; aim and reload take priority.
	var cover_target := 1.0 if in_cover and not aiming and not reloading else 0.0
	cover_blend = lerpf(cover_blend, cover_target, 1.0 - exp(-9.0 * delta))
	blind_blend = lerpf(blind_blend, 1.0 if blind_firing and in_cover else 0.0, 1.0 - exp(-24.0 * delta))
	# Speed is actual planar movement, not the held sprint key.
	var running := clampf((speed - 3.6) / 2.0, 0.0, 1.0) if not crouched and not aiming and not reloading else 0.0
	run_blend = lerpf(run_blend, running, blend)
	var stride_speed := lerpf(3.6, 2.1, stance)
	stride = lerpf(stride, clampf(speed / stride_speed, 0.0, 1.25), blend)
	if speed > 0.05 and travel.length_squared() > 0.0001:
		gait_direction = gait_direction.lerp(travel.normalized(), blend)
	stance = lerpf(stance, 1.0 if crouched else 0.0, blend)
	aim_blend = lerpf(aim_blend, 1.0 if aiming and not reloading else 0.0, 1.0 - exp(-19.0 * delta))
	drawn_blend = lerpf(drawn_blend, 1.0 if drawn else 0.0, blend)
	shot_pose = move_toward(shot_pose, 0.0, delta * 7.0)
	impact_pose = move_toward(impact_pose, 0.0, delta * 3.8)
	apply_hit_flash()
	reload_pose = lerpf(reload_pose, 1.0 if reloading else 0.0, blend)
	# The combat timer is authoritative; there is no independent animation clock.
	reload_visual_progress = clampf(reload_progress, 0.0, 1.0) if reloading else 0.0
	var reload_act := reload_acting(reload_visual_progress) * reload_pose
	held_prop.rotation = Vector3(0.0, 0.0, reload_act.w)
	advance_holster(delta, aiming or reloading or collapsing)
	held_prop.visible = gun_in_hand() or aim_blend > 0.15 or reload_pose > 0.15 or shot_pose > 0.0 or (cover_armed and cover_blend > 0.15)
	if pistol_node != null:
		pistol_node.scale = gun_bulk() * (1.0 if long_arm() else lerpf(1.0, AIM_GUN_SCALE, maxf(maxf(aim_blend, reload_pose), drawn_blend * 0.6)))
	# One phase turn is two steps. Cadence follows actual travel, so a planted
	# foot moves backwards exactly as fast as the body moves forwards.
	var cadence := gait_cadence(speed)
	if speed > 0.05:
		phase = fmod(phase + delta * PI * cadence, TAU)
	idle_phase = fmod(idle_phase + delta * 1.7, TAU)
	var gait_weight := clampf(stride * 2.5, 0.0, 1.0)
	var duty := stance_fraction(speed)
	var reach := duty * speed * 2.0 / cadence
	# Speeds below a slow walk shuffle; the pose still eases in and out.
	if speed <= 0.05:
		reach = STANCE_REACH * gait_weight
	# Above half a cycle on the ground it is a walk, below it a run.
	var airborne := clampf((0.5 - duty) / 0.2, 0.0, 1.0)
	var idle_weight := (1.0 - clampf(stride, 0.0, 1.0)) * (1.0 - aim_blend * 0.8) * (1.0 - reload_pose)
	var free_upper := (1.0 - aim_blend) * (1.0 - reload_pose)
	var brace := cover_blend * free_upper
	# Walking rises over the planted leg; running sinks into it and takes off.
	var wave := cos(2.0 * (phase - PI * duty))
	# A runner sinks into each landing and springs off it: more vertical travel
	# and bent knees, where a straight-legged glide looks like walking on stilts.
	var bob := lerpf(0.018, -0.030, airborne) * wave * gait_weight * (1.0 - stance * 0.6) * (1.0 - 0.35 * brace) * lerpf(1.0, 1.25, run_blend)
	# A forward run has its own stride; "sprinting" is how much of it shows.
	# Walking, crouching and backing away keep the computed gait.
	var sprinting := run_blend * (1.0 - stance) * clampf(-gait_direction.y, 0.0, 1.0)
	bob = lerpf(bob, -RunCycle.SINK * wave * gait_weight, sprinting)
	var drop := (0.075 - 0.025 * run_blend) * gait_weight * (1.0 - stance)
	hips.position.y = lerpf(HIP_HEIGHT - drop, CROUCH_HIP_HEIGHT, stance) + bob + sin(idle_phase) * idle_weight * 0.004
	# Weight shifts over the supporting foot; stays in collider envelope.
	hips.rotation.z = 0.0
	hips.position.x = -cos(phase - PI * duty) * gait_weight * lerpf(0.026, 0.012, airborne) * free_upper * (1.0 - stance * 0.55)
	var lean := (lerpf(0.035, 0.20, clampf((speed - 1.5) / 4.0, 0.0, 1.0)) + 0.05 * run_blend) * gait_weight
	lean = lerpf(lean, (RunCycle.LEAN + RunCycle.LEAN_PULSE * wave) * gait_weight, sprinting)
	torso.rotation.x = lerpf(0.0, -0.68, stance) - lean * (1.0 - aim_blend * 0.75) + sin(idle_phase) * idle_weight * 0.014
	torso.rotation.z = cos(phase - PI * duty) * gait_weight * lerpf(0.022, 0.025, run_blend) * free_upper
	# The trunk folds into each landing and opens in the air with the hips.
	torso.rotation.x -= 0.020 * wave * gait_weight * run_blend * free_upper * (1.0 - brace) * (1.0 - sprinting)
	# The pelvis turns against the shoulders; a rigid trunk reads as a machine.
	hips.rotation.y = -cos(phase) * gait_weight * lerpf(0.07 * run_blend, RunCycle.HIP_TWIST, sprinting) * free_upper
	# Shoulders counter the legs: the side opposite the leading foot comes forward.
	torso.rotation.y = cos(phase) * gait_weight * lerpf(0.07, 0.12, run_blend) * free_upper
	torso.rotation.y = lerpf(torso.rotation.y, RunCycle.TWIST * cos(phase - 0.1) * gait_weight * free_upper, sprinting)
	torso.rotation.z = lerpf(torso.rotation.z, RunCycle.SWAY * cos(phase - PI * duty) * gait_weight * free_upper, sprinting)
	# Sunk low, the trunk upright and the near shoulder resting on the cover.
	torso.rotation.x += 0.12 * brace
	torso.rotation.z += 0.17 * cover_side * brace
	# Leaning out past a corner: the trunk tips toward the open side.
	lean_blend = lerpf(lean_blend, peek_lean, 1.0 - exp(-10.0 * delta))
	torso.rotation.z -= 0.22 * lean_blend * aim_blend
	hips.position.y -= 0.05 * brace
	torso.rotation.y *= 1.0 - 0.55 * brace
	# Absorb a stop with the knees; bank slightly into a direction change.
	var transfer := free_upper * (1.0 - stance) * (1.0 - cover_blend)
	var brake := brake_blend * transfer
	var bank := turn_blend * transfer
	hips.position.y -= 0.035 * brake
	torso.rotation.x += 0.12 * brake
	torso.rotation.z += 0.10 * bank
	# The head stays level and looks ahead while the body works beneath it.
	head.rotation.y = sin(idle_phase * 0.52) * idle_weight * 0.045 - torso.rotation.y * 0.8
	head.rotation.z = -torso.rotation.z * 0.7
	head.rotation.x = sin(idle_phase * 0.7) * idle_weight * 0.018 - torso.rotation.x * 0.6 * (1.0 - stance * 0.2)
	# Behind cover he keeps watch over it, head turned back across the near side.
	head.rotation.y += 0.95 * cover_side * brace * (1.0 - blind_blend)
	head.rotation.x -= 0.20 * blind_blend
	# A small downward glance and torso turn accompany the timed visual gesture.
	head.rotation.x += reload_act.w * 0.6
	torso.rotation.y += reload_act.w * 0.45
	var act := Vector2.ZERO
	if act_kind != "":
		act_time += delta
		# A kick is all legs and balance; it has its own pose.
		if act_kind != "kick":
			act = act_envelope(act_kind, act_time)
		if act_time >= float(ACT_SECONDS.get(act_kind, 0.0)):
			act_kind = ""
	var act_weight := (1.0 - aim_blend) * (1.0 - reload_pose) * (1.0 - stance * 0.4)
	var lunging := act_kind == "lunge"
	hips.position.y -= (0.03 * act.x + 0.02 * act.y) * act_weight
	torso.rotation.x += (-0.22 if not lunging else -0.30) * act.x * act_weight + 0.10 * act.y * act_weight
	head.rotation.x += (0.28 * act.x if not lunging else -0.1 * act.x) * act_weight
	startle = move_toward(startle, 0.0, delta * 2.6)
	var jolt := startle * startle
	torso.rotation.x += 0.15 * jolt
	head.rotation.x -= 0.22 * jolt
	hips.position.y += 0.02 * jolt
	if scan > 0.0:
		scan_clock += delta
		head.rotation.y += sin(scan_clock * 2.1) * 0.75 * scan
		torso.rotation.y += sin(scan_clock * 2.1 - 0.7) * 0.18 * scan
		head.rotation.x += sin(scan_clock * 1.3) * 0.05 * scan
	# Weaver stance: bladed to the target, support foot forward, knees soft, the
	# shooting arm long and the support arm folded in to meet it.
	hips.position.y -= 0.08 * aim_blend * (1.0 - stance)
	hips.rotation.y += -0.55 * aim_blend
	torso.rotation.y += (0.34 + blade_extra) * aim_blend
	head.rotation.y += (WEAVER_BLADE + blade_extra) * aim_blend
	torso.rotation.x -= 0.08 * aim_blend
	var flinch := impact_pose * impact_pose
	var impact := impact_angles(impact_direction) * flinch
	torso.rotation += impact
	# Restrained counter-motion of the head, not a change to aim direction.
	head.rotation.x -= impact.x * 0.30
	head.rotation.y -= impact.y * 0.40
	match impact_zone:
		HitZones.Zone.HEAD:
			# Only a helmet leaves him standing to feel it.
			head.rotation.x += 0.6 * flinch
			torso.rotation.x += 0.12 * flinch
		HitZones.Zone.LEG:
			# The leg gives: he drops on it and doubles over.
			hips.position.y -= 0.16 * flinch
			torso.rotation.x -= 0.34 * flinch
			torso.rotation.z -= impact_side * 0.16 * flinch
		HitZones.Zone.TORSO:
			# Square in the chest: the round carries him with it.
			torso.rotation += impact * 1.3
			head.rotation.x -= impact.x * 0.5
	var lift_height := lerpf(lerpf(0.10, 0.34, clampf((speed - 1.5) / 4.0, 0.0, 1.0)), 0.08, stance) * gait_weight
	for i in range(2):
		var turn := fposmod(phase / TAU + float(i) * 0.5, 1.0)
		var foot := foot_path(turn, duty, reach * gait_weight, lift_height, run_blend * (1.0 - stance))
		# Crouched and still, one foot leads instead of squatting square.
		var stagger := ((0.15 if i == 0 else -0.13) * stance + (0.20 if i == 0 else -0.20) * aim_blend) * (1.0 - gait_weight)
		var forward := -gait_direction.y * foot.x + stagger
		var side := gait_direction.x * foot.x
		var down := maxf(0.2, hips.position.y - ANKLE_FLOOR_HEIGHT - foot.y)
		var angles := solve_leg_angles(forward, down, lerpf(1.0, 0.985, run_blend))
		# The recovering leg of a runner follows its own curve between the floor
		# leaving it and taking it back.
		var swung := clampf((turn - duty) / (1.0 - duty), 0.0, 1.0)
		var aloft := turn > duty and sprinting > 0.0
		var floor_down := hips.position.y - ANKLE_FLOOR_HEIGHT
		var half := 0.5 * reach * gait_weight
		var back := RUN_FOOT_BACK * clampf(reach / STANCE_REACH, 0.0, 1.0)
		var off := Vector2.ZERO
		var land := Vector2.ZERO
		if aloft:
			off = solve_leg_angles(-half - back, floor_down - RunCycle.PUSH_LIFT, 0.985)
			land = solve_leg_angles(half - back, floor_down, 0.985)
			angles = angles.lerp(RunCycle.swing_leg(swung, off, land), sprinting * gait_weight)
		thighs[i].rotation.x = angles.x + 0.08 * brake
		# Small lateral steps keep feet separated even in crouched cover.
		thighs[i].rotation.z = clampf(atan2(side, down), -0.22, 0.22)
		knees[i].rotation.x = angles.y - 0.16 * brake
		# Sole flat while planted; heel leaves first, toes come up to land.
		var roll := foot_roll(turn, duty, run_blend * (1.0 - stance)) * gait_weight * -gait_direction.y
		# A running foot hangs toe-down behind the body instead of staying level.
		var hang := 0.0
		if turn > duty:
			hang = -0.3 * sin(PI * clampf((turn - duty) / (1.0 - duty) * 1.35, 0.0, 1.0)) * run_blend * (1.0 - stance)
		var pitch := roll + hang
		var flex := -(thighs[i].rotation.x + knees[i].rotation.x) + pitch
		if aloft:
			var leaving := foot_roll(duty, duty, run_blend) * gait_weight - (off.x + off.y)
			var meeting := foot_roll(0.0, duty, run_blend) * gait_weight - (land.x + land.y)
			flex = lerpf(flex, RunCycle.swing_ankle(swung, leaving, meeting), sprinting * gait_weight)
		ankles[i].rotation.x = clampf(flex, -0.9, 1.25)
		ankles[i].rotation.z = -thighs[i].rotation.z
		# Each arm swings against its own leg.
		var swing := -cos(phase + float(i) * PI) * gait_weight * -gait_direction.y
		var arm_reach := lerpf(lerpf(0.30, 0.55, airborne), 0.62, run_blend) * lerpf(1.0, 0.45, stance)
		# A leaning torso would leave the arms trailing on the floor, or aiming
		# into it, so a crouch brings them forward.
		var carry := swing * arm_reach - 0.12 * run_blend + 0.55 * stance
		var pump := RunCycle.arm(turn)
		carry = lerpf(carry, RunCycle.ARM_MIDDLE + RunCycle.ARM_SWING * pump + lean, sprinting)
		# A hand holding a gun low keeps it close and swings it far less.
		var holding := drawn_blend if i == 1 else 0.0
		var gun_carry := lerpf(0.20 + swing * 0.18, -0.12 + swing * 0.34, run_blend) + 0.55 * stance
		gun_carry = lerpf(gun_carry, RunCycle.ARM_MIDDLE + RunCycle.GUN_SWING * pump + lean, sprinting)
		carry = lerpf(carry, gun_carry, holding)
		# The two-hand solve may twist the support shoulder; the firing arm turns back onto the target.
		shoulders[i].rotation.y = (WEAVER_BLADE + blade_extra) * aim_blend if i == 1 else 0.0
		shoulders[i].rotation.x = lerpf(carry, (1.40 if i == 1 else 0.95) + 0.45 * stance, aim_blend) + 0.12 * brake
		var out := (-0.05 if i == 0 else 0.05) * free_upper
		shoulders[i].rotation.z = clampf(out - side * 0.15 * free_upper, -0.13, 0.13) + (-0.30 if i == 1 else 0.66) * aim_blend
		shoulders[i].rotation.z += (0.12 if i == 0 else -0.12) * maxf(0.0, swing) * run_blend * free_upper * (1.0 - brace)
		# Elbows ride wide behind and come in toward the chest in front.
		var away := (-1.0 if i == 0 else 1.0) * RunCycle.ELBOW_OUT * (1.0 - 0.7 * maxf(0.0, pump))
		shoulders[i].rotation.z = lerpf(shoulders[i].rotation.z, away, sprinting * free_upper * (1.0 - brace) * (1.0 - 0.5 * holding))
		var walking_elbow := lerpf(0.12, 0.95, airborne * gait_weight) + maxf(0.0, swing) * 0.35
		var bent_elbow := lerpf(walking_elbow, 1.30 + swing * 0.10, run_blend)
		bent_elbow = lerpf(bent_elbow, RunCycle.ELBOW_MIDDLE + RunCycle.ELBOW_SWING * pump, sprinting)
		# A gun carried on the run points ahead and down, not at the ceiling.
		var gun_elbow := lerpf(0.45, 0.85 + swing * 0.08, run_blend)
		gun_elbow = lerpf(gun_elbow, RunCycle.GUN_ELBOW + RunCycle.GUN_ELBOW_SWING * pump, sprinting)
		bent_elbow = lerpf(bent_elbow, gun_elbow, holding)
		elbows[i].rotation.x = lerpf(bent_elbow + 0.75 * stance, 0.15 if i == 1 else 0.90, aim_blend)
		shoulders[i].rotation.x += shot_pose * 0.13 * shot_force + reload_pose * 0.32 + reload_act.x
		elbows[i].rotation.x += shot_pose * 0.11 * shot_force + reload_pose * 0.38 + (reload_act.y if i == 0 else reload_act.z)
		shoulders[i].rotation.z += (0.12 if i == 0 else -0.07) * reload_act.x
		# Tucked arms and a stable, asymmetric braced stance.
		shoulders[i].rotation.x = lerpf(shoulders[i].rotation.x, 0.42 if i == 0 else 0.29, brace)
		elbows[i].rotation.x = lerpf(elbows[i].rotation.x, 0.70 if i == 0 else 0.58, brace)
		shoulders[i].rotation.z += impact.z * (0.32 if i == 0 else 0.24)
		# A round through the arm throws that arm back and open.
		if impact_zone == HitZones.Zone.ARM and shoulders[i].position.x * impact_side >= 0.0:
			shoulders[i].rotation.x -= 0.75 * flinch
			shoulders[i].rotation.z += signf(shoulders[i].position.x) * 0.45 * flinch
			elbows[i].rotation.x += 0.55 * flinch
		# Gestures sit on top of whatever the arms were doing.
		if act_weight > 0.0 and (act.x > 0.0 or act.y > 0.0):
			var used := 1.0 if (lunging or i == 1) else 0.15
			shoulders[i].rotation.x += (1.05 if not lunging else 1.25) * act.x * used * act_weight
			elbows[i].rotation.x += (0.35 * act.x + 0.95 * act.y) * used * act_weight
		shoulders[i].rotation.z += (0.20 if i == 0 else -0.20) * jolt
	kick_pose()
	sway_hem(gait_weight)
	carry_torch(blend)
	carry_smoke(delta, blend)
	carry_gesture(delta, blend)
	reach_for_holster()
	surrender_blend = lerpf(surrender_blend, 1.0 if hands_up else 0.0, blend)
	if surrender_blend > 0.01:
		for i in shoulders.size():
			shoulders[i].rotation.x = lerpf(shoulders[i].rotation.x, 2.3, surrender_blend)
			elbows[i].rotation.x = lerpf(elbows[i].rotation.x, 0.7, surrender_blend)
	hold_with_support_hand()
	cover_pose()
	vault_pose()
	baton_pose(blend)
	act_reload()
	if reloading or not drawn:
		end_clear()
	clear_jam(delta)
	haul_pose(blend)
	wire_pose(delta, blend)
	show_hands()

# Pressed to cover with a gun: held up by the chest in both hands, ready to
# come round. Firing blind, the gun arm alone reaches up over the top.
func cover_pose() -> void:
	if shoulders.size() < 2:
		return
	var ready := cover_blend * maxf(drawn_blend, 1.0 if cover_armed else 0.0) * (1.0 - reload_pose) * (1.0 - blind_blend)
	if ready > 0.01:
		solve_arm(1, shoulders[1].position + Vector3(-0.09, -0.14, -0.22), Vector3(0.4, -1.0, 0.2), ready)
		solve_arm(0, support_hand_target(), Vector3(-0.7, -0.8, 0.0), ready)
	if blind_blend > 0.01:
		var out := (global_basis.orthonormalized() * wall_way).normalized()
		var reach := torso.global_basis.orthonormalized().inverse() * out
		var kick := Vector3.UP * 0.04 * shot_pose * shot_force
		var goal := shoulders[1].position + Vector3(0.0, 0.40, 0.0) + reach * 0.30
		if blind_round:
			# Out past the corner at chest height, the rest of him behind it.
			var end := torso.global_basis.orthonormalized().inverse() * (global_basis.orthonormalized() * edge_way).normalized()
			goal = shoulders[1].position + end * 0.50 + reach * 0.20
			# The free hand stays in by his chest instead of leading round the corner.
			solve_arm(0, shoulders[0].position + Vector3(0.12, -0.20, -0.12), Vector3(-0.6, -1.0, 0.2), blind_blend)
		solve_arm(1, goal + kick, Vector3(0.8, 0.5, 0.2), blind_blend)
		# The wrist bends to lay the barrel level over the top.
		var top := (Vector3.UP - out * out.y).normalized()
		var level := Basis((-out).cross(-top), -out, -top)
		var local := elbows[1].global_basis.orthonormalized().inverse() * level
		held_prop.basis = Basis(held_prop.basis.get_rotation_quaternion().slerp(local.get_rotation_quaternion(), blind_blend))

# Over the top on one hand: hips tipped toward it, both legs drawn up and swung
# out the other side, the free arm out for balance.
func vault_pose() -> void:
	if vault_phase < 0.0 or shoulders.size() < 2 or thighs.size() < 2:
		return
	var up := smoothstep(0.0, 0.25, vault_phase) * (1.0 - smoothstep(0.72, 1.0, vault_phase))
	hips.rotation.z = 0.55 * up
	hips.position.y = lerpf(hips.position.y, HIP_HEIGHT * 0.84, up)
	torso.rotation.x = lerpf(torso.rotation.x, -0.78, up)
	torso.rotation.z = lerpf(torso.rotation.z, 0.12, up)
	head.rotation.x = lerpf(head.rotation.x, 0.62, up)
	head.rotation.z = lerpf(head.rotation.z, -0.55, up)
	for i in 2:
		# The far leg trails the near one a touch.
		thighs[i].rotation.x = lerpf(thighs[i].rotation.x, 1.75 if i == 1 else 1.45, up)
		thighs[i].rotation.z = lerpf(thighs[i].rotation.z, 0.48 if i == 1 else 0.30, up)
		knees[i].rotation.x = lerpf(knees[i].rotation.x, -1.90 if i == 1 else -2.15, up)
		ankles[i].rotation.x = lerpf(ankles[i].rotation.x, 0.25, up)
	shoulders[1].rotation.x = lerpf(shoulders[1].rotation.x, 0.55, up)
	shoulders[1].rotation.z = lerpf(shoulders[1].rotation.z, 0.55, up)
	elbows[1].rotation.x = lerpf(elbows[1].rotation.x, 0.45, up)
	if vault_hand.is_finite():
		# Planted until he is past it, and let go as he drops.
		var held := smoothstep(0.0, 0.18, vault_phase) * (1.0 - smoothstep(0.58, 0.80, vault_phase))
		if held > 0.01:
			solve_arm(0, torso.global_transform.affine_inverse() * vault_hand, Vector3(-1.0, 0.2, 0.4), held)

# Where a hand is in the world.
func palm(side: int) -> Vector3:
	return elbows[side].global_transform * Vector3(0, -PALM_REACH, 0)

# Hands up round a neck from behind, or clawing at the wire from in front of it.
func wire_pose(delta: float, blend: float) -> void:
	wire_blend = lerpf(wire_blend, 1.0 if strangling else 0.0, blend)
	choke_blend = lerpf(choke_blend, 1.0 if choking else 0.0, blend)
	if shoulders.size() < 2 or (wire_blend < 0.01 and choke_blend < 0.01):
		choke_time = 0.0
		return
	if choke_blend >= 0.01:
		choke_time += delta
	var fight := sin(choke_time * 13.0)
	torso.rotation.x += 0.10 * wire_blend + 0.30 * choke_blend
	torso.rotation.y += fight * 0.14 * choke_blend
	head.rotation.x += 0.38 * choke_blend
	hips.position.y -= 0.05 * wire_blend + 0.08 * choke_blend
	for i in 2:
		var mirror := -1.0 if i == 0 else 1.0
		shoulders[i].rotation.x = lerpf(shoulders[i].rotation.x, 1.15, wire_blend)
		shoulders[i].rotation.z = lerpf(shoulders[i].rotation.z, -mirror * 0.16, wire_blend)
		elbows[i].rotation.x = lerpf(elbows[i].rotation.x, 0.85, wire_blend)
		shoulders[i].rotation.x = lerpf(shoulders[i].rotation.x, 0.75 + mirror * fight * 0.12, choke_blend)
		shoulders[i].rotation.z = lerpf(shoulders[i].rotation.z, -mirror * 0.22, choke_blend)
		elbows[i].rotation.x = lerpf(elbows[i].rotation.x, 2.15, choke_blend)
		thighs[i].rotation.x += (0.30 + fight * mirror * 0.22) * choke_blend
		knees[i].rotation.x -= (0.55 + fight * mirror * 0.18) * choke_blend

# Bent over a man's wrists, knees soft, looking where he is going.
func haul_pose(blend: float) -> void:
	haul_blend = lerpf(haul_blend, 1.0 if hauling else 0.0, blend)
	if haul_blend < 0.01 or shoulders.size() < 2:
		return
	# Already low when crouched: the knees have less left to give.
	var bend := haul_blend * (1.0 - stance)
	hips.position.y -= 0.20 * bend
	torso.rotation.x = lerpf(torso.rotation.x, -0.62, haul_blend)
	head.rotation.x = lerpf(head.rotation.x, 0.45, haul_blend)
	for i in 2:
		thighs[i].rotation.x += 0.48 * bend
		knees[i].rotation.x -= 0.80 * bend
		ankles[i].rotation.x += 0.32 * bend
		shoulders[i].rotation.x = lerpf(shoulders[i].rotation.x, 1.05, haul_blend)
		shoulders[i].rotation.y = lerpf(shoulders[i].rotation.y, 0.0, haul_blend)
		shoulders[i].rotation.z = lerpf(shoulders[i].rotation.z, 0.10 if i == 0 else -0.10, haul_blend)
		elbows[i].rotation.x = lerpf(elbows[i].rotation.x, 0.22, haul_blend)

# How far into a kick: x the knee brought up, y the leg driven out.
static func kick_envelope(seconds: float) -> Vector2:
	var length: float = ACT_SECONDS["kick"]
	if seconds < 0.0 or seconds >= length:
		return Vector2.ZERO
	var t := seconds / length
	return Vector2(smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.66, 1.0, t)), smoothstep(0.22, 0.34, t) * (1.0 - smoothstep(0.46, 0.66, t)))

# A front kick off the right leg: knee up, heel driven into the door by the
# lock, and back under him. He leans away from it, arms out for balance.
func kick_pose() -> void:
	if act_kind != "kick":
		return
	var pose := kick_envelope(act_time)
	var up := pose.x
	var out := pose.y
	hips.position.y -= 0.03 * up
	torso.rotation.x += 0.10 * up + 0.28 * out
	head.rotation.x -= 0.08 * up + 0.22 * out
	thighs[1].rotation.x = lerpf(thighs[1].rotation.x, lerpf(1.25, 1.50, out), up)
	knees[1].rotation.x = lerpf(knees[1].rotation.x, lerpf(-1.85, -0.08, out), up)
	ankles[1].rotation.x = lerpf(ankles[1].rotation.x, 0.30, up)
	knees[0].rotation.x -= 0.22 * up
	thighs[0].rotation.x += 0.08 * up
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		shoulders[i].rotation.x += (0.55 if i == 0 else -0.35) * up
		shoulders[i].rotation.z += side * 0.42 * up
		elbows[i].rotation.x += 0.60 * up

# The left arm holds the torch level; with the sights up it goes to the gun as
# usual and the torch rides along under it.
func carry_torch(blend: float) -> void:
	torch_blend = lerpf(torch_blend, 1.0 if torch_out else 0.0, blend)
	if torch_out and torch_prop == null and not elbows.is_empty():
		var shell := CylinderMesh.new()
		shell.top_radius = 0.020
		shell.bottom_radius = 0.027
		shell.height = 0.18
		shell.radial_segments = 10
		var metal := Kinds.standard()
		metal.albedo_color = Color(0.09, 0.095, 0.11)
		metal.metallic = 0.6
		metal.roughness = 0.4
		shell.material = metal
		torch_prop = MeshInstance3D.new()
		torch_prop.mesh = shell
		torch_prop.position = Vector3(0, -PALM_REACH - 0.02, 0)
		elbows[0].add_child(torch_prop)
	if torch_prop != null:
		torch_prop.visible = torch_out
	var hold := torch_blend * (1.0 - aim_blend) * (1.0 - reload_pose)
	if hold < 0.01:
		return
	shoulders[0].rotation.x = lerpf(shoulders[0].rotation.x, 0.38, hold)
	shoulders[0].rotation.y = lerpf(shoulders[0].rotation.y, 0.0, hold)
	shoulders[0].rotation.z = lerpf(shoulders[0].rotation.z, -0.06, hold)
	elbows[0].rotation.x = lerpf(elbows[0].rotation.x, 1.20, hold)

# Up to the lips for a drag, then down by his side with the ember showing.
const DRAG_EVERY := 3.6
const DRAG_SECONDS := 1.4
func carry_smoke(delta: float, blend: float) -> void:
	smoke_blend = lerpf(smoke_blend, 1.0 if smoking else 0.0, blend)
	if smoking and cigarette == null and not elbows.is_empty():
		build_cigarette()
	if cigarette == null:
		return
	cigarette.visible = smoking
	smoke_clock = fmod(smoke_clock + delta, DRAG_EVERY) if smoking else 0.0
	var drag := smoothstep(0.0, 0.35, smoke_clock) * (1.0 - smoothstep(DRAG_SECONDS, DRAG_SECONDS + 0.35, smoke_clock))
	fumes.emitting = smoking and smoke_clock > DRAG_SECONDS
	var weight := drag * smoke_blend * (1.0 - aim_blend)
	if weight > 0.01:
		var mouth := torso.to_local(head.to_global(Vector3(-0.035, -0.085, -0.17)))
		solve_arm(0, mouth, Vector3(-0.25, -1.0, -0.15), weight)

# A glass lifted now and then, or a phone held to the ear.
const SIP_EVERY := 5.0
const SIP_SECONDS := 1.6

func carry_gesture(delta: float, blend: float) -> void:
	if held_kind != gesture:
		if held_thing != null:
			held_thing.queue_free()
			held_thing = null
		held_kind = gesture
		gesture_blend = 0.0
		gesture_clock = 0.0
		if not gesture.is_empty() and elbows.size() > 1:
			held_thing = build_gesture_prop(gesture)
	if held_thing == null:
		return
	gesture_blend = lerpf(gesture_blend, 1.0, blend)
	gesture_clock = fmod(gesture_clock + delta, SIP_EVERY)
	var lifting := 1.0
	if gesture == "drink":
		lifting = smoothstep(0.0, 0.5, gesture_clock) * (1.0 - smoothstep(SIP_SECONDS, SIP_SECONDS + 0.5, gesture_clock))
	var weight := gesture_blend * (1.0 - aim_blend)
	var spot := Vector3(0.035, -0.085, -0.17) if gesture == "drink" else Vector3(0.13, -0.02, -0.02)
	# At rest the glass stays held in front of him.
	var low := torso.to_local(head.to_global(Vector3(0.14, -0.5, -0.24)))
	var high := torso.to_local(head.to_global(spot))
	solve_arm(1, low.lerp(high, lifting), Vector3(0.45, -1.0, -0.1), weight)

func build_gesture_prop(kind: String) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(0, -PALM_REACH - 0.02, -0.02)
	elbows[1].add_child(root)
	var mesh := MeshInstance3D.new()
	var material := Kinds.standard()
	if kind == "drink":
		var glass := CylinderMesh.new()
		glass.top_radius = 0.034
		glass.bottom_radius = 0.027
		glass.height = 0.095
		glass.radial_segments = 10
		glass.rings = 1
		mesh.mesh = glass
		material.albedo_color = Color(0.85, 0.55, 0.2, 0.85)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.roughness = 0.1
		material.emission_enabled = true
		material.emission = Color(0.25, 0.14, 0.03)
	else:
		var phone := BoxMesh.new()
		phone.size = Vector3(0.022, 0.14, 0.065)
		mesh.mesh = phone
		material.albedo_color = Color(0.04, 0.04, 0.05)
		material.roughness = 0.3
		material.emission_enabled = true
		material.emission = Color(0.1, 0.22, 0.3)
	mesh.material_override = material
	root.add_child(mesh)
	return root

# Dropped: nothing left in the hand, whether he carries on or falls.
func put_out() -> void:
	smoking = false
	smoke_blend = 0.0
	smoke_clock = 0.0
	if cigarette != null:
		cigarette.queue_free()
		fumes.queue_free()
		cigarette = null
		fumes = null

func build_cigarette() -> void:
	cigarette = Node3D.new()
	cigarette.position = Vector3(0, -PALM_REACH - 0.02, -0.03)
	elbows[0].add_child(cigarette)
	for piece in [[0.07, 0.0, Color(0.92, 0.91, 0.86), false], [0.016, -0.044, Color(1.0, 0.30, 0.04), true]]:
		var stick := CylinderMesh.new()
		stick.top_radius = 0.006
		stick.bottom_radius = 0.006
		stick.height = piece[0]
		stick.radial_segments = 6
		stick.rings = 1
		var paper := Kinds.standard()
		paper.albedo_color = piece[2]
		if piece[3]:
			# The ember carries in the dark, further than the man does.
			paper.emission_enabled = true
			paper.emission = piece[2]
			paper.emission_energy_multiplier = 1.7
			paper.disable_fog = true
			stick.top_radius = 0.011
			stick.bottom_radius = 0.011
		stick.material = paper
		var mesh := MeshInstance3D.new()
		mesh.mesh = stick
		mesh.position.z = piece[1]
		mesh.rotation.x = PI * 0.5
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cigarette.add_child(mesh)
	var puff := QuadMesh.new()
	puff.size = Vector2(0.11, 0.11)
	var haze := Kinds.flat()
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(0.5, 0.5)
	fade.fill_to = Vector2(1.0, 0.5)
	haze.albedo_texture = fade
	haze.albedo_color = Color(0.62, 0.64, 0.68)
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	haze.billboard_keep_scale = true
	Kinds.paint(haze)
	puff.material = haze
	fumes = CPUParticles3D.new()
	fumes.mesh = puff
	fumes.amount = 9
	fumes.lifetime = 2.2
	fumes.local_coords = false
	fumes.direction = Vector3(0, 1, -0.4)
	fumes.spread = 18.0
	fumes.initial_velocity_min = 0.12
	fumes.initial_velocity_max = 0.24
	fumes.gravity = Vector3(0, 0.08, 0)
	fumes.scale_amount_min = 0.6
	fumes.scale_amount_max = 1.6
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.0)])
	fumes.color_ramp = ramp
	fumes.emitting = false
	fumes.position = Vector3(0, 0.03, -0.14)
	head.add_child(fumes)

func torch_hand() -> Vector3:
	return elbows[0].to_global(Vector3(0, -PALM_REACH, 0))

# Aiming or reloading takes over at once: a gun needed now is not acted out.
func advance_holster(delta: float, busy: bool) -> void:
	if drawn != was_drawn:
		was_drawn = drawn
		# Changing your mind half way turns the hand round where it is.
		var done := 1.0 if holster_clock < 0.0 else holster_clock / gesture_seconds(not drawn)
		holster_clock = (1.0 - done) * gesture_seconds(drawn)
	if holster_clock >= 0.0:
		holster_clock += delta
	if busy or holster_clock >= gesture_seconds(drawn):
		holster_clock = -1.0

# The gun changes hands with the holster half way through the gesture.
func gun_in_hand() -> bool:
	if holster_clock < 0.0:
		return drawn
	return drawn == (holster_clock >= gesture_seconds(drawn) * 0.5)

static func gesture_seconds(drawing: bool) -> float:
	return DRAW_SECONDS if drawing else HOLSTER_SECONDS

# Out, in the hand and the draw finished: the sights may come up.
func gun_ready() -> bool:
	return drawn and was_drawn and holster_clock < 0.0

# How far the hand has gone towards the holster: in, a short beat, and back.
static func holster_reach(done: float) -> float:
	var t := clampf(done, 0.0, 1.0)
	return smoothstep(0.0, 0.42, t) * (1.0 - smoothstep(0.58, 1.0, t))

func reach_for_holster() -> void:
	if holster_clock < 0.0 or shoulders.size() < 2:
		return
	var reach := holster_reach(holster_clock / gesture_seconds(drawn))
	# The shoulders turn into the reach and the chin drops towards it.
	torso.rotation.y += 0.16 * reach
	head.rotation.y -= 0.10 * reach
	head.rotation.x -= 0.14 * reach
	# The elbow stays low and in front, clear of the chest.
	solve_arm(1, HOLSTER_AT, Vector3(0.3, -0.85, -0.45), reach)
	# The muzzle points down into the holster rather than along the forearm.
	held_prop.rotation.x = -0.9 * reach

# Two-bone reach for one arm: the elbow hinges about its own x axis, then the
# whole arm swivels about the shoulder-to-hand line to put the elbow near "pole".
func solve_arm(side: int, target: Vector3, pole: Vector3, weight: float) -> void:
	var local := target - shoulders[side].position
	var upper := elbows[side].position
	var reach := clampf(local.length(), absf(upper.length() - PALM_REACH) + 0.01, upper.length() + PALM_REACH - 0.004)
	var cos_bend := (reach * reach - upper.length_squared() - PALM_REACH * PALM_REACH) / (2.0 * absf(upper.y) * PALM_REACH)
	var bend := acos(clampf(cos_bend, -1.0, 1.0))
	var arm_to_hand := upper + Basis(Vector3.RIGHT, bend) * Vector3(0.0, -PALM_REACH, 0.0)
	var axis := local.normalized()
	var solved := Quaternion(arm_to_hand.normalized(), axis)
	var elbow_now := (solved * upper).slide(axis)
	var elbow_wanted := pole.slide(axis)
	if elbow_now.length() > 0.001 and elbow_wanted.length() > 0.001:
		solved = Quaternion(axis, elbow_now.signed_angle_to(elbow_wanted, axis)) * solved
	var current := shoulders[side].basis.get_rotation_quaternion()
	shoulders[side].basis = Basis(current.slerp(solved, weight))
	elbows[side].rotation.x = lerpf(elbows[side].rotation.x, bend, weight)

# Where the support hand closes on the gun, in the gun's own frame: against its
# left face, just ahead of the grip. Palm centre sits this far down the forearm.
const SUPPORT_GRIP := Vector3(-0.052, -0.012, 0.052)
const PALM_REACH := 0.31
const GRIP_HAND_SCALE := 1.1
# How far the chest ends up turned from the target (hips -0.55 plus torso +0.34).
const WEAVER_BLADE := 0.21

# Two-hand hold: the support arm is solved to the gun wherever the firing arm
# puts it, so recoil and sway carry both hands together.
func hold_with_support_hand() -> void:
	if aim_blend < 0.01 or shoulders.size() < 2:
		return
	var target := support_hand_target()
	var local := target - shoulders[0].position
	var upper := elbows[0].position
	var reach := clampf(local.length(), absf(upper.length() - PALM_REACH) + 0.01, upper.length() + PALM_REACH - 0.004)
	# Law of cosines on the elbow, which hinges forward about its own x axis.
	var cos_bend := (reach * reach - upper.length_squared() - PALM_REACH * PALM_REACH) / (2.0 * absf(upper.y) * PALM_REACH)
	var bend := acos(clampf(cos_bend, -1.0, 1.0))
	var arm_to_hand := upper + Basis(Vector3.RIGHT, bend) * Vector3(0.0, -PALM_REACH, 0.0)
	var solved := Quaternion(arm_to_hand.normalized(), local.normalized())
	var current := shoulders[0].basis.get_rotation_quaternion()
	shoulders[0].basis = Basis(current.slerp(solved, aim_blend))
	elbows[0].rotation.x = lerpf(elbows[0].rotation.x, bend, aim_blend)

# Support hand goal in torso space.
func support_hand_target() -> Vector3:
	var chain := shoulders[1].transform * elbows[1].transform * held_prop.transform
	# A pistol's other hand wraps the firing hand, which has not moved; a
	# foregrip is a place on the gun and travels with it.
	return chain * (support_grip if support_grip == SUPPORT_GRIP else support_grip + HOLD_SHIFT)

# Steps per second: people take longer strides before they take quicker ones.
static func gait_cadence(speed: float) -> float:
	# Walking turns over slower than running; the two blend between a brisk
	# walk and a jog so no speed jumps between them.
	var walk := 1.65 + 0.33 * speed
	var run := 1.8 + 0.28 * speed
	return clampf(lerpf(walk, run, smoothstep(2.4, 3.8, speed)), 1.65, 3.9)

# Share of a cycle each foot spends on the ground. A walker keeps one foot down
# until the other lands, so a longer reach is allowed at walking speed.
static func stance_fraction(speed: float) -> float:
	var travel := maxf(speed, 0.001) * 2.0 / gait_cadence(speed)
	var reach := lerpf(WALK_REACH, RUN_REACH, smoothstep(2.4, 3.8, speed))
	return minf(0.62, reach / travel)

# Ankle path under the hip over one cycle: x along the direction of travel,
# y above the floor. The first "duty" share is planted and slides straight
# back; the rest swings through the air to the next footfall.
static func foot_path(turn: float, duty: float, reach: float, lift: float, run := 0.0) -> Vector2:
	# A runner lands a little ahead of the hips and pushes off well behind them,
	# rising onto the toes as the foot goes.
	var strength := run * clampf(reach / STANCE_REACH, 0.0, 1.0)
	var back := RUN_FOOT_BACK * strength
	if turn < duty:
		var planted := turn / duty
		return Vector2(reach * (0.5 - planted) - back, RunCycle.PUSH_LIFT * smoothstep(0.45, 1.0, planted) * strength)
	var s := (turn - duty) / (1.0 - duty)
	# Cubic that leaves and lands moving backwards at the speed of the ground
	# beneath it (the planted foot's speed, in this share of the cycle), so a
	# runner's toe-off and landing are not a kink: capped, so a very short
	# stance cannot fling the heel far behind the body.
	var exit := -reach * minf((1.0 - duty) / duty, 2.0)
	var s2 := s * s
	var s3 := s2 * s
	var along := (2.0 * s3 - 3.0 * s2 + 1.0) * -0.5 * reach + (s3 - 2.0 * s2 + s) * exit + (-2.0 * s3 + 3.0 * s2) * 0.5 * reach + (s3 - s2) * exit
	# The heel kicks up early in the swing, rising smoothly from the floor.
	var skewed := s + 0.3 * s * (1.0 - s)
	var rise := sin(PI * skewed)
	return Vector2(along - back, lift * 1.1 * rise * rise + RunCycle.PUSH_LIFT * (1.0 - smoothstep(0.0, 0.4, s)) * strength)

# How far behind the hips the whole stride sits when running.
const RUN_FOOT_BACK := 0.11

# Ankle pitch relative to the floor: positive lifts the toes. A runner lands
# flatter than a walker and leaves from further up on the toes.
static func foot_roll(turn: float, duty: float, run := 0.0) -> float:
	var heel := lerpf(0.22, 0.05, run)
	var toe := lerpf(-0.42, -0.75, run)
	if turn < duty:
		var s := turn / duty
		return heel * (1.0 - smoothstep(0.0, 0.2, s)) + toe * smoothstep(lerpf(0.65, 0.45, run), 1.0, s)
	var s := (turn - duty) / (1.0 - duty)
	return lerpf(toe, heel, smoothstep(0.0, 0.85, s))

# Two-link sagittal IK for the existing leg joints. Input coordinates are
# forward distance and positive downward distance from the hip joint.
# "extension" is how much of the full leg length may be used: a straight, locked
# knee is what makes a gait look like stilts, and the knee angle changes very
# fast as a leg nears full stretch, so the last stretch is eased out, not cut.
static func solve_leg_angles(forward: float, down: float, extension := 1.0) -> Vector2:
	var target := Vector2(forward, maxf(down, 0.01))
	var longest := (UPPER_LEG + LOWER_LEG) * extension - 0.002
	var soft_from := longest - 0.06
	var wanted := target.length()
	if wanted > soft_from:
		wanted = soft_from + 0.06 * tanh((wanted - soft_from) / 0.06)
	var distance := clampf(wanted, absf(UPPER_LEG - LOWER_LEG) + 0.002, longest)
	var hip_offset := acos(clampf((UPPER_LEG * UPPER_LEG + distance * distance - LOWER_LEG * LOWER_LEG) / (2.0 * UPPER_LEG * distance), -1.0, 1.0))
	var bend := acos(clampf((distance * distance - UPPER_LEG * UPPER_LEG - LOWER_LEG * LOWER_LEG) / (2.0 * UPPER_LEG * LOWER_LEG), -1.0, 1.0))
	return Vector2(atan2(target.x, target.y) + hip_offset, -bend)

func joint(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node

func make_material(tint: Color) -> StandardMaterial3D:
	var mat := Kinds.standard()
	mat.albedo_color = tint
	mat.roughness = 0.83
	# The authored pieces carry baked occlusion in their vertex colours (folds,
	# sockets, under the chin); procedural pieces have none and read as white.
	Kinds.paint(mat)
	return mat

# A plate with softly rounded edges.
func slab(parent: Node3D, at: Vector3, dimensions: Vector3, mat: StandardMaterial3D, bevel: float) -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = MeshKit.beveled_box(dimensions, bevel)
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)

func cuboid(parent: Node3D, at: Vector3, dimensions: Vector3, mat: StandardMaterial3D) -> void:
	var mesh := MeshInstance3D.new()
	# Generous chamfer so shoes and trim do not read as bricks.
	mesh.mesh = MeshKit.beveled_box(dimensions, 0.028)
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
