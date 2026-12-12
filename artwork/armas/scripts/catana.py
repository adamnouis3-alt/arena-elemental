# CATANA detallada: hoja con lomo en tejado, cresta (shinogi), temple (hamon) y punta (kissaki); habaki, seppa,
# tsuba calada, fuchi, empuñadura de piel de raya con cordón cruzado de verdad (tsukamaki), menuki, mekugi,
# kashira y vaina (saya) lacada con su cordón.
# Mismos ejes que las armas del juego (godot/tools/blender/armas.py): la hoja apunta a +Z, el filo a +X, las caras
# planas miran a ±Y y el origen es el punto de agarre, justo debajo de la guarda. Medidas reales en metros.
# Uso: blender -b --factory-startup --python catana.py -- <salida.blend> [carpeta_capturas]
import bpy, bmesh, math, os, sys, tempfile
import numpy as np
from mathutils import Vector, Quaternion

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = a[0] if a else os.path.join(tempfile.gettempdir(), "catana.blend")
CAPS = a[1] if len(a) > 1 else None
TEX = os.path.join(os.path.dirname(OUT), "texturas"); os.makedirs(TEX, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

# ------------------------------------------------------------------ medidas
NAGASA = 0.71        # largo de la hoja
MOTOHABA, SAKIHABA = 0.031, 0.0215   # ancho en la base y en la punta
KASANE = 0.0072      # grosor del lomo en la base
SORI = 0.018         # curvatura
KISSAKI = 0.045      # largo de la punta
Z_HOJA = 0.042       # la hoja empieza dentro del habaki
Z_FUCHI, Z_TSUBA = (0.010, 0.0345), (0.036, 0.041)
Z_TSUKA = (-0.236, 0.012)
TRX, TRY = 0.0162, 0.0128   # semiejes de la empuñadura (X = filo, Y = caras)


# ------------------------------------------------------------------ utilidades
def coleccion(n):
    c = bpy.data.collections.new(n); sc.collection.children.link(c); return c
CAT, SAYA = coleccion("Catana"), coleccion("Saya")

def malla(n, verts, caras, uvs=None, col=CAT, liso=True):
    me = bpy.data.meshes.new(n); me.from_pydata(verts, [], caras); me.update()
    if uvs is not None:
        uv = me.uv_layers.new(name="UV")
        for p in me.polygons:
            for li in p.loop_indices: uv.data[li].uv = uvs[me.loops[li].vertex_index]
    for p in me.polygons: p.use_smooth = liso
    o = bpy.data.objects.new(n, me); col.objects.link(o); return o

def lin(c): return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)

def imagen(n, arr, datos=False):
    h, w = arr.shape[:2]
    if arr.ndim == 2: arr = np.repeat(arr[..., None], 3, axis=2)
    if arr.shape[2] == 3: arr = np.concatenate([arr, np.ones((h, w, 1))], axis=2)
    im = bpy.data.images.new(n, w, h, alpha=True)
    im.pixels.foreach_set(np.clip(arr, 0, 1).astype(np.float32).ravel())
    im.filepath_raw = os.path.join(TEX, n + ".png"); im.file_format = "PNG"; im.save()
    if datos: im.colorspace_settings.name = "Non-Color"
    return im

def material(n, color=(0.5, 0.5, 0.5), metal=0.0, rugo=0.5, img=None, img_rugo=None, capa=0.0):
    m = bpy.data.materials.new(n); m.use_nodes = True; nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*lin(color), 1)
    b.inputs["Metallic"].default_value = metal; b.inputs["Roughness"].default_value = rugo
    if capa: b.inputs["Coat Weight"].default_value = capa; b.inputs["Coat Roughness"].default_value = 0.03
    if img is not None:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = img; nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    if img_rugo is not None:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = img_rugo; nt.links.new(t.outputs["Color"], b.inputs["Roughness"])
    return m

def poner(o, m): o.data.materials.append(m); return o

def subdiv(o, n=1):
    md = o.modifiers.new("Subdividir", "SUBSURF"); md.levels = md.render_levels = n; return o

