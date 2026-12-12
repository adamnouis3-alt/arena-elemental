## Diplomacia entre razas (petición del usuario, no está en la referencia): «alianzas entre razas, diálogo y tratados de paz».
##
## RELACIONES: cada par de facciones (gob, orco, elfo, delfo, enano, colina) y cada raza con "jugador" tiene una
## puntuación -100..100 (s.rel["a|b"], clave ordenada). Niveles: guerra ≤ -60 · hostil ≤ -20 · neutral < 20 ·
## amistoso < 60 · aliado. Los pares hostiles de race_wars.gd HOSTILE empiezan en -70. Cambian con sucesos:
##   on_kill (batalla: -0,4 por baja; matar a un enviado: -25), on_raid (-8), on_conquest (-15 y los aliados del
##   vencido se enfadan), on_slaves (-6 por esclavo), on_freed (+8), on_help (+5), on_gift (+monedas/10) y player().
##
## PACTOS: s.pact["a|b"] = {k: "truce"|"peace"|"alliance", until}. Con pacto, RW.hostile(a, b) es falso (RW.dip, que
## escribe refresh()): las patrullas, las incursiones y enemy_for no los consideran enemigos. Sin pacto un par
## que no era hostil pasa a serlo con rel ≤ -60 (y uno hostil deja de serlo con rel > -20). Duran TRUCE_T / PEACE_T /
## ALLY_T s; una paz o alianza con buena relación se renueva sola, una tregua se acaba. break_pact() rompe un tratado
## (rel -35, guerra de nuevo). Un pacto se rompe solo si la relación cae por debajo de su umbral (incidentes).
## Aliados: no luchan entre sí, sus incursiones marchan juntas (raid_help: +2 guerreros por aliado), se ayudan en
## combate (_help_scan: los aliados cercanos acuden con o.ahelp; RW.ai llama a helper_target) y comparten enemigos
## (cada 5 s la relación con el enemigo de un aliado baja un poco). Una paz o alianza libera a los esclavos de la otra
## raza (free_slaves): quedan como exiliados que vuelven a casa.
##
## ENVIADOS: cada DISPATCH_T s una raza manda un enviado a otra (objetivo por estado: guerra → tregua, tregua o neutral
## → paz, paz con enemigo común → alianza). Es abstracto (un punto que avanza) y se materializa como criatura con
## bandera (o.dpl = id, o.guard = "life", o.lf.ext; npc_life.gd ctl → ctl() de aquí) a MAT_R m de un jugador, como los
## agentes de spy_ops.gd. Al llegar parlamenta TALK_T s (viñetas en español, race_wars.gd say) y el resultado sale de la
## relación, el cansancio de guerra (sin bases, varias guerras), el enemigo común y un hash del id (sin w.rnd): pacto,
## rechazo o insulto (que puede abrir una guerra). Un enviado abatido es un incidente grave. Los enviados de la
## Torre Oscura (e.sh) usan el mismo mecanismo y los resuelve corruption.gd.
##
## GANCHOS para otros sistemas (ejércitos, asedios, esclavos): on_raid, on_conquest, on_slaves, on_freed, on_help,
## on_gift, on_kill, add, make_pact, break_pact, allied, at_peace, raid_help, send_envoy, carry, status_lines.
## Solo el anfitrión simula; los clientes reciben snapshot() dentro del mensaje 'rw' y lo aplican en apply_snapshot().
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Mounts := preload("res://scripts/sim/mounts_common.gd")
const RWP := "res://scripts/sim/race_wars.gd"
const COR := "res://scripts/sim/corruption.gd"
const LIFE := "res://scripts/sim/npc_life.gd"

const FAC := ["gob", "orco", "elfo", "delfo", "enano", "colina"]
const ENVOY_FAC := ["gob", "orco", "elfo", "delfo", "enano", "colina"]
const PLAYER := "jugador"
const CHECK := 5.0
const FIRST := 150.0 # s hasta el primer enviado
const DISPATCH_T := 45.0
const ENV_CD := 360.0 # s entre enviados de un mismo par
const MAX_ENV := 2
const RANGE := 650.0 # distancia máxima entre bases para mandar un enviado
const ENV_SPD := 3.2
const TALK_T := 10.0
const MAT_R := 110.0
const DEMAT_R := 135.0
const ARRIVE := 3.0
const TRUCE_T := 300.0
const PEACE_T := 1200.0
const ALLY_T := 2400.0
const WAR := -60.0
const HOSTILE_L := -20.0
const FRIEND := 20.0
const ALLY_L := 60.0
const HELP_R := 75.0
const HELP_T := 14.0
const NAMES := {"truce": "tregua", "peace": "paz", "alliance": "alianza"}
const GOAL_TXT := {"truce": "una tregua", "peace": "la paz", "alliance": "una alianza", "pacto": "un pacto con la Torre"}
const ASK := {
	"truce": ["Demasiada sangre. Os ofrecemos una tregua.", "Bajad las armas: hablemos."],
	"peace": ["Que haya paz entre nuestros pueblos.", "Venimos a firmar la paz."],
	"alliance": ["Unamos nuestras armas contra el enemigo común.", "Os ofrecemos una alianza."],
	"pacto": ["La Torre te ofrece poder. ¿Qué respondes?", "Las sombras pueden darte lo que te falta."],
}
const WAIT := ["Lo hablaremos…", "Dejadnos deliberar."]
const YES := ["Aceptamos. Que se sepa.", "Sea. Dejaremos las armas."]
const NO := ["No. Marchaos.", "No hay trato."]
const INSULT := ["¡Fuera de aquí, perro!", "¡Volved con vuestro amo… si salís vivos!"]
const SH_YES := ["Acepto. Que la Torre me guíe.", "Dame ese poder."]
const SH_NO := ["Vuelve a tu torre, sombra.", "Jamás me arrodillaré."]


