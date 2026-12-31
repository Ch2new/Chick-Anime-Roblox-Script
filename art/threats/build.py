"""Builds the threats (งู and ผีตานี) and the weapons for Roblox. Run from this folder:

    blender -b --factory-startup --python-exit-code 1 -P build.py

Writes threats.blend, and to out/ preview.png and a JSON file per model for pack_roblox.luau.

Every model is one mesh whose faces take their color from a cell of the palette below, through
their UVs. One unit is one stud. Blender (x, y, z), Z up, facing -Y, becomes Roblox (-x, z, y),
Y up, facing -Z. The origin is where the game puts the pivot.
"""
import json, math, os
import bmesh, bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
os.makedirs(OUT, exist_ok=True)

PALETTE = [  # name, sRGB; at most 32
    ("snake", (158, 170, 58)), ("snake_dark", (74, 84, 38)), ("belly", (244, 224, 130)),
    ("white", (255, 255, 255)), ("iris", (122, 66, 28)), ("pupil", (38, 22, 16)),
    ("blush", (244, 158, 124)), ("ghost", (196, 236, 208)), ("ghost_dark", (158, 214, 180)),
    ("mouth", (112, 38, 34)), ("tongue", (240, 120, 116)), ("leaf", (118, 196, 48)),
    ("leaf_dark", (72, 146, 34)), ("bark", (150, 96, 52)), ("bark_dark", (104, 62, 34)),
    ("wood", (222, 178, 118)), ("toy_blue", (54, 144, 232)), ("toy_orange", (255, 146, 40)),
    ("water", (138, 222, 250)), ("torch", (250, 196, 48)), ("torch_dark", (62, 60, 68)),
    ("lens", (255, 250, 214)),
]
INDEX = {name: i for i, (name, _) in enumerate(PALETTE)}


def linear(c):
    c /= 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


for ob in list(bpy.data.objects):
    bpy.data.objects.remove(ob)
materials = []
for name, rgb in PALETTE:
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*map(linear, rgb), 1)
    materials.append(m)


class Model:
    def __init__(self, name):
        self.name, self.bm = name, bmesh.new()

    def _paint(self, verts, color, matrix):
        """`color` is a palette name, or a function from a face's centre, before `matrix`, to one."""
        for f in {f for v in verts for f in v.link_faces}:
            f.smooth = True
            f.material_index = INDEX[color(f.calc_center_median()) if callable(color) else color]
        bmesh.ops.transform(self.bm, matrix=matrix, verts=verts)

    def ball(self, color, at, size, turn=(0, 0, 0), detail=(16, 10)):
        """An ellipsoid with radii `size`."""
        made = bmesh.ops.create_uvsphere(self.bm, u_segments=detail[0], v_segments=detail[1], radius=1)["verts"]
        turn = Matrix.Rotation(turn[2], 4, "Z") @ Matrix.Rotation(turn[1], 4, "Y") @ Matrix.Rotation(turn[0], 4, "X")
        self._paint(made, color, Matrix.Translation(at) @ turn @ Matrix.Diagonal((*size, 1)))

    def tube(self, color, points, radii, sides=10, squash=1):
        """A closed tube through `points`."""
        rings, points = [], [Vector(p) for p in points]
        for i, p in enumerate(points):
            along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            side = along.cross(Vector((0, 0, 1)) if abs(along.z) < 0.9 else Vector((0, 1, 0))).normalized()
            up = side.cross(along)
            rings.append([self.bm.verts.new(p + radii[i] * (side * math.cos(a) + up * math.sin(a) * squash))
                          for a in (2 * math.pi * s / sides for s in range(sides))])
        for a, b in zip(rings, rings[1:]):
            for s in range(sides):
                self.bm.faces.new((a[s], a[(s + 1) % sides], b[(s + 1) % sides], b[s]))
        self.bm.faces.new(rings[0][::-1]); self.bm.faces.new(rings[-1])
        self._paint([v for r in rings for v in r], color, Matrix())

    def box(self, color, at, size, bevel=0.06):
        made = bmesh.ops.create_cube(self.bm, size=1)["verts"]
        bmesh.ops.transform(self.bm, matrix=Matrix.Diagonal((*size, 1)), verts=made)
        edges = list({e for v in made for e in v.link_edges})
        result = bmesh.ops.bevel(self.bm, geom=edges, offset=bevel, segments=2, affect="EDGES", profile=0.5)
        verts = {v for f in result["faces"] for v in f.verts}
        verts |= {v for v in made if v.is_valid}
        self._paint(list(verts), color, Matrix.Translation(at))

    def eye(self, at, size, turn):
        """An eye facing -Y, before being turned around Z."""
        spin = Matrix.Rotation(turn, 3, "Z")
        at = Vector(at)
        part = lambda color, offset, s: self.ball(color, at + spin @ (Vector(offset) * size),
                                                  [c * size for c in s], (0, 0, turn), (14, 8))
        part("white", (0, 0, 0), (0.80, 0.34, 1.0))
        part("iris", (0, -0.16, -0.04), (0.64, 0.26, 0.82))
        part("pupil", (0, -0.26, -0.02), (0.42, 0.20, 0.58))
        part("white", (-0.2, -0.42, 0.32), (0.20, 0.08, 0.22))
        part("white", (0.2, -0.42, -0.26), (0.10, 0.06, 0.11))

    def finish(self):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me); self.bm.free()
        for m in materials:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


