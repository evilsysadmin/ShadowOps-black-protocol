"""Builds the original character models in assets/characters.

agent.glb holds the man's suit, wardrobe.glb what civilians wear differently,
the women's suit and the faces that can talk, and tactical.glb the guards'
fatigues and kit.  Every body is cut from the MakeHuman mesh (see human_body.py).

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
    "scarf": (0.36, 0.12, 0.09), "stitch": (0.20, 0.25, 0.34),
    "armor": (0.10, 0.11, 0.09), "pouch": (0.12, 0.13, 0.10), "helmet": (0.11, 0.13, 0.09),
    "mask": (0.05, 0.052, 0.055), "glove": (0.055, 0.050, 0.045), "lens": (0.04, 0.07, 0.09),
    "brass": (0.55, 0.42, 0.16), "band": (0.62, 0.10, 0.09), "ghillie": (0.25, 0.23, 0.12), "olive": (0.19, 0.23, 0.11),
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


# Flat decals lie on a surface they would otherwise shadow, so they never occlude.
DECALS = ("Shirt", "Tie", "Lapel", "Pocket", "Button", "Seam", "Vent", "Strap", "Collar", "Badge", "VestPlate",
          "VestBand", "Zip", "Flap", "NameBadge", "ScarfEnd", "CapBadge")


def is_decal(obj):
    return obj.name.startswith(DECALS) and not obj.name.startswith(("ShirtCollar", "JacketCollar"))


HEAD_PARTS = ("Sclera", "Iris", "TacHair", "TacCap", "TacBrim", "Balaclava", "Head", "Hair", "Beard", "Moustache", "Goatee",
              "Bun", "Glasses", "Helmet", "ChinStrap", "Goggle", "Visor", "GhillieHood")
UPPER_LEG, LOWER_LEG = 0.42, 0.365
# Pieces that come in a left and a right, by the joint they hang from.
SHOULDER_STEMS = ("TacArm", "Pauldron", "UpperArm")
ELBOW_STEMS = ("TacSleeve", "Glove", "GloveCuff", "Forearm", "Cuff", "Hand", "OpenHand")
THIGH_STEMS = ("Cargo", "CargoPocket", "CargoFlap", "JuggLeg", "DropHolster", "Thigh")
KNEE_STEMS = ("Greave", "KneeCap", "KneeStrap", "JuggShin", "Shin", "Hem")
ANKLE_STEMS = ("JumpBoot", "JumpSole", "Lace0", "Lace1", "Lace2", "Shoe", "Sole")


def rig_offset(obj):
    """Where the piece's joint sits on the standing figure, in Godot axes (hips at the origin).

    Every piece is authored in the local space of the joint it hangs from, so
    two pieces only occlude each other once each is put back where its joint is.
    A woman's piece has an F before its side.
    """
    name = obj.name
    if name.startswith(HEAD_PARTS):
        return Vector((0.0, 0.79, 0.0))
    side = {"L": -1.0, "R": 1.0}.get(name[-1:], 0.0)
    stem = name[:-1].removesuffix("F")
    sex = "women" if name[:-1].endswith("F") else "men"
    hips = human_body.HIPS
    if side and stem in SHOULDER_STEMS:
        return Vector((side * human_body.SHOULDERS[sex][0], human_body.SHOULDERS[sex][1] - hips, 0.0))
    if side and stem in ELBOW_STEMS:
        return Vector((side * human_body.ELBOWS[sex][0], human_body.ELBOWS[sex][1] - hips, 0.0))
    if side and stem in THIGH_STEMS:
        return Vector((side * human_body.HIP_XS[sex], 0.0, 0.0))
    if side and stem in KNEE_STEMS:
        return Vector((side * human_body.HIP_XS[sex], -UPPER_LEG, 0.0))
    if side and stem in ANKLE_STEMS:
        return Vector((side * human_body.HIP_XS[sex], -UPPER_LEG - LOWER_LEG, 0.0))
    return Vector((0.0, 0.0, 0.0))


# Where a limb's piece runs into the next one, along its own length: (from, to)
# heights below its joint, the first fully open and the second left as baked.
JOINTS = {"UpperArm": ((0.0, -0.11), (-0.29, -0.22)), "TeeSleeve": ((0.0, -0.11),),
          "Forearm": ((0.0, -0.09),), "Thigh": ((-0.42, -0.33),), "Shin": ((0.0, -0.09),),
          # The guards' limbs cross at the same places, under other names.
          "TacArm": ((0.0, -0.11), (-0.29, -0.22)), "TacSleeve": ((0.0, -0.09),),
          "Cargo": ((-0.42, -0.33),), "Greave": ((0.0, -0.09),)}


def open_up(piece, shade):
    """Lifts the shade where two pieces cross. The part of one that is buried in
    the other bakes nearly black, and that bleeds out as a dark pad round every
    shoulder, elbow and knee."""
    spans = JOINTS.get(piece.name[:-1].removesuffix("F"))
    if spans is None:
        return
    for v in piece.data.vertices:
        for full, none in spans:
            share = min(1.0, max(0.0, (v.co.z - none) / (full - none)))
            shade[v.index] += (max(shade[v.index], 0.87) - shade[v.index]) * share


def bake_occlusion(objects, occluders=None, samples=48, reach=0.055, floor=0.55, split=True):
    """Writes ambient occlusion into each vertex as a grey vertex colour.

    The figure has no textures, so this is what gives folds, eye sockets, the
    underside of the chin and the armpits a little depth.  The game multiplies it
    into the cloth, skin and leather tints.
    """
    # An idle hand hangs where the gripping one does: neither may shade the other.
    idle = [o for o in objects if o.name.startswith("OpenHand")] if split else []
    if idle:
        everything = occluders or objects
        bake_occlusion([o for o in objects if o not in idle], [o for o in everything if o not in idle], samples, reach, floor)
        bake_occlusion(idle, [o for o in everything if not o.name.startswith("Hand")], samples, reach, floor, False)
        return
    if occluders and split:
        occluders = [o for o in occluders if not o.name.startswith("OpenHand")]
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
        open_up(o, shade)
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

def shell(name, source, mat, planes, lift, thickness, drop=None, cuts=(), ruled=()):
    """A layer of kit peeled off a sculpted surface: cut to an outline by planes
    (point, normal: the side the normal points to is kept), lifted and given depth."""
    bm = bmesh.new()
    bm.from_mesh(source.data)
    for point, normal in planes:
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=to_blender(point),
                               plane_no=to_blender(normal).normalized(), clear_inner=True)
    # Cut along an opening's sides first, or whole faces go and its edge is a saw.
    for point, normal in cuts:
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=to_blender(point),
                               plane_no=to_blender(normal).normalized())
    if drop is not None:
        gone = []
        for f in bm.faces:
            c = f.calc_center_median()
            if drop(c.x, c.z, -c.y):
                gone.append(f)
        bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.normal_update()
    # Which of the ruled cuts each vertex sits on, to put it back there once it has
    # been lifted along its own normal: stiff kit keeps a straight hem.
    edges = [(to_blender(point), to_blender(normal).normalized()) for point, normal in ruled]
    bm.verts.ensure_lookup_table()
    on = [[(p, n) for p, n in edges if abs((v.co - p).dot(n)) < 1e-4] for v in bm.verts]
    for v in bm.verts:
        v.co += v.normal * lift
    obj = new_object(name, bm)
    select_only([obj])
    if thickness > 0:
        solid = obj.modifiers.new("solid", "SOLIDIFY")
        solid.thickness = thickness
        solid.offset = 1.0
        bpy.ops.object.modifier_apply(modifier=solid.name)
    if ruled:
        for index, vertex in enumerate(obj.data.vertices):
            for point, normal in on[index % len(on)]:
                vertex.co -= normal * (vertex.co - point).dot(normal)
        obj.data.update()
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


def eyeballs(tag, centres):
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
    merge("Sclera" + tag, white)
    merge("Iris" + tag, dark)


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


def hoop(name, surface, heights, mat, loose=0.004, segments=36, gap=0.0, roundness=1.0):
    rings = []
    for y in heights:
        cx, cz, rx, rz = girth(surface, y)
        rings.append((y, rx + loose, rz + loose, cz))
        centre = cx
    obj = band(name, rings, mat, segments, roundness, gap=gap)
    obj.location.x = centre
    select_only([obj])
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    return obj


def weld_joint(upper, fore, offset, band=0.040):
    """Cuts the two halves of a limb at the joint between them and gives both cuts
    one and the same oval, so the skinning (figure_skin.gd), which shares that ring half and
    half, draws one unbroken limb instead of two tubes stuck into each other.
    `offset` is the lower joint as seen from the upper one."""
    halves = ((upper, Vector(offset), 1.0), (fore, Vector((0.0, 0.0, 0.0)), -1.0))
    ovals = []
    for piece, joint, keep in halves:
        bm = bmesh.new()
        bm.from_mesh(piece.data)
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
                               plane_co=to_blender(joint), plane_no=to_blender((0.0, keep, 0.0)).normalized(),
                               clear_inner=True)
        # The limb was cut by skin weight, so on one side its end stops short of the
        # joint: bring that edge down (or up) to the plane, or a notch shows there.
        ragged = [e for e in bm.edges if e.is_boundary and all(abs(v.co.z - joint[1]) < 0.080 for v in e.verts)
                  and any(abs(v.co.z - joint[1]) > 0.0005 for v in e.verts)]
        for made in bmesh.ops.extrude_edge_only(bm, edges=ragged)["geom"]:
            if isinstance(made, bmesh.types.BMVert):
                made.co.z = joint[1]
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.0002)
        bm.to_mesh(piece.data)
        bm.free()
        near = [(v.co.x - joint[0], -v.co.y - joint[2]) for v in piece.data.vertices if abs(v.co.z - joint[1]) < 0.012]
        xs, zs = [n[0] for n in near], [n[1] for n in near]
        ovals.append(((min(xs) + max(xs)) / 2, (min(zs) + max(zs)) / 2, (max(xs) - min(xs)) / 2, (max(zs) - min(zs)) / 2))
    cx, cz, rx, rz = [(a + b) / 2 for a, b in zip(*ovals)]
    for (piece, joint, _), (own_x, own_z, _, _) in zip(halves, ovals):
        for v in piece.data.vertices:
            share = max(0.0, 1.0 - abs(v.co.z - joint[1]) / band)
            if share == 0.0:
                continue
            share = share * share * (3.0 - 2.0 * share)
            x, z = v.co.x - joint[0] - own_x, -v.co.y - joint[2] - own_z
            out = math.hypot(x / rx, z / rz) or 1.0
            v.co.x += (joint[0] + cx + x / out - v.co.x) * share
            v.co.y += (-(joint[2] + cz + z / out) - v.co.y) * share
        piece.data.update()


def level_hem(piece, height):
    """Brings the ragged foot of a trouser leg down to one line inside the shoe."""
    bm = bmesh.new()
    bm.from_mesh(piece.data)
    ragged = [e for e in bm.edges if e.is_boundary and all(v.co.z < height + 0.070 for v in e.verts)]
    for made in bmesh.ops.extrude_edge_only(bm, edges=ragged)["geom"]:
        if isinstance(made, bmesh.types.BMVert):
            made.co.z = height
    bm.to_mesh(piece.data)
    bm.free()


def weld_limbs(arm, fore, thigh, shin, tag, sex="men"):
    """Elbow and knee of one side."""
    side = -1.0 if tag == "L" else 1.0
    out_by = side * (human_body.ELBOWS[sex][0] - human_body.SHOULDERS[sex][0])
    below = human_body.ELBOWS[sex][1] - human_body.SHOULDERS[sex][1]
    weld_joint(arm, fore, (out_by, below, 0.0))
    weld_joint(thigh, shin, (0.0, -UPPER_LEG, 0.0))


def fatigues():
    """The body under the kit: MakeHuman's (CC0), dressed by human_body.py."""
    body = human_body.Body()
    shades = {}
    for name, (vertices, faces, mat, shade, _) in body.cut().items():
        # The shirt is tailored below: a shell cut from the body tears at the shoulders.
        if name.startswith(("Hair", "Beard", "Moustache", "Goatee", "TacChest")):
            continue  # the townsmen's cuts and whiskers: guards wear TacHair
        from_arrays(name, vertices, faces, mat)
        shades[name] = shade
    for variant in range(4):
        eyeballs(str(variant), body.eyes[variant])
    for tag in "LR":
        weld_limbs(*(bpy.data.objects[stem + tag] for stem in ("TacArm", "TacSleeve", "Cargo", "Greave")), tag)
        for stem in ("TacArm", "TacSleeve"):
            shades[stem + tag] = [(1.0, 1.0, 1.0)] * len(bpy.data.objects[stem + tag].data.vertices)
    # A ball inside each elbow and knee, so a sharp bend does not show the cut ends.
    for tag in "LR":
        for stem, mat in (("TacSleeve", "jacket"), ("Greave", "trousers")):
            limb_piece = bpy.data.objects[stem + tag]
            cx, cz, rx, rz = girth(limb_piece, 0.0, 0.016)
            ball = ellipsoid((cx, 0.0, cz), (rx * 0.93, min(rx, rz) * 0.93, rz * 0.93))
            finish(ball, mat, 180.0)
            shades[stem + tag] = list(shades[stem + tag]) + [(1.0, 1.0, 1.0)] * len(ball.data.vertices)
            merge(stem + tag, [limb_piece, ball])
    chest = tailored_jacket(body, "TacChest", waist=True, slack_more=0.002)
    for tag in "LR":
        soften_shoulder(bpy.data.objects["TacArm" + tag], chest, "men")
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
        # A pad moulded round the front of the knee, with a hard cap on it.
        knee = reach(shin, (0.0, -0.030, -0.5), (0, 0, 1))
        front = knee[2]
        shell("KneeCap" + tag, shin, "pouch",
              [((0, -0.096, 0), (0, 1, 0)), ((0, -0.004, 0), (0, -1, 0)), ((0, 0, front + 0.052), (0, 0, -1))],
              0.006, 0.007)
        boss = sculpt([ellipsoid((knee[0], -0.040, front - 0.010), (0.034, 0.040, 0.012))], "boss", "pouch", 0.003, 1, 180)
        merge("KneeCap" + tag, [bpy.data.objects["KneeCap" + tag], boss])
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


