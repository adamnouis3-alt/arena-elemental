# ROPA SIMPLE (harapos): cada prenda es una copia de la piel separada hacia fuera, así se ajusta sola al
# cuerpo, se dobla con el esqueleto (copia sus pesos) y no deja huecos. Los bordes van rotos.
# Prendas: camisa vieja de lino, pantalón marrón por media pierna, faja de tela, vendas y zapatos.
import bpy, bmesh, sys
sys.path.insert(0, bpy.path.abspath("//scripts")) # junto al .blend
import pj
from mathutils import Matrix, Vector, noise

pj.run("reposo")
CUERPO = bpy.data.objects["Cuerpo"]
for o in [o for o in bpy.data.objects if o.name.startswith("Ropa_")]:
    bpy.data.objects.remove(o, do_unlink=True)


def roto(p, escala=18.0, fuerza=0.03):
    # borde irregular: ruido que sube y baja el corte
    return noise.noise(p * escala) * fuerza + noise.noise(p * escala * 3.1) * fuerza * 0.4


def prenda(nombre, dentro, separa, col, grosor=0.0025, sombra=None, tela=None):
    # copia la piel, deja solo las caras de la zona, la separa del cuerpo y le da grosor y contorno
    o = CUERPO.copy()
    o.data = CUERPO.data.copy()
    o.name = o.data.name = nombre
    pj.link(o)
    for m in list(o.modifiers):
        if m.type != "ARMATURE":
            o.modifiers.remove(m)
    me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    fuera = [f for f in bm.faces if not dentro(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=fuera, context="FACES")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * separa(v.co)
    # suaviza un poco: la tela no marca cada bulto del cuerpo
    bmesh.ops.smooth_vert(bm, verts=bm.verts[:], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    me.materials.append(pj.toon(nombre, col, sombra=sombra, brillo=0.06))
    if tela: # tela simulada: lo de arriba va sujeto al esqueleto; lo de abajo cuelga, se mueve y choca con el cuerpo
        vg = o.vertex_groups.new(name="Sujeta")
        for v in me.vertices:
            vg.add([v.index], tela(v.co), "REPLACE")
        cl = o.modifiers.new("Tela", "CLOTH")
        st = cl.settings
        st.quality = 8
        st.mass = 0.15
        st.tension_stiffness = st.compression_stiffness = 12
        st.bending_stiffness = 0.4
        st.air_damping = 1.5
        st.vertex_group_mass = "Sujeta"
        st.pin_stiffness = 1.0
        cl.collision_settings.distance_min = 0.006
        cl.collision_settings.collision_quality = 3
        cl.point_cache.frame_start, cl.point_cache.frame_end = 1, 250
    s = o.modifiers.new("Grosor", "SOLIDIFY")
    s.thickness = grosor
    s.offset = -1.0
    pj.contorno(o, 0.0018)
    return o


def pierna_o_tronco(p):
    return abs(p.x) < 0.26


# camisa de lino vieja: ancha abajo, cuello abierto, mangas cortas rotas
def camisa(p):
    if p.z < 0.86 + roto(p, fuerza=0.035):
        return False
    cuello = 1.415 + roto(p, 30, 0.006) # cuello de la camisa más alto: tapa la base del cuello
    if p.y < -0.01 and abs(p.x) < 0.065:
        cuello -= 0.055 * (1 - abs(p.x) / 0.065) # escote en pico
    if p.z > cuello:
        return False
    return abs(p.x) < 0.33 + roto(p, 22, 0.03) # mangas hasta encima del codo


def entre(v, a, b):
    # 0 en a, 1 en b (recortado)
    return max(0.0, min(1.0, (v - a) / (b - a)))


# sujeción de la camisa: hombros y pecho firmes; el bajo y el final de las mangas, sueltos
prenda("Ropa_camisa", camisa, lambda c: (0.018 if abs(c.x) > 0.13 else 0.012) + 0.03 * entre(c.z, 1.02, 0.86) + 0.012 * entre(abs(c.x), 0.22, 0.32),
       (0.8, 0.74, 0.62), 0.003, sombra=(0.55, 0.47, 0.45),
       tela=lambda c: min(entre(c.z, 0.96, 1.04), max(0.12, entre(abs(c.x), 0.3, 0.22))))
# pantalón marrón ancho, roto a media pierna: cintura sujeta, perneras que se balancean
prenda("Ropa_pantalon", lambda p: pierna_o_tronco(p) and 0.3 + roto(p, 16, 0.035) < p.z < 0.965,
       lambda c: 0.009 + 0.02 * entre(c.z, 0.62, 0.32), (0.36, 0.26, 0.19), 0.003,
       tela=lambda c: 1.0 if c.z > 0.86 else 0.25 + 0.6 * entre(c.z, 0.55, 0.86))
# faja de tela atada a la cintura
prenda("Ropa_faja", lambda p: pierna_o_tronco(p) and 0.915 + roto(p, 12, 0.012) < p.z < 0.985 + roto(p, 12, 0.008),
       lambda c: 0.036, (0.42, 0.14, 0.12), 0.004)


# nudo de la faja con dos colas de tela que cuelgan de la cadera y se mueven al andar
def cola_faja():
    ESQ = bpy.data.objects["Esqueleto"]
    ok, p, n, i = CUERPO.ray_cast(Vector((0.085, -0.4, 0.945)), Vector((0, 1, 0)))
    nudo = p + Vector((0, -0.04, 0)) if ok else Vector((0.085, -0.13, 0.945))
    bm = bmesh.new()
    filas = []
    for (dx, largo, ancho) in ((-0.012, 0.27, 0.05), (0.018, 0.21, 0.045)):
        NF, NC = 16, 4
        f = []
        for r in range(NF + 1):
            t = r / NF
            w = ancho * (1 - 0.35 * t)
            c = nudo + Vector((dx + 0.03 * t * (1 if dx > 0 else -0.5), -0.004 * t, -largo * t))
            f.append([bm.verts.new(c + Vector((w * (k / NC - 0.5), 0, 0))) for k in range(NC + 1)])
        for r in range(NF):
            for k in range(NC):
                bm.faces.new((f[r][k], f[r][k + 1], f[r + 1][k + 1], f[r + 1][k]))
        filas.append(f)
    # el nudo: una bola aplastada de la misma tela
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.022,
                              matrix=Matrix.Translation(nudo) @ Matrix.Diagonal((1.2, 0.7, 0.9, 1)))
    me = bpy.data.meshes.new("Ropa_faja_nudo")
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    o = pj.link(bpy.data.objects.new("Ropa_faja_nudo", me))
    for f in me.polygons:
        f.use_smooth = True
    me.materials.append(bpy.data.materials["Ropa_faja"])
    cad = o.vertex_groups.new(name="Hips")
    cad.add(list(range(len(me.vertices))), 1.0, "REPLACE")
    su = o.vertex_groups.new(name="Sujeta")
    for v in me.vertices: # sujeto arriba (en el nudo) y suelto abajo
        su.add([v.index], entre(v.co.z, nudo.z - 0.05, nudo.z - 0.005), "REPLACE")
    o.parent = ESQ
    o.modifiers.new("Esqueleto", "ARMATURE").object = ESQ
    cl = o.modifiers.new("Tela", "CLOTH")
    st = cl.settings
    st.quality = 8
    st.mass = 0.1
    st.tension_stiffness = st.compression_stiffness = 10
    st.bending_stiffness = 0.2
    st.air_damping = 1.5
    st.vertex_group_mass = "Sujeta"
    cl.collision_settings.distance_min = 0.006
    cl.point_cache.frame_start, cl.point_cache.frame_end = 1, 250
    s = o.modifiers.new("Grosor", "SOLIDIFY")
    s.thickness = 0.003
    pj.contorno(o, 0.0018)


cola_faja()
# vendas en antebrazos y manos (sin dedos) y en las espinillas
prenda("Ropa_vendas_brazos", lambda p: 0.47 + roto(p, 25, 0.015) < abs(p.x) < 0.718 and p.z > 1.3, lambda c: 0.005, (0.86, 0.82, 0.72), 0.002,
       sombra=(0.6, 0.55, 0.55))
prenda("Ropa_vendas_piernas", lambda p: pierna_o_tronco(p) and 0.095 < p.z < 0.34 + roto(p, 25, 0.012), lambda c: 0.006, (0.82, 0.78, 0.68), 0.002,
       sombra=(0.58, 0.52, 0.52))
# zapatos sencillos de cuero
prenda("Ropa_zapatos", lambda p: p.z < 0.11, lambda c: 0.007, (0.3, 0.2, 0.13), 0.004)

# el cuerpo es un objeto de choque: la tela no lo atraviesa (va antes del contorno para no contar la línea)
for n in ("Contorno", "Choque"):
    if CUERPO.modifiers.get(n):
        CUERPO.modifiers.remove(CUERPO.modifiers[n])
ch = CUERPO.modifiers.new("Choque", "COLLISION")
CUERPO.collision.thickness_outer = 0.004
CUERPO.collision.damping = 0.5
pj.contorno(CUERPO, 0.0012) # línea fina, como en la referencia
pj.view("FRONT", center=(0, 0, 0.88), dist=2.3, shading="MATERIAL")
