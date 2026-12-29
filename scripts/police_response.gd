extends Node3D
const Typography = preload("res://scripts/typography.gd")
const CarDressing = preload("res://scripts/car_dressing.gd")
# Make enough of a mess where somebody knows about it and the police are called.
# The security terminal can cut the call while it is still being made; once the
# cars pull up, officers come looking for the agent and do not stop. Shoot them
# down and something worse is sent: SWAT, after SWAT the army, and after the
# army more of it, with heavier weapons each time, for as long as he stays.

const FieldHud = preload("res://scripts/field_hud_style.gd")
const SoundSynth = preload("res://scripts/sound_synth.gd")
const LevelMap = preload("res://scripts/level_map.gd")
const NavGrid = preload("res://scripts/nav_grid.gd")
const SceneGroups = preload("res://scripts/scene_groups.gd")
const Kinds = preload("res://scripts/material_kinds.gd")

enum Call { NONE, DIALLING, ON_SITE }

# How bad things must get: a dead civilian is enough on its own, guards and
# gunfire add up.
const MESS_LIMIT := 3.0
# The alarm company is quick; with its line cut somebody has to find a phone.
const DELAY := 35.0
const PHONE_DELAY := 60.0
const CARS := 2
# How near to him a vehicle may pull up, and how near if he would watch it appear.
const CLOSEST_PARKING := 9.0
const IN_VIEW_PARKING := 18.0
# How far round a car to look for what it would cut off.
const PARKING_LOOK := 4.0
const OFFICERS_PER_CAR := 2
# What each kind of response arrives in, and how many it brings.
const WAVES := {
	"police": {"vehicles": CARS, "each": OFFICERS_PER_CAR, "label": "Officer", "title": "POLICE", "radio": "AGENT / Police. They are not here to talk."},
	"swat": {"vehicles": 1, "each": 4, "label": "Swat", "title": "SWAT", "radio": "AGENT / SWAT. Armour and automatics. Do not trade shots."},
	"soldier": {"vehicles": 2, "each": 3, "label": "Soldier", "title": "ARMY", "radio": "AGENT / That is the army. Get out. Now."},
	"surge": {"vehicles": 2, "title": "REINFORCEMENTS"},
}
# The army's later waves, each worse than the one before; the last one repeats.
const SURGES := [
	{"crew": ["soldier", "gunner", "soldier", "sniper", "soldier"], "radio": "AGENT / More trucks. Machine guns, and a marksman. Watch for the red line."},
	{"crew": ["juggernaut", "gunner", "rocketeer", "soldier", "sniper", "soldier"], "radio": "AGENT / They brought rockets. Do not stand still."},
	{"crew": ["juggernaut", "rocketeer", "gunner", "sniper", "juggernaut", "gunner", "rocketeer", "sniper"], "radio": "AGENT / That is everything they have, and they will keep sending it."},
]
# Response officers standing at once, and fallen ones kept before the far ones
# are cleared away: an endless war must not grind the frame rate down.
const MAX_ALIVE := 14
const MAX_FALLEN := 30
const CLEAR_BEYOND := 18.0
# Losing this many of one kind brings the next, after this long.
const ESCALATION := {
	"police": {"losses": 2, "next": "swat", "delay": 20.0},
	"swat": {"losses": 3, "next": "soldier", "delay": 25.0},
	"soldier": {"losses": 3, "next": "surge", "delay": 20.0},
	"surge": {"losses": 4, "next": "surge", "delay": 18.0},
}
# How often the officers are told roughly where he is, and how rough that is.
const HUNT_EVERY := 6.0
const HUNT_ERROR := 6.0
const SIREN_SECONDS := 9.0
const FLASH_HZ := 2.2

# The police only come for what somebody knows about: a body found, a shot
# somebody heard, a witness. What nobody saw or heard never happened. Where
# security carry batons, one of them also has to get his phone out and call.
const RETRY_SECONDS := 4.0
const CALLER_STANDS_OFF := 4.0

