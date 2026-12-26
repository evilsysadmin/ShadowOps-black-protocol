#!/usr/bin/env python3
"""Dresses the plain interior walls: skirting, a chair rail with wainscot panelling
(hotel and the night visit), crown moulding, and conduit on the relay's walls.

  python3 tools/add_interior_trim.py          (hotel, archive, relay, night_visit)

Pieces are render-only ("art": true), cut around door openings, split into runs of
at most 5.8 m so they fuse into few draw calls, and tagged "detail": "trim" so a
rerun replaces its own work. Run after the map builders.
"""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), "..")
TAG = "detail"
VALUE = "trim"
RUN = 5.8
# map -> how much to put on plaster / relay walls
STYLE = {"hotel": "panelled", "night_visit": "panelled", "archive": "plain", "relay": "relay"}


def piece(along_x, w_along, h, d_across, pos, y, base, off, color):
    x0, _, z0 = base
    at = [pos, y, z0 + off] if along_x else [x0 + off, y, pos]
    size = [w_along, h, d_across] if along_x else [d_across, h, w_along]
    return {"box": [round(v, 3) for v in size], "at": [round(v, 3) for v in at], "color": color, "art": True, TAG: VALUE}


def pipe(along_x, length, r, pos, y, base, off, color):
    x0, _, z0 = base
    at = [pos, y, z0 + off] if along_x else [x0 + off, y, pos]
    turn = [0, 0, 1.5708] if along_x else [1.5708, 0, 0]
    return {"cylinder": {"top": r, "bottom": r, "height": round(length, 3)}, "at": [round(v, 3) for v in at],
            "turn": turn, "color": color, "art": True, TAG: VALUE}


def spans(a, b, doors, margin):
    """Stretches of the wall between its door openings, cut into fusable runs."""
    cuts = sorted((d["at"] - d["width"] / 2 - margin, d["at"] + d["width"] / 2 + margin) for d in doors)
    free = []
    cursor = a
    for lo, hi in cuts:
        if lo > cursor:
            free.append((cursor, min(lo, b)))
        cursor = max(cursor, hi)
    if cursor < b:
        free.append((cursor, b))
    out = []
    for lo, hi in free:
        n = max(1, int((hi - lo) // RUN) + (1 if (hi - lo) % RUN > 0.01 else 0))
        step = (hi - lo) / n
        for i in range(n):
            if step > 0.15:
                out.append((lo + i * step, lo + (i + 1) * step))
    return out


def trim(entry, style):
    spec = entry["wall"]
    height = spec["height"]
    thickness = spec.get("thickness", 0.3)
    if height < 2.5 or entry["color"] not in ("plaster", "relay_wall"):
        return []
    x0, y0, z0 = entry["at"]
    end_x, end_z = spec["to"]
    along_x = abs(end_z - z0) < 1e-6
    a, b = sorted((x0, end_x) if along_x else (z0, end_z))
    if b - a < 1.0:
        return []
    doors = spec.get("doors", [])
    out = []
    base = entry["at"]
    for side in (-1, 1):
        face = side * thickness / 2
        for lo, hi in spans(a, b, doors, 0.06):
            mid, run = (lo + hi) / 2, hi - lo
            if entry["color"] == "relay_wall":
                out.append(piece(along_x, run, 0.2, 0.05, mid, y0 + 0.1, base, face + side * 0.025, "relay_trim"))
                out.append(pipe(along_x, run, 0.035, mid, y0 + 2.7, base, face + side * 0.05, "pipe"))
                n = max(1, int(run // 1.6))
                for i in range(n):
                    clamp = lo + (i + 0.5) * run / n
                    out.append(piece(along_x, 0.07, 0.09, 0.09, clamp, y0 + 2.7, base, face + side * 0.045, "relay_trim"))
                continue
            out.append(piece(along_x, run, 0.17, 0.04, mid, y0 + 0.085, base, face + side * 0.02, "wood"))
            if style == "panelled":
                out.append(piece(along_x, run, 0.8, 0.022, mid, y0 + 0.56, base, face + side * 0.011, "wood"))
                out.append(piece(along_x, run, 0.07, 0.06, mid, y0 + 1.0, base, face + side * 0.03, "wood"))
            out.append(piece(along_x, run, 0.13, 0.07, mid, y0 + height - 0.065, base, face + side * 0.035, "ivory"))
    return out


def main():
    for name, style in STYLE.items():
        path = os.path.join(ROOT, "data", "maps", name + ".json")
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
        data["place"] = [p for p in data["place"] if p.get(TAG) != VALUE]
        added = []
        for entry in data["place"]:
            if "wall" in entry:
                added.extend(trim(entry, style))
        data["place"].extend(added)
        with open(path, "w", encoding="utf-8") as handle:
            handle.write(json.dumps(data, indent="\t", ensure_ascii=False) + "\n")
        print(name, "added", len(added))


if __name__ == "__main__":
    main()
