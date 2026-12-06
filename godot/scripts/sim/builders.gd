## Planos y constructores (not in the reference; user request): plan a house or any construction with
## translucent blueprint pieces that cost nothing, then pay a crew of builders in gold coins to build it.
##
## PLANNING (build mode, building.gd): P toggles "Plano" — clicks add blueprint pieces (same PIECES, same
## snapping/stacking/placement rules as building.gd, but free) instead of real ones; X / right click removes
## the aimed blueprint. N cycles the ready-made plans (TEMPLATES: Cabaña, Casa de piedra, Torre de vigía,
## Muralla con puerta), stamped at once, rotated with R and validated piece by piece. The HUD shows the
## plan's material cost and its estimated build time.
## HIRING: K opens "Contratar constructores" for the free blueprints within PLAN_R m: 1–6 (or the wheel)
## picks the payment (more pay → more builders → faster), M switches who supplies the materials (the
## player, paid up front, or the crew, for extra coins at market price × SUPPLY_K), click / Intro hires.
##   work W      = Σ WORK[type]                       (seconds of one builder)
##   rate(n)     = n · (1 − 0.06 · (n − 1))           (1, 1.88, 2.64, 3.28, 3.8, 4.2 — diminishing)
##   time(n)     = W / rate(n)
##   wage(n)     = max(MIN_PAY, ceil(W · WAGE · n · (1 + 0.1 · (n − 1))))   (speed costs a premium)
##   materials   = ceil(Σ need · Markets.price · SUPPLY_K) coins when the crew brings them
## BUILDERS (host only): peaceful humanoids (o.folk = true: not hurt by players, not hunted by pets, not in
## the spawn cap; o.bld = job id) that arrive from the direction of the nearest settlement with a cart,
## then build the plan piece by piece in order (by level: floors → walls → ramps → fires/forges; upper
## levels after lower ones). Each piece rises over WORK[type] / rate(builders at the site) seconds, with
## hammering (o.sw swing, pose for clients, wood bursts), then the blueprint becomes a real piece
## (Building.add_piece: collision boxes / surfaces). A hostile creature near the site makes them flee and
## pause; a creature next to one hurts him (never below 1 hp); they come back when it is calm. When done:
## "¡Construcción terminada!" and they walk away. With nobody near, the work goes on without the NPCs.
## Movement: mobs.gd folk branch → town_folk.gd ai() → ai() here (o.bld). tick() runs from world.gd sim().
## STATE: w meta "bld" = {n (id counter), bp: {id -> {id,type,x,y,z,r,job}}, jobs: [job]}; serialize() /
## deserialize() for saves ("bld") and co-op. CO-OP: the host simulates and broadcasts {t:'bld',s:state}
## on every change (4 Hz while working, else every 2 s); clients send {t:'bldq',op:add|del|hire} requests
## (applied locally right away; a client pays its own coins/materials). Real pieces travel as 'build'.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Building := preload("res://scripts/sim/building.gd")

const WORK := {"suelo": 6.0, "pared": 8.0, "muro": 12.0, "rampa": 8.0, "hoguera": 4.0, "forja": 14.0}
const ORDER := {"suelo": 0, "pared": 1, "muro": 1, "rampa": 2, "hoguera": 3, "forja": 3}
const WAGE := 0.15
const MIN_PAY := 5
const SUPPLY_K := 1.25
const MAX_N := 6
const PLAN_R := 40.0 # blueprints within this distance of the player make "the plan" to hire for
const SPAWN_NEAR := 110.0 # builder NPCs exist while a player is this close to the site
const ARRIVE_D := 22.0 # they appear this far from the site, towards the nearest settlement
const THREAT_R := 14.0
const CALM_R := 18.0
const CALM_T := 3.0
const AT_WORK_R := 7.0
const WALK := 2.4
const RUN := 4.0
const LEAVE_T := 12.0
## Builder looks: peaceful humans of the Salón de la Colina (oath_skins.gd; the smith carries a war hammer)
## when those kinds exist; otherwise the dwarf miner / wall-breaker (pick and hammer).
const KIND_PREF := ["herrero_colina", "aldeano_colina"]
const KIND_FALLBACK := ["enano_esc", "enano_exp"]
const BLUE := "#7ab8ff"

const TEMPLATE_NAMES := ["Pieza suelta", "Cabaña", "Casa de piedra", "Torre de vigía", "Muralla con puerta"]


# ---------------- templates ----------------
## Ready-made plans: {n, floors (flat foundation at the highest terrain of the footprint), p: [[type, i, j,
## lvl, r]]} — cell (i, j) of 3 m relative to the aimed cell, level lvl (3.25 m per storey), side/dir r.
static func templates() -> Array:
	var cab: Array = []
	for c in [[0, 0], [1, 0], [0, 1], [1, 1]]:
		cab.append(["suelo", c[0], c[1], 0, 0])
	cab.append_array([["pared", 1, 0, 0, 2], ["pared", 0, 1, 0, 0], ["pared", 1, 1, 0, 0], ["pared", 0, 0, 0, 3],
		["pared", 0, 1, 0, 3], ["pared", 1, 0, 0, 1], ["pared", 1, 1, 0, 1]])
	for c in [[0, 0], [1, 0], [0, 1], [1, 1]]:
		cab.append(["suelo", c[0], c[1], 1, 0])
	var casa: Array = []
	for i in 3:
		for j in 2:
			casa.append(["suelo", i, j, 0, 0])
	casa.append_array([["muro", 0, 0, 0, 2], ["muro", 2, 0, 0, 2], ["muro", 0, 1, 0, 0], ["muro", 1, 1, 0, 0], ["muro", 2, 1, 0, 0],
		["muro", 0, 0, 0, 3], ["muro", 0, 1, 0, 3], ["muro", 2, 0, 0, 1], ["muro", 2, 1, 0, 1]])
	for i in 3:
		for j in 2:
			casa.append(["suelo", i, j, 1, 0])
	casa.append(["hoguera", 1, -2, 0, 0])
	var torre: Array = [["suelo", 0, 0, 0, 0], ["suelo", 1, 0, 0, 0], ["muro", 0, 0, 0, 0], ["muro", 0, 0, 0, 1], ["muro", 0, 0, 0, 3],
		["rampa", 1, 0, 0, 3], ["suelo", 0, 0, 1, 0], ["pared", 0, 0, 1, 0], ["pared", 0, 0, 1, 2], ["pared", 0, 0, 1, 3]]
	var mur: Array = []
	for i in range(-2, 3):
		if i != 0:
			mur.append(["muro", i, 0, 0, 2])
	for i in range(-2, 3):
		mur.append(["muro", i, 0, 1, 2])
	return [
		{"id": "cabana", "n": "Cabaña", "floors": true, "p": cab},
		{"id": "casa", "n": "Casa de piedra", "floors": true, "p": casa},
		{"id": "torre", "n": "Torre de vigía", "floors": true, "p": torre},
		{"id": "muralla", "n": "Muralla con puerta", "floors": false, "p": mur},
	]


