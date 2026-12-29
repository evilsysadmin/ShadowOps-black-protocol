"""The man on the front page: a CC0 human base mesh, posed, dressed and groomed.

The base mesh, body and expression targets, rig and weights are MakeHuman's,
from MPFB2 (assets CC0, see its LICENSE.ASSETS.md; not kept in this repository):
    git clone https://github.com/makehumancommunity/mpfb2    # used: 30c159e
build(mpfb2_dir, pistol_glb) adds him to the current scene, feet at z=0, facing -Y.
Used by render_menu_backdrop.py.
"""
import bpy, bmesh, gzip, json, math, random
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

rnd = random.Random(7)
V = Vector
UP = V((0, 0, 1))


def read_obj(path):
    verts, faces, group = [], {}, ""
    for line in open(path):
        if line.startswith("v "):
            x, y, z = (float(n) for n in line.split()[1:4])
            verts.append(V((x, -z, y)) * 0.1)
        elif line.startswith("g "):
            group = line.split()[1]
        elif line.startswith("f "):
            faces.setdefault(group, []).append([int(p.split("/")[0]) - 1 for p in line.split()[1:]])
    return verts, faces


def apply_target(verts, path, amount):
    for line in gzip.open(path, "rt"):
        part = line.split()
        if len(part) == 4 and not line.startswith("#"):
            x, y, z = (float(n) for n in part[1:])
            verts[int(part[0])] += V((x, -z, y)) * (0.1 * amount)


def frame(direction, hint):
    a = direction.normalized()
    b = (hint - a * hint.dot(a)).normalized()
    c = a.cross(b)
    return Matrix((a, b, c)).transposed()


def turn(rest_dir, rest_hint, new_dir, new_hint):
    return frame(new_dir, new_hint) @ frame(rest_dir, rest_hint).transposed()


def rot(axis, degrees):
    return Matrix.Rotation(math.radians(degrees), 3, V(axis).normalized())


class Body:
    def __init__(self, root):
        data = root + "/src/mpfb/data"
        self.verts, self.faces = read_obj(data + "/3dobjs/base.obj")
        macro = data + "/targets/macrodetails/"
        units = data + "/targets/expression/units/caucasian/"
        for name, amount in (("caucasian-male-young", 1.0), ("universal-male-young-maxmuscle-averageweight", 0.80)):
            apply_target(self.verts, macro + name + ".target.gz", amount)
        # a harder skull and jaw than the base man's
        for name, amount in (("chin/chin-width-incr", 0.45), ("chin/chin-prominent-incr", 0.35), ("head/head-square", 0.40)):
            apply_target(self.verts, data + "/targets/" + name + ".target.gz", amount)
        # a tough man, not a slim one: a straight thick waist under broad shoulders,
        # narrow hips, and arms and neck that have carried things
        for name, amount in (("torso/measure-waist-circ-incr", 0.75), ("torso/torso-scale-horiz-incr", 0.30), ("torso/torso-scale-depth-incr", 0.25),
                ("torso/measure-shoulder-dist-incr", 0.55), ("torso/torso-muscle-dorsi-incr", 0.50), ("torso/measure-hips-circ-decr", 0.35),
                ("hip/hip-scale-horiz-decr", 0.20), ("neck/measure-neck-circ-incr", 0.60)):
            apply_target(self.verts, data + "/targets/" + name + ".target.gz", amount)
        for side in ("l", "r"):
            for name, amount in (("upperarm-muscle-incr", 0.55), ("upperarm-scale-depth-incr", 0.20), ("lowerarm-muscle-incr", 0.70),
                    ("lowerarm-scale-horiz-incr", 0.30), ("lowerarm-scale-depth-incr", 0.30)):
                apply_target(self.verts, data + "/targets/arms/%s-%s.target.gz" % (side, name), amount)
        neutral = [v.copy() for v in self.verts]
        # tense rather than pleading: narrowed eyes, lips pressed thin and wide
        for name, amount in (("mouth-upperlip-volume-decr", 0.55), ("mouth-lowerlip-volume-decr", 0.60), ("mouth-upperlip-height-decr", 0.30),
                ("mouth-lowerlip-height-decr", 0.40), ("mouth-scale-horiz-incr", 0.35), ("mouth-trans-backward", 0.20), ("mouth-angles-down", 0.30)):
            apply_target(self.verts, data + "/targets/mouth/" + name + ".target.gz", amount)
        for name, amount in (("eye-left-opened-up", 0.80), ("eye-right-opened-up", 0.42), ("eyebrows-left-down", 0.55), ("eyebrows-right-down", 0.60),
                ("eyebrows-left-inner-up", -0.75), ("eyebrows-right-inner-up", -0.75), ("nose-left-elevation", 0.30), ("nose-right-elevation", 0.30),
                ("nose-left-dilatation", 0.45), ("nose-right-dilatation", 0.45),
                ("mouth-compression", 0.55), ("nose-compression", 0.40)):
            apply_target(self.verts, units + name + ".target.gz", amount)
        self.express = [v - n for v, n in zip(self.verts, neutral)]
        body = {i for f in self.faces["body"] for i in f}
        floor = min(self.verts[i].z for i in body)
        top = max(self.verts[i].z for i in body)
        scale = 1.80 / (top - floor)
        self.verts = [(v - V((0, 0, floor))) * scale for v in self.verts]
        self.express = [d * scale for d in self.express]
        rig = json.load(open(data + "/rigs/standard/rig.game_engine.json"))
        self.bones = rig.get("bones", rig)
        weights = json.load(open(data + "/rigs/standard/weights.game_engine.json"))["weights"]
        self.weights = [dict() for _ in self.verts]
        for bone, pairs in weights.items():
            for index, w in pairs:
                self.weights[index][bone] = w
        for table in self.weights:
            total = sum(table.values())
            for bone in table:
                table[bone] /= total
        self.head = {n: self.joint(b["head"]) for n, b in self.bones.items()}
        self.tail = {n: self.joint(b["tail"]) for n, b in self.bones.items()}
        self.turns = {}
        self.moved = {}
        self.twists = {}

    def joint(self, spec):
        if spec.get("strategy") == "CUBE":
            ids = {i for f in self.faces[spec["cube_name"]] for i in f}
        elif "vertex_indices" in spec:
            ids = spec["vertex_indices"]
        else:
            ids = [spec["vertex_index"]]
        return sum((self.verts[i] for i in ids), V()) / len(ids)

    def centre(self, group):
        ids = {i for f in self.faces[group] for i in f}
        return sum((self.verts[i] for i in ids), V()) / len(ids)

    # ---- posing: every bone holds a world rotation; unset bones follow their parent
    def parent(self, bone):
        return self.bones[bone].get("parent") or None

    def turned(self, bone):
        if bone in self.turns:
            return self.turns[bone]
        up = self.parent(bone)
        return self.turned(up) if up else Matrix.Identity(3)

    def origin(self, bone):
        if bone not in self.moved:
            up = self.parent(bone)
            self.moved[bone] = self.carry(up, self.head[bone]) if up else self.head[bone]
        return self.moved[bone]

    def carry(self, bone, point):
        if bone in self.twists:
            # the roll builds up along the bone: none at its root, all of it at its far end
            axis, angle = self.twists[bone]
            along = (point - self.head[bone]).dot(axis) / (self.tail[bone] - self.head[bone]).length
            step = min(1.0, max(0.0, (along - 0.15) / 0.80))
            point = self.head[bone] + Matrix.Rotation(angle * step * step * (3 - 2 * step), 3, axis) @ (point - self.head[bone])
        return self.origin(bone) + self.turned(bone) @ (point - self.head[bone])

    def set(self, bone, matrix):
        self.turns[bone] = matrix
        self.moved = {}

    def add(self, bone, matrix):
        self.set(bone, matrix @ self.turned(bone))

    def skin(self, point, table):
        out = V()
        for bone, w in table.items():
            out += self.carry(bone, point) * w
        return out if table else point.copy()


