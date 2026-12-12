## Razas neutrales con el jugador: hombres de la colina, elfos y enanos no te atacan sin motivo.
## Goblins, orcos, elfos oscuros, la Torre y las fieras siguen hostiles como siempre.
##
## FILTRO: mientras mobs.gd mueve a una criatura de estas razas (o su montura), `ctx` apunta a ella y world.gd
## plist()/targets() quitan a los jugadores con los que es neutral (hostile_to). Así dejan de elegirte objetivo
## gob_ai, riders, patrullas, asedios y la percepción de npc_ai (sin marcador rojo ni alarma de campamento).
## ENFADO: por grupo (o.nang[jugador] = hasta cuándo, en cada miembro cercano; campamento entero en s.ang) y por
## jugador. Se enfadan si golpeas a uno, a su mascota o montura (retaliation.mark → offend), si matas a uno
## (Diplomacy.on_kill → on_kill) o si te quedas dentro de sus murallas tras el aviso (tick). Dura ANGER_T s
## desde la última ofensa y se acorta si te alejas. Corrupción de la raza (Diplomacy.corrupted): siempre hostil.
## REPUTACIÓN: Diplomacy.rel("jugador", raza) baja con cada ofensa y se recupera sola (REC por segundo, solo sin
## enfado). Con reputación ≤ SIGHT_REP te reciben con un grito y, pasados SIGHT_T s, atacan. Solo anfitrión.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")

const NEUT := ["colina", "elfo", "enano"]
const ANGER_T := 150.0 # s de enfado desde la última ofensa
const FAR_R := 90.0 # si te alejas tanto de un enfadado, se calma pronto
const FAR_T := 30.0
const GROUP_R := 32.0 # los de su raza a esta distancia se suman
const WARN_T := 6.0 # s para salir de las murallas
const SIGHT_REP := -40.0
const SIGHT_T := 3.0
const REC := 0.05 # reputación por segundo
const HIT_REP := -1.0
const KILL_REP := -5.0
const TRES_REP := -3.0
const GREET_R := 9.0
const GREET_CD := 45.0
const CHECK := 0.5
const NOD_T := 1.3 # s que dura el cabeceo
const AF_CALM := 1 << 20 # visuales: arma envainada (neutral y tranquilo)
const AF_NOD := 1 << 21 # visuales: cabeceo de saludo
const THEFT_T := 90.0 # un segundo robo/liberación en este tiempo ya enfada
const THEFT_R := 28.0 # los testigos están a esta distancia
const THEFT_REP := -3.0
const FREE_REP := -4.0
const SEND_T := 2.0
const GREET := {
	"colina": ["Buen camino.", "Que la colina te guarde.", "Paz, viajero."],
	"elfo": ["Que la luz te guíe.", "Paso ligero, viajero.", "Bajo el follaje, paz."],
	"enano": ["Buen día, viajero.", "Que tu camino sea firme.", "Barbas altas."]}

static var ctx = null # criatura que está actuando ahora (mobs.gd update_mobs)


static var _c_dip = null


static func _dip():
	if _c_dip == null:
		_c_dip = load("res://scripts/sim/diplomacy.gd")
	return _c_dip


static var _c_rw = null


static func _rw():
	if _c_rw == null:
		_c_rw = load("res://scripts/sim/race_wars.gd")
	return _c_rw


static func st(w) -> Dictionary:
	if not w.has_meta("neut"):
		w.set_meta("neut", {"ang": {}, "warn": {}, "cd": {}, "greet": {}, "gcd": 0.0, "acc": 0.0, "hit": {}, "prep": {}, "sent": {}, "sent_t": -99.0})
	return w.get_meta("neut")


## Raza de la criatura; una montura (caballo, jabalí) cuenta como su jinete.
static func race(w, o: Dictionary) -> String:
	if o.has("hrider") or o.has("rider"):
		var r = w.find_ent(String(o.get("hrider", o.get("rider", ""))))
		if r != null:
			return String(_rw().fac_of(r))
	return String(_rw().fac_of(o))


