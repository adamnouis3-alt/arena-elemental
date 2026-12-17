## Trote «cazador» y carrera «carga» del guerrero elfo (elegidos por el usuario): zancada larga y abierta, torso echado
## hacia delante y la espada con la empuñadura invertida, la hoja atrás. Se calculan al cargar (piernas por IK) y sustituyen a los clips "jog"
## y "run" del GLB, que comparten todos los elfos. La espada queda envainada en el clip: quien la lleve en la mano la
## coloca cada fotograma (elf_rig.gd, elf_skin.gd) sin girar la muñeca, que va recta, y le da la vuelta en el puño
## (elf_stance.gd `flip`).
extends RefCounted

const ST := preload("res://scripts/game/elf_stance.gd")
const JOG := 5.4 # m/s (espacio del modelo) a los que cada clip avanza sin patinar a velocidad 1: los del jugador,
const RUN := 8.0 # para que su zancada no vaya acelerada (andar 5,4 y correr 12,5)
const SPRINT := 12.5
## Cuerpo de captura de movimiento (Universal Animation Library de Quaternius, CC0; tools/bake_elf_gait.gd): cada estilo
## con "mc" toma de ese clip cadera, piernas, cabeza y brazo libre en lugar de la zancada procedural; "mlean" la echa
## hacia delante (°) sin mover la cabeza ni las piernas. Lo demás (brazo de la espada, capa, faldón, vaina) sigue igual.
const MOCAP := "res://assets/anim/elf_gait.res"
static var mocap_on := true # tools/gait_compare.gd lo apaga para hacer los clips de antes
static var _mocap: AnimationLibrary = null
const BLADE := Vector3(-0.32, -0.32, -0.89) # hacia dónde va la hoja invertida: atrás, algo abajo y abierta
const WRIST := 11.0
# cape = [caída arriba°, caída abajo°, onda°] desde la vertical, hacia atrás
# armX = [centro°, amplitud°, codo°, codo extra°, abertura°]. La derecha (espada) va quieta: codo atrás, mano junto a la
# cadera; `outR` gira el antebrazo y WRIST es lo más que dobla la muñeca para dejar la hoja atrás
const STYLE := {
	"jog": {"mc": "mc_jog", "mlean": 5.0, "cape": [17.0, 46.0, 13.0], "speed": JOG, "T": 0.72, "duty": 0.28, "width": 0.13, "kick": 0.34, "passh": 0.22, "reach": 0.12, "crouch": 0.10,
		"bob": 0.036, "lean": 16.0, "twist": 6.0, "roll": 0.5, "hiproll": 2.0, "shift": 0.012, "flex": 1.2, "clav": 6.0,
		"armL": [2.0, 36.0, 68.0, 14.0, 15.0], "armR": [-64.0, 0.0, 101.0, 0.0, 19.0], "outR": -7.0},
	"run": {"mc": "mc_sprint", "mlean": 3.0, "cape": [24.0, 59.0, 16.0], "speed": RUN, "T": 0.60, "duty": 0.21, "width": 0.15, "kick": 0.40, "passh": 0.28, "reach": 0.18, "crouch": 0.13,
		"bob": 0.045, "lean": 23.0, "twist": 6.0, "roll": 0.5, "hiproll": 2.0, "shift": 0.012, "flex": 1.6, "clav": 7.0,
		"armL": [2.0, 46.0, 80.0, 14.0, 18.0], "armR": [-64.0, 0.0, 101.0, 0.0, 19.0], "outR": -7.0},
	# la carrera a tope del jugador: zancada larga y a saltos, cuatro pasos por segundo como un velocista
	"sprint": {"mc": "mc_sprint", "mlean": 2.0, "cape": [28.0, 68.0, 18.0], "speed": SPRINT, "T": 0.50, "duty": 0.15, "width": 0.14, "kick": 0.52, "passh": 0.32, "reach": 0.24, "crouch": 0.14,
		"bob": 0.05, "lean": 26.0, "twist": 6.0, "roll": 0.5, "hiproll": 2.0, "shift": 0.01, "flex": 1.6, "clav": 7.0,
		"armL": [2.0, 52.0, 86.0, 14.0, 18.0], "armR": [-64.0, 0.0, 101.0, 0.0, 19.0], "outR": -7.0},
}


## La carrera a tope del jugador, elegida por él: la zurda sube menos. Con la espada, la derecha quieta y más atrás
## junto a la cintura; sin ella (amplitud > 0) los dos brazos bracean.
const EXTRA := {
	"sprint_armed": {"mc": "mc_sprint", "mlean": 2.0, "cape": [28.0, 68.0, 18.0], "speed": SPRINT, "T": 0.50, "duty": 0.15, "width": 0.14, "kick": 0.52, "passh": 0.32, "reach": 0.24, "crouch": 0.14,
		"bob": 0.05, "lean": 26.0, "twist": 6.0, "roll": 0.5, "hiproll": 2.0, "shift": 0.01, "flex": 1.6, "clav": 7.0,
		"armL": [-6.0, 42.0, 72.0, 12.0, 18.0], "armR": [-76.0, 0.0, 94.0, 0.0, 19.0], "outR": -7.0},
	"sprint_free": {"mc": "mc_sprint", "mlean": 2.0, "cape": [28.0, 68.0, 18.0], "speed": SPRINT, "T": 0.50, "duty": 0.15, "width": 0.14, "kick": 0.52, "passh": 0.32, "reach": 0.24, "crouch": 0.14,
		"bob": 0.05, "lean": 26.0, "twist": 6.0, "roll": 0.5, "hiproll": 2.0, "shift": 0.01, "flex": 1.6, "clav": 7.0,
		"armL": [-6.0, 44.0, 76.0, 12.0, 18.0], "armR": [-6.0, 44.0, 76.0, 12.0, 18.0], "outR": 0.0},
}