# ---- งู: a head and one piece of body, which the game repeats and shrinks towards the tail
def spots(p):
    if p.z < -0.35:
        return "belly"
    return "snake_dark" if p.z > 0 and abs(p.x) / 0.62 + abs(p.y) / 0.62 < 1 else "snake"

body = Model("SnakeBody")
body.ball(spots, (0, 0, 0), (0.62, 0.72, 0.55), detail=(20, 14))
body = body.finish()

head = Model("SnakeHead")
head.ball(lambda p: "snake_dark" if p.z > 0.55 and abs(p.x) / 0.5 + abs(p.y - 0.3) / 0.55 < 1 else "snake",
          (0, 0.05, 0.15), (1.0, 1.08, 0.82), detail=(28, 18))
head.ball("belly", (0, -0.28, -0.22), (0.84, 0.92, 0.5), detail=(24, 12))          # the chin
head.ball("snake", (0, -0.62, 0.05), (0.66, 0.6, 0.4), detail=(20, 12))            # the snout
for s in (-1, 1):
    head.eye((s * 0.5, -0.74, 0.42), 0.36, s * 0.42)
    head.ball("snake", (s * 0.5, -0.76, 0.70), (0.37, 0.27, 0.2), (0, s * -0.32, s * 0.42), (14, 8))  # a sly eyelid
    head.ball("blush", (s * 0.72, -0.76, 0.0), (0.18, 0.07, 0.11), (0, 0, s * 0.75), (12, 6))
    head.ball("snake_dark", (s * 0.15, -1.2, 0.14), (0.045, 0.03, 0.05), detail=(8, 6))
head.tube("pupil", [(x, -1.19 + 0.62 * x * x, -0.10 + 0.32 * x * x) for x in (-0.42, -0.28, -0.14, 0, 0.14, 0.28, 0.42)],
          [0.012, 0.03, 0.034, 0.034, 0.034, 0.03, 0.012], 6)                       # a smile
head.tube("tongue", [(0, -1.1, -0.16), (0, -1.4, -0.2), (0, -1.6, -0.16)], [0.05, 0.05, 0.04], 6, 0.5)
for s in (-1, 1):
    head.tube("tongue", [(0, -1.58, -0.165), (s * 0.12, -1.8, -0.08)], [0.04, 0.015], 6, 0.5)
head = head.finish()

# ---- ผีตานี: a banana ghost, with a leaf of the clump it lives in on its head
ghost = Model("Ghost")
SIDES, RINGS = 32, 18
rings = []
for r in range(RINGS + 1):
    t = (r / RINGS) ** 1.5                           # from the top of the head to the hem
    z = 3.4 - 3.4 * t
    dome = math.sqrt(max(0, 1 - (1 - min(1, t / 0.42)) ** 2))
    radius = 1.18 * dome + 0.34 * max(0, t - 0.55) ** 1.3
    ring = []
    for s in range(SIDES):
        a = 2 * math.pi * s / SIDES
        fold = max(0, t - 0.5) * 2
        k = radius * (1 + 0.09 * fold * math.cos(6 * a))
        trail = 0.9 * max(0, t - 0.6) ** 1.6         # the skirt drifts back
        ring.append(ghost.bm.verts.new((k * math.cos(a), k * math.sin(a) + trail,
                                        z + 0.16 * fold * fold * math.cos(6 * a))))
    rings.append(ring)
