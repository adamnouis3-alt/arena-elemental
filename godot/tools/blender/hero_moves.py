# Animaciones anime del héroe hechas en Blender sobre el esqueleto del paquete UAL (Quaternius, CC0): vuelo
# (estacionario, lento, rápido, despegue, frenada, aterrizaje) y acrobacias de vuelo. Guarda
# assets/anim/anime/hero_moves.glb (maniquí + esqueleto + acciones + A_TPose de referencia), que
# tools/bake_hero_clips.gd hornea sobre el VRM del héroe igual que los clips del paquete.
#
# Cada clip se define con poses clave (diccionarios de parámetros, abajo). Los parámetros se interpolan con
# Catmull-Rom (cíclico en los bucles) y en cada fotograma se resuelve la pose: rotación del cuerpo alrededor de la
# cintura, columna y cabeza, y brazos / piernas por IK de dos huesos (mano y pie a un objetivo, codo y rodilla hacia
# un polo, palma y dedos orientados). Se inserta una clave por hueso y fotograma (30 fps): las curvas salen suaves
# y sin saltos de la IK.
#
# Marco del personaje en los parámetros: x = su izquierda, y = arriba, z = adelante. Ángulos en radianes:
#   body (cabeceo +adelante, alabeo +hacia su derecha, guiñada +hacia su izquierda) alrededor de la cintura
#   off: desplazamiento de la cadera (m) · spine1/2/3, neck, head: giros relativos (mismo orden de ejes)
#   hL / hR: mano (desde el hombro, en largos de brazo, marco del pecho) · eL / eR: polo del codo
#   pL / pR: normal de la palma (marco del pecho) · gL / gR: puño 0 (relajada) .. 1 (cerrada)
#   fL / fR: pie (desde la cadera, en largos de pierna, marco de la cadera) · kL / kR: polo de la rodilla
#   tL / tR: punta del pie (rad, + estirada)
#   wL / wR: dirección de la hoja del arma en esa mano (marco del pecho; (0,0,0) = sin arma: manda la palma) y
#   xL / xR: hacia dónde apuntan los nudillos (el filo, como en tools/bake_hero_clips.gd _pose: Basis(hoja×filo,
#   hoja, filo)). La hoja sale del lado del pulgar, perpendicular a los dedos, igual que el agarre del juego.
#
# Uso: blender -b --factory-startup -P tools/blender/hero_moves.py -- <ual1.glb> <salida.glb> [carpeta_png]
import bpy, sys, os, math
from mathutils import Vector, Matrix, Quaternion

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]
PNG = args[2] if len(args) > 2 else ""
FPS = 30
WAIST = 0.22 # m sobre la cadera: el punto alrededor del que gira el cuerpo (centro de masas aproximado)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
sc = bpy.context.scene
sc.render.fps = FPS
PB = arm.pose.bones
for pb in PB:
    pb.rotation_mode = 'QUATERNION'


def A(v):
    """marco del personaje (x izq, y arriba, z adelante) -> armadura (X izq, Z arriba, -Y adelante)"""
    return Vector((v[0], -v[2], v[1]))


AX_X = Vector((1, 0, 0)); AX_FWD = Vector((0, -1, 0)); AX_UP = Vector((0, 0, 1))


def R3(e):
    """(cabeceo, alabeo, guiñada) -> matriz 3x3 en la armadura"""
    p, r, y = e
    return (Matrix.Rotation(y, 3, AX_UP) @ Matrix.Rotation(r, 3, AX_FWD) @ Matrix.Rotation(p, 3, AX_X))


def rest3(n):
    return arm.data.bones[n].matrix_local.to_3x3()


def upd():
    bpy.context.view_layer.update()


def delta(n):
    """giro acumulado del hueso respecto a su reposo (espacio de armadura)"""
    return PB[n].matrix.to_3x3() @ rest3(n).inverted()


def set_rot(n, R):
    pb = PB[n]
    h = pb.head.copy()
    M = R.normalized().to_4x4()
    M.translation = h
    pb.matrix = M
    upd()


def rel(n, e, parent):
    """el hueso con el giro de su padre más e (en el marco ya girado del padre)"""
    set_rot(n, delta(parent) @ R3(e) @ rest3(n))


def basis(y, x):
    """base con +Y = y y +X lo más cerca posible de x"""
    y = y.normalized()
    x = (x - y * x.dot(y)).normalized()
    z = x.cross(y).normalized()
    return Matrix((x, y, z)).transposed()


def limb(up, lo, end, target, pole, frame_n):
    """IK de dos huesos: up/lo a un objetivo (vector en largos del miembro, marco de frame_n) con el codo o la
    rodilla hacia el polo; el eje de la bisagra va al +X de los dos huesos (como en el reposo del paquete)"""
    D = delta(frame_n)
    S = PB[up].head.copy()
    L1 = (arm.data.bones[up].tail_local - arm.data.bones[up].head_local).length
    L2 = (arm.data.bones[lo].tail_local - arm.data.bones[lo].head_local).length
    T = S + D @ A(target) * (L1 + L2)
    d = min(max((T - S).length, abs(L1 - L2) + 1e-3), (L1 + L2) * 0.995)
    u = (T - S).normalized()
    T = S + u * d
    a = (L1 * L1 - L2 * L2 + d * d) / (2 * d)
    h = math.sqrt(max(0.0, L1 * L1 - a * a))
    pv = D @ A(pole)
    pv = (pv - u * pv.dot(u)).normalized()
    E = S + u * a + pv * h
    d1 = (E - S).normalized(); d2 = (T - E).normalized()
    hinge = d1.cross(d2)
    if hinge.length < 1e-4:
        hinge = pv.cross(d1)
    set_rot(up, basis(d1, hinge))
    set_rot(lo, basis(d2, hinge))
    return d2


FING = [b.name for b in arm.data.bones if any(k in b.name for k in ("f_index", "f_middle", "f_ring", "f_pinky", "thumb"))
        and b.name.startswith("DEF")]


def finger_set(action, frame):
    arm.animation_data_create()
    arm.animation_data.action = bpy.data.actions[action]
    if hasattr(arm.animation_data, "action_slot") and bpy.data.actions[action].slots:
        arm.animation_data.action_slot = bpy.data.actions[action].slots[0]
    sc.frame_set(frame)
    upd()
    out = {n: PB[n].rotation_quaternion.copy() for n in FING}
    arm.animation_data.action = None
    for pb in PB:
        pb.rotation_quaternion = Quaternion(); pb.location = Vector(); pb.scale = Vector((1, 1, 1))
    upd()
    return out


RELAX = finger_set("Idle_Loop", 1)
FIST = finger_set("Sword_Idle", 1) if "Sword_Idle" in bpy.data.actions else finger_set("Punch_Cross", 10)

DEF_POSE = {
    "body": (0.0, 0.0, 0.0), "off": (0.0, 0.0, 0.0),
    "spine1": (0.0, 0.0, 0.0), "spine2": (0.0, 0.0, 0.0), "spine3": (0.0, 0.0, 0.0), "neck": (0.0, 0.0, 0.0),
    "head": (0.0, 0.0, 0.0), "cL": (0.0, 0.0, 0.0), "cR": (0.0, 0.0, 0.0),
    "hL": (0.25, -0.9, 0.05), "eL": (0.2, 0.0, -1.0), "pL": (-1.0, 0.0, 0.0), "gL": 0.15,
    "hR": (-0.25, -0.9, 0.05), "eR": (-0.2, 0.0, -1.0), "pR": (1.0, 0.0, 0.0), "gR": 0.15,
    "fL": (0.05, -0.98, 0.0), "kL": (0.0, 0.0, 1.0), "tL": 0.0,
    "fR": (-0.05, -0.98, 0.0), "kR": (0.0, 0.0, 1.0), "tR": 0.0,
    "wL": (0.0, 0.0, 0.0), "xL": (0.0, 0.0, 1.0), "wR": (0.0, 0.0, 0.0), "xR": (0.0, 0.0, 1.0),
    "aL": 9.0, "aR": 9.0, "ayL": 0.0, "ayR": 0.0,
}

HIP_REST = arm.data.bones["DEF-hips"].head_local.copy()


def grip_axes(side):
    """dedos (f) y hoja (b) de la mano en reposo, en la armadura: el agarre de hero_clips.gd grip()"""
    bn = arm.data.bones
    h = bn["DEF-hand." + side].head_local
    f = (bn["DEF-f_middle.01." + side].head_local - h).normalized()
    b = bn["DEF-f_index.01." + side].head_local - bn["DEF-f_pinky.01." + side].head_local
    b = (b - f * b.dot(f)).normalized()
    return f, b


GRIP = {sd: grip_axes(sd) for sd in ("L", "R")}


