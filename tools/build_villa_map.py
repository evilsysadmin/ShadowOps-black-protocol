#!/usr/bin/env python3
"""Generates data/maps/villa.json and data/tiles/villa.json (Salt Villa).

A financier's estate above the sea: coast road, front garden, the house with a
locked study, a pool terrace, a service yard, an olive grove and a boathouse with
its jetty. The level is plain data (docs/maps.md) and this script is the author's
pencil. Run from the repository root:  python3 tools/build_villa_map.py
"""
import json
import math
import random

interior = json.load(open("data/tiles/interior.json"))
casino = json.load(open("data/tiles/casino.json"))
docks = json.load(open("data/tiles/docks.json"))
rng = random.Random(1178)

palette = {}
for library in (docks, casino, interior):
    palette.update(library["palette"])
palette.update({
    "stucco": {"rgb": [0.56, 0.49, 0.39], "roughness": 0.8, "surface": "plaster"},
    "stucco_trim": {"rgb": [0.70, 0.66, 0.57], "roughness": 0.7, "surface": "plaster"},
    "terracotta": {"rgb": [0.40, 0.16, 0.09], "roughness": 0.7, "surface": "tile"},
    # A flat painted ceiling: the plaster texture reads as cloud overhead.
    "ceiling": {"rgb": [0.50, 0.44, 0.34], "roughness": 0.95},
    "papered": {"rgb": [0.52, 0.40, 0.25], "roughness": 0.85, "surface": "wallpaper"},
    "study_green": {"rgb": [0.13, 0.30, 0.23], "roughness": 0.85, "surface": "wallpaper"},
    "lawn": {"rgb": [0.055, 0.125, 0.065], "roughness": 0.95},
    "gravel": {"rgb": [0.33, 0.29, 0.23], "roughness": 0.9, "surface": "concrete"},
    "flagstone": {"rgb": [0.34, 0.31, 0.26], "roughness": 0.55, "surface": "paving"},
    "pool": {"rgb": [0.03, 0.30, 0.40], "roughness": 0.06, "metallic": 0.4, "water": "pool"},
    "sea": {"rgb": [0.012, 0.045, 0.085], "roughness": 0.08, "metallic": 0.4, "water": "sea"},
    "planks": {"rgb": [0.24, 0.16, 0.10], "roughness": 0.6, "surface": "wood_planks"},
    "olive_leaf": [0.20, 0.27, 0.16],
    "trunk": [0.16, 0.11, 0.07],
    "white_hull": {"rgb": [0.66, 0.68, 0.70], "roughness": 0.3},
    "mirror": {"rgb": [0.20, 0.22, 0.24], "roughness": 0.04, "metallic": 0.9},
})


def b(w, h, d, x, y, z, color, **flags):
    part = {"box": [w, h, d], "at": [x, y, z], "color": color}
    part.update(flags)
    return part


tiles = {}


def borrow(library, *names):
    for name in names:
        tiles[name] = library["tiles"][name]


borrow(interior, "cypress", "hedge", "fountain", "bench", "dining_table", "kitchen_island", "kitchen_counter",
       "shelving", "office_desk", "bookcase", "lounge_sofa", "coffee_table", "planter", "wall_screens",
       "side_desk", "server_case", "file_cabinet", "box_pile", "crate_stack", "dumpster", "lamp_post",
       "push_cart", "extinguisher", "sedan", "sedan_b", "sedan_c", "sedan_d", "van", "tank", "pallet")
borrow(casino, "lounger", "parasol", "limo", "chandelier", "pendant", "stage_piano", "painting", "painting_x",
       "tub_plant", "vault_safe", "generator", "bar_stool", "forecourt_lamp")
tiles["clipped_hedge"] = casino["tiles"]["hedge"]
borrow(docks, "locker", "barrel_trio")
# The casino's house bar, facing the pool.
tiles["drinks_bar"] = interior["tiles"]["bar_counter"]

tiles["olive_tree"] = [
    {"cylinder": {"top": 0.13, "bottom": 0.22, "height": 1.5}, "at": [0, 0.75, 0], "color": "trunk"},
    {"foliage": [2.3, 1.2, 2.3], "at": [0, 2.0, 0], "color": "olive_leaf"},
    {"foliage": [1.5, 0.9, 1.5], "at": [0.45, 2.6, -0.25], "color": "olive_leaf"},
    b(0.4, 1.5, 0.4, 0, 0.75, 0, "trunk", hidden=True),
]
tiles["statue"] = [
    b(0.9, 0.9, 0.9, 0, 0.45, 0, "stone"),
    b(1.05, 0.12, 1.05, 0, 0.96, 0, "stucco_trim", art=True),
    {"lathe": [[0, 1.0], [0.34, 1.0], [0.26, 1.5], [0.17, 1.9], [0.25, 2.2], [0.12, 2.4], [0.17, 2.55], [0.12, 2.72], [0, 2.78]],
     "segments": 14, "at": [0, 0, 0], "color": "marble"},
]
tiles["urn"] = [
    b(0.6, 0.5, 0.6, 0, 0.25, 0, "stone"),
    {"lathe": [[0, 0.5], [0.2, 0.5], [0.12, 0.62], [0.34, 0.95], [0.38, 1.05], [0, 1.05]], "segments": 14, "at": [0, 0, 0], "color": "terracotta"},
    {"foliage": [0.7, 0.55, 0.7], "at": [0, 1.3, 0], "color": "olive_leaf"},
]
tiles["column"] = [
    b(0.6, 0.2, 0.6, 0, 0.1, 0, "stucco_trim"),
    {"lathe": [[0.24, 0.2], [0.2, 0.34], [0.17, 3.0], [0.24, 3.2], [0.3, 3.3], [0, 3.3]], "segments": 14, "at": [0, 0, 0], "color": "stucco_trim"},
    b(0.36, 3.2, 0.36, 0, 1.6, 0, "stucco_trim", hidden=True),
]
def a(w, h, d, x, y, z, color, **flags):
    """A part that is only seen: trim, cushions, bottles."""
    return b(w, h, d, x, y, z, color, art=True, **flags)


def lathe(profile, x, y, z, color, segments=12, **flags):
    return dict({"lathe": profile, "segments": segments, "at": [x, y, z], "color": color, "art": True}, **flags)


def turned(parts, quarter):
    """The same piece facing another way: 0 faces +x, 1 -z, 2 -x, 3 +z."""
    out = []
    for part in parts:
        copy = dict(part)
        x, y, z = part["at"]
        for _ in range(quarter):
            x, z = z, -x
        copy["at"] = [x, y, z]
        if "box" in part and quarter % 2:
            w, h, d = part["box"]
            copy["box"] = [d, h, w]
        out.append(copy)
    return out


def facing(name, parts):
    for quarter, side in enumerate(("px", "nz", "nx", "pz")):
        tiles["%s_%s" % (name, side)] = turned(parts, quarter)


