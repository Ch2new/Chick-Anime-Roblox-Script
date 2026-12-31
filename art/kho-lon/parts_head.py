"""Kho Lon's head and face. See SPEC.md. The eye and the mouth plug are surfaces of revolution about the
X axis through their pivot, so the lid and jaw can rotate about X without anything poking through."""
from common import *

EYE_PIVOT_L = (0.215, -0.518, 1.60)   # right eye: negate x
LID_CLOSE_DEG = 97.0                  # signed rotation about +X, rest -> closed (both lids)
LID_OPEN_DEG = -9.0                   # rest -> wide awake
JAW_PIVOT = (0.0, -0.60, 1.46)
JAW_OPEN_DEG = 25.0                   # signed rotation about +X, rest -> open

# Everything below is modelled 0.20 higher than it ends up; build() drops it onto the body.
HEAD_DROP = 0.20
EYE_C = (EYE_PIVOT_L[0], EYE_PIVOT_L[1], EYE_PIVOT_L[2] + HEAD_DROP)
JAW_C = (JAW_PIVOT[0], JAW_PIVOT[1], JAW_PIVOT[2] + HEAD_DROP)
EYE_RX, EYE_R = 0.135, 0.165          # half width along X, radius around X
LID_GAP, LID_THICK = 0.008, 0.009
HEAD_C, HEAD_R = Vector((0, -0.26, 1.78)), Vector((0.47, 0.44, 0.42))
LID_COL = mix(PAL["brown"], PAL["brown_light"], 0.10)
LASH = hexcol("#3A1C12")


# ---------------------------------------------------------------- mesh helpers
def grid_faces(bm, rows, close=True):
    """Bridge successive vertex rows. A row of one vertex is a pole."""
    for a, b in zip(rows, rows[1:]):
        n = max(len(a), len(b))
        for i in range(n if close else n - 1):
            j = (i + 1) % n
            vs = [a[i % len(a)], a[j % len(a)], b[j % len(b)], b[i % len(b)]]
            vs = [v for k, v in enumerate(vs) if v not in vs[:k]]
            if len(vs) > 2: bm.faces.new(vs)

def finish(name, bm, mat, fn):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces)
    ob = new_object(name, bm); paint(ob, fn); assign(ob, mat); return ob

def tube(bm, pts, radii, seg=5):
    rows = [[bm.verts.new(pts[0])]]
    for i in range(1, len(pts) - 1):
        t = (pts[i + 1] - pts[i - 1]).normalized()
        u = t.cross(Vector((0, 0, 1)) if abs(t.z) < .9 else Vector((0, 1, 0))).normalized(); v = t.cross(u)
        rows.append([bm.verts.new(pts[i] + (u * math.cos(a) + v * math.sin(a)) * radii[i])
                     for a in (2 * math.pi * k / seg for k in range(seg))])
    rows.append([bm.verts.new(pts[-1])]); grid_faces(bm, rows)


# ---------------------------------------------------------------- head
def head_point(d):
    """Unit direction -> sculpted head surface."""
    p = Vector((d.x * HEAD_R.x, d.y * HEAD_R.y, d.z * HEAD_R.z))
    ax = abs(d.x)
    def bump(c, width): return math.exp(-(Vector((ax, d.y, d.z)) - Vector(c).normalized()).length_squared / width ** 2)
    p += d * 0.050 * bump((.72, -.60, -.42), .42)          # full cheeks
    p += d * 0.022 * bump((.40, -.85, .62), .36)           # soft brow above the lids
    if d.z < 0: p.z *= 1 - .10 * smooth(.5, 1, -d.z)       # flatter base over the neck
    return HEAD_C + p

def eye_e(q):
    """Front-view distance from the eye centre; 1 is the rim of the socket."""
    dz = q.z - EYE_C[2]                              # below: cheeks push the lower rim up
    return math.hypot((abs(q.x) - EYE_C[0]) / EYE_RX, dz / (EYE_R * (1 if dz > 0 else .82)))

