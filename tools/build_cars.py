#!/usr/bin/env python3
"""Rebuild the saloon tiles with a lofted body instead of stacked boxes.

Keeps wheels, lights, bumpers, mirrors and the hidden collision box of the old tiles,
swaps the body, glasshouse and pillars for lofted shapes (MeshKit.loft). Idempotent:
a tile that already has a loft is left alone."""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "data", "tiles")
LIBRARIES = ["interior", "casino", "docks"]
VARIANTS = ["sedan", "sedan_b", "sedan_c", "sedan_d", "sedan_e"]

# [z, half width, y bottom, y top, corner radius]; the nose is at -z.
BODY = [
    [-2.15, 0.82, 0.42, 0.70, 0.13],
    [-2.05, 0.90, 0.38, 0.78, 0.15],
    [-1.60, 0.95, 0.36, 0.86, 0.15],
    [-0.95, 0.955, 0.36, 0.92, 0.14],
    [-0.60, 0.955, 0.36, 0.94, 0.12],
    [0.80, 0.955, 0.36, 0.94, 0.12],
    [1.30, 0.95, 0.36, 0.92, 0.13],
    [1.85, 0.93, 0.38, 0.89, 0.15],
    [2.15, 0.84, 0.42, 0.80, 0.13],
]
GLASS = [
    [-1.00, 0.86, 0.90, 0.92, 0.01],
    [-0.62, 0.82, 0.90, 1.18, 0.06],
    [-0.30, 0.79, 0.90, 1.31, 0.10],
    [0.45, 0.79, 0.90, 1.31, 0.10],
    [0.80, 0.82, 0.90, 1.16, 0.06],
    [1.30, 0.88, 0.90, 0.93, 0.01],
]
ROOF = [
    [-0.34, 0.78, 1.285, 1.335, 0.024],
    [0.50, 0.78, 1.285, 1.335, 0.024],
]


def drop(part):
    """Parts of the old box body that the loft replaces."""
    if "box" not in part:
        return False
    size, at = part["box"], part["at"]
    if size[2] == 4.3 and size[1] == 0.5:
        return True  # box body
    if part["color"] == "glass":
        return True
    if size == [1.7, 0.05, 1.14]:
        return True  # roof
    if size[0] in (0.07, 0.06) and size[1] in (0.4, 0.36):
        return True  # pillars
    return False


def rebuild(tile):
    if any("loft" in part for part in tile):
        return tile
    paint = tile[1]["color"]
    out = []
    for part in tile:
        if drop(part):
            continue
        part = dict(part)
        if part.get("box") == [0.02, 0.5, 0.012]:
            part["box"] = [0.02, 0.36, 0.012]
        if part.get("box") == [0.1, 0.022, 0.022] and part["color"] == "chrome":
            part["at"] = [part["at"][0], 0.8, part["at"][2]]
        out.append(part)
    # Hidden collision stays first; the lofts go straight after it.
    new = [
        {"loft": BODY, "at": [0, 0, 0], "color": paint, "segments": 4},
        {"loft": GLASS, "at": [0, 0, 0], "color": "glass", "segments": 3},
        {"loft": ROOF, "at": [0, 0, 0], "color": paint, "segments": 3},
    ]
    for side in (-1, 1):
        new.append({"box": [0.06, 0.36, 0.1], "at": [side * 0.8, 1.1, 0.06], "color": paint, "art": True})
        new.append({"box": [0.05, 0.46, 0.8], "at": [side * 0.955, 0.5, -1.43], "color": "tyre", "art": True})
        new.append({"box": [0.05, 0.46, 0.8], "at": [side * 0.955, 0.5, 1.43], "color": "tyre", "art": True})
    for part in new:
        part.setdefault("art", True)
    return out[:1] + new + out[1:]


# The van: a lofted bonnet and cab base, the old cab glass on top, a lofted cargo box.
VAN_FRONT = [
    [-2.60, 0.96, 0.42, 0.95, 0.16],
    [-2.40, 1.06, 0.38, 1.10, 0.18],
    [-1.90, 1.10, 0.36, 1.28, 0.15],
    [-1.00, 1.10, 0.36, 1.30, 0.12],
]
VAN_CARGO = [
    [-1.00, 1.04, 0.40, 1.80, 0.10],
    [-0.90, 1.10, 0.36, 1.86, 0.12],
    [2.50, 1.10, 0.36, 1.86, 0.12],
    [2.60, 1.02, 0.40, 1.80, 0.14],
]


def rebuild_van(tile):
    if any("loft" in part for part in tile):
        return tile
    paint = tile[1]["color"]
    out = [p for p in tile if not (p.get("box") == [2.2, 1.55, 5.2])]
    new = [
        {"loft": VAN_FRONT, "at": [0, 0, 0], "color": paint, "segments": 4, "art": True},
        {"loft": VAN_CARGO, "at": [0, 0, 0], "color": paint, "segments": 4, "art": True},
    ]
    for side in (-1, 1):
        for z in (-2.08, -1.02):
            new.append({"box": [0.1, 0.52, 0.1], "at": [side * 1.07, 1.56, z], "color": paint, "art": True})
    return out[:1] + new + out[1:]


def main():
    for name in LIBRARIES:
        path = os.path.join(ROOT, name + ".json")
        data = json.load(open(path))
        before = json.dumps(data, indent="\t", ensure_ascii=False) + "\n"
        assert open(path).read() == before, "round trip"
        for variant in VARIANTS:
            if variant in data["tiles"]:
                data["tiles"][variant] = rebuild(data["tiles"][variant])
        with open(path, "w") as out:
            out.write(json.dumps(data, indent="\t", ensure_ascii=False) + "\n")
        if "van" in data["tiles"]:
            data["tiles"]["van"] = rebuild_van(data["tiles"]["van"])
        with open(path, "w") as out:
            out.write(json.dumps(data, indent="\t", ensure_ascii=False) + "\n")
        print(name, "ok")


if __name__ == "__main__":
    main()
