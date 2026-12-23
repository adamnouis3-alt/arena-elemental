## Sonido del juego (petición del usuario: el juego no tenía audio). Todo se sintetiza en código
## (recipes.gd sobre synth.gd, portados del sistema de sonido de Oathless, el juego del usuario): no hay
## archivos de audio.
##
## Dos partes en este archivo:
##  1. La llamada central para la simulación:  Sfx.play(w, "nombre", pos[, opts])
##     Una línea en el punto del suceso (combat.gd, projectiles.gd, dungeon_sim.gd, interact.gd…). Solo
##     apunta el sonido en una cola del mundo (meta "sfx_q") si hay una capa de audio escuchando; sin ella
##     (pruebas, simulación sin escena) no hace nada. Nunca usa w.rnd. Las pruebas pueden poner un
##     sumidero: w.set_meta("sfx_sink", Callable) recibe cada llamada (nombre, pos, opts).
##     Sfx.ui("ui_click") para la interfaz (sin mundo).
##  2. El nodo (main.gd lo crea y llama update(world, dt, world.events) antes de vaciar los eventos):
##     - fabrica los clips en un hilo aparte al arrancar (WorkerThreadPool; lo más oído primero) y los
##       convierte en AudioStreamWAV unos pocos por fotograma: sin tirones;
##     - convierte los eventos visuales que la simulación ya emite (w.fx: slash, parry, block, kick, die,
##       horn, sever, explode, cast, pounce, conquest…) en sonidos: también llegan a los clientes co-op;
##     - mira el estado que todos los pares tienen (jugador, jugadores remotos, criaturas: pasos, cascos,
##       saltos, caídas, heridas, muertes, ataques, botín recogido, ventanas): sin tráfico de red nuevo;
##     - sonidos del mundo en 3D (AudioStreamPlayer3D en un grupo de VOICES_3D voces con prioridades y un
##       tope por sonido) y de interfaz en 2D; ambiente (ambience.gd) y música (music.gd).
## Buses: Master → Música, Efectos, Ambiente, Interfaz (ensure_buses; volúmenes en settings.gd).
## En ejecuciones sin pantalla (headless, controlador de audio Dummy) no sintetiza nada y no suena: la
## lógica corre igual (contadores, sumidero) para que las pruebas la comprueben.
extends Node

