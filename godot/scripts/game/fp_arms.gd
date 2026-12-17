## Primera persona: deja de cada modelo con esqueleto (héroe VRM, elfo) solo los triángulos de los brazos y las
## manos (los de los huesos que cuelgan de los hombros), así que el cuerpo, la cabeza, el pelo, la capa o las
## piernas no pueden taparle la vista al jugador ande, corra, vuele o se mueva de lado. Las manos son las del
## propio personaje, con su piel, mangas y guantes; lo que lleva en ellas (espada, báculo) sigue en sus huesos.
##
## No se toca ningún vértice: se cambia el índice de cada superficie por uno con solo los triángulos cuyos tres
## vértices pesan sobre todo en huesos del brazo. `apply(true)` pone las mallas de brazos; `apply(false)` las originales.
extends RefCounted

## roots: nombres de los huesos de los hombros; se quedan sus descendientes (brazo, antebrazo, mano, dedos, armas).
## hide: prefijos de mallas que se ocultan del todo en primera persona (cara, pelo…).
var skel: Skeleton3D
var meshes: Array = [] # [{mi, full, arm, mats_full, mats_arm}]
var on := false


var _root: Node
var _keep := {}
var _hide: Array = []
var _known := {}
const _EMPTY := preload("res://scripts/game/fp_empty_mesh.tres")


func setup(root: Node, sk: Skeleton3D, roots: Array, hide: Array) -> void:
	skel = sk
	_root = root
	_hide = hide
	for r in roots:
		var b := sk.find_bone(String(r))
		if b >= 0:
			_collect(b, _keep)
	refresh()


## Registra las mallas que han aparecido desde la última vez (armaduras, yelmos…) y, si la vista está activa,
## les aplica el filtro al momento.
func refresh() -> void:
	for mi in _root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or m.skin == null or _known.has(m.get_instance_id()):
			continue
		_known[m.get_instance_id()] = true
		var hidden := false
		for h in _hide:
			if String(m.name).begins_with(String(h)):
				hidden = true
		var rec := {"mi": m, "full": m.mesh, "arm": null, "hidden": hidden, "vis": m.visible, "mats": [], "shadow": m.cast_shadow}
		if not hidden:
			rec.arm = _arm_mesh(m, _keep, rec)
		meshes.append(rec)
		if on:
			_apply_one(rec, true)


func _collect(b: int, keep: Dictionary) -> void:
	keep[b] = true
	for c in skel.get_bone_children(b):
		_collect(c, keep)


## Hueso del esqueleto al que apunta cada índice de la malla (por el skin).
func _bind_names(mi: MeshInstance3D) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in mi.skin.get_bind_count():
		var nm := String(mi.skin.get_bind_name(i))
		out.append(skel.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(i))
	return out


func _arm_mesh(mi: MeshInstance3D, keep: Dictionary, rec: Dictionary) -> ArrayMesh:
	var binds := _bind_names(mi)
	var out := ArrayMesh.new()
	for s in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var a := mi.mesh.surface_get_arrays(s)
		var bones = a[Mesh.ARRAY_BONES]
		var wts = a[Mesh.ARRAY_WEIGHTS]
		var idx = a[Mesh.ARRAY_INDEX]
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if bones == null or wts == null or verts.is_empty():
			continue
		var per: int = int(bones.size() / verts.size())
		var isarm := PackedByteArray()
		isarm.resize(verts.size())
		for v in verts.size():
			var best := 0.0
			var bb := -1
			for k in per:
				var wv := float(wts[v * per + k])
				if wv > best:
					best = wv
					bb = int(bones[v * per + k])
			var sb: int = binds[bb] if bb >= 0 and bb < binds.size() else -1
			isarm[v] = 1 if keep.has(sb) else 0
		var src: PackedInt32Array
		if idx == null:
			src = PackedInt32Array()
			for i in verts.size():
				src.append(i)
		else:
			src = idx
		var ni := PackedInt32Array()
		for t in range(0, src.size() - 2, 3):
			if isarm[src[t]] == 1 and isarm[src[t + 1]] == 1 and isarm[src[t + 2]] == 1:
				ni.append(src[t])
				ni.append(src[t + 1])
				ni.append(src[t + 2])
		if ni.is_empty():
			continue
		a[Mesh.ARRAY_INDEX] = ni
		var flags := 0
		if per == 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
		(rec.mats as Array).append(mi.get_active_material(s))
	if out.get_surface_count() == 0:
		return null
	return out


