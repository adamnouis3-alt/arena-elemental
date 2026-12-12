## Captives economy (camps take other races, not only the player).
##
## A camp whose fighters outnumber a small group, or find someone alone, knocks them out and walks them
## home in a chain (capture.gd drag for the first, "line" for the rest). Humanoids are not left in the
## cell: they become workers (bond "peon") and mine, haul or build. Conquest slaves (bond "esclavo")
## stay idle at the hall; this layer does not touch them, and it does not touch the player's jail.
## Markets keep a small stock of races (mer.captives). The player can buy one or sell a worker who is
## standing at the stall. Only that stock is saved (ents are not); a save without "ce" still loads.
extends RefCounted

const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")

const SCAN_R := 20.0
const CLUSTER_R := 8.0
const SCAN_EVERY := 0.5
const MAX_CLUSTER := 4
const GAP := 1.55
const BUY := 80
const SELL := 32
const JOBS := ["mina", "acarreo", "obra"]
const RACES := ["gob", "orco", "elfo", "delfo", "enano"]
const ONE := {"gob": "goblin", "orco": "orco", "elfo": "elfo", "delfo": "elfo oscuro", "enano": "enano"}


static var _c_cap = null


static func _cap():
	if _c_cap == null:
		_c_cap = load("res://scripts/sim/capture.gd")
	return _c_cap


static var _c_civs = null


static func _civs():
	if _c_civs == null:
		_c_civs = load("res://scripts/sim/civs.gd")
	return _c_civs


static var _c_rw = null


static func _rw():
	if _c_rw == null:
		_c_rw = load("res://scripts/sim/race_wars.gd")
	return _c_rw


static var _c_duel = null


static func _duel():
	if _c_duel == null:
		_c_duel = load("res://scripts/sim/duel.gd")
	return _c_duel


static var _c_coop = null


static func _coop():
	if _c_coop == null:
		_c_coop = load("res://scripts/net/coop.gd")
	return _c_coop


## world.gd calls this after Capture.tick. One scan every SCAN_EVERY seconds, host only.
static func tick(w, dt: float) -> void:
	if not _coop().auth(w):
		return
	if w.P.adm.noai:
		return
	var t: float = float(w.get_meta("cet", 0.0)) + dt
	if t < SCAN_EVERY:
		w.set_meta("cet", t)
		return
	w.set_meta("cet", 0.0)
	consider(w)


## Starts at most one chain. No world RNG. Returns true when a chain began.
static func consider(w) -> bool:
	if w.camps == null:
		return false
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		if float(c.get("alarm", 0.0)) >= 40.0:
			continue
		var fac := _owner(w, i)
		if fac == "":
			continue
		var fighters: Array = []
		for e in w.ents:
			if _fighter(e, i, fac):
				fighters.append(e)
		if fighters.is_empty():
			continue
		var cx: float = float(c.x)
		var cz: float = float(c.z)
		var foes: Array = []
		for e in w.ents:
			if not _victim_ok(e, fac):
				continue
			if _dist(e.pos.x, e.pos.z, cx, cz) <= SCAN_R:
				foes.append(e)
		if foes.is_empty():
			continue
		var seed: Dictionary = foes[0]
		var bd := _dist(seed.pos.x, seed.pos.z, cx, cz)
		for e in foes:
			var d: float = _dist(e.pos.x, e.pos.z, cx, cz)
			if d < bd:
				bd = d
				seed = e
		var cluster: Array = [seed]
		var sid := String(seed.id)
		for e in foes:
			if String(e.id) == sid:
				continue
			if _dist(e.pos.x, e.pos.z, seed.pos.x, seed.pos.z) <= CLUSTER_R:
				cluster.append(e)
		if cluster.size() > MAX_CLUSTER:
			continue
		if cluster.size() != 1 and fighters.size() < cluster.size() * 2:
			continue
		var carrier: Dictionary = fighters[0]
		var cd := _dist(carrier.pos.x, carrier.pos.z, seed.pos.x, seed.pos.z)
		for f in fighters:
			var d2: float = _dist(f.pos.x, f.pos.z, seed.pos.x, seed.pos.z)
			if d2 < cd:
				cd = d2
				carrier = f
		var home = _cap().home_for(w, carrier)
		if home == null:
			continue
		_chain(w, cluster, carrier, home)
		return true
	return false


