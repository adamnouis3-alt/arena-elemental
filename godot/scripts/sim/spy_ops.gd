## Agenda espectral (petición del usuario; no está en la referencia): los seres espectrales (caballeros
## espectrales de la Torre Oscura, y los jinetes de sombra si existen) conspiran. Mandan EMISARIOS a los
## campamentos orcos; tras parlamentar, los orcos se alían con las sombras (pacto: orcos reclutados y un
## «orco curtido», orco_jefe de élite). Los campamentos aliados envían ESPÍAS (orco rastreador o goblin
## explorador, sigilosos: andan despacio y se agachan a vigilar) contra el campamento del jugador (sus
## construcciones) o contra otros campamentos. Un espía que vuelve INFORMA y eso desata una incursión contra el
## objetivo espiado: contra un campamento, una incursión de race_wars.gd (dueños, alianzas, conquista); contra el
## jugador, una PARTIDA orca que marcha hasta sus construcciones y ronda allí un rato.
## El jugador puede DESCUBRIR a los espías (a SPOT_D m con línea de visión; menos de noche, más si corren) y
## matarlos: un espía descubierto huye a casa a la carrera. Noticias en el HUD (race_wars.gd news) en español.
##
## Todo agente (emisario, espía, partida) es abstracto (un punto que avanza) y se MATERIALIZA como criatura de
## verdad a MAT_R m de un jugador (o.emis / o.spy / o.braid = id, o.guard = "life", o.lf.ext); a DEMAT_R m de
## todos vuelve a ser abstracto. npc_life.gd ctl() les da el control mientras están tranquilos.
## Estado: npc_life.gd st(w).spy; se guarda con la sección "life". Solo anfitrión. Azar: hash (npc_ai.gd hrand).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Mounts := preload("res://scripts/sim/mounts_common.gd")

const LIFE := "res://scripts/sim/npc_life.gd"
const RW := "res://scripts/sim/race_wars.gd"

const EMIS_KIND := "caballero_espectral"
const EMIS_FIRST := 240.0
const EMIS_CD := 600.0
const EMIS_SPD := 2.8
const PARLEY_T := 35.0
const PACT_N := 3
const SPY_FIRST := 90.0
const SPY_CD := 420.0
const MAX_SPIES := 2
const SPY_SPD := 2.4
const SPY_RANGE := 650.0
const WATCH_T := 50.0
const WATCH_D := 30.0
const SPOT_D := 24.0
const SPOT_T := 0.25
const MAT_R := 110.0
const DEMAT_R := 135.0
const BRAID_SPD := 2.4
const BRAID_N := 4
const SIEGE_T := 240.0
const ARRIVE := 3.0
const ELITE := "orco_jefe"
const ELITE_NAME := "Orco curtido"


static func _life():
	return load(LIFE)


static func _rw():
	return load(RW)


static func _mobs():
	return load("res://scripts/sim/mobs.gd")


static func _h(key: String, salt: int) -> float:
	return NpcAI.hrand({"id": key}, salt)


static func st(w) -> Dictionary:
	var L: Dictionary = _life().st(w)
	if not L.has("spy"):
		L.spy = {"emis": null, "ecd": EMIS_FIRST, "pacts": {}, "ops": [], "braids": [], "nid": 0, "refs": {}, "spot": 0.0, "bnews": -1e9}
	return L.spy


static func _nid(s: Dictionary, p: String) -> String:
	s.nid = int(s.nid) + 1
	return "%s%d" % [p, int(s.nid)]


static func near_player(w, x: float, z: float, r: float) -> bool:
	for q in w.plist():
		if JS.hypot(q.pos.x - x, q.pos.z - z) < r:
			return true
	return false


# ======================================================================= lugares
## Centro de las construcciones del jugador (2 piezas o más), o null.
static func base_pos(w):
	var B = load("res://scripts/sim/building.gd")
	var ps: Dictionary = B.pieces(w)
	if ps.size() < 2:
		return null
	var sx := 0.0
	var sz := 0.0
	for q in ps.values():
		sx += float(q.x)
		sz += float(q.z)
	return Vector2(sx / ps.size(), sz / ps.size())


## Origen de los espectros: la Torre Oscura (landmarks.gd), si no un rincón lejano.
static func origin(w) -> Vector2:
	var L: Dictionary = load("res://scripts/world/landmarks.gd").tower(w)
	if not L.is_empty() and L.has("keep"):
		return Vector2(float(L.keep.x), float(L.keep.z))
	return Vector2(-Terrain.HALF + 70.0, Terrain.HALF - 70.0)


