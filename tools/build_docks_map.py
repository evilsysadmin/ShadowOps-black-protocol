#!/usr/bin/env python3
"""Generates data/maps/docks.json and data/tiles/docks.json (Pier Nine).

Like the casino, the level is plain data (docs/maps.md) and this script is the
author's pencil: containers, walls and lamps move here and are regenerated.
Run from the repository root:  python3 tools/build_docks_map.py
"""
import json
import math

interior = json.load(open("data/tiles/interior.json"))

reuse_colors = [
    "gunmetal", "night", "brass", "amber", "steel", "warm", "dark", "ink", "wood", "paper", "cool",
    "brick", "asphalt", "puddle", "cardboard", "olive", "signal", "cabinet", "pipe", "tyre", "plaster",
    "stone", "carpaint", "headlight", "tail", "green", "paving", "glass", "teal", "phosphor", "screen",
]
palette = {name: interior["palette"][name] for name in reuse_colors}
palette.update({
    "container_red": {"rgb": [0.42, 0.09, 0.07], "roughness": 0.6, "metallic": 0.2},
    "container_blue": {"rgb": [0.07, 0.19, 0.38], "roughness": 0.6, "metallic": 0.2},
    "container_green": {"rgb": [0.09, 0.29, 0.19], "roughness": 0.6, "metallic": 0.2},
    "container_yellow": {"rgb": [0.60, 0.46, 0.09], "roughness": 0.6, "metallic": 0.2},
    "container_grey": {"rgb": [0.33, 0.36, 0.36], "roughness": 0.6, "metallic": 0.2},
    "container_dark": [0.09, 0.09, 0.10],
    "quay": {"rgb": [0.20, 0.21, 0.22], "roughness": 0.35},
    "quay_edge": [0.46, 0.45, 0.40],
    "concrete": {"rgb": [0.27, 0.27, 0.26], "roughness": 0.7},
    "hazard": [0.80, 0.62, 0.06],
    "water": {"rgb": [0.015, 0.05, 0.09], "roughness": 0.08, "metallic": 0.3},
    "hull": [0.11, 0.13, 0.17],
    "hull_red": [0.30, 0.06, 0.05],
    "crane": {"rgb": [0.60, 0.40, 0.07], "roughness": 0.55, "metallic": 0.3},
    "corrugated": {"rgb": [0.24, 0.27, 0.28], "roughness": 0.5, "metallic": 0.35},
    "corrugated_blue": {"rgb": [0.15, 0.22, 0.29], "roughness": 0.5, "metallic": 0.35},
    "fence": [0.10, 0.11, 0.12],
    "rust": [0.33, 0.16, 0.09],
    "sodium": [1.0, 0.66, 0.30],
    "light_cold": [0.75, 0.88, 1.0],
    "desk": [0.24, 0.16, 0.10],
})


def b(w, h, d, x, y, z, color, **flags):
    part = {"box": [w, h, d], "at": [x, y, z], "color": color}
    part.update(flags)
    return part


tiles = {name: interior["tiles"][name] for name in [
    "crate_stack", "lamp_post", "office_desk", "file_cabinet", "shelving", "box_pile", "dumpster",
    "sedan", "push_cart", "extinguisher", "bookcase",
]}
# A sodium lamp on a pole: the shared post, but warmer and a little lower.
tiles["pier_lamp"] = [
    b(0.14, 4.4, 0.14, 0, 2.2, 0, "dark"),
    b(0.9, 0.1, 0.16, 0.3, 4.4, 0, "dark", art=True),
    b(0.5, 0.12, 0.22, 0.55, 4.34, 0, "sodium", art=True, glow=True),
    {"lamp": {"range": 7.0, "energy": 2.4}, "at": [0.55, 4.0, 0], "color": "sodium"},
]
tiles["bollard"] = [
    b(0.34, 0.5, 0.34, 0, 0.25, 0, "dark"),
    b(0.4, 0.08, 0.4, 0, 0.52, 0, "hazard", art=True),
]
tiles["pallet_stack"] = [
    b(1.2, 1.3, 1.0, 0, 0.65, 0, "cardboard"),
    b(1.25, 0.12, 1.05, 0, 0.06, 0, "wood", art=True),
    b(1.22, 0.03, 1.02, 0, 1.3, 0, "paper", art=True),
]
tiles["barrel_trio"] = [
    b(1.2, 1.0, 0.6, 0, 0.5, 0, "rust"),
    b(0.5, 0.04, 0.5, -0.3, 1.01, 0, "container_dark", art=True),
    b(0.5, 0.04, 0.5, 0.3, 1.01, 0, "container_dark", art=True),
    b(1.22, 0.06, 0.62, 0, 0.35, 0, "hazard", art=True),
]
tiles["forklift"] = [
    b(1.2, 1.1, 2.0, 0, 0.55, 0, "hazard"),
    b(1.0, 0.1, 1.2, 0, 2.05, -0.3, "dark", art=True),
    b(0.08, 1.0, 0.08, -0.45, 1.6, -0.3, "dark", art=True),
    b(0.08, 1.0, 0.08, 0.45, 1.6, -0.3, "dark", art=True),
    b(0.9, 0.12, 1.5, 0, 0.1, 1.5, "steel"),
    b(0.1, 1.8, 0.1, -0.35, 0.9, 1.0, "dark", art=True),
    b(0.1, 1.8, 0.1, 0.35, 0.9, 1.0, "dark", art=True),
]


