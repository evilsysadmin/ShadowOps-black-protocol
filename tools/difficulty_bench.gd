extends "res://tests/guard_tactics_regression.gd"
## How hard are the guards, in numbers? Real guard code against a stand-in agent
## who takes damage by the game's rules and never fights back or moves. Not part
## of the gate:  godot --headless --path . res://tools/difficulty_bench.tscn

const HitZones = preload("res://scripts/hit_zones.gd")
const Catalog = preload("res://scripts/operation_catalog.gd")
const RUNS := 20
const LIMIT := 30.0
const TARGET := """extends CharacterBody3D
const HitZones = preload("res://scripts/hit_zones.gd")
var controls_enabled := true
var crouched := false
var cover_active := false
var health := 100
func blends_in() -> bool:
	return false
func eye_height() -> float:
	return 1.15 if crouched else 1.6
func play_cue(_name) -> void:
	pass
func receive_damage(amount, _from, zone) -> void:
	if zone == HitZones.Zone.HEAD:
		health = 0
		return
	health = maxi(0, health - HitZones.damage_for(zone, amount))
"""
# A cheap crew, a middling one and a professional one.
const CREWS := [["cheap (rookie)", "rookie", 0.1], ["middling (regular)", "regular", 0.5], ["professional (veteran)", "veteran", 1.0]]

func _ready() -> void:
	Guard.tactics = true
	var arena := make_arena()
	var agent := arena.get_node("Agent") as CharacterBody3D
	agent.set_script(script_from(TARGET))
	await get_tree().physics_frame
	await noticing(arena, agent)
	await dying(arena, agent)
	crews()
	get_tree().quit()

func spawn(arena: Node3D, crew: Array, tag: String, at: Vector3) -> CharacterBody3D:
	var guard := add_guard(arena, tag, crew[1], at)
	guard.grade = crew[2]
	guard.patrol_points = [at] as Array[Vector3]
	return guard

# Seconds standing in front of him before he is sure.
func noticing(arena: Node3D, agent: CharacterBody3D) -> void:
	print("NOTICE | crew | light | stance | 5 m | 10 m | 15 m (seconds to alert, - = never in 15 s)")
	var lamp := OmniLight3D.new()
	lamp.omni_range = 8.0
	arena.add_child(lamp)
	for crew in CREWS:
		for lit in [true, false]:
			for low in [false, true]:
				var cells: Array = []
				for away in [5.0, 10.0, 15.0]:
					agent.global_position = Vector3(14.0, 0.05, -8.0)
					agent.set("crouched", low)
					lamp.position = Vector3(14.0, 3.0, -8.0) if lit else Vector3(400, 3, 400)
					arena.remove_meta("light_sources")
					var guard := spawn(arena, crew, "Eye%d%s%s%s" % [int(away), crew[1], lit, low], Vector3(14.0, 0.05, -8.0 + away))
					guard.facing = Vector3.FORWARD
					guard.torch.lit = false
					await get_tree().physics_frame
					await get_tree().physics_frame
					var took := -1.0
					for i in int(15.0 / STEP):
						guard.call("advance_exposed", STEP, bool(guard.call("sees_player")))
						if guard.ever_alerted:
							took = (i + 1) * STEP
							break
					cells.append("-" if took < 0.0 else "%.1f" % took)
					guard.free()
				print("NOTICE | %s | %s | %s | %s" % [crew[0], "lit" if lit else "dark", "crouched" if low else "standing", " | ".join(cells)])
	lamp.free()
	arena.remove_meta("light_sources")

# Once they are sure: how long a man standing still in the open lasts.
func dying(arena: Node3D, agent: CharacterBody3D) -> void:
	print("DEATH | crew | guards | 5 m | 10 m | 15 m (median seconds to die; dead%% within %d s)" % int(LIMIT))
	for crew in CREWS:
		for count in [1, 2, 3]:
			var cells: Array = []
			for away in [5.0, 10.0, 15.0]:
				var times: Array = []
				var dead := 0
				for run in RUNS:
					agent.set("health", 100)
					agent.set("crouched", false)
					agent.global_position = Vector3(12.0, 0.05, -8.0)
					var guards: Array = []
					for n in count:
						var guard := spawn(arena, crew, "Gun%d%d%d%s" % [run, n, int(away), crew[1]], Vector3(12.0 + (n - (count - 1) * 0.5) * 1.6, 0.05, -8.0 + away))
						guard.rng.seed = 1000 + run * 31 + n
						guard.facing = Vector3.FORWARD
						guards.append(guard)
					await get_tree().physics_frame
					await get_tree().physics_frame
					for guard in guards:
						guard.call("enter_alert", true)
					var elapsed := 0.0
					while elapsed < LIMIT and int(agent.get("health")) > 0:
						for guard in guards:
							guard._physics_process(STEP)
						elapsed += STEP
					if int(agent.get("health")) <= 0:
						dead += 1
					times.append(elapsed)
					for guard in guards:
						guard.free()
				times.sort()
				cells.append("%.1f s (%d%%)" % [times[RUNS / 2], roundi(100.0 * dead / RUNS)])
			print("DEATH | %s | %d | %s" % [crew[0], count, " | ".join(cells)])
	await get_tree().create_timer(2.0).timeout

# Who is actually on each site.
func crews() -> void:
	for job in ["hotel", Catalog.ARCHIVE, Catalog.RELAY, Catalog.CASINO, Catalog.DOCKS, Catalog.VILLA, Catalog.NIGHT_VISIT]:
		var id: String = Catalog.HOTEL if job == "hotel" else job
		var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.map_for(id)))
		var grade := Catalog.guard_grade(id)
		var count := {"rookie": 0, "regular": 0, "veteran": 0, "sergeant": 0}
		for entry: Dictionary in map.get("guards", []):
			count[Rank.rank_for(str(entry["name"]), grade, str(entry.get("kind", "patrol")), str(entry.get("rank", "")))] += 1
		print("CREW | %s | grade %.2f | %s" % [id, grade, count])
