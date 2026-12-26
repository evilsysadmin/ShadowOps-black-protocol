extends Control
# The pack as the player sees it: equipment slots on top (in hand, holster, vest,
# boots, gloves) and the grid below. Things are dragged with the mouse, turned
# with R while held, and used with a right click. This control only draws and
# reports what the player did; field_inventory.gd decides whether it is allowed.

signal hovered(item: Dictionary)
signal dropped(source: Dictionary, target: Dictionary)
signal quick(source: Dictionary)

const FieldHud = preload("res://scripts/field_hud_style.gd")
const ItemIcon = preload("res://scripts/item_icon.gd")
const Pack = preload("res://scripts/pack.gd")

const CELL := 44
const SLOT_H := 64
const GAP := 8
const TRAY_H := 34
const DROP_H := 26
const SLOT_ORDER := ["hand", "holster", "vest", "boots", "gloves"]
const SLOT_WIDTH := {"hand": 112, "holster": 72, "vest": 72, "boots": 48, "gloves": 48}
const SLOT_NAME := {"hand": "IN HAND", "holster": "HOLSTER", "vest": "VEST", "boots": "BOOTS", "gloves": "GLOVES"}
const KIND_TINT := {
	"weapon": Color(0.45, 0.62, 0.70),
	"gear": Color(0.55, 0.64, 0.42),
	"lure": Color(0.95, 0.72, 0.40),
	"dressing": Color(0.90, 0.40, 0.36),
	"torch": Color(0.96, 0.90, 0.62),
}

var placed: Array = []
var overflow: Array = []
var slots: Dictionary = {}       # slot name -> item Dictionary (absent when empty)
var badges: Dictionary = {}      # item key -> number key that uses it
var judge: Callable = Callable() # (source, target) -> bool: would this drop work?
var drag: Dictionary = {}        # {"source": Dictionary, "turned": bool, "offset": Vector2}
var hover_key := ""
# The thing last pressed: a touch screen has no pointer to rest on it.
var picked: Dictionary = {}
var cursor := Vector2.ZERO
var icons: Dictionary = {}       # item key -> icon control
var ghost_icon: Control

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = size_needed()

static func size_needed() -> Vector2:
	return Vector2(Pack.COLS * CELL, SLOT_H + GAP + Pack.rows() * CELL + GAP + TRAY_H + GAP + DROP_H)

func grid_origin() -> Vector2:
	return Vector2(0, SLOT_H + GAP)

func tray_origin() -> Vector2:
	return Vector2(0, SLOT_H + GAP + Pack.rows() * CELL + GAP)

# Drag a thing here to leave it on the floor.
func drop_rect() -> Rect2:
	return Rect2(tray_origin() + Vector2(0, TRAY_H + GAP), Vector2(Pack.COLS * CELL, DROP_H))

func slot_rect(slot: String) -> Rect2:
	var x := 0.0
	for name in SLOT_ORDER:
		if name == slot:
			return Rect2(x, 0, SLOT_WIDTH[name] - 4, SLOT_H)
		x += SLOT_WIDTH[name]
	return Rect2()

func item_rect(item: Dictionary) -> Rect2:
	var turned := bool(item.get("turned", false))
	return Rect2(grid_origin() + Vector2(int(item["x"]), int(item["y"])) * CELL, Vector2(Pack.extent(item, turned)) * CELL)

func tray_rect(index: int) -> Rect2:
	return Rect2(tray_origin() + Vector2(index * (TRAY_H + 4), 0), Vector2(TRAY_H, TRAY_H))

static func icon_kind(item: Dictionary) -> String:
	match str(item["kind"]):
		"weapon":
			return ItemIcon.kind_for_weapon(str(item["id"]))
		"gear":
			match str(preload("res://scripts/worn_gear.gd").slot_of(str(item["id"]))):
				"vest":
					return "vest"
				"boots":
					return "boots"
				"gloves":
					return "gloves"
			return "unknown"
		"box":
			return "rounds"
		"lure":
			return "lure"
		"dressing":
			return "dressing"
		"torch":
			return "torch"
	return "unknown"

static func tint_of(item: Dictionary) -> Color:
	if str(item["kind"]) == "box":
		return ItemIcon.grade_tint(str(item["id"]))
	return KIND_TINT.get(str(item["kind"]), Color(0.8, 0.8, 0.8))

