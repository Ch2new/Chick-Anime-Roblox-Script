"""Body, bare neck, wings and tail. See SPEC.md. Colour is written while the geometry is built."""
from common import *

HONEY = hexcol("#F2BC68"); HONEY_LT = hexcol("#FFE2A6"); HONEY_DK = hexcol("#C68438")
RUST = hexcol("#B5632B"); RUST_DK = hexcol("#8A451F"); RUST_LT = hexcol("#DE9A55"); CAPE = hexcol("#AF6029")
COCOA = hexcol("#7A4223"); COCOA_DK = hexcol("#4E2814"); COCOA_LT = hexcol("#B5713F")
BELLY = hexcol("#FFD893"); BELLY_DK = hexcol("#DB9A52")

SHOULDER = Vector((.58, -.05, .92)); TAIL = Vector((0, .62, .95))
Z0, ZR = .710, .520                                   # body centre and half height

# ---------------------------------------------------------------- body surface
def surf(az, t):
    """az: 0 = front (-Y), +90deg = character's left (+X). t: 0 = bottom, pi = top."""
    c, s = math.cos(t), math.sin(t)
    z = Z0 - ZR * c
    r = s ** 1.04 * (1 + .22 * c) * (1 + .24 * smooth(-.35, -.85, c))    # egg with a broad top that seats the head
    front, side = math.cos(az), math.sin(az)
    up = smooth(.62, 1.2, z)
    x = .68 * r * side
    y = .05 - .70 * r * front - .24 * up
    y -= .05 * max(0, front) ** 2 * math.exp(-((z - .78) / .22) ** 2)          # full chest
    y += .09 * max(0, -front) ** 4 * math.exp(-((z - .95) / .19) ** 2)         # rump lifts to the tail
    return Vector((x, y, z))

def normal(fn, az, t, e=.004):
    n = (fn(az + e, t) - fn(az - e, t)).cross(fn(az, t + e) - fn(az, t - e))
    return n.normalized()

def t_at(z): return math.acos(max(-1, min(1, (Z0 - z) / ZR)))

def lathe(bm, col, fn, seg, rings, paint_fn, ts=None):
    """Closed tube of fn(az, t in 0..pi), rings evenly spaced or at ts; the ends collapse to single verts."""
    mean = lambda t: sum((fn(2 * math.pi * i / 8, t) for i in range(8)), Vector()) / 8
    bot, top = bm.verts.new(mean(0)), bm.verts.new(mean(math.pi))
    rows = [[bm.verts.new(fn(2 * math.pi * i / seg, t)) for i in range(seg)]
            for t in ts or [math.pi * j / rings for j in range(1, rings)]]
    fs = []
    for i in range(seg):
        k = (i + 1) % seg
        fs += [bm.faces.new((bot, rows[0][k], rows[0][i])), bm.faces.new((top, rows[-1][i], rows[-1][k]))]
        for a, b in zip(rows, rows[1:]): fs.append(bm.faces.new((a[i], a[k], b[k], b[i])))
    for v in [bot, top] + [v for r in rows for v in r]: v[col] = paint_fn(v.co)
    bmesh.ops.recalc_face_normals(bm, faces=fs)

