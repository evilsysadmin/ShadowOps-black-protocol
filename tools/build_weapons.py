"""Builds the original handgun models in assets/weapons.

Run with Blender 4.x/5.x:  blender -b -P tools/build_weapons.py
or with the bpy module:    python tools/build_weapons.py

Three generic pistols, not any particular maker's design: the Kyonshang 2000, a
worn entry-tier pistol (the starting sidearm), a duty pistol and its suppressed variant,
plus a compact machine pistol with a vertical foregrip.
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
    "slide": ((0.36, 0.37, 0.39), 0.30, 0.40),
    "frame": ((0.15, 0.155, 0.165), 0.0, 0.62),
    "steel": ((0.48, 0.49, 0.50), 0.55, 0.34),
    "dot": ((0.80, 0.82, 0.78), 0.0, 0.5),
    "bore": ((0.004, 0.004, 0.004), 0.0, 0.9),
    "worn": ((0.34, 0.32, 0.29), 0.20, 0.62),
    "scuffed": ((0.22, 0.205, 0.18), 0.0, 0.8),
    "tape": ((0.19, 0.165, 0.105), 0.0, 0.95),
    "can": ((0.075, 0.078, 0.085), 0.45, 0.50),
    # Engraved and filled lettering, the stippled side panels and a maker's badge.
    "mark": ((0.66, 0.67, 0.66), 0.35, 0.45),
    "panel": ((0.095, 0.098, 0.105), 0.0, 0.92),
    "brass": ((0.62, 0.50, 0.26), 0.75, 0.38),
}

RAKE = math.radians(17.0)  # the grip leans back toward the shooter
ORLAN_BUTT = 0.77
KYON_BUTT = 0.80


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
    # Along whichever way the two ends lie: screws and drillings run across the gun.
    turn = Vector((0.0, 0.0, 1.0)).rotation_difference((end - start).normalized()).to_matrix()
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=turn, verts=bm.verts)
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


def solid(name, rings, mat, bevel):
    """A closed body between two rings of points that match one for one."""
    bm = bmesh.new()
    first = [bm.verts.new(p) for p in rings[0]]
    last = [bm.verts.new(p) for p in rings[1]]
    bm.faces.new(first)
    bm.faces.new(list(reversed(last)))
    for i in range(len(first)):
        j = (i + 1) % len(first)
        bm.faces.new((first[j], first[i], last[i], last[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return finish(obj, name, mat, bevel)


def prism(name, outline, half, mat, bevel=0.0012, x=0.0):
    """A side profile [(forward, up)] given thickness across the gun."""
    return solid(name, [[(x - half, f, u) for f, u in outline], [(x + half, f, u) for f, u in outline]], mat, bevel)


def section(name, outline, start, end, mat, bevel=0.0012):
    """A cross section [(across, up)] run along the gun."""
    return solid(name, [[(x, start, u) for x, u in outline], [(x, end, u) for x, u in outline]], mat, bevel)


def lettering(name, words, side, x, forward, up, height, mat="mark"):
    """Words on one flank. side is -1 for the left of the gun, 1 for the right."""
    curve = bpy.data.curves.new(name, "FONT")
    curve.body = words
    curve.size = height
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.resolution_u = 2
    source = bpy.data.objects.new(name + "_text", curve)
    bpy.context.scene.collection.objects.link(source)
    mesh = bpy.data.meshes.new_from_object(source.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(source)
    bpy.data.curves.remove(curve)
    # Text lies flat facing up; stand it on the flank so it reads from outside.
    turn = Matrix(((0, 0, side), (side, 0, 0), (0, 1, 0)))
    for v in mesh.vertices:
        v.co = turn @ v.co + Vector((side * x, forward, up))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return finish(obj, name, mat, 0.0)


def disc(name, side, x, forward, up, radius, mat, sides=16):
    return cylinder(name, (side * x, forward, up), (side * (x + 0.0006), forward, up), radius, mat, sides=sides)


def raked(points, rake, pivot_z=0.0120):
    """Leans a straight grip profile back, as rake_point does for one point."""
    pivot = Vector((0.0, 0.0, pivot_z))
    turn = Matrix.Rotation(-rake, 3, "X")
    out = []
    for f, u in points:
        moved = pivot + turn @ (Vector((0.0, f, u)) - pivot)
        out.append((moved.y, moved.z))
    return out


def shorter(points, by):
    """Draws the butt of a grip profile up: handguns stand about two thirds as tall as long."""
    return [(f, u if u > -0.02 else -0.02 + (u + 0.02) * by) for f, u in points]


def side_grooves(target, ys, half, up, tall, lean=0.0):
    """Shallow cocking cuts in both flanks; neither goes through."""
    cutters = []
    for i, y in enumerate(ys):
        for side in (-1, 1):
            cutters.append(box("sg%d%d" % (i, side), (side * half, y, up), (0.0008, 0.0011, tall), "bore",
                               bevel=0, tilt=lean))
    cut(target, cutters)


def rake_point(f, u):
    """Where a point of the straight grip ends up once the grip is leaned back."""
    pivot = Vector((0.0, 0.0, 0.0120))
    return pivot + Matrix.Rotation(-RAKE, 3, "X") @ (Vector((0.0, f, u)) - pivot)


def service_pistol(name, suppressed):
    """Orlan DP-9, a polymer duty pistol, and its integrally threaded DP-9S. An
    invented maker: the lines belong to no real one."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lift = 0.0040 if suppressed else 0.0  # tall sights clear the suppressor
    half = 0.0108

    # Slide: flat flanks, shoulders chamfered to a narrow top, a raked nose.
    slide = section("Slide", [(-half, 0.0140), (half, 0.0140), (half, 0.0400), (0.0072, 0.0468),
                              (-0.0072, 0.0468), (-half, 0.0400)], -0.0470, 0.1505, "slide", bevel=0.0009)
    nose = [box("nose", (0, 0.1530, 0.0130), (0.0150, 0.0100, 0.0050), "slide", bevel=0, tilt=math.radians(38)),
            box("brow", (0, 0.1540, 0.0500), (0.0150, 0.0100, 0.0040), "slide", bevel=0, tilt=math.radians(-32))]
    cut(slide, nose)
    side_grooves(slide, [-0.0400 + i * 0.0048 for i in range(7)], half, 0.0270, 0.0118, math.radians(14))
    side_grooves(slide, [0.1160 + i * 0.0048 for i in range(4)], half, 0.0250, 0.0095, math.radians(14))
    cut(slide, [box("port", (0.0100, 0.0480, 0.0410), (0.0075, 0.0200, 0.0085), "slide", bevel=0),
                cylinder("hole", (0, 0.140, 0.0235), (0, 0.162, 0.0235), 0.0054, "slide")])
    # What shows through the port, then the barrel and its crown.
    box("Chamber", (0.0012, 0.0480, 0.0340), (0.0068, 0.0198, 0.0072), "steel", bevel=0.0022)
    cylinder("Barrel", (0, 0.1330, 0.0235), (0, 0.1560, 0.0235), 0.0048, "steel", sides=18)
    cylinder("Bore", (0, 0.1555, 0.0235), (0, 0.1566, 0.0235), 0.0030, "bore", sides=12)
    cylinder("GuideRod", (0, 0.1470, 0.0158), (0, 0.1512, 0.0158), 0.0028, "steel", sides=10)

    # Sights: a notched rear and a ramped blade, each with its dots.
    top = 0.0468
    prism("SightRearBase", [(-0.0445, top - 0.001), (-0.0300, top - 0.001), (-0.0330, top + 0.0025), (-0.0445, top + 0.0025)],
          0.0085, "frame", bevel=0.0005)
    for side in (-1, 1):
        prism("SightRear%s" % ("L" if side < 0 else "R"),
              [(-0.0445, top + 0.0020), (-0.0350, top + 0.0020), (-0.0385, top + 0.0068 + 2 * lift), (-0.0445, top + 0.0068 + 2 * lift)],
              0.0026, "frame", bevel=0.0004, x=side * 0.0052)
        box("Dot%s" % ("L" if side < 0 else "R"), (side * 0.0052, -0.0447, top + 0.0042 + 2 * lift), (0.0012, 0.0004, 0.0012), "dot", bevel=0)
    prism("SightFront", [(0.1360, top - 0.001), (0.1470, top - 0.001), (0.1455, top + 0.0068 + 2 * lift), (0.1420, top + 0.0068 + 2 * lift)],
          0.0017, "frame", bevel=0.0003)
    box("DotF", (0, 0.1421, top + 0.0040 + 2 * lift), (0.0010, 0.0004, 0.0010), "dot", bevel=0)

    # Frame: beavertail, dust cover with a rail, and a squared trigger guard.
    prism("Frame", [(-0.0520, 0.0105), (-0.0420, 0.0145), (0.1400, 0.0145), (0.1400, 0.0045), (0.1340, -0.0030),
                    (0.0660, -0.0030), (0.0560, -0.0050), (0.0250, -0.0050), (-0.0200, -0.0040), (-0.0380, 0.0040),
                    (-0.0500, 0.0060)], 0.0102, "frame", bevel=0.0022)
    rail = prism("Rail", [(0.0780, 0.0030), (0.1340, 0.0030), (0.1340, -0.0030), (0.1270, -0.0085), (0.0780, -0.0085)],
                 0.0100, "frame", bevel=0.0007)
    cut(rail, [box("notch%d" % i, (0, 0.0920 + i * 0.0130, -0.0085), (0.0130, 0.0026, 0.0024), "frame", bevel=0)
               for i in range(3)])
    prism("Guard", [(0.0640, -0.0030), (0.0725, -0.0030), (0.0690, -0.0270), (0.0610, -0.0325), (0.0180, -0.0325),
                    (0.0150, -0.0250), (0.0580, -0.0255), (0.0640, -0.0200)], 0.0044, "frame", bevel=0.0012)
    prism("Trigger", [(0.0300, -0.0030), (0.0385, -0.0030), (0.0350, -0.0090), (0.0342, -0.0150), (0.0368, -0.0205),
                      (0.0420, -0.0228), (0.0330, -0.0232), (0.0285, -0.0180), (0.0277, -0.0100)], 0.0026, "steel", bevel=0.0006)

    # Grip: finger rises in front, a swelling palm behind, stippled side panels.
    prism("Grip", raked(shorter([(0.0270, 0.0060), (0.0262, -0.0240), (0.0292, -0.0360), (0.0258, -0.0490), (0.0292, -0.0610),
                         (0.0258, -0.0740), (0.0290, -0.0860), (0.0262, -0.1000), (0.0300, -0.1220), (-0.0300, -0.1240),
                         (-0.0318, -0.0920), (-0.0335, -0.0600), (-0.0292, -0.0300), (-0.0262, -0.0080), (-0.0300, 0.0080)], ORLAN_BUTT), RAKE),
          0.0122, "frame", bevel=0.0046)
    panel = [(0.0200, -0.0240), (0.0212, -0.1080), (-0.0232, -0.1100), (-0.0262, -0.0640), (-0.0205, -0.0240)]
    for side in (-1, 1):
        plate = prism("Panel%d" % side, raked(shorter(panel, ORLAN_BUTT), RAKE), 0.0006, "panel", bevel=0.0003, x=side * 0.0123)
        cut(plate, [box("k%d" % i, (side * 0.0130, 0.0, -0.0350 - i * 0.0085), (0.0005, 0.0320, 0.0009), "bore",
                        bevel=0, tilt=-RAKE + math.radians(22), pivot=(0, 0.0, 0.0120)) for i in range(7)])
        badge = rake_point(-0.0010, -0.0170)
        disc("Badge%d" % side, side, 0.0123, badge.y, badge.z, 0.0058, "steel")
        lettering("MarkBadge%d" % side, "OD", side, 0.0132, badge.y, badge.z, 0.0058, "bore")
    base = [(0.0325, -0.1215), (0.0345, -0.1285), (0.0300, -0.1335), (-0.0300, -0.1335), (-0.0325, -0.1225)]
    prism("Baseplate", raked(shorter(base, ORLAN_BUTT), RAKE), 0.0134, "steel", bevel=0.0018)

    # Controls: slide stop, magazine release, takedown lever, extractor and striker cover.
    prism("SlideStop", [(0.0020, 0.0120), (0.0260, 0.0128), (0.0262, 0.0092), (0.0110, 0.0086), (0.0030, 0.0066)],
          0.0010, "steel", bevel=0.0004, x=-0.0110)
    cylinder("MagRelease", (-0.0138, 0.0060, -0.0045), (-0.0098, 0.0060, -0.0045), 0.0050, "steel", sides=12)
    box("Takedown", (-0.0106, 0.0500, 0.0055), (0.0012, 0.0080, 0.0028), "steel", bevel=0.0006)
    for i, y in enumerate((-0.0120, 0.0660)):
        disc("Pin%d" % i, -1, 0.0101, y, 0.0040, 0.0024, "steel", sides=10)
    box("Extractor", (0.0108, 0.0155, 0.0372), (0.0006, 0.0120, 0.0021), "steel", bevel=0.0004)
    box("StrikerPlate", (0, -0.0474, 0.0280), (0.0062, 0.0008, 0.0098), "steel", bevel=0.0005)

    model = "DP-9S" if suppressed else "DP-9"
    # "Dot" names ride with the slide when it is racked.
    lettering("DotMarkModel", "ORLAN  " + model, -1, half + 0.0003, 0.0640, 0.0305, 0.0105)
    lettering("DotMarkCal", "9x19", -1, half + 0.0003, 0.0050, 0.0300, 0.0070)
    lettering("DotMarkMaker", "ORLAN DEFENCE WORKS", 1, half + 0.0003, 0.0660, 0.0280, 0.0056)
    lettering("DotMarkSerial", "OD 48-1207", 1, half + 0.0003, 0.0110, 0.0230, 0.0050)
    lettering("MarkFrameSerial", "OD481207", 1, 0.0105, 0.1080, 0.0080, 0.0048)

    if suppressed:
        # Threaded adapter and a long matte can over the barrel.
        cylinder("Adapter", (0, 0.1520, 0.0235), (0, 0.1700, 0.0235), 0.0070, "steel")
        cylinder("Suppressor", (0, 0.1650, 0.0235), (0, 0.2950, 0.0235), 0.0140, "can", sides=24)
        for i, y in enumerate((0.1700, 0.1760, 0.2840)):
            cylinder("Band%d" % i, (0, y, 0.0235), (0, y + 0.0030, 0.0235), 0.0147, "bore", sides=24)
        lettering("MarkCan", "ORLAN QD-9", -1, 0.0143, 0.2300, 0.0235, 0.0085)
    export(name)


