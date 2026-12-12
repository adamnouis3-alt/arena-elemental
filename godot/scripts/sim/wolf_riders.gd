## Jinetes de lobo: orcos sobre lobos corruptos (petición del usuario; no está en la referencia).
## Tipo en scripts/data/wolf_kinds.gd, modelo en scripts/game/corrupted_wolf_rig.gd, asiento en
## scripts/game/wolf_rider_visual.gd.
##
## Dos entidades enlazadas, como la caballería enana (boar_riders.gd), con campos propios para no mezclarse:
## el lobo (o.wrider = id del jinete) y el jinete (o.wrides = id del lobo).
##  - El lobo lleva el movimiento (ai(), llamado por mobs.gd): patrulla en anillo alrededor de su campamento. En combate
##    alterna dos ataques: una pasada a la carrera dejando al enemigo a su derecha (el lado de la espada) y un salto
##    con mordisco de frente. Sin jinete solo muerde.
##  - El jinete montado (rider_tick, en lugar de su IA) va en la silla y lanza el tajo cuando la pasada lo va a poner a
##    REACH m. Ataca a jugadores, mascotas y razas enemigas (race_wars.gd); a estas el tajo les corta la cabeza al
##    rematar (dismember.gd; los jugadores nunca pierden miembros).
##  - links(): si el lobo muere, el jinete cae y sigue a pie; si cae el jinete, el lobo queda suelto.
##  - Aparición (solo anfitrión): patrullas junto a las fortalezas orcas.
##  - Co-op: los clientes no simulan; client_links() deduce las parejas por la posición (sin campos nuevos en la red).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Dismember := preload("res://scripts/sim/dismember.gd")

const WOLF := "lobo_corrupto"
const RIDERS := {"orco": "orco"} # raza del campamento → tipo de jinete
const SEAT_Y := 1.57 # m: lomo del lobo (corrupted_wolf_rig.gd SEAT × MODEL_SCALE)
const SEAT_Z := -0.07
const HIP := {"orco": 0.95} # altura de la cadera del jinete
# aparición
const CHECK := 6.0
const NEAR := 130.0
const PER_CAMP := 2
const RESPAWN := 150.0
const RING := 22.0
const META_T := "wolfr_t"
const META_CD := "wolfr_camp_cd"
const META_N := "wolfr_n"
# movimiento (m/s, rad/s)
const WALK := 2.4
const TROT := 5.5
const RUN := 10.0
const ACCEL := 11.0 # m/s²
const BRAKE := 18.0
const TURN_SLOW := 4.6 # girando parado
const TURN_FAST := 2.6 # a la carrera: describe arcos
const SIGHT := 30.0
const LEASH := 95.0
const SPACE := 3.4 # m entre lobos
const PASS_OFF := 1.5 # m: en la pasada apunta a este lado del enemigo
const AWAY_T := 0.9 # s alejándose antes de volver
const GIVE_UP := 4.5 # s sin lograr la pasada: va a morder
# golpes
const BITE_REACH := 1.6 # además de su radio
const BITE_T := 0.55 # lo que dura el salto
const BITE_HIT := 0.16 # cuándo cierra las fauces (wolf_rig.gd)
const REACH := 2.8
const WIND := 0.42 # carga del tajo
const SLASH_MOB := 2.5 # el tajo desde la silla contra otras criaturas
const BEHEAD_AT := 0.35 # si las deja por debajo de esta vida, remata
# voz (voice_lines.gd): grito al entrar en combate y charla en la patrulla
const SHOUTS := ["¡Aplastadlos!", "¡Carne fresca!", "¡A por él!", "¡Tu cabeza será mi trofeo!"]
const CHAT := ["Mi lobo huele sangre.", "Los lobos no han comido hoy.", "Los goblins no montan. Se caen.", "¡Por el caudillo!",
	"Marchad, gusanos.", "Cuando caiga la fortaleza, el botín será nuestro."]
