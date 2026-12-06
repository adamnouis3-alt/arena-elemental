## Recetas de todos los sonidos del juego (sin archivos: todo se sintetiza en código con synth.gd).
## build(name, variation) devuelve un clip mono terminado; cada llamada se siembra con el nombre y la
## variación, así el mismo juego siempre suena igual. Basado en sound_recipes.gd de Oathless (el juego del
## usuario): golpes, espadas, pasos, arcos, bestias, dragón y fuego vienen de allí; magia por elemento,
## criaturas propias (goblins, orcos, arañas, espectros, ciervos), cuernos de guerra, mundo, interfaz,
## bucles de ambiente y la música son nuevos.
##
## SOUNDS: nombre -> [prioridad de construcción 0..4, variaciones]. 0 = lo que suena en cada pelea (se
## construye primero), 4 = música. LOOPS: los que se reproducen en bucle.
extends "res://scripts/audio/synth.gd"

const ELEMS: Array[String] = ["fuego", "rayo", "hielo", "veneno", "oscuridad", "viento", "tierra", "luz"]

## Two voices: the player's (0) and other people's (1). Base pitch (Hz) and formant scale.
const TIMBRES: Array[Dictionary] = [
	{"f0": 104.0, "fs": 0.96},
	{"f0": 128.0, "fs": 1.06},
]
const VOICE_SOUNDS := {"attack": 2, "cry": 1, "pain": 3, "pain_big": 2, "death": 2, "effort": 2}

const SOUNDS := {
	# --- combate cuerpo a cuerpo
	"swing_slash": [0, 3], "swing_light": [0, 3], "swing_over": [0, 2], "swing_stab": [0, 3],
	"swing_heavy": [0, 2], "feint": [0, 2],
	"hit_flesh": [0, 3], "hit_pierce": [0, 2], "hit_blunt": [0, 2], "hit_mail": [0, 2], "hit_plate": [0, 2],
	"hit_plate_blunt": [0, 1], "hit_stone": [0, 2], "hit_ghost": [0, 2], "glance": [0, 2],
	"block": [0, 2], "parry": [0, 2], "parry_perfect": [0, 1], "gbreak": [0, 1], "shield_block": [0, 2],
	"kick": [0, 2], "sever": [0, 2], "fall": [1, 2], "stun": [1, 1],
	"v_pain0": [0, 3], "v_pain_big0": [0, 2], "v_death0": [1, 1], "v_effort0": [0, 2], "v_attack0": [1, 2],
	"v_cry0": [2, 1],
	"v_pain1": [2, 2], "v_pain_big1": [2, 1], "v_death1": [2, 1], "v_effort1": [2, 1], "v_attack1": [2, 2],
	"v_cry1": [2, 1],
	# --- a distancia
	"bow_draw": [1, 1], "bow_release": [1, 2], "arrow_fly": [1, 1], "arrow_hit": [1, 2], "throw_whoosh": [1, 2],
	"thunk": [1, 2], "clatter": [1, 1], "nock": [1, 1], "pickup_weapon": [1, 1],
	# --- magia: lanzamiento e impacto por elemento
	"cast_fuego": [1, 2], "impact_fuego": [1, 2], "cast_rayo": [1, 2], "impact_rayo": [1, 2],
	"cast_hielo": [1, 2], "impact_hielo": [1, 2], "cast_veneno": [1, 2], "impact_veneno": [1, 2],
	"cast_oscuridad": [1, 2], "impact_oscuridad": [1, 2], "cast_viento": [1, 2], "impact_viento": [1, 2],
	"cast_tierra": [1, 2], "impact_tierra": [1, 2], "cast_luz": [1, 2], "impact_luz": [1, 2],
	"spell_charge": [1, 1], "spell_shield": [1, 1], "shield_hit": [1, 1], "set_element": [1, 1],
	# --- movimiento
	"step_grass": [0, 4], "step_stone": [0, 4], "step_wood": [1, 3], "step_snow": [1, 3], "step_sand": [1, 3],
	"step_water": [1, 3], "jump": [1, 2], "land": [0, 2], "land_hard": [1, 1], "roll": [1, 2], "vault": [1, 1],
	"climb": [1, 2], "splash": [1, 2], "swim": [1, 3], "dash": [1, 1], "whoosh_air": [1, 1],
	"hoof": [1, 4], "hoof_soft": [1, 3], "paw": [2, 2], "saddle": [2, 1], "snort": [2, 1], "neigh": [2, 2],
	# --- criaturas
	"wolf_howl": [2, 2], "wolf_growl": [2, 2], "wolf_yelp": [2, 2], "wolf_death": [2, 1], "wolf_bite": [2, 2],
	"bear_roar": [2, 2], "bear_growl": [2, 1], "bear_swipe": [2, 2], "bear_hit": [2, 1], "bear_death": [2, 1],
	"boar_squeal": [2, 2], "boar_grunt": [2, 2], "boar_charge": [2, 1], "boar_death": [2, 1],
	"deer_alarm": [2, 2], "deer_death": [2, 1],
	"dragon_roar": [2, 2], "dragon_growl": [2, 1], "dragon_hit": [2, 1], "dragon_death": [2, 1],
	"wingbeat": [2, 2], "flame": [2, 1], "inhale": [2, 1], "bite": [2, 2],
	"wyvern_screech": [2, 2], "spider_hiss": [2, 2], "spider_chitter": [2, 1],
	"goblin_grunt": [2, 3], "goblin_cry": [2, 2], "goblin_hurt": [2, 2], "goblin_death": [2, 1],
	"orc_grunt": [2, 3], "orc_cry": [2, 2], "orc_hurt": [2, 2], "orc_death": [2, 1],
	"horn": [2, 2], "spectral_wail": [2, 2], "golem_rumble": [2, 1], "eat": [2, 1],
	# --- mundo e interfaz
	"chest_open": [1, 1], "door": [1, 1], "key": [1, 1], "coin": [1, 2], "pickup": [1, 2], "craft": [1, 1],
	"build": [1, 2], "unbuild": [1, 1], "level_up": [1, 1], "ui_click": [1, 2], "ui_open": [1, 1],
	"ui_close": [1, 1], "pounce": [1, 1], "struggle": [1, 1], "mash": [1, 2], "bleed": [1, 2],
	"conquest": [2, 1], "tame": [2, 1], "chop": [1, 2], "mine": [1, 2], "gather": [1, 1], "drink": [1, 1],
	"rock_fall": [2, 1], "spikes": [2, 1], "trap_click": [2, 1], "boom": [2, 1], "fire_burst": [2, 1],
	"bird_chirp": [3, 3], "bird_trill": [3, 2], "owl": [3, 1], "drip": [3, 2], "thunder": [3, 1],
	# --- bucles de ambiente
	"amb_wind": [3, 1], "amb_wind_cold": [3, 1], "amb_wind_desert": [3, 1], "amb_crickets": [3, 1],
	"amb_water": [3, 1], "amb_sea": [3, 1], "amb_fire": [3, 1], "amb_cave": [3, 1], "amb_rain": [3, 1],
	# --- música
	"mus_pad": [4, 1], "mus_combat": [4, 1],
}
const LOOPS := ["amb_wind", "amb_wind_cold", "amb_wind_desert", "amb_crickets", "amb_water", "amb_sea",
	"amb_fire", "amb_cave", "amb_rain", "mus_pad", "mus_combat"]
## Built at the lower VOICE_RATE: throats, horns, loops and music (little above 8 kHz, and the
## most samples to build).
const LOW_RATE_PREFIX := ["v_", "wolf_howl", "wolf_growl", "wolf_yelp", "wolf_death", "bear_roar", "bear_growl",
	"bear_hit", "bear_death", "boar_", "deer_", "dragon_", "wyvern_", "goblin_", "orc_", "horn", "spectral_",
	"neigh", "snort", "mus_", "amb_", "owl", "golem_"]
## How long each loop lasts (seconds).
const LOOP_DUR := {"amb_wind": 8.0, "amb_wind_cold": 8.0, "amb_wind_desert": 8.0, "amb_crickets": 4.0,
	"amb_water": 6.0, "amb_sea": 12.0, "amb_fire": 1.3, "amb_cave": 8.0, "amb_rain": 4.0,
	"mus_pad": 24.0, "mus_combat": 8.0}

## What the last voice built was meant to be (kept from the original, for checking tools).
var last_design := {}


## Every sound name, in order of building priority.
static func all_names() -> Array:
	var names: Array = SOUNDS.keys()
	names.sort_custom(func(a, b): return int(SOUNDS[a][0]) < int(SOUNDS[b][0]))
	return names


static func variations(name: String) -> int:
	return int(SOUNDS[name][1]) if SOUNDS.has(name) else 1


static func is_loop(name: String) -> bool:
	return LOOPS.has(name)


static func rate_for(name: String) -> int:
	for p in LOW_RATE_PREFIX:
		if name.begins_with(p):
			return VOICE_RATE
	return FULL_RATE


func build(name: String, v: int) -> PackedFloat32Array:
	rng.seed = hash(name) * 31 + v * 7919 + 1
	last_design = {}
	rate = rate_for(name)
	if name.begins_with("v_"):
		var timbre := name.right(1).to_int()
		var tb: Dictionary = TIMBRES[clampi(timbre, 0, TIMBRES.size() - 1)]
		return _human(name.substr(2, name.length() - 3), v, tb.f0, tb.fs)
	if name.begins_with("cast_"):
		return _cast(name.substr(5), v)
	if name.begins_with("impact_"):
		return _impact(name.substr(7), v)
	if name.begins_with("goblin_") or name.begins_with("orc_"):
		return _brute(name.get_slice("_", 0), name.get_slice("_", 1), v)
	if name.begins_with("amb_"):
		return _ambient(name.substr(4), v)
	match name:
		"swing_slash": return _swing("long")
		"swing_light": return _swing("light")
		"swing_over": return _swing("over")
		"swing_stab": return _swing("stab")
		"swing_heavy": return _swing("polearm")
		"feint": return _feint()
		"hit_flesh": return _hit("cut", "cloth")
		"hit_pierce": return _hit("pierce", "cloth")
		"hit_blunt": return _hit("blunt", "cloth")
		"hit_mail": return _hit("cut", "mail")
		"hit_plate": return _hit("cut", "plate")
		"hit_plate_blunt": return _hit("blunt", "plate")
		"hit_stone": return _hit_stone()
		"hit_ghost": return _hit_ghost()
		"glance": return _glance()
		"block": return _clang(r(640.0, 800.0), 1.2, 0.7)
		"parry": return _clang(r(1150.0, 1450.0), 0.9, 1.0)
		"parry_perfect": return _clang(r(950.0, 1150.0), 1.4, 1.0)
		"gbreak": return _gbreak()
		"shield_block": return _shield_block(v)
		"kick": return _kick(v)
		"sever": return _sever(v)
		"fall": return _fall(v)
		"stun": return _stun()
		"bow_draw": return _creak(v)
		"bow_release": return _bow(v)
		"arrow_fly": return _arrow(v)
		"arrow_hit": return _arrow_hit()
		"throw_whoosh": return _swing("staff")
		"thunk": return _thunk(v)
		"clatter": return _clatter()
		"nock": return _nock()
		"pickup_weapon": return _clink(v)
		"spell_charge": return _charge()
		"spell_shield": return _spell_shield()
		"shield_hit": return _shield_hit()
		"set_element": return _set_element()
		"step_grass": return _step_on("grass")
		"step_stone": return _step_on("stone")
		"step_snow": return _step_on("snow")
		"step_sand": return _step()
		"step_wood": return _step_wood()
		"step_water": return _step_water()
		"jump": return _jump()
		"land": return _land(v)
		"land_hard": return finish(thud(0.4, r(100.0, 118.0), 58.0, 0.09, 0.3))
		"roll": return _roll()
		"vault": return _vault()
		"climb": return _climb()
		"splash": return _splash(true)
		"swim": return _splash(false)
		"dash": return _dash()
		"whoosh_air": return _air_whoosh()
		"hoof": return _hoof(v)
		"hoof_soft": return _hoof_soft()
		"paw": return _paw()
		"saddle": return _saddle()
		"snort": return _snort()
		"neigh": return _neigh(v)
		"wolf_howl": return _howl(v)
		"wolf_growl": return _animal("wolf", "attack", v)
		"wolf_yelp": return _animal("wolf", "hit", v)
		"wolf_death": return _animal("wolf", "death", v)
		"wolf_bite": return _small_bite()
		"bear_roar": return _animal("bear", "roar", v)
		"bear_growl": return _animal("bear", "attack", v)
		"bear_hit": return _animal("bear", "hit", v)
		"bear_death": return _animal("bear", "death", v)
		"bear_swipe": return _swipe()
		"boar_squeal": return _animal("boar", "hit", v)
		"boar_grunt": return _animal("boar", "attack", v)
		"boar_charge": return _boar_charge()
		"boar_death": return _animal("boar", "death", v)
		"deer_alarm": return _deer_alarm()
		"deer_death": return _deer_death()
		"dragon_roar": return _animal("dragon", "roar", v)
		"dragon_growl": return _animal("dragon", "attack", v)
		"dragon_hit": return _animal("dragon", "hit", v)
		"dragon_death": return _animal("dragon", "death", v)
		"wingbeat": return _wingbeat(v)
		"flame": return _flame()
		"inhale": return _inhale()
		"bite": return _bite(v)
		"wyvern_screech": return _screech()
		"spider_hiss": return _hiss()
		"spider_chitter": return _chitter()
		"horn": return _horn(v)
		"spectral_wail": return _wail(v)
		"golem_rumble": return _golem()
		"eat": return _chew(v)
		"chest_open": return _chest()
		"door": return _door()
		"key": return _keys()
		"coin": return _coin(v)
		"pickup": return _pickup(v)
		"craft": return _craft()
		"build": return _build_knock()
		"unbuild": return _unbuild()
		"level_up": return _level_up()
		"ui_click": return _ui_click(v)
		"ui_open": return _ui_swish(true)
		"ui_close": return _ui_swish(false)
		"pounce": return _sting(true)
		"struggle": return _sting(false)
		"mash": return _mash()
		"bleed": return _bleed()
		"conquest": return _conquest()
		"tame": return _tame()
		"chop": return _thock()
		"mine": return _mine()
		"gather": return _rustle()
		"drink": return _drink()
		"rock_fall": return _rock_fall()
		"spikes": return _spikes()
		"trap_click": return _trap_click()
		"boom": return _boom()
		"fire_burst": return _fire_burst()
		"bird_chirp": return _chirp(v)
		"bird_trill": return _trill(v)
		"owl": return _owl()
		"drip": return _drip()
		"thunder": return _thunder()
		"mus_pad": return _music_pad()
		"mus_combat": return _music_combat()
	return finish(silence(0.05))


# --- Del original (Oathless) ----------------------------------------------------------

func r(a: float, b: float) -> float:
	return rng.randf_range(a, b)


func _say(spec: Dictionary, peak: float = 0.89) -> PackedFloat32Array:
	last_design = {"f0": spec.get("f0", []), "vowels": spec.get("vowels", []), "fscale": spec.get("fscale", 1.0)}
	return finish(voice(spec), peak)