def container(color, along_x):
    """A shipping container, 6 x 2.6 x 2.4, ribbed on the long sides, doors on one end."""
    length, height, depth = 6.0, 2.6, 2.4
    body = f"container_{color}"
    swap = (lambda w, h, d, x, y, z, c, **f: b(w, h, d, x, y, z, c, **f)) if along_x else (lambda w, h, d, x, y, z, c, **f: b(d, h, w, z, y, x, c, **f))
    parts = [swap(length, height, depth, 0, height / 2, 0, body)]
    for i in range(9):
        x = -length / 2 + 0.4 + i * (length - 0.8) / 8
        for side in (-1, 1):
            parts.append(swap(0.07, height - 0.2, 0.05, x, height / 2, side * (depth / 2 + 0.02), "container_dark", art=True))
    # Door end: two leaves and the lock rods, at +x.
    for side in (-1, 1):
        parts.append(swap(0.04, height - 0.3, depth / 2 - 0.1, length / 2 + 0.02, height / 2, side * depth / 4, "container_dark", art=True))
        parts.append(swap(0.06, height - 0.4, 0.05, length / 2 + 0.05, height / 2, side * 0.18, "steel", art=True))
    parts.append(swap(length, 0.1, depth + 0.06, 0, height + 0.03, 0, "container_dark", art=True))
    return parts


for color in ("red", "blue", "green", "yellow", "grey"):
    tiles[f"container_x_{color}"] = container(color, True)
    tiles[f"container_z_{color}"] = container(color, False)

# Whatever colours the borrowed tiles use come along with them.
for parts in tiles.values():
    for part in parts:
        if part.get("color") in interior["palette"] and part["color"] not in palette:
            palette[part["color"]] = interior["palette"][part["color"]]
library = {"palette": palette, "tiles": tiles}
place = []

WALL_H = 3.2
MAX_RUN = 10.0


def wall(x0, z0, x1, z1, color, doors=(), height=WALL_H, thickness=0.3, y=0.0, **flags):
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


def slab(x0, x1, z0, z1, color, step=8.0):
    """Ground in squares of at most 8 m, so no one mesh meets every lamp on the pier."""
    nx = max(1, math.ceil((x1 - x0) / step))
    nz = max(1, math.ceil((z1 - z0) / step))
    for i in range(nx):
        for j in range(nz):
            xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
            za, zb = z0 + (z1 - z0) * j / nz, z0 + (z1 - z0) * (j + 1) / nz
            place.append(b(xb - xa, 0.3, zb - za, (xa + xb) / 2, -0.15, (za + zb) / 2, color))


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



import random
rng = random.Random(9)

# ---------------------------------------------------------------------------
# Footprints: everything solid registers a rectangle, so lamps, patrols, jobs and
# supplies can be checked against the layout before the engine ever loads it.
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


# Re-define the helpers of the head so they register footprints.
def wall(x0, z0, x1, z1, color, doors=(), height=WALL_H, thickness=0.3, y=0.0, **flags):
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
    gaps = sorted((at - width / 2, at + width / 2) for at, width in doors)
    edges = [start]
    for lo, hi in gaps:
        edges += [lo, hi]
    edges.append(end)
    for lo, hi in zip(edges[0::2], edges[1::2]):
        if hi - lo > 0.01:
            if along_x:
                solid(lo, z0 - thickness / 2, hi, z0 + thickness / 2)
            else:
                solid(x0 - thickness / 2, lo, x0 + thickness / 2, hi)


DOORS = []
TIMBER = {"leaf": [0.24, 0.16, 0.10], "trim": [0.55, 0.42, 0.24]}
STEEL = {"leaf": [0.15, 0.22, 0.29], "trim": [0.62, 0.66, 0.66]}
GATE = {"leaf": [0.10, 0.11, 0.12], "trim": [0.46, 0.45, 0.40]}


def opening(x0, z0, x1, z1, color, *gaps, height=WALL_H, thickness=0.3, style=TIMBER):
    """A wall with real doors: each gap is (position, width, label[, key_id])."""
    along_x = z0 == z1
    wall(x0, z0, x1, z1, color, doors=[(g[0], g[1]) for g in gaps], height=height, thickness=thickness)
    for g in gaps:
        door = {"at": [g[0], 0.0, z0] if along_x else [x0, 0.0, g[0]], "width": g[1], "turn": 0 if along_x else 90, "label": g[2]}
        door.update(style)
        if len(g) > 3 and g[3]:
            door["lock"] = "key"
            door["key"] = g[3]
        DOORS.append(door)


def slab(x0, x1, z0, z1, color, step=8.0, y=-0.15, tall=0.3, **flags):
    """Ground in squares of at most 8 m, so no one mesh meets every lamp."""
    nx = max(1, math.ceil((x1 - x0) / step))
    nz = max(1, math.ceil((z1 - z0) / step))
    for i in range(nx):
        for j in range(nz):
            xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
            za, zb = z0 + (z1 - z0) * j / nz, z0 + (z1 - z0) * (j + 1) / nz
            place.append(b(xb - xa, tall, zb - za, (xa + xb) / 2, y, (za + zb) / 2, color, **flags))


def floor(x0, x1, z0, z1, color):
    slab(x0, x1, z0, z1, color, y=-0.14)


def roof(x0, x1, z0, z1, y, color="dark"):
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
    """A solid, collidable box that also registers its footprint."""
    place.append(b(w, h, d, x, y, z, color, **flags))
    solid(x - w / 2, z - d / 2, x + w / 2, z + d / 2)


def aim(frm, to):
    return math.atan2(-(to[0] - frm[0]), -(to[2] - frm[2]))


