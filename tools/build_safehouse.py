#!/usr/bin/env python3
"""Generates data/maps/safehouse.json and data/tiles/safehouse.json.

The hideout of a freelancer with no name: a rented basement with painted brick,
a cot under the only window, second-hand lockers and a desk with a cheap laptop.
What is bought for it shows up in the room ("when" / "unless" name a hideout
upgrade). Run from the repository root:  python3 tools/build_safehouse.py
"""
import json
import math
import random

rng = random.Random(58)
palette = {}
for name in ("interior", "casino"):
    palette.update(json.load(open("data/tiles/%s.json" % name))["palette"])
palette.update({
    "brick": {"rgb": [0.34, 0.34, 0.33], "roughness": 0.9, "surface": "limewash"},
    "brick_low": {"rgb": [0.20, 0.25, 0.24], "roughness": 0.55, "surface": "limewash"},
    "joist": {"rgb": [0.17, 0.11, 0.07], "roughness": 0.8, "surface": "wood_planks"},
    "bench_wood": {"rgb": [0.34, 0.22, 0.12], "roughness": 0.6, "surface": "wood_planks"},
    "mattress": {"rgb": [0.50, 0.47, 0.40], "roughness": 0.95, "surface": "linen"},
    "blanket": {"rgb": [0.17, 0.21, 0.14], "roughness": 0.98, "surface": "felt"},
    "canvas": {"rgb": [0.19, 0.17, 0.11], "roughness": 0.98, "surface": "felt"},
    "box_card": {"rgb": [0.36, 0.25, 0.14], "roughness": 0.95, "surface": "cardboard"},
    "rug_field": {"rgb": [0.21, 0.07, 0.06], "roughness": 0.98, "surface": "carpet"},
    "rug_edge": {"rgb": [0.08, 0.09, 0.13], "roughness": 0.98, "surface": "carpet"},
    "locker": {"rgb": [0.21, 0.29, 0.31], "roughness": 0.42, "metallic": 0.45},
    "locker_door": {"rgb": [0.26, 0.35, 0.37], "roughness": 0.36, "metallic": 0.45},
    "sky": [0.045, 0.085, 0.17],
    "sky_low": [0.10, 0.12, 0.20],
    "city_far": [0.035, 0.05, 0.095],
    "city_near": [0.012, 0.018, 0.035],
    "map_land": [0.55, 0.50, 0.37],
    "map_block": [0.42, 0.40, 0.31],
    "map_sea": [0.16, 0.28, 0.34],
    "map_road": [0.78, 0.74, 0.62],
    "string": [0.62, 0.07, 0.05],
    "note": [0.74, 0.70, 0.55],
    "tape": [0.45, 0.42, 0.30],
    "poster": [0.55, 0.20, 0.12],
    "rubber": [0.03, 0.03, 0.035],
    "ammo": [0.14, 0.18, 0.08],
    "enamel": {"rgb": [0.62, 0.64, 0.60], "roughness": 0.25, "metallic": 0.1},
    "bottle": {"rgb": [0.06, 0.16, 0.08], "roughness": 0.1, "metallic": 0.5},
})

place = []


def box(w, h, d, x, y, z, color, **flags):
    """Only seen. Pass solid=True, hidden=True for a collider."""
    entry = {"box": [round(w, 3), round(h, 3), round(d, 3)], "at": [round(x, 3), round(y, 3), round(z, 3)], "color": color}
    if not flags.get("solid"):
        entry["art"] = True
    flags.pop("solid", None)
    entry.update(flags)
    place.append(entry)


def collide(w, h, d, x, y, z, **flags):
    box(w, h, d, x, y, z, "dark", solid=True, hidden=True, **flags)


def lathe(profile, x, y, z, color, segments=12, **flags):
    place.append(dict({"lathe": profile, "segments": segments, "at": [round(x, 3), round(y, 3), round(z, 3)], "color": color, "art": True}, **flags))


def rod(x, y, z, length, radius, color, axis="y", segments=8, **flags):
    """A tube centred on (x, y, z), along one axis."""
    half = length / 2
    turn = {"y": [0, 0, 0], "x": [0, 0, math.pi / 2], "z": [math.pi / 2, 0, 0]}[axis]
    lathe([[0, -half], [radius, -half], [radius, half], [0, half]], x, y, z, color, segments, turn=turn, **flags)


def soft(w, h, d, x, y, z, color, **flags):
    place.append(dict({"soft": [w, h, d], "at": [round(x, 3), round(y, 3), round(z, 3)], "color": color, "art": True}, **flags))


def drape(w, d, drop, x, y, z, color, **flags):
    place.append(dict({"drape": [w, d, drop], "at": [round(x, 3), round(y, 3), round(z, 3)], "color": color, "art": True}, **flags))


def carton(w, h, d, x, y, z, turn=0.0, **flags):
    """A cardboard box that has been packed and unpacked: a flap up, tape askew."""
    box(w, h, d, x, y, z, "box_card", **flags)
    box(w * 0.94, 0.012, d * 0.46, x, y + h / 2 + 0.004, z - d * 0.23, "box_card", **flags)
    box(w * 0.94, 0.012, d * 0.44, x, y + h / 2 + 0.075, z + d * 0.33, "box_card", tilt_x=-0.42 - turn, **flags)
    box(0.085, 0.006, d * 0.47, x + turn * 0.2, y + h / 2 + 0.014, z - d * 0.23, "tape", **flags)
    box(0.085, h * 0.34, 0.006, x + turn * 0.2, y + h * 0.33, z + d / 2 + 0.004, "tape", **flags)


