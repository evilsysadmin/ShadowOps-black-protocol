#!/usr/bin/env python3
"""Generates data/maps/embassy.json and data/tiles/embassy.json (Persona Non Grata).

The Varesian embassy on the night of the ambassador's reception. The agent
arrives on the street to the south; the paymaster's list is in the cipher room
at the back of the chancery, and a car waits in the lane beyond the garden.
Ways in: the main gate with the guests, the service gate in the west lane, the
garden gate at the back. Ways to the list: the security chief's key, a pick on
either cipher room door, the garden window, or a guard's uniform to walk there.
North is -z. The level is plain data (docs/maps.md) and this script is the
author's pencil. Run from the repository root:  python3 tools/build_embassy.py
"""
import json
import math

interior = json.load(open("data/tiles/interior.json"))
casino = json.load(open("data/tiles/casino.json"))
villa = json.load(open("data/tiles/villa.json"))

palette = {}
for library_ in (casino, interior, villa):
    palette.update(library_["palette"])
palette.update({
    "facade": {"rgb": [0.56, 0.52, 0.44], "roughness": 0.85, "surface": "limewash"},
    "rustic": {"rgb": [0.34, 0.31, 0.27], "roughness": 0.8, "surface": "brick"},
    "compound": {"rgb": [0.30, 0.26, 0.22], "roughness": 0.85, "surface": "brick"},
    "ivory": {"rgb": [0.60, 0.55, 0.44], "roughness": 0.9, "surface": "plaster"},
    "damask": {"rgb": [0.34, 0.09, 0.09], "roughness": 0.85, "surface": "wallpaper"},
    "damask_blue": {"rgb": [0.09, 0.13, 0.24], "roughness": 0.85, "surface": "wallpaper"},
    "ceiling": {"rgb": [0.52, 0.48, 0.40], "roughness": 0.9, "surface": "plaster"},
    "kitchen_tile": {"rgb": [0.55, 0.58, 0.55], "roughness": 0.35, "surface": "tile"},
    "cobble": {"rgb": [0.25, 0.23, 0.21], "roughness": 0.55, "surface": "paving"},
    "varesia_red": [0.46, 0.04, 0.05],
    "varesia_white": [0.82, 0.79, 0.70],
})


def b(w, h, d, x, y, z, color, **flags):
    part = {"box": [w, h, d], "at": [x, y, z], "color": color}
    part.update(flags)
    return part


def a(w, h, d, x, y, z, color, **flags):
    """A part that is only seen."""
    return b(w, h, d, x, y, z, color, art=True, **flags)


tiles = {}


def borrow(library_, *names):
    for name in names:
        tiles[name] = library_["tiles"][name]


borrow(villa, "fountain", "cypress", "olive_tree", "statue", "urn", "column", "globe", "bench",
       "kitchen_island", "kitchen_counter", "shelving", "office_desk", "bookcase", "lounge_sofa",
       "coffee_table", "file_cabinet", "server_case", "wall_screens", "side_desk", "box_pile",
       "crate_stack", "dumpster", "lamp_post", "sedan", "sedan_b", "sedan_c", "van", "limo",
       "stage_piano", "vault_safe", "generator", "painting", "painting_x", "tub_plant", "chandelier",
       "pendant", "drinks_bar", "party_table", "locker", "clipped_hedge", "terrace_lamp",
       "armchair_px", "armchair_nx", "armchair_nz", "sideboard_px", "sideboard_nx")

# The flag of a country that does not exist: red, a white bar, a gold disc.
tiles["flagpole"] = [
    b(0.3, 3.0, 0.3, 0, 1.5, 0, "stone", hidden=True),
    a(0.5, 0.25, 0.5, 0, 0.125, 0, "stone"), a(0.09, 6.4, 0.09, 0, 3.2, 0, "brass"),
    a(1.7, 1.05, 0.03, 0.9, 5.75, 0, "varesia_red"), a(1.72, 0.22, 0.04, 0.9, 5.75, 0, "varesia_white"),
    a(0.34, 0.34, 0.05, 0.62, 5.75, 0, "gold"), a(0.16, 0.16, 0.16, 0, 6.45, 0, "gold"),
]
# A sentry box by the gate, open to the south.
tiles["sentry_box"] = [
    b(1.3, 2.5, 0.12, 0, 1.25, -0.6, "shutter_green"),
    b(0.12, 2.5, 1.2, -0.6, 1.25, 0, "shutter_green"),
    b(0.12, 2.5, 1.2, 0.6, 1.25, 0, "shutter_green"),
    a(1.6, 0.14, 1.6, 0, 2.57, 0, "iron"), a(1.1, 0.12, 1.1, 0, 2.7, 0, "iron"),
    a(0.9, 0.04, 0.9, 0, 2.46, 0, "warm", glow=True),
]
palette["shutter_green"] = {"rgb": [0.07, 0.17, 0.12], "roughness": 0.7}
# A rail of staff jackets.
tiles["coat_rail"] = [
    b(0.5, 1.9, 1.7, 0, 0.95, 0, "iron", hidden=True),
    a(0.07, 1.9, 0.07, 0, 0.95, -0.85, "iron"), a(0.07, 1.9, 0.07, 0, 0.95, 0.85, "iron"),
    a(0.07, 0.07, 1.77, 0, 1.88, 0, "brass"), a(0.5, 0.05, 1.8, 0, 0.04, 0, "iron"),
] + [part for z in (-0.55, -0.18, 0.19, 0.56) for part in (
    a(0.42, 0.78, 0.2, 0, 1.4, z, "paper"), a(0.3, 0.1, 0.22, 0, 1.82, z, "paper"),
    a(0.43, 0.5, 0.04, 0, 1.45, z + 0.09, "night"))]
