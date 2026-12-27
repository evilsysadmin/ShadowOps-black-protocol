extends Control

# A floor plan of an operation for the briefing, read straight from the same
# map and tile files the level is built from, so it can never disagree with
# the level and costs no scene. It shows walls and furniture, the way in and
# nothing about where the guards stand.

const LevelMap = preload("res://scripts/level_map.gd")
const FieldHud = preload("res://scripts/field_hud_style.gd")
const FLOOR := Color(0.075, 0.115, 0.135)
const WALL := Color(0.24, 0.36, 0.40)
const MARGIN := 10.0
const DOOR_HEIGHT := 3.0

var floors: Array[Rect2] = []
var solids: Array[Rect2] = []
var bounds := Rect2()
var entry := Vector2.INF
var caption := ""
# Tip-off markers: {"at": Vector2, "label": String, "main": bool}. Empty without intel.
var marks: Array = []

# What a person walks into, as floor-plan rectangles: [floors, solids].
static func footprints(map: Dictionary, library: Dictionary) -> Array:
	var floors_found: Array[Rect2] = []
	var solids_found: Array[Rect2] = []
	var tiles: Dictionary = library.get("tiles", {})
	for entry_data in map.get("arrival", []) + map.get("place", []):
		var repeat: Dictionary = entry_data.get("repeat", {"count": 1, "step": [0, 0, 0]})
		var sides := [1.0, -1.0] if entry_data.get("mirror_x", false) else [1.0]
		for i in range(int(repeat["count"])):
			var origin := LevelMap.vec(entry_data["at"]) + LevelMap.vec(repeat["step"]) * float(i)
			for side in sides:
				if entry_data.has("tile"):
					for part in tiles.get(entry_data["tile"], []):
						collect(part, origin + LevelMap.vec(part["at"]), side, floors_found, solids_found)
				else:
					collect(entry_data, origin, side, floors_found, solids_found)
	return [floors_found, solids_found]

static func collect(part: Dictionary, at: Vector3, side: float, floors_found: Array[Rect2], solids_found: Array[Rect2]) -> void:
	var position := Vector3(at.x * side, at.y, at.z)
	if part.has("wall"):
		wall(part, position, side, solids_found)
	elif part.has("box"):
		sort_box(part, position, LevelMap.vec(part["box"]), floors_found, solids_found)

static func sort_box(part: Dictionary, position: Vector3, size: Vector3, floors_found: Array[Rect2], solids_found: Array[Rect2]) -> void:
	if not part.get("solid", true) or part.get("art", false) or part.has("tilt_x"):
		return
	var top := position.y + size.y * 0.5
	var bottom := position.y - size.y * 0.5
	var rect := Rect2(position.x - size.x * 0.5, position.z - size.z * 0.5, size.x, size.z)
	if top < 0.3 and size.x * size.z > 4.0:
		floors_found.append(rect)
	elif top > 0.9 and bottom < 1.6:
		solids_found.append(rect)

# The same cuts LevelMap.wall makes, kept as plan rectangles.
static func wall(part: Dictionary, start: Vector3, side: float, solids_found: Array[Rect2]) -> void:
	var spec: Dictionary = part["wall"]
	var along_x := is_equal_approx(start.z, spec["to"][1])
	var from: float = start.x if along_x else start.z
	var to: float = spec["to"][0] * side if along_x else spec["to"][1]
	var height: float = spec["height"]
	var thickness: float = spec.get("thickness", 0.3)
	var cuts: Array = []
	for door in spec.get("doors", []):
		var centre: float = door["at"] * (side if along_x else 1.0)
		cuts.append([centre - door["width"] * 0.5, centre + door["width"] * 0.5])
	cuts.sort_custom(func(a, b): return a[0] < b[0])
	var cursor := minf(from, to)
	var runs: Array = []
	for cut in cuts:
		runs.append([cursor, cut[0]])
		cursor = cut[1]
	runs.append([cursor, maxf(from, to)])
	for run in runs:
		if run[1] - run[0] < 0.01 or height < 0.9:
			continue
		var length: float = run[1] - run[0]
		if along_x:
			solids_found.append(Rect2(run[0], start.z - thickness * 0.5, length, thickness))
		else:
			solids_found.append(Rect2(start.x - thickness * 0.5, run[0], thickness, length))

func show_plan(map_path: String, entry_point: Vector3, title: String, tips: Array = []) -> void:
	var map := LevelMap.read(map_path)
	var library := LevelMap.read(map.get("tiles", ""))
	var found := footprints(map, library)
	floors.assign(found[0])
	solids.assign(found[1])
	entry = Vector2(entry_point.x, entry_point.z)
	caption = title
	marks = tips
	bounds = Rect2()
	var first := true
	for rect in floors + solids:
		bounds = rect if first else bounds.merge(rect)
		first = false
	if entry != Vector2.INF:
		bounds = bounds.expand(entry)
	queue_redraw()

func plan_scale() -> float:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return 1.0
	return minf((size.x - MARGIN * 2.0) / bounds.size.x, (size.y - MARGIN * 2.0 - 18.0) / bounds.size.y)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.06, 0.075, 0.96))
	draw_rect(Rect2(Vector2.ZERO, Vector2(3, size.y)), FieldHud.ACCENT)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(14, 20), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, FieldHud.AMBER)
	if bounds.size.x <= 0.0:
		return
	var scale := plan_scale()
	var plan := bounds.size * scale
	var origin := Vector2((size.x - plan.x) * 0.5, 26.0 + (size.y - 26.0 - plan.y) * 0.5) - bounds.position * scale
	for rect in floors:
		draw_rect(Rect2(origin + rect.position * scale, rect.size * scale), FLOOR)
	for rect in solids:
		var drawn := Rect2(origin + rect.position * scale, rect.size * scale)
		draw_rect(drawn, WALL)
	if entry != Vector2.INF:
		var at := origin + entry * scale
		draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), FieldHud.ACCENT, false, 2.0)
		draw_string(font, at + Vector2(9, 4), "ENTRY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, FieldHud.ACCENT)
	for tip in marks:
		var spot: Vector2 = origin + (tip["at"] as Vector2) * scale
		var tint := FieldHud.AMBER if bool(tip["main"]) else Color(0.55, 0.9, 0.6)
		if bool(tip["main"]):
			draw_colored_polygon(PackedVector2Array([spot + Vector2(0, -7), spot + Vector2(7, 0), spot + Vector2(0, 7), spot + Vector2(-7, 0)]), tint)
		else:
			draw_arc(spot, 4.0, 0.0, TAU, 14, tint, 1.5)
