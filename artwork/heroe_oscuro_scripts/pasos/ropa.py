# ROPA DESDE CERO: quita toda la ropa del modelo original y hace una nueva que no deja huecos.
# Cada prenda es un tubo de anillos: a cada altura se mira el contorno del cuerpo original (con su ropa,
# para taparlo todo), se toma su envolvente y se separa un poco hacia fuera. Las prendas se solapan
# entre sí (el jersey entra en el pantalón, el pantalón en la bota...), así nunca queda un hueco.
# Copian los pesos del cuerpo: se doblan con el esqueleto como la piel.
import bpy, bmesh, math, random, sys
sys.path.insert(0, bpy.path.abspath("//heroe_oscuro_scripts")) # junto al .blend
import util
from mathutils import Vector, Quaternion
from mathutils.kdtree import KDTree

ARM = bpy.data.objects["Armature"]
BODY = bpy.data.objects["Body"]
FRENTE = -math.pi / 2 # el personaje mira hacia -Y
for pb in ARM.pose.bones: # pose en T
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = Quaternion()
    pb.location = (0, 0, 0)
    pb.scale = (1, 1, 1)
bpy.context.view_layer.update()

# 1) copia del cuerpo con su ropa original (escondida): sirve de molde y para volver a ejecutar esto
SRC = bpy.data.objects.get("Body_ropa_original")
if SRC is None:
    SRC = BODY.copy()
    SRC.data = BODY.data.copy()
    SRC.name = SRC.data.name = "Body_ropa_original"
    util.link(SRC, "Respaldo")
    bpy.context.view_layer.layer_collection.children["Respaldo"].exclude = True

# 2) fuera la ropa original del cuerpo y las piezas de antes
me = BODY.data
bm = bmesh.new()
bm.from_mesh(me)
ropa = [f for f in bm.faces if any(k in me.materials[f.material_index].name for k in ("Tops", "Bottoms", "Shoes"))]
bmesh.ops.delete(bm, geom=ropa, context="FACES")
bm.to_mesh(me)
bm.free()
for o in [o for o in bpy.data.objects if o.name.startswith(("Ropa_", "Acc_", "Emblema"))]:
    bpy.data.objects.remove(o, do_unlink=True)

NEGRO = util.mat("Ropa_negro", (0.022, 0.019, 0.028))
FORRO = util.mat("Ropa_forro", (0.15, 0.025, 0.33))
JERSEY = util.mat("Ropa_jersey", (0.034, 0.031, 0.04))
PANTALON = util.mat("Ropa_pantalon", (0.028, 0.025, 0.034))
BOTA = util.mat("Ropa_bota", (0.04, 0.034, 0.04))
CUERO = util.mat("Acc_cuero", (0.03, 0.026, 0.032))

# puntos del molde (sin el pelo)
src = SRC.data
MW = BODY.matrix_world
pelo = set()
for p in src.polygons:
    if "Hair" in src.materials[p.material_index].name:
        pelo.update(p.vertices)
VS = [MW @ v.co for v in src.vertices]
USE = [i for i in range(len(VS)) if i not in pelo]
GN = [g.name for g in SRC.vertex_groups]
KD = KDTree(len(USE))
for i in USE:
    KD.insert(VS[i], i)
KD.balance()


def seccion(eje, h, filtro, banda=0.012):
    # puntos del molde cerca de una altura (eje z) o de una distancia al centro (eje x, brazos)
    k = 2 if eje == "z" else 0
    for b in (banda, banda * 2, banda * 4):
        p = [VS[i] for i in USE if abs(VS[i][k] - h) < b and filtro(VS[i])]
        if len(p) >= 6:
            break
    return [(v.x, v.y) if eje == "z" else (v.y, v.z) for v in p]