# A bust on a plinth, for the gallery.
tiles["bust"] = [
    b(0.55, 1.6, 0.55, 0, 0.8, 0, "marble"),
    a(0.65, 0.1, 0.65, 0, 1.62, 0, "gold"),
    {"lathe": [[0, 1.67], [0.19, 1.67], [0.22, 1.86], [0.08, 1.95], [0.07, 2.02], [0.14, 2.1], [0.13, 2.24], [0, 2.3]],
     "segments": 12, "at": [0, 0, 0], "color": "marble", "art": True},
]

place = []
MAX_RUN = 6.0
WALL = 4.2


def wall(x0, z0, x1, z1, color, doors=(), height=WALL, thickness=0.35, **flags):
    along_x = z0 == z1
    start, end = (x0, x1) if along_x else (z0, z1)
    count = max(1, math.ceil((end - start) / MAX_RUN))
    cuts = [start + (end - start) * i / count for i in range(count + 1)]
    for i in range(1, count):
        for at, width in doors:
            if abs(cuts[i] - at) < width / 2 + 0.1:
                cuts[i] = at + width / 2 + 0.1
    for p, q in zip(cuts, cuts[1:]):
        here = [(at, width) for at, width in doors if p <= at - width / 2 and at + width / 2 <= q]
        spec = {"to": [q, z0] if along_x else [x0, q], "height": height, "thickness": thickness}
        if here:
            spec["doors"] = [{"at": at, "width": width} for at, width in here]
        entry = {"wall": spec, "at": [p, 0.0, z0] if along_x else [x0, 0.0, p], "color": color}
        entry.update(flags)
        place.append(entry)


def box(w, h, d, x, y, z, color, **flags):
    place.append(b(round(w, 3), h, round(d, 3), round(x, 3), y, round(z, 3), color, **flags))


def trim(w, h, d, x, y, z, color, **flags):
    box(w, h, d, x, y, z, color, art=True, solid=False, **flags)


def slab(x0, x1, z0, z1, color, step=6.0, y=-0.15, h=0.3):
    nx = max(1, math.ceil((x1 - x0) / step - 1e-6))
    nz = max(1, math.ceil((z1 - z0) / step - 1e-6))
    for i in range(nx):
        for j in range(nz):
            xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
            za, zb = z0 + (z1 - z0) * j / nz, z0 + (z1 - z0) * (j + 1) / nz
            box(xb - xa, h, zb - za, (xa + xb) / 2, y, (za + zb) / 2, color)


def rug(x0, x1, z0, z1, color, y=0.006):
    trim(x1 - x0, 0.012, z1 - z0, (x0 + x1) / 2, y, (z0 + z1) / 2, color)


def put(name, x, z, y=0.0):
    place.append({"tile": name, "at": [x, y, z]})


def lamp(x, y, z, color, reach, energy):
    place.append({"lamp": {"range": reach, "energy": energy}, "at": [x, y, z], "color": color})


def sign(text, x, y, z, size=44, turn=None):
    entry = {"sign": text, "at": [x, y, z], "size": size}
    if turn:
        entry["turn"] = [0, round(math.radians(turn), 4), 0]
    place.append(entry)


def lantern(x, y, z):
    trim(0.3, 0.36, 0.3, x, y, z, "warm", glow=True)
    trim(0.36, 0.05, 0.36, x, y + 0.21, z, "iron")
    trim(0.36, 0.05, 0.36, x, y - 0.21, z, "iron")


def wall_lamp(x, z, out_x, out_z, reach=8.0, energy=1.5):
    trim(0.3 if out_x else 0.06, 0.06, 0.3 if out_z else 0.06, x + out_x * 0.15, 3.0, z + out_z * 0.15, "iron")
    lantern(x + out_x * 0.34, 2.78, z + out_z * 0.34)
    lamp(x + out_x * 0.8, 2.8, z + out_z * 0.8, "warm", reach, energy)


# ---------------------------------------------------------------- ground
slab(-52, 52, 42, 56, "asphalt")
slab(-52, 52, 36, 42, "cobble")
slab(-52, -36, -64, 36, "cobble")
slab(36, 52, -64, 36, "cobble")
slab(-36, 36, -64, -52, "cobble")
slab(-36, -24, -52, 36, "lawn")
slab(24, 36, -52, 36, "lawn")
slab(-24, 24, -52, -40, "gravel")
slab(-24, 24, 10, 36, "flagstone")
# Floors of the chancery.
slab(-12, 12, -6, 10, "marble")
slab(-12, 12, -26, -6, "planks")
slab(-24, -12, -10, 10, "tile")
slab(-24, -12, -26, -10, "planks")
slab(-24, -12, -40, -26, "planks")
slab(12, 24, -10, 10, "walnut")
slab(12, 24, -26, -10, "carpet")
slab(-12, 12, -40, -26, "marble_dark")
slab(12, 24, -40, -26, "tile")
# Road markings and the red carpet up to the door.
for x in range(-46, 52, 8):
    trim(3.0, 0.02, 0.18, x, 0.015, 49, "paper")
rug(-1.6, 1.6, 10.2, 36.0, "velvet", 0.008)
rug(-1.6, 1.6, -5.6, 9.8, "velvet", 0.014)
rug(-8.0, 8.0, -22.0, -9.0, "velvet", 0.008)