const Recipes := preload("res://scripts/audio/recipes.gd")
const Ambience := preload("res://scripts/audio/ambience.gd")
const Music := preload("res://scripts/audio/music.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Coop := preload("res://scripts/net/coop.gd")

const BUSES: Array[String] = ["Música", "Efectos", "Ambiente", "Interfaz"]
## bus -> settings.gd key
const BUS_SETTING := {"Música": "vol_music", "Efectos": "vol_sfx", "Ambiente": "vol_ambient", "Interfaz": "vol_ui"}
const VOICES_3D := 24
const VOICES_2D := 8
## At most this many of one sound at once (the oldest is cut).
const MAX_SAME := 3
## Seconds between two starts of the same sound (stops a pile-up in one frame).
const MIN_GAP := 0.045
const MAX_QUEUE := 96
## Clips turned into streams per frame once the worker has built them.
const STREAMS_PER_FRAME := 8
## Entities farther than this from the listener are not watched (m).
const WATCH_R := 70.0
## Petición del usuario: solo suenan las grabaciones nuevas (cuernos, voces, espadas, arco, hechizos y rugidos).
## Sin sintetizador, música, ambiente ni clics; CUT son las grabaciones antiguas que también callan.
## false lo devuelve todo (las pruebas del sonido lo usan).
static var only_recorded := false # apagado (2026-12-10, decisión del responsable de audio): suenan la música, el ambiente y los efectos de ElevenLabs
const CUT := ["step_grass", "coin", "chest_open", "door", "chop", "mine", "key", "splash"]

## Loudness of each sound in dB before its bus (default -6). Steel is loudest; feet and air quiet.
const LEVELS := {
	"swing_slash": -8.0, "swing_light": -9.0, "swing_over": -7.0, "swing_stab": -9.0, "swing_heavy": -6.0, "feint": -9.0,
	"hit_flesh": -4.0, "hit_pierce": -5.0, "hit_blunt": -4.0, "hit_mail": -4.0, "hit_plate": -4.0, "hit_plate_blunt": -4.0,
	"hit_stone": -4.0, "hit_ghost": -6.0, "glance": -7.0,
	"block": -3.0, "parry": -2.0, "parry_perfect": -1.0, "gbreak": -1.0, "shield_block": -3.0, "kick": -5.0,
	"sever": -3.0, "fall": -8.0, "stun": -10.0,
	"v_pain0": -9.0, "v_pain_big0": -8.0, "v_death0": -6.0, "v_effort0": -14.0, "v_attack0": -12.0, "v_cry0": -9.0,
	"v_pain1": -11.0, "v_pain_big1": -10.0, "v_death1": -8.0, "v_effort1": -15.0, "v_attack1": -12.0, "v_cry1": -10.0,
	"bow_draw": -12.0, "bow_release": -6.0, "arrow_fly": -16.0, "arrow_hit": -6.0, "throw_whoosh": -9.0, "thunk": -7.0,
	"clatter": -9.0, "nock": -12.0, "pickup_weapon": -10.0,
	"spell_charge": -14.0, "spell_shield": -9.0, "shield_hit": -8.0, "set_element": -14.0,
	"step_grass": -19.0, "step_stone": -18.0, "step_wood": -17.0, "step_snow": -18.0, "step_sand": -19.0,
	"step_water": -16.0, "jump": -16.0, "land": -13.0, "land_hard": -8.0, "roll": -12.0, "vault": -11.0,
	"climb": -15.0, "splash": -8.0, "swim": -14.0, "dash": -12.0, "whoosh_air": -10.0,
	"hoof": -12.0, "hoof_soft": -13.0, "paw": -18.0, "saddle": -11.0, "snort": -12.0, "neigh": -8.0,
	"wolf_howl": -5.0, "wolf_growl": -9.0, "wolf_yelp": -9.0, "wolf_death": -8.0, "wolf_bite": -8.0,
	"bear_roar": -4.0, "bear_growl": -8.0, "bear_swipe": -7.0, "bear_hit": -8.0, "bear_death": -6.0,
	"boar_squeal": -9.0, "boar_grunt": -10.0, "boar_charge": -8.0, "boar_death": -8.0,
	"deer_alarm": -9.0, "deer_death": -10.0,
	"dragon_roar": -2.0, "dragon_growl": -6.0, "dragon_hit": -6.0, "dragon_death": -3.0,
	"wingbeat": -6.0, "flame": -3.0, "inhale": -7.0, "bite": -4.0,
	"wyvern_screech": -4.0, "spider_hiss": -9.0, "spider_chitter": -12.0,
	"goblin_grunt": -11.0, "goblin_cry": -8.0, "goblin_hurt": -10.0, "goblin_death": -9.0,
	"orc_grunt": -10.0, "orc_cry": -7.0, "orc_hurt": -9.0, "orc_death": -8.0,
	"horn": -3.0, "spectral_wail": -7.0, "golem_rumble": -8.0, "eat": -12.0,
	"chest_open": -7.0, "door": -5.0, "key": -8.0, "coin": -10.0, "pickup": -12.0, "craft": -7.0, "build": -7.0,
	"unbuild": -6.0, "level_up": -6.0, "ui_click": -9.0, "ui_open": -14.0, "ui_close": -15.0,
	"pounce": -4.0, "struggle": -6.0, "mash": -11.0, "bleed": -14.0, "conquest": -8.0, "tame": -8.0,
	"chop": -6.0, "mine": -6.0, "gather": -10.0, "drink": -10.0,
	"rock_fall": -4.0, "spikes": -5.0, "trap_click": -8.0, "boom": -2.0, "fire_burst": -4.0,
	"bird_chirp": -20.0, "bird_trill": -21.0, "owl": -18.0, "drip": -18.0, "thunder": -4.0,
	# sonidos nuevos (solo como archivo, ElevenLabs)
	"crit": -4.0, "draw_weapon": -11.0, "sheath_weapon": -12.0, "portal": -7.0, "ui_hover": -14.0,
	"ui_confirm": -12.0, "radial_open": -12.0, "equip": -11.0, "mail": -10.0, "quest_complete": -6.0,
	"skill_unlock": -7.0, "world_enter": -6.0,
}
## Sounds that exist only as files (ElevenLabs, no recipe): if a copy lacks the file, they stay silent.
const FILE_ONLY := ["crit", "draw_weapon", "sheath_weapon", "portal", "ui_hover", "ui_confirm", "radial_open", "equip",
	"mail", "quest_complete", "skill_unlock", "world_enter"]
## How far a sound carries (m; default 55).
const RANGE := {"horn": 280.0, "wolf_howl": 220.0, "dragon_roar": 240.0, "dragon_death": 200.0, "wyvern_screech": 180.0,
	"bear_roar": 120.0, "boom": 170.0, "impact_rayo": 200.0, "thunder": 600.0, "spectral_wail": 90.0, "flame": 100.0,
	"wingbeat": 90.0, "dragon_growl": 100.0, "dragon_hit": 120.0, "inhale": 90.0, "goblin_cry": 80.0, "orc_cry": 90.0,
	"rock_fall": 60.0, "door": 60.0, "neigh": 80.0, "impact_fuego": 110.0, "impact_oscuridad": 100.0,
	"impact_tierra": 90.0, "step_grass": 25.0, "step_stone": 25.0, "step_wood": 25.0, "step_snow": 25.0,
	"step_sand": 25.0, "step_water": 30.0, "paw": 18.0, "bird_chirp": 45.0, "bird_trill": 45.0, "owl": 80.0,
	"drip": 30.0, "bleed": 12.0, "mash": 20.0}
## Distance at which a sound starts to fall off (m; default 5): loud far-carrying things are big.
const UNIT := {"horn": 40.0, "wolf_howl": 25.0, "dragon_roar": 35.0, "dragon_death": 30.0, "wyvern_screech": 25.0,
	"bear_roar": 14.0, "boom": 25.0, "impact_rayo": 30.0, "thunder": 200.0, "flame": 14.0, "wingbeat": 12.0,
	"goblin_cry": 10.0, "orc_cry": 12.0, "owl": 15.0}
## Who steals a voice from whom (default 3).
const PRIORITY := {"step_grass": 0, "step_stone": 0, "step_wood": 0, "step_snow": 0, "step_sand": 0, "step_water": 0,
	"paw": 0, "hoof": 1, "hoof_soft": 1, "bird_chirp": 0, "bird_trill": 0, "owl": 0, "drip": 0, "arrow_fly": 1,
	"climb": 1, "swim": 1, "jump": 1, "bleed": 1,
	"v_pain0": 7, "v_pain_big0": 8, "v_death0": 9, "parry": 7, "parry_perfect": 8, "block": 7, "gbreak": 8,
	"hit_flesh": 6, "hit_mail": 6, "hit_plate": 6, "horn": 8, "dragon_roar": 8, "pounce": 9, "struggle": 9,
	"level_up": 9, "conquest": 8, "thunder": 6, "crit": 7, "quest_complete": 9, "skill_unlock": 8, "world_enter": 9}
## Sounds that go to another bus than «Efectos».
const BUS_OF := {"ui_click": "Interfaz", "ui_open": "Interfaz", "ui_close": "Interfaz", "level_up": "Interfaz",
	"set_element": "Interfaz", "conquest": "Interfaz", "coin": "Interfaz", "pickup": "Interfaz",
	"bird_chirp": "Ambiente", "bird_trill": "Ambiente", "owl": "Ambiente", "drip": "Ambiente", "thunder": "Ambiente",
	"ui_hover": "Interfaz", "ui_confirm": "Interfaz", "radial_open": "Interfaz", "equip": "Interfaz",
	"mail": "Interfaz", "quest_complete": "Interfaz", "skill_unlock": "Interfaz", "world_enter": "Interfaz"}

## What each creature sounds like: kind -> {what: [sound, pitch]}. what: attack, hurt, death, cry.
const VOICE := {
	"lobo": {"attack": ["wolf_growl", 1.0], "hurt": ["wolf_yelp", 1.0], "death": ["wolf_death", 1.0], "bite": ["wolf_bite", 1.0]},
	"alfa": {"attack": ["wolf_growl", 0.75], "hurt": ["wolf_yelp", 0.7], "death": ["wolf_death", 0.7], "bite": ["wolf_bite", 0.8]},
	"oso": {"attack": ["bear_growl", 1.0], "hurt": ["bear_hit", 1.0], "death": ["bear_death", 1.0], "bite": ["bear_swipe", 1.0]},
	"jabali": {"attack": ["boar_grunt", 1.0], "hurt": ["boar_squeal", 1.0], "death": ["boar_death", 1.0]},
	"jabali_acorazado": {"attack": ["boar_grunt", 0.85], "hurt": ["boar_squeal", 0.85], "death": ["boar_death", 0.85]},
	"ciervo": {"hurt": ["deer_alarm", 1.0], "death": ["deer_death", 1.0], "cry": ["deer_alarm", 1.0]},
	"caballo": {"attack": ["snort", 1.0], "hurt": ["neigh", 1.1], "death": ["neigh", 0.75]},
	"arana": {"attack": ["spider_hiss", 1.0], "hurt": ["spider_chitter", 1.0], "death": ["spider_hiss", 0.75]},
	"escorpion": {"attack": ["spider_chitter", 0.8], "hurt": ["spider_hiss", 1.2], "death": ["spider_hiss", 0.7]},
	"wyvern": {"attack": ["wyvern_screech", 1.0], "hurt": ["wyvern_screech", 1.2], "death": ["dragon_death", 1.6], "cry": ["wyvern_screech", 0.92]},
	"wyvern_gris": {"attack": ["wyvern_screech", 1.05], "hurt": ["wyvern_screech", 1.2], "death": ["dragon_death", 1.6], "cry": ["wyvern_screech", 0.92]},
	"dragon_negro": {"attack": ["dragon_growl", 1.0], "hurt": ["dragon_hit", 1.0], "death": ["dragon_death", 1.0], "bite": ["bite", 1.0]},
	"espectro": {"attack": ["spectral_wail", 1.25], "hurt": ["hit_ghost", 1.0], "death": ["spectral_wail", 0.8]},
	"caballero_espectral": {"attack": ["spectral_wail", 1.0], "hurt": ["hit_ghost", 0.8], "death": ["spectral_wail", 0.65]},
	"jinete_espectral": {"attack": ["spectral_wail", 1.1], "hurt": ["hit_ghost", 0.9], "death": ["spectral_wail", 0.7], "cry": ["spectral_wail", 1.0]},
	"heraldo_sombra": {"attack": ["spectral_wail", 0.85], "hurt": ["hit_ghost", 0.7], "death": ["spectral_wail", 0.55], "cry": ["spectral_wail", 0.82]},
	"titan": {"attack": ["bear_growl", 0.55], "hurt": ["bear_hit", 0.55], "death": ["bear_death", 0.5]},
	"golem": {"attack": ["golem_rumble", 1.0], "hurt": ["golem_rumble", 1.3], "death": ["rock_fall", 1.0]},
}

## The audio layer that is playing now (null in headless runs without one): Sfx.ui() goes here.
static var live = null

## True: synthesize and play. False (headless / Dummy driver): logic only, silent.
var enabled := false
## Tests: called with (sound, pos, opts) for every sound the layer resolves.
var sink := Callable()
## How many times each sound was asked for, and how many found nothing to play.
var play_counts := {}
var missed := 0
## sound -> Array[AudioStreamWAV]
var banks := {}
var _sampled := {} # sounds that came from files (samples.gd)
## True while the main menu is up (main.gd sets it every frame): music.gd plays the menu theme.
var menu := false
var clips_built := 0
var synth_usec := 0
var amb = null # ambience.gd
var music = null # music.gd
var listener_pos := Vector3.ZERO
var danger := 0 # alerted enemies near the player (music.gd)

var _pool3: Array[AudioStreamPlayer3D] = []
var _pool2: Array[AudioStreamPlayer] = []
var _info := {} # player -> [sound, priority, start clock, end clock]
var _last_start := {} # sound -> clock
var _clock := 0.0
var _later: Array = [] # [seconds, sound, pos, opts]
var _jobs: Array = [] # [sound, variation] for the worker, in order
var _built: Array = [] # [sound, buffer, rate] waiting to become streams
var _mutex := Mutex.new()
var _task := -1
var _stop := false
var _conv = null # recipes.gd instance used on this thread for to_stream
var _rng := RandomNumberGenerator.new()
var _w = null
var _ps := {} # local player snapshot
var _ents := {} # ent id -> snapshot
var _remotes := {} # remote id -> snapshot
var _loot := {} # loot id -> [pos, item]
var _clean_t := 0.0
var _cry_t := 0.0
var _ui_open := false
var _pinned := false
var _flash := 0.0
var _n_flights := 0
var _n_arrows := 0
var _n_orbs := 0


# ======================================================================= static API (simulation side)
## The one call the simulation makes: queues `name` at `pos` (Vector3, or null = not placed) for the audio
## layer. `opts`: pitch, db, and per-sound extras (hit: kind, e). No-op when nothing listens.
static func play(w, name: String, pos = null, opts: Dictionary = {}) -> void:
	if w == null:
		return
	if w.has_meta("sfx_sink"):
		var s = w.get_meta("sfx_sink")
		if s is Callable and (s as Callable).is_valid():
			(s as Callable).call(name, pos, opts)
	if not w.has_meta("sfx_q"):
		return
	var q: Array = w.get_meta("sfx_q")
	if q.size() >= MAX_QUEUE:
		q.pop_front()
	q.append([name, pos, opts])


## Interface sounds (menus, windows): 2D, no world needed.
static func ui(name: String = "ui_click") -> void:
	if live != null and is_instance_valid(live):
		live.emit(name)


## True if the playing layer has clips for `name` (a file-only sound may be missing in a copy without audio).
static func has_clip(name: String) -> bool:
	return live != null and is_instance_valid(live) and live.banks.has(name)


## True where there is nothing to hear (headless runs, the Dummy audio driver).
static func silent_host() -> bool:
	return DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() == "Dummy"


## Creates the four buses under Master if missing (idempotent). The dungeon reverb sits on «Efectos», off.
static func ensure_buses() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) >= 0:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, b)
		AudioServer.set_bus_send(i, "Master")
		if b == "Efectos":
			var rv := AudioEffectReverb.new()
			rv.room_size = 0.55
			rv.damping = 0.6
			rv.wet = 0.22
			rv.dry = 1.0
			AudioServer.add_bus_effect(i, rv)
			AudioServer.set_bus_effect_enabled(i, 0, false)


