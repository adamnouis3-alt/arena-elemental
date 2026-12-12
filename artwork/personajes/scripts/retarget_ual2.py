# Pasa animaciones de Quaternius «Universal Animation Library 2» (CC0) al esqueleto del héroe.
# Los dos esqueletos están en pose T y miran a −Y, así que se copia el giro de cada hueso en el mundo:
# D = giro animado · giro en reposo⁻¹ (fuente) y, en el héroe, base = r⁻¹ · (Dpadre⁻¹ · D) · r.
# La cadera se mueve lo mismo que la pelvis de la fuente, escalado por el largo de las piernas.
# La catana va en la mano derecha con el agarre ajustado (dedos y pulgar de reposo_con).
# Uso: blender -b --factory-startup --python retarget_ual2.py -- <heroe_catana.blend> <UAL2_Standard.glb> <salida.blend> [capturas]
import bpy, math, os, sys
import numpy as np
from mathutils import Matrix, Vector, Quaternion

A = sys.argv[sys.argv.index("--") + 1:]
PJ, GLB, OUT = A[0], A[1], A[2]
CAPS = A[3] if len(A) > 3 else None
SOLO = os.environ.get("SOLO")

bpy.ops.wm.open_mainfile(filepath=PJ)
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.name == "Esqueleto")
B, P = arm.data.bones, arm.pose.bones
for t in (arm.animation_data.nla_tracks if arm.animation_data else []): t.mute = True

# agarre de la mano derecha ya ajustado (de reposo_con)
arm.animation_data.action = bpy.data.actions["reposo_con"]; sc.frame_set(0)
PUNO_D = {pb.name: pb.rotation_quaternion.copy() for pb in P
          if pb.name.startswith("Right") and any(d in pb.name for d in ("Thumb", "Index", "Middle", "Ring", "Little"))}

antes = set(bpy.data.objects); acc_antes = set(bpy.data.actions)
bpy.ops.import_scene.gltf(filepath=GLB)
nuevos = [o for o in bpy.data.objects if o not in antes]
src = next(o for o in nuevos if o.type == "ARMATURE")
for o in nuevos:
    if o.type == "MESH": o.hide_render = True; o.hide_viewport = True
FUENTE = [a for a in bpy.data.actions if a not in acc_antes]

MAPA = {"pelvis": "Hips", "spine_01": "Spine", "spine_02": "Chest", "spine_03": "UpperChest", "neck_01": "Neck", "Head": "Head"}
for s, l in (("l", "Left"), ("r", "Right")):
    MAPA.update({f"clavicle_{s}": l + "Shoulder", f"upperarm_{s}": l + "UpperArm", f"lowerarm_{s}": l + "LowerArm",
                 f"hand_{s}": l + "Hand", f"thigh_{s}": l + "UpperLeg", f"calf_{s}": l + "LowerLeg",
                 f"foot_{s}": l + "Foot", f"ball_{s}": l + "Toes"})
    for a, b in (("thumb", "Thumb"), ("index", "Index"), ("middle", "Middle"), ("ring", "Ring"), ("pinky", "Little")):
        for i, f in enumerate(("Metacarpal", "Proximal", "Distal") if a == "thumb" else ("Proximal", "Intermediate", "Distal")):
            MAPA[f"{a}_0{i + 1}_{s}"] = l + b + f
SP = src.pose.bones
PADRE = {}   # padre de cada hueso del héroe que también esté en el mapa
INV = {v: k for k, v in MAPA.items()}
for t in MAPA.values():
    p = B[t].parent
    while p and p.name not in INV: p = p.parent
    PADRE[t] = p.name if p else None

Ws = src.matrix_world.to_quaternion()
RS0 = {s: Ws @ src.data.bones[s].matrix_local.to_quaternion() for s in MAPA}   # reposo de la fuente en el mundo
QR = {t: B[t].matrix_local.to_quaternion() for t in MAPA.values()}
pel0 = src.matrix_world @ src.data.bones["pelvis"].head_local
pie = lambda arma, n: (arma.matrix_world @ arma.data.bones[n].head_local).z
ESC = (B["LeftUpperLeg"].head_local.z - B["LeftFoot"].head_local.z) / (pie(src, "thigh_l") - pie(src, "foot_l"))
RROOT = B["Root"].matrix_local.to_3x3().inverted()
print("ESCALA piernas %.3f" % ESC)

ELEGIDAS = [("Sword_Block", "ual_bloqueo"), ("Sword_Regular_A", "ual_tajo_a"), ("Sword_Regular_A_Rec", "ual_tajo_a_vuelta"),
            ("Sword_Regular_B", "ual_tajo_b"), ("Sword_Regular_B_Rec", "ual_tajo_b_vuelta"), ("Sword_Regular_C", "ual_tajo_c"),
            ("Sword_Regular_Combo", "ual_combo"), ("Sword_Dash_RM", "ual_embestida"),
            ("NinjaJump_Start", "ual_salto_inicio"), ("NinjaJump_Idle_Loop", "ual_salto_aire"), ("NinjaJump_Land", "ual_salto_caida"),
            ("Slide_Start", "ual_deslizar_inicio"), ("Slide_Loop", "ual_deslizar"), ("Slide_Exit", "ual_deslizar_fin"),
            ("Hit_Knockback", "ual_golpe_recibido")]
