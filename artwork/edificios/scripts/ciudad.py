# Ciudades de los clanes (planta 2): monta una ciudad entera con el kit de japones.py y piezas nuevas
# (casas-tienda machiya, puestos con toldo, terrazas de piedra, escalinatas, canales, torres altas,
# colgaduras, árboles). Cada clan tiene su propio trazado y su propia semilla, para que no parezcan
# la misma ciudad pintada de otro color.
# Uso (desde la raíz del repositorio):
#   blender -b --python artwork/edificios/scripts/ciudad.py -- norte artwork/edificios/capturas
#   (clan: norte | oeste | este | todos)
import bpy, bmesh, math, os, sys, random
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import japones as J
from japones import caja, cilindro, esfera, viga, malla

# ------------------------------------------------------------------ materiales que solo usa la ciudad
def mats_ciudad(M):
    M.interior = J.mat("interior", (0.30, 0.15, 0.06), 0.9, "liso", 0.8)  # tiendas iluminadas por dentro
    M.hierba = J.mat("hierba", (0.16, 0.20, 0.11), 0.95)
    M.corteza = J.mat_foto("corteza", "Wood049", (0.06, 0.045, 0.035), 1.0)
    M.copa = {"sakura": J.mat("copa_sakura", (0.78, 0.55, 0.72), 0.8, "liso", 0.08),
              "pino": J.mat("copa_pino", (0.03, 0.08, 0.04), 0.9),
              "momiji": J.mat("copa_momiji", (0.55, 0.07, 0.03), 0.8),
              "ginkgo": J.mat("copa_ginkgo", (0.70, 0.50, 0.08), 0.8)}
    M.genero = [J.mat("genero_%d" % i, c, 0.7) for i, c in enumerate(
        [(0.6, 0.25, 0.05), (0.15, 0.3, 0.08), (0.5, 0.42, 0.25), (0.35, 0.05, 0.05), (0.1, 0.15, 0.35)])]


# ------------------------------------------------------------------ piezas nuevas
def chochin(M, x, y, z, r=0.2, con_luz=False):
    """Farol de papel colgado; con_luz añade una luz de verdad (pocas, para no saturar el render)."""
    out = [cilindro("chochin", r, r * 2.1, (x, y, z), M.luz, 12)]
    for dz in (-r * 1.1, r * 1.1):
        out.append(cilindro("aro", r * 0.7, 0.05, (x, y, z + dz), M.metal, 10))
    if con_luz:
        J.luz(x, y, z, 260)
    return out


def machiya(M, w=7.0, d=9.0, pisos=2, tipo="tienda", sem=0):
    """Casa-tienda de ciudad (machiya). Frente hacia -Y. tipo: tienda (abierta, con mostrador y noren),
    casa (celosía de listones koshi) o kura (almacén de yeso blanco con zócalo oscuro). Cerrada por dentro."""
    rg = random.Random(sem)
    out = [J.zocalo(M, 0, 0, w + 0.2, d + 0.2, 0.3)]
    zb, h1 = 0.3, 3.0
    z1 = zb + h1
    yf = -d / 2 + 0.1  # cara de delante del cuerpo
    kura = tipo == "kura"
    # como en las ciudades de verdad, casi todas las casas son de tablas oscuras; solo los almacenes van de yeso
    pared = M.yeso if kura or rg.random() < 0.25 else M.madera
    out.append(caja("cuerpo", (w - 0.2, d - 0.2, h1), (0, 0, zb + h1 / 2), pared))
    if kura:  # zócalo de tablas oscuras y ventanitas con contraventana
        out.append(caja("zocalo_kura", (w - 0.1, d - 0.1, 1.4), (0, 0, zb + 0.7), M.laca if rg.random() < 0.5 else M.madera))
        out.append(caja("ventana", (0.8, 0.12, 0.7), (rg.uniform(-1, 1), yf - 0.05, z1 - 0.9), M.madera))
    else:
        nx = max(2, round(w / 1.8))
        for k in range(nx + 1):
            out.append(caja("poste", (0.2, 0.2, h1), (-w / 2 + 0.1 + (w - 0.2) * k / nx, yf, zb + h1 / 2), M.acento))
        out.append(caja("viga", (w, 0.25, 0.3), (0, yf, z1 - 0.15), M.madera))
        if tipo == "tienda":
            a = min(w - 1.8, 4.2)
            out.append(caja("hueco", (a, 0.04, 2.3), (0, yf - 0.03, zb + 1.15), M.interior))
            out.append(caja("mostrador", (a, 0.55, 0.75), (0, yf - 0.35, zb + 0.38), M.madera))
            for k in range(int(a / 0.6)):
                g = rg.choice(M.genero)
                x = -a / 2 + 0.3 + k * 0.6
                if rg.random() < 0.5:
                    out.append(cilindro("cesta", 0.22, 0.18, (x, yf - 0.35, zb + 0.84), M.cuerda, 10, r2=0.27))
                    out.append(esfera("genero", 0.18, (x, yf - 0.35, zb + 0.95), g, (1, 1, 0.6), 8))
                else:
                    out.append(caja("genero", (0.45, 0.4, rg.uniform(0.15, 0.4)), (x, yf - 0.35, zb + 0.9), g))
            nor = rg.choice([M.tela, M.tela, M.blanco, M.morado])
            n = 4
            for k in range(n):  # noren: tiras de tela sobre la entrada
                out.append(caja("noren", (a / n - 0.05, 0.02, 0.75), (-a / 2 + (k + 0.5) * a / n, yf - 0.12, zb + 1.95), nor))
        else:  # casa: celosía de listones verticales (koshi) delante de la pared
            n = int((w - 0.5) / 0.13)
            for k in range(n):
                out.append(caja("koshi", (0.05, 0.06, 2.1), (-w / 2 + 0.3 + k * 0.13, yf - 0.06, zb + 1.2), M.acento))
            out.append(caja("puerta", (1.0, 0.05, 2.2), (w / 2 - 1.0, yf - 0.1, zb + 1.1), M.madera))
        if rg.random() < 0.6:  # cartel vertical (kanban)
            sx = rg.choice((-1, 1)) * (w / 2 - 0.35)
            out.append(caja("kanban", (0.42, 0.07, 1.3), (sx, yf - 0.35, zb + 1.7), M.madera))
            out.append(caja("kanban_papel", (0.32, 0.01, 1.1), (sx, yf - 0.39, zb + 1.7), M.aviso))
    # alero de teja sobre el piso de abajo (hisashi)
    out.append(caja("hisashi", (w + 0.4, 1.4, 0.1), (0, yf - 0.55, z1 + 0.2), M.teja, (0.33, 0, 0)))
    out.append(caja("hisashi_borde", (w + 0.45, 0.14, 0.14), (0, yf - 1.2, z1 - 0.02), M.cumbre))
    if not kura:
        out += chochin(M, rg.choice((-1, 1)) * (w / 2 - 0.6), yf - 1.0, z1 - 0.45, 0.2, rg.random() < 0.3)
    ztop = z1 + 0.25
    if pisos == 2:
        h2 = 2.5
        z2 = z1 + 0.25
        out.append(caja("cuerpo2", (w - 0.2, d - 0.9, h2), (0, 0.35, z2 + h2 / 2), M.yeso if kura or rg.random() < 0.5 else pared))
        y2 = -d / 2 + 0.8
        if not kura:
            for sx in (-1, 1):
                out.append(caja("poste2", (0.18, 0.18, h2), (sx * (w / 2 - 0.1), y2, z2 + h2 / 2), M.acento))
            out += J.celosia(M, (-w * 0.32, y2 - 0.02), (w * 0.32, y2 - 0.02), z2 + 0.7, z2 + 1.9, 3, int(w * 1.3))
            if rg.random() < 0.35:  # balconcillo
                out += J.barandilla(M, (-w / 2 + 0.3, y2 - 0.5), (w / 2 - 0.3, y2 - 0.5), z2, 0.75, 0.6)
                out.append(caja("balcon", (w - 0.5, 0.55, 0.08), (0, y2 - 0.27, z2 - 0.02), M.suelo))
        else:
            out.append(caja("ventana2", (0.7, 0.12, 0.6), (0, y2 - 0.05, z2 + 1.4), M.madera))
        ztop = z2 + h2
    out += J.tejado(M, 0, 0.25 if pisos == 2 else 0, w / 2 + 0.45, (d - (0.9 if pisos == 2 else 0)) / 2 + 0.6, ztop,
                    min(2.0, d * 0.2), curva=0.22, comba=0.08, grosor=0.12, filas=8, n=14, irimoya=True, f=0.12)
    return out


