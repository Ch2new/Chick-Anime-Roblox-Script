"""Stubby legs: feather puff + shank (KL_Leg) and one-piece rounded feet (KL_Foot). See SPEC.md."""
from common import *
import numpy as np

HIP, ANKLE = Vector((.24, .02, .32)), Vector((.24, .04, .09))

# ---- foot: smooth-blended capsules -> quad mesh (surface nets) ----
def _cone(p, a, b, ra, rb):
    a, b = np.array(a), np.array(b); d = b - a
    t = np.clip(((p - a) @ d) / (d @ d), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * d, axis=-1) - (ra + (rb - ra) * t)

def _smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)

X = HIP.x
TOES = [((X + .004, -.278), .070), ((X + .142, -.188), .063), ((X - .130, -.194), .063), ((X + .010, .165), .052)]  # tip xy, tip radius

def foot_sdf(p):
    d = _cone(p, (X, .042, .078), (X, .0, .045), .066, .070)          # ankle ball into the palm
    for (tx, ty), r in TOES:
        d = _smin(d, _cone(p, (X, .01, .048), (tx, ty, r - .014), .052, r), .034)
    return -_smin(-d, p[..., 2] - .0, .012)                            # flat sole with a soft edge

def _surface_nets(f, lo, hi, h):
    ax = [np.arange(lo[i], hi[i] + h, h) for i in range(3)]
    P = np.stack(np.meshgrid(*ax, indexing="ij"), -1); D = f(P); S = D < 0
    vid, verts = {}, []
    c = np.array([[i, j, k] for i in (0, 1) for j in (0, 1) for k in (0, 1)])
    E = [(a, b) for a in range(8) for b in range(a + 1, 8) if abs(c[a] - c[b]).sum() == 1]
    nx, ny, nz = S.shape
    cnt = sum(S[i:nx-1+i, j:ny-1+j, k:nz-1+k].astype(int) for i, j, k in c)
    for q in np.argwhere((cnt > 0) & (cnt < 8)):
        ids = c + q; dv = [D[tuple(i)] for i in ids]; pv = [P[tuple(i)] for i in ids]
        x = [pv[a] + (pv[b] - pv[a]) * dv[a] / (dv[a] - dv[b]) for a, b in E if (dv[a] < 0) != (dv[b] < 0)]
        vid[tuple(q)] = len(verts); verts.append(np.mean(x, 0))
    faces = []
    for ax_ in range(3):
        u, v = [(1, 2), (2, 0), (0, 1)][ax_]
        A = np.moveaxis(S, ax_, 0)
        for q in np.argwhere(A[:-1] != A[1:]):
            g = [0, 0, 0]; rest = [i for i in range(3) if i != ax_]
            g[ax_] = q[0]; g[rest[0]] = q[1]; g[rest[1]] = q[2]
            ring = []
            for du, dv_ in ((-1, -1), (0, -1), (0, 0), (-1, 0)):
                e = list(g); e[u] += du; e[v] += dv_; ring.append(vid[tuple(e)])
            faces.append(ring if S[tuple(g)] else ring[::-1])
    return np.array(verts), faces

def _grad(f, p, e=1e-3):
    g = np.stack([f(p + e * np.eye(3)[i]) - f(p - e * np.eye(3)[i]) for i in range(3)], -1) / (2 * e)
    return g / np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-9)

def _foot():
    h = .0325
    V, F = _surface_nets(foot_sdf, (X - .25, -.40, -.04), (X + .26, .27, .19), h)
    nb = [set() for _ in V]
    for f in F:
        for a, b in zip(f, f[1:] + f[:1]): nb[a].add(b); nb[b].add(a)
    for _ in range(12):                                                # even out the grid, stay on the surface
        V = V + .5 * (np.array([V[list(n)].mean(0) for n in nb]) - V)
        for _ in range(2): V = V - foot_sdf(V)[:, None] * _grad(foot_sdf, V)
    V[V[:, 2] < .0025, 2] = 0
    bm = bmesh.new(); vs = [bm.verts.new(v) for v in V]
    for f in F: bm.faces.new([vs[i] for i in f])
    ob = new_object("KL_Foot_L", bm)
    def col(co, n, i):
        near = min((Vector((co.x, co.y)) - Vector(t)).length - r for t, r in TOES)
        c = mix(PAL["beak"], hexcol("#FFCB57"), smooth(.2, 1, n.z) * .8)
        c = mix(c, PAL["beak_dark"], .55 * smooth(.045, .0, co.z))      # darker, warmer toward the sole
        return mix(c, hexcol("#FFD978"), .5 * smooth(.0, -.045, near) * smooth(0, .8, n.z))
    paint(ob, col); assign(ob, "Beak"); return ob

