## Jinetes de la Sombra (petición del usuario; no está en la referencia). Tipos en scripts/data/shadow_kinds.gd
## (corcel_sombrio, jinete_espectral, heraldo_sombra); modelos en scripts/game/shadow_rider_visual.gd; cadena
## del mayal en scripts/game/flail_chain.gd.
##
## Dos entidades enlazadas, como la caballería enana (boar_riders.gd, del que sale el asiento): el corcel
## (steed.srider = id del jinete) y el jinete (rider.srd = id del corcel). Campos propios ("srd"/"srider") para
## que boar_riders.gd no los confunda con los suyos.
##  - El corcel lleva el movimiento (ai(), llamado por mobs.gd): de noche cabalgan en columna (el primero sigue
##    una ronda de puntos alrededor de una mazmorra o de las Tierras Sombrías; cada uno sigue al de delante a
##    GAP m). Al ver a alguien: giran a medio galope, se alinean y cargan en una pasada (CHARGE_SPD, rumbo casi
##    fijo, apuntando a PASS_OFF m a un lado para que el jinete pase con la espada hacia él), pisotean lo que
##    tengan justo delante, pasan de largo OVERSHOOT m y dan la vuelta (TURN rad/s) para otra pasada.
##    Antes de una carga, si la banda puede (SHRIEK_CD), el corcel se encabrita y el jinete lanza un alarido
##    (SHRIEK_T s): miedo a jugadores y criaturas a FEAR_R m (más lentos FEAR_T s; viñeta oscura en pantalla).
##    Todo pasa por w.mob_pace en mobs.gd: la carga es una ráfaga corta pero legible.
##  - El jinete montado (rider_tick, mobs.gd lo llama en lugar de su IA) va pegado a la silla y descarga la
##    espada (SWORD_WIND s de preparación) sobre quien pase a SWORD_REACH m; el Heraldo barre con el mayal a
##    todos los que tenga cerca.
##  - links() cada paso: si el corcel muere, el jinete cae y sigue a pie con el duelo de duel_ai.gd (npc_ai.gd:
##    facción "sombra"). Si el jinete cae, el corcel queda suelto (o.bfree, domable a cualquier vida).
##  - El Heraldo a pie (leader_tick): además del duelo con la espada, ataques de mayal: barrido amplio, golpe
##    por encima que agrieta el suelo (daño en área, derribo, fuego oscuro y una mancha oscura que daña y frena
##    SLAM_PATCH_T s) y combo de estocada + barrido. Bajo el 50 % de vida: fase 2 (aura más oscura, mayal más
##    rápido, más velocidad). Al morir suelta su mayal o su yelmo (drop_check).
##  - Aparición (tick, solo anfitrión, con IA y w.spawning, solo de noche): cada CHECK s, cerca de una mazmorra,
##    de la Torre (Tierras Sombrías) o, con menos probabilidad, en campo abierto, una banda de 2-3 jinetes; rara
##    vez el Heraldo con escolta de 3-5 y el aviso "Los Jinetes de la Sombra cabalgan esta noche…". Al amanecer,
##    sin combate, se desvanecen. Tiradas por hash, no w.rnd (mk_mob hace las suyas).
##  - Co-op: los clientes no simulan; client_links() deduce el enlace por posición, el alarido, el golpe y la
##    mancha llegan como bfx (net_fx) y cada cliente aplica el miedo / la lentitud a su propio jugador.
##  - API pública para otros sistemas (npc_life.gd, mounts_common.gd): is_mounted, steed_of, rider_of,
##    dismount (el corcel le sigue o espera: set_wait), remount, is_shadow.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Kinds := preload("res://scripts/data/shadow_kinds.gd")
const Fire := preload("res://scripts/sim/dragon_fire.gd") # patch rhythm of the dragon's fire patches

const STEED := "corcel_sombrio"
const RIDER := "jinete_espectral"
const LEADER := "heraldo_sombra"
# asiento: shadow_rider_visual.gd Seat (oath_horse SEAT.y 1,48 × SCALE 0,85 × BULK.y 1,06) y cadera del caballero
const SEAT_Y := 1.3335
const SEAT_Z := 0.0
const RIDER_HIP := 1.0148
# aparición
const CHECK := 10.0
const NEAR := 160.0
const MAX_NEAR := 8
const TRY_P := 0.45
const TRY_P_OPEN := 0.12
const HAUNT_R := 230.0
const SPAWN_D0 := 75.0
const SPAWN_D1 := 110.0
const LEADER_P := 0.18
const LEADER_CD := 900.0
const ROUTE_R := 38.0
const META_T := "sombra_t"
const META_N := "sombra_n"
const META_LCD := "sombra_lcd"
const META_SHR := "sombra_shr"
const META_PATCH := "sombra_patches"
const META_LEAD := "sombra_leaders"
const MSG_LEADER := "Los Jinetes de la Sombra cabalgan esta noche…"
const MSG_BAND := "Se oyen cascos en la oscuridad: jinetes espectrales cabalgan cerca"
const MSG_FALL := "¡El jinete espectral ha perdido su corcel y sigue a pie!"
const MSG_FALL_LEADER := "¡El Heraldo de la Sombra cae del corcel y desenvaina!"
const MSG_FREE := "Un corcel sombrío ha perdido a su jinete: puedes domarlo"
const MSG_FEAR := "¡Un alarido helado te hiela la sangre!"
const MSG_PH2 := "¡El Heraldo de la Sombra se enfurece! Su mayal gira más rápido"
const MSG_DROP := "El Heraldo de la Sombra se deshace en humo y deja su %s"
# movimiento (m/s, rad/s; mobs.gd los multiplica por w.mob_pace)
const TROT := 5.5
const CANTER := 9.5
const CHARGE_SPD := 17.0
const CHARGE_T := 3.4
const AIM_RATE := 0.5
const AIM_STOP := 7.0
const PASS_OFF := 1.7
const OVERSHOOT := 10.0
const RUNUP := 16.0
const TURN := 1.7
const SIGHT := 40.0
const GAP := 5.0
const KB_DAMP := 6.0
const FADE_T := 2.5
const FOLLOW_R := 4.0
const REMOUNT_R := 5.0
# alarido y miedo
const SHRIEK_T := 0.8
const SHRIEK_CD := 9.0
const FEAR_R := 32.0
const FEAR_T := 2.2
const FEAR_SPD := 0.55
# espada del jinete, pisoteo
const SWORD_REACH := 3.0
const SWORD_WIND := 0.22
const TRAMPLE_R := 1.2
const TRAMPLE_MUL := 0.6
# el Heraldo
const LEADER_STEED_SC := 1.12
const FLAIL_REACH := 3.8
const FLAIL_WIND := 0.35
const FLAIL_CD := 3.0
const PH2_HP := 0.5
const PH2_RATE := 1.35
const PH2_SPM := 1.2
## ataques de mayal a pie: [nombre, duración] y el momento del golpe
const SWEEP_HIT := 0.55
const SWEEP_T := 1.0
const SWEEP_R := 3.7
const SWEEP_ARC := 1.9 # half angle (rad): wide
const SLAM_HIT := 0.9
const SLAM_T := 1.45
const SLAM_R := 4.2
const SLAM_FWD := 2.0
const SLAM_LIFT := 4.5
const THRUST_HIT := 0.35
const THRUST_T := 0.55
const THRUST_R := 3.3
const POSE_SWORD := 1
const POSE_FLAIL := 2
const POSE_SHRIEK := 5
const POSE_REAR := 6
const POSE_SWEEP := 10
const POSE_SLAM := 11
const POSE_THRUST := 12
# mancha oscura
const PATCH_R := 3.2
const PATCH_T := 6.0
const PATCH_DMG := 6.0
const PATCH_SLOW_T := 0.8
const PATCH_SPD := 0.6
const PATCH_MAX := 16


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


