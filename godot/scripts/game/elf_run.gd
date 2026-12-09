## Trote «cazador» y carrera «carga» del guerrero elfo (elegidos por el usuario): zancada larga y abierta, torso echado
## hacia delante y la espada arrastrada atrás. Se calculan al cargar (piernas por IK) y sustituyen a los clips "jog"
## y "run" del GLB, que comparten todos los elfos. La espada queda envainada en el clip: quien la lleve en la mano la
## coloca cada fotograma (elf_rig.gd, elf_skin.gd) sin girar la muñeca, que ya viene puesta.
extends RefCounted

const ST := preload("res://scripts/game/elf_stance.gd")
const JOG := 4.5 # m/s (espacio del modelo) a los que cada clip avanza sin patinar a velocidad 1
const RUN := 8.0
const TRAIL := Vector3(-0.30, -0.45, -0.84) # hoja atrás, arrastrada
# armX = [centro°, amplitud°, codo°, codo extra°, abertura°]
const STYLE := {
	"jog": {"speed": JOG, "T": 0.72, "duty": 0.32, "width": 0.13, "kick": 0.34, "passh": 0.22, "reach": 0.12, "crouch": 0.10,
		"bob": 0.036, "lean": 16.0, "twist": 13.0, "roll": 1.0, "hiproll": 3.0, "shift": 0.012, "flex": 4.0, "clav": 10.0,
		"armL": [2.0, 36.0, 68.0, 14.0, 15.0], "armR": [-16.0, 20.0, 30.0, 10.0, 18.0]},
	"run": {"speed": RUN, "T": 0.60, "duty": 0.21, "width": 0.15, "kick": 0.40, "passh": 0.28, "reach": 0.18, "crouch": 0.13,
		"bob": 0.045, "lean": 25.0, "twist": 14.0, "roll": 1.5, "hiproll": 3.5, "shift": 0.012, "flex": 5.5, "clav": 13.0,
		"armL": [2.0, 46.0, 80.0, 14.0, 18.0], "armR": [-28.0, 15.0, 22.0, 8.0, 22.0]},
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


## Sustituye "jog" y "run" una sola vez. No hace falta que el modelo esté en el árbol.
static func apply(ap: AnimationPlayer, skel: Skeleton3D) -> void:
	if ap == null or skel == null or not ap.has_animation("jog") or not ap.has_animation("run") or not ap.has_animation("guard"):
		return
	if ap.get_animation("run").has_meta("elf_run"):
		return
	for n in ["Hips", "Sword", "Hand.R", "Foot.L", "Foot.R", "Toes.L", "Toes.R", "Tab1"]:
		if ST._b(skel, n) < 0:
			return
	var made := {}
	for clip in STYLE: # los dos se calculan antes de pisar la carrera original, de donde salen capa y vaina
		made[clip] = build(skel, ap, STYLE[clip])
	for clip in STYLE:
		var dst := ap.get_animation(clip)
		var src: Animation = made[clip]
		dst.clear()
		for i in src.get_track_count():
			src.copy_track(i, dst)
		dst.length = src.length
		dst.loop_mode = Animation.LOOP_LINEAR
		dst.set_meta("elf_run", true)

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

## Brazo hacia `u` (hombro-codo) y `f` (codo-mano) con la mano en postura natural: muñeca recta y palma hacia el
## cuerpo. La derecha además gira hasta llevar la hoja atrás; ese giro (casi media vuelta) se reparte por todo el brazo
## como en uno de verdad (hombro, antebrazo y muñeca), porque dado solo en la muñeca la retorcía como un trapo.
static func _arm(sk: Skeleton3D, side: String, u: Vector3, f: Vector3) -> void:
	var up := "UpperArm." + side; var low := "Forearm." + side; var hand := "Hand." + side
	var sg := 1.0 if side == "L" else -1.0
	ST._aim(sk, up, low, ST._g(sk, up).origin + u) # _aim pide un punto
	ST._aim(sk, low, hand, ST._g(sk, low).origin + f)
	var rest_r := ST._rest(sk, "Hand.R").basis
	var palm_w := rest_r * Vector3.RIGHT # la palma de la derecha es +X de su hueso
	if side == "L":
		palm_w = Vector3(-palm_w.x, palm_w.y, palm_w.z)
	var palm := ST._rest(sk, hand).basis.inverse() * palm_w
	var H := ST._g(sk, hand).basis
	var turn := _angle(f, H * palm, Vector3(-sg, 0, 0))
	if side == "R":
		var neutral := Basis(f, turn) * H
		var more := _angle(f, neutral * ST.GA, TRAIL)
		turn += more
		if turn > PI / 3.0: turn -= TAU # siempre por el lado de la pronación
		elif turn < -TAU * 5.0 / 6.0: turn += TAU
	var want := Basis(f, turn) * H
	if side == "R": # lo que falte para la hoja, doblando un poco la muñeca
		var q := Quaternion((want * ST.GA).normalized(), TRAIL.normalized())
		var bend := q.get_angle()
		if bend > 0.001:
			want = Basis(q.get_axis().normalized(), minf(bend, deg_to_rad(22.0))) * want
	var F0 := ST._g(sk, low).basis
	var twist := "ForearmTwist." + side
	var T0 := ST._g(sk, twist).basis if ST._b(sk, twist) >= 0 else Basis()
	_rot(sk, up, u, rad_to_deg(turn) * 0.35)
	ST._set_basis(sk, low, Basis(f, turn * 0.35) * F0)
	if ST._b(sk, twist) >= 0:
		ST._set_basis(sk, twist, Basis(f, turn * 0.75) * T0)
	ST._set_basis(sk, hand, want)

## Puño izquierdo: cada falange apunta como la de la derecha, reflejada. Los ejes de los dos juegos de huesos no
## son espejo uno de otro, así que se reflejan las direcciones y no los giros.
static func _left_fist(sk: Skeleton3D, fingers: Dictionary) -> void:
	var rr := ST._rest(sk, "Hand.R").basis
	var rl := ST._rest(sk, "Hand.L").basis
	var hr := ST._g(sk, "Hand.R").basis.inverse()
	var hl := ST._g(sk, "Hand.L").basis
	for r in fingers: # de la primera falange a la tercera
		var l: int = fingers[r][1]
		if l < 0: continue
		var d: Vector3 = rr * (hr * ST._global(sk, r).basis.y)
		var want := (hl * (rl.inverse() * Vector3(-d.x, d.y, d.z))).normalized()
		sk.set_bone_pose_rotation(l, sk.get_bone_rest(l).basis.get_rotation_quaternion())
		var now := ST._global(sk, l).basis
		ST._set_basis(sk, sk.get_bone_name(l), Basis(Quaternion(now.y.normalized(), want)) * now)

## Ángulo con signo alrededor de `axis` que lleva `from` a mirar como `to`.
static func _angle(axis: Vector3, from: Vector3, to: Vector3) -> float:
	var a := from - axis * from.dot(axis)
	var b := to - axis * to.dot(axis)
	return a.signed_angle_to(b, axis) if a.length() > 0.001 and b.length() > 0.001 else 0.0

static func build(sk: Skeleton3D, ap: AnimationPlayer, v: Dictionary) -> Animation:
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
	var cloth := {}
	for t in run.get_track_count():
		var nm := String(run.track_get_path(t).get_subname(0))
		if (nm.begins_with("Cape") or nm.begins_with("Back")) and run.track_get_type(t) == Animation.TYPE_ROTATION_3D:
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
	for t in run.get_track_count(): # los demás huesos que la carrera original desplazaba, quietos en su sitio
		if run.track_get_type(t) != Animation.TYPE_POSITION_3D: continue
		var b := sk.find_bone(String(run.track_get_path(t).get_subname(0)))
		if b >= 0 and b != hips and b != sw:
			var tr := anim.add_track(Animation.TYPE_POSITION_3D); anim.track_set_path(tr, run.track_get_path(t))
			anim.position_track_insert_key(tr, 0.0, sk.get_bone_rest(b).origin)
	var N := 36
	for kk in N + 1:
		var ph := fmod(float(kk) / N, 1.0)
		sk.reset_bone_poses()
		var ankle := ST._rest(sk, "Foot.L").origin.y
		var hr := ST._rest(sk, "Hips").origin
		var s2 := sin(TAU * ph); var c2 := cos(TAU * ph)
		var side_w := cos(TAU * (ph - float(v.duty) * 0.5)) # +1 en pleno apoyo izquierdo, -1 en el derecho
		var comp := cos(TAU * 2.0 * (ph - float(v.duty) * 0.65)) # +1 justo al cargar el peso en cada pisada
		# cadera: dos botes por ciclo, abajo a mitad de apoyo, y un poco hacia el pie que carga
		var bob: float = -float(v.bob) * comp
		var hp := Vector3(float(v.shift) * side_w, hr.y - float(v.crouch) + bob, hr.z)
		sk.set_bone_pose_position(hips, ST._rest(sk, sk.get_bone_name(sk.get_bone_parent(hips))).affine_inverse() * hp)
		var tw: float = v.twist
		var flex: float = float(v.flex) * comp
		_rot(sk, "Hips", Vector3.UP, -tw * 0.65 * c2) # la cadera adelanta con su pierna y los hombros al revés
		_rot(sk, "Hips", Vector3.BACK, float(v.hiproll) * side_w)
		_rot(sk, "Hips", Vector3.RIGHT, float(v.lean) * 0.3)
		_rot(sk, "Spine", Vector3.RIGHT, float(v.lean) * 0.35 + flex * 0.6) # la espalda cede al pisar y se estira al impulsar
		_rot(sk, "Spine", Vector3.UP, tw * 0.9 * c2)
		_rot(sk, "Spine", Vector3.BACK, -float(v.hiproll) * side_w * 1.3 + float(v.roll) * s2)
		_rot(sk, "Chest", Vector3.UP, tw * 1.0 * c2)
		_rot(sk, "Chest", Vector3.RIGHT, float(v.lean) * 0.35 + flex * 0.4)
		# la cabeza se mantiene mirando al frente y cabecea un poco después que el pecho
		var late := cos(TAU * 2.0 * (ph - float(v.duty) * 0.65 - 0.06))
		_rot(sk, "Neck", Vector3.UP, -tw * 0.55 * c2)
		_rot(sk, "Neck", Vector3.RIGHT, -float(v.lean) * 0.35 - float(v.flex) * late * 0.5)
		_rot(sk, "Head", Vector3.UP, -tw * 0.7 * c2)
		_rot(sk, "Head", Vector3.RIGHT, -float(v.lean) * 0.4 - float(v.flex) * late * 0.25)
		_leg(sk, "L", ph, v, ankle, hr.z)
		_leg(sk, "R", fmod(ph + 0.5, 1.0), v, ankle, hr.z)
		# brazos: contrarios a la pierna (izquierdo atrás cuando el pie izquierdo está delante)
		for side in ["L", "R"]:
			var sg := 1.0 if side == "L" else -1.0
			var a: Array = v.armL if side == "L" else v.armR # [centro, amplitud, codo, extra_codo, abertura]
			var swing := cos(TAU * (ph - float(v.duty) * 0.3)) * -sg
			if ST._b(sk, "Shoulder." + side) >= 0:
				_rot(sk, "Shoulder." + side, Vector3.UP, -sg * float(v.clav) * swing)
				_rot(sk, "Shoulder." + side, Vector3.BACK, sg * float(v.clav) * 0.4 * maxf(0.0, -comp))
			var drag := cos(TAU * (ph - float(v.duty) * 0.3 - 0.08)) * -sg
			var th_a := deg_to_rad(float(a[0]) + float(a[1]) * swing)
			var out_a := deg_to_rad(float(a[4]))
			var bend := deg_to_rad(float(a[2]) + float(a[3]) * drag)
			var u := Vector3(sg * sin(out_a), -cos(out_a) * cos(th_a), cos(out_a) * sin(th_a))
			var fa := th_a + bend
			var f := Vector3(sg * (sin(out_a) * 0.4 - 0.08), -cos(fa), sin(fa))
			_arm(sk, side, u.normalized(), f.normalized())
		for r in fingers:
			sk.set_bone_pose_rotation(r, fingers[r][0])
		_left_fist(sk, fingers)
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
		# el faldón delantero sigue al muslo que va delante, sin volar hacia arriba
		var fwd := 0.0
		for side in ["L", "R"]:
			var d3 := ST._g(sk, "Shin." + side).origin - ST._g(sk, "Thigh." + side).origin
			fwd = maxf(fwd, atan2(d3.z, -d3.y))
		_rot(sk, "Tab1", Vector3.RIGHT, -rad_to_deg(fwd) * 0.7)
		var want := ST._g(sk, "Hips") * sheath
		var sp := sk.get_bone_parent(sw)
		var local := want if sp < 0 else ST._global(sk, sp).affine_inverse() * want
		sk.set_bone_pose_position(sw, local.origin)
		sk.set_bone_pose_rotation(sw, local.basis.get_rotation_quaternion())
		var time: float = float(v.T) * kk / N
		for tr in tracks:
			anim.rotation_track_insert_key(tr[0], time, sk.get_bone_pose_rotation(tr[1]))
		anim.position_track_insert_key(th, time, sk.get_bone_pose_position(hips))
		anim.position_track_insert_key(ts, time, local.origin)
	sk.reset_bone_poses()
	return anim
