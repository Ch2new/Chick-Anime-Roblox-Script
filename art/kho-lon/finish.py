"""Join Kho Lon into one mesh, unwrap, bake colour + warm AO and roughness, one material. See SPEC.md."""
import bpy, bmesh, math, os, time
import numpy as np
from mathutils import Vector

SIZE, SAMPLES = 1024, 128
TRIES = 5
HIDDEN = .25                                         # texel density of charts nobody can see
AO_DIST, AO_STRENGTH = .32, .62
AO_TINT = np.array([.50, .30, .24], np.float32)     # colour multiplier at full occlusion (linear): warm, never black
# Texel density relative to the body. Longest matching prefix wins.
DENSITY = {"KL_Eye": 2.7, "KL_Lid": 1.7, "KL_Beak": 1.8, "KL_Head": 1.35, "KL_Comb": 1.2, "KL_Wattle": 1.4,
           "KL_Foot": 1.1, "KL_Leg": .8, "KL_Neck": .9}
# AO is the mean of two bakes: one in place, one with everything that moves pulled apart, so no dark print is
# left behind by a pose. OPENS are apart in both and so never shade anything: lids and lower beak open, thighs
# would smudge the belly, and head, neck plug and ruff must be clean when the head stretches out.
HEAD = ("KL_Head", "KL_Eye", "KL_BeakUpper", "KL_Comb", "KL_Wattle")         # stay together when pulled apart
OPENS = ("KL_Lid", "KL_BeakLower", "KL_Leg", "KL_Foot", "KL_Neck") + HEAD
MOVES = OPENS + ("KL_Wing", "KL_Tail")

def _is(name, prefixes): return any(name.startswith(p) for p in prefixes)

def _select(ob):
    if bpy.context.object and bpy.context.object.mode != "OBJECT": bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    ob.hide_set(False); ob.select_set(True); bpy.context.view_layer.objects.active = ob

def _rough(mat):
    n = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if mat and mat.node_tree else None
    return n.inputs["Roughness"].default_value if n else .6

def _join(objs, rig):
    """Tag faces with part index and roughness, then join. Weights and world positions are kept."""
    names = [o.name for o in objs]
    for i, o in enumerate(objs):
        me = o.data
        while me.uv_layers: me.uv_layers.remove(me.uv_layers[0])
        r = [_rough(m) for m in me.materials] or [.6]
        me.attributes.new("kl_part", "INT", "FACE").data.foreach_set("value", [i] * len(me.polygons))
        me.attributes.new("kl_rough", "FLOAT", "FACE").data.foreach_set(
            "value", [r[min(p.material_index, len(r) - 1)] for p in me.polygons])
    _select(objs[0])
    for o in objs: o.hide_set(False); o.select_set(True)
    bpy.ops.object.join()
    ob = objs[0]; ob.name = ob.data.name = "KhoLon"
    if rig:
        arm = next((m for m in ob.modifiers if m.type == "ARMATURE"), None) or ob.modifiers.new("Armature", "ARMATURE")
        arm.object = rig
        if ob.parent != rig:
            mw = ob.matrix_world.copy(); ob.parent = rig; ob.matrix_world = mw
    return ob, names

