#!/usr/bin/env python3
"""Writes the two small jobs the agent starts on: data/maps/garage.json and
data/maps/back_room.json. Both are built from the old town's tile library."""
import json
import pathlib

MAPS = pathlib.Path(__file__).resolve().parent.parent / "data" / "maps"
TILES = "res://data/tiles/old_town.json"


def slab(x1, z1, x2, z2, color, top=0.0, art=False):
    entry = {"box": [round(x2 - x1, 3), 0.3 if not art else 0.02, round(z2 - z1, 3)],
             "at": [round((x1 + x2) / 2, 3), top - (0.15 if not art else 0.0), round((z1 + z2) / 2, 3)],
             "color": color}
    if art:
        entry["art"] = True
    return entry


def wall(x1, z1, x2, z2, color, height=3.2, doors=(), thickness=0.3):
    spec = {"to": [x2, z2], "height": height, "thickness": thickness}
    if doors:
        spec["doors"] = [{"at": at, "width": width} for at, width in doors]
    return {"wall": spec, "at": [x1, 0.0, z1], "color": color}


def tile(name, x, z):
    return {"tile": name, "at": [x, 0.0, z]}


def block(x, y, z, size, color, art=True):
    entry = {"box": size, "at": [x, y, z], "color": color}
    if art:
        entry["art"] = True
    return entry


def hanging_lamp(x, z, energy=1.5, reach=8.0, height=2.9):
    return [block(x, height + 0.12, z, [0.5, 0.06, 0.22], "iron"),
            block(x, height + 0.08, z, [0.4, 0.03, 0.14], "warm"),
            {"lamp": {"energy": energy, "range": reach}, "color": "warm", "at": [x, height, z]}]


def guard(name, *stops):
    return {"name": name, "at": [stops[0][0], 0.05, stops[0][1]], "patrol": [list(s) for s in stops]}


def door(x, z, width, turn, label):
    return {"at": [x, 0.0, z], "width": width, "turn": turn, "label": label,
            "leaf": [0.2, 0.12, 0.07], "trim": [0.5, 0.4, 0.24]}


