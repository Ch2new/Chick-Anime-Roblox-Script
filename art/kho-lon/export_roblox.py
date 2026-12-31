"""Exports kho_lon.blend for Roblox. Run from this folder:

    blender -b kho_lon.blend --factory-startup --python-exit-code 1 -P export_roblox.py

Writes, for import_roblox.luau, to out/roblox/:
    KhoLon.json        mesh, UVs, normals, bones and skin weights in the rest pose
    KhoLon.rgba        the color texture as raw 8-bit RGBA, top row first
    Egg.json           the egg every breed lays (a plain mesh, colored in Studio)
and to src/client/ChickenAnimations/KhoLonClips.luau the actions, as the game plays them from code:
Roblox only plays an uploaded animation in experiences owned by the uploading account.

Blender (x, y, z), Z up, facing -Y, becomes Roblox (-x, z, y), Y up, facing -Z. Every bone is
exported with no rest rotation, so a key is the bone's movement along the model's own axes.
"""
import base64, json, math, os
import bpy
import numpy as np
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out", "roblox")
CLIPS = os.path.join(HERE, "..", "..", "src", "client", "ChickenAnimations", "KhoLonClips.luau")
HEIGHT = 3.5                                  # studs, comb included
EGG_HEIGHT, EGG_RADIUS = 0.9, 0.34            # studs
LOOPED = {"Idle": True, "Walk": True, "Eat": True, "Sleep": True, "LayEgg": False, "Happy": False}
FRAME_STEP = {"Walk": 1, "Happy": 1}          # the others are slow enough for every second frame
POSITION_UNIT, ROTATION_UNIT = 1 / 4096, 1 / 32767

os.makedirs(OUT, exist_ok=True)
os.makedirs(os.path.dirname(CLIPS), exist_ok=True)
rig, ob = bpy.data.objects["KL_Rig"], bpy.data.objects["KhoLon"]
assert rig.matrix_world == Matrix() and ob.matrix_world == Matrix(), "apply the transforms first"
me = ob.data
me.calc_loop_triangles()
SCALE = HEIGHT / max(v.co.z for v in me.vertices)
AXES = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))
point = lambda v: [round(c * SCALE, 5) for c in AXES @ v]


def write(name, data):
    with open(os.path.join(OUT, name), "w", encoding="utf8", newline="\n") as f:
        json.dump(data, f, separators=(",", ":"))


# ---- mesh and skin
bones = sorted(rig.data.bones, key=lambda b: len(b.parent_recursive))
index = {b.name: i for i, b in enumerate(bones)}
skin = []
for v in me.vertices:
    pairs = [(index[ob.vertex_groups[g.group].name], g.weight) for g in v.groups
             if ob.vertex_groups[g.group].name in index and g.weight > 1e-4]
    pairs = sorted(pairs, key=lambda p: -p[1])[:4]
    total = sum(w for _, w in pairs)
    skin.append([[i + 1 for i, _ in pairs], [round(w / total, 5) for _, w in pairs]])
uv = me.uv_layers.active.data
normals, normal_ids = [], {}
def normal_id(loop):
    key = tuple(round(c, 3) for c in AXES @ me.corner_normals[loop].vector)
    if key not in normal_ids:
        normals.append(key); normal_ids[key] = len(normals)
    return normal_ids[key]
uvs, uv_ids = [], {}
def uv_id(loop):
    key = (round(uv[loop].uv.x, 5), round(1 - uv[loop].uv.y, 5))
    if key not in uv_ids:
        uvs.append(key); uv_ids[key] = len(uvs)
    return uv_ids[key]
tris = me.loop_triangles
write("KhoLon.json", dict(
    vertices=[point(v.co) for v in me.vertices], normals=normals, uvs=uvs,
    faces=[[v + 1 for v in t.vertices] for t in tris],
    faceNormals=[[normal_id(l) for l in t.loops] for t in tris],
    faceUVs=[[uv_id(l) for l in t.loops] for t in tris],
    bones=[dict(name=b.name, parent=index[b.parent.name] + 1 if b.parent else 0, position=point(b.head_local)) for b in bones],
    skin=skin))

image = bpy.data.images["KhoLon_Color"]
w, h = image.size
pixels = np.empty(w * h * 4, dtype=np.float32); image.pixels.foreach_get(pixels)
pixels = (np.clip(pixels, 0, 1) * 255 + .5).astype(np.uint8).reshape(h, w, 4)[::-1]
pixels[..., 3] = 255
pixels.tofile(os.path.join(OUT, "KhoLon.rgba"))

