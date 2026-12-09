## Pose de vuelo común del Dragón Negro (dragon_rig.gd) y del wyvern gris (storm_wyvern_rig.gd), salvaje o montado.
## Un solo sitio para todo lo que hacía saltar el vuelo al subir o bajar (petición del usuario):
##  - subida medida en el MUNDO (la altura sobre el suelo copiaba los baches del terreno), con muelle lento;
##  - aleteo pesado: bate para ganar altura o velocidad y planea con las alas abiertas entre golpes (crucero casi todo
##    planeo). Cambia de clip solo cuando el ala del ciclo "fly" pasa por la postura del planeo, con fundido XF;
##    ritmo de reproducción entre BEAT_MIN y BEAT_MAX;
##  - cabeceo y alabeo con muelles críticos y velocidad angular limitada (sin saltos de un fotograma a otro); el
##    alabeo sale del giro real (atan(v·ω/g)) y el cabeceo de la subida, con zona muerta;
##  - el cuerpo gira alrededor de la cadera, no de las patas: el jinete no se despega de la silla al alabear.
## Todo con el dt de animación (nada de reloj de pared: el LOD de animación junta varios fotogramas).
extends RefCounted

const BEAT_MIN := 0.8
const BEAT_MAX := 1.2
const XF := 0.35 # s de fundido entre aleteo y planeo
const CLIMB_K := 3.0 # 1/s del muelle de la subida medida
const DEAD := 0.6 # m/s de subida que no inclinan el cuerpo
const PITCH_MAX := 0.35
const BANK_MAX := 0.6
const ROT_RATE := 1.1 # rad/s máximos de cabeceo o alabeo
const W_PITCH := 3.0 # rad/s, frecuencia del muelle del cabeceo
const W_BANK := 2.6
const GLIDE_T := [2.6, 4.2] # s planeando en crucero entre tandas de aletazos
const STROKES := 2 # aletazos por tanda en crucero

static var _match := {} # id de la animación "fly" -> fase del ciclo más parecida al planeo


## Subida (m/s) medida con la altura del visual en el mundo; devuelve la suavizada y guarda la cruda.
static func climb(s: Dictionary, wy: float, dt: float) -> float:
	if dt <= 0.0:
		return float(s.climb)
	var prev = s.get("wy0")
	s["wy0"] = wy
	if prev == null or absf(wy - float(prev)) > 20.0: # primer fotograma o teletransporte
		return float(s.climb)
	var raw := clampf((wy - float(prev)) / dt, -30.0, 30.0)
	s.climb = lerpf(float(s.climb), raw, 1.0 - exp(-CLIMB_K * dt))
	return float(s.climb)


## Fase del ciclo "fly" cuyas alas se parecen más a las del planeo (para cambiar de clip sin salto).
static func match_phase(ap: AnimationPlayer) -> float:
	var fly := ap.get_animation("fly")
	var gl := ap.get_animation("glide")
	var id := fly.get_instance_id()
	if _match.has(id):
		return float(_match[id])
	var best := 0.0
	var bd := INF
	for i in 48:
		var t := fly.length * float(i) / 48.0
		var d := 0.0
		for tr in fly.get_track_count():
			if fly.track_get_type(tr) != Animation.TYPE_ROTATION_3D:
				continue
			var path := fly.track_get_path(tr)
			if not String(path.get_subname(0)).begins_with("wing_"):
				continue
			var g := gl.find_track(path, Animation.TYPE_ROTATION_3D)
			if g >= 0:
				d += fly.rotation_track_interpolate(tr, t).angle_to(gl.rotation_track_interpolate(g, 0.0))
		if d < bd:
			bd = d
			best = t
	_match[id] = best
	return best


## Clip y ritmo del vuelo libre. Devuelve [clip, ritmo, desde (fase o -1)]; el rig lo reproduce con fundido XF.
## need: hay que batir (sube, va despacio o acelera); glide_ok: puede planear (va rápido o baja); diving: picado.
static func wings(s: Dictionary, ap: AnimationPlayer, sp: float, sc: float, fly_speed: float, climb_v: float,
		diving: bool, dt: float) -> Array:
	var W: Dictionary = s.get("wb", {})
	if W.is_empty():
		W = {"g": false, "t": 0.0, "n": STROKES, "acc": 0.0, "sp": sp, "fr": 1.0, "seed": float(absi(hash(ap.get_instance_id())) % 997) / 997.0}
		s["wb"] = W
	W.t = float(W.t) + dt
	if dt > 0.0:
		W.acc = lerpf(float(W.acc), (sp - float(W.sp)) / dt, 1.0 - exp(-3.0 * dt))
	W.sp = sp
	var slow := sp < sc * fly_speed * 0.6 # casi parado: tiene que batir para sostenerse
	var need: bool = climb_v > 2.2 or slow or float(W.acc) > 1.8 # el vaivén suave del crucero (±1,4 m/s) se hace planeando
	var glide_ok: bool = diving or (not slow and climb_v < 1.6)
	var match := match_phase(ap)
	var len := ap.get_animation("fly").length
	var from := -1.0
	if W.g:
		# planeando: vuelve a batir si hace falta o si ya planeó bastante en crucero (nunca en picado)
		var glide_len := lerpf(GLIDE_T[0], GLIDE_T[1], float(W.seed))
		if not diving and ((need and float(W.t) > 0.6) or (not glide_ok and float(W.t) > 0.6) or (float(W.t) > glide_len and climb_v > -1.5)):
			W.g = false
			W.t = 0.0
			W.n = STROKES
			from = match
	else:
		# batiendo: cuenta los aletazos (cada vez que el ciclo pasa por la postura del planeo)
		var ph := fposmod(ap.current_animation_position - match, len) if s.cur == "fly" else 0.0
		var prev_ph := float(W.get("ph", ph))
		W.ph = ph
		var crossed: bool = s.cur == "fly" and ph < prev_ph # acaba de pasar por la fase del planeo
		if crossed:
			W.n = int(W.n) - 1
		if diving or (crossed and glide_ok and not need and int(W.n) <= 0 and float(W.t) > 0.5):
			W.g = true
			W.t = 0.0
	# ritmo: pesado; más vivo al subir o casi parado, nunca fuera de [BEAT_MIN, BEAT_MAX]
	var want := 0.9 + 0.3 * smoothstep(0.8, 5.0, climb_v) + (0.12 if slow else 0.0)
	if W.g:
		want = clampf(sp / (sc * fly_speed * 1.2), 0.85, 1.05)
	W.fr = clampf(lerpf(float(W.fr), want, 1.0 - exp(-2.5 * dt)), BEAT_MIN, BEAT_MAX)
	s.gliding = W.g
	s["fr"] = W.fr
	return ["glide" if W.g else "fly", float(W.fr), from]


