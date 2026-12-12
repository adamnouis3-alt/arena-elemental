## Lobo nuevo (assets/lobo/lobo.glb): malla con esqueleto de 37 huesos, pelaje con textura y mapa de normales y diez
## clips horneados a 30 fps (idle, walk, trot, run, turn_left/right, bite, hit, howl, death), todos en el sitio: el
## juego mueve al animal. Sustituye al lobo de piezas de open-world-wildlife.glb y a su aspecto «Arctic Blood Wolf»
## (wolf_look.gd); el Lobo Alfa es el mismo lobo dentro del grupo 2.6× de siempre. El pelo son mechones con volumen
## (malla wolf_fur) que ondean en el shader; el pelaje del individuo (creature_profiles.gd) solo tiñe la textura.
##   build(cv, k)  lo monta en el CreatureVisual (meta "wolf_glb")
##   animate(cv, o, sp, t, dt)  por fotograma, en lugar de la marcha por piezas
##   die(cv)  el clip de muerte (main.gd _to_corpse, wild_fx.gd carroña): se queda tumbado en el último fotograma
extends RefCounted

const PATH := "res://assets/lobo/lobo.glb"
const ToonKit := preload("res://scripts/game/toon_kit.gd")
const FoxRig := preload("res://scripts/game/fox_rig.gd") # comparte el vaivén del pelo
const SWING := 1.05 # cuánto se mueven los mechones (zorro = 1)
const MODEL_SCALE := 1.2 # el GLB mide 2.02 de hocico a cola; el lobo de piezas medía 2.43
## velocidad del clip en unidades del modelo por segundo (clips.json): a esa velocidad los pies no patinan
const GAIT := [["walk", 0.8214], ["trot", 2.4936], ["run", 6.6495]]
const WALK_MAX := 2.4 # m/s del juego: por encima trota
const TROT_MAX := 6.2 # por encima corre
const TURN_RATE := deg_to_rad(50.0) # rad/s del clip turn_* a 1×
const BITE_FROM := 0.18 # s: el mordisco arranca casi con la boca abierta, el cierre (0.33 s) cae enseguida tras el golpe
const HIT_T := 0.4
const FUR_FAR := 24.0 # m: los mechones dejan de dibujarse (a esa distancia no se distinguen)
## tinte del pelaje por individuo (creature_profiles.gd lobo skins) sobre la textura gris
const TINT := {"gris": Color(1, 1, 1), "negro": Color(0.3, 0.29, 0.29), "blanco": Color(1.0, 1.0, 1.0),
	"rojizo": Color(0.95, 0.82, 0.7)}
const ALFA_TINT := Color(0.86, 0.93, 1.0) # el jefe: pelaje frío, con las runas de hielo de siempre

static var _scene: PackedScene
static var _sway: Shader
static var off := false # pruebas y medidas: el lobo de piezas de antes


static func available() -> bool:
	return not off and ResourceLoader.exists(PATH)


## Devuelve el modelo (Node3D) ya escalado, o null si no hay GLB. Materiales propios por lobo (destello de golpe).
static func build(cv: Node3D, k: String) -> Node3D:
	if not available():
		return null
	if _scene == null:
		_scene = load(PATH)
	var m := _scene.instantiate() as Node3D
	m.name = "LoboGLB"
	m.scale = Vector3.ONE * MODEL_SCALE
	var mats: Array = cv.get("mats")
	var own := {}
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var sm := mi.get_active_material(s) as StandardMaterial3D
			if sm == null:
				continue
			if not own.has(sm):
				var c := sm.duplicate() as StandardMaterial3D
				c.set_meta("toon", {"spec_k": 0.0, "rim_k": 0.06}) # sin brillos duros: salían manchas blancas en la cabeza
				c.normal_scale = 0.8
				if String(mi.name) == "wolf_fur": # mechones: punta recortada, por las dos caras
					c.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					c.alpha_scissor_threshold = 0.36
					c.cull_mode = BaseMaterial3D.CULL_DISABLED
					c.set_meta("toon", {"spec_k": 0.0, "rim_k": 0.0, "backlight_k": 0.2})
				if k == "alfa":
					c.albedo_color = c.albedo_color * ALFA_TINT
				own[sm] = c
				mats.append(c)
			mi.set_surface_override_material(s, own[sm])
		if String(mi.name) == "wolf_fur":
			mi.visibility_range_end = FUR_FAR
			mi.visibility_range_end_margin = 4.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.set_meta("no_outline", true) # solo el cuerpo lleva contorno
	var ap: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
	if ap:
		ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL # animate() la avanza
		for nm in ["idle", "walk", "trot", "run", "turn_left", "turn_right"]:
			if ap.has_animation(nm):
				ap.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
		for nm in ["bite", "hit", "howl", "death"]:
			if ap.has_animation(nm):
				ap.get_animation(nm).loop_mode = Animation.LOOP_NONE
		ap.play("idle")
		ap.seek(randf() * 3.0, true)
	cv.set_meta("wolf_glb", {"ap": ap, "cur": "idle", "bite": 0.0, "hit": 0.0, "fl": 0.0, "atk": 0.0, "pose": 0,
		"yaw": INF, "turn": 0.0, "dead": false, "k": k,
		"furmesh": m.find_child("wolf_fur", true, false), "fur": null, "stream": 0.0})
	return m


static func _play(ap: AnimationPlayer, s: Dictionary, nm: String, blend: float, spd: float, from := -1.0) -> void:
	if String(s.cur) != nm or from >= 0.0:
		ap.play(nm, blend)
		if from >= 0.0:
			ap.seek(from, true)
		s.cur = nm
	ap.speed_scale = spd