def loft(n, secciones, seg=32, tapa0=True, tapa1=True, perfil=None, col=CAT, uv_v=None):
    """Malla por secciones elípticas: secciones = [(z, rx, ry, cx, cy)]."""
    V, F, U = [], [], []
    for si, s in enumerate(secciones):
        z, rx, ry = s[:3]; cx = s[3] if len(s) > 3 else 0; cy = s[4] if len(s) > 4 else 0
        for k in range(seg):
            t = k / seg * math.tau; f = perfil(t) if perfil else 1
            V.append((cx + math.cos(t) * rx * f, cy + math.sin(t) * ry * f, z))
            U.append((k / seg, uv_v[si] if uv_v else si / max(1, len(secciones) - 1)))
    N = len(secciones)
    for si in range(N - 1):
        for k in range(seg):
            i0, i1 = si * seg + k, si * seg + (k + 1) % seg
            F.append((i0, i1, i1 + seg, i0 + seg))
    for tapa, s, base, inv in ((tapa0, secciones[0], 0, True), (tapa1, secciones[-1], (N - 1) * seg, False)):
        if not tapa: continue
        c = len(V); V.append((s[3] if len(s) > 3 else 0, s[4] if len(s) > 4 else 0, s[0])); U.append((0.5, 0.5))
        for k in range(seg):
            q = (c, base + (k + 1) % seg, base + k) if inv else (c, base + k, base + (k + 1) % seg)
            F.append(q)
    return malla(n, V, F, U, col)

def tubo(n, pts, r, col=CAT, cerrado=False, res=8):
    """Cordón redondo por una curva que pasa por los puntos."""
    cu = bpy.data.curves.new(n, "CURVE"); cu.dimensions = "3D"; cu.bevel_depth = r; cu.bevel_resolution = 3
    cu.resolution_u = res; cu.use_fill_caps = True
    sp = cu.splines.new("NURBS"); sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts): sp.points[i].co = (*p, 1)
    sp.order_u = min(4, len(pts)); sp.use_endpoint_u = not cerrado; sp.use_cyclic_u = cerrado
    o = bpy.data.objects.new(n, cu); col.objects.link(o); return o

def a_malla(o):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); col = o.users_collection[0]; n = o.name
    mats = list(o.data.materials); mw = o.matrix_world.copy(); bpy.data.objects.remove(o)
    m = bpy.data.objects.new(n, me); col.objects.link(m); m.matrix_world = mw
    for p in me.polygons: p.use_smooth = True
    for mt in mats: me.materials.append(mt)
    return m


# ------------------------------------------------------------------ texturas pintadas con numpy
rng = np.random.RandomState(7)

def ruido(u, v, sem, oct=5):
    r = np.random.RandomState(sem); o = np.zeros_like(u)
    for i in range(oct):
        fu, fv, ph = r.uniform(2, 9) * (i + 1), r.uniform(3, 12) * (i + 1), r.uniform(0, 6.3)
        o += np.sin(u * fu + v * fv + ph + np.sin(v * fv * 0.7 + u * 3 + i) * 1.3) / (i + 1)
    return o / 2