def can(x, y, z, radius, height, color, segments=10, **flags):
    lathe([[0, 0], [radius, 0], [radius, height], [0, height]], x, y, z, color, segments, **flags)


def bottle(x, y, z, color="bottle", **flags):
    lathe([[0, 0], [0.045, 0], [0.045, 0.17], [0.016, 0.23], [0.016, 0.30], [0, 0.30]], x, y, z, color, 8, **flags)


def mug(x, y, z, color="enamel", **flags):
    lathe([[0, 0], [0.038, 0], [0.045, 0.095], [0.037, 0.095], [0.033, 0.02], [0, 0.02]], x, y, z, color, 10, **flags)
    box(0.012, 0.05, 0.03, x, y + 0.05, z + 0.055, color, **flags)


def string(x0, y0, x1, y1, z, **flags):
    """A thread between two pins on a wall that faces +z."""
    length = math.hypot(x1 - x0, y1 - y0)
    lathe([[0, -length / 2], [0.004, -length / 2], [0.004, length / 2], [0, length / 2]],
          (x0 + x1) / 2, (y0 + y1) / 2, z, "string", 5, turn=[0, 0, -math.atan2(x1 - x0, y1 - y0)], **flags)


# ---------------------------------------------------------------- the shell
# Damp course: the lower metre of brick painted darker, a skirting and a chipped rail.
for side in (-1, 1):
    box(0.02, 1.0, 9.8, side * 3.89, 0.5, 0, "brick_low")
    box(0.05, 0.05, 9.8, side * 3.87, 1.02, 0, "joist")
    box(0.05, 0.12, 9.8, side * 3.875, 0.06, 0, "dark")
    box(7.8, 1.0, 0.02, 0, 0.5, side * 4.89, "brick_low")
    box(7.8, 0.05, 0.05, 0, 1.02, side * 4.87, "joist")
    box(7.8, 0.12, 0.05, 0, 0.06, side * 4.875, "dark")
# Joists across the ceiling.
for z in (-3.9, -1.3, 1.3, 3.9):
    box(7.8, 0.16, 0.18, 0, 3.02, z, "joist")
    for x in (-3.84, 3.84):
        box(0.12, 0.22, 0.26, x, 2.96, z, "iron")
# Pipes in the corners, with their collars.
for x, y, radius, color in ((-3.74, 2.86, 0.055, "iron"), (-3.58, 2.90, 0.03, "brass"), (3.74, 2.86, 0.07, "gunmetal")):
    for z0 in (-3.25, 0.0, 3.25):
        rod(x, y, z0, 3.2, radius, color, "z")
    for z in (-4.4, -2.6, 0.0, 2.6, 4.4):
        rod(x, y, z, 0.09, radius + 0.015, "iron", "z")
rod(3.74, 1.45, -4.72, 2.85, 0.07, "gunmetal")
rod(3.74, 1.45, -4.72, 0.10, 0.085, "iron")
# Conduit and a fuse box beside the desk.
rod(1.62, 2.25, -4.86, 1.55, 0.018, "gunmetal")
box(0.34, 0.46, 0.09, 1.62, 1.35, -4.85, "cabinet")
box(0.29, 0.40, 0.02, 1.62, 1.35, -4.80, "locker_door")
box(0.03, 0.09, 0.02, 1.72, 1.35, -4.785, "iron")
box(0.12, 0.08, 0.012, 1.60, 1.45, -4.786, "caution")

# Two hanging fluorescent fittings.
for z in (-2.5, 2.5):
    box(1.9, 0.07, 0.30, 0, 2.90, z, "gunmetal")
    box(1.7, 0.04, 0.16, 0, 2.955, z, "gunmetal")
    for dz in (-0.08, 0.08):
        rod(0, 2.845, z + dz, 1.72, 0.028, "warm", "x", glow=True)
    for x in (-0.91, 0.91):
        box(0.07, 0.09, 0.32, x, 2.87, z, "iron")
    for x in (-0.6, 0.6):
        rod(x, 3.02, z, 0.18, 0.007, "iron")

# A worn rug with a border and a fringe.
box(2.8, 0.012, 3.9, 0, 0.008, 0, "rug_edge")
box(2.5, 0.014, 3.6, 0, 0.010, 0, "tape")
box(2.4, 0.016, 3.5, 0, 0.012, 0, "rug_field")
box(1.0, 0.018, 1.5, 0, 0.013, 0, "rug_edge")
box(0.8, 0.020, 1.3, 0, 0.014, 0, "rug_field")
for i in range(5):
    for x in (-0.85, 0.85):
        box(0.16, 0.019, 0.16, x, 0.014, -1.4 + i * 0.7, "rug_edge")
for i in range(28):
    x = -1.35 + i * 0.1
    for z in (-2.02, 2.02):
        box(0.025, 0.006, 0.13 + rng.random() * 0.04, x, 0.006, z, "tape")

