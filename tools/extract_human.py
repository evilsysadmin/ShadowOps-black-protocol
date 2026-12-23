"""Cuts the few hundred kilobytes we use out of the MakeHuman base mesh (CC0).

Run once, when the figure's shape changes, against a checkout of
https://github.com/makehumancommunity/mpfb2:

    python3 tools/extract_human.py /path/to/mpfb2

The build reads only the result, so nothing else has to be downloaded.
"""
import gzip
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

DATA = Path(sys.argv[1]) / "src/mpfb/data"
OUT = Path(__file__).parent / "human_base/hm08.npz"
BODY = 13380  # the skin itself; everything after it is helpers and joint markers

# A young adult of each sex, halfway between average and athletic.
BUILD = {
    "men": {
        "macrodetails/universal-male-young-averagemuscle-averageweight": 0.45,
        "macrodetails/universal-male-young-maxmuscle-averageweight": 0.55,
    },
    "women": {
        "macrodetails/universal-female-young-averagemuscle-averageweight": 0.80,
        "macrodetails/universal-female-young-maxmuscle-averageweight": 0.20,
    },
}
# Men: four guards, so a patrol is not one man four times; then the agent, his
# handler and the supplier.  Women: three, for the people about a site.
FACES = {
    "men": [
        {"macrodetails/caucasian-male-young": 1.0},
        {"macrodetails/african-male-young": 1.0},
        {"macrodetails/asian-male-young": 1.0},
        {"macrodetails/caucasian-male-young": 1.0, "head/head-square": 0.8, "head/head-age-incr": 0.6,
         "chin/chin-width-incr": 0.6, "nose/nose-scale-horiz-incr": 0.5},
        {"macrodetails/caucasian-male-young": 1.0, "head/head-rectangular": 0.6, "head/head-age-incr": 0.4,
         "chin/chin-prominent-incr": 0.5, "cheek/l-cheek-bones-incr": 0.6, "cheek/r-cheek-bones-incr": 0.6},
        {"macrodetails/caucasian-male-young": 1.0, "head/head-age-incr": 1.0, "head/head-oval": 0.7},
        {"macrodetails/caucasian-male-young": 0.5, "macrodetails/african-male-young": 0.5, "head/head-round": 0.5,
         "head/head-fat-incr": 0.4},
    ],
    "women": [
        {"macrodetails/caucasian-female-young": 1.0},
        {"macrodetails/african-female-young": 1.0},
        {"macrodetails/asian-female-young": 1.0},
    ],
}
# What a face can do, for the portraits that talk.
MORPHS = {
    "Blink": ["eye-left-closure", "eye-right-closure"],
    "Open": ["mouth-open"],
    "BrowUpL": ["eyebrows-left-up"],
    "BrowUpR": ["eyebrows-right-up"],
    "BrowDownL": ["eyebrows-left-down"],
    "BrowDownR": ["eyebrows-right-down"],
}


def read_target(name):
    offsets = []
    if not (DATA / ("targets/%s.target.gz" % name)).exists():
        raise SystemExit("No such target: " + name)
    with gzip.open(DATA / ("targets/%s.target.gz" % name), "rt") as handle:
        for line in handle:
            parts = line.split()
            if len(parts) == 4 and not line.startswith("#"):
                offsets.append((int(parts[0]), float(parts[1]), float(parts[2]), float(parts[3])))
    return offsets


def morph(base, *mixes):
    out = base.copy()
    for mix in mixes:
        for name, weight in mix.items():
            for index, x, y, z in read_target(name):
                out[index] += weight * np.array((x, y, z))
    return out


vertices, uvs, faces, face_uvs, group = [], [], [], [], ""
for line in (DATA / "3dobjs/base.obj").read_text().splitlines():
    parts = line.split()
    if not parts:
        continue
    if parts[0] == "v":
        vertices.append([float(v) for v in parts[1:4]])
    elif parts[0] == "vt":
        uvs.append([float(v) for v in parts[1:3]])
    elif parts[0] == "g":
        group = parts[1]
    elif parts[0] == "f" and group == "body":
        corners = [p.split("/") for p in parts[1:]]
        faces.append([int(c[0]) - 1 for c in corners])
        face_uvs.append([int(c[1]) - 1 for c in corners])
vertices = np.array(vertices)

shapes = {sex: [morph(vertices, BUILD[sex], face) for face in FACES[sex]] for sex in BUILD}

rig = json.loads((DATA / "rigs/standard/rig.game_engine.json").read_text())
rig = rig.get("bones", rig)
weights = json.loads((DATA / "rigs/standard/weights.game_engine.json").read_text())["weights"]
groups = json.loads((DATA / "mesh_metadata/basemesh_vertex_groups.json").read_text())


def cube_centre(shape, name):
    indices = [i for low, high in groups[name] for i in range(low, high + 1)]
    return shape[indices].mean(axis=0)




def joints_of(shape):
    joints = {}
    for bone, info in rig.items():
        for end in ("head", "tail"):
            cube = info.get(end, {}).get("cube_name")
            if cube:
                joints["%s.%s" % (bone, end)] = cube_centre(shape, cube)
    return joints


bones = [name for name, pairs in weights.items() if pairs]
table = np.zeros((BODY, len(bones)), dtype=np.float32)
for column, name in enumerate(bones):
    for index, weight in weights[name]:
        if index < BODY:
            table[index, column] = weight
table /= np.maximum(table.sum(axis=1, keepdims=True), 1e-6)

# Which vertices are lips, from the mask painted in the mesh's own UV space.
mask = np.asarray(Image.open(DATA / "textures/mpfb_lips.jpg").convert("L"), dtype=np.float32) / 255.0
lips = np.zeros(BODY, dtype=np.float32)
for face, coords in zip(faces, face_uvs):
    for vertex, coord in zip(face, coords):
        u, v = uvs[coord]
        x = min(int(u * mask.shape[1]), mask.shape[1] - 1)
        y = min(int((1.0 - v) * mask.shape[0]), mask.shape[0] - 1)
        lips[vertex] = max(lips[vertex], mask[y, x])

deltas = []
for name, targets in MORPHS.items():
    delta = np.zeros_like(vertices)
    for target in targets:
        for index, x, y, z in read_target("expression/units/caucasian/" + target):
            delta[index] += (x, y, z)
    deltas.append(delta[:BODY])

saved = {"faces": np.array(faces, dtype=np.int32), "weights": table.astype(np.float16), "bones": np.array(bones),
         "lips": lips.astype(np.float16), "morph_names": np.array(list(MORPHS)), "morphs": np.array(deltas, dtype=np.float16)}
for sex, list_ in shapes.items():
    saved[sex + "_shapes"] = np.array([s[:BODY] for s in list_], dtype=np.float32)
    saved[sex + "_eyes"] = np.array([[cube_centre(s, "joint-l-eye"), cube_centre(s, "joint-r-eye")] for s in list_], dtype=np.float32)
    joints = joints_of(list_[0])
    saved[sex + "_joint_names"] = np.array(list(joints))
    saved[sex + "_joints"] = np.array(list(joints.values()), dtype=np.float32)

OUT = OUT.with_name("hm08.npz")
OUT.parent.mkdir(parents=True, exist_ok=True)
np.savez_compressed(OUT, **saved)
print(OUT, OUT.stat().st_size, "faces", len(faces), "lips", int((lips > 0.5).sum()),
      "moved", [int((np.abs(d).sum(axis=1) > 1e-4).sum()) for d in deltas])
