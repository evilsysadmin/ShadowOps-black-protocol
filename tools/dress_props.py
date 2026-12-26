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


# Car paint. Metallic with no reflection probe just darkens the albedo, so these stay
# mostly diffuse; tools/vary_cars.py spreads the variants over the placed saloons.
PAINTS = {
    "carpaint": {"rgb": [0.22, 0.32, 0.5], "roughness": 0.3, "metallic": 0.1},
    "paint_cream": {"rgb": [0.66, 0.6, 0.46], "roughness": 0.3, "metallic": 0.1},
    "paint_maroon": {"rgb": [0.4, 0.07, 0.09], "roughness": 0.3, "metallic": 0.1},
    "paint_green": {"rgb": [0.09, 0.3, 0.17], "roughness": 0.3, "metallic": 0.1},
    "paint_grey": {"rgb": [0.42, 0.43, 0.45], "roughness": 0.3, "metallic": 0.1},
}
CAR_VARIANTS = {"sedan_b": "paint_cream", "sedan_c": "paint_maroon", "sedan_d": "paint_green", "sedan_e": "paint_grey"}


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



# --- vehicles -------------------------------------------------------------------

def wheel(x, z, radius=0.36, half=0.13, y=None):
    y = radius if y is None else y
    turn = [0, 0, 1.5708]
    side = -1 if x < 0 else 1
    tyre = [(radius * 0.6, -half), (radius * 0.93, -half), (radius, -half * 0.7), (radius, half * 0.7), (radius * 0.93, half), (radius * 0.6, half)]
    rim = [(0, side * half * 0.9), (radius * 0.58, side * half * 0.95), (radius * 0.6, side * half * 0.6), (0, side * half * 0.6)]
    out = [lathe(tyre, (x, y, z), "tyre", 14, turn=turn)]
    out.append(lathe([(0, -half * 0.9), (radius * 0.6, -half * 0.9), (radius * 0.6, half * 0.9), (0, half * 0.9)], (x, y, z), "chrome", 12, turn=turn))
    out.append(lathe([(0, side * half * 1.0), (radius * 0.22, side * half * 1.0), (radius * 0.12, side * half * 1.12), (0, side * half * 1.15)], (x, y, z), "iron", 8, turn=turn))
    return out


