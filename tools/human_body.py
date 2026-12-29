"""Everybody's body: the MakeHuman base mesh (CC0), bent onto the game's skeleton.

`human_base/hm08.npz` holds a man's and a woman's mesh, its bone weights, a few
faces and their expressions (see extract_human.py).  Here it is re-proportioned
to the rig's joints, smoothed and thickened where it wears cloth ("fatigues" for
guards, "suit" for everybody else), and cut into one rigid piece per joint, with
a generous overlap so a bent knee or elbow does not open.

Everything is in the game's axes: metres, Y up, facing -Z, feet on the ground.
"""
from pathlib import Path

import math

import numpy as np

SOURCE = Path(__file__).parent / "human_base/hm08.npz"
# The rig, standing: see character_visual.gd.
HIPS = 0.89
HEAD = HIPS + 0.79
# (distance from the centre line, height) for each sex.
SHOULDERS = {"men": (0.215, HIPS + 0.53), "women": (0.185, HIPS + 0.52)}
ELBOWS = {"men": (0.235, HIPS + 0.24), "women": (0.205, HIPS + 0.23)}
HIP_XS = {"men": 0.11, "women": 0.103}
SHOULDER, ELBOW, HIP_X = SHOULDERS["men"], ELBOWS["men"], HIP_XS["men"]
KNEE = HIPS - 0.42
ANKLE = KNEE - 0.365
EYE = HEAD + 0.023
FACE_Z = 0.034  # how far back the head sits so it balances on the neck


def joint_of(part, sex="men"):
    """Where the joint a part hangs from is, so its vertices can be made local to it."""
    side = {"L": -1.0, "R": 1.0}.get(part[-1:], 0.0)
    stem = part[:-1].removesuffix("F")
    if side and stem in ("TacArm", "UpperArm"):
        return np.array((side * SHOULDERS[sex][0], SHOULDERS[sex][1], 0.0))
    if side and stem in ("TacSleeve", "Glove", "Forearm", "Hand", "OpenHand"):
        return np.array((side * ELBOWS[sex][0], ELBOWS[sex][1], 0.0))
    if side and stem in ("Cargo", "Thigh"):
        return np.array((side * HIP_XS[sex], HIPS, 0.0))
    if side and stem in ("Greave", "Shin"):
        return np.array((side * HIP_XS[sex], KNEE, 0.0))
    if part.startswith(("Head", "Sclera", "Iris", "TacHair", "Hair", "Beard", "Moustache", "Goatee")):
        return np.array((0.0, HEAD, 0.0))
    return np.array((0.0, HIPS, 0.0))


