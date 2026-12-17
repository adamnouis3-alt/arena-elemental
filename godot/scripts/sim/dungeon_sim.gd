## Mazmorras en juego (petición del usuario, no están en la referencia): estado, entradas/salidas, criaturas y
## jefe, trampas, cofres, llave y puerta, más el Tablón de encargos, los mapas del tesoro y los altares.
## Las plantas salen de scripts/world/dungeons.gd (deterministas: todos los pares ven la misma mazmorra).
##
## Estado del mundo (se guarda; en cooperativo manda el anfitrión): por mazmorra {key, door, boss, ch:[cofres
## abiertos]}. El anfitrión lo difunde ({t:"dng", a:"st"}) al cambiar y cada NET_EVERY s; un invitado que usa la
## llave/puerta/cofre manda {t:"dng", a:"use"} y el anfitrión lo aplica. Estado del jugador (se guarda siempre):
## mazmorras descubiertas, encargo del tablón, mapas del tesoro, enfriamiento de los altares.
## Criaturas: las crea el anfitrión (Mobs.mk_mob, id "dg<i>_<n>", jefe "dg<i>_b") cuando hay alguien dentro o en
## la puerta, con o.dg = índice; mobs.gd update_mobs las salta y las mueve tick() (persecución con línea de
## visión y campo de distancias por celdas, golpes con Combat.hit_target). Las muertas no vuelven en la sesión;
## el jefe muerto no vuelve nunca (S.boss). Trampas: cada par aplica las suyas a su jugador local.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Dg := preload("res://scripts/world/dungeons.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")

const ENTER_R := 1.25 # radio del disparador de la puerta (entrar andando)
const USE_R := 2.3
const ACTIVE_NEAR := 32.0 # criaturas despiertas si alguien está dentro o a esta distancia de la puerta
const SLEEP_AFTER := 25.0
const AGGRO := 13.0
const BOSS_AGGRO := 18.0
const BOSS_SCALE := 1.3
const NET_EVERY := 2.0
const SPIKE_PERIOD := 3.0
const SPIKE_UP := 1.1
const ROCK_DELAY := 0.9
const PLATE_REARM := 6.0
const ALTAR_CD := 300.0
const ALTARS := [
	{"k": "vida", "n": "Altar de la Vida", "c": "#ff5a6a", "d": "La piedra late: te curas y regeneras vida un rato"},
	{"k": "mana", "n": "Altar del Arcano", "c": "#5aa0ff", "d": "El maná te inunda y fluye el doble de rápido"},
	{"k": "viento", "n": "Altar del Viento", "c": "#bdf5e6", "d": "Una brisa te empuja: corres más rápido un rato"},
]
const MAP_SPOTS := 12
const CHEST_LOOT := [["moneda", 12, 30], ["pocion", 1, 2], ["cristal", 1, 3], ["oro", 1, 2], ["elixir", 1, 1], ["hierro", 2, 4], ["seda", 1, 3], ["granpocion", 1, 1]]


# ---------------- estado ----------------
static func _meta(w, k: String, def):
	if not w.has_meta(k):
		w.set_meta(k, def)
	return w.get_meta(k)


## Estado del mundo de la mazmorra i: {key, door, boss, ch: {idx: true}}.
static func st(w, i: int) -> Dictionary:
	var all: Dictionary = _meta(w, "dng_state", {})
	if not all.has(i):
		all[i] = {"key": false, "door": false, "boss": false, "ch": {}}
	return all[i]


## Estado del jugador local: descubiertas, encargo, mapas, altares.
static func pst(w) -> Dictionary:
	return _meta(w, "dng_p", {"found": {}, "bq": 0, "map": -1, "dug": {}, "alt": {}, "buff": {}})


## Estado de ejecución (no se guarda): criaturas vivas, muertas, trampas, rocas, flujo.
static func rt(w, i: int) -> Dictionary:
	var all: Dictionary = _meta(w, "dng_rt", {})
	if not all.has(i):
		all[i] = {"live": {}, "dead": {}, "idle": 0.0, "awake": false, "plates": {}, "rocks": [], "spk": 0.0, "flow": {}, "flow_t": 0.0, "adds": false}
	return all[i]


static func _changed(w) -> void:
	w.set_meta("dng_dirty", true)


static func done(w, i: int) -> bool:
	return bool(st(w, i).boss)


static func found(w, i: int) -> bool:
	return pst(w).found.has(i)


# ---------------- tick ----------------
static func tick(w, dt: float) -> void:
	var L: Array = Dg.list(w)
	if L.is_empty():
		_extras(w, dt)
		return
	var host := Coop.auth(w)
	var P = w.P
	for D in L:
		var i: int = D.i
		var S := st(w, i)
		D.open = bool(S.door)
		var R := rt(w, i)
		var de := JS.hypot(P.pos.x - float(D.ex), P.pos.z - float(D.ez))
		if not found(w, i) and de < 30.0 and P.dead <= 0:
			pst(w).found[i] = true
			w.msg("Has descubierto: %s · nivel recomendado %d" % [D.n, int(D.lvl)])
		# entrar andando por la puerta
		if P.dead <= 0 and not w.ui_open and String(P.cap) == "":
			var tp := Vector2(float(D.ex), float(D.ez)) + Dg.front(D) * 0.5
			if JS.hypot(P.pos.x - tp.x, P.pos.z - tp.y) < ENTER_R and absf(P.pos.y - float(D.ey)) < 3.0 and float(w.get_meta("dng_tp_cd", 0.0)) <= 0.0:
				enter(w, D)
		if host:
			_host(w, D, S, R, dt)
		_traps(w, D, R, dt)
	w.set_meta("dng_tp_cd", maxf(0.0, float(w.get_meta("dng_tp_cd", 0.0)) - dt))
	if not host:
		_client_looks(w)
	_extras(w, dt)
	_net_tick(w, dt)