func _human(kind: String, v: int, f: float, fs: float) -> PackedFloat32Array:
	match kind:
		"attack":
			# "Hah!", "Hyah!", "Rah!": an h onset, a pitch kick, a quick fall.
			var vowels: Array = [[[0.0, &"u"], [0.45, &"a"]], [[0.0, &"e"], [0.35, &"a"]],
					[[0.0, &"a"], [0.7, &"u"]], [[0.0, &"ae"], [0.5, &"a"]]][v % 4]
			return _say({"dur": r(0.27, 0.4), "fscale": fs, "vowels": vowels,
					"f0": [[0.0, f * r(1.3, 1.5)], [0.2, f * r(1.75, 1.95)], [1.0, f * r(1.05, 1.2)]],
					"amp": [[0.0, 0.0], [0.07, 1.0], [0.4, 0.85], [1.0, 0.0]],
					"voicing": [[0.0, 0.0], [0.12, 1.0]], "breath": [[0.0, 0.9], [0.15, 0.2], [1.0, 0.35]],
					"rasp": 0.25, "jitter": 0.02, "oq": 0.45, "drive": 1.6})
		"cry":
			# A long battle cry for a heavy blow or a leap: "RaaaAAH!"
			var vowels: Array = [[[0.0, &"a"], [0.15, &"ae"], [0.75, &"a"], [1.0, &"o"]],
					[[0.0, &"u"], [0.2, &"a"], [1.0, &"a"]], [[0.0, &"e"], [0.2, &"ae"], [0.8, &"a"], [1.0, &"u"]]][v % 3]
			return _say({"dur": r(0.85, 1.1), "fscale": fs, "vowels": vowels,
					"f0": [[0.0, f * 1.4], [0.18, f * r(2.2, 2.45)], [0.7, f * r(2.05, 2.25)], [1.0, f * 1.5]],
					"amp": [[0.0, 0.0], [0.08, 0.9], [0.25, 1.0], [0.75, 0.95], [1.0, 0.0]],
					"voicing": [[0.0, 0.3], [0.06, 1.0]], "breath": 0.12,
					"rasp": [[0.0, 0.2], [0.3, 0.5], [1.0, 0.6]], "oq": 0.38, "vib": [6.0, 0.02], "drive": 2.6})
		"pain":
			# A short "ugh" for a light blow.
			var vowels: Array = [[[0.0, &"u"]], [[0.0, &"a"], [1.0, &"u"]], [[0.0, &"e"], [0.6, &"u"]], [[0.0, &"o"]]][v % 4]
			return _say({"dur": r(0.22, 0.33), "fscale": fs, "vowels": vowels,
					"f0": [[0.0, f * r(1.8, 2.1)], [0.3, f * 1.6], [1.0, f * 1.1]],
					"amp": [[0.0, 0.0], [0.03, 1.0], [0.4, 0.6], [1.0, 0.0]],
					"voicing": [[0.0, 0.3], [0.06, 1.0]], "breath": [[0.0, 0.5], [0.2, 0.2]],
					"rasp": 0.3, "oq": 0.42, "drive": 1.8})
		"pain_big":
			# "AAGH!": jumps up and breaks, for a blow that really hurts.
			var vowels: Array = [[[0.0, &"ae"], [0.6, &"a"], [1.0, &"u"]], [[0.0, &"a"], [1.0, &"u"]],
					[[0.0, &"e"], [0.2, &"ae"], [1.0, &"o"]]][v % 3]
			return _say({"dur": r(0.5, 0.7), "fscale": fs, "vowels": vowels,
					"f0": [[0.0, f * 2.2], [0.12, f * r(2.8, 3.1)], [0.5, f * 2.4], [1.0, f * 1.4]],
					"amp": [[0.0, 0.0], [0.02, 1.0], [0.5, 0.8], [1.0, 0.0]],
					"breath": [[0.0, 0.15], [1.0, 0.4]], "jitter": 0.02,
					"rasp": [[0.0, 0.3], [1.0, 0.55]], "oq": 0.38, "vib": [7.0, 0.025], "drive": 2.3})
		"death":
			# A scream that rises, holds, falls, breaks, and runs out of air.
			var vowels: Array = [[[0.0, &"ae"], [0.35, &"a"], [0.7, &"o"], [1.0, &"u"]],
					[[0.0, &"a"], [0.4, &"ae"], [0.75, &"a"], [1.0, &"u"]]][v % 2]
			return _say({"dur": r(1.3, 1.6), "fscale": fs, "vowels": vowels,
					"f0": [[0.0, f * 2.5], [0.1, f * r(3.0, 3.3)], [0.45, f * 2.6], [0.75, f * 1.7], [1.0, f * 1.0]],
					"amp": [[0.0, 0.0], [0.03, 1.0], [0.4, 0.9], [0.75, 0.55], [1.0, 0.0]],
					"voicing": [[0.0, 1.0], [0.7, 0.85], [1.0, 0.1]], "breath": [[0.0, 0.1], [0.7, 0.3], [1.0, 0.6]],
					"rasp": [[0.0, 0.3], [0.5, 0.4], [1.0, 0.7]], "jitter": 0.025,
					"oq": 0.42, "vib": [7.0, 0.03], "drive": 2.0})
		"effort":
			# "Hup", "hngh": a jump, a dodge, a throw.
			var vowels: Array = [[[0.0, &"u"]], [[0.0, &"e"], [1.0, &"u"]], [[0.0, &"a"], [1.0, &"u"]]][v % 3]
			return _say({"dur": r(0.17, 0.26), "fscale": fs, "vowels": vowels,
					"f0": [[0.0, f * r(1.3, 1.45)], [1.0, f * 1.05]],
					"amp": [[0.0, 0.0], [0.1, 1.0], [0.5, 0.7], [1.0, 0.0]],
					"voicing": [[0.0, 0.2], [0.25, 1.0]], "breath": [[0.0, 0.8], [0.3, 0.3]],
					"rasp": 0.15, "oq": 0.5})
	return finish(silence(0.05))


func _animal(kind: String, what: String, v: int) -> PackedFloat32Array:
	match kind:
		"wolf":
			match what:
				"attack":  # a snarl: low, rough, teeth bared
					return _say({"dur": r(0.5, 0.65), "fscale": 1.3, "vowels": [[0.0, &"oo"], [0.3, &"u"], [1.0, &"e"]],
							"f0": [[0.0, 95.0], [0.3, r(125.0, 140.0)], [1.0, 90.0]],
							"amp": [[0.0, 0.0], [0.1, 0.9], [0.4, 1.0], [1.0, 0.0]], "breath": 0.45,
							"rasp": 0.9, "jitter": 0.06, "flutter": [r(26.0, 34.0), 0.6], "oq": 0.5, "drive": 2.5})
				"hit":  # a yelp
					return _say({"dur": r(0.22, 0.3), "fscale": 1.45, "vowels": [[0.0, &"i"], [1.0, &"e"]],
							"f0": [[0.0, 700.0], [0.25, r(950.0, 1100.0)], [1.0, 520.0]],
							"amp": [[0.0, 0.0], [0.05, 1.0], [0.5, 0.8], [1.0, 0.0]], "breath": 0.1,
							"rasp": 0.05, "oq": 0.5})
				"death":  # a falling whimper
					return _say({"dur": 1.0, "fscale": 1.45, "vowels": [[0.0, &"oo"], [0.3, &"i"], [1.0, &"oo"]],
							"f0": [[0.0, 760.0], [0.25, 900.0], [1.0, 380.0]], "vib": [8.0, 0.04],
							"amp": [[0.0, 0.0], [0.05, 1.0], [0.6, 0.6], [1.0, 0.0]], "breath": [[0.0, 0.1], [1.0, 0.5]],
							"rasp": [[0.0, 0.0], [1.0, 0.5]], "oq": 0.5})
		"boar":
			match what:
				"attack":  # a grunting squeal
					return _say({"dur": r(0.4, 0.5), "fscale": 1.25, "vowels": [[0.0, &"u"], [0.3, &"i"], [1.0, &"e"]],
							"f0": [[0.0, 240.0], [0.35, r(560.0, 650.0)], [1.0, 380.0]],
							"amp": [[0.0, 0.0], [0.08, 1.0], [0.7, 0.8], [1.0, 0.0]], "breath": 0.3,
							"rasp": 0.75, "jitter": 0.05, "oq": 0.35, "drive": 2.5})
				"hit":  # a shriek
					return _say({"dur": r(0.5, 0.65), "fscale": 1.3, "vowels": [[0.0, &"i"], [1.0, &"ae"]],
							"f0": [[0.0, 900.0], [0.2, r(1250.0, 1350.0)], [1.0, 780.0]],
							"amp": [[0.0, 0.0], [0.03, 1.0], [0.6, 0.8], [1.0, 0.0]], "breath": 0.2,
							"rasp": 0.5, "jitter": 0.04, "oq": 0.35, "drive": 3.0})
				"death":
					return _say({"dur": 1.1, "fscale": 1.3, "vowels": [[0.0, &"i"], [0.6, &"ae"], [1.0, &"u"]],
							"f0": [[0.0, 1100.0], [0.2, 1250.0], [1.0, 300.0]],
							"amp": [[0.0, 0.0], [0.03, 1.0], [0.6, 0.7], [1.0, 0.0]], "breath": [[0.0, 0.2], [1.0, 0.6]],
							"rasp": [[0.0, 0.5], [1.0, 0.9]], "jitter": 0.04, "oq": 0.35, "drive": 3.0})
		"dragon":
			# Enormous: a growl far below a bear's, rough and fluttering,
			# with a rumble of breath behind it.
			var low := 46.0
			match what:
				"attack":  # a snarl before the bite or the rake
					return _say({"dur": r(0.6, 0.75), "fscale": 0.42, "vowels": [[0.0, &"u"], [0.4, &"a"], [1.0, &"o"]],
							"f0": [[0.0, low], [0.35, low * r(1.5, 1.7)], [1.0, low * 0.85]],
							"amp": [[0.0, 0.0], [0.12, 1.0], [0.6, 0.85], [1.0, 0.0]], "breath": 0.5,
							"rasp": 1.0, "jitter": 0.07, "flutter": [r(14.0, 18.0), 0.55], "oq": 0.4, "bw": 1.5, "drive": 3.5})
				"roar":  # the great roar: swells, opens wide, dies in a rumble
					return _say({"dur": r(2.0, 2.3), "fscale": 0.4, "vowels": [[0.0, &"u"], [0.2, &"a"], [0.65, &"o"], [1.0, &"u"]],
							"f0": [[0.0, low * 0.9], [0.3, low * r(1.9, 2.1)], [0.65, low * 1.5], [1.0, low * 0.65]],
							"amp": [[0.0, 0.0], [0.22, 0.9], [0.4, 1.0], [0.8, 0.6], [1.0, 0.0]], "breath": [[0.0, 0.4], [1.0, 0.6]],
							"rasp": [[0.0, 0.6], [0.4, 0.85], [1.0, 1.0]], "jitter": 0.06,
							"flutter": [r(12.0, 16.0), 0.4], "oq": 0.38, "bw": 1.6, "drive": 4.0})
				"hit":  # a bellow of pain
					return _say({"dur": r(0.7, 0.85), "fscale": 0.44, "vowels": [[0.0, &"a"], [1.0, &"u"]],
							"f0": [[0.0, low * 2.3], [0.15, low * r(2.5, 2.7)], [1.0, low * 1.2]],
							"amp": [[0.0, 0.0], [0.04, 1.0], [0.5, 0.75], [1.0, 0.0]], "breath": 0.4,
							"rasp": 0.85, "jitter": 0.06, "flutter": [15.0, 0.35], "oq": 0.38, "bw": 1.5, "drive": 3.5})
				"death":
					return _say({"dur": 2.6, "fscale": 0.42, "vowels": [[0.0, &"a"], [0.4, &"o"], [1.0, &"u"]],
							"f0": [[0.0, low * 2.2], [0.2, low * 2.4], [1.0, low * 0.55]],
							"amp": [[0.0, 0.0], [0.05, 1.0], [0.5, 0.7], [1.0, 0.0]], "breath": [[0.0, 0.4], [1.0, 0.8]],
							"rasp": [[0.0, 0.7], [1.0, 1.0]], "jitter": 0.07, "flutter": [12.0, 0.45],
							"oq": 0.4, "bw": 1.6, "drive": 3.5})
		"lion", "bear":
			var big := kind == "bear"
			var fs := 0.6 if big else 0.72
			var low := 72.0 if big else 115.0
			match what:
				"attack":  # a snarl
					return _say({"dur": r(0.5, 0.62), "fscale": fs, "vowels": [[0.0, &"u"], [0.4, &"a"], [1.0, &"u"]],
							"f0": [[0.0, low], [0.35, low * r(1.45, 1.6)], [1.0, low * 0.9]],
							"amp": [[0.0, 0.0], [0.12, 1.0], [0.6, 0.9], [1.0, 0.0]], "breath": 0.35,
							"rasp": 0.9, "jitter": 0.06, "flutter": [r(22.0, 30.0), 0.5], "oq": 0.4, "drive": 3.2})
				"roar":  # the full roar: swells, opens up, dies in a rumble
					return _say({"dur": r(1.3, 1.5), "fscale": fs, "vowels": [[0.0, &"u"], [0.25, &"a"], [0.7, &"o"], [1.0, &"u"]],
							"f0": [[0.0, low * 0.9], [0.3, low * r(1.7, 1.85)], [0.65, low * 1.35], [1.0, low * 0.7]],
							"amp": [[0.0, 0.0], [0.2, 0.9], [0.4, 1.0], [0.8, 0.6], [1.0, 0.0]], "breath": [[0.0, 0.3], [1.0, 0.5]],
							"rasp": [[0.0, 0.5], [0.4, 0.7], [1.0, 1.0]], "jitter": 0.05,
							"flutter": [r(18.0, 24.0), 0.35], "oq": 0.38, "bw": 1.3, "drive": 3.5})
				"hit":  # a bellow
					return _say({"dur": r(0.45, 0.6), "fscale": fs, "vowels": [[0.0, &"a"], [1.0, &"u"]],
							"f0": [[0.0, low * 1.9], [0.15, low * r(2.0, 2.2)], [1.0, low * 1.1]],
							"amp": [[0.0, 0.0], [0.04, 1.0], [0.5, 0.75], [1.0, 0.0]], "breath": 0.3,
							"rasp": 0.75, "jitter": 0.05, "oq": 0.38, "drive": 3.0})
				"death":
					return _say({"dur": 1.6, "fscale": fs, "vowels": [[0.0, &"a"], [0.5, &"o"], [1.0, &"u"]],
							"f0": [[0.0, low * 1.9], [0.2, low * 2.0], [1.0, low * 0.6]],
							"amp": [[0.0, 0.0], [0.05, 1.0], [0.5, 0.7], [1.0, 0.0]], "breath": [[0.0, 0.3], [1.0, 0.7]],
							"rasp": [[0.0, 0.6], [1.0, 1.0]], "jitter": 0.06, "flutter": [16.0, 0.4],
							"oq": 0.4, "bw": 1.3, "drive": 3.0})
	return finish(silence(0.05))


func _neigh(v: int) -> PackedFloat32Array:
	# A whinny: up, a fast shaking vibrato at the top, then down.
	return _say({"dur": r(1.0, 1.2), "fscale": 1.15, "vowels": [[0.0, &"i"], [0.3, &"e"], [0.8, &"ae"], [1.0, &"a"]],
			"f0": [[0.0, 420.0], [0.15, r(880.0, 980.0)], [0.55, 720.0], [1.0, 330.0]], "vib": [r(11.0, 14.0), 0.1],
			"amp": [[0.0, 0.0], [0.08, 1.0], [0.6, 0.85], [1.0, 0.0]], "breath": [[0.0, 0.3], [1.0, 0.6]],
			"rasp": [[0.0, 0.2], [1.0, 0.6]], "jitter": 0.03, "oq": 0.4, "drive": 2.0})


## A weapon cutting the air: noise through a band-pass that sweeps up as it
## comes past and back down as it goes. Light blades are bright and quick,
## long blades deeper with a whistle, heads and shafts low and full.
func _swing(family: String) -> PackedFloat32Array:
	# dur, low Hz, high Hz, Q, how much plain low noise (the "whoomp")
	var p: Array = {
		"light": [r(0.21, 0.25), r(750.0, 950.0), r(2700.0, 3300.0), 2.6, 0.05],
		"long": [r(0.36, 0.42), r(380.0, 480.0), r(1300.0, 1700.0), 2.4, 0.15],
		"axe": [r(0.32, 0.37), r(230.0, 280.0), r(850.0, 1000.0), 1.8, 0.3],
		"blunt": [r(0.34, 0.39), r(130.0, 160.0), r(480.0, 560.0), 1.4, 0.6],
		"polearm": [r(0.46, 0.54), r(150.0, 190.0), r(600.0, 720.0), 1.6, 0.4],
		"staff": [r(0.42, 0.48), r(250.0, 300.0), r(760.0, 880.0), 1.8, 0.3],
		"over": [r(0.44, 0.5), r(170.0, 210.0), r(900.0, 1050.0), 1.7, 0.45],
		"stab": [r(0.16, 0.19), r(950.0, 1150.0), r(2700.0, 3100.0), 3.0, 0.05],
	}[family]
	var dur: float = p[0]
	var peak := r(0.45, 0.6)
	var buf := swept_noise(dur, [[0.0, p[1]], [peak, p[2]], [1.0, p[1] * 0.8]], p[3],
			[[0.0, 0.0], [peak * 0.6, 0.45], [peak, 1.0], [minf(peak + 0.22, 0.95), 0.4], [1.0, 0.0]], p[4])
	if family == "long":
		# The flat of a long blade whistles as it passes.
		var whistle := swept_noise(dur, [[0.0, p[2] * 1.3], [peak, p[2] * 1.9], [1.0, p[2] * 1.2]], 10.0,
				[[0.0, 0.0], [peak, 1.0], [1.0, 0.0]])
		mix(buf, whistle, 0.0, 0.3)
	elif family == "staff":
		# A spinning staff: the whoosh comes in pulses.
		var spin := r(14.0, 18.0)
		for j in buf.size():
			buf[j] *= 0.55 + 0.45 * sin(TAU * spin * j * inv_rate)
	return finish(buf, 0.89, 0.01, 0.03)