def export(name):
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / name
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_animations=False, export_texcoords=False)
    triangles = sum(len(p.vertices) - 2 for o in bpy.data.objects for p in o.data.polygons)
    print("%s objects=%d triangles=%d bytes=%d" % (name, len(bpy.data.objects), triangles, path.stat().st_size))


def kyonshang_2000():
    """The starting sidearm, from an invented works: a cheap steel pistol with an
    exposed hammer, a rounded slide and a taped grip."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    half = 0.0100
    lean = math.radians(9)
    slide = section("Slide", [(-half, 0.0130), (half, 0.0130), (half, 0.0360), (0.0078, 0.0428), (0.0036, 0.0452),
                              (-0.0036, 0.0452), (-0.0078, 0.0428), (-half, 0.0360)], -0.0400, 0.1130, "worn", bevel=0.0010)
    cut(slide, [box("brow", (0, 0.1170, 0.0465), (0.0150, 0.0100, 0.0040), "worn", bevel=0, tilt=math.radians(-35)),
                box("port", (0.0095, 0.0350, 0.0395), (0.0070, 0.0165, 0.0080), "worn", bevel=0)])
    side_grooves(slide, [-0.0340 + i * 0.0052 for i in range(5)], half, 0.0270, 0.0110)
    box("Chamber", (0.0010, 0.0350, 0.0325), (0.0064, 0.0163, 0.0068), "steel", bevel=0.0020)
    cylinder("Barrel", (0, 0.1040, 0.0225), (0, 0.1170, 0.0225), 0.0052, "steel", sides=16)
    cylinder("Bore", (0, 0.1165, 0.0225), (0, 0.1178, 0.0225), 0.0033, "bore", sides=12)
    for side in (-1, 1):
        prism("SightRear%s" % ("L" if side < 0 else "R"), [(-0.0370, 0.0440), (-0.0290, 0.0440), (-0.0320, 0.0505), (-0.0370, 0.0505)],
              0.0022, "worn", bevel=0.0004, x=side * 0.0042)
    prism("SightFront", [(0.0980, 0.0440), (0.1085, 0.0440), (0.1065, 0.0502), (0.1030, 0.0502)], 0.0015, "worn", bevel=0.0003)
    prism("SlideSafety", [(-0.0300, 0.0345), (-0.0160, 0.0360), (-0.0140, 0.0325), (-0.0290, 0.0300)], 0.0010, "steel",
          bevel=0.0004, x=-0.0103)

    prism("Frame", [(-0.0440, 0.0095), (-0.0360, 0.0135), (0.1080, 0.0135), (0.1060, 0.0020), (0.0900, -0.0040),
                    (0.0500, -0.0045), (0.0200, -0.0050), (-0.0220, -0.0030), (-0.0340, 0.0050)], 0.0103, "scuffed", bevel=0.0024)
    prism("Guard", [(0.0520, -0.0040), (0.0600, -0.0040), (0.0585, -0.0180), (0.0530, -0.0270), (0.0420, -0.0305),
                    (0.0240, -0.0300), (0.0150, -0.0240), (0.0240, -0.0240), (0.0410, -0.0242), (0.0490, -0.0205),
                    (0.0522, -0.0140)], 0.0045, "scuffed", bevel=0.0012)
    prism("Trigger", [(0.0240, -0.0035), (0.0318, -0.0035), (0.0288, -0.0095), (0.0285, -0.0150), (0.0312, -0.0200),
                      (0.0358, -0.0222), (0.0268, -0.0222), (0.0226, -0.0170), (0.0218, -0.0100)], 0.0028, "worn", bevel=0.0006)
    prism("Hammer", [(-0.0400, 0.0150), (-0.0420, 0.0300), (-0.0485, 0.0405), (-0.0545, 0.0415), (-0.0550, 0.0350),
                     (-0.0495, 0.0330), (-0.0470, 0.0240), (-0.0465, 0.0140)], 0.0032, "steel", bevel=0.0008)

    grip = [(0.0262, 0.0060), (0.0264, -0.0110), (0.0268, -0.0400), (0.0285, -0.0900), (0.0300, -0.1140), (-0.0300, -0.1145),
            (-0.0335, -0.0760), (-0.0310, -0.0320), (-0.0285, 0.0070)]
    prism("Grip", raked(shorter(grip, KYON_BUTT), lean), 0.0126, "scuffed", bevel=0.0048)
    # Electrical tape wound round the grip, a little crooked.
    for i in range(5):
        top = -0.0270 - i * 0.0090
        skew = 0.0022 if i % 2 else -0.0016
        prism("Tape%d" % i, raked([(0.0284, top), (0.0284, top - 0.0068 + skew), (-0.0326, top - 0.0068 - skew), (-0.0326, top)], lean),
              0.0131, "tape", bevel=0.0012)
    badge = rake_point(0.0, -0.0140)
    for side in (-1, 1):
        disc("Badge%d" % side, side, 0.0127, badge.y, badge.z, 0.0060, "brass")
        lettering("MarkBadge%d" % side, "K", side, 0.0134, badge.y, badge.z, 0.0080, "bore")
    prism("Baseplate", raked(shorter([(0.0320, -0.1125), (0.0330, -0.1215), (-0.0310, -0.1215), (-0.0318, -0.1130)], KYON_BUTT), lean),
          0.0134, "worn", bevel=0.0018)
    cylinder("MagRelease", (-0.0132, 0.0040, -0.0040), (-0.0098, 0.0040, -0.0040), 0.0042, "worn", sides=10)
    for i, y in enumerate((-0.0140, 0.0560)):
        disc("Pin%d" % i, -1, 0.0102, y, 0.0040, 0.0026, "worn", sides=8)

    lettering("DotMarkModel", "KYONSHANG  M2000", -1, half + 0.0003, 0.0500, 0.0295, 0.0088)
    lettering("DotMarkCal", "CAL 9mm  No 048213", 1, half + 0.0003, 0.0780, 0.0280, 0.0058)
    export("pistol_kyonshang.glb")


def compact_smg():
    """Vesko PM-24, from an invented maker: a stamped receiver with a rounded top,
    a drilled barrel jacket, the magazine in the grip and a wire stock folded short.
    Origin stays at the middle of the pistol grip so it sits in the hand like the handguns."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    half = 0.0165
    receiver = section("Receiver", [(-half, 0.0040), (half, 0.0040), (half, 0.0400), (0.0125, 0.0500), (0.0060, 0.0535),
                                    (-0.0060, 0.0535), (-0.0125, 0.0500), (-half, 0.0400)], -0.0520, 0.1800, "slide", bevel=0.0012)
    cut(receiver, [box("port", (0.0150, 0.0420, 0.0360), (0.0060, 0.0260, 0.0085), "slide", bevel=0),
                   box("track", (-0.0165, 0.0900, 0.0440), (0.0022, 0.0520, 0.0022), "slide", bevel=0)])
    box("Bolt", (0.0060, 0.0420, 0.0350), (0.0090, 0.0255, 0.0080), "steel", bevel=0.0030)
    box("BoltCover", (0.0172, 0.0420, 0.0258), (0.0010, 0.0280, 0.0024), "steel", bevel=0.0005)
    cylinder("Handle", (-0.0150, 0.1150, 0.0440), (-0.0260, 0.1150, 0.0440), 0.0042, "steel", sides=10)
    # Lower: the magazine housing runs down into the grip; an angled front.
    prism("Lower", [(-0.0520, 0.0050), (0.1800, 0.0050), (0.1680, -0.0090), (0.0700, -0.0120), (0.0300, -0.0120),
                    (-0.0340, -0.0060), (-0.0520, -0.0020)], 0.0148, "frame", bevel=0.0022)
    section("Cap", [(-0.0150, 0.0050), (0.0150, 0.0050), (0.0150, 0.0400), (0.0060, 0.0505), (-0.0060, 0.0505), (-0.0150, 0.0400)],
            -0.0640, -0.0520, "frame", bevel=0.0016)

    # Barrel jacket drilled both ways, a collar at each end and a slotted brake.
    jacket = cylinder("Shroud", (0, 0.1800, 0.0280), (0, 0.2900, 0.0280), 0.0150, "frame", sides=24)
    holes = []
    for i in range(5):
        y = 0.1970 + i * 0.0190
        holes.append(cylinder("hx%d" % i, (-0.0200, y, 0.0280), (0.0200, y, 0.0280), 0.0048, "bore", sides=12))
        holes.append(cylinder("hz%d" % i, (0, y + 0.0095, 0.0080), (0, y + 0.0095, 0.0480), 0.0044, "bore", sides=12))
    cut(jacket, [cylinder("inside", (0, 0.1850, 0.0280), (0, 0.2850, 0.0280), 0.0122, "bore", sides=24)] + holes)
    cylinder("Barrel", (0, 0.1780, 0.0280), (0, 0.2950, 0.0280), 0.0062, "steel", sides=16)
    for i, y in enumerate((0.1800, 0.2860)):
        cylinder("Collar%d" % i, (0, y, 0.0280), (0, y + 0.0060, 0.0280), 0.0166, "steel", sides=24)
    brake = cylinder("Brake", (0, 0.2920, 0.0280), (0, 0.3150, 0.0280), 0.0105, "steel", sides=18)
    cut(brake, [box("b%d" % i, (0, 0.2990 + i * 0.0075, 0.0380), (0.0140, 0.0018, 0.0070), "bore", bevel=0) for i in range(2)])
    cylinder("Bore", (0, 0.3140, 0.0280), (0, 0.3160, 0.0280), 0.0048, "bore", sides=12)

    # Hooded post at the front, a drum aperture at the back.
    prism("SightFrontBase", [(0.1620, 0.0530), (0.1790, 0.0530), (0.1750, 0.0600), (0.1660, 0.0600)], 0.0080, "frame", bevel=0.0006)
    box("SightFront", (0, 0.1705, 0.0650), (0.0012, 0.0016, 0.0058), "steel", bevel=0.0003)
    for side in (-1, 1):
        prism("SightGuard%s" % ("L" if side < 0 else "R"), [(0.1665, 0.0590), (0.1745, 0.0590), (0.1735, 0.0725), (0.1680, 0.0725)],
              0.0010, "frame", bevel=0.0003, x=side * 0.0068)
    prism("SightRearBase", [(-0.0440, 0.0530), (-0.0180, 0.0530), (-0.0220, 0.0600), (-0.0420, 0.0600)], 0.0090, "frame", bevel=0.0006)
    drum = cylinder("SightRear", (0, -0.0340, 0.0645), (0, -0.0270, 0.0645), 0.0072, "steel", sides=18)
    cut(drum, [cylinder("peep", (0, -0.0400, 0.0655), (0, -0.0200, 0.0655), 0.0026, "bore", sides=10)])

    # Wire stock: two rods run back to a curved butt plate.
    for side in (-1, 1):
        cylinder("StockRod%s" % ("L" if side < 0 else "R"), (side * 0.0115, -0.0600, 0.0330), (side * 0.0115, -0.1120, 0.0330),
                 0.0032, "steel", sides=10)
    prism("StockPad", [(-0.1120, 0.0480), (-0.1180, 0.0450), (-0.1215, 0.0150), (-0.1190, -0.0140), (-0.1130, -0.0150),
                       (-0.1140, 0.0150), (-0.1110, 0.0400)], 0.0150, "frame", bevel=0.0020)
    cylinder("SlingLoop", (-0.0165, -0.0440, 0.0200), (-0.0200, -0.0440, 0.0200), 0.0058, "steel", sides=12)

    # Trigger group and grip.
    prism("Guard", [(0.0470, -0.0100), (0.0550, -0.0100), (0.0520, -0.0290), (0.0430, -0.0345), (0.0140, -0.0345),
                    (0.0120, -0.0275), (0.0400, -0.0280), (0.0465, -0.0230)], 0.0042, "frame", bevel=0.0010)
    prism("Trigger", [(0.0170, -0.0100), (0.0250, -0.0100), (0.0222, -0.0150), (0.0218, -0.0205), (0.0246, -0.0255),
                      (0.0290, -0.0275), (0.0202, -0.0278), (0.0162, -0.0230), (0.0155, -0.0160)], 0.0025, "steel", bevel=0.0006)
    prism("Grip", raked([(0.0280, 0.0040), (0.0270, -0.0300), (0.0292, -0.0700), (0.0300, -0.1220), (-0.0295, -0.1240),
                         (-0.0320, -0.0800), (-0.0300, -0.0360), (-0.0270, -0.0120), (-0.0290, 0.0040)], RAKE),
          0.0130, "frame", bevel=0.0046)
    panel = [(0.0190, -0.0300), (0.0215, -0.1100), (-0.0222, -0.1120), (-0.0240, -0.0600), (-0.0200, -0.0300)]
    for side in (-1, 1):
        plate = prism("Panel%d" % side, raked(panel, RAKE), 0.0006, "panel", bevel=0.0003, x=side * 0.0131)
        cut(plate, [box("k%d" % i, (side * 0.0138, 0.0, -0.0400 - i * 0.0085), (0.0005, 0.0320, 0.0009), "bore",
                        bevel=0, tilt=-RAKE, pivot=(0, 0.0, 0.0120)) for i in range(8)])
    # A long straight magazine seated in the grip, raked with it, ribbed.
    prism("Magazine", raked([(0.0225, -0.1100), (0.0225, -0.2100), (-0.0225, -0.2100), (-0.0225, -0.1100)], RAKE),
          0.0118, "steel", bevel=0.0030)
    for side in (-1, 1):
        for i, f in enumerate((-0.0080, 0.0080)):
            prism("MagRib%d%d" % (i, side), raked([(f + 0.0022, -0.1300), (f + 0.0022, -0.2040), (f - 0.0022, -0.2040), (f - 0.0022, -0.1300)], RAKE),
                  0.0004, "frame", bevel=0, x=side * 0.0120)
    prism("Baseplate", raked([(0.0262, -0.2085), (0.0270, -0.2175), (-0.0260, -0.2175), (-0.0265, -0.2085)], RAKE),
          0.0135, "frame", bevel=0.0012)

    # Vertical foregrip under the jacket: this is where the support hand goes.
    box("ForegripStem", (0, 0.1400, -0.0135), (0.0095, 0.0150, 0.0060), "steel", bevel=0.0012)
    prism("Foregrip", [(0.1545, -0.0180), (0.1530, -0.0500), (0.1555, -0.0960), (0.1580, -0.1010), (0.1245, -0.1010),
                       (0.1265, -0.0900), (0.1255, -0.0180)], 0.0122, "frame", bevel=0.0050)
    for i in range(4):
        box("Rib%d" % i, (0, 0.1400, -0.0340 - i * 0.0160), (0.0126, 0.0132, 0.0022), "panel", bevel=0.0006)

    # Selector with its three positions, screws, and the maker's markings.
    prism("Selector", [(0.0180, 0.0080), (0.0340, 0.0130), (0.0352, 0.0098), (0.0200, 0.0040)], 0.0014, "steel", bevel=0.0006, x=-0.0172)
    disc("SelectorPin", -1, 0.0166, 0.0200, 0.0070, 0.0042, "steel", sides=12)
    lettering("MarkSelector", "S  1  A", -1, half + 0.0003, 0.0290, 0.0195, 0.0068)
    for i, y in enumerate((-0.0360, 0.1500)):
        for side in (-1, 1):
            disc("Screw%d%d" % (i, side), side, half, y, 0.0110, 0.0030, "steel", sides=10)
    lettering("MarkModel", "VESKO  PM-24", -1, half + 0.0003, 0.0920, 0.0240, 0.0130)
    lettering("MarkCal", "9x19", -1, half + 0.0003, 0.1600, 0.0240, 0.0085)
    lettering("MarkMaker", "VESKO ARSENAL", 1, half + 0.0003, 0.1280, 0.0300, 0.0100)
    lettering("MarkSerial", "VA 7731-B", 1, half + 0.0003, 0.1280, 0.0150, 0.0080)
    export("smg_compact.glb")


