# Kit de arquitectura japonesa antigua para la planta 2 (Isla de los Cuatro Clanes).
# Todo se construye por código con piezas sencillas: zócalo de piedra, entramado de madera, muros de
# yeso, celosías de papel, tatami, tejados curvos de teja y estandartes con el emblema de cada clan.
# Los edificios tienen interior: puerta abierta, suelo, techo y muebles, para entrar y salir.
# Medidas en metros (el héroe mide ~1,7 m): puertas de 2,2 m de alto, techos a ~3 m.
# Uso (desde la raíz del repositorio):
#   blender -b --python artwork/edificios/scripts/japones.py -- casa norte artwork/edificios/capturas
#   (edificio: casa | todo · clan: norte | oeste | este · carpeta de capturas)
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix

# ------------------------------------------------------------------ paletas por clan
# Colores sacados de las banderas: Norte azul con copo de nieve, Oeste negro con tomoe, Este rojo con hoja sobre luna.
# Cambian madera, lacas (acento), tejas y telas; el yeso blanco y la piedra son iguales en los tres.
PAL = {
    "norte": {"madera": (0.045, 0.055, 0.085), "acento": (0.05, 0.10, 0.30), "yeso": (0.80, 0.79, 0.76),
              "piedra": (0.30, 0.29, 0.28), "teja": (0.038, 0.048, 0.08), "tela": (0.02, 0.035, 0.12),
              "emblema": "copo", "mon": (0.78, 0.82, 0.92), "luna": (0.30, 0.40, 0.70)},
    "oeste": {"madera": (0.032, 0.029, 0.028), "acento": (0.014, 0.013, 0.013), "yeso": (0.78, 0.77, 0.74),
              "piedra": (0.31, 0.30, 0.28), "teja": (0.035, 0.035, 0.04), "tela": (0.018, 0.018, 0.02),
              "emblema": "tomoe", "mon": (0.55, 0.53, 0.52), "luna": (0.30, 0.29, 0.28)},
    "este": {"madera": (0.10, 0.03, 0.03), "acento": (0.42, 0.025, 0.035), "yeso": (0.80, 0.77, 0.75),
             "piedra": (0.30, 0.28, 0.28), "teja": (0.085, 0.025, 0.028), "tela": (0.30, 0.015, 0.03),
             "emblema": "hoja", "mon": (0.80, 0.74, 0.70), "luna": (0.72, 0.06, 0.07)},
}

_mats = {}


def limpiar():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()


# ------------------------------------------------------------------ materiales
def _bsdf(m):
    return m.node_tree.nodes.get("Principled BSDF")


def mat(nombre, color, rough=0.8, tipo="liso", emision=0.0):
    key = (nombre, tuple(round(c, 3) for c in color), tipo)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    nt = m.node_tree
    b = _bsdf(m)
    b.inputs["Roughness"].default_value = rough
    col = (*color, 1.0)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    if tipo == "madera":  # vetas: ruido estirado a lo largo de la pieza
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (1.0, 1.0, 14.0)
        no = nt.nodes.new("ShaderNodeTexNoise")
        no.inputs["Scale"].default_value = 3.0
        no.inputs["Detail"].default_value = 6.0
        nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
        nt.links.new(mp.outputs["Vector"], no.inputs["Vector"])
        cr = nt.nodes.new("ShaderNodeValToRGB")
        cr.color_ramp.elements[0].color = (color[0] * 0.6, color[1] * 0.6, color[2] * 0.6, 1)
        cr.color_ramp.elements[1].color = (min(1, color[0] * 1.5), min(1, color[1] * 1.5), min(1, color[2] * 1.5), 1)
        nt.links.new(no.outputs["Fac"], cr.inputs["Fac"])
        nt.links.new(cr.outputs["Color"], b.inputs["Base Color"])
    elif tipo == "piedra":  # sillares irregulares: voronoi con bordes oscuros
        vo = nt.nodes.new("ShaderNodeTexVoronoi")
        vo.feature = "DISTANCE_TO_EDGE"
        vo.inputs["Scale"].default_value = 2.2
        nt.links.new(tc.outputs["Object"], vo.inputs["Vector"])
        cr = nt.nodes.new("ShaderNodeValToRGB")
        cr.color_ramp.elements[0].position = 0.0
        cr.color_ramp.elements[0].color = (color[0] * 0.35, color[1] * 0.35, color[2] * 0.35, 1)
        cr.color_ramp.elements[1].position = 0.06
        cr.color_ramp.elements[1].color = col
        nt.links.new(vo.outputs["Distance"], cr.inputs["Fac"])
        no = nt.nodes.new("ShaderNodeTexNoise")
        no.inputs["Scale"].default_value = 6.0
        mx = nt.nodes.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"
        mx.inputs[0].default_value = 0.35
        nt.links.new(cr.outputs["Color"], mx.inputs[6])
        nt.links.new(no.outputs["Color"], mx.inputs[7])
        nt.links.new(mx.outputs[2], b.inputs["Base Color"])
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = 0.5
        nt.links.new(vo.outputs["Distance"], bp.inputs["Height"])
        nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    elif tipo == "teja":  # tejas curvas: columnas que bajan por la pendiente (U) e hiladas (V), sobre la UV
        wv = nt.nodes.new("ShaderNodeTexWave")
        wv.wave_profile = "SIN"
        wv.inputs["Scale"].default_value = 2.6
        wv.bands_direction = "X"
        nt.links.new(tc.outputs["UV"], wv.inputs["Vector"])
        hl = nt.nodes.new("ShaderNodeTexWave")
        hl.wave_profile = "SAW"
        hl.inputs["Scale"].default_value = 1.6
        hl.bands_direction = "Y"
        nt.links.new(tc.outputs["UV"], hl.inputs["Vector"])
        mx = nt.nodes.new("ShaderNodeMath")
        mx.operation = "MULTIPLY"
        nt.links.new(wv.outputs["Fac"], mx.inputs[0])
        sq = nt.nodes.new("ShaderNodeMath")
        sq.operation = "POWER"
        sq.inputs[1].default_value = 0.25
        nt.links.new(hl.outputs["Fac"], sq.inputs[0])
        nt.links.new(sq.outputs[0], mx.inputs[1])
        cr = nt.nodes.new("ShaderNodeValToRGB")
        cr.color_ramp.elements[0].color = (color[0] * 0.45, color[1] * 0.45, color[2] * 0.45, 1)
        cr.color_ramp.elements[1].color = (color[0] * 1.6, color[1] * 1.6, color[2] * 1.7, 1)
        nt.links.new(mx.outputs[0], cr.inputs["Fac"])
        nt.links.new(cr.outputs["Color"], b.inputs["Base Color"])
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = 0.6
        nt.links.new(mx.outputs[0], bp.inputs["Height"])
        nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    elif tipo == "tatami":  # fibras finas
        wv = nt.nodes.new("ShaderNodeTexWave")
        wv.inputs["Scale"].default_value = 60.0
        wv.inputs["Distortion"].default_value = 0.6
        nt.links.new(tc.outputs["Object"], wv.inputs["Vector"])
        cr = nt.nodes.new("ShaderNodeValToRGB")
        cr.color_ramp.elements[0].color = (color[0] * 0.8, color[1] * 0.8, color[2] * 0.8, 1)
        cr.color_ramp.elements[1].color = col
        nt.links.new(wv.outputs["Fac"], cr.inputs["Fac"])
        nt.links.new(cr.outputs["Color"], b.inputs["Base Color"])
    else:
        b.inputs["Base Color"].default_value = col
    if emision > 0:
        b.inputs["Emission Color"].default_value = col
        b.inputs["Emission Strength"].default_value = emision
    _mats[key] = m
    return m


# Texturas fotográficas CC0 de ambientCG (2K): color, relieve (NormalGL) y rugosidad, en artwork/edificios/texturas.
TEX_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "texturas")
# metros que ocupa una repetición de la textura, por material (las UV se calculan en metros)
ESCALA = {"madera": 2.0, "acento": 2.0, "suelo": 2.0, "yeso": 2.5, "piedra": 4.0, "teja": 2.5, "tela": 1.0,
          "mon": 1.0, "cumbre": 1.5, "papel": 0.8, "aviso": 0.8, "tatami": 1.0, "borde_tatami": 0.6, "cuerda": 0.6, "bambu": 1.2,
          "laca": 1.5, "laca_roja": 1.5, "tierra": 2.0, "barro": 0.6, "blanco": 1.0, "morado": 1.0}
_medias = {}