def plate_blank(chest):
    """The chest as a plate lies on it: a plate is stiff, so it bridges the
    hollows from one side of the chest to the other instead of following them."""
    blank = chest.copy()
    blank.data = chest.data.copy()
    bpy.context.scene.collection.objects.link(blank)
    heights = [0.16 + 0.01 * i for i in range(40)]
    across = [-0.11 + 0.01 * i for i in range(23)]
    reaches = {}
    for front in (True, False):
        pick = min if front else max
        deepest = [pick(surface_z(chest, x, y, front) for x in across) for y in heights]
        # Evened out up and down as well, or the fullest row shows as a ridge.
        reaches[front] = [sum(deepest[max(i - 3, 0):i + 4]) / len(deepest[max(i - 3, 0):i + 4]) for i in range(len(deepest))]
    for v in blank.data.vertices:
        x, y, z = v.co.x, v.co.z, -v.co.y
        if not heights[0] <= y <= heights[-1]:
            continue
        front = z < 0.0
        at = (y - heights[0]) / 0.01
        low = min(int(at), len(heights) - 2)
        flat = reaches[front][low] + (reaches[front][low + 1] - reaches[front][low]) * (at - low)
        # Stiff across the middle, wrapping back to the body toward the sides.
        w = min(max((0.175 - abs(x)) / 0.06, 0.0), 1.0)
        out = min(z, flat) if front else max(z, flat)
        v.co.y = -(z + (out - z) * w)
    blank.data.update()
    return blank


