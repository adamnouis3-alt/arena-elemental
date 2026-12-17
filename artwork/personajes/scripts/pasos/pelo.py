# PELO del héroe (hoja de referencia de cabeza y pelo): corto, negro, espeso y alborotado, hecho de
# muchos mechones EN FORMA DE HOJA (estrechos en la raíz, anchos en medio y en punta) que salen en
# anillos desde un remolino en la coronilla, unos encima de otros como plumas. Puntas con reflejo morado.
# Cada mechón se crea por separado (función «mechon») y luego se juntan todos en una sola malla.
# Sin huesos: va pegado al hueso Head.
import bpy, bmesh, math, random, sys
sys.path.insert(0, bpy.path.abspath("//scripts")) # junto al .blend
import pj
from mathutils import Vector

LADOS = 6 # puntos de la sección de cada mechón
N = 16 # tramos de cada mechón

pj.run("reposo")
CUERPO = bpy.data.objects["Cuerpo"]
ESQ = bpy.data.objects["Esqueleto"]
for o in [o for o in bpy.data.objects if o.name.startswith("Pelo")]:
    bpy.data.objects.remove(o, do_unlink=True)
C = Vector((0, 0.01, 1.605)) # centro del cráneo
PELO = pj.toon("Pelo", (0.032, 0.027, 0.045), sombra=(0.008, 0.006, 0.014), brillo=0.35)
for n in PELO.node_tree.nodes: # sombra suave y degradada, como en la referencia
    if n.type == "VALTORGB" and abs(n.color_ramp.elements[1].position - 0.42) < 0.001:
        n.color_ramp.interpolation = "EASE"
        n.color_ramp.elements[1].position = 0.6
MORADO = (0.17, 0.05, 0.4) # reflejo de las puntas
rnd = random.Random(11)
j = lambda a: rnd.uniform(-a, a)


def horiz(az):
    # dirección horizontal: 0 = delante (-Y), 90 = izquierda del personaje (+X), 180 = detrás
    a = math.radians(az)
    return Vector((math.sin(a), -math.cos(a), 0))


def dirr(az, el):
    e = math.radians(el)
    return (horiz(az) * math.cos(e) + Vector((0, 0, math.sin(e)))).normalized()


def angulos(d):
    # (acimut, elevación) en grados de una dirección vista desde el centro del cráneo
    return math.degrees(math.atan2(d.x, -d.y)), math.degrees(math.asin(max(-1.0, min(1.0, d.z))))


_cache = {}


def piel(d):
    # distancia del centro del cráneo a la piel en la dirección d
    k = (round(d.x, 2), round(d.y, 2), round(d.z, 2))
    if k not in _cache:
        ok, p, n, i = CUERPO.ray_cast(C + d * 0.3, -d)
        _cache[k] = (p - C).length if ok else 0.1
    return _cache[k]


def fuera(p, margen):
    # empuja el punto fuera de la cabeza si se ha metido
    v = p - C
    if v.length < 1e-6:
        return p
    d = v.normalized()
    r = piel(d) + margen
    return C + d * r if v.length < r and p.z > 1.43 else p


def linea_pelo(az):
    # elevación de la línea donde nace el pelo, alrededor de la cabeza
    a = abs(((az + 180) % 360) - 180) # 0 delante, 180 detrás
    if a < 55:
        return 22 - 6 * (a / 55) # frente
    if a < 115:
        return 16 - 26 * ((a - 55) / 60) # sienes y encima de las orejas
    return -10 - 30 * ((a - 115) / 65) # nuca


def fin(az):
    # elevación hasta la que bajan las puntas: cejas delante, pómulos a los lados, nuca detrás
    a = abs(((az + 180) % 360) - 180)
    if a < 40:
        return 12.0 # a la altura de las cejas: los ojos se ven entre los picos
    if a < 100:
        return 12.0 - 32 * ((a - 40) / 60)
    return -20 - 26 * ((a - 100) / 80)


