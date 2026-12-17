# GUARDAR: texturas dentro del .blend y capturas de frente, espalda y lado (fondo violeta oscuro).
import bpy, math, sys
sys.path.insert(0, bpy.path.abspath("//heroe_oscuro_scripts")) # junto al .blend
import util

win, area, reg = util.view3d()
sp = area.spaces.active
sp.overlay.show_overlays = False # sin rejilla ni ejes en las capturas
sp.shading.background_type = "VIEWPORT"
sp.shading.background_color = (0.045, 0.035, 0.07)
for nombre, eje in (("frente", "FRONT"), ("espalda", "BACK"), ("lado", "LEFT")):
    util.view(eje, center=(0, 0, 0.9), dist=2.3)
    util.shot("final_" + nombre)
util.view("FRONT", center=(0, 0, 0.9), dist=2.3)
sp.overlay.show_overlays = True
bpy.ops.file.pack_all()
bpy.ops.wm.save_mainfile() # guarda encima del .blend abierto
print("GUARDADO")
