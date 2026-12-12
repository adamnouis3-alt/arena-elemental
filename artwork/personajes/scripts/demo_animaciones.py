# Pone todas las animaciones del personaje seguidas en una pista NLA («Demostración») con un cartel 3D que dice
# cuál se está viendo, y una cámara de tres cuartos. Al darle a reproducir se ven todas de corrido.
# Uso: blender -b <heroe_catana.blend> --python demo_animaciones.py
import bpy, math
from mathutils import Vector

sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
ORDEN = [("reposo_sin", "Reposo sin catana", 1), ("caminar_sin", "Caminar sin catana", 3), ("correr_sin", "Correr sin catana", 4),
         ("saltar_sin", "Saltar sin catana", 1), ("agacharse_sin", "Agacharse sin catana", 1), ("cubrirse_sin", "Cubrirse sin catana", 1),
         ("desenvainar", "Desenvainar", 1), ("reposo_con", "Reposo con catana", 1), ("caminar_con", "Caminar con catana", 3),
         ("correr_con", "Correr con catana", 4), ("saltar_con", "Saltar con catana", 1), ("agacharse_con", "Agacharse con catana", 1),
         ("cubrirse_con", "Cubrirse con catana", 1), ("envainar", "Envainar", 1)]
# animaciones de Quaternius UAL 2 pasadas con retarget_ual2.py (si están en el archivo)
UAL_SIN = [("ual_salto_inicio", "UAL2 · Salto ninja", 1), ("ual_salto_aire", "UAL2 · Salto ninja (aire)", 1),
           ("ual_salto_caida", "UAL2 · Salto ninja (caída)", 1), ("ual_deslizar_inicio", "UAL2 · Deslizarse", 1),
           ("ual_deslizar", "UAL2 · Deslizarse", 1), ("ual_deslizar_fin", "UAL2 · Deslizarse (fin)", 1),
           ("ual_golpe_recibido", "UAL2 · Recibir golpe", 1)]
UAL_CON = [("ual_bloqueo", "UAL2 · Bloqueo", 1), ("ual_tajo_a", "UAL2 · Tajo A", 1), ("ual_tajo_a_vuelta", "UAL2 · Tajo A (vuelta)", 1),
           ("ual_tajo_b", "UAL2 · Tajo B", 1), ("ual_tajo_b_vuelta", "UAL2 · Tajo B (vuelta)", 1), ("ual_tajo_c", "UAL2 · Tajo C", 1),
           ("ual_combo", "UAL2 · Combo", 1), ("ual_embestida", "UAL2 · Embestida", 1)]
def meter(despues, extra):
    i = [n for n, _, _ in ORDEN].index(despues) + 1
    ORDEN[i:i] = [e for e in extra if e[0] in bpy.data.actions]
meter("cubrirse_sin", UAL_SIN); meter("cubrirse_con", UAL_CON)

# limpia una demostración anterior
ad = arm.animation_data
for t in list(ad.nla_tracks):
    if t.name == "Demostración": ad.nla_tracks.remove(t)
for o in list(bpy.data.objects):
    if o.name.startswith("Cartel_"): bpy.data.objects.remove(o)
col = bpy.data.collections.get("Demostración") or bpy.data.collections.new("Demostración")
if col.name not in sc.collection.children: sc.collection.children.link(col)

ad.action = None
pista = ad.nla_tracks.new(); pista.name = "Demostración"
# avance al andar y correr (los ciclos son en el sitio): a la velocidad del pie apoyado, para que no patine.
# metros por fotograma = 2 · zancada / fotogramas de apoyo (mismos valores que ciclo_paso en animar_catana.py)
AVANCE = {"caminar_sin": 2 * 0.24 / (0.6 * 32), "caminar_con": 2 * 0.24 / (0.6 * 32),
          "correr_sin": 2 * 0.36 / (0.38 * 20), "correr_con": 2 * 0.36 / (0.38 * 20)}