var caller: Node
var retry_wait := 0.0

var mission: Node
var player: CharacterBody3D
var state: Call = Call.NONE
var countdown := 0.0
# The mess already answered for: a cut call is only made again if it gets worse.
var forgiven := -1.0
var check_clock := 0.0
var hunt_clock := 0.0
var clock := 0.0
# The heaviest response on site, and the one on its way ("" when none is).
var tier := "police"
var inbound := ""
var inbound_left := 0.0
var officers: Array[CharacterBody3D] = []
# Who came in the latest wave, how many surges there have been and how many
# officers have ever been sent (for their names).
var latest: Array = []
var surges := 0
var deployed := 0
var cars: Array[Node3D] = []
var banner: Label
var siren: AudioStreamPlayer3D
var siren_left := 0.0
var red: StandardMaterial3D
var blue: StandardMaterial3D
var red_glow: StandardMaterial3D
var blue_glow: StandardMaterial3D

func setup(owner_mission: Node, agent: CharacterBody3D, hud: CanvasLayer) -> void:
	mission = owner_mission
	player = agent
	banner = Label.new()
	FieldHud.dress(banner, 14, Color(0.62, 0.76, 1.0), true)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner.offset_left = -230
	banner.offset_right = 230
	banner.offset_top = 52
	banner.offset_bottom = 76
	if TouchControls.active:
		banner.offset_top = 134
		banner.offset_bottom = 164
	banner.hide()

func level() -> Node3D:
	return mission.get_parent() as Node3D

# The road in: the way out of most sites, but not of one that is left by sea.
func way_in() -> Vector3:
	var arrival: Vector3 = mission.get("arrival_point")
	return arrival if arrival.is_finite() else mission.get("exit_point")

# How far the authorities got: 0 nobody came, 1 police, 2 SWAT, 3 the army.
func reached() -> int:
	match state:
		Call.NONE:
			return 0
		Call.DIALLING:
			return 1
	return int({"police": 1, "swat": 2}.get(tier, 3))

func mess() -> float:
	var total := 0.0
	for person in get_tree().get_nodes_in_group("civilians"):
		# The man the job was on is not collateral damage.
		if level().is_ancestor_of(person) and int(person.get("health")) <= 0 and not person.is_in_group("targets"):
			total += MESS_LIMIT
	for member in mission.call("security_roster"):
		if int(member.get("health")) <= 0 and not member.has_meta("reinforcement"):
			# Shooting a man who had no gun brings them twice as fast.
			total += 2.0 if member.get("baton") == true and bool(member.call("killed")) else 1.0
	var combat: Node = player.get("combat")
	if is_instance_valid(combat):
		total += float(combat.get("shots_fired")) * 0.25
	return total

func _physics_process(delta: float) -> void:
	if mission == null or not is_instance_valid(player):
		return
	if not bool(player.get("controls_enabled")):
		if siren != null:
			siren.stop()
		return
	clock += delta
	match state:
		Call.NONE:
			check_clock -= delta
			retry_wait -= delta
			if caller != null:
				watch_caller()
			elif check_clock <= 0.0:
				check_clock = 0.5
				var now := mess()
				if mission.get("stood_down") == true or now <= forgiven:
					return
				if phones_needed():
					if known() and retry_wait <= 0.0:
						find_caller()
				elif mission.get("body_found") == true or (mission.get("alert_announced") == true and now >= MESS_LIMIT and known()):
					dial()
		Call.DIALLING:
			countdown = maxf(0.0, countdown - delta)
			banner.text = "POLICE CALLED  ·  %d:%02d" % [int(ceil(countdown)) / 60, int(ceil(countdown)) % 60]
			if countdown <= 0.0:
				arrive()
		Call.ON_SITE:
			advance_on_site(delta)