static func enter(w, D: Dictionary) -> void:
	var P = w.P
	if P.mount != null:
		load("res://scripts/sim/pets.gd").dismount(w)
	var s: Dictionary = D.spawn
	P.pos = Vector3(float(s.x), Dg.floor_y(D, float(s.x), float(s.z)) + 0.05, float(s.z))
	P.vel = Vector3.ZERO
	P.fly = false
	P.yaw = float(s.yaw)
	P.face = P.yaw
	P.vis_rot = P.yaw
	w.set_meta("dng_tp_cd", 1.0)
	pst(w).found[int(D.i)] = true
	w.fx({"k": "burst", "p": P.pos + Vector3(0, 1, 0), "c": "#6a5a48"})
	var S := st(w, int(D.i))
	load("res://scripts/audio/sfx.gd").play(w, "door", P.pos + Vector3(0, 1, 0), {"pitch": 0.8}) # scripts/audio/sfx.gd
	w.msg("Entras en la %s%s" % [D.n, " · ya derrotaste a su guardián" if S.boss else " · busca la llave de la puerta sellada"])


static func leave(w, D: Dictionary) -> void:
	var P = w.P
	var p := Dg.outside_spot(D)
	P.pos = Vector3(p.x, w.ground_at(p.x, p.z, p.y + 2.0) + 0.05, p.z)
	P.vel = Vector3.ZERO
	P.yaw = float(D.rot)
	P.face = P.yaw
	P.vis_rot = P.yaw
	w.set_meta("dng_tp_cd", 1.0)
	w.fx({"k": "burst", "p": P.pos + Vector3(0, 1, 0), "c": "#c8b89a"})
	load("res://scripts/audio/sfx.gd").play(w, "door", P.pos + Vector3(0, 1, 0), {"pitch": 0.9}) # scripts/audio/sfx.gd
	w.msg("Vuelves a la superficie")


## Jugadores (local y remotos) dentro de la mazmorra D.
static func _players_in(w, D: Dictionary) -> Array:
	var out: Array = []
	for q in w.plist():
		if q.alive and Dg.inside(D, q.pos):
			out.append(q)
	return out


# ---------------- criaturas (anfitrión) ----------------
static func mob_id(D: Dictionary, mi: int) -> String:
	return "dg%d_%d" % [int(D.i), mi]


static func boss_id(D: Dictionary) -> String:
	return "dg%d_b" % int(D.i)


static func spawn_spider_queen(w, x: float, z: float) -> Dictionary:
	var theme := Dg.SPIDER_THEME
	# El sufijo distingue las invocaciones sin perder el nombre y la escala en cooperativo.
	var id := "dg%d_b_%s" % [Dg.THEMES.find(theme), w.uid()]
	return _spawn_boss(w, Dg.boss_spec(theme), x, z, id)


static func _spawn_boss(w, B: Dictionary, x: float, z: float, id: String) -> Dictionary:
	var Mobs = load("res://scripts/sim/mobs.gd")
	var o: Dictionary = Mobs.mk_mob(w, String(B.kind), x, z, id, {"lvl": int(B.lvl), "rar": int(B.rar)})
	var hp := float(B.get("hp",520.0 + float(B.lvl) * 70.0))
	o.hp = hp
	o.max = hp
	o.dm = float(o.dm) * 1.15
	o.xpv = 300 + int(B.lvl) * 30
	o.dboss = true
	o.vscale = float(o.vscale) * BOSS_SCALE
	o.r = float(o.r) * BOSS_SCALE
	o.cy = float(o.cy) * BOSS_SCALE
	return o


static func _host(w, D: Dictionary, S: Dictionary, R: Dictionary, dt: float) -> void:
	var inside := _players_in(w, D)
	var near := not inside.is_empty()
	if not near:
		for q in w.plist():
			if JS.hypot(q.pos.x - float(D.ex), q.pos.z - float(D.ez)) < ACTIVE_NEAR:
				near = true
	if near and not w.P.adm.noai:
		R.idle = 0.0
		if not R.awake:
			R.awake = true
			_spawn_all(w, D, S, R)
	else:
		R.idle = float(R.idle) + dt
		if R.awake and float(R.idle) > SLEEP_AFTER:
			R.awake = false
			for k in R.live.keys():
				var o: Dictionary = R.live[k]
				if not o.gone:
					load("res://scripts/sim/mobs.gd").remove_ent(w, o)
			R.live.clear()
	# muertes
	for k in R.live.keys():
		var o: Dictionary = R.live[k]
		if not o.gone and not o.dead:
			continue
		R.live.erase(k)
		if float(o.hp) > 0.0:
			continue # retirado (lejos / co-op), vuelve al despertar
		R.dead[k] = true
		if String(k) == "b" and not S.boss:
			_boss_down(w, D, S, o)
	if not R.awake or inside.is_empty():
		for k in R.live:
			var o: Dictionary = R.live[k]
			o.mv = 0.0
			o.vx = 0.0
			o.vz = 0.0
		return
	R.flow_t = float(R.flow_t) - dt
	if float(R.flow_t) <= 0.0:
		R.flow_t = 0.4
		R.flow = {}
	for k in R.live.keys():
		var o: Dictionary = R.live[k]
		if w.P.adm.noai: # consola de administración: criaturas quietas, como en mobs.gd
			o.vx = 0.0
			o.vz = 0.0
			continue
		_ai(w, D, R, o, inside, dt)


static func _spawn_all(w, D: Dictionary, S: Dictionary, R: Dictionary) -> void:
	var Mobs = load("res://scripts/sim/mobs.gd")
	for mi in D.mobs.size():
		var k := str(mi)
		if R.dead.has(k) or R.live.has(k):
			continue
		var m: Dictionary = D.mobs[mi]
		if int(m.room) == 1 and S.boss:
			continue
		var o: Dictionary = Mobs.mk_mob(w, String(m.kind), float(m.x), float(m.z), mob_id(D, mi), {"lvl": int(m.lvl), "rar": int(m.rar)})
		_setup_ent(w, D, o, mi)
		R.live[k] = o
	if D.has("boss") and not S.boss and not R.live.has("b"):
		var B: Dictionary = D.boss
		var o := _spawn_boss(w, B, float(B.x), float(B.z), boss_id(D))
		_setup_ent(w, D, o, -1)
		o.slam = 4.0
		R.live["b"] = o


static func _setup_ent(w, D: Dictionary, o: Dictionary, mi: int) -> void:
	o.dg = int(D.i)
	o.dgm = mi
	o.home = {"x": o.pos.x, "z": o.pos.z}
	o.pos.y = Dg.floor_y(D, o.pos.x, o.pos.z) + (0.9 if o.kind == "espectro" else 0.0)
	o.atk = 1.0 + float(o.atk)
	o.pose_t = 0.0