# A sun lounger in teak: slats, a fat cushion, the back raised, a towel thrown
# on it and a little table with a drink alongside. It faces +x (the head is at -x).
facing("lounger", [
    b(1.9, 0.34, 0.68, 0, 0.17, 0, "planks", hidden=True),
    a(1.95, 0.07, 0.72, 0, 0.30, 0, "planks"),
    a(0.08, 0.30, 0.07, -0.88, 0.15, -0.30, "planks"), a(0.08, 0.30, 0.07, -0.88, 0.15, 0.30, "planks"),
    a(0.08, 0.30, 0.07, 0.86, 0.15, -0.30, "planks"), a(0.08, 0.30, 0.07, 0.86, 0.15, 0.30, "planks"),
    a(1.9, 0.04, 0.05, 0, 0.36, -0.36, "walnut"), a(1.9, 0.04, 0.05, 0, 0.36, 0.36, "walnut"),
    a(1.22, 0.11, 0.62, 0.31, 0.39, 0, "linen"),
    a(0.01, 0.115, 0.625, 0.0, 0.39, 0, "piping"), a(0.01, 0.115, 0.625, 0.45, 0.39, 0, "piping"),
    a(0.30, 0.11, 0.62, -0.42, 0.46, 0, "linen"), a(0.26, 0.11, 0.62, -0.66, 0.58, 0, "linen"),
    a(0.22, 0.11, 0.62, -0.86, 0.72, 0, "linen"), a(0.20, 0.13, 0.42, -0.92, 0.86, 0, "piping"),
    a(0.34, 0.03, 0.66, 0.55, 0.46, 0, "cushion"),
    lathe([[0, 0], [0.16, 0], [0.03, 0.04], [0.025, 0.42], [0.2, 0.45], [0.2, 0.47], [0, 0.47]], -0.35, 0, 0.66, "chrome"),
    lathe([[0, 0.47], [0.035, 0.47], [0.01, 0.53], [0.05, 0.62], [0.045, 0.63], [0, 0.63]], -0.33, 0, 0.64, "glass", 8),
])
# An armchair: deep seat, rolled arms, on short brass feet. It faces +x.
facing("armchair", [
    b(0.9, 0.8, 0.9, 0, 0.4, 0, "teal", hidden=True),
    a(0.86, 0.24, 0.66, 0.02, 0.24, 0, "wine"), a(0.66, 0.12, 0.62, 0.08, 0.42, 0, "velvet"),
    a(0.20, 0.72, 0.66, -0.36, 0.70, 0, "wine"), a(0.10, 0.44, 0.54, -0.22, 0.70, 0, "velvet"),
    a(0.86, 0.34, 0.15, 0.02, 0.51, -0.40, "wine"), a(0.86, 0.34, 0.15, 0.02, 0.51, 0.40, "wine"),
    a(0.06, 0.12, 0.06, 0.38, 0.06, -0.36, "brass"), a(0.06, 0.12, 0.06, 0.38, 0.06, 0.36, "brass"),
    a(0.06, 0.12, 0.06, -0.36, 0.06, -0.36, "brass"), a(0.06, 0.12, 0.06, -0.36, 0.06, 0.36, "brass"),
])
# A sideboard with a lamp, a bowl and bottles on it. Its back is at -x.
facing("sideboard", [
    b(0.55, 0.9, 2.0, 0, 0.45, 0, "mahogany"),
    a(0.62, 0.05, 2.1, 0, 0.93, 0, "walnut"),
    a(0.02, 0.62, 0.56, 0.285, 0.46, -0.64, "walnut"), a(0.02, 0.62, 0.56, 0.285, 0.46, 0, "walnut"), a(0.02, 0.62, 0.56, 0.285, 0.46, 0.64, "walnut"),
    a(0.03, 0.10, 0.03, 0.30, 0.48, -0.40, "brass"), a(0.03, 0.10, 0.03, 0.30, 0.48, 0.24, "brass"), a(0.03, 0.10, 0.03, 0.30, 0.48, 0.40, "brass"),
    lathe([[0, 0.955], [0.11, 0.955], [0.025, 1.0], [0.02, 1.28], [0, 1.28]], 0, 0, -0.72, "brass"),
    lathe([[0, 1.22], [0.17, 1.22], [0.11, 1.46], [0, 1.46]], 0, 0, -0.72, "warm", glow=True),
    lathe([[0, 0.955], [0.08, 0.955], [0.19, 1.05], [0.17, 1.06], [0, 1.0]], 0, 0, 0.05, "gold"),
    lathe([[0, 0.955], [0.05, 0.955], [0.05, 1.17], [0.018, 1.22], [0.018, 1.30], [0, 1.30]], 0.04, 0, 0.55, "green", 8),
    lathe([[0, 0.955], [0.05, 0.955], [0.05, 1.14], [0.018, 1.19], [0.018, 1.26], [0, 1.26]], -0.08, 0, 0.72, "wine", 8),
])
tiles["globe"] = [
    b(0.5, 1.1, 0.5, 0, 0.55, 0, "walnut", hidden=True),
    lathe([[0, 0], [0.28, 0], [0.06, 0.08], [0.04, 0.62], [0.1, 0.66], [0, 0.66]], 0, 0, 0, "walnut"),
    lathe([[0, 0.66], [0.17, 0.7], [0.27, 0.82], [0.3, 0.94], [0.27, 1.06], [0.17, 1.18], [0, 1.22]], 0, 0, 0, "teal", 18),
    lathe([[0.31, 0.93], [0.33, 0.94], [0.31, 0.95], [0.31, 0.93]], 0, 0, 0, "brass", 18),
]
# Something on every party table: flowers, a bottle on ice and two plates.
dressing = [
    lathe([[0, 0.94], [0.05, 0.94], [0.075, 1.02], [0.035, 1.1], [0.05, 1.14], [0, 1.14]], -0.2, 0, 0.16, "gold", 10),
    {"foliage": [0.26, 0.18, 0.26], "at": [-0.2, 1.22, 0.16], "color": "leaf"},
    a(0.07, 0.05, 0.07, -0.22, 1.28, 0.14, "velvet"), a(0.06, 0.05, 0.06, -0.14, 1.26, 0.20, "linen"), a(0.06, 0.05, 0.06, -0.25, 1.25, 0.22, "velvet"),
    lathe([[0, 0.94], [0.08, 0.94], [0.11, 1.1], [0.095, 1.1], [0, 1.0]], 0.17, 0, -0.2, "chrome", 12),
    lathe([[0, 0.98], [0.042, 0.98], [0.042, 1.18], [0.015, 1.23], [0.015, 1.3], [0, 1.3]], 0.17, 0, -0.2, "green", 8),
    lathe([[0, 0.94], [0.11, 0.94], [0.12, 0.955], [0, 0.948]], 0.28, 0, 0.22, "ivory", 12),
    lathe([[0, 0.94], [0.11, 0.94], [0.12, 0.955], [0, 0.948]], -0.3, 0, -0.14, "ivory", 12),
]

# A guest table: white cloth, two glasses and a candle.
tiles["party_table"] = [
    b(0.8, 0.9, 0.8, 0, 0.45, 0, "linen", hidden=True),
    {"lathe": [[0, 0], [0.3, 0.02], [0.06, 0.1], [0.06, 0.85], [0.52, 0.9], [0.52, 0.94], [0, 0.94]], "segments": 16, "at": [0, 0, 0], "color": "linen"},
    b(0.06, 0.16, 0.06, 0.18, 1.02, 0.05, "glass", art=True),
    b(0.06, 0.16, 0.06, -0.12, 1.02, -0.18, "glass", art=True),
    b(0.04, 0.1, 0.04, -0.05, 0.99, 0.1, "candle", art=True, glow=True),
] + dressing
# A string of festoon bulbs between two thin poles, 8 m along x.
tiles["festoon"] = [
    b(0.07, 3.3, 0.07, -4.0, 1.65, 0, "iron"),
    b(0.07, 3.3, 0.07, 4.0, 1.65, 0, "iron"),
    b(8.0, 0.015, 0.015, 0, 3.22, 0, "iron", art=True),
] + [b(0.09, 0.12, 0.09, -3.5 + i, 3.12 - 0.12 * math.sin(math.pi * (i + 0.5) / 8), 0, "warm", art=True, glow=True) for i in range(8)]
tiles["terrace_lamp"] = [
    b(0.1, 2.6, 0.1, 0, 1.3, 0, "iron"),
    b(0.3, 0.34, 0.3, 0, 2.75, 0, "warm", art=True, glow=True),
    b(0.42, 0.06, 0.42, 0, 2.96, 0, "iron", art=True),
    {"lamp": {"range": 6.5, "energy": 1.7}, "at": [0, 2.5, 0], "color": "warm"},
]
# A launch, 2.6 m in the beam and 7 m long, bow at -z.
tiles["launch"] = [
    b(2.6, 0.7, 5.4, 0, 0.0, 0.6, "white_hull"),
    b(1.9, 0.7, 1.2, 0, 0.0, -2.6, "white_hull"),
    b(0.9, 0.7, 0.7, 0, 0.0, -3.4, "white_hull"),
    b(2.66, 0.12, 5.46, 0, 0.2, 0.6, "hull_red", art=True),
    b(1.8, 0.7, 2.0, 0, 0.7, 0.4, "white_hull"),
    b(1.82, 0.3, 1.6, 0, 0.82, 0.3, "glass", art=True),
    b(2.0, 0.08, 2.2, 0, 1.1, 0.4, "planks", art=True),
    b(0.3, 0.5, 0.4, 0, 0.3, 3.45, "dark", art=True),
]

