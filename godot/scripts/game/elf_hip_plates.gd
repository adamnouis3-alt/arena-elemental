## Las dos placas de cadera del elfo (los faldares laterales que cuelgan de la coraza del pecho).
## En el GLB iban pegadas a la cadera (`Hips`) y los huesos `Tas.L` / `Tas.R` no movían nada. Aquí:
##  - `rig` pasa los vértices de cada placa a su hueso con un reparto que crece hacia abajo: el borde de arriba sigue
##    sujeto a la coraza y el de abajo cuelga libre, como una bisagra;
##  - el modificador gira esos dos huesos sobre su bisagra con un muelle: cabeceo arriba/abajo (eje X) según el muslo,
##    inclinación hacia fuera muy pequeña y nunca hacia dentro. No se traslada el hueso, así que la placa no se estira.
##    Todo encima del clip, sin tocar las animaciones.
## Medidas en el espacio del esqueleto en reposo (metros, el elfo mira a +Z).
extends SkeletonModifier3D

const SIDES := {"L": 1.0, "R": -1.0}
const X_MIN := 0.12 # |x| de las placas (los muslos y la cintura quedan dentro)
const Y_TOP := 0.990 # por encima, solo cadera: la bisagra
const Y_FREE := 0.978 # por debajo, la placa entera (rígida: no se estira como plastilina)
const Y_MIN := 0.78
const Z_MAX := 0.12
const TORSO := ["Hips", "Spine", "Chest", "ChestPlate"] # huesos del tronco: su coraza va dura, no blanda
const HIP_Y := 1.10 # de aquí hacia abajo, la cadera es rígida (entre 1,10 y 1,22 queda el reparto original)
const CHEST_Y := 1.22 # por debajo, el reparto original (zona de la cintura)
const HARD := 5.0 # exponente que afila el reparto de pesos (más alto = más rígido)

# Movimiento: cada placa gira como una pieza de acero sobre su bisagra (origen del hueso, borde superior).
# Sin trasladar el hueso, así la malla no se estira.
const FREQ := 13.0 # rad/s del muelle
const DAMP := 0.5 # amortiguación relativa: <1 rebota un poco
const MAX_PITCH := 0.35 # rad: cabeceo arriba/abajo (eje X del modelo); positivo = el borde inferior sube
const ROLL_BASE := 0.03 # rad: siempre un poco hacia fuera, para no pisar el muslo
const ROLL_LEG := 0.05 # rad extra hacia fuera al adelantar el muslo
const MAX_ROLL := 0.10 # rad: la inclinación nunca pasa de aquí y nunca va hacia dentro

var _b := {} # lado -> [hueso placa, muslo, rodilla]
var _st := {} # lado -> PackedFloat64Array [cabeceo, v cabeceo, inclinación, v inclinación]
var _prev := Vector3.ZERO
var _vel := Vector3.ZERO
var _have := false


## Reparte los pesos de las placas entre `Hips` y el hueso de cada placa. Devuelve cuántos vértices tocó.
static func rig(mi: MeshInstance3D, skel: Skeleton3D) -> int:
	if mi == null or mi.mesh == null:
		return 0
	var bid := {}
	for s in SIDES:
		var b := skel.find_bone("Tas." + s)
		if b < 0:
			return 0
		bid[s] = b
	var ar := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var bn: PackedInt32Array = ar[Mesh.ARRAY_BONES]
	var wt: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]
	if v.is_empty() or bn.size() % v.size() != 0 or bn.size() == v.size():
		return 0
	var per := bn.size() / v.size()
	var changed := 0
	var hips := skel.find_bone("Hips")
	for i in v.size():
		var p := v[i]
		if absf(p.x) < X_MIN or p.y > Y_TOP or p.y < Y_MIN or p.z < -Z_MAX:
			continue
		var share := smoothstep(Y_TOP, Y_FREE, p.y)
		if share <= 0.01:
			continue
		var hw := 0.0 # solo lo que es de la cadera: la coraza del muslo se queda con el muslo
		for k in per:
			if bn[i * per + k] == hips:
				hw += wt[i * per + k]
		if hw < 0.7:
			continue
		var tb: int = bid["L" if p.x > 0.0 else "R"]
		var low := 0 # el hueco de menos peso
		for k in per:
			if wt[i * per + k] < wt[i * per + low]:
				low = k
		for k in per:
			wt[i * per + k] *= 1.0 - share
		bn[i * per + low] = tb
		wt[i * per + low] = share
		var sum := 0.0
		for k in per:
			sum += wt[i * per + k]
		for k in per:
			wt[i * per + k] /= maxf(sum, 0.0001)
		changed += 1
	var tor := {}
	for n in TORSO:
		var tb := skel.find_bone(n)
		if tb >= 0:
			tor[tb] = true
	var hard := 0
	for i in v.size(): # la cadera, el faldar de atrás y la parte baja de la espalda van enteros con la cadera: los muslos no los estiran
		if v[i].y > HIP_Y or v[i].y < Y_MIN:
			continue
		var hw := 0.0
		for k in per:
			if bn[i * per + k] == hips:
				hw += wt[i * per + k]
		if hw >= 0.45:
			for k in per:
				wt[i * per + k] = 0.0
			bn[i * per] = hips
			wt[i * per] = 1.0
			hard += 1
	for i in v.size(): # el peto y la espalda alta se mueven como una pieza; de la cintura para abajo no se toca
		if v[i].y < CHEST_Y:
			continue
		var only := true
		for k in per:
			if wt[i * per + k] > 0.001 and not tor.has(bn[i * per + k]):
				only = false
				break
		if not only:
			continue
		var sum := 0.0
		for k in per:
			wt[i * per + k] = pow(wt[i * per + k], HARD)
			sum += wt[i * per + k]
		for k in per:
			wt[i * per + k] /= maxf(sum, 1e-12)
		hard += 1
	if changed == 0 and hard == 0:
		return 0
	ar[Mesh.ARRAY_BONES] = bn
	ar[Mesh.ARRAY_WEIGHTS] = wt
	var old := mi.mesh
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
	am.surface_set_material(0, old.surface_get_material(0))
	mi.mesh = am
	return changed + hard