## Settings (settings.gd): bus volumes 0..1 (0 mutes).
static func apply_volumes(s: Dictionary) -> void:
	ensure_buses()
	for b in BUSES:
		var i := AudioServer.get_bus_index(b)
		var v := clampf(float(s.get(BUS_SETTING[b], 1.0)), 0.0, 1.0)
		AudioServer.set_bus_volume_db(i, -80.0 if v <= 0.001 else linear_to_db(v))
		AudioServer.set_bus_mute(i, v <= 0.001)


# ======================================================================= node
func _init(force: bool = false) -> void:
	name = "Sfx"
	enabled = force or not silent_host()
	_rng.seed = 0xa0d10
	_conv = Recipes.new()


func _ready() -> void:
	ensure_buses()
	for i in VOICES_3D:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size = 5.0
		p.max_distance = 55.0
		p.panning_strength = 0.9
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		p.bus = "Efectos"
		add_child(p)
		_pool3.append(p)
	for i in VOICES_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "Interfaz"
		add_child(p)
		_pool2.append(p)
	if not only_recorded:
		amb = Ambience.new(self)
		music = Music.new(self)
	live = self
	if enabled:
		load_samples()
		if not only_recorded:
			start_building()
	if is_inside_tree():
		get_tree().node_added.connect(_on_node_added)
		_hook_buttons(get_tree().root)


func _exit_tree() -> void:
	_stop = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if live == self:
		live = null


# ----------------------------------------------------------------------- building
## Every [sound, variation], most needed first.
static func job_list() -> Array:
	var jobs := []
	for n in Recipes.all_names():
		for v in Recipes.variations(n):
			jobs.append([n, v])
	return jobs


## Starts the worker thread that synthesizes every clip (scripts are already loaded on this thread).
func start_building() -> void:
	if _task >= 0:
		return
	Recipes.noise_table() # the shared noise table, made here (static, not thread-safe to create)
	_jobs = job_list()
	_task = WorkerThreadPool.add_task(_work, false, "sfx synth")


func _work() -> void:
	var rec = Recipes.new()
	for job in _jobs:
		if _stop:
			return
		var t0 := Time.get_ticks_usec()
		var buf: PackedFloat32Array = rec.build(job[0], job[1])
		_mutex.lock()
		_built.append([job[0], buf, rec.rate])
		synth_usec += Time.get_ticks_usec() - t0
		_mutex.unlock()


## Recorded sounds (samples.gd) go into the banks before the synthesized ones.
func load_samples() -> void:
	var got: Dictionary = load("res://scripts/audio/samples.gd").load_all()
	for name in got:
		if not (only_recorded and name in CUT):
			banks[name] = got[name]
			_sampled[name] = true


## Builds every clip now, on this thread (tests and tools).
func prepare_all() -> void:
	load_samples()
	Recipes.noise_table()
	var rec = Recipes.new()
	for job in job_list():
		if banks.has(job[0]) and (banks[job[0]] as Array).size() > int(job[1]):
			continue
		var buf: PackedFloat32Array = rec.build(job[0], job[1])
		_add_stream(job[0], buf, rec.rate)


func is_ready() -> bool:
	return clips_built >= job_list().size()


## Waits for the worker and turns everything it built into streams (tests and tools).
func finish_building() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	while not _built.is_empty():
		_take_built()


func _take_built() -> void:
	if _built.is_empty():
		return
	_mutex.lock()
	var n := mini(STREAMS_PER_FRAME, _built.size())
	var got := _built.slice(0, n)
	_built = _built.slice(n)
	_mutex.unlock()
	for b in got:
		_add_stream(b[0], b[1], b[2])
	if _task >= 0 and _built.is_empty() and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _add_stream(sound: String, buf: PackedFloat32Array, r: int) -> void:
	_conv.rate = r
	var st: AudioStreamWAV = _conv.to_stream(buf, Recipes.is_loop(sound))
	clips_built += 1
	if _sampled.has(sound):
		return # hay grabación (samples.gd): el sintético no se mezcla con ella
	if not banks.has(sound):
		banks[sound] = []
	(banks[sound] as Array).append(st)


