#!/usr/bin/env python3
"""Rebuilds the furniture and fixture tiles with real shapes (turned lathe pieces,
bevelled rails, proper chairs) in data/tiles/*.json. Idempotent: every tile named
here is rewritten from scratch, so edit a recipe and run it again.

Gameplay stays put: each tile keeps its original solid footprint (same size, same
"group") but that box is now hidden; the visible furniture is render-only art on top.
"""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "data", "tiles")

NEW_COLORS = {
    "iron": {"rgb": [0.07, 0.075, 0.085], "roughness": 0.45, "metallic": 0.5},
    "leather": {"rgb": [0.07, 0.036, 0.03], "roughness": 0.5},
    "chrome": {"rgb": [0.6, 0.62, 0.64], "roughness": 0.22, "metallic": 0.9},
    "candle": [0.85, 0.8, 0.68],
}


def r(v):
    return round(v, 4)


def box(size, at, color, **kw):
    part = {"box": [r(v) for v in size], "at": [r(v) for v in at], "color": color}
    if kw.pop("solid", False):
        part.update(kw)
    else:
        part["art"] = True
        part.update(kw)
    return part


def collider(size, at, color, **kw):
    """The tile's original solid footprint, kept for collision and cover, but not drawn."""
    part = {"box": [r(v) for v in size], "at": [r(v) for v in at], "color": color, "hidden": True}
    part.update(kw)
    return part


def lathe(profile, at, color, segments=14, **kw):
    part = {"lathe": [[r(a), r(b)] for a, b in profile], "at": [r(v) for v in at], "color": color, "art": True}
    if segments != 14:
        part["segments"] = segments
    part.update(kw)
    return part


def lamp(range_, energy, at, color, pool=False):
    data = {"range": range_, "energy": energy}
    if pool:
        data["pool"] = True
    return {"lamp": data, "at": list(at), "color": color}


def chips(x, z, y, color, count):
    return [lathe([(0, 0), (0.036, 0), (0.036, 0.012), (0, 0.012)], (x, y + i * 0.012, z), color, 10) for i in range(count)]


# --- seating ---------------------------------------------------------------

def dining_chair(cx, direction, cushion="wine", frame="wood"):
    """A dining chair centred on cx, back toward `direction` (+1 / -1 along x)."""
    parts = [collider((0.4, 0.41, 0.4), (cx, 0.205, 0), frame)]
    parts.append(box((0.46, 0.07, 0.46), (cx, 0.45, 0), cushion))
    for dx in (-0.19, 0.19):
        for dz in (-0.19, 0.19):
            parts.append(box((0.045, 0.43, 0.045), (cx + dx, 0.215, dz), frame))
    back_x = cx + direction * 0.22
    for dz in (-0.2, 0.2):
        parts.append(box((0.045, 0.52, 0.045), (back_x, 0.74, dz), frame))
    parts.append(box((0.05, 0.1, 0.46), (back_x, 0.98, 0), frame))
    for dz in (-0.1, 0.0, 0.1):
        parts.append(box((0.025, 0.34, 0.03), (back_x, 0.78, dz), frame))
    return parts


def stool(at_x, at_z, y0=0.0):
    """A bar stool: chrome column on a weighted foot, footrest ring, round cushion."""
    return [
        lathe([(0, y0), (0.21, y0), (0.21, y0 + 0.022), (0.07, y0 + 0.06), (0.032, y0 + 0.12), (0.032, y0 + 0.6), (0, y0 + 0.6)], (at_x, 0, at_z), "chrome", 12),
        lathe([(0.17, y0 + 0.27), (0.19, y0 + 0.285), (0.17, y0 + 0.3), (0.15, y0 + 0.285), (0.17, y0 + 0.27)], (at_x, 0, at_z), "chrome", 12),
        lathe([(0, y0 + 0.6), (0.17, y0 + 0.6), (0.2, y0 + 0.62), (0.21, y0 + 0.66), (0.19, y0 + 0.7), (0.1, y0 + 0.72), (0, y0 + 0.72)], (at_x, 0, at_z), "leather", 14),
    ]