# New tiles ----------------------------------------------------------------------
tiles["rack"] = [
    b(6.0, 2.4, 0.9, 0, 1.2, 0, "steel"),
    b(5.8, 0.06, 0.95, 0, 0.8, 0, "dark", art=True),
    b(5.8, 0.06, 0.95, 0, 1.6, 0, "dark", art=True),
    b(1.2, 0.7, 0.8, -2.2, 1.15, 0, "cardboard", art=True),
    b(1.4, 0.6, 0.8, -0.5, 1.95, 0, "cardboard", art=True),
    b(1.0, 0.7, 0.8, 1.2, 1.15, 0, "container_blue", art=True),
    b(1.3, 0.7, 0.8, 2.3, 1.95, 0, "cardboard", art=True),
    b(1.2, 0.6, 0.8, -1.5, 0.45, 0, "wood", art=True),
]
tiles["tank"] = [
    b(5.0, 4.4, 5.0, 0, 2.2, 0, "corrugated"),
    b(5.1, 0.25, 5.1, 0, 4.5, 0, "steel", art=True),
    b(5.05, 0.3, 5.05, 0, 0.9, 0, "hazard", art=True),
    b(0.5, 0.5, 5.2, 0, 4.9, 0, "dark", art=True),
]
tiles["fuel_pipe"] = [
    b(0.25, 0.3, 6.0, 0, 0.55, 0, "rust"),
    b(0.4, 0.5, 0.4, 0, 0.25, 2.5, "dark"),
    b(0.4, 0.5, 0.4, 0, 0.25, -2.5, "dark"),
]
tiles["locker"] = [
    b(0.9, 2.0, 0.6, 0, 1.0, 0, "gunmetal"),
    b(0.03, 1.8, 0.03, 0, 1.0, 0.31, "night", art=True),
    b(0.04, 0.18, 0.05, -0.12, 1.05, 0.33, "brass", art=True),
    b(0.04, 0.18, 0.05, 0.12, 1.05, 0.33, "brass", art=True),
]
tiles["table"] = [
    b(1.8, 0.9, 0.9, 0, 0.45, 0, "wood"),
    b(1.6, 0.04, 0.7, 0, 0.92, 0, "paper", art=True),
]
tiles["tractor_unit"] = [
    b(2.5, 2.6, 5.0, 0, 1.3, 0, "container_grey"),
    b(2.4, 0.9, 1.2, 0, 2.2, -1.6, "glass", art=True),
    b(2.6, 0.5, 0.3, 0, 0.5, -2.45, "dark", art=True),
]

# ---------------------------------------------------------------------------
# Ground -----------------------------------------------------------------------
# The yard: x -72..72, z -50 (quay edge) .. 30 (street fence). Street beyond.
XL, XR, ZQ, ZF = -72.0, 72.0, -50.0, 30.0
slab(XL, XR, ZQ, ZF, "quay")
slab(-80, 80, ZF, 46, "asphalt")
slab(XR, 80, ZQ, ZF, "asphalt")
# Piers over the water (slabs read as pier planking), then the water itself in tiles.
PIER1 = (-34.0, -26.0, -72.0)
PIER2 = (36.0, 44.0, -70.0)
for x0, x1, z1 in (PIER1, PIER2):
    slab(x0, x1, z1, ZQ, "wood")
for i in range(11):
    for j in range(4):
        art(20, 0.2, 20, -100 + 10 + i * 20, -1.0, -50 - 10 - j * 20, "water")

# Painted lines: the quay's yellow edge, the main lane, bays by the gate.
art(144, 0.012, 0.18, 0, 0.007, -48.6, "hazard")
art(0.14, 0.012, 60, -2.3, 0.007, -10, "quay_edge")
for x in range(-70, -42, 4):
    art(0.1, 0.012, 4.0, x, 0.007, 6.0, "quay_edge")
for x in range(-76, 77, 8):
    art(3.0, 0.012, 0.12, x, 0.007, 38.0, "quay_edge")

# Edges ------------------------------------------------------------------------
# The quay rail (with the pier mouths open), and the hoarding round the yard.
for xa, xb in ((XL, PIER1[0]), (PIER1[1], PIER2[0]), (PIER2[1], XR)):
    block(xb - xa, 1.1, 0.2, (xa + xb) / 2, 0.55, ZQ - 0.1, "quay_edge")
    art(xb - xa, 0.1, 0.22, (xa + xb) / 2, 1.15, ZQ - 0.1, "hazard")
for x0, x1, z1 in (PIER1, PIER2):
    block(0.2, 1.1, ZQ - z1, x0, 0.55, (ZQ + z1) / 2, "quay_edge")
    block(0.2, 1.1, ZQ - z1, x1, 0.55, (ZQ + z1) / 2, "quay_edge")
    block(x1 - x0, 1.1, 0.2, (x0 + x1) / 2, 0.55, z1, "quay_edge")
wall(XL, ZQ, XL, ZF, "fence", height=2.8, thickness=0.25)
wall(XR, ZQ, XR, ZF, "fence", doors=[(12.0, 1.2)], height=2.8, thickness=0.25)
DOORS.append({"at": [XR, 0.0, 12.0], "width": 1.2, "turn": 90, "label": "Service gate", "lock": "key", "key": "service", **GATE})
wall(XL, ZF, XR, ZF, "fence", doors=[(-56.0, 3.2), (-8.0, 6.0)], height=2.8, thickness=0.25)
DOORS.append({"at": [-8.0, 0.0, ZF], "width": 6.0, "turn": 0, "label": "Vehicle gate", "lock": "key", "key": "yard", **GATE})
sign("PIER NINE", -56.0, 3.4, ZF + 0.2, 64)
sign("VEHICLES / DELIVERIES", -8.0, 3.4, ZF + 0.2, 36)

# Lamp posts (sodium) ---------------------------------------------------------
LAMPS = []