# ---------------------------------------------------------------- the street and the compound
wall(-52, 56, 52, 56, "rustic", height=5.0, thickness=0.8)
wall(-52, -64, -52, 56, "compound", height=4.6, thickness=0.6)
wall(52, -64, 52, 56, "compound", height=4.6, thickness=0.6)
wall(-52, -64, 52, -64, "compound", height=4.6, thickness=0.6)
# The embassy's own wall, with the main gate to the south.
wall(-36, 36, -3, 36, "compound", height=3.6, thickness=0.6)
wall(3, 36, 36, 36, "compound", height=3.6, thickness=0.6)
wall(-36, -52, -36, 36, "compound", height=3.6, thickness=0.6, doors=[(-4.0, 1.8)])
wall(36, -52, 36, 36, "compound", height=3.6, thickness=0.6)
wall(-36, -52, 36, -52, "compound", height=3.6, thickness=0.6, doors=[(20.0, 2.0)])
for side in (-1, 1):
    box(1.4, 4.4, 1.4, side * 3.7, 2.2, 36, "facade")
    trim(1.7, 0.2, 1.7, side * 3.7, 4.5, 36, "stucco_trim")
    lantern(side * 3.7, 4.9, 36)
    lamp(side * 3.4, 3.6, 37.8, "warm", 9.0, 1.7)
    put("sentry_box", side * 6.2, 33.6)
    put("flagpole", side * 9.0, 12.6)
for x in range(-33, 34, 6):
    trim(0.8, 3.8, 0.2, x if abs(x) > 4 else 4.4 * (1 if x > 0 else -1), 1.9, 36.36, "stucco_trim")
sign("EMBASSY OF VARESIA", -13.0, 2.6, 36.33, 56)
for x in (-44, -20, 20, 44):
    put("lamp_post", x, 54.0)
put("limo", -14.0, 44.0)
put("limo", 13.0, 44.0)
put("sedan", -44.0, 45.0)
put("sedan_b", 30.0, 52.0)
put("sedan_c", 42.0, 46.0)
put("van", -44.0, -18.0)
put("sedan", 44.0, -40.0)
put("sedan_c", 30.0, -58.0)
for z in (26.0, 0.0, -30.0):
    wall_lamp(-51.7, z, 1, 0)
    wall_lamp(51.7, z, -1, 0)
for x in (-24.0, 6.0, 40.0):
    wall_lamp(x, -63.7, 0, 1)
put("dumpster", -49.5, 8.0)
put("crate_stack", -49.6, -30.0)
put("box_pile", -38.0, -9.0)
put("dumpster", 49.5, 6.0)

# ---------------------------------------------------------------- the gardens and forecourt
put("fountain", 13.5, 24.0)
put("fountain", -13.5, 24.0)
for z in (16.0, 22.0, 28.0):
    for x in (-3.6, 3.6):
        put("terrace_lamp", x, z)
for x in (-22.0, -18.0, 18.0, 22.0):
    put("cypress", x, 33.0)
for z in (26.0, 12.0, -14.0, -38.0):
    put("cypress", -34.4, z)
    put("cypress", 34.4, z)
for z in (16.0, -20.0):
    put("clipped_hedge", -26.4, z)
    put("clipped_hedge", 27.5, z - 4.0)
put("olive_tree", -31.0, -46.0)
put("olive_tree", 31.0, -46.0)
put("statue", 0.0, -46.0)
put("bench", -8.0, -50.4)
put("bench", 8.0, -50.4)
put("generator", -32.0, -26.0)
for x, z in ((-30.0, 30.0), (30.0, 30.0), (-18.0, -46.0), (18.0, -46.0), (31.0, -12.0), (-31.0, -12.0)):
    put("lamp_post", x, z)

# ---------------------------------------------------------------- the chancery: walls
wall(-24, 10, -12, 10, "facade")
wall(-12, 10, 12, 10, "facade", doors=[(0.0, 3.0)])
wall(12, 10, 24, 10, "facade")
wall(-24, -40, -24, 10, "facade", doors=[(-33.0, 1.4), (2.0, 1.4)])
wall(24, -40, 24, 10, "facade")
wall(-24, -40, 24, -40, "facade", doors=[(0.0, 1.8)])
wall(-12, -6, 12, -6, "ivory", doors=[(0.0, 3.0)])
wall(-12, -40, -12, 10, "damask", doors=[(-33.0, 1.4), (-18.0, 1.4), (4.0, 1.4)])
wall(12, -40, 12, 10, "damask_blue", doors=[(-33.0, 1.4), (-18.0, 1.4), (4.0, 1.4)])
wall(-24, -10, -12, -10, "ivory", doors=[(-18.0, 1.4)])
wall(12, -10, 24, -10, "walnut", doors=[(18.0, 1.4)])
wall(-24, -26, -12, -26, "ivory", doors=[(-18.0, 1.4)])
wall(-12, -26, 12, -26, "ivory", doors=[(-6.0, 1.6)])
wall(12, -26, 24, -26, "walnut", doors=[(18.0, 1.4)])

# The outside of it: a stone base, a cornice, and tall windows between pilasters.
for x0, x1, z0, z1 in ((-24.6, 24.6, 10.18, 10.34), (-24.6, 24.6, -40.34, -40.18)):
    for piece_x0, piece_x1 in ((x0, -1.9), (1.9, x1)):
        trim(piece_x1 - piece_x0, 0.7, z1 - z0, (piece_x0 + piece_x1) / 2, 0.35, (z0 + z1) / 2, "rustic")
