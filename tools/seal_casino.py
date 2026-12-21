#!/usr/bin/env python3
"""Close the open edges of the casino and docks ground: walls on the outer asphalt ring and across
the strip behind the east facade, so nobody walks off the map (idempotent)."""
import json
import os

MAPS = os.path.join(os.path.dirname(__file__), "..", "data", "maps")
MARK = "world_edge"
H, T = 3.0, 0.3


def wall(x, z, to, color="brick", h=H, t=T):
    return {"wall": {"to": to, "height": h, "thickness": t}, "at": [x, 0.0, z], "color": color, "ext": True, MARK: True}


EDGES = {
    "casino": [
        wall(-69.85, -40.0, [-69.85, 62.0]),
        wall(69.85, -40.0, [69.85, 62.0]),
        wall(-70.0, 61.85, [70.0, 61.85]),
        wall(-70.0, -39.85, [-60.0, -39.85]),
        wall(60.0, -39.85, [70.0, -39.85]),
        wall(56.0, 10.3, [60.0, 10.3]),
    ],
    "docks": [
        wall(-79.85, -50.0, [-79.85, 46.0], "fence", 2.8, 0.25),
        wall(79.85, -50.0, [79.85, 46.0], "fence", 2.8, 0.25),
        wall(-80.0, 45.85, [80.0, 45.85], "fence", 2.8, 0.25),
        wall(-80.0, 30.15, [-72.0, 30.15], "fence", 2.8, 0.25),
        wall(72.0, -49.85, [80.0, -49.85], "fence", 2.8, 0.25),
    ],
    # relay: 0.15 m crack in the floor under each side-gate wall (door at z=8)
    "relay": [
        {"box": [0.5, 0.3, 3.2], "at": [-84.0, -0.15, 8.0], "color": "relay_floor", MARK: True},
        {"box": [0.5, 0.3, 3.2], "at": [84.0, -0.15, 8.0], "color": "relay_floor", MARK: True},
    ],
}


def main():
    for name, walls in EDGES.items():
        seal(name, walls)


def seal(name, walls):
    path = os.path.join(MAPS, name + ".json")
    text = open(path).read()
    data = json.loads(text)
    assert json.dumps(data, indent="\t", ensure_ascii=False) + "\n" == text, "round trip"
    if any(e.get(MARK) for e in data["place"]):
        print(name, "already sealed")
        return
    data["place"].extend(walls)
    with open(path, "w") as out:
        out.write(json.dumps(data, indent="\t", ensure_ascii=False) + "\n")
    print(name, "sealed")


if __name__ == "__main__":
    main()