def strip(name, plate, mat, front, low, tall, half, steps=20):
    """A strap sewn across a plate, its two edges ruled straight: peeled off the
    sculpted chest like the plate itself it came out with a saw for an edge."""
    tree = BVHTree.FromPolygons([v.co.copy() for v in plate.data.vertices],
                                [list(p.vertices) for p in plate.data.polygons])
    bm = bmesh.new()
    rows = []
    for step in range(steps + 1):
        x = -half + 2.0 * half * step / steps
        row = []
        for y, stand in ((low, -0.002), (low + tall, -0.002), (low + tall, 0.0045), (low, 0.0045)):
            hit = tree.ray_cast(Vector((x, -front * 1.0, y)), Vector((0.0, front, 0.0)))[0]
            row.append(bm.verts.new(to_blender((x, y, -hit.y + front * stand))))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for side in range(4):
            bm.faces.new((a[side], a[(side + 1) % 4], b[(side + 1) % 4], b[side]))
    bm.faces.new(rows[0])
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    obj = new_object(name, bm)
    finish(obj, mat)
    return obj


def plate_carrier(chest):
    # Front and back plates take their curve from the chest, corners cut at the top.
    blank = plate_blank(chest)
    plates = []
    webbing = []
    for front in (-1, 1):
        outline = [((0, 0.205, 0), (0, 1, 0)), ((0, 0.520, 0), (0, -1, 0)),
                   ((-0.158, 0, 0), (1, 0, 0)), ((0.158, 0, 0), (-1, 0, 0)),
                   ((0, 0, front * 0.045), (0, 0, front)),
                   ((0.158, 0.430, 0), (-1, -0.9, 0)), ((-0.158, 0.430, 0), (1, -0.9, 0))]
        plates.append(shell("CarrierPlate%d" % (front + 1), blank, "armor", outline, 0.010, 0.022, ruled=outline[:1]))
        # Rows of webbing, what every pouch hangs from.
        for low in (0.232, 0.282, 0.332):
            webbing.append(strip("Webbing", plates[-1], "pouch", front, low, 0.018, 0.128))
    bpy.data.objects.remove(blank)
    merge("CarrierWebbing", webbing)
    cummerbund = shell("CarrierBand", chest, "armor",
                       [((0, 0.170, 0), (0, 1, 0)), ((0, 0.305, 0), (0, -1, 0))], 0.008, 0.012)
    straps = []
    for side in (-1, 1):
        straps.append(shell("CarrierStrap", chest, "armor",
                            [((side * 0.070, 0, 0), (side, 0, 0)), ((side * 0.132, 0, 0), (-side, 0, 0)),
                             ((0, 0.485, 0), (0, 1, 0))], 0.012, 0.012))
    carrier = merge("Carrier", plates + [cummerbund] + straps)
    # Rank: a stripe lying across each shoulder strap; a sergeant wears two.
    for index, low in enumerate((0.548, 0.522)):
        merge("RankBar%d" % (index + 1), [shell("r", chest, "brass",
              [((side * 0.078, 0, 0), (side, 0, 0)), ((side * 0.124, 0, 0), (-side, 0, 0)),
               ((0, low, 0), (0, 1, 0)), ((0, low + 0.016, 0), (0, -1, 0))], 0.0255, 0.004) for side in (-1, 1)])
    pouches = []
    for x in (-0.095, 0.0, 0.095):
        z = surface_z(carrier, x, 0.255)
        pouches.append(box("p", (x, 0.245, z - 0.020), (0.082, 0.128, 0.046), "pouch", 0.012))
        pouches.append(box("f", (x, 0.306, z - 0.026), (0.086, 0.030, 0.052), "pouch", 0.008))
        pouches.append(box("m", (x, 0.330, z - 0.018), (0.050, 0.030, 0.022), "leather", 0.004))
        # A snap on each flap and the pull tab under it.
        pouches.append(box("k", (x, 0.300, z - 0.053), (0.016, 0.012, 0.006), "metal", 0.002))
        pouches.append(box("t", (x, 0.213, z - 0.045), (0.018, 0.044, 0.006), "leather", 0.002))
    # Buckles on the shoulder straps and a zip down the middle of the plate.
    for side in (-1, 1):
        at = surface_z(carrier, side * 0.101, 0.470)
        pouches.append(box("u", (side * 0.101, 0.470, at - 0.006), (0.040, 0.022, 0.010), "leather", 0.003))
        pouches.append(box("u2", (side * 0.101, 0.470, at - 0.012), (0.018, 0.012, 0.006), "metal", 0.002))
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
        mask = shell("Balaclava%d" % variant, bpy.data.objects["Head%d" % variant], "mask", [((0, -0.200, 0), (0, 1, 0))], 0.0042, 0.0, drop=slot,
              cuts=[((-0.058, 0, 0), (1, 0, 0)), ((0.058, 0, 0), (1, 0, 0)), ((0, 0.004, 0), (0, 1, 0)), ((0, 0.044, 0), (0, 1, 0))])
        drape(mask)
        # A rolled hem round the eyes, so it reads as something he pulled on.
        hem = shell("h", bpy.data.objects["Head%d" % variant], "armor",
                    [((-0.063, 0, 0), (1, 0, 0)), ((0.063, 0, 0), (-1, 0, 0)), ((0, -0.001, 0), (0, 1, 0)), ((0, 0.049, 0), (0, -1, 0)), ((0, 0, -0.045), (0, 0, -1))],
                    0.0052, 0.003, drop=slot,
                    cuts=[((-0.058, 0, 0), (1, 0, 0)), ((0.058, 0, 0), (1, 0, 0)), ((0, 0.004, 0), (0, 1, 0)), ((0, 0.044, 0), (0, 1, 0))])
        merge("Balaclava%d" % variant, [mask, hem])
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


