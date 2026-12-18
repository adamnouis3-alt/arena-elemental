## Hombres de la colina (not in the reference; user request): hire the hill guards and the fit villagers of the
## Salón de la Colina as followers that walk with you, hold a spot, fight at your side and use the horn.
##
## HIRING: E on a hill guard (town_folk.gd o.hill_guard) or a villager / smith (aldeano_colina, herrero_colina)
## opens the offer ("¿Te unes a mí?", speech line + message with the price); E again within OFFER_T s pays.
##   price  = BASE[kind].p · (1 + 0.03·lvl) · (1 − min(0.35, 0.007·rep))     (half to re-hire a fallen man)
##   cap    = clamp(2 + lvl / 5 + rep / 25, 2, 8) active men (4 at level 10)
## rep (fama en la colina) grows with every enemy your men kill (+1) and with camps taken for la colina (+10;
## race_wars.gd). The hired man leaves the town (its slot refills) and keeps his model and kind.
## FOLLOWERS reuse pets.gd ownership: o.tame = true, o.owner = the player's net id (pets.gd owner_of, co-op
## owner id; not hurt by players, enemies target them like pets, pets.gd pet_hurt / pet_die / on_pet_die with
## the hooks below) but none of the pet stats or scaling (tame_ent is not used; pets.gd skips kinds with no
## TAME entry). Their AI is ai() (mobs.gd hook through race_wars.gd ai()):
##   - follow ("seg"): a slot of FSLOTS behind the owner in the owner's frame, matching the owner's speed with
##     a catch-up term (smooth, no jitter: dead zone, then velocity matching), teleport beyond TELE m;
##   - hold ("esp"): each keeps a spot around where you stood, facing the way you faced;
##   - attack my target ("atq"): the enemy under the crosshair (or the nearest threat), then back to follow;
##   - home ("casa"): they walk back to the town and wait there (rejoin for free with E or the menu).
##   Threats: hostile races of la colina (race_wars.gd HOSTILE: goblins, orcs, dark elves) and anything angry
##   near the owner / the held spot (LEASH). The fight itself is race_wars.gd fight(): npc_ai.gd steer gives
##   them the duel behaviour (circling, guard, attack tokens, morale from race_wars.gd morale(), retreat
##   when hurt), and a man under half health blows his horn once per HORN_CD: every other man of the owner
##   within HORN_R comes to help against that enemy. Guard blocks 75 %, armour 15 / 30 %.
## LEVELS AND GEAR: they level with their owner (hp / damage per level, BASE); E on your own man gives him
## your best spare weapon (+half its damage) or armour from the inventory (the old one comes back).
## DEATH: on_pet_die → he is carried back to the town; after RESPAWN_T s he waits there to be hired again
## at half price. ROSTER: w meta "rec" {list: [{id, kind, nm, lvl, st: act|casa|dead|paga, rt, arma, arm}],
## rep}; saved as "rec" by save_game.gd (save_data / load_data, tolerant). Active men missing in the world
## (after loading, after a co-op join) are spawned next to the player.
## ORDERS: O opens the command panel (race_wars_visual.gd: orders + war map): 1 seguir · 2 esperar aquí ·
## 3 atacar mi objetivo · 4 volver a casa · 5 llamar a los que esperan en la colina (inside the town).
## CO-OP: host-authoritative. A client pays and keeps its roster; it sends {t:'rec', op: hire|ord|gear|spawn}
## and the host converts / commands / spawns the men with owner = that client (owner_of follows them);
## deaths come back through pets.gd's petdie message, "home" arrivals as {op:'home'}.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const BASE := {
	# hired men are helpers, not heroes: well below a camp warrior of the same level (user: "not so strong")
	"guardia_colina": {"hp": 110.0, "hpl": 9.0, "dm": 9.0, "dml": 0.8, "p": 60.0, "n": "guardia"},
	"herrero_colina": {"hp": 80.0, "hpl": 7.0, "dm": 7.0, "dml": 0.7, "p": 35.0, "n": "herrero"},
	"aldeano_colina": {"hp": 65.0, "hpl": 6.0, "dm": 5.5, "dml": 0.6, "p": 25.0, "n": "aldeano"},
}
const NAMES := ["Bruno", "Tomás", "Rodrigo", "Gonzalo", "Íñigo", "Martín", "Sancho", "Álvaro", "Diego", "Nuño", "Fermín",
	"Lope", "Ramiro", "Bernardo", "Pelayo", "Mendo", "Tello", "Vasco", "Gil", "Ordoño"]
const ORDERS := {"seg": "te sigue", "esp": "espera", "atq": "ataca", "casa": "vuelve a casa"}
## follow slots [right, back] in the owner's frame
const FSLOTS := [[-1.6, -2.0], [1.6, -2.0], [-2.7, -4.0], [2.7, -4.0], [0.0, -5.2], [-3.8, -6.0], [3.8, -6.0], [0.0, -7.6]]
const TALK_R := 3.4
const OFFER_T := 8.0
const RESPAWN_T := 300.0
const TELE := 60.0
## how far from you (seg) / their post (esp) they will go to fight on their own: short, so an order holds
const LEASH := {"seg": 9.0, "esp": 6.0, "atq": 40.0, "casa": 4.0}
const HORN_R := 75.0
const HORN_CD := 40.0
const HELP_T := 20.0
const ARM := {"armcuero": 0.85, "armhierro": 0.7}
const MAX_FAIL := 3
const STUCK_T := 2.0
const LINES_ORD := {"seg": "¡Te seguimos!", "esp": "Esperamos aquí.", "atq": "¡A por él!", "casa": "Volvemos a la colina."}


static var _c_rw = null


static func _rw():
	if _c_rw == null:
		_c_rw = load("res://scripts/sim/race_wars.gd")
	return _c_rw


