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


def service_pistol(name, suppressed):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lift = 0.0040 if suppressed else 0.0  # tall sights clear the suppressor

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
    box("SightRearL", (-0.0050, -0.0360, 0.0495 + lift), (0.0032, 0.0050, 0.0042 + lift), "slide", bevel=0.0006)
    box("SightRearR", (0.0050, -0.0360, 0.0495 + lift), (0.0032, 0.0050, 0.0042 + lift), "slide", bevel=0.0006)
    box("SightFront", (0, 0.1420, 0.0485 + lift), (0.0017, 0.0042, 0.0042 + lift), "slide", bevel=0.0005)
    for dot, centre in (("DotL", (-0.0050, -0.0412, 0.0500 + 2 * lift)), ("DotR", (0.0050, -0.0412, 0.0500 + 2 * lift)),
                        ("DotF", (0, 0.1462, 0.0495 + 2 * lift))):
        box(dot, centre, (0.0016, 0.0006, 0.0016), "dot", bevel=0)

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

    # Controls and the small parts a real duty pistol shows: slide stop, magazine
    # release, takedown lever, the striker plate on the rear face and a lanyard loop.
    box("SlideStop", (-0.0114, 0.0150, 0.0140), (0.0022, 0.0105, 0.0036), "steel", bevel=0.0007)
    box("MagRelease", (-0.0108, -0.0010, -0.0046), (0.0030, 0.0046, 0.0050), "steel", bevel=0.0010)
    box("Takedown", (-0.0108, 0.0430, 0.0058), (0.0020, 0.0085, 0.0030), "steel", bevel=0.0006)
    box("StrikerPlate", (0, -0.0480, 0.0300), (0.0062, 0.0016, 0.0095), "steel", bevel=0.0006)
    box("Extractor", (0.0104, 0.0520, 0.0378), (0.0010, 0.0085, 0.0016), "steel", bevel=0.0004)
    box("Lanyard", (0, -0.0140, -0.1180), (0.0022, 0.0080, 0.0040), "steel", bevel=0.0008,
        tilt=-RAKE, pivot=(0, 0.0, 0.0120))
    for i in range(3):
        box("FrontSerration%d" % i, (0, 0.1100 + i * 0.0050, 0.0300), (0.0111, 0.0011, 0.0120), "bore", bevel=0)

    if suppressed:
        # Threaded adapter and a long matte can over the barrel.
        cylinder("Adapter", (0, 0.1520, 0.0235), (0, 0.1700, 0.0235), 0.0070, "steel")
        cylinder("Suppressor", (0, 0.1650, 0.0235), (0, 0.2950, 0.0235), 0.0140, "can", sides=20)
        for i in range(4):
            cylinder("Band%d" % i, (0, 0.1900 + i * 0.0270, 0.0235), (0, 0.1930 + i * 0.0270, 0.0235), 0.0147, "bore", sides=20)
    export(name)


def export(name):
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / name
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_animations=False, export_texcoords=False)
    triangles = sum(len(p.vertices) - 2 for o in bpy.data.objects for p in o.data.polygons)
    print("%s objects=%d triangles=%d bytes=%d" % (name, len(bpy.data.objects), triangles, path.stat().st_size))


