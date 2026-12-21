#!/usr/bin/env python3
"""Plinth, safety band and cap for the plain steel car-park columns (idempotent)."""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "data")
MARK = "pillar_dress"


def dump(path, data):
    with open(path, "w") as out:
        out.write(json.dumps(data, indent="\t", ensure_ascii=False) + "\n")


def main():
    lib_path = os.path.join(ROOT, "tiles", "interior.json")
    lib = json.load(open(lib_path))
    lib["palette"].setdefault("concrete", [0.4, 0.41, 0.42])
    lib["palette"].setdefault("caution", {"rgb": [0.62, 0.48, 0.07], "roughness": 0.6})
    dump(lib_path, lib)
    path = os.path.join(ROOT, "maps", "hotel.json")
    data = json.load(open(path))
    if any(e.get(MARK) for e in data["place"]):
        return
    extra = []
    for e in data["place"]:
        if e.get("box") != [0.5, 3.2, 0.5] or e.get("color") != "steel":
            continue
        x, _, z = e["at"]
        parts = [
            ([0.66, 0.24, 0.66], 0.12, "concrete"),
            ([0.53, 0.55, 0.53], 0.9, "caution"),
            ([0.53, 0.55, 0.53], 1.45, "dark"),
            ([0.62, 0.14, 0.62], 3.13, "concrete"),
        ]
        for size, y, color in parts:
            extra.append({"box": size, "at": [x, y, z], "color": color, "solid": False, "art": True, "ext": True, MARK: True})
    data["place"].extend(extra)
    dump(path, data)
    print(len(extra), "parts")


if __name__ == "__main__":
    main()