def sink(q):
    """Ease the skin back towards the eye around the socket, more on the outer side so the lash stays visible when shut."""
    k = .22 + .16 * smooth(.02, .12, abs(q.x) - EYE_C[0])
    if q.z > EYE_C[2]: k *= 1 - .75 * smooth(0, .10, q.z - EYE_C[2])   # fuller brow: shut lids bulge less
    if q.y < -.3: q.y += max(0, EYE_C[1] + .03 - q.y) * k * (1 - smooth(.95, 1.5, eye_e(q)))
    return q

def head_at(x, z):
    """Head surface at a front-view position."""
    a, b = x, z
    for _ in range(12):
        u, w = a / HEAD_R.x, (b - HEAD_C.z) / HEAD_R.z
        q = head_point(Vector((u, -math.sqrt(max(.01, 1 - u * u - w * w)), w)).normalized())
        a += (x - q.x) * .8; b += (z - q.z) * .8
    return Vector((x, q.y, z))

def add_socket(bm, s):
    """Replace the head mesh around one eye by rings that follow the eye outline."""
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x * s > 0 and v.co.y < -.3 and eye_e(v.co) < 1.22], context='VERTS')
    loop = [e for e in bm.edges if e.is_boundary]; n = 24; rows = []
    for e in (1.10, 1.0, .93):
        row = []
        for k in range(n):
            a = 2 * math.pi * k / n; h = EYE_R * (1 if math.sin(a) > 0 else .82)
            q = sink(head_at(EYE_C[0] + EYE_RX * e * math.cos(a), EYE_C[2] + h * e * math.sin(a)))
            if e < 1: q.y = EYE_C[1] + .03
            row.append(bm.verts.new((q.x * s, q.y, q.z)))
        rows.append(row)
    grid_faces(bm, rows); bm.faces.new(rows[-1])
    ring = [bm.edges.get((rows[0][k], rows[0][(k + 1) % n])) for k in range(n)]
    bmesh.ops.bridge_loops(bm, edges=loop + ring)

def head_col(co, n, i):
    c = mix(PAL["brown"], PAL["brown_light"], .75 * smooth(1.98, 1.55, co.z) * smooth(-.15, -.5, co.y))
    c = mix(c, PAL["brown_dark"], .22 * smooth(1.95, 2.2, co.z))
    b = math.hypot((abs(co.x) - .345) / .125, (co.z - 1.635) / .085)
    return mix(c, PAL["blush"], .95 * smooth(1.25, .2, b) * smooth(-.25, -.42, co.y))

def feather(root, down, out, L, W, T, curl, base=None, tip=PAL["cream"], tint=.8):
    """Plump petal: root, growth direction, outward normal. Returns mesh object with cream-tipped colour."""
    down = down.normalized(); out = (out - down * out.dot(down)).normalized(); side = down.cross(out)
    bm = bmesh.new(); seg = 6; rows = []; ts = (0, .35, .66, .86, .96, 1.0); lay = {}
    for t in ts:
        w = W * (.55 + .45 * smooth(0, .6, t)) * math.sqrt(max(0, 1 - max(0, (t - .55) / .45) ** 2)) if 0 < t < 1 else 0
        h = T * math.sin(math.pi * min(1, .12 + .88 * t)) ** .6 if 0 < t < 1 else 0
        c = root + down * L * t + out * curl * t * t
        n = 1 if w == 0 else seg
        rows.append([bm.verts.new(c + side * w * math.cos(2 * math.pi * k / seg) + out * h * math.sin(2 * math.pi * k / seg))
                     for k in range(n)])
        for v in rows[-1]: lay[v] = t
    grid_faces(bm, rows); bm.verts.index_update(); tt = {v.index: t for v, t in lay.items()}
    base = base or mix(PAL["brown"], PAL["brown_light"], .55)
    return finish("f", bm, "Feather", lambda co, nn, i: mix(base, tip, tint * smooth(.35, 1, tt[i])))

