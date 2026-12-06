# Vista previa de las armas: importa assets/armas/<base>*.glb, las pone en fila (Normal arriba, Mítico abajo)
# sobre fondo oscuro, renderiza un PNG con Eevee y guarda un .blend para mirarlas en 3D.
# Uso: blender -b --factory-startup -P tools/blender/preview.py -- <carpeta_glb> <base> <salida.png> [detalle]
import bpy, sys, os, math

args = sys.argv[sys.argv.index("--") + 1:]
SRC, BASE, OUT = args[0], args[1], args[2]
DETAIL = len(args) > 3 and args[3] == "detalle"

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)

ids = [BASE] + ["%s_r%d" % (BASE, i) for i in range(1, 6)]
for row, rid in enumerate(ids):
    p = os.path.join(SRC, rid + ".glb")
    if not os.path.exists(p):
        continue
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=p)
    new = [o for o in bpy.data.objects if o not in before]
    root = bpy.data.objects.new(rid, None)
    bpy.context.scene.collection.objects.link(root)
    for o in new:
        if o.parent is None:
            o.parent = root
    # hoja hacia la derecha, filas de arriba abajo
    root.rotation_euler = (0, math.radians(90), 0) # +Z (punta) → +X
    root.location = (-0.24, 0, (2.5 - row) * 0.145)

sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
sc.render.resolution_x = 1600
sc.render.resolution_y = 900
sc.render.film_transparent = False
try:
    sc.eevee.use_bloom = True
except Exception:
    pass
w = bpy.data.worlds.new("fondo")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.012, 0.01, 0.025, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
sc.world = w
# luces de estudio
for nm, loc, e in (("Key", (0.5, -1.5, 1.2), 60), ("Rim", (-1.0, 1.2, 0.8), 40), ("Fill", (0.0, -1.0, -0.6), 15)):
    ld = bpy.data.lights.new(nm, "AREA")
    ld.energy = e
    ld.size = 1.2
    lo = bpy.data.objects.new(nm, ld)
    lo.location = loc
    sc.collection.objects.link(lo)
    d = lo.location
    lo.rotation_euler = (math.atan2(math.hypot(d.x, d.y), d.z), 0, math.atan2(d.y, d.x) + math.pi / 2)
cd = bpy.data.cameras.new("Cam")
cd.lens = 50
cam = bpy.data.objects.new("Cam", cd)
sc.collection.objects.link(cam)
if DETAIL: # primer plano de guarda y empuñadura
    cam.location = (-0.32, -0.75, 0.0)
    cd.lens = 60
else:
    span = {"daga": (-0.2, 0.34), "katana": (-0.33, 0.8), "espada": (-0.3, 0.76), "mandoble": (-0.42, 1.08), "hacha": (-0.3, 0.86), "lanza": (-0.38, 1.3)}.get(BASE, (-0.33, 0.8))
    ln = span[1] - span[0]
    mid = (span[0] + span[1]) / 2
    for o in bpy.data.objects:
        if o.type == "EMPTY" and o.parent is None:
            o.location.x = -mid
    sp = {"daga": 0.09, "katana": 0.145, "espada": 0.19, "mandoble": 0.27, "hacha": 0.46, "lanza": 0.17}.get(BASE, 0.145)
    d = max(ln * 1.5, (6 * sp + 0.04) / 0.405)
    cam.location = (0.0, -d, 0.0)
    for o in bpy.data.objects:
        if o.type == "EMPTY" and o.parent is None:
            o.location.z = o.location.z / 0.145 * sp
cam.rotation_euler = (math.radians(90), 0, 0)
sc.camera = cam
# compositor: resplandor (glare) para que brillen como en un anime
try: # Blender 5: el compositor es un grupo de nodos de la escena
    ng = bpy.data.node_groups.new("Comp", "CompositorNodeTree")
    ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    rl = ng.nodes.new("CompositorNodeRLayers")
    gl = ng.nodes.new("CompositorNodeGlare")
    out = ng.nodes.new("NodeGroupOutput")
    for k, v in (("glare_type", "FOG_GLOW"), ("quality", "HIGH")):
        if hasattr(gl, k):
            setattr(gl, k, v)
    for inp in gl.inputs: # en 5.x los ajustes son entradas
        if inp.name == "Type":
            inp.default_value = "Fog Glow"
        elif inp.name == "Strength":
            inp.default_value = 0.8
        elif inp.name == "Threshold":
            inp.default_value = 0.6
        elif inp.name == "Size":
            inp.default_value = 0.6
    ng.links.new(rl.outputs[0], gl.inputs[0])
    ng.links.new(gl.outputs[0], out.inputs[0])
    sc.compositing_node_group = ng
except Exception as ex:
    print("sin glare:", ex)
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.splitext(OUT)[0] + ".blend")
print("PREVIEW", OUT)