# Replace what is shown. Icons are rebuilt; a drag in progress is left alone.
func set_state(new_placed: Array, new_overflow: Array, new_slots: Dictionary, new_badges: Dictionary) -> void:
	placed = new_placed
	overflow = new_overflow
	slots = new_slots
	badges = new_badges
	custom_minimum_size = size_needed()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	icons.clear()
	for item in placed:
		add_icon(item, item_rect(item))
	for i in range(overflow.size()):
		add_icon(overflow[i], tray_rect(i))
	for slot in slots:
		add_icon(slots[slot], slot_rect(slot).grow(-4).grow_side(SIDE_TOP, -8))
	queue_redraw()

func add_icon(item: Dictionary, area: Rect2) -> void:
	var icon: Control = ItemIcon.make(icon_kind(item), tint_of(item) if str(item["kind"]) == "box" else FieldHud.TEXT, 1)
	if str(item["kind"]) == "gear" and not bool(item.get("known", true)):
		icon.set("dim", true)
	icon.set("turned", bool(item.get("turned", false)))
	icon.position = area.position + Vector2(3, 3)
	icon.size = area.size - Vector2(6, 6)
	icon.custom_minimum_size = Vector2.ZERO
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon)
	icons[str(item["key"])] = icon

# What is under a point: {"where": "grid" | "slot" | "tray", "item": Dictionary, "slot": String} or {}.
func pick_at(point: Vector2) -> Dictionary:
	for item in placed:
		if item_rect(item).has_point(point):
			return {"where": "grid", "item": item}
	for i in range(overflow.size()):
		if tray_rect(i).has_point(point):
			return {"where": "tray", "item": overflow[i]}
	for slot in slots:
		if slot_rect(slot).has_point(point):
			return {"where": "slot", "slot": slot, "item": slots[slot]}
	return {}

# Where a drop at this point lands: a slot, a grid corner for the held thing, or nowhere.
func target_at(point: Vector2) -> Dictionary:
	if drop_rect().has_point(point):
		return {"where": "ground"}
	for slot in SLOT_ORDER:
		if slot_rect(slot).has_point(point):
			return {"where": "slot", "slot": slot}
	if drag.is_empty():
		return {"where": "none"}
	var item: Dictionary = drag["source"]["item"]
	var size := Pack.extent(item, bool(drag["turned"]))
	var corner: Vector2 = (point - Vector2(drag["offset"]) - grid_origin()) / float(CELL)
	var cell := Vector2i(roundi(corner.x), roundi(corner.y))
	if Rect2(grid_origin(), Vector2(Pack.COLS, Pack.rows()) * CELL).grow(CELL * 0.5).has_point(point):
		return {"where": "grid", "x": cell.x, "y": cell.y, "turned": bool(drag["turned"])}
	return {"where": "none"}

func dragging() -> bool:
	return not drag.is_empty()

func turn() -> void:
	if dragging():
		drag["turned"] = not bool(drag["turned"])
		place_ghost()
		queue_redraw()

func place_ghost() -> void:
	if ghost_icon == null or not dragging():
		return
	var size_px := Vector2(Pack.extent(drag["source"]["item"], bool(drag["turned"]))) * CELL
	ghost_icon.set("turned", bool(drag["turned"]))
	ghost_icon.queue_redraw()
	ghost_icon.size = size_px - Vector2(6, 6)
	ghost_icon.position = cursor - drag["offset"] + Vector2(3, 3)