def hand_to_blade(side, blade, knuck):
    """giro de la mano para que la hoja apunte a blade y los nudillos (dedos) a knuck"""
    f0, b0 = GRIP[side]
    B0 = Matrix((b0, f0, b0.cross(f0))).transposed()
    b1 = blade.normalized()
    f1 = (knuck - b1 * knuck.dot(b1)).normalized()
    B1 = Matrix((b1, f1, b1.cross(f1))).transposed()
    set_rot("DEF-hand." + side, B1 @ B0.inverted() @ rest3("DEF-hand." + side))


def solve(P):
    for pb in PB:
        pb.rotation_quaternion = Quaternion(); pb.location = Vector(); pb.scale = Vector((1, 1, 1))
    upd()
    # cuerpo: gira alrededor de la cintura (WAIST sobre la cadera) y se desplaza off
    R = R3(P["body"])
    piv = HIP_REST + AX_UP * WAIST
    head = piv + R @ (HIP_REST - piv) + A(P["off"])
    M = (R @ rest3("DEF-hips")).to_4x4()
    M.translation = head
    PB["DEF-hips"].matrix = M
    upd()
    rel("DEF-spine.001", P["spine1"], "DEF-hips")
    rel("DEF-spine.002", P["spine2"], "DEF-spine.001")
    rel("DEF-spine.003", P["spine3"], "DEF-spine.002")
    rel("DEF-neck", P["neck"], "DEF-spine.003")
    rel("DEF-head", P["head"], "DEF-neck")
    for s, side in (("L", "L"), ("R", "R")):
        rel("DEF-shoulder." + side, P["c" + s], "DEF-spine.003")
        fore = limb("DEF-upper_arm." + side, "DEF-forearm." + side, None, P["h" + s], P["e" + s], "DEF-spine.003")
        Dc = delta("DEF-spine.003")
        wv = Vector(P["w" + s])
        if wv.length > 0.1: # con arma: la mano se orienta para que la hoja apunte donde se pide
            hand_to_blade(side, Dc @ A(wv), Dc @ A(P["x" + s]))
        else:
            palm = Dc @ A(P["p" + s])
            # palma: +X local de la mano izquierda, -X de la derecha (reposo del paquete en pose T)
            set_rot("DEF-hand." + side, basis(fore, palm if side == "L" else -palm))
        g = max(0.0, min(1.0, P["g" + s]))
        for n in FING:
            if n.endswith("." + side):
                PB[n].rotation_quaternion = RELAX[n].slerp(FIST[n], g)
        upd()
        limb("DEF-thigh." + side, "DEF-shin." + side, None, P["f" + s], P["k" + s], "DEF-hips")
        if P["a" + s] < 8.0: # carrera: el pie con su cabeceo respecto al suelo (plano al apoyar), no a la espinilla
            set_rot("DEF-foot." + side, R3((P["a" + s], 0.0, P["ay" + s])) @ rest3("DEF-foot." + side))
        else:
            rel("DEF-foot." + side, (P["t" + s], 0.0, 0.0), "DEF-shin." + side)


# ---------------------------------------------------------------- interpolación de parámetros
def flat(v):
    return list(v) if isinstance(v, (tuple, list)) else [v]


def unflat(proto, xs):
    return tuple(xs) if isinstance(proto, (tuple, list)) else xs[0]


def cr(p0, p1, p2, p3, t):
    t2 = t * t; t3 = t2 * t
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)


def full(P):
    o = dict(DEF_POSE)
    o.update(P)
    return o


def sample(keys, t, loop, length):
    """keys: [(segundo, pose)], pose interpolada en t (Catmull-Rom; cíclico si loop)"""
    ks = [(k[0], full(k[1])) for k in keys]
    if loop:
        ks = [(k[0], p) for k, p in zip(keys, [x[1] for x in ks])]
        if abs(ks[-1][0] - length) > 1e-6:
            ks.append((length, ks[0][1]))
    n = len(ks)
    i = 0
    while i < n - 2 and t > ks[i + 1][0]:
        i += 1
    t0, t1 = ks[i][0], ks[i + 1][0]
    u = 0.0 if t1 <= t0 else max(0.0, min(1.0, (t - t0) / (t1 - t0)))
    if loop:
        i0 = (i - 1) if i > 0 else n - 2
        i3 = (i + 2) if i + 2 < n else 1
    else:
        i0 = max(0, i - 1); i3 = min(n - 1, i + 2)
    out = {}
    for k in DEF_POSE:
        a, b, c, d = (flat(ks[j][1][k]) for j in (i0, i, i + 1, i3))
        out[k] = unflat(DEF_POSE[k], [cr(a[m], b[m], c[m], d[m], u) for m in range(len(b))])
    return out


def ease(u):
    return u * u * (3 - 2 * u)


# ---------------------------------------------------------------- acciones
KEY_BONES = ["DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck", "DEF-head"] + \
    [b + s for s in (".L", ".R") for b in ("DEF-shoulder", "DEF-upper_arm", "DEF-forearm", "DEF-hand", "DEF-thigh",
                                             "DEF-shin", "DEF-foot", "DEF-toe")] + FING


def make(name, length, loop, keys, extra=None):
    """crea la acción name (nombre del paquete: los bucles terminan en _Loop) con una clave por fotograma"""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    n = int(round(length * FPS))
    prev = {}
    for f in range(n + 1):
        t = min(length, f / FPS)
        P = sample(keys, t, loop, length)
        if extra:
            extra(P, t / length, t)
        solve(P)
        for sd in ("L", "R"): # carreras: distancia del tobillo resuelto al pedido mientras el pie está plantado
            if ("_ank" + sd) in P and P["_ank" + sd][1]:
                RUN_DIAG["err"] = max(RUN_DIAG["err"], (PB["DEF-shin." + sd].tail - P["_ank" + sd][0]).length)
        for b in KEY_BONES:
            if b not in PB:
                continue
            pb = PB[b]
            q = pb.rotation_quaternion.copy()
            if b in prev and prev[b].dot(q) < 0: # continuidad de signo (los giros de 360° no dan saltos)
                q.negate()
                pb.rotation_quaternion = q
            prev[b] = q
            pb.keyframe_insert("rotation_quaternion", frame=f)
            if b == "DEF-hips":
                pb.keyframe_insert("location", frame=f)
    arm.animation_data.action = None
    print("ACCION", name, round(length, 2), "s", n + 1, "fotogramas")
    return act


# ---------------------------------------------------------------- poses de vuelo
# Estacionario: casi de pie, el cuerpo un poco adelante, una pierna colgando y la otra recogida, brazos sueltos y
# algo separados por delante (equilibrio), respiración y balanceo lento.
HOVER_A = {"body": (0.12, 0.0, 0.0), "off": (0.0, 0.0, 0.0), "spine1": (0.02, 0, 0), "spine2": (0.03, 0, 0),
           "spine3": (-0.02, 0, 0), "neck": (-0.05, 0, 0), "head": (-0.06, 0, 0),
           "hL": (0.5, -0.7, 0.32), "eL": (0.7, -0.2, -0.8), "pL": (-0.6, -0.2, 0.6), "gL": 0.25,
           "hR": (-0.48, -0.72, 0.3), "eR": (-0.7, -0.2, -0.8), "pR": (0.6, -0.2, 0.6), "gR": 0.35,
           "fL": (0.08, -0.97, 0.06), "kL": (0.1, 0.0, 1.0), "tL": 0.55,
           "fR": (-0.07, -0.82, -0.18), "kR": (-0.1, 0.0, 1.0), "tR": 0.75}
HOVER_B = dict(HOVER_A, **{"off": (0.0, 0.035, 0.0), "spine2": (-0.01, 0, 0), "spine3": (-0.04, 0, 0),
                           "body": (0.1, 0.02, 0.03),
                           "hL": (0.52, -0.66, 0.36), "hR": (-0.5, -0.68, 0.34),
                           "fL": (0.07, -0.96, 0.1), "fR": (-0.07, -0.8, -0.22), "tR": 0.8})

# Lento: inclinado unos 40°, la cabeza mirando al frente, los brazos relajados hacia abajo y algo por delante de
# las caderas (nada de brazos atrás), piernas que se dejan llevar con un aleteo suave.
CRUISE_A = {"body": (0.72, 0.0, 0.0), "off": (0.0, 0.0, 0.0), "spine1": (0.03, 0, 0), "spine2": (0.02, 0, 0),
            "spine3": (-0.05, 0, 0), "neck": (-0.25, 0, 0), "head": (-0.32, 0, 0),
            "hL": (0.66, -0.66, 0.12), "eL": (0.6, 0.6, -0.6), "pL": (-0.2, -0.3, -1.0), "gL": 0.2,
            "hR": (-0.64, -0.68, 0.1), "eR": (-0.6, 0.6, -0.6), "pR": (0.2, -0.3, -1.0), "gR": 0.4,
            "fL": (0.06, -0.97, -0.12), "kL": (0.0, 0.0, 1.0), "tL": 0.7,
            "fR": (-0.06, -0.86, -0.3), "kR": (0.0, 0.0, 1.0), "tR": 0.8}
