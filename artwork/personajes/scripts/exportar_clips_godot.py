# Exporta animaciones del héroe de Blender para Godot (godot/scripts/game/hero_clips.gd). Por cada fotograma y hueso
# humanoide guarda su giro global respecto al reposo (D = giro animado · giro de reposo⁻¹, en ejes de Godot), lo que
# sube o baja la cadera, la catana respecto a la mano derecha y la vaina respecto a la cadera.
# Ejes: Blender (x, y, z) → Godot (x, z, −y); el héroe mira a −Y en Blender y a +Z en Godot.
# Uso: blender -b heroe_catana_ual2.blend --python exportar_clips_godot.py -- <salida.json> [catana]
#   sin «catana»: solo los clips de Quaternius UAL 2 (como antes)
#   con «catana»: el héroe de la catana (heroe_nuevo_v2): sus animaciones propias + UAL 2, la vaina y el avance de
#   los ciclos de andar y correr (metros por fotograma, para que los pies no patinen)
import bpy, json, sys
from mathutils import Matrix, Vector, Quaternion

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
CATANA = "catana" in ARGS[1:]
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.name == "Esqueleto")
B, P = arm.data.bones, arm.pose.bones
ad = arm.animation_data
for t in ad.nla_tracks: t.mute = True

UAL = ["ual_bloqueo", "ual_tajo_a", "ual_tajo_a_vuelta", "ual_tajo_b", "ual_tajo_b_vuelta", "ual_tajo_c",
       "ual_embestida", "ual_salto_inicio", "ual_salto_aire", "ual_salto_caida", "ual_deslizar_inicio",
       "ual_deslizar", "ual_deslizar_fin"]   # ual_golpe_recibido no: tumba al personaje y el juego solo encoge
PROPIAS = ["reposo_sin", "reposo_con", "caminar_sin", "caminar_con", "correr_sin", "correr_con",
           "agacharse_sin", "agacharse_con", "cubrirse_sin", "cubrirse_con", "desenvainar", "envainar"]
CLIPS = (PROPIAS + UAL) if CATANA else UAL
# avance de los ciclos en el sitio (demo_animaciones.py AVANCE): metros por fotograma
AVANCE = {"caminar_sin": 2 * 0.24 / (0.6 * 32), "caminar_con": 2 * 0.24 / (0.6 * 32),
          "correr_sin": 2 * 0.36 / (0.38 * 20), "correr_con": 2 * 0.36 / (0.38 * 20)}
CONTROLES = {"Root", "Vaina", "Catana_vaina", "Catana", "Catana_mano", "Agarre_I", "IK_D", "IK_I"}
HUESOS = [b.name for b in B if not b.name.startswith("J_") and b.name not in CONTROLES]
R0 = {n: B[n].matrix_local.to_quaternion() for n in HUESOS}
HIP0 = B["Hips"].head_local.copy()
R4 = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))   # ejes de catana → ejes de hueso
R4i = R4.inverted()

def qg(q):   # cuaternión de Blender a Godot (mismo giro en los ejes cambiados)
    return [round(q.x, 4), round(q.z, 4), round(-q.y, 4), round(q.w, 4)]   # orden de Godot: x, y, z, w
def vg(v):
    return [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]

datos = {"fps": 30, "hip_h": round(HIP0.z, 4), "bones": HUESOS, "clips": {}, "avance": {}}
if CATANA:
    # catana envainada respecto a la vaina (fija: Catana_vaina es hija de Vaina)
    sc.frame_set(0)
    ad.action = bpy.data.actions["reposo_sin"]; sc.frame_set(0)
    rel = P["Vaina"].matrix.inverted() @ (P["Catana_vaina"].matrix @ R4i)
    datos["catana_en_vaina"] = {"q": qg(rel.to_quaternion()), "o": vg(rel.translation)}
for nombre in CLIPS:
    act = bpy.data.actions[nombre]; ad.action = act
    a, b = (int(round(v)) for v in act.frame_range)
    fr = []; pies = []
    for f in range(a, b + 1):
        sc.frame_set(f)
        q = []
        for n in HUESOS:
            D = P[n].matrix.to_quaternion() @ R0[n].inverted()
            q.append(qg(D))
        hip = P["Hips"].head - HIP0
        K = P["Catana"].matrix @ R4i   # catana: X = filo, Z = hoja, origen en el agarre
        Dm = P["RightHand"].matrix.to_quaternion() @ R0["RightHand"].inverted()
        off = Dm.inverted() @ (K.translation - P["RightHand"].head)
        c = {"q": q, "hip": vg(hip), "wq": qg(K.to_quaternion()), "wo": vg(off)}
        if CATANA:   # vaina: giro absoluto y posición respecto a la cadera (en el marco D de la cadera)
            V = P["Vaina"].matrix
            Dh = P["Hips"].matrix.to_quaternion() @ R0["Hips"].inverted()
            c["vq"] = qg(V.to_quaternion())
            c["vo"] = vg(Dh.inverted() @ (V.translation - P["Hips"].head))
        fr.append(c)
        pies.append(round(min((arm.matrix_world @ P[s + "Toes"].head).z for s in ("Left", "Right")), 2))
    # mismo hemisferio entre fotogramas (la interpolación no da la vuelta larga)
    for i in range(1, len(fr)):
        for j in range(len(HUESOS)):
            p, c = fr[i - 1]["q"][j], fr[i]["q"][j]
            if sum(x * y for x, y in zip(p, c)) < 0: fr[i]["q"][j] = [-x for x in c]
        for k in ("wq", "vq"):
            if k in fr[i]:
                p, c = fr[i - 1][k], fr[i][k]
                if sum(x * y for x, y in zip(p, c)) < 0: fr[i][k] = [-x for x in c]
    clave = nombre[4:] if nombre.startswith("ual_") else nombre
    datos["clips"][clave] = fr
    if nombre in AVANCE: datos["avance"][clave] = round(AVANCE[nombre], 5)
    print("CLIP", clave, len(fr), "cadera_y", [round(x["hip"][1], 2) for x in fr][::4], "pies", pies[::4])
with open(OUT, "w", encoding="utf-8") as fh:
    json.dump(datos, fh, separators=(",", ":"))
print("JSON", OUT)

# la vaina como malla aparte (en el espacio del hueso Vaina en reposo), para colgarla de la cadera en el juego
if CATANA:
    import os
    ad.action = bpy.data.actions["reposo_sin"]; sc.frame_set(0)
    Vw = arm.matrix_world @ P["Vaina"].matrix
    piezas = [o for o in bpy.data.objects if o.type == "MESH" and o.parent == arm and o.parent_bone == "Vaina"]
    copias = []
    for o in piezas:
        m = o.copy(); m.data = o.data.copy()
        sc.collection.objects.link(m)
        mw = o.matrix_world.copy()
        m.parent = None
        m.matrix_world = Vw.inverted() @ mw
        copias.append(m)
    bpy.ops.object.select_all(action="DESELECT")
    for m in copias: m.select_set(True)
    glb = os.path.join(os.path.dirname(OUT), "vaina.glb")
    bpy.ops.export_scene.gltf(filepath=glb, use_selection=True, export_yup=True, export_apply=True,
                              export_animations=False, export_skins=False)
    print("GLB", glb, [o.name for o in piezas])
