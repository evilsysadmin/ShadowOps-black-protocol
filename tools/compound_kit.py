"""Shared helpers for growing a hand-made level into a compound.

The hotel, the archive and the relay were authored by hand in
data/maps/<level>.json. The extension scripts (extend_hotel.py and friends)
leave that interior untouched and add a walled compound around it: yards,
outbuildings, gates, extra guards, cameras and jobs. Everything they add is
tagged "ext": true (list entries that are not dictionaries are counted in
"base_counts"), so running a script again strips its own work and rebuilds it.

Anything standing outside registers its footprint, so posts, patrols, supplies
and stashes can be audited before the engine loads.
"""
import json
import math

MAX_RUN = 10.0
LISTS = ("guards", "civilians", "doors", "supplies", "stashes", "side_objectives", "cameras", "interiors")


def b(w, h, d, x, y, z, color, **flags):
    part = {"box": [w, h, d], "at": [x, y, z], "color": color}
    part.update(flags)
    return part


def cyl(r, h, x, y, z, color, turn=None, **flags):
    part = {"cylinder": {"top": r, "bottom": r, "height": h}, "at": [x, y, z], "color": color, "art": True}
    if turn:
        part["turn"] = turn
    part.update(flags)
    return part


def aim(frm, to):
    """Camera yaw that looks from frm toward to (both [x, z] or [x, y, z])."""
    fx, fz = frm[0], frm[-1]
    tx, tz = to[0], to[-1]
    return math.atan2(-(tx - fx), -(tz - fz))


STEEL_DOOR = {"leaf": [0.15, 0.17, 0.2], "trim": [0.5, 0.52, 0.55]}
WOOD_DOOR = {"leaf": [0.3, 0.2, 0.13], "trim": [0.55, 0.42, 0.24]}
RELAY_DOOR = {"leaf": [0.2, 0.24, 0.26], "trim": [0.62, 0.66, 0.66]}


def extra_tiles():
    """Outdoor tiles the three levels share (added to data/tiles/interior.json)."""
    wheel = lambda x, z: [
        cyl(0.4, 0.28, x, 0.4, z, "tyre", turn=[0, 0, 1.5707963]),
        cyl(0.2, 0.3, x, 0.4, z, "steel", turn=[0, 0, 1.5707963]),
    ]
    van = [
        b(2.2, 1.8, 5.2, 0, 1.0, 0, "carpaint", group="low_cover"),
        b(2.18, 0.5, 1.5, 0, 1.55, -1.6, "glass", art=True),
        b(2.3, 0.14, 5.3, 0, 0.3, 0, "tyre", art=True),
        b(0.4, 0.12, 0.03, -0.7, 0.75, -2.62, "headlight", art=True, glow=True),
        b(0.4, 0.12, 0.03, 0.7, 0.75, -2.62, "headlight", art=True, glow=True),
        b(0.4, 0.1, 0.03, -0.7, 0.8, 2.62, "tail", art=True, glow=True),
        b(0.4, 0.1, 0.03, 0.7, 0.8, 2.62, "tail", art=True, glow=True),
    ]
    for sx in (-1.1, 1.1):
        for z in (-1.7, 1.7):
            van += wheel(sx, z)
    truck = [
        b(2.6, 3.0, 5.8, 0, 2.1, 2.2, "cargo_blue", group="low_cover"),
        b(2.5, 1.9, 2.0, 0, 1.3, -1.9, "carpaint"),
        b(2.3, 0.7, 0.08, 0, 1.75, -2.93, "glass", art=True),
        b(2.7, 0.2, 7.9, 0, 0.5, 0.5, "tyre", art=True),
        b(2.62, 0.08, 5.8, 0, 3.64, 2.2, "steel", art=True),
        b(0.4, 0.12, 0.03, -0.8, 0.85, -2.93, "headlight", art=True, glow=True),
        b(0.4, 0.12, 0.03, 0.8, 0.85, -2.93, "headlight", art=True, glow=True),
        b(0.4, 0.1, 0.03, -0.8, 0.8, 5.12, "tail", art=True, glow=True),
        b(0.4, 0.1, 0.03, 0.8, 0.8, 5.12, "tail", art=True, glow=True),
    ]
    for sx in (-1.2, 1.2):
        for z in (-1.9, 2.0, 3.6):
            truck += wheel(sx, z)
    bench = [
        b(1.8, 0.08, 0.5, 0, 0.48, 0, "wood", group="low_cover"),
        b(1.8, 0.5, 0.06, 0, 0.78, -0.22, "wood", art=True),
        b(0.08, 0.46, 0.46, -0.8, 0.23, 0, "dark", art=True),
        b(0.08, 0.46, 0.46, 0.8, 0.23, 0, "dark", art=True),
    ]
    fountain = [
        b(7.0, 0.7, 7.0, 0, 0.35, 0, "stone", group="low_cover"),
        b(6.2, 0.05, 6.2, 0, 0.72, 0, "teal", art=True),
        b(0.7, 1.7, 0.7, 0, 1.2, 0, "stone", art=True),
        b(1.8, 0.2, 1.8, 0, 1.9, 0, "stone", art=True),
        {"lamp": {"range": 7.0, "energy": 1.1}, "at": [0, 1.4, 0], "color": "moon"},
    ]
    pallet = [
        b(1.2, 0.14, 1.2, 0, 0.07, 0, "wood", group="low_cover"),
        b(1.0, 1.1, 1.0, 0, 0.69, 0, "cardboard"),
        b(1.02, 0.05, 1.02, 0, 1.26, 0, "paper", art=True),
    ]
    tank = [
        b(2.6, 2.4, 2.6, 0, 1.2, 0, "steel", group="low_cover"),
        b(2.2, 0.3, 2.2, 0, 2.55, 0, "pipe", art=True),
        b(0.3, 1.6, 0.3, 1.0, 1.9, 1.0, "pipe", art=True),
    ]
    return {"van": van, "truck_box": truck, "bench": bench, "fountain": fountain, "pallet": pallet, "tank": tank}