for a, b in zip(rings, rings[1:]):
    for s in range(SIDES):
        ghost.bm.faces.new((a[s], a[(s + 1) % SIDES], b[(s + 1) % SIDES], b[s]))
inside = ghost.bm.verts.new((0, 0.25, 0.9))
for s in range(SIDES):
    ghost.bm.faces.new((rings[-1][s], rings[-1][(s + 1) % SIDES], inside))
bmesh.ops.remove_doubles(ghost.bm, verts=rings[0], dist=0.001)
ghost._paint([v for v in ghost.bm.verts], "ghost", Matrix())
for s in (-1, 1):
    ghost.ball("ghost", (s * 1.22, -0.35, 1.72), (0.52, 0.34, 0.34), (0, s * -0.55, s * 0.35))       # arms, raised
    ghost.eye((s * 0.46, -1.06, 2.42), 0.40, s * 0.38)
    ghost.ball("blush", (s * 0.80, -0.98, 1.95), (0.19, 0.07, 0.11), (0, 0, s * 0.72), (12, 6))
    ghost.tube("iris", [(s * 0.28, -1.03, 2.93), (s * 0.44, -0.98, 3.0), (s * 0.6, -0.88, 2.96)], [0.02, 0.045, 0.02], 6)
ghost.ball("mouth", (0, -1.17, 1.92), (0.25, 0.1, 0.22), detail=(16, 10))
ghost.ball("tongue", (0, -1.23, 1.83), (0.15, 0.07, 0.10), detail=(12, 8))
ghost.tube("ghost_dark", [(0, 1.0, 0.45), (0.1, 1.5, 0.4), (0.3, 1.9, 0.62), (0.42, 1.95, 0.95), (0.34, 1.75, 1.05)],
           [0.5, 0.34, 0.24, 0.16, 0.05])                                           # a tail that curls up
STEPS = 10
for side in (-1, 1):                                                                # the leaf, a half at a time
    top = []
    for i in range(STEPS + 1):
        t = i / STEPS
        x, z = -1.15 + 2.5 * t, 3.12 + 0.42 * math.sin(math.pi * (t * 0.85 + 0.12)) - 0.25 * t * t
        w = 0.56 * math.sin(math.pi * min(1, t * 0.93 + 0.05)) ** 0.7 * (0.86 if i % 3 == 2 else 1)
        top.append((Vector((x, 0, z)), Vector((x - 0.12, side * w, z - 0.24 * w))))
    for lift, flip in ((0.03, False), (-0.03, True)):
        vs = [[ghost.bm.verts.new(p + Vector((0, 0, lift))) for p in pair] for pair in top]
        for a, b in zip(vs, vs[1:]):
            f = (a[0], a[1], b[1], b[0])
            ghost.bm.faces.new(f[::-1] if flip == (side > 0) else f)
        ghost._paint([v for pair in vs for v in pair], "leaf", Matrix())
ghost.tube("leaf_dark", [(-1.45, 0, 3.18)] + [(-1.15 + 2.5 * t, 0, 3.16 + 0.42 * math.sin(math.pi * (t * 0.85 + 0.12)) - 0.25 * t * t)
                                            for t in (0, 0.25, 0.5, 0.75, 1)], [0.08, 0.075, 0.07, 0.06, 0.04, 0.015], 6)
ghost = ghost.finish()

# ---- weapons: the origin is in the hand, and they point to -Y
stick = Model("Stick")
stick.tube(lambda p: "bark_dark" if int((p.y + 10) * 2.2) % 3 == 0 else "bark",
           [(0, 0.9, 0), (0.03, 0.3, 0.03), (0, -0.4, 0), (-0.05, -1.2, 0.05), (0.03, -2.0, 0.03), (0.02, -2.9, 0.1)],
           [0.17, 0.16, 0.16, 0.18, 0.19, 0.22], 9)