def office_chair(at, back_dir_z=-1):
    x, _, z = at
    return [
        collider((0.7, 0.5, 0.7), (x, 0.25, z), "dark"),
        lathe([(0, 0), (0.3, 0), (0.3, 0.03), (0.06, 0.07), (0.035, 0.12), (0.035, 0.42), (0, 0.42)], (x, 0, z), "iron", 10),
        box((0.5, 0.09, 0.48), (x, 0.47, z), "leather"),
        box((0.48, 0.58, 0.09), (x, 0.88, z + back_dir_z * 0.27), "leather"),
        box((0.05, 0.34, 0.05), (x, 0.62, z + back_dir_z * 0.25), "iron"),
        box((0.06, 0.05, 0.34), (x - 0.27, 0.62, z), "iron"),
        box((0.06, 0.05, 0.34), (x + 0.27, 0.62, z), "iron"),
    ]


# --- lamps -----------------------------------------------------------------

LAMP_SHAFT = [
    (0, 0), (0.2, 0), (0.2, 0.07), (0.15, 0.11), (0.15, 0.28), (0.105, 0.33), (0.08, 0.46), (0.056, 0.5),
    (0.056, 0.95), (0.085, 0.98), (0.085, 1.03), (0.056, 1.06), (0.056, 2.95), (0.09, 2.99), (0.09, 3.08),
    (0.24, 3.1), (0.24, 3.13), (0, 3.13),
]


def lamp_post(shaft_color="iron", lens_color="warm", energy=2.6, reach=5.5):
    parts = [collider((0.16, 3.4, 0.16), (0, 1.7, 0), "dark")]
    parts.append(lathe(LAMP_SHAFT, (0, 0, 0), shaft_color, 14))
    # the lantern: a glowing glass body in a four-post cage under a pitched cap
    parts.append(box((0.3, 0.34, 0.3), (0, 3.31, 0), lens_color, glow=True))
    for dx in (-0.16, 0.16):
        for dz in (-0.16, 0.16):
            parts.append(box((0.03, 0.4, 0.03), (dx, 3.32, dz), shaft_color))
    parts.append(lathe([(0.0, 3.5), (0.27, 3.5), (0.27, 3.54), (0.2, 3.58), (0.06, 3.68), (0.025, 3.7), (0.0, 3.76)], (0, 0, 0), shaft_color, 8))
    parts.append(lamp(reach, energy, (0, 3.0, 0), "warm", pool=True))
    return parts


def forecourt_lamp():
    shaft = [
        (0, 0), (0.24, 0), (0.24, 0.1), (0.16, 0.16), (0.16, 0.4), (0.09, 0.46), (0.07, 0.6), (0.07, 3.8),
        (0.11, 3.86), (0.11, 3.95), (0.07, 4.0), (0.07, 4.1), (0.16, 4.14), (0, 4.14),
    ]
    globe = [(0, 4.14), (0.12, 4.16), (0.2, 4.28), (0.23, 4.45), (0.2, 4.62), (0.12, 4.72), (0.04, 4.76), (0, 4.77)]
    return [
        collider((0.14, 4.2, 0.14), (0, 2.1, 0), "gold"),
        lathe(shaft, (0, 0, 0), "gold", 14),
        lathe(globe, (0, 0, 0), "spotlight", 14, glow=True),
        lamp(8.0, 1.7, (0, 4.2, 0), "warm", pool=True),
    ]


def pier_lamp():
    pole = [(0, 0), (0.2, 0), (0.2, 0.2), (0.12, 0.28), (0.1, 0.6), (0.06, 4.35), (0, 4.4)]
    return [
        collider((0.14, 4.4, 0.14), (0, 2.2, 0), "dark"),
        lathe(pole, (0, 0, 0), "iron", 10),
        box((0.9, 0.08, 0.1), (0.3, 4.36, 0), "iron"),
        box((0.4, 0.05, 0.05), (0.18, 4.17, 0), "iron"),
        box((0.62, 0.14, 0.3), (0.55, 4.4, 0), "iron"),
        box((0.54, 0.05, 0.24), (0.55, 4.33, 0), "sodium", glow=True),
        box((0.66, 0.03, 0.34), (0.55, 4.49, 0), "dark"),
        lamp(7.0, 2.4, (0.55, 4.0, 0), "sodium", pool=True),
    ]


def bollard():
    return [
        collider((0.34, 0.5, 0.34), (0, 0.25, 0), "dark"),
        lathe([(0, 0), (0.2, 0), (0.2, 0.04), (0.17, 0.06), (0.17, 0.46), (0.2, 0.48), (0.2, 0.52), (0.16, 0.57), (0.08, 0.6), (0, 0.61)], (0, 0, 0), "iron", 12),
        lathe([(0.206, 0.465), (0.206, 0.515)], (0, 0, 0), "hazard", 12),
        lathe([(0.176, 0.3), (0.176, 0.4)], (0, 0, 0), "hazard", 12),
    ]


