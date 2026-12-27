#!/usr/bin/env python3
"""Generates data/maps/casino.json and data/tiles/casino.json (the Gilded Lily).

The map format is plain data (docs/maps.md); this script is only the author's
pencil, so walls and rows of machines can be moved and regenerated in one go.
Run from the repository root:  python3 tools/build_casino_map.py
"""
import json
import math

PI = math.pi
interior = json.load(open("data/tiles/interior.json"))

# -- Library -----------------------------------------------------------------
reuse_colors = [
    "gunmetal", "night", "brass", "amber", "steel", "wine", "warm", "dark", "ink", "ivory", "wood",
    "carpet", "cushion", "paper", "screen", "teal", "stone", "plaster", "tile", "linen", "green",
    "cardboard", "olive", "signal", "cabinet", "pipe", "facade", "brick", "asphalt", "paving", "glass",
    "carpaint", "tyre", "headlight", "tail", "puddle", "cool", "phosphor", "leaf", "piping", "rain",
]
palette = {name: interior["palette"][name] for name in reuse_colors}
palette.update({
    "felt": [0.035, 0.25, 0.15],
    "felt_blue": [0.04, 0.12, 0.27],
    "walnut": {"rgb": [0.19, 0.105, 0.07], "roughness": 0.5},
    "mahogany": {"rgb": [0.25, 0.085, 0.06], "roughness": 0.42},
    "gold": {"rgb": [0.78, 0.58, 0.24], "roughness": 0.3, "metallic": 0.7},
    "marble": {"rgb": [0.55, 0.52, 0.47], "roughness": 0.25},
    "marble_dark": {"rgb": [0.12, 0.115, 0.115], "roughness": 0.25},
    "velvet": [0.30, 0.035, 0.07],
    "paper_wall": [0.19, 0.045, 0.07],
    "vip_wall": [0.045, 0.16, 0.12],
    "neon_red": [1.0, 0.18, 0.2],
    "neon_pink": [1.0, 0.3, 0.6],
    "neon_blue": [0.25, 0.55, 1.0],
    "neon_gold": [1.0, 0.72, 0.28],
    # The slot reels: the game recolours these at run time (two banks of three, so the machines are not in step).
    "reel_a0": [1.0, 0.72, 0.28], "reel_a1": [1.0, 0.72, 0.28], "reel_a2": [1.0, 0.72, 0.28],
    "reel_b0": [1.0, 0.72, 0.28], "reel_b1": [1.0, 0.72, 0.28], "reel_b2": [1.0, 0.72, 0.28],
    "chip_red": [0.7, 0.08, 0.08],
    "chip_black": [0.03, 0.03, 0.035],
    "chip_white": [0.8, 0.78, 0.7],
    "chip_blue": [0.1, 0.2, 0.6],
    "money": [0.22, 0.4, 0.22],
    "safe_steel": {"rgb": [0.2, 0.23, 0.25], "roughness": 0.35, "metallic": 0.65},
    "spotlight": [1.0, 0.82, 0.5],
})


def b(w, h, d, x, y, z, color, **flags):
    part = {"box": [w, h, d], "at": [x, y, z], "color": color}
    part.update(flags)
    return part


def cyl(r, h, x, y, z, color, turn=None, **flags):
    part = {"cylinder": {"top": r, "bottom": r, "height": h}, "at": [x, y, z], "color": color, "art": True}
    if turn:
        part["turn"] = turn
    part.update(flags)
    return part


def chips(x, y, z, color, count=4):
    return [cyl(0.035, 0.012, x, y + 0.006 + i * 0.013, z, color) for i in range(count)]


tiles = {name: interior["tiles"][name] for name in [
    "lounge_sofa", "coffee_table", "kitchen_counter", "kitchen_island", "shelving",
    "dumpster", "crate_stack", "lamp_post", "sedan", "office_desk", "bookcase", "file_cabinet",
    "box_pile", "push_cart", "extinguisher",
]}

def door(along_x, frame_only=False):
    """A pair of mahogany leaves with gold pulls; the opening stays walkable.
    frame_only keeps the jambs and the gold lintel: the leaf is a real door."""
    parts = []

    def p(w, h, d, x, y, color):
        # (w, d) are the leaf's width and thickness; swap them for a door in an x-facing wall.
        parts.append(b(w, h, d, x, y, 0, color, art=True) if along_x else b(d, h, w, 0, y, x, color, art=True))

    for side in (-1, 1):
        p(0.12, 2.7, 0.3, side * 0.94, 1.35, "walnut")
        if frame_only:
            continue
        p(0.86, 2.5, 0.07, side * 0.45, 1.25, "mahogany")
        p(0.58, 1.0, 0.08, side * 0.45, 1.55, "walnut")
        p(0.58, 0.7, 0.08, side * 0.45, 0.55, "walnut")
        p(0.8, 0.16, 0.09, side * 0.45, 0.1, "gold")
        p(0.05, 0.3, 0.14, side * 0.1, 1.1, "gold")
    p(2.0, 0.16, 0.32, 0, 2.76, "gold")
    return parts


# The hotel's pendant fitting, minus its light: the rooms are lit by a few shared lamps.
tiles["pendant"] = [part for part in interior["tiles"]["pendant_lamp"] if "lamp" not in part]
tiles["door_z"] = door(True)
tiles["door_x"] = door(False)
tiles["door_z_frame"] = door(True, True)
tiles["door_x_frame"] = door(False, True)

# A blackjack table, long side along x, dealer at -z.
tiles["blackjack"] = [
    b(2.3, 0.8, 1.2, 0, 0.4, 0, "mahogany", group="low_cover"),
    b(2.2, 0.03, 1.1, 0, 0.815, 0, "felt", art=True),
    b(2.4, 0.06, 0.12, 0, 0.83, 0.62, "walnut", art=True),
    b(2.4, 0.06, 0.1, 0, 0.83, -0.62, "gold", art=True),
    b(1.8, 0.004, 0.02, 0, 0.834, 0.18, "gold", art=True),
    *chips(-0.5, 0.83, 0.1, "chip_red"), *chips(-0.35, 0.83, 0.12, "chip_black", 3),
    *chips(0.4, 0.83, 0.1, "chip_white", 5), *chips(0.55, 0.83, 0.14, "chip_blue", 3),
    b(0.14, 0.04, 0.2, 0.9, 0.84, -0.3, "paper", art=True),
    cyl(0.17, 0.5, 0, 0.27, -1.05, "velvet"),
    cyl(0.2, 0.05, 0, 0.52, -1.05, "velvet"),
]

tiles["roulette"] = [
    b(2.8, 0.8, 1.2, 0, 0.4, 0, "mahogany", group="low_cover"),
    b(1.5, 0.03, 1.1, 0.55, 0.815, 0, "felt", art=True),
    b(0.04, 0.005, 1.0, 0.1, 0.832, 0, "paper", art=True),
    b(1.4, 0.005, 0.03, 0.55, 0.832, 0.25, "paper", art=True),
    b(1.4, 0.005, 0.03, 0.55, 0.832, -0.25, "paper", art=True),
    cyl(0.46, 0.07, -0.85, 0.835, 0, "walnut"),
    cyl(0.33, 0.09, -0.85, 0.845, 0, "gold"),
    cyl(0.22, 0.1, -0.85, 0.85, 0, "mahogany"),
    cyl(0.04, 0.16, -0.85, 0.9, 0, "gold"),
    b(0.03, 0.03, 0.03, -0.85, 0.93, 0.26, "chip_white", art=True),
    *chips(0.2, 0.83, 0.3, "chip_red"), *chips(0.7, 0.83, -0.3, "chip_black", 3), *chips(1.0, 0.83, 0.25, "chip_blue", 4),
    b(2.9, 0.06, 0.1, 0, 0.83, 0.62, "gold", art=True),
]