## Por fotograma. `sp`: velocidad sobre el suelo (m/s).
static func animate(cv: Node3D, o: Dictionary, sp: float, _t: float, dt: float) -> void:
	var s: Dictionary = cv.get_meta("wolf_glb")
	var ap: AnimationPlayer = s.ap
	if ap == null:
		return
	if not cv.has_meta("skin"):
		_tint(cv, o)
	_ripple(s, sp, dt)
	if bool(s.dead):
		ap.advance(dt)
		return
	var sc := maxf(0.1, absf(cv.scale.x) * MODEL_SCALE * (2.6 if String(s.k) == "alfa" else 1.0))
	# golpe recibido: el destello sube
	var fl := float(o.get("flash", 0.0))
	if fl > float(s.fl) + 0.05:
		s.hit = HIT_T
	s.fl = fl
	s.hit = maxf(0.0, float(s.hit) - dt)
	# mordisco: pose 1 (mobs.gd / wildlife.gd) o el enfriamiento del ataque que vuelve a subir
	var pose := int(o.get("pose", 0))
	var atk := float(o.get("atk", 0.0))
	if (pose == 1 and int(s.pose) != 1) or atk > float(s.atk) + 0.2:
		s.bite = (ap.get_animation("bite").length - BITE_FROM) if ap.has_animation("bite") else 0.0
		_play(ap, s, "bite", 0.06, 1.0, BITE_FROM)
	s.pose = pose
	s.atk = atk
	s.bite = maxf(0.0, float(s.bite) - dt)
	# giro en el sitio: velocidad angular de la criatura
	var yaw := cv.rotation.y
	var w := 0.0
	if float(s.yaw) != INF and dt > 0.0:
		w = wrapf(yaw - float(s.yaw), -PI, PI) / dt
	s.yaw = yaw
	s.turn = lerpf(float(s.turn), w, minf(1.0, dt * 6.0))
	if float(s.bite) > 0.0:
		ap.speed_scale = 1.0
	elif float(s.hit) > 0.0 and String(s.cur) != "hit" and float(s.hit) > HIT_T - 0.06:
		_play(ap, s, "hit", 0.05, 1.0, 0.0)
	elif float(s.hit) > 0.0 and String(s.cur) == "hit":
		pass
	elif pose == 4: # aullido (wildlife.gd: al empezar una caza y al terminar de comer)
		_play(ap, s, "howl", 0.25, 1.0)
	elif sp > 0.15:
		var g: Array = GAIT[0] if sp < WALK_MAX * sc / 1.5 else (GAIT[1] if sp < TROT_MAX * sc / 1.5 else GAIT[2])
		_play(ap, s, String(g[0]), 0.22, clampf(sp / (float(g[1]) * sc), 0.5, 2.2))
	elif absf(float(s.turn)) > 0.6:
		_play(ap, s, "turn_left" if float(s.turn) > 0.0 else "turn_right", 0.25, clampf(absf(float(s.turn)) / TURN_RATE, 0.6, 2.0))
	else:
		_play(ap, s, "idle", 0.3, 1.0)
	ap.advance(dt)
	# comer: el clip de mordisco sostenido a media apertura, cabeza abajo (sin clip propio)
	if bool(o.get("eat", false)) and sp < 0.3 and float(s.bite) <= 0.0:
		_play(ap, s, "bite", 0.3, 0.0)
		ap.seek(0.24 + 0.06 * sin(Time.get_ticks_msec() * 0.009), true)


## Vaivén del pelo. El material toon lo pone el conversor de main.gd un poco después de montar el lobo: en cuanto
## está, se le cambia el shader por el mismo con vaivén. Al correr los mechones se van hacia atrás.
static func _ripple(s: Dictionary, sp: float, dt: float) -> void:
	var mi := s.get("furmesh") as MeshInstance3D # el lobo corrupto no trae esta clave
	if mi == null:
		return
	if s.fur == null:
		var t := mi.get_active_material(0) as ShaderMaterial
		if t == null:
			return
		if _sway == null:
			_sway = Shader.new()
			_sway.code = ToonKit.shader_code("sd").replace("void vertex() {\n", "uniform float stream = 0.0;\nuniform float swing = 1.0;\nvoid vertex() {\n" + FoxRig.SWAY)
		t.shader = _sway
		t.set_shader_parameter("swing", SWING)
		s.fur = t
	var stream := move_toward(float(s.stream), clampf((sp - 1.5) / 5.0, 0.0, 1.0), dt * 2.5)
	if stream != float(s.stream):
		s.stream = stream
		(s.fur as ShaderMaterial).set_shader_parameter("stream", stream)


## Muerte: el clip, y se queda en el último fotograma (sin volcar el nodo).
static func die(cv: Node3D, at_end := false) -> void:
	var s: Dictionary = cv.get_meta("wolf_glb", {})
	var ap: AnimationPlayer = s.get("ap")
	if ap == null or not ap.has_animation("death"):
		return
	s.dead = true
	ap.play("death", 0.1)
	ap.speed_scale = 1.0
	if at_end:
		ap.seek(ap.get_animation("death").length, true)
	s.cur = "death"


## Pelaje del individuo: tiñe la textura (sin capa de dibujo encima). Marca "skin" para que no se aplique otro.
static func _tint(cv: Node3D, o: Dictionary) -> void:
	var Prof = load("res://scripts/data/creature_profiles.gd")
	var sk: Array = Prof.skin(String(cv.get("kind")), o.get("id", ""))
	cv.set_meta("skin", sk[0] if not sk.is_empty() else "")
	if sk.is_empty() or String(cv.get("kind")) != "lobo":
		return
	var c: Color = TINT.get(String(sk[0]), Color(1, 1, 1))
	for m in cv.get("mats"):
		if m is StandardMaterial3D:
			(m as StandardMaterial3D).albedo_color = c