## Distancias por celdas hasta la celda del objetivo (caché 0,4 s).
static func _flow(D: Dictionary, R: Dictionary, tc: Vector2i) -> Dictionary:
	var key := Dg.idx(tc.x, tc.y)
	if not R.flow.has(key):
		R.flow[key] = Dg.flood(D, tc, false)
	return R.flow[key]


static func _ai(w, D: Dictionary, R: Dictionary, o: Dictionary, inside: Array, dt: float) -> void:
	if o.gone or o.dead:
		return
	var Combat = load("res://scripts/sim/combat.gd")
	Combat.status_tick(w, o, dt)
	if o.gone:
		return
	var def: Dictionary = Ref.mob(o.kind)
	o.atk = float(o.atk) - dt
	o.flash = maxf(0.0, float(o.flash) - dt)
	o.slow = maxf(0.0, float(o.slow) - dt)
	o.bar_t = float(o.bar_t) - dt
	o.angry = maxf(0.0, float(o.angry) - dt)
	if float(o.get("pose_t", 0.0)) > 0.0:
		o.pose_t = maxf(0.0, float(o.pose_t) - dt)
		if float(o.pose_t) <= 0.0:
			o.pose = 0
	var gp: Vector3 = o.pos
	var boss: bool = o.get("dboss", false)
	var DuelAI = load("res://scripts/sim/duel_ai.gd")
	var duelist: bool = DuelAI.owns(o) # caballero espectral, orcos: duel like Oathless (duel_ai.gd)
	o.stun = maxf(0.0, float(o.get("stun", 0.0)) - dt)
	var reeling: bool = float(o.stun) > 0
	# objetivo: el jugador más cercano que ve (o cualquiera si está enfadado)
	var tgt = null
	var td := 1e9
	for q in inside:
		var d := JS.hypot(q.pos.x - gp.x, q.pos.z - gp.z)
		var rng := BOSS_AGGRO if boss else AGGRO
		if d < td and ((d < rng and Dg.los(D, Vector2(gp.x, gp.z), Vector2(q.pos.x, q.pos.z))) or (float(o.angry) > 0.0 and d < 40.0)):
			td = d
			tgt = q
	var mx := 0.0
	var mz := 0.0
	var sp := 0.0
	if tgt != null:
		o.angry = maxf(float(o.angry), 4.0)
		var dx: float = tgt.pos.x - gp.x
		var dz: float = tgt.pos.z - gp.z
		var l := maxf(0.001, JS.hypot(dx, dz))
		o.face = atan2(dx, dz)
		var reach: float = float(o.r) + 1.3
		var seen_los: bool = Dg.los(D, Vector2(gp.x, gp.z), Vector2(tgt.pos.x, tgt.pos.z))
		if reeling:
			pass # staggered: only the knockback moves it
		elif duelist and seen_los and l < 14.0:
			var fr: Array = DuelAI.fight(w, o, tgt, dt)
			mx = fr[0]
			mz = fr[1]
			sp = fr[2]
			o.af = DuelAI.af_bits(o)
		elif l > reach - 0.3:
			sp = float(def.spd) * (1.3 if boss and float(o.hp) < float(o.max) * 0.25 else 1.0)
			if Dg.los(D, Vector2(gp.x, gp.z), Vector2(tgt.pos.x, tgt.pos.z)) and absf(tgt.pos.y - gp.y) < 2.4:
				mx = dx / l
				mz = dz / l
			else:
				var stp := _step_to(D, R, gp, tgt.pos)
				if stp == Vector2.ZERO: # unreachable from here: back out of its sight (tactics.gd)
					stp = load("res://scripts/sim/tactics.gd").dungeon_cover(w, D, R, o, tgt.pos)
					if stp == Vector2.ZERO:
						sp = 0.0
				mx = stp.x
				mz = stp.y
		if not duelist and not reeling and l < reach and float(o.atk) <= 0.0 and absf(tgt.pos.y - (gp.y - (0.9 if o.kind == "espectro" else 0.0))) < 2.4:
			o.atk = float(def.cd)
			o.pose = 1
			o.pose_t = 0.4
			o.sw = 0.3
			Combat.hit_target(w, tgt, float(o.dm) if float(o.dm) > 0 else float(def.dmg), dx / l, dz / l, "", o)
			o.kx = float(o.kx) - dx / l * 1.5
			o.kz = float(o.kz) - dz / l * 1.5
		if boss and not reeling:
			_boss_moves(w, D, R, o, inside, dt)
	else:
		if duelist:
			DuelAI.idle(o, dt)
			o.af = 0
		var hx: float = float(o.home.x) - gp.x
		var hz: float = float(o.home.z) - gp.z
		var hd := JS.hypot(hx, hz)
		if hd > 1.5:
			sp = float(def.spd) * 0.4
			if Dg.los(D, Vector2(gp.x, gp.z), Vector2(float(o.home.x), float(o.home.z))):
				mx = hx / hd
				mz = hz / hd
			else:
				var stp := _step_to(D, R, gp, Vector3(float(o.home.x), 0, float(o.home.z)))
				mx = stp.x
				mz = stp.y
	if float(o.slow) > 0:
		sp *= 0.45
	var k := minf(1.0, dt * 6.0)
	o.vx = JS.lerp_js(float(o.vx), mx * sp, k)
	o.vz = JS.lerp_js(float(o.vz), mz * sp, k)
	gp.x += (float(o.vx) + float(o.kx)) * dt
	gp.z += (float(o.vz) + float(o.kz)) * dt
	var kd := exp(-4.0 * dt)
	o.kx = float(o.kx) * kd
	o.kz = float(o.kz) * kd
	# separarse de las otras criaturas de la mazmorra
	for q in R.live.values():
		if q == o or q.gone:
			continue
		var sx: float = gp.x - q.pos.x
		var sz: float = gp.z - q.pos.z
		var sd := JS.hypot(sx, sz)
		var mm: float = (float(o.r) + float(q.r)) * 0.6
		if sd < mm and sd > 0.001:
			gp.x += sx / sd * (mm - sd) * 0.5
			gp.z += sz / sd * (mm - sd) * 0.5
	var p2 := Dg.push(D, gp.x, gp.z, float(o.r) * 0.7)
	gp.x = p2.x
	gp.z = p2.y
	var fy := Dg.floor_y(D, gp.x, gp.z)
	if o.kind == "espectro":
		gp.y = JS.lerp_js(gp.y, fy + 0.9 + sin(w.T * 2.0 + float(o.wob)) * 0.25, minf(1.0, dt * 4.0))
	else:
		gp.y = fy
	o.pos = gp
	o.mv = JS.hypot(float(o.vx), float(o.vz))
	if tgt != null:
		o.rot_y = float(o.rot_y) + JS.wrap_a(float(o.face) - float(o.rot_y)) * minf(1.0, dt * 8.0)
	elif float(o.mv) > 0.3:
		o.rot_y = float(o.rot_y) + JS.wrap_a(atan2(float(o.vx), float(o.vz)) - float(o.rot_y)) * minf(1.0, dt * 5.0)