def long_grip():
    """Pistol grip and trigger group shared by the long arms, at the origin like the handguns'."""
    box("GuardFront", (0, 0.0460, -0.0140), (0.0040, 0.0045, 0.0170), "frame", bevel=0.0010)
    box("GuardBottom", (0, 0.0120, -0.0290), (0.0040, 0.0360, 0.0045), "frame", bevel=0.0010)
    box("Trigger", (0, 0.0190, -0.0100), (0.0024, 0.0042, 0.0125), "steel", bevel=0.0006, tilt=math.radians(-10))
    box("Grip", (0, 0.0, -0.0560), (0.0140, 0.0270, 0.0620), "frame", bevel=0.0030, tilt=-RAKE, pivot=(0, 0.0, 0.0120))


def machine_gun():
    """A belt-fed squad gun: deep receiver, a shrouded heavy barrel, a box of belt under it and a bipod."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    long_grip()
    box("Receiver", (0, 0.0700, 0.0340), (0.0230, 0.1500, 0.0330), "slide", bevel=0.0030)
    box("FeedCover", (0, 0.0500, 0.0730), (0.0200, 0.0850, 0.0090), "frame", bevel=0.0020)
    shroud = cylinder("Shroud", (0, 0.2200, 0.0360), (0, 0.4400, 0.0360), 0.0230, "frame", sides=18)
    cut(shroud, [box("v%d" % i, (0, 0.2450 + i * 0.0320, 0.0360), (0.0300, 0.0080, 0.0080), "bore", bevel=0) for i in range(6)])
    cylinder("Barrel", (0, 0.4300, 0.0360), (0, 0.5400, 0.0360), 0.0125, "steel", sides=14)
    cylinder("Brake", (0, 0.5350, 0.0360), (0, 0.5750, 0.0360), 0.0180, "steel", sides=10)
    cylinder("Bore", (0, 0.5740, 0.0360), (0, 0.5770, 0.0360), 0.0060, "bore", sides=10)
    box("Box", (-0.0100, 0.1150, -0.0600), (0.0400, 0.0520, 0.0550), "scuffed", bevel=0.0040)
    box("Latch", (-0.0505, 0.1150, -0.0220), (0.0030, 0.0140, 0.0100), "steel", bevel=0.0008)
    for i in range(6):
        cylinder("Round%d" % i, (-0.0300 + i * 0.0050, 0.0700 + i * 0.0150, 0.0010 + i * 0.0060), (-0.0300 + i * 0.0050, 0.0950 + i * 0.0150, 0.0010 + i * 0.0060), 0.0045, "tape", sides=8)
    box("Carry", (0, 0.1500, 0.1100), (0.0060, 0.0450, 0.0060), "frame", bevel=0.0018)
    box("CarryPost", (0, 0.1150, 0.0900), (0.0050, 0.0050, 0.0180), "frame", bevel=0.0010)
    for side in (-1, 1):
        cylinder("Leg%d" % side, (side * 0.0180, 0.4100, 0.0150), (side * 0.0340, 0.2700, -0.0050), 0.0055, "frame", sides=8)
    box("Stock", (0, -0.1300, 0.0250), (0.0180, 0.0550, 0.0300), "frame", bevel=0.0050)
    box("StockDrop", (0, -0.1650, -0.0050), (0.0170, 0.0220, 0.0500), "frame", bevel=0.0050)
    box("StockPad", (0, -0.1920, 0.0100), (0.0200, 0.0060, 0.0650), "bore", bevel=0.0024)
    box("Foregrip", (0, 0.2350, -0.0100), (0.0160, 0.0450, 0.0180), "frame", bevel=0.0040)
    export("mg_field.glb")


def marksman_rifle():
    """A long bolt-action with a big scope, a thin barrel and a slim stock."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    long_grip()
    box("Receiver", (0, 0.0500, 0.0310), (0.0170, 0.1200, 0.0240), "slide", bevel=0.0026)
    box("Fore", (0, 0.2300, 0.0180), (0.0180, 0.0900, 0.0180), "scuffed", bevel=0.0050)
    cylinder("Barrel", (0, 0.1600, 0.0360), (0, 0.6100, 0.0360), 0.0100, "steel", sides=14)
    cylinder("Brake", (0, 0.6050, 0.0360), (0, 0.6500, 0.0360), 0.0150, "frame", sides=12)
    cylinder("Bore", (0, 0.6490, 0.0360), (0, 0.6520, 0.0360), 0.0050, "bore", sides=10)
    cylinder("ScopeTube", (0, -0.0300, 0.0960), (0, 0.1600, 0.0960), 0.0165, "frame", sides=16)
    cylinder("Objective", (0, 0.1500, 0.0960), (0, 0.2150, 0.0960), 0.0280, "frame", sides=18)
    cylinder("Lens", (0, 0.2140, 0.0960), (0, 0.2180, 0.0960), 0.0230, "slide", sides=18)
    cylinder("Eyepiece", (0, -0.0800, 0.0960), (0, -0.0250, 0.0960), 0.0220, "frame", sides=16)
    cylinder("Turret", (0, 0.0650, 0.1100), (0, 0.0650, 0.1280), 0.0100, "steel", sides=10)
    for y in (0.0100, 0.1200):
        box("Ring%d" % int(y * 1000), (0, y, 0.0680), (0.0080, 0.0070, 0.0150), "steel", bevel=0.0012)
    cylinder("Bolt", (0.0170, 0.0000, 0.0400), (0.0480, -0.0100, 0.0250), 0.0045, "steel", sides=8)
    cylinder("Knob", (0.0470, -0.0097, 0.0255), (0.0580, -0.0130, 0.0200), 0.0090, "steel", sides=10)
    box("Magazine", (0, 0.0850, -0.0120), (0.0120, 0.0300, 0.0300), "frame", bevel=0.0018)
    box("Stock", (0, -0.1350, 0.0150), (0.0160, 0.0750, 0.0250), "scuffed", bevel=0.0060)
    box("Cheek", (0, -0.1400, 0.0480), (0.0150, 0.0450, 0.0100), "tape", bevel=0.0040)
    box("Butt", (0, -0.2000, -0.0080), (0.0160, 0.0200, 0.0520), "scuffed", bevel=0.0060)
    box("Pad", (0, -0.2230, -0.0020), (0.0180, 0.0060, 0.0600), "bore", bevel=0.0024)
    export("rifle_marksman.glb")


