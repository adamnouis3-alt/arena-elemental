## Razas neutrales tranquilas (neutrals.gd): arma envainada y cabeceo de saludo, sobre los rigs y cuerpos que ya hay.
## Lee los bits de o.af que pone Neutrals.flags: CALM (neutral y sin enfado) y NOD (pasas cerca). Sin clips nuevos:
##  - cabeceo: el hueso `Head` (rigs) o el nodo `head` (cuerpos de primitivas) bajan y suben un momento;
##  - arma: la del enano y la de los cuerpos de primitivas pasa de la mano a la cadera mientras están tranquilos y
##    vuelve a la mano al enfadarse; el elfo la lleva en la vaina por su propio rig (elf_rig.gd, clip draw).
## El caballero (arma y escudo dentro de la malla) solo cabecea. Se llama desde creature_visual.gd tras animar el cuerpo.
extends RefCounted

const CALM := 1 << 20
const NOD := 1 << 21
const NOD_T := 1.3
const NOD_PITCH := 0.32 # rad (~18°)
const HIP := Vector3(0.20, -0.02, 0.04) # cadera derecha, en fracción de la altura de la cadera


static func apply(cv: Node3D, o: Dictionary, dt: float) -> void:
	var af := int(o.get("af", 0))
	var calm := (af & CALM) != 0
	var st: Dictionary = cv.get_meta("calm_st") if cv.has_meta("calm_st") else {"nod": -1.0, "was": false, "sk": null, "init": false, "wn": null, "out": false}
	cv.set_meta("calm_st", st)
	if not bool(st.init):
		st.init = true
		var sk := cv.find_child("Skeleton3D", true, false) as Skeleton3D
		st.sk = sk
		st.hb = sk.find_bone("Head") if sk != null else -1
		st.hips = sk.find_bone("Hips") if sk != null else -1
		var ex: Dictionary = cv.get_meta("mm_extra", {})
		if cv.has_meta("dwarf_glb"):
			st.wn = cv.get_meta("dwarf_glb").get("sword")
		elif sk == null and ex.has("aR"):
			st.wn = cv.find_child("Weapon", true, false)
		st.head = ex.get("head")
		if st.wn is Node3D:
			st.par = (st.wn as Node3D).get_parent()
			st.xf = (st.wn as Node3D).transform
	# cabeceo
	if (af & NOD) != 0:
		st.nod = 0.0 if float(st.nod) < 0.0 else float(st.nod) + dt
	elif float(st.nod) >= 0.0 and float(st.nod) < NOD_T:
		st.nod = float(st.nod) + dt
	else:
		st.nod = -1.0
	if float(st.nod) >= 0.0 and float(st.nod) < NOD_T:
		var pitch := sin(float(st.nod) / NOD_T * PI) * NOD_PITCH
		var sk2: Skeleton3D = st.sk
		if sk2 != null and int(st.hb) >= 0 and sk2.is_inside_tree():
			# giro en el espacio del esqueleto (eje X = derecha del modelo): no depende de cómo estén orientados los huesos
			var hb: int = st.hb
			var g := sk2.get_bone_global_pose(hb)
			var par := sk2.get_bone_parent(hb)
			var pg := sk2.get_bone_global_pose(par) if par >= 0 else Transform3D.IDENTITY
			var want := Transform3D(Basis(Vector3.RIGHT, pitch) * g.basis, g.origin)
			sk2.set_bone_pose_rotation(hb, (pg.affine_inverse() * want).basis.get_rotation_quaternion())
		elif st.head is Node3D:
			(st.head as Node3D).rotation.x += pitch
	# arma a la cadera / a la mano
	var wn = st.wn
	if wn is Node3D and is_instance_valid(wn):
		if calm:
			_hip(cv, st, wn)
		elif (wn as Node3D).get_parent() != st.par and is_instance_valid(st.par):
			_hand(st, wn)
	st.was = calm


static func sheathed(cv: Node3D) -> bool:
	var st = cv.get_meta("calm_st", {})
	var wn = st.get("wn")
	return wn is Node3D and is_instance_valid(wn) and (wn as Node3D).get_parent() != st.get("par")


static func _hand(st: Dictionary, wn: Node3D) -> void:
	wn.reparent(st.par, false)
	wn.transform = st.xf
	st.out = true


static func _hip(cv: Node3D, st: Dictionary, wn: Node3D) -> void:
	var sk: Skeleton3D = st.sk
	var sc := (st.xf as Transform3D).basis.get_scale()
	var y := Vector3(0.28, -1.0, 0.12).normalized() # la empuñadura arriba, la hoja hacia abajo y atrás
	var x := y.cross(Vector3.FORWARD).normalized()
	var b := Basis(x, y, x.cross(y).normalized()).scaled(sc)
	if sk != null and int(st.hips) >= 0:
		if wn.get_parent() != sk:
			wn.reparent(sk, false)
		var hg := sk.get_bone_global_pose(int(st.hips))
		var h := maxf(0.3, absf(hg.origin.y))
		wn.transform = Transform3D(b, hg.origin + Vector3(HIP.x * h, HIP.y * h, HIP.z * h))
	else:
		var torso = cv.get_meta("mm_extra", {}).get("torso")
		var par: Node3D = torso if torso is Node3D else cv
		if wn.get_parent() != par:
			wn.reparent(par, false)
		wn.transform = Transform3D(b, Vector3(0.22, -0.05, 0.05))
	st.out = false