tiles["poker_table"] = [
    b(1.9, 0.78, 1.9, 0, 0.39, 0, "mahogany", group="low_cover"),
    b(1.7, 0.03, 1.7, 0, 0.795, 0, "felt_blue", art=True),
    b(2.0, 0.05, 0.1, 0, 0.8, 0.95, "gold", art=True), b(2.0, 0.05, 0.1, 0, 0.8, -0.95, "gold", art=True),
    b(0.1, 0.05, 1.9, 0.95, 0.8, 0, "gold", art=True), b(0.1, 0.05, 1.9, -0.95, 0.8, 0, "gold", art=True),
    *chips(0, 0.81, 0, "chip_black", 6), *chips(0.35, 0.81, 0.3, "chip_red", 4), *chips(-0.4, 0.81, -0.3, "chip_white", 5),
    b(0.16, 0.012, 0.2, -0.5, 0.815, 0.45, "paper", art=True), b(0.16, 0.012, 0.2, 0.55, 0.815, -0.5, "paper", art=True),
    cyl(0.12, 0.7, 1.35, 0.35, 0.0, "velvet"), cyl(0.12, 0.7, -1.35, 0.35, 0.0, "velvet"),
]


def slot(name, marquee, bank):
    # Faces -z: the machines stand with their backs to the south wall.
    tiles[name] = [
        b(0.8, 1.9, 0.7, 0, 0.95, 0, "dark"),
        b(0.86, 0.12, 0.76, 0, 1.94, 0, "gold", art=True),
        b(0.7, 0.16, 0.04, 0, 1.78, -0.37, marquee, art=True, glow=True),
        b(0.56, 0.46, 0.02, 0, 1.38, -0.355, "screen", art=True, glow=True),
        b(0.14, 0.4, 0.015, -0.17, 1.38, -0.368, "reel_%s0" % bank, art=True, glow=True),
        b(0.14, 0.4, 0.015, 0.0, 1.38, -0.368, "reel_%s1" % bank, art=True, glow=True),
        b(0.14, 0.4, 0.015, 0.17, 1.38, -0.368, "reel_%s2" % bank, art=True, glow=True),
        b(0.68, 0.1, 0.22, 0, 0.98, -0.42, "gunmetal", art=True),
        b(0.08, 0.04, 0.05, -0.2, 1.05, -0.54, "signal", art=True, glow=True),
        b(0.08, 0.04, 0.05, 0.0, 1.05, -0.54, "neon_gold", art=True, glow=True),
        b(0.08, 0.04, 0.05, 0.2, 1.05, -0.54, "phosphor", art=True, glow=True),
        b(0.4, 0.14, 0.08, 0, 0.45, -0.4, "dark", art=True),
        cyl(0.17, 0.46, 0, 0.23, -0.95, "velvet"),
    ]


slot("slot_red", "neon_red", "a")
slot("slot_blue", "neon_blue", "b")

tiles["chandelier"] = [
    cyl(0.025, 0.7, 0, 3.55, 0, "gold"),
    b(1.7, 0.06, 0.12, 0, 3.2, 0, "gold", art=True), b(0.12, 0.06, 1.7, 0, 3.2, 0, "gold", art=True),
    b(0.5, 0.2, 0.5, 0, 3.32, 0, "gold", art=True),
    *[b(0.09, 0.2, 0.09, x, 3.3, z, "spotlight", art=True, glow=True) for x, z in
      [(0.8, 0), (-0.8, 0), (0, 0.8), (0, -0.8), (0.4, 0.4), (-0.4, -0.4), (0.4, -0.4), (-0.4, 0.4)]],
    {"lamp": {"range": 8.0, "energy": 2.2}, "at": [0, 3.0, 0], "color": "warm"},
]

tiles["counting_table"] = [
    b(2.4, 0.85, 1.0, 0, 0.425, 0, "walnut", group="low_cover"),
    b(2.5, 0.05, 1.1, 0, 0.875, 0, "mahogany", art=True),
    b(0.42, 0.12, 0.2, -0.7, 0.96, 0, "money", art=True), b(0.42, 0.18, 0.2, -0.7, 1.0, 0.3, "money", art=True),
    b(0.42, 0.1, 0.2, 0.0, 0.95, -0.15, "money", art=True), b(0.42, 0.22, 0.2, 0.55, 1.02, 0.2, "money", art=True),
    b(0.5, 0.28, 0.35, 0.95, 1.04, -0.1, "dark", art=True),
    b(0.4, 0.02, 0.2, 0.95, 1.1, -0.02, "phosphor", art=True, glow=True),
    b(0.2, 0.02, 0.3, 0.2, 0.9, 0.3, "paper", art=True),
]

tiles["vault_safe"] = [
    b(1.7, 2.1, 0.95, 0, 1.05, 0, "safe_steel"),
    b(1.5, 1.9, 0.04, 0, 1.05, 0.5, "gunmetal", art=True),
    cyl(0.22, 0.06, 0, 1.15, 0.54, "gold", turn=[PI / 2, 0, 0]),
    cyl(0.06, 0.1, 0, 1.15, 0.56, "brass", turn=[PI / 2, 0, 0]),
    b(0.1, 0.4, 0.06, 0.55, 1.05, 0.54, "brass", art=True),
    b(1.9, 0.14, 1.05, 0, 2.17, 0, "gold", art=True),
]

tiles["slot_row_light"] = [
    b(2.0, 0.04, 0.04, 0, 0, 0, "neon_pink", art=True, glow=True),
]

tiles["tub_plant"] = [
    b(0.7, 0.6, 0.7, 0, 0.3, 0, "walnut"),
    b(0.62, 0.05, 0.62, 0, 0.62, 0, "dark", art=True),
    {"foliage": [0.9, 1.1, 0.9], "at": [0, 1.2, 0], "color": "leaf", "art": True},
]

# A raised gilt frame round one of the painted canvases (scripts/paintings.gd).
def framed(turned=False):
    wide, high, edge, deep = 1.5, 1.0, 0.085, 0.075
    bars = [(wide, edge, 0, (high - edge) / 2), (wide, edge, 0, -(high - edge) / 2),
            (edge, high - 2 * edge, -(wide - edge) / 2, 0), (edge, high - 2 * edge, (wide - edge) / 2, 0)]
    parts = []
    for w, h, x, y in bars:
        size, at = (w, h, deep), (x, y, 0.008)
        if turned:
            size, at = size[::-1], at[::-1]
        parts.append(b(*(round(v, 3) for v in size), *(round(v, 3) for v in at), "gold", art=True))
    canvas = {"canvas": [round(wide - 2 * edge + 0.02, 3), round(high - 2 * edge + 0.02, 3)], "at": [0, 0, 0], "art": True}
    if turned:
        canvas["turn"] = [0, 1.5708, 0]
    return parts + [canvas]


tiles["painting"] = framed()
tiles["painting_x"] = framed(turned=True)

library = {"palette": palette, "tiles": tiles}

# -- Map ---------------------------------------------------------------------
place = []
WALL_H = 3.8


MAX_RUN = 10.0


def wall(x0, z0, x1, z1, color, doors=(), height=WALL_H, thickness=0.25, y=0.0, **flags):
    """A wall in runs of at most 10 m, so no one mesh meets every lamp in the house."""
    along_x = z0 == z1
    start, end = (x0, x1) if along_x else (z0, z1)
    count = max(1, math.ceil((end - start) / MAX_RUN))
    cuts = [start + (end - start) * i / count for i in range(count + 1)]
    for i in range(1, count):
        for at, width in doors:
            if abs(cuts[i] - at) < width / 2 + 0.1:
                cuts[i] = at + width / 2 + 0.1
    for a, c in zip(cuts, cuts[1:]):
        here = [(at, width) for at, width in doors if a <= at - width / 2 and at + width / 2 <= c]
        spec = {"to": [c, z0] if along_x else [x0, c], "height": height, "thickness": thickness}
        if here:
            spec["doors"] = [{"at": at, "width": width} for at, width in here]
        entry = {"wall": spec, "at": [a, y, z0] if along_x else [x0, y, a], "color": color}
        entry.update(flags)
        place.append(entry)