def car(length=4.3, cabin=1.14, width=1.9, paint="carpaint", cover=True):
    """A saloon, nose toward -z: lower body, sloped glass, roof, seams, bumpers, wheels.
    The solid footprint is unchanged (a hidden low_cover box)."""
    half = length / 2
    if cover:
        parts = [collider((width, 0.8, length), (0, 0.62, 0), paint, group="low_cover")]
    else:
        parts = [collider((width, 1.2, length), (0, 0.6, 0), paint)]
    parts.append(box((width, 0.5, length), (0, 0.62, 0), paint))
    parts.append(box((width + 0.03, 0.12, length + 0.05), (0, 0.42, 0), "tyre"))
    # glasshouse, set back from the nose by the length of the bonnet
    front = -half + 1.3
    rear = front + 0.5 + cabin
    parts.append(box((width - 0.12, 0.05, 0.62), (0, 1.05, front + 0.28), "glass", tilt_x=-0.65))
    parts.append(box((width - 0.12, 0.05, 0.62), (0, 1.05, rear - 0.24), "glass", tilt_x=0.65))
    parts.append(box((width - 0.2, 0.05, cabin), (0, 1.255, (front + 0.52 + rear - 0.48) / 2), paint))
    parts.append(box((width - 0.14, 0.34, cabin + 0.12), (0, 1.05, (front + 0.5 + rear - 0.5) / 2), "glass"))
    for z in (front + 0.5, rear - 0.5):
        for side in (-1, 1):
            parts.append(box((0.07, 0.4, 0.09), (side * (width / 2 - 0.1), 1.07, z), paint))
    mid = (front + rear) / 2
    for side in (-1, 1):
        parts.append(box((0.06, 0.36, 0.06), (side * (width / 2 - 0.08), 1.06, mid), paint))
        parts.append(box((0.02, 0.5, 0.012), (side * (width / 2 + 0.002), 0.64, mid + 0.05), "tyre"))
        parts.append(box((0.02, 0.5, 0.012), (side * (width / 2 + 0.002), 0.64, mid - 0.9), "tyre"))
        parts.append(box((0.1, 0.022, 0.022), (side * (width / 2 + 0.01), 0.88, mid - 0.15), "chrome"))
        parts.append(box((0.1, 0.022, 0.022), (side * (width / 2 + 0.01), 0.88, mid + 0.55), "chrome"))
        parts.append(box((0.12, 0.09, 0.15), (side * (width / 2 + 0.06), 1.0, front + 0.35), paint))
        parts.append(box((0.04, 0.1, length * 0.55), (side * (width / 2 + 0.005), 0.4, 0), "tyre"))
    # nose and tail
    parts.append(box((0.95, 0.2, 0.04), (0, 0.68, -half - 0.005), "tyre"))
    for k in (-0.3, 0, 0.3):
        parts.append(box((0.025, 0.17, 0.03), (k, 0.68, -half - 0.02), "chrome"))
    parts.append(box((width - 0.05, 0.1, 0.1), (0, 0.44, -half - 0.04), "chrome"))
    parts.append(box((width - 0.05, 0.1, 0.1), (0, 0.44, half + 0.04), "chrome"))
    parts.append(box((0.5, 0.13, 0.02), (0, 0.56, half + 0.012), "paper"))
    for x in (-0.62, 0.62):
        parts.append(box((0.34, 0.12, 0.03), (x, 0.7, -half - 0.01), "headlight", glow=True))
        parts.append(box((0.34, 0.1, 0.03), (x, 0.74, half + 0.01), "tail", glow=True))
    for x in (-0.93, 0.93):
        parts += wheel(x, -half + 0.72) + wheel(x, half - 0.72)
    return parts


def van():
    parts = [collider((2.2, 1.8, 5.2), (0, 1.0, 0), "carpaint", group="low_cover")]
    parts.append(box((2.2, 1.55, 5.2), (0, 1.07, 0), "carpaint"))
    parts.append(box((2.28, 0.14, 5.28), (0, 0.38, 0), "tyre"))
    parts.append(box((2.0, 0.06, 1.2), (0, 1.97, -1.5), "carpaint"))
    parts.append(box((2.0, 0.05, 0.9), (0, 1.62, -2.35), "glass", tilt_x=-0.9))
    parts.append(box((2.18, 0.45, 1.1), (0, 1.55, -1.55), "glass"))
    parts.append(box((2.1, 0.07, 3.6), (0, 1.88, 1.1), "steel"))
    for z in (-0.2, 1.1, 2.2):
        parts.append(box((2.0, 0.1, 0.1), (0, 1.94, z), "steel"))
    for side in (-1, 1):
        x = side * 1.105
        parts.append(box((0.02, 1.3, 0.014), (x, 1.1, -0.4), "tyre"))
        parts.append(box((0.02, 1.3, 0.014), (x, 1.1, 2.05), "tyre"))
        parts.append(box((0.02, 0.014, 1.65), (x, 1.75, 0.8), "tyre"))
        parts.append(box((0.1, 0.022, 0.022), (x, 1.1, -0.3), "chrome"))
        parts.append(box((0.16, 0.12, 0.2), (side * 1.2, 1.55, -2.2), "carpaint"))
    parts.append(box((0.03, 1.3, 0.014), (0, 1.1, 2.61), "tyre"))
    parts.append(box((2.2, 0.12, 0.14), (0, 0.5, -2.64), "chrome"))
    parts.append(box((2.2, 0.12, 0.14), (0, 0.5, 2.64), "chrome"))
    parts.append(box((0.7, 0.2, 0.03), (0, 0.78, -2.6), "tyre"))
    for x in (-0.7, 0.7):
        parts.append(box((0.4, 0.12, 0.03), (x, 0.8, -2.61), "headlight", glow=True))
        parts.append(box((0.4, 0.1, 0.03), (x, 0.85, 2.61), "tail", glow=True))
    for x in (-1.1, 1.1):
        parts += wheel(x, -1.7, 0.4, 0.14) + wheel(x, 1.7, 0.4, 0.14)
    return parts



