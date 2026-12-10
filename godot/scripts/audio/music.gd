## Música (bus «Música»). Banda sonora original de ElevenLabs (assets/audio/music, ver CREDITS_AUDIO.md):
##   menú        «Beyond Reality» en bucle mientras el menú principal está arriba (sfx.gd `menu`, lo pone main.gd)
##   exploración rota entre las pistas sin repetir la última, con silencios naturales (GAP_MIN..GAP_MAX) entre ellas
##   combate     entra cuando hay enemigos alerta cerca durante ENTER_T s seguidos, dura al menos MIN_COMBAT s y sale
##               HOLD s después de la última señal de peligro; luego vuelve la exploración tras un respiro
## Siempre con fundido cruzado entre dos reproductores (deck). Los OGG se reproducen en streaming (AudioStreamOggVorbis
## decodifica al vuelo) y la pista que deja de sonar se suelta (stream = null): en memoria solo las que suenan.
## Sin archivos (pruebas, copia sin audio) se queda la música sintetizada de antes: colchón mus_pad y capa mus_combat.
## La lógica pura (targets, next_mode, pick) no toca el mundo ni w.rnd: tiene su propio RandomNumberGenerator.
extends RefCounted

const TRACKS := {
	"menu": ["res://assets/audio/music/menu/menu_beyond_reality.ogg"],
	"explore": ["res://assets/audio/music/exploration/explore_01_moonlit_glade.ogg",
		"res://assets/audio/music/exploration/explore_02_ashen_road.ogg",
		"res://assets/audio/music/exploration/explore_03_crystal_lake.ogg",
		"res://assets/audio/music/exploration/explore_04_northern_hills.ogg"],
	"combat": ["res://assets/audio/music/combat/combat_01_steel_rush.ogg",
		"res://assets/audio/music/combat/combat_02_blade_dance.ogg",
		"res://assets/audio/music/combat/combat_03_ambush.ogg"],
}
## Ganancia de cada modo (las pistas están a -16 LUFS; el bus «Música» y settings.gd vol_music van encima).
const GAIN := {"menu": 0.56, "explore": 0.42, "combat": 0.5}
## Fundidos (s): entrar en combate es rápido, volver a la calma lento.
const XF_TO_COMBAT := 2.5
const XF_FROM_COMBAT := 6.0
const XF_LOOP := 6.0 # fin de pista → la misma o la siguiente del modo, solapadas
const FADE_MENU_OUT := 4.0
## Silencio entre pistas de exploración (s), y tras el menú o tras un combate antes de que vuelva la música.
const GAP_MIN := 25.0
const GAP_MAX := 70.0
const GAP_AFTER_MENU := 6.0
const GAP_AFTER_COMBAT := 4.0
## Seconds the combat music holds after the last sign of danger.
const HOLD := 8.0
## Peligro seguido necesario para que entre el combate (un vistazo de un lobo no cambia la música).
const ENTER_T := 1.5
const MIN_COMBAT := 14.0

# música sintetizada de reserva (sin archivos)
const PAD_GAIN := 0.42
const COMBAT_GAIN := 0.55
const FADE_IN := 0.5 # per second
const FADE_OUT := 0.18

var sfx = null
var pad: AudioStreamPlayer
var combat: AudioStreamPlayer
var pad_level := 0.0
var combat_level := 0.0
var danger_t := 0.0

## Deck: dos reproductores; `cur` sube hacia su nivel, el otro se apaga y suelta la pista.
var deck: Array[AudioStreamPlayer] = []
var lvl := [0.0, 0.0]
var goal := [0.0, 0.0]
var rate := [1.0, 1.0] # nivel por segundo de cada fundido
var cur := 0
var mode := "" # lo que suena o va a sonar: menu / explore / combat ("" = nada aún)
var track := "" # ruta de la pista de `cur`
var gap_t := 0.0 # silencio que queda antes de la siguiente pista
var seen_t := 0.0 # peligro seguido (ENTER_T)
var combat_t := 0.0 # tiempo en combate (MIN_COMBAT)
var last := {} # modo -> última pista (no repetir)
var night := false
var dungeon := false
var dead := false
var rng := RandomNumberGenerator.new()


