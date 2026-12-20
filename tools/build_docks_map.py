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


# Ground ----------------------------------------------------------------------
# The pier is x -26..26, z -14.6 (quay edge) .. 16 (street fence); water beyond the edge.
slab(-26, 26, -14.6, 16, "quay")
slab(-26, 26, 16, 22, "asphalt")
place.append(b(90, 0.2, 40, 0, -1.0, -34.6, "water", art=True))
# Painted lanes and the quay's yellow edge line.
art(52, 0.012, 0.18, 0, 0.007, -13.4, "hazard")
for x in (-21.0, -15.0, -9.0, -3.0, 3.0, 9.0, 15.0, 21.0):
    art(2.2, 0.012, 0.12, x, 0.007, 14.2, "quay_edge")

# Edges -----------------------------------------------------------------------
# Quay rail, and the hoarding that closes the yard on three sides.
place.append(b(52, 1.1, 0.2, 0, 0.55, -14.7, "quay_edge"))
art(52, 0.1, 0.22, 0, 1.15, -14.7, "hazard")
wall(-26, -14.6, -26, 16, "fence", height=2.8, thickness=0.25)
wall(26, -14.6, 26, 16, "fence", height=2.8, thickness=0.25)
wall(-26, 16, 26, 16, "fence", doors=[(-21.0, 2.8)], height=2.8, thickness=0.25)
sign("PIER NINE", -21.0, 3.2, 16.2, 56)
sign("PIER NINE", -21.0, 3.2, 15.8, 56, turn=[0, math.pi, 0])

# Harbour office: x -20..-10, z -14.6..-6.5. South door (locked) and a quay door.
slab(-20, -10, -14.6, -6.5, "wood")
wall(-20, -14.6, -10, -14.6, "brick", height=3.2)
wall(-20, -14.6, -20, -6.5, "brick", height=3.2)
wall(-10, -14.6, -10, -6.5, "brick", doors=[(-10.0, 1.4)], height=3.2)
wall(-20, -6.5, -10, -6.5, "brick", doors=[(-15.0, 1.6)], height=3.2)
art(10.6, 0.2, 8.4, -15, 3.3, -10.55, "dark")
sign("HARBOUR OFFICE", -15.0, 3.0, -6.2, 40)
lamp(-15.0, 3.0, -5.0, 5.0, 1.2, "warm")
put("office_desk", -16.5, -12.9)
put("file_cabinet", -19.3, -9.0)
put("file_cabinet", -19.3, -10.2)
put("bookcase", -19.4, -13.7)
put("file_cabinet", -10.8, -8.0)
art(0.7, 0.5, 0.05, -14.0, 1.8, -14.4, "paper")
lamp(-15.0, 2.9, -10.6, 5.5, 1.5, "warm")

# Warehouse: x 8..22, z -11..1. Roller door south, side door west.
slab(8, 22, -11, 1, "concrete")
wall(8, -11, 22, -11, "corrugated_blue", height=5.0)
wall(22, -11, 22, 1, "corrugated_blue", height=5.0)
wall(8, -11, 8, 1, "corrugated_blue", doors=[(-3.0, 1.6)], height=5.0)
wall(8, 1, 22, 1, "corrugated_blue", doors=[(15.0, 4.0)], height=5.0)
art(14.6, 0.2, 12.6, 15, 5.1, -5, "dark")
sign("CARGO", 15.0, 4.3, 1.3, 64)
put("pallet_stack", 10.2, -9.4)
put("pallet_stack", 11.6, -9.4)
put("pallet_stack", 20.4, -9.4)
put("pallet_stack", 20.4, -7.9)
put("shelving", 15.0, -10.3)
put("crate_stack", 20.2, 0.0)
put("forklift", 11.5, -5.0)
put("barrel_trio", 17.2, -6.0)
put("box_pile", 12.7, -9.8)
lamp(13.0, 4.4, -4.0, 8.0, 1.5, "light_cold")
lamp(18.5, 4.4, -4.0, 8.0, 1.5, "light_cold")

