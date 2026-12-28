"""Renders assets/ui/menu_backdrop.jpg: the agent on a wet roof over a lit city.
With --man <mpfb2 dir> he is the man he was before the suit (see menu_hero.py),
and the GLB only lends him its pistol.

    godot --path . res://tools/export_menu_agent.tscn        # poses him as the game does
    python tools/render_menu_backdrop.py /tmp/menu_agent.glb /tmp/menu.png 1600 900 90 --man ../mpfb2

Needs the bpy module (Blender 5). Save the PNG as the JPEG at quality 88.
"""
import bpy, os, sys, math, random
from mathutils import Vector
args = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else sys.argv[1:]
man = None
if "--man" in args:
    at = args.index("--man")
    man, args = args[at+1], args[:at] + args[at+2:]
glb, out, W, H, SPP = args[0], args[1], int(args[2]), int(args[3]), int(args[4])
random.seed(11)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

def mat(name, color, rough=0.6, metal=0.0, emit=None, strength=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    return m

def box(size, at, m, bevel=0.0, rot=0.0):
    me = bpy.data.meshes.new("b")
    x,y,z = (s/2 for s in size)
    v = [(-x,-y,-z),(x,-y,-z),(x,y,-z),(-x,y,-z),(-x,-y,z),(x,-y,z),(x,y,z),(-x,y,z)]
    f = [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
    me.from_pydata(v, [], f); me.materials.append(m)
    o = bpy.data.objects.new("b", me); sc.collection.objects.link(o)
    o.location = at; o.rotation_euler.z = rot
    if bevel:
        md = o.modifiers.new("bv", "BEVEL"); md.width = bevel; md.segments = 2
    return o

def cyl(r, depth, at, m, verts=24):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=at, vertices=verts)
    o = bpy.context.object; o.data.materials.append(m); return o

# Where he stands, and the camera that frames him: the man is taken from the knees up.
if man:
    stand, camera = Vector((0.66, 0, 0)), Vector((-0.15, -3.5, 1.36))
else:
    stand, camera = Vector((0.82, 0, 0)), Vector((-0.15, -4.15, 1.42))

if man:
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import menu_hero
    hero = menu_hero.build(man, glb, yaw=14.0, look_at=camera - stand)
    hero.location = stand
else:
    # ---- the agent, exactly as the game poses him
    bpy.ops.import_scene.gltf(filepath=glb)
    agent = [o for o in sc.objects]
    roots = [o for o in agent if o.parent is None]
    pivot = bpy.data.objects.new("pivot", None); sc.collection.objects.link(pivot)
    for r in roots:
        r.parent = pivot
    for o in agent:
        if o.type == "MESH":
            for p in o.data.polygons: p.use_smooth = True
            for s in o.material_slots:
                m = s.material
                if m and m.use_nodes:
                    b = m.node_tree.nodes.get("Principled BSDF")
                    if b:
                        b.inputs["Emission Strength"].default_value = 0.0
                        r = b.inputs["Roughness"]
                        if not r.is_linked: r.default_value = min(r.default_value, 0.72)
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in agent if o.type == "MESH" for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    print("AGENT", [round(v,2) for v in lo], [round(v,2) for v in hi])
    # he faces +Y as imported; the camera stands at -Y looking +Y, so turn him to face it
    pivot.rotation_euler.z = math.radians(float(args[5]) if len(args) > 5 else 155)
    pivot.location = (0.82, 0, -lo.z)

# ---- the roof: wet concrete, a parapet, plant
def wet_floor():
    m = mat("floor", (0.022, 0.026, 0.032), 0.5)
    nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeNewGeometry")
    n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 0.55; n.inputs["Detail"].default_value = 5
    nt.links.new(tc.outputs["Position"], n.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeMapRange")
    ramp.inputs["From Min"].default_value = 0.45; ramp.inputs["From Max"].default_value = 0.56
    ramp.inputs["To Min"].default_value = 0.03; ramp.inputs["To Max"].default_value = 0.55
    nt.links.new(n.outputs["Fac"], ramp.inputs["Value"]); nt.links.new(ramp.outputs["Result"], b.inputs["Roughness"])
    g = nt.nodes.new("ShaderNodeTexNoise"); g.inputs["Scale"].default_value = 22
    nt.links.new(tc.outputs["Position"], g.inputs["Vector"])
    bump = nt.nodes.new("ShaderNodeBump"); bump.inputs["Strength"].default_value = 0.12; bump.inputs["Distance"].default_value = 0.02
    nt.links.new(g.outputs["Fac"], bump.inputs["Height"]); nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m
box((30, 14, 0.4), (0, 3, -0.2), wet_floor())
concrete = mat("concrete", (0.05, 0.055, 0.065), 0.55)
steel = mat("steel", (0.04, 0.047, 0.055), 0.35, 0.8)
box((30, 0.45, 0.55), (0, 8.6, 0.27), concrete, 0.04)
box((30, 0.56, 0.09), (0, 8.6, 0.59), steel, 0.02)
for x, y, w, d, h in [(4.6, 6.6, 1.7, 1.2, 1.15), (6.6, 7.2, 1.0, 0.9, 1.7), (-6.5, 6.8, 2.2, 1.3, 0.9)]:
    box((w, d, h), (x, y, h/2), concrete, 0.05)
    box((w*1.06, d*1.06, 0.07), (x, y, h+0.03), steel, 0.01)
    for i in range(6):
        box((w*0.8, 0.03, 0.035), (x, y-d/2-0.01, h*0.25+i*0.11), steel)
cyl(0.09, 3.2, (3.55, 7.9, 1.6), steel, 10)
for z, w in [(3.15, 0.9), (2.85, 0.6)]:
    box((w, 0.03, 0.03), (3.55, 7.9, z), steel)
cyl(0.05, 0.05, (3.55, 7.9, 3.24), mat("beacon", (0,0,0), emit=(1.0, 0.08, 0.05), strength=30))
# water tank
for dx in (-0.55, 0.55):
    for dy in (-0.55, 0.55):
        box((0.09, 0.09, 1.5), (-4.6+dx, 7.6+dy, 0.75), steel)
cyl(0.85, 1.5, (-4.6, 7.6, 2.25), mat("tank", (0.035, 0.028, 0.024), 0.7), 32)
bpy.ops.mesh.primitive_cone_add(radius1=0.93, depth=0.5, location=(-4.6, 7.6, 3.25), vertices=32)
bpy.context.object.data.materials.append(steel)

# ---- the city: lit windows far enough off to melt into bokeh
glows = [mat("w%d" % i, (0,0,0), emit=c, strength=s) for i, (c, s) in enumerate([
    ((1.0, 0.62, 0.28), 5.0), ((1.0, 0.75, 0.45), 2.5), ((0.45, 0.75, 1.0), 3.0), ((0.25, 0.85, 0.75), 2.0), ((1.0, 0.18, 0.10), 6.0)])]
def haze(d):
    f = min(1.0, d / 160.0)
    return mat("t", (0.008, 0.012, 0.018), 0.5, emit=(0.030, 0.062, 0.090), strength=0.06 + 0.55*f*f)
for row, (y, n, hmin, hmax) in enumerate([(30, 16, -9, 3.5), (52, 20, -8, 10), (85, 26, -6, 17), (130, 30, -4, 26)]):
    face = haze(y)
    for i in range(n):
        span = y * 1.5
        x = -span/1.2 + (i + random.random()*0.6) * (span*1.66/n)
        w = random.uniform(0.5, 0.95) * span*1.66/n
        top = random.uniform(hmin, hmax)
        if x < -y*0.12: top = min(top, hmax*0.55)
        base = -30
        box((w, 4, top-base), (x, y + random.uniform(-3,3), (top+base)/2), face)
        yy = y - 5.05
        step = 0.95 + row*0.12
        cols = int(w / step); lit = random.uniform(0.10, 0.34)
        for c in range(cols):
            z = top - 0.9
            while z > -14:
                if random.random() < lit:
                    m = random.choices(glows, weights=[10, 8, 4, 2, 0.4])[0]
                    box((step*0.42, 0.05, step*0.5), (x - w/2 + (c+0.5)*step, yy, z), m)
                z -= step*1.15
# two signs, the only loud colours
box((0.45, 0.1, 5.2), (8.2, 27, 0.6), mat("neon_r", (0,0,0), emit=(1.0, 0.07, 0.09), strength=9))
box((2.6, 0.1, 0.5), (-9.0, 49, -0.6), mat("neon_c", (0,0,0), emit=(0.1, 0.8, 0.9), strength=3.5))

for x, c in [(-2.2, (1.0, 0.6, 0.25)), (0.2, (0.3, 0.8, 1.0)), (2.9, (1.0, 0.12, 0.08))]:
    box((0.2, 0.1, 0.09), (x, 8.33, 0.36), mat("lamp", (0,0,0), emit=c, strength=6))
    box((0.27, 0.12, 0.03), (x, 8.31, 0.43), steel)
# ---- sky
wd = bpy.data.worlds.new("w"); sc.world = wd; wd.use_nodes = True
nt = wd.node_tree; bg = nt.nodes["Background"]
tc = nt.nodes.new("ShaderNodeTexCoord"); sep = nt.nodes.new("ShaderNodeSeparateXYZ")
nt.links.new(tc.outputs["Generated"], sep.inputs[0])
ramp = nt.nodes.new("ShaderNodeValToRGB")
mr = nt.nodes.new("ShaderNodeMapRange"); mr.inputs["From Min"].default_value = -0.1; mr.inputs["From Max"].default_value = 0.5
nt.links.new(sep.outputs["Z"], mr.inputs["Value"]); nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
e = ramp.color_ramp.elements
e[0].position = 0.0; e[0].color = (0.055, 0.085, 0.115, 1)
e[1].position = 1.0; e[1].color = (0.003, 0.006, 0.012, 1)
mid = e.new(0.3); mid.color = (0.030, 0.052, 0.082, 1)
nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])