## Inclinación del cuerpo entero (x = cabeceo, y = alabeo, radianes) según el giro y el cambio de velocidad: se
## ladea hacia dentro en las curvas, se echa adelante al arrancar y atrás al frenar. `st` guarda el suavizado.
static func lean(st: Dictionary, speed: float, turn: float, dt: float, on: bool) -> Vector2:
	var prev: float = st.get("lsp", speed)
	st.lsp = speed
	var cur: Vector2 = st.get("lean", Vector2.ZERO)
	var acc: float = st.get("lacc", 0.0)
	if dt > 0.0:
		acc = lerpf(acc, clampf((speed - prev) / dt, -25.0, 25.0), minf(1.0, dt * 6.0))
	st.lacc = acc
	var want := Vector2.ZERO
	if on and speed > 1.5: # parado o andando no se ladea
		want.x = clampf(acc * 0.011, -0.14, 0.17)
		want.y = clampf(-atan(speed * clampf(turn, -4.0, 4.0) / 9.8) * 0.6, -0.24, 0.24)
	cur = cur.lerp(want, minf(1.0, dt * 7.0))
	st.lean = cur
	return cur


## Sustituye "jog" y "run" y añade "sprint", una sola vez. No hace falta que el modelo esté en el árbol.
static func apply(ap: AnimationPlayer, skel: Skeleton3D) -> void:
	if ap == null or skel == null or not ap.has_animation("jog") or not ap.has_animation("run") or not ap.has_animation("guard"):
		return
	if ap.get_animation("run").has_meta("elf_run"):
		return
	for n in ["Hips", "Sword", "Hand.R", "Foot.L", "Foot.R", "Toes.L", "Toes.R", "Tab1"]:
		if ST._b(skel, n) < 0:
			return
	var made := {}
	var all := STYLE.merged(EXTRA)
	for clip in all: # todos se calculan antes de pisar la carrera original, de donde salen capa y vaina
		made[clip] = build(skel, ap, all[clip])
	for clip in all:
		if not ap.has_animation(clip):
			ap.get_animation_library(ap.get_animation_library_list()[0]).add_animation(clip, Animation.new())
		var dst := ap.get_animation(clip)
		var src: Animation = made[clip]
		dst.clear()
		for i in src.get_track_count():
			src.copy_track(i, dst)
		dst.length = src.length
		dst.loop_mode = Animation.LOOP_LINEAR
		dst.set_meta("elf_run", true)
	for clip in ["walk", "turn_l", "turn_r", "attack", "attack2", "attack3", "block", "hit", "guard", "draw"]:
		drape(ap, skel, clip)
	for clip in ["walk", "turn_l", "turn_r"]:
		if ap.has_animation(clip):
			_fix_faulds(skel, ap.get_animation(clip))

static func _catmull(pts: Array, s: float) -> Vector3:
	# pts: [[s, Vector3]] ; interpola suave entre claves
	var n := pts.size()
	var i := 0
	while i < n - 2 and s > float(pts[i + 1][0]): i += 1
	var p1: Vector3 = pts[i][1]; var p2: Vector3 = pts[i + 1][1]
	var p0: Vector3 = pts[maxi(0, i - 1)][1]; var p3: Vector3 = pts[mini(n - 1, i + 2)][1]
	var u := clampf((s - float(pts[i][0])) / (float(pts[i + 1][0]) - float(pts[i][0])), 0.0, 1.0)
	return p1.cubic_interpolate(p2, p0, p3, u)

static func _leg(sk: Skeleton3D, side: String, ph: float, v: Dictionary, ankle: float, hz: float):
	var sg := 1.0 if side == "L" else -1.0
	var duty: float = v.duty
	var travel: float = v.speed * v.T * duty
	var front := travel * 0.45
	var back := travel * 0.55
	var z: float; var y: float; var pitch: float # grados: + = talón arriba
	if ph < duty:
		var s := ph / duty
		z = lerpf(front, -back, s)
		var push := clampf((s - 0.45) / 0.55, 0.0, 1.0)
		pitch = 46.0 * push * push - 15.0 * (1.0 - clampf(s / 0.22, 0.0, 1.0))
		y = ankle + 0.13 * sin(deg_to_rad(maxf(0.0, pitch)))
	else:
		var s := (ph - duty) / (1.0 - duty)
		var p := _catmull([[0.0, Vector3(0, ankle + 0.10, -back)], [0.25, Vector3(0, ankle + v.kick, -back * 0.85)],
			[0.55, Vector3(0, ankle + v.passh, -0.02)], [0.80, Vector3(0, ankle + v.reach, front * 1.2)], [1.0, Vector3(0, ankle, front)]], s)
		y = maxf(ankle, p.y); z = p.z
		var q := _catmull([[0.0, Vector3(46, 0, 0)], [0.3, Vector3(38, 0, 0)], [0.65, Vector3(0, 0, 0)], [0.85, Vector3(-18, 0, 0)], [1.0, Vector3(-15, 0, 0)]], s)
		pitch = q.x
	ST._ik(sk, "Thigh." + side, "Shin." + side, "Foot." + side, Vector3(sg * float(v.width), y, hz + z), Vector3(sg * 0.12, 0, 1))
	var foot := ST._rest(sk, "Foot." + side)
	var toe := ST._rest(sk, "Toes." + side).origin - foot.origin
	ST._set_basis(sk, "Foot." + side, Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.UP, sg * 0.1 - atan2(toe.x, toe.z)) * foot.basis)
	var bend := maxf(0.0, pitch) * (0.85 if ph < duty else 0.25) # los dedos se quedan en el suelo al despegar
	if ST._b(sk, "Toes." + side) >= 0:
		_rot(sk, "Toes." + side, Vector3.RIGHT, -bend)

