## La Torre Oscura corrompe (petición del usuario, no está en la referencia): «las sombras de la torre intentan hacer
## tratos y corromper a hombres y elfos buenos».
##
## EMISARIOS: cada CD s, si hay Torre y algún grupo bueno (hombres de la colina, elfos) desesperado, sale de la Torre un
## emisario espectral (caballero_espectral) hacia sus líderes: un enviado de diplomacy.gd con e.sh = true. Ofrece PODER,
## ORO o AYUDA contra sus enemigos (offer: según su situación). Parlamenta con viñetas, como un enviado normal, y
## resuelve decide()/resolve() de aquí.
## DESESPERACIÓN (despair): 0,08 base + 0,45 si perdió su base (RW.st.lost) + 0,15 si solo le queda una + 0,12 por
## conquista sufrida (máx. 3) + 0,08 por frente de guerra (máx. 3). Acepta con p = 0,9·despair (+bonus).
## CORROMPIDOS (s.cor[raza] = {t, offer, grip, mult}): toda la raza cambia de bando. Rompe sus pactos (traición: rel
## -35 con cada aliado y vuelve la guerra), pasa a ser enemiga de todas las razas no corrompidas y aliada de los elfos
## oscuros (la Torre). Sus criaturas se marcan (o.corr = multiplicador): PODER ×1,2 de daño, ORO ×1,1 de vida y daño,
## AYUDA suma guerreros a sus incursiones (Dip.raid_help). diplomacy_visual.gd las dibuja con tinte oscuro, ojos rojos y
## una marca violeta en el suelo (lee Dip.corrupted(w, raza), que viaja a los clientes en el snapshot).
## EL JUGADOR puede detener a un emisario abatiéndolo (el trato no se cierra: on_stopped) y limpiar a un grupo corrupto:
## cada capitán o criatura de rareza alta de la raza corrupta que mate quita GRIP_HIT de agarre (grip); a 0 se purifica
## (cleanse: vuelven la relación y los bandos de antes). También /purgar <raza> en la consola.
## Solo el anfitrión simula. Sin w.rnd: todo por hash de ids.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const DIP := "res://scripts/sim/diplomacy.gd"
const TARGETS := ["colina", "elfo"]
const FIRST := 300.0
const CD := 480.0
const GRIP_HIT := 34.0
const MULT := {"poder": 1.2, "oro": 1.1, "ayuda": 1.0}
const OFFER_TXT := {"poder": "poder", "oro": "oro", "ayuda": "ayuda contra sus enemigos"}


static func _d():
	return load(DIP)


static var _c_rw = null


static func _rw():
	if _c_rw == null:
		_c_rw = load("res://scripts/sim/race_wars.gd")
	return _c_rw


static func _cors(w) -> Dictionary:
	return _d().st(w).cor


static func origin(w) -> Vector2:
	return load("res://scripts/sim/spy_ops.gd").origin(w) # la Torre se eliminó: los espectros salen de su rincón (spy_ops.gd)


static func has_tower(w) -> bool:
	return w != null # sin Torre: la sombra sigue activa desde el rincón de los espectros


## Dónde recibe el grupo: su campamento más cercano a la Torre, o (la colina) el Salón de la Colina.
static func target_pos(w, race: String):
	var R = _rw()
	var o := origin(w)
	var best = null
	var bd := INF
	for i in w.camps.size():
		if R.owner(w, i) != race:
			continue
		var p: Vector2 = R.gate_out(w, i, 8.0)
		if p.distance_to(o) < bd:
			bd = p.distance_to(o)
			best = p
	if best == null and race == "colina":
		var T: Dictionary = Landmarks.town(w)
		if not T.is_empty():
			best = Vector2(float(T.x), float(T.z))
	return best


static func despair(w, race: String) -> float:
	var R = _rw()
	var s: Dictionary = _d().st(w)
	var d := 0.08
	if (R.st(w).lost as Dictionary).has(race):
		d += 0.45
	elif R.holdings(w, race) == 1:
		d += 0.15
	d += 0.12 * float(mini(3, int(s.lostn.get(race, 0))))
	d += 0.08 * float(mini(3, _d().wars_of(race)))
	return clampf(d, 0.0, 0.9)