def _media(ruta):
    """Color medio (lineal) de una textura, para teñirla con el color exacto de la paleta del clan."""
    if ruta in _medias:
        return _medias[ruta]
    import numpy as np
    im = bpy.data.images.load(ruta, check_existing=False)
    im.scale(64, 64)
    px = np.empty(64 * 64 * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    rgb = px.reshape(-1, 4)[:, :3]
    m = tuple(float(v) for v in rgb.mean(0))  # Blender ya da los píxeles en lineal
    bpy.data.images.remove(im)
    _medias[ruta] = m
    return m


def mat_foto(nombre, tex, tinte=None, desat=1.0, rough=1.0, emision=0.0, relieve=1.0):
    """Material PBR con texturas de foto. tinte: color (lineal) que tendrá de media; desat: cuánto color propio
    de la foto se quita antes de teñir (1 = todo); rough: multiplica la rugosidad (laca < 1)."""
    if nombre in _mats:
        return _mats[nombre]
    base = os.path.join(TEX_DIR, tex, tex + "_2K-JPG_")
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    nt = m.node_tree
    b = _bsdf(m)

    def img(sufijo, color=True):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(base + sufijo + ".jpg", check_existing=True)
        if not color:
            n.image.colorspace_settings.name = "Non-Color"
        return n
    c = img("Color")
    out = c.outputs["Color"]
    if tinte is not None:
        mr, mg, mb = _media(base + "Color.jpg")
        lum = 0.2126 * mr + 0.7152 * mg + 0.0722 * mb
        md = [v * (1 - desat) + lum * desat for v in (mr, mg, mb)]
        hs = nt.nodes.new("ShaderNodeHueSaturation")
        hs.inputs["Saturation"].default_value = 1.0 - desat
        nt.links.new(out, hs.inputs["Color"])
        mx = nt.nodes.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"
        mx.inputs[0].default_value = 1.0
        nt.links.new(hs.outputs["Color"], mx.inputs[6])
        mx.inputs[7].default_value = (*[min(6.0, tinte[i] / max(md[i], 1e-3)) for i in range(3)], 1.0)
        out = mx.outputs[2]
    nt.links.new(out, b.inputs["Base Color"])
    r = img("Roughness", False)
    if rough != 1.0:
        mm = nt.nodes.new("ShaderNodeMath")
        mm.operation = "MULTIPLY"
        mm.inputs[1].default_value = rough
        nt.links.new(r.outputs["Color"], mm.inputs[0])
        nt.links.new(mm.outputs[0], b.inputs["Roughness"])
    else:
        nt.links.new(r.outputs["Color"], b.inputs["Roughness"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = relieve
    nt.links.new(img("NormalGL", False).outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    if emision > 0:
        nt.links.new(out, b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = emision
    _mats[nombre] = m
    return m


class Mats:
    def __init__(s, clan):
        p = PAL[clan]
        s.p = p
        s.madera = mat_foto("madera", "Wood049", p["madera"], 1.0)
        lacado = p["acento"] != p["madera"]  # el Este laca los pilares de rojo: menos rugoso, veta suave
        s.acento = mat_foto("acento", "Wood049", p["acento"], 1.0, 0.45 if lacado else 1.0, relieve=0.4 if lacado else 1.0)
        s.yeso = mat_foto("yeso", "Plaster001", p["yeso"], 1.0, relieve=0.6)
        s.piedra = mat_foto("piedra", "PavingStones153", p["piedra"], 0.8)
        s.teja = mat_foto("teja", "RoofingTiles014A", p["teja"], 1.0, 0.8)
        s.cumbre = mat_foto("cumbre", "Plaster001", tuple(c * 0.8 for c in p["teja"]), 1.0, 0.7, relieve=0.8)  # caballetes y remates
        s.tela = mat_foto("tela", "Fabric061", p["tela"], 1.0)
        s.mon = mat_foto("mon", "Fabric061", p["mon"], 1.0)
        s.luna = mat_foto("luna", "Fabric061", p["luna"], 1.0)  # disco detrás de la hoja del Este
        s.papel = mat_foto("papel", "Paper001", (0.95, 0.85, 0.62), 1.0, emision=1.2, relieve=0.3)  # celosías con luz detrás
        s.aviso = mat_foto("aviso", "Paper001", (0.86, 0.82, 0.70), 1.0, relieve=0.5)
        s.tatami = mat_foto("tatami", "Tatami001", (0.50, 0.47, 0.26), 0.3)
        s.borde = mat_foto("borde_tatami", "Fabric061", (0.04, 0.05, 0.04), 1.0)
        s.suelo = mat_foto("suelo", "Planks037A", (0.16, 0.10, 0.06), 0.4)
        s.cuerda = mat_foto("cuerda", "Rope001", (0.62, 0.52, 0.32), 0.5)
        s.bambu = mat_foto("bambu", "Bamboo001A", (0.5, 0.44, 0.24), 0.75)
        s.laca = mat_foto("laca", "Wood049", (0.012, 0.010, 0.010), 1.0, 0.35, relieve=0.2)
        s.laca_roja = mat_foto("laca_roja", "Wood049", (0.32, 0.02, 0.025), 1.0, 0.35, relieve=0.2)
        s.tierra = mat_foto("tierra", "Plaster001", (0.15, 0.11, 0.075), 1.0, relieve=1.0)
        s.barro = mat_foto("barro", "Plaster001", (0.20, 0.09, 0.045), 1.0, 0.6, relieve=0.4)
        s.blanco = mat_foto("blanco", "Fabric061", (0.78, 0.77, 0.74), 1.0)
        s.morado = mat_foto("morado", "Fabric061", (0.10, 0.025, 0.14), 1.0)
        s.hoja = mat("hoja", (0.05, 0.14, 0.04), 0.7)
        s.ceniza = mat("ceniza", (0.22, 0.21, 0.20), 1.0)
        s.brasa = mat("brasa", (1.0, 0.3, 0.05), 0.9, "liso", 8.0)
        s.tinta = mat("tinta", (0.015, 0.015, 0.015), 0.6)
        s.hierro = mat("hierro", (0.035, 0.035, 0.04), 0.5)
        s.plata = mat("plata", (0.85, 0.85, 0.88), 0.12)
        s.bronce = mat("bronce", (0.30, 0.17, 0.07), 0.4)
        for m in (s.plata, s.bronce, s.hierro):
            _bsdf(m).inputs["Metallic"].default_value = 1.0
        s.metal = mat("metal", (0.06, 0.06, 0.06), 0.4)
        s.luz = mat("luz_farol", (1.0, 0.62, 0.25), 0.9, "liso", 6.0)
        s.oro = mat("oro", (0.85, 0.6, 0.18), 0.3)
        _bsdf(s.oro).inputs["Metallic"].default_value = 1.0
        s.agua = mat("agua", (0.03, 0.06, 0.08), 0.1)


def uv_metros(o):
    """UV por proyección en caja, en metros (ESCALA): cada cara usa sus dos ejes y la U va por el lado más largo
    de la pieza, para que la veta de la madera siga a la viga o al pilar."""
    if o.type != "MESH" or o.name.startswith("tejado") or not o.data.materials or o.data.materials[0] is None:
        return
    base = o.data.materials[0].name.split(".")[0]
    k = ESCALA.get(base)
    if not k:
        return
    me = o.data
    ext = [max(v.co[i] for v in me.vertices) - min(v.co[i] for v in me.vertices) for i in range(3)]
    bm = bmesh.new()
    bm.from_mesh(me)
    uvl = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        a, b = [i for i in range(3) if i != ax]
        if ext[b] > ext[a]:
            a, b = b, a
        if base == "bambu":  # las cañas de la foto van en vertical
            a, b = b, a
        for l in f.loops:
            l[uvl].uv = (l.vert.co[a] / k, l.vert.co[b] / k)
    bm.to_mesh(me)
    bm.free()

# ------------------------------------------------------------------ primitivas
def coleccion(nombre):
    c = bpy.data.collections.new(nombre)
    bpy.context.scene.collection.children.link(c)
    return c


_col = [None]


def en(c):
    _col[0] = c


_creados = []  # todo lo que se crea, en orden: mueble() mueve lo creado por un mueble


def _link(o):
    (_col[0] or bpy.context.scene.collection).objects.link(o)
    _creados.append(o)
    return o


def caja(nombre, size, loc, m, rot=(0, 0, 0)):
    """Caja centrada en loc con medidas size (x, y, z)."""
    me = bpy.data.meshes.new(nombre)
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    bmesh.ops.create_cube(bm, size=1.0, calc_uvs=True)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(nombre, me)
    o.location = loc
    o.rotation_euler = rot
    me.materials.append(m)
    return _link(o)


def cilindro(nombre, r, h, loc, m, n=12, r2=None, rot=(0, 0, 0)):
    me = bpy.data.meshes.new(nombre)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=h)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(nombre, me)
    o.location = loc
    o.rotation_euler = rot
    me.materials.append(m)
    return _link(o)


def esfera(nombre, r, loc, m, esc=(1, 1, 1), seg=12):
    me = bpy.data.meshes.new(nombre)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=max(4, seg // 2), radius=r)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(nombre, me)
    o.location = loc
    o.scale = esc
    me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = True
    return _link(o)


def viga(nombre, a, b, grosor, m, alto=None):
    """Pieza recta de sección grosor × alto entre los puntos a y b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    L = d.length
    o = caja(nombre, (L, grosor, alto or grosor), (a + b) / 2, m)
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((1, 0, 0)).rotation_difference(d.normalized())
    return o


def malla(nombre, verts, caras, m):
    me = bpy.data.meshes.new(nombre)
    me.from_pydata(verts, [], caras)
    me.update()
    o = bpy.data.objects.new(nombre, me)
    me.materials.append(m)
    return _link(o)


def unir(objs, nombre):
    """Une piezas sueltas en un objeto (menos objetos para el juego)."""
    objs = [o for o in objs if o is not None]
    if not objs:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = nombre
    return objs[0]


# ------------------------------------------------------------------ piezas de arquitectura
def zocalo(M, cx, cy, w, d, h, talud=1.06):
    """Base de piedra (ishigaki bajo) con un ligero talud."""
    o = caja("zocalo", (w, d, h), (cx, cy, h / 2), M.piedra)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for v in bm.verts:  # talud: la base un 6 % más ancha que la cima
        if v.co.z < 0:
            v.co.x *= talud
            v.co.y *= talud
    bm.to_mesh(o.data)
    bm.free()
    return o


def escalera(M, x, y, ancho, alto, n, dir_y=-1, m=None):
    """Escalones de piedra que bajan desde (x, y, alto) hacia dir_y."""
    paso = alto / n
    huella = 0.32
    out = []
    for i in range(n):
        h = alto - i * paso
        out.append(caja("escalon", (ancho, huella, h), (x, y + dir_y * (i + 0.5) * huella, h / 2), m or M.piedra))
    return out


def celosia(M, p0, p1, z0, z1, n_h=4, n_v=6, prof=0.0):
    """Ventana de papel con listones (kumiko) entre p0 y p1 (2D), de z0 a z1."""
    a, b = Vector((*p0, 0)), Vector((*p1, 0))
    u = (b - a).normalized()
    nrm = Vector((u.y, -u.x, 0))
    L = (b - a).length
    out = []
    c = (a + b) / 2 + nrm * prof
    papel = caja("papel", (L, 0.03, z1 - z0), (c.x, c.y, (z0 + z1) / 2), M.papel)
    papel.rotation_euler.z = math.atan2(u.y, u.x)
    out.append(papel)
    for k in range(1, n_h):
        z = z0 + (z1 - z0) * k / n_h
        for s in (1, -1):
            pa = a + nrm * (prof + s * 0.03)
            pb = b + nrm * (prof + s * 0.03)
            out.append(viga("liston", (pa.x, pa.y, z), (pb.x, pb.y, z), 0.025, M.acento))
    for k in range(1, n_v):
        p = a + u * (L * k / n_v)
        for s in (1, -1):
            q = p + nrm * (prof + s * 0.03)
            out.append(viga("liston", (q.x, q.y, z0), (q.x, q.y, z1), 0.025, M.acento))
    return out


def muro(M, p0, p1, z0, h, vanos, grosor=0.14, zocalo_h=0.9):
    """Muro de entramado de p0 a p1 (2D, el exterior queda a la derecha al recorrerlo).
    vanos: lista por tramo (entre pilares): None = muro, 'puerta', 'ventana', 'abierto' (sin muro).
    Devuelve las piezas creadas."""
    a, b = Vector(p0), Vector(p1)
    L = (b - a).length
    u = (b - a) / L
    n = len(vanos)
    out = []
    ang = math.atan2(u.y, u.x)
    for i in range(n + 1):  # pilares
        p = a + u * (L * i / n)
        out.append(caja("pilar", (0.22, 0.22, h), (p.x, p.y, z0 + h / 2), M.acento))
    for i, v in enumerate(vanos):
        pa = a + u * (L * i / n)
        pb = a + u * (L * (i + 1) / n)
        c = (pa + pb) / 2
        w = L / n - 0.2
        def panel(m, za, zb):
            o = caja("panel", (w, grosor, zb - za), (c.x, c.y, z0 + (za + zb) / 2), m)
            o.rotation_euler.z = ang
            out.append(o)
        if v == "abierto":
            continue
        if v == "puerta":
            panel(M.yeso, 2.25, h)
            continue
        if v == "reja":  # ventana de castillo: barrotes de madera, sin papel
            panel(M.madera, 0.0, zocalo_h)
            nb = max(3, int(w / 0.16))
            for k in range(nb):
                q = pa + u * (0.1 + w * (k + 0.5) / nb)
                out.append(caja("barrote", (0.07, 0.07, 2.1 - zocalo_h), (q.x, q.y, z0 + (zocalo_h + 2.1) / 2), M.acento))
            panel(M.yeso, 2.1, h)
            continue
        panel(M.madera, 0.0, zocalo_h)
        if v == "ventana":
            out += celosia(M, (pa.x + u.x * 0.1, pa.y + u.y * 0.1), (pb.x - u.x * 0.1, pb.y - u.y * 0.1), z0 + zocalo_h, z0 + 2.0)
            panel(M.yeso, 2.0, h)
        else:
            panel(M.yeso, zocalo_h, h)
    # vigas horizontales (nageshi) por fuera y por dentro
    nrm = Vector((u.y, -u.x))
    for z in (zocalo_h, 2.25, h - 0.08):
        for s in (1, -1):
            q0 = a + nrm * s * (grosor / 2 + 0.02)
            q1 = b + nrm * s * (grosor / 2 + 0.02)
            out.append(viga("nageshi", (q0.x, q0.y, z0 + z), (q1.x, q1.y, z0 + z), 0.06, M.acento, 0.14))
    return out


def recinto(M, x0, y0, x1, y1, z0, h, vanos_lados):
    """Cuatro muros de un rectángulo: vanos_lados = [frente (-Y), derecha (+X), fondo (+Y), izquierda (-X)]."""
    esq = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    out = []
    for k in range(4):
        # recorrido en sentido horario visto desde arriba: el exterior queda a la derecha
        pa = esq[k]
        pb = esq[(k + 1) % 4]
        out += muro(M, pa, pb, z0, h, vanos_lados[k])
    return out


def tatami(M, x0, y0, x1, y1, z):
    """Suelo de madera y esteras de tatami (0,9 × 1,8 m) con su borde oscuro."""
    out = [caja("suelo", (x1 - x0, y1 - y0, 0.1), ((x0 + x1) / 2, (y0 + y1) / 2, z - 0.05), M.suelo)]
    tw, tl = 0.9, 1.8
    nx = max(1, int((x1 - x0 - 0.2) // tl))
    ny = max(1, int((y1 - y0 - 0.2) // tw))
    ox = (x0 + x1) / 2 - nx * tl / 2
    oy = (y0 + y1) / 2 - ny * tw / 2
    for i in range(nx):
        for j in range(ny):
            cx = ox + (i + 0.5) * tl
            cy = oy + (j + 0.5) * tw
            out.append(caja("borde", (tl - 0.01, tw - 0.01, 0.05), (cx, cy, z + 0.02), M.borde))
            out.append(caja("tatami", (tl - 0.07, tw - 0.03, 0.055), (cx, cy, z + 0.025), M.tatami))
    return out


def tejado(M, cx, cy, A, B, z_e, alto, curva=0.45, comba=0.25, grosor=0.16, filas=10, n=20, irimoya=True, f=0.5, Xg=None, solo_faldon=False):
    """Tejado japonés con aleros que suben en las esquinas.
    A, B: medio ancho y medio fondo del alero; z_e: altura del alero; alto: subida hasta la cumbrera.
    irimoya: faldón a cuatro aguas hasta la fracción f de la subida y, encima, un tejado a dos aguas con
    frontón triangular en los extremos (±Xg). Sin irimoya es a cuatro aguas puro (cumbrera de ±Xg)."""
    if Xg is None:
        Xg = max(0.3, A - B * (0.75 if irimoya else 1.0))
    if not irimoya:
        f = 1.0
    z_r = z_e + alto

    def lift(s):
        return curva * s ** 4

    def P(t, u, sy):  # punto de los faldones de delante (sy=-1) y detrás (sy=1)
        e = A + (Xg - A) * min(t / f, 1.0)
        z = z_e + alto * t - comba * math.sin(math.pi * t) + lift(abs(u)) * (1 - t) ** 2
        return Vector((cx + u * e, cy + sy * B * (1 - t), z))

    def S(tp, v, sx):  # punto de los faldones laterales (tp de 0 a 1 llega a la altura f)
        t = tp * f
        z = z_e + alto * t - comba * math.sin(math.pi * t) + lift(abs(v)) * (1 - t) ** 2
        return Vector((cx + sx * (A + (Xg - A) * tp), cy + v * B * (1 - t), z))

    verts, caras, uvs = [], [], []

    def rejilla(fn, rows, cols, uvf):
        base = len(verts)
        for k in range(rows + 1):
            for i in range(cols + 1):
                p = fn(k / rows, -1 + 2 * i / cols)
                verts.append(p)
                uvs.append(uvf(p, k / rows))
        w = cols + 1
        for k in range(rows):
            for i in range(cols):
                a = base + k * w + i
                caras.append((a, a + 1, a + w + 1, a + w))

    for sy in (-1, 1):
        tm = f if solo_faldon else 1.0  # solo el faldón: para los pisos de un castillo
        rejilla(lambda t, u, sy=sy: P(t * tm, u * -sy, sy), filas, n, lambda p, t: (p.x / ESCALA["teja"], t * tm * (B + alto) / ESCALA["teja"]))
    if f > 0:
        for sx in (-1, 1):
            rejilla(lambda t, v, sx=sx: S(t, v * sx, sx), max(2, int(filas * f)), n, lambda p, t: (p.y / ESCALA["teja"], t * f * (B + alto) / ESCALA["teja"]))
    me = bpy.data.meshes.new("tejado")
    me.from_pydata(verts, [], caras)
    uvl = me.uv_layers.new(name="UVMap")
    for lp in me.loops:
        uvl.data[lp.index].uv = uvs[lp.vertex_index]
    me.update()
    o = bpy.data.objects.new("tejado", me)
    me.materials.append(M.teja)
    _link(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.01)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for fc in bm.faces:  # todas las normales hacia arriba
        if fc.normal.z < 0:
            fc.normal_flip()
    bm.to_mesh(o.data)
    bm.free()
    sol = o.modifiers.new("grosor", "SOLIDIFY")
    sol.thickness = grosor
    sol.offset = -1
    for p in o.data.polygons:
        p.use_smooth = True
    out = [o]

    ko = min(1.0, max(0.3, B / 3.5))  # los adornos encogen en los tejados pequeños

    def cordon(pts, g=0.2, m=None):  # caballete de tejas que sigue una línea curva
        g *= ko
        for a, b in zip(pts, pts[1:]):
            out.append(viga("caballete", a + Vector((0, 0, 0.08 * ko)), b + Vector((0, 0, 0.08 * ko)), g, m or M.cumbre, g))

    K = 8
    if solo_faldon:
        for sx in (-1, 1):
            for sy in (-1, 1):
                cordon([P(f * k / K, sx, sy) for k in range(K + 1)])
                pe = P(0, sx, sy)
                out.append(caja("remate", (0.3 * ko, 0.3 * ko, 0.3 * ko), (pe.x, pe.y, pe.z + 0.18 * ko), M.cumbre))
        return out
    out.append(viga("cumbrera", (cx - Xg - 0.15, cy, z_r + 0.1 * ko), (cx + Xg + 0.15, cy, z_r + 0.1 * ko), 0.34 * ko, M.cumbre, 0.34 * ko))
    for sx in (-1, 1):
        out.append(caja("onigawara", (0.2 * ko, 0.55 * ko, 0.6 * ko), (cx + sx * (Xg + 0.2 * ko), cy, z_r + 0.38 * ko), M.cumbre))
        for sy in (-1, 1):  # limatesa: de la esquina del alero hasta el frontón (o la cumbrera)
            cordon([P(f * k / K, sx, sy) for k in range(K + 1)])
            # remate de la esquina (punta curvada)
            pe = P(0, sx, sy)
            out.append(caja("remate", (0.3 * ko, 0.3 * ko, 0.3 * ko), (pe.x, pe.y, pe.z + 0.18 * ko), M.cumbre))
        if irimoya:
            x = cx + sx * (Xg - 0.1)
            # frontón: abanico desde la línea de quiebre hasta la cumbrera
            pf = [P(f + (1 - f) * k / K, sx, -1) for k in range(K + 1)]
            pb = [P(f + (1 - f) * k / K, sx, 1) for k in range(K)][::-1]
            poly = [Vector((x, p.y, p.z - 0.06)) for p in pf + pb]
            g = malla("fronton", poly, [tuple(range(len(poly)))], M.madera)
            g.modifiers.new("g", "SOLIDIFY").thickness = 0.1
            out.append(g)
            # banda clara a media altura y gegyo (adorno colgante) bajo la cumbrera
            zq = P(f, 1, -1).z
            hq = (z_r - zq)
            out.append(caja("banda_fronton", (0.06, B * (1 - f) * 1.4, 0.18), (x + sx * 0.06, cy, zq + hq * 0.3), M.yeso))
            out.append(caja("gegyo", (0.08, 0.45, 0.35), (x + sx * 0.12, cy, z_r - 0.35), M.yeso))
            for sy in (-1, 1):  # canto del frontón (hafu)
                cordon([P(f + (1 - f) * k / K, sx, sy) for k in range(K + 1)], 0.16)
    out.append(caja("sofito", (2 * A - 0.5, 2 * B - 0.5, 0.06), (cx, cy, z_e - 0.04), M.madera))
    return out

def farol_colgante(M, x, y, z):
    """Farol de papel colgado (luz cálida)."""
    out = [cilindro("farol", 0.16, 0.32, (x, y, z), M.luz, 10)]
    out.append(cilindro("tapa", 0.1, 0.05, (x, y, z + 0.18), M.metal, 8))
    lt = bpy.data.lights.new("luz_farol", "POINT")
    lt.energy = 250
    lt.color = (1.0, 0.65, 0.35)
    lt.shadow_soft_size = 0.2
    lo = bpy.data.objects.new("luz_farol", lt)
    lo.location = (x, y, z - 0.1)
    _link(lo)
    return out


def andon(M, x, y, z):
    """Lámpara de pie de papel para los interiores."""
    out = [caja("andon", (0.3, 0.3, 0.45), (x, y, z + 0.4), M.papel)]
    for sx in (-1, 1):
        for sy in (-1, 1):
            out.append(caja("pata", (0.03, 0.03, 0.7), (x + sx * 0.16, y + sy * 0.16, z + 0.35), M.acento))
    lt = bpy.data.lights.new("luz_andon", "POINT")
    lt.energy = 200
    lt.color = (1.0, 0.7, 0.4)
    lo = bpy.data.objects.new("luz_andon", lt)
    lo.location = (x, y, z + 0.45)
    _link(lo)
    return out


def _plano(nombre, pts, y, m):
    """Polígono convexo plano (en X-Z, a la altura y) triangulado desde su centro."""
    cx = sum(p[0] for p in pts) / len(pts)
    cz = sum(p[1] for p in pts) / len(pts)
    vs = [Vector((cx, y, cz))] + [Vector((u, y, v)) for u, v in pts]
    n = len(pts)
    return malla(nombre, vs, [(0, 1 + k, 1 + (k + 1) % n) for k in range(n)], m)


def _rombo(nombre, cx, cz, y, a, base, L, w, m, k=0.35):
    """Rombo alargado (punta, pétalo u hoja) que sale de (cx, cz) en la dirección a, de base a base + L."""
    d = (math.cos(a), math.sin(a))
    q = (-d[1], d[0])
    P = lambda s, t: (cx + d[0] * s + q[0] * t, cz + d[1] * s + q[1] * t)
    return _plano(nombre, [P(base, 0), P(base + L * k, w), P(base + L, 0), P(base + L * k, -w)], y, m)


def tela_rasgada(nombre, x0, x1, z_top, h, y, m, semilla=1, n=18, filas=10, rasgo=0.3, onda=0.03):
    """Tela colgante con el borde de abajo hecho jirones y las puntas de los lados más largas.
    Usa su propio generador de números, así sale siempre igual."""
    import random
    rg = random.Random(semilla)
    largos = []
    hondo = 0.0  # desgarros irregulares: unos cortos y otros que suben mucho, no un peine
    for i in range(n + 1):
        if i in (0, n):
            largos.append(h * (1 + rasgo * 0.6))
        elif i % 2:
            hondo = rg.random() ** 2 if rg.random() < 0.8 else 0.9 + 0.3 * rg.random()
            largos.append(h * (1 - rasgo * (0.15 + 0.85 * hondo)))  # entrante
        else:
            largos.append(h * (1 + rasgo * (0.5 * rg.random() - 0.2 * hondo)))  # jirón
    vs, caras = [], []
    for i in range(n + 1):
        t = i / n
        for j in range(filas + 1):
            v = j / filas
            vs.append(Vector((x0 + (x1 - x0) * t, y + onda * math.sin(t * math.pi * 3 + v * 2) * v * v, z_top - largos[i] * v)))
    for i in range(n):
        for j in range(filas):
            a = i * (filas + 1) + j
            caras.append((a, a + filas + 1, a + filas + 2, a + 1))
    return malla(nombre, vs, caras, m)


def emblema(M, cx, cy, cz, r, normal_y=-1, m=None):
    """Emblema del clan (mon) en un plano vertical que mira hacia normal_y."""
    m = m or M.mon
    tipo = M.p["emblema"]
    out = []
    y = cy + normal_y * 0.02
    if tipo == "copo":  # Norte: copo de nieve de 4 puntas largas, 4 diagonales y 8 cortas, con ganchos y botón
        for k in range(16):
            a = k / 16 * math.tau + math.pi / 2
            L = r if k % 4 == 0 else (0.75 * r if k % 2 == 0 else 0.4 * r)
            out.append(_rombo("copo", cx, cz, y, a, r * 0.05, L, L * (0.09 if k % 2 == 0 else 0.13), m, 0.3))
        for k in range(8):  # ramitas en V en las 8 puntas grandes, como un copo de verdad
            a = k / 8 * math.tau + math.pi / 2
            Lk = r if k % 2 == 0 else 0.75 * r
            for f, lg in ((0.42, 0.3), (0.68, 0.2)):
                bx, bz = cx + math.cos(a) * Lk * f, cz + math.sin(a) * Lk * f
                for sg in (-1, 1):
                    out.append(_rombo("rama", bx, bz, y, a + sg * 0.8, 0, Lk * lg, Lk * 0.035, m))
        out.append(cilindro("centro", r * 0.08, 0.02, (cx, y + normal_y * 0.005, cz), M.tela, 12, rot=(math.pi / 2, 0, 0)))
    elif tipo == "hoja":  # Este: luna roja y, delante, hoja de cinco puntas con un tallo largo
        out.append(cilindro("luna", r, 0.01, (cx, cy + normal_y * 0.014, cz + r * 0.2), M.luna, 32, rot=(math.pi / 2, 0, 0)))
        y2 = cy + normal_y * 0.026
        hx, hz = cx, cz - r * 0.05
        for a, L in ((90, 0.95), (52, 0.78), (128, 0.78), (18, 0.58), (162, 0.58)):
            out.append(_rombo("hoja", hx, hz, y2, math.radians(a), 0, L * r, L * r * 0.21, m, 0.45))
        out.append(_rombo("tallo", hx, hz, y2, -math.pi / 2, 0, r * 0.95, r * 0.05, m, 0.2))
    elif tipo in ("flor", "sakura"):
        for k in range(5):
            a = k / 5 * math.tau + math.pi / 2
            px, pz = cx + math.cos(a) * r * 0.45, cz + math.sin(a) * r * 0.45
            p = cilindro("petalo", r * 0.32, 0.015, (px, y, pz), m, 14, rot=(math.pi / 2, 0, 0))
            p.scale = (1.0, 1.35 if tipo == "sakura" else 1.15, 1.0)
            p.rotation_mode = "XYZ"
            p.rotation_euler = (math.pi / 2, a - math.pi / 2, 0)
            out.append(p)
        out.append(cilindro("centro", r * 0.16, 0.02, (cx, y + normal_y * 0.005, cz), M.tela, 12, rot=(math.pi / 2, 0, 0)))
    else:  # tomoe (mitsudomoe): tres comas, cabeza redonda y cola que gira por fuera, dentro de un aro
        for k in range(3):
            a0 = k / 3 * math.tau
            for j in range(44):  # discos solapados: cabeza grande y cola que se afila (sin aro, como la bandera)
                t = j / 43
                a = a0 + t * 2.2
                rr = r * (0.36 + 0.5 * t)
                s = r * (0.21 * (1 - t) ** 1.3 + 0.025)
                out.append(cilindro("tomoe", s, 0.015, (cx + math.cos(a) * rr, y, cz + math.sin(a) * rr), m, 16, rot=(math.pi / 2, 0, 0)))
    return out


def estandarte(M, x, y, z_top, w=0.7, h=1.6, normal_y=-1):
    """Estandarte colgante (nobori) con el emblema del clan."""
    out = [tela_rasgada("tela", x - w / 2, x + w / 2, z_top, h, y, M.tela, int(x * 10 + z_top * 7) + 3, 12, 8, 0.25, 0.01)]
    out.append(viga("barra", (x - w / 2 - 0.08, y, z_top + 0.03), (x + w / 2 + 0.08, y, z_top + 0.03), 0.04, M.acento))
    for s in (-1, 1):  # borlas en las puntas de la barra
        out.append(cilindro("cordon", 0.008, 0.3, (x + s * (w / 2 + 0.05), y, z_top - 0.12), M.cuerda, 6))
        out.append(cilindro("borla", 0.045, 0.22, (x + s * (w / 2 + 0.05), y, z_top - 0.37), M.tela, 10, r2=0.015))
    out += emblema(M, x, y, z_top - h * 0.38, w * 0.32, normal_y)
    return out


# ------------------------------------------------------------------ edificios
def casa(M, ox=0.0, oy=0.0):
    """Casa (minka) con porche. Dentro: entrada de tierra (doma) con fogón, tinaja, leña y estantería; sala de madera
    con hogar hundido (irori); y cuarto de tatami con hornacina, cómoda, futones y escritorio, tras unas fusuma.
    Frente hacia -Y. Base de piedra de 0,5 m; muros de 3 m; tejado irimoya."""
    out = []
    W, D, zb, H = 8.0, 6.0, 0.5, 3.0
    x0, x1, y0, y1 = ox - W / 2, ox + W / 2, oy - D / 2, oy + D / 2
    P = math.pi
    out.append(zocalo(M, ox, oy - 0.6, W + 1.6, D + 2.4, zb))
    xd = x0 + W * 1.5 / 4  # centro de la puerta (2.º tramo de la fachada)
    out += escalera(M, xd, oy - D / 2 - 1.8, 1.8, zb, 2)
    out.append(caja("engawa", (W + 1.2, 1.4, 0.08), (ox, y0 - 0.75, zb + 0.04), M.suelo))
    for i in range(5):
        x = x0 - 0.4 + i * (W + 0.8) / 4
        out.append(caja("poste_porche", (0.18, 0.18, H - 0.2), (x, y0 - 1.35, zb + (H - 0.2) / 2), M.acento))
    out += recinto(M, x0, y0, x1, y1, zb, H, [
        ["ventana", "puerta", "ventana", "ventana"], ["ventana", None, None],
        [None, "ventana", "ventana", None], [None, "ventana", None]])
    out.append(caja("techo", (W - 0.2, D - 0.2, 0.06), (ox, oy, zb + H - 0.03), M.madera))
    xm, zr = ox, zb + 0.45  # la doma va de x0 a xm; la parte alta, de xm a x1 y 45 cm más arriba
    # doma: tierra apisonada, fogón, tinaja, estantería y leña
    out.append(caja("doma", (xm - x0 - 0.1, D - 0.2, 0.04), ((x0 + 0.1 + xm) / 2, oy, zb + 0.02), M.tierra))
    zd = zb + 0.04
    out += mueble(m_kamado, M, x0 + 1.9, y1 - 0.12, zd)
    out += mueble(m_tinaja, M, xm - 0.7, y1 - 0.15, zd)
    out += mueble(m_estante, M, x0 + 0.12, oy + 2.0, zd, P / 2)
    out += mueble(m_lena, M, x0 + 0.12, oy - 1.9, zd, P / 2)
    # borde de la tarima (agari-kamachi) y piedra para descalzarse con unas sandalias
    out.append(caja("kamachi", (0.16, D - 0.2, 0.45), (xm + 0.08, oy, zb + 0.225), M.laca))
    out.append(caja("bajo_tarima", (x1 - xm - 0.1, D - 0.2, 0.33), ((xm + x1 - 0.1) / 2, oy, zb + 0.165), M.madera))
    out.append(caja("kutsunugi", (0.7, 0.45, 0.22), (xm - 0.4, oy - 1.3, zb + 0.11), M.piedra))
    for k in range(2):
        out.append(caja("sandalia", (0.11, 0.26, 0.03), (xm - 0.55 + k * 0.15, oy - 1.3, zb + 0.235), M.cuerda))
    # sala con irori y cojines alrededor
    xi, yi = ox + 2.0, oy - 1.5
    out += suelo_hueco(M, xm, y0 + 0.1, x1 - 0.1, oy, xi - 0.5, yi - 0.5, xi + 0.5, yi + 0.5, zr)
    out += mueble(m_irori, M, xi, yi, zr)
    for dx, dy in ((0, -0.95), (0, 0.95), (-0.95, 0), (0.95, 0)):
        out.append(caja("zabuton", (0.55, 0.55, 0.08), (xi + dx, yi + dy, zr + 0.04), M.tela))
    out += andon(M, x1 - 0.45, y0 + 0.5, zr)
    # cuarto de tatami tras las fusuma
    out += tatami(M, xm, oy, x1 - 0.1, y1 - 0.1, zr)
    out += fusuma(M, xm + 0.16, x1 - 0.1, oy, zr, zb + H)
    out += mueble(m_tokonoma, M, ox + 3.0, y1 - 0.12, zr)
    out += mueble(m_tansu, M, x1 - 0.12, oy + 0.75, zr, -P / 2)
    out += mueble(m_futon, M, xm + 0.8, oy + 0.15, zr, P)
    out += mueble(m_escritorio, M, ox + 1.0, y1 - 0.12, zr)
    out += andon(M, x1 - 0.4, oy + 1.75, zr)
    # noren en la puerta, farol fuera y tejado irimoya con alero ancho sobre el porche
    out.append(caja("noren", (1.7, 0.02, 0.55), (xd, y0 - 0.12, zb + 1.97), M.tela))
    out += emblema(M, xd, y0 - 0.13, zb + 1.97, 0.18)
    out += farol_colgante(M, xd + 1.2, y0 - 0.6, zb + 2.3)
    out += tejado(M, ox, oy - 0.55, W / 2 + 1.1, D / 2 + 1.55, zb + H + 0.05, 2.6)
    return out

def peldanos(M, p0, p1, ancho, n, m=None, zancas=True):
    """Escalera de n peldaños de p0 (abajo) a p1 (arriba), en cualquier dirección: huellas y dos zancas."""
    a, b = Vector(p0), Vector(p1)
    d = b - a
    hor = Vector((d.x, d.y, 0))
    L = hor.length
    u = hor.normalized()
    lado = Vector((-u.y, u.x, 0))
    ang = math.atan2(u.y, u.x)
    out = []
    for i in range(n):
        c = a + u * (L * (i + 0.5) / n) + Vector((0, 0, d.z * (i + 1) / n - 0.04))
        o = caja("peldano", (L / n + 0.06, ancho, 0.08), c, m or M.suelo)
        o.rotation_euler.z = ang
        out.append(o)
    if zancas:
        for s in (1, -1):
            q = lado * s * (ancho / 2 + 0.04)
            out.append(viga("zanca", a + q, b + q - Vector((0, 0, 0.02)), 0.07, M.madera, 0.25))
    return out


def linea(pts, g, m, alto=None):
    """Pieza que sigue una polilínea (barandillas curvas, vigas del torii, puentes)."""
    return [viga("linea", a, b, g, m, alto) for a, b in zip(pts, pts[1:])]


def suelo_hueco(M, x0, y0, x1, y1, hx0, hy0, hx1, hy1, z, m=None, g=0.12):
    """Forjado con su cara de arriba en z y un hueco rectangular para la escalera."""
    m = m or M.suelo
    out = []

    def b(a0, b0, a1, b1):
        if a1 - a0 > 0.01 and b1 - b0 > 0.01:
            out.append(caja("forjado", (a1 - a0, b1 - b0, g), ((a0 + a1) / 2, (b0 + b1) / 2, z - g / 2), m))
    b(x0, y0, hx0, y1)
    b(hx1, y0, x1, y1)
    b(hx0, y0, hx1, hy0)
    b(hx0, hy1, hx1, y1)
    return out


def luz(x, y, z, e=150, c=(1.0, 0.68, 0.4)):
    lt = bpy.data.lights.new("luz", "POINT")
    lt.energy = e
    lt.color = c
    lo = bpy.data.objects.new("luz", lt)
    lo.location = (x, y, z)
    _link(lo)


def barandilla(M, a, b, z, h=0.8, paso=1.0):
    """Barandilla recta de a a b (2D) sobre el suelo z."""
    a, b = Vector((*a, z)), Vector((*b, z))
    L = (b - a).length
    n = max(1, round(L / paso))
    out = []
    for i in range(n + 1):
        p = a.lerp(b, i / n)
        out.append(caja("poste_bar", (0.09, 0.09, h), (p.x, p.y, z + h / 2), M.acento))
    out.append(viga("pasamanos", a + Vector((0, 0, h)), b + Vector((0, 0, h)), 0.08, M.acento, 0.07))
    out.append(viga("travesano", a + Vector((0, 0, h * 0.45)), b + Vector((0, 0, h * 0.45)), 0.05, M.acento, 0.05))
    return out


def faldon(M, cx, cy, A, B, z_e, w2, d2, sube):
    """Faldón de tejado alrededor del piso de encima (castillo): llega justo a sus muros (w2, d2 = medio ancho y fondo)."""
    f = 1 - (d2 + 0.12) / B
    comba = 0.18
    alto = (sube + comba * math.sin(math.pi * f)) / f
    return tejado(M, cx, cy, A, B, z_e, alto, curva=0.4, comba=comba, f=f, Xg=w2 + 0.12, solo_faldon=True)


# ------------------------------------------------------------------ muebles y objetos de interior
# Cada mueble se hace en el origen, con la espalda en y = 0 y el frente hacia -Y. mueble() lo lleva a su sitio
# (x, y, z) y lo gira ang radianes: 0 = de espaldas a una pared +Y, pi/2 = pared -X, -pi/2 = pared +X, pi = pared -Y.
def mueble(fn, M, x, y, z=0.0, ang=0.0):
    i = len(_creados)
    fn(M)
    objs = _creados[i:]
    T = Matrix.Translation((x, y, z)) @ Matrix.Rotation(ang, 4, "Z")
    for o in objs:
        o.matrix_basis = T @ o.matrix_basis
    return list(objs)


def esteras(M, x0, y0, x1, y1, z):
    """Solo las esteras de tatami, sobre un suelo que ya existe."""
    out = []
    tw, tl = 0.9, 1.8
    nx = max(1, int((x1 - x0) // tl))
    ny = max(1, int((y1 - y0) // tw))
    ox = (x0 + x1) / 2 - nx * tl / 2
    oy = (y0 + y1) / 2 - ny * tw / 2
    for i in range(nx):
        for j in range(ny):
            cx, cy = ox + (i + 0.5) * tl, oy + (j + 0.5) * tw
            out.append(caja("borde", (tl - 0.01, tw - 0.01, 0.05), (cx, cy, z + 0.025), M.borde))
            out.append(caja("tatami", (tl - 0.07, tw - 0.03, 0.055), (cx, cy, z + 0.0275), M.tatami))
    return out


def fusuma(M, xa, xb, y, z, ztecho):
    """Tabique de puertas correderas de papel pintado (fusuma) a lo largo de X, con las dos del centro abiertas,
    y celosía de madera (ranma) hasta el techo."""
    out = []
    w, h = (xb - xa) / 4, 1.8
    pos = [(xa + w / 2, 0.0), (xa + w / 2 + 0.12, 0.045), (xb - w / 2 - 0.12, 0.045), (xb - w / 2, 0.0)]
    for k, (x, dy) in enumerate(pos):
        out.append(caja("fusuma", (w - 0.02, 0.03, h - 0.04), (x, y + dy, z + h / 2), M.aviso))
        for zz in (z + 0.02, z + h - 0.02):
            out.append(caja("marco_f", (w, 0.035, 0.04), (x, y + dy, zz), M.laca))
        for sx in (-1, 1):
            out.append(caja("marco_f", (0.04, 0.035, h), (x + sx * (w / 2 - 0.02), y + dy, z + h / 2), M.laca))
        out.append(cilindro("hikite", 0.035, 0.04, (x + (w / 2 - 0.15) * (1 if k < 2 else -1), y + dy, z + 0.95), M.tinta, 10, rot=(math.pi / 2, 0, 0)))
    for s in (-1, 1):  # montes y luna pintados en las hojas fijas, por las dos caras
        yy = y + s * 0.02
        out.append(malla("monte", [Vector((xa + 0.1, yy, z + 0.5)), Vector((xa + 0.9, yy, z + 0.5)), Vector((xa + 0.45, yy, z + 1.2))], [(0, 1, 2)], M.tinta))
        out.append(malla("monte", [Vector((xb - 0.95, yy, z + 0.5)), Vector((xb - 0.1, yy, z + 0.5)), Vector((xb - 0.6, yy, z + 1.0))], [(0, 1, 2)], M.tinta))
        out.append(cilindro("luna", 0.09, 0.005, (xb - 0.3, yy, z + 1.45), M.oro, 16, rot=(math.pi / 2, 0, 0)))
    out.append(caja("kamoi", (xb - xa, 0.12, 0.1), ((xa + xb) / 2, y, z + h + 0.05), M.laca))
    out.append(caja("shikii", (xb - xa, 0.12, 0.02), ((xa + xb) / 2, y, z + 0.01), M.madera))
    hr = ztecho - (z + h + 0.1)
    n = int((xb - xa) / 0.25)
    for k in range(n + 1):
        out.append(caja("ranma", (0.03, 0.04, hr), (xa + k * (xb - xa) / n, y, z + h + 0.1 + hr / 2), M.madera))
    out.append(caja("ranma_h", (xb - xa, 0.04, 0.03), ((xa + xb) / 2, y, z + h + 0.1 + hr / 2), M.madera))
    return out


def m_tansu(M):
    """Cómoda de cajones (tansu) con tiradores y cantoneras de hierro."""
    out = [caja("tansu", (1.2, 0.45, 1.15), (0, -0.23, 0.575), M.madera)]
    for k in range(4):
        z = 0.18 + k * 0.27
        out.append(caja("cajon", (1.1, 0.02, 0.23), (0, -0.465, z), M.acento))
        for sx in (-0.3, 0.3):
            out.append(cilindro("tirador", 0.04, 0.02, (sx, -0.48, z), M.hierro, 8, rot=(math.pi / 2, 0, 0)))
    for sx in (-1, 1):
        for z in (0.03, 1.12):
            out.append(caja("cantonera", (0.08, 0.47, 0.05), (sx * 0.57, -0.23, z), M.hierro))
    return out


def m_futon(M):
    """Futones doblados con su almohada de trigo sarraceno."""
    out = [caja("futon", (1.0, 0.7, 0.14), (0, -0.4, 0.07 + k * 0.145), c) for k, c in enumerate((M.blanco, M.tela, M.blanco))]
    out.append(cilindro("almohada", 0.08, 0.45, (0.15, -0.4, 0.52), M.cuerda, 12, rot=(0, math.pi / 2, 0)))
    return out


def m_escritorio(M):
    """Escritorio bajo con papel, tintero, pincel y cojín."""
    out = [caja("tablero", (1.0, 0.5, 0.05), (0, -0.3, 0.32), M.laca)]
    for sx in (-1, 1):
        out.append(caja("lado", (0.04, 0.46, 0.3), (sx * 0.46, -0.3, 0.15), M.laca))
    out.append(caja("papel", (0.3, 0.4, 0.005), (-0.15, -0.32, 0.348), M.aviso))
    out.append(caja("tintero", (0.12, 0.2, 0.03), (0.28, -0.3, 0.36), M.tinta))
    out.append(viga("pincel", (0.05, -0.15, 0.36), (0.25, -0.12, 0.36), 0.012, M.madera))
    out.append(caja("zabuton", (0.55, 0.55, 0.08), (0, -0.95, 0.04), M.tela))
    return out


def m_tokonoma(M):
    """Hornacina de honor (tokonoma): tarima, pilar de madera natural, rollo pintado y arreglo floral."""
    a = 1.8
    out = [caja("toko", (a, 0.7, 0.15), (0, -0.35, 0.075), M.laca)]
    out.append(caja("toko_tatami", (a - 0.08, 0.62, 0.02), (0, -0.37, 0.16), M.tatami))
    out.append(cilindro("tokobashira", 0.08, 2.5, (a / 2 + 0.05, -0.72, 1.25), M.madera, 10))
    out.append(caja("otoshigake", (a + 0.1, 0.1, 0.2), (0, -0.7, 2.15), M.madera))
    out.append(caja("rollo_tela", (0.55, 0.01, 1.35), (-0.25, -0.02, 1.35), M.morado))
    out.append(caja("rollo_papel", (0.45, 0.012, 0.95), (-0.25, -0.025, 1.38), M.aviso))
    out.append(malla("pintura", [Vector((-0.45, -0.035, 1.0)), Vector((-0.05, -0.035, 1.0)), Vector((-0.22, -0.035, 1.5))], [(0, 1, 2)], M.tinta))
    out.append(cilindro("sol", 0.06, 0.005, (-0.1, -0.035, 1.65), M.laca_roja, 12, rot=(math.pi / 2, 0, 0)))
    for z in (0.66, 2.04):
        out.append(cilindro("varilla", 0.015, 0.6, (-0.25, -0.03, z), M.madera, 6, rot=(0, math.pi / 2, 0)))
    out.append(cilindro("jarron", 0.09, 0.3, (0.45, -0.35, 0.32), M.barro, 12, r2=0.06))
    out += linea([Vector((0.45, -0.35, 0.45)), Vector((0.4, -0.35, 0.8)), Vector((0.25, -0.35, 1.0))], 0.015, M.madera)
    for k, (x, z) in enumerate(((0.42, 0.7), (0.33, 0.9), (0.26, 1.0), (0.48, 0.85))):
        out.append(esfera("flor", 0.045, (x, -0.35, z), M.laca_roja if k % 2 else M.blanco, seg=8))
    return out


def m_irori(M):
    """Hogar hundido (irori), centrado en el origen: marco, ceniza, leña, brasas, gancho colgante y tetera."""
    out = []
    for s in (-1, 1):
        out.append(caja("marco", (0.12, 1.0, 0.1), (s * 0.44, 0, -0.02), M.laca))
        out.append(caja("marco", (1.0, 0.12, 0.1), (0, s * 0.44, -0.02), M.laca))
    out.append(caja("ceniza", (0.8, 0.8, 0.05), (0, 0, -0.07), M.ceniza))
    for k in range(5):
        out.append(cilindro("lena", 0.035, 0.4, (math.cos(k * 1.25) * 0.12, math.sin(k * 1.25) * 0.12, -0.02), M.madera, 6, rot=(0, math.pi / 2, k * 1.25)))
    out.append(esfera("brasa", 0.12, (0, 0, -0.03), M.brasa, (1, 1, 0.35), 8))
    out.append(cilindro("jizai", 0.025, 1.6, (0, 0, 1.75), M.madera, 6))
    out.append(caja("pez", (0.32, 0.05, 0.12), (0, 0, 1.05), M.madera))
    out.append(esfera("tetera", 0.17, (0, 0, 0.5), M.hierro, (1, 1, 0.8)))
    out.append(cilindro("pico", 0.025, 0.15, (0.19, 0, 0.55), M.hierro, 6, rot=(0, math.pi / 3, 0)))
    out.append(cilindro("asa", 0.12, 0.02, (0, 0, 0.68), M.hierro, 10, rot=(math.pi / 2, 0, 0)))
    out.append(viga("cadena", (0, 0, 0.68), (0, 0, 0.98), 0.015, M.hierro))
    luz(0, 0, 0.2, 60, (1.0, 0.45, 0.15))
    return out


def m_kamado(M):
    """Fogón de barro (kamado) con dos bocas, ollas de hierro y tapas de madera."""
    out = [caja("kamado", (1.5, 0.75, 0.75), (0, -0.38, 0.375), M.barro)]
    for sx in (-0.38, 0.38):
        out.append(caja("boca", (0.3, 0.02, 0.25), (sx, -0.76, 0.22), M.tinta))
        out.append(cilindro("olla", 0.26, 0.25, (sx, -0.38, 0.85), M.hierro, 16, r2=0.3))
        out.append(cilindro("tapa", 0.3, 0.04, (sx, -0.38, 0.99), M.madera, 16))
    out.append(esfera("brasa", 0.08, (-0.38, -0.7, 0.15), M.brasa, (1.4, 1, 0.6), 8))
    return out


def m_tinaja(M):
    """Tinaja de agua con tapa y cazo."""
    out = [cilindro("tinaja", 0.3, 0.7, (0, -0.35, 0.35), M.barro, 16, r2=0.24)]
    out.append(cilindro("tapa", 0.27, 0.04, (0, -0.35, 0.72), M.madera, 16))
    out.append(viga("mango", (0, -0.35, 0.75), (0.35, -0.5, 0.8), 0.025, M.madera))
    out.append(cilindro("cazo", 0.06, 0.06, (0.38, -0.52, 0.8), M.madera, 10))
    return out


def m_lena(M):
    """Leña apilada contra la pared."""
    out = []
    for r in range(4):
        for k in range(9 - r):
            out.append(cilindro("tronco", 0.07, 0.5, (-0.6 + k * 0.15 + r * 0.075, -0.25, 0.07 + r * 0.13), M.madera, 8, rot=(math.pi / 2, 0, 0)))
    return out


def m_estante(M):
    """Estantería con vasijas y cuencos."""
    a = 1.6
    out = []
    for sx in (-1, 1):
        out.append(caja("lado", (0.05, 0.4, 1.6), (sx * a / 2, -0.2, 0.8), M.madera))
    for k in range(4):
        out.append(caja("balda", (a, 0.4, 0.04), (0, -0.2, 0.05 + k * 0.5), M.madera))
    for k in range(3):
        for j in range(3):
            x = -a / 2 + 0.3 + j * (a - 0.6) / 2
            out.append(cilindro("vasija", 0.1 + 0.03 * ((j + k) % 2), 0.25, (x, -0.2, 0.2 + k * 0.5), M.barro if (j + k) % 2 else M.blanco, 12, r2=0.07))
    return out


def m_lanzas(M):
    """Armero con ocho lanzas (yari)."""
    out = []
    for sx in (-1, 1):
        out.append(caja("poste", (0.1, 0.1, 2.0), (sx * 1.2, -0.15, 1.0), M.madera))
    for z in (0.5, 1.8):
        out.append(caja("barra", (2.5, 0.08, 0.08), (0, -0.15, z), M.madera))
    for k in range(8):
        x = -1.05 + k * 0.3
        out.append(cilindro("asta", 0.022, 2.9, (x, -0.25, 1.45), M.laca, 6))
        out.append(cilindro("hoja_lanza", 0.035, 0.3, (x, -0.25, 3.05), M.plata, 4, r2=0.0))
    return out


def m_arcos(M):
    """Armero con cuatro arcos largos y dos aljabas con flechas."""
    out = []
    for sx in (-1, 1):
        out.append(caja("poste", (0.1, 0.1, 2.3), (sx * 1.0, -0.1, 1.15), M.madera))
    out.append(caja("barra", (2.1, 0.08, 0.08), (0, -0.15, 2.0), M.madera))
    for k in range(4):
        x = -0.7 + k * 0.45
        out += linea([Vector((x + 0.12 * math.sin(math.pi * t), -0.2, 0.15 + 2.0 * t)) for t in [i / 10 for i in range(11)]], 0.03, M.laca, 0.03)
        out.append(viga("cuerda_arco", (x, -0.2, 0.15), (x, -0.2, 2.15), 0.006, M.blanco))
    for k in range(2):
        x = -0.4 + k * 0.8
        out.append(cilindro("aljaba", 0.09, 0.7, (x, -0.45, 0.35), M.laca_roja, 10))
        for j in range(6):
            out.append(cilindro("flecha", 0.008, 0.9, (x + math.cos(j) * 0.04, -0.45 + math.sin(j) * 0.04, 0.75), M.madera, 4))
    return out


def m_armadura(M):
    """Armadura de samurái (yoroi) sobre su caja: coraza con cordones, faldones, hombreras, casco con cuernos y máscara."""
    out = [caja("caja_arm", (0.75, 0.5, 0.45), (0, -0.3, 0.225), M.laca)]
    out.append(cilindro("poste", 0.04, 0.5, (0, -0.3, 0.7), M.madera, 6))
    out.append(cilindro("coraza", 0.23, 0.5, (0, -0.3, 1.15), M.laca, 16, r2=0.2))
    for z in (0.95, 1.05, 1.15, 1.25, 1.35):
        out.append(cilindro("cordon", 0.236 - (z - 0.9) * 0.07, 0.025, (0, -0.3, z), M.laca_roja, 16))
    for k in range(6):
        a = k / 6 * math.tau
        o = caja("faldon", (0.2, 0.03, 0.32), (math.cos(a) * 0.27, -0.3 + math.sin(a) * 0.27, 0.78), M.laca)
        o.rotation_euler = (0, 0, a + math.pi / 2)
        out.append(o)
    for sx in (-1, 1):
        out.append(caja("sode", (0.05, 0.28, 0.32), (sx * 0.33, -0.3, 1.25), M.laca_roja, (0, sx * 0.35, 0)))
    out.append(cilindro("shikoro", 0.27, 0.14, (0, -0.3, 1.5), M.laca, 16, r2=0.18))
    out.append(esfera("kabuto", 0.17, (0, -0.3, 1.6), M.laca, (1, 1, 0.85)))
    out.append(caja("mempo", (0.16, 0.06, 0.12), (0, -0.48, 1.42), M.laca_roja))
    for sx in (-1, 1):
        out.append(caja("kuwagata", (0.03, 0.02, 0.32), (sx * 0.09, -0.46, 1.82), M.oro, (0, sx * 0.45, 0)))
    return out


def m_katana(M):
    """Soporte con dos espadas (katana y wakizashi)."""
    out = [caja("base_k", (0.75, 0.25, 0.06), (0, -0.15, 0.03), M.laca)]
    for sx in (-0.3, 0.3):
        out.append(caja("brazo_k", (0.05, 0.08, 0.5), (sx, -0.15, 0.3), M.laca))
    for k, z in enumerate((0.32, 0.5)):
        L = 0.95 if k == 0 else 0.7
        out += linea([Vector((-L / 2 + L * t, -0.17, z + 0.03 * math.sin(math.pi * t))) for t in [i / 6 for i in range(7)]], 0.035, M.laca, 0.035)
        out.append(cilindro("tsuba", 0.045, 0.01, (-L / 2 + 0.25, -0.17, z + 0.012), M.oro, 12, rot=(0, math.pi / 2, 0)))
        out.append(viga("tsuka", (-L / 2 - 0.05, -0.17, z), (-L / 2 + 0.24, -0.17, z + 0.01), 0.032, M.blanco))
    return out


def m_cofre(M):
    """Arcón lacado con flejes de hierro y cierre dorado."""
    out = [caja("cofre", (1.0, 0.6, 0.55), (0, -0.3, 0.275), M.laca)]
    out.append(caja("tapa", (1.04, 0.64, 0.08), (0, -0.3, 0.59), M.laca))
    for sx in (-0.35, 0.35):
        out.append(caja("fleje", (0.06, 0.66, 0.66), (sx, -0.3, 0.32), M.hierro))
    out.append(caja("cierre", (0.12, 0.02, 0.12), (0, -0.63, 0.45), M.oro))
    return out


def _fardo(M, x, y, z):
    out = [cilindro("fardo", 0.28, 0.75, (x, y, z), M.cuerda, 12, rot=(math.pi / 2, 0, 0))]
    for dy in (-0.22, 0.22):
        out.append(cilindro("atadura", 0.29, 0.04, (x, y + dy, z), M.madera, 12, rot=(math.pi / 2, 0, 0)))
    return out


def m_fardos(M):
    """Fardos de arroz apilados."""
    out = []
    for k in range(3):
        out += _fardo(M, -0.6 + k * 0.6, -0.4, 0.28)
    for k in range(2):
        out += _fardo(M, -0.3 + k * 0.6, -0.4, 0.8)
    return out


def m_barriles(M):
    """Barriles con aros de bambú."""
    out = []
    for x, y in ((-0.65, -0.35), (0.0, -0.35), (0.65, -0.35), (-0.32, -0.95)):
        out.append(cilindro("barril", 0.3, 0.75, (x, y, 0.375), M.madera, 16))
        for z in (0.12, 0.63):
            out.append(cilindro("aro", 0.31, 0.04, (x, y, z), M.cuerda, 16))
        out.append(cilindro("tapa", 0.28, 0.02, (x, y, 0.76), M.acento, 16))
    return out


def m_tambor(M):
    """Tambor taiko en su soporte."""
    out = []
    for sx in (-1, 1):
        out.append(viga("pata", (sx * 0.45, -0.65, 0), (sx * 0.3, -0.3, 0.8), 0.06, M.madera))
        out.append(viga("pata", (sx * 0.45, 0.05, 0), (sx * 0.3, -0.3, 0.8), 0.06, M.madera))
    out.append(cilindro("tambor", 0.42, 0.55, (0, -0.3, 1.05), M.laca_roja, 24, rot=(math.pi / 2, 0, 0)))
    for dy in (-0.28, 0.28):
        out.append(cilindro("parche", 0.4, 0.01, (0, -0.3 + dy, 1.05), M.blanco, 24, rot=(math.pi / 2, 0, 0)))
        for k in range(16):
            a = k / 16 * math.tau
            out.append(esfera("clavo", 0.018, (math.cos(a) * 0.39, -0.3 + dy * 1.03, 1.05 + math.sin(a) * 0.39), M.oro, seg=6))
    return out


def m_biombo(M):
    """Biombo dorado de seis hojas."""
    out = []
    for k in range(6):
        x = -1.25 + k * 0.5
        y = -0.12 if k % 2 else -0.02
        r = 0.3 * (1 if k % 2 else -1)
        out.append(caja("hoja_biombo", (0.5, 0.03, 1.6), (x, y, 0.82), M.oro, (0, 0, r)))
        for z in (0.03, 1.63):
            out.append(caja("marco_b", (0.52, 0.035, 0.06), (x, y, z), M.laca, (0, 0, r)))
    return out


def m_tsuridoro(M):
    """Farol de bronce colgado (tsuri-dōrō); el origen es el centro del farol."""
    out = [cilindro("luz", 0.13, 0.28, (0, 0, 0), M.luz, 6)]
    for k in range(6):
        a = k / 6 * math.tau
        out.append(caja("montante", (0.03, 0.03, 0.3), (math.cos(a) * 0.15, math.sin(a) * 0.15, 0), M.bronce))
    out.append(cilindro("base", 0.18, 0.04, (0, 0, -0.16), M.bronce, 6))
    out.append(cilindro("tejadillo", 0.26, 0.16, (0, 0, 0.23), M.bronce, 6, r2=0.05))
    out.append(viga("cadena", (0, 0, 0.3), (0, 0, 0.9), 0.02, M.bronce))
    luz(0, 0, 0, 80)
    return out


def m_altar(M):
    """Altar de santuario: cortina morada con el emblema, tres gradas con paño blanco, espejo sagrado con marco
    de llamas, ramas de sakaki, ofrendas (sake, arroz, sal y pescado) y dos gohei."""
    out = [caja("cortina", (3.8, 0.03, 2.4), (0, -0.03, 1.4), M.morado)]
    out += emblema(M, -1.2, -0.05, 2.1, 0.22) + emblema(M, 1.2, -0.05, 2.1, 0.22)
    zt = 0.0
    for w, d in ((2.8, 1.4), (2.1, 1.05), (1.4, 0.7)):
        out.append(caja("grada", (w, d, 0.35), (0, -0.1 - d / 2, zt + 0.175), M.laca))
        out.append(caja("pano", (w + 0.02, 0.015, 0.22), (0, -0.1 - d - 0.008, zt + 0.22), M.blanco))
        zt += 0.35
    ye = -0.45
    out.append(caja("peana", (0.45, 0.3, 0.18), (0, ye, zt + 0.09), M.laca_roja))
    out.append(caja("soporte", (0.08, 0.06, 0.25), (0, ye, zt + 0.25), M.oro))
    out.append(cilindro("espejo", 0.3, 0.03, (0, ye, zt + 0.62), M.plata, 32, rot=(math.pi / 2, 0, 0)))
    out.append(cilindro("marco", 0.34, 0.025, (0, ye + 0.01, zt + 0.62), M.oro, 32, rot=(math.pi / 2, 0, 0)))
    for k in range(11):
        a = math.pi * (-0.1 + 1.2 * k / 10)
        out.append(caja("llama", (0.07, 0.02, 0.15), (math.cos(a) * 0.41, ye + 0.01, zt + 0.62 + math.sin(a) * 0.41), M.oro, (0, math.pi / 2 - a, 0)))
    z2, y2 = 0.7, -0.1 - 1.05 + 0.25
    for sx in (-1, 1):
        x = sx * 0.8
        out.append(cilindro("jarron", 0.07, 0.26, (x, y2, z2 + 0.13), M.blanco, 12, r2=0.05))
        out.append(cilindro("rama", 0.012, 0.45, (x, y2, z2 + 0.45), M.madera, 6))
        for j in range(9):
            a, rr = j * 2.4, 0.06 + 0.02 * (j % 3)
            out.append(esfera("hoja", 0.05, (x + math.cos(a) * rr, y2 + math.sin(a) * rr, z2 + 0.5 + 0.04 * (j % 4)), M.hoja, (1.6, 0.7, 0.35), 6))
    z1, y1 = 0.35, -0.1 - 1.4 + 0.22
    for sx in (-1, 1):
        out.append(cilindro("tokkuri", 0.065, 0.2, (sx * 0.25, y1, z1 + 0.1), M.blanco, 12, r2=0.04))
        out.append(cilindro("cuello", 0.025, 0.08, (sx * 0.25, y1, z1 + 0.24), M.blanco, 8))
        out.append(caja("sanbo", (0.3, 0.3, 0.14), (sx * 0.85, y1, z1 + 0.07), M.madera))
        out.append(caja("bandeja", (0.34, 0.34, 0.03), (sx * 0.85, y1, z1 + 0.155), M.madera))
        out.append(esfera("monticulo", 0.09, (sx * 0.85, y1, z1 + 0.18), M.blanco, (1, 1, 0.8), 8))
    out.append(esfera("pescado", 0.08, (0, y1, z1 + 0.08), M.laca_roja, (2.4, 0.8, 0.9), 8))
    for sx in (-1, 1):
        x = sx * 0.55
        out.append(cilindro("vara_gohei", 0.012, 0.7, (x, -0.35, zt + 0.35), M.madera, 6))
        for j in range(4):
            for s in (-1, 1):
                out.append(caja("shide", (0.07, 0.005, 0.08), (x + s * (0.05 + (0.02 if j % 2 else -0.02)), -0.35, zt + 0.6 - j * 0.08), M.blanco))
    return out

# ------------------------------------------------------------------ edificios y objetos (todos en el origen, frente hacia -Y)
def santuario(M):
    """Santuario sobre pilotes con galería, escalera, barandilla, cuerda sagrada y altar con espejo."""
    out = []
    W, D, zf, H = 6.0, 5.0, 1.0, 3.2
    x0, x1, y0, y1 = -W / 2, W / 2, -D / 2, D / 2
    out.append(zocalo(M, 0, 0, W + 3.0, D + 3.0, 0.25))
    for i in range(5):
        for j in range(4):
            out.append(caja("pilote", (0.22, 0.22, zf), (-W / 2 - 0.75 + i * (W + 1.5) / 4, -D / 2 - 0.75 + j * (D + 1.5) / 3, zf / 2), M.acento))
    gx, gy = W / 2 + 0.9, D / 2 + 0.9
    out.append(caja("galeria", (2 * gx, 2 * gy, 0.12), (0, 0, zf - 0.06), M.suelo))
    out += barandilla(M, (-gx, gy), (gx, gy), zf)
    for sx in (-1, 1):
        out += barandilla(M, (sx * gx, -gy), (sx * gx, gy), zf)
        out += barandilla(M, (sx * gx, -gy), (sx * 0.9, -gy), zf)
    out += peldanos(M, (0, -gy - 1.7, 0.0), (0, -gy, zf), 1.7, 5, M.suelo)
    out += recinto(M, x0, y0, x1, y1, zf, H, [["ventana", "abierto", "ventana"], ["ventana", "ventana"], [None, None, None], ["ventana", "ventana"]])
    out.append(caja("techo", (W - 0.2, D - 0.2, 0.06), (0, 0, zf + H - 0.03), M.madera))
    # altar al fondo, esteras delante, faroles de bronce colgados y tambor
    out += mueble(m_altar, M, 0, y1 - 0.1, zf)
    out += esteras(M, -0.9, -1.2, 0.9, 0.6, zf)
    for sx in (-1, 1):
        out += andon(M, sx * 2.3, y1 - 0.8, zf)
        out += mueble(m_tsuridoro, M, sx * 1.7, 0.6, zf + 2.15)
    out += mueble(m_tambor, M, -2.4, -1.3, zf, math.pi / 2)
    out.append(caja("saisen", (1.0, 0.55, 0.55), (0, y0 + 1.3 - 0.4, zf + 0.27), M.madera))
    for k in range(6):
        out.append(caja("liston_ofr", (0.03, 0.56, 0.02), (-0.4 + k * 0.16, y0 + 0.9, zf + 0.55), M.acento))    # cuerda sagrada (shimenawa) con tiras de papel en zigzag sobre la entrada
    out.append(cilindro("shimenawa", 0.11, 2.3, (0, y0 - 0.2, zf + 2.4), M.cuerda, 12, rot=(0, math.pi / 2, 0)))
    for k in range(4):
        x = -0.75 + k * 0.5
        for j in range(3):
            out.append(caja("shide", (0.1, 0.01, 0.13), (x + (0.05 if j % 2 else -0.05), y0 - 0.22, zf + 2.2 - j * 0.13), M.aviso))
    # tejado irimoya con mucha curva y troncos katsuogi sobre la cumbrera
    z_e, alto = zf + H + 0.05, 2.8
    out += tejado(M, 0, -0.35, W / 2 + 1.6, D / 2 + 2.05, z_e, alto, curva=0.6)
    for k in range(3):
        out.append(cilindro("katsuogi", 0.12, 1.0, (-0.9 + k * 0.9, -0.35, z_e + alto + 0.38), M.acento, 10, rot=(math.pi / 2, 0, 0)))
    out += farol_colgante(M, -1.6, y0 - 0.9, zf + 2.4)
    out += farol_colgante(M, 1.6, y0 - 0.9, zf + 2.4)
    return out


def torii(M):
    """Portal torii: dos pilares, travesaño nuki y dintel kasagi curvado con placa y emblema."""
    out = []
    h, s = 4.6, 2.0
    c = M.acento
    for sx in (-1, 1):
        out.append(cilindro("hashira", 0.2, h, (sx * s, 0, h / 2), c, 16, r2=0.17))
        out.append(cilindro("kamaki", 0.27, 0.4, (sx * s, 0, 0.2), M.teja, 16))
    out.append(viga("nuki", (-s - 0.5, 0, h - 0.9), (s + 0.5, 0, h - 0.9), 0.16, c, 0.26))
    E = s + 0.95
    pts = [Vector((x, 0, h + 0.05 + 0.38 * (abs(x) / E) ** 2.5)) for x in [-E + 2 * E * i / 14 for i in range(15)]]
    out += linea(pts, 0.38, c, 0.28)
    out += linea([p + Vector((0, 0, 0.25)) for p in pts], 0.46, M.teja, 0.2)
    out.append(caja("gakuzuka", (0.2, 0.2, 0.9), (0, 0, h - 0.42), c))
    out.append(caja("gaku", (0.6, 0.08, 0.8), (0, -0.14, h - 0.42), M.teja))
    out += emblema(M, 0, -0.19, h - 0.42, 0.2)
    return out


def yagura(M):
    """Torre de vigía de madera: patas inclinadas con tirantes, escalera interior hasta la plataforma,
    antepecho, campana y tejado a cuatro aguas."""
    out = []
    L, zp, P = 1.7, 6.0, 2.4
    out.append(zocalo(M, 0, 0, 4.8, 4.8, 0.3))

    def pata(sx, sy, z):  # punto de la pata a la altura z (abajo más abierta)
        k = (z - 0.3) / (zp + 2.3)
        r = L + 0.3 * (1 - k)
        return Vector((sx * r, sy * r, z))
    for sx in (-1, 1):
        for sy in (-1, 1):
            out.append(viga("pata", pata(sx, sy, 0.3), pata(sx, sy, zp + 2.6), 0.26, M.acento))
    lados = [((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))]
    for k, (a, b) in enumerate(lados):
        for z in (0.8, 3.3, zp - 0.12):
            out.append(viga("anillo", pata(*a, z), pata(*b, z), 0.16, M.madera))
        tramos = [(3.3, zp - 0.12)] if k == 0 else [(0.8, 3.3), (3.3, zp - 0.12)]  # el frente de abajo queda libre para entrar
        for za, zb in tramos:
            out.append(viga("tirante", pata(*a, za), pata(*b, zb), 0.1, M.madera))
            out.append(viga("tirante", pata(*b, za), pata(*a, zb), 0.1, M.madera))
    # escalera empinada por dentro, de la entrada al hueco de la plataforma
    out += peldanos(M, (0, -L - 1.3, 0.3), (0, 1.25, zp), 0.85, 20, M.suelo)
    out += suelo_hueco(M, -P, -P, P, P, -0.5, -0.2, 0.5, 1.3, zp)
    out += barandilla(M, (-0.5, -0.25), (0.5, -0.25), zp, 0.9)
    # antepecho de madera y postes hasta el tejado
    for (a, b) in lados:
        pa, pb = Vector((a[0] * P, a[1] * P)), Vector((b[0] * P, b[1] * P))
        c = (pa + pb) / 2
        o = caja("antepecho", ((pb - pa).length, 0.1, 1.0), (c.x, c.y, zp + 0.5), M.madera)
        o.rotation_euler.z = math.atan2((pb - pa).y, (pb - pa).x)
        out.append(o)
        out.append(viga("pasamanos", (pa.x, pa.y, zp + 1.02), (pb.x, pb.y, zp + 1.02), 0.14, M.acento, 0.08))
    for sx in (-1, 0, 1):
        for sy in (-1, 0, 1):
            if (sx or sy) and not (sx == 0 and sy == 0):
                out.append(caja("poste_alto", (0.16, 0.16, 2.6), (sx * P, sy * P, zp + 1.3), M.acento))
    out.append(cilindro("campana", 0.28, 0.55, (1.2, 1.2, zp + 1.9), M.metal, 16, r2=0.22))
    out.append(viga("colgador", (0.6, 1.2, zp + 2.3), (1.8, 1.2, zp + 2.3), 0.08, M.madera))
    out += estandarte(M, 0, -P - 0.08, zp - 0.05, 0.8, 1.8)
    out += tejado(M, 0, 0, P + 0.85, P + 0.85, zp + 2.62, 1.7, curva=0.35, comba=0.15, irimoya=False)
    luz(0, 0, zp + 1.8, 120)
    return out


# ------------------------------------------------------------------ castillo y murallas a escala real (piezas sueltas)
HM = 4.5  # altura de la muralla de piedra; el camino de ronda va encima
HB_CASTILLO = 8.0  # altura de la base de piedra de la torre del homenaje
PISOS = [(22.0, 18.0, 4.2), (18.5, 15.0, 4.0), (15.0, 12.0, 3.8), (11.5, 9.0, 3.6), (8.5, 7.0, 3.4)]  # ancho, fondo, alto


def ishigaki(M, cx, cy, w, d, h, exn=0.0, exp=0.0, eyn=0.0, eyp=0.0, niveles=6):
    """Muro de piedra de castillo con el talud cóncavo de los castillos japoneses: la cima mide w × d y la base
    sobresale exn, exp, eyn, eyp por los lados -X, +X, -Y, +Y (0 = cara recta, para encajar con otra pieza)."""
    verts, caras = [], []
    for k in range(niveles + 1):
        t = k / niveles
        f = (1 - t) ** 1.8
        z = h * t
        xa, xb = cx - w / 2 - exn * f, cx + w / 2 + exp * f
        ya, yb = cy - d / 2 - eyn * f, cy + d / 2 + eyp * f
        verts += [Vector((xa, ya, z)), Vector((xb, ya, z)), Vector((xb, yb, z)), Vector((xa, yb, z))]
    for k in range(niveles):
        for i in range(4):
            a, b = k * 4 + i, k * 4 + (i + 1) % 4
            caras.append((a, b, b + 4, a + 4))
    n = niveles * 4
    caras.append((n, n + 1, n + 2, n + 3))
    return [malla("ishigaki", verts, caras, M.piedra)]


def dobei(M, p0, p1, z, h=2.2, g=0.5):
    """Muro de yeso de la muralla (en X o en Y): zócalo de madera, troneras cuadradas y en rombo, y tejadillo."""
    out = []
    enx = abs(p1[0] - p0[0]) >= abs(p1[1] - p0[1])
    L = abs(p1[0] - p0[0]) if enx else abs(p1[1] - p0[1])
    cx, cy = (p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2

    def sz(l, w, hh):
        return (l, w, hh) if enx else (w, l, hh)

    def at(q, off=0.0):
        return (cx + q, cy + off) if enx else (cx + off, cy + q)
    out.append(caja("dobei", sz(L, g, h), (cx, cy, z + h / 2), M.yeso))
    out.append(caja("zocalo_madera", sz(L + 0.02, g + 0.04, 0.9), (cx, cy, z + 0.45), M.madera))
    for s in (1, -1):
        x, y = at(0, s * 0.3)
        out.append(caja("tejadillo", sz(L + 0.3, 0.75, 0.08), (x, y, z + h + 0.12), M.teja, (-s * 0.42, 0, 0) if enx else (0, s * 0.42, 0)))
    out.append(caja("cumbre", sz(L + 0.35, 0.22, 0.2), (cx, cy, z + h + 0.34), M.cumbre))
    n = max(1, int(L // 1.8))
    for i in range(n):
        x, y = at(-L / 2 + (i + 0.5) * L / n)
        if i % 2:
            out.append(caja("tronera", sz(0.25, g + 0.02, 0.25), (x, y, z + 1.3), M.tinta))
        else:
            out.append(caja("tronera", sz(0.2, g + 0.02, 0.2), (x, y, z + 1.3), M.tinta, (0, math.pi / 4, 0) if enx else (math.pi / 4, 0, 0)))
    return out


def muralla_recta(M, L=12.0):
    """Tramo recto de muralla (12 m, en X): piedra de 4,5 m con talud, camino de ronda de tierra encima y muro de
    yeso en el borde de fuera (-Y). Extremos rectos para encajar con otro tramo, esquina, puerta o torreón."""
    out = ishigaki(M, 0, 0, L, 4.0, HM, 0, 0, 1.6, 0.8)
    out += dobei(M, (-L / 2, -1.7), (L / 2, -1.7), HM)
    out.append(caja("ronda", (L, 3.4, 0.06), (0, 0.3, HM + 0.03), M.tierra))
    return out


def muralla_esquina(M):
    """Esquina de muralla (4 × 4 m): une un tramo en X con otro en Y; por fuera quedan -X y -Y.
    Girada 90°, 180° o -90° sirve para las otras tres esquinas."""
    out = ishigaki(M, 0, 0, 4.0, 4.0, HM, 1.6, 0, 1.6, 0)
    out += dobei(M, (-2.0, -1.7), (2.0, -1.7), HM)
    out += dobei(M, (-1.7, -1.45), (-1.7, 2.0), HM)
    out.append(caja("ronda", (3.4, 3.4, 0.06), (0.3, 0.3, HM + 0.03), M.tierra))
    return out


def escalera_muralla(M):
    """Escalera de piedra (gangi) para subir al camino de ronda: 18 peldaños de 25 cm, 3 m de ancho. Sube hacia -Y
    y acaba en y = 0: ponla pegada al borde de dentro de la muralla."""
    out = []
    n, run = 18, 0.35
    for i in range(n):
        h = (i + 1) * HM / n
        out.append(caja("peldano_piedra", (3.0, run + 0.02, h), (0, (n - i - 0.5) * run, h / 2), M.piedra))
    return out


def muralla_puerta(M, L=12.0):
    """Puerta de la muralla (12 m): paso de 5 m entre dos bloques de piedra, portón de dos hojas abierto y casa de
    guardia encima (watari-yagura), con armero, tambor y barriles; se entra desde el camino de ronda por los lados."""
    out = []
    bw = (L - 5.0) / 2
    for sx in (-1, 1):
        out += ishigaki(M, sx * (L / 2 - bw / 2), 0, bw, 4.0, HM, 0, 0, 1.6, 0.8)
        out.append(caja("kagamibashira", (0.55, 0.75, HM - 0.4), (sx * 2.25, -0.6, (HM - 0.4) / 2), M.acento))
        out.append(caja("hoja", (0.18, 2.1, HM - 0.9), (sx * 2.0, 0.6, (HM - 0.9) / 2 + 0.05), M.madera))
        for z in (0.8, 2.0, 3.2):
            out.append(caja("fleje", (0.2, 2.12, 0.08), (sx * 2.0, 0.6, z), M.hierro))
        for z in (1.2, 2.4):
            for dy in (-0.2, 0.5, 1.2):
                out.append(esfera("clavo", 0.04, (sx * 2.1, 0.6 + dy, z), M.hierro, seg=6))
    out.append(caja("kabuki", (5.6, 0.7, 0.5), (0, -0.6, HM - 0.25), M.acento))
    for k in range(9):
        out.append(caja("viga_paso", (5.0, 0.2, 0.25), (0, -1.8 + k * 0.45, HM - 0.13), M.madera))
    zf, H = HM, 3.2
    out.append(caja("suelo_guardia", (L, 4.0, 0.08), (0, 0, zf + 0.04), M.suelo))
    zf += 0.08
    out += recinto(M, -L / 2 + 0.2, -1.9, L / 2 - 0.2, 1.9, zf, H, [
        ["reja", None, "reja", None, "reja"], [None, "puerta"], [None, "reja", None, "reja", None], ["puerta", None]])
    out.append(caja("techo", (L - 0.6, 3.6, 0.08), (0, 0, zf + H - 0.04), M.madera))
    out.append(caja("placa", (1.1, 0.06, 0.55), (0, -2.05, zf + 2.55), M.laca))
    out += emblema(M, 0, -2.08, zf + 2.55, 0.2)
    out += mueble(m_lanzas, M, -2.5, 1.75, zf)
    out += mueble(m_tambor, M, 2.5, 1.0, zf)
    out += mueble(m_barriles, M, -4.2, -1.75, zf, math.pi)
    out += andon(M, 4.6, -1.4, zf)
    out += tejado(M, 0, 0, L / 2 + 1.2, 1.9 + 1.5, zf + H + 0.05, 2.2, curva=0.5)
    return out


def torre_esquina(M):
    """Torreón de esquina (sumi-yagura) de dos pisos sobre su base de piedra (9 × 9 m, tan alta como la muralla).
    Se entra por la cara +Y desde el camino de ronda; dentro hay escalera al segundo piso, arcos, arcones y barriles."""
    out = []
    S, P = 9.0, math.pi
    out += ishigaki(M, 0, 0, S, S, HM, 1.6, 0.8, 1.6, 0.8)
    out.append(caja("ronda", (S, S, 0.06), (0, 0, HM + 0.03), M.tierra))
    W1, H1, W2, H2 = 7.6, 3.4, 5.6, 3.0
    z1 = HM + 0.16
    out.append(caja("suelo1", (W1 - 0.2, W1 - 0.2, 0.1), (0, 0, z1 - 0.05), M.suelo))
    out += recinto(M, -W1 / 2, -W1 / 2, W1 / 2, W1 / 2, z1, H1, [
        ["reja", None, "reja"], ["reja", None, "reja"], [None, "puerta", None], ["reja", None, "reja"]])
    z2 = z1 + H1
    ys = -(W2 / 2 - 0.9)
    s0 = 3.8 * (H1 - 2.1) / H1
    out += peldanos(M, (-1.9, ys, z1), (1.9, ys, z2), 1.0, 12)
    out += suelo_hueco(M, -W1 / 2 + 0.1, -W1 / 2 + 0.1, W1 / 2 - 0.1, W1 / 2 - 0.1, -1.9 + s0 - 0.1, ys - 0.6, 2.05, ys + 0.6, z2)
    out += barandilla(M, (-1.9 + s0 - 0.1, ys + 0.62), (2.05, ys + 0.62), z2, 0.9)
    out += mueble(m_arcos, M, -W1 / 2 + 0.15, 1.2, z1, P / 2)
    out += mueble(m_cofre, M, W1 / 2 - 0.15, 1.2, z1, -P / 2)
    out += mueble(m_barriles, M, 2.4, W1 / 2 - 0.15, z1)
    out += andon(M, -2.6, 3.2, z1)
    out += recinto(M, -W2 / 2, -W2 / 2, W2 / 2, W2 / 2, z2, H2, [["reja", "reja"]] * 4)
    out.append(caja("techo2", (W2 - 0.2, W2 - 0.2, 0.08), (0, 0, z2 + H2 - 0.04), M.madera))
    out += mueble(m_lanzas, M, 0, W2 / 2 - 0.15, z2)
    out += mueble(m_cofre, M, -W2 / 2 + 0.15, 0.5, z2, P / 2)
    out += faldon(M, 0, 0, W1 / 2 + 1.2, W1 / 2 + 1.2, z2 + 0.05, W2 / 2, W2 / 2, 1.2)
    out += tejado(M, 0, 0, W2 / 2 + 1.3, W2 / 2 + 1.3, z2 + H2 + 0.05, 2.2, curva=0.5)
    return out


def _escalera_castillo(i, D2, H):
    """Escalera del piso i al siguiente: a lo largo de X, pegada al fondo (pisos pares) o al frente (impares)."""
    ys = (D2 / 2 - 1.0) * (1 if i % 2 == 0 else -1)
    sg = 1 if i % 2 == 0 else -1
    xs, xe = -1.9 * sg, 1.9 * sg
    s0 = 3.8 * (H - 2.1) / H  # desde aquí el hueco deja 2,1 m de altura libre
    hx = sorted([xs + sg * (s0 - 0.1), xe + sg * 0.15])
    return ys, xs, xe, hx


def _muebles_piso(M, i, W, D, z):
    out = []
    hx, hy, P = W / 2 - 0.15, D / 2 - 0.15, math.pi
    if i == 0:  # armería
        for y in (-3.0, 2.5):
            out += mueble(m_lanzas, M, -hx, y, z, P / 2) + mueble(m_arcos, M, hx, y, z, -P / 2)
        out += mueble(m_fardos, M, -7.0, -hy, z, P) + mueble(m_barriles, M, 7.0, -hy, z, P)
        out += mueble(m_cofre, M, -6.5, hy, z) + mueble(m_cofre, M, -5.2, hy, z) + mueble(m_cofre, M, 6.0, hy, z)
        out += mueble(m_tambor, M, -5.0, -1.0, z, P / 2)
        out += andon(M, -4.0, -6.0, z) + andon(M, 4.0, -6.0, z)
    elif i == 1:  # sala de armaduras
        for y in (-3.5, 0.0, 3.5):
            out += mueble(m_armadura, M, -hx, y, z, P / 2) + mueble(m_armadura, M, hx, y, z, -P / 2)
        out += mueble(m_cofre, M, -6.0, -hy, z, P) + mueble(m_cofre, M, 6.0, -hy, z, P)
        out += mueble(m_estante, M, -5.5, hy, z) + mueble(m_estante, M, 5.5, hy, z)
        out += andon(M, -3.0, -2.0, z) + andon(M, 3.0, 2.0, z)
    elif i == 2:  # sala de estar con tatami y biombo
        out += esteras(M, -7.2, -3.6, -2.3, 2.7, z)
        out += mueble(m_biombo, M, -hx, -0.5, z, P / 2)
        out.append(caja("mesa", (1.2, 0.7, 0.06), (-4.6, -0.5, z + 0.36), M.laca))
        for dx in (-0.8, 0.8):
            out.append(caja("zabuton", (0.55, 0.55, 0.08), (-4.6 + dx, -0.5, z + 0.1), M.tela))
        out += mueble(m_tambor, M, 4.5, 0.0, z, -P / 2) + mueble(m_cofre, M, 5.5, -hy, z, P)
        out += andon(M, -6.6, 2.3, z) + andon(M, 3.0, -3.0, z)
    elif i == 3:  # almacén
        out += mueble(m_fardos, M, -3.8, -hy, z, P) + mueble(m_barriles, M, 3.8, -hy, z, P)
        out += mueble(m_cofre, M, -hx, 1.0, z, P / 2) + mueble(m_lanzas, M, hx, 0.5, z, -P / 2)
        out += andon(M, 0.0, 0.5, z)
    else:  # sala del señor, arriba del todo
        out += esteras(M, -4.1, -0.4, 4.1, 3.3, z)
        out += mueble(m_tokonoma, M, -1.8, hy, z) + mueble(m_armadura, M, 2.6, hy, z) + mueble(m_katana, M, 0.9, hy, z)
        out += mueble(m_biombo, M, -hx, 0.6, z, P / 2)
        for x in (0.0, 1.2):
            out.append(caja("zabuton", (0.55, 0.55, 0.08), (x, 0.9, z + 0.1), M.tela))
        out += andon(M, 3.6, 0.0, z)
    return out


def _pisos_z():
    zs, z = [], HB_CASTILLO + 0.12
    for W, D, H in PISOS:
        zs.append(z)
        z += H
    return zs


def castillo(M):
    """Torre del homenaje (tenshu) a escala real: base de piedra de 8 m con escalera y cinco pisos (unos 31 m en
    total). Todos los pisos se recorren por dentro: escaleras entre pisos, columnas, armería, sala de armaduras,
    sala de tatami, almacén y la sala del señor arriba. Las murallas, puertas y torreones son piezas aparte."""
    out = []
    hb, Wb, Db, n = HB_CASTILLO, 26.0, 22.0, 32
    out += ishigaki(M, 0, 0, Wb, Db, hb, 3.5, 3.5, 3.5, 3.5, 8)
    out += escalera(M, 0, -Db / 2, 3.2, hb, n)
    for sx in (-1, 1):
        out.append(viga("pretil", (sx * 1.85, -Db / 2 - n * 0.32, 0.5), (sx * 1.85, -Db / 2 + 0.2, hb + 0.5), 0.5, M.piedra, 1.0))
    out.append(caja("explanada", (Wb, Db, 0.04), (0, 0, hb + 0.02), M.tierra))
    zs = _pisos_z()
    out.append(caja("suelo_piso", (PISOS[0][0] - 0.2, PISOS[0][1] - 0.2, 0.1), (0, 0, zs[0] - 0.05), M.suelo))
    hueco = None  # hueco por el que llega la escalera del piso de abajo
    for i, (W, D, H) in enumerate(PISOS):
        z = zs[i]
        nx, ny = max(2, round(W / 3.0)), max(2, round(D / 3.0))

        def lado(nb, puerta=False):
            v = ["reja" if k % 2 == 0 else None for k in range(nb)]
            if puerta:
                v[nb // 2] = "puerta"
            return v
        out += recinto(M, -W / 2, -D / 2, W / 2, D / 2, z, H, [lado(nx, i == 0), lado(ny), lado(nx), lado(ny)])
        zt = z + H
        evitar = [hueco] if hueco else []
        if i < len(PISOS) - 1:
            W2, D2, _ = PISOS[i + 1]
            ys, xs, xe, hx = _escalera_castillo(i, D2, H)
            out += peldanos(M, (xs, ys, z), (xe, ys, zt), 1.0, 14)
            out += suelo_hueco(M, -W / 2 + 0.1, -D / 2 + 0.1, W / 2 - 0.1, D / 2 - 0.1, hx[0], ys - 0.6, hx[1], ys + 0.6, zt)
            yb = ys - 0.62 * (1 if ys > 0 else -1)
            out += barandilla(M, (hx[0], yb), (hx[1], yb), zt, 0.9)
            out += faldon(M, 0, 0, W / 2 + 1.4, D / 2 + 1.4, zt + 0.05, W2 / 2, D2 / 2, 1.5)
            evitar.append((-2.2, ys - 0.8, 2.2, ys + 0.8))
            hueco = (hx[0] - 0.3, ys - 0.9, hx[1] + 0.3, ys + 0.9)
        else:
            out.append(caja("techo", (W - 0.2, D - 0.2, 0.1), (0, 0, zt - 0.05), M.madera))
            A, B, alto = W / 2 + 1.5, D / 2 + 1.5, 3.2
            out += tejado(M, 0, 0, A, B, zt + 0.05, alto, curva=0.7)
            Xg = max(0.3, A - B * 0.75)
            for sx in (-1, 1):
                out.append(caja("shachi", (0.5, 0.35, 1.3), (sx * (Xg + 0.25), 0, zt + alto + 1.2), M.oro, (0, sx * 0.35, 0)))
        for k in range(1, nx):  # columnas interiores, menos donde están las escaleras
            for j in range(1, ny):
                gx, gy = -W / 2 + W * k / nx, -D / 2 + D * j / ny
                if any(r[0] < gx < r[2] and r[1] < gy < r[3] for r in evitar):
                    continue
                out.append(caja("columna", (0.3, 0.3, H), (gx, gy, z + H / 2), M.acento))
        out += _muebles_piso(M, i, W, D, z)
    return out

def puesto(M):
    """Puesto de mercado: tablado, mostrador, estante, toldo de tela, cortinas y género."""
    out = []
    W, D = 3.2, 2.0
    for sx in (-1, 1):
        for sy in (-1, 1):
            h = 2.3 if sy < 0 else 2.75
            out.append(caja("poste", (0.14, 0.14, h), (sx * W / 2, sy * D / 2, h / 2), M.acento))
    out.append(caja("tablado", (W + 0.3, D + 0.3, 0.1), (0, 0, 0.05), M.suelo))
    out.append(caja("mostrador", (W - 0.2, 0.55, 0.85), (0, -D / 2 + 0.3, 0.52), M.madera))
    out.append(caja("tablero", (W, 0.75, 0.06), (0, -D / 2 + 0.3, 0.97), M.suelo))
    out.append(caja("estante", (W - 0.2, 0.4, 1.5), (0, D / 2 - 0.25, 0.85), M.madera))
    out.append(viga("toldo", (0, D / 2 + 0.25, 2.8), (0, -D / 2 - 0.7, 2.25), W + 0.6, M.tela, 0.05))
    out.append(caja("cortina", (W + 0.5, 0.02, 0.42), (0, -D / 2 - 0.68, 2.03), M.tela))
    out += emblema(M, 0, -D / 2 - 0.69, 2.03, 0.15)
    fruta = mat("fruta", (0.75, 0.32, 0.08), 0.6)
    for k in range(3):
        x = -1.0 + k
        out.append(cilindro("cesta", 0.24, 0.14, (x, -D / 2 + 0.3, 1.07), M.cuerda, 14, r2=0.3))
        for j in range(4):
            out.append(cilindro("fruta", 0.07, 0.09, (x + (j % 2 - 0.5) * 0.15, -D / 2 + 0.3 + (j // 2 - 0.5) * 0.15, 1.17), fruta, 8))
    for k in range(4):
        out.append(cilindro("rollo_tela", 0.08, 0.6, (-1.1 + k * 0.7, D / 2 - 0.25, 1.67), M.tela if k % 2 else M.mon, 10, rot=(0, math.pi / 2, 0)))
    for k in range(2):
        out.append(cilindro("barril", 0.3, 0.7, (W / 2 + 0.5, -0.4 + k * 0.7, 0.35), M.madera, 14))
    out.append(caja("caja_m", (0.6, 0.5, 0.45), (-W / 2 - 0.5, 0.3, 0.23), M.madera))
    out += farol_colgante(M, W / 2 - 0.2, -D / 2 - 0.5, 2.0)
    return out


def pozo(M):
    """Pozo de piedra con tejadillo, polea, cuerda y cubo."""
    out = []
    r = 0.85
    for k in range(14):
        a = k / 14 * math.tau
        o = caja("piedra_pozo", (0.42, 0.3, 0.75), (math.cos(a) * r, math.sin(a) * r, 0.375), M.piedra)
        o.rotation_euler.z = a + math.pi / 2
        out.append(o)
    out.append(cilindro("agua", r - 0.1, 0.05, (0, 0, 0.4), M.agua, 20))
    for sx in (-1, 1):
        out.append(caja("poste", (0.16, 0.16, 2.6), (sx * 1.15, 0, 1.3), M.acento))
    out.append(viga("travesano", (-1.3, 0, 2.3), (1.3, 0, 2.3), 0.12, M.acento))
    out.append(cilindro("polea", 0.16, 0.1, (0, 0, 2.12), M.madera, 12, rot=(0, math.pi / 2, 0)))
    out.append(viga("cuerda", (0, 0, 2.0), (0, 0, 1.1), 0.02, M.cuerda))
    out.append(cilindro("cubo", 0.17, 0.3, (0, 0, 0.95), M.madera, 12, r2=0.2))
    out += tejado(M, 0, 0, 1.6, 1.05, 2.6, 0.8, curva=0.2, comba=0.06, grosor=0.08, filas=6, n=10, irimoya=False)
    return out


def carro(M):
    """Carro de mano de dos ruedas con radios, varas y carga de sacos de arroz."""
    out = []
    out.append(caja("plataforma", (1.3, 2.2, 0.1), (0, 0, 0.85), M.madera))
    for sx in (-1, 1):
        out.append(caja("lateral", (0.06, 2.2, 0.35), (sx * 0.62, 0, 1.07), M.madera))
    out.append(caja("trasera", (1.3, 0.06, 0.35), (0, 1.08, 1.07), M.madera))
    out.append(viga("eje", (-0.95, 0.2, 0.6), (0.95, 0.2, 0.6), 0.08, M.metal))
    for sx in (-1, 1):
        x = sx * 0.85
        R = 0.58
        pts = [Vector((x, 0.2 + math.cos(a) * R, 0.6 + math.sin(a) * R)) for a in [k / 18 * math.tau for k in range(19)]]
        out += linea(pts, 0.08, M.acento, 0.1)
        for k in range(8):
            a = k / 8 * math.tau
            out.append(viga("radio", (x, 0.2, 0.6), (x, 0.2 + math.cos(a) * R, 0.6 + math.sin(a) * R), 0.04, M.madera))
        out.append(cilindro("cubo_rueda", 0.1, 0.16, (x, 0.2, 0.6), M.metal, 10, rot=(0, math.pi / 2, 0)))
        out.append(viga("vara", (sx * 0.45, -1.0, 0.88), (sx * 0.45, -2.9, 0.62), 0.07, M.madera))
    out.append(viga("travesano", (-0.5, -2.8, 0.64), (0.5, -2.8, 0.64), 0.06, M.madera))
    for k, (x, y) in enumerate(((-0.3, -0.5), (0.3, -0.5), (0, 0.2), (-0.3, 0.8))):
        out.append(cilindro("saco", 0.28, 0.75, (x, y, 1.15 + (0.35 if k == 2 else 0)), M.cuerda, 12, rot=(math.pi / 2, 0, 0)))
    return out


def tablon(M):
    """Tablón de avisos con tejadillo y papeles clavados."""
    out = []
    for sx in (-1, 1):
        out.append(caja("poste", (0.14, 0.14, 2.4), (sx * 1.0, 0, 1.2), M.acento))
        out.append(caja("pie", (0.35, 0.35, 0.2), (sx * 1.0, 0, 0.1), M.piedra))
    out.append(caja("tablero", (2.0, 0.08, 1.1), (0, 0, 1.5), M.madera))
    for k, (x, z, w, h) in enumerate(((-0.65, 1.65, 0.35, 0.45), (-0.2, 1.5, 0.3, 0.55), (0.25, 1.7, 0.4, 0.3), (0.65, 1.4, 0.3, 0.45), (0.15, 1.25, 0.3, 0.25))):
        out.append(caja("aviso", (w, 0.01, h), (x, -0.05, z), M.aviso))
    out += tejado(M, 0, 0, 1.35, 0.5, 2.4, 0.35, curva=0.12, comba=0.03, grosor=0.06, filas=4, n=10, irimoya=False)
    return out


def farol(M):
    """Poste con farol de papel colgado de un brazo."""
    out = [caja("pie", (0.4, 0.4, 0.25), (0, 0, 0.125), M.piedra)]
    out.append(caja("poste", (0.14, 0.14, 2.9), (0, 0, 1.45), M.acento))
    out.append(viga("brazo", (0, 0, 2.7), (0.8, 0, 2.7), 0.09, M.acento))
    out.append(cilindro("chochin", 0.24, 0.5, (0.72, 0, 2.15), M.luz, 14))
    for dz in (-0.27, 0.27):
        out.append(cilindro("aro", 0.17, 0.05, (0.72, 0, 2.15 + dz), M.metal, 12))
    out.append(viga("gancho", (0.72, 0, 2.42), (0.72, 0, 2.7), 0.02, M.metal))
    luz(0.72, 0, 2.15, 120)
    return out


def toro(M):
    """Linterna de piedra (tōrō)."""
    out = [cilindro("base", 0.45, 0.25, (0, 0, 0.125), M.piedra, 6)]
    out.append(cilindro("fuste", 0.16, 1.1, (0, 0, 0.8), M.piedra, 8))
    out.append(cilindro("plataforma", 0.42, 0.18, (0, 0, 1.44), M.piedra, 6, r2=0.32))
    for k in range(6):
        a = k / 6 * math.tau
        out.append(caja("pilar", (0.08, 0.08, 0.42), (math.cos(a) * 0.27, math.sin(a) * 0.27, 1.74), M.piedra))
    out.append(cilindro("fuego", 0.17, 0.3, (0, 0, 1.74), M.luz, 8))
    out.append(cilindro("alero", 0.62, 0.08, (0, 0, 1.99), M.piedra, 6, r2=0.55))
    out.append(cilindro("cubierta", 0.55, 0.32, (0, 0, 2.19), M.piedra, 6, r2=0.12))
    out.append(cilindro("hoju", 0.11, 0.22, (0, 0, 2.45), M.piedra, 8, r2=0.02))
    luz(0, 0, 1.74, 60)
    return out


def estandarte_poste(M):
    """Estandarte del clan como en el dibujo: mástil con anillos de hierro; travesaño de puntas levantadas
    (como un torii) con un disco del emblema y una punta encima; tela rasgada con el emblema y dos franjas;
    colas estrechas a los lados y borlas colgando de las puntas. La tela mira a -Y."""
    zt = 4.6  # altura del travesaño
    out = [caja("pie", (0.5, 0.5, 0.3), (0, 0, 0.15), M.piedra)]
    out.append(cilindro("mastil", 0.06, zt + 0.05, (0, 0, (zt + 0.05) / 2), M.acento, 12))
    for z in (0.5, 0.95, zt - 0.6):
        out.append(cilindro("anillo", 0.075, 0.08, (0, 0, z), M.hierro, 12))
    out.append(viga("kasagi", (-0.78, 0, zt), (0.78, 0, zt), 0.1, M.acento, 0.11))
    for s in (-1, 1):
        out.append(viga("kasagi_punta", (s * 0.74, 0, zt + 0.01), (s * 1.02, 0, zt + 0.17), 0.09, M.acento, 0.09))
    out.append(viga("nuki", (-0.64, 0, zt - 0.3), (0.64, 0, zt - 0.3), 0.07, M.acento))
    # remate: cuello, disco de hierro con el emblema por las dos caras y punta
    out.append(cilindro("cuello", 0.04, 0.16, (0, 0, zt + 0.13), M.hierro, 8))
    out.append(cilindro("disco", 0.21, 0.05, (0, 0, zt + 0.42), M.hierro, 28, rot=(math.pi / 2, 0, 0)))
    out += emblema(M, 0, -0.02, zt + 0.42, 0.16)
    out += emblema(M, 0, 0.02, zt + 0.42, 0.16, 1)
    out.append(cilindro("punta", 0.06, 0.38, (0, 0, zt + 0.82), M.hierro, 8, r2=0.0))
    # tela principal delante del mástil, con faldón arriba, dos franjas y el emblema por delante y por detrás
    yt = -0.11
    out.append(tela_rasgada("tela", -0.62, 0.62, zt - 0.08, 3.2, yt, M.tela, 7, 16, 12, 0.32, 0.03))
    out.append(caja("faldon", (1.36, 0.05, 0.22), (0, yt - 0.01, zt - 0.13), M.tela))
    for s in (-1, 1):
        out.append(caja("franja", (0.035, 0.006, 1.9), (s * 0.5, yt - 0.016, zt - 1.2), M.mon))  # acaba antes de los desgarros
    out += emblema(M, 0, yt, zt - 1.35, 0.42)
    out += emblema(M, 0, yt, zt - 1.35, 0.42, 1)
    # colas estrechas a los lados (asoman por fuera de la tela) y borlas
    for s, sem in ((-1, 11), (1, 23)):
        out.append(tela_rasgada("cola", s * 0.72 - 0.08, s * 0.72 + 0.08, zt - 0.05, 2.7, -0.06, M.tela, sem, 4, 10, 0.25, 0.04))
        x = s * 0.95
        out.append(cilindro("cordon", 0.01, 0.45, (x, 0, zt - 0.1), M.cuerda, 6))
        out.append(esfera("nudo", 0.045, (x, 0, zt - 0.35), M.hierro, seg=8))
        out.append(cilindro("borla", 0.075, 0.42, (x, 0, zt - 0.6), M.tela, 12, r2=0.025))
    return out


def valla(M):
    """Valla de bambú de 6 m con postes de madera."""
    out = []
    bambu = M.bambu
    for k in range(5):
        out.append(caja("poste", (0.12, 0.12, 1.45), (-3 + k * 1.5, 0, 0.72), M.acento))
    for z in (0.45, 1.15):
        out.append(viga("larguero", (-3, 0, z), (3, 0, z), 0.06, M.madera))
    for k in range(40):
        out.append(cilindro("cana", 0.03, 1.25, (-2.93 + k * 0.15, 0.06, 0.63), bambu, 6))
    return out


def puente(M):
    """Puente en arco de madera con barandillas, pilares y estribos de piedra."""
    out = []
    L, hb, W, N = 7.0, 1.6, 2.4, 16

    def pz(x):
        return hb * (1 - (x / L) ** 2)
    xs = [-L + 2 * L * i / N for i in range(N + 1)]
    pts = [Vector((x, 0, pz(x))) for x in xs]
    out += linea(pts, W, M.suelo, 0.14)
    for s in (-1, 1):
        out += linea([p + Vector((0, s * (W / 2 - 0.12), -0.25)) for p in pts], 0.22, M.madera, 0.32)
        rail = [p + Vector((0, s * (W / 2 - 0.05), 0)) for p in pts]
        for i in range(0, N + 1, 2):
            p = rail[i]
            out.append(caja("poste_bar", (0.12, 0.12, 0.95), (p.x, p.y, p.z + 0.47), M.acento))
        for i in (0, N):
            p = rail[i]
            out.append(cilindro("giboshi", 0.1, 0.18, (p.x, p.y, p.z + 1.02), M.oro, 10, r2=0.02))
        out += linea([p + Vector((0, 0, 0.92)) for p in rail], 0.1, M.acento, 0.08)
        out += linea([p + Vector((0, 0, 0.45)) for p in rail], 0.06, M.acento, 0.06)
    for sx in (-1, 1):
        out.append(zocalo(M, sx * (L + 0.5), 0, 1.4, W + 0.8, 0.35))
        for k in (0.4, 0.7):
            x = sx * L * k
            for s in (-1, 1):
                out.append(cilindro("pilar", 0.13, pz(x), (x, s * (W / 2 - 0.25), pz(x) / 2 - 0.2), M.madera, 10))
    return out


EDIFICIOS = {"casa": casa, "santuario": santuario, "castillo": castillo, "yagura": yagura, "torii": torii,
             "puesto": puesto, "pozo": pozo, "carro": carro, "tablon": tablon, "farol": farol, "toro": toro,
             "estandarte": estandarte_poste, "valla": valla, "puente": puente,
             "muralla_recta": muralla_recta, "muralla_esquina": muralla_esquina, "muralla_puerta": muralla_puerta,
             "torre_esquina": torre_esquina, "escalera_muralla": escalera_muralla}

# vistas de dentro (posición, punto al que mira, objetivo en mm), relativas a la pieza
INTERIOR = {
    "casa": [((-1.3, -2.5, 2.1), (2.4, 1.6, 1.0), 18), ((0.5, 0.35, 2.3), (3.3, 2.9, 1.2), 18),
             ((-0.4, -2.4, 2.0), (-3.4, 2.6, 0.9), 18)],
    "santuario": [((2.2, -1.8, 2.6), (-0.3, 2.3, 1.8), 18), ((0.0, -1.3, 2.4), (0.0, 2.4, 1.9), 22)],
    "castillo": [((-W / 2 + 1.0, -D / 2 + 1.0, z + 1.7), (W / 3, D / 4, z + 1.0), 16) for (W, D, H), z in zip(PISOS, _pisos_z())],
    "yagura": [((1.0, -1.3, 7.7), (-0.6, 1.0, 6.0), 18)],
    "puesto": [((1.2, 0.6, 1.6), (-0.6, -2.8, 0.9), 22)],
    "torre_esquina": [((-3.0, -3.0, HM + 1.9), (2.5, 2.5, HM + 1.0), 16), ((-2.2, -2.2, HM + 5.2), (2.0, 2.0, HM + 4.1), 16)],
    "muralla_puerta": [((-5.0, 1.2, HM + 1.8), (4.5, -0.8, HM + 1.0), 18)],
}

# disposición del conjunto («todo»): pieza, x, y, giro en grados. El recinto del castillo se monta con piezas
# sueltas: tramos de 12 m, esquinas de 4 m, la puerta, dos torreones y escaleras al camino de ronda.
_RX, _RF, _RB = 32, 54, 106
LAYOUT = ([("castillo", 0, 86, 0),
           ("torre_esquina", -_RX, _RF, 0), ("torre_esquina", _RX, _RF, 0), ("muralla_puerta", 0, _RF, 0),
           ("muralla_esquina", -_RX, _RB, -90), ("muralla_esquina", _RX, _RB, 180),
           ("escalera_muralla", -18, _RF + 2, 0), ("escalera_muralla", 18, _RF + 2, 0), ("escalera_muralla", 0, _RB - 2, 180)]
          + [("muralla_recta", x, _RF, 0) for x in (-24, -12, 12, 24)]
          + [("muralla_recta", x, _RB, 180) for x in (-24, -12, 0, 12, 24)]
          + [("muralla_recta", -_RX, y, -90) for y in (62, 74, 86, 98)]
          + [("muralla_recta", _RX, y, 90) for y in (62, 74, 86, 98)]
          + [("casa", -24, 4, 0), ("santuario", -8, 4, 0), ("yagura", 8, 4, 0), ("puesto", 20, 2, 0),
             ("torii", -8, -5, 0), ("pozo", -26, -14, 0), ("carro", -20, -14, 0), ("tablon", -14, -14, 0),
             ("farol", -9, -14, 0), ("toro", -5, -14, 0), ("estandarte", -1, -14, 0), ("valla", 7, -14, 0),
             ("puente", 0, -26, 0)])

# ------------------------------------------------------------------ escena, cámaras y render
def escena_render(eng_w=1280, eng_h=800):
    sc = bpy.context.scene
    for e in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            sc.render.engine = e
            break
        except TypeError:
            pass
    sc.render.resolution_x = eng_w
    sc.render.resolution_y = eng_h
    vt = [i.identifier for i in sc.view_settings.bl_rna.properties["view_transform"].enum_items]
    sc.view_settings.view_transform = "AgX" if "AgX" in vt else "Filmic"
    w = bpy.data.worlds.new("cielo")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.5, 0.62, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    sc.world = w
    sol = bpy.data.lights.new("sol", "SUN")
    sol.energy = 3.2
    sol.angle = 0.08
    so = bpy.data.objects.new("sol", sol)
    so.rotation_euler = (math.radians(50), 0, math.radians(-35))
    sc.collection.objects.link(so)
    en(None)
    caja("terreno", (300, 300, 0.2), (0, 0, -0.1), mat("hierba", (0.18, 0.22, 0.12), 0.95))


def camara(nombre, pos, mira, lente=32):
    cd = bpy.data.cameras.new(nombre)
    cd.lens = lente
    cd.clip_start = 0.05
    cd.clip_end = 600
    o = bpy.data.objects.new(nombre, cd)
    o.location = pos
    d = Vector(mira) - Vector(pos)
    o.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(o)
    return o


def render(cam, ruta):
    sc = bpy.context.scene
    sc.camera = cam
    sc.render.filepath = ruta
    bpy.ops.render.render(write_still=True)


def construir(M, que, x, y, rot, nombre):
    col = coleccion(nombre)
    en(col)
    EDIFICIOS[que](M)
    T = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(rot), 4, "Z")
    for o in col.objects:
        uv_metros(o)
        o.matrix_basis = T @ o.matrix_basis
    en(None)
    return col, T

def limites(col):
    bpy.context.view_layer.update()
    lo, hi = Vector((1e9, 1e9, 1e9)), Vector((-1e9, -1e9, -1e9))
    for o in col.objects:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
            hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
    return lo, hi


def foto(col, ruta, dirc=(-0.55, -0.8, 0.42), lente=35):
    lo, hi = limites(col)
    c = (lo + hi) / 2
    diag = (hi - lo).length
    dist = max(diag * 1.15, (hi.z - lo.z) * 1.75, 4.0)  # las piezas altas y estrechas (estandarte) entran enteras
    render(camara("cam", c + Vector(dirc).normalized() * dist, c, lente), ruta)


def cerrar(col, nombre):
    """Aplica modificadores y une las piezas de un edificio en un solo objeto (las luces quedan aparte)."""
    mallas = [o for o in col.objects if o.type == "MESH"]
    if not mallas:
        return
    bpy.ops.object.select_all(action="DESELECT")
    for o in mallas:
        o.select_set(True)
    bpy.context.view_layer.objects.active = mallas[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    mallas[0].name = nombre


def vista_material():
    # Blender abre en «Sólido», que no pinta las fotos: guardamos las vistas 3D en «Vista previa del material»
    for sc in bpy.data.screens:
        for a in sc.areas:
            for s in a.spaces:
                if s.type == 'VIEW_3D':
                    s.shading.type = 'MATERIAL'
                    s.clip_end = 2000


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    que = argv[0] if argv else "casa"
    clan_arg = argv[1] if len(argv) > 1 else "norte"
    out = os.path.abspath(argv[2] if len(argv) > 2 else "artwork/edificios/capturas")
    os.makedirs(out, exist_ok=True)
    for clan in (list(PAL) if clan_arg == "todos" else [clan_arg]):
        limpiar()
        _creados.clear()
        escena_render()
        M = Mats(clan)
        sitios = LAYOUT if que == "todo" else [(que, 0, 0, 0)]
        piezas, vistos = [], set()
        for k, (n, x, y, rot) in enumerate(sitios):
            col, T = construir(M, n, x, y, rot, "%s_%s_%d" % (n, clan, k))
            piezas.append((n, col, T, n not in vistos))
            vistos.add(n)
        if que == "todo":
            pre = os.path.join(out, "kit_%s" % clan)
            render(camara("vista", (-110, -95, 95), (0, 40, 8), 24), pre + "_vista.png")
            render(camara("recinto", (-62, 16, 48), (0, 82, 10), 26), pre + "_recinto.png")
            render(camara("aldea", (-30, -32, 13), (-6, 0, 2), 26), pre + "_aldea.png")
        for n, col, T, primero in piezas:
            if not primero:
                continue
            foto(col, os.path.join(out, "%s_%s.png" % (n, clan)))
            for i, (pc, mc, lente) in enumerate(INTERIOR.get(n, [])):
                render(camara("cam_in", T @ Vector(pc), T @ Vector(mc), lente), os.path.join(out, "%s_%s_dentro%d.png" % (n, clan, i + 1)))
        for n, col, T, primero in piezas:
            cerrar(col, col.name)
        nombre = ("kit_%s" % clan) if que == "todo" else ("%s_%s" % (que, clan))
        vista_material()   # que se abra con las texturas a la vista
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(out, "..", nombre + ".blend")))

if __name__ == "__main__":
    main()