## Dirección (x,z) hacia la celda vecina más cerca del destino (campo de distancias).
static func _step_to(D: Dictionary, R: Dictionary, from: Vector3, to: Vector3) -> Vector2:
	var tc := Dg.cell_of(D, to.x, to.z)
	if not Dg.is_floor(D, tc.x, tc.y):
		return Vector2.ZERO
	var fl := _flow(D, R, tc)
	var c := Dg.cell_of(D, from.x, from.z)
	var best := Vector2i(-1, -1)
	var bd: int = int(fl.get(Dg.idx(c.x, c.y), 9999)) if Dg.in_grid(c.x, c.y) else 9999
	for d in 4:
		if not Dg.passable(D, c.x, c.y, d):
			continue
		var n := Vector2i(c.x + Dg.DI[d], c.y + Dg.DJ[d])
		var v: int = int(fl.get(Dg.idx(n.x, n.y), 9999))
		if v < bd:
			bd = v
			best = n
	if best.x < 0:
		return Vector2.ZERO
	var cc := Dg.cell_center(D, best.x, best.y)
	var v2 := Vector2(cc.x - from.x, cc.y - from.z)
	return v2.normalized() if v2.length() > 0.01 else Vector2.ZERO


## Jefe: golpe en área con aviso (cada ~7 s) y, a media vida, llama a dos siervos.
static func _boss_moves(w, D: Dictionary, R: Dictionary, o: Dictionary, inside: Array, dt: float) -> void:
	var Combat = load("res://scripts/sim/combat.gd")
	o.slam = float(o.get("slam", 6.0)) - dt
	if float(o.get("slam_t", 0.0)) > 0.0:
		o.slam_t = float(o.slam_t) - dt
		o.vx = 0.0
		o.vz = 0.0
		if float(o.slam_t) <= 0.0:
			var c := Vector3(o.pos.x, o.pos.y + 0.4, o.pos.z)
			w.fx({"k": "burst", "p": c, "c": String(o.col)})
			w.fx({"k": "die", "p": c, "c": "#ffcc66"})
			w.fx({"k": "shake", "a": 0.5})
			for q in inside:
				var d := JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
				if d < 5.0 and load("res://scripts/sim/reach.gd").aoe_ok(o.pos, q): # ground slam: not someone high above
					Combat.hit_target(w, q, float(o.dm) * 1.6, (q.pos.x - o.pos.x) / maxf(d, 0.1) * 2.0, (q.pos.z - o.pos.z) / maxf(d, 0.1) * 2.0, "", o)
	elif float(o.slam) <= 0.0:
		o.slam = 6.5
		o.slam_t = 1.0
		w.msg("¡%s prepara un golpe devastador!" % boss_name(D))
	if not R.adds and float(o.hp) < float(o.max) * 0.5:
		R.adds = true
		var Mobs = load("res://scripts/sim/mobs.gd")
		w.msg("¡%s llama a sus siervos!" % boss_name(D))
		for sd in [-1.0, 1.0]:
			var kind: String = String(D.th.mobs[0][0])
			var x: float = o.pos.x + sd * 2.5
			var z: float = o.pos.z + 1.5
			var p := Dg.push(D, x, z, 0.8)
			var a: Dictionary = Mobs.mk_mob(w, kind, p.x, p.y, "dg%d_a%d" % [int(D.i), 1 if sd > 0 else 0], {"lvl": int(D.lvl), "rar": 1})
			_setup_ent(w, D, a, 900 + (1 if sd > 0 else 0))
			a.angry = 20.0
			R.live["a%d" % (1 if sd > 0 else 0)] = a


static func boss_name(D: Dictionary) -> String:
	return String(D.th.bn)


static func _boss_down(w, D: Dictionary, S: Dictionary, o: Dictionary) -> void:
	S.boss = true
	_changed(w)
	var Combat = load("res://scripts/sim/combat.gd")
	var c := Vector3(o.pos.x, o.pos.y + 1.0, o.pos.z)
	w.fx({"k": "win", "n": boss_name(D)})
	w.msg("¡Has derrotado a %s! La %s queda limpia." % [boss_name(D), D.n])
	var i := 0
	for _q in w.plist(): # el botín único, uno por jugador (como los trofeos de los jefes)
		Combat.drop_loot(w, String(D.th.drop), 1, c + Vector3(sin(i * 2.1) * 1.4, 0, cos(i * 2.1) * 1.4))
		i += 1
	Combat.drop_loot(w, "moneda", 40 + int(D.lvl) * 4, c + Vector3(-1.2, 0, 0.6))
	Combat.drop_loot(w, "granpocion", 1, c + Vector3(1.2, 0, -0.6))


## Nombre para la etiqueta (mob_overlay.gd) de un jefe de mazmorra, también si se invoca fuera.
static func ent_name(o: Dictionary) -> String:
	var id := String(o.get("id", ""))
	if not id.begins_with("dg") or id.get_slice("_", 1) != "b":
		return ""
	var tema := id.get_slice("_", 0).substr(2)
	if not tema.is_valid_int():
		return ""
	var i := int(tema)
	return String(Dg.THEMES[i].bn) if i >= 0 and i < Dg.THEMES.size() else ""


## Invitado: el jefe se ve más grande (el anfitrión lo escala; la instantánea de criaturas no lleva la escala).
static func _client_looks(w) -> void:
	for o in w.ents:
		if not o.get("dgl", false) and not ent_name(o).is_empty():
			o.dgl = true
			o.vscale = float(o.vscale) * BOSS_SCALE


