## Caballería enana: jinetes enanos sobre jabalíes acorazados (petición del usuario; no está en la referencia).
## Tipos en scripts/data/boar_kinds.gd (jabali_acorazado, enano_jinete), modelo en scripts/game/boar_visual.gd.
##
## Dos entidades enlazadas: el jabalí (boar.rider = id del jinete) y el jinete (rider.rides = id del jabalí).
##  - El jabalí lleva el movimiento (ai(), llamado por mobs.gd update_mobs como Wildlife.ai): patrulla en
##    anillo alrededor de su fortaleza al trote; al ver a un enemigo (percepción de npc_ai.gd del jinete) carga
##    en línea recta (CHARGE_SPD, rumbo bloqueado), cornea con los colmillos lo que tenga delante (daño
##    GORE_MUL × su golpe y empuje fuerte), pasa de largo OVERSHOOT m y gira a medio galope (TURN rad/s) para
##    otra pasada. Herido y cobarde (npc_ai.gd bravery) se retira RETREAT_T s; el jinete toca el cuerno (npc_ai
##    can_horn / blow_horn) y avisa a los suyos al entrar en combate.
##  - El jinete montado (rider_tick, mobs.gd lo llama en lugar de su IA) va pegado a la silla y golpea con su
##    hacha a quien pase a AXE_REACH m (preparación AXE_WIND s, o.af AF_WIND para el modelo).
##  - links() cada paso: si el jabalí muere (o es domado / noqueado) el jinete desmonta y sigue a pie como un
##    enano guerrero normal (goblin_ai + npc_ai: moral, cuerno, duelo). Si el jinete muere o queda noqueado,
##    el jabalí queda suelto (o.bfree): tranquilo salvo que lo hieran y domable a cualquier vida (pets.gd).
##  - player_charge(): un jugador montado en un jabalí acorazado a más de P_CHARGE_FRAC de MOUNT.run (Espacio mantenido)
##    embiste lo que tenga delante. Lo calcula el anfitrión también para los jugadores remotos (st: mk, v, f).
##  - Aparición (tick, solo anfitrión, con IA y w.spawning): cada CHECK s, por cada fortaleza enana con un
##    jugador a menos de NEAR m y menos de PER_FORT jinetes suyos, una patrulla de 1-2 jinetes (cada fortaleza
##    espera RESPAWN s entre patrullas). Las tiradas son hash, no w.rnd (mk_mob hace las suyas).
##  - Co-op: los clientes no simulan; client_links() deduce qué jinete va en qué jabalí por la posición
##    (el jinete viaja a la altura de la silla) para que boar_visual.gd lo siente. Sin campos nuevos en la red.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Coop := preload("res://scripts/net/coop.gd")

const BOAR := "jabali_acorazado"
const RIDER := "enano_jinete"
# silla (boar_visual.gd Seat: (BODY_Y + SEAT.y) × GLB_SC, SEAT.z × GLB_SC; × o.vscale) y cadera del cuerpo enano (civBody lh)
const SEAT_Y := 1.708
const SEAT_Z := -0.28
const RIDER_HIP := 0.5
# aparición
const CHECK := 6.0
const NEAR := 130.0
const PER_FORT := 2
const RESPAWN := 120.0
const RING := 20.0
const META_T := "boar_t"
const META_CD := "boar_fort_cd"
const META_N := "boar_n"
# movimiento (m/s, rad/s)
const TROT := 5.0
const CANTER := 9.0
const CHARGE_SPD := 16.0
const CHARGE_T := 3.2
const AIM_RATE := 0.6 # rad/s of line correction while the target is still AIM_STOP m ahead
const AIM_STOP := 6.0
const OVERSHOOT := 9.0
const RUNUP := 14.0
const TURN := 1.9
const SIGHT := 34.0
const LEASH := 95.0
const FLEE_HP := 0.25
const RETREAT_T := 6.0
const KB_DAMP := 7.0 # la barda: los empujones se le pasan mucho antes
# cornada
const GORE_R := 1.3
const GORE_MUL := 1.5
const GORE_PUSH := 3.2
const GORE_T := 0.35
const BUTT_PUSH := 1.6
# hacha del jinete
const AXE_REACH := 2.7
const AXE_WIND := 0.3
# carga del jugador montado
const P_CHARGE_FRAC := 0.85
const P_CHARGE_DMG := 30.0
const P_CHARGE_PUSH := 10.0
const P_CHARGE_LIFT := 3.5
const P_CHARGE_CD := 0.8
const P_CHARGE_R := 1.6

