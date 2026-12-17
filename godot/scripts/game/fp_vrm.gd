## Primera persona del héroe anime (VRM): sus brazos y manos reales (fp_arms.gd), la mano derecha donde manda
## fp_hand.gd y el arma enganchada al hueso de esa mano. En el VRM, el lado "derecho" del personaje son los huesos
## "Left…" (hero_vrm.gd). Se llama al final de hero_visual.gd anim, cuando ya están puestos los clips.
extends RefCounted

const HeroModel := preload("res://scripts/game/hero_model.gd")
## Ejes del arma en el hueso de la mano del VRM (pose en T: los dedos van a +x, la palma mira abajo).

## Agarre, medido de los huesos de la mano (en su espacio, en reposo): eje de la empuñadura (de meñique a índice, la hoja
## sale por el lado del índice y el pulgar), dirección de los dedos abiertos y centro del puño.
var BLADE_L := Vector3(0, 0, 1)
var KNUCKLE_L := Vector3(-1, 0, 0)
var GRIP_C := Vector3(-0.05, -0.015, 0.0)
var PALM_L := Vector3(0, 0, 1)

## la mano del héroe se lleva algo hacia el centro y se acerca: así el antebrazo cruza en diagonal y se ve la mano
const HAND_OFF := Vector3(-0.10, -0.03, 0.04)

var _arms
var _hand
var _sk: Skeleton3D
var _att: BoneAttachment3D
var _wp: Node3D
var _key := "-"
var _grip_y := 0.0 # medio de la empuñadura del arma en la mano, en su espacio
var _on := false


func _setup(hm) -> bool:
	if _arms != null:
		return true
	if hm.vrm == null or hm.vrm.sk == null:
		return false
	_sk = hm.vrm.sk
	_arms = load("res://scripts/game/fp_arms.gd").new()
	_arms.setup(hm.vrm.root, _sk, ["RightShoulder"], ["Face", "Hair"])
	_hand = load("res://scripts/game/fp_hand.gd").new()
	_att = BoneAttachment3D.new()
	_att.name = "FPMano"
	_sk.add_child(_att)
	_att.bone_name = "RightHand"
	_measure()
	return true


func _measure() -> void:
	var h := _sk.find_bone("RightHand")
	var ix := _sk.find_bone("RightIndexProximal")
	var li := _sk.find_bone("RightLittleProximal")
	var mi := _sk.find_bone("RightMiddleProximal")
	if h < 0 or ix < 0 or li < 0 or mi < 0:
		return
	var inv := _sk.get_bone_global_rest(h).affine_inverse()
	var pi: Vector3 = inv * _sk.get_bone_global_rest(ix).origin
	var pl: Vector3 = inv * _sk.get_bone_global_rest(li).origin
	var pm: Vector3 = inv * _sk.get_bone_global_rest(mi).origin
	BLADE_L = (pi - pl).normalized()
	KNUCKLE_L = (pm - BLADE_L * pm.dot(BLADE_L)).normalized()
	PALM_L = (inv.basis * Vector3(0, -1, 0)).normalized() # en la pose en T la palma mira hacia abajo
	PALM_L = (PALM_L - BLADE_L * PALM_L.dot(BLADE_L) - KNUCKLE_L * PALM_L.dot(KNUCKLE_L)).normalized()
	GRIP_C = (pi + pl) * 0.5 + PALM_L * 0.012


func set_active(hm, on: bool) -> void:
	if not _setup(hm):
		return
	if on != _on:
		_on = on
		_arms.apply(on)
		if not on and _wp != null:
			_wp.visible = false


func update(hv, P, dt: float) -> void:
	var hm = hv.model
	if not _on or not _setup(hm):
		return
	if Engine.get_process_frames() % 20 == 0:
		_arms.refresh()
	# el arma de la mano (cuelga del pivote del brazo, que no va a la mano colocada): se dibuja la del hueso
	for n in [hm.w_hand, hm.w_hand_l, hm.s_hand, hm.w_back, hm.s_back]: # y las de la espalda, que pasarían ante la cámara
		if n != null:
			n.visible = false
	_weapon(hm, P)
	_hand.update(P, dt)
	var ub := _sk.find_bone("RightUpperArm")
	var fb := _sk.find_bone("RightLowerArm")
	var hb := _sk.find_bone("RightHand")
	var eb: Basis = _hand.eye_basis(P)
	var eye: Vector3 = _hand.eye_pos(P)
	var tw: Vector3 = eye + eb * (_hand.pos + HAND_OFF)
	var to_skel := _sk.global_transform.affine_inverse()
	var sb: Basis = to_skel.basis
	var ts: Vector3 = to_skel * tw
	var blade_s: Vector3 = (sb * (eb * _hand.blade)).normalized()
	# primero el brazo (el codo abajo y afuera), luego la mano con los dedos a lo largo del antebrazo
	var el: Vector3 = _arms.reach(_sk, ub, fb, hb, ts, Basis.IDENTITY, sb * (eb * Vector3(0.6, -1.0, 0.5)))
	var fdir := (ts - el).normalized()
	_arms.set_hand(_sk, hb, _arms.hand_basis(BLADE_L, KNUCKLE_L, blade_s, _hand.roll, fdir))
	_curl()
	_grip_to_fist(hb)
	if _wp != null:
		_wp.visible = true