## Two weapons meeting: inharmonic partials of a struck bar, each dying at
## its own rate, set off by a hard click and a scrape of noise. A heavy
## head adds the thud of its weight.
func _clang(base: float, ring: float, bright: float, weight: float = 0.0) -> PackedFloat32Array:
	var dur := 0.6 * ring
	var n := int(dur * rate)
	var excite := impulse(n, 1.0)
	add_noise_burst(excite, 0.0, 0.03, 0.006, 0.35)
	var ratios := [1.0, 1.47, 2.09, 2.56, 3.24, 4.15, 5.32]
	var freqs := []
	var t60s := []
	var gains := []
	for k in ratios.size():
		freqs.append(base * ratios[k] * r(0.985, 1.015))
		t60s.append(ring * r(0.45, 0.8) / (1.0 + 0.35 * k))
		gains.append((0.9 if k == 0 else r(0.4, 1.0)) * pow(bright, k * 0.3))
	var buf := modal(excite, freqs, t60s, gains)
	# The click of contact, bright and short.
	var click := silence(0.04)
	add_noise_burst(click, 0.0, 0.04, 0.004, 1.0)
	bandpass(click, 3500.0, 0.8)
	normalize(click, 1.0)
	normalize(buf, 1.0)
	mix(buf, click, 0.0, 0.3)
	if weight > 0.0:
		mix(buf, thud(0.25, 160.0, 70.0, 0.05, 0.0), 0.0, weight)
	return finish(buf, 0.89, 0.0005, 0.05)


## A wooden knock: a shaft or a staff struck. With `steel`, a blade meets
## the wood and rings briefly; without, wood meets wood twice in quick
## succession, the clack of staves.
func _knock(steel: bool) -> PackedFloat32Array:
	var n := int(0.35 * rate)
	var excite := impulse(n, 1.0)
	add_noise_burst(excite, 0.0, 0.01, 0.002, 0.5)
	var second := int(r(0.014, 0.024) * rate)
	if not steel:
		excite[second] += 0.6
	var wood := modal(excite, [r(520.0, 650.0), r(1250.0, 1500.0), r(2500.0, 2900.0), r(220.0, 260.0)],
			[0.07, 0.05, 0.03, 0.09], [1.0, 0.8, 0.5, 0.6])
	normalize(wood, 1.0)
	if steel:
		var ring := modal(impulse(n), [r(1400.0, 1700.0), r(2300.0, 2700.0), r(3600.0, 4000.0)],
				[0.22, 0.15, 0.1], [1.0, 0.7, 0.5])
		normalize(ring, 1.0)
		mix(wood, ring, 0.0, 0.45)
	return finish(wood, 0.89, 0.0005, 0.04)


## The woody "thock" of an axe biting.
func _thock() -> PackedFloat32Array:
	var n := int(0.25 * rate)
	var excite := impulse(n, 1.0)
	add_noise_burst(excite, 0.0, 0.015, 0.003, 0.4)
	var buf := modal(excite, [r(190.0, 230.0), r(430.0, 490.0), r(880.0, 980.0)], [0.09, 0.06, 0.04], [1.0, 0.8, 0.4])
	normalize(buf, 1.0)
	mix(buf, thud(0.25, 180.0, 90.0, 0.03, 0.0), 0.0, 0.5)
	return finish(buf, 0.89, 0.0005, 0.03)


## A blow landing, by damage type on cloth (and the body under it), mail or
## plate.
func _hit(type: String, armor: String) -> PackedFloat32Array:
	var dur := 0.4
	var n := int(dur * rate)
	var buf := silence(dur)
	# The body behind it: deepest for a blunt blow, shortest for a point.
	match type:
		"cut": mix(buf, thud(dur, r(150.0, 180.0), 72.0, 0.05, 0.1), 0.0, 0.6)
		"pierce": mix(buf, thud(dur, r(220.0, 250.0), 90.0, 0.025, 0.3), 0.0, 0.8)
		"blunt": mix(buf, thud(dur, r(120.0, 140.0), 64.0, 0.06, 0.2), 0.0, 1.0)
	match armor:
		"cloth":
			match type:
				"cut":
					# A wet slice: a hiss falling fast, and a squelch.
					var slice := swept_noise(0.2, [[0.0, r(3600.0, 4200.0)], [1.0, 800.0]], 1.2,
							[[0.0, 0.0], [0.05, 1.0], [0.3, 0.5], [1.0, 0.0]])
					mix(buf, slice, 0.0, 0.8)
					mix(buf, _squelch(0.25, 0.08), 0.01, 0.4)
				"pierce":
					# A short "thup": the point goes in and stops.
					var pop := silence(0.1)
					add_noise_burst(pop, 0.0, 0.1, 0.01, 1.0)
					bandpass(pop, r(1300.0, 1700.0), 1.0)
					normalize(pop, 1.0)
					mix(buf, pop, 0.0, 0.5)
					mix(buf, _squelch(0.15, 0.04), 0.005, 0.3)
				"blunt":
					# A thud and the crack of something giving way.
					var crack := silence(0.06)
					add_noise_burst(crack, 0.0, 0.06, 0.006, 1.0)
					crack = _add(crack, crackle(crack.size(), 0.0, 0.02, 5, 1.5))
					bandpass(crack, r(2200.0, 2800.0), 0.7)
					normalize(crack, 1.0)
					mix(buf, crack, r(0.004, 0.01), 0.55)
		"mail":
			# A hundred rings knocking together; a cut also slices, a point
			# pops a ring, a blow rattles longest.
			var rattle_for: float = {"cut": 0.14, "pierce": 0.07, "blunt": 0.2}[type]
			var excite := silence(dur)
			add_noise_burst(excite, 0.0, 0.03, 0.007, 1.0)
			excite = _add(excite, crackle(n, 0.0, rattle_for, int(rattle_for * 450.0), 0.6))
			var freqs := [r(2600.0, 2900.0), r(3500.0, 3900.0), r(4700.0, 5100.0), r(6100.0, 6500.0), r(1800.0, 2000.0)]
			var rattle := modal(excite, freqs, [0.06, 0.05, 0.04, 0.035, 0.08], [1.0, 0.9, 0.8, 0.6, 0.6])
			normalize(rattle, 1.0)
			mix(buf, rattle, 0.0, 0.85)
			if type == "cut":
				mix(buf, swept_noise(0.15, [[0.0, 4000.0], [1.0, 1500.0]], 1.5, [[0.0, 1.0], [1.0, 0.0]]), 0.0, 0.3)
		"plate":
			var excite := silence(dur)
			add_noise_burst(excite, 0.0, 0.03 if type != "pierce" else 0.01, 0.006, 1.0)
			var ring: PackedFloat32Array
			match type:
				"cut":
					# A ding and a scrape along the steel.
					var base := r(850.0, 1050.0)
					ring = modal(excite, [base, base * 1.63, base * 2.37, base * 3.11, base * 4.4],
							[0.3, 0.22, 0.16, 0.12, 0.08], [1.0, 0.8, 0.7, 0.5, 0.4])
					normalize(ring, 1.0)
					mix(ring, swept_noise(0.18, [[0.0, 5000.0], [1.0, 2500.0]], 3.0, [[0.0, 1.0], [1.0, 0.0]]), 0.0, 0.35)
				"pierce":
					# A sharp tink: a point skidding on steel.
					var base := r(1900.0, 2300.0)
					ring = modal(excite, [base, base * 1.58, base * 2.3], [0.12, 0.08, 0.05], [1.0, 0.7, 0.5])
				"blunt":
					# A bell: a heavy head on a hollow shell.
					var base := r(300.0, 380.0)
					ring = modal(excite, [base, base * 2.0, base * 2.76, base * 3.5, base * 5.4],
							[0.6, 0.45, 0.3, 0.2, 0.12], [1.0, 0.7, 0.6, 0.4, 0.3])
			normalize(ring, 1.0)
			mix(buf, ring, 0.0, 0.85)
	return finish(buf, 0.89, 0.0005, 0.04)


## Low wet noise: flesh giving.
func _squelch(dur: float, tau: float) -> PackedFloat32Array:
	var buf := silence(dur)
	add_noise_burst(buf, 0.0, dur, tau, 1.0)
	lowpass(buf, 450.0)
	normalize(buf, 1.0)
	return buf


## A blade skidding off armor without biting.
func _glance() -> PackedFloat32Array:
	var buf := swept_noise(0.22, [[0.0, r(4800.0, 5500.0)], [1.0, r(2300.0, 2800.0)]], 4.0,
			[[0.0, 0.0], [0.1, 1.0], [0.6, 0.5], [1.0, 0.0]])
	var ring := modal(impulse(buf.size()), [r(2300.0, 2700.0), r(3700.0, 4100.0)], [0.15, 0.1], [1.0, 0.6])
	normalize(ring, 1.0)
	mix(buf, ring, 0.0, 0.4)
	return finish(buf, 0.89, 0.002, 0.03)


## White noise from the shared table, from a random place in it.
func _noise_buffer(n: int) -> PackedFloat32Array:
	var noise := noise_table()
	var out := PackedFloat32Array()
	out.resize(n)
	var nk := rng.randi() & NOISE_MASK
	for j in n:
		out[j] = noise[nk]
		nk = (nk + 1) & NOISE_MASK
	return out