const MSG_DISMOUNT := "¡El jinete enano ha perdido su montura y sigue a pie!"
const MSG_FREE := "El jabalí acorazado ha perdido a su jinete: puedes domarlo"


static var _c_mobs = null


static func _mobs():
	if _c_mobs == null:
		_c_mobs = load("res://scripts/sim/mobs.gd")
	return _c_mobs


static var _c_combat = null


static func _combat():
	if _c_combat == null:
		_c_combat = load("res://scripts/sim/combat.gd")
	return _c_combat


static var _c_npc = null


static func _npc():
	if _c_npc == null:
		_c_npc = load("res://scripts/sim/npc_ai.gd")
	return _c_npc


## Deterministic 0..1 from integers (no w.rnd draws).
static func h01(a: int, b: int, c: int) -> float:
	return float(absi(hash([a, b, c, 7177])) % 100003) / 100003.0


## Criaturas enemigas a mano de un jinete de batalla (r.bm, human_army.gd); fuera de ella, ninguna.
static func _foes(w, r: Dictionary) -> Array:
	var out: Array = []
	if not r.has("bm"):
		return out
	var RW = load("res://scripts/sim/race_wars.gd")
	var fac: String = RW.fac_of(r)
	for e in w.ents:
		if not e.gone and not e.dead and absf(e.pos.x - r.pos.x) < 12.0 and absf(e.pos.z - r.pos.z) < 12.0 \
				and RW.hostile(fac, RW.fac_of(e)) and RW._target_ok(e) and String(e.get("cap", "")) == "":
			out.append(e)
	return out


static func is_boar(o: Dictionary) -> bool:
	return String(o.get("kind", "")) == BOAR


static func seated(o: Dictionary) -> bool:
	return String(o.get("rides", "")) != ""


## mobs.gd: the boar's own AI (wild, not tame, not held).
static func drives(o: Dictionary) -> bool:
	return is_boar(o) and not o.get("tame", false) and not o.get("boss", false) and String(o.get("cap", "")) == ""


static func rider_of(w, b: Dictionary):
	var id := String(b.get("rider", ""))
	if id == "":
		return null
	var r = w.find_ent(id)
	if r == null or r.gone or String(r.get("rides", "")) != String(b.id):
		return null
	return r


## Where the rider entity stands while seated: the saddle top minus the dwarf's hip height.
static func seat_pos(b: Dictionary, r: Dictionary) -> Vector3:
	var vs := float(b.get("vscale", 1.0))
	var ry := float(b.rot_y)
	var p: Vector3 = b.pos
	return Vector3(p.x + sin(ry) * SEAT_Z * vs, p.y + SEAT_Y * vs - RIDER_HIP * float(r.get("vscale", 1.0)), p.z + cos(ry) * SEAT_Z * vs)


static func link(b: Dictionary, r: Dictionary) -> void:
	b.rider = r.id
	r.rides = b.id
	b.erase("bfree")
	r.pos = seat_pos(b, r)
	r.rot_y = b.rot_y


## A boar with its dwarf rider at (x, z). Returns [boar, rider].
static func spawn_rider(w, x: float, z: float, lvl: int = 0, fort: int = -1) -> Array:
	var opt := {"lvl": lvl} if lvl > 0 else {}
	var b: Dictionary = _mobs().mk_mob(w, BOAR, x, z, null, opt)
	var r: Dictionary = _mobs().mk_mob(w, RIDER, x, z, null, {"lvl": int(b.lvl)})
	b.hd = b.rot_y
	b.bst = "patrol"
	if fort >= 0:
		b.fort = fort
	link(b, r)
	return [b, r]