def mercado(M, sem=0):
    """Puesto grande con toldo de tela clara sobre cuatro postes, mesas con género, cajas y faroles."""
    rg = random.Random(sem)
    W, D = rg.uniform(4.0, 5.5), rg.uniform(2.8, 3.6)
    out = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            h = 2.5 if sy < 0 else 3.0
            out.append(caja("poste", (0.12, 0.12, h), (sx * W / 2, sy * D / 2, h / 2), M.madera))
    toldo = M.blanco if rg.random() < 0.7 else M.tela
    out.append(viga("toldo", (0, D / 2 + 0.3, 3.05), (0, -D / 2 - 0.5, 2.45), W + 0.7, toldo, 0.04))
    out.append(caja("faldon_toldo", (W + 0.7, 0.02, 0.35), (0, -D / 2 - 0.5, 2.3), toldo))
    for k, y in enumerate((-D / 2 + 0.55, D / 2 - 0.6)):
        out.append(caja("mesa", (W - 0.4, 0.8, 0.08), (0, y, 0.85), M.suelo))
        for sx in (-1, 1):
            out.append(caja("pata", (0.08, 0.7, 0.8), (sx * (W / 2 - 0.4), y, 0.4), M.madera))
        x = -W / 2 + 0.6
        while x < W / 2 - 0.5:
            g = rg.choice(M.genero)
            if rg.random() < 0.5:
                out.append(cilindro("cesta", 0.2, 0.16, (x, y, 0.97), M.cuerda, 10, r2=0.25))
                out.append(esfera("genero", 0.16, (x, y, 1.07), g, (1, 1, 0.6), 8))
            else:
                out.append(caja("genero", (0.4, 0.5, rg.uniform(0.12, 0.35)), (x, y, 1.0), g))
            x += rg.uniform(0.45, 0.7)
    for k in range(rg.randint(2, 4)):
        out.append(caja("caja", (0.6, 0.5, 0.45), (rg.uniform(-W / 2, W / 2), D / 2 + 0.5, 0.23 + 0.45 * (k % 2)), M.madera))
    out += chochin(M, -W / 2 + 0.3, -D / 2 - 0.45, 2.0, 0.18, rg.random() < 0.5)
    out += chochin(M, W / 2 - 0.3, -D / 2 - 0.45, 2.0, 0.18)
    return out


def cajas(M, sem=0):
    """Montón de cajas, barriles y sacos para muelles, mercado y calles."""
    rg = random.Random(sem)
    out = []
    for k in range(rg.randint(3, 6)):
        x, y = rg.uniform(-1.2, 1.2), rg.uniform(-0.8, 0.8)
        r = rg.random()
        if r < 0.45:
            s = rg.uniform(0.5, 0.8)
            o = caja("caja", (s, s, s * 0.8), (x, y, s * 0.4), M.madera)
            o.rotation_euler.z = rg.uniform(-0.3, 0.3)
            out.append(o)
            if rg.random() < 0.4:
                out.append(caja("caja", (s * 0.8, s * 0.8, s * 0.6), (x, y, s * 0.8 + s * 0.3), M.madera))
        elif r < 0.75:
            out.append(cilindro("barril", 0.3, 0.75, (x, y, 0.375), M.madera, 14))
            out.append(cilindro("aro", 0.31, 0.05, (x, y, 0.6), M.hierro, 14))
        else:
            out.append(cilindro("saco", 0.26, 0.7, (x, y, 0.26), M.cuerda, 10, rot=(math.pi / 2, 0, rg.uniform(0, 3))))
    return out


def terraza(M, w=40, d=30, h=5, ex=(1.5, 1.5, 1.5, 1.5), suelo=None):
    """Terraza de piedra con talud (ishigaki) y suelo arriba: plataforma para subir barrios o el castillo."""
    out = J.ishigaki(M, 0, 0, w, d, h, *ex, niveles=6)
    out.append(caja("suelo_terraza", (w, d, 0.06), (0, 0, h + 0.03), suelo or M.tierra))
    return out