place = []
WALL_H = 3.4
MAX_RUN = 10.0


def wall(x0, z0, x1, z1, color, doors=(), height=WALL_H, thickness=0.35, y=0.0, **flags):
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


def slab(x0, x1, z0, z1, color, step=8.0, y=-0.15, h=0.3, **flags):
    """Ground in squares of at most 8 m, so no one mesh meets every lamp on the estate."""
    nx = max(1, math.ceil((x1 - x0) / step - 1e-6))
    nz = max(1, math.ceil((z1 - z0) / step - 1e-6))
    for i in range(nx):
        for j in range(nz):
            xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
            za, zb = z0 + (z1 - z0) * j / nz, z0 + (z1 - z0) * (j + 1) / nz
            place.append(b(round(xb - xa, 3), h, round(zb - za, 3), round((xa + xb) / 2, 3), y, round((za + zb) / 2, 3), color, **flags))


def put(name, x, z, y=0.0):
    place.append({"tile": name, "at": [x, y, z]})


def box(w, h, d, x, y, z, color, **flags):
    place.append(b(w, h, d, x, y, z, color, **flags))


def lamp(x, y, z, color, reach, energy, **extra):
    place.append({"lamp": dict({"range": reach, "energy": energy}, **extra), "at": [x, y, z], "color": color})


def sign(text, x, y, z, size=44, turn=None):
    entry = {"sign": text, "at": [x, y, z], "size": size}
    if turn:
        entry["turn"] = turn
    place.append(entry)


# ---------------------------------------------------------------- ground
slab(-55, 55, 42, 60, "asphalt")
slab(-55, 55, 6, 42, "lawn")
slab(-55, -22, -32, 6, "flagstone")
slab(22, 55, -32, 6, "gravel")
slab(-22, 22, -32, -28, "flagstone")
slab(-55, 34, -50, -32, "lawn")
slab(34, 50, -40, -32, "gravel")
slab(50, 55, -50, -32, "lawn")
# The house floors, room by room.
slab(-6, 6, -12, 6, "marble", step=6)
slab(-22, -6, -12, 6, "walnut")
slab(6, 22, -12, 6, "walnut")
slab(-22, 10, -16, -12, "marble_dark")
slab(10, 22, -28, -12, "tile")
slab(-22, -10, -28, -16, "carpet")
slab(-10, 2, -28, -16, "carpet")
slab(2, 10, -28, -16, "concrete")
# Boathouse floor and jetty.
slab(34, 50, -52, -40, "planks")
slab(37, 43, -64, -52, "planks", step=6)
# Paths laid on the grounds: driveway, the terrace walk and the way to the boats.
slab(-3.5, 3.5, 6, 42, "gravel", y=0.0, h=0.04, art=True)
slab(-22, -5, 12, 15, "gravel", y=0.0, h=0.04, art=True)
slab(5, 34, -38, -35, "gravel", y=0.0, h=0.04, art=True)
slab(40, 44, -40, -32, "gravel", y=0.0, h=0.04, art=True)
# Road markings.
for x in range(-52, 55, 8):
    box(3.0, 0.02, 0.18, x, 0.015, 52, "paper", art=True)
# The sea, below the cliff and round the jetty.
for x0 in range(-80, 81, 20):
    for z0 in range(-110, -52, 20):
        box(20.0, 0.1, min(20.0, -52 - z0), x0, -0.75, z0 + min(20.0, -52 - z0) / 2, "sea", art=True, solid=False)
# The rock face under the parapet.
for x in range(-52, 34, 8):
    box(8.0, 1.6, 0.8, x, -0.95, -50.4, "stone", art=True, solid=False)

# ---------------------------------------------------------------- the edges of the world
wall(-55, 60, 55, 60, "stone", height=2.6, thickness=0.5)
wall(-55, -50, -55, 60, "stone", height=3.0, thickness=0.5)
wall(55, -50, 55, 60, "stone", height=3.0, thickness=0.5)
# The cliff parapet: low enough to see the water, too high to step over.
wall(-55, -50, 34, -50, "stone", height=1.0, thickness=0.45)
wall(50, -50, 55, -50, "stone", height=1.0, thickness=0.45)
# The estate wall on the road: the main gate stands open for the party.
wall(-55, 42, -3, 42, "stucco", doors=[(-30, 1.4)], height=3.2, thickness=0.45)
wall(3, 42, 55, 42, "stucco", height=3.2, thickness=0.45)
for x in (-3.4, 3.4):
    box(0.9, 4.0, 0.9, x, 2.0, 42, "stucco_trim")
    box(1.1, 0.2, 1.1, x, 4.1, 42, "stone", art=True)
    box(0.34, 0.34, 0.34, x, 4.4, 42, "warm", art=True, glow=True)
    lamp(x, 3.4, 43.0, "warm", 7.0, 1.6)
sign("SALT VILLA", 7.5, 2.4, 42.26, 70)
sign("PRIVATE ROAD", -14.0, 2.2, 42.26, 40)

# ---------------------------------------------------------------- the coast road
for x in (-42, -20, 24, 44):
    put("lamp_post", x, 58.4)
put("sedan", -40, 46.0)
put("sedan_c", -33, 46.0)
put("sedan_d", 22, 46.0)
put("van", 40, 46.5)
put("sedan_b", 33, 56.0)
for x in (-50, -26, 12, 48):
    put("cypress", x, 58.6)

# ---------------------------------------------------------------- front garden
put("fountain", 0, 24)
for side in (-1, 1):
    for z in (10, 16, 32, 38):
        put("cypress", side * 6.2, z)
    for z in (13, 35):
        put("forecourt_lamp", side * 4.6, z)
    put("urn", side * 2.6, 8.2)
    for z in (19, 29):
        put("bench", side * 7.5, z)
# Parterres: waist-high rows to move behind, taller clipped walls further out.
for x in (12, 16, 20):
    for z in (15, 21, 27):
        put("hedge", x, z)
        put("hedge", -x, z + 1.5)
for x in (28, 31.2, 34.4):
    put("clipped_hedge", x, 18)
    put("clipped_hedge", x + 8, 31)
for z in (11, 14.2):
    put("clipped_hedge", -27, z)
put("statue", 14, 33)
put("statue", -14, 18.5)
put("statue", 40, 20)
put("festoon", -14, 8.5)
put("festoon", 14, 8.5)
lamp(-14, 2.8, 9.0, "warm", 7.0, 1.3)
lamp(14, 2.8, 9.0, "warm", 7.0, 1.3)
put("terrace_lamp", 30, 26)
put("terrace_lamp", 44, 12)
put("terrace_lamp", -22, 39)
for x, z in ((8, 14.5), (-9, 33), (24, 38), (46, 36), (48, 24), (-52, 40), (-52, 8), (52, 8), (52, 40), (20, 10)):
    put("cypress", x, z)
# The guests' cars.
put("limo", -20, 34)
put("sedan_b", -24.5, 34)
put("sedan", -16, 34)

# The garage, open to the drive.
wall(-50, 16, -32, 16, "stucco")
wall(-50, 36, -32, 36, "stucco")
wall(-50, 16, -50, 36, "stucco")
for z in (16, 22.7, 29.3, 36):
    box(0.4, WALL_H, 0.4, -32, WALL_H / 2, z, "stucco_trim")
slab(-50.3, -31.7, 15.7, 36.3, "terracotta", step=8, y=3.55, h=0.3)
put("sedan_d", -43, 20)
put("sedan_c", -43, 26)
put("limo", -37, 31.5)
put("shelving", -49.4, 22)
put("shelving", -49.4, 25)
put("barrel_trio", -34, 35.2)
put("box_pile", -48.8, 33)
put("locker", -47, 16.55)
lamp(-41, 3.0, 26, "cool", 8.0, 1.5)
box(1.2, 0.08, 0.2, -41, 3.32, 26, "cool", art=True, glow=True)