# Containers: two rows with a 3 m alley between them, a wide lane through the middle.
STACKS = []
for x, z, color, stacked, upper in [
    (-19.0, 8.6, "red", True, "blue"), (-11.2, 8.6, "blue", False, ""), (-3.4, 8.6, "green", True, "yellow"),
    (9.0, 8.6, "grey", False, ""), (16.8, 8.6, "red", True, "green"),
    (-17.5, 3.2, "green", False, ""), (-9.7, 3.2, "yellow", True, "grey"), (-1.9, 3.2, "blue", False, ""),
]:
    put(f"container_x_{color}", x, z)
    if stacked:
        put(f"container_x_{upper}", x, z, y=2.6)
# Two stood across the quay lane, to make a dogleg in front of the crane.
put("container_z_red", 20.0, 6.2)
put("container_z_yellow", -23.0, -3.0)
put("container_z_blue", 6.2, -7.0)

# Yard clutter: kept to the edges, so the alleys stay open.
for x, z in [(-24.4, 13.3), (24.2, 13.3), (24.4, 1.5), (-24.4, 5.6)]:
    put("crate_stack", x, z)
put("dumpster", -24.0, 9.6)
put("sedan", 4.0, 13.6)
put("push_cart", 14.0, 13.2)
put("pallet_stack", -13.4, -1.6)
put("pallet_stack", -12.0, -1.6)
put("barrel_trio", -22.0, 1.2)
put("pallet_stack", 2.4, 6.8)
put("forklift", -6.0, -3.6)

# Crane over the quay: legs hold the lane, the gantry and cab are overhead.
for x, z in [(-3.0, -13.7), (5.0, -13.7), (-3.0, -9.3), (5.0, -9.3)]:
    place.append(b(0.8, 6.2, 0.8, x, 3.1, z, "crane"))
art(9.2, 0.7, 0.7, 1.0, 6.45, -13.7, "crane")
art(9.2, 0.7, 0.7, 1.0, 6.45, -9.3, "crane")
art(0.7, 0.7, 5.1, -3.0, 6.45, -11.5, "crane")
art(0.7, 0.7, 5.1, 5.0, 6.45, -11.5, "crane")
art(2.4, 1.7, 1.8, 1.0, 5.3, -11.5, "crane")
art(2.0, 0.9, 0.04, 1.0, 5.45, -10.58, "glass")
art(0.12, 4.0, 0.12, 1.0, 3.0, -11.5, "dark")
art(1.0, 0.5, 0.8, 1.0, 0.95, -11.5, "container_dark")
for x in (-6.0, 0.0, 6.0, 12.0):
    put("bollard", x, -14.0)
place.append({"tile": "bollard", "at": [-18.0, 0.0, -14.0]})

# The boat at the quay.
art(15.0, 2.0, 4.6, 1.0, -0.2, -17.6, "hull")
art(15.2, 0.3, 4.8, 1.0, 0.82, -17.6, "hull_red")
art(3.6, 2.6, 3.0, 5.0, 2.4, -17.6, "plaster")
art(3.4, 0.7, 0.04, 5.0, 2.9, -16.08, "glass")
art(0.18, 4.5, 0.18, 5.0, 4.8, -17.6, "dark")
art(5.0, 1.4, 3.2, -3.4, 1.7, -17.6, "container_dark")
sign("MARIA LUISA", -3.0, 1.0, -15.28, 40)
lamp(5.0, 3.6, -16.0, 6.0, 1.2, "warm")

# Lamp posts (sodium) --------------------------------------------------------
for x, z in [(-22.0, 12.4), (-6.0, 12.4), (9.5, 12.4), (-22.0, 6.0), (3.3, 6.0), (-7.5, -4.2), (6.6, -4.6), (-1.0, -6.0)]:
    put("pier_lamp", x, z)
sign("NO ENTRY / STAFF ONLY", -15.0, 2.4, -6.7, 28)