# ======================================================================= per step
## world.gd sim(): every peer. Host: links, players' charges, patrols. Client: links from positions.
static func tick(w, dt: float) -> void:
	if not Coop.auth(w):
		client_links(w)
		return
	links(w)
	player_charge(w)
	if w.P.adm.noai or not w.spawning:
		return
	var t: float = float(w.get_meta(META_T, 2.0)) - dt
	if t > 0:
		w.set_meta(META_T, t)
		return
	w.set_meta(META_T, CHECK)
	try_patrols(w)


## Keeps boar / rider pairs consistent: dismount when the boar is lost, free the boar when the rider is.
static func links(w) -> void:
	for o in w.ents.duplicate():
		if o.gone:
			continue
		if seated(o):
			var b = w.find_ent(String(o.rides))
			if b == null or b.gone or b.tame or String(b.get("cap", "")) != "" or String(b.get("rider", "")) != String(o.id):
				dismount(w, o, b)
			elif String(o.get("cap", "")) != "":
				dismount(w, o, b) # knocked out in the saddle: falls off (capture.gd owns it now)
		elif is_boar(o) and String(o.get("rider", "")) != "" and rider_of(w, o) == null:
			free_boar(w, o)


static func dismount(w, r: Dictionary, b) -> void:
	r.erase("rides")
	var side := 1.0 if _npc().hrand(r, 41) < 0.5 else -1.0
	var ry := float(r.rot_y)
	var x: float = r.pos.x + cos(ry) * 1.3 * side
	var z: float = r.pos.z - sin(ry) * 1.3 * side
	var gy: float = w.ground_at(x, z, float(r.pos.y))
	var held := String(r.get("cap", "")) != ""
	r.pos = Vector3(x, gy, z)
	if held: # knocked out in the saddle: the body lies on the ground beside the boar (capture.gd record too)
		for c in load("res://scripts/sim/capture.gd").captives(w):
			if String(c.get("id", "")) == String(r.id):
				c.pos = r.pos
	if not held:
		r.y = 0.9 # tumbles down from the saddle (mobs.gd gravity)
		r.vy = 2.5
		r.kx = cos(ry) * 3.0 * side
		r.kz = -sin(ry) * 3.0 * side
		r.angry = maxf(float(r.angry), 15.0)
		r.aws = 2
	r.af = int(r.get("af", 0)) & ~(_npc().AF_WIND | _npc().AF_HORN)
	r.pend = 0.0
	if b != null and String(b.get("rider", "")) == String(r.id):
		b.erase("rider")
		if not b.gone and not b.get("tame", false): # the rider fell (knocked out): the boar is loose
			free_boar(w, b)
	if not held and _near_local(w, r.pos, 45.0):
		w.msg(MSG_DISMOUNT)


static func free_boar(w, b: Dictionary) -> void:
	b.erase("rider")
	b.bfree = true
	b.bst = "loose"
	b.pose = 0
	if float(b.get("hurt_t", -1e9)) < w.T - 4.0: # not hurt just now: calms down at once
		b.angry = 0.0
	if _near_local(w, b.pos, 45.0):
		w.msg(MSG_FREE)


static func _near_local(w, p: Vector3, r: float) -> bool:
	return w.P.dead <= 0 and JS.hypot(w.P.pos.x - p.x, w.P.pos.z - p.z) < r


