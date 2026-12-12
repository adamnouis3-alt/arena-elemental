## Field tactics for armed NPCs (not in the reference; user request): "if an enemy can't cross he doesn't keep
## bumping into the wall waiting to be shot from outside; camps deploy their archers to the front when the enemy
## won't come close and they can't charge". A layer after npc_ai.gd steer (mobs.gd hook) for driven humanoids;
## the walkability grids, fields and the frame budget live in nav_grid.gd. Host only (mobs.gd runs on the host);
## all state is runtime-only (o.tq, w.get_meta("tactics")), never saved.
##
## 1. Reachability (melee): every PROBE_T s a cheap straight-line probe (colliders, water, target height). While
##    it is clear and the NPC makes progress nothing changes (the duel layer keeps full control). Otherwise, or
##    when stuck (no progress for STUCK_T s while trying to move), the nav grid answers:
##      reachable   → "path": follow the target's distance field (around walls, through an open gate, up a ramp).
##      unreachable → "hold": stop pressing; search walkable cells nearby (COVER_CELLS) for one where a blocker lies
##                    between it and the target (nav_grid ray_blocked), walk there, raise the guard and wait;
##                    with no cover, fall back to the walkable cell farthest from the target and keep moving
##                    there (never standing still in the open). Javelin throwers keep at throwing range instead.
##      When the target becomes reachable again (gate opens, it comes down) they charge ("¡Al ataque!").
## 2. Camp sieges (every SIEGE_T s per populated camp): a threat within R + SIEGE_R that the camp cannot reach,
##    or that keeps hurting members from range (hp drops while no player is within SNIPE_D of the victim),
##    starts a siege: a horn (npc_ai.gd blow_horn: allies come, the alarm rises), "¡Arqueros, a la muralla!",
##    archers go to slots SLOT_BACK m inside the wall facing the threat and shoot (lobbing over the wall when it
##    blocks the line), javelin throwers too, shield bearers form a line behind them with guards up, shamans
##    stay behind the line. Other melee use the hold rules above, and charge as soon as a path opens. The siege
##    ends SIEGE_END s after the threat is gone or reachable and no longer sniping.
## 3. Archers outside sieges move to a spot with line of sight when they lose it for LOS_LOST checks.
## 4. Dungeons: a creature whose flow step is empty (target unreachable) backs out of sight (dungeon_cover).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Nav := preload("res://scripts/sim/nav_grid.gd")
const Reach := preload("res://scripts/sim/reach.gd") # flyers out of melee reach count as unreachable
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Brains := preload("res://scripts/sim/npc_brains.gd") # camp sallies, leaders that keep to their hall

const PROBE_T := 0.5
const STUCK_T := 1.0
const STUCK_MOVE := 0.4
const COVER_CELLS := 160
const COVER_STEPS := 12
const COVER_RAYS := 20
const EXPOSED_RETRY := 2.5
const SIEGE_T := 0.5
const SIEGE_R := 50.0
const SIEGE_END := 5.0
const SNIPE_D := 6.5
const SNIPE_MEM := 8.0
const SLOT_BACK := 5.5
const SHIELD_BACK := 8.0
const LOB_RANGE := 42.0
const DIRECT_RANGE := 30.0
const LOS_T := 1.0
const LOS_LOST := 2
const JAV_KEEP := Vector2(9.0, 17.0)
const MSG_DEPLOY := "¡Arqueros, a la muralla!"
const MSG_COVER := "¡A cubierto!"
const MSG_CHARGE := "¡Al ataque!"


## Off: steer / frame do nothing (benchmarks, debugging).
static var enabled := true


# ======================================================================= state
static func st(w) -> Dictionary:
	if not w.has_meta("tactics"):
		w.set_meta("tactics", {"fT": -1.0, "ct": 0.0, "camps": {}})
	return w.get_meta("tactics")


static func _t(o: Dictionary) -> Dictionary:
	if not o.has("tq"):
		o.tq = {"m": "", "pt": 0.0, "direct": true, "stuck": 0, "sk_t": 0.0, "sk_p": o.pos, "sk_w": 0.0, "cv": null, "cj": null,
			"path": [], "exp": false, "ex_t": 0.0, "hp": float(o.hp), "side": 0.0, "lt": 0.0, "los": true, "nolos": 0, "rp": null,
			"fire": 0.0}
	return o.tq


static func mode(o: Dictionary) -> String:
	return String(o.get("tq", {}).get("m", ""))