const HEAR := 36.0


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


static var _c_wars = null


static func _wars():
	if _c_wars == null:
		_c_wars = load("res://scripts/sim/race_wars.gd")
	return _c_wars


static func is_wolf(o: Dictionary) -> bool:
	return String(o.get("kind", "")) == WOLF


static func seated(o: Dictionary) -> bool:
	return String(o.get("wrides", "")) != ""


## mobs.gd: la IA propia del lobo (ni domado ni preso).
static func drives(o: Dictionary) -> bool:
	return is_wolf(o) and not o.get("tame", false) and not o.get("boss", false) and String(o.get("cap", "")) == ""


static func rider_of(w, m: Dictionary):
	var id := String(m.get("wrider", ""))
	if id == "":
		return null
	var r = w.find_ent(id)
	if r == null or r.gone or String(r.get("wrides", "")) != String(m.id):
		return null
	return r


## Dónde está la entidad del jinete mientras va montado: la silla menos la altura de su cadera.
static func seat_pos(m: Dictionary, r: Dictionary) -> Vector3:
	var vs := float(m.get("vscale", 1.0))
	var ry := float(m.rot_y)
	var p: Vector3 = m.pos
	var hip := float(HIP.get(String(r.kind), 0.8)) * float(r.get("vscale", 1.0))
	return Vector3(p.x + sin(ry) * SEAT_Z * vs, p.y + SEAT_Y * vs - hip, p.z + cos(ry) * SEAT_Z * vs)


static func link(m: Dictionary, r: Dictionary) -> void:
	m.wrider = r.id
	r.wrides = m.id
	r.pos = seat_pos(m, r)
	r.rot_y = m.rot_y


## Un lobo con su jinete en (x, z). Devuelve [lobo, jinete].
static func spawn_pair(w, x: float, z: float, rider_kind: String, lvl: int = 0, camp: int = -1) -> Array:
	var opt := {"lvl": lvl} if lvl > 0 else {}
	var m: Dictionary = _mobs().mk_mob(w, WOLF, x, z, null, opt)
	var r: Dictionary = _mobs().mk_mob(w, rider_kind, x, z, null, {"lvl": int(m.lvl)})
	m.hd = m.rot_y
	if camp >= 0:
		m.wcamp = camp
	link(m, r)
	return [m, r]


# ======================================================================= por paso
## world.gd sim(): todos. Anfitrión: parejas y patrullas. Cliente: parejas por posición.
static func tick(w, dt: float) -> void:
	if not Coop.auth(w):
		client_links(w)
		return
	links(w)
	if w.P.adm.noai or not w.spawning:
		return
	var t: float = float(w.get_meta(META_T, 4.0)) - dt
	if t > 0:
		w.set_meta(META_T, t)
		return
	w.set_meta(META_T, CHECK)
	try_patrols(w)


static func links(w) -> void:
	for o in w.ents:
		if o.gone:
			continue
		if seated(o):
			var m = w.find_ent(String(o.wrides))
			if m == null or m.gone or m.tame or String(m.get("cap", "")) != "" or String(m.get("wrider", "")) != String(o.id) \
					or String(o.get("cap", "")) != "":
				dismount(w, o, m)
		elif is_wolf(o) and String(o.get("wrider", "")) != "" and rider_of(w, o) == null:
			o.erase("wrider")


