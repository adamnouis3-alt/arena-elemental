# ESPADA MALDITA: hoja negra dentada con una grieta violeta que brilla, guarda con alas de pinchos,
# gema violeta, empuñadura de cuero y pomo en punta. Medidas en metros; la hoja apunta a +Z.
import bpy, bmesh, math, sys
sys.path.insert(0, bpy.path.abspath("//heroe_oscuro_scripts")) # junto al .blend
import util
from mathutils import Vector, Matrix

# borra una espada anterior
for o in [o for o in bpy.data.objects if o.name.startswith("Espada")]:
    bpy.data.objects.remove(o, do_unlink=True)

M_HOJA = util.mat("Espada_metal_negro", (0.025, 0.02, 0.035), metal=0.85, rough=0.3)
M_FILO = util.mat("Espada_filo", (0.18, 0.16, 0.22), metal=1.0, rough=0.2)
M_LUZ = util.mat("Espada_luz_violeta", (0.35, 0.05, 0.9), emit=(0.42, 0.06, 1.0), strength=2.2)
M_PLATA = util.mat("Espada_plata", (0.55, 0.55, 0.6), metal=1.0, rough=0.25)
M_CUERO = util.mat("Espada_cuero", (0.03, 0.025, 0.03), rough=0.8)

LARGO = 1.15 # hoja


def ancho(z, lado=1):
    # media anchura: hoja ancha que se estrecha hacia la punta; en cada filo, pinchos en diente de sierra
    # que suben poco a poco y caen de golpe (apuntan hacia la punta, como garfios), de tamaños distintos
    k = z / LARGO
    base = 0.085 * (1 - k) ** 0.7 + 0.004
    paso = 0.085 if lado > 0 else 0.1 # cada filo con su ritmo: no quedan simétricos
    f = ((z + (0.0 if lado > 0 else 0.04)) / paso) % 1.0
    n = int((z + (0.0 if lado > 0 else 0.04)) / paso)
    tam = (0.75 + 0.5 * ((n * 37) % 7) / 6.0) # cada pincho con su tamaño
    diente = 0.0
    if 0.05 < k < 0.9:
        diente = 0.055 * tam * (1 - k * 0.75) * f ** 2.2
    return base + diente

def hoja(nombre, escala_w, grosor, mat, delante=0.0):
    me = bpy.data.meshes.new(nombre)
    bm = bmesh.new()
    n = 240
    anillos = []
    for i in range(n):
        z = LARGO * i / n
        wl = ancho(z, -1) * escala_w
        w = ancho(z, 1) * escala_w
        t = grosor * (1 - 0.6 * z / LARGO)
        r = [bm.verts.new((-wl, delante, z)), bm.verts.new((0, t + delante, z)),
             bm.verts.new((w, delante, z)), bm.verts.new((0, -t + delante, z))]
        anillos.append(r)
    punta = bm.verts.new((0, delante, LARGO + 0.06))
    for a, b in zip(anillos, anillos[1:]):
        for j in range(4):
            bm.faces.new((a[j], a[(j + 1) % 4], b[(j + 1) % 4], b[j]))
    for j in range(4):
        bm.faces.new((anillos[-1][j], anillos[-1][(j + 1) % 4], punta))
    bm.faces.new(list(reversed(anillos[0])))
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(nombre, me)
    me.materials.append(mat)
    util.link(o, "Espada")
    return o