CRUISE_B = dict(CRUISE_A, **{"off": (0.0, 0.025, 0.0), "body": (0.68, 0.0, 0.0),
                             "fL": (0.06, -0.88, -0.28), "tL": 0.8, "fR": (-0.06, -0.96, -0.14), "tR": 0.7,
                             "hL": (0.68, -0.62, 0.14), "hR": (-0.66, -0.64, 0.12)})

# Rápido (turbo): casi horizontal, el brazo izquierdo estirado delante (puño) abriendo el aire, el derecho pegado al
# costado algo separado, piernas juntas y estiradas con una rodilla apenas doblada; vibración leve de velocidad.
FAST_A = {"body": (1.32, 0.0, 0.0), "off": (0.0, 0.0, 0.0), "spine1": (-0.04, 0, 0), "spine2": (-0.05, 0, 0),
          "spine3": (-0.06, 0, 0), "neck": (-0.45, 0, 0), "head": (-0.5, 0, 0),
          "cL": (0.0, 0.0, 0.12),
          "hL": (0.12, 0.62, 0.72), "eL": (0.8, -0.5, 0.0), "pL": (0.0, -0.2, 1.0), "gL": 1.0,
          "hR": (-0.32, -0.88, -0.1), "eR": (-0.5, 0.2, -1.0), "pR": (1.0, 0.0, 0.2), "gR": 0.85,
          "fL": (0.04, -0.99, -0.08), "kL": (0.0, 0.0, 1.0), "tL": 0.9,
          "fR": (-0.04, -0.93, -0.2), "kR": (0.0, 0.0, 1.0), "tR": 0.95}
FAST_B = dict(FAST_A, **{"off": (0.0, 0.012, 0.0), "body": (1.3, 0.015, 0.0),
                         "hL": (0.13, 0.6, 0.74), "fL": (0.04, -0.97, -0.14), "fR": (-0.04, -0.96, -0.14)})

# Despegue: se agacha un instante y se lanza hacia arriba, brazos que suben abiertos y piernas que se recogen.
CROUCH = {"body": (0.32, 0.0, 0.0), "off": (0.0, -0.2, 0.02), "spine2": (0.1, 0, 0), "head": (-0.2, 0, 0),
          "hL": (0.4, -0.65, 0.32), "eL": (0.6, 0.2, -1.0), "pL": (-0.6, 0, 0.6), "gL": 0.5,
          "hR": (-0.38, -0.65, 0.3), "eR": (-0.6, 0.2, -1.0), "pR": (0.6, 0, 0.6), "gR": 0.6,
          "fL": (0.1, -0.6, 0.18), "kL": (0.2, 0.0, 1.0), "tL": 0.1,
          "fR": (-0.1, -0.6, 0.12), "kR": (-0.2, 0.0, 1.0), "tR": 0.1}
LAUNCH = {"body": (-0.12, 0.0, 0.0), "off": (0.0, 0.08, 0.0), "spine2": (-0.12, 0, 0), "spine3": (-0.08, 0, 0),
          "head": (-0.15, 0, 0),
          "hL": (0.62, 0.72, 0.18), "eL": (0.6, -0.3, -0.7), "pL": (0.3, -0.4, 0.8), "gL": 0.1,
          "hR": (-0.62, 0.72, 0.18), "eR": (-0.6, -0.3, -0.7), "pR": (-0.3, -0.4, 0.8), "gR": 0.3,
          "fL": (0.05, -0.99, -0.05), "kL": (0.0, 0.0, 1.0), "tL": 0.9,
          "fR": (-0.05, -0.8, -0.3), "kR": (0.0, 0.0, 1.0), "tR": 0.9}

# Frenada: el cuerpo se echa atrás, las piernas por delante con las rodillas dobladas y los brazos abiertos por
# delante, como quien frena contra el aire.
BRAKE = {"body": (-0.45, 0.0, 0.0), "off": (0.0, 0.0, 0.0), "spine1": (0.05, 0, 0), "spine2": (0.1, 0, 0),
         "spine3": (0.06, 0, 0), "neck": (0.15, 0, 0), "head": (0.2, 0, 0),
         "hL": (0.88, -0.12, 0.38), "eL": (0.4, -0.8, -0.4), "pL": (0.3, 0.0, 1.0), "gL": 0.0,
         "hR": (-0.88, -0.12, 0.38), "eR": (-0.4, -0.8, -0.4), "pR": (-0.3, 0.0, 1.0), "gR": 0.4,
         "fL": (0.12, -0.86, 0.36), "kL": (0.2, 0.3, 1.0), "tL": 0.35,
         "fR": (-0.12, -0.92, 0.2), "kR": (-0.2, 0.3, 1.0), "tR": 0.45}

# Llegada al suelo: piernas abajo listas para recibir el peso, brazos algo abiertos para equilibrar.
LAND = {"body": (0.15, 0.0, 0.0), "off": (0.0, 0.0, 0.0), "spine2": (0.05, 0, 0), "head": (-0.1, 0, 0),
        "hL": (0.5, -0.6, 0.25), "eL": (0.6, 0.0, -1.0), "pL": (-0.6, 0.2, 0.6), "gL": 0.2,
        "hR": (-0.5, -0.6, 0.25), "eR": (-0.6, 0.0, -1.0), "pR": (0.6, 0.2, 0.6), "gR": 0.4,
        "fL": (0.1, -0.93, 0.1), "kL": (0.2, 0.0, 1.0), "tL": 0.25,
        "fR": (-0.1, -0.88, -0.05), "kR": (-0.2, 0.0, 1.0), "tR": 0.3}

# Acrobacias: TUCK = bola (rodillas al pecho, brazos abrazándolas), SPREAD = abierto como una estrella,
# DRILL = taladro (brazos cruzados al pecho, piernas juntas y estiradas).
TUCK = {"spine1": (0.2, 0, 0), "spine2": (0.25, 0, 0), "spine3": (0.15, 0, 0), "neck": (0.2, 0, 0), "head": (0.15, 0, 0),
        "hL": (0.05, -0.25, 0.75), "eL": (0.6, -0.6, -0.4), "pL": (-1.0, 0, 0.0), "gL": 0.9,
        "hR": (-0.05, -0.25, 0.75), "eR": (-0.6, -0.6, -0.4), "pR": (1.0, 0, 0.0), "gR": 0.9,
        "fL": (0.08, -0.3, 0.42), "kL": (0.1, 0.2, 1.0), "tL": 0.8,
        "fR": (-0.08, -0.3, 0.42), "kR": (-0.1, 0.2, 1.0), "tR": 0.8}
SPREAD = {"spine2": (-0.12, 0, 0), "spine3": (-0.08, 0, 0), "head": (-0.15, 0, 0),
          "hL": (0.95, 0.1, 0.05), "eL": (0.2, -0.4, -1.0), "pL": (0.0, -1.0, 0.2), "gL": 0.0,
          "hR": (-0.95, 0.1, 0.05), "eR": (-0.2, -0.4, -1.0), "pR": (0.0, -1.0, 0.2), "gR": 0.4,
          "fL": (0.3, -0.92, -0.05), "kL": (0.2, 0.0, 1.0), "tL": 0.9,
          "fR": (-0.3, -0.92, -0.05), "kR": (-0.2, 0.0, 1.0), "tR": 0.9}
DRILL = {"spine2": (0.0, 0, 0), "head": (-0.1, 0, 0),
         "hL": (-0.2, -0.05, 0.38), "eL": (0.4, -0.6, -0.3), "pL": (0.0, 0.0, -1.0), "gL": 1.0,
         "hR": (0.2, 0.0, 0.36), "eR": (-0.4, -0.6, -0.3), "pR": (0.0, 0.0, -1.0), "gR": 1.0,
         "fL": (0.02, -0.99, 0.0), "kL": (0.0, 0.0, 1.0), "tL": 1.0,
         "fR": (-0.02, -0.99, 0.0), "kR": (0.0, 0.0, 1.0), "tR": 1.0}


def mix(a, b, **over):
    o = dict(full(a))
    for k, v in full(b).items():
        if k in b:
            o[k] = v
    o.update(over)
    return o


def body_add(d_p=0.0, d_r=0.0, d_y=0.0):
    """giro extra del cuerpo durante la acrobacia, en función de su progreso u"""
    def f(P, u, t):
        p, r, y = P["body"]
        P["body"] = (p + d_p(u) if callable(d_p) else p, r + d_r(u) if callable(d_r) else r,
                     y + d_y(u) if callable(d_y) else y)
    return f


def spin(total, a=0.12, b=0.85):
    """ángulo de un giro que arranca en a, termina en b (fracción del clip) y acelera y frena con suavidad"""
    return lambda u: total * ease(max(0.0, min(1.0, (u - a) / (b - a))))