func dial() -> void:
	var alarm: Node = mission.get("alarm")
	var automatic: bool = is_instance_valid(alarm) and alarm.call("armed")
	# A wired line does not care about a jammer; a telephone does.
	if not automatic and mission.has_method("jammed") and bool(mission.call("jammed")):
		return
	state = Call.DIALLING
	countdown = DELAY if automatic else PHONE_DELAY
	banner.show()
	mission.call("show_radio", "DISPATCH / Site is calling the police." + (" The security terminal can cut the line." if automatic else ""))

func phones_needed() -> bool:
	return mission.call("security_roster").any(func(man: Node) -> bool: return man.get("baton") == true)

# Has anybody alive heard or seen something worth ringing about?
func known() -> bool:
	if mission.get("body_found") == true or mission.get("witnessed") == true:
		return true
	return mission.call("security_roster").any(knows)

func knows(member: Node) -> bool:
	return int(member.get("health")) > 0 and member.get("knows_gunfire") == true

# The furthest man from him who knows, and is still fit, does the phoning.
func find_caller() -> bool:
	var all_know: bool = mission.get("body_found") == true or mission.get("witnessed") == true
	var best: Node
	var gap := CALLER_STANDS_OFF
	for member in mission.call("security_roster"):
		if int(member.get("health")) <= 0 or member.get("surrendered") == true or member.has_meta("reinforcement") or not (all_know or knows(member)):
			continue
		var away: float = (member as Node3D).global_position.distance_to(player.global_position)
		if away > gap:
			best = member
			gap = away
	if best == null:
		return false
	caller = best
	caller.call("start_phone")
	banner.show()
	mission.call("show_radio", "AGENT / One of them has his phone out. Stop him.")
	return true

func watch_caller() -> void:
	if is_instance_valid(caller) and float(caller.get("phoning")) > 0.0:
		banner.text = "SOMEBODY IS PHONING THE POLICE  ·  %d" % int(ceil(float(caller.get("phoning"))))
		return
	caller = null
	retry_wait = RETRY_SECONDS
	banner.hide()

# The call got through.
func phoned() -> void:
	caller = null
	if state != Call.NONE:
		return
	state = Call.DIALLING
	countdown = PHONE_DELAY
	banner.show()
	mission.call("show_radio", "DISPATCH / Call received. Police on the way.")

# A guard asks for them by radio, whatever the mess amounts to.
func summon() -> void:
	if state == Call.NONE:
		dial()

# The line goes dead before the call gets through.
func cancel() -> bool:
	if state != Call.DIALLING:
		return false
	state = Call.NONE
	forgiven = mess()
	banner.hide()
	return true

func arrive() -> void:
	state = Call.ON_SITE
	hunt_clock = 0.0
	build_materials()
	send_wave("police")

# One response team: its vehicles pull up and whoever was in them spreads out.
func send_wave(kind: String) -> void:
	var wave: Dictionary = WAVES[kind]
	tier = kind
	inbound = ""
	var crew: Array = []
	var radio: String = wave.get("radio", "")
	if kind == "surge":
		var step: Dictionary = SURGES[mini(surges, SURGES.size() - 1)]
		surges += 1
		crew = step["crew"].duplicate()
		radio = step["radio"]
		crew = crew.slice(0, maxi(0, MAX_ALIVE - standing().size()))
		banner.text = "REINFORCEMENTS ON SITE  ·  WAVE %d" % surges
	else:
		for i in int(wave["vehicles"]) * int(wave["each"]):
			crew.append(kind)
		banner.text = wave["title"] + " ON SITE"
	banner.show()
	clear_fallen()
	latest = []
	if crew.is_empty():
		return
	var navigator = NavGrid.for_level(level())
	var spots := parking_spots(navigator, int(wave["vehicles"]))
	var arrived: Array[Node3D] = []
	var vehicle_kind := "soldier" if kind == "surge" else kind
	for spot in spots:
		var vehicle := build_car(spot["at"], spot["yaw"], vehicle_kind)
		cars.append(vehicle)
		arrived.append(vehicle)
		navigator.call("block", spot["at"], car_half(spot["yaw"]))
	# No room left to park: they come on foot past the vehicles already here.
	if arrived.is_empty():
		arrived.assign(cars.slice(maxi(0, cars.size() - int(wave["vehicles"]))))
	var entry: Vector3 = arrived[0].global_position if not arrived.is_empty() else way_in()
	for i in crew.size():
		var beside: Vector3 = entry + Vector3(float(i) * 0.8 - 1.6, 0, 0)
		if not arrived.is_empty():
			var car := arrived[i % arrived.size()]
			var row := i / arrived.size()
			beside = car.global_position + car.global_transform.basis.x * (1.7 if row % 2 == 0 else -1.7) + car.global_transform.basis.z * (float(row / 2) * 1.4 - 0.4)
		var sort := str(crew[i])
		var officer := deploy(navigator, beside, sort, "%s%d" % [wave.get("label", sort.capitalize()), deployed])
		deployed += 1
		officers.append(officer)
		latest.append(officer)
	if vehicle_kind != "soldier":
		sound_siren(entry)
	mission.call("show_radio", radio)
	mission.call("record_security_alert")

