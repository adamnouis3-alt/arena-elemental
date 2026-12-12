## Cinemáticas de combate (petición del dueño, no está en la referencia). Solo cámara y ritmo, nada de la
## simulación cambia salvo la velocidad a la que main.gd la avanza durante la cámara lenta:
##   - remate de un enemigo fuerte (épico o mejor, jefe de raza) cerca del jugador: cámara lenta corta, zoom y
##     la cámara mira un poco hacia el cuerpo;
##   - jefe derrotado: cámara lenta larga, la cámara gira alrededor del jefe y bandas negras de cine;
##   - golpe potente que acierta (hstop "big"), rotura de guardia y parada perfecta: golpe de zoom;
##   - ulti lanzada: la cámara se aleja y sube para ver la explosión entera, con bandas de cine.
## En cooperativo no hay cámara lenta (los demás siguen a su ritmo); el resto sí.
## Uso (main.gd): cine.read(world.events, world.P, coop_on) antes de limpiar los eventos; world.sim(dt * cine.time_k);
## en la cámara de tercera persona cine.apply(...) devuelve el ajuste de distancia, fov, giro y punto de mira.
extends Node

const KILL_T := 0.9 # remate: duración de la cámara lenta (s reales)
const KILL_K := 0.3 # … velocidad del mundo
const BOSS_T := 2.2
const BOSS_K := 0.18
const BOSS_ORBIT := 0.9 # rad que gira la cámara alrededor del jefe
const ULTI_T := 1.8
const PUNCH := {"big": 7.0, "break": 6.0, "perfect": 5.0}
const BAR_H := 0.1 # alto de cada banda (fracción de la pantalla)

var t := 0.0 # tiempo real desde que empezó la cinemática actual
var dur := 0.0
var kind := "" # "", "kill", "boss", "ulti"
var focus := Vector3.ZERO
var time_k := 1.0
var punch := 0.0 # grados de fov que se quitan (zoom) y se van soltando
var _bars: Array = []
var _layer: CanvasLayer


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	for i in 2:
		var r := ColorRect.new()
		r.color = Color(0, 0, 0, 1)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.anchor_right = 1.0
		_layer.add_child(r)
		_bars.append(r)
	_place_bars(0.0)


## Lee los eventos de este frame del mundo (antes de que main.gd los borre).
func read(events: Array, P, coop_on: bool) -> void:
	for ev in events:
		if ev.get("_net", false):
			continue
		match String(ev.get("k", "")):
			"kill_cam":
				var p: Vector3 = ev.get("p", P.pos)
				if bool(ev.get("boss", false)):
					_start("boss", p, BOSS_T)
				elif kind != "boss" and p.distance_to(P.pos) < 18.0:
					_start("kill", p, KILL_T)
			"hstop":
				if String(ev.get("by", "")) == "P" or String(ev.get("to", "")) == "P":
					punch = maxf(punch, float(PUNCH.get(String(ev.get("s", "")), 0.0)))
			"cast": # solo la ulti propia (bp = donde estaba quien la lanzó)
				var bp: Vector3 = ev.get("bp", Vector3.INF)
				if int(ev.get("tier", 0)) == 2 and kind == "" and bp.distance_to(P.pos) < 3.0:
					_start("ulti", ev.get("T", P.pos), ULTI_T)
	if coop_on and kind != "ulti":
		time_k = 1.0


func _start(k: String, p: Vector3, d: float) -> void:
	kind = k
	focus = p
	t = 0.0
	dur = d


## Avanza con el tiempo REAL (no el de la cámara lenta). Devuelve la velocidad del mundo para este frame.
func step(dt: float, coop_on: bool) -> float:
	punch = maxf(0.0, punch - dt * 22.0)
	if kind == "":
		time_k = 1.0
		_place_bars(move_toward(_bar_k, 0.0, dt * 4.0))
		return 1.0
	t += dt
	var u := clampf(t / dur, 0.0, 1.0)
	match kind:
		"kill":
			time_k = lerpf(KILL_K, 1.0, smoothstep(0.55, 1.0, u))
		"boss":
			time_k = lerpf(BOSS_K, 1.0, smoothstep(0.7, 1.0, u))
		_:
			time_k = 1.0
	if coop_on:
		time_k = 1.0
	var want_bars := 1.0 if (kind == "boss" or kind == "ulti") and u < 0.85 else 0.0
	_place_bars(move_toward(_bar_k, want_bars, dt * 4.0))
	if t >= dur:
		kind = ""
		time_k = 1.0
	return time_k


## Ajustes de la cámara de tercera persona: {dist, fov, yaw, look_k, look}. look_k = cuánto mira hacia `look`.
func cam() -> Dictionary:
	var r := {"dist": 0.0, "fov": -punch, "yaw": 0.0, "look_k": 0.0, "look": focus, "up": 0.0}
	if kind == "":
		return r
	var u := clampf(t / dur, 0.0, 1.0)
	var bell := sin(u * PI) # entra y sale suave
	match kind:
		"kill":
			r.fov -= 8.0 * bell
			r.look_k = 0.35 * bell
		"boss":
			r.dist = 2.5 * bell
			r.yaw = BOSS_ORBIT * smoothstep(0.0, 1.0, u) * (1.0 - smoothstep(0.8, 1.0, u))
			r.look_k = 0.7 * bell
			r.up = 1.2 * bell
		"ulti":
			r.dist = 4.5 * bell
			r.up = 2.5 * bell
			r.look_k = 0.4 * bell
	return r


var _bar_k := 0.0
func _place_bars(k: float) -> void:
	_bar_k = k
	if _bars.size() < 2:
		return
	var h := BAR_H * k
	var top: ColorRect = _bars[0]
	var bot: ColorRect = _bars[1]
	top.anchor_top = 0.0
	top.anchor_bottom = h
	bot.anchor_top = 1.0 - h
	bot.anchor_bottom = 1.0
	for b in _bars:
		(b as ColorRect).offset_top = 0
		(b as ColorRect).offset_bottom = 0
		(b as ColorRect).visible = k > 0.001