static func _add(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	for j in mini(a.size(), b.size()):
		a[j] += b[j]
	return a


func _kick(v: int) -> PackedFloat32Array:
	# A boot into a body or a guard: low, blunt, a little leather slap.
	var buf := thud(0.28, r(120.0, 138.0), r(64.0, 72.0), r(0.05, 0.07), 0.35)
	var slap := silence(0.28)
	add_noise_burst(slap, 0.0, 0.28, 0.015, 1.0)
	bandpass(slap, r(500.0, 800.0), 0.7)
	normalize(slap, 1.0)
	mix(buf, slap, 0.0, 0.45)
	return finish(buf, 0.89, 0.0005, 0.04)


func _bow(v: int) -> PackedFloat32Array:
	# The string let go: a deep twang and the thump of the limbs.
	var buf := pluck(0.45, r(95.0, 125.0), 0.992, 0.6)
	decay(buf, 0.12)
	mix(buf, thud(0.2, 140.0, 80.0, 0.03, 0.4), 0.0, 0.7)
	return finish(buf, 0.89, 0.0005, 0.05)


func _arrow(v: int) -> PackedFloat32Array:
	# An arrow going by: a narrow hiss that drops in pitch as it passes.
	var top := r(3000.0, 3400.0)
	var buf := swept_noise(0.5, [[0.0, top], [0.5, top * 0.9], [1.0, top * 0.62]], 9.0,
			[[0.0, 0.0], [0.45, 1.0], [0.6, 0.8], [1.0, 0.0]])
	return finish(buf, 0.8, 0.01, 0.05)


func _thunk(v: int) -> PackedFloat32Array:
	# A blade or an arrowhead driven into the ground, the shaft humming after.
	var buf := thud(0.4, r(220.0, 260.0), r(140.0, 160.0), 0.025, 0.5)
	var knock := modal(impulse(int(0.4 * rate)), [r(380.0, 450.0), r(820.0, 900.0)], [0.08, 0.05], [1.0, 0.5])
	normalize(knock, 1.0)
	mix(buf, knock, 0.0, 0.6)
	var dirt := silence(0.4)
	add_noise_burst(dirt, 0.0, 0.4, 0.03, 1.0)
	lowpass(dirt, 1200.0)
	normalize(dirt, 1.0)
	mix(buf, dirt, 0.0, 0.4)
	var hum := pluck(0.35, r(70.0, 90.0), 0.985, 0.8)
	decay(hum, 0.09)
	normalize(hum, 1.0)
	mix(buf, hum, 0.02, 0.2)
	return finish(buf, 0.89, 0.0005, 0.05)


func _fall(v: int) -> PackedFloat32Array:
	# A body hitting the ground: shoulder, then hips, then a slither of cloth.
	var buf := silence(0.75)
	mix(buf, thud(0.4, r(100.0, 118.0), 58.0, 0.08, 0.3), 0.0, 1.0)
	mix(buf, thud(0.35, r(92.0, 108.0), 55.0, 0.07, 0.2), r(0.12, 0.2), 0.7)
	var cloth := silence(0.6)
	add_noise_burst(cloth, 0.0, 0.6, 0.14, 1.0)
	bandpass(cloth, 900.0, 0.6)
	normalize(cloth, 1.0)
	mix(buf, cloth, 0.02, 0.25)
	return finish(buf, 0.89, 0.0005, 0.06)


func _land(v: int) -> PackedFloat32Array:
	var buf := thud(0.2, r(110.0, 128.0), 64.0, 0.04, 0.2)
	var grit := silence(0.2)
	add_noise_burst(grit, 0.0, 0.2, 0.03, 1.0)
	lowpass(grit, 1500.0)
	normalize(grit, 1.0)
	mix(buf, grit, 0.0, 0.5)
	return finish(buf, 0.89, 0.0005, 0.03)


func _clink(v: int) -> PackedFloat32Array:
	# Picking a weapon up off the ground.
	var n := int(0.3 * rate)
	var excite := impulse(n)
	excite = _add(excite, crackle(n, 0.04, 0.05, 2, 0.7))
	var base := r(1900.0, 2300.0)
	var buf := modal(excite, [base, base * 1.73, base * 2.6], [0.18, 0.12, 0.08], [1.0, 0.6, 0.4])
	return finish(buf, 0.89, 0.0005, 0.03)


func _creak(v: int) -> PackedFloat32Array:
	# A bow being drawn: the wood and the string stretching, a run of tiny
	# stick-slip clicks getting faster.
	var dur := 0.5
	var n := int(dur * rate)
	var excite := silence(dur)
	var t := 0.0
	var rate := r(30.0, 40.0)
	while t < dur - 0.01:
		excite[int(t * rate)] = r(0.5, 1.0)
		t += 1.0 / rate
		rate = minf(rate * 1.06, 140.0)
	var buf := modal(excite, [r(520.0, 600.0), r(1150.0, 1300.0), r(2100.0, 2300.0)], [0.03, 0.025, 0.02], [1.0, 0.7, 0.4])
	shape(buf, [[0.0, 0.3], [0.8, 1.0], [1.0, 0.6]])
	return finish(buf, 0.89, 0.005, 0.03)


func _hoof(v: int) -> PackedFloat32Array:
	var buf := thud(0.15, r(200.0, 260.0), r(110.0, 130.0), 0.025, 0.6)
	var dirt := silence(0.15)
	add_noise_burst(dirt, 0.0, 0.15, 0.02, 1.0)
	lowpass(dirt, 1800.0)
	normalize(dirt, 1.0)
	mix(buf, dirt, 0.0, 0.55)
	return finish(buf, 0.89, 0.0005, 0.02)


## An arrow set to the string: a small click and a tick.
func _nock() -> PackedFloat32Array:
	var n := int(0.14 * rate)
	var excite := impulse(n, 1.0)
	excite[int(r(0.04, 0.06) * rate)] = 0.5
	return finish(modal(excite, [r(2300.0, 2700.0), r(3900.0, 4300.0), r(900.0, 1100.0)], [0.025, 0.02, 0.03], [1.0, 0.6, 0.5]), 0.89, 0.0005, 0.02)


## A blade drawn from its scabbard: a rising "shing" and a ring as it clears.
func _draw() -> PackedFloat32Array:
	var buf := swept_noise(0.42, [[0.0, 2200.0], [0.8, r(5000.0, 5600.0)], [1.0, 5000.0]], 6.0,
			[[0.0, 0.0], [0.15, 0.4], [0.75, 1.0], [1.0, 0.0]])
	var n := buf.size()
	var excite := silence(0.42)
	excite[int(0.3 * rate)] = 1.0
	var ring := modal(excite, [r(2100.0, 2400.0), r(3300.0, 3700.0), r(5000.0, 5400.0)], [0.25, 0.18, 0.12], [1.0, 0.7, 0.5])
	normalize(ring, 1.0)
	mix(buf, ring, 0.0, 0.5)
	return finish(buf, 0.89, 0.002, 0.03)


## A weapon put away: leather hiss and a low clunk at the end.
func _sheath() -> PackedFloat32Array:
	var buf := swept_noise(0.32, [[0.0, 1600.0], [1.0, 650.0]], 1.5, [[0.0, 0.0], [0.2, 1.0], [0.85, 0.6], [1.0, 0.0]])
	mix(buf, thud(0.1, 220.0, 120.0, 0.02, 0.4), 0.22, 0.7)
	return finish(buf, 0.89, 0.002, 0.02)


## A weapon dragged out of a body: wet, then a short scrape.
func _pull_out() -> PackedFloat32Array:
	var buf := silence(0.4)
	var wet := _squelch(0.35, 0.12)
	for j in wet.size():
		wet[j] *= 0.6 + 0.4 * sin(TAU * 23.0 * j * inv_rate)
	mix(buf, wet, 0.0, 1.0)
	mix(buf, swept_noise(0.18, [[0.0, 1400.0], [1.0, 3200.0]], 2.0, [[0.0, 0.0], [0.5, 1.0], [1.0, 0.0]]), 0.18, 0.5)
	return finish(buf, 0.89, 0.005, 0.03)


## A blade falling on the ground: a few bounces, each a short steel ring.
func _clatter() -> PackedFloat32Array:
	var dur := 0.55
	var excite := silence(dur)
	var t := 0.0
	var gain := 1.0
	for k in 4:
		excite[int(t * rate)] += gain
		t += r(0.07, 0.13) * (1.0 - k * 0.2)
		gain *= r(0.45, 0.6)
	var base := r(950.0, 1250.0)
	var buf := modal(excite, [base, base * 1.63, base * 2.37, base * 3.4], [0.15, 0.1, 0.08, 0.06], [1.0, 0.8, 0.6, 0.4])
	normalize(buf, 1.0)
	var dirt := silence(dur)
	add_noise_burst(dirt, 0.0, 0.15, 0.03, 1.0)
	lowpass(dirt, 1500.0)
	normalize(dirt, 1.0)
	mix(buf, dirt, 0.0, 0.3)
	return finish(buf, 0.89, 0.0005, 0.04)


## A shaft falling flat: two dull wooden knocks.
func _shaft_drop() -> PackedFloat32Array:
	var dur := 0.4
	var excite := silence(dur)
	excite[0] = 1.0
	excite[int(r(0.09, 0.13) * rate)] = 0.5
	var buf := modal(excite, [r(170.0, 210.0), r(420.0, 480.0), r(900.0, 1000.0)], [0.08, 0.05, 0.03], [1.0, 0.7, 0.3])
	normalize(buf, 1.0)
	var dirt := silence(dur)
	add_noise_burst(dirt, 0.0, 0.2, 0.04, 1.0)
	lowpass(dirt, 1200.0)
	normalize(dirt, 1.0)
	mix(buf, dirt, 0.0, 0.35)
	return finish(buf, 0.89, 0.0005, 0.04)


## A foot in sand: a soft crunch.
func _step() -> PackedFloat32Array:
	var buf := silence(0.15)
	add_noise_burst(buf, r(0.0, 0.01), 0.14, r(0.025, 0.035), 1.0)
	buf = _add(buf, crackle(buf.size(), 0.005, 0.05, 8, 0.6))
	lowpass(buf, r(1600.0, 2200.0))
	mix(buf, thud(0.1, 110.0, 70.0, 0.02, 0.0), 0.0, 0.3)
	return finish(buf, 0.89, 0.002, 0.02)


## A foot on other ground: grass swishes, stone clicks under a hard heel,
## snow squeaks and crunches.
func _step_on(surface: String) -> PackedFloat32Array:
	var buf := silence(0.18)
	match surface:
		"grass":
			# A soft thump and blades brushing a boot.
			add_noise_burst(buf, r(0.0, 0.01), 0.16, r(0.03, 0.045), 1.0)
			lowpass(buf, r(900.0, 1300.0))
			var brush := swept_noise(0.12, [[0.0, r(2600.0, 3200.0)], [1.0, r(1600.0, 2000.0)]], 1.4,
					[[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]])
			mix(buf, brush, r(0.0, 0.015), 0.35)
			mix(buf, thud(0.1, 100.0, 70.0, 0.02, 0.0), 0.0, 0.35)
		"stone":
			# Heel, then sole: two hard little knocks and a scuff of grit.
			var n := buf.size()
			var excite := impulse(n, 1.0)
			excite[int(r(0.03, 0.05) * rate)] = r(0.4, 0.6)
			var base := r(1000.0, 1300.0)
			var knock := modal(excite, [base, base * 2.1, base * 0.47], [0.035, 0.025, 0.03], [1.0, 0.6, 0.7])
			normalize(knock, 1.0)
			mix(buf, knock, 0.0, 0.7)
			var scuff := silence(0.18)
			add_noise_burst(scuff, 0.01, 0.1, 0.015, 1.0)
			bandpass(scuff, r(2200.0, 2800.0), 1.0)
			normalize(scuff, 1.0)
			mix(buf, scuff, 0.0, 0.35)
			mix(buf, thud(0.1, 150.0, 95.0, 0.015, 0.0), 0.0, 0.4)
		"snow":
			# Packed crystals giving way: a dense crunch with a squeak in it.
			var n := buf.size()
			var grains := crackle(n, 0.0, r(0.07, 0.1), 60, 1.0)
			bandpass(grains, r(1600.0, 2400.0), 0.9)
			normalize(grains, 1.0)
			mix(buf, grains, 0.0, 0.8)
			var body := silence(0.18)
			add_noise_burst(body, 0.0, 0.14, 0.03, 1.0)
			lowpass(body, 700.0)
			normalize(body, 1.0)
			mix(buf, body, 0.0, 0.5)
	return finish(buf, 0.89, 0.002, 0.02)


## Armor moving: mail jingles, plate clanks.
func _jingle(mail: bool) -> PackedFloat32Array:
	var dur := 0.3
	var n := int(dur * rate)
	var buf: PackedFloat32Array
	if mail:
		var excite := crackle(n, 0.0, 0.2, 45, 1.0)
		buf = modal(excite, [r(3000.0, 3400.0), r(4300.0, 4700.0), r(5600.0, 6000.0), r(2200.0, 2500.0)],
				[0.05, 0.04, 0.035, 0.06], [1.0, 0.8, 0.6, 0.6])
	else:
		var excite := silence(dur)
		excite[0] = 1.0
		excite[int(r(0.05, 0.08) * rate)] = 0.7
		var base := r(620.0, 720.0)
		buf = modal(excite, [base, base * 1.63, base * 2.37, base * 3.3], [0.09, 0.07, 0.05, 0.04], [1.0, 0.7, 0.6, 0.4])
	return finish(buf, 0.89, 0.002, 0.03)


## A blow taken on a shield: a hollow wooden boom from the boards, the
## rattle of the rim.
func _shield_block(v: int) -> PackedFloat32Array:
	var dur := 0.45
	var excite := impulse(int(dur * rate), 1.0)
	add_noise_burst(excite, 0.0, 0.02, 0.004, 0.6)
	var boards := modal(excite, [r(150.0, 175.0), r(330.0, 380.0), r(610.0, 690.0), r(1150.0, 1300.0)],
			[0.12, 0.08, 0.06, 0.04], [1.0, 0.8, 0.5, 0.3])
	normalize(boards, 1.0)
	var buf := thud(dur, r(120.0, 140.0), 60.0, 0.05, 0.25)
	mix(buf, boards, 0.0, 0.9)
	var rim := modal(impulse(int(dur * rate)), [r(1700.0, 2000.0), r(2900.0, 3300.0)], [0.12, 0.08], [1.0, 0.6])
	normalize(rim, 1.0)
	mix(buf, rim, 0.004, 0.18)
	return finish(buf, 0.89, 0.0005, 0.05)


## A shield bursting into pieces: a crack, a run of splintering snaps,
## the bits falling.
func _shield_break() -> PackedFloat32Array:
	var dur := 0.9
	var n := int(dur * rate)
	var excite := crackle(n, 0.0, 0.18, 70, 1.0)
	excite[0] += 1.0
	_add(excite, crackle(n, 0.25, 0.5, 14, 0.4))
	var wood := modal(excite, [r(380.0, 450.0), r(900.0, 1050.0), r(1900.0, 2200.0), r(3200.0, 3600.0)],
			[0.05, 0.04, 0.03, 0.02], [0.8, 1.0, 0.8, 0.5])
	normalize(wood, 1.0)
	var buf := thud(dur, 140.0, 55.0, 0.06, 0.4)
	mix(buf, wood, 0.0, 0.9)
	var snap := silence(dur)
	add_noise_burst(snap, 0.0, 0.12, 0.02, 1.0)
	bandpass(snap, 2400.0, 0.9)
	normalize(snap, 1.0)
	mix(buf, snap, 0.0, 0.4)
	return finish(buf, 0.89, 0.0005, 0.08)


## A shield driven into somebody: boards on a body, a grunt of air.
func _shield_bash() -> PackedFloat32Array:
	var buf := thud(0.4, r(108.0, 122.0), 64.0, 0.06, 0.3)
	var excite := impulse(int(0.4 * rate), 1.0)
	var boards := modal(excite, [r(170.0, 200.0), r(400.0, 450.0), r(750.0, 850.0)], [0.08, 0.05, 0.04], [1.0, 0.7, 0.4])
	normalize(boards, 1.0)
	mix(buf, boards, 0.0, 0.6)
	var slap := silence(0.4)
	add_noise_burst(slap, 0.0, 0.2, 0.02, 1.0)
	bandpass(slap, 700.0, 0.8)
	normalize(slap, 1.0)
	mix(buf, slap, 0.0, 0.4)
	return finish(buf, 0.89, 0.0005, 0.04)


## A limb hewn off: a wet chop and the crack of the bone parting.
func _sever(v: int) -> PackedFloat32Array:
	var dur := 0.55
	var buf := silence(dur)
	mix(buf, thud(0.3, r(160.0, 190.0), 70.0, 0.035, 0.4), 0.0, 0.8)
	var excite := impulse(int(0.3 * rate), 1.0)
	excite[int(r(0.008, 0.015) * rate)] = 0.7
	var bone := modal(excite, [r(900.0, 1100.0), r(1900.0, 2300.0), r(3300.0, 3800.0)], [0.025, 0.02, 0.015], [1.0, 0.8, 0.5])
	normalize(bone, 1.0)
	mix(buf, bone, 0.01, 0.55)
	var wet := _squelch(0.45, 0.09)
	mix(buf, wet, 0.02, 0.7)
	return finish(buf, 0.89, 0.0005, 0.05)


## A fire pot bursting: the clay cracks and the oil goes up with a whoomph.
func _fire_burst() -> PackedFloat32Array:
	var dur := 1.3
	var buf := silence(dur)
	var clay := modal(crackle(int(0.3 * rate), 0.0, 0.03, 12, 1.0), [r(1400.0, 1700.0), r(2600.0, 3000.0), r(800.0, 900.0)],
			[0.03, 0.02, 0.04], [1.0, 0.7, 0.6])
	normalize(clay, 1.0)
	mix(buf, clay, 0.0, 0.5)
	var whoomph := swept_noise(dur, [[0.0, 180.0], [0.12, 900.0], [0.5, 500.0], [1.0, 300.0]], 0.8,
			[[0.0, 0.0], [0.08, 1.0], [0.35, 0.6], [1.0, 0.0]], 0.8)
	mix(buf, whoomph, 0.02, 0.9)
	_add(buf, crackle(buf.size(), 0.1, 1.1, 60, 0.35))
	return finish(buf, 0.89, 0.002, 0.15)


## Burning ground: a low hiss and roar and the pops and snaps of the fire.
func _fire_crackle(v: int) -> PackedFloat32Array:
	var dur := 1.6
	var n := int(dur * rate)
	var bed := _noise_buffer(n)
	lowpass(bed, 700.0)
	normalize(bed, 1.0)
	for j in n:
		bed[j] *= 0.55 + 0.45 * sin(TAU * 1.7 * j * inv_rate + v)
	var pops := crackle(n, 0.0, dur, 40, 1.0)
	var snaps := modal(pops, [r(1600.0, 2000.0), r(3000.0, 3500.0)], [0.01, 0.008], [1.0, 0.6])
	normalize(snaps, 1.0)
	var buf := silence(dur)
	mix(buf, bed, 0.0, 0.45)
	mix(buf, snaps, 0.0, 0.8)
	return finish(buf, 0.89, 0.15, 0.3)


## Getting on or off a horse: the saddle leather creaks, the tack jingles.
func _saddle() -> PackedFloat32Array:
	var dur := 0.7
	var excite := silence(dur)
	var t := 0.02
	var pace := r(22.0, 28.0)
	while t < 0.5:
		excite[int(t * rate)] = r(0.4, 1.0)
		t += 1.0 / pace
		pace = minf(pace * 1.08, 90.0)
	var leather := modal(excite, [r(260.0, 320.0), r(620.0, 700.0), r(1200.0, 1350.0)], [0.04, 0.03, 0.02], [1.0, 0.6, 0.3])
	normalize(leather, 1.0)
	var buf := silence(dur)
	mix(buf, leather, 0.0, 0.8)
	var jingle := modal(crackle(int(dur * rate), 0.15, 0.4, 9, 1.0), [r(3000.0, 3400.0), r(4400.0, 4800.0)],
			[0.06, 0.05], [1.0, 0.7])
	normalize(jingle, 1.0)
	mix(buf, jingle, 0.0, 0.3)
	return finish(buf, 0.89, 0.005, 0.05)


## Eating raw meat: tearing and wet chewing.
func _chew(v: int) -> PackedFloat32Array:
	var dur := 0.6
	var buf := silence(dur)
	for k in 3:
		var bite := _squelch(0.16, 0.05)
		mix(buf, bite, k * r(0.17, 0.2), r(0.5, 1.0))
	lowpass(buf, 2200.0)
	return finish(buf, 0.89, 0.005, 0.05)


## A horse blowing out through its nose.
func _snort() -> PackedFloat32Array:
	var buf := swept_noise(0.45, [[0.0, 900.0], [0.3, 650.0], [1.0, 380.0]], 1.2,
			[[0.0, 0.0], [0.06, 1.0], [0.4, 0.5], [1.0, 0.0]])
	for j in buf.size():
		buf[j] *= 0.6 + 0.4 * sin(TAU * 38.0 * j * inv_rate)
	return finish(buf, 0.89, 0.005, 0.05)


## The breath drawn in before the fire: a long rising rush of air, a
## rumble in the chest, and the first sparks crackling in the throat.
func _inhale() -> PackedFloat32Array:
	var dur := 1.1
	var buf := swept_noise(dur, [[0.0, 250.0], [0.8, 1100.0], [1.0, 1300.0]], 0.9,
			[[0.0, 0.0], [0.6, 0.7], [0.9, 1.0], [1.0, 0.0]], 0.6)
	var rumble := thud(dur, 55.0, 42.0, 0.6, 0.0)
	for j in rumble.size():
		rumble[j] *= 0.6 + 0.4 * sin(TAU * 13.0 * j * inv_rate)
	shape(rumble, [[0.0, 0.0], [0.3, 1.0], [1.0, 0.8]])
	normalize(rumble, 1.0)
	mix(buf, rumble, 0.0, 0.7)
	var sparks := modal(crackle(buf.size(), 0.55, 0.5, 25, 1.0), [r(1800.0, 2200.0), r(3200.0, 3700.0)], [0.01, 0.008], [1.0, 0.6])
	normalize(sparks, 1.0)
	mix(buf, sparks, 0.0, 0.35)
	return finish(buf, 0.89, 0.05, 0.03)


## The fire itself: a roaring blast, low and broad, that sputters and
## crackles and dies away, as long as a breath lasts.
func _flame() -> PackedFloat32Array:
	var dur := 1.7
	var n := int(dur * rate)
	var roar := swept_noise(dur, [[0.0, 300.0], [0.08, 750.0], [0.7, 600.0], [1.0, 400.0]], 0.6,
			[[0.0, 0.0], [0.05, 1.0], [0.75, 0.85], [1.0, 0.0]], 1.0)
	# The blast flutters as it goes.
	for j in n:
		roar[j] *= 0.75 + 0.25 * sin(TAU * 7.0 * j * inv_rate) * sin(TAU * 1.3 * j * inv_rate)
	var buf := silence(dur)
	mix(buf, roar, 0.0, 1.0)
	var low := thud(dur, 70.0, 50.0, 0.9, 0.0)
	shape(low, [[0.0, 0.0], [0.05, 1.0], [0.8, 0.8], [1.0, 0.0]])
	normalize(low, 1.0)
	mix(buf, low, 0.0, 0.5)
	var pops := modal(crackle(n, 0.05, dur - 0.1, 90, 1.0), [r(1500.0, 1900.0), r(2800.0, 3300.0)], [0.012, 0.008], [1.0, 0.6])
	normalize(pops, 1.0)
	mix(buf, pops, 0.0, 0.3)
	return finish(buf, 0.89, 0.01, 0.2)


## A great wing coming down: a soft deep whump of air and the snap of the
## membrane pulling taut.
func _wingbeat(v: int) -> PackedFloat32Array:
	var dur := 0.6
	var buf := swept_noise(dur, [[0.0, 90.0], [0.3, r(260.0, 320.0)], [1.0, 80.0]], 0.9,
			[[0.0, 0.0], [0.25, 0.6], [0.4, 1.0], [0.7, 0.3], [1.0, 0.0]], 1.2)
	var snap := silence(dur)
	add_noise_burst(snap, 0.0, 0.08, 0.012, 1.0)
	bandpass(snap, r(1100.0, 1400.0), 1.2)
	normalize(snap, 1.0)
	mix(buf, snap, 0.22, 0.25)
	return finish(buf, 0.89, 0.02, 0.06)


## Jaws the size of a door slamming shut: teeth clacking together, and the
## thud of the head.
func _bite(v: int) -> PackedFloat32Array:
	var dur := 0.4
	var excite := impulse(int(dur * rate), 1.0)
	excite[int(r(0.006, 0.012) * rate)] = 0.8
	var teeth := modal(excite, [r(700.0, 820.0), r(1500.0, 1700.0), r(2600.0, 2900.0)], [0.04, 0.03, 0.02], [1.0, 0.8, 0.5])
	normalize(teeth, 1.0)
	var buf := thud(dur, 115.0, 64.0, 0.06, 0.3)
	mix(buf, teeth, 0.0, 0.8)
	return finish(buf, 0.89, 0.0005, 0.04)


# --- Nuevos: combate ---------------------------------------------------------------------

## A feint: the swing starts, then is checked short; leather creaks as the grip turns.
func _feint() -> PackedFloat32Array:
	var dur := 0.32
	var buf := swept_noise(dur, [[0.0, r(380.0, 460.0)], [0.4, r(1300.0, 1600.0)], [1.0, 500.0]], 2.4,
			[[0.0, 0.0], [0.3, 0.8], [0.42, 1.0], [0.5, 0.15], [1.0, 0.0]], 0.1)
	var excite := silence(dur)
	var t := 0.16
	while t < 0.28:
		excite[int(t * rate)] = r(0.4, 0.9)
		t += r(0.012, 0.02)
	var leather := modal(excite, [r(260.0, 320.0), r(620.0, 700.0)], [0.03, 0.02], [1.0, 0.5])
	normalize(leather, 1.0)
	mix(buf, leather, 0.0, 0.35)
	return finish(buf, 0.85, 0.005, 0.03)


## Stone struck (golems, the magma titan): a dull knock and grit.
func _hit_stone() -> PackedFloat32Array:
	var dur := 0.45
	var n := int(dur * rate)
	var excite := impulse(n, 1.0)
	_add(excite, crackle(n, 0.0, 0.06, 18, 0.6))
	var rock := modal(excite, [r(320.0, 380.0), r(760.0, 860.0), r(1500.0, 1700.0), r(2600.0, 2900.0)],
			[0.06, 0.05, 0.04, 0.03], [1.0, 0.8, 0.6, 0.4])
	normalize(rock, 1.0)
	var buf := thud(dur, r(110.0, 130.0), 55.0, 0.07, 0.3)
	mix(buf, rock, 0.0, 0.8)
	var grit := silence(dur)
	add_noise_burst(grit, 0.01, 0.3, 0.05, 1.0)
	bandpass(grit, 2200.0, 0.8)
	normalize(grit, 1.0)
	mix(buf, grit, 0.0, 0.3)
	return finish(buf, 0.89, 0.0005, 0.05)


## A blade through something not quite there: a hollow swish and a cold shimmer.
func _hit_ghost() -> PackedFloat32Array:
	var dur := 0.6
	var buf := swept_noise(dur, [[0.0, 2400.0], [0.3, 900.0], [1.0, 500.0]], 2.0,
			[[0.0, 0.0], [0.05, 1.0], [0.4, 0.4], [1.0, 0.0]])
	var sh := tone(dur, [[0.0, r(880.0, 990.0)], [1.0, 700.0]], [[0.0, 0.0], [0.05, 1.0], [1.0, 0.0]],
			[[1.0, 1.0], [1.5, 0.5], [2.02, 0.4]], [7.0, 0.02])
	normalize(sh, 1.0)
	mix(buf, sh, 0.0, 0.4)
	echo(buf, [0.09, 0.15], 0.3, 0.5)
	return finish(buf, 0.85, 0.002, 0.08)


## The guard broken: a heavy clang and the jar of the blow.
func _gbreak() -> PackedFloat32Array:
	var buf := _clang(r(300.0, 370.0), 1.2, 0.5, 0.9)
	var crack := silence(0.6)
	add_noise_burst(crack, 0.0, 0.12, 0.02, 1.0)
	bandpass(crack, 1800.0, 0.8)
	normalize(crack, 1.0)
	var out := silence(0.9)
	mix(out, buf, 0.0, 1.0)
	mix(out, crack, 0.0, 0.45)
	mix(out, thud(0.5, 140.0, 55.0, 0.08, 0.3), 0.0, 0.6)
	return finish(out, 0.89, 0.0005, 0.08)


## Dazed: a ringing in the ears.
func _stun() -> PackedFloat32Array:
	var buf := tone(1.0, [[0.0, 2100.0], [1.0, 2050.0]], [[0.0, 0.0], [0.04, 1.0], [0.4, 0.5], [1.0, 0.0]],
			[[1.0, 1.0], [1.003, 0.8], [2.0, 0.15]], [5.0, 0.004])
	var dong := fm(1.0, 520.0, 1.41, [[0.0, 3.0], [1.0, 0.3]], [[0.0, 0.0], [0.01, 1.0], [0.3, 0.3], [1.0, 0.0]])
	mix(buf, dong, 0.0, 0.5)
	return finish(buf, 0.8, 0.002, 0.1)


## An arrow striking home: a short thwack and the shaft quivering.
func _arrow_hit() -> PackedFloat32Array:
	var buf := thud(0.35, r(240.0, 280.0), 140.0, 0.018, 0.6)
	var hum := pluck(0.35, r(150.0, 190.0), 0.985, 0.85)
	decay(hum, 0.08)
	normalize(hum, 1.0)
	mix(buf, hum, 0.005, 0.35)
	mix(buf, _squelch(0.12, 0.03), 0.0, 0.3)
	return finish(buf, 0.89, 0.0005, 0.04)


# --- Nuevos: magia -----------------------------------------------------------------------

## Casting each element (a ball, a cone, a bolt).
func _cast(e: String, v: int) -> PackedFloat32Array:
	match e:
		"fuego":
			# A whoomph as the flame takes, and a hiss.
			var dur := 0.7
			var buf := swept_noise(dur, [[0.0, 160.0], [0.15, r(800.0, 950.0)], [1.0, 380.0]], 0.8,
					[[0.0, 0.0], [0.1, 1.0], [0.5, 0.5], [1.0, 0.0]], 0.9)
			_add(buf, crackle(buf.size(), 0.05, 0.6, 30, 0.4))
			return finish(buf, 0.89, 0.003, 0.08)
		"rayo":
			# A crackling zap: snapping sparks over a buzz.
			var dur := 0.55
			var n := int(dur * rate)
			var buzz := tone(dur, [[0.0, r(110.0, 130.0)], [1.0, 95.0]], [[0.0, 0.0], [0.03, 1.0], [0.6, 0.6], [1.0, 0.0]],
					[[1.0, 1.0], [3.0, 0.5], [5.0, 0.35], [7.0, 0.25], [9.0, 0.2], [11.0, 0.15]])
			for j in n:
				buzz[j] *= 0.4 + 0.6 * float(rng.randf() < 0.6)
			normalize(buzz, 1.0)
			var sparks := crackle(n, 0.0, dur * 0.8, 160, 1.0)
			bandpass(sparks, r(2600.0, 3400.0), 0.6)
			normalize(sparks, 1.0)
			var buf := silence(dur)
			mix(buf, buzz, 0.0, 0.55)
			mix(buf, sparks, 0.0, 0.8)
			return finish(buf, 0.89, 0.001, 0.06)
		"hielo":
			# Frost forming: a rising crystalline shimmer over a cold hiss.
			var dur := 0.8
			var buf := swept_noise(dur, [[0.0, 3000.0], [1.0, 7000.0]], 3.0, [[0.0, 0.0], [0.4, 0.7], [1.0, 0.0]])
			for k in 6:
				var f := r(1800.0, 4200.0)
				var bell := fm(0.5, f, 2.76, [[0.0, 1.5], [1.0, 0.1]], [[0.0, 0.0], [0.01, 1.0], [1.0, 0.0]])
				mix(buf, bell, r(0.0, 0.35), r(0.15, 0.3))
			return finish(buf, 0.8, 0.005, 0.1)
		"veneno":
			# Bubbling and a wet hiss.
			var dur := 0.75
			var buf := swept_noise(dur, [[0.0, 900.0], [1.0, 1400.0]], 1.5, [[0.0, 0.0], [0.2, 0.6], [1.0, 0.0]])
			for k in 9:
				var at := r(0.0, dur - 0.1)
				var f0 := r(300.0, 700.0)
				var bub := tone(0.07, [[0.0, f0], [1.0, f0 * 2.2]], [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]], [[1.0, 1.0]])
				mix(buf, bub, at, r(0.4, 0.8))
			return finish(buf, 0.85, 0.005, 0.08)
		"oscuridad":
			# A breath drawn backwards and a low, uneasy drone.
			var dur := 0.9
			var buf := swept_noise(dur, [[0.0, 300.0], [0.85, r(1200.0, 1500.0)], [1.0, 600.0]], 1.2,
					[[0.0, 0.0], [0.8, 1.0], [0.9, 0.3], [1.0, 0.0]], 0.4)
			var drone := tone(dur, [[0.0, 70.0], [1.0, 62.0]], [[0.0, 0.0], [0.3, 1.0], [0.85, 0.8], [1.0, 0.0]],
					[[1.0, 1.0], [1.01, 0.9], [1.5, 0.4], [2.03, 0.5], [2.97, 0.3]])
			normalize(drone, 1.0)
			mix(buf, drone, 0.0, 0.7)
			return finish(buf, 0.89, 0.01, 0.06)
		"viento":
			# A gust whirling out from the hand.
			var dur := 0.8
			var buf := swept_noise(dur, [[0.0, 400.0], [0.4, r(1600.0, 2000.0)], [1.0, 700.0]], 1.3,
					[[0.0, 0.0], [0.35, 1.0], [1.0, 0.0]], 0.3)
			for j in buf.size():
				buf[j] *= 0.6 + 0.4 * sin(TAU * 9.0 * j * inv_rate)
			return finish(buf, 0.85, 0.01, 0.08)
		"tierra":
			# The ground answering: a rumble and stones grinding.
			var dur := 0.8
			var buf := thud(dur, 70.0, 45.0, 0.35, 0.0)
			shape(buf, [[0.0, 0.0], [0.15, 1.0], [1.0, 0.0]])
			normalize(buf, 1.0)
			var grind := modal(crackle(int(dur * rate), 0.05, 0.6, 60, 1.0), [r(300.0, 360.0), r(700.0, 800.0), r(1400.0, 1600.0)],
					[0.04, 0.03, 0.02], [1.0, 0.7, 0.4])
			normalize(grind, 1.0)
			mix(buf, grind, 0.0, 0.5)
			return finish(buf, 0.89, 0.005, 0.08)
		"luz":
			# A bright chord swelling up.
			var dur := 0.9
			var root := r(520.0, 560.0)
			var buf := silence(dur)
			for ratio in [1.0, 1.25, 1.5, 2.0]:
				var t := tone(dur, [[0.0, root * ratio], [1.0, root * ratio * 1.02]], [[0.0, 0.0], [0.5, 1.0], [1.0, 0.0]],
						[[1.0, 1.0], [2.0, 0.3], [3.0, 0.1]], [6.0, 0.006])
				mix(buf, t, 0.0, 0.3)
			mix(buf, swept_noise(dur, [[0.0, 4000.0], [1.0, 8000.0]], 4.0, [[0.0, 0.0], [0.6, 1.0], [1.0, 0.0]]), 0.0, 0.15)
			return finish(buf, 0.8, 0.01, 0.1)
	return finish(silence(0.05))


