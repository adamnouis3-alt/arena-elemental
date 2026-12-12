# CUERPO base desde cero: se modela con metabolas (bolas, cápsulas y elipsoides que se funden como
# arcilla), se pasa a malla de una sola pieza, se suaviza y se ata al esqueleto con pesos automáticos.
# Cada línea es una parte del cuerpo; para cambiar la forma basta con tocar sus medidas (en metros).
import bpy, sys
sys.path.insert(0, bpy.path.abspath("//scripts")) # junto al .blend
import pj
from mathutils import Vector

for n in ("Cuerpo", "Cuerpo_mb"):
    o = bpy.data.objects.get(n)
    if o is not None:
        bpy.data.objects.remove(o, do_unlink=True)
for mb in list(bpy.data.metaballs):
    bpy.data.metaballs.remove(mb)

DUREZA = 3.0 # más dureza = las piezas se funden menos; menos dureza = más suave (el tronco va a 2)
UMBRAL = 0.6


def K(d):
    # con dureza d, una bola sola mide 1/K de su radio de influencia: así las medidas son las que se ven
    return 1.0 / (1.0 - (UMBRAL / d) ** (1 / 3)) ** 0.5
mb = bpy.data.metaballs.new("Cuerpo_mb")
mb.resolution = mb.render_resolution = 0.003 # malla fina: la cara se esculpe sobre ella
mb.threshold = UMBRAL
MB = bpy.data.objects.new("Cuerpo_mb", mb)
pj.link(MB)


def bola(c, r, d=DUREZA):
    e = mb.elements.new()
    e.type = "BALL"
    e.co = c
    e.radius = r * K(d)
    e.stiffness = d


def elip(c, sx, sy, sz, d=DUREZA):
    # elipsoide con sus semiejes visibles en x, y, z
    e = mb.elements.new()
    e.type = "ELLIPSOID"
    e.co = c
    e.radius = K(d)
    e.size_x, e.size_y, e.size_z = sx, sy, sz
    e.stiffness = d


def capsula(a, b, r, d=DUREZA):
    # tubo de radio r entre a y b
    a, b = Vector(a), Vector(b)
    e = mb.elements.new()
    e.type = "CAPSULE"
    e.co = (a + b) / 2
    e.radius = r * K(d)
    e.size_x = (b - a).length / 2
    e.rotation = Vector((1, 0, 0)).rotation_difference((b - a).normalized())
    e.stiffness = d


def hueco(c, r, d=2.0):
    # bola negativa: quita material (cuencas de los ojos)
    e = mb.elements.new()
    e.type = "BALL"
    e.co = c
    e.radius = r * K(d)
    e.stiffness = d
    e.use_negative = True


# tronco
elip((0, 0.008, 0.935), 0.112, 0.085, 0.085, 2) # pelvis (de chico: estrecha)
elip((0, 0.0, 1.05), 0.108, 0.074, 0.1, 2) # cintura
elip((0, -0.002, 1.17), 0.132, 0.084, 0.1, 2) # costillas
elip((0, 0.006, 1.29), 0.162, 0.083, 0.07, 2) # pecho alto y hombros (anchos)
elip((0, 0.014, 1.385), 0.13, 0.062, 0.055) # trapecio (sube la línea de los hombros: cuello más corto)
capsula((0, 0.022, 1.36), (0, 0.02, 1.5), 0.045) # cuello largo, metido detrás de la mandíbula
# cabeza semirrealista (hoja de referencia del héroe): cráneo alargado, cara larga, mandíbula marcada,
# nariz recta y cuencas de los ojos. Ojos a media altura de la cabeza (z 1.597).
# Aquí solo la forma lisa; los detalles (nariz, cuencas, labios...) se esculpen después en «esculpir_cara».
elip((0, 0.01, 1.614), 0.075, 0.09, 0.09, 2) # cráneo
elip((0, -0.024, 1.574), 0.06, 0.064, 0.066, 2) # cara larga y estrecha, de la frente a la barbilla
elip((0, -0.004, 1.548), 0.046, 0.05, 0.03, 2) # ancho de la mandíbula
elip((0, -0.045, 1.522), 0.025, 0.03, 0.03, 2) # parte baja de la cara: de la nariz a la barbilla, sin hocico
elip((0, -0.054, 1.502), 0.013, 0.018, 0.015, 2) # barbilla fina, en punta
for s in (1, -1): # línea de la mandíbula: recta, de debajo de la oreja a la barbilla
    capsula((s * 0.05, 0.012, 1.552), (s * 0.013, -0.056, 1.493), 0.011, 2)