static func _chain(w, cluster: Array, carrier: Dictionary, home: Dictionary) -> void:
	var Cap = _cap()
	var prev := ""
	for i in cluster.size():
		var e: Dictionary = cluster[i]
		if i == 0:
			Cap.knock_out(w, "m", String(e.id), carrier, home, Cap.KO_T)
			prev = String(e.id)
		else:
			var r: Dictionary = Cap.knock_out(w, "m", String(e.id), null, home, Cap.KO_T)
			r.st = "line"
			r.line = true
			r.link = prev
			r.lead = String(carrier.id)
			e.cap = "line"
			prev = String(e.id)


## capture.gd jail(): a humanoid dragged to a camp cell becomes a worker. The chain comes with them.
static func enlist(w, r: Dictionary, cell: Dictionary) -> void:
	var camp_i := int(cell.get("camp", -1))
	var home := _camp_home(w, camp_i)
	if String(cell.get("occ", "")) == String(r.id):
		cell.occ = ""
		cell.jailer = ""
		_cap().set_open(cell, true)
	var id := String(r.id)
	_become_peon(w, r, camp_i, home, true)
	_pull_line(w, id, camp_i, home)


## capture.gd _tick_rec "line": walk one link behind the person ahead, or enlist when they already work.
static func step_link(w, r: Dictionary, _dt: float) -> void:
	var Cap = _cap()
	if Cap.rec_of(w, String(r.id)) == null:
		return
	var e = w.find_ent(String(r.id))
	if e == null or e.gone or e.dead:
		Cap.captives(w).erase(r)
		return
	if String(e.get("bond", "")) == "peon":
		Cap.captives(w).erase(r)
		return
	var link := String(r.get("link", ""))
	var ahead = w.find_ent(link)
	if ahead != null and String(ahead.get("bond", "")) == "peon":
		var camp_i := -1
		if ahead.get("camp") != null:
			camp_i = int(ahead.camp)
		var home: Dictionary = ahead.home if ahead.get("home") is Dictionary else {"x": float(ahead.pos.x), "z": float(ahead.pos.z)}
		_become_peon(w, r, camp_i, home, false)
		_pull_line(w, String(e.id), camp_i, home)
		return
	if ahead == null or ahead.gone or ahead.dead or Cap.rec_of(w, link) == null:
		Cap.free_rec(w, r)
		return
	var ax: float = float(ahead.pos.x)
	var az: float = float(ahead.pos.z)
	var hx: float = ax
	var hz: float = az
	var home_r = r.get("home", null)
	if home_r is Dictionary:
		hx = float(home_r.get("x", ax))
		hz = float(home_r.get("z", az))
	var tx: float = hx - ax
	var tz: float = hz - az
	var tl: float = sqrt(tx * tx + tz * tz)
	var fx: float = sin(float(ahead.rot_y))
	var fz: float = cos(float(ahead.rot_y))
	if tl > 0.5:
		fx = tx / tl
		fz = tz / tl
	var x: float = ax - fx * GAP
	var z: float = az - fz * GAP
	e.pos = Vector3(x, w.ground_at(x, z, float(e.pos.y) + 0.5), z)
	e.rot_y = atan2(fx, fz)
	e.vx = 0.0
	e.vz = 0.0
	e.cap = "line"