## Once per sim step (mobs.gd update_mobs): background nav work and the camp siege check.
static func frame(w, dt: float) -> void:
	if not enabled:
		return
	var S := st(w)
	if float(S.fT) == float(w.T):
		return
	S.fT = float(w.T)
	Nav.st(w)
	Nav.pump(w)
	S.ct = float(S.ct) - dt
	if float(S.ct) <= 0:
		S.ct = SIEGE_T
		_camps_tick(w)


static func _camp(w, o: Dictionary):
	if o.get("camp") == null or int(o.camp) < 0 or int(o.camp) >= w.camps.size():
		return null
	return w.camps[int(o.camp)]


static func _spd(o: Dictionary) -> float:
	return float(Ref.mob(o.kind).get("spd", 4.0))


static func _floater(w, o: Dictionary, s: String) -> void:
	w.fx({"k": "floater", "p": Vector3(o.pos.x, o.pos.y + float(o.get("cy", 0.9)) * 2 + 0.4, o.pos.z), "n": s, "e": ""})


# ======================================================================= per NPC
## Called by mobs.gd for driven humanoids right after npc_ai.gd steer. Returns the (re)shaped [mx, mz, sp].
static func steer(w, o: Dictionary, tgt, mx: float, mz: float, sp: float, dt: float) -> Array:
	if not enabled:
		return [mx, mz, sp]
	if float(o.get("flee", 0.0)) > 0 or o.get("carry") != null:
		if o.has("tq"):
			o.tq.m = ""
		return [mx, mz, sp]
	var CS = _siege_of(w, o)
	if CS != null and CS.slots.has(o.id):
		return _slot(w, o, tgt, CS, CS.slots[o.id], mx, mz, sp, dt)
	if tgt == null or not (tgt is Dictionary) or not tgt.has("pos"):
		if o.has("tq"):
			o.tq.m = ""
		return [mx, mz, sp]
	var T := _t(o)
	var r := NpcAI.role(o.kind)
	if r == "arq" and o.get("perch") == null:
		return _ranged(w, o, tgt, mx, mz, sp, dt, T)
	if not NpcAI.is_melee(o.kind) or (int(o.get("parts", 0)) & 2):
		return [mx, mz, sp]
	return _melee(w, o, tgt, mx, mz, sp, dt, T)


static func _stuck_track(o: Dictionary, T: Dictionary, sp: float, want: bool, dt: float) -> void:
	T.sk_t = float(T.sk_t) + dt
	if want and sp > 0.5:
		T.sk_w = float(T.sk_w) + dt
	if float(T.sk_t) >= STUCK_T:
		var p: Vector3 = T.sk_p
		var moved := JS.hypot(o.pos.x - p.x, o.pos.z - p.z)
		if float(T.sk_w) > STUCK_T * 0.7 and moved < STUCK_MOVE:
			T.stuck = mini(int(T.stuck) + 1, 4)
		elif moved >= STUCK_MOVE * 2:
			T.stuck = maxi(0, int(T.stuck) - 1)
		T.sk_t = 0.0
		T.sk_w = 0.0
		T.sk_p = o.pos


## Straight-line probe: true when nothing obvious stands between a and b (colliders, boxes, water, height).
static func probe(w, a: Vector3, b: Vector3) -> bool:
	if absf(b.y - a.y) > 1.8 or b.y - Terrain.ground(b.x, b.z) > 1.8:
		return false
	var d := JS.hypot(b.x - a.x, b.z - a.z)
	var n := int(d)
	Nav.spend(w, n * 2 + 2)
	for s in range(1, n):
		var k := float(s) / n
		var px := a.x + (b.x - a.x) * k
		var pz := a.z + (b.z - a.z) * k
		if JS.hypot(b.x - px, b.z - pz) < 1.2:
			break
		if w.cols.blocked(px, pz, 0.3):
			return false
		if s % 2 == 0 and Terrain.ground(px, pz) < Nav.WATER:
			return false
		for bx in w.cols.boxes:
			if px > float(bx.x0) - 0.3 and px < float(bx.x1) + 0.3 and pz > float(bx.z0) - 0.3 and pz < float(bx.z1) + 0.3 and float(bx.y0) < a.y + 1.6:
				return false
	return true