# ---------------------------------------------------------------- the window and the city
WX, WZ = -3.89, 1.4
box(0.012, 1.34, 2.9, WX + 0.006, 2.20, WZ, "sky")
box(0.014, 0.42, 2.9, WX + 0.009, 1.74, WZ, "sky_low")
can(WX + 0.02, 2.62, WZ - 0.9, 0.001, 0.001, "ivory")
lathe([[0, -0.006], [0.085, -0.006], [0.085, 0.006], [0, 0.006]], WX + 0.02, 2.62, WZ - 0.85, "ivory", 18, turn=[0, 0, math.pi / 2], glow=True)
for depth, color, low, high, width, lit in ((0.022, "city_far", 0.32, 0.82, 0.26, 0.18), (0.036, "city_near", 0.12, 0.55, 0.36, 0.35)):
    z = WZ - 1.45
    while z < WZ + 1.44:
        w = min(width * (0.7 + rng.random() * 0.6), WZ + 1.45 - z)
        h = low + rng.random() * (high - low)
        box(0.012, h, w, WX + depth, 1.53 + h / 2, z + w / 2, color)
        for row in range(int((h - 0.08) / 0.11)):
            for column in range(int((w - 0.04) / 0.09)):
                if rng.random() < lit:
                    box(0.004, 0.038, 0.03, WX + depth + 0.008, 1.59 + row * 0.11, z + 0.05 + column * 0.09,
                        "amber" if rng.random() < 0.75 else "tube", glow=True)
        if depth < 0.03 and rng.random() < 0.3:
            box(0.008, 0.18, 0.012, WX + depth, 1.53 + h + 0.09, z + w / 2, color)
        z += w + rng.random() * 0.03
for z in (-0.05, 1.4, 2.85):
    box(0.11, 1.40, 0.07, WX + 0.075, 2.19, z, "gunmetal")
for y in (1.50, 2.88):
    box(0.11, 0.07, 2.97, WX + 0.075, y, WZ, "gunmetal")
box(0.20, 0.05, 3.06, WX + 0.12, 1.45, WZ, "joist")
# A half-drawn blind: slats with the night showing between them.
box(0.07, 0.07, 3.02, WX + 0.15, 2.90, WZ, "enamel")
for i in range(6):
    box(0.035, 0.022, 2.94, WX + 0.155, 2.82 - i * 0.075, WZ, "enamel")
for z in (0.3, 2.5):
    box(0.008, 0.50, 0.012, WX + 0.176, 2.63, z, "tape")
rod(WX + 0.17, 2.30, 0.05, 0.62, 0.006, "tape")
# Things left on the sill.
bottle(WX + 0.17, 1.475, 2.6)
can(WX + 0.17, 1.475, 2.35, 0.06, 0.05, "gunmetal")
can(WX + 0.17, 1.475, 0.25, 0.07, 0.10, "terracotta" if "terracotta" in palette else "brick")
place.append({"foliage": [0.16, 0.16, 0.16], "at": [WX + 0.17, 1.63, 0.25], "color": "leaf", "art": True})

# Radiator under the far end of the window wall, and a shelf over it.
for i in range(11):
    box(0.10, 0.56, 0.055, -3.80, 0.46, -1.95 + i * 0.085, "enamel")
rod(-3.80, 0.75, -1.52, 0.98, 0.022, "enamel", "z")
rod(-3.80, 0.18, -1.52, 0.98, 0.022, "enamel", "z")
rod(-3.80, 0.09, -2.03, 0.20, 0.018, "brass")
box(0.30, 0.04, 1.50, -3.74, 1.55, -1.55, "bench_wood")
for z in (-2.15, -0.95):
    box(0.24, 0.03, 0.03, -3.77, 1.52, z, "iron")
    box(0.03, 0.20, 0.03, -3.87, 1.43, z, "iron")
z = -2.25
for i in range(11):
    w = 0.035 + rng.random() * 0.035
    h = 0.20 + rng.random() * 0.09
    box(0.19, h, w, -3.76, 1.57 + h / 2, z + w / 2, ["wine", "teal", "olive", "paper", "cargo_blue"][i % 5])
    z += w + 0.004
# The scanner, once there is one.
box(0.20, 0.17, 0.36, -3.74, 1.66, -1.05, "gunmetal", when="radio_scanner")
box(0.012, 0.045, 0.16, -3.635, 1.69, -1.02, "phosphor", when="radio_scanner", glow=True)
for i in range(4):
    box(0.014, 0.025, 0.025, -3.635, 1.62, -1.17 + i * 0.05, "amber" if i == 0 else "iron", when="radio_scanner")
rod(-3.78, 1.95, -0.92, 0.42, 0.006, "chrome", when="radio_scanner")

# ---------------------------------------------------------------- the cot
collide(1.1, 0.72, 2.4, -2.9, 0.36, 1.5)
collide(0.22, 0.7, 2.4, -3.38, 0.86, 1.5)
for x in (-3.36, -2.44):
    rod(x, 0.36, 1.5, 2.36, 0.028, "gunmetal", "z")
for z in (0.34, 2.66):
    for x in (-3.36, -2.44):
        rod(x, 0.22, z, 0.44, 0.028, "gunmetal")
    rod(-2.9, 0.36, z, 0.94, 0.028, "gunmetal", "x")
for x in (-3.36, -2.44):
    rod(x, 0.55, 2.66, 0.38, 0.028, "gunmetal")