static var _c_mobs = null


static func _mobs():
	if _c_mobs == null:
		_c_mobs = load("res://scripts/sim/mobs.gd")
	return _c_mobs


static var _c_npc = null


static func _npc():
	if _c_npc == null:
		_c_npc = load("res://scripts/sim/npc_ai.gd")
	return _c_npc


static var _c_tf = null


static func _tf():
	if _c_tf == null:
		_c_tf = load("res://scripts/sim/town_folk.gd")
	return _c_tf


# ======================================================================= roster
static func st(w) -> Dictionary:
	if not w.has_meta("rec"):
		w.set_meta("rec", {"list": [], "rep": 0.0, "menu": false, "offer": null, "fail": 0, "busy": false, "off": false,
			"net_t": 0.0, "msg": {}})
	return w.get_meta("rec")


static func entry(w, id: String):
	for e in st(w).list:
		if String(e.id) == id:
			return e
	return null


static func active(w) -> Array:
	return (st(w).list as Array).filter(func(e): return String(e.st) == "act")


static func cap(w) -> int:
	return clampi(2 + int(w.P.lvl) / 5 + int(float(st(w).rep) / 25.0), 2, 8)


static func price(w, kind: String, rehire: bool = false) -> int:
	var b: Dictionary = BASE.get(kind, BASE.aldeano_colina)
	var p := float(b.p) * (1.0 + 0.03 * float(w.P.lvl)) * (1.0 - minf(0.35, 0.007 * float(st(w).rep)))
	return maxi(1, int(ceil(p * (0.5 if rehire else 1.0))))


static func add_rep(w, n: float) -> void:
	var s := st(w)
	s.rep = clampf(float(s.rep) + n, 0.0, 100.0)


static func me(w) -> String:
	return Coop.my_net_id(w)


static func is_mine(w, o: Dictionary) -> bool:
	return o.has("rec") and o.tame and String(o.get("owner", "")) == me(w)


## A man of the town that can be hired: a hill guard at his post or a male villager / the smith.
static func candidate(o: Dictionary) -> bool:
	if o.gone or o.dead or o.tame or o.has("rec") or o.has("recw") or String(o.get("cap", "")) != "":
		return false
	if o.kind == "guardia_colina":
		return o.has("hill_guard") and float(o.get("angry", 0.0)) <= 0
	return (o.kind == "aldeano_colina" or o.kind == "herrero_colina") and o.get("folk", false) and not o.has("bld")


static func stats(kind: String, lvl: int, arma: String, arm: String) -> Dictionary:
	var b: Dictionary = BASE.get(kind, BASE.aldeano_colina)
	var mx := float(b.hp) + float(b.hpl) * float(maxi(0, lvl - 1))
	var dm := float(b.dm) + float(b.dml) * float(maxi(0, lvl - 1))
	if arma != "":
		dm += float(Ref.wpn(arma).get("dmg", 0)) * 0.5
	return {"max": mx, "dm": dm, "arm": float(ARM.get(arm, 1.0))}


static func apply_stats(o: Dictionary, lvl: int) -> void:
	var R: Dictionary = o.rec
	var s := stats(String(o.kind), lvl, String(R.get("arma", "")), String(R.get("arm", "")))
	var f: float = float(o.hp) / maxf(1.0, float(o.max)) if float(o.get("max", 0.0)) > 0 else 1.0
	o.max = s.max
	o.hp = clampf(s.max * f, 1.0, s.max)
	o.dm = s.dm
	o.lvl = lvl


static func _name_for(w, id: String) -> String:
	var used := {}
	for e in st(w).list:
		used[String(e.nm)] = true
	var k := int(_npc().hrand({"id": id}, 31) * NAMES.size())
	for i in NAMES.size():
		var n: String = NAMES[(k + i) % NAMES.size()]
		if not used.has(n):
			return n
	return NAMES[k]


static func new_id(w, owner: String) -> String:
	var s := st(w)
	s.nid = int(s.get("nid", 0)) + 1
	# nid is already unique in this world. Mixing in the clock made every hire a new duel
	# personality (npc_ai.hrand keys off the id), so the same fight did not repeat.
	return "rc%d_%x" % [int(s.nid), hash(owner + str(int(s.nid))) & 0xFFFFF]


# ======================================================================= interaction (interact.gd)
## {k:'rec', o, m: hire|own|wait} for the man in front of the player within TALK_R m, or null.
static func find_target(w):
	var P = w.P
	if P.dead > 0 or P.mount != null:
		return null
	var best = null
	var bd := TALK_R
	var mode := ""
	for o in w.ents:
		if o.gone or o.dead:
			continue
		var m := ""
		if is_mine(w, o):
			# your own men only when you face one right in front of you (followers stand behind you)
			var dx: float = o.pos.x - P.pos.x
			var dz: float = o.pos.z - P.pos.z
			if JS.hypot(dx, dz) > 2.0 or absf(JS.wrap_a(atan2(dx, dz) - float(P.face))) > 0.6:
				continue
			m = "own"
		elif o.has("recw") and entry(w, String(o.recw)) != null:
			m = "wait"
		elif candidate(o):
			m = "hire"
		else:
			continue
		var d := JS.hypot(o.pos.x - P.pos.x, o.pos.z - P.pos.z)
		if d < bd and absf(o.pos.y - P.pos.y) < 2.5:
			bd = d
			best = o
			mode = m
	return {"k": "rec", "o": best, "m": mode} if best != null else null


