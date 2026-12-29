extends RefCounted
# An explosion: hurts whoever has a clear line to it, the agent and the guards
# alike, and puts on a show. Walls stop it.

const Effects = preload("res://scripts/effects.gd")
const SoundSynth = preload("res://scripts/sound_synth.gd")
const HitZones = preload("res://scripts/hit_zones.gd")
const Breakables = preload("res://scripts/breakables.gd")

# Share of the full damage left at the rim.
const RIM := 0.2
# What the centre of a blast does to a guard caught in it.
const GUARD_DAMAGE := 8
# The agent's own launcher: enough for anything on two legs at the centre.
const PLAYER_ROCKET_DAMAGE := 14

static func damage_at(distance: float, radius: float, damage: int) -> int:
	if distance > radius:
		return 0
	return maxi(1, roundi(float(damage) * lerpf(1.0, RIM, clampf(distance / radius, 0.0, 1.0))))

# Bodies do not shield each other: only the level does.
static func clear_line(level: Node3D, from: Vector3, to: Vector3, player: CollisionObject3D = null) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var skip: Array[RID] = []
	if is_instance_valid(player):
		skip.append(player.get_rid())
	for group in ["field_security", "civilians"]:
		for body in level.get_tree().get_nodes_in_group(group):
			if body is CollisionObject3D:
				skip.append((body as CollisionObject3D).get_rid())
	query.exclude = skip
	return level.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

static func detonate(level: Node3D, at: Vector3, radius: float, damage: int, player: CharacterBody3D, by_player := false) -> void:
	if level == null or not level.is_inside_tree():
		return
	var source := at + Vector3(0, 0.45, 0)
	if is_instance_valid(player):
		var chest := player.global_position + Vector3(0, float(player.call("eye_height")) * 0.6, 0)
		var distance := Vector2(chest.x - at.x, chest.z - at.z).length()
		if absf(player.global_position.y - at.y) < 2.5 and distance <= radius and clear_line(level, source, chest, player):
			player.call("receive_damage", damage_at(distance, radius, damage), chest - at, HitZones.Zone.TORSO)
		if distance <= radius * 2.5:
			player.call("play_cue", "whiz")
	# Bystanders are only ever caught by what the agent fires: that is on him.
	var caught: Array = level.get_tree().get_nodes_in_group("field_security")
	if by_player:
		caught.append_array(level.get_tree().get_nodes_in_group("civilians"))
	for member in caught:
		var body := member as Node3D
		if not level.is_ancestor_of(body) or int(body.get("health")) <= 0:
			continue
		var gap := body.global_position.distance_to(at)
		if gap <= radius and clear_line(level, source, body.global_position + Vector3(0, 1.0, 0), player):
			body.call("receive_hit_from", damage_at(gap, radius, PLAYER_ROCKET_DAMAGE if by_player else GUARD_DAMAGE), body.global_position - at)
	Breakables.blast(level, at, radius)
	show_blast(level, at, radius)

static func show_blast(level: Node3D, at: Vector3, radius: float) -> void:
	var heart := at + Vector3(0, 0.35, 0)
	Effects.burst(level, heart, Color(1.0, 0.62, 0.22, 1.0), 36, radius * 2.0, 0.42, 0.20, -3.0, Vector3.UP, 180.0, true, 0.35)
	Effects.burst(level, heart, Color(0.16, 0.15, 0.14, 0.75), 22, 2.2, 1.5, 0.34, 0.8, Vector3.UP, 85.0, false, 0.5)
	Effects.sparks(level, heart, Vector3.UP)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.66, 0.30)
	flash.light_energy = 7.0
	flash.omni_range = radius * 2.2
	flash.position = level.to_local(heart + Vector3(0, 0.6, 0))
	level.add_child(flash)
	var fade := flash.create_tween()
	fade.tween_property(flash, "light_energy", 0.0, 0.4)
	fade.tween_callback(flash.queue_free)
	var boom := AudioStreamPlayer3D.new()
	boom.stream = SoundSynth.stream("explosion")
	boom.unit_size = 24.0
	boom.volume_db = 2.0
	boom.position = level.to_local(heart)
	level.add_child(boom)
	boom.finished.connect(boom.queue_free)
	boom.play()

# A stun grenade: no wounds. Whoever has it in sight is blinded, and the men
# coming for him take their chance.
static func dazzle(level: Node3D, at: Vector3, radius: float, player: CharacterBody3D) -> void:
	if level == null or not level.is_inside_tree():
		return
	var source := at + Vector3(0, 0.45, 0)
	if is_instance_valid(player):
		var eyes := player.global_position + Vector3(0, float(player.call("eye_height")), 0)
		var distance := player.global_position.distance_to(at)
		if distance <= radius and clear_line(level, source, eyes, player):
			player.call("dazzle", lerpf(1.0, 0.5, clampf(distance / radius, 0.0, 1.0)), at)
	for member in level.get_tree().get_nodes_in_group("field_security"):
		if level.is_ancestor_of(member) and member.has_method("rush"):
			member.call("rush")
	var heart := at + Vector3(0, 0.35, 0)
	Effects.burst(level, heart, Color(0.95, 0.97, 1.0, 1.0), 28, 7.0, 0.3, 0.12, -2.0, Vector3.UP, 180.0, true, 0.2)
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.92, 0.95, 1.0)
	flash.light_energy = 16.0
	flash.omni_range = radius * 2.4
	flash.position = level.to_local(heart + Vector3(0, 0.6, 0))
	level.add_child(flash)
	var fade := flash.create_tween()
	fade.tween_property(flash, "light_energy", 0.0, 0.3)
	fade.tween_callback(flash.queue_free)
	var bang := AudioStreamPlayer3D.new()
	bang.stream = SoundSynth.stream("explosion")
	bang.pitch_scale = 1.8
	bang.unit_size = 20.0
	bang.position = level.to_local(heart)
	level.add_child(bang)
	bang.finished.connect(bang.queue_free)
	bang.play()