static var _c_duel_ai = null


static func _duel_ai():
	if _c_duel_ai == null:
		_c_duel_ai = load("res://scripts/sim/duel_ai.gd")
	return _c_duel_ai


static var _c_duel = null


static func _duel():
	if _c_duel == null:
		_c_duel = load("res://scripts/sim/duel.gd")
	return _c_duel


## Deterministic 0..1 from integers (no w.rnd draws).
static func h01(a: int, b: int, c: int) -> float:
	return float(absi(hash([a, b, c, 9137])) % 100003) / 100003.0


# ======================================================================= queries (public API)
static func is_shadow(kind: String) -> bool:
	return Kinds.is_shadow(kind)


static func is_steed(o: Dictionary) -> bool:
	return String(o.get("kind", "")) == STEED


static func is_rider_kind(kind: String) -> bool:
	return kind == RIDER or kind == LEADER


static func is_mounted(o: Dictionary) -> bool:
	return String(o.get("srd", "")) != ""


## mobs.gd: the steed's own AI (wild, not tame, not held).
static func drives(o: Dictionary) -> bool:
	return is_steed(o) and not o.get("tame", false) and not o.get("boss", false) and String(o.get("cap", "")) == ""


## The rider in the saddle of steed `s`, or null.
static func rider_of(w, s: Dictionary):
	var id := String(s.get("srider", ""))
	if id == "":
		return null
	var r = w.find_ent(id)
	if r == null or r.gone or String(r.get("srd", "")) != String(s.id):
		return null
	return r


## The rider's steed: the one he sits on, or (dismounted on purpose) the one that follows / waits for him.
static func steed_of(w, r: Dictionary):
	var id := String(r.get("srd", ""))
	if id == "":
		id = String(r.get("steed", ""))
	if id == "":
		return null
	var s = w.find_ent(id)
	if s == null or s.gone or s.get("tame", false):
		return null
	if is_mounted(r) or String(s.get("slead", "")) == String(r.id):
		return s
	return null


## Where the rider entity stands while seated: the saddle top minus the knight's hip height.
static func seat_pos(s: Dictionary, r: Dictionary) -> Vector3:
	var vs := float(s.get("vscale", 1.0))
	var ry := float(s.rot_y)
	var p: Vector3 = s.pos
	return Vector3(p.x + sin(ry) * SEAT_Z * vs, p.y + SEAT_Y * vs - RIDER_HIP * float(r.get("vscale", 1.0)), p.z + cos(ry) * SEAT_Z * vs)


static func link(s: Dictionary, r: Dictionary) -> void:
	s.srider = r.id
	r.srd = s.id
	r.erase("steed")
	s.erase("slead")
	s.erase("bfree")
	s.erase("swait")
	r.pos = seat_pos(s, r)
	r.rot_y = s.rot_y


## Voluntary dismount (npc_life.gd / mounts_common.gd): the rider steps down beside the steed, which then follows
## him (or waits with set_wait). Returns false when he was not mounted.
static func dismount(w, r: Dictionary) -> bool:
	if not is_mounted(r):
		return false
	var s = w.find_ent(String(r.srd))
	r.erase("srd")
	if s == null or s.gone:
		return true
	s.erase("srider")
	s.slead = r.id
	s.sst = "follow"
	s.pose = 0
	r.steed = s.id
	var ry := float(s.rot_y)
	var x: float = s.pos.x + cos(ry) * 1.6
	var z: float = s.pos.z - sin(ry) * 1.6
	r.pos = Vector3(x, w.ground_at(x, z, float(s.pos.y) + 1.0), z)
	r.y = 0.0
	r.vy = 0.0
	r.af = int(r.get("af", 0)) & ~(_npc().AF_WIND | _npc().AF_HORN)
	r.pend = 0.0
	return true


## Back into the saddle when the steed is within REMOUNT_R m and free (or his own). Returns success.
static func remount(w, r: Dictionary, s: Dictionary) -> bool:
	if r.gone or s.gone or r.get("dead", 0.0) or s.get("tame", false) or String(s.get("cap", "")) != "" or String(r.get("cap", "")) != "":
		return false
	if not is_steed(s) or not is_rider_kind(String(r.kind)) or is_mounted(r):
		return false
	var cur = rider_of(w, s)
	if cur != null and cur != r:
		return false
	if JS.hypot(r.pos.x - s.pos.x, r.pos.z - s.pos.z) > REMOUNT_R:
		return false
	if s.get("hd") == null:
		s.hd = float(s.rot_y)
	link(s, r)
	s.sst = "column"
	return true


## A dismounted rider's steed waits where it is (true) or follows him (false).
static func set_wait(s: Dictionary, on: bool) -> void:
	if on:
		s.swait = true
		s.sst = "wait"
	else:
		s.erase("swait")
		s.sst = "follow"


# ======================================================================= spawning
## A steed with its rider (or the Heraldo) at (x, z). Returns [steed, rider].
static func spawn_pair(w, x: float, z: float, lvl: int = 0, leader := false) -> Array:
	var opt := {"lvl": lvl, "rar": 0} if lvl > 0 else {"rar": 0}
	var s: Dictionary = _mobs().mk_mob(w, STEED, x, z, null, opt)
	var r: Dictionary = _mobs().mk_mob(w, LEADER if leader else RIDER, x, z, null, {"lvl": int(s.lvl), "rar": 0})
	if leader:
		for k in ["vscale", "sc", "r", "cy"]:
			s[k] = float(s[k]) * LEADER_STEED_SC
		s.hp = float(JS.js_round(float(s.hp) * 1.5))
		s.max = s.hp
		r.flcd = 1.5
	s.hd = s.rot_y
	s.sst = "column"
	link(s, r)
	return [s, r]