rod(-2.9, 0.74, 2.66, 0.94, 0.028, "gunmetal", "x")
soft(0.94, 0.17, 2.28, -2.9, 0.44, 1.5, "mattress", boxy=0.18, creases=0.012, seed=4)
# The blanket thrown back, hanging down the open side, and a dented pillow.
drape(0.95, 1.46, 0.22, -2.9, 0.535, 1.08, "blanket", rumple=0.04, seed=9)
soft(0.90, 0.11, 0.30, -2.9, 0.575, 1.86, "blanket", boxy=0.55, creases=0.22, seed=12, turn=[0, 0.06, 0])
soft(0.64, 0.16, 0.38, -2.93, 0.585, 2.34, "linen", boxy=0.42, creases=0.16, seed=7, turn=[0, -0.12, 0.04])
# Boots and a duffel under it.
for x, z in ((-2.55, 0.75), (-2.55, 0.95)):
    box(0.24, 0.07, 0.13, x, 0.035, z, "rubber")
    box(0.13, 0.15, 0.12, x - 0.05, 0.14, z, "leather")
soft(0.34, 0.27, 0.74, -2.85, 0.14, 1.75, "canvas", boxy=0.55, creases=0.14, seed=3, turn=[0, 0.22, 0])
for dz in (-0.14, 0.14):
    box(0.20, 0.014, 0.035, -2.85, 0.28, 1.75 + dz, "leather")
# A crate for a night table.
collide(0.5, 0.5, 0.5, -3.5, 0.25, 3.15)
box(0.50, 0.46, 0.50, -3.5, 0.23, 3.15, "bench_wood")
for y in (0.08, 0.38):
    box(0.52, 0.05, 0.52, -3.5, y, 3.15, "joist")
box(0.16, 0.09, 0.09, -3.55, 0.505, 3.02, "gunmetal")
box(0.008, 0.04, 0.06, -3.466, 0.51, 3.02, "phosphor", glow=True)
bottle(-3.38, 0.46, 3.22)
mug(-3.58, 0.46, 3.27)

# ---------------------------------------------------------------- the operations desk
collide(2.5, 1.04, 0.95, 0, 0.52, -3.65)
box(2.65, 0.07, 1.05, 0, 1.075, -3.65, "bench_wood")
box(2.67, 0.025, 1.07, 0, 1.035, -3.65, "joist")
box(0.62, 1.02, 0.90, -0.95, 0.51, -3.65, "cabinet")
for i in range(3):
    y = 0.22 + i * 0.30
    box(0.54, 0.26, 0.02, -0.95, y, -3.19, "locker_door")
    box(0.18, 0.025, 0.025, -0.95, y + 0.06, -3.17, "chrome")
for x in (0.55, 1.22):
    for z in (-4.08, -3.22):
        box(0.06, 1.02, 0.06, x, 0.51, z, "iron")
box(1.9, 0.46, 0.025, 0.28, 0.76, -4.09, "cabinet")
box(0.70, 0.04, 0.05, 0.88, 0.22, -3.65, "iron")
# The laptop: base, keys and an open lid with a plan of somewhere on it.
box(0.62, 0.028, 0.40, 0, 1.125, -3.46, "gunmetal")
for row in range(4):
    for column in range(11):
        box(0.038, 0.008, 0.038, -0.25 + column * 0.05, 1.143, -3.60 + row * 0.05, "iron")
box(0.16, 0.004, 0.09, 0, 1.141, -3.33, "locker")
box(0.64, 0.42, 0.022, 0, 1.345, -3.70, "gunmetal")
box(0.58, 0.36, 0.006, 0, 1.345, -3.686, "screen", glow=True)
for w, h, x, y in ((0.24, 0.012, -0.12, 1.47), (0.012, 0.22, -0.02, 1.35), (0.30, 0.012, 0.10, 1.31), (0.012, 0.14, 0.18, 1.39), (0.20, 0.012, -0.10, 1.24)):
    box(w, h, 0.004, x, y, -3.681, "tube", glow=True)
box(0.05, 0.05, 0.004, 0.18, 1.47, -3.681, "amber", glow=True)
# A desk lamp with a bent arm.
can(1.02, 1.11, -3.92, 0.12, 0.035, "iron", 14)
lathe([[0, 0], [0.016, 0], [0.016, 0.36], [0, 0.36]], 1.02, 1.14, -3.92, "brass", 8, turn=[0, 0, -0.22])
lathe([[0, 0], [0.014, 0], [0.014, 0.24], [0, 0.24]], 1.10, 1.49, -3.92, "brass", 8, turn=[0.35, 0, 1.15])
lathe([[0, 0.12], [0.05, 0.11], [0.14, 0], [0.12, 0], [0.045, 0.085], [0, 0.09]], 0.95, 1.55, -3.83, "paint_green", 14)
lathe([[0, 0], [0.06, 0], [0.04, 0.03], [0, 0.035]], 0.95, 1.54, -3.83, "warm", 10, glow=True)
# Papers, a notebook, a mug, a magazine and the rounds that go in it.
for i, (x, z) in enumerate(((-0.78, -3.45), (-0.70, -3.52), (-0.98, -3.80))):
    box(0.26, 0.006, 0.34, x, 1.116 + i * 0.006, z, "note" if i != 1 else "paper")
box(0.20, 0.035, 0.27, -1.08, 1.128, -3.40, "wine")
rod(-0.86, 1.137, -3.33, 0.17, 0.008, "iron", "x")
mug(0.52, 1.11, -3.38)
box(0.05, 0.03, 0.14, 0.72, 1.127, -3.52, "iron")
for i in range(5):
    rod(0.82 + i * 0.026, 1.121, -3.36, 0.05, 0.009, "brass", "z", 6)