def tex_hoja():
    """u = 0 lomo → 1 filo, v = 0 base → 1 punta."""
    W, H = 256, 2048
    u, v = np.meshgrid(np.linspace(0, 1, W), np.linspace(0, 1, H))
    L = v * NAGASA
    # hamon: onda suave (notare) con gunome irregulares; en la punta (boshi) se curva hacia el lomo
    ham = 0.70 + 0.045 * np.sin(L * 52) + 0.03 * np.sin(L * 131 + 1.7) + 0.02 * ruido(u * 0, v * 6, 3)
    vy = 1 - KISSAKI / NAGASA
    k = np.clip((v - vy) / (1 - vy), 0, 1)
    ham = ham * (1 - k) + (0.72 - 0.12 * k ** 3) * k   # boshi: sigue el filo y gira al lomo solo al final (komaru)
    ham = np.where(v < 0.035, 0.80 + 0.6 * (0.035 - v), ham)   # empieza en el machi, dentro del habaki
    d = u - ham
    temple = 1 / (1 + np.exp(-d / 0.012))                    # 0 acero oscuro (ji), 1 temple blanco (hasaki)
    nioi = np.exp(-(d / 0.010) ** 2)                          # bruma blanca en la línea del temple
    nie = (rng.rand(H, W) > 0.985) * np.exp(-(d / 0.03) ** 2)  # chispas de nie a lo largo de la línea
    hada = ruido(u * 2, v * 40, 11, 6) * 0.5 + ruido(u * 6, v * 120, 12, 3) * 0.25  # veta del acero plegado
    ji = np.array((0.50, 0.53, 0.57)) + hada[..., None] * 0.035
    hasaki = np.array((0.82, 0.84, 0.86))
    col = ji * (1 - temple[..., None]) + hasaki * temple[..., None]
    col = col + nioi[..., None] * 0.10 + nie[..., None] * 0.25
    shin = (u < 0.3)                                          # shinogi-ji bruñido: más oscuro y espejo
    col = np.where(shin[..., None], col * 0.78, col)
    yok = np.exp(-((v - vy) / 0.0012) ** 2) * (u > 0.3)       # línea del yokote
    col = col + yok[..., None] * 0.25
    rug = np.where(shin, 0.07, 0.13) + temple * 0.22 + nioi * 0.08 + hada * 0.02
    return np.clip(col, 0, 1), np.clip(rug, 0, 1)

def tex_same():
    """Piel de raya: crema con nódulos redondos."""
    W = H = 512
    y, x = np.mgrid[0:H, 0:W] / W
    col = np.ones((H, W, 3)) * np.array((0.90, 0.87, 0.80))
    for _ in range(900):
        cx, cy, r = rng.rand(), rng.rand(), rng.uniform(0.006, 0.016)
        dx = np.minimum(np.abs(x - cx), 1 - np.abs(x - cx)); dy = np.minimum(np.abs(y - cy), 1 - np.abs(y - cy))
        dd = np.sqrt(dx ** 2 + dy ** 2) / r
        bola = np.clip(1 - dd, 0, 1) ** 0.5   # nódulo: borde algo más oscuro y centro claro
        col = np.where((dd < 1)[..., None], col * (0.93 + 0.09 * bola[..., None]), col)
    return np.clip(col, 0, 1)

def tex_ito():
    """Cordón de seda: fibras a lo largo; u = ancho, v = largo."""
    W, H = 64, 512
    u, v = np.meshgrid(np.linspace(0, 1, W), np.linspace(0, 1, H))
    fib = 0.75 + 0.25 * np.sin((v * 90 + u * 6) * math.tau) * np.sin(u * math.pi)
    borde = np.sin(u * math.pi) ** 0.35
    c = np.array((0.012, 0.012, 0.02)) + np.array((0.03, 0.03, 0.05)) * (fib * borde)[..., None]
    return np.clip(c * (0.6 + 0.4 * borde[..., None]), 0, 1)

col_h, rug_h = tex_hoja()
M_HOJA = material("Hoja", metal=1.0, img=imagen("catana_hoja", col_h), img_rugo=imagen("catana_hoja_rugosidad", rug_h, True))
M_SAME = material("Same", rugo=0.6, img=imagen("catana_same", tex_same()))
M_ITO = material("Ito", rugo=0.92, img=imagen("catana_ito", tex_ito()))
M_ORO = material("Oro", (1.0, 0.76, 0.38), 1.0, 0.25)
M_COBRE = material("Habaki", (0.95, 0.62, 0.35), 1.0, 0.22)
M_HIERRO = material("Hierro", (0.16, 0.13, 0.11), 0.75, 0.55)
M_SHAKUDO = material("Shakudo", (0.07, 0.07, 0.09), 0.9, 0.3)
M_BAMBU = material("Bambu", (0.75, 0.62, 0.4), 0.0, 0.5)
M_LACA = material("Laca", (0.025, 0.02, 0.02), 0.0, 0.12, capa=1.0)
M_CUERNO = material("Cuerno", (0.06, 0.05, 0.045), 0.0, 0.25, capa=0.6)
M_SAGEO = material("Sageo", (0.32, 0.05, 0.06), 0.0, 0.75)