static func _rot(sk: Skeleton3D, n: String, axis: Vector3, deg: float):
	ST._set_basis(sk, n, Basis(axis, deg_to_rad(deg)) * ST._g(sk, n).basis)

## Brazo hacia `u` (hombro-codo) y `f` (codo-mano) con la muñeca recta y la palma hacia el cuerpo: la mano nunca
## gira respecto al antebrazo (una hoja arrastrada atrás con la empuñadura normal pedía media vuelta y se veía retorcida).
## `out` gira un poco el antebrazo (grados, negativo: pulgar hacia dentro) para que la hoja no roce el cuerpo.
static func _arm(sk: Skeleton3D, side: String, u: Vector3, f: Vector3, out := 0.0) -> void:
	var up := "UpperArm." + side; var low := "Forearm." + side; var hand := "Hand." + side
	var sg := 1.0 if side == "L" else -1.0
	ST._aim(sk, up, low, ST._g(sk, up).origin + u) # _aim pide un punto
	ST._aim(sk, low, hand, ST._g(sk, low).origin + f)
	var palm_w := ST._rest(sk, "Hand.R").basis * Vector3.RIGHT # la palma de la derecha es +X de su hueso
	if side == "L":
		palm_w = Vector3(-palm_w.x, palm_w.y, palm_w.z)
	var palm := ST._g(sk, hand).basis * (ST._rest(sk, hand).basis.inverse() * palm_w)
	var turn := _angle(f, palm, Vector3(-sg, 0, 0)) - sg * deg_to_rad(out)
	var F0 := ST._g(sk, low).basis
	_rot(sk, up, u, rad_to_deg(turn) * 0.5)
	ST._set_basis(sk, low, Basis(f, turn) * F0)

## Puño izquierdo: el de la derecha reflejado, algo más cerrado porque no lleva empuñadura dentro.
static func _left_fist(sk: Skeleton3D, fingers: Dictionary) -> void:
	ST._mirror_fingers(sk, fingers)
	var palm := ST._rest(sk, "Hand.R").basis * Vector3.RIGHT
	var hl := ST._g(sk, "Hand.L").basis * ST._rest(sk, "Hand.L").basis.inverse()
	palm = hl * Vector3(-palm.x, palm.y, palm.z)
	for r in fingers:
		var l: int = fingers[r][1]
		if l < 0 or sk.get_bone_name(l).begins_with("Thumb"): continue
		var axis := ST._global(sk, l).basis.y.cross(palm)
		if axis.length() > 0.01:
			_rot(sk, sk.get_bone_name(l), axis.normalized(), 22.0)

## Ángulo con signo alrededor de `axis` que lleva `from` a mirar como `to`.
static func _angle(axis: Vector3, from: Vector3, to: Vector3) -> float:
	var a := from - axis * from.dot(axis)
	var b := to - axis * to.dot(axis)
	return a.signed_angle_to(b, axis) if a.length() > 0.001 and b.length() > 0.001 else 0.0

## Cadera, espalda y cabeza en la fase `ph`. Con `k` 0, sin vaivenes (la postura media). Devuelve la compresión
## de la pisada (+1 justo al cargar el peso).
static func _torso(sk: Skeleton3D, v: Dictionary, ph: float, k: float) -> float:
	var hips := ST._b(sk, "Hips")
	var hr := ST._rest(sk, "Hips").origin
	var s2 := sin(TAU * ph) * k; var c2 := cos(TAU * ph) * k
	var side_w := cos(TAU * (ph - float(v.duty) * 0.5)) * k # +1 en pleno apoyo izquierdo, -1 en el derecho
	var comp := cos(TAU * 2.0 * (ph - float(v.duty) * 0.65)) * k # +1 justo al cargar el peso en cada pisada
	# cadera: dos botes por ciclo, abajo a mitad de apoyo, y un poco hacia el pie que carga
	var hp := Vector3(float(v.shift) * side_w, hr.y - float(v.crouch) - float(v.bob) * comp, hr.z)
	sk.set_bone_pose_position(hips, ST._rest(sk, sk.get_bone_name(sk.get_bone_parent(hips))).affine_inverse() * hp)
	var tw: float = v.twist
	var flex: float = float(v.flex) * comp
	# de la gola a medio muslo es una sola coraza (peto, vientre y faldar): cadera, espalda y pecho van juntos, sin
	# girar ni doblarse uno contra otro
	_rot(sk, "Hips", Vector3.UP, tw * 0.4 * c2)
	_rot(sk, "Hips", Vector3.BACK, float(v.hiproll) * side_w)
	_rot(sk, "Hips", Vector3.RIGHT, float(v.lean) + flex)
	# la cabeza se mantiene mirando al frente y cabecea un poco después que el pecho
	var late := cos(TAU * 2.0 * (ph - float(v.duty) * 0.65 - 0.06)) * k
	_rot(sk, "Neck", Vector3.UP, -tw * 0.2 * c2)
	_rot(sk, "Neck", Vector3.RIGHT, -float(v.lean) * 0.35 - float(v.flex) * late * 0.5)
	_rot(sk, "Head", Vector3.UP, -tw * 0.2 * c2)
	_rot(sk, "Head", Vector3.RIGHT, -float(v.lean) * 0.4 - float(v.flex) * late * 0.25)
	return comp