def escalinata(M, ancho=7.0, alto=4.0, huella=0.42):
    """Escalinata de piedra que sube hacia +Y desde y = 0 hasta alto, con pretiles y linternas de piedra."""
    n = max(4, round(alto / 0.18))
    paso = alto / n
    L = n * huella
    out = []
    for i in range(n):
        h = (i + 1) * paso
        out.append(caja("escalon", (ancho, huella + 0.02, h), (0, (i + 0.5) * huella, h / 2), M.piedra))
    for sx in (-1, 1):
        x = sx * (ancho / 2 + 0.35)
        out.append(viga("pretil", (x, -0.3, 0.45), (x, L, alto + 0.45), 0.7, M.piedra, 0.9))
        k = 0
        for t in (0.0, 0.5, 1.0):
            y, z = -0.3 + (L + 0.3) * t, alto * t + 0.9
            out.append(cilindro("fuste", 0.1, 0.8, (x, y, z + 0.4), M.piedra, 8))
            out.append(caja("linterna", (0.35, 0.35, 0.32), (x, y, z + 0.95), M.luz))
            out.append(cilindro("sombrero", 0.33, 0.18, (x, y, z + 1.2), M.piedra, 6, r2=0.05))
            if t != 0.5:
                J.luz(x, y, z + 0.95, 200)
    return out


def colgadura(M, h=6.0, w=2.2, vuelo=0.0, sem=1):
    """Estandarte grande colgado de una barra: cuelga desde z = 0 hacia abajo, a vuelo metros delante (-Y)
    de la pared. Con vuelo > 0 lleva dos ménsulas que lo sujetan a la pared."""
    y = -vuelo
    out = [cilindro("barra", 0.06, w + 0.5, (0, y, 0.0), M.acento, 10, rot=(0, math.pi / 2, 0))]
    for sx in (-1, 1):
        out.append(esfera("remate", 0.09, (sx * (w / 2 + 0.27), y, 0.0), M.hierro, seg=8))
        if vuelo > 0:
            out.append(viga("mensula", (sx * w * 0.42, 0.0, 0.0), (sx * w * 0.42, y, 0.0), 0.12, M.acento))
    out.append(J.tela_rasgada("colgadura", -w / 2, w / 2, -0.05, h, y - 0.02, M.tela, sem, 14, 12, 0.18, 0.04))
    for sx in (-1, 1):
        out.append(caja("franja", (0.05, 0.006, h * 0.72), (sx * w * 0.4, y - 0.035, -h * 0.4), M.mon))
    out += J.emblema(M, 0, y - 0.02, -h * 0.33, w * 0.36)
    out += J.emblema(M, 0, y - 0.02, -h * 0.33, w * 0.36, 1)
    return out


def torre_alta(M, sem=0):
    """Torre de vigía alta (unos 20 m): base de piedra y cuatro pisos que se estrechan, con ventanas de papel
    iluminadas, tejadillos en cada piso y un estandarte largo colgando del frente (-Y)."""
    rg = random.Random(sem)
    out = J.ishigaki(M, 0, 0, 8.0, 8.0, 5.0, 1.0, 1.0, 1.0, 1.0, 6)
    z = 5.0
    pisos = [(6.4, 3.4), (5.4, 3.1), (4.5, 2.9), (3.7, 2.7)]
    for i, (W, H) in enumerate(pisos):
        out.append(caja("cuerpo", (W, W, H), (0, 0, z + H / 2), M.yeso))
        for sx in (-1, 1):
            for sy in (-1, 1):
                out.append(caja("poste", (0.22, 0.22, H), (sx * W / 2, sy * W / 2, z + H / 2), M.acento))
        out.append(caja("faja", (W + 0.1, W + 0.1, 0.3), (0, 0, z + H - 0.15), M.madera))
        a = W * 0.32
        for p0, p1 in (((-a, -W / 2), (a, -W / 2)), ((a, W / 2), (-a, W / 2)), ((W / 2, -a), (W / 2, a)), ((-W / 2, a), (-W / 2, -a))):
            out += J.celosia(M, p0, p1, z + 0.9, z + H - 0.6, 2, 4, 0.02)
        zt = z + H
        if i < len(pisos) - 1:
            out += J.tejado(M, 0, 0, W / 2 + 0.9, W / 2 + 0.9, zt, 1.0, curva=0.4, comba=0.15, grosor=0.12, filas=6, n=12, irimoya=False)
            z = zt + 0.5
        else:
            out += J.tejado(M, 0, 0, W / 2 + 1.1, W / 2 + 1.1, zt, 2.2, curva=0.6, comba=0.2, grosor=0.12, filas=8, n=14)
            out.append(cilindro("sorin", 0.08, 1.6, (0, 0, zt + 3.0), M.hierro, 8, r2=0.02))
    # estandarte largo delante de los pisos de en medio
    W0 = pisos[1][0]
    zc = 5.0 + pisos[0][1] + 0.5 + pisos[1][1] + 0.5 + pisos[2][1] - 0.3
    for o in colgadura(M, 5.5, 2.0, 0.0, sem + 5):
        o.location.y -= W0 / 2 + 0.95
        o.location.z += zc
        out.append(o)
    return out


def arbol(M, tipo="sakura", sem=0):
    """Árbol: tronco torcido, ramas y copas. tipo: sakura (cerezo), pino (copas planas en pisos), momiji (arce
    rojo) o ginkgo. Cada semilla da un árbol distinto."""
    rg = random.Random(sem)
    copa = M.copa[tipo]
    out = []
    H = rg.uniform(4.5, 6.5) if tipo != "pino" else rg.uniform(6, 9)
    pts = [Vector((0, 0, 0))]
    for k in range(1, 5):
        p = pts[-1] + Vector((rg.uniform(-0.5, 0.5), rg.uniform(-0.5, 0.5), H / 4))
        pts.append(p)
    for k, (a, b) in enumerate(zip(pts, pts[1:])):
        out.append(viga("tronco", a, b, 0.42 - k * 0.07, M.corteza))
    nr = rg.randint(4, 6)
    for k in range(nr):
        base = pts[rg.randint(2, 3)]
        ang = k / nr * math.tau + rg.uniform(-0.4, 0.4)
        L = rg.uniform(1.6, 3.0)
        fin = base + Vector((math.cos(ang) * L, math.sin(ang) * L, rg.uniform(0.3, 1.4)))
        out.append(viga("rama", base, fin, 0.14, M.corteza))
        if tipo == "pino":
            out.append(esfera("copa", 1.0, fin + Vector((0, 0, 0.2)), copa, (rg.uniform(1.4, 1.9), rg.uniform(1.2, 1.6), 0.45), 10))
        else:
            for j in range(3):
                c = fin + Vector((rg.uniform(-0.7, 0.7), rg.uniform(-0.7, 0.7), rg.uniform(-0.2, 0.6)))
                out.append(esfera("copa", rg.uniform(0.9, 1.4), c, copa, (1, 1, 0.75), 10))
    top = pts[-1]
    if tipo == "pino":
        out.append(esfera("copa", 1.0, top + Vector((0, 0, 0.3)), copa, (1.6, 1.4, 0.5), 10))
    else:
        for j in range(3):
            out.append(esfera("copa", rg.uniform(1.3, 1.8), top + Vector((rg.uniform(-0.8, 0.8), rg.uniform(-0.8, 0.8), rg.uniform(0, 0.8))), copa, (1, 1, 0.8), 10))
    return out


