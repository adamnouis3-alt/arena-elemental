## Movimiento secundario del vuelo del dragón y del wyvern (se aplica sobre los clips fly/glide ya animados).
## La cola late en ola y se descuelga al girar y al subir, el cuello y la cabeza compensan el cabeceo y el alabeo del
## cuerpo (la cabeza mira hacia donde va, como en un ave), y las alas se flexionan con la carga de sustentación.
## Todo con muelles de retardo: nada responde en seco. Las direcciones salen de la propia geometría del esqueleto.
extends SkeletonModifier3D

const KEEP_MS := 300
const TAIL := ["tail_01", "tail_02", "tail_03", "tail_04", "tail_05", "tail_06", "tail_07", "tail_08", "tail_09", "tail_10"]
const NECK := ["neck_01", "neck_02", "neck_03", "head"]

var model: Node3D
var fly: Animation # clip "fly": mientras escupe, las alas siguen batiendo con él (el clip de aliento las congela)
var stamp := 0
var amount := 0.0 # 0..1 cuánto se aplica (en vuelo 1; en tierra 0)
var _amt := 0.0
var _turn := 0.0 # velocidad de giro suavizada (rad/s, + = a la izquierda)
var _lift := 0.0 # subida suavizada (m/s)
var _pitch := 0.0
var _bank := 0.0
var _speed := 0.0
var _clock := 0.0
var _tail_lag := 0.0
var _tail_vel := 0.0
var _axes: Dictionary = {}
var _wing_tracks: Array = [] # [hueso, pista de rotación]
var _wing_w := 0.0 # peso de la mezcla hacia el batido propio (0 = clip, 1 = batido del layer)
var _wing_on := false
var _keep_tail := false
var _tail_w := 0.0 # peso propio de la cola: el coletazo la suelta y la recoge con fundido (antes saltaba de golpe)
var _wing_rate := 1.0
var _wing_t := 0.0


## dragon_rig.gd / storm_wyvern_rig.gd, cada fotograma de animación.
func drive(on: bool, turn: float, climb: float, sp: float, pitch: float, bank: float, dt: float) -> void:
	var k := 1.0 - exp(-4.0 * dt)
	_amt = move_toward(_amt, 1.0 if on else 0.0, dt * 2.0)
	_turn = lerpf(_turn, turn, k)
	_lift = lerpf(_lift, climb, k)
	_speed = lerpf(_speed, sp, k)
	_pitch = pitch
	_bank = bank
	_clock += dt * (0.8 + minf(_speed, 24.0) * 0.07)
	# muelle de la cola: persigue al giro con retardo y rebota un poco
	var target := -_turn
	_tail_vel += ((target - _tail_lag) * 18.0 - _tail_vel * 5.0) * dt
	_tail_lag += _tail_vel * dt
	stamp = Time.get_ticks_msec()


## El clip de aliento aéreo deja alas, cola y patas quietas (se queda sostenido entre dos tiempos): mientras dura, las alas
## baten con el ciclo "fly" a su propio ritmo y la mezcla entra y sale suave.
func drive_wings(on: bool, rate: float, dt: float, sync := -1.0, keep_tail := false) -> void:
	_keep_tail = keep_tail
	if sync >= 0.0 and fly != null:
		_wing_t = fposmod(sync, fly.length) # enlaza con la fase del clip de vuelo: sin salto al empezar la acción
	_wing_on = on
	_wing_rate = rate
	_wing_w = move_toward(_wing_w, 1.0 if on else 0.0, dt / 0.22)
	_tail_w = move_toward(_tail_w, 1.0 if on and not keep_tail else 0.0, dt / 0.22)
	if _wing_w > 0.0 and fly != null:
		_wing_t = fposmod(_wing_t + dt * rate, fly.length)


func _flap_wings(sk: Skeleton3D) -> void:
	if fly == null or _wing_w <= 0.001:
		return
	if _wing_tracks.is_empty():
		for tr in fly.get_track_count():
			if fly.track_get_type(tr) != Animation.TYPE_ROTATION_3D:
				continue
			var path := fly.track_get_path(tr)
			var bone := String(path.get_subname(0)) if path.get_subname_count() > 0 else ""
			if bone.begins_with("wing_") or bone.begins_with("tail_") or bone.begins_with("front_") or bone.begins_with("hind_"):
				var bi := sk.find_bone(bone)
				if bi >= 0:
					_wing_tracks.append([bi, tr])
	for e in _wing_tracks:
		var b: int = e[0]
		var wt := _tail_w if String(sk.get_bone_name(b)).begins_with("tail_") else _wing_w
		if wt <= 0.001:
			continue
		var q: Quaternion = fly.rotation_track_interpolate(e[1], _wing_t)
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(q, wt))