# ------------------------------------------------------------------ hoja
def seccion_hoja(t):
    """Centro, ancho, grosor y factor de punta en la fracción t del largo."""
    cx = -SORI * t ** 1.6 + SORI * 0.0
    w = MOTOHABA + (SAKIHABA - MOTOHABA) * t
    th = KASANE * (1 - 0.40 * t)
    ty = 1 - KISSAKI / NAGASA
    s = max(0.0, (t - ty) / (1 - ty))
    m = math.sqrt(max(0.0, 1 - s ** 1.8)) if s > 0 else 1.0   # fukura: el filo se curva hasta el lomo
    return cx, w, th, m

def hoja():
    ty = 1 - KISSAKI / NAGASA
    ts = list(np.linspace(0, ty, 90)) + list(np.linspace(ty, 1, 32)[1:-1])
    PU = [0.0, 0.04, 0.30, 0.65, 1.0, 0.65, 0.30, 0.04]   # u de cada vértice del anillo
    R = len(PU); V, F, U = [], [], []
    for t in ts:
        cx, w, th, m = seccion_hoja(t)
        x0 = cx - w * 0.5; ww = w * m; tk = th * (0.35 + 0.65 * m)
        x1 = x0 + ww; xs = x0 + ww * 0.30; xm = xs + (x1 - xs) * 0.55
        anillo = [(x0, 0), (x0 + min(0.0022, ww * 0.1), tk * 0.40), (xs, tk * 0.5), (xm, tk * 0.27), (x1, 0),
                  (xm, -tk * 0.27), (xs, -tk * 0.5), (x0 + min(0.0022, ww * 0.1), -tk * 0.40)]
        z = Z_HOJA + t * NAGASA
        for (x, y), uu in zip(anillo, PU): V.append((x, y, z)); U.append((uu, t))
    n = len(ts)
    for i in range(n - 1):
        for k in range(R):
            a0, a1 = i * R + k, i * R + (k + 1) % R
            F.append((a0, a1, a1 + R, a0 + R))
    cx, w, th, m = seccion_hoja(1.0)
    c = len(V); V.append((cx - w * 0.5, 0, Z_HOJA + NAGASA)); U.append((0.5, 1.0))   # punta
    for k in range(R): F.append(((n - 1) * R + k, (n - 1) * R + (k + 1) % R, c))
    F.append(tuple(range(R - 1, -1, -1)))   # base (dentro del habaki)
    o = malla("Hoja", V, F, U)
    afiladas = {0, 1, 2, 6, 7, 4}   # lomo, hombros del lomo, cresta y filo: aristas vivas
    for e in o.data.edges:
        i, j = sorted(e.vertices)
        if j < n * R and j - i == R and i % R in afiladas: e.use_edge_sharp = True
    return poner(o, M_HOJA)

HOJA = hoja()


# ------------------------------------------------------------------ montura
def anillo_hoja(z, holgura, ry_min=0.0):
    """Sección que abraza la hoja (para habaki y seppa): óvalo en cuña más estrecho hacia el filo."""
    cx, w, th, m = seccion_hoja(0.0)
    return (z, w * 0.5 + holgura, th * 0.5 + holgura + ry_min, cx)

def cuna(t):  # el habaki es más grueso en el lomo (−X) que en el filo (+X)
    return 1.0 - 0.18 * math.cos(t)

hab = loft("Habaki", [anillo_hoja(0.0415, 0.0024), anillo_hoja(0.0425, 0.0030), anillo_hoja(0.070, 0.0026),
                      anillo_hoja(0.0735, 0.0016)], seg=40, tapa0=False, tapa1=False,
           perfil=lambda t: 1.0 if abs(math.sin(t)) < 0.5 else 1.0)
poner(subdiv(hab), M_COBRE)

def seppa(n, z0, z1):
    return poner(subdiv(loft(n, [(z0, 0.0205, 0.0145), (z0 + 0.0003, 0.021, 0.015), (z1 - 0.0003, 0.021, 0.015),
                                 (z1, 0.0205, 0.0145)], seg=40)), M_ORO)
seppa("Seppa_arriba", 0.0410, 0.0425)
seppa("Seppa_abajo", 0.0345, 0.0360)