def floor(x0, x1, z0, z1, color):
    place.append(b(x1 - x0, 0.3, z1 - z0, (x0 + x1) / 2, -0.15, (z0 + z1) / 2, color))


def put(name, x, z, y=0.0, **flags):
    entry = {"tile": name, "at": [x, y, z]}
    entry.update(flags)
    place.append(entry)


def lamp(x, y, z, rng, energy, color="warm"):
    place.append({"lamp": {"range": rng, "energy": energy}, "at": [x, y, z], "color": color})


def sign(text, x, y, z, size=48, turn=None):
    entry = {"sign": text, "at": [x, y, z], "size": size}
    if turn:
        entry["turn"] = turn
    place.append(entry)


def art(w, h, d, x, y, z, color, **flags):
    place.append(b(w, h, d, x, y, z, color, art=True, **flags))


# Floors: the building is x -20..20, z -14..10; the alley lies south of it.
floor(-14, -2, -3, 10, "carpet")
floor(-2, 10, -3, 10, "carpet")
floor(-20, -14, -3, 10, "wine")
floor(-20, -5, -8, -3, "marble")
floor(-5, 10, -8, -3, "marble")
floor(-20, -4, -14, -8, "wood")
floor(-4, 10, -14, -8, "marble_dark")
floor(10, 20, -14, -3, "tile")
floor(10, 20, -3, 10, "tile")
# Ceiling over the whole house.
for x0, x1, z0, z1 in [(-20, -14, -3, 10), (-14, -2, -3, 10), (-2, 10, -3, 10), (-20, -5, -8, -3), (-5, 10, -8, -3),
                        (-20, -4, -14, -8), (-4, 10, -14, -8), (10, 20, -14, -3), (10, 20, -3, 10)]:
    place.append(b(x1 - x0 + 0.3, 0.2, z1 - z0 + 0.3, (x0 + x1) / 2, 3.9, (z0 + z1) / 2, "plaster"))

# Outer walls and the alley's.
wall(-20, -14, 20, -14, "facade", doors=[(-9, 1.4)])
wall(-20, 10, 20, 10, "facade", doors=[(15, 1.8), (-2, 2.4)])
wall(-20, -14, -20, 10, "facade", doors=[(6.5, 1.6)])
wall(20, -14, 20, 10, "facade", doors=[(7.8, 1.6)])
# Partitions.
wall(-20, -3, 20, -3, "walnut", doors=[(-17, 1.8), (-8, 2.4), (4, 2.4)])
wall(-14, -3, -14, 10, "walnut", doors=[(4, 2.4)])
wall(10, -14, 10, 10, "walnut", doors=[(-5.5, 1.8), (3, 2.0)])
wall(-20, -8, 10, -8, "walnut", doors=[(-12, 1.8), (2, 1.6)])
wall(-4, -14, -4, -8, "walnut")

# Real doors: (x, z), width, lock, key, label. Everything else stays an open archway.
DOOR_SPOTS = [
    ((2, -8), 1.6, "key", "counting", "Counting room"),
    ((-17, -3), 1.8, "", "", "VIP lounge"),
    ((-12, -8), 1.8, "", "", "Staff corridor"),
]

# Door frames in the openings. The leaf is never art: a leaf that is drawn but cannot open (or
# that stays drawn when the real sliding door is open) reads as a closed door you walk through.
for x, z, kind in [(15, 10, "door_z"), (-17, -3, "door_z"), (-8, -3, "door_z"), (4, -3, "door_z"),
                   (-12, -8, "door_z"), (2, -8, "door_z"), (-14, 4, "door_x"), (10, -5.5, "door_x"), (10, 3, "door_x")]:
    put(kind + "_frame", x, z)

# Gold trim and wallpaper so the house does not read as bare plaster.
for x0, x1 in ((-13.8, -3.2), (-0.8, 9.8)):
    art(x1 - x0, 2.3, 0.04, (x0 + x1) / 2, 1.45, 9.82, "paper_wall")
    art(x1 - x0, 0.14, 0.06, (x0 + x1) / 2, 0.1, 9.8, "gold")
    art(x1 - x0, 0.1, 0.06, (x0 + x1) / 2, 2.7, 9.8, "gold")
art(5.7, 2.3, 0.04, -17, 1.45, 9.82, "vip_wall")
art(5.7, 2.3, 0.04, -17, 1.45, -2.84, "vip_wall")
for z0, z1 in ((-2.8, 5.7), (7.3, 9.8)):
    art(0.04, 2.3, z1 - z0, -19.84, 1.45, (z0 + z1) / 2, "vip_wall")
    art(0.04, 0.14, z1 - z0, -19.8, 0.1, (z0 + z1) / 2, "gold")
    art(0.04, 0.1, z1 - z0, -19.8, 2.7, (z0 + z1) / 2, "gold")
art(30, 0.14, 0.04, -5, 0.1, -2.84, "gold")
art(30, 0.1, 0.04, -5, 2.7, -2.84, "gold")
art(30, 0.14, 0.04, -5, 0.1, -7.86, "gold")
art(30, 0.1, 0.04, -5, 2.7, -7.86, "gold")
# Hall: a dark runner down the marble.
art(29, 0.012, 1.3, -5, 0.006, -5.5, "velvet")
art(29, 0.014, 0.05, -5, 0.007, -4.8, "gold")
art(29, 0.014, 0.05, -5, 0.007, -6.2, "gold")
# Casino: a gold inlay lane through the carpet.
art(23.6, 0.01, 0.06, -2, 0.006, 3.2, "gold")

# Casino floor ---------------------------------------------------------------
for x in (-11.5, -7.0, 2.0, 6.5):
    put("blackjack", x, 0.2)
    put("blackjack", x, 6.2)
put("roulette", -2.6, 0.2)
put("roulette", -2.6, 6.2)
for x in (-9.0, -1.5, 6.0):
    put("chandelier", x, 3.2)
# Slot machines along the south wall, backs to the wall.
for i in range(6):
    put("slot_red" if i % 2 == 0 else "slot_blue", -12.5 + i * 0.95, 9.52)
for i in range(6):
    put("slot_blue" if i % 2 == 0 else "slot_red", 1.5 + i * 0.95, 9.52)
lamp(-8.2, 2.3, 8.6, 3.6, 1.1, "neon_red")
lamp(4.0, 2.3, 8.6, 3.6, 1.1, "neon_blue")
# Bar on the north wall.
place.append(b(4.8, 1.1, 0.8, -2.0, 0.55, -2.1, "walnut"))
place.append(b(4.96, 0.08, 1.0, -2.0, 1.14, -2.1, "marble_dark"))
art(4.6, 0.04, 0.04, -2.0, 0.85, -1.68, "gold")
place.append(b(4.4, 2.0, 0.2, -2.0, 2.1, -2.7, "walnut", art=True))
for i in range(9):
    art(0.09, 0.3, 0.09, -3.9 + i * 0.47, 1.57, -2.65, ["green", "wine", "brass", "amber"][i % 4])
    art(0.09, 0.3, 0.09, -3.9 + i * 0.47, 1.95, -2.65, ["amber", "green", "wine", "brass"][i % 4])
art(4.4, 0.04, 0.3, -2.0, 1.4, -2.6, "gold")
art(4.4, 0.04, 0.3, -2.0, 1.78, -2.6, "gold")
art(4.0, 0.03, 0.05, -2.0, 2.35, -2.62, "neon_gold", glow=True)
for x in (-3.4, -2.0, -0.6):
    art(0.18, 0.6, 0.18, x, 0.3, -1.4, "velvet")
    art(0.34, 0.07, 0.34, x, 0.66, -1.4, "velvet")