var _dt := 1.0 / 60.0
func _process_modification_with_delta(delta: float) -> void: # delta del esqueleto (también con Skeleton3D.advance a mano)
	_dt = delta
	var sk := get_skeleton()
	if sk == null or model == null or not sk.is_inside_tree():
		return
	if Time.get_ticks_msec() - stamp > KEEP_MS:
		_prev_raw.clear() # sin datos recientes: no arrastra el estado viejo
		return
	_layers(sk)
	_inertia(sk)


## Inercialización: cualquier salto de pose de un hueso entre dos fotogramas (cambio de clip, salto de tiempo al
## empezar un ataque, fin de una acción) se convierte en una transición suave en vez de un tirón. Al detectar el salto
## se guarda la diferencia con lo que se veía y se hace decaer en ~0,15 s.
const POP := 0.26 # rad en un solo fotograma: más que eso es un salto, no movimiento
const DECAY := 11.0 # 1/s
var _prev_raw: Array = []
var _prev_out: Array = []
var _off: Array = []
var _prev_rawp: Array = []
var _prev_outp: Array = []
var _offp: Array = []
const POP_POS := 0.12 # unidades del esqueleto en un fotograma (el vaivén de la cadera entre clips de tierra y vuelo)


func _inertia(sk: Skeleton3D) -> void:
	var n := sk.get_bone_count()
	var dt := clampf(_dt, 0.0, 0.1)
	if _prev_raw.size() != n:
		_prev_raw.resize(n)
		_prev_out.resize(n)
		_off.resize(n)
		_prev_rawp.resize(n)
		_prev_outp.resize(n)
		_offp.resize(n)
		for i in n:
			_prev_raw[i] = sk.get_bone_pose_rotation(i)
			_prev_out[i] = _prev_raw[i]
			_off[i] = Quaternion.IDENTITY
			_prev_rawp[i] = sk.get_bone_pose_position(i)
			_prev_outp[i] = _prev_rawp[i]
			_offp[i] = Vector3.ZERO
		return
	var k := 1.0 - exp(-DECAY * dt)
	for i in n:
		var raw := sk.get_bone_pose_rotation(i)
		if raw.angle_to(_prev_raw[i]) > POP:
			_off[i] = (_prev_out[i] as Quaternion) * raw.inverse() # lo que se veía, como punto de partida
		var off: Quaternion = _off[i]
		var out := off * raw
		if off != Quaternion.IDENTITY:
			sk.set_bone_pose_rotation(i, out)
			_off[i] = off.slerp(Quaternion.IDENTITY, k)
		_prev_raw[i] = raw
		_prev_out[i] = out
		# lo mismo con la posición (la cadera y la raíz traen posiciones en el clip)
		var rp := sk.get_bone_pose_position(i)
		if rp.distance_to(_prev_rawp[i]) > POP_POS:
			_offp[i] = (_prev_outp[i] as Vector3) - rp
		var offp: Vector3 = _offp[i]
		var outp := rp + offp
		if offp != Vector3.ZERO:
			sk.set_bone_pose_position(i, outp)
			_offp[i] = offp * (1.0 - k)
			if (_offp[i] as Vector3).length() < 0.0005:
				_offp[i] = Vector3.ZERO
		_prev_rawp[i] = rp
		_prev_outp[i] = outp