def drape(mask):
    """Cloth stretches over a face: below the eyes it bridges from nose to chin
    instead of dipping into every hollow, or it reads as paint."""
    low, high, step = -0.110, -0.004, 0.006
    rows = int((high - low) / step) + 1
    front = [None] * rows
    for v in mask.data.vertices:
        x, y, z = v.co.x, v.co.z, -v.co.y
        row = int(round((y - low) / step))
        if 0 <= row < rows and abs(x) < 0.014 and z < -0.03:
            front[row] = z if front[row] is None else min(front[row], z)
    seen = [i for i, z in enumerate(front) if z is not None]
    for a, b in zip(seen, seen[1:]):
        for i in range(a + 1, b):
            front[i] = front[a] + (front[b] - front[a]) * (i - a) / (b - a)
    known = [(i, z) for i, z in enumerate(front) if z is not None]
    hull = []
    for i, z in known:
        while len(hull) > 1 and (hull[-1][1] - hull[-2][1]) * (i - hull[-2][0]) >= (z - hull[-2][1]) * (hull[-1][0] - hull[-2][0]):
            hull.pop()
        hull.append((i, z))
    taut = {}
    for (a, za), (b, zb) in zip(hull, hull[1:]):
        for i, z in known:
            if a <= i <= b:
                taut[i] = za + (zb - za) * (i - a) / (b - a) - z
    for v in mask.data.vertices:
        x, y, z = v.co.x, v.co.z, -v.co.y
        row = int(round((y - low) / step))
        if row in taut and z < -0.03:
            v.co.y -= taut[row] * max(0.0, 1.0 - (abs(x) / 0.050) ** 2)
    mask.data.update()