# --- stock, containers and storage ------------------------------------------------

def pallet_boards(width, depth, y0=0.0):
    parts = []
    for z in (-depth / 2 + 0.06, 0, depth / 2 - 0.06):
        parts.append(box((width, 0.09, 0.1), (0, y0 + 0.055, z), "wood"))
    for z in (-depth / 2 + 0.07, 0, depth / 2 - 0.07):
        parts.append(box((width, 0.022, 0.14), (0, y0 + 0.011, z), "wood"))
    n = 5
    for i in range(n):
        z = -depth / 2 + 0.08 + i * (depth - 0.16) / (n - 1)
        parts.append(box((width, 0.024, 0.15), (0, y0 + 0.113, z), "wood"))
    return parts


def cardboard_crate():
    parts = [collider((1.1, 0.9, 1.1), (0, 0.45, 0), "cardboard", group="low_cover")]
    parts.append(box((1.1, 0.9, 1.1), (0, 0.45, 0), "cardboard"))
    parts.append(box((1.12, 0.02, 1.12), (0, 0.9, 0), "cardboard"))
    parts.append(box((0.12, 0.012, 1.12), (0, 0.905, 0), "paper"))
    for side in (-1, 1):
        parts.append(box((1.14, 0.1, 0.01), (0, 0.6, side * 0.556), "paper"))
        parts.append(box((0.012, 0.1, 1.14), (side * 0.556, 0.6, 0), "paper"))
    parts.append(box((0.32, 0.22, 0.012), (0.2, 0.38, 0.556), "ivory"))
    parts.append(box((0.16, 0.02, 0.014), (0.2, 0.44, 0.557), "dark"))
    parts.append(box((0.22, 0.02, 0.014), (0.2, 0.37, 0.557), "dark"))
    parts.append(box((0.06, 0.16, 0.012), (-0.35, 0.3, 0.556), "signal"))
    return parts


def wooden_crate():
    parts = [collider((1.1, 0.9, 1.1), (0, 0.45, 0), "wood", group="low_cover")]
    parts.append(box((1.0, 0.82, 1.0), (0, 0.45, 0), "dark"))
    for dx in (-0.5, 0.5):
        for dz in (-0.5, 0.5):
            parts.append(box((0.1, 0.9, 0.1), (dx, 0.45, dz), "wood"))
    for k in range(5):
        y = 0.1 + k * 0.175
        for side in (-1, 1):
            parts.append(box((1.0, 0.14, 0.03), (0, y, side * 0.535), "wood"))
            parts.append(box((0.03, 0.14, 1.0), (side * 0.535, y, 0), "wood"))
    for k in range(4):
        parts.append(box((0.2, 0.03, 1.1), (-0.4 + k * 0.265, 0.915, 0), "wood"))
    parts.append(box((1.14, 0.05, 0.1), (0, 0.45, 0.545), "iron"))
    parts.append(box((0.3, 0.2, 0.012), (0.2, 0.55, 0.56), "paper"))
    return parts


def barrel(x, z, band="dark"):
    body = [(0, 0), (0.2, 0), (0.22, 0.025), (0.235, 0.12), (0.25, 0.5), (0.235, 0.88), (0.22, 0.975), (0.2, 1.0), (0, 1.0)]
    out = [lathe(body, (x, 0, z), "rust", 14)]
    for y, r in ((0.13, 0.236), (0.5, 0.252), (0.87, 0.236)):
        out.append(lathe([(r, y - 0.025), (r, y + 0.025)], (x, 0, z), band, 14))
    out.append(lathe([(0, 1.0), (0.04, 1.0), (0.04, 1.02), (0, 1.02)], (x - 0.07, 0, z + 0.05), "dark", 8))
    return out