## A band riding in column at (x, z) facing `face`: `size` riders (+ the Heraldo at the head when `leader`).
## `route` = [{x, z}...] for the head of the column. Returns {"steeds", "riders", "leader", "band"}.
static func spawn_band(w, x: float, z: float, size: int, leader: bool, route: Array = [], face := 0.0, lvl := 0) -> Dictionary:
	var band := "sb%d" % int(w.get_meta(META_N, 0)) + "_" + str(w.uid())
	var out := {"steeds": [], "riders": [], "leader": null, "band": band}
	var prev = null
	var n := size + (1 if leader else 0)
	if lvl <= 0:
		lvl = clampi(int(JS.hypot(x, z) / 25.0) + 6, 6, 40)
	for i in n:
		var px := x - sin(face) * GAP * i
		var pz := z - cos(face) * GAP * i
		var pr := spawn_pair(w, px, pz, lvl, leader and i == 0)
		var s: Dictionary = pr[0]
		var r: Dictionary = pr[1]
		s.hd = face
		s.rot_y = face
		r.rot_y = face
		s.band = band
		r.band = band
		s.route = route.duplicate(true)
		s.ri = 0
		if prev != null:
			s.fol = String(prev.id)
		link(s, r)
		out.steeds.append(s)
		out.riders.append(r)
		if leader and i == 0:
			out.leader = r
			var L: Dictionary = w.get_meta(META_LEAD, {})
			L[String(r.id)] = {"p": r.pos, "k": int(w.stats.kills.get(LEADER, 0))}
			w.set_meta(META_LEAD, L)
		prev = s
	return out


# ======================================================================= per step
## world.gd sim(): every peer. Host: links, spawns, leader flail, patches, drops. Client: links from positions.
## Both: the local player's fear / slow and the cosmetic patches.
static func tick(w, dt: float) -> void:
	fear_tick(w, dt)
	if not Coop.auth(w):
		client_links(w)
		_patches_tick(w, dt, false)
		return
	links(w)
	_patches_tick(w, dt, true)
	for o in w.ents.duplicate():
		if not o.gone and String(o.kind) == LEADER and not is_mounted(o) and not o.get("tame", false):
			leader_tick(w, o, dt)
	drop_check(w)
	if w.P.adm.noai or not w.spawning:
		return
	var t: float = float(w.get_meta(META_T, 4.0)) - dt
	if t > 0:
		w.set_meta(META_T, t)
		return
	w.set_meta(META_T, CHECK)
	try_spawn(w)


## Keeps steed / rider pairs consistent.
static func links(w) -> void:
	for o in w.ents.duplicate():
		if o.gone:
			continue
		if is_mounted(o):
			var s = w.find_ent(String(o.srd))
			if s == null or s.gone or s.tame or String(s.get("cap", "")) != "" or String(s.get("srider", "")) != String(o.id):
				fall(w, o, s)
			elif String(o.get("cap", "")) != "":
				fall(w, o, s)
		elif is_steed(o):
			if String(o.get("srider", "")) != "" and rider_of(w, o) == null:
				free_steed(w, o)
			elif String(o.get("slead", "")) != "":
				var r = w.find_ent(String(o.slead))
				if r == null or r.gone or String(r.get("cap", "")) != "":
					free_steed(w, o)


## The steed is lost (dead, tamed, held) or the rider knocked out: he tumbles down and fights on foot.
static func fall(w, r: Dictionary, s) -> void:
	r.erase("srd")
	var side := 1.0 if _npc().hrand(r, 43) < 0.5 else -1.0
	var ry := float(r.rot_y)
	var x: float = r.pos.x + cos(ry) * 1.4 * side
	var z: float = r.pos.z - sin(ry) * 1.4 * side
	var gy: float = w.ground_at(x, z, float(r.pos.y))
	var held := String(r.get("cap", "")) != ""
	r.pos = Vector3(x, gy, z)
	if held:
		for c in load("res://scripts/sim/capture.gd").captives(w):
			if String(c.get("id", "")) == String(r.id):
				c.pos = r.pos
	else:
		r.y = 1.0
		r.vy = 2.5
		r.kx = cos(ry) * 3.0 * side
		r.kz = -sin(ry) * 3.0 * side
		r.angry = maxf(float(r.angry), 20.0)
		r.aws = 2
	r.af = int(r.get("af", 0)) & ~(_npc().AF_WIND | _npc().AF_HORN)
	r.pend = 0.0
	r.pose = 0
	if s != null and String(s.get("srider", "")) == String(r.id):
		s.erase("srider")
		if not s.gone and not s.get("tame", false):
			free_steed(w, s)
	if not held and _near_local(w, r.pos, 50.0):
		w.msg(MSG_FALL_LEADER if String(r.kind) == LEADER else MSG_FALL)


static func free_steed(w, s: Dictionary) -> void:
	var had := String(s.get("srider", "")) != "" or String(s.get("slead", "")) != ""
	s.erase("srider")
	s.erase("slead")
	s.erase("swait")
	s.bfree = true
	s.sst = "loose"
	s.pose = 0
	if float(s.get("hurt_t", -1e9)) < w.T - 4.0:
		s.angry = 0.0
	if had and _near_local(w, s.pos, 50.0):
		w.msg(MSG_FREE)


static func _near_local(w, p: Vector3, r: float) -> bool:
	return w.P.dead <= 0 and JS.hypot(w.P.pos.x - p.x, w.P.pos.z - p.z) < r


## Co-op client: the rider proxy sits at saddle height right over its steed (no new net fields).
static func client_links(w) -> void:
	var steeds: Array = []
	for o in w.ents:
		if is_steed(o) and not o.gone:
			steeds.append(o)
			o.erase("srider")
	for o in w.ents:
		if not is_rider_kind(String(o.get("kind", ""))) or o.gone:
			continue
		o.erase("srd")
		for s in steeds:
			if String(s.get("srider", "")) != "":
				continue
			var dy: float = o.pos.y - s.pos.y
			if JS.hypot(o.pos.x - s.pos.x, o.pos.z - s.pos.z) < 0.9 and dy > -0.2 and dy < 2.6:
				s.srider = o.id
				o.srd = s.id
				break
	for s in steeds:
		if String(s.get("srider", "")) == "" and not s.get("tame", false):
			s.bfree = true
		else:
			s.erase("bfree")


# ======================================================================= the steed's AI
## mobs.gd update_mobs (like Wildlife.ai): returns [mx, mz, speed, face_target].
static func ai(w, o: Dictionary, dt: float, _t: float) -> Array:
	var r = rider_of(w, o)
	var kd := exp(-KB_DAMP * dt)
	o.kx *= kd
	o.kz *= kd
	if o.get("hd") == null:
		o.hd = float(o.rot_y)
	if float(o.get("hp0", o.hp)) > float(o.hp):
		o.hurt_t = w.T
	o.hp0 = o.hp
	var res: Array
	if r == null:
		res = _riderless(w, o, dt)
		return [res[0], res[1], res[2], false]
	var tf: Array = _mobs().target_for(w, o)
	var q = tf[0]
	var d: float = tf[1]
	var aware: bool = int(r.get("aws", 0)) >= 2 or float(r.angry) > 0 or float(o.angry) > 0
	var engaged: bool = q != null and aware and d < SIGHT * 1.5
	var st := String(o.get("sst", "column"))
	if st == "shriek":
		res = _shriek_tick(w, o, r, q, dt)
	elif engaged:
		if not o.get("shout", false):
			o.shout = true
			_npc().alert_allies(w, r, 40.0, 20.0)
			o.fade = 0.0
		res = _fight(w, o, r, q, d, dt)
	else:
		if st == "charge" or st == "wheel":
			o.sst = "column"
		o.pose = 0
		if not w.is_night():
			o.fade = float(o.get("fade", 0.0)) + dt
			if float(o.fade) > FADE_T:
				_vanish(w, o, r)
				return [0.0, 0.0, 0.0, false]
		res = _column(w, o, dt)
	return [res[0], res[1], res[2], false]