## Cell offset (i, j) rotated k quarter turns, the same turn that maps dir_r(r) to dir_r(r + 1).
static func rot_cell(i: int, j: int, k: int) -> Vector2i:
	var a := Vector2i(i, j)
	for _n in (k & 3):
		a = Vector2i(a.y, -a.x)
	return a


static func _terr5(cx: float, cz: float) -> float:
	return maxf(maxf(maxf(Terrain.ground(cx, cz), Terrain.ground(cx - 1.3, cz - 1.3)), maxf(Terrain.ground(cx + 1.3, cz - 1.3), Terrain.ground(cx - 1.3, cz + 1.3))), Terrain.ground(cx + 1.3, cz + 1.3))


## Template ti (index into templates()) stamped on the aimed cell, rotated rot: [{type,x,y,z,r,ok,dup}].
static func expand(w, ti: int, hit: Vector3, rot: int) -> Array:
	var T: Dictionary = templates()[ti]
	var cx: float = JS.js_round(hit.x / 3) * 3
	var cz: float = JS.js_round(hit.z / 3) * 3
	var y0 := -1e9
	if T.floors:
		for e in T.p:
			if e[0] == "suelo" and int(e[3]) == 0:
				var c := rot_cell(int(e[1]), int(e[2]), rot)
				y0 = maxf(y0, _terr5(cx + 3 * c.x, cz + 3 * c.y))
	var out: Array = []
	var anchor_ok: bool = JS.hypot(cx - w.P.pos.x, cz - w.P.pos.z) < 16
	for e in T.p:
		var type: String = e[0]
		var c := rot_cell(int(e[1]), int(e[2]), rot)
		var x: float = cx + 3 * c.x
		var z: float = cz + 3 * c.y
		var L: int = int(e[3])
		var r: int = (int(e[4]) + rot) & 3
		var y: float
		if type == "hoguera" or type == "forja":
			y = Terrain.ground(x, z)
		elif T.floors:
			y = y0 + L * 3.25 + (0.0 if type == "suelo" else 0.25)
		else:
			var d := Building.dir_r(r)
			y = Terrain.ground(x + d.x * 1.5, z + d.y * 1.5) - 0.05 + L * 3.0
		var dup := is_dup(w, type, x, y, z, r)
		out.append({"type": type, "x": x, "y": y, "z": z, "r": r, "dup": dup, "ok": anchor_ok and not dup and loc_ok(w, x, z, 30.0)})
	return out


# ---------------- state ----------------
static func st(w) -> Dictionary:
	if not w.has_meta("bld"):
		w.set_meta("bld", {"n": 0, "bp": {}, "jobs": []})
	return w.get_meta("bld")


static func bps(w) -> Dictionary:
	return st(w).bp


static func jobs(w) -> Array:
	return st(w).jobs


static func new_id(w) -> String:
	var s := st(w)
	s.n = int(s.n) + 1
	var Coop = load("res://scripts/net/coop.gd")
	var me: String = Coop.my_net_id(w)
	return ("b%d" % int(s.n)) if me == "host" else ("b%s_%d" % [me, int(s.n)])


static func find_job(w, id: String):
	for j in jobs(w):
		if j.id == id:
			return j
	return null


static func plan_on(w) -> bool:
	return bool(Building.bm(w).get("plan", false))


static func hire_open(w) -> bool:
	return bool(Building.bm(w).get("hire", false))


# ---------------- rules ----------------
static func loc_ok(w, x: float, z: float, maxd: float) -> bool:
	return JS.hypot(x, z) > Terrain.PLAZA + 2 and JS.hypot(x - w.P.pos.x, z - w.P.pos.z) < maxd and not load("res://scripts/sim/civs.gd").in_safe(w, x, z, 4)


static func _same(a_type: String, ax: float, ay: float, az: float, ar: int, type: String, x: float, y: float, z: float, r: int) -> bool:
	return a_type == type and absf(ax - x) < 0.3 and absf(az - z) < 0.3 and absf(ay - y) < 0.3 and ((type != "pared" and type != "muro") or ar == r)


## A real piece or a blueprint of the same type already there (building.gd's dup rule).
static func is_dup(w, type: String, x: float, y: float, z: float, r: int) -> bool:
	for q in Building.pieces(w).values():
		if _same(q.type, q.x, q.y, q.z, int(q.r), type, x, y, z, r):
			return true
	for b in bps(w).values():
		if _same(b.type, float(b.x), float(b.y), float(b.z), int(b.r), type, x, y, z, r):
			return true
	return false


