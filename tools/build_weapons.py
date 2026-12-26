"""Builds the original handgun models in assets/weapons.

Run with Blender 4.x/5.x:  blender -b -P tools/build_weapons.py
or with the bpy module:    python tools/build_weapons.py

Generic weapons from invented makers, not any particular maker's design: the Kyonshang
P-25 pocket pistol (the starting sidearm), a plated .22, a snub revolver, a duty pistol and its suppressed variant,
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
    "wood": ((0.33, 0.21, 0.12), 0.0, 0.70),
    "glass": ((0.16, 0.30, 0.42), 0.60, 0.12),
    "olive": ((0.23, 0.25, 0.17), 0.15, 0.72),
    "chrome": ((0.72, 0.73, 0.75), 0.60, 0.26),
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


def pocket_frame(rake, grip_mat, guard_mat, butt):
    """What the two pocket pistols share: a stubby frame, a small guard and a short grip."""
    prism("Frame", [(-0.0400, 0.0100), (-0.0330, 0.0135), (0.0760, 0.0135), (0.0740, 0.0020), (0.0600, -0.0040),
                    (0.0200, -0.0050), (-0.0220, -0.0030), (-0.0320, 0.0050)], 0.0094, guard_mat, bevel=0.0022)
    prism("Guard", [(0.0450, -0.0040), (0.0525, -0.0040), (0.0505, -0.0190), (0.0440, -0.0268), (0.0240, -0.0268),
                    (0.0160, -0.0215), (0.0250, -0.0212), (0.0405, -0.0212), (0.0450, -0.0165)], 0.0040, guard_mat, bevel=0.0012)
    prism("Trigger", [(0.0235, -0.0035), (0.0308, -0.0035), (0.0280, -0.0090), (0.0278, -0.0135), (0.0302, -0.0180),
                      (0.0340, -0.0196), (0.0258, -0.0196), (0.0220, -0.0150), (0.0214, -0.0095)], 0.0026, "steel", bevel=0.0006)
    grip = [(0.0232, 0.0060), (0.0236, -0.0120), (0.0240, -0.0400), (0.0252, -0.0900), (0.0262, -0.1140), (-0.0262, -0.1145),
            (-0.0296, -0.0760), (-0.0280, -0.0320), (-0.0258, 0.0070)]
    prism("Grip", raked(shorter(grip, butt), rake), 0.0112, grip_mat, bevel=0.0040)
    prism("Baseplate", raked(shorter([(0.0280, -0.1125), (0.0290, -0.1215), (-0.0272, -0.1215), (-0.0280, -0.1130)], butt), rake),
          0.0119, "steel", bevel=0.0016)
    cylinder("MagRelease", (-0.0118, 0.0035, -0.0040), (-0.0090, 0.0035, -0.0040), 0.0038, "steel", sides=10)


def kyonshang_p25():
    """The starting sidearm, from an invented works: a tiny .25 pocket pistol, cheap
    cast slide, striker fired, with a turn of tape where a grip plate cracked."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    half = 0.0095
    lean = math.radians(14)
    slide = section("Slide", [(-half, 0.0130), (half, 0.0130), (half, 0.0340), (0.0070, 0.0400), (-0.0070, 0.0400),
                              (-half, 0.0340)], -0.0380, 0.0800, "worn", bevel=0.0012)
    cut(slide, [box("brow", (0, 0.0840, 0.0420), (0.0150, 0.0100, 0.0040), "worn", bevel=0, tilt=math.radians(-35)),
                box("port", (0.0090, 0.0240, 0.0355), (0.0065, 0.0125, 0.0070), "worn", bevel=0)])
    side_grooves(slide, [-0.0320 + i * 0.0048 for i in range(5)], half, 0.0250, 0.0095)
    box("Chamber", (0.0010, 0.0240, 0.0295), (0.0060, 0.0123, 0.0060), "steel", bevel=0.0018)
    cylinder("Barrel", (0, 0.0720, 0.0215), (0, 0.0830, 0.0215), 0.0044, "steel", sides=14)
    cylinder("Bore", (0, 0.0825, 0.0215), (0, 0.0838, 0.0215), 0.0024, "bore", sides=10)
    for side in (-1, 1):
        prism("SightRear%s" % ("L" if side < 0 else "R"), [(-0.0355, 0.0395), (-0.0290, 0.0395), (-0.0312, 0.0440), (-0.0355, 0.0440)],
              0.0018, "worn", bevel=0.0004, x=side * 0.0036)
    prism("SightFront", [(0.0680, 0.0395), (0.0765, 0.0395), (0.0748, 0.0442), (0.0718, 0.0442)], 0.0012, "worn", bevel=0.0003)
    pocket_frame(lean, "scuffed", "scuffed", 0.62)
    for i in range(3):
        top = -0.0280 - i * 0.0095
        skew = 0.0022 if i % 2 else -0.0016
        prism("Tape%d" % i, raked([(0.0254, top), (0.0254, top - 0.0070 + skew), (-0.0290, top - 0.0070 - skew), (-0.0290, top)], lean),
              0.0117, "tape", bevel=0.0012)
    badge = rake_point(0.0, -0.0140)
    for side in (-1, 1):
        disc("Badge%d" % side, side, 0.0113, badge.y, badge.z, 0.0054, "brass")
        lettering("MarkBadge%d" % side, "K", side, 0.0120, badge.y, badge.z, 0.0072, "bore")
    lettering("DotMarkModel", "KYONSHANG  P-25", -1, half + 0.0003, 0.0250, 0.0270, 0.0072)
    lettering("DotMarkCal", ".25  No 048213", 1, half + 0.0003, 0.0530, 0.0240, 0.0052)
    export("pistol_kyonshang.glb")