static func _melee(w, o: Dictionary, tgt: Dictionary, mx: float, mz: float, sp: float, dt: float, T: Dictionary) -> Array:
	var gp: Vector3 = o.pos
	var tp: Vector3 = tgt.pos
	var l := JS.hypot(tp.x - gp.x, tp.z - gp.z)
	var reach := float(o.r) + 1.4
	# a flyer out of melee reach (reach.gd) is unreachable whatever the grid says: hold / take cover and look up
	# (archers shoot), no running in circles under it
	T.air = Reach.out_of_reach(w, o, tgt)
	_stuck_track(o, T, sp, l > reach + 1.2, dt)
	if (l < reach + 0.8 and absf(tp.y - gp.y) < 2.0) or l > 70:
		_leave(o, T)
		return [mx, mz, sp]
	T.pt = float(T.pt) - dt
	if float(T.pt) <= 0 and Nav.can_spend(w, int(l) * 2 + 4):
		T.pt = PROBE_T
		T.direct = probe(w, gp, tp)
	if bool(T.direct) and int(T.stuck) == 0 and String(T.m) == "":
		return [mx, mz, sp]
	var G := Nav.grid_for(w, gp, tp, _camp(w, o))
	var rc := Nav.reach(G, gp.x, gp.z, tp)
	if bool(T.air) and rc == 1:
		rc = 0
	var spd := _spd(o)
	if rc == -1: # grid not ready yet
		var kw = Brains.king_hold(o, tgt) # a camp leader waits in its hall until it knows the way
		if kw is Array:
			return kw
		if String(T.m) == "hold":
			return _hold(w, o, tgt, G, T, spd, dt)
		if int(T.stuck) > 0: # stop pressing into whatever it is while the grid builds
			return _evade(o, tp, spd, 0.5)
		return [mx, mz, sp]
	if rc == 1:
		if String(T.m) == "hold":
			_floater(w, o, MSG_CHARGE)
			o.angry = maxf(float(o.angry), 8.0)
		T.cv = null
		T.cj = null
		T.path = []
		if bool(T.direct) and int(T.stuck) == 0:
			T.m = ""
			return [mx, mz, sp]
		T.m = "path"
		var F := Nav.field(w, G, String(tgt.get("id", "?")), tp)
		var wp := Vector2.INF
		if Nav.can_spend(w, 30) and Nav.dist_at(G, F, gp.x, gp.z) >= 0:
			wp = Nav.waypoint(w, G, F, gp.x, gp.z)
		if wp == Vector2.INF:
			if int(T.stuck) >= 2:
				return _sidestep(o, T, mx, mz, spd, dt)
			return [mx, mz, sp]
		var v := Vector2(wp.x - gp.x, wp.y - gp.z)
		if v.length() < 0.05:
			return [mx, mz, sp]
		v = v.normalized()
		if int(T.stuck) >= 2:
			return _sidestep(o, T, v.x, v.y, spd, dt)
		if l > 6:
			o.face = atan2(v.x, v.y)
		o.press = false
		return [v.x, v.y, spd]
	return _hold(w, o, tgt, G, T, spd, dt)


## Camina hacia un punto cualquiera (llamada de ayuda, reunión...) con el mapa de rutas: puertas y rodeos en vez de
## empujar en línea recta contra una muralla. Devuelve [mx, mz, vel], o null si la línea recta está libre o aún no hay ruta
## (el que llama sigue entonces con su movimiento de siempre).
static func go_to(w, o: Dictionary, dest: Vector3, spd: float, dt: float):
	if not enabled:
		return null
	var gp: Vector3 = o.pos
	var l := JS.hypot(dest.x - gp.x, dest.z - gp.z)
	if l < 6.0 or l > 90.0:
		return null
	var T := _t(o)
	T.pt = float(T.pt) - dt
	if float(T.pt) <= 0 and Nav.can_spend(w, int(l) * 2 + 4):
		T.pt = PROBE_T
		T.direct = probe(w, gp, dest)
	if bool(T.direct):
		return null
	var G := Nav.grid_for(w, gp, dest, _camp(w, o))
	if Nav.reach(G, gp.x, gp.z, dest) != 1 or not Nav.can_spend(w, 30):
		return null
	var F := Nav.field(w, G, "pt%d_%d" % [int(dest.x / 4.0), int(dest.z / 4.0)], dest)
	if Nav.dist_at(G, F, gp.x, gp.z) < 0:
		return null
	var wp := Nav.waypoint(w, G, F, gp.x, gp.z)
	if wp == Vector2.INF:
		return null
	var v := Vector2(wp.x - gp.x, wp.y - gp.z)
	if v.length() < 0.05:
		return null
	v = v.normalized()
	o.face = atan2(v.x, v.y)
	return [v.x, v.y, spd]


static func _leave(o: Dictionary, T: Dictionary) -> void:
	T.m = ""
	T.cv = null
	T.cj = null
	T.path = []