## Co-op client: the rider proxy sits at saddle height right over its boar (no new net fields).
static func client_links(w) -> void:
	var boars: Array = []
	for o in w.ents:
		if is_boar(o) and not o.gone:
			boars.append(o)
			o.erase("rider")
	for o in w.ents:
		if String(o.get("kind", "")) != RIDER or o.gone:
			continue
		o.erase("rides")
		for b in boars:
			if String(b.get("rider", "")) != "":
				continue
			var dy: float = o.pos.y - b.pos.y
			if JS.hypot(o.pos.x - b.pos.x, o.pos.z - b.pos.z) < 0.9 and dy > 0.35 and dy < 2.2:
				b.rider = o.id
				o.rides = b.id
				break
	for b in boars: # riderless on the host too (its rider fell): the tame prompt may show (host re-checks)
		if String(b.get("rider", "")) == "" and not b.get("tame", false):
			b.bfree = true
		else:
			b.erase("bfree")


# ======================================================================= the boar's AI
## mobs.gd update_mobs (like Wildlife.ai): returns [mx, mz, speed, face_target].
static func ai(w, o: Dictionary, dt: float, _t: float) -> Array:
	var def: Dictionary = Ref.mob(BOAR)
	var r = rider_of(w, o)
	o.gore_t = maxf(0.0, float(o.get("gore_t", 0.0)) - dt)
	if o.gore_t <= 0.0 and int(o.pose) == 1:
		o.pose = 0
	var kd := exp(-KB_DAMP * dt)
	o.kx *= kd
	o.kz *= kd
	if o.get("hd") == null:
		o.hd = float(o.rot_y)
	if float(o.get("hp0", o.hp)) > float(o.hp):
		o.hurt_t = w.T
	o.hp0 = o.hp
	o.retreat = maxf(0.0, float(o.get("retreat", 0.0)) - dt)
	var tf: Array = _mobs().target_for(w, o)
	var q = tf[0]
	var d: float = tf[1]
	var home = o.get("home")
	var hd_home := 0.0
	if home != null:
		hd_home = JS.hypot(float(home.x) - o.pos.x, float(home.z) - o.pos.z)
	var engaged := false
	var foe = null
	if r != null and o.has("bm"): # en batalla carga contra el ejército enemigo antes que contra el jugador
		foe = load("res://scripts/sim/race_wars.gd").enemy_for(w, r, dt, 45.0, o.pos)
		if foe != null:
			q = foe
			d = JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
	if foe != null:
		engaged = true
	elif q != null:
		if r != null:
			var aware: bool = int(r.get("aws", 0)) >= 2 or float(r.angry) > 0 or float(o.angry) > 0
			engaged = aware and d < SIGHT * 1.6
		else:
			engaged = float(o.angry) > 0 and d < SIGHT
	if engaged and home != null and hd_home > LEASH and String(o.get("bst", "")) != "charge":
		engaged = false
	var res: Array
	if engaged and r != null:
		_war_cry(w, o, r, q)
		if o.hp < o.max * FLEE_HP and not o.get("fled", false) and _npc().bravery(r) < 0.5:
			o.fled = true
			o.retreat = RETREAT_T
	if engaged and float(o.retreat) > 0.0:
		var a := atan2(o.pos.x - q.pos.x, o.pos.z - q.pos.z)
		res = _steer_to(o, a, CANTER * 1.2, dt)
		o.bst = "wheel"
		o.pose = 0
	elif engaged:
		res = _fight(w, o, q, d, def, dt)
	else:
		if String(o.get("bst", "")) == "charge":
			o.pose = 0
		o.bst = "loose" if o.get("bfree", false) or home == null else "patrol"
		if o.has("goto") and r != null:
			var g: Vector2 = o.goto
			res = _steer_to(o, atan2(g.x - o.pos.x, g.y - o.pos.z), TROT if JS.hypot(g.x - o.pos.x, g.y - o.pos.z) > 4.0 else 0.0, dt)
		else:
			res = _calm(w, o, r, home, hd_home, dt)
	return [res[0], res[1], res[2], false]


## Turn the heading toward `a` at the wheel rate (quicker when slow) and move at `spd`.
static func _steer_to(o: Dictionary, a: float, spd: float, dt: float) -> Array:
	var rate := TURN * (1.0 + maxf(0.0, (CANTER - float(o.get("mv", 0.0)))) * 0.15)
	var da := JS.wrap_a(a - float(o.hd))
	o.hd = float(o.hd) + clampf(da, -rate * dt, rate * dt)
	return [sin(o.hd), cos(o.hd), spd]