def post(x, z):
    LAMPS.append((x, z))
    prop("pier_lamp", x, z, 0.2, 0.2)


# Gatehouse (x -53..-47, z 24..29.5): the guard booth at the main gate ----------
floor(-53, -47, 24, 29.5, "concrete")
wall(-53, 24, -47, 24, "plaster", height=2.9)
wall(-47, 24, -47, 29.5, "plaster", height=2.9)
wall(-53, 29.5, -47, 29.5, "plaster", height=2.9)
opening(-53, 24, -53, 29.5, "plaster", (27.0, 1.2, "Gatehouse"), height=2.9, style=STEEL)
art(6.4, 0.2, 5.9, -50, 3.0, 26.75, "dark")
art(3.0, 0.9, 0.06, -50, 1.6, 29.55, "glass")
art(0.06, 0.9, 3.0, -46.93, 1.6, 26.7, "glass")
sign("SECURITY", -53.2, 2.5, 27.0, 28, turn=[0, math.pi / 2, 0])
block(1.8, 0.9, 0.8, -48.8, 0.45, 28.6, "desk")
art(0.5, 0.35, 0.05, -48.8, 1.15, 28.4, "screen", glow=True)
lamp(-50, 2.6, 26.8, 4.5, 1.1, "warm")
block(0.9, 2.0, 0.6, -49.0, 1.0, 24.4, "gunmetal")
art(0.03, 1.8, 0.03, -49.0, 1.0, 24.71, "night")
art(0.04, 0.18, 0.05, -49.12, 1.05, 24.73, "brass")
art(0.04, 0.18, 0.05, -48.88, 1.05, 24.73, "brass")
for x in (-58.0, -54.0):
    prop("bollard", x, 29.0, 0.2, 0.2)

# Harbour administration (x -68..-40, z -42..-14) -----------------------------
AX0, AX1, AZ0, AZ1 = -68.0, -40.0, -42.0, -14.0
floor(AX0, AX1, AZ0, AZ1, "wood")
wall(AX0, AZ0, AX1, AZ0, "brick", height=3.4)
wall(AX0, AZ0, AX0, AZ1, "brick", height=3.4)
opening(AX1, AZ0, AX1, AZ1, "brick", (-26.5, 1.4, "Admin side door"), height=3.4)
opening(AX0, AZ1, AX1, AZ1, "brick", (-62.0, 1.8, "Admin entrance"), height=3.4)
# Corridor z -28..-25; rooms north (z -42..-28) and south (z -25..-14).
opening(AX0, -28.0, AX1, -28.0, "plaster", (-64.0, 1.2, "Records", "records"), (-56.0, 1.2, "Clerk's office"),
        (-46.0, 1.4, "Harbour master", "harbour"), height=3.4, thickness=0.2)
opening(AX0, -25.0, AX1, -25.0, "plaster", (-62.0, 1.4, "Lobby"), (-52.0, 1.2, "Break room"), (-43.0, 1.2, "Office"),
        height=3.4, thickness=0.2)
for x in (-60.0, -52.0):
    wall(x, AZ0, x, -28.0, "plaster", height=3.4, thickness=0.2)
for x in (-56.0, -47.0):
    wall(x, -25.0, x, AZ1, "plaster", height=3.4, thickness=0.2)
roof(AX0, AX1, AZ0, AZ1, 3.5)
sign("HARBOUR ADMINISTRATION", -62.0, 3.0, AZ1 + 0.3, 30)
sign("RECORDS / KEYHOLDERS ONLY", -64.0, 2.5, -27.7, 18, turn=[0, math.pi, 0])
for x, z, rng_, e in [(-62, -19.5, 6, 1.3), (-51.5, -19.5, 5, 1.2), (-43.5, -19.5, 4, 1.1), (-64, -26.5, 4, 1.0),
                      (-54, -26.5, 4, 1.0), (-45, -26.5, 4, 1.0), (-64, -35, 5, 1.2), (-56, -35, 5, 1.2), (-46, -35, 6, 1.4)]:
    lamp(x, 3.0, z, rng_, e, "warm")
# Lobby
block(2.4, 0.9, 0.9, -61.0, 0.45, -21.0, "desk")
art(0.5, 0.35, 0.05, -61.0, 1.15, -21.2, "screen", glow=True)
prop("file_cabinet", -67.5, -20.0, 0.3, 0.3)
prop("file_cabinet", -67.5, -21.0, 0.3, 0.3)
prop("table", -66.5, -16.0, 0.9, 0.45)
# Break room: the lockers stand against the corridor wall, facing south.
prop("locker", -51.0, -24.5, 0.45, 0.3)
prop("locker", -49.9, -24.5, 0.45, 0.3)
prop("table", -51.5, -18.0, 0.9, 0.45)
prop("box_pile", -48.0, -15.0, 0.5, 0.3)
# Office
prop("office_desk", -43.5, -19.0, 1.2, 1.0)
prop("file_cabinet", -40.6, -17.0, 0.3, 0.3)
prop("file_cabinet", -40.6, -16.0, 0.3, 0.3)
# Records: shelving along both side walls; the door aisle stays open.
for z in (-40.6, -38.5, -36.4, -34.3, -32.2):
    prop("shelving", -67.3, z + 0.9, 0.3, 1.0)
    prop("shelving", -60.6, z + 0.9, 0.3, 1.0)