# ---------------------------------------------------------------- feathers
def coat(bm, col, fn, t_start, L, n, T, depth, cols, phase=0., per=8, root_h=-.02, puff=.42, trim=False, dome_at=None):
    """One row of n fused scallop feathers round the body: a thick skirt whose hem is lobed.
    dome_at = point that closes the top of the row (used where a row starts at a pole).
    Starts at t_start(az), runs L(az) along fn(az, t) toward t = 0. cols = (root, middle, tip)."""
    U = [-math.cos(math.pi * j / per) for j in range(per)]
    # (fraction of length, fraction of thickness)
    PROF = [(0, None), (.34, puff), (.72, 1.0), (.93, .84), (1.0, .38), (.95, -.35)]
    if trim: PROF.pop(2)
    root, mid, tip = cols
    columns = []
    for i in range(n):
        for u in U:
            az = 2 * math.pi * (i + phase + .5 + u / 2) / n
            az = (az + math.pi) % (2 * math.pi) - math.pi
            dome = math.sqrt(max(0, 1 - u * u))
            l = L(az) * (1 - depth + depth * dome); tt = t_start(az)
            # walk down the surface, sampling arc length
            pts = [(0., tt)]; q = fn(az, tt); s = 0
            while s < l * 1.02 and tt > .05:
                tt -= .02; w = fn(az, tt); s += (w - q).length; q = w; pts.append((s, tt))
            def at(d):
                for (s0, a), (s1, b) in zip(pts, pts[1:]):
                    if d <= s1: return a + (b - a) * (d - s0) / (s1 - s0)
                return pts[-1][1]
            vs = []
            for k, h in PROF:
                t = at(l * k)
                ridge = 1 - (1 - dome) * .62 * smooth(.1, .7, k)     # valley between feathers
                hh = root_h if h is None else T * h * (ridge if h > 0 else 1)
                v = bm.verts.new(fn(az, t) + normal(fn, az, t) * hh)
                c = mix(root, mid, smooth(0, .42, k)); c = mix(c, tip, smooth(.55, 1, k) * (.45 + .55 * dome))
                c = mix(c, root, .55 * (1 - dome) * smooth(.2, .6, k))
                if h is not None and h < 0: c = root
                v[col] = c; vs.append(v)
            columns.append(vs)
    fs = []
    for a, b in zip(columns, columns[1:] + columns[:1]):
        for j in range(len(PROF)):
            if dome_at and j == len(PROF) - 1: continue
            m = (j + 1) % len(PROF); fs.append(bm.faces.new((a[j], a[m], b[m], b[j])))
    if dome_at:
        for idx, off in ((0, 0), (-1, .035)):
            p = bm.verts.new(dome_at[0] - dome_at[1] * off); p[col] = root
            fs += [bm.faces.new((a[idx], b[idx], p)) for a, b in zip(columns, columns[1:] + columns[:1])]
    bmesh.ops.recalc_face_normals(bm, faces=fs)

def feather(bm, col, P, U, N, L, W, T, cols, seg=14, root_w=.5, curl=0., cup=0., flat=.7):
    """Plump closed paddle from P along U, facing N, rounded tip. curl bends the tip toward N."""
    U = U.normalized(); N = (N - U * N.dot(U)).normalized(); A = U.cross(N)
    root, mid, tip = cols; cv = L * .60
    place = lambda a, v, h: P + U * v + A * a + N * (h + curl * (v / L) ** 2 - cup * a * a)
    def outline(i):
        s = 2 * i / seg - 1                              # 0 = tip, more points near the tip
        th = math.pi * math.copysign(abs(s) ** 1.35, s)
        k = .5 + .5 * math.cos(th)
        return L * k, W * math.sin(th) * (root_w + (1 - root_w) * smooth(0, .7, k))
    def shade(v, rho):
        k = v / L; c = mix(root, mid, smooth(.1, .6, k))
        return mix(c, tip, smooth(.62, 1.0, k) * (.35 + .65 * rho))
    def ring(rho, h):
        out = []
        for i in range(seg):
            v, a = outline(i); v, a = cv + (v - cv) * rho, a * rho
            x = bm.verts.new(place(a, v, h * T)); x[col] = shade(v, rho); out.append(x)
        return out
    def cap(h):
        x = bm.verts.new(place(0, cv, h * T)); x[col] = shade(cv, 0); return x
    ct, rs, cb = cap(1), [ring(.84, .74), ring(1, .05), ring(.84, -flat * .70)], cap(-flat)
    fs = []
    for i in range(seg):
        k = (i + 1) % seg
        fs += [bm.faces.new((ct, rs[0][i], rs[0][k])), bm.faces.new((cb, rs[-1][k], rs[-1][i]))]
        for a, b in zip(rs, rs[1:]): fs.append(bm.faces.new((a[i], b[i], b[k], a[k])))
    bmesh.ops.recalc_face_normals(bm, faces=fs)

