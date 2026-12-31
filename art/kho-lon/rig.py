"""Armature, weights and the six actions of Kho Lon. See SPEC.md.

Poses are authored as curves (degrees, metres, world axes), secondary motion comes from small spring
simulations, and everything is baked to plain FK keys: rotation_quaternion + location on every frame.
Angle signs: +rx pitches forward/down, +ry leans to the character's left (+X), +rz turns to its right.
Set KL_RIG_CHECK=1 to print the numeric check, measured on the evaluated meshes.
"""
import importlib, math, os
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

FPS = 30
HEAD_PARTS = importlib.util.find_spec("parts_head") and importlib.import_module("parts_head")
EYE = Vector(getattr(HEAD_PARTS, "EYE_PIVOT_L", (.21, -.60, 1.80)))
LID_CLOSE = float(getattr(HEAD_PARTS, "LID_CLOSE_DEG", 55))
LID_OPEN = float(getattr(HEAD_PARTS, "LID_OPEN_DEG", -6))
JAW = Vector(getattr(HEAD_PARTS, "JAW_PIVOT", (0, -.60, 1.66)))
DROP = 1.80 - EYE.z                       # how far the head assembly sits below the first SPEC table
SOCKET = Vector((0, -.25, 1.72 - DROP))   # small nods and turns roll the head here, like a ball in the collar
HIP, ANKLE = Vector((.24, .02, .32)), Vector((.24, .04, .09))
SHOULDER, WINGMID, WINGEND = Vector((.58, -.05, .92)), Vector((.66, .20, .76)), Vector((.72, .42, .62))
TAIL0, TAIL1, TAIL2 = Vector((0, .62, .95)), Vector((0, .84, 1.20)), Vector((0, 1.05, 1.45))

# name: (parent, head, tail). Parents come first.
BONES = {
    "Root": (None, (0, 0, 0), (0, 0, .2)),
    "Body": ("Root", (0, .05, .30), (0, .02, .85)),
    "Belly": ("Body", (0, .05, .45), (0, .05, .20)),
    "Chest": ("Body", (0, -.30, .85), (0, -.60, .85)),
    "Side_L": ("Body", (.35, .08, .65), (.65, .08, .65)),
    "Neck": ("Body", (0, -.18, 1.00), (0, -.24, 1.24)),
    "Head": ("Neck", (0, -.24, 1.24), (0, -.26, 2.10 - DROP)),
    "Comb": ("Head", (0, -.24, 2.14 - DROP), (0, -.24, 2.44 - DROP)),
    "Beak": ("Head", JAW, JAW + Vector((0, -.18, 0))),
    "Wattle": ("Head", (0, -.62, 1.61 - DROP), (0, -.64, 1.43 - DROP)),
    "Lid_L": ("Head", EYE, EYE + Vector((0, -.15, 0))),
    "Wing_L": ("Body", SHOULDER, WINGMID),
    "WingTip_L": ("Wing_L", WINGMID, WINGEND),
    "Tail": ("Body", TAIL0, TAIL1),
    "Tail2": ("Tail", TAIL1, TAIL2),
    "Leg_L": ("Root", HIP, ANKLE),
    "Foot_L": ("Leg_L", ANKLE, (.24, -.14, .03)),
}
def _mirror(d):
    out = {}
    for n, (p, h, t) in d.items():
        out[n] = (p, Vector(h), Vector(t))
        if n.endswith("_L"):
            f = lambda v: Vector((-v[0], v[1], v[2]))
            out[n[:-1] + "R"] = (p[:-1] + "R" if p.endswith("_L") else p, f(h), f(t))
    order, seen = {}, set()
    while len(order) < len(out):
        for n, b in out.items():
            if n not in seen and (b[0] is None or b[0] in seen): order[n] = b; seen.add(n)
    return order
BONES = _mirror(BONES)
NAMES = list(BONES); IDX = {n: i for i, n in enumerate(NAMES)}


# ---------------------------------------------------------------- weights
def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def weights(name, P):
    """(n, bones) weights from the object name and rest position only."""
    x, y, z = P.T; W = np.zeros((len(P), len(NAMES))); left = np.ones(len(P))
    def take(bone, w):
        nonlocal left
        w = np.clip(w, 0, 1) * left; W[:, IDX[bone]] += w; left = left - w
    def along(a, b): d = np.array(b - a); return (P - np.array(a)) @ d / (d @ d)
    side = name[-1]; mx = Vector((1 if side == "L" else -1, 1, 1))
    flip = lambda v: Vector(a * b for a, b in zip(v, mx))
    kind = name[3:].split("_")[0]
    r = np.hypot(x, y + .21); hz = z + DROP                                # distance from the neck axis; head-table height

    def torso():
        if kind == "Neck":                                                # hidden plug: stretches evenly body to head
            take("Head", sm(1.19, 1.38, z)); take("Neck", sm(.94, 1.19, z)); take("Body", left); return
        take("Neck", .55 * sm(.98, 1.16, z) * (1 - sm(.45, .80, r)))      # the collar gives a little with the head
        take("Tail", .6 * sm(.50, .80, y) * sm(.72, .98, z))
        take("Belly", .95 * (1 - np.clip((z - .19) / .56, 0, 1)) ** 1.6)      # steep at the bottom, so sitting flattens it
        for s, k in (("L", 1), ("R", -1)):
            take("Side_" + s, .75 * sm(.12, .60, k * x) * (1 - sm(.80, 1.08, z)))
        take("Chest", .75 * sm(.05, .55, .05 - y) * sm(.40, .75, z) * (1 - sm(.85, 1.05, z)))
        take("Body", left)

    if kind in ("Body", "Neck"): torso()
    elif kind == "Head": take("Head", left)
    elif kind == "Comb":
        take("Comb", sm(2.06, 2.26, hz)); take("Head", left)
    elif kind == "Wattle":
        take("Wattle", 1 - sm(1.50, 1.62, hz)); take("Head", left)
    elif kind == "BeakLower": take("Beak", left)
    elif kind == "Lid": take("Lid_" + side, left)
    elif kind == "Wing":
        t = along(flip(SHOULDER), flip(WINGEND))
        take("WingTip_" + side, sm(.28, .80, t))
        take("Body", .35 * (1 - sm(-.08, .12, t))); take("Wing_" + side, left)
    elif kind == "Tail":
        t = along(TAIL0, TAIL2)
        take("Tail2", sm(.30, .90, t)); take("Tail", sm(-.15, .22, t)); take("Body", left)
    elif kind == "Foot": take("Foot_" + side, left)                        # the shank ends inside the ankle ball
    elif kind == "Leg":
        take("Foot_" + side, 1 - sm(.05, .13, z)); take("Body", .35 * sm(.20, .40, z)); take("Leg_" + side, left)
    else: take("Head", left)                                               # eyes, upper beak, extras
    keep = np.argsort(-W, 1)[:, 4:]; np.put_along_axis(W, keep, 0, 1)      # at most 4 influences
    W[W < .002] = 0
    return W / W.sum(1, keepdims=True)