def smooth01(x, low, high):
    t = np.clip((x - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def rotation_between(a, b):
    a = a / np.linalg.norm(a)
    b = b / np.linalg.norm(b)
    v = np.cross(a, b)
    c = float(np.dot(a, b))
    k = np.array(((0, -v[2], v[1]), (v[2], 0, -v[0]), (-v[1], v[0], 0)))
    return np.eye(3) + k + k @ k / (1.0 + c)


def about(axis, angle):
    axis = axis / np.linalg.norm(axis)
    k = np.array(((0, -axis[2], axis[1]), (axis[2], 0, -axis[0]), (-axis[1], axis[0], 0)))
    return np.eye(3) + np.sin(angle) * k + (1 - np.cos(angle)) * k @ k


def finer(points, normals, faces):
    """Splits every face in four, rounding the new points out along the normals.

    Returns the new points, normals and faces, and a function that carries any
    other per-vertex array over to them.
    """
    groups, made, out = [], {}, []
    count = len(points)

    def middle(members):
        key = tuple(sorted(members))
        if key not in made:
            made[key] = count + len(groups)
            groups.append(key)
        return made[key]

    for face in faces:
        ring = [int(v) for v in face]
        edges = [middle((ring[i], ring[(i + 1) % len(ring)])) for i in range(len(ring))]
        if len(ring) == 3:
            out += [(ring[i], edges[i], edges[i - 1]) for i in range(3)] + [tuple(edges)]
        else:
            centre = middle(ring)
            out += [(ring[i], edges[i], centre, edges[i - 1]) for i in range(len(ring))]

    def carry(values):
        return np.concatenate((values, np.array([values[list(g)].mean(axis=0) for g in groups])))

    bent = []
    for g in groups:
        flat = points[list(g)].mean(axis=0)
        # Phong tessellation: the mean of the flat point laid on each parent's tangent plane.
        laid = [flat - np.dot(flat - points[v], normals[v]) * normals[v] for v in g]
        bent.append(flat + 0.75 * (np.mean(laid, axis=0) - flat))
    turned = carry(normals)
    turned /= np.maximum(np.linalg.norm(turned, axis=1, keepdims=True), 1e-9)
    return np.concatenate((points, np.array(bent))), turned, np.array(out), carry


def smooth_edge(vertices, faces, rounds=6):
    """Rounds off the open edge of a cut piece, which otherwise follows the quads in steps."""
    seen = {}
    for face in faces:
        for i in range(len(face)):
            pair = (int(face[i]), int(face[(i + 1) % len(face)]))
            key = (min(pair), max(pair))
            seen[key] = seen.get(key, 0) + 1
    beside = {}
    for (a, b), count in seen.items():
        if count == 1:
            beside.setdefault(a, []).append(b)
            beside.setdefault(b, []).append(a)
    out = vertices.copy()
    for _ in range(rounds):
        moved = out.copy()
        for vertex, others in beside.items():
            moved[vertex] = 0.5 * out[vertex] + 0.5 * out[others].mean(axis=0)
        out = moved
    return out


def straighten(vertices, top, bottom, length, amount, end=(0.0, 0.0)):
    """Turns muscle into a sleeve or trouser leg: draws the piece toward a plain taper.

    The piece hangs straight down from its joint; `top` and `bottom` are the radii
    at the joint and `length` below it, `amount` (per vertex) is how far to go, and
    `end` is where (x, z) the bone has got to by then.
    """
    out = vertices.copy()
    y = out[:, 1]
    # About the bone itself, so the piece above and the one below meet on one axis.
    centre = np.clip(-y / length, 0.0, 1.0)[:, None] * np.array(end)
    spread = out[:, (0, 2)] - centre
    radius = np.maximum(np.linalg.norm(spread, axis=1), 1e-9)
    wanted = top + (bottom - top) * np.clip(-y / length, 0.0, 1.0)
    new = radius + (wanted - radius) * amount
    out[:, (0, 2)] = centre + spread * (new / radius)[:, None]
    return out


class Body:
    """One sex's body, posed on the rig; `outfit` is "fatigues" or "suit"."""

    def __init__(self, sex="men", outfit="fatigues"):
        self.sex, self.outfit = sex, outfit
        data = np.load(SOURCE)
        self.faces = data["faces"]
        self.bones = [str(b) for b in data["bones"]]
        self.weights = data["weights"].astype(np.float64)
        self.lips = data["lips"].astype(np.float64)
        shapes = data[sex + "_shapes"].astype(np.float64)
        eyes = data[sex + "_eyes"].astype(np.float64)
        joints = dict(zip((str(n) for n in data[sex + "_joint_names"]), data[sex + "_joints"].astype(np.float64)))
        # Decimetres facing +Z to metres facing -Z, eyes and ankles at the rig's heights.
        ankle = joints["calf_l.tail"][1]
        self.scale = (EYE - ANKLE) / (eyes[0][0][1] - ankle)
        offset = np.array((0.0, ANKLE - ankle * self.scale, 0.0))
        turn = np.array((-self.scale, self.scale, -self.scale))
        self.morphs = {str(n): d * turn for n, d in zip(data["morph_names"], data["morphs"].astype(np.float64))}
        self.joints = {name: p * turn + offset for name, p in joints.items()}
        shapes = shapes * turn + offset
        self.eyes_source = eyes * turn + offset
        head = self.weight("head")
        # Only the head differs between the faces, fading out down the neck.  The
        # morphs also change stature, so each face is brought to the same eye line.
        drop = [eyes[i].mean(axis=0) - eyes[0].mean(axis=0) for i in range(len(shapes))]
        self.eyes_source = [self.eyes_source[i] - drop[i] * turn for i in range(len(shapes))]
        self.shapes = [shapes[0] + (s - drop[i] * turn - shapes[0]) * head[:, None] for i, s in enumerate(shapes)]
        self.transforms = self.pose()
        self.posed = [self.bend(shape) for shape in self.shapes]
        if outfit == "suit":
            # The same body with its hands hanging idle.
            gripping = self.transforms
            self.transforms = self.pose(True)
            self.idle = self.bend(self.shapes[0])
            self.transforms = gripping
        self.eyes = [self.trunk(pair) for pair in self.eyes_source]
        self.normals = None
        self.dress()

    def weight(self, *names):
        out = np.zeros(len(self.weights))
        for column, bone in enumerate(self.bones):
            if bone.startswith(names):
                out += self.weights[:, column]
        return out

    def trunk(self, points):
        """Pelvis, spine, neck and head stay upright: only their heights are remapped."""
        j = self.joints
        hip, knee = j["thigh_l.head"][1], j["thigh_l.tail"][1]
        shoulder, eye = j["upperarm_l.head"][1], self.eyes_source[0][0][1]
        chin = eye - 0.125
        out = np.array(points, dtype=np.float64)
        y = out[:, 1].copy()
        out[:, 1] = np.interp(y, (ANKLE, knee, hip, shoulder, chin, eye, eye + 1.0),
                              (ANKLE, KNEE, HIPS, SHOULDERS[self.sex][1], EYE - 0.125, EYE, EYE + 1.0))
        out[:, 2] += FACE_Z * smooth01(y, shoulder, chin)
        if self.sex == "women":
            # This mesh stands with the waist pushed forward, which under a jacket reads as a belly.
            height = out[:, 1]
            out[:, 2] += 0.032 * smooth01(height, HIPS, HIPS + 0.2) * (1.0 - smooth01(height, HIPS + 0.42, HIPS + 0.58))
        return out

    def segment(self, source_head, source_tail, target_head, target_tail, girth=1.0):
        """A limb bone: aim it where the rig's limb points and stretch it to length."""
        along = source_tail - source_head
        length = np.linalg.norm(along)
        along = along / length
        turn = rotation_between(along, target_tail - target_head)
        stretch = np.linalg.norm(target_tail - target_head) / length
        matrix = turn @ (girth * np.eye(3) + (stretch - girth) * np.outer(along, along))
        return matrix, target_head - matrix @ source_head

    # How far each joint of each finger turns: closed on a grip, or hanging idle.
    GRIP = {finger: (0.55, 0.85, 0.60) for finger in ("index", "middle", "ring", "pinky")}
    AT_REST = {"index": (0.12, 0.22, 0.14), "middle": (0.18, 0.32, 0.20), "ring": (0.24, 0.40, 0.24), "pinky": (0.30, 0.46, 0.26)}
    # Idle fingers also lie together: how much of their splay from the middle one closes.
    GATHER = 0.6
    # An idle thumb also comes in beside the forefinger.
    THUMB_IN = 0.38

    def pose(self, at_rest=False):
        j = self.joints
        out = {}
        (across, high), (out_x, low), hip_x = SHOULDERS[self.sex], ELBOWS[self.sex], HIP_XS[self.sex]
        for tag, side in (("l", -1.0), ("r", 1.0)):
            shoulder = np.array((side * across, high, 0.0))
            elbow = np.array((side * out_x, low, 0.0))
            wrist = np.array((side * (out_x + 0.004), low - 0.262, -0.012))
            hip = np.array((side * hip_x, HIPS, 0.0))
            knee = np.array((side * hip_x, KNEE, 0.0))
            ankle = np.array((side * hip_x, ANKLE, 0.0))
            out["upperarm_" + tag] = self.segment(j["upperarm_%s.head" % tag], j["upperarm_%s.tail" % tag], shoulder, elbow)
            out["lowerarm_" + tag] = self.segment(j["lowerarm_%s.head" % tag], j["lowerarm_%s.tail" % tag], elbow, wrist)
            out["thigh_" + tag] = self.segment(j["thigh_%s.head" % tag], j["thigh_%s.tail" % tag], hip, knee)
            out["calf_" + tag] = self.segment(j["calf_%s.head" % tag], j["calf_%s.tail" % tag], knee, ankle)
            # The hand rides the forearm; the fingers close part way, as on a grip.
            forearm = rotation_between(j["lowerarm_%s.tail" % tag] - j["lowerarm_%s.head" % tag], wrist - elbow)
            hand = (forearm, wrist - forearm @ j["lowerarm_%s.tail" % tag])
            out["hand_" + tag] = hand
            knuckles = j["pinky_01_%s.head" % tag] - j["index_01_%s.head" % tag]
            thumb = j["thumb_03_%s.tail" % tag]
            middle = j["middle_01_%s.tail" % tag] - j["middle_01_%s.head" % tag]
            for finger in ("index", "middle", "ring", "pinky"):
                parent = hand
                for number, bend in enumerate((self.AT_REST if at_rest else self.GRIP)[finger]):
                    bone = "%s_%02d_%s" % (finger, number + 1, tag)
                    root = j[bone + ".head"]
                    tip = j[bone + ".tail"]
                    # Curl toward the palm side, which is where the thumb is.
                    one, other = about(knuckles, bend), about(knuckles, -bend)
                    curl = one if np.linalg.norm(root + one @ (tip - root) - thumb) < np.linalg.norm(root + other @ (tip - root) - thumb) else other
                    if at_rest and number == 0 and finger != "middle":
                        palm = np.cross(knuckles, middle)
                        palm = palm / np.linalg.norm(palm)
                        mine, theirs = (v - palm * np.dot(v, palm) for v in (tip - root, middle))
                        splay = np.arccos(np.clip(np.dot(mine, theirs) / np.linalg.norm(mine) / np.linalg.norm(theirs), -1.0, 1.0))
                        curl = curl @ about(np.cross(mine, theirs), self.GATHER * splay)
                    matrix = parent[0] @ curl
                    anchor = parent[0] @ root + parent[1]
                    parent = (matrix, anchor - matrix @ root)
                    out[bone] = parent
            held = hand
            if at_rest:
                root = j["thumb_01_%s.head" % tag]
                along = j["thumb_03_%s.tail" % tag] - root
                toward = j["index_02_%s.head" % tag] - root
                matrix = hand[0] @ about(np.cross(along, toward), self.THUMB_IN)
                anchor = hand[0] @ root + hand[1]
                held = (matrix, anchor - matrix @ root)
            for number in (1, 2, 3):
                out["thumb_%02d_%s" % (number, tag)] = held
        return out

    def bend(self, shape):
        """Linear blend skinning, once: the rig itself moves rigid pieces."""
        upright = self.trunk(shape)
        out = np.zeros_like(shape)
        for column, bone in enumerate(self.bones):
            w = self.weights[:, column]
            if bone.startswith("ball_"):
                bone = "calf_" + bone[-1]
            elif bone.startswith("foot_"):
                bone = "calf_" + bone[-1]
            if bone in self.transforms:
                matrix, shift = self.transforms[bone]
                moved = shape @ matrix.T + shift
            else:
                moved = upright
            out += moved * w[:, None]
        return out

    def vertex_normals(self, points):
        normals = np.zeros_like(points)
        a, b, c, d = (points[self.faces[:, i]] for i in range(4))
        face = np.cross(c - a, d - b)
        for i in range(4):
            np.add.at(normals, self.faces[:, i], face)
        normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-12)
        # Point outwards whatever the winding: the crown's normal must look up.
        if normals[np.argmax(points[:, 1]), 1] < 0:
            normals = -normals
        return normals

    def neighbours_mean(self, values):
        total = np.zeros_like(values)
        count = np.zeros(len(values))
        for i in range(4):
            a, b = self.faces[:, i], self.faces[:, (i + 1) % 4]
            np.add.at(total, a, values[b])
            np.add.at(total, b, values[a])
            np.add.at(count, a, 1)
            np.add.at(count, b, 1)
        return total / count.reshape((-1,) + (1,) * (values.ndim - 1))

    def dress(self):
        """Turns bare anatomy into fatigues: smoothed, thickened and creased."""
        head = self.weight("head", "neck")
        hand = self.weight("hand_", "index_", "middle_", "ring_", "pinky_", "thumb_")
        cloth = np.clip(1.0 - head * 1.4 - hand * 1.4, 0.0, 1.0)
        base = self.posed[0]
        y = base[:, 1]
        thigh, calf = self.weight("thigh_"), self.weight("calf_")
        forearm = self.weight("lowerarm_")
        # Cloth hides the muscle under it, and hangs furthest off the chest's
        # hollows, the small of the back and the groin.
        smooth = base.copy()
        strength = cloth * (0.55 + 0.45 * smooth01(y, HIPS + 0.22, HIPS - 0.02) * smooth01(y, KNEE - 0.1, KNEE + 0.2))
        for index in range(60):
            step = 0.62 if index % 2 == 0 else -0.60  # Taubin: smooths without shrinking
            smooth = smooth + (self.neighbours_mean(smooth) - smooth) * (step * strength)[:, None]
        for index in range(6):
            groin = cloth * np.exp(-(((y - (HIPS - 0.06)) / 0.09) ** 2)) * np.exp(-((base[:, 0] / 0.09) ** 2))
            smooth = smooth + (self.neighbours_mean(smooth) - smooth) * (0.6 * groin)[:, None]
        suit = self.outfit == "suit"
        if suit:
            thickness = cloth * (0.009 + 0.010 * thigh + 0.007 * calf + 0.001 * forearm)
        else:
            thickness = cloth * (0.011 + 0.006 * np.exp(-(((y - (HIPS + 0.14)) / 0.10) ** 2)) + 0.012 * thigh + 0.014 * calf - 0.001 * forearm)
        thickness += 0.0022 * np.clip(hand * 1.5, 0.0, 1.0)
        if suit:
            # A trouser leg hangs straight to the shoe instead of following the ankle.
            thickness += 0.012 * calf * np.exp(-(((y - (ANKLE + 0.04)) / 0.09) ** 2))
        else:
            # Trousers bloused over the boot top.
            thickness += 0.013 * calf * np.exp(-(((y - (ANKLE + 0.125)) / 0.028) ** 2))
        for _ in range(3):
            thickness = self.neighbours_mean(thickness)
        # Creases where cloth bunches: elbows, knees, waist, ankles.
        angle = np.arctan2(base[:, 0], base[:, 2])
        creases = np.zeros(len(y))
        for height, spread, depth in ((ELBOW[1] + 0.01, 0.045, 0.0042), (KNEE + 0.03, 0.055, 0.0048),
                                      (HIPS + 0.09, 0.050, 0.0032), (ANKLE + 0.14, 0.045, 0.0060)):
            creases += depth * np.exp(-(((y - height) / spread) ** 2)) * np.sin((y - height) * 210.0 + 2.6 * np.sin(angle * 2.0 + height * 9.0))
        thickness += creases * cloth * (0.55 if suit else 1.0)
        shift = smooth - base
        normals = self.vertex_normals(smooth)
        self.posed = [p + shift + normals * thickness[:, None] for p in self.posed]
        self.normals = normals

    def cut(self):
        """{part: (vertices local to its joint, faces, material, vertex shade)}"""
        def per_face(values):
            return values[self.faces].mean(axis=1)

        head = per_face(self.weight("head"))
        neck = per_face(self.weight("neck"))
        height = per_face(self.posed[0][:, 1])
        parts = {}

        def add(name, chosen, material, variant=0, shade=None, tuck=None):
            faces = self.faces[chosen]
            used, index = np.unique(faces, return_inverse=True)
            vertices = self.posed[variant][used] - joint_of(name)
            if tuck is not None:  # the overlapped edge goes under its neighbour
                vertices = vertices - self.normals[used] * tuck[used][:, None]
            colour = np.ones((len(used), 3)) if shade is None else shade[used]
            if name.startswith("TacArm"):
                # As with the suit: nothing at the head of the sleeve may swing out past the shoulder.
                side = -1.0 if name.endswith("L") else 1.0
                vertices = straighten(vertices, 0.056, 0.045, 0.29, smooth01(-vertices[:, 1], -0.010, 0.040),
                                      (side * (ELBOW[0] - SHOULDER[0]), 0.0))
                vertices[:, 1] = np.where(vertices[:, 1] > 0.0, vertices[:, 1] * 0.40, vertices[:, 1])
                top = smooth01(vertices[:, 1], -0.095, -0.055)
                away = np.maximum(np.hypot(vertices[:, 1], vertices[:, 2]), 1e-9)
                keep = np.minimum(1.0, 0.054 / away)
                vertices[:, 1:] *= (1.0 + (keep - 1.0) * top)[:, None]
                # The top of the sleeve stays inside the shoulder instead of capping it.
                vertices[:, (0, 2)] *= (1.0 - 0.20 * smooth01(vertices[:, 1], -0.060, 0.030))[:, None]
                vertices = smooth_edge(vertices, index.reshape(faces.shape))
            parts[name] = (vertices, index.reshape(faces.shape), material, colour, {})

        skull = (head + neck >= 0.45)
        neckline = head + neck >= 0.22
        collar = 0.0035 * (1.0 - smooth01(self.weight("head", "neck"), 0.35, 0.75))
        waist = 0.0025 * smooth01(self.posed[0][:, 1], HIPS + 0.055, HIPS + 0.068)
        arm = {t: per_face(self.weight("upperarm_" + t)) for t in "lr"}
        fore = {t: per_face(self.weight("lowerarm_" + t)) for t in "lr"}
        hand = {t: per_face(self.weight("hand_" + t) + sum(self.weight("%s_%02d_%s" % (f, n, t)) for f in ("index", "middle", "ring", "pinky", "thumb") for n in (1, 2, 3))) for t in "lr"}
        thigh = {t: per_face(self.weight("thigh_" + t)) for t in "lr"}
        calf = {t: per_face(self.weight("calf_" + t)) for t in "lr"}
        foot = per_face(self.weight("foot_", "ball_"))
        trunk = ~skull & (foot < 0.5)
        for t in "lr":
            trunk &= (arm[t] < 0.62) & (fore[t] + hand[t] < 0.3) & (thigh[t] < 0.65) & (calf[t] < 0.3)
        shoulder = 0.010 * smooth01(self.weight("upperarm_"), 0.25, 0.60)
        add("TacChest", trunk & (height >= HIPS + 0.062), "jacket", tuck=shoulder)
        add("TacPelvis", trunk & (height < HIPS + 0.090), "trousers", tuck=waist)
        for t, tag in (("l", "L"), ("r", "R")):
            add("TacArm" + tag, arm[t] >= 0.42, "jacket")
            add("TacSleeve" + tag, (fore[t] >= 0.30) & (hand[t] < 0.45), "jacket")
            add("Glove" + tag, hand[t] >= 0.40, "glove")
            add("Cargo" + tag, thigh[t] >= 0.38, "trousers")
            add("Greave" + tag, (calf[t] >= 0.30) & (height > ANKLE + 0.055), "trousers")

        for variant in range(4):
            tag = str(variant)
            parts.update(self.head(variant, tag, neckline, collar))
        return parts

    def head(self, variant, tag, neckline, collar):
        """The head with its painted lips and brows, and the hair and whiskers cut from it."""
        points = self.posed[variant]
        points = self.slim_neck(points)
        eyes = self.eyes[variant]
        middle = eyes.mean(axis=0)
        x, y, z = points[:, 0], points[:, 1] - middle[1], points[:, 2] - middle[2]
        woman = self.sex == "women"
        shade = np.ones((len(points), 3))
        lips = np.clip(self.lips * 1.2, 0.0, 1.0)[:, None]
        shade *= 1.0 - lips * (1.0 - np.array((0.88, 0.52, 0.54) if woman else (0.95, 0.80, 0.78)))
        # Brows: a soft dark arch over each eye, painted on the skin itself.
        across = np.abs(np.abs(x) - abs(eyes[0][0]))
        arch = 0.0215 - 4.0 * np.clip(across, 0.0, 0.05) ** 2
        brow = np.exp(-(((y - arch) / (0.0038 if woman else 0.0048)) ** 2)) * smooth01(0.030 - across, 0.0, 0.010) * smooth01(0.035 - z, 0.0, 0.01)
        shade *= 1.0 - brow[:, None] * (0.66 if woman else 0.68)
        if not woman:
            # A day's stubble over the jaw and upper lip.
            jaw = smooth01(-y, 0.045, 0.062) * smooth01(y, -0.135, -0.110) * smooth01(0.055 - z, 0.0, 0.02)
            shade *= 1.0 - (jaw * (1.0 - lips[:, 0]) * 0.18)[:, None]
        parts = {}
        normals = self.vertex_normals(points)

        def piece(name, chosen, material, lift=0.0, tint=None, tuck=None, moves=False):
            faces = self.faces[chosen]
            used, index = np.unique(faces, return_inverse=True)
            vertices = points[used] - joint_of(name, self.sex)
            vertices = vertices + normals[used] * (lift if np.isscalar(lift) else lift[used][:, None])
            if tuck is not None:
                vertices = vertices - self.normals[used] * tuck[used][:, None]
            colour = np.ones((len(used), 3)) if tint is None else tint[used]
            if name.startswith(("TacHair", "Hair", "Beard", "Moustache", "Goatee")):
                vertices = smooth_edge(vertices, index.reshape(faces.shape))
            morphs = {n: d[used] for n, d in self.morphs.items()} if moves else {}
            parts[name] = (vertices, index.reshape(faces.shape), material, colour, morphs)

        def where(mask, share=0.6):
            return skin & (mask.astype(float)[self.faces].mean(axis=1) > share)

        skin = neckline
        piece("Head" + tag, skin, "skin", 0.0, shade, collar, moves=True)
        ears = (np.abs(x) > 0.062) & (y < 0.028) & (y > -0.05)
        strands = np.random.default_rng(7).uniform(0.70, 1.12, (len(points), 1)) * np.ones((1, 3))
        if woman:
            return parts  # her hair hangs free of the scalp: the build shapes it
        # A short crop: hair down the temples into sideburns and low on the nape,
        # or a capped head reads as shaved bare.
        temples = (np.abs(x) > 0.052) & (z > 0.000) & (z < 0.075) & (y > 0.004)
        sideburns = (np.abs(x) > 0.060) & (z > 0.006) & (z < 0.040) & (y > -0.040)
        nape = (z > 0.062) & (y > -0.052 + 5.0 * x * x)
        ear = ears & (z > 0.052) & (z < 0.105)  # the ear itself, not the whole side of the head
        scalp = ((y > 0.058) | temples | sideburns | nape | ((z > 0.040) & (y > 0.012))) & ~ear
        piece("TacHair" + tag, where(scalp, 0.5), "hair", 0.0036, strands)
        vertices, faces, colour = self.haircut(points, normals, middle, skin, strands, 2 if tag == "4" else 1)
        parts["Hair" + tag] = (smooth_edge(vertices, faces), faces, "hair", colour, {})
        front = z < 0.015
        bare = self.lips < 0.25
        piece("Moustache" + tag, where((y > -0.066) & (y < -0.050) & (np.abs(x) < 0.031) & (z < -0.008) & bare, 0.5), "hair", 0.0030, strands, moves=True)
        piece("Goatee" + tag, where((y > -0.135) & (y < -0.086) & (np.abs(x) < 0.028) & front & bare, 0.5), "hair", 0.0042, strands, moves=True)
        jawline = (y > -0.140) & (y < -0.056 - 0.0 * np.abs(x)) & (z < 0.070) & bare
        sideburns = (np.abs(x) > 0.058) & (y > -0.070) & (y < -0.005) & (z > 0.000) & (z < 0.040)
        piece("Beard" + tag, where(jawline | sideburns, 0.6), "hair", 0.0055, strands, moves=True)
        return parts

    def slim_neck(self, points):
        """Draws the foot of the neck in, so no bare shoulder shows past a tailored collar."""
        out = points.copy()
        low = smooth01(HEAD - points[:, 1], 0.116, 0.140)
        centre = np.array((0.0, -0.004))
        spread = out[:, (0, 2)] - centre
        most = 0.050 if self.sex == "women" else 0.056
        fit = np.minimum(1.0, most / np.maximum(np.linalg.norm(spread, axis=1), 1e-9))
        out[:, (0, 2)] = centre + spread * (1.0 - low * (1.0 - fit))[:, None]
        return out

    def haircut(self, points, normals, middle, bare, strands, rounds):
        """A man's hair: some length on top, swept to one side and combed.

        The hairline recedes a little at the temples and drops into sideburns,
        and the hair thins toward its edges: an even dome with a straight rim
        reads as a pot. Returns what piece() needs, on a finer mesh of its own.
        """
        relative = points - (0.0, middle[1], middle[2])
        near = bare & (relative[:, 1][self.faces].max(axis=1) > -0.070)
        used, index = np.unique(self.faces[near], return_inverse=True)
        faces = index.reshape(self.faces[near].shape)
        fine, turned, tone = points[used], normals[used], strands[used]
        for _ in range(rounds):
            fine, turned, faces, carry = finer(fine, turned, faces)
            tone = carry(tone)
        x, y, z = fine[:, 0], fine[:, 1] - middle[1], fine[:, 2] - middle[2]
        side = np.abs(x)
        line = 0.063 + 0.015 * smooth01(side, 0.024, 0.046) - 0.026 * smooth01(side, 0.056, 0.068)
        longer = (((z < 0.045) & (y > line)) | ((z >= 0.045) & (y > 0.052 - 0.55 * (z - 0.045)))
                  | ((z > 0.088) & (y > -0.066 + 7.0 * x * x))
                  | ((side > 0.055) & (z > 0.022 + 0.45 * np.maximum(0.030 - y, 0.0)) & (z < 0.054) & (y > 0.006)))
        longer &= ~((side > 0.062) & (y < 0.028) & (y > -0.05) & (z > 0.052) & (z < 0.105))
        kept = faces[longer.astype(float)[faces].mean(axis=1) > 0.5]
        top = smooth01(y, 0.070, 0.116)
        quiff = smooth01(y, 0.072, 0.098) * (1.0 - smooth01(z, 0.012, 0.070))
        grown = np.where(z < 0.045, smooth01(y - line, 0.0, 0.022), smooth01(y + 0.062, 0.0, 0.050))
        comb = np.sin((x + 0.45 * z + 0.004 * np.sin(z * 70.0)) * math.tau / 0.019)
        lift = 0.0012 + grown * (0.0016 + top * (0.007 + 0.009 * smooth01(x, -0.040, 0.035)) + 0.007 * quiff
                                 + comb * (0.0004 + 0.0015 * top))
        used, index = np.unique(kept, return_inverse=True)
        vertices = fine[used] - joint_of("Hair", self.sex) + turned[used] * lift[used][:, None]
        kept = index.reshape(kept.shape)
        colour = np.minimum(tone * (0.84 + 0.16 * comb)[:, None], 1.0)[used]
        return vertices, kept, colour

    def suit(self):
        """A townsman's or townswoman's limbs and hips: the jacket itself is tailored in the build."""
        def per_face(values):
            return values[self.faces].mean(axis=1)

        f = "F" if self.sex == "women" else ""
        height = per_face(self.posed[0][:, 1])
        parts = {}

        def add(name, chosen, material, source=None):
            faces = self.faces[chosen]
            used, index = np.unique(faces, return_inverse=True)
            vertices = (self.posed[0] if source is None else source)[used] - joint_of(name, self.sex)
            woman = self.sex == "women"
            stem = name[:-1].removesuffix("F")
            down = -vertices[:, 1]
            side = -1.0 if name.endswith("L") else 1.0
            if stem == "Shin":
                vertices = straighten(vertices, 0.058 if woman else 0.064, 0.047 if woman else 0.054, 0.36,
                                      0.8 * smooth01(down, -0.02, 0.05))
            elif stem == "Thigh":
                vertices = straighten(vertices, 0.076 if woman else 0.090, 0.058 if woman else 0.065, 0.42,
                                      0.7 * smooth01(down, 0.06, 0.24))
                # The head of the leg turns under the jacket's skirt without showing through it.
                under = smooth01(vertices[:, 1], -0.110, -0.040)
                wide = np.maximum(np.hypot(vertices[:, 0], vertices[:, 2]), 1e-9)
                fit = np.minimum(1.0, (0.066 if woman else 0.070) / wide)
                vertices[:, (0, 2)] *= (1.0 + (fit - 1.0) * under)[:, None]
                if woman:
                    # The outside of her thigh follows the line of the seat, or the
                    # hips stand out under the jacket like two saddle bags.
                    most = 0.049 + 0.022 * smooth01(down, 0.10, 0.30)
                    vertices[:, 0] = side * np.minimum(side * vertices[:, 0], most)
            elif stem == "Forearm":
                # All the way to the plain tube at the elbow, a hair inside the arm
                # above, so the two meet without a ledge.
                vertices = straighten(vertices, 0.034 if woman else 0.042, 0.025 if woman else 0.030, 0.262,
                                      np.maximum(0.85 * smooth01(down, -0.03, 0.04), 1.0 - smooth01(down, 0.02, 0.09)),
                                      (side * 0.004, -0.012))
            elif stem == "UpperArm":
                out_by = ELBOWS[self.sex][0] - SHOULDERS[self.sex][0]
                # From the joint down: the bare deltoid would stand out of the jacket as a knob.
                vertices = straighten(vertices, 0.044 if woman else 0.050, 0.035 if woman else 0.043, 0.29,
                                      smooth01(down, -0.010, 0.030), (side * out_by, 0.0))
            elif stem == "Pelvis" or name.startswith("Pelvis"):
                if woman:
                    vertices[:, 0] *= 0.94
                # The jacket turns against the hips when he blades to aim: whatever
                # is under it stays inside, or the seat pokes through the cloth.
                under = smooth01(vertices[:, 1], -0.085, -0.040)
                wide = np.maximum(np.hypot(vertices[:, 0], vertices[:, 2]), 1e-9)
                fit = np.minimum(1.0, (0.118 if woman else 0.128) / wide)
                vertices[:, (0, 2)] *= (1.0 + (fit - 1.0) * under)[:, None]
            if name.startswith("UpperArm"):
                # The bare deltoid would stand above the shoulder line of the jacket.
                vertices[:, (0, 2)] *= (1.0 - 0.28 * smooth01(vertices[:, 1], -0.050, 0.030))[:, None]
                vertices[:, 1] = np.where(vertices[:, 1] > 0.0, vertices[:, 1] * 0.40, vertices[:, 1])
                # The arm swings about x through the joint: whatever lies further
                # from that axis than the jacket covers would pop out of the shoulder.
                top = smooth01(vertices[:, 1], -0.095, -0.055)
                away = np.maximum(np.hypot(vertices[:, 1], vertices[:, 2]), 1e-9)
                keep = np.minimum(1.0, (0.042 if woman else 0.047) / away)
                vertices[:, 1:] *= (1.0 + (keep - 1.0) * top)[:, None]
                vertices = smooth_edge(vertices, index.reshape(faces.shape))
            elif name.startswith("Forearm"):
                # Its top slips inside the upper arm.
                vertices[:, (0, 2)] *= (1.0 - 0.04 * smooth01(vertices[:, 1], -0.045, 0.000))[:, None]
                vertices = smooth_edge(vertices, index.reshape(faces.shape))
            elif name.startswith("Thigh"):
                vertices = smooth_edge(vertices, index.reshape(faces.shape))
            elif name.startswith("Shin"):
                # The top of the lower leg slips inside the thigh, so the knee has no ledge.
                vertices[:, (0, 2)] *= (1.0 - 0.06 * smooth01(vertices[:, 1], -0.070, 0.000))[:, None]
                # The leg of the trouser breaks over the shoe instead of stopping above it.
                vertices[:, 1] -= 0.024 * smooth01(-vertices[:, 1], 0.335, 0.362)
                vertices = smooth_edge(vertices, index.reshape(faces.shape))
            parts[name] = (vertices, index.reshape(faces.shape), material, np.ones((len(used), 3)), {})

        head = per_face(self.weight("head", "neck"))
        thigh = {t: per_face(self.weight("thigh_" + t)) for t in "lr"}
        trunk = (head < 0.45) & (thigh["l"] < 0.65) & (thigh["r"] < 0.65)
        for t in "lr":
            # The arms hang beside the hips: none of them belongs to the trunk.
            arm = per_face(self.weight("upperarm_" + t))
            below = per_face(self.weight("lowerarm_" + t, "hand_" + t) + sum(self.weight("%s_%02d_%s" % (n, i, t)) for n in ("index", "middle", "ring", "pinky", "thumb") for i in (1, 2, 3)))
            trunk &= (arm < 0.5) & (below < 0.3)
        add("Pelvis" + f, trunk & (height < HIPS + 0.09) & (height > HIPS - 0.13), "trousers")
        for t, tag in (("l", "L"), ("r", "R")):
            hand = per_face(self.weight("hand_" + t) + sum(self.weight("%s_%02d_%s" % (n, i, t)) for n in ("index", "middle", "ring", "pinky", "thumb") for i in (1, 2, 3)))
            calf = per_face(self.weight("calf_" + t))
            add("UpperArm" + f + tag, per_face(self.weight("upperarm_" + t)) >= 0.42, "jacket")
            add("Forearm" + f + tag, (per_face(self.weight("lowerarm_" + t)) >= 0.30) & (hand < 0.45), "jacket")
            add("Hand" + f + tag, hand >= 0.40, "skin")
            add("OpenHand" + f + tag, hand >= 0.40, "skin", self.idle)
            add("Thigh" + f + tag, thigh[t] >= 0.38, "trousers")
            add("Shin" + f + tag, (calf >= 0.30) & (height > ANKLE - 0.012), "trousers")
        return parts

    def skull(self):
        """Which faces make a head, and how far its lower edge tucks under the collar."""
        head = self.weight("head")[self.faces].mean(axis=1)
        neck = self.weight("neck")[self.faces].mean(axis=1)
        return head + neck >= 0.22, 0.0035 * (1.0 - smooth01(self.weight("head", "neck"), 0.35, 0.75))

    def girth(self, height):
        """(half width, front, back) of the trunk at a height above the hips, arms left out."""
        points = self.posed[0]
        loose = self.weight("upperarm_", "lowerarm_", "hand_", "index_", "middle_", "ring_", "pinky_", "thumb_") < 0.25
        near = points[loose & (np.abs(points[:, 1] - (HIPS + height)) < 0.014)]
        return float(np.abs(near[:, 0]).max()), float(near[:, 2].min()), float(near[:, 2].max())