## A spell landing, by element.
func _impact(e: String, v: int) -> PackedFloat32Array:
	match e:
		"fuego":
			# An explosion: a boom, a blast of roaring air, crackles.
			var dur := 1.3
			var buf := thud(dur, r(90.0, 110.0), 40.0, 0.22, 0.5)
			var blast := swept_noise(dur, [[0.0, 1500.0], [0.1, 700.0], [1.0, 250.0]], 0.7,
					[[0.0, 1.0], [0.25, 0.5], [1.0, 0.0]], 1.0)
			mix(buf, blast, 0.0, 0.8)
			_add(buf, crackle(buf.size(), 0.05, 1.0, 50, 0.3))
			return finish(buf, 0.89, 0.0005, 0.2)
		"rayo":
			return _thunder()
		"hielo":
			# Ice shattering: a crack and a spray of tinkling shards.
			var dur := 0.9
			var n := int(dur * rate)
			var excite := crackle(n, 0.0, 0.25, 80, 1.0)
			excite[0] += 1.5
			var shards := modal(excite, [r(2200.0, 2500.0), r(3300.0, 3700.0), r(4600.0, 5000.0), r(6000.0, 6600.0), r(1600.0, 1800.0)],
					[0.18, 0.14, 0.1, 0.08, 0.2], [1.0, 0.9, 0.7, 0.5, 0.6])
			normalize(shards, 1.0)
			var buf := thud(dur, 160.0, 80.0, 0.04, 0.6)
			mix(buf, shards, 0.0, 0.8)
			return finish(buf, 0.89, 0.0005, 0.1)
		"veneno":
			# A splat and a sizzle.
			var dur := 0.9
			var buf := _squelch(dur, 0.08)
			var sizzle := swept_noise(dur, [[0.0, 5000.0], [1.0, 3500.0]], 1.0, [[0.0, 0.0], [0.05, 0.6], [1.0, 0.0]])
			_add(sizzle, crackle(sizzle.size(), 0.05, 0.7, 70, 0.6))
			mix(buf, sizzle, 0.02, 0.5)
			return finish(buf, 0.85, 0.0005, 0.1)
		"oscuridad":
			# Collapsing inward: a falling boom and its echo.
			var dur := 1.4
			var buf := thud(dur, 160.0, 30.0, 0.3, 0.2)
			var suck := swept_noise(dur, [[0.0, 1800.0], [0.4, 200.0], [1.0, 80.0]], 1.0, [[0.0, 1.0], [0.5, 0.4], [1.0, 0.0]], 0.5)
			mix(buf, suck, 0.0, 0.6)
			echo(buf, [0.18, 0.31], 0.35, 0.5)
			return finish(buf, 0.89, 0.001, 0.2)
		"viento":
			# A burst of wind going past.
			var dur := 0.9
			var buf := swept_noise(dur, [[0.0, 2500.0], [0.2, 900.0], [1.0, 300.0]], 0.9, [[0.0, 0.0], [0.04, 1.0], [1.0, 0.0]], 0.6)
			return finish(buf, 0.85, 0.002, 0.1)
		"tierra":
			# Stone bursting from the ground.
			var dur := 1.0
			var buf := thud(dur, r(85.0, 100.0), 42.0, 0.15, 0.6)
			var rocks := modal(crackle(int(dur * rate), 0.0, 0.5, 40, 1.0), [r(380.0, 450.0), r(900.0, 1000.0), r(1700.0, 1900.0)],
					[0.05, 0.04, 0.03], [1.0, 0.8, 0.5])
			normalize(rocks, 1.0)
			mix(buf, rocks, 0.0, 0.6)
			return finish(buf, 0.89, 0.0005, 0.12)
		"luz":
			# A radiant flash: a chime cluster and a soft boom.
			var dur := 1.2
			var buf := thud(dur, 120.0, 70.0, 0.1, 0.0)
			for k in 5:
				var f := r(900.0, 2400.0)
				mix(buf, fm(0.9, f, 3.5, [[0.0, 2.0], [1.0, 0.0]], [[0.0, 0.0], [0.005, 1.0], [1.0, 0.0]]), r(0.0, 0.08), 0.35)
			return finish(buf, 0.85, 0.0005, 0.15)
	return finish(silence(0.05))


## A spell charging: a rising hum.
func _charge() -> PackedFloat32Array:
	var dur := 1.0
	var buf := tone(dur, [[0.0, 180.0], [1.0, 360.0]], [[0.0, 0.0], [0.8, 1.0], [1.0, 0.0]],
			[[1.0, 1.0], [2.0, 0.5], [3.0, 0.3], [4.01, 0.2]], [7.0, 0.01])
	mix(buf, swept_noise(dur, [[0.0, 800.0], [1.0, 3200.0]], 2.0, [[0.0, 0.0], [0.9, 1.0], [1.0, 0.0]]), 0.0, 0.3)
	return finish(buf, 0.8, 0.01, 0.05)