# ---- egg: a circle turned around Y, narrower towards the top
RINGS, SEGMENTS = 14, 20
egg_v, egg_n = [], []
for r in range(RINGS + 1):
    a = math.pi * r / RINGS
    y, taper = math.cos(a), 1 - .16 * math.cos(a)
    for s in range(SEGMENTS):
        t = 2 * math.pi * s / SEGMENTS
        radius = EGG_RADIUS * math.sin(a) * taper
        egg_v.append([radius * math.cos(t), y * EGG_HEIGHT / 2, radius * math.sin(t)])
        n = np.array([math.sin(a) * math.cos(t) / EGG_RADIUS, y / (EGG_HEIGHT / 2), math.sin(a) * math.sin(t) / EGG_RADIUS])
        egg_n.append(list(n / np.linalg.norm(n)))
at = lambda r, s: r * SEGMENTS + s % SEGMENTS + 1
egg_f = []
for r in range(RINGS):
    for s in range(SEGMENTS):
        if r > 0: egg_f.append([at(r, s), at(r, s + 1), at(r + 1, s)])
        if r < RINGS - 1: egg_f.append([at(r, s + 1), at(r + 1, s + 1), at(r + 1, s)])
write("Egg.json", dict(vertices=egg_v, normals=egg_n, uvs=[], faces=egg_f, faceNormals=egg_f, faceUVs=[], bones=[], skin=[]))

# ---- actions
scene = bpy.context.scene
fps = scene.render.fps
A4 = AXES.to_4x4()
rest = {b.name: b.matrix_local for b in bones}
data = rig.animation_data or rig.animation_data_create()
for track in list(data.nla_tracks): data.nla_tracks.remove(track)
lines = []
for name, looped in LOOPED.items():
    action = bpy.data.actions[name]
    data.action = action; data.action_slot = action.slots[0]
    step, last = FRAME_STEP.get(name, 2), int(action.frame_range[1])
    assert last % step == 0
    keys = []                                 # [frame][bone] = px, py, pz, rx, ry, rz (w is never negative)
    for frame in range(0, last + 1, step):
        scene.frame_set(frame)
        # How far each bone has moved from its rest pose, in armature space.
        moved = {b.name: rig.pose.bones[b.name].matrix @ rest[b.name].inverted() for b in bones}
        row = []
        for b in bones:
            joint = Matrix.Translation(b.head_local)
            m = (moved[b.parent.name].inverted() if b.parent else Matrix()) @ moved[b.name] @ joint
            m = A4 @ (joint.inverted() @ m) @ A4.inverted()
            p, q, s = m.decompose()
            assert max(abs(c - 1) for c in s) < 1e-3, f"{name}: {b.name} is scaled, which Roblox bones can't be"
            if q.w < 0: q = -q
            row.append([*(c * SCALE / POSITION_UNIT for c in p), *(c / ROTATION_UNIT for c in (q.x, q.y, q.z))])
        keys.append(row)
    keys = np.rint(np.array(keys)).astype(int)
    assert np.abs(keys).max() <= 32767
    # A channel that never leaves zero is left out.
    channels = [(b, c) for b in range(len(bones)) for c in range(6) if np.abs(keys[:, b, c]).max() > (2 if c < 3 else 16)]
    packed = np.array([[keys[f, b, c] for b, c in channels] for f in range(len(keys))], dtype="<i2").tobytes()
    listed = ", ".join(str(b * 6 + c) for b, c in channels)
    lines += [f"\t{name} = {{", f"\t\tseconds = {last / fps:.4f},", f"\t\tlooped = {str(looped).lower()},",
              f"\t\tframes = {len(keys)},", f"\t\tchannels = {{ {listed} }},",
              f'\t\tkeys = "{base64.b64encode(packed).decode()}",', "\t},"]
    print("CLIP", name, len(keys), "frames", len(channels), "channels", len(packed), "bytes")
names = ", ".join(f'"{b.name}"' for b in bones)
with open(CLIPS, "w", encoding="utf8", newline="\n") as f:
    f.write("\n".join([
        "--!strict", "-- Generated by art/kho-lon/export_roblox.py. Do not edit by hand.",
        "-- `keys` is base64 of little-endian int16, frame by frame, one value per channel.",
        "-- Channel n is value n % 6 (px, py, pz, rx, ry, rz) of bones[n // 6 + 1].", "",
        "return {", f"\tbones = {{ {names} }},", f"\tpositionUnit = 1 / {round(1 / POSITION_UNIT)},",
        f"\trotationUnit = 1 / {round(1 / ROTATION_UNIT)},", "\tclips = {", *("\t" + l for l in lines), "\t},", "}", ""]))
print("EXPORTED", len(me.vertices), "vertices", len(tris), "triangles", len(bones), "bones, scale", round(SCALE, 4))
