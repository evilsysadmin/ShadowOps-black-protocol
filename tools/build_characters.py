"""Builds the original character models in assets/characters.

agent.glb holds the shared body and the agent's suit; wardrobe.glb holds only
what guards and civilians wear differently.

Run with Blender 4.x/5.x:  blender -b -P tools/build_characters.py
or with the bpy module:    python tools/build_characters.py

Every object is authored in the local space of the rig joint it hangs from
(see character_visual.gd), so the existing animation drives it unchanged.
Coordinates below are Godot's: Y up, -Z forward.
"""
import math
import random
from pathlib import Path

import bpy  # must precede bmesh and mathutils under the bpy module
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import human_body

OUT = Path(__file__).resolve().parents[1] / "assets" / "characters"

COLORS = {
    "skin": (0.58, 0.39, 0.29), "hair": (0.075, 0.060, 0.048),
    "jacket": (0.105, 0.135, 0.16), "trousers": (0.085, 0.105, 0.12),
    "shirt": (0.55, 0.57, 0.56), "tie": (0.20, 0.045, 0.055),
    "lapel": (0.135, 0.165, 0.200), "leather": (0.045, 0.050, 0.055),
    "sole": (0.025, 0.025, 0.028), "metal": (0.40, 0.43, 0.45),
    "vest": (0.085, 0.095, 0.080), "cap": (0.090, 0.115, 0.095),
    "scarf": (0.36, 0.12, 0.09),
    "armor": (0.10, 0.11, 0.09), "pouch": (0.12, 0.13, 0.10), "helmet": (0.11, 0.13, 0.09),
    "mask": (0.05, 0.052, 0.055), "glove": (0.055, 0.050, 0.045), "lens": (0.04, 0.07, 0.09),
    "brass": (0.55, 0.42, 0.16), "ghillie": (0.25, 0.23, 0.12), "olive": (0.19, 0.23, 0.11),
    "warhead": (0.30, 0.22, 0.10), "sclera": (0.55, 0.50, 0.47), "iris": (0.10, 0.07, 0.05),
}


def to_blender(p):
    return Vector((p[0], -p[2], p[1]))


def material(name):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        shader = mat.node_tree.nodes["Principled BSDF"]
        linear = [c ** 2.2 for c in COLORS[name]]
        shader.inputs["Base Color"].default_value = (*linear, 1.0)
        shader.inputs["Roughness"].default_value = 0.8
    return mat


