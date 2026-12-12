# Animaciones del personaje con catana: desenvainar, envainar, cubrirse, y caminar, correr, saltar y agacharse
# con la catana en la mano y sin ella (guardada en la vaina). También reposo con y sin catana.
# Parte de heroe_nuevo_v2.blend (esqueleto con nombres de Godot y topes) y de armas/catana.blend.
#
# Montaje:
#  · La vaina va en la cadera izquierda (hueso Vaina, hijo de Hips), con el filo hacia arriba, como en el obi.
#    Su sitio se buscó midiendo contra la malla para que no se meta en el cuerpo en ninguna pose.
#  · El hueso Catana copia la vaina (Catana_vaina) o la mano derecha (Catana_mano): se cambia de una a otra
#    justo cuando la mano tiene cogida la empuñadura, así la catana no salta.
#  · Brazos: o van sueltos (FK, balanceo natural) o se resuelven aquí hacia un objetivo de mano. El resolvedor
#    elige la altura del codo y el giro del antebrazo que dejan la muñeca más recta sin pasar los topes humanos,
#    y lo guarda como rotaciones normales (sin restricciones IK en el archivo).
#  · Agarre: el puño cruza la palma en diagonal, la hoja sale por el lado del pulgar y el filo mira hacia los
#    nudillos y la palma (agarre de kendo, «escurrir la toalla»).
#  · Las piernas se resuelven con un IK de dos huesos en el plano sagital, para que los pies pisen.
# Ejes del cuerpo (Blender): mira a −Y, su izquierda es +X, arriba +Z.
# Uso: blender -b --factory-startup --python animar_catana.py -- <personaje.blend> <catana.blend> <salida.blend> [capturas]
import bpy, math, os, sys
import numpy as np
from mathutils import Matrix, Vector, Quaternion

A = sys.argv[sys.argv.index("--") + 1:]
PJ, CAT, OUT = A[0], A[1], A[2]
CAPS = A[3] if len(A) > 3 else None
TILT = math.radians(float(os.environ.get("AGARRE_DIAG", "15")))   # diagonal del puño en la palma
ROLL = math.radians(float(os.environ.get("AGARRE_ROLL", "-30")))   # filo entre nudillos (0) y palma (90)
FPS = 30

bpy.ops.wm.open_mainfile(filepath=PJ)
sc = bpy.context.scene
sc.render.fps = FPS
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
B = arm.data.bones

# ------------------------------------------------------------------ utilidades de matrices
def n(v): return Vector(v).normalized()

def marco(X, Y, Z, o):
    m = Matrix.Identity(4)
    for i in range(3): m[i][0], m[i][1], m[i][2], m[i][3] = X[i], Y[i], Z[i], o[i]
    return m

def catana_m(pos, hoja, filo):
    """Matriz de la catana: origen en el agarre (bajo la tsuba), Z = hoja, X = filo."""
    Z = n(hoja); X = Vector(filo) - Z * Vector(filo).dot(Z); X.normalize(); Y = Z.cross(X)
    return marco(X, Y, Z, pos)

R4 = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))   # ejes de catana → ejes de hueso (Y = hoja)

# agarres: la catana en el espacio de cada mano (Y de la mano hacia los dedos, Z = dorso; el pulgar está en −X en la
# derecha y en +X en la izquierda). C = centro del puño cerrado (bajo las falanges, del lado de la palma).
C_PUNO = Vector((0, 0.0684, -0.0245))   # ajustado con pulgar_agarre.py: los cuatro dedos rodean el puño
def agarre(lado, centro_en_hoja):
    s = -1 if lado == "Right" else 1
    c, si = math.cos(TILT), math.sin(TILT)
    b = Vector((s * c, si, 0))                    # hoja: sale por el pulgar, inclinada hacia los dedos
    e0 = Vector((-s * si, c, 0))                  # hacia los nudillos, perpendicular a la hoja
    e = (e0 * math.cos(ROLL) + Vector((0, 0, -1)) * math.sin(ROLL)).normalized()   # y girado hacia la palma
    y = b.cross(e)
    return marco(e, y, b, C_PUNO - b * centro_en_hoja)
GD = agarre("Right", -0.05)   # derecha junto a la tsuba
GI = agarre("Left", -0.19)    # izquierda junto al kashira
# izquierda sujetando la vaina por la boca: dedos hacia abajo, palma hacia el cuerpo, pulgar en la tsuba
_c, _s = math.cos(TILT), math.sin(TILT)
_b = Vector((-_c, -_s, 0)); _e = Vector((_s, -_c, 0)); GIS = marco(_e, _b.cross(_e), _b, C_PUNO + _b * 0.05) @ Matrix.Rotation(math.radians(float(os.environ.get("GIS_ROLL", "55"))), 4, "Z")

# vaina en el obi (buscada con la malla): boca delante a la izquierda, filo arriba, punta hacia atrás y abajo
_g, _k = math.radians(25), math.radians(30)
S0 = catana_m((0.20, -0.16, 0.98), (math.sin(_g) * math.cos(_k), math.cos(_g) * math.cos(_k), -math.sin(_k)), (0, 0, 1))

def vaina_m(vs, vy, vr=0.0):
    """Vaina deslizada vs metros hacia atrás por su eje, girada vy grados (la boca mira a la derecha) y
    rodada vr grados sobre su eje (el filo se va hacia fuera, como en el sayabiki)."""
    o = S0.translation.copy()
    R = Matrix.Translation(o) @ Matrix.Rotation(math.radians(-vy), 4, "Z") @ Matrix.Translation(-o)
    V = R @ S0 @ Matrix.Rotation(math.radians(-vr), 4, "Z")
    return Matrix.Translation(V.col[2].xyz * vs) @ V