# The gate lodge, inside the wall by the gate.
wall(9, 34, 17, 34, "stucco")
wall(9, 34, 9, 42, "stucco", doors=[(38, 1.4)])
wall(17, 34, 17, 42, "stucco")
slab(8.7, 17.3, 33.7, 42.2, "terracotta", step=6, y=3.55, h=0.3)
put("side_desk", 14.8, 34.7)
put("wall_screens", 13.0, 34.23, 1.9)
put("file_cabinet", 16.4, 39.5)
put("bench", 13, 41.4)
lamp(13, 3.0, 38, "cool", 6.0, 1.3)
sign("LODGE", 8.76, 2.6, 36.0, 40, [0, -1.5708, 0])

# ---------------------------------------------------------------- the house
# Outer walls.
wall(-22, 6, 22, 6, "stucco", doors=[(-14, 2.0), (0, 2.4)])
wall(-22, -28, -22, 6, "stucco", doors=[(-3, 2.0)])
wall(22, -28, 22, 6, "stucco", doors=[(-18, 1.4)])
wall(-22, -28, 22, -28, "stucco", doors=[(-16, 1.4)])
# Inner walls.
wall(-6, -12, -6, 6, "papered", doors=[(-4, 2.2)], thickness=0.25)
wall(6, -12, 6, 6, "papered", doors=[(-2, 2.0)], thickness=0.25)
wall(-22, -12, 22, -12, "papered", doors=[(-14, 1.6), (0, 2.4), (16, 1.6)], thickness=0.25)
wall(-22, -16, 10, -16, "papered", doors=[(-16, 1.4), (-4, 1.2), (6, 1.2)], thickness=0.25)
wall(10, -28, 10, -12, "papered", doors=[(-14, 1.4)], thickness=0.25)
wall(-10, -28, -10, -16, "study_green", thickness=0.25)
wall(2, -28, 2, -16, "study_green", thickness=0.25)
# Paper on the inside of the outer walls, so the rooms are not stone inside.
def lining(x0, z0, x1, z1, color, gaps=()):
    along_x = z0 == z1
    start, end = (x0, x1) if along_x else (z0, z1)
    pieces, edge = [], start
    for at, width in sorted(gaps):
        pieces.append((edge, at - width / 2))
        edge = at + width / 2
    pieces.append((edge, end))
    for a, c in pieces:
        count = max(1, math.ceil((c - a) / 8.0))
        for i in range(count):
            p, q = a + (c - a) * i / count, a + (c - a) * (i + 1) / count
            mid, run = round((p + q) / 2, 3), round(q - p, 3)
            if along_x:
                box(run, WALL_H, 0.04, mid, WALL_H / 2, z0, color, art=True, solid=False)
            else:
                box(0.04, WALL_H, run, x0, WALL_H / 2, mid, color, art=True, solid=False)


lining(-21.8, -12, -21.8, 5.8, "papered", [(-3, 2.0)])
lining(21.8, -12, 21.8, 5.8, "papered")
lining(-21.8, 5.8, 21.8, 5.8, "papered", [(-14, 2.0), (0, 2.4)])
lining(-21.8, -28 + 0.2, -10.2, -28 + 0.2, "papered", [(-16, 1.4)])
lining(-21.8, -27.8, -21.8, -16.2, "papered")
lining(-9.8, -27.8, 1.8, -27.8, "study_green")

# Ceiling, then the storey above and its tiled roof (seen, never walked).
slab(-22.2, 22.2, -28.2, 6.2, "ceiling", step=8, y=3.55, h=0.3)
slab(-22.4, 22.4, -28.4, 6.4, "stone", step=8, y=3.81, h=0.22, art=True, solid=False)
for i in range(5):
    x = -16 + i * 8
    box(8.0, 3.3, 28.0, x, 5.55, -11, "stucco", art=True, solid=False)
    box(8.0, 0.25, 29.6, x, 7.32, -11, "stucco_trim", art=True, solid=False)
    box(8.0, 0.5, 28.6, x, 7.68, -11, "terracotta", art=True, solid=False)
    box(8.0, 0.5, 23.0, x, 8.18, -11, "terracotta", art=True, solid=False)
    box(8.0, 0.5, 16.0, x, 8.68, -11, "terracotta", art=True, solid=False)
    box(8.0, 0.4, 8.0, x, 9.10, -11, "terracotta", art=True, solid=False)
# Upstairs windows: some lit, some dark, with shutters.
for i in range(9):
    x = -16 + i * 4
    for z, face in ((3.04, 1), (-25.04, -1)):
        lit = (i * 7 + (face > 0) * 3) % 4 != 0
        box(1.1, 1.5, 0.06, x, 5.5, z, "warm" if lit else "glass", art=True, glow=lit, solid=False)
        box(0.06, 1.5, 0.08, x, 5.5, z + 0.02 * face, "dark", art=True, solid=False)
        for side in (-0.82, 0.82):
            box(0.45, 1.6, 0.08, x + side, 5.5, z + 0.01 * face, "green", art=True, solid=False)
        box(1.5, 0.12, 0.24, x, 4.66, z + 0.08 * face, "stucco_trim", art=True, solid=False)
# Downstairs windows on the faces the garden sees.
for x in (-19, -9, -4, 4, 9.5, 13, 16.5, 20):
    box(1.3, 1.5, 0.05, x, 2.0, 6.2, "warm", art=True, glow=True, solid=False)
    box(0.07, 1.5, 0.07, x, 2.0, 6.22, "dark", art=True, solid=False)
    box(1.55, 0.12, 0.22, x, 1.18, 6.25, "stucco_trim", art=True, solid=False)
# The porch.
for x in (-4.5, -2.2, 2.2, 4.5):
    put("column", x, 8.0)
box(10.4, 0.45, 2.8, 0, 3.6, 7.6, "stucco_trim", art=True, solid=False)
sign("VARGA", 0, 3.62, 9.02, 40)

# Hall.
put("tub_plant", -5.2, 5.0)
put("tub_plant", 5.2, -11.0)
put("coffee_table", 4.8, 4.0)
box(0.34, 0.03, 0.5, 4.8, 0.62, 4.0, "paper", art=True)
put("painting_x", -5.84, 1.0, 1.9)
put("bench", -3.0, -11.4)
put("locker", 3.6, -11.45)
put("chandelier", 0, -2, -0.55)
# Salon: the party indoors.
put("stage_piano", -18, 0)
put("lounge_sofa", -10, 1.5)
put("lounge_sofa", -10, -7.5)
put("coffee_table", -12, 1.5)
put("coffee_table", -12, -7.5)
put("party_table", -16, -7)
put("party_table", -9, -10)
put("drinks_bar", -20.6, -9)
for z in (-10.2, -9.0, -7.8):
    put("bar_stool", -19.4, z)
put("painting", -18, -11.84, 1.9)
put("tub_plant", -20.8, 4.8)
put("chandelier", -14, -3, -0.55)
# Dining room.
for x, z in ((11, -7), (17, -7), (11, 0), (17, 0)):
    put("dining_table", x, z)
    put("party_table", x, z + 2.4)
put("shelving", 21.5, -6)
put("painting_x", 21.77, 1.5, 1.9)
put("tub_plant", 7.0, 5.0)
put("chandelier", 14, -3, -0.55)
# Corridor.
put("painting", -9, -15.82, 1.9)
put("painting", 2, -15.82, 1.9)
put("urn", -21.2, -14)
put("pendant", -15, -14, -0.75)
put("pendant", -1, -14, -0.75)
put("pendant", 8, -14, -0.75)
# Library.
for z in (-24.5, -21.5):
    put("bookcase", -21.45, z)
    put("bookcase", -10.45, z)