bottle(-1.18, 1.11, -3.92, "wine")
for x, z, length, axis in ((-0.45, -4.05, 0.9, "x"), (0.45, -4.05, 0.9, "x")):
    rod(x, 1.118, z, length, 0.008, "rubber", axis, 5)
rod(-0.9, 0.62, -4.11, 0.96, 0.008, "rubber", "y", 5)
# A swivel chair pushed to one side.
collide(0.5, 0.95, 0.5, 1.55, 0.48, -2.85)
for i in range(5):
    angle = i * math.tau / 5
    can(1.55 + 0.24 * math.cos(angle), 0.0, -2.85 + 0.24 * math.sin(angle), 0.028, 0.055, "rubber", 8)
    rod(1.55 + 0.12 * math.cos(angle), 0.07, -2.85 + 0.12 * math.sin(angle), 0.04, 0.024, "iron")
box(0.46, 0.03, 0.06, 1.55, 0.07, -2.85, "iron")
box(0.06, 0.03, 0.46, 1.55, 0.07, -2.85, "iron")
rod(1.55, 0.29, -2.85, 0.42, 0.032, "chrome")
box(0.48, 0.09, 0.46, 1.55, 0.53, -2.85, "leather")
box(0.09, 0.50, 0.42, 1.78, 0.88, -2.85, "leather")
box(0.03, 0.30, 0.08, 1.80, 0.64, -2.85, "iron")

# The city map over the desk, with what has been worked out about it.
Z = -4.87
box(2.50, 1.14, 0.035, 0, 2.11, Z, "joist")
box(2.40, 1.04, 0.012, 0, 2.11, Z + 0.022, "map_land")
for i in range(70):
    box(0.06 + rng.random() * 0.12, 0.04 + rng.random() * 0.07, 0.004, -1.12 + rng.random() * 1.9, 1.66 + rng.random() * 0.9, Z + 0.03, "map_block")
box(0.46, 1.04, 0.006, 0.96, 2.11, Z + 0.030, "map_sea")
for i in range(6):
    box(0.10 + 0.05 * (i % 3), 0.17, 0.006, 0.68, 1.68 + i * 0.172, Z + 0.031, "map_sea")
for y in (1.78, 2.02, 2.34, 2.49):
    box(1.84, 0.012, 0.004, -0.27, y, Z + 0.035, "map_road")
for x in (-0.94, -0.52, -0.05, 0.36):
    box(0.012, 1.0, 0.004, x, 2.11, Z + 0.035, "map_road")
pins = [(-0.78, 2.30), (-0.20, 1.86), (0.24, 2.40), (0.50, 1.95), (-0.55, 2.02)]
for (x0, y0), (x1, y1) in zip(pins, pins[1:]):
    string(x0, y0, x1, y1, Z + 0.052)
for i, (x, y) in enumerate(pins):
    lathe([[0, -0.022], [0.022, 0], [0, 0.022]], x, y, Z + 0.058, "string" if i % 2 else "amber", 8)
for x, y in ((-1.05, 2.50), (-1.04, 1.78), (1.02, 2.46), (0.82, 1.73)):
    box(0.22, 0.26, 0.006, x, y, Z + 0.042, "ivory")
    box(0.18, 0.17, 0.004, x, y + 0.025, Z + 0.047, "city_far")
    box(0.07, 0.08, 0.004, x - 0.01, y + 0.01, Z + 0.050, "ink")
    lathe([[0, -0.016], [0.016, 0], [0, 0.016]], x, y + 0.11, Z + 0.055, "chrome", 6)

# ---------------------------------------------------------------- the two corners
collide(1.55, 1.04, 0.8, -2.65, 0.52, -4.25)
collide(1.55, 1.04, 0.8, 2.65, 0.52, -4.25)

# Armory corner, bought: a heavy bench, a vise, a board of tools.
w = {"when": "armory_bench"}
box(1.62, 0.10, 0.84, -2.65, 0.99, -4.25, "bench_wood", **w)
for x in (-3.38, -1.92):
    for z in (-4.60, -3.90):
        box(0.08, 0.95, 0.08, x, 0.475, z, "iron", **w)
box(1.50, 0.04, 0.70, -2.65, 0.30, -4.25, "gunmetal", **w)
for x, color in ((-3.1, "ammo"), (-2.68, "ammo"), (-2.2, "box_card")):
    box(0.34, 0.24, 0.40, x, 0.44, -4.25, color, **w)
    box(0.36, 0.03, 0.42, x, 0.56, -4.25, "iron", **w)
box(0.55, 0.012, 0.34, -2.62, 1.047, -4.14, "blanket", **w)
box(0.24, 0.05, 0.06, -2.70, 1.075, -4.12, "iron", **w)
box(0.07, 0.04, 0.14, -2.62, 1.07, -4.05, "iron", **w)
rod(-2.45, 1.065, -4.20, 0.22, 0.012, "chrome", "x", 6, **w)
for i in range(6):
    rod(-2.34 + i * 0.03, 1.062, -4.03, 0.06, 0.01, "brass", "z", 6, **w)