def pendant():
    dome = [(0, 3.34), (0.2, 3.34), (0.27, 3.37), (0.3, 3.42), (0.26, 3.5), (0.12, 3.56), (0.03, 3.58), (0.03, 4.2), (0.015, 4.2), (0.015, 3.58), (0, 3.58)]
    return [
        lathe(dome[:8] + [(0, 3.58)], (0, 0, 0), "brass", 12),
        box((0.02, 0.7, 0.02), (0, 3.93, 0), "brass"),
        box((0.34, 0.03, 0.34), (0, 3.345, 0), "warm", glow=True),
    ]


def chandelier():
    parts = [
        box((0.03, 0.7, 0.03), (0, 3.6, 0), "gold"),
        lathe([(0, 2.95), (0.08, 3.0), (0.2, 3.08), (0.12, 3.16), (0.1, 3.22), (0.18, 3.3), (0.1, 3.4), (0.03, 3.45), (0, 3.45)], (0, 0, 0), "gold", 12),
        box((1.7, 0.05, 0.1), (0, 3.2, 0), "gold"),
        box((0.1, 0.05, 1.7), (0, 3.2, 0), "gold"),
    ]
    for x, z in [(0.8, 0), (-0.8, 0), (0, 0.8), (0, -0.8), (0.4, 0.4), (-0.4, -0.4), (0.4, -0.4), (-0.4, 0.4)]:
        parts.append(lathe([(0, 3.18), (0.05, 3.2), (0.035, 3.26), (0.03, 3.3), (0.05, 3.33), (0, 3.33)], (x, 0, z), "gold", 8))
        parts.append(lathe([(0, 3.33), (0.017, 3.33), (0.017, 3.47), (0, 3.47)], (x, 0, z), "candle", 6))
        parts.append(lathe([(0, 3.47), (0.014, 3.49), (0.008, 3.55), (0, 3.58)], (x, 0, z), "spotlight", 6, glow=True))
    parts.append(lamp(8.0, 2.2, (0, 3.0, 0), "warm"))
    return parts


# --- tables ----------------------------------------------------------------

def dining_table():
    parts = [
        collider((0.14, 0.7, 0.14), (0, 0.35, 0), "brass"),
        box((1.34, 0.045, 1.04), (0, 0.745, 0), "linen"),
        box((1.38, 0.22, 1.08), (0, 0.62, 0), "linen"),
        lathe([(0, 0), (0.28, 0), (0.28, 0.03), (0.08, 0.08), (0.05, 0.3), (0, 0.3)], (0, 0, 0), "brass", 10),
        lathe([(0, 0.83), (0.028, 0.83), (0.028, 0.9), (0.02, 0.96), (0.036, 1.0), (0, 1.0)], (0, 0, 0), "brass", 8),
        lathe([(0, 0.97), (0.012, 0.97), (0.012, 1.0), (0.006, 1.04), (0, 1.05)], (0, 0, 0), "warm", 6, glow=True),
        box((0.26, 0.014, 0.26), (-0.36, 0.77, 0), "ivory"),
        box((0.26, 0.014, 0.26), (0.36, 0.77, 0), "ivory"),
        lathe([(0, 0.775), (0.07, 0.775), (0.075, 0.79), (0.07, 0.8), (0, 0.8)], (-0.36, 0, 0), "ivory", 10),
        lathe([(0, 0.775), (0.07, 0.775), (0.075, 0.79), (0.07, 0.8), (0, 0.8)], (0.36, 0, 0), "ivory", 10),
    ]
    parts += dining_chair(-0.88, -1) + dining_chair(0.88, 1)
    return parts


def coffee_table():
    parts = [collider((0.85, 0.44, 1.15), (0, 0.22, 0), "wood"), collider((1.0, 0.08, 1.3), (0, 0.47, 0), "stone")]
    parts.append(box((1.0, 0.06, 1.3), (0, 0.47, 0), "marble"))
    parts.append(box((0.88, 0.05, 1.18), (0, 0.425, 0), "walnut"))
    for dx in (-0.4, 0.4):
        for dz in (-0.55, 0.55):
            parts.append(lathe([(0, 0), (0.03, 0), (0.026, 0.1), (0.04, 0.2), (0.04, 0.43), (0, 0.43)], (dx, 0, dz), "brass", 8))
    parts.append(box((0.88, 0.03, 1.18), (0, 0.15, 0), "walnut"))
    parts.append(box((0.32, 0.03, 0.24), (0, 0.515, 0.1), "paper", solid=False))
    parts.append(box((0.29, 0.025, 0.23), (-0.02, 0.538, -0.3), "ivory"))
    return parts