static func _rw():
	return load(RWP)


static func _cor():
	return load(COR)


static func _life():
	return load(LIFE)


static var _c_mobs = null


static func _mobs():
	if _c_mobs == null:
		_c_mobs = load("res://scripts/sim/mobs.gd")
	return _c_mobs


## Número 0..1 estable a partir de una clave (sin w.rnd).
static func _h(key: String, salt: int) -> float:
	return NpcAI.hrand({"id": key}, salt)


static func key(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)


# ======================================================================= estado
static func st(w) -> Dictionary:
	if not w.has_meta("dip"):
		var rel := {}
		var R = _rw()
		for i in FAC.size():
			for j in range(i + 1, FAC.size()):
				var a: String = FAC[i]
				var b: String = FAC[j]
				rel[key(a, b)] = -70.0 if (R.HOSTILE.get(a, []) as Array).has(b) else (15.0 if a == "colina" or b == "colina" else 0.0)
		for f in FAC:
			rel[key(PLAYER, f)] = 0.0
		w.set_meta("dip", {"rel": rel, "pact": {}, "env": [], "cd": {}, "nid": 0, "rev": 0, "acc": 0.0, "dcd": FIRST, "rot": 0,
			"lostn": {}, "log": [], "refs": {}, "ovr": {}, "cor": {}})
	var s: Dictionary = w.get_meta("dip")
	_rw().bind_dip(s.ovr)
	return s


static func _bump(s: Dictionary) -> void:
	s.rev = int(s.rev) + 1


static func rel(w, a: String, b: String) -> float:
	return float(st(w).rel.get(key(a, b), 0.0))


static func level(r: float) -> String:
	if r <= WAR:
		return "guerra"
	if r <= HOSTILE_L:
		return "hostil"
	if r < FRIEND:
		return "neutral"
	return "amistoso" if r < ALLY_L else "aliado"


static func pact_of(w, a: String, b: String) -> Dictionary:
	return st(w).pact.get(key(a, b), {})


static func allied(w, a: String, b: String) -> bool:
	return String(pact_of(w, a, b).get("k", "")) == "alliance"


static func at_peace(w, a: String, b: String) -> bool:
	return String(pact_of(w, a, b).get("k", "")) in ["peace", "alliance"]


static func allies_of(w, a: String) -> Array:
	var out: Array = []
	for f in FAC:
		if f != a and allied(w, a, f):
			out.append(f)
	return out


static func corrupted(w, race: String) -> bool:
	return st(w).cor.has(race)


## ¿Está en guerra de hecho (hostil para race_wars.gd)?
static func at_war(a: String, b: String) -> bool:
	return _rw().hostile(a, b)


## Recalcula el efecto del par en RW.dip: pacto → sin enemistad; sin pacto → según la relación.
static func refresh(w, a: String, b: String) -> void:
	var s := st(w)
	var k := key(a, b)
	var base: bool = (_rw().HOSTILE.get(a, []) as Array).has(b)
	var r := float(s.rel.get(k, 0.0))
	var hos: bool
	if s.pact.has(k):
		hos = false
	else:
		hos = (r <= HOSTILE_L) if base else (r <= WAR)
	if hos == base:
		(s.ovr as Dictionary).erase(k)
	else:
		s.ovr[k] = hos


static func _name(a: String) -> String:
	return String(_rw().PL.get(a, a))


static func _home_xz(w, race: String) -> Vector2:
	var s: Dictionary = _rw().st(w)
	if s.home.has(race):
		var c: Dictionary = w.camps[int(s.home[race])]
		return Vector2(float(c.x), float(c.z))
	return Vector2.ZERO


static func _news(w, txt: String, race: String) -> void:
	var p := _home_xz(w, race)
	_rw().news(w, txt, race, p.x, p.y)


# ======================================================================= relación y sucesos
## Cambia la relación (d puede ser negativo). Un pacto cuya relación cae bajo su umbral se rompe.
static func add(w, a: String, b: String, d: float, why: String = "") -> void:
	if a == b or a == "" or b == "":
		return
	var s := st(w)
	var k := key(a, b)
	if not s.rel.has(k):
		return
	s.rel[k] = clampf(float(s.rel[k]) + d, -100.0, 100.0)
	_bump(s)
	var p: Dictionary = s.pact.get(k, {})
	if not p.is_empty():
		var lim := {"truce": -45.0, "peace": -25.0, "alliance": 15.0}
		if float(s.rel[k]) < float(lim.get(String(p.k), -99.0)):
			break_pact(w, a, b, "", why if why != "" else "incidentes")
			return
	if a != PLAYER and b != PLAYER:
		refresh(w, a, b)


static func set_rel(w, a: String, b: String, v: float) -> void:
	var s := st(w)
	s.rel[key(a, b)] = clampf(v, -100.0, 100.0)
	_bump(s)
	if a != PLAYER and b != PLAYER:
		refresh(w, a, b)