# ---------------- trampas (jugador local) ----------------
static func spikes_up(w, T: Dictionary) -> bool:
	return fposmod(w.T + float(T.ph), SPIKE_PERIOD) < SPIKE_UP


static func _traps(w, D: Dictionary, R: Dictionary, dt: float) -> void:
	var P = w.P
	R.spk = maxf(0.0, float(R.spk) - dt)
	for k in R.plates.keys():
		R.plates[k] = float(R.plates[k]) - dt
		if float(R.plates[k]) <= -PLATE_REARM:
			R.plates.erase(k)
	for rk in R.rocks.duplicate():
		rk.t = float(rk.t) - dt
		if float(rk.t) <= 0.0:
			R.rocks.erase(rk)
			var c := Vector3(float(rk.x), float(rk.y) + 0.3, float(rk.z))
			w.fx({"k": "burst", "p": c, "c": "#9a968e"})
			w.fx({"k": "shake", "a": 0.25})
			load("res://scripts/audio/sfx.gd").play(w, "rock_fall", c) # scripts/audio/sfx.gd
			if P.dead <= 0 and Dg.inside(D, P.pos) and JS.hypot(P.pos.x - float(rk.x), P.pos.z - float(rk.z)) < 2.0:
				load("res://scripts/sim/player_sim.gd").damage_player(w, 22.0 + float(D.lvl) * 1.2, 0, 0)
				w.msg("¡Te cae una roca encima!")
	if P.dead > 0 or not Dg.inside(D, P.pos) or P.fly:
		return
	for ti in D.traps.size():
		var T: Dictionary = D.traps[ti]
		if absf(P.pos.x - float(T.x)) > Dg.C * 0.5 - 0.25 or absf(P.pos.z - float(T.z)) > Dg.C * 0.5 - 0.25 or P.pos.y - float(T.y) > 0.6:
			continue
		if String(T.k) == "pinchos":
			if spikes_up(w, T) and float(R.spk) <= 0.0:
				R.spk = 0.8
				load("res://scripts/sim/player_sim.gd").damage_player(w, 10.0 + float(D.lvl) * 0.8, 0, 0)
				w.msg("¡Pinchos!")
				load("res://scripts/audio/sfx.gd").play(w, "spikes", P.pos + Vector3(0, 0.4, 0)) # scripts/audio/sfx.gd
				w.fx({"k": "burst", "p": P.pos + Vector3(0, 0.4, 0), "c": "#c8302a"})
		elif JS.hypot(P.pos.x - float(T.x), P.pos.z - float(T.z)) < 1.1 and not R.plates.has(ti):
			R.plates[ti] = 0.0
			w.msg("¡Clic! Algo cruje en el techo…")
			load("res://scripts/audio/sfx.gd").play(w, "trap_click", P.pos) # scripts/audio/sfx.gd
			for k in 3:
				var a: float = k * TAU / 3.0 + w.T
				var x := float(T.x) + (sin(a) * 1.3 if k > 0 else 0.0)
				var z := float(T.z) + (cos(a) * 1.3 if k > 0 else 0.0)
				R.rocks.append({"x": x, "z": z, "y": Dg.floor_y(D, x, z), "t": ROCK_DELAY + k * 0.25, "t0": ROCK_DELAY + k * 0.25})


# ---------------- interacción ----------------
## Objetivo de E (interact.gd find_target): {k:"dng", o:{a, d, j, label}} o null.
static func find_target(w):
	var P = w.P
	if P.dead > 0:
		return null
	var p: Vector3 = P.pos
	for D in Dg.list(w):
		var i: int = D.i
		if Dg.inside(D, p):
			var S := st(w, i)
			if JS.hypot(p.x - float(D.exit.x), p.z - float(D.exit.z)) < USE_R:
				return _t("salir", i, -1, "Subir a la superficie")
			if D.has("key") and not S.key and JS.hypot(p.x - float(D.key.x), p.z - float(D.key.z)) < USE_R:
				return _t("llave", i, -1, "Coger la llave de hierro")
			if not S.door and JS.hypot(p.x - float(D.door.x), p.z - float(D.door.z)) < USE_R + 0.4:
				return _t("puerta", i, -1, "Abrir la puerta sellada" if S.key else "Puerta sellada · necesitas la llave")
			for j in D.chests.size():
				var c: Dictionary = D.chests[j]
				if S.ch.has(j) or JS.hypot(p.x - float(c.x), p.z - float(c.z)) > USE_R or absf(p.y - float(c.y)) > 2.0:
					continue
				if c.boss and not S.boss:
					return _t("cofre", i, j, "Cofre sellado · derrota a %s" % boss_name(D))
				return _t("cofre", i, j, "Abrir el cofre del guardián" if c.boss else "Abrir cofre")
			return null
		if JS.hypot(p.x - float(D.ex), p.z - float(D.ez)) < 4.2 and absf(p.y - float(D.ey)) < 3.5: # incluye el punto de llegada al salir
			return _t("entrar", i, -1, "Entrar: %s (nivel %d)" % [D.n, int(D.lvl)])
	var B := board(w)
	if not B.is_empty() and JS.hypot(p.x - float(B.x), p.z - float(B.z)) < 2.8 and absf(p.y - float(B.y)) < 3.0:
		return _t("tablon", -1, -1, "Leer el tablón de encargos")
	for ai in altars(w).size():
		var A: Dictionary = altars(w)[ai]
		if JS.hypot(p.x - float(A.x), p.z - float(A.z)) < 2.8:
			var cd: float = float(pst(w).alt.get(ai, 0.0))
			return _t("altar", -1, ai, "%s%s" % [A.n, (" · vuelve en %d s" % int(ceil(cd))) if cd > 0 else " · rezar"])
	var m: int = int(pst(w).map)
	if m >= 0:
		var M: Dictionary = map_spots(w)[m]
		if JS.hypot(p.x - float(M.x), p.z - float(M.z)) < 2.6:
			return _t("cavar", -1, m, "Cavar aquí (mapa del tesoro)")
	return null


static func _t(a: String, i: int, j: int, label: String) -> Dictionary:
	return {"k": "dng", "o": {"a": a, "d": i, "j": j, "label": label}}