func _setup(sk: Skeleton3D) -> void:
	for s in SIDES:
		_b[s] = [sk.find_bone("Tas." + s), sk.find_bone("Thigh." + s), sk.find_bone("Shin." + s)]
		_st[s] = PackedFloat64Array([0.0, 0.0, 0.0, 0.0])


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or delta <= 0.0:
		return
	if _b.is_empty():
		_setup(sk)
	for s in SIDES:
		if int(_b[s][0]) < 0:
			return
	# velocidad del cuerpo en su propio sistema (adelante = +Z, derecha del elfo = -X)
	var gt := sk.global_transform
	if _have:
		_vel = _vel.lerp((gt.origin - _prev) / delta, 1.0 - exp(-14.0 * delta))
	_prev = gt.origin
	_have = true
	var lv := (gt.basis.orthonormalized().inverse() * _vel).limit_length(14.0)
	var steps := maxi(1, ceili(delta / 0.008))
	var h := delta / float(steps)
	for s in SIDES:
		var ids: Array = _b[s]
		var side: float = SIDES[s]
		var tg := sk.get_bone_global_pose(int(ids[1]))
		var kg := sk.get_bone_global_pose(int(ids[2]))
		var leg := kg.origin - tg.origin
		var fwd := atan2(leg.z, -leg.y) # + el muslo adelante, - atrás
		# objetivos: la placa sube (cabeceo +) cuando el muslo se adelanta; al subir el cuerpo se queda algo atrás
		var t_pitch := clampf(0.30 * clampf(fwd, -0.3, 1.0) - 0.01 * clampf(lv.y, -4.0, 4.0), -MAX_PITCH, MAX_PITCH)
		var t_roll := ROLL_BASE + ROLL_LEG * clampf(fwd, 0.0, 1.0) # magnitud hacia fuera, siempre positiva
		var q: PackedFloat64Array = _st[s]
		for n in steps:
			var acc_p := FREQ * FREQ * (t_pitch - q[0]) - 2.0 * DAMP * FREQ * q[1]
			q[1] += acc_p * h
			q[0] += q[1] * h
			var acc_r := FREQ * FREQ * (t_roll - q[2]) - 2.0 * DAMP * FREQ * q[3]
			q[3] += acc_r * h
			q[2] += q[3] * h
		# giro en el eje X del modelo (bisagra) y una inclinación hacia fuera limitada, sin mover el hueso
		var pitch := Basis(Vector3.RIGHT, clampf(q[0], -MAX_PITCH, MAX_PITCH))
		var roll := Basis(Vector3.BACK, side * clampf(q[2], 0.0, MAX_ROLL))
		var b := int(ids[0])
		var par := sk.get_bone_parent(b)
		var pg := sk.get_bone_global_pose(par).basis.orthonormalized() if par >= 0 else Basis.IDENTITY
		var turn := pg.inverse() * (roll * pitch) * pg # el giro, dicho en el sistema del padre
		# Godot aplica el pose sobre el reposo: final = rest * pose, así que pose = rest⁻¹ * turn * rest
		var rest := sk.get_bone_rest(b).basis.orthonormalized().get_rotation_quaternion()
		sk.set_bone_pose_rotation(b, rest.inverse() * turn.get_rotation_quaternion() * rest)
