"""Builds the original handgun model in assets/weapons.

Run with Blender 4.x/5.x:  blender -b -P tools/build_weapons.py
or with the bpy module:    python tools/build_weapons.py

A generic modern striker-fired pistol, not any particular maker's design.
Authored in Blender axes: X right, Y forward (muzzle), Z up, origin at the
middle of the grip.  The glTF exporter turns that into Godot's Y up, -Z
forward, and character_visual.gd lays it into the hand.
Every part is its own object so each keeps its own material.
"""
import math
from pathlib import Path

import bpy  # must precede bmesh and mathutils under the bpy module
import bmesh
from mathutils import Matrix, Vector

OUT = Path(__file__).resolve().parents[1] / "assets" / "weapons"

# colour, metallic, roughness
SURFACES = {
    "slide": ((0.19, 0.20, 0.215), 0.30, 0.42),
    "frame": ((0.085, 0.090, 0.095), 0.0, 0.66),
    "steel": ((0.48, 0.49, 0.50), 0.55, 0.34),
    "dot": ((0.80, 0.82, 0.78), 0.0, 0.5),
    "bore": ((0.004, 0.004, 0.004), 0.0, 0.9),
}

RAKE = math.radians(17.0)  # the grip leans back toward the shooter


def material(name):
    mat = bpy.data.materials.get(name)
    if mat is None:
        colour, metallic, roughness = SURFACES[name]
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        shader = mat.node_tree.nodes["Principled BSDF"]
        shader.inputs["Base Color"].default_value = (*[c ** 2.2 for c in colour], 1.0)
        shader.inputs["Metallic"].default_value = metallic
        shader.inputs["Roughness"].default_value = roughness
    return mat


def finish(obj, name, mat, bevel):
    obj.name = name
    obj.data.materials.clear()
    obj.data.materials.append(material(mat))
    if bevel > 0:
        edge = obj.modifiers.new("edge", "BEVEL")
        edge.width = bevel
        edge.segments = 2
        edge.limit_method = "ANGLE"
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=edge.name)
    for polygon in obj.data.polygons:
        polygon.use_smooth = False
    return obj


def box(name, centre, half, mat, bevel=0.0012, tilt=0.0, pivot=None):
    """A box about centre with half extents (x, y, z); tilt turns it about the x axis."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * half[0], v.co.y * half[1], v.co.z * half[2])) + Vector(centre)
    if tilt:
        about = Vector(pivot if pivot is not None else centre)
        turn = Matrix.Translation(about) @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Translation(-about)
        bmesh.ops.transform(bm, matrix=turn, verts=bm.verts)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return finish(obj, name, mat, bevel)


def cylinder(name, start, end, radius, mat, sides=14):
    start, end = Vector(start), Vector(end)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=radius, radius2=radius,
                          depth=(end - start).length)
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, "X"), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(start + end) / 2, verts=bm.verts)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return finish(obj, name, mat, 0.0)


def cut(target, cutters):
    """Removes the cutters' volume from target, then discards them."""
    bpy.context.view_layer.objects.active = target
    for index, cutter in enumerate(cutters):
        modifier = target.modifiers.new("cut%d" % index, "BOOLEAN")
        modifier.operation = "DIFFERENCE"
        modifier.object = cutter
        modifier.solver = "EXACT"
        bpy.ops.object.modifier_apply(modifier=modifier.name)
        bpy.data.objects.remove(cutter)
    for polygon in target.data.polygons:
        polygon.use_smooth = False


