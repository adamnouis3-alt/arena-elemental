# PRUEBA DE POSE: dobla brazos, codos, rodillas, muñecas y dedos para ver si la piel se deforma bien.
# Al terminar deja la pose puesta; pj.run('reposo') vuelve a la pose en T.
import bpy, math, sys
sys.path.insert(0, bpy.path.abspath("//scripts")) # junto al .blend
import pj
from mathutils import Matrix, Quaternion

ESQ = bpy.data.objects["Esqueleto"]
P = ESQ.pose.bones
for pb in P:
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = Quaternion()
    pb.location = (0, 0, 0)
bpy.context.view_layer.update()


def girar(nombre, eje, grados):
    # gira el hueso sobre su articulación, con un eje del mundo
    pb = P[nombre]
    h = pb.matrix.translation.copy()
    pb.matrix = Matrix.Translation(h) @ Matrix.Rotation(math.radians(grados), 4, eje) @ Matrix.Translation(-h) @ pb.matrix
    bpy.context.view_layer.update()


girar("LeftUpperArm", "Y", 70) # brazos abajo
girar("RightUpperArm", "Y", -70)
girar("LeftLowerArm", "X", -50) # codo izquierdo doblado hacia delante
girar("RightLowerArm", "X", -25)
girar("LeftLowerArmTwist", "X", 0)
girar("LeftHand", "X", -30)
for d in ("Index", "Middle", "Ring", "Little"): # puño derecho
    for f in ("Proximal", "Intermediate", "Distal"):
        girar("Right" + d + f, "Y", -70)
girar("LeftUpperLeg", "X", -45) # pierna izquierda adelantada
girar("LeftLowerLeg", "X", 70) # rodilla doblada
girar("RightUpperLeg", "Y", 8)
girar("Head", "Z", 25)
girar("Spine", "X", 8)
pj.mirar("pose")