# ---- leg ----
LOBES = 8
def _puff(bm):
    """Dome centred on the hip (so swinging never opens a gap) that ends in a hem of plump scallops."""
    seg = LOBES * 4; R = .222
    prof = [(35, 1), (62, 1), (85, 1), (105, 1.0), (122, 1.02), (136, 1.03), (147, .96)]   # polar angle, radius factor
    rows = []
    for k, (ang, fr) in enumerate(prof):
        row = []
        w = smooth(1, 5, k)
        for s in range(seg):
            th = math.tau * s / seg; l = abs(math.sin(LOBES * th / 2))        # 0 in the notch, 1 at the lobe centre
            a = math.radians(ang - 13 * w * (1 - l ** .7)); r = R * fr * (1 - .13 * w * (1 - l) ** 1.5)
            row.append(bm.verts.new(HIP + Vector((r * math.sin(a) * math.cos(th), r * math.sin(a) * math.sin(th), r * math.cos(a)))))
        rows.append(row)
    rows.append([bm.verts.new(HIP + Vector((.05 * math.cos(math.tau * s / seg), .05 * math.sin(math.tau * s / seg), -.15))) for s in range(seg)])
    for a, b in zip(rows, rows[1:]):
        for s in range(seg): bm.faces.new((a[s], b[s], b[(s+1) % seg], a[(s+1) % seg]))
    for row, z, flip in ((rows[0], R, False), (rows[-1], -.15, True)):
        c = bm.verts.new(HIP + Vector((0, 0, z)))
        for s in range(seg):
            t = (row[s], row[(s+1) % seg], c); bm.faces.new(t[::-1] if flip else t)

def _shank(bm):
    seg = 16; rings = [(.036, .052), (.075, .058), (.11, .056), (.15, .060), (.215, .072)]
    rows = []
    for z, r in rings:
        y = ANKLE.y + (HIP.y - ANKLE.y) * (z - ANKLE.z) / (HIP.z - ANKLE.z)
        rows.append([bm.verts.new((X + r * math.cos(math.tau*s/seg), y + r * math.sin(math.tau*s/seg), z)) for s in range(seg)])
    for a, b in zip(rows, rows[1:]):
        for s in range(seg): bm.faces.new((a[s], a[(s+1) % seg], b[(s+1) % seg], b[s]))
    bm.faces.new(rows[0][::-1]); bm.faces.new(rows[-1])

def _leg():
    bm = bmesh.new(); _shank(bm); s = new_object("KL_Leg_L", bm)
    paint(s, lambda co, n, i: mix(PAL["beak"], PAL["beak_dark"], .6 * smooth(.11, .17, co.z))); assign(s, "Beak")
    bm = bmesh.new(); _puff(bm); p = new_object("_puff", bm)
    def col(co, n, i):
        d = co - HIP; ang = math.degrees(math.acos(max(-1, min(1, d.z / d.length))))
        if d.xy.length < .06 and d.z < 0: return PAL["brown_dark"]
        return mix(mix(PAL["brown"], PAL["brown_light"], smooth(95, 125, ang)), PAL["cream"], .6 * smooth(122, 146, ang))
    paint(p, col); assign(p, "Feather")
    return join("KL_Leg_L", [s, p])

def build():
    leg, foot = _leg(), _foot()
    return [leg, mirror_x(leg, "KL_Leg_R"), foot, mirror_x(foot, "KL_Foot_R")]