def patrol_cap(face):
    """A soft peaked cap peeled off the skull, so it sits on the head instead of hovering."""
    crown = shell("TacCap", face, "cap", [((0, 0.052, 0), (0, 1, 0.20))], 0.0075, 0.006,
                  drop=lambda x, y, z: y < 0.030)
    peak = sculpt([ellipsoid((0, 0.077, -0.112), (0.064, 0.009, 0.050))], "TacBrim", "cap", 0.0028, 1, 300)
    for v in peak.data.vertices:
        gx, gz = v.co.x, -v.co.y
        v.co.z -= max(0.0, -gz - 0.10) * 0.30 + gx * gx * 2.2
    peak.data.update()
    # A sergeant's band, peeled off the same skull as the cap so it lies on it.
    shell("CapBand", face, "band", [((0, 0.054, 0), (0, 1, 0.20)), ((0, 0.072, 0), (0, -1, -0.20))], 0.0140, 0.004)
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
        tint(bpy.data.objects[name], shade)
    export("tactical.glb")


# ---- the townspeople: suit, faces and what each look adds --------------------------

def tailored_jacket(body, name, waist=False, slack_more=0.0, cap_more=0.0):
    """A jacket cut to the body's own measurements: smooth, as cloth is, not muscled.
    A shirt stops at the waist instead of covering the seat."""
    women = body.sex == "women"
    half, high = human_body.SHOULDERS[body.sex][0], human_body.SHOULDERS[body.sex][1] - human_body.HIPS
    rings = []
    profile = [(0.500, 0.012), (0.440, 0.014), (0.370, 0.014), (0.300, 0.014), (0.220, 0.015),
               (0.150, 0.016), (0.080, 0.018), (0.010, 0.018)]
    # A man's jacket covers the seat; a woman's stops at the hip.
    profile += [(-0.030, 0.014)] if women else [(-0.050, 0.027), (-0.078, 0.032)]
    if waist:
        profile = [step for step in profile if step[0] >= 0.070] + [(0.050, 0.016)]
    for height, slack in profile:
        wide, front, back = body.girth(height)
        most = half + 0.004 if women and height < 0.12 else half - 0.012
        rings.append((height, min(wide + slack + slack_more, most), (back - front) / 2 + slack + slack_more, (back + front) / 2))
    _, front, back = body.girth(0.500)
    middle = (back + front) / 2
    top = [(0.652, 0.066, 0.066, middle * 0.4), (0.616, half * 0.60, 0.083, middle * 0.7), (0.562, half * 0.86, (back - front) / 2 + 0.004, middle)]
    parts = [loft(top + rings)]
    for side in (-1, 1):
        # The padded shoulder swallows the head of the sleeve, however the arm swings.
        cap = (0.044 if women else 0.048) + cap_more
        parts += limb([((0.0, 0.632, 0.008), 0.052), ((side * half * 0.68, high + 0.022, 0.008), 0.048),
                       ((side * (half - 0.006), high - 0.010, 0.002), cap),
                       ((side * (half - 0.030), high - 0.095, 0.004), cap - 0.012)])
    return sculpt(parts, name, "jacket", 0.007, 7, 3200)


def neck_bands(body, f, head_surface, jacket):
    cx, cz, rx, rz = girth(head_surface, human_body.HIPS + 0.662 - human_body.HEAD)
    ring = band("ShirtBand" + f, [(0.670, rx + 0.003, rz + 0.003, cz), (0.660, rx + 0.006, rz + 0.006, cz - 0.001),
                                  (0.645, rx + 0.009, rz + 0.009, cz - 0.003), (0.632, rx + 0.009, rz + 0.009, cz - 0.003)],
                "shirt", 48)
    # The points of a turned-down collar, resting on the lapels either side of the knot.
    points = [decal("Point%s%d" % (f, side + 1), [(side * 0.004, 0.650), (side * 0.050, 0.652), (side * 0.033, 0.604)],
                    "shirt", jacket, 0.013, 4) for side in (-1, 1)]
    merge("ShirtCollar" + f, [ring] + points)
    band("JacketCollar" + f, [(0.663, rx + 0.007, rz + 0.008, cz + 0.005), (0.650, rx + 0.013, rz + 0.013, cz + 0.004),
                              (0.616, rx + 0.027, rz + 0.024, cz + 0.002), (0.598, rx + 0.033, rz + 0.027, cz - 0.002)],
         "jacket", 48, gap=1.9)


