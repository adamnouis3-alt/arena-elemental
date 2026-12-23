## Keyframed clips for the anime hero (assets/anim/hero_clips.res: Quaternius' Universal Animation Library,
## CC0, baked onto the VRM skeleton by tools/bake_hero_clips.gd). A layer on top of the procedural pose: after
## HeroModel.anim + HeroVrm.pose have posed the skeleton from the pivots, update() picks a clip for the hero's
## state (idle / walk / jog / sprint, crouch, jump, gap leap, roll, slide, mantle, swim), blends it in over
## the procedural pose (layer weight, and a short crossfade between clips) and writes the bones.
## Left procedural (layer weight goes to 0): attacks, guard, casting, kicks, stuns, feints, block / parry,
## vault / tall climb, takedowns, riding, flying, the first-person view and dead / knocked-out.
## The weapon hangs from the procedural arm pivot (hero_model.gd w_hand under arm_r); while a clip plays it is
## moved to follow the VRM hand bone, keeping its offset from the hand, and put back when the layer is off.
## Only on the anime style (HeroModel.vrm != null). Not saved, nothing in the sim depends on it.
extends RefCounted

const LIB := "res://assets/anim/hero_clips.res"
const FADE := 0.16 # s crossfade between clips
const LAYER_IN := 10.0 # layer weight rate (1/s)
const WALK_V := 1.15 # m/s que recorre el pie apoyado a velocidad 1 (medido con tests/probe_stride.gd)
const JOG_V := 5.27
const SPRINT_V := 8.0
const WALK_MAX := 2.8
const JOG_MAX := 8.6
## Carreras de guerrero (tools/blender/hero_moves.py, 2026-12-10; sustituyen a la ninja y a la de espadachín):
## sin arma en la mano (RUN_FREE), con katana o daga desenvainada (RUN_KATANA: la hoja atrás y abajo, SAO) y con
## cualquier otra hoja o arma de asta (RUN_SWORD: la hoja baja hacia delante, aventurero medieval). Cada estilo tiene
## dos ciclos con los apoyos en los mismos instantes, carrera (RUN_PAIR_V.x m/s) y esprint (RUN_PAIR_V.y m/s, más
## zancada y tronco más echado: RUN_PAIRS), que se mezclan por la velocidad (run_mix) en la misma fase; la fase avanza
## por la distancia recorrida (hs / metros por ciclo de la mezcla), así la zancada se alarga y el pie apoyado no resbala.
## Al desenvainar o guardar corriendo cambian los brazos y las piernas siguen en su fase (STEP_PHASE).
const RUN_FREE := "run_warrior"
const RUN_KATANA := "run_katana"
const RUN_SWORD := "run_sword"
const RUN_PAIRS := {"run_warrior": "run_warrior_fast", "run_katana": "run_katana_fast", "run_sword": "run_sword_fast"}
const KATANA_STYLE := ["katana", "daga"] # hojas ligeras: carrera de katana; el resto de armas desenvainadas, de espada
const RUN_PAIR_V := Vector2(5.5, 12.5) # hero_moves.py RUN_PAIR_V
## m por ciclo que recorre el pie apoyado ya en el VRM del héroe, [carrera, esprint] (medido con tests/probe_stride.gd:
## el retargeting y la escala del VRM lo dejan algo por debajo del diseño RUN_PAIR_V · RUN_PAIR_T de hero_moves.py)
const RUN_D := {"run_warrior": Vector2(3.41, 6.02), "run_katana": Vector2(3.41, 6.02), "run_sword": Vector2(3.42, 5.96)}
const RUN_FROM := 4.5 # por debajo, el trote del paquete (jog): la carrera a 2-4 m/s daría pasos de gigante lentos
const RUN_SWAP_FADE := 0.32
## Fase del paso de cada ciclo de marcha: instante (0..1) en que el pie izquierdo va más adelantado (tests/probe_stride.gd
## FASE). Al cambiar de ciclo se conserva el pie, no la fracción: sin esto, en el fundido las piernas se cruzan.
const STEP_PHASE := {"walk": 0.0, "jog": 0.958, "sprint": 0.85, "crouch_walk": 0.0, "run_warrior": 0.842,
	"run_katana": 0.842, "run_sword": 0.846}
## procedural states that keep the layer off
const OFF_KEYS := ["cast", "ride", "fly", "dead"]
## Movimiento anime con pose propia (hero_model.gd; el paquete no trae clips de dash ni de acrobacias): Anime Dash,
## acrobacias aéreas y caída libre larga. La capa se apaga deprisa (OFF_FAST) para que la pose se vea entera.
const PROC_KEYS := ["adash", "trick", "ffall"]
const OFF_FAST := 30.0
## Vuelo anime (clips fly_* y ft_* hechos en Blender, tools/blender/hero_moves.py): estacionario por debajo de
## FLY_SLOW m/s, lento hasta FLY_FAST y rápido por encima; despegue, frenada, llegada al suelo y acrobacias de vuelo
## por progreso. Encima, el cuerpo se inclina hacia el lado del giro (BANK) y cabecea al subir o bajar (PITCH).
const FLY_SLOW := 3.0
const FLY_FAST := 15.0
const FLY_FADE := 0.35 # s de fundido entre clips de vuelo (más largo que FADE: el cambio de postura es grande)
const BANK_K := 0.3 # rad de alabeo por rad/s de giro
const BANK_MAX := 0.8
const PITCH_K := 0.03 # rad de cabeceo por m/s de subida / bajada
const PITCH_MAX := 0.4
## Aterrizaje de un salto o una caída (hero_visual.gd land, solo los que hunden el cuerpo): parado, jump_land desde
## que tocan los pies (LAND_FROM s) hasta LAND_END, más deprisa que el original; andando o corriendo no se para
## (sigue el clip de pasos con su fundido) y cualquier otra acción lo corta.
const LAND_FROM := 0.12
const LAND_END := 0.95
const LAND_RATE := 1.35
const LAND_KEEP := ["idle", "idle_relaxed", "armed_idle", "walk", "crouch_idle"]
## Combate en vuelo con hoja (clips de tools/blender/hero_moves.py): [clip, fin del amago, fin del golpe, fin de la
## recuperación, inicio] en segundos del clip; el golpe del clip está a 0,55 del tramo amago → golpe, donde
## ease_release pone el impacto de melee.gd (HIT_AT). Tajo a un lado: horizontal; al otro: diagonal ascendente;
## por arriba: diagonal descendente; estocada: impulso adelante; fuerte: voltereta o giro de 360° alternos. Los
## golpes encadenados (A.cb) siguen el combo de tres (revés y ascendente con giro) y vuelven a empezar.
const AIR_SWING := {"sl+": ["air_slash_h", 0.30, 0.52, 1.1], "sl-": ["air_slash_up", 0.28, 0.5, 1.05],
	"ov": ["air_slash_down", 0.32, 0.52, 1.1], "pk": ["air_lunge", 0.3, 0.48, 1.0],
	"big0": ["air_heavy_flip", 0.4, 0.8, 1.4], "big1": ["air_spin360", 0.35, 0.75, 1.3]}
const AIR_COMBO := [["air_combo3", 0.22, 0.36, 0.5, 0.0], ["air_combo3", 0.62, 0.76, 0.9, 0.5],
	["air_combo3", 1.05, 1.25, 1.72, 0.9]]