def _charts(bm, vis):
    """Split every closed shell into a few disc-like charts, facing either way along its best axis.
    Returns the chart id per face."""
    label = [-1] * len(bm.faces); nxt = 0
    def flood(faces, same):
        left, out = set(faces), []
        while left:
            st = [left.pop()]; grp = []
            while st:
                f = st.pop(); grp.append(f)
                for e in f.edges:
                    for g in e.link_faces:
                        if g in left and same(f, g): left.discard(g); st.append(g)
            out.append(grp)
        return out
    for shell in flood(bm.faces, lambda f, g: True):
        n = np.array([f.normal[:] for f in shell]); w = np.array([f.calc_area() for f in shell]) + 1e-12
        c = np.array([f.calc_center_median()[:] for f in shell]); c = c - (c * w[:, None]).sum(0) / w.sum()
        axes = list(np.linalg.eigh((c * w[:, None]).T @ c)[1].T) + [np.eye(3)[0], np.eye(3)[1], np.eye(3)[2]]
        best = None
        for ax in axes:
            side = {f: bool(d > 0) for f, d in zip(shell, n @ ax)}
            for _ in range(4):                                         # majority filter: straight chart borders
                side = {f: (sum((1 if side[g] else -1) for e in f.edges for g in e.link_faces if g is not f)
                            + (.5 if side[f] else -.5)) > 0 for f in shell}
            for _ in range(3):                                         # dissolve crumbs into the other side
                parts = flood(shell, lambda f, g: side[f] == side[g])
                small = [q for q in parts if len(q) < .08 * len(shell)]
                if not small or len(parts) < 3: break
                for q in small:
                    for f in q: side[f] = not side[f]
            fit = (w * np.where([side[f] for f in shell], 1, -1) * (n @ ax)).sum() / w.sum()
            va = [np.average([vis[f.index] for f in q], weights=[f.calc_area() + 1e-12 for f in q]) for q in parts]
            score = fit - .12 * (len(parts) - 2) + .5 * (max(va) - min(va))    # keep unseen faces together
            if best is None or score > best[0]: best = (score, parts)
        for q in best[1]:
            for f in q: label[f.index] = nxt
            nxt += 1
    return label

def _visible(ob, names):
    """Per face: can it be seen from outside, in any pose? Rays against the mesh with moving parts apart."""
    from mathutils.bvhtree import BVHTree
    c = _spread(ob, names, MOVES); me = c.data; vs = [v.co.copy() for v in me.vertices]
    tree = BVHTree.FromPolygons(vs, [tuple(p.vertices) for p in me.polygons])
    dirs = [Vector((math.cos(i * 2.39996) * math.sqrt(1 - z * z), math.sin(i * 2.39996) * math.sqrt(1 - z * z), z))
            for i in range(32) for z in (1 - (2 * i + 1) / 32,)]
    out = []
    for p in me.polygons:
        n = p.normal; ctr = p.center; pts = [ctr + n * 1e-3] + [ctr.lerp(vs[v], .8) + n * 1e-3 for v in p.vertices]
        out.append(any(d.dot(n) > .05 and tree.ray_cast(q, d, 6.0)[0] is None for q in pts for d in dirs))
    bpy.data.objects.remove(c); bpy.data.meshes.remove(me)
    return out

def _overlap(me):
    """Texels covered by more than one triangle, as a fraction of covered texels."""
    me.calc_loop_triangles(); N = SIZE; hit = np.zeros((N, N), np.int32)
    uv = np.zeros(len(me.loops) * 2, np.float32); me.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2) * N
    bad = {}
    own = np.full((N, N), -1, np.int32)
    for t in me.loop_triangles:
        a, b, c = uv[list(t.loops)].astype(float); lo = np.floor(np.minimum(np.minimum(a, b), c)).astype(int); hi = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int)
        den = (b[0]-a[0]) * (c[1]-a[1]) - (c[0]-a[0]) * (b[1]-a[1])
        if abs(den) < 1e-9: continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0]) + .5, np.arange(lo[1], hi[1]) + .5)
        u = ((x-a[0]) * (c[1]-a[1]) - (c[0]-a[0]) * (y-a[1])) / den; v = ((b[0]-a[0]) * (y-a[1]) - (x-a[0]) * (b[1]-a[1])) / den
        m = (u > 1e-4) & (v > 1e-4) & (u + v < 1 - 1e-4); ys, xs = y[m].astype(int), x[m].astype(int)
        for q in own[ys, xs][own[ys, xs] >= 0]: bad[int(q)] = bad.get(int(q), 0) + 1; bad[t.polygon_index] = bad.get(t.polygon_index, 0) + 1
        hit[ys, xs] += 1; own[ys, xs] = t.polygon_index
    return (hit > 1).sum() / max(1, (hit > 0).sum()), (hit > 0).mean(), bad