def en_vaina(V, d):   # catana sacada d metros de la vaina V
    return Matrix.Translation(-V.col[2].xyz * d) @ V

# ------------------------------------------------------------------ catana y vaina en la escena
with bpy.data.libraries.load(CAT) as (src, dst):
    dst.collections = [c for c in src.collections if c in ("Catana", "Saya")]
for c in dst.collections: sc.collection.children.link(c)

bpy.context.view_layer.objects.active = arm
for o in bpy.data.objects: o.select_set(False)
arm.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
eb = arm.data.edit_bones
H_D = B["RightHand"].matrix_local.copy(); H_I = B["LeftHand"].matrix_local.copy()
def hueso(nm, padre, M, largo=0.08):
    b = eb.new(nm); b.head = (0, 0, 0); b.tail = (0, largo, 0); b.matrix = M; b.parent = eb[padre]; b.use_deform = False
    return b
hueso("Vaina", "Hips", S0 @ R4, 0.15)
hueso("Catana_vaina", "Vaina", S0 @ R4, 0.1)
hueso("Catana", "Hips", S0 @ R4, 0.2)
hueso("Catana_mano", "RightHand", H_D @ GD @ R4, 0.1)
hueso("Agarre_I", "Catana", S0 @ GI.inverted(), 0.05)
hueso("IK_D", "Hips", H_D, 0.06); hueso("IK_I", "Hips", H_I, 0.06)   # marcadores: dónde se quiere cada mano
NUEVOS = ["Vaina", "Catana_vaina", "Catana", "Catana_mano", "Agarre_I", "IK_D", "IK_I"]
bpy.ops.object.mode_set(mode="OBJECT")
ctl = arm.data.collections.new("Controles")
for nm in NUEVOS: ctl.assign(B[nm])
for nm in ("Catana_vaina", "Catana_mano", "Agarre_I"): B[nm].hide = True

bpy.context.view_layer.update()
for cn, bn, extra in (("Catana", "Catana", Matrix.Identity(4)), ("Saya", "Vaina", Matrix.Translation((0.11, 0, 0)))):
    for o in list(bpy.data.collections[cn].objects):
        w = S0 @ extra @ o.matrix_world
        o.parent = arm; o.parent_type = "BONE"; o.parent_bone = bn
        bpy.context.view_layer.update(); o.matrix_world = w

P = arm.pose.bones
def ct(pb, nm, sub, inf=1.0):
    c = pb.constraints.new("COPY_TRANSFORMS"); c.name = nm; c.target = arm; c.subtarget = sub; c.influence = inf; return c
ct(P["Catana"], "En vaina", "Catana_vaina"); ct(P["Catana"], "En mano", "Catana_mano", 0.0)
for pb in P: pb.rotation_mode = "QUATERNION"

# ------------------------------------------------------------------ posar: rotaciones en ejes del cuerpo
def Rx(d): return Quaternion((1, 0, 0), math.radians(d))
def Ry(d): return Quaternion((0, 1, 0), math.radians(d))
def Rz(d): return Quaternion((0, 0, 1), math.radians(d))
QR = {b.name: b.matrix_local.to_quaternion() for b in B}
R3 = {b.name: b.matrix_local.to_3x3() for b in B}
HR = B["Hips"].matrix_local.inverted()

def girar(nm, Q):
    """Rota el hueso Q en ejes del cuerpo (como si sus padres estuvieran en reposo), alrededor de su cabeza."""
    r = QR[nm]; P[nm].rotation_quaternion = r.inverted() @ Q @ r

def colocar(nm, D):
    """Pone un hueso hijo de Hips en la matriz D (espacio del esqueleto con la cadera en reposo)."""
    m = B[nm].matrix_local.inverted() @ D
    P[nm].location = m.to_translation(); P[nm].rotation_quaternion = m.to_quaternion()

# piernas: IK de dos huesos en el plano sagital (y hacia atrás, z arriba)
def yz(nm, cab=True):
    v = B[nm].head_local if cab else B[nm].tail_local; return Vector((v.y, v.z))
CAD, ROD, TOB = yz("LeftUpperLeg"), yz("LeftLowerLeg"), yz("LeftFoot")
LT, LS = (ROD - CAD).length, (TOB - ROD).length
def ang(a, b): d = b - a; return math.atan2(d.x, -d.y)
AT0, AS0 = ang(CAD, ROD), ang(ROD, TOB)
def pierna(lado, cadera, tob, pie):
    d = tob - cadera; D = min(max(d.length, 0.25), LT + LS - 1e-4)
    phi = math.atan2(d.x, -d.y)
    al = math.acos(max(-1, min(1, (LT * LT + D * D - LS * LS) / (2 * LT * D))))
    be = math.acos(max(-1, min(1, (LS * LS + D * D - LT * LT) / (2 * LS * D))))
    at, as_ = phi - al, phi + be
    girar(lado + "UpperLeg", Rx(math.degrees(at - AT0)))
    girar(lado + "LowerLeg", Rx(math.degrees((as_ - AS0) - (at - AT0))))
    girar(lado + "Foot", Rx(pie - math.degrees(as_ - AS0)))