put("pendant", -3.4, -1.4)
put("pendant", -0.6, -1.4)
put("tub_plant", -13.2, -2.2)
put("tub_plant", 9.2, -2.2)
put("tub_plant", -13.2, 9.2)
put("tub_plant", 9.2, 9.2)
put("painting", -10.5, 2.1, -2.78)
put("painting", 0.2, 2.2, -2.78)
sign("HIGH ROLLERS", -13.84, 3.0, 4.0, 36, [0, PI / 2, 0])
sign("BAR", -2.0, 3.4, -2.76, 60)

# VIP lounge ----------------------------------------------------------------
put("lounge_sofa", -14.7, 0.2)
put("lounge_sofa", -14.7, 8.2)
put("coffee_table", -16.1, 0.2)
put("coffee_table", -16.1, 8.2)
put("poker_table", -18.2, 0.8)
put("pendant", -16.1, 0.2)
put("pendant", -16.1, 8.2)
put("painting_x", -19.8, 5.0, 1.8)
put("painting_x", -19.8, 8.2, 1.8)
put("tub_plant", -19.4, 9.1)
place.append({"lamp": {"range": 6.5, "energy": 1.4}, "at": [-17.0, 3.0, 4.0], "color": "amber"})
sign("VIP", -17.0, 2.9, -2.78, 50)

# Back hall -----------------------------------------------------------------
for x in (-13.0, -4.0, 5.0):
    put("pendant", x, -5.5)
lamp(-11.0, 3.0, -5.5, 6.5, 1.5)
lamp(3.0, 3.0, -5.5, 6.5, 1.5)
put("tub_plant", 9.2, -7.3)
put("tub_plant", -19.2, -7.3)
put("painting", -3.0, -7.6, 1.8)
put("painting", -13.0, 1.8, 0)  # placeholder removed below
place.pop()
sign("COUNTING ROOM", 2.0, 3.0, -7.74, 40)
sign("OFFICE", -12.0, 3.0, -7.74, 40)
sign("CASHIER", 9.86, 3.0, -5.5, 36, [0, -PI / 2, 0])

# Counting room -------------------------------------------------------------
put("vault_safe", 2.0, -13.3)
put("counting_table", -0.6, -12.7)
put("counting_table", 5.2, -12.7)
put("crate_stack", -2.2, -9.0)
put("crate_stack", 8.6, -9.0)
lamp(2.0, 3.1, -11.0, 7.5, 2.2, "amber")
art(3.0, 0.3, 0.05, 2.0, 3.05, -13.84, "gold")

# Office --------------------------------------------------------------------
put("office_desk", -12.0, -12.3)
# The security panel on the office's east wall: the one place the cameras can be cut.
art(0.1, 0.64, 0.54, -4.2, 1.3, -10.6, "gunmetal")
art(0.02, 0.26, 0.38, -4.26, 1.4, -10.6, "phosphor", glow=True)
art(0.03, 0.05, 0.06, -4.265, 1.09, -10.74, "signal", glow=True)
art(0.03, 0.05, 0.06, -4.265, 1.09, -10.6, "neon_gold", glow=True)
art(0.03, 0.05, 0.06, -4.265, 1.09, -10.46, "phosphor", glow=True)
sign("SECURITY", -4.27, 1.78, -10.6, 26, turn=[0, -1.5708, 0])
put("bookcase", -19.4, -10.6)
put("bookcase", -19.4, -13.0)
put("file_cabinet", -5.2, -13.2)
put("lounge_sofa", -7.6, -10.4)
lamp(-12.0, 3.0, -11.0, 6.5, 1.6, "amber")

# Cashier cage --------------------------------------------------------------
place.append(b(6.0, 1.1, 0.8, 15.6, 0.55, -9.0, "walnut"))
place.append(b(6.15, 0.07, 1.0, 15.6, 1.13, -9.0, "marble_dark"))
for i in range(15):
    art(0.03, 1.4, 0.03, 12.7 + i * 0.4, 1.9, -9.0, "gold")
art(6.1, 0.06, 0.08, 15.6, 2.6, -9.0, "gold")
art(6.1, 0.06, 0.08, 15.6, 1.2, -9.0, "gold")
put("file_cabinet", 18.9, -13.4)
put("file_cabinet", 18.1, -13.4)
put("office_desk", 14.5, -12.6)
place.append(b(1.7, 2.1, 0.95, 12.2, 1.05, -13.45, "safe_steel"))
art(1.9, 0.14, 1.05, 12.2, 2.17, -13.45, "gold")
for i, color in enumerate(["chip_red", "chip_black", "chip_white", "chip_blue"]):
    place.extend([b(0.07, 0.05 * (j + 3), 0.07, 13.2 + i * 0.3 + j * 0.0, 1.17 + 0.0, -9.0 + (j - 1) * 0.2, color, art=True) for j in range(3)])
lamp(15.0, 3.1, -7.5, 6.5, 1.5, "amber")
sign("CASHIER", 15.6, 3.1, -3.14, 50, [0, PI, 0])

# Kitchen -------------------------------------------------------------------
put("kitchen_counter", 10.7, -0.8)
put("kitchen_counter", 10.7, 7.4)
put("kitchen_counter", 19.4, 1.5)
put("kitchen_counter", 19.4, 4.5)
put("kitchen_island", 14.4, 3.6)
put("crate_stack", 17.6, 8.6)
put("push_cart", 12.8, 8.7)
lamp(14.8, 3.1, 2.5, 6.5, 1.9, "cool")
lamp(14.8, 3.1, 8.0, 4.5, 0.9, "cool")
sign("STAFF ONLY", 15.0, 3.0, 10.22, 40)
sign("KITCHEN", 15.4, 3.0, -2.72, 40)

# Cupboards (the stash points) -----------------------------------------------
STASHES = [(-8.0, -7.575), (-19.2, -2.575), (18.8, -2.575)]
for x, z in STASHES:
    place.append(b(0.9, 2.0, 0.6, x, 1.0, z, "gunmetal"))
    art(0.03, 1.8, 0.03, x, 1.0, z + 0.31, "night")
    art(0.04, 0.18, 0.05, x - 0.12, 1.05, z + 0.33, "brass")
    art(0.04, 0.18, 0.05, x + 0.12, 1.05, z + 0.33, "brass")
    art(0.5, 0.12, 0.02, x, 1.75, z + 0.31, "amber")

# Alley ---------------------------------------------------------------------
put("lamp_post", 17.8, 11.0)
put("lamp_post", -14.0, 11.0)
# The marquee over the front.
art(10.0, 1.2, 0.3, -2.0, 4.35, 10.4, "paper_wall")
art(10.4, 0.1, 0.34, -2.0, 4.99, 10.4, "gold")
art(10.4, 0.1, 0.34, -2.0, 3.71, 10.4, "gold")
art(9.6, 0.05, 0.05, -2.0, 3.8, 10.58, "neon_pink", glow=True)
art(9.6, 0.05, 0.05, -2.0, 4.9, 10.58, "neon_pink", glow=True)
sign("GILDED LILY", -2.0, 4.35, 10.58, 90)
place.append({"lamp": {"range": 7.0, "energy": 1.6}, "at": [-2.0, 3.4, 12.0], "color": "neon_pink", "name": "MarqueeLamp"})
for x in (-3.35, -0.65):
    art(0.3, 2.9, 0.4, x, 1.45, 10.0, "gold")
art(3.0, 0.3, 0.4, -2.0, 2.85, 10.0, "gold")
sign("MEMBERS ONLY", -2.0, 2.7, 10.2, 30)

