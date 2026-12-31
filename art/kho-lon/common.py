"""Shared helpers. Owned by the lead; do not edit."""
import bpy, bmesh, math
from mathutils import Vector, Matrix

def hexcol(h, a=1.0):
    h = h.lstrip('#')
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return tuple(f(int(h[i:i+2], 16) / 255) for i in (0, 2, 4)) + (a,)

PAL = {k: hexcol(v) for k, v in dict(
    brown="#B4692F", brown_dark="#6E3A1C", brown_light="#D08A48", cream="#F0C68A",
    pink="#F5A9A2", pink_dark="#E07F7C", blush="#F58F86", comb="#E8493F", comb_dark="#B92C2E",
    beak="#F7B637", beak_dark="#DB8A22", eye="#2B1510", iris="#7A3F1C", white="#FFFDF8",
    mouth="#A8323A", tongue="#F28B8B").items()}

MATS = dict(  # roughness, subsurface weight, coat
    Feather=(0.75, 0.05, 0.0), Skin=(0.5, 0.15, 0.0), Comb=(0.4, 0.12, 0.1),
    Beak=(0.35, 0.05, 0.2), Eye=(0.08, 0.0, 0.6))

def material(name):
    m = bpy.data.materials.get(name)
    if m: return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    rough, sss, coat = MATS[name]
    b.inputs["Roughness"].default_value = rough
    b.inputs["Subsurface Weight"].default_value = sss
    b.inputs["Subsurface Scale"].default_value = 0.05
    b.inputs["Coat Weight"].default_value = coat
    a = nt.nodes.new("ShaderNodeVertexColor"); a.layer_name = "Col"
    nt.links.new(a.outputs["Color"], b.inputs["Base Color"])
    return m

def assign(ob, name):
    ob.data.materials.clear(); ob.data.materials.append(material(name))

def paint(ob, fn):
    """fn(co: Vector, normal: Vector, index: int) -> linear RGBA. Overwrites Col."""
    me = ob.data
    at = me.attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, v in enumerate(me.vertices):
        at.data[i].color = fn(v.co, v.normal, i)

def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] * (1 - t) + b[i] * t for i in range(4))

def smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0))); return t * t * (3 - 2 * t)

def new_object(name, bm):
    """bmesh -> linked, smooth-shaded object. Frees bm."""
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    for p in me.polygons: p.use_smooth = True
    return ob

def ellipsoid(name, c, r, seg=32, rings=20):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ Matrix.Diagonal((*r, 1)), verts=bm.verts)
    return new_object(name, bm)

def apply_mods(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    old = ob.data; name = old.name; ob.modifiers.clear(); ob.data = me
    bpy.data.meshes.remove(old); me.name = name
    return ob

def join(name, obs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    obs[0].name = obs[0].data.name = name
    return obs[0]

def mirror_x(ob, name):
    """Copy mirrored across X=0 with correct normals; attributes are kept."""
    n = ob.copy(); n.data = ob.data.copy(); n.name = n.data.name = name
    bpy.context.scene.collection.objects.link(n)
    n.data.transform(Matrix.Scale(-1, 4, (1, 0, 0))); n.data.flip_normals()
    return n

def tris(obs): return sum(len(p.vertices) - 2 for o in obs for p in o.data.polygons)