# 1) casquete oscuro bajo los mechones (que no se vea el cráneo entre ellos)
bm = bmesh.new()
NA, NE = 64, 26
filas = []
for i in range(NE + 1):
    el = -50 + 140 * i / NE
    fila = []
    for k in range(NA):
        az = 360 * k / NA
        d = dirr(az, min(max(el, linea_pelo(az)), 89.5))
        fila.append(bm.verts.new(C + d * (piel(d) + 0.006 + 0.012 * max(0.0, d.z))))
    filas.append(fila)
for i in range(NE):
    for k in range(NA):
        bm.faces.new((filas[i][k], filas[i][(k + 1) % NA], filas[i + 1][(k + 1) % NA], filas[i + 1][k]))
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0005)
bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=0.0003)

# 2) un mechón en forma de hoja
TINTE = {} # vértice -> cuánto morado lleva (0 en la raíz, 1 en la punta)


def mechon(raiz_d, t, largo, ancho, capa, curva=0.0, punta=0.0, gravedad=0.3, mas=0.0):
    # mas: grados extra que puede bajar la punta (para que el borde quede desigual, en picos)
    p = C + raiz_d * (piel(raiz_d) + 0.002)
    lado0 = raiz_d.cross(t).normalized()
    pts = [p]
    for k in range(1, N + 1):
        s = k / N
        t = (t + Vector((0, 0, -1)) * gravedad / N + lado0 * curva / N).normalized()
        if s > 0.6: # la punta se levanta hacia fuera
            t = (t + (p - C).normalized() * punta * 2.5 / N).normalized()
        q = p + t * largo / N
        d = (q - C).normalized()
        margen = 0.009 + capa + 0.005 * s + 0.014 * max(0.0, d.z) # volumen: más arriba, menos a los lados
        if s < 0.75 and q.z > 1.53:
            q = C + d * (piel(d) + margen) # pegado a la forma del cráneo
        else:
            q = fuera(q, margen)
        t = (q - p).normalized()
        p = q
        pts.append(p)
        az, el = angulos(d)
        if s > 0.35 and el < fin(az) - mas: # no baja más de la cuenta (cejas, pómulos, nuca)
            break
        if (p - C).length > 0.135: # ningún mechón se escapa lejos de la cabeza
            break
    M = len(pts) - 1
    if M < 3:
        return
    anillos = []
    for k, q in enumerate(pts[:-1]):
        s = k / M
        tg = (pts[k + 1] - q).normalized()
        out = (q - C).normalized()
        lado = tg.cross(out).normalized()
        nn = lado.cross(tg).normalized()
        w = ancho * math.sin(math.pi * (0.15 + 0.85 * s)) ** 0.8 # hoja: estrecha, ancha, en punta
        th = w * 0.14 + 0.0005
        arco = w * 0.3
        ani = [bm.verts.new(q + lado * w * math.cos(a) + nn * (th * math.sin(a) + arco * (1 - math.cos(a) ** 2)))
               for a in (2 * math.pi * m / LADOS for m in range(LADOS))]
        for v in ani:
            TINTE[v] = s
        anillos.append(ani)
    pv = bm.verts.new(pts[-1])
    TINTE[pv] = 1.0
    for k in range(len(anillos) - 1):
        for m in range(LADOS):
            bm.faces.new((anillos[k][m], anillos[k][(m + 1) % LADOS], anillos[k + 1][(m + 1) % LADOS], anillos[k + 1][m]))
    for m in range(LADOS):
        bm.faces.new((anillos[-1][m], anillos[-1][(m + 1) % LADOS], pv))
    bm.faces.new(anillos[0][::-1])