func _spell_shield() -> PackedFloat32Array:
	var dur := 0.9
	var buf := swept_noise(dur, [[0.0, 300.0], [0.3, 1500.0], [1.0, 600.0]], 1.2, [[0.0, 0.0], [0.25, 1.0], [1.0, 0.0]], 0.3)
	var hum := tone(dur, [[0.0, 220.0], [1.0, 225.0]], [[0.0, 0.0], [0.3, 1.0], [1.0, 0.0]], [[1.0, 1.0], [2.0, 0.6], [3.0, 0.4]], [5.0, 0.01])
	normalize(hum, 1.0)
	mix(buf, hum, 0.0, 0.5)
	return finish(buf, 0.85, 0.01, 0.1)


func _shield_hit() -> PackedFloat32Array:
	var dur := 0.5
	var buf := thud(dur, 200.0, 120.0, 0.05, 0.2)
	mix(buf, fm(dur, 660.0, 1.5, [[0.0, 2.5], [1.0, 0.2]], [[0.0, 0.0], [0.01, 1.0], [1.0, 0.0]]), 0.0, 0.5)
	return finish(buf, 0.85, 0.0005, 0.05)


## Switching element: a soft two-note chime.
func _set_element() -> PackedFloat32Array:
	var buf := silence(0.4)
	mix(buf, fm(0.3, 880.0, 2.0, [[0.0, 1.0], [1.0, 0.0]], [[0.0, 0.0], [0.01, 1.0], [1.0, 0.0]]), 0.0, 0.6)
	mix(buf, fm(0.3, 1320.0, 2.0, [[0.0, 1.0], [1.0, 0.0]], [[0.0, 0.0], [0.01, 1.0], [1.0, 0.0]]), 0.07, 0.5)
	return finish(buf, 0.7, 0.001, 0.05)


# --- Nuevos: movimiento ------------------------------------------------------------------

## A boot on planks: a hollow knock and a creak.
func _step_wood() -> PackedFloat32Array:
	var dur := 0.2
	var n := int(dur * rate)
	var excite := impulse(n, 1.0)
	excite[int(r(0.025, 0.04) * rate)] = r(0.3, 0.5)
	var planks := modal(excite, [r(170.0, 210.0), r(380.0, 450.0), r(820.0, 950.0)], [0.06, 0.04, 0.03], [1.0, 0.7, 0.4])
	normalize(planks, 1.0)
	var buf := silence(dur)
	mix(buf, planks, 0.0, 0.8)
	add_noise_burst(buf, 0.0, 0.05, 0.008, 0.2)
	return finish(buf, 0.89, 0.001, 0.02)


## A foot in shallow water: a slap and a splash.
func _step_water() -> PackedFloat32Array:
	var dur := 0.3
	var buf := silence(dur)
	add_noise_burst(buf, 0.0, 0.25, r(0.04, 0.06), 1.0)
	bandpass_sweep(buf, [[0.0, r(1400.0, 1800.0)], [1.0, 700.0]], 1.2)
	normalize(buf, 1.0)
	for k in 3:
		var f0 := r(500.0, 900.0)
		mix(buf, tone(0.05, [[0.0, f0], [1.0, f0 * 1.8]], [[0.0, 0.0], [0.3, 1.0], [1.0, 0.0]], [[1.0, 1.0]]), r(0.04, 0.18), 0.25)
	return finish(buf, 0.89, 0.002, 0.03)


## Pushing off: cloth swishes and a breath.
func _jump() -> PackedFloat32Array:
	var buf := swept_noise(0.25, [[0.0, 600.0], [0.4, 1400.0], [1.0, 800.0]], 1.0, [[0.0, 0.0], [0.3, 1.0], [1.0, 0.0]], 0.2)
	mix(buf, thud(0.25, 120.0, 70.0, 0.02, 0.1), 0.0, 0.4)
	return finish(buf, 0.85, 0.002, 0.03)


## A roll: shoulder down, cloth tumbling, back up.
func _roll() -> PackedFloat32Array:
	var dur := 0.6
	var buf := silence(dur)
	mix(buf, thud(0.3, r(110.0, 125.0), 60.0, 0.05, 0.15), 0.02, 0.8)
	mix(buf, thud(0.3, r(100.0, 115.0), 60.0, 0.04, 0.1), r(0.24, 0.3), 0.5)
	var cloth := swept_noise(dur, [[0.0, 700.0], [0.5, 1300.0], [1.0, 600.0]], 0.8, [[0.0, 0.0], [0.1, 1.0], [0.7, 0.6], [1.0, 0.0]])
	_add(cloth, crackle(cloth.size(), 0.05, 0.4, 14, 0.4))
	mix(buf, cloth, 0.0, 0.55)
	return finish(buf, 0.85, 0.002, 0.05)


## A vault: hands slap the ledge, a heave of cloth.
func _vault() -> PackedFloat32Array:
	var dur := 0.5
	var buf := silence(dur)
	var slap := silence(0.1)
	add_noise_burst(slap, 0.0, 0.1, 0.008, 1.0)
	bandpass(slap, 1100.0, 0.9)
	normalize(slap, 1.0)
	mix(buf, slap, 0.0, 0.8)
	mix(buf, slap, 0.03, 0.6)
	mix(buf, swept_noise(0.35, [[0.0, 500.0], [0.5, 1500.0], [1.0, 700.0]], 1.0, [[0.0, 0.0], [0.4, 1.0], [1.0, 0.0]]), 0.08, 0.5)
	mix(buf, thud(0.2, 115.0, 65.0, 0.03, 0.1), 0.3, 0.5)
	return finish(buf, 0.85, 0.001, 0.04)


## Climbing: boots scraping rock, a hand grabbing.
func _climb() -> PackedFloat32Array:
	var dur := 0.35
	var buf := swept_noise(dur, [[0.0, 2200.0], [1.0, 1400.0]], 1.4, [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]])
	_add(buf, crackle(buf.size(), 0.0, 0.25, 20, 0.6))
	lowpass(buf, 3000.0)
	return finish(buf, 0.8, 0.003, 0.03)


## Into the water (`big`) or a swimming stroke.
func _splash(big: bool) -> PackedFloat32Array:
	var dur := 0.9 if big else 0.5
	var buf := silence(dur)
	add_noise_burst(buf, 0.0, dur, 0.12 if big else 0.07, 1.0)
	bandpass_sweep(buf, [[0.0, 2200.0 if big else 1500.0], [1.0, 500.0]], 0.8)
	normalize(buf, 1.0)
	if big:
		mix(buf, thud(dur, 120.0, 60.0, 0.06, 0.1), 0.0, 0.5)
	for k in (10 if big else 4):
		var f0 := r(400.0, 1000.0)
		mix(buf, tone(0.06, [[0.0, f0], [1.0, f0 * 2.0]], [[0.0, 0.0], [0.3, 1.0], [1.0, 0.0]], [[1.0, 1.0]]),
				r(0.05, dur - 0.1), r(0.1, 0.3))
	return finish(buf, 0.85, 0.005, 0.08)


## A dash: air rushing past.
func _dash() -> PackedFloat32Array:
	var buf := swept_noise(0.4, [[0.0, 500.0], [0.3, 2200.0], [1.0, 900.0]], 1.0, [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]], 0.3)
	return finish(buf, 0.85, 0.002, 0.05)


## A gust (double jump, taking flight).
func _air_whoosh() -> PackedFloat32Array:
	var buf := swept_noise(0.6, [[0.0, 250.0], [0.35, 900.0], [1.0, 300.0]], 0.9, [[0.0, 0.0], [0.3, 1.0], [1.0, 0.0]], 0.8)
	return finish(buf, 0.85, 0.005, 0.08)


## A boar's trotter: lighter and higher than a hoof.
func _hoof_soft() -> PackedFloat32Array:
	var buf := thud(0.12, r(260.0, 320.0), r(150.0, 180.0), 0.018, 0.5)
	var dirt := silence(0.12)
	add_noise_burst(dirt, 0.0, 0.12, 0.015, 1.0)
	lowpass(dirt, 2400.0)
	normalize(dirt, 1.0)
	mix(buf, dirt, 0.0, 0.5)
	return finish(buf, 0.89, 0.0005, 0.02)


## A big paw (wolf, bear): soft.
func _paw() -> PackedFloat32Array:
	var buf := silence(0.15)
	add_noise_burst(buf, 0.0, 0.12, 0.02, 1.0)
	lowpass(buf, 900.0)
	normalize(buf, 1.0)
	mix(buf, thud(0.12, 90.0, 60.0, 0.025, 0.0), 0.0, 0.6)
	return finish(buf, 0.85, 0.002, 0.02)


# --- Nuevos: criaturas -------------------------------------------------------------------

## A wolf's howl: rising into a long, wavering "ooo" that falls away.
func _howl(v: int) -> PackedFloat32Array:
	var top := r(560.0, 650.0)
	var buf := _say({"dur": r(2.2, 2.6), "fscale": 1.5, "formants": 3,
			"vowels": [[0.0, &"oo"], [0.25, &"o"], [0.8, &"oo"], [1.0, &"u"]],
			"f0": [[0.0, top * 0.55], [0.18, top], [0.7, top * 0.97], [1.0, top * 0.62]],
			"amp": [[0.0, 0.0], [0.12, 0.8], [0.3, 1.0], [0.8, 0.85], [1.0, 0.0]],
			"breath": 0.12, "rasp": 0.05, "jitter": 0.006, "vib": [5.0, 0.012], "oq": 0.6})
	echo(buf, [0.23, 0.41], 0.25, 0.35)
	return finish(buf, 0.89, 0.02, 0.2)


## A wolf snapping: a small, quick clack of teeth.
func _small_bite() -> PackedFloat32Array:
	var dur := 0.25
	var excite := impulse(int(dur * rate), 1.0)
	excite[int(r(0.004, 0.008) * rate)] = 0.8
	var teeth := modal(excite, [r(1300.0, 1500.0), r(2600.0, 2900.0), r(4200.0, 4600.0)], [0.025, 0.02, 0.015], [1.0, 0.8, 0.5])
	normalize(teeth, 1.0)
	var buf := thud(dur, 200.0, 110.0, 0.02, 0.2)
	mix(buf, teeth, 0.0, 0.8)
	return finish(buf, 0.89, 0.0005, 0.03)


## A bear's paw raking the air.
func _swipe() -> PackedFloat32Array:
	var dur := 0.45
	var buf := swept_noise(dur, [[0.0, 160.0], [0.5, r(650.0, 750.0)], [1.0, 180.0]], 1.2,
			[[0.0, 0.0], [0.45, 1.0], [0.7, 0.4], [1.0, 0.0]], 0.7)
	return finish(buf, 0.89, 0.01, 0.04)


## A boar charging: rapid snorting grunts.
func _boar_charge() -> PackedFloat32Array:
	var buf := _say({"dur": 0.9, "fscale": 1.2, "vowels": [[0.0, &"u"], [1.0, &"o"]],
			"f0": [[0.0, 170.0], [0.5, 210.0], [1.0, 180.0]],
			"amp": [[0.0, 0.0], [0.05, 1.0], [0.9, 0.9], [1.0, 0.0]], "breath": 0.6,
			"rasp": 0.9, "jitter": 0.06, "flutter": [7.5, 0.95], "oq": 0.4, "drive": 2.5})
	return buf


## A deer's alarm bark: short, hoarse, high.
func _deer_alarm() -> PackedFloat32Array:
	return _say({"dur": r(0.28, 0.36), "fscale": 1.35, "vowels": [[0.0, &"ae"], [1.0, &"u"]],
			"f0": [[0.0, r(520.0, 600.0)], [0.2, r(680.0, 760.0)], [1.0, 420.0]],
			"amp": [[0.0, 0.0], [0.03, 1.0], [0.4, 0.7], [1.0, 0.0]], "breath": 0.6,
			"rasp": 0.6, "jitter": 0.04, "oq": 0.4, "drive": 2.2})


func _deer_death() -> PackedFloat32Array:
	return _say({"dur": 0.9, "fscale": 1.35, "vowels": [[0.0, &"e"], [1.0, &"u"]],
			"f0": [[0.0, 700.0], [0.2, 760.0], [1.0, 300.0]], "vib": [9.0, 0.04],
			"amp": [[0.0, 0.0], [0.04, 1.0], [0.6, 0.5], [1.0, 0.0]], "breath": [[0.0, 0.3], [1.0, 0.7]],
			"rasp": 0.4, "oq": 0.45, "drive": 1.5})


## A wyvern's screech: a dragon's throat, much higher and torn.
func _screech() -> PackedFloat32Array:
	return _say({"dur": r(1.0, 1.2), "fscale": 0.9, "vowels": [[0.0, &"ae"], [0.5, &"i"], [1.0, &"a"]],
			"f0": [[0.0, 700.0], [0.2, r(1250.0, 1400.0)], [0.6, 1100.0], [1.0, 600.0]],
			"amp": [[0.0, 0.0], [0.05, 1.0], [0.7, 0.8], [1.0, 0.0]], "breath": 0.4,
			"rasp": [[0.0, 0.5], [1.0, 0.9]], "jitter": 0.05, "vib": [11.0, 0.03], "oq": 0.35, "drive": 3.5})


## A spider's hiss: a fluttering high hiss.
func _hiss() -> PackedFloat32Array:
	var dur := r(0.7, 0.9)
	var buf := swept_noise(dur, [[0.0, 4500.0], [0.3, 6000.0], [1.0, 3800.0]], 1.4,
			[[0.0, 0.0], [0.08, 1.0], [0.7, 0.7], [1.0, 0.0]])
	var flut := r(22.0, 30.0)
	for j in buf.size():
		buf[j] *= 0.55 + 0.45 * sin(TAU * flut * j * inv_rate)
	mix(buf, _chitter_buf(dur), 0.0, 0.4)
	return finish(buf, 0.85, 0.005, 0.06)


func _chitter() -> PackedFloat32Array:
	return finish(_chitter_buf(0.5), 0.8, 0.001, 0.03)


## Legs and mandibles clicking.
func _chitter_buf(dur: float) -> PackedFloat32Array:
	var n := int(dur * rate)
	var excite := silence(dur)
	var t := 0.0
	while t < dur - 0.02:
		excite[int(t * rate)] = r(0.5, 1.0)
		t += r(0.018, 0.045)
	var buf := modal(excite, [r(2600.0, 3000.0), r(4200.0, 4800.0)], [0.012, 0.008], [1.0, 0.6])
	normalize(buf, 1.0)
	return buf


## Goblins (small, high, nasal) and orcs (big, low, rough).
func _brute(kind: String, what: String, v: int) -> PackedFloat32Array:
	var gob := kind == "goblin"
	var f := r(205.0, 235.0) if gob else r(68.0, 78.0)
	var fs := 1.38 if gob else 0.8
	var rasp := 0.45 if gob else 0.75
	var drive := 2.6 if gob else 3.2
	match what:
		"grunt":  # an attack: "Hrah!", "Gah!"
			var vowels: Array = [[[0.0, &"u"], [0.4, &"a"]], [[0.0, &"ae"], [1.0, &"a"]], [[0.0, &"a"], [1.0, &"u"]]][v % 3]
			return _say({"dur": r(0.26, 0.38), "fscale": fs, "vowels": vowels,
					"f0": [[0.0, f * 1.3], [0.25, f * r(1.6, 1.8)], [1.0, f * 1.05]],
					"amp": [[0.0, 0.0], [0.06, 1.0], [0.5, 0.8], [1.0, 0.0]],
					"voicing": [[0.0, 0.2], [0.1, 1.0]], "breath": 0.35, "rasp": rasp, "jitter": 0.03, "oq": 0.4, "drive": drive})
		"cry":  # a battle cry: long, wavering, with a snarl in it
			var vowels: Array = [[[0.0, &"a"], [0.3, &"ae"], [1.0, &"o"]], [[0.0, &"u"], [0.25, &"a"], [1.0, &"a"]]][v % 2]
			var flut := [r(9.0, 12.0), 0.35] if gob else [r(6.0, 8.0), 0.2]
			return _say({"dur": r(0.9, 1.15), "fscale": fs, "vowels": vowels,
					"f0": [[0.0, f * 1.4], [0.2, f * r(2.1, 2.3)], [0.75, f * 2.0], [1.0, f * 1.3]],
					"amp": [[0.0, 0.0], [0.08, 0.9], [0.25, 1.0], [0.8, 0.9], [1.0, 0.0]],
					"breath": 0.15, "rasp": rasp + 0.15, "jitter": 0.03, "flutter": flut, "vib": [6.5, 0.025],
					"oq": 0.38, "drive": drive})
		"hurt":
			return _say({"dur": r(0.22, 0.32), "fscale": fs, "vowels": [[0.0, &"e"], [1.0, &"u"]],
					"f0": [[0.0, f * 2.0], [0.3, f * 1.7], [1.0, f * 1.2]],
					"amp": [[0.0, 0.0], [0.03, 1.0], [0.4, 0.6], [1.0, 0.0]],
					"breath": 0.3, "rasp": rasp, "oq": 0.42, "drive": drive})
		"death":
			return _say({"dur": r(0.9, 1.1), "fscale": fs, "vowels": [[0.0, &"ae"], [0.4, &"a"], [1.0, &"u"]],
					"f0": [[0.0, f * 2.4], [0.15, f * 2.7], [0.6, f * 1.8], [1.0, f * 0.9]],
					"amp": [[0.0, 0.0], [0.03, 1.0], [0.6, 0.6], [1.0, 0.0]],
					"voicing": [[0.0, 1.0], [0.7, 0.8], [1.0, 0.1]], "breath": [[0.0, 0.15], [1.0, 0.6]],
					"rasp": [[0.0, rasp], [1.0, 0.9]], "jitter": 0.03, "oq": 0.4, "drive": drive})
	return finish(silence(0.05))