def lapelled_front(jacket, f, narrow):
    def cut(points):
        return [(x * narrow, y) for x, y in points]

    decal("Shirt" + f, cut([(-0.042, 0.654), (0.042, 0.654), (0.057, 0.626), (0.004, 0.375), (-0.004, 0.375),
                            (-0.057, 0.626)]), "shirt", jacket, 0.0055, 11)
    # A knot under the collar, then a blade that widens as it falls.
    decal("Tie" + f, cut([(-0.019, 0.642), (0.019, 0.642), (0.010, 0.608), (0.026, 0.425), (0.0, 0.392),
                          (-0.026, 0.425), (-0.010, 0.608)]), "tie", jacket, 0.008)
    for side, tag in ((-1, "L"), (1, "R")):
        decal("Lapel" + f + tag, cut([(side * x, y) for x, y in
              [(0.052, 0.636), (0.092, 0.612), (0.106, 0.570), (0.078, 0.558), (0.100, 0.534),
               (0.010, 0.355), (0.003, 0.375), (0.040, 0.558)]]), "lapel", jacket, 0.011)
        decal("Pocket" + f + tag, cut([(side * 0.066, 0.175), (side * 0.140, 0.175), (side * 0.140, 0.158),
                                       (side * 0.066, 0.158)]), "lapel", jacket, 0.006, 4)
    for index, y in enumerate((0.315, 0.245)):
        ring = [(0.016 + 0.011 * math.cos(math.tau * i / 10), y + 0.011 * math.sin(math.tau * i / 10))
                for i in range(10)]
        decal("Button%d%s" % (index, f), ring, "leather", jacket, 0.010, 1)
    # The chase camera sees the back most: a centre seam and a vent.
    back_decal("Seam" + f, [(-0.0025, 0.618), (0.0025, 0.618), (0.0025, -0.070), (-0.0025, -0.070)], "lapel", jacket, 0.004, 9)
    back_decal("Vent" + f, [(-0.005, 0.085), (0.005, 0.085), (0.005, -0.070), (-0.005, -0.070)], "lapel", jacket, 0.006, 4)


def soften_shoulder(sleeve, torso, sex):
    """Lights the head of a sleeve as the jacket it sinks into, so the shoulder
    reads as one piece of cloth and not as a pad laid on top."""
    mesh, cloth = sleeve.data, torso.data
    joint = "UpperArm" + sleeve.name[-1]
    offset = to_blender(human_body.joint_of(joint, sex) - human_body.joint_of("Chest", sex))
    tree = BVHTree.FromPolygons([v.co.copy() for v in cloth.vertices], [list(p.vertices) for p in cloth.polygons])
    theirs = [n.vector.copy() for n in cloth.vertex_normals]
    normals = []
    for vertex, own in zip(mesh.vertices, [n.vector.copy() for n in mesh.vertex_normals]):
        near, _, index, distance = tree.find_nearest(vertex.co + offset)
        share = min(1.0, max(0.0, (vertex.co.z + 0.11) / 0.08)) * min(1.0, max(0.0, (0.035 - distance) / 0.025))
        if share > 0.0:
            around = Vector((0.0, 0.0, 0.0))
            for corner in cloth.polygons[index].vertices:
                around += theirs[corner] / max((cloth.vertices[corner].co - near).length, 1e-4)
            own = own.lerp(around.normalized(), share).normalized()
        normals.append(own)
    mesh.normals_split_custom_set_from_vertices(normals)


def suit_body(body):
    """Jacket, shirt front, limbs and shoes of one sex."""
    f = "F" if body.sex == "women" else ""
    for name, (vertices, faces, mat, _, _) in body.suit().items():
        from_arrays(name, vertices, faces, mat)
    for tag in "LR":
        weld_limbs(*(bpy.data.objects[stem + f + tag] for stem in ("UpperArm", "Forearm", "Thigh", "Shin")), tag, body.sex)
        level_hem(bpy.data.objects["Shin" + f + tag], -LOWER_LEG - 0.012)
    joint_balls(f)
    if f:
        # Her jacket stops at the hip, so what is under it shows: one seat, not
        # a band of anatomy with a hole at the fork.
        bpy.data.objects.remove(bpy.data.objects["PelvisF"])
        seat = [(height, wide, (back - front) / 2, (back + front) / 2) for height, wide, front, back in (
            (0.060, 0.108, -0.092, 0.070), (-0.020, 0.128, -0.100, 0.082), (-0.070, 0.148, -0.096, 0.078),
            (-0.125, 0.085, -0.074, 0.054))]
        sculpt([loft(seat)], "PelvisF", "trousers", 0.006, 4, 700)
    jacket = tailored_jacket(body, "Chest" + f)
    lapelled_front(jacket, f, 0.80 if f else 0.90)
    # A head of this sex, only to measure the neck by.
    skull = body.head(0, "Guide", *body.skull())["HeadGuide"]
    guide = from_arrays("HeadGuide", skull[0], skull[1], "skin")
    neck_bands(body, f, guide, jacket)
    bpy.data.objects.remove(guide)
    for side, tag in ((-1, "L"), (1, "R")):
        soften_shoulder(bpy.data.objects["UpperArm" + f + tag], jacket, body.sex)
        hoop("Cuff" + f + tag, bpy.data.objects["Forearm" + f + tag], (-0.236, -0.247, -0.259), "shirt", 0.003, 36)
        if not f:
            oxford(tag)
    return jacket