func standing() -> Array:
	return officers.filter(func(officer): return is_instance_valid(officer) and int(officer.get("health")) > 0)

# The longest-dead officers, well away from the agent, are taken off the field.
func clear_fallen() -> void:
	var fallen := officers.filter(func(officer): return is_instance_valid(officer) and int(officer.get("health")) <= 0)
	var extra := fallen.size() - MAX_FALLEN
	for officer in fallen:
		if extra <= 0:
			return
		if officer.global_position.distance_to(player.global_position) > CLEAR_BEYOND:
			officers.erase(officer)
			officer.queue_free()
			extra -= 1

func sound_siren(at: Vector3) -> void:
	if siren == null:
		siren = AudioStreamPlayer3D.new()
		var loop := SoundSynth.stream("police_siren").duplicate() as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_end = loop.data.size() / 2
		siren.stream = loop
		siren.unit_size = 18.0
		siren.volume_db = -9.0
		add_child(siren)
		GameSettings.add_siren(siren)
	siren.global_position = at + Vector3(0, 1.6, 0)
	siren.play()
	siren_left = SIREN_SECONDS

# Officers of one kind that have been put down.
func losses(kind: String) -> int:
	return officers.filter(func(officer): return is_instance_valid(officer) and officer.get("kind") == kind and int(officer.get("health")) <= 0).size()

# Enough of the latest response is down for something worse to be sent. From the
# army on, a squad that has been thinned to nothing is replaced whatever it lost.
func beaten() -> bool:
	if not ESCALATION.has(tier):
		return false
	if tier in ["police", "swat"]:
		return losses(tier) >= int(ESCALATION[tier]["losses"])
	var down := latest.filter(func(officer): return not is_instance_valid(officer) or int(officer.get("health")) <= 0).size()
	return down >= mini(int(ESCALATION[tier]["losses"]), maxi(1, latest.size())) or standing().size() <= 2

func escalate(delta: float) -> void:
	if inbound == "":
		if not beaten():
			return
		inbound = ESCALATION[tier]["next"]
		inbound_left = ESCALATION[tier]["delay"]
		var sending: String = {"swat": "in the SWAT team", "soldier": "for the army", "surge": "everything they have"}[inbound]
		mission.call("show_radio", "DISPATCH / Officers down. Sending %s." % sending)
		return
	inbound_left = maxf(0.0, inbound_left - delta)
	banner.text = "%s INBOUND  ·  0:%02d" % [WAVES[inbound]["title"], int(ceil(inbound_left))]
	if inbound_left <= 0.0:
		send_wave(inbound)

