# POSE de la hoja de concepto: de pie, brazos caídos, piernas algo abiertas; la mano derecha cierra el
# puño sobre la espada, que apunta abajo y hacia fuera.
import bpy, math, sys
sys.path.insert(0, bpy.path.abspath("//heroe_oscuro_scripts")) # junto al .blend
import util
from mathutils import Matrix, Vector, Quaternion

ARM = bpy.data.objects["Armature"]
P = ARM.pose.bones
for pb in P: # desde la pose en T
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = Quaternion()
    pb.location = (0, 0, 0)
bpy.context.view_layer.update()


def girar(nombre, eje, ang):
    # gira el hueso alrededor de su cabeza, con un eje del espacio del personaje (sobre su pose actual)
    pb = P[nombre]
    h = pb.matrix.translation.copy()
    R = Matrix.Rotation(ang, 4, eje)
    pb.matrix = Matrix.Translation(h) @ R @ Matrix.Translation(-h) @ pb.matrix
    bpy.context.view_layer.update()


# brazos abajo (el izquierdo está en +x: gira en +y; el derecho al revés), un poco separados del abrigo
girar("J_Bip_L_UpperArm", "Y", math.radians(72))
girar("J_Bip_R_UpperArm", "Y", math.radians(-66))
girar("J_Bip_L_LowerArm", "X", math.radians(-12)) # codos algo doblados hacia delante
girar("J_Bip_R_LowerArm", "X", math.radians(-20))
# piernas algo abiertas
girar("J_Bip_L_UpperLeg", "Y", math.radians(-5))
girar("J_Bip_R_UpperLeg", "Y", math.radians(5))
girar("J_Bip_L_Foot", "Y", math.radians(5))
girar("J_Bip_R_Foot", "Y", math.radians(-5))
# puño derecho: cada falange se dobla hacia la palma (que mira al cuerpo, +x)
for f in ("Index", "Middle", "Ring", "Little"):
    for k in (1, 2, 3):
        n = "J_Bip_R_%s%d" % (f, k)
        if n in P:
            girar(n, "Y", math.radians(-75 if k < 3 else -50))
for k in (1, 2, 3):
    n = "J_Bip_R_Thumb%d" % k
    if n in P:
        girar(n, "X", math.radians(-30))
# mano izquierda suelta, algo doblada
for f in ("Index", "Middle", "Ring", "Little"):
    for k in (1, 2, 3):
        n = "J_Bip_L_%s%d" % (f, k)
        if n in P:
            girar(n, "Y", math.radians(20))
# cabeza un poco baja (mirada seria)
girar("J_Bip_C_Head", "X", math.radians(6))

# espada en la mano derecha: el agarre en la palma, la hoja hacia abajo, hacia fuera y algo adelante
esp = bpy.data.objects.get("Espada")
if esp is not None:
    esp.hide_set(False)
    esp.parent = None
    hm = ARM.matrix_world @ P["J_Bip_R_Hand"].matrix
    mid = ARM.matrix_world @ P["J_Bip_R_Middle1"].matrix.translation if "J_Bip_R_Middle1" in P else hm.translation
    agarre = hm.translation.lerp(mid, 0.6)
    d = Vector((-0.38, -0.22, -0.9)).normalized()
    esp.rotation_mode = "QUATERNION"
    esp.rotation_quaternion = d.to_track_quat("Z", "Y")
    esp.location = agarre
    bpy.context.view_layer.update()
    mw = esp.matrix_world.copy()
    esp.parent = ARM
    esp.parent_type = "BONE"
    esp.parent_bone = "J_Bip_R_Hand"
    bpy.context.view_layer.update()
    esp.matrix_world = mw
bpy.ops.object.select_all(action="DESELECT")
util.view("FRONT", center=(0, 0, 0.88), dist=2.3)
