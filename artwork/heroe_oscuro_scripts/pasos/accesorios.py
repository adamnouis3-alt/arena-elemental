# ACCESORIOS: jersey negro de cuello alto (tapa chaleco y pañuelo), cinturones con hebillas de plata,
# correa cruzada en el pecho, cadenas, correas en muslos y botas, guantes sin dedos y brazaletes.
import bpy, bmesh, math, sys
sys.path.insert(0, bpy.path.abspath("//heroe_oscuro_scripts")) # junto al .blend
import util
from mathutils import Vector, Matrix

ARM = bpy.data.objects["Armature"]
BODY = bpy.data.objects["Body"]
for o in [o for o in bpy.data.objects if o.name.startswith("Acc_")]:
    bpy.data.objects.remove(o, do_unlink=True)

NEGRO = util.mat("Ropa_negro", (0.018, 0.015, 0.022), rough=0.6)
CUERO = util.mat("Acc_cuero", (0.03, 0.026, 0.032), metal=0.1, rough=0.35)
PLATA = util.mat("Acc_plata", (0.36, 0.36, 0.41), metal=1.0, rough=0.25)
# se miden sobre la ropa nueva (jersey, pantalón y botas), en la pose en T
VS = [o.matrix_world @ v.co for o in bpy.data.objects if o.name.startswith(("Ropa_jersey", "Ropa_pantalon", "Ropa_pierna", "Ropa_bota_"))
      and "pie" not in o.name for v in o.data.vertices]


def pegar(o, hueso):
    bpy.context.view_layer.update()
    mw = o.matrix_world.copy()
    o.parent = ARM
    o.parent_type = "BONE"
    o.parent_bone = hueso
    bpy.context.view_layer.update()
    o.matrix_world = mw


def corte(z, filtro=lambda v: True, banda=0.012):
    # contorno del cuerpo a una altura: centro y radios
    p = [v for v in VS if abs(v.z - z) < banda and filtro(v)]
    cx = (max(v.x for v in p) + min(v.x for v in p)) / 2
    cy = (max(v.y for v in p) + min(v.y for v in p)) / 2
    return cx, cy, (max(v.x for v in p) - min(v.x for v in p)) / 2, (max(v.y for v in p) - min(v.y for v in p)) / 2


def banda(nombre, cx, cy, z, rx, ry, alto, grosor, mat, inclina=0.0, hueso="J_Bip_C_Hips"):
    # cinturón: anillo elíptico de cuero con algo de grosor
    me = bpy.data.meshes.new(nombre)
    bm = bmesh.new()
    n = 40
    an = []
    for i in range(n):
        a = 2 * math.pi * i / n
        x, y = math.cos(a), math.sin(a)
        dz = inclina * x * rx
        r = []
        for (k, h) in ((1.0, -alto / 2), (1.0, alto / 2), (1.0 + grosor / rx, alto / 2), (1.0 + grosor / rx, -alto / 2)):
            r.append(bm.verts.new((cx + x * rx * k, cy + y * ry * k, z + h + dz)))
        an.append(r)
    for i in range(n):
        a, b = an[i], an[(i + 1) % n]
        for j in range(4):
            bm.faces.new((a[j], b[j], b[(j + 1) % 4], a[(j + 1) % 4]))
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(nombre, me)
    me.materials.append(mat)
    util.link(o)
    pegar(o, hueso)
    return o