def office_desk():
    parts = [
        collider((2.2, 0.78, 1.0), (0, 0.39, 0), "wood"),
        box((2.36, 0.07, 1.12), (0, 0.815, 0), "walnut"),
        box((2.2, 0.05, 1.0), (0, 0.745, 0), "wood"),
        box((0.6, 0.012, 0.45), (0, 0.857, 0.1), "leather"),
        box((0.64, 0.016, 0.49), (0, 0.852, 0.1), "gold"),
    ]
    # two drawer pedestals with brass pulls, a modesty panel at the back
    for side in (-1, 1):
        x = side * 0.78
        parts.append(box((0.6, 0.7, 0.96), (x, 0.35, 0), "walnut"))
        for k, y in enumerate((0.12, 0.34, 0.58)):
            parts.append(box((0.52, 0.2 if k else 0.18, 0.02), (x, y, 0.49), "wood"))
            parts.append(box((0.14, 0.02, 0.025), (x, y + 0.03, 0.51), "brass"))
    parts.append(box((0.9, 0.5, 0.03), (0, 0.45, -0.46), "walnut"))
    # banker's lamp: brass stem, green shade, lit
    parts += [
        lathe([(0, 0.85), (0.09, 0.85), (0.09, 0.87), (0.02, 0.9), (0.02, 1.02), (0, 1.02)], (0.8, 0, -0.2), "brass", 10),
        lathe([(0.02, 1.02), (0.05, 1.05), (0.15, 1.0), (0.18, 0.96), (0.14, 0.96), (0.02, 1.02)], (0.8, 0, -0.2), "green", 12),
        lathe([(0, 0.97), (0.12, 0.96), (0.14, 0.965), (0, 0.97)], (0.8, 0, -0.2), "warm", 10, glow=True),
        box((0.5, 0.34, 0.05), (-0.65, 1.12, -0.15), "dark"),
        box((0.44, 0.28, 0.012), (-0.65, 1.12, -0.12), "screen", glow=True),
        box((0.1, 0.2, 0.08), (-0.65, 0.95, -0.16), "dark"),
    ]
    parts += office_chair((0, 0, -1.05))
    return parts


def workbench_table():
    """Docks 'table': a plank-top trestle table; still a solid block for cover."""
    return [
        collider((1.8, 0.9, 0.9), (0, 0.45, 0), "wood"),
        box((1.9, 0.06, 1.0), (0, 0.93, 0), "wood"),
        box((1.5, 0.06, 0.08), (0, 0.82, 0.46), "dark"),
        box((1.5, 0.06, 0.08), (0, 0.82, -0.46), "dark"),
        box((0.1, 0.84, 0.82), (-0.86, 0.42, 0), "wood"),
        box((0.1, 0.84, 0.82), (0.86, 0.42, 0), "wood"),
        box((1.62, 0.04, 0.86), (0, 0.5, 0), "wood"),
        box((1.6, 0.012, 0.68), (0, 0.968, 0), "paper"),
        lathe([(0, 0.96), (0.1, 0.96), (0.1, 0.99), (0.06, 1.03), (0, 1.03)], (-0.65, 0, 0.1), "iron", 10),
    ]


def bench():
    parts = [collider((1.8, 0.08, 0.5), (0, 0.48, 0), "wood", group="low_cover")]
    parts += [box((1.84, 0.05, 0.52), (0, 0.5, 0), "wood")]
    for i in range(5):
        parts.append(box((1.76, 0.07, 0.03), (0, 0.6 + i * 0.1, -0.22), "wood"))
    for x in (-0.82, 0.82):
        parts.append(box((0.06, 0.48, 0.46), (x, 0.24, 0), "iron"))
        parts.append(box((0.06, 0.55, 0.05), (x, 0.78, -0.22), "iron"))
    return parts