static var _air_n := -1 # golpe (A.n) cuyo eslabón del combo ya está decidido
static var _air_i := 0
## Chivalry-style longsword, both hands on the hilt (clips keyed in tools/bake_hero_clips.gd _chiv). A swing
## clip runs guard → windup → strike → follow-through → guard; melee.gd's windup / release / recovery are mapped
## onto [0, W_END] / [W_END, R_END] / [R_END, 1] of it. Slashes alternate sides (P.atk.side); a heavy is the
## slash, slower (its windup is longer). Spears, daggers, axes and fists keep the procedural swing.
const SWING := {"sl+": "c_sl_a", "sl-": "c_sl_b", "ov": "c_ov", "pk": "c_pk"}
const W_END := 0.38
const R_END := 0.56
const BLADES := ["espada", "katana", "elfica", "mandoble"]
## Sword look in use (user choice 2026-12-07: back to the free-pack one-handed clips). "pack": Quaternius' UAL
## sword clips (one hand, the swing and the sword guard; parries and the drawn stance stay procedural);
## "chiv": the two-handed longsword keyed above (stance, parry, feint).
const STYLE := "pack"
## pack clips: [clip, end of the windup, end of the release, where the recovery stops] in clip seconds
const SWING_PACK := {"sl+": ["atk_sl_a", 0.22, 0.36, 1.0], "sl-": ["atk_sl_b", 0.22, 0.36, 1.05],
	"ov": ["sword_attack", 0.33, 0.5, 1.15], "pk": ["sword_dash", 0.26, 0.42, 1.0], "big": ["sword_c", 0.58, 0.78, 1.4]}
const BLADES_PACK := ["espada", "elfica", "katana", "daga", "hacha", "mandoble", "lanza"]
## Every weapon swings with the pack's clips (user choice 2026-12-07: "this flow for all weapons"), each its own mix;
## [clip, windup end, release end, recovery end, start] in clip seconds. sword_combo's three blows: .23 / .7 / 1.5 s.
const MIX := {
	"katana": {"sl+": ["sword_combo", 0.62, 0.78, 1.05, 0.42], "ov": ["sword_combo", 1.43, 1.6, 2.1, 1.15]},
	"daga": {"ov": ["sword_combo", 0.2, 0.28, 0.45, 0.0], "pk": ["jab", 0.1, 0.2, 0.55],
		"big": ["sword_combo", 0.62, 0.78, 1.05, 0.42]},
	"hacha": {"sl+": ["sword_combo", 1.43, 1.6, 2.1, 1.15], "pk": ["punch", 0.14, 0.28, 0.65]},
	"lanza": {"big": ["sword_dash", 0.26, 0.42, 1.0]},
}
## Both hands on the handle: the off hand is reached onto it below the weapon hand (_two_hand), gap in metres.
const TWO_HANDED := {"mandoble": 0.13, "katana": 0.11, "lanza": 0.42}
const SETS := {} # (retired: the left-handed keyed sets)
## Fists (melee.gd "puno"): hooks for the slashes and the heavy blow, the straight cross for jabs and overheads;
## [clip, end of windup, end of release, end] in clip seconds (strike frames measured: hook .2-.27, cross .15-.27).
const SWING_FIST := {"sl": ["atk_hook", 0.17, 0.29, 0.9], "big": ["atk_hook", 0.17, 0.29, 1.0],
	"ov": ["punch", 0.14, 0.28, 0.65], "pk": ["jab", 0.1, 0.2, 0.55]}
const GUARD_AT := 0.32 # sword_block (1.23 s): the blade up across the body
const CLIMB_UP_FROM := 0.6 # free-run tall climb: hand over hand until here, then climb_up over the top
## bones the sword clips drive while the legs run (upper-body layer)
const LOWER := ["Hips", "Root", "UpperLeg", "LowerLeg", "Foot", "Toes"]
## Duel footwork (Chiv2 controls: guarding or swinging, the hero faces the camera and steps any way). Clips of
## the legs and hips only (tools/bake_hero_clips.gd _footwork); the arms keep the sword clip or the procedural
## pose of any weapon. m/s each clip covers at rate 1, and the fastest step speed that still uses them.
const FW_V := {"fw_fwd": 1.5, "fw_back": 1.3, "fw_side_l": 1.1, "fw_side_r": 1.1}
const FW_MAX := 6.5

static var _lib: AnimationLibrary = null
static var _tracks := {} # clip -> Array[[track, bone name, is_position]]

var cur := ""
var cur_t := 0.0
var prev := ""
var prev_t := 0.0
var fade := 1.0
var w := 0.0 # layer weight
var ucur := "" # upper-body sword clip while moving
var u_t := 0.0
var uw := 0.0
var _bi := {} # bone name -> index (this skeleton)
var _w0 := {} # weapon node -> original local position
var _sw := ["", 0.0] # the swing clip playing and its progress (a feint winds it back)
var riding := false
var flying := false
var _bank := 0.0
var _fpitch := 0.0
var _fade_len := FADE
var _land := -1.0 # s dentro de jump_land, -1 = sin aterrizaje
var _was_ground := true
## In the saddle the swing clips (made standing) bend the spine only this much: the arms cut, the rider stays seated.
const RIDE_SPINE := 0.45


static func lib() -> AnimationLibrary:
	if _lib == null and ResourceLoader.exists(LIB):
		_lib = load(LIB)
	return _lib


## hueso + "@p" (posición) o "@r" (giro) -> pista del clip nm (para mezclar dos clips sin buscar cada fotograma)
static var _tmaps := {}
static func _track_map(nm: String) -> Dictionary:
	if not _tmaps.has(nm):
		var d := {}
		for tr in _tr(nm):
			d[String(tr[1]) + ("@p" if tr[2] else "@r")] = tr[0]
		_tmaps[nm] = d
	return _tmaps[nm]


static func _tr(nm: String) -> Array:
	if not _tracks.has(nm):
		var a: Animation = lib().get_animation(nm)
		var out := []
		for i in a.get_track_count():
			var p := String(a.track_get_path(i))
			out.append([i, p.get_slice(":", 1), a.track_get_type(i) == Animation.TYPE_POSITION_3D])
		_tracks[nm] = out
	return _tracks[nm]