# ----------------------------------------------------------------------- playing
func _process(delta: float) -> void:
	_clock += delta
	_take_built()
	if music != null:
		music.tick(delta) # menú, exploración y combate con fundidos (también antes de que exista el mundo)
	for k in range(_later.size() - 1, -1, -1):
		_later[k][0] -= delta
		if _later[k][0] <= 0.0:
			var job: Array = _later[k]
			_later.remove_at(k)
			emit(job[1], job[2], job[3])


func later(seconds: float, sound: String, pos = null, opts: Dictionary = {}) -> void:
	_later.append([seconds, sound, pos, opts])


## Plays a sound now: `pos` Vector3 = in the world (3D), null = interface (2D). opts: pitch, db, prio, bus,
## exact (no random pitch). Returns true if a voice took it.
func emit(sound: String, pos = null, opts: Dictionary = {}) -> bool:
	play_counts[sound] = int(play_counts.get(sound, 0)) + 1
	if sink.is_valid():
		sink.call(sound, pos, opts)
	if not enabled or not banks.has(sound) or not is_inside_tree():
		missed += 1
		return false
	if _clock - float(_last_start.get(sound, -1.0)) < MIN_GAP:
		return false
	var cfg: String = load("res://scripts/audio/samples.gd").base(sound) # a recorded variant uses its base's settings
	var range_m: float = RANGE.get(cfg, 55.0)
	if pos != null and (pos as Vector3).distance_to(listener_pos) > range_m:
		return false
	var prio: int = int(opts.get("prio", PRIORITY.get(cfg, 3)))
	var p = _voice(pos != null, sound, prio)
	if p == null:
		missed += 1
		return false
	var clips: Array = banks[sound]
	p.stream = clips[_rng.randi() % clips.size()]
	var pitch := float(opts.get("pitch", 1.0))
	if not opts.get("exact", false):
		pitch *= _rng.randf_range(0.95, 1.05)
	p.pitch_scale = clampf(pitch, 0.3, 3.0)
	p.volume_db = float(LEVELS.get(cfg, -6.0)) + float(opts.get("db", 0.0))
	p.bus = String(opts.get("bus", BUS_OF.get(cfg, "Efectos" if pos != null else "Interfaz")))
	if pos != null:
		var p3 := p as AudioStreamPlayer3D
		p3.max_distance = range_m
		p3.unit_size = float(UNIT.get(cfg, 5.0))
		p3.global_position = pos
	p.play()
	_last_start[sound] = _clock
	_info[p] = [sound, prio, _clock, _clock + p.stream.get_length() / p.pitch_scale]
	return true


## A free voice, or the oldest of the same sound past MAX_SAME, or the oldest of lower priority.
func _voice(world: bool, sound: String, prio: int):
	var pool: Array = _pool3 if world else _pool2
	var same := 0
	var oldest_same = null
	for p in pool:
		if busy(p) and _info[p][0] == sound:
			same += 1
			if oldest_same == null or float(_info[p][2]) < float(_info[oldest_same][2]):
				oldest_same = p
	if same >= MAX_SAME and oldest_same != null:
		oldest_same.stop()
		_info.erase(oldest_same)
		return oldest_same
	var victim = null
	for p in pool:
		if not busy(p):
			return p
		var inf: Array = _info[p]
		if int(inf[1]) <= prio and (victim == null or float(inf[2]) < float(_info[victim][2])):
			victim = p
	if victim != null:
		victim.stop()
		_info.erase(victim)
	return victim


## True while a voice is still sounding (judged by the clip's length on our own clock).
func busy(p) -> bool:
	return _info.has(p) and _clock < float(_info[p][3])


## Voices sounding now (world, interface).
func voices_busy() -> Array:
	var a := 0
	for p in _pool3:
		if busy(p):
			a += 1
	var b := 0
	for p in _pool2:
		if busy(p):
			b += 1
	return [a, b]


func stop_all() -> void:
	for p in _pool3:
		p.stop()
	for p in _pool2:
		p.stop()
	_info.clear()
	_later.clear()
	if amb != null:
		amb.stop_all()
	if music != null:
		music.stop_all()


func set_reverb(on: bool) -> void:
	var i := AudioServer.get_bus_index("Efectos")
	if i >= 0 and AudioServer.get_bus_effect_count(i) > 0:
		AudioServer.set_bus_effect_enabled(i, 0, on)


# ----------------------------------------------------------------------- interface clicks
func _on_node_added(n: Node) -> void:
	if n is BaseButton:
		_hook_button(n as BaseButton)


func _hook_buttons(n: Node) -> void:
	if n is BaseButton:
		_hook_button(n as BaseButton)
	for c in n.get_children():
		_hook_buttons(c)


func _hook_button(b: BaseButton) -> void:
	if not b.pressed.is_connected(_on_button):
		b.pressed.connect(_on_button)
	if not b.mouse_entered.is_connected(_on_hover):
		b.mouse_entered.connect(_on_hover.bind(b))


## Pasar el ratón por un botón: un toque rúnico suave. Sin archivo ui_hover, el clic más agudo y algo más bajo.
func _on_hover(b: BaseButton) -> void:
	if not is_instance_valid(b) or b.disabled or not b.is_visible_in_tree():
		return
	if banks.has("ui_hover"):
		emit("ui_hover")
	else:
		emit("ui_click", null, {"pitch": 1.35, "db": -2.0, "exact": true})


func _on_button() -> void:
	emit("ui_click")


# ======================================================================= per frame (main.gd)
## Call after world.sim(dt) and before world.events.clear().
func update(w, dt: float, events: Array) -> void:
	if w == null:
		return
	if not is_same(_w, w):
		_w = w
		_ps.clear()
		_ents.clear()
		_remotes.clear()
		_loot.clear()
	if not w.has_meta("sfx_q"):
		w.set_meta("sfx_q", [])
	listener_pos = _listener(w)
	var q: Array = w.get_meta("sfx_q")
	for item in q:
		dispatch(w, String(item[0]), item[1], item[2])
	q.clear()
	for ev in events:
		on_event(w, ev)
	_watch_player(w, dt)
	_watch_remotes(w, dt)
	_watch_ents(w, dt)
	_watch_says(w)
	_watch_world(w, dt)
	if amb != null:
		amb.update(w, dt, listener_pos)
	if music != null:
		music.update(w, dt, danger, amb != null and amb.in_dungeon)


## Las viñetas de orcos, enanos, hombres, elfos y elfos oscuros se oyen: cada una nueva toca su frase (voice_lines.gd). También en los invitados.
var _said := {}


func _watch_says(w) -> void:
	if not w.has_meta("rw"):
		return
	var live := {}
	for x in (w.get_meta("rw") as Dictionary).get("says", []):
		var key := String(x.id) + "|" + String(x.n)
		live[key] = true
		if _said.has(key):
			continue
		var e = w.find_ent(String(x.id))
		if e == null:
			continue
		var fac: String = load("res://scripts/sim/race_wars.gd").fac_of(e)
		if fac == "" and String(e.kind).ends_with("_colina"): # el capitán y los soldados en los invitados
			fac = "colina"
		if String(e.kind) == "caballero_colina": # el rey de los hombres tiene voz propia
			fac = "rey"
		var snd: String = load("res://scripts/data/voice_lines.gd").sound(fac, String(x.n), String(x.id))
		if snd != "": # cada individuo, un pelín más agudo o grave
			emit(snd, e.pos + Vector3(0, 1.6, 0), {"pitch": 0.95 + float(absi(hash(String(x.id))) % 11) / 100.0})
	_said = live


func _listener(w) -> Vector3:
	if is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null and cam.is_inside_tree():
			return cam.global_position
	return w.P.pos


# ----------------------------------------------------------------------- simulation hooks
## A queued Sfx.play(): a sound name, or one of the words that pick the sound here (hit, creature).
func dispatch(w, sound: String, pos, opts: Dictionary) -> void:
	match sound:
		"hit":
			_hit(w, pos, opts)
		"creature":
			creature(String(opts.get("kind", "")), String(opts.get("what", "attack")), pos)
		_:
			emit(sound, pos, opts)