## Level a piece in the same cell offers to the next one (building.gd build_target).
static func _lv(type: String, y: float) -> float:
	return y + 0.25 if type == "suelo" else (-1e9 if type == "hoguera" or type == "forja" else y + 3.0)


## Single-piece plan target: building.gd's target, stacked on blueprints too, free.
static func plan_target(w, hit):
	if hit == null:
		return null
	var t = Building.build_target(w, hit)
	if t == null:
		return null
	var type: String = t.type
	var y: float = t.y
	var cx: float = JS.js_round(hit.x / 3) * 3
	var cz: float = JS.js_round(hit.z / 3) * 3
	for b in bps(w).values():
		var lv := -1e9
		if type == "hoguera" or type == "forja":
			if b.type == "suelo" and absf(float(b.x) - t.x) <= 1.5 and absf(float(b.z) - t.z) <= 1.5:
				lv = float(b.y) + 0.25
		elif JS.js_round(float(b.x) / 3) * 3 == cx and JS.js_round(float(b.z) / 3) * 3 == cz:
			lv = _lv(b.type, float(b.y))
		if lv <= hit.y + 1.3 and lv > y:
			y = lv
	var dup := is_dup(w, type, t.x, y, t.z, int(t.r))
	return {"type": type, "x": t.x, "y": y, "z": t.z, "r": int(t.r), "dup": dup, "ok": not dup and loc_ok(w, t.x, t.z, 16.0)}


## What a click would plan now: [] or a list of {type,x,y,z,r,ok,dup} (one piece or a whole template).
static func preview(w, hit) -> Array:
	if hit == null:
		return []
	var b := Building.bm(w)
	var ti: int = int(b.get("tpl", 0))
	if ti > 0:
		return expand(w, ti - 1, hit, int(b.rot))
	var t = plan_target(w, hit)
	return [] if t == null else [t]


# ---------------- blueprint geometry (aim) ----------------
static func centre(b: Dictionary) -> Vector3:
	var d := Building.dir_r(int(b.r))
	var x: float = float(b.x)
	var y: float = float(b.y)
	var z: float = float(b.z)
	match String(b.type):
		"suelo": return Vector3(x, y + 0.1, z)
		"pared", "muro": return Vector3(x + d.x * 1.5, y + 1.5, z + d.y * 1.5)
		"rampa": return Vector3(x, y + 1.5, z)
		"forja": return Vector3(x, y + 0.5, z)
	return Vector3(x, y + 0.3, z)


static func _bp_hit(b: Dictionary, p: Vector3) -> bool:
	var x: float = float(b.x)
	var y: float = float(b.y)
	var z: float = float(b.z)
	var type: String = b.type
	if type == "suelo" or type == "rampa":
		if p.x < x - 1.5 or p.x > x + 1.5 or p.z < z - 1.5 or p.z > z + 1.5:
			return false
		var top := y + 0.25
		if type == "rampa":
			var d := Building.dir_r(int(b.r))
			top = y + JS.clampf_js(((p.x - x) * d.x + (p.z - z) * d.y) / 3 + 0.5, 0, 1) * 3 + 0.12
		return p.y <= top and p.y > top - 0.45
	if type == "pared" or type == "muro":
		var c := centre(b)
		var th := 0.4 if type == "muro" else 0.25
		var hx := 1.5 if int(b.r) % 2 == 0 else th / 2
		var hz := th / 2 if int(b.r) % 2 == 0 else 1.5
		return absf(p.x - c.x) <= hx + 0.05 and absf(p.z - c.z) <= hz + 0.05 and p.y >= y - 0.3 and p.y <= y + 3
	return false


## building.gd aim_build that also stops on blueprint floors, ramps and walls.
static func aim(w, o: Vector3, dir: Vector3):
	var near: Array = []
	for b in bps(w).values():
		if Vector2(float(b.x) - o.x, float(b.z) - o.z).length() < 28:
			near.append(b)
	var t := 0.5
	while t < 22:
		var p := o + dir * t
		if p.y < Terrain.ground(p.x, p.z) or Building.surf_hit(w, p.x, p.y, p.z):
			return p
		for b in near:
			if _bp_hit(b, p):
				return p
		t += 0.1
	return null


# ---------------- planning actions ----------------
static func toggle_plan(w) -> void:
	var b := Building.bm(w)
	b.plan = not plan_on(w)
	b.hire = false
	if b.plan:
		w.msg("Plano: las piezas no cuestan nada (N: casas hechas · K: contratar constructores)")
	else:
		b.tpl = 0
		b.pt = []
		w.msg("Plano desactivado")


static func next_template(w) -> void:
	var b := Building.bm(w)
	if not plan_on(w):
		toggle_plan(w)
	b.tpl = (int(b.get("tpl", 0)) + 1) % TEMPLATE_NAMES.size()
	w.msg("Plano: " + TEMPLATE_NAMES[int(b.tpl)])


static func update_target(w, hit) -> void:
	var b := Building.bm(w)
	if not b.on or not plan_on(w) or not w.playing:
		b.pt = []
		return
	b.t = null # the green single-piece ghost is replaced by the blueprint preview
	b.pt = preview(w, hit)


