## Movimiento de los elfos de IA (assets/elf_ai): clips de la Universal Animation Library (CC0) pasados a su
## esqueleto por tools/bake_elf_clips.gd (assets/elf_ai/<modelo>_clips.res, biblioteca "ual"). Sustituye a los
## tres clips del modelo (Idle/March/Attack): paso, trote o carrera según la velocidad (sin patinar), tres tajos
## que se alternan, guardia, retroceso al recibir un golpe e idles que cambian de vez en cuando. Los arqueros
## conservan el Attack del modelo (tensar el arco). Estado por criatura en metas del CreatureVisual.
extends RefCounted

## velocidad (m/s) a la que cada paso se ve a 1× (medida a ojo sobre los clips, cadera del elfo ~1 m)
const GAIT := [["ual/walk", 1.5], ["ual/jog", 3.6], ["ual/sprint", 6.0]]
const SWINGS := ["ual/sword_a", "ual/sword_b", "ual/sword_c", "ual/sword_attack"]
const IDLE_EXTRA := ["ual/look", "ual/talk", "ual/fold"]
const HIT_T := 0.45 # s de retroceso tras un golpe
const ALERT_T := 5.0 # s en guardia (sword_idle) después de pelear


## Añade la biblioteca del modelo al AnimationPlayer. Falso si no hay clips (se queda con Idle/March/Attack).
## `lib_path`: otra biblioteca (los elfos VRM usan la del héroe, elf_vrm.gd).
static func attach(cv: Node3D, ap: AnimationPlayer, model_path: String, lib_path := "") -> bool:
	var lp := lib_path if lib_path != "" else model_path.get_basename() + "_clips.res"
	if ap == null or not ResourceLoader.exists(lp):
		return false
	if not ap.has_animation_library("ual"):
		ap.add_animation_library("ual", load(lp))
	for nm in ["ual/idle", "ual/walk", "ual/jog", "ual/sprint", "ual/sword_idle", "ual/talk", "ual/fold"]:
		if ap.has_animation(nm):
			ap.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
	cv.set_meta("elf_ual", {"cur": "", "sw": 0, "hit": 0.0, "fl": 0.0, "alert": 0.0, "idle_t": 6.0 + randf() * 8.0, "extra": ""})
	return true


## Por frame (en lugar de _play_orc). `atk_edge`: empieza un ataque; `hold_k` >= 0: guardia o carga del golpe.
static func drive(cv: Node3D, ap: AnimationPlayer, o: Dictionary, sp: float, dt: float, atk_edge: bool, attacking: bool,
		hold_k: float, archer: bool) -> void:
	var s: Dictionary = cv.get_meta("elf_ual")
	var fl := float(o.get("flash", 0.0))
	if fl > float(s.fl) + 0.05 and not attacking:
		s.hit = HIT_T
	s.fl = fl
	s.hit = maxf(0.0, float(s.hit) - dt)
	s.alert = ALERT_T if (attacking or hold_k >= 0.0 or float(s.hit) > 0.0) else maxf(0.0, float(s.alert) - dt)
	var nm := ""
	var spd := 1.0
	var blend := 0.2
	if hold_k >= 0.0 and not archer:
		# guardia: espada cruzada; carga del golpe: el tajo detenido arriba
		var blk := "ual/block" if ap.has_animation("ual/block") else "ual/sword_block" # glTF / biblioteca del héroe
		if hold_k < 0.25 and ap.has_animation(blk):
			nm = blk
			_play(ap, s, nm, 0.15, 1.0)
			ap.seek(0.35, true)
			ap.speed_scale = 0.0
			cv.set("orc_anim", "Hold")
			return
		nm = String(SWINGS[int(s.sw) % SWINGS.size()])
		_play(ap, s, nm, 0.15, 1.0)
		ap.seek(0.12, true)
		ap.speed_scale = 0.0
		cv.set("orc_anim", "Hold")
		return
	if attacking:
		if archer:
			nm = "Attack" if ap.has_animation("Attack") else "ual/punch" # el VRM no trae tensar el arco: empuja el brazo
			spd = ap.get_animation(nm).length / 0.75 if ap.has_animation(nm) else 1.0
		else:
			if atk_edge:
				s.sw = int(s.sw) + 1
				s.cur = "" # vuelve a empezar aunque toque el mismo tajo
			nm = String(SWINGS[int(s.sw) % SWINGS.size()])
			spd = clampf(ap.get_animation(nm).length / 0.75, 1.0, 2.2)
		blend = 0.08
	elif float(s.hit) > 0.0:
		nm = "ual/hit"
		spd = 1.4
		blend = 0.06
	elif sp > 0.4:
		var g: Array = GAIT[0]
		for gg in GAIT:
			if sp >= float(gg[1]) * 0.75:
				g = gg
		nm = String(g[0])
		spd = clampf(sp / float(g[1]), 0.6, 1.6)
		s.extra = ""
	else:
		nm = "ual/sword_idle" if (float(s.alert) > 0.0 and not archer) else "ual/idle"
		# de vez en cuando mira alrededor, charla o se cruza de brazos (cada criatura a su ritmo)
		s.idle_t = float(s.idle_t) - dt
		if String(s.extra) != "":
			nm = String(s.extra)
			if s.idle_t <= 0.0:
				s.extra = ""
				s.idle_t = 6.0 + randf() * 10.0
		elif s.idle_t <= 0.0 and float(s.alert) <= 0.0:
			var ex := String(IDLE_EXTRA[randi() % IDLE_EXTRA.size()])
			if ap.has_animation(ex):
				s.extra = ex
				nm = ex
				s.idle_t = ap.get_animation(ex).length * (2.0 if ex == "ual/fold" else 1.0)
			else:
				s.idle_t = 8.0
	if not ap.has_animation(nm):
		return
	_play(ap, s, nm, blend, spd)
	# el estado genérico, como en _play_orc (lo leen las pruebas y quien pregunte qué hace)
	cv.set("orc_anim", "Attack" if attacking else ("March" if nm in ["ual/walk", "ual/jog", "ual/sprint"] else "Idle"))


static func _play(ap: AnimationPlayer, s: Dictionary, nm: String, blend: float, spd: float) -> void:
	if String(s.cur) != nm:
		ap.play(nm, blend)
		s.cur = nm
	ap.speed_scale = spd
