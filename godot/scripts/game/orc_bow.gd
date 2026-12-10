## Arco de los arqueros orcos, enanos y hombres (orc_rig.gd, dwarf_rig.gd, knight_rig.gd): empuñado por el centro en el puño izquierdo y, al apuntar, brazo del
## arco estirado y la otra mano tensando la cuerda junto al mentón, con la flecha puesta. Solo aspecto.
extends RefCounted

const OrcRig := preload("res://scripts/game/orc_rig.gd")
const HALF := 0.62 # media altura del arco (m del modelo)
const LIMB := [Vector3(0, 0.05, 0.0), Vector3(0, 0.30, 0.04), Vector3(0, 0.52, -0.16), Vector3(0, 0.62, -0.10)]
const STRING_Z := -0.10 # la cuerda, hacia el arquero (-Z del arco)
const RAISE := 5.0 # 1/s: subir y bajar el arco
const TWIST := -0.6 # el pecho se perfila: hombro del arco adelante
const BOW_AT := Vector3(0.05, 1.39, 0.66) # puño del arco al apuntar (espacio del esqueleto; mira a +Z)
const DRAW_AT := Vector3(-0.04, 1.38, 0.22) # mano de la cuerda, junto al mentón


## Medidas de los otros cuerpos: [puño del arco, mano de la cuerda, tamaño del arco]
const OTHER := {"dwarf_glb": [Vector3(0.04, 0.97, 0.46), Vector3(-0.03, 0.96, 0.14), 0.72],
	"dragon_glb": [Vector3(0.05, 1.46, 0.56), Vector3(-0.03, 1.47, 0.14), 1.0]} # dragon_glb: caballero (knight_rig.gd)


## Cuelga el arco de Hand.L y lo apunta en el estado del rig `key` (s.bow). Devuelve el nodo o null.
static func attach(cv: Node3D, key := "orc_glb") -> Node3D:
	var s: Dictionary = cv.get_meta(key)
	var sk: Skeleton3D = cv.find_child("Skeleton3D", true, false)
	s.skel = sk
	var hl := sk.find_bone("Hand.L")
	var hr := sk.find_bone("Hand.R")
	if hl < 0 or hr < 0:
		return null
	# el puño cerrado medido en la mano derecha (OrcRig.GRIP_*), reflejado a la izquierda
	var fist_r: Transform3D = sk.get_bone_global_rest(hr) * Transform3D(OrcRig.GRIP_BASIS, OrcRig.GRIP_C)
	var m := Basis.from_scale(Vector3(-1, 1, 1))
	var rest := sk.get_bone_global_rest(hl)
	var at := m * fist_r.origin
	var up := (m * fist_r.basis.y).normalized() # eje de la empuñadura, del meñique al índice
	var size := 1.0
	if OTHER.has(key): # con dedos: el puño se mide entre el índice y el meñique
		var i1 := sk.get_bone_global_rest(sk.find_bone("Index1.L")).origin
		var p1 := sk.get_bone_global_rest(sk.find_bone("Pinky1.L")).origin
		at = (i1 + p1) * 0.5 + Vector3(-0.015, 0.0, 0.0)
		up = (i1 - p1).normalized()
		size = OTHER[key][2]
	var fwd := rest.basis.y.slide(up).normalized() # dorso del arco: hacia los nudillos
	var grip := rest.affine_inverse() * Transform3D(Basis(up.cross(fwd), up, fwd) * Basis.from_scale(Vector3.ONE * size), at)
	var ba := BoneAttachment3D.new()
	ba.name = "Hand_L"
	ba.bone_name = "Hand.L"
	sk.add_child(ba)
	var bow := Node3D.new()
	bow.name = "Bow"
	bow.transform = grip
	ba.add_child(bow)
	var wood := _mat(Color("#4a2c17"), 0.6)
	var leather := _mat(Color("#241812"), 0.9)
	var cord := _mat(Color("#d8cfb4"), 0.8)
	for sy in [1.0, -1.0]:
		var prev := Vector3.ZERO
		for i in 9:
			var p: Vector3 = (LIMB[0] as Vector3).bezier_interpolate(LIMB[1], LIMB[2], LIMB[3], i / 8.0)
			p.y *= sy
			if i > 0:
				var d := (p - prev).normalized() * 0.008 # se solapan: sin rendijas en la curva
				_rod(bow, prev - d, p + d, lerpf(0.022, 0.009, i / 8.0), wood)
			prev = p
	_rod(bow, Vector3(0, -0.075, 0), Vector3(0, 0.075, 0), 0.027, leather)
	var strings := []
	for sy in [1.0, -1.0]:
		strings.append(_rod(bow, Vector3(0, sy * HALF, STRING_Z), Vector3(0, 0, STRING_Z), 0.0035, cord))
	var arrow := Node3D.new()
	arrow.name = "Flecha"
	arrow.visible = false
	bow.add_child(arrow)
	_rod(arrow, Vector3.ZERO, Vector3(0, 0, 0.62), 0.007, wood)
	_rod(arrow, Vector3(0, 0, 0.62), Vector3(0, 0, 0.70), 0.018, _mat(Color("#8a8a90"), 0.35), 0.001)
	for a in [Vector3(0.045, 0, 0), Vector3(0, 0.045, 0)]:
		_rod(arrow, Vector3(0, 0, 0.03) - a * 0.5, Vector3(0, 0, 0.11) - a * 0.5, 0.002, _mat(Color("#7a1c14"), 0.9), 0.02)
	cv.set_meta("bow_rig", key)
	s.bow = {"size": size, "at": OTHER[key][0] if OTHER.has(key) else BOW_AT, "draw": OTHER[key][1] if OTHER.has(key) else DRAW_AT, "node": bow, "grip": grip, "strings": strings, "arrow": arrow, "k": 0.0}
	return bow