stick.ball("wood", (0.02, -2.91, 0.1), (0.2, 0.05, 0.2), detail=(12, 6))
stick.tube("bark", [(0, -1.7, 0.1), (0.12, -2.0, 0.42)], [0.11, 0.08], 8)
stick.ball("wood", (0.125, -2.01, 0.43), (0.08, 0.05, 0.05), (0.8, 0, 0), (8, 6))
stick = stick.finish()

gun = Model("WaterGun")
gun.box("toy_blue", (0, -0.55, 0.42), (0.42, 1.5, 0.46), 0.12)
gun.box("toy_orange", (0, 0.0, -0.08), (0.32, 0.4, 0.78), 0.1)
gun.box("toy_orange", (0, -0.38, 0.06), (0.1, 0.12, 0.26), 0.03)
gun.tube("toy_orange", [(0, -1.25, 0.45), (0, -1.6, 0.45), (0, -1.66, 0.45), (0, -1.85, 0.45)], [0.17, 0.13, 0.19, 0.17], 12)
gun.ball("water", (0, -0.3, 0.88), (0.3, 0.56, 0.3))
gun.tube("toy_orange", [(0, 0.2, 0.9), (0, 0.36, 0.9)], [0.13, 0.13], 10)
gun = gun.finish()

torch = Model("Flashlight")
torch.tube(lambda p: "torch_dark" if -0.35 < p.y < 0.3 and int((p.y + 5) * 12) % 2 else "torch",
           [(0, 0.55 - 0.1 * i, 0) for i in range(12)], [0.2] * 12, 14)
torch.tube("torch", [(0, -0.5, 0), (0, -0.75, 0), (0, -1.05, 0)], [0.2, 0.34, 0.36], 16)
torch.tube("torch_dark", [(0, -1.0, 0), (0, -1.12, 0)], [0.39, 0.39], 16)
torch.ball("lens", (0, -1.11, 0), (0.33, 0.07, 0.33), detail=(16, 6))
torch.box("torch_dark", (0, -0.3, 0.2), (0.12, 0.24, 0.1), 0.03)
torch = torch.finish()

# ---- export
AXES = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))
CELLS = 8                                            # the palette image is 8 by 4 cells

def export(ob):
    me = ob.data
    me.calc_loop_triangles()
    normals, ids = [], {}
    def normal(loop):
        key = tuple(round(c, 3) for c in AXES @ me.corner_normals[loop].vector)
        if key not in ids:
            normals.append(key); ids[key] = len(normals)
        return ids[key]
    tris = me.loop_triangles
    data = dict(vertices=[[round(c, 4) for c in AXES @ v.co] for v in me.vertices], normals=normals,
                faces=[[v + 1 for v in t.vertices] for t in tris],
                faceNormals=[[normal(l) for l in t.loops] for t in tris],
                colors=[t.material_index + 1 for t in tris],
                uvs=[[(i % CELLS + 0.5) / CELLS, (i // CELLS + 0.5) / 4] for i in range(len(PALETTE))])
    with open(os.path.join(OUT, f"{ob.name}.json"), "w", newline="\n") as f:
        json.dump(data, f, separators=(",", ":"))
    print(ob.name, len(tris), "triangles")

models = [head, body, ghost, stick, gun, torch]
for ob in models:
    export(ob)
with open(os.path.join(OUT, "palette.json"), "w", newline="\n") as f:
    json.dump([rgb for _, rgb in PALETTE], f)

# ---- a preview
for ob, x, z in ((head, -3.4, 0.9), (body, -5.6, 0.6), (ghost, 0, 0), (stick, 2.6, 1), (gun, 4.1, 1), (torch, 5.6, 1)):
    ob.location = (x, 0, z)
    if ob in (stick, gun, torch):
        ob.rotation_euler = (0, 0, math.radians(60))
scene = bpy.context.scene
camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(camera)
scene.camera = camera
camera.location = (2, -19, 6)
camera.rotation_euler = (Vector((0, 0, 1.5)) - camera.location).to_track_quat("-Z", "Y").to_euler()
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "MATERIAL"
scene.render.resolution_x, scene.render.resolution_y = 1400, 620
scene.render.filepath = os.path.join(OUT, "preview.png")
bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "threats.blend"))