CATANA = lambda nombre: nombre.startswith(("ual_bloqueo", "ual_tajo", "ual_combo", "ual_embestida"))

def limpiar():
    for pb in P:
        pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)

# ------------------------------------------------------------------ vaina que se aparta de la pierna y del suelo
# Al subir el muslo o tirarse al suelo, la vaina (colgada del obi) gira sobre su boca lo mínimo para no meterse
# en el cuerpo ni en el suelo, con continuidad entre fotogramas.
from mathutils.bvhtree import BVHTree
CUERPO = bpy.data.objects["Body"]
VG = {g.index: g.name for g in CUERPO.vertex_groups}
MANO = ("Hand", "Thumb", "Index", "Middle", "Ring", "Little")
def dentro(bvh, inv, p):
    q = inv @ p; loc, nor, i, d = bvh.find_nearest(q, 0.25)
    if loc is None or (q - loc).dot(nor) >= -0.004: return False
    v = CUERPO.data.vertices[CUERPO.data.polygons[i].vertices[0]]
    g = max(v.groups, key=lambda g: g.weight) if v.groups else None
    return not (g and any(m in VG[g.group] for m in MANO))
QV = B["Vaina"].matrix_local.to_quaternion()
HV = B["Hips"].matrix_local.inverted() @ B["Vaina"].matrix_local
CAND = sorted(((y, p) for y in range(-90, 91, 6) for p in range(-96, 97, 6)), key=lambda c: abs(c[0]) + abs(c[1]))
def base_vaina(y, p):   # giro en ejes del cuerpo (guiñada y cabeceo) alrededor de la boca
    Q = Quaternion((0, 0, 1), math.radians(y)) @ Quaternion((1, 0, 0), math.radians(p))
    return QV.inverted() @ Q @ QV
def girar_vaina(act, fin, en_mano):
    prev = (0, 0); malos = 0
    for f in range(0, fin + 1):
        sc.frame_set(f)
        dg = bpy.context.evaluated_depsgraph_get()
        bvh = BVHTree.FromObject(CUERPO.evaluated_get(dg), dg); inv = CUERPO.matrix_world.inverted()
        Mh = arm.matrix_world @ P["Hips"].matrix @ HV
        zs = [0.06 + i * 0.07 for i in range(10)] + ([] if en_mano else [-0.03 - i * 0.05 for i in range(5)])
        def libre(y, p):
            M = Mh @ base_vaina(y, p).to_matrix().to_4x4()
            pts = [M @ Vector((0, z, 0)) for z in zs]
            return all(q.z > 0.02 for q in pts) and not any(dentro(bvh, inv, q) for q in pts)
        mejor = None
        for y, p in sorted(CAND, key=lambda c: abs(c[0]) + abs(c[1]) + 0.7 * (abs(c[0] - prev[0]) + abs(c[1] - prev[1]))):
            if libre(y, p): mejor = (y, p); break
        if mejor is None: mejor = prev; malos += 1
        prev = mejor
        P["Vaina"].rotation_quaternion = base_vaina(*mejor)
        P["Vaina"].keyframe_insert("rotation_quaternion", frame=f)
    if malos: print("VAINA sin hueco en %d fotogramas de %s" % (malos, act.name))

HECHAS = []
for fuente, nombre in ELEGIDAS:
    if SOLO and nombre not in SOLO.split(","): continue
    a = bpy.data.actions.get(fuente)
    if not a: print("FALTA", fuente); continue
    src.animation_data.action = a
    f0, f1 = (int(round(v)) for v in a.frame_range)
    if nombre in bpy.data.actions: bpy.data.actions.remove(bpy.data.actions[nombre])
    act = bpy.data.actions.new(nombre); act.use_fake_user = True
    arm.animation_data.action = act
    con = CATANA(nombre)
    QPREV = {}
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        D = {}
        for s, t in MAPA.items():
            D[t] = Ws @ SP[s].matrix.to_quaternion() @ RS0[s].inverted()
        limpiar()
        for t in MAPA.values():
            if con and t in PUNO_D: continue
            p = PADRE[t]
            Q = (D[p].inverted() @ D[t]) if p else D[t]
            r = QR[t]; P[t].rotation_quaternion = r.inverted() @ Q @ r
        if con:
            for nm, q in PUNO_D.items(): P[nm].rotation_quaternion = q
        pel = src.matrix_world @ SP["pelvis"].head
        P["Root"].location = RROOT @ ((pel - pel0) * ESC)
        P["Catana"].constraints["En mano"].influence = 1.0 if con else 0.0
        for pb in P:
            if pb.name.startswith("J_"): continue
            q = pb.rotation_quaternion.copy(); q0 = QPREV.get(pb.name)
            if q0 is not None and q0.dot(q) < 0: pb.rotation_quaternion = -q
            QPREV[pb.name] = pb.rotation_quaternion.copy()
            pb.keyframe_insert("rotation_quaternion", frame=f - f0)
        P["Root"].keyframe_insert("location", frame=f - f0)
        P["Catana"].constraints["En mano"].keyframe_insert("influence", frame=f - f0)
    girar_vaina(act, f1 - f0, con)
    HECHAS.append((nombre, f1 - f0, fuente))
    print("HECHA", nombre, f1 - f0)

