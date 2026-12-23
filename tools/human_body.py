"""The enemies' body: the MakeHuman base mesh (CC0), bent onto the game's skeleton.

`human_base/hm08_men.npz` holds the mesh, its bone weights and a few faces (see
extract_human.py).  Here it is re-proportioned to the rig's joints, smoothed and
thickened where it wears cloth, and cut into one rigid piece per joint, with a
generous overlap so a bent knee or elbow does not open.

Everything is in the game's axes: metres, Y up, facing -Z, feet on the ground.
"""
from pathlib import Path

import numpy as np

SOURCE = Path(__file__).parent / "human_base/hm08_men.npz"
# The rig, standing: see character_visual.gd.
HIPS = 0.89
HEAD = HIPS + 0.79
SHOULDER = (0.215, HIPS + 0.53)
ELBOW = (0.235, HIPS + 0.24)
HIP_X = 0.11
KNEE = HIPS - 0.42
ANKLE = KNEE - 0.365
EYE = HEAD + 0.023
FACE_Z = 0.034  # how far back the head sits so it balances on the neck


def joint_of(part):
    """Where the joint a part hangs from is, so its vertices can be made local to it."""
    side = {"L": -1.0, "R": 1.0}.get(part[-1:], 0.0)
    stem = part[:-1]
    if side and stem == "TacArm":
        return np.array((side * SHOULDER[0], SHOULDER[1], 0.0))
    if side and stem in ("TacSleeve", "Glove"):
        return np.array((side * ELBOW[0], ELBOW[1], 0.0))
    if side and stem == "Cargo":
        return np.array((side * HIP_X, HIPS, 0.0))
    if side and stem == "Greave":
        return np.array((side * HIP_X, KNEE, 0.0))
    if part.startswith(("Head", "Sclera", "Iris", "TacHair")):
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


class Body:
    def __init__(self):
        data = np.load(SOURCE)
        self.faces = data["faces"]
        self.bones = [str(b) for b in data["bones"]]
        self.weights = data["weights"].astype(np.float64)
        self.lips = data["lips"].astype(np.float64)
        shapes = data["shapes"].astype(np.float64)
        eyes = data["eyes"].astype(np.float64)
        joints = dict(zip((str(n) for n in data["joint_names"]), data["joints"].astype(np.float64)))
        # Decimetres facing +Z to metres facing -Z, eyes and ankles at the rig's heights.
        ankle = joints["calf_l.tail"][1]
        self.scale = (EYE - ANKLE) / (eyes[0][0][1] - ankle)
        offset = np.array((0.0, ANKLE - ankle * self.scale, 0.0))
        turn = np.array((-self.scale, self.scale, -self.scale))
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
                              (ANKLE, KNEE, HIPS, SHOULDER[1], EYE - 0.125, EYE, EYE + 1.0))
        out[:, 2] += FACE_Z * smooth01(y, shoulder, chin)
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

    def pose(self):
        j = self.joints
        out = {}
        for tag, side in (("l", -1.0), ("r", 1.0)):
            shoulder = np.array((side * SHOULDER[0], SHOULDER[1], 0.0))
            elbow = np.array((side * ELBOW[0], ELBOW[1], 0.0))
            wrist = np.array((side * (ELBOW[0] + 0.004), ELBOW[1] - 0.262, -0.012))
            hip = np.array((side * HIP_X, HIPS, 0.0))
            knee = np.array((side * HIP_X, KNEE, 0.0))
            ankle = np.array((side * HIP_X, ANKLE, 0.0))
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
            for finger in ("index", "middle", "ring", "pinky"):
                parent = hand
                for number, bend in enumerate((0.55, 0.85, 0.60)):
                    bone = "%s_%02d_%s" % (finger, number + 1, tag)
                    root = j[bone + ".head"]
                    tip = j[bone + ".tail"]
                    # Curl toward the palm side, which is where the thumb is.
                    one, other = about(knuckles, bend), about(knuckles, -bend)
                    curl = one if np.linalg.norm(root + one @ (tip - root) - thumb) < np.linalg.norm(root + other @ (tip - root) - thumb) else other
                    matrix = parent[0] @ curl
                    anchor = parent[0] @ root + parent[1]
                    parent = (matrix, anchor - matrix @ root)
                    out[bone] = parent
            for number in (1, 2, 3):
                out["thumb_%02d_%s" % (number, tag)] = hand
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
        thickness = cloth * (0.011 + 0.006 * np.exp(-(((y - (HIPS + 0.14)) / 0.10) ** 2)) + 0.012 * thigh + 0.014 * calf - 0.001 * forearm)
        thickness += 0.0022 * np.clip(hand * 1.5, 0.0, 1.0)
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
        thickness += creases * cloth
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
            parts[name] = (vertices, index.reshape(faces.shape), material, colour)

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
        add("TacChest", trunk & (height >= HIPS + 0.062), "jacket")
        add("TacPelvis", trunk & (height < HIPS + 0.090), "trousers", tuck=waist)
        for t, tag in (("l", "L"), ("r", "R")):
            add("TacArm" + tag, arm[t] >= 0.42, "jacket")
            add("TacSleeve" + tag, (fore[t] >= 0.30) & (hand[t] < 0.45), "jacket")
            add("Glove" + tag, hand[t] >= 0.40, "glove")
            add("Cargo" + tag, thigh[t] >= 0.38, "trousers")
            add("Greave" + tag, (calf[t] >= 0.30) & (height > ANKLE + 0.055), "trousers")

        for variant in range(len(self.posed)):
            points = self.posed[variant]
            eyes = self.eyes[variant]
            middle = eyes.mean(axis=0)
            x, y, z = points[:, 0], points[:, 1] - middle[1], points[:, 2] - middle[2]
            shade = np.ones((len(points), 3))
            lips = np.clip(self.lips * 1.2, 0.0, 1.0)[:, None]
            shade *= 1.0 - lips * (1.0 - np.array((0.90, 0.64, 0.62)))
            # Brows: a soft dark arch over each eye, painted on the skin itself.
            across = np.abs(np.abs(x) - abs(eyes[0][0]))
            arch = 0.0215 - 4.0 * np.clip(across, 0.0, 0.05) ** 2
            brow = np.exp(-(((y - arch) / 0.0048) ** 2)) * smooth01(0.030 - across, 0.0, 0.010) * smooth01(0.035 - z, 0.0, 0.01)
            shade *= 1.0 - brow[:, None] * 0.62
            # A day's stubble over the jaw and upper lip.
            jaw = smooth01(-y, 0.045, 0.062) * smooth01(y, -0.135, -0.110) * smooth01(0.055 - z, 0.0, 0.02)
            shade *= 1.0 - (jaw * (1.0 - lips[:, 0]) * 0.18)[:, None]
            add("Head%d" % variant, neckline, "skin", variant, shade, collar)
            # Cropped hair: the scalp itself, lifted a little, cut round the ears.
            local_y = y
            ears = (np.abs(x) > 0.062) & (local_y < 0.028) & (local_y > -0.05)
            scalp = ((local_y > 0.058) | ((z > 0.075) & (local_y > -0.015)) | ((z > 0.040) & (local_y > 0.012))) & ~ears
            chosen = skull & (per_face(scalp.astype(float)) > 0.6)
            faces = self.faces[chosen]
            used, index = np.unique(faces, return_inverse=True)
            lifted = points[used] + self.vertex_normals(points)[used] * 0.0032
            parts["TacHair%d" % variant] = (lifted - joint_of("TacHair"), index.reshape(faces.shape), "hair", np.ones((len(used), 3)))
        return parts