DEDOS = [(d, f, k) for d in ("Index", "Middle", "Ring", "Little") for f, k in (("Proximal", 53), ("Intermediate", 64), ("Distal", 54))]
# pulgar de la mano derecha rodeando el puño (buscado con pulgar_agarre.py, en ejes del cuerpo); la izquierda es su espejo
PULGAR = [Quaternion((0.9888, -0.0190, 0.0441, -0.1416)), Quaternion((0.9909, 0.0037, 0.1312, 0.0301)), Quaternion((0.9866, 0.0443, -0.1104, 0.1118))]
def puno(lado, v):
    s = 1 if lado == "Left" else -1
    for d, f, k in DEDOS: girar(lado + d + f, Ry(s * (k * v + 8 * (1 - v))))   # suelta: los dedos algo doblados, no rígidos
    for nm, q in zip(("ThumbMetacarpal", "ThumbProximal", "ThumbDistal"), PULGAR):
        if lado == "Left": q = Quaternion((q.w, q.x, -q.y, -q.z))
        girar(lado + nm, Quaternion().slerp(q, v) @ Rz(-s * 6 * (1 - v)))

# ------------------------------------------------------------------ resolvedor de brazo
LU = (B["RightLowerArm"].head_local - B["RightUpperArm"].head_local).length
LF = (B["RightHand"].head_local - B["RightLowerArm"].head_local).length
TOPE = {}
for pb in P:
    c = pb.constraints.get("Tope humano")
    if c: TOPE[pb.name] = (c.min_x, c.max_x, c.min_y, c.max_y, c.min_z, c.max_z)
def fuera(nm, M3):   # grados que la rotación local pasa de los topes
    e = M3.to_euler("XYZ"); t = TOPE.get(nm)
    if not t: return 0.0
    return math.degrees(sum(max(0, t[2 * i] - a) + max(0, a - t[2 * i + 1]) for i, a in enumerate(e)))
def cols(X, Y, Z): return Matrix((X, Y, Z)).transposed()
ALFA = {}
FALTA = {}   # lo que le falta a cada mano para llegar (m), por acción y fotograma

def resolver(lado, Hd, libre):
    """Brazo hacia la matriz de mano Hd (espacio del esqueleto). libre = solo importa la posición."""
    s = 1 if lado == "Left" else -1
    Ps = P[lado + "Shoulder"].matrix.to_3x3()
    S = P[lado + "UpperArm"].head.copy()
    W0 = Hd.to_translation(); W = W0.copy()
    d = W - S; Dm = LU + LF - 0.008
    if d.length > Dm: W = S + d.normalized() * Dm; d = W - S
    D = max(d.length, 0.05); dn = d.normalized()
    a = max(-1, min(1, (LU * LU + D * D - LF * LF) / (2 * LU * D)))
    c = S + dn * LU * a; r = LU * math.sqrt(max(0, 1 - a * a))
    ref = Vector((0, 0, -1)) if abs(dn.z) < 0.95 else Vector((0, 1, 0))
    e1 = (ref - dn * ref.dot(dn)).normalized(); e2 = dn.cross(e1)
    pref = Vector((s * 0.45, 0.35, -1)).normalized()   # codo natural: abajo, algo fuera y atrás
    Ru, Rl, Rh = R3[lado + "UpperArm"], R3[lado + "LowerArm"], R3[lado + "Hand"]
    Ku = Ru.inverted() @ R3[lado + "Shoulder"] @ Ps.inverted()
    Fh = Hd.to_3x3().normalized()
    previo = ALFA.get(lado); mejor = None
    for k in range(72):
        al = 2 * math.pi * k / 72
        nel = e1 * math.cos(al) + e2 * math.sin(al)
        E = c + nel * r
        u = (E - S).normalized(); f = (W - E).normalized()
        Zu = f.cross(u) if lado == "Left" else u.cross(f)
        if Zu.length < 1e-5: Zu = nel.cross(u) * (1 if lado == "Left" else -1)
        Zu.normalize(); Fu = cols(u.cross(Zu), u, Zu)
        zh = Fh.col[2] - f * Fh.col[2].dot(f)
        psi = math.atan2(Zu.cross(zh).dot(f), Zu.dot(zh)) if zh.length > 1e-5 and not libre else 0.0   # libre: la mano sigue al antebrazo
        pl = max(-math.radians(75), min(math.radians(75), psi))
        Zl = Quaternion(f, pl) @ Zu; Fl = cols(f.cross(Zl), f, Zl)
        Fhh = Fl if libre else Fh
        bu = Ku @ Fu; bl = Rl.inverted() @ Ru @ Fu.transposed() @ Fl; bh = Rh.inverted() @ Rl @ Fl.transposed() @ Fhh
        coste = 4 * (fuera(lado + "UpperArm", bu) + fuera(lado + "LowerArm", bl) + fuera(lado + "Hand", bh))
        coste += 30 * (1 - nel.dot(pref))
        if not libre:
            coste += 0.6 * math.degrees(f.angle(Fh.col[1])) + 0.12 * abs(math.degrees(pl))
        if previo is not None:
            dd = abs((al - previo + math.pi) % (2 * math.pi) - math.pi); coste += 0.4 * math.degrees(dd)
        if mejor is None or coste < mejor[0]: mejor = (coste, al, bu, bl, bh)
    ALFA[lado] = mejor[1]
    return [m.to_quaternion() for m in mejor[2:]], (W0 - W).length

# ------------------------------------------------------------------ pose completa a partir de parámetros
BASE = dict(sube=0.0, adel=0.0, gira=0.0, incl=0.0, pecho=0.0, cuello=0.0, giro_t=0.0, lado_t=0.0,
            tI=(0.0, 0.137, 0.0), tD=(0.0, 0.137, 0.0),   # tobillos: (y relativo, z, cabeceo del pie)
            bI=72.0, bD=72.0, sI=0.0, sD=0.0, cI=12.0, cD=12.0,   # brazos FK: bajar, balanceo (+ atrás), codo
            dvI=0.0, dvD=0.0, fxI=0.0, fxD=0.0,                    # muñecas FK: desviación cubital y flexión
            ikD=0.0, ikI=0.0, rotD=0.0, rotI=0.0, mano=0.0, pD=0.0, pI=0.0,
            vs=0.0, vy=0.0, vr=0.0, sac=0.0, D=None, I=None)