static func _sidestep(o: Dictionary, T: Dictionary, mx: float, mz: float, spd: float, dt: float) -> Array:
	T.side = float(T.side) + dt
	if float(T.side) > 1.6:
		T.side = 0.0
		T.stuck = 1
	var s: float = float(o.get("sdir", 1.0))
	return [mx * 0.3 - mz * s, mz * 0.3 + mx * s, spd * 0.8]


## Move away from p (never standing still in the open).
static func _evade(o: Dictionary, p: Vector3, spd: float, k: float) -> Array:
	var ax: float = o.pos.x - p.x
	var az: float = o.pos.z - p.z
	var al := JS.hypot(ax, az)
	if al < 0.01:
		return [0.0, 1.0, spd * k]
	var s: float = float(o.get("sdir", 1.0)) * 0.35
	return [(ax - az * s) / al, (az + ax * s) / al, spd * k]


# ----------------------------------------------------------------------- hold / cover
static func _hold(w, o: Dictionary, tgt: Dictionary, G: Dictionary, T: Dictionary, spd: float, dt: float) -> Array:
	var kh = Brains.king_hold(o, tgt) # a camp leader keeps to its hall (npc_brains.gd)
	if kh is Array:
		T.m = "hold"
		o.atk = maxf(float(o.atk), NpcAI.WINDUP + 0.05)
		return kh
	var gp: Vector3 = o.pos
	var tp: Vector3 = tgt.pos
	if String(T.m) != "hold":
		T.m = "hold"
		T.cv = null
		T.cj = null
		T.path = []
		T.hp = float(o.hp)
		_floater(w, o, MSG_COVER)
	o.press = false
	o.atk = maxf(float(o.atk), NpcAI.WINDUP + 0.05)
	if float(o.hp) < float(T.hp) - 0.5: # hit where it stands: find another spot
		T.cv = null
		T.cj = null
	T.hp = float(o.hp)
	var l := JS.hypot(tp.x - gp.x, tp.z - gp.z)
	# javelin throwers keep at throwing range and let projectiles.gd throw
	if int(o.get("jav", 0)) > 0 and load("res://scripts/sim/projectiles.gd").is_thrower(o):
		o.face = atan2(tp.x - gp.x, tp.z - gp.z)
		if l < JAV_KEEP.x:
			return _evade(o, tp, spd, 0.7)
		if l > JAV_KEEP.y and Nav.can_spend(w, int(l) * 2 + 4) and probe(w, gp, Vector3(tp.x, gp.y, tp.z)):
			return [(tp.x - gp.x) / l, (tp.z - gp.z) / l, spd * 0.7]
		var s: float = float(o.get("sdir", 1.0))
		return [-(tp.z - gp.z) / l * s, (tp.x - gp.x) / l * s, spd * 0.3]
	if T.cv == null:
		if not Nav.usable(G):
			return _evade(o, tp, spd, 0.5)
		if T.cj == null:
			var sr = Nav.search(w, G, gp.x, gp.z, COVER_CELLS, COVER_STEPS)
			if sr == null:
				return _evade(o, tp, spd, 0.5)
			T.cj = {"sr": sr, "i": 0, "best": -1, "bs": 1e9, "n": 0}
		if not _cover_step(w, G, T.cj, tp):
			return _evade(o, tp, spd, 0.5)
		var cj: Dictionary = T.cj
		var k: int = cj.best
		T.exp = k < 0
		if k < 0: # no cover: the reachable cell farthest from the target
			var far := -1.0
			for c in cj.sr.order:
				var dd := Nav.center(G, c).distance_to(Vector2(tp.x, tp.z))
				if dd > far:
					far = dd
					k = c
		T.cv = Nav.center(G, k)
		T.path = Nav.path_to(w, G, cj.sr, k, Vector2(gp.x, gp.z))
		T.ex_t = 0.0
		T.cj = null
	var path: Array = T.path
	while not path.is_empty() and Vector2(gp.x, gp.z).distance_to(path[0]) < 0.6:
		path.pop_front()
	if path.is_empty():
		o.face = atan2(tp.x - gp.x, tp.z - gp.z)
		if bool(T.exp):
			# exposed: keep moving (pace across the spot) and look for cover again now and then
			T.ex_t = float(T.ex_t) + dt
			if float(T.ex_t) > EXPOSED_RETRY:
				T.cv = null
			var s2: float = float(o.get("sdir", 1.0)) * (1.0 if fmod(float(o.get("wob", 0.0)) * 10.0 + float(T.ex_t), 1.0) < 0.5 else -1.0)
			return [-(tp.z - gp.z) / maxf(l, 0.01) * s2, (tp.x - gp.x) / maxf(l, 0.01) * s2, spd * 0.45]
		o.gd = (int(o.get("parts", 0)) & 1) == 0
		return [0.0, 0.0, 0.0]
	var v := Vector2(path[0].x - gp.x, path[0].y - gp.z).normalized()
	o.face = atan2(v.x, v.y)
	return [v.x, v.y, spd]