class Kit:
    def __init__(self, map_path, tiles_path=None):
        self.path = map_path
        self.map = json.load(open(map_path))
        self.tiles_path = tiles_path or self.map["tiles"].replace("res://", "")
        self.library = json.load(open(self.tiles_path))
        for name, parts in extra_tiles().items():
            self.library["tiles"][name] = parts
        self.base = self.map.setdefault("base_counts", {k: len(self.map.get(k, [])) for k in LISTS})
        for key in LISTS:
            if key in self.map:
                self.map[key] = self.map[key][: self.base[key]]
        self.map["place"] = [p for p in self.map["place"] if not p.get("ext")]
        self.added = []
        self.solids = []
        self.palette = self.library["palette"]
        self.tile_boxes = {}
        for name, parts in self.library["tiles"].items():
            boxes = [p for p in parts if "box" in p and not p.get("art") and p.get("solid", True)]
            self.tile_boxes[name] = [(p["at"][0] - p["box"][0] / 2, p["at"][2] - p["box"][2] / 2, p["at"][0] + p["box"][0] / 2, p["at"][2] + p["box"][2] / 2) for p in boxes]
        self.interiors = []
        self.problems = []

    # --- placing -----------------------------------------------------------
    def color(self, name):
        if name not in self.palette:
            self.problems.append("unknown colour " + name)
        return name

    def add(self, entry):
        entry["ext"] = True
        if "color" in entry:
            self.color(entry["color"])
        self.added.append(entry)
        return entry

    def solid(self, x0, z0, x1, z1):
        self.solids.append((min(x0, x1), min(z0, z1), max(x0, x1), max(z0, z1)))

    def free(self, x, z, clear=0.45):
        return not any(s[0] - clear < x < s[2] + clear and s[1] - clear < z < s[3] + clear for s in self.solids)

    def walkable_line(self, points, clear=0.4):
        bad = []
        for (xa, za), (xb, zb) in zip(points, points[1:] + points[:1]):
            steps = max(2, int(math.hypot(xb - xa, zb - za) / 0.25))
            for i in range(steps + 1):
                x, z = xa + (xb - xa) * i / steps, za + (zb - za) * i / steps
                if not self.free(x, z, clear):
                    bad.append((round(x, 1), round(z, 1)))
                    break
        return bad

    def art(self, w, h, d, x, y, z, color, **flags):
        return self.add(b(w, h, d, x, y, z, color, art=True, **flags))

    def block(self, w, h, d, x, y, z, color, **flags):
        self.add(b(w, h, d, x, y, z, color, **flags))
        self.solid(x - w / 2, z - d / 2, x + w / 2, z + d / 2)

    def put(self, name, x, z, y=0.0, **flags):
        entry = {"tile": name, "at": [x, y, z]}
        entry.update(flags)
        self.add(entry)
        for x0, z0, x1, z1 in self.tile_boxes.get(name, []):
            self.solid(x + x0, z + z0, x + x1, z + z1)

    def lamp(self, x, y, z, rng, energy, color="warm", **flags):
        self.add(dict({"lamp": {"range": rng, "energy": energy}, "at": [x, y, z], "color": color}, **flags))

    def sign(self, text, x, y, z, size=48, turn=None):
        entry = {"sign": text, "at": [x, y, z], "size": size}
        if turn:
            entry["turn"] = turn
        self.add(entry)

    def slab(self, x0, x1, z0, z1, color, step=8.0, y=-0.15, tall=0.3):
        nx = max(1, math.ceil((x1 - x0) / step))
        nz = max(1, math.ceil((z1 - z0) / step))
        for i in range(nx):
            for j in range(nz):
                xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
                za, zb = z0 + (z1 - z0) * j / nz, z0 + (z1 - z0) * (j + 1) / nz
                self.add(b(xb - xa, tall, zb - za, (xa + xb) / 2, y, (za + zb) / 2, color))

    def flat(self, x0, x1, z0, z1, color, y=0.012, step=8.0):
        """A thin render-only skin (lawn, paving, markings) laid on a slab."""
        nx = max(1, math.ceil((x1 - x0) / step))
        nz = max(1, math.ceil((z1 - z0) / step))
        for i in range(nx):
            for j in range(nz):
                xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
                za, zb = z0 + (z1 - z0) * j / nz, z0 + (z1 - z0) * (j + 1) / nz
                self.art(xb - xa, 0.02, zb - za, (xa + xb) / 2, y, (za + zb) / 2, color)

    def roof(self, x0, x1, z0, z1, y, color="plaster"):
        nx = max(1, math.ceil((x1 - x0) / 8.0))
        nz = max(1, math.ceil((z1 - z0) / 8.0))
        for i in range(nx):
            for j in range(nz):
                xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
                za, zb = z0 + (z1 - z0) * j / nz, z0 + (z1 - z0) * (j + 1) / nz
                self.art((xb - xa) + 0.2, 0.2, (zb - za) + 0.2, (xa + xb) / 2, y, (za + zb) / 2, color)

    def wall(self, x0, z0, x1, z1, color, doors=(), height=3.4, thickness=0.3, y=0.0, **flags):
        """A wall in runs of at most MAX_RUN, so no one mesh meets every lamp."""
        along_x = z0 == z1
        start, end = (x0, x1) if along_x else (z0, z1)
        count = max(1, math.ceil((end - start) / MAX_RUN))
        cuts = [start + (end - start) * i / count for i in range(count + 1)]
        for i in range(1, count):
            for at, width in doors:
                if abs(cuts[i] - at) < width / 2 + 0.1:
                    cuts[i] = at + width / 2 + 0.1
        for a, c in zip(cuts, cuts[1:]):
            here = [(at, width) for at, width in doors if a <= at - width / 2 and at + width / 2 <= c]
            spec = {"to": [c, z0] if along_x else [x0, c], "height": height, "thickness": thickness}
            if here:
                spec["doors"] = [{"at": at, "width": width} for at, width in here]
            entry = {"wall": spec, "at": [a, y, z0] if along_x else [x0, y, a], "color": color}
            entry.update(flags)
            self.add(entry)
        edges = [start]
        for at, width in sorted(doors):
            edges += [at - width / 2, at + width / 2]
        edges.append(end)
        for lo, hi in zip(edges[0::2], edges[1::2]):
            if hi - lo > 0.01:
                if along_x:
                    self.solid(lo, z0 - thickness / 2, hi, z0 + thickness / 2)
                else:
                    self.solid(x0 - thickness / 2, lo, x0 + thickness / 2, hi)

    def room(self, x0, z0, x1, z1, wall_color, doors=None, height=3.6, floor=None, roof_color="plaster", thickness=0.3):
        """Four walls with door gaps: doors = {"n": [(x, w)], "s": [...], "w": [(z, w)], "e": [...]};
        a roof on top, an optional floor skin, and a rain-free interior."""
        doors = doors or {}
        self.wall(x0, z0, x1, z0, wall_color, doors.get("n", ()), height, thickness)
        self.wall(x0, z1, x1, z1, wall_color, doors.get("s", ()), height, thickness)
        self.wall(x0, z0, x0, z1, wall_color, doors.get("w", ()), height, thickness)
        self.wall(x1, z0, x1, z1, wall_color, doors.get("e", ()), height, thickness)
        if floor:
            self.flat(x0, x1, z0, z1, floor, y=0.02)
        self.roof(x0 - 0.15, x1 + 0.15, z0 - 0.15, z1 + 0.15, height + 0.1, roof_color)
        self.interiors.append((x0 - 0.2, z0 - 0.2, x1 + 0.2, z1 + 0.2))

    def cut(self, axis, coord, at, width):
        """Opens a door gap in every hand-made wall (trim layers too) on the line
        axis = coord. axis "z": walls running along x at z = coord, gap centred on x = at;
        axis "x": walls running along z at x = coord, gap centred on z = at. Safe to repeat."""
        found = 0
        for p in self.map["place"]:
            w = p.get("wall")
            if not w or p.get("ext"):
                continue
            x, y, z = p["at"]
            if axis == "z" and abs(z - coord) < 0.2 and abs(w["to"][1] - z) < 1e-6:
                lo, hi = min(x, w["to"][0]), max(x, w["to"][0])
            elif axis == "x" and abs(x - coord) < 0.2 and abs(w["to"][0] - x) < 1e-6:
                lo, hi = min(z, w["to"][1]), max(z, w["to"][1])
            else:
                continue
            if lo <= at - width / 2 and at + width / 2 <= hi:
                door = {"at": at, "width": width}
                if door not in w.setdefault("doors", []):
                    w["doors"].append(door)
                found += 1
        if not found:
            raise SystemExit(f"no wall on {axis}={coord} around {at}")

    # --- map lists ----------------------------------------------------------
    def door(self, x, z, width, turn, label, key=None, style=STEEL_DOOR):
        entry = {"at": [x, 0.0, z], "width": width, "turn": turn, "label": label, "ext": True}
        entry.update(style)
        if key:
            entry["lock"] = "key"
            entry["key"] = key
        self.map["doors"].append(entry)

    def guard(self, name, at, patrol, kind=None, keys=None):
        entry = {"name": name, "at": [at[0], 0.05, at[1]], "patrol": [list(p) for p in patrol], "ext": True}
        if kind:
            entry["kind"] = kind
        if keys:
            entry["keys"] = [{"id": k, "label": label} for k, label in keys]
        self.map["guards"].append(entry)

    def civilian(self, name, x, z, yaw, cloth, look, line):
        self.map.setdefault("civilians", []).append({"name": name, "at": [x, 0, z], "yaw_degrees": yaw, "uniform": cloth, "look": look, "greeting": line, "ext": True})

    def camera(self, name, at, target, phase=0.0):
        self.map.setdefault("cameras", []).append({"name": name, "at": list(at), "yaw": round(aim(at, target), 3), "phase": phase, "ext": True})

    def stash(self, x, z):
        self.map["stashes"].append([x, 0.05, z + 0.95])

    def supply(self, x, z):
        self.map["supplies"].append([x, 0.05, z])

    def job(self, label, action, at, seconds):
        self.map["side_objectives"].append({"label": label, "action": action, "at": list(at), "seconds": seconds, "ext": True})

    # --- audit and output ---------------------------------------------------
    def audit(self, skip=(), civilians_inside=None, spawn=None):
        out = list(self.problems)
        for g in self.map["guards"]:
            if not g.get("ext") or g["name"] in skip:
                continue
            pts = [tuple(p) for p in g["patrol"]]
            for p in pts:
                if not self.free(p[0], p[1], 0.4):
                    out.append(f"{g['name']} stands in a solid at {p}")
            for bad in self.walkable_line([list(p) for p in pts], 0.38):
                out.append(f"{g['name']} patrol blocked near {bad}")
        for c in self.map.get("civilians", []):
            if c.get("ext") and not self.free(c["at"][0], c["at"][2], 0.35):
                out.append(f"civilian {c['name']} in a solid")
        for key in ("supplies", "stashes"):
            for i, s in enumerate(self.map[key]):
                if i >= self.base[key] and not self.free(s[0], s[2], 0.35):
                    out.append(f"{key} {s} blocked")
        if spawn is not None and not self.free(spawn[0], spawn[2], 0.4):
            out.append("spawn blocked")
        return out

    def finish(self, spawn=None):
        self.map["place"] += self.added
        if self.interiors:
            self.map["interiors"] = [list(r) for r in self.interiors]
        self.map["base_counts"] = self.base
        for line in self.audit(spawn=spawn):
            print("AUDIT:", line)
        for path, data in ((self.path, self.map), (self.tiles_path, self.library)):
            with open(path, "w") as handle:
                json.dump(data, handle, indent="\t", separators=(",", ": "))
                handle.write("\n")
        print("added parts:", len(self.added), "guards:", len(self.map["guards"]), "doors:", len(self.map["doors"]))