## What a creature is clad in when struck: flesh, mail, plate, stone, ghost, scale.
static func armor_of(kind: String) -> String:
	if kind == "golem" or kind == "titan":
		return "stone"
	if kind == "espectro" or kind == "caballero_espectral":
		return "ghost"
	if kind == "dragon_negro" or kind == "wyvern" or kind == "escorpion" or kind == "arana":
		return "scale"
	if kind.ends_with("_esc") or kind.ends_with("_rey") or kind == "orco_jefe" or kind == "jabali_acorazado" \
			or kind.begins_with("enano_") or kind == "guardia_colina":
		return "plate"
	if kind.begins_with("orco") or kind.begins_with("elfo_") or kind.begins_with("delfo_") or kind.ends_with("_gue"):
		return "mail"
	return "flesh"


## A blow landing on a creature (combat.gd hurt): by what it wears and what struck it.
func _hit(w, pos, opts: Dictionary) -> void:
	var e := String(opts.get("e", ""))
	if Recipes.ELEMS.has(e):
		return # the spell's own impact is heard; the creature's cry comes from its state
	var P = w.P
	if float(P.kick_t) > 0.0:
		return # the kick event has its own sound
	var melee: bool = P.atk != null
	var wt := String(P.atk.w) if melee else ""
	var armor := armor_of(String(opts.get("kind", "")))
	var sound := "hit_flesh"
	var pitch := 1.0
	match armor:
		"stone":
			sound = "hit_stone"
		"ghost":
			sound = "hit_ghost"
		"plate":
			sound = "hit_plate_blunt" if wt == "puno" or wt == "mandoble" else "hit_plate"
		"mail":
			sound = "hit_blunt" if wt == "puno" else "hit_mail"
		"scale":
			sound = "hit_plate_blunt"
			pitch = 0.7
		_:
			if not melee:
				sound = "arrow_hit"
			elif wt == "puno":
				sound = "hit_blunt"
			elif wt == "lanza" or wt == "daga" or (melee and String(P.atk.get("ty", P.atk.get("st", ""))) == "pk"):
				sound = "hit_pierce"
	emit(sound, pos, {"pitch": pitch})


## A creature's voice: what = attack, hurt, death, cry (battle cry), bite.
func creature(kind: String, what: String, pos) -> void:
	var v := voice_for(kind, what)
	if v.is_empty():
		return
	if kind == "enano_gue" and banks.has("enano_" + what): # voz propia grabada (samples.gd)
		emit("enano_" + what, pos)
		return
	if what == "cry" and (kind == "jinete_espectral" or kind == "heraldo_sombra") and banks.has("nazgul_voz"):
		emit("nazgul_voz", pos, {"pitch": float(v[1])})
		return
	if kind.begins_with("orco") and banks.has("orco_" + what):
		emit("orco_" + what, pos, {"pitch": float(v[1])})
		return
	emit(String(v[0]), pos, {"pitch": float(v[1])})


## [sound, pitch] for a creature kind and what it does ([] = nothing).
static func voice_for(kind: String, what: String) -> Array:
	if VOICE.has(kind):
		var t: Dictionary = VOICE[kind]
		if t.has(what):
			return t[what]
		if what == "cry" or what == "bite":
			return t.get("attack", [])
		return []
	var pre := ""
	var pitch := 1.0
	if kind.begins_with("gob_"):
		pre = "goblin_"
		pitch = 0.9 if kind == "gob_rey" else 1.0
	elif kind.begins_with("orco"):
		pre = "orc_"
		pitch = 0.88 if kind.ends_with("_rey") or kind == "orco_jefe" else 1.0
	if pre != "":
		var m := {"attack": "grunt", "hurt": "hurt", "death": "death", "cry": "cry", "bite": "grunt"}
		return [pre + String(m.get(what, "grunt")), pitch]
	# people: elves higher, dwarves lower, the rest the second human voice
	pitch = 1.12 if (kind.begins_with("elfo_") or kind.begins_with("delfo_")) else (0.82 if kind.begins_with("enano_") else 1.0)
	if kind == "elfo_rey" or kind == "delfo_rey" or kind == "elfo_cha" or kind == "delfo_cha" or kind == "aldeana_colina":
		pitch = 1.3
	var hm := {"attack": "v_attack1", "hurt": "v_pain1", "death": "v_death1", "cry": "v_cry1", "bite": "v_attack1"}
	if not hm.has(what):
		return []
	return [hm[what], pitch]


## The swing of a weapon type (combat.gd W.t), heavy or not, style "" (slash) / "ov" (overhead) / "pk" (stab).
static func swing_for(wt: String, big: bool, style: String) -> Array:
	var pitch: float = {"daga": 1.15, "puno": 0.8, "mandoble": 0.85, "hacha": 0.95, "lanza": 1.0}.get(wt, 1.0)
	if style == "sl":
		style = ""
	if style == "ov":
		return ["swing_over", pitch]
	if style == "pk":
		return ["swing_stab", pitch]
	if big:
		if wt == "mandoble" or wt == "hacha" or wt == "espada":
			return ["swing_heavy", pitch]
		if wt == "katana" or wt == "lanza" or wt == "elfica":
			return ["swing_stab", pitch * 0.9]
		return ["swing_slash", pitch * 0.9]
	match wt:
		"puno", "daga":
			return ["swing_light", pitch]
		"lanza":
			return ["swing_stab", pitch]
		"hacha":
			return ["swing_over", 1.1]
		"mandoble":
			return ["swing_heavy", pitch]
	return ["swing_slash", pitch]