static func orc_camps(w) -> Array:
	var a: Array = []
	for i in w.camps.size():
		if _rw().owner(w, i) == "orco" and not bool(w.camps[i].get("cleared", false)):
			a.append(i)
	return a


static func pacted(w, i: int) -> bool:
	return st(w).pacts.has(str(i))


# ======================================================================= ritmo abstracto (npc_life.gd)
static func abstract(w, dt: float) -> void:
	if w.camps.is_empty():
		return
	var s := st(w)
	s.ecd = float(s.ecd) - dt
	if s.emis == null and float(s.ecd) <= 0.0:
		s.ecd = EMIS_CD
		send_emissary(w)
	# un campamento pactado que ya no es orco pierde el pacto
	for k in s.pacts.keys():
		if _rw().owner(w, int(k)) != "orco":
			s.pacts.erase(k)
	for k in s.pacts.keys():
		var p: Dictionary = s.pacts[k]
		if w.T < float(p.get("scd", 0.0)):
			continue
		p.scd = w.T + SPY_CD * (0.8 + 0.4 * _h(str(k), int(w.T)))
		if (s.ops as Array).size() < MAX_SPIES:
			send_spy(w, int(k))


## Un emisario sale de la torre hacia el campamento orco sin pacto más cercano. Devuelve la operación o null.
static func send_emissary(w, to: int = -1):
	var s := st(w)
	if s.emis != null:
		return null
	var o := origin(w)
	if to < 0:
		var bd := INF
		for i in orc_camps(w):
			if pacted(w, i):
				continue
			var d := Vector2(float(w.camps[i].x), float(w.camps[i].z)).distance_to(o)
			if d < bd:
				bd = d
				to = i
	if to < 0:
		return null
	var e := {"id": _nid(s, "em"), "to": to, "x": o.x, "z": o.y, "ox": o.x, "oz": o.y, "st": "go", "t": 0.0, "phys": false, "eid": ""}
	s.emis = e
	return e


## Un espía sale del campamento pactado i: contra la base del jugador (si la hay cerca) o un campamento hostil.
static func send_spy(w, i: int, force_tk: String = ""):
	var s := st(w)
	var c: Dictionary = w.camps[i]
	var from: Vector2 = _rw().gate_out(w, i, 6.0)
	var id := _nid(s, "sp")
	var tk := ""
	var ti := -1
	var tgt := Vector2.ZERO
	var bp = base_pos(w)
	if force_tk != "camp" and bp is Vector2 and (bp as Vector2).distance_to(from) < SPY_RANGE and (force_tk == "base" or _h(id, 3) < 0.6):
		tk = "base"
		tgt = bp
	else:
		var bd := INF
		for j in w.camps.size():
			if j == i or not _rw().hostile("orco", _rw().owner(w, j)):
				continue
			var d := Vector2(float(w.camps[j].x), float(w.camps[j].z)).distance_to(from)
			if d < bd and d < SPY_RANGE:
				bd = d
				ti = j
		if ti < 0:
			return null
		tk = "camp"
		tgt = Vector2(float(w.camps[ti].x), float(w.camps[ti].z))
	var away := (from - tgt).normalized() if from.distance_to(tgt) > 1.0 else Vector2(0, 1)
	var rd: float = float(w.camps[ti].get("R", 20.0)) if ti >= 0 else 0.0
	away = away.rotated((_h(id, 4) - 0.5) * 1.2)
	var wp := tgt + away * (WATCH_D + rd)
	var op := {"id": id, "from": i, "fx": from.x, "fz": from.y, "tk": tk, "ti": ti, "tx": tgt.x, "tz": tgt.y, "wx": wp.x, "wz": wp.y,
		"x": from.x, "z": from.y, "st": "go", "t": 0.0, "phys": false, "eid": "", "seen": false,
		"kind": "orco_exp" if _h(id, 5) < 0.7 else "gob_exp", "lvl": maxi(1, int(c.get("lvl", 10)) - 4)}
	s.ops.append(op)
	return op


# ======================================================================= por fotograma (npc_life.gd tick)
static func tick(w, dt: float) -> void:
	var s := st(w)
	if s.emis != null:
		_emis_tick(w, s, s.emis, dt)
	for op in (s.ops as Array).duplicate():
		_spy_tick(w, s, op, dt)
	for b in (s.braids as Array).duplicate():
		_braid_tick(w, s, b, dt)
	s.spot = float(s.spot) - dt
	if float(s.spot) <= 0.0:
		s.spot = SPOT_T
		_spotting(w, s)