TOB_Y = {"Left": B["LeftFoot"].head_local.y, "Right": B["RightFoot"].head_local.y}
BRAZO = ("UpperArm", "LowerArm", "Hand")
CTX = {"accion": "", "f": 0}

def posar(p):
    for pb in P:
        if pb.name not in NUEVOS: pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    P["Root"].location = (0, p["sube"], p["adel"])      # Root: Y = arriba, Z = adelante
    girar("Hips", Rz(p["gira"]))
    girar("Spine", Rx(p["incl"]) @ Rz(p["giro_t"] * 0.5) @ Ry(p["lado_t"]))
    girar("Chest", Rx(p["pecho"]) @ Rz(p["giro_t"] * 0.5))
    girar("Neck", Rx(p["cuello"] - 0.5 * (p["incl"] + p["pecho"])) @ Rz(-0.85 * (p["giro_t"] + p["gira"])))   # la cabeza mira al frente
    girar("Head", Rx(-0.4 * (p["incl"] + p["pecho"])))
    for lado, t in (("Left", p["tI"]), ("Right", p["tD"])):
        cad = CAD + Vector((-p["adel"], p["sube"]))
        pierna(lado, cad, Vector((TOB_Y[lado] + t[0], t[1])), t[2])
    # hombros: acompañan al brazo cuando va adelante
    girar("LeftShoulder", Rz(0.12 * p["sI"])); girar("RightShoulder", Rz(-0.12 * p["sD"]))
    # brazos FK
    girar("LeftUpperArm", Rx(p["sI"]) @ Ry(p["bI"])); girar("RightUpperArm", Rx(p["sD"]) @ Ry(-p["bD"]))
    girar("LeftLowerArm", Rz(-p["cI"])); girar("RightLowerArm", Rz(p["cD"]))
    girar("LeftHand", Rz(p["dvI"]) @ Ry(p["fxI"])); girar("RightHand", Rz(-p["dvD"]) @ Ry(-p["fxD"]))
    puno("Left", p["pI"]); puno("Right", p["pD"])
    V = vaina_m(p["vs"], p["vy"], p["vr"]); colocar("Vaina", V @ R4)
    P["Catana_vaina"].location = (0, -p["sac"], 0)   # la hoja se desliza por el eje de la vaina
    if p["D"] is not None: colocar("IK_D", p["D"])
    if p["I"] is not None: colocar("IK_I", p["I"])
    P["Catana"].constraints["En mano"].influence = p["mano"]
    # brazos hacia su objetivo: se mezcla la pose FK con la resuelta
    trab = [(l, p[ik], p[rt], k, p.get("libre" + k, False)) for l, ik, rt, k in
            (("Right", "ikD", "rotD", "D"), ("Left", "ikI", "rotI", "I"))]
    activos = [(l, w, r, kk, lb) for l, w, r, kk, lb in trab if (w > 0 or r > 0) and p[kk] is not None]
    if activos:
        bpy.context.view_layer.update()
        Hm = P["Hips"].matrix @ HR
        for l, w, r, kk, lb in activos:
            qs, falta = resolver(l, Hm @ p[kk], lb)
            if w > 0.99: FALTA[(CTX["accion"], CTX["f"], l)] = falta
            for nm, q, peso in zip(BRAZO, qs, (w, w, r)):
                pb = P[l + nm]; q0 = pb.rotation_quaternion.copy()
                if q0.dot(q) < 0: q = -q
                pb.rotation_quaternion = q0.slerp(q, peso)
    else:
        ALFA.clear()

CANALES = []   # solo los huesos del cuerpo (los de pelo y ropa quedan libres) y los controles
for pb in P:
    if pb.name.startswith("J_"): continue
    CANALES.append((pb, "rotation_quaternion"))
    if pb.name == "Root" or pb.name in NUEVOS: CANALES.append((pb, "location"))
QPREV = {}
def clave(f):
    for pb, c in CANALES:
        if c == "rotation_quaternion":   # mismo hemisferio que la clave anterior: sin vueltas de 360° entre fotogramas
            q = pb.rotation_quaternion.copy(); q0 = QPREV.get(pb.name)
            if q0 is not None and q0.dot(q) < 0: pb.rotation_quaternion = -q
            QPREV[pb.name] = pb.rotation_quaternion.copy()
        pb.keyframe_insert(c, frame=f)
    P["Catana"].constraints["En mano"].keyframe_insert("influence", frame=f)

# objetivos de mano: ("k", matriz de catana) · ("vaina", d) catana saliendo de la vaina · ("saya", 0) sujeta la vaina
#                    ("m", pos) solo posición (la muñeca queda recta)
def mano_d(obj, V):
    t, a = obj
    if t == "k": return a @ GD.inverted()
    if t == "vaina": return en_vaina(V, a) @ GD.inverted()
    if t == "m": return Matrix.Translation(a) @ H_D.to_3x3().to_4x4()
def mano_i(obj, V):
    t, a = obj
    if t == "k": return a @ GI.inverted()
    if t == "saya": return V @ GIS.inverted()
    if t == "m": return Matrix.Translation(a) @ H_I.to_3x3().to_4x4()

def mezcla(M0, M1, u):
    l = M0.to_translation().lerp(M1.to_translation(), u); q = M0.to_quaternion().slerp(M1.to_quaternion(), u)
    return Matrix.Translation(l) @ q.to_matrix().to_4x4()

def suave(u): return u * u * (3 - 2 * u)