## Click in plan mode: adds the previewed blueprint pieces (all valid, or nothing). Returns the new ones.
static func place_plan(w, hit) -> Array:
	var pv: Array = preview(w, hit)
	if pv.is_empty():
		return []
	for t in pv:
		if not t.ok:
			w.msg("Ya hay una pieza ahí" if t.dup and pv.size() == 1 else "No puedes planear ahí")
			return []
	var made: Array = []
	for t in pv:
		var p := {"id": new_id(w), "type": t.type, "x": Building._fix2(t.x), "y": Building._fix2(t.y), "z": Building._fix2(t.z), "r": int(t.r), "job": ""}
		add_bp(w, p)
		made.append(p)
	var ti: int = int(Building.bm(w).get("tpl", 0))
	w.msg("Plano: %s (%d piezas)" % [TEMPLATE_NAMES[ti], made.size()] if ti > 0 else "Pieza añadida al plano")
	_req(w, {"op": "add", "p": made})
	return made


static func add_bp(w, p) -> bool:
	if not (p is Dictionary) or not p.has("id") or not Building.ptypes().has(String(p.get("type", ""))):
		return false
	var d := bps(w)
	if d.has(String(p.id)):
		return false
	d[String(p.id)] = {"id": String(p.id), "type": String(p.type), "x": float(p.x), "y": float(p.y), "z": float(p.z),
		"r": int(p.get("r", 0)), "job": String(p.get("job", ""))}
	return true


## X / right click in plan mode: removes the aimed blueprint (refunds prepaid materials). Returns its id.
static func remove_plan(w, hit) -> String:
	if hit == null:
		return ""
	var best = null
	var bd := 2.4
	for b in bps(w).values():
		var dd: float = centre(b).distance_to(hit)
		if dd < bd:
			bd = dd
			best = b
	if best == null:
		w.msg("Apunta a una pieza del plano")
		return ""
	var id: String = best.id
	var j = find_job(w, String(best.job))
	if j != null and not bool(j.sup):
		var need: Dictionary = Building.piece_def(best.type).need
		if not w.P.adm.free:
			for k in need:
				w.P.inv[k] = int(w.P.inv.get(k, 0)) + int(need[k])
	del_bp(w, id)
	w.msg("Pieza quitada del plano")
	_req(w, {"op": "del", "id": id})
	return id


static func del_bp(w, id: String) -> void:
	bps(w).erase(id)
	for j in jobs(w):
		var k: int = (j.ids as Array).find(id)
		if k >= 0:
			if k == int(j.i):
				j.prog = 0.0
			elif k < int(j.i):
				j.i = int(j.i) - 1
			(j.ids as Array).remove_at(k)


# ---------------- costs ----------------
static func free_plan(w) -> Array:
	var a: Array = []
	for b in bps(w).values():
		if String(b.job) == "" and JS.hypot(float(b.x) - w.P.pos.x, float(b.z) - w.P.pos.z) < PLAN_R:
			a.append(b)
	return a


static func work_of(list: Array) -> float:
	var s := 0.0
	for b in list:
		s += float(WORK.get(String(b.type), 8.0))
	return s


static func need_of(list: Array) -> Dictionary:
	var n := {}
	for b in list:
		var def = Building.piece_def(String(b.type))
		if def == null:
			continue
		for k in def.need:
			n[k] = int(n.get(k, 0)) + int(def.need[k])
	return n


static func rate(n: int) -> float:
	return 0.0 if n <= 0 else n * (1.0 - 0.06 * (n - 1))


static func est_time(work: float, n: int) -> float:
	return work / rate(maxi(1, n))


static func wage(work: float, n: int) -> int:
	return maxi(MIN_PAY, int(ceil(work * WAGE * n * (1.0 + 0.1 * (n - 1)))))


## Most builders a payment buys (0: not even one).
static func workers_for_pay(work: float, coins: int) -> int:
	var best := 0
	for n in range(1, MAX_N + 1):
		if wage(work, n) <= coins:
			best = n
	return best


static func supply_cost(need: Dictionary) -> int:
	var Markets = load("res://scripts/sim/markets.gd")
	var s := 0.0
	for k in need:
		s += int(need[k]) * Markets.price(k)
	return int(ceil(s * SUPPLY_K))


static func fmt_t(s: float) -> String:
	var t := int(ceil(s))
	return "%d:%02d" % [t / 60, t % 60]


# ---------------- hiring ----------------
static func toggle_hire(w) -> void:
	var b := Building.bm(w)
	if hire_open(w):
		b.hire = false
		return
	if free_plan(w).is_empty():
		w.msg("No hay ningún plano cerca: planea con P")
		return
	b.hire = true
	b.hn = clampi(int(b.get("hn", 2)), 1, MAX_N)
	b.hs = bool(b.get("hs", false))


## Hires n builders for the free blueprints near the player; sup = the crew brings the materials.
## Returns the job (or a pending dict on a co-op client), null when refused (message says why).
static func hire(w, n: int, sup: bool):
	var list := free_plan(w)
	if list.is_empty():
		w.msg("No hay ningún plano cerca: planea con P")
		return null
	n = clampi(n, 1, MAX_N)
	var P = w.P
	var work := work_of(list)
	var need := need_of(list)
	var cost := wage(work, n) + (supply_cost(need) if sup else 0)
	var coins := int(P.inv.get("moneda", 0))
	if not P.adm.free:
		if coins < cost:
			w.msg("No tienes suficientes monedas (%d de %d)" % [coins, cost])
			return null
		if not sup and not Building.can(P, need):
			w.msg("Te faltan materiales: %s (M: que los traigan ellos)" % Building.need_txt(need))
			return null
		P.inv.moneda = coins - cost
		if not sup:
			Building.pay(P, need)
	var ids: Array = []
	for b in list:
		ids.append(b.id)
	Building.bm(w).hire = false
	w.msg("Has contratado %d constructor%s por %d monedas · Tiempo estimado: %s" % [n, "" if n == 1 else "es", cost, fmt_t(est_time(work, n))])
	var Coop = load("res://scripts/net/coop.gd")
	if not Coop.auth(w):
		for b in list:
			b.job = "pend"
		_req(w, {"op": "hire", "ids": ids, "n": n, "sup": sup, "pay": cost})
		return {"pending": true, "ids": ids, "n": n}
	return make_job(w, ids, n, sup, cost)