# ---------------------------------------------------------------- maths
def rot(axis, deg): return np.array(Matrix.Rotation(math.radians(deg), 3, axis))
def tr(v): m = np.eye(4); m[:3, 3] = v; return m
def rigid(head, off, R):
    """Rotate about head, then offset; all in the parent's rest axes."""
    m = np.eye(4); m[:3, :3] = R; h = np.array(head); m[:3, 3] = h + off - R @ h; return m

class Curves(dict):
    """Channels sampled on every frame. key() uses shape-preserving cubics, so extremes ease and never
    overshoot; loops are periodic, so pose and velocity match at the seam."""
    def __init__(s, n, loop): s.n, s.loop = n, loop; s.f = np.arange(n + 1.0); s.ph = s.f / n
    def __missing__(s, k): return np.zeros(s.n + 1)
    def add(s, k, v): s[k] = s[k] + v
    def key(s, k, *pts, add=True):
        t, v = np.array(pts, float).T
        if s.loop:
            if t[-1] >= s.n: t, v = t[:-1], v[:-1]
            t = np.concatenate([t - s.n, t, t + s.n]); v = np.tile(v, 3)
        h = np.diff(t); d = np.diff(v) / h; m = np.zeros(len(t))
        for i in range(1, len(t) - 1):
            if d[i-1] * d[i] > 0:
                a, b = 2 * h[i] + h[i-1], h[i] + 2 * h[i-1]; m[i] = (a + b) / (a / d[i-1] + b / d[i])
        f = np.clip(s.f, t[0], t[-1]); i = np.clip(np.searchsorted(t, f, "right") - 1, 0, len(h) - 1)
        u = (f - t[i]) / h[i]; H = h[i]
        out = ((1 + 2*u) * (1-u)**2 * v[i] + u * (1-u)**2 * H * m[i] + u*u * (3-2*u) * v[i+1] + u*u * (u-1) * H * m[i+1])
        if add: s.add(k, out)
        return out
    def wave(s, k, amp, cycles, lag=0.0):
        """cos wave; lag is the phase (0..1 of the action) of a maximum."""
        s.add(k, amp * np.cos(2 * math.pi * cycles * (s.ph - lag)))