# 3) los mechones juntos: anillos alrededor del remolino de la coronilla. Cada mechón sale apuntando
# lejos del remolino (con un poco de giro, como un remolino de verdad). Los de dentro van por encima.
W = dirr(175, 60) # remolino, arriba y un poco atrás
U = W.cross(Vector((0, 0, 1))).normalized()
V = W.cross(U).normalized()
total = 0
for th in range(5, 112, 8):
    n = max(4, round(24 * math.sin(math.radians(th))))
    for k in range(n):
        tr = math.radians(th + j(3))
        ph = 2 * math.pi * (k + 0.5 * (th // 7 % 2) + j(0.25)) / n
        radial = U * math.cos(ph) + V * math.sin(ph)
        raiz = (W * math.cos(tr) + radial * math.sin(tr)).normalized()
        az, el = angulos(raiz)
        if el < linea_pelo(az) + 3:
            continue
        t = (-W * math.sin(tr) + radial * math.cos(tr)).normalized() # lejos del remolino
        a = abs(((az + 180) % 360) - 180)
        borde = th / 111
        # flequillo: picos que bajan hasta los ojos; lados: se abren hacia fuera a la altura de los pómulos
        mechon(raiz, t, 0.08 + 0.13 * borde + j(0.02), 0.011 + 0.017 * borde + j(0.003), 0.005 * (1 - borde),
               curva=0.25 + j(0.4), punta=(0.1 if a < 45 else 0.35 + 0.5 * borde) + j(0.15), gravedad=0.2 + 0.4 * borde,
               mas=rnd.uniform(-3, 7) if a < 45 else rnd.uniform(-4, 8))
        total += 1
# mechones de punta en la coronilla: salen del remolino hacia arriba y se doblan (el pelo de punta de arriba)
for k in range(9):
    ph = 2 * math.pi * k / 9 + j(0.3)
    radial = U * math.cos(ph) + V * math.sin(ph)
    raiz = (W * math.cos(math.radians(12)) + radial * math.sin(math.radians(12))).normalized()
    t = (W * 0.9 + radial).normalized()
    mechon(raiz, t, rnd.uniform(0.06, 0.09), rnd.uniform(0.008, 0.012), 0.012, curva=j(0.6), punta=0.6, gravedad=0.8)
    total += 1
# mechones finos y sueltos en el borde (el aire despeinado de la referencia)
for k in range(46):
    th = rnd.uniform(70, 108)
    ph = rnd.uniform(0, 2 * math.pi)
    tr = math.radians(th)
    radial = U * math.cos(ph) + V * math.sin(ph)
    raiz = (W * math.cos(tr) + radial * math.sin(tr)).normalized()
    az, el = angulos(raiz)
    if el < linea_pelo(az) + 3:
        continue
    t = (-W * math.sin(tr) + radial * math.cos(tr)).normalized()
    mechon(raiz, t, rnd.uniform(0.12, 0.17), rnd.uniform(0.0025, 0.004), 0.0, curva=j(0.6), punta=rnd.uniform(0.5, 1.1), gravedad=0.5)
    total += 1

bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]) # normales hacia fuera (las usa el contorno)
bm.verts.index_update()
tinte = [0.0] * len(bm.verts)
for v, s in TINTE.items():
    tinte[v.index] = s
me = bpy.data.meshes.new("Pelo")
bm.to_mesh(me)
bm.free()
for f in me.polygons:
    f.use_smooth = True
me.attributes.new("Punta", "FLOAT", "POINT").data.foreach_set("value", tinte)
me.materials.append(PELO)
pelo = pj.link(bpy.data.objects.new("Pelo", me))

# 4) puntas moradas: mezcla el color del pelo con morado según el atributo «Punta»
nt = PELO.node_tree
em = [n for n in nt.nodes if n.type == "EMISSION"][0]
lk = em.inputs["Color"].links[0]
src = lk.from_socket
nt.links.remove(lk)
at = nt.nodes.new("ShaderNodeAttribute")
at.attribute_name = "Punta"
curva = nt.nodes.new("ShaderNodeMapRange") # nada de morado hasta más de la mitad del mechón
curva.inputs["From Min"].default_value = 0.72
curva.inputs["From Max"].default_value = 1.0
curva.inputs["To Max"].default_value = 0.4
mix = nt.nodes.new("ShaderNodeMix")
mix.data_type = "RGBA"
mix.blend_type = "MIX"
ins = {(i.name, i.type): i for i in mix.inputs}
nt.links.new(at.outputs["Fac"], curva.inputs["Value"])
nt.links.new(curva.outputs["Result"], ins[("Factor", "VALUE")])
nt.links.new(src, ins[("A", "RGBA")])
ins[("B", "RGBA")].default_value = (*MORADO, 1)
outs = [o for o in mix.outputs if o.type == "RGBA"][0]

