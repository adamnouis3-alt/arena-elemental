## Pone el cuerno de guerra (war_horn.gd) en la boca y sube el brazo izquierdo a sujetarlo, encima de la animación.
## En los cuerpos con esqueleto va como SkeletonModifier3D (después de los clips); en los procedurales se llama
## a `pose_nodes` cada fotograma.
extends SkeletonModifier3D

const WarHorn := preload("res://scripts/game/war_horn.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const RAISE := 7.0 # rapidez con la que sube y baja
const PAULDRON := 0.6 # parte del giro del brazo que sigue la hombrera
const PAULDRON_KNIGHT := 0.9 # la del caballero va pegada a las láminas del brazo: casi entera

## Boca respecto al hueso de la cabeza (en reposo), según el rig. Medidas sobre las capturas (+Z delante).
const MOUTH := {
	"orc_glb": Vector3(0, -0.045, 0.172),
	"elf_glb": Vector3(0, 0.02, 0.112), # elfo guerrero
	"delfo": Vector3(0, 0.003, 0.108), # hechicera
	"dwarf_glb": Vector3(0, -0.005, 0.185),
	"dragon_glb": Vector3(0, 0.02, 0.112), # caballero de la colina
	"": Vector3(0, 0.035, 0.16), # orcos de oficio (cuerpos glTF sobre el esqueleto del orco)
	"gob": Vector3(0, 0.04, 0.115), # goblins
}

var cv: Node3D
var horn: Node3D
var on := false
var weight := 0.0
var pauldron := PAULDRON
var mouth := Vector3.ZERO


## Crea (la primera vez) y activa o suelta el cuerno de `cv`. Devuelve el nodo del cuerno, o null si no lleva.
static func update(cv_: Node3D, race: String, blow: bool, dt: float) -> Node3D:
	var m = cv_.get_meta("war_horn") if cv_.has_meta("war_horn") else null
	if m == null:
		if not blow or not WarHorn.has(race):
			return null
		var skel := cv_.find_child("Skeleton3D", true, false) as Skeleton3D
		var ex: Dictionary = cv_.get_meta("mm_extra", {})
		var horn_ := WarHorn.build(race)
		cv_.add_child(horn_)
		if skel != null and skel.find_bone("Head") >= 0:
			var mod = load("res://scripts/game/war_horn_pose.gd").new()
			mod.cv = cv_
			mod.horn = horn_
			var key := ""
			for k in MOUTH:
				if k != "" and cv_.has_meta(k):
					key = k
			if key == "elf_glb" and race == "delfo":
				key = "delfo"
			elif key == "" and race == "gob":
				key = "gob"
			mod.mouth = MOUTH[key]
			if key == "dragon_glb":
				mod.pauldron = PAULDRON_KNIGHT
			skel.add_child(mod)
			m = mod
		else:
			m = {"horn": horn_, "w": 0.0, "head": ex.get("head"), "arm": ex.get("aL")}
		cv_.set_meta("war_horn", m)
		cv_.set_meta("retrim", true)
	if m is SkeletonModifier3D:
		if m.on != blow and race == "gob":
			_curl_hand(m.get_parent() as Skeleton3D, blow)
		m.on = blow
		m.horn.visible = blow
		if blow:
			m.place() # ya en su sitio este fotograma; el modificador lo afina con la animación puesta
		return m.horn
	pose_nodes(cv_, m, blow, dt)
	return m.horn


## Cuerpos procedurales (mob_models.gd): el brazo es un nodo que cuelga en -Y desde el hombro.
static func pose_nodes(cv_: Node3D, s: Dictionary, blow: bool, dt: float) -> void:
	var horn_: Node3D = s.horn
	horn_.visible = blow
	var arm := s.get("arm") as Node3D
	var was := float(s.w)
	s.w = move_toward(was, 1.0 if blow else 0.0, dt * RAISE)
	var hand: Node3D = arm.find_child("HandL", true, false) if arm != null else null
	var elbow: Node3D = arm.find_child("Elbow", true, false) if arm != null else null
	if hand != null and not s.has("hand0"):
		s.hand0 = hand.position
	if was > 0.0 and float(s.w) <= 0.0 and arm != null: # soltar: todo como estaba
		arm.rotation.y = 0.0
		arm.rotation.z = 0.0
		if hand != null:
			hand.position = s.hand0
		if elbow != null:
			elbow.quaternion = Quaternion.IDENTITY
	if not blow:
		return
	var head := s.get("head") as Node3D
	var at := Vector3(0, float(Ref.mob(String(cv_.get("kind"))).get("cy", 0.9)) * 1.7, 0.1)
	if head != null:
		at = _local(cv_, head).origin
	var side := 1.0
	if arm != null:
		side = signf(_local(cv_, arm).origin.x)
	# los humanos tienen la cabeza más pequeña que los enanos
	var human: bool = cv_.get_meta("mm_extra", {}).has("human")
	at += Vector3(0, -0.005, 0.105) if human else Vector3(0, -0.005, 0.275)
	horn_.transform = Transform3D(Basis.from_scale(Vector3(side if side != 0.0 else 1.0, 1, 1)), at)
	if arm == null or hand == null:
		return
	var race := String(horn_.get_meta("race"))
	var shoulder: Vector3 = _local(cv_, arm).origin
	var from_arm := (_local(cv_, arm.get_parent() as Node3D) * Transform3D(Basis(), arm.position)).affine_inverse()
	var hand0: Vector3 = s.hand0
	var l1 := elbow.position.length() if elbow != null else 0.0
	var l2 := hand0.length()
	# la mano agarra donde el cuerno le queda a la distancia del brazo
	var t := float(WarHorn.LOOKS[race].grip)
	var want := l2 + l1 * 0.85
	var best := INF
	for k in 17:
		var tk := 0.12 + k * 0.04
		var off := absf(shoulder.distance_to(horn_.transform * WarHorn.point(race, tk)) - want)
		if off < best:
			best = off
			t = tk
	var target: Vector3 = from_arm * (horn_.transform * WarHorn.point(race, t)) # el cuerno pasa por dentro del puño
	var w := float(s.w)
	if elbow != null: # humanos: codo abajo y fuera
		var d := clampf(target.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
		var dir := target.normalized()
		var pole := Vector3(side, -1.0, 0.0).slide(dir).normalized()
		var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
		var at_elbow := (dir * cos_a + pole * sqrt(1.0 - cos_a * cos_a)) * l1
		var upper := Quaternion(Vector3.DOWN, at_elbow.normalized())
		var lower := Quaternion(hand0.normalized(), upper.inverse() * (dir * d - at_elbow).normalized())
		arm.quaternion = arm.quaternion.slerp(upper, w)
		elbow.quaternion = Quaternion.IDENTITY.slerp(lower, w)
	else: # enanos: brazo de una pieza; la mano se estira o encoge lo que falte
		var q := Quaternion(hand0.normalized(), target.normalized())
		arm.quaternion = arm.quaternion.slerp(q, w)
		hand.position = hand0.lerp(q.inverse() * target, w)


## Transformación de `n` respecto a `cv_` (vale también fuera del árbol).
static func _local(cv_: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != null and n != cv_:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


## Boquilla en la boca según la cabeza de ahora. Devuelve de qué lado está el brazo que sujeta.
func place() -> float:
	var skel := get_skeleton()
	var head := skel.find_bone("Head")
	var to_cv := _local(cv, skel)
	var to_skel := to_cv.affine_inverse()
	# la boca sigue el giro de la cabeza respecto al reposo
	var rest := skel.get_bone_global_rest(head)
	var now := skel.get_bone_global_pose(head)
	var turn := (now.basis * rest.basis.inverse()).orthonormalized()
	var at := to_cv * (now.origin + turn * (to_skel.basis * mouth))
	var up := skel.find_bone("UpperArm.L")
	var side := 1.0
	if up >= 0 and (to_cv * skel.get_bone_global_rest(up).origin).x < 0.0:
		side = -1.0
	var face := Basis((to_cv.basis * turn * to_skel.basis).orthonormalized().get_rotation_quaternion())
	horn.transform = Transform3D(face * Basis.from_scale(Vector3(side, 1, 1)), at)
	return side


func _process_modification_with_delta(delta: float) -> void:
	weight = move_toward(weight, 1.0 if on else 0.0, delta * RAISE)
	if weight <= 0.0:
		return
	var skel := get_skeleton()
	var to_skel := _local(cv, skel).affine_inverse()
	var side := place()
	var up := skel.find_bone("UpperArm.L")
	var fore := skel.find_bone("Forearm.L")
	var hand := skel.find_bone("Hand.L")
	if up < 0 or fore < 0 or hand < 0:
		return
	var race := String(horn.get_meta("race"))
	var a := skel.get_bone_global_pose(up).origin
	var b := skel.get_bone_global_pose(fore).origin
	var c := skel.get_bone_global_pose(hand).origin
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	# si el punto de agarre queda lejos, la mano sube por el cuerno hacia la boca y el hombro se adelanta
	var t := float(WarHorn.LOOKS[race].grip)
	var hold := _hold(to_skel, race, side, t)
	while t > 0.14 and a.distance_to(hold.wrist) > (l1 + l2) * 0.93:
		t -= 0.03
		hold = _hold(to_skel, race, side, t)
	var shoulder := skel.find_bone("Shoulder.L")
	if shoulder >= 0 and a.distance_to(hold.wrist) > (l1 + l2) * 0.93:
		var s0 := skel.get_bone_global_pose(shoulder).origin
		var reach := Quaternion((a - s0).normalized(), (hold.wrist - s0).normalized())
		_aim(skel, shoulder, a - s0, (a - s0).normalized().slerp((reach * (a - s0)).normalized(), minf(1.0, 0.4 / maxf(0.001, reach.get_angle())) * weight))
		a = skel.get_bone_global_pose(up).origin
		b = skel.get_bone_global_pose(fore).origin
		c = skel.get_bone_global_pose(hand).origin
	var target: Vector3 = hold.wrist
	target = c.lerp(target, weight)
	var dir := target - a
	var d := clampf(dir.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	dir = dir.normalized()
	var pole := (to_skel.basis * Vector3(side, -1.0, 0.0)).normalized().slide(dir).normalized() # codo abajo y fuera
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var elbow := a + (dir * cos_a + pole * sqrt(1.0 - cos_a * cos_a)) * l1
	var swing := Quaternion((b - a).normalized(), (elbow - a).normalized())
	_aim(skel, up, b - a, elbow - a)
	_follow(skel, "Pauldron.L", a, Quaternion.IDENTITY.slerp(swing, pauldron)) # la hombrera sube con el brazo
	b = skel.get_bone_global_pose(fore).origin
	c = skel.get_bone_global_pose(hand).origin
	var bend := Quaternion((c - b).normalized(), (a + dir * d - b).normalized())
	_aim(skel, fore, c - b, a + dir * d - b)
	_follow(skel, "ElbowHelp.L", b, Quaternion.IDENTITY.slerp(bend, 0.5))
	_grip(skel, to_skel, race, hold)
	for chain in ["DrapeA", "DrapeB"]: # las mangas colgantes de la hechicera caen a plomo, no giran con el brazo
		for i in [1, 2]:
			var from := skel.find_bone("%s_%d.L" % [chain, i])
			var next := skel.find_bone("%s_%d.L" % [chain, i + 1])
			if from >= 0 and next >= 0:
				var along := skel.get_bone_global_pose(next).origin - skel.get_bone_global_pose(from).origin
				var down := (to_skel.basis * Vector3.DOWN).normalized()
				_aim(skel, from, along, along.normalized().slerp(down, weight))


## Un hueso de adorno (hombrera, refuerzo del codo) gira `q` alrededor de `pivot` desde donde lo dejó el clip.
static func _follow(skel: Skeleton3D, name_: String, pivot: Vector3, q: Quaternion) -> void:
	var i := skel.find_bone(name_)
	if i < 0:
		return
	var g := skel.get_bone_global_pose(i)
	var turn := Basis(q)
	skel.set_bone_global_pose(i, Transform3D(turn * g.basis, pivot + turn * (g.origin - pivot)))


## Dónde va la mano: punto del eje que agarra, rumbo del cuerno, hacia dónde apuntan los dedos y la palma, y la muñeca
## que deja la palma apoyada en la piel del cuerno (todo en el espacio del esqueleto).
func _hold(to_skel: Transform3D, race: String, side: float, t: float) -> Dictionary:
	var u := (to_skel.basis * Vector3.RIGHT).length() # unidades del esqueleto por metro
	var xf := to_skel * horn.transform
	var at := xf * WarHorn.point(race, t)
	var along := (xf * WarHorn.point(race, t + 0.06) - at).normalized()
	var up := (to_skel.basis * Vector3.UP).normalized()
	var out := (to_skel.basis * Vector3(side, 0, 0)).normalized()
	var fingers := (up - out * 0.25).slide(along).normalized()
	var palm := along.cross(fingers).normalized()
	if palm.dot(-out) < 0.0:
		palm = -palm
	var wrist := at - palm * (WarHorn.radius(race, t) + 0.022) * u - fingers * 0.07 * u
	return {"u": u, "xf": xf, "at": at, "along": along, "fingers": fingers, "palm": palm, "wrist": wrist}


## La muñeca vuelve los dedos sobre el cuerno y cada dedo se cierra hasta tocarlo.
func _grip(skel: Skeleton3D, to_skel: Transform3D, race: String, hold: Dictionary) -> void:
	var hand := skel.find_bone("Hand.L")
	var u: float = hold.u
	var xf: Transform3D = hold.xf
	var at: Vector3 = hold.at
	var fingers: Vector3 = hold.fingers
	var palm: Vector3 = hold.palm
	var g := skel.get_bone_global_pose(hand)
	var middle := skel.find_bone("Middle1.L")
	var index := skel.find_bone("Index1.L")
	var thumb := skel.find_bone("Thumb2.L")
	var rest := skel.get_bone_global_rest(hand)
	var fingered := middle >= 0 and index >= 0 and thumb >= 0
	var axes := _hand_axes(skel, hand)
	var f0: Vector3 = axes[0]
	var p0: Vector3 = axes[1]
	var turn := _frame(fingers, palm) * _frame(f0, p0).inverse()
	var want := turn * rest.basis.orthonormalized()
	g.basis = g.basis.orthonormalized().slerp(want, weight) * Basis.from_scale(g.basis.get_scale())
	skel.set_bone_global_pose(hand, g)
	if not fingered:
		return # los dedos van en la malla (_curl_hand)
	var curl := fingers.cross(palm).normalized() # girar alrededor de esto cierra los dedos hacia la palma
	var axis := PackedVector3Array()
	for k in 25:
		axis.append(xf * WarHorn.point(race, k / 24.0))
	for finger in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
		var chain := []
		for j in [1, 2, 3]:
			var i := skel.find_bone("%s%d.L" % [finger, j])
			if i >= 0:
				skel.set_bone_pose_rotation(i, skel.get_bone_rest(i).basis.get_rotation_quaternion())
				chain.append(i)
		for j in chain.size():
			var bone := skel.get_bone_global_pose(chain[j])
			var tip: Vector3
			if j + 1 < chain.size():
				tip = skel.get_bone_global_pose(chain[j + 1]).origin
			else:
				tip = bone.origin + bone.basis.y.normalized() * 0.025 * u
			var spin := curl
			var most := 1.5
			if finger == "Thumb": # el pulgar busca el cuerno por debajo
				spin = (tip - bone.origin).cross(at - bone.origin).normalized()
				most = 0.9
			var angle := 0.0
			while angle < most * weight:
				var p := bone.origin + (tip - bone.origin).rotated(spin, angle)
				if _gap(axis, race, p, u) < 0.008 * u:
					break
				angle += 0.07
			bone.basis = Basis(spin, angle) * bone.basis
			skel.set_bone_global_pose(chain[j], bone)


## [hacia los dedos, normal de la palma] de la mano en reposo (espacio del esqueleto).
static func _hand_axes(skel: Skeleton3D, hand: int) -> Array:
	var rest := skel.get_bone_global_rest(hand)
	var middle := skel.find_bone("Middle1.L")
	var index := skel.find_bone("Index1.L")
	var thumb := skel.find_bone("Thumb2.L")
	if middle < 0 or index < 0 or thumb < 0: # sin dedos: la mano sigue el hueso y la palma mira al cuerpo
		var f := rest.basis.y.normalized()
		return [f, Vector3(-signf(rest.origin.x), -0.2, 0).slide(f).normalized()]
	var f0 := (skel.get_bone_global_rest(middle).origin - rest.origin).normalized()
	var across := skel.get_bone_global_rest(index).origin - skel.get_bone_global_rest(middle).origin
	var p0 := f0.cross(across).normalized() # normal de la palma: del lado del pulgar
	if p0.dot(skel.get_bone_global_rest(thumb).origin - rest.origin) < 0.0:
		p0 = -p0
	return [f0, p0]


static var _curled := {} # malla original -> con la mano izquierda cerrada


## Manos sin huesos de dedos (goblins): mientras toca se cambia la malla por una con los dedos doblados.
static func _curl_hand(skel: Skeleton3D, on_: bool) -> void:
	var hand := skel.find_bone("Hand.L")
	if hand < 0 or skel.find_bone("Middle1.L") >= 0:
		return
	for c in skel.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.skin == null or not (mi.mesh is ArrayMesh):
			continue
		if not mi.has_meta("open_mesh"):
			mi.set_meta("open_mesh", mi.mesh)
		var open_mesh: ArrayMesh = mi.get_meta("open_mesh")
		if on_ and not _curled.has(open_mesh):
			_curled[open_mesh] = _bend(skel, mi.skin, open_mesh, hand)
		mi.mesh = _curled[open_mesh] if on_ else open_mesh


static func _bend(skel: Skeleton3D, skin: Skin, mesh: ArrayMesh, hand: int) -> ArrayMesh:
	var bind := -1
	for i in skin.get_bind_count():
		if skin.get_bind_bone(i) == hand or skin.get_bind_name(i) == &"Hand.L":
			bind = i
	if bind < 0 or mesh.get_blend_shape_count() > 0:
		return mesh
	var to_bone := skin.get_bind_pose(bind)
	var back := to_bone.affine_inverse()
	var turn := skel.get_bone_global_rest(hand).basis.orthonormalized().inverse()
	var axes := _hand_axes(skel, hand)
	var f: Vector3 = (turn * (axes[0] as Vector3)).normalized()
	var n: Vector3 = (turn * (axes[1] as Vector3)).normalized()
	var spin := f.cross(n).normalized()
	var arrays := []
	var weights := []
	var far := 0.0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(1, vs.size())
		var w := PackedFloat32Array()
		w.resize(vs.size())
		for v in vs.size():
			for k in per:
				if bones[v * per + k] == bind:
					w[v] += ws[v * per + k]
			if w[v] > 0.5:
				far = maxf(far, (to_bone * vs[v]).dot(f))
		arrays.append(a)
		weights.append(w)
	var knuckle := far * 0.42
	var r := (far - knuckle) / 2.3 # los dedos dan algo más de media vuelta
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var a: Array = arrays[s]
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var w: PackedFloat32Array = weights[s]
		for v in vs.size():
			var p := to_bone * vs[v]
			var along := p.dot(f) - knuckle
			if w[v] <= 0.0 or along <= 0.0 or r <= 0.0:
				continue
			var ang := along / r
			var h := p.dot(n)
			var bent := p - f * along - n * h + f * ((r - h) * sin(ang)) + n * (r - (r - h) * cos(ang))
			vs[v] = vs[v].lerp(back * bent, minf(1.0, w[v]))
			ns[v] = (back.basis * (Basis(spin, ang) * (to_bone.basis * ns[v]))).normalized()
		a[Mesh.ARRAY_VERTEX] = vs
		a[Mesh.ARRAY_NORMAL] = ns
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(s), a, [], {}, mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(s, mesh.surface_get_material(s))
		out.surface_set_name(s, mesh.surface_get_name(s))
	return out


## Distancia de `p` a la piel del cuerno (negativa dentro).
static func _gap(axis: PackedVector3Array, race: String, p: Vector3, u: float) -> float:
	var best := INF
	for k in axis.size() - 1:
		var q := Geometry3D.get_closest_point_to_segment(p, axis[k], axis[k + 1])
		best = minf(best, p.distance_to(q) - WarHorn.radius(race, (k + 0.5) / (axis.size() - 1)) * u)
	return best


static func _frame(along: Vector3, normal: Vector3) -> Basis:
	var y := along.normalized()
	var x := normal.slide(y).normalized()
	return Basis(x, y, x.cross(y))


static func _aim(skel: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
	if from.length_squared() < 1e-8 or to.length_squared() < 1e-8:
		return
	var g := skel.get_bone_global_pose(bone)
	g.basis = Basis(Quaternion(from.normalized(), to.normalized())) * g.basis
	skel.set_bone_global_pose(bone, g)