def _pinched(me, tri, tpoly, lab, vis):
    """Chart id -> visible share of its area whose texels are squeezed to under 40 % in some direction."""
    co = np.zeros(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    lv = np.zeros(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", lv)
    uv = np.zeros(len(me.loops) * 2, np.float32); me.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2).astype(float)
    p = co[lv[tri]].astype(float); q = uv[tri]; e1, e2 = p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]
    x = np.linalg.norm(e1, axis=1) + 1e-12; t = e1 / x[:, None]; a = (e2 * t).sum(1); h = np.linalg.norm(e2 - a[:, None] * t, axis=1) + 1e-9
    j1 = (q[:, 1] - q[:, 0]) / x[:, None]; j2 = (q[:, 2] - q[:, 0] - a[:, None] * j1) / h[:, None]
    sm = np.linalg.svd(np.stack([j1, j2], -1), compute_uv=False)
    area = x * h / 2; c = lab[tpoly]; n = lab.max() + 1; tot = np.bincount(c, area, n) + 1e-12
    mean = np.sqrt(np.bincount(c, sm[:, 0] * sm[:, 1] * area, n) / tot)
    bad = (sm[:, 1] < .40 * mean[c]) & (area > 1e-5) & (vis[tpoly] > 0)
    return np.bincount(c, area * bad, n) / tot, np.bincount(c, area * bad, n)

def _pack(shape, turn="ANY"):
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, rotate_method=turn, scale=True, margin_method="FRACTION", margin=4 / SIZE, shape_method=shape)
    bpy.ops.object.mode_set(mode="OBJECT")

def _unwrap(ob, names):
    me = ob.data; vis = _visible(ob, names); me.uv_layers.new(name="UVMap"); _select(ob)
    part = np.zeros(len(me.polygons), np.int32); me.attributes["kl_part"].data.foreach_get("value", part)
    cnt = np.zeros(len(me.polygons), np.int32); me.polygons.foreach_get("loop_total", cnt)
    dens = np.array([max(((len(k), v) for k, v in DENSITY.items() if n.startswith(k)), default=(0, 1.0))[1] for n in names], np.float32)
    bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); bm.faces.index_update()
    label = _charts(bm, vis)
    area = np.array([f.calc_area() for f in bm.faces]); vis = np.array(vis, float); me.calc_loop_triangles()
    tri = np.array([t.loops[:] for t in me.loop_triangles]); tpoly = np.array([t.polygon_index for t in me.loop_triangles])
    for attempt in range(TRIES):
        t0 = time.time()
        for e in bm.edges: e.seam = len(e.link_faces) != 2 or label[e.link_faces[0].index] != label[e.link_faces[1].index]
        bm.to_mesh(me)
        bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.unwrap(method="MINIMUM_STRETCH", fill_holes=True, iterations=30, margin=0)
        bpy.ops.object.mode_set(mode="OBJECT")
        uv = np.zeros(len(me.loops) * 2, np.float32); lay = me.uv_layers[0].data; lay.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2); lab = np.array(label); n = lab.max() + 1
        a, b, c = (uv[tri[:, i]] for i in range(3)); d1, d2 = b - a, c - a
        flat = np.bincount(lab[tpoly], abs(d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) / 2, n)
        real = np.bincount(lab, area, n); seen = np.bincount(lab, area * vis, n) / np.maximum(real, 1e-12)
        keep = HIDDEN + (1 - HIDDEN) * np.clip(seen / .15, 0, 1)       # charts nobody sees get few texels
        scale = dens[part] * (np.sqrt(real / np.maximum(flat, 1e-12)) * keep)[lab]
        lay.foreach_set("uv", (uv * np.repeat(scale, cnt)[:, None]).astype(np.float32).ravel())
        _pack("AABB"); over, used, bad = _overlap(me)
        folded = {}
        for f, k in bad.items(): folded[label[f]] = folded.get(label[f], 0) + k
        folded = [l for l, k in folded.items() if k > 24]
        print(f"UV try {attempt}: {len(set(label))} charts, {int((seen < .02).sum())} hidden, {used:.0%} used, {over:.3%} overlap, folded {len(folded)}")
        share, size = _pinched(me, tri, tpoly, lab, vis)
        pinch = [l for l in range(n) if (share[l] > .03 or size[l] > .004) and l not in folded]
        print(f"  pinched {len(pinch)}, area {size.sum():.4f}, {time.time() - t0:.1f}s")
        if not folded + pinch or attempt == TRIES - 1: break
        nxt = max(label) + 1                                           # cut folded charts in two across their long axis
        for l in folded + pinch:
            fs = [f for f in bm.faces if label[f.index] == l]; c = np.array([f.calc_center_median()[:] for f in fs]); c -= c.mean(0)
            if l in pinch:                                             # bent too much for one chart: split by facing
                c = np.array([f.normal[:] for f in fs]); w = area[[f.index for f in fs]]; c -= (c * w[:, None]).sum(0) / w.sum()
            d = c @ np.linalg.eigh(c.T @ c)[1][:, -1]
            for f, x in zip(fs, d):
                if x > 0: label[f.index] = nxt
            nxt += 1
    bm.free(); _pack("CONVEX"); over, used, _ = _overlap(me); print(f"UV final: {used:.0%} used, {over:.3%} overlap")
    for e in me.edges: e.use_seam = False

