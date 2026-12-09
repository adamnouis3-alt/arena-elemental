## Postura de guardián del guerrero elfo (elegida por el usuario junto a la de siempre): erguido, pies juntos y las dos
## manos sobre la espada, clavada de punta delante. Se calcula una vez sobre el esqueleto (brazos y piernas con IK) y
## se guarda como un clip más del GLB, así la AnimationPlayer funde la entrada y la salida.
extends RefCounted

const NPC_CLIP := "stance_guard" # con la espada élfica de los PNJ
const SWAN_CLIP := "stance_guard_swan" # con la espada de cisne del jugador
const GC := Vector3(0.030, 0.072, -0.0014) # empuñadura en Hand.R: centro, eje y nudillos (como elf_rig.gd)
const GA := Vector3(0.0512, 0.5634, -0.8246)
const GK := Vector3(0.0028, 0.9990, -0.0449)
const LEN := 4.0 # un ciclo de respiración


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
	for v in blade:
		tip = maxf(tip, (v - grip).dot(axis))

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
	for k in 9:
		var time := LEN * k / 8.0
		_solve(skel, rel, fingers, tip, sin(TAU * time / LEN))
		for tr in tracks:
			if int(tr[2]) == Animation.TYPE_ROTATION_3D:
				out.rotation_track_insert_key(tr[0], time, skel.get_bone_pose_rotation(tr[1]))
			else:
				out.position_track_insert_key(tr[0], time, skel.get_bone_pose_position(tr[1]))
	skel.reset_bone_poses()
	ap.get_animation_library(ap.get_animation_library_list()[0]).add_animation(clip, out)


static func _solve(skel: Skeleton3D, rel: Transform3D, fingers: Dictionary, tip: float, breath: float) -> void:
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
	var HR := _rest(skel, "Hand.R")
	var HL := _rest(skel, "Hand.L")
	var inv := HL.basis.inverse() # la misma empuñadura reflejada en la mano izquierda
	var left := [HL.affine_inverse() * _mirror(HR * GC), (inv * _mirror(HR.basis * GA)).normalized(), (inv * _mirror(HR.basis * GK)).normalized()]
	var y := tip + 0.015
	var down := Vector3(0, -1, 0)
	_hand(skel, "R", [GC, GA, GK], Vector3(-0.004, y, 0.30), down, Vector3(0.75, 0, 0.66), Vector3(-1, -0.2, -0.5))
	var sw := _b(skel, "Sword")
	var want := _g(skel, "Hand.R") * rel
	var sp := skel.get_bone_parent(sw)
	var local := want if sp < 0 else _global(skel, sp).affine_inverse() * want
	skel.set_bone_pose_position(sw, local.origin)
	skel.set_bone_pose_rotation(sw, local.basis.get_rotation_quaternion())
	_hand(skel, "L", left, Vector3(0.006, y + 0.085, 0.30), down, Vector3(-0.75, 0, 0.66), Vector3(1, -0.2, -0.5))
	for r in fingers:
		var q: Quaternion = fingers[r][0]
		skel.set_bone_pose_rotation(r, q)
		var l: int = fingers[r][1]
		if l >= 0:
			var rq := skel.get_bone_rest(r).basis.get_rotation_quaternion()
			var lq := skel.get_bone_rest(l).basis.get_rotation_quaternion()
			var d := rq.inverse() * q
			skel.set_bone_pose_rotation(l, lq.slerp((lq * Quaternion(d.x, -d.y, -d.z, d.w)).normalized(), 0.85))


static func _mirror(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z)


static func _b(skel: Skeleton3D, n: String) -> int:
	var b := skel.find_bone(n)
	return b if b >= 0 else skel.find_bone(n.replace(".", "_"))


static func _apply(skel: Skeleton3D, anim: Animation) -> void:
	for t in anim.get_track_count():
		var path := anim.track_get_path(t)
		if path.get_subname_count() == 0:
			continue
		var b := skel.find_bone(String(path.get_subname(0)))
		if b < 0:
			continue
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			skel.set_bone_pose_rotation(b, anim.rotation_track_interpolate(t, 0.0))
		elif anim.track_get_type(t) == Animation.TYPE_POSITION_3D:
			skel.set_bone_pose_position(b, anim.position_track_interpolate(t, 0.0))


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


## Coloca la mano con su empuñadura en `at`, la hoja hacia `blade` y los nudillos hacia `knuckle`.
static func _hand(skel: Skeleton3D, side: String, grip: Array, at: Vector3, blade: Vector3, knuckle: Vector3, pole: Vector3) -> void:
	var hb := _frame(blade, knuckle) * _frame(grip[1], grip[2]).transposed()
	_ik(skel, "UpperArm." + side, "Forearm." + side, "Hand." + side, at - hb * (grip[0] as Vector3), pole)
	_set_basis(skel, "Hand." + side, hb)