func deploy(navigator, near: Vector3, kind: String, label: String) -> CharacterBody3D:
	var at := standing_room(navigator, near)
	var officer := LevelMap.guard({"name": label, "kind": kind, "rank": "" if kind == "police" else "veteran", "at": [at.x, 0.05, at.z], "patrol": [[at.x, at.z], [at.x, at.z + 1.0]]})
	officer.set_meta("reinforcement", true)
	level().add_child(officer)
	# Public money: whatever the site pays its own guards, these can shoot.
	if kind != "police":
		officer.set("grade", 1.0)
	officer.set("ever_alerted", true)
	officer.call("investigate_alarm", player.global_position)
	officer.call("speak", "startle")
	return officer

# A spot by "near" that leads somewhere: not the gap between a truck and a wall.
func standing_room(navigator, near: Vector3) -> Vector3:
	var home: Vector2i = navigator.free_cell(player.global_position)
	for reach: float in [0.0, 1.5, 3.0, 4.5]:
		for step in (1 if reach == 0.0 else 8):
			var angle := TAU * float(step) / 8.0
			var cell: Vector2i = navigator.free_cell(near + Vector3(cos(angle), 0.0, sin(angle)) * reach)
			if cell == NavGrid.NONE or (home != NavGrid.NONE and not navigator.joined(home, cell)) or not leads_away(navigator, cell):
				continue
			var point: Vector2 = navigator.grid.get_point_position(cell)
			return Vector3(point.x, 0.0, point.y)
	return near

# Flood a little way out: a pocket runs out of floor before it has gone far.
# (The grid is not relabelled when a car parks, so the labels cannot say.)
static func leads_away(navigator, start: Vector2i, enough := 320) -> bool:
	var seen := {start: true}
	var open: Array[Vector2i] = [start]
	while not open.is_empty() and seen.size() < enough:
		var at: Vector2i = open.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := at + step
			if not seen.has(next) and navigator.grid.is_in_boundsv(next) and not navigator.grid.is_point_solid(next):
				seen[next] = true
				open.append(next)
	return seen.size() >= enough

func advance_on_site(delta: float) -> void:
	if siren_left > 0.0:
		siren_left -= delta
		if siren_left <= 0.0:
			siren.stop()
	var beat := sin(clock * TAU * FLASH_HZ)
	red.emission_energy_multiplier = 3.5 if beat > 0.0 else 0.2
	blue.emission_energy_multiplier = 3.5 if beat <= 0.0 else 0.2
	red_glow.albedo_color.a = 0.45 if beat > 0.0 else 0.0
	blue_glow.albedo_color.a = 0.45 if beat <= 0.0 else 0.0
	escalate(delta)
	hunt_clock -= delta
	if hunt_clock > 0.0:
		return
	hunt_clock = HUNT_EVERY
	for officer in officers:
		if not is_instance_valid(officer) or int(officer.get("health")) <= 0:
			continue
		# Word of where he was last seen: their beat moves with it.
		var near := player.global_position + Vector3(randf_range(-HUNT_ERROR, HUNT_ERROR), 0, randf_range(-HUNT_ERROR, HUNT_ERROR))
		var other := player.global_position + Vector3(randf_range(-HUNT_ERROR, HUNT_ERROR), 0, randf_range(-HUNT_ERROR, HUNT_ERROR))
		var beat_points: Array[Vector3] = [Vector3(near.x, 0, near.z), Vector3(other.x, 0, other.z)]
		officer.set("patrol_points", beat_points)
		officer.set("waypoint", 0)
		officer.set("scene_remaining", 0.0)

static func car_half(yaw: float) -> Vector2:
	var along := absf(cos(yaw))
	return Vector2(2.3, 1.05).lerp(Vector2(1.05, 2.3), along)