## [clip, playback rate, fixed progress or -1] for a hero state (hero_visual.gd state_of), clip "" = none.
static func pick(s: Dictionary) -> Array:
	if _on(s.get("fly")) and not _on(s.get("cast")) and not _on(s.get("dead")) and not (s.get("atk") is Dictionary) 			and not _on(s.get("guard")) and lib() != null and _has("fly_hover"):
		return fly_clip(s)
	if _on(s.get("fly")) and s.get("atk") is Dictionary and not _on(s.get("dead")):
		var ac := air_swing(s.atk)
		if String(ac[0]) != "":
			return ac
	for k in OFF_KEYS:
		if _on(s.get(k)):
			return ["", 1.0, -1.0]
	for k in PROC_KEYS:
		if s.has(k) and s.get(k) != null and not (s.get(k) is bool and not s.get(k)):
			return ["", 1.0, -1.0]
	if s.has("tkd"): # stealth kill / execution (takedowns.gd), getting on / off a mount (pets.gd), by progress
		var tp := clampf(float(s.get("tkp", 0.0)), 0.0, 1.0)
		match String(s.tkd):
			"montar":
				return ["mount_on", 1.0, tp]
			"desmontar":
				return ["mount_on", 1.0, 1.0 - tp]
			"sigilo":
				return ["tk_sigilo", 1.0, tp]
		return ["tk_ejec", 1.0, tp]
	var kp := float(s.get("kick", -1.0)) if s.get("kick") != null else -1.0
	if kp >= 0.0 and lib().has_animation("kick"): # duel.gd front kick (its progress 0..1)
		return ["kick", 1.0, clampf(kp, 0.0, 1.0)]
	if kp >= 0.0 or bool(s.get("stun", false)):
		return ["", 1.0, -1.0]
	var c := combat(s)
	if String(c[0]) != "" and _planted(s):
		return c
	var fw := footwork(s)
	if String(fw[0]) != "":
		return fw
	if s.get("atk") is Dictionary or _on(s.get("guard")) or _on(s.get("blk")) or _on(s.get("pry")):
		if String(c[0]) == "":
			return ["", 1.0, -1.0] # other weapons: the procedural swing / guard
	var fr := String(s.get("fr", "")) if s.get("fr") != null else ""
	if fr == "vault":
		return ["", 1.0, -1.0]
	if fr == "climb":
		var k := clampf(float(s.get("mantle", 0.0)) if s.get("mantle") != null else 0.0, 0.0, 1.0)
		if k < CLIMB_UP_FROM:
			return ["climb_wall", 1.7, -1.0]
		return ["climb_up", 1.0, lerpf(0.25, 1.0, (k - CLIMB_UP_FROM) / (1.0 - CLIMB_UP_FROM))]
	if bool(s.get("climb", false)): # steep slope (player_sim.gd P.climb)
		return ["climb_wall", 1.2, -1.0]
	if s.has("mantle") and s.get("mantle") != null:
		return ["climb_up", 1.0, clampf(float(s.mantle), 0.0, 1.0)]
	if s.has("roll"):
		return ["roll", 1.0, clampf(float(s.roll), 0.0, 1.0)]
	if bool(s.get("swim", false)):
		return ["swim" if float(s.get("hs", 0.0)) > 0.5 else "swim_idle", 1.0, -1.0]
	if bool(s.get("slide", false)):
		return ["slide", 1.0, -1.0]
	var hs := float(s.get("hs", 0.0))
	if not bool(s.get("ground", true)):
		if bool(s.get("leap", false)):
			return ["leap_air", 1.0, -1.0]
		var vy := float(s.get("vy", 0.0)) if s.get("vy") != null else 0.0
		return ["jump_start", 1.0, clampf(0.55 + 0.1 * vy / 8.0, 0.35, 0.65)] if vy > 1.5 else ["jump_loop", 1.0, -1.0]
	if bool(s.get("sneak", false)):
		return ["crouch_walk", clampf(hs / 1.2, 0.6, 2.2), -1.0] if hs > 0.3 else ["crouch_idle", 1.0, -1.0]
	if hs < 0.3: # quieto sin arma desenvainada: el reposo relajado (hero_moves.py), si está horneado
		return ["idle_relaxed" if _has("idle_relaxed") else "idle", 1.0, -1.0]
	if hs < WALK_MAX:
		return ["walk", clampf(hs / WALK_V, 0.5, 2.5), -1.0]
	var rc := run_clip(s)
	if rc != "" and hs >= RUN_FROM:
		return [rc, run_rate(hs, rc), -1.0]
	if hs < JOG_MAX:
		return ["jog", clampf(hs / JOG_V, 0.5, 1.9), -1.0]
	return ["sprint", clampf(hs / SPRINT_V, 1.0, 1.8), -1.0]


## Fracción del ciclo `want` con el mismo pie delante que la fracción `ph` del ciclo `from` (STEP_PHASE).
static func step_phase(from: String, ph: float, want: String) -> float:
	return fposmod(ph - float(STEP_PHASE.get(from, 0.0)) + float(STEP_PHASE.get(want, 0.0)), 1.0)


## La carrera para el estado: de katana o de espada con una hoja (o arma de asta) desenvainada en la mano, libre si
## no (envainada a la espalda, báculo, puños, arco); "" si la biblioteca no las tiene (se usan jog / sprint del paquete).
static func run_clip(s: Dictionary) -> String:
	var gw = s.get("gw")
	var nm := RUN_FREE
	if _on(s.get("drawn")) and gw != null and _blades().has(String(gw)):
		nm = RUN_KATANA if KATANA_STYLE.has(String(gw)) else RUN_SWORD
	return nm if _has(nm) else ""


## Peso del esprint en la carrera `clip` (0 = carrera, 1 = esprint) para la velocidad hs.
static func run_mix(hs: float, clip := RUN_FREE) -> float:
	if not RUN_PAIRS.has(clip) or not _has(String(RUN_PAIRS[clip])):
		return 0.0
	return smoothstep(RUN_PAIR_V.x, RUN_PAIR_V.y, hs)


## Segundos del clip de carrera por segundo: un ciclo por cada «metros por ciclo» de la mezcla recorridos. k escala
## esos metros para otro cuerpo (el elfo de shared_anim: elf_skin.gd SH_RUN_K).
static func run_rate(hs: float, clip := RUN_FREE, k := 1.0) -> float:
	var dd: Vector2 = RUN_D.get(clip, RUN_D[RUN_FREE])
	var d := lerpf(dd.x, dd.y, run_mix(hs, clip)) * k
	return _len(clip) * clampf(hs, 0.0, 40.0) / d


## La postura de reposo con el arma (guardia baja) no se pone encima de la carrera de espadachín: el clip ya lleva
## el brazo de la espada; los golpes, la guardia alzada, paradas y amagos sí.
static func _rest_upper(nm: String) -> bool:
	return nm == "armed_idle" or nm == "sword_idle" or nm.ends_with("guard")


## Clip de vuelo para el estado (hero_visual.gd: fto despegue 0..1+, fbrk frenada, fh altura sobre el suelo, fvy
## velocidad vertical, ftrick / ftk acrobacia de vuelo y su progreso).
static func fly_clip(s: Dictionary) -> Array:
	var ft := String(s.get("ftrick", "")) if s.get("ftrick") != null else ""
	if ft != "" and _has("ft_" + ft):
		return ["ft_" + ft, 1.0, clampf(float(s.get("ftk", 0.0)), 0.0, 1.0)]
	var to := float(s.get("fto", 9.0)) if s.get("fto") != null else 9.0
	if to < 1.0 and _has("fly_takeoff"):
		return ["fly_takeoff", 1.0, clampf(to, 0.0, 1.0)]
	var hs := float(s.get("hs", 0.0))
	var fh := float(s.get("fh", 99.0)) if s.get("fh") != null else 99.0
	var vy := float(s.get("fvy", 0.0)) if s.get("fvy") != null else 0.0
	if fh < 1.8 and vy < -1.0 and hs < 8.0 and _has("fly_land"): # bajando hacia el suelo: piernas listas
		return ["fly_land", 1.0, clampf(1.0 - (fh - 0.2) / 1.6, 0.0, 1.0)]
	var br := float(s.get("fbrk", 0.0)) if s.get("fbrk") != null else 0.0
	if br > 0.2 and _has("fly_brake"):
		return ["fly_brake", 1.0, clampf(0.2 + br * 0.6, 0.0, 1.0)]
	if hs < FLY_SLOW:
		return ["fly_hover", 1.0, -1.0]
	if hs < FLY_FAST:
		return ["fly_cruise", clampf(0.7 + hs / 20.0, 0.8, 1.3), -1.0]
	return ["fly_fast", clampf(hs / 18.0, 1.0, 1.5), -1.0]