## Ritmo lento: los reclutas de los campamentos pactados llevan la marca y hay un orco curtido.
static func slow(w) -> void:
	var s := st(w)
	for k in s.pacts:
		var i := int(k)
		if i < 0 or i >= w.camps.size():
			continue
		var c: Dictionary = w.camps[i]
		if not bool(c.get("pop", false)):
			continue
		var p: Dictionary = s.pacts[k]
		var marked := 0
		var elite = null
		for o in w.ents:
			if o.gone or o.dead or o.get("camp") == null or int(o.camp) != i:
				continue
			if o.get("shd", false):
				marked += 1
			if o.get("cur", false):
				elite = o
		if elite == null and w.spawning:
			var f = c.get("fire")
			var x: float = float(f.x) + 2.5 if f is Dictionary else float(c.x)
			var z: float = float(f.z) if f is Dictionary else float(c.z)
			elite = _mobs().mk_mob(w, ELITE, x, z, null, {"lvl": int(c.get("lvl", 10)) + 2, "rar": 1})
			elite.camp = i
			elite.home = {"x": x, "z": z}
			elite.cur = true
			elite.shd = true
			elite.vn = ELITE_NAME
			marked += 1
		if marked < int(p.get("n", PACT_N)):
			for o in w.ents:
				if marked >= int(p.get("n", PACT_N)):
					break
				if o.gone or o.dead or o.get("camp") == null or int(o.camp) != i or o.get("shd", false) or o.get("king", false):
					continue
				o.shd = true
				marked += 1


# ---------------------------------------------------------------- materializar
static func _spawn(w, kind: String, x: float, z: float, lvl: int, tag: String, id: String) -> Dictionary:
	var o: Dictionary = _mobs().mk_mob(w, kind, x, z, null, {"lvl": lvl, "rar": 0})
	o[tag] = id
	o.guard = "life"
	o.lf = {"g": tag, "ext": true, "hu": 0.0, "th": 0.0, "fa": 0.0, "t0": w.T}
	st(w).refs[String(o.id)] = o
	return o


## La entidad de un agente: [entidad o null, muerta]. Una entidad quitada con vida es solo que se ha alejado.
static func _ent(w, s: Dictionary, eid: String) -> Array:
	var o = s.refs.get(eid)
	if o == null:
		return [null, false]
	if o.gone or o.dead:
		s.refs.erase(eid)
		return [null, float(o.hp) <= 0.0]
	return [o, false]


static func _demat(w, s: Dictionary, op: Dictionary) -> void:
	var o = s.refs.get(String(op.eid))
	if o != null and not o.gone:
		_mobs().remove_ent(w, o)
	s.refs.erase(String(op.eid))
	op.phys = false
	op.eid = ""


static func _step(op: Dictionary, tx: float, tz: float, spd: float, dt: float) -> bool:
	var dx: float = tx - float(op.x)
	var dz: float = tz - float(op.z)
	var l := JS.hypot(dx, dz)
	if l < ARRIVE:
		return true
	var k := minf(l, spd * dt) / l
	op.x = float(op.x) + dx * k
	op.z = float(op.z) + dz * k
	return false


# ---------------------------------------------------------------- emisario
static func _emis_goal(w, e: Dictionary) -> Vector2:
	if String(e.st) == "back":
		return Vector2(float(e.ox), float(e.oz))
	var c: Dictionary = w.camps[int(e.to)]
	if c.get("gate_pos") is Dictionary: # parlamenta delante de la puerta (no cruza la empalizada)
		return _rw().gate_out(w, int(e.to), 7.0)
	var f = c.get("fire")
	if f is Dictionary:
		return Vector2(float(f.x), float(f.z)) + Vector2(0.0, 4.0)
	return Vector2(float(c.x), float(c.z))