class Solver:
    """FK and skinning in numpy, on the real meshes, so contacts are solved instead of guessed."""
    def __init__(s, objs):
        s.V, s.W, s.group = [], [], []
        for o in objs:
            P = np.empty(len(o.data.vertices) * 3); o.data.vertices.foreach_get("co", P); P = P.reshape(-1, 3)
            s.V.append(P); s.W.append(weights(o.name, P)); s.group += [o.name] * len(P)
        s.V = np.c_[np.concatenate(s.V), np.ones(len(s.group))]; s.W = np.concatenate(s.W)
        g = np.array(s.group); has = lambda *k: np.array([any(q in n for q in k) for n in g])
        s.feet = has("Foot", "Leg"); s.beak = has("Beak"); s.torso = has("Body"); s.upper = ~s.feet
        s.toe = {}; s.sole = {}
        for sd in "LR":
            P = s.V[g == "KL_Foot_" + sd]
            if not len(P): P = np.array([[(.24 if sd == "L" else -.24), -.25, 0, 1.]])
            s.sole[sd] = P; s.toe[sd] = np.array([P[:, 0].mean(), P[:, 1].min() + .04, 0])

    def zmin(s, D, mask):
        M = np.einsum("vb,bj->vj", s.W[mask], D[:, 2, :]); return float((M * s.V[mask]).sum(1).min())

    def fk(s, L):
        D = np.empty((len(NAMES), 4, 4))
        for i, n in enumerate(NAMES): p = BONES[n][0]; D[i] = L[i] if p is None else D[IDX[p]] @ L[i]
        return D

    def pose(s, c, f):
        """Local matrices (parent rest axes) of every bone at frame index f."""
        g = lambda k: c[k][f] if k in c else 0.0
        L = np.empty((len(NAMES), 4, 4)); sq, br = g("squash"), g("breath")
        for i, n in enumerate(NAMES):
            base, k = (n[:-2], 1 if n[-1] == "L" else -1) if n[-2:] in ("_L", "_R") else (n, 0)
            off = np.array([g(n + ".x"), g(n + ".y"), g(n + ".z")])
            if base in ("Wing", "WingTip"):
                a = {q: g(base + "." + q) + g(n + "." + q) for q in "fsp"}      # flap up, spread out, pitch
                R = rot("Y", -k * a["f"]) @ rot("Z", -k * a["s"]) @ rot("X", a["p"])
                if base == "Wing": off = off + [k * (.38 * sq + .014 * br), 0, g("Wing.z")]
            elif base == "Lid":                                              # 1 = shut, below 0 = wider than rest
                q = g("lid"); R = rot("X", q * LID_CLOSE if q > 0 else LID_OPEN * math.tanh(-35 * q / max(abs(LID_OPEN), .1)))   # never past LID_OPEN
            else: R = rot("Z", g(n + ".rz")) @ rot("Y", g(n + ".ry")) @ rot("X", g(n + ".rx"))
            if n == "Belly": off = off + [0, -.12 * sq - .010 * br, .9 * sq]
            if n == "Chest": off = off + [0, -.30 * sq - .026 * br, .012 * br - .1 * sq]
            if base == "Side": off = off + [k * (.50 * sq + .020 * br), 0, 0]
            if n in ("Neck", "Head"):                                       # "free" 1 = hinge at the bone, 0 = roll in the socket
                arm = np.array(SOCKET - BONES[n][1]); off = off + (1 - g("free")) * (arm - R @ arm)
            if n == "Beak": R = rot("X", g("jaw"))
            L[i] = rigid(BONES[n][1], off, R)
        # Legs: the foot is placed in the world, the leg reaches for it from a hip that half follows the body.
        body = L[IDX["Body"]]
        for sd, k in (("L", 1), ("R", -1)):
            q = "Foot_" + sd; R = rot("Z", g(q + ".rz")) @ rot("X", g(q + ".pitch")); T = s.toe[sd]
            F = tr(np.array([g(q + ".x"), g(q + ".y"), 0]) + T) @ np.block([[R, np.zeros((3, 1))], [0, 0, 0, 1]]) @ tr(-T)
            low = (s.sole[sd] @ F[2]).min(); F[2, 3] += max(g(q + ".z"), 0) - low - g(q + ".hang")     # sole exactly on, or z above, the floor
            hip, ank = np.array(BONES["Leg_" + sd][1]), np.array(BONES[q][1])
            A = (F @ np.append(ank, 1))[:3]; H = hip + .5 * ((body @ np.append(hip, 1))[:3] - hip)
            H[2] = max(H[2], A[2] + .12)
            RL = np.array(Vector(ank - hip).rotation_difference(Vector(A - H)).to_matrix())
            L[IDX["Leg_" + sd]] = rigid(hip, A - ank - (RL @ (ank - hip) - (ank - hip)), RL)
            L[IDX[q]] = rigid(ank, np.zeros(3), RL.T @ R)
        return L

    # bone: (frequency Hz, damping ratio, gain, limit deg)
    SPRINGS = {"Comb": (4.2, .22, 1.5, 24), "Wattle": (3.4, .20, 1.3, 32), "Tail": (3.6, .32, .9, 18),
               "Tail2": (4.0, .26, 1.0, 20), "WingTip_L": (5.5, .40, .8, 34), "WingTip_R": (5.5, .40, .8, 34)}

    def bake(s, c):
        """Local matrices for every frame, with springs and the floor guard."""
        n = c.n; L = np.array([s.pose(c, f) for f in range(n + 1)])
        if c.loop: L[n] = L[0]
        sub = 10; dt = 1 / FPS / sub
        for b, (hz, ze, gain, lim) in s.SPRINGS.items():
            i, p = IDX[b], IDX[BONES[b][0]]; D = np.array([s.fk(l) for l in L])
            head, tip = np.append(BONES[b][1], 1), np.append(BONES[b][2], 1)
            H, T = D[:, i] @ head, D[:, i] @ tip; H, T = H[:, :3], T[:, :3]
            sag = np.zeros((n + 1, 3))
            if b == "Wattle":                                               # hangs a little towards real down
                sag = .22 * (np.array([0, 0, -1.]) + D[:, p, :3, 2]) * np.linalg.norm(T[0] - H[0])
            goal = T + sag; w = 2 * math.pi * hz; x, v = goal[0].copy(), np.zeros(3); out = np.empty((n + 1, 3))
            for rep in range(8 if c.loop else 1):
                out[0] = x
                for f in range(n):
                    for q in range(sub):
                        g = goal[f] + (goal[f+1] - goal[f]) * (q + 1) / sub
                        v += (w * w * (g - x) - 2 * ze * w * v) * dt; x = x + v * dt
                    out[f+1] = x
            if c.loop: out[0] = out[n]
            else: out += (T - out) * sm(n - 8, n, np.arange(n + 1.))[:, None]      # end exactly at rest
            for f in range(n + 1):
                a = Vector(T[f] - H[f]); d = Vector(T[f] + gain * (out[f] - T[f]) - H[f]); Q = a.rotation_difference(d)
                ax, an = Q.to_axis_angle(); m = math.radians(lim); an = m * math.tanh(an / m)
                Q = np.array(Matrix.Rotation(an, 3, ax)) if an > 1e-6 else np.eye(3); Rp = D[f, p, :3, :3]
                hd = np.array(BONES[b][1]); M = L[f, i]; off = (M @ head)[:3] - hd
                L[f, i] = rigid(hd, off, Rp.T @ Q @ Rp @ M[:3, :3])
        guard = 0.0
        for f in range(n + 1):
            low = s.zmin(s.fk(L[f]), s.upper)
            if low < .003: L[f, IDX["Body"], 2, 3] += .003 - low; guard = max(guard, .003 - low)
        if c.loop: L[n] = L[0]
        return L, guard

    def solve(s, fn, lo, hi, target=.004, mask=None):
        """Bisect the scalar u in fn(u) -> Curves(1 frame) for lowest vertex == target (height falls with u)."""
        mask = s.upper if mask is None else mask
        for _ in range(22):
            mid = (lo + hi) / 2
            if s.zmin(s.fk(s.pose(fn(mid), 0)), mask) > target: lo = mid
            else: hi = mid
        return lo