def _bake_mat():
    m = bpy.data.materials.new("_bake"); m.use_nodes = True; t = m.node_tree; t.nodes.clear()
    out = t.nodes.new("ShaderNodeOutputMaterial"); em = t.nodes.new("ShaderNodeEmission")
    t.links.new(em.outputs[0], out.inputs[0])
    src = {}
    for k, a in (("Col", "Col"), ("Rough", "kl_rough")):
        n = t.nodes.new("ShaderNodeAttribute"); n.attribute_name = a; src[k] = n.outputs["Color"]
    ao = t.nodes.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = AO_DIST; ao.samples = 2
    src["AO"] = ao.outputs["AO"]
    tex = t.nodes.new("ShaderNodeTexImage"); t.nodes.active = tex
    return m, t, em, src, tex

def _bake(ob, kit, what, samples):
    m, t, em, src, tex = kit; sc = bpy.context.scene
    im = bpy.data.images.new("_b", SIZE, SIZE, float_buffer=True, is_data=True); tex.image = im
    t.links.new(src[what], em.inputs["Color"])
    sc.cycles.samples = samples; _select(ob)
    bpy.ops.object.bake(type="EMIT", margin=12, margin_type="EXTEND", use_clear=True)
    px = np.empty(SIZE * SIZE * 4, np.float32); im.pixels.foreach_get(px)
    tex.image = None; bpy.data.images.remove(im)
    return px.reshape(SIZE, SIZE, 4)

def _heal(ao, other=None, steps=16):
    """Texels buried inside another part read black and would bleed into the visible edge: fill them from
    their unburied neighbours, and deeper ones from the other bake. They are only seen when a part moves."""
    ao = ao[..., 0].copy(); ok = ao > .25
    for _ in range(steps):
        num = np.zeros_like(ao); den = np.zeros_like(ao)
        for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            k = np.roll(ok, (dy, dx), (0, 1)); num += np.roll(ao, (dy, dx), (0, 1)) * k; den += k
        new = ~ok & (den > 0); ao[new] = num[new] / den[new]; ok |= new
    ao[~ok] = 1 if other is None else other[..., 0][~ok]
    return ao[..., None]

def _spread(ob, names, prefixes):
    """Temporary copy with the parts matching prefixes moved far from each other."""
    c = ob.copy(); c.hide_render = False; c.data = ob.data.copy(); c.modifiers.clear(); c.parent = None; c.matrix_world = ob.matrix_world.copy()
    bpy.context.scene.collection.objects.link(c); me = c.data
    part = np.zeros(len(me.polygons), np.int32); me.attributes["kl_part"].data.foreach_get("value", part)
    vp = np.zeros(len(me.vertices), np.int32)
    for p in me.polygons: vp[list(p.vertices)] = part[p.index]
    shift = np.array([0 if not _is(n, prefixes) else 20.0 if _is(n, HEAD) else 20.0 * (i + 2) for i, n in enumerate(names)], np.float32)
    co = np.zeros(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3); co[:, 0] += shift[vp]; me.vertices.foreach_set("co", co.ravel()); me.update()
    return c