def reach_to(man, side, wrist, pole, forward, across):
    """Two-bone reach: the elbow bends toward the pole, the hand points and rolls as told."""
    a, b, c = "upperarm_" + side, "lowerarm_" + side, "hand_" + side
    shoulder = man.carry(man.parent(a), man.head[a])
    rest_s, rest_e, rest_w = man.head[a], man.head[b], man.head[c]
    upper, fore = (rest_e - rest_s).length, (rest_w - rest_e).length
    reach = wrist - shoulder
    d = min(reach.length, (upper + fore) * 0.995)
    along = reach.normalized()
    x = (upper * upper - fore * fore + d * d) / (2 * d)
    h = math.sqrt(max(0.0, upper * upper - x * x))
    pole = (pole - along * pole.dot(along)).normalized()
    elbow = shoulder + along * x + pole * h
    wrist = shoulder + along * d
    flex = V((0, -1, 0))
    man.set(a, turn(rest_e - rest_s, flex, elbow - shoulder, wrist - elbow))
    hand_f = man.head["middle_01_" + side] - rest_w
    hand_a = man.head["index_01_" + side] - man.head["pinky_01_" + side]
    hand = turn(hand_f, hand_a, forward, across)
    # the hand's roll is taken up gradually along the forearm; turning the whole bone by it
    # would wring the elbow like a sweet wrapper
    # the inside of a bent elbow looks back toward the shoulder
    bent = turn(rest_w - rest_e, flex, wrist - elbow, shoulder - elbow).to_quaternion()
    rolled = turn(rest_w - rest_e, hand_a, wrist - elbow, hand @ hand_a).to_quaternion()
    axis = (rest_w - rest_e).normalized()
    q = bent.inverted() @ rolled
    angle = 2 * math.atan2(V((q.x, q.y, q.z)).dot(axis), q.w)
    man.set(b, bent.to_matrix())
    man.twists[b] = (axis, (angle + math.pi) % (2 * math.pi) - math.pi)
    man.set(c, hand)
    return hand


def lay(man, finger, side, hand, ways):
    """Each segment of a finger points where it is told, keeping the hand's roll."""
    for i, way in enumerate(ways):
        bone = "%s_0%d_%s" % (finger, i + 1, side)
        now = (hand @ (man.tail[bone] - man.head[bone])).normalized()
        man.set(bone, now.rotation_difference(way.normalized()).to_matrix() @ hand)


def pose(man, grip, aim, up, right, place_gun):
    """A two-handed low ready, laid out on the pistol itself: x along the bore,
    y to the gun's right, z up, from the middle of its handle."""
    for name in ("spine_02", "spine_03"):
        man.add(name, rot((1, 0, 0), 4.0))
    man.add("clavicle_l", rot((0, 1, 0), 1.0) @ rot((0, 0, 1), -9.0))
    man.add("clavicle_r", rot((0, 1, 0), -1.0) @ rot((0, 0, 1), 4.0))
    man.add("neck_01", rot((1, 0, 0), 3.0) @ rot((0, 0, 1), -7.0))
    man.add("head", rot((0, 0, 1), -9.0) @ rot((0, 1, 0), 2.0) @ rot((1, 0, 0), 9.0))
    for side, sign in (("l", 1), ("r", -1)):
        man.add("thigh_" + side, rot((0, 1, 0), -1.2 * sign))
    def at(x, y, z):
        return grip + aim * x + right * y + up * z

    def way(x, y, z):
        return aim * x + right * y + up * z

    place_gun(grip)
    hands = {}
    for side, knuckle, forward, across, pole in (
            ("r", at(0.014, 0.027, 0.000), way(1.0, -0.06, -0.12), way(0.28, 0.0, 1.0), V((-0.40, 0.25, -0.88))),
            ("l", at(0.020, -0.035, -0.022), way(0.80, 0.22, -0.50), way(0.55, -0.05, 0.85), V((0.50, 0.15, -0.85)))):
        rest_w = man.head["hand_" + side]
        offset = man.head["middle_01_" + side] - rest_w
        across_rest = man.head["index_01_" + side] - man.head["pinky_01_" + side]
        hand = turn(offset, across_rest, forward, across)
        wanted = knuckle - hand @ offset
        hands[side] = reach_to(man, side, wanted, pole, forward, across)

    # the firing hand: three fingers round the front strap, the index along the frame
    for finger in ("middle", "ring", "pinky"):
        lay(man, finger, "r", hands["r"], (way(0.42, -0.90, -0.05), way(-0.62, -0.78, -0.05), way(-1.0, -0.12, -0.05)))
    lay(man, "index", "r", hands["r"], (way(1.0, -0.14, 0.14), way(1.0, -0.03, 0.02), way(1.0, -0.02, 0.0)))
    lay(man, "thumb", "r", hands["r"], (way(0.45, -0.80, 0.35), way(0.90, -0.40, 0.10), way(1.0, -0.05, 0.02)))
    # the support hand: its fingers lie over the other's, its thumb forward under that thumb
    for finger in ("index", "middle", "ring", "pinky"):
        lay(man, finger, "l", hands["l"], (way(0.70, 0.72, -0.04), way(0.05, 1.0, -0.02), way(-0.55, 0.83, 0.0)))
    lay(man, "thumb", "l", hands["l"], (way(0.85, 0.30, 0.10), way(1.0, 0.12, -0.02), way(1.0, 0.05, 0.0)))