static func _emis_tick(w, s: Dictionary, e: Dictionary, dt: float) -> void:
	var to := int(e.to)
	if to < 0 or to >= w.camps.size() or _rw().owner(w, to) != "orco":
		e.st = "back"
	e.t = float(e.t) + dt
	if bool(e.phys):
		var r := _ent(w, s, String(e.eid))
		if r[0] == null:
			e.phys = false
			e.eid = ""
			if r[1]: # abatido
				s.emis = null
				s.ecd = EMIS_CD
				w.msg("Has abatido al emisario espectral: no sellará su alianza")
				return
		else:
			var o: Dictionary = r[0]
			e.x = o.pos.x
			e.z = o.pos.z
			if not near_player(w, o.pos.x, o.pos.z, DEMAT_R):
				_demat(w, s, e)
	var g := _emis_goal(w, e)
	var arrived := JS.hypot(g.x - float(e.x), g.y - float(e.z)) < ARRIVE + 1.5
	if not bool(e.phys):
		arrived = _step(e, g.x, g.y, EMIS_SPD, dt)
		if near_player(w, float(e.x), float(e.z), MAT_R) and w.spawning:
			var lvl: int = int(w.camps[to].get("lvl", 20)) if to >= 0 and to < w.camps.size() else 20
			var o2 := _spawn(w, EMIS_KIND, float(e.x), float(e.z), lvl, "emis", String(e.id))
			e.phys = true
			e.eid = String(o2.id)
	match String(e.st):
		"go":
			if arrived:
				e.st = "parley"
				e.t = 0.0
				var c: Dictionary = w.camps[to]
				load("res://scripts/audio/sfx.gd").play(w, "spectral_wail", Vector3(float(e.x), Terrain.ground(float(e.x), float(e.z)) + 1.5, float(e.z)))
				_life().news(w, "Un emisario espectral ha llegado a %s" % _rw().camp_name(w, to), "delfo", float(c.x), float(c.z))
				_call_parley(w, s, e)
		"parley":
			if int(e.t * 2.0) != int((float(e.t) - dt) * 2.0):
				_call_parley(w, s, e)
			if float(e.t) >= PARLEY_T:
				pact(w, to)
				e.st = "back"
				e.t = 0.0
		"back":
			if arrived or (not bool(e.phys) and float(e.t) > 900.0):
				if bool(e.phys):
					_demat(w, s, e)
				s.emis = null


## Los orcos del campamento poblado salen a escuchar al emisario (npc_life.gd objetivo parley).
static func _call_parley(w, s: Dictionary, e: Dictionary) -> void:
	if not bool(e.phys):
		return
	var n := 0
	for o in w.ents:
		if n >= 4:
			break
		if o.gone or o.dead or o.get("camp") == null or int(o.camp) != int(e.to) or o.get("perch") != null:
			continue
		var lf = o.get("lf")
		if not (lf is Dictionary) or not _life().calm(o):
			continue
		n += 1
		if String(lf.g) == "parley":
			continue
		if bool(lf.get("sl", false)):
			_life().wake(w, o)
		_life()._start(w, o, lf, "parley")
		lf.g = "parley"
		lf.ew = String(e.eid)


## Pacto: el campamento orco i sirve a las sombras (reclutas, un orco curtido, espías).
static func pact(w, i: int) -> void:
	var s := st(w)
	var k := str(i)
	var p: Dictionary = s.pacts.get(k, {"n": 0})
	p.n = mini(int(p.get("n", 0)) + PACT_N, 8)
	p.t = w.T
	p.scd = w.T + SPY_FIRST
	s.pacts[k] = p
	var c: Dictionary = w.camps[i]
	_life().news(w, "Los orcos de %s se han aliado con las sombras" % _rw().camp_name(w, i), "delfo", float(c.x), float(c.z))


# ---------------------------------------------------------------- espías
static func _spy_goal(op: Dictionary) -> Vector2:
	match String(op.st):
		"go":
			return Vector2(float(op.wx), float(op.wz))
		"watch":
			return Vector2(float(op.wx), float(op.wz))
	return Vector2(float(op.fx), float(op.fz))


static func _spy_tick(w, s: Dictionary, op: Dictionary, dt: float) -> void:
	op.t = float(op.t) + dt
	if bool(op.phys):
		var r := _ent(w, s, String(op.eid))
		if r[0] == null:
			op.phys = false
			op.eid = ""
			if r[1]:
				s.ops.erase(op)
				w.msg("Has abatido al espía: no llegará a informar")
				return
		else:
			var o: Dictionary = r[0]
			op.x = o.pos.x
			op.z = o.pos.z
			if not near_player(w, o.pos.x, o.pos.z, DEMAT_R):
				_demat(w, s, op)
	var g := _spy_goal(op)
	var arrived := JS.hypot(g.x - float(op.x), g.y - float(op.z)) < ARRIVE
	if not bool(op.phys):
		if String(op.st) != "watch":
			arrived = _step(op, g.x, g.y, SPY_SPD * (1.4 if String(op.st) == "back" else 1.0), dt)
		if near_player(w, float(op.x), float(op.z), MAT_R) and w.spawning:
			var o2 := _spawn(w, String(op.kind), float(op.x), float(op.z), int(op.lvl), "spy", String(op.id))
			op.phys = true
			op.eid = String(o2.id)
			if bool(op.seen):
				o2.aws = 2
	match String(op.st):
		"go":
			if arrived:
				op.st = "watch"
				op.t = 0.0
		"watch":
			if float(op.t) >= WATCH_T:
				op.st = "back"
				op.t = 0.0
		"back":
			if arrived:
				report(w, op)