func _init(owner_node) -> void:
	sfx = owner_node
	rng.seed = 0x6d75
	if owner_node == null:
		return
	pad = _player(owner_node, "MusicPad")
	combat = _player(owner_node, "MusicCombat")
	for i in 2:
		deck.append(_player(owner_node, "MusicDeck%d" % i))


func _player(owner_node, n: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = n
	p.bus = "Música"
	p.volume_db = -80.0
	owner_node.add_child(p)
	return p


## Pistas de un modo que existen en esta copia del juego.
static func tracks(m: String) -> Array:
	var out := []
	for path in TRACKS.get(m, []):
		if ResourceLoader.exists(path):
			out.append(path)
	return out


## `danger`: enemies alert near the player (sfx.gd counts them). Pure part: the targets (synth fallback).
static func targets(danger: int, night: bool, dungeon: bool, dead: bool) -> Array:
	var p := 1.0
	if night:
		p *= 0.8
	if dungeon:
		p *= 0.7
	var c := 1.0 if danger > 0 and not dead else 0.0
	if c > 0.0:
		p *= 0.6 # the pad steps back under the drums
	return [p, c]


## Qué modo toca ahora (puro). `fighting`: ya suena el combate; `combat_t`: cuánto lleva.
static func next_mode(menu: bool, danger_t: float, seen_t: float, fighting: bool, combat_t: float, dead: bool) -> String:
	if menu:
		return "menu"
	if dead:
		return "explore"
	if fighting:
		return "combat" if danger_t > 0.0 or combat_t < MIN_COMBAT else "explore"
	return "combat" if seen_t >= ENTER_T and danger_t > 0.0 else "explore"


## Una pista del modo distinta de `prev` cuando hay más de una.
static func pick(list: Array, prev: String, r: RandomNumberGenerator) -> String:
	if list.is_empty():
		return ""
	if list.size() == 1:
		return list[0]
	var opts := list.filter(func(p): return p != prev)
	return opts[r.randi() % opts.size()]


## Estado del mundo (sfx.gd update, solo con mundo cargado).
func update(w, dt: float, danger: int, in_dungeon: bool) -> void:
	if danger > 0:
		danger_t = HOLD
		seen_t += dt
	else:
		danger_t = maxf(0.0, danger_t - dt)
		if danger_t <= 0.0:
			seen_t = 0.0
	night = w.is_night()
	dungeon = in_dungeon
	dead = float(w.P.dead) > 0
	if tracks("explore").is_empty() and tracks("combat").is_empty():
		_legacy(dt) # sin banda sonora: el colchón sintetizado de siempre


## Cada fotograma (sfx.gd _process), también en el menú, antes de que exista el mundo.
func tick(dt: float) -> void:
	if deck.is_empty():
		return
	var menu: bool = sfx != null and bool(sfx.menu)
	var fighting := mode == "combat"
	if fighting:
		combat_t += dt
	var want := next_mode(menu, danger_t, seen_t, fighting, combat_t, dead)
	if tracks(want).is_empty() and want != "menu":
		want = mode # sin pistas de ese modo: no cambiar
	if want != mode and want != "":
		_switch(want)
	elif mode != "" and gap_t > 0.0:
		gap_t -= dt
		if gap_t <= 0.0:
			_start(pick(tracks(mode), String(last.get(mode, "")), rng), _xf_in(mode))
	elif mode != "" and track != "":
		var p := deck[cur]
		if p.playing and p.stream != null:
			var left := p.stream.get_length() - p.get_playback_position()
			if left < XF_LOOP:
				_end_of_track()
	_fade(dt)


func _xf_in(m: String) -> float:
	return XF_TO_COMBAT if m == "combat" else (FADE_MENU_OUT if m == "menu" else XF_FROM_COMBAT)


func _switch(want: String) -> void:
	var from := mode
	mode = want
	combat_t = 0.0
	gap_t = 0.0
	if want == "combat":
		_start(pick(tracks("combat"), String(last.get("combat", "")), rng), XF_TO_COMBAT)
		return
	if want == "menu":
		_start(pick(tracks("menu"), "", rng), FADE_MENU_OUT)
		return
	# exploración: tras el menú o el combate, primero un respiro en silencio
	_fade_out_all(FADE_MENU_OUT if from == "menu" else XF_FROM_COMBAT)
	gap_t = GAP_AFTER_MENU if from == "menu" else (GAP_AFTER_COMBAT if from == "combat" else 0.5)
	track = ""


## La pista llega al final: menú y combate siguen (la misma o otra) solapadas; la exploración calla un rato.
func _end_of_track() -> void:
	if mode == "explore":
		_fade_out_all(XF_LOOP)
		track = ""
		gap_t = rng.randf_range(GAP_MIN, GAP_MAX)
		return
	_start(pick(tracks(mode), track, rng) if mode == "combat" else track, XF_LOOP)


## Pone `path` en el otro reproductor y cruza los dos en `xf` segundos.
func _start(path: String, xf: float) -> void:
	if path == "":
		return
	var old := cur
	cur = 1 - cur
	var p := deck[cur]
	p.stop()
	p.stream = load(path)
	lvl[cur] = 0.0
	goal[cur] = 1.0
	rate[cur] = 1.0 / maxf(0.1, xf)
	goal[old] = 0.0
	rate[old] = 1.0 / maxf(0.1, xf)
	track = path
	last[mode] = path
	p.volume_db = -80.0
	if sfx != null and sfx.enabled and p.is_inside_tree():
		p.play()


func _fade_out_all(t: float) -> void:
	for i in 2:
		goal[i] = 0.0
		rate[i] = 1.0 / maxf(0.1, t)


func _fade(dt: float) -> void:
	var g: float = GAIN.get(mode, 0.5)
	if mode != "menu":
		g *= (0.8 if night else 1.0) * (0.7 if dungeon else 1.0)
	for i in 2:
		lvl[i] = move_toward(lvl[i], goal[i], rate[i] * dt)
		var p := deck[i]
		if lvl[i] <= 0.001 and goal[i] <= 0.0:
			if p.playing or p.stream != null:
				p.stop()
				p.stream = null # suelta la pista
			continue
		# curva de potencia constante: el cruce no se hunde a mitad
		p.volume_db = linear_to_db(maxf(0.0001, sin(lvl[i] * PI * 0.5) * g))


# ----------------------------------------------------------------------- música sintetizada de reserva
func _legacy(dt: float) -> void:
	var t := targets(1 if danger_t > 0.0 else 0, night, dungeon, dead)
	pad_level = move_toward(pad_level, t[0], (FADE_IN if t[0] > pad_level else FADE_OUT) * dt * 0.5)
	combat_level = move_toward(combat_level, t[1], (FADE_IN if t[1] > combat_level else FADE_OUT) * dt)
	_apply(pad, "mus_pad", pad_level * PAD_GAIN)
	_apply(combat, "mus_combat", combat_level * COMBAT_GAIN)


func _apply(p: AudioStreamPlayer, name: String, gain: float) -> void:
	if p == null:
		return
	if gain <= 0.001:
		if p.playing:
			p.stop()
		return
	if p.stream == null:
		var clips: Array = sfx.banks.get(name, []) if sfx != null else []
		if clips.is_empty():
			return
		p.stream = clips[0]
	p.volume_db = linear_to_db(gain)
	if not p.playing and sfx != null and sfx.enabled and p.is_inside_tree():
		p.play()


func stop_all() -> void:
	for p in [pad, combat]:
		if p != null:
			p.stop()
	for i in deck.size():
		deck[i].stop()
		deck[i].stream = null
		lvl[i] = 0.0
		goal[i] = 0.0
	pad_level = 0.0
	combat_level = 0.0
	mode = ""
	track = ""
	gap_t = 0.0