arm.location = (0, 0, 0); y = 0.0; marcas = [(0, 0.0)]
mat = bpy.data.materials.get("Cartel") or bpy.data.materials.new("Cartel")
mat.diffuse_color = (1.0, 0.85, 0.3, 1)
f = 1; PAUSA = 8
def curvas(act):   # Blender 5 guarda las curvas por capas y ranuras
    if hasattr(act, "layers") and act.layers:
        for ly in act.layers:
            for st in ly.strips:
                for cb in st.channelbags: yield from cb.fcurves
    elif hasattr(act, "fcurves"): yield from act.fcurves
RROOT = arm.data.bones["Root"].matrix_local.to_3x3()
def desplazamiento(act):   # avance en Y del mundo que lleva el Root al final de la acción
    b = act.frame_range[1]; v = Vector()
    for fc in curvas(act):
        if fc.data_path == 'pose.bones["Root"].location': v[fc.array_index] = fc.evaluate(b)
    return (RROOT @ v).y
for nombre, texto, rep in ORDEN:
    act = bpy.data.actions[nombre]
    a, b = act.frame_range
    largo = (b - a) * rep
    s = pista.strips.new(nombre, int(f), act)
    s.repeat = rep; s.blend_type = "REPLACE"; s.extrapolation = "HOLD_FORWARD"
    # cartel encima del personaje, mirando a la cámara
    cu = bpy.data.curves.new("Cartel_" + nombre, "FONT"); cu.body = texto; cu.size = 0.16; cu.align_x = "CENTER"
    o = bpy.data.objects.new("Cartel_" + nombre, cu); col.objects.link(o); o.data.materials.append(mat)
    o.location = (0, 0.3, 2.25); o.rotation_euler = (math.radians(90), 0, math.radians(37))
    o.parent = arm   # el cartel acompaña al personaje
    fin = f + largo + PAUSA
    for fr, oculto in ((0, True), (f, False), (fin, True)):
        o.hide_viewport = o.hide_render = oculto
        o.keyframe_insert("hide_viewport", frame=fr); o.keyframe_insert("hide_render", frame=fr)
    print("TRAMO", nombre, int(f), int(f + largo))
    if nombre in AVANCE:   # el personaje avanza hacia −Y (hacia donde mira) durante el tramo
        marcas.append((f, y)); y -= AVANCE[nombre] * largo; marcas.append((f + largo, y))
    d = desplazamiento(act)
    if abs(d) > 0.05:   # la animación ya mueve el Root (deslizarse, embestida): el objeto recoge ese avance al acabar
        marcas.append((fin - 1, y)); y += d; marcas.append((fin, y))
    f = fin
sc.frame_start, sc.frame_end = 1, int(f); sc.frame_current = 1
# el avance va en el objeto del esqueleto (fuera de la pista NLA, que solo lleva huesos)
marcas.append((f, y))
bpy.context.preferences.edit.keyframe_new_interpolation_type = "LINEAR"   # avance a velocidad constante
for fr, yy in marcas:
    arm.location = (0, yy, 0); arm.keyframe_insert("location", index=1, frame=fr)
mov = arm.animation_data.action
ad.action = mov   # acción solo con la posición del objeto, sumada a la pista
n = 0
for fc in curvas(mov):
    for k in fc.keyframe_points: k.interpolation = "LINEAR"; n += 1
print("CLAVES_LINEALES", n)
print("AVANCE_TOTAL %.2f m" % -y)
sc.render.fps = 30

# cámara de tres cuartos
cam = bpy.data.objects.get("Cámara demo")
if cam is None:
    cam = bpy.data.objects.new("Cámara demo", bpy.data.cameras.new("Cámara demo")); col.objects.link(cam)
cam.data.lens = 35
cam.parent = arm   # la cámara sigue al personaje
cam.location = (3.2, -4.2, 1.7)
cam.rotation_euler = (Vector((0, 0, 1.15)) - cam.location).to_track_quat("-Z", "Y").to_euler()
sc.camera = cam

# que el visor 3D muestre materiales y mire por la cámara al abrir el archivo
for scr in bpy.data.screens:
    for area in scr.areas:
        if area.type == "VIEW_3D":
            for sp in area.spaces:
                if sp.type == "VIEW_3D":
                    sp.shading.type = "MATERIAL"; sp.overlay.show_bones = False
                    sp.region_3d.view_perspective = "CAMERA"
bpy.ops.wm.save_mainfile()
print("DEMO", sc.frame_end, "fotogramas")