## A war horn: a brassy blast that bends up into its note, swells and fades,
## echoing off the hills.
func _horn(v: int) -> PackedFloat32Array:
	var f := r(92.0, 100.0) if v == 0 else r(118.0, 126.0)
	var dur := 2.6
	var harm := []
	for k in 14:
		harm.append([float(k + 1), 1.0 / pow(k + 1, 0.85)])
	var buf := tone(dur, [[0.0, f * 0.82], [0.08, f], [0.9, f * 1.005], [1.0, f * 0.97]],
			[[0.0, 0.0], [0.08, 0.7], [0.25, 1.0], [0.8, 0.9], [1.0, 0.0]], harm, [4.5, 0.006])
	# The bell opens as the player blows harder.
	lowpass_sweep(buf, [[0.0, 300.0], [0.2, 1500.0], [0.8, 1300.0], [1.0, 500.0]])
	lowpass(buf, 2400.0)
	normalize(buf, 1.0)
	var breath := swept_noise(dur, [[0.0, 900.0], [1.0, 700.0]], 1.5, [[0.0, 0.0], [0.1, 1.0], [0.9, 0.6], [1.0, 0.0]])
	mix(buf, breath, 0.0, 0.06)
	saturate(buf, 1.6)
	var out := silence(dur + 0.9)
	mix(out, buf, 0.0, 1.0)
	echo(out, [0.37, 0.61], 0.3, 0.45)
	return finish(out, 0.89, 0.01, 0.4)


## A spectre's wail: a breathy, gliding, hollow moan with a cold echo.
func _wail(v: int) -> PackedFloat32Array:
	var f := r(330.0, 380.0)
	var buf := _say({"dur": r(1.8, 2.2), "fscale": 1.25, "formants": 3,
			"vowels": [[0.0, &"oo"], [0.4, &"o"], [0.7, &"u"], [1.0, &"oo"]],
			"f0": [[0.0, f * 0.8], [0.25, f * 1.35], [0.55, f * 1.05], [0.8, f * 1.25], [1.0, f * 0.7]],
			"amp": [[0.0, 0.0], [0.2, 0.9], [0.5, 0.7], [0.75, 1.0], [1.0, 0.0]],
			"breath": 0.7, "voicing": 0.6, "rasp": 0.05, "jitter": 0.01, "vib": [4.0, 0.035], "oq": 0.65, "bw": 1.6})
	echo(buf, [0.17, 0.29, 0.44], 0.4, 0.6)
	return finish(buf, 0.85, 0.05, 0.3)


## A golem stirring: stone grinding on stone.
func _golem() -> PackedFloat32Array:
	var dur := 1.2
	var n := int(dur * rate)
	var excite := crackle(n, 0.0, dur, 160, 1.0)
	var grind := modal(excite, [r(140.0, 170.0), r(320.0, 380.0), r(700.0, 800.0)], [0.05, 0.04, 0.03], [1.0, 0.8, 0.5])
	normalize(grind, 1.0)
	var buf := thud(dur, 60.0, 40.0, 0.5, 0.0)
	shape(buf, [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]])
	normalize(buf, 1.0)
	mix(buf, grind, 0.0, 0.7)
	shape(buf, [[0.0, 0.0], [0.15, 1.0], [0.8, 0.8], [1.0, 0.0]])
	return finish(buf, 0.89, 0.01, 0.1)


# --- Nuevos: mundo e interfaz ------------------------------------------------------------

## A hinge squealing.
func _squeak(dur: float, f0: float, f1: float) -> PackedFloat32Array:
	var n := int(dur * rate)
	var excite := silence(dur)
	var t := 0.0
	var pace := r(90.0, 120.0)
	while t < dur - 0.01:
		excite[int(t * rate)] = r(0.4, 1.0)
		t += 1.0 / pace
		pace = clampf(pace * r(0.97, 1.04), 60.0, 220.0)
	var buf := modal(excite, [f0, f0 * 2.1, f0 * 3.3], [0.03, 0.02, 0.015], [1.0, 0.6, 0.3])
	bandpass_sweep(buf, [[0.0, f0], [1.0, f1]], 0.8)
	normalize(buf, 1.0)
	return buf


## A chest's lid creaking up and falling back.
func _chest() -> PackedFloat32Array:
	var dur := 0.9
	var buf := silence(dur)
	mix(buf, _squeak(0.5, r(700.0, 800.0), 1100.0), 0.0, 0.6)
	mix(buf, thud(0.3, 170.0, 90.0, 0.05, 0.4), 0.48, 0.8)
	var excite := impulse(int(0.3 * rate), 1.0)
	var wood := modal(excite, [r(220.0, 260.0), r(500.0, 560.0), r(1000.0, 1100.0)], [0.08, 0.05, 0.03], [1.0, 0.6, 0.3])
	normalize(wood, 1.0)
	mix(buf, wood, 0.48, 0.5)
	# what glitters inside
	mix(buf, fm(0.35, 2100.0, 2.4, [[0.0, 1.0], [1.0, 0.0]], [[0.0, 0.0], [0.01, 1.0], [1.0, 0.0]]), 0.55, 0.2)
	return finish(buf, 0.89, 0.003, 0.05)


## A heavy door: a long groan and a boom as it stops.
func _door() -> PackedFloat32Array:
	var dur := 1.6
	var buf := silence(dur)
	mix(buf, _squeak(1.1, r(260.0, 300.0), 420.0), 0.0, 0.7)
	mix(buf, thud(0.5, 110.0, 50.0, 0.12, 0.4), 1.05, 1.0)
	var grit := silence(dur)
	add_noise_burst(grit, 0.0, 1.0, 0.4, 1.0)
	lowpass(grit, 700.0)
	normalize(grit, 1.0)
	mix(buf, grit, 0.0, 0.25)
	echo(buf, [0.13, 0.21], 0.3, 0.3)
	return finish(buf, 0.89, 0.01, 0.15)


## A ring of keys jingling.
func _keys() -> PackedFloat32Array:
	var dur := 0.6
	var n := int(dur * rate)
	var excite := crackle(n, 0.0, 0.35, 22, 1.0)
	var buf := modal(excite, [r(2900.0, 3200.0), r(4100.0, 4500.0), r(5300.0, 5700.0), r(2300.0, 2500.0)],
			[0.12, 0.1, 0.08, 0.14], [1.0, 0.8, 0.6, 0.7])
	return finish(buf, 0.85, 0.002, 0.05)


## Coins: two bright little chimes.
func _coin(v: int) -> PackedFloat32Array:
	var buf := silence(0.5)
	var f := r(1900.0, 2100.0)
	mix(buf, fm(0.4, f, 2.41, [[0.0, 2.0], [1.0, 0.0]], [[0.0, 0.0], [0.003, 1.0], [1.0, 0.0]]), 0.0, 0.7)
	mix(buf, fm(0.35, f * 1.5, 2.41, [[0.0, 2.0], [1.0, 0.0]], [[0.0, 0.0], [0.003, 1.0], [1.0, 0.0]]), 0.07, 0.6)
	return finish(buf, 0.8, 0.0005, 0.05)


## Something picked up: a soft pop and a rustle.
func _pickup(v: int) -> PackedFloat32Array:
	var buf := tone(0.12, [[0.0, r(420.0, 480.0)], [1.0, r(820.0, 900.0)]], [[0.0, 0.0], [0.1, 1.0], [1.0, 0.0]],
			[[1.0, 1.0], [2.0, 0.2]])
	var out := silence(0.25)
	mix(out, buf, 0.0, 0.7)
	mix(out, swept_noise(0.2, [[0.0, 1500.0], [1.0, 900.0]], 1.0, [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]]), 0.02, 0.3)
	return finish(out, 0.75, 0.001, 0.03)


## Crafting: a hammer on an anvil twice, and a sparkle.
func _craft() -> PackedFloat32Array:
	var dur := 1.0
	var buf := silence(dur)
	for k in 2:
		var excite := impulse(int(0.5 * rate), 1.0)
		var base := r(1250.0, 1400.0)
		var ring := modal(excite, [base, base * 2.32, base * 3.8, base * 5.1], [0.5, 0.35, 0.2, 0.12], [1.0, 0.6, 0.4, 0.3])
		normalize(ring, 1.0)
		mix(buf, ring, k * 0.28, 0.7)
		mix(buf, thud(0.2, 300.0, 180.0, 0.02, 0.6), k * 0.28, 0.4)
	for k in 4:
		mix(buf, fm(0.4, r(2500.0, 4000.0), 3.0, [[0.0, 1.0], [1.0, 0.0]], [[0.0, 0.0], [0.01, 1.0], [1.0, 0.0]]), r(0.6, 0.75), 0.15)
	return finish(buf, 0.89, 0.0005, 0.08)


## A piece built: two mallet blows on wood.
func _build_knock() -> PackedFloat32Array:
	var dur := 0.5
	var buf := silence(dur)
	for k in 2:
		var excite := impulse(int(0.3 * rate), 1.0)
		var wood := modal(excite, [r(240.0, 280.0), r(560.0, 640.0), r(1100.0, 1250.0)], [0.07, 0.05, 0.03], [1.0, 0.7, 0.4])
		normalize(wood, 1.0)
		mix(buf, wood, k * r(0.16, 0.2), 1.0 - k * 0.3)
	mix(buf, thud(0.3, 150.0, 80.0, 0.04, 0.3), 0.0, 0.5)
	return finish(buf, 0.89, 0.0005, 0.04)


## A piece torn down: boards cracking and falling.
func _unbuild() -> PackedFloat32Array:
	var buf := _shield_break()
	return buf


## Level up: a rising arpeggio of bells.
func _level_up() -> PackedFloat32Array:
	var dur := 1.6
	var buf := silence(dur)
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for k in notes.size():
		var bell := fm(1.0, notes[k], 2.0, [[0.0, 1.6], [1.0, 0.1]], [[0.0, 0.0], [0.005, 1.0], [0.3, 0.4], [1.0, 0.0]])
		mix(buf, bell, k * 0.11, 0.45)
	var pad := tone(1.2, [[0.0, 523.25], [1.0, 523.25]], [[0.0, 0.0], [0.3, 1.0], [1.0, 0.0]],
			[[1.0, 1.0], [1.5, 0.6], [2.0, 0.5], [2.5, 0.3]], [5.0, 0.004])
	normalize(pad, 1.0)
	mix(buf, pad, 0.35, 0.3)
	return finish(buf, 0.8, 0.001, 0.2)


## A menu click: a short woody tick.
func _ui_click(v: int) -> PackedFloat32Array:
	var dur := 0.06
	var excite := impulse(int(dur * rate), 1.0)
	var base := r(1700.0, 1900.0) if v == 0 else r(1300.0, 1450.0)
	var buf := modal(excite, [base, base * 2.3], [0.02, 0.012], [1.0, 0.4])
	return finish(buf, 0.6, 0.0002, 0.01)


## A window opening (rising) or closing (falling): parchment swish.
func _ui_swish(up: bool) -> PackedFloat32Array:
	var lo := 700.0
	var hi := 2600.0
	var buf := swept_noise(0.22, [[0.0, lo if up else hi], [1.0, hi if up else lo]], 1.6,
			[[0.0, 0.0], [0.3, 1.0], [1.0, 0.0]])
	mix(buf, tone(0.12, [[0.0, 600.0 if up else 900.0], [1.0, 900.0 if up else 600.0]], [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]],
			[[1.0, 1.0]]), 0.0, 0.3)
	return finish(buf, 0.55, 0.002, 0.03)


## A sting: a predator leaps on you (`pounce`, sharp and loud) or you are
## pinned and must fight free (low and tense).
func _sting(pounce: bool) -> PackedFloat32Array:
	var dur := 1.2 if pounce else 1.6
	var root := 73.4 if pounce else 61.7
	var buf := silence(dur)
	# A cluster of detuned brassy tones: a hit for the pounce, a swell for the struggle.
	var amp: Array = [[0.0, 0.0], [0.01, 1.0], [0.2, 0.5], [1.0, 0.0]] if pounce else [[0.0, 0.0], [0.7, 1.0], [0.85, 0.7], [1.0, 0.0]]
	for ratio in [1.0, 1.06, 1.5, 2.0, 2.12]:
		var harm := [[1.0, 1.0], [2.0, 0.5], [3.0, 0.33], [4.0, 0.25], [5.0, 0.2]]
		mix(buf, tone(dur, [[0.0, root * ratio], [1.0, root * ratio * (0.98 if pounce else 1.0)]], amp, harm, [5.0, 0.005]), 0.0, 0.25)
	lowpass(buf, 1800.0)
	normalize(buf, 1.0)
	if pounce:
		mix(buf, thud(dur, 90.0, 40.0, 0.15, 0.5), 0.0, 0.7)
		mix(buf, swept_noise(0.4, [[0.0, 3000.0], [1.0, 800.0]], 1.0, [[0.0, 1.0], [1.0, 0.0]]), 0.0, 0.4)
	else:
		for k in 4:  # a heartbeat under it
			mix(buf, thud(0.2, 70.0, 45.0, 0.05, 0.0), k * 0.38, 0.6)
			mix(buf, thud(0.2, 65.0, 45.0, 0.04, 0.0), k * 0.38 + 0.14, 0.4)
	return finish(buf, 0.85, 0.001, 0.15)


## Struggling against a creature: a scuffle and a short effort.
func _mash() -> PackedFloat32Array:
	var buf := swept_noise(0.22, [[0.0, 500.0], [0.5, 1200.0], [1.0, 600.0]], 0.9, [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]], 0.5)
	mix(buf, thud(0.2, r(110.0, 130.0), 70.0, 0.03, 0.2), 0.0, 0.6)
	return finish(buf, 0.8, 0.001, 0.03)


## A drop of blood: a small wet tick.
func _bleed() -> PackedFloat32Array:
	var buf := tone(0.09, [[0.0, r(900.0, 1100.0)], [1.0, r(300.0, 400.0)]], [[0.0, 0.0], [0.05, 1.0], [1.0, 0.0]], [[1.0, 1.0]])
	mix(buf, _squelch(0.09, 0.02), 0.0, 0.5)
	return finish(buf, 0.6, 0.0005, 0.02)


## News of a conquest: distant war drums and a low brass chord.
func _conquest() -> PackedFloat32Array:
	var dur := 2.4
	var buf := silence(dur)
	for k in 3:
		mix(buf, thud(0.6, 95.0, 48.0, 0.18, 0.4), k * 0.42, 0.9 - k * 0.1)
	var harm := [[1.0, 1.0], [2.0, 0.6], [3.0, 0.4], [4.0, 0.3], [5.0, 0.2], [6.0, 0.15]]
	for ratio in [1.0, 1.2, 1.5]:
		var t := tone(1.6, [[0.0, 98.0 * ratio], [1.0, 98.0 * ratio]], [[0.0, 0.0], [0.15, 1.0], [0.7, 0.8], [1.0, 0.0]], harm, [4.0, 0.004])
		lowpass(t, 1200.0)
		mix(buf, t, 0.8, 0.25)
	echo(buf, [0.3, 0.5], 0.3, 0.4)
	return finish(buf, 0.85, 0.005, 0.2)


## An animal tamed: a warm rising chime.
func _tame() -> PackedFloat32Array:
	var buf := silence(1.0)
	var notes := [587.3, 740.0, 880.0]
	for k in 3:
		mix(buf, fm(0.7, notes[k], 1.0, [[0.0, 1.2], [1.0, 0.1]], [[0.0, 0.0], [0.01, 1.0], [1.0, 0.0]]), k * 0.09, 0.5)
	return finish(buf, 0.75, 0.001, 0.1)


