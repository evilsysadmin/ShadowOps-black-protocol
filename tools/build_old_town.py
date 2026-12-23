#!/usr/bin/env python3
"""Generates data/maps/old_town.json and data/tiles/old_town.json (Saint's Eve).

A hill town on the night of its patron saint. The agent comes in with the crowd
by the south gate, walks up the main street to the square (stalls, band, the
saint on his float), past the church and the tavern, gets into the Palazzo Ruvo
for the deeds in the notary's safe, and leaves by a car in the lane behind it.
North is -z. The level is plain data (docs/maps.md) and this script is the
author's pencil. Run from the repository root:  python3 tools/build_old_town.py
"""
import json
import math
import random

interior = json.load(open("data/tiles/interior.json"))
casino = json.load(open("data/tiles/casino.json"))
docks = json.load(open("data/tiles/docks.json"))
villa = json.load(open("data/tiles/villa.json"))
rng = random.Random(1509)

palette = {}
for library in (docks, casino, interior, villa):
    palette.update(library["palette"])
palette.update({
    "damask": {"rgb": [0.34, 0.09, 0.09], "roughness": 0.85, "surface": "wallpaper"},
    "damask_green": {"rgb": [0.11, 0.22, 0.17], "roughness": 0.85, "surface": "wallpaper"},
    "ceiling": {"rgb": [0.50, 0.45, 0.36], "roughness": 0.9, "surface": "plaster"},
    "kitchen_tile": {"rgb": [0.55, 0.58, 0.55], "roughness": 0.35, "surface": "tile"},
    "cobble": {"rgb": [0.25, 0.23, 0.21], "roughness": 0.55, "surface": "paving"},
    "square_stone": {"rgb": [0.36, 0.31, 0.25], "roughness": 0.5, "surface": "paving"},
    "town_wall": {"rgb": [0.34, 0.29, 0.23], "roughness": 0.85, "surface": "brick"},
    "ochre": {"rgb": [0.55, 0.36, 0.14], "roughness": 0.85, "surface": "limewash"},
    "rose": {"rgb": [0.52, 0.25, 0.19], "roughness": 0.85, "surface": "limewash"},
    "chalk": {"rgb": [0.62, 0.58, 0.50], "roughness": 0.85, "surface": "limewash"},
    "slate_blue": {"rgb": [0.24, 0.31, 0.40], "roughness": 0.85, "surface": "limewash"},
    "sage": {"rgb": [0.30, 0.37, 0.26], "roughness": 0.85, "surface": "limewash"},
    "roof_clay": {"rgb": [0.38, 0.14, 0.08], "roughness": 0.7, "surface": "tile"},
    "shutter_green": {"rgb": [0.07, 0.19, 0.13], "roughness": 0.7},
    "shutter_blue": {"rgb": [0.08, 0.15, 0.30], "roughness": 0.7},
    "shutter_brown": {"rgb": [0.20, 0.10, 0.05], "roughness": 0.7},
    "awning_red": {"rgb": [0.50, 0.07, 0.05], "roughness": 0.8},
    "awning_gold": {"rgb": [0.66, 0.44, 0.08], "roughness": 0.8},
    "awning_teal": {"rgb": [0.05, 0.30, 0.30], "roughness": 0.8},
    "awning_cream": {"rgb": [0.72, 0.66, 0.52], "roughness": 0.8},
    "fruit_orange": [0.80, 0.34, 0.05],
    "fruit_lemon": [0.82, 0.68, 0.08],
    "fruit_green": [0.22, 0.42, 0.09],
    "bread": [0.55, 0.33, 0.12],
    "flower_red": [0.62, 0.05, 0.08],
    "flower_white": [0.85, 0.83, 0.74],
})


def b(w, h, d, x, y, z, color, **flags):
    part = {"box": [w, h, d], "at": [x, y, z], "color": color}
    part.update(flags)
    return part


def a(w, h, d, x, y, z, color, **flags):
    """A part that is only seen."""
    return b(w, h, d, x, y, z, color, art=True, **flags)


def lathe(profile, x, y, z, color, segments=12, **flags):
    return dict({"lathe": profile, "segments": segments, "at": [x, y, z], "color": color, "art": True}, **flags)


tiles = {}


def borrow(library, *names):
    for name in names:
        tiles[name] = library["tiles"][name]


borrow(villa, "fountain", "cypress", "olive_tree", "statue", "urn", "column", "globe", "bench", "dining_table", "kitchen_island",
       "kitchen_counter", "shelving", "office_desk", "bookcase", "lounge_sofa", "coffee_table", "file_cabinet",
       "server_case", "wall_screens", "side_desk", "box_pile", "crate_stack", "dumpster", "lamp_post", "push_cart",
       "pallet", "barrel_trio", "sedan", "sedan_b", "sedan_c", "sedan_d", "van", "parasol", "bar_stool",
       "stage_piano", "vault_safe", "generator", "painting", "painting_x", "tub_plant", "chandelier", "pendant",
       "drinks_bar", "party_table", "festoon", "terrace_lamp", "armchair_px", "armchair_nx", "armchair_nz",
       "sideboard_px", "sideboard_nx")