# ------------------------------------------------------------------ tiras para revisar a ojo (el maniquí original al lado)
def capturas():
    for t in arm.animation_data.nla_tracks: t.mute = True
    carteles = {}   # su visibilidad está animada en la demo: se quita la acción mientras se capturan
    for o in bpy.data.objects:
        if o.type == "FONT" or o.name.startswith("Cartel"):
            if o.animation_data: carteles[o] = o.animation_data.action; o.animation_data.action = None
            o.hide_render = True
    for o in nuevos:
        if o.name == "Mannequin": o.hide_render = False
    src.location += Vector((1.1, 0.9, 0))   # maniquí de Quaternius al lado del héroe (se ve en las dos vistas)
    os.makedirs(CAPS, exist_ok=True)
    sc.render.engine = "BLENDER_EEVEE"
    mundo0 = sc.world; w = bpy.data.worlds.new("Fondo"); sc.world = w
    w.color = (0.5, 0.53, 0.6)
    sun = bpy.data.objects.new("Sol", bpy.data.lights.new("Sol", "SUN")); sc.collection.objects.link(sun)
    sun.data.energy = 3; sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.lens = 34
    sc.render.resolution_x, sc.render.resolution_y = 480, 480
    VISTAS = {"tres_cuartos": ((3.4, -3.9, 1.4), (0.55, 0.45, 1.0)), "lado": ((5.2, 0.45, 1.2), (0.55, 0.45, 1.0)),
              "frente": ((0.55, -4.8, 1.3), (0.55, 0.45, 1.0))}
    def tira(nombre, fin, fuente, vistas, n=7):
        arm.animation_data.action = bpy.data.actions[nombre]; src.animation_data.action = bpy.data.actions[fuente]
        f0 = int(round(bpy.data.actions[fuente].frame_range[0]))
        filas = []
        for v in vistas:
            pos, mira = VISTAS[v]
            fila = []
            for i in range(n):
                f = round(i * fin / (n - 1)); sc.frame_set(f + f0)
                h = arm.matrix_world @ P["Hips"].head   # la cámara sigue al personaje si se desplaza
                cam.location = Vector(pos) + Vector((h.x, h.y, 0))
                cam.rotation_euler = (Vector(mira) + Vector((h.x, h.y, 0)) - cam.location).to_track_quat("-Z", "Y").to_euler()
                ruta = os.path.join(CAPS, "_tmp.png"); sc.render.filepath = ruta; bpy.ops.render.render(write_still=True)
                im = bpy.data.images.load(ruta); px = np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4)
                bpy.data.images.remove(im); fila.append(px)
            filas.append(np.concatenate(fila, axis=1))
        hoja = np.concatenate(filas[::-1], axis=0)
        out = bpy.data.images.new(nombre, hoja.shape[1], hoja.shape[0], alpha=True); out.pixels.foreach_set(hoja.ravel())
        out.filepath_raw = os.path.join(CAPS, nombre + ".png"); out.file_format = "PNG"; out.save()
        print("TIRA", nombre)
    for nombre, fin, fuente in HECHAS:
        # la fuente empieza en f0 y el héroe en 0: la acción del héroe se desplaza para compararlas en el mismo fotograma
        tira(nombre, fin, fuente, ["tres_cuartos", "frente"] if CATANA(nombre) else ["tres_cuartos", "lado"])
    os.remove(os.path.join(CAPS, "_tmp.png"))
    bpy.data.objects.remove(sun, do_unlink=True); bpy.data.objects.remove(cam, do_unlink=True); sc.world = mundo0; bpy.data.worlds.remove(w)
    src.location -= Vector((1.1, 0.9, 0))
    for o, a_ in carteles.items(): o.animation_data.action = a_
    print("CAPTURAS_OK")
if CAPS: capturas()

# ------------------------------------------------------------------ fuera lo importado y guardar
for o in nuevos: bpy.data.objects.remove(o, do_unlink=True)
for a_ in FUENTE: bpy.data.actions.remove(a_)
for t in arm.animation_data.nla_tracks: t.mute = False
arm.animation_data.action = bpy.data.actions[HECHAS[0][0]]
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("GUARDADO", OUT)