# Open-sky ground with room for a car, as near the way in as there is.
func parking_spots(navigator, wanted: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var space := get_world_3d().direct_space_state
	var origin := way_in()
	origin.y = 0.0
	var home: Vector2i = navigator.free_cell(player.global_position)
	# The floor as it was, to put back: the chosen spots are only tried on here.
	var tried: Array[Dictionary] = []
	var keep: Array[Vector2i] = [home, navigator.free_cell(mission.get("exit_point"))]
	# Nobody should pop into existence in front of him: first out of his sight or
	# well away, and only if the site has no such room, anywhere not on top of him.
	for careful in [true, false]:
		for ring in range(2, 24):
			for step in 24:
				if found.size() >= wanted:
					unpark(navigator, tried)
					return found
				var angle := TAU * float(step) / 24.0
				var at := origin + Vector3(sin(angle), 0, cos(angle)) * float(ring) * 1.5
				var apart := Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length()
				if apart < CLOSEST_PARKING or (careful and apart < IN_VIEW_PARKING and in_view(space, at)):
					continue
				if found.any(func(other): return other["at"].distance_to(at) < 6.0) or cars.any(func(other): return other.global_position.distance_to(at) < 6.0):
					continue
				var cell: Vector2i = navigator.free_cell(at)
				if cell == NavGrid.NONE or (home != NavGrid.NONE and not navigator.joined(home, cell)):
					continue
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.6, 0), at + Vector3(0, 9.0, 0))).is_empty():
					continue
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.6, 0), at + Vector3(0, -0.6, 0))).is_empty():
					continue
				for yaw in [0.0, PI * 0.5]:
					var half := car_half(yaw)
					var room := PhysicsShapeQueryParameters3D.new()
					var shape := BoxShape3D.new()
					shape.size = Vector3(half.x * 2.0 + 0.4, 1.4, half.y * 2.0 + 0.4)
					room.shape = shape
					room.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 1.0, 0))
					if space.intersect_shape(room, 1).is_empty() and park_leaving_a_way(navigator, at, half, keep, tried):
						found.append({"at": at, "yaw": yaw})
						break
	unpark(navigator, tried)
	return found

# Blocks the floor under a car there, unless that would cut apart floor that was
# one stretch (the only lane, a doorway, the way out). False leaves it as it was.
func park_leaving_a_way(navigator, at: Vector3, half: Vector2, keep: Array[Vector2i], tried: Array[Dictionary]) -> bool:
	var grid: AStarGrid2D = navigator.grid
	var reach := half + Vector2(PARKING_LOOK, PARKING_LOOK)
	var spacing := grid.cell_size.x
	var from := Vector2i(floori((at.x - reach.x - grid.offset.x) / spacing), floori((at.z - reach.y - grid.offset.y) / spacing))
	var to := Vector2i(floori((at.x + reach.x - grid.offset.x) / spacing), floori((at.z + reach.y - grid.offset.y) / spacing))
	var window := Rect2i(from, to - from + Vector2i.ONE).intersection(grid.region)
	var was := {}
	for x in range(window.position.x, window.end.x):
		for y in range(window.position.y, window.end.y):
			was[Vector2i(x, y)] = grid.is_point_solid(Vector2i(x, y))
	var before := stretches(grid, window)
	navigator.block(at, half)
	var after := stretches(grid, window)
	# Every stretch that reaches the edge of the window, or holds him or the way
	# out, must still be a single one.
	var became := {}
	for cell: Vector2i in before:
		var edge: bool = cell.x == window.position.x or cell.y == window.position.y or cell.x == window.end.x - 1 or cell.y == window.end.y - 1
		if not edge and not cell in keep:
			continue
		var cut: bool = not after.has(cell) and cell in keep
		if after.has(cell):
			cut = became.get_or_add(before[cell], after[cell]) != after[cell]
		if cut:
			unpark(navigator, [was])
			return false
	tried.append(was)
	return true

# Cell -> number of the stretch of free floor it is on, looking only inside the window.
static func stretches(grid: AStarGrid2D, window: Rect2i) -> Dictionary:
	var number := {}
	var count := 0
	for x in range(window.position.x, window.end.x):
		for y in range(window.position.y, window.end.y):
			var first := Vector2i(x, y)
			if number.has(first) or grid.is_point_solid(first):
				continue
			count += 1
			number[first] = count
			var open: Array[Vector2i] = [first]
			while not open.is_empty():
				var here: Vector2i = open.pop_back()
				for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var next := here + step
					if window.has_point(next) and not number.has(next) and not grid.is_point_solid(next):
						number[next] = count
						open.append(next)
	return number

