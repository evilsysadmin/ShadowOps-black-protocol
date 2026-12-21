#!/usr/bin/env python3
"""Stone coping and pilasters on the brick perimeter walls (idempotent).

Flat brick planes with no top or rhythm read as slabs; a cap and a pilaster at every
joint between segments gives them a skyline and a scale. Render-only boxes."""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "data", "maps")
MAPS = ["archive", "relay", "docks"]
MARK = "wall_trim"


def main():
    for name in MAPS:
        path = os.path.join(ROOT, name + ".json")
        text = open(path).read()
        data = json.loads(text)
        assert json.dumps(data, indent="\t", ensure_ascii=False) + "\n" == text, "round trip " + name
        if any(e.get(MARK) for e in data["place"]):
            print(name, "already trimmed")
            continue
        extra = []
        for e in data["place"]:
            if "wall" not in e or e.get("color") != "brick":
                continue
            spec = e["wall"]
            x, _, z = e["at"]
            along_x = abs(z - spec["to"][1]) < 1e-6
            start = x if along_x else z
            end = spec["to"][0] if along_x else spec["to"][1]
            lo, hi = min(start, end), max(start, end)
            h, t = spec["height"], spec.get("thickness", 0.3)
            mid = (lo + hi) / 2
            length = hi - lo
            doors = [(d["at"] - d["width"] / 2 - 1.0, d["at"] + d["width"] / 2 + 1.0) for d in spec.get("doors", [])]
            base = {"color": "stone", "solid": False, "art": True, "ext": True, MARK: True}
            cap = [length + 0.12, 0.12, t + 0.14] if along_x else [t + 0.14, 0.12, length + 0.12]
            at = [mid, h + 0.06, z] if along_x else [x, h + 0.06, mid]
            extra.append({"box": [round(v, 3) for v in cap], "at": [round(v, 3) for v in at], **base})
            for point in (lo, hi):
                if any(a <= point <= b for a, b in doors):
                    continue
                size = [0.46, h + 0.1, t + 0.16] if along_x else [t + 0.16, h + 0.1, 0.46]
                at = [point, (h + 0.1) / 2, z] if along_x else [x, (h + 0.1) / 2, point]
                extra.append({"box": [round(v, 3) for v in size], "at": [round(v, 3) for v in at], **base})
        data["place"].extend(extra)
        with open(path, "w") as out:
            out.write(json.dumps(data, indent="\t", ensure_ascii=False) + "\n")
        print(name, len(extra), "parts")


if __name__ == "__main__":
    main()