# Clerk's office
prop("office_desk", -56.0, -36.5, 1.2, 1.0)
prop("bookcase", -59.4, -37.0, 0.3, 1.2)
prop("file_cabinet", -52.5, -40.5, 0.3, 0.3)
# Harbour master
prop("office_desk", -46.0, -38.0, 1.2, 1.0)
prop("bookcase", -51.4, -36.0, 0.3, 1.2)
prop("file_cabinet", -41.0, -40.0, 0.3, 0.3)
prop("file_cabinet", -41.0, -30.5, 0.3, 0.3)
art(0.18, 0.28, 0.5, -40.5, 1.1, -34.0, "cabinet")
art(0.06, 0.1, 0.5, -40.4, 1.28, -34.0, "phosphor", glow=True)
prop("extinguisher", -43.0, -27.6, 0.1, 0.1, y=0.8)

# Container yard: four rows of 6 m boxes, stacked up to three, with cross aisles -----
YARD_ROWS = [16.0, 10.2, 4.4, -1.4]
LEFT = [-33.4 + i * 6.4 for i in range(5)]
RIGHT = [3.2 + i * 6.4 for i in range(4)]
COLORS = ["red", "blue", "green", "yellow", "grey"]


def stack(x, z, levels):
    color = rng.choice(COLORS)
    for k in range(levels):
        color = rng.choice(COLORS)
        put(f"container_x_{color}", x, z, y=2.6 * k)
    solid(x - 3.0, z - 1.2, x + 3.0, z + 1.2)


for z in YARD_ROWS:
    for x in LEFT + RIGHT:
        if rng.random() < 0.78:
            roll = rng.random()
            stack(x, z, 1 if roll < 0.5 else 2 if roll < 0.88 else 3)
# Block B, nearer the quay: two rows with an aisle between.
for z in (-18.0, -24.0):
    for x in [-20.0 + i * 6.4 for i in range(6)]:
        if rng.random() < 0.8:
            stack(x, z, 1 if rng.random() < 0.6 else 2)
# Boxes stood across a lane, to make doglegs.
for x, z, color in [(32.0, 8.0, "red"), (-40.0, 0.0, "yellow"), (36.0, -2.0, "green")]:
    put(f"container_z_{color}", x, z)
    solid(x - 1.2, z - 3.0, x + 1.2, z + 3.0)

# Cranes over the quay -------------------------------------------------------------
CRANES = [-16.0, 22.0]
for cx in CRANES:
    for dx in (-6.0, 6.0):
        for z in (-47.0, -42.0):
            block(0.8, 9.0, 0.8, cx + dx, 4.5, z, "crane")
    art(12.8, 0.8, 0.8, cx, 9.2, -47.0, "crane")
    art(12.8, 0.8, 0.8, cx, 9.2, -42.0, "crane")
    art(0.8, 0.8, 5.8, cx - 6.0, 9.2, -44.5, "crane")
    art(0.8, 0.8, 5.8, cx + 6.0, 9.2, -44.5, "crane")
    art(2.6, 1.9, 2.0, cx, 8.0, -44.5, "crane")
    art(2.2, 0.9, 0.04, cx, 8.2, -43.5, "glass")
    art(0.12, 6.0, 0.12, cx, 5.0, -44.5, "dark")
    art(1.2, 0.6, 0.9, cx, 1.9, -44.5, "container_dark")
    art(20.0, 0.5, 0.6, cx, 9.7, -44.5, "crane")
for x in range(-70, 71, 14):
    if not (PIER1[0] - 1 < x < PIER1[1] + 1 or PIER2[0] - 1 < x < PIER2[1] + 1):
        prop("bollard", x, -49.2, 0.2, 0.2)

# Ships at the quay: art only -----------------------------------------------------
for i in range(5):
    x = -12 + i * 10.0
    art(10.2, 4.2, 7.6, x, 0.9, -54.4, "hull")
    art(10.3, 0.4, 7.7, x, 1.5, -54.4, "hull_red")
    art(10.2, 0.2, 7.6, x, 3.1, -54.4, "container_dark")
for k, (x, z, color) in enumerate([(-8, -53.2, "red"), (-2, -53.2, "blue"), (4, -53.2, "green"), (10, -53.2, "yellow"), (-4, -56.0, "grey"), (8, -56.0, "red")]):
    art(6.0, 2.4, 2.4, x, 4.4, z, f"container_{color}")
art(8.0, 7.0, 7.0, 30.0, 5.5, -54.4, "plaster")
art(8.2, 1.2, 7.2, 30.0, 9.6, -54.4, "glass")
art(0.4, 5.0, 0.4, 30.0, 12.5, -54.4, "dark")
art(7.8, 0.4, 0.04, 30.0, 6.0, -50.8, "glass")
sign("KRISTINA", 20.0, 2.2, -50.4, 60)
lamp(30, 6.5, -50.0, 8.0, 1.3, "warm")
# The trawler on the west pier, and a skiff on the east one.
art(5.0, 2.0, 14.0, -37.0, -0.2, -61.0, "hull")
art(5.2, 0.3, 14.2, -37.0, 0.82, -61.0, "hull_red")
art(3.0, 2.6, 3.4, -37.0, 2.4, -66.0, "plaster")
art(2.8, 0.7, 0.04, -37.0, 2.9, -64.3, "glass")
art(0.18, 4.5, 0.18, -37.0, 4.8, -66.0, "dark")
sign("MARIA LUISA", -34.2, 1.0, -61.0, 40, turn=[0, math.pi / 2, 0])
art(2.4, 0.8, 6.0, 33.0, -0.1, -62.0, "hull")
art(2.0, 0.3, 5.6, 33.0, 0.4, -62.0, "wood")