put("office_desk", -16, -22)
put("lounge_sofa", -12.5, -18.5)
put("locker", -20, -27.45)
put("pendant", -16, -22, -0.75)
# Varga's study: the desk, the safe behind it.
put("office_desk", -4, -21.5)
put("vault_safe", -4, -27.2)
put("bookcase", -9.45, -24)
put("bookcase", 1.45, -24)
put("lounge_sofa", -8.6, -18.5)
put("painting", -7.5, -27.8, 1.9)
put("painting", -0.5, -27.8, 1.9)
put("tub_plant", 0.9, -17.2)
put("pendant", -4, -23, -0.75)
# Security room.
put("wall_screens", 4.0, -27.78, 1.9)
put("wall_screens", 8.0, -27.78, 1.9)
put("side_desk", 6, -26.8)
put("server_case", 3.0, -18.5)
put("file_cabinet", 2.5, -23)
put("pendant", 6, -22, -0.75)
# Kitchen.
put("kitchen_island", 16, -20)
put("kitchen_counter", 21.4, -24.5)
put("kitchen_counter", 10.6, -23)
put("shelving", 21.5, -13.6)
put("locker", 13, -27.45)
put("crate_stack", 20.6, -26.6)
put("push_cart", 12, -16)
put("pendant", 16, -20, -0.75)

# ---------------------------------------------------------------- joinery
# Skirting, panelling, a rail and a cornice along every wall face, so no room
# is four flat sheets.
def joinery(along, at, start, end, out, gaps=(), wood="walnut", panel="mahogany", edge="brass"):
    """One face of a wall: along "x" or "z", standing at "at", facing "out" (+1/-1)."""
    def piece(mid, run, depth, height, y, color, proud=0.0):
        off = at + out * (depth / 2 + proud)
        if along == "x":
            box(run, height, depth, mid, y, off, color, art=True, solid=False)
        else:
            box(depth, height, run, off, y, mid, color, art=True, solid=False)

    edges, cursor = [], start
    for gap, width in sorted(gaps):
        edges.append((cursor, gap - width / 2 - 0.12))
        cursor = gap + width / 2 + 0.12
    edges.append((cursor, end))
    for p, q in edges:
        if q - p < 0.3:
            continue
        count = max(1, math.ceil((q - p) / 5.5))
        for i in range(count):
            u, v = p + (q - p) * i / count, p + (q - p) * (i + 1) / count
            mid, run = round((u + v) / 2, 3), round(v - u, 3)
            piece(mid, run, 0.05, 0.16, 0.08, "dark")
            piece(mid, run, 0.022, 0.86, 0.59, wood)
            piece(mid, run, 0.05, 0.06, 1.05, edge)
        fields = max(1, int((q - p) / 1.35))
        for i in range(fields):
            step = (q - p) / fields
            piece(round(p + step * (i + 0.5), 3), round(step - 0.34, 3), 0.016, 0.52, 0.59, panel, proud=0.022)
    count = max(1, math.ceil((end - start) / 5.5))
    for i in range(count):
        u, v = start + (end - start) * i / count, start + (end - start) * (i + 1) / count
        piece(round((u + v) / 2, 3), round(v - u, 3), 0.13, 0.15, 3.32, "stucco_trim")


HALL = {"wood": "ivory", "panel": "stucco_trim"}
FRONT = [(-14, 2.0), (0, 2.4)]
# Salon.
joinery("x", 5.78, -21.8, -6.12, -1, FRONT)
joinery("x", -11.875, -21.8, -6.12, 1, [(-14, 1.6)])
joinery("z", -21.78, -11.87, 5.78, 1, [(-3, 2.0)])
joinery("z", -6.125, -11.87, 5.78, -1, [(-4, 2.2)])
# Hall.
joinery("z", -5.875, -11.87, 5.78, 1, [(-4, 2.2)], **HALL)
joinery("z", 5.875, -11.87, 5.78, -1, [(-2, 2.0)], **HALL)
joinery("x", 5.78, -5.87, 5.87, -1, FRONT, **HALL)
joinery("x", -11.875, -5.87, 5.87, 1, [(0, 2.4)], **HALL)
# Dining room.
joinery("x", 5.78, 6.12, 21.8, -1)
joinery("x", -11.875, 6.12, 21.8, 1, [(16, 1.6)])
joinery("z", 6.125, -11.87, 5.78, 1, [(-2, 2.0)])
joinery("z", 21.78, -11.87, 5.78, -1)
# Corridor.
joinery("x", -12.125, -21.8, 9.87, -1, [(-14, 1.6), (0, 2.4)])
joinery("x", -15.875, -21.8, 9.87, 1, [(-16, 1.4), (-4, 1.2), (6, 1.2)])
# Library.
joinery("x", -16.125, -21.8, -10.12, -1, [(-16, 1.4)])
joinery("x", -27.78, -21.8, -10.12, 1, [(-16, 1.4)])
joinery("z", -21.78, -27.8, -16.12, 1)
joinery("z", -10.125, -27.8, -16.12, -1)
# Study.
STUDY = {"wood": "mahogany", "panel": "walnut"}
joinery("x", -16.125, -9.87, 1.87, -1, [(-4, 1.2)], **STUDY)
joinery("x", -27.78, -9.87, 1.87, 1, **STUDY)
joinery("z", -9.875, -27.8, -16.12, 1, **STUDY)
joinery("z", 1.875, -27.8, -16.12, -1, **STUDY)