## mobs.gd: a worker does not fight. [mx, mz, sp, tgt, face]
static func steer(w, o: Dictionary, dt: float) -> Array:
	o.angry = 0.0
	o.aw = 0.0
	o.aws = 0
	o.atk = maxf(float(o.get("atk", 0.0)), 1.0)
	o.sw = 0.0
	if String(o.get("bond", "")) == "returning":
		var dest: Dictionary = o.get("return_home", {})
		var dxh: float = float(dest.get("x", o.pos.x)) - float(o.pos.x)
		var dzh: float = float(dest.get("z", o.pos.z)) - float(o.pos.z)
		var lh := sqrt(dxh * dxh + dzh * dzh)
		if lh > 2.2:
			return [dxh / lh, dzh / lh, 3.2, null, false]
		o.camp = int(dest.get("camp", -1)) if int(dest.get("camp", -1)) >= 0 else null
		o.home = {"x": float(dest.get("x", o.pos.x)), "z": float(dest.get("z", o.pos.z))}
		o.erase("bond")
		o.erase("bond_race")
		o.erase("return_home")
		return [0.0, 0.0, 0.0, null, true]
	if String(o.get("master", "")) == "me":
		var px: float = float(w.P.pos.x)
		var pz: float = float(w.P.pos.z)
		o.home = {"x": px, "z": pz}
		var dx: float = px - float(o.pos.x)
		var dz: float = pz - float(o.pos.z)
		var l: float = sqrt(dx * dx + dz * dz)
		if l > 3.0:
			return [dx / l, dz / l, 3.2, null, false]
		o.pose = 0
		return [0.0, 0.0, 0.0, null, true]
	var home = o.get("home", null)
	var hx: float = float(o.pos.x)
	var hz: float = float(o.pos.z)
	if home is Dictionary:
		hx = float(home.get("x", hx))
		hz = float(home.get("z", hz))
	var job := String(o.get("bond_job", "mina"))
	if job == "acarreo":
		return _haul(w, o, hx, hz)
	if job == "obra":
		return _build(w, o, dt, hx, hz)
	return _mine(w, o, dt, hx, hz)


## A peon standing next to the player (the sell button). Null when none is close enough.
static func peon_near(w, r: float):
	var best = null
	var bd: float = r
	for e in w.ents:
		if e.gone or e.dead or String(e.get("bond", "")) != "peon":
			continue
		var d: float = _dist(e.pos.x, e.pos.z, w.P.pos.x, w.P.pos.z)
		if d <= bd:
			bd = d
			best = e
	return best


static func slave_near(w, r: float):
	var best = null
	var bd: float = r
	for e in w.ents:
		if e.gone or e.dead or String(e.get("bond", "")) != "esclavo":
			continue
		var d: float = _dist(e.pos.x, e.pos.z, w.P.pos.x, w.P.pos.z)
		if d <= bd:
			bd = d
			best = e
	return best


## Libera un esclavo cerca del jugador y lo pone en camino a una fortaleza de su raza.
static func free_slave(w, e: Dictionary, by: String = "me") -> bool:
	if e.gone or e.dead or String(e.get("bond", "")) != "esclavo":
		return false
	var race := String(e.get("bond_race", ""))
	if not RACES.has(race):
		return false
	if not _coop().auth(w):
		var cn = _coop().of(w)
		if cn != null:
			cn.send({"t": "slv", "i": String(e.id)})
			w.msg("Pides liberar a %s." % _one(race))
			return true
	load("res://scripts/sim/neutrals.gd").on_free(w, e, by) # reputación: la raza liberada lo agradece, la que lo tenía preso, no (aviso primero)
	e.erase("bond")
	e.bond = "returning"
	e.bond_race = race
	e.return_home = _race_home(w, race, e)
	e.angry = 0.0
	e.aw = 0.0
	e.aws = 0
	w.msg("Liberas a %s; corre hacia su hogar." % _one(race))
	return true