static func is_neutral_race(f: String) -> bool:
	return NEUT.has(f)


## ¿Actúa esta criatura como neutral? (mobs.gd lo usa para fijar ctx)
static var _kind_app := {} # tipo de criatura → ¿es de raza neutral? (solo para criaturas sin jinete ni ejército)


static func applies(w, o: Dictionary) -> bool:
	if o.get("tame", false) or o.get("gone", false) or o.get("folk", false) or o.has("rec") or o.has("dpl"):
		return false # mascotas, gente del pueblo, reclutas tuyos y enviados siguen su propia lógica
	# Rendimiento: se llama por criatura y fotograma. Sin jinete, ejército ni rwg la raza depende solo del tipo.
	if not (o.has("hrider") or o.has("rider") or o.has("army") or o.has("rwg")):
		var k = o.kind
		var c = _kind_app.get(k)
		if c == null:
			var f0 := race(w, o)
			c = f0 != "" and NEUT.has(f0)
			_kind_app[k] = c
		return c
	var f := race(w, o)
	return f != "" and NEUT.has(f)


static func _calm_pet_target(e: Dictionary) -> bool:
	return NEUT.has(String(_rw().fac_of(e))) and (e.get("nang", {}) as Dictionary).is_empty()


## ¿Es el jugador q hostil para la criatura o (neutral)? Mascotas y otros: sí (sin cambios).
static func hostile_to(w, o: Dictionary, q: Dictionary) -> bool:
	if q.has("pet"):
		return true
	var f := race(w, o)
	if f == "" or not NEUT.has(f):
		return true
	if _dip().corrupted(w, f):
		return true
	var pid := String(q.get("id", "me"))
	var T := float(w.T)
	if float((o.get("nang", {}) as Dictionary).get(pid, 0.0)) > T:
		return true
	if o.get("camp") != null and float(st(w).ang.get("c%s|%s" % [str(o.camp), pid], 0.0)) > T:
		return true
	return false


## world.gd plist(): quita los jugadores con los que ctx es neutral.
static func filter(w, a: Array) -> Array:
	var out: Array = []
	for q in a:
		if hostile_to(w, ctx, q):
			out.append(q)
	return out


## Id del jugador responsable de un atacante (él, un compañero o el dueño de una mascota); "" si no es un jugador.
static func pid_of(w, att) -> String:
	if not (att is Dictionary):
		return ""
	if att.has("kind"):
		if att.get("tame", false):
			var ow = att.get("owner", "host")
			return "me" if String(ow) == "host" else String(ow)
		return ""
	if att.get("local", false):
		return "me"
	var id := String(att.get("id", ""))
	for q in w.plist():
		if String(q.id) == id:
			return id
	return ""


static func _say(w, o: Dictionary, text: String) -> void:
	_rw().say(w, o, text)


## Marca a los miembros del grupo de v (misma raza, cerca o mismo campamento) como enfadados con pid.
## Devuelve true si v no lo estaba ya (para gritar solo la primera vez).
static func anger(w, v: Dictionary, pid: String, shout: String = "") -> bool:
	var f := race(w, v)
	var T := float(w.T)
	var fresh := float((v.get("nang", {}) as Dictionary).get(pid, 0.0)) <= T
	if v.get("camp") != null:
		st(w).ang["c%s|%s" % [str(v.camp), pid]] = T + ANGER_T
	for e in w.ents:
		if e.gone or e.dead or e.tame or race(w, e) != f:
			continue
		var same: bool = v.get("camp") != null and e.get("camp") == v.camp
		if not same and JS.hypot(e.pos.x - v.pos.x, e.pos.z - v.pos.z) > GROUP_R:
			continue
		var nd: Dictionary = e.get("nang", {})
		nd[pid] = T + ANGER_T
		e.nang = nd
		e.ncalm = false # arma fuera ya
		if e != v and not e.get("folk", false):
			e.angry = maxf(float(e.get("angry", 0.0)), 15.0)
			e.aws = 2 # marcador de alerta ya existente
			e.aw = 2.0
	if fresh and shout != "":
		_say(w, v, shout)
	return fresh