for y, h, deep, color in ((4.3, 0.2, 0.7, "stucco_trim"), (4.62, 0.44, 0.45, "facade"), (4.9, 0.12, 0.6, "stucco_trim")):
    for z in (10.0, -40.0):
        trim(48.8, h, deep, 0, y, z, color)
    for x in (-24.0, 24.0):
        trim(deep, h, 50.8, x, y, -15, color)


def tall_window(u, at, along_x, out, lit):
    def piece(du, run, h, y, deep, color, proud=0.0, **flags):
        off = at + out * (deep / 2 + proud)
        if along_x:
            trim(run, h, deep, u + du, y, off, color, **flags)
        else:
            trim(deep, h, run, off, y, u + du, color, **flags)
    piece(0, 1.5, 2.5, 2.1, 0.05, "stucco_trim")
    piece(0, 1.22, 2.24, 2.1, 0.03, "warm" if lit else "night", 0.04, **({"glow": True} if lit else {}))
    piece(0, 0.06, 2.24, 2.1, 0.02, "stucco_trim", 0.07)
    piece(0, 1.22, 0.06, 2.65, 0.02, "stucco_trim", 0.07)
    piece(0, 1.8, 0.14, 0.85, 0.26, "stone")
    piece(0, 1.8, 0.18, 3.45, 0.24, "stucco_trim")


for i, x in enumerate((-20.5, -15.5, -8.0, -4.5, 4.5, 8.0, 15.5, 20.5)):
    tall_window(x, 10.18, True, 1, i not in (0, 6))
for i, x in enumerate((-20.0, -14.0, -7.0, 7.0, 14.0, 20.0)):
    tall_window(x, -40.18, True, -1, i == 2)
for i, z in enumerate((6.0, -5.0, -14.0, -22.0)):
    tall_window(z, -24.18, False, -1, i % 2 == 0)
for i, z in enumerate((5.0, -2.0, -14.0, -22.0, -37.0)):
    tall_window(z, 24.18, False, 1, i in (0, 2))
# The portico: two columns, a canopy and the flag over the door.
for x in (-2.6, 2.6):
    put("column", x, 11.8)
trim(6.6, 0.4, 2.6, 0, 3.85, 11.4, "stucco_trim")
trim(5.6, 0.3, 2.2, 0, 4.2, 11.3, "facade")
trim(1.6, 1.0, 0.06, 0, 5.3, 10.45, "varesia_red")
trim(1.62, 0.2, 0.07, 0, 5.3, 10.46, "varesia_white")
trim(0.32, 0.32, 0.08, 0, 5.3, 10.47, "gold")
for x in (-6.0, 6.0):
    wall_lamp(x, 10.2, 0, 1, 9.0, 1.7)
for x in (-18.0, 18.0):
    wall_lamp(x, -40.2, 0, -1)
for z in (-20.0, 4.0):
    wall_lamp(-24.2, z, -1, 0, 7.0, 1.2)
wall_lamp(24.2, -8.0, 1, 0, 7.0, 1.2)


def room_light(x, z, reach=9.0, energy=1.5, tile="pendant"):
    put(tile, x, z, 0.0)
    lamp(x, 3.2, z, "warm", reach, energy)


# ---------------------------------------------------------------- the hall
room_light(0.0, 2.0, 12.0, 1.6, "chandelier")
for x in (-9.6, 9.6):
    put("column", x, -3.6)
    put("tub_plant", x, 8.4)
put("side_desk", -6.0, 8.6)
put("lounge_sofa", 8.6, 1.0)
put("painting_x", -11.7, -1.0, 2.0)
put("painting_x", 11.7, -1.0, 2.0)
sign("PRIVATE", -11.7, 2.7, 4.0, 30, 90)
sign("PRIVATE", 11.7, 2.7, 4.0, 30, -90)
# ---------------------------------------------------------------- the reception
for x, z in ((-6.0, -12.0), (6.0, -12.0), (-6.0, -20.0), (6.0, -20.0)):
    room_light(x, z, 9.0, 1.2, "chandelier")
put("stage_piano", 8.6, -23.6)
put("drinks_bar", -10.3, -12.0)
for x, z in ((-4.0, -13.0), (4.0, -10.0), (-4.0, -19.5), (4.0, -18.0)):
    put("party_table", x, z)
for x in (-11.3, 11.3):
    put("urn", x, -24.8)
    put("urn", x, -7.2)
# ---------------------------------------------------------------- the west wing
room_light(-18.0, 0.0, 10.0, 1.6)
put("kitchen_island", -18.0, -2.0)
put("kitchen_counter", -23.3, -6.0)
put("kitchen_counter", -23.3, 7.0)
put("shelving", -13.0, -6.5)
put("coat_rail", -23.3, -8.6)
sign("STAFF", -23.75, 2.5, -8.6, 30, 90)
put("crate_stack", -13.2, 8.4)
room_light(-18.0, -18.0, 9.0, 1.3)
put("wall_screens", -18.0, -25.2)
put("side_desk", -22.6, -16.0)
put("locker", -13.0, -12.0)
put("server_case", -22.8, -12.0)
room_light(-18.0, -33.0, 9.0, 1.2)
put("locker", -22.8, -38.8)
put("locker", -20.8, -38.8)
put("lounge_sofa", -21.8, -29.0)
put("coffee_table", -19.6, -29.0)
# ---------------------------------------------------------------- the east wing
room_light(18.0, 0.0, 10.0, 1.5)
for z in (-7.0, -1.0, 5.0):
    put("bookcase", 23.2, z)