static func use(w, o: Dictionary) -> void:
	var a := String(o.a)
	var D := Dg.by_id(w, int(o.d))
	match a:
		"entrar":
			enter(w, D)
		"salir":
			leave(w, D)
		"tablon":
			open_board(w)
		"altar":
			_pray(w, int(o.j))
		"cavar":
			_dig(w, int(o.j))
		"llave", "puerta", "cofre":
			if Coop.auth(w):
				apply_use(w, int(o.d), a, int(o.j), true)
			else:
				Coop.of(w).send({"t": "dng", "a": "use", "d": int(o.d), "o": a, "j": int(o.j)})


## Aplica (anfitrión / solo) el uso de la llave, la puerta o un cofre. local: lo hizo el jugador de este par.
static func apply_use(w, i: int, a: String, j: int, local: bool) -> void:
	var D := Dg.by_id(w, i)
	if D.is_empty():
		return
	var S := st(w, i)
	var Combat = load("res://scripts/sim/combat.gd")
	match a:
		"llave":
			if S.key:
				return
			S.key = true
			w.msg("¡Tienes la llave de hierro de la %s!" % D.n)
			w.fx({"k": "burst", "p": Vector3(float(D.key.x), float(D.key.y) + 1.2, float(D.key.z)), "c": "#ffd84a"})
			load("res://scripts/audio/sfx.gd").play(w, "key", Vector3(float(D.key.x), float(D.key.y) + 1.2, float(D.key.z))) # scripts/audio/sfx.gd
		"puerta":
			if S.door:
				return
			if not S.key:
				if local:
					w.msg("La puerta está sellada: la llave está en algún lugar de la mazmorra")
				return
			S.door = true
			D.open = true
			w.msg("La puerta sellada se abre con un chirrido…")
			load("res://scripts/audio/sfx.gd").play(w, "door", w.P.pos + Vector3(0, 1.2, 0)) # scripts/audio/sfx.gd
			w.fx({"k": "shake", "a": 0.2})
		"cofre":
			if j < 0 or j >= D.chests.size() or S.ch.has(j):
				return
			var c: Dictionary = D.chests[j]
			if c.boss and not S.boss:
				if local:
					w.msg("El cofre está sellado por la magia de %s" % boss_name(D))
				return
			S.ch[j] = true
			var p := Vector3(float(c.x), float(c.y) + 0.8, float(c.z))
			var rng := JS.mulberry(int(D.i) * 7907 + j * 131 + int(w.T * 1000.0))
			var n := 3 if c.boss else 2
			for k in n:
				var e: Array = CHEST_LOOT[int(rng.next() * CHEST_LOOT.size())]
				var cnt := int(e[1]) + int(rng.next() * (int(e[2]) - int(e[1]) + 1))
				Combat.drop_loot(w, String(e[0]), cnt, p + Vector3(sin(k * 2.2) * 1.0, 0, cos(k * 2.2) * 1.0))
			if c.boss or rng.next() < 0.45:
				Combat.drop_loot(w, "mapa_tesoro", 1, p + Vector3(0, 0, 0.9))
			if c.boss:
				Combat.drop_loot(w, "oro", 3, p + Vector3(-0.9, 0, 0))
			w.fx({"k": "burst", "p": p + Vector3(0, 0.4, 0), "c": "#ffd84a"})
			w.msg("¡Cofre abierto!")
			load("res://scripts/audio/sfx.gd").play(w, "chest_open", p) # scripts/audio/sfx.gd
			Combat.q_event(w, "chest")
	_changed(w)


# ---------------- red ----------------
static func pack(w) -> Dictionary:
	var out := {}
	for D in Dg.list(w):
		var S := st(w, int(D.i))
		out[str(D.i)] = [1 if S.key else 0, 1 if S.door else 0, 1 if S.boss else 0, S.ch.keys()]
	return out


static func unpack(w, s) -> void:
	if not (s is Dictionary):
		return
	for k in s:
		if not String(k).is_valid_int():
			continue
		var v = s[k]
		if not (v is Array) or v.size() < 4:
			continue
		var S := st(w, int(k))
		var was: bool = S.boss
		S.key = bool(v[0])
		S.door = bool(v[1])
		S.boss = bool(v[2])
		var ch := {}
		if v[3] is Array:
			for j in v[3]:
				ch[int(j)] = true
		S.ch = ch
		if S.boss and not was and not w.has_meta("dng_quiet"):
			var D := Dg.by_id(w, int(k))
			if not D.is_empty():
				w.msg("%s ha caído: la %s queda limpia" % [boss_name(D), D.n])


static func _net_tick(w, dt: float) -> void:
	var cn = Coop.of(w)
	if cn == null or cn.role() != "host":
		w.set_meta("dng_dirty", false)
		return
	var t: float = float(w.get_meta("dng_net_t", 0.0)) - dt
	if t <= 0.0 or bool(w.get_meta("dng_dirty", false)):
		t = NET_EVERY
		w.set_meta("dng_dirty", false)
		cn.bcast({"t": "dng", "a": "st", "s": pack(w)})
	w.set_meta("dng_net_t", t)


## Mensaje {t:"dng"} (coop.gd _on_msg). host: este par es el anfitrión.
static func on_net(w, m: Dictionary, _from: String, host: bool) -> void:
	match String(m.get("a", "")):
		"st":
			if not host:
				unpack(w, m.get("s"))
		"use":
			if host:
				apply_use(w, int(m.get("d", -1)), String(m.get("o", "")), int(m.get("j", -1)), false)


# ---------------- guardado ----------------
static func save_data(w, world_too: bool) -> Dictionary:
	var p := pst(w)
	var out := {"found": p.found.keys(), "bq": int(p.bq), "map": int(p.map), "dug": p.dug.keys()}
	if world_too:
		out.w = pack(w)
	return out


static func load_data(w, s) -> void:
	if not (s is Dictionary):
		return
	var p := pst(w)
	p.found = {}
	for i in s.get("found", []):
		p.found[int(i)] = true
	p.bq = maxi(0, int(s.get("bq", 0)))
	p.map = int(s.get("map", -1))
	p.dug = {}
	for i in s.get("dug", []):
		p.dug[int(i)] = true
	if s.has("w"):
		w.set_meta("dng_quiet", true)
		unpack(w, s.w)
		w.remove_meta("dng_quiet")