static func offer_for(w, race: String) -> String:
	var R = _rw()
	if (R.st(w).lost as Dictionary).has(race) or R.holdings(w, race) <= 1:
		return "ayuda"
	return "poder" if _d().wars_of(race) >= 2 else "oro"


## Manda un emisario de la Torre al grupo `race`. force: "ok"/"no". Devuelve el enviado o {}.
static func send_emissary(w, race: String, force: String = "") -> Dictionary:
	if not has_tower(w) or _cors(w).has(race):
		return {}
	var tp = target_pos(w, race)
	if tp == null:
		return {}
	var o := origin(w)
	var offer := offer_for(w, race)
	var e: Dictionary = _d().send_envoy(w, "sombra", race, "pacto", {"sh": true, "ox": o.x, "oz": o.y, "gx": tp.x, "gz": tp.y,
		"offer": offer, "force": force, "lvl": 24})
	if not e.is_empty():
		w.msg("Un emisario de la Torre Oscura sale hacia %s" % _rw().the_pl(race))
	return e


static func decide(w, e: Dictionary) -> String:
	var p := clampf(despair(w, String(e.to)) * 0.9 + float(e.get("bonus", 0.0)), 0.0, 0.95)
	return "ok" if _d()._h(String(e.id), 7) < p else "no"


static func resolve(w, e: Dictionary) -> void:
	var race := String(e.to)
	if String(e.out) == "ok":
		corrupt(w, race, String(e.get("offer", "poder")))
	else:
		w.msg("%s rechazan el trato de la Torre" % _rw().cap_first(_rw().the_pl(race)))
		_d().add(w, race, "delfo", -4.0)


## El grupo cae bajo la Sombra: cambia de bando y sus criaturas se marcan.
static func corrupt(w, race: String, offer: String = "poder") -> void:
	var D = _d()
	var s: Dictionary = D.st(w)
	if s.cor.has(race):
		return
	for f in D.FAC:
		if f != race and D.pact_of(w, race, f).size() > 0:
			D.break_pact(w, race, f, race) # traición: los aliados quedan atrás
	s.cor[race] = {"t": w.T, "offer": offer, "grip": 100.0, "mult": float(MULT.get(offer, 1.0))}
	for f in D.FAC:
		if f == race or s.cor.has(f):
			continue
		if f != "delfo":
			D.set_rel(w, race, f, minf(D.rel(w, race, f), -65.0))
	if race != "delfo":
		D.make_pact(w, race, "delfo", "alliance", 1.0e6, true) # la nueva lealtad: la Torre
	for f in D.FAC:
		if f != race and s.cor.has(f):
			D.make_pact(w, race, f, "alliance", 1.0e6, true)
	D._bump(s)
	mark(w)
	var R = _rw()
	var p: Variant = target_pos(w, race)
	var home: Vector2 = p if p != null else Vector2.ZERO
	R.news(w, "¡%s han caído bajo la Sombra de la Torre! (%s)" % [R.cap_first(R.the_pl(race)), OFFER_TXT.get(offer, offer)], "delfo", home.x, home.y)
	D._log(s, w, "%s corrompidos" % race)


## Purifica al grupo: vuelven la relación y los bandos de antes.
static func cleanse(w, race: String, by_player: bool = true) -> bool:
	var D = _d()
	var s: Dictionary = D.st(w)
	if not s.cor.has(race):
		return false
	var offer := String(s.cor[race].get("offer", ""))
	s.cor.erase(race)
	for o in w.ents:
		if not o.gone and o.has("corr"):
			if _rw().fac_of(o) == race:
				var m := maxf(0.1, float(o.corr))
				o.dm = float(o.dm) / m
				if offer == "oro":
					o.max = float(o.max) / m
					o.hp = minf(float(o.hp) / m, float(o.max))
				o.erase("corr")
	D.break_pact(w, race, "delfo")
	for f in D.FAC:
		if f == race or s.cor.has(f):
			continue
		var hostile_base: bool = (_rw().HOSTILE.get(race, []) as Array).has(f)
		D.set_rel(w, race, f, -70.0 if hostile_base else 0.0)
	if by_player:
		D.add(w, D.PLAYER, race, 25.0)
	D._bump(s)
	var R = _rw()
	var p: Variant = target_pos(w, race)
	var home: Vector2 = p if p != null else Vector2.ZERO
	R.news(w, "%s se liberan de la Sombra de la Torre" % R.cap_first(R.the_pl(race)), race, home.x, home.y)
	D._log(s, w, "%s purificados" % race)
	return true