side_objectives = [
    {"label": "Photograph the chip ledger", "action": "Photograph the ledger", "at": [14.5, 1.06, -12.0], "seconds": 3.0},
    {"label": "Copy the owner's phone book", "action": "Copy the phone book", "at": [-12.0, 1.0, -12.5], "seconds": 2.5},
    {"label": "Cut the camera feed", "action": "Cut the camera feed", "at": [-4.3, 1.3, -10.6], "seconds": 2.0, "effect": "cctv_off"},
    {"label": "Bug the high-stakes table", "action": "Plant the bug", "at": [-18.2, 1.0, 1.9], "seconds": 3.0},
]

guards = [
    {"name": "GuardFloor", "at": [-12.0, 0.05, 3.2], "patrol": [[-12.0, 3.2], [8.0, 3.2]]},
    {"name": "GuardHall", "at": [-17.0, 0.05, -5.5], "patrol": [[-17.0, -5.5], [8.0, -5.5]]},
    {"name": "GuardVip", "at": [-17.0, 0.05, 3.0], "patrol": [[-17.0, 3.0], [-17.0, 8.0]], "keys": [{"id": "counting", "label": "Counting room"}]},
    {"name": "GuardCounting", "kind": "heavy", "at": [-2.0, 0.05, -10.4], "patrol": [[-2.0, -10.4], [8.0, -10.4]]},
]

def person(name, x, z, yaw, cloth, look, line):
    # yaw 180 faces +z, 0 faces -z (towards the north wall).
    return {"name": name, "at": [x, 0, z], "yaw_degrees": yaw, "uniform": cloth, "look": look, "greeting": line}


VEST = [0.07, 0.07, 0.09]
civilians = [
    person("DealerNorth", -11.5, -0.85, 180, VEST, "clerk", "Place your bets."),
    person("DealerSouth", 6.5, 5.15, 180, VEST, "clerk", "Cards are in the air."),
    person("Croupier", -2.6, 5.15, 180, VEST, "clerk", "No more bets."),
    person("GamblerCards", -7.0, 1.25, 0, [0.30, 0.25, 0.17], "guest", "Feeling lucky tonight."),
    person("GamblerWheel", -1.4, 7.25, 0, [0.24, 0.10, 0.11], "guest", "Come on, red. Come on."),
    person("SlotPlayer", 3.4, 8.3, 180, [0.13, 0.16, 0.26], "guest", "One more pull."),
    person("HighRoller", -18.2, 2.35, 0, [0.30, 0.06, 0.08], "guest", "Private game, friend."),
    person("Cook", 14.4, 2.2, 180, [0.6, 0.6, 0.57], "clerk", "Staff only, friend."),
]

# Two sweeping cameras: one down the back hall past the counting-room door,
# one over the safe. They share a sweep period but start out of step.
cameras = [
    {"name": "CCTV-1", "at": [9.6, 3.35, -5.5], "yaw": 1.5708, "phase": 0.0},
    {"name": "CCTV-2", "at": [6.5, 3.3, -8.4], "yaw": 0.84, "phase": 5.0},
]


# ---------------------------------------------------------------------------
# The resort: the house above is the heart of a compound x -60..60, z -40..50.
# South: the forecourt with fountain, gate and cars. East: the ballroom, through
# the kitchen's pass. West: the pool terrace, through the VIP lounge. North: the
# service yard, with a back door into the office. Everything outside the house
# registers its footprint, so the posts can be audited before the engine loads.
SOLIDS = []


def solid(x0, z0, x1, z1):
    SOLIDS.append((min(x0, x1), min(z0, z1), max(x0, x1), max(z0, z1)))


def free(x, z, clear=0.45):
    return not any(s[0] - clear < x < s[2] + clear and s[1] - clear < z < s[3] + clear for s in SOLIDS)


def walkable_line(points, clear=0.4):
    bad = []
    for (xa, za), (xb, zb) in zip(points, points[1:] + points[:1]):
        steps = max(2, int(math.hypot(xb - xa, zb - za) / 0.25))
        for i in range(steps + 1):
            x, z = xa + (xb - xa) * i / steps, za + (zb - za) * i / steps
            if not free(x, z, clear):
                bad.append((round(x, 1), round(z, 1)))
                break
    return bad


def rwall(x0, z0, x1, z1, color, doors=(), height=WALL_H, thickness=0.25, **flags):
    wall(x0, z0, x1, z1, color, doors=doors, height=height, thickness=thickness, **flags)
    along_x = z0 == z1
    start, end = (x0, x1) if along_x else (z0, z1)
    edges = [start]
    for at, width in sorted(doors):
        edges += [at - width / 2, at + width / 2]
    edges.append(end)
    for lo, hi in zip(edges[0::2], edges[1::2]):
        if hi - lo > 0.01:
            solid(lo, z0 - thickness / 2, hi, z0 + thickness / 2) if along_x else solid(x0 - thickness / 2, lo, x0 + thickness / 2, hi)


def slab(x0, x1, z0, z1, color, step=8.0, y=-0.15, tall=0.3):
    nx = max(1, math.ceil((x1 - x0) / step))
    nz = max(1, math.ceil((z1 - z0) / step))
    for i in range(nx):
        for j in range(nz):
            xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
            za, zb = z0 + (z1 - z0) * j / nz, z0 + (z1 - z0) * (j + 1) / nz
            place.append(b(xb - xa, tall, zb - za, (xa + xb) / 2, y, (za + zb) / 2, color))


def roof(x0, x1, z0, z1, y, color="plaster"):
    nx = max(1, math.ceil((x1 - x0) / 8.0))
    nz = max(1, math.ceil((z1 - z0) / 8.0))
    for i in range(nx):
        for j in range(nz):
            xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
            za, zb = z0 + (z1 - z0) * j / nz, z0 + (z1 - z0) * (j + 1) / nz
            art((xb - xa) + 0.2, 0.2, (zb - za) + 0.2, (xa + xb) / 2, y, (za + zb) / 2, color)


def prop(name, x, z, hx, hz, y=0.0, **flags):
    put(name, x, z, y=y, **flags)
    solid(x - hx, z - hz, x + hx, z + hz)


def block(w, h, d, x, y, z, color, **flags):
    place.append(b(w, h, d, x, y, z, color, **flags))
    solid(x - w / 2, z - d / 2, x + w / 2, z + d / 2)


def aim(frm, to):
    return math.atan2(-(to[0] - frm[0]), -(to[2] - frm[2]))


EXTRA_DOORS = []
BRASS_DOOR = {"leaf": [0.25, 0.085, 0.06], "trim": [0.78, 0.58, 0.24]}
STEEL_DOOR = {"leaf": [0.15, 0.17, 0.2], "trim": [0.5, 0.52, 0.55]}


def real_door(x, z, width, turn, label, key=None, style=BRASS_DOOR):
    entry = {"at": [x, 0.0, z], "width": width, "turn": turn, "label": label}
    entry.update(style)
    if key:
        entry["lock"] = "key"
        entry["key"] = key
    EXTRA_DOORS.append(entry)


INTERIORS = [(-20, -14, 20, 10)]   # rain stays off wherever there is a roof
solid(-20.2, -14.2, 20.2, 10.2)
for x, z in ((17.8, 11.0), (-14.0, 11.0)):
    solid(x - 0.2, z - 0.2, x + 0.2, z + 0.2)

