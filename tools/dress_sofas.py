#!/usr/bin/env python3
"""Rounded cushions, back pillows and rolled arms on the lounge sofa (idempotent)."""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "data", "tiles")


def pillow(width, length, y0, y1, r):
    hw, hl = width / 2, length / 2
    return [
        [-hl, hw * 0.88, y0 + 0.01, y1 - 0.02, r * 0.6],
        [-hl + 0.04, hw, y0, y1, r],
        [hl - 0.04, hw, y0, y1, r],
        [hl, hw * 0.88, y0 + 0.01, y1 - 0.02, r * 0.6],
    ]


def rebuild(tile):
    if any("loft" in part for part in tile):
        return tile
    out = [p for p in tile if p["color"] != "cushion"]
    new = []
    for z in (-0.34, 0.34):
        new.append({"loft": pillow(0.79, 0.62, 0.62, 0.8, 0.07), "at": [-0.05, 0, z], "color": "cushion", "segments": 4, "art": True})
        new.append({"loft": pillow(0.2, 0.6, 0.78, 1.22, 0.09), "at": [0.3, 0, z], "color": "cushion", "segments": 4, "art": True})
    for z in (-0.82, 0.82):
        new.append({"loft": [[-0.61, 0.1, 0.8, 0.9, 0.04], [-0.56, 0.135, 0.76, 0.95, 0.075], [0.56, 0.135, 0.76, 0.95, 0.075], [0.61, 0.1, 0.8, 0.9, 0.04]],
                    "at": [0, 0, z], "color": "teal", "segments": 4, "art": True, "turn": [0, 1.5708, 0]})
    return out + new


def main():
    for name in ("interior", "casino"):
        path = os.path.join(ROOT, name + ".json")
        data = json.load(open(path))
        if "lounge_sofa" in data["tiles"]:
            data["tiles"]["lounge_sofa"] = rebuild(data["tiles"]["lounge_sofa"])
        with open(path, "w") as out:
            out.write(json.dumps(data, indent="\t", ensure_ascii=False) + "\n")
        print(name, "ok")


if __name__ == "__main__":
    main()