## A pick on rock: a ringing strike and chips.
func _mine() -> PackedFloat32Array:
	var dur := 0.5
	var n := int(dur * rate)
	var excite := impulse(n, 1.0)
	_add(excite, crackle(n, 0.005, 0.08, 10, 0.5))
	var base := r(1800.0, 2100.0)
	var ring := modal(excite, [base, base * 1.7, base * 2.6, r(600.0, 700.0)], [0.15, 0.1, 0.07, 0.05], [1.0, 0.6, 0.4, 0.8])
	normalize(ring, 1.0)
	var buf := thud(dur, 220.0, 120.0, 0.03, 0.5)
	mix(buf, ring, 0.0, 0.8)
	return finish(buf, 0.89, 0.0005, 0.04)


## Picking berries: leaves rustling.
func _rustle() -> PackedFloat32Array:
	var buf := swept_noise(0.4, [[0.0, 2500.0], [1.0, 1800.0]], 0.8, [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]])
	_add(buf, crackle(buf.size(), 0.0, 0.3, 30, 0.6))
	return finish(buf, 0.75, 0.005, 0.05)


## Drinking: three gulps.
func _drink() -> PackedFloat32Array:
	var buf := silence(0.8)
	for k in 3:
		var g := tone(0.12, [[0.0, r(180.0, 220.0)], [1.0, r(380.0, 450.0)]], [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]], [[1.0, 1.0], [2.0, 0.3]])
		mix(buf, g, 0.05 + k * r(0.2, 0.25), 0.8)
		mix(buf, _squelch(0.1, 0.02), 0.05 + k * 0.22, 0.3)
	return finish(buf, 0.75, 0.002, 0.05)


## A rock falling from a dungeon ceiling.
func _rock_fall() -> PackedFloat32Array:
	var dur := 1.1
	var buf := thud(dur, 85.0, 40.0, 0.18, 0.6)
	var rubble := modal(crackle(int(dur * rate), 0.0, 0.7, 70, 1.0), [r(400.0, 480.0), r(900.0, 1050.0), r(1800.0, 2100.0)],
			[0.05, 0.04, 0.03], [1.0, 0.8, 0.5])
	normalize(rubble, 1.0)
	mix(buf, rubble, 0.0, 0.6)
	echo(buf, [0.11, 0.19], 0.3, 0.35)
	return finish(buf, 0.89, 0.0005, 0.15)


## Spikes shooting from the floor.
func _spikes() -> PackedFloat32Array:
	var buf := swept_noise(0.2, [[0.0, 3000.0], [1.0, 6000.0]], 3.0, [[0.0, 0.0], [0.3, 1.0], [1.0, 0.0]])
	var excite := impulse(int(0.4 * rate), 1.0)
	var ring := modal(excite, [r(1500.0, 1700.0), r(2500.0, 2800.0), r(3900.0, 4200.0)], [0.15, 0.1, 0.07], [1.0, 0.7, 0.5])
	normalize(ring, 1.0)
	var out := silence(0.45)
	mix(out, buf, 0.0, 0.6)
	mix(out, ring, 0.12, 0.7)
	return finish(out, 0.89, 0.001, 0.05)


## A pressure plate: a stone click and a creak above.
func _trap_click() -> PackedFloat32Array:
	var dur := 0.7
	var buf := silence(dur)
	var excite := impulse(int(0.1 * rate), 1.0)
	var click := modal(excite, [r(900.0, 1100.0), r(2100.0, 2400.0)], [0.03, 0.02], [1.0, 0.5])
	normalize(click, 1.0)
	mix(buf, click, 0.0, 0.8)
	mix(buf, _squeak(0.4, 300.0, 250.0), 0.2, 0.4)
	return finish(buf, 0.85, 0.0005, 0.05)


## A great blast (a goblin bomb, a titan's slam).
func _boom() -> PackedFloat32Array:
	var dur := 1.6
	var buf := thud(dur, r(70.0, 80.0), 32.0, 0.35, 0.7)
	var blast := swept_noise(dur, [[0.0, 1200.0], [0.1, 500.0], [1.0, 150.0]], 0.6, [[0.0, 1.0], [0.3, 0.5], [1.0, 0.0]], 1.2)
	mix(buf, blast, 0.0, 0.9)
	_add(buf, crackle(buf.size(), 0.05, 0.8, 40, 0.3))
	echo(buf, [0.21, 0.37], 0.3, 0.35)
	return finish(buf, 0.89, 0.0005, 0.2)


## Thunder: a sharp crack and a long rolling rumble.
func _thunder() -> PackedFloat32Array:
	var dur := 2.4
	var buf := silence(dur)
	var crack := silence(0.3)
	add_noise_burst(crack, 0.0, 0.3, 0.03, 1.0)
	_add(crack, crackle(crack.size(), 0.0, 0.08, 20, 2.0))
	normalize(crack, 1.0)
	mix(buf, crack, 0.0, 0.9)
	var rumble := _noise_buffer(int(dur * rate))
	lowpass(rumble, 180.0)
	lowpass(rumble, 180.0)
	normalize(rumble, 1.0)
	shape(rumble, [[0.0, 0.0], [0.05, 1.0], [0.3, 0.7], [0.5, 0.85], [1.0, 0.0]])
	mix(buf, rumble, 0.02, 1.0)
	return finish(buf, 0.89, 0.0005, 0.3)


## A bird: a few quick up-and-down whistles.
func _chirp(v: int) -> PackedFloat32Array:
	var dur := 0.5
	var buf := silence(dur)
	var t := 0.0
	var base := r(2800.0, 4200.0)
	for k in rng.randi_range(2, 4):
		var len := r(0.04, 0.08)
		var up := rng.randf() < 0.5
		var f0 := base * r(0.9, 1.1)
		var note := tone(len, [[0.0, f0 * (0.8 if up else 1.25)], [1.0, f0 * (1.25 if up else 0.8)]],
				[[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]], [[1.0, 1.0], [2.0, 0.1]])
		mix(buf, note, t, r(0.6, 1.0))
		t += len + r(0.02, 0.07)
		if t > dur - 0.1:
			break
	return finish(buf, 0.7, 0.001, 0.02)


## A songbird's trill.
func _trill(v: int) -> PackedFloat32Array:
	var dur := 0.9
	var base := r(3000.0, 3800.0)
	var buf := tone(dur, [[0.0, base], [0.5, base * 1.1], [1.0, base * 0.9]], [[0.0, 0.0], [0.05, 1.0], [0.8, 0.8], [1.0, 0.0]],
			[[1.0, 1.0], [2.0, 0.08]], [r(22.0, 30.0), 0.08])
	var am := r(16.0, 24.0)
	for j in buf.size():
		buf[j] *= 0.5 + 0.5 * sin(TAU * am * j * inv_rate)
	return finish(buf, 0.65, 0.005, 0.05)


## An owl at night: two soft hoots.
func _owl() -> PackedFloat32Array:
	var buf := silence(1.4)
	for k in 2:
		var h := tone(0.35 if k == 0 else 0.55, [[0.0, 380.0], [0.3, 410.0], [1.0, 360.0]],
				[[0.0, 0.0], [0.2, 1.0], [0.7, 0.8], [1.0, 0.0]], [[1.0, 1.0], [2.0, 0.08]])
		mix(buf, h, k * 0.55, 0.8)
	var b := silence(1.4)
	add_noise_burst(b, 0.0, 1.2, 0.5, 0.05)
	lowpass(b, 800.0)
	mix(buf, b, 0.0, 1.0)
	return finish(buf, 0.6, 0.01, 0.1)


## A drip in a cave.
func _drip() -> PackedFloat32Array:
	var buf := tone(0.12, [[0.0, r(1100.0, 1500.0)], [1.0, r(2200.0, 2800.0)]], [[0.0, 0.0], [0.05, 1.0], [1.0, 0.0]], [[1.0, 1.0]])
	var out := silence(0.8)
	mix(out, buf, 0.0, 1.0)
	echo(out, [0.09, 0.17, 0.26], 0.45, 0.6)
	return finish(out, 0.6, 0.0005, 0.1)


# --- Bucles de ambiente --------------------------------------------------------------

func _ambient(kind: String, v: int) -> PackedFloat32Array:
	var dur: float = LOOP_DUR.get("amb_" + kind, 6.0)
	var fold := 1.0
	var n := int((dur + fold) * rate)
	var buf: PackedFloat32Array
	match kind:
		"wind", "wind_cold", "wind_desert":
			# Noise through a slowly wandering band, swelling in gusts.
			var lo: float = {"wind": 260.0, "wind_cold": 420.0, "wind_desert": 600.0}[kind]
			var hi: float = {"wind": 700.0, "wind_cold": 1500.0, "wind_desert": 1900.0}[kind]
			var q: float = {"wind": 0.9, "wind_cold": 2.2, "wind_desert": 0.7}[kind]
			buf = _noise_buffer(n)
			var cpts := []
			var apts := []
			var steps := 7
			for k in steps + 1:
				var t := float(k) / steps
				cpts.append([t, r(lo, hi)])
				apts.append([t, r(0.35, 1.0)])
			bandpass_sweep(buf, cpts, q)
			normalize(buf, 1.0)
			shape(buf, apts)
			if kind == "wind_desert":  # sand hissing
				var sand := _noise_buffer(n)
				bandpass(sand, 5000.0, 1.0)
				normalize(sand, 1.0)
				shape(sand, apts)
				mix(buf, sand, 0.0, 0.15)
			if kind == "wind_cold":  # a whistle in the gusts
				var wh := swept_noise(dur + fold, [[0.0, r(1400.0, 1700.0)], [0.5, r(1800.0, 2200.0)], [1.0, r(1400.0, 1700.0)]], 18.0, apts)
				mix(buf, wh, 0.0, 0.2)
		"crickets":
			# Chirps in pulses from a few crickets, each on its own rhythm.
			buf = silence(dur + fold)
			for c in 4:
				var f := r(3800.0, 4800.0)
				var t := r(0.0, 0.3)
				var period := r(0.45, 0.8)
				while t < dur + fold - 0.2:
					var pulses := rng.randi_range(2, 4)
					for p in pulses:
						var ch := tone(0.025, [[0.0, f], [1.0, f]], [[0.0, 0.0], [0.3, 1.0], [1.0, 0.0]], [[1.0, 1.0], [2.0, 0.15]])
						mix(buf, ch, t + p * 0.035, r(0.2, 0.45))
					t += period * r(0.9, 1.1)
		"water":
			# A stream: bright bubbling noise.
			buf = _noise_buffer(n)
			bandpass(buf, 1400.0, 0.7)
			normalize(buf, 1.0)
			for j in n:
				buf[j] *= 0.6 + 0.4 * sin(TAU * 0.7 * j * inv_rate) * sin(TAU * 2.3 * j * inv_rate)
			for k in int(dur * 14):
				var f0 := r(500.0, 1400.0)
				mix(buf, tone(0.05, [[0.0, f0], [1.0, f0 * 1.7]], [[0.0, 0.0], [0.3, 1.0], [1.0, 0.0]], [[1.0, 1.0]]), r(0.0, dur + fold - 0.1), r(0.1, 0.3))
		"sea":
			# Waves: slow swells of low surf, each washing back with a hiss.
			buf = silence(dur + fold)
			var t := 0.0
			while t < dur + fold - 0.5:
				var len := r(3.0, 4.5)
				var w := swept_noise(len, [[0.0, 300.0], [0.35, 900.0], [1.0, 1800.0]], 0.7,
						[[0.0, 0.0], [0.3, 1.0], [0.6, 0.5], [1.0, 0.0]], 0.6)
				mix(buf, w, t, r(0.6, 1.0))
				t += len * r(0.55, 0.7)
		"fire":
			buf = _fire_crackle(v)
			return _loop_from(buf, 1.3, 0.3)
		"cave":
			# Low moving air and slow drips.
			buf = _noise_buffer(n)
			lowpass(buf, 220.0)
			lowpass(buf, 220.0)
			normalize(buf, 1.0)
			for j in n:
				buf[j] *= 0.6 + 0.4 * sin(TAU * 0.2 * j * inv_rate)
			for k in 3:
				var d := _drip_raw()
				mix(buf, d, r(0.2, dur - 1.0), 0.35)
		"rain":
			buf = _noise_buffer(n)
			lowpass(buf, 4000.0)
			normalize(buf, 1.0)
			var drops := crackle(n, 0.0, dur + fold, int((dur + fold) * 300), 1.0)
			bandpass(drops, 3000.0, 0.8)
			normalize(drops, 1.0)
			for j in n:
				buf[j] = buf[j] * 0.5 + drops[j] * 0.5
		_:
			buf = silence(dur + fold)
	var out := loopify(buf, dur)
	normalize(out, 0.7)
	return out


## A fire crackle built at its own length, made to loop by folding its tail.
func _loop_from(buf: PackedFloat32Array, dur: float, fold: float) -> PackedFloat32Array:
	var want := int((dur + fold) * rate)
	if buf.size() < want:
		buf.resize(want)
	elif buf.size() > want:
		buf.resize(want)
	var out := loopify(buf, dur)
	normalize(out, 0.7)
	return out


func _drip_raw() -> PackedFloat32Array:
	var buf := tone(0.12, [[0.0, r(1100.0, 1500.0)], [1.0, r(2200.0, 2800.0)]], [[0.0, 0.0], [0.05, 1.0], [1.0, 0.0]], [[1.0, 1.0]])
	var out := silence(0.6)
	mix(out, buf, 0.0, 1.0)
	echo(out, [0.09, 0.17], 0.45, 0.6)
	normalize(out, 1.0)
	return out


# --- Música ---------------------------------------------------------------------------

## The exploration pad: four slow chords (D minor, B flat, F, C), soft and
## low-passed, each swelling and fading into the next; loops.
func _music_pad() -> PackedFloat32Array:
	var dur: float = LOOP_DUR["mus_pad"]
	var fold := 2.0
	var buf := silence(dur + fold)
	var chords := [[146.83, 174.61, 220.0, 293.66], [116.54, 174.61, 233.08, 293.66],
			[174.61, 220.0, 261.63, 349.23], [130.81, 196.0, 261.63, 329.63]]
	var span := dur / chords.size()
	var harm := [[1.0, 1.0], [2.0, 0.35], [3.0, 0.12]]
	for c in chords.size() + 1:
		var notes: Array = chords[c % chords.size()]
		var at := c * span - 1.0
		var len := span + 2.0
		for f in notes:
			var t := tone(len, [[0.0, f], [1.0, f]], [[0.0, 0.0], [0.35, 1.0], [0.7, 0.8], [1.0, 0.0]], harm, [0.2 + rng.randf() * 0.3, 0.003])
			mix(buf, t, maxf(at, 0.0), 0.2)
	# A slow, high melody line on top, sparse.
	var mel := [587.33, 523.25, 440.0, 523.25, 349.23, 392.0, 440.0, 392.0]
	for k in mel.size():
		if rng.randf() < 0.3:
			continue
		var note := tone(2.6, [[0.0, mel[k]], [1.0, mel[k]]], [[0.0, 0.0], [0.15, 1.0], [1.0, 0.0]], [[1.0, 1.0], [2.0, 0.15]], [5.0, 0.004])
		mix(buf, note, k * dur / mel.size() + 0.3, 0.07)
	lowpass(buf, 1600.0)
	var out := loopify(buf, dur)
	normalize(out, 0.6)
	return out


## The combat layer: low drums and a pulsing low string on D, 120 bpm, loops.
func _music_combat() -> PackedFloat32Array:
	var dur: float = LOOP_DUR["mus_combat"]
	var buf := silence(dur)
	var beat := 0.5
	var pattern := [1.0, 0.0, 0.5, 0.0, 0.8, 0.4, 0.5, 0.0]
	var t := 0.0
	var k := 0
	while t < dur - 0.05:
		var g: float = pattern[k % pattern.size()]
		if g > 0.0:
			var drum := thud(0.5, r(95.0, 105.0), 50.0, 0.12, 0.3)
			var tail := mini(drum.size(), int((dur - t) * rate))
			drum.resize(tail)
			mix(buf, drum, t, g)
		t += beat / 2.0
		k += 1
	var harm := [[1.0, 1.0], [2.0, 0.5], [3.0, 0.33], [4.0, 0.25], [5.0, 0.2], [6.0, 0.16]]
	var notes := [73.42, 73.42, 87.31, 82.41]
	for b in 4:
		for e in 8:
			var at := b * 2.0 + e * 0.25
			var s := tone(0.22, [[0.0, notes[b]], [1.0, notes[b]]], [[0.0, 0.0], [0.1, 1.0], [0.6, 0.5], [1.0, 0.0]], harm)
			mix(buf, s, at, 0.18 if e % 2 == 0 else 0.11)
	lowpass(buf, 1400.0)
	normalize(buf, 0.6)
	return buf
