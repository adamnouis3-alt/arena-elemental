# Lleva las casas con interior (casas.py) al juego: godot/assets/ciudades.
#   <clan>_<variante>.gltf (+ .bin): dos nodos, «exterior» (siempre visible) e «interior» (el juego lo dibuja de cerca).
#   tex/: texturas de 1K compartidas por los tres clanes. Son las fotos en gris: el color del clan va en el factor
#         del material (baseColorFactor), porque el exportador glTF no se lleva los nodos de tinte de mat_foto.
#   casas.json: colisión, puntos (mercader…) y luces de cada variante, ya en coordenadas de Godot
#         (x, y arriba, z = -y de Blender; el frente de la casa mira a +Z).
# Uso (desde la raíz del repositorio):
#   blender -b --python artwork/edificios/scripts/exportar_godot.py -- <clan|todos> [variante|todas] [carpeta_capturas]
import bpy, json, math, os, sys, tempfile
import numpy as np
from mathutils import Vector

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import japones as J
import casas as C
import ciudad

RAIZ = os.path.abspath(os.path.join(AQUI, "..", "..", ".."))
DST = os.path.join(RAIZ, "godot", "assets", "ciudades")
TEX = os.path.join(DST, "tex")
TAM = 1024
SAT_JUEGO = 0.5  # saturación que conservan los colores de los materiales en el juego (1 = como en Blender)

# variante: (ancho, fondo, pisos, tipo, semilla). Pocas variantes: la ciudad las repite giradas y con otro clan.
VARIANTES = {
    "tienda_a": (7.0, 10.5, 2, "tienda", 11),
    "tienda_b": (6.0, 11.0, 2, "tienda", 23),
    "tienda_c": (8.5, 10.0, 1, "tienda", 37),
    "casa_a": (6.5, 9.5, 2, "casa", 41),
    "casa_b": (5.5, 9.0, 1, "casa", 53),
    "casa_c": (7.5, 10.0, 2, "casa", 67),
    "kura_a": (5.5, 8.0, 2, "kura", 71),
    "posada_a": (10.0, 12.0, 2, "posada", 83),
}

_tex = {}


def _a_lineal(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def _a_srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.clip(c, 0, None), 1 / 2.4) - 0.055)


# la rugosidad no va tal cual al juego: el exportador la mete en su propia textura (png), así que su fuente
# se escribe fuera del proyecto
FUENTE = os.path.join(tempfile.gettempdir(), "arena_casas_fuente")


def _guardar(nombre, rgb, carpeta=TEX):
    os.makedirs(carpeta, exist_ok=True)
    ruta = os.path.join(carpeta, nombre + ".jpg")
    im = bpy.data.images.new(nombre, TAM, TAM, alpha=False)
    px = np.ones((TAM * TAM, 4), dtype=np.float32)
    px[:, :3] = np.clip(rgb, 0, 1)
    im.pixels.foreach_set(px.ravel())
    im.filepath_raw = ruta
    im.file_format = "JPEG"
    bpy.context.scene.render.image_settings.quality = 90
    im.save()
    bpy.data.images.remove(im)
    _sin_metadatos(ruta)
    return bpy.data.images.load(ruta, check_existing=True)


def _sin_metadatos(ruta):
    """Quita los bloques APP1 (Exif) y APP2 (perfil ICC) que escribe Blender: con ellos Godot no lee el JPEG."""
    b = open(ruta, "rb").read()
    out, i = bytearray(b[:2]), 2
    while i + 4 <= len(b):
        m, ln = b[i + 1], b[i + 2] * 256 + b[i + 3]
        if m == 0xDA:  # empieza la imagen: el resto, tal cual
            out += b[i:]
            break
        if m not in (0xE1, 0xE2):
            out += b[i:i + 2 + ln]
        i += 2 + ln
    open(ruta, "wb").write(bytes(out))