def build_head():
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=2)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=12, use_grid_fill=True)
    for v in bm.verts:
        d = Vector([math.tan(c * math.pi / 4) for c in v.co]).normalized()
        d = (d + Vector((0, -.28, 0))).normalized()     # denser mesh on the face
        v.co = sink(head_point(d))
    for s in (1, -1): add_socket(bm, s)
    obs = [finish("KL_Head", bm, "Feather", head_col)]
    for s in (1, -1):                                      # small raised brows keep the look kind
        r = HEAD_R; pts = []
        for t in range(6):
            u = t / 5; x = .150 + .125 * u; z = 2.045 + .034 * math.sin(math.pi * u) - .010 * u
            d = Vector((x / r.x, 0, (z - HEAD_C.z) / r.z)); d.y = -math.sqrt(1 - d.x ** 2 - d.z ** 2)
            pts.append(head_point(d)); pts[-1].x *= s
        bm = bmesh.new(); tube(bm, pts, [0, .010, .013, .012, .009, 0]); obs.append(finish("b", bm, "Feather", lambda *_: mix(PAL["brown_dark"], PAL["brown"], .2)))
    for el, azs in ((-28, (-66, -22, 22, 66)), (-4, (-44, 0, 44)), (20, (-66, -22, 22, 66)), (44, (-44, 0, 44))):   # scallops down the nape, wrapped onto the skull
        for az in azs:
            f = feather(Vector(), Vector((0, 0, -1)), Vector((0, 1, 0)), .36, .190, .022, 0, PAL["brown"], PAL["brown_light"], .9)
            for v in f.data.vertices:
                x, h, t = v.co.x, v.co.y, -v.co.z / .36
                e = math.radians(el) - .36 * t / HEAD_R.z; a = math.radians(az) + x / (HEAD_R.x * max(.6, math.cos(e)))
                d = Vector((math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e)))
                v.co = head_point(d) + d * (h + (-.060 + .080 * t if abs(az) == 66 else -.045 + .064 * t))   # roots sink deep
                f.data.attributes["Col"].data[v.index].color = mix(head_col(v.co, None, 0), PAL["brown_light"], .9 * smooth(.62, 1, t))   # and match the skull
            obs.append(f)
    return join("KL_Head", obs)


# ---------------------------------------------------------------- eyes and lids
def eye_pt(s, phi, th, grow=0.0):
    """phi: across the eye, + is outer. th: elevation around the X axis, 0 is forward."""
    c = Vector(EYE_C); c.x *= s; r = (EYE_R + grow) * math.cos(phi)
    return c + Vector((s * (EYE_RX + grow) * math.sin(phi), -r * math.cos(th), r * math.sin(th)))

def on_eye(s, x, z, grow=0.0):
    """Front-view offset from the eye centre in units of its radii -> surface point (x is in world direction)."""
    c = Vector(EYE_C); c.x *= s; y = math.sqrt(max(0, 1 - x * x - z * z))
    return c + Vector((x * (EYE_RX + grow), -y * (EYE_R + grow), z * (EYE_R + grow)))