# ----------------------------------------------------------------------- events (w.fx)
func on_event(w, ev: Dictionary) -> void:
	var k := String(ev.get("k", ""))
	match k:
		"slash":
			var st := ""
			if not ev.get("_net", false) and w.P.atk != null:
				st = String(w.P.atk.get("ty", w.P.atk.get("st", ""))) # melee.gd ty: sl / ov / pk
			var s := swing_for(String(ev.get("w", "")), bool(ev.get("big", false)), st)
			emit(s[0], _v3(ev.get("p")) + Vector3(0, 1.2, 0), {"pitch": s[1]})
			if bool(ev.get("big", false)) and _rng.randf() < 0.5:
				emit("v_attack0" if not ev.get("_net", false) else "v_attack1", _v3(ev.get("p")) + Vector3(0, 1.6, 0))
		"block":
			var p := _v3(ev.get("p"))
			emit("block" if p.distance_to(w.P.pos) < 2.6 else "shield_block", p)
		"parry":
			emit("parry_perfect" if bool(ev.get("perfect", false)) else "parry", _v3(ev.get("p")))
		"gbreak":
			emit("gbreak", _v3(ev.get("p")))
		"kick":
			if bool(ev.get("hit", false)):
				emit("kick", _v3(ev.get("p")))
			else:
				emit("swing_light", _v3(ev.get("p")), {"pitch": 0.75, "db": -3.0})
		"stun":
			emit("stun", _v3(ev.get("p")))
		"feint":
			emit("feint", _v3(ev.get("p")) + Vector3(0, 1.2, 0))
		"wind":
			var o = w.find_ent(String(ev.get("id", "")))
			if o != null:
				creature(String(o.kind), "attack", _v3(ev.get("p")))
		"die":
			var p := _v3(ev.get("p"))
			emit("fall", p)
		"win":
			emit("level_up", null, {"pitch": 0.8})
		"roar":
			_boss_roar(String(ev.get("n", "")), Vector3(float(ev.get("x", 0)), w.P.pos.y, float(ev.get("z", 0))))
		"wyvern_scream":
			creature(String(ev.get("kind", "wyvern")), "cry", _v3(ev.get("p")))
		"howl":
			emit("wolf_howl", _xz(w, ev, 2.0), {"pitch": 0.8})
		"aullido":
			emit("wolf_howl", _xz(w, ev, 1.5))
		"oso_ruge":
			emit("bear_roar", _xz(w, ev, 1.5))
		"dragon_roar":
			var o = w.find_ent(String(ev.get("id", "")))
			if o != null and String(o.kind) == "wyvern":
				emit("wyvern_screech", _xz(w, ev, 4.0))
			else:
				emit("dragon_roar", _xz(w, ev, 4.0))
		"dfire_tele":
			var p := _xz(w, ev, 4.0)
			emit("inhale", p)
			later(maxf(float(ev.get("d", 1.0)) - 0.15, 0.2), "flame", p)
		"boom":
			emit("boom", _xz(w, ev, 0.5))
		"horn":
			var hn := "horn_" + String(ev.get("fac", ""))
			emit(hn if banks.has(hn) else "horn", _v3(ev.get("p", Vector3(float(ev.get("x", 0)), w.P.pos.y, float(ev.get("z", 0))))), {"pitch": _rng.randf_range(0.97, 1.03), "exact": true})
		"sever":
			emit("sever", _v3(ev.get("p")))
		"spike":
			emit("impact_tierra", _xz(w, ev, 0.3), {"pitch": 1.2, "db": -4.0})
		"explode":
			emit("impact_" + _elem(ev.get("e")), _v3(ev.get("p")))
		"strike":
			emit("impact_rayo", _v3(ev.get("p")))
		"chain":
			emit("cast_rayo", _v3(ev.get("b")), {"pitch": 1.3, "db": -6.0})
		"cast":
			var e := _elem(ev.get("e"))
			emit("cast_" + e, _v3(ev.get("o", w.P.pos + Vector3(0, 1.2, 0))), {"pitch": 0.85 if bool(ev.get("big", false)) else 1.0})
		"charge":
			emit("spell_charge", w.P.pos + Vector3(0, 1.2, 0), {"pitch": 1.0 + 0.15 * float(ev.get("tier", 0))})
		"shield":
			emit("spell_shield", w.P.pos + Vector3(0, 1.2, 0))
		"shield_hit":
			emit("shield_hit", w.P.pos + Vector3(0, 1.2, 0))
		"set_el":
			emit("set_element", null, {"pitch": 1.0 + 0.06 * Recipes.ELEMS.find(_elem(ev.get("e")))})
		"tame":
			emit("tame", _v3(ev.get("p")))
		"use_item":
			var it := String(ev.get("item", ""))
			if banks.has("equip") and load("res://scripts/sim/inventory_ops.gd").is_equip(it):
				emit("equip") # ponerse armadura o arma: no se come
				return
			emit("drink" if it.begins_with("pocion") or it == "elixir" or it == "agua" else "eat", w.P.pos + Vector3(0, 1.5, 0))
		"fuse":
			emit("craft", w.P.pos + Vector3(0, 1.0, 0), {"pitch": 1.15})
		"doublejump":
			emit("whoosh_air", _v3(ev.get("p")))
		"tkd": # stealth kill / execution starts (takedowns.gd)
			emit("swing_light" if String(ev.get("s", "")) == "sigilo" else "swing_slash", w.P.pos + Vector3(0, 1.3, 0), {"pitch": 0.85})
		"tkd_kill":
			emit("hit_pierce" if String(ev.get("s", "")) == "sigilo" else "hit_mail", _v3(ev.get("p")), {"db": 3.0})
			emit("crit", _v3(ev.get("p"))) # golpe de gracia
			if String(ev.get("s", "")) == "ejec":
				emit("boom", _v3(ev.get("p")), {"db": -10.0, "pitch": 1.6})
		"exec_ready": # combo long enough for an execution
			emit("pickup_weapon", w.P.pos + Vector3(0, 1.3, 0), {"pitch": 1.2})
		"dash":
			emit("dash", _v3(ev.get("p")))
		"mantle":
			emit("vault", _v3(ev.get("p")))
			if _rng.randf() < 0.5:
				emit("v_effort0", w.P.pos + Vector3(0, 1.6, 0))
		"piece_add":
			emit("build", w.P.pos + Vector3(0, 1.0, 0))
		"piece_remove":
			emit("unbuild", w.P.pos + Vector3(0, 1.0, 0))
		"prj_shot":
			if bool(ev.get("arrow", false)):
				emit("bow_release", _v3(ev.get("p")))
			else:
				emit("v_effort0", w.P.pos + Vector3(0, 1.6, 0))
		"pounce":
			var o = w.find_ent(String(ev.get("id", "")))
			if o != null:
				creature(String(o.kind), "attack", _v3(ev.get("p")) + Vector3(0, 0.8, 0))
			if _v3(ev.get("p")).distance_to(w.P.pos) < 25.0:
				emit("pounce")
		"snort":
			var o = w.find_ent(String(ev.get("id", "")))
			var boar: bool = o != null and String(o.kind).begins_with("jabali")
			emit("boar_charge" if boar else "snort", _v3(ev.get("p")) + Vector3(0, 0.8, 0))
		"mash":
			emit("mash", _v3(ev.get("p")) + Vector3(0, 1.0, 0))
		"bleed":
			emit("bleed", _v3(ev.get("p")))
		"conquest":
			emit("conquest")


func _boss_roar(n: String, at: Vector3) -> void:
	var low := n.to_lower()
	if low.contains("lobo"):
		emit("wolf_howl", at, {"pitch": 0.8})
	elif low.contains("wyvern"):
		emit("wyvern_screech", at)
	elif low.contains("drag"):
		emit("dragon_roar", at)
	elif low.contains("tit"):
		emit("bear_roar", at, {"pitch": 0.6})
	elif low.contains("goblin"):
		emit("goblin_cry", at, {"pitch": 0.9})
	elif low.contains("orco") or low.contains("caudillo"):
		emit("orc_cry", at)
	else:
		emit("bear_roar", at, {"pitch": 0.8})


static func _v3(v) -> Vector3:
	return v if v is Vector3 else Vector3.ZERO


func _xz(w, ev: Dictionary, up: float) -> Vector3:
	var x := float(ev.get("x", 0.0))
	var z := float(ev.get("z", 0.0))
	return Vector3(x, maxf(Terrain.ground(x, z), 0.0) + up, z)


static func _elem(e) -> String:
	var s := String(e) if e != null else ""
	return s if Recipes.ELEMS.has(s) else "fuego"


# ----------------------------------------------------------------------- watching state
## What ground is under a foot: grass, stone, wood, snow, sand, water.
static func surface(w, p: Vector3) -> String:
	var g := Terrain.ground(p.x, p.z)
	if g < 0.2 and p.y < 0.7:
		return "water"
	var d := JS.hypot(p.x, p.z)
	if w != null and w.generated:
		var D: Dictionary = load("res://scripts/world/dungeons.gd").at(w, p)
		if not D.is_empty():
			return "stone"
	if p.y > g + 0.8:
		return "stone" if d < 60.0 else "wood"
	if d < 30.0:
		return "stone"
	var bi := Terrain.biome(p.x, p.z)
	if bi == "tundra":
		return "snow"
	if bi == "desierto":
		return "sand"
	if g > 45.0:
		return "stone"
	return "grass"


## Seconds between two steps at a horizontal speed (m/s).
static func step_period(speed: float) -> float:
	return clampf(1.25 / maxf(speed, 0.1) * 1.6, 0.26, 0.62)