## Ataque en vuelo con hoja: clip aéreo y su progreso (mismo reparto de tiempos que swing), o ningún clip (puños y
## armas sin hoja siguen el swing de siempre).
static func air_swing(A: Dictionary) -> Array:
	if not A.has("wu") or not _blades().has(String(A.get("w", ""))) or not _has("air_slash_h"):
		return ["", 1.0, -1.0]
	var n := int(A.get("n", 0))
	if n != _air_n:
		_air_i = (_air_i + 1) if bool(A.get("cb", false)) else 0
		_air_n = n
	var ty := String(A.get("ty", "sl"))
	var S: Array
	if bool(A.get("big", false)):
		S = AIR_SWING["big%d" % (n % 2)]
	elif _air_i > 0 and _has("air_combo3"):
		S = AIR_COMBO[_air_i % AIR_COMBO.size()]
	else:
		S = AIR_SWING.get(ty if ty != "sl" else ("sl+" if float(A.get("side", 1)) >= 0 else "sl-"), AIR_SWING["sl+"])
	if not _has(String(S[0])):
		return ["", 1.0, -1.0]
	return _swing_clip(S, A, ty)


## Duel footwork clip for a guard / swing on the move: forward, back or a sidestep by the way the hero moves
## relative to its facing (s.mv = [forward, to its left] m/s, hero_visual.gd), or no clip.
static func footwork(s: Dictionary) -> Array:
	if not (s.get("atk") is Dictionary or _on(s.get("guard")) or _on(s.get("blk")) or _on(s.get("pry"))):
		return ["", 1.0, -1.0]
	if not bool(s.get("ground", true)) or bool(s.get("sneak", false)) or not _overlay_ok(s) or s.get("mv") == null:
		return ["", 1.0, -1.0]
	var hs := float(s.get("hs", 0.0))
	if hs < 0.6 or hs > FW_MAX:
		return ["", 1.0, -1.0]
	var mv: Vector2 = s.mv
	var nm := "fw_fwd"
	if absf(mv.y) > absf(mv.x) * 1.2: # mostly sideways
		nm = "fw_side_l" if mv.y > 0.0 else "fw_side_r"
	elif mv.x < 0.0:
		nm = "fw_back"
	return [nm, clampf(hs / float(FW_V[nm]), 0.6, 2.4), -1.0]


## Standing (the whole body takes the sword clip) or moving (only the upper body, over the legs' clip).
static func _planted(s: Dictionary) -> bool:
	return bool(s.get("ground", true)) and float(s.get("hs", 0.0)) < 0.6 and not bool(s.get("swim", false)) \
		and not bool(s.get("climb", false)) and not s.has("mantle") and not s.has("roll")


## The upper-body sword layer is for walking, running, jumping and riding, not while climbing, swimming,
## rolling, sliding, a takedown, casting, flying or dead.
static func _overlay_ok(s: Dictionary) -> bool:
	for k in ["fly", "dead", "climb", "swim", "slide"]:
		if _on(s.get(k)):
			return false
	if s.has("tkd") or s.has("roll") or (s.has("mantle") and s.get("mantle") != null):
		return false
	var fr = s.get("fr")
	return fr == null or String(fr) == ""


## The longsword clip for the fighting state, or no clip: swing, parry knock-back, raised guard, feint (back to
## guard), the ready stance with the blade drawn.
static func combat(s: Dictionary) -> Array:
	var gw = s.get("gw") # weapon type in hand, hero_visual.gd
	var A = s.get("atk")
	if A is Dictionary:
		return swing(A)
	var th := float(s.get("thr", -1.0)) if s.get("thr") != null else -1.0
	if th >= 0.0 and _has("throw"): # projectiles.gd: javelin / axe / knife thrown (U), from the cocked arm through
		return ["throw", 1.0, (0.2 + 0.5 * clampf(th, 0.0, 1.0)) / _len("throw")]
	var cp := float(s.get("castp", -1.0)) if s.get("castp") != null else -1.0
	if cp >= 0.0 and _has("spell_shoot"): # a spell let go (P.cast_t): the arm thrown forward
		return ["spell_shoot", 1.0, clampf(cp, 0.0, 1.0)]
	var hu := float(s.get("hurt", 0.0)) if s.get("hurt") != null else 0.0
	if hu > 0.0 and not _on(s.get("guard")) and _has("hit"):
		if float(s.get("kb", 0.0)) > 0.3 and _has("knockback"):
			return ["knockback", 1.0, clampf(1.0 - hu, 0.0, 1.0)] # thrown back by a heavy blow
		var hn := "hit_head" if bool(s.get("hurt_head", false)) and _has("hit_head") else "hit"
		return [hn, 1.0, clampf(1.0 - hu, 0.0, 1.0)] # struck: chest or head snaps back (any weapon, bare hands too)
	if gw == null or not _blades().has(String(gw)):
		return ["", 1.0, -1.0]
	var pre := _set_of(String(gw))
	if pre == "":
		var bl := _len("sword_block")
		if _on(s.get("pry")): # parried (1 → 0): the blade beats the blow aside and comes back to the guard
			return ["sword_block", 1.0, (GUARD_AT + 0.3 * sin(PI * (1.0 - float(s.pry)))) / bl]
		if _on(s.get("blk")): # a blow taken on the guard: the arms give a little and push back
			return ["sword_block", 1.0, (GUARD_AT - 0.14 * sin(PI * (1.0 - float(s.blk)))) / bl]
		if _on(s.get("guard")): # raised from the stance over ~.2 s instead of snapping up
			var gt := float(s.get("grd_t", 1.0)) if s.get("grd_t") != null else 1.0
			return ["sword_block", 1.0, minf(GUARD_AT, 0.1 + gt * 1.1) / bl]
		if _on(s.get("drawn")) and not _on(s.get("pry")) and not _on(s.get("blk")):
			# guardia relajada propia (tools/bake_hero_clips.gd _armed_idle); sword_idle si no está horneada
			return ["armed_idle" if _has("armed_idle") else "sword_idle", 1.0, -1.0]
		return ["", 1.0, -1.0]
	for k in ["pry", "blk"]: # 1 → 0 (hero_visual.gd PRY_T / BLK_T)
		if _on(s.get(k)):
			return [pre + "parry", 1.0, clampf(1.0 - float(s.get(k)), 0.0, 1.0)]
	if _on(s.get("guard")):
		return [pre + "block", 1.0, -1.0]
	if float(s.get("feint", -1.0)) >= 0.0 or _on(s.get("drawn")):
		return [pre + "guard", 1.0, -1.0]
	return ["", 1.0, -1.0]