## Rays from the target to candidate cells (those with a blocker 1-2 cells toward the target). Incremental
## within the frame budget; true when finished (cj.best = chosen cell or -1).
static func _cover_step(w, G: Dictionary, cj: Dictionary, tp: Vector3) -> bool:
	var order: PackedInt32Array = cj.sr.order
	var t2 := Vector2(tp.x, tp.z)
	while int(cj.i) < order.size() and int(cj.n) < COVER_RAYS:
		var k: int = order[int(cj.i)]
		var c := Nav.center(G, k)
		var dt2 := c.distance_to(t2)
		var cost := int(dt2) + 4
		if not Nav.can_spend(w, cost):
			return false
		cj.i = int(cj.i) + 1
		if dt2 < 4.0:
			continue
		var u := (t2 - c) / dt2
		var a1 := Nav.idx_of(G, c.x + u.x * 1.0, c.y + u.y * 1.0)
		var a2 := Nav.idx_of(G, c.x + u.x * 2.0, c.y + u.y * 2.0)
		var a3 := Nav.idx_of(G, c.x + u.x * 3.0, c.y + u.y * 3.0)
		var hug := a1 >= 0 and not Nav.walkable(G, a1)
		if not (hug or (a2 >= 0 and not Nav.walkable(G, a2)) or (a3 >= 0 and not Nav.walkable(G, a3))):
			Nav.spend(w, 2)
			continue
		Nav.spend(w, cost)
		cj.n = int(cj.n) + 1
		if not Nav.ray_blocked(G, t2, c):
			continue
		var sc := float(cj.sr.steps.get(k, 0)) + (3.0 if hug else 0.0)
		if sc < float(cj.bs):
			cj.bs = sc
			cj.best = k
	return true


# ----------------------------------------------------------------------- archers (no siege)
static func _ranged(w, o: Dictionary, tgt: Dictionary, mx: float, mz: float, sp: float, dt: float, T: Dictionary) -> Array:
	var gp: Vector3 = o.pos
	var tp: Vector3 = tgt.pos
	var l := JS.hypot(tp.x - gp.x, tp.z - gp.z)
	if l > 40:
		T.rp = null
		return [mx, mz, sp]
	T.lt = float(T.lt) - dt
	if float(T.lt) <= 0 and Nav.can_spend(w, 40):
		T.lt = LOS_T
		Nav.spend(w, 30)
		T.los = NpcAI.los(w, gp + Vector3(0, 1.4, 0), tp + Vector3(0, 1.2, 0))
		T.nolos = 0 if bool(T.los) else int(T.nolos) + 1
	if bool(T.los):
		T.rp = null
		T.m = ""
		return [mx, mz, sp]
	if T.rp == null and int(T.nolos) >= LOS_LOST:
		var rr := clampf(l, 12.0, 22.0)
		var a0 := atan2(gp.x - tp.x, gp.z - tp.z)
		for k in [1, -1, 2, -2, 3, -3, 4, -4]:
			if not Nav.can_spend(w, 40):
				break
			Nav.spend(w, 35)
			var a: float = a0 + k * 0.4
			var px := tp.x + sin(a) * rr
			var pz := tp.z + cos(a) * rr
			var py := Terrain.ground(px, pz)
			if py < Nav.WATER or w.cols.blocked(px, pz, 0.6):
				continue
			if NpcAI.los(w, Vector3(px, py + 1.4, pz), tp + Vector3(0, 1.2, 0)):
				T.rp = Vector2(px, pz)
				T.m = "los"
				break
		T.nolos = 0
	if T.rp != null:
		var v := Vector2(T.rp.x - gp.x, T.rp.y - gp.z)
		if v.length() < 1.2:
			T.rp = null
			return [0.0, 0.0, 0.0]
		v = v.normalized()
		return [v.x, v.y, _spd(o)]
	return [mx, mz, sp]


# ======================================================================= camp sieges
static func _siege_of(w, o: Dictionary):
	if o.get("camp") == null:
		return null
	var CS = st(w).camps.get(int(o.camp))
	if CS == null or not bool(CS.on):
		return null
	return CS


static func siege(w, c: Dictionary) -> Dictionary:
	return st(w).camps.get(int(c.get("i", -1)), {})


