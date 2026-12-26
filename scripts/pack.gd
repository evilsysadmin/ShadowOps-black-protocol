extends RefCounted
# The pack: a grid of cells, like a hard-life inventory. Weapons, armour, boxes of
# rounds, noisemakers and dressings each take a rectangle of cells, and a thing
# that does not fit does not come along. What is worn or in hand takes no cells.
# Where each thing sits is remembered between jobs, so a tidy pack stays tidy.
#
# The pack is derived from what the agent carries (the Inventory session and the
# ammunition counts); only the positions are stored here.

const Weapons = preload("res://scripts/weapons.gd")
const Worn = preload("res://scripts/worn_gear.gd")
const Gear = preload("res://scripts/gear.gd")
const Inventory = preload("res://scripts/inventory.gd")

const COLS := 8
const ROWS := 5
const RIG_ROWS := 1
const BOX := 20          # rounds in one box
const MAX_KEY := 40

static func rows() -> int:
	return ROWS + (RIG_ROWS if Campaign.equipment_active("utility_rig") else 0)

# Cells a kind of thing takes, as [w, h] unrotated.
static func footprint(kind: String, id := "") -> Vector2i:
	match kind:
		"weapon":
			if Weapons.heavy(id):
				return Vector2i(5, 2)
			return Vector2i(4, 2) if Weapons.automatic(id) else Vector2i(2, 2)
		"gear":
			match Worn.slot_of(id):
				"vest":
					return Vector2i(3, 3)
				"boots":
					return Vector2i(2, 2)
				"gloves":
					return Vector2i(2, 1)
			return Vector2i(2, 2)
	return Vector2i(1, 1)

# Boxes needed for this many rounds of one grade.
static func boxes_for(rounds: int) -> int:
	return int(ceil(float(maxi(0, rounds)) / float(BOX)))

# Everything the pack must hold, from the carried state. spare: grade -> rounds.
static func entries(spare: Dictionary, lures: int) -> Array:
	Inventory.ensure()
	var out: Array = []
	var in_hand := int(Inventory.session["equipped"])
	for w in Inventory.session["weapons"]:
		if int(w["uid"]) == in_hand:
			continue
		var size := footprint("weapon", str(w["id"]))
		out.append({"key": "w:%d" % int(w["uid"]), "kind": "weapon", "uid": int(w["uid"]), "id": str(w["id"]), "w": size.x, "h": size.y, "condition": float(w["condition"])})
	for g in Inventory.session["gear"]:
		if int(Inventory.session["worn"].get(Worn.slot_of(str(g["id"])), 0)) == int(g["uid"]):
			continue
		var gsize := footprint("gear", str(g["id"]))
		out.append({"key": "g:%d" % int(g["uid"]), "kind": "gear", "uid": int(g["uid"]), "id": str(g["id"]), "w": gsize.x, "h": gsize.y, "condition": float(g["condition"]), "bonus": float(g["bonus"]), "known": bool(g["known"])})
	for grade in Gear.ORDER:
		if not Gear.is_ammo(grade):
			continue
		var count := int(spare.get(grade, 0))
		for i in range(boxes_for(count)):
			out.append({"key": "a:%s:%d" % [grade, i], "kind": "box", "id": grade, "rounds": mini(BOX, count - i * BOX), "w": 1, "h": 1})
	for i in range(maxi(0, lures)):
		out.append({"key": "l:%d" % i, "kind": "lure", "id": "lure", "w": 1, "h": 1})
	for i in range(maxi(0, int(Inventory.session["dressings"]))):
		out.append({"key": "d:%d" % i, "kind": "dressing", "id": "dressing", "w": 1, "h": 1})
	for i in range(maxi(0, Inventory.torches())):
		out.append({"key": "t:%d" % i, "kind": "torch", "id": "torch", "w": 1, "h": 1})
	return out

# The cells an entry covers at a position, given a quarter-turn.
static func extent(item: Dictionary, turned: bool) -> Vector2i:
	return Vector2i(int(item["h"]), int(item["w"])) if turned else Vector2i(int(item["w"]), int(item["h"]))

static func free_at(grid: Dictionary, size: Vector2i, x: int, y: int, ignore := "") -> bool:
	if x < 0 or y < 0 or x + size.x > COLS or y + size.y > rows():
		return false
	for cx in range(x, x + size.x):
		for cy in range(y, y + size.y):
			var holder := str(grid.get(Vector2i(cx, cy), ""))
			if not holder.is_empty() and holder != ignore:
				return false
	return true

static func stamp(grid: Dictionary, key: String, size: Vector2i, x: int, y: int) -> void:
	for cx in range(x, x + size.x):
		for cy in range(y, y + size.y):
			grid[Vector2i(cx, cy)] = key

# The first place a thing fits, row by row, turned if it helps. {} if none.
static func first_fit(grid: Dictionary, item: Dictionary) -> Dictionary:
	for turned in ([false, true] if int(item["w"]) != int(item["h"]) else [false]):
		var size := extent(item, turned)
		for y in range(rows()):
			for x in range(COLS):
				if free_at(grid, size, x, y):
					return {"x": x, "y": y, "turned": turned}
	return {}

