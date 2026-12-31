"""Preview studio: soft warm game-key-art light. setup(scene) adds world, lights and ground."""
import bpy, math
from common import hexcol

GROUND, HORIZON, SKY = hexcol("#A8CF8A"), hexcol("#F8E9CC"), hexcol("#BFE2EE")

def _node(m, kind, **inputs):
    n = m.nodes.new(kind)
    for k, v in inputs.items(): n.inputs[k].default_value = v
    return n

def _world(sc):
    w = bpy.data.worlds.new("Studio"); sc.world = w; w.use_nodes = True
    t = w.node_tree; t.nodes.clear(); L = t.links.new
    out = t.nodes.new("ShaderNodeOutputWorld")
    # Lighting colour: warm neutral. The camera sees a cream-to-sky gradient instead.
    amb = _node(t, "ShaderNodeBackground", Color=(1.0, .93, .86, 1), Strength=.52)
    see = _node(t, "ShaderNodeBackground", Strength=1.0)
    geo = t.nodes.new("ShaderNodeTexCoord"); xyz = t.nodes.new("ShaderNodeSeparateXYZ")
    ramp = t.nodes.new("ShaderNodeValToRGB"); ramp.color_ramp.interpolation = "EASE"
    a, b = ramp.color_ramp.elements
    a.position, a.color, b.position, b.color = 0.0, HORIZON, .30, SKY
    L(geo.outputs["Generated"], xyz.inputs[0]); L(xyz.outputs["Z"], ramp.inputs[0]); L(ramp.outputs[0], see.inputs["Color"])
    lp = t.nodes.new("ShaderNodeLightPath"); mix = t.nodes.new("ShaderNodeMixShader")
    L(lp.outputs["Is Camera Ray"], mix.inputs[0]); L(amb.outputs[0], mix.inputs[1]); L(see.outputs[0], mix.inputs[2])
    L(mix.outputs[0], out.inputs[0])

def _sun(sc, name, energy, color, rot, angle, shadow=True):
    d = bpy.data.lights.new(name, "SUN"); d.energy = energy; d.color = color; d.angle = math.radians(angle); d.use_shadow = shadow
    o = bpy.data.objects.new(name, d); o.rotation_euler = [math.radians(a) for a in rot]
    sc.collection.objects.link(o); return o

def _ground(sc):
    me = bpy.data.meshes.new("Ground"); n, r = 64, 60
    me.from_pydata([(r * math.cos(i * math.tau / n), r * math.sin(i * math.tau / n), 0) for i in range(n)], [], [range(n)])
    g = bpy.data.objects.new("Ground", me); sc.collection.objects.link(g)
    m = bpy.data.materials.new("Ground"); m.use_nodes = True; me.materials.append(m)
    t = m.node_tree; t.nodes.clear(); L = t.links.new
    out = t.nodes.new("ShaderNodeOutputMaterial"); mix = t.nodes.new("ShaderNodeMixShader")
    dif = _node(t, "ShaderNodeBsdfDiffuse", Color=GROUND); em = _node(t, "ShaderNodeEmission", Color=HORIZON)
    pos = t.nodes.new("ShaderNodeNewGeometry"); ln = t.nodes.new("ShaderNodeVectorMath"); ln.operation = "LENGTH"
    mr = _node(t, "ShaderNodeMapRange"); mr.interpolation_type = "SMOOTHSTEP"
    mr.inputs["From Min"].default_value = 1.6; mr.inputs["From Max"].default_value = 9.0
    L(pos.outputs["Position"], ln.inputs[0]); L(ln.outputs["Value"], mr.inputs["Value"])
    L(mr.outputs["Result"], mix.inputs[0]); L(dif.outputs[0], mix.inputs[1]); L(em.outputs[0], mix.inputs[2]); L(mix.outputs[0], out.inputs[0])
    return g

def setup(sc):
    _world(sc)
    _sun(sc, "Key", 2.25, (1, .95, .86), (48, 0, -38), 20)
    _sun(sc, "Fill", .5, (.95, .95, 1), (72, 0, 50), 60, False)
    _sun(sc, "Rim", 1.6, (1, .90, .74), (68, 0, 155), 12)
    _ground(sc)
    sc.view_settings.look = "None"; sc.view_settings.exposure = 0; sc.view_settings.gamma = 1