# tsuba: placa de hierro en forma de mokko con ventanas caladas, agujero de la hoja y los de kozuka y kogai
def tsuba():
    R = 0.038
    def borde(t): return R * (0.955 + 0.045 * math.cos(4 * t)), R * 0.93 * (0.955 + 0.045 * math.cos(4 * t))
    cu = bpy.data.curves.new("Tsuba", "CURVE"); cu.dimensions = "2D"; cu.fill_mode = "BOTH"
    cu.extrude = (Z_TSUBA[1] - Z_TSUBA[0]) * 0.5 - 0.0004; cu.bevel_depth = 0.0004; cu.bevel_resolution = 2
    def poli(pts):
        sp = cu.splines.new("POLY"); sp.points.add(len(pts) - 1)
        for i, (x, y) in enumerate(pts): sp.points[i].co = (x, y, 0, 1)
        sp.use_cyclic_u = True
    N = 160
    poli([(math.cos(t) * borde(t)[0], math.sin(t) * borde(t)[1]) for t in (k / N * math.tau for k in range(N))])
    # nakago-ana: la espiga de la hoja (cuña, más ancha en el lomo)
    cx, w, th, m = seccion_hoja(0)
    poli([(cx - w * 0.47, 0.0040), (cx + w * 0.45, 0.0015), (cx + w * 0.47, -0.0015), (cx - w * 0.47, -0.0040)])
    # kozuka-hitsu (media luna) y kogai-hitsu (lóbulo doble) a cada lado de la hoja
    # (fuera de las seppa, que llegan a 15 mm del centro)
    poli([(-0.0075 + 0.015 * k / 20, 0.0168 + 0.0055 * math.sin(math.pi * k / 20)) for k in range(21)])
    poli([(-0.008 + 0.016 * k / 24, -0.0168 - 0.0050 * (math.sin(math.pi * k / 24) ** 0.6) * (1 - 0.35 * math.sin(math.tau * k / 24) ** 2))
          for k in range(25)])
    # cuatro ventanas en forma de pétalo en las esquinas del mokko
    for ang in (45, 135, 225, 315):
        g = math.radians(ang); c = Vector((math.cos(g), math.sin(g))) * 0.0262; d = Vector((math.cos(g), math.sin(g)))
        p = Vector((-d.y, d.x))
        pet = []
        for k in range(24):
            s = k / 24 * math.tau
            r = 0.0058 * (1 + 0.25 * math.cos(s)) ; q = c + d * (math.cos(s) * r * 1.25) + p * (math.sin(s) * r * (0.75 - 0.25 * math.cos(s)))
            pet.append((q.x, q.y))
        poli(pet)
    o = bpy.data.objects.new("Tsuba", cu); CAT.objects.link(o)
    o.location.z = sum(Z_TSUBA) * 0.5
    poner(o, M_HIERRO)
    o = a_malla(o)
    # mimi: canto redondeado un poco más grueso
    pts = []
    for k in range(N):
        t = k / N * math.tau; bx, by = borde(t)
        pts.append((math.cos(t) * bx, math.sin(t) * by, sum(Z_TSUBA) * 0.5))
    mimi = bpy.data.curves.new("Tsuba_canto", "CURVE"); mimi.dimensions = "3D"; mimi.bevel_depth = (Z_TSUBA[1] - Z_TSUBA[0]) * 0.62
    mimi.bevel_resolution = 4; mimi.use_fill_caps = False
    sp = mimi.splines.new("POLY"); sp.points.add(N - 1)
    for i, p in enumerate(pts): sp.points[i].co = (*p, 1)
    sp.use_cyclic_u = True
    mo = bpy.data.objects.new("Tsuba_canto", mimi); CAT.objects.link(mo); poner(mo, M_HIERRO)
    a_malla(mo)
tsuba()

# fuchi y kashira (shakudo negro con borde de oro)
poner(subdiv(loft("Fuchi", [(Z_FUCHI[0], TRX + 0.0010, TRY + 0.0010), (Z_FUCHI[0] + 0.004, TRX + 0.0016, TRY + 0.0016),
                            (Z_FUCHI[1] - 0.002, TRX + 0.0022, TRY + 0.0021), (Z_FUCHI[1], TRX + 0.0018, TRY + 0.0017)],
                  seg=40, tapa0=False)), M_SHAKUDO)