def new_object(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def ellipsoid(center, radii):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
    scale = Vector((radii[0], radii[2], radii[1]))
    for v in bm.verts:
        v.co = Vector((v.co.x * scale.x, v.co.y * scale.y, v.co.z * scale.z)) + to_blender(center)
    return new_object("part", bm)


def loft(rings, sides=24, roundness=0.82, caps=True, gap=0.0):
    """Rings run top to bottom as (y, half_width, half_depth, z_offset)."""
    bm = bmesh.new()
    loops = []
    for y, rx, rz, z0 in rings:
        loop = []
        for i in range(sides):
            a = math.tau * i / sides
            c, s = math.cos(a), math.sin(a)
            x = math.copysign(abs(c) ** roundness, c) * rx
            z = math.copysign(abs(s) ** roundness, s) * rz + z0
            loop.append(bm.verts.new(to_blender((x, y, z))))
        loops.append(loop)
    for upper, lower in zip(loops, loops[1:]):
        for i in range(sides):
            j = (i + 1) % sides
            # An open front (a collar that does not close) skips the faces facing -Z.
            mid = math.tau * (i + 0.5) / sides
            if gap and abs(math.atan2(math.sin(mid + math.pi / 2), math.cos(mid + math.pi / 2))) < gap / 2:
                continue
            bm.faces.new((upper[i], lower[i], lower[j], upper[j]))
    if caps:
        bm.faces.new(loops[0])
        bm.faces.new(list(reversed(loops[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_object("part", bm)


def limb(points):
    """Tapered chain of (position, radius): balls joined by cone segments."""
    parts = [ellipsoid(p, (r, r, r)) for p, r in points]
    for (p0, r0), (p1, r1) in zip(points, points[1:]):
        a, b = to_blender(p0), to_blender(p1)
        axis = b - a
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=20, radius1=r0, radius2=r1, depth=axis.length)
        turn = Vector((0, 0, 1)).rotation_difference(axis.normalized())
        for v in bm.verts:
            v.co = turn @ v.co + (a + b) / 2
        parts.append(new_object("part", bm))
    return parts


def band(name, rings, mat, sides=36, roundness=1.0, gap=0.0):
    """A thin smooth-shaded tube (collar, cuff, hem); lofted but not remeshed,
    so its edges stay clean instead of scalloping at voxel size."""
    obj = loft(rings, sides, roundness, caps=False, gap=gap)
    obj.name = name
    select_only([obj])
    thick = obj.modifiers.new("thick", "SOLIDIFY")
    thick.thickness = 0.004
    thick.offset = 0.0
    bpy.ops.object.modifier_apply(modifier=thick.name)
    obj.data.materials.append(material(mat))
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def select_only(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def sculpt(parts, name, mat, voxel, smooth=4, triangles=1200, folds=None, comb=None):
    """Fuses overlapping primitives into one continuous smooth surface."""
    select_only(parts)
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    remesh = obj.modifiers.new("fuse", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = voxel
    bpy.ops.object.modifier_apply(modifier=remesh.name)
    soften = obj.modifiers.new("soften", "SMOOTH")
    soften.factor = 0.6
    soften.iterations = smooth
    bpy.ops.object.modifier_apply(modifier=soften.name)
    if comb is not None:
        strands(obj, **comb)
    if folds is not None:
        # Folds go in while the surface is still dense, so the decimation keeps them.
        wrinkle(obj, **folds)
    count = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if count > triangles:
        reduce = obj.modifiers.new("reduce", "DECIMATE")
        reduce.ratio = triangles / count
        bpy.ops.object.modifier_apply(modifier=reduce.name)
    obj.data.materials.clear()
    obj.data.materials.append(material(mat))
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def wrinkle(obj, rings, crease=None):
    """Pushes cloth folds into a sculpted limb so it reads as fabric, not as a tube.

    rings:  (height, width, depth) bands that bunch the cloth, broken up by a slanted
            pattern so they are not perfect hoops.  Positive depth rises, negative sinks.
    crease: (half_width, height) a pressed trouser crease down the front of the leg.
    Heights and widths are in Godot's local frame (Y up).
    """
    mesh = obj.data
    centre = sum(v.co.x for v in mesh.vertices) / len(mesh.vertices)
    for v in mesh.vertices:
        gx, gy = v.co.x, v.co.z
        n = v.normal
        slant = math.atan2(-n.y, n.x)
        push = 0.0
        for y0, width, depth in rings:
            band = math.exp(-((gy - y0) / width) ** 2)
            push += depth * band * (0.55 + 0.45 * math.sin(2.0 * slant + gy * 260.0))
        if crease is not None:
            half, height = crease
            front = max(0.0, n.y)  # Blender +Y is Godot -Z, the front of the leg
            push += height * math.exp(-((gx - centre) / half) ** 2) * front
        v.co += n * push
    mesh.update()


def strands(obj, crown, wavelength=0.0085, depth=0.0011):
    """Combs grooves into a hair mass, running from the crown out to the ends.

    crown is the Godot-space point the strands fan out from.
    """
    mesh = obj.data
    cx, cy, cz = crown
    for v in mesh.vertices:
        gx, gy, gz = v.co.x, v.co.z, -v.co.y
        dx, dy, dz = gx - cx, gy - cy, gz - cz
        flat = math.hypot(dx, dz)
        # Distance across the strands: arc length around the crown at this radius.
        across = math.atan2(dx, dz) * max(flat, 0.03)
        wobble = 0.0035 * math.sin(dy * 55.0 + across * 20.0)
        groove = math.sin((across + wobble) * math.tau / wavelength)
        v.co += v.normal * (depth * groove)
    mesh.update()


def decal(name, outline, mat, surface, lift, cuts=7):
    """A flat panel draped over the front of a sculpted surface."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(surface, depsgraph)
    bm = bmesh.new()
    face = bm.faces.new([bm.verts.new(Vector((x, 0.0, y))) for x, y in outline])
    bmesh.ops.triangulate(bm, faces=[face])
    bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=cuts, use_grid_fill=True)
    for v in bm.verts:
        hit = tree.ray_cast(Vector((v.co.x, 1.0, v.co.z)), Vector((0, -1, 0)))
        if hit[0] is None:
            hit = tree.find_nearest(Vector((v.co.x, 0.15, v.co.z)))
        v.co.y = hit[0].y + lift
    bm.normal_update()
    for f in bm.faces:
        if f.normal.y < 0:
            f.normal_flip()
        f.smooth = True
    obj = new_object(name, bm)
    obj.data.materials.append(material(mat))
    return obj


def back_decal(name, outline, mat, surface, lift, cuts=7):
    """Like decal(), but draped over the back of the surface."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(surface, depsgraph)
    bm = bmesh.new()
    face = bm.faces.new([bm.verts.new(Vector((x, 0.0, y))) for x, y in outline])
    bmesh.ops.triangulate(bm, faces=[face])
    bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=cuts, use_grid_fill=True)
    for v in bm.verts:
        hit = tree.ray_cast(Vector((v.co.x, -1.0, v.co.z)), Vector((0, 1, 0)))
        if hit[0] is None:
            hit = tree.find_nearest(Vector((v.co.x, -0.15, v.co.z)))
        v.co.y = hit[0].y - lift
    bm.normal_update()
    for f in bm.faces:
        if f.normal.y > 0:
            f.normal_flip()
        f.smooth = True
    obj = new_object(name, bm)
    obj.data.materials.append(material(mat))
    return obj


def torso():
    body = [loft([(0.645, 0.066, 0.068, 0), (0.610, 0.132, 0.096, 0.004), (0.562, 0.222, 0.128, 0.004), (0.512, 0.250, 0.140, 0.004),
                  (0.44, 0.240, 0.154, 0), (0.30, 0.192, 0.134, 0), (0.16, 0.174, 0.120, 0),
                  (0.06, 0.184, 0.129, 0.003), (-0.035, 0.196, 0.133, 0.007), (-0.062, 0.194, 0.129, 0.007)])]
    for side in (-1, 1):
        body += limb([((0.0, 0.628, 0.012), 0.050), ((side * 0.150, 0.566, 0.012), 0.047),
                      ((side * 0.232, 0.512, 0.010), 0.046)])
    jacket = sculpt(body, "Chest", "jacket", 0.007, 5, 3200)
    decal("Shirt", [(-0.056, 0.634), (0.056, 0.634), (0.004, 0.375), (-0.004, 0.375)], "shirt", jacket, 0.003)
    decal("Tie", [(-0.020, 0.620), (0.020, 0.620), (0.012, 0.592), (0.025, 0.425), (0.0, 0.392),
                  (-0.025, 0.425), (-0.012, 0.592)], "tie", jacket, 0.008)
    for side, tag in ((-1, "L"), (1, "R")):
        decal("Lapel" + tag, [(side * x, y) for x, y in
              [(0.052, 0.644), (0.094, 0.620), (0.108, 0.572), (0.078, 0.560), (0.102, 0.536),
               (0.010, 0.355), (0.003, 0.375), (0.040, 0.560)]], "lapel", jacket, 0.011)
        decal("Pocket" + tag, [(side * 0.070, 0.175), (side * 0.155, 0.175), (side * 0.155, 0.158),
                               (side * 0.070, 0.158)], "lapel", jacket, 0.006, 4)
    for index, y in enumerate((0.315, 0.245)):
        ring = [(0.016 + 0.011 * math.cos(math.tau * i / 10), y + 0.011 * math.sin(math.tau * i / 10))
                for i in range(10)]
        decal("Button%d" % index, ring, "leather", jacket, 0.010, 1)
    # The chase camera sees the back most: a centre seam, a vent and a collar.
    back_decal("Seam", [(-0.0025, 0.628), (0.0025, 0.628), (0.0025, -0.030), (-0.0025, -0.030)], "lapel", jacket, 0.004, 9)
    back_decal("Vent", [(-0.005, 0.150), (0.005, 0.150), (0.005, -0.030), (-0.005, -0.030)], "lapel", jacket, 0.006, 4)
    hips = [loft([(0.10, 0.170, 0.116, 0), (0.0, 0.174, 0.117, 0), (-0.045, 0.152, 0.104, 0),
                  (-0.066, 0.080, 0.072, 0)])]
    sculpt(hips, "Pelvis", "trousers", 0.007, 4, 900)
    sculpt(limb([((0, 0.59, 0.008), 0.063), ((0, 0.79, 0.014), 0.050)]), "Neck", "skin", 0.006, 3, 400)
    # Shirt collar band around the neck, and the jacket collar standing behind it.
    band("ShirtCollar", [(0.670, 0.060, 0.062, 0.010), (0.665, 0.068, 0.070, 0.008), (0.642, 0.074, 0.077, 0.006),
                         (0.628, 0.070, 0.074, 0.006)], "shirt", 48)
    band("JacketCollar", [(0.650, 0.076, 0.079, 0.018), (0.642, 0.083, 0.085, 0.016), (0.618, 0.098, 0.099, 0.012),
                          (0.598, 0.100, 0.100, 0.008)], "jacket", 48, gap=1.9)


def head():
    # One profile from crown to chin, so cheeks and jaw stay a single surface.
    skin = [loft([(0.146, 0.022, 0.028, 0.015), (0.134, 0.068, 0.076, 0.016), (0.105, 0.095, 0.100, 0.014),
                  (0.070, 0.104, 0.111, 0.012), (0.045, 0.103, 0.109, 0.009), (0.015, 0.100, 0.104, 0.009),
                  (-0.015, 0.097, 0.101, 0.006), (-0.048, 0.086, 0.094, 0.001), (-0.076, 0.066, 0.080, -0.013),
                  (-0.095, 0.044, 0.060, -0.030), (-0.107, 0.020, 0.030, -0.052)], 32, 0.9)]
    for side in (-1, 1):
        skin += limb([((side * 0.014, 0.047, -0.092), 0.009), ((side * 0.062, 0.043, -0.079), 0.008)])
    for side in (-1, 1):
        skin += limb([((side * 0.028, 0.0305, -0.090), 0.0040), ((side * 0.044, 0.0345, -0.094), 0.0044),
                      ((side * 0.061, 0.0295, -0.086), 0.0040)])
    skin += limb([((0, 0.030, -0.094), 0.008), ((0, -0.026, -0.111), 0.011)])
    skin += [ellipsoid((side * 0.009, -0.031, -0.101), (0.008, 0.008, 0.010)) for side in (-1, 1)]
    skin += limb([((-0.020, -0.059, -0.088), 0.008), ((0.020, -0.059, -0.088), 0.008)])
    face = sculpt(skin, "Head", "skin", 0.0036, 4, 4200)
    # Shallow sockets for the animated eyes.
    for vertex in face.data.vertices:
        x, y, z = vertex.co.x, vertex.co.z, -vertex.co.y
        if z < -0.05:
            for side in (-1, 1):
                reach = ((x - side * 0.044) / 0.022) ** 2 + ((y - 0.022) / 0.014) ** 2
                vertex.co.y -= 0.009 * math.exp(-reach)
    ears = [ellipsoid((side * 0.100, -0.004, 0.012), (0.011, 0.029, 0.020)) for side in (-1, 1)]
    sculpt(ears, "Ears", "skin", 0.003, 2, 500)
    # Short cut: crown, back and temples, leaving the face open.
    hair = [ellipsoid((0, 0.100, 0.020), (0.108, 0.060, 0.112)),
            ellipsoid((0, 0.045, 0.050), (0.107, 0.092, 0.078)),
            ellipsoid((0.022, 0.130, -0.034), (0.066, 0.030, 0.064)),
            # Volume on top, swept to one side with a parting.
            ellipsoid((-0.010, 0.142, 0.004), (0.082, 0.030, 0.088)),
            ellipsoid((0.045, 0.138, -0.060), (0.040, 0.020, 0.034)),
            # Tapered nape, seen by the chase camera.
            ellipsoid((0, 0.008, 0.058), (0.078, 0.056, 0.056)),
            ellipsoid((0, -0.030, 0.050), (0.060, 0.030, 0.040))]
    sculpt(hair, "Hair", "hair", 0.0042, 3, 3600, comb={"crown": (0.0, 0.13, 0.0)})


def arms_and_legs():
    for side, tag in ((-1, "L"), (1, "R")):
        upper = [ellipsoid((-side * 0.016, -0.022, 0), (0.060, 0.072, 0.064))]
        upper += limb([((side * 0.008, -0.050, 0), 0.056), ((side * 0.030, -0.16, 0), 0.052),
                       ((side * 0.035, -0.29, 0), 0.048)])
        sculpt(upper, "UpperArm" + tag, "jacket", 0.006, 4, 1100,
               folds={"rings": [(-0.075, 0.022, 0.0028), (-0.26, 0.026, 0.0022)]})
        sculpt(limb([((0, 0.005, 0), 0.047), ((0, -0.06, 0), 0.047), ((0, -0.235, 0), 0.036)]),
               "Forearm" + tag, "jacket", 0.005, 3, 1000,
               folds={"rings": [(-0.02, 0.018, 0.0024), (-0.058, 0.020, 0.0022), (-0.205, 0.024, 0.0036)]})
        band("Cuff" + tag, [(-0.236, 0.0362, 0.0378, 0), (-0.246, 0.0355, 0.0372, 0), (-0.257, 0.0335, 0.035, 0)], "shirt", 40)
        # Palm faces the body; four separate, slightly curled fingers and an
        # opposed thumb. The voxel is fine enough that the fingers do not fuse.
        hand = [loft([(-0.250, 0.019, 0.027, 0), (-0.285, 0.016, 0.039, 0), (-0.314, 0.012, 0.037, 0)])]
        for index, z in enumerate((-0.028, -0.0095, 0.0095, 0.028)):
            reach = (0.052, 0.064, 0.059, 0.044)[index]
            spread = z * 1.12
            hand += limb([((0, -0.308, z), 0.0086), ((-side * 0.008, -0.310 - reach * 0.56, spread), 0.0076),
                          ((-side * 0.028, -0.310 - reach * 0.84, spread), 0.0064)])
        hand += limb([((-side * 0.006, -0.266, -0.022), 0.015), ((-side * 0.015, -0.296, -0.046), 0.0105),
                      ((-side * 0.022, -0.328, -0.054), 0.0078)])
        sculpt(hand, "Hand" + tag, "skin", 0.0022, 1, 2200)
        sculpt(limb([((-side * 0.008, -0.008, 0), 0.074), ((0, -0.16, 0), 0.079), ((0, -0.42, 0), 0.060)]),
               "Thigh" + tag, "trousers", 0.007, 4, 1100,
               folds={"rings": [(-0.045, 0.028, 0.0030), (-0.38, 0.028, 0.0022)], "crease": (0.006, 0.0030)})
        sculpt(limb([((0, 0.008, 0), 0.061), ((0, -0.11, 0.012), 0.064), ((0, -0.27, 0.004), 0.050),
                     ((0, -0.355, 0), 0.049)]), "Shin" + tag, "trousers", 0.006, 4, 1100,
               folds={"rings": [(0.0, 0.022, 0.0022), (-0.035, 0.022, 0.0022), (-0.30, 0.026, 0.0038)],
                      "crease": (0.006, 0.0042)})
        # Trouser hem: a slightly flared turn-up that breaks over the shoe.
        band("Hem" + tag, [(-0.330, 0.0495, 0.0505, 0.002), (-0.350, 0.0520, 0.0530, 0.002), (-0.372, 0.0535, 0.0545, 0.001),
                           (-0.382, 0.0520, 0.0530, 0.001)], "trousers", 40)
        # Oxford last: round heel cup, instep rising to the ankle, slim tapered toe cap.
        upper_shoe = [ellipsoid((0, -0.046, 0.016), (0.056, 0.050, 0.056)),
                      ellipsoid((0, -0.060, -0.060), (0.056, 0.040, 0.095)),
                      ellipsoid((0, -0.044, -0.030), (0.046, 0.046, 0.066)),
                      ellipsoid((0, -0.066, -0.138), (0.052, 0.032, 0.062)),
                      ellipsoid((0, -0.068, -0.176), (0.040, 0.026, 0.034))]
        sculpt(upper_shoe, "Shoe" + tag, "leather", 0.004, 3, 800)
        sculpt([sole_slab()], "Sole" + tag, "sole", 0.004, 1, 500)


def sole_slab():
    """Foot outline seen from above, extruded into a thin sole."""
    outline = [(0.034, 0.066), (0.054, 0.030), (0.050, -0.040), (0.056, -0.100), (0.062, -0.125),
               (0.050, -0.178), (0.020, -0.206), (-0.020, -0.206), (-0.050, -0.178), (-0.062, -0.125),
               (-0.056, -0.100), (-0.050, -0.040), (-0.054, 0.030), (-0.034, 0.066)]
    bm = bmesh.new()
    face = bm.faces.new([bm.verts.new(to_blender((x, -0.088, z))) for x, z in outline])
    top = bmesh.ops.extrude_face_region(bm, geom=[face])["geom"]
    bmesh.ops.translate(bm, vec=(0, 0, 0.022), verts=[v for v in top if isinstance(v, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_object("part", bm)


def clerk_kit(jacket):
    hair = [ellipsoid((0, 0.100, 0.020), (0.112, 0.062, 0.116)),
            ellipsoid((0, 0.030, 0.052), (0.114, 0.108, 0.084)),
            ellipsoid((0, 0.030, 0.140), (0.052, 0.048, 0.046))]
    hair += limb([((side * 0.096, 0.080, -0.030), 0.022) for side in (-1,)] +
                 [((-0.104, 0.000, 0.020), 0.020)])
    hair += limb([((0.096, 0.080, -0.030), 0.022), ((0.104, 0.000, 0.020), 0.020)])
    sculpt(hair, "Bun", "hair", 0.0045, 3, 2000)
    decal("NameBadge", [(0.098, 0.430), (0.166, 0.430), (0.166, 0.405), (0.098, 0.405)],
          "metal", jacket, 0.014, 3)


def guest_kit(jacket):
    skirt = loft([(0.035, 0.194, 0.141, 0), (-0.04, 0.213, 0.153, 0), (-0.17, 0.222, 0.160, 0),
                  (-0.32, 0.238, 0.170, 0)])
    sculpt([skirt], "CoatSkirt", "jacket", 0.008, 3, 900)
    wrap = [loft([(0.690, 0.064, 0.068, 0.008), (0.645, 0.088, 0.092, 0.006), (0.605, 0.090, 0.094, 0.004)])]
    sculpt(wrap, "Scarf", "scarf", 0.004, 3, 700)
    decal("ScarfEnd", [(0.018, 0.608), (0.072, 0.608), (0.080, 0.340), (0.030, 0.340)],
          "scarf", jacket, 0.018, 6)


def handler_kit():
    frames = []
    for side in (-1, 1):
        ring = [((side * 0.043 + 0.022 * math.cos(math.tau * i / 14), 0.022 + 0.015 * math.sin(math.tau * i / 14),
                  -0.110), 0.0019) for i in range(15)]
        frames += limb(ring)
        frames += limb([((side * 0.065, 0.026, -0.108), 0.0019), ((side * 0.101, 0.026, -0.060), 0.0019),
                        ((side * 0.106, 0.016, 0.010), 0.0019)])
    frames += limb([((-0.022, 0.028, -0.111), 0.0019), ((0.022, 0.028, -0.111), 0.0019)])
    sculpt(frames, "Glasses", "metal", 0.0012, 1, 2600)


def rook_kit(jacket):
    jaw = [((-0.094, -0.012, -0.006), 0.010), ((-0.082, -0.050, -0.040), 0.013),
           ((-0.050, -0.082, -0.070), 0.015), ((0.0, -0.096, -0.078), 0.017)]
    beard = limb(jaw + [((-x, y, z), r) for (x, y, z), r in reversed(jaw[:-1])])
    beard += limb([((-0.026, -0.051, -0.096), 0.005), ((0.0, -0.045, -0.104), 0.006),
                   ((0.026, -0.051, -0.096), 0.005)])
    sculpt(beard, "Beard", "hair", 0.0032, 2, 1500)
    decal("Zip", [(-0.005, 0.372), (0.005, 0.372), (0.005, 0.070), (-0.005, 0.070)], "metal", jacket, 0.006)
    for side, tag in ((-1, "L"), (1, "R")):
        decal("Flap" + tag, [(side * x, y) for x, y in
              [(0.040, 0.646), (0.105, 0.622), (0.140, 0.520), (0.062, 0.545), (0.006, 0.370),
               (0.002, 0.400), (0.030, 0.560)]], "leather", jacket, 0.011)


# Flat decals lie on a surface they would otherwise shadow, so they never occlude.
DECALS = ("Shirt", "Tie", "Lapel", "Pocket", "Button", "Seam", "Vent", "Strap", "Collar", "Badge", "VestPlate",
          "VestBand", "Zip", "Flap", "NameBadge", "ScarfEnd", "CapBadge")


def is_decal(obj):
    return obj.name.startswith(DECALS) and not obj.name.startswith(("ShirtCollar", "JacketCollar"))


HEAD_PARTS = ("Sclera", "Iris", "TacHair", "TacCap", "TacBrim", "Balaclava", "Head", "Ears", "Hair", "Cap", "Brim", "CapBadge", "Crop", "Bun", "Glasses", "Beard",
              "Helmet", "ChinStrap", "Balaclava", "Goggle", "Visor", "GhillieHood")
UPPER_LEG, LOWER_LEG = 0.42, 0.365


def rig_offset(obj):
    """Where the piece's joint sits on the standing figure, in Godot axes (hips at the origin).

    Every piece is authored in the local space of the joint it hangs from, so
    two pieces only occlude each other once each is put back where its joint is.
    """
    name = obj.name
    if name.startswith(HEAD_PARTS):
        return Vector((0.0, 0.79, 0.0))
    side = {"L": -1.0, "R": 1.0}.get(name[-1:], 0.0)
    stem = name[:-1]
    if side and stem in ("TacArm", "Pauldron"):
        return Vector((side * human_body.SHOULDER[0], human_body.SHOULDER[1] - human_body.HIPS, 0.0))
    if side and stem in ("TacSleeve", "Glove", "GloveCuff"):
        return Vector((side * human_body.ELBOW[0], human_body.ELBOW[1] - human_body.HIPS, 0.0))
    if side and stem in ("Cargo", "CargoPocket", "CargoFlap", "JuggLeg", "DropHolster"):
        return Vector((side * human_body.HIP_X, 0.0, 0.0))
    if side and stem in ("Greave", "KneeCap", "KneeStrap", "JuggShin"):
        return Vector((side * human_body.HIP_X, -UPPER_LEG, 0.0))
    if side and (stem in ("JumpBoot", "JumpSole") or stem.startswith("Lace")):
        return Vector((side * human_body.HIP_X, -UPPER_LEG - LOWER_LEG, 0.0))
    if side and stem == "UpperArm":
        return Vector((side * 0.265, 0.49, 0.0))
    if side and stem in ("Forearm", "Cuff", "Hand"):
        return Vector((side * 0.300, 0.20, 0.0))
    if side and stem in ("Thigh",):
        return Vector((side * 0.125, 0.0, 0.0))
    if side and stem in ("Shin", "Hem", "KneePad"):
        return Vector((side * 0.125, -UPPER_LEG, 0.0))
    if side and stem in ("Shoe", "Sole", "Boot"):
        return Vector((side * 0.125, -UPPER_LEG - LOWER_LEG, 0.0))
    return Vector((0.0, 0.0, 0.0))


def bake_occlusion(objects, occluders=None, samples=48, reach=0.055, floor=0.55):
    """Writes ambient occlusion into each vertex as a grey vertex colour.

    The figure has no textures, so this is what gives folds, eye sockets, the
    underside of the chin and the armpits a little depth.  The game multiplies it
    into the cloth, skin and leather tints.
    """
    rng = random.Random(7)
    sources = [o for o in (occluders or objects) if not is_decal(o)]
    bm = bmesh.new()
    for o in sources:
        part = bmesh.new()
        part.from_mesh(o.data)
        bmesh.ops.translate(part, vec=to_blender(rig_offset(o)), verts=part.verts)
        part.to_mesh(scratch := bpy.data.meshes.new("scratch"))
        part.free()
        bm.from_mesh(scratch)
        bpy.data.meshes.remove(scratch)
    bm.faces.ensure_lookup_table()
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    directions = []
    for _ in range(samples):
        # Cosine-weighted hemisphere about +Z, rotated to each normal below.
        u, v = rng.random(), rng.random()
        r, a = math.sqrt(u), math.tau * v
        directions.append(Vector((r * math.cos(a), r * math.sin(a), math.sqrt(max(0.0, 1.0 - u)))))
    for o in objects:
        mesh = o.data
        layer = mesh.color_attributes.new("Occlusion", "FLOAT_COLOR", "POINT")
        shade = []
        for v in mesh.vertices:
            n = v.normal.normalized()
            turn = Vector((0, 0, 1)).rotation_difference(n)
            origin = v.co + to_blender(rig_offset(o)) + n * 0.0015
            hits = 0.0
            for d in directions:
                hit = tree.ray_cast(origin, turn @ d, reach)
                if hit[0] is not None:
                    hits += 1.0 - hit[3] / reach * 0.5
            shade.append(1.0 - hits / samples)
        # One ray per vertex is noisy; spreading it over the neighbours leaves soft pools of shade.
        near = [[] for _ in mesh.vertices]
        for e in mesh.edges:
            near[e.vertices[0]].append(e.vertices[1])
            near[e.vertices[1]].append(e.vertices[0])
        for _ in range(4):
            shade = [0.5 * shade[i] + 0.5 * (sum(shade[j] for j in near[i]) / len(near[i]) if near[i] else shade[i])
                     for i in range(len(shade))]
        for v in mesh.vertices:
            level = floor + (1.0 - floor) * min(1.0, shade[v.index] * 1.15)
            layer.data[v.index].color = (level, level, level, 1.0)


def export(name):
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / name
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_animations=False, export_texcoords=False, export_vertex_color="ACTIVE")
    triangles = sum(len(p.vertices) - 2 for o in bpy.data.objects for p in o.data.polygons)
    print("%s objects=%d triangles=%d bytes=%d" % (name, len(bpy.data.objects), triangles, path.stat().st_size))


# ---- the enemies' own body and kit ------------------------------------------------
#
# Guards used to wear the agent's suit with flat slabs stuck on it. These are cut
# for fighting men: a fuller, straight-waisted body, and gear that is shaped from
# that body so it wraps it instead of standing off it.

def shell(name, source, mat, planes, lift, thickness, drop=None):
    """A layer of kit peeled off a sculpted surface: cut to an outline by planes
    (point, normal: the side the normal points to is kept), lifted and given depth."""
    bm = bmesh.new()
    bm.from_mesh(source.data)
    for point, normal in planes:
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=to_blender(point),
                               plane_no=to_blender(normal).normalized(), clear_inner=True)
    if drop is not None:
        gone = []
        for f in bm.faces:
            c = f.calc_center_median()
            if drop(c.x, c.z, -c.y):
                gone.append(f)
        bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * lift
    obj = new_object(name, bm)
    select_only([obj])
    if thickness > 0:
        solid = obj.modifiers.new("solid", "SOLIDIFY")
        solid.thickness = thickness
        solid.offset = 1.0
        bpy.ops.object.modifier_apply(modifier=solid.name)
    finish(obj, mat)
    return obj


def finish(obj, mat, sharp=38.0):
    obj.data.materials.clear()
    obj.data.materials.append(material(mat))
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    obj.data.set_sharp_from_angle(angle=math.radians(sharp))


def box(name, center, size, mat, bevel=0.008, tilt=0.0, yaw=0.0):
    """A soft-cornered block in Godot coordinates (width, height, depth)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[2], v.co.z * size[1]))
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES", profile=0.6)
    turn = Matrix.Rotation(yaw, 3, "Z") @ Matrix.Rotation(tilt, 3, "X")
    for v in bm.verts:
        v.co = turn @ v.co + to_blender(center)
    bm.normal_update()
    obj = new_object(name, bm)
    finish(obj, mat)
    return obj


def rod(name, a, b, radius, mat, radius2=None, sides=12):
    a, b = to_blender(a), to_blender(b)
    axis = b - a
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=radius,
                          radius2=radius if radius2 is None else radius2, depth=axis.length)
    turn = Vector((0, 0, 1)).rotation_difference(axis.normalized())
    for v in bm.verts:
        v.co = turn @ v.co + (a + b) / 2
    obj = new_object(name, bm)
    finish(obj, mat)
    return obj


def merge(name, objects):
    select_only(objects)
    if len(objects) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    return obj


def surface_z(surface, x, y, front=True):
    """Depth (Godot z) of a surface at (x, y), seen from the front or the back."""
    tree = BVHTree.FromObject(surface, bpy.context.evaluated_depsgraph_get())
    start = 1.0 if front else -1.0
    hit = tree.ray_cast(Vector((x, start, y)), Vector((0, -start, 0)))
    if hit[0] is None:
        hit = tree.find_nearest(Vector((x, start * 0.15, y)))
    return -hit[0].y


def from_arrays(name, vertices, faces, mat):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([to_blender(v) for v in vertices], [], faces.tolist())
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    finish(obj, mat, 180.0)
    return obj


def eyeballs(variant, centres):
    """Eyes sit behind the mesh's own lids."""
    white, dark = [], []
    for centre in centres:
        x, y, z = centre[0], centre[1] - human_body.HEAD, centre[2]
        ball = ellipsoid((x, y, z + 0.001), (0.0128, 0.0118, 0.0118))
        finish(ball, "sclera", 180.0)
        white.append(ball)
        iris = ellipsoid((x * 0.96, y - 0.0004, z - 0.0100), (0.0056, 0.0056, 0.0026))
        finish(iris, "iris", 180.0)
        dark.append(iris)
    merge("Sclera%d" % variant, white)
    merge("Iris%d" % variant, dark)


def reach(surface, origin, direction):
    """The first point of a surface met from outside, in Godot coordinates."""
    tree = BVHTree.FromObject(surface, bpy.context.evaluated_depsgraph_get())
    start, way = to_blender(origin), to_blender(direction).normalized()
    hit = tree.ray_cast(start, way)
    if hit[0] is None:
        hit = tree.find_nearest(start + way * (start.length * 0.8))
    return (hit[0].x, hit[0].z, -hit[0].y)


def girth(surface, y, slack=0.012):
    """(centre x, centre z, half width, half depth) of a surface at one height."""
    points = [(v.co.x, -v.co.y) for v in surface.data.vertices if abs(v.co.z - y) <= slack]
    if not points:
        return (0.0, 0.0, 0.05, 0.05)
    xs, zs = [p[0] for p in points], [p[1] for p in points]
    return ((max(xs) + min(xs)) / 2, (max(zs) + min(zs)) / 2, (max(xs) - min(xs)) / 2, (max(zs) - min(zs)) / 2)


def hoop(name, surface, heights, mat, loose=0.004, segments=36, gap=0.0):
    rings = []
    for y in heights:
        cx, cz, rx, rz = girth(surface, y)
        rings.append((y, rx + loose, rz + loose, cz))
        centre = cx
    obj = band(name, rings, mat, segments, gap=gap)
    obj.location.x = centre
    select_only([obj])
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    return obj


def fatigues():
    """The body under the kit: MakeHuman's (CC0), dressed by human_body.py."""
    body = human_body.Body()
    shades = {}
    for name, (vertices, faces, mat, shade) in body.cut().items():
        from_arrays(name, vertices, faces, mat)
        shades[name] = shade
    for variant, centres in enumerate(body.eyes):
        eyeballs(variant, centres)
    # A ball inside each elbow and knee, so a sharp bend does not show the cut ends.
    for tag in "LR":
        for stem, mat in (("TacSleeve", "jacket"), ("Greave", "trousers")):
            limb_piece = bpy.data.objects[stem + tag]
            cx, cz, rx, rz = girth(limb_piece, 0.0, 0.016)
            ball = ellipsoid((cx, 0.0, cz), (rx * 0.93, min(rx, rz) * 0.93, rz * 0.93))
            finish(ball, mat, 180.0)
            shades[stem + tag] = list(shades[stem + tag]) + [(1.0, 1.0, 1.0)] * len(ball.data.vertices)
            merge(stem + tag, [limb_piece, ball])
    chest = bpy.data.objects["TacChest"]
    # A collar standing round the neck.
    neck = bpy.data.objects["Head0"]
    cx, cz, rx, rz = girth(neck, human_body.HIPS + 0.665 - human_body.HEAD)
    band("TacCollar", [(0.672, rx + 0.006, rz + 0.006, cz), (0.650, rx + 0.014, rz + 0.014, cz),
                       (0.622, rx + 0.040, rz + 0.030, cz)], "jacket", 40, gap=0.7)
    for side, tag in ((-1, "L"), (1, "R")):
        hoop("GloveCuff" + tag, bpy.data.objects["TacSleeve" + tag], (-0.208, -0.228, -0.246), "glove", 0.005, 28)
        thigh, shin = bpy.data.objects["Cargo" + tag], bpy.data.objects["Greave" + tag]
        at = reach(thigh, (side * 0.5, -0.215, 0.0), (-side, 0, 0))
        box("CargoPocket" + tag, (at[0] + side * 0.008, -0.215, at[2]), (0.030, 0.140, 0.100), "trousers", 0.012)
        box("CargoFlap" + tag, (at[0] + side * 0.014, -0.150, at[2]), (0.030, 0.030, 0.108), "trousers", 0.009)
        knee = reach(shin, (0.0, -0.014, -0.5), (0, 0, 1))
        sculpt([ellipsoid((knee[0], -0.014, knee[2] - 0.006), (0.050, 0.064, 0.024))], "KneeCap" + tag, "pouch", 0.004, 2, 260)
        hoop("KneeStrap" + tag, shin, (-0.038, -0.058), "leather", 0.004, 28)
        # Tall lace-up boot: shaft on the shin, foot and a thick sole.
        boot = [loft([(0.090, 0.058, 0.060, 0.004), (0.010, 0.056, 0.058, 0.004), (-0.050, 0.058, 0.064, 0.0)]),
                ellipsoid((0, -0.055, -0.060), (0.061, 0.042, 0.100)),
                ellipsoid((0, -0.064, -0.135), (0.057, 0.034, 0.062)),
                ellipsoid((0, -0.050, 0.014), (0.060, 0.048, 0.058))]
        sculpt(boot, "JumpBoot" + tag, "leather", 0.004, 2, 800)
        sole = sole_slab()
        sole.scale = (1.08, 1.0, 1.0)
        sculpt([sole], "JumpSole" + tag, "sole", 0.004, 1, 400)
        for index, y in enumerate((0.052, 0.022, -0.008)):
            box("Lace%d%s" % (index, tag), (0, y, -0.057), (0.052, 0.008, 0.010), "sole", 0.002)
    return chest, shades


def plate_carrier(chest):
    # Front and back plates take their curve from the chest, corners cut at the top.
    plates = []
    for front in (-1, 1):
        outline = [((0, 0.205, 0), (0, 1, 0)), ((0, 0.520, 0), (0, -1, 0)),
                   ((-0.158, 0, 0), (1, 0, 0)), ((0.158, 0, 0), (-1, 0, 0)),
                   ((0, 0, front * 0.045), (0, 0, front)),
                   ((0.158, 0.430, 0), (-1, -0.9, 0)), ((-0.158, 0.430, 0), (1, -0.9, 0))]
        plates.append(shell("CarrierPlate%d" % (front + 1), chest, "armor", outline, 0.010, 0.022))
    cummerbund = shell("CarrierBand", chest, "armor",
                       [((0, 0.170, 0), (0, 1, 0)), ((0, 0.305, 0), (0, -1, 0))], 0.008, 0.012)
    straps = []
    for side in (-1, 1):
        straps.append(shell("CarrierStrap", chest, "armor",
                            [((side * 0.070, 0, 0), (side, 0, 0)), ((side * 0.132, 0, 0), (-side, 0, 0)),
                             ((0, 0.485, 0), (0, 1, 0))], 0.012, 0.012))
    carrier = merge("Carrier", plates + [cummerbund] + straps)
    pouches = []
    for x in (-0.095, 0.0, 0.095):
        z = surface_z(carrier, x, 0.255)
        pouches.append(box("p", (x, 0.245, z - 0.020), (0.082, 0.128, 0.046), "pouch", 0.012))
        pouches.append(box("f", (x, 0.306, z - 0.026), (0.086, 0.030, 0.052), "pouch", 0.008))
        pouches.append(box("m", (x, 0.330, z - 0.018), (0.050, 0.030, 0.022), "leather", 0.004))
    z = surface_z(carrier, 0.0, 0.43)
    pouches.append(box("a", (0.0, 0.420, z - 0.014), (0.170, 0.085, 0.030), "pouch", 0.012))
    for side in (-1, 1):
        at = reach(chest, (side * 0.6, 0.245, -0.045), (-side, 0, 0))
        pouches.append(box("s", (at[0] + side * 0.016, 0.245, at[2]), (0.040, 0.105, 0.068), "pouch", 0.012))
    merge("MagPouches", pouches)
    # Radio high on the left shoulder strap with its antenna.
    z = surface_z(carrier, -0.115, 0.49)
    merge("TacRadio", [box("r", (-0.118, 0.480, z - 0.020), (0.052, 0.090, 0.036), "leather", 0.008),
                       rod("aerial", (-0.130, 0.520, z - 0.018), (-0.142, 0.640, z + 0.004), 0.005, "leather")])
    back = surface_z(carrier, 0.0, 0.36, front=False)
    merge("AssaultPack", [box("bag", (0, 0.350, back + 0.040), (0.232, 0.250, 0.088), "pouch", 0.030),
                          box("lid", (0, 0.455, back + 0.046), (0.214, 0.060, 0.092), "armor", 0.022),
                          box("low", (0, 0.265, back + 0.090), (0.170, 0.085, 0.030), "armor", 0.012),
                          rod("roll", (-0.125, 0.205, back + 0.040), (0.125, 0.205, back + 0.040), 0.038, "armor")])
    # A battle belt with pouches all round.
    hips = bpy.data.objects["TacPelvis"]
    belt = shell("BattleBelt", hips, "leather", [((0, 0.046, 0), (0, 1, 0)), ((0, 0.100, 0), (0, -1, 0))], 0.006, 0.010)
    kit = []
    for angle in (-0.92, 0.92, -1.80, -2.62, 2.62):
        out = (math.sin(angle), 0.0, -math.cos(angle))
        at = reach(belt, (out[0], 0.066, out[2]), (-out[0], 0, -out[2]))
        kit.append(box("b", (at[0] + out[0] * 0.022, 0.056, at[2] + out[2] * 0.022), (0.074, 0.092, 0.044), "pouch", 0.014, yaw=angle))
    merge("BeltPouches", kit)


def thigh_rig():
    """A holster strapped to the right thigh."""
    thigh = bpy.data.objects["CargoR"]
    side = reach(thigh, (0.5, -0.14, 0.0), (-1, 0, 0))
    straps = []
    for y in (-0.095, -0.190):
        cx, cz, rx, rz = girth(thigh, y)
        ring = band("s", [(y + 0.011, rx + 0.005, rz + 0.005, cz), (y - 0.011, rx + 0.005, rz + 0.005, cz)], "pouch", 30)
        ring.location.x = cx
        straps.append(ring)
    merge("DropHolsterR", [box("h", (side[0] + 0.020, -0.140, side[2]), (0.040, 0.165, 0.072), "leather", 0.012, tilt=0.05),
                           box("g", (side[0] + 0.024, -0.042, side[2] + 0.008), (0.030, 0.062, 0.044), "leather", 0.008, tilt=-0.3)] + straps)


def headgear(face):
    # The shell: rounded crown, cut high over the brow and low round the nape.
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.127, v.co.y * 0.140, v.co.z * 0.116)) + to_blender((0, 0.066, 0.012))
    dome = new_object("dome", bm)
    edge = [((0, 0.078, -0.120), (0, 1.0, 0.36)), ((0, -0.008, 0.050), (0, 1, 0))]
    helmet = shell("Helmet", dome, "helmet", edge, 0.0, 0.009)
    bpy.data.objects.remove(dome)
    gear = [box("mount", (0, 0.122, -0.125), (0.044, 0.038, 0.018), "leather", 0.004, tilt=-0.5),
            box("shroud", (0, 0.150, -0.104), (0.028, 0.022, 0.020), "leather", 0.004, tilt=-0.8)]
    for side in (-1, 1):
        gear.append(box("rail", (side * 0.131, 0.058, 0.010), (0.014, 0.024, 0.130), "leather", 0.004))
        gear.append(box("cup", (side * 0.122, -0.004, 0.012), (0.028, 0.076, 0.062), "leather", 0.014))
    merge("HelmetGear", gear)
    strap = []
    for side in (-1, 1):
        strap += limb([((side * 0.112, 0.030, -0.035), 0.0055), ((side * 0.085, -0.068, -0.050), 0.0055),
                       ((side * 0.028, -0.108, -0.066), 0.0055)])
    strap += limb([((-0.028, -0.108, -0.066), 0.0055), ((0.028, -0.108, -0.066), 0.0055)])
    sculpt(strap, "ChinStrap", "leather", 0.0028, 1, 420)
    # Balaclavas: each head's own shape, with a slot left for the eyes.
    slot = lambda x, y, z: abs(x) < 0.058 and 0.004 < y < 0.044 and z < -0.045
    for variant in range(4):
        shell("Balaclava%d" % variant, bpy.data.objects["Head%d" % variant], "mask", [((0, -0.200, 0), (0, 1, 0))], 0.0042, 0.0, drop=slot)
    # Goggles: a dark wrap-round lens in a frame, with the strap under the helmet.
    wrap = bmesh.new()
    bmesh.ops.create_icosphere(wrap, subdivisions=4, radius=1.0)
    for v in wrap.verts:
        v.co = Vector((v.co.x * 0.108, v.co.y * 0.122, v.co.z * 0.110)) + to_blender((0, 0.022, 0.004))
    ball = new_object("ball", wrap)
    front = [((0, 0, -0.072), (0, 0, -1)), ((0, 0.001, 0), (0, 1, 0)), ((0, 0.044, 0), (0, -1, 0))]
    shell("GoggleLens", ball, "lens", front, 0.004, 0.004)
    rim = [((0, 0, -0.064), (0, 0, -1)), ((0, -0.008, 0), (0, 1, 0)), ((0, 0.053, 0), (0, -1, 0))]
    shell("Goggles", ball, "leather", rim, 0.0, 0.005)
    bpy.data.objects.remove(ball)
    band("GoggleStrap", [(0.032, 0.110, 0.122, 0.008), (0.010, 0.109, 0.121, 0.008)], "leather", 40, gap=2.0)


def patrol_cap(face):
    """A soft peaked cap peeled off the skull, so it sits on the head instead of hovering."""
    crown = shell("TacCap", face, "cap", [((0, 0.062, 0), (0, 1, 0.20))], 0.0075, 0.006,
                  drop=lambda x, y, z: y < 0.035)
    peak = sculpt([ellipsoid((0, 0.079, -0.112), (0.062, 0.006, 0.050))], "TacBrim", "leather", 0.0028, 1, 300)
    for v in peak.data.vertices:
        gx, gz = v.co.x, -v.co.y
        v.co.z -= max(0.0, -gz - 0.10) * 0.30 + gx * gx * 2.2
    peak.data.update()
    front = surface_z(crown, 0.0, 0.108)
    box("TacCapBadge", (0.0, 0.108, front - 0.002), (0.022, 0.024, 0.005), "metal", 0.004, tilt=-0.35)


def refit(names, scale, shift):
    """Scales pieces about the head joint: Godot (width, height, depth) then an offset."""
    move = to_blender(shift)
    for name in names:
        for v in bpy.data.objects[name].data.vertices:
            v.co = Vector((v.co.x * scale[0], v.co.y * scale[2], v.co.z * scale[1])) + move


def heavy_armour(chest):
    plates = [shell("jf", chest, "armor", [((0, 0.140, 0), (0, 1, 0)), ((0, 0.560, 0), (0, -1, 0)),
                                           ((-0.205, 0, 0), (1, 0, 0)), ((0.205, 0, 0), (-1, 0, 0))], 0.030, 0.030)]
    plates.append(shell("jr", chest, "armor", [((0, 0.140, 0), (0, 1, 0)), ((0, 0.250, 0), (0, -1, 0))], 0.052, 0.016))
    plates.append(shell("jc", chest, "armor", [((0, 0.360, 0), (0, 1, 0)), ((0, 0.490, 0), (0, -1, 0)),
                                               ((0, 0, -0.050), (0, 0, -1)),
                                               ((-0.135, 0, 0), (1, 0, 0)), ((0.135, 0, 0), (-1, 0, 0))], 0.062, 0.018))
    merge("JuggChest", plates)
    band("JuggCollar", [(0.700, 0.104, 0.112, 0.004), (0.640, 0.130, 0.136, 0.006), (0.600, 0.165, 0.150, 0.006)],
         "armor", 36, gap=1.1)
    band("JuggApron", [(0.020, 0.212, 0.156, 0.0), (-0.140, 0.222, 0.166, 0.0)], "armor", 36)
    for side, tag in ((-1, "L"), (1, "R")):
        cup = ellipsoid((side * 0.016, -0.028, 0), (0.104, 0.098, 0.098))
        finish(cup, "armor")
        pad = shell("Pauldron" + tag, cup, "armor", [((0, -0.072, 0), (0, 1, 0)), ((-side * 0.030, 0, 0), (side, 0, 0))], 0.0, 0.012)
        bpy.data.objects.remove(cup)
        for stem, source, low, high in (("JuggLeg", "Cargo", -0.330, -0.070), ("JuggShin", "Greave", -0.232, -0.050)):
            shell(stem + tag, bpy.data.objects[source + tag], "armor",
                  [((0, low, 0), (0, 1, 0)), ((0, high, 0), (0, -1, 0)), ((0, 0, -0.022), (0, 0, -1)),
                   ((-0.052, 0, 0), (1, 0, 0)), ((0.052, 0, 0), (-1, 0, 0))], 0.022, 0.018)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.132, v.co.y * 0.140, v.co.z * 0.150)) + to_blender((0, 0.000, -0.004))
    ball = new_object("ball", bm)
    shell("Visor", ball, "lens", [((0, 0, -0.078), (0, 0, -1)), ((0, -0.098, 0), (0, 1, 0)), ((0, 0.078, 0), (0, -1, 0))], 0.004, 0.006)
    bpy.data.objects.remove(ball)


def strips(name, roots, mat, length, rng, width=0.013):
    """Ragged strips of scrim hanging from points on a surface (the engine draws both sides)."""
    bm = bmesh.new()
    for p, n in roots:
        side = n.cross(Vector((0, 0, 1)))
        if side.length < 0.1:
            side = Vector((1, 0, 0))
        side.normalize()
        start = p + n * 0.006
        drop = Vector((0, 0, -1)) * length * (0.5 + rng.random()) + n * 0.020 * rng.random() + side * (rng.random() - 0.5) * 0.04
        a = bm.verts.new(start - side * width * 0.5)
        b = bm.verts.new(start + side * width * 0.5)
        c = bm.verts.new(start + drop)
        bm.faces.new((a, b, c))
    bm.normal_update()
    obj = new_object(name, bm)
    obj.data.materials.append(material(mat))
    return obj


def ghillie(chest):
    rng = random.Random(11)
    helmet = bpy.data.objects["Helmet"]
    roots = []
    picks = [p for p in helmet.data.polygons if not (p.normal.y > 0.55 and p.center.z < 0.13)]
    for polygon in rng.sample(picks, min(300, len(picks))):
        roots.append((polygon.center.copy(), polygon.normal.copy()))
    strips("GhillieHood", roots, "ghillie", 0.060, rng)
    picks = [p for p in chest.data.polygons if p.center.z > 0.40 and p.center.y < 0.05]
    roots = [(p.center.copy(), p.normal.copy()) for p in rng.sample(picks, min(420, len(picks)))]
    strips("GhillieCape", roots, "ghillie", 0.110, rng, 0.018)


def specialist_kit(chest):
    carrier = bpy.data.objects["Carrier"]
    # The machine gunner's belt: linked rounds slung across the chest.
    rounds = []
    for i in range(14):
        t = i / 13.0
        x, y = -0.150 + 0.300 * t, 0.230 + 0.300 * t
        z = surface_z(carrier, x, min(y, 0.50)) - 0.060 if y < 0.36 else surface_z(carrier, x, min(y, 0.50)) - 0.034
        rounds.append(rod("c", (x - 0.022, y + 0.020, z), (x + 0.022, y - 0.020, z), 0.010, "brass", sides=8))
        rounds.append(rod("t", (x + 0.022, y - 0.020, z), (x + 0.036, y - 0.033, z), 0.009, "leather", 0.003, sides=8))
    merge("AmmoBelt", rounds)
    # The rocketeer's rack: two spare rockets upright behind the shoulders.
    back = surface_z(carrier, 0.0, 0.36, front=False) + 0.095
    rack = [box("frame", (0, 0.330, back - 0.020), (0.200, 0.200, 0.024), "leather", 0.006)]
    for x in (-0.070, 0.070):
        rack.append(rod("tube", (x, 0.180, back + 0.030), (x, 0.620, back + 0.030), 0.040, "olive", sides=16))
        rack.append(rod("band", (x, 0.580, back + 0.030), (x, 0.625, back + 0.030), 0.046, "leather", sides=16))
        rack.append(rod("head", (x, 0.625, back + 0.030), (x, 0.720, back + 0.030), 0.060, "warhead", sides=16))
        rack.append(rod("tip", (x, 0.720, back + 0.030), (x, 0.805, back + 0.030), 0.060, "warhead", 0.008, sides=16))
    merge("RocketRack", rack)


def tactical():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    chest, shades = fatigues()
    plate_carrier(chest)
    thigh_rig()
    patrol_cap(bpy.data.objects["Head0"])
    headgear(bpy.data.objects["Head0"])
    refit(("Helmet", "HelmetGear", "ChinStrap"), (0.80, 0.79, 0.93), (0.0, 0.004, -0.010))
    refit(("GoggleLens", "Goggles", "GoggleStrap"), (0.83, 0.90, 0.98), (0.0, 0.0, -0.012))
    ghillie(chest)
    specialist_kit(chest)
    heavy_armour(chest)
    refit(("Visor",), (0.84, 0.92, 0.98), (0.0, 0.0, -0.014))
    # Strips are too thin to shade usefully; the rest is shaded against the whole man,
    # each face against itself only.
    loose = [o for o in bpy.data.objects if o.name.startswith("Ghillie")]
    faces = [o for o in bpy.data.objects if o.name.startswith(("Head", "TacHair", "Sclera", "Iris"))]
    worn = [o for o in bpy.data.objects if o not in loose and o not in faces]
    hidden = ("Balaclava0", "Balaclava1", "Balaclava2", "Balaclava3", "Visor", "GoggleLens", "Goggles")
    bake_occlusion(worn, occluders=[o for o in worn if o.name not in hidden] + [bpy.data.objects["Head0"]])
    for variant in range(4):
        head_pieces = [bpy.data.objects[n % variant] for n in ("Head%d", "TacHair%d", "Sclera%d", "Iris%d")]
        bake_occlusion(head_pieces, occluders=head_pieces[:1], reach=0.030, floor=0.62)
    for name, shade in shades.items():
        layer = bpy.data.objects[name].data.color_attributes["Occlusion"]
        for index, data in enumerate(layer.data):
            r, g, b, a = data.color
            data.color = (r * shade[index][0], g * shade[index][1], b * shade[index][2], a)
    export("tactical.glb")


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    torso()
    head()
    arms_and_legs()
    bake_occlusion([o for o in bpy.data.objects])
    export("agent.glb")
    # The wardrobe is draped over the same torso, which is then left out.
    bpy.ops.wm.read_factory_settings(use_empty=True)
    torso()
    body = list(bpy.data.objects)
    chest = bpy.data.objects["Chest"]
    clerk_kit(chest)
    guest_kit(chest)
    handler_kit()
    rook_kit(chest)
    # The wardrobe is shaded against the body it is draped over, then the body leaves.
    bake_occlusion([o for o in bpy.data.objects if o not in body], occluders=list(bpy.data.objects))
    for obj in body:
        bpy.data.objects.remove(obj)
    export("wardrobe.glb")
    tactical()


build()