# ---------------------------------------------------------------- actions
def still(**k):
    c = Curves(1, False)
    for n, v in k.items(): c[n.replace("__", ".")] = np.full(2, float(v))
    return c

def idle(s):
    c = Curves(96, True)
    c.wave("breath", .5, 2, .22); c.add("breath", .5); c.wave("Body.z", .006, 2, .22); c.wave("Body.rx", -.8, 2, .24)
    c.wave("Neck.z", .006, 2, .27); c.wave("Head.rx", 1.2, 2, .33); c.wave("Wing.f", 1.6, 2, .28); c.wave("Tail.rx", 1.5, 2, .30)
    c.wave("Body.ry", 1.3, 1, .45); c.wave("Body.x", .008, 1, .45)
    # drowsy: the head sinks and tilts, a slow double blink, then it wakes back up
    c.key("Head.ry", (0, 0), (10, -1), (30, 8), (62, 7), (80, -1.2), (96, 0)); c.key("Neck.ry", (0, 0), (8, 0), (27, 3), (60, 3), (78, 0), (96, 0))
    c.key("Head.rz", (0, 0), (12, 0), (32, -5), (60, -4), (80, 0), (96, 0))
    c.key("Head.rx", (0, 0), (14, 0), (42, 5), (52, 6), (62, -3), (76, .5), (96, 0))
    c.key("lid", (0, 0), (20, .05), (34, .3), (39, 1), (42, 1), (47, .35), (49, .35), (53, 1), (57, 1), (65, -.22), (76, -.12), (96, 0))
    return c

WALK_N, STANCE, STEP = 24, .60, .30
def walk(s):
    c = Curves(WALK_N, True); ph = c.ph
    for sd, o in (("L", 0), ("R", .5)):
        p = (ph + o) % 1; p[-1] = p[0]; st = p < STANCE; u = np.where(st, p / STANCE, (p - STANCE) / (1 - STANCE))
        # swing: a quintic that leaves and lands with the ground's own velocity
        v = STEP * (1 - STANCE) / STANCE; h = u*u*u*(u*(6*u-15)+10)
        sw = STEP / 2 + v * u - (STEP + v) * h
        q = "Foot_" + sd; c.add(q + ".y", np.where(st, -STEP / 2 + STEP * u, sw))
        c.add(q + ".z", np.where(st, 0, .085 * np.sin(math.pi * u) ** 1.5))
        # heel peels off late in stance, toes flick up before contact, foot slaps down
        c.add(q + ".pitch", np.where(st, 24 * sm(.62, 1.02, u) - 11 * (1 - sm(0, .24, u)), 24 - 35 * sm(.05, .9, u)))
        c.add(q + ".x", np.where(st, 0, (-1 if sd == "L" else 1) * .02 * np.sin(math.pi * u) ** 2))
    c.wave("Body.ry", 9.5, 1, .30); c.wave("Body.x", .045, 1, .28); c.wave("Body.rz", -6, 1, .02)
    c.wave("Body.z", .020, 2, .31); c.add("Body.z", -.006); c.wave("squash", -.014, 2, .33); c.add("squash", .012)
    c.wave("Body.rx", 1.6, 2, .10); c.add("Body.rx", 3)
    c.wave("Neck.ry", -3.5, 1, .33); c.wave("Head.ry", -3.0, 1, .37); c.wave("Neck.rz", 3, 1, .04); c.wave("Head.rz", 2.5, 1, .06)
    c.wave("Neck.y", -.028, 2, .06); c.wave("Head.rx", -2.5, 2, .12); c.add("Neck.rx", 1); c.add("Head.rx", -3)
    c.wave("Neck.z", .008, 2, .37)
    c.add("Wing.f", 13); c.add("Wing.s", 9); c.wave("Wing.f", 6, 2, .42); c.wave("Wing_L.f", 5, 1, .85); c.wave("Wing_R.f", 5, 1, .35)
    c.wave("Tail.rz", 9, 1, .10); c.wave("Tail2.rz", 6, 1, .17); c.wave("Tail.ry", -4, 1, .38); c.wave("Tail.rx", 3, 2, .42)
    return c