def harlan_j22():
    """Harlan J-22, from an invented works: a bright plated .22 with a square slide
    and brown plastic grips."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    half = 0.0092
    lean = math.radians(14)
    slide = section("Slide", [(-half, 0.0130), (half, 0.0130), (half, 0.0378), (0.0078, 0.0392), (-0.0078, 0.0392),
                              (-half, 0.0378)], -0.0420, 0.0920, "chrome", bevel=0.0007)
    cut(slide, [box("port", (0.0090, 0.0280, 0.0355), (0.0062, 0.0135, 0.0065), "chrome", bevel=0)])
    side_grooves(slide, [-0.0365 + i * 0.0038 for i in range(8)], half, 0.0270, 0.0100)
    box("Chamber", (0.0008, 0.0280, 0.0295), (0.0058, 0.0133, 0.0058), "steel", bevel=0.0016)
    cylinder("Barrel", (0, 0.0860, 0.0215), (0, 0.0945, 0.0215), 0.0040, "steel", sides=14)
    cylinder("Bore", (0, 0.0940, 0.0215), (0, 0.0953, 0.0215), 0.0019, "bore", sides=10)
    prism("SightRear", [(-0.0400, 0.0388), (-0.0320, 0.0388), (-0.0345, 0.0432), (-0.0400, 0.0432)], 0.0042, "chrome", bevel=0.0004)
    prism("SightFront", [(0.0800, 0.0388), (0.0880, 0.0388), (0.0866, 0.0430), (0.0840, 0.0430)], 0.0011, "chrome", bevel=0.0003)
    prism("Safety", [(-0.0340, 0.0110), (-0.0190, 0.0120), (-0.0180, 0.0080), (-0.0330, 0.0066)], 0.0010, "steel",
          bevel=0.0004, x=-0.0099)
    pocket_frame(lean, "frame", "frame", 0.66)
    panel = [(0.0170, -0.0220), (0.0185, -0.0860), (-0.0222, -0.0875), (-0.0240, -0.0520), (-0.0190, -0.0220)]
    for side in (-1, 1):
        prism("Panel%d" % side, raked(shorter(panel, 0.66), lean), 0.0006, "wood", bevel=0.0003, x=side * 0.0113)
        badge = rake_point(-0.0010, -0.0200)
        disc("Badge%d" % side, side, 0.0113, badge.y, badge.z, 0.0050, "chrome")
        lettering("MarkBadge%d" % side, "H", side, 0.0120, badge.y, badge.z, 0.0064, "bore")
    lettering("DotMarkModel", "HARLAN  J-22", -1, half + 0.0003, 0.0330, 0.0260, 0.0078, "bore")
    lettering("DotMarkCal", ".22 LR", 1, half + 0.0003, 0.0660, 0.0250, 0.0060, "bore")
    export("pistol_harlan.glb")


def rossetti_68():
    """Rossetti 68, from an invented works: a snub .38 revolver with a fluted
    cylinder, an exposed hammer and worn walnut grips. Nothing on it is named
    like a slide part, so nothing moves when a dud round is cleared."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    axis = 0.0250
    lean = math.radians(20)
    drum = cylinder("Cylinder", (0, 0.0040, 0.0175), (0, 0.0500, 0.0175), 0.0190, "worn", sides=30)
    cut(drum, [cylinder("flute%d" % i, (math.cos(a) * 0.0215, 0.0140, 0.0175 + math.sin(a) * 0.0215),
                        (math.cos(a) * 0.0215, 0.0520, 0.0175 + math.sin(a) * 0.0215), 0.0052, "bore", sides=12)
               for i, a in enumerate(math.radians(30 + 60 * k) for k in range(6))])
    cylinder("Pin", (0, 0.0500, 0.0175), (0, 0.0600, 0.0175), 0.0036, "steel", sides=10)
    # The frame goes round the drum: a top strap, the recoil shield and the yoke under the barrel.
    prism("TopStrap", [(-0.0180, 0.0365), (0.0600, 0.0365), (0.0600, 0.0420), (-0.0080, 0.0420)], 0.0060, "worn", bevel=0.0008)
    prism("Shield", [(-0.0280, -0.0020), (0.0030, -0.0020), (0.0030, 0.0400), (-0.0120, 0.0400), (-0.0250, 0.0250)], 0.0098, "worn", bevel=0.0016)
    prism("Yoke", [(0.0510, -0.0030), (0.0640, -0.0030), (0.0640, 0.0390), (0.0510, 0.0390)], 0.0070, "worn", bevel=0.0012)
    prism("Frame", [(-0.0300, 0.0060), (0.0600, 0.0010), (0.0560, -0.0050), (-0.0200, -0.0060), (-0.0320, -0.0010)], 0.0086, "worn", bevel=0.0016)
    cylinder("Barrel", (0, 0.0620, axis + 0.0040), (0, 0.1140, axis + 0.0040), 0.0078, "worn", sides=18)
    cylinder("Bore", (0, 0.1135, axis + 0.0040), (0, 0.1148, axis + 0.0040), 0.0046, "bore", sides=12)
    prism("Rib", [(0.0600, 0.0350), (0.1140, 0.0350), (0.1140, 0.0390), (0.0600, 0.0400)], 0.0026, "worn", bevel=0.0004)
    cylinder("Ejector", (0, 0.0600, 0.0175), (0, 0.0900, 0.0175), 0.0030, "steel", sides=10)
    prism("BladeFront", [(0.0980, 0.0388), (0.1120, 0.0388), (0.1100, 0.0470), (0.1055, 0.0470)], 0.0014, "steel", bevel=0.0003)
    prism("Guard", [(0.0420, -0.0050), (0.0500, -0.0050), (0.0480, -0.0220), (0.0400, -0.0310), (0.0180, -0.0300),
                    (0.0100, -0.0230), (0.0190, -0.0228), (0.0370, -0.0250), (0.0425, -0.0190)], 0.0040, "worn", bevel=0.0012)
    prism("Trigger", [(0.0190, -0.0050), (0.0265, -0.0050), (0.0236, -0.0105), (0.0234, -0.0155), (0.0260, -0.0205),
                      (0.0300, -0.0222), (0.0212, -0.0222), (0.0174, -0.0170), (0.0168, -0.0110)], 0.0028, "steel", bevel=0.0006)
    prism("Hammer", [(-0.0250, 0.0180), (-0.0270, 0.0330), (-0.0340, 0.0430), (-0.0420, 0.0445), (-0.0425, 0.0385),
                     (-0.0355, 0.0360), (-0.0320, 0.0270), (-0.0315, 0.0160)], 0.0030, "steel", bevel=0.0008)
    grip = [(0.0140, 0.0050), (0.0128, -0.0240), (0.0176, -0.0520), (0.0208, -0.0800), (0.0232, -0.0920), (-0.0240, -0.0960),
            (-0.0290, -0.0700), (-0.0284, -0.0360), (-0.0300, -0.0060), (-0.0262, 0.0080)]
    prism("Grip", raked(grip, lean), 0.0120, "wood", bevel=0.0060)
    medal = rake_point(-0.0040, -0.0200)
    for side in (-1, 1):
        disc("Badge%d" % side, side, 0.0121, medal.y, medal.z, 0.0052, "brass")
        lettering("MarkBadge%d" % side, "R", side, 0.0128, medal.y, medal.z, 0.0068, "bore")
    lettering("MarkModel", "ROSSETTI  68", -1, 0.0081, 0.0880, axis + 0.0040, 0.0066)
    lettering("MarkCal", ".38 SPL", 1, 0.0081, 0.0880, axis + 0.0040, 0.0062)
    export("revolver_rossetti.glb")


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