## First person at rest: the weapon's guard on the arms so the blade stays on screen, or no clip.
static func fp_rest(s: Dictionary) -> Array:
	var gw = s.get("gw")
	if gw == null or String(gw) == "" or String(gw) == "puno":
		return ["", 1.0, -1.0]
	var g := s.duplicate()
	g.drawn = true
	var c := combat(g)
	if String(c[0]) == "sword_idle" or String(c[0]) == "armed_idle": # the pack's ready stance holds the blade low, out of view: its guard instead
		return ["sword_block", 1.0, GUARD_AT / _len("sword_block")]
	return c


static func _has(nm: String) -> bool:
	return lib() != null and lib().has_animation(nm)


static func _blades() -> Array:
	return BLADES_PACK + SETS.keys() if STYLE == "pack" else BLADES


## The keyed set's clip prefix for a weapon type, or "" (free-pack sword clips / none). A set not baked yet
## falls back to the greatsword's.
static func _set_of(gw: String) -> String:
	if STYLE != "pack":
		return "c_"
	var pre := String(SETS.get(gw, ""))
	if pre != "" and lib() != null and not lib().has_animation(pre + "sl_a"):
		return "c_"
	return pre


## [clip, 1, progress] for a swing P.atk (melee.gd), or no clip for weapons the clips do not fit.
static func swing(A: Dictionary) -> Array:
	var fist := String(A.get("w", "")) == "puno" and lib() != null and lib().has_animation("atk_hook")
	if not A.has("wu") or not (fist or _blades().has(String(A.get("w", "")))):
		return ["", 1.0, -1.0]
	var ty := String(A.get("ty", "sl"))
	var key := ty if ty != "sl" else ("sl+" if float(A.get("side", 1)) >= 0 else "sl-")
	var S: Array
	if fist:
		S = SWING_FIST.get("big" if bool(A.get("big", false)) else ty, SWING_FIST["sl"])
	elif _set_of(String(A.get("w", ""))) == "":
		var k2 := "big" if bool(A.get("big", false)) else key
		S = (MIX.get(String(A.get("w", "")), {}) as Dictionary).get(k2, SWING_PACK.get(k2, SWING_PACK["sl+"]))
	else:
		S = [_set_of(String(A.get("w", ""))) + String(SWING.get(key, SWING["sl+"])).trim_prefix("c_"), W_END, R_END, 1.0]
	return _swing_clip(S, A, ty)


## S = [clip, fin del amago, fin del golpe, fin de la recuperación, inicio?] → [clip, 1, progreso] para el tiempo de A.
static func _swing_clip(S: Array, A: Dictionary, ty: String) -> Array:
	var t := float(A.t)
	var wu := maxf(0.001, float(A.wu))
	var rl := maxf(0.001, float(A.rl))
	var rc := maxf(0.001, float(A.rc))
	var ct: float
	var st0 := float(S[4]) if S.size() > 4 else 0.0 # a blow from the middle of a clip (sword_combo)
	if t < wu:
		ct = lerpf(st0, float(S[1]), ease_windup(t / wu))
	elif t < wu + rl:
		ct = lerpf(float(S[1]), float(S[2]), ease_release((t - wu) / rl, float(HIT_AT.get(ty, 0.4))))
	else:
		ct = lerpf(float(S[2]), float(S[3]), ease_recover(clampf((t - wu - rl) / rc, 0.0, 1.0)))
	return [S[0], 1.0, ct / _len(String(S[0]))]


## Weight (time warps over melee.gd's fixed windup / release / recovery; the sim's timing is unchanged). The clips'
## own strike is ~0.14 s but a release lasts ~0.35 s, so played evenly the blade drifts through the blow. Instead:
## the windup draws back fast and hangs at the top (readable, Chiv2), the release accelerates into the blow
## (fastest where melee.gd HIT_AT lands it) and brakes through the follow-through, the recovery settles to guard.
const HIT_AT := {"sl": 0.4, "ov": 0.35, "pk": 0.45} # melee.gd HIT_AT
const W_POW := 2.4 # windup: 1 - (1 - u)^W_POW
const R_HIT := 0.55 # share of the strike frames covered by the moment of the blow
const R_POW := 2.2


static func ease_windup(u: float) -> float:
	return 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), W_POW)


## u 0..1 of the release, hit = where in it the blow lands: accelerate to the blow, brake after it.
static func ease_release(u: float, hit: float) -> float:
	u = clampf(u, 0.0, 1.0)
	if u < hit:
		return R_HIT * pow(u / hit, R_POW)
	return R_HIT + (1.0 - R_HIT) * (1.0 - pow(1.0 - (u - hit) / (1.0 - hit), R_POW))


static func ease_recover(u: float) -> float:
	return 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 2.0)