## Reputación por jugador y raza. El jugador local ("me", el anfitrión o quien juega solo) usa la relación de
## Diplomacy ("jugador"), que ya se guarda; los compañeros del cooperativo, s.prep[id][raza] (se guarda con ella).
static func rep(w, pid: String, f: String) -> float:
	if pid == "me":
		return _dip().rel(w, _dip().PLAYER, f)
	return float(((st(w).prep as Dictionary).get(pid, {}) as Dictionary).get(f, 0.0))


static func add_rep(w, pid: String, f: String, d: float) -> void:
	if not _dip().FAC.has(f):
		return
	if pid == "me":
		_dip().add(w, _dip().PLAYER, f, d)
		return
	var p: Dictionary = (st(w).prep as Dictionary).get(pid, {})
	p[f] = clampf(float(p.get(f, 0.0)) + d, -100.0, 100.0)
	st(w).prep[pid] = p


## Una falta (robo, esclavo liberado) vista por `f`: sin testigos solo pierdes un poco de fama; con testigos, la
## primera vez es un aviso («¡Eh, tú!») y la segunda, dentro de THEFT_T s, enfada al grupo.
static func offence(w, f: String, x: float, z: float, pid: String, why: String, d: float) -> String:
	if not NEUT.has(f):
		add_rep(w, pid, f, d)
		return "rep"
	var s := st(w)
	var mem := _members(w, f, x, z, THEFT_R)
	if mem.is_empty():
		add_rep(w, pid, f, d * 0.3)
		return "unseen"
	var k := "%s|%s|%s" % [why, f, pid]
	var T := float(w.T)
	var near = mem[0]
	var bd := 1e9
	for e in mem:
		var dd: float = JS.hypot(e.pos.x - x, e.pos.z - z)
		if dd < bd:
			bd = dd
			near = e
	if float(s.cd.get(k, -1e9)) > T - THEFT_T:
		s.cd.erase(k)
		anger(w, near, pid, "¡Ladrones! ¡A las armas!" if why == "robo" else "¡Nos lo pagarás! ¡A las armas!")
		add_rep(w, pid, f, d)
		return "anger"
	s.cd[k] = T
	_say(w, near, "¡Eh, tú! ¡Deja eso o lo pagarás!" if why == "robo" else "¡Ese esclavo es nuestro! ¡Suéltalo ya!")
	add_rep(w, pid, f, d * 0.5)
	return "warn"


## interact.open_chest: el jugador abre un cofre en x,z. Un cofre dentro de un asentamiento de una raza neutral es robo.
static func on_theft(w, x: float, z: float, pid: String) -> String:
	for zn in _zones(w):
		if JS.hypot(x - zn.x, z - zn.z) < zn.r + 4.0:
			return offence(w, zn.f, x, z, pid, "robo", THEFT_REP)
	return ""


## Quien abre el cofre: el anfitrión (o solo) lo juzga ya; un invitado se lo cuenta al anfitrión.
static func chest_opened(w, c: Dictionary) -> void:
	if load("res://scripts/net/coop.gd").auth(w):
		on_theft(w, float(c.x), float(c.z), "me")
	else:
		var cn = load("res://scripts/net/coop.gd").of(w)
		if cn != null:
			cn.send({"t": "nthf", "x": snappedf(float(c.x), 0.01), "z": snappedf(float(c.z), 0.01)})