def rake_point(f, u):
    """Where a point of the straight grip ends up once the grip is leaned back."""
    pivot = Vector((0.0, 0.0, 0.0120))
    return pivot + Matrix.Rotation(-RAKE, 3, "X") @ (Vector((0.0, f, u)) - pivot)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # Slide: tall flat sides, a rounded top edge, serrations at the back and
    # a window cut for the ejection port.
    slide = box("Slide", (0, 0.052, 0.0300), (0.0108, 0.0985, 0.0170), "slide", bevel=0.0020)
    grooves = [box("g%d" % i, (0, -0.0320 + i * 0.0050, 0.0300), (0.0125, 0.0013, 0.0150), "slide", bevel=0)
               for i in range(6)]
    port = [box("port", (0.0105, 0.0420, 0.0340), (0.0045, 0.0230, 0.0060), "slide", bevel=0)]
    # Cuts for the front of the slide: the barrel pokes out of a round hole.
    bore = [cylinder("hole", (0, 0.145, 0.0235), (0, 0.162, 0.0235), 0.0052, "slide")]
    cut(slide, grooves + port + bore)

    # Barrel and its dark muzzle.
    cylinder("Barrel", (0, 0.1330, 0.0235), (0, 0.1560, 0.0235), 0.0046, "steel")
    cylinder("Bore", (0, 0.1555, 0.0235), (0, 0.1575, 0.0235), 0.0030, "bore", sides=10)

    # Sights, each with a pale dot.
    box("SightRearL", (-0.0050, -0.0360, 0.0495), (0.0032, 0.0050, 0.0042), "slide", bevel=0.0006)
    box("SightRearR", (0.0050, -0.0360, 0.0495), (0.0032, 0.0050, 0.0042), "slide", bevel=0.0006)
    box("SightFront", (0, 0.1420, 0.0485), (0.0017, 0.0042, 0.0042), "slide", bevel=0.0005)
    for name, centre in (("DotL", (-0.0050, -0.0412, 0.0500)), ("DotR", (0.0050, -0.0412, 0.0500)),
                         ("DotF", (0, 0.1462, 0.0495))):
        box(name, centre, (0.0016, 0.0006, 0.0016), "dot", bevel=0)

    # Frame: dust cover with an accessory rail, then the trigger guard.
    box("Frame", (0, 0.0300, 0.0060), (0.0100, 0.0750, 0.0095), "frame", bevel=0.0014)
    box("Rail", (0, 0.0990, 0.0046), (0.0104, 0.0320, 0.0070), "frame", bevel=0.0010)
    for i in range(3):
        box("Slot%d" % i, (0, 0.0850 + i * 0.0100, 0.0114), (0.0070, 0.0026, 0.0007), "bore", bevel=0)
    box("GuardFront", (0, 0.0640, -0.0080), (0.0042, 0.0048, 0.0170), "frame", bevel=0.0012)
    box("GuardBottom", (0, 0.0270, -0.0225), (0.0042, 0.0400, 0.0050), "frame", bevel=0.0012)
    box("Trigger", (0, 0.0310, -0.0055), (0.0026, 0.0045, 0.0125), "steel", bevel=0.0007, tilt=math.radians(-12))

    # Grip: leans back, with finger grooves on the front strap and a mag well.
    grip = box("Grip", (0, 0.0, -0.0560), (0.0122, 0.0280, 0.0700), "frame", bevel=0.0018,
               tilt=-RAKE, pivot=(0, 0.0, 0.0120))
    # Horizontal grip texture: shallow grooves across both sides.
    cutters = []
    for i in range(9):
        u = -0.012 - i * 0.0105
        for side in (-1, 1):
            cutters.append(box("t%d%d" % (i, side), (side * 0.0120, 0.0, u), (0.0014, 0.0300, 0.0020), "frame",
                               bevel=0, tilt=-RAKE, pivot=(0, 0.0, 0.0120)))
    cut(grip, cutters)
    box("Beavertail", (0, -0.0400, 0.0100), (0.0100, 0.0170, 0.0070), "frame", bevel=0.0016, tilt=-RAKE * 0.4)
    # Magazine floor plate.
    base_top = rake_point(0.0, -0.1260)
    box("Baseplate", (0, base_top.y, base_top.z), (0.0132, 0.0300, 0.0060), "steel", bevel=0.0012,
        tilt=-RAKE, pivot=(0, base_top.y, base_top.z))

    export()


def export():
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / "pistol.glb"
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_animations=False, export_texcoords=False)
    triangles = sum(len(p.vertices) - 2 for o in bpy.data.objects for p in o.data.polygons)
    print("pistol.glb objects=%d triangles=%d bytes=%d" % (len(bpy.data.objects), triangles, path.stat().st_size))


build()