box(0.14, 0.12, 0.20, -1.98, 1.10, -3.98, "gunmetal", **w)
box(0.14, 0.08, 0.04, -1.98, 1.19, -4.02, "gunmetal", **w)
box(0.14, 0.08, 0.04, -1.98, 1.19, -3.92, "gunmetal", **w)
rod(-1.98, 1.11, -3.83, 0.14, 0.012, "chrome", "z", 6, **w)
box(0.20, 0.14, 0.14, -3.22, 1.11, -4.45, "signal", **w)
box(1.56, 0.82, 0.03, -2.65, 1.62, -4.875, "box_card", **w)
for x, width, height in ((-3.25, 0.05, 0.42), (-3.08, 0.05, 0.36), (-2.92, 0.09, 0.30)):
    box(width, height, 0.03, x, 1.62, -4.845, "iron", **w)
    box(width + 0.05, 0.08, 0.035, x, 1.62 + height / 2, -4.842, "gunmetal", **w)
box(0.62, 0.10, 0.04, -2.36, 1.83, -4.84, "gunmetal", **w)
box(0.30, 0.055, 0.035, -1.93, 1.83, -4.84, "iron", **w)
box(0.08, 0.16, 0.035, -2.48, 1.72, -4.84, "bench_wood", **w)
box(0.17, 0.09, 0.035, -2.74, 1.83, -4.84, "bench_wood", **w)
box(0.34, 0.08, 0.04, -2.30, 1.47, -4.84, "iron", **w)
box(0.07, 0.14, 0.035, -2.40, 1.39, -4.84, "iron", **w)

# Armory corner, not yet: crates under a sheet, a broom, what the last tenant left.
u = {"unless": "armory_bench"}
carton(0.72, 0.52, 0.66, -3.02, 0.26, -4.28, 0.05, **u)
box(0.60, 0.46, 0.60, -2.30, 0.23, -4.22, "bench_wood", **u)
carton(0.55, 0.40, 0.52, -2.95, 0.72, -4.30, -0.08, **u)
drape(0.64, 0.62, 0.34, -2.30, 0.478, -4.22, "canvas", rumple=0.022, seed=15, **u)
lathe([[0, 0], [0.016, 0], [0.016, 1.45], [0, 1.45]], -3.62, 0.10, -4.45, "bench_wood", 6, turn=[-0.22, 0, 0], **u)
box(0.34, 0.12, 0.10, -3.62, 0.06, -4.44, "canvas", **u)
can(-2.20, 0.49, -4.15, 0.11, 0.20, "gunmetal", **u)

# Records corner, bought: a corkboard full of jobs, filing cabinets and a lamp.
w = {"when": "records_board"}
for x in (2.27, 3.03):
    box(0.72, 1.00, 0.76, x, 0.50, -4.26, "cabinet", **w)
    for i in range(3):
        y = 0.19 + i * 0.31
        box(0.64, 0.27, 0.02, x, y, -3.87, "locker_door", **w)
        box(0.20, 0.025, 0.03, x, y + 0.05, -3.85, "chrome", **w)
        box(0.11, 0.05, 0.008, x, y - 0.03, -3.855, "note", **w)
for i in range(4):
    box(0.36, 0.035, 0.28, 2.3, 1.02 + i * 0.037, -4.30, ["paper", "cardboard", "note", "cargo_blue"][i], **w)
can(3.15, 1.0, -4.35, 0.09, 0.03, "brass", **w)
rod(3.15, 1.17, -4.35, 0.30, 0.012, "brass", **w)
lathe([[0, 0.10], [0.06, 0.10], [0.12, 0], [0.10, 0], [0, 0.07]], 3.15, 1.29, -4.35, "paint_green", 12, **w)
box(1.56, 0.82, 0.03, 2.65, 1.62, -4.875, "joist", **w)
box(1.48, 0.74, 0.012, 2.65, 1.62, -4.855, "box_card", **w)
cards = [(2.10, 1.82), (2.42, 1.70), (2.75, 1.85), (3.14, 1.72), (2.20, 1.44), (2.62, 1.42), (3.05, 1.45)]
for (x0, y0), (x1, y1) in ((cards[0], cards[2]), (cards[2], cards[5]), (cards[5], cards[3])):
    string(x0, y0, x1, y1, -4.835, **w)
for i, (x, y) in enumerate(cards):
    box(0.22, 0.17, 0.006, x, y, -4.846, "ivory" if i % 3 else "note", **w)
    box(0.15, 0.012, 0.003, x, y - 0.035, -4.841, "ink", **w)
    box(0.09, 0.07, 0.003, x - 0.02, y + 0.025, -4.841, "city_far", **w)
    lathe([[0, -0.015], [0.015, 0], [0, 0.015]], x, y + 0.075, -4.830, "string", 6, **w)

# Records corner, not yet: moving boxes and a tin of paint nobody opened.
u = {"unless": "records_board"}
carton(0.66, 0.50, 0.62, 2.28, 0.25, -4.26, -0.04, **u)
carton(0.68, 0.44, 0.60, 3.02, 0.22, -4.30, 0.07, **u)
carton(0.54, 0.40, 0.50, 2.36, 0.70, -4.30, 0.1, **u)
for x, y, z, d in ((2.28, 0.50, -4.26, 0.62), (3.02, 0.44, -4.30, 0.60), (2.36, 0.90, -4.30, 0.50)):
    box(0.20, 0.09, 0.005, x + 0.08, y - 0.18, z + d / 2 + 0.004, "note", **u)