def skirt(width, depth, color="mahogany", top=0.78, foot=0.1):
    """The visible cabinet of a gaming table: body, recessed gold-lined panels, plinth."""
    parts = [
        box((width, top - foot, depth), (0, foot + (top - foot) / 2, 0), color),
        box((width + 0.04, foot, depth + 0.04), (0, foot / 2, 0), "walnut"),
        box((width + 0.04, 0.045, depth + 0.04), (0, top - 0.02, 0), "walnut"),
    ]
    for side in (-1, 1):
        z = side * (depth / 2 + 0.004)
        parts.append(box((width - 0.3, 0.46, 0.012), (0, 0.42, z), "walnut"))
        parts.append(box((width - 0.4, 0.34, 0.016), (0, 0.42, z + side * 0.004), color))
        parts.append(box((width - 0.3, 0.008, 0.018), (0, 0.66, z + side * 0.005), "gold"))
    return parts


# --- the casino's gaming tables -------------------------------------------------

def padded_rail(length_x, length_z, y, color="leather", width=0.14, height=0.07, open_side=None):
    """A padded rail round a rectangular felt, with a brass stud line along the top."""
    parts = []
    sides = [(0, length_z / 2 + width / 2 - 0.02, length_x + 0.1, width, "z+"), (0, -(length_z / 2 + width / 2 - 0.02), length_x + 0.1, width, "z-")]
    for x, z, sx, sz, tag in sides:
        if tag == open_side:
            continue
        parts.append(box((sx, height, sz), (x, y, z), color))
        parts.append(box((sx - 0.1, 0.008, 0.012), (x, y + height / 2 + 0.002, z), "gold"))
    for sx in (-1, 1):
        parts.append(box((width, height, length_z + width * 2 - 0.04), (sx * (length_x / 2 + width / 2 + 0.03), y, 0), color))
    return parts


def blackjack():
    parts = [
        collider((2.3, 0.8, 1.2), (0, 0.4, 0), "mahogany", group="low_cover"),
        *skirt(2.3, 1.2),
        box((2.0, 0.03, 0.97), (0, 0.815, 0.04), "felt"),
        box((1.8, 0.004, 0.02), (0, 0.834, 0.18), "gold"),
        box((0.34, 0.004, 0.18), (-0.1, 0.834, -0.05), "paper"),
    ]
    parts += padded_rail(2.0, 0.97, 0.835, open_side="z-")
    # dealer's side: chip tray in steel with a brass lip
    parts += [box((1.2, 0.04, 0.14), (0, 0.835, -0.57), "chrome"), box((1.2, 0.012, 0.03), (0, 0.858, -0.5), "gold")]
    for k, color in enumerate(["chip_red", "chip_blue", "chip_black", "chip_white", "chip_red"]):
        parts += chips(-0.46 + k * 0.23, -0.57, 0.855, color, 3 + (k % 3))
    parts += chips(-0.5, 0.1, 0.834, "chip_red", 4)
    parts += chips(-0.35, 0.12, 0.834, "chip_black", 3)
    parts += chips(0.4, 0.1, 0.834, "chip_white", 5)
    parts += chips(0.55, 0.14, 0.834, "chip_blue", 3)
    parts.append(box((0.14, 0.04, 0.2), (0.9, 0.84, -0.3), "paper"))
    parts += stool(0, -1.05)
    return parts


def roulette():
    parts = [
        collider((2.8, 0.8, 1.2), (0, 0.4, 0), "mahogany", group="low_cover"),
        *skirt(2.8, 1.2),
        box((1.5, 0.03, 1.0), (0.55, 0.815, 0), "felt"),
        box((0.04, 0.005, 0.9), (0.1, 0.832, 0), "paper"),
        box((1.4, 0.005, 0.03), (0.55, 0.832, 0.25), "paper"),
        box((1.4, 0.005, 0.03), (0.55, 0.832, -0.25), "paper"),
        box((1.5, 0.003, 0.02), (0.55, 0.834, 0.0), "gold"),
    ]
    parts += padded_rail(2.7, 1.0, 0.835)
    # the wheel: a walnut bowl, a gold track, a spinning cone with a brass finial
    parts += [
        lathe([(0, 0.815), (0.5, 0.815), (0.5, 0.86), (0.47, 0.875), (0.4, 0.85), (0.34, 0.835), (0, 0.835)], (-0.85, 0, 0), "walnut", 20),
        lathe([(0.34, 0.836), (0.4, 0.851), (0.4, 0.858), (0.34, 0.844)], (-0.85, 0, 0), "gold", 20),
        lathe([(0.0, 0.836), (0.33, 0.838), (0.3, 0.846), (0.2, 0.858), (0.1, 0.87), (0.05, 0.92), (0.04, 0.96), (0.1, 0.99), (0.03, 1.02), (0, 1.03)], (-0.85, 0, 0), "mahogany", 20),
        lathe([(0.08, 0.99), (0.09, 1.0), (0.03, 1.03), (0, 1.04)], (-0.85, 0, 0), "gold", 10),
        box((0.03, 0.03, 0.03), (-0.85, 0.86, 0.3), "chip_white"),
    ]
    parts += chips(0.2, 0.3, 0.834, "chip_red", 4)
    parts += chips(0.7, -0.3, 0.834, "chip_black", 3)
    parts += chips(1.0, 0.25, 0.834, "chip_blue", 4)
    return parts