## Cada fotograma, después del clip: sube el arco si apunta y lleva la cuerda a la mano.
static func pose(cv: Node3D, o: Dictionary, dt: float) -> void:
	var s: Dictionary = cv.get_meta(String(cv.get_meta("bow_rig")))
	var b: Dictionary = s.bow
	var aim: bool = bool(o.get("aim", false)) or float(o.get("sw", 0.0)) > 0.0 or int(o.get("pose", 0)) == 2
	b.k = move_toward(float(b.k), 1.0 if aim and not s.dead and (b.node as Node3D).visible else 0.0, dt * RAISE)
	var k := smoothstep(0.0, 1.0, float(b.k))
	var nock := Vector3(0, 0, STRING_Z)
	(b.arrow as Node3D).visible = k > 0.7
	if k > 0.0:
		var sk: Skeleton3D = s.skel
		_turn(sk, "Chest", Basis(Vector3.UP, TWIST * k))
		_turn(sk, "Head", Basis(Vector3.UP, -TWIST * k))
		# la mano del arco: empuñadura vertical y dorso al frente
		var grip: Transform3D = b.grip
		var want := Transform3D(Basis(Vector3.RIGHT, Vector3.UP, Vector3.BACK) * Basis.from_scale(Vector3.ONE * float(b.size)), b.at)
		var hand: Transform3D = want * grip.affine_inverse()
		var ua := sk.find_bone("UpperArm.L")
		var was := sk.get_bone_global_pose(ua).basis.orthonormalized()
		_arm(sk, "L", hand.origin, Vector3(0.8, -1.0, 0.0), k)
		var turned := (sk.get_bone_global_pose(ua).basis.orthonormalized() * was.inverse()).get_rotation_quaternion()
		for f in ["Pauldron.L", "UpperArmTwist.L"]: # las piezas del hombro que no cuelgan del brazo le siguen
			var fi := sk.find_bone(f)
			if fi >= 0 and sk.get_bone_parent(fi) != ua:
				_turn(sk, f, Basis(Quaternion.IDENTITY.slerp(turned, 0.85)))
		_hand(sk, "L", hand.basis, k)
		_arm(sk, "R", (b.draw as Vector3) + Vector3(-0.03, 0.0, -0.05), Vector3(-1.0, 0.15, -0.6), k)
		var hr := sk.find_bone("Hand.R")
		var hl := sk.find_bone("Hand.L")
		var fist: Vector3 = sk.get_bone_global_pose(hr) * OrcRig.GRIP_C if cv.has_meta("orc_glb") else sk.get_bone_global_pose(sk.find_bone("Middle1.R")).origin
		var local: Vector3 = (sk.get_bone_global_pose(hl) * grip).affine_inverse() * fist
		nock = nock.lerp(local, k)
		var arrow: Node3D = b.arrow
		arrow.transform = Transform3D(_along(Vector3(0, 0.03, 0.0) - nock, Vector3.BACK), nock)
	var i := 0
	for sy in [1.0, -1.0]:
		_stretch(b.strings[i], Vector3(0, sy * HALF, STRING_Z), nock)
		i += 1