func _watch_player(w, dt: float) -> void:
	var P = w.P
	var s := _ps
	if s.is_empty():
		s.merge({"pos": P.pos, "ground": bool(P.on_ground), "hp": float(P.hp), "dead": float(P.dead) > 0,
			"lvl": int(P.lvl), "bow": float(P.bow_t) >= 0.0, "roll": float(P.roll_t) > 0.0, "swim": bool(P.swim),
			"mount": P.mount != null, "air": 0.0, "step": 0.0, "climb": 0.0, "swim_t": 0.0, "hoof": 0.0, "pain": 0.0})
		return
	var pos: Vector3 = P.pos
	var mv: Vector3 = pos - (s.pos as Vector3)
	var speed := Vector2(mv.x, mv.z).length() / maxf(dt, 1e-4)
	if speed > 40.0:
		speed = 0.0 # a teleport (dungeon door, respawn)
	s.pos = pos
	var dead: bool = float(P.dead) > 0
	var ground: bool = bool(P.on_ground)
	var swim: bool = bool(P.swim)
	var feet := pos + Vector3(0, 0.1, 0)
	s.pain = maxf(0.0, float(s.pain) - dt)
	# hurt, death
	var hp := float(P.hp)
	if dead and not s.dead:
		emit("v_death0", pos + Vector3(0, 1.4, 0))
	elif not dead and hp < float(s.hp) - 0.5 and float(s.pain) <= 0.0:
		emit("v_pain_big0" if float(s.hp) - hp >= 18.0 else "v_pain0", pos + Vector3(0, 1.6, 0))
		s.pain = 0.35
	s.hp = hp
	s.dead = dead
	if int(P.lvl) > int(s.lvl):
		emit("level_up")
	s.lvl = int(P.lvl)
	if dead:
		return
	# mount: saddle, then hooves at the gait of the speed
	var mounted: bool = P.mount != null
	if mounted != bool(s.mount):
		emit("saddle", pos + Vector3(0, 1.0, 0))
	s.mount = mounted
	if mounted:
		_gait(s, String(P.mount.get("kind", "caballo")), feet, speed, dt)
	# jump, land
	if not ground and not swim and not P.fly:
		s.air = float(s.air) + dt
	if bool(s.ground) and not ground and not swim and float(P.vel.y) > 2.0:
		emit("jump", feet)
		if _rng.randf() < 0.3:
			emit("v_effort0", pos + Vector3(0, 1.6, 0))
	if ground and not bool(s.ground) and float(s.air) > 0.3:
		emit("land_hard" if float(s.air) > 1.0 else "land", feet)
		s.step = 0.0
	if ground:
		s.air = 0.0
	s.ground = ground
	# roll, climb, bow
	var rolling: bool = float(P.roll_t) > 0.0
	if rolling and not bool(s.roll):
		emit("roll", feet)
	s.roll = rolling
	if bool(P.climb):
		s.climb = float(s.climb) - dt
		if float(s.climb) <= 0.0:
			s.climb = 0.45
			emit("climb", pos + Vector3(0, 1.0, 0))
	var bow: bool = float(P.bow_t) >= 0.0
	if bow and not bool(s.bow):
		emit("bow_draw", pos + Vector3(0, 1.4, 0))
	s.bow = bow
	# water
	if swim and not bool(s.swim):
		emit("splash", feet)
	s.swim = swim
	if swim:
		s.swim_t = float(s.swim_t) - dt
		if speed > 1.0 and float(s.swim_t) <= 0.0:
			s.swim_t = 0.85
			emit("swim", feet)
		return
	# footsteps
	if ground and not mounted and not P.fly and speed > 0.8 and not rolling:
		s.step = float(s.step) + dt
		if float(s.step) >= step_period(speed):
			s.step = 0.0
			emit("step_" + surface(w, pos), feet, {"db": 2.0 if bool(P.run) else 0.0})
	elif not ground:
		s.step = step_period(maxf(speed, 3.0)) * 0.7 # first step soon after landing


## Hooves (or paws) under a ridden or wandering animal: walk 4 beats, trot 2, gallop 3 quick ones.
func _gait(s: Dictionary, kind: String, feet: Vector3, speed: float, dt: float) -> void:
	if speed < 0.8:
		return
	var sound := "hoof"
	if kind.begins_with("jabali"):
		sound = "hoof_soft"
	elif kind == "lobo" or kind == "oso" or kind == "alfa":
		sound = "paw"
	s.hoof = float(s.get("hoof", 0.0)) - dt
	if float(s.hoof) > 0.0:
		return
	var db := 0.0
	if speed < 4.5: # walk
		s.hoof = 0.32
		emit(sound, feet, {"db": db - 2.0})
	elif speed < 10.0: # trot
		s.hoof = 0.36
		emit(sound, feet, {"db": db})
		later(0.09, sound, feet, {"db": db - 2.0})
	else: # gallop
		s.hoof = 0.42
		emit(sound, feet, {"db": db + 1.0})
		later(0.07, sound, feet, {"db": db - 1.0})
		later(0.14, sound, feet, {"db": db})


func _watch_remotes(w, dt: float) -> void:
	var cn = Coop.of(w)
	if cn == null:
		return
	var seen := {}
	for id in cn.remotes:
		var q: Dictionary = cn.remotes[id]
		var p = q.get("pos")
		if not (p is Vector3):
			continue
		seen[id] = true
		var s: Dictionary = _remotes.get(id, {})
		if s.is_empty():
			_remotes[id] = {"pos": p, "hp": float(q.get("hp", 100.0)), "step": 0.0}
			continue
		var mv: Vector3 = (p as Vector3) - (s.pos as Vector3)
		var speed := Vector2(mv.x, mv.z).length() / maxf(dt, 1e-4)
		s.pos = p
		var hp := float(q.get("hp", 100.0))
		if hp < float(s.hp) - 0.5 and hp > 0.0:
			emit("v_pain1", p + Vector3(0, 1.6, 0))
		elif hp <= 0.0 and float(s.hp) > 0.0:
			emit("v_death1", p + Vector3(0, 1.4, 0))
		s.hp = hp
		if speed > 0.8 and speed < 40.0 and (p as Vector3).distance_to(listener_pos) < 25.0:
			s.step = float(s.step) + dt
			if float(s.step) >= step_period(speed):
				s.step = 0.0
				emit("step_" + surface(w, p), p + Vector3(0, 0.1, 0))
	for id in _remotes.keys():
		if not seen.has(id):
			_remotes.erase(id)


const HOOVED := ["caballo", "ciervo", "jabali", "jabali_acorazado"]
const PAWED := ["lobo", "oso", "alfa"]