PASO = {"mano"}   # parámetros que cambian de golpe (en el fotograma de la clave siguiente)
def curva(llenas, k, f, j=None):
    """Curva continua por las claves (Hermite con tangentes limitadas, como las «auto-clamped» de Blender): pasa por
    las poses sin pararse en cada una y sin pasarse de largo; solo frena donde el valor da la vuelta."""
    ts = [fr for fr, _ in llenas]; vs = [(d[k] if j is None else d[k][j]) for _, d in llenas]
    if f <= ts[0]: return vs[0]
    if f >= ts[-1]: return vs[-1]
    i = max(i for i, t in enumerate(ts) if t <= f)
    if i == len(ts) - 1: return vs[-1]
    def tang(n):
        if n == 0 or n == len(ts) - 1: return 0.0
        a, b = vs[n] - vs[n - 1], vs[n + 1] - vs[n]
        if a * b <= 0: return 0.0
        m = (vs[n + 1] - vs[n - 1]) / (ts[n + 1] - ts[n - 1])
        lim = 3 * min(abs(a) / (ts[n] - ts[n - 1]), abs(b) / (ts[n + 1] - ts[n]))   # sin pasarse (Fritsch-Carlson)
        return max(-lim, min(lim, m))
    h = ts[i + 1] - ts[i]; s = (f - ts[i]) / h
    h00, h10, h01, h11 = 2 * s ** 3 - 3 * s * s + 1, s ** 3 - 2 * s * s + s, -2 * s ** 3 + 3 * s * s, s ** 3 - s * s
    return h00 * vs[i] + h10 * h * tang(i) + h01 * vs[i + 1] + h11 * h * tang(i + 1)
def interpola(keys, f):
    """keys = [(fotograma, {parámetros})]: cada clave hereda lo que no cambia; mezcla suave entre claves."""
    llenas, act = [], dict(BASE)
    for fr, d in keys: act = dict(act); act.update(d); llenas.append((fr, act))
    if f <= llenas[0][0]: k0 = k1 = llenas[0]
    elif f >= llenas[-1][0]: k0 = k1 = llenas[-1]
    else:
        i = max(i for i, (fr, _) in enumerate(llenas) if fr <= f); k0, k1 = llenas[i], llenas[min(i + 1, len(llenas) - 1)]
    u = 0.0 if k1[0] == k0[0] else suave((f - k0[0]) / (k1[0] - k0[0]))
    a, b = k0[1], k1[1]; p = {}
    for k in BASE:
        if k in ("D", "I"): continue
        va, vb = a[k], b[k]
        if k in PASO: p[k] = vb if f >= k1[0] else va
        elif isinstance(va, tuple): p[k] = tuple(curva(llenas, k, f, j) for j in range(len(va)))
        else: p[k] = curva(llenas, k, f)
    V = vaina_m(p["vs"], p["vy"], p["vr"])
    for k, fn in (("D", mano_d), ("I", mano_i)):
        oa, ob = a[k], b[k]
        if oa is None and ob is None: p[k] = None; continue
        oa = oa or ob; ob = ob or oa
        if k == "D":   # la hoja recién salida (o a punto de entrar) se queda en la boca mientras la mano la toma
            p["sac"] = oa[1] if oa[0] == "vaina" else (ob[1] if ob[0] == "vaina" else 0.0)
        p["libre" + k] = oa[0] == "m" and ob[0] == "m"
        if oa[0] == ob[0] == "vaina":
            d = oa[1] + (ob[1] - oa[1]) * u; p[k] = fn(("vaina", d), V)
            if k == "D": p["sac"] = d   # mientras está dentro, la vaina guía la hoja y la mano la sigue
        else: p[k] = mezcla(fn(oa, V), fn(ob, V), u)
    return p

ACCIONES = []
SOLO_ACC = os.environ.get("SOLO")   # para probar: genera solo estas acciones (separadas por comas)
def accion(nombre, keys, fin, ciclo=None, mano=None):
    """ciclo(f) → dict de parámetros que se suman encima de las claves (para andar y correr).
    mano = [(f, peso)]: paso gradual de la catana entre la vaina (0) y la mano (1), fuera de las claves."""
    if SOLO_ACC and nombre not in SOLO_ACC.split(","): return
    act = bpy.data.actions.new(nombre); act.use_fake_user = True
    arm.animation_data_create(); arm.animation_data.action = act
    ALFA.clear(); QPREV.clear(); CTX["accion"] = nombre
    for f in range(0, fin + 1):
        CTX["f"] = f
        p = interpola(keys, f)
        if f > 0:   # los brazos sueltos y la cabeza van un poco por detrás del cuerpo
            q = interpola(keys, max(0, f - 2))
            for k in ("sI", "sD", "bI", "bD", "cI", "cD", "cuello", "dvI", "dvD", "fxI", "fxD"): p[k] = q[k]
        if ciclo: p.update(ciclo(f, p))
        if mano:
            (f0, a0), (f1, a1) = mano; p["mano"] = a0 + (a1 - a0) * suave(min(1, max(0, (f - f0) / (f1 - f0))))
        posar(p); clave(f)
    act.frame_range = (0, fin); ACCIONES.append((nombre, fin))
    peor = max([v for (a, f, l), v in FALTA.items() if a == nombre] or [0])
    print("ACCION %s %d fotogramas · a la mano le falta como mucho %.3f m" % (nombre, fin + 1, peor))