## Muelle crítico de un ángulo con velocidad angular limitada. s[key] = ángulo, s[key + "_v"] = velocidad.
static func spring(s: Dictionary, key: String, target: float, w: float, dt: float) -> float:
	var x := float(s.get(key, 0.0))
	var v := float(s.get(key + "_v", 0.0))
	var a := w * w * (target - x) - 2.0 * w * v
	v = clampf(v + a * dt, -ROT_RATE, ROT_RATE)
	x += v * dt
	s[key] = x
	s[key + "_v"] = v
	return x


## Cabeceo y alabeo del cuerpo y giro alrededor de la cadera. base_y: altura del modelo sin girar (compensa el vuelo
## horneado); piv: altura de la cadera en el espacio del visual.
static func attitude(s: Dictionary, model: Node3D, base_y: float, piv: float, sp: float, turn: float, climb_v: float,
		pose: int, state: String, free: bool, flare: float, dt: float) -> void:
	var c := signf(climb_v) * maxf(absf(climb_v) - DEAD, 0.0)
	var pitch := 0.0
	if free:
		pitch = 0.42 if pose == 2 else (-0.12 if state == "aim" else clampf(-atan2(c, maxf(sp, 6.0)) * 0.85, -PITCH_MAX, PITCH_MAX))
	pitch -= flare # al posarse levanta el morro y frena con las alas
	s["turn_s"] = lerpf(float(s.get("turn_s", 0.0)), turn, 1.0 - exp(-4.0 * dt))
	var bank := clampf(-atan(maxf(sp, 4.0) * float(s.turn_s) / 9.8) * 1.2, -BANK_MAX, BANK_MAX) if free else 0.0
	model.rotation.x = spring(s, "pitch", pitch, W_PITCH, dt)
	model.rotation.z = spring(s, "bank", bank, W_BANK, dt)
	var p := Vector3(0.0, piv, 0.0)
	model.position = p - model.basis.orthonormalized() * (p - Vector3(0.0, base_y, 0.0))


static var _lift := {} # id del clip -> [fracciones de la elevación horneada por muestra]


## Fracción (0 en tierra, 1 en vuelo) de la elevación horneada en la cadera del clip `clip` en `phase`, leída de la propia
## pista de la cadera (despegue y aterrizaje): la compensación sigue al clip exactamente, sin curvas supuestas.
static func baked_lift(ap: AnimationPlayer, clip: String, phase: float) -> float:
	var a := ap.get_animation(clip)
	var id := a.get_instance_id()
	if not _lift.has(id):
		var fly := ap.get_animation("fly")
		var idle := ap.get_animation("idle")
		var tf := fly.find_track(NodePath("%s:hips" % _skel_path(fly)), Animation.TYPE_POSITION_3D)
		var ti := idle.find_track(NodePath("%s:hips" % _skel_path(idle)), Animation.TYPE_POSITION_3D)
		var tc := a.find_track(NodePath("%s:hips" % _skel_path(a)), Animation.TYPE_POSITION_3D)
		var arr: Array = []
		if tf >= 0 and ti >= 0 and tc >= 0:
			var f := fly.position_track_interpolate(tf, 0.0)
			var g := idle.position_track_interpolate(ti, 0.0)
			var d := f - g
			for i in 61:
				var p := a.position_track_interpolate(tc, a.length * float(i) / 60.0)
				arr.append(clampf((p - g).dot(d) / maxf(d.length_squared(), 1e-6), 0.0, 1.2))
		_lift[id] = arr
	var arr: Array = _lift[id]
	if arr.is_empty():
		return -1.0
	var x := clampf(phase / a.length, 0.0, 1.0) * 60.0
	var i := mini(int(x), 59)
	return lerpf(float(arr[i]), float(arr[i + 1]), x - float(i))


static func _skel_path(a: Animation) -> String:
	for tr in a.get_track_count():
		var p := a.track_get_path(tr)
		if p.get_subname_count() > 0 and String(p.get_subname(0)) == "hips":
			return String(p.get_concatenated_names())
	return ""