## After model.anim(st, t) (hero_visual.gd). `hm` is the HeroModel, `s` the state, dt the frame time.
func update(hm, s: Dictionary, dt: float) -> void:
	var vrm = hm.get("vrm")
	if vrm == null or vrm.sk == null or lib() == null:
		return
	var sk: Skeleton3D = vrm.sk
	if _bi.is_empty():
		for i in sk.get_bone_count():
			_bi[sk.get_bone_name(i)] = i
	riding = _on(s.get("ride"))
	flying = _on(s.get("fly"))
	_dt = dt
	hm_first_person = bool(hm.get("first_person"))
	var p := pick(s)
	p = _landing(s, p, dt)
	var up := combat(s) if String(p[0]) != String(combat(s)[0]) and _overlay_ok(s) else ["", 1.0, -1.0]
	if String(up[0]) == "armed_idle" and (not bool(s.get("ground", true)) or String(p[0]) == "jump_land"):
		up = ["", 1.0, -1.0] # saltando y al caer los brazos siguen el salto (la guardia vuelve al estar de pie)
	if (String(p[0]) == RUN_SWORD or String(p[0]) == RUN_KATANA) and _rest_upper(String(up[0])) and not _on(s.get("guard")) and float(s.get("feint", -1.0)) < 0.0:
		up = ["", 1.0, -1.0] # corriendo con la hoja: los brazos del propio clip
	if bool(hm.get("first_person")):
		p = ["", 1.0, -1.0] # legs: hidden under the view
		up = combat(s)
		if String(up[0]) == "" or String(up[0]) == "sword_idle" or String(up[0]) == "armed_idle":
			up = fp_rest(s) # at rest the weapon is held up in view, like a duelling guard
	else:
		var fe := _feint_clip(s)
		if String(fe[0]) != "":
			var off := false
			for k in OFF_KEYS:
				off = off or _on(s.get(k))
			if off or bool(s.get("stun", false)):
				pass
			elif _planted(s):
				p = fe
			elif _overlay_ok(s):
				up = fe
	_upper_state(up, dt)
	var want: String = p[0]
	var fast := false
	for k in PROC_KEYS:
		fast = fast or (s.has(k) and s.get(k) != null and not (s.get(k) is bool and not s.get(k)))
	w = move_toward(w, 1.0 if want != "" else 0.0, dt * (OFF_FAST if fast else LAYER_IN))
	if want != "" and want != cur:
		var loco := ["walk", "jog", "sprint", "crouch_walk", RUN_FREE, RUN_KATANA, RUN_SWORD]
		var keep := loco.has(want) and loco.has(cur) # keep the step phase walk ↔ jog ↔ sprint
		var ph := fmod(cur_t, _len(cur)) / _len(cur) if keep and cur != "" else 0.0
		if keep and cur != "":
			ph = step_phase(cur, ph, want)
		prev = cur
		prev_t = cur_t
		cur = want
		cur_t = ph * _len(want)
		fade = 0.0 if prev != "" else 1.0
		_fade_len = FLY_FADE if (cur.begins_with("fly_") and (prev.begins_with("f") or prev.begins_with("air_"))) 			or (prev.begins_with("fly_") and cur.begins_with("f")) else FADE
		if RUN_PAIRS.has(cur) and RUN_PAIRS.has(prev):
			_fade_len = RUN_SWAP_FADE # desenvainar / guardar corriendo: los brazos cambian despacio, las piernas siguen
	_gw = String(s.get("gw", "")) if s.get("gw") != null else ""
	var rh := 0.0 if _gw == "arco" or _gw == "" else 1.0 # melee weapons always sit in the right hand (the bow: left)
	if cur == "" and uw <= 0.001:
		if rh > 0.0:
			_follow_hands(sk, _weapon_hands(hm, sk), 1.0)
			_two_hand(hm, sk, 1.0)
		else:
			_restore_weapons(hm)
		return
	if cur == "":
		var hands0 := _weapon_hands(hm, sk)
		_apply_upper(sk)
		_follow_hands(sk, hands0, maxf(uw, rh))
		_two_hand(hm, sk, maxf(uw, rh))
		return
	if float(p[2]) >= 0.0 and want == cur:
		cur_t = float(p[2]) * _len(cur)
	else:
		cur_t += dt * float(p[1])
	fade = minf(1.0, fade + dt / _fade_len)
	if w <= 0.001 and uw <= 0.001:
		if want == "":
			cur = ""
		if _gw != "arco" and _gw != "":
			_follow_hands(sk, _weapon_hands(hm, sk), 1.0)
			_two_hand(hm, sk, 1.0)
		else:
			_restore_weapons(hm)
		return
	# weapons: where they sit relative to the procedural hand, before the bones change
	var hands := _weapon_hands(hm, sk)
	var a: Animation = lib().get_animation(cur)
	var b: Animation = lib().get_animation(prev) if prev != "" and fade < 1.0 and lib().has_animation(prev) else null
	var ta := _time(a, cur_t)
	var tb := _time(b, prev_t) if b != null else 0.0
	var nm := run_mix(float(s.get("hs", 0.0))) # esprint encima de la carrera de su estilo, en la misma fase
	var fa: Animation = lib().get_animation(RUN_PAIRS[cur]) if nm > 0.001 and RUN_PAIRS.has(cur) and _has(RUN_PAIRS[cur]) else null
	var fb: Animation = lib().get_animation(RUN_PAIRS[prev]) if nm > 0.001 and b != null and RUN_PAIRS.has(prev) and _has(RUN_PAIRS[prev]) else null
	var fta := ta / a.length * fa.length if fa != null else 0.0
	var ftb := tb / b.length * fb.length if fb != null else 0.0
	var fi := _track_map(RUN_PAIRS[cur]) if fa != null else {} # pistas del esprint de cada lado (mismos huesos)
	var fib := _track_map(RUN_PAIRS[prev]) if fb != null else {}
	for tr in _tr(cur):
		var bi: int = _bi.get(tr[1], -1)
		if bi < 0:
			continue
		var fk: int = fi.get(String(tr[1]) + ("@p" if tr[2] else "@r"), -1)
		if tr[2]:
			var pa: Vector3 = a.position_track_interpolate(tr[0], ta)
			if fa != null and fk >= 0:
				pa = pa.lerp(fa.position_track_interpolate(fk, fta), nm)
			if b != null:
				var tb_i := b.find_track(a.track_get_path(tr[0]), Animation.TYPE_POSITION_3D)
				if tb_i >= 0:
					var pb: Vector3 = b.position_track_interpolate(tb_i, tb)
					var fkb: int = fib.get(String(tr[1]) + "@p", -1)
					if fb != null and fkb >= 0:
						pb = pb.lerp(fb.position_track_interpolate(fkb, ftb), nm)
					pa = pb.lerp(pa, fade)
			sk.set_bone_pose_position(bi, sk.get_bone_pose_position(bi).lerp(pa, w))
		else:
			var qa: Quaternion = a.rotation_track_interpolate(tr[0], ta)
			if fa != null and fk >= 0:
				qa = qa.slerp(fa.rotation_track_interpolate(fk, fta), nm)
			if b != null:
				var tb_i := b.find_track(a.track_get_path(tr[0]), Animation.TYPE_ROTATION_3D)
				if tb_i >= 0:
					var qb: Quaternion = b.rotation_track_interpolate(tb_i, tb)
					var fkb: int = fib.get(String(tr[1]) + "@r", -1)
					if fb != null and fkb >= 0:
						qb = qb.slerp(fb.rotation_track_interpolate(fkb, ftb), nm)
					qa = qb.slerp(qa, fade)
			sk.set_bone_pose_rotation(bi, sk.get_bone_pose_rotation(bi).slerp(qa, w))
	_apply_upper(sk)
	_fly_lean(sk, s, dt)
	var kf := 1.0 if _gw != "arco" and _gw != "" else maxf(w, uw)
	_follow_hands(sk, hands, kf) # the weapon in the right hand (the bow: as much as any clip drives it)
	_two_hand(hm, sk, kf)


## Aterrizaje: jump_land en lugar del clip de estar quieto mientras dura (LAND_*), si el héroe no se mueve.
func _landing(s: Dictionary, p: Array, dt: float) -> Array:
	var ground := bool(s.get("ground", true))
	var lk := float(s.get("land", 0.0)) if s.get("land") != null else 0.0
	if ground and not _was_ground and lk > 0.0 and _has("jump_land"):
		_land = LAND_FROM
	_was_ground = ground
	if _land < 0.0:
		return p
	_land += dt * LAND_RATE * (1.0 - 0.2 * clampf(lk, 0.0, 1.0)) # los golpes fuertes pesan más
	if not ground or _land >= LAND_END or float(s.get("hs", 0.0)) > 2.5 or not LAND_KEEP.has(String(p[0])) 			or bool(hm_first_person):
		_land = -1.0
		return p
	return ["jump_land", 1.0, _land / _len("jump_land")]


var hm_first_person := false


## Vuelo: inclina el cuerpo entero (la cadera) hacia el lado del giro y cabecea con la velocidad vertical, sobre el
## clip. Gira alrededor de la cadera en el marco del personaje (x su izquierda, y arriba, z adelante).
func _fly_lean(sk: Skeleton3D, s: Dictionary, dt: float) -> void:
	var on := flying and cur.begins_with("fly_") and w > 0.001
	var tb := clampf(-float(s.get("turn", 0.0)) * BANK_K, -BANK_MAX, BANK_MAX) if on else 0.0
	var vy := float(s.get("fvy", 0.0)) if s.get("fvy") != null else 0.0
	var tp := clampf(-vy * PITCH_K, -PITCH_MAX, PITCH_MAX) if on and cur != "fly_takeoff" and cur != "fly_land" else 0.0
	var k := 1.0 - exp(-dt * 5.0)
	_bank = lerpf(_bank, tb, k)
	_fpitch = lerpf(_fpitch, tp, k)
	if absf(_bank) < 0.002 and absf(_fpitch) < 0.002:
		return
	var hi: int = _bi.get("Hips", -1)
	if hi < 0:
		return
	var l := sk.get_bone_global_rest(_bi.LeftUpperLeg).origin - sk.get_bone_global_rest(_bi.RightUpperLeg).origin
	var up := sk.get_bone_global_rest(_bi.Head).origin - sk.get_bone_global_rest(hi).origin
	up = up.normalized()
	l = (l - up * l.dot(up)).normalized()
	var F := Basis(l, up, l.cross(up).normalized())
	var R := F * Basis.from_euler(Vector3(_fpitch, 0.0, _bank)) * F.inverse()
	var p := sk.get_bone_parent(hi)
	var pg: Basis = sk.get_bone_global_pose(p).basis if p >= 0 else Basis.IDENTITY
	var g := sk.get_bone_global_pose(hi).basis
	sk.set_bone_pose_rotation(hi, (pg.inverse() * R * g).orthonormalized().get_rotation_quaternion())