## captive_econ.free_slave: el jugador libera a un esclavo. La raza liberada lo agradece (+8, dip_freed); la que lo
## tenía preso se enfada (aviso primero). `holder` = dueña del campamento donde estaba.
static func on_free(w, slave: Dictionary, pid: String) -> void:
	var victim := String(slave.get("bond_race", ""))
	var holder := ""
	if slave.get("camp") != null and int(slave.camp) >= 0 and int(slave.camp) < w.camps.size():
		holder = String(_rw().owner(w, int(slave.camp)))
		if holder == "":
			holder = String(w.camps[int(slave.camp)].get("civ", ""))
	if victim != "" and _dip().FAC.has(victim):
		if pid == "me":
			_rw().dip_freed(w, _dip().PLAYER, victim)
		else:
			add_rep(w, pid, victim, 8.0)
	if holder != "" and holder != victim and _dip().FAC.has(holder):
		offence(w, holder, float(slave.pos.x), float(slave.pos.z), pid, "esclavo", FREE_REP)


## Mensajes de red. Invitado → anfitrión: {t:"nthf", x, z} (abrió un cofre). Anfitrión → invitado: {t:"nrep", r:[3]}.
static func on_msg(w, m: Dictionary, from: String, H: bool) -> void:
	var k := String(m.get("t", ""))
	if k == "nthf" and H:
		var cn = load("res://scripts/net/coop.gd").of(w)
		var r = cn.remotes.get(from) if cn != null else null
		var x = m.get("x")
		var z = m.get("z")
		if r == null or not ((x is float or x is int) and (z is float or z is int)) or not is_finite(float(x)) or not is_finite(float(z)):
			return
		if JS.hypot(float(x) - r.pos.x, float(z) - r.pos.z) > 8.0: # solo cofres que tiene cerca
			return
		on_theft(w, float(x), float(z), from)
	elif k == "nrep" and not H:
		var a = m.get("r")
		if not (a is Array) or a.size() != NEUT.size():
			return
		var D = _dip()
		for i in NEUT.size():
			if (a[i] is float or a[i] is int) and is_finite(float(a[i])):
				D.st(w).rel[D.key(D.PLAYER, NEUT[i])] = clampf(float(a[i]), -100.0, 100.0)


## Anfitrión: a cada compañero solo le llega lo suyo (su reputación con las tres razas), y solo si cambió.
static func sync(w) -> void:
	var cn = load("res://scripts/net/coop.gd").of(w)
	if cn == null:
		return
	var s := st(w)
	if float(w.T) - float(s.sent_t) < SEND_T:
		return
	s.sent_t = float(w.T)
	for q in cn.plist_remotes():
		var pid := String(q.id)
		var a: Array = []
		for f in NEUT:
			a.append(int(roundf(rep(w, pid, f))))
		if (s.sent as Dictionary).get(pid) != a:
			s.sent[pid] = a
			cn.send_to(pid, {"t": "nrep", "r": a})


## Cada frame (tras update_mobs, que reescribe o.af): bits de arma envainada y cabeceo para los visuales.
static func flags(w) -> void:
	var T := float(w.T)
	for e in w.ents:
		if not e.has("ncalm") and not e.has("nodu"):
			continue
		var af := int(e.get("af", 0)) & ~(AF_CALM | AF_NOD)
		if e.get("ncalm", false) and float(e.get("angry", 0.0)) <= 0.0 and not e.get("eng", false):
			af |= AF_CALM
			if float(e.get("nodu", 0.0)) > T:
				af |= AF_NOD
		e.af = af


static func save_data(w) -> Dictionary:
	var p := {}
	for pid in st(w).prep:
		p[pid] = (st(w).prep[pid] as Dictionary).duplicate()
	return {"prep": p}


static func load_data(w, d) -> void:
	if not (d is Dictionary) or not (d.get("prep") is Dictionary):
		return
	var s := st(w)
	for pid in d.prep:
		if String(pid).length() > 64 or not (d.prep[pid] is Dictionary):
			continue
		var p := {}
		for f in NEUT:
			var v = d.prep[pid].get(f)
			if (v is float or v is int) and is_finite(float(v)):
				p[f] = clampf(float(v), -100.0, 100.0)
		s.prep[String(pid)] = p