def build_eye(s, name):
    seg = 24; bm = bmesh.new(); rs = [0, .30, .50, .535, .70, .79, .83, 1.0]
    rows = [[bm.verts.new(on_eye(s, r * math.cos(a), r * math.sin(a)))
             for a in ([2 * math.pi * k / seg for k in range(seg)] if r else [0])] for r in rs]
    c = Vector(EYE_C); c.x *= s
    rows.append([bm.verts.new(c + Vector((.8 * EYE_RX * math.cos(a), .6 * EYE_R, .8 * EYE_R * math.sin(a))))
                 for a in (2 * math.pi * k / seg for k in range(seg))])
    rows.append([bm.verts.new(c + Vector((0, EYE_R, 0)))])
    grid_faces(bm, rows)
    hot, warm, dark = hexcol("#F0922F"), hexcol("#5E2A14"), PAL["eye"]
    def col(co, n, i):
        x, z = (co.x - c.x) / EYE_RX, (co.z - c.z) / EYE_R; r = math.hypot(x, z)
        iris = mix(mix(warm, dark, smooth(-.1, .5, z)), hot, smooth(.05, -.75, z))
        k = mix(dark, iris, smooth(.505, .53, r))
        return mix(k, dark, smooth(.795, .825, r))
    obs = [finish(name, bm, "Eye", col)]
    for hx, hz, hr in ((-.27, .06, .24), (.30, -.42, .115)):   # highlights sit on the same side on both eyes
        bm = bmesh.new(); m = 16 if hr > .2 else 10; rows = [[bm.verts.new(on_eye(s, hx, hz, .0055))]]
        for f, g in ((.60, .0055), (1.0, .0030), (1.0, -.004)):
            rows.append([bm.verts.new(on_eye(s, hx + hr * f * math.cos(a), hz + hr * f * .95 * math.sin(a), g))
                         for a in (2 * math.pi * k / m for k in range(m))])
        rows.append([bm.verts.new(on_eye(s, hx, hz, -.006))]); grid_faces(bm, rows)
        obs.append(finish("h", bm, "Eye", lambda *_: PAL["white"]))
    return join(name, obs)

def lid_edge(phi):
    """Elevation of the lid's free edge: a relaxed, nearly level arc; drooping outer corners read as sad."""
    u = math.sin(phi)
    return math.radians(44 + 4 * u - 7 * u * u)

def build_lid(s, name):
    m, k = 12, 6; bm = bmesh.new(); back = math.radians(190)
    phis = [math.pi * (i / m - .5) for i in range(m + 1)]
    def shell(g):
        rows = []
        for ph in phis:
            pole = abs(abs(ph) - math.pi / 2) < 1e-6; e = lid_edge(ph)
            rows.append([bm.verts.new(eye_pt(s, ph, e + (back - e) * (j / k) ** 1.25, g)) for j in range(1 if pole else k + 1)])
        grid_faces(bm, rows, close=False); return rows
    o, i = shell(LID_GAP + LID_THICK), shell(LID_GAP)
    for e in (0, -1):
        for a in range(m):
            vs = [o[a][e], o[a + 1][e], i[a + 1][e], i[a][e]]; bm.faces.new(vs)
    c = Vector(EYE_C)
    def col(co, n, idx): return mix(LID_COL, PAL["brown"], .6 * smooth(1.86, 1.96, co.z))
    obs = [finish(name, bm, "Feather", col)]
    g = LID_GAP + LID_THICK * .6                            # lash line, thicker outwards, ends in a flick
    ph = [math.radians(-72 + 136 * t / 8) for t in range(9)]
    pts = [eye_pt(s, p, lid_edge(p), g) for p in ph]; rad = [.007 + .008 * t / 8 for t in range(9)]
    end = pts[-1]
    pts += [end + Vector((s * .016, .006, .012)), end + Vector((s * .034, .014, .038))]; rad += [.011, 0]
    bm = bmesh.new(); tube(bm, pts, rad); obs.append(finish("l", bm, "Feather", lambda *_: LASH))
    return join(name, obs)


# ---------------------------------------------------------------- beak
def sph(seg, rings):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1)
    bmesh.ops.rotate(bm, matrix=Matrix.Rotation(math.pi / 2, 3, 'X'), verts=bm.verts); return bm

def seam(x, f):
    """Height of the mouth line. x: sideways metres, f: 0 at the base, 1 at the tip. Corners turn up: a smile."""
    return 1.668 + 5.5 * x * x - .012 * f

def beak_y(t): return -.655 - .185 * t                      # t in -1..1 along the beak

