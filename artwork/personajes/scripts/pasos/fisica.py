# FÍSICA: crea una animación de prueba (gira la cabeza y salta) para ver moverse la ropa de tela.
# (fisica_pelo.py se conserva para personajes de pelo largo con huesos Pelo_*.)
# Dale a la barra espaciadora con el ratón sobre la vista 3D para reproducirla.
# Al abrir el .blend otra vez hay que volver a lanzar este paso (la física es un script).
import bpy, importlib, math, sys
sys.path.insert(0, bpy.path.abspath("//scripts")) # junto al .blend
import pj, fisica_pelo
from mathutils import Euler

importlib.reload(fisica_pelo)
ESQ = bpy.data.objects["Esqueleto"]
sc = bpy.context.scene
sc.render.fps = 24
sc.frame_start, sc.frame_end = 1, 120

# animación de prueba en su propia acción (no toca la pose del resto)
ESQ.animation_data_create()
vieja = bpy.data.actions.get("Prueba_pelo")
if vieja is not None:
    bpy.data.actions.remove(vieja)
ESQ.animation_data.action = bpy.data.actions.new("Prueba_pelo")
P = ESQ.pose.bones
for pb in P:
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = (1, 0, 0, 0)
    pb.location = (0, 0, 0)
bpy.context.view_layer.update()


def girar(nombre, eje, grados):
    # gira el hueso sobre su articulación con un eje del mundo
    from mathutils import Matrix
    pb = P[nombre]
    h = pb.matrix.translation.copy()
    pb.matrix = Matrix.Translation(h) @ Matrix.Rotation(math.radians(grados), 4, eje) @ Matrix.Translation(-h) @ pb.matrix
    bpy.context.view_layer.update()


# brazos relajados a los lados (se guarda su giro para ponerlo en cada fotograma)
girar("LeftUpperArm", "Y", 72)
girar("RightUpperArm", "Y", -72)
girar("LeftLowerArm", "X", -12)
girar("RightLowerArm", "X", -12)
for d in ("Index", "Middle", "Ring", "Little"):
    for L, s in (("Left", 1), ("Right", -1)):
        girar(L + d + "Proximal", "Y", s * 25)
BRAZOS = {n: P[n].rotation_quaternion.copy() for n in P.keys() if n.startswith(("Left", "Right")) and P[n].rotation_quaternion != P["Hips"].rotation_quaternion}


def clave(f, cabeza=(0, 0, 0), alto=0.0, tronco=(0, 0, 0)):
    for n, q in BRAZOS.items():
        P[n].rotation_quaternion = q
        P[n].keyframe_insert("rotation_quaternion", frame=f)
    P["Head"].rotation_quaternion = Euler([math.radians(a) for a in cabeza]).to_quaternion()
    P["Spine"].rotation_quaternion = Euler([math.radians(a) for a in tronco]).to_quaternion()
    P["Hips"].location = (0, alto, 0) # en el hueso de la cadera, «y» es hacia arriba
    for n, prop in (("Head", "rotation_quaternion"), ("Spine", "rotation_quaternion"), ("Hips", "location")):
        P[n].keyframe_insert(prop, frame=f)


clave(1)
clave(18, cabeza=(0, 0, 50)) # gira la cabeza a un lado
clave(34, cabeza=(0, 0, -50)) # y al otro, rápido
clave(46, cabeza=(0, 0, 0))
clave(60, alto=0.0, tronco=(12, 0, 0)) # se agacha un poco
clave(68, alto=0.35) # salta
clave(80, alto=0.0)
clave(92, cabeza=(-25, 0, 0)) # mira arriba
clave(104, cabeza=(20, 0, 0)) # y abajo
clave(120)
fisica_pelo.desactivar() # el pelo corto ya no tiene huesos: la física queda en la ropa (tela)
sc.frame_set(1)
pj.view("FRONT", rot=(math.radians(80), 0, math.radians(30)), center=(0, 0, 1.0), dist=2.4, persp=True, shading="RENDERED")