## A feint (melee.gd, only in the windup) winds the swing back to where it started over FEINT_POSE_T, instead of
## dropping it: s.feint goes 1 → 0 (hero_visual.gd).
func _feint_clip(s: Dictionary) -> Array:
	var A = s.get("atk")
	if A is Dictionary:
		var sw := swing(A)
		_sw = [String(sw[0]), float(sw[2])] if String(sw[0]) != "" else ["", 0.0]
		return ["", 1.0, -1.0]
	var fe := float(s.get("feint", -1.0))
	if fe < 0.0 or _sw[0] == "":
		_sw = ["", 0.0]
		return ["", 1.0, -1.0]
	return [_sw[0], 1.0, float(_sw[1]) * clampf(fe, 0.0, 1.0)]


func _upper_state(up: Array, dt: float) -> void:
	var want := String(up[0])
	uw = move_toward(uw, 1.0 if want != "" else 0.0, dt * LAYER_IN)
	if want != "" and want != ucur:
		ucur = want
		u_t = 0.0
	if ucur == "":
		return
	if float(up[2]) >= 0.0 and want == ucur:
		u_t = float(up[2]) * _len(ucur)
	else:
		u_t += dt * float(up[1])
	if uw <= 0.001 and want == "":
		ucur = ""


## Weapons carried on the back (hero_model.gd w_back / s_back hang from the procedural torso, which the clips do
## not move): pinned to the VRM's upper chest instead, close against the back, so they ride with the spine through
## every clip. Offsets in the character's frame (x its left, y up, z forward) from the bone; rotations as hero_model.
const BACK_BONE := "UpperChest"
const W_BACK := [Vector3(0.1, 0.1, -0.135), Vector3(0, 0, 2.62)]
const S_BACK := [Vector3(0.09, -0.1, -0.15), Vector3(0, 0, 0.5)]


func back_gear(hm, root: Basis) -> void:
	var vrm = hm.get("vrm")
	if vrm == null or vrm.sk == null:
		return
	var sk: Skeleton3D = vrm.sk
	var ci := sk.find_bone(BACK_BONE)
	if ci < 0:
		ci = sk.find_bone("Chest")
	if ci < 0:
		return
	var G := sk.global_transform * _bone_g(sk, ci)
	var R := sk.global_transform * sk.get_bone_global_rest(ci)
	var turn: Basis = G.basis.orthonormalized() * R.basis.orthonormalized().inverse() # the chest's turn from its rest
	var F := turn * root.orthonormalized()
	for pr in [[hm.get("w_back"), W_BACK], [hm.get("s_back"), S_BACK]]:
		var n = pr[0]
		if n == null or not is_instance_valid(n) or not n.is_inside_tree():
			continue
		var sc: Vector3 = (n as Node3D).global_transform.basis.get_scale()
		var B := F * Basis.from_euler(pr[1][1])
		(n as Node3D).global_transform = Transform3D(B * Basis.from_scale(sc), G.origin + F * (pr[1][0] as Vector3))


## The upper-body sword clip over whatever the legs do (spine, chest, neck, head, arms, hands).
func _apply_upper(sk: Skeleton3D) -> void:
	if ucur == "" or uw <= 0.001 or not lib().has_animation(ucur):
		return
	var a: Animation = lib().get_animation(ucur)
	var ta := _time(a, u_t)
	for tr in _tr(ucur):
		if tr[2]:
			continue
		var bn: String = tr[1]
		var low := false
		for l in LOWER:
			if bn.contains(l):
				low = true
		var bi: int = _bi.get(bn, -1)
		if low or bi < 0:
			continue
		var k := uw * (RIDE_SPINE if riding and (bn.contains("Spine") or bn.contains("Chest")) else 1.0)
		sk.set_bone_pose_rotation(bi, sk.get_bone_pose_rotation(bi).slerp(a.rotation_track_interpolate(tr[0], ta), k))


## A state value that means "this is happening": not null / false / "" / a negative number / 0.
static func _on(v) -> bool:
	if v == null:
		return false
	if v is bool:
		return v
	if v is String or v is StringName:
		return String(v) != ""
	if v is float or v is int:
		return float(v) > 0.0
	return true


static func _len(nm: String) -> float:
	if nm == "" or lib() == null or not lib().has_animation(nm):
		return 1.0
	return maxf(0.01, lib().get_animation(nm).length)


static func _time(a: Animation, t: float) -> float:
	if a == null:
		return 0.0
	if a.loop_mode != Animation.LOOP_NONE:
		return fposmod(t, a.length)
	return clampf(t, 0.0, a.length)


## [[weapon node, hand bone index, grip in hand space]] for the weapons in hand. The arm pivots are mirrored on
## the VRM (hero_vrm.gd: arm_r drives LeftUpperArm). The grip is fixed to the hand bone (grip()), so a clip's
## sword sits in the fist the way the clip was made for, whatever the procedural arm was doing.
func _weapon_hands(hm, sk: Skeleton3D) -> Array:
	var out := []
	for pr in [["w_hand", "RightHand"], ["w_hand_l", "LeftHand"], ["s_hand", "RightHand"]]: # right-handed
		var n = hm.get(pr[0])
		if n == null or not (n is Node3D) or not (n as Node3D).is_inside_tree() or not _bi.has(pr[1]):
			continue
		var wn := n as Node3D
		if not _w0.has(wn):
			_w0[wn] = wn.position
		# its procedural local transform: the fixed grip offset and the X tilt hero_model.gd sets every frame
		wn.position = _w0[wn]
		wn.rotation = Vector3(wn.rotation.x, 0.0, 0.0)
		var g := grip(sk, String(pr[1]))
		if _blade_sign(wn) < 0.0: # this model's blade runs down its -y: turn it about the fingers axis
			g = g * Transform3D(Basis(Vector3(0, 0, 1), PI), Vector3.ZERO)
		out.append([wn, int(_bi[pr[1]]), g])
	return out