## Un espía descubierto huye (npc_life.gd ctl → spy ctl) y vuelve a casa.
static func spotted(w, op: Dictionary, o) -> void:
	if bool(op.seen):
		return
	op.seen = true
	op.st = "back"
	var s := st(w)
	if o != null:
		o.aws = 2
		w.fx({"k": "floater", "p": Vector3(o.pos.x, o.pos.y + float(o.cy) * 2 + 0.5, o.pos.z), "n": "¡Espía!", "e": ""})
	if String(op.tk) == "base" and w.T - float(s.bnews) > 120.0:
		s.bnews = w.T
		_life().news(w, "Se han visto espías cerca de tu campamento", "orco", float(op.x), float(op.z))
	else:
		w.msg("¡Has descubierto a un espía %s!" % ("orco" if String(op.kind).begins_with("orco") else "goblin"))


## Los jugadores ven a los espías materializados a SPOT_D m con línea de visión (menos de noche, más si corren,
## menos agachados vigilando).
static func _spotting(w, s: Dictionary) -> void:
	for op in s.ops:
		if bool(op.seen) or not bool(op.phys):
			continue
		var o = s.refs.get(String(op.eid))
		if o == null or o.gone:
			continue
		var rng := SPOT_D
		if w.is_night():
			rng *= 0.6
		if float(o.get("mv", 0.0)) > 3.0:
			rng *= 1.6
		elif int(o.get("lpose", 0)) == 1:
			rng *= 0.7
		for q in w.plist():
			if not q.alive:
				continue
			var d := JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
			if d < rng and NpcAI.los(w, q.pos + Vector3(0, 1.6, 0), o.pos + Vector3(0, float(o.cy) * 1.2, 0)):
				spotted(w, op, o)
				break


## El espía ha vuelto: informa y se desata la incursión contra lo espiado.
static func report(w, op: Dictionary) -> void:
	var s := st(w)
	s.ops.erase(op)
	if bool(op.phys):
		_demat(w, s, op)
	var fr := int(op.from)
	if fr < 0 or fr >= w.camps.size() or _rw().owner(w, fr) != "orco":
		return
	if String(op.tk) == "base":
		var bp = base_pos(w)
		if bp is Vector2:
			launch_braid(w, fr, bp)
		return
	raid_camp(w, fr, int(op.ti))


## Incursión de race_wars.gd de fr contra to (como launch_raid, pero contra el objetivo espiado).
static func raid_camp(w, fr: int, to: int):
	var R = _rw()
	var race: String = R.owner(w, fr)
	if to < 0 or to >= w.camps.size() or not R.hostile(race, R.owner(w, to)):
		return null
	var s: Dictionary = R.st(w)
	if (s.raids as Array).size() >= R.MAX_RAIDS:
		return null
	for r in s.raids:
		if String(r.race) == race:
			return null
	s.nid = int(s.nid) + 1
	var a: Vector2 = R.gate_out(w, fr)
	var b: Vector2 = R.gate_out(w, to, 10.0)
	var ct := Vector2(float(w.camps[to].x), float(w.camps[to].z))
	var mid: Vector2 = R._dry(w, a.lerp(b, 0.5), a)
	var n: int = R.raid_size(w, race)
	var r := {"id": "rwr%d" % int(s.nid), "race": race, "fr": fr, "to": to, "n": n, "n0": n,
		"lvl": maxi(1, int(w.camps[fr].lvl) - 2 + R.lvl_bonus(w, race)), "pts": [a, mid, b, ct], "wi": 1, "x": a.x, "z": a.y,
		"phys": false, "st": "march", "hd": 0.0, "lx": a.x, "lz": a.y, "t0": w.T, "fight": -99.0, "spy": true}
	s.raids.append(r)
	R._bump(s)
	_life().news(w, "Guiados por sus espías, %s marchan contra %s" % [R.the_pl(race), R.camp_name(w, to)], race, ct.x, ct.y)
	return r


