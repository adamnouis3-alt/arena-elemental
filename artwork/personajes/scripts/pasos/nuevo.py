# NUEVO: escena vacía para empezar el personaje desde cero, luz de anime y motor EEVEE.
import bpy, math, os, sys
sys.path.insert(0, bpy.path.abspath("//scripts")) # junto al .blend
import pj

# todo fuera: objetos, mallas, materiales, imágenes, textos viejos...
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
for col in (bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.images, bpy.data.curves,
            bpy.data.metaballs, bpy.data.cameras, bpy.data.lights, bpy.data.actions):
    for d in list(col):
        col.remove(d)
for c in list(bpy.data.collections):
    bpy.data.collections.remove(c)
for t in list(bpy.data.texts):
    if t.name != "nuevo.py":
        bpy.data.texts.remove(t)
bpy.ops.outliner.orphans_purge(do_recursive=True)

sc = bpy.context.scene
try:
    sc.render.engine = "BLENDER_EEVEE"
except TypeError:
    sc.render.engine = "BLENDER_EEVEE_NEXT"
sc.view_settings.view_transform = "Standard" # colores tal cual, sin el filtro fotográfico
sc.view_settings.look = "None"
sc.render.filter_size = 1.2 # bordes limpios
sc.unit_settings.system = "METRIC"

# luz principal del anime: sol desde arriba a la izquierda y algo delante
sol = bpy.data.objects.new("Sol", bpy.data.lights.new("Sol", "SUN"))
sol.data.energy = 3.0
sol.data.angle = math.radians(2)
sol.rotation_euler = (math.radians(50), math.radians(-25), math.radians(-30))
pj.link(sol, "Escena")
w = bpy.data.worlds.get("Mundo") or bpy.data.worlds.new("Mundo")
sc.world = w
w.use_nodes = True
bg = w.node_tree.nodes.get("Background") or w.node_tree.nodes.new("ShaderNodeBackground")
bg.inputs["Color"].default_value = (0.32, 0.33, 0.38, 1)
bg.inputs["Strength"].default_value = 1.0

win, area, reg = pj.view3d()
area.spaces.active.shading.type = "MATERIAL"
area.spaces.active.overlay.show_relationship_lines = False
os.makedirs(pj.RAIZ, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(pj.RAIZ, "heroe.blend"))
print("ESCENA NUEVA", bpy.data.filepath)