## Los aliados de `victim` se enfadan con `by`, y los enemigos de `by` se acercan a `victim` (d > 0 = daño recibido).
static func _third(w, by: String, victim: String, d: float) -> void:
	for f in FAC:
		if f == by or f == victim:
			continue
		if allied(w, f, victim):
			add(w, f, by, -d * 0.4, "agravio a un aliado")
		elif at_war(f, by) and not at_war(f, victim) and not at_peace(w, f, by):
			add(w, f, victim, d * 0.15)


static func on_kill(w, o: Dictionary, kf: String = PLAYER) -> void:
	if o.has("dpl"):
		_envoy_killed(w, o, kf)
		return
	var R = _rw()
	var fac: String = R.fac_of(o)
	if fac == "":
		return
	if kf == PLAYER:
		add(w, PLAYER, fac, -0.4)
		load("res://scripts/sim/neutrals.gd").on_kill(w, o)
		_cor().on_kill(w, o, fac)
	elif FAC.has(kf) and kf != fac:
		add(w, kf, fac, -0.4)


static func on_raid(w, att: String, defn: String) -> void:
	if att != "" and defn != "" and att != defn:
		add(w, att, defn, -8.0, "incursión")
		_third(w, att, defn, 8.0)


static func on_conquest(w, att: String, was: String) -> void:
	if att == "" or was == "" or att == was:
		return
	add(w, att, was, -15.0, "conquista")
	_third(w, att, was, 15.0)
	var s := st(w)
	s.lostn[was] = int(s.lostn.get(was, 0)) + 1


static func on_slaves(w, holder: String, victim: String, n: int = 1) -> void:
	if holder != "" and victim != "" and holder != victim:
		add(w, holder, victim, -6.0 * float(n), "esclavos")
		_third(w, holder, victim, 6.0 * float(n))


static func on_freed(w, liberator: String, victim: String, n: int = 1) -> void:
	if liberator != "" and victim != "" and liberator != victim:
		add(w, liberator, victim, 8.0 * float(n))


static func on_help(w, helper: String, helped: String, n: int = 1) -> void:
	if helper != "" and helped != "" and helper != helped:
		add(w, helper, helped, 5.0 * float(n))


## Regalo (monedas) de `from` a `to` (también el jugador).
static func on_gift(w, from: String, to: String, coins: int) -> void:
	add(w, from, to, clampf(float(coins) / 10.0, 0.0, 15.0))


## Acción del jugador con una raza (d>0: favor).
static func player(w, race: String, d: float, _why: String = "") -> void:
	add(w, PLAYER, race, d)


# ======================================================================= pactos
## Firma un pacto. Libera esclavos, sube la relación y lo anuncia. dur<0: duración por defecto.
static func make_pact(w, a: String, b: String, kind: String, dur: float = -1.0, silent: bool = false) -> void:
	if not NAMES.has(kind) or a == b:
		return
	var s := st(w)
	var k := key(a, b)
	var d: float = dur if dur >= 0.0 else {"truce": TRUCE_T, "peace": PEACE_T, "alliance": ALLY_T}[kind]
	s.pact[k] = {"k": kind, "until": w.T + d, "t0": w.T}
	var floor_: float = {"truce": -25.0, "peace": 10.0, "alliance": 55.0}[kind]
	s.rel[k] = maxf(float(s.rel[k]), floor_)
	_bump(s)
	refresh(w, a, b)
	if kind != "truce":
		free_slaves(w, a, b)
	if not silent:
		var art: String = {"truce": "una tregua", "peace": "un tratado de paz", "alliance": "una alianza"}[kind]
		_news(w, "%s y %s firman %s" % [_rw().cap_first(_name(a)), _name(b), art], a if a != "colina" else b)
		_log(s, w, "%s–%s: %s" % [a, b, NAMES[kind]])


## Rompe el tratado: la relación cae y vuelve la guerra. `by`: quien lo rompe ("" = incidente).
static func break_pact(w, a: String, b: String, by: String = "", why: String = "") -> void:
	var s := st(w)
	var k := key(a, b)
	if not s.pact.has(k):
		return
	var kind := String(s.pact[k].k)
	s.pact.erase(k)
	s.rel[k] = minf(float(s.rel[k]) - (35.0 if by != "" else 0.0), -65.0)
	_bump(s)
	refresh(w, a, b)
	var txt := "Se rompe %s entre %s y %s" % [{"truce": "la tregua", "peace": "la paz", "alliance": "la alianza"}[kind], _name(a), _name(b)]
	if by != "":
		txt = "%s rompen %s con %s: ¡vuelve la guerra!" % [_rw().cap_first(_name(by)), {"truce": "la tregua", "peace": "la paz", "alliance": "la alianza"}[kind], _name(a if by == b else b)]
	elif why != "":
		txt += " (%s)" % why
	_news(w, txt, by if by != "" else a)
	_log(s, w, txt)
	if by != "":
		_third(w, by, a if by == b else b, 20.0) # un traidor: sus propios aliados lo miran mal
	var other := a if by == b else b
	for f in allies_of(w, other):
		if f != by:
			add(w, f, by if by != "" else other, -6.0)


## Libera a los esclavos de a en manos de b y al revés: pasan a exiliados que vuelven a casa.
static func free_slaves(w, a: String, b: String) -> int:
	var R = _rw()
	var n := 0
	var home: Dictionary = R.st(w).home
	for e in w.ents:
		if e.gone or e.dead or String(e.get("bond", "")) != "esclavo":
			continue
		var br := String(e.get("bond_race", ""))
		if br != a and br != b:
			continue
		e.erase("bond")
		e.erase("bond_race")
		e.exile = br
		var hc: Dictionary = w.camps[int(home[br])] if home.has(br) else {}
		e.exil = {"x": float(hc.get("x", e.pos.x)), "z": float(hc.get("z", e.pos.z))}
		e.camp = null
		e.angry = 0.0
		n += 1
	if n > 0:
		w.msg("El tratado libera a %d esclavos" % n)
	return n