static func _turn(sk: Skeleton3D, bone: String, q: Basis) -> void:
	var i := sk.find_bone(bone)
	var g := sk.get_bone_global_pose(i).basis.orthonormalized()
	var par := sk.get_bone_global_pose(sk.get_bone_parent(i)).basis.orthonormalized()
	sk.set_bone_pose_rotation(i, (par.inverse() * q * g).get_rotation_quaternion())


## IK de dos huesos: lleva la muñeca hacia `at` con el codo hacia `pole`, mezclado con el clip según k.
static func _arm(sk: Skeleton3D, side: String, at: Vector3, pole: Vector3, k: float) -> void:
	var u := sk.find_bone("UpperArm." + side)
	var f := sk.find_bone("Forearm." + side)
	var h := sk.find_bone("Hand." + side)
	var a := sk.get_bone_global_pose(u).origin
	var l1 := a.distance_to(sk.get_bone_global_pose(f).origin)
	var l2 := sk.get_bone_global_pose(f).origin.distance_to(sk.get_bone_global_pose(h).origin)
	var to := at - a
	var d := clampf(to.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
	var dir := to.normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var elbow := a + dir * x + pole.slide(dir).normalized() * sqrt(maxf(0.0, l1 * l1 - x * x))
	_point(sk, u, f, elbow, k)
	_point(sk, f, h, a + dir * d, k)


## Gira `bone` para que su hijo `child` quede en dirección a `at`.
static func _point(sk: Skeleton3D, bone: int, child: int, at: Vector3, k: float) -> void:
	var g := sk.get_bone_global_pose(bone)
	var from := (sk.get_bone_global_pose(child).origin - g.origin).normalized()
	var q := Basis(Quaternion(from, (at - g.origin).normalized()))
	var par := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.orthonormalized()
	var now := sk.get_bone_pose_rotation(bone)
	var want := (par.inverse() * q * g.basis.orthonormalized()).get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone, now.slerp(want, k))


static func _hand(sk: Skeleton3D, side: String, basis: Basis, k: float) -> void:
	var i := sk.find_bone("Hand." + side)
	var par := sk.get_bone_global_pose(sk.get_bone_parent(i)).basis.orthonormalized()
	var want := (par.inverse() * basis.orthonormalized()).get_rotation_quaternion()
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(want, k))


static func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static func _along(dir: Vector3, fallback: Vector3) -> Basis:
	var z := dir.normalized() if dir.length() > 0.001 else fallback
	var x := Vector3.UP.cross(z).normalized()
	return Basis(x, z.cross(x), z)


## Varilla entre dos puntos (r1 < 0: mismo radio en los dos extremos).
static func _rod(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material, r1 := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = r
	mesh.top_radius = r if r1 < 0.0 else r1
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	parent.add_child(mi)
	_stretch(mi, a, b)
	return mi


static func _stretch(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var q := Quaternion(Vector3.UP, d.normalized()) if d.length() > 0.001 else Quaternion.IDENTITY
	mi.transform = Transform3D(Basis(q) * Basis.from_scale(Vector3(1, maxf(0.001, d.length()), 1)), (a + b) * 0.5)