def _leer(ruta):
    im = bpy.data.images.load(ruta, check_existing=False)
    im.scale(TAM, TAM)
    px = np.empty(TAM * TAM * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    bpy.data.images.remove(im)
    return px.reshape(-1, 4)[:, :3]  # valores tal como están en el archivo (sRGB en el color, datos en el resto)


def tex_color(ruta, sat):
    """Foto en gris como la deja el nodo HueSaturation de mat_foto (sat = saturación que queda), estirada para
    aprovechar el rango. Devuelve (imagen, q): el factor del material se multiplica por q."""
    clave = ("c", ruta, round(sat, 3))
    if clave not in _tex:
        lin = _a_lineal(_leer(ruta))
        v = lin.max(1, keepdims=True)
        g = v - (v - lin) * sat  # HSV: bajar la saturación conserva el valor (el canal más alto)
        q = float(np.percentile(g, 99.5))
        base = os.path.basename(ruta).split("_")[0]
        nombre = "%s_c%02d" % (base, round(sat * 100))
        _tex[clave] = (_guardar(nombre, _a_srgb(g / q)), q)
    return _tex[clave]


def tex_datos(ruta, mult=1.0, sufijo="r"):
    clave = ("d", ruta, round(mult, 3))
    if clave not in _tex:
        d = _leer(ruta) * mult
        base = os.path.basename(ruta).split("_")[0]
        nombre = "%s_%s%03d" % (base, sufijo, round(mult * 100))
        im = _guardar(nombre, d, FUENTE if sufijo == "r" else TEX)
        im.colorspace_settings.name = "Non-Color"
        _tex[clave] = (im, 1.0)
    return _tex[clave]


def mat_gltf(m, avisos):
    """Rehace un material de foto de mat_foto con nodos que el exportador glTF entiende:
    textura gris × factor (Mix multiplicar) → color base; rugosidad y relieve en sus texturas de 1K."""
    if getattr(m, "_hecho", False) or not m.use_nodes:
        return
    nt = m.node_tree
    imgs = [n for n in nt.nodes if n.type == "TEX_IMAGE" and n.image]
    if not imgs:  # material de color liso (género, metal…): solo se apaga el color
        bc = J._bsdf(m).inputs["Base Color"] if J._bsdf(m) else None
        if bc is not None and not bc.is_linked:
            c = list(bc.default_value)
            lum = 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
            bc.default_value = (*[lum + (v - lum) * SAT_JUEGO for v in c[:3]], 1.0)
        return
    b = J._bsdf(m)
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    ic = next(n for n in imgs if "_Color" in n.image.filepath)
    ir = next((n for n in imgs if "_Roughness" in n.image.filepath), None)
    inm = next((n for n in imgs if "_NormalGL" in n.image.filepath), None)
    hs = next((n for n in nt.nodes if n.type == "HUE_SAT"), None)
    mx = next((n for n in nt.nodes if n.type == "MIX" and n.blend_type == "MULTIPLY"), None)
    mm = next((n for n in nt.nodes if n.type == "MATH" and n.operation == "MULTIPLY"), None)
    nmn = next((n for n in nt.nodes if n.type == "NORMAL_MAP"), None)
    sat = hs.inputs["Saturation"].default_value if hs else 1.0
    fac = list(mx.inputs[7].default_value)[:3] if mx else [1.0, 1.0, 1.0]
    rough = mm.inputs[1].default_value if mm else 1.0
    fuerza = nmn.inputs["Strength"].default_value if nmn else 1.0
    emis = b.inputs["Emission Strength"].default_value
    rc = bpy.path.abspath(ic.image.filepath)
    rr = bpy.path.abspath(ir.image.filepath) if ir else None  # las rutas, antes de borrar los nodos
    rn = bpy.path.abspath(inm.image.filepath) if inm else None
    imc, q = tex_color(rc, sat)
    f = [v * q for v in fac]
    # la luz del juego (sol fuerte, estilo anime, sin el AgX de Blender) aviva los colores: se acercan a su gris
    lum = 0.2126 * f[0] + 0.7152 * f[1] + 0.0722 * f[2]
    f = [lum + (v - lum) * SAT_JUEGO for v in f]
    if max(f) > 1.0:
        avisos.append("%s: factor %s > 1, recortado" % (m.name, [round(v, 2) for v in f]))
    f = [min(1.0, v) for v in f]
    for n in list(nt.nodes):
        if n not in (b, out):
            nt.nodes.remove(n)
    c = nt.nodes.new("ShaderNodeTexImage")
    c.image = imc
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1.0
    nt.links.new(c.outputs["Color"], mix.inputs[6])
    mix.inputs[7].default_value = (*f, 1.0)
    nt.links.new(mix.outputs[2], b.inputs["Base Color"])
    if rr:
        r = nt.nodes.new("ShaderNodeTexImage")
        r.image = tex_datos(rr, rough)[0]
        nt.links.new(r.outputs["Color"], b.inputs["Roughness"])
    if rn:
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = tex_datos(rn, 1.0, "n")[0]
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = fuerza
        nt.links.new(n.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    if emis > 0:  # celosías de papel con luz detrás: emisión de color fijo
        b.inputs["Emission Color"].default_value = (*f, 1.0)
        b.inputs["Emission Strength"].default_value = emis


def _juntar(objs, nombre):
    mallas = [o for o in objs if o.type == "MESH" and o.name in bpy.data.objects]
    bpy.ops.object.select_all(action="DESELECT")
    for o in mallas:
        o.select_set(True)
    bpy.context.view_layer.objects.active = mallas[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = nombre
    return o


def _g(p):
    """Punto de Blender (x, y, z) a Godot (x, y arriba, z = -y)."""
    return [round(p[0], 3), round(p[2], 3), round(-p[1], 3)]


def colision_godot(col, luces, w, d):
    cajas = [{"x0": c[0], "x1": c[3], "y0": c[2], "y1": c[5], "z0": -c[4], "z1": -c[1]} for c in col.cajas]
    suelos = [{"x0": s[0], "x1": s[2], "z0": -s[3], "z1": -s[1], "y": s[4]} for s in col.suelos]
    # rampa: la altura va de h0 (en z0) a h1 (en z1)
    rampas = [{"x0": r[0], "x1": r[2], "z0": -r[3], "z1": -r[1], "h0": r[5], "h1": r[4]} for r in col.rampas]
    return {"w": w, "d": d, "cajas": cajas, "suelos": suelos, "rampas": rampas,
            "puntos": {k: _g(v) for k, v in col.puntos.items()}, "luces": [_g(p) for p in luces]}


def construir(clan, var, capturas):
    w, d, pisos, tipo, sem = VARIANTES[var]
    J.limpiar()
    J._creados.clear()
    J.escena_render(900, 600)
    M = J.Mats(clan)
    ciudad.mats_ciudad(M)
    J.en(None)
    ext, inn, col = C.machiya(M, w, d, pisos, tipo, sem)
    for o in ext + inn:
        J.uv_metros(o)
    luces = [tuple(o.location) for o in J._creados if o.type == "LIGHT"]
    if capturas:  # fuera, de día, y dentro con sus lámparas
        J.render(J.camara("fuera", (-w * 1.2, -d * 1.6, 5.5), (0, 0, 3.2), 30), os.path.join(capturas, "%s_%s_fuera.png" % (clan, var)))
        J.render(J.camara("dentro", (w / 2 - 0.7, -d / 2 + 0.9, 1.9), (-w / 2 + 1.5, d / 2 - 1.0, 1.2), 18), os.path.join(capturas, "%s_%s_dentro.png" % (clan, var)))
        J.render(J.camara("arriba", (w / 2 - 0.5, -d / 2 + 1.3, 5.3), (-w / 2 + 1.0, d / 2 - 0.5, 4.2), 18), os.path.join(capturas, "%s_%s_arriba.png" % (clan, var)))
    avisos = []
    for m in {s.material for o in ext + inn if o.type == "MESH" for s in o.material_slots if s.material}:
        mat_gltf(m, avisos)
    for a in avisos:
        print("AVISO", a)
    e = _juntar(ext, "exterior")
    i = _juntar(inn, "interior")
    bpy.ops.object.select_all(action="DESELECT")
    e.select_set(True)
    i.select_set(True)
    ruta = os.path.join(DST, "%s_%s.gltf" % (clan, var))
    bpy.ops.export_scene.gltf(filepath=ruta, export_format="GLTF_SEPARATE", export_texture_dir="tex",
                              use_selection=True, export_lights=False, export_cameras=False, export_yup=True,
                              export_apply=True, export_image_format="AUTO")
    print("ESCRITO", ruta, len(e.data.polygons) + len(i.data.polygons), "caras")
    return colision_godot(col, luces, w, d)


# ---------------- piezas de la ciudad (kit de japones.py) ----------------
# Tramo de muralla: cada lado mide 2·(A + 2) = 141 m (A = 68,5 en planta2.gd CITIES): torreón de 9 m en cada
# esquina, puerta de 12 m en medio y 5 tramos a cada lado de la puerta (ciudades.gd WALL_L).
LM = (2 * (68.5 + 2.0) - 9.0 - 12.0) / 10


def _col_pieza(nombre):
    """Colisión de cada pieza en coordenadas de Blender (el frente, o el lado de fuera de la muralla, mira a -Y).
    Cajas sencillas: las murallas, los torreones y la torre del castillo son macizos; a la base del castillo
    se sube por la escalera (rampa) y por arriba se anda."""
    col = C.Col()
    HM = J.HM
    if nombre == "muralla":
        col.caja(-LM / 2, -2.8, 0, LM / 2, 2.4, HM + 2.6)
    elif nombre == "puerta":
        for s in (-1, 1):  # bloques de piedra a los lados del paso (3,8 m libres entre las hojas abiertas)
            col.caja(min(s * 1.95, s * 6.0), -2.8, 0, max(s * 1.95, s * 6.0), 2.4, HM + 5.8)
        col.caja(-1.95, -2.8, HM - 0.5, 1.95, 2.4, HM + 5.8)  # casa de guardia encima del paso
    elif nombre == "torre":
        col.caja(-5.3, -5.3, 0, 4.9, 4.9, HM + 9.0)
    elif nombre == "castillo":
        hb, n = J.HB_CASTILLO, 32
        y0 = -11.0 - n * 0.32  # pie de la escalera
        col.caja(-14.75, -12.75, 0, -1.6, 12.75, hb)
        col.caja(1.6, -12.75, 0, 14.75, 12.75, hb)
        col.caja(-1.6, -11.0, 0, 1.6, 12.75, hb)
        # la rampa llega arriba 0,6 m antes de la base y sigue un rellano: así el jugador (radio 0,38) ya está
        # a la altura de la explanada cuando toca la piedra
        col.rampa(-1.6, y0, 1.6, -11.6, 0.0, hb)
        col.suelo(-1.6, -11.6, 1.6, -10.9, hb)
        for s in (-1, 1):  # pretiles de la escalera
            col.caja(min(s * 1.6, s * 2.1), y0, 0, max(s * 1.6, s * 2.1), -11.0, hb + 0.5)
        W, D = J.PISOS[0][0], J.PISOS[0][1]
        col.caja(-W / 2, -D / 2, hb, W / 2, D / 2, hb + sum(p[2] for p in J.PISOS) + 3.5)
        col.puntos["entrada"] = [0.0, y0 - 1.5, 0.0]
    elif nombre == "puesto":
        col.caja(-2.4, -1.1, 0, 2.4, 1.1, 2.8)
        col.puntos["mercader"] = [0.0, 0.25, 0.1]
    elif nombre == "pozo":
        col.caja(-1.25, -0.95, 0, 1.25, 0.95, 2.6)
    elif nombre == "farol":
        col.caja(-0.2, -0.2, 0, 0.2, 0.2, 2.9)
    elif nombre == "toro":
        col.caja(-0.45, -0.45, 0, 0.45, 0.45, 2.5)
    elif nombre == "estandarte":
        col.caja(-0.25, -0.25, 0, 0.25, 0.25, 4.6)
    elif nombre == "torii":
        for s in (-1, 1):
            col.caja(s * 2.0 - 0.27, -0.27, 0, s * 2.0 + 0.27, 0.27, 4.6)
    elif nombre == "tablon":
        col.caja(-1.15, -0.2, 0, 1.15, 0.2, 2.4)
    elif nombre == "carro":
        col.caja(-0.7, -2.9, 0, 0.7, 1.15, 1.5)
    return col


PIEZAS = {
    "muralla": lambda M: J.muralla_recta(M, LM),
    "puerta": lambda M: J.muralla_puerta(M),
    "torre": J.torre_esquina,
    "castillo": J.castillo,
    "puesto": J.puesto,
    "pozo": J.pozo,
    "farol": J.farol,
    "toro": J.toro,
    "estandarte": J.estandarte_poste,
    "torii": J.torii,
    "tablon": J.tablon,
    "carro": J.carro,
}
CON_LUZ = ("farol", "toro")  # las demás piezas: sin luz de verdad en el juego (sus lámparas brillan por el material)


def construir_pieza(clan, nombre):
    J.limpiar()
    J._creados.clear()
    J.escena_render(900, 600)
    M = J.Mats(clan)
    ciudad.mats_ciudad(M)
    J.en(None)
    objs = [o for o in PIEZAS[nombre](M) if o is not None]
    for o in objs:
        if o.type == "MESH":
            J.uv_metros(o)
    luces = [tuple(o.location) for o in J._creados if o.type == "LIGHT"] if nombre in CON_LUZ else []
    avisos = []
    for m in {s.material for o in objs if o.type == "MESH" for s in o.material_slots if s.material}:
        mat_gltf(m, avisos)
    e = _juntar(objs, "exterior")
    bpy.ops.object.select_all(action="DESELECT")
    e.select_set(True)
    ruta = os.path.join(DST, "%s_%s.gltf" % (clan, nombre))
    bpy.ops.export_scene.gltf(filepath=ruta, export_format="GLTF_SEPARATE", export_texture_dir="tex",
                              use_selection=True, export_lights=False, export_cameras=False, export_yup=True,
                              export_apply=True, export_image_format="AUTO")
    print("ESCRITO", ruta, len(e.data.polygons), "caras")
    xs = [v[0] for v in e.bound_box]
    ys = [v[1] for v in e.bound_box]
    return colision_godot(_col_pieza(nombre), luces, round(max(xs) - min(xs), 2), round(max(ys) - min(ys), 2))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    clanes = list(J.PAL) if not argv or argv[0] == "todos" else [argv[0]]
    if len(argv) > 1 and argv[1] in ("piezas",) + tuple(PIEZAS):
        ruta_json = os.path.join(DST, "casas.json")
        datos = json.load(open(ruta_json, encoding="utf-8")) if os.path.exists(ruta_json) else {}
        for clan in clanes:
            for p in (PIEZAS if argv[1] == "piezas" else [argv[1]]):
                _tex.clear()
                datos[p] = construir_pieza(clan, p)
        with open(ruta_json, "w", encoding="utf-8") as f:
            json.dump(datos, f, ensure_ascii=False, indent=1)
        return
    vars_ = list(VARIANTES) if len(argv) < 2 or argv[1] == "todas" else [argv[1]]
    capturas = os.path.abspath(argv[2]) if len(argv) > 2 else None
    os.makedirs(TEX, exist_ok=True)
    if capturas:
        os.makedirs(capturas, exist_ok=True)
    ruta_json = os.path.join(DST, "casas.json")
    datos = json.load(open(ruta_json, encoding="utf-8")) if os.path.exists(ruta_json) else {}
    for clan in clanes:
        for v in vars_:
            _tex.clear()
            datos[v] = construir(clan, v, capturas)  # la colisión es igual en los tres clanes
    with open(ruta_json, "w", encoding="utf-8") as f:
        json.dump(datos, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