def garage():
    """A mechanic's yard: parked cars outside, the workshop, the office in its corner."""
    place = [slab(-16, -18, 16, 20, "asphalt"),
             slab(-12, -16, 12, 0, "flagstone", 0.006, True),
             slab(4, -16, 12, -9, "planks", 0.012, True)]
    # The yard fence, open only where the car is left.
    place += [wall(-15, -18, 15, -18, "brick", 2.6), wall(-15, -18, -15, 19, "brick", 2.6),
              wall(15, -18, 15, 19, "brick", 2.6), wall(-15, 19, 15, 19, "brick", 2.6)]
    # Workshop: a roller door to the yard and a side door round the back.
    place += [wall(-12, 0, 12, 0, "stucco", doors=[(-3.0, 4.0)]),
              wall(-12, -16, 12, -16, "stucco"),
              wall(-12, -16, -12, 0, "stucco"),
              wall(12, -16, 12, 0, "stucco", doors=[(-5.0, 1.4)])]
    # The office, walled off in the far corner.
    place += [wall(4, -9, 12, -9, "stucco", doors=[(6.2, 1.4)], thickness=0.2),
              wall(4, -16, 4, -9, "stucco", thickness=0.2)]
    place += [tile("van", -10.0, 8.0), tile("sedan", 7.0, 9.0), tile("sedan_b", 11.0, 9.0),
              tile("dumpster", 13.2, -13.0), tile("barrel_trio", -13.6, -3.0), tile("pallet", -13.6, 2.0),
              tile("crate_stack", 2.0, 5.0), tile("crate_stack", -13.4, 14.0), tile("lamp_post", -5.0, 3.0),
              tile("lamp_post", 6.0, 16.0),
              # Inside: a car up for work, benches, parts.
              tile("sedan_c", -7.0, -7.0), tile("shelving", -11.4, -13.0), tile("shelving", -11.4, -3.0),
              tile("barrel_trio", -10.0, -15.2), tile("box_pile", -1.0, -15.3), tile("crate_stack", 2.8, -13.0),
              tile("crate_stack", 2.8, -11.8), tile("pallet", 1.0, -4.0), tile("barrel_trio", 8.0, -1.0),
              tile("office_desk", 9.0, -13.4), tile("file_cabinet", 11.4, -15.2), tile("shelving", 4.6, -14.0)]
    # The cash box itself.
    place += [block(9.0, 0.93, -13.3, [0.44, 0.2, 0.3], "paint_green"),
              block(9.0, 1.05, -13.3, [0.3, 0.04, 0.06], "brass")]
    for x, z in [(-6.0, -5.0), (-6.0, -12.0), (1.0, -8.0), (8.0, -12.5), (9.0, -4.0)]:
        place += hanging_lamp(x, z)
    return {
        "tiles": TILES, "security": "baton",
        "spawn": [0.0, 0.05, 17.0], "exit_point": [0.0, 0.9, 17.5], "intel_point": [9.0, 1.3, -13.3],
        "public": [[-15, 14, 15, 19]], "private": [[-12, -16, 12, 0]],
        "interiors": [[-12, -16, 12, 0]], "ceilings": [[-11.85, -15.85, 11.85, -0.15, 3.2, "ceiling"]],
        "doors": [door(12.0, -5.0, 1.4, 90, "Side door"), door(6.2, -9.0, 1.4, 0, "Office door")],
        "guards": [guard("GuardYard", (-8.0, 6.0), (4.0, 7.0), (4.0, 2.0), (-8.0, 2.0)),
                   guard("GuardShop", (-3.0, -3.0), (-3.0, -12.0), (0.5, -12.0), (0.5, -3.0)),
                   guard("GuardOffice", (6.0, -7.0), (10.0, -3.0), (6.0, -3.0))],
        "civilians": [], "cameras": [], "side_objectives": [], "windows": [],
        "supplies": [[-13.8, 0.05, -16.0], [-10.6, 0.05, -10.0]],
        "stashes": [[13.6, 0.05, -16.4], [-13.6, 0.05, 6.0]],
        "alarm_panels": [{"at": [-11.82, 1.55, -8.0], "face": [1, 0]}],
        "place": place,
    }