# Cupboards (stash points): dockers' lockers against the hoarding and the warehouse.
STASHES = [(-25.4, 10.9), (25.4, -3.0), (25.4, 6.4)]
for x, z in STASHES:
    place.append(b(0.9, 2.0, 0.6, x, 1.0, z, "gunmetal"))
    art(0.03, 1.8, 0.03, x, 1.0, z + 0.31, "night")
    art(0.04, 0.18, 0.05, x - 0.12, 1.05, z + 0.33, "brass")
    art(0.04, 0.18, 0.05, x + 0.12, 1.05, z + 0.33, "brass")

side_objectives = [
    {"label": "Photograph the cargo seals", "action": "Photograph the seals", "at": [1.9, 1.2, 3.2], "seconds": 2.2},
    {"label": "Tap the harbourmaster's radio", "action": "Tap the radio", "at": [-11.4, 1.0, -8.0], "seconds": 2.6},
    {"label": "Plant the tracker on the trawler", "action": "Plant the tracker", "at": [8.6, 0.9, -13.5], "seconds": 3.0},
]

guards = [
    {"name": "GuardGate", "at": [-12.0, 0.05, 13.4], "patrol": [[-12.0, 13.4], [10.0, 13.4]]},
    {"name": "GuardYard", "at": [-19.0, 0.05, 5.9], "patrol": [[-19.0, 5.9], [1.5, 5.9]]},
    {"name": "GuardQuay", "at": [-6.0, 0.05, -11.5], "patrol": [[-7.0, -11.5], [10.0, -11.5]]},
    {"name": "GuardForeman", "kind": "heavy", "at": [11.0, 0.05, -2.4], "patrol": [[11.0, -2.4], [19.0, -2.4]], "keys": [{"id": "harbour", "label": "Harbour office"}]},
]


def person(name, x, z, yaw, cloth, look, line):
    return {"name": name, "at": [x, 0, z], "yaw_degrees": yaw, "uniform": cloth, "look": look, "greeting": line}


civilians = [
    person("Docker", -14.5, 11.6, 90, [0.34, 0.20, 0.08], "clerk", "Shift's over, friend. Go home."),
    person("Deckhand", 2.0, -14.1, 180, [0.10, 0.17, 0.26], "guest", "Cold tonight. Rain by morning."),
]

cameras = [
    {"name": "CCTV-1", "at": [21.2, 4.4, -10.4], "yaw": 2.356, "phase": 0.0},
    {"name": "CCTV-2", "at": [-9.7, 3.1, -6.7], "yaw": 3.927, "phase": 4.0},
]

doors = [
    {"at": [-15.0, 0.0, -6.5], "width": 1.6, "turn": 0, "label": "Harbour office", "lock": "key", "key": "harbour", "leaf": [0.24, 0.16, 0.10], "trim": [0.55, 0.42, 0.24]},
    {"at": [-10.0, 0.0, -10.0], "width": 1.4, "turn": 90, "label": "Quay door", "leaf": [0.24, 0.16, 0.10], "trim": [0.55, 0.42, 0.24]},
    {"at": [15.0, 0.0, 1.0], "width": 4.0, "turn": 0, "label": "Warehouse door", "leaf": [0.15, 0.22, 0.29], "trim": [0.62, 0.66, 0.66]},
    {"at": [8.0, 0.0, -3.0], "width": 1.6, "turn": 90, "label": "Side door", "leaf": [0.15, 0.22, 0.29], "trim": [0.62, 0.66, 0.66]},
]

docks = {
    "tiles": "res://data/tiles/docks.json",
    "guards": guards,
    "civilians": civilians,
    "cameras": cameras,
    "doors": doors,
    "supplies": [[-22.6, 0.05, 12.0], [12.6, 0.05, -8.4]],
    "stashes": [[x, 0.05, z + 0.95] for x, z in STASHES],
    "side_objectives": side_objectives,
    "place": place,
}


def dump(path, data):
    with open(path, "w") as handle:
        json.dump(data, handle, indent="\t", separators=(",", ": "))
        handle.write("\n")


dump("data/tiles/docks.json", library)
dump("data/maps/docks.json", docks)
print("parts:", len(place), "tiles:", len(tiles))