def caja(nombre, size, loc, mat, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = nombre
    o.scale = size
    o.data.materials.append(mat)
    util.link(o, "Espada")
    return o


def cono(nombre, r, h, loc, rot, mat, v=4):
    bpy.ops.mesh.primitive_cone_add(vertices=v, radius1=r, depth=h, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = nombre
    o.data.materials.append(mat)
    util.link(o, "Espada")
    return o


partes = []
partes.append(hoja("Espada_hoja", 1.0, 0.014, M_HOJA))
partes.append(hoja("Espada_filo", 1.08, 0.006, M_FILO)) # el filo sobresale un poco: canto claro
partes.append(hoja("Espada_grieta", 0.22, 0.0165, M_LUZ)) # la grieta violeta del centro, por los dos lados
# grietas violetas que salen de la grieta central hacia los filos, en las dos caras
import random
rnd = random.Random(7)
for i in range(16):
    z = 0.08 + i * 0.058
    s = 1 if i % 2 else -1
    largo = ancho(z, s) * rnd.uniform(0.5, 0.85)
    for cara in (1, -1):
        g = caja("Espada_grieta_r%d_%d" % (i, cara), (largo, 0.003, 0.006), (s * largo * 0.5, cara * 0.0125 * (1 - 0.6 * z / LARGO), z + 0.02), M_LUZ, rot=(0, s * -0.5, 0))
        partes.append(g)
# guarda: barra, alas de pinchos hacia arriba y hacia fuera, anillo con gema
partes.append(caja("Espada_guarda", (0.30, 0.05, 0.04), (0, 0, -0.01), M_HOJA))
for s in (-1, 1):
    partes.append(cono("Espada_ala%d" % s, 0.03, 0.2, (s * 0.17, 0, 0.05), (0, s * -0.75, 0), M_HOJA))
    partes.append(cono("Espada_pincho%d" % s, 0.018, 0.12, (s * 0.1, 0, 0.07), (0, s * -0.3, 0), M_HOJA))
    partes.append(cono("Espada_garfio%d" % s, 0.015, 0.1, (s * 0.15, 0, -0.06), (0, s * -2.4, 0), M_PLATA))
bpy.ops.mesh.primitive_torus_add(major_radius=0.045, minor_radius=0.012, location=(0, 0, 0.0), rotation=(math.pi / 2, 0, 0))
anillo = bpy.context.active_object
anillo.name = "Espada_anillo"
anillo.data.materials.append(M_PLATA)
util.link(anillo, "Espada")
partes.append(anillo)
bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.028, location=(0, 0, 0.0))
gema = bpy.context.active_object
gema.name = "Espada_gema"
gema.scale = (1, 0.6, 1.3)
gema.data.materials.append(M_LUZ)
util.link(gema, "Espada")
partes.append(gema)
# empuñadura con tiras, y pomo en punta
bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.02, depth=0.24, location=(0, 0, -0.15))
mango = bpy.context.active_object
mango.name = "Espada_mango"
mango.data.materials.append(M_CUERO)
util.link(mango, "Espada")
partes.append(mango)
for i in range(4):
    bpy.ops.mesh.primitive_torus_add(major_radius=0.021, minor_radius=0.004, location=(0, 0, -0.06 - i * 0.055))
    t = bpy.context.active_object
    t.name = "Espada_tira%d" % i
    t.data.materials.append(M_PLATA)
    util.link(t, "Espada")
    partes.append(t)
partes.append(cono("Espada_pomo", 0.032, 0.1, (0, 0, -0.32), (math.pi, 0, 0), M_HOJA))
bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.014, location=(0, 0, -0.275))
pg = bpy.context.active_object
pg.name = "Espada_gema_pomo"
pg.data.materials.append(M_LUZ)
util.link(pg, "Espada")
partes.append(pg)

# todo en un objeto, con el origen en el agarre (donde va la mano)
bpy.ops.object.select_all(action="DESELECT")
for o in partes:
    o.select_set(True)
bpy.context.view_layer.objects.active = partes[0]
bpy.ops.object.join()
esp = bpy.context.active_object
esp.name = "Espada"
bpy.context.scene.cursor.location = (0, 0, -0.15)
bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
bpy.context.scene.cursor.location = (0, 0, 0)
esp.location = (0.75, 0, 0.5) # de pie al lado del personaje para verla
bpy.ops.object.shade_flat()
print("ESPADA", esp.dimensions[:])
bpy.ops.object.select_all(action="DESELECT")
esp.select_set(True)
util.view("FRONT", sel=[esp])
