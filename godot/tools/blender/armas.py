# Modela las armas por rareza en Blender (gratis) y las exporta a assets/armas/<id>.glb.
# Mallas lisas de una pieza (hoja curva con su punta, guarda tallada, empuñadura envuelta) y texturas pintadas
# por código: brillo de la hoja, vetas, filigrana y trenzado. No es un test: se ejecuta a mano.
# Uso: blender -b --factory-startup -P tools/blender/armas.py -- <carpeta_salida> [katana,espada,...]
# Ejes de Blender: la hoja apunta a +Z, el filo a +X y las caras planas miran a ±Y; el origen es el punto de
# agarre (justo debajo de la guarda), igual que hero_model.w_mesh. glTF pasa +Z a +Y de Godot.
import bpy, bmesh, math, sys, os
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else os.path.abspath("assets/armas")
ONLY = args[1].split(",") if len(args) > 1 else ["katana"]
os.makedirs(OUT, exist_ok=True)
import tempfile
TEX_DIR = os.path.join(tempfile.gettempdir(), "armas_tex") # las texturas van dentro del .glb: esto es solo intermedio
os.makedirs(TEX_DIR, exist_ok=True)

# ------------------------------------------------------------------ rarezas
# colores en sRGB 0..1
def hx(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))

TIERS = [
    # nombre, acero lomo, acero filo, brillo, intensidad brillo, cordón, metal guarda, rugosidad metal
    dict(n="normal", back=hx("#9aa0ac"), edge=hx("#eef2f8"), glow=hx("#ffffff"), ge=0.0, wrap=hx("#1c1c24"), wrap2=hx("#3a3a46"), metal=hx("#5a5a64"), mr=0.45),
    dict(n="poco_comun", back=hx("#7f9a8a"), edge=hx("#e8fff0"), glow=hx("#3cff7a"), ge=1.2, wrap=hx("#123a22"), wrap2=hx("#2f7a48"), metal=hx("#9a7a48"), mr=0.35),
    dict(n="raro", back=hx("#40507a"), edge=hx("#cfe4ff"), glow=hx("#3aa0ff"), ge=2.2, wrap=hx("#101a44"), wrap2=hx("#2c4a9a"), metal=hx("#d4a84a"), mr=0.3),
    dict(n="epico", back=hx("#2a1250"), edge=hx("#f0c8ff"), glow=hx("#b04aff"), ge=3.5, wrap=hx("#24104a"), wrap2=hx("#6a3ac0"), metal=hx("#e2b456"), mr=0.25),
    dict(n="legendario", back=hx("#8a6a2a"), edge=hx("#fff6d8"), glow=hx("#ffc03a"), ge=3.2, wrap=hx("#6a4a1a"), wrap2=hx("#e0b050"), metal=hx("#ffd060"), mr=0.2),
    dict(n="mitico", back=hx("#0c0608"), edge=hx("#3a1016"), glow=hx("#ff1a34"), ge=4.5, wrap=hx("#1a0408"), wrap2=hx("#7a0a18"), metal=hx("#1c1418"), mr=0.3),
]


# ------------------------------------------------------------------ utilidades
def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.images):
        for x in list(coll):
            coll.remove(x)