static func _order_key(b: Dictionary, ymin: float) -> float:
	return floor((float(b.y) - ymin) / 2.5) * 10 + int(ORDER.get(String(b.type), 3))


static func make_job(w, ids: Array, n: int, sup: bool, pay: int):
	var list: Array = []
	for id in ids:
		var b = bps(w).get(String(id))
		if b != null and (String(b.job) == "" or String(b.job) == "pend"):
			list.append(b)
	if list.is_empty():
		return null
	var ymin := 1e9
	var sx := 0.0
	var sz := 0.0
	for b in list:
		ymin = minf(ymin, float(b.y))
		sx += float(b.x)
		sz += float(b.z)
	sx /= list.size()
	sz /= list.size()
	var idx := {}
	for i in list.size():
		idx[list[i].id] = i
	list.sort_custom(func(a, b):
		var ka := _order_key(a, ymin)
		var kb := _order_key(b, ymin)
		return ka < kb or (ka == kb and int(idx[a.id]) < int(idx[b.id])))
	# they come from the nearest settlement (village or market), else from the player's side
	var from := Vector2(w.P.pos.x, w.P.pos.z)
	var bd := 1e9
	var places: Array = []
	if w.village != null and w.village.has("x"):
		places.append(Vector2(float(w.village.x), float(w.village.z)))
	for m in load("res://scripts/sim/civs.gd").markets(w):
		places.append(Vector2(float(m.x), float(m.z)))
	for p in places:
		var d := JS.hypot(p.x - sx, p.y - sz)
		if d < bd:
			bd = d
			from = p
	var dv := Vector2(from.x - sx, from.y - sz)
	if dv.length() < 0.1:
		dv = Vector2(0, 1)
	dv = dv.normalized()
	var j := {"id": new_id(w), "n": clampi(n, 1, MAX_N), "sup": sup, "pay": pay, "ids": [], "i": 0, "prog": 0.0,
		"st": "come", "t": 0.0, "calm": 0.0, "built": 0, "total": list.size(), "x": sx, "z": sz,
		"fx": sx + dv.x * ARRIVE_D, "fz": sz + dv.y * ARRIVE_D, "cx": sx + dv.x * 7.0, "cz": sz + dv.y * 7.0, "hit": 0.0}
	for b in list:
		b.job = j.id
		j.ids.append(b.id)
	jobs(w).append(j)
	return j


# ---------------- simulation (host) ----------------
static func is_threat(o: Dictionary) -> bool:
	if o.gone or o.get("folk", false) or o.tame or float(o.get("dead", 0.0)) > 0:
		return false
	var k: String = o.kind
	if k == "ciervo" or k == "golem" or o.has("guard"):
		return false
	if float(o.get("angry", 0.0)) > 0:
		return true
	return k.begins_with("gob_") or k.begins_with("orco") or k in ["lobo", "espectro", "oso", "arana", "escorpion", "alfa", "titan", "wyvern", "caballero_espectral", "dragon_negro", "jabali"]


static func crew(w, j: Dictionary) -> Array:
	var a: Array = []
	for o in w.ents:
		if not o.gone and String(o.get("bld", "")) == String(j.id):
			a.append(o)
	return a


static func builder_kinds() -> Array:
	var K: Array = Ref.t("KINDS")
	var a: Array = []
	for k in KIND_PREF:
		if K.has(k) and not Ref.mob(k).is_empty():
			a.append(k)
	return a if not a.is_empty() else KIND_FALLBACK


static func _player_near(w, x: float, z: float, r: float) -> bool:
	for q in w.plist():
		if JS.hypot(q.pos.x - x, q.pos.z - z) < r:
			return true
	return false


static func _spawn_crew(w, j: Dictionary) -> void:
	var have := {}
	for o in crew(w, j):
		have[int(o.bld_slot)] = true
	var Mobs = load("res://scripts/sim/mobs.gd")
	var kinds := builder_kinds()
	var leaving: bool = j.st == "leave"
	for i in int(j.n):
		if have.has(i) or leaving:
			continue
		var a := i * 1.1
		var x: float = float(j.fx) + sin(a) * 1.6
		var z: float = float(j.fz) + cos(a) * 1.6
		if j.st == "work" or int(j.built) > 0: # they were already here (e.g. the player came back)
			x = float(j.cx) + sin(a) * 1.6
			z = float(j.cz) + cos(a) * 1.6
		var o: Dictionary = Mobs.mk_mob(w, kinds[i % kinds.size()], x, z, null, {"lvl": 10, "rar": 0})
		o.pos = Vector3(x, w.ground_at(x, z, Terrain.ground(x, z) + 2.0), z)
		o.folk = true
		o.bld = j.id
		o.bld_slot = i
		o.bld_stuck = 0.0
		o.home = {"x": x, "z": z}


## Current blueprint of a job (skips ids that vanished), or null.
static func current(w, j: Dictionary):
	while int(j.i) < (j.ids as Array).size():
		var b = bps(w).get(String(j.ids[int(j.i)]))
		if b != null:
			return b
		(j.ids as Array).remove_at(int(j.i))
		j.prog = 0.0
	return null


static func work_spot(b: Dictionary, slot: int) -> Vector2:
	var c := centre(b)
	var a := slot * TAU / MAX_N + 0.4
	return Vector2(c.x + sin(a) * 2.2, c.z + cos(a) * 2.2)


