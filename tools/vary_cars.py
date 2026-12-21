#!/usr/bin/env python3
"""Spread the saloon paint variants (sedan, sedan_b..e) over the placed cars.

Run after the map builders (they place plain "sedan"); idempotent, because the pick
depends only on the position. Maps whose library has no variants are left alone."""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "data")
VARIANTS = ["sedan", "sedan_b", "sedan_c", "sedan_d", "sedan_e"]
LIBRARY_FILES = {"interior": "interior", "casino": "casino", "docks": "docks"}


def main():
    libs = {}
    for name in LIBRARY_FILES:
        libs[name] = json.load(open(os.path.join(ROOT, "tiles", name + ".json")))["tiles"]
    for fname in sorted(os.listdir(os.path.join(ROOT, "maps"))):
        if not fname.endswith(".json"):
            continue
        path = os.path.join(ROOT, "maps", fname)
        data = json.load(open(path))
        changed = 0
        for entry in data.get("place", []):
            tile = entry.get("tile")
            if tile not in VARIANTS:
                continue
            x, _, z = entry["at"]
            pick = VARIANTS[int(abs(x * 7 + z * 13)) % len(VARIANTS)]
            if pick != tile:
                entry["tile"] = pick
                changed += 1
        if changed:
            with open(path, "w") as out:
                out.write(json.dumps(data, indent="\t", ensure_ascii=False) + "\n")
            print(fname, changed)


if __name__ == "__main__":
    main()