static func _race_home(w, race: String, e: Dictionary) -> Dictionary:
	var rs: Dictionary = _rw().st(w)
	var preferred := int((rs.get("home", {}) as Dictionary).get(race, -1))
	var best := -1
	var bd := INF
	for i in w.camps.size():
		if _owner(w, i) != race:
			continue
		var c: Dictionary = w.camps[i]
		var d := _dist(e.pos.x, e.pos.z, c.x, c.z)
		if i == preferred:
			best = i
			break
		if d < bd:
			bd = d
			best = i
	if best >= 0:
		var c: Dictionary = w.camps[best]
		return {"x": float(c.x), "z": float(c.z), "camp": best}
	return {"x": float(e.pos.x), "z": float(e.pos.z), "camp": -1}


## Buy the last captive race off the open stall. Spawns a worker who follows the player.
static func buy(w) -> bool:
	var mer = _civs().trade_m(w)
	if mer == null:
		return false
	var caps = mer.get("captives", [])
	if not (caps is Array) or caps.is_empty():
		w.msg("Este mercader no tiene cautivos.")
		return false
	if int(w.P.inv.get("moneda", 0)) < BUY:
		w.msg("No tienes monedas suficientes para un cautivo.")
		return false
	var race := String(caps.pop_back())
	if not RACES.has(race):
		w.msg("Este mercader no tiene cautivos.")
		return false
	w.P.inv.moneda = int(w.P.inv.get("moneda", 0)) - BUY
	var kind := String(_rw().kind_for(race, "gue"))
	var x: float = float(w.P.pos.x) + 1.6
	var z: float = float(w.P.pos.z)
	var o: Dictionary = Mobs.mk_mob(w, kind, x, z, null, {"lvl": 5, "rar": 0})
	o.bond = "peon"
	o.bond_race = race
	o.bond_job = "acarreo"
	o.master = "me"
	o.angry = 0.0
	o.aw = 0.0
	o.aws = 0
	o.camp = null
	o.home = {"x": float(w.P.pos.x), "z": z}
	w.msg("Compras un cautivo por %d monedas." % BUY)
	return true


## Sell the nearest worker. Their race goes onto the stall's stock.
static func sell(w) -> bool:
	var mer = _civs().trade_m(w)
	if mer == null:
		return false
	var o = peon_near(w, 8.0)
	if o == null:
		w.msg("No hay ningún cautivo cerca para vender.")
		return false
	var race := String(o.get("bond_race", ""))
	if not RACES.has(race):
		race = NpcAI.faction(String(o.kind))
	if not RACES.has(race):
		return false
	if not (mer.get("captives") is Array):
		mer.captives = []
	mer.captives.append(race)
	Mobs.remove_ent(w, o)
	w.P.inv.moneda = int(w.P.inv.get("moneda", 0)) + SELL
	w.msg("Vendes al cautivo por %d monedas." % SELL)
	return true


## Optional save section. Null when no stall is holding anyone, so an empty world keeps the old keys.
static func save_data(w):
	var out: Array = []
	for m in _civs().markets(w):
		for v in m.get("mer", []):
			var caps = v.get("captives", [])
			if not (caps is Array):
				continue
			for c in caps:
				if c is String and RACES.has(c) and out.size() < 8:
					out.append(c)
	if out.is_empty():
		return null
	return {"v": 1, "caps": out}


## Writes the stock onto the first stall of the first market. Unknown races are dropped.
static func load_data(w, d: Dictionary) -> void:
	if typeof(d) != TYPE_DICTIONARY:
		return
	var caps = d.get("caps", [])
	if not (caps is Array):
		return
	var clean: Array = []
	for c in caps:
		if c is String and RACES.has(c) and clean.size() < 8:
			clean.append(c)
	var ms: Array = _civs().markets(w)
	if ms.is_empty():
		return
	var mer = ms[0].get("mer", [])
	if not (mer is Array) or mer.is_empty():
		return
	mer[0].captives = clean