static func dismount(w, r: Dictionary, m) -> void:
	r.erase("wrides")
	var side := 1.0 if _npc().hrand(r, 43) < 0.5 else -1.0
	var ry := float(r.rot_y)
	var x: float = r.pos.x + cos(ry) * 1.2 * side
	var z: float = r.pos.z - sin(ry) * 1.2 * side
	var held := String(r.get("cap", "")) != ""
	r.pos = Vector3(x, w.ground_at(x, z, float(r.pos.y)), z)
	if held: # noqueado en la silla: el cuerpo queda en el suelo, junto al lobo
		for c in load("res://scripts/sim/capture.gd").captives(w):
			if String(c.get("id", "")) == String(r.id):
				c.pos = r.pos
	else:
		r.y = 0.9 # cae de la silla (gravedad de mobs.gd)
		r.vy = 2.5
		r.kx = cos(ry) * 3.0 * side
		r.kz = -sin(ry) * 3.0 * side
		r.angry = maxf(float(r.angry), 15.0)
	r.pend = 0.0
	if m != null and String(m.get("wrider", "")) == String(r.id):
		m.erase("wrider")


## Co-op, invitado: la copia del jinete va a la altura de la silla, justo sobre su lobo.
static func client_links(w) -> void:
	var wolves: Array = []
	for o in w.ents:
		if is_wolf(o) and not o.gone:
			wolves.append(o)
			o.erase("wrider")
	if wolves.is_empty():
		return
	for o in w.ents:
		if not RIDERS.values().has(String(o.get("kind", ""))) or o.gone:
			continue
		o.erase("wrides")
		for m in wolves:
			if String(m.get("wrider", "")) != "":
				continue
			var dy: float = o.pos.y - m.pos.y
			if JS.hypot(o.pos.x - m.pos.x, o.pos.z - m.pos.z) < 0.8 and dy > 0.3 and dy < 2.0:
				m.wrider = o.id
				o.wrides = m.id
				break


# ======================================================================= la IA del lobo
## mobs.gd update_mobs: devuelve [mx, mz, velocidad, mirar_al_objetivo].
static func ai(w, o: Dictionary, dt: float, _t: float) -> Array:
	var def: Dictionary = Ref.mob(WOLF)
	var r = rider_of(w, o)
	if o.get("hd") == null:
		o.hd = float(o.rot_y)
	if float(o.pose_t) > 0.0:
		o.pose_t = maxf(0.0, float(o.pose_t) - dt)
		if o.pose_t <= 0.0:
			o.pose = 0
	var q = target_of(w, o, r, dt)
	var d := JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z) if q != null else 1e9
	var home = o.get("home")
	var hd_home := 0.0
	if home != null:
		hd_home = JS.hypot(float(home.x) - o.pos.x, float(home.z) - o.pos.z)
	var angry: bool = float(o.angry) > 0 or (r != null and float(r.angry) > 0)
	var engaged: bool = q != null and (d < SIGHT or (angry and d < SIGHT * 1.7))
	if engaged and home != null and hd_home > LEASH and not angry:
		engaged = false
	if engaged:
		o.angry = maxf(float(o.angry), 4.0)
		if r != null:
			r.angry = maxf(float(r.angry), 4.0)
		return _hunt(w, o, r, q, d, def, dt)
	o.lunge = 0.0
	o.wst = "in"
	o.wst_t = 0.0
	if o.has("goto") and r != null: # en batalla: hacia donde manda la compañía (human_army.gd)
		var g: Vector2 = o.goto
		var gd := JS.hypot(g.x - o.pos.x, g.y - o.pos.z)
		return _steer(w, o, atan2(g.x - o.pos.x, g.y - o.pos.z), TROT if gd > 4.0 else 0.0, dt)
	if home != null:
		var ring := float(o.get("pring", RING + 20.0))
		if hd_home > ring + 30.0: # se alejó peleando: vuelve
			return _steer(w, o, atan2(float(home.x) - o.pos.x, float(home.z) - o.pos.z), TROT, dt)
		var ang := atan2(o.pos.x - float(home.x), o.pos.z - float(home.z)) + 0.4 * float(o.get("pdir", 1.0))
		return _steer(w, o, atan2(float(home.x) + sin(ang) * ring - o.pos.x, float(home.z) + cos(ang) * ring - o.pos.z), WALK, dt)
	# suelto: paseos cortos y pausas
	o.wt = float(o.get("wt", 0.0)) - dt
	if o.wt <= 0:
		o.wt = 2.0 + w.r() * 4.0
		o.wh = w.r() * TAU
		o.wmove = w.r() < 0.45
	if o.wmove:
		return _steer(w, o, float(o.wh), WALK, dt)
	return _steer(w, o, float(o.hd), 0.0, dt)