def poker_table():
    parts = [
        collider((1.9, 0.78, 1.9), (0, 0.39, 0), "mahogany", group="low_cover"),
        *skirt(1.9, 1.9),
        box((1.7, 0.03, 1.7), (0, 0.795, 0), "felt_blue"),
        lathe([(0, 0.808), (0.45, 0.808), (0.45, 0.812), (0, 0.812)], (0, 0, 0), "gold", 24),
    ]
    parts += padded_rail(1.7, 1.7, 0.815)
    parts.append(box((2.02, 0.07, 0.14), (0, 0.815, 0.93), "leather"))
    parts.append(box((2.02, 0.07, 0.14), (0, 0.815, -0.93), "leather"))
    parts += chips(0.1, 0.1, 0.812, "chip_black", 3)
    parts += chips(-0.1, -0.05, 0.812, "chip_red", 4)
    parts += chips(0.0, 0.12, 0.812, "chip_white", 2)
    return parts


def counting_table():
    parts = [
        collider((2.4, 0.85, 1.0), (0, 0.425, 0), "walnut", group="low_cover"),
        box((2.5, 0.05, 1.1), (0, 0.875, 0), "mahogany"),
        *skirt(2.4, 1.0, "walnut", top=0.85),
        box((0.9, 0.012, 0.5), (0.2, 0.904, 0.1), "leather"),
    ]
    for x, y, z, h in [(-0.7, 0.96, 0, 0.12), (-0.7, 1.0, 0.3, 0.18), (0.0, 0.95, -0.15, 0.1), (0.55, 1.02, 0.2, 0.22)]:
        parts.append(box((0.42, h, 0.2), (x, y, z), "money"))
        parts.append(box((0.43, 0.012, 0.06), (x, y, z), "paper"))
    parts += [
        box((0.5, 0.28, 0.35), (0.95, 1.04, -0.1), "dark"),
        box((0.4, 0.02, 0.2), (0.95, 1.1, -0.02), "phosphor", glow=True),
        box((0.2, 0.02, 0.3), (0.2, 0.9, 0.3), "paper"),
    ]
    return parts


RECIPES = {
    "interior": {
        "lamp_post": lamp_post,
        "dining_table": dining_table,
        "coffee_table": coffee_table,
        "office_desk": office_desk,
        "bench": bench,
    },
    "casino": {
        "lamp_post": lamp_post,
        "forecourt_lamp": forecourt_lamp,
        "coffee_table": coffee_table,
        "office_desk": office_desk,
        "pendant": pendant,
        "chandelier": chandelier,
        "blackjack": blackjack,
        "roulette": roulette,
        "poker_table": poker_table,
        "counting_table": counting_table,
        "bar_stool": lambda: stool(0, 0) + [collider((0.4, 0.7, 0.4), (0, 0.35, 0), "cushion")],
    },
    "docks": {
        "lamp_post": lamp_post,
        "pier_lamp": pier_lamp,
        "bollard": bollard,
        "table": workbench_table,
        "office_desk": office_desk,
    },
}


def main():
    for library, recipes in RECIPES.items():
        path = os.path.join(ROOT, library + ".json")
        data = json.load(open(path))
        for key, value in NEW_COLORS.items():
            data["palette"].setdefault(key, value)
        for name, build in recipes.items():
            fallback = {"marble": "stone", "green": "olive", "ivory": "linen", "leather": "dark"}
            if name not in data["tiles"]:
                print("skipping", library, name, "(not in this library)")
                continue
            parts = build()
            for part in parts:
                if part.get("color") not in data["palette"]:
                    part["color"] = fallback.get(part["color"], "dark")
            data["tiles"][name] = parts
        with open(path, "w") as out:
            out.write(json.dumps(data, indent="\t", ensure_ascii=False) + "\n")
        print("wrote", library, sorted(recipes))


if __name__ == "__main__":
    main()