func cancel_drag() -> void:
	if ghost_icon != null:
		ghost_icon.queue_free()
		ghost_icon = null
	if dragging():
		drag = {}
		for icon in icons.values():
			icon.show()
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		cursor = event.position
		if dragging():
			place_ghost()
			queue_redraw()
		else:
			var found := pick_at(cursor)
			var key := str(found["item"]["key"]) if not found.is_empty() else ""
			if key != hover_key:
				hover_key = key
				hovered.emit(found["item"] if not found.is_empty() else {})
				queue_redraw()
	elif event is InputEventMouseButton:
		cursor = event.position
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var found := pick_at(event.position)
			if not found.is_empty():
				picked = found
				hovered.emit(found["item"])
				var origin := item_rect(found["item"]).position if str(found["where"]) == "grid" else (slot_rect(str(found["slot"])).position if str(found["where"]) == "slot" else tray_rect(overflow.find(found["item"])).position)
				drag = {"source": found, "turned": bool(found["item"].get("turned", false)), "offset": event.position - origin}
				if icons.has(str(found["item"]["key"])):
					icons[str(found["item"]["key"])].hide()
				ghost_icon = ItemIcon.make(icon_kind(found["item"]), tint_of(found["item"]) if str(found["item"]["kind"]) == "box" else FieldHud.TEXT, 1)
				ghost_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
				add_child(ghost_icon)
				place_ghost()
				queue_redraw()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and dragging():
			var source: Dictionary = drag["source"]
			var target := target_at(event.position)
			var turned := bool(drag["turned"])
			cancel_drag()
			target["turned"] = turned
			dropped.emit(source, target)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var found := pick_at(event.position)
			if not found.is_empty():
				quick.emit(found)
			accept_event()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	for slot in SLOT_ORDER:
		var rect := slot_rect(slot)
		var held := slots.has(slot)
		draw_rect(rect, Color(0.07, 0.12, 0.14, 0.9))
		draw_rect(rect, FieldHud.ACCENT if held else Color(0.28, 0.38, 0.40), false, 1.5 if held else 1.0)
		draw_string(font, rect.position + Vector2(5, 11), SLOT_NAME[slot], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, FieldHud.MUTED)
		if held and badges.has(str(slots[slot]["key"])):
			badge(rect.position + Vector2(rect.size.x - 16, 3), int(badges[str(slots[slot]["key"])]))
	var origin := grid_origin()
	for y in range(Pack.rows()):
		for x in range(Pack.COLS):
			var cell := Rect2(origin + Vector2(x, y) * CELL, Vector2(CELL, CELL))
			draw_rect(cell, Color(0.05, 0.09, 0.11, 0.85))
			draw_rect(cell, Color(0.20, 0.29, 0.31, 0.9), false, 1.0)
	for item in placed:
		var rect := item_rect(item)
		var tint := tint_of(item)
		var lit := str(item["key"]) == hover_key
		draw_rect(rect.grow(-1), Color(tint.r * 0.35, tint.g * 0.35, tint.b * 0.35, 0.92 if not lit else 1.0))
		draw_rect(rect.grow(-1), tint if lit else Color(tint.r, tint.g, tint.b, 0.55), false, 2.0 if lit else 1.2)
		if badges.has(str(item["key"])):
			badge(rect.position + Vector2(3, 3), int(badges[str(item["key"])]))
	if not overflow.is_empty():
		draw_string(font, tray_origin() + Vector2(overflow.size() * (TRAY_H + 4) + 4, 14), "NO ROOM: make space (these cannot come with you)", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, FieldHud.CRITICAL)
	for i in range(overflow.size()):
		draw_rect(tray_rect(i), Color(0.4, 0.1, 0.08, 0.7))
		draw_rect(tray_rect(i), FieldHud.CRITICAL, false, 1.5)
	var floor_area := drop_rect()
	draw_rect(floor_area, Color(0.12, 0.09, 0.07, 0.9))
	draw_rect(floor_area, Color(0.60, 0.45, 0.28), false, 1.0)
	draw_string(font, floor_area.position + Vector2(8, 17), "DROP  ·  drag here, or tap it and press DROP" if TouchControls.active else "DROP  ·  drag here, or hover and press Del", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.82, 0.68, 0.46))
	if dragging():
		draw_drag(font)

func badge(at: Vector2, number: int) -> void:
	draw_rect(Rect2(at, Vector2(13, 13)), Color(0.02, 0.04, 0.05, 0.9))
	draw_rect(Rect2(at, Vector2(13, 13)), FieldHud.ACCENT, false, 1.0)
	draw_string(ThemeDB.fallback_font, at + Vector2(3, 11), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, FieldHud.TEXT)

func draw_drag(_font: Font) -> void:
	var item: Dictionary = drag["source"]["item"]
	var turned := bool(drag["turned"])
	var target := target_at(cursor)
	var ok := judge.is_valid() and bool(judge.call(drag["source"], target))
	var good := Color(0.40, 0.85, 0.50, 0.30)
	var bad := Color(1.0, 0.35, 0.30, 0.30)
	if str(target["where"]) == "grid":
		var size := Pack.extent(item, turned)
		var rect := Rect2(grid_origin() + Vector2(int(target["x"]), int(target["y"])) * CELL, Vector2(size) * CELL)
		draw_rect(rect, good if ok else bad)
	elif str(target["where"]) == "slot":
		draw_rect(slot_rect(str(target["slot"])), good if ok else bad)
	elif str(target["where"]) == "ground":
		draw_rect(drop_rect(), good if ok else bad)
	var size_px := Vector2(Pack.extent(item, turned)) * CELL
	var ghost := Rect2(cursor - drag["offset"], size_px)
	var tint := tint_of(item)
	draw_rect(ghost, Color(tint.r * 0.5, tint.g * 0.5, tint.b * 0.5, 0.75))
	draw_rect(ghost, tint, false, 2.0)
