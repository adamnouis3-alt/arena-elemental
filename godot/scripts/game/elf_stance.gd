## Postura de guardián del guerrero elfo (elegida por el usuario junto a la de siempre): erguido, pies juntos y las dos
## manos planas sobre el pomo de la espada, clavada de punta delante. Se calcula una vez sobre el esqueleto (brazos y piernas con IK) y
## se guarda como un clip más del GLB, así la AnimationPlayer funde la entrada y la salida.
extends RefCounted

const NPC_CLIP := "stance_guard" # con la espada élfica de los PNJ
const SWAN_CLIP := "stance_guard_swan" # con la espada de cisne del jugador
const GC := Vector3(0.030, 0.072, -0.0014) # empuñadura en Hand.R: centro, eje y nudillos (como elf_rig.gd)
const GA := Vector3(0.0512, 0.5634, -0.8246)
const GK := Vector3(0.0028, 0.9990, -0.0449)
const LEN := 4.0 # un ciclo de respiración
const PAULDRON := 0.65 # cuánto gira la hombrera con el brazo (1 = soldada a él)
const PAULDRON_SLIDE := 0.07
const PAULDRON_SIDE := 0.25 # de lo que el brazo se abre o cruza, lo que sigue (entero, se ponía de ala) # y cuánto se corre hacia donde apunta (m)


## Empuñadura invertida (trote y carrera): la espada gira media vuelta dentro del puño, sobre el centro del mango, y la
## hoja sale por el lado del meñique. `w` de 0 a 1 la voltea poco a poco, pasando por abajo.
static func flip(rel: Transform3D, w: float) -> Transform3D:
	if w <= 0.0:
		return rel
	var axis := GA.normalized()
	var n := (Vector3.RIGHT - axis * axis.x).normalized()
	return Transform3D(Basis(), GC) * Transform3D(Basis(n, PI * w), Vector3.ZERO) * Transform3D(Basis(), -GC) * rel