static func _camps_tick(w) -> void:
	var S := st(w)
	var by := {}
	for o in w.ents:
		if o.get("camp") == null or o.gone or o.dead or o.tame or String(o.get("cap", "")) != "":
			continue
		var ci := int(o.camp)
		if not by.has(ci):
			by[ci] = []
		by[ci].append(o)
	for c in w.camps:
		var ci := int(c.get("i", -1))
		if not bool(c.get("pop", false)) or not by.has(ci):
			S.camps.erase(ci)
			continue
		if not S.camps.has(ci):
			S.camps[ci] = {"on": false, "slots": {}, "hp": {}, "snipe_t": -1e9, "seen": -1e9, "unr": false, "off": 0.0, "at": -1e9,
				"a": 0.0, "tp": Vector3.ZERO, "tid": "", "horns": 0}
		_camp_tick(w, c, S.camps[ci], by[ci])


static func _camp_tick(w, c: Dictionary, CS: Dictionary, members: Array) -> void:
	var cx := float(c.x)
	var cz := float(c.z)
	var R := float(c.get("R", 20.0))
	var ps: Array = []
	for q in w.plist():
		if q.alive:
			ps.append(q)
	# snipes: a member lost hp while no player stood near it
	var alert := false
	for m in members:
		var last := float(CS.hp.get(m.id, m.hp))
		if float(m.hp) < last - 0.5:
			var md := 1e9
			for q in ps:
				md = minf(md, JS.hypot(q.pos.x - m.pos.x, q.pos.z - m.pos.z))
			if md > SNIPE_D and md < 90:
				CS.snipe_t = float(w.T)
		CS.hp[m.id] = float(m.hp)
		if int(m.get("aws", 0)) >= 2 or float(m.angry) > 1.0:
			alert = true
	var q = null
	var qd := R + SIEGE_R
	for p in ps:
		var d := JS.hypot(p.pos.x - cx, p.pos.z - cz)
		if d < qd:
			qd = d
			q = p
	if q == null:
		if bool(CS.on) and float(w.T) - float(CS.seen) > SIEGE_END:
			_end(CS)
		return
	CS.seen = float(w.T)
	CS.tp = q.pos
	CS.tid = String(q.id)
	var outside := qd > R + 0.5
	# can the camp's melee reach it? (first melee member, else the hall)
	var from = null
	for m in members:
		if NpcAI.is_melee(m.kind) and not NpcAI.is_leader(m.kind):
			from = m.pos
			break
	if from == null:
		var hl = c.get("hall", {"x": cx, "z": cz})
		from = Vector3(float(hl.x), 0, float(hl.z))
	var G := Nav.camp_grid(w, c)
	var rc := Nav.reach(G, from.x, from.z, q.pos)
	if rc >= 0:
		CS.unr = rc == 0 or Reach.airborne(w, q) # flying over the camp: archers to the wall
	var sniped := float(w.T) - float(CS.snipe_t) < SNIPE_MEM
	Brains.sally(w, c, members, q, outside, sniped, ps.size()) # outnumbering melee open the gate and charge out
	var alarmed := float(c.get("alarm", 0.0)) > 0 or sniped or alert
	var want: bool = alarmed and (bool(CS.unr) or (sniped and outside))
	if want:
		CS.off = 0.0
		var a := atan2(q.pos.x - cx, q.pos.z - cz)
		if not bool(CS.on):
			_start(w, c, CS, members)
			_assign(w, c, CS, members, q.pos)
		elif float(w.T) - float(CS.at) > 3.0 or absf(JS.wrap_a(a - float(CS.a))) > 0.35:
			_assign(w, c, CS, members, q.pos)
	elif bool(CS.on):
		CS.off = float(CS.off) + SIEGE_T
		if float(CS.off) > SIEGE_END:
			_end(CS)


static func _start(w, c: Dictionary, CS: Dictionary, members: Array) -> void:
	CS.on = true
	var blower = null
	for m in members:
		if NpcAI.is_leader(m.kind) and NpcAI.can_horn(w, m):
			blower = m
			break
	if blower == null:
		for m in members:
			if NpcAI.can_horn(w, m): # whoever carries the camp's horn
				blower = m
				break
	if blower != null:
		NpcAI.blow_horn(w, blower)
		CS.horns = int(CS.horns) + 1
	load("res://scripts/sim/camps.gd").bmsg(w, float(c.x), float(c.z), MSG_DEPLOY)


static func _end(CS: Dictionary) -> void:
	CS.on = false
	CS.slots = {}
	CS.off = 0.0


