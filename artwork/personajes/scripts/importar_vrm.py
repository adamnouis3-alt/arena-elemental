# Importa un VRM de VRoid a un .blend nuevo con el importador glTF de Blender (sin complemento VRM).
# Se pierden los muelles (pelo/ropa) y los materiales MToon, pero quedan mallas, esqueleto y texturas.
# Uso: blender -b --factory-startup --python importar_vrm.py -- <vrm> <salida.blend> <carpeta_capturas>
import bpy, sys, os, shutil, tempfile, math
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
vrm, out, caps = a[0], a[1], a[2]
os.makedirs(caps, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
glb = os.path.join(tempfile.gettempdir(), "vrm_import.glb")
shutil.copyfile(vrm, glb)  # un VRM es un glb: solo cambia la extensión
# TEMPERANCE: cada hueso apunta a su hijo, así el esqueleto queda como una cadena de articulaciones
bpy.ops.import_scene.gltf(filepath=glb, bone_heuristic="TEMPERANCE")
os.remove(glb)

# esqueleto legible: sin las esferas de forma de hueso, huesos unidos y los del cuerpo aparte
for o in list(bpy.data.objects):
    if o.type == "MESH" and o.name.startswith("Icosphere"): bpy.data.objects.remove(o)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
arm.name = arm.data.name = "Esqueleto"
arm.data.display_type = "OCTAHEDRAL"; arm.show_in_front = True
for pb in arm.pose.bones: pb.custom_shape = None
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for e in arm.data.edit_bones:  # unir al padre si el hueso empieza donde acaba el padre
    if e.parent and (e.head - e.parent.tail).length < 1e-3: e.use_connect = True
bpy.ops.object.mode_set(mode="OBJECT")
cuerpo = arm.data.collections.new("Cuerpo"); resto = arm.data.collections.new("Pelo y ropa")
for b in arm.data.bones:
    (cuerpo if b.name.startswith("J_Bip") else resto).assign(b)
for c in list(arm.data.collections):
    if c not in (cuerpo, resto): arm.data.collections.remove(c)
resto.is_visible = False
print("HUESOS_CUERPO", len(cuerpo.bones), "OTROS", len(resto.bones))

# resumen: mallas, triángulos, huesos y materiales
tris = 0
for o in bpy.context.scene.objects:
    if o.type == "MESH":
        o.data.calc_loop_triangles()
        n = len(o.data.loop_triangles); tris += n
        print("MALLA", o.name, n, "tri", [m.name for m in o.data.materials if m])
    elif o.type == "ARMATURE":
        print("ESQUELETO", o.name, len(o.data.bones), "huesos")
print("TOTAL_TRI", tris, "MATERIALES", len(bpy.data.materials), "IMAGENES", len(bpy.data.images))

bpy.ops.wm.save_as_mainfile(filepath=out)

# capturas: frente, lado, espalda y cara (el VRM mira hacia -Y en Blender tras importar)
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x, sc.render.resolution_y = 900, 1200
sc.render.film_transparent = False
w = bpy.data.worlds.new("Fondo"); sc.world = w
w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.58, 0.65, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 1.2
sun = bpy.data.objects.new("Sol", bpy.data.lights.new("Sol", "SUN")); sc.collection.objects.link(sun)
sun.data.energy = 3; sun.rotation_euler = (math.radians(50), 0, math.radians(30))
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); sc.collection.objects.link(cam); sc.camera = cam

ms = [o for o in sc.objects if o.type == "MESH"]
pts = [o.matrix_world @ Vector(c) for o in ms for c in o.bound_box]
top = max(p.z for p in pts)
def shot(name, d, h, look, lens):
    cam.data.lens = lens
    cam.location = Vector(look) + Vector(d)
    cam.rotation_euler = (Vector(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(caps, name + ".png")
    bpy.ops.render.render(write_still=True)
mid = (0, 0, top * 0.5); face = (0, 0, top - 0.12)
shot("frente", (0, -5, 0), 0, mid, 50)
shot("lado", (5, 0, 0), 0, mid, 50)
shot("espalda", (0, 5, 0), 0, mid, 50)
shot("cara", (0, -1.0, 0), 0, face, 60)
shot("cara_lado", (1.0, 0, 0), 0, face, 60)

# prueba de articulaciones: brazos abajo, codo, rodilla y cabeza doblados (no se guarda en el .blend)
from mathutils import Euler
def rot(n, x=0, y=0, z=0):
    pb = arm.pose.bones.get(n)
    if pb: pb.rotation_mode = "XYZ"; pb.rotation_euler = Euler((math.radians(x), math.radians(y), math.radians(z)))
    else: print("FALTA_HUESO", n)
rot("J_Bip_L_UpperArm", 0, 0, -60); rot("J_Bip_R_UpperArm", 0, 0, 60)
rot("J_Bip_L_LowerArm", 0, 0, -70); rot("J_Bip_R_LowerArm", 0, 0, 70)
rot("J_Bip_L_UpperLeg", 40, 0, 0); rot("J_Bip_L_LowerLeg", -70, 0, 0)
rot("J_Bip_C_Head", 0, 0, 25)
bpy.context.view_layer.update()
shot("pose_prueba", (3.5, -3.5, 0), 0, mid, 50)
shot("pose_frente", (0, -5, 0), 0, mid, 50)
print("CAPTURAS_OK")
