#!/usr/bin/env python3
"""Breaks up the long flat walls of the outdoor maps with a little architecture.

  python3 tools/add_wall_detail.py            (hotel, casino and docks)

Compound walls of brick get a stone plinth, a stone coping and a pilaster every
5 m; tall facades get the same; corrugated warehouses get a row of high windows
and a rain gutter. Every piece is render-only ("art": true, no collision) and is
tagged "detail": "wall", so running the tool again replaces its own work. Run it
after the map builders, which write the maps from scratch.
"""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), "..")
MAPS = ["hotel", "casino", "docks"]
PITCH = 5.0          # a pilaster every 5 m, on a grid shared by neighbouring segments
PILASTER = 0.5       # along the wall
PROUD = 0.14         # how far it stands off the face
BRICK_HEIGHTS = (3.0, 3.4, 4.6)   # compound walls; taller 4.2 and 3.8 are rooms inside a house
TAG = "detail"


def box(w, h, d, x, y, z, color):
    return {"box": [round(w, 3), round(h, 3), round(d, 3)], "at": [round(x, 3), round(y, 3), round(z, 3)],
            "color": color, "art": True, TAG: "wall"}


def cylinder(r, h, x, y, z, color):
    return {"cylinder": {"top": r, "bottom": r, "height": round(h, 3)},
            "at": [round(x, 3), round(y, 3), round(z, 3)], "color": color, "art": True, TAG: "wall"}


def on_door(pos, doors, margin):
    return any(abs(pos - d["at"]) < d["width"] / 2 + margin for d in doors)


def decorate(entry):
    spec = entry["wall"]
    colour = entry["color"]
    height = spec["height"]
    thickness = spec.get("thickness", 0.3)
    length_ok = True
    kind = None
    if colour == "brick" and height in BRICK_HEIGHTS and thickness <= 0.4:
        kind = "masonry"
    elif colour == "facade" and height >= 4.5 and thickness <= 0.4:
        kind = "masonry"
    elif colour.startswith("corrugated") and height >= 5.0:
        kind = "shed"
    if kind is None:
        return []
    x0, y0, z0 = entry["at"]
    end_x, end_z = spec["to"]
    along_x = abs(end_z - z0) < 1e-6
    a, b = sorted((x0, end_x) if along_x else (z0, end_z))
    if b - a < 5.0:
        return []
    doors = spec.get("doors", [])
    mid = (a + b) / 2
    run = b - a
    out = []

    def place(w_along, h, d_across, pos, y, off, colour_):
        """One piece centred at `pos` along the wall, `off` across it."""
        if along_x:
            return box(w_along, h, d_across, pos, y, z0 + off, colour_)
        return box(d_across, h, w_along, x0 + off, y, pos, colour_)

    if kind == "masonry":
        out.append(place(run, 0.4, thickness + 0.12, mid, y0 + 0.2, 0.0, "stone"))
        out.append(place(run, 0.16, thickness + 0.26, mid, y0 + height + 0.01, 0.0, "stone"))
        k = int(a // PITCH) + 1
        pos = k * PITCH
        index = 0
        while pos < b - 0.3:
            if not on_door(pos, doors, PILASTER / 2 + 0.2) and pos > a + 0.3:
                for side in (-1, 1):
                    off = side * (thickness / 2 + PROUD / 2)
                    out.append(place(PILASTER, height - 0.05, PROUD, pos, y0 + (height - 0.05) / 2, off, "stone"))
                # a downpipe beside every third pilaster
                if index % 3 == 0 and not on_door(pos + 0.45, doors, 0.4):
                    for side in (-1, 1):
                        off = side * (thickness / 2 + 0.06)
                        if along_x:
                            out.append(cylinder(0.05, height - 0.3, pos + 0.45, y0 + (height - 0.3) / 2, z0 + off, "pipe"))
                        else:
                            out.append(cylinder(0.05, height - 0.3, x0 + off, y0 + (height - 0.3) / 2, pos + 0.45, "pipe"))
            pos += PITCH
            index += 1
    else:
        # a warehouse: high windows under the eaves and a gutter along the top
        out.append(place(run, 0.12, thickness + 0.22, mid, y0 + height - 0.06, 0.0, "dark"))
        k = int(a // 3.2) + 1
        pos = k * 3.2
        while pos < b - 1.0:
            if not on_door(pos, doors, 1.0) and pos > a + 1.0:
                for side in (-1, 1):
                    off = side * (thickness / 2 + 0.02)
                    out.append(place(1.4, 0.55, 0.05, pos, y0 + height - 1.1, off, "glass"))
                    out.append(place(1.5, 0.06, 0.09, pos, y0 + height - 0.8, off, "dark"))
            pos += 3.2
    return out


def main():
    for name in MAPS:
        path = os.path.join(ROOT, "data", "maps", name + ".json")
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
        data["place"] = [p for p in data["place"] if p.get(TAG) != "wall"]
        added = []
        for entry in data["place"]:
            if "wall" in entry:
                added.extend(decorate(entry))
        data["place"].extend(added)
        with open(path, "w", encoding="utf-8") as handle:
            handle.write(json.dumps(data, indent="\t", ensure_ascii=False) + "\n")
        print(name, "added", len(added))


if __name__ == "__main__":
    main()