## Dirección del brazo y del antebrazo: elevación `th` y codo `bend` (radianes) con el brazo abierto `a[4]` grados.
static func _arm_dirs(sg: float, a: Array, th: float, bend: float) -> Array:
	var out_a := deg_to_rad(float(a[4]))
	var u := Vector3(sg * sin(out_a), -cos(out_a) * cos(th), cos(out_a) * sin(th))
	var f := Vector3(sg * (sin(out_a) * 0.4 - 0.08), -cos(th + bend), sin(th + bend))
	return [u.normalized(), f.normalized()]

## El clip de captura de un estilo, o null (sin "mc", mocap_on apagado o sin el recurso).
static func mocap(v: Dictionary) -> Animation:
	if not mocap_on or not v.has("mc"):
		return null
	if _mocap == null and ResourceLoader.exists(MOCAP):
		_mocap = load(MOCAP)
	return _mocap.get_animation(v.mc) if _mocap != null and _mocap.has_animation(v.mc) else null


## Pose de captura en la fase `ph` (0 = el pie izquierdo toca el suelo). La coraza va de una pieza: cadera, espalda y
## pecho giran juntos (la media de cadera y pecho del clip) y cuello, hombros y muslos conservan su giro del clip.
static func _mocap_pose(sk: Skeleton3D, mc: Animation, ph: float, v: Dictionary, reset := true) -> void:
	if reset:
		sk.reset_bone_poses()
	var t := fmod(ph + float(mc.get_meta("touch", 0.0)), 1.0) * mc.length
	for tr in mc.get_track_count():
		var b := sk.find_bone(String(mc.track_get_path(tr).get_subname(0)))
		if b < 0: continue
		if mc.track_get_type(tr) == Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(b, mc.rotation_track_interpolate(tr, t))
		else: sk.set_bone_pose_position(b, mc.position_track_interpolate(tr, t))
	var keep := {}
	for n in ["Neck", "Shoulder.L", "Shoulder.R", "Thigh.L", "Thigh.R"]:
		if ST._b(sk, n) >= 0: keep[n] = ST._g(sk, n).basis
	var dh := ST._g(sk, "Hips").basis * ST._rest(sk, "Hips").basis.inverse()
	var dc := ST._g(sk, "Chest").basis * ST._rest(sk, "Chest").basis.inverse()
	var d := Basis(dh.get_rotation_quaternion().slerp(dc.get_rotation_quaternion(), 0.5))
	ST._set_basis(sk, "Hips", d * ST._rest(sk, "Hips").basis)
	for n in ["Spine", "Chest"]:
		var b := ST._b(sk, n)
		if b >= 0: sk.set_bone_pose_rotation(b, sk.get_bone_rest(b).basis.get_rotation_quaternion())
	_rot(sk, "Hips", Vector3.RIGHT, float(v.get("mlean", 0.0)))
	for n in keep:
		ST._set_basis(sk, n, keep[n])


## Un andar de captura sobre un clip del GLB (`src`, de donde salen capa, vaina y lo que el clip no mueve): el cuerpo
## del clip `mc` con la coraza de una pieza, a `speed` m/s sin patinar. Devuelve null si no hay captura.
static func mocap_walk(sk: Skeleton3D, ap: AnimationPlayer, src: String, v: Dictionary, speed: float) -> Animation:
	var mc := mocap(v)
	if mc == null or not ap.has_animation(src):
		return null
	var a := ap.get_animation(src)
	var out := a.duplicate(true) as Animation
	out.length = mc.length * float(mc.get_meta("speed", speed)) / speed
	out.loop_mode = Animation.LOOP_LINEAR
	var base := String(a.track_get_path(0).get_concatenated_names())
	var hips := ST._b(sk, "Hips")
	var sw := ST._b(sk, "Sword")
	var rot := {}
	var pos := {hips: [], sw: []}
	for b in sk.get_bone_count():
		rot[b] = []
	var N := 40
	for k in N + 1:
		var ph := float(k % N) / N
		sk.reset_bone_poses()
		ST._apply(sk, a, ph * a.length)
		var sheath := ST._g(sk, "Hips").affine_inverse() * ST._g(sk, "Sword")
		_mocap_pose(sk, mc, ph, v, false)
		for side in ["L", "R"]:
			ST._pauldron(sk, side)
		var want := ST._g(sk, "Hips") * sheath
		var sp := sk.get_bone_parent(sw)
		var local := want if sp < 0 else ST._global(sk, sp).affine_inverse() * want
		sk.set_bone_pose_position(sw, local.origin)
		sk.set_bone_pose_rotation(sw, local.basis.get_rotation_quaternion())
		for b in rot:
			rot[b].append(sk.get_bone_pose_rotation(b))
		for b in pos:
			pos[b].append(sk.get_bone_pose_position(b))
	for b in rot:
		_keys(out, NodePath(base + ":" + sk.get_bone_name(b)), Animation.TYPE_ROTATION_3D, rot[b], out.length)
	for b in pos:
		_keys(out, NodePath(base + ":" + sk.get_bone_name(b)), Animation.TYPE_POSITION_3D, pos[b], out.length)
	sk.reset_bone_poses()
	return out


static func _keys(anim: Animation, path: NodePath, type: int, vals: Array, length: float) -> void:
	var tr := anim.find_track(path, type)
	if tr < 0:
		tr = anim.add_track(type)
		anim.track_set_path(tr, path)
	while anim.track_get_key_count(tr) > 0:
		anim.track_remove_key(tr, 0)
	var n := vals.size() - 1
	for k in vals.size():
		if type == Animation.TYPE_ROTATION_3D:
			anim.rotation_track_insert_key(tr, length * k / n, vals[k])
		else:
			anim.position_track_insert_key(tr, length * k / n, vals[k])