func apply(want: bool) -> void:
	if want == on:
		return
	on = want
	for r in meshes:
		_apply_one(r, want)


func _apply_one(r: Dictionary, want: bool) -> void:
	var mi: MeshInstance3D = r.mi
	if not is_instance_valid(mi):
		return
	if want:
		r.vis = mi.visible
		if r.hidden or r.arm == null:
			mi.mesh = _EMPTY # sin triángulos de brazo: no se dibuja aunque otro código le dé visible = true
			return
		mi.mesh = r.arm
		for s in (r.mats as Array).size():
			mi.set_surface_override_material(s, r.mats[s])
		mi.extra_cull_margin = 16.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		mi.mesh = r.full
		mi.visible = r.vis
		mi.cast_shadow = r.shadow
		mi.extra_cull_margin = 0.0
		for s in (r.mats as Array).size():
			mi.set_surface_override_material(s, null)


## ---- colocar la mano real ----
## Gira el hueso para que lo que apuntaba a `from` apunte a `to` (espacio del esqueleto).
static func _aim(skel: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
	var G := skel.get_bone_global_pose(bone)
	var PG := skel.get_bone_global_pose(skel.get_bone_parent(bone))
	var nb := Basis(Quaternion(from.normalized(), to.normalized())) * G.basis.orthonormalized()
	skel.set_bone_pose_rotation(bone, (PG.basis.orthonormalized().inverse() * nb).get_rotation_quaternion())


## Lleva la mano `hand` (cadena hombro-codo-mano de `upper` y `lower`) a `target` y le da la orientación `hand_basis`
## (los dos en espacio del esqueleto); `pole` dice hacia dónde apunta el codo. Se llama tras el clip de cada fotograma.
static func reach(skel: Skeleton3D, upper: int, lower: int, hand: int, target: Vector3, hand_basis: Basis, pole: Vector3) -> Vector3:
	var A0 := skel.get_bone_global_pose(upper).origin
	var E0 := skel.get_bone_global_pose(lower).origin
	var H0 := skel.get_bone_global_pose(hand).origin
	var l1 := A0.distance_to(E0)
	var l2 := E0.distance_to(H0)
	var dv := A0.distance_to(target)
	var d := clampf(dv, absf(l1 - l2) + 0.02, l1 + l2 - 0.01)
	var dir := (target - A0).normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var E := A0 + dir * a + perp * h
	_aim(skel, upper, E0 - A0, E - A0)
	var E1 := skel.get_bone_global_pose(lower).origin
	var H1 := skel.get_bone_global_pose(hand).origin
	_aim(skel, lower, H1 - E1, (A0 + dir * d) - E1)
	var PG := skel.get_bone_global_pose(skel.get_bone_parent(hand))
	skel.set_bone_pose_rotation(hand, (PG.basis.orthonormalized().inverse() * hand_basis.orthonormalized()).get_rotation_quaternion())
	return E # el codo, en espacio del esqueleto


## Orientación de la mano (global, en espacio del esqueleto), tras `reach`.
static func set_hand(skel: Skeleton3D, hand: int, hand_basis: Basis) -> void:
	var PG := skel.get_bone_global_pose(skel.get_bone_parent(hand))
	skel.set_bone_pose_rotation(hand, (PG.basis.orthonormalized().inverse() * hand_basis.orthonormalized()).get_rotation_quaternion())


## Base de la mano en el mundo para que la hoja (eje `blade_l` de la mano) apunte a `blade_w`, con los nudillos
## (`knuckle_l`) hacia arriba y girada `roll` sobre la hoja.
static func hand_basis(blade_l: Vector3, knuckle_l: Vector3, blade_w: Vector3, roll: float, knuckle_w := Vector3.UP) -> Basis:
	var dl := blade_l.normalized()
	var kl := (knuckle_l - dl * knuckle_l.dot(dl)).normalized()
	var fl := Basis(dl, kl, dl.cross(kl))
	var dw := blade_w.normalized()
	var up := knuckle_w
	var kw := (up - dw * up.dot(dw))
	if kw.length() < 0.05:
		kw = Vector3.RIGHT
	kw = kw.normalized().rotated(dw, roll)
	var fw := Basis(dw, kw, dw.cross(kw))
	return fw * fl.inverse()