def beams(x0, x1, z0, z1, every=3.6):
    """Timber across the ceiling."""
    count = int((z1 - z0) // every)
    for i in range(1, count + 1):
        z = z0 + (z1 - z0) * i / (count + 1)
        pieces = max(1, math.ceil((x1 - x0) / 5.5))
        for j in range(pieces):
            u, v = x0 + (x1 - x0) * j / pieces, x0 + (x1 - x0) * (j + 1) / pieces
            box(round(v - u, 3), 0.14, 0.22, round((u + v) / 2, 3), 3.34, round(z, 3), "walnut", art=True, solid=False)


beams(-21.8, -6.1, -11.9, 5.8)
beams(6.1, 21.8, -11.9, 5.8)
beams(-5.9, 5.9, -11.9, 5.8)
beams(-21.8, -10.1, -27.8, -16.1, 3.0)
beams(-9.9, 1.9, -27.8, -16.1, 3.0)


def rug(x, z, w, d, field, border, heart=None):
    box(w, 0.012, d, x, 0.006, z, border, art=True, solid=False)
    box(w - 0.3, 0.014, d - 0.3, x, 0.008, z, "ivory", art=True, solid=False)
    box(w - 0.4, 0.016, d - 0.4, x, 0.010, z, field, art=True, solid=False)
    if heart:
        box(w * 0.42, 0.018, d * 0.42, x, 0.012, z, heart, art=True, solid=False)
        box(w * 0.30, 0.020, d * 0.30, x, 0.014, z, field, art=True, solid=False)


rug(-12, 1.5, 6.0, 4.6, "velvet", "gold", "night")
rug(-12, -7.5, 6.0, 4.2, "velvet", "gold", "night")
rug(-17.2, -0.5, 4.4, 5.0, "night", "brass")
rug(0, -2.2, 2.6, 15.6, "velvet", "gold")
for x, z in ((11, -6.2), (17, -6.2), (11, 0.8), (17, 0.8)):
    rug(x, z, 3.8, 4.6, "container_red", "brass")
rug(-16, -20.6, 6.0, 5.0, "green", "gold", "wine")
rug(-4, -21.4, 6.4, 5.4, "wine", "gold", "night")
rug(-6, -14, 5.0, 1.8, "velvet", "brass")
rug(5, -14, 4.0, 1.8, "velvet", "brass")
rug(-16, -14, 4.0, 1.8, "velvet", "brass")


def window_indoors(x, drapes="velvet"):
    """A night window in the front wall with its curtains tied back."""
    box(1.5, 1.7, 0.03, x, 2.05, 5.755, "stucco_trim", art=True, solid=False)
    box(1.3, 1.5, 0.02, x, 2.05, 5.73, "night", art=True, solid=False)
    box(0.05, 1.5, 0.02, x, 2.05, 5.715, "stucco_trim", art=True, solid=False)
    box(1.3, 0.05, 0.02, x, 2.3, 5.715, "stucco_trim", art=True, solid=False)
    for side in (-1, 1):
        for fold in range(3):
            box(0.13, 2.55 - fold * 0.05, 0.10 + 0.04 * (fold % 2), x + side * (0.80 + fold * 0.13), 1.75, 5.68, drapes, art=True, solid=False)
        box(0.42, 0.08, 0.17, x + side * 0.93, 1.35, 5.66, "gold", art=True, solid=False)
    box(2.5, 0.20, 0.20, x, 3.08, 5.66, drapes, art=True, solid=False)


for x in (-19, -9, 9.5, 13, 16.5, 20):
    window_indoors(x)
for x in (-4, 4):
    window_indoors(x, "night")


def sconce(x, z, out_x=0.0, out_z=0.0):
    box(0.16 if out_z else 0.04, 0.34, 0.04 if out_z else 0.16, x + out_x * 0.04, 2.05, z + out_z * 0.04, "brass", art=True, solid=False)
    for side in (-0.12, 0.12):
        px, pz = x + out_x * 0.14 + (side if out_z else 0), z + out_z * 0.14 + (side if out_x else 0)
        box(0.025, 0.10, 0.025, px, 2.14, pz, "candle", art=True, solid=False)
        box(0.05, 0.09, 0.05, px, 2.24, pz, "warm", art=True, glow=True, solid=False)


for z in (-9.0, 1.5):
    sconce(-6.13, z, out_x=-1)
    sconce(-5.87, z, out_x=1)
    sconce(5.87, z - 0.4, out_x=-1)
    sconce(6.13, z - 0.4, out_x=1)
for x in (-19.0, -9.0, 9.0, 19.0):
    sconce(x, -11.87, out_z=1)
for x in (-19.0, -8.0, 3.8, 8.6):
    sconce(x, -12.13, out_z=-1)

# The salon's fireplace, lit, with a mirror over it.
box(0.32, 1.45, 2.3, -21.62, 0.72, 2.0, "marble")
box(0.44, 0.12, 2.6, -21.56, 1.5, 2.0, "marble", art=True)
box(0.04, 0.9, 1.3, -21.45, 0.55, 2.0, "dark", art=True, solid=False)
for dz, h in ((-0.35, 0.22), (-0.1, 0.34), (0.16, 0.28), (0.38, 0.18)):
    box(0.05, h, 0.14, -21.42, 0.12 + h / 2, 2.0 + dz, "amber", art=True, glow=True, solid=False)
box(0.14, 0.09, 1.1, -21.40, 0.12, 2.0, "trunk", art=True, solid=False)
box(0.06, 1.4, 1.7, -21.72, 2.4, 2.0, "gold", art=True, solid=False)
box(0.02, 1.24, 1.54, -21.68, 2.4, 2.0, "mirror", art=True, solid=False)
for dz in (-0.9, 0.9):
    place.append({"lathe": [[0, 1.56], [0.08, 1.56], [0.02, 1.62], [0.02, 1.86], [0.05, 1.9], [0, 1.9]], "segments": 8, "at": [-21.52, 0, 2.0 + dz], "color": "gold", "art": True})
    box(0.04, 0.1, 0.04, -21.52, 1.97, 2.0 + dz, "warm", art=True, glow=True, solid=False)
put("armchair_nx", -19.4, 0.4)
put("armchair_nx", -19.4, 3.6)
put("armchair_px", -14.4, 1.5)
put("armchair_px", -14.4, -7.5)
put("sideboard_nx", -6.55, 2.2)
put("sideboard_nx", -6.55, -9.4)
put("tub_plant", -21.0, -11.0)
# Hall: something to look at on the way in.
put("sideboard_px", -5.55, 1.2)
put("sideboard_nx", 5.55, -7.0)
put("statue", 5.0, 2.6)
box(0.05, 1.3, 1.9, -5.80, 2.15, -8.4, "gold", art=True, solid=False)
box(0.02, 1.16, 1.76, -5.76, 2.15, -8.4, "mirror", art=True, solid=False)
# Dining: the sideboard, more pictures and a second urn.
put("sideboard_nx", 21.45, -2.5)
put("painting_x", 21.77, -9.0, 1.9)
put("painting", 9, -11.84, 2.0)
put("painting", 19, -11.84, 2.0)
put("urn", 6.7, -11.2)
# Library and study: a globe, chairs to read in, more on the walls.
put("globe", -18.4, -18.2)
put("armchair_px", -19.6, -23.0)
put("armchair_nx", -12.4, -25.6)
put("globe", -0.4, -20.0)
put("armchair_nz", -5.4, -19.3)
put("armchair_nz", -2.6, -19.3)
put("sideboard_nx", 1.5, -20.5)

# Lamplight, room by room.
for x, z, reach, energy in ((0, -2, 8.0, 1.5), (0, -9, 6.0, 0.9), (-15, -2, 9.0, 1.6), (-10, -8, 6.0, 1.0),
        (14, -7, 7.0, 1.3), (14, 1, 7.0, 1.3), (-15, -14, 6.0, 1.0), (1, -14, 6.0, 1.0),
        (-16, -21, 7.0, 1.2), (-4, -20, 6.5, 1.4), (-4, -25.5, 5.0, 1.0), (16, -19, 7.0, 1.4)):
    lamp(x, 2.9, z, "warm", reach, energy)
lamp(6, 2.9, -22, "cool", 6.5, 1.3)
# A green-shaded lamp on Varga's desk, so the prize is easy to find.
box(0.08, 0.3, 0.08, -4.75, 1.2, -21.6, "brass", art=True)
box(0.36, 0.14, 0.22, -4.75, 1.4, -21.6, "green", art=True, glow=True)

# ---------------------------------------------------------------- pool terrace
# A raised coping keeps feet out of the water.
for x0, x1, z0, z1 in ((-46.4, -33.6, -22.4, -22.0), (-46.4, -33.6, -6.0, -5.6), (-46.4, -46.0, -22.0, -6.0), (-34.0, -33.6, -22.0, -6.0)):
    box(x1 - x0, 0.42, z1 - z0, (x0 + x1) / 2, 0.21, (z0 + z1) / 2, "stucco_trim")
slab(-46, -34, -22, -6, "pool", step=6, y=0.16, h=0.02, art=True)
for z in (-18, -10):
    lamp(-40, 0.9, z, "cool", 6.5, 1.3)
for z in (-20, -16, -12, -8):
    put("lounger_nx", -31.2, z)
    put("lounger_px", -49.0, z)
# A teak deck under them, a ladder into the water and the clutter of a swim.
for x0, x1 in ((-33.6, -29.6), (-50.6, -46.4)):
    slab(x0, x1, -22.4, -5.6, "planks", step=6, y=0.006, h=0.012, art=True, solid=False)
for z in (-6.9, -7.5):
    box(0.05, 0.75, 0.05, -34.15, 0.55, z, "chrome", art=True)
    box(0.55, 0.05, 0.05, -33.9, 0.92, z, "chrome", art=True)
for x, z, colour in ((-37.0, -9.5, "signal"), (-43.2, -17.8, "amber"), (-39.0, -19.5, "linen")):
    place.append({"lathe": [[0.26, 0.17], [0.34, 0.25], [0.46, 0.25], [0.54, 0.17], [0.46, 0.13], [0.34, 0.13], [0.26, 0.17]], "segments": 18, "at": [x, 0.02, z], "color": colour, "art": True})
for x, z, colour in ((-32.4, -14.2, "cushion"), (-47.8, -9.8, "velvet"), (-32.6, -6.8, "piping")):
    box(1.3, 0.015, 0.7, x, 0.024, z, colour, art=True, solid=False)
    box(1.3, 0.017, 0.08, x, 0.026, z - 0.2, "linen", art=True, solid=False)
for x, z in ((-31.2, -18), (-31.2, -10), (-49.0, -14)):
    put("parasol", x, z)
put("drinks_bar", -25.2, -22)
for z in (-23.4, -22.0, -20.6):
    put("bar_stool", -26.4, z)
for x, z in ((-28, -2), (-35, 0), (-42, -2), (-27, -28), (-48, -27)):
    put("party_table", x, z)
put("festoon", -30, -26)
put("festoon", -42, -26)
put("festoon", -38, 3)
for x, z in ((-25, 3), (-50, 2), (-25, -14), (-52, -20), (-38, -29)):
    put("terrace_lamp", x, z)
for z in (-29, -18, -7, 4):
    put("cypress", -53.6, z)
for x in (-50, -46.8, -43.6):
    put("clipped_hedge", x, -31)
put("urn", -23.6, 0)
put("urn", -23.6, -6)

# ---------------------------------------------------------------- service yard
put("van", 29, -3)
put("van", 33, -3)
put("generator", 50, 0)
put("tank", 51.5, -8)
put("dumpster", 30, -30.6)
put("dumpster", 33, -30.6)
for x, z in ((38, -12), (39.3, -12), (38.6, -13.3), (46, -20), (47.3, -20), (30, -18), (44, -2), (50, -28), (48.7, -28)):
    put("crate_stack", x, z)
put("pallet", 36, -24)
put("pallet", 37.4, -24)
put("barrel_trio", 53, -18)
# The wine store: a squat hut to walk round or hide behind.
wall(40, -18, 50, -18, "stucco", height=3.0)
wall(40, -10, 50, -10, "stucco", height=3.0)
wall(40, -18, 40, -10, "stucco", doors=[(-14, 1.6)], height=3.0)
wall(50, -18, 50, -10, "stucco", height=3.0)
slab(39.7, 50.3, -18.3, -9.7, "terracotta", step=6, y=3.15, h=0.3)
for x in (43, 45.6, 48.2):
    put("shelving", x, -17.2)
put("barrel_trio", 47, -11)
lamp(45, 2.7, -14, "warm", 5.0, 1.1)
sign("CELLAR", 39.76, 2.4, -12.0, 40, [0, -1.5708, 0])
for x, z in ((26, -8), (26, -28), (46, -26), (48, 3)):
    put("lamp_post", x, z)

# ---------------------------------------------------------------- olive grove
for x in (-48, -40, -32, -24, -16, 16, 24):
    for z in (-46, -38):
        put("olive_tree", x + rng.uniform(-1.6, 1.6), z + rng.uniform(-1.4, 1.4))
for x in (-9, 9, 30, 52):
    put("olive_tree", x, -46 + rng.uniform(-1.0, 1.0))
# A small temple looking out to sea.
for x in (-3.2, 3.2):
    for z in (-46.2, -39.8):
        put("column", x, z)
box(7.4, 0.35, 7.4, 0, 3.5, -43, "stucco_trim", art=True, solid=False)
box(5.6, 0.45, 5.6, 0, 3.9, -43, "terracotta", art=True, solid=False)
put("bench", 0, -45.6)
put("statue", 0, -42.5)
lamp(0, 3.0, -41.0, "moon", 7.0, 1.2)
for x in (-28, -12, 12):
    put("hedge", x, -34.2)
    put("hedge", x + 2.8, -34.2)
for x in (-44, -20, 20, 46):
    put("terrace_lamp", x, -35.0 if x != 46 else -36.0)

# ---------------------------------------------------------------- boathouse and jetty
wall(34, -52, 34, -40, "planks", height=3.0)
wall(50, -52, 50, -40, "planks", height=3.0)
wall(34, -40, 50, -40, "stucco", doors=[(42, 2.4)], height=3.0)
wall(34, -52, 50, -52, "planks", doors=[(40, 3.0)], height=3.0)
slab(33.7, 50.3, -52.3, -39.7, "terracotta", step=6, y=3.15, h=0.3)
# A boat up on blocks.
for z in (-48.6, -45.4):
    box(2.0, 0.5, 0.4, 46, 0.25, z, "dark")
put("launch", 46, -47, 0.85)
box(2.4, 1.3, 6.6, 46, 1.0, -46.8, "dark", hidden=True)
put("shelving", 34.6, -49)
put("shelving", 34.6, -43.6)
put("barrel_trio", 36.4, -40.8)
put("crate_stack", 37.5, -49.5)
put("box_pile", 35.5, -46.4)
put("locker", 48, -51.45)
lamp(38, 2.7, -46, "warm", 6.0, 1.4)
lamp(46, 2.7, -44, "warm", 5.0, 1.0)
sign("BOATHOUSE", 46.5, 2.3, -39.76, 44)
# Jetty rails, the boat that waits and the one Varga would give chase in.
for x in (37.1, 42.9):
    box(0.18, 0.75, 12.0, x, 0.38, -58, "planks")
box(6.0, 0.75, 0.18, 40, 0.38, -63.9, "planks")
for x in (37.1, 42.9):
    for z in (-53, -58, -63.6):
        box(0.34, 1.6, 0.34, x, 0.0, z, "trunk", art=True)
put("launch", 35.0, -59, -0.35)
put("launch", 45.2, -58, -0.35)
put("terrace_lamp", 42.3, -63.0)
put("terrace_lamp", 37.7, -54.0)

library = {"palette": palette, "tiles": tiles}
# Only what the villa uses travels with it.
used_tiles = {entry["tile"] for entry in place if "tile" in entry}
library["tiles"] = {name: parts for name, parts in tiles.items() if name in used_tiles}
used = {entry["color"] for entry in place if "color" in entry}
used |= {part["color"] for parts in library["tiles"].values() for part in parts if "color" in part}
library["palette"] = {name: palette[name] for name in palette if name in used}


def guard(name, patrol, **extra):
    entry = {"name": name, "at": [patrol[0][0], 0.05, patrol[0][1]], "patrol": patrol}
    entry.update(extra)
    return entry


def person(name, x, z, yaw, uniform, look, greeting, stroll=()):
    entry = {"name": name, "at": [x, 0, z], "yaw_degrees": yaw, "uniform": uniform, "look": look, "greeting": greeting}
    if stroll:
        entry["stroll"] = [[x, z]] + [list(point) for point in stroll]
    return entry


def door(x, z, width, turn, label, key=None, leaf=(0.24, 0.16, 0.1), trim=(0.55, 0.42, 0.24)):
    entry = {"at": [x, 0.0, z], "width": width, "turn": turn, "label": label, "leaf": list(leaf), "trim": list(trim)}
    if key:
        entry["lock"] = "key"
        entry["key"] = key
    return entry


def job(label, action, at, seconds, **extra):
    entry = {"label": label, "action": action, "at": at, "seconds": seconds}
    entry.update(extra)
    return entry


map_data = {
    "tiles": "res://data/tiles/villa.json",
    "rain": False,
    "public": [[-55, 6, 55, 60], [-55, -32, -22, 6], [-22, -12, 6, 6]],
    "private": [[9, 34, 17, 42], [-50, 16, -32, 36]],
    "interiors": [[-22, -28, 22, 6], [34, -52, 50, -40], [40, -18, 50, -10], [9, 34, 17, 42], [-50, 16, -32, 36]],
    "guards": [
        guard("GuardGate", [[-1.5, 38.5], [1.5, 38.5], [1.5, 30.0], [-1.5, 30.0]]),
        guard("GuardRoad", [[-30.0, 50.0], [30.0, 50.0]]),
        guard("GuardDriveWest", [[-9.0, 13.0], [-9.0, 37.0], [-26.0, 37.0], [-26.0, 13.0]]),
        guard("GuardDriveEast", [[9.0, 30.0], [25.0, 30.0], [25.0, 13.0], [9.0, 13.0]]),
        guard("GuardGarage", [[-29.5, 18.0], [-29.5, 39.0], [-51.5, 39.0], [-29.5, 39.0]]),
        guard("GuardPool", [[-28.5, -4.0], [-28.5, -26.0], [-51.0, -26.0], [-51.0, -4.0]]),
        guard("GuardTerrace", [[-52.0, 6.0], [-30.0, 6.0]]),
        guard("GuardSalon", [[-8.0, -5.0], [-14.0, -5.0], [-14.0, 3.0], [-8.0, 3.0]]),
        guard("GuardCorridor", [[-19.0, -14.0], [8.0, -14.0]]),
        guard("GuardKitchen", [[13.0, -14.5], [19.5, -16.0], [19.5, -25.0], [12.5, -25.0]]),
        guard("GuardYard", [[26.0, -5.0], [26.0, -27.0], [43.0, -27.0], [43.0, -5.0]]),
        guard("GuardGroveWest", [[-50.0, -34.0], [-6.0, -34.0], [-6.0, -42.0], [-50.0, -42.0]]),
        guard("GuardGroveEast", [[7.0, -37.0], [30.0, -37.0], [30.0, -48.0], [7.0, -48.0]]),
        guard("GuardBoathouse", [[39.0, -37.0], [46.0, -37.0]]),
        guard("GuardJetty", [[40.0, -54.0], [40.0, -61.0]]),
        guard("GuardChief", [[-3.5, -9.0], [-3.5, 2.0], [3.5, 2.0], [3.5, -9.0]], kind="heavy",
              keys=[{"id": "study", "label": "Varga's study"}]),
        guard("GuardSergeant", [[8.5, 9.1], [-8.5, 9.1], [-8.5, 11.4], [8.5, 11.4]], kind="heavy",
              keys=[{"id": "security", "label": "Security room"}]),
    ],
    "civilians": [
        person("Valet", -10.5, 32.0, -90, [0.1, 0.1, 0.12], "clerk", "Keys, please. Or are you walking?", [(-19.0, 38.5), (-3.0, 36.0)]),
        person("GuestFountain", 4.6, 24.0, 90, [0.14, 0.1, 0.22], "guest", "He built this to be seen from the sea.", [(0.0, 29.5), (-4.8, 24.0), (0.0, 19.0)]),
        person("GuestGarden", -12.0, 9.8, 0, [0.3, 0.1, 0.1], "guest", "Lovely night. Have you met our host?", [(-3.0, 11.5), (-3.0, 18.0), (-9.0, 12.5)]),
        person("GuestBar", -28.0, -21.0, 90, [0.1, 0.18, 0.26], "guest", "The barman pours like it is his own.", [(-30.0, -25.0), (-28.5, -9.0)]),
        person("GuestPool", -32.5, -3.5, 180, [0.34, 0.3, 0.2], "handler", "Nobody swims at these things. Nobody.", [(-47.5, -3.5), (-47.5, -24.5), (-32.5, -24.5)]),
        person("GuestSalon", -15.4, -0.2, -90, [0.2, 0.05, 0.1], "guest", "The piano is older than the house.", [(-18.0, -7.0), (-10.5, -4.0)]),
        person("GuestDining", 14.0, -3.6, 180, [0.08, 0.16, 0.12], "handler", "Dinner was at nine. It is never at nine.", [(8.5, -3.0), (14.0, 3.5), (19.5, -3.0)]),
        person("GuestDrive", 4.0, 36.0, 0, [0.12, 0.12, 0.3], "guest", "Is that the sea I can smell?", [(3.0, 13.0), (-3.0, 30.0)]),
        person("GuestTemple", 2.0, -40.0, 0, [0.28, 0.14, 0.2], "guest", "I came out here to get away from him.", [(-6.0, -36.0), (10.0, -36.5)]),
        person("Accountant", -14.0, -19.0, 0, [0.2, 0.2, 0.24], "clerk", "I only keep the figures. Only the figures."),
        person("Cook", 14.5, -22.0, 90, [0.66, 0.66, 0.62], "clerk", "Guests stay out of my kitchen."),
        person("Boatman", 36.8, -44.5, -90, [0.12, 0.16, 0.2], "clerk", "She is fuelled and ready, if the boss says."),
    ],
    "cameras": [
        {"name": "CCTV-GATE", "at": [4.2, 3.4, 40.8], "yaw": 0.6, "phase": 0.0},
        {"name": "CCTV-PORCH", "at": [-7.0, 3.1, 6.6], "yaw": 2.6, "phase": 2.0},
        {"name": "CCTV-TERRACE", "at": [-22.6, 3.1, -12.0], "yaw": 1.5708, "phase": 1.0},
        {"name": "CCTV-CORRIDOR", "at": [9.4, 3.0, -14.0], "yaw": 1.5708, "phase": 3.0},
        {"name": "CCTV-YARD", "at": [22.6, 3.1, -9.0], "yaw": -1.5708, "phase": 4.0},
        {"name": "CCTV-BOATS", "at": [35.0, 2.7, -40.8], "yaw": -0.7, "phase": 1.5},
    ],
    "doors": [
        door(0, 6.0, 2.4, 0, "Front door"),
        door(-22.0, -3.0, 2.0, 90, "Terrace door"),
        door(22.0, -18.0, 1.4, 90, "Kitchen door"),
        door(-16.0, -28.0, 1.4, 0, "Garden door"),
        door(-16.0, -16.0, 1.4, 0, "Library"),
        door(-4.0, -16.0, 1.2, 0, "Varga's study", key="study"),
        door(6.0, -16.0, 1.2, 0, "Security room", key="security"),
        door(10.0, -14.0, 1.4, 90, "Kitchen"),
        door(9.0, 38.0, 1.4, 90, "Gate lodge"),
        door(-30.0, 42.0, 1.4, 0, "Garden gate", leaf=(0.1, 0.11, 0.12), trim=(0.46, 0.45, 0.4)),
        door(40.0, -14.0, 1.6, 90, "Cellar"),
        door(42.0, -40.0, 2.4, 0, "Boathouse"),
        door(40.0, -52.0, 3.0, 0, "Jetty door", leaf=(0.1, 0.11, 0.12), trim=(0.46, 0.45, 0.4)),
    ],
    "supplies": [[-48.0, 0.05, 31.0], [20.0, 0.05, -13.2], [48.0, 0.05, -41.2], [-23.4, 0.05, -26.0]],
    "stashes": [[-47.0, 0.05, 17.5], [3.6, 0.05, -10.5], [-20.0, 0.05, -26.5], [13.0, 0.05, -26.5], [48.0, 0.05, -50.5]],
    "alarm_panels": [
        {"at": [8.76, 1.55, 35.5], "face": [-1, 0]},
        {"at": [-5.82, 1.55, 3.0], "face": [1, 0]},
        {"at": [-7.0, 1.55, -15.82], "face": [0, 1]},
        {"at": [22.24, 1.55, -6.0], "face": [1, 0]},
        {"at": [47.5, 1.55, -39.76], "face": [0, 1]},
    ],
    "side_objectives": [
        job("Photograph the guest list", "Photograph the list", [4.8, 1.0, 4.0], 2.4),
        job("Bug the grand piano", "Plant the bug", [-18.0, 1.15, 0.0], 3.0),
        job("Copy the accountant's ledger", "Copy the ledger", [-16.0, 1.2, -22.0], 3.4),
        job("Scuttle the chase boat", "Open the seacock", [42.7, 0.9, -57.0], 3.2),
        job("Wipe the camera recordings", "Wipe the recorder", [6.0, 1.1, -26.4], 3.0, effect="wipe_footage"),
        job("Cut the yard breakers", "Pull the fuses", [22.24, 1.35, -23.0], 2.0, effect="blackout", face=[1, 0]),
        job("Kill the alarm system", "Hack the alarm system", [9.8, 1.25, -21.0], 3.0, effect="alarm_off", face=[-1, 0]),
    ],
    "place": place,
}

with open("data/tiles/villa.json", "w") as out:
    json.dump(library, out, indent=1)
    out.write("\n")
with open("data/maps/villa.json", "w") as out:
    head = {key: value for key, value in map_data.items() if key != "place"}
    body = json.dumps(head, indent=1)[:-2]
    out.write(body + ',\n "place": [\n')
    out.write(",\n".join("  " + json.dumps(entry) for entry in place))
    out.write("\n ]\n}\n")
print("%d entries, %d tiles, %d colours" % (len(place), len(library["tiles"]), len(library["palette"])))
