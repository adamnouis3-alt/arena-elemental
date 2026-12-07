# Body of one TRELLIS orc + head of another, one mesh, one atlas; bakes the colour and the maps the shade map needs
# (ao.png, cav.png, pos.png like tools/blender/horse_maps.py). Both inputs are scaled to 1.8 m, feet at 0.
#   blender -b --factory-startup --python tools/orc_ai/orc_merge.py -- <body.glb> <head.glb|-> <cut_height> <out_dir>/
# head "-" keeps the body's own head (just the re-unwrap and bakes).
import bpy, bmesh, sys
from mathutils import Vector
body_p, head_p, cut, out = sys.argv[sys.argv.index("--") + 1:][:4]
cut = float(cut)
bpy.ops.wm.read_factory_settings(use_empty=True)

def load(p):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=p)
    o = [o for o in bpy.data.objects if o not in before and o.type == 'MESH'][0]
    bpy.context.view_layer.update()
    o.data.transform(o.matrix_world); o.matrix_world.identity()
    vs = [v.co for v in o.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    s = 1.8 / (hi.z - lo.z)
    for v in o.data.vertices:
        v.co = Vector(((v.co.x - (lo.x + hi.x) / 2) * s, v.co.y * s, (v.co.z - lo.z) * s))
    return o

def neck(o, z, band=0.012):
    pts = [v.co for v in o.data.vertices if abs(v.co.z - z) < band]
    xs = sorted(p.x for p in pts); ys = [p.y for p in pts]
    return (xs[int(len(xs) * 0.95)] - xs[int(len(xs) * 0.05)]), sum(ys) / len(ys)

def cut_mesh(o, keep_below, z):
    bm = bmesh.new(); bm.from_mesh(o.data)
    gone = [f for f in bm.faces if (max(v.co.z for v in f.verts) > z) == keep_below]
    bmesh.ops.delete(bm, geom=gone, context='FACES')
    bm.to_mesh(o.data); bm.free()

import numpy as np
def tex_of(o):
    for m in o.data.materials:
        for n in m.node_tree.nodes:
            if n.type == 'TEX_IMAGE' and n.image: return n.image
def px(img, w, h):
    img = img.copy(); img.scale(w, h)
    a = np.empty(w * h * 4, np.float32); img.pixels.foreach_get(a); return a.reshape(h, w, 4)
def squeeze_uv(o, u0, du):
    for d in o.data.uv_layers[0].data: d.uv = (u0 + d.uv[0] * du, d.uv[1])
A = load(body_p)
TW, TH = (2048, 1024) if head_p != '-' else (1024, 1024)
TA = tex_of(A)
TB = None
if head_p != '-':
    TB = None
    B = load(head_p)
    wa, ya = neck(A, cut); wb, yb = neck(B, cut)
    k = wa / wb
    print('neck widths', round(wa, 3), round(wb, 3), 'scale', round(k, 3))
    for v in B.data.vertices: # the head scaled about its neck to fit the body's neck
        v.co = Vector((v.co.x * k, (v.co.y - yb) * k + ya, (v.co.z - cut) * k + cut))
    TB = tex_of(B)
    squeeze_uv(A, 0.0, 0.5); squeeze_uv(B, 0.5, 0.5) # body on the left half of the atlas, head on the right
    cut_mesh(A, True, cut + 0.01)
    cut_mesh(B, False, cut - 0.01)
    bpy.ops.object.select_all(action='DESELECT')
    A.select_set(True); B.select_set(True); bpy.context.view_layer.objects.active = A
    bpy.ops.object.join()
o = A
color = bpy.data.images.new('color', TW, TH)
if TB is not None:
    color.pixels.foreach_set(np.concatenate([px(TA, 1024, 1024), px(TB, 1024, 1024)], 1).ravel())
else:
    color.pixels.foreach_set(px(TA, 1024, 1024).ravel())
color.filepath_raw = out + 'color.png'; color.file_format = 'PNG'; color.save()
bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
bpy.ops.object.shade_smooth()
sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 64
o.data.uv_layers.active = o.data.uv_layers[0]
def bake(kind, name, data=False, emit_from=None):
    img = bpy.data.images.new(name, TW, TH, is_data=data)
    for m in o.data.materials:
        nt = m.node_tree
        outn = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')
        if emit_from:
            e = nt.nodes.new('ShaderNodeEmission'); src = emit_from(nt)
            nt.links.new(src, e.inputs['Color']); nt.links.new(e.outputs[0], outn.inputs['Surface'])
        n = nt.nodes.new('ShaderNodeTexImage'); n.image = img
        for x in nt.nodes: x.select = False
        n.select = True; nt.nodes.active = n
    if kind == 'DIFFUSE':
        bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'}, margin=8)
    else:
        bpy.ops.object.bake(type=kind, margin=8)
    img.filepath_raw = out + name + '.png'; img.file_format = 'PNG'; img.save()

bake('AO', 'ao')
def geo(nt, key):
    g = nt.nodes.new('ShaderNodeNewGeometry'); return g.outputs[key]
bake('EMIT', 'cav', emit_from=lambda nt: geo(nt, 'Pointiness'))
def pos(nt):
    m = nt.nodes.new('ShaderNodeVectorMath'); m.operation = 'MULTIPLY_ADD'
    m.inputs[1].default_value = (0.5, 0.5, 0.5); m.inputs[2].default_value = (0.5, 0.5, 0.0)
    nt.links.new(geo(nt, 'Position'), m.inputs[0]); return m.outputs[0]
bake('EMIT', 'pos', True, emit_from=pos)
# export: the atlas UV only, one plain material with the baked colour
mat = bpy.data.materials.new('Orc_AI'); mat.use_nodes = True
nt = mat.node_tree; bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
t = nt.nodes.new('ShaderNodeTexImage'); t.image = color; nt.links.new(t.outputs[0], bsdf.inputs['Base Color'])
o.data.materials.clear(); o.data.materials.append(mat)
bpy.ops.export_scene.gltf(filepath=out + 'merged.glb', use_selection=True, export_format='GLB')
print('MERGED', len(o.data.vertices), 'verts', len(o.data.polygons), 'faces')