## Slots facing the threat: shooters SLOT_BACK m inside the wall, shields SHIELD_BACK, shamans behind them.
## With the threat inside the ring the shooters stand 11 m from it on the camp side, where they can see it.
static func _assign(w, c: Dictionary, CS: Dictionary, members: Array, tp: Vector3) -> void:
	CS.at = float(w.T)
	var cx := float(c.x)
	var cz := float(c.z)
	var R := float(c.get("R", 20.0))
	var a := atan2(tp.x - cx, tp.z - cz)
	CS.a = a
	var inside := JS.hypot(tp.x - cx, tp.z - cz) < R - 1.0
	var Prj = load("res://scripts/sim/projectiles.gd")
	var shoot: Array = []
	var shields: Array = []
	var healers: Array = []
	for m in members:
		var r := NpcAI.role(m.kind)
		if m.get("perch") != null or bool(m.get("king", false)) or float(m.get("flee", 0.0)) > 0:
			continue
		if r == "arq" or (int(m.get("jav", 0)) > 0 and Prj.is_thrower(m)):
			shoot.append(m)
		elif r == "esc":
			shields.append(m)
		elif r == "cha":
			healers.append(m)
	var G := Nav.camp_grid(w, c)
	var slots := {}
	var lists := [[shoot, R - SLOT_BACK, 2.4, "arq"], [shields, R - SHIELD_BACK, 1.7, "esc"], [healers, R - SHIELD_BACK - 3.0, 3.0, "cha"]]
	for L in lists:
		var arr: Array = L[0]
		var rr: float = L[1]
		for k in arr.size():
			var off := float((k + 1) / 2) * (1.0 if k % 2 == 1 else -1.0)
			var p := Vector2.ZERO
			if inside:
				var b := atan2(cx - tp.x, cz - tp.z) + off * 0.3
				var dist := 11.0 if L[3] == "arq" else (6.0 if L[3] == "esc" else 14.0)
				p = Vector2(tp.x + sin(b) * dist, tp.z + cos(b) * dist)
			else:
				var b2 := a + off * float(L[2]) / maxf(rr, 4.0)
				p = Vector2(cx + sin(b2) * rr, cz + cos(b2) * rr)
			if Nav.usable(G):
				var kk := Nav.near_walk(G, p.x, p.y, 3)
				if kk >= 0:
					p = Nav.center(G, kk)
			slots[arr[k].id] = {"x": p.x, "z": p.y, "k": L[3]}
	CS.slots = slots


static func _slot(w, o: Dictionary, tgt, CS: Dictionary, sl: Dictionary, mx: float, mz: float, sp: float, dt: float) -> Array:
	var T := _t(o)
	T.m = "slot"
	var gp: Vector3 = o.pos
	var tp: Vector3 = tgt.pos if tgt != null and tgt is Dictionary and tgt.has("pos") else CS.tp
	var v := Vector2(float(sl.x) - gp.x, float(sl.z) - gp.z)
	var k := String(sl.k)
	o.press = false
	if k != "cha":
		o.atk = maxf(float(o.atk), 0.3) # its own AI does not shoot / swing from here; this does
	_stuck_track(o, T, 1.0, v.length() > 1.0, dt)
	if v.length() > 1.0:
		var u := v.normalized()
		if int(T.stuck) >= 2:
			return _sidestep(o, T, u.x, u.y, _spd(o), dt)
		o.face = atan2(u.x, u.y)
		return [u.x, u.y, _spd(o)]
	o.face = atan2(tp.x - gp.x, tp.z - gp.z)
	if k == "esc":
		o.gd = (int(o.get("parts", 0)) & 1) == 0
		return [0.0, 0.0, 0.0]
	if k == "cha":
		return [0.0, 0.0, 0.0]
	o.aim = true
	T.fire = float(T.fire) - dt
	var d := JS.hypot(tp.x - gp.x, tp.z - gp.z)
	if float(T.fire) <= 0 and d < LOB_RANGE and Nav.can_spend(w, 40):
		T.fire = float(Ref.mob(o.kind).get("cd", 2.0))
		Nav.spend(w, 30)
		o.sw = 1.0
		var clear := d < DIRECT_RANGE and NpcAI.los(w, gp + Vector3(0, 1.3, 0), tp + Vector3(0, 1.1, 0))
		if NpcAI.role(o.kind) == "arq":
			if clear:
				load("res://scripts/sim/camps.gd").gob_shoot(w, o, {"pos": tp}, "arw")
			else:
				lob_arrow(w, o, tp)
		else:
			lob_javelin(w, o, tp)
	return [0.0, 0.0, 0.0]