def eat(s):
    c = Curves(96, True); B, HY, AIM, EXT = 65, .19, 91, .18                          # AIM: how far the face points down
    # hip height that keeps the pitched belly clear of the floor, then the neck angle that lands the beak
    base = dict(Body__rx=B, Body__y=HY, free=1)
    reach = lambda n: dict(Neck__y=-.5 * EXT * math.sin(math.radians(n)), Neck__z=.5 * EXT * math.cos(math.radians(n)), Head__z=.5 * EXT)
    bz = s.solve(lambda u: still(**base, Body__z=.3 - u), 0, .5, .03, s.torso)
    bz = .3 - bz
    N = s.solve(lambda u: still(**base, Body__z=bz, Neck__rx=u, Head__rx=AIM - B - u, jaw=4, **reach(u)), 0, 90, .004); HD = AIM - B - N
    print(f"RIG eat: body pitch {B}, body z {bz:+.3f}, neck {N:.1f} deg at contact")
    pecks = (25, 33, 41)
    down = c.key("_", (0, 0), (3, 0), (10, -.07), (23, 1), (44, 1), (63, -.04), (74, 0), (96, 0), add=False)
    for k, v in (("Body.rx", B), ("Body.y", HY), ("Body.z", bz)): c.add(k, v * down)
    # pecks: quick strike, short stop, slower lift
    hit = [(0, 0), (14, 0), (21, -.55)]
    for i, f in enumerate(pecks): hit += [(f, 0), (f + 1, 0)] + ([(f + 5, -.75 + .15 * i)] if i < 2 else [])
    pk = c.key("_", *hit, (52, 0), (96, 0), add=False)
    nd = c.key("_", (0, 0), (5, 0), (12, -.12), (24, 1), (43, 1), (60, -.12), (72, 0), (96, 0), add=False)
    for k, v in reach(N).items(): c.add(k.replace("__", "."), v * nd)      # the bare neck slides out of the collar
    c.add("free", nd); c.add("Neck.rx", N * nd + 15 * pk); c.add("Head.rx", HD * nd + 9 * pk); c.add("Body.rx", 2.0 * pk);
    jaw = [(0, 0), (16, 0)]
    for f in pecks: jaw += [(f - 3, 16), (f, 5), (f + 1, 0)]
    c.key("jaw", *jaw, (57, 0), (60, 11), (63, 0), (66, 10), (69, 0), (72, 7), (75, 0), (96, 0))   # munching
    c.key("Head.rx", (0, 0), (56, 0), (60, -6), (63, -3), (66, -6), (69, -3), (74, -7), (82, 2), (90, 0), (96, 0))
    c.key("Head.ry", (0, 0), (54, 0), (66, 5), (78, 4), (90, 0), (96, 0))
    c.key("lid", (0, 0), (8, -.25), (18, -.1), (24, .45), (28, 0), (32, .45), (36, 0), (40, .5), (46, .2), (56, .3), (62, 1), (76, 1), (84, -.1), (96, 0))
    c.key("Tail.rx", (0, 0), (10, 6), (24, -16), (44, -14), (64, 5), (80, 0), (96, 0))
    c.key("Tail.rz", (0, 0), (24, 0), (29, 10), (34, -10), (39, 9), (44, -7), (50, 0), (96, 0))
    c.key("Wing.f", (0, 0), (10, 2), (22, 15), (44, 13), (62, 1), (68, 6), (74, 0), (96, 0)); c.key("Wing.s", (0, 0), (22, 8), (44, 8), (62, 0), (96, 0))
    c.key("squash", (0, 0), (10, .02), (22, -.005), (44, 0), (60, -.012), (66, .02), (78, 0), (96, 0))
    c.key("breath", (0, .3), (12, .9), (24, .1), (44, .3), (60, 1), (78, 0), (96, .3))
    return c

def sit(s, sq, **k):
    """Body height at which the squashed belly just rests on the floor."""
    return -s.solve(lambda u: still(squash=sq, Body__z=-u, **k), 0, .5, .008, s.torso)

EGG = 66
def layegg(s):
    c = Curves(120, False)
    z1 = sit(s, .06) * .80; z2 = sit(s, .115, Body__rx=-4)
    c.key("Body.z", (0, 0), (5, .022), (15, z1), (19, z1 * .92), (42, z1), (52, z2), (62, z2 - .002), (66, .15), (71, .085), (76, .10), (100, .085), (110, -.014), (120, 0))
    c.key("squash", (0, 0), (5, -.02), (15, .06), (42, .055), (52, .115), (62, .12), (66, -.05), (71, .0), (76, -.018), (100, -.01), (109, .025), (120, 0))
    c.key("Body.rx", (0, 0), (5, 2), (15, -5), (42, -5), (52, -3), (62, -5), (66, 13), (74, -8), (100, -7), (110, 2), (120, 0))
    # nestling wiggle: hips lead, the head answers late
    w = lambda k, a, d, n=5: c.key(k, (0, 0), (16 + d, 0), *[(20 + d + 5 * i, a * (-1) ** i * (1 if i < n - 1 else .7)) for i in range(n)], (46 + d, 0), (120, 0))
    w("Body.rz", 9, 0); w("Body.ry", 4.5, 1); w("Body.x", .022, 1); w("Neck.rz", -5, 1); w("Head.ry", -5, 2.5); w("Head.rz", -3, 2); w("Tail.rz", 13, 2); w("Tail2.rz", 9, 3)
    env = sm(47, 54, c.f) * (1 - sm(62, 64, c.f)); tremble = np.sin(c.f * 2.35) * env          # straining shiver
    c.add("Body.ry", .9 * tremble); c.add("Head.ry", -1.6 * tremble); c.add("Wing.f", 3 * np.sin(c.f * 2.35 + 1) * env); c.add("Tail.rx", 2.5 * tremble)
    c.key("Neck.z", (0, 0), (5, .01), (16, -.012), (44, -.01), (54, -.022), (63, -.025), (67, .05), (73, .012), (100, .015), (111, -.012), (120, 0))
    c.key("Neck.rx", (0, 0), (6, 3), (17, -4), (44, -2), (54, 4), (63, 5), (68, -13), (76, -8), (100, -7), (112, 3), (120, 0))
    c.key("Head.rx", (0, 0), (7, 3), (18, 0), (44, 2), (54, 5), (64, 7), (69, -10), (78, -2), (88, -5), (100, -2), (113, 3), (120, 0))
    c.key("Head.ry", (0, 0), (74, 0), (84, 7), (97, 6), (110, 0), (120, 0))
    c.key("lid", (0, 0), (5, -.2), (14, 0), (40, .08), (48, 1), (63, 1), (67, -.45), (74, -.4), (80, .9), (98, .9), (106, 0), (110, 0), (120, 0))
    c.key("jaw", (0, 0), (46, 0), (52, 5), (62, 4), (66, 20), (72, 8), (77, 16), (82, 3), (87, 13), (93, 0), (120, 0))
    c.key("Tail.rx", (0, 0), (6, -4), (17, 7), (44, 5), (54, -12), (63, -16), (67, 16), (73, -4), (100, -2), (112, 4), (120, 0))   # negative lifts
    c.key("Wing.f", (0, 0), (6, 2), (16, 14), (44, 12), (54, 22), (63, 20), (67, 55), (71, 14), (75, 52), (79, 14), (83, 50), (87, 14), (91, 46), (95, 14), (99, 34), (105, 4), (111, 7), (120, 0))
    c.key("Wing.s", (0, 0), (16, 9), (44, 8), (54, 14), (62, 14), (67, 52), (96, 48), (106, 6), (120, 0))
    c.key("Wing.p", (0, 0), (15, 5), (44, 5), (52, 14), (62, 14), (67, 0), (120, 0))                        # tips clear the floor
    c.key("breath", (0, .3), (8, 1), (18, .2), (46, 1), (62, .7), (67, 0), (76, 1.5), (98, 1.3), (112, 0), (120, .3)); c.add("breath", -.3 * np.ones(121))
    # up on tiptoe for the pop
    for sd in "LR": c.key(f"Foot_{sd}.pitch", (0, 0), (62, 0), (66, 12), (71, 4), (76, 9), (100, 6), (107, 0), (120, 0))
    return c