# ------------------------------------------------------------------ posturas de la catana (espacio del cuerpo)
CHUDAN = catana_m((-0.02, -0.33, 1.13), (0.03, -0.74, 0.67), (0, -0.4, -1))
CHUDAN_BAJO = catana_m((-0.02, -0.35, 1.06), (0.03, -0.90, 0.42), (0, -0.3, -1))
AGACHADO = catana_m((-0.02, -0.38, 1.00), (0.03, -0.92, 0.38), (0, -0.3, -1))
JODAN_UKE = catana_m((-0.10, -0.28, 1.50), (0.6, 0.0, 0.8), (0, -1, 0.1))   # bloqueo alto en diagonal: manos a la derecha de la cara, punta arriba a la izquierda, filo al frente
CRUZADA = catana_m((-0.05, -0.38, 1.12), (1, -0.35, 0.05), (0, -0.2, 1))    # de camino a la vaina
DOS_MANOS = dict(ikD=1, ikI=1, rotD=1, rotI=1, mano=1, pD=1, pI=1, D=("k", CHUDAN), I=("k", CHUDAN))
GUARDIA = dict(DOS_MANOS, sube=-0.03, tI=(-0.12, 0.137, 0), tD=(0.10, 0.137, 0))

# --- reposo: respiración suave
accion("reposo_sin", [(0, dict(cI=10, cD=10, pI=0.25, pD=0.25)), (30, dict(sube=-0.006, incl=1.5, pecho=1)),
                      (60, dict(sube=0.0, incl=0.0, pecho=0))], 60)
accion("reposo_con", [(0, GUARDIA), (30, dict(sube=-0.036, incl=1.5, pecho=1)), (60, dict(sube=-0.03, incl=0, pecho=0))], 60)

# --- desenvainar: la izquierda sujeta la vaina y la gira (sayabiki), la derecha coge el puño y saca la hoja
SAC = 0.76   # la hoja (0,71 m) sale entera de la vaina
_e = lambda k, v: float(os.environ.get(k, v))
GT, IN, LA, GI_, VY = _e("GT", 34), _e("IN", 16), _e("LA", 8), _e("GI", 8), _e("VY", 20)
GT2, GI2, VY2, VS2 = _e("GT2", 10), _e("GI2", 12), _e("VY2", 30), _e("VS2", 0.10)
VR1, VR2 = _e("VR1", -60), _e("VR2", -70)   # sayabiki: la vaina rueda y el filo mira hacia fuera
accion("desenvainar", [
    (0, dict()),
    (5, dict(ikI=1, rotI=1, pI=1, I=("saya", 0), giro_t=8, incl=4)),
    (9, dict(vr=VR1)),
    (11, dict(ikD=1, rotD=1, pD=1, sube=-0.08, giro_t=GT, incl=IN, lado_t=LA, gira=GI_, vy=VY, vs=-0.03, D=("vaina", 0.0))),
    (15, dict(D=("vaina", 0.05), vs=0.0)),
    (25, dict(D=("vaina", SAC), vs=VS2, vy=VY2, vr=VR2, giro_t=GT2, lado_t=0, gira=GI2, incl=4, tD=(-0.14, 0.137, 0))),
    (27, dict(D=("vaina", SAC + 0.04))),
    (29, dict(I=("saya", 0))),
    (37, dict(GUARDIA, vs=0, vy=0, vr=0, giro_t=0, gira=0, incl=0)),
    (44, dict())], 44, mano=[(26, 0), (31, 1)])   # la hoja ya está fuera: pasa a la mano poco a poco

# --- envainar: la izquierda va a la boca de la vaina, la hoja entra y se suelta
accion("envainar", [
    (0, GUARDIA),
    (9, dict(I=("saya", 0), D=("k", CRUZADA), vs=0.05, vy=25, vr=VR2, giro_t=8, gira=6)),
    (18, dict(D=("vaina", SAC), vs=VS2, vy=VY2, vr=VR2, giro_t=GT2, gira=GI2, tD=(-0.14, 0.137, 0))),
    (36, dict(D=("vaina", 0.0), vs=-0.03, vy=VY, vr=VR1, giro_t=GT, gira=GI_, incl=IN, lado_t=LA, sube=-0.08, tD=(0.10, 0.137, 0))),

    (44, dict(ikD=0, rotD=0, pD=0, giro_t=8, incl=4, lado_t=2, vs=0, vy=0, vr=0, sube=-0.02, tI=(0, 0.137, 0), tD=(0, 0.137, 0))),
    (50, dict(ikI=0, rotI=0, pI=0, giro_t=0, gira=0, incl=0, lado_t=0, sube=0.0)),
    (54, dict())], 54, mano=[(13, 1), (18, 0)])   # la punta se alinea con la boca antes de entrar

# --- cubrirse con catana (bloqueo alto) y sin catana (guardia de puños delante de la cara)
accion("cubrirse_con", [
    (0, GUARDIA),
    (8, dict(D=("k", JODAN_UKE), I=("k", JODAN_UKE), sube=-0.07, incl=4, tI=(-0.16, 0.137, 0), tD=(0.14, 0.137, 0))),
    (11, dict(sube=-0.085, incl=5)),   # el golpe empuja un poco hacia abajo
    (36, dict(sube=-0.075, incl=4))], 36)
accion("cubrirse_sin", [
    (0, dict()),
    (8, dict(ikD=1, ikI=1, pD=1, pI=1, D=("m", (-0.09, -0.27, 1.50)), I=("m", (0.08, -0.31, 1.56)),
             sube=-0.06, incl=8, pecho=3, tI=(-0.14, 0.137, 0), tD=(0.12, 0.137, 0))),
    (11, dict(sube=-0.075, incl=9)),
    (36, dict(sube=-0.065, incl=8))], 36)

