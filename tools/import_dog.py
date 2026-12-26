#!/usr/bin/env python3
"""Turn Quaternius' CC0 animated husky into the guard dog the game loads.

    python3 -I tools/import_dog.py <Husky.gltf> [out.glb]

Keeps only the clips scripts/guard_dog.gd plays and packs the result as one
binary .glb, about a third of the size of the text file."""
import base64
import json
import struct
import sys
from pathlib import Path

KEEP = ["Idle", "Idle_2_HeadLow", "Walk", "Gallop", "Attack", "Eating"]
OUT = Path(__file__).resolve().parent.parent / "assets" / "animals" / "dog.glb"


def main() -> None:
    source = Path(sys.argv[1])
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else OUT
    gltf = json.loads(source.read_text())
    uri = gltf["buffers"][0]["uri"]
    if not uri.startswith("data:") or len(gltf["buffers"]) != 1 or gltf.get("images"):
        raise SystemExit("expected one embedded buffer and no images")
    data = base64.b64decode(uri.split(",", 1)[1])
    gltf["animations"] = [a for a in gltf["animations"] if a["name"] in KEEP]

    used: list[int] = []

    def take(index: int) -> int:
        if index not in used:
            used.append(index)
        return used.index(index)

    for mesh in gltf["meshes"]:
        for part in mesh["primitives"]:
            part["attributes"] = {k: take(v) for k, v in part["attributes"].items()}
            if "indices" in part:
                part["indices"] = take(part["indices"])
    for skin in gltf.get("skins", []):
        skin["inverseBindMatrices"] = take(skin["inverseBindMatrices"])
    for clip in gltf["animations"]:
        for sampler in clip["samplers"]:
            sampler["input"] = take(sampler["input"])
            sampler["output"] = take(sampler["output"])

    accessors = [gltf["accessors"][i] for i in used]
    views: list[int] = []
    for accessor in accessors:
        if "sparse" in accessor:
            raise SystemExit("sparse accessors are not handled")
        if accessor["bufferView"] not in views:
            views.append(accessor["bufferView"])
        accessor["bufferView"] = views.index(accessor["bufferView"])
    blob = bytearray()
    packed = []
    for index in views:
        view = dict(gltf["bufferViews"][index])
        start = view.get("byteOffset", 0)
        blob += b"\0" * (-len(blob) % 4)
        view["byteOffset"] = len(blob)
        blob += data[start:start + view["byteLength"]]
        packed.append(view)
    blob += b"\0" * (-len(blob) % 4)
    gltf["accessors"] = accessors
    gltf["bufferViews"] = packed
    gltf["buffers"] = [{"byteLength": len(blob)}]

    text = json.dumps(gltf, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_bytes(
        struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob))
        + struct.pack("<I4s", len(text), b"JSON") + text
        + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))
    print(out, out.stat().st_size, "bytes,", len(gltf["animations"]), "clips")


main()