def cone(name, start, end, first, last, up, mat, sides=20, x=0.0, bevel=0.0006):
    """A round body along the gun whose radius goes from first to last."""
    ring = lambda y, r: [(x + r * math.cos(math.tau * i / sides), y, up + r * math.sin(math.tau * i / sides)) for i in range(sides)]
    return solid(name, [ring(start, first), ring(end, last)], mat, bevel)


def long_grip():
    """Pistol grip and trigger group shared by the long arms, at the origin like the handguns'."""
    prism("Guard", [(0.0470, 0.0080), (0.0560, 0.0080), (0.0520, -0.0240), (0.0430, -0.0335), (0.0140, -0.0335),
                    (0.0120, -0.0260), (0.0400, -0.0265), (0.0465, -0.0200)], 0.0042, "frame", bevel=0.0010)
    prism("Trigger", [(0.0170, 0.0060), (0.0250, 0.0060), (0.0222, -0.0070), (0.0218, -0.0150), (0.0246, -0.0200),
                      (0.0290, -0.0222), (0.0202, -0.0225), (0.0162, -0.0180), (0.0155, -0.0100)], 0.0026, "steel", bevel=0.0006)
    prism("Grip", raked([(0.0265, 0.0080), (0.0255, -0.0220), (0.0305, -0.0340), (0.0265, -0.0480), (0.0310, -0.0620),
                         (0.0272, -0.0780), (0.0300, -0.1140), (-0.0270, -0.1180), (-0.0305, -0.0760), (-0.0275, -0.0300),
                         (-0.0300, 0.0080)], RAKE), 0.0140, "frame", bevel=0.0050)
    for side in (-1, 1):
        prism("Panel%d" % side, raked([(0.0180, -0.0360), (0.0190, -0.1040), (-0.0200, -0.1060), (-0.0215, -0.0360)], RAKE),
              0.0006, "panel", bevel=0.0003, x=side * 0.0141)