def _save(name, rgb, path, data):
    im = bpy.data.images.new(name, SIZE, SIZE, alpha=False, is_data=data)
    if not data: rgb = np.where(rgb <= .0031308, rgb * 12.92, 1.055 * np.maximum(rgb, 1e-6) ** (1 / 2.4) - .055)
    px = np.ones((SIZE, SIZE, 4), np.float32); px[..., :3] = np.clip(rgb, 0, 1)
    im.pixels.foreach_set(px.ravel()); im.filepath_raw = path; im.file_format = "PNG"; im.save(); im.pack()
    return im

def _final_material(col, rough):
    m = bpy.data.materials.new("KhoLon_Mat"); m.use_nodes = True; t = m.node_tree
    b = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
    for im, sock, y in ((col, "Base Color", 300), (rough, "Roughness", 0)):
        n = t.nodes.new("ShaderNodeTexImage"); n.image = im; n.location = (-400, y); t.links.new(n.outputs["Color"], b.inputs[sock])
    b.inputs["Subsurface Weight"].default_value = .05; b.inputs["Subsurface Scale"].default_value = .05
    return m

def build(objs, rig, outdir):
    t0 = time.time(); sc = bpy.context.scene; pose = None
    if rig: pose = rig.data.pose_position; rig.data.pose_position = "REST"
    ob, names = _join(list(objs), rig)
    _unwrap(ob, names); t1 = time.time()

    engine = sc.render.engine; hidden = [(o, o.hide_render) for o in sc.objects]
    for o, _ in hidden: o.hide_render = True
    sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False
    kit = _bake_mat(); me = ob.data; me.materials.clear(); me.materials.append(kit[0])
    me.polygons.foreach_set("material_index", [0] * len(me.polygons))
    ob.hide_render = False
    col = _bake(ob, kit, "Col", 8)[..., :3]; rough = _bake(ob, kit, "Rough", 1)[..., :1]
    ob.hide_render = True; ao = []
    for pre in (MOVES, OPENS):
        c = _spread(ob, names, pre); ao.append(_heal(_bake(c, kit, "AO", SAMPLES)[..., :1], *ao))
        d = c.data; bpy.data.objects.remove(c); bpy.data.meshes.remove(d)
    ao = np.clip(.5 * ao[0] + .5 * ao[1], 0, 1)
    occ = AO_STRENGTH * (1 - ao)
    for o, h in hidden: o.hide_render = h
    sc.render.engine = engine

    col = col * (1 - occ + occ * AO_TINT)
    empty = col.sum(-1) <= 0; col[empty] = col[~empty].mean(0)         # no black gutters to bleed in at low mips
    ci = _save("KhoLon_Color", col, os.path.join(outdir, "KhoLon_Color.png"), False)
    ri = _save("KhoLon_Roughness", np.repeat(rough, 3, -1), os.path.join(outdir, "KhoLon_Roughness.png"), True)
    me.materials.clear(); me.materials.append(_final_material(ci, ri)); bpy.data.materials.remove(kit[0])
    for a in ("kl_part", "kl_rough"): me.attributes.remove(me.attributes[a])
    if rig: rig.data.pose_position = pose
    uv = np.zeros(len(me.loops) * 2, np.float32); me.uv_layers[0].data.foreach_get("uv", uv)
    print(f"FINISH KhoLon: {sum(len(p.vertices) - 2 for p in me.polygons)} tris, {len(me.vertices)} verts, "
          f"{len(ob.vertex_groups)} groups, uv {uv.min():.3f}..{uv.max():.3f}, unwrap {t1-t0:.1f}s, bake {time.time()-t1:.1f}s")
    return [ob]