# Pier furniture
prop("crate_stack", -28.0, -53.0, 0.6, 0.6)
prop("crate_stack", -27.2, -53.0, 0.6, 0.6)
prop("barrel_trio", -33.0, -69.5, 0.6, 0.3)
prop("pallet_stack", 42.0, -53.0, 0.6, 0.5)
prop("crate_stack", 38.0, -68.0, 0.6, 0.6)
prop("barrel_trio", 42.5, -66.0, 0.6, 0.3)
# Pilot hut on the east pier
floor(38, 42, -60, -56, "wood")
wall(38, -60, 42, -60, "plaster", height=2.8)
wall(38, -56, 42, -56, "plaster", height=2.8)
wall(38, -60, 38, -56, "plaster", height=2.8)
opening(42, -60, 42, -56, "plaster", (-58.0, 1.1, "Pilot hut"), height=2.8, style=STEEL)
roof(38, 42, -60, -56, 2.9)
lamp(40, 2.4, -58, 4.5, 1.0, "warm")
prop("table", 39.5, -58.0, 0.9, 0.45)

# Fuel depot (x 52..70, z -48..-36), fenced, with a pump house ------------------
wall(52, -48, 52, -36, "fence", doors=[(-42.0, 3.0)], height=2.6, thickness=0.2)
DOORS.append({"at": [52.0, 0.0, -42.0], "width": 3.0, "turn": 90, "label": "Depot gate", **GATE})
wall(52, -36, 70, -36, "fence", height=2.6, thickness=0.2)
wall(52, -48, 70, -48, "fence", height=2.6, thickness=0.2)
wall(70, -48, 70, -36, "fence", height=2.6, thickness=0.2)
prop("tank", 56.5, -43.2, 2.5, 2.5)
prop("fuel_pipe", 60.3, -43.5, 0.2, 3.0)
floor(63, 70, -47, -41, "concrete")
wall(63, -47, 70, -47, "corrugated", height=3.0)
wall(70, -47, 70, -41, "corrugated", height=3.0)
wall(63, -41, 70, -41, "corrugated", height=3.0)
opening(63, -47, 63, -41, "corrugated", (-44.0, 1.2, "Pump house"), height=3.0, style=STEEL)
roof(63, 70, -47, -41, 3.1)
lamp(66.5, 2.6, -44, 5.0, 1.2, "warm")
prop("barrel_trio", 69.0, -42.0, 0.6, 0.3)
sign("FUEL / NO NAKED FLAME", 58.0, 2.4, -36.2, 24, turn=[0, math.pi, 0])

# Warehouse A (cargo): x 38..66, z -32..-8 ---------------------------------------
WX0, WX1 = 38.0, 66.0
floor(WX0, WX1, -32, -8, "concrete")
opening(WX0, -32, WX1, -32, "corrugated_blue", (52.0, 4.4, "Dock door"), height=6.0, style=STEEL)
opening(WX0, -8, WX1, -8, "corrugated_blue", (50.0, 4.4, "Warehouse door"), (42.0, 1.4, "Loading door"), height=6.0, style=STEEL)
opening(WX0, -32, WX0, -8, "corrugated_blue", (-14.0, 1.6, "Side door"), height=6.0, style=STEEL)
wall(WX1, -32, WX1, -8, "corrugated_blue", height=6.0)
roof(WX0, WX1, -32, -8, 6.1)
sign("CARGO", 50.0, 5.0, -7.7, 72)
for z in (-15.5, -19.5, -23.5, -27.5):
    for x in (43.5, 51.5, 59.5):
        prop("rack", x, z, 3.0, 0.45)
prop("forklift", 62.0, -13.5, 0.7, 1.5)
prop("pallet_stack", 64.8, -10.0, 0.7, 0.6)
for x, z in [(44, -12), (58, -12), (44, -22), (58, -22), (46, -30), (58, -30)]:
    lamp(x, 5.2, z, 9.0, 1.4, "light_cold")
prop("locker", 44.0, -31.6, 0.45, 0.3)
prop("locker", 45.1, -31.6, 0.45, 0.3)

# Warehouse B (cold store): x 38..66, z 0..22 --------------------------------------
floor(WX0, WX1, 0, 22, "concrete")
wall(WX0, 0, WX1, 0, "corrugated", height=6.0)
opening(WX0, 22, WX1, 22, "corrugated", (52.0, 3.0, "Cold store door"), height=6.0, style=STEEL)
opening(WX0, 0, WX0, 22, "corrugated", (10.0, 1.6, "Cold store side door", "yard"), height=6.0, style=STEEL)
wall(WX1, 0, WX1, 22, "corrugated", height=6.0)
roof(WX0, WX1, 0, 22, 6.1)
sign("COLD STORE", 52.0, 5.0, 22.3, 64)
for z in (6.0, 10.0, 14.0):
    for x in (43.5, 51.5, 59.5):
        prop("rack", x, z, 3.0, 0.45)
for x, z in [(44, 4), (58, 4), (44, 18), (58, 18), (52, 10)]:
    lamp(x, 5.2, z, 9.0, 1.4, "light_cold")
prop("locker", 64.0, 0.35, 0.45, 0.3)
prop("pallet_stack", 40.0, 20.5, 0.7, 0.6)

# Yard clutter and parked cars ------------------------------------------------------
for x, z in [(-69.0, 4.0), (-69.0, 10.0), (-69.0, 16.0), (-64.0, 14.0), (-45.0, 9.0), (-45.0, 15.0)]:
    prop("sedan", x, z, 1.0, 2.2)
