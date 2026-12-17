## Animaciones de Blender sobre el héroe VRM del estilo anime (solo el personaje que las tiene: hero_vrm.gd CHARS).
## Datos: assets/heroe_catana/clips.json (artwork/personajes/scripts/exportar_clips_godot.py). Cada fotograma trae,
## por hueso humanoide, su giro global respecto al reposo (D) en ejes del modelo; la pose local es la misma
## fórmula que hero_vrm._rot con Δ = D(antepasado)⁻¹ · D(hueso).
## Solo es vista: no toca la simulación, la red ni las colisiones. Se pone encima de la pose de los pivotes
## (hero_vrm.pose) con fundido de entrada y salida:
##  · de Quaternius UAL 2 (CC0): tajos A / B según el lado, tajo C por arriba, embestida en el golpe potente y en la
##    estocada (con espada, katana u hoja élfica); salto (impulso y en el aire), caída al aterrizar, deslizarse;
##  · propias del personaje (si el archivo las trae, «completo»): reposo, andar y correr (al paso de la simulación,
##    sin patinar), agacharse quieto, guardia, desenvainar y envainar; con la espada en la mano o sin ella.
## El personaje completo lleva además la vaina en la cadera (vaina.glb) y la espada envainada dentro.
## Nada en primera persona, nadando, volando, trepando, montado, muerto, rodando ni en los movimientos de parkour:
## ahí sigue la pose de siempre. Se apaga con `-- clips=off` en la línea de órdenes.
extends RefCounted