# ---------------------------------------------------------------- parts
def make_body():
    bm = bmesh.new(); col = bm.verts.layers.float_color.new("Col")
    def base(c):
        k = mix(BELLY, BELLY_DK, smooth(-.1, .7, c.y) * .6)
        k = mix(k, BELLY_DK, smooth(.36, .50, c.z))
        return mix(mix(k, RUST_DK, smooth(.50, .60, c.z)), HONEY, smooth(1.08, 1.14, c.z))
    lathe(bm, col, surf, 26, 0, base, (.15, .32, .49, .66, .83, 1.01, 1.25, 1.7, 2.15, 2.6))   # dense where the belly is bare
    back = lambda az: .5 - .5 * math.cos(az)             # 0 front .. 1 back
    at = lambda z: lambda a: t_at(z(a))
    coat(bm, col, surf, at(lambda a: .80 + .09 * back(a)), lambda a: .33 + .17 * back(a), 10, .030, .38, (hexcol("#9C5227"), RUST, hexcol("#E8AE68")))
    coat(bm, col, surf, at(lambda a: 1.0 + .08 * back(a)), lambda a: .36 + .20 * back(a) - .26 * smooth(.974, .984, back(a)), 10, .042, .38, (RUST_DK, RUST, RUST_LT), .5)
    # ruff: a wide low collar round the seated head. It dips at the chin, where the pink roll shows,
    # and rises to the head at the sides and back.
    def seat(az, t):
        q = surf(az, t)
        return q + Vector((0, 0, (.020 + .035 * smooth(.95, .1, math.cos(az))) * smooth(1.02, 1.15, q.z)))
    coat(bm, col, seat, at(lambda a: 1.13), lambda a: .37 - .07 * back(a), 10, .052, .36, (HONEY_DK, HONEY, HONEY_LT), per=9)
    coat(bm, col, seat, at(lambda a: 1.195), lambda a: .33 - .03 * back(a), 10, .064, .32, (HONEY, HONEY, HONEY_LT), .5, per=9, root_h=.035, puff=.90)
    ob = new_object("KL_Body", bm); assign(ob, "Feather"); return ob

def make_neck():
    """Plug from inside the body to inside the head. At rest only its fat roll shows, between chin and ruff."""
    bm = bmesh.new(); col = bm.verts.layers.float_color.new("Col")
    z0, dz = .95, .45
    roll = lambda z: math.exp(-((z - 1.225) / .040) ** 2)
    def f(az, t):
        z = z0 + dz * t / math.pi
        r = .235 + (.085 + .020 * math.cos(az)) * roll(z)
        r *= min(1, math.sin(t) * 3) ** .5 if 0 < t < math.pi else 0
        return Vector((r * math.sin(az), -.20 - .05 * smooth(1.0, 1.2, z) - r * math.cos(az), z))
    def p(c):
        k = mix(PAL["pink"], hexcol("#FAAFA8"), roll(c.z))
        return mix(k, PAL["pink_dark"], smooth(1.17, 1.12, c.z) * .7)
    zs = (.99, 1.06, 1.11, 1.14, 1.165, 1.19, 1.215, 1.24, 1.265, 1.30, 1.36)
    lathe(bm, col, f, 24, 0, p, [math.pi * (z - z0) / dz for z in zs])
    ob = new_object("KL_Neck", bm); assign(ob, "Skin"); return ob

