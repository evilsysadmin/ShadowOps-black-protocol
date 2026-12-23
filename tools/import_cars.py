#!/usr/bin/env python3
"""Turn Quaternius' CC0 cars into the game's parked-car meshes.

    python3 -I tools/import_cars.py -- <folder with the .fbx files>

Each car becomes one mesh: wheels joined to the body, nose toward -z in Godot,
resting on y = 0, scaled to the collision box of the tile it dresses, and with its
material names reduced to the handful that scripts/car_dressing.gd paints.
The limousine is the saloon with a longer middle; the van is modelled here."""
import math
import sys
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector

OUT = Path(__file__).resolve().parent.parent / "assets" / "vehicles"
# name: source, width, length, height (metres), extra length spliced into the cabin
CARS = {
    "saloon": ("NormalCar1", 1.90, 4.30, 1.36, 0.0),
    "hatch": ("NormalCar2", 1.84, 3.95, 1.38, 0.0),
    "suv": ("SUV", 2.00, 4.30, 1.62, 0.0),
    "limousine": ("NormalCar1", 1.94, 4.30, 1.40, 1.30),
    "police": ("Cop", 1.90, 4.30, 1.44, 0.0),
}
# The body colour has a different name in every file.
PAINT = {"NormalCar1": "Blue", "NormalCar2": "LightBlue", "SUV": "White", "Cop": "White", "Taxi": "Yellow"}
ROLES = {
    "Windows": "glass", "Black": "tyre", "Grey": "trim", "Headlights": "headlight",
    "TailLights": "tail", "BlueLights": "beacon_blue", "WhiteLights": "beacon_white",
}


def role(source, name):
    name = name.split(".00")[0]
    if name == PAINT[source]:
        return "paint"
    return ROLES.get(name, "trim")


def bounds(mesh):
    points = [v.co for v in mesh.vertices]
    low = Vector(min(p[i] for p in points) for i in range(3))
    high = Vector(max(p[i] for p in points) for i in range(3))
    return low, high


def stretch(mesh, extra):
    """Cut the body across the middle and pull the halves apart."""
    low, high = bounds(mesh)
    middle = (low.y + high.y) * 0.5
    work = bmesh.new()
    work.from_mesh(mesh)
    geometry = work.verts[:] + work.edges[:] + work.faces[:]
    bmesh.ops.bisect_plane(work, geom=geometry, plane_co=(0, middle, 0), plane_no=(0, 1, 0))
    cut = [e for e in work.edges if all(abs(v.co.y - middle) < 1e-5 for v in e.verts)]
    split = bmesh.ops.split_edges(work, edges=cut)
    del split
    front = set()
    for face in work.faces:
        if face.calc_center_median().y > middle:
            front.update(face.verts)
    for vert in front:
        vert.co.y += extra * 0.5
    for vert in work.verts:
        if vert not in front:
            vert.co.y -= extra * 0.5
    # Bridge the gap: every cut edge grows a strip to its twin on the other half.
    work.edges.ensure_lookup_table()
    rear = [e for e in work.edges if e.is_boundary and all(abs(v.co.y - (middle - extra * 0.5)) < 1e-4 for v in e.verts)]
    for edge in rear:
        material = edge.link_faces[0].material_index
        a, b = edge.verts
        loop = edge.link_loops[0]
        if loop.vert != a:
            a, b = b, a
        c = work.verts.new((b.co.x, b.co.y + extra, b.co.z))
        d = work.verts.new((a.co.x, a.co.y + extra, a.co.z))
        face = work.faces.new((b, a, d, c))
        face.material_index = material
    bmesh.ops.remove_doubles(work, verts=work.verts, dist=1e-5)
    work.to_mesh(mesh)
    work.free()