static func _fight(w, o: Dictionary, q: Dictionary, d: float, def: Dictionary, dt: float) -> Array:
	var st := String(o.get("bst", ""))
	var to_q := atan2(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
	if st == "charge":
		o.ct = float(o.get("ct", 0.0)) + dt
		var dir := Vector2(sin(o.hd), cos(o.hd))
		var ahead: float = (q.pos.x - o.pos.x) * dir.x + (q.pos.z - o.pos.z) * dir.y
		if ahead > AIM_STOP: # nearly straight: only a slow correction of the sideways drift left by the turn
			o.hd = float(o.hd) + clampf(JS.wrap_a(to_q - float(o.hd)), -AIM_RATE * dt, AIM_RATE * dt)
			dir = Vector2(sin(o.hd), cos(o.hd))
		if o.gore_t <= 0.0:
			o.pose = 2 # head down, tusks forward
		var vel := Vector2(float(o.vx), float(o.vz))
		_gore_sweep(w, o, vel.normalized() if vel.length() > 2.0 else dir, def) # tusks go where the body goes
		if ahead < -OVERSHOOT or float(o.ct) > CHARGE_T:
			o.bst = "wheel"
			o.wsgn = 1.0 if (dir.x * (q.pos.z - o.pos.z) - dir.y * (q.pos.x - o.pos.x)) < 0 else -1.0
			if o.gore_t <= 0.0:
				o.pose = 0
		return [dir.x, dir.y, CHARGE_SPD]
	# wheeling round (or just engaged): ride wide while too close, then line up and charge
	o.bst = "wheel"
	if not o.has("wsgn"):
		o.wsgn = 1.0
	if d < o.r + 1.5 and float(o.atk) <= 0.0: # caught at close quarters: a short tusk butt
		_gore(w, o, q, Vector2(sin(to_q), cos(to_q)), def, BUTT_PUSH, 1.0)
	if d < RUNUP:
		var away := to_q + PI * 0.62 * float(o.wsgn) # sweep out to the side, not straight away
		return _steer_to(o, away, CANTER, dt)
	var res := _steer_to(o, to_q, CANTER, dt)
	if absf(JS.wrap_a(to_q - float(o.hd))) < 0.22:
		start_charge(w, o, q)
		return [sin(o.hd), cos(o.hd), CHARGE_SPD]
	return res


static func start_charge(_w, o: Dictionary, q: Dictionary) -> void:
	o.bst = "charge"
	o.ct = 0.0
	o.hd = atan2(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
	o.hits = {}
	o.pose = 2


## Charge: everything in front of the tusks is gored once per pass.
static func _gore_sweep(w, o: Dictionary, dir: Vector2, def: Dictionary) -> void:
	var hits: Dictionary = o.get("hits", {})
	var r = rider_of(w, o)
	for q in w.targets() + (_foes(w, r) if r != null else []):
		if not q.get("alive", true):
			continue
		var id := String(q.id)
		if hits.has(id):
			continue
		var rx: float = q.pos.x - o.pos.x
		var rz: float = q.pos.z - o.pos.z
		var along := rx * dir.x + rz * dir.y
		var lat := absf(rx * dir.y - rz * dir.x)
		if along > -0.3 and along < o.r + GORE_R and lat < o.r * 0.8 + 0.6 and absf(q.pos.y - o.pos.y) < 2.0:
			hits[id] = true
			var side := 1.0 if (rx * dir.y - rz * dir.x) > 0 else -1.0
			_gore(w, o, q, dir, def, GORE_PUSH, GORE_MUL, side)
	o.hits = hits


static func _gore(w, o: Dictionary, q: Dictionary, dir: Vector2, def: Dictionary, push: float, mul: float, side := 0.0) -> void:
	var dm: float = (float(o.dm) if float(o.get("dm", 0.0)) > 0 else float(def.dmg)) * mul
	# thrown forward and to the side the tusk caught
	var kx := dir.x * push + dir.y * side * push * 0.4
	var kz := dir.y * push - dir.x * side * push * 0.4
	if q.has("pet"):
		q.pet.kx += kx * 3.0
		q.pet.kz += kz * 3.0
	if q.has("kind"): # criatura enemiga en batalla: la baja cuenta para el jinete
		var r = rider_of(w, o)
		if r != null:
			load("res://scripts/sim/race_wars.gd").strike(w, r, q, dm, dir.x, dir.y)
	else:
		_combat().hit_target(w, q, dm, kx, kz, "", o)
	o.atk = float(def.cd)
	o.pose = 1
	o.gore_t = GORE_T
	if q.get("local", false):
		w.fx({"k": "shake", "a": 0.45 if push > 2 else 0.25})


## First sight: shout to the fort; the horn when hurt (npc_ai.gd rules: leaders / first horn-bearer).
static func _war_cry(w, o: Dictionary, r: Dictionary, _q) -> void:
	var N = _npc()
	if not o.get("shout", false):
		o.shout = true
		N.alert_allies(w, r, 30.0, 15.0)
	if (o.hp < o.max * 0.5 or float(r.hp) < float(r.max) * 0.5) and N.can_horn(w, r):
		N.blow_horn(w, r)


## Not fighting: patrol the ring around the fort at a trot (riders in file), or a loose boar roots about.
static func _calm(w, o: Dictionary, r, home, hd_home: float, dt: float) -> Array:
	if home != null and r != null:
		var ring := float(o.get("pring", RING + 24.0))
		var ang := atan2(o.pos.x - float(home.x), o.pos.z - float(home.z))
		var lead := 0.45 * float(o.get("pdir", 1.0))
		var tx: float = float(home.x) + sin(ang + lead) * ring
		var tz: float = float(home.z) + cos(ang + lead) * ring
		if hd_home > ring + 30.0: # strayed (after a fight): canter back
			return _steer_to(o, atan2(float(home.x) - o.pos.x, float(home.z) - o.pos.z), CANTER, dt)
		return _steer_to(o, atan2(tx - o.pos.x, tz - o.pos.z), TROT, dt)
	# loose / lost: short walks, long pauses (rooting)
	o.wt = float(o.get("wt", 0.0)) - dt
	if o.wt <= 0:
		o.wt = 2.0 + w.r() * 4.0
		o.wh = w.r() * TAU
		o.wmove = w.r() < 0.45
	if o.wmove:
		return _steer_to(o, float(o.wh), 1.6, dt)
	return [0.0, 0.0, 0.0]


# ======================================================================= the rider in the saddle
## mobs.gd update_mobs, instead of the rider's own AI: glued to the saddle, axe blows at whoever rides by.
static func rider_tick(w, o: Dictionary, dt: float, _t: float) -> void:
	var b = w.find_ent(String(o.rides))
	if b == null or b.gone:
		return # links() dismounts it
	var N = _npc()
	o.pos = seat_pos(b, o)
	o.rot_y = b.rot_y
	o.face = b.rot_y
	o.vx = 0.0
	o.vz = 0.0
	o.kx = 0.0
	o.kz = 0.0
	o.y = 0.0
	o.vy = 0.0
	o.mv = 0.0
	o.eng = String(b.get("bst", "")) in ["charge", "wheel"]
	o.hornt = maxf(0.0, float(o.get("hornt", 0.0)) - dt)
	o.horn_cd = maxf(0.0, float(o.get("horn_cd", 0.0)) - dt)
	o.sw = maxf(0.0, float(o.get("sw", 0.0)) - dt * 2.2)
	var def: Dictionary = Ref.mob(String(o.kind))
	if float(o.get("pend", 0.0)) > 0.0:
		o.pend = float(o.pend) - dt
		if o.pend <= 0.0:
			_axe(w, o, def)
	elif float(o.atk) <= 0.0 and (int(o.get("parts", 0)) & 2) == 0:
		var q = _axe_target(w, o)
		if q != null:
			o.pend = AXE_WIND
			o.ptg = String(q.id)
	o.wind = maxf(0.0, float(o.get("pend", 0.0)))
	var f := 0
	if float(o.wind) > 0:
		f |= N.AF_WIND
	if float(o.hornt) > 0:
		f |= N.AF_HORN
	var aws: int = int(o.get("aws", 0))
	f |= N.AF_SUSP if aws == 1 else (N.AF_ALERT if aws == 2 else 0)
	o.af = f
	o.pose = 1 if float(o.sw) > 0.05 else 0


static func _axe_target(w, o: Dictionary):
	var best = null
	var bd := AXE_REACH
	for q in w.targets() + _foes(w, o):
		if not q.get("alive", true):
			continue
		var d := JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
		if d < bd and absf(q.pos.y - o.pos.y) < 2.5:
			bd = d
			best = q
	return best


static func _axe(w, o: Dictionary, def: Dictionary) -> void:
	o.pend = 0.0
	o.sw = 1.0
	o.atk = float(def.cd)
	for q in w.targets() + _foes(w, o):
		if String(q.id) != String(o.get("ptg", "")) or not q.get("alive", true):
			continue
		var dx: float = q.pos.x - o.pos.x
		var dz: float = q.pos.z - o.pos.z
		var l := JS.hypot(dx, dz)
		if l > AXE_REACH + 0.8 or not load("res://scripts/sim/reach.gd").vertical_ok(o, q, 1.0): # rode past / flying overhead
			return
		l = maxf(l, 0.01)
		var dm: float = float(o.dm) if float(o.get("dm", 0.0)) > 0 else float(def.dmg)
		if q.has("kind"):
			load("res://scripts/sim/race_wars.gd").strike(w, o, q, dm * 1.6, dx / l, dz / l)
		else:
			_combat().hit_target(w, q, dm, dx / l * 1.4, dz / l * 1.4, "", o)
		return


# ======================================================================= the player's charge
## Players riding an armoured boar at a charge (Space held: MOUNT.run) ram what is in front of them. Host only;
## remote players come from their st messages (mk, v, f).
static func player_charge(w) -> void:
	var run := float(Ref.mount(BOAR).get("run", 21))
	var lst: Array = []
	var P = w.P
	if P.mount != null and String(P.mount.kind) == BOAR and P.dead <= 0:
		lst.append({"id": "me", "pos": P.pos, "f": float(P.face), "hs": float(P.hs), "lv": int(P.lvl), "mid": String(P.mount.id), "local": true})
	var cn = Coop.of(w)
	if cn != null and cn.role() == "host":
		var Pr = load("res://scripts/net/protocol.gd")
		for rm in cn.remotes.values():
			if Pr.kind_at(int(rm.get("mk", -1))) == BOAR:
				lst.append({"id": String(rm.id), "pos": rm.pos, "f": float(rm.get("tf", rm.get("face", 0.0))), "hs": float(rm.get("hs", 0.0)),
					"lv": int(rm.get("lv", 1)), "mid": "", "local": false})
	for c in lst:
		if float(c.hs) >= run * P_CHARGE_FRAC:
			charge_hits(w, c)


## One charging rider `c` {id, pos, f, hs, lv, mid}: returns how many creatures it hit.
static func charge_hits(w, c: Dictionary) -> int:
	var fx := sin(float(c.f))
	var fz := cos(float(c.f))
	var p: Vector3 = c.pos
	var key := "chg_" + String(c.id)
	var n := 0
	var run := float(Ref.mount(BOAR).get("run", 21))
	var dm := P_CHARGE_DMG * (1.0 + (int(c.lv) - 1) * 0.05) * clampf(float(c.hs) / run, 0.6, 1.2)
	for e in w.ents.duplicate():
		if e.gone or e.tame or e.dead or e.get("folk", false) or String(e.get("cap", "")) != "" or String(e.id) == String(c.mid) or e.kind == "golem":
			continue
		if w.T < float(e.get(key, -1e9)):
			continue
		var rx: float = e.pos.x - p.x
		var rz: float = e.pos.z - p.z
		var along := rx * fx + rz * fz
		var lat := rx * fz - rz * fx
		if along < 0.0 or along > P_CHARGE_R + float(e.r) or absf(lat) > 0.9 + float(e.r) * 0.7 or absf(e.pos.y - p.y) > 2.4:
			continue
		e[key] = w.T + P_CHARGE_CD
		var sd := 1.0 if lat > 0 else -1.0
		_combat().hurt(w, e, dm, "", fx * P_CHARGE_PUSH + fz * sd * 3.0, fz * P_CHARGE_PUSH - fx * sd * 3.0, P_CHARGE_LIFT)
		n += 1
	if n > 0 and c.get("local", false):
		w.fx({"k": "shake", "a": 0.35})
	return n


# ======================================================================= patrols
static func try_patrols(w) -> Array:
	var out: Array = []
	var cd: Dictionary = w.get_meta(META_CD, {})
	var n: int = int(w.get_meta(META_N, 0)) + 1
	w.set_meta(META_N, n)
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		if String(c.get("civ", "")) != "enano" or c.get("cleared", false):
			continue
		if not _player_near(w, float(c.x), float(c.z), NEAR):
			continue
		if fort_riders(w, i) >= PER_FORT or w.T < float(cd.get(str(i), -1e9)):
			continue
		cd[str(i)] = w.T + RESPAWN
		var size := 1 + int(h01(n, i, 3) * 2.0) % 2
		out.append_array(spawn_patrol(w, i, mini(size, PER_FORT - fort_riders(w, i)), n))
	w.set_meta(META_CD, cd)
	return out


static func _player_near(w, x: float, z: float, r: float) -> bool:
	for q in w.plist():
		if q.alive and JS.hypot(q.pos.x - x, q.pos.z - z) < r:
			return true
	return false


static func fort_riders(w, i: int) -> int:
	var k := 0
	for o in w.ents:
		if is_boar(o) and not o.gone and not o.tame and int(o.get("fort", -1)) == i:
			k += 1
	return k


## `size` riders on the patrol ring of fort `i` (open ground). Returns the boars and riders, flat.
static func spawn_patrol(w, i: int, size: int, n: int = 0) -> Array:
	var out: Array = []
	var c: Dictionary = w.camps[i]
	var ring := float(c.get("R", 24.0)) + RING
	var lvl := maxi(1, int(c.get("lvl", 10)) - 6)
	var pdir := 1.0 if h01(n, i, 5) < 0.5 else -1.0
	for k in 8:
		var a := h01(n, i, 10 + k) * TAU
		var x := float(c.x) + sin(a) * ring
		var z := float(c.z) + cos(a) * ring
		if not _open(w, x, z):
			continue
		for j in size:
			var aj := a - pdir * j * 4.0 / ring # in file, 4 m apart
			var px := float(c.x) + sin(aj) * ring
			var pz := float(c.z) + cos(aj) * ring
			var pr := spawn_rider(w, px, pz, lvl, i)
			var b: Dictionary = pr[0]
			b.home = {"x": float(c.x), "z": float(c.z)}
			b.pring = ring
			b.pdir = pdir
			b.hd = aj + PI * 0.5 * pdir
			b.rot_y = b.hd
			link(b, pr[1])
			out.append_array(pr)
		return out
	return out


static func _open(w, x: float, z: float) -> bool:
	if absf(x) > Terrain.HALF - 20 or absf(z) > Terrain.HALF - 20:
		return false
	if Terrain.ground(x, z) < 0.3 or Terrain.slope_at(x, z) > 0.7:
		return false
	return not load("res://scripts/sim/civs.gd").in_safe(w, x, z, 8)