## Retaliation.mark: un jugador (o su mascota) golpea a v.
static func offend(w, v: Dictionary, att) -> void:
	var pid := pid_of(w, att)
	if pid == "" or v.get("tame", false) or v.get("rec") != null:
		return
	var f := race(w, v)
	if f == "" or not NEUT.has(f):
		return
	anger(w, v, pid, "¡Nos atacan! ¡A las armas!")
	var s := st(w)
	var k := f + "|" + pid
	if float(s.hit.get(k, -99.0)) < float(w.T) - 3.0: # una sanción por ráfaga de golpes
		s.hit[k] = float(w.T)
		add_rep(w, pid, f, HIT_REP)


## Diplomacy.on_kill: el jugador mata a v.
static func on_kill(w, v: Dictionary) -> void:
	var f := race(w, v)
	if f == "" or not NEUT.has(f) or v.get("rec") != null or v.has("dpl"):
		return
	var src = w.get_meta("damage_source", "me")
	var pid := pid_of(w, src) if src is Dictionary else ("me" if String(src) in ["", "me"] else String(src))
	if pid == "":
		pid = "me"
	anger(w, v, pid, "")
	if pid != "me": # Diplomacy.on_kill ya restó 0,4 a la reputación del anfitrión: no es suya
		_dip().add(w, _dip().PLAYER, f, 0.4)
		add_rep(w, pid, f, -0.4)
	add_rep(w, pid, f, KILL_REP)


## Zonas amuralladas de las razas neutrales: el Salón de la Colina y sus campamentos (elfos, enanos).
static func _zones(w) -> Array:
	var z: Array = []
	var L: Dictionary = load("res://scripts/world/landmarks.gd").town(w)
	if not L.is_empty():
		z.append({"k": "h", "f": "colina", "x": float(L.x), "z": float(L.z), "r": float(L.r)})
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		var cf := String(c.get("civ", ""))
		if NEUT.has(cf):
			z.append({"k": "c%d" % i, "f": cf, "x": float(c.x), "z": float(c.z), "r": float(c.get("R", 20.0)), "i": i})
	return z


static func _members(w, f: String, x: float, z: float, r: float) -> Array:
	var out: Array = []
	for e in w.ents:
		if e.gone or e.dead or e.tame or e.get("rec") != null:
			continue
		if JS.hypot(e.pos.x - x, e.pos.z - z) < r and race(w, e) == f:
			out.append(e)
	return out