def make_wing():
    bm = bmesh.new(); col = bm.verts.layers.float_color.new("Col")
    U = Vector((.09, .50, -.25)).normalized(); N = Vector((1, .0, .16)); N = (N - U * N.dot(U)).normalized()
    V = N.cross(U); V = V if V.z > 0 else -V            # toward the upper edge
    O = SHOULDER
    # mitten: a flattened drop from the wing end (t = 0) to the shoulder (t = pi). Its round end is
    # centred on the joint and sunk into the body, so it can swing without opening a gap.
    def mitten(az, t):
        # spread the angles so lobes come out equally wide across the flat face
        h = math.pi * math.floor(az / math.pi); q = (az - h) / math.pi
        az = h + .4 * math.pi * q + .6 * math.acos(max(-1, min(1, 1 - 2 * q)))
        k = .5 + .5 * math.cos(t); r = math.sin(t) ** .9
        n = -math.sin(az)
        return O + U * (-.20 + .64 * k) + V * (.225 * r * math.cos(az) - .08) + N * (.04 + (.085 if n > 0 else .10) * r * n)
    lathe(bm, col, mitten, 14, 8, lambda c: CAPE)
    edge = lambda a: 1 - .30 * abs(math.cos(a)) ** 3        # shorter along the rim, so the wing end is round
    coat(bm, col, mitten, lambda a: 1.75, lambda a: .31 * edge(a), 8, .036, .40, (COCOA, hexcol("#9A5228"), RUST_LT), per=8, trim=True)
    coat(bm, col, mitten, lambda a: 2.86, lambda a: .38 * edge(a), 6, .042, .36, (CAPE, CAPE, HONEY), per=9, root_h=.020, puff=.70, trim=True, dome_at=(O + U * -.222 + V * -.08 + N * .04, -U))
    for i, (u, v, a, l) in enumerate([(.12, .03, 13, .57), (.12, -.03, 1, .58), (.12, -.08, -11, .53), (.12, -.11, -23, .44)]):
        a = math.radians(a); d = U * math.cos(a) + V * math.sin(a)
        feather(bm, col, O + U * u + V * v + N * (.055 - .012 * i), d, N, l, .115, .045, (COCOA_DK, COCOA, COCOA_LT), 18, curl=-.05, cup=.7)
    ob = new_object("KL_Wing_L", bm); assign(ob, "Feather"); return ob

def make_tail():
    bm = bmesh.new(); col = bm.verts.layers.float_color.new("Col")
    def knob(az, t):
        s = math.sin(t)
        return TAIL + Vector((.21 * s * math.sin(az), .04 - .19 * s * math.cos(az), .01 - .20 * math.cos(t)))
    lathe(bm, col, knob, 14, 8, lambda c: mix(RUST_DK, RUST, smooth(.80, 1.0, c.z)))
    def spray(angs, L, W, T, cols, back, lift, seg=14):
        for a in angs:
            r = math.radians(a); s, c = math.sin(r), math.cos(r)
            d = Vector((s * .85, back + .18 * (1 - c), c * .86)).normalized()
            N = Vector((s * .50, -.75, .35 + .2 * c))
            l = L * (1 - .16 * abs(s))
            P = TAIL + Vector((s * .05, -.03 + .07 * abs(s) - lift, 0))
            feather(bm, col, P, d, N, l, W, T, cols, seg, .55, -.06, .3, .8)
    spray((0, -25, 25, -50, 50, -75, 75), .64, .195, .065, (COCOA_DK, COCOA, COCOA_LT), .50, 0, 28)
    spray((-36, 36, 0), .42, .16, .055, (COCOA_DK, COCOA, COCOA_LT), .75, -.11, 14)   # closes the arch seen from behind
    spray((0, -42, 42), .36, .14, .055, (RUST_DK, RUST, RUST_LT), .40, .05, 20)
    ob = new_object("KL_Tail", bm); assign(ob, "Feather"); return ob

def build():
    body, neck, wl, tail = make_body(), make_neck(), make_wing(), make_tail()
    return [body, neck, wl, mirror_x(wl, "KL_Wing_R"), tail]