def mesh_obj(name, verts, faces, uvs=None, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    if uvs is not None:
        uv = me.uv_layers.new(name="UV")
        for poly in me.polygons:
            for li in poly.loop_indices:
                uv.data[li].uv = uvs[me.loops[li].vertex_index]
    for p in me.polygons:
        p.use_smooth = smooth
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def save_img(name, arr):
    """arr: (h, w, 3|4) floats 0..1 (fila 0 = abajo). Guarda PNG y devuelve la imagen de Blender."""
    h, w = arr.shape[:2]
    if arr.shape[2] == 3:
        arr = np.concatenate([arr, np.ones((h, w, 1))], axis=2)
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(np.clip(arr, 0, 1).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(TEX_DIR, name + ".png")
    img.file_format = "PNG"
    img.save()
    return img


def material(name, base=None, base_img=None, metal=0.0, rough=0.5, emis=None, emis_img=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    if base_img is not None:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = base_img
        nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    elif base is not None:
        bsdf.inputs["Base Color"].default_value = (*srgb_to_lin(base), 1)
    if emis_img is not None and strength > 0:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = emis_img
        nt.links.new(t.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = strength
    elif emis is not None and strength > 0:
        bsdf.inputs["Emission Color"].default_value = (*srgb_to_lin(emis), 1)
        bsdf.inputs["Emission Strength"].default_value = strength
    return m


def srgb_to_lin(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def assign(ob, m):
    ob.data.materials.append(m)


def loft(name, sections, seg=32, cap0=True, cap1=True, profile=None, uv_v=None):
    """Malla lisa por secciones: sections = [(z, rx, ry, cx, cy)], profile(θ) = factor de radio (opcional)."""
    verts, faces, uvs = [], [], []
    for si, s in enumerate(sections):
        z, rx, ry = s[0], s[1], s[2]
        cx = s[3] if len(s) > 3 else 0.0
        cy = s[4] if len(s) > 4 else 0.0
        for k in range(seg):
            a = k / seg * math.tau
            f = profile(a) if profile else 1.0
            verts.append((cx + math.cos(a) * rx * f, cy + math.sin(a) * ry * f, z))
            uvs.append((k / seg, uv_v[si] if uv_v else si / max(1, len(sections) - 1)))
    n = len(sections)
    for si in range(n - 1):
        for k in range(seg):
            a = si * seg + k
            b = si * seg + (k + 1) % seg
            faces.append((a, b, b + seg, a + seg))
    if cap0:
        c = len(verts)
        verts.append((sections[0][3] if len(sections[0]) > 3 else 0, 0, sections[0][0]))
        uvs.append((0.5, 0))
        for k in range(seg):
            faces.append((c, (k + 1) % seg, k))
    if cap1:
        c = len(verts)
        s = sections[-1]
        verts.append((s[3] if len(s) > 3 else 0, 0, s[0]))
        uvs.append((0.5, 1))
        base = (n - 1) * seg
        for k in range(seg):
            faces.append((c, base + k, base + (k + 1) % seg))
    return mesh_obj(name, verts, faces, uvs)


def curve_obj(name, pts, bevel, res=6, taper=(1.0, 0.15), closed=False, flat=1.0):
    """Tubo liso a lo largo de una curva (NURBS por puntos) con grosor decreciente: se convierte a malla."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = bevel
    cu.bevel_resolution = 4
    cu.resolution_u = res
    cu.use_fill_caps = True
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        t = i / max(1, len(pts) - 1)
        sp.points[i].co = (p[0], p[1], p[2], 1)
        sp.points[i].radius = taper[0] + (taper[1] - taper[0]) * t
    sp.order_u = min(4, len(pts))
    sp.use_endpoint_u = True
    sp.use_cyclic_u = closed
    ob = bpy.data.objects.new(name + "_c", cu)
    bpy.context.scene.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob, do_unlink=True)
    if flat != 1.0: # aplana el tubo en Y (placa en el plano de la hoja)
        y0 = sum(p[1] for p in pts) / len(pts)
        for v in me.vertices:
            v.co.y = y0 + (v.co.y - y0) * flat
    for p in me.polygons:
        p.use_smooth = True
    mo = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(mo)
    return mo


def subdivide(ob, levels=1):
    md = ob.modifiers.new("sub", "SUBSURF")
    md.levels = levels
    md.render_levels = levels


# ------------------------------------------------------------------ texturas pintadas
def noise2(u, v, seed=0):
    """Ruido suave barato (suma de senos) para vetas."""
    r = np.random.RandomState(seed)
    out = np.zeros_like(u)
    for i in range(6):
        fu, fv, ph = r.uniform(1, 6) * (i + 1), r.uniform(3, 14) * (i + 1), r.uniform(0, 6.28)
        out += np.sin(u * fu + v * fv + ph + np.sin(v * fv * 0.5 + i) * 1.5) / (i + 1)
    return out / 2.0


def blade_tex(T, ti, seed=1):
    """Textura de la hoja: u = 0 lomo → 1 filo, v = 0 base → 1 punta. Devuelve (color, emisión)."""
    W, H = 128, 1024
    u, v = np.meshgrid(np.linspace(0, 1, W), np.linspace(0, 1, H))
    back, edge, glow = np.array(T["back"]), np.array(T["edge"]), np.array(T["glow"])
    # degradado lomo → filo
    g = np.clip((u - 0.15) / 0.85, 0, 1) ** 1.4
    col = back * (1 - g[..., None]) + edge * g[..., None]
    # línea del temple (hamon) ondulada cerca del filo
    hamon = 0.62 + 0.05 * np.sin(v * 46) + 0.025 * np.sin(v * 113 + 1.3)
    hm = np.exp(-((u - hamon) / 0.018) ** 2)
    col = col + hm[..., None] * 0.18
    # brillo especular suave a lo largo (cresta de la hoja)
    ridge = np.exp(-((u - 0.4) / 0.06) ** 2) * 0.12
    col = col + ridge[..., None]
    emi = np.zeros_like(col)
    if ti >= 2: # acanaladura (bo-hi) junto al lomo: surco más oscuro con una línea de luz dentro
        hi = np.exp(-((u - 0.24) / 0.05) ** 2) * (v < 0.82)
        col = col * (1 - hi[..., None] * 0.35)
    if ti >= 1:
        e = hm * 0.9 + np.clip((u - 0.9) / 0.1, 0, 1) ** 2 * 0.8 # temple y filo
        if ti >= 2:
            e = e + np.exp(-((u - 0.24) / 0.018) ** 2) * (v < 0.82) * 1.1
        if ti >= 2: # corrientes que recorren la hoja
            n = noise2(u * 3, v * 3, seed)
            streak = np.clip(1 - np.abs(np.sin(v * 22 + n * 3.5 + u * 4)) * 6, 0, 1)
            e = e + streak * (0.35 + 0.25 * ti / 5) * (0.4 + g)
        if ti == 3: # épica: degradado de luz violeta de lomo a filo, como una hoja encantada
            e = e + g * 0.55 + 0.12
            petals = np.clip(1 - np.abs(np.sin((u * 9 + np.sin(v * 31) * 1.2)) * np.sin(v * 40)) * 5, 0, 1)
            e = e + petals * 0.25 * (u > 0.2)
        if ti == 4: # legendaria: filigrana dorada en el lomo y luz cálida
            fil = np.clip(1 - np.abs(np.sin(v * 60 + np.sin(v * 30) * 2) * np.sin(u * 20)) * 8, 0, 1) * (u < 0.45)
            col = col * (1 - fil[..., None] * 0.6) + np.array(hx("#ffd36a")) * fil[..., None] * 0.6
            e = e + fil * 0.9 + g * 0.35
        if ti == 5: # mítica: acero negro con grietas de lava roja
            n1 = noise2(u * 4, v * 5, seed + 7)
            n2 = noise2(u * 9, v * 11, seed + 13)
            crack = np.clip(1 - np.abs(n1 + 0.5 * n2) * 9, 0, 1) ** 1.5
            crack2 = np.clip(1 - np.abs(np.sin(v * 70 + n1 * 6) + 0.2 * n2) * 10, 0, 1) * (u > 0.55)
            e = crack * 1.2 + crack2 * 0.8 + np.clip((u - 0.93) / 0.07, 0, 1) * 1.2
            col = col * (1 - crack[..., None] * 0.7) + np.array(hx("#ff3040")) * crack[..., None] * 0.7
        e = np.clip(e, 0, 1.6)
        emi = glow * e[..., None]
    return np.clip(col, 0, 1), np.clip(emi, 0, 1)


def wrap_tex(T, ti):
    """Empuñadura: cordón envuelto en cruz sobre piel de raya (tsukamaki). u = vuelta, v = largo."""
    W, H = 512, 1024
    u, v = np.meshgrid(np.linspace(0, 1, W), np.linspace(0, 1, H))
    rep = 14
    # cordón ancho envuelto en espiral, dos capas que se cruzan; apenas asoma el fondo entre vueltas
    a = (v * rep + u * 2) % 1.0
    b = (v * rep - u * 2) % 1.0
    on_a = np.sin(a * math.pi) # 0 en el borde de la vuelta, 1 en el centro
    on_b = np.sin(b * math.pi)
    top = np.where(((np.floor(v * rep * 2 + u * 4)) % 2) == 0, on_a, on_b) # qué capa va encima
    relief = np.clip(top, 0, 1) ** 0.6 # redondeo del cordón
    gap = np.clip((np.maximum(on_a, on_b) - 0.18) * 5, 0, 1)
    fib = 0.9 + 0.1 * np.sin((u * 2 + v * rep) * 220) # fibras del hilo
    w1, w2 = np.array(T["wrap"]), np.array(T["wrap2"])
    cc = w1 + (w2 - w1) * (relief ** 2)[..., None] * 0.7
    cc = cc * (0.55 + 0.45 * relief[..., None]) * fib[..., None]
    deep = w1 * 0.35
    col = deep * (1 - gap[..., None]) + cc * gap[..., None]
    return np.clip(col, 0, 1)


def tassel_tex(T):
    W, H = 128, 64
    u, v = np.meshgrid(np.linspace(0, 1, W), np.linspace(0, 1, H))
    c1, c2 = np.array(T["wrap2"]), np.array(T["glow"]) if T["ge"] > 0 else np.array(T["wrap2"])
    threads = 0.7 + 0.3 * np.sin(u * 160)
    col = (c1 * 0.7 + c2 * 0.3) * threads[..., None] * (0.75 + 0.25 * v[..., None])
    return np.clip(col, 0, 1)


# ------------------------------------------------------------------ piezas
def katana_blade(name, L=0.72, z0=0.062, w0=0.031, th0=0.0078, sori=0.034, kissaki=0.11):
    """Hoja curva de katana con su punta (kissaki): secciones de 5 vértices (lomo, cresta, filo)."""
    N = 72
    verts, faces, uvs = [], [], []
    for i in range(N):
        t = i / (N - 1)
        z = z0 + t * L
        cx = -sori * t ** 2
        w = w0 * (1 - 0.22 * t)
        th = th0 * (1 - 0.45 * t)
        s = max(0.0, (t - (1 - kissaki)) / kissaki)
        m = math.sqrt(max(0.0, 1 - s ** 2)) if s > 0 else 1.0
        if i == N - 1:
            m = 0.0
        x0 = cx - w * 0.5
        x1 = x0 + max(w * m, 1e-4)
        tk = th * max(m, 0.05)
        xs = x0 + (x1 - x0) * 0.38
        ring = [(x0, tk * 0.32), (xs, tk * 0.5), (x1, 0.0), (xs, -tk * 0.5), (x0, -tk * 0.32)]
        us = [0.0, 0.4, 1.0, 0.4, 0.0]
        for (x, y), uu in zip(ring, us):
            verts.append((x, y, z))
            uvs.append((uu, t))
    R = 5
    for i in range(N - 1):
        for k in range(R):
            a = i * R + k
            b = i * R + (k + 1) % R
            faces.append((a, b, b + R, a + R))
    faces.append(tuple(range(R - 1, -1, -1))) # base (tapada por el habaki)
    return mesh_obj(name, verts, faces, uvs)


def guard_profile(ti):
    """Silueta de la guarda (tsuba) por rareza: factor de radio según el ángulo."""
    if ti == 0:
        return lambda a: 1.0
    if ti in (1, 2):
        return lambda a: 1.0 + 0.1 * math.cos(4 * a) # mokko: cuatro lóbulos suaves
    if ti == 3:
        return lambda a: 1.0 + 0.16 * math.cos(5 * a) ** 2 # flor de cinco pétalos
    if ti == 4:
        return lambda a: 1.0 + 0.14 * max(0.0, math.cos(8 * a)) ** 2 # sol de ocho rayos
    return lambda a: 0.82 + 0.5 * max(0.0, math.cos(6 * a)) ** 6 # mítica: estrella de puntas


def build_katana(ti):
    T = TIERS[ti]
    rid = "katana" if ti == 0 else "katana_r%d" % ti
    col, emi = blade_tex(T, ti, seed=3 + ti)
    bimg = save_img(rid + "_hoja", col)
    eimg = save_img(rid + "_hoja_e", emi) if ti >= 1 else None
    blade = katana_blade("Blade", w0=0.031 * [1, 1, 1.05, 1.22, 1.28, 1.3][ti])
    assign(blade, material(rid + "_hoja", base_img=bimg, metal=0.85 if ti < 5 else 0.6, rough=0.18,
                           emis_img=eimg, strength=T["ge"]))
    subdivide(blade, 1)
    metal = material(rid + "_metal", base=T["metal"], metal=1.0, rough=T["mr"])
    # empuñadura (tsuka): óvalo con cintura, envuelta
    hl = 0.235
    secs = []
    vv = []
    for i in range(13):
        t = i / 12
        bul = 1 + 0.07 * math.sin(math.pi * t)
        secs.append((-hl + 0.008 + t * (hl + 0.018), 0.0158 * bul, 0.0122 * bul)) # de la kashira a la fuchi, sin hueco
        vv.append(t)
    tsuka = loft("Tsuka", secs, seg=28, cap0=False, cap1=False, uv_v=vv)
    assign(tsuka, material(rid + "_tsuka", base_img=save_img(rid + "_tsuka", wrap_tex(T, ti)), rough=0.8))
    # pomo (kashira) y virola (fuchi): metal liso redondeado
    kas = loft("Kashira", [(-hl - 0.012, 0.010, 0.008), (-hl - 0.008, 0.0158, 0.0124), (-hl + 0.004, 0.0172, 0.0134), (-hl + 0.012, 0.0164, 0.0128)], seg=28, cap1=False)
    assign(kas, metal)
    subdivide(kas, 1)
    fuchi = loft("Fuchi", [(0.024, 0.0166, 0.0129), (0.028, 0.0176, 0.0137), (0.034, 0.0172, 0.0134)], seg=28, cap0=False)
    assign(fuchi, metal)
    # guarda (tsuba) tallada según la rareza, con canto redondeado
    R = 0.045 if ti < 4 else 0.05
    prof = guard_profile(ti)
    tsuba = loft("Tsuba", [(0.034, R * 0.9, R * 0.78), (0.0365, R, R * 0.87), (0.0435, R, R * 0.87), (0.046, R * 0.9, R * 0.78)], seg=96, profile=prof)
    assign(tsuba, metal)
    subdivide(tsuba, 1)
    # habaki (collar de la hoja)
    hab = loft("Habaki", [(0.046, 0.0175, 0.0062, -0.0005), (0.07, 0.0168, 0.0058, -0.0005), (0.074, 0.0162, 0.0052, -0.0005)], seg=24, cap0=False)
    assign(hab, metal)
    subdivide(hab, 1)
    gemm = material(rid + "_gema", base=T["glow"], metal=0.1, rough=0.1, emis=T["glow"], strength=3.0)
    # adornos por rareza (curvas lisas, nada de piezas sueltas)
    if ti >= 2:
        for sy in (-1, 1): # gema engastada en cada cara de la guarda
            gm = loft("Gema", [(0, 0.0001, 0.0001), (0.003, 0.007, 0.007), (0.006, 0.0075, 0.0075), (0.009, 0.004, 0.004)], seg=20)
            gm.rotation_euler = (sy * -math.pi / 2, 0, 0)
            gm.location = (-R * 0.55, sy * 0.0045, 0.04)
            assign(gm, gemm)
            subdivide(gm, 1)
    if ti >= 3: # alas: volutas doradas que suben por el lomo y bajan hacia la empuñadura
        sc = 1.0 if ti == 3 else 1.25
        up = [(-0.035, 0, 0.045), (-0.05 * sc, 0, 0.06), (-0.052 * sc, 0, 0.09 * sc), (-0.038, 0, 0.12 * sc), (-0.026, 0, 0.13 * sc), (-0.03, 0, 0.115 * sc)]
        down = [(0.035, 0, 0.038), (0.052 * sc, 0, 0.03), (0.058 * sc, 0, 0.005), (0.048 * sc, 0, -0.02), (0.04, 0, -0.022)]
        curl = [(-0.03, 0, 0.05), (-0.04 * sc, 0, 0.07), (-0.036 * sc, 0, 0.088 * sc), (-0.027, 0, 0.09 * sc)]
        for nm, pts, bv in (("AlaArriba", up, 0.0085), ("AlaAbajo", down, 0.0075), ("Voluta", curl, 0.005)):
            o = curve_obj(nm, pts, bv * sc, res=14, taper=(1.0, 0.12), flat=0.38) # placa curva aplanada
            assign(o, metal)
    if ti == 5: # cuernos negros que abrazan la hoja
        for sx in (-1, 1):
            pts = [(sx * 0.04, 0, 0.042), (sx * 0.066, 0, 0.065), (sx * 0.058, 0, 0.105), (sx * 0.03, 0, 0.14)]
            o = curve_obj("Cuerno", pts, 0.009, res=14, taper=(1.0, 0.03), flat=0.45)
            assign(o, metal)
    if ti >= 2: # cordón con borla colgando del pomo
        cord = curve_obj("Cordon", [(0, 0, -hl - 0.012), (0.006, 0.002, -hl - 0.04), (0.014, 0.0, -hl - 0.07), (0.016, -0.002, -hl - 0.09)], 0.0022, res=10, taper=(1, 1))
        cm = material(rid + "_cordon", base=T["wrap2"], rough=0.7)
        assign(cord, cm)
        bz = -hl - 0.092
        bead = loft("Cuenta", [(bz, 0.0001, 0.0001, 0.016), (bz - 0.004, 0.006, 0.006, 0.016), (bz - 0.01, 0.006, 0.006, 0.016), (bz - 0.014, 0.0001, 0.0001, 0.016)], seg=16)
        assign(bead, metal)
        subdivide(bead, 1)
        tz = bz - 0.012
        tas = loft("Borla", [(tz, 0.004, 0.004, 0.016), (tz - 0.01, 0.006, 0.006, 0.016), (tz - 0.05, 0.013, 0.013, 0.016), (tz - 0.062, 0.0135, 0.0135, 0.016)], seg=24, cap0=False)
        assign(tas, material(rid + "_borla", base_img=save_img(rid + "_borla", tassel_tex(T)), rough=0.85,
                             emis=T["glow"], strength=0.25 if ti >= 3 else 0.0))
    return rid


# ------------------------------------------------------------------ resto de armas
def plate_obj(name, outline, thick, bevel=0.0015, taper_x=None):
    """Placa lisa con canto redondeado a partir de un contorno (x, z) en el plano de la hoja; grosor en Y.
    taper_x=(x0, x1): adelgaza hacia el filo a partir de |x| = x0 hasta |x| = x1 (hojas de hacha)."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "2D"
    cu.fill_mode = "BOTH"
    cu.extrude = thick / 2
    cu.bevel_depth = bevel
    cu.bevel_resolution = 3
    cu.resolution_u = 4
    sp = cu.splines.new("POLY")
    sp.points.add(len(outline) - 1)
    for i, (x, z) in enumerate(outline):
        sp.points[i].co = (x, z, 0, 1)
    sp.use_cyclic_u = True
    ob = bpy.data.objects.new(name + "_c", cu)
    bpy.context.scene.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob, do_unlink=True)
    for v in me.vertices: # del plano XY de la curva al plano XZ de la hoja
        x, y, z = v.co
        f = 1.0
        if taper_x:
            f = 1 - 0.85 * min(1, max(0, (abs(x) - taper_x[0]) / (taper_x[1] - taper_x[0])))
        v.co = (x, z * f, y)
    # UV plano (x, z)
    xs = [v.co.x for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    x0, x1, z0, z1 = min(xs), max(xs), min(zs), max(zs)
    uv = me.uv_layers.new(name="UV")
    for poly in me.polygons:
        poly.use_smooth = True
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = ((co.x - x0) / max(1e-6, x1 - x0), (co.z - z0) / max(1e-6, z1 - z0))
    mo = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(mo)
    return mo


def straight_blade(name, L, z0, w0, th0, tip=0.22, waist=0.0):
    """Hoja recta de doble filo con sección de rombo biselado; u = 0 centro → 1 filo."""
    N = 48
    verts, faces, uvs = [], [], []
    for i in range(N):
        t = i / (N - 1)
        z = z0 + t * L
        w = w0 * (1 - 0.25 * t) * (1 - waist * math.sin(math.pi * t))
        s = max(0.0, (t - (1 - tip)) / tip)
        m = (1 - s ** 1.6) if i < N - 1 else 0.0
        w *= max(m, 0.0)
        th = th0 * (1 - 0.4 * t) * max(m, 0.15)
        w = max(w, 1e-4)
        ring = [(w, 0), (w * 0.62, th * 0.32), (0, th * 0.5), (-w * 0.62, th * 0.32), (-w, 0), (-w * 0.62, -th * 0.32), (0, -th * 0.5), (w * 0.62, -th * 0.32)]
        us = [1, 0.62, 0, 0.62, 1, 0.62, 0, 0.62]
        for (x, y), uu in zip(ring, us):
            verts.append((x, y, z))
            uvs.append((uu, t))
    R = 8
    for i in range(N - 1):
        for k in range(R):
            a = i * R + k
            b = i * R + (k + 1) % R
            faces.append((a, b, b + R, a + R))
    faces.append(tuple(range(R - 1, -1, -1)))
    return mesh_obj(name, verts, faces, uvs)


def grip(rid, T, ti, z_bot, z_top, rx, ry=None, seg=24):
    ry = ry or rx
    secs, vv = [], []
    for i in range(11):
        t = i / 10
        bul = 1 + 0.06 * math.sin(math.pi * t)
        secs.append((z_bot + t * (z_top - z_bot), rx * bul, ry * bul))
        vv.append(t * (z_top - z_bot) / 0.235)
    o = loft("Empunadura", secs, seg=seg, cap0=False, cap1=False, uv_v=vv)
    assign(o, material(rid + "_puno", base_img=save_img(rid + "_puno", wrap_tex(T, ti)), rough=0.8))
    return o


def pommel(z, r, metal, gemm=None):
    o = loft("Pomo", [(z - r * 1.3, 0.0001, 0.0001), (z - r * 1.1, r * 0.7, r * 0.7), (z - r * 0.5, r, r), (z + r * 0.2, r * 0.85, r * 0.85), (z + r * 0.5, r * 0.5, r * 0.5)], seg=24)
    assign(o, metal)
    subdivide(o, 1)
    if gemm is not None:
        for sy in (-1, 1):
            gm = loft("GemaPomo", [(0, 0.0001, 0.0001), (0.002, r * 0.5, r * 0.5), (0.004, r * 0.45, r * 0.45), (0.006, 0.0001, 0.0001)], seg=16)
            gm.rotation_euler = (sy * -math.pi / 2, 0, 0)
            gm.location = (0, sy * r * 0.85, z - r * 0.45)
            assign(gm, gemm)
    return o


def crossguard(ti, half, z, metal, gemm, h=0.016):
    """Gavilanes por rareza: barra lisa → puntas curvadas hacia la hoja → alas talladas → pinchos (mítica)."""
    up = [0.0, 0.12, 0.22, 0.32, 0.4, 0.3][ti] * half
    pts_top, pts_bot = [], []
    n = 24
    for i in range(n + 1):
        t = -1 + 2 * i / n
        c = up * abs(t) ** 2.2 # las puntas suben hacia la hoja
        hh = h * (1 - 0.45 * abs(t)) * (1.25 if abs(t) < 0.18 else 1.0)
        pts_top.append((t * half, z + c + hh / 2))
        pts_bot.append((t * half, z + c - hh / 2))
    outline = pts_top + pts_bot[::-1]
    o = plate_obj("Guarda", outline, 0.016 if ti < 4 else 0.018, bevel=0.003)
    assign(o, metal)
    # botón central (ricasso) donde se engasta la gema
    c = loft("GuardaCentro", [(z - h * 0.9, 0.012, 0.011), (z, 0.02, 0.013), (z + h * 1.2, 0.012, 0.011)], seg=24)
    assign(c, metal)
    subdivide(c, 1)
    if ti >= 2:
        for sy in (-1, 1):
            gm = loft("Gema", [(0, 0.0001, 0.0001), (0.003, 0.008, 0.008), (0.005, 0.0075, 0.0075), (0.008, 0.0001, 0.0001)], seg=20)
            gm.rotation_euler = (sy * -math.pi / 2, 0, 0)
            gm.location = (0, sy * 0.011, z)
            assign(gm, gemm)
            subdivide(gm, 1)
    if ti >= 3: # alas que abrazan la base de la hoja
        sc = 1.0 + 0.25 * (ti - 3)
        for sx in (-1, 1):
            pts = [(sx * 0.015, 0, z + 0.01), (sx * 0.05 * sc, 0, z + 0.03), (sx * 0.045 * sc, 0, z + 0.075 * sc), (sx * 0.022, 0, z + 0.1 * sc)]
            o2 = curve_obj("Ala", pts, 0.007 * sc, res=14, taper=(1.0, 0.1), flat=0.4)
            assign(o2, metal)
    if ti == 5:
        for sx in (-1, 1):
            pts = [(sx * half * 0.9, 0, z + up * 0.8), (sx * half * 1.15, 0, z + up * 1.2), (sx * half * 1.2, 0, z + up * 1.6)]
            o3 = curve_obj("Pincho", pts, 0.006, res=10, taper=(1.0, 0.02), flat=0.5)
            assign(o3, metal)


def tassel(rid, T, ti, at, metal):
    x0, z0 = at
    cord = curve_obj("Cordon", [(x0, 0, z0), (x0 + 0.006, 0.002, z0 - 0.03), (x0 + 0.014, 0, z0 - 0.06), (x0 + 0.016, -0.002, z0 - 0.08)], 0.0022, res=10, taper=(1, 1))
    assign(cord, material(rid + "_cordon", base=T["wrap2"], rough=0.7))
    bz = z0 - 0.082
    bead = loft("Cuenta", [(bz, 0.0001, 0.0001, x0 + 0.016), (bz - 0.004, 0.006, 0.006, x0 + 0.016), (bz - 0.01, 0.006, 0.006, x0 + 0.016), (bz - 0.014, 0.0001, 0.0001, x0 + 0.016)], seg=16)
    assign(bead, metal)
    subdivide(bead, 1)
    tz = bz - 0.012
    tas = loft("Borla", [(tz, 0.004, 0.004, x0 + 0.016), (tz - 0.01, 0.006, 0.006, x0 + 0.016), (tz - 0.05, 0.013, 0.013, x0 + 0.016), (tz - 0.062, 0.0135, 0.0135, x0 + 0.016)], seg=24, cap0=False)
    assign(tas, material(rid + "_borla", base_img=save_img(rid + "_borla", tassel_tex(T)), rough=0.85, emis=T["glow"], strength=0.25 if ti >= 3 else 0.0))


def blade_mat(rid, T, ti, seed):
    col, emi = blade_tex(T, ti, seed=seed)
    bimg = save_img(rid + "_hoja", col)
    eimg = save_img(rid + "_hoja_e", emi) if ti >= 1 else None
    return material(rid + "_hoja", base_img=bimg, metal=0.85 if ti < 5 else 0.6, rough=0.18, emis_img=eimg, strength=T["ge"])


def build_sword(base, ti):
    """espada (larga de doble filo), mandoble (a dos manos) y daga (dagas gemelas: hoja corta de katana)."""
    T = TIERS[ti]
    rid = base if ti == 0 else "%s_r%d" % (base, ti)
    metal = material(rid + "_metal", base=T["metal"], metal=1.0, rough=T["mr"])
    gemm = material(rid + "_gema", base=T["glow"], metal=0.1, rough=0.1, emis=T["glow"], strength=3.0)
    wmul = [1, 1, 1.05, 1.2, 1.25, 1.28][ti]
    if base == "daga":
        blade = katana_blade("Blade", L=0.28, z0=0.05, w0=0.026 * wmul, th0=0.007, sori=0.008, kissaki=0.24)
        assign(blade, blade_mat(rid, T, ti, 20 + ti))
        subdivide(blade, 1)
        grip(rid, T, ti, -0.1, 0.022, 0.0135, 0.011)
        f = loft("Fuchi", [(0.02, 0.0145, 0.012), (0.026, 0.0152, 0.0126), (0.03, 0.0148, 0.0122)], seg=24, cap0=False)
        assign(f, metal)
        R = 0.03
        ts = loft("Tsuba", [(0.029, R * 0.9, R * 0.75), (0.031, R, R * 0.85), (0.037, R, R * 0.85), (0.039, R * 0.9, R * 0.75)], seg=72, profile=guard_profile(ti))
        assign(ts, metal)
        subdivide(ts, 1)
        k = loft("Kashira", [(-0.112, 0.008, 0.007), (-0.108, 0.0135, 0.011), (-0.098, 0.0145, 0.012)], seg=24, cap1=False)
        assign(k, metal)
        subdivide(k, 1)
        hab = loft("Habaki", [(0.039, 0.015, 0.0055, -0.0005), (0.056, 0.0145, 0.0052, -0.0005)], seg=20, cap0=False)
        assign(hab, metal)
        if ti >= 3:
            for sx in (-1, 1):
                pts = [(sx * 0.024, 0, 0.036), (sx * 0.036, 0, 0.05), (sx * 0.03, 0, 0.075), (sx * 0.018, 0, 0.085)]
                o = curve_obj("Ala", pts, 0.0055, res=12, taper=(1.0, 0.1), flat=0.4)
                assign(o, metal)
        if ti >= 2:
            tassel(rid, T, ti, (0, -0.112), metal)
        return rid
    big = base == "mandoble"
    L, w0, hl = (1.02, 0.036, 0.27) if big else (0.7, 0.026, 0.17)
    blade = straight_blade("Blade", L, 0.05, w0 * wmul, 0.011 if big else 0.009, tip=0.16 if big else 0.2, waist=0.06)
    assign(blade, blade_mat(rid, T, ti, 30 + ti + (10 if big else 0)))
    subdivide(blade, 1)
    grip(rid, T, ti, -hl + 0.02, 0.026, 0.016 if big else 0.0145, 0.014 if big else 0.0125)
    crossguard(ti, 0.12 if big else 0.08, 0.036, metal, gemm, h=0.02 if big else 0.016)
    pommel(-hl + 0.01, 0.026 if big else 0.02, metal, gemm if ti >= 2 else None)
    if ti >= 2:
        tassel(rid, T, ti, (0, -hl - 0.025), metal)
    return rid


def build_pole(base, ti):
    """hacha (de guerra a dos filos, astil largo) y lanza (astil largo con hoja de hoja de sauce)."""
    T = TIERS[ti]
    rid = base if ti == 0 else "%s_r%d" % (base, ti)
    metal = material(rid + "_metal", base=T["metal"], metal=1.0, rough=T["mr"])
    gemm = material(rid + "_gema", base=T["glow"], metal=0.1, rough=0.1, emis=T["glow"], strength=3.0)
    wood_c = [hx("#5a3a24"), hx("#3e2a1c"), hx("#1e2a4a"), hx("#2a1648"), hx("#f0e8d8"), hx("#140a0c")][ti]
    wood = material(rid + "_astil", base=wood_c, rough=0.5 if ti >= 2 else 0.7, metal=0.0)
    if base == "hacha":
        z0, z1 = -0.27, 0.74
    else:
        z0, z1 = -0.36, 0.98
    shaft = loft("Astil", [(z0, 0.015, 0.015), (z0 + 0.02, 0.0165, 0.0165), (z1 - 0.02, 0.0145, 0.0145), (z1, 0.0135, 0.0135)], seg=20)
    assign(shaft, wood)
    grip(rid, T, ti, -0.2, 0.08, 0.0185, 0.0185)
    # contera y anillas de metal
    for zz, r in ((z0 + 0.012, 0.019), (-0.205, 0.0205), (0.085, 0.0205), (z1 - 0.02, 0.019)):
        ring = loft("Anilla", [(zz - 0.008, r * 0.92, r * 0.92), (zz - 0.004, r, r), (zz + 0.004, r, r), (zz + 0.008, r * 0.92, r * 0.92)], seg=24)
        assign(ring, metal)
        subdivide(ring, 1)
    bm = blade_mat(rid, T, ti, 50 + ti + (10 if base == "lanza" else 0))
    sc = [1, 1.0, 1.06, 1.14, 1.2, 1.25][ti]
    if base == "hacha":
        zc = 0.6
        for sx in (-1, 1): # dos hojas en media luna, finas hacia el filo
            out = []
            n = 24
            xe, ze, zn = 0.15 * sc, 0.14 * sc, 0.032 # filo (x), media altura de las puntas, media altura del cuello
            for i in range(n + 1): # cuello → punta de arriba: curva cóncava
                s = i / n
                out.append((sx * (0.022 + (xe - 0.022) * s), zc + zn + (ze - zn) * s ** 2.4))
            for i in range(1, n): # filo en media luna, de la punta de arriba a la de abajo
                a = 1 - 2 * i / n
                out.append((sx * (xe + 0.045 * sc * (1 - a * a)), zc + ze * a))
            for i in range(n + 1): # punta de abajo → cuello
                s = 1 - i / n
                out.append((sx * (0.022 + (xe - 0.022) * s), zc - zn - (ze - zn) * s ** 2.4))
            o = plate_obj("Blade", out if sx > 0 else out[::-1], 0.014, bevel=0.002, taper_x=(0.06, 0.16 * sc))
            assign(o, bm)
        head = loft("Cabeza", [(zc - 0.08, 0.022, 0.02), (zc - 0.06, 0.026, 0.024), (zc + 0.06, 0.026, 0.024), (zc + 0.08, 0.022, 0.02)], seg=24)
        assign(head, metal)
        subdivide(head, 1)
        spike = straight_blade("Punta", 0.12, z1, 0.016 * sc, 0.012, tip=0.6)
        assign(spike, bm)
        if ti >= 2:
            for sy in (-1, 1):
                gm = loft("Gema", [(0, 0.0001, 0.0001), (0.003, 0.01, 0.01), (0.005, 0.009, 0.009), (0.008, 0.0001, 0.0001)], seg=20)
                gm.rotation_euler = (sy * -math.pi / 2, 0, 0)
                gm.location = (0, sy * 0.024, zc)
                assign(gm, gemm)
                subdivide(gm, 1)
        if ti >= 3:
            for sx in (-1, 1):
                pts = [(sx * 0.02, 0, zc + 0.07), (sx * 0.06, 0, zc + 0.12), (sx * 0.05, 0, zc + 0.17 * sc), (sx * 0.02, 0, zc + 0.19 * sc)]
                o2 = curve_obj("Voluta", pts, 0.008, res=12, taper=(1, 0.1), flat=0.4)
                assign(o2, metal)
    else:
        blade = straight_blade("Blade", 0.3 * sc, z1 + 0.02, 0.03 * sc, 0.012, tip=0.55, waist=-0.15)
        assign(blade, bm)
        subdivide(blade, 1)
        coll = loft("Collar", [(z1 - 0.04, 0.016, 0.016), (z1 - 0.01, 0.022, 0.02), (z1 + 0.025, 0.018, 0.012)], seg=24)
        assign(coll, metal)
        subdivide(coll, 1)
        if ti >= 1: # alas bajo la punta
            for sx in (-1, 1):
                pts = [(sx * 0.015, 0, z1 + 0.005), (sx * 0.05 * sc, 0, z1 + 0.0), (sx * 0.07 * sc, 0, z1 + 0.035 * sc), (sx * 0.06 * sc, 0, z1 + 0.07 * sc)]
                o2 = curve_obj("Ala", pts, (0.006 if ti < 3 else 0.009) * sc, res=12, taper=(1, 0.08), flat=0.4)
                assign(o2, metal)
        if ti >= 2:
            for sy in (-1, 1):
                gm = loft("Gema", [(0, 0.0001, 0.0001), (0.003, 0.008, 0.008), (0.005, 0.0075, 0.0075), (0.008, 0.0001, 0.0001)], seg=20)
                gm.rotation_euler = (sy * -math.pi / 2, 0, 0)
                gm.location = (0, sy * 0.018, z1 + 0.005)
                assign(gm, gemm)
            tassel(rid, T, ti, (0.0, z1 - 0.045), metal)
    return rid


def export(rid):
    bpy.ops.object.select_all(action="SELECT")
    path = os.path.join(OUT, rid + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
    print("ARMA", path)


for base in ONLY:
    for ti in range(6):
        clear()
        if base == "katana":
            rid = build_katana(ti)
        elif base in ("espada", "mandoble", "daga"):
            rid = build_sword(base, ti)
        elif base in ("hacha", "lanza"):
            rid = build_pole(base, ti)
        else:
            continue
        export(rid)
print("HECHO")
