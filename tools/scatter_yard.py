#!/usr/bin/env python3
"""Oil stains, manholes and drains on the open docks yard (idempotent, seeded).

The paving is a vast empty field; flat render-only details break it up and give the
eye scale. Kept out of anything with height (containers, walls, buildings)."""
import json
import os
import random

PATH = os.path.join(os.path.dirname(__file__), "..", "data", "maps", "docks.json")
MARK = "yard_detail"
X = (-80.0, 100.0)
Z = (-46.0, 38.0)


def footprints(place):
    rects = []
    for e in place:
        x, y, z = e["at"]
        if "box" in e:
            w, h, d = e["box"]
            if h >= 0.8 and y - h / 2 < 0.6:
                rects.append((x - w / 2, x + w / 2, z - d / 2, z + d / 2))
        elif "wall" in e:
            spec = e["wall"]
            tx, tz = spec["to"]
            lo_x, hi_x = sorted((x, tx))
            lo_z, hi_z = sorted((z, tz))
            rects.append((lo_x - 0.3, hi_x + 0.3, lo_z - 0.3, hi_z + 0.3))
    return rects


def free(rects, x, z, margin):
    return not any(a - margin <= x <= b + margin and c - margin <= z <= d + margin for a, b, c, d in rects)


def disc(r, height):
    return [[0.0, 0.0], [r, 0.0], [r, height], [0.0, height]]


def main():
    text = open(PATH).read()
    data = json.loads(text)
    assert json.dumps(data, indent="\t", ensure_ascii=False) + "\n" == text, "round trip"
    if any(e.get(MARK) for e in data["place"]):
        print("already scattered")
        return
    rects = footprints(data["place"])
    rng = random.Random(9017)
    extra = []

    def pick(margin):
        for _ in range(60):
            x = round(rng.uniform(*X), 2)
            z = round(rng.uniform(*Z), 2)
            if free(rects, x, z, margin):
                return x, z
        return None

    for _ in range(90):
        spot = pick(1.5)
        if spot:
            r = round(rng.uniform(0.5, 1.4), 2)
            extra.append({"lathe": disc(r, 0.006), "at": [spot[0], 0.009, spot[1]], "color": "ink", "segments": 12, "art": True, MARK: True})
            if rng.random() < 0.5:
                extra.append({"lathe": disc(round(r * 0.55, 2), 0.006), "at": [round(spot[0] + r * 0.4, 2), 0.012, round(spot[1] - r * 0.3, 2)], "color": "dark", "segments": 10, "art": True, MARK: True})
    for _ in range(16):
        spot = pick(1.5)
        if spot:
            extra.append({"lathe": disc(0.46, 0.018), "at": [spot[0], 0.009, spot[1]], "color": "gunmetal", "segments": 16, "art": True, MARK: True})
            extra.append({"lathe": [[0.34, 0.0], [0.4, 0.0], [0.4, 0.024], [0.34, 0.024]], "at": [spot[0], 0.009, spot[1]], "color": "steel", "segments": 16, "art": True, MARK: True})
    for _ in range(12):
        spot = pick(2.0)
        if spot:
            extra.append({"box": [1.3, 0.016, 0.36], "at": [spot[0], 0.01, spot[1]], "color": "gunmetal", "solid": False, "art": True, MARK: True})
            for i in range(-3, 4):
                extra.append({"box": [0.04, 0.02, 0.3], "at": [round(spot[0] + i * 0.17, 2), 0.012, spot[1]], "color": "ink", "solid": False, "art": True, MARK: True})
    data["place"].extend(extra)
    with open(PATH, "w") as out:
        out.write(json.dumps(data, indent="\t", ensure_ascii=False) + "\n")
    print(len(extra), "parts")


if __name__ == "__main__":
    main()