def machine_gun():
    """Dravik MG-6, from an invented works: a belt-fed squad gun with a drilled heat shield,
    a gas tube, an arched carrying handle, a box of belt under the feed tray and a folded bipod."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    long_grip()
    half = 0.0230
    section("Receiver", [(-half, 0.0030), (half, 0.0030), (half, 0.0560), (0.0170, 0.0670), (-0.0170, 0.0670), (-half, 0.0560)],
            -0.0800, 0.2200, "slide", bevel=0.0020)
    prism("FeedCover", [(-0.0350, 0.0660), (0.1350, 0.0660), (0.1300, 0.0810), (0.1050, 0.0890), (-0.0150, 0.0890),
                        (-0.0350, 0.0780)], 0.0200, "frame", bevel=0.0030)
    for i in range(3):
        box("CoverRib%d" % i, (0, 0.0150 + i * 0.0350, 0.0895), (0.0140, 0.0050, 0.0016), "steel", bevel=0.0005)
    cylinder("Hinge", (-0.0240, 0.1330, 0.0730), (0.0240, 0.1330, 0.0730), 0.0050, "steel", sides=10)
    box("CoverCatch", (0, -0.0380, 0.0760), (0.0090, 0.0040, 0.0100), "steel", bevel=0.0010)
    cylinder("Handle", (0.0220, 0.0900, 0.0280), (0.0420, 0.0900, 0.0280), 0.0055, "steel", sides=10)
    box("Track", (0.0232, 0.0550, 0.0280), (0.0008, 0.0580, 0.0030), "bore", bevel=0)

    shield = cylinder("Shroud", (0, 0.2200, 0.0360), (0, 0.4300, 0.0360), 0.0230, "frame", sides=24)
    holes = [cylinder("inside", (0, 0.2250, 0.0360), (0, 0.4250, 0.0360), 0.0195, "bore", sides=24)]
    for i in range(6):
        y = 0.2450 + i * 0.0320
        holes.append(cylinder("hx%d" % i, (-0.0300, y, 0.0360), (0.0300, y, 0.0360), 0.0075, "bore", sides=12))
        holes.append(cylinder("hz%d" % i, (0, y + 0.0160, 0.0060), (0, y + 0.0160, 0.0660), 0.0070, "bore", sides=12))
    cut(shield, holes)
    cylinder("Barrel", (0, 0.2150, 0.0360), (0, 0.5400, 0.0360), 0.0110, "steel", sides=16)
    cylinder("GasTube", (0, 0.2200, 0.0060), (0, 0.4550, 0.0060), 0.0072, "steel", sides=12)
    box("GasBlock", (0, 0.4550, 0.0200), (0.0100, 0.0100, 0.0240), "frame", bevel=0.0016)
    flash = cylinder("Brake", (0, 0.5300, 0.0360), (0, 0.5750, 0.0360), 0.0170, "steel", sides=18)
    cut(flash, [box("f%d" % i, (0, 0.5660, 0.0360), (0.0260 if i else 0.0030, 0.0170, 0.0030 if i else 0.0260), "bore", bevel=0)
                for i in range(2)])
    cylinder("Bore", (0, 0.5740, 0.0360), (0, 0.5760, 0.0360), 0.0062, "bore", sides=12)
    prism("SightFront", [(0.4420, 0.0550), (0.4660, 0.0550), (0.4580, 0.0900), (0.4520, 0.0900)], 0.0022, "frame", bevel=0.0006)
    cylinder("FrontCollar", (0, 0.4400, 0.0360), (0, 0.4680, 0.0360), 0.0200, "frame", sides=18)
    prism("SightRear", [(-0.0700, 0.0660), (-0.0480, 0.0660), (-0.0520, 0.1000), (-0.0660, 0.1000)], 0.0090, "frame", bevel=0.0010)

    for i, (y, up) in enumerate(((0.1620, 0.0890), (0.2250, 0.0660))):
        cylinder("CarryLeg%d" % i, (0, y, up - 0.0200), (0, y - 0.0100 if i else y + 0.0060, 0.1180), 0.0045, "steel", sides=10)
    prism("Carry", [(0.1600, 0.1140), (0.1700, 0.1270), (0.2100, 0.1270), (0.2200, 0.1140), (0.2100, 0.1150), (0.2050, 0.1180),
                    (0.1750, 0.1180), (0.1700, 0.1140)], 0.0085, "wood", bevel=0.0024)

    # The belt box, ribbed and stencilled, hung under the left of the tray.
    box("Box", (-0.0120, 0.1150, -0.0580), (0.0400, 0.0520, 0.0530), "olive", bevel=0.0060)
    box("BoxLid", (-0.0120, 0.1150, -0.0040), (0.0420, 0.0545, 0.0045), "olive", bevel=0.0016)
    box("BoxClip", (-0.0535, 0.1150, -0.0170), (0.0022, 0.0130, 0.0110), "steel", bevel=0.0008)
    for i in range(2):
        box("BoxRib%d" % i, (-0.0525, 0.0780 + i * 0.0740, -0.0600), (0.0012, 0.0045, 0.0440), "olive", bevel=0.0006)
    lettering("MarkBoxCal", "7.62x54R", -1, 0.0524, 0.1150, -0.0520, 0.0150)
    lettering("MarkBoxCount", "100", -1, 0.0524, 0.1150, -0.0760, 0.0200)
    # Belt climbing from the box into the feed tray.
    for i, (x, up) in enumerate(((-0.0500, 0.0060), (-0.0490, 0.0200), (-0.0450, 0.0335), (-0.0390, 0.0455), (-0.0310, 0.0550), (-0.0245, 0.0620))):
        cylinder("Round%d" % i, (x, 0.0650, up), (x, 0.1050, up), 0.0056, "brass", sides=10)
        cylinder("Tip%d" % i, (x, 0.1050, up), (x, 0.1220, up), 0.0036, "worn", sides=8)
        box("Link%d" % i, (x, 0.0840, up), (0.0064, 0.0060, 0.0064), "bore", bevel=0.0012)

    for side in (-1, 1):
        cylinder("Leg%d" % side, (side * 0.0140, 0.4450, -0.0010), (side * 0.0280, 0.2550, -0.0120), 0.0052, "frame", sides=10)
        box("Foot%d" % side, (side * 0.0288, 0.2460, -0.0124), (0.0070, 0.0110, 0.0045), "frame", bevel=0.0014)
    box("Foregrip", (0, 0.2150, -0.0140), (0.0170, 0.0420, 0.0165), "wood", bevel=0.0070)

    stock = prism("Stock", [(-0.0800, 0.0600), (-0.1850, 0.0600), (-0.1900, -0.0520), (-0.1620, -0.0560), (-0.1150, 0.0020),
                            (-0.0800, 0.0120)], 0.0170, "wood", bevel=0.0060)
    cut(stock, [prism("hole", [(-0.1150, 0.0400), (-0.1620, 0.0400), (-0.1640, -0.0200), (-0.1180, 0.0200)], 0.0300, "wood", bevel=0)])
    box("StockPad", (0, -0.1930, 0.0030), (0.0190, 0.0055, 0.0630), "bore", bevel=0.0024)
    cylinder("SlingLoop", (-0.0180, -0.1700, -0.0300), (-0.0215, -0.1700, -0.0300), 0.0070, "steel", sides=12)

    lettering("MarkModel", "DRAVIK  MG-6", -1, half + 0.0003, -0.0100, 0.0400, 0.0180)
    lettering("MarkCal", "7.62x54R", -1, half + 0.0003, 0.1750, 0.0250, 0.0110)
    lettering("MarkMaker", "DRAVIK ZAVOD", 1, half + 0.0003, 0.1550, 0.0450, 0.0130)
    lettering("MarkSerial", "DZ 58-2041", 1, half + 0.0003, 0.1550, 0.0150, 0.0110)
    export("mg_field.glb")


def marksman_rifle():
    """Halde LR-1, from an invented works: a bolt action in a chassis with a thumbhole stock,
    a fluted barrel, a ported brake and a scope with its turrets and clamps."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    long_grip()
    half = 0.0170
    receiver = section("Receiver", [(-half, 0.0040), (half, 0.0040), (half, 0.0420), (0.0110, 0.0540), (-0.0110, 0.0540), (-half, 0.0420)],
                       -0.0700, 0.1700, "slide", bevel=0.0018)
    cut(receiver, [box("port", (0.0160, 0.0550, 0.0400), (0.0070, 0.0320, 0.0090), "slide", bevel=0)])
    rail = box("Rail", (0, 0.0550, 0.0570), (0.0085, 0.1100, 0.0035), "frame", bevel=0.0006)
    cut(rail, [box("s%d" % i, (0, -0.0450 + i * 0.0140, 0.0610), (0.0200, 0.0030, 0.0022), "bore", bevel=0) for i in range(15)])
    fore = prism("Fore", [(0.1400, 0.0360), (0.3350, 0.0360), (0.3300, 0.0140), (0.3000, 0.0000), (0.1400, -0.0020)], 0.0180, "olive", bevel=0.0060)
    cut(fore, [box("m%d" % i, (0, 0.1850 + i * 0.0400, 0.0160), (0.0300, 0.0130, 0.0045), "bore", bevel=0) for i in range(4)])

    barrel = cylinder("Barrel", (0, 0.1650, 0.0360), (0, 0.6100, 0.0360), 0.0108, "steel", sides=24)
    cut(barrel, [cylinder("flute%d" % i, (0.0125 * math.cos(i * math.pi / 3 + 0.4), 0.3500, 0.0360 + 0.0125 * math.sin(i * math.pi / 3 + 0.4)),
                          (0.0125 * math.cos(i * math.pi / 3 + 0.4), 0.5700, 0.0360 + 0.0125 * math.sin(i * math.pi / 3 + 0.4)),
                          0.0032, "frame", sides=8) for i in range(6)])
    brake = cylinder("Brake", (0, 0.6000, 0.0360), (0, 0.6500, 0.0360), 0.0155, "frame", sides=18)
    cut(brake, [box("p%d" % i, (0, 0.6130 + i * 0.0130, 0.0360), (0.0260, 0.0032, 0.0062), "bore", bevel=0) for i in range(3)])
    cylinder("Bore", (0, 0.6490, 0.0360), (0, 0.6510, 0.0360), 0.0052, "bore", sides=12)

    # Scope: bells at both ends, a saddle with two turrets, two clamped rings.
    cylinder("ScopeTube", (0, -0.0350, 0.0990), (0, 0.1500, 0.0990), 0.0155, "can", sides=20)
    cone("ObjectiveBell", 0.1450, 0.1850, 0.0155, 0.0285, 0.0990, "can")
    cylinder("Objective", (0, 0.1850, 0.0990), (0, 0.2250, 0.0990), 0.0285, "can", sides=20)
    cylinder("Lens", (0, 0.2245, 0.0990), (0, 0.2262, 0.0990), 0.0240, "glass", sides=20)
    cone("EyeBell", -0.0600, -0.0300, 0.0225, 0.0155, 0.0990, "can")
    cylinder("Eyepiece", (0, -0.0900, 0.0990), (0, -0.0600, 0.0990), 0.0225, "can", sides=20)
    cylinder("EyeGlass", (0, -0.0914, 0.0990), (0, -0.0898, 0.0990), 0.0180, "glass", sides=18)
    box("Saddle", (0, 0.0600, 0.0990), (0.0180, 0.0200, 0.0180), "can", bevel=0.0060)
    cylinder("Turret", (0, 0.0600, 0.1140), (0, 0.0600, 0.1330), 0.0100, "frame", sides=12)
    cylinder("TurretSide", (-0.0150, 0.0600, 0.0990), (-0.0340, 0.0600, 0.0990), 0.0100, "frame", sides=12)
    for i, y in enumerate((0.0120, 0.1150)):
        cylinder("RingBand%d" % i, (0, y - 0.0070, 0.0990), (0, y + 0.0070, 0.0990), 0.0182, "frame", sides=20)
        box("RingFoot%d" % i, (0, y, 0.0715), (0.0095, 0.0070, 0.0115), "frame", bevel=0.0012)

    cylinder("Bolt", (0.0150, -0.0150, 0.0380), (0.0430, -0.0220, 0.0260), 0.0048, "steel", sides=10)
    cylinder("BoltKnob", (0.0420, -0.0217, 0.0265), (0.0550, -0.0250, 0.0210), 0.0095, "frame", sides=12)
    cylinder("BoltShroud", (0, -0.0900, 0.0340), (0, -0.0700, 0.0340), 0.0120, "steel", sides=14)
    prism("Magazine", [(0.0600, 0.0040), (0.1200, 0.0040), (0.1260, -0.0520), (0.0640, -0.0500)], 0.0125, "frame", bevel=0.0024)
    prism("MagPlate", [(0.0625, -0.0495), (0.1280, -0.0516), (0.1286, -0.0580), (0.0630, -0.0564)], 0.0140, "steel", bevel=0.0012)
    for side in (-1, 1):
        cylinder("Leg%d" % side, (side * 0.0110, 0.3200, -0.0080), (side * 0.0150, 0.1700, -0.0160), 0.0046, "frame", sides=10)
        box("Foot%d" % side, (side * 0.0152, 0.1640, -0.0164), (0.0060, 0.0090, 0.0042), "bore", bevel=0.0014)
    box("BipodMount", (0, 0.3180, -0.0020), (0.0150, 0.0110, 0.0070), "frame", bevel=0.0012)

    stock = prism("Stock", [(-0.0700, 0.0440), (-0.2150, 0.0440), (-0.2150, -0.0600), (-0.1880, -0.0640), (-0.1150, -0.0180),
                            (-0.0700, 0.0040)], 0.0160, "olive", bevel=0.0065)
    cut(stock, [prism("hole", [(-0.0950, 0.0240), (-0.1820, 0.0240), (-0.1880, -0.0300), (-0.1400, -0.0080)], 0.0300, "olive", bevel=0)])
    prism("Cheek", [(-0.1050, 0.0490), (-0.1850, 0.0490), (-0.1800, 0.0640), (-0.1150, 0.0640)], 0.0150, "tape", bevel=0.0055)
    for i, y in enumerate((-0.1200, -0.1700)):
        cylinder("CheekPost%d" % i, (0, y, 0.0420), (0, y, 0.0500), 0.0050, "steel", sides=10)
    box("Pad", (0, -0.2215, -0.0080), (0.0180, 0.0065, 0.0560), "bore", bevel=0.0040)

    lettering("MarkModel", "HALDE  LR-1", -1, half + 0.0003, 0.0300, 0.0260, 0.0170)
    lettering("MarkCal", "8.6x70", -1, half + 0.0003, 0.1140, 0.0220, 0.0120)
    lettering("MarkMaker", "HALDE WERKE", 1, half + 0.0003, 0.0830, 0.0240, 0.0120)
    lettering("MarkSerial", "HW 00317", 1, half + 0.0003, 0.0100, 0.0160, 0.0100)
    export("rifle_marksman.glb")