func _layers(sk: Skeleton3D) -> void:
	if _amt < 0.01:
		_flap_wings(sk)
		return
	if _axes.is_empty():
		var hips := sk.find_bone("hips")
		var head := sk.find_bone("head")
		if hips < 0 or head < 0:
			return
		var to_sk := sk.global_transform.basis.orthonormalized().inverse() * model.global_transform.basis.orthonormalized()
		var up := (to_sk * Vector3.UP).normalized()
		var fwd := sk.get_bone_global_rest(head).origin - sk.get_bone_global_rest(hips).origin
		fwd = (fwd - up * fwd.dot(up)).normalized()
		_axes = {"up": up, "fwd": fwd, "side": up.cross(fwd).normalized()}
	_flap_wings(sk)
	var up: Vector3 = _axes.up
	var fwd: Vector3 = _axes.fwd
	var side: Vector3 = _axes.side
	var a := _amt
	var fast := clampf(_speed / 14.0, 0.0, 1.0)
	# ---- cola: ola que viaja hacia la punta + latigazo contra el giro + se descuelga al subir
	var n := TAIL.size()
	for i in n:
		var b := sk.find_bone(TAIL[i])
		if b < 0:
			continue
		var u := float(i) / float(n)
		var wave := sin(_clock * 3.2 - u * 3.4) * 0.075 * (0.4 + u) * (0.35 + 0.65 * fast)
		var swing := clampf(_tail_lag * 0.16, -0.26, 0.26) * (0.25 + u)
		_rot(sk, b, up, (wave + swing) * a * 0.55)
		var droop := clampf(_lift * 0.012, -0.07, 0.07) * (0.3 + u) # sube: la cola cuelga; baja: se levanta
		_rot(sk, b, side, droop * a)
	# ---- cuello y cabeza: compensan el cabeceo del cuerpo y miran hacia donde giran
	var lead := clampf(_turn * 0.22, -0.28, 0.28)
	for i in NECK.size():
		var b := sk.find_bone(NECK[i])
		if b < 0:
			continue
		var w := 0.34 if i < 3 else 0.22
		_rot(sk, b, side, -_pitch * w * a)
		_rot(sk, b, fwd, -_bank * w * 0.8 * a)
		_rot(sk, b, up, lead * (0.3 if i < 3 else 0.55) * a)
	# ---- patas: cuelgan con inercia (se echan atrás al acelerar, adelante al frenar, se pliegan al subir) y respiran
	var tuck := clampf(_lift * 0.02, -0.15, 0.2)
	var sway := sin(_clock * 2.1) * 0.05 * (0.4 + 0.6 * fast)
	var trail := clampf(_speed * 0.012, 0.0, 0.2) # a más velocidad, más atrás
	for leg in _legs(sk):
		var lb: int = leg[0]
		var k2: float = leg[1]
		_rot(sk, lb, side, (trail + tuck + sway * (1.0 if leg[2] else -1.0)) * k2 * a)
	# ---- alas: flexión suave con la carga (subiendo se doblan hacia arriba, picando se recogen)
	for s_name in ["l", "r"]:
		var sgn := 1.0 if s_name == "l" else -1.0
		var lower := sk.find_bone("wing_%s_lower" % s_name)
		var hand := sk.find_bone("wing_%s_hand" % s_name)
		var load := clampf(_lift * 0.018, -0.12, 0.12)
		if lower >= 0:
			_rot(sk, lower, fwd, sgn * load * a)
		if hand >= 0:
			_rot(sk, hand, fwd, sgn * load * 1.4 * a)


## Rota el hueso `b` un ángulo alrededor de un eje del espacio del esqueleto, sin mover su posición.
static func _rot(sk: Skeleton3D, b: int, axis: Vector3, angle: float) -> void:
	if absf(angle) < 0.0001:
		return
	var g := sk.get_bone_global_pose(b)
	var p := sk.get_bone_parent(b)
	var pb := sk.get_bone_global_pose(p).basis if p >= 0 else Basis.IDENTITY
	var nb := Basis(axis, angle) * g.basis
	sk.set_bone_pose_rotation(b, (pb.inverse() * nb).orthonormalized().get_rotation_quaternion())


## [hueso, peso, lado izquierdo] de los muslos y las espinillas de ambos esqueletos (dragón: hind_/front_; wyvern: leg_).
var _leg_cache: Array = []
func _legs(sk: Skeleton3D) -> Array:
	if not _leg_cache.is_empty():
		return _leg_cache
	for n in ["hind_l_upper", "hind_l_lower", "hind_r_upper", "hind_r_lower", "leg_l_thigh", "leg_l_shin", "leg_r_thigh", "leg_r_shin",
			"front_l_upper", "front_r_upper"]:
		var b := sk.find_bone(n)
		if b >= 0:
			var upper: bool = n.ends_with("upper") or n.ends_with("thigh")
			_leg_cache.append([b, (1.0 if upper else 0.7) * (0.6 if n.begins_with("front") else 1.0), n.contains("_l_")])
	if _leg_cache.is_empty():
		_leg_cache.append([0, 0.0, true])
	return _leg_cache
