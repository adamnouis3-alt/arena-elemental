# FOTOS ANIME: sombra de dos tonos marcada, luz desde delante a la izquierda y fotos nítidas con EEVEE
# (1200 x 1600, sin píxeles) de frente, tres cuartos y espalda, en artwork/personajes/capturas/.
import bpy, math, sys
sys.path.insert(0, bpy.path.abspath("//scripts")) # junto al .blend
import pj

CORTE = 0.42 # dónde pasa de luz a sombra (más alto = más sombra)
for m in bpy.data.materials:
    if not m.use_nodes:
        continue
    for n in m.node_tree.nodes:
        if n.type == "VALTORGB" and n.inputs[0].links and n.inputs[0].links[0].from_node.type == "SHADERTORGB":
            n.color_ramp.elements[1].position = 0.2 if m.name == "Piel" else CORTE # la cara casi sin manchas de sombra
sol = bpy.data.objects["Sol"]
sol.rotation_euler = (math.radians(38), math.radians(0), math.radians(-12)) # luz casi de frente y desde arriba, como la referencia
sol.data.energy = 3.0
sc = bpy.context.scene
sc.eevee.taa_render_samples = 64
sc.render.filter_size = 1.0
for f in range(1, 47): # fotograma a fotograma para que la física se asiente (cabeza recta en el 46)
    sc.frame_set(f)
for nombre, eje in (("heroe_frente", "FRONT"), ("heroe_34", "TRES"), ("heroe_espalda", "BACK")):
    pj.foto(nombre, eje, centro=(0, 0, 0.88), alto=1.95)
pj.foto("heroe_cara", "FRONT", centro=(0, 0, 1.56), alto=0.42, res=(1200, 1200))