# New tiles
tiles["forecourt_lamp"] = [
    b(0.14, 4.2, 0.14, 0, 2.1, 0, "gold"),
    b(0.5, 0.5, 0.5, 0, 4.4, 0, "spotlight", art=True, glow=True),
    {"lamp": {"range": 8.0, "energy": 1.7}, "at": [0, 4.2, 0], "color": "warm"},
]
tiles["hedge"] = [
    b(3.0, 1.0, 0.9, 0, 0.5, 0, "walnut"),
    {"foliage": [3.1, 1.2, 1.0], "at": [0, 1.4, 0], "color": "leaf", "art": True},
]
tiles["lounger"] = [
    b(0.7, 0.4, 1.9, 0, 0.2, 0, "linen"),
    b(0.7, 0.45, 0.6, 0, 0.55, -0.7, "linen", art=True, tilt_x=-0.5),
]
tiles["parasol"] = [
    b(0.08, 2.4, 0.08, 0, 1.2, 0, "walnut"),
    b(2.6, 0.12, 2.6, 0, 2.5, 0, "paper_wall", art=True),
]
tiles["limo"] = [
    b(2.0, 1.2, 5.6, 0, 0.6, 0, "night"),
    b(1.8, 0.6, 3.2, 0, 1.4, 0.4, "glass", art=True),
    b(1.9, 0.1, 0.1, 0, 0.7, 2.82, "tail", art=True, glow=True),
]
tiles["van"] = [
    b(2.0, 2.2, 4.6, 0, 1.1, 0, "linen"),
    b(1.9, 0.7, 0.04, 0, 1.6, -2.3, "glass", art=True),
]
tiles["truck_trailer"] = [
    b(2.6, 3.0, 8.0, 0, 1.5, 0, "steel"),
    b(2.5, 0.1, 7.8, 0, 3.05, 0, "dark", art=True),
]
tiles["generator"] = [
    b(2.4, 1.6, 1.4, 0, 0.8, 0, "olive"),
    b(0.4, 0.5, 0.4, 0.8, 1.85, 0, "dark", art=True),
    b(2.0, 0.1, 0.04, 0, 1.2, 0.72, "signal", art=True),
]
tiles["bar_stool"] = [
    b(0.4, 0.7, 0.4, 0, 0.35, 0, "cushion"),
]
tiles["stage_piano"] = [
    b(1.6, 1.0, 1.9, 0, 0.5, 0, "night"),
    b(1.5, 0.06, 0.5, 0, 1.04, 0.7, "ivory", art=True),
]

# -- Ground and boundary ------------------------------------------------------------
CX0, CX1, CZ0, CZ1 = -60.0, 60.0, -40.0, 50.0
slab(CX0, CX1, 10, CZ1, "paving")                    # forecourt
slab(CX0, -20, -14, 10, "marble")                     # pool terrace
slab(CX0, CX1, CZ0, -14, "asphalt")                   # service yard
slab(-70, 70, CZ1, 62, "asphalt")                     # the street
slab(CX1, 70, CZ0, CZ1, "asphalt")
slab(-70, CX0, CZ0, CZ1, "asphalt")
# Drive: a darker lane from the gate round the fountain to the door.
art(8.0, 0.012, 26.0, -2.0, 0.007, 37.0, "asphalt")
art(60.0, 0.012, 7.0, -2.0, 0.007, 12.5, "asphalt")
rwall(CX0, CZ0, CX0, CZ1, "brick", height=4.6)
rwall(CX1, CZ0, CX1, CZ1, "brick", height=4.6)
rwall(CX0, CZ0, CX1, CZ0, "brick", doors=[(-30.0, 6.0)], height=4.6)
rwall(CX0, CZ1, CX1, CZ1, "brick", doors=[(-2.0, 8.0), (40.0, 1.6)], height=4.6)
real_door(-30.0, CZ0, 6.0, 0, "Delivery gate", "yard", STEEL_DOOR)
real_door(40.0, CZ1, 1.6, 0, "Staff gate", None, STEEL_DOOR)
for x in (-6.4, 2.4):
    block(0.7, 3.6, 0.7, x, 1.8, CZ1, "gold")
sign("THE GILDED LILY", -2.0, 4.0, CZ1 + 0.4, 70)
sign("STAFF", 40.0, 3.0, CZ1 + 0.3, 36)

# -- Forecourt -----------------------------------------------------------------------
# Fountain at (-2, 28): a round basin made of boxes, a column in the middle.
block(9.0, 0.7, 9.0, -2.0, 0.35, 28.0, "marble")
art(8.0, 0.06, 8.0, -2.0, 0.72, 28.0, "teal")
block(1.0, 2.6, 1.0, -2.0, 1.3, 28.0, "marble")
art(1.6, 0.2, 1.6, -2.0, 2.7, 28.0, "gold")
lamp(-2.0, 2.4, 28.0, 7.0, 1.2, "neon_blue")
# Hedges either side of the drive.
for x in (-14.0, -10.5, 10.5, 14.0):
    prop("hedge", x, 44.5, 1.5, 0.45)
for x in (-40.0, -34.0, -28.0, 28.0, 34.0, 44.0, 50.0):
    prop("hedge", x, 20.0, 1.5, 0.45)
# Cars at the kerb: limousines at the door, guests' cars along the wall.
prop("limo", 12.0, 22.0, 1.0, 2.8)
prop("limo", 17.0, 22.0, 1.0, 2.8)
for x, z in [(-55.0, 40.0), (-55.0, 33.0), (-55.0, 26.0), (-48.0, 42.0), (52.0, 40.0), (52.0, 33.0), (55.0, 26.0), (46.0, 42.0)]:
    prop("sedan", x, z, 0.9, 2.1)
prop("van", 36.0, 28.0, 1.0, 2.3)
# Valet podium and doorman stand at the front door.
block(1.2, 1.1, 0.6, -7.0, 0.55, 13.2, "walnut")
art(1.3, 0.06, 0.7, -7.0, 1.12, 13.2, "gold")
block(1.2, 1.1, 0.6, 3.0, 0.55, 13.2, "walnut")
art(1.3, 0.06, 0.7, 3.0, 1.12, 13.2, "gold")
for x in (-22.0, -4.0, 8.0, 24.0, 44.0, -44.0):
    prop("tub_plant", x, 12.4, 0.35, 0.35)
LAMP_SPOTS = [(-52, 48), (-30, 48), (-14, 38), (10, 38), (30, 48), (52, 48), (-52, 30), (-30, 28), (-14, 22), (22, 34),
              (50, 28), (-30, 14), (26, 14), (48, 14), (-52, 14)]
for x, z in LAMP_SPOTS:
    if free(x, z, 0.6):
        prop("forecourt_lamp", x, z, 0.2, 0.2)
    else:
        print("lamp skipped:", x, z)

# -- East wing: the ballroom (x 20..56, z -14..10) -----------------------------------
BX0, BX1 = 20.0, 56.0
INTERIORS.append((BX0, -14, BX1, 10))
slab(BX0, BX1, -14, 10, "marble", y=-0.14)
# the dance floor inlay
art(12.0, 0.012, 10.0, 38.0, 0.006, -1.0, "velvet")
art(12.4, 0.014, 0.1, 38.0, 0.007, -6.1, "gold")
art(12.4, 0.014, 0.1, 38.0, 0.007, 4.1, "gold")
rwall(BX0, -14, BX1, -14, "facade", doors=[(44.0, 1.6)], height=5.0)
rwall(BX1, -14, BX1, 10, "facade", height=5.0)
rwall(BX0, 10, BX1, 10, "facade", doors=[(38.0, 3.0)], height=5.0)
real_door(44.0, -14.0, 1.6, 0, "Stage door", "staff", STEEL_DOOR)
roof(BX0, BX1, -14, 10, 5.1)
sign("THE LILY ROOM", 38.0, 4.2, 10.5, 56)
# a stage at the east end, a bar along the north wall, round tables in two blocks
art(5.0, 0.14, 14.0, 53.0, 0.07, -2.0, "walnut")
art(5.0, 0.02, 14.0, 53.0, 0.15, -2.0, "wine")
prop("stage_piano", 53.5, -2.0, 0.8, 1.0, y=0.14)
block(8.0, 1.1, 0.8, 30.0, 0.55, -13.3, "walnut")
art(8.2, 0.07, 1.0, 30.0, 1.13, -13.3, "marble_dark")
for i in range(6):
    prop("bar_stool", 26.8 + i * 1.2, -12.2, 0.25, 0.25)
