# Ayudas para los comandos: vista 3D, captura del visor y materiales.
import bpy, os, math
D = os.path.dirname(os.path.abspath(__file__)) # esta carpeta (junto al .blend)


def run(name):
    # abre el script en el editor de texto (para que se vea) y lo ejecuta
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


def view(axis="FRONT", sel=None, persp=False, rot=None, dist=None, center=None):
    win, area, reg = view3d()
    sp = area.spaces.active
    r3 = sp.region_3d
    with bpy.context.temp_override(window=win, area=area, region=reg):
        bpy.ops.view3d.view_axis(type=axis)
        if sel:
            bpy.ops.object.select_all(action="DESELECT")
            for o in sel:
                o.select_set(True)
            bpy.ops.view3d.view_selected()
        else:
            bpy.ops.view3d.view_all()
    if rot is not None:
        from mathutils import Euler
        r3.view_rotation = Euler(rot, "XYZ").to_quaternion()
    if dist is not None:
        r3.view_distance = dist
    if center is not None:
        r3.view_location = center
    r3.view_perspective = "PERSP" if persp else "ORTHO"


def shot(name):
    # captura del visor tal como lo ves (render OpenGL de la vista)
    win, area, reg = view3d()
    sc = bpy.context.scene
    sc.render.resolution_x = 900
    sc.render.resolution_y = 1100
    sc.render.film_transparent = False
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = os.path.join(D, "capturas", name + ".png")
    os.makedirs(os.path.join(D, "capturas"), exist_ok=True)
    with bpy.context.temp_override(window=win, area=area, region=reg):
        bpy.ops.render.opengl(write_still=True, view_context=True)
    print("CAPTURA", sc.render.filepath)


def mat(name, col, metal=0.0, rough=0.5, emit=None, strength=0.0):
    # sin luz, como el modelo anime (MToon importado como emisión): el color se ve tal cual.
    # Los metales llevan un toque más claro; lo que brilla (emit) usa su color con más fuerza.
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    c = emit if emit is not None else tuple(min(1.0, v * (1.0 + metal * 0.6)) for v in col)
    em.inputs["Color"].default_value = (*c, 1)
    em.inputs["Strength"].default_value = max(1.0, strength) if emit is not None and strength > 1.0 else 1.0
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    if emit is None:
        # relieve suave para que se vea la forma: algo más claro arriba y de frente, más oscuro en los bordes
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        lw = nt.nodes.new("ShaderNodeLayerWeight")
        lw.inputs["Blend"].default_value = 0.35
        arriba = nt.nodes.new("ShaderNodeMath")
        arriba.operation = "MULTIPLY_ADD" # 0.85 + 0.4 * normal.z
        arriba.inputs[1].default_value = 0.4
        arriba.inputs[2].default_value = 0.85
        borde = nt.nodes.new("ShaderNodeMath")
        borde.operation = "MULTIPLY_ADD" # menos luz en los bordes
        borde.inputs[1].default_value = -0.55
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        ca = [i for i in mix.inputs if i.name == "A" and i.type == "RGBA"][0]
        cb = [i for i in mix.inputs if i.name == "B" and i.type == "RGBA"][0]
        ca.default_value = (*c, 1)
        nt.links.new(geo.outputs["Normal"], sep.inputs[0])
        nt.links.new(sep.outputs["Z"], arriba.inputs[0])
        nt.links.new(lw.outputs["Facing"], borde.inputs[0])
        nt.links.new(arriba.outputs[0], borde.inputs[2])
        nt.links.new(borde.outputs[0], cb)
        nt.links.new([o for o in mix.outputs if o.type == "RGBA"][0], em.inputs["Color"])
    return m


def link(o, coll="Personaje"):
    c = bpy.data.collections.get(coll)
    if c is None:
        c = bpy.data.collections.new(coll)
        bpy.context.scene.collection.children.link(c)
    for uc in list(o.users_collection):
        uc.objects.unlink(o)
    c.objects.link(o)
    return o
