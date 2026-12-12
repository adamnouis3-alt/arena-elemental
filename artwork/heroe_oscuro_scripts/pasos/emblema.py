# EMBLEMA de la espalda: sello violeta de pinchos (como el de la hoja de concepto), pegado al abrigo.
import bpy, bmesh, math, sys
sys.path.insert(0, bpy.path.abspath("//heroe_oscuro_scripts")) # junto al .blend
import util
from mathutils import Vector

ARM = bpy.data.objects["Armature"]
BODY = bpy.data.objects["Ropa_abrigo"] # se pega encima del abrigo nuevo
for o in [o for o in bpy.data.objects if o.name.startswith("Emblema")]:
    bpy.data.objects.remove(o, do_unlink=True)
LUZ = util.mat("Emblema_violeta", (0.42, 0.06, 0.95), emit=(0.42, 0.06, 0.95), strength=1.0)
bpy.context.scene.view_settings.view_transform = "Standard" # colores tal cual (como en el juego)
VS = [BODY.matrix_world @ v.co for v in BODY.data.vertices]

der = [(0, 0.14), (0.008, 0.045), (0.05, 0.08), (0.02, 0.015), (0.062, -0.05), (0.013, -0.018), (0.006, -0.125), (0, -0.085)]
izq = [(-x, z) for (x, z) in reversed(der[1:-1])]
S = 1.7
CZ = 1.2


DG = bpy.context.evaluated_depsgraph_get()
INV = BODY.matrix_world.inverted()


def espalda(x, z):
    # rayo desde detrás del personaje hacia delante: el primer punto del abrigo que toca
    o = INV @ Vector((x, 1.0, z))
    d = (INV.to_3x3() @ Vector((0, -1, 0))).normalized()
    ok, p, n, i = BODY.ray_cast(o, d, depsgraph=DG)
    return (BODY.matrix_world @ p).y + 0.006 if ok else 0.13


# piezas convexas (en el plano x-z, en unidades del dibujo; luego se escalan y se pegan a la espalda)
PIEZAS = [
    [(0, 0.15), (0.016, 0.03), (0, -0.09), (-0.016, 0.03)], # hoja central
    [(0.006, 0.035), (0.075, 0.085), (0.02, 0.0)], # alas de arriba
    [(-0.006, 0.035), (-0.02, 0.0), (-0.075, 0.085)],
    [(0.01, -0.005), (0.07, -0.06), (0.012, -0.035)], # alas de abajo
    [(-0.01, -0.005), (-0.012, -0.035), (-0.07, -0.06)],
    [(0.004, -0.06), (0.012, -0.13), (0.0, -0.08)], # pinchos de la base
    [(-0.004, -0.06), (0.0, -0.08), (-0.012, -0.13)],
]
me = bpy.data.meshes.new("Emblema")
bm = bmesh.new()
for pz in PIEZAS:
    f = bm.faces.new([bm.verts.new((x * S, 0.0, CZ + z * S)) for (x, z) in pz])
bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=3, use_grid_fill=True) # más puntos: sigue la curva de la espalda
for v in bm.verts:
    v.co.y = espalda(v.co.x, v.co.z)
bm.to_mesh(me)
bm.free()
o = bpy.data.objects.new("Emblema", me)
me.materials.append(LUZ)
util.link(o)
bpy.context.view_layer.update()
mw = o.matrix_world.copy()
o.parent = ARM
o.parent_type = "BONE"
o.parent_bone = "J_Bip_C_Chest"
bpy.context.view_layer.update()
o.matrix_world = mw
util.view("BACK", center=(0, 0, 0.95), dist=2.3)