# --- caminar y correr: ciclos con los pies plantados (en el sitio)
def ciclo_paso(P_, L, apoyo, alto, sube0, bote, pie_desp, brazos, codo, incl, gir, carrera, arma=None):
    """arma = dict con los parámetros del brazo derecho que lleva la catana (se balancea menos)."""
    def f_(f, p):
        o = {}
        for lado, fase in (("Left", 0.0), ("Right", 0.5)):
            u = (f / P_ + fase) % 1.0
            if u < apoyo:
                s = u / apoyo; y = -L + 2 * L * s; z = 0.137
                pie = -12 * max(0, 1 - s / 0.15) + pie_desp * max(0, (s - 0.7) / 0.3) ** 1.5
                z += 0.15 * math.sin(math.radians(max(0, pie)))
            else:
                s = (u - apoyo) / (1 - apoyo); y = L - 2 * L * suave(s) + (0.12 * math.sin(math.pi * s) if carrera else 0)
                z = 0.137 + alto * math.sin(math.pi * s) ** (0.8 if carrera else 1)
                pie = pie_desp * (1 - s) - 12 * suave(s)
            o["tI" if lado == "Left" else "tD"] = (y, z, pie)
        w = 2 * math.pi * f / P_
        fm = 2 * math.pi * apoyo / 2   # mitad del apoyo: andando es el punto más alto; corriendo, el más bajo
        o["sube"] = sube0 + (-1 if carrera else 1) * bote * math.cos(2 * (w - fm))
        o["incl"] = incl + (1.2 if carrera else 0.5) * math.cos(2 * (w - fm))
        # pelvis y hombros giran al revés: con el pie izquierdo delante, cadera izquierda delante y hombro derecho delante
        o["gira"] = -gir * math.cos(w); o["giro_t"] = 1.8 * gir * math.cos(w)
        o["lado_t"] = (1.5 if carrera else 2.5) * math.sin(w)   # la cadera cae un poco del lado de la pierna en el aire
        lag = 0.25   # los brazos van un poco detrás del paso, y el codo detrás del hombro
        cw = math.cos(w - lag)
        o["sI"] = brazos * cw * (0.55 if cw > 0 else 1.0); o["sD"] = -brazos * cw   # el izquierdo va menos atrás: ahí está la vaina
        o["bI"] = 68.0
        o["cI"] = codo + 0.5 * brazos * (1 - math.cos(w - lag - 0.35)) / 2
        o["cD"] = codo + 0.5 * brazos * (1 + math.cos(w - lag - 0.35)) / 2
        o["pD"] = 0.7 if carrera else 0.3
        if arma:
            o.update(arma)
            o["sD"] = arma.get("sD", 0) - arma["oscila"] * math.cos(w - lag)
            o["cD"] = arma["cD"] + 0.3 * arma["oscila"] * (1 + math.cos(w - lag - 0.35)) / 2
            o["pD"] = 1
        return o
    return f_

EN_VAINA = dict(ikI=1, rotI=1, pI=1, I=("saya", 0))   # la mano izquierda descansa en la vaina (no se mueve suelta)
LLEVAR = dict(EN_VAINA, mano=1)   # la catana va en la mano derecha y el brazo se mueve suelto
accion("caminar_sin", [(0, EN_VAINA)], 32, ciclo_paso(32, 0.24, 0.6, 0.07, -0.035, 0.012, 32, 18, 14, 3, 5, False))
accion("caminar_con", [(0, LLEVAR)], 32, ciclo_paso(32, 0.24, 0.6, 0.07, -0.035, 0.012, 32, 18, 14, 4, 5, False,
                                                       dict(oscila=10, sD=-4, bD=76, cD=18, dvD=12, fxD=0)))
accion("correr_sin", [(0, EN_VAINA)], 20, ciclo_paso(20, 0.36, 0.38, 0.30, -0.08, 0.03, 45, 36, 80, 12, 7, True))
accion("correr_con", [(0, LLEVAR)], 20, ciclo_paso(20, 0.36, 0.38, 0.30, -0.08, 0.03, 45, 36, 80, 14, 7, True,
                                                      dict(oscila=18, sD=-8, bD=72, cD=50, dvD=28, fxD=0)))

# --- saltar: preparación, impulso, vuelo con piernas recogidas y caída amortiguada
def salto(con):
    brazos_atras = dict(sI=30, sD=45, bI=60, bD=65, cI=20, cD=20) if not con else dict(D=("k", CHUDAN_BAJO), I=("k", CHUDAN_BAJO))
    brazos_arriba = dict(sI=-70, sD=-70, bI=45, bD=45, cI=25, cD=25) if not con else dict(D=("k", CHUDAN), I=("k", CHUDAN))
    brazos_aire = dict(sI=-35, sD=-35, bI=60, bD=60, cI=35, cD=35) if not con else dict(D=("k", JODAN_UKE), I=("k", JODAN_UKE))
    brazos_caer = dict(sI=-15, sD=-15, bI=62, bD=62, cI=25, cD=25) if not con else dict(D=("k", CHUDAN_BAJO), I=("k", CHUDAN_BAJO))
    base = GUARDIA if con else dict()
    return [
        (0, base),
        (9, dict(brazos_atras, sube=-0.24, adel=-0.04, incl=22, pecho=6, tI=(0.0, 0.137, 0), tD=(0.0, 0.137, 0))),
        (13, dict(brazos_arriba, sube=0.04, adel=0.0, incl=4, pecho=0, tI=(0.02, 0.20, 40), tD=(0.02, 0.20, 40))),
        (19, dict(brazos_aire, sube=0.46, incl=10, tI=(0.05, 0.137 + 0.46 - 0.24, 15), tD=(0.08, 0.137 + 0.46 - 0.20, 20))),
        (25, dict(sube=0.40, tI=(0.0, 0.137 + 0.40 - 0.16, 10), tD=(0.02, 0.137 + 0.40 - 0.14, 10))),
        (30, dict(brazos_caer, sube=0.02, incl=6, tI=(-0.03, 0.15, -10), tD=(-0.03, 0.15, -10))),
        (34, dict(sube=-0.26, adel=-0.04, incl=20, pecho=5, tI=(0.0, 0.137, 0), tD=(0.0, 0.137, 0))),
        (38, dict(sube=-0.20, incl=15)),
        (46, dict(base, sube=-0.03 if con else 0.0, adel=0.0, incl=0, pecho=0,
                  **({} if con else dict(sI=0, sD=0, bI=72, bD=72, cI=12, cD=12))))]