def happy(s):
    c = Curves(72, False); T = c.f
    z = sit(s, .10) * .92
    def hop(a, b, h): u = np.clip((T - a) / (b - a), 0, 1); c.add("Root.z", 4 * h * u * (1 - u)); return np.sin(math.pi * u)
    a1, a2 = hop(12, 27, .34), hop(35, 45, .13)
    c.key("Body.z", (0, 0), (3, .012), (9, z), (12, .12), (15, .145), (23, .135), (27, .045), (30, z * .95), (35, .09), (38, .10), (42, .08), (45, .03), (48, z * .6), (54, .018), (61, -.006), (72, 0))
    c.key("squash", (0, 0), (3, -.01), (9, .10), (12, -.055), (19, .0), (25, -.03), (27, .01), (30, .11), (35, -.035), (40, 0), (45, 0), (48, .07), (54, -.02), (61, .008), (72, 0))
    c.key("Body.rx", (0, 0), (3, -2), (9, 9), (13, -9), (20, -5), (26, 3), (30, 8), (35, -5), (44, 1), (48, 5), (55, -2), (72, 0))
    c.key("Body.ry", (0, 0), (10, 0), (19, -5), (28, 0), (32, 0), (40, 6), (47, 0), (55, -2.5), (63, 1), (72, 0))
    c.key("Neck.rx", (0, 0), (4, -2), (10, 3), (14, -9), (21, -5), (27, 1), (31, 4), (36, -6), (45, 0), (49, 3), (56, -3), (72, 0))
    c.key("Neck.z", (0, 0), (10, -.025), (14, .035), (22, .03), (28, 0), (31, -.03), (36, .025), (46, 0), (49, -.02), (56, .008), (72, 0))
    c.key("Head.rx", (0, 0), (5, -3), (11, 5), (15, -10), (22, -6), (28, 2), (32, 6), (37, -8), (46, 0), (50, 5), (58, -4), (66, 1), (72, 0))
    c.key("Head.ry", (0, 0), (12, 0), (21, 7), (30, 0), (34, 0), (41, -8), (50, 0), (58, 5), (72, 0))
    c.key("lid", (0, 0), (4, -.3), (6, -.3), (10, 1), (56, 1), (63, -.1), (72, 0))
    c.key("jaw", (0, 0), (10, 0), (14, 24), (24, 18), (29, 3), (36, 20), (44, 12), (48, 2), (54, 0), (72, 0))
    c.key("Wing.f", (0, 0), (4, 4), (9, -4), (13, 62), (16, -8), (19, 60), (22, -8), (25, 56), (29, 8), (32, 4), (36, 58), (39, -6), (42, 52), (46, 14), (50, 8), (55, 20), (62, 3), (72, 0))
    c.key("Wing.s", (0, 0), (5, 4), (9, 16), (13, 66), (25, 62), (31, 24), (36, 60), (43, 54), (50, 16), (55, 22), (63, 2), (72, 0))
    c.key("Tail.rx", (0, 0), (9, -10), (14, 14), (22, -6), (27, -8), (31, 10), (36, 8), (44, -6), (50, 6), (58, -3), (72, 0))
    c.key("Tail.rz", (0, 0), (44, 0), (48, 10), (52, -10), (56, 8), (60, -5), (65, 0), (72, 0))
    for sd, k in (("L", 1), ("R", -1)):                                    # toes point on take-off, dangle, come flat to land
        c.key(f"Foot_{sd}.pitch", (0, 0), (9, 0), (12, 13), (17, 26 + 5 * k), (23, 10), (27, -4), (28, 0), (33, 0), (35, 11), (40, 21 - 5 * k), (45, -3), (46, 0), (72, 0))
        rise = .33 * np.sin(np.radians(np.maximum(c[f"Foot_{sd}.pitch"], 0)))     # in the air the foot hangs from the ankle
        c.add(f"Foot_{sd}.hang", np.minimum(rise, c["Root.z"]))
        c.add(f"Foot_{sd}.z", .02 * a1 + .01 * a2); c.add(f"Foot_{sd}.x", k * (.03 * a1 + .02 * a2))
    c.key("Wing.p", (0, 0), (9, 14), (13, 0), (27, 0), (30, 10), (35, 0), (72, 0))                           # tips clear the floor
    c.key("breath", (0, 0), (8, .8), (16, .2), (30, .6), (40, 0), (58, .8), (72, 0))
    return c

