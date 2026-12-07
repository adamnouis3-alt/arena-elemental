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
}

HIP_REST = arm.data.bones["DEF-hips"].head_local.copy()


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
        palm = delta("DEF-spine.003") @ A(P["p" + s])
        # palma: +X local de la mano izquierda, -X de la derecha (reposo del paquete en pose T)
        set_rot("DEF-hand." + side, basis(fore, palm if side == "L" else -palm))
        g = max(0.0, min(1.0, P["g" + s]))
        for n in FING:
            if n.endswith("." + side):
                PB[n].rotation_quaternion = RELAX[n].slerp(FIST[n], g)
        upd()
        limb("DEF-thigh." + side, "DEF-shin." + side, None, P["f" + s], P["k" + s], "DEF-hips")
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


def render(names):
    """vista lateral y de tres cuartos de cada acción, en fotogramas repartidos (comprobación a ojo)"""
    os.makedirs(PNG, exist_ok=True)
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
        f0, f1 = [int(x) for x in act.frame_range]
        for i, fr in enumerate([f0 + (f1 - f0) * k // 4 for k in range(5)]):
            sc.frame_set(fr)
            for vn, loc, rot in (("lado", (4.0, 0.0, 1.0), (math.pi / 2, 0, math.pi / 2)),
                                 ("3q", (2.8, -2.8, 1.4), (math.radians(82), 0, math.radians(45)))):
                cam.location = loc; cam.rotation_euler = rot
                sc.render.filepath = os.path.join(PNG, "%s_%d_%s.png" % (nm, i, vn))
                bpy.ops.render.render(write_still=True)
    arm.animation_data.action = None


build()
if PNG:
    render([a.name for a in bpy.data.actions if a.name != "A_TPose"])
for o in list(bpy.data.objects):
    if o.type not in ('ARMATURE', 'MESH') or (o.type == 'MESH' and o.name != "Mannequin"):
        bpy.data.objects.remove(o, do_unlink=True)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animation_mode='ACTIONS', export_force_sampling=True,
                          export_frame_range=False, export_anim_single_armature=True)
print("GUARDADO", OUT)