static func t_label(w, tg: Dictionary) -> String:
	var o: Dictionary = tg.o
	match String(tg.get("m", "")):
		"own":
			return "Dar equipo a %s" % String(o.rec.get("nm", "tu hombre"))
		"wait":
			var e = entry(w, String(o.recw))
			if e != null and String(e.st) == "paga":
				return "Volver a contratar a %s (%d monedas)" % [String(e.nm), price(w, String(e.kind), true)]
			return "%s: vuelve a tu servicio" % (String(e.nm) if e != null else "")
	var off = st(w).offer
	var p := price(w, String(o.kind))
	if off is Dictionary and String(off.id) == String(o.id) and float(off.t) > w.T:
		return "Pagar %d monedas: «¡Únete a mí!»" % p
	return "¿Te unes a mí? · %s (%d monedas)" % [String(BASE.get(o.kind, BASE.aldeano_colina).n), p]


## E on a man (interact.gd interact_other).
static func use(w, tg: Dictionary) -> void:
	var o: Dictionary = tg.o
	var RW = _rw()
	match String(tg.get("m", "")):
		"own":
			give_gear(w, o)
			return
		"wait":
			rejoin(w, o)
			return
	var s := st(w)
	var p := price(w, String(o.kind))
	var off = s.offer
	if not (off is Dictionary and String(off.id) == String(o.id) and float(off.t) > w.T):
		s.offer = {"id": String(o.id), "t": w.T + OFFER_T}
		RW.say(w, o, "¿Unirme a ti? Por %d monedas, cuenta conmigo." % p)
		w.msg("%s: «Por %d monedas, cuenta conmigo.» · E otra vez para aceptar" % [cap_first(String(BASE.get(o.kind, BASE.aldeano_colina).n)), p])
		return
	s.offer = null
	if active(w).size() >= cap(w):
		w.msg("Ya llevas %d hombres: sube de nivel o gana fama en la colina para llevar más" % active(w).size())
		return
	if int(w.P.inv.get("moneda", 0)) < p:
		RW.say(w, o, "Sin %d monedas no me muevo de aquí." % p)
		w.msg("Te faltan monedas (%d / %d)" % [int(w.P.inv.get("moneda", 0)), p])
		return
	hire(w, o, p)