poner(subdiv(loft("Fuchi_borde", [(Z_FUCHI[0] - 0.0005, TRX + 0.0013, TRY + 0.0013), (Z_FUCHI[0] + 0.0015, TRX + 0.0019, TRY + 0.0019),
                                  (Z_FUCHI[0] + 0.0030, TRX + 0.0013, TRY + 0.0013)], seg=40, tapa0=False, tapa1=False)), M_ORO)
zk = Z_TSUKA[0]
poner(subdiv(loft("Kashira", [(zk + 0.010, TRX + 0.0006, TRY + 0.0006), (zk + 0.002, TRX + 0.0014, TRY + 0.0013),
                              (zk - 0.006, TRX + 0.0010, TRY + 0.0010), (zk - 0.011, TRX * 0.75, TRY * 0.75),
                              (zk - 0.0135, TRX * 0.35, TRY * 0.35)], seg=40, tapa1=False)), M_SHAKUDO)
# shitodome: anilla de oro del cordón en la kashira
poner(a_malla(tubo("Shitodome", [(0.0055 * math.cos(s), 0.0035 * math.sin(s) + TRY * 0.9, zk - 0.004) for s in np.linspace(0, math.tau, 9)][:0] +
                   [(-0.006, TRY * 0.95, zk - 0.003), (0, TRY * 1.25, zk - 0.003), (0.006, TRY * 0.95, zk - 0.003)], 0.0011)), M_ORO)

# tsuka: núcleo de piel de raya, un poco más estrecho en el centro (como las de verdad)
def ancho_tsuka(t):
    return 1.0 - 0.035 * math.sin(math.pi * t)
N_T = 24; secs, vv = [], []
for i in range(N_T + 1):
    t = i / N_T; f = ancho_tsuka(t)
    secs.append((Z_TSUKA[0] + t * (Z_TSUKA[1] - Z_TSUKA[0]), TRX * f, TRY * f)); vv.append(t * 6)
poner(loft("Tsuka", secs, seg=48, tapa0=False, tapa1=False, uv_v=vv), M_SAME)

# menuki: adornos de oro bajo el cordón, uno en cada cara y desplazados (como manda la tradición)
for n, sy, zc in (("Menuki_omote", 1, -0.085), ("Menuki_ura", -1, -0.150)):
    secs = [(zc - 0.020, 0.0001, 0.0001), (zc - 0.015, 0.0040, 0.0018), (zc - 0.004, 0.0052, 0.0026), (zc + 0.006, 0.0047, 0.0024),
            (zc + 0.015, 0.0035, 0.0018), (zc + 0.020, 0.0001, 0.0001)]
    o = loft(n, secs, seg=24, perfil=lambda t: 1 + 0.18 * math.cos(3 * t)); subdiv(o)
    t = (zc - Z_TSUKA[0]) / (Z_TSUKA[1] - Z_TSUKA[0])
    o.location.y = sy * TRY * ancho_tsuka(t) * 0.97
    poner(o, M_ORO)

# mekugi: clavija de bambú que atraviesa la empuñadura
poner(subdiv(loft("Mekugi", [(-TRY - 0.0012, 0.0024, 0.0024), (TRY + 0.0012, 0.0024, 0.0024)], seg=16)), M_BAMBU) \
    .rotation_euler = (math.pi / 2, 0, 0)
bpy.data.objects["Mekugi"].location = (0.002, 0, -0.022)