def rocket_launcher():
    """Brask RL-70, from an invented works: a tube with a flared breech, wooden heat guards,
    an optic on the left, two grips and the round's ogive showing at the muzzle."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    long_grip()
    axis, radius = 0.0650, 0.0420
    cylinder("Tube", (0, -0.3200, axis), (0, 0.3600, axis), radius, "olive", sides=28)
    for i, y in enumerate((-0.3200, -0.1150, 0.2050, 0.3400)):
        cylinder("Band%d" % i, (0, y, axis), (0, y + 0.0200, axis), 0.0462, "frame", sides=28)
    for i, (start, end) in enumerate(((-0.2850, -0.1500), (0.2300, 0.3300))):
        cylinder("Guard%s" % ("Rear" if i == 0 else "Front"), (0, start, axis), (0, end, axis), 0.0468, "wood", sides=16)
        for k in range(2):
            y = start + (end - start) * (0.18 + 0.64 * k)
            cylinder("Strap%d%d" % (i, k), (0, y, axis), (0, y + 0.0100, axis), 0.0482, "steel", sides=16)
    cone("Venturi", -0.4000, -0.3200, 0.0640, radius, axis, "frame", sides=28)
    cylinder("Lip", (0, -0.4080, axis), (0, -0.4000, axis), 0.0660, "steel", sides=28)
    cylinder("Throat", (0, -0.4090, axis), (0, -0.4075, axis), 0.0560, "bore", sides=28)
    cylinder("Neck", (0, 0.3600, axis), (0, 0.4050, axis), 0.0360, "worn", sides=20)
    cone("Warhead", 0.4050, 0.4400, 0.0360, 0.0600, axis, "olive", sides=24)
    cylinder("WarheadBody", (0, 0.4400, axis), (0, 0.4750, axis), 0.0600, "olive", sides=24)
    cylinder("WarheadBand", (0, 0.4580, axis), (0, 0.4660, axis), 0.0610, "brass", sides=24)
    cone("Ogive", 0.4750, 0.5050, 0.0600, 0.0420, axis, "olive", sides=24)
    cone("Nose", 0.5050, 0.5350, 0.0420, 0.0150, axis, "olive", sides=24)
    cylinder("Fuse", (0, 0.5350, axis), (0, 0.5550, axis), 0.0100, "steel", sides=12)

    prism("Mount", [(-0.0300, 0.0230), (0.0800, 0.0230), (0.0650, 0.0060), (-0.0200, 0.0060)], 0.0120, "frame", bevel=0.0016)
    prism("Foregrip", [(0.1860, 0.0260), (0.1830, -0.0200), (0.1820, -0.0620), (0.1450, -0.0650), (0.1500, -0.0200), (0.1530, 0.0260)],
          0.0135, "wood", bevel=0.0055)
    box("OpticArm", (-0.0450, 0.0600, 0.0850), (0.0090, 0.0100, 0.0050), "steel", bevel=0.0010)
    box("Sight", (-0.0600, 0.0600, 0.1080), (0.0125, 0.0320, 0.0200), "frame", bevel=0.0040)
    cylinder("SightHood", (-0.0600, 0.0900, 0.1100), (-0.0600, 0.1180, 0.1100), 0.0150, "can", sides=16)
    cylinder("SightGlass", (-0.0600, 0.1178, 0.1100), (-0.0600, 0.1190, 0.1100), 0.0115, "glass", sides=14)
    cylinder("SightCup", (-0.0600, 0.0060, 0.1100), (-0.0600, 0.0290, 0.1100), 0.0130, "bore", sides=14)
    for name, y in (("IronFront", 0.3200), ("IronRear", 0.0200)):
        prism(name, [(y - 0.0100, 0.1080), (y + 0.0100, 0.1080), (y + 0.0040, 0.1360), (y - 0.0040, 0.1360)], 0.0022, "frame", bevel=0.0006)
    for i, y in enumerate((-0.2400, 0.2800)):
        cylinder("SlingLoop%d" % i, (-0.0440, y, 0.0360), (-0.0520, y, 0.0360), 0.0080, "steel", sides=12)

    lettering("MarkModel", "BRASK  RL-70", -1, radius + 0.0004, -0.0200, axis, 0.0230)
    lettering("MarkCal", "85 mm  HEAT", -1, radius + 0.0004, 0.1350, axis, 0.0120)
    lettering("MarkBlast", "DANGER  BACKBLAST", 1, radius + 0.0004, -0.0120, axis, 0.0150)
    lettering("MarkSerial", "BK 2290", 1, radius + 0.0004, 0.1400, axis, 0.0120)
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
    kyonshang_p25()
    harlan_j22()
    rossetti_68()
    service_pistol("pistol.glb", suppressed=False)
    service_pistol("pistol_suppressed.glb", suppressed=True)
    compact_smg()
    machine_gun()
    marksman_rifle()
    rocket_launcher()
    suppressor()
    extension("ext_service.glb", RAKE, 0.0120, -0.1063, 0.0132, 0.0300, 0.0220, "steel")
    extension("ext_kyonshang.glb", math.radians(14), 0.0120, -0.0830, 0.0116, 0.0250, 0.0200, "worn")
    extension("ext_harlan.glb", math.radians(14), 0.0120, -0.0869, 0.0116, 0.0250, 0.0200, "steel")
    extension("ext_smg.glb", RAKE, 0.0120, -0.2175, 0.0135, 0.0270, 0.0420, "steel")


build()
