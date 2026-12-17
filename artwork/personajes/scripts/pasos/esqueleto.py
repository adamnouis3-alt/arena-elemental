# ESQUELETO humanoide reutilizable (pose en T, 1,70 m, proporciones anime).
# Los huesos llevan los nombres del perfil humanoide de Godot (SkeletonProfileHumanoid): así cualquier
# personaje hecho con este esqueleto comparte animaciones en el juego sin tener que renombrar nada.
# El personaje mira hacia -Y; su izquierda es +X.
import bpy, sys
sys.path.insert(0, bpy.path.abspath("//scripts")) # junto al .blend
import pj
from mathutils import Vector

viejo = bpy.data.objects.get("Esqueleto")
if viejo is not None:
    bpy.data.objects.remove(viejo, do_unlink=True)

HUESOS = [] # (nombre, padre, cabeza, cola, deforma, eje Z del hueso)
ARRIBA, DELANTE = (0, 0, 1), (0, -1, 0)


def hueso(n, padre, cab, cola, deforma=True, z=DELANTE):
    HUESOS.append((n, padre, Vector(cab), Vector(cola), deforma, Vector(z)))


# raíz en el suelo (mueve al personaje entero), columna, cuello y cabeza
hueso("Root", None, (0, 0, 0), (0, 0, 0.12), False)
hueso("Hips", "Root", (0, 0.0, 0.93), (0, 0, 1.03))
hueso("Spine", "Hips", (0, 0, 1.03), (0, 0, 1.14))
hueso("Chest", "Spine", (0, 0, 1.14), (0, 0, 1.25))
hueso("UpperChest", "Chest", (0, 0, 1.25), (0, 0.01, 1.37))
hueso("Neck", "UpperChest", (0, 0.01, 1.37), (0, 0.006, 1.485))
hueso("Head", "Neck", (0, 0.006, 1.485), (0, 0.006, 1.70))
hueso("Jaw", "Head", (0, 0.0, 1.525), (0, -0.06, 1.475), False)
for s, L in ((1, "Left"), (-1, "Right")):
    X = lambda x: x * s
    hueso(L + "Eye", "Head", (X(0.034), -0.07, 1.565), (X(0.034), -0.1, 1.565), False)
    # brazo
    hueso(L + "Shoulder", "UpperChest", (X(0.025), 0.006, 1.365), (X(0.16), 0.0, 1.36), z=ARRIBA)
    hueso(L + "UpperArm", L + "Shoulder", (X(0.16), 0, 1.36), (X(0.43), 0.004, 1.36), z=ARRIBA)
    hueso(L + "LowerArm", L + "UpperArm", (X(0.43), 0.004, 1.36), (X(0.665), 0, 1.358), z=ARRIBA)
    hueso(L + "Hand", L + "LowerArm", (X(0.665), 0, 1.358), (X(0.752), -0.008, 1.355), z=ARRIBA)
    # pulgar
    p = [(0.685, -0.024, 1.351), (0.713, -0.047, 1.346), (0.738, -0.062, 1.343), (0.762, -0.074, 1.34)]
    for k, n in enumerate(("Metacarpal", "Proximal", "Distal")):
        hueso(L + "Thumb" + n, L + "Hand" if k == 0 else L + "Thumb" + ("Metacarpal", "Proximal")[k - 1],
              (X(p[k][0]), p[k][1], p[k][2]), (X(p[k + 1][0]), p[k + 1][1], p[k + 1][2]), z=ARRIBA)
    # cuatro dedos: (nombre, separación y, base x, largo de cada falange)
    for dedo, y, x0, largos in (("Index", -0.031, 0.752, (0.037, 0.024, 0.02)), ("Middle", -0.01, 0.755, (0.041, 0.026, 0.021)),
                                ("Ring", 0.011, 0.752, (0.038, 0.025, 0.02)), ("Little", 0.031, 0.745, (0.03, 0.019, 0.017))):
        x = x0
        padre = L + "Hand"
        for n, lg in zip(("Proximal", "Intermediate", "Distal"), largos):
            hueso(L + dedo + n, padre, (X(x), y, 1.355), (X(x + lg), y, 1.354), z=ARRIBA)
            padre = L + dedo + n
            x += lg
    # pierna
    hueso(L + "UpperLeg", "Hips", (X(0.09), 0, 0.9), (X(0.095), -0.004, 0.5))
    hueso(L + "LowerLeg", L + "UpperLeg", (X(0.095), -0.004, 0.5), (X(0.1), 0.018, 0.092))
    hueso(L + "Foot", L + "LowerLeg", (X(0.1), 0.018, 0.092), (X(0.1), -0.095, 0.025), z=ARRIBA)
    hueso(L + "Toes", L + "Foot", (X(0.1), -0.095, 0.025), (X(0.1), -0.16, 0.022), z=ARRIBA)
    # como en el cuerpo humano: huesos de giro (el antebrazo gira la muñeca con el radio y el cúbito;
    # el brazo y el muslo giran sobre sí mismos sin retorcer el hombro ni la cadera)
    hueso(L + "UpperArmTwist", L + "UpperArm", (X(0.295), 0.002, 1.36), (X(0.43), 0.004, 1.36), z=ARRIBA)
    hueso(L + "LowerArmTwist", L + "LowerArm", (X(0.55), 0.002, 1.359), (X(0.665), 0, 1.358), z=ARRIBA)
    hueso(L + "UpperLegTwist", L + "UpperLeg", (X(0.0925), -0.002, 0.7), (X(0.095), -0.004, 0.5))
    hueso(L + "LowerLegTwist", L + "LowerLeg", (X(0.0975), 0.007, 0.3), (X(0.1), 0.018, 0.092))
    # los cinco dedos del pie, con dos falanges cada uno (el gordo por dentro)
    for dedo, x, y0, largos in (("BigToe", 0.08, -0.105, (0.026, 0.024)), ("SecondToe", 0.093, -0.105, (0.02, 0.02)),
                                ("ThirdToe", 0.104, -0.1, (0.019, 0.018)), ("FourthToe", 0.114, -0.095, (0.017, 0.016)),
                                ("LittleToe", 0.123, -0.088, (0.014, 0.013))):
        y = y0
        padre = L + "Toes"
        for n, lg in zip(("Proximal", "Distal"), largos):
            hueso(L + dedo + n, padre, (X(x), y, 0.021), (X(x), y - lg, 0.019), z=ARRIBA)
            padre = L + dedo + n
            y -= lg

arm = bpy.data.armatures.new("Esqueleto")
arm.display_type = "OCTAHEDRAL"
o = bpy.data.objects.new("Esqueleto", arm)
o.show_in_front = True
pj.link(o)
pj.activo(o)
bpy.ops.object.mode_set(mode="EDIT")
eb = arm.edit_bones
for n, padre, cab, cola, deforma, z in HUESOS:
    b = eb.new(n)
    b.head, b.tail = cab, cola
    b.use_deform = deforma
    b.align_roll(z)
for n, padre, cab, cola, deforma, z in HUESOS:
    if padre:
        b = eb[n]
        b.parent = eb[padre]
        b.use_connect = (eb[padre].tail - cab).length < 1e-4
bpy.ops.object.mode_set(mode="OBJECT")
print("ESQUELETO", len(arm.bones), "huesos")
pj.view("FRONT", center=(0, 0, 0.88), dist=2.4, shading="SOLID")