# tsukamaki: dos cordones planos en hélice, en sentidos opuestos; se cruzan en el centro de cada cara (±Y)
# y el que va encima se alterna entre las dos caras, como en el hiraito-maki
def cordon(n, sentido, vueltas, ancho=0.0128, grosor=0.0007):
    z0, z1 = Z_TSUKA[0] + 0.004, Z_TSUKA[1] - 0.003
    S = int(vueltas * 64); V, F, U = [], [], []
    for i in range(S + 1):
        s = i / S; z = z0 + s * (z1 - z0); t = (z - Z_TSUKA[0]) / (Z_TSUKA[1] - Z_TSUKA[0]); f = ancho_tsuka(t)
        th = math.pi / 2 + sentido * math.tau * vueltas * s
        rx, ry = TRX * f, TRY * f
        P = Vector((rx * math.cos(th), ry * math.sin(th), z))
        nrm = Vector((math.cos(th) / rx, math.sin(th) / ry, 0)).normalized()
        s2 = min(1.0, s + 1e-3); z2 = z0 + s2 * (z1 - z0); th2 = math.pi / 2 + sentido * math.tau * vueltas * s2
        T = (Vector((rx * math.cos(th2), ry * math.sin(th2), z2)) - P).normalized() if s < 1 else T
        B = nrm.cross(T).normalized()
        # encima en la cara +Y si sentido > 0, en la −Y si sentido < 0
        alto = 0.0007 + 0.0011 * (0.5 + 0.5 * sentido * math.sin(th))
        prof = [(-1.0, 0.1), (-0.85, 0.75), (-0.4, 1.0), (0.4, 1.0), (0.85, 0.75), (1.0, 0.1)]   # cinta plana
        for k, (bx, hy) in enumerate(prof):
            V.append(tuple(P + nrm * (alto * 0.4 + (alto * 0.6 + grosor) * hy) + B * (bx * ancho * 0.5)))
            U.append((k / (len(prof) - 1), s * vueltas * 3))
    R = 6
    for i in range(S):
        for k in range(R - 1):
            a0 = i * R + k; F.append((a0, a0 + 1, a0 + 1 + R, a0 + R))
    return poner(malla(n, V, F, U), M_ITO)
cordon("Ito_a", 1, 8.0)
cordon("Ito_b", -1, 8.0)


# ------------------------------------------------------------------ saya (vaina), al lado de la catana
DX = -0.11   # separada en X para verla junto a la hoja
def saya():
    ts = np.linspace(0, 1, 70); secs = []
    z_boca, largo = 0.043, NAGASA + 0.035
    for t in ts:
        tb = min(1.0, t * largo / NAGASA)
        cx, w, th, m = seccion_hoja(tb)
        rx = w * 0.5 + 0.0062 * (1 - 0.15 * t); ry = 0.0118 * (1 - 0.22 * t)
        secs.append((z_boca + t * largo, rx, ry, cx + DX - 0.0005))
    secs[-1] = (secs[-1][0] + 0.004, secs[-1][1] * 0.6, secs[-1][2] * 0.6, secs[-1][3])
    poner(subdiv(loft("Saya", secs, seg=40, tapa0=True, col=SAYA)), M_LACA)
    cx, w, th, m = seccion_hoja(0)
    r0x, r0y = w * 0.5 + 0.0068, 0.0124
    poner(subdiv(loft("Koiguchi", [(z_boca - 0.0005, r0x, r0y, cx + DX), (z_boca + 0.004, r0x + 0.0006, r0y + 0.0006, cx + DX),
                                   (z_boca + 0.012, r0x + 0.0004, r0y + 0.0004, cx + DX)], seg=40, tapa0=False, tapa1=False, col=SAYA)), M_CUERNO)
    zf = z_boca + largo
    cxf = seccion_hoja(1.0)[0] + DX
    poner(subdiv(loft("Kojiri", [(zf - 0.018, secs[-2][1] + 0.0006, secs[-2][2] + 0.0006, cxf), (zf - 0.002, secs[-2][1] * 0.95, secs[-2][2] * 0.95, cxf),
                                 (zf + 0.004, secs[-2][1] * 0.55, secs[-2][2] * 0.55, cxf), (zf + 0.006, 0.0005, 0.0005, cxf)], seg=40, tapa0=False, col=SAYA)), M_CUERNO)
    # kurigata: asa del cordón en la cara +Y, cerca de la boca; y el sageo colgando
    zk2 = z_boca + 0.11; ky = r0y * 0.95
    kg = loft("Kurigata", [(zk2 - 0.012, 0.004, 0.002), (zk2 - 0.008, 0.006, 0.006), (zk2 + 0.008, 0.006, 0.006), (zk2 + 0.012, 0.004, 0.002)],
              seg=24, col=SAYA)
    kg.location = (cx + DX - 0.004, ky, 0); poner(subdiv(kg), M_CUERNO)
    p0 = (cx + DX - 0.004, ky + 0.006, zk2)
    pts = [p0, (p0[0] + 0.02, p0[1] + 0.012, zk2 - 0.03), (p0[0] + 0.035, p0[1] + 0.01, zk2 - 0.10), (p0[0] + 0.03, p0[1] + 0.004, zk2 - 0.18),
           (p0[0] + 0.012, p0[1] + 0.002, zk2 - 0.24)]
    poner(a_malla(tubo("Sageo", pts, 0.0026, col=SAYA, res=14)), M_SAGEO)