static func _log(s: Dictionary, w, txt: String) -> void:
	(s.log as Array).append({"n": txt, "t": w.T})
	if (s.log as Array).size() > 12:
		(s.log as Array).pop_front()


static func _pacts(w, s: Dictionary, d: float) -> void:
	for k in (s.pact as Dictionary).keys():
		var p: Dictionary = s.pact[k]
		var ab: PackedStringArray = String(k).split("|")
		var a: String = ab[0]
		var b: String = ab[1]
		var cap: float = {"truce": 0.0, "peace": 45.0, "alliance": 100.0}[String(p.k)]
		s.rel[k] = minf(maxf(float(s.rel[k]), -100.0) + 0.03 * d, maxf(cap, float(s.rel[k])))
		if w.T >= float(p.until):
			var kind := String(p.k)
			var r := float(s.rel[k])
			if kind == "alliance" and r >= 40.0:
				p.until = w.T + ALLY_T
				w.msg("La alianza entre %s y %s se renueva" % [_name(a), _name(b)])
			elif kind == "peace" and r >= FRIEND:
				p.until = w.T + PEACE_T
			elif kind == "alliance":
				make_pact(w, a, b, "peace", -1.0, true)
				_news(w, "La alianza entre %s y %s se enfría: queda la paz" % [_name(a), _name(b)], a)
			else:
				s.pact.erase(k)
				refresh(w, a, b)
				_bump(s)
				_news(w, "Termina %s entre %s y %s" % [{"truce": "la tregua", "peace": "la paz"}[kind], _name(a), _name(b)], a)
				s.cd[k] = w.T + 60.0 # una tregua que acaba deja ocasión de proponer la paz enseguida
	# los aliados comparten enemigos: la relación con el enemigo de un aliado baja despacio
	for k in (s.pact as Dictionary).keys():
		if String(s.pact[k].k) != "alliance":
			continue
		var ab2: PackedStringArray = String(k).split("|")
		for pair in [[ab2[0], ab2[1]], [ab2[1], ab2[0]]]:
			for c in FAC:
				if c != pair[0] and c != pair[1] and at_war(pair[1], c) and not at_peace(w, pair[0], c):
					add(w, pair[0], c, -0.15 * d / CHECK)


# ======================================================================= ayuda en combate y marchas
## Cada CHECK s: los aliados cercanos a una pelea acuden a ayudar (o.ahelp = id del enemigo).
static func _help_scan(w, s: Dictionary) -> void:
	var any := false
	for k in s.pact:
		if String(s.pact[k].k) == "alliance":
			any = true
			break
	if not any:
		return
	var R = _rw()
	var fighters: Array = []
	for o in w.ents:
		if not o.gone and not o.dead and String(o.get("rwe", "")) != "":
			fighters.append(o)
	var n := 0
	for o in fighters:
		var f: String = R.fac_of(o)
		var al := allies_of(w, f)
		if al.is_empty():
			continue
		var foe = w.find_ent(String(o.rwe))
		if foe == null or foe.gone or foe.dead:
			continue
		for x in w.ents:
			if n >= 4:
				return
			if x.gone or x.dead or x == o or x.tame or not (x.has("rwp") or x.has("rwd") or x.has("rwg")):
				continue
			if not al.has(R.fac_of(x)) or String(x.get("rwe", "")) != "" or x.has("ahelp") or not R._target_ok(foe):
				continue
			if JS.hypot(x.pos.x - o.pos.x, x.pos.z - o.pos.z) > HELP_R:
				continue
			x.ahelp = String(foe.id)
			x.ahelp_t = w.T + HELP_T
			x.rwd = x.get("rwd", "aliado")
			x.rwd_t = w.T
			n += 1
			R.say(w, x, "¡Por nuestros aliados %s!" % [_name(f).replace("los ", "").replace("las ", "")])
			on_help(w, R.fac_of(x), f, 1)
			add(w, R.fac_of(x), R.fac_of(foe), -1.0)


## RW.ai: el enemigo al que acude un aliado (o null y se le quita la marca).
static func helper_target(w, o: Dictionary):
	var e = w.find_ent(String(o.get("ahelp", ""))) if float(o.get("ahelp_t", 0.0)) > w.T else null
	if e == null or e.gone or e.dead or JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) > HELP_R + 40.0:
		o.erase("ahelp")
		return null
	return e


## launch_raid: guerreros extra que aportan los aliados de `race` (y la Torre si la corrompió con «ayuda»).
static func raid_help(w, race: String, target: String) -> int:
	var n := 0
	var R = _rw()
	for f in allies_of(w, race):
		if f != target and R.holdings(w, f) > 0:
			n += 2
	var c: Dictionary = st(w).cor.get(race, {})
	if not c.is_empty() and String(c.get("offer", "")) == "ayuda":
		n += 2
	if n > 0 and R.near_player(w, _home_xz(w, race).x, _home_xz(w, race).y, 350.0):
		w.msg("%s marchan juntos con sus aliados contra %s" % [R.cap_first(_name(race)), _name(target)])
	return mini(n, 4)


# ======================================================================= enviados
static func common_enemy(a: String, b: String) -> bool:
	for c in FAC:
		if c != a and c != b and at_war(a, c) and at_war(b, c):
			return true
	return false