can(3.0, 0.44, -4.22, 0.13, 0.24, "enamel", 14, **u)
rod(3.0, 0.70, -4.22, 0.30, 0.005, "iron", "x", 5, **u)
# Old paint outlines where someone else's pictures hung.
box(0.56, 0.40, 0.004, 2.55, 1.55, -4.89, "brick", **u)

# ---------------------------------------------------------------- the lockers
for z0 in (-1.4, 1.0):
    collide(1.1, 1.9, 1.6, 2.95, 0.95, z0)
    for x in (2.48, 3.42):
        for z in (z0 - 0.72, z0 + 0.72):
            box(0.07, 0.10, 0.07, x, 0.05, z, "iron")
    box(1.04, 1.80, 1.58, 2.98, 1.0, z0, "locker")
    box(1.10, 0.05, 1.62, 2.96, 1.92, z0, "gunmetal")
    for i in range(3):
        z = z0 - 0.52 + i * 0.52
        opened = z0 > 0 and i == 0
        if opened:
            box(0.02, 1.66, 0.46, 2.465, 0.99, z, "ink")
            box(0.05, 0.62, 0.30, 2.445, 1.30, z, "canvas")
            box(0.05, 0.20, 0.14, 2.445, 1.70, z, "leather")
            box(0.04, 0.05, 0.42, 2.445, 1.82, z, "chrome")
            box(0.06, 0.14, 0.26, 2.44, 0.28, z, "leather")
            box(0.46, 1.68, 0.025, 2.23, 0.99, z - 0.25, "locker_door")
            box(0.03, 0.10, 0.05, 2.02, 1.02, z - 0.23, "chrome")
            continue
        box(0.025, 1.68, 0.48, 2.447, 0.99, z, "locker_door")
        for slot in range(4):
            box(0.012, 0.018, 0.30, 2.432, 1.70 - slot * 0.05, z, "ink")
            box(0.012, 0.018, 0.30, 2.432, 0.45 - slot * 0.05, z, "ink")
        box(0.03, 0.14, 0.035, 2.425, 1.06, z + 0.17, "chrome")
        box(0.012, 0.07, 0.15, 2.43, 1.45, z, "note")
        if i == 1:
            box(0.05, 0.075, 0.06, 2.415, 0.93, z + 0.17, "brass")
# Ends facing the room, and the gear that lives on top.
for z in (-0.58, 1.82):
    for i in range(6):
        box(0.72, 0.022, 0.014, 2.96, 1.50 + i * 0.065, z, "ink")
    box(0.28, 0.12, 0.012, 2.96, 1.10, z, "note")
soft(0.40, 0.30, 0.82, 2.92, 2.09, 0.85, "canvas", boxy=0.55, creases=0.13, seed=21, turn=[0, -0.1, 0])
for z in (0.65, 1.05):
    box(0.26, 0.016, 0.04, 2.92, 2.245, z, "leather")
box(0.28, 0.20, 0.42, 3.05, 2.05, -1.75, "ammo")
box(0.30, 0.03, 0.44, 3.05, 2.16, -1.75, "iron")
box(0.46, 0.28, 0.40, 2.98, 2.09, -1.15, "box_card")
box(0.47, 0.012, 0.08, 2.98, 2.236, -1.15, "tape")
# A clock and a print on the wall above.
lathe([[0, 0], [0.22, 0], [0.22, 0.05], [0.19, 0.05], [0.19, 0.02], [0, 0.02]], 3.89, 2.45, -0.2, "iron", 20, turn=[0, 0, math.pi / 2])
lathe([[0, 0], [0.19, 0], [0, 0.004]], 3.862, 2.45, -0.2, "ivory", 20, turn=[0, 0, math.pi / 2])
box(0.008, 0.13, 0.014, 3.855, 2.505, -0.2, "ink")
box(0.008, 0.014, 0.10, 3.853, 2.45, -0.155, "ink")
box(0.02, 0.74, 0.56, 3.88, 2.02, 2.7, "note")
box(0.01, 0.34, 0.44, 3.865, 2.14, 2.7, "poster")
for i in range(3):
    box(0.008, 0.03, 0.40 - i * 0.07, 3.862, 1.87 - i * 0.07, 2.7, "ink")

# ---------------------------------------------------------------- the back wall: door, kitchen, gym
Z = 4.89
box(1.14, 2.30, 0.05, 0.6, 1.15, Z - 0.02, "joist")
box(0.98, 2.20, 0.05, 0.6, 1.10, Z - 0.05, "locker")
for y in (0.55, 1.55):
    box(0.70, 0.68, 0.015, 0.6, y, Z - 0.08, "locker_door")
box(0.10, 0.03, 0.07, 0.20, 1.08, Z - 0.11, "chrome")
rod(0.6, 1.62, Z - 0.095, 0.02, 0.028, "brass", "z")
for y in (0.35, 1.85):
    box(0.05, 0.18, 0.03, 1.07, y, Z - 0.085, "iron")
# Real locks, once paid for.
for y in (1.28, 1.42, 0.82):
    box(0.20, 0.07, 0.05, 0.22, y, Z - 0.10, "brass", when="door_locks")
    box(0.05, 0.05, 0.05, 0.08, y, Z - 0.10, "gunmetal", when="door_locks")
for i in range(9):
    box(0.035, 0.02, 0.015, 0.18 + i * 0.045, 1.70 - 0.05 * math.sin(math.pi * i / 8), Z - 0.10, "chrome", when="door_locks")
