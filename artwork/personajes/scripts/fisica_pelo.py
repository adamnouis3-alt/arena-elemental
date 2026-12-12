# FÍSICA DEL PELO: cada mechón es una cadena de huesos (Pelo_<mechón>_<n>) que se simula a cada fotograma.
# - Inercia: si la cabeza gira o salta, la punta llega tarde.
# - Muelle: cada punto vuelve poco a poco a su peinado (más firme cerca de la raíz, suelto en la punta).
# - Gravedad suave y choques: cápsulas pegadas a los huesos (cabeza, cara, cuello, hombros, espalda y
#   brazos) que el pelo no puede atravesar; se mueven con el cuerpo.
# Funciona al reproducir la animación en Blender (barra espaciadora) y al renderizarla.
import bpy
from mathutils import Vector, Matrix

GRAVEDAD = Vector((0, 0, -9.8)) * 0.35 # gravedad real, en parte compensada por la forma del peinado anime
FRENO = 0.92 # cuánto conserva la velocidad: más = más inercia y balanceo (como el pelo de verdad)
RIGIDEZ_RAIZ, RIGIDEZ_PUNTA = 0.35, 0.06
CENTRO_CABEZA = Vector((0, 0.008, 1.598))
# cápsulas de choque: (hueso, punto a, punto b, radio), en la pose en T; con a = b es una bola
CHOQUES = [("Head", (0, 0.008, 1.598), (0, 0.008, 1.598), 0.096), ("Head", (0, -0.03, 1.525), (0, -0.03, 1.525), 0.072),
           ("Neck", (0, 0.012, 1.38), (0, 0.008, 1.49), 0.055), ("UpperChest", (-0.15, 0.005, 1.33), (0.15, 0.005, 1.33), 0.085),
           ("Chest", (0, 0.0, 1.04), (0, 0.004, 1.27), 0.12)]
for _s, _L in ((1, "Left"), (-1, "Right")):
    CHOQUES.append((_L + "UpperArm", (_s * 0.16, 0, 1.36), (_s * 0.43, 0, 1.36), 0.055))
    CHOQUES.append((_L + "LowerArm", (_s * 0.43, 0, 1.36), (_s * 0.66, 0, 1.358), 0.045))
PASOS = 2 # subpasos por fotograma
ESTADO = {}


def _cadenas(esq):
    ch = {}
    for b in esq.data.bones:
        if b.name.startswith("Pelo_"):
            _, s, n = b.name.split("_")
            ch.setdefault(int(s), []).append((int(n), b.name))
    return [[n for _, n in sorted(v)] for _, v in sorted(ch.items())]


def _iniciar(esq):
    for pb in esq.pose.bones: # el pelo vuelve a su peinado
        if pb.name.startswith("Pelo_"):
            pb.matrix_basis = Matrix.Identity(4)
    cab_inv = esq.data.bones["Head"].matrix_local.inverted()
    H = esq.pose.bones["Head"].matrix
    st = {"cad": _cadenas(esq), "rest": [], "P": [], "Pp": [], "L": [], "cab_inv": cab_inv, "choques": []}
    for (hb, a, b, r) in CHOQUES: # cada cápsula, vista desde su hueso
        inv = esq.data.bones[hb].matrix_local.inverted()
        st["choques"].append((hb, inv @ Vector(a), inv @ Vector(b), r))
    for c in st["cad"]:
        bs = [esq.data.bones[n] for n in c]
        pts = [bs[0].head_local.copy()] + [b.tail_local.copy() for b in bs]
        loc = [cab_inv @ p for p in pts] # el peinado, visto desde la cabeza
        st["rest"].append(loc)
        st["L"].append([(pts[i + 1] - pts[i]).length for i in range(len(bs))])
        cur = [H @ p for p in loc]
        st["P"].append(cur)
        st["Pp"].append([p.copy() for p in cur])
    return st


def _empujar(p, caps):
    # saca el punto de todas las cápsulas en las que se haya metido
    for (a, b, r) in caps:
        ab = b - a
        l2 = ab.length_squared
        t = 0.0 if l2 < 1e-12 else max(0.0, min(1.0, (p - a).dot(ab) / l2))
        q = a + ab * t
        d = p - q
        if d.length < r:
            p = q + (d.normalized() if d.length > 1e-7 else Vector((0, 0, 1))) * r
    return p


def _paso(esq, st, dt):
    H = esq.pose.bones["Head"].matrix
    pbs = esq.pose.bones
    caps = [(pbs[hb].matrix @ a, pbs[hb].matrix @ b, r) for (hb, a, b, r) in st["choques"]]
    g = GRAVEDAD * dt * dt
    for P, Pp, L, R in zip(st["P"], st["Pp"], st["L"], st["rest"]):
        n = len(P)
        obj = [H @ p for p in R]
        P[0] = obj[0]
        Pp[0] = obj[0].copy()
        for i in range(1, n):
            v = (P[i] - Pp[i]) * FRENO
            Pp[i] = P[i].copy()
            t = (i - 1) / max(1, n - 2)
            rig = RIGIDEZ_RAIZ + (RIGIDEZ_PUNTA - RIGIDEZ_RAIZ) * t
            P[i] = P[i] + v + g + (obj[i] - P[i]) * rig
        for _ in range(3): # largo de cada hueso fijo y sin atravesar el cuerpo
            for i in range(1, n):
                d = P[i] - P[i - 1]
                l = d.length or 1e-6
                P[i] = _empujar(P[i - 1] + d * (L[i - 1] / l), caps)


def _aplicar(esq, st):
    # coloca cada hueso apuntando de su punto al siguiente (sin esperar a que Blender recalcule)
    pbs = esq.pose.bones
    bones = esq.data.bones
    H = pbs["Head"].matrix
    cab_inv = st["cab_inv"]
    for c, P in zip(st["cad"], st["P"]):
        padre_M, padre_rest = H, bones["Head"].matrix_local
        for k, n in enumerate(c):
            b = bones[n]
            sigue = H @ cab_inv @ b.matrix_local # el hueso en reposo, siguiendo a la cabeza
            d0 = (sigue.to_3x3() @ Vector((0, 1, 0))).normalized()
            d1 = (P[k + 1] - P[k]).normalized()
            M = (d0.rotation_difference(d1).to_matrix() @ sigue.to_3x3()).to_4x4()
            M.translation = P[k]
            pbs[n].matrix_basis = (padre_M @ padre_rest.inverted() @ b.matrix_local).inverted() @ M
            padre_M, padre_rest = M, b.matrix_local


def al_cambiar_fotograma(scene, depsgraph=None):
    esq = bpy.data.objects.get("Esqueleto")
    if esq is None or "Head" not in esq.pose.bones:
        return
    f = scene.frame_current
    st = ESTADO.get("st")
    if st is None or f <= scene.frame_start or f != ESTADO.get("f", -99) + 1:
        st = ESTADO["st"] = _iniciar(esq) # al empezar o al saltar de fotograma, se reinicia
    else:
        dt = 1.0 / (scene.render.fps / scene.render.fps_base) / PASOS
        for _ in range(PASOS):
            _paso(esq, st, dt)
    ESTADO["f"] = f
    _aplicar(esq, st)


def activar():
    desactivar()
    bpy.app.handlers.frame_change_post.append(al_cambiar_fotograma)
    ESTADO.clear()
    print("FÍSICA DEL PELO activada")


def desactivar():
    for h in list(bpy.app.handlers.frame_change_post):
        if getattr(h, "__name__", "") == "al_cambiar_fotograma":
            bpy.app.handlers.frame_change_post.remove(h)