## world.gd sim (anfitrión): avisos de invasión, hostilidad por reputación, saludos, calma y recuperación.
static func tick(w, dt: float) -> void:
	var s := st(w)
	flags(w)
	s.acc = float(s.acc) + dt
	if float(s.acc) < CHECK:
		return
	var d := float(s.acc)
	s.acc = 0.0
	var T := float(w.T)
	s.gcd = maxf(0.0, float(s.gcd) - d)
	var D = _dip()
	var ps: Array = w.plist()
	# calma: caducan los enfados y, si te alejas, se acortan
	for e in w.ents:
		var nd = e.get("nang")
		if nd == null or (nd as Dictionary).is_empty():
			continue
		for pid in (nd as Dictionary).keys():
			var u := float(nd[pid])
			if u <= T:
				nd.erase(pid)
				continue
			for q in ps:
				if String(q.id) == pid and JS.hypot(q.pos.x - e.pos.x, q.pos.z - e.pos.z) > FAR_R:
					nd[pid] = minf(u, T + FAR_T)
	for k in s.ang.keys():
		if float(s.ang[k]) <= T:
			s.ang.erase(k)
	# la reputación se recupera mientras no haya enfado reciente
	var any := false
	for e in w.ents:
		if not (e.get("nang", {}) as Dictionary).is_empty():
			any = true
			break
	if not any and s.ang.is_empty():
		var pids: Array = ["me"] + (s.prep as Dictionary).keys()
		for pid0 in pids:
			for f in NEUT:
				var r: float = rep(w, String(pid0), f)
				if r < 0.0:
					add_rep(w, String(pid0), f, minf(-r, REC * d))
	var zones := _zones(w)
	for q in ps:
		if not q.alive:
			continue
		var pid := String(q.id)
		# invasión: dentro de las murallas de una raza neutral → aviso y, si no sales, enfado
		for z in zones:
			var key: String = "z%s|%s" % [z.k, pid]
			var inside: bool = JS.hypot(q.pos.x - z.x, q.pos.z - z.z) < z.r
			var ang: bool = (z.has("i") and float(s.ang.get("c%d|%s" % [int(z.i), pid], 0.0)) > T)
			if not inside or ang or _dip().corrupted(w, z.f):
				s.warn.erase(key)
				continue
			var mem := _members(w, z.f, z.x, z.z, z.r + 40.0)
			if mem.is_empty():
				continue
			if not s.warn.has(key):
				s.warn[key] = T + WARN_T
				_say(w, _nearest(mem, q), "¡Fuera de nuestras murallas!")
			elif float(s.warn[key]) <= T:
				s.warn.erase(key)
				var near = _nearest(mem, q)
				anger(w, near, pid, "¡Os avisamos! ¡Prendedlo!")
				add_rep(w, pid, z.f, TRES_REP)
		# mala fama: te reciben con un grito y a los pocos segundos atacan
		for f in NEUT:
			if rep(w, pid, f) > SIGHT_REP:
				s.warn.erase("s%s|%s" % [f, pid])
				continue
			var key2 := "s%s|%s" % [f, pid]
			var seen: Array = _members(w, f, q.pos.x, q.pos.z, 30.0)
			var fresh: Array = []
			for e in seen:
				if hostile_to(w, e, q) == false:
					fresh.append(e)
			if fresh.is_empty():
				s.warn.erase(key2)
				continue
			if not s.warn.has(key2):
				s.warn[key2] = T + SIGHT_T
				_say(w, _nearest(fresh, q), "¡Ese es el criminal! ¡A las armas!")
			elif float(s.warn[key2]) <= T:
				s.warn.erase(key2)
				anger(w, _nearest(fresh, q), pid, "")
		# saludo a los que pasan cerca: cabeceo (visible, af NOD) y, a lo sumo cada pocos segundos, una frase
		var warned := false # con un aviso en marcha no se saluda (el grito no se pisa)
		for k in s.warn:
			if String(k).ends_with("|" + pid):
				warned = true
		if warned:
			continue
		for e in w.ents:
			if e.gone or e.dead or e.tame or e.get("folk", false) or e.get("rec") != null or e.get("dpl") != null:
				continue
			if not e.get("ncalm", false) or JS.hypot(q.pos.x - e.pos.x, q.pos.z - e.pos.z) > GREET_R:
				continue
			var f2 := race(w, e)
			if hostile_to(w, e, q) or float(s.greet.get(String(e.id), 0.0)) > T:
				continue
			s.greet[String(e.id)] = T + GREET_CD
			e.nodu = T + NOD_T
			if float(s.gcd) <= 0.0:
				s.gcd = 6.0
				var ls: Array = GREET[f2]
				_say(w, e, String(ls[absi(String(e.id).hash() + int(T / 60.0)) % ls.size()]))
	# ¿están tranquilos (arma envainada)? se recalcula cada CHECK s; anger() lo apaga al instante
	for e in w.ents:
		if e.gone or e.dead:
			continue
		var f3 := race(w, e) if not (e.get("tame", false) or e.get("folk", false) or e.get("rec") != null or e.get("dpl") != null) else ""
		if f3 == "" or not NEUT.has(f3):
			if e.has("ncalm"):
				e.ncalm = false
			continue
		var calm: bool = (e.get("nang", {}) as Dictionary).is_empty() and float(e.get("angry", 0.0)) <= 0.0 and not _dip().corrupted(w, f3) \
				and String(e.get("retaliate", "")) == ""
		e.ncalm = calm
	sync(w)


static func _nearest(a: Array, q: Dictionary):
	var best = a[0]
	var bd := 1e9
	for e in a:
		var dd: float = JS.hypot(q.pos.x - e.pos.x, q.pos.z - e.pos.z)
		if dd < bd:
			bd = dd
			best = e
	return best