static func build(sk: Skeleton3D, ap: AnimationPlayer, v: Dictionary) -> Animation:
	var mc := mocap(v)
	if mc != null: # el periodo que deja avanzar al clip a v.speed sin patinar, con su zancada
		v = v.duplicate()
		v.T = mc.length * float(mc.get_meta("speed", v.speed)) / float(v.speed)
	var run := ap.get_animation("run")
	var base_path := String(run.track_get_path(0).get_concatenated_names())
	# empuñadura y dedos de la guardia
	sk.reset_bone_poses()
	ST._apply(sk, ap.get_animation("guard"))
	var fingers := {}
	for f in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
		for i in [1, 2, 3]:
			var r := ST._b(sk, "%s%d.R" % [f, i])
			if r >= 0: fingers[r] = [sk.get_bone_pose_rotation(r), ST._b(sk, "%s%d.L" % [f, i])]
	# fase de la carrera del GLB (pie izquierdo más adelantado) para la capa y las telas
	var best := -1e9; var off := 0.0
	for i in 30:
		sk.reset_bone_poses()
		var tt := run.length * i / 30.0
		for t in run.get_track_count():
			var b := sk.find_bone(String(run.track_get_path(t).get_subname(0)))
			if b < 0: continue
			if run.track_get_type(t) == Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(b, run.rotation_track_interpolate(t, tt))
			elif run.track_get_type(t) == Animation.TYPE_POSITION_3D: sk.set_bone_pose_position(b, run.position_track_interpolate(t, tt))
		var z := ST._g(sk, "Foot.L").origin.z - ST._g(sk, "Hips").origin.z
		if z > best: best = z; off = i / 30.0
	var cloth := {} # la capa va aparte (_cape): la de la carrera original colgaba recta y las piernas la atravesaban
	for t in run.get_track_count():
		var nm := String(run.track_get_path(t).get_subname(0))
		if nm.begins_with("Back") and run.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			cloth[sk.find_bone(nm)] = t
	# la espada, envainada respecto a la cadera como en la carrera original
	sk.reset_bone_poses()
	ST._apply(sk, run)
	var sheath := ST._g(sk, "Hips").affine_inverse() * ST._g(sk, "Sword")
	var hips := ST._b(sk, "Hips")
	var anim := Animation.new()
	anim.length = v.T
	anim.loop_mode = Animation.LOOP_LINEAR
	var tracks := []
	for b in sk.get_bone_count():
		var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tr, NodePath(base_path + ":" + sk.get_bone_name(b)))
		tracks.append([tr, b])
	var th := anim.add_track(Animation.TYPE_POSITION_3D); anim.track_set_path(th, NodePath(base_path + ":" + sk.get_bone_name(hips)))
	var sw := ST._b(sk, "Sword")
	var ts := anim.add_track(Animation.TYPE_POSITION_3D); anim.track_set_path(ts, NodePath(base_path + ":" + sk.get_bone_name(sw)))
	var plates := {} # las hombreras se mueven con el brazo: pista de posición propia
	for side in ["L", "R"]:
		var p := ST._b(sk, "Pauldron." + side)
		if p >= 0:
			var tr := anim.add_track(Animation.TYPE_POSITION_3D); anim.track_set_path(tr, NodePath(base_path + ":" + sk.get_bone_name(p)))
			plates[p] = tr
	for t in run.get_track_count(): # los demás huesos que la carrera original desplazaba, quietos en su sitio
		if run.track_get_type(t) != Animation.TYPE_POSITION_3D: continue
		var b := sk.find_bone(String(run.track_get_path(t).get_subname(0)))
		if b >= 0 and b != hips and b != sw and not plates.has(b):
			var tr := anim.add_track(Animation.TYPE_POSITION_3D); anim.track_set_path(tr, run.track_get_path(t))
			anim.position_track_insert_key(tr, 0.0, sk.get_bone_rest(b).origin)
	# el brazo de la espada va quieto: la mano guarda su sitio junto a la cadera mientras el resto se mueve
	sk.reset_bone_poses()
	_torso(sk, v, 0.0, 0.0)
	var ar: Array = v.armR
	var d := _arm_dirs(-1.0, ar, deg_to_rad(float(ar[0])), deg_to_rad(float(ar[2])))
	_arm(sk, "R", d[0], d[1], float(v.get("outR", 0.0)))
	var held := ST._g(sk, "Hand.R").basis
	var q := Quaternion((held * -ST.GA).normalized(), (v.get("blade", BLADE) as Vector3).normalized())
	if q.get_angle() > 0.001: # la muñeca dobla un poco (nunca gira) para acabar de echar la hoja atrás
		held = Basis(q.get_axis().normalized(), minf(q.get_angle(), deg_to_rad(float(v.get("wrist", WRIST))))) * held
	var held_at := ST._g(sk, "Hand.R").origin - ST._g(sk, "Hips").origin
	var elbow := ST._g(sk, "Forearm.R").origin - ST._g(sk, "UpperArm.R").origin.lerp(ST._g(sk, "Hand.R").origin, 0.5)
	var N := 36
	var body := [] # por fotograma: lo que la capa tiene que rodear y de dónde cuelga
	for kk in N + 1:
		var ph := fmod(float(kk) / N, 1.0)
		sk.reset_bone_poses()
		var ankle := ST._rest(sk, "Foot.L").origin.y
		var hr := ST._rest(sk, "Hips").origin
		var swing := -cos(TAU * (ph - float(v.duty) * 0.3))
		var drag := -cos(TAU * (ph - float(v.duty) * 0.3 - 0.08))
		if mc != null:
			_mocap_pose(sk, mc, ph, v)
			if float(ar[1]) <= 0.0: # la muñeca de la espada va recta: gira el antebrazo (_turn_arm), no la mano
				var hb := ST._b(sk, "Hand.R")
				sk.set_bone_pose_rotation(hb, sk.get_bone_rest(hb).basis.get_rotation_quaternion())
		else:
			var comp := _torso(sk, v, ph, 1.0)
			_leg(sk, "L", ph, v, ankle, hr.z)
			_leg(sk, "R", fmod(ph + 0.5, 1.0), v, ankle, hr.z)
			# brazo libre (izquierdo), contrario a su pierna: atrás cuando el pie izquierdo está delante
			var al: Array = v.armL # [centro, amplitud, codo, extra_codo, abertura]
			if ST._b(sk, "Shoulder.L") >= 0:
				_rot(sk, "Shoulder.L", Vector3.UP, -float(v.clav) * swing)
				_rot(sk, "Shoulder.L", Vector3.BACK, float(v.clav) * 0.4 * maxf(0.0, -comp))
			var dl := _arm_dirs(1.0, al, deg_to_rad(float(al[0]) + float(al[1]) * swing), deg_to_rad(float(al[2]) + float(al[3]) * drag))
			_arm(sk, "L", dl[0], dl[1])
		if mc != null and float(ar[1]) > 0.0:
			pass # sin espada: los dos brazos del clip
		elif float(ar[1]) > 0.0: # sin espada: la derecha bracea, al revés que la izquierda
			if ST._b(sk, "Shoulder.R") >= 0:
				_rot(sk, "Shoulder.R", Vector3.UP, -float(v.clav) * swing)
			var dr := _arm_dirs(-1.0, ar, deg_to_rad(float(ar[0]) - float(ar[1]) * swing), deg_to_rad(float(ar[2]) - float(ar[3]) * drag))
			_arm(sk, "R", dr[0], dr[1], float(v.get("outR", 0.0)))
		else: # brazo de la espada: la mano, quieta
			ST._ik(sk, "UpperArm.R", "Forearm.R", "Hand.R", ST._g(sk, "Hips").origin + held_at, elbow)
			ST._turn_arm(sk, "R", held)
		for r in fingers:
			sk.set_bone_pose_rotation(r, fingers[r][0])
		_left_fist(sk, fingers)
		for side in ["L", "R"]:
			ST._pauldron(sk, side)
		# codo y rodilla de ayuda: a medio giro
		for pair in [["ElbowHelp", "Forearm"], ["KneeHelp", "Shin"]]:
			for side in ["L", "R"]:
				var h := ST._b(sk, "%s.%s" % [pair[0], side]); var m := ST._b(sk, "%s.%s" % [pair[1], side])
				if h < 0 or m < 0: continue
				var d2 := sk.get_bone_rest(m).basis.get_rotation_quaternion().inverse() * sk.get_bone_pose_rotation(m)
				sk.set_bone_pose_rotation(h, sk.get_bone_rest(h).basis.get_rotation_quaternion() * Quaternion.IDENTITY.slerp(d2, 0.5))
		var rt := fmod(ph + off, 1.0) * run.length
		for b in cloth:
			sk.set_bone_pose_rotation(b, run.rotation_track_interpolate(cloth[b], rt))
		var want := ST._g(sk, "Hips") * sheath
		var sp := sk.get_bone_parent(sw)
		var local := want if sp < 0 else ST._global(sk, sp).affine_inverse() * want
		sk.set_bone_pose_position(sw, local.origin)
		sk.set_bone_pose_rotation(sw, local.basis.get_rotation_quaternion())
		var time: float = float(v.T) * kk / N
		for tr in tracks:
			anim.rotation_track_insert_key(tr[0], time, sk.get_bone_pose_rotation(tr[1]))
		anim.position_track_insert_key(th, time, sk.get_bone_pose_position(hips))
		for p in plates:
			anim.position_track_insert_key(plates[p], time, sk.get_bone_pose_position(p))
		anim.position_track_insert_key(ts, time, local.origin)
		body.append(_hang(sk))
	_cape(sk, anim, tracks, v, body)
	var flap := {}
	for k in TAB_N:
		var b := ST._b(sk, "Tab%d" % (k + 1))
		flap[b] = tracks[b][0]
	_tabard(sk, anim, flap, body, true)
	sk.reset_bone_poses()
	return anim