def kyonshang_2000():
    """The starting sidearm. Short, fat, scuffed: cheap steel with a taped grip and no refinements."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    slide = box("Slide", (0, 0.036, 0.0290), (0.0100, 0.0770, 0.0160), "worn", bevel=0.0032)
    grooves = [box("g%d" % i, (0, -0.0300 + i * 0.0060, 0.0290), (0.0125, 0.0015, 0.0130), "worn", bevel=0)
               for i in range(3)]
    cut(slide, grooves)
    cylinder("Barrel", (0, 0.1060, 0.0225), (0, 0.1170, 0.0225), 0.0050, "steel", sides=10)
    cylinder("Bore", (0, 0.1165, 0.0225), (0, 0.1185, 0.0225), 0.0032, "bore", sides=8)
    # Plain fixed sights, no dots.
    box("SightRear", (0, -0.0330, 0.0470), (0.0060, 0.0040, 0.0040), "worn", bevel=0.0006)
    box("SightFront", (0, 0.1050, 0.0460), (0.0018, 0.0040, 0.0040), "worn", bevel=0.0005)
    box("Frame", (0, 0.0220, 0.0060), (0.0105, 0.0620, 0.0100), "scuffed", bevel=0.0024)
    box("GuardFront", (0, 0.0500, -0.0095), (0.0046, 0.0055, 0.0185), "scuffed", bevel=0.0018)
    box("GuardBottom", (0, 0.0190, -0.0250), (0.0046, 0.0360, 0.0055), "scuffed", bevel=0.0018)
    box("Trigger", (0, 0.0250, -0.0060), (0.0030, 0.0050, 0.0135), "worn", bevel=0.0008, tilt=math.radians(-10))
    box("Grip", (0, 0.0, -0.0520), (0.0130, 0.0300, 0.0620), "scuffed", bevel=0.0028,
        tilt=-math.radians(9), pivot=(0, 0.0, 0.0120))
    # Electrical tape wound round the grip, a little crooked.
    for i in range(6):
        top = -0.016 - i * 0.0100
        centre = Vector((0.0, 0.0, top)) - Vector((0.0, 0.0, 0.0120))
        centre = Vector((0.0, 0.0, 0.0120)) + Matrix.Rotation(-math.radians(9), 3, "X") @ centre
        box("Tape%d" % i, (0, centre.y, centre.z), (0.0136, 0.0314, 0.0036), "tape", bevel=0.0006,
            tilt=-math.radians(9) + (0.04 if i % 2 else -0.03), pivot=tuple(centre))
    export("pistol_kyonshang.glb")


def compact_smg():
    """A compact SMG: boxy receiver, ventilated shroud, vertical foregrip, short collapsed stock.
    Origin stays at the middle of the pistol grip so it sits in the hand like the handguns."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Receiver with an ejection port on the right and a groove along the top.
    receiver = box("Receiver", (0, 0.0650, 0.0270), (0.0165, 0.1180, 0.0255), "slide", bevel=0.0024)
    port = [box("port", (0.0150, 0.0300, 0.0330), (0.0050, 0.0260, 0.0070), "slide", bevel=0)]
    top = [box("channel", (0, 0.0650, 0.0535), (0.0050, 0.1050, 0.0030), "slide", bevel=0)]
    cut(receiver, port + top)
    box("Lower", (0, 0.0550, 0.0000), (0.0150, 0.1000, 0.0125), "frame", bevel=0.0018)
    box("Cap", (0, -0.0600, 0.0270), (0.0150, 0.0100, 0.0230), "frame", bevel=0.0016)
    # Shroud over the barrel, with vent slots, and a short muzzle brake.
    shroud = cylinder("Shroud", (0, 0.1700, 0.0280), (0, 0.2950, 0.0280), 0.0155, "frame", sides=18)
    vents = [box("v%d" % i, (0, 0.1900 + i * 0.0220, 0.0390), (0.0060, 0.0050, 0.0200), "bore", bevel=0)
             for i in range(5)]
    cut(shroud, vents)
    cylinder("Brake", (0, 0.2900, 0.0280), (0, 0.3150, 0.0280), 0.0105, "steel", sides=14)
    cylinder("Bore", (0, 0.3140, 0.0280), (0, 0.3170, 0.0280), 0.0050, "bore", sides=10)
    # Iron sights on the receiver and the shroud.
    box("SightFront", (0, 0.2800, 0.0480), (0.0018, 0.0060, 0.0100), "slide", bevel=0.0006)
    box("SightGuardL", (-0.0070, 0.2800, 0.0450), (0.0012, 0.0070, 0.0090), "slide", bevel=0.0004)
    box("SightGuardR", (0.0070, 0.2800, 0.0450), (0.0012, 0.0070, 0.0090), "slide", bevel=0.0004)
    box("SightRearL", (-0.0070, -0.0300, 0.0620), (0.0030, 0.0070, 0.0100), "slide", bevel=0.0006)
    box("SightRearR", (0.0070, -0.0300, 0.0620), (0.0030, 0.0070, 0.0100), "slide", bevel=0.0006)
    box("Handle", (0, -0.0200, 0.0620), (0.0100, 0.0160, 0.0040), "steel", bevel=0.0010)
    # Collapsed stock, a plain strut and a pad.
    box("StockStrut", (0, -0.0900, 0.0300), (0.0050, 0.0200, 0.0090), "frame", bevel=0.0010)
    box("StockPad", (0, -0.1120, 0.0260), (0.0125, 0.0050, 0.0260), "frame", bevel=0.0016)
    # Trigger group and the pistol grip, raked like the handguns.
    box("GuardFront", (0, 0.0460, -0.0140), (0.0040, 0.0045, 0.0170), "frame", bevel=0.0010)
    box("GuardBottom", (0, 0.0120, -0.0290), (0.0040, 0.0360, 0.0045), "frame", bevel=0.0010)
    box("Trigger", (0, 0.0190, -0.0100), (0.0024, 0.0042, 0.0125), "steel", bevel=0.0006, tilt=math.radians(-10))
    grip = box("Grip", (0, 0.0, -0.0560), (0.0128, 0.0290, 0.0690), "frame", bevel=0.0020,
               tilt=-RAKE, pivot=(0, 0.0, 0.0120))
    cutters = []
    for i in range(8):
        u = -0.016 - i * 0.0100
        for side in (-1, 1):
            cutters.append(box("t%d%d" % (i, side), (side * 0.0126, 0.0, u), (0.0014, 0.0300, 0.0019), "frame",
                               bevel=0, tilt=-RAKE, pivot=(0, 0.0, 0.0120)))
    cut(grip, cutters)
    # A long straight magazine seated in the grip, raked with it.
    box("Magazine", (0, 0.0, -0.1500), (0.0120, 0.0240, 0.0600), "steel", bevel=0.0014,
        tilt=-RAKE, pivot=(0, 0.0, 0.0120))
    box("Baseplate", (0, 0.0, -0.2130), (0.0135, 0.0270, 0.0045), "frame", bevel=0.0010,
        tilt=-RAKE, pivot=(0, 0.0, 0.0120))
    # Vertical foregrip under the shroud: this is where the support hand goes.
    box("ForegripStem", (0, 0.1400, -0.0100), (0.0100, 0.0160, 0.0090), "frame", bevel=0.0012)
    box("Foregrip", (0, 0.1400, -0.0560), (0.0125, 0.0140, 0.0450), "frame", bevel=0.0024)
    for i in range(4):
        box("Rib%d" % i, (0, 0.1400, -0.0260 - i * 0.0200), (0.0132, 0.0150, 0.0035), "scuffed", bevel=0.0006)
    # Selector and safety on the left of the receiver, a sling loop at the back,
    # a swivel under the shroud, retaining screws and ribs down the magazine.
    box("Selector", (-0.0172, 0.0260, 0.0100), (0.0028, 0.0100, 0.0042), "steel", bevel=0.0008)
    box("SafetyPad", (-0.0175, 0.0260, 0.0100), (0.0012, 0.0040, 0.0060), "dot", bevel=0)
    box("SlingLoop", (0, -0.0780, 0.0420), (0.0040, 0.0050, 0.0110), "steel", bevel=0.0010)
    box("Swivel", (0, 0.2400, 0.0120), (0.0035, 0.0060, 0.0050), "steel", bevel=0.0008)
    for i, y in enumerate((-0.0400, 0.0300, 0.1050)):
        for side in (-1, 1):
            cylinder("Screw%d%d" % (i, side), (side * 0.0165, y, 0.0360), (side * 0.0178, y, 0.0360), 0.0028, "steel", sides=10)
    for i in range(5):
        box("MagRib%d" % i, (0, 0.0, -0.0950 - i * 0.0200), (0.0124, 0.0246, 0.0028), "frame", bevel=0.0006,
            tilt=-RAKE, pivot=(0, 0.0, 0.0120))
    box("BoltCover", (0, 0.0850, 0.0560), (0.0110, 0.0600, 0.0016), "steel", bevel=0.0006)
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
    extension("ext_service.glb", RAKE, 0.0120, -0.1320, 0.0132, 0.0300, 0.0220, "steel")
    extension("ext_kyonshang.glb", math.radians(9), 0.0120, -0.1140, 0.0130, 0.0300, 0.0200, "worn")
    extension("ext_smg.glb", RAKE, 0.0120, -0.2175, 0.0135, 0.0270, 0.0420, "steel")


build()
