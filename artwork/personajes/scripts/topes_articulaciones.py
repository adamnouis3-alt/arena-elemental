# Topes de articulaciones humanas para un esqueleto importado de VRoid (huesos J_Bip_*).
# 1) Renombra los huesos del cuerpo a los nombres del perfil humanoide de Godot, los mismos que
#    base/esqueleto_humanoide.blend, para compartir animaciones.
# 2) Endereza el giro (roll) de cada hueso: brazos, manos y pies con Z hacia arriba; columna y piernas con Z
#    hacia delante. Así los ejes locales significan lo mismo en todos los huesos.
# 3) Pone a cada articulación un Limit Rotation (en espacio local) y los mismos topes para la IK.
# Uso: blender -b <archivo.blend> --python topes_articulaciones.py -- [carpeta_capturas]
import bpy, sys, os, math
from mathutils import Vector, Euler

arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")

# --- 1) nombres de Godot -------------------------------------------------------------------------
NOM = {"Hips": "Hips", "Spine": "Spine", "Chest": "Chest", "UpperChest": "UpperChest", "Neck": "Neck", "Head": "Head"}
for vr, go in (("Shoulder", "Shoulder"), ("UpperArm", "UpperArm"), ("LowerArm", "LowerArm"), ("Hand", "Hand"),
               ("UpperLeg", "UpperLeg"), ("LowerLeg", "LowerLeg"), ("Foot", "Foot"), ("ToeBase", "Toes"),
               ("Thumb1", "ThumbMetacarpal"), ("Thumb2", "ThumbProximal"), ("Thumb3", "ThumbDistal")):
    NOM["L_" + vr] = "Left" + go; NOM["R_" + vr] = "Right" + go
for d in ("Index", "Middle", "Ring", "Little"):
    for i, f in ((1, "Proximal"), (2, "Intermediate"), (3, "Distal")):
        NOM["L_%s%d" % (d, i)] = "Left" + d + f; NOM["R_%s%d" % (d, i)] = "Right" + d + f
ren = 0
for b in arm.data.bones:
    for pre in ("J_Bip_C_", "J_Bip_"):
        if b.name.startswith(pre) and b.name[len(pre):] in NOM:
            b.name = NOM[b.name[len(pre):]]; ren += 1; break  # Blender renombra también los grupos de vértices
print("RENOMBRADOS", ren)

# --- 2) roll coherente --------------------------------------------------------------------------
ARRIBA, DELANTE = Vector((0, 0, 1)), Vector((0, -1, 0))
def horizontal(n):  # brazos, manos, dedos y pies: Z local hacia arriba
    return any(k in n for k in ("Shoulder", "Arm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little", "Foot", "Toes"))
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for e in arm.data.edit_bones:
    if e.name in NOM.values(): e.align_roll(ARRIBA if horizontal(e.name) else DELANTE)
bpy.ops.object.mode_set(mode="OBJECT")

# --- 3) topes (grados, ejes locales) ----------------------------------------------------------------
# Columna, cuello, cabeza y piernas: X+ dobla hacia delante, Y gira sobre sí mismo, Z inclina de lado.
# Brazos (Z arriba): X+ sube el brazo en los dos lados; Z+ lo lleva atrás en el izquierdo y delante en el derecho.
# Pie: X+ sube la punta. Dedos de la mano: X- cierra el puño.
T = {
    "Spine": ((-20, 30), (-25, 25), (-20, 20)), "Chest": ((-15, 25), (-20, 20), (-15, 15)),
    "UpperChest": ((-10, 20), (-15, 15), (-10, 10)), "Neck": ((-40, 45), (-45, 45), (-30, 30)),
    "Head": ((-30, 30), (-40, 40), (-25, 25)),
}
for L, s in (("Left", 1), ("Right", -1)):
    def lado(a, b):  # rango en Z para el lado izquierdo; en el derecho se refleja
        return (a, b) if s == 1 else (-b, -a)
    T[L + "Shoulder"] = ((-10, 30), (-10, 10), lado(-20, 15))
    T[L + "UpperArm"] = ((-85, 95), (-90, 90), lado(-130, 40))
    T[L + "LowerArm"] = ((-5, 5), (-80, 80), lado(-150, 0))
    T[L + "Hand"] = ((-80, 70), (-10, 10), lado(-30, 30))
    T[L + "UpperLeg"] = ((-30, 120), (-40, 40), lado(-30, 45) if s == 1 else (-45, 30))
    T[L + "LowerLeg"] = ((-150, 0), (-10, 10), (-3, 3))
    T[L + "Foot"] = ((-50, 20), (-20, 20), (-30, 30))
    T[L + "Toes"] = ((-40, 60), (0, 0), (-5, 5))
    for n in ("ThumbMetacarpal", "ThumbProximal", "ThumbDistal"):
        T[L + n] = ((-50, 50), (-30, 30), (-50, 50))
    for d in ("Index", "Middle", "Ring", "Little"):
        T[L + d + "Proximal"] = ((-90, 20), (-5, 5), (-20, 20))
        T[L + d + "Intermediate"] = ((-100, 0), (0, 0), (-3, 3))
        T[L + d + "Distal"] = ((-80, 0), (0, 0), (-3, 3))