put("globe", 14.0, -7.6)
put("armchair_px", 14.0, 8.0)
put("coffee_table", 18.0, 3.0)
room_light(18.0, -18.0, 9.0, 1.3)
put("office_desk", 19.0, -20.0)
put("sideboard_nx", 23.2, -14.0)
put("armchair_nz", 17.0, -13.0)
put("painting", 14.6, -25.7, 2.0)
# ---------------------------------------------------------------- the back
room_light(-4.0, -33.0, 9.0, 1.0)
room_light(8.0, -33.0, 7.0, 0.8)
for x in (-9.0, -3.0, 3.0, 9.0):
    put("bust", x, -27.2)
put("painting", -8.0, -39.7, 2.0)
put("painting", 7.0, -39.7, 2.0)
put("bench", -5.0, -38.9)
put("bench", 5.0, -38.9)
room_light(18.0, -33.0, 8.0, 1.1)
put("vault_safe", 18.0, -38.9)
put("server_case", 13.0, -38.8)
put("file_cabinet", 22.9, -38.8)
put("file_cabinet", 22.9, -28.0)
put("office_desk", 15.0, -29.0)
sign("CIPHER ROOM", 11.7, 2.7, -33.0, 30, -90)


# ---------------------------------------------------------------- dressing
# Rooms are read from their walls: a dado, a rail, a skirting and a cornice.
ROOMS = [(-12, 12, -6, 10, "walnut", True), (-12, 12, -26, -6, "walnut", True), (-24, -12, -10, 10, "stucco_trim", False),
         (-24, -12, -26, -10, "walnut", False), (-24, -12, -40, -26, "walnut", False), (12, 24, -10, 10, "walnut", True),
         (12, 24, -26, -10, "walnut", True), (-12, 12, -40, -26, "walnut", True), (12, 24, -40, -26, "iron", False)]
OPENINGS = {"x": {}, "z": {}}
for entry in place:
    if "wall" in entry:
        x, _, z = entry["at"]
        tx, tz = entry["wall"]["to"]
        axis, line = ("x", z) if abs(tz - z) < 1e-6 else ("z", x)
        for gap in entry["wall"].get("doors", []):
            OPENINGS[axis].setdefault(line, []).append((gap["at"], gap["width"]))
OPENINGS["z"].setdefault(24.0, []).append((-34.0, 1.6))


def runs(start, end, gaps):
    cursor = start
    for at, width in sorted(gaps):
        if start < at < end:
            yield cursor, at - width / 2 - 0.12
            cursor = at + width / 2 + 0.12
    yield cursor, end