def sleep(s):
    c = Curves(120, True); sq = .18
    z = sit(s, sq + .004, Body__rx=0)
    c.add("Body.z", z + .004); c.add("squash", sq);     c.add("Neck.rx", 3); c.add("Neck.z", -.03); c.add("Head.rx", 8); c.add("Head.ry", 7); c.add("Head.rz", -6); c.add("lid", 1)
    c.add("Tail.rx", 9); c.add("Tail2.rx", 6); c.add("Wing.f", 5); c.add("Wing.p", 9)
    # slow in, slower out, a rest at the bottom
    b = c.key("_", (0, 0), (10, 0), (52, 1), (60, 1), (112, 0), (120, 0), add=False)
    late = np.interp((c.f - 6) % 120, c.f, b); late2 = np.interp((c.f - 11) % 120, c.f, b)
    c.add("breath", 1.7 * b); c.add("Body.z", .014 * b); c.add("squash", -.006 * b); c.add("Body.rx", -1.4 * b)
    c.add("Neck.z", .010 * late); c.add("Neck.rx", -2.5 * late); c.add("Head.rx", -2.2 * late2); c.add("Head.ry", 1.2 * late2)
    c.add("Wing.f", 3.5 * late); c.add("Tail.rx", -3 * late); c.add("Tail2.rx", -2 * late2); c.add("jaw", 5 * sm(.45, 1, late2))
    return c

ACTIONS = {"Idle": idle, "Walk": walk, "Eat": eat, "LayEgg": layegg, "Happy": happy, "Sleep": sleep}


# ---------------------------------------------------------------- Blender side
def make_armature():
    old = bpy.data.objects.get("KL_Rig")
    if old: bpy.data.objects.remove(old)
    arm = bpy.data.armatures.new("KL_Rig"); rig = bpy.data.objects.new("KL_Rig", arm)
    bpy.context.scene.collection.objects.link(rig)
    for o in bpy.context.selected_objects: o.select_set(False)
    bpy.context.view_layer.objects.active = rig; rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for n, (p, h, t) in BONES.items():
        b = arm.edit_bones.new(n); b.head, b.tail = h, t; b.roll = 0
        if p: b.parent = arm.edit_bones[p]
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.bones["Root"].use_deform = False; arm.display_type = "STICK"; rig.show_in_front = True
    for pb in rig.pose.bones: pb.rotation_mode = "QUATERNION"
    return rig

def bind(rig, objs):
    for o in objs:
        P = np.array([v.co for v in o.data.vertices]); W = weights(o.name, P)
        o.vertex_groups.clear()
        for m in [m for m in o.modifiers if m.type == "ARMATURE"]: o.modifiers.remove(m)
        for b in np.nonzero(W.any(0))[0]:
            g = o.vertex_groups.new(name=NAMES[b])
            for v in np.nonzero(W[:, b])[0]: g.add([int(v)], float(W[v, b]), "REPLACE")
        o.parent = rig; o.matrix_parent_inverse = Matrix()
        m = o.modifiers.new("Armature", "ARMATURE"); m.object = rig; m.use_vertex_groups = True

def write_action(rig, name, L, loop):
    old = bpy.data.actions.get(name)
    if old: bpy.data.actions.remove(old)
    act = bpy.data.actions.new(name); act.use_fake_user = True
    slot = act.slots.new("OBJECT", rig.name)
    bag = act.layers.new("Layer").strips.new(type="KEYFRAME").channelbag(slot, ensure=True)
    n = len(L); fr = np.arange(n, dtype=float)
    for i, b in enumerate(NAMES):
        R0 = np.array(rig.data.bones[b].matrix_local.to_3x3()); h = np.array(BONES[b][1])
        loc = np.array([R0.T @ ((M @ np.append(h, 1))[:3] - h) for M in L[:, i]]); qs = []
        for M in L[:, i]:
            q = Matrix(R0.T @ M[:3, :3] @ R0).to_quaternion()
            if qs and q.dot(qs[-1]) < 0: q.negate()
            qs.append(q)
        for path, data in (("rotation_quaternion", np.array(qs)), ("location", loc)):
            for k in range(data.shape[1]):
                fc = bag.fcurves.new(f'pose.bones["{b}"].{path}', index=k, group_name=b)
                fc.keyframe_points.add(n); co = np.empty(n * 2); co[::2] = fr; co[1::2] = data[:, k]
                fc.keyframe_points.foreach_set("co", co)
                for kp in fc.keyframe_points: kp.interpolation = "LINEAR"      # baked: one key per frame
                fc.update()
    act.use_frame_range = True; act.frame_start, act.frame_end = 0, n - 1; act.use_cyclic = loop
    return act