## Puntos de la malla de la espada, en el espacio del hueso Sword (malla con piel).
static func skin_points(mi: MeshInstance3D, skel: Skeleton3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mi == null or mi.skin == null:
		return out
	var sw := _b(skel, "Sword")
	var bind := Transform3D.IDENTITY
	for i in mi.skin.get_bind_count():
		if String(mi.skin.get_bind_name(i)) == "Sword" or mi.skin.get_bind_bone(i) == sw:
			bind = mi.skin.get_bind_pose(i)
	for s in mi.mesh.get_surface_count():
		for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			out.append(bind * v)
	return out


## Puntos de una espada colgada del hueso Sword (`root.transform` ya es relativa al hueso).
static func node_points(root: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var xf := mi.transform
		var p := mi.get_parent()
		while p != root and p is Node3D:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		xf = root.transform * xf
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				out.append(xf * v)
	return out


## Añade el clip `clip` a la biblioteca del GLB (compartida por todos los elfos). `blade`: puntos de su espada.
static func add(ap: AnimationPlayer, skel: Skeleton3D, clip: String, blade: PackedVector3Array) -> void:
	if ap == null or skel == null or ap.has_animation(clip) or blade.is_empty():
		return
	if not ap.has_animation("idle") or not ap.has_animation("guard"):
		return
	for n in ["Hips", "Sword", "Hand.L", "Hand.R", "Foot.L", "Foot.R", "Toes.L", "Toes.R", "Chest", "Head"]:
		if _b(skel, n) < 0:
			return
	var idle := ap.get_animation("idle")
	# de la guardia: cómo va la espada en el puño y cómo se cierran los dedos
	skel.reset_bone_poses()
	_apply(skel, ap.get_animation("guard"))
	var rel := _g(skel, "Hand.R").affine_inverse() * _g(skel, "Sword")
	var fingers := {}
	for f in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
		for i in [1, 2, 3]:
			var r := _b(skel, "%s%d.R" % [f, i])
			if r >= 0:
				fingers[r] = [skel.get_bone_pose_rotation(r), _b(skel, "%s%d.L" % [f, i])]
	var grip := rel.affine_inverse() * GC
	var axis := (rel.basis.inverse() * GA).normalized()
	var tip := 0.0 # de la empuñadura a la punta
	var top := 0.0 # de la empuñadura al pomo
	for v in blade:
		tip = maxf(tip, (v - grip).dot(axis))
		top = maxf(top, (grip - v).dot(axis))

	var out := Animation.new()
	out.length = LEN
	out.loop_mode = Animation.LOOP_LINEAR
	var tracks := []
	for t in idle.get_track_count():
		var type := idle.track_get_type(t)
		var path := idle.track_get_path(t)
		if path.get_subname_count() == 0 or (type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_POSITION_3D):
			continue
		var bone := skel.find_bone(String(path.get_subname(0)))
		if bone < 0:
			continue
		var nt := out.add_track(type)
		out.track_set_path(nt, path)
		tracks.append([nt, bone, type])
	for side in ["L", "R"]: # la hombrera cambia de sitio: necesita pista de posición aunque el reposo no la traiga
		var p := _b(skel, "Pauldron." + side)
		if p >= 0 and not tracks.any(func(tr): return int(tr[1]) == p and int(tr[2]) == Animation.TYPE_POSITION_3D):
			var nt := out.add_track(Animation.TYPE_POSITION_3D)
			var base := String(idle.track_get_path(0).get_concatenated_names())
			out.track_set_path(nt, NodePath(base + ":" + skel.get_bone_name(p)))
			tracks.append([nt, p, Animation.TYPE_POSITION_3D])
	for k in 9:
		var time := LEN * k / 8.0
		_solve(skel, rel, fingers, tip, top, sin(TAU * time / LEN))
		for tr in tracks:
			if int(tr[2]) == Animation.TYPE_ROTATION_3D:
				out.rotation_track_insert_key(tr[0], time, skel.get_bone_pose_rotation(tr[1]))
			else:
				out.position_track_insert_key(tr[0], time, skel.get_bone_pose_position(tr[1]))
	_solve(skel, rel, fingers, tip, top, 0.0) # quien coloca la espada cada fotograma la lleva aquí (plant)
	var sw := _b(skel, "Sword")
	out.set_meta("sword", Transform3D(Basis(skel.get_bone_pose_rotation(sw)), skel.get_bone_pose_position(sw)))
	var open := {}
	for r in fingers:
		open[r] = skel.get_bone_pose_rotation(r)
	out.set_meta("fingers", open)
	skel.reset_bone_poses()
	ap.get_animation_library(ap.get_animation_library_list()[0]).add_animation(clip, out)


static func _solve(skel: Skeleton3D, rel: Transform3D, fingers: Dictionary, tip: float, top: float, breath: float) -> void:
	skel.reset_bone_poses()
	# piernas: pies juntos y planos, algo abiertos hacia fuera
	var hips := _b(skel, "Hips")
	var par := _rest(skel, skel.get_bone_name(skel.get_bone_parent(hips))).basis
	var ankle := _rest(skel, "Foot.L").origin.y
	skel.set_bone_pose_position(hips, skel.get_bone_pose_position(hips) + par.inverse() * Vector3(0, -0.006, 0))
	for s in ["L", "R"]:
		var sg := 1.0 if s == "L" else -1.0
		var foot := _rest(skel, "Foot." + s)
		_ik(skel, "Thigh." + s, "Shin." + s, "Foot." + s, Vector3(sg * 0.17, ankle, -0.03), Vector3(0, 0, 1))
		var toe := _rest(skel, "Toes." + s).origin - foot.origin
		_set_basis(skel, "Foot." + s, Basis(Vector3.UP, sg * 0.22 - atan2(toe.x, toe.z)) * foot.basis)
	# respiración: el pecho sube un poco y la cabeza lo compensa; las manos no se mueven de la espada
	_set_basis(skel, "Chest", Basis(Vector3.RIGHT, -0.016 * breath) * _g(skel, "Chest").basis)
	_set_basis(skel, "Head", Basis(Vector3.RIGHT, 0.012 * breath) * _g(skel, "Head").basis)
	# la espada clavada, sola: donde la llevaría una mano derecha con la hoja hacia abajo
	var y := tip + 0.015
	var hb := _frame(Vector3.DOWN, Vector3(0.75, 0, 0.66)) * _frame(GA, GK).transposed()
	var held := Transform3D(hb, Vector3(0.0, y, 0.30) - hb * GC) * rel
	var sw := _b(skel, "Sword")
	var sp := skel.get_bone_parent(sw)
	var local := held if sp < 0 else _global(skel, sp).affine_inverse() * held
	skel.set_bone_pose_position(sw, local.origin)
	skel.set_bone_pose_rotation(sw, local.basis.get_rotation_quaternion())
	# las manos, planas sobre el pomo (la izquierda encima) y con la muñeca recta
	_lay_hand(skel, "R", Vector3(0.0, y + top + 0.004, 0.30))
	_lay_hand(skel, "L", Vector3(0.0, y + top + 0.034, 0.30))
	for r in fingers: # dedos medio sueltos, cayendo por el pomo
		var rest := skel.get_bone_rest(r).basis.get_rotation_quaternion()
		skel.set_bone_pose_rotation(r, rest.slerp(fingers[r][0], 0.35 if skel.get_bone_name(r).begins_with("Thumb") else 0.62))
	_mirror_fingers(skel, fingers)
	for side in ["L", "R"]:
		_pauldron(skel, side)


## Apoya la palma en `at`. La mano sigue al antebrazo y el giro lo da el antebrazo entero, nunca la muñeca sola.
static func _lay_hand(skel: Skeleton3D, side: String, at: Vector3) -> void:
	var up := "UpperArm." + side; var low := "Forearm." + side; var hand := "Hand." + side
	var sg := 1.0 if side == "L" else -1.0
	var HR := _rest(skel, "Hand.R")
	var H := _rest(skel, hand)
	var palm := HR.basis * Vector3.RIGHT # la palma de la derecha es +X de su hueso
	var along := HR.basis * Vector3.UP
	var mid := HR * Vector3(0.022, 0.07, 0.0)
	if side == "L":
		palm = _mirror(palm); along = _mirror(along); mid = _mirror(mid)
	var inv := H.basis.inverse()
	var lp := (inv * palm).normalized()
	var lf := (inv * along).normalized()
	var lc := H.affine_inverse() * mid
	var dir := Vector3(-sg * 0.75, 0, 0.66).normalized()
	var want := Basis()
	for i in 4:
		want = _frame(dir, Vector3.DOWN) * _frame(lf, lp).transposed()
		_ik(skel, up, low, hand, at - want * lc, Vector3(sg, -0.35, -0.45))
		var f := (_g(skel, hand).origin - _g(skel, low).origin).normalized()
		dir = dir.slerp(Vector3(f.x, f.y * 0.5, f.z).normalized(), 0.7)
	_turn_arm(skel, side, want)


## Con el brazo ya apuntado, deja la mano en `want` girando el brazo entero (medio hombro, antebrazo completo y la
## placa por fuera), nunca la muñeca sola.
static func _turn_arm(skel: Skeleton3D, side: String, want: Basis) -> void:
	var up := "UpperArm." + side; var low := "Forearm." + side; var hand := "Hand." + side
	var lp := _rest(skel, hand).basis.inverse() * (_rest(skel, "Hand.R").basis * Vector3.RIGHT)
	if side == "L":
		lp = _rest(skel, hand).basis.inverse() * _mirror(_rest(skel, "Hand.R").basis * Vector3.RIGHT)
	var B := _g(skel, low).origin
	var u := (B - _g(skel, up).origin).normalized()
	var f := (_g(skel, hand).origin - B).normalized()
	var now := _g(skel, hand).basis * lp.normalized()
	var goal := want * lp.normalized()
	var turn := (now - f * now.dot(f)).signed_angle_to(goal - f * goal.dot(f), f)
	var F0 := _g(skel, low).basis
	var brace := "Bracer." + side
	var B0 := _g(skel, brace).basis if _b(skel, brace) >= 0 else Basis()
	_set_basis(skel, up, Basis(u, turn * 0.5) * _g(skel, up).basis)
	_set_basis(skel, low, Basis(f, turn) * F0)
	if _b(skel, brace) >= 0:
		_set_basis(skel, brace, Basis(f, turn * 0.35) * B0)
	_set_basis(skel, hand, want)


## La hombrera va con el brazo: gira alrededor de la articulación del hombro hacia donde apunte el brazo, como una
## placa sujeta a él. Hace falta guardar su giro y su sitio (los dos).
static func _pauldron(skel: Skeleton3D, side: String) -> void:
	var p := _b(skel, "Pauldron." + side)
	var up := _b(skel, "UpperArm." + side)
	if p < 0 or up < 0 or skel.get_bone_parent(p) != skel.get_bone_parent(up):
		return
	var sh := _global(skel, skel.get_bone_parent(p))
	var stay := sh * skel.get_bone_rest(p) # donde queda con el brazo en reposo
	var arm := _global(skel, up)
	var rest := (sh * skel.get_bone_rest(up)).basis
	var from := rest.y.normalized()
	var to := arm.basis.y.normalized() # solo hacia dónde apunta: con el giro del brazo se salía
	to = Vector3(lerpf(from.x, to.x, PAULDRON_SIDE), to.y, to.z).normalized()
	var q := Quaternion(from, to)
	var swing := Basis(Quaternion.IDENTITY.slerp(q, PAULDRON))
	var local := sh.affine_inverse() * Transform3D(swing * stay.basis, arm.origin + swing * (stay.origin - arm.origin) + (to - from) * PAULDRON_SLIDE)
	skel.set_bone_pose_position(p, local.origin)
	skel.set_bone_pose_rotation(p, local.basis.orthonormalized().get_rotation_quaternion())


## Dedos izquierdos: cada falange apunta como la de la derecha, reflejada. Los ejes de los dos juegos de huesos no son
## espejo uno de otro, así que se reflejan las direcciones y no los giros. `fingers`: {derecha: [giro, izquierda]}.
static func _mirror_fingers(skel: Skeleton3D, fingers: Dictionary) -> void:
	var rr := _rest(skel, "Hand.R").basis
	var rl := _rest(skel, "Hand.L").basis
	var hr := _g(skel, "Hand.R").basis.inverse()
	var hl := _g(skel, "Hand.L").basis
	for r in fingers: # de la primera falange a la tercera
		var l: int = fingers[r][1]
		if l < 0: continue
		var d: Vector3 = _mirror(rr * (hr * _global(skel, r).basis.y))
		var want := (hl * (rl.inverse() * d)).normalized()
		skel.set_bone_pose_rotation(l, skel.get_bone_rest(l).basis.get_rotation_quaternion())
		var cur := _global(skel, l).basis
		_set_basis(skel, skel.get_bone_name(l), Basis(Quaternion(cur.y.normalized(), want)) * cur)


## Con la postura puesta (peso `w`), la espada se queda clavada y los dedos sueltos: se llama después de colocar la
## espada en el puño.
static func plant(skel: Skeleton3D, ap: AnimationPlayer, clip: String, w: float) -> void:
	if w <= 0.0 or not ap.has_animation(clip) or not ap.get_animation(clip).has_meta("sword"):
		return
	var a := ap.get_animation(clip)
	var sw := _b(skel, "Sword")
	var t: Transform3D = a.get_meta("sword")
	skel.set_bone_pose_position(sw, skel.get_bone_pose_position(sw).lerp(t.origin, w))
	skel.set_bone_pose_rotation(sw, skel.get_bone_pose_rotation(sw).slerp(t.basis.get_rotation_quaternion(), w))
	var open: Dictionary = a.get_meta("fingers")
	for b in open:
		skel.set_bone_pose_rotation(b, skel.get_bone_pose_rotation(b).slerp(open[b], w))


static func _mirror(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z)


static func _b(skel: Skeleton3D, n: String) -> int:
	var b := skel.find_bone(n)
	return b if b >= 0 else skel.find_bone(n.replace(".", "_"))


static func _apply(skel: Skeleton3D, anim: Animation, at := 0.0) -> void:
	for t in anim.get_track_count():
		var path := anim.track_get_path(t)
		if path.get_subname_count() == 0:
			continue
		var b := skel.find_bone(String(path.get_subname(0)))
		if b < 0:
			continue
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			skel.set_bone_pose_rotation(b, anim.rotation_track_interpolate(t, at))
		elif anim.track_get_type(t) == Animation.TYPE_POSITION_3D:
			skel.set_bone_pose_position(b, anim.position_track_interpolate(t, at))


## Pose y reposo globales, sumando la cadena de padres: el modelo de un PNJ aún no está en el árbol al crear el clip.
static func _global(skel: Skeleton3D, b: int) -> Transform3D:
	var x := Transform3D.IDENTITY
	while b >= 0:
		x = skel.get_bone_pose(b) * x
		b = skel.get_bone_parent(b)
	return x


static func _rest(skel: Skeleton3D, n: String) -> Transform3D:
	var b := _b(skel, n)
	var x := Transform3D.IDENTITY
	while b >= 0:
		x = skel.get_bone_rest(b) * x
		b = skel.get_bone_parent(b)
	return x


static func _g(skel: Skeleton3D, n: String) -> Transform3D:
	return _global(skel, _b(skel, n))


static func _set_basis(skel: Skeleton3D, n: String, basis: Basis) -> void:
	var b := _b(skel, n)
	var p := skel.get_bone_parent(b)
	var pb := _global(skel, p).basis
	skel.set_bone_pose_rotation(b, (pb.inverse() * basis).orthonormalized().get_rotation_quaternion())


static func _aim(skel: Skeleton3D, n: String, child: String, to: Vector3) -> void:
	var a := _g(skel, n)
	var from := (_g(skel, child).origin - a.origin).normalized()
	_set_basis(skel, n, Basis(Quaternion(from, (to - a.origin).normalized())) * a.basis)


## IK de dos huesos: lleva `end` a `target` doblando el codo o la rodilla hacia `pole`.
static func _ik(skel: Skeleton3D, up: String, low: String, end: String, target: Vector3, pole: Vector3) -> void:
	var A := _g(skel, up).origin
	var B := _g(skel, low).origin
	var C := _g(skel, end).origin
	var l1 := A.distance_to(B)
	var l2 := B.distance_to(C)
	var d := clampf(A.distance_to(target), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var u := (target - A).normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(0.0, l1 * l1 - a * a))
	var p := (pole - u * pole.dot(u)).normalized()
	_aim(skel, up, low, A + u * a + p * h)
	_aim(skel, low, end, target)


static func _frame(blade: Vector3, knuckle: Vector3) -> Basis:
	var b := blade.normalized()
	var k := (knuckle - b * knuckle.dot(b)).normalized()
	return Basis(k, b.cross(k), b)