# A telephone on the wall and the fence's number, once he picks up.
box(0.24, 0.34, 0.09, 1.55, 1.42, Z - 0.05, "paint_maroon", when="fence_contact")
box(0.07, 0.28, 0.06, 1.50, 1.42, Z - 0.12, "rubber", when="fence_contact")
box(0.18, 0.12, 0.008, 1.90, 1.52, Z - 0.012, "note", when="fence_contact")
box(0.12, 0.012, 0.004, 1.90, 1.52, Z - 0.02, "ink", when="fence_contact")
# Coats by the door.
box(0.62, 0.07, 0.04, -0.55, 1.78, Z - 0.02, "joist")
box(0.34, 0.82, 0.14, -0.66, 1.34, Z - 0.09, "canvas")
box(0.18, 0.14, 0.12, -0.66, 1.80, Z - 0.09, "canvas")
box(0.09, 0.62, 0.05, -0.38, 1.42, Z - 0.05, "wine")
# Kitchen: counter, sink, ring and kettle, a shelf of tins and a small fridge.
collide(1.9, 0.9, 0.62, -2.75, 0.45, 4.58)
box(1.86, 0.82, 0.56, -2.75, 0.41, 4.60, "olive")
for x in (-3.21, -2.29):
    box(0.86, 0.70, 0.02, x, 0.43, 4.30, "paint_cream")
    box(0.03, 0.14, 0.03, x + (0.34 if x < -2.7 else -0.34), 0.55, 4.28, "chrome")
box(1.94, 0.06, 0.64, -2.75, 0.87, 4.58, "bench_wood")
box(0.55, 0.012, 0.40, -3.25, 0.906, 4.55, "steel")
box(0.45, 0.006, 0.30, -3.25, 0.914, 4.55, "ink")
rod(-3.25, 1.04, 4.80, 0.28, 0.016, "chrome")
rod(-3.25, 1.18, 4.70, 0.22, 0.016, "chrome", "z")
box(0.42, 0.06, 0.34, -2.35, 0.93, 4.55, "iron")
lathe([[0, 0], [0.10, 0], [0.11, 0.02], [0.02, 0.025], [0, 0.025]], -2.35, 0.96, 4.55, "rubber", 14)
lathe([[0, 0], [0.11, 0], [0.12, 0.06], [0.08, 0.15], [0.02, 0.17], [0.02, 0.2], [0, 0.2]], -2.35, 0.985, 4.55, "enamel", 14)
mug(-1.95, 0.90, 4.45, "paint_maroon")
mug(-1.97, 0.90, 4.66)
box(1.6, 0.035, 0.24, -2.75, 1.60, 4.76, "bench_wood")
for i in range(9):
    can(-3.45 + i * 0.17 + rng.random() * 0.02, 1.62, 4.76, 0.055, 0.11 + 0.06 * (i % 3 == 0), ["cargo_red", "enamel", "olive", "cargo_blue", "brass"][i % 5])
box(0.02, 0.55, 1.0, -3.88, 1.6, 4.2, "steel")
collide(0.6, 1.0, 0.6, -1.35, 0.5, 4.58)
box(0.58, 0.96, 0.54, -1.35, 0.50, 4.62, "enamel")
box(0.57, 0.62, 0.03, -1.35, 0.34, 4.34, "enamel")
box(0.57, 0.26, 0.03, -1.35, 0.82, 4.34, "enamel")
box(0.03, 0.22, 0.04, -1.12, 0.48, 4.31, "chrome")
bottle(-1.48, 0.99, 4.60)
bottle(-1.36, 0.99, 4.66)
# The gym: a heavy bag on a chain and iron on the floor.
collide(0.5, 1.3, 0.5, 2.75, 1.05, 3.75)
for y in (2.05, 2.25, 2.45, 2.65, 2.85):
    box(0.025, 0.14, 0.025, 2.75, y, 3.75, "gunmetal")
lathe([[0, 0], [0.14, 0.01], [0.20, 0.08], [0.21, 1.08], [0.17, 1.20], [0.02, 1.24], [0, 1.24]], 2.75, 0.74, 3.75, "leather", 16)
for y in (0.98, 1.68):
    lathe([[0.212, 0], [0.222, 0], [0.222, 0.06], [0.212, 0.06]], 2.75, y, 3.75, "tape", 16)
for x, z in ((3.45, 4.35), (2.95, 4.55)):
    rod(x, 0.13, z, 0.34, 0.022, "chrome", "x")
    for dx in (-0.13, 0.13):
        rod(x + dx, 0.13, z, 0.06, 0.13, "iron", "x", 14)
box(1.0, 0.03, 1.7, 1.7, 0.02, 3.9, "rubber")

with open("data/tiles/safehouse.json", "w") as out:
    json.dump({"palette": palette, "tiles": {}}, out, indent=1)
    out.write("\n")
with open("data/maps/safehouse.json", "w") as out:
    head = {"tiles": "res://data/tiles/safehouse.json", "interiors": [[-4.2, -5.2, 4.2, 5.2]]}
    out.write(json.dumps(head, indent=1)[:-2] + ',\n "place": [\n')
    out.write(",\n".join("  " + json.dumps(entry) for entry in place))
    out.write("\n ]\n}\n")
print("%d entries" % len(place))
