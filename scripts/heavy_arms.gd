extends Node3D
# What the worst of the response carries: a machine gunner's long bursts, a
# marksman's one patient round, rockets and hand grenades. Each gives itself
# away first (a red line, a mark on the ground, a shout), so being killed by one
# is a mistake rather than a surprise.

const Ordnance = preload("res://scripts/ordnance.gd")
const Effects = preload("res://scripts/effects.gd")
const Blast = preload("res://scripts/blast.gd")
const HitZones = preload("res://scripts/hit_zones.gd")
const SoundSynth = preload("res://scripts/sound_synth.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

# The marksman: how long his sight rests on the agent before he fires.
const SNIPE_TIME := 1.8
const SNIPE_REST := 2.6
const SNIPE_RANGE := 70.0
const SNIPE_DAMAGE := 60
const ROCKET_TIME := 1.3
const ROCKET_REST := 8.0
const ROCKET_NEAR := 9.0
const ROCKET_FAR := 40.0
const ROCKET_RADIUS := 4.5
const ROCKET_DAMAGE := 75
const GRENADE_REST := 11.0
const GRENADE_NEAR := 7.0
const GRENADE_FAR := 22.0
const GRENADE_RADIUS := 4.0
const GRENADE_DAMAGE := 55
# Grenades in the air or cooking at once, across the whole squad.
const GRENADES_AT_ONCE := 2
const VOLLEY_GAP := 0.11
# A stun grenade is for digging a man out: it comes once he has sat behind
# something this long, and the whole squad shares the wait for the next.
const FLASH_DUG_IN := 2.5
const FLASH_REST := 14.0
const FLASH_SQUAD_GAP := 9.0
const FLASH_NEAR := 5.0
const FLASH_FAR := 22.0
const FLASH_RADIUS := 5.0
# A spray is far less exact than an aimed round.
const VOLLEY_AIM := 0.45

var weapon := ""  # "volley", "snipe", "rocket", "grenade" or "flash"
var dug := 0.0
var guard: CharacterBody3D
var charge := 0.0
var rest := 2.5
var volley_left := 0
var volley_clock := 0.0
var volley_size := 1
var spraying := false
var laser: MeshInstance3D

func setup(owner_guard: CharacterBody3D, what: String, rounds := 1) -> void:
	guard = owner_guard
	weapon = what
	volley_size = rounds
	# Squads do not open up in step.
	rest = 1.5 + float(absi(String(guard.name).hash()) % 100) * 0.03
	if weapon in ["snipe", "rocket"]:
		laser = MeshInstance3D.new()
		var line := BoxMesh.new()
		line.size = Vector3(0.022, 0.022, 1.0)
		var paint := Kinds.flat()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		paint.disable_fog = true
		paint.albedo_color = Color(1.0, 0.10, 0.08, 0.0)
		line.material = paint
		laser.mesh = line
		laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		laser.top_level = true
		laser.hide()
		add_child(laser)

func player() -> CharacterBody3D:
	return guard.get("player")

func muzzle() -> Vector3:
	return guard.call("muzzle_point")

func chest() -> Vector3:
	return guard.call("target_point")

func in_sight(reach: float) -> bool:
	return muzzle().distance_to(chest()) <= reach and Blast.clear_line(guard.get_parent() as Node3D, muzzle(), chest(), player())

# Nobody calls fire down on his own squad.
func friends_near(spot: Vector3, reach: float) -> bool:
	for member in get_tree().get_nodes_in_group("field_security"):
		var mate := member as Node3D
		if int(mate.get("health")) > 0 and mate.global_position.distance_to(spot) <= reach:
			return true
	return false

# Stops everything he was aiming.
func stand_down() -> void:
	charge = 0.0
	volley_left = 0
	if laser != null:
		laser.hide()

# A frame of his trade. True while it keeps him planted and aiming.
func advance(delta: float) -> bool:
	rest = maxf(0.0, rest - delta)
	match weapon:
		"volley":
			return spray(delta)
		"snipe":
			return snipe(delta)
		"rocket":
			return rocket(delta)
		"grenade":
			lob()
		"flash":
			flush(delta)
	return false

# The rest of a burst after its first round.
func spray(delta: float) -> bool:
	if volley_left <= 0:
		return false
	volley_clock -= delta
	if volley_clock <= 0.0:
		volley_clock = VOLLEY_GAP
		volley_left -= 1
		spraying = true
		guard.call("fire_at_player")
		spraying = false
	return false

# Called by the guard for every round of his own weapon.
func on_shot() -> void:
	if weapon == "volley" and not spraying:
		volley_left = volley_size - 1
		volley_clock = VOLLEY_GAP

func snipe(delta: float) -> bool:
	if not in_sight(SNIPE_RANGE):
		charge = maxf(0.0, charge - delta * 2.0)
		laser.hide()
		return false
	if int(guard.get("state")) != 2:
		guard.call("enter_alert", true)
	if rest > 0.0:
		laser.hide()
		return true
	charge += delta
	aim(charge / SNIPE_TIME)
	if charge >= SNIPE_TIME:
		take_the_shot()
	return true

# Running or keeping low behind something is what spoils a marksman's round.
static func snipe_chance(speed: float, covered: bool) -> float:
	var chance := 0.92
	if speed > 2.0:
		chance -= 0.55
	if covered:
		chance -= 0.4
	return maxf(0.08, chance)

func take_the_shot(draw := -1.0) -> bool:
	charge = 0.0
	rest = SNIPE_REST
	laser.hide()
	var agent := player()
	var from := muzzle()
	var to := chest()
	var level := guard.get_parent() as Node3D
	Effects.muzzle_flash(level, from, guard.get("facing"), 1.6)
	agent.call("shot_from", muzzle()) if agent.has_method("shot_from") else agent.call("play_cue", "guard_fire")
	var speed := Vector2(agent.velocity.x, agent.velocity.z).length()
	var roll := draw if draw >= 0.0 else randf()
	if roll < snipe_chance(speed, bool(agent.get("cover_active"))):
		Effects.tracer(level, from, to, Color(1.0, 0.95, 0.8), 0.2)
		agent.call("receive_damage", SNIPE_DAMAGE, to - from, HitZones.Zone.TORSO)
		return true
	var past := to + (to - from).normalized() * 3.0 + Vector3(0.6, 0.2, 0.3)
	Effects.tracer(level, from, past, Color(1.0, 0.95, 0.8), 0.2)
	agent.call("play_cue", "whiz")
	return false

func rocket(delta: float) -> bool:
	var reach := muzzle().distance_to(chest())
	if rest > 0.0 or reach < ROCKET_NEAR or not in_sight(ROCKET_FAR) or (charge == 0.0 and friends_near(player().global_position, ROCKET_RADIUS)):
		charge = 0.0
		laser.hide()
		return false
	if charge == 0.0:
		guard.call("shout", "ROCKET!")
		if int(guard.get("state")) != 2:
			guard.call("enter_alert", true)
	charge += delta
	aim(charge / ROCKET_TIME)
	if charge >= ROCKET_TIME:
		charge = 0.0
		rest = ROCKET_REST
		laser.hide()
		var from := muzzle() + Vector3(0, 0.15, 0)
		var at := player().global_position + Vector3(0, 0.4, 0)
		Ordnance.send(guard.get_parent(), Ordnance.Kind.ROCKET, from, at, ROCKET_RADIUS, ROCKET_DAMAGE, player(), guard)
		Effects.muzzle_flash(guard.get_parent(), from, guard.get("facing"), 2.0)
		player().call("shot_from", muzzle()) if player().has_method("shot_from") else player().call("play_cue", "guard_fire")
	return true

func aim(share: float) -> void:
	var from := muzzle()
	var to := chest()
	if from.distance_to(to) < 0.3:
		return
	var direction := (to - from).normalized()
	var up := Vector3.UP if absf(direction.y) < 0.95 else Vector3.RIGHT
	laser.global_transform = Transform3D(Basis.looking_at(direction, up).scaled(Vector3(1, 1, from.distance_to(to))), (from + to) * 0.5)
	((laser.mesh as BoxMesh).material as StandardMaterial3D).albedo_color.a = 0.25 + 0.7 * clampf(share, 0.0, 1.0)
	laser.show()

# A grenade over the top at where he last knew the agent to be.
func lob() -> bool:
	if rest > 0.0 or not int(guard.get("state")) in [2, 3, 5]:
		return false
	var target: Vector3 = guard.get("threat") if int(guard.get("state")) == 5 else guard.get("last_seen_position")
	if not target.is_finite():
		return false
	var gap := guard.global_position.distance_to(target)
	if gap < GRENADE_NEAR or gap > GRENADE_FAR:
		return false
	if get_tree().get_nodes_in_group("ordnance").size() >= GRENADES_AT_ONCE:
		return false
	var from := guard.global_position + Vector3(0, 1.7, 0)
	var level := guard.get_parent() as Node3D
	if not arc_clear(from, target):
		rest = 1.0
		return false
	if friends_near(target, GRENADE_RADIUS):
		rest = 1.0
		return false
	rest = GRENADE_REST
	guard.call("shout", "FRAG OUT!")
	var spot := target + Vector3(randf_range(-1.2, 1.2), 0.0, randf_range(-1.2, 1.2))
	Ordnance.send(level, Ordnance.Kind.GRENADE, from, spot, GRENADE_RADIUS, GRENADE_DAMAGE, player(), guard)
	return true

# Not into the ceiling or the wall in front of him.
func arc_clear(from: Vector3, target: Vector3) -> bool:
	var level := guard.get_parent() as Node3D
	var over := from.lerp(target, 0.5) + Vector3(0, Ordnance.ARC, 0)
	return Blast.clear_line(level, from, over, player()) and Blast.clear_line(level, over, target + Vector3(0, 0.8, 0), player())

# A stun grenade at a man who has dug in, so he has to move or take it.
func flush(delta: float) -> bool:
	var state := int(guard.get("state"))
	if not state in [2, 3, 5] or player().get("cover_active") != true:
		dug = maxf(0.0, dug - delta * 2.0)
		return false
	dug += delta
	if dug < FLASH_DUG_IN or rest > 0.0:
		return false
	var level := guard.get_parent() as Node3D
	if Engine.get_physics_frames() < int(level.get_meta("flash_after", 0)):
		return false
	var target: Vector3 = guard.get("threat") if state == 5 else guard.get("last_seen_position")
	if not target.is_finite():
		return false
	var gap := guard.global_position.distance_to(target)
	var from := guard.global_position + Vector3(0, 1.7, 0)
	if gap < FLASH_NEAR or gap > FLASH_FAR or get_tree().get_nodes_in_group("ordnance").size() >= GRENADES_AT_ONCE or not arc_clear(from, target):
		return false
	rest = FLASH_REST
	dug = 0.0
	level.set_meta("flash_after", Engine.get_physics_frames() + int(FLASH_SQUAD_GAP * Engine.physics_ticks_per_second))
	guard.call("shout", "FLASH OUT!")
	var spot := target + Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.6, 0.6))
	Ordnance.send(level, Ordnance.Kind.FLASH, from, spot, FLASH_RADIUS, 0, player(), guard)
	return true