static func unpark(navigator, tried: Array) -> void:
	for i in range(tried.size() - 1, -1, -1):
		var was: Dictionary = tried[i]
		for cell: Vector2i in was:
			navigator.grid.set_point_solid(cell, was[cell])

# Whether he could see the vehicle, or whoever steps out beside it.
func in_view(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	for offset: Vector3 in [Vector3.ZERO, Vector3(2.0, 0, 0), Vector3(-2.0, 0, 0), Vector3(0, 0, 2.0), Vector3(0, 0, -2.0)]:
		var query := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0, 1.5, 0), at + offset + Vector3(0, 1.5, 0))
		query.exclude = [player.get_rid()]
		query.collision_mask = 1
		if space.intersect_ray(query).is_empty():
			return true
	return false

func build_materials() -> void:
	red = glow_paint(Color(1.0, 0.08, 0.05))
	blue = glow_paint(Color(0.10, 0.30, 1.0))
	red_glow = pool_paint(Color(1.0, 0.12, 0.08))
	blue_glow = pool_paint(Color(0.12, 0.32, 1.0))

func paint(colour: Color, rough := 0.35, metal := 0.2) -> StandardMaterial3D:
	var material := Kinds.standard()
	material.albedo_color = colour
	material.roughness = rough
	material.metallic = metal
	return material

func glow_paint(colour: Color) -> StandardMaterial3D:
	var material := paint(colour)
	material.emission_enabled = true
	material.emission = colour
	return material

# The wash of the light bar on the ground, painted rather than lit.
func pool_paint(colour: Color) -> StandardMaterial3D:
	var fall := Gradient.new()
	fall.set_color(0, Color(colour, 1.0))
	fall.set_color(1, Color(colour, 0.0))
	var disc := GradientTexture2D.new()
	disc.gradient = fall
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	var material := Kinds.flat()
	material.albedo_texture = disc
	material.albedo_color = Color(1, 1, 1, 0.0)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = true
	return material

func part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position = at
	piece.material_override = material
	parent.add_child(piece)
	return piece