for x in (25.0, 32.0, 45.0):
    for z in (-9.0, 6.0):
        prop("poker_table", x, z, 0.9, 0.9)
for x, z in [(25.0, -1.0), (31.0, -1.0), (44.0, -9.0), (47.0, 6.0)]:
    prop("coffee_table", x, z, 0.5, 0.7)
for x, z in [(28.0, -5.0), (42.0, 0.0), (36.0, 8.0)]:
    place.append({"tile": "chandelier", "at": [x, 0.0, z]})
for x, z in [(26.0, -9.0), (38.0, -9.0), (50.0, -11.0), (26.0, 4.0), (38.0, 4.0), (47.0, 4.0)]:
    lamp(x, 4.2, z, 8.0, 1.5, "warm")
prop("tub_plant", 22.0, 9.0, 0.35, 0.35)
prop("tub_plant", 55.0, 9.0, 0.35, 0.35)
prop("tub_plant", 21.0, -13.0, 0.35, 0.35)
prop("tub_plant", 55.0, -13.0, 0.35, 0.35)

# -- West wing: the pool terrace (x -60..-20, z -14..10) ------------------------------
# Pool: a basin of boxes with the water laid in.
block(16.0, 0.5, 9.0, -40.0, 0.25, -3.0, "marble")
art(15.0, 0.05, 8.0, -40.0, 0.53, -3.0, "teal", glow=True)
lamp(-40.0, 0.7, -3.0, 9.0, 1.1, "neon_blue")
for x in (-48.0, -44.0, -36.0, -32.0):
    prop("lounger", x, 4.6, 0.4, 1.0)
    prop("parasol", x, 6.8, 0.2, 0.2)
for x in (-46.0, -34.0):
    prop("lounger", x, -9.0, 0.4, 1.0)
prop("hedge", -28.0, -13.0, 1.5, 0.45)
prop("hedge", -52.0, 9.4, 1.5, 0.45)
prop("tub_plant", -22.0, 8.5, 0.35, 0.35)
prop("tub_plant", -22.0, -12.5, 0.35, 0.35)
# The pool bar: a little building with a locked store room.
PBX0, PBX1, PBZ0, PBZ1 = -59.0, -51.0, -13.0, -6.0
INTERIORS.append((PBX0, PBZ0, PBX1, PBZ1))
slab(PBX0, PBX1, PBZ0, PBZ1, "wood", y=-0.14)
rwall(PBX0, PBZ0, PBX1, PBZ0, "brick", height=3.2)
rwall(PBX0, PBZ0, PBX0, PBZ1, "brick", height=3.2)
rwall(PBX1, PBZ0, PBX1, PBZ1, "brick", height=3.2)
rwall(PBX0, PBZ1, PBX1, PBZ1, "brick", doors=[(-55.0, 2.0)], height=3.2)
roof(PBX0, PBX1, PBZ0, PBZ1, 3.3)
block(5.0, 1.1, 0.7, -55.0, 0.55, -10.6, "walnut")
art(5.1, 0.07, 0.9, -55.0, 1.13, -10.6, "marble_dark")
lamp(-55.0, 2.8, -9.5, 5.0, 1.2, "amber")
prop("tub_plant", -58.2, -6.8, 0.35, 0.35)
sign("LILY POOL BAR", -55.0, 3.0, PBZ1 + 0.2, 28)
# garden wall between the terrace and the service yard, with a gate
rwall(CX0, -14, -20, -14, "brick", doors=[(-52.0, 1.4)], height=3.0)
real_door(-52.0, -14.0, 1.4, 0, "Garden gate", None, STEEL_DOOR)

# -- North: the service yard (x -60..60, z -40..-14) ------------------------------------
prop("truck_trailer", -40.0, -35.0, 1.4, 4.1)
prop("truck_trailer", -33.0, -35.0, 1.4, 4.1)
prop("van", -12.0, -34.0, 1.0, 2.4)
prop("van", 6.0, -34.0, 1.0, 2.4)
for x, z in [(-6.0, -28.0), (-4.0, -28.0), (14.0, -28.0)]:
    prop("dumpster", x, z, 1.2, 0.7)
for x, z in [(24.0, -37.0), (26.0, -37.0), (22.0, -37.0), (-20.0, -37.0), (-18.0, -37.0)]:
    prop("crate_stack", x, z, 0.6, 0.6)
for x, z in [(-56.0, -20.0), (-56.0, -27.0), (-56.0, -34.0), (54.0, -20.0), (54.0, -27.0)]:
    prop("sedan", x, z, 0.9, 2.1)
# Generator shed (x 32..42, z -32..-24): the one place worth sabotaging.
GX0, GX1, GZ0, GZ1 = 32.0, 42.0, -32.0, -24.0
INTERIORS.append((GX0, GZ0, GX1, GZ1))
slab(GX0, GX1, GZ0, GZ1, "tile", y=-0.14)
rwall(GX0, GZ0, GX1, GZ0, "brick", height=3.4)
rwall(GX0, GZ0, GX0, GZ1, "brick", height=3.4)
rwall(GX1, GZ0, GX1, GZ1, "brick", height=3.4)
rwall(GX0, GZ1, GX1, GZ1, "brick", doors=[(37.0, 1.4)], height=3.4)
real_door(37.0, GZ1, 1.4, 0, "Generator shed", "yard", STEEL_DOOR)
roof(GX0, GX1, GZ0, GZ1, 3.5)
prop("generator", 35.0, -29.5, 1.3, 0.8)
prop("generator", 39.0, -29.5, 1.3, 0.8)
lamp(37.0, 2.8, -28.0, 6.0, 1.2, "cool")
sign("GENERATORS", 37.0, 3.0, GZ1 + 0.2, 26)
# lamps along the yard
for x, z in [(-50, -16), (-26, -17), (-4, -16), (18, -20), (44, -18), (54, -34), (-48, -38), (-12, -40 + 2), (14, -38), (30, -38)]:
    if free(x, z, 0.6):
        prop("forecourt_lamp", x, z, 0.2, 0.2)
    else:
        print("lamp skipped:", x, z)
for x, z in [(-48, 0), (-30, 9.4), (-24, -10), (-36, -12.5)]:
    if free(x, z, 0.6):
        prop("forecourt_lamp", x, z, 0.2, 0.2)
    else:
        print("lamp skipped:", x, z)

# -- People, jobs, cameras ---------------------------------------------------------
EXTRA_STASHES = [(-55.4, -12.55), (48.5, -13.55)]
# (the pool bar store room is behind the counter, the ballroom one on the bar wall)
for x, z in EXTRA_STASHES:
    place.append(b(0.9, 2.0, 0.6, x, 1.0, z, "gunmetal"))
    art(0.03, 1.8, 0.03, x, 1.0, z + 0.31, "night")
    art(0.04, 0.18, 0.05, x - 0.12, 1.05, z + 0.33, "brass")
    art(0.04, 0.18, 0.05, x + 0.12, 1.05, z + 0.33, "brass")
    art(0.5, 0.12, 0.02, x, 1.75, z + 0.31, "amber")
    solid(x - 0.45, z - 0.3, x + 0.45, z + 0.3)

side_objectives += [
    {"label": "Copy the guest list", "action": "Copy the guest list", "at": [-7.0, 1.0, 13.0], "seconds": 2.6},
    {"label": "Tag the owner's limousine", "action": "Tag the limousine", "at": [14.5, 0.9, 22.0], "seconds": 3.0},
    {"label": "Bug the ballroom stage", "action": "Plant the bug", "at": [52.0, 1.3, -6.0], "seconds": 3.0},
    {"label": "Sabotage the generators", "action": "Sabotage the generators", "at": [37.0, 1.2, -29.8], "seconds": 3.6},
]