def material(name, color, rough=0.6, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


def grain(m, scale, dark, light, bump=0.0, distance=0.01, detail=6.0):
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = "rest"
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    nt.links.new(at.outputs["Vector"], n.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.35, (*dark, 1)
    e[1].position, e[1].color = 0.68, (*light, 1)
    nt.links.new(n.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    if bump:
        node = nt.nodes.new("ShaderNodeBump")
        node.inputs["Strength"].default_value = bump
        node.inputs["Distance"].default_value = distance
        nt.links.new(n.outputs["Fac"], node.inputs["Height"])
        nt.links.new(node.outputs["Normal"], b.inputs["Normal"])
    return m


def painted(name, rough, scale, low, high, bump, distance):
    m = material(name, (0.5, 0.5, 0.5), rough)
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    paint = nt.nodes.new("ShaderNodeAttribute")
    paint.attribute_name = "paint"
    rest = nt.nodes.new("ShaderNodeAttribute")
    rest.attribute_name = "rest"
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = 8
    nt.links.new(rest.outputs["Vector"], noise.inputs["Vector"])
    vary = nt.nodes.new("ShaderNodeMapRange")
    vary.inputs["From Min"].default_value, vary.inputs["From Max"].default_value = 0.3, 0.7
    vary.inputs["To Min"].default_value, vary.inputs["To Max"].default_value = low, high
    nt.links.new(noise.outputs["Fac"], vary.inputs["Value"])
    mix = nt.nodes.new("ShaderNodeVectorMath")
    mix.operation = "SCALE"
    nt.links.new(paint.outputs["Color"], mix.inputs[0])
    nt.links.new(vary.outputs["Result"], mix.inputs["Scale"])
    nt.links.new(mix.outputs["Vector"], b.inputs["Base Color"])
    node = nt.nodes.new("ShaderNodeBump")
    node.inputs["Strength"].default_value = bump
    node.inputs["Distance"].default_value = distance
    nt.links.new(noise.outputs["Fac"], node.inputs["Height"])
    nt.links.new(node.outputs["Normal"], b.inputs["Normal"])
    return m


def creases(m, squash, strength, distance):
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = "rest"
    stretch = nt.nodes.new("ShaderNodeVectorMath")
    stretch.operation = "MULTIPLY"
    stretch.inputs[1].default_value = squash
    nt.links.new(at.outputs["Vector"], stretch.inputs[0])
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value, n.inputs["Detail"].default_value = 1.0, 2.0
    nt.links.new(stretch.outputs["Vector"], n.inputs["Vector"])
    node = nt.nodes.new("ShaderNodeBump")
    node.inputs["Strength"].default_value = strength
    node.inputs["Distance"].default_value = distance
    nt.links.new(n.outputs["Fac"], node.inputs["Height"])
    old = b.inputs["Normal"].links
    if old:
        nt.links.new(old[0].from_socket, node.inputs["Normal"])
    nt.links.new(node.outputs["Normal"], b.inputs["Normal"])
    return m


class Cut:
    """A piece of the body's surface, in the rest pose, with its weights."""

    def __init__(self, man, keep):
        self.man = man
        faces = [f for f in man.faces["body"] if keep(sum((man.verts[i] for i in f), V()) / len(f), f)]
        ids = sorted({i for f in faces for i in f})
        index = {old: new for new, old in enumerate(ids)}
        self.co = [man.verts[i].copy() for i in ids]
        self.weights = [man.weights[i] for i in ids]
        self.faces = [[index[i] for i in f] for f in faces]
        self.near = [set() for _ in ids]
        edges = {}
        for f in self.faces:
            for a, b in zip(f, f[1:] + f[:1]):
                self.near[a].add(b)
                self.near[b].add(a)
                edges[frozenset((a, b))] = edges.get(frozenset((a, b)), 0) + 1
        self.rim = {}
        for edge, uses in edges.items():
            if uses == 1:
                a, b = tuple(edge)
                self.rim.setdefault(a, []).append(b)
                self.rim.setdefault(b, []).append(a)

    def even_edges(self, times=6):
        for _ in range(times):
            new = {i: (self.co[i] * 2 + sum((self.co[j] for j in n), V()) * (2.0 / len(n))) / 4 for i, n in self.rim.items()}
            for i, p in new.items():
                self.co[i] = p

    def normals(self):
        out = [V() for _ in self.co]
        for f in self.faces:
            a, b, c = (self.co[f[0]], self.co[f[1]], self.co[f[2]])
            n = (b - a).cross(c - a)
            if len(f) == 4:
                n = (self.co[f[2]] - self.co[f[0]]).cross(self.co[f[3]] - self.co[f[1]])
            for i in f:
                out[i] += n
        return [n.normalized() for n in out]

    def relax(self, times, factor=0.6):
        for _ in range(times):
            new = [p if i in self.rim else p.lerp(sum((self.co[j] for j in self.near[i]), V()) / len(self.near[i]), factor) for i, p in enumerate(self.co)]
            self.co = new

    def swell(self, amount):
        for i, n in enumerate(self.normals()):
            self.co[i] += n * amount(self.co[i])

    def fill(self, a, b, r0, r1, pick, keep_side=0):
        """Cloth hangs: nothing picked sits closer to the bone than this."""
        axis = b - a
        for i, p in enumerate(self.co):
            if not pick(i, p):
                continue
            t = min(1.0, max(0.0, (p - a).dot(axis) / axis.length_squared))
            at = a + axis * t
            out = p - at
            r = r0 + (r1 - r0) * t
            if out.length < r:
                p = at + out.normalized() * r
                if keep_side and p.x * keep_side < 0.003:
                    p.x = 0.003 * keep_side
                self.co[i] = p

    def hems(self, name, mat, radius):
        """A stitched roll along every open edge, so no hem is a saw."""
        seen = set()
        for first in self.rim:
            if first in seen:
                continue
            loop, last, at = [], None, first
            while at is not None and at not in seen:
                seen.add(at)
                loop.append(at)
                step = [j for j in self.rim[at] if j != last and j not in seen]
                last, at = at, step[0] if step else None
            if len(loop) < 6:
                continue
            curve = bpy.data.curves.new(name, "CURVE")
            curve.dimensions = "3D"
            curve.bevel_depth, curve.bevel_resolution = radius, 3
            spline = curve.splines.new("NURBS")
            spline.points.add(len(loop) - 1)
            for point, i in zip(spline.points, loop):
                point.co = (*self.man.skin(self.co[i], self.weights[i]), 1)
            spline.use_cyclic_u, spline.order_u = True, 3
            curve.materials.append(mat)
            bpy.context.scene.collection.objects.link(bpy.data.objects.new(name, curve))

    def make(self, name, mat, levels=2, colors=None, soften=None):
        me = bpy.data.meshes.new(name)
        posed = [self.man.skin(p, w) for p, w in zip(self.co, self.weights)]
        if soften:
            for _ in range(14):
                posed = [p if i in self.rim else p.lerp(sum((posed[j] for j in self.near[i]), V()) / len(self.near[i]), 0.55 * soften(self.co[i])) for i, p in enumerate(posed)]
        me.from_pydata(posed, [], self.faces)
        rest = me.attributes.new("rest", "FLOAT_VECTOR", "POINT")
        for item, p in zip(rest.data, self.co):
            item.vector = p
        if colors:
            paint = me.color_attributes.new("paint", "FLOAT_COLOR", "POINT")
            for item, p, w in zip(paint.data, self.co, self.weights):
                item.color = (*colors(p, w), 1)
        for p in me.polygons:
            p.use_smooth = True
        me.materials.append(mat)
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        if levels:
            md = o.modifiers.new("s", "SUBSURF")
            md.levels = md.render_levels = levels
        return o


def half_width(points, z, reach=0.012, keep=lambda p: True):
    return max((abs(p.x) for p in points if abs(p.z - z) < reach and keep(p)), default=0.0)


def fit_sides(points, line, low, high):
    """Draws the flanks of a garment out (or in) to `line(z)` half widths; the
    front, back and inner legs stay where they were."""
    widths = [half_width(points, p.z) for p in points]
    for i, p in enumerate(points):
        if low < p.z < high and widths[i] > 0.0:
            share = smooth01(0.45 * widths[i], 0.92 * widths[i], abs(p.x))
            points[i] = V((p.x * (1.0 + (line(p.z) / widths[i] - 1.0) * share), p.y, p.z))


def smooth01(a, b, x):
    k = min(1.0, max(0.0, (x - a) / (b - a)))
    return k * k * (3 - 2 * k)


def strands(name, roots, mat, radius):
    """roots: list of [points]"""
    curves = bpy.data.hair_curves.new(name)
    curves.add_curves([len(r) for r in roots])
    flat = [c for r in roots for p in r for c in p]
    curves.attributes["position"].data.foreach_set("vector", flat)
    rad = curves.attributes.get("radius") or curves.attributes.new("radius", "FLOAT", "POINT")
    values = [radius * (1.0 - 0.75 * i / (len(r) - 1)) for r in roots for i in range(len(r))]
    rad.data.foreach_set("value", values)
    curves.materials.append(mat)
    o = bpy.data.objects.new(name, curves)
    bpy.context.scene.collection.objects.link(o)
    return o


def load_pistol(pistol_glb, aim, up):
    seen = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=pistol_glb)
    imported = [o for o in bpy.context.scene.objects if o not in seen]
    bpy.context.view_layer.update()
    gun = next(o for o in imported if o.name.startswith("Pistol"))
    parts = [o for o in gun.children_recursive if o.type == "MESH"]

    def middle(name):
        o = next(o for o in parts if o.name.startswith(name))
        return sum((o.matrix_world @ V(c) for c in o.bound_box), V()) / 8

    front_sight, rear_sight, handle = middle("SightFront"), middle("SightRearBase"), middle("Grip")
    src_aim = (front_sight - rear_sight).normalized()
    src_up = rear_sight - handle
    points = [o.matrix_world @ v.co for o in parts for v in o.data.vertices]
    length = max(p.dot(src_aim) for p in points) - min(p.dot(src_aim) for p in points)
    spin = turn(src_aim, src_up, aim, up)
    size = 0.185 / length
    rest = {o: o.matrix_world.copy() for o in parts}

    def place(grip):
        """Put the pistol with its handle there and return its surface."""
        world = Matrix.Translation(grip) @ (spin * size).to_4x4() @ Matrix.Translation(-handle)
        corners, faces = [], []
        for o in parts:
            m = world @ rest[o]
            o.parent = None
            o.matrix_world = m
            faces.extend([[len(corners) + i for i in face.vertices] for face in o.data.polygons])
            corners.extend(m @ v.co for v in o.data.vertices)
            for slot in o.material_slots:
                p = slot.material.node_tree.nodes.get("Principled BSDF") if slot.material and slot.material.use_nodes else None
                if p:
                    p.inputs["Emission Strength"].default_value = 0.0
        for o in imported:
            if o not in parts:
                bpy.data.objects.remove(o)
        return BVHTree.FromPolygons(corners, faces)

    return place


def build(root, pistol_glb, yaw=18.0, look_at=V((-0.3, -4.0, 1.5))):
    before = set(bpy.context.scene.objects)
    man = Body(root)
    right = V((-1, 0, 0))
    aim = V((0.40, -0.66, -0.64)).normalized()
    up = (UP - aim * UP.dot(aim)).normalized()
    pelvis, neck = man.head["pelvis"], man.head["neck_01"]
    grip = V((0.0, neck.y - 0.405, neck.z - 0.590))
    place_gun = load_pistol(pistol_glb, aim, up)
    right = aim.cross(UP).normalized()
    pose(man, grip, aim, up, right, place_gun)

    waist = man.head["spine_01"].z + 0.035
    ankle = man.head["foot_l"].z
    arm_bones = ("upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky")

    def arm_weight(table):
        return sum(w for b, w in table.items() if b.startswith(arm_bones))

    def along_upper(p, side):
        s, e = man.head["upperarm_" + side], man.head["lowerarm_" + side]
        return (p - s).dot(e - s) / (e - s).length_squared

    def face_arm(f):
        return sum(arm_weight(man.weights[i]) for i in f) / len(f)

    def in_neckline(p):
        lean = (p.y - neck.y) * 0.45  # lower at the front than at the back
        return p.z > neck.z + 0.035 + lean or (math.hypot(p.x, p.y - neck.y) < 0.090 and p.z > neck.z - 0.030 + lean * 1.3)

    def shirt_keep(p, f):
        side = "l" if p.x > 0 else "r"
        if face_arm(f) > 0.45:
            s, e = man.head["upperarm_" + side], man.head["lowerarm_" + side]
            t = along_upper(p, side)
            return t < 0.66 or (t < 1.0 and (p - s.lerp(e, t)).length > 0.085 and p.z > waist)
        return p.z > waist - 0.040 and not in_neckline(p)

    shirt = Cut(man, shirt_keep)
    for i, n in shirt.rim.items():
        p = shirt.co[i]
        side = "l" if p.x > 0 else "r"
        if arm_weight(shirt.weights[i]) > 0.45:
            shirt.co[i] = p + (man.head["lowerarm_" + side] - man.head["upperarm_" + side]) * (0.66 - along_upper(p, side))
        elif p.z < waist:
            shirt.co[i] = V((p.x, p.y, waist - 0.037))
    shirt.even_edges(10)
    shirt.relax(9)

    def ease(p):
        arm = abs(p.x) > 0.21
        # loose enough at the hips to fall over the waistband
        hang = smooth01(waist + 0.10, waist + 0.01, p.z)
        return 0.0105 + (0.0 if arm else 0.017 * hang)

    shirt.swell(ease)
    shirt.relax(3, 0.4)
    # a tee hangs flat over a chest: it does not follow each pectoral
    for _ in range(40):
        new = list(shirt.co)
        for i, p in enumerate(shirt.co):
            if i not in shirt.rim and waist < p.z < neck.z - 0.07 and p.y < neck.y and abs(p.x) < 0.17:
                mean = sum((shirt.co[j] for j in shirt.near[i]), V()) / len(shirt.near[i])
                new[i] = V((p.x, min(p.y, p.y + (mean.y - p.y) * 0.8), p.z))
        shirt.co = new
    for side, sign in (("l", 1), ("r", -1)):
        s, e = man.head["upperarm_" + side], man.head["lowerarm_" + side]
        shirt.fill(s.lerp(e, 0.40), s.lerp(e, 0.66), 0.064, 0.060, lambda i, p: arm_weight(shirt.weights[i]) > 0.55 and p.x * sign > 0)
    tee = grain(material("tee", (0.070, 0.082, 0.040), 0.92), 420, (0.058, 0.068, 0.034), (0.082, 0.094, 0.048), 0.35, 0.0015)
    creases(tee, (13, 13, 30), 0.45, 0.016)
    def shoulder(p):
        joint = man.head["upperarm_" + ("l" if p.x > 0 else "r")]
        return smooth01(0.17, 0.06, (p - joint).length)

    shirt.make("shirt", tee, soften=shoulder)
    shirt.hems("hem", tee, 0.0042)

    jeans = Cut(man, lambda p, f: ankle + 0.015 < p.z < waist - 0.022 and face_arm(f) < 0.2)
    jeans.even_edges()
    jeans.relax(8)
    jeans.swell(lambda p: 0.007)
    for side, sign in (("l", 1), ("r", -1)):
        hip, knee, foot = man.head["thigh_" + side], man.head["calf_" + side], man.head["foot_" + side]
        leg = lambda i, p: p.x * sign > 0
        # A straight cut: the leg barely narrows and falls over the boot.
        jeans.fill(hip.lerp(knee, 0.18), knee, 0.090, 0.078, lambda i, p: p.x * sign > 0 and p.z < hip.z - 0.07, sign)
        jeans.fill(knee, foot, 0.079, 0.074, lambda i, p: p.x * sign > 0 and p.z < knee.z, sign)
    jeans.relax(9, 0.45)
    # no flare at the hips: the side of him runs in a straight line from belt to knee
    top, low = waist - 0.048, man.head["calf_l"].z
    half = max(abs(p.x) for p in jeans.co if abs(p.z - top) < 0.02) + 0.003
    wide = max(abs(p.x) for p in jeans.co if abs(p.z - low) < 0.02)
    for i, p in enumerate(jeans.co):
        line = half + (wide - half) * min(1.0, max(0.0, (top - p.z) / (top - low)))
        if p.z > low and abs(p.x) > line:
            jeans.co[i] = V((math.copysign(line + (abs(p.x) - line) * 0.2, p.x), p.y, p.z))
    jeans.relax(3, 0.4)
    # His sides run straight: belt and jeans are as wide as the tee hanging over
    # them, and from there the outside of each leg goes in one line to the knee.
    across = half_width(shirt.co, waist - 0.025, 0.020, lambda p: abs(p.x) < 0.24)
    knee_out = half_width(jeans.co, low, 0.015)
    fit_sides(jeans.co, lambda z: across - 0.009 + (knee_out - across + 0.007) * smooth01(waist - 0.06, low, z) if z < waist - 0.06 else across - 0.009, low, waist)

    def worn(p, w):
        base = V((0.022, 0.038, 0.072))
        side = "l" if p.x > 0 else "r"
        hip, knee = man.head["thigh_" + side], man.head["calf_" + side]
        front_of = smooth01(hip.y + 0.01, hip.y - 0.06, p.y)
        thigh = smooth01(hip.z - 0.10, hip.z - 0.22, p.z) * smooth01(knee.z + 0.04, knee.z + 0.18, p.z)
        cap = max(0.0, 1.0 - abs(p.z - knee.z) / 0.07)
        faded = front_of * max(0.9 * thigh, 0.75 * cap)
        # Whiskers: the pale creases that fan out from the fork.
        below = (hip.z - 0.055) - p.z + abs(p.x) * 0.45
        if 0.0 < below < 0.085 and 0.02 < abs(p.x) < 0.15:
            faded = max(faded, front_of * 0.7 * max(0.0, math.sin(below * 210.0)) ** 3)
        # A seam down the outside of each leg wears pale, then dark in the ditch.
        shade = base.lerp(V((0.105, 0.150, 0.230)), faded)
        mottle = math.sin(p.z * 37.0 + p.x * 71.0) * math.sin(p.z * 19.0 - p.x * 43.0)
        return tuple(shade * (1.0 + 0.09 * mottle))

    denim = painted("denim", 0.9, 420, 0.45, 1.6, 0.75, 0.002)
    creases(denim, (10, 10, 13), 0.34, 0.024)
    legs = jeans.make("jeans", denim, colors=worn)
    jeans.hems("seam", denim, 0.004)

    # orange thread, rivets and a button: what says jeans from across a room
    bpy.context.view_layer.update()
    surface = BVHTree.FromObject(legs, bpy.context.evaluated_depsgraph_get())
    thread = material("thread", (0.23, 0.105, 0.022), 0.7)
    brass = material("brass", (0.30, 0.17, 0.05), 0.35, 1.0)

    def on_cloth(x, z, off=0.0012):
        hit = surface.ray_cast(V((x, -1.0, z)), V((0, 1, 0)))
        return None if hit[0] is None else hit[0] + hit[1] * off

    def stitch(path, gap=0.0, stuff=None, thick=0.0013):
        points = []
        for (x0, z0), (x1, z1) in zip(path, path[1:]):
            for k in range(8):
                at = on_cloth(x0 + (x1 - x0) * k / 8, z0 + (z1 - z0) * k / 8 - gap)
                if at:
                    points.append(at)
        curve = bpy.data.curves.new("stitch", "CURVE")
        curve.dimensions = "3D"
        curve.bevel_depth = thick
        spline = curve.splines.new("POLY")
        spline.points.add(len(points) - 1)
        for point, at in zip(spline.points, points):
            point.co = (*at, 1)
        curve.materials.append(stuff or thread)
        bpy.context.scene.collection.objects.link(bpy.data.objects.new("stitch", curve))

    ditch = material("ditch", (0.006, 0.010, 0.020), 0.9)

    def stud(x, z, radius, off=0.002):
        at = on_cloth(x, z, off)
        if at:
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=2, radius=radius)
            me = bpy.data.meshes.new("stud")
            bm.to_mesh(me)
            bm.free()
            me.materials.append(brass)
            o = bpy.data.objects.new("stud", me)
            o.location = at
            bpy.context.scene.collection.objects.link(o)

    # The waistband: two rows of thread across the top, loops and the button.
    band = [(x, waist - 0.052) for x in (-0.14, -0.09, -0.045, 0.0, 0.045, 0.09, 0.14)]
    stitch(band)
    stitch(band, -0.009)
    for x in (-0.095, 0.095):
        stitch([(x, waist - 0.036), (x, waist - 0.064)], 0.0, ditch, 0.0046)
    stitch([(0.016, waist - 0.060), (0.017, waist - 0.150), (0.008, waist - 0.178), (-0.004, waist - 0.186)])
    stitch([(-0.003, waist - 0.060), (-0.003, waist - 0.186)])
    for sign in (1, -1):
        pocket = [(sign * 0.052, waist - 0.066), (sign * 0.060, waist - 0.114), (sign * 0.086, waist - 0.150), (sign * 0.122, waist - 0.165), (sign * 0.160, waist - 0.168)]
        # The mouth of the pocket: a dark slot with two rows of thread under it.
        stitch(pocket, -0.006, ditch, 0.0042)
        stitch(pocket)
        stitch(pocket, 0.009)
        stud(sign * 0.053, waist - 0.074, 0.0046)
        stud(sign * 0.150, waist - 0.168, 0.0036)
    # The little coin pocket inside the right hand one.
    stitch([(-0.070, waist - 0.078), (-0.074, waist - 0.118), (-0.116, waist - 0.120), (-0.120, waist - 0.080)])

    # A wide leather belt: it carries the line of the waist straight down.
    strap = Cut(man, lambda p, f: waist - 0.070 < p.z < waist - 0.028 and face_arm(f) < 0.2)
    strap.even_edges()
    strap.relax(8)
    strap.swell(lambda p: 0.0125)
    fit_sides(strap.co, lambda z: across - 0.006, waist - 0.09, waist)
    belt = grain(material("belt", (0.022, 0.013, 0.008), 0.45), 260, (0.015, 0.009, 0.006), (0.032, 0.019, 0.011), 0.25, 0.001)
    worn_belt = strap.make("belt", belt)
    strap.hems("belt_edge", belt, 0.0035)
    bpy.context.view_layer.update()
    over_belt = BVHTree.FromObject(worn_belt, bpy.context.evaluated_depsgraph_get())
    hit = over_belt.ray_cast(V((0.004, -1.0, waist - 0.048)), V((0, 1, 0)))
    if hit[0] is not None:
        steel = material("buckle", (0.32, 0.30, 0.27), 0.32, 1.0)
        for x, z, w, h in ((0.0, 0.021, 0.062, 0.008), (0.0, -0.021, 0.062, 0.008), (-0.027, 0.0, 0.008, 0.05), (0.027, 0.0, 0.008, 0.05), (0.008, 0.0, 0.040, 0.006)):
            bm = bmesh.new()
            bmesh.ops.create_cube(bm, size=1.0)
            bmesh.ops.scale(bm, vec=(w, 0.006, h), verts=bm.verts)
            me = bpy.data.meshes.new("buckle")
            bm.to_mesh(me)
            bm.free()
            me.materials.append(steel)
            o = bpy.data.objects.new("buckle", me)
            o.location = hit[0] + V((x, -0.005, z))
            bpy.context.scene.collection.objects.link(o)

    boots = Cut(man, lambda p, f: p.z < ankle + 0.11)
    boots.even_edges()
    boots.relax(8)
    boots.swell(lambda p: 0.012)
    leather = grain(material("boot", (0.05, 0.028, 0.014), 0.55), 40, (0.035, 0.020, 0.010), (0.075, 0.043, 0.022), 0.3, 0.003)
    boots.make("boots", leather)

    # ---- the face asks what on earth he is doing here
    eyes = {s: man.centre("joint-%s-eye" % s) for s in ("l", "r")}
    eye_z = (eyes["l"].z + eyes["r"].z) / 2
    head_ids = [i for i in {i for f in man.faces["body"] for i in f} if man.weights[i].get("head", 0) > 0.5]
    front = min(man.verts[i].y for i in head_ids if abs(man.verts[i].z - eye_z + 0.045) < 0.02)
    mouth_z = eye_z - 0.070

    def pull(at, radius, move, only=lambda p: True):
        for i in head_ids:
            p = man.verts[i]
            d = (p - at).length
            if d < radius and only(p):
                man.verts[i] = p + move * smooth01(0.0, 1.0, 1 - d / radius)

    for s, sign in (("l", 1), ("r", -1)):
        pull(V((sign * 0.056, front + 0.055, mouth_z - 0.022)), 0.045, V((sign * 0.0075, 0, -0.002)))
    pull(V((0, front + 0.012, mouth_z - 0.038)), 0.035, V((0, -0.0030, 0.0015)))
    def skin_paint(p, w):
        base = V((0.43, 0.215, 0.135))
        if w.get("head", 0) + w.get("neck_01", 0) > 0.5:
            # stubble shadow, warmer nose and cheeks, lips
            beard = smooth01(mouth_z + 0.028, mouth_z + 0.004, p.z) * smooth01(neck.z - 0.01, neck.z + 0.04, p.z) * smooth01(neck.y + 0.03, neck.y - 0.02, p.y)
            base = base.lerp(V((0.15, 0.100, 0.085)), 0.70 * beard)
            lip = smooth01(0.030, 0.018, abs(p.x)) * smooth01(0.012, 0.004, abs(p.z - mouth_z)) * smooth01(front + 0.030, front + 0.014, p.y)
            base = base.lerp(V((0.28, 0.10, 0.085)), 0.5 * lip)
            flush = max(0.0, 1.0 - (V((abs(p.x), p.y, p.z)) - V((0.040, front + 0.02, eye_z - 0.038))).length / 0.035)
            base = base.lerp(V((0.45, 0.155, 0.110)), 0.45 * flush)
            if scalp(p) > 0:
                base = base.lerp(V((0.11, 0.065, 0.042)), (0.45 + 0.35 * smooth01(eye_z + 0.07, eye_z + 0.11, p.z)) * scalp(p))
        return tuple(base)

    def scalp(p):
        behind = smooth01(front + 0.040, front + 0.120, p.y)
        temple = 0.014 * smooth01(0.028, 0.055, abs(p.x)) * (1.0 - smooth01(front + 0.030, front + 0.060, p.y))
        line = eye_z + 0.064 + temple - 0.078 * behind
        # above the ear the line runs level, with a short sideburn, and drops to the nape behind it
        side = smooth01(0.050, 0.066, abs(p.x))
        burn = smooth01(front + 0.060, front + 0.074, p.y) * (1.0 - smooth01(front + 0.080, front + 0.092, p.y))
        level = eye_z + 0.032 - 0.028 * burn - 0.055 * smooth01(front + 0.105, front + 0.150, p.y)
        line += (max(line, level) - line) * side
        line += 0.0022 * math.sin(p.x * 310 + p.y * 260) + 0.0015 * math.sin(p.x * 790 + p.y * 640)
        return smooth01(line - 0.010, line + 0.014, p.z)

    def body_keep(p, f):
        side = "l" if p.x > 0 else "r"
        if face_arm(f) > 0.45:
            return along_upper(p, side) > 0.60
        return p.z > neck.z - 0.16 and (p.z > neck.z + 0.02 or abs(p.x) < 0.095)

    skin_mat = painted("skin", 0.55, 130, 0.86, 1.10, 0.35, 0.0012)
    b = skin_mat.node_tree.nodes["Principled BSDF"]
    b.inputs["Subsurface Weight"].default_value = 1.0
    b.inputs["Subsurface Scale"].default_value = 0.004
    skin = Cut(man, body_keep)
    skin.make("skin", skin_mat, 2, skin_paint)

    head_turn = man.turned("head")
    look_rest = look_at.copy()
    yaw_turn = rot((0, 0, 1), yaw)
    white = material("sclera", (0.52, 0.45, 0.42), 0.12)
    iris = material("iris", (0.085, 0.040, 0.014), 0.08)
    pupil = material("pupil", (0.002, 0.002, 0.002), 0.05)
    for s in ("l", "r"):
        at = man.carry("head", eyes[s] + V((0, -0.0017, 0)))
        gaze = (yaw_turn.transposed() @ look_rest - at).normalized()
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=64, v_segments=48, radius=0.0125)
        me = bpy.data.meshes.new("eye")
        bm.to_mesh(me)
        bm.free()
        for m in (white, iris, pupil):
            me.materials.append(m)
        spin = V((0, 0, 1)).rotation_difference(gaze).to_matrix()
        for p in me.polygons:
            angle = math.degrees(p.center.normalized().angle(V((0, 0, 1))))
            p.material_index = 2 if angle < 11 else (1 if angle < 28 else 0)
            p.use_smooth = True
        for v in me.vertices:
            v.co = at + spin @ v.co
        bpy.context.scene.collection.objects.link(bpy.data.objects.new("eye", me))

    # ---- hair: a grown-out service crop, brows pinched up, two days of stubble
    faces = [f for f in man.faces["body"] if all(man.weights[i].get("head", 0) > 0.4 for i in f)]
    tree = BVHTree.FromPolygons(man.verts, faces)
    triangles = [(man.verts[f[0]], man.verts[f[k]], man.verts[f[k + 1]]) for f in faces for k in range(1, len(f) - 1)]
    areas = [(b - a).cross(c - a).length for a, b, c in triangles]
    total = sum(areas)

    def scatter(count, mask):
        made = 0
        acc, k = 0.0, 0
        step = total / count
        for a, b, c in triangles:
            acc += (b - a).cross(c - a).length
            while acc > step:
                acc -= step
                u, v = rnd.random(), rnd.random()
                if u + v > 1:
                    u, v = 1 - u, 1 - v
                p = a + (b - a) * u + (c - a) * v
                if rnd.random() < mask(p):
                    n = (b - a).cross(c - a).normalized()
                    yield p, n

    def place(points):
        return [man.carry("head", p) for p in points]

    hair_mat = material("hair", (0.028, 0.016, 0.009), 0.62)
    hairs = []
    # cropped close at the sides, fading down to skin
    def growth(p):
        return scalp(p) * (0.12 + 0.88 * smooth01(eye_z + 0.035, eye_z + 0.092, p.z + 0.035 * smooth01(front + 0.09, front + 0.19, p.y)))

    for p, n in scatter(520000, growth):
        top = smooth01(eye_z + 0.075, eye_z + 0.115, p.z)
        flow = V((0.75 * top, 0.45, 0.15 * top - 0.9 * (1 - top))).normalized()
        flow = (flow - n * flow.dot(n)).normalized()
        fade = smooth01(eye_z + 0.02, eye_z + 0.085, p.z)
        length = (0.0016 + 0.0035 * fade + 0.0060 * top) * rnd.uniform(0.6, 1.35)
        lift = 0.30 + 0.45 * top
        jitter = V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * 0.36
        d1 = (flow + n * lift + jitter).normalized()
        d2 = (flow + n * (lift * 0.25) + jitter).normalized()
        a = p + d1 * length * 0.5
        hairs.append(place([p - n * 0.0006, a, a + d2 * length * 0.5]))
    strands("hair", hairs, hair_mat, 0.00013)

    def jaw(p):
        k = smooth01(mouth_z + 0.024, mouth_z + 0.004, p.z) * smooth01(neck.z + 0.0, neck.z + 0.045, p.z) * smooth01(neck.y + 0.02, neck.y - 0.02, p.y)
        lips = abs(p.x) < 0.027 and abs(p.z - mouth_z) < 0.010
        return 0.0 if lips else k

    stubble = []
    for p, n in scatter(95000, jaw):
        d = (n + V((0, 0, -0.6))).normalized()
        stubble.append(place([p, p + d * rnd.uniform(0.0008, 0.0018)]))
    strands("stubble", stubble, hair_mat, 0.00007)

    brows = []
    for s, sign in (("l", 1), ("r", -1)):
        e = eyes[s]
        lift = 0.0008 if s == "l" else 0.0
        line = [(0.007, 0.0095), (0.020, 0.0150), (0.032, 0.0202), (0.044, 0.0222), (0.055, 0.0192)]
        for _ in range(760):
            t = rnd.random() ** 1.1
            k = t * (len(line) - 1)
            i = min(int(k), len(line) - 2)
            f = k - i
            x = line[i][0] * (1 - f) + line[i + 1][0] * f
            z = line[i][1] * (1 - f) + line[i + 1][1] * f + lift * (1 - t)
            x += rnd.uniform(-0.0015, 0.0015)
            z += rnd.gauss(0, 0.0023) * (1.0 - 0.55 * t)
            at = V((sign * x, e.y - 0.018, e.z + z))
            near = min(head_ids, key=lambda i: (man.verts[i] - man.express[i] - at).length_squared)
            hit = tree.ray_cast(V((sign * x, e.y - 0.2, e.z + z + man.express[near].z)), V((0, 1, 0)))
            if hit[0] is None:
                continue
            n = hit[1]
            way = V((sign * 1.0, 0, 0.55 - 1.1 * t)).normalized()
            way = (way - n * way.dot(n)).normalized()
            d = (way + n * 0.25).normalized()
            start = hit[0] + n * 0.0001
            brows.append(place([start, start + d * rnd.uniform(0.004, 0.0075)]))
    strands("brows", brows, hair_mat, 0.00012)

    # the lids' own edge: without lashes the eyes are two beads in the skin
    lashes = []
    for s in ("l", "r"):
        upper = {}
        for i in head_ids:
            p = man.verts[i]
            dx, dz = p.x - eyes[s].x, p.z - eyes[s].z
            if (p - eyes[s]).length < 0.022 and p.y < eyes[s].y - 0.0085 and dz > 0 and abs(dx) < 0.016:
                key = int((dx + 0.016) / 0.0032)
                if key not in upper or dz < upper[key].z - eyes[s].z:
                    upper[key] = p
        line = [upper[k] for k in sorted(upper)]
        for a, b in zip(line, line[1:]):
            for _ in range(22):
                p = a.lerp(b, rnd.random()) + V((0, -0.0006, 0))
                d = V((rnd.uniform(-0.2, 0.2), -1.0, 0.25 + rnd.uniform(-0.15, 0.15))).normalized()
                lashes.append(place([p, p + d * 0.0022, p + d * 0.0034 + V((0, 0, 0.0012))]))
    strands("lashes", lashes, hair_mat, 0.00012)

    made = [o for o in bpy.context.scene.objects if o not in before]
    pivot = bpy.data.objects.new("hero", None)
    bpy.context.scene.collection.objects.link(pivot)
    for o in made:
        o.parent = pivot
    pivot.rotation_euler.z = math.radians(yaw)
    return pivot