static func _become_peon(w, r: Dictionary, camp_i: int, home: Dictionary, announce: bool) -> void:
	var Cap = _cap()
	var e = w.find_ent(String(r.id))
	Cap.captives(w).erase(r)
	if e == null or e.gone:
		return
	var race := NpcAI.faction(String(e.kind))
	e.bond = "peon"
	e.bond_race = race
	e.bond_job = JOBS[posmod(hash(String(e.id)), JOBS.size())]
	e.camp = camp_i if camp_i >= 0 else null
	e.home = {"x": float(home.get("x", e.pos.x)), "z": float(home.get("z", e.pos.z))}
	e.angry = 0.0
	e.aw = 0.0
	e.aws = 0
	e.cap = ""
	e.af = int(e.get("af", 0)) & ~NpcAI.AF_SLEEP
	e.pose = 0
	e.vx = 0.0
	e.vz = 0.0
	e.kx = 0.0
	e.kz = 0.0
	var slot := posmod(hash(String(e.id)), 5) - 2
	var hx: float = float(e.home.x) + float(slot) * 0.7
	var hz: float = float(e.home.z)
	e.pos = Vector3(hx, w.ground_at(hx, hz, float(e.pos.y) + 0.5), hz)
	if announce and _near_player(w, hx, hz, 90.0):
		w.msg("Traen encadenado a un %s. Servirá en el campamento." % _one(race))


static func _pull_line(w, lead_id: String, camp_i: int, home: Dictionary) -> void:
	var Cap = _cap()
	var guard := 0
	while guard < 8:
		guard += 1
		var nxt = null
		for r in Cap.captives(w):
			if not bool(r.get("line", false)):
				continue
			var link := String(r.get("link", ""))
			var ahead = w.find_ent(link)
			var ahead_peon := ahead != null and String(ahead.get("bond", "")) == "peon"
			if link == lead_id or ahead_peon:
				nxt = r
				break
		if nxt == null:
			return
		var nid := String(nxt.id)
		_become_peon(w, nxt, camp_i, home, false)
		lead_id = nid


static func _mine(w, o: Dictionary, dt: float, hx: float, hz: float) -> Array:
	var tx: float = hx + 8.0
	var tz: float = hz
	var dx: float = tx - float(o.pos.x)
	var dz: float = tz - float(o.pos.z)
	var l: float = sqrt(dx * dx + dz * dz)
	if l > 1.2:
		o.pose = 0
		return [dx / l, dz / l, 2.2, null, false]
	o.pose = 1
	o.work_t = float(o.get("work_t", 0.0)) + dt
	if float(o.work_t) >= 5.0:
		o.work_t = 0.0
		o.stones = int(o.get("stones", 0)) + 1
		w.fx({"k": "floater", "p": Vector3(float(o.pos.x), float(o.pos.y) + 1.4, float(o.pos.z)), "n": "+ piedra", "e": ""})
	return [0.0, 0.0, 0.0, null, true]


static func _haul(w, o: Dictionary, hx: float, hz: float) -> Array:
	var g := _gate_xz(w, o)
	var to_gate := bool(o.get("haul", false))
	var tx: float = g.x if to_gate else hx
	var tz: float = g.y if to_gate else hz
	var dx: float = tx - float(o.pos.x)
	var dz: float = tz - float(o.pos.z)
	var l: float = sqrt(dx * dx + dz * dz)
	if l < 1.4:
		o.haul = not to_gate
		return [0.0, 0.0, 0.0, null, true]
	return [dx / l, dz / l, 2.4, null, false]


static func _build(w, o: Dictionary, dt: float, hx: float, hz: float) -> Array:
	var tx: float = hx + 4.0
	var tz: float = hz + 4.0
	var dx: float = tx - float(o.pos.x)
	var dz: float = tz - float(o.pos.z)
	var l: float = sqrt(dx * dx + dz * dz)
	if l > 1.2:
		o.pose = 0
		return [dx / l, dz / l, 2.0, null, false]
	o.pose = 1
	o.work_t = float(o.get("work_t", 0.0)) + dt
	if float(o.work_t) >= 8.0 and not bool(o.get("built", false)):
		o.built = true
		if _near_player(w, float(o.pos.x), float(o.pos.z), 90.0):
			w.msg("Los esclavos levantan un puesto de trabajo.")
	return [0.0, 0.0, 0.0, null, true]


