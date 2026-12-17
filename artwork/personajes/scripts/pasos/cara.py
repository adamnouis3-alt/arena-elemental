# CARA ANIME: ojos, cejas y boca hechos con piezas planas de geometría pegadas a la cara (no son
# una textura: se ven nítidas a cualquier distancia). Cada capa va un pelo por delante de la anterior.
# Ojos violetas, mirada seria. u = hacia fuera del ojo, v = hacia arriba (en metros).
import bpy, bmesh, math, sys
sys.path.insert(0, bpy.path.abspath("//scripts")) # junto al .blend
import pj
from mathutils import Vector

pj.run("reposo")
CUERPO = bpy.data.objects["Cuerpo"]
ESQ = bpy.data.objects["Esqueleto"]
for o in [o for o in bpy.data.objects if o.name.startswith("Cara_")]:
    bpy.data.objects.remove(o, do_unlink=True)

BLANCO = pj.plano("Ojo_blanco", (0.96, 0.95, 1.0))
SOMBRA_OJO = pj.plano("Ojo_sombra", (0.66, 0.6, 0.8))
IRIS = pj.plano("Ojo_iris", (0.3, 0.05, 0.62))
IRIS_LUZ = pj.plano("Ojo_iris_luz", (0.66, 0.3, 1.0))
IRIS_BRILLO = pj.plano("Ojo_iris_brillo", (0.88, 0.66, 1.0))
PUPILA = pj.plano("Ojo_pupila", (0.08, 0.0, 0.16))
LUZ = pj.plano("Ojo_luz", (1, 1, 1))
PESTANA = pj.plano("Pestana", (0.035, 0.025, 0.05))
CEJA = pj.plano("Ceja", (0.06, 0.05, 0.08))
BOCA = pj.plano("Boca", (0.42, 0.26, 0.28))

OJO_X, OJO_Z = 0.031, 1.597 # ojos a media altura de la cabeza (cara semirrealista)


def cara_y(x, z):
    # dónde está la piel de la cara en ese punto (rayo desde delante)
    ok, p, n, i = CUERPO.ray_cast(Vector((x, -0.4, z)), Vector((0, 1, 0)))
    return p.y if ok else -0.09


def elipse(cu, cv, ru, rv, n=24, a0=0.0, a1=2 * math.pi):
    return [(cu + ru * math.cos(a0 + (a1 - a0) * k / n), cv + rv * math.sin(a0 + (a1 - a0) * k / n)) for k in range(n)]


def curva(p0, p1, p2, n=12):
    # curva suave de tres puntos (Bézier)
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0], (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1])
            for t in (k / n for k in range(n + 1))]


def forma(borde, anillos=4):
    # superficie con anillos hacia el centro (se curva bien al pegarla a la cara)
    cu = sum(p[0] for p in borde) / len(borde)
    cv = sum(p[1] for p in borde) / len(borde)
    filas = [[(cu + (u - cu) * (1 - k / anillos), cv + (v - cv) * (1 - k / anillos)) for (u, v) in borde] for k in range(anillos)]
    return filas, (cu, cv)


def banda(linea, grosor):
    # tira a lo largo de una línea; grosor(t) en cada punto (0..1)
    filas = [[], []]
    n = len(linea)
    for k, (u, v) in enumerate(linea):
        a = linea[max(0, k - 1)]
        b = linea[min(n - 1, k + 1)]
        du, dv = b[0] - a[0], b[1] - a[1]
        l = math.hypot(du, dv) or 1
        nu, nv = -dv / l, du / l
        g = grosor(k / (n - 1))
        filas[0].append((u + nu * g / 2, v + nv * g / 2))
        filas[1].append((u - nu * g / 2, v - nv * g / 2))
    return filas