# ---------------------------------------------------------------- partida contra el jugador
static func launch_braid(w, fr: int, bp: Vector2):
	var s := st(w)
	for b in s.braids:
		if int(b.from) == fr:
			return null
	var a: Vector2 = _rw().gate_out(w, fr, 8.0)
	var lvl: int = maxi(1, int(w.camps[fr].get("lvl", 10)) - 3)
	var b := {"id": _nid(s, "br"), "from": fr, "x": a.x, "z": a.y, "fx": a.x, "fz": a.y, "tx": bp.x, "tz": bp.y, "n": BRAID_N,
		"lvl": lvl, "st": "march", "t": 0.0, "phys": false, "ids": [], "warn": false}
	s.braids.append(b)
	_life().news(w, "Los espías han informado: una partida orca marcha contra tu campamento", "orco", bp.x, bp.y)
	return b


## Miembros vivos y materializados de la partida; b.dk = cuántos han muerto en este paso.
static func _braid_members(w, s: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	var dead := 0
	for id in (b.ids as Array).duplicate():
		var r := _ent(w, s, String(id))
		if r[0] != null:
			out.append(r[0])
		else:
			b.ids.erase(id)
			if r[1]:
				dead += 1
	b.dk = dead
	return out


static func _braid_tick(w, s: Dictionary, b: Dictionary, dt: float) -> void:
	b.t = float(b.t) + dt
	if bool(b.phys):
		var m := _braid_members(w, s, b)
		if m.is_empty():
			b.phys = false
			if int(b.get("dk", 0)) > 0: # los últimos han caído: partida rechazada
				s.braids.erase(b)
				_life().news(w, "Has rechazado a la partida orca que enviaron los espías", "colina", float(b.x), float(b.z))
				return
		else:
			b.n = m.size() + 0
			b.x = m[0].pos.x
			b.z = m[0].pos.z
			var any_near := false
			for o in m:
				if near_player(w, o.pos.x, o.pos.z, DEMAT_R):
					any_near = true
			if not any_near:
				for o in m:
					_mobs().remove_ent(w, o)
					s.refs.erase(String(o.id))
				b.ids = []
				b.phys = false
	var tg := Vector2(float(b.tx), float(b.tz)) if String(b.st) != "back" else Vector2(float(b.fx), float(b.fz))
	var arrived := JS.hypot(tg.x - float(b.x), tg.y - float(b.z)) < 12.0
	if not bool(b.phys):
		if String(b.st) != "siege":
			arrived = _step(b, tg.x, tg.y, BRAID_SPD, dt) or arrived
		if near_player(w, float(b.x), float(b.z), MAT_R) and w.spawning and int(b.n) > 0:
			_materialize_braid(w, s, b)
	match String(b.st):
		"march":
			if arrived or JS.hypot(float(b.tx) - float(b.x), float(b.tz) - float(b.z)) < 14.0:
				b.st = "siege"
				b.t = 0.0
				if not near_player(w, float(b.tx), float(b.tz), 150.0):
					_life().news(w, "Una partida orca ronda tu campamento", "orco", float(b.tx), float(b.tz))
		"siege":
			if float(b.t) >= SIEGE_T:
				b.st = "back"
				b.t = 0.0
		"back":
			if arrived:
				if bool(b.phys):
					for o in _braid_members(w, s, b):
						_mobs().remove_ent(w, o)
				s.braids.erase(b)


static func _materialize_braid(w, s: Dictionary, b: Dictionary) -> void:
	var R = _rw()
	var n := int(b.n)
	b.ids = []
	for k in n:
		var kind: String = ELITE if k == 0 else R.kind_for("orco", ["gue", "esc", "exp", "gue", "arq"][k % 5])
		var a := k * 2.4
		var rr := 0.0 if k == 0 else 2.4
		var o := _spawn(w, kind, float(b.x) + sin(a) * rr, float(b.z) + cos(a) * rr, int(b.lvl) + (3 if k == 0 else 0), "braid", String(b.id))
		o.bk = k
		o.hornb = k == 0
		if k == 0:
			o.vn = ELITE_NAME
			o.cur = true
		o.shd = true
		(b.ids as Array).append(String(o.id))
	b.phys = true


# ======================================================================= control (npc_life.gd ctl)
static func ctl(w, o: Dictionary, dt: float, _t: float):
	var s := st(w)
	if o.has("spy"):
		var op = _find(s.ops, String(o.spy))
		if op == null:
			return [0.0, 0.0, 0.0, false]
		var def: Dictionary = Ref.mob(String(o.kind))
		if int(o.get("aws", 0)) >= 2 or float(o.get("angry", 0.0)) > 1.0: # descubierto o herido: a casa corriendo
			if not bool(op.seen) and float(o.get("angry", 0.0)) > 1.0:
				spotted(w, op, o)
			op.st = "back"
		var g := _spy_goal(op)
		if String(op.st) == "watch":
			o.lpose = 1
			o.face = atan2(float(op.tx) - o.pos.x, float(op.tz) - o.pos.z)
			o.af = 0
			return [0.0, 0.0, 0.0, true]
		o.lpose = 0
		var run: bool = String(op.st) == "back" and bool(op.seen)
		o.af = NpcAI.AF_ALERT if run else 0
		return _walk(w, o, g, float(def.get("spd", 6.0)) * 1.05 if run else SPY_SPD)
	if o.has("emis"):
		var e = s.emis
		if e == null or String(e.id) != String(o.emis):
			return [0.0, 0.0, 0.0, false]
		if not _life().calm(o):
			return null
		o.af = 0
		var g2 := _emis_goal(w, e)
		if String(e.st) == "parley":
			var c: Dictionary = w.camps[int(e.to)]
			var f = c.get("fire")
			if f is Dictionary:
				o.face = atan2(float(f.x) - o.pos.x, float(f.z) - o.pos.z)
			if JS.hypot(g2.x - o.pos.x, g2.y - o.pos.z) < ARRIVE:
				return [0.0, 0.0, 0.0, true]
		return _walk(w, o, g2, EMIS_SPD)
	if o.has("braid"):
		var b = _find(s.braids, String(o.braid))
		if b == null:
			return [0.0, 0.0, 0.0, false]
		if not _life().calm(o):
			return null
		o.af = 0
		var k := int(o.get("bk", 0))
		var a := float(k) * TAU / maxf(1.0, float(b.n)) + _h(String(b.id), 9)
		var tg: Vector2
		if String(b.st) == "back":
			tg = Vector2(float(b.fx), float(b.fz)) + Vector2(sin(a), cos(a)) * 2.5
		elif String(b.st) == "siege":
			var rr := 7.0 + 3.0 * sin(w.T * 0.05 + k)
			tg = Vector2(float(b.tx), float(b.tz)) + Vector2(sin(a + w.T * 0.03), cos(a + w.T * 0.03)) * rr
		else:
			tg = Vector2(float(b.tx), float(b.tz)) + Vector2(sin(a), cos(a)) * 6.0
			if k > 0: # en fila tras el orco curtido
				var L = s.refs.get(String((b.ids as Array)[0])) if not (b.ids as Array).is_empty() else null
				if L != null and not L.gone and L != o:
					var ry := float(L.rot_y)
					tg = Vector2(L.pos.x, L.pos.z) - Vector2(sin(ry), cos(ry)) * (2.2 * k) + Vector2(cos(ry), -sin(ry)) * (1.4 if k % 2 == 1 else -1.4)
		if JS.hypot(tg.x - o.pos.x, tg.y - o.pos.z) < 1.2:
			return [0.0, 0.0, 0.0, false]
		return _walk(w, o, tg, BRAID_SPD + 0.4)
	return null


static func _walk(w, o: Dictionary, g: Vector2, spd: float) -> Array:
	var dx: float = g.x - o.pos.x
	var dz: float = g.y - o.pos.z
	var l := JS.hypot(dx, dz)
	if l < 0.5:
		return [0.0, 0.0, 0.0, false]
	var d: Vector2 = Mounts._clear_dir(w, o, dx / l, dz / l)
	return [d.x, d.y, spd, false]


static func _find(a: Array, id: String):
	for x in a:
		if String(x.id) == id:
			return x
	return null


# ======================================================================= guardado
static func save_data(w) -> Dictionary:
	var s := st(w)
	var e = null
	if s.emis != null:
		e = {"id": String(s.emis.id), "to": int(s.emis.to), "x": snappedf(float(s.emis.x), 0.01), "z": snappedf(float(s.emis.z), 0.01),
			"ox": float(s.emis.ox), "oz": float(s.emis.oz), "st": String(s.emis.st), "t": snappedf(float(s.emis.t), 0.1)}
	var pacts := {}
	for k in s.pacts:
		pacts[str(k)] = {"n": int(s.pacts[k].get("n", PACT_N)), "scd": snappedf(float(s.pacts[k].get("scd", 0.0)) - w.T, 0.1)}
	var ops: Array = []
	for op in s.ops:
		var d: Dictionary = {}
		for key in ["id", "from", "fx", "fz", "tk", "ti", "tx", "tz", "wx", "wz", "x", "z", "st", "t", "seen", "kind", "lvl"]:
			d[key] = op[key]
		ops.append(d)
	var brs: Array = []
	for b in s.braids:
		brs.append({"id": String(b.id), "from": int(b.from), "x": float(b.x), "z": float(b.z), "fx": float(b.fx), "fz": float(b.fz),
			"tx": float(b.tx), "tz": float(b.tz), "n": int(b.n), "lvl": int(b.lvl), "st": String(b.st), "t": float(b.t)})
	return {"emis": e, "ecd": snappedf(float(s.ecd), 0.1), "pacts": pacts, "ops": ops, "braids": brs, "nid": int(s.nid)}


static func load_data(w, d) -> void:
	if not (d is Dictionary):
		return
	var s := st(w)
	s.ops = []
	s.braids = []
	s.pacts = {}
	s.emis = null
	var N = _life()
	if N._num(d.get("nid")):
		s.nid = int(d.nid)
	if N._num(d.get("ecd")):
		s.ecd = clampf(float(d.ecd), 0.0, EMIS_CD)
	var nc: int = w.camps.size()
	var e = d.get("emis")
	if e is Dictionary and N._num(e.get("to")) and int(e.to) >= 0 and int(e.to) < nc and N._num(e.get("x")) and N._num(e.get("z")):
		var o := origin(w)
		s.emis = {"id": String(e.get("id", "em0")), "to": int(e.to), "x": float(e.x), "z": float(e.z), "ox": o.x, "oz": o.y,
			"st": String(e.get("st", "go")) if ["go", "parley", "back"].has(String(e.get("st", ""))) else "go",
			"t": float(e.get("t", 0.0)) if N._num(e.get("t")) else 0.0, "phys": false, "eid": ""}
	var pc = d.get("pacts")
	if pc is Dictionary:
		for k in pc:
			if not String(k).is_valid_int() or int(k) < 0 or int(k) >= nc or not (pc[k] is Dictionary):
				continue
			s.pacts[str(int(k))] = {"n": clampi(int(pc[k].get("n", PACT_N)) if N._num(pc[k].get("n")) else PACT_N, 1, 8), "t": w.T,
				"scd": w.T + (float(pc[k].scd) if N._num(pc[k].get("scd")) else SPY_FIRST)}
	var ops = d.get("ops")
	if ops is Array:
		for x in ops:
			if not (x is Dictionary):
				continue
			var ok := true
			for key in ["from", "fx", "fz", "ti", "tx", "tz", "wx", "wz", "x", "z", "t", "lvl"]:
				if not N._num(x.get(key)):
					ok = false
			if not ok or int(x.from) < 0 or int(x.from) >= nc or not ["go", "watch", "back"].has(String(x.get("st", ""))):
				continue
			var kind := String(x.get("kind", "orco_exp"))
			if not ["orco_exp", "gob_exp"].has(kind):
				kind = "orco_exp"
			s.ops.append({"id": String(x.get("id", "sp0")), "from": int(x.from), "fx": float(x.fx), "fz": float(x.fz), "tk": "base" if String(x.get("tk", "")) == "base" else "camp",
				"ti": int(x.ti), "tx": float(x.tx), "tz": float(x.tz), "wx": float(x.wx), "wz": float(x.wz), "x": float(x.x), "z": float(x.z),
				"st": String(x.st), "t": float(x.t), "phys": false, "eid": "", "seen": bool(x.get("seen", false)), "kind": kind, "lvl": int(x.lvl)})
	var brs = d.get("braids")
	if brs is Array:
		for x in brs:
			if not (x is Dictionary):
				continue
			var ok2 := true
			for key in ["from", "x", "z", "fx", "fz", "tx", "tz", "n", "lvl", "t"]:
				if not N._num(x.get(key)):
					ok2 = false
			if not ok2 or int(x.from) < 0 or int(x.from) >= nc or not ["march", "siege", "back"].has(String(x.get("st", ""))):
				continue
			s.braids.append({"id": String(x.get("id", "br0")), "from": int(x.from), "x": float(x.x), "z": float(x.z), "fx": float(x.fx), "fz": float(x.fz),
				"tx": float(x.tx), "tz": float(x.tz), "n": clampi(int(x.n), 1, 8), "lvl": int(x.lvl), "st": String(x.st), "t": float(x.t),
				"phys": false, "ids": [], "warn": false})