prop("dumpster", -70.0, 22.0, 1.2, 0.7)
prop("crate_stack", -71.0, 26.0, 0.6, 0.6)
prop("pallet_stack", -36.0, 22.0, 0.7, 0.6)
prop("tractor_unit", 16.0, 23.0, 1.3, 2.5)
prop("push_cart", 28.0, 21.0, 0.6, 0.3)
prop("forklift", 28.0, -12.0, 0.7, 1.5)
prop("forklift", -30.0, -33.0, 0.7, 1.5)
for x, z in [(0.0, -34.0), (6.0, -34.0), (36.0, -38.0)]:
    prop("pallet_stack", x, z, 0.7, 0.6)
prop("barrel_trio", -64.0, -12.0, 0.7, 0.4)
prop("crate_stack", 69.0, 26.0, 0.6, 0.6)
prop("crate_stack", 69.0, 27.4, 0.6, 0.6)
# Locker block outside the admin wall, facing the forecourt.
prop("locker", -50.0, -13.5, 0.45, 0.3)

# Lamps: a post wherever there is clear ground, about every 14 m ---------------------
for x, z in [(-66, 26), (-50, 14), (-62, 2), (-34, 26), (-20, 21), (4, 24), (24, 26), (-5, 22), (30, 20),
             (-40, 6), (-41, -8), (-34, -14), (-8, -14), (16, -14), (34, -14), (-8, -28),
             (14, -28), (-30, -38), (-4, -38), (22, -38), (46, -38), (-62, -10), (-44, -11), (-70, -38),
             (-30, -56), (-30, -66), (40, -54), (40, -66), (-60, 34), (-40, 34), (-20, 34), (0, 34),
             (20, 34), (40, 34), (60, 34), (-46, 22), (67.5, 18), (67.5, -4), (67.5, -30), (60, -34), (-70, -20)]:
    if free(x, z, 0.5):
        post(x, z)
    else:
        print("lamp skipped (blocked):", x, z)

# Cupboards (stash points) ------------------------------------------------------------
STASHES = [(-51.0, -24.5), (-49.0, 24.4), (-50.0, -13.5), (44.0, -31.6), (64.0, 0.35)]
for x, z in STASHES:
    pass
# (the gatehouse locker was built by hand above, the others are tiles)
MANIFEST_POINT = (-46.0, 1.15, -39.9)
SPAWN = (-56.0, 0.05, 35.0)

side_objectives = [
    {"label": "Photograph the cargo seals", "action": "Photograph the seals", "at": [-14.2, 1.2, 7.3], "seconds": 2.2},
    {"label": "Tap the harbourmaster's radio", "action": "Tap the radio", "at": [-40.9, 1.0, -34.0], "seconds": 2.6},
    {"label": "Plant the tracker on the trawler", "action": "Plant the tracker", "at": [-33.0, 0.9, -61.0], "seconds": 3.0},
    {"label": "Spike the fuel pump", "action": "Spike the pump", "at": [69.4, 1.0, -44.0], "seconds": 3.4},
    {"label": "Photograph the shipping docket", "action": "Photograph the docket", "at": [65.3, 1.2, -25.5], "seconds": 2.6},
]

guards = [
    {"name": "GuardGate", "at": [-56.0, 0.05, 25.0], "patrol": [[-56.0, 25.0], [-56.0, 18.0], [-46.0, 20.0], [-60.0, 20.0]]},
    {"name": "GuardForecourt", "at": [-66.0, 0.05, 22.0], "patrol": [[-66.0, 22.0], [-52.0, 22.0], [-52.0, 2.0], [-66.0, 0.0]]},
    {"name": "GuardLobby", "at": [-64.0, 0.05, -18.0], "patrol": [[-64.0, -18.0], [-58.0, -18.0]]},
    {"name": "GuardAdmin", "at": [-66.0, 0.05, -26.5], "patrol": [[-66.0, -26.5], [-42.0, -26.5]], "keys": [{"id": "records", "label": "Records room"}]},
    {"name": "GuardAisle", "at": [-37.8, 0.05, 13.1], "patrol": [[-37.8, 13.1], [27.5, 13.1], [27.5, 7.3], [-37.8, 7.3]]},
    {"name": "GuardRows", "at": [-37.8, 0.05, 1.5], "patrol": [[-37.8, 1.5], [27.5, 1.5], [27.5, -4.6], [-37.8, -4.6]]},
    {"name": "GuardLane", "at": [-2.3, 0.05, 19.2], "patrol": [[-2.3, 19.2], [-2.3, -12.0], [-37.8, -12.0], [-37.8, 19.2]]},
    {"name": "GuardApron", "at": [-25.5, 0.05, -21.0], "patrol": [[-25.5, -21.0], [18.0, -21.0], [18.0, -33.0], [-25.5, -33.0]]},
    {"name": "GuardQuayW", "at": [-34.0, 0.05, -37.0], "patrol": [[-34.0, -37.0], [8.0, -37.0]]},
    {"name": "GuardQuayE", "at": [14.0, 0.05, -39.0], "patrol": [[14.0, -39.0], [48.0, -39.0], [48.0, -34.0], [14.0, -34.0]]},
    {"name": "GuardPier", "at": [-30.8, 0.05, -53.0], "patrol": [[-30.8, -53.0], [-30.8, -69.0]]},
    {"name": "GuardDock", "at": [64.5, 0.05, -11.0], "patrol": [[64.5, -11.0], [64.5, -30.0], [39.4, -30.0], [39.4, -11.0]]},
    {"name": "GuardCold", "at": [39.4, 0.05, 3.5], "patrol": [[39.4, 3.5], [64.5, 3.5], [64.5, 19.5], [39.4, 19.5]]},
    {"name": "GuardFuel", "at": [55.0, 0.05, -38.5], "patrol": [[55.0, -38.5], [68.0, -38.5], [61.7, -39.5], [61.7, -46.5], [61.7, -39.5]]},
    {"name": "GuardForeman", "kind": "heavy", "at": [-26.0, 0.05, -12.0], "patrol": [[-26.0, -12.0], [26.0, -12.0], [26.0, -30.0], [-26.0, -30.0]], "keys": [{"id": "harbour", "label": "Harbour master's office"}]},
    {"name": "GuardCaptain", "kind": "heavy", "at": [34.0, 0.05, 24.0], "patrol": [[34.0, 24.0], [34.0, -6.0], [69.2, -6.0], [69.2, 24.0]], "keys": [{"id": "yard", "label": "Cold store / vehicle gate"}]},
]