def build(objs):
    rig = make_armature(); bind(rig, objs); s = Solver(objs)
    for name, fn in ACTIONS.items():
        c = fn(s); L, guard = s.bake(c); act = write_action(rig, name, L, c.loop)
        print(f"RIG {name}: 0-{c.n} ({c.n / FPS:.2f} s) {'loop' if c.loop else 'one-shot'}, floor guard lifted {guard * 1000:.1f} mm")
        if name == "LayEgg": m = act.pose_markers.new("Egg"); m.frame = EGG
    print(f"RIG walk speed {STEP / (STANCE * WALK_N / FPS):.3f} m/s")
    if os.environ.get("KL_RIG_CHECK"): check(rig, objs)
    rig.animation_data_create().action = None
    for pb in rig.pose.bones: pb.matrix_basis = Matrix()
    return rig


# ---------------------------------------------------------------- numeric check, on evaluated meshes
def check(rig, objs):
    sc = bpy.context.scene; mx = un = 0; off = 0.0
    for o in objs:
        for v in o.data.vertices:
            w = [g.weight for g in v.groups if g.weight > 0]; mx = max(mx, len(w)); un += not w; off = max(off, abs(sum(w) - 1))
    print(f"CHECK weights: max influences {mx}, unweighted {un}, worst sum error {off:.1e}")
    def grab():
        dg = bpy.context.evaluated_depsgraph_get(); out = {}
        for o in objs:
            e = o.evaluated_get(dg); m = e.to_mesh(); a = np.empty(len(m.vertices) * 3); m.vertices.foreach_get("co", a); e.to_mesh_clear()
            out[o.name] = a.reshape(-1, 3)
        return out
    edges = {o.name: np.array([e.vertices for e in o.data.edges]) for o in objs}
    length = lambda P, n: np.linalg.norm(P[n][edges[n][:, 0]] - P[n][edges[n][:, 1]], axis=1)
    rest = {o.name: length({o.name: np.array([v.co for v in o.data.vertices])}, o.name) for o in objs}
    ad = rig.animation_data_create()
    for name in ACTIONS:
        act = bpy.data.actions[name]; ad.action = act; ad.action_slot = act.slots[0]
        curves = [f for l in act.layers for st in l.strips for f in st.channelbag(act.slots[0]).fcurves]
        scale = sum("scale" in f.data_path for f in curves); n = int(act.frame_end); F = []
        for f in range(n + 1): sc.frame_set(f); F.append(grab())
        z = lambda k: np.array([min(P[q][:, 2].min() for q in P if k in q) for P in F])
        foot, beak = z("Foot"), z("Beak"); rest_z = np.array([min(P[q][:, 2].min() for q in P if "Foot" not in q and "Leg" not in q) for P in F])
        A = [np.concatenate(list(P.values())) for P in F]; gap = np.abs(A[n] - A[0]).max()
        d = lambda a, b: A[b] - A[a]; vel = np.abs(d(0, 1) - d(n - 1, n)).max(); typ = max(np.abs(d(i, i+1) - d(i-1, i)).max() for i in range(1, n))
        who = np.repeat(list(F[0]), [len(P) for P in F[0].values()])[np.abs(d(0, 1) - d(n - 1, n)).max(1).argmax()]
        st = [(np.percentile(length(P, q)[rest[q] > .01] / rest[q][rest[q] > .01], 99.5), q, i) for i, P in enumerate(F) for q in P if (rest[q] > .01).any()]
        print(f"CHECK {name}: scale curves {scale}; seam pose {gap*1000:.3f} mm; seam velocity step {vel*1000:.1f} mm/f at {who} (max inside {typ*1000:.1f}); "
              f"foot z {foot.min()*1000:+.1f}..{foot.max()*1000:+.1f} mm; beak z min {beak.min()*1000:+.1f} mm @f{beak.argmin()}; "
              f"body/head z min {rest_z.min()*1000:+.1f} mm @f{rest_z.argmin()}; worst stretch x{max(st)[0]:.2f} {max(st)[1:]}")
        lowest = [min(P, key=lambda q: P[q][:, 2].min() if "Foot" not in q and "Leg" not in q else 9) for P in F]
        if "KL_Body" in F[0]:                                             # beak, wattle and eyes must stay out of the ruff
            deep = {}; tri = [tuple(p.vertices) for p in bpy.data.objects["KL_Body"].data.polygons]
            for f, P in enumerate(F):
                bvh = BVHTree.FromPolygons([Vector(v) for v in P["KL_Body"]], tri)
                for q in P:
                    if not any(k in q for k in ("Beak", "Wattle", "Eye")): continue
                    for v in P[q]:
                        c, nrm, _, dist = bvh.find_nearest(Vector(v), .06)
                        if c is not None and (Vector(v) - c).dot(nrm) < 0: deep[q] = max(deep.get(q, (0, 0)), (round(dist * 1000, 1), f))
            print("   buried in the ruff, (mm, frame):", deep or "nothing")
        if name in ("Happy", "LayEgg", "Sleep"): print("   lowest belly / wing mm @frame", *[f"{z(k).min()*1000:.1f} @{z(k).argmin()}" for k in ("Body", "Wing")])
        if name == "Eat": print("   touching", {f: lowest[f] for f in range(n) if rest_z[f] < .02})
        if name == "Eat": print("   beak mm", *np.round(beak * 1000).astype(int))
        if name == "Walk":
            P = np.array([p["KL_Foot_L"] for p in F]); fr = list(range(int(STANCE * n) + 1))
            R = np.array([v.co for v in bpy.data.objects["KL_Foot_L"].data.vertices]); i = np.linalg.norm(R - [R[:, 0].mean(), R[:, 1].min() + .04, 0], axis=1).argmin()   # ball of the toes
            print("   planted toe slide mm/frame", *np.round(np.diff(P[fr, i, 1]) * 1000, 1))
