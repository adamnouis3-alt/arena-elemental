# Ayudas para crear personajes desde cero: ejecutar pasos, vistas, capturas y materiales anime.
import bpy, os, math
D = os.path.dirname(os.path.abspath(__file__)) # esta carpeta (artwork/personajes/scripts)
RAIZ = os.path.dirname(D) # artwork/personajes


def run(name):
    # abre el paso en el editor de texto (para que se vea) y lo ejecuta
    p = os.path.join(D, "pasos", name + ".py")
    t = bpy.data.texts.get(name + ".py")
    if t is not None:
        bpy.data.texts.remove(t)
    t = bpy.data.texts.load(p)
    for win in bpy.context.window_manager.windows:
        for area in win.screen.areas:
            if area.type == "TEXT_EDITOR":
                area.spaces.active.text = t
                area.spaces.active.top = 0
    exec(compile(t.as_string(), p, "exec"), {"__name__": "__main__", "bpy": bpy})
    print("HECHO", name)


def view3d():
    for win in bpy.context.window_manager.windows:
        for area in win.screen.areas:
            if area.type == "VIEW_3D":
                reg = [r for r in area.regions if r.type == "WINDOW"][0]
                return win, area, reg
    return None, None, None


def view(axis="FRONT", persp=False, rot=None, dist=None, center=None, shading=None):
    win, area, reg = view3d()
    sp = area.spaces.active
    r3 = sp.region_3d
    with bpy.context.temp_override(window=win, area=area, region=reg):
        bpy.ops.view3d.view_axis(type=axis)
    if rot is not None:
        from mathutils import Euler
        r3.view_rotation = Euler(rot, "XYZ").to_quaternion()
    if dist is not None:
        r3.view_distance = dist
    if center is not None:
        r3.view_location = center
    r3.view_perspective = "PERSP" if persp else "ORTHO"
    if shading:
        sp.shading.type = shading
    sp.overlay.show_bones = True


def shot(name, w=900, h=1100):
    # captura rápida de la vista 3D tal como se ve
    win, area, reg = view3d()
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = os.path.join(RAIZ, "capturas", "vista_" + name + ".png")
    os.makedirs(os.path.join(RAIZ, "capturas"), exist_ok=True)
    ov = area.spaces.active.overlay
    antes = ov.show_overlays
    ov.show_overlays = False # sin rejilla ni huesos en la captura
    with bpy.context.temp_override(window=win, area=area, region=reg):
        bpy.ops.render.opengl(write_still=True, view_context=True)
    ov.show_overlays = antes
    print("CAPTURA", sc.render.filepath)


def mirar(nombre="cuerpo", centro=(0, 0, 0.88), dist=2.3):
    # capturas de frente, lado y tres cuartos para revisar la forma
    view("FRONT", center=centro, dist=dist)
    shot(nombre + "_frente")
    view("RIGHT", center=centro, dist=dist)
    shot(nombre + "_lado")
    from math import radians
    view("FRONT", rot=(radians(80), 0, radians(35)), center=centro, dist=dist, persp=True)
    shot(nombre + "_34")
    view("FRONT", center=centro, dist=dist)


def link(o, coll="Personaje"):
    c = bpy.data.collections.get(coll)
    if c is None:
        c = bpy.data.collections.new(coll)
        bpy.context.scene.collection.children.link(c)
    for uc in list(o.users_collection):
        uc.objects.unlink(o)
    c.objects.link(o)
    return o


def pegar(o, hueso, esq="Esqueleto"):
    # la pieza sigue a un hueso sin moverse de donde está
    e = bpy.data.objects[esq]
    bpy.context.view_layer.update()
    mw = o.matrix_world.copy()
    o.parent = e
    o.parent_type = "BONE"
    o.parent_bone = hueso
    bpy.context.view_layer.update()
    o.matrix_world = mw


def activo(o):
    for s in bpy.context.selected_objects:
        s.select_set(False)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)


def oscuro(c, k=0.55):
    # color de la sombra anime: más oscuro y algo más frío (violeta)
    return (c[0] * k * 0.9, c[1] * k * 0.85, c[2] * k * 1.1 + 0.01)