# ---------------------------------------------------------------- quieto sin arma
# Contrapposto relajado: el peso en la pierna derecha (cadera algo hacia ese lado), la izquierda suelta con la rodilla
# un poco doblada y el pie adelantado y abierto; hombros caídos, codos algo doblados, manos un poco por delante de
# los muslos con los dedos sueltos; la cabeza ligeramente ladeada. Respira (el pecho sube) y reparte el peso.
IDLE_A = {"body": (0.0, 0.035, 0.03), "off": (-0.03, -0.012, 0.0), "spine1": (0.0, -0.03, 0.0), "spine2": (-0.02, -0.02, -0.02),
          "spine3": (-0.03, -0.01, -0.02), "neck": (0.03, 0.0, 0.04), "head": (0.02, -0.05, 0.08),
          "cL": (0.0, 0.0, -0.04), "cR": (0.0, 0.0, 0.04),
          "hL": (0.17, -0.86, 0.2), "eL": (0.35, -0.2, -1.0), "pL": (-0.85, 0.0, -0.2), "gL": 0.4,
          "hR": (-0.14, -0.86, 0.17), "eR": (-0.35, -0.2, -1.0), "pR": (0.85, 0.0, -0.2), "gR": 0.45,
          "fL": (0.17, -0.95, 0.13), "kL": (0.35, 0.0, 1.0), "tL": 0.12,
          "fR": (-0.07, -0.99, 0.0), "kR": (-0.1, 0.0, 1.0), "tR": 0.0}
IDLE_B = dict(IDLE_A, **{"off": (-0.028, -0.006, 0.0), "spine2": (-0.04, -0.02, -0.02), "spine3": (-0.055, -0.01, -0.02),
                         "cL": (0.0, 0.0, -0.01), "cR": (0.0, 0.0, 0.01), "head": (0.0, -0.04, 0.1),
                         "hL": (0.18, -0.85, 0.22), "hR": (-0.15, -0.85, 0.19)})
IDLE_C = dict(IDLE_A, **{"body": (0.0, 0.02, -0.02), "off": (-0.018, -0.01, 0.0), "head": (0.03, -0.03, -0.05),
                         "fL": (0.16, -0.96, 0.1), "hL": (0.16, -0.86, 0.18), "hR": (-0.15, -0.86, 0.2)})


# ---------------------------------------------------------------- guardia con katana (de pie)
# Guardia baja a una mano, lista para pelear: pie izquierdo delante y el derecho atrás con el talón algo levantado,
# rodillas dobladas, el cuerpo un poco girado y bajado; la katana en la derecha, al costado y por delante de la
# cadera con la punta adelante y abajo (el filo hacia abajo); la mano izquierda abierta delante, a la altura del
# estómago. Nada queda detrás del cuerpo. Respira y se balancea un poco sobre las piernas.
ARMED_A = {"body": (0.1, 0.0, -0.22), "off": (0.0, -0.07, 0.0), "spine1": (0.02, 0, 0.04), "spine2": (0.03, 0.0, 0.06),
           "spine3": (0.02, 0.0, 0.06), "neck": (-0.03, 0, 0.03), "head": (-0.08, 0.0, 0.05),
           "cL": (0.0, 0.0, -0.02), "cR": (0.0, 0.0, 0.02),
           "hL": (0.22, -0.42, 0.62), "eL": (0.7, -0.6, -0.3), "pL": (-0.35, -0.45, 0.8), "gL": 0.2,
           "hR": (-0.36, -0.52, 0.46), "eR": (-0.85, -0.4, -0.3), "wR": (-0.2, -0.12, 0.97), "xR": (0.0, -1.0, -0.12), "gR": 1.0,
           "fL": (0.12, -0.9, 0.3), "kL": (0.2, 0.0, 1.0), "tL": 0.0,
           "fR": (-0.2, -0.9, -0.24), "kR": (-0.35, 0.0, 1.0), "tR": 0.25}
ARMED_B = dict(ARMED_A, **{"off": (0.0, -0.082, 0.0), "spine2": (0.0, 0.0, 0.06), "spine3": (-0.015, 0.0, 0.06),
                           "hL": (0.23, -0.4, 0.63), "hR": (-0.36, -0.53, 0.47), "wR": (-0.19, -0.1, 0.98)})
ARMED_C = dict(ARMED_A, **{"off": (0.012, -0.075, 0.0), "body": (0.1, 0.02, -0.2), "head": (-0.08, 0.0, 0.02),
                           "hR": (-0.35, -0.51, 0.47), "wR": (-0.22, -0.13, 0.97)})


# ---------------------------------------------------------------- combate en vuelo (katana en la derecha)
def _n(v):
    l = math.sqrt(sum(x * x for x in v)) or 1.0
    return tuple(x / l for x in v)