for s in (1, -1):
    X = lambda x: x * s
    elip((X(0.055), 0.032, 0.885), 0.06, 0.058, 0.068) # glúteo
    elip((X(0.068), -0.036, 1.27), 0.068, 0.026, 0.045) # pectoral (plano)
    elip((X(0.08), 0.006, 1.586), 0.008, 0.018, 0.029) # oreja
    # brazo
    elip((X(0.178), 0.0, 1.356), 0.062, 0.055, 0.056) # hombro
    capsula((X(0.17), 0, 1.36), (X(0.43), 0.004, 1.36), 0.038) # brazo
    elip((X(0.29), -0.004, 1.358), 0.088, 0.042, 0.042) # bíceps
    bola((X(0.43), 0.006, 1.36), 0.034) # codo
    capsula((X(0.43), 0.004, 1.36), (X(0.66), 0, 1.358), 0.028) # antebrazo
    elip((X(0.5), 0.0, 1.36), 0.075, 0.038, 0.036) # músculo del antebrazo
    elip((X(0.712), -0.004, 1.355), 0.046, 0.042, 0.015) # palma
    # pulgar
    capsula((X(0.688), -0.026, 1.35), (X(0.715), -0.048, 1.346), 0.011)
    capsula((X(0.715), -0.048, 1.346), (X(0.758), -0.072, 1.341), 0.0085)
    # dedos
    for y, x0, lg in ((-0.031, 0.748, 0.083), (-0.01, 0.752, 0.09), (0.011, 0.748, 0.085), (0.031, 0.742, 0.068)):
        capsula((X(x0), y, 1.355), (X(x0 + lg * 0.55), y, 1.355), 0.0088, 4)
        capsula((X(x0 + lg * 0.55), y, 1.355), (X(x0 + lg - 0.007), y, 1.354), 0.0075, 4)
    # pierna
    capsula((X(0.09), 0.0, 0.9), (X(0.095), -0.003, 0.5), 0.05) # muslo
    elip((X(0.088), -0.004, 0.76), 0.066, 0.068, 0.16) # músculo del muslo
    bola((X(0.095), -0.008, 0.5), 0.044) # rodilla
    capsula((X(0.095), 0.0, 0.5), (X(0.1), 0.016, 0.1), 0.035) # espinilla
    elip((X(0.097), 0.02, 0.38), 0.046, 0.048, 0.11) # gemelo
    bola((X(0.1), 0.016, 0.085), 0.031) # tobillo
    elip((X(0.1), -0.035, 0.04), 0.04, 0.1, 0.034) # pie
    bola((X(0.1), 0.03, 0.042), 0.033) # talón
    elip((X(0.1), -0.115, 0.022), 0.038, 0.04, 0.02) # dedos del pie

# a malla de una pieza, suavizada y más ligera
bpy.context.view_layer.update()
pj.activo(MB)
bpy.ops.object.convert(target="MESH")
o = bpy.context.active_object
o.name = o.data.name = "Cuerpo"
for mb_ in list(bpy.data.metaballs):
    bpy.data.metaballs.remove(mb_)
m = o.modifiers.new("Suavizar", "SMOOTH")
m.factor = 0.6
m.iterations = 4
bpy.ops.object.modifier_apply(modifier=m.name)