# 5) brillo: donde la normal del pelo mira medio hacia arriba y de cara a la cámara sale un reflejo
# claro en cada mechón (pelo negro brillante)
geo = nt.nodes.new("ShaderNodeNewGeometry")
sep = nt.nodes.new("ShaderNodeSeparateXYZ")
nt.links.new(geo.outputs["Normal"], sep.inputs[0])
dz = nt.nodes.new("ShaderNodeMath")
dz.operation = "SUBTRACT"
dz.inputs[1].default_value = 0.5
nt.links.new(sep.outputs["Z"], dz.inputs[0])
ab = nt.nodes.new("ShaderNodeMath")
ab.operation = "ABSOLUTE"
nt.links.new(dz.outputs[0], ab.inputs[0])
banda = nt.nodes.new("ShaderNodeMapRange")
banda.interpolation_type = "SMOOTHSTEP"
banda.inputs["From Min"].default_value = 0.05
banda.inputs["From Max"].default_value = 0.14
banda.inputs["To Min"].default_value = 0.45
banda.inputs["To Max"].default_value = 0.0
nt.links.new(ab.outputs[0], banda.inputs["Value"])
lw = nt.nodes.new("ShaderNodeLayerWeight")
lw.inputs["Blend"].default_value = 0.35
cara = nt.nodes.new("ShaderNodeMath") # 1 donde el pelo mira de frente
cara.operation = "SUBTRACT"
cara.inputs[0].default_value = 1.0
nt.links.new(lw.outputs["Facing"], cara.inputs[1])
fuerza = nt.nodes.new("ShaderNodeMath")
fuerza.operation = "MULTIPLY"
nt.links.new(banda.outputs["Result"], fuerza.inputs[0])
nt.links.new(cara.outputs[0], fuerza.inputs[1])
brillo = nt.nodes.new("ShaderNodeMix")
brillo.data_type = "RGBA"
brillo.blend_type = "MIX"
bi = {(i.name, i.type): i for i in brillo.inputs}
nt.links.new(fuerza.outputs[0], bi[("Factor", "VALUE")])
nt.links.new(outs, bi[("A", "RGBA")])
bi[("B", "RGBA")].default_value = (0.2, 0.18, 0.28, 1)
nt.links.new([o for o in brillo.outputs if o.type == "RGBA"][0], em.inputs["Color"])

# 6) sin huesos de pelo: quita los que hubiera y pega todo el pelo al hueso Head
pj.activo(ESQ)
bpy.ops.object.mode_set(mode="EDIT")
eb = ESQ.data.edit_bones
for b in [b for b in eb if b.name.startswith("Pelo_")]:
    eb.remove(b)
bpy.ops.object.mode_set(mode="OBJECT")
if ESQ.data.collections.get("Pelo"):
    ESQ.data.collections.remove(ESQ.data.collections["Pelo"])
vg = pelo.vertex_groups.new(name="Head")
vg.add(list(range(len(me.vertices))), 1.0, "REPLACE")
pelo.parent = ESQ
pelo.modifiers.new("Esqueleto", "ARMATURE").object = ESQ
sub = pelo.modifiers.new("Suave", "SUBSURF")
sub.levels = sub.render_levels = 1
pj.contorno(pelo, 0.0009) # línea muy fina
print("PELO", total, "mechones,", len(me.vertices), "vértices, sin huesos (pegado a Head)")
pj.view("FRONT", center=(0, 0, 1.58), dist=0.5, shading="MATERIAL")
