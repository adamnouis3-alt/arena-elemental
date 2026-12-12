# Mide en cada animación: (1) si la hoja, el puño o la vaina se meten dentro del cuerpo y (2) cuánto se doblan y
# retuercen las muñecas respecto al antebrazo. Sirve para comprobar que las animaciones son naturales.
# Uso: blender -b heroe_catana.blend --python medir_animaciones.py
import bpy, math
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
P = arm.pose.bones
body = bpy.data.objects["Body"]
ad = arm.animation_data
for t in ad.nla_tracks: t.mute = True

def puntos_catana():
    """Puntos en el eje de la catana (espacio del mundo): hoja, puño y vaina."""
    K = arm.matrix_world @ P["Catana"].matrix   # ejes de hueso: Y = hoja
    V = arm.matrix_world @ P["Vaina"].matrix
    eje = lambda M, z: (M @ Vector((0, z, 0)))
    hoja = [eje(K, 0.06 + i * 0.07) for i in range(10)]
    puno = [eje(K, -0.03 - i * 0.05) for i in range(5)]
    vaina = [eje(V, 0.06 + i * 0.07) for i in range(10)]
    return hoja, puno, vaina

VG = {g.index: g.name for g in body.vertex_groups}
MANO = ("Hand", "Thumb", "Index", "Middle", "Ring", "Little")
def dentro(bvh, inv, p):
    q = inv @ p; loc, nor, i, d = bvh.find_nearest(q, 0.25)
    if loc is None or (q - loc).dot(nor) >= -0.004: return False   # más de 4 mm dentro
    v = body.data.vertices[body.data.polygons[i].vertices[0]]   # las manos agarran el puño: ese contacto no cuenta
    g = max(v.groups, key=lambda g: g.weight) if v.groups else None
    return not (g and any(m in VG[g.group] for m in MANO))

def muneca(lado):
    a = P[lado + "LowerArm"].matrix.to_3x3(); h = P[lado + "Hand"].matrix.to_3x3()
    ya, yh = a.col[1].normalized(), h.col[1].normalized()
    dobl = math.degrees(ya.angle(yh))
    # torsión: ángulo entre el dorso de la mano y el del antebrazo, proyectados perpendiculares al antebrazo
    za, zh = a.col[2], h.col[2]
    za = (za - ya * za.dot(ya)).normalized(); zh = (zh - ya * zh.dot(ya)).normalized()
    tors = math.degrees(za.angle(zh))
    return dobl, tors

res = []
for act in bpy.data.actions:
    if act.name.startswith("Cartel") or not act.name.split("_")[0] in ("reposo", "caminar", "correr", "saltar", "agacharse", "cubrirse", "desenvainar", "envainar", "ual"):
        continue
    ad.action = act
    a, b = map(int, act.frame_range)
    choques = {"hoja": [], "puno": [], "vaina": []}; peor = {"Right": (0, 0), "Left": (0, 0)}
    for f in range(a, b + 1, 2):
        sc.frame_set(f)
        dg = bpy.context.evaluated_depsgraph_get()
        be = body.evaluated_get(dg)
        bvh = BVHTree.FromObject(be, dg); inv = body.matrix_world.inverted()
        hoja, puno, vaina = puntos_catana()
        for nm, pts in (("hoja", hoja), ("puno", puno), ("vaina", vaina)):
            if any(dentro(bvh, inv, p) for p in pts): choques[nm].append(f)
        for lado in ("Right", "Left"):
            d, t = muneca(lado)
            if d + t > sum(peor[lado]): peor[lado] = (d, t)
    print("MEDIDA %-14s choques hoja=%s puño=%s vaina=%s | muñeca D dobla %.0f° tuerce %.0f° · I dobla %.0f° tuerce %.0f°" % (
        act.name, choques["hoja"][:12], choques["puno"][:8], choques["vaina"][:8], *peor["Right"], *peor["Left"]))