static func wars_of(a: String) -> int:
	var n := 0
	for c in FAC:
		if c != a and at_war(a, c):
			n += 1
	return n


## Cansancio de guerra de una raza: sin bases, pocas bases, muchos frentes.
static func weary(w, race: String) -> float:
	var R = _rw()
	var h: int = R.holdings(w, race)
	var d := 0.0
	if h == 0:
		d += 0.3
	elif h == 1:
		d += 0.15
	d += 0.07 * float(mini(3, wars_of(race)))
	d += 0.05 * float(mini(3, int(st(w).lostn.get(race, 0))))
	return d


## Objetivo natural de una conversación entre a y b según su estado ("" = nada que proponer).
static func goal_for(w, a: String, b: String) -> String:
	var kind := String(pact_of(w, a, b).get("k", ""))
	match kind:
		"alliance":
			return ""
		"peace":
			return "alliance" if common_enemy(a, b) and rel(w, a, b) >= 35.0 else ""
		"truce":
			return "peace"
	return "truce" if at_war(a, b) else "peace"


## Probabilidad de aceptar de `to` ante la propuesta de `from`.
static func accept_p(w, from: String, to: String, goal: String, bonus: float = 0.0) -> float:
	var r := rel(w, from, to)
	var p := 0.3 + r / 150.0 + weary(w, to) + (0.15 if common_enemy(from, to) else 0.0) + bonus
	if goal == "alliance":
		p -= 0.15
	return clampf(p, 0.02, 0.95)


## Resultado de una conversación: "ok" | "no" | "insult" (hash del id: sin w.rnd).
static func decide(w, e: Dictionary) -> String:
	var id := String(e.id)
	var p := accept_p(w, String(e.from), String(e.to), String(e.goal), float(e.get("bonus", 0.0)))
	if _h(id, 1) < p:
		return "ok"
	var r := rel(w, String(e.from), String(e.to))
	if r < 30.0 and _h(id, 2) < 0.2:
		return "insult"
	return "no"


static func _nid(s: Dictionary) -> String:
	s.nid = int(s.nid) + 1
	return "dp%d" % int(s.nid)


static func env_between(s: Dictionary, a: String, b: String) -> bool:
	for e in s.env:
		if key(String(e.from), String(e.to)) == key(a, b) and not bool(e.get("sh", false)):
			return true
	return false


static func _find(s: Dictionary, id: String):
	for e in s.env:
		if String(e.id) == id:
			return e
	return null


## Manda un enviado de `from` a `to`. goal: "" = el natural. opt: bonus, force ("ok"/"no"/"insult"), sh (Torre),
## ox/oz/gx/gz (origen y destino), offer, lvl. Devuelve el enviado o {} si no se puede.
static func send_envoy(w, from: String, to: String, goal: String = "", opt: Dictionary = {}) -> Dictionary:
	var s := st(w)
	var R = _rw()
	var rs: Dictionary = R.st(w)
	var sh: bool = bool(opt.get("sh", false))
	var o := Vector2.ZERO
	var g := Vector2.ZERO
	var lvl := 20
	if opt.has("ox"):
		o = Vector2(float(opt.ox), float(opt.oz))
	elif rs.home.has(from) and R.holdings(w, from) > 0:
		var fc: Dictionary = w.camps[int(rs.home[from])]
		o = R.gate_out(w, int(rs.home[from]), 6.0)
		lvl = int(fc.get("lvl", 20))
	else:
		return {}
	if opt.has("gx"):
		g = Vector2(float(opt.gx), float(opt.gz))
	else:
		var bd := INF
		var tc := -1
		for i in w.camps.size():
			if R.owner(w, i) != to:
				continue
			var dd := Vector2(float(w.camps[i].x), float(w.camps[i].z)).distance_to(o)
			if dd < bd:
				bd = dd
				tc = i
		if tc < 0 or bd > RANGE:
			return {}
		g = R.gate_out(w, tc, 8.0)
	var gl := goal if goal != "" else goal_for(w, from, to)
	if gl == "":
		return {}
	var mid: Vector2 = R._dry(w, o.lerp(g, 0.5), o) if not sh else o.lerp(g, 0.5)
	var e := {"id": _nid(s), "from": from, "to": to, "goal": gl, "x": o.x, "z": o.y, "ox": o.x, "oz": o.y, "gx": g.x, "gz": g.y,
		"pts": [mid, g], "wi": 0, "st": "go", "t": 0.0, "phys": false, "eid": "", "rid": "", "out": "", "said": -1, "sh": sh,
		"lvl": int(opt.get("lvl", lvl)), "bonus": float(opt.get("bonus", 0.0)), "force": String(opt.get("force", "")),
		"offer": String(opt.get("offer", ""))}
	s.env.append(e)
	s.cd[key(from, to)] = w.T + ENV_CD
	_bump(s)
	return e


## El jugador lleva un mensaje de `a` a `b`: sube la relación y sale un enviado enseguida (con ayuda del mensajero).
static func carry(w, a: String, b: String) -> Dictionary:
	add(w, a, b, 12.0, "mensaje")
	add(w, PLAYER, a, 4.0)
	add(w, PLAYER, b, 4.0)
	return send_envoy(w, a, b, "", {"bonus": 0.25})


static func _target_goal(e: Dictionary) -> Vector2:
	return Vector2(float(e.ox), float(e.oz)) if String(e.st) == "back" else Vector2(float(e.gx), float(e.gz))