def casual_kit(body):
    """What he wears before there is a suit: a fitted tee tucked into jeans.

    The limbs are the suit's own, so he is as trim in one as in the other.
    """
    tee = tailored_jacket(body, "Tee", waist=True, slack_more=-0.005, cap_more=0.004)
    skull = body.head(0, "Guide", *body.skull())["HeadGuide"]
    guide = from_arrays("HeadGuide", skull[0], skull[1], "skin")
    cx, cz, rx, rz = girth(guide, human_body.HIPS + 0.662 - human_body.HEAD)
    bpy.data.objects.remove(guide)
    neck = band("TeeNeck", [(0.668, rx + 0.004, rz + 0.004, cz), (0.656, rx + 0.009, rz + 0.009, cz - 0.001),
                            (0.642, rx + 0.017, rz + 0.016, cz - 0.002)], "jacket", 48)
    belt = hoop("Belt", tee, (0.078, 0.063, 0.048), "leather", 0.005, 48, roundness=0.82)
    made = [tee, neck, belt]
    front = surface_z(belt, 0.0, 0.064)
    made.append(box("Buckle", (0.0, 0.064, front - 0.003), (0.044, 0.032, 0.008), "metal", 0.003))
    # Jeans cut as one seat, from under the belt to the top of each leg: the
    # suit's hips are a band of anatomy with a ragged edge its jacket hides.
    # (height, half width, front, back), drawn in to meet the thighs underneath
    # so there is no ledge where the two pieces cross.
    seat = [(height, wide, (back_of - front_of) / 2, (back_of + front_of) / 2) for height, wide, front_of, back_of in (
        (0.070, 0.165, -0.147, 0.090), (0.030, 0.171, -0.145, 0.097), (-0.020, 0.175, -0.138, 0.095),
        (-0.060, 0.173, -0.124, 0.082), (-0.100, 0.146, -0.108, 0.062))]
    pelvis = sculpt([loft(seat)], "Jeans", "trousers", 0.006, 4, 900)
    made.append(pelvis)
    # The fly, stitched.
    made.append(decal("JeansFly", [(-0.0016, 0.040), (0.0016, 0.040), (0.0016, -0.046), (-0.0016, -0.046)],
                      "stitch", pelvis, 0.0025, 5))
    for side, tag in ((-1, "L"), (1, "R")):
        # Patch pockets on the seat, stitched round: the chase camera looks right at them.
        for name, mat, lift, inset in (("JeansPocket", "stitch", 0.002, 0.0), ("JeansPatch", "trousers", 0.0042, 0.0045)):
            made.append(back_decal(name + tag, [(side * x, y) for x, y in
                        [(0.022 + inset, 0.030 - inset), (0.092 - inset, 0.030 - inset), (0.090 - inset, -0.046 + inset),
                         (0.057, -0.066 + inset), (0.024 + inset, -0.046 + inset)]], mat, pelvis, lift, 3))
        made.append(shell("TeeSleeve" + tag, bpy.data.objects["UpperArm" + tag], "jacket",
                          [((0, -0.168, 0), (0, 1, 0))], 0.0035, 0.004))
        soften_shoulder(made[-1], tee, "men")
    return made


def joint_balls(f):
    """A ball inside each elbow and knee, so a sharp bend does not show the cut ends."""
    for tag in "LR":
        for stem, mat in (("Forearm", "jacket"), ("Shin", "trousers")):
            limb_piece = bpy.data.objects[stem + f + tag]
            cx, cz, rx, rz = girth(limb_piece, -0.012, 0.016)
            ball = ellipsoid((cx, -0.004, cz), (rx * 0.68, min(rx, rz) * 0.68, rz * 0.68))
            finish(ball, mat, 180.0)
            merge(stem + f + tag, [limb_piece, ball])


def oxford(tag):
    """Oxford last: round heel cup, instep rising to the ankle, slim tapered toe cap."""
    upper = [ellipsoid((0, -0.046, 0.014), (0.054, 0.050, 0.054)),
             ellipsoid((0, -0.060, -0.058), (0.053, 0.040, 0.092)),
             ellipsoid((0, -0.044, -0.028), (0.044, 0.046, 0.064)),
             ellipsoid((0, -0.066, -0.132), (0.049, 0.032, 0.060)),
             ellipsoid((0, -0.068, -0.170), (0.038, 0.026, 0.034))]
    sculpt(upper, "Shoe" + tag, "leather", 0.004, 3, 800)
    sculpt([sole_slab()], "Sole" + tag, "sole", 0.004, 1, 500)


# Only the two portraits ever move a face; morph targets on the rest are dead weight.
SPEAKERS = ("5", "6")


def faces(body, variants):
    """Heads with their eyes, hair and whiskers; the speakers' can blink, talk and frown."""
    shapes, made = {}, []
    neckline, collar = body.skull()
    for tag, variant in variants:
        group = []
        for name, (vertices, triangles, mat, shade, morphs) in body.head(variant, tag, neckline, collar).items():
            if name.startswith("TacHair"):
                continue
            obj = from_arrays(name, vertices, triangles, mat)
            group.append((obj, shade))
            if morphs and tag in SPEAKERS:
                shapes[name] = morphs
        eyeballs(tag, body.eyes[variant])
        if tag in SPEAKERS:
            mouth_cavity(body, variant, tag)
        group += [(bpy.data.objects[stem + tag], None) for stem in ("Sclera", "Iris")]
        made.append(group)
    return made, shapes


def mouth_cavity(body, variant, tag):
    """Something dark behind the lips, or an open mouth shows the room behind the head."""
    lips = body.posed[variant][body.lips > 0.5]
    x, y, z = (lips.mean(axis=0) - (0.0, human_body.HEAD, 0.0)).tolist()
    cavity = ellipsoid((0.0, y - 0.006, z + 0.022), (0.021, 0.017, 0.011))
    finish(cavity, "iris", 180.0)
    merge("Iris" + tag, [bpy.data.objects["Iris" + tag], cavity])


def women_hair():
    """Three cuts shaped as hair hangs, rather than shrink-wrapped to the skull."""
    # tag: (how far down the sides reach, how far down the back, fullness)
    for tag, (side, nape, full) in {"F0": (-0.128, -0.118, 1.0), "F1": (-0.082, -0.090, 0.96),
                                    "F2": (-0.150, -0.165, 1.04)}.items():
        top = 0.070
        parts = [ellipsoid((0, 0.062, -0.010), (0.089 * full, 0.093 * full, 0.108)),
                 ellipsoid((0, 0.000, 0.040), (0.088 * full, 0.095, 0.064 * full)),
                 ellipsoid((0, (nape + 0.02) * 0.5, 0.042), (0.080 * full, (0.02 - nape) * 0.5, 0.048))]
        for flank in (-1, 1):
            parts.append(ellipsoid((flank * 0.074 * full, (top + side) * 0.5, 0.014), (0.030, (top - side) * 0.5, 0.050)))
        sculpt(parts, "Hair" + tag, "hair", 0.0045, 4, 2400, comb={"crown": (0.0, 0.16, 0.02)})


