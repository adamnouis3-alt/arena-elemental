# GUARDAR BASE: el cuerpo base con su esqueleto (referencia para los demás personajes y criaturas)
# y el esqueleto solo (para otros proyectos). Cada uno en .blend (Blender) y .glb (Godot y otros motores).
import bpy, os, sys
sys.path.insert(0, bpy.path.abspath("//scripts")) # junto al .blend
import pj

pj.run("reposo")
ESQ = bpy.data.objects["Esqueleto"]
CUERPO = bpy.data.objects["Cuerpo"]
BASE = os.path.join(pj.RAIZ, "base")
os.makedirs(BASE, exist_ok=True)
bpy.ops.wm.save_mainfile()

# 1) cuerpo base + esqueleto
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BASE, "base_humano.blend"), copy=True)
# 2) solo el esqueleto: en otro .blend se trae con Archivo > Anexar > base/esqueleto_humanoide.blend > Object > Esqueleto
bpy.data.libraries.write(os.path.join(BASE, "esqueleto_humanoide.blend"), {ESQ}, fake_user=True)


def exportar(nombre, objetos):
    for s in bpy.context.selected_objects:
        s.select_set(False)
    for o in objetos:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objetos[0]
    bpy.ops.export_scene.gltf(filepath=os.path.join(BASE, nombre + ".glb"), export_format="GLB", use_selection=True,
                              export_skins=True, export_animations=False, export_yup=True)


exportar("base_humano", [ESQ, CUERPO])
exportar("esqueleto_humanoide", [ESQ])

# lista de huesos con su padre (para consultarla sin abrir Blender)
with open(os.path.join(BASE, "huesos.txt"), "w", encoding="utf-8") as f:
    f.write("Esqueleto humanoide (%d huesos). Pose en T, 1,70 m, mira hacia -Y en Blender (+Z en Godot).\n" % len(ESQ.data.bones))
    f.write("Nombres del perfil humanoide de Godot; los huesos de giro (Twist) y los dedos de los pies son extra.\n\n")
    for b in ESQ.data.bones:
        f.write("%-24s padre: %-20s deforma: %s\n" % (b.name, b.parent.name if b.parent else "-", "sí" if b.use_deform else "no"))
for s in bpy.context.selected_objects:
    s.select_set(False)
print("BASE GUARDADA en", BASE)