def barrel_trio():
    parts = [collider((1.2, 1.0, 0.6), (0, 0.5, 0), "rust")]
    parts += barrel(-0.27, -0.1, "container_dark") + barrel(0.27, -0.1, "container_dark") + barrel(0, 0.16, "hazard")
    return parts


def dumpster():
    parts = [collider((2.4, 1.15, 1.2), (0, 0.62, 0), "green", group="low_cover")]
    parts.append(box((2.4, 1.0, 1.2), (0, 0.62, 0), "green"))
    parts.append(box((2.46, 0.05, 1.26), (0, 1.13, 0), "iron"))
    for x in (-0.9, -0.45, 0, 0.45, 0.9):
        for side in (-1, 1):
            parts.append(box((0.07, 0.95, 0.03), (x, 0.62, side * 0.61), "iron"))
    for side in (-1, 1):
        parts.append(box((0.03, 0.9, 1.0), (side * 1.21, 0.62, 0), "iron"))
        parts.append(box((0.5, 0.1, 0.05), (side * 0.55, 0.3, 0.62), "dark"))
    parts.append(box((2.5, 0.06, 0.64), (0, 1.27, -0.32), "dark", tilt_x=0.05))
    parts.append(box((2.5, 0.06, 0.64), (0, 1.3, 0.32), "dark", tilt_x=-0.28))
    parts.append(box((0.6, 0.18, 0.012), (0.3, 0.7, 0.612), "rust"))
    parts.append(box((0.3, 0.1, 0.012), (-0.7, 0.45, 0.612), "paper"))
    for x in (-0.95, 0.95):
        for z in (-0.4, 0.4):
            parts.append(lathe([(0.0, -0.08), (0.08, -0.08), (0.08, 0.08), (0, 0.08)], (x, 0.1, z), "tyre", 10, turn=[0, 0, 1.5708]))
            parts.append(box((0.05, 0.12, 0.05), (x, 0.2, z), "iron"))
    return parts


def file_cabinet():
    parts = [collider((0.6, 1.35, 0.62), (0, 0.675, 0), "cabinet")]
    parts.append(box((0.6, 1.35, 0.6), (0, 0.675, 0), "cabinet"))
    for k, y in enumerate((0.27, 0.68, 1.09)):
        parts.append(box((0.54, 0.36, 0.025), (0, y, 0.305), "olive"))
        parts.append(box((0.22, 0.022, 0.04), (0, y + 0.1, 0.33), "chrome"))
        parts.append(box((0.12, 0.06, 0.012), (0, y + 0.02, 0.32), "paper"))
    parts.append(box((0.62, 0.03, 0.64), (0, 1.365, 0), "olive"))
    return parts


def shelving():
    parts = [collider((0.6, 2.4, 2.0), (0, 1.2, 0), "dark")]
    for z in (-0.98, -0.33, 0.33, 0.98):
        for x in (-0.27, 0.27):
            parts.append(box((0.05, 2.4, 0.05), (x, 1.2, z), "steel"))
    parts.append(box((0.02, 2.3, 2.0), (-0.3, 1.2, 0), "dark"))
    for y in (0.15, 0.5, 1.15, 1.8, 2.42):
        parts.append(box((0.62, 0.04, 2.02), (0, y, 0), "steel"))
    for y, z, w in [(0.68, -0.6, 0.42), (0.68, 0.45, 0.42), (1.33, 0.1, 0.42), (1.98, -0.5, 0.42), (1.98, 0.62, 0.42), (0.33, 0.3, 0.5), (1.33, -0.7, 0.3)]:
        parts.append(box((0.5, 0.3, w), (0.04, y, z), "cardboard"))
        parts.append(box((0.51, 0.04, w * 0.5), (0.04, y + 0.05, z), "paper"))
    return parts


