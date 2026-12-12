## Patrullas montadas de la Colina y los elfos; los elfos oscuros usan corceles sombríos.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Coop := preload("res://scripts/net/coop.gd")
const RACE := {"colina": ["guardia_colina", "caballo"], "elfo": ["elfo_gue", "caballo"], "delfo": ["delfo_gue", "corcel_sombrio"]}
const WIND := 0.65
const REACH := 3.2
const CD := 2.8


static var _c_mobs = null


static func _mobs():
	if _c_mobs == null:
		_c_mobs = load("res://scripts/sim/mobs.gd")
	return _c_mobs


static func spawn_pair(w, race: String, x: float, z: float, lvl: int = 0, kind: String = "") -> Array:
	if not RACE.has(race):
		return []
	var data: Array = RACE[race]
	var m: Dictionary = _mobs().mk_mob(w, String(data[1]), x, z, null, {"lvl": lvl} if lvl > 0 else {})
	var r: Dictionary = _mobs().mk_mob(w, String(data[0]) if kind == "" else kind, x, z, null, {"lvl": int(m.lvl)})
	m.hrider = String(r.id)
	r.hrides = String(m.id)
	r.horse_race = race
	link(m, r)
	return [m, r]


static func link(m: Dictionary, r: Dictionary) -> void:
	m.hrider = String(r.id)
	r.hrides = String(m.id)
	var seat := float(Ref.mount(String(m.kind)).get("seat", 1.0)) * float(m.get("vscale", 1.0))
	r.pos = m.pos + Vector3(0, seat - 0.5 * float(r.get("vscale", 1.0)), 0)
	r.rot_y = m.rot_y


static func tick(w, _dt: float) -> void:
	if not Coop.auth(w):
		client_links(w)
		return
	for r in w.ents:
		if not r.gone and r.has("hrides"):
			var m = w.find_ent(String(r.hrides))
			if m == null or m.gone or m.hp <= 0:
				dismount(w, r, m)
	if w.P.adm.noai or not w.spawning:
		return
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		var race := String(c.get("own", c.get("civ", "")))
		if not RACE.has(race) or c.get("cleared", false):
			continue
		if JS.hypot(w.P.pos.x - float(c.x), w.P.pos.z - float(c.z)) > 110:
			continue
		var have := 0
		for m in w.ents:
			if not m.gone and m.has("hrider") and int(m.get("hcamp", -1)) == i:
				have += 1
		if have == 0:
			var pair := spawn_pair(w, race, float(c.x) + 10.0, float(c.z) + 8.0, maxi(1, int(c.get("lvl", 10)) - 3))
			if not pair.is_empty():
				pair[0].hcamp = i
				pair[0].home = {"x": float(c.x), "z": float(c.z)}


static func drives(m: Dictionary) -> bool:
	return m.has("hrider") and not m.get("tame", false)


## Paseo de patrulla y carga avisada: wind/af visible durante WIND s, después espera CD s.
const L_TACTICS := preload("res://scripts/sim/tactics.gd")


static func ai(w, m: Dictionary, dt: float) -> Array:
	var r = w.find_ent(String(m.get("hrider", "")))
	if r == null or r.gone:
		return [0.0, 0.0, 0.0, false]
	if m.has("bm"): # caballería de una batalla (human_army.gd)
		return _battle(w, m, r, dt)
	var home: Vector3 = Vector3(float(m.get("home", {}).get("x", m.pos.x)), 0, float(m.get("home", {}).get("z", m.pos.z)))
	var target = w.plist()[0] if not w.plist().is_empty() else null
	var d := JS.hypot(target.pos.x - m.pos.x, target.pos.z - m.pos.z) if target != null else 1e9
	if d < 14.0:
		var a := atan2(target.pos.x - m.pos.x, target.pos.z - m.pos.z)
		m.hcd = maxf(0.0, float(m.get("hcd", 0.0)) - dt)
		if m.hcd <= 0.0 and float(m.get("hwind", 0.0)) <= 0.0:
			m.hwind = WIND
			r.af = load("res://scripts/sim/npc_ai.gd").AF_WIND
			r.say = "¡Carga!"
			r.say_t = WIND
		if float(m.get("hwind", 0.0)) > 0.0:
			m.hwind = maxf(0.0, float(m.hwind) - dt)
			if m.hwind <= 0.0:
				m.hcd = CD
				r.af = 0
				if d < REACH + 0.8:
					load("res://scripts/sim/combat.gd").hit_target(w, target, float(r.dm) if r.get("dm", 0) > 0 else float(Ref.mob(String(r.kind)).dmg), sin(a) * 2.0, cos(a) * 2.0)
		return [sin(a), cos(a), 5.5, true]
	var ang := atan2(m.pos.x - home.x, m.pos.z - home.z) + 0.45 * dt
	return [sin(ang), cos(ang), 3.0, false]