# Lay out the entries on the remembered positions. Anything without a valid spot
# takes the first free one; what still has none is overflow. Returns
# {"placed": [entry + x,y,turned], "overflow": [entry], "grid": {cell: key}}.
static func layout(list: Array, saved: Dictionary) -> Dictionary:
	var grid := {}
	var placed: Array = []
	var pending: Array = []
	for item in list:
		var spot = saved.get(str(item["key"]))
		var done := false
		if spot is Array and spot.size() == 3:
			var size := extent(item, int(spot[2]) == 1)
			if free_at(grid, size, int(spot[0]), int(spot[1])):
				stamp(grid, str(item["key"]), size, int(spot[0]), int(spot[1]))
				var kept: Dictionary = item.duplicate()
				kept["x"] = int(spot[0])
				kept["y"] = int(spot[1])
				kept["turned"] = int(spot[2]) == 1
				placed.append(kept)
				done = true
		if not done:
			pending.append(item)
	# Big things first, so a vest is not crowded out by cartridge boxes.
	pending.sort_custom(func(a, b): return int(a["w"]) * int(a["h"]) > int(b["w"]) * int(b["h"]))
	var overflow: Array = []
	for item in pending:
		var spot := first_fit(grid, item)
		if spot.is_empty():
			overflow.append(item)
			continue
		var size := extent(item, bool(spot["turned"]))
		stamp(grid, str(item["key"]), size, int(spot["x"]), int(spot["y"]))
		var put: Dictionary = item.duplicate()
		put["x"] = int(spot["x"])
		put["y"] = int(spot["y"])
		put["turned"] = bool(spot["turned"])
		placed.append(put)
	return {"placed": placed, "overflow": overflow, "grid": grid}

# The remembered positions after a layout.
static func remember(result: Dictionary) -> Dictionary:
	var saved := {}
	for item in result["placed"]:
		saved[str(item["key"])] = [int(item["x"]), int(item["y"]), 1 if bool(item["turned"]) else 0]
	return saved

# The session's layout, brought up to date: positions are filled in and stale ones dropped.
static func sync(spare: Dictionary, lures: int) -> Dictionary:
	Inventory.ensure()
	var result := layout(entries(spare, lures), Inventory.session.get("layout", {}))
	Inventory.session["layout"] = remember(result)
	return result

# Would these extra things fit as the pack stands (without moving anything)?
static func fits_extra(spare: Dictionary, lures: int, extra: Array) -> bool:
	var base := sync(spare, lures)
	if not base["overflow"].is_empty():
		return false
	var grid: Dictionary = (base["grid"] as Dictionary).duplicate()
	var sorted := extra.duplicate()
	sorted.sort_custom(func(a, b): return int(a["w"]) * int(a["h"]) > int(b["w"]) * int(b["h"]))
	for item in sorted:
		var spot := first_fit(grid, item)
		if spot.is_empty():
			return false
		stamp(grid, str(item["key"]), extent(item, bool(spot["turned"])), int(spot["x"]), int(spot["y"]))
	return true

# Move one thing to a new corner (and turn) if it fits there. false if not.
static func move(spare: Dictionary, lures: int, key: String, x: int, y: int, turned: bool) -> bool:
	var result := sync(spare, lures)
	for item in result["placed"] + result["overflow"]:
		if str(item["key"]) != key:
			continue
		if not free_at(result["grid"], extent(item, turned), x, y, key):
			return false
		Inventory.session["layout"][key] = [x, y, 1 if turned else 0]
		return true
	return false

# What taking some loot adds, as pack entries (keys never clash: they carry a "+").
static func extras_for(kind: String, id: String, amount: int, spare: Dictionary, lures: int) -> Array:
	var extra: Array = []
	match kind:
		"weapon", "gear":
			var size := footprint(kind, id)
			extra.append({"key": "+%s" % id, "kind": kind, "id": id, "w": size.x, "h": size.y})
		"ammo", "lot":
			var grade := Gear.DEFAULT_AMMO if kind == "ammo" else id
			var before := boxes_for(int(spare.get(grade, 0)))
			for i in range(boxes_for(int(spare.get(grade, 0)) + amount) - before):
				extra.append({"key": "+%s:%d" % [grade, i], "kind": "box", "id": grade, "w": 1, "h": 1})
		"lure":
			for i in range(amount):
				extra.append({"key": "+lure:%d" % i, "kind": "lure", "id": "lure", "w": 1, "h": 1})
		"health":
			extra.append({"key": "+dressing", "kind": "dressing", "id": "dressing", "w": 1, "h": 1})
		"torch":
			extra.append({"key": "+torch", "kind": "torch", "id": "torch", "w": 1, "h": 1})
	return extra

# What the agent holds in spare rounds, by grade: the shelf, plus the reserve of the loaded grade.
static func spare_of(agent: Node) -> Dictionary:
	var combat: Node = agent.get("combat")
	var out: Dictionary = (combat.get("shelved") as Dictionary).duplicate()
	var grade := str(combat.get("grade"))
	out[grade] = int(out.get(grade, 0)) + int(combat.get("reserve"))
	return out

static func lures_of(agent: Node) -> int:
	return int(agent.get("distraction_charges"))

static func sync_for(agent: Node) -> Dictionary:
	return sync(spare_of(agent), lures_of(agent))