static func _fighter(e: Dictionary, i: int, fac: String) -> bool:
	if e.gone or e.dead or e.tame or e.boss:
		return false
	if e.get("camp") == null or int(e.camp) != i:
		return false
	if NpcAI.faction(String(e.kind)) != fac:
		return false
	if not NpcAI.is_melee(String(e.kind)):
		return false
	if String(e.get("cap", "")) != "":
		return false
	var bond := String(e.get("bond", ""))
	if bond == "esclavo" or bond == "peon":
		return false
	if String(e.get("exile", "")) != "":
		return false
	if e.get("carry") != null:
		return false
	if _duel().is_stunned(e):
		return false
	return true


static func _victim_ok(e: Dictionary, fac: String) -> bool:
	if e.gone or e.dead or e.tame or e.boss or e.get("folk", false):
		return false
	if not NpcAI.is_humanoid(String(e.kind)):
		return false
	var vf := NpcAI.faction(String(e.kind))
	if not RACES.has(vf) or vf == fac:
		return false
	if String(e.get("cap", "")) != "":
		return false
	var bond := String(e.get("bond", ""))
	if bond == "esclavo" or bond == "peon":
		return false
	if String(e.get("exile", "")) != "":
		return false
	if float(e.get("angry", 0.0)) > 1.0 and float(e.hp) > float(e.max) * 0.15:
		return false
	if e.has("rwd") or e.has("rwp") or e.has("rec"):
		return false
	return true


static func _owner(w, i: int) -> String:
	if w.has_meta("rw"):
		var s: Dictionary = w.get_meta("rw")
		var own = s.get("own", [])
		if own is Array and i >= 0 and i < own.size() and String(own[i]) != "":
			return String(own[i])
	if i < 0 or i >= w.camps.size():
		return ""
	var cf := String(w.camps[i].get("civ", ""))
	return cf if cf != "" else "gob"


static func _camp_home(w, camp_i: int) -> Dictionary:
	if camp_i >= 0 and camp_i < w.camps.size():
		var c: Dictionary = w.camps[camp_i]
		var hall = c.get("hall", null)
		if hall is Dictionary:
			return {"x": float(hall.get("x", c.x)), "z": float(hall.get("z", c.z))}
		if hall is Vector3:
			return {"x": hall.x, "z": hall.z}
		return {"x": float(c.x), "z": float(c.z)}
	return {"x": 0.0, "z": 0.0}


static func _gate_xz(w, o: Dictionary) -> Vector2:
	var camp_i = o.get("camp")
	if camp_i != null and int(camp_i) >= 0 and int(camp_i) < w.camps.size():
		var g = w.camps[int(camp_i)].get("gate_pos", null)
		if g is Vector3:
			return Vector2(g.x, g.z)
		if g is Dictionary and g.has("x"):
			return Vector2(float(g.x), float(g.z))
	var home = o.get("home", {})
	var hx: float = float(o.pos.x) + 12.0
	var hz: float = float(o.pos.z)
	if home is Dictionary:
		hx = float(home.get("x", o.pos.x)) + 12.0
		hz = float(home.get("z", o.pos.z))
	return Vector2(hx, hz)


static func _one(race: String) -> String:
	return String(ONE.get(race, "cautivo"))


static func _near_player(w, x: float, z: float, r: float) -> bool:
	return _dist(w.P.pos.x, w.P.pos.z, x, z) <= r


static func _dist(ax, az, bx, bz) -> float:
	var dx: float = float(ax) - float(bx)
	var dz: float = float(az) - float(bz)
	return sqrt(dx * dx + dz * dz)