def toon(name, col, sombra=None, brillo=0.0):
    # dos tonos con corte nítido (luz y sombra) más un borde de luz suave, como el anime
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    dif = nt.nodes.new("ShaderNodeBsdfDiffuse")
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "CONSTANT"
    e = ramp.color_ramp.elements
    e[0].position = 0.0
    e[0].color = (*(sombra or oscuro(col)), 1)
    e[1].position = 0.42
    e[1].color = (*col, 1)
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(dif.outputs[0], s2r.inputs[0])
    nt.links.new(s2r.outputs["Color"], ramp.inputs[0])
    if brillo > 0: # borde de luz (rim) en los contornos
        lw = nt.nodes.new("ShaderNodeLayerWeight")
        lw.inputs["Blend"].default_value = 0.25
        rr = nt.nodes.new("ShaderNodeValToRGB")
        rr.color_ramp.interpolation = "CONSTANT"
        rr.color_ramp.elements[1].position = 0.75
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "ADD"
        ca = [i for i in mix.inputs if i.name == "A" and i.type == "RGBA"][0]
        cb = [i for i in mix.inputs if i.name == "B" and i.type == "RGBA"][0]
        fac = [i for i in mix.inputs if i.name == "Factor" and i.type == "VALUE"][0]
        fac.default_value = brillo
        nt.links.new(lw.outputs["Facing"], rr.inputs[0])
        nt.links.new(ramp.outputs["Color"], ca)
        nt.links.new(rr.outputs["Color"], cb)
        nt.links.new([o for o in mix.outputs if o.type == "RGBA"][0], em.inputs["Color"])
    else:
        nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def plano(name, col):
    # color plano sin luz (ojos, boca, detalles dibujados)
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (*col, 1)
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def contorno_mat():
    # línea negra del contorno (casco invertido: solo se ven sus caras de atrás)
    m = plano("Contorno", (0.02, 0.015, 0.03))
    m.use_backface_culling = True
    return m


def contorno(o, grosor=0.0025):
    # añade la línea de contorno a un objeto (modificador Solidify con normales invertidas)
    m = contorno_mat()
    if m.name not in [s.name for s in o.data.materials if s]:
        o.data.materials.append(m)
    idx = [s.name if s else "" for s in o.data.materials].index(m.name)
    s = o.modifiers.get("Contorno") or o.modifiers.new("Contorno", "SOLIDIFY")
    s.thickness = grosor
    s.offset = 1.0
    s.use_flip_normals = True
    s.use_rim = False
    s.material_offset = idx
    s.use_even_offset = False # con grosor «uniforme», las puntas finas del pelo se disparan al doblarse
    s.use_quality_normals = True
    return s


def foto(name, eje="FRONT", centro=(0, 0, 0.88), alto=1.95, res=(1200, 1600)):
    # foto nítida con EEVEE desde una cámara ortográfica (sin píxeles: antialias alto)
    sc = bpy.context.scene
    cam = bpy.data.objects.get("Camara_fotos")
    if cam is None:
        cam = bpy.data.objects.new("Camara_fotos", bpy.data.cameras.new("Camara_fotos"))
        link(cam, "Escena")
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = alto * max(1.0, res[1] / res[0])
    dirs = {"FRONT": ((0, -4, 0), (math.radians(90), 0, 0)),
            "BACK": ((0, 4, 0), (math.radians(90), 0, math.radians(180))),
            "LEFT": ((4, 0, 0), (math.radians(90), 0, math.radians(90))),
            "TRES": ((2.6, -3.0, 0.5), (math.radians(84), 0, math.radians(41)))}
    off, rot = dirs[eje]
    cam.location = (centro[0] + off[0], centro[1] + off[1], centro[2] + off[2])
    cam.rotation_euler = rot
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = os.path.join(RAIZ, "capturas", name + ".png")
    os.makedirs(os.path.join(RAIZ, "capturas"), exist_ok=True)
    bpy.ops.render.render(write_still=True)
    print("FOTO", sc.render.filepath)