def back_room():
    """A bar open to the street, a back room behind it and an alley down the side."""
    place = [slab(-16, -18, 16, 20, "cobble"),
             slab(-10, -6, 10, 7, "planks", 0.008, True),
             slab(-10, -15, 10, -6, "carpet", 0.012, True)]
    place += [wall(-15, -18, 15, -18, "brick"), wall(-15, -18, -15, 19, "brick"),
              wall(15, -18, 15, 19, "brick"), wall(-15, 19, 15, 19, "brick")]
    # The bar: front door to the street, a door through to the back.
    place += [wall(-10, 7, 10, 7, "rose", doors=[(0.0, 2.0)]),
              wall(-10, -6, 10, -6, "rose", doors=[(5.0, 1.4)]),
              wall(-10, -15, -10, 7, "rose"),
              wall(10, -15, 10, 7, "rose", doors=[(-11.0, 1.4)]),
              wall(-10, -15, 10, -15, "rose")]
    place += [tile("drinks_bar", -8.6, 0.0),
              tile("bar_stool", -7.3, -1.6), tile("bar_stool", -7.3, 0.0), tile("bar_stool", -7.3, 1.6),
              tile("cafe_table", -2.0, 3.5), tile("cafe_chair_w", -2.8, 3.5), tile("cafe_chair_e", -1.2, 3.5),
              tile("cafe_table", 4.0, 1.0), tile("cafe_chair_w", 3.2, 1.0), tile("cafe_chair_e", 4.8, 1.0),
              tile("cafe_table", 3.0, -3.5), tile("cafe_chair_w", 2.2, -3.5), tile("lounge_sofa", 9.0, 3.0),
              # The back room: the desk, the safe nobody locks, stock.
              tile("office_desk", -5.0, -12.2), tile("vault_safe", -8.6, -14.2), tile("shelving", -9.4, -8.6),
              tile("crate_stack", 0.0, -14.2), tile("crate_stack", 1.2, -14.2), tile("barrel_trio", 7.5, -14.4),
              tile("box_pile", 2.0, -6.8), tile("lounge_sofa", 9.0, -8.0),
              # Street and alley.
              tile("sedan", -8.0, 12.0), tile("sedan_d", 6.0, 12.0), tile("lamp_post", -3.5, 9.0),
              tile("lamp_post", 3.5, 16.0), tile("dumpster", 13.6, -3.0), tile("crate_stack", 11.0, -1.0),
              tile("barrel_trio", 14.0, -14.0), tile("pallet", 11.0, -16.0), tile("dumpster", -13.6, -6.0)]
    # Casks and crates to get behind where there was only chairs and open floor.
    place += [tile("barrel_trio", -4.0, 4.5), tile("barrel_trio", -0.5, -4.0), tile("crate_stack", 6.5, -10.0)]
    place += [block(-5.0, 0.91, -12.0, [0.34, 0.07, 0.44], "wine"),
              block(-5.0, 0.955, -12.0, [0.3, 0.01, 0.4], "paper")]
    for x, z, energy in [(-5.0, 1.0, 1.6), (3.0, 1.0, 1.4), (-4.0, -11.0, 1.3), (6.0, -9.0, 0.9)]:
        place += hanging_lamp(x, z, energy)
    place += [{"sign": "BAR AURELIO", "size": 90, "at": [0.0, 2.75, 7.22]}]
    drinker = lambda name, x, z, yaw, tint, line: {"name": name, "at": [x, 0, z], "yaw_degrees": yaw,
                                                   "uniform": tint, "look": "guest", "greeting": line}
    return {
        "tiles": TILES, "security": "baton",
        "spawn": [0.0, 0.05, 17.0], "exit_point": [0.0, 0.9, 17.5], "intel_point": [-5.0, 1.2, -12.0],
        "public": [[-15, 7, 15, 19], [-10, -6, 10, 7], [10, -18, 15, 19]], "private": [[-10, -15, 10, -6]],
        "interiors": [[-10, -15, 10, 7]], "ceilings": [[-9.85, -14.85, 9.85, 6.85, 3.2, "ceiling"]],
        "doors": [door(0.0, 7.0, 2.0, 0, "Bar door"), door(5.0, -6.0, 1.4, 0, "Staff only"),
                  door(10.0, -11.0, 1.4, 90, "Alley door")],
        "guards": [guard("GuardDoor", (2.0, 9.0), (-4.0, 9.0)),
                   guard("GuardBar", (0.0, -2.0), (6.0, -4.5), (6.0, 4.0), (0.0, 4.0)),
                   guard("GuardBack", (3.0, -10.0), (-2.0, -10.0), (-2.0, -8.0), (6.0, -8.0)),
                   guard("GuardAlley", (12.5, -14.0), (12.5, 4.0))],
        "civilians": [drinker("Regular", -2.0, 4.4, 0, [0.22, 0.2, 0.18], "He is in the back. He is always in the back."),
                      drinker("Sailor", 4.0, 1.8, 0, [0.1, 0.16, 0.26], "Another round and I am anybody's."),
                      drinker("Widow", 9.0, -1.0, -90, [0.16, 0.08, 0.1], "Nobody here saw you, love.")],
        "cameras": [], "side_objectives": [], "windows": [],
        "supplies": [[14.0, 0.05, 6.0], [8.8, 0.05, -12.0]],
        "stashes": [[-13.6, 0.05, -10.0], [14.0, 0.05, -16.6]],
        "alarm_panels": [{"at": [-9.82, 1.55, -11.0], "face": [1, 0]}],
        "place": place,
    }


if __name__ == "__main__":
    for name, data in (("garage", garage()), ("back_room", back_room())):
        (MAPS / (name + ".json")).write_text(json.dumps(data, separators=(",", ":")) + "\n")
        print(name, len(data["place"]), "pieces,", len(data["guards"]), "guards")