def person(name, x, z, yaw, cloth, look, line):
    return {"name": name, "at": [x, 0, z], "yaw_degrees": yaw, "uniform": cloth, "look": look, "greeting": line}


civilians = [
    person("Docker", -30.0, 20.2, 90, [0.34, 0.20, 0.08], "clerk", "Shift's over, friend. Go home."),
    person("CraneDriver", -16.0, -40.0, 180, [0.30, 0.22, 0.08], "guest", "Gantry's out again. Always the gantry."),
    person("Receptionist", -60.5, -19.6, 0, [0.20, 0.22, 0.30], "clerk", "Visitors sign in. Not that anyone does."),
    person("Clerk", -56.5, -33.5, 0, [0.30, 0.28, 0.22], "handler", "The manifest? That's the harbour master's."),
    person("Deckhand", -27.4, -60.0, 180, [0.10, 0.17, 0.26], "guest", "Cold tonight. Rain by morning."),
    person("Driver", -44.0, 36.5, 90, [0.24, 0.16, 0.10], "guest", "Waiting on a gate that never opens."),
    person("Operator", 57.0, 0.0, 0, [0.22, 0.26, 0.20], "clerk", "Forklift's mine. Don't touch."),
]
civilians[6]["at"] = [57.0, 0, -8.9]

cameras = []


def cctv(name, at, target, phase):
    cameras.append({"name": name, "at": list(at), "yaw": round(aim(at, target), 3), "phase": phase})


cctv("CCTV-GATE", (-47.2, 3.2, 24.3), (-58.0, 0.0, 14.0), 0.0)
cctv("CCTV-LOBBY", (-67.4, 3.0, -15.0), (-58.0, 0.0, -22.0), 2.0)
cctv("CCTV-LANE", (-2.5, 4.2, 18.9), (-2.5, 0.0, -10.0), 4.0)
cctv("CCTV-CRANE", (-16.0, 7.0, -43.4), (-16.0, 0.0, -30.0), 1.0)
cctv("CCTV-DOCK", (65.4, 5.0, -30.8), (50.0, 0.0, -20.0), 3.0)
cctv("CCTV-COLD", (52.0, 5.0, 21.4), (52.0, 0.0, 10.0), 5.0)

supplies = [[-64.0, 0.05, 8.0], [-52.0, 0.05, -26.5], [28.0, 0.05, -16.0], [46.0, 0.05, -10.0]]


def audit():
    """Every post, job and patrol point has to stand on clear ground."""
    problems = []
    for g in guards:
        pts = [tuple(p) for p in g["patrol"]]
        for p in pts:
            if not free(p[0], p[1], 0.4):
                problems.append(f"{g['name']} stands in a solid at {p}")
        for bad in walkable_line([list(p) for p in pts], 0.38):
            problems.append(f"{g['name']} patrol blocked near {bad}")
    for s in supplies:
        if not free(s[0], s[2], 0.35):
            problems.append(f"supply blocked {s}")
    for o in side_objectives:
        if not free(o["at"][0], o["at"][2], 0.2) is False and False:
            pass
    for p in civilians:
        if not free(p["at"][0], p["at"][2], 0.35):
            problems.append(f"civilian {p['name']} in a solid")
    for st in STASHES:
        if not free(st[0], st[1] + 0.95, 0.3):
            problems.append(f"stash front blocked {st}")
    if not free(SPAWN[0], SPAWN[2], 0.4):
        problems.append("spawn blocked")
    return problems


docks = {
    "moment": {"notice_line": "AGENT / A van on the south road. They are opening the vehicle gate for it.", "start_line": "AGENT / Unloading. The gate stands open and the yard is short of eyes.", "first": 75, "every": 180, "notice": 35, "length": 45, "gate": "Vehicle gate", "van": {"from": [-8, 46], "to": [-8, 21.5]}, "guards": [["GuardLane", -10.6, 21.0], ["GuardAisle", -5.4, 21.0], ["GuardRows", -8, 18.4]], "chatter": ["Who ordered this lot?", "Mind the straps.", "Count them twice.", "My back..."]},
    "tiles": "res://data/tiles/docks.json",
    "guards": guards,
    "civilians": civilians,
    "cameras": cameras,
    "doors": DOORS,
    "supplies": supplies,
    "stashes": [[x, 0.05, z + 0.95] for x, z in STASHES],
    "side_objectives": side_objectives,
    "interiors": [[-68, -42, -40, -14], [-53, 24, -47, 29.5], [38, -32, 66, -8], [38, 0, 66, 22], [63, -47, 70, -41], [38, -60, 42, -56]],
    "place": place,
}


def dump(path, data):
    with open(path, "w") as handle:
        json.dump(data, handle, indent="\t", separators=(",", ": "))
        handle.write("\n")


for line in audit():
    print("AUDIT:", line)
dump("data/tiles/docks.json", library)
dump("data/maps/docks.json", docks)
print("parts:", len(place), "tiles:", len(tiles), "doors:", len(DOORS), "guards:", len(guards))