def pieza(nombre, filas, mat, capa, centro=None, lado=1, cerrada=True):
    # filas de puntos 2D (u, v) -> malla pegada a la cara de ese lado, capa = cuánto se separa de la piel
    bm = bmesh.new()
    V = []
    for f in filas:
        fila = []
        for (u, v) in f:
            x = lado * (OJO_X + u) if nombre.startswith(("Cara_ojo", "Cara_ceja")) else lado * u
            z = (OJO_Z + v) if nombre.startswith(("Cara_ojo", "Cara_ceja")) else v
            fila.append(bm.verts.new((x, cara_y(x, z) - 0.0008 - 0.00035 * capa, z)))
        V.append(fila)
    n = len(V[0])
    for j in range(len(V) - 1):
        for i in range(n if cerrada else n - 1):
            q = (V[j][i], V[j][(i + 1) % n], V[j + 1][(i + 1) % n], V[j + 1][i])
            bm.faces.new(q if lado > 0 else q[::-1])
    if centro is not None: # cierra el centro con un abanico
        u, v = centro
        x = lado * (OJO_X + u) if nombre.startswith(("Cara_ojo", "Cara_ceja")) else lado * u
        z = (OJO_Z + v) if nombre.startswith(("Cara_ojo", "Cara_ceja")) else v
        c = bm.verts.new((x, cara_y(x, z) - 0.0008 - 0.00035 * capa, z))
        for i in range(n):
            t = (V[-1][i], V[-1][(i + 1) % n], c)
            bm.faces.new(t if lado > 0 else t[::-1])
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(nombre, me)
    pj.link(o)
    pj.pegar(o, "Head")
    return o


# ojo estrecho y afilado (hoja de referencia): párpado de arriba pesado, el ojo sube un poco hacia fuera;
# el iris es grande para la abertura y los párpados lo tapan arriba y abajo.
# (en una curva de 3 puntos el punto medio es un control: la curva llega a la mitad de esa altura)
arriba = curva((-0.015, -0.0005), (-0.002, 0.0125), (0.0165, 0.0035), 16) # párpado de arriba: ~0.007
abajo = curva((0.0165, 0.0035), (0.004, -0.012), (-0.015, -0.0005), 14)[1:-1] # el de abajo: ~-0.0052
for lado, L in ((1, "L"), (-1, "R")):
    filas, c = forma(arriba + abajo)
    pieza("Cara_ojo_blanco_" + L, filas, BLANCO, 0, c, lado)
    pieza("Cara_ojo_sombra_" + L, banda(curva((-0.014, 0.0), (-0.002, 0.011), (0.015, 0.003), 16), lambda t: 0.0028), SOMBRA_OJO, 1, None, lado, False)
    filas, c = forma(elipse(0.0006, 0.0008, 0.0066, 0.0062))
    pieza("Cara_ojo_iris_" + L, filas, IRIS, 2, c, lado)
    filas, c = forma(elipse(0.0006, -0.0018, 0.0052, 0.0036))
    pieza("Cara_ojo_irisluz_" + L, filas, IRIS_LUZ, 3, c, lado)
    filas, c = forma(elipse(0.0006, -0.0036, 0.0034, 0.0015))
    pieza("Cara_ojo_irisbrillo_" + L, filas, IRIS_BRILLO, 4, c, lado)
    filas, c = forma(elipse(0.0006, 0.0008, 0.0022, 0.0038))
    pieza("Cara_ojo_pupila_" + L, filas, PUPILA, 5, c, lado)
    filas, c = forma(elipse(-0.0024, 0.0026, 0.0014, 0.0014))
    pieza("Cara_ojo_luz1_" + L, filas, LUZ, 6, c, lado)
    # párpado de arriba: raya oscura y gruesa que acaba en pico por fuera
    linea = curva((-0.016, -0.0003), (-0.002, 0.0145), (0.0205, 0.0055), 20)
    pieza("Cara_ojo_pestana_" + L, banda(linea, lambda t: 0.0011 + 0.0024 * math.sin(math.pi * min(1.0, t * 1.1)) ** 0.5), PESTANA, 7, None, lado, False)
    # pestaña de abajo, fina y solo por fuera
    pieza("Cara_ojo_pestanabajo_" + L, banda(curva((0.017, 0.0032), (0.012, -0.006), (0.003, -0.0062), 10), lambda t: 0.0008 * (1 - t) + 0.0003),
          PESTANA, 7, None, lado, False)
    # ceja gruesa y fruncida: baja y pegada al ojo por dentro, sube hacia fuera (mirada dura)
    pieza("Cara_ceja_" + L, banda(curva((-0.014, 0.0105), (0.004, 0.0185), (0.022, 0.0172), 14), lambda t: 0.0034 * (1 - t) + 0.0013),
          CEJA, 7, None, lado, False)

# boca fina y seria: una línea con las puntas un poco caídas (la nariz y los labios ya están en la malla)
pieza("Cara_boca", banda(curva((-0.0095, 1.5238), (0.0, 1.5254), (0.0095, 1.5238), 12), lambda t: 0.0006 + 0.0005 * math.sin(math.pi * t)),
      BOCA, 2, None, 1, False)
pj.view("FRONT", center=(0, 0, 1.57), dist=0.32, shading="MATERIAL")