# ---------------- Tablón de encargos ----------------
## El tablón: a la salida del Salón de la Colina (o junto a la aldea si no hay pueblo). {x,y,z,rot} o {}.
static func board(w) -> Dictionary:
	if w.has_meta("dng_board"):
		return w.get_meta("dng_board")
	var B := {}
	if Dg.list(w).is_empty(): # sin mazmorras no hay tablón de encargos
		return B
	var M := Landmarks.town(w)
	if not M.is_empty():
		var mp := Landmarks.TOWN_FOOT_M + Vector2(6.5, 2.5) / float(M.s) # junto a la puerta
		var q := Landmarks.to_world(M, mp.x, mp.y)
		B = {"x": q.x, "z": q.y, "rot": float(M.rot)}
	elif w.village != null:
		B = {"x": float(w.village.x) + 7.5, "z": float(w.village.z) - 5.0, "rot": 0.0}
	if not B.is_empty():
		B.y = w.ground_at(float(B.x), float(B.z), 200.0)
		B.col = w.cols.add_col_h(float(B.x), float(B.z), 0.6, 2.6, float(B.y)) # notice board (collision.gd heights)
	w.set_meta("dng_board", B)
	return B


## Encargos en orden: descubrir 3 mazmorras, limpiar cada una (de menos a más nivel), y limpiarlas todas.
static func bounties(w) -> Array:
	var out: Array = [{"t": "Exploración de las profundidades", "d": "Descubre tres mazmorras (se marcan en la brújula con ⛫).", "type": "found", "n": 3,
		"xp": 150, "rew": {"pocion": 3, "moneda": 25}}]
	var L: Array = Dg.list(w).duplicate()
	L.sort_custom(func(a, b): return int(a.lvl) < int(b.lvl))
	for D in L:
		out.append({"t": "Encargo: %s" % boss_name(D), "d": "Adéntrate en la %s (nivel %d), encuentra la llave de la puerta sellada y acaba con %s." % [D.n, int(D.lvl), boss_name(D)],
			"type": "boss", "i": int(D.i), "n": 1, "xp": 250 + int(D.lvl) * 30, "rew": {"moneda": 40 + int(D.lvl) * 6, "oro": 2}})
	out.append({"t": "Señor de las mazmorras", "d": "Limpia todas las mazmorras del mundo.", "type": "all", "n": L.size(), "xp": 1200, "rew": {"granpocion": 3, "nucleo": 1}})
	return out


static func bounty_progress(w, Q: Dictionary) -> int:
	match String(Q.type):
		"found":
			return mini(int(Q.n), pst(w).found.size())
		"boss":
			return 1 if done(w, int(Q.i)) else 0
		"all":
			var n := 0
			for D in Dg.list(w):
				if done(w, int(D.i)):
					n += 1
			return n
	return 0


static func open_board(w) -> void:
	w.ui_open = true
	w.set_meta("ui", "quest")
	w.set_meta("quest_src", "tablon")


## Contenido de la ventana de misión (ui_root.gd) cuando se lee el tablón.
static func board_view(w) -> Dictionary:
	var BQ := bounties(w)
	var i: int = int(pst(w).bq)
	if i >= BQ.size():
		return {"who": "Tablón de encargos", "greet": "«No quedan encargos. Las mazmorras están en calma… por ahora.»", "t": "Sin encargos", "d": "Has completado todos los encargos del tablón.",
			"progress": "", "reward": "", "footer": "Encargos completados: %d" % BQ.size(), "can_turn_in": false}
	var Q: Dictionary = BQ[i]
	var n := bounty_progress(w, Q)
	var rew: Array = []
	for k in Q.rew:
		rew.append("%d %s" % [int(Q.rew[k]), Ref.item_name(k).to_lower()])
	return {"who": "Tablón de encargos", "greet": "«Se buscan aventureros valientes. Pago en oro contante y sonante.»" if n < int(Q.n) else "«¡Encargo cumplido! Arranca el aviso y cobra.»",
		"t": String(Q.t), "d": String(Q.d), "progress": "Progreso: %d/%d" % [n, int(Q.n)],
		"reward": "Recompensa: %d XP · %s" % [int(Q.xp), ", ".join(rew)], "footer": "Encargo %d de %d" % [i + 1, BQ.size()], "can_turn_in": n >= int(Q.n)}


static func board_turn_in(w) -> void:
	var BQ := bounties(w)
	var p := pst(w)
	var i: int = int(p.bq)
	if i >= BQ.size():
		return
	var Q: Dictionary = BQ[i]
	if bounty_progress(w, Q) < int(Q.n):
		return
	for k in Q.rew:
		w.P.inv[k] = int(w.P.inv.get(k, 0)) + int(Q.rew[k])
	load("res://scripts/sim/combat.gd").gain_xp(w, int(Q.xp))
	w.msg("Encargo cobrado: %d XP" % int(Q.xp))
	p.bq = i + 1


# ---------------- mapas del tesoro ----------------
## Puntos de tesoro enterrado (deterministas, sin w.rnd): tierra firme, lejos de los puntos de interés.
static func map_spots(w) -> Array:
	if w.has_meta("dng_maps"):
		return w.get_meta("dng_maps")
	var out: Array = []
	var rng := JS.mulberry(Dg.SEED ^ 0x5eed)
	var poi: Array = Landmarks.pois(w)
	for D in Dg.list(w):
		poi.append([float(D.ex), float(D.ez), 20.0, false])
	var t := 0
	while out.size() < MAP_SPOTS and t < 4000:
		t += 1
		var a: float = rng.next() * TAU
		var d: float = 60.0 + rng.next() * 220.0
		var x := sin(a) * d
		var z := cos(a) * d
		if absf(x) > Terrain.HALF - 30 or absf(z) > Terrain.HALF - 30:
			continue
		var h := Terrain.height(x, z)
		if h < 2.0 or h > 34.0 or Terrain.slope_at(x, z) > 0.45:
			continue
		var ok := true
		for q in poi:
			if JS.hypot(float(q[0]) - x, float(q[1]) - z) < float(q[2]) + 12.0:
				ok = false
				break
		for o in out:
			if JS.hypot(float(o.x) - x, float(o.z) - z) < 60.0:
				ok = false
		if ok:
			out.append({"x": x, "z": z})
	w.set_meta("dng_maps", out)
	return out