func _weapon(hm, P) -> void:
	var arma := String(P.eq.arma) if P.eq.get("arma") != null else ""
	var staff := String(P.eq.baculo) if P.eq.get("baculo") != null else ""
	var use_staff: bool = String(P.hand) == "baculo" and staff != ""
	var id := staff if use_staff else arma
	if id == _key:
		return
	_key = id
	if _wp != null:
		_wp.queue_free()
		_wp = null
	if id == "":
		return
	_wp = HeroModel.w_mesh(id)
	var x := (KNUCKLE_L - BLADE_L * KNUCKLE_L.dot(BLADE_L)).normalized()
	_wp.transform = Transform3D(Basis(x, BLADE_L, x.cross(BLADE_L)).scaled_local(Vector3.ONE * 0.78 / hm.vrm.vs), GRIP_C)
	for mi in _wp.find_children("*", "GeometryInstance3D", true, false):
		mi.set_meta("no_outline", true)
	_att.add_child(_wp)
	_grip_y = _handle_y()


## Puño cerrado sobre la empuñadura: los cuatro dedos giran, hueso a hueso, sobre la línea de los nudillos hacia la palma
## (en espacio del esqueleto, así no importa cómo esté orientado cada hueso en reposo).
func _curl() -> void:
	var hb := _sk.find_bone("RightHand")
	var hg := _sk.get_bone_global_pose(hb)
	var axis := (hg.basis * BLADE_L).normalized()
	var palm := (hg.basis * PALM_L).normalized()
	for f in ["Index", "Middle", "Ring", "Little"]:
		var k := 1.0 if f != "Little" else 1.1
		for part in [["Proximal", 1.15], ["Intermediate", 1.45], ["Distal", 0.95]]:
			var b := _sk.find_bone("Right" + f + String(part[0]))
			if b < 0:
				continue
			var G := _sk.get_bone_global_pose(b)
			var PG := _sk.get_bone_global_pose(_sk.get_bone_parent(b))
			var tip := (G.basis * Vector3(0, 1, 0)).normalized() # el hueso apunta a +y
			var th := float(part[1]) * k
			if (Basis(axis, th) * tip).dot(palm) < (Basis(axis, -th) * tip).dot(palm):
				th = -th
			_sk.set_bone_pose_rotation(b, (PG.basis.orthonormalized().inverse() * (Basis(axis, th) * G.basis.orthonormalized())).get_rotation_quaternion())


## La empuñadura pasa por el centro de los dedos cerrados (sus articulaciones medias), no por un punto fijo.
func _grip_to_fist(hb: int) -> void:
	if _wp == null:
		return
	var inv := _sk.get_bone_global_pose(hb).affine_inverse()
	var c := Vector3.ZERO
	var n := 0
	for f in ["Index", "Middle", "Ring", "Little"]:
		var b := _sk.find_bone("Right" + f + "Intermediate")
		if b >= 0:
			c += inv * _sk.get_bone_global_pose(b).origin
			n += 1
	if n == 0:
		return
	c /= float(n)
	# el origen del arma está en la guarda: la empuñadura (del pomo a la guarda) es lo que se agarra, por su medio
	_wp.position = c + PALM_L * 0.006 - _wp.transform.basis * Vector3(0, _grip_y, 0)


## Altura, en el espacio del arma, del medio de su empuñadura (la mitad entre la guarda, en 0, y el pomo, lo más bajo).
func _handle_y() -> float:
	var low := 0.0
	for mi in _wp.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var t := Transform3D.IDENTITY
		var n: Node = m
		while n != null and n != _wp:
			if n is Node3D:
				t = (n as Node3D).transform * t
			n = n.get_parent()
		var bb: AABB = t * m.get_aabb()
		low = minf(low, bb.position.y)
	return low * 0.5