def esculpir_cara(o):
    # Esculpe la cara empujando la malla (como el pincel de esculpir): cada rasgo es una «colina» o un
    # «hoyo» suave (campana de Gauss) que mueve los vértices hacia fuera o hacia dentro.
    import bmesh, math
    g = lambda a, b: math.exp(-(a * a + b * b))
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.normal_update()
    for v in bm.verts:
        c, n = v.co, v.normal
        if c.z < 1.47 or c.z > 1.66 or c.y > 0.05:
            continue
        x, z, ax = c.x, c.z, abs(c.x)
        frente = max(0.0, -n.y) # 1 en la cara, 0 en los lados
        d = 0.0
        # cara anime (tutorial de caras anime): plano de delante casi liso, ojos sobre un plano poco hundido,
        # sin labios en volumen (la boca va dibujada) y de la nariz a la barbilla en línea recta
        d -= 0.003 * g((ax - 0.031) / 0.016, (z - 1.597) / 0.011) * frente # ojos: plano apenas hundido
        d += 0.0022 * g(x / 0.032, (z - 1.614) / 0.0055) * frente # arco de las cejas
        d += 0.002 * g((ax - 0.05) / 0.011, (z - 1.583) / 0.009) # pómulos altos
        d -= 0.0015 * g((ax - 0.05) / 0.011, (z - 1.553) / 0.012) # mejilla un poco hundida (solo a los lados)
        d += 0.005 * g((ax - 0.056) / 0.01, (z - 1.527) / 0.016) * max(0.0, abs(n.x)) # ángulo de la mandíbula
        d -= 0.003 * g((ax - 0.066) / 0.012, (z - 1.618) / 0.014) # sienes
        v.co += n * d
        # nariz recta: un caballete que sale hacia delante desde entre los ojos hasta la punta
        if frente > 0.5 and ax < 0.03 and 1.535 < z < 1.61:
            t = min(1.0, max(0.0, (1.607 - z) / 0.054))
            # nariz anime: una cuña pequeña y en punta (sin aletas)
            h = 0.013 * t ** 1.6 if z > 1.553 else 0.013 * max(0.0, (z - 1.543) / 0.01) ** 0.7
            ancho = 0.0035 + 0.004 * t
            nz = h * math.exp(-(x / ancho) ** 2)
            v.co.y -= nz
    bm.to_mesh(o.data)
    bm.free()


esculpir_cara(o)
tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
m = o.modifiers.new("Aligerar", "DECIMATE")
m.ratio = min(1.0, 90000 / tris) # algo más de detalle: la cara tiene nariz, labios y cuencas
bpy.ops.object.modifier_apply(modifier=m.name)
o.data.validate() # limpia caras rotas que deja el aligerado
bpy.ops.object.shade_smooth()
# piel pálida con sombra de corte limpio (cel shading, como el resultado del tutorial)
PIEL = pj.toon("Piel", (0.96, 0.84, 0.79), sombra=(0.8, 0.6, 0.6), brillo=0.06)
for n in PIEL.node_tree.nodes:
    if n.type == "VALTORGB" and abs(n.color_ramp.elements[1].position - 0.42) < 0.001: # la rampa de luz y sombra
        n.color_ramp.elements[1].position = 0.3
o.data.materials.append(PIEL)

# atar al esqueleto con pesos automáticos
esq = bpy.data.objects["Esqueleto"]
for s in bpy.context.selected_objects:
    s.select_set(False)
o.select_set(True)
esq.select_set(True)
bpy.context.view_layer.objects.active = esq
pelo = [b for b in esq.data.bones if b.name.startswith("Pelo_")] # los huesos del pelo no mueven la piel
for b in pelo:
    b.use_deform = False
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
for b in pelo:
    b.use_deform = True
for e in [e for e in bpy.data.objects if e.name == "Centro_cara"]: # resto de una versión anterior
    bpy.data.objects.remove(e, do_unlink=True)
print("CUERPO", len(o.data.vertices), "vértices,", len(o.vertex_groups), "grupos de pesos")
pj.view("FRONT", center=(0, 0, 0.88), dist=2.4, shading="SOLID")