saya()


# ------------------------------------------------------------------ resumen y guardado
tri = 0; resumen = []
dg = bpy.context.evaluated_depsgraph_get()
for o in sc.objects:
    if o.type != "MESH": continue
    me = o.evaluated_get(dg).to_mesh(); me.calc_loop_triangles(); n = len(me.loop_triangles); o.evaluated_get(dg).to_mesh_clear()
    tri += n; resumen.append("%s %d" % (o.name, n))
print("PIEZAS", ", ".join(resumen)); print("TOTAL_TRI", tri)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
if not CAPS: sys.exit()


# ------------------------------------------------------------------ capturas
os.makedirs(CAPS, exist_ok=True)
sc.render.engine = "BLENDER_EEVEE"; sc.render.film_transparent = False
w = bpy.data.worlds.new("Estudio"); sc.world = w; w.use_nodes = True
nt = w.node_tree; bg = nt.nodes["Background"]
gr = nt.nodes.new("ShaderNodeTexGradient"); cr = nt.nodes.new("ShaderNodeValToRGB"); tc = nt.nodes.new("ShaderNodeTexCoord")
mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Rotation"].default_value = (0, -math.pi / 2, 0)
nt.links.new(tc.outputs["Generated"], mp.inputs["Vector"]); nt.links.new(mp.outputs["Vector"], gr.inputs["Vector"])
nt.links.new(gr.outputs["Fac"], cr.inputs["Fac"]); nt.links.new(cr.outputs["Color"], bg.inputs["Color"])
cr.color_ramp.elements[0].color = (0.02, 0.02, 0.025, 1); cr.color_ramp.elements[1].color = (0.75, 0.78, 0.85, 1)
bg.inputs["Strength"].default_value = 0.8
def luz(n, loc, energia, tam, color=(1, 1, 1)):
    l = bpy.data.lights.new(n, "AREA"); l.energy = energia; l.size = tam; l.color = color
    o = bpy.data.objects.new(n, l); sc.collection.objects.link(o); o.location = loc
    o.rotation_euler = (Vector((0, 0, 0.3)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
luz("Clave", (0.6, -1.2, 1.2), 120, 1.2); luz("Relleno", (-1.2, -0.8, 0.2), 40, 1.5, (0.8, 0.88, 1)); luz("Contra", (0.2, 1.4, 0.9), 90, 0.8)
cam = bpy.data.objects.new("Camara", bpy.data.cameras.new("Camara")); sc.collection.objects.link(cam); sc.camera = cam
def foto(n, pos, mira, lente=85, giro=0.0, res=(1600, 900)):
    sc.render.resolution_x, sc.render.resolution_y = res
    cam.data.lens = lente; cam.location = pos
    q = (Vector(mira) - Vector(pos)).to_track_quat("-Z", "Y") @ Quaternion((0, 0, 1), math.radians(giro))
    cam.rotation_euler = q.to_euler()
    sc.render.filepath = os.path.join(CAPS, n + ".png"); bpy.ops.render.render(write_still=True)
foto("catana_entera", (0.0, -3.2, 0.25), (-0.05, 0, 0.25), 50, 90)
foto("catana_montura", (0.10, -0.32, 0.02), (0, 0, -0.04), 70, 90)
foto("catana_tsuba", (0.03, -0.13, 0.16), (0, 0, 0.038), 50, 0, (1000, 1000))
foto("catana_punta", (0.02, -0.26, 0.72), (-0.02, 0, 0.72), 85, 90)
foto("catana_filo", (0.9, -0.5, 0.4), (0, 0, 0.25), 50, 90)
print("CAPTURAS_OK")