def goods(colour, x0, z, n, y=1.06):
    """A crate of round things on a stall counter."""
    parts = [a(0.56, 0.1, 0.5, x0, y - 0.03, z, "planks")]
    for i in range(n):
        dx, dz = -0.18 + 0.18 * (i % 3), -0.12 + 0.24 * (i // 3)
        parts.append(lathe([[0, 0], [0.06, 0.02], [0.085, 0.085], [0.05, 0.15], [0, 0.16]], x0 + dx, y, z + dz, colour, 8))
    return parts


def stall(awning, wares):
    """A market stall, counter to the south (+z) side, striped awning overhead."""
    parts = [
        b(2.6, 0.95, 0.8, 0, 0.475, 0.1, "planks", hidden=True),
        a(2.7, 0.07, 0.9, 0, 0.98, 0.1, "planks"),
        a(2.5, 0.8, 0.04, 0, 0.48, 0.5, awning),
        a(2.52, 0.08, 0.05, 0, 0.82, 0.52, "awning_cream"),
    ]
    for px in (-1.3, 1.3):
        for pz in (-0.45, 0.55):
            parts.append(a(0.07, 2.5, 0.07, px, 1.25, pz, "trunk"))
    for i in range(7):
        shade = awning if i % 2 == 0 else "awning_cream"
        parts.append(a(0.41, 0.05, 1.45, -1.23 + 0.41 * i, 2.52, 0.08, shade))
        parts.append(a(0.41, 0.22, 0.04, -1.23 + 0.41 * i, 2.40, 0.80, shade))
    for i, colour in enumerate(wares):
        parts += goods(colour, -0.85 + 0.85 * i, 0.12, 6)
    parts.append(a(0.08, 0.1, 0.08, 0.9, 2.3, 0.6, "warm", glow=True))
    return parts


tiles["stall_fruit"] = stall("awning_red", ["fruit_orange", "fruit_lemon", "fruit_green"])
tiles["stall_bread"] = stall("awning_gold", ["bread", "bread", "fruit_lemon"])
tiles["stall_flowers"] = stall("awning_teal", ["flower_red", "flower_white", "flower_red"])

# A candle stand: the town's vigil for the saint.
tiles["candles"] = [
    b(0.9, 0.85, 0.45, 0, 0.425, 0, "iron", hidden=True),
    a(0.95, 0.06, 0.5, 0, 0.86, 0, "iron"),
    a(0.06, 0.85, 0.06, -0.42, 0.43, 0, "iron"), a(0.06, 0.85, 0.06, 0.42, 0.43, 0, "iron"),
] + [a(0.045, 0.12 + 0.02 * (i % 3), 0.045, -0.36 + 0.12 * i, 0.95 + 0.01 * (i % 3), -0.1 + 0.2 * (i % 2), "candle") for i in range(7)] \
  + [a(0.035, 0.05, 0.035, -0.36 + 0.12 * i, 1.04 + 0.02 * (i % 3), -0.1 + 0.2 * (i % 2), "warm", glow=True) for i in range(7)]

# The saint on his float, ready to be carried round at midnight.
tiles["saint_float"] = [
    b(2.0, 1.0, 3.0, 0, 0.5, 0, "walnut", hidden=True),
    a(2.0, 0.3, 3.0, 0, 0.8, 0, "walnut"), a(2.1, 0.07, 3.1, 0, 0.98, 0, "gold"),
    a(1.9, 0.55, 2.9, 0, 0.36, 0, "velvet"), a(1.92, 0.06, 2.92, 0, 0.12, 0, "gold"),
    a(0.12, 0.12, 4.4, -0.8, 0.82, 0, "trunk"), a(0.12, 0.12, 4.4, 0.8, 0.82, 0, "trunk"),
    a(0.8, 0.4, 0.8, 0, 1.2, 0, "stucco_trim"),
    lathe([[0, 1.4], [0.34, 1.4], [0.24, 1.95], [0.18, 2.35], [0.24, 2.55], [0.1, 2.68], [0.15, 2.82], [0.11, 2.98], [0, 3.02]], 0, 0, 0, "marble", 14),
    lathe([[0.22, 3.04], [0.25, 3.06], [0.22, 3.08], [0.22, 3.04]], 0, 0, 0, "gold", 16, glow=True),
    a(0.5, 0.9, 0.06, 0, 2.0, -0.2, "velvet"),
] + [a(0.05, 0.22, 0.05, x, 1.12, z, "candle") for x in (-0.82, 0.82) for z in (-1.3, -0.65, 0.65, 1.3)] \
  + [a(0.04, 0.06, 0.04, x, 1.27, z, "warm", glow=True) for x in (-0.82, 0.82) for z in (-1.3, -0.65, 0.65, 1.3)] \
  + [{"foliage": [0.5, 0.28, 0.5], "at": [x, 1.14, z], "color": "leaf"} for x in (-0.55, 0.55) for z in (-1.05, 1.05)]

tiles["cafe_table"] = [
    b(0.75, 0.8, 0.75, 0, 0.4, 0, "iron", hidden=True),
    lathe([[0, 0], [0.26, 0.02], [0.04, 0.08], [0.035, 0.74], [0.42, 0.76], [0.42, 0.8], [0, 0.8]], 0, 0, 0, "iron", 16),
    lathe([[0, 0.8], [0.045, 0.8], [0.05, 0.92], [0, 0.91]], 0.12, 0, 0.08, "glass", 8),
    lathe([[0, 0.8], [0.04, 0.8], [0.04, 0.98], [0.015, 1.03], [0.015, 1.1], [0, 1.1]], -0.12, 0, -0.05, "green", 8),
]
for side, sign_ in (("w", -1), ("e", 1)):
    tiles["cafe_chair_" + side] = [
        a(0.42, 0.05, 0.42, 0, 0.46, 0, "iron"),
        a(0.04, 0.46, 0.04, -0.18, 0.23, -0.18, "iron"), a(0.04, 0.46, 0.04, 0.18, 0.23, -0.18, "iron"),
        a(0.04, 0.46, 0.04, -0.18, 0.23, 0.18, "iron"), a(0.04, 0.46, 0.04, 0.18, 0.23, 0.18, "iron"),
        a(0.04, 0.46, 0.36, sign_ * 0.19, 0.72, 0, "iron"),
    ]

# Long across the nave (z), the back to the east: the faithful look at the altar.
tiles["pew"] = [
    b(0.55, 0.9, 2.6, 0, 0.45, 0, "mahogany", hidden=True),
    a(0.42, 0.07, 2.6, -0.05, 0.46, 0, "mahogany"), a(0.06, 0.5, 2.6, 0.19, 0.72, 0, "walnut"),
    a(0.55, 0.95, 0.07, 0, 0.475, -1.3, "walnut"), a(0.55, 0.95, 0.07, 0, 0.475, 1.3, "walnut"),
]
tiles["altar"] = [
    b(3.2, 1.05, 1.1, 0, 0.525, 0, "marble", hidden=True),
    a(3.0, 0.95, 0.9, 0, 0.475, 0, "marble"), a(3.3, 0.08, 1.15, 0, 0.99, 0, "stucco_trim"),
    a(2.2, 0.5, 0.02, 0, 0.6, 0.47, "velvet"), a(0.5, 0.5, 0.025, 0, 0.6, 0.48, "gold"),
    a(0.08, 0.7, 0.08, 0, 1.38, -0.2, "gold"), a(0.42, 0.08, 0.08, 0, 1.55, -0.2, "gold"),
] + [a(0.06, 0.34, 0.06, x, 1.2, 0, "candle") for x in (-1.2, -0.8, 0.8, 1.2)] \
  + [a(0.045, 0.07, 0.045, x, 1.42, 0, "warm", glow=True) for x in (-1.2, -0.8, 0.8, 1.2)]

tiles["well"] = [
    b(1.5, 0.9, 1.5, 0, 0.45, 0, "stone", hidden=True),
    lathe([[0.55, 0], [0.8, 0], [0.8, 0.85], [0.86, 0.9], [0.86, 1.0], [0.55, 1.0], [0.55, 0]], 0, 0, 0, "stone", 18),
    a(1.1, 0.02, 1.1, 0, 0.6, 0, "night"),
    a(0.1, 1.5, 0.1, -0.72, 1.7, 0, "trunk"), a(0.1, 1.5, 0.1, 0.72, 1.7, 0, "trunk"),
    a(1.7, 0.1, 0.12, 0, 2.45, 0, "trunk"), a(1.9, 0.06, 0.9, 0, 2.62, 0, "roof_clay"),
]

place = []
MAX_RUN = 6.0


def wall(x0, z0, x1, z1, color, doors=(), height=3.4, thickness=0.35, y=0.0, **flags):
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
        entry = {"wall": spec, "at": [p, y, z0] if along_x else [x0, y, p], "color": color}
        entry.update(flags)
        place.append(entry)


def slab(x0, x1, z0, z1, color, step=6.0, y=-0.15, h=0.3, **flags):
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
    place.append(b(round(w, 3), h, round(d, 3), round(x, 3), y, round(z, 3), color, **flags))


def trim(w, h, d, x, y, z, color, **flags):
    box(w, h, d, x, y, z, color, art=True, solid=False, **flags)


def lamp(x, y, z, color, reach, energy, **extra):
    place.append({"lamp": dict({"range": reach, "energy": energy}, **extra), "at": [x, y, z], "color": color})


def sign(text, x, y, z, size=44, turn=None):
    entry = {"sign": text, "at": [x, y, z], "size": size}
    if turn:
        entry["turn"] = turn
    place.append(entry)


def turned_round(yaw):
    return [0, yaw, 0]


# ---------------------------------------------------------------- house fronts
def front(face, at, start, end, height, shutter, door_at=None):
    """Windows, shutters, sills and a door on one face of a house.

    face is the outward direction: "px", "nx", "pz" or "nz"; "at" is the plane of
    the wall, start..end the run along the other axis."""
    out = 1.0 if face[0] == "p" else -1.0
    along_x = face[1] == "z"

    def piece(u, run, h, y, deep, color, proud=0.0, **flags):
        off = at + out * (deep / 2 + proud)
        if along_x:
            trim(run, h, deep, u, y, off, color, **flags)
        else:
            trim(deep, h, run, off, y, u, color, **flags)

    length = end - start
    count = max(1, int(length // 3.0))
    step = length / count
    for i in range(count):
        u = start + step * (i + 0.5)
        for floor, y in enumerate((1.75, 4.45)):
            if y + 1.0 > height:
                continue
            is_door = floor == 0 and door_at is not None and i == door_at % count
            if is_door:
                piece(u, 1.5, 2.55, 1.28, 0.06, "stucco_trim")
                piece(u, 1.2, 2.35, 1.18, 0.05, shutter, 0.05)
                piece(u + 0.4, 0.07, 0.07, 1.15, 0.05, "brass", 0.1)
                piece(u, 1.8, 0.14, 2.65, 0.22, "stone")
                continue
            lit = rng.random() < 0.34
            piece(u, 1.16, 1.5, y, 0.05, "stucco_trim")
            piece(u, 0.92, 1.28, y, 0.03, "warm" if lit else "night", 0.04, **({"glow": True} if lit else {}))
            piece(u, 0.05, 1.28, y, 0.02, "stucco_trim", 0.07)
            piece(u, 0.92, 0.05, y + 0.18, 0.02, "stucco_trim", 0.07)
            piece(u, 1.34, 0.1, y - 0.82, 0.2, "stone")
            for side in (-1, 1):
                piece(u + side * 0.8, 0.42, 1.42, y, 0.07, shutter, 0.02)
            if floor == 1 and i % 2 == 0:
                # A balcony with geraniums.
                piece(u, 2.1, 0.12, y - 1.0, 0.6, "stone")
                piece(u, 2.1, 0.05, y - 0.25, 0.05, "iron", 0.55)
                for k in range(8):
                    piece(u - 0.98 + k * 0.28, 0.035, 0.7, y - 0.6, 0.035, "iron", 0.56)
                for k in (-0.6, 0.55):
                    piece(u + k, 0.34, 0.2, y - 0.84, 0.3, "terracotta", 0.2)
                    piece(u + k, 0.4, 0.2, y - 0.66, 0.34, "leaf", 0.18)
                    piece(u + k, 0.14, 0.1, y - 0.54, 0.16, "flower_red", 0.3)


def house(x0, x1, z0, z1, height, color, shutter, faces="", door_at=1):
    """A solid block of the town: body, eaves, tiled roof and a chimney."""
    nx = max(1, math.ceil((x1 - x0) / 6.0 - 1e-6))
    nz = max(1, math.ceil((z1 - z0) / 6.0 - 1e-6))
    for i in range(nx):
        for j in range(nz):
            xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
            za, zb = z0 + (z1 - z0) * j / nz, z0 + (z1 - z0) * (j + 1) / nz
            box(xb - xa, height, zb - za, (xa + xb) / 2, height / 2, (za + zb) / 2, color)
    w, d, cx, cz = x1 - x0, z1 - z0, (x0 + x1) / 2, (z0 + z1) / 2
    trim(w + 0.5, 0.18, d + 0.5, cx, height + 0.09, cz, "stucco_trim")
    trim(w + 0.3, 0.3, d + 0.3, cx, height + 0.33, cz, "roof_clay")
    trim(w * 0.72, 0.4, d * 0.72, cx, height + 0.68, cz, "roof_clay")
    trim(0.6, 1.1, 0.6, x0 + w * 0.22, height + 1.0, z0 + d * 0.3, "brick")
    trim(w + 0.08, 0.5, d + 0.08, cx, 0.25, cz, "stone")
    for face in faces.split():
        if face == "px":
            front(face, x1, z0 + 0.3, z1 - 0.3, height, shutter, door_at)
        elif face == "nx":
            front(face, x0, z0 + 0.3, z1 - 0.3, height, shutter, door_at)
        elif face == "pz":
            front(face, z1, x0 + 0.3, x1 - 0.3, height, shutter, door_at)
        else:
            front(face, z0, x0 + 0.3, x1 - 0.3, height, shutter, door_at)


def bunting(x0, x1, z, y=3.9):
    """A cord of little flags strung across a street."""
    trim(x1 - x0, 0.015, 0.015, (x0 + x1) / 2, y, z, "iron")
    colours = ("awning_red", "awning_gold", "awning_teal", "awning_cream")
    n = int((x1 - x0) / 0.6)
    for i in range(n):
        x = x0 + (x1 - x0) * (i + 0.5) / n
        sag = 0.25 * math.sin(math.pi * (i + 0.5) / n)
        trim(0.26, 0.22, 0.012, x, y - 0.13 - sag, z, colours[i % 4])
        trim(0.12, 0.12, 0.012, x, y - 0.29 - sag, z, colours[i % 4])


def lantern(x, y, z, color="warm"):
    trim(0.3, 0.36, 0.3, x, y, z, color, glow=True)
    trim(0.36, 0.05, 0.36, x, y + 0.21, z, "iron")
    trim(0.36, 0.05, 0.36, x, y - 0.21, z, "iron")


def wall_lamp(x, z, out_x, out_z, reach=7.0, energy=1.4):
    trim(0.3 if out_x else 0.06, 0.06, 0.3 if out_z else 0.06, x + out_x * 0.15, 3.0, z + out_z * 0.15, "iron")
    lantern(x + out_x * 0.34, 2.78, z + out_z * 0.34)
    lamp(x + out_x * 0.8, 2.8, z + out_z * 0.8, "warm", reach, energy)


# ---------------------------------------------------------------- ground
slab(-56, 56, 52, 64, "asphalt")
slab(-56, 56, 22, 52, "cobble")
slab(-24, 24, -20, 22, "square_stone")
slab(-56, -24, -20, 22, "cobble")
slab(24, 56, -20, 22, "cobble")
slab(-28, 28, -22, -20, "square_stone")
slab(-56, -28, -52, -20, "lawn")
slab(28, 56, -52, -20, "gravel")
slab(-56, 56, -62, -52, "cobble")
# The palazzo floors, room by room.
slab(-12, 12, -36, -22, "flagstone")
slab(-28, -12, -34, -22, "planks")
slab(-28, -12, -52, -34, "tile")
slab(-12, 12, -52, -36, "marble")
slab(12, 28, -38, -22, "walnut")
slab(12, 28, -52, -38, "carpet")
# The church and the tavern.
slab(-52, -28, -14, 18, "marble_dark", y=0.0, h=0.03, art=True, solid=False)
slab(30, 52, -4, 18, "planks", y=0.0, h=0.03, art=True, solid=False)
# A compass of darker stone round the fountain.
for half, color, y in ((6.0, "stone", 0.004), (5.2, "square_stone", 0.006)):
    trim(half * 2, 0.012, half * 2, 0, y, 4, color)
# Road markings outside the gate.
for x in range(-50, 56, 8):
    trim(3.0, 0.02, 0.18, x, 0.015, 58, "paper")

# ---------------------------------------------------------------- the town walls
wall(-56, 52, -3, 52, "town_wall", height=4.6, thickness=0.8)
wall(3, 52, 56, 52, "town_wall", height=4.6, thickness=0.8)
wall(-56, 64, 56, 64, "town_wall", height=2.4, thickness=0.5)
wall(-56, -62, -56, 64, "town_wall", height=4.6, thickness=0.6)
wall(56, -62, 56, 64, "town_wall", height=4.6, thickness=0.6)
wall(-56, -62, 56, -62, "town_wall", height=4.6, thickness=0.6)
# The south gate: two towers and an arch, open for the feast.
for side in (-1, 1):
    box(2.4, 6.4, 2.4, side * 4.2, 3.2, 52, "town_wall")
    for dx in (-0.85, 0.85):
        for dz in (-0.85, 0.85):
            trim(0.6, 0.6, 0.6, side * 4.2 + dx, 6.7, 52 + dz, "town_wall")
    lantern(side * 3.0, 3.0, 53.5)
    lamp(side * 3.4, 3.2, 54.2, "warm", 7.5, 1.7)
    wall_lamp(side * 3.0, 50.8, 0, -1, 7.0, 1.2)
trim(6.0, 1.3, 1.0, 0, 5.2, 52, "town_wall")
trim(6.4, 0.2, 1.3, 0, 5.95, 52, "stucco_trim")
sign("SAN AURELIO", 0, 5.2, 52.52, 74)
for x in (-44, -26, 24, 44):
    put("lamp_post", x, 61.5)
put("sedan", -34, 55)
put("sedan_c", -27, 55)
put("van", -14, 55.5)
put("sedan_d", 16, 55)
put("sedan_b", 32, 60)
for x in (-50, -40, 40, 50):
    put("cypress", x, 61.8)

# ---------------------------------------------------------------- the lower town
# Main street x -6..6, side lanes at x -30..-26 and 26..30, a cross alley at z 36..40.
house(-26, -6, 40, 50, 6.4, "ochre", "shutter_green", "px pz", 1)
house(-26, -16, 24, 36, 7.2, "rose", "shutter_brown", "nx pz", 2)
house(-16, -6, 24, 36, 5.8, "chalk", "shutter_blue", "px pz nz", 0)
house(6, 26, 40, 50, 7.0, "slate_blue", "shutter_brown", "nx pz", 0)
house(6, 16, 24, 36, 6.2, "sage", "shutter_green", "nx pz nz", 2)
house(16, 26, 24, 36, 7.6, "ochre", "shutter_blue", "px pz", 1)
house(-56, -30, 40, 52, 6.0, "chalk", "shutter_blue", "px nz", 3)
house(30, 56, 40, 52, 6.6, "rose", "shutter_green", "nx nz", 2)
# West: the wash-house yard.
house(-56, -46, 24, 40, 5.6, "sage", "shutter_brown", "px", 1)
for x in (-42, -36):
    box(2.6, 0.8, 1.4, x, 0.4, 28, "stone")
    trim(2.3, 0.04, 1.1, x, 0.79, 28, "fountain_water")
for x0 in (-44, -38):
    for z in (33, 36):
        trim(5.0, 0.012, 0.012, x0 + 2.5, 2.5, z, "iron")
        for i, colour in enumerate(("linen", "ivory", "slate_blue", "linen")):
            trim(0.7, 0.9 - 0.1 * (i % 2), 0.02, x0 + 0.8 + i * 1.15, 2.02 + 0.05 * (i % 2), z, colour)
box(0.14, 2.6, 0.14, -44, 1.3, 33, "trunk")
box(0.14, 2.6, 0.14, -33, 1.3, 36, "trunk")
put("barrel_trio", -33, 25.6)
put("crate_stack", -44.6, 38.6)
# East: the cooper's yard, with his van.
house(46, 56, 24, 40, 5.4, "chalk", "shutter_brown", "nx", 1)
put("van", 42, 31)
put("barrel_trio", 33, 26)
put("barrel_trio", 34.4, 27.4)
put("pallet", 38, 37)
put("crate_stack", 32, 37.5)
put("crate_stack", 44.6, 25.6)
put("dumpster", 43.5, 38.6)
for x, z, ox, oz in ((-6, 45, 1, 0), (6, 45, -1, 0), (-6, 30, 1, 0), (6, 30, -1, 0), (-30, 33, -1, 0), (30, 33, 1, 0),
        (-26, 45, -1, 0), (26, 45, 1, 0), (-11, 40, 0, -1), (11, 36, 0, 1)):
    wall_lamp(x, z, ox, oz, 7.0, 1.25)
for z in (27, 33, 43, 49):
    bunting(-6, 6, z, 3.8 if z % 2 else 4.2)
put("urn", -5.4, 48.6)
put("urn", 5.4, 48.6)
put("bench", -5.4, 34)
put("tub_plant", 5.4, 41.6)
put("push_cart", 4.8, 25.4)
sign("VIA DEL PORTO", -5.74, 3.4, 49.0, 36, turned_round(1.5708))
sign("BAKERY", -11, 2.9, 36.24, 44)
sign("BARBER", 11, 2.9, 36.24, 40)

# ---------------------------------------------------------------- the square
put("fountain", 0, 4)
for x, z, kind in ((-13, 12, "stall_fruit"), (-13, 3, "stall_bread"), (-13, -6, "stall_flowers"),
        (13, -6, "stall_bread"), (-7, 18, "stall_flowers"), (7, 18, "stall_fruit")):
    put(kind, x, z)
    lamp(x, 2.3, z + 0.9, "warm", 4.5, 0.9)
# The saint waits by the palazzo steps, between his candles.
# (the float itself is built by scripts/procession.gd, which carries it round)
put("candles", -8.6, -13)
put("candles", -2.4, -13)
lamp(-5.5, 3.4, -11, "warm", 7.0, 1.7)
# The band: a carpet, the town's piano and two strings of bulbs.
trim(9.0, 0.02, 5.4, 9, 0.012, -12.6, "velvet")
trim(8.6, 0.022, 5.0, 9, 0.014, -12.6, "awning_red")
put("stage_piano", 6.6, -13.4)
for x in (9.6, 11.4):
    put("bar_stool", x, -13.6)
    trim(0.3, 0.9, 0.2, x + 0.35, 0.45, -14.2, "mahogany")
for x in (4.5, 13.5):
    box(0.12, 3.4, 0.12, x, 1.7, -15.2, "iron")
trim(9.0, 0.5, 0.05, 9, 3.2, -15.2, "velvet")
sign("FESTA DI SAN AURELIO", 9, 3.2, -15.16, 36)
lamp(9, 3.0, -12, "amber", 7.0, 1.4)
put("festoon", -12, 20)
put("festoon", 12, 20)
put("festoon", -14, -17.4)
put("festoon", 0, 12.5)
for x, z in ((-12, 19), (12, 19), (0, 12.5), (-14, -16), (-17, 4), (17, 8), (0, -17)):
    lamp(x, 3.4, z, "warm", 9.0, 1.25)
for z in (-10, -1, 9, 16):
    bunting(-24, -16, z, 4.3)
    bunting(16, 24, z, 4.3)
for x, z in ((-20, -16), (20, -16), (-20, 19), (20, 19), (-9.5, -2), (9.5, -2), (-9.5, 9), (9.5, 9)):
    put("terrace_lamp", x, z)
for x, z in ((-4.6, 11.4), (4.6, 11.4)):
    put("bench", x, z)
put("urn", -23, 20.6)
put("urn", 23, 20.6)
# Café tables spilling out of the tavern.
for x, z in ((19, 2), (23, -1.5), (19, 11), (23.5, 14), (26.5, 0.5), (26.5, 16)):
    put("cafe_table", x, z)
    put("cafe_chair_w", x - 0.75, z)
    put("cafe_chair_e", x + 0.75, z)
for x, z in ((21, 6.2), (25, 8.4)):
    put("parasol", x, z)

# ---------------------------------------------------------------- the church
wall(-52, 18, -28, 18, "chalk", doors=[(-33, 1.6)], height=6.2, thickness=0.5)
wall(-52, -14, -28, -14, "chalk", height=6.2, thickness=0.5)
wall(-52, -14, -52, 18, "chalk", height=6.2, thickness=0.5)
wall(-28, -14, -28, 18, "chalk", doors=[(2, 2.6)], height=6.2, thickness=0.5)
# The sacristy, in the north-west corner.
wall(-52, -4, -42, -4, "stucco", doors=[(-45, 1.4)], height=3.2)
wall(-42, -14, -42, -4, "stucco", height=3.2)
# Façade: pilasters, rose window and a gable.
for z in (-13.4, -6, -1, 5, 10, 17.4):
    trim(0.3, 6.2, 0.7, -27.62, 3.1, z, "stucco_trim")
def disc(x, y, z, radius, thick, color, **flags):
    """A round thing on a wall that faces along x."""
    place.append(dict({"cylinder": {"top": radius, "bottom": radius, "height": thick}, "at": [x, y, z], "turn": [0, 0, 1.5708], "color": color, "art": True}, **flags))


disc(-27.70, 4.65, 2, 1.25, 0.08, "stucco_trim")
disc(-27.67, 4.65, 2, 1.02, 0.08, "night")
# Twelve lights of coloured glass round a gold boss.
for k in range(12):
    turn = math.tau * k / 12
    for reach, size, colour in ((0.45, 0.2, "amber"), (0.77, 0.27, ("velvet", "awning_teal", "awning_gold")[k % 3])):
        disc(-27.63, round(4.65 + math.sin(turn) * reach, 3), round(2 + math.cos(turn) * reach, 3), size / 2, 0.04, colour, glow=True)
disc(-27.62, 4.65, 2, 0.2, 0.05, "gold", glow=True)
# The arch over the doors, in steps, and a lamp each side of them.
for k, (half, y) in enumerate(((1.75, 2.82), (1.45, 3.05), (1.0, 3.22))):
    trim(0.22 + 0.04 * k, 0.24, half * 2, -27.66, y, 2, "stucco_trim")
for z in (-0.2, 4.2):
    wall_lamp(-27.75, z, 1, 0, 7.5, 1.5)
# Tall stained windows along the front.
for z in (-9.5, -3.5, 7.5, 13.8):
    trim(0.12, 2.9, 1.15, -27.7, 3.1, z, "stucco_trim")
    trim(0.12, 0.3, 0.75, -27.7, 4.7, z, "stucco_trim")
    for i, colour in enumerate(("velvet", "amber", "awning_teal", "amber", "velvet")):
        trim(0.06, 0.48, 0.82, -27.63, 1.95 + i * 0.52, z, colour, glow=True)
    trim(0.04, 2.6, 0.06, -27.59, 3.0, z, "iron")
for k in range(4):
    trim(0.3, 0.55, 9.0 - k * 2.1, -27.8, 6.5 + k * 0.55, 2, "chalk")
trim(0.16, 1.5, 0.16, -27.8, 9.4, 2, "gold")
trim(0.16, 0.16, 0.8, -27.8, 9.7, 2, "gold")
trim(0.4, 0.34, 3.4, -27.62, 2.95, 2, "stucco_trim")
# The bell tower.
box(6.0, 13.0, 6.0, -48.6, 6.5, 21.6, "chalk")
for y in (6.4, 9.6, 13.1):
    trim(6.5, 0.24, 6.5, -48.6, y, 21.6, "stucco_trim")
for dx, dz, w, d in ((3.02, 0, 0.05, 1.6), (0, 3.02, 1.6, 0.05), (0, -3.02, 1.6, 0.05)):
    trim(w, 2.2, d, -48.6 + dx, 11.3, 21.6 + dz, "amber", glow=True)
trim(5.0, 0.8, 5.0, -48.6, 13.6, 21.6, "roof_clay")
trim(3.2, 0.9, 3.2, -48.6, 14.45, 21.6, "roof_clay")
trim(1.4, 0.9, 1.4, -48.6, 15.35, 21.6, "roof_clay")
trim(0.12, 1.4, 0.12, -48.6, 16.5, 21.6, "gold")
# Nave: pews either side of the aisle, which runs west to the altar.
for x in (-33.5, -36.0, -38.5, -41.0):
    put("pew", x, -0.6)
    put("pew", x, 6.4)
trim(17.0, 0.02, 2.0, -37.5, 0.04, 2.9, "velvet")
put("altar", -48.5, 6.6)
put("candles", -50.6, 10.6)
put("candles", -30.2, 9.0)
put("candles", -30.2, -5.0)
for x in (-33, -40):
    for z in (-11, 15):
        put("column", x, z)
put("statue", -50.4, 14.6)
put("tub_plant", -50.8, 1.2)
put("file_cabinet", -50.8, -12.6)
put("shelving", -46, -13.2)
put("side_desk", -48.0, -8.6)
put("sideboard_nx", -42.7, -10)
for x, z, reach, energy in ((-34, 3, 9.0, 1.9), (-44, 4, 10.0, 2.1), (-45, 13, 7.0, 1.4), (-35, -9, 8.0, 1.4), (-35, 13, 8.0, 1.3)):
    lamp(x, 3.8, z, "warm", reach, energy)
for x in (-35.0, -43.5):
    put("chandelier", x, 2.9)
# The glass seen from inside, on the long walls.
for z, inward in ((-13.72, 1), (17.72, -1)):
    for x in (-32.5, -37.5, -46.5):
        if z > 0 and x < -45:
            continue
        trim(1.2, 2.9, 0.08, x, 3.1, z, "stucco_trim")
        for i, colour in enumerate(("velvet", "amber", "awning_teal", "amber", "velvet")):
            trim(0.86, 0.48, 0.05, x, 1.95 + i * 0.52, z + inward * 0.05, colour, glow=True)
        trim(0.06, 2.6, 0.04, x, 3.0, z + inward * 0.09, "iron")
# Behind the altar: a gilded screen with its saints.
trim(0.12, 4.2, 5.4, -51.68, 2.4, 6.6, "walnut")
for dz in (-1.8, 0.0, 1.8):
    trim(0.1, 2.6, 1.35, -51.6, 2.6, 6.6 + dz, "gold")
    trim(0.08, 2.2, 1.0, -51.54, 2.55, 6.6 + dz, "velvet")
    disc(-51.48, 3.2, 6.6 + dz, 0.22, 0.04, "ivory")
    trim(0.06, 1.3, 0.55, -51.49, 2.25, 6.6 + dz, "linen")
lamp(-48, 2.7, -9, "warm", 5.5, 1.1)
sign("SAN AURELIO", -27.5, 3.05, 2, 44, turned_round(1.5708))

# ---------------------------------------------------------------- the tavern
wall(30, -4, 52, -4, "ochre", doors=[(33, 1.4)], height=4.0)
wall(30, 18, 52, 18, "ochre", height=4.0)
wall(30, -4, 30, 18, "ochre", doors=[(8, 2.0)], height=4.0)
wall(52, -4, 52, 18, "ochre", height=4.0)
wall(43, -4, 43, 18, "ochre", doors=[(1, 1.4)], height=4.0)
for z in (-1.5, 3.4, 12.6, 16):
    trim(0.3, 2.2, 0.12, 29.72, 1.8, z - 0.75, "shutter_green")
    trim(0.3, 2.2, 0.12, 29.72, 1.8, z + 0.75, "shutter_green")
    trim(0.06, 1.7, 1.3, 29.8, 1.8, z, "warm", glow=True)
for i in range(12):
    trim(1.3, 0.06, 0.55, 29.3, 3.05, 4.9 + i * 0.57, "awning_red" if i % 2 == 0 else "awning_cream")
sign("TAVERNA DEL GALLO", 29.72, 3.6, 8, 48, turned_round(-1.5708))
put("drinks_bar", 40.6, 11)
for z in (9.2, 11, 12.8):
    put("bar_stool", 39.2, z)
for x, z in ((33.6, 2), (37, -0.8), (33.6, 14.6), (37.4, 16), (35.6, 4.6)):
    put("dining_table", x, z)
put("barrel_trio", 41.6, -2.6)
put("barrel_trio", 41.6, 16.8)
put("painting", 36, 17.76, 2.0)
put("kitchen_counter", 51.3, 4)
put("kitchen_island", 47, 9)
put("shelving", 51.2, 14)
put("crate_stack", 45, 16.6)
for x, z, energy in ((35, 3, 1.4), (37, 13, 1.3), (47.5, 4, 1.1), (47.5, 13, 0.9)):
    lamp(x, 3.0, z, "warm", 7.0, energy)
wall_lamp(30, -1.5, -1, 0)
wall_lamp(30, 16, -1, 0)
lamp(27.4, 2.9, 8, "amber", 8.0, 1.3)

# ---------------------------------------------------------------- the west garden (the bishop's) and east stables
for x in (-50, -43, -36):
    for z in (-47, -39, -28):
        put("olive_tree", x + rng.uniform(-1.4, 1.4), z + rng.uniform(-1.2, 1.2))
put("well", -40, -33.5)
put("bench", -53, -22)
put("statue", -46, -22.4)
for x in (-54, -48):
    put("cypress", x, -50.4)
lamp(-40, 3.0, -33, "moon", 8.0, 1.0)
lamp(-33, 3.0, -46, "moon", 8.0, 0.9)
wall(28, -20, 56, -20, "town_wall", doors=[(33, 2.0)], height=3.4, thickness=0.45)
wall(-56, -20, -28, -20, "town_wall", doors=[(-33, 2.0)], height=3.4, thickness=0.45)
# Stables: a lean-to with stalls, the carts and the generator.
for x in (36, 42, 48, 54):
    box(0.18, 2.6, 0.18, x, 1.3, -34, "trunk")
    box(0.14, 1.3, 4.6, x, 0.65, -36.4, "planks")
trim(19.0, 0.14, 5.4, 45.5, 2.72, -36.4, "roof_clay")
for x in (39, 45, 51):
    trim(3.0, 0.4, 2.4, x, 0.2, -37.2, "awning_gold")
put("generator", 52, -26)
put("push_cart", 40, -26)
put("barrel_trio", 34, -50)
put("pallet", 46, -45)
put("crate_stack", 47.4, -45)
put("box_pile", 38, -44)
put("sedan_c", 50, -46)
for x, z in ((34, -24), (44, -30), (38, -49)):
    put("lamp_post", x, z)

# ---------------------------------------------------------------- the palazzo
PAL = "rose"
# Inner walls of the palazzo, up to just past its ceilings.
INDOOR = 4.05
wall(-28, -22, -12, -22, PAL, height=5.0, thickness=0.45)
wall(12, -22, 28, -22, PAL, height=5.0, thickness=0.45)
wall(-12, -22, 12, -22, PAL, doors=[(0, 3.0)], height=5.0, thickness=0.45)
wall(-28, -52, -28, -22, PAL, doors=[(-44, 1.4)], height=5.0, thickness=0.45)
wall(28, -52, 28, -22, PAL, doors=[(-28, 1.4)], height=5.0, thickness=0.45)
wall(-28, -52, 28, -52, PAL, doors=[(-6, 1.6), (18, 1.4)], height=5.0, thickness=0.45)
# The square-side front: string course, shuttered windows, the family arms.
trim(56.6, 0.3, 0.3, 0, 5.1, -21.8, "stucco_trim")
trim(56.6, 0.5, 0.18, 0, 0.25, -21.72, "stone")
trim(56.8, 0.3, 0.8, 0, 5.4, -22, "roof_clay")
for x in (-25, -20, -15, -8, 8, 15, 20, 25):
    front("pz", -21.77, x - 1.5, x + 1.5, 5.0, "shutter_green")
for x in (-2.1, 2.1):
    box(0.55, 4.4, 0.55, x, 2.2, -21.6, "stucco_trim")
    lantern(x, 3.3, -21.1)
    lamp(x * 1.5, 3.2, -20.4, "warm", 7.0, 1.4)
trim(5.4, 0.45, 0.7, 0, 4.55, -21.6, "stucco_trim")
trim(1.1, 0.9, 0.12, 0, 4.2, -21.45, "gold")
trim(0.6, 0.5, 0.13, 0, 4.22, -21.42, "velvet")
sign("PALAZZO RUVO", 0, 5.55, -21.55, 66)
# Inner walls.
wall(-12, -52, -12, -22, "stucco", doors=[(-44, 1.6), (-28, 1.4)], height=INDOOR)
wall(12, -52, 12, -22, "stucco", doors=[(-44, 1.4), (-30, 1.4)], height=INDOOR)
wall(-12, -36, 12, -36, "stucco", doors=[(-4, 2.0), (6, 1.4)], height=INDOOR)
wall(-28, -34, -12, -34, "stucco", doors=[(-20, 1.4)], height=INDOOR)
wall(12, -38, 28, -38, "papered", doors=[(16, 1.3)], height=INDOOR)
# Courtyard: the well, lemon tubs and lamps.
put("well", 0, -29)
for x, z in ((-10.6, -23.6), (10.6, -23.6), (-10.6, -34.6), (10.6, -34.6)):
    put("tub_plant", x, z)
put("bench", -7, -35.2)
put("statue", 9.8, -31)
for x, z in ((-7, -25), (7, -25), (0, -33.4)):
    put("terrace_lamp", x, z)
# Guard room, west front.
put("dining_table", -20, -27)
put("wall_screens", -26.6, -33.6, 1.6)
put("side_desk", -26.4, -33.0)
put("server_case", -23.6, -33.2)
put("shelving", -27.2, -25)
put("crate_stack", -14, -23.6)
put("lounge_sofa", -25, -23.6)
# Kitchen, west back.
put("kitchen_island", -20, -44)
put("kitchen_counter", -27.2, -49)
put("kitchen_counter", -27.2, -38)
put("shelving", -13.2, -50)
put("dining_table", -19, -37.4)
put("barrel_trio", -25.6, -35.2)
put("crate_stack", -14, -36)
# Salon, north range.
put("lounge_sofa", -7, -49)
put("coffee_table", -5.2, -49)
put("armchair_nx", -3.4, -49)
put("dining_table", 3, -42)
put("dining_table", 5.6, -42)
put("stage_piano", 8.6, -49.4)
put("sideboard_px", -11.4, -39)
put("sideboard_nx", 11.4, -39)
put("urn", -11.2, -51)
put("urn", 11.2, -37)
put("chandelier", 0, -44)
put("painting", -4, -36.2, 1.9)
put("painting", 3, -51.76, 2.0)
# Archive, east front.
put("bookcase", 25.6, -23)
put("bookcase", 14, -36.6)
put("office_desk", 21, -26)
put("globe", 26.4, -36.4)
put("armchair_px", 14.6, -24)
put("file_cabinet", 27.2, -23)
# The notary's study, east back, with the safe.
put("vault_safe", 18.5, -50.6)
put("office_desk", 21, -44)
put("bookcase", 27.3, -50)
put("bookcase", 27.3, -40.4)
put("file_cabinet", 13.0, -39)
put("file_cabinet", 13.0, -50.8)
put("armchair_nz", 20, -41.4)
put("armchair_nz", 22.4, -41.4)
put("globe", 25.6, -49)
for x, z, w, d, field in ((0, -44, 8.0, 5.0, "velvet"), (21, -44, 6.4, 5.4, "wine"), (20, -29, 5.0, 4.0, "night")):
    trim(w, 0.012, d, x, 0.008, z, "gold")
    trim(w - 0.3, 0.014, d - 0.3, x, 0.01, z, field)
for x, z, reach, energy in ((0, -44, 9.0, 1.5), (-6, -49, 5.0, 0.8), (-20, -28, 7.0, 1.3), (-20, -43, 7.5, 1.2),
        (20, -29, 7.5, 1.0), (21, -44, 7.0, 1.3)):
    lamp(x, 3.0, z, "warm", reach, energy)
lamp(18.5, 2.4, -49.2, "cool", 4.0, 1.0)
# The far ends of the long rooms, and the nave under its chandeliers.
for x, z, reach, energy in ((-20, -49, 6.0, 0.9), (0, -49.5, 6.0, 1.0), (7, -48, 6.0, 1.0), (-8, -39.5, 5.0, 0.7), (-25.5, -49, 6.0, 0.9), (-15, -48, 5.0, 0.7)):
    lamp(x, 3.0, z, "warm", reach, energy)
for x in (-35.0, -43.5):
    lamp(x, 3.0, 2.9, "amber", 9.0, 1.1)
for x, z in ((14.5, -49.0), (25.0, -41.0), (25.0, -49.5)):
    lamp(x, 2.6, z, "warm", 5.5, 1.1)
for z in (2.4, 10.6):
    lamp(-49.6, 2.4, z, "warm", 6.0, 1.6)
box(0.08, 0.3, 0.08, 20.2, 1.2, -44.4, "brass", art=True)
box(0.36, 0.14, 0.22, 20.2, 1.4, -44.4, "green", art=True, glow=True)

def panelled(along, at, start, end, out, gaps=()):
    """Wainscot and a picture rail on one face of a wall: along "x" or "z"."""
    edges, cursor = [], start
    for gap, width in sorted(gaps):
        edges.append((cursor, gap - width / 2 - 0.12))
        cursor = gap + width / 2 + 0.12
    edges.append((cursor, end))
    for p, q in edges:
        if q - p < 0.4:
            continue
        count = max(1, math.ceil((q - p) / 5.5))
        for i in range(count):
            u, v = p + (q - p) * i / count, p + (q - p) * (i + 1) / count
            mid, run = round((u + v) / 2, 3), round(v - u, 3)
            for y, tall, deep, colour in ((0.55, 1.1, 0.05, "mahogany"), (1.13, 0.07, 0.09, "brass"), (2.95, 0.09, 0.08, "gold")):
                if along == "x":
                    trim(run, tall, deep, mid, y, at + out * deep / 2, colour)
                else:
                    trim(deep, tall, run, at + out * deep / 2, y, mid, colour)
        for i in range(max(1, int((q - p) / 1.5))):
            step = (q - p) / max(1, int((q - p) / 1.5))
            u = round(p + step * (i + 0.5), 3)
            if along == "x":
                trim(step - 0.4, 0.62, 0.02, u, 0.56, at + out * 0.062, "walnut")
            else:
                trim(0.02, 0.62, step - 0.4, at + out * 0.062, 0.56, u, "walnut")


def picture(along, at, u, out, y=2.05, w=1.1, h=0.8, scene="slate_blue"):
    off = at + out * 0.06
    for dw, dh, deep, colour, proud in ((w, h, 0.05, "gold", 0.0), (w - 0.14, h - 0.14, 0.02, scene, 0.035),
            (w - 0.18, h * 0.3, 0.015, "sage", 0.052)):
        yy = y - h * 0.22 if colour == "sage" else y
        if along == "x":
            trim(dw, dh, deep, u, yy, off + out * proud, colour)
        else:
            trim(deep, dh, dw, off + out * proud, yy, u, colour)


# The notary's study.
panelled("x", -51.77, 12.2, 27.7, 1, [(18, 1.4)])
panelled("x", -38.18, 12.2, 27.7, -1, [(16, 1.3)])
panelled("z", 27.77, -51.7, -38.2, -1, [(-50, 2.4), (-46, 1.8), (-40.4, 2.4)])
panelled("z", 12.18, -51.7, -38.2, 1, [(-50.8, 0.8), (-44, 1.4), (-39, 0.8)])
for u, scene in ((14.6, "slate_blue"), (22.5, "awning_teal"), (25.4, "ochre")):
    picture("x", -51.77, u, 1, scene=scene)
for u in (19.5, 24.0):
    picture("x", -38.18, u, -1, scene="ochre")
picture("z", 12.18, -47.6, 1, w=1.8, h=1.2, scene="slate_blue")
# The salon.
panelled("x", -51.77, -11.8, 11.8, 1, [(-6, 1.6)])
panelled("x", -36.18, -11.8, 11.8, -1, [(-4, 2.0), (6, 1.4)])
panelled("z", -11.82, -51.7, -36.2, 1, [(-44, 1.6)])
panelled("z", 11.82, -51.7, -36.2, -1, [(-44, 1.4)])
for u, scene in ((-9.4, "ochre"), (-1.5, "slate_blue"), (6.0, "awning_teal")):
    picture("x", -51.77, u, 1, w=1.5, h=1.0, scene=scene)
# The archive.
panelled("x", -37.82, 12.2, 27.7, 1, [(16, 1.3), (14, 2.4)])
panelled("x", -22.23, 12.2, 27.7, -1)
panelled("z", 12.18, -37.7, -22.3, 1, [(-30, 1.4)])
for u in (15.0, 18.5, 24.0):
    picture("x", -22.23, u, -1, scene=("ochre", "slate_blue", "sage")[int(u) % 3])

# ------------------------------------------------------- ceilings and linings
# [x0, z0, x1, z1, height, colour]: built by scripts/old_town.gd as sheets seen
# only from below, so a camera that rises above one still sees the room.
CEILINGS = []


def ceiling(x0, z0, x1, z1, height, beams="x", every=2.6, deep=0.18, colour="ceiling"):
    """A ceiling with its beams running along "x" or "z"."""
    CEILINGS.append([x0, z0, x1, z1, height, colour])
    across = (z1 - z0) if beams == "x" else (x1 - x0)
    count = max(1, int(across / every))
    for k in range(count):
        at = (z0 if beams == "x" else x0) + across * (k + 0.5) / count
        start, end = (x0, x1) if beams == "x" else (z0, z1)
        pieces = max(1, math.ceil((end - start) / 5.5))
        for i in range(pieces):
            u, v = start + (end - start) * i / pieces, start + (end - start) * (i + 1) / pieces
            mid, run = round((u + v) / 2, 3), round(v - u, 3)
            if beams == "x":
                trim(run, deep, deep, mid, height - deep / 2, round(at, 3), "walnut")
            else:
                trim(deep, deep, run, round(at, 3), height - deep / 2, mid, "walnut")


def lining(along, at, start, end, out, colour, top, gaps=(), cornice="stucco_trim"):
    """Paper or tile on one face of a wall, round its doorways, and a cornice."""
    def sheet(u, v, low, high, proud, thick, paint):
        count = max(1, math.ceil((v - u) / 5.5))
        for i in range(count):
            a_, b_ = u + (v - u) * i / count, u + (v - u) * (i + 1) / count
            mid, run = round((a_ + b_) / 2, 3), round(b_ - a_, 3)
            y, tall = round((low + high) / 2, 3), round(high - low, 3)
            if along == "x":
                trim(run, tall, thick, mid, y, at + out * proud, paint)
            else:
                trim(thick, tall, run, at + out * proud, y, mid, paint)

    cursor = start
    for gap, width in sorted(gaps):
        if gap - width / 2 > cursor + 0.05:
            sheet(cursor, gap - width / 2, 0.02, top, 0.012, 0.016, colour)
        if top > 3.05:
            sheet(gap - width / 2, gap + width / 2, 3.02, top, 0.012, 0.016, colour)
        cursor = gap + width / 2
    if end > cursor + 0.05:
        sheet(cursor, end, 0.02, top, 0.012, 0.016, colour)
    if cornice:
        sheet(start, end, top - 0.18, top - 0.04, 0.07, 0.12, cornice)


# The palazzo, room by room: north, south, west and east faces.
HIGH = 4.0
for (x0, z0, x1, z1), colour, doors in (
        ((-27.77, -51.77, -12.18, -34.18), "kitchen_tile", ([], [(-20, 1.4)], [(-44, 1.4)], [(-44, 1.6)])),
        ((-27.77, -33.82, -12.18, -22.23), "chalk", ([(-20, 1.4)], [], [], [(-28, 1.4)])),
        ((-11.82, -51.77, 11.82, -36.18), "damask", ([(-6, 1.6)], [(-4, 2.0), (6, 1.4)], [(-44, 1.6)], [(-44, 1.4)])),
        ((12.18, -51.77, 27.77, -38.18), "damask_green", ([(18, 1.4)], [(16, 1.3)], [(-44, 1.4)], [(-46, 1.8)])),
        ((12.18, -37.82, 27.77, -22.23), "papered", ([(16, 1.3)], [], [(-30, 1.4)], [(-28, 1.4)]))):
    lining("x", z0, x0, x1, 1, colour, HIGH, doors[0])
    lining("x", z1, x0, x1, -1, colour, HIGH, doors[1])
    lining("z", x0, z0, z1, 1, colour, HIGH, doors[2])
    lining("z", x1, z0, z1, -1, colour, HIGH, doors[3])
    ceiling(x0, z0, x1, z1, HIGH)
# The tavern: low beams, smoky limewash over a dark wooden dado.
for (x0, x1), west, east in (((30.18, 42.82), [(8, 2.0)], [(1, 1.4)]), ((43.18, 51.82), [(1, 1.4)], [])):
    for along, at, start, end, out, doors in (("x", -3.82, x0, x1, 1, [(33, 1.4)] if x0 < 33 else []),
            ("x", 17.82, x0, x1, -1, []), ("z", x0, -3.82, 17.82, 1, west), ("z", x1, -3.82, 17.82, -1, east)):
        lining(along, at, start, end, out, "chalk", 3.9, doors, cornice="walnut")
        cursor = start
        for gap, width in doors + [(end + 0.5, 1.0)]:
            if gap - width / 2 > cursor + 0.05:
                lining(along, at + out * 0.014, cursor, gap - width / 2, out, "walnut", 1.15, cornice=None)
            cursor = gap + width / 2
ceiling(30.18, -3.82, 51.82, 17.82, 3.95, beams="x", every=2.2)
# The church: great trusses across the nave, a cornice and flat pilasters.
ceiling(-51.75, -13.75, -28.25, 17.75, 6.15, beams="z", every=4.0, deep=0.34, colour="chalk")
for z, inward in ((-13.75, 1), (17.75, -1)):
    lining("x", z, -51.75, -28.25, inward, "chalk", 6.1)
    for x in (-30.0, -35.0, -40.0, -45.0, -50.0):
        trim(0.55, 5.9, 0.16, x, 2.95, z + inward * 0.1, "stucco_trim")
        trim(0.8, 0.22, 0.24, x, 5.72, z + inward * 0.13, "gold")
    lining("x", z, -51.75, -28.25, inward, "walnut", 1.15, cornice=None)
lining("z", -51.75, -13.75, 17.75, 1, "chalk", 6.1)
lining("z", -28.25, -13.75, 17.75, -1, "chalk", 6.1, [(2, 2.6)])

# ---------------------------------------------------------------- the back lane and the way out
for x in (-44, -22, 2, 24):
    put("lamp_post", x, -60.4)
put("sedan_d", 47.5, -57)
put("dumpster", -30, -60.6)
put("dumpster", -27, -60.6)
put("crate_stack", -12, -53.4)
put("box_pile", 9, -60.8)
put("barrel_trio", 30, -53.2)
put("pallet", -50, -59)
lamp(43, 3.0, -55, "warm", 8.0, 1.8)
wall_lamp(50.0, -61.65, 0, 1, 8.0, 1.5)
for x in (46.9, 48.1):
    trim(0.22, 0.14, 0.06, x, 0.72, -54.72, "headlight", glow=True)
for x in (-46, -18, 12, 36):
    bunting(x - 4, x + 4, -54.5, 3.6)

library = {"palette": palette, "tiles": tiles}
used_tiles = {entry["tile"] for entry in place if "tile" in entry} | {"saint_float"}
library["tiles"] = {name: parts for name, parts in tiles.items() if name in used_tiles}
used = {entry["color"] for entry in place if "color" in entry}
used |= {part["color"] for parts in library["tiles"].values() for part in parts if "color" in part}
used |= {sheet[5] for sheet in CEILINGS}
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


# ------------------------------------------------------------ the procession
# Round the square and back to where the saint waits, facing south.
ROUTE = [(-5.5, -13.0), (-5.5, -8.0), (-8.0, -4.0), (-8.0, 12.5), (-6.0, 14.5), (6.0, 14.5), (8.0, 11.5),
         (8.0, -4.0), (4.0, -8.0), (0.0, -9.5), (-1.0, -15.5), (-5.5, -17.0)]
# name, how far behind the saint, how far to his side, whether they carry him
MARCHERS = [("Canon", -3.6, 0.0, False),
            ("BearerA", -1.9, -0.8, True), ("BearerB", -1.9, 0.8, True), ("BearerC", 1.9, -0.8, True), ("BearerD", 1.9, 0.8, True),
            ("FaithfulA", 3.3, -0.6, False), ("FaithfulB", 3.3, 0.6, False), ("FaithfulC", 4.5, -0.6, False), ("FaithfulD", 4.5, 0.6, False)]


def along(distance):
    """The point and heading a distance round the route (as procession.gd does)."""
    legs = list(zip(ROUTE, ROUTE[1:] + ROUTE[:1]))
    total = sum(math.dist(a, b) for a, b in legs)

    def at(d):
        d %= total
        for a, b in legs:
            length = math.dist(a, b)
            if d <= length:
                return (a[0] + (b[0] - a[0]) * d / length, a[1] + (b[1] - a[1]) * d / length)
            d -= length
        return ROUTE[0]

    one, two = at(distance - 0.3), at(distance + 0.3)
    size = math.dist(one, two) or 1.0
    return at(distance), ((two[0] - one[0]) / size, (two[1] - one[1]) / size)


def marchers():
    found = []
    for name, back, side, bearer in MARCHERS:
        (x, z), (dx, dz) = along(-back)
        x, z = round(x + dz * side, 2), round(z - dx * side, 2)
        yaw = round(math.degrees(math.atan2(-dx, -dz)))
        if name == "Canon":
            found.append(person(name, x, z, yaw, [0.30, 0.05, 0.10], "handler", "Walk with him or make way."))
        elif bearer:
            found.append(person(name, x, z, yaw, [0.68, 0.66, 0.60], "clerk", "He gets heavier every year."))
        else:
            found.append(person(name, x, z, yaw, [0.07, 0.07, 0.09], "guest", "Candles are by the fountain."))
    return found


# ------------------------------------------------------------------ crowd
def circle(prefix, x, z, count, radius, look="guest", lines=()):
    """A knot of people facing each other: somewhere to lose yourself."""
    colours = ([0.34, 0.10, 0.12], [0.10, 0.20, 0.30], [0.40, 0.30, 0.14], [0.16, 0.26, 0.18], [0.30, 0.28, 0.34])
    found = []
    for i in range(count):
        angle = math.tau * i / count + 0.4
        px, pz = round(x + radius * math.sin(angle), 2), round(z + radius * math.cos(angle), 2)
        yaw = round(math.degrees(math.atan2(px - x, pz - z)))
        found.append(person("%s%d" % (prefix, i + 1), px, pz, yaw, colours[(i + len(prefix)) % len(colours)],
                            "clerk" if i % 3 == 1 else look, lines[i % len(lines)] if lines else "Happy feast."))
    return found


DANCERS = ["Dancer%d" % (i + 1) for i in range(4)]


def crowd():
    return (circle("Dancer", 3.6, -13.4, 4, 1.2, lines=("Dance with us!",))
            + circle("Gossip", -1.0, 9.4, 4, 1.1, lines=("The notary bought a new safe.", "Ruvo never comes out.", "They say midnight is unlucky."))
            + circle("Toast", -15.0, 7.5, 4, 1.1, lines=("To the saint!", "And to the harvest.", "Another jug!"))
            + circle("Arrival", 3.5, 22.5, 4, 1.1, lines=("We came up from the coast.", "Is that the band?")))


map_data = {
    "ceilings": CEILINGS,
    "dancers": DANCERS,
    "band": [9.0, 1.2, -12.6],
    "procession": {"tile": "saint_float", "route": [list(p) for p in ROUTE], "people": [list(m) for m in MARCHERS],
                   "escort": ["GuardPorch", "GuardSquareWest"]},
    "tiles": "res://data/tiles/old_town.json",
    "rain": False,
    # Over the rooftops, seen from the street and the square.
    "fireworks": [[-16.0, 15.0, -56.0], [9.0, 17.0, -62.0], [0.0, 14.0, -50.0], [22.0, 15.0, -54.0], [-40.0, 18.0, -14.0]],
    "spawn": [0.0, 0.05, 61.0],
    "public": [[-56, 22, 56, 64], [-28, -20, 28, 22], [-52, -14, -28, 18], [28, -4, 43, 18], [-30, 18, -24, 22], [28, 18, 56, 24]],
    "private": [[-52, -14, -42, -4], [-56, 24, -46, 40], [46, 24, 56, 40]],
    "interiors": [[-52, -14, -28, 18], [30, -4, 52, 18], [-28, -52, -12, -22], [-12, -52, 12, -36], [12, -52, 28, -22]],
    "guards": [
        guard("GuardGate", [[-4.0, 48.0], [4.0, 48.0]]),
        guard("GuardRoad", [[-22.0, 59.4], [24.0, 59.4]]),
        guard("GuardStreet", [[2.5, 42.0], [2.5, 26.0], [-2.5, 26.0], [-2.5, 42.0]]),
        guard("GuardWestLane", [[-28.0, 46.0], [-28.0, 26.0]]),
        guard("GuardEastLane", [[28.0, 46.0], [28.0, 26.0]]),
        guard("GuardAlley", [[-22.0, 38.0], [22.0, 38.0]]),
        guard("GuardSquareWest", [[-18.0, 17.0], [-18.0, -9.0]]),
        guard("GuardSquareEast", [[16.0, -8.0], [16.0, 16.0]]),
        guard("GuardPorch", [[-13.0, -18.5], [13.0, -18.5]]),
        guard("GuardCourtWest", [[-8.0, -24.0], [-8.0, -33.0], [-3.5, -33.0], [-3.5, -24.0]]),
        guard("GuardCourtEast", [[5.0, -33.0], [5.0, -24.0], [8.0, -24.0], [8.0, -33.0]]),
        guard("GuardRoom", [[-15.0, -30.0], [-23.5, -30.0]]),
        guard("GuardSalon", [[-9.0, -39.0], [9.0, -39.0], [9.0, -46.0], [-9.0, -46.0]]),
        guard("GuardArchive", [[17.0, -33.0], [25.0, -33.0], [25.0, -29.5], [17.0, -29.5]]),
        guard("GuardBackWest", [[-46.0, -56.0], [-8.0, -56.0]]),
        guard("GuardBackEast", [[6.0, -55.0], [34.0, -55.0]]),
        guard("GuardStables", [[33.0, -25.0], [33.0, -42.0], [43.0, -42.0], [43.0, -25.0]]),
        guard("GuardGarden", [[-33.0, -24.0], [-33.0, -44.0]]),
        guard("GuardSteward", [[16.0, -41.0], [16.0, -47.5], [24.0, -47.5], [24.0, -46.5], [16.0, -46.5]], kind="heavy",
              keys=[{"id": "notary", "label": "Notary's study"}]),
        guard("GuardSergeant", [[-10.5, -18.5], [-10.5, -2.5]], kind="heavy",
              keys=[{"id": "guardroom", "label": "Guard room"}]),
    ],
    "civilians": [
        person("Baker", -13.0, 2.0, 0, [0.66, 0.62, 0.52], "clerk", "Still warm. For the saint, two for one."),
        person("Fruiterer", -13.0, 11.0, 0, [0.30, 0.16, 0.08], "clerk", "Oranges from my own wall."),
        person("Florist", -13.0, -7.0, 0, [0.12, 0.26, 0.18], "handler", "Lilies for the saint. Red for everyone else."),
        person("Sweetseller", 13.0, -7.0, 0, [0.34, 0.14, 0.20], "clerk", "Almond brittle. Watch your teeth."),
        person("Pianist", 6.6, -12.0, 180, [0.08, 0.08, 0.10], "handler", "Requests after the procession."),
        person("Singer", 10.0, -11.6, 180, [0.40, 0.05, 0.10], "guest", "My throat is saving itself for midnight."),
        person("Reveller", -5.0, 9.0, 90, [0.10, 0.18, 0.32], "guest", "You're not from here. Nobody minds tonight.", [(5.0, 9.0), (6.0, -4.0), (-6.0, -4.0)]),
        person("Widow", -5.5, -10.0, 180, [0.04, 0.04, 0.05], "guest", "Forty years I have lit him a candle.", [(-3.0, 0.0), (-19.0, 2.0)]),
        person("Student", 3.0, 16.0, 0, [0.24, 0.30, 0.12], "guest", "The Ruvos own the piano too, you know.", [(3.0, 34.0), (-3.0, 34.0), (-3.0, 16.0)]),
        person("Stroller", -2.0, 45.0, 0, [0.30, 0.24, 0.16], "guest", "Hurry, you'll miss the fireworks.", [(-2.0, 24.0), (1.5, 14.0), (4.0, 22.0), (3.0, 45.0)]),
        person("Grandfather", 8.0, 2.0, -90, [0.20, 0.20, 0.22], "handler", "In my day the saint walked further.", [(8.0, 14.4), (-8.0, 14.4), (-8.0, -2.0), (8.0, -2.0)]),
        person("Courting", 18.0, -3.5, 180, [0.45, 0.20, 0.10], "guest", "Have you seen a girl in yellow?", [(16.5, -10.0), (21.0, -13.0), (16.5, 7.0)]),
        person("Waiter", 21.0, 4.4, 90, [0.70, 0.68, 0.62], "clerk", "Every table is taken. Every one.", [(27.5, 7.8), (24.0, 3.5), (17.5, 6.5)]),
        person("Barman", 41.9, 11.0, -90, [0.16, 0.10, 0.07], "clerk", "Wine's local. Don't ask which field."),
        person("Drinker", 33.6, 0.6, 0, [0.22, 0.20, 0.12], "guest", "The notary drinks here. Never pays."),
        person("Cardplayer", 33.6, 13.0, 180, [0.14, 0.14, 0.24], "handler", "Sit or go. You're in my light."),
        person("Priest", -46.0, 2.6, 90, [0.05, 0.04, 0.05], "handler", "Come at midnight. He likes a full street.", [(-31.0, 2.9), (-44.0, 3.0)]),
        person("Penitent", -35.0, -2.4, -90, [0.20, 0.14, 0.12], "guest", "Shh. I am asking for something."),
        person("Washerwoman", -37.0, 30.8, 0, [0.28, 0.22, 0.30], "clerk", "Feast or no feast, sheets are sheets."),
        person("Gatekeeper", -3.6, 55.5, 0, [0.24, 0.18, 0.08], "clerk", "No cars past the gate till morning."),
        person("Cook", -23.0, -46.0, 90, [0.66, 0.66, 0.62], "clerk", "Sixty covers and no help. Out."),
        person("Clerk", 23.0, -26.0, -90, [0.20, 0.22, 0.26], "clerk", "The notary signs at midnight. Not before."),
        person("Driver", 45.0, -55.0, -90, [0.12, 0.12, 0.14], "clerk", "Engine's cold. Say when."),
    ] + marchers() + crowd(),
    "cameras": [
        {"name": "CCTV-GATE", "at": [5.55, 3.2, 44.0], "yaw": 0.7, "phase": 0.0},
        {"name": "CCTV-PORCH", "at": [-9.0, 3.6, -21.5], "yaw": 3.1416, "phase": 2.0},
        {"name": "CCTV-COURT", "at": [11.6, 3.0, -25.0], "yaw": 1.3, "phase": 1.0},
        {"name": "CCTV-SALON", "at": [-11.6, 3.0, -50.0], "yaw": -2.1, "phase": 3.0},
        {"name": "CCTV-STABLES", "at": [28.5, 3.2, -30.0], "yaw": -1.5708, "phase": 4.0},
        {"name": "CCTV-LANE", "at": [20.0, 3.4, -52.5], "yaw": 0.0, "phase": 1.5},
    ],
    "windows": [{"at": [28.0, -46.0], "turn": 90, "outside": 1, "half": 0.22, "label": "Notary's window"}],
    "doors": [
        door(0, -22.0, 3.0, 0, "Palazzo gate", leaf=(0.16, 0.09, 0.05)),
        door(28.0, -28.0, 1.4, 90, "Servant door"),
        door(-28.0, -44.0, 1.4, 90, "Kitchen door"),
        door(-6.0, -52.0, 1.6, 0, "Garden door"),
        door(18.0, -52.0, 1.4, 0, "Study back door", key="notary"),
        door(16.0, -38.0, 1.3, 0, "Notary's study", key="notary"),
        door(-20.0, -34.0, 1.4, 0, "Guard room", key="guardroom"),
        door(-12.0, -28.0, 1.4, 90, "Courtyard west door"),
        door(12.0, -30.0, 1.4, 90, "Archive"),
        door(-4.0, -36.0, 2.0, 0, "Salon"),
        door(-28.0, 2.0, 2.6, 90, "Church doors", leaf=(0.14, 0.08, 0.04)),
        door(-33.0, 18.0, 1.6, 0, "Church side door"),
        door(-45.0, -4.0, 1.4, 0, "Sacristy"),
        door(30.0, 8.0, 2.0, 90, "Tavern"),
        door(43.0, 1.0, 1.4, 90, "Tavern kitchen"),
        door(33.0, -4.0, 1.4, 0, "Tavern back door"),
        door(-33.0, -20.0, 2.0, 0, "Bishop's garden gate", leaf=(0.1, 0.11, 0.12), trim_=(0.46, 0.45, 0.4)),
        door(33.0, -20.0, 2.0, 0, "Stable gate", leaf=(0.1, 0.11, 0.12), trim_=(0.46, 0.45, 0.4)),
    ],
    "supplies": [[-50.6, 0.05, -5.6], [50.6, 0.05, -2.4], [-24.0, 0.05, -23.6], [52.6, 0.05, -41.0], [-44.8, 0.05, 31.0]],
    "stashes": [[-44.0, 0.05, -12.9], [49.0, 0.05, 16.6], [-16.0, 0.05, -50.8], [53.0, 0.05, -50.6], [-48.0, 0.05, -60.6], [45.0, 0.05, 34.2]],
    "alarm_panels": [
        {"at": [-5.88, 1.55, 47.0], "face": [1, 0]},
        {"at": [-11.76, 1.55, -33.0], "face": [1, 0]},
        {"at": [-6.0, 1.55, -36.24], "face": [0, -1]},
        {"at": [11.76, 1.55, -48.0], "face": [-1, 0]},
        {"at": [27.72, 1.55, -33.0], "face": [-1, 0]},
    ],
    "side_objectives": [
        job("Photograph the donation book", "Photograph the donations", [-48.0, 1.1, -8.6], 2.6),
        job("Bug the mayor's table", "Plant the bug", [23.0, 0.9, -1.5], 3.0),
        job("Copy the notary's diary", "Copy the diary", [21.0, 1.2, -26.0], 3.4),
        job("Doctor the guards' wine", "Lace the jug", [-20.0, 1.1, -27.0], 2.4),
        job("Wipe the camera recordings", "Wipe the recorder", [-23.6, 1.1, -33.0], 3.0, effect="wipe_footage"),
        job("Cut the feast lights", "Pull the fuses", [26.14, 1.35, 30.0], 2.0, effect="blackout", face=[1, 0]),
        job("Kill the alarm system", "Hack the alarm system", [27.74, 1.25, -25.0], 3.0, effect="alarm_off", face=[-1, 0]),
    ],
}

# ---------------------------------------------------------------- audit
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
            for part in library["tiles"][entry["tile"]]:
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
    for bad in walkable_line(map_data["procession"]["route"], 1.1):
        problems.append("the procession is blocked near %s" % (bad,))
    return problems


if __name__ == "__main__":
    for line in audit():
        print("AUDIT:", line)
    with open("data/tiles/old_town.json", "w") as out:
        json.dump(library, out, indent=1)
        out.write("\n")
    with open("data/maps/old_town.json", "w") as out:
        body = json.dumps(map_data, indent=1)[:-2]
        out.write(body + ',\n "place": [\n')
        out.write(",\n".join("  " + json.dumps(entry) for entry in place))
        out.write("\n ]\n}\n")
    print("%d entries, %d tiles, %d colours" % (len(place), len(library["tiles"]), len(library["palette"])))