# ---- light: cold rim from the city, warm red from a sign, a soft key
def area(at, aim, energy, color, size, size_y=None):
    l = bpy.data.lights.new("a", "AREA"); l.energy = energy; l.color = color; l.size = size
    if size_y: l.shape = "RECTANGLE"; l.size_y = size_y
    o = bpy.data.objects.new("a", l); sc.collection.objects.link(o); o.location = at
    o.rotation_euler = (Vector(aim) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    o.visible_camera = False
    return o
chest = (stand.x, 0, 1.35)
aside = stand.x - 0.82
area((2.7 + aside, 1.5, 2.5), chest, 250, (0.35, 0.68, 1.0), 0.5, 1.8)
area((-1.3 + aside, 2.0, 1.9), chest, 120, (1.0, 0.20, 0.13), 0.4, 1.4)
area((-1.6 + aside, -2.4, 2.6), chest, 95 if man else 62, (0.72, 0.82, 1.0), 1.6)
if man:
    # a bare face and arms want their own light, or the night swallows them
    # from one side and above, so the face has a lit half, a shadow half and a brow
    area((stand.x - 0.95, -0.80, 2.15), (stand.x, 0, 1.6), 13, (1.0, 0.86, 0.72), 0.3)
    area((stand.x + 0.9, -1.2, 0.8), (stand.x, -0.3, 1.1), 7, (0.6, 0.75, 1.0), 0.7)
area((0.0, 3.0, 6.0), (0,3,0), 60, (0.4, 0.55, 0.8), 6.0)
area((-7, 5, 2.5), (-4.6, 7.6, 2.0), 80, (0.3, 0.55, 0.9), 2.0)

cam = bpy.data.cameras.new("c"); cam.lens = 50; cam.shift_y = -0.045; cam.sensor_width = 36
co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
co.location = camera
co.rotation_euler = (math.radians(89.0), 0, 0)
cam.dof.use_dof = True; cam.dof.focus_distance = stand.y - camera.y - 0.05; cam.dof.aperture_fstop = 1.0

sc.render.engine = "CYCLES"
sc.cycles.samples = SPP; sc.cycles.use_denoising = True
sc.cycles.max_bounces = 5
sc.render.resolution_x = W; sc.render.resolution_y = H
sc.view_settings.view_transform = "AgX"
sc.view_settings.look = "AgX - Medium High Contrast"
sc.view_settings.exposure = 0.3
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