def shade_faces(made):
    for group in made:
        objects = [obj for obj, _ in group]
        head_only = [o for o in objects if o.name.startswith("Head")]
        bake_occlusion(objects, occluders=head_only, reach=0.030, floor=0.62)
        for obj, shade in group:
            if shade is not None:
                tint(obj, shade)


def tint(obj, shade):
    """Multiplies painted colour into the baked occlusion."""
    layer = obj.data.color_attributes["Occlusion"]
    for index, data in enumerate(layer.data):
        r, g, b, a = data.color
        data.color = (r * shade[index][0], g * shade[index][1], b * shade[index][2], a)


def add_shape_keys(shapes):
    for name, morphs in shapes.items():
        obj = bpy.data.objects[name]
        obj.shape_key_add(name="Basis", from_mix=False)
        for label, deltas in morphs.items():
            key = obj.shape_key_add(name=label, from_mix=False)
            for index, delta in enumerate(deltas):
                key.data[index].co = obj.data.vertices[index].co + to_blender(delta)


def glasses():
    frames = []
    for side in (-1, 1):
        ring = [((side * 0.031 + 0.020 * math.cos(math.tau * i / 14), 0.022 + 0.013 * math.sin(math.tau * i / 14),
                  -0.131), 0.0016) for i in range(15)]
        frames += limb(ring)
        frames += limb([((side * 0.051, 0.026, -0.129), 0.0016), ((side * 0.090, 0.026, -0.075), 0.0016),
                        ((side * 0.100, 0.014, 0.004), 0.0016)])
    frames += limb([((-0.012, 0.028, -0.132), 0.0016), ((0.012, 0.028, -0.132), 0.0016)])
    sculpt(frames, "Glasses", "metal", 0.0011, 1, 2600)


def wardrobe(men, women):
    """What the looks add to the suit, the women's suit and everybody's face."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # The men's jacket is rebuilt to hang these on, then left out.
    jacket = tailored_jacket(men, "Chest")
    stand_in = [jacket]
    skirt = []
    # Its top edge starts inside the jacket, so there is no ledge at the waist.
    for height, slack in ((0.110, 0.006), (0.030, 0.024), (-0.060, 0.036), (-0.180, 0.048), (-0.320, 0.058)):
        wide, front, back = men.girth(height)
        skirt.append((height, wide + slack, (back - front) / 2 + slack, (back + front) / 2))
    sculpt([loft(skirt)], "CoatSkirt", "jacket", 0.008, 3, 900)
    # A tie belt where the skirt leaves the jacket, or the join reads as an apron.
    hoop("CoatBelt", jacket, (0.108, 0.094, 0.080), "leather", 0.009, 40, roundness=0.82)
    skull = men.head(0, "Guide", *men.skull())["HeadGuide"]
    guide = from_arrays("HeadGuide", skull[0], skull[1], "skin")
    cx, cz, rx, rz = girth(guide, human_body.HIPS + 0.662 - human_body.HEAD)
    bpy.data.objects.remove(guide)
    wrap = [loft([(0.666, rx + 0.004, rz + 0.004, cz), (0.646, rx + 0.018, rz + 0.018, cz - 0.002),
                  (0.622, rx + 0.016, rz + 0.016, cz - 0.004)])]
    sculpt(wrap, "Scarf", "scarf", 0.004, 3, 700)
    decal("ScarfEnd", [(0.016, 0.606), (0.066, 0.606), (0.074, 0.340), (0.028, 0.340)], "scarf", jacket, 0.018, 6)
    decal("Zip", [(-0.005, 0.372), (0.005, 0.372), (0.005, 0.070), (-0.005, 0.070)], "metal", jacket, 0.006)
    for side, tag in ((-1, "L"), (1, "R")):
        decal("Flap" + tag, [(side * x, y) for x, y in
              [(0.038, 0.636), (0.098, 0.612), (0.128, 0.520), (0.058, 0.545), (0.006, 0.370),
               (0.002, 0.400), (0.028, 0.560)]], "leather", jacket, 0.011)
    her_jacket = suit_body(women)
    decal("NameBadge", [(0.070, 0.425), (0.130, 0.425), (0.130, 0.402), (0.070, 0.402)], "metal", her_jacket, 0.016, 3)
    glasses()
    sculpt([ellipsoid((0, -0.012, 0.098), (0.046, 0.042, 0.038))], "Bun", "hair", 0.004, 2, 500)
    women_hair()
    worn = [o for o in bpy.data.objects if o not in stand_in]
    bake_occlusion(worn, occluders=list(bpy.data.objects))
    for obj in stand_in:
        bpy.data.objects.remove(obj)
    # C0..C3 are the townsmen: the guards' four faces, with a neck cut for a collar.
    his, shapes = faces(men, (("C0", 0), ("C1", 1), ("C2", 2), ("C3", 3), ("4", 4), ("5", 5), ("6", 6)))
    hers, more = faces(women, (("F0", 0), ("F1", 1), ("F2", 2)))
    shade_faces(his + hers)
    add_shape_keys({**shapes, **more})
    export("wardrobe.glb")


def build():
    men = human_body.Body("men", "suit")
    women = human_body.Body("women", "suit")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    suit_body(men)
    suit = list(bpy.data.objects)
    bake_occlusion(suit)
    # Baked apart from the suit, which fills the same space.
    casual = casual_kit(men)
    limbs = [o for o in suit if o.name.startswith(("UpperArm", "Forearm", "Thigh", "Shin", "Pelvis"))]
    bake_occlusion(casual, occluders=casual + limbs)
    export("agent.glb")
    wardrobe(men, women)
    tactical()


build()