static func _step(e: Dictionary, g: Vector2, spd: float, dt: float) -> bool:
	var dx := g.x - float(e.x)
	var dz := g.y - float(e.z)
	var l := JS.hypot(dx, dz)
	if l < ARRIVE:
		return true
	var k := minf(l, spd * dt) / l
	e.x = float(e.x) + dx * k
	e.z = float(e.z) + dz * k
	return false


static func _spawn_env(w, s: Dictionary, e: Dictionary) -> Dictionary:
	var kind := "caballero_espectral" if bool(e.sh) else String(_rw().kind_for(String(e.from), "gue"))
	var o: Dictionary = _mobs().mk_mob(w, kind, float(e.x), float(e.z), null, {"lvl": int(e.lvl), "rar": 0})
	o.dpl = String(e.id)
	o.dpsh = bool(e.sh)
	o.dprace = String(e.from)
	o.guard = "life"
	o.lf = {"g": "dpl", "ext": true, "hu": 0.0, "th": 0.0, "fa": 0.0, "t0": w.T}
	o.angry = 0.0
	s.refs[String(o.id)] = o
	return o


static func _ent(w, s: Dictionary, eid: String) -> Array:
	var o = s.refs.get(eid)
	if o == null:
		return [null, false]
	if o.gone or o.dead:
		s.refs.erase(eid)
		return [null, float(o.hp) <= 0.0]
	return [o, false]


static func _demat(w, s: Dictionary, e: Dictionary) -> void:
	var o = s.refs.get(String(e.eid))
	if o != null and not o.gone:
		_mobs().remove_ent(w, o)
	s.refs.erase(String(e.eid))
	e.phys = false
	e.eid = ""


## Quien parlamenta en el destino: una criatura de la raza (o del destino) cerca del punto.
static func _receiver(w, e: Dictionary):
	var R = _rw()
	var best = null
	var bd := 40.0
	for o in w.ents:
		if o.gone or o.dead or o.has("dpl") or o.get("perch") != null or String(o.get("cap", "")) != "":
			continue
		if R.fac_of(o) != String(e.to):
			continue
		var d := JS.hypot(o.pos.x - float(e.gx), o.pos.z - float(e.gz))
		if d < bd:
			bd = d
			best = o
	return best


static func _say(w, o, text: String, e: Dictionary) -> void:
	if o != null:
		_rw().say(w, o, text, "#d8c8ff" if bool(e.sh) else "")


static func _lines(e: Dictionary) -> Array:
	var ask: Array = ASK.get(String(e.goal), ASK.truce)
	var id := String(e.id)
	var ans: Array
	match String(e.out):
		"ok":
			ans = SH_YES if bool(e.sh) else YES
		"insult":
			ans = INSULT
		_:
			ans = SH_NO if bool(e.sh) else NO
	return [[0.0, "env", String(ask[int(_h(id, 3) * ask.size()) % ask.size()])],
		[3.5, "rec", String(WAIT[int(_h(id, 4) * WAIT.size()) % WAIT.size()])],
		[7.0, "rec", String(ans[int(_h(id, 5) * ans.size()) % ans.size()])]]


static func _killed_say(w, e: Dictionary) -> void:
	if bool(e.sh):
		w.msg("Has abatido al emisario de la Sombra: no cerrará su trato")
	else:
		w.msg("Has abatido al enviado de %s" % _name(String(e.from)))


static func _envoy_killed(w, o: Dictionary, kf: String) -> void:
	var s := st(w)
	var e = _find(s, String(o.dpl))
	if e == null:
		return
	s.env.erase(e)
	s.refs.erase(String(o.id))
	_bump(s)
	_killed_say(w, e)
	if bool(e.sh):
		_cor().on_stopped(w, e, kf)
		return
	var from := String(e.from)
	var to := String(e.to)
	if kf == PLAYER:
		add(w, PLAYER, from, -3.0)
		add(w, PLAYER, to, 6.0) # defendió al que recibía... o al menos no lo traicionó
	elif FAC.has(kf):
		add(w, kf, from, -10.0)
	if kf == to or kf == PLAYER:
		add(w, from, to, -25.0, "asesinato de un enviado")
		if at_peace(w, from, to):
			break_pact(w, from, to, to, "enviado asesinado")


static func _env_tick(w, s: Dictionary, e: Dictionary, dt: float) -> void:
	e.t = float(e.t) + dt
	var R = _rw()
	if bool(e.phys):
		var r := _ent(w, s, String(e.eid))
		if r[0] == null:
			e.phys = false
			e.eid = ""
			if r[1]: # abatido (on_kill ya lo ha quitado; esto cubre muertes que no pasaron por on_kill)
				s.env.erase(e)
				_killed_say(w, e)
				if bool(e.sh):
					_cor().on_stopped(w, e, PLAYER)
				return
		else:
			var o: Dictionary = r[0]
			e.x = o.pos.x
			e.z = o.pos.z
			if not R.near_player(w, o.pos.x, o.pos.z, DEMAT_R):
				_demat(w, s, e)
	var g := _target_goal(e)
	var spd := ENV_SPD * (1.3 if bool(e.sh) else 1.0)
	var arrived := JS.hypot(g.x - float(e.x), g.y - float(e.z)) < ARRIVE + 1.5
	if not bool(e.phys):
		if String(e.st) in ["go", "back"]:
			arrived = _step(e, g, spd, dt)
		if R.near_player(w, float(e.x), float(e.z), MAT_R) and w.spawning:
			var o2 := _spawn_env(w, s, e)
			e.phys = true
			e.eid = String(o2.id)
	match String(e.st):
		"go":
			if arrived:
				e.st = "talk"
				e.t = 0.0
				e.said = -1
				e.out = String(e.force) if String(e.force) != "" else (_cor().decide(w, e) if bool(e.sh) else decide(w, e))
				if R.near_player(w, float(e.x), float(e.z), 220.0):
					w.msg("Un enviado de %s llega a parlamentar" % _name(String(e.from)) if not bool(e.sh) else "Un emisario de la Torre llega a parlamentar")
		"talk":
			var ln := _lines(e)
			for i in ln.size():
				if float(e.t) >= float(ln[i][0]) and int(e.said) < i:
					e.said = i
					var spk = w.find_ent(String(e.eid)) if bool(e.phys) else null
					if String(ln[i][1]) == "rec":
						spk = _receiver(w, e)
					_say(w, spk, String(ln[i][2]), e)
			if float(e.t) >= TALK_T:
				_resolve(w, s, e)
				e.st = "back"
				e.t = 0.0
		"back":
			if arrived or float(e.t) > 600.0:
				if bool(e.phys):
					_demat(w, s, e)
				s.env.erase(e)
				_bump(s)


