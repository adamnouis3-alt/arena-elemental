# Busca la postura del pulgar derecho que rodea el puño de la catana: la yema sobre la falange media del índice,
# sin meterse en la empuñadura y dentro de los topes. Imprime las rotaciones (cuaterniones en ejes del cuerpo)
# para copiarlas en animar_catana.py (PULGAR). Todo se calcula en el espacio de la mano en reposo.
# Uso: blender -b heroe_nuevo_v2.blend --python pulgar_agarre.py
import bpy, math, random
from mathutils import Vector, Quaternion, Matrix

arm = next(o for o in bpy.data.objects if o.type == "ARMATURE"); B = arm.data.bones; P = arm.pose.bones
R = {b.name: b.matrix_local for b in B}
def Rq(eje, d): return Quaternion(eje, math.radians(d))
def basis(nm, Q): r = R[nm].to_quaternion(); return (r.inverted() @ Q @ r).to_matrix().to_4x4()
def fk(cadena, Qs, M0=None):
    """cadena = huesos de padre a hijo (el primero cuelga de la mano en reposo). Devuelve matrices pose."""
    M = R["RightHand"] if M0 is None else M0; padre = "RightHand"; out = []
    for nm, Q in zip(cadena, Qs):
        M = M @ R[padre].inverted() @ R[nm] @ basis(nm, Q); out.append(M); padre = nm
    return out
def cola(nm, M): return M @ Vector((0, B[nm].length, 0))

# eje de la empuñadura (mismo agarre que animar_catana.py): primero se ajusta su centro y el cierre de los dedos
# para que los cuatro dedos rodeen el puño (nudillo a ~3 cm del eje, falanges a ~2,4 cm, que es el radio del
# puño más medio dedo)
TILT = math.radians(15)
b = Vector((-math.cos(TILT), math.sin(TILT), 0)); H = R["RightHand"].to_3x3(); bw = (H @ b).normalized()
DEDOS = [["Right%s%s" % (d, f) for f in ("Proximal", "Intermediate", "Distal")] for d in ("Index", "Middle", "Ring", "Little")]
def dedos(a): return [fk(c, [Rq((0, 1, 0), -a[0]), Rq((0, 1, 0), -a[1]), Rq((0, 1, 0), -a[2])]) for c in DEDOS]
def coste_dedos(x):
    Cw = R["RightHand"] @ Vector((0, x[0], x[1])); c = 0
    for c3, Ms in zip(DEDOS, dedos(x[2:])):
        pts = [(Ms[0].translation, 0.032), (Ms[1].translation, 0.025), (Ms[2].translation, 0.024), (cola(c3[2], Ms[2]), 0.022),
               (Ms[0].translation.lerp(Ms[1].translation, 0.5), 0.026), (Ms[1].translation.lerp(Ms[2].translation, 0.5), 0.024)]
        for p, r in pts:
            v = p - Cw; d = (v - bw * v.dot(bw)).length; c += ((d - r) * 1000) ** 2
    return c
x = [0.075, -0.035, 75, 90, 55]; cx = coste_dedos(x); paso = [0.01, 0.01, 20, 20, 20]
while max(paso[2:]) > 0.3:
    mejoro = False
    for i in range(5):
        for s in (-1, 1):
            y = list(x); y[i] += s * paso[i]
            y[2] = max(10, min(95, y[2])); y[3] = max(10, min(100, y[3])); y[4] = max(5, min(80, y[4]))
            cy = coste_dedos(y)
            if cy < cx: x, cx, mejoro = y, cy, True
    if not mejoro: paso = [p * 0.5 for p in paso]
print("DEDOS C=(0, %.4f, %.4f) curl=(%.1f, %.1f, %.1f) error_rms=%.4f m" % (x[0], x[1], x[2], x[3], x[4], math.sqrt(cx / 24) / 1000))
C = Vector((0, x[0], x[1])); CURL = x[2:]
Cw = R["RightHand"] @ C
def dist_eje(p): v = p - Cw; return (v - bw * v.dot(bw)).length
IDX = DEDOS[0]; Mi = dedos(CURL)[0]
media = Mi[1].translation.lerp(cola(IDX[1], Mi[1]), 0.5)
fuera = (media - Cw); fuera = (fuera - bw * fuera.dot(bw)).normalized()
OBJ = media + fuera * 0.012   # la yema descansa encima de la falange media del índice
print("DIST_DEDOS", ["%.3f" % dist_eje(m.translation) for m in Mi], "%.3f" % dist_eje(cola(IDX[2], Mi[2])))

PUL = ["RightThumbMetacarpal", "RightThumbProximal", "RightThumbDistal"]
TOPE = {nm: P[nm].constraints["Tope humano"] for nm in PUL}
def coste(x):
    Qs = [Rq((1, 0, 0), x[3 * k]) @ Rq((0, 1, 0), x[3 * k + 1]) @ Rq((0, 0, 1), x[3 * k + 2]) for k in range(3)]
    Ms = fk(PUL, Qs); punta = cola(PUL[2], Ms[2])
    c = (punta - OBJ).length * 40   # hacia el índice...
    for p in (Ms[1].translation, Ms[2].translation, Ms[1].translation.lerp(Ms[2].translation, 0.5), punta):
        c += abs(dist_eje(p) - 0.025) * 300   # ...pero sobre todo abrazando la empuñadura
    for nm, M in zip(PUL, Ms):
        for t in (0.0, 0.5, 1.0):
            d = dist_eje(M.translation.lerp(cola(nm, M), t))
            if d < 0.024: c += (0.024 - d) * 400   # no se mete en la empuñadura
    for nm, Q in zip(PUL, Qs):   # dentro de los topes
        e = basis(nm, Q).to_euler("XYZ"); t = TOPE[nm]
        for a, lo, hi in zip(e, (t.min_x, t.min_y, t.min_z), (t.max_x, t.max_y, t.max_z)):
            c += math.degrees(max(0, lo - a) + max(0, a - hi)) * 0.5
    c += 0.002 * sum(v * v for v in x)   # sin girar de más
    return c, punta, Qs
random.seed(3); mejor = None
for intento in range(60):
    x = [random.uniform(-60, 60) for _ in range(9)]; cx = coste(x)[0]; paso = 20
    while paso > 0.5:
        mejoro = False
        for i in range(9):
            for s in (-1, 1):
                y = list(x); y[i] += s * paso; cy = coste(y)[0]
                if cy < cx: x, cx, mejoro = y, cy, True
        if not mejoro: paso *= 0.5
    if mejor is None or cx < mejor[0]: mejor = (cx, x)
c, punta, Qs = coste(mejor[1])
print("PULGAR_COSTE %.3f punta-objetivo %.3f m" % (c, (punta - OBJ).length), "angulos", [round(v) for v in mejor[1]])
pen = min(dist_eje(M.translation.lerp(cola(nm, M), t)) for nm, M in zip(PUL, fk(PUL, Qs)) for t in (0, 0.5, 1))
print("PULGAR_PEOR_DIST_EJE %.3f" % pen, "topes", [[round(math.degrees(a)) for a in basis(nm, Q).to_euler("XYZ")] for nm, Q in zip(PUL, Qs)])
print("PULGAR = [%s]" % ", ".join("Quaternion((%.4f, %.4f, %.4f, %.4f))" % tuple(q) for q in Qs))
