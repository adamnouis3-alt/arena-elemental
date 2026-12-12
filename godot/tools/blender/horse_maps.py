# Bakes the maps tools/blender/horse_paint.py needs from the TRELLIS horse (the GLB before fit_horse.py; the
# fitted mesh keeps its UVs): ao.png (ambient occlusion), cav.png (creases: the geometry's pointiness) and
# pos.png (position + 0.5; blue is the height; unused now). 1024 px, Cycles on the CPU, a few seconds.
#   blender -b --factory-startup --python tools/blender/horse_maps.py -- horse_m1.glb <out_dir>/
import bpy, sys
src, out = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o = [o for o in bpy.data.objects if o.type == 'MESH'][0]
bpy.context.view_layer.objects.active = o; o.select_set(True)
if not o.data.materials:   # a fitted GLB without a material (the new body): give it one so the bakes have a node tree
    mt = bpy.data.materials.new('hide'); mt.use_nodes = True; o.data.materials.append(mt)
bpy.ops.object.shade_smooth()
sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 96
nt = o.data.materials[0].node_tree
outn = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')

def bake(kind, name, data=False):
    img = bpy.data.images.new(name, 1024, 1024, is_data=data)
    n = nt.nodes.new('ShaderNodeTexImage'); n.image = img
    for x in nt.nodes: x.select = False
    n.select = True; nt.nodes.active = n
    bpy.ops.object.bake(type=kind, margin=12)
    img.filepath_raw = out + name + '.png'; img.file_format = 'PNG'; img.save()

bake('AO', 'ao')
g = nt.nodes.new('ShaderNodeNewGeometry'); e = nt.nodes.new('ShaderNodeEmission')
nt.links.new(g.outputs['Pointiness'], e.inputs['Color']); nt.links.new(e.outputs[0], outn.inputs['Surface'])
bake('EMIT', 'cav')
m = nt.nodes.new('ShaderNodeVectorMath'); m.operation = 'ADD'; m.inputs[1].default_value = (0.5, 0.5, 0.5)
nt.links.new(g.outputs['Position'], m.inputs[0]); nt.links.new(m.outputs[0], e.inputs['Color'])
bake('EMIT', 'pos', True)
print("BAKED", out)