PIEZAS = dict(J.EDIFICIOS, machiya=machiya, mercado=mercado, cajas=cajas, terraza=terraza, escalinata=escalinata,
              colgadura=colgadura, torre_alta=torre_alta, arbol=arbol)

# ------------------------------------------------------------------ suelo con canales
def suelo(M, aguas, losas, ciudad, ext=170, celda=2.0):
    """Suelo de celdas de 2 m: hierba fuera, tierra dentro de la ciudad y losas de piedra en plazas y muelles.
    Donde hay agua (rectángulos alineados a la rejilla) queda un canal hundido con muros de piedra."""
    def dentro(x, y, rs):
        return any(r[0] <= x <= r[2] and r[1] <= y <= r[3] for r in rs)
    n = int(2 * ext / celda)
    agua = set()
    for i in range(n):
        for j in range(n):
            x, y = -ext + (i + 0.5) * celda, -ext + (j + 0.5) * celda
            if dentro(x, y, aguas):
                agua.add((i, j))
    me = bpy.data.meshes.new("suelo")
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    vs = {}

    def v(i, j):
        if (i, j) not in vs:
            vs[(i, j)] = bm.verts.new((-ext + i * celda, -ext + j * celda, 0))
        return vs[(i, j)]
    for i in range(n):
        for j in range(n):
            if (i, j) in agua:
                continue
            x, y = -ext + (i + 0.5) * celda, -ext + (j + 0.5) * celda
            f = bm.faces.new((v(i, j), v(i + 1, j), v(i + 1, j + 1), v(i, j + 1)))
            f.material_index = 2 if dentro(x, y, losas) else (1 if dentro(x, y, ciudad) else 0)
            for l in f.loops:
                l[uvl].uv = (l.vert.co.x / 4.0, l.vert.co.y / 4.0)
    bm.to_mesh(me)
    bm.free()
    for m in (M.hierba, M.tierra, M.piedra):
        me.materials.append(m)
    o = bpy.data.objects.new("suelo", me)
    J._link(o)
    out = [o]
    for (x0, y0, x1, y1) in aguas:
        out.append(caja("agua", (x1 - x0, y1 - y0, 0.05), ((x0 + x1) / 2, (y0 + y1) / 2, -0.9), M.agua))
        out.append(caja("lecho", (x1 - x0, y1 - y0, 0.2), ((x0 + x1) / 2, (y0 + y1) / 2, -1.9), M.tierra))
    for (i, j) in agua:  # muros del canal solo donde el agua toca tierra
        x0, y0 = -ext + i * celda, -ext + j * celda
        for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if (i + di, j + dj) in agua:
                continue
            if di:
                x = x0 + (celda if di > 0 else 0) - di * 0.2
                out.append(caja("muro_canal", (0.4, celda, 2.05), (x, y0 + celda / 2, -0.88), M.piedra))
            else:
                y = y0 + (celda if dj > 0 else 0) - dj * 0.2
                out.append(caja("muro_canal", (celda, 0.4, 2.05), (x0 + celda / 2, y, -0.88), M.piedra))
    for o in out[1:]:
        J.uv_metros(o)
    return out


# ------------------------------------------------------------------ ayudas para el trazado
ROT = {"-Y": 0, "+X": 90, "+Y": 180, "-X": -90}