def envolvente(P):
    # envolvente convexa en 2D (cadena monótona)
    P = sorted(set(P))
    if len(P) < 3:
        return P
    cr = lambda o, a, b: (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo, up = [], []
    for p in P:
        while len(lo) >= 2 and cr(lo[-2], lo[-1], p) <= 0:
            lo.pop()
        lo.append(p)
    for p in reversed(P):
        while len(up) >= 2 and cr(up[-2], up[-1], p) <= 0:
            up.pop()
        up.append(p)
    return lo[:-1] + up[:-1]


def radio(H, c, a):
    # distancia del centro al borde de la envolvente en la dirección a
    dx, dy = math.cos(a), math.sin(a)
    best = 0.0
    for k in range(len(H)):
        (px, py), (qx, qy) = H[k], H[(k + 1) % len(H)]
        ex, ey = qx - px, qy - py
        den = dx * ey - dy * ex
        if abs(den) < 1e-12:
            continue
        wx, wy = px - c[0], py - c[1]
        t = (wx * ey - wy * ex) / den
        u = (wx * dy - wy * dx) / den
        if t > 0 and -1e-9 <= u <= 1 + 1e-9:
            best = max(best, t)
    return best


def perfil(eje, hs, filtro, N, abertura=None, muestra=lambda h: h):
    # centros, radios y ángulos de cada anillo (suavizados para que la tela no salga a bultos)
    HS = [envolvente(seccion(eje, muestra(h), filtro(h))) for h in hs]
    C = [(sum(p[0] for p in H) / len(H), sum(p[1] for p in H) / len(H)) for H in HS]
    C = [C[0]] + [tuple((C[j - 1][q] + 2 * C[j][q] + C[j + 1][q]) / 4 for q in (0, 1)) for j in range(1, len(C) - 1)] + [C[-1]]
    A, R = [], []
    for j, h in enumerate(hs):
        if abertura: # abierto por delante
            m = abertura(h)
            angs = [FRENTE + m + (2 * math.pi - 2 * m) * i / N for i in range(N + 1)]
        else:
            angs = [2 * math.pi * i / N for i in range(N)]
        A.append(angs)
        R.append([radio(HS[j], C[j], a) or (R[-1][i] if R else 0.05) for i, a in enumerate(angs)])
    for _ in range(2):
        R = [R[0]] + [[(R[j - 1][i] + 2 * R[j][i] + R[j + 1][i]) / 4 for i in range(len(R[j]))] for j in range(1, len(R) - 1)] + [R[-1]]
    n = len(R[0])
    if abertura:
        R = [[r[0]] + [(r[i - 1] + 2 * r[i] + r[i + 1]) / 4 for i in range(1, n - 1)] + [r[-1]] for r in R]
    else:
        R = [[(r[i - 1] + 2 * r[i] + r[(i + 1) % n]) / 4 for i in range(n)] for r in R]
    return C, R, A


def punto(eje, h, c, r, a):
    if eje == "z":
        return Vector((c[0] + r * math.cos(a), c[1] + r * math.sin(a), h))
    return Vector((h, c[0] + r * math.cos(a), c[1] + r * math.sin(a)))


def rejilla(filas, cerrado):
    # malla de cuadros entre anillos seguidos
    bm = bmesh.new()
    V = [[bm.verts.new(p) for p in f] for f in filas]
    n = len(V[0])
    for j in range(len(V) - 1):
        for i in range(n if cerrado else n - 1):
            bm.faces.new((V[j][i], V[j][(i + 1) % n], V[j + 1][(i + 1) % n], V[j + 1][i]))
    return bm, V


def orientar(bm, eje):
    # normales hacia fuera (la cara de fuera lleva el color; el forro va por dentro)
    bm.normal_update()
    vs = [v.co for v in bm.verts]
    m = sum(vs, Vector()) / len(vs)
    s = 0.0
    for f in bm.faces:
        p = f.calc_center_median()
        eje_p = Vector((m.x, m.y, p.z)) if eje == "z" else Vector((p.x, m.y, m.z))
        s += f.normal.dot(p - eje_p)
    if s < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])


def pesos(o, rigido=None):
    # cada punto de la prenda copia los pesos de los puntos del cuerpo más cercanos
    grupos = {}
    for v in o.data.vertices:
        acc = {}
        if rigido and rigido(v.co):
            acc = {"J_Bip_C_Hips": 1.0}
        else:
            tot = 0.0
            for (co, i, d) in KD.find_n(v.co, 4):
                w = 1.0 / (d + 0.005)
                tot += w
                for g in src.vertices[i].groups:
                    acc[GN[g.group]] = acc.get(GN[g.group], 0.0) + g.weight * w
            acc = {k: w / tot for k, w in acc.items()}
        for k, w in acc.items():
            if w >= 0.01:
                grupos.setdefault((k, round(w, 3)), []).append(v.index)
    for (k, w), idx in grupos.items():
        vg = o.vertex_groups.get(k) or o.vertex_groups.new(name=k)
        vg.add(idx, w, "REPLACE")