static func tick(w, dt: float) -> void:
	var Coop = load("res://scripts/net/coop.gd")
	if not Coop.auth(w) or not w.playing:
		return
	var J := jobs(w)
	# orphans (job finished / loaded save) go away
	for o in w.ents.duplicate():
		if o.has("bld") and find_job(w, String(o.bld)) == null:
			load("res://scripts/sim/mobs.gd").remove_ent(w, o)
	for j in J.duplicate():
		_tick_job(w, j, dt)


static func _tick_job(w, j: Dictionary, dt: float) -> void:
	var Mobs = load("res://scripts/sim/mobs.gd")
	var near := _player_near(w, float(j.x), float(j.z), SPAWN_NEAR)
	if near:
		_spawn_crew(w, j)
	var cw := crew(w, j)
	var noai: bool = w.P.adm.noai
	j.t = float(j.t) + dt
	if j.st == "leave":
		if j.t > LEAVE_T or cw.is_empty():
			for o in cw:
				Mobs.remove_ent(w, o)
			jobs(w).erase(j)
			_bump(w)
		return
	# danger: flee and pause
	var threat = null
	var td := 1e9
	for o in w.ents:
		if not is_threat(o):
			continue
		var d := JS.hypot(o.pos.x - float(j.x), o.pos.z - float(j.z))
		for c in cw:
			d = minf(d, JS.hypot(o.pos.x - c.pos.x, o.pos.z - c.pos.z))
		if d < td:
			td = d
			threat = o
		for c in cw: # a creature next to a builder hurts him (never below 1 hp)
			var dc := JS.hypot(o.pos.x - c.pos.x, o.pos.z - c.pos.z)
			if dc < float(o.r) + 1.6:
				c.hp = maxf(1.0, float(c.hp) - float(o.dm if o.dm else 8.0) * 0.6 * dt)
				c.flash = 0.2
				c.bar_t = 5.0
	if j.st == "flee":
		if threat == null or td > CALM_R:
			j.calm = float(j.calm) + dt
			if j.calm >= CALM_T:
				j.st = "work"
				w.msg("Los constructores vuelven al trabajo")
				_bump(w)
		else:
			j.calm = 0.0
		for c in cw:
			c.sw = 0.0
		return
	if threat != null and td < THREAT_R:
		j.st = "flee"
		j.calm = 0.0
		j.threat = threat.id
		w.msg("¡Los constructores huyen! %s cerca de la obra" % String(Ref.mob(threat.kind).get("n", "Una criatura")))
		_bump(w)
		return
	for c in cw: # rest heals
		c.hp = minf(float(c.max), float(c.hp) + 2.0 * dt)
	var b = current(w, j)
	if b == null:
		_finish(w, j)
		return
	var c3 := centre(b)
	var n_eff := 0
	if cw.is_empty() or noai:
		n_eff = int(j.n)
	else:
		for c in cw:
			if JS.hypot(c.pos.x - c3.x, c.pos.z - c3.z) < AT_WORK_R:
				n_eff += 1
				# hammering: swing (host model), pose pulse for clients
				if float(c.get("mv", 0.0)) < 0.5:
					var ph := fmod(float(w.T) * 1.5 + int(c.bld_slot) * 0.37, 1.0)
					c.sw = 1.0 - ph
					c.pose = 1 if ph < 0.25 else 0
					c.face = atan2(c3.x - c.pos.x, c3.z - c.pos.z)
				else:
					c.sw = 0.0
			else:
				c.sw = 0.0
	if n_eff > 0 and j.st == "come":
		j.st = "work"
		_bump(w)
	if n_eff == 0:
		return
	j.prog = float(j.prog) + dt * rate(n_eff) / float(WORK.get(String(b.type), 8.0))
	j.hit = float(j.hit) + dt
	if j.hit > 0.8 and near and not cw.is_empty():
		j.hit = 0.0
		w.fx({"k": "burst", "p": c3, "c": "#c8a878"})
	if float(j.prog) >= 1.0:
		_complete_piece(w, j, b)


static func _complete_piece(w, j: Dictionary, b: Dictionary) -> void:
	var id: String = b.id
	bps(w).erase(id)
	j.i = int(j.i) + 1
	j.prog = 0.0
	j.built = int(j.built) + 1
	if not Building.pieces(w).has(id) and not is_dup_real(w, b):
		Building.add_piece(w, {"id": id, "type": b.type, "x": b.x, "y": b.y, "z": b.z, "r": int(b.r)})
	w.fx({"k": "burst", "p": centre(b), "c": "#c8a878"})
	_bump(w)
	if current(w, j) == null:
		_finish(w, j)


static func is_dup_real(w, b: Dictionary) -> bool:
	for q in Building.pieces(w).values():
		if _same(q.type, q.x, q.y, q.z, int(q.r), String(b.type), float(b.x), float(b.y), float(b.z), int(b.r)):
			return true
	return false


static func _finish(w, j: Dictionary) -> void:
	j.st = "leave"
	j.t = 0.0
	for o in crew(w, j):
		o.sw = 0.0
		o.pose = 0
	w.msg("¡Construcción terminada!")
	w.fx({"k": "burst", "p": Vector3(float(j.x), w.ground_at(float(j.x), float(j.z), 1e3) + 1.0, float(j.z)), "c": "#ffd24a"})
	_bump(w)