## A high arrow over the wall (camps.gd arrows: gravity 6, life 3 s, blocked below 3.3 m on colliders).
static func lob_arrow(w, o: Dictionary, tp: Vector3) -> Dictionary:
	var Camps = load("res://scripts/sim/camps.gd")
	var sc := float(o.get("sc", 1.0))
	var from := Vector3(o.pos.x, o.pos.y + 1.25 * (sc if sc > 0 else 1.0), o.pos.z)
	var to := Vector3(tp.x, tp.y + 1.0, tp.z)
	var d := JS.hypot(to.x - from.x, to.z - from.z)
	var vh := maxf(11.0, d / 2.6)
	var tt := maxf(d / vh, 0.3)
	var vel := Vector3((to.x - from.x) / tt, (to.y - from.y + 3.0 * tt * tt) / tt, (to.z - from.z) / tt)
	var ar := {"pos": Camps.r3(from), "vel": Camps.r3(vel), "dmg": JS.js_round(float(o.dm)), "t": 0.0}
	Camps.arrows(w).append(ar)
	return ar


## A high javelin (projectiles.gd flight, gravity G) at speed JAV_SPD: the steep of the two arcs.
static func lob_javelin(w, o: Dictionary, tp: Vector3) -> Dictionary:
	var Prj = load("res://scripts/sim/projectiles.gd")
	var sc := float(o.get("sc", 1.0))
	var from: Vector3 = o.pos + Vector3(0, 1.5 * (sc if sc > 0 else 1.0), 0)
	var to := tp + Vector3(0, 1.1, 0)
	var hd := Vector2(to.x - from.x, to.z - from.z)
	var dist := maxf(hd.length(), 0.1)
	var v: float = Prj.JAV_SPD
	var g: float = Prj.G
	var root := v * v * v * v - g * (g * dist * dist + 2.0 * (to.y - from.y) * v * v)
	if root < 0:
		return Prj.npc_throw(w, o, to)
	var el := atan((v * v + sqrt(root)) / (g * dist))
	var hn := hd / dist
	var vel := Vector3(hn.x * cos(el), sin(el), hn.y * cos(el)) * v
	o.jav = int(o.get("jav", Prj.JAV_N)) - 1
	o.jav_cd = Prj.JAV_CD
	var dmg := float(Ref.mob(String(o.kind)).get("dmg", 10)) * 1.5
	return Prj.spawn(w, {"id": Prj._new_id(w), "item": "jabalina", "pos": from, "vel": vel, "dmg": dmg, "spin": 0.0, "stick": 0.9,
		"own": "npc", "ent": String(o.id)})


# ======================================================================= dungeons
## dungeon_sim.gd hook: the flow toward the target is empty (unreachable). Back off to the nearest floor cell
## (within 6 steps) the target cannot see; ZERO when already hidden or nothing found. Cached 1.5 s per creature.
static func dungeon_cover(w, D: Dictionary, R: Dictionary, o: Dictionary, tp: Vector3) -> Vector2:
	var Dg = load("res://scripts/world/dungeons.gd")
	var DS = load("res://scripts/sim/dungeon_sim.gd")
	var gp: Vector3 = o.pos
	var t2 := Vector2(tp.x, tp.z)
	var c = o.get("tq_dc")
	if c == null or float(w.T) - float(c.t) > 1.5:
		c = {"t": float(w.T), "to": null}
		o.tq_dc = c
		if not Dg.los(D, Vector2(gp.x, gp.z), t2) or not Nav.can_spend(w, 200):
			return Vector2.ZERO
		Nav.spend(w, 200)
		var mc: Vector2i = Dg.cell_of(D, gp.x, gp.z)
		var fl: Dictionary = Dg.flood(D, mc, false)
		var best = null
		var bd := 7
		var n := 0
		for key in fl:
			var dd := int(fl[key])
			if dd <= 0 or dd >= bd:
				continue
			n += 1
			if n > 60:
				break
			var cc: Vector2 = Dg.cell_center(D, int(key) % Dg.N, int(key) / Dg.N)
			if not Dg.los(D, cc, t2):
				bd = dd
				best = cc
		c.to = best
	if c.to == null:
		return Vector2.ZERO
	var to: Vector2 = c.to
	if Vector2(gp.x, gp.z).distance_to(to) < 0.5:
		return Vector2.ZERO
	var st2: Vector2 = DS._step_to(D, R, gp, Vector3(to.x, 0, to.y))
	if st2 == Vector2.ZERO:
		st2 = (to - Vector2(gp.x, gp.z)).normalized()
	return st2