r = math.radians
con = 0
for pb in arm.pose.bones:
    lim = T.get(pb.name)
    if not lim: continue
    pb.rotation_mode = "XYZ"
    for c in [c for c in pb.constraints if c.type == "LIMIT_ROTATION"]: pb.constraints.remove(c)
    c = pb.constraints.new("LIMIT_ROTATION"); c.name = "Tope humano"
    c.owner_space = "LOCAL"; c.euler_order = "XYZ"
    c.use_transform_limit = True  # al girar a mano en Blender, el valor también se queda en el tope
    (c.min_x, c.max_x), (c.min_y, c.max_y), (c.min_z, c.max_z) = [(r(a), r(b)) for a, b in lim]
    c.use_limit_x = c.use_limit_y = c.use_limit_z = True
    for ax, (a, b) in zip("xyz", lim):  # los mismos topes para la cinemática inversa
        setattr(pb, "use_ik_limit_" + ax, True)
        setattr(pb, "ik_min_" + ax, r(a)); setattr(pb, "ik_max_" + ax, r(b))
    con += 1
print("TOPES", con)
bpy.ops.wm.save_mainfile()

# --- prueba: pose natural (debe verse) y pose imposible (debe quedarse en los topes) --------------------
a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if not a: sys.exit()
caps = a[0]; os.makedirs(caps, exist_ok=True)
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE"; sc.render.resolution_x, sc.render.resolution_y = 900, 1200
w = bpy.data.worlds.new("Fondo"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.58, 0.65, 1)
sun = bpy.data.objects.new("Sol", bpy.data.lights.new("Sol", "SUN")); sc.collection.objects.link(sun)
sun.data.energy = 3; sun.rotation_euler = (r(50), 0, r(30))
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); sc.collection.objects.link(cam); sc.camera = cam
def shot(name, d, look=(0, 0, 0.9)):
    cam.location = Vector(look) + Vector(d)
    cam.rotation_euler = (Vector(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(caps, name + ".png"); bpy.ops.render.render(write_still=True)
def pose(d):
    for pb in arm.pose.bones: pb.rotation_euler = (0, 0, 0)
    for n, (x, y, z) in d.items(): arm.pose.bones[n].rotation_euler = Euler((r(x), r(y), r(z)))
    bpy.context.view_layer.update()
# natural: brazos abajo, codo izq doblado hacia delante, muslo izq adelante con rodilla doblada, cabeza girada
pose({"LeftUpperArm": (-75, 0, 0), "RightUpperArm": (-75, 0, 0), "LeftLowerArm": (0, 0, -90), "RightLowerArm": (0, 0, 45),
      "LeftUpperLeg": (60, 0, 0), "LeftLowerLeg": (-90, 0, 0), "Head": (0, 30, 0), "Spine": (15, 0, 0),
      "LeftIndexProximal": (-80, 0, 0), "LeftMiddleProximal": (-80, 0, 0)})
shot("topes_natural_frente", (0, -4.5, 0)); shot("topes_natural_lado", (4.5, 0, 0))
# imposible: rodilla y codo al revés, cabeza 180°, muslo 170° atrás; los topes deben frenarlo
pose({"LeftLowerLeg": (90, 0, 0), "RightLowerLeg": (0, 0, 90), "LeftLowerArm": (0, 0, 120), "RightLowerArm": (0, 0, -120),
      "Head": (0, 180, 0), "RightUpperLeg": (-170, 0, 0), "Neck": (90, 0, 0)})
shot("topes_imposible_frente", (0, -4.5, 0)); shot("topes_imposible_lado", (4.5, 0, 0))
print("CAPTURAS_OK")