## Builder movement for mobs.gd (through town_folk.gd ai): [mx, mz, speed].
static func ai(w, o: Dictionary, dt: float) -> Array:
	var j = find_job(w, String(o.get("bld", "")))
	if j == null:
		return [0.0, 0.0, 0.0]
	var tg: Vector2
	var sp := WALK
	if j.st == "flee":
		var th = w.find_ent(String(j.get("threat", "")))
		var away := Vector2(o.pos.x - float(j.x), o.pos.z - float(j.z))
		if th != null:
			away = Vector2(o.pos.x - th.pos.x, o.pos.z - th.pos.z)
		if away.length() < 0.1:
			away = Vector2(float(j.fx) - float(j.x), float(j.fz) - float(j.z))
		if JS.hypot(o.pos.x - float(j.x), o.pos.z - float(j.z)) > 32:
			return [0.0, 0.0, 0.0]
		away = away.normalized()
		o.face = atan2(away.x, away.y)
		return [away.x, away.y, RUN]
	if j.st == "leave":
		tg = Vector2(float(j.fx), float(j.fz))
	else:
		var b = current(w, j)
		if b == null:
			return [0.0, 0.0, 0.0]
		tg = work_spot(b, int(o.get("bld_slot", 0)))
	var dx: float = tg.x - o.pos.x
	var dz: float = tg.y - o.pos.z
	var d := JS.hypot(dx, dz)
	if d < 0.6:
		o.bld_stuck = 0.0
		return [0.0, 0.0, 0.0]
	if float(o.get("mv", 1.0)) < 0.25:
		o.bld_stuck = float(o.get("bld_stuck", 0.0)) + dt
		if o.bld_stuck > 3.0 and j.st != "leave": # blocked by a wall: step round it (they are builders)
			o.bld_stuck = 0.0
			o.pos = Vector3(tg.x, w.ground_at(tg.x, tg.y, o.pos.y + 3.5), tg.y)
			return [0.0, 0.0, 0.0]
	else:
		o.bld_stuck = 0.0
	o.face = atan2(dx, dz)
	return [dx / d, dz / d, sp]


static func _bump(w) -> void:
	w.set_meta("bld_rev", int(w.get_meta("bld_rev", 0)) + 1)


# ---------------- persistence ----------------
static func serialize(w) -> Dictionary:
	var s := st(w)
	var a: Array = []
	for b in s.bp.values():
		a.append({"id": b.id, "type": b.type, "x": Building._fix2(b.x), "y": Building._fix2(b.y), "z": Building._fix2(b.z), "r": int(b.r), "job": b.job})
	var J: Array = []
	for j in s.jobs:
		var c: Dictionary = j.duplicate(true)
		c.erase("threat")
		J.append(c)
	return {"n": int(s.n), "bp": a, "jobs": J}


static func deserialize(w, d) -> void:
	var s := st(w)
	var keep_n: int = int(s.n)
	s.bp = {}
	s.jobs = []
	if not (d is Dictionary):
		return
	s.n = maxi(keep_n, int(d.get("n", 0)))
	for p in d.get("bp", []):
		add_bp(w, p)
	for jd in d.get("jobs", []):
		if not (jd is Dictionary) or not jd.has("id"):
			continue
		var j: Dictionary = jd.duplicate(true)
		for k in ["n", "pay", "i", "built", "total"]:
			j[k] = int(j.get(k, 0))
		for k in ["prog", "t", "calm", "x", "z", "fx", "fz", "cx", "cz", "hit"]:
			j[k] = float(j.get(k, 0.0))
		j.sup = bool(j.get("sup", false))
		j.st = String(j.get("st", "come"))
		var ids: Array = []
		for id in j.get("ids", []):
			ids.append(String(id))
		j.ids = ids
		s.jobs.append(j)


# ---------------- co-op ----------------
static func _req(w, m: Dictionary) -> void:
	var Coop = load("res://scripts/net/coop.gd")
	var cn = Coop.of(w)
	if cn == null or cn.role() == "solo":
		return
	m.t = "bldq"
	if cn.role() == "client":
		cn.send(m)
	elif m.op != "hire": # the host's own plan edits reach clients in the next snapshot
		_bump(w)


static func snapshot(w) -> Dictionary:
	return {"t": "bld", "s": serialize(w)}


## Host: broadcast the state on change (at most 4 Hz) and every 2 s. Called from coop.gd sync_diffs.
static func net_tick(w, cn, now_ms: float = -1.0) -> bool:
	if cn == null or cn.role() != "host":
		return false
	var now: float = now_ms if now_ms >= 0 else float(Time.get_ticks_msec())
	var last: float = float(w.get_meta("bld_sent_t", -1e9))
	var rev: int = int(w.get_meta("bld_rev", 0))
	var changed: bool = rev != int(w.get_meta("bld_sent_rev", -1))
	var working := false
	for j in jobs(w):
		if j.st == "work":
			working = true
	if (changed or working) and now - last >= 250.0 or now - last >= 2000.0:
		w.set_meta("bld_sent_t", now)
		w.set_meta("bld_sent_rev", rev)
		cn.bcast(snapshot(w))
		return true
	return false


## 'bld' (host → clients: state) and 'bldq' (client → host: requests). Called from coop.gd _on_msg.
static func on_msg(w, m: Dictionary, _from: String, cn) -> void:
	var H: bool = cn == null or cn.role() == "host"
	match String(m.get("t", "")):
		"bld":
			if H:
				return
			var old := {}
			for j in jobs(w):
				old[j.id] = String(j.st)
			deserialize(w, m.get("s"))
			for j in jobs(w):
				var o: String = old.get(j.id, "")
				if j.st == o or o == "":
					continue
				if j.st == "leave":
					w.msg("¡Construcción terminada!")
				elif j.st == "flee":
					w.msg("¡Los constructores huyen!")
				elif o == "flee":
					w.msg("Los constructores vuelven al trabajo")
		"bldq":
			if not H:
				return
			match String(m.get("op", "")):
				"add":
					for p in m.get("p", []):
						if p is Dictionary and not is_dup(w, String(p.get("type", "")), float(p.get("x", 0)), float(p.get("y", 0)), float(p.get("z", 0)), int(p.get("r", 0))):
							var c: Dictionary = p.duplicate()
							c.job = ""
							add_bp(w, c)
				"del":
					del_bp(w, String(m.get("id", "")))
				"hire":
					make_job(w, m.get("ids", []), int(m.get("n", 1)), bool(m.get("sup", false)), int(m.get("pay", 0)))
			_bump(w)