def rocket_launcher():
    """A shoulder tube with a warhead showing at the front, two grips and a sight."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    long_grip()
    cylinder("Tube", (0, -0.3200, 0.0650), (0, 0.3600, 0.0650), 0.0440, "can", sides=20)
    for i, y in enumerate((-0.3200, -0.1000, 0.1800, 0.3450)):
        cylinder("Band%d" % i, (0, y, 0.0650), (0, y + 0.0220, 0.0650), 0.0490, "frame", sides=20)
    cylinder("Venturi", (0, -0.3900, 0.0650), (0, -0.3200, 0.0650), 0.0560, "frame", sides=20)
    cylinder("Throat", (0, -0.3920, 0.0650), (0, -0.3890, 0.0650), 0.0440, "bore", sides=20)
    cylinder("Neck", (0, 0.3600, 0.0650), (0, 0.4100, 0.0650), 0.0400, "tape", sides=18)
    cylinder("Warhead", (0, 0.4100, 0.0650), (0, 0.4800, 0.0650), 0.0600, "scuffed", sides=20)
    cylinder("Nose", (0, 0.4800, 0.0650), (0, 0.5300, 0.0650), 0.0350, "scuffed", sides=18)
    cylinder("Fuse", (0, 0.5300, 0.0650), (0, 0.5550, 0.0650), 0.0120, "steel", sides=10)
    box("Mount", (0, 0.0200, 0.0180), (0.0120, 0.0600, 0.0100), "frame", bevel=0.0016)
    box("FrontGrip", (0, 0.1700, -0.0200), (0.0130, 0.0170, 0.0450), "frame", bevel=0.0030)
    box("Sight", (-0.0500, 0.0600, 0.1150), (0.0100, 0.0300, 0.0220), "slide", bevel=0.0020)
    box("SightPost", (-0.0420, 0.0600, 0.0900), (0.0050, 0.0120, 0.0100), "steel", bevel=0.0008)
    export("launcher_rocket.glb")


def suppressor():
    """A screw-on can, origin at the muzzle, running along +y. Fitted to any weapon without one."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cylinder("Adapter", (0, -0.0040, 0), (0, 0.0220, 0), 0.0075, "steel", sides=16)
    cylinder("Can", (0, 0.0100, 0), (0, 0.1500, 0), 0.0150, "can", sides=20)
    for i in range(4):
        cylinder("Band%d" % i, (0, 0.0400 + i * 0.0270, 0), (0, 0.0430 + i * 0.0270, 0), 0.0157, "bore", sides=20)
    cylinder("Cap", (0, 0.1500, 0), (0, 0.1530, 0), 0.0110, "steel", sides=16)
    cylinder("Hole", (0, 0.1528, 0), (0, 0.1535, 0), 0.0048, "bore", sides=10)
    export("suppressor.glb")