## El faldar (de la cadera a medio muslo) va fijo al tronco, como el peto: en los clips del GLB las placas giraban con
## los muslos y se descolgaban de la coraza.
static func _fix_faulds(sk: Skeleton3D, anim: Animation) -> void:
	for n in ["Tas.F", "Tas.B", "Tas.L", "Tas.R"]:
		var b := ST._b(sk, n)
		if b < 0:
			continue
		for t in anim.get_track_count():
			if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D or sk.find_bone(String(anim.track_get_path(t).get_subname(0))) != b:
				continue
			while anim.track_get_key_count(t) > 0:
				anim.track_remove_key(t, 0)
			anim.rotation_track_insert_key(t, 0.0, sk.get_bone_rest(b).basis.get_rotation_quaternion())


const CAPE := ["A", "B", "C", "D", "E"] # sus cinco cadenas, de un lado a otro, de CAPE_N huesos
const CAPE_N := 6


static func _capsule(out: Array, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	for i in 7:
		out.append([a.lerp(b, i / 6.0), lerpf(ra, rb, i / 6.0)])


## El cuerpo de este fotograma como esferas [centro, radio], y el sitio y giro de donde cuelga la capa.
static func _hang(sk: Skeleton3D) -> Dictionary:
	var at := func(n: String) -> Vector3: return ST._g(sk, n).origin
	var s := []
	_capsule(s, at.call("Hips"), at.call("Chest"), 0.18, 0.15)
	_capsule(s, at.call("Chest"), at.call("Neck"), 0.15, 0.10)
	for side in ["L", "R"]:
		_capsule(s, at.call("Thigh." + side), at.call("Shin." + side), 0.12, 0.09)
		_capsule(s, at.call("Shin." + side), at.call("Foot." + side), 0.09, 0.07)
		_capsule(s, at.call("Foot." + side), at.call("Toes." + side), 0.07, 0.05)
	var hip := ST._g(sk, "Hips") * ST._rest(sk, "Hips").affine_inverse() # la vaina vacía va con la cadera
	_capsule(s, hip * Vector3(0.24, 1.0, -0.02), hip * Vector3(0.37, 0.36, -0.37), 0.05, 0.04)
	var chest := ST._g(sk, "Chest").basis * ST._rest(sk, "Chest").basis.inverse()
	var roots := []
	var parents := []
	for c in CAPE:
		var b := ST._b(sk, "Cape%s1" % c)
		roots.append(ST._g(sk, "Cape%s1" % c).origin if b >= 0 else Vector3.ZERO)
		parents.append(ST._global(sk, sk.get_bone_parent(b)).basis if b >= 0 else Basis())
	var legs := [] # los muslos, sobre los que se apoya el faldón de delante
	for side in ["L", "R"]:
		_capsule(legs, at.call("Thigh." + side), at.call("Shin." + side), 0.115, 0.095)
	var hips := ST._g(sk, "Hips").basis * ST._rest(sk, "Hips").basis.inverse()
	var tb := ST._b(sk, "Tab1")
	return {"s": s, "yaw": atan2(chest.z.x, chest.z.z), "roots": roots, "parents": parents, "legs": legs,
		"hyaw": atan2(hips.z.x, hips.z.z), "tab": ST._g(sk, "Tab1").origin, "tabp": ST._global(sk, sk.get_bone_parent(tb)).basis}


static func _inside(s: Array, q: Vector3) -> bool:
	for e in s:
		var c: Vector3 = e[0]
		var r: float = e[1]
		if absf(q.x - c.x) < r + 0.07 and absf(q.y - c.y) < r + 0.05 and q.z > c.z - r - 0.025:
			return true
	return false


## La capa vuela hacia atrás con dos latidos por ciclo (uno por paso), por fuera de la espalda, las piernas y la vaina:
## primero cuánto hay que levantar cada tramo en cada fotograma para no atravesarlos, luego eso suavizado en el tiempo.
static func _cape(sk: Skeleton3D, anim: Animation, tracks: Array, v: Dictionary, body: Array) -> void:
	for c in CAPE:
		for k in CAPE_N:
			if ST._b(sk, "Cape%s%d" % [c, k + 1]) < 0:
				return
	var rest := [] # [cadena][hueso]: base en reposo y vector hasta el siguiente
	for c in CAPE:
		var chain := []
		for k in CAPE_N:
			var a := ST._rest(sk, "Cape%s%d" % [c, k + 1])
			var j := mini(k, CAPE_N - 2)
			var d := ST._rest(sk, "Cape%s%d" % [c, j + 2]).origin - ST._rest(sk, "Cape%s%d" % [c, j + 1]).origin
			chain.append([a.basis, d])
		rest.append(chain)
	var top: float = deg_to_rad(float(v.cape[0]))
	var bot: float = deg_to_rad(float(v.cape[1]))
	var wave: float = deg_to_rad(float(v.cape[2]))
	var N := body.size() - 1 # el último fotograma repite el primero
	var dir := func(c: int, k: int, th: float, f: int) -> Vector3:
		var d: Vector3 = rest[c][k][1]
		var side := clampf(d.x / d.length(), -0.5, 0.5)
		var flat := sqrt(1.0 - side * side)
		return Vector3(side, -cos(th) * flat, -sin(th) * flat).rotated(Vector3.UP, float(body[f].yaw) * (1.0 - k / float(CAPE_N - 1)))
	var want := func(c: int, k: int, f: int) -> float:
		var u := smoothstep(0.0, 1.0, k / float(CAPE_N - 1))
		return lerpf(top, bot, u) + wave * (k + 1) / float(CAPE_N) * sin(TAU * 2.0 * f / N - k * 1.55 + c * 0.9)
	# cuánto hay que levantar para no atravesar nada
	var need := [] # [fotograma][cadena][hueso]
	for f in N:
		var at: Array = body[f].roots.duplicate()
		var fr := []
		for c in CAPE.size():
			fr.append([])
		for k in CAPE_N:
			var ths := []
			for c in CAPE.size():
				var th: float = want.call(c, k, f)
				var base := th
				var len: float = (rest[c][k][1] as Vector3).length()
				while th < deg_to_rad(105.0):
					var d: Vector3 = dir.call(c, k, th, f)
					if not (_inside(body[f].s, at[c] + d * len) or _inside(body[f].s, at[c] + d * len * 0.5)):
						break
					th += deg_to_rad(4.0)
				ths.append(th)
				fr[c].append(th if th > base else 0.0)
			for c in CAPE.size(): # es una sola tela: una cadena no se separa mucho de sus vecinas
				var near: float = maxf(ths[maxi(c - 1, 0)], ths[mini(c + 1, CAPE.size() - 1)]) - deg_to_rad(9.0)
				if near > ths[c]:
					ths[c] = near
					fr[c][k] = near
				at[c] += (dir.call(c, k, ths[c], f) as Vector3) * (rest[c][k][1] as Vector3).length()
		need.append(fr)
	for f in N + 1:
		var g := f % N
		for c in CAPE.size():
			var parent: Basis = body[g].parents[c]
			for k in CAPE_N:
				var soft := 0.0 # el máximo cercano y luego la media: nunca menos de lo que hace falta, y sin saltos
				for i in range(-2, 3):
					var m := 0.0
					for j in range(-2, 3):
						m = maxf(m, need[posmod(g + i + j, N)][c][k])
					soft += m / 5.0
				var th := maxf(want.call(c, k, g), soft)
				var d: Vector3 = (rest[c][k][1] as Vector3)
				var yaw := Basis(Vector3.UP, float(body[g].yaw) * (1.0 - k / float(CAPE_N - 1)))
				var basis: Basis = Basis(Quaternion((yaw * d).normalized(), (dir.call(c, k, th, g) as Vector3).normalized())) * yaw * (rest[c][k][0] as Basis)
				var b := ST._b(sk, "Cape%s%d" % [CAPE[c], k + 1])
				var q := (parent.orthonormalized().inverse() * basis.orthonormalized()).get_rotation_quaternion()
				anim.track_set_key_value(tracks[b][0], f, q)
				parent = basis


const TAB_N := 4 # huesos del faldón delantero
const TAB_HANG := [6.0, 3.0, -8.0, -14.0] # cómo cae cada tramo suelto (° hacia delante): el aire se lleva la punta
const TAB_MAX := [68.0, 78.0, 40.0, 18.0] # y lo más que lo levanta un muslo: la punta cae entre las rodillas


## El faldón de delante cae, se apoya en el muslo que se adelanta en vez de atravesarlo y su punta vuelve a caer
## entre las piernas; como la capa, cada tramo se levanta lo justo y luego se suaviza en el tiempo.
static func _tabard(sk: Skeleton3D, anim: Animation, track_of: Dictionary, body: Array, loop: bool) -> void:
	var rest := [] # base en reposo y vector hasta el siguiente hueso
	for k in TAB_N:
		var j := mini(k, TAB_N - 2)
		var d := ST._rest(sk, "Tab%d" % (j + 2)).origin - ST._rest(sk, "Tab%d" % (j + 1)).origin
		rest.append([ST._rest(sk, "Tab%d" % (k + 1)).basis, d])
	var N := body.size() - 1
	for b in track_of: # sus claves de antes no valen
		while anim.track_get_key_count(track_of[b]) > 0:
			anim.track_remove_key(track_of[b], 0)
	var dir := func(th: float, f: int) -> Vector3: return Vector3(0.0, -cos(th), sin(th)).rotated(Vector3.UP, float(body[f].hyaw))
	var need := []
	for f in N + 1:
		var at: Vector3 = body[f].tab
		var fr := []
		for k in TAB_N:
			var len: float = (rest[k][1] as Vector3).length()
			var th := deg_to_rad(float(TAB_HANG[k]))
			while th < deg_to_rad(float(TAB_MAX[k])):
				var d: Vector3 = dir.call(th, f)
				if not (_behind(body[f].legs, at + d * len * 0.35) or _behind(body[f].legs, at + d * len * 0.7) or _behind(body[f].legs, at + d * len)):
					break
				th += deg_to_rad(3.0)
			fr.append(th)
			at += (dir.call(th, f) as Vector3) * len
		need.append(fr)
	for f in N + 1:
		var g := f % N if loop else f
		var parent: Basis = body[g].tabp
		var yaw := Basis(Vector3.UP, float(body[g].hyaw))
		for k in TAB_N:
			var th := 0.0
			for i in range(-2, 3):
				var m := 0.0
				for j in range(-2, 3):
					m = maxf(m, need[posmod(g + i + j, N) if loop else clampi(g + i + j, 0, N)][k])
				th += m / 5.0
			var d: Vector3 = rest[k][1]
			var basis: Basis = Basis(Quaternion((yaw * d).normalized(), (dir.call(th, g) as Vector3).normalized())) * yaw * (rest[k][0] as Basis)
			var b := ST._b(sk, "Tab%d" % (k + 1))
			anim.rotation_track_insert_key(track_of[b], anim.length * f / N, (parent.orthonormalized().inverse() * basis.orthonormalized()).get_rotation_quaternion())
			parent = basis


## El mismo faldón sobre las piernas de un clip que ya existe (andar, giros y golpes), sin tocar nada más.
static func drape(ap: AnimationPlayer, sk: Skeleton3D, clip: String) -> void:
	if not ap.has_animation(clip):
		return
	var anim := ap.get_animation(clip)
	var loop := clip in ["walk", "turn_l", "turn_r", "guard"] # el modo de bucle del clip aún puede no estar puesto
	var N := clampi(int(anim.length * 30.0), 8, 90)
	var body := []
	for f in N + 1:
		sk.reset_bone_poses()
		ST._apply(sk, anim, anim.length * (f % N if loop else f) / N)
		body.append(_hang(sk))
	sk.reset_bone_poses()
	var flap := {}
	var base := String(anim.track_get_path(0).get_concatenated_names())
	for k in TAB_N:
		var b := ST._b(sk, "Tab%d" % (k + 1))
		var path := NodePath(base + ":" + sk.get_bone_name(b))
		var tr := anim.find_track(path, Animation.TYPE_ROTATION_3D)
		if tr < 0:
			tr = anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(tr, path)
		flap[b] = tr
	_tabard(sk, anim, flap, body, loop)


## ¿Queda `q` por detrás de la cara delantera de alguna pierna (es decir, dentro o atravesándola)?
static func _behind(legs: Array, q: Vector3) -> bool:
	for e in legs:
		var c: Vector3 = e[0]
		var r: float = e[1]
		if absf(q.x - c.x) < r + 0.04 and absf(q.y - c.y) < r * 0.8 and q.z < c.z + r + 0.012 and q.z > c.z - r:
			return true
	return false