def build_beak():
    bm = sph(16, 10)
    for v in bm.verts:
        x, t, z = v.co.x, -v.co.y, v.co.z; f = max(0, t)
        X = x * .110 * (1 - .12 * f)
        top = z > 0
        v.co = Vector((X, beak_y(t), seam(X * (1 - .45 * max(0, z)), f) + (z * .112 * (1 - .38 * x * x) * (1 - .15 * f) if top else z * .012) - .020 * f ** 3))
    def ucol(co, n, i):
        if n.z < -.75: return PAL["mouth"]
        return mix(PAL["beak"], hexcol("#FFD467"), smooth(1.70, 1.76, co.z))
    up = finish("KL_BeakUpper", bm, "Beak", ucol)

    bm = sph(16, 10); inner = set()
    for v in bm.verts:
        x, t, z = v.co.x, -v.co.y, v.co.z; f = max(0, t)
        X = x * .102 * (1 - .10 * f); r = math.hypot(x, t)
        if z > .3: inner.add(v.index)
        zz = z * .062 if z <= 0 else -.020 * (1 - r * r) * smooth(0, .4, z)
        v.co = Vector((X, -.655 - .160 * t, seam(X, f) - .012 + zz - .016 * f ** 3))
    low = finish("KL_BeakLower", bm, "Beak", lambda co, n, i: PAL["mouth"] if i in inner else
                 mix(PAL["beak_dark"], PAL["beak"], smooth(1.60, 1.66, co.z)))
    plug = ellipsoid("p", JAW_C, (.082, .108, .108), 10, 7); paint(plug, lambda *_: PAL["mouth"]); assign(plug, "Beak")
    tongue = ellipsoid("t", (0, -.715, 1.652), (.048, .072, .012), 10, 6)
    paint(tongue, lambda *_: PAL["tongue"]); assign(tongue, "Beak")
    return [up, join("KL_BeakLower", [low, plug, tongue])]


# ---------------------------------------------------------------- comb and wattle
def blobs(name, parts, target, colour, voxel=.012, rounds=6):
    """Fuse ellipsoids (centre, radii, tilt about X) into one soft closed surface of about `target` tris."""
    obs = []
    for c, r, tilt in parts:
        o = ellipsoid("b", (0, 0, 0), r, 24, 16)
        o.data.transform(Matrix.Translation(c) @ Matrix.Rotation(math.radians(tilt), 4, 'X')); obs.append(o)
    ob = join(name, obs)
    m = ob.modifiers.new("r", "REMESH"); m.mode = "VOXEL"; m.voxel_size = voxel
    m = ob.modifiers.new("s", "SMOOTH"); m.factor = .5; m.iterations = rounds
    apply_mods(ob)
    m = ob.modifiers.new("d", "DECIMATE"); m.ratio = target / tris([ob]); m.use_symmetry = True; m.symmetry_axis = "X"
    apply_mods(ob)
    for p in ob.data.polygons: p.use_smooth = True
    paint(ob, colour); assign(ob, "Comb"); return ob

def build_comb():
    c = lambda co, n, i: mix(PAL["comb_dark"], mix(PAL["comb"], hexcol("#FF7A66"), smooth(2.30, 2.46, co.z) * .6), smooth(2.10, 2.26, co.z))
    return blobs("KL_Comb", [((0, -.25, 2.165), (.080, .24, .065), 0),
        ((0, -.430, 2.235), (.080, .098, .102), 24), ((0, -.255, 2.29), (.092, .118, .135), 4),
        ((0, -.075, 2.225), (.076, .098, .104), -28)], 394, c)

def build_wattle():
    c = lambda co, n, i: mix(PAL["comb"], PAL["comb_dark"], .55 * smooth(1.55, 1.61, co.z))
    return blobs("KL_Wattle", [((s * .040, -.655, 1.535), (.044, .036, .062), 0) for s in (1, -1)]
                 + [((0, -.640, 1.585), (.045, .035, .035), 0)], 212, c, .009, 3)


def build():
    out = [build_head()]
    for s, n in ((1, "L"), (-1, "R")): out += [build_eye(s, "KL_Eye_" + n), build_lid(s, "KL_Lid_" + n)]
    out += build_beak() + [build_comb(), build_wattle()]
    for o in out: o.data.transform(Matrix.Translation((0, 0, -HEAD_DROP)))
    return out