## A quién persigue la pareja: jugador o mascota, o (con jinete) un guerrero de una raza enemiga que esté más a mano.
static func target_of(w, o: Dictionary, r, dt: float):
	var tf: Array = _mobs().target_for(w, o)
	var q = tf[0]
	if r != null:
		var e = _wars().enemy_for(w, r, dt, SIGHT, o.pos)
		if e != null and (q == null or JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) + 4.0 < float(tf[1])):
			return e
	return q


## El combate: pasada de lado ("in", sin wbite), salto con mordisco (wbite o sin jinete) y alejarse ("away").
static func _hunt(w, o: Dictionary, r, q: Dictionary, d: float, def: Dictionary, dt: float) -> Array:
	var to_q := atan2(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
	if float(o.get("lunge", 0.0)) > 0.0:
		return _lunge(w, o, r, q, d, def, dt)
	o.wst_t = float(o.get("wst_t", 0.0)) + dt
	if String(o.get("wst", "in")) == "away":
		if (float(o.wst_t) >= AWAY_T and d > 7.0) or float(o.wst_t) > AWAY_T * 2.5:
			o.wst = "in"
			o.wst_t = 0.0
		else:
			return _steer(w, o, float(o.hd) if d > 5.0 else to_q + PI, RUN * 0.85, dt)
	if r == null or bool(o.get("wbite", false)):
		var front := absf(JS.wrap_a(to_q - float(o.rot_y))) < 0.9
		if d < float(o.r) + BITE_REACH + 0.8 and front and float(o.atk) <= 0.0 and absf(q.pos.y - o.pos.y) < 2.0:
			o.lunge = BITE_T
			o.bit = false
			o.atk = float(def.cd)
			o.pose = 1
			o.pose_t = BITE_T
			o.vy = 3.0 # saltito (gravedad de mobs.gd)
			return _lunge(w, o, r, q, d, def, dt)
		if d < float(o.r) + 1.2: # encima y recargando: planta las patas y encara
			o.hd = to_q
			o.face = to_q
			o.wspd = 0.0
			return [sin(to_q), cos(to_q), 0.0, true]
		return _steer(w, o, to_q, RUN if d > 8.0 else TROT, dt)
	# pasada: deja al enemigo a su derecha, que es donde va la espada
	var behind: bool = sin(float(o.hd)) * (q.pos.x - o.pos.x) + cos(float(o.hd)) * (q.pos.z - o.pos.z) < -0.5
	if (behind and d < 7.0) or float(o.wst_t) > GIVE_UP:
		o.wst = "away"
		o.wst_t = 0.0
		o.wbite = true
		return _steer(w, o, float(o.hd), RUN, dt)
	var ax: float = q.pos.x + cos(to_q) * PASS_OFF # +X local = izquierda del lobo
	var az: float = q.pos.z - sin(to_q) * PASS_OFF
	var a := atan2(ax - o.pos.x, az - o.pos.z)
	return _steer(w, o, float(o.hd) if d < 3.5 else a, RUN, dt)


## El salto con las fauces por delante; el daño llega cuando se cierran.
static func _lunge(w, o: Dictionary, r, q: Dictionary, d: float, def: Dictionary, dt: float) -> Array:
	o.lunge = maxf(0.0, float(o.lunge) - dt)
	var to_q := atan2(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
	o.hd = to_q
	o.face = to_q
	var gone := BITE_T - float(o.lunge)
	if not bool(o.get("bit", false)) and gone >= BITE_HIT:
		o.bit = true
		if d < float(o.r) + BITE_REACH + 0.7 and absf(q.pos.y - o.pos.y) < 2.0:
			_bite(w, o, r, q, def)
	if float(o.lunge) <= 0.0 and r != null: # muerde y se aparta para otra pasada
		o.wst = "away"
		o.wst_t = 0.0
		o.wbite = false
	var sp := RUN * 0.7 if gone < BITE_HIT + 0.05 and d > float(o.r) + 0.8 else 0.0
	o.wspd = sp
	return [sin(to_q), cos(to_q), sp, true]


## Gira el rumbo hacia `a` y acelera o frena hacia `spd`: sin pisar a otros lobos ni meterse en el agua.
static func _steer(w, o: Dictionary, a: float, spd: float, dt: float) -> Array:
	if spd > 0.0:
		var v := Vector2(sin(a), cos(a))
		for e in w.ents:
			if e != o and is_wolf(e) and not e.gone:
				var away := Vector2(o.pos.x - e.pos.x, o.pos.z - e.pos.z)
				var l := away.length()
				if l < SPACE and l > 0.01:
					v += away / l * (SPACE - l) / SPACE * 1.6
		a = _dry(o, atan2(v.x, v.y))
	var cur := float(o.get("wspd", 0.0))
	var turn := lerpf(TURN_SLOW, TURN_FAST, clampf(cur / RUN, 0.0, 1.0))
	var da := JS.wrap_a(a - float(o.hd))
	o.hd = float(o.hd) + clampf(da, -turn * dt, turn * dt)
	var want := spd * lerpf(1.0, 0.45, clampf((absf(da) - 0.5) / 2.0, 0.0, 1.0)) # frena en las curvas cerradas
	cur = move_toward(cur, want, (ACCEL if want > cur else BRAKE) * dt)
	o.wspd = cur
	return [sin(o.hd), cos(o.hd), cur, false]


static func _dry(o: Dictionary, a: float) -> float:
	if Terrain.ground(o.pos.x, o.pos.z) < 0.2: # ya está en el agua: sigue
		return a
	for off in [0.0, 0.6, -0.6, 1.2, -1.2, 2.0, -2.0]:
		var h: float = a + off
		if Terrain.ground(o.pos.x + sin(h) * 5.0, o.pos.z + cos(h) * 5.0) > 0.2:
			return h
	return a + PI


static func _bite(w, o: Dictionary, r, q: Dictionary, def: Dictionary) -> void:
	var dx: float = q.pos.x - o.pos.x
	var dz: float = q.pos.z - o.pos.z
	var l := maxf(0.01, JS.hypot(dx, dz))
	var dm: float = float(o.dm) if float(o.get("dm", 0.0)) > 0 else float(def.dmg)
	if q.has("kind"): # criatura de una raza enemiga: la baja cuenta para el jinete (race_wars.gd)
		if r != null:
			_wars().strike(w, r, q, dm * 1.6, dx / l, dz / l)
		return
	_combat().hit_target(w, q, dm, dx / l * 2.4, dz / l * 2.4, "", o)


# ======================================================================= el jinete en la silla
## mobs.gd update_mobs, en lugar de su IA: pegado a la silla, golpea a quien la marcha vaya a poner al alcance.
static func rider_tick(w, o: Dictionary, dt: float, _t: float) -> void:
	var m = w.find_ent(String(o.wrides))
	if m == null or m.gone:
		return # links() lo desmonta
	o.pos = seat_pos(m, o)
	o.rot_y = m.rot_y
	o.face = m.rot_y
	o.vx = 0.0
	o.vz = 0.0
	o.kx = 0.0
	o.kz = 0.0
	o.y = 0.0
	o.vy = 0.0
	o.mv = 0.0
	_voice(w, o, float(m.angry) > 0, dt)
	o.eng = float(m.angry) > 0
	o.sw = maxf(0.0, float(o.get("sw", 0.0)) - dt * 2.2)
	var def: Dictionary = Ref.mob(String(o.kind))
	if float(o.get("pend", 0.0)) > 0.0:
		o.pend = float(o.pend) - dt
		if o.pend <= 0.0:
			_strike(w, o, def)
	elif float(o.atk) <= 0.0 and (int(o.get("parts", 0)) & 2) == 0:
		var s: Array = _slash_target(w, o, m)
		if not s.is_empty():
			o.ptg = String(s[0].id)
			o.pend = float(s[1])
	o.wind = maxf(0.0, float(o.get("pend", 0.0)))
	o.af = _npc().AF_WIND if float(o.wind) > 0 else 0
	o.pose = 1 if float(o.sw) > 0.05 else 0


static func _voice(w, o: Dictionary, fighting: bool, dt: float) -> void:
	o.talk_t = float(o.get("talk_t", 4.0 + 8.0 * _npc().hrand(o, 61))) - dt
	var started := fighting and not bool(o.get("fighting", false))
	o.fighting = fighting
	if not started and (fighting or o.talk_t > 0.0):
		return
	if JS.hypot(w.P.pos.x - o.pos.x, w.P.pos.z - o.pos.z) > HEAR:
		return
	o.talk_n = int(o.get("talk_n", 0)) + 1
	var pool: Array = SHOUTS if started else CHAT
	_wars().say(w, o, pool[absi(hash([String(o.id), o.talk_n])) % pool.size()])
	o.talk_t = 9.0 + 8.0 * _npc().hrand(o, 62 + int(o.talk_n))


## [objetivo, segundos hasta el golpe] o []: el más cercano de los que quedarán a REACH m dentro de la carga.
static func _slash_target(w, o: Dictionary, m: Dictionary) -> Array:
	var v := Vector2(float(m.vx), float(m.vz))
	var all: Array = []
	for q in w.targets():
		if q.alive:
			all.append(q)
	var fac: String = _wars().fac_of(o)
	for e in w.ents:
		if not e.gone and not e.dead and absf(e.pos.x - o.pos.x) < 9.0 and absf(e.pos.z - o.pos.z) < 9.0 \
				and _wars().hostile(fac, _wars().fac_of(e)) and _wars()._target_ok(e) and String(e.get("cap", "")) == "":
			all.append(e)
	var out: Array = []
	var bd := 1e9
	for q in all:
		var rel := Vector2(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
		var t := clampf(rel.dot(v) / v.length_squared(), 0.0, WIND) if v.length_squared() > 1.0 else WIND
		if (rel - v * t).length() < REACH and rel.length() < bd and absf(q.pos.y - o.pos.y) < 2.5:
			bd = rel.length()
			out = [q, maxf(0.24, t)]
	return out


static func _strike(w, o: Dictionary, def: Dictionary) -> void:
	o.pend = 0.0
	o.sw = 1.0
	o.atk = float(def.cd)
	var id := String(o.get("ptg", ""))
	var q = null
	for c in w.targets():
		if String(c.id) == id and c.alive:
			q = c
	if q == null:
		q = w.find_ent(id)
		if q == null or q.gone or q.dead:
			return
	var dx: float = q.pos.x - o.pos.x
	var dz: float = q.pos.z - o.pos.z
	var l := JS.hypot(dx, dz)
	if l > REACH + 0.8 or not load("res://scripts/sim/reach.gd").vertical_ok(o, q, 1.0):
		return
	l = maxf(l, 0.01)
	var dm: float = float(o.dm) if float(o.get("dm", 0.0)) > 0 else float(def.dmg)
	if q.has("kind"):
		cleave(w, o, q, dm * SLASH_MOB, dx / l, dz / l)
	else:
		_combat().hit_target(w, q, dm, dx / l * 1.6, dz / l * 1.6, "", o)


## Tajo desde la silla contra una criatura: si la remata, a los humanoides les vuela la cabeza (dismember.gd).
static func cleave(w, o: Dictionary, e: Dictionary, dmg: float, nx: float, nz: float) -> void:
	var neck: bool = _npc().is_humanoid(String(e.kind)) and not e.get("boss", false) and not e.get("tame", false)
	if neck and float(e.hp) - dmg <= float(e.max) * BEHEAD_AT and not load("res://scripts/sim/duel.gd").shield_up(e, o.pos):
		dmg = float(e.hp) + 1.0
	_wars().strike(w, o, e, dmg, nx, nz)
	if neck and float(e.hp) <= 0.0 and Dismember.enabled:
		Dismember.sever(w, e, Dismember.HEAD, o.pos)


# ======================================================================= patrullas
static func camp_race(c: Dictionary) -> String:
	var civ := String(c.get("civ", ""))
	return civ if RIDERS.has(civ) else ""


static func try_patrols(w) -> Array:
	var out: Array = []
	var cd: Dictionary = w.get_meta(META_CD, {})
	var n: int = int(w.get_meta(META_N, 0)) + 1
	w.set_meta(META_N, n)
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		if camp_race(c) == "" or c.get("cleared", false):
			continue
		if not _player_near(w, float(c.x), float(c.z), NEAR):
			continue
		var have := camp_riders(w, i)
		if have >= PER_CAMP or w.T < float(cd.get(str(i), -1e9)):
			continue
		cd[str(i)] = w.T + RESPAWN
		out.append_array(spawn_patrol(w, i, PER_CAMP - have, n))
	w.set_meta(META_CD, cd)
	return out


static func _player_near(w, x: float, z: float, r: float) -> bool:
	for q in w.plist():
		if (q.alive or q.get("unseen", false)) and JS.hypot(q.pos.x - x, q.pos.z - z) < r: # invisible también cuenta para aparecer
			return true
	return false


static func camp_riders(w, i: int) -> int:
	var k := 0
	for o in w.ents:
		if is_wolf(o) and not o.gone and not o.tame and int(o.get("wcamp", -1)) == i:
			k += 1
	return k


## `size` jinetes en fila en el anillo del campamento `i`. Devuelve lobos y jinetes seguidos.
## Las tiradas son hash, no w.rnd (mk_mob ya hace las suyas).
static func spawn_patrol(w, i: int, size: int, n: int = 0) -> Array:
	var out: Array = []
	var c: Dictionary = w.camps[i]
	var race := camp_race(c)
	if race == "":
		return out
	var ring := float(c.get("R", 24.0)) + RING
	var lvl := maxi(1, int(c.get("lvl", 10)) - 4)
	var pdir := 1.0 if _h01(n, i, 5) < 0.5 else -1.0
	for k in 8:
		var a := _h01(n, i, 10 + k) * TAU
		if not _open(w, float(c.x) + sin(a) * ring, float(c.z) + cos(a) * ring):
			continue
		for j in size:
			var aj := a - pdir * j * 4.0 / ring # en fila, a 4 m
			var pr := spawn_pair(w, float(c.x) + sin(aj) * ring, float(c.z) + cos(aj) * ring, String(RIDERS[race]), lvl, i)
			var m: Dictionary = pr[0]
			m.home = {"x": float(c.x), "z": float(c.z)}
			m.pring = ring
			m.pdir = pdir
			m.hd = aj + PI * 0.5 * pdir
			m.rot_y = m.hd
			link(m, pr[1])
			out.append_array(pr)
		return out
	return out


static func _h01(a: int, b: int, c: int) -> float:
	return float(absi(hash([a, b, c, 9341])) % 100003) / 100003.0


static func _open(w, x: float, z: float) -> bool:
	if absf(x) > Terrain.HALF - 20 or absf(z) > Terrain.HALF - 20:
		return false
	if Terrain.ground(x, z) < 0.3 or Terrain.slope_at(x, z) > 0.7:
		return false
	return not load("res://scripts/sim/civs.gd").in_safe(w, x, z, 8)