for x0, x1, z0, z1, wood, panelled in ROOMS:
    for axis, line, start, end, inward in (("x", z0, x0, x1, 1), ("x", z1, x0, x1, -1), ("z", x0, z0, z1, 1), ("z", x1, z0, z1, -1)):
        face = line + inward * 0.19
        for p, q in runs(start + 0.2, end - 0.2, OPENINGS[axis].get(line, [])):
            if q - p < 0.3:
                continue
            def band(h, y, deep, color, u=(p + q) / 2, run=q - p):
                if axis == "x":
                    trim(run, h, deep, u, y, face, color)
                else:
                    trim(deep, h, run, face, y, u, color)
            band(0.18, 0.09, 0.05, wood)
            band(0.2, 4.08, 0.1, "stucco_trim")
            if panelled:
                band(0.9, 0.63, 0.02, wood)
                band(0.08, 1.12, 0.06, "gold" if wood == "walnut" else wood)
                count = int((q - p) // 3.2)
                for i in range(count):
                    u = p + (q - p) * (i + 0.5) / count
                    band(1.5, 2.35, 0.02, "stucco_trim", u, 1.2)
                    band(1.34, 2.35, 0.03, "velvet" if i % 2 else "night", u, 1.04)
# Tall curtains by the ballroom's doors and banners of the republic.
for x in (-11.7, 11.7):
    for z in (-24.6, -8.0):
        trim(0.14, 3.6, 0.9, x, 2.0, z, "velvet")
for x in (-9.0, 9.0):
    trim(1.3, 2.6, 0.05, x, 2.5, -25.78, "varesia_red")
    trim(1.32, 0.34, 0.06, x, 2.5, -25.77, "varesia_white")
    trim(0.5, 0.5, 0.07, x, 2.5, -25.76, "gold")
# A rug under the ambassador's desk, another in the library.
rug(15.0, 22.0, -23.0, -15.0, "velvet", 0.012)
rug(14.5, 21.5, -2.0, 7.0, "damask_blue", 0.012)
# Lit path through the gardens, low enough not to need lamps of their own.
for z in range(-44, 33, 7):
    for x in (-25.2, 25.2):
        trim(0.12, 0.7, 0.12, x, 0.35, z, "iron")
        trim(0.22, 0.14, 0.22, x, 0.77, z, "warm", glow=True)
for x in (-29.0, 29.0):
    wall_lamp(x, -51.7, 0, 1, 9.0, 1.3)
    wall_lamp(x, 35.7, 0, -1, 9.0, 1.3)
for z in (-32.0, 8.0):
    wall_lamp(-35.7, z, 1, 0, 9.0, 1.3)
    wall_lamp(35.7, z, -1, 0, 9.0, 1.3)

# ------------------------------------------------------------ the people
def guard(name, patrol, **extra):
    entry = {"name": name, "at": [patrol[0][0], 0.05, patrol[0][1]], "patrol": patrol}
    entry.update(extra)
    return entry


def person(name, x, z, yaw, uniform, look, greeting, stroll=()):
    entry = {"name": name, "at": [x, 0, z], "yaw_degrees": yaw, "uniform": uniform, "look": look, "greeting": greeting}
    if stroll:
        entry["stroll"] = [[x, z]] + [list(point) for point in stroll]
    return entry


def door(x, z, width, turn, label, key=None, leaf=(0.24, 0.16, 0.1), trim_=(0.55, 0.42, 0.24)):
    entry = {"at": [x, 0.0, z], "width": width, "turn": turn, "label": label, "leaf": list(leaf), "trim": list(trim_)}
    if key:
        entry["lock"] = "key"
        entry["key"] = key
    return entry


def job(label, action, at, seconds, **extra):
    entry = {"label": label, "action": action, "at": at, "seconds": seconds}
    entry.update(extra)
    return entry


BLACK = [0.05, 0.05, 0.07]
WHITE = [0.70, 0.68, 0.62]
GOWNS = ([0.34, 0.06, 0.10], [0.05, 0.12, 0.26], [0.06, 0.22, 0.16], [0.30, 0.22, 0.08], [0.20, 0.08, 0.26])


def circle(prefix, x, z, count, radius, lines):
    found = []
    for i in range(count):
        angle = math.tau * i / count + 0.4
        px, pz = round(x + radius * math.sin(angle), 2), round(z + radius * math.cos(angle), 2)
        yaw = round(math.degrees(math.atan2(px - x, pz - z)))
        colour = BLACK if i % 2 else GOWNS[(i + len(prefix)) % len(GOWNS)]
        found.append(person("%s%d" % (prefix, i + 1), px, pz, yaw, colour, "guest", lines[i % len(lines)]))
    return found


civilians = [
    person("Ambassador", 0.0, -15.5, 180, BLACK, "handler", "Varesia thanks you for coming. Whoever you are."),
    person("Pianist", 8.6, -21.6, 0, BLACK, "handler", "Anything but the anthem. Twice is enough."),
    person("Barman", -11.3, -12.0, -90, WHITE, "clerk", "Varesian brandy. It is an acquired regret."),
    person("Waiter", -2.0, -9.0, 0, WHITE, "clerk", "Canape? The fish ones are yesterday's.", [(-2.0, -21.0), (3.0, -21.0), (2.0, -9.0)]),
    person("Waitress", 9.0, -15.0, -90, WHITE, "clerk", "The attache never drinks. He counts.", [(0.8, -15.0), (0.8, -4.0), (-0.8, -4.0), (-0.8, -15.0)]),
    person("Porter", -5.0, 6.0, 180, [0.30, 0.04, 0.05], "clerk", "Invitations are on trust tonight, sir."),
    person("Attache", 17.0, -4.0, 90, [0.14, 0.14, 0.18], "handler", "This library is closed to guests."),
    person("Cook", -21.0, 3.0, 90, [0.66, 0.66, 0.62], "clerk", "Out of my kitchen."),
    person("Scullion", -15.0, -7.0, 0, [0.40, 0.42, 0.40], "clerk", "We are a waiter short. The jackets are by the wall."),
    person("Chauffeur1", -11.0, 44.0, 90, BLACK, "clerk", "He said an hour. That was three ago."),
    person("Chauffeur2", 16.0, 44.0, -90, BLACK, "clerk", "Do not lean on the paint."),
    person("Driver", 28.0, -57.0, -90, [0.12, 0.12, 0.14], "clerk", "Engine's cold. Say when."),
] + circle("Envoy", -6.0, -16.0, 3, 1.1, ("Trade, they call it.", "The list? What list?", "Smile, he is looking.")) \
  + circle("Gossip", 6.0, -15.0, 4, 1.1, ("The chief sleeps with his keys.", "Someone opens the cipher room window to smoke.", "Lovely flag.", "Is that brandy?")) \
  + circle("Arrival", 7.0, 4.0, 3, 1.0, ("We were told there would be caviar.", "After you.", "Such columns.")) \
  + circle("Terrace", -6.0, 19.0, 3, 1.0, ("It is cooler out here.", "The garden gate is never locked.", "Who invited him?"))

map_data = {
    "ceilings": [[-12, -6, 12, 10, 4.2, "ceiling"], [-12, -26, 12, -6, 4.2, "ceiling"],
                 [-24, -10, -12, 10, 4.2, "ceiling"], [-24, -26, -12, -10, 4.2, "ceiling"], [-24, -40, -12, -26, 4.2, "ceiling"],
                 [12, -10, 24, 10, 4.2, "ceiling"], [12, -26, 24, -10, 4.2, "ceiling"], [12, -40, 24, -26, 4.2, "ceiling"],
                 [-12, -40, 12, -26, 4.2, "ceiling"]],
    "tiles": "res://data/tiles/embassy.json",
    "rain": False,
    "spawn": [-9.0, 0.05, 52.0],
    "public": [[-52, 36, 52, 56], [-23, 10, 23, 36], [-3, 35, 3, 37], [-12, -26, 12, 10]],
    "private": [],
    # Where somebody in a waiter's jacket has business.
    "service": [[-23.8, -9.8, -12.0, 9.8], [12.0, -9.8, 23.8, 9.8], [12.0, -25.8, 23.8, -10.0], [-12.0, -39.8, 12.0, -26.0]],
    "wardrobe": {"at": [-22.4, 0.05, -8.6]},
    # The ambassador's toast: who leaves their post for it, and where they stand.
    "toast": {
        "speaker": "Ambassador",
        "room": 9.0,
        "guards": [["GuardHall", -3.0, -8.0], ["GuardGallery", -5.0, -23.0], ["SecurityChief", 7.0, -20.0]],
        "movers": [["Arrival1", -2.0, -11.0], ["Arrival2", 2.0, -10.6], ["Arrival3", 0.4, -9.4], ["Waiter", -3.4, -12.6], ["Waitress", 3.4, -13.0]],
    },
    "interiors": [[-24, -40, 24, 10]],
    "guards": [
        guard("GuardGate", [[-7.0, 39.0], [7.0, 39.0]]),
        guard("GuardStreet", [[-30.0, 48.5], [30.0, 48.5]]),
        guard("GuardWestLane", [[-40.0, 26.0], [-40.0, -40.0]], keys=[{"id": "service", "label": "Service gate"}]),
        guard("GuardEastLane", [[40.0, -44.0], [40.0, 26.0]]),
        guard("GuardBackLane", [[-30.0, -58.0], [14.0, -58.0]]),
        guard("GuardForecourtWest", [[-7.5, 14.0], [-7.5, 31.0]]),
        guard("GuardForecourtEast", [[7.5, 31.0], [7.5, 14.0]]),
        guard("GuardWestGarden", [[-29.0, 22.0], [-29.0, -22.0]], keys=[{"id": "guardroom", "label": "Guard room"}]),
        guard("GuardEastGarden", [[29.5, -42.0], [29.5, 18.0]]),
        guard("GuardRearGarden", [[-26.0, -43.5], [14.0, -43.5]]),
        guard("GuardHall", [[-7.0, 7.0], [-7.0, -3.0]]),
        guard("GuardBallroom", [[-9.0, -23.5], [3.0, -23.5]]),
        guard("GuardGallery", [[-8.0, -33.0], [8.0, -33.0]]),
        guard("GuardSecurity", [[-20.0, -13.0], [-20.0, -23.0], [-15.0, -23.0], [-15.0, -13.0]],
              keys=[{"id": "codes", "label": "Security terminal codes", "alts": ["GuardRoom", "GuardHall"]}]),
        guard("GuardRoom", [[-15.5, -30.0], [-15.5, -37.5]]),
        guard("SecurityChief", [[15.0, -15.0], [15.0, -23.0], [21.5, -23.0], [21.5, -15.0]], kind="heavy", rank="sergeant",
              keys=[{"id": "security", "label": "Cipher room"}]),
        guard("GuardCipher", [[17.0, -31.0], [21.0, -31.0], [21.0, -36.0], [17.0, -36.0]], kind="heavy"),
    ],
    "civilians": civilians,
    "cameras": [
        {"name": "CCTV-GATE", "at": [4.6, 3.6, 35.4], "yaw": 0.0, "phase": 0.0},
        {"name": "CCTV-WEST", "at": [-24.5, 3.4, 9.0], "yaw": 3.1416, "phase": 2.0},
        {"name": "CCTV-EAST", "at": [24.5, 3.4, -20.0], "yaw": 0.0, "phase": 1.0},
        {"name": "CCTV-GALLERY", "at": [-11.6, 3.2, -30.0], "yaw": -1.5708, "phase": 3.0},
        {"name": "CCTV-CIPHER", "at": [23.6, 3.2, -27.0], "yaw": 0.8, "phase": 4.0},
        {"name": "CCTV-GARDEN", "at": [23.0, 3.4, -40.5], "yaw": 1.3, "phase": 1.5},
    ],
    "windows": [
        {"at": [24.0, -34.0], "turn": 90, "outside": 1, "half": 0.22, "label": "Cipher room window"},
    ],
    "doors": [
        door(0, 10.0, 3.0, 0, "Front doors", leaf=(0.14, 0.08, 0.04)),
        door(-36.0, -4.0, 1.8, 90, "Service gate", key="service", leaf=(0.1, 0.11, 0.12), trim_=(0.46, 0.45, 0.4)),
        door(20.0, -52.0, 2.0, 0, "Garden gate", leaf=(0.1, 0.11, 0.12), trim_=(0.46, 0.45, 0.4)),
        door(-24.0, 2.0, 1.4, 90, "Kitchen door"),
        door(-24.0, -33.0, 1.4, 90, "Guard room side door", key="guardroom"),
        door(0.0, -40.0, 1.8, 0, "Terrace door"),
        door(-12.0, 4.0, 1.4, 90, "Kitchen"),
        door(12.0, 4.0, 1.4, 90, "Library"),
        door(-12.0, -18.0, 1.4, 90, "Security office", key="office"),
        door(12.0, -18.0, 1.4, 90, "Ambassador's study", key="office"),
        door(-18.0, -10.0, 1.4, 0, "Security back door"),
        door(18.0, -10.0, 1.4, 0, "Study"),
        door(-18.0, -26.0, 1.4, 0, "Guard room"),
        door(-6.0, -26.0, 1.6, 0, "Gallery"),
        door(-12.0, -33.0, 1.4, 90, "Gallery guard door"),
        door(12.0, -33.0, 1.4, 90, "Cipher room", key="security"),
        door(18.0, -26.0, 1.4, 0, "Cipher room inner door", key="security"),
    ],
    "supplies": [[-49.6, 0.05, 20.0], [49.6, 0.05, -20.0], [-13.2, 0.05, -23.0], [-22.6, 0.05, -35.0], [-34.6, 0.05, 33.0]],
    "stashes": [[-49.4, 0.05, -34.0], [33.8, 0.05, 33.8], [-33.8, 0.05, -49.6], [-13.4, 0.05, -28.0], [50.0, 0.05, -61.0]],
    "alarm_panels": [
        {"at": [-11.76, 1.55, 7.0], "face": [1, 0]},
        {"at": [11.76, 1.55, -8.0], "face": [-1, 0]},
        {"at": [-6.0, 1.55, -39.76], "face": [0, 1]},
        {"at": [35.64, 1.55, 6.0], "face": [-1, 0]},
    ],
    "side_objectives": [
        job("Photograph the guest book", "Photograph the guest book", [-6.0, 1.1, 8.6], 2.6),
        job("Bug the ambassador's desk", "Plant the bug", [19.0, 0.95, -20.0], 3.0),
        job("Photograph the duty roster", "Photograph the roster", [-19.6, 0.8, -29.0], 2.4),
        job("Wipe the camera recordings", "Wipe the recorder", [-22.6, 1.1, -16.0], 3.0, effect="wipe_footage"),
        job("Cut the embassy's power", "Stall the generator", [-32.0, 1.1, -24.9], 2.4, effect="blackout", face=[0, 1]),
        job("Kill the alarm system", "Hack the alarm system", [-23.74, 1.25, -22.0], 3.0, effect="alarm_off", face=[1, 0]),
    ],
}

library = {"palette": palette, "tiles": tiles}


# ---------------------------------------------------------------- audit
# Something to get behind where the guards' rounds cross open ground: hedges in
# the grounds, a statue or a sideboard indoors.
for x, z in ((-8.5, 33.5), (8.5, 33.5), (-30.0, 51.0), (-40.0, 28.5), (42.5, 26.0), (-42.5, -40.0), (-30.0, -55.5), (16.5, -58.0)):
    put("clipped_hedge", x, z)
for name, x, z in (("statue", 19.0, -33.0), ("sideboard_nx", -18.0, -21.0), ("statue", -17.5, -32.0), ("sideboard_px", -9.5, -29.0)):
    put(name, x, z)


def solids():
    """Footprints of everything a body cannot walk through, from the data itself."""
    found = []

    def add(w, d, x, z):
        found.append((x - w / 2, z - d / 2, x + w / 2, z + d / 2))

    def take(part, ox, oy, oz):
        if part.get("art") or part.get("solid") is False or "box" not in part:
            return
        w, h, d = part["box"]
        x, y, z = part["at"]
        if oy + y + h / 2 > 0.25 and oy + y - h / 2 < 1.7:
            add(w, d, ox + x, oz + z)

    for entry in place:
        x, y, z = entry["at"]
        if "tile" in entry:
            for part in tiles[entry["tile"]]:
                take(part, x, y, z)
        elif "wall" in entry:
            spec = entry["wall"]
            tx, tz = spec["to"]
            along_x = abs(tz - z) < 1e-6
            start, end = (x, tx) if along_x else (z, tz)
            cursor = start
            runs = []
            for gap in sorted(spec.get("doors", []), key=lambda g: g["at"]):
                runs.append((cursor, gap["at"] - gap["width"] / 2))
                cursor = gap["at"] + gap["width"] / 2
            runs.append((cursor, end))
            for p, q in runs:
                if q - p > 0.01:
                    if along_x:
                        add(q - p, spec["thickness"], (p + q) / 2, z)
                    else:
                        add(spec["thickness"], q - p, x, (p + q) / 2)
        else:
            take(dict(entry, at=[0, 0, 0]), x, y, z)
    return found


SOLIDS = solids()


def free(x, z, clear=0.45):
    return not any(s[0] - clear < x < s[2] + clear and s[1] - clear < z < s[3] + clear for s in SOLIDS)


def walkable_line(points, clear=0.38):
    bad = []
    for (xa, za), (xb, zb) in zip(points, points[1:] + points[:1]):
        steps = max(2, int(math.hypot(xb - xa, zb - za) / 0.25))
        for i in range(steps + 1):
            x, z = xa + (xb - xa) * i / steps, za + (zb - za) * i / steps
            if not free(x, z, clear):
                bad.append((round(x, 1), round(z, 1)))
                break
    return bad


def audit():
    problems = []
    for g in map_data["guards"]:
        for p in g["patrol"]:
            if not free(p[0], p[1], 0.4):
                problems.append("%s stands in a solid at %s" % (g["name"], p))
        for bad in walkable_line(g["patrol"]):
            problems.append("%s patrol blocked near %s" % (g["name"], bad))
    for c in map_data["civilians"]:
        if not free(c["at"][0], c["at"][2], 0.33):
            problems.append("civilian %s in a solid" % c["name"])
        if "stroll" in c:
            for bad in walkable_line(c["stroll"], 0.33):
                problems.append("%s stroll blocked near %s" % (c["name"], bad))
    for label, points in (("supply", map_data["supplies"]), ("stash", map_data["stashes"]), ("spawn", [map_data["spawn"]])):
        for s in points:
            if not free(s[0], s[2], 0.35):
                problems.append("%s blocked %s" % (label, s))
    return problems


if __name__ == "__main__":
    for line in audit():
        print("AUDIT:", line)
    with open("data/tiles/embassy.json", "w") as out:
        json.dump(library, out, indent=1)
        out.write("\n")
    with open("data/maps/embassy.json", "w") as out:
        body = json.dumps(map_data, indent=1)[:-2]
        out.write(body + ',\n "place": [\n')
        out.write(",\n".join("  " + json.dumps(entry) for entry in place))
        out.write("\n ]\n}\n")
    print("%d entries, %d tiles, %d colours" % (len(place), len(tiles), len(palette)))