def prenda(nombre, bm, mats, grosor=None, suave=1, rigido=None):
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    for f in me.polygons:
        f.use_smooth = True
    o = bpy.data.objects.new(nombre, me)
    util.link(o)
    pesos(o, rigido)
    o.parent = ARM
    o.matrix_parent_inverse = ARM.matrix_world.inverted()
    o.modifiers.new("Esqueleto", "ARMATURE").object = ARM
    if grosor:
        s = o.modifiers.new("Grosor", "SOLIDIFY")
        s.thickness = grosor
        s.offset = -1.0 # crece hacia dentro: fuera el color, dentro el forro
        s.material_offset = 1 if len(mats) > 1 else 0
        s.use_even_offset = True
    if suave:
        s = o.modifiers.new("Suave", "SUBSURF")
        s.levels = s.render_levels = suave
    return o


def tubo(nombre, eje, hs, filtro, sep, N, mats, muestra=lambda h: h, grosor=None, rigido=None):
    C, R, A = perfil(eje, hs, filtro, N, muestra=muestra)
    filas = [[punto(eje, h, C[j], R[j][i] + sep(h), A[j][i]) for i in range(N)] for j, h in enumerate(hs)]
    bm, V = rejilla(filas, True)
    orientar(bm, eje)
    return prenda(nombre, bm, mats, grosor, rigido=rigido)


def tramo(a, b, paso):
    n = max(1, round(abs(b - a) / paso))
    return [a + (b - a) * k / n for k in range(n + 1)]


def entre(h, a, b):
    # 0 en a, 1 en b, suave
    t = max(0.0, min(1.0, (h - a) / (b - a)))
    return t * t * (3 - 2 * t)


def f_torso(h):
    if h >= 1.465:
        return lambda v: abs(v.x) < 0.075 # cuello
    if h >= 1.36:
        return lambda v: abs(v.x) < 0.17 # hombros
    return lambda v: abs(v.x) < 0.2


# 3) jersey negro de cuello alto (del cuello a la cadera, entra en el pantalón)
tubo("Ropa_jersey", "z", tramo(1.56, 0.90, 0.02), f_torso, lambda h: 0.012 if h >= 1.47 else 0.007, 40, [JERSEY],
     muestra=lambda h: min(h, 1.50))

