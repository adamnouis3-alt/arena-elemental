# Builds assets/trees/arboles.glb from the user's own vegetation library (tours3d veg.glb).
# Per tree: decimate to a game budget, bake game scale, encode leaf flag + shade in UV0 (u=shade/2, v=leaf).
import bpy, sys, colorsys
src, out = sys.argv[-2], sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
# name: (source, target tris, scale xz, scale y)
SPEC = {"pino": ("Veg_pine", 1300, 0.55, 0.6), "cipres": ("Veg_cypress", 700, 1.25, 0.72),
        "roble": ("Veg_oak", 1100, 0.55, 0.55), "olivo": ("Veg_olive", 1000, 0.85, 0.95)}
mat = bpy.data.materials.new("arbol")
keep = []
for name, (sn, tris, sxz, sy) in SPEC.items():
    o = bpy.data.objects[sn]
    bpy.context.view_layer.objects.active = o
    n = len(o.data.polygons)
    d = o.modifiers.new("dec", "DECIMATE"); d.ratio = min(1.0, tris / n); d.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="dec")
    o.scale = (o.scale[0] * sxz, o.scale[1] * sxz, o.scale[2] * sy)
    o.location = (0, 0, 0); o.rotation_euler = (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = o.data
    ca = me.color_attributes[0]
    uv = me.uv_layers.new(name="UVMap") if not me.uv_layers else me.uv_layers[0]
    for li, lp in enumerate(me.loops):
        c = ca.data[li if ca.domain == "CORNER" else lp.vertex_index].color
        r, g, b = c[0], c[1], c[2]
        h, l, s = colorsys.rgb_to_hls(r, g, b)
        leaf = 1.0 if (g > r * 1.02 and g >= b) else 0.0
        ref = 0.09 if leaf else 0.12
        shade = max(0.35, min(1.9, (0.2126 * r + 0.7152 * g + 0.0722 * b) / ref))
        uv.data[li].uv = (shade / 2.0, 1.0 - leaf)  # glTF stores V flipped: the game reads UV.y = leaf
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    for uvl in list(me.uv_layers)[1:]:
        me.uv_layers.remove(uvl)
    me.materials.clear(); me.materials.append(mat)
    o.name = name; me.name = name
    print("TREE", name, len(me.polygons), "dims %.2f %.2f %.2f" % tuple(o.dimensions))
    keep.append(o)
bpy.ops.object.select_all(action="DESELECT")
for o in keep: o.select_set(True)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
    export_texcoords=True, export_normals=True, export_materials="EXPORT", export_image_format="NONE", export_vertex_color="NONE")