class Plan:
    def __init__(s, clan, sem):
        s.clan = clan
        s.rg = random.Random(sem)
        s.sitios = []  # (pieza, x, y, giro, z, kw)
        s.aguas, s.losas, s.ciudad = [], [], []
        s.camaras = {}

    # radio aproximado que ocupa cada pieza, para que los árboles no caigan encima
    RADIO = {"santuario": 8, "casa": 8, "torre_alta": 6, "mercado": 3.5, "puesto": 3, "pozo": 2, "torii": 3,
             "yagura": 4, "tablon": 2, "carro": 3, "estandarte": 1.5, "toro": 1, "farol": 1, "cajas": 2}

    def pon(s, n, x, y, rot=0, z=0.0, **kw):
        s.sitios.append((n, x, y, rot, z, kw))
        if not hasattr(s, "ocupado"):
            s.ocupado = []
        r = max(kw.get("w", 0), kw.get("d", 0)) * 0.6 if n == "machiya" else s.RADIO.get(n, 0)
        if n == "escalinata":  # franja de la escalinata (sube hacia +Y local)
            L = round(kw.get("alto", 4) / 0.18) * 0.42
            a = math.radians(rot)
            for k in range(int(L // 3) + 1):
                t = min(L, k * 3.0)
                s.ocupado.append((x - math.sin(a) * t, y + math.cos(a) * t, kw.get("ancho", 7) / 2 + 1.5))
        elif r:
            s.ocupado.append((x, y, r))

    def libre(s, x, y, r=2.5):
        return all((x - a) ** 2 + (y - b) ** 2 > (r + c) ** 2 for a, b, c in getattr(s, "ocupado", []))

    def recinto_castillo(s, ox, oy, giro, z):
        """El recinto del castillo de japones.py (torre, murallas, puerta, torreones) girado y movido."""
        R = Matrix.Rotation(math.radians(giro), 2)
        for (n, x, y, rot) in J.LAYOUT:
            if n in ("castillo", "torre_esquina", "muralla_recta", "muralla_esquina", "muralla_puerta", "escalera_muralla"):
                p = R @ Vector((x, y - 80, ))
                s.pon(n, ox + p.x, oy + p.y, rot + giro, z)

    def fila(s, a, b, frente, z=0.0, p2=0.6, tipos=None, hueco=0.12, prof=(8.0, 11.0)):
        """Fila de machiya a lo largo del segmento a-b (en X o en Y), con la fachada hacia frente.
        Anchos, fondos, pisos y tipos salen del generador del plan: dos filas nunca son iguales."""
        rg = s.rg
        enx = abs(b[0] - a[0]) > abs(b[1] - a[1])
        L = abs(b[0] - a[0]) if enx else abs(b[1] - a[1])
        sg = 1 if (b[0] - a[0] if enx else b[1] - a[1]) > 0 else -1
        nx, ny = {"-Y": (0, -1), "+Y": (0, 1), "+X": (1, 0), "-X": (-1, 0)}[frente]
        t = 0.0
        tipos = tipos or ["tienda", "tienda", "casa", "casa", "kura"]
        while True:
            w = rg.uniform(5.5, 9.5)
            if t + w > L:
                break
            d = rg.uniform(*prof)
            c = t + w / 2
            px = a[0] + (sg * c if enx else 0) - nx * d / 2
            py = a[1] + (0 if enx else sg * c) - ny * d / 2
            if rg.random() < 0.08:  # a veces un hueco con árbol o cajas en vez de casa
                if rg.random() < 0.5:
                    s.pon("arbol", px, py, 0, z, tipo=s.arboles[0], sem=rg.randint(0, 9999))
                else:
                    s.pon("cajas", px + nx * (d / 2 - 1.5), py + ny * (d / 2 - 1.5), rg.uniform(0, 360), z, sem=rg.randint(0, 9999))
            else:
                tp = rg.choice(tipos)
                s.pon("machiya", px, py, ROT[frente], z, w=w, d=d, pisos=2 if rg.random() < p2 else 1, tipo=tp, sem=rg.randint(0, 99999))
            t += w + (rg.uniform(2.0, 3.5) if rg.random() < hueco else rg.uniform(0.15, 0.5))

    def faroles(s, a, b, paso=10.0, z=0.0, rot=0):
        L = (Vector(b) - Vector(a)).length
        for k in range(int(L // paso) + 1):
            p = Vector(a).lerp(Vector(b), k / max(1, int(L // paso)))
            s.pon("farol", p.x, p.y, rot, z)

    def pon_libre(s, n, rect, giros=(0,), z=0.0, r=3.0, **kw):
        """Pone la pieza n en un sitio libre al azar dentro de rect (puestos y cajas de las plazas)."""
        for intento in range(30):
            x, y = s.rg.uniform(rect[0], rect[2]), s.rg.uniform(rect[1], rect[3])
            if s.libre(x, y, r):
                s.pon(n, x, y, s.rg.choice(giros), z, **kw)
                return

    def arboles_en(s, rect, n, z=0.0, tipos=None):
        """n árboles al azar dentro de rect, sin pisar edificios ni otros árboles (lo intenta varias veces)."""
        for k in range(n):
            for intento in range(25):
                x, y = s.rg.uniform(rect[0], rect[2]), s.rg.uniform(rect[1], rect[3])
                if s.libre(x, y):
                    s.pon("arbol", x, y, 0, z, tipo=s.rg.choice(tipos or s.arboles), sem=s.rg.randint(0, 99999))
                    s.ocupado.append((x, y, 2.0))
                    break


# ------------------------------------------------------------------ trazados de cada clan
def plan_norte():
    """Norte: el castillo arriba del todo, sobre dos terrazas, al norte. Una escalinata recta sube desde la plaza
    del mercado, pasando por dos torii. Al sur de la plaza, un canal de este a oeste con tres puentes, y detrás
    la ciudad baja: calle mayor, calle del canal y una calle travesera. Cerezos y pinos."""
    P = Plan("norte", 4101)
    P.arboles = ["sakura", "pino"]
    ZC, ZM = 14.0, 6.0  # alturas de la terraza del castillo y de la de en medio
    LC, LM = round((ZC - ZM) / 0.18) * 0.42, round(ZM / 0.18) * 0.42  # largo de cada escalinata
    # castillo en lo alto, sobre un gran muro de piedra
    P.pon("terraza", 0, 100, 0, 0, w=84, d=66, h=ZC, ex=(3.5, 3.5, 3.5, 3.5))
    P.recinto_castillo(0, 100, 0, ZC)
    P.arboles_en((-40, 72, -36, 128), 4, ZC, ["sakura", "pino"])
    P.arboles_en((36, 72, 40, 128), 4, ZC, ["sakura", "pino"])
    for x in (-32, -20, 20, 32):  # colgaduras grandes en el borde de la terraza, a los lados de la escalinata
        P.pon("colgadura", x, 67, 0, ZC, h=8.0, w=2.8, vuelo=4.2, sem=x + 100)
    # terraza de en medio: santuario, casas de samuráis, torres y cerezos
    P.pon("terraza", 0, 54, 0, 0, w=150, d=26, h=ZM, ex=(2.0, 2.0, 2.0, 2.0))
    P.pon("escalinata", 0, 67 - LC, 0, ZM, ancho=9, alto=ZC - ZM)
    P.pon("torii", 0, 67 - LC - 2.5, 0, ZM)
    for sx in (-1, 1):
        P.pon("estandarte", sx * 8, 67 - LC - 2, 0, ZM)
        P.pon("torre_alta", sx * 64, 56, 0, ZM, sem=7 + sx)
        P.pon("colgadura", sx * 24, 41, 0, ZM, h=4.5, w=1.8, vuelo=2.6, sem=sx + 31)
    P.pon("santuario", -38, 56, 0, ZM)
    P.pon("toro", -43, 49, 0, ZM)
    P.pon("toro", -33, 49, 0, ZM)
    P.pon("casa", 36, 57, 0, ZM)
    P.fila((12, 50), (26, 50), "-Y", ZM, 0.3, ["casa"], prof=(7, 8))
    P.fila((-12, 50), (-26, 50), "-Y", ZM, 0.3, ["casa"], prof=(7, 8))
    P.arboles_en((-58, 60, -14, 65), 6, ZM, ["sakura"])
    P.arboles_en((14, 60, 56, 65), 6, ZM, ["sakura", "pino"])
    # escalinata de abajo y plaza del mercado
    yb = 41 - 2.0 - LM  # pie de la escalinata (delante del talud)
    P.pon("escalinata", 0, yb + 2.0, 0, 0, ancho=9, alto=ZM)
    P.pon("torii", 0, yb - 0.5, 0, 0)
    for sx in (-1, 1):
        P.pon("estandarte", sx * 8, yb, 0, 0)
        P.pon("toro", sx * 6.5, yb - 3, 0, 0)
    P.losas.append((-34, -8, 34, 32))
    P.ciudad.append((-110, -110, 110, 70))
    for i, (x, y) in enumerate(((-21, 10), (-10, 6), (10, 6), (21, 10), (-20, 21), (20, 21), (-8, 16), (8, 16))):
        P.pon("mercado", x + P.rg.uniform(-1, 1), y + P.rg.uniform(-1, 1), P.rg.choice((0, 0, 180)), 0, sem=50 + i)
    for i in range(9):
        P.pon_libre("cajas", (-30, -4, 30, 22), (0, 70, 140, 210), 0, 2.0, sem=80 + i)
    P.pon("pozo", 25, -1, 0, 0)
    P.pon("tablon", -6, -4, 0, 0)
    P.pon("carro", -27, 0, 30, 0)
    P.faroles((-32, -5), (32, -5), 8, 0, 0)
    P.fila((-36, -2), (-36, 30), "+X", 0, 0.8, ["tienda", "tienda", "casa"])
    P.fila((36, -2), (36, 30), "-X", 0, 0.8, ["tienda", "tienda", "casa"])
    # canal de este a oeste y puentes
    P.aguas.append((-120, -14, 120, -8))
    for x in (0, -68, 68):
        P.pon("puente", x, -11, 90, 0)
    for sx in (-1, 1):  # filas del canal cortadas donde llegan los puentes
        P.fila((sx * 48, -6), (sx * 61, -6), "-Y", 0, 0.6)
        P.fila((sx * 75, -6), (sx * 110, -6), "-Y", 0, 0.6)
    P.fila((-48, 20), (-110, 20), "-Y", 0, 0.5)
    P.fila((48, 20), (110, 20), "-Y", 0, 0.5)
    P.losas.append((-120, -18, 120, -14))  # muelle al sur del canal
    P.losas.append((-120, -8, 120, -6))
    for i, x in enumerate((-90, -40, 40, 90)):
        P.pon("cajas", x, -16, 0, 0, sem=200 + i)
    # ciudad baja al sur del canal
    for sx in (-1, 1):
        P.fila((sx * 16, -18), (sx * 61, -18), "+Y", 0, 0.7)
        P.fila((sx * 75, -18), (sx * 110, -18), "+Y", 0, 0.7)
    P.fila((-5, -30), (-5, -58), "+X", 0, 0.7)
    P.fila((5, -30), (5, -58), "-X", 0, 0.7)
    P.fila((-5, -70), (-5, -108), "+X", 0, 0.5)
    P.fila((5, -70), (5, -108), "-X", 0, 0.5)
    P.fila((-18, -60), (-108, -60), "-Y", 0, 0.4)
    P.fila((18, -60), (108, -60), "-Y", 0, 0.4)
    P.fila((-18, -68), (-108, -68), "+Y", 0, 0.4)
    P.fila((18, -68), (108, -68), "+Y", 0, 0.4)
    P.faroles((0, -20), (0, -110), 12, 0, 90)
    P.arboles_en((-100, -48, -20, -40), 5)
    P.arboles_en((20, -48, 100, -40), 5)
    P.pon("torre_alta", -100, -40, 45, 0, sem=21)
    # cámaras: (posición, mira, objetivo)
    P.camaras = {"llegada": ((6, -22, 2.6), (0, 70, 24), 17),
                 "plaza": ((28, -3, 4.5), (-4, 50, 14), 20),
                 "calle": ((1.5, -104, 2.2), (0, -20, 4), 24),
                 "aerea": ((-160, -175, 120), (0, 10, 5), 28)}
    return P


def plan_oeste():
    """Oeste: el castillo al oeste sobre una sola terraza alta, con la puerta mirando al este. Se sube por una
    escalinata en dos tramos con un rellano en medio. La plaza queda entre la escalinata y un río que baja de
    norte a sur; al otro lado del río, una avenida de tiendas. Al norte, un barrio de templos con pinos y una
    pagoda. Pinos y ginkgos."""
    P = Plan("oeste", 7207)
    P.arboles = ["pino", "ginkgo"]
    ZC = 12.0
    L6 = round(6 / 0.18) * 0.42
    P.pon("terraza", -95, 0, 0, 0, w=66, d=84, h=ZC, ex=(3.0, 3.0, 3.0, 3.0))
    P.recinto_castillo(-95, 0, 90, ZC)
    P.arboles_en((-126, -40, -122, 40), 5, ZC, ["pino"])
    for y in (-30, -18, 18, 30):
        P.pon("colgadura", -62, y, 90, ZC, h=7.0, w=2.6, vuelo=3.8, sem=y + 300)
    # escalinata en dos tramos con rellano
    x2 = -62 - 0.5 + L6  # pie del tramo de arriba
    P.pon("escalinata", x2, 0, 90, 6.0, ancho=8, alto=6.0)
    P.pon("terraza", x2 + 4.2, 0, 0, 0, w=8.4, d=16, h=6.0, ex=(0, 1.0, 1.0, 1.0))
    P.pon("torii", x2 + 4.5, 0, 90, 6.0)
    x1 = x2 + 8.4
    P.pon("escalinata", x1 + L6, 0, 90, 0, ancho=8, alto=6.0)
    P.pon("torii", x1 + L6 + 2.5, 0, 90, 0)
    for sy in (-1, 1):
        P.pon("estandarte", x1 + L6 + 3, sy * 7, 90, 0)
        P.pon("estandarte", x2 + 6, sy * 6, 90, 6.0)
    # plaza entre la escalinata y el río
    x0 = x1 + L6 + 5
    P.losas.append((x0 - 2, -26, 38, 22))
    P.ciudad.append((-130, -120, 130, 120))
    P.pon("pozo", 8, 0, 0, 0)
    P.pon("tablon", x0 + 2, -10, 90, 0)
    P.pon("puesto", 30, -20, 180, 0)
    P.pon("carro", 22, 14, 60, 0)
    for i in range(7):  # puestos a los lados del paso central (y = 0 queda libre hasta el puente)
        P.pon_libre("mercado", (x0 + 4, 5, 30, 19) if i % 2 else (x0 + 4, -19, 30, -5), (90, -90, 0), 0, 4.0, sem=400 + i)
    for i in range(8):
        P.pon_libre("cajas", (x0, -22, 34, 18), (0, 70, 140, 210), 0, 2.0, sem=420 + i)
    P.fila((x0 - 2, 24), (36, 24), "-Y", 0, 0.7, ["tienda", "tienda", "casa"])
    P.fila((x0 - 2, -28), (36, -28), "+Y", 0, 0.7, ["tienda", "tienda", "casa"])
    # río de norte a sur, muelles y puentes
    P.aguas.append((40, -130, 48, 130))
    P.losas.append((36, -130, 40, 130))
    P.losas.append((48, -130, 52, 130))
    P.pon("puente", 44, 0, 0, 0)
    P.pon("puente", 44, -62, 0, 0)
    P.pon("puente", 44, 70, 0, 0)
    for i, y in enumerate((-100, -40, 30, 100)):
        P.pon("cajas", 50, y, 0, 0, sem=440 + i)
    # avenida al este del río
    P.fila((54, 4), (124, 4), "-Y", 0, 0.8)
    P.fila((54, -4), (124, -4), "+Y", 0, 0.8)
    P.faroles((56, 0), (122, 0), 11, 0, 0)
    P.fila((54, -58), (124, -58), "-Y", 0, 0.5)
    P.fila((54, -66), (124, -66), "+Y", 0, 0.5)
    P.fila((54, 66), (124, 66), "+Y", 0, 0.5)
    P.fila((54, 74), (124, 74), "-Y", 0, 0.5)
    P.fila((54, -16), (54, -44), "-X", 0, 0.4, ["casa", "kura"])  # mirando al río
    P.fila((54, 16), (54, 54), "-X", 0, 0.4, ["casa", "kura"])
    # orilla oeste del río: almacenes mirando al agua
    P.fila((34, 40), (34, 120), "+X", 0, 0.5, ["kura", "kura", "casa"])
    P.fila((34, -40), (34, -120), "+X", 0, 0.5, ["kura", "kura", "casa"])
    # barrio de templos al norte, con pagoda y pinos
    P.pon("santuario", -10, 80, 0, 0)
    P.pon("torre_alta", 12, 92, 0, 0, sem=71)
    P.pon("torii", -10, 64, 0, 0)
    for k in range(4):
        P.pon("toro", -14 + 8 * (k % 2), 58 + 4 * (k // 2), 0, 0)
    P.pon("valla", -26, 70, 90, 0)
    P.pon("valla", 6, 70, 90, 0)
    P.arboles_en((-50, 50, 30, 110), 12, 0, ["pino", "pino", "ginkgo"])
    P.fila((-56, 50), (-56, 112), "+X", 0, 0.3, ["casa"])
    # barrio sur: dos calles de este a oeste
    P.fila((x0, -51), (34, -51), "-Y", 0, 0.5)
    P.fila((x0, -59), (34, -59), "+Y", 0, 0.5)
    P.fila((x0, -92), (34, -92), "-Y", 0, 0.4)
    P.fila((x0, -100), (34, -100), "+Y", 0, 0.4)
    P.fila((-60, -48), (-60, -116), "+X", 0, 0.3, ["casa", "kura"])
    P.arboles_en((-56, -124, 30, -114), 6)
    P.pon("torre_alta", -48, -36, 90, 0, sem=72)
    P.camaras = {"llegada": ((76, -2.5, 2.6), (-95, 0, 26), 17),
                 "plaza": ((28, -21, 4.5), (-70, 8, 18), 20),
                 "calle": ((120, 1.5, 2.2), (50, 0, 4), 24),
                 "aerea": ((170, -175, 125), (-15, 0, 5), 28)}
    return P


def plan_este():
    """Este: el castillo en medio, rodeado por un foso de agua. Se llega por una larga escalinata de piedra que
    cruza el foso como un paso elevado. Al sur, la plaza; al este, un canal que baja del foso hacia el sur con
    dos puentes; al noreste, una colina con el santuario y un camino de torii seguidos. Arces rojos y cerezos."""
    P = Plan("este", 9313)
    P.arboles = ["momiji", "sakura"]
    ZC = 10.0
    LS = round(ZC / 0.18) * 0.42
    P.pon("terraza", 0, 40, 0, 0, w=80, d=66, h=ZC, ex=(3.0, 3.0, 3.0, 3.0))
    P.recinto_castillo(0, 40, 0, ZC)
    P.arboles_en((-38, 10, -34, 70), 4, ZC, ["momiji"])
    P.arboles_en((34, 10, 38, 70), 4, ZC, ["momiji", "sakura"])
    # foso alrededor de la terraza (el talud llega a 43 m del centro)
    # (al sur queda un paso de tierra bajo la escalinata, x de -6 a 6)
    P.aguas += [(-52, -4, -6, 4), (6, -4, 52, 4), (-52, 76, 52, 84), (-52, -4, -44, 84), (44, -4, 52, 84)]
    P.losas += [(-56, -8, 56, -4), (-56, 84, 56, 88), (-56, -8, -52, 88), (52, -8, 56, 88)]
    # escalinata larga que cruza el foso
    P.pon("escalinata", 0, 7 - LS, 0, 0, ancho=8, alto=ZC)
    P.pon("torii", 0, 7 - LS - 2.5, 0, 0)
    for sx in (-1, 1):
        P.pon("estandarte", sx * 7, 7 - LS - 2, 0, 0)
        P.pon("colgadura", sx * 16, 7, 0, ZC, h=7.0, w=2.6, vuelo=3.6, sem=sx + 500)
        P.pon("colgadura", sx * 30, 7, 0, ZC, h=7.0, w=2.6, vuelo=3.6, sem=sx + 510)
        P.pon("torre_alta", sx * 62, -4, 0, 0, sem=80 + sx)
    # plaza al sur
    y0 = 7 - LS - 6
    P.losas.append((-40, -64, 40, y0 + 2))
    P.ciudad.append((-125, -125, 125, 125))
    P.pon("pozo", -30, -40, 0, 0)
    P.pon("tablon", 12, y0 - 2, 0, 0)
    P.pon("puesto", -26, y0 - 3, 0, 0)
    for i in range(8):  # puestos a los lados del paso central (x = 0 queda libre hasta la escalinata)
        P.pon_libre("mercado", (6, -58, 34, y0 - 4) if i % 2 else (-34, -58, -6, y0 - 4), (0, 180, 90), 0, 4.0, sem=600 + i)
    for i in range(10):
        P.pon_libre("cajas", (-36, -60, 36, y0 - 2), (0, 70, 140, 210), 0, 2.0, sem=620 + i)
    P.faroles((-38, -62), (38, -62), 9, 0, 0)
    P.fila((-42, -64), (-42, y0), "+X", 0, 0.8, ["tienda", "tienda", "casa"])
    P.fila((-40, -66), (40, -66), "+Y", 0, 0.8, ["tienda", "tienda", "casa"])
    # canal del foso hacia el sur, con muelle y puentes
    P.aguas.append((44, -130, 50, -4))
    P.losas += [(40, -130, 44, -8), (50, -130, 54, -8)]
    P.pon("puente", 47, -40, 0, 0)
    P.pon("puente", 47, -96, 0, 0)
    P.fila((56, -12), (56, -34), "-X", 0, 0.6)  # mirando al canal
    P.fila((56, -48), (56, -88), "-X", 0, 0.6)
    P.fila((56, -104), (56, -124), "-X", 0, 0.5)
    P.fila((70, -40), (124, -40), "-Y", 0, 0.5)
    P.fila((70, -48), (124, -48), "+Y", 0, 0.5)
    P.fila((70, -96), (124, -96), "-Y", 0, 0.4)
    # colina del santuario al noreste con camino de torii
    P.pon("terraza", 92, 72, 0, 0, w=44, d=34, h=8, ex=(2.5, 2.5, 2.5, 2.5))
    LH = round(8 / 0.18) * 0.42
    P.pon("escalinata", 92, 55 - 2.5 - LH + 2.5, 0, 0, ancho=4, alto=8)
    for k in range(11):
        P.pon("torii", 92, 55 - LH - 3 - k * 2.4, 0, 0)
    P.pon("santuario", 92, 76, 0, 8)
    P.pon("torre_alta", 108, 80, 0, 8, sem=91)
    P.pon("toro", 87, 64, 0, 8)
    P.pon("toro", 97, 64, 0, 8)
    P.arboles_en((72, 60, 112, 88), 9, 8, ["momiji"])
    P.arboles_en((64, 0, 120, 30), 10, 0, ["momiji", "sakura"])
    # barrios del oeste y del norte
    P.fila((-68, -12), (-68, -120), "-X", 0, 0.6)
    P.fila((-76, -12), (-76, -120), "+X", 0, 0.6)
    P.fila((-100, -12), (-100, -120), "-X", 0, 0.4, ["casa", "kura"])
    P.fila((-66, 0), (-66, 84), "-X", 0, 0.5, ["casa"])
    P.fila((-124, 100), (40, 100), "+Y", 0, 0.5)
    P.fila((-124, 108), (40, 108), "-Y", 0, 0.4, ["casa", "kura"])
    P.arboles_en((-110, 10, -70, 90), 10)
    P.arboles_en((-50, -120, 40, -100), 6)
    P.camaras = {"llegada": ((6, -60, 2.6), (0, 40, 24), 17),
                 "plaza": ((34, -24, 5.0), (-10, 20, 14), 20),
                 "santuario": ((97, 5, 2.6), (92, 72, 12), 20),
                 "aerea": ((-170, -175, 130), (10, -5, 5), 28)}
    return P


PLANES = {"norte": plan_norte, "oeste": plan_oeste, "este": plan_este}


# ------------------------------------------------------------------ montaje, render y guardado
def construir(M, n, x, y, rot, z, kw, nombre):
    col = J.coleccion(nombre)
    J.en(col)
    PIEZAS[n](M, **kw)
    T = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rot), 4, "Z")
    for o in col.objects:
        J.uv_metros(o)
        o.matrix_basis = T @ o.matrix_basis
    J.en(None)
    return col


def cerrar_todo(cols):
    """Como J.cerrar pero rápido para cientos de piezas: aplica los modificadores (grosor de los tejados) con una
    sola evaluación de la escena y une cada pieza sin tocar la selección del resto."""
    dg = bpy.context.evaluated_depsgraph_get()
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o.modifiers:
            me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
            o.modifiers.clear()
            o.data = me
    sobran = []
    for col in cols:  # unir con bmesh, sin operadores (cada operador recalcula toda la escena y tarda muchísimo)
        mallas = [o for o in col.objects if o.type == "MESH"]
        if len(mallas) < 2:
            continue
        bm = bmesh.new()
        mats, idx = [], {}
        for o in mallas:
            nv, nf = len(bm.verts), len(bm.faces)
            bm.from_mesh(o.data)
            bm.verts.ensure_lookup_table()
            bm.faces.ensure_lookup_table()
            bmesh.ops.transform(bm, matrix=o.matrix_basis, verts=bm.verts[nv:])
            remap = []
            for m in o.data.materials:
                if m.name not in idx:
                    idx[m.name] = len(mats)
                    mats.append(m)
                remap.append(idx[m.name])
            for f in bm.faces[nf:]:
                f.material_index = remap[f.material_index] if f.material_index < len(remap) else 0
        me = bpy.data.meshes.new(col.name)
        bm.to_mesh(me)
        bm.free()
        for m in mats:
            me.materials.append(m)
        o = bpy.data.objects.new(col.name, me)
        col.objects.link(o)
        sobran += mallas
    bpy.data.batch_remove(sobran)


def noche():
    """Noche de luna: cielo azul oscuro, luna fría y los faroles encendidos."""
    w = bpy.context.scene.world
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.03, 0.035, 0.09, 1)
    bg.inputs[1].default_value = 1.0
    sol = bpy.data.objects["sol"]
    sol.data.energy = 0.9
    sol.data.color = (0.6, 0.7, 1.0)
    for o in bpy.data.objects:  # de noche los faroles alumbran más
        if o.type == "LIGHT" and o.data.type == "POINT":
            o.data.energy *= 2.5


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    clan_arg = argv[0] if argv else "norte"
    out = os.path.abspath(argv[1] if len(argv) > 1 else "artwork/edificios/capturas")
    os.makedirs(out, exist_ok=True)
    for clan in (list(PLANES) if clan_arg == "todos" else [clan_arg]):
        J.limpiar()
        J._creados.clear()
        J.escena_render()
        ter = bpy.data.objects.get("terreno")
        if ter:
            bpy.data.objects.remove(ter)
        M = J.Mats(clan)
        mats_ciudad(M)
        P = PLANES[clan]()
        J.en(J.coleccion("suelo_%s" % clan))
        suelo(M, P.aguas, P.losas, P.ciudad)
        J.en(None)
        cols = []
        for k, (n, x, y, rot, z, kw) in enumerate(P.sitios):
            cols.append(construir(M, n, x, y, rot, z, kw, "%s_%d" % (n, k)))
        print("CIUDAD", clan, "piezas:", len(P.sitios), "objetos:", len(bpy.data.objects))
        pre = os.path.join(out, "ciudad_%s" % clan)
        for nombre, (pos, mira, lente) in P.camaras.items():
            J.render(J.camara("cam_" + nombre, pos, mira, lente), "%s_%s.png" % (pre, nombre))
        noche()
        pos, mira, lente = P.camaras["llegada"]
        J.render(J.camara("cam_noche", pos, mira, lente), pre + "_noche.png")
        import time
        t0 = time.time()
        cerrar_todo(cols)
        print("CIUDAD unido en %.0f s, objetos: %d" % (time.time() - t0, len(bpy.data.objects)))
        J.vista_material()
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(out, "..", "ciudad_%s.blend" % clan)))


if __name__ == "__main__":
    main()