accion("saltar_sin", salto(False), 46)
accion("saltar_con", salto(True), 46)

# --- agacharse: baja en 12 fotogramas y se queda agachado
accion("agacharse_sin", [(0, dict()),
    (12, dict(sube=-0.40, adel=-0.10, incl=24, pecho=8, tI=(-0.06, 0.137, 0), tD=(0.10, 0.137, 0),
              sI=-25, sD=-25, bI=70, bD=70, cI=40, cD=40, pI=0.4, pD=0.4)), (16, dict(sube=-0.415)), (40, dict(sube=-0.405))], 40)
accion("agacharse_con", [(0, GUARDIA),
    (12, dict(D=("k", AGACHADO), I=("k", AGACHADO), sube=-0.40, adel=-0.10, incl=20, pecho=6,
              tI=(-0.12, 0.137, 0), tD=(0.14, 0.137, 0))), (16, dict(sube=-0.415)), (40, dict(sube=-0.405))], 40)

# ------------------------------------------------------------------ comprobaciones
def eval_cat(nombre, f):
    arm.animation_data.action = bpy.data.actions[nombre]; sc.frame_set(f)
    return (arm.matrix_world @ P["Catana"].matrix).to_translation()
def salto_catana(nombre, f):   # cuánto se mueve la catana en el fotograma del cambio vaina ↔ mano
    return (eval_cat(nombre, f) - eval_cat(nombre, f - 1)).length
HAY = {a for a, _ in ACCIONES}
if "desenvainar" in HAY: print("SALTO_DESENVAINAR %.4f m (f26→f27)" % salto_catana("desenvainar", 27))
if "envainar" in HAY: print("SALTO_ENVAINAR %.4f m (f17→f18)" % salto_catana("envainar", 18))
def error_mano(nombre, f, lado="Right"):
    arm.animation_data.action = bpy.data.actions[nombre]; sc.frame_set(f)
    a = P[lado + "Hand"].head; b = P["IK_D" if lado == "Right" else "IK_I"].head
    return (a - b).length
for nm, f in (("desenvainar", 11), ("desenvainar", 25), ("envainar", 18), ("envainar", 36), ("cubrirse_con", 20),
              ("reposo_con", 10), ("saltar_con", 19), ("agacharse_con", 30)):
    if nm in HAY: print("ALCANCE %s f%d: mano derecha a %.3f m, izquierda a %.3f m de su objetivo" % (nm, f, error_mano(nm, f), error_mano(nm, f, "Left")))

arm.animation_data.action = bpy.data.actions[ACCIONES[0][0]]; sc.frame_start, sc.frame_end = 0, 60; sc.frame_set(0)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("GUARDADO", OUT)
if not CAPS: sys.exit()

# ------------------------------------------------------------------ tiras de fotogramas
os.makedirs(CAPS, exist_ok=True)
sc.render.engine = "BLENDER_EEVEE"
w = bpy.data.worlds.new("Fondo"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.53, 0.6, 1)
sun = bpy.data.objects.new("Sol", bpy.data.lights.new("Sol", "SUN")); sc.collection.objects.link(sun)
sun.data.energy = 3; sun.rotation_euler = (math.radians(50), 0, math.radians(30))
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.lens = 40
sc.render.resolution_x, sc.render.resolution_y = 360, 520
VISTAS = {"tres_cuartos": ((2.6, -3.4, 1.35), (0, 0, 1.05)), "lado": ((4.3, 0, 1.2), (0, 0, 1.05)),
          "frente": ((0, -4.3, 1.3), (0, 0, 1.05)), "manos": ((0.9, -1.5, 1.35), (0.05, -0.2, 1.15))}
def tira(nombre, fin, vistas, n=7):
    arm.animation_data.action = bpy.data.actions[nombre]
    filas = []
    for v in vistas:
        pos, mira = VISTAS[v]; cam.location = pos
        cam.rotation_euler = (Vector(mira) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
        fila = []
        for i in range(n):
            f = round(i * fin / (n - 1)); sc.frame_set(f)
            ruta = os.path.join(CAPS, "_tmp.png"); sc.render.filepath = ruta; bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(ruta); a = np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4)
            bpy.data.images.remove(im); fila.append(a)
        filas.append(np.concatenate(fila, axis=1))
    hoja = np.concatenate(filas[::-1], axis=0)   # numpy guarda de abajo arriba
    out = bpy.data.images.new(nombre, hoja.shape[1], hoja.shape[0], alpha=True); out.pixels.foreach_set(hoja.ravel())
    out.filepath_raw = os.path.join(CAPS, nombre + ".png"); out.file_format = "PNG"; out.save()
    print("TIRA", nombre)
SOLO = os.environ.get("TIRAS")
for nombre, fin in ACCIONES:
    if SOLO and nombre not in SOLO.split(","): continue
    vistas = ["tres_cuartos", "lado"] if nombre.split("_")[0] in ("caminar", "correr", "saltar", "agacharse") else ["tres_cuartos", "frente"]
    if nombre in ("reposo_con", "desenvainar", "envainar", "cubrirse_con"): vistas.append("manos")
    tira(nombre, fin, vistas)
os.remove(os.path.join(CAPS, "_tmp.png"))
print("CAPTURAS_OK")