## Creatures near the listener: cries when hurt, dying, attacking (pose), alerted (battle cries), deer
## bolting; hooves and paws; and how many are after the player (music).
func _watch_ents(w, dt: float) -> void:
	_cry_t = maxf(0.0, _cry_t - dt)
	var lp := listener_pos
	var P = w.P
	var n_danger := 0
	var steps_left := 6
	for o in w.ents:
		if o.get("gone", false):
			continue
		var pos: Vector3 = o.pos
		var d := pos.distance_to(lp)
		var dp := pos.distance_to(P.pos as Vector3) # danger is measured from the player, not the camera
		if d > WATCH_R and dp > 40.0:
			continue
		var id := String(o.id)
		var kind := String(o.kind)
		var dead := _truthy(o.get("dead", 0))
		var hp := float(o.get("hp", 0.0))
		var pose := int(o.get("pose", 0)) if o.get("pose") else 0
		var aws := int(o.get("aws", 0))
		var ml = o.get("ml")
		var ph := String(ml.get("ph", "")) if ml is Dictionary else ""
		var s: Dictionary = _ents.get(id, {})
		if s.is_empty():
			_ents[id] = {"pos": pos, "hp": hp, "dead": dead, "pose": pose, "aws": aws, "step": 0.0, "tv": 0.0, "t": _clock,
				"alarm": 0.0, "ph": ph}
			continue
		if ph == "rel" and String(s.get("ph", "")) != "rel": # a sword-fighter's blow goes live (duel_ai.gd)
			var ty := String(ml.get("ty", "sl"))
			var sw := swing_for("hacha" if kind.begins_with("orco") or kind.begins_with("enano") else "espada", false, ty)
			emit(sw[0], pos + Vector3(0, 1.2, 0), {"pitch": sw[1]})
		s.ph = ph
		s.t = _clock
		var head := pos + Vector3(0, float(o.get("cy", 0.6)) * 1.5, 0)
		var mv: Vector3 = pos - (s.pos as Vector3)
		var speed := Vector2(mv.x, mv.z).length() / maxf(dt, 1e-4)
		if speed > 40.0:
			speed = 0.0
		s.pos = pos
		s.tv = maxf(0.0, float(s.tv) - dt)
		s.alarm = maxf(0.0, float(s.alarm) - dt)
		if dead and not bool(s.dead):
			creature(kind, "death", head)
		elif not dead and hp < float(s.hp) - 0.5 and float(s.tv) <= 0.0:
			creature(kind, "hurt", head)
			s.tv = 0.6
		if not dead and pose == 1 and int(s.pose) != 1 and float(s.tv) <= 0.0:
			var bite := voice_for(kind, "bite")
			var atk := voice_for(kind, "attack")
			if not bite.is_empty() and (atk.is_empty() or String(bite[0]) != String(atk[0])):
				emit(String(bite[0]), head, {"pitch": float(bite[1])})
			creature(kind, "attack", head)
			s.tv = 0.4
		if not dead and aws == 2 and int(s.aws) != 2 and _cry_t <= 0.0 and not o.get("tame", false) \
				and String(o.get("wrides", "")) == "": # el jinete de lobo grita su frase (wolf_riders.gd)
			_cry_t = 1.2
			creature(kind, "cry", head)
		if kind == "ciervo" and not dead and speed > 7.5 and float(s.alarm) <= 0.0:
			s.alarm = 8.0
			creature(kind, "cry", head)
		if not dead and (kind == "espectro" or kind == "caballero_espectral") and d < 45.0 and float(s.alarm) <= 0.0:
			s.alarm = _rng.randf_range(6.0, 14.0) # a spectre moans now and then
			emit("spectral_wail", head, {"pitch": _rng.randf_range(0.9, 1.15), "db": -3.0})
		if not dead and (kind == "jinete_espectral" or kind == "heraldo_sombra") and d < 45.0 and float(s.alarm) <= 0.0:
			s.alarm = _rng.randf_range(18.0, 32.0) # el jinete espectral habla de vez en cuando
			creature(kind, "cry", head)
		if not dead and (kind == "dragon_negro" or kind == "wyvern") and \
				(speed > 2.0 or pos.y > Terrain.ground(pos.x, pos.z) + 3.0):
			s.wing = float(s.get("wing", 0.0)) - dt
			if float(s.wing) <= 0.0:
				s.wing = 0.85 if kind == "dragon_negro" else 0.55
				emit("wingbeat", head, {"pitch": 1.35 if kind == "wyvern" else 1.0})
		s.hp = hp
		s.dead = dead
		s.pose = pose
		s.aws = aws
		if dead or o.get("ridden", false):
			continue
		# danger: hostile and after someone, close to the player
		if not o.get("tame", false) and not o.get("folk", false) and dp < 40.0 and \
				(o.get("fight", false) or aws == 2 or float(o.get("angry", 0.0)) > 0.0):
			n_danger += 1
		# feet
		if speed > 0.8 and steps_left > 0:
			var hooved := HOOVED.has(kind)
			var reach := 35.0 if hooved else (16.0 if PAWED.has(kind) else 12.0)
			if d < reach:
				steps_left -= 1
				if hooved:
					_gait(s, kind, pos + Vector3(0, 0.1, 0), speed, dt)
				else:
					s.step = float(s.step) + dt
					if float(s.step) >= step_period(speed):
						s.step = 0.0
						if PAWED.has(kind):
							emit("paw", pos + Vector3(0, 0.1, 0), {"pitch": 0.7 if kind == "oso" else 1.0})
						elif float(o.get("r", 0.6)) < 1.0:
							emit("step_" + surface(w, pos), pos + Vector3(0, 0.1, 0), {"db": -3.0})
	if float(P.hurt_t) > 0.0:
		n_danger += 1
	danger = n_danger
	_clean_t -= dt
	if _clean_t <= 0.0:
		_clean_t = 2.0
		for id in _ents.keys():
			if _clock - float(_ents[id].t) > 2.0:
				_ents.erase(id)


static func _truthy(v) -> bool:
	if v == null:
		return false
	if v is bool:
		return v
	if v is int or v is float:
		return float(v) != 0.0
	return true


## The world around: loot picked up, windows opened, pinned, lightning, projectiles leaving.
func _watch_world(w, dt: float) -> void:
	var P = w.P
	# loot picked up next to the player (expired loot is silent)
	var now := {}
	for l in w.loot:
		now[l.id] = true
		_loot[l.id] = [Vector3(float(l.x), float(l.y), float(l.z)), String(l.item)]
	for id in _loot.keys():
		if now.has(id):
			continue
		var rec: Array = _loot[id]
		_loot.erase(id)
		if float(P.dead) <= 0 and JS.hypot(P.pos.x - rec[0].x, P.pos.z - rec[0].z) < 2.5:
			emit("coin" if String(rec[1]) == "oro" else "pickup")
	# windows (inventory, quests, trade)
	var open := bool(w.ui_open)
	if open != _ui_open:
		emit("ui_open" if open else "ui_close")
	_ui_open = open
	# pinned by a creature: the struggle prompt
	var pin = load("res://scripts/sim/afflictions.gd").my_pin(w)
	var pinned: bool = pin != null
	if pinned and not _pinned:
		emit("struggle")
	_pinned = pinned
	# lightning in a storm (weather.gd state, read only)
	var wx = w.get_meta("wx", null) if w.has_meta("wx") else null
	var fl := float(wx.fl) if wx is Dictionary and wx.has("fl") else 0.0
	if fl > 0.0 and _flash <= 0.0:
		var sd := 0.8 # el trueno llega según lo lejos que cayó el rayo (weather.gd strike)
		if wx.has("strike") and float(wx.get("strike_t", 0.0)) > 0.0: sd = Vector2(wx.strike.x - w.P.pos.x, wx.strike.z - w.P.pos.z).length() / 100.0
		later(clampf(sd, 0.05, 1.6), "thunder", null, {"db": 1.0 - 4.0 * clampf(sd, 0.0, 1.6), "bus": "Ambiente"})
	_flash = fl
	# things thrown, shot, cast (projectiles.gd flights, goblin arrows, enemy orbs): all peers see them
	var fl_list: Array = (w.get_meta("prj") as Dictionary).get("fly", []) if w.has_meta("prj") else []
	if fl_list.size() > _n_flights:
		for i in range(_n_flights, fl_list.size()):
			var f: Dictionary = fl_list[i]
			emit("arrow_fly" if bool(f.get("arrow", false)) else "throw_whoosh", _v3(f.get("pos")))
	_n_flights = fl_list.size()
	var arrows: Array = w.arrows if "arrows" in w else []
	if arrows.size() > _n_arrows:
		for i in range(_n_arrows, arrows.size()):
			var a: Dictionary = arrows[i]
			emit("bow_release", _v3(a.get("pos")), {"db": -3.0})
	_n_arrows = arrows.size()
	if w.orbs.size() > _n_orbs:
		for i in range(_n_orbs, w.orbs.size()):
			emit("cast_oscuridad", _v3(w.orbs[i].get("pos")), {"pitch": 1.4, "db": -5.0})
	_n_orbs = w.orbs.size()