static func _resolve(w, s: Dictionary, e: Dictionary) -> void:
	var from := String(e.from)
	var to := String(e.to)
	if bool(e.sh):
		_cor().resolve(w, e)
		return
	var out := String(e.out)
	if out == "ok":
		var goal := String(e.goal)
		# subir de nivel: una alianza pide paz primero
		make_pact(w, from, to, goal)
	elif out == "insult":
		add(w, from, to, -15.0, "insulto")
		if not at_war(from, to):
			set_rel(w, from, to, minf(rel(w, from, to), -65.0))
			_news(w, "%s insultan a los enviados de %s: ¡es la guerra!" % [_rw().cap_first(_name(to)), _name(from)], to)
		else:
			w.msg("%s insultan a los enviados de %s" % [_rw().cap_first(_name(to)), _name(from)])
	else:
		add(w, from, to, -3.0, "rechazo")
		w.msg("%s rechazan la propuesta de %s" % [_rw().cap_first(_name(to)), _name(from)])


## Cada DISPATCH_T s una raza propone algo a otra (rota por los pares).
static func _dispatch(w, s: Dictionary) -> void:
	if (s.env as Array).size() >= MAX_ENV:
		return
	var R = _rw()
	var n := ENVOY_FAC.size()
	for step in n * n:
		var idx := (int(s.rot) + step) % (n * n)
		var a: String = ENVOY_FAC[idx / n]
		var b: String = ENVOY_FAC[idx % n]
		if a == b or R.holdings(w, a) == 0 or R.holdings(w, b) == 0 or corrupted(w, a) or corrupted(w, b):
			continue
		if float(s.cd.get(key(a, b), 0.0)) > w.T or env_between(s, a, b):
			continue
		if goal_for(w, a, b) == "":
			continue
		# a propone: más ganas cuanto más cansada o más amenazada está
		var want := 0.3 + weary(w, a) + (0.2 if common_enemy(a, b) else 0.0)
		if _h("%s%s%d" % [a, b, int(w.T / DISPATCH_T)], 6) > want:
			continue
		if not send_envoy(w, a, b).is_empty():
			s.rot = idx + 1
			return
	s.rot = int(s.rot) + 1


# ======================================================================= bucle
static func tick(w, dt: float) -> void:
	if not load("res://scripts/net/coop.gd").auth(w):
		return
	var s := st(w)
	for e in (s.env as Array).duplicate():
		_env_tick(w, s, e, dt)
	s.acc = float(s.acc) + dt
	if float(s.acc) < CHECK:
		return
	var d := float(s.acc)
	s.acc = 0.0
	_pacts(w, s, d)
	s.dcd = float(s.dcd) - d
	if float(s.dcd) <= 0.0:
		s.dcd = DISPATCH_T
		_dispatch(w, s)
	_help_scan(w, s)
	_cor().tick(w, d)


## npc_life.gd ctl: el enviado anda hasta su destino y habla; los jinetes de wyvern de la Torre (swr) los lleva shadow_wyverns.gd.
static func ctl(w, o: Dictionary, dt: float, t: float):
	if o.has("swr"):
		return load("res://scripts/sim/shadow_wyverns.gd").ctl(w, o, dt, t)
	var s := st(w)
	var e = _find(s, String(o.get("dpl", "")))
	if e == null:
		return [0.0, 0.0, 0.0, false]
	if not _life().calm(o):
		return null
	o.af = 0
	if String(e.st) == "talk":
		o.face = atan2(float(e.gx) - o.pos.x, float(e.gz) - o.pos.z)
		if JS.hypot(float(e.gx) - o.pos.x, float(e.gz) - o.pos.z) < ARRIVE + 2.0:
			return [0.0, 0.0, 0.0, true]
	var g := _target_goal(e)
	var dx: float = g.x - o.pos.x
	var dz: float = g.y - o.pos.z
	var l := JS.hypot(dx, dz)
	if l < 0.5:
		return [0.0, 0.0, 0.0, false]
	var dr: Vector2 = Mounts._clear_dir(w, o, dx / l, dz / l)
	return [dr.x, dr.y, ENV_SPD * (1.3 if bool(e.sh) else 1.0), false]


