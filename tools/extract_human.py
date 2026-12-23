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
OUT = Path(__file__).parent / "human_base/hm08_men.npz"
BODY = 13380  # the skin itself; everything after it is helpers and joint markers

# A young man, halfway between average and athletic.
BUILD = {
    "macrodetails/universal-male-young-averagemuscle-averageweight": 0.45,
    "macrodetails/universal-male-young-maxmuscle-averageweight": 0.55,
}
# Four faces, so a patrol is not one man four times.
FACES = [
    {"macrodetails/caucasian-male-young": 1.0},
    {"macrodetails/african-male-young": 1.0},
    {"macrodetails/asian-male-young": 1.0},
    {"macrodetails/caucasian-male-young": 1.0, "head/head-square": 0.8, "head/head-age-incr": 0.6,
     "chin/chin-width-incr": 0.6, "nose/nose-scale-horiz-incr": 0.5},
]


def read_target(name):
    offsets = []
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

shapes = [morph(vertices, BUILD, face) for face in FACES]

rig = json.loads((DATA / "rigs/standard/rig.game_engine.json").read_text())
rig = rig.get("bones", rig)
weights = json.loads((DATA / "rigs/standard/weights.game_engine.json").read_text())["weights"]
groups = json.loads((DATA / "mesh_metadata/basemesh_vertex_groups.json").read_text())


def cube_centre(shape, name):
    indices = [i for low, high in groups[name] for i in range(low, high + 1)]
    return shape[indices].mean(axis=0)


joints = {}
for bone, info in rig.items():
    for end in ("head", "tail"):
        cube = info.get(end, {}).get("cube_name")
        if cube:
            joints["%s.%s" % (bone, end)] = cube_centre(shapes[0], cube)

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

eyes = np.array([[cube_centre(shape, "joint-l-eye"), cube_centre(shape, "joint-r-eye")] for shape in shapes])

OUT.parent.mkdir(parents=True, exist_ok=True)
np.savez_compressed(OUT, shapes=np.array([s[:BODY] for s in shapes], dtype=np.float32), faces=np.array(faces, dtype=np.int32),
                    weights=table.astype(np.float16), bones=np.array(bones), lips=lips.astype(np.float16), eyes=eyes.astype(np.float32),
                    joint_names=np.array(list(joints)), joints=np.array(list(joints.values()), dtype=np.float32))
print(OUT, OUT.stat().st_size, "faces", len(faces), "height", shapes[0][:BODY, 1].max() - shapes[0][:BODY, 1].min(), "lips", int((lips > 0.5).sum()))