def hebilla(nombre, p, ancho, alto, hueso, rot=(math.pi / 2, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=1, minor_radius=0.18, major_segments=4, minor_segments=4, location=p, rotation=rot)
    o = bpy.context.active_object
    o.name = nombre
    o.scale = (ancho / 2, alto / 2, 0.012)
    o.rotation_euler[1] += math.pi / 4
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.append(PLATA)
    util.link(o)
    pegar(o, hueso)
    return o


# 2) dos cinturones en la cintura, uno algo caído hacia la cadera derecha, con hebillas de plata
cx, cy, rx, ry = corte(1.0, lambda v: abs(v.x) < 0.2)
banda("Acc_cinturon1", cx, cy, 1.0, rx + 0.006, ry + 0.006, 0.045, 0.008, CUERO)
banda("Acc_cinturon2", cx, cy, 0.93, rx + 0.02, ry + 0.02, 0.035, 0.008, CUERO, inclina=0.25)
hebilla("Acc_hebilla1", (cx, cy - ry - 0.02, 1.0), 0.07, 0.055, "J_Bip_C_Hips")
hebilla("Acc_hebilla2", (cx - 0.07, cy - ry - 0.03, 0.915), 0.055, 0.045, "J_Bip_C_Hips")

# 3) correa cruzada en el pecho, del hombro izquierdo a la cadera derecha, con un broche
a3, b3 = Vector((0.13, 0, 1.4)), Vector((-0.12, 0, 1.03))
for v in (a3, b3):
    cerca = [q for q in VS if abs(q.z - v.z) < 0.02 and abs(q.x - v.x) < 0.02 and q.y < 0]
    v.y = min(q.y for q in cerca) - 0.012
d = b3 - a3
bpy.ops.mesh.primitive_cube_add(size=1, location=(a3 + b3) / 2)
cor = bpy.context.active_object
cor.name = "Acc_correa_pecho"
cor.scale = (0.035, 0.006, d.length)
zz = d.normalized()
yy = (Vector((0, -1, 0)) - zz * zz.dot(Vector((0, -1, 0)))).normalized() # la cara plana mira al frente
xx = yy.cross(zz)
cor.rotation_mode = "QUATERNION"
cor.rotation_quaternion = Matrix((xx, yy, zz)).transposed().to_quaternion()
cor.data.materials.append(CUERO)
util.link(cor)
pegar(cor, "J_Bip_C_Chest")
hebilla("Acc_broche_pecho", tuple((a3 + b3) / 2 + Vector((0, -0.01, 0.05))), 0.045, 0.045, "J_Bip_C_Chest")

# 4) cadenas: una cuelga en curva por delante desde la hebilla hacia la cadera derecha, otra por el costado
def cadena(nombre, p0, p1, caida, eslabones, hueso):
    objs = []
    for i in range(eslabones):
        t = (i + 0.5) / eslabones
        p = p0.lerp(p1, t) + Vector((0, 0, -caida * 4 * t * (1 - t)))
        q = p0.lerp(p1, t + 0.01) + Vector((0, 0, -caida * 4 * (t + 0.01) * (1 - t - 0.01)))
        dirr = (q - p).normalized()
        bpy.ops.mesh.primitive_torus_add(major_radius=0.011, minor_radius=0.0028, major_segments=10, minor_segments=5, location=p)
        e = bpy.context.active_object
        rot = dirr.to_track_quat("X", "Z").to_euler()
        e.rotation_euler = rot
        e.rotation_euler.rotate_axis("X", math.pi / 2 * (i % 2))
        e.scale = (1.5, 1, 1)
        e.data.materials.append(PLATA)
        objs.append(e)
    bpy.ops.object.select_all(action="DESELECT")
    for e in objs:
        e.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    c = bpy.context.active_object
    c.name = nombre
    util.link(c)
    pegar(c, hueso)
    return c

cadena("Acc_cadena1", Vector((cx + 0.02, cy - ry - 0.03, 0.99)), Vector((cx - rx - 0.01, cy - 0.02, 0.97)), 0.12, 26, "J_Bip_C_Hips")
cadena("Acc_cadena2", Vector((cx - rx - 0.015, cy - 0.04, 0.93)), Vector((cx - rx + 0.01, cy + ry, 0.95)), 0.09, 20, "J_Bip_C_Hips")
# más cadenas como en el dibujo: lazo largo en la cadera izquierda, otro que cae por el costado derecho
# hasta el muslo y una que cruza la espalda
cadena("Acc_cadena3", Vector((cx + rx * 0.5, cy - ry - 0.02, 0.97)), Vector((cx + rx + 0.015, cy + 0.03, 0.95)), 0.16, 30, "J_Bip_C_Hips")
cadena("Acc_cadena4", Vector((cx - rx - 0.02, cy - 0.06, 0.95)), Vector((cx - rx - 0.03, cy + 0.06, 0.95)), 0.26, 34, "J_Bip_C_Hips")
cadena("Acc_cadena5", Vector((cx - rx * 0.6, cy + ry + 0.025, 0.96)), Vector((cx + rx * 0.6, cy + ry + 0.025, 0.96)), 0.1, 26, "J_Bip_C_Hips")

# 5) correas en los muslos (dos en la pierna derecha, una en la izquierda) y en las botas
for lado, zs, hueso_m in ((-1, (0.78, 0.7), "J_Bip_R_UpperLeg"), (1, (0.74,), "J_Bip_L_UpperLeg")):
    for z in zs:
        c = corte(z, lambda v, s=lado: v.x * s > 0.02 and abs(v.x) < 0.25)
        banda("Acc_muslo_%d_%d" % (lado, int(z * 100)), c[0], c[1], z, c[2] + 0.006, c[3] + 0.006, 0.03, 0.006, CUERO, hueso=hueso_m)
        hebilla("Acc_hebilla_muslo_%d_%d" % (lado, int(z * 100)), (c[0] + lado * 0.005, c[1] - c[3] - 0.012, z), 0.035, 0.028, hueso_m)
for lado, hueso_p in ((-1, "J_Bip_R_LowerLeg"), (1, "J_Bip_L_LowerLeg")):
    for z in (0.3, 0.44):
        c = corte(z, lambda v, s=lado: v.x * s > 0.02 and abs(v.x) < 0.25)
        banda("Acc_bota_%d_%d" % (lado, int(z * 100)), c[0], c[1], z, c[2] + 0.005, c[3] + 0.005, 0.03, 0.006, CUERO, hueso=hueso_p)
        hebilla("Acc_hebilla_bota_%d_%d" % (lado, int(z * 100)), (c[0] + lado * (c[2] + 0.01), c[1], z), 0.03, 0.026, hueso_p, rot=(math.pi / 2, 0, math.pi / 2))

# (los guantes y los brazaletes los hace ropa.py)

bpy.ops.object.select_all(action="DESELECT")
util.view("FRONT", center=(0, 0, 0.9), dist=2.3)
util.view3d()[1].spaces.active.overlay.show_relationship_lines = False