def build_van():
    """A panel van: a side profile with wheel arches pushed across the width, then
    glass, lamps and wheels stuck on. Modelled here; nothing imported."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    roles = ["paint", "glass", "tyre", "trim", "headlight", "tail"]
    work = bmesh.new()
    sill, axle, arch, half = 0.36, 0.40, 0.50, 1.06

    def face(points, role):
        made = work.faces.new([work.verts.new(p) for p in points])
        made.material_index = roles.index(role)
        return made

    def narrow(z):
        """The cab and cargo box lean in above the waist."""
        return half - max(0.0, z - 1.30) * 0.10

    # (y, z), counter-clockwise seen from +x; +y is the nose.
    profile = [(-2.55, sill)]
    for centre in (-1.65, 1.75):
        for step in range(9):
            angle = math.pi - math.pi * step / 8
            profile.append((centre + math.cos(angle) * arch, max(sill, axle + math.sin(angle) * arch)))
    profile += [(2.50, sill), (2.60, 0.50), (2.60, 0.86), (2.48, 1.06), (1.95, 1.30), (1.28, 2.06), (1.00, 2.14),
                (-2.50, 2.14), (-2.60, 2.04), (-2.60, 0.46)]
    for x_sign in (-1, 1):
        face([(x_sign * narrow(z), y, z) for y, z in (profile if x_sign > 0 else profile[::-1])], "paint")
    for i, (y0, z0) in enumerate(profile):
        y1, z1 = profile[(i + 1) % len(profile)]
        under = z0 < 1.0 and z1 < 1.0 and abs(z1 - z0) + abs(y1 - y0) < 0.45 and abs(y0) < 2.4
        face([(narrow(z0), y0, z0), (-narrow(z0), y0, z0), (-narrow(z1), y1, z1), (narrow(z1), y1, z1)],
             "tyre" if under else "paint")

    def side_panel(points, role, out=0.006):
        for x_sign in (-1, 1):
            ring = points if x_sign > 0 else points[::-1]
            face([(x_sign * (narrow(z) + out), y, z) for y, z in ring], role)

    side_panel([(1.78, 1.36), (1.22, 1.98), (0.72, 1.98), (0.72, 1.36)], "glass")
    for y in (0.62, 1.88, -0.95):
        side_panel([(y + 0.008, 0.52), (y + 0.008, 1.30), (y - 0.008, 1.30), (y - 0.008, 0.52)], "tyre", 0.008)
    side_panel([(0.62, 0.62), (0.62, 0.70), (-2.45, 0.70), (-2.45, 0.62)], "tyre", 0.010)
    side_panel([(0.90, 1.18), (0.90, 1.23), (0.74, 1.23), (0.74, 1.18)], "trim", 0.020)

    def slab(x0, x1, y0, z0, y1, z1, role):
        """A quad across the car, from the lower edge (y0, z0) to the upper."""
        face([(x0, y0, z0), (x1, y0, z0), (x1, y1, z1), (x0, y1, z1)], role)

    # Windscreen, just proud of the slope from (1.95, 1.30) to (1.28, 2.06).
    slab(narrow(1.36) - 0.07, -narrow(1.36) + 0.07, 1.910, 1.365, 1.355, 1.995, "glass")
    for x in (-0.62, 0.62):
        slab(x + 0.22, x - 0.22, 2.606, 0.74, 2.606, 0.86, "headlight")
    for x in (-0.92, 0.92):
        slab(x - 0.07, x + 0.07, -2.607, 0.92, -2.607, 1.34, "tail")
    slab(0.42, -0.42, 2.606, 0.55, 2.606, 0.70, "tyre")
    slab(-0.009, 0.009, -2.607, 0.55, -2.607, 1.90, "tyre")
    for x in (-0.45, 0.45):
        slab(x - 0.30, x + 0.30, -2.607, 1.48, -2.607, 1.86, "glass")

    def box(centre, size, role):
        made = bmesh.ops.create_cube(work, size=1.0)["verts"]
        for vert in made:
            vert.co = Vector([centre[i] + vert.co[i] * size[i] for i in range(3)])
        for f in {f for v in made for f in v.link_faces}:
            f.material_index = roles.index(role)

    box((0, 2.56, 0.46), (2.14, 0.16, 0.22), "tyre")
    box((0, -2.56, 0.46), (2.14, 0.16, 0.22), "tyre")
    for x in (-1.10, 1.10):
        box((x, 1.72, 1.45), (0.12, 0.10, 0.24), "tyre")

    def wheel(x, y):
        for radius, width, role, sides in ((0.41, 0.28, "tyre", 18), (0.23, 0.30, "trim", 12), (0.07, 0.33, "tyre", 8)):
            spin = Matrix.Translation((x, y, 0.41)) @ Matrix.Rotation(math.pi * 0.5, 4, "Y")
            made = bmesh.ops.create_cone(work, cap_ends=True, segments=sides, radius1=radius, radius2=radius,
                                         depth=width, matrix=spin)["verts"]
            for f in {f for v in made for f in v.link_faces}:
                f.material_index = roles.index(role)

    for x in (-0.93, 0.93):
        for y in (-1.65, 1.75):
            wheel(x, y)
    bmesh.ops.recalc_face_normals(work, faces=[f for f in work.faces if f.calc_area() > 0.0 and len(f.edges) > 0
                                              and all(len(e.link_faces) > 1 for e in f.edges)])
    mesh = bpy.data.meshes.new("van")
    for role_name in roles:
        mesh.materials.append(bpy.data.materials.new(role_name))
    work.to_mesh(mesh)
    work.free()
    bpy.context.scene.collection.objects.link(bpy.data.objects.new("van", mesh))
    export("van", mesh, roles)


def export(name, mesh, roles):
    bpy.ops.export_scene.gltf(
        filepath=str(OUT / (name + ".glb")), export_format="GLB", export_animations=False,
        export_yup=True, export_texcoords=False,
    )
    low, high = bounds(mesh)
    mesh.calc_loop_triangles()
    print("BUILT", name, len(mesh.loop_triangles), "tris", [round(v, 2) for v in high - low], roles)


def convert(folder, name, spec):
    source, width, length, height, extra = spec
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(folder / (source + ".fbx")))
    parts = [o for o in bpy.data.objects if o.type == "MESH"]
    for part in parts:
        world = part.matrix_world.copy()
        part.parent = None
        part.data.transform(world)
        part.matrix_world = Matrix.Identity(4)
        if world.determinant() < 0:
            part.data.flip_normals()
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    car = bpy.context.view_layer.objects.active
    mesh = car.data
    # Reduce the materials to one per role.
    roles, remap = [], []
    for material in mesh.materials:
        wanted = role(source, material.name)
        if wanted not in roles:
            roles.append(wanted)
        remap.append(roles.index(wanted))
    used = [remap[p.material_index] for p in mesh.polygons]
    mesh.materials.clear()
    for wanted in roles:
        mesh.materials.append(bpy.data.materials.new(wanted))
    for polygon, index in zip(mesh.polygons, used):
        polygon.material_index = index
    # Blender's +y leaves as Godot's -z, so the headlights belong on +y.
    lights = [p.center.y for p in mesh.polygons if roles[p.material_index] == "headlight"]
    low, high = bounds(mesh)
    if lights and sum(lights) / len(lights) < (low.y + high.y) * 0.5:
        mesh.transform(Matrix.Rotation(3.14159265358979, 4, "Z"))
    low, high = bounds(mesh)
    mesh.transform(Matrix.Translation((-(low.x + high.x) * 0.5, -(low.y + high.y) * 0.5, -low.z)))
    size = high - low
    mesh.transform(Matrix.Diagonal((width / size.x, length / size.y, height / size.z, 1.0)))
    if extra:
        stretch(mesh, extra)
    car.name = name
    mesh.name = name
    export(name, mesh, roles)


def main():
    folder = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
    OUT.mkdir(parents=True, exist_ok=True)
    for name, spec in CARS.items():
        convert(folder, name, spec)
    build_van()


if __name__ == "__main__":
    main()