# ======================================================================= presentación
static func pair_text(w, a: String, b: String) -> String:
	var R = _rw()
	var r := rel(w, a, b)
	var p := pact_of(w, a, b)
	var lv := level(r)
	if not p.is_empty():
		lv = "%s (%ds)" % [NAMES[String(p.k)], int(maxf(0.0, float(p.until) - w.T))]
	elif R.hostile(a, b) and lv in ["neutral", "amistoso", "aliado"]:
		lv = "hostil"
	return "%s – %s: %s [%d]" % [String(R.SHORT.get(a, a)), String(R.SHORT.get(b, b)), lv, int(r)]


## Líneas para /diplomacia y el panel de guerra: una por par con pacto o relación notable, y los enviados en camino.
static func status_lines(w) -> Array:
	var s := st(w)
	var out: Array = []
	for i in FAC.size():
		for j in range(i + 1, FAC.size()):
			out.append(pair_text(w, FAC[i], FAC[j]))
	var R = _rw()
	var pl := []
	for f in FAC:
		var r := rel(w, PLAYER, f)
		if absf(r) >= 1.0:
			pl.append("%s %d" % [String(R.SHORT.get(f, f)), int(r)])
	if not pl.is_empty():
		out.append("Con el jugador: " + ", ".join(pl))
	for e in s.env:
		out.append("Enviado de %s a %s (%s)" % [String(R.SHORT.get(String(e.from), String(e.from))), String(R.SHORT.get(String(e.to), String(e.to))), String(GOAL_TXT.get(String(e.goal), ""))])
	for r in s.cor:
		out.append("%s: bajo la Sombra de la Torre" % R.cap_first(String(R.SHORT.get(r, r))))
	return out




# ======================================================================= guardado y red
static func save_data(w) -> Dictionary:
	var s := st(w)
	var pact := {}
	for k in s.pact:
		pact[k] = {"k": String(s.pact[k].k), "left": maxf(0.0, float(s.pact[k].until) - w.T)}
	var rl := {}
	for k in s.rel:
		rl[k] = snappedf(float(s.rel[k]), 0.01)
	return {"v": 1, "rel": rl, "pact": pact, "lostn": (s.lostn as Dictionary).duplicate(), "cor": _cor().save_data(w), "neut": load("res://scripts/sim/neutrals.gd").save_data(w)}


## Tolerante: claves o valores desconocidos se saltan.
static func load_data(w, d) -> void:
	if not (d is Dictionary):
		return
	var s := st(w)
	var rl = d.get("rel")
	if rl is Dictionary:
		for k in rl:
			if s.rel.has(String(k)) and (rl[k] is float or rl[k] is int) and is_finite(float(rl[k])):
				s.rel[String(k)] = clampf(float(rl[k]), -100.0, 100.0)
	s.pact = {}
	var pc = d.get("pact")
	if pc is Dictionary:
		for k in pc:
			var p = pc[k]
			if s.rel.has(String(k)) and p is Dictionary and NAMES.has(String(p.get("k", ""))) and (p.get("left") is float or p.get("left") is int) and is_finite(float(p.left)):
				s.pact[String(k)] = {"k": String(p.k), "until": w.T + clampf(float(p.left), 0.0, ALLY_T * 2.0), "t0": w.T}
	var ln = d.get("lostn")
	if ln is Dictionary:
		for k in ln:
			if FAC.has(String(k)) and (ln[k] is int or ln[k] is float):
				s.lostn[String(k)] = clampi(int(ln[k]), 0, 20)
	_cor().load_data(w, d.get("cor"))
	load("res://scripts/sim/neutrals.gd").load_data(w, d.get("neut")) # reputación de los compañeros
	for i in FAC.size():
		for j in range(i + 1, FAC.size()):
			refresh(w, FAC[i], FAC[j])
	_bump(s)


static func snapshot(w) -> Dictionary:
	var s := st(w)
	var rl := {}
	for k in s.rel:
		if String(k).contains(PLAYER): # tu reputación te llega aparte (neutrals.gd "nrep"): no la del anfitrión
			continue
		rl[k] = int(float(s.rel[k]))
	var pc := {}
	for k in s.pact:
		pc[k] = [String(s.pact[k].k), int(maxf(0.0, float(s.pact[k].until) - w.T))]
	return {"rel": rl, "pact": pc, "cor": (s.cor as Dictionary).keys()}


## Cliente: aplica lo que manda el anfitrión (solo para mostrar). Se valida todo.
static func apply_snapshot(w, d) -> void:
	if not (d is Dictionary):
		return
	var s := st(w)
	var rl = d.get("rel")
	if rl is Dictionary:
		for k in rl:
			if s.rel.has(String(k)) and (rl[k] is float or rl[k] is int):
				s.rel[String(k)] = clampf(float(rl[k]), -100.0, 100.0)
	s.pact = {}
	var pc = d.get("pact")
	if pc is Dictionary:
		for k in pc:
			var p = pc[k]
			if s.rel.has(String(k)) and p is Array and p.size() >= 2 and NAMES.has(str(p[0])) and (p[1] is float or p[1] is int) and is_finite(float(p[1])):
				s.pact[String(k)] = {"k": str(p[0]), "until": w.T + clampf(float(p[1]), 0.0, ALLY_T * 2.0), "t0": w.T}
	s.cor = {}
	var cr = d.get("cor")
	if cr is Array:
		for r in cr:
			if FAC.has(str(r)):
				s.cor[str(r)] = {"t": w.T, "offer": "", "grip": 100.0}
	for i in FAC.size():
		for j in range(i + 1, FAC.size()):
			refresh(w, FAC[i], FAC[j])
