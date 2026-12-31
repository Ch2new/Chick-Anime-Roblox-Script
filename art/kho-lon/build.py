"""Assemble Kho Lon and render previews. Owned by the lead; do not edit. See SPEC.md."""
import sys, os, argparse, importlib, traceback, math
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.dont_write_bytecode = True
import bpy
from mathutils import Vector
import common, blockout

ap = argparse.ArgumentParser()
ap.add_argument("--who", required=True); ap.add_argument("--only", default="body,head,legs")
ap.add_argument("--rig", action="store_true"); ap.add_argument("--finish", action="store_true")
ap.add_argument("--views", default=""); ap.add_argument("--res", type=int, default=700)
ap.add_argument("--anim", default=""); ap.add_argument("--frames", type=int, default=8)
ap.add_argument("--save", action="store_true")
A = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
OUT = os.path.join(HERE, "out", A.who); os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene; sc.render.fps = 30

failed = False
objs = []
for part in A.only.split(","):
    before = set(bpy.data.objects)
    try:
        got = importlib.import_module("parts_" + part).build()
    except Exception as e:
        if not (isinstance(e, ModuleNotFoundError) and e.name == "parts_" + part): traceback.print_exc(); failed = True
        for o in set(bpy.data.objects) - before: bpy.data.objects.remove(o)
        print("BLOCKOUT used for", part); got = getattr(blockout, part)()
    print(f"PART {part}: {common.tris(got)} tris", [o.name for o in got]); objs += got
print("TOTAL tris", common.tris(objs))

rig = None
if A.rig or A.anim:
    import rig as R; rig = R.build(objs)          # -> armature object; parents and weights objs, creates Actions
if A.finish:
    import finish; objs = finish.build(objs, rig, OUT)  # joins, UVs, bakes; -> final mesh objects

def studio():
    try:
        import studio as S; S.setup(sc)   # optional nicer lights, owned by finish author
        return
    except ModuleNotFoundError: pass
    w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (.75, .85, 1, 1); bg.inputs[1].default_value = .6
    for name, e, rot in (("Key", 3, (50, 0, -35)), ("Rim", 1.5, (60, 0, 150))):
        l = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN")); l.data.energy = e; l.data.angle = .3
        l.rotation_euler = [math.radians(a) for a in rot]; sc.collection.objects.link(l)
    bpy.ops.mesh.primitive_plane_add(size=60); g = bpy.context.object; g.name = "Ground"
    m = bpy.data.materials.new("Ground"); m.use_nodes = True
    next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.45, .62, .35, 1)
    g.data.materials.append(m)

VIEWS = {"front": ((0,-1,.12),(0,.1,1.2),3.0), "side": ((1,0,.1),(0,.12,1.2),3.0), "back": ((0,1,.15),(0,.1,1.2),3.0),
         "34": ((.65,-1,.25),(0,.1,1.2),3.0), "back34": ((.7,1,.35),(0,.1,1.2),3.0), "top": ((0,-.05,1),(0,.1,1),3.0),
         "face": ((.25,-1,.05),(0,-.3,1.6),1.5), "feet": ((.5,-1,.2),(0,0,.25),1.2), "anim": ((.75,-1,.2),(0,.1,1.3),3.7)}
def shoot(view, path, res):
    d, t, s = VIEWS[view]; t = Vector(t)
    cam = bpy.data.objects.get("Cam") or bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    if cam.name not in sc.collection.objects: sc.collection.objects.link(cam)
    sc.camera = cam; cam.data.lens = 85
    cam.location = t + Vector(d).normalized() * (s * 85 / 36)
    cam.rotation_euler = (t - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.render.resolution_x = sc.render.resolution_y = res; sc.render.filepath = path
    bpy.ops.render.render(write_still=True); print("WROTE", path)

if A.views or A.anim or A.save:
    studio()
    try: sc.render.engine = "BLENDER_EEVEE"
    except TypeError: sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.eevee.taa_render_samples = 32
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"
for v in filter(None, A.views.split(",")): shoot(v, os.path.join(OUT, v + ".png"), A.res)

if A.anim:
    import numpy as np
    act = bpy.data.actions[A.anim]; ad = rig.animation_data_create(); ad.action = act
    if hasattr(ad, "action_slot") and act.slots: ad.action_slot = act.slots[0]
    a, b = act.frame_range; tiles = []
    for i in range(A.frames):
        f = a + (b - a) * i / max(1, A.frames - 1); sc.frame_set(int(f), subframe=f % 1)
        p = os.path.join(OUT, "_t.png"); shoot("anim", p, 360)
        im = bpy.data.images.load(p); px = np.empty(360*360*4, np.float32); im.pixels.foreach_get(px)
        tiles.append(px.reshape(360, 360, 4)); bpy.data.images.remove(im)
    os.remove(p)
    cols = 4; rows = -(-len(tiles) // cols); sheet = np.ones((rows*360, cols*360, 4), np.float32)
    for i, t in enumerate(tiles):
        r = rows - 1 - i // cols; c = i % cols; sheet[r*360:(r+1)*360, c*360:(c+1)*360] = t
    im = bpy.data.images.new("sheet", cols*360, rows*360); im.pixels.foreach_set(sheet.ravel())
    im.filepath_raw = os.path.join(OUT, f"anim_{A.anim}.png"); im.file_format = "PNG"; im.save(); print("WROTE", im.filepath_raw)
if A.save: bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "kho_lon.blend"), compress=True)
if failed: sys.exit(1)
