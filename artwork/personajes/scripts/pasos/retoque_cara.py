# RETOQUE DE CARA: corrige la malla de la cara sin rehacer el cuerpo (la ropa y el pelo se quedan igual).
#  - nariz más pequeña: la cuña salía 1,3 cm y su contorno dibujaba una raya larga en la cara.
#  - barbilla definida: estaba metida hacia atrás y colgaba como una bola (de frente parecía otra boca);
#    ahora sale un poco hacia delante y acaba algo más en punta.
#  - mandíbula en V: la cara era igual de ancha hasta la boca y se cerraba de golpe; ahora se estrecha
#    desde los pómulos hasta la barbilla (cara anime), sin tocar el cuello.
#  - franja de los ojos más plana: en tres cuartos se sigue viendo el ojo del fondo.
# Las piezas dibujadas (Cara_*: ojos, cejas, boca, nariz) se vuelven a pegar a la piel nueva, a la misma
# distancia que tenían. Ejecutar después de «cuerpo» y «cara». Cada retoque se apunta en la malla
# (propiedad «retoque_cara») y no se repite si se vuelve a lanzar el paso.
import bpy, math, sys
sys.path.insert(0, bpy.path.abspath("//scripts")) # junto al .blend
import pj
from mathutils import Vector

NARIZ = 0.45 # cuánto se queda de lo que sale la nariz (1 = igual, 0 = plana)
BARBILLA = 0.007 # cuánto sale la barbilla hacia delante (m)
BARBILLA_ABAJO = 0.0025 # cuánto baja la punta de la barbilla (m)
OJOS = 0.007 # cuánto se adelanta el rabillo de fuera de los ojos (m)
MANDIBULA = 0.28 # cuánto se estrecha la parte baja de la cara (0 = nada; a la altura de la boca, ~un 25 %)

pj.run("reposo")
bpy.context.view_layer.update()
CUERPO = bpy.data.objects["Cuerpo"]
me = CUERPO.data
g = lambda a, b: math.exp(-(a * a + b * b))


def piel_y(x, z):
    # dónde está la piel en ese punto (rayo desde delante), en coordenadas del mundo
    ok, p, n, i = CUERPO.ray_cast(CUERPO.matrix_world.inverted() @ Vector((x, -0.4, z)), Vector((0, 1, 0)))
    return (CUERPO.matrix_world @ p).y if ok else None


# 1) distancia de cada pieza dibujada a la piel, antes de tocar nada
piezas = []
for o in [o for o in bpy.data.objects if o.name.startswith("Cara_") and o.type == "MESH"]:
    mw = o.matrix_world.copy()
    vs = []
    for v in o.data.vertices:
        w = mw @ v.co
        y = piel_y(w.x, w.z)
        if y is not None:
            vs.append((v.index, w, y - w.y))
    piezas.append((o, mw, vs))

# 2) la malla de la cara (cada retoque una sola vez: los hechos se apuntan en la malla)
hechos = set(filter(None, me.get("retoque_cara", "").split(",")))
haz = lambda k: k not in hechos
nariz_base = {} # profundidad de la cara al lado de la nariz, por altura
cambios = 0
for v in me.vertices:
    c, n = v.co, v.normal
    if c.z < 1.46 or c.z > 1.62 or c.y > 0.03:
        continue
    ax = abs(c.x)
    # mandíbula en V: de los pómulos (z 1.58) a la barbilla; abajo del todo se apaga para no tocar el cuello
    if haz("mandibula") and 1.485 < c.z < 1.58:
        z = c.z
        sube = min(1.0, (1.58 - z) / 0.06) # 0 en los pómulos, 1 a la altura de la boca
        baja = min(1.0, max(0.0, (z - 1.485) / 0.015)) # se apaga debajo de la barbilla
        delante = min(1.0, max(0.0, (0.03 - c.y) / 0.035)) # la nuca y detrás de las orejas no se mueven
        oreja = g((ax - 0.08) / 0.014, (z - 1.586) / 0.032) * g((c.y - 0.006) / 0.024, 0) # las orejas se quedan
        s = 1 - MANDIBULA * (sube * (2 - sube)) * baja * delante * (1 - oreja)
        c.x *= s
        cambios += 1
    if c.y > 0.0:
        continue
    # franja de los ojos más plana: el rabillo de fuera estaba 1,6 cm por detrás del centro y en tres
    # cuartos el ojo del fondo se escondía tras la cara
    if haz("ojos") and c.y < -0.03:
        w = g((ax - 0.05) / 0.017, (c.z - 1.597) / 0.022) * min(1.0, (-0.03 - c.y) / 0.02)
        if w > 0.001:
            c.y -= OJOS * w
            cambios += 1
    # nariz: se acerca a la cara que tiene a los lados
    if haz("nariz") and ax < 0.02 and 1.535 < c.z < 1.612 and n.y < -0.2:
        k = round(c.z, 3)
        if k not in nariz_base:
            ys = [y for y in (piel_y(0.021, c.z), piel_y(-0.021, c.z)) if y is not None]
            nariz_base[k] = sum(ys) / len(ys) if ys else None
        b = nariz_base[k]
        if b is not None and c.y < b:
            w = 1.0 if ax < 0.011 else max(0.0, (0.02 - ax) / 0.009) # se funde con la mejilla
            c.y += (b - c.y) * (1 - NARIZ) * w
            cambios += 1
    # barbilla: hacia delante y un poco hacia abajo, solo la parte de delante (el cuello no se mueve)
    if haz("barbilla") and c.z < 1.522:
        delante = min(1.0, max(0.0, (-0.034 - c.y) / 0.02))
        w = g(c.x / 0.017, (c.z - 1.497) / 0.013) * delante
        if w > 0.001:
            c.y -= BARBILLA * w
            c.z -= BARBILLA_ABAJO * w * max(0.0, (1.51 - c.z) / 0.02)
            cambios += 1
me["retoque_cara"] = ",".join(sorted(hechos | {"nariz", "barbilla", "mandibula", "ojos"}))
me.update()
bpy.context.view_layer.update()

# 3) las piezas dibujadas vuelven a quedar pegadas a la piel nueva
for o, mw, vs in piezas:
    inv = mw.inverted()
    for i, w, d in vs:
        y = piel_y(w.x, w.z)
        if y is not None:
            o.data.vertices[i].co = inv @ Vector((w.x, y - d, w.z))
    o.data.update()
print("RETOQUE CARA:", cambios, "vértices movidos,", len(piezas), "piezas recolocadas")
pj.view("FRONT", center=(0, 0, 1.56), dist=0.32, shading="RENDERED")
