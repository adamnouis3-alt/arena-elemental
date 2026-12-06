## Proporciones de los jefes alados sobre su esqueleto (petición del usuario), aplicadas después de la
## animación en cada fotograma (SkeletonModifier3D: el esqueleto recupera la pose original después).
##  - thick[bone]: escala propia del hueso que NO heredan sus hijos (cuerpo, cuello y patas más gruesos sin
##    agrandar las alas que cuelgan del pecho);
##  - grow[bone]: escala que sí heredan los hijos (alas más largas del wyvern);
##  - wing_amp: amplía el giro de los huesos del ala respecto al reposo (aleteo más amplio);
##  - jaw: radianes extra de apertura de la mandíbula (aliento de fuego).
extends SkeletonModifier3D

var thick := {} # nombre de hueso -> Vector3
var grow := {} # nombre de hueso -> Vector3
var wing_amp := 1.0
var jaw := 0.0
var neck_lift := 0.0 # rad: alza el cuello (aviso del aliento) / lo baja (negativo)
var _ids_thick := {}
var _ids_grow := {}
var _wing_ids: Array[int] = []
var _jaw_id := -1
var _neck_ids: Array[int] = []
var _bound: Skeleton3D


func _bind(sk: Skeleton3D) -> void:
	_bound = sk
	_ids_thick.clear()
	_ids_grow.clear()
	_wing_ids.clear()
	_neck_ids.clear()
	for k in thick:
		var i := sk.find_bone(k)
		if i >= 0:
			_ids_thick[i] = thick[k]
	for k in grow:
		var i := sk.find_bone(k)
		if i >= 0:
			_ids_grow[i] = grow[k]
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n.begins_with("Wing.Arm") or n.begins_with("Wing.Fore"):
			_wing_ids.append(i)
	_jaw_id = sk.find_bone("Jaw")
	for n in ["Neck.Base", "Neck.Upper"]:
		var i := sk.find_bone(n)
		if i >= 0:
			_neck_ids.append(i)


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if sk != _bound:
		_bind(sk)
	for i in sk.get_bone_count():
		var pose := sk.get_bone_pose(i)
		var changed := false
		if wing_amp != 1.0 and _wing_ids.has(i):
			var rest := sk.get_bone_rest(i).basis.get_rotation_quaternion()
			var cur := pose.basis.get_rotation_quaternion()
			var dq := rest.inverse() * cur
			var ang := dq.get_angle()
			if ang > 1e-4:
				var sc := pose.basis.get_scale()
				var q := rest * Quaternion(dq.get_axis().normalized(), ang * wing_amp)
				pose.basis = Basis(q) * Basis.from_scale(sc)
				changed = true
		if i == _jaw_id and jaw != 0.0:
			pose.basis = pose.basis * Basis(Vector3.RIGHT, jaw)
			changed = true
		if neck_lift != 0.0 and _neck_ids.has(i):
			pose.basis = pose.basis * Basis(Vector3.RIGHT, neck_lift)
			changed = true
		var p := sk.get_bone_parent(i)
		if p >= 0 and _ids_thick.has(p): # el hijo no hereda el grosor del padre
			var inv: Vector3 = Vector3.ONE / (_ids_thick[p] as Vector3)
			pose = Transform3D(Basis.from_scale(inv), Vector3.ZERO) * pose
			changed = true
		if _ids_grow.has(i):
			pose.basis = pose.basis * Basis.from_scale(_ids_grow[i])
			changed = true
		if _ids_thick.has(i):
			pose.basis = pose.basis * Basis.from_scale(_ids_thick[i])
			changed = true
		if changed:
			sk.set_bone_pose(i, pose)