static func cap_first(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s


## Pays and takes the man into service (the host converts the creature; a client asks the host).
static func hire(w, o: Dictionary, p: int) -> Dictionary:
	var owner := me(w)
	var rid := new_id(w, owner)
	var e := {"id": rid, "kind": String(o.kind), "nm": _name_for(w, rid), "lvl": int(w.P.lvl), "st": "act", "rt": 0.0, "arma": "", "arm": "", "pd": p}
	w.P.inv.moneda = int(w.P.inv.get("moneda", 0)) - p
	st(w).list.append(e)
	if Coop.auth(w):
		enlist(w, o, owner, e)
	else:
		Coop.of(w).send({"t": "rec", "op": "hire", "id": String(o.id), "e": e})
	_rw().say(w, o, "¡Cuenta conmigo!")
	w.msg("%s se une a ti (%d/%d) · O: órdenes y mapa de guerra" % [String(e.nm), active(w).size(), cap(w)])
	return e


## Host: the creature becomes a follower of `owner` (pets.gd ownership, recruit AI).
static func enlist(w, o: Dictionary, owner: String, e: Dictionary) -> void:
	for k in ["folk", "folk_slot", "folk_spot", "folk_step", "folk_wait", "folk_stuck", "hill_guard", "guard", "recw", "home", "watch"]:
		o.erase(k)
	o.id = String(e.id)
	o.tame = true
	o.owner = owner
	o.ridden = false
	o.angry = 0.0
	o.camp = null
	o.hornb = false # no npc_ai.gd horn: recruits blow their own (call the owner's men)
	o.wt = 99.0
	o.rec = {"nm": String(e.nm), "ord": "seg", "slot": 0, "hx": o.pos.x, "hz": o.pos.z, "hf": 0.0, "tid": "", "help": 0.0,
		"arma": String(e.get("arma", "")), "arm": String(e.get("arm", "")), "hit": -99.0, "hcd": 0.0, "oh": 0.0}
	o.max = 0.0
	apply_stats(o, maxi(1, int(e.get("lvl", 1))))
	o.hp = o.max
	o.col = Ref.mob(o.kind).get("col", o.col)


## Host: a man of the roster appears at p (load, join, rejoin).
static func spawn_entry(w, e: Dictionary, owner: String, p: Vector3):
	if not BASE.has(String(e.get("kind", ""))):
		return null
	var o = w.find_ent(String(e.id))
	if o != null:
		return o
	o = _mobs().mk_mob(w, String(e.kind), p.x, p.z, String(e.id), {"lvl": maxi(1, int(e.get("lvl", 1))), "rar": 0})
	o.pos = Vector3(p.x, w.ground_at(p.x, p.z, p.y + 1.0), p.z)
	enlist(w, o, owner, e)
	return o


static func rejoin(w, o: Dictionary) -> void:
	var e = entry(w, String(o.get("recw", "")))
	if e == null:
		return
	if active(w).size() >= cap(w):
		w.msg("Ya llevas %d hombres" % active(w).size())
		return
	if String(e.st) == "paga":
		var p := price(w, String(e.kind), true)
		if int(w.P.inv.get("moneda", 0)) < p:
			w.msg("Te faltan monedas (%d / %d)" % [int(w.P.inv.get("moneda", 0)), p])
			return
		w.P.inv.moneda = int(w.P.inv.get("moneda", 0)) - p
	e.st = "act"
	e.lvl = int(w.P.lvl)
	if Coop.auth(w):
		enlist(w, o, me(w), e)
	_rw().say(w, o, "¡De vuelta a tu servicio!")
	w.msg("%s vuelve a tu servicio" % String(e.nm))


## Gives the man the best spare weapon (better than his) or else armour from the inventory.
static func give_gear(w, o: Dictionary) -> void:
	var P = w.P
	var R: Dictionary = o.rec
	var cur := float(Ref.wpn(String(R.get("arma", ""))).get("dmg", 0)) if String(R.get("arma", "")) != "" else 0.0
	var best := ""
	var bd := cur
	for k in Ref.t("WPN"):
		if k == "puno" or int(P.inv.get(k, 0)) <= 0:
			continue
		var d := float(Ref.wpn(k).get("dmg", 0))
		if d > bd:
			bd = d
			best = k
	var e = entry(w, String(o.id))
	if best != "":
		P.inv[best] = int(P.inv[best]) - 1
		if String(R.get("arma", "")) != "":
			P.inv[String(R.arma)] = int(P.inv.get(String(R.arma), 0)) + 1
		R.arma = best
		if e != null:
			e.arma = best
		_send_gear(w, o)
		apply_stats(o, int(o.lvl))
		_rw().say(w, o, "Buen acero. Gracias.")
		w.msg("Das %s a %s" % [Ref.item_name(best).to_lower(), String(R.nm)])
		return
	for a in ["armhierro", "armcuero"]:
		if int(P.inv.get(a, 0)) > 0 and float(ARM[a]) < float(ARM.get(String(R.get("arm", "")), 1.0)):
			P.inv[a] = int(P.inv[a]) - 1
			if String(R.get("arm", "")) != "":
				P.inv[String(R.arm)] = int(P.inv.get(String(R.arm), 0)) + 1
			R.arm = a
			if e != null:
				e.arm = a
			_send_gear(w, o)
			_rw().say(w, o, "Con esto aguantaré más.")
			w.msg("Das %s a %s" % [Ref.item_name(a).to_lower(), String(R.nm)])
			return
	w.msg("No tienes armas ni armaduras mejores de sobra para %s" % String(R.nm))


static func _send_gear(w, o: Dictionary) -> void:
	if not Coop.auth(w):
		Coop.of(w).send({"t": "rec", "op": "gear", "id": String(o.id), "arma": String(o.rec.arma), "arm": String(o.rec.get("arm", ""))})


# ======================================================================= orders
## O / 1-5 while the panel is open (main.gd). True when the key was used.
static func key(w, code: int, fwd: Vector3) -> bool:
	var s := st(w)
	if code == KEY_O:
		s.menu = not bool(s.menu)
		return true
	if not bool(s.menu):
		return false
	match code:
		KEY_1: order(w, "seg", fwd)
		KEY_2: order(w, "esp", fwd)
		KEY_3: order(w, "atq", fwd)
		KEY_4: order(w, "casa", fwd)
		KEY_5: call_waiting(w)
		_: return false
	s.menu = false
	return true


static func my_ents(w) -> Array:
	var a: Array = []
	for o in w.ents:
		if not o.gone and not o.dead and is_mine(w, o):
			a.append(o)
	return a


## Gives an order to all the player's men. fwd: camera forward (for "atq").
static func order(w, ord: String, fwd: Vector3 = Vector3.ZERO) -> bool:
	if active(w).is_empty():
		w.msg("No tienes hombres a tus órdenes: contrátalos en el Salón de la Colina (E)")
		return false
	var P = w.P
	var m := {"t": "rec", "op": "ord", "ord": ord, "tid": "", "x": P.pos.x, "z": P.pos.z, "f": P.face}
	if ord == "atq":
		var e = aim_target(w, fwd)
		if e == null:
			w.msg("No ves a ningún enemigo al que atacar")
			return false
		m.tid = String(e.id)
	apply_order(w, me(w), m)
	if not Coop.auth(w):
		Coop.of(w).send(m)
	w.msg("Tus hombres: «%s»" % String(LINES_ORD.get(ord, "")))
	return true


## Host side of an order for every man of `owner` (also the client's request).
static func apply_order(w, owner: String, m: Dictionary) -> void:
	var ord := String(m.get("ord", "seg"))
	if not ORDERS.has(ord):
		return
	var i := 0
	var men: Array = []
	for o in w.ents:
		if not o.gone and o.has("rec") and o.tame and String(o.get("owner", "")) == owner:
			men.append(o)
	men.sort_custom(func(a, b): return int(a.rec.slot) < int(b.rec.slot))
	var spoke := false
	for o in men:
		var R: Dictionary = o.rec
		R.ord = ord
		R.tid = String(m.get("tid", ""))
		R.help = 0.0
		if ord == "esp":
			var sl: Array = FSLOTS[mini(i, FSLOTS.size() - 1)]
			var off: Vector2 = _rw()._rot(float(sl[0]) * 1.2, float(sl[1]) * 0.8, float(m.get("f", 0.0)))
			R.hx = float(m.get("x", o.pos.x)) + off.x
			R.hz = float(m.get("z", o.pos.z)) + off.y
			R.hf = float(m.get("f", 0.0))
		if not spoke:
			_rw().say(w, o, String(LINES_ORD.get(ord, "")))
			spoke = true
		i += 1


## The hostile creature under the crosshair (within 40 m, 0.35 rad), else the nearest threat within 20 m.
static func aim_target(w, fwd: Vector3):
	var P = w.P
	var f2 := Vector2(fwd.x, fwd.z)
	var best = null
	var bs := INF
	for e in w.ents:
		if e.gone or e.dead or e.tame or e.get("folk", false) or e.kind == "golem" or String(e.get("cap", "")) != "":
			continue
		if e.has("hill_guard") or e.has("rwg"):
			continue
		var d := Vector2(e.pos.x - P.pos.x, e.pos.z - P.pos.z)
		var l := d.length()
		if l > 40.0:
			continue
		var sc := l
		if f2.length() > 0.1 and l > 0.5:
			var a := absf(f2.angle_to(d))
			if a > 0.35:
				if l > 20.0:
					continue
				sc += 30.0 # not aimed at: only as a fallback
			sc += a * 20.0
		if sc < bs:
			bs = sc
			best = e
	return best


## 5: men waiting in the town (sent home, or back from death) join again — only inside the town.
static func call_waiting(w) -> void:
	var L: Dictionary = _tf().town(w)
	if L.is_empty() or JS.hypot(w.P.pos.x - float(L.x), w.P.pos.z - float(L.z)) > float(L.r) + 15.0:
		w.msg("Tienes que estar en el Salón de la Colina para llamar a los que esperan allí")
		return
	var n := 0
	for e in st(w).list:
		if String(e.st) == "casa" or String(e.st) == "paga":
			if active(w).size() >= cap(w):
				break
			if String(e.st) == "paga":
				var p := price(w, String(e.kind), true)
				if int(w.P.inv.get("moneda", 0)) < p:
					continue
				w.P.inv.moneda = int(w.P.inv.moneda) - p
			e.st = "act"
			e.lvl = int(w.P.lvl)
			var o = w.find_ent(String(e.id))
			if o != null and Coop.auth(w):
				enlist(w, o, me(w), e)
			n += 1
	w.msg("%d hombre%s vuelve%s contigo" % [n, "" if n == 1 else "s", "" if n == 1 else "n"] if n > 0 else "Nadie te espera en la colina")


# ======================================================================= AI (race_wars.gd ai → mobs.gd)
static func ai(w, o: Dictionary, dt: float, t: float) -> Array:
	# stuck detection (a ledge or a wall the mob physics will not let him through): wanted to move, did not
	var R0: Dictionary = o.rec
	var p2 := Vector2(o.pos.x, o.pos.z)
	var lp = R0.get("lp")
	# peleando no cuenta: pegado al enemigo no avanza y antes «se atascaba» y dejaba de defenderse 5 s
	if lp is Vector2 and float(R0.get("lsp", 0.0)) > 1.5 and dt > 0 and String(o.get("rwe", "")) == "":
		if p2.distance_to(lp) < float(R0.lsp) * dt * 0.15:
			R0.stk = float(R0.get("stk", 0.0)) + dt
		else:
			R0.stk = maxf(0.0, float(R0.get("stk", 0.0)) - dt * 2.0)
	else:
		R0.stk = maxf(0.0, float(R0.get("stk", 0.0)) - dt)
	R0.lp = p2
	var res := _ai(w, o, dt, t)
	R0.lsp = float(res[2]) if res.size() >= 3 else 0.0
	return res


static func _ai(w, o: Dictionary, dt: float, t: float) -> Array:
	var ow = _mobs().owner_of(w, o)
	if ow == null:
		_mobs().remove_ent(w, o)
		return [0.0, 0.0, 0.0, null, false]
	var R: Dictionary = o.rec
	var RW = _rw()
	var spd: float = float(Ref.mob(o.kind).get("spd", 5.0))
	R.hcd = maxf(0.0, float(R.get("hcd", 0.0)) - dt)
	R.help = maxf(0.0, float(R.get("help", 0.0)) - dt)
	o.hornt = maxf(0.0, float(o.get("hornt", 0.0)) - dt)
	if int(ow.get("lvl", 1)) != int(o.lvl):
		apply_stats(o, maxi(1, int(ow.get("lvl", 1))))
	# owner's heading and velocity (local: the player's; remote: from its movement)
	var op := Vector2(ow.pos.x, ow.pos.z)
	var prev = R.get("op")
	var ov := Vector2.ZERO
	if prev is Vector2 and dt > 0:
		ov = (op - prev) / dt
		if ov.length() > 30.0:
			ov = Vector2.ZERO
	R.op = op
	R.ov = (R.get("ov", Vector2.ZERO) as Vector2).lerp(ov, minf(1.0, dt * 6.0)) if R.get("ov") is Vector2 else ov
	ov = R.ov
	if bool(ow.get("local", false)):
		R.oh = float(w.P.face)
	elif ov.length() > 0.6:
		R.oh = atan2(ov.x, ov.y)
	var ord := String(R.ord)
	var dw := JS.hypot(ow.pos.x - o.pos.x, ow.pos.z - o.pos.z)
	R.nof = maxf(0.0, float(R.get("nof", 0.0)) - dt)
	if float(R.get("stk", 0.0)) > STUCK_T:
		# cannot get there: give up the target for a while; a follower finds his way back to the owner
		R.stk = 0.0
		R.nof = 5.0
		R.tid = ""
		R.help = 0.0
		o.rwe = ""
		if ord == "atq":
			R.ord = "seg"
			ord = "seg"
			RW.say(w, o, "No puedo llegar hasta ahí.")
		if ord == "seg" and dw > 6.0:
			dw = TELE + 1.0
	if ord == "seg" and dw > TELE:
		var b: Vector2 = RW._rot(0.0, -3.0, float(R.oh))
		var gx: float = ow.pos.x + b.x
		var gz: float = ow.pos.z + b.y
		o.pos = Vector3(gx, w.ground_at(gx, gz, ow.pos.y + 1.0), gz)
		o.vx = 0.0
		o.vz = 0.0
	if ord == "casa" and dw > 140.0: # far from the owner: they are home by now
		_arrive_home(w, o)
		return [0.0, 0.0, 0.0, null, false]
	# enemy
	var anchor := Vector3(ow.pos.x, ow.pos.y, ow.pos.z)
	if ord == "esp":
		anchor = Vector3(float(R.hx), o.pos.y, float(R.hz))
	elif ord == "casa":
		anchor = o.pos
	var e = null
	if String(R.get("tid", "")) != "" and (ord == "atq" or float(R.help) > 0):
		e = w.find_ent(String(R.tid))
		if e == null or e.gone or e.dead or e.tame or String(e.get("cap", "")) != "":
			e = null
			R.tid = ""
			R.help = 0.0
			if ord == "atq":
				R.ord = "seg"
				ord = "seg"
				RW.say(w, o, "Hecho.")
		else:
			o.rwe = String(e.id)
	if e == null and float(R.nof) <= 0:
		e = RW.enemy_for(w, o, dt, float(LEASH.get(ord, 18.0)), anchor)
	if e == null and ord != "casa" and float(R.nof) <= 0:
		e = _threat(w, o, anchor, float(LEASH.get(ord, 18.0)))
	if e != null:
		var res: Array = RW.fight(w, o, e, dt, t)
		_horn_check(w, o, e)
		return res
	o.rwe = ""
	o.wind = 0.0
	o.press = false
	o.flee = 0.0
	o.sw = maxf(0.0, float(o.get("sw", 0.0)) - dt * 2.2)
	o.pose = 0
	o.af = int(o.get("af", 0)) & ~(1 | 2 | 4 | 16) | (8 if float(o.get("hornt", 0.0)) > 0 else 0)
	if w.T - float(R.get("hit", -99.0)) > 8.0:
		o.hp = minf(float(o.max), float(o.hp) + float(o.max) * 0.01 * dt)
	match ord:
		"esp":
			return _goto(o, Vector2(float(R.hx), float(R.hz)), spd, float(R.hf), Vector2.ZERO)
		"casa":
			var L: Dictionary = _tf().town(w)
			if L.is_empty():
				_arrive_home(w, o)
				return [0.0, 0.0, 0.0, null, false]
			var hall: Vector2 = L.hall if L.has("hall") else Vector2(float(L.x), float(L.z))
			if JS.hypot(o.pos.x - hall.x, o.pos.z - hall.y) < 6.0:
				_arrive_home(w, o)
				return [0.0, 0.0, 0.0, null, false]
			return _goto(o, hall, spd * 0.6, 0.0, Vector2.ZERO)
	# follow: own slot behind the owner
	var sl: Array = FSLOTS[mini(int(R.slot), FSLOTS.size() - 1)]
	var off: Vector2 = RW._rot(float(sl[0]), float(sl[1]), float(R.oh))
	var tg := op + off
	var res2 := _goto(o, tg, spd, float(R.oh), ov)
	# do not shove the owner
	if dw < 1.4 and dw > 0.01:
		var ax: float = (o.pos.x - ow.pos.x) / dw
		var az: float = (o.pos.z - ow.pos.z) / dw
		var mx: float = float(res2[0]) * float(res2[2]) + ax * 2.0
		var mz: float = float(res2[1]) * float(res2[2]) + az * 2.0
		var ml := JS.hypot(mx, mz)
		if ml > 0.01:
			res2 = [mx / ml, mz / ml, ml, null, false]
	return res2


## Smooth arrival: dead zone, then the leader's velocity plus a catch-up term (mobs.gd lerps the velocity).
static func _goto(o: Dictionary, tg: Vector2, spd: float, face: float, ov: Vector2) -> Array:
	var d := Vector2(tg.x - o.pos.x, tg.y - o.pos.z)
	var l := d.length()
	if l < 0.5:
		if ov.length() < 0.4:
			o.face = face
			return [0.0, 0.0, 0.0, null, true]
		return [ov.x / ov.length(), ov.y / ov.length(), ov.length(), null, false]
	# your pace plus a gentle catch-up (no jogging past you); only far behind do they hurry
	var top := maxf(spd * 1.4, ov.length() * 1.15) if l > 10.0 else maxf(spd, ov.length() * 1.05)
	var want := ov + d / l * minf(l * 0.7, 1.5 if l < 8.0 else spd * 1.3)
	var wl := want.length()
	if wl < 0.05:
		return [0.0, 0.0, 0.0, null, false]
	return [want.x / wl, want.y / wl, minf(wl, top), null, false]


## Anything angry near the anchor and not friendly to la colina (beasts, elves that attack you...).
static func _threat(w, o: Dictionary, anchor: Vector3, r: float):
	var best = null
	var bd := r * 0.8
	for e in w.ents:
		if e.gone or e.dead or e.tame or e.get("folk", false) or e.get("boss", false) or e.kind == "golem" or String(e.get("cap", "")) != "":
			continue
		if e.has("hill_guard") or e.has("rwg") or _rw().fac_of(e) == "colina":
			continue
		if float(e.get("angry", 0.0)) <= 0 and int(e.get("aws", 0)) < 2:
			continue
		var d := JS.hypot(e.pos.x - anchor.x, e.pos.z - anchor.z)
		if d < bd:
			bd = d
			best = e
	if best != null:
		o.rwe = String(best.id)
	return best


## Under half health, in a fight: the horn calls the owner's other men against this enemy.
static func _horn_check(w, o: Dictionary, e: Dictionary) -> void:
	var R: Dictionary = o.rec
	if float(R.hcd) > 0 or float(o.hp) > float(o.max) * 0.5:
		return
	var n := 0
	for x in w.ents:
		if x == o or x.gone or x.dead or not x.has("rec") or String(x.get("owner", "")) != String(o.owner):
			continue
		if JS.hypot(x.pos.x - o.pos.x, x.pos.z - o.pos.z) > HORN_R:
			continue
		x.rec.tid = String(e.id)
		x.rec.help = HELP_T
		n += 1
	if n == 0:
		return
	for x in w.ents: # one horn per group at a time
		if x.has("rec") and String(x.get("owner", "")) == String(o.owner):
			x.rec.hcd = HORN_CD
	o.hornt = 1.4
	var p := Vector3(o.pos.x, o.pos.y + float(o.cy) * 2, o.pos.z)
	w.fx({"k": "horn", "x": o.pos.x, "z": o.pos.z, "p": p, "r": HORN_R, "fac": "colina"}) # the hill men's horn
	load("res://scripts/sim/camps.gd").bmsg(w, o.pos.x, o.pos.z, "¡%s toca el cuerno! Tus hombres acuden" % String(R.nm), 0.1)


static func _arrive_home(w, o: Dictionary) -> void:
	var owner := String(o.get("owner", ""))
	var id := String(o.id)
	_mobs().remove_ent(w, o)
	if owner == me(w):
		var e = entry(w, id)
		if e != null:
			e.st = "casa"
	else:
		var cn = Coop.of(w)
		if cn != null:
			cn.send_to(owner, {"t": "rec", "op": "home", "id": id})


## pets.gd pet_hurt hook: guard (facing the enemy with the guard up) and armour. Returns the damage taken.
static func mitigate(w, o: Dictionary, d: float) -> float:
	var R: Dictionary = o.rec
	R.hit = w.T
	o.erase("rwby") # his guard, parries and chambers are duel_ai.gd's (receive), before the blow gets here
	return d * float(ARM.get(String(R.get("arm", "")), 1.0))


## pets.gd on_pet_die hook (owner side): the man is carried home; he can be hired again later.
static func on_died(w, id: String) -> bool:
	var e = entry(w, id)
	if e == null:
		return false
	e.st = "dead"
	e.rt = RESPAWN_T
	w.msg("%s ha caído. Lo llevan al Salón de la Colina: en %d min podrás volver a contratarlo" % [String(e.nm), int(RESPAWN_T / 60.0)])
	return true


static func on_kill(w, _o: Dictionary, _e: Dictionary) -> void:
	add_rep(w, 1.0)


static func count_near(w, x: float, z: float, r: float) -> int:
	var n := 0
	for o in w.ents:
		if not o.gone and not o.dead and o.has("rec") and o.tame and JS.hypot(o.pos.x - x, o.pos.z - z) < r:
			n += 1
	return n


# ======================================================================= tick
static func safe_tick(w, dt: float) -> void:
	var s := st(w)
	if bool(s.off):
		return
	if bool(s.busy):
		s.fail = int(s.fail) + 1
		if int(s.fail) >= MAX_FAIL:
			s.off = true
			push_warning("recruits: disabled after repeated errors")
			return
	s.busy = true
	tick(w, dt)
	s.busy = false


static func tick(w, dt: float) -> void:
	var s := st(w)
	var off = s.offer
	if off is Dictionary and float(off.t) < w.T:
		s.offer = null
	for e in s.list:
		if String(e.st) == "dead":
			e.rt = float(e.rt) - dt
			if float(e.rt) <= 0:
				e.st = "paga"
				w.msg("%s ha vuelto al Salón de la Colina: puedes volver a contratarlo por %d monedas" % [String(e.nm), price(w, String(e.kind), true)])
	if Coop.auth(w):
		_slots(w)
		if not w.P.adm.noai and w.P.dead <= 0 and w.generated:
			_spawn_missing(w, dt)
	else:
		s.net_t = float(s.net_t) - dt
		var cn = Coop.of(w)
		if float(s.net_t) <= 0 and cn != null and cn.role() == "client" and cn.get("welcomed") == true:
			s.net_t = 5.0
			var want: Array = []
			for e in s.list:
				if String(e.st) == "act" and w.find_ent(String(e.id)) == null:
					want.append(e.duplicate())
			if not want.is_empty():
				cn.send({"t": "rec", "op": "spawn", "list": want, "x": w.P.pos.x, "y": w.P.pos.y, "z": w.P.pos.z})


## Follow slots in hire order, per owner.
static func _slots(w) -> void:
	var by := {}
	for o in w.ents:
		if not o.gone and o.has("rec") and o.tame:
			var k := String(o.get("owner", ""))
			if not by.has(k):
				by[k] = []
			by[k].append(o)
	for k in by:
		var a: Array = by[k]
		a.sort_custom(func(x, y): return String(x.id) < String(y.id))
		for i in a.size():
			a[i].rec.slot = i


## The host's own roster: active men missing in the world appear next to the player; men waiting in the
## town (sent home / back from death) stand in the streets while the player is near the town.
static func _spawn_missing(w, _dt: float) -> void:
	var s := st(w)
	var P = w.P
	var i := 0
	for e in s.list:
		var o = w.find_ent(String(e.id))
		if String(e.st) == "act":
			if o == null:
				var b: Vector2 = _rw()._rot(float(FSLOTS[i % FSLOTS.size()][0]), float(FSLOTS[i % FSLOTS.size()][1]), float(P.face))
				spawn_entry(w, e, me(w), Vector3(P.pos.x + b.x, P.pos.y, P.pos.z + b.y))
			elif not o.tame:
				enlist(w, o, me(w), e)
			i += 1
		elif (String(e.st) == "casa" or String(e.st) == "paga") and o == null:
			var L: Dictionary = _tf().town(w)
			if L.is_empty() or not _tf().player_near(w, L):
				continue
			var sp: Array = _tf().spots(L)
			if sp.is_empty():
				continue
			var k: int = (int(hash(String(e.id))) & 0xFFFF) % sp.size()
			var at: Vector2 = sp[k]
			var x = _mobs().mk_mob(w, String(e.kind), at.x, at.y, String(e.id), {"lvl": maxi(1, int(e.lvl)), "rar": 0})
			x.pos = Vector3(at.x, w.ground_at(at.x, at.y, load("res://scripts/world/landmarks.gd").walk_floor(L, at.x, at.y) + 0.5), at.y)
			x.folk = true
			x.recw = String(e.id)
			x.folk_slot = 100 + (int(hash(String(e.id))) & 0xFF)
			x.folk_spot = k
			x.folk_step = 0
			x.folk_wait = 2.0
			x.folk_stuck = 0.0
			x.home = {"x": at.x, "z": at.y}


# ======================================================================= persistence / co-op / HUD
static func save_data(w) -> Dictionary:
	var s := st(w)
	var a: Array = []
	for e in s.list:
		a.append({"id": String(e.id), "kind": String(e.kind), "nm": String(e.nm), "lvl": int(e.lvl), "st": String(e.st),
			"rt": snappedf(float(e.rt), 0.1), "arma": String(e.arma), "arm": String(e.arm)})
	return {"v": 1, "list": a, "rep": snappedf(float(s.rep), 0.01)}


static func load_data(w, d) -> void:
	if not (d is Dictionary):
		return
	var s := st(w)
	var a: Array = []
	var lst = d.get("list")
	if lst is Array:
		for x in lst:
			if not (x is Dictionary) or not (x.get("id") is String) or not BASE.has(String(x.get("kind", ""))):
				continue
			var stt := String(x.get("st", "act"))
			if not ["act", "casa", "dead", "paga"].has(stt):
				stt = "act"
			var arma := String(x.get("arma", "")) if x.get("arma") is String else ""
			if arma != "" and Ref.wpn(arma).is_empty():
				arma = ""
			var arm := String(x.get("arm", "")) if x.get("arm") is String else ""
			if not ARM.has(arm):
				arm = ""
			a.append({"id": String(x.id), "kind": String(x.kind), "nm": String(x.get("nm", "Soldado")) if x.get("nm") is String else "Soldado",
				"lvl": clampi(int(x.get("lvl", 1)) if (x.get("lvl") is float or x.get("lvl") is int) else 1, 1, 200), "st": stt,
				"rt": clampf(float(x.get("rt", 0.0)) if (x.get("rt") is float or x.get("rt") is int) else 0.0, 0.0, RESPAWN_T), "arma": arma, "arm": arm})
			if a.size() >= 16:
				break
	s.list = a
	var rep = d.get("rep")
	s.rep = clampf(float(rep), 0.0, 100.0) if (rep is float or rep is int) and is_finite(float(rep)) else 0.0


## coop.gd _on_msg 't':'rec'.
static func on_msg(w, m: Dictionary, from: String, cn) -> void:
	var H: bool = cn == null or cn.role() == "host"
	match String(m.get("op", "")):
		"hire":
			if not H:
				return
			var o = w.find_ent(String(m.get("id", "")))
			var e = m.get("e")
			if o == null or not candidate(o) or not (e is Dictionary) or not (e.get("id") is String):
				if cn != null:
					cn.send_to(from, {"t": "rec", "op": "fail", "id": String(e.get("id", "")) if e is Dictionary else ""})
				return
			enlist(w, o, from, {"id": String(e.id), "kind": String(o.kind), "nm": String(e.get("nm", "Soldado")), "lvl": int(e.get("lvl", 1)),
				"arma": "", "arm": ""})
		"ord":
			if H:
				apply_order(w, from, m)
		"gear":
			if not H:
				return
			var o = w.find_ent(String(m.get("id", "")))
			if o != null and o.has("rec") and String(o.get("owner", "")) == from:
				var a := String(m.get("arma", ""))
				o.rec.arma = a if Ref.wpn(a).size() > 0 else ""
				o.rec.arm = String(m.get("arm", "")) if ARM.has(String(m.get("arm", ""))) else ""
				apply_stats(o, int(o.lvl))
		"spawn":
			if not H:
				return
			var lst = m.get("list")
			if not (lst is Array):
				return
			var p := Vector3(float(m.get("x", 0.0)), float(m.get("y", 0.0)), float(m.get("z", 0.0)))
			var i := 0
			for e in lst:
				if e is Dictionary and e.get("id") is String and BASE.has(String(e.get("kind", ""))) and i < 8:
					var b: Vector2 = _rw()._rot(float(FSLOTS[i][0]), float(FSLOTS[i][1]), 0.0)
					spawn_entry(w, e, from, p + Vector3(b.x, 0, b.y))
					i += 1
		"home":
			var e = entry(w, String(m.get("id", "")))
			if e != null:
				e.st = "casa"
		"fail":
			var e = entry(w, String(m.get("id", "")))
			if e != null:
				st(w).list.erase(e)
				w.P.inv.moneda = int(w.P.inv.get("moneda", 0)) + int(e.get("pd", price(w, String(e.kind))))
				w.msg("No ha podido unirse a ti: te devuelven las monedas")


## Overlay label of a man (main.gd pet label).
static func label(w, o: Dictionary) -> String:
	var R: Dictionary = o.rec
	var mine := String(o.get("owner", "")) == me(w)
	return "%s · %s" % [String(R.get("nm", "")), String(ORDERS.get(String(R.get("ord", "seg")), ""))] if mine else String(R.get("nm", ""))


## Rows for the HUD panel: [name, kind label, hp fraction (-1 not here), state text].
static func hud_rows(w) -> Array:
	var a: Array = []
	for e in st(w).list:
		var o = w.find_ent(String(e.id))
		var hp := -1.0
		var txt := ""
		match String(e.st):
			"act":
				if o != null and o.has("rec"):
					hp = float(o.hp) / maxf(1.0, float(o.max))
					txt = String(ORDERS.get(String(o.rec.ord), ""))
					if String(o.get("rwe", "")) != "":
						txt = "¡luchando!"
					elif float(o.get("flee", 0.0)) > 0:
						txt = "se retira"
				else:
					txt = "llegando"
			"casa":
				txt = "espera en la colina"
			"dead":
				txt = "herido (%d s)" % int(ceil(float(e.rt)))
			"paga":
				txt = "en la colina (%d monedas)" % price(w, String(e.kind), true)
		a.append([String(e.nm), String(BASE.get(String(e.kind), BASE.aldeano_colina).n), hp, txt, String(e.st)])
	return a