## Leer un mapa (inventory_ops.gd _apply): marca el siguiente tesoro sin desenterrar. Devuelve el mensaje.
static func read_map(w) -> String:
	var p := pst(w)
	var S := map_spots(w)
	if int(p.map) >= 0:
		w.P.inv.mapa_tesoro = int(w.P.inv.get("mapa_tesoro", 0)) + 1
		return "Ya sigues un mapa: busca la ✕ de la brújula"
	for k in S.size():
		if not p.dug.has(k):
			p.map = k
			var d := JS.hypot(float(S[k].x) - w.P.pos.x, float(S[k].z) - w.P.pos.z)
			return "El mapa señala un tesoro enterrado a %d m (✕ en la brújula)" % int(d)
	return "El mapa está en blanco: ya no quedan tesoros por desenterrar"


static func _dig(w, k: int) -> void:
	var p := pst(w)
	if int(p.map) != k:
		return
	p.map = -1
	p.dug[k] = true
	var P = w.P
	var rng := JS.mulberry(Dg.SEED + k * 977)
	var got: Array = []
	for e in [["moneda", 30, 70], ["oro", 2, 4], ["cristal", 2, 4], ["granpocion", 1, 1]]:
		var n := int(e[1]) + int(rng.next() * (int(e[2]) - int(e[1]) + 1))
		P.inv[e[0]] = int(P.inv.get(e[0], 0)) + n
		got.append("%d %s" % [n, Ref.item_name(e[0]).to_lower()])
	load("res://scripts/sim/combat.gd").gain_xp(w, 120)
	w.fx({"k": "burst", "p": P.pos + Vector3(0, 0.3, 0), "c": "#ffd84a"})
	w.fx({"k": "burst", "p": P.pos + Vector3(0, 0.2, 0), "c": "#6a5a48"})
	w.msg("¡Tesoro desenterrado! " + ", ".join(got))


# ---------------- altares ----------------
## Tres altares deterministas en claros de la pradera (sin w.rnd).
static func altars(w) -> Array:
	if w.has_meta("dng_altars"):
		return w.get_meta("dng_altars")
	var out: Array = []
	var rng := JS.mulberry(Dg.SEED ^ 0xa17a)
	var poi: Array = Landmarks.pois(w)
	for D in Dg.list(w):
		poi.append([float(D.ex), float(D.ez), 20.0, false])
	var t := 0
	while out.size() < ALTARS.size() and t < 4000:
		t += 1
		var a: float = rng.next() * TAU
		var d: float = 45.0 + rng.next() * 150.0
		var x := sin(a) * d
		var z := cos(a) * d
		var h := Terrain.height(x, z)
		if h < 2.0 or h > 28.0 or Terrain.slope_at(x, z) > 0.3:
			continue
		var ok := true
		for q in poi:
			if JS.hypot(float(q[0]) - x, float(q[1]) - z) < float(q[2]) + 10.0:
				ok = false
				break
		for o in out:
			if JS.hypot(float(o.x) - x, float(o.z) - z) < 90.0:
				ok = false
		if not ok:
			continue
		var A: Dictionary = ALTARS[out.size()].duplicate()
		A.x = x
		A.z = z
		A.y = Terrain.ground(x, z)
		w.cols.add_col_h(x, z, 0.9, 2.0)
		out.append(A)
	w.set_meta("dng_altars", out)
	return out


static func _pray(w, ai: int) -> void:
	var p := pst(w)
	if float(p.alt.get(ai, 0.0)) > 0.0:
		w.msg("El altar aún no ha recuperado su poder")
		return
	var A: Dictionary = altars(w)[ai]
	var P = w.P
	p.alt[ai] = ALTAR_CD
	match String(A.k):
		"vida":
			P.hp = P.mhp()
			p.buff["vida"] = 60.0
		"mana":
			P.mp = P.mmp()
			P.elix_t = maxf(float(P.elix_t), 60.0)
		"viento":
			p.buff["viento"] = 90.0
	w.fx({"k": "burst", "p": Vector3(float(A.x), float(A.y) + 1.5, float(A.z)), "c": String(A.c)})
	w.msg("%s: %s" % [A.n, A.d])


## Velocidad extra del Altar del Viento (player_state.gd spd_mul).
static func speed_mul(w) -> float:
	return 1.3 if float(pst(w).buff.get("viento", 0.0)) > 0.0 else 1.0


static func _extras(w, dt: float) -> void:
	var p := pst(w)
	for k in p.alt.keys():
		p.alt[k] = float(p.alt[k]) - dt
		if float(p.alt[k]) <= 0.0:
			p.alt.erase(k)
	for k in p.buff.keys():
		p.buff[k] = float(p.buff[k]) - dt
		if float(p.buff[k]) <= 0.0:
			p.buff.erase(k)
			w.msg("Se desvanece la bendición del altar")
	if p.buff.has("vida") and w.P.dead <= 0:
		w.P.hp = minf(w.P.mhp(), w.P.hp + 4.0 * dt)
	w.P.set_meta("dng_spd", speed_mul(w))


# ---------------- brújula y nombre del lugar ----------------
## Marcas para la brújula (hud.gd): [x, z, símbolo, color, distancia mínima para mostrarla].
static func marks(w) -> Array:
	var out: Array = []
	for D in Dg.list(w):
		if found(w, int(D.i)):
			out.append([float(D.ex), float(D.ez), "✔" if done(w, int(D.i)) else "⛫", "#8ad88a" if done(w, int(D.i)) else "#e0a0ff", 12.0])
	var m: int = int(pst(w).map)
	if m >= 0 and m < map_spots(w).size():
		out.append([float(map_spots(w)[m].x), float(map_spots(w)[m].z), "✕", "#ffd84a", 3.0])
	var B := board(w)
	if not B.is_empty() and int(pst(w).bq) < bounties(w).size() and bounty_progress(w, bounties(w)[int(pst(w).bq)]) >= int(bounties(w)[int(pst(w).bq)].n):
		out.append([float(B.x), float(B.z), "!", "#ffd84a", 8.0])
	return out


## Nombre del lugar (hud.gd place_name) dentro o a la puerta de una mazmorra, o "".
static func place_name(w, p: Vector3) -> String:
	for D in Dg.list(w):
		if Dg.inside(D, p):
			return String(D.n)
		if JS.hypot(p.x - float(D.ex), p.z - float(D.ez)) < 14.0:
			return "Entrada: " + String(D.n)
	return ""