func slab(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return part(parent, shape, at, material)

# A modelled body from assets/vehicles, finished in the given materials.
func model(car: Node3D, name: String, finishes: Dictionary) -> void:
	for piece: Array in CarDressing.pieces(name):
		part(car, piece[1], Vector3.ZERO, finishes[piece[0]])

# Patrol car, SWAT van or army truck, long axis along its own Z.
func build_car(at: Vector3, yaw: float, kind := "police") -> Node3D:
	var car := Node3D.new()
	car.name = "Response%d" % cars.size()
	add_child(car)
	car.global_position = at
	car.rotation.y = yaw
	var black := paint(Color(0.035, 0.04, 0.055), 0.22, 0.5)
	var white := paint(Color(0.82, 0.84, 0.86), 0.25, 0.2)
	var olive := paint(Color(0.15, 0.18, 0.10), 0.7, 0.1)
	var glass := paint(Color(0.06, 0.09, 0.12), 0.08, 0.7)
	var rubber := paint(Color(0.02, 0.02, 0.022), 0.9, 0.0)
	var chrome := paint(Color(0.55, 0.57, 0.6), 0.25, 0.9)
	var wheel := 0.36
	var height := 1.35
	var lamp := glow_paint(Color(1.0, 0.94, 0.80))
	lamp.emission_energy_multiplier = 2.0
	var tail := glow_paint(Color(0.9, 0.05, 0.03))
	match kind:
		"police":
			model(car, "police", {"paint": white, "tyre": black, "glass": glass, "trim": chrome, "headlight": lamp, "tail": tail, "beacon_white": red, "beacon_blue": blue})
			lettering(car, "POLICE", 0.975, 0.66, 0.02, Color(0.04, 0.07, 0.22))
			ground_wash(car)
		"swat":
			height = 2.0
			model(car, "van", {"paint": black, "tyre": rubber, "glass": glass, "trim": chrome, "headlight": lamp, "tail": tail})
			lettering(car, "SWAT", 1.07, 1.40, 0.85, Color(0.90, 0.92, 0.95))
			light_bar(car, 2.17)
		"soldier":
			height = 2.3
			wheel = 0.50
			var canvas := paint(Color(0.20, 0.21, 0.13), 0.95, 0.0)
			slab(car, Vector3(2.06, 0.30, 4.50), Vector3(0, 0.78, 0), olive)
			slab(car, Vector3(2.00, 1.10, 1.30), Vector3(0, 1.45, -1.45), olive)
			slab(car, Vector3(1.90, 0.45, 0.10), Vector3(0, 1.70, -2.11), glass)
			slab(car, Vector3(2.04, 0.45, 2.90), Vector3(0, 1.14, 0.75), olive)
			slab(car, Vector3(1.96, 0.95, 2.80), Vector3(0, 1.83, 0.75), canvas)
			for rib in [-0.55, 0.35, 1.25, 2.10]:
				slab(car, Vector3(2.00, 0.99, 0.07), Vector3(0, 1.84, rib), olive)
	# The truck is still put together here; the others bring their own wheels and lamps.
	if kind == "soldier":
		for side in [-1.0, 1.0]:
			for end in [-1.45, 1.45]:
				var tyre := CylinderMesh.new()
				tyre.top_radius = wheel
				tyre.bottom_radius = wheel
				tyre.height = 0.30
				part(car, tyre, Vector3(side * 0.90, wheel, end), rubber).rotation.z = PI * 0.5
				var hub := CylinderMesh.new()
				hub.top_radius = wheel * 0.47
				hub.bottom_radius = wheel * 0.47
				hub.height = 0.32
				part(car, hub, Vector3(side * 0.905, wheel, end), olive if kind == "soldier" else chrome).rotation.z = PI * 0.5
		for side in [-0.66, 0.66]:
			slab(car, Vector3(0.34, 0.12, 0.04), Vector3(side, 0.66, -2.26), lamp)
			slab(car, Vector3(0.34, 0.10, 0.04), Vector3(side, 0.70, 2.26), tail)
	# Solid: it stops bullets and can be hidden behind.
	var bulk := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.96, height, 4.42)
	collider.shape = shape
	collider.position.y = height * 0.5 + 0.05
	bulk.add_child(collider)
	car.add_child(bulk)
	return car

func lettering(car: Node3D, text: String, out: float, up: float, along: float, colour: Color) -> void:
	for side in [-1.0, 1.0]:
		var word := Label3D.new()
		word.text = text
		word.font_size = 72
		word.font = Typography.HEADING
		word.outline_size = 0
		word.pixel_size = 0.0034
		word.modulate = colour
		word.position = Vector3(side * out, up, along)
		word.rotation.y = side * PI * 0.5
		car.add_child(word)

func ground_wash(car: Node3D) -> void:
	for wash in [[-1.6, red_glow], [1.6, blue_glow]]:
		var quad := QuadMesh.new()
		quad.size = Vector2(6.5, 6.5)
		var pool := part(car, quad, Vector3(wash[0], 0.04, 0), wash[1])
		pool.rotation.x = -PI * 0.5
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Red and blue on the roof, with their wash painted on the ground.
func light_bar(car: Node3D, up: float) -> void:
	slab(car, Vector3(1.20, 0.05, 0.30), Vector3(0, up, 0.20), paint(Color(0.035, 0.04, 0.055)))
	slab(car, Vector3(0.52, 0.13, 0.26), Vector3(-0.34, up + 0.08, 0.20), red)
	slab(car, Vector3(0.52, 0.13, 0.26), Vector3(0.34, up + 0.08, 0.20), blue)
	ground_wash(car)