## Turn the heading toward `a` at the wheel rate (quicker when slow) and move at `spd`.
static func _steer_to(o: Dictionary, a: float, spd: float, dt: float) -> Array:
	var rate := TURN * (1.0 + maxf(0.0, (CANTER - float(o.get("mv", 0.0)))) * 0.12)
	var da := JS.wrap_a(a - float(o.hd))
	o.hd = float(o.hd) + clampf(da, -rate * dt, rate * dt)
	return [sin(o.hd), cos(o.hd), spd]


## Right-hand side of a heading (the sword arm: the knight model's +X).
static func side_of(hd: float) -> Vector2:
	return Vector2(cos(hd), -sin(hd))


## The point a charge aims at: beside the target, so the rider's sword passes over it.
static func pass_point(o: Dictionary, q: Dictionary) -> Vector2:
	var hd := float(o.hd)
	var s := side_of(hd)
	return Vector2(q.pos.x - s.x * PASS_OFF, q.pos.z - s.y * PASS_OFF)


static func _fight(w, o: Dictionary, r: Dictionary, q: Dictionary, d: float, dt: float) -> Array:
	var st := String(o.get("sst", ""))
	var to_q := atan2(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
	if st == "charge":
		o.ct = float(o.get("ct", 0.0)) + dt
		var dir := Vector2(sin(o.hd), cos(o.hd))
		var ahead: float = (q.pos.x - o.pos.x) * dir.x + (q.pos.z - o.pos.z) * dir.y
		if ahead > AIM_STOP:
			var pp := pass_point(o, q)
			var to_p := atan2(pp.x - o.pos.x, pp.y - o.pos.z)
			o.hd = float(o.hd) + clampf(JS.wrap_a(to_p - float(o.hd)), -AIM_RATE * dt, AIM_RATE * dt)
			dir = Vector2(sin(o.hd), cos(o.hd))
		_trample(w, o, dir)
		if ahead < -OVERSHOOT or float(o.ct) > CHARGE_T:
			o.sst = "wheel"
			o.wout = true
			o.wsgn = 1.0 if (dir.x * (q.pos.z - o.pos.z) - dir.y * (q.pos.x - o.pos.x)) < 0 else -1.0
		return [dir.x, dir.y, CHARGE_SPD]
	if st != "wheel":
		o.wout = d < RUNUP
	o.sst = "wheel"
	o.pose = 0
	if not o.has("wsgn"):
		o.wsgn = 1.0
	if o.get("wout", false): # riding out wide until there is room for a run-up
		if d >= RUNUP:
			o.wout = false
		else:
			var away := to_q + PI * 0.6 * float(o.wsgn) # sweep out to the side, not straight away
			return _steer_to(o, away, CANTER, dt)
	elif d < RUNUP * 0.4: # came about too close: out again
		o.wout = true
	var res := _steer_to(o, to_q, CANTER, dt)
	if absf(JS.wrap_a(to_q - float(o.hd))) < 0.25:
		if d < FEAR_R - 3.0 and shriek_ready(w, o): # close enough for the shriek to reach
			start_shriek(w, o, r)
			return [sin(o.hd), cos(o.hd), 0.0]
		start_charge(w, o, q)
		return [sin(o.hd), cos(o.hd), CHARGE_SPD]
	return res


static func start_charge(_w, o: Dictionary, q: Dictionary) -> void:
	o.sst = "charge"
	o.ct = 0.0
	o.hd = atan2(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
	var pp := pass_point(o, q)
	o.hd = atan2(pp.x - o.pos.x, pp.y - o.pos.z)
	o.hits = {}
	o.pose = 0


## The band shrieks at most every SHRIEK_CD s (one rider at a time).
static func shriek_ready(w, o: Dictionary) -> bool:
	var cd: Dictionary = w.get_meta(META_SHR, {})
	return w.T >= float(cd.get(String(o.get("band", o.id)), -1e9))


static func start_shriek(w, o: Dictionary, r: Dictionary) -> void:
	var cd: Dictionary = w.get_meta(META_SHR, {})
	cd[String(o.get("band", o.id))] = w.T + SHRIEK_CD
	w.set_meta(META_SHR, cd)
	o.sst = "shriek"
	o.shr = SHRIEK_T
	o.pose = POSE_REAR
	r.pose = POSE_SHRIEK
	shriek(w, r.pos + Vector3(0, 1.6, 0), String(o.get("band", "")))


## Rearing while the rider shrieks, then the charge.
static func _shriek_tick(w, o: Dictionary, r: Dictionary, q, dt: float) -> Array:
	o.shr = float(o.get("shr", 0.0)) - dt
	o.pose = POSE_REAR
	if float(o.shr) <= 0.0:
		o.pose = 0
		r.pose = 0
		if q != null:
			start_charge(w, o, q)
			return [sin(o.hd), cos(o.hd), CHARGE_SPD]
		o.sst = "column"
	return [sin(o.hd), cos(o.hd), 0.0]


## Charge: whatever is right in front of the steed is trampled once per pass.
static func _trample(w, o: Dictionary, dir: Vector2) -> void:
	var hits: Dictionary = o.get("hits", {})
	var def: Dictionary = Ref.mob(STEED)
	for q in w.targets():
		if not q.alive or hits.has(String(q.id)):
			continue
		var rx: float = q.pos.x - o.pos.x
		var rz: float = q.pos.z - o.pos.z
		var along := rx * dir.x + rz * dir.y
		var lat := absf(rx * dir.y - rz * dir.x)
		if along > -0.2 and along < o.r + TRAMPLE_R and lat < o.r * 0.6 + 0.4 and absf(q.pos.y - o.pos.y) < 2.0:
			hits[String(q.id)] = true
			var dm: float = (float(o.dm) if float(o.get("dm", 0.0)) > 0 else float(def.dmg)) * TRAMPLE_MUL
			_combat().hit_target(w, q, dm, dir.x * 4.0, dir.y * 4.0, "", o)
			if q.get("local", false):
				w.fx({"k": "shake", "a": 0.4})
	o.hits = hits


## Not fighting: the head of the column rides its route; the others follow the one ahead at GAP m.
static func _column(w, o: Dictionary, dt: float) -> Array:
	var f = w.find_ent(String(o.get("fol", ""))) if String(o.get("fol", "")) != "" else null
	if f != null and not f.gone and rider_of(w, f) != null:
		var bx: float = f.pos.x - sin(float(f.get("hd", f.rot_y))) * GAP
		var bz: float = f.pos.z - cos(float(f.get("hd", f.rot_y))) * GAP
		var dd := JS.hypot(bx - o.pos.x, bz - o.pos.z)
		if dd < 0.6:
			return _steer_to(o, float(f.get("hd", f.rot_y)), float(f.get("mv", 0.0)) / maxf(0.1, w.mob_pace), dt)
		var spd := clampf(TROT + (dd - 1.0) * 1.2, 0.0, CANTER)
		return _steer_to(o, atan2(bx - o.pos.x, bz - o.pos.z), spd, dt)
	var route: Array = o.get("route", [])
	if route.is_empty():
		return _steer_to(o, float(o.hd), TROT * 0.6, dt)
	var i := int(o.get("ri", 0)) % route.size()
	var p: Dictionary = route[i]
	var d := JS.hypot(float(p.x) - o.pos.x, float(p.z) - o.pos.z)
	if d < 8.0:
		o.ri = (i + 1) % route.size()
	return _steer_to(o, atan2(float(p.x) - o.pos.x, float(p.z) - o.pos.z), TROT, dt)


## No rider in the saddle: follows / waits for his dismounted rider, else a loose steed that grazes about and
## shies away when hurt.
static func _riderless(w, o: Dictionary, dt: float) -> Array:
	o.pose = 0
	var lead = w.find_ent(String(o.get("slead", ""))) if String(o.get("slead", "")) != "" else null
	if lead != null and not lead.gone:
		if o.get("swait", false):
			return [0.0, 0.0, 0.0]
		var d := JS.hypot(lead.pos.x - o.pos.x, lead.pos.z - o.pos.z)
		if d > FOLLOW_R:
			return _steer_to(o, atan2(lead.pos.x - o.pos.x, lead.pos.z - o.pos.z), clampf(2.0 + (d - FOLLOW_R) * 1.5, 2.0, CANTER), dt)
		return [0.0, 0.0, 0.0]
	if float(o.angry) > 0.0 and w.T - float(o.get("hurt_t", -1e9)) < 6.0:
		var tf: Array = _mobs().target_for(w, o)
		if tf[0] != null and float(tf[1]) < 30.0:
			var q = tf[0]
			return _steer_to(o, atan2(o.pos.x - q.pos.x, o.pos.z - q.pos.z), CANTER, dt)
	o.wt = float(o.get("wt", 0.0)) - dt
	if o.wt <= 0:
		o.wt = 2.5 + w.r() * 4.0
		o.wh = w.r() * TAU
		o.wmove = w.r() < 0.4
	if o.wmove:
		return _steer_to(o, float(o.wh), 1.8, dt)
	return [0.0, 0.0, 0.0]


## Dawn and nobody to fight: steed and rider melt into the morning mist.
static func _vanish(w, o: Dictionary, r) -> void:
	w.fx({"k": "die", "p": o.pos + Vector3(0, 1.2, 0), "c": "#2a1a22"})
	if r != null:
		_mobs().remove_ent(w, r)
	_mobs().remove_ent(w, o)


# ======================================================================= the rider in the saddle
## mobs.gd update_mobs, instead of the rider's own AI: glued to the saddle, sword blows at whoever rides by
## (the Heraldo sweeps with the flail).
static func rider_tick(w, o: Dictionary, dt: float, _t: float) -> void:
	var s = w.find_ent(String(o.srd))
	if s == null or s.gone:
		return # links() makes him fall
	var N = _npc()
	o.pos = seat_pos(s, o)
	o.rot_y = s.rot_y
	o.face = s.rot_y
	o.vx = 0.0
	o.vz = 0.0
	o.kx = 0.0
	o.kz = 0.0
	# up in the saddle: height over the ground (> 1 m), so crowd.gd's body push leaves rider and steed alone
	o.y = maxf(1.05, float(o.pos.y) - float(s.pos.y))
	o.vy = 0.0
	o.mv = 0.0
	o.eng = String(s.get("sst", "")) in ["charge", "wheel", "shriek"]
	o.sw = maxf(0.0, float(o.get("sw", 0.0)) - dt * 2.2)
	var leader := String(o.kind) == LEADER
	if leader:
		phase_check(w, o)
	var def: Dictionary = Ref.mob(String(o.kind))
	if String(s.get("sst", "")) == "shriek":
		o.pose = POSE_SHRIEK
	elif float(o.get("pend", 0.0)) > 0.0:
		o.pend = float(o.pend) - dt
		if o.pend <= 0.0:
			if leader:
				_mounted_flail(w, o, def)
			else:
				_sword(w, o, def)
	elif float(o.atk) <= 0.0 and (int(o.get("parts", 0)) & 2) == 0:
		var q = _reach_target(w, o, FLAIL_REACH if leader else SWORD_REACH)
		if q != null:
			o.pend = FLAIL_WIND if leader else SWORD_WIND
			o.ptg = String(q.id)
	o.wind = maxf(0.0, float(o.get("pend", 0.0)))
	var f := 0
	if float(o.wind) > 0:
		f |= N.AF_WIND
	var aws: int = int(o.get("aws", 0))
	f |= N.AF_SUSP if aws == 1 else (N.AF_ALERT if aws == 2 else 0)
	o.af = f
	if String(s.get("sst", "")) != "shriek":
		o.pose = (POSE_FLAIL if leader else POSE_SWORD) if (float(o.sw) > 0.05 or float(o.wind) > 0.0) else 0


static func _reach_target(w, o: Dictionary, reach: float):
	var best = null
	var bd := reach
	for q in w.targets():
		if not q.alive:
			continue
		var d := JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
		if d < bd and absf(q.pos.y - o.pos.y) < 3.0:
			bd = d
			best = q
	return best


static func _dm(o: Dictionary, def: Dictionary) -> float:
	return float(o.dm) if float(o.get("dm", 0.0)) > 0 else float(def.dmg)


## One sword blow from the saddle: the target pushed away from the rider's path.
static func _sword(w, o: Dictionary, def: Dictionary) -> int:
	o.pend = 0.0
	o.sw = 1.0
	o.atk = float(def.cd)
	for q in w.targets():
		if String(q.id) != String(o.get("ptg", "")) or not q.alive:
			continue
		var dx: float = q.pos.x - o.pos.x
		var dz: float = q.pos.z - o.pos.z
		var l := JS.hypot(dx, dz)
		if l > SWORD_REACH + 0.9: # rode past before the blow fell
			return 0
		l = maxf(l, 0.01)
		_combat().hit_target(w, q, _dm(o, def), dx / l * 2.0, dz / l * 2.0, "", o)
		return 1
	return 0


## The Heraldo in the saddle: a flail sweep around him.
static func _mounted_flail(w, o: Dictionary, def: Dictionary) -> int:
	o.pend = 0.0
	o.sw = 1.0
	o.atk = float(def.cd) * (0.7 if o.get("ph2", false) else 1.0)
	var n := 0
	for q in w.targets():
		if not q.alive:
			continue
		var dx: float = q.pos.x - o.pos.x
		var dz: float = q.pos.z - o.pos.z
		var l := JS.hypot(dx, dz)
		if l > FLAIL_REACH + 0.6 or absf(q.pos.y - o.pos.y) > 3.0:
			continue
		l = maxf(l, 0.01)
		_combat().hit_target(w, q, _dm(o, def) * 1.1, dx / l * 3.5, dz / l * 3.5, "", o)
		n += 1
	return n


# ======================================================================= the Heraldo on foot
## After mobs.gd (duel_ai.gd swordplay): the flail layer. Starts a flail attack between duel exchanges, holds
## the duel brain still while it plays, lands its blows, and switches to phase 2 under PH2_HP.
static func leader_tick(w, o: Dictionary, dt: float) -> void:
	if o.get("dead", 0.0) or String(o.get("cap", "")) != "":
		return
	var def: Dictionary = Ref.mob(LEADER)
	phase_check(w, o)
	var rate := PH2_RATE if o.get("ph2", false) else 1.0
	o.flcd = float(o.get("flcd", 0.0)) - dt * rate
	var fl = o.get("fl")
	if fl is Dictionary:
		_flail_step(w, o, fl, def, dt * rate)
		return
	if _duel().is_stunned(o) or float(o.flcd) > 0.0:
		return
	var ml = o.get("ml")
	if ml is Dictionary and String(ml.get("ph", "")) != "": # mid sword swing: wait for the exchange to end
		return
	var tf: Array = _mobs().target_for(w, o)
	var q = tf[0]
	var d: float = tf[1]
	if q == null or d > FLAIL_REACH + 1.0 or absf(q.pos.y - o.pos.y) > 2.5:
		return
	var k := int(o.get("fln", 0)) + 1
	o.fln = k
	var roll: float = _npc().hrand(o, 9100 + k)
	var ty := "sweep"
	if d < THRUST_R - 0.3 and roll < 0.35:
		ty = "combo"
	elif roll > 0.62 or d > SWEEP_R:
		ty = "slam"
	start_flail(w, o, ty, q)


## Phase 2 under PH2_HP of his hp: faster flail, more speed, darker aura (the visual reads hp / max).
static func phase_check(w, o: Dictionary) -> bool:
	if o.get("ph2", false) or float(o.hp) >= float(o.max) * PH2_HP:
		return false
	o.ph2 = true
	o.spm = float(o.get("spm", 1.0)) * PH2_SPM
	w.fx({"k": "shake", "a": 0.3})
	if _near_local(w, o.pos, 60.0):
		w.msg(MSG_PH2)
	var cn = Coop.of(w)
	if cn != null:
		cn.send_bfx({"k": "msg", "x": o.pos.x, "z": o.pos.z, "n": MSG_PH2, "sh": 0.3})
	return true


## Starts a flail attack "sweep" | "slam" | "combo" toward target `q`.
static func start_flail(_w, o: Dictionary, ty: String, q) -> void:
	var fl := {"ty": ty, "t": 0.0, "hit": 0, "at": o.pos}
	if q != null:
		o.face = atan2(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
		o.rot_y = o.face
	o.fl = fl
	o.pose = POSE_THRUST if ty == "combo" else (POSE_SLAM if ty == "slam" else POSE_SWEEP)
	_duel_ai().interrupt(o)


static func _flail_step(w, o: Dictionary, fl: Dictionary, def: Dictionary, dt: float) -> void:
	_duel_ai().interrupt(o) # the duel brain waits while the flail plays
	o.atk = maxf(float(o.atk), 0.4)
	var at: Vector3 = fl.at
	o.pos = Vector3(at.x, o.pos.y, at.z) # rooted: the weight of the swing
	o.vx = 0.0
	o.vz = 0.0
	var tf: Array = _mobs().target_for(w, o)
	var q = tf[0]
	if q != null and float(fl.t) < 0.25: # tracks the target while drawing back, then commits
		o.face = atan2(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
		o.rot_y = o.face
	fl.t = float(fl.t) + dt
	var t: float = fl.t
	var ty := String(fl.ty)
	var dm := _dm(o, def)
	var dur := SWEEP_T
	match ty:
		"sweep":
			if int(fl.hit) == 0 and t >= SWEEP_HIT:
				fl.hit = 1
				sweep_hits(w, o, dm * 1.1)
		"slam":
			dur = SLAM_T
			if int(fl.hit) == 0 and t >= SLAM_HIT:
				fl.hit = 1
				slam(w, o, dm * 1.5)
		"combo":
			dur = THRUST_T + SWEEP_T
			if int(fl.hit) == 0 and t >= THRUST_HIT:
				fl.hit = 1
				thrust_hit(w, o, dm)
			if int(fl.hit) == 1 and t >= THRUST_T:
				fl.hit = 2
				o.pose = POSE_SWEEP # the flail follows the thrust round (clients restart the sweep pose here)
			if int(fl.hit) == 2 and t >= THRUST_T + SWEEP_HIT:
				fl.hit = 3
				sweep_hits(w, o, dm * 1.1)
	if t >= dur:
		o.erase("fl")
		o.pose = 0
		o.flcd = FLAIL_CD


static func _fwd(o: Dictionary) -> Vector2:
	return Vector2(sin(float(o.rot_y)), cos(float(o.rot_y)))


## Wide flail sweep: every target within SWEEP_R m and SWEEP_ARC of the front, thrown sideways.
static func sweep_hits(w, o: Dictionary, dm: float) -> int:
	var f := _fwd(o)
	var n := 0
	for q in w.targets():
		if not q.alive:
			continue
		var dx: float = q.pos.x - o.pos.x
		var dz: float = q.pos.z - o.pos.z
		var l := JS.hypot(dx, dz)
		if l > SWEEP_R + 0.5 or absf(q.pos.y - o.pos.y) > 2.5:
			continue
		if l > 0.3 and acos(clampf((dx * f.x + dz * f.y) / l, -1.0, 1.0)) > SWEEP_ARC:
			continue
		l = maxf(l, 0.01)
		_combat().hit_target(w, q, dm, dx / l * 4.5, dz / l * 4.5, "", o)
		n += 1
	if n > 0 and _near_local(w, o.pos, 8.0):
		w.fx({"k": "shake", "a": 0.3})
	w.fx({"k": "sombra_sweep", "p": o.pos + Vector3(0, 1.2, 0), "f": float(o.rot_y)})
	return n


## The sword thrust that opens the combo: one target straight ahead.
static func thrust_hit(w, o: Dictionary, dm: float) -> int:
	var f := _fwd(o)
	for q in w.targets():
		if not q.alive:
			continue
		var dx: float = q.pos.x - o.pos.x
		var dz: float = q.pos.z - o.pos.z
		var along := dx * f.x + dz * f.y
		var lat := absf(dx * f.y - dz * f.x)
		if along > 0.0 and along < THRUST_R and lat < 1.0 and absf(q.pos.y - o.pos.y) < 2.5:
			_combat().hit_target(w, q, dm, f.x * 2.0, f.y * 2.0, "", o)
			return 1
	return 0


## Overhead slam: the ground cracks SLAM_FWD m ahead; everything within SLAM_R is hurt and knocked down, dark
## fire bursts out and a dark patch lingers (damage + slow).
static func slam(w, o: Dictionary, dm: float) -> int:
	var f := _fwd(o)
	var cx: float = o.pos.x + f.x * SLAM_FWD * float(o.get("vscale", 1.0)) * 0.8
	var cz: float = o.pos.z + f.y * SLAM_FWD * float(o.get("vscale", 1.0)) * 0.8
	var cy: float = w.ground_at(cx, cz, float(o.pos.y) + 1.0)
	var c := Vector3(cx, cy, cz)
	var n := 0
	for q in w.targets():
		if not q.alive:
			continue
		var dx: float = q.pos.x - cx
		var dz: float = q.pos.z - cz
		var l := JS.hypot(dx, dz)
		if l > SLAM_R or absf(q.pos.y - cy) > 2.5:
			continue
		var k := 1.0 - 0.5 * l / SLAM_R
		l = maxf(l, 0.3)
		_combat().hit_target(w, q, dm * k, dx / l * 6.0, dz / l * 6.0, "", o)
		if q.get("local", false) and w.P.on_ground: # knocked off the feet
			w.P.vel.y = maxf(float(w.P.vel.y), SLAM_LIFT)
		n += 1
	for e in w.ents.duplicate(): # creatures around (not the riders' own) are bowled over
		if e.gone or e.dead or e.boss or e.tame or e == o or is_shadow(String(e.kind)) or String(e.get("cap", "")) != "":
			continue
		var ex: float = e.pos.x - cx
		var ez: float = e.pos.z - cz
		var el := JS.hypot(ex, ez)
		if el > SLAM_R + float(e.r) * 0.5:
			continue
		el = maxf(el, 0.3)
		_combat().hurt(w, e, dm * 0.8, "", ex / el * 6.0, ez / el * 6.0, SLAM_LIFT, o)
		n += 1
	add_patch(w, cx, cz, cy, String(o.id))
	w.fx({"k": "sombra_slam", "p": c, "r": SLAM_R})
	if _near_local(w, c, 25.0):
		w.fx({"k": "shake", "a": 0.7})
	var cn = Coop.of(w)
	if cn != null:
		cn.send_bfx({"k": "sombra_slam", "x": cx, "z": cz, "y": cy})
	return n


# ======================================================================= dark patches
static func patches(w) -> Array:
	if not w.has_meta(META_PATCH):
		w.set_meta(META_PATCH, [])
	return w.get_meta(META_PATCH)


static func add_patch(w, x: float, z: float, y: float, by: String = "") -> Dictionary:
	var P := patches(w)
	var p := {"x": x, "y": y, "z": z, "r": PATCH_R, "t": PATCH_T, "tick": Fire.PATCH_TICK * 0.5, "by": by}
	P.append(p)
	while P.size() > PATCH_MAX:
		P.pop_front()
	return p


## Like dragon_fire.gd tick_patches (same rhythm), but dark: damage (host) and slow (each peer's own player).
static func _patches_tick(w, dt: float, host: bool) -> void:
	var P := patches(w)
	if P.is_empty():
		return
	for p in P.duplicate():
		p.t = float(p.t) - dt
		if float(p.t) <= 0:
			P.erase(p)
			continue
		if JS.hypot(w.P.pos.x - float(p.x), w.P.pos.z - float(p.z)) < float(p.r) and absf(w.P.pos.y - float(p.y)) < 2.5 and w.P.dead <= 0:
			apply_slow(w.P, PATCH_SLOW_T, PATCH_SPD)
		if not host:
			continue
		p.tick = float(p.tick) - dt
		if float(p.tick) > 0:
			continue
		p.tick = Fire.PATCH_TICK
		for q in w.targets():
			if not q.alive:
				continue
			if JS.hypot(q.pos.x - float(p.x), q.pos.z - float(p.z)) < float(p.r) and absf(q.pos.y - float(p.y)) < 2.5:
				_combat().hit_target(w, q, PATCH_DMG, 0, 0, "", String(p.get("by", "npc")))
		for e in w.ents.duplicate():
			if e.gone or e.dead or e.boss or e.tame or is_shadow(String(e.kind)) or String(e.get("cap", "")) != "":
				continue
			if JS.hypot(e.pos.x - float(p.x), e.pos.z - float(p.z)) < float(p.r) + float(e.r) * 0.5:
				e.slow = maxf(float(e.slow), PATCH_SLOW_T)
				_combat().hurt(w, e, PATCH_DMG, "", 0, 0, 0.0, String(p.get("by", "npc")))


# ======================================================================= fear
## The shriek at `p`: players within FEAR_R are slowed (vignette), creatures too (o.slow), remote players get
## it through a bfx. Returns how many were frightened on this peer.
static func shriek(w, p: Vector3, band: String = "") -> int:
	var n := 0
	w.fx({"k": "sombra_shriek", "p": p})
	if JS.hypot(w.P.pos.x - p.x, w.P.pos.z - p.z) < FEAR_R and w.P.dead <= 0:
		if frighten(w.P):
			n += 1
			w.msg(MSG_FEAR)
	for e in w.ents:
		if e.gone or e.dead or e.boss or is_shadow(String(e.kind)) or String(e.get("cap", "")) != "":
			continue
		if JS.hypot(e.pos.x - p.x, e.pos.z - p.z) < FEAR_R:
			e.slow = maxf(float(e.slow), FEAR_T)
			e.fear_t = FEAR_T
			n += 1
	var cn = Coop.of(w)
	if cn != null and Coop.auth(w):
		cn.send_bfx({"k": "sombra_shriek", "x": p.x, "z": p.z, "y": p.y, "b": band})
	return n


## The local player frightened (false with the Heraldo's helm on).
static func frighten(P) -> bool:
	if P.eq.get("armadura") != null and int(Ref.t("EQUIP").get(String(P.eq.armadura), {}).get("nofear", 0)) == 1:
		return false
	apply_slow(P, FEAR_T, FEAR_SPD)
	P.set_meta("fear_t", FEAR_T)
	return true


## A slow of `t` s at speed factor `k` on the local player (player_state.gd spd_mul reads "fear_spd").
static func apply_slow(P, t: float, k: float) -> void:
	var cur: float = float(P.get_meta("sslow_t", 0.0))
	P.set_meta("sslow_t", maxf(cur, t))
	P.set_meta("sslow_k", minf(float(P.get_meta("sslow_k", 1.0)) if cur > 0 else 1.0, k))
	P.set_meta("fear_spd", minf(float(P.get_meta("fear_spd", 1.0)), k))


## Every peer, every step: the local player's fear / slow wear off (the last 0,4 s eases back to full speed).
static func fear_tick(w, dt: float) -> void:
	var P = w.P
	var t: float = float(P.get_meta("sslow_t", 0.0))
	var ft: float = float(P.get_meta("fear_t", 0.0))
	if ft > 0.0:
		P.set_meta("fear_t", maxf(0.0, ft - dt))
	if t <= 0.0:
		if float(P.get_meta("fear_spd", 1.0)) != 1.0:
			P.set_meta("fear_spd", 1.0)
		return
	t = maxf(0.0, t - dt)
	P.set_meta("sslow_t", t)
	var k: float = float(P.get_meta("sslow_k", 1.0))
	P.set_meta("fear_spd", lerpf(1.0, k, clampf(t / 0.4, 0.0, 1.0)))
	if t <= 0.0:
		P.set_meta("sslow_k", 1.0)
		P.set_meta("fear_spd", 1.0)


## 0..1 strength of the fear vignette on this peer.
static func fear_amount(w) -> float:
	return clampf(float(w.P.get_meta("fear_t", 0.0)) / FEAR_T, 0.0, 1.0)


## coop.gd boss_fx (clients): the host's shriek / slam / band message.
static func net_fx(w, m: Dictionary) -> void:
	var Pr = load("res://scripts/net/protocol.gd")
	var x: float = Pr.num(m.get("x"))
	var z: float = Pr.num(m.get("z"))
	var y: float = Pr.num(m.get("y"))
	match String(m.get("k", "")):
		"sombra_shriek":
			var p := Vector3(x, y, z)
			w.fx({"k": "sombra_shriek", "p": p, "_net": true})
			if JS.hypot(w.P.pos.x - x, w.P.pos.z - z) < FEAR_R and w.P.dead <= 0 and frighten(w.P):
				w.msg(MSG_FEAR)
		"sombra_slam":
			add_patch(w, x, z, y)
			w.fx({"k": "sombra_slam", "p": Vector3(x, y, z), "r": SLAM_R, "_net": true})
			if JS.hypot(w.P.pos.x - x, w.P.pos.z - z) < 25.0:
				w.fx({"k": "shake", "a": 0.7, "_net": true})
		"sombra_msg":
			w.msg(String(m.get("n", "")))


# ======================================================================= the Heraldo's drop
## A tracked Heraldo that vanished while the kill count went up died: it leaves its flail or its helm.
static func drop_check(w) -> Array:
	var out: Array = []
	if not w.has_meta(META_LEAD):
		return out
	var L: Dictionary = w.get_meta(META_LEAD)
	var kills := int(w.stats.kills.get(LEADER, 0))
	for id in L.keys():
		var o = w.find_ent(String(id))
		if o != null and not o.gone:
			L[id].p = o.pos
			continue
		var rec: Dictionary = L[id]
		L.erase(id)
		if kills > int(rec.k):
			var item := drop_item(String(id))
			var p: Vector3 = rec.p
			_combat().drop_loot(w, item, 1, p + Vector3(0.6, 0, 0.4))
			if _near_local(w, p, 80.0):
				w.msg(MSG_DROP % Ref.item_name(item))
			out.append(item)
	return out


## Which unique piece a Heraldo leaves (deterministic by id): the flail more often than the helm.
static func drop_item(id: String) -> String:
	return "mayal_sombrio" if float(absi(hash(id + "drop")) % 1000) / 1000.0 < 0.6 else "yelmo_heraldo"


# ======================================================================= spawning
## Places the riders haunt near (x, z): dungeon entrances.
static func haunts(w) -> Array:
	var out: Array = []
	for D in load("res://scripts/world/dungeons.gd").list(w):
		out.append({"x": float(D.ex), "z": float(D.ez), "k": "dng"})
	return out


## A loop of 4 points around a haunt (open ground where possible), starting with the nearest to (x, z).
static func route_around(w, hx: float, hz: float, x: float, z: float) -> Array:
	var a0 := atan2(x - hx, z - hz)
	var out: Array = []
	for i in 4:
		var a := a0 + i * TAU / 4.0
		var rr := ROUTE_R
		var px := hx + sin(a) * rr
		var pz := hz + cos(a) * rr
		for _k in 3:
			if _open(w, px, pz):
				break
			rr += 14.0
			px = hx + sin(a) * rr
			pz = hz + cos(a) * rr
		out.append({"x": px, "z": pz})
	return out


static func count_near(w, x: float, z: float) -> int:
	var c := 0
	for o in w.ents:
		if is_steed(o) and not o.gone and not o.tame and JS.hypot(o.pos.x - x, o.pos.z - z) < NEAR:
			c += 1
	return c


static func leader_alive(w) -> bool:
	for o in w.ents:
		if String(o.kind) == LEADER and not o.gone:
			return true
	return false


## One attempt (host, night): returns the band dictionary or {}.
static func try_spawn(w, force := false) -> Dictionary:
	if not force and not w.is_night():
		return {}
	var n: int = int(w.get_meta(META_N, 0)) + 1
	w.set_meta(META_N, n)
	var P = w.P
	if P.dead > 0 or count_near(w, P.pos.x, P.pos.z) >= MAX_NEAR:
		return {}
	var hs := haunts(w)
	var best = null
	var bd := HAUNT_R
	for H in hs:
		var d := JS.hypot(float(H.x) - P.pos.x, float(H.z) - P.pos.z)
		if d < bd:
			bd = d
			best = H
	var cx := int(floor(P.pos.x / 50.0))
	var cz := int(floor(P.pos.z / 50.0))
	var p_try := TRY_P if best != null else TRY_P_OPEN
	if not force and h01(n, cx, cz) > p_try:
		return {}
	for k in 8:
		var a := h01(n, k, 1) * TAU
		if best != null: # come out of the haunt's side, towards the player
			a = atan2(float(best.x) - P.pos.x, float(best.z) - P.pos.z) + (h01(n, k, 4) - 0.5) * 1.6
		var d := lerpf(SPAWN_D0, SPAWN_D1, h01(n, k, 2))
		var x: float = P.pos.x + sin(a) * d
		var z: float = P.pos.z + cos(a) * d
		if not _open(w, x, z):
			continue
		var route: Array
		if best != null:
			route = route_around(w, float(best.x), float(best.z), x, z)
		else: # open country: ride past the player's side and on
			var side := a + PI * 0.5
			route = [{"x": P.pos.x + sin(side) * 30.0, "z": P.pos.z + cos(side) * 30.0},
				{"x": P.pos.x - sin(a) * 90.0, "z": P.pos.z - cos(a) * 90.0}]
		var face := atan2(float(route[0].x) - x, float(route[0].z) - z)
		var lead: bool = not leader_alive(w) and w.T >= float(w.get_meta(META_LCD, -1e9)) and h01(n, cx, 7) < LEADER_P
		var size := (3 + int(h01(n, k, 5) * 3.0) % 3) if lead else (2 + int(h01(n, k, 6) * 2.0) % 2)
		var B := spawn_band(w, x, z, size, lead, route, face)
		announce(w, B, lead)
		return B
	return {}


## The world event message (the Heraldo's band: every player; a plain band only nearby).
static func announce(w, B: Dictionary, lead: bool) -> void:
	if lead:
		w.set_meta(META_LCD, w.T + LEADER_CD)
	var txt := MSG_LEADER if lead else MSG_BAND
	w.msg(txt)
	w.fx({"k": "sombra_band", "lead": lead})
	var cn = Coop.of(w)
	if cn != null and lead:
		cn.send_bfx({"k": "sombra_msg", "n": txt})


static func _open(w, x: float, z: float) -> bool:
	if absf(x) > Terrain.HALF - 25 or absf(z) > Terrain.HALF - 25 or JS.hypot(x, z) < Terrain.PLAZA + 30:
		return false
	if Terrain.ground(x, z) < 0.4 or Terrain.slope_at(x, z) > 0.6:
		return false
	return not load("res://scripts/sim/civs.gd").in_safe(w, x, z, 12)