def extension(name, rake, pivot_z, top, half_x, half_y, drop, steel):
    """A longer magazine: a block continuing the grip below `top`, then a new floor plate."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    pivot = (0, 0.0, pivot_z)
    box("MagExtension", (0, 0.0, top - drop / 2), (half_x - 0.0008, half_y - 0.0015, drop / 2), steel,
        bevel=0.0010, tilt=-rake, pivot=pivot)
    box("ExtPlate", (0, 0.0, top - drop - 0.0045), (half_x + 0.0004, half_y + 0.0010, 0.0045), steel,
        bevel=0.0010, tilt=-rake, pivot=pivot)
    export(name)


def build():
    kyonshang_2000()
    service_pistol("pistol.glb", suppressed=False)
    service_pistol("pistol_suppressed.glb", suppressed=True)
    compact_smg()
    machine_gun()
    marksman_rifle()
    rocket_launcher()
    suppressor()
    extension("ext_service.glb", RAKE, 0.0120, -0.1063, 0.0132, 0.0300, 0.0220, "steel")
    extension("ext_kyonshang.glb", math.radians(9), 0.0120, -0.0952, 0.0130, 0.0300, 0.0200, "worn")
    extension("ext_smg.glb", RAKE, 0.0120, -0.2175, 0.0135, 0.0270, 0.0420, "steel")


build()