const DEFAULT_PATH := "res://assets/heroe_catana/clips.json"
const SWORDS := ["espada", "katana", "elfica"]
const FADE := 0.12 # s de fundido
const FPS := 30.0
const WALK_RUN := 4.5 # m/s: de andar a correr
const SHEATH_RATE := 1.6 # desenvainar y envainar más rápidos que en Blender (el juego no espera)
const ARM_KEYS := ["Shoulder", "UpperArm", "LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little"]
## huesos que hero_vrm.pose ya coloca cada fotograma (el resto parte del reposo)
const PROC := ["Hips", "Neck", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot"]
const HAND_POS := Vector3(0, -0.34, 0.02) # hero_model w_hand.position
const LIFT := {"deslizar_inicio": 0.08, "deslizar": 0.09, "deslizar_fin": 0.08} # m: el maniquí mete los pies en el suelo
## clips en los que la catana no va rígida en la mano (sale o entra en la vaina): se usa su trayectoria
const DRAW_CLIPS := ["desenvainar", "envainar"]

static var _cache := {} # ruta -> datos {bones, hip_h, clips: {nombre: {q, hip, wq, wo, vq, vo}}, avance, en_vaina}

var path := DEFAULT_PATH
var vaina_path := ""
var _D := {}
var _full := false # animaciones propias del personaje (reposo, andar, correr...) y vaina
var _vrm # hero_vrm.gd
var _saya: Node3D = null
var _gi := PackedInt32Array() # hueso del clip -> índice en el esqueleto del juego (-1 si no está)
var _cp := PackedInt32Array() # hueso del clip -> antepasado más cercano que también está en el clip (-1: ninguno)
var _arm := [] # hueso del clip es del brazo
var _proc := [] # hueso del clip lo pone hero_vrm.pose
var _rest := [] # rotación local de reposo de cada hueso del clip
var _k := 1.0 # metros del clip -> unidades del esqueleto del juego
var _rh := -1 # RightHand en el clip
var _hj := -1 # Hips en el clip
var w := 0.0 # peso del clip
var cur := "" # clip que suena
var _f := 0.0
var _snap := {} # pose al cambiar de clip (fundido cruzado)
var _last := {} # última pose puesta por los clips (hueso -> rotación)
var _xf := 1.0
var _arms := true
var _sword := false
var _dirty := false
var _wdirty := false
var _lt := -1.0
var _air_t := -1.0
var _jump := false
var _land_t := -1.0
var _slide_t := -1.0
var _sfin_t := -1.0
var _ph := 0.0 # fase del ciclo de andar / correr (0..1)
var _idle_t := 0.0
var _cr_t := -1.0 # tiempo agachado
var _sh_t := -1.0 # tiempo desde que empezó a desenvainar / envainar
var _sh_out := false
var _sh_last := 2.0


func _init(p: String = DEFAULT_PATH, vaina: String = "") -> void:
	path = p
	vaina_path = vaina


static func available(p: String = DEFAULT_PATH) -> bool:
	for a in OS.get_cmdline_user_args():
		if a == "clips=off":
			return false
	return FileAccess.file_exists(p)


static func _load(p: String) -> Dictionary:
	if _cache.has(p):
		return _cache[p]
	_cache[p] = {}
	var raw = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not raw is Dictionary or not raw.has("clips") or not raw.has("bones"):
		push_warning("catana_clips: datos no válidos en " + p)
		return {}
	var clips := {}
	for nm in raw.clips:
		var c := {"q": [], "hip": [], "wq": [], "wo": [], "vq": [], "vo": []}
		for fr in raw.clips[nm]:
			var q := PackedFloat32Array()
			for v in fr.q:
				q.append_array(PackedFloat32Array(v))
			c.q.append(q)
			c.hip.append(Vector3(fr.hip[0], fr.hip[1], fr.hip[2]))
			c.wq.append(Quaternion(fr.wq[0], fr.wq[1], fr.wq[2], fr.wq[3]).normalized())
			c.wo.append(Vector3(fr.wo[0], fr.wo[1], fr.wo[2]))
			if fr.has("vq"):
				c.vq.append(Quaternion(fr.vq[0], fr.vq[1], fr.vq[2], fr.vq[3]).normalized())
				c.vo.append(Vector3(fr.vo[0], fr.vo[1], fr.vo[2]))
		clips[nm] = c
	var d := {"bones": raw.bones, "hip_h": float(raw.hip_h), "clips": clips, "avance": raw.get("avance", {})}
	if raw.has("catana_en_vaina"):
		var e: Dictionary = raw.catana_en_vaina
		d.en_vaina = Transform3D(Basis(Quaternion(e.q[0], e.q[1], e.q[2], e.q[3]).normalized()), Vector3(e.o[0], e.o[1], e.o[2]))
	_cache[p] = d
	return d


func setup(vrm, hm = null) -> bool:
	_D = _load(path)
	if _D.is_empty():
		return false
	_vrm = vrm
	var sk: Skeleton3D = vrm.sk
	var bones: Array = _D.bones
	var at := {}
	for j in bones.size():
		var i := sk.find_bone(String(bones[j]))
		_gi.append(i)
		if i >= 0:
			at[i] = j
		var nm := String(bones[j])
		_arm.append(ARM_KEYS.any(func(k): return nm.contains(k)))
		_proc.append(PROC.has(nm))
		_rest.append(sk.get_bone_rest(i).basis.get_rotation_quaternion() if i >= 0 else Quaternion.IDENTITY)
		if nm == "RightHand":
			_rh = j
		elif nm == "Hips":
			_hj = j
	for j in bones.size():
		var p := -1
		var i := _gi[j]
		if i >= 0:
			var a := sk.get_bone_parent(i)
			while a >= 0 and not at.has(a):
				a = sk.get_bone_parent(a)
			p = at.get(a, -1)
		_cp.append(p)
	if not vrm._i.has("Hips") or _rh < 0 or _hj < 0:
		return false
	_k = sk.get_bone_global_rest(vrm._i.Hips).origin.y / maxf(0.01, float(_D.hip_h))
	var cl: Dictionary = _D.clips
	_full = _D.has("en_vaina") and cl.has("reposo_sin") and cl.has("reposo_con") and cl.has("caminar_sin") \
		and cl.has("correr_sin") and (cl.reposo_sin.vq as Array).size() > 0
	if _full and vaina_path != "" and ResourceLoader.exists(vaina_path) and vrm.root != null:
		_saya = (load(vaina_path) as PackedScene).instantiate()
		_saya.name = "Vaina"
		vrm.root.add_child(_saya)
		for mi in _saya.find_children("*", "MeshInstance3D", true, false):
			mi.set_meta("deco", true)
		_saya.visible = false
	return true


## Al quitar el VRM (hero_vrm.detach): la vaina cuelga del VRM y se va con él.
func free_props() -> void:
	_saya = null


static func _clip_len_of(D: Dictionary, nm: String) -> int:
	return (D.clips[nm].q as Array).size()


func _clip_len(nm: String) -> int:
	return _clip_len_of(_D, nm)


## Qué clip toca y en qué fotograma (o "" si ninguno). También deja _arms y _sword.
func _choose(hm, s: Dictionary, dt: float) -> String:
	var off: bool = s.get("dead", false) or s.get("swim", false) or s.get("fly", false) or s.get("climb", false) \
		or String(s.get("ride", "")) != "" or float(s.get("roll", -1.0)) >= 0.0 or float(s.get("mantle", -1.0)) >= 0.0 \
		or s.has("fr") or s.get("leap", false) or float(s.get("kick", -1.0)) >= 0.0 or s.get("stun", false) \
		or hm.first_person
	if off:
		_air_t = -1.0
		_land_t = -1.0
		_slide_t = -1.0
		_sfin_t = -1.0
		_sh_t = -1.0
		_cr_t = -1.0
		return ""
	var held: bool = (hm.w_hand != null and hm.w_hand.visible) or (hm.s_hand != null and hm.s_hand.visible) \
		or (hm.w_hand_l != null and hm.w_hand_l.visible)
	var sword: bool = hm.w_hand != null and hm.w_hand.visible and hm.w_hand_l == null and SWORDS.has(String(hm.wt))
	var has_sword: bool = hm.w_hand != null and hm.w_hand_l == null and SWORDS.has(String(hm.wt)) # en la mano o envainada
	var hs := float(s.get("hs", 0.0))
	var ground: bool = s.get("ground", false)
	_sword = false
	_arms = not held
	if s.get("cast", false):
		_arms = false # los brazos del hechizo son los de siempre
	# ataques
	var A = s.get("atk")
	if A != null:
		_sh_t = -1.0
		if not sword:
			return ""
		_sword = true
		_arms = true
		var st := String(A.get("st", ""))
		var big: bool = A.get("big", false)
		var nm := "embestida" if big or st == "pk" else ("tajo_c" if st == "ov" else ("tajo_a" if float(A.get("side", 1)) >= 0 else "tajo_b"))
		var vuelta: bool = nm == "tajo_a" or nm == "tajo_b"
		if A.has("wu") and A.has("rl") and A.has("rc"):
			var t := float(A.t)
			var hit := float(A.wu) + float(A.rl)
			var tot := hit + float(A.rc)
			if vuelta and t >= hit:
				_f = clampf((t - hit) / maxf(0.01, float(A.rc)), 0.0, 1.0) * (_clip_len(nm + "_vuelta") - 1)
				return nm + "_vuelta"
			_f = clampf(t / maxf(0.01, hit if vuelta else tot), 0.0, 1.0) * (_clip_len(nm) - 1)
			return nm
		var p := clampf(float(A.get("p", 0.0)), 0.0, 1.0) # copias del cooperativo: solo el progreso
		_f = p * (_clip_len(nm) - 1)
		return nm
	# desenvainar / envainar (sheath.gd, tecla Z), de pie y quieto o casi
	if _full and has_sword:
		var shk := float(s.get("sheath_k", -1.0))
		if shk >= 0.0 and (_sh_last > 1.5 or shk < _sh_last):
			_sh_t = 0.0
			_sh_out = s.get("sheath_out", false)
		_sh_last = shk if shk >= 0.0 else 2.0
		if _sh_t >= 0.0:
			_sh_t += dt
			var nm := "desenvainar" if _sh_out else "envainar"
			var f := _sh_t * FPS * SHEATH_RATE
			if f < _clip_len(nm) - 1 and ground and hs < 1.0 and not s.get("guard", false):
				_f = f
				_sword = true
				_arms = true
				return nm
			_sh_t = -1.0
	# guardia
	if s.get("guard", false):
		if not _full:
			if not sword:
				return ""
			_sword = true
			_arms = true
			_f = minf(float(s.get("grd_t", 1.0)) * FPS, 12.0) # sube a la guardia y la mantiene
			return "bloqueo"
		if sword or not held:
			var nm := "cubrirse_con" if sword else "cubrirse_sin"
			_sword = sword
			_arms = true
			_f = minf(float(s.get("grd_t", 1.0)) * FPS, _clip_len(nm) - 1)
			return nm
	# salto: impulso y en el aire (solo si se salta; al caer de un borde sigue la pose de siempre)
	if not ground:
		_slide_t = -1.0
		_sfin_t = -1.0
		_cr_t = -1.0
		if _air_t < 0.0:
			_air_t = 0.0
			_jump = s.has("vy") and float(s.vy) > 1.5
		else:
			_air_t += dt
		if not _jump:
			return ""
		_sword = sword
		var f := 2.0 + _air_t * FPS
		var n0 := _clip_len("salto_inicio") - 1
		if f < n0:
			_f = f
			return "salto_inicio"
		_f = fmod(f - n0, _clip_len("salto_aire") - 1)
		return "salto_aire"
	if _air_t >= 0.0:
		if _jump and _air_t > 0.25:
			_land_t = 0.0
		_air_t = -1.0
	# caída: del contacto con el suelo a ponerse de pie; se corta al echar a andar
	if _land_t >= 0.0:
		_land_t += dt
		var f := 5.0 + _land_t * FPS
		if f < _clip_len("salto_caida") - 1 and not (hs > 2.0 and _land_t > 0.2):
			_f = f
			_sword = sword
			return "salto_caida"
		_land_t = -1.0
	# deslizarse: entrada, bucle y salida
	if s.get("slide", false):
		_slide_t = maxf(_slide_t, 0.0) + dt
		_sfin_t = -1.0
		_sword = sword
		var f := _slide_t * FPS
		var n0 := _clip_len("deslizar_inicio") - 1
		if f < n0:
			_f = f
			return "deslizar_inicio"
		_f = fmod(f - n0, _clip_len("deslizar") - 1)
		return "deslizar"
	if _slide_t >= 0.0:
		_slide_t = -1.0
		_sfin_t = 0.0
	if _sfin_t >= 0.0:
		_sfin_t += dt
		var f := _sfin_t * FPS
		if f < _clip_len("deslizar_fin") - 1:
			_f = f
			_sword = sword
			return "deslizar_fin"
		_sfin_t = -1.0
	if not _full:
		return ""
	# personaje completo: agacharse, andar, correr y reposo propios
	var v := "_con" if sword else "_sin"
	_sword = sword
	if s.get("sneak", false):
		if hs > 0.6:
			_cr_t = -1.0
			return "" # andar agachado: la pose de siempre
		_cr_t = maxf(_cr_t, 0.0) + dt
		_f = minf(_cr_t * FPS, _clip_len("agacharse" + v) - 1)
		return "agacharse" + v
	_cr_t = -1.0
	if hs > 0.6:
		var nm := ("correr" if hs > WALK_RUN else "caminar") + v
		# avance del ciclo al paso del cuerpo: metros por fotograma de Blender × escala del VRM en el mundo
		var mpf: float = float(_D.avance.get(nm, 0.05)) * _vrm.vs * float(hm.g.scale.x)
		var n := _clip_len(nm) - 1
		_ph = fmod(_ph + hs * dt / maxf(0.001, mpf * n), 1.0)
		_f = _ph * n
		return nm
	_idle_t += dt
	_f = fmod(_idle_t * FPS, _clip_len("reposo" + v) - 1)
	return "reposo" + v


## D (giro global) del hueso j en el fotograma f (interpolado)
func _dq(c: Dictionary, f: float, j: int) -> Quaternion:
	var n: int = (c.q as Array).size()
	var a := clampi(int(floor(f)), 0, n - 1)
	var b := mini(a + 1, n - 1)
	var u: float = f - floor(f)
	var qa: PackedFloat32Array = c.q[a]
	var qb: PackedFloat32Array = c.q[b]
	var o := j * 4
	var A := Quaternion(qa[o], qa[o + 1], qa[o + 2], qa[o + 3])
	var B := Quaternion(qb[o], qb[o + 1], qb[o + 2], qb[o + 3])
	return A.slerp(B, u).normalized()


func _lerp_arr(arr: Array, f: float):
	var n := arr.size()
	var a := clampi(int(floor(f)), 0, n - 1)
	var b := mini(a + 1, n - 1)
	var u: float = f - floor(f)
	if arr[a] is Quaternion:
		return (arr[a] as Quaternion).slerp(arr[b], u)
	return arr[a].lerp(arr[b], u)


## Giro actual del hueso (índice del esqueleto) respecto a su reposo, en ejes del modelo.
func _dnow(i: int) -> Quaternion:
	var sk: Skeleton3D = _vrm.sk
	return sk.get_bone_global_pose(i).basis.get_rotation_quaternion() * (_vrm._gr[i] as Basis).get_rotation_quaternion().inverse()


## Llamar al final de hero_vrm.pose (los pivotes y los huesos de siempre ya están puestos).
func apply(hm, s: Dictionary, t: float) -> void:
	var dt := clampf(t - _lt, 0.0, 0.1) if _lt >= 0.0 else 0.0
	_lt = t
	var nm := _choose(hm, s, dt)
	if nm != "" and nm != cur:
		if w > 0.01: # fundido cruzado desde la pose que se veía
			_snap = _last.duplicate()
			_xf = 0.0
		cur = nm
	if nm != "":
		w = minf(1.0, w + dt / FADE) if dt > 0.0 else maxf(w, 0.0)
	else:
		w = maxf(0.0, w - dt / FADE) if dt > 0.0 else 0.0
	_xf = minf(1.0, _xf + dt / FADE)
	if w <= 0.0 or cur == "":
		if _dirty:
			_clean()
		if _wdirty:
			_reset_weapon(hm)
		_props(hm, {}, 0.0, [])
		return
	_dirty = true
	var sk: Skeleton3D = _vrm.sk
	var c: Dictionary = _D.clips[cur]
	var f := clampf(_f, 0.0, float((c.q as Array).size() - 1))
	var n: int = _gi.size()
	var D := []
	D.resize(n)
	for j in n:
		D[j] = _dq(c, f, j)
	for j in n:
		var i := _gi[j]
		if i < 0 or (_arm[j] and not _arms):
			continue
		var p := _cp[j]
		var d: Quaternion = (D[p] as Quaternion).inverse() * D[j] if p >= 0 else D[j]
		var par := sk.get_bone_parent(i)
		var pb: Basis = _vrm._gr[par] if par >= 0 else Basis.IDENTITY
		var loc: Quaternion = (pb.inverse() * Basis(d) * _vrm._gr[i]).orthonormalized().get_rotation_quaternion()
		var base: Quaternion = sk.get_bone_pose_rotation(i) if _proc[j] else _rest[j]
		var q := base.slerp(loc, w)
		if _xf < 1.0 and _snap.has(i):
			q = (_snap[i] as Quaternion).slerp(q, _xf)
		sk.set_bone_pose_rotation(i, q)
		_last[i] = q
	# cadera: solo sube y baja (el avance lo pone la simulación)
	var hi: int = _vrm._i.Hips
	var hp: Vector3 = sk.get_bone_pose_position(hi)
	var off: Vector3 = _lerp_arr(c.hip, f)
	var want: Vector3 = _vrm._hips_pos + Vector3(0, (off.y + float(LIFT.get(cur, 0.0))) * _k, 0)
	sk.set_bone_pose_position(hi, hp.lerp(want, w))
	_props(hm, c, f, D)


## La espada sigue a la mano del VRM y, en el personaje completo, la vaina a la cadera con la espada envainada dentro.
## c vacío = no suena ningún clip.
func _props(hm, c: Dictionary, f: float, D: Array) -> void:
	var sk: Skeleton3D = _vrm.sk
	var has_sword: bool = hm.w_hand != null and hm.w_hand_l == null and SWORDS.has(String(hm.wt))
	var drawing: bool = not c.is_empty() and DRAW_CLIPS.has(cur)
	# espada en la mano
	if not c.is_empty() and _sword and hm.w_hand != null and _gi[_rh] >= 0:
		var ri := _gi[_rh]
		var gp := sk.get_bone_global_pose(ri)
		var dr := _dnow(ri)
		var wq: Quaternion
		var wo: Vector3
		var dc: Quaternion
		if _full and not drawing and (c.wq as Array).size() > 0 and not _held_in(cur):
			var r: Dictionary = _D.clips.reposo_con # agarre rígido (la catana de este clip está en la vaina)
			wq = r.wq[0]
			wo = r.wo[0]
			dc = _dq(r, 0.0, _rh)
		else:
			wq = _lerp_arr(c.wq, f)
			wo = _lerp_arr(c.wo, f)
			dc = D[_rh]
		var grip: Vector3 = gp.origin + dr * (wo * _k)
		var tg := sk.global_transform * Transform3D(Basis(dr * dc.inverse() * wq).scaled(Vector3.ONE / _vrm.vs), grip)
		var g0: Transform3D = hm.w_hand.global_transform
		hm.w_hand.global_transform = g0.interpolate_with(tg, w)
		if drawing: # sale o entra en la vaina: una sola espada, la de la mano
			hm.w_hand.visible = true
			if hm.w_back != null:
				hm.w_back.visible = false
		_wdirty = true
	elif _wdirty:
		_reset_weapon(hm)
	# vaina en la cadera y espada envainada
	if _saya == null:
		return
	_saya.visible = has_sword
	if not has_sword:
		return
	var vq: Quaternion
	var vo: Vector3
	var dh: Quaternion
	if not c.is_empty() and (c.vq as Array).size() > 0:
		vq = _lerp_arr(c.vq, f)
		vo = _lerp_arr(c.vo, f)
		dh = D[_hj]
	else:
		var r: Dictionary = _D.clips.reposo_sin
		vq = r.vq[0]
		vo = r.vo[0]
		dh = _dq(r, 0.0, _hj)
	var hi: int = _vrm._i.Hips
	var hg := sk.get_bone_global_pose(hi)
	var dn := _dnow(hi)
	var ts := Transform3D(Basis(dn * dh.inverse() * vq), hg.origin + dn * (vo * _k))
	_saya.global_transform = sk.global_transform * Transform3D(ts.basis.scaled(Vector3.ONE * _k), ts.origin)
	if hm.w_back != null and hm.w_back.visible:
		var ev: Transform3D = _D.en_vaina
		var tk := ts * Transform3D(ev.basis, ev.origin * _k)
		hm.w_back.global_transform = sk.global_transform * Transform3D(tk.basis.scaled(Vector3.ONE / _vrm.vs), tk.origin)


## Clips en los que la catana de Blender va en la mano (ataques y los «_con» propios).
static func _held_in(nm: String) -> bool:
	return nm.begins_with("tajo") or nm == "embestida" or nm == "bloqueo" or nm.ends_with("_con")


## Al acabar: los huesos que hero_vrm no pone vuelven al reposo y el arma a su sitio en el pivote.
func _clean() -> void:
	var sk: Skeleton3D = _vrm.sk
	for j in _gi.size():
		if _gi[j] >= 0 and not _proc[j]:
			sk.set_bone_pose_rotation(_gi[j], _rest[j])
	_dirty = false
	cur = ""
	_snap = {}
	_last = {}


func _reset_weapon(hm) -> void:
	if hm.w_hand != null:
		hm.w_hand.position = HAND_POS
		hm.w_hand.rotation.y = 0.0
		hm.w_hand.rotation.z = 0.0
		hm.w_hand.scale = Vector3.ONE
	_wdirty = false