## +1 when the weapon model's blade runs along its +y (hero_model.gd w_mesh), -1 when along -y (some imported
## models): from the extent of its meshes, cached per node.
var _bsign := {}
func _blade_sign(wn: Node3D) -> float:
	if _bsign.has(wn):
		return _bsign[wn]
	var lo := 0.0
	var hi := 0.0
	var inv := wn.global_transform.affine_inverse()
	for mi in wn.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = (inv * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		lo = minf(lo, bb.position.y)
		hi = maxf(hi, bb.end.y)
	var sg := -1.0 if -lo > hi else 1.0
	if _bsign.size() > 16:
		_bsign.clear()
	_bsign[wn] = sg
	return sg


## Weapon grip in the hand bone's space (cached per skeleton and hand): the handle across the palm a little
## short of the knuckles, the blade (weapon +y, hero_model.gd w_mesh) out of the thumb side, its edge facing
## where the fingers point.
var _grip := {}
func grip(sk: Skeleton3D, hand: String) -> Transform3D:
	if _grip.has(hand):
		return _grip[hand]
	var side := "Left" if hand.begins_with("Left") else "Right"
	var hi: int = _bi[hand]
	var inv := sk.get_bone_global_rest(hi).affine_inverse()
	var at := func(b: String) -> Vector3:
		return (inv * sk.get_bone_global_rest(int(_bi.get(side + b, hi)))).origin
	var mid: Vector3 = at.call("MiddleProximal")
	var f := mid.normalized() # along the fingers
	var blade: Vector3 = at.call("IndexProximal") - at.call("LittleProximal")
	blade = (blade - f * blade.dot(f)).normalized()
	var palm := blade.cross(f).normalized() # one of the palm normals: the one pointing away from the back of the hand
	var thumb: Vector3 = at.call("ThumbProximal")
	if palm.dot(thumb - mid * 0.5) < 0.0:
		palm = -palm
	var x := blade.cross(f).normalized() # right-handed (x × y = z), so it turns into a rotation
	var g := Transform3D(Basis(x, blade, f), mid * 0.62 + palm * mid.length() * 0.45)
	_grip[hand] = g
	return g


func _follow_hands(sk: Skeleton3D, hands: Array, k: float) -> void:
	for h in hands:
		var wn: Node3D = h[0]
		var hand_g: Transform3D = sk.global_transform * _bone_g(sk, h[1])
		var full: Transform3D = hand_g * (h[2] as Transform3D)
		var proc: Transform3D = wn.global_transform
		var sc := proc.basis.get_scale()
		# rotations as quaternions (the arm pivots can carry scale): a Basis slerp needs normalized bases
		var q := proc.basis.get_rotation_quaternion().slerp(full.basis.get_rotation_quaternion(), k)
		var b := Basis(q).scaled(sc)
		wn.global_transform = Transform3D(b, proc.origin.lerp(full.origin, k))


var _gw := ""
## Clips en los que la mano izquierda va libre aunque el arma sea a dos manos.
const ONE_HAND_CLIPS := ["armed_idle", "idle_relaxed", RUN_FREE, RUN_KATANA, RUN_SWORD]
const TH_RATE := 5.0 # 1/s: la mano izquierda llega al mango (o lo suelta) en ~0,2 s
var _th := 0.0 # peso de la mano izquierda en el mango
var _th_gap := 0.11 # separación de las manos de la última arma a dos manos: al cambiar a otra, el brazo aún la está soltando
var _dt := 0.016


## Two-handed weapons (TWO_HANDED): the left arm reaches the handle a gap below the right hand, by a two-bone IK
## on top of whatever the clip or the procedural pose did (the elbow keeps its side).
func _two_hand(hm, sk: Skeleton3D, k: float) -> void:
	var wn = hm.get("w_hand")
	var ok: bool = TWO_HANDED.has(_gw) and not riding and wn != null and wn is Node3D and (wn as Node3D).is_inside_tree() 		and (wn as Node3D).is_visible_in_tree() and not ONE_HAND_CLIPS.has(cur) and not cur.begins_with("air_") 		and not (flying and cur.begins_with("f")) and not (ucur == "armed_idle" and uw > 0.5)
	# envainada (el arma de la mano oculta), en la guardia a una mano, en vuelo y en los ataques aéreos la mano
	# izquierda queda libre; el cambio se funde para que el brazo no salte
	_th = move_toward(_th, 1.0 if ok else 0.0, _dt * TH_RATE)
	_th_gap = float(TWO_HANDED.get(_gw, _th_gap))
	k *= _th
	if k <= 0.001 or wn == null or not (wn is Node3D) or not (wn as Node3D).is_inside_tree():
		return
	for b in ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand"]:
		if not _bi.has(b):
			return
	var inv := sk.global_transform.affine_inverse()
	var wg := (wn as Node3D).global_transform
	var bl := (inv.basis * wg.basis.y).normalized() * _blade_sign(wn)
	var T: Vector3 = inv * wg.origin - bl * _th_gap
	var gU := _bone_g(sk, _bi.LeftUpperArm)
	var gL := _bone_g(sk, _bi.LeftLowerArm)
	var gH := _bone_g(sk, _bi.LeftHand)
	var A := gU.origin
	var E := gL.origin
	var H := gH.origin
	var L1 := A.distance_to(E)
	var L2 := E.distance_to(H)
	var d := clampf(A.distance_to(T), absf(L1 - L2) + 0.01, (L1 + L2) * 0.999)
	var dir := (T - A).normalized()
	var ca := clampf((L1 * L1 + d * d - L2 * L2) / (2.0 * L1 * d), -1.0, 1.0)
	var pole := (E - A) - dir * (E - A).dot(dir)
	if pole.length() < 0.001:
		pole = Vector3(0, -1, 0) - dir * dir.y
	pole = pole.normalized()
	var E2 := A + dir * ca * L1 + pole * sqrt(maxf(0.0, 1.0 - ca * ca)) * L1
	var q1 := Quaternion((E - A).normalized(), (E2 - A).normalized())
	var nU := Basis(q1) * gU.basis
	var H1 := E2 + Basis(q1) * (H - E)
	var q2 := Quaternion((H1 - E2).normalized(), (A + dir * d - E2).normalized())
	var nL := Basis(q2) * Basis(q1) * gL.basis
	var gS := _bone_g(sk, _bi.LeftShoulder)
	var lu := (gS.basis.orthonormalized().inverse() * nU.orthonormalized()).get_rotation_quaternion()
	var ll := (nU.orthonormalized().inverse() * nL.orthonormalized()).get_rotation_quaternion()
	sk.set_bone_pose_rotation(_bi.LeftUpperArm, sk.get_bone_pose_rotation(_bi.LeftUpperArm).slerp(lu, k))
	sk.set_bone_pose_rotation(_bi.LeftLowerArm, sk.get_bone_pose_rotation(_bi.LeftLowerArm).slerp(ll, k))


func _restore_weapons(_hm) -> void:
	for wn in _w0.keys(): # copia: recorrer el diccionario vivo dejó el juego colgado en este bucle
		if is_instance_valid(wn):
			(wn as Node3D).position = _w0[wn]
			(wn as Node3D).rotation = Vector3((wn as Node3D).rotation.x, 0.0, 0.0)
	_w0.clear()


## A bone's pose in skeleton space from the local poses just written (get_bone_global_pose can still hold the
## previous frame's until the skeleton updates).
static func _bone_g(sk: Skeleton3D, bi: int) -> Transform3D:
	var x := sk.get_bone_pose(bi)
	var p := sk.get_bone_parent(bi)
	while p >= 0:
		x = sk.get_bone_pose(p) * x
		p = sk.get_bone_parent(p)
	return x