## En batalla: carga contra el enemigo de su jinete, da el tajo al pasar, se abre y vuelve. Sin enemigo, va a m.goto.
static func _battle(w, m: Dictionary, r: Dictionary, dt: float) -> Array:
	var RW = load("res://scripts/sim/race_wars.gd")
	var hd := float(m.get("hd", m.rot_y))
	m.hcd = maxf(0.0, float(m.get("hcd", 0.0)) - dt)
	m.away = maxf(0.0, float(m.get("away", 0.0)) - dt)
	r.sw = maxf(0.0, float(r.get("sw", 0.0)) - dt * 2.2)
	var q = RW.enemy_for(w, r, dt, 45.0, m.pos)
	var a := hd
	var sp := 0.0
	m.hwind = 0.0
	if q != null:
		var d := JS.hypot(q.pos.x - m.pos.x, q.pos.z - m.pos.z)
		var to_q := atan2(q.pos.x - m.pos.x, q.pos.z - m.pos.z)
		sp = 9.0
		if m.away <= 0.0:
			a = to_q
			if d > 8.0: # con un muro en medio, rumbo por el mapa de rutas (tactics.gd)
				a = _route(w, m, q.pos, a, sp, dt)
			if m.hcd <= 0.0 and d < 7.0:
				m.hwind = WIND # espada en alto mientras llega
			if m.hcd <= 0.0 and d < REACH + float(q.r) * 0.5:
				var def: Dictionary = Ref.mob(String(r.kind))
				var dm: float = float(r.dm) if float(r.get("dm", 0.0)) > 0 else float(def.dmg)
				r.sw = 1.0
				r.atk = float(def.get("cd", 1.2))
				RW.strike(w, r, q, dm * 1.8, sin(to_q), cos(to_q))
				m.hcd = CD * 0.6
				m.away = 1.2
	elif m.has("goto"):
		var g: Vector2 = m.goto
		if JS.hypot(g.x - m.pos.x, g.y - m.pos.z) > 4.0:
			a = atan2(g.x - m.pos.x, g.y - m.pos.z)
			sp = 6.0
			a = _route(w, m, Vector3(g.x, m.pos.y, g.y), a, sp, dt)
	hd += clampf(JS.wrap_a(a - hd), -2.8 * dt, 2.8 * dt)
	m.hd = hd
	return [sin(hd), cos(hd), sp, false]


## Rumbo hacia `dest`: el directo si la línea está libre; si no, el del mapa de rutas (puertas, rodeos).
static func _route(w, m: Dictionary, dest: Vector3, a: float, sp: float, dt: float) -> float:
	var via = L_TACTICS.go_to(w, m, dest, sp, dt)
	return atan2(via[0], via[1]) if via is Array else a


static func rider_tick(w, r: Dictionary, _dt: float) -> void:
	var m = w.find_ent(String(r.get("hrides", "")))
	if m == null or m.gone:
		return
	var seat := float(Ref.mount(String(m.kind)).get("seat", 1.0)) * float(m.get("vscale", 1.0))
	r.pos = m.pos + Vector3(0, seat - 0.5 * float(r.get("vscale", 1.0)), 0)
	r.rot_y = m.rot_y
	r.face = m.rot_y
	r.vx = 0.0; r.vz = 0.0; r.kx = 0.0; r.kz = 0.0
	r.eng = float(m.get("hwind", 0.0)) > 0.0
	r.pose = 1 if r.eng else 0
	r.af = load("res://scripts/sim/npc_ai.gd").AF_WIND if r.eng else 0


static func dismount(w, r: Dictionary, m) -> void:
	r.erase("hrides")
	r.pos.y = maxf(0.0, r.pos.y - 0.7)
	r.y = 0.8
	r.vy = 2.2
	r.kx = cos(r.rot_y) * 2.5
	r.angry = maxf(float(r.get("angry", 0.0)), 3.0)
	if m != null:
		m.erase("hrider")
		m.erase("hcamp")


static func client_links(w) -> void:
	var mounts: Array = []
	for m in w.ents:
		if String(m.kind) in ["caballo", "corcel_sombrio"] and not m.gone:
			mounts.append(m)
	for r in w.ents:
		if String(r.kind) not in ["guardia_colina", "soldado_colina", "elfo_gue", "delfo_gue"] or r.gone:
			continue
		for m in mounts:
			if m.has("hrider") or JS.hypot(r.pos.x - m.pos.x, r.pos.z - m.pos.z) > 0.8:
				continue
			if r.pos.y - m.pos.y > 0.3 and r.pos.y - m.pos.y < 2.2:
				link(m, r)
				break