def pallet():
    parts = [collider((1.2, 0.14, 1.2), (0, 0.07, 0), "wood", group="low_cover"), collider((1.0, 1.1, 1.0), (0, 0.69, 0), "cardboard")]
    parts += pallet_boards(1.2, 1.2)
    for dx in (-0.25, 0.25):
        parts.append(box((0.48, 0.5, 0.96), (dx, 0.4, 0), "cardboard"))
        parts.append(box((0.48, 0.5, 0.96), (dx, 0.92, 0), "cardboard"))
        parts.append(box((0.1, 0.02, 0.98), (dx, 1.18, 0), "paper"))
    parts.append(box((1.02, 0.06, 0.1), (0, 0.66, 0.0), "paper"))
    return parts


def pallet_stack():
    parts = [collider((1.2, 1.3, 1.0), (0, 0.65, 0), "cardboard")]
    parts += pallet_boards(1.25, 1.0)
    for k, y in enumerate((0.38, 0.8, 1.22)):
        parts.append(box((1.15, 0.4, 0.96), (0, y, 0), "cardboard"))
        parts.append(box((0.1, 0.4, 0.98), (0, y, 0), "paper"))
    parts.append(box((1.22, 0.02, 1.02), (0, 1.43, 0), "paper"))
    return parts


def extinguisher():
    return [
        lathe([(0, 0.1), (0.07, 0.1), (0.09, 0.14), (0.09, 0.5), (0.07, 0.58), (0.035, 0.62), (0, 0.62)], (0, 0, 0), "signal", 12),
        lathe([(0.035, 0.62), (0.035, 0.7), (0.05, 0.72), (0.05, 0.74), (0, 0.74)], (0, 0, 0), "chrome", 8),
        box((0.14, 0.03, 0.03), (0.05, 0.71, 0), "iron"),
        box((0.025, 0.22, 0.025), (0.08, 0.5, 0.0), "iron"),
        box((0.02, 0.1, 0.19), (0, 0.45, 0), "ivory"),
        box((0.19, 0.03, 0.03), (0, 0.43, 0), "iron"),
    ]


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
        "sedan": car,
        "van": van,
        "crate_stack": cardboard_crate,
        "dumpster": dumpster,
        "file_cabinet": file_cabinet,
        "shelving": shelving,
        "pallet": pallet,
        "extinguisher": extinguisher,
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
        "sedan": car,
        "van": van,
        "crate_stack": cardboard_crate,
        "dumpster": dumpster,
        "file_cabinet": file_cabinet,
        "shelving": shelving,
        "extinguisher": extinguisher,
        "limo": lambda: car(5.6, 1.9, 1.96, "night", cover=False),
        "bar_stool": lambda: stool(0, 0) + [collider((0.4, 0.7, 0.4), (0, 0.35, 0), "cushion")],
    },
    "docks": {
        "lamp_post": lamp_post,
        "pier_lamp": pier_lamp,
        "bollard": bollard,
        "table": workbench_table,
        "crate_stack": wooden_crate,
        "barrel_trio": barrel_trio,
        "pallet_stack": pallet_stack,
        "dumpster": dumpster,
        "file_cabinet": file_cabinet,
        "shelving": shelving,
        "extinguisher": extinguisher,
        "office_desk": office_desk,
        "sedan": car,
    },
}


def main():
    for library, recipes in RECIPES.items():
        path = os.path.join(ROOT, library + ".json")
        data = json.load(open(path))
        for key, value in NEW_COLORS.items():
            data["palette"].setdefault(key, value)
        data["palette"].update(PAINTS)
        if "sedan" in recipes:
            for variant, paint in CAR_VARIANTS.items():
                recipes[variant] = lambda paint=paint: car(paint=paint)
                data["tiles"].setdefault(variant, [])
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