def _x(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def sw(base, h, d, axis, **over):
    """pose de golpe: mano derecha en h, la hoja hacia d y el filo hacia donde avanza el corte (giro alrededor
    de axis, regla de la mano derecha)"""
    o = dict(base)
    o.update({"hR": h, "wR": _n(d), "xR": _n(_x(axis, _n(d))), "gR": 1.0})
    o.update(over)
    return o


UP = (0, 1, 0); DOWN = (0, -1, 0); LEFT = (1, 0, 0); RIGHT = (-1, 0, 0)
# en vuelo, lista: algo inclinado, piernas en el aire (una rodilla delante, la otra atrás), la hoja delante
AIR = {"body": (0.3, 0.0, 0.0), "spine3": (-0.04, 0, 0), "neck": (-0.12, 0, 0), "head": (-0.12, 0, 0),
       "hL": (0.6, -0.5, 0.25), "eL": (0.6, -0.3, -0.7), "pL": (0.0, -1.0, 0.2), "gL": 0.15,
       "fL": (0.08, -0.78, 0.25), "kL": (0.1, 0.0, 1.0), "tL": 0.6,
       "fR": (-0.06, -0.9, -0.28), "kR": (0.0, 0.0, 1.0), "tR": 0.8,
       "eR": (-0.7, -0.6, -0.4)}
AIR = sw(AIR, (-0.22, -0.45, 0.55), (0.1, 0.45, 0.88), LEFT)
LEGS_TUCK = {"fL": (0.08, -0.5, 0.38), "fR": (-0.08, -0.55, 0.3), "tL": 0.7, "tR": 0.7}
LEGS_SPLIT = {"fL": (0.15, -0.9, 0.3), "fR": (-0.1, -0.82, -0.48), "tL": 0.8, "tR": 0.9}
LEGS_LONG = {"fL": (0.04, -0.98, -0.12), "fR": (-0.04, -0.95, -0.25), "tL": 0.95, "tR": 0.95}
LEGS_WIDE = {"fL": (0.35, -0.9, 0.05), "fR": (-0.35, -0.9, -0.05), "tL": 0.9, "tR": 0.9}


def m(*ds, **over):
    o = {}
    for d in ds:
        o.update(d)
    o.update(over)
    return o


def slash_h(t0, w, r, e, wide=1.0):
    """corte horizontal de derecha a izquierda: [(t, pose)] con el golpe a 0,55 del tramo w → r"""
    c = w + 0.55 * (r - w)
    return [(w, sw(m(AIR, LEGS_TUCK, body=(0.35, 0.0, -0.25 * wide), spine2=(0, 0, -0.35), spine3=(0, 0, -0.3),
                     hL=(0.45, -0.1, 0.6)), (-0.8, 0.05, -0.1), (-0.55, 0.1, -0.83), UP)),
            ((w + c) / 2, sw(m(AIR, body=(0.35, 0.05, -0.12 * wide), spine2=(0, 0, -0.18), spine3=(0, 0, -0.15)),
                             (-0.55, 0.05, 0.6), (-0.75, 0.05, 0.65), UP)),
            (c, sw(m(AIR, body=(0.35, 0.1, 0.0), hL=(0.65, -0.3, 0.1)), (0.02, 0.2, 0.85), (0.0, 0.34, 0.94), UP)),
            ((c + r) / 2, sw(m(AIR, LEGS_SPLIT, body=(0.35, 0.12, 0.15 * wide), spine2=(0, 0, 0.15), spine3=(0, 0, 0.15),
                               hL=(0.7, -0.4, -0.25)), (0.4, 0.05, 0.65), (0.7, 0.0, 0.7), UP)),
            (r, sw(m(AIR, LEGS_SPLIT, body=(0.35, 0.12, 0.3 * wide), spine2=(0, 0, 0.3), spine3=(0, 0, 0.3),
                     hL=(0.7, -0.4, -0.4)), (0.6, 0.05, 0.4), (0.85, 0.0, -0.25), UP))]


def slash_back(w, r):
    """revés de izquierda a derecha"""
    c = w + 0.55 * (r - w)
    return [(w, sw(m(AIR, LEGS_TUCK, body=(0.35, -0.05, 0.3), spine2=(0, 0, 0.35), spine3=(0, 0, 0.3), hL=(0.7, -0.5, -0.3)),
                   (0.65, 0.1, 0.2), (0.8, 0.05, -0.6), DOWN)),
            ((w + c) / 2, sw(m(AIR, body=(0.35, -0.05, 0.15), spine2=(0, 0, 0.15)), (0.45, 0.08, 0.6), (0.75, 0.05, 0.65), DOWN)),
            (c, sw(m(AIR, body=(0.35, -0.1, 0.0), hL=(0.55, -0.2, 0.4)), (0.0, 0.22, 0.85), (0.0, 0.34, 0.94), DOWN)),
            ((c + r) / 2, sw(m(AIR, LEGS_SPLIT, body=(0.35, -0.12, -0.15), spine2=(0, 0, -0.15), hL=(0.6, -0.1, 0.6)),
                             (-0.45, 0.05, 0.6), (-0.7, 0.0, 0.7), DOWN)),
            (r, sw(m(AIR, LEGS_SPLIT, body=(0.35, -0.12, -0.3), spine2=(0, 0, -0.3), spine3=(0, 0, -0.25), hL=(0.6, -0.1, 0.6)),
                   (-0.6, 0.05, 0.4), (-0.85, 0.0, -0.2), DOWN))]


def slash_up(w, r, extra=None):
    """corte diagonal ascendente: de abajo a la derecha hacia arriba a la izquierda; el cuerpo sube y se arquea"""
    c = w + 0.55 * (r - w)
    ax = _n((-0.75, 0.0, 0.0) if False else (-0.8, -0.45, 0.35))
    return [(w, sw(m(AIR, LEGS_TUCK, body=(0.5, 0.0, -0.3), spine2=(0.1, 0, -0.3), spine3=(0.05, 0, -0.25), hL=(0.5, 0.0, 0.55)),
                   (-0.55, -0.7, 0.0), (-0.4, -0.6, -0.7), ax)),
            ((w + c) / 2, sw(m(AIR, body=(0.4, 0.0, -0.15), spine2=(0.05, 0, -0.15)), (-0.35, -0.45, 0.6), (-0.4, -0.35, 0.85), ax)),
            (c, sw(m(AIR, body=(0.2, 0.05, 0.0), hL=(0.7, -0.3, 0.1)), (0.0, 0.05, 0.85), (0.15, 0.35, 0.92), ax)),
            ((c + r) / 2, sw(m(AIR, LEGS_LONG, body=(0.0, 0.08, 0.15), spine2=(-0.1, 0, 0.15), spine3=(-0.1, 0, 0.1),
                               hL=(0.7, -0.5, -0.3)), (0.35, 0.45, 0.6), (0.5, 0.75, 0.4), ax)),
            (r, sw(m(AIR, LEGS_LONG, body=(-0.25, 0.08, 0.25), spine2=(-0.15, 0, 0.2), spine3=(-0.12, 0, 0.15), head=(0.1, 0, 0),
                     hL=(0.7, -0.6, -0.4)), (0.45, 0.8, 0.25), (0.45, 0.75, -0.5), ax))]


def slash_down(w, r):
    """corte diagonal descendente: desde arriba a la derecha hacia abajo a la izquierda; el cuerpo se lanza en picado"""
    c = w + 0.55 * (r - w)
    ax = _n((0.85, -0.35, -0.3))
    return [(w, sw(m(AIR, body=(-0.15, 0.0, -0.2), spine2=(-0.1, 0, -0.2), spine3=(-0.15, 0, -0.15), head=(0.05, 0, 0),
                     hL=(0.6, 0.2, 0.4), fL=(0.08, -0.6, 0.4), fR=(-0.08, -0.85, -0.1)),
                   (-0.3, 0.85, -0.1), (-0.25, 0.4, -0.88), ax)),
            ((w + c) / 2, sw(m(AIR, body=(0.1, 0.0, -0.1), spine2=(-0.05, 0, -0.1)), (-0.2, 0.75, 0.4), (-0.2, 0.85, 0.45), ax)),
            (c, sw(m(AIR, body=(0.45, 0.0, 0.0), hL=(0.6, -0.3, 0.1)), (0.0, 0.2, 0.85), (0.15, 0.0, 1.0), ax)),
            ((c + r) / 2, sw(m(AIR, body=(0.7, 0.0, 0.1), spine2=(0.12, 0, 0.1), fL=(0.06, -0.7, -0.4), fR=(-0.06, -0.6, -0.6),
                               hL=(0.7, -0.4, -0.3)), (0.25, -0.3, 0.65), (0.35, -0.65, 0.65), ax)),
            (r, sw(m(AIR, body=(0.85, 0.0, 0.2), spine2=(0.15, 0, 0.15), spine3=(0.1, 0, 0.1), fL=(0.06, -0.75, -0.4),
                     fR=(-0.06, -0.65, -0.6), tL=0.9, tR=0.9, hL=(0.7, -0.5, -0.4)), (0.4, -0.6, 0.35), (0.45, -0.85, 0.15), ax))]


# ---------------------------------------------------------------- carreras
# Ciclo de carrera con los pies por trayectoria: cada pie apoya PH_ST del ciclo (planta en el suelo y quieta en el
# mundo mientras el cuerpo avanza a RUN_V m/s: los pies no resbalan si el juego reproduce el clip a hs / RUN_V) y
# en el vuelo sube el talón detrás, adelanta la rodilla alta y estira la pierna para el siguiente apoyo. La cadera
# baja al apoyar y sube en el vuelo (dos veces por ciclo), gira con la pierna que avanza y los hombros contra ella.
RUN_T = 0.66 # s por ciclo (dos pasos) a velocidad 1
RUN_V = 7.5 # m/s que recorre el clip a velocidad 1
PH_ST = 0.13 # fracción del ciclo con cada pie apoyado
LEG_L = {sd: (arm.data.bones["DEF-thigh." + sd].length + arm.data.bones["DEF-shin." + sd].length) for sd in ("L", "R")}
THIGH0 = {sd: arm.data.bones["DEF-thigh." + sd].head_local.copy() for sd in ("L", "R")}
ANKLE_Z = arm.data.bones["DEF-shin.L"].tail_local.z
RUN_DIAG = {"err": 0.0, "reach": 0.0}


def _cr_path(pts, w):
    """punto de una curva Catmull-Rom abierta por pts [(w, (adelante, alto))] en w"""
    i = 0
    while i < len(pts) - 2 and w > pts[i + 1][0]:
        i += 1
    w0, w1 = pts[i][0], pts[i + 1][0]
    u = 0.0 if w1 <= w0 else max(0.0, min(1.0, (w - w0) / (w1 - w0)))
    a = pts[max(0, i - 1)][1]; b = pts[i][1]; c = pts[i + 1][1]; d = pts[min(len(pts) - 1, i + 2)][1]
    return tuple(cr(a[k], b[k], c[k], d[k], u) for k in range(2))


def run_extra(lean, bob, kick, knee, land_ahead, twist, sway=None, T=None, V=None, st=None, roll=0.025, head=0.0,
              push=0.75, reach=0.0):
    """extra() de make(): piernas, rebote, giro de cadera y hombros de un ciclo de carrera. lean: cabeceo del cuerpo
    (rad); bob: m que baja la cadera al apoyar; kick: alto del talón detrás (m); knee: alto del pie al adelantar
    la rodilla (m); land_ahead: m por delante de la cadera donde apoya; twist: giro de cadera (rad). sway(P, u)
    mueve la parte de arriba (brazos) con la fase. T, V, st: duración del ciclo, m/s que cubre y fracción de apoyo
    de cada pie (por defecto RUN_T, RUN_V, PH_ST). roll: alabeo de la cadera; head: cuánto deja la cabeza al frente
    (0..1: el cuello y la cabeza deshacen el giro y el cabeceo del pecho); push: cuánto se estira el tobillo al
    despegar (rad); reach: m que el pie se adelanta de más en el vuelo antes de bajar al apoyo (zancada amplia)."""
    T = RUN_T if T is None else T
    V = RUN_V if V is None else V
    st = PH_ST if st is None else st
    S = V * st * T # m que recorre el pie apoyado

    def ex(P, u, t):
        # rebote: abajo a mitad de cada apoyo (u = st/2 y 0,5 + st/2), arriba en el vuelo
        c2 = math.cos(4 * math.pi * (u - st / 2))
        P["off"] = (P["off"][0], P["off"][1] - bob * (0.5 + 0.5 * c2) + 0.012, P["off"][2])
        yaw = twist * math.sin(2 * math.pi * (u - st / 2) + math.pi / 2) # la cadera gira con la pierna que avanza
        b = P["body"]
        rl = roll * math.sin(2 * math.pi * u)
        P["body"] = (lean + b[0] + 0.03 * c2, b[1] + rl, b[2] + yaw)
        P["spine2"] = (P["spine2"][0], P["spine2"][1] - rl * 0.5, P["spine2"][2] - yaw * 0.9) # los hombros contra la cadera
        P["spine3"] = (P["spine3"][0], P["spine3"][1] - rl * 0.4, P["spine3"][2] - yaw * 0.6)
        if head > 0.0: # cabeza al frente: el pecho queda girado -0,5·yaw y cabecea 0,03·c2
            P["neck"] = (P["neck"][0] - 0.015 * c2 * head, P["neck"][1] - rl * 0.05 * head, P["neck"][2] + yaw * 0.25 * head)
            P["head"] = (P["head"][0] - 0.015 * c2 * head, P["head"][1], P["head"][2] + yaw * 0.25 * head)
        R = R3(P["body"])
        piv = HIP_REST + AX_UP * WAIST
        for sd, ph in (("L", 0.0), ("R", 0.5)):
            q = (u - ph) % 1.0 # 0 = el pie toca el suelo
            th = piv + R @ (THIGH0[sd] - piv) + A(P["off"])
            land = land_ahead # m por delante del origen del personaje
            if q < st: # apoyo: quieto en el mundo
                k = q / st
                f, z = land - S * k, 0.0
                a = 0.0 if k < 0.55 else push * ((k - 0.55) / 0.45) ** 1.5 # despega por la punta
                if k > 0.55:
                    z = 0.06 * ((k - 0.55) / 0.45) # el talón se levanta
            else: # vuelo: talón atrás y arriba, rodilla alta, pierna estirada adelante
                w = (q - st) / (1.0 - st)
                f, z = _cr_path([(0.0, (land - S, 0.0)), (0.14, (land - S - 0.02, kick * 0.55)), (0.32, (-0.3, kick)),
                                 (0.55, (0.05, knee)), (0.8, (land + 0.14 + reach, knee * 0.5)), (1.0, (land, 0.0))], w)
                # tobillo: estirado tras despegar, se relaja con la rodilla arriba y la punta sube antes de apoyar
                a = push - (push + 0.2) * min(1.0, w / 0.75) if w < 0.75 else -0.2 + 0.2 * (w - 0.75) / 0.25
            ank = Vector((THIGH0[sd].x * 0.92, -f, ANKLE_Z + z)) # bajo la cadera, algo hacia dentro
            P["_ank" + sd] = (ank.copy(), q < st * 0.55) # para medir el resbalón (make)
            v = R.inverted() @ (ank - th)
            tgt = Vector((v.x, v.z, -v.y)) / LEG_L[sd]
            RUN_DIAG["reach"] = max(RUN_DIAG["reach"], tgt.length)
            if q < st:
                RUN_DIAG.setdefault("st", []).append((round(q / PH_ST, 2), round(tgt.length, 3), round(th.z, 3), round(ank.z, 3), round(-th.y, 3), round(f, 3)))
            P["f" + sd] = tuple(tgt)
            P["k" + sd] = (0.15 if sd == "L" else -0.15, -0.1, 1.0)
            P["a" + sd] = a
            P["ay" + sd] = 0.0
        if sway:
            sway(P, u)
    return ex


# ---- carreras de guerrero (2026-12-10): mezcla de Skyrim y SAO. Sustituyen a la carrera ninja (brazos atrás), que se
# quitó. Cada estilo tiene dos ciclos con los mismos instantes de apoyo (RUN_PAIR_T / RUN_PAIR_V), carrera y esprint,
# que el juego mezcla en la misma fase según la velocidad (hero_clips.gd RUN_PAIRS). Torso algo echado (más al
# esprintar), cabeza al frente, brazos doblados que se alternan con las piernas, hombros y cadera que acompañan.
RUN_PAIR_T = (19 / 30.0, 15 / 30.0) # s por ciclo: carrera, esprint (fotogramas enteros a 30 fps)
RUN_PAIR_V = (5.5, 12.5) # m/s que cubren a velocidad 1


def _pose(lean_sp, neck, head, **over):
    """pose base de carrera: inclinación del pecho (spine1..3) y cuello y cabeza que la deshacen (mirada al frente)"""
    P = {"body": (0.0, 0.0, 0.0), "off": (0.0, 0.0, 0.0), "spine1": (lean_sp * 0.4, 0, 0), "spine2": (lean_sp * 0.35, 0, 0),
         "spine3": (lean_sp * 0.25, 0, 0), "neck": (neck, 0, 0), "head": (head, 0, 0),
         "cL": (0.0, 0.0, 0.0), "cR": (0.0, 0.0, 0.0),
         "hL": (0.21, -0.54, 0.03), "eL": (0.4, -0.3, -1.0), "pL": (-0.6, 0.0, 0.5), "gL": 0.55,
         "hR": (-0.21, -0.54, 0.03), "eR": (-0.4, -0.3, -1.0), "pR": (0.6, 0.0, 0.5), "gR": 0.55}
    P.update(over)
    return P


# sin armas: carrera relajada (unos 15° de tronco) y esprint potente (unos 30°)
RUN_FREE = _pose(0.16, -0.12, -0.14)
RUN_FREE_FAST = _pose(0.22, -0.22, -0.26, off=(0.0, -0.015, 0.0), gL=0.75, gR=0.75)
# katana desenvainada (SAO): la derecha baja junto a la cadera, el codo algo abierto y la hoja hacia atrás y abajo,
# lejos de las piernas; la izquierda libre se balancea
KATANA_ARM = {"hR": (-0.3, -0.6, -0.06), "eR": (-0.85, -0.15, -0.5), "wR": (-0.3, -0.58, -0.76), "xR": (0.0, -1.0, 0.2), "gR": 1.0}
RUN_KATANA = _pose(0.2, -0.16, -0.18, spine2=(0.07, 0, -0.03), **KATANA_ARM)
RUN_KATANA_FAST = _pose(0.26, -0.24, -0.28, off=(0.0, -0.015, 0.0), spine2=(0.09, 0, -0.04), gL=0.75,
                        **dict(KATANA_ARM, hR=(-0.33, -0.56, -0.16), wR=(-0.32, -0.45, -0.84)))
# espada (aventurero medieval): la derecha delante de la cadera con el codo doblado y la hoja baja hacia delante, por
# fuera de la pierna, como quien carga con ella; el brazo del arma apenas se mece (pesa) y el cuerpo baja más al apoyar
SWORD_ARM = {"hR": (-0.27, -0.56, 0.16), "eR": (-0.7, -0.3, -0.65), "wR": (-0.14, -0.3, 0.94), "xR": (-0.2, 0.95, 0.28), "gR": 1.0}
RUN_SWORD = _pose(0.15, -0.11, -0.13, spine2=(0.06, 0, -0.04), **SWORD_ARM)
RUN_SWORD_FAST = _pose(0.22, -0.2, -0.24, off=(0.0, -0.02, 0.0), spine2=(0.08, 0, -0.05), gL=0.75,
                       **dict(SWORD_ARM, hR=(-0.28, -0.52, 0.2), wR=(-0.14, -0.22, 0.96)))


def warrior_arms(amp, lift, lag=0.05, armed=0.0):
    """brazos doblados que van y vienen contra las piernas (cada brazo delante con la pierna contraria delante), con
    un poco de retraso respecto a la cadera (lag, fracción del ciclo): delante la mano sube hacia el pecho y se acerca
    al centro, atrás baja junto a la cadera; muñeca y dedos sueltos y la clavícula acompaña. armed: cuánto se mece el
    brazo del arma (derecho) respecto al libre (0 = nada, 1 = igual)"""
    def f(P, u):
        # el izquierdo atrás del todo cuando apoya el pie izquierdo (u = 0, la pierna izquierda delante) y delante del
        # todo cuando apoya el derecho (u = 0,5): brazo y pierna contrarios llegan juntos a su extremo
        s = -math.cos(2 * math.pi * (u - lag))
        c = math.sin(2 * math.pi * (u - lag))
        for sd, sg in (("L", 1.0), ("R", -1.0)):
            k = s * sg # + = esta mano hacia delante
            arm_w = armed if (sd == "R" and "wR" in P) else 1.0
            h = P["h" + sd]
            up = lift * (k if k > 0 else 0.35 * k) # delante sube más de lo que baja detrás
            P["h" + sd] = (h[0] - sg * 0.025 * max(0.0, k) * arm_w, h[1] + up * arm_w, h[2] + amp * k * arm_w)
            if "w" + sd not in P:
                pv = P["p" + sd]
                P["p" + sd] = (pv[0], pv[1], pv[2] + 0.25 * k) # la muñeca rota un poco con el vaivén
                P["g" + sd] = P["g" + sd] + 0.08 * (0.5 + 0.5 * c * sg)
            cv = P["c" + sd]
            P["c" + sd] = (cv[0] - 0.06 * k * max(arm_w, 0.4), cv[1], cv[2] + sg * 0.02 * k)
    return f


def body_keys(keys, part, vals):
    """sustituye una componente de body (0 cabeceo, 1 alabeo, 2 guiñada) en las poses [(t, pose)] por los valores
    (t → valor) dados, para giros completos del cuerpo"""
    out = []
    for t, P in keys:
        P = dict(P)
        b = list(full(P)["body"])
        if t in vals:
            b[part] = vals[t]
        P["body"] = tuple(b)
        out.append((t, P))
    return out


def build():
    for a in list(bpy.data.actions):
        if a.name != "A_TPose":
            bpy.data.actions.remove(a)
    make("Fly_Hover_Loop", 2.4, True, [(0.0, HOVER_A), (1.2, HOVER_B)])
    make("Fly_Cruise_Loop", 1.6, True, [(0.0, CRUISE_A), (0.8, CRUISE_B)])
    make("Fly_Fast_Loop", 0.6, True, [(0.0, FAST_A), (0.3, FAST_B)])
    make("Fly_Takeoff", 0.6, False, [(0.0, HOVER_A), (0.14, CROUCH), (0.34, LAUNCH), (0.6, HOVER_B)])
    make("Fly_Brake", 1.0, False, [(0.0, CRUISE_A), (0.45, BRAKE), (1.0, BRAKE)])
    make("Fly_Land", 0.5, False, [(0.0, HOVER_A), (0.5, LAND)])
    # 1) giro lateral de 360° (tonel): abierto como una estrella, rueda alrededor del rumbo y vuelve al vuelo
    make("FT_Barrel", 1.0, False, [(0.0, CRUISE_A), (0.18, mix(CRUISE_A, SPREAD)), (0.8, mix(CRUISE_A, SPREAD)),
                                   (1.0, CRUISE_A)], body_add(d_r=spin(2 * math.pi, 0.12, 0.88)))
    # 2) giro sobre su propio eje mientras avanza (taladro): estirado y con los brazos al pecho, dos vueltas
    make("FT_Drill", 1.1, False, [(0.0, FAST_A), (0.16, mix(FAST_A, DRILL)), (0.88, mix(FAST_A, DRILL)), (1.1, FAST_A)],
         body_add(d_r=spin(4 * math.pi, 0.1, 0.86)))
    # 3) voltereta hacia delante al acelerar: se hace bola, da la vuelta entera y sale estirado en turbo
    make("FT_Flip", 0.9, False, [(0.0, CRUISE_A), (0.2, mix(CRUISE_A, TUCK, body=(0.6, 0, 0))),
                                 (0.66, mix(CRUISE_A, TUCK, body=(0.6, 0, 0))), (0.9, FAST_A)],
         body_add(d_p=spin(2 * math.pi, 0.14, 0.78)))
    # 4) giro acrobático al cambiar de rumbo: media pirueta con alabeo, piernas abiertas y brazos que barren
    make("FT_Turn", 0.9, False, [(0.0, CRUISE_A), (0.25, mix(CRUISE_A, SPREAD, body=(0.4, 0, 0))),
                                 (0.7, mix(CRUISE_A, SPREAD, body=(0.5, 0, 0))), (0.9, CRUISE_A)],
         lambda P, u, t: P.__setitem__("body", (P["body"][0], P["body"][1] + 0.9 * math.sin(math.pi * min(1, u / 0.85)),
                                               P["body"][2] + spin(2 * math.pi, 0.1, 0.85)(u))))
    # 5) impulso anime: se recoge un instante (rodillas y brazo cruzado) y se estira de golpe hacia delante
    IMP_A = mix(CRUISE_A, TUCK, body=(0.4, 0, 0), hL=(-0.25, -0.05, 0.42), eL=(0.5, -0.6, -0.3), pL=(0.0, 0.0, -1.0), gL=1.0)
    IMP_B = mix(FAST_A, {}, body=(1.45, 0, 0), spine2=(-0.2, 0, 0), spine3=(-0.15, 0, 0), head=(-0.6, 0, 0),
                hL=(0.08, 0.7, 0.68), hR=(-0.36, -0.9, -0.18), fL=(0.03, -0.99, -0.1), fR=(-0.03, -0.99, -0.1))
    make("FT_Impulse", 0.8, False, [(0.0, CRUISE_A), (0.22, IMP_A), (0.4, IMP_B), (0.62, IMP_B), (0.8, FAST_A)])
    # quieto sin arma (5 s: dos respiraciones y un cambio de peso)
    make("Idle_Relaxed_Loop", 5.0, True, [(0.0, IDLE_A), (1.25, IDLE_B), (2.5, IDLE_C), (3.75, IDLE_B)])
    # guardia con katana (3 s: respira y se balancea)
    make("Armed_Stance_Loop", 3.0, True, [(0.0, ARMED_A), (0.75, ARMED_B), (1.5, ARMED_C), (2.25, ARMED_B)])
    # ---- combate en vuelo. Marcas [fin del amago, fin del golpe, fin de la recuperación] en hero_clips.gd AIR_SWING
    # 1) corte horizontal (0,30 / 0,52 / 1,1)
    make("Air_Slash_H", 1.1, False, [(0.0, AIR)] + slash_h(0.0, 0.30, 0.52, 1.1) + [(0.8, m(AIR, body=(0.32, 0.04, 0.1))), (1.1, AIR)])
    # 2) diagonal ascendente (0,28 / 0,50 / 1,05)
    make("Air_Slash_Up", 1.05, False, [(0.0, AIR)] + slash_up(0.28, 0.5) + [(0.78, m(AIR, body=(0.15, 0.03, 0.1))), (1.05, AIR)])
    # 3) diagonal descendente (0,32 / 0,52 / 1,1)
    make("Air_Slash_Down", 1.1, False, [(0.0, AIR)] + slash_down(0.32, 0.52) + [(0.82, m(AIR, body=(0.5, 0.0, 0.08))), (1.1, AIR)])
    # 4) giro de 360° con la hoja extendida (0,35 / 0,75 / 1,3): golpea al pasar por delante (guiñada π/2)
    SP = sw(m(AIR, LEGS_WIDE, body=(0.2, 0.25, 0.0), hL=(0.2, -0.1, 0.45), eL=(0.6, -0.5, -0.4)), (-0.95, 0.0, 0.15), (-1.0, 0.05, 0.15), UP)
    sk = [(0.0, AIR), (0.2, m(SP, LEGS_TUCK)), (0.35, SP), (0.46, SP), (0.57, SP), (0.66, SP), (0.75, SP),
          (1.0, m(AIR, body=(0.3, 0.0, 0.0))), (1.3, AIR)]
    make("Air_Spin360", 1.3, False, body_keys(sk, 2, {0.2: -0.6, 0.35: -0.9, 0.46: 0.25, 0.57: math.pi / 2, 0.66: 3.6,
                                                      0.75: 2 * math.pi, 1.0: 2 * math.pi, 1.3: 2 * math.pi}))
    # 5) estocada con impulso hacia delante (0,30 / 0,48 / 1,0)
    COIL = sw(m(AIR, LEGS_TUCK, body=(0.15, 0.0, -0.1), off=(0.0, 0.0, -0.15), hL=(0.15, 0.0, 0.8), pL=(0.0, 0.0, 1.0)),
              (-0.3, -0.3, -0.15), (0.0, 0.05, 1.0), LEFT)
    THR = sw(m(AIR, LEGS_LONG, body=(1.15, 0.0, 0.05), off=(0.0, 0.0, 0.5), spine3=(-0.1, 0, 0), neck=(-0.4, 0, 0), head=(-0.4, 0, 0),
               hL=(0.35, -0.85, -0.2), pL=(0.0, 0.0, -1.0)), (0.0, 0.72, 0.62), (0.0, 0.91, 0.41), LEFT, xR=(-1.0, 0.0, 0.0))
    make("Air_Lunge", 1.0, False, [(0.0, AIR), (0.3, COIL), (0.4, THR), (0.48, THR), (0.72, m(AIR, body=(0.5, 0, 0), off=(0, 0, 0.2))), (1.0, AIR)])
    # 6) golpe fuerte con voltereta hacia delante (0,40 / 0,80 / 1,4): la hoja sobre la cabeza da la vuelta con el cuerpo
    OV = sw(m(AIR, TUCK, hL=(0.7, 0.1, 0.3), gL=0.2), (-0.05, 0.95, 0.2), (0.0, 0.95, 0.3), LEFT)
    WU = sw(m(AIR, body=(-0.45, 0, 0), hL=(0.8, 0.2, 0.1), fL=(0.08, -0.85, 0.35), fR=(-0.08, -0.9, 0.2)), (-0.1, 0.9, -0.25), (0.0, 0.35, -0.94), LEFT)
    HIT = sw(m(AIR, LEGS_SPLIT, hL=(0.7, -0.4, -0.3), spine2=(0.15, 0, 0), spine3=(0.1, 0, 0)), (0.0, 0.15, 0.85), (0.0, -0.2, 1.0), LEFT)
    FOL = sw(m(AIR, LEGS_SPLIT, hL=(0.75, -0.5, -0.4), spine2=(0.2, 0, 0), spine3=(0.12, 0, 0)), (0.12, -0.5, 0.55), (0.1, -0.85, 0.5), LEFT)
    fk = [(0.0, AIR), (0.4, WU), (0.48, OV), (0.555, OV), (0.62, HIT), (0.8, FOL), (1.1, m(AIR, LEGS_LONG)), (1.4, AIR)]
    make("Air_Heavy_Flip", 1.4, False, body_keys(fk, 0, {0.0: 0.3, 0.4: -0.45, 0.48: 1.5, 0.555: 3.9, 0.62: 2 * math.pi + 0.45,
                                                         0.8: 2 * math.pi + 0.6, 1.1: 2 * math.pi + 0.3, 1.4: 2 * math.pi + 0.3}))
    # 7) combo de tres golpes: horizontal (0 · 0,22 / 0,36 / 0,5), revés (0,5 · 0,62 / 0,76 / 0,9) y ascendente con giro
    #    (0,9 · 1,05 / 1,25 / 1,75)
    c3 = [(0.0, AIR)] + slash_h(0.0, 0.22, 0.36, 0.5) + [(0.5, slash_h(0, 0.22, 0.36, 0.5)[-1][1])] + slash_back(0.62, 0.76) + \
         [(0.9, slash_back(0.62, 0.76)[-1][1])] + slash_up(1.05, 1.25) + [(1.5, m(AIR, body=(0.1, 0.0, 0.0))), (1.75, AIR)]
    c3 = sorted(dict((round(t, 4), P) for t, P in c3).items())
    b3 = {}
    for t, P in c3: # la guiñada del cuerpo de cada pose, más una vuelta entera después del tercer golpe
        y = full(P)["body"][2]
        b3[t] = y + (2 * math.pi if t >= 1.5 else 0.0) + (math.pi if 1.25 < t < 1.5 else 0.0)
    make("Air_Combo3", 1.75, False, body_keys(c3, 2, b3))
    # ---- carreras de guerrero: [carrera, esprint] por estilo, mismos instantes de apoyo (RUN_PAIR_T)
    LEGS = ({"st": 0.22, "lean": 0.1, "bob": 0.04, "kick": 0.32, "knee": 0.32, "land_ahead": 0.16, "twist": 0.13,
             "roll": 0.03, "push": 0.72, "reach": 0.0},
            {"st": 0.15, "lean": 0.3, "bob": 0.06, "kick": 0.6, "knee": 0.55, "land_ahead": 0.2, "twist": 0.17,
             "roll": 0.035, "push": 1.0, "reach": 0.05})
    for base, poses, arms in (("Run_Warrior", (RUN_FREE, RUN_FREE_FAST), ((0.27, 0.13, 0.05, 1.0), (0.38, 0.2, 0.06, 1.0))),
                              ("Run_Katana", (RUN_KATANA, RUN_KATANA_FAST), ((0.27, 0.13, 0.05, 0.25), (0.36, 0.18, 0.06, 0.3))),
                              ("Run_Sword", (RUN_SWORD, RUN_SWORD_FAST), ((0.24, 0.11, 0.07, 0.15), (0.32, 0.15, 0.08, 0.2)))):
        for i, sfx in ((0, "_Loop"), (1, "_Fast_Loop")):
            T, V = RUN_PAIR_T[i], RUN_PAIR_V[i]
            lg = dict(LEGS[i])
            st = lg.pop("st")
            if base == "Run_Sword": # con peso: más tiempo apoyado y baja más
                st += 0.03
                lg["bob"] += 0.012
                lg["twist"] *= 0.8
            am = arms[i]
            RUN_DIAG["reach"] = 0.0; RUN_DIAG["err"] = 0.0; RUN_DIAG["st"] = []
            make(base + sfx, T, True, [(0.0, poses[i])],
                 run_extra(T=T, V=V, st=st, head=1.0, sway=warrior_arms(am[0], am[1], am[2], am[3]), **lg))
            print("RUN", base + sfx, "zancada", round(V * T / 2, 2), "m, pasos/s", round(2 / T, 2), "alcance max",
                  round(RUN_DIAG["reach"], 3), "error tobillo apoyado (m)", round(RUN_DIAG["err"], 4))


def proxy_blade():
    """katana de prueba (solo para los renders): una lámina pegada a la mano derecha a lo largo del eje de la hoja"""
    for pb in PB:
        pb.rotation_quaternion = Quaternion(); pb.location = Vector()
    upd()
    f0, b0 = GRIP["R"]
    me = bpy.data.meshes.new("blade")
    L = 0.95; Wd = 0.035; T = 0.012
    vs = [(x, y, z) for x in (-T, T) for y in (-Wd, Wd) for z in (-0.18, L)]
    bm_faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    me.from_pydata(vs, [], bm_faces)
    ob = bpy.data.objects.new("ProxyBlade", me)
    sc.collection.objects.link(ob)
    bn = arm.data.bones["DEF-hand.R"]
    grip = bn.head_local + f0 * 0.085 # en el centro del puño
    side = b0.cross(f0).normalized()
    Mw = Matrix((side, f0, b0)).transposed().to_4x4() # z local = hoja, y = filo (hacia los nudillos)
    Mw.translation = grip
    pbm = PB["DEF-hand.R"].matrix.copy()
    pbm.translation = PB["DEF-hand.R"].tail
    ob.parent = arm; ob.parent_type = 'BONE'; ob.parent_bone = "DEF-hand.R"
    ob.matrix_parent_inverse = (arm.matrix_world @ pbm).inverted()
    ob.matrix_basis = arm.matrix_world @ Mw
    return ob


def render(names):
    """vista lateral, de tres cuartos y de frente de cada acción, en fotogramas repartidos (comprobación a ojo)"""
    os.makedirs(PNG, exist_ok=True)
    blade = proxy_blade()
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.render.resolution_x = 360; sc.render.resolution_y = 360
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.color_type = 'SINGLE'
    sc.display.shading.single_color = (0.75, 0.72, 0.68)
    w = bpy.data.worlds.new("w"); sc.world = w
    cam_d = bpy.data.cameras.new("cam"); cam_d.type = 'ORTHO'; cam_d.ortho_scale = 2.6
    cam = bpy.data.objects.new("cam", cam_d); sc.collection.objects.link(cam); sc.camera = cam
    for nm in names:
        act = bpy.data.actions[nm]
        arm.animation_data.action = act
        if hasattr(arm.animation_data, "action_slot") and act.slots:
            arm.animation_data.action_slot = act.slots[0]
        blade.hide_render = not (nm.startswith("Air_") or nm.startswith("Armed") or nm.startswith("Run_Sword") or nm.startswith("Run_Katana"))
        f0, f1 = [int(x) for x in act.frame_range]
        frs = RFRAMES.get(nm) or [f0 + (f1 - f0) * k // 4 for k in range(5)]
        for i, fr in enumerate(frs):
            sc.frame_set(fr)
            for vn, loc, rot in (("lado", (4.0, 0.0, 1.0), (math.pi / 2, 0, math.pi / 2)),
                                 ("3q", (2.8, -2.8, 1.4), (math.radians(82), 0, math.radians(45))),
                                 ("frente", (0.0, -4.0, 1.0), (math.pi / 2, 0, 0)),
                                 ("atras", (-2.8, 2.8, 1.4), (math.radians(82), 0, math.radians(225)))):
                cam.location = loc; cam.rotation_euler = rot
                sc.render.filepath = os.path.join(PNG, "%s_%d_%s.png" % (nm, i, vn))
                bpy.ops.render.render(write_still=True)
    arm.animation_data.action = None


# fotogramas que se renderizan de cada ataque: inicio, fin del amago, golpe (0,55 del tramo), fin del golpe, mitad de la
# recuperación y final
def _marks(w, r, e):
    c = w + 0.55 * (r - w)
    return [0, int(w * FPS), int(c * FPS), int(r * FPS), int((r + e) / 2 * FPS), int(e * FPS)]
RFRAMES = {**{nm + "_Loop": [0, 3, 6, 9, 12, 15] for nm in ("Run_Warrior", "Run_Katana", "Run_Sword")},
           **{nm + "_Fast_Loop": [0, 2, 5, 7, 10, 12] for nm in ("Run_Warrior", "Run_Katana", "Run_Sword")},
           "Air_Slash_H": _marks(0.30, 0.52, 1.1), "Air_Slash_Up": _marks(0.28, 0.5, 1.05),
           "Air_Slash_Down": _marks(0.32, 0.52, 1.1), "Air_Spin360": [0, 6, 10, 14, 17, 20, 23, 30, 39],
           "Air_Lunge": _marks(0.3, 0.48, 1.0), "Air_Heavy_Flip": [0, 12, 14, 17, 19, 24, 33, 42],
           "Air_Combo3": [0, 7, 9, 15, 20, 22, 27, 32, 34, 38, 46, 52]}
NEW = set()
_before = set(a.name for a in bpy.data.actions)
build()
NEW = set(a.name for a in bpy.data.actions) - _before
if PNG:
    only = os.environ.get("RENDER_ONLY", "")
    render([a for a in sorted(NEW) if not only or any(a.startswith(o) for o in only.split(","))])
for o in list(bpy.data.objects):
    if o.type not in ('ARMATURE', 'MESH') or (o.type == 'MESH' and o.name != "Mannequin"):
        bpy.data.objects.remove(o, do_unlink=True)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animation_mode='ACTIONS', export_force_sampling=True,
                          export_frame_range=False, export_anim_single_armature=True)
print("GUARDADO", OUT)