# ---------------- input / HUD ----------------
## Build-mode key handler: true when consumed. Called from main.gd before building.gd's keys.
static func key(w, code: int, hit) -> bool:
	var b := Building.bm(w)
	if not b.on:
		return false
	if hire_open(w):
		if code >= KEY_1 and code <= KEY_6:
			b.hn = code - KEY_1 + 1
			return true
		match code:
			KEY_M:
				b.hs = not bool(b.get("hs", false))
				return true
			KEY_ENTER, KEY_KP_ENTER:
				hire(w, int(b.hn), bool(b.hs))
				return true
			KEY_K, KEY_ESCAPE:
				b.hire = false
				return code == KEY_K
	match code:
		KEY_P:
			toggle_plan(w)
			return true
		KEY_N:
			next_template(w)
			return true
		KEY_K:
			toggle_hire(w)
			return true
		KEY_X:
			if plan_on(w):
				remove_plan(w, hit)
				return true
	return false


## Build-mode mouse handler: true when consumed. Called from main.gd before building.gd's clicks.
static func click(w, button: int, hit) -> bool:
	var b := Building.bm(w)
	if not b.on:
		return false
	if hire_open(w):
		match button:
			MOUSE_BUTTON_LEFT: hire(w, int(b.hn), bool(b.hs))
			MOUSE_BUTTON_RIGHT: b.hire = false
			MOUSE_BUTTON_WHEEL_UP: b.hn = clampi(int(b.hn) + 1, 1, MAX_N)
			MOUSE_BUTTON_WHEEL_DOWN: b.hn = clampi(int(b.hn) - 1, 1, MAX_N)
		return true
	if not plan_on(w):
		return false
	match button:
		MOUSE_BUTTON_LEFT:
			place_plan(w, hit)
			return true
		MOUSE_BUTTON_RIGHT:
			remove_plan(w, hit)
			return true
	return false


## Extra HUD lines (bbcode) for the build panel: plan summary, hiring dialog, job progress ("" = none).
static func hud_text(w) -> String:
	var b := Building.bm(w)
	var lines: PackedStringArray = []
	if b.on and hire_open(w):
		var list := free_plan(w)
		var work := work_of(list)
		var need := need_of(list)
		var n: int = clampi(int(b.get("hn", 1)), 1, MAX_N)
		var tiers: PackedStringArray = []
		for k in range(1, MAX_N + 1):
			var s := "%d·%d" % [k, wage(work, k)]
			tiers.append("[bgcolor=#e9c46a38][color=#ffffff]%s[/color][/bgcolor]" % s if k == n else s)
		var sup: bool = bool(b.get("hs", false))
		var sc := supply_cost(need)
		var total := wage(work, n) + (sc if sup else 0)
		lines.append("[b][color=#ffd24a]Contratar constructores[/color][/b] · plano de %d piezas · tienes %d monedas" % [list.size(), int(w.P.inv.get("moneda", 0))])
		lines.append("Pago (monedas): %s → %d constructor%s · Tiempo estimado: %s" % ["  ".join(tiers), n, "" if n == 1 else "es", fmt_t(est_time(work, n))])
		lines.append("Materiales: %s · Total: %d monedas" % [("los traen ellos (+%d monedas)" % sc) if sup else ("tuyos (%s)" % Building.need_txt(need)), total])
		lines.append("[font_size=11]1–6 o rueda: pago · M: materiales · Clic o Intro: contratar · K: cancelar[/font_size]")
	elif b.on and plan_on(w):
		var ti: int = int(b.get("tpl", 0))
		var pv: Array = b.get("pt", [])
		var head := "[color=%s]Plano[/color] · N: %s" % [BLUE, TEMPLATE_NAMES[ti]]
		if ti > 0 and not pv.is_empty():
			head += " (%d piezas: %s · %s)" % [pv.size(), Building.need_txt(need_of(pv)), fmt_t(est_time(work_of(pv), 1))]
		lines.append(head)
		var list := free_plan(w)
		if list.is_empty():
			lines.append("Clic: planear gratis · X: quitar del plano · R: girar")
		else:
			lines.append("Plano cerca: %d piezas · Coste: %s · Tiempo estimado: %s (1 constructor) · K: contratar constructores" % [list.size(), Building.need_txt(need_of(list)), fmt_t(est_time(work_of(list), 1))])
	for j in jobs(w):
		if JS.hypot(float(j.x) - w.P.pos.x, float(j.z) - w.P.pos.z) > 150:
			continue
		var left := 0.0
		for k in range(int(j.i), (j.ids as Array).size()):
			var q = bps(w).get(String(j.ids[k]))
			if q != null:
				left += float(WORK.get(String(q.type), 8.0))
		left -= float(j.prog) * float(WORK.get(_cur_type(w, j), 8.0))
		var stt: String = {"come": "llegando", "work": "trabajando", "flee": "¡huyendo!", "leave": "terminado"}.get(String(j.st), "")
		lines.append("Constructores (%d): %d/%d piezas · %s%s" % [int(j.n), int(j.built), int(j.total), stt,
			(" · quedan %s" % fmt_t(maxf(0.0, left) / rate(int(j.n)))) if j.st != "leave" else ""])
	return "\n".join(lines)


static func _cur_type(w, j: Dictionary) -> String:
	if int(j.i) < (j.ids as Array).size():
		var q = bps(w).get(String(j.ids[int(j.i)]))
		if q != null:
			return String(q.type)
	return "suelo"