guards += [
    {"name": "GuardGateL", "at": [-8.0, 0.05, 46.0], "patrol": [[-8.0, 46.0], [-8.0, 40.0]]},
    {"name": "GuardGateR", "at": [4.0, 0.05, 46.0], "patrol": [[4.0, 46.0], [4.0, 40.0]]},
    {"name": "GuardDoorman", "at": [-2.0, 0.05, 13.6], "patrol": [[-2.0, 13.6], [-2.0, 14.8]]},
    {"name": "GuardForecourtW", "at": [-50.0, 0.05, 22.0], "patrol": [[-50.0, 22.0], [-20.0, 22.0], [-20.0, 46.0], [-50.0, 46.0]]},
    {"name": "GuardForecourtE", "at": [26.0, 0.05, 46.0], "patrol": [[26.0, 46.0], [57.5, 46.0], [57.5, 23.0], [26.0, 23.0]]},
    {"name": "GuardBall", "at": [24.0, 0.05, 1.5], "patrol": [[24.0, 1.5], [48.0, 1.5]]},
    {"name": "GuardBallBack", "at": [24.0, 0.05, -4.0], "patrol": [[24.0, -4.0], [24.0, 4.0], [34.0, 4.0], [34.0, -4.0]], "keys": [{"id": "staff", "label": "Back office / stage door"}]},
    {"name": "GuardPool", "at": [-50.0, 0.05, 8.0], "patrol": [[-50.0, 8.0], [-26.0, 8.0], [-26.0, -11.5], [-50.0, -11.5]]},
    {"name": "GuardYardW", "at": [-50.0, 0.05, -20.0], "patrol": [[-50.0, -20.0], [-20.0, -20.0], [-20.0, -28.0], [-50.0, -28.0]]},
    {"name": "GuardYardE", "at": [20.0, 0.05, -20.0], "patrol": [[20.0, -20.0], [52.0, -20.0], [52.0, -34.0], [20.0, -34.0]]},
    {"name": "GuardLoading", "kind": "heavy", "at": [-4.0, 0.05, -18.0], "patrol": [[-4.0, -18.0], [14.0, -18.0], [14.0, -24.0], [-4.0, -24.0]], "keys": [{"id": "yard", "label": "Delivery gate / generators"}]},
]

civilians += [
    person("DoormanSouth", -5.5, 12.0, 180, VEST, "clerk", "Evening, sir. Members only."),
    person("Valet", 6.0, 16.0, 0, [0.3, 0.05, 0.07], "guest", "Keys at the stand, please."),
    person("GuestFountain", -9.5, 30.0, 90, [0.2, 0.16, 0.22], "guest", "Is it always this wet?"),
    person("GuestPair", 6.0, 34.0, 270, [0.28, 0.2, 0.12], "guest", "We are meeting the owner."),
    person("Chauffeur", 15.0, 26.5, 180, [0.08, 0.08, 0.1], "guest", "Waiting on the boss."),
    person("Bartender", 34.8, -12.2, 180, VEST, "clerk", "What can I get you?"),
    person("Pianist", 52.0, -2.0, 90, [0.06, 0.06, 0.08], "handler", "Requests are extra."),
    person("GuestBallA", 32.0, -7.4, 0, [0.28, 0.1, 0.16], "guest", "Divine. Utterly."),
    person("GuestBallB", 45.0, 7.6, 180, [0.14, 0.2, 0.25], "guest", "This waltz is too slow."),
    person("PoolBarman", -57.6, -11.8, 180, VEST, "clerk", "Last orders."),
    person("Swimmer", -40.0, 3.0, 90, [0.55, 0.5, 0.4], "guest", "The water's warm."),
    person("Driver", -56.0, -23.0, 0, [0.1, 0.1, 0.12], "guest", "Delivery's late."),
    person("Mechanic", 38.0, -22.0, 0, [0.22, 0.26, 0.2], "clerk", "Generators drone all night."),
]

cctv_new = [
    ("CCTV-FRONT", (-12.0, 4.6, 10.9), (-4.0, 0.0, 26.0), 0.0),
    ("CCTV-BALL", (22.0, 4.6, 8.8), (40.0, 0.0, -4.0), 3.0),
    ("CCTV-YARD", (0.0, 3.8, -14.6), (0.0, 0.0, -30.0), 6.0),
    ("CCTV-POOL", (-22.0, 3.4, -12.6), (-40.0, 0.0, 2.0), 2.0),
]
for name, at, target, phase in cctv_new:
    cameras.append({"name": name, "at": list(at), "yaw": round(aim(at, target), 3), "phase": phase})

SPAWN = (40.0, 0.05, 53.5)
more_supplies = [[-26.0, 0.05, 14.0], [26.0, 0.05, -12.0], [-52.0, 0.05, -9.0], [46.0, 0.05, 22.0]]
supplies_all = [[13.2, 0.05, 8.6], [-18.6, 0.05, 8.4]] + more_supplies


def audit():
    out = []
    for g in guards:
        pts = [tuple(p) for p in g["patrol"]]
        if g["name"] in ("GuardFloor", "GuardHall", "GuardVip", "GuardCounting"):
            continue
        for p in pts:
            if not free(p[0], p[1], 0.4):
                out.append(f"{g['name']} stands in a solid at {p}")
        for bad in walkable_line([list(p) for p in pts], 0.38):
            out.append(f"{g['name']} patrol blocked near {bad}")
    for p in civilians:
        x, z = p["at"][0], p["at"][2]
        inside_house = -20 < x < 20 and -14 < z < 10
        if not inside_house and not free(x, z, 0.35):
            out.append(f"civilian {p['name']} in a solid")
    for s in more_supplies:
        if not free(s[0], s[2], 0.35):
            out.append(f"supply blocked {s}")
    if not free(SPAWN[0], SPAWN[2], 0.4):
        out.append("spawn blocked")
    return out


for line in audit():
    print("AUDIT:", line)
EXTRA_DOORS += [
    dict({"at": [-20.0, 0.0, 6.5], "width": 1.6, "turn": 90, "label": "Terrace door"}, **BRASS_DOOR),
    dict({"at": [20.0, 0.0, 7.8], "width": 1.6, "turn": 90, "label": "Kitchen pass"}, **STEEL_DOOR),
    dict({"at": [-9.0, 0.0, -14.0], "width": 1.4, "turn": 0, "label": "Back office", "lock": "key", "key": "staff"}, **STEEL_DOOR),
]

casino = {
    "moment": {"notice_line": "AGENT / Shift change coming. The man in the counting room is due a break.", "start_line": "AGENT / They are handing over in the staff corridor. His post is empty.", "first": 75, "every": 180, "notice": 25, "length": 35, "face": [-10, -11], "guards": [["GuardCounting", -9.2, -11.0], ["GuardVip", -11.0, -11.0], ["GuardHall", -10.0, -12.4]], "chatter": ["Long night?", "Table six owes again.", "Sign the sheet.", "Your turn for coffee."]},
    "tiles": "res://data/tiles/casino.json",
    "guards": guards,
    "civilians": civilians,
    "cameras": cameras,
    "doors": [dict({"at": [x, 0.0, z], "width": width, "turn": 0, "label": label, "leaf": [0.25, 0.085, 0.06], "trim": [0.78, 0.58, 0.24]}, **({"lock": lock, "key": key} if lock else {})) for (x, z), width, lock, key, label in DOOR_SPOTS] + EXTRA_DOORS,
    "supplies": supplies_all,
    "stashes": [[x, 0.05, z + 0.95] for x, z in STASHES + EXTRA_STASHES],
    "interiors": [list(r) for r in INTERIORS],
    "side_objectives": side_objectives,
    "place": place,
}


def dump(path, data):
    with open(path, "w") as handle:
        json.dump(data, handle, indent="\t", separators=(",", ": "))
        handle.write("\n")


dump("data/tiles/casino.json", library)
dump("data/maps/casino.json", casino)
print("parts:", len(place), "tiles:", len(tiles))