## Marca a las criaturas de los grupos corrompidos que aún no lo están.
static func mark(w) -> int:
	var cors := _cors(w)
	if cors.is_empty():
		return 0
	var n := 0
	var R = _rw()
	for o in w.ents:
		if o.gone or o.has("corr") or o.has("dpl"):
			continue
		var f: String = R.fac_of(o)
		if f == "" or not cors.has(f):
			continue
		var c: Dictionary = cors[f]
		var m := float(c.get("mult", 1.0))
		o.corr = m
		o.dm = float(o.dm) * m
		if String(c.get("offer", "")) == "oro":
			o.max = float(o.max) * m
			o.hp = float(o.hp) * m
		n += 1
	return n


## ¿Esta criatura es de un grupo corrompido? (dibujo y pruebas)
static func is_corrupt(w, o: Dictionary) -> bool:
	return _d().corrupted(w, String(_rw().fac_of(o)))


## Dip.on_kill: el jugador abate a un capitán de un grupo corrupto → afloja la marca.
static func on_kill(w, o: Dictionary, fac: String) -> void:
	var cors := _cors(w)
	if not cors.has(fac):
		return
	if not (o.get("hornb", false) or int(o.get("rar", 0)) >= 1 or o.get("boss", false)):
		return
	var c: Dictionary = cors[fac]
	c.grip = float(c.grip) - GRIP_HIT
	if float(c.grip) <= 0.0:
		cleanse(w, fac)
	else:
		w.msg("La marca de la Sombra sobre %s se debilita (%d %%)" % [_rw().the_pl(fac), int(c.grip)])


## Dip: un emisario de la Torre abatido. No se cierra el trato y la Torre tarda en mandar otro.
static func on_stopped(w, e: Dictionary, kf: String) -> void:
	var s: Dictionary = _d().st(w)
	s.cd["cor"] = w.T + CD
	s.cd["cor_stopped"] = float(s.cd.get("cor_stopped", 0.0)) + 1.0
	if kf == _d().PLAYER:
		_d().add(w, _d().PLAYER, String(e.to), 5.0) # impidió que los corrompieran


static func stopped(w) -> int:
	return int(_d().st(w).cd.get("cor_stopped", 0.0))


static func tick(w, _d_: float) -> void:
	var D = _d()
	var s: Dictionary = D.st(w)
	mark(w)
	if not has_tower(w) or w.T < FIRST or float(s.cd.get("cor", 0.0)) > w.T:
		return
	for e in s.env:
		if bool(e.get("sh", false)):
			return
	var best := ""
	var bd := 0.0
	for r in TARGETS:
		if s.cor.has(r) or target_pos(w, r) == null:
			continue
		var d := despair(w, r)
		if d > bd:
			bd = d
			best = r
	s.cd["cor"] = w.T + 60.0
	if best == "" or bd < 0.12 or D._h("cor%d" % int(w.T / 60.0), 8) > 0.6 + bd:
		return
	send_emissary(w, best)
	s.cd["cor"] = w.T + CD


static func save_data(w) -> Dictionary:
	var out := {}
	for r in _cors(w):
		var c: Dictionary = _cors(w)[r]
		out[r] = {"offer": String(c.get("offer", "poder")), "grip": snappedf(float(c.get("grip", 100.0)), 0.1)}
	return out


static func load_data(w, d) -> void:
	var s: Dictionary = _d().st(w)
	s.cor = {}
	if not (d is Dictionary):
		return
	for r in d:
		var c = d[r]
		if _d().FAC.has(String(r)) and c is Dictionary:
			var of := String(c.get("offer", "poder"))
			of = of if MULT.has(of) else "poder"
			s.cor[String(r)] = {"t": w.T, "offer": of, "grip": clampf(float(c.get("grip", 100.0)), 1.0, 100.0), "mult": float(MULT[of])}