# 4) pantalón: cadera y dos perneras anchas que entran en las botas
tubo("Ropa_pantalon", "z", tramo(1.05, 0.84, 0.02), lambda h: (lambda v: abs(v.x) < 0.25), lambda h: 0.014, 44, [PANTALON])
for s, L in ((1, "L"), (-1, "R")):
    lado = lambda h, s=s: (lambda v: v.x * s > 0.003 and abs(v.x) < 0.25)
    tubo("Ropa_pierna_" + L, "z", tramo(0.88, 0.36, 0.02), lado,
         lambda h: 0.012 + 0.02 * entre(h, 0.82, 0.6) * (1 - entre(h, 0.52, 0.4)), 32, [PANTALON])
    # 5) botas: caña (más ancha arriba) y pie
    tubo("Ropa_bota_" + L, "z", tramo(0.48, 0.13, 0.02), lado, lambda h: 0.014 + 0.018 * entre(h, 0.4, 0.48), 32, [BOTA])
    bm = bmesh.new()
    for i in USE:
        if VS[i].z < 0.17 and VS[i].x * s > 0.003:
            bm.verts.new(VS[i])
    r = bmesh.ops.convex_hull(bm, input=bm.verts[:])
    bmesh.ops.delete(bm, geom=[g for g in r["geom_interior"] + r["geom_unused"] if isinstance(g, bmesh.types.BMVert)], context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * 0.009
    prenda("Ropa_bota_pie_" + L, bm, [BOTA])

    # 6) brazos: brazalete de cuero y guante sin dedos (hasta los nudillos)
    hb = ARM.data.bones
    nudillo = abs((ARM.matrix_world @ hb["J_Bip_%s_Middle1" % L].head_local).x)
    mano_z = (ARM.matrix_world @ hb["J_Bip_%s_Hand" % L].head_local).z
    brazo = lambda h, mz=mano_z: (lambda v: abs(v.z - mz) < 0.1 and abs(v.y) < 0.12)
    tubo("Ropa_brazal_" + L, "x", [s * x for x in tramo(0.48, 0.585, 0.02)], brazo, lambda h: 0.018, 24, [CUERO])
    tubo("Ropa_guante_" + L, "x", [s * x for x in tramo(0.57, nudillo - 0.006, 0.012)], brazo, lambda h: 0.006, 24, [CUERO])

# 7) abrigo largo de una pieza: abierto por delante, forro violeta y bajos rotos
def abertura(h):
    if h >= 1.3:
        return 0.32
    if h >= 0.95:
        return 0.32 + 0.10 * (1.3 - h) / 0.35
    return 0.42 + 0.2 * (0.95 - h) / 0.81


def sep_abrigo(h):
    if h >= 1.10:
        return 0.032
    return 0.032 + 0.023 * entre(h, 1.10, 0.92) # más holgado en la cintura: tapa los cinturones por los lados


M = 72
hs = tramo(1.50, 0.50, 0.025)
C, R, A = perfil("z", hs, lambda h: f_torso(h) if h >= 0.95 else (lambda v: abs(v.x) < 0.3), M, abertura=abertura,
                 muestra=lambda h: min(h, 1.50))
R = [[r + sep_abrigo(h) for r in R[j]] for j, h in enumerate(hs)]
for j in range(1, len(hs)): # de la cadera para abajo solo se abre (forma de campana)
    if hs[j] < 0.98:
        R[j] = [max(R[j][i], R[j - 1][i] + 0.10 * 0.025) for i in range(M + 1)]
filas = [[punto("z", h, C[j], R[j][i], A[j][i]) for i in range(M + 1)] for j, h in enumerate(hs)]
rnd = random.Random(11)
Z1 = 0.16
fondo = [Z1 - rnd.choice((rnd.uniform(0, 0.08), rnd.uniform(0.08, 0.2), rnd.uniform(0.2, 0.34))) for i in range(M + 1)]
c, a, r50 = C[-1], A[-1], R[-1]
for k in range(1, 9): # los bajos: cada columna baja hasta su propio largo
    fila = []
    for i in range(M + 1):
        z = 0.50 + (fondo[i] - 0.50) * k / 8
        fila.append(punto("z", z, c, r50[i] + 0.10 * (0.50 - z), a[i]))
    filas.append(fila)
bm, V = rejilla(filas, False)
for i in range(M): # picos rotos entre columna y columna
    zt = min(fondo[i], fondo[i + 1]) - rnd.uniform(0.04, 0.14)
    am = (a[i] + a[i + 1]) / 2
    rm = (r50[i] + r50[i + 1]) / 2 + 0.10 * (0.50 - zt)
    bm.faces.new((V[-1][i], V[-1][i + 1], bm.verts.new(punto("z", zt, c, rm, am))))
orientar(bm, "z")
prenda("Ropa_abrigo", bm, [NEGRO, FORRO], grosor=0.008, rigido=lambda p: p.z < 0.9)

# mangas del abrigo (más anchas en el puño)
for s, L in ((1, "L"), (-1, "R")):
    tubo("Ropa_manga_" + L, "x", [s * x for x in tramo(0.16, 0.50, 0.02)],
         lambda h: (lambda v: 1.33 < v.z < 1.53 and abs(v.y) < 0.13),
         lambda h: 0.024 + 0.018 * entre(abs(h), 0.42, 0.5), 28, [NEGRO, FORRO], grosor=0.006)

# 8) cuello alto del abrigo, abierto por delante, con el forro violeta por dentro
H = envolvente(seccion("z", 1.49, f_torso(1.49)))
cx, cy = sum(p[0] for p in H) / len(H), sum(p[1] for p in H) / len(H)
rn = max(math.hypot(p[0] - cx, p[1] - cy) for p in H) + 0.035
filas = []
for k in range(5):
    t = k / 4
    fila = []
    for i in range(29):
        an = FRENTE + 0.75 + (2 * math.pi - 1.5) * i / 28
        delante = max(0.0, -math.sin(an)) # 1 en las puntas de delante
        r = rn + t * t * (0.085 + 0.02 * delante)
        fila.append(Vector((cx + r * math.cos(an), cy + r * math.sin(an), 1.44 + t * (0.19 + 0.06 * delante))))
    filas.append(fila)
bm, V = rejilla(filas, False)
orientar(bm, "z")
prenda("Ropa_cuello", bm, [NEGRO, FORRO], grosor=0.012)

bpy.ops.object.select_all(action="DESELECT")
util.view("FRONT", center=(0, 0, 0.9), dist=2.3)
util.view3d()[1].spaces.active.overlay.show_relationship_lines = False
print("ROPA NUEVA", len([o for o in bpy.data.objects if o.name.startswith("Ropa_")]), "prendas")
