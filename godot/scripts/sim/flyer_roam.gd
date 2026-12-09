## Vuelo libre de los jefes alados (petición del usuario, no está en la referencia): el wyvern y el Dragón Negro
## ya no se quedan junto a su guarida. Recorren todo el mapa, cazan a los PNJ armados (orcos, goblins, elfos,
## enanos) además de a jugadores y mascotas, y vuelven a posarse en su guarida de vez en cuando.
## Lo llama mobs.gd update_boss (solo el anfitrión simula). Todo va sin tiradas de w.rnd salvo w.r() de la
## simulación, igual que el resto del vuelo (flyers.gd). El combate sigue siendo de flyers.gd.
##
## Mecánica de vuelo (también en combate, por las constantes de flyers.gd):
##  - rumbo con giro limitado (TURN_RATE): describe arcos, no cambia de sentido en seco; la inclinación y
##    el cabeceo del dibujo salen de ese giro y de la subida (dragon_rig.gd / storm_wyvern_rig.gd);
##  - velocidad de crucero que baja en los giros cerrados y en las subidas fuertes, y sube al planear en bajada;
##  - altura sobre el suelo con vista adelantada: sube antes de llegar a una cresta (ridge) y baja a los valles;
##  - ciclo de patrulla: tramo de vuelo -> vuelve a la guarida -> descansa en el suelo -> despega de nuevo.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")

const AGGRO_P := 80.0 # a esta distancia ve a un jugador o mascota
const AGGRO_N := 95.0 # y a un PNJ armado (desde el aire se ve más)
const AGGRO_REST := 45.0 # en el suelo, en su guarida, solo reacciona de cerca
const DROP := 1.7 # suelta a la presa a AGGRO × esto
const SCAN_T := 0.4
const LEASH := 1.0e6 # sin correa: recorre todo el mapa (mobs.gd)
const EDGE := 14.0 # margen del borde del mapa
const CRUISE_H := {"wyvern": 24.0, "dragon_negro": 32.0} # altura de crucero sobre el suelo
const CRUISE_V := {"wyvern": 1.9, "dragon_negro": 1.6} # × MOB.spd
const TURN_RATE := {"wyvern": 1.35, "dragon_negro": 0.72} # rad/s de giro del rumbo
const RIDGE_CLEAR := 16.0 # m por encima de la cresta que tiene delante
const LOOK := [22.0, 48.0, 84.0, 130.0] # m de vista adelantada
const BOUT := [80.0, 140.0] # s de patrulla antes de volver a casa
const REST := [20.0, 38.0] # s de descanso en la guarida
const ARRIVE := 16.0 # m para dar por alcanzado un punto de ruta (en el aire: R_MIN × 1,3, ver arrive_r)
const HUNT_BIAS := 0.6 # prob. de que el siguiente punto de ruta sea cerca de un PNJ
const HOME_R := {"wyvern": 190.0, "dragon_negro": 260.0} # zona de patrulla alrededor de la guarida
const CHASE_LEASH := {"wyvern": 330.0, "dragon_negro": 420.0} # persecución máxima desde casa
const HUNT_R := 70.0 # la fauna solo se caza dentro o cerca del territorio
const HUNGER_RATE := 0.0015 # llega a hambre plena en unos 11 minutos
const HUNGER_AT := 0.68
const FEED_T := 18.0
const WILD_PREY := ["ciervo", "jabali", "lobo", "oso", "caballo"]


## ¿Puede el jefe volador tratar a este PNJ como presa?
static func is_prey(w, e: Dictionary) -> bool:
	if w.has_meta("flyers_off"): # las pruebas de otros sistemas apagan la caza de PNJ
		return false
	if e.dead or e.gone or e.tame or e.boss or e.get("folk", false) or String(e.get("cap", "")) != "":
		return false
	if not NpcAI.is_humanoid(String(e.kind)):
		return false
	return not _safe(w, e.pos.x, e.pos.z)


static func _safe(w, x: float, z: float) -> bool:
	return load("res://scripts/sim/civs.gd").in_safe(w, x, z, 4.0)


static func _home_dist(o: Dictionary, p: Vector3) -> float:
	return Vector2(p.x - float(o.home.x), p.z - float(o.home.z)).length()


static func leash(o: Dictionary) -> float:
	if o.get("fight", false) and o.get("revenge", false):
		return float(CHASE_LEASH[o.kind])
	return float(HOME_R[o.kind]) + (HUNT_R if String(o.get("hstate", "")) == "hunt" else 0.0)


static func _is_wild(e: Dictionary) -> bool:
	return String(e.kind) in WILD_PREY and not e.get("dead", false) and not e.get("gone", false) and not e.get("tame", false) and not e.get("folk", false) and not e.get("boss", false)


static func _nearest_wild(w, o: Dictionary):
	var best = null
	var bd := HUNT_R
	for e in w.ents:
		if not _is_wild(e) or _safe(w, e.pos.x, e.pos.z) or _home_dist(o, e.pos) > float(HOME_R[o.kind]) + HUNT_R:
			continue
		var d := Vector2(e.pos.x - o.pos.x, e.pos.z - o.pos.z).length()
		if d < bd:
			best = e
			bd = d
	return best


## Caza con aviso, muerte de fauna y comida vulnerable en el suelo.
static func hunger(w, o: Dictionary, dt: float, t: float) -> Array:
	var kind := String(o.kind)
	o.hunger = clampf(float(o.get("hunger", 0.35)) + HUNGER_RATE * dt, 0.0, 1.0)
	var H0: Dictionary = o.home
	var home := Vector2(float(H0.x), float(H0.z))
	var gp: Vector3 = o.pos
	var mx := 0.0
	var mz := 0.0
	var sp := 0.0
	var hs := String(o.get("hstate", ""))
	if hs == "eat":
		o.hunt_t = float(o.get("hunt_t", 0.0)) - dt
		o.fh = 0.0
		o.pose = 2 if fmod(float(t), 1.4) < 0.12 else 0 # pulso corto: un bocado que también ven los invitados
		o.st = "swoop" if int(o.pose) == 2 else "walk" # activa el clip bite del rig, sin cambiarlo
		if float(o.hunt_t) <= 0.0:
			o.hstate = ""
			o.hunger = 0.08
			o.pose = 0
		return [0.0, 0.0, 0.0]
	if hs == "strike":
		o.hunt_t = float(o.get("hunt_t", 0.0)) - dt
		o.fh = 0.0
		o.st = "walk"
		o.pose = 1
		if float(o.hunt_t) <= 0.0:
			var prey = w.find_ent(String(o.get("hunt_id", "")))
			if prey != null and _is_wild(prey) and not _safe(w, prey.pos.x, prey.pos.z) and _home_dist(o, prey.pos) <= float(HOME_R[kind]) + HUNT_R:
				load("res://scripts/sim/wildlife.gd").nat_hurt(w, prey, float(prey.hp) + 10.0, 0.0, 0.0, o)
				o.hstate = "eat"
				o.hunt_t = FEED_T
				o.hunger = maxf(float(o.hunger), HUNGER_AT)
				o.pose = 2
				w.fx({"k": "burst", "p": Vector3(gp.x, gp.y + 2.0, gp.z), "c": "#8a0a0a"})
			else:
				o.hstate = ""
		return [0.0, 0.0, 0.0]
	if float(o.hunger) >= HUNGER_AT and not o.fight and hs != "return":
		var prey = _nearest_wild(w, o)
		if prey != null:
			o.hstate = "hunt"
			o.hunt_id = String(prey.id)
			o.st = "walk"
			var d := Vector2(prey.pos.x - gp.x, prey.pos.z - gp.z).length()
			if d < 12.0 and float(o.y) < 3.0:
				o.hstate = "strike"
				o.hunt_t = 0.9
				o.pose = 1
				w.fx({"k": "tele", "x": prey.pos.x, "z": prey.pos.z, "r": 4.0, "d": 0.9, "c": "#ffb33a"})
				return [0.0, 0.0, 0.0]
			var l := maxf(0.01, d)
			var hd := atan2(prey.pos.x - gp.x, prey.pos.z - gp.z)
			o.fh = 0.0 # aterriza junto a la presa antes del mordisco
			return [sin(hd), cos(hd), minf(float(load("res://scripts/data/ref_data.gd").mob(kind).spd) * 0.8, l * 0.8)]
		o.hstate = ""
	# Si no hay fauna a tiro, vuelve dentro del radio doméstico antes de patrullar.
	if _home_dist(o, gp) > float(HOME_R[kind]) and not o.fight:
		o.hstate = "return"
		var hd_home := atan2(home.x - gp.x, home.y - gp.z)
		return [sin(hd_home), cos(hd_home), float(load("res://scripts/data/ref_data.gd").mob(kind).spd) * 0.8]
	if hs == "return":
		o.hstate = ""
	return []


## Representante de un PNJ para el código de flyers.gd, que espera {id, pos, alive}.
static func proxy(e: Dictionary) -> Dictionary:
	return {"id": e.id, "pos": e.pos, "alive": true, "npc": e}


## Jugadores y mascotas (w.targets()) más los PNJ armados a menos de r de c: lo que alcanzan picados y pasadas.
static func targets(w, c: Vector3, r: float) -> Array:
	var a: Array = w.targets()
	for e in w.ents:
		if JS.hypot(e.pos.x - c.x, e.pos.z - c.z) < r and is_prey(w, e):
			a.append(proxy(e))
	return a


## Golpe a un blanco de targets(): un PNJ recibe el daño como cualquier criatura; el resto, como siempre.
static func hit(w, q: Dictionary, d: float, kx: float, kz: float, e: String = "", by = null) -> void:
	if q.has("npc"):
		load("res://scripts/sim/combat.gd").hurt(w, q.npc, d, e, kx, kz, 0.0, by)
	else:
		load("res://scripts/sim/combat.gd").hit_target(w, q, d, kx, kz, e, by)


## Presa del jefe: [blanco | null, distancia]. Manda el daño reciente de un jugador; si no, el jugador o
## mascota más cercano; si no, el PNJ armado más cercano. Mira desde donde está el jefe, no desde su guarida.
static func pick(w, o: Dictionary, H0: Dictionary) -> Array:
	var gp: Vector3 = o.pos
	var resting: bool = String(o.get("rm", {}).get("st", "")) == "rest"
	var ar_p := AGGRO_REST if resting else AGGRO_P
	var ar_n := AGGRO_REST if resting else AGGRO_N
	var keep: Dictionary = o.get("pk", {})
	if w.T < float(o.get("pk_next", 0.0)): # entre barridos conserva la presa mientras siga a tiro
		if keep.is_empty():
			return [null, 1e9]
		var q = _resolve(w, keep)
		if q != null:
			var kd := JS.hypot(q.pos.x - gp.x, q.pos.z - gp.z)
			var kh: Dictionary = o.get("threat", {}).get(String(q.id), {})
			var kr: bool = w.T - float(kh.get("t", -1e9)) < 45.0 and float(kh.get("d", 0.0)) > 0.0
			var kl: float = float(CHASE_LEASH[o.kind]) if kr else float(HOME_R[o.kind])
			if kd < (ar_n if keep.npc else ar_p) * DROP and _home_dist(o, q.pos) <= kl and not _safe(w, q.pos.x, q.pos.z):
				o.revenge = kr
				return [q, kd]
	o.pk_next = w.T + SCAN_T
	var best = null
	var bs := -1e20
	var threat: Dictionary = o.get("threat", {})
	var hostile_races := {}
	var RefData = load("res://scripts/data/ref_data.gd")
	for tid in threat:
		var src = w.find_ent(String(tid))
		if src != null and w.T - float(threat[tid].get("t", -1e9)) < 45.0:
			var race: String = RefData.civ_of(String(src.kind))
			if race != "":
				hostile_races[race] = true
	for q in w.targets():
		if not q.alive or _safe(w, q.pos.x, q.pos.z) or w.cols.cave_at(q.pos.x, q.pos.z, q.pos.y) != null:
			continue
		var d := JS.hypot(q.pos.x - gp.x, q.pos.z - gp.z)
		var hit_t: Dictionary = threat.get(String(q.id), {})
		var age := float(w.T) - float(hit_t.get("t", -1e9))
		var recent := maxf(0.0, float(hit_t.get("d", 0.0)) * (1.0 - age / 45.0)) if age < 45.0 else 0.0
		var ql: float = float(CHASE_LEASH[o.kind]) if recent > 0.0 else float(HOME_R[o.kind])
		if (d > ar_p and recent <= 0.0) or _home_dist(o, q.pos) > ql:
			continue
		var score := (10000.0 + recent * 10.0 - d) if recent > 0 else -d
		if score > bs:
			bs = score
			best = q
	if best != null:
		o.pk = {"id": String(best.id), "npc": false}
		o.revenge = threat.has(String(best.id)) and w.T - float(threat[String(best.id)].get("t", -1e9)) < 45.0
		return [best, JS.hypot(best.pos.x - gp.x, best.pos.z - gp.z)]
	var bd := ar_n
	var pe = null
	for e in w.ents:
		var d := JS.hypot(e.pos.x - gp.x, e.pos.z - gp.z)
		if not is_prey(w, e):
			continue
		var race: String = RefData.civ_of(String(e.kind))
		var grouped: bool = hostile_races.has(race) and race != ""
		var el: float = float(CHASE_LEASH[o.kind]) if grouped else float(HOME_R[o.kind])
		if _home_dist(o, e.pos) > el:
			continue
		if (d < bd or grouped) and (d <= ar_n or grouped):
			if grouped and (pe == null or not hostile_races.has(RefData.civ_of(String(pe.kind)))):
				bd = d
				pe = e
			elif not grouped and d < bd:
				bd = d
				pe = e
	if pe != null:
		o.pk = {"id": String(pe.id), "npc": true}
		o.revenge = hostile_races.has(RefData.civ_of(String(pe.kind)))
		return [proxy(pe), bd]
	o.pk = {}
	o.revenge = false
	return [null, 1e9]


static func _resolve(w, keep: Dictionary):
	if keep.npc:
		var e = w.find_ent(String(keep.id))
		return proxy(e) if e != null and is_prey(w, e) else null
	for q in w.targets():
		if String(q.id) == String(keep.id) and q.alive:
			return q
	return null


## Un fotograma sin presa: patrulla, vuelve a casa, descansa. Devuelve [mx, mz, sp] y fija o.fh, o.st y o.pose.
static func roam(w, o: Dictionary, dt: float, t: float) -> Array:
	var kind := String(o.kind)
	var H0: Dictionary = o.home
	var gp: Vector3 = o.pos
	load("res://scripts/sim/dragon_fire.gd").stop(o) # corta el aliento de una pelea anterior
	o.st = "walk"
	o.pose = 0
	var R: Dictionary = o.get("rm", {})
	if R.is_empty():
		R = {"st": "home", "t": 0.0, "wp": Vector2(H0.x, H0.z), "h": float(o.get("rot_y", 0.0)), "rest": 0.0}
		o.rm = R
	if _home_dist(o, gp) > float(HOME_R[kind]):
		R.st = "home"
	R.t = float(R.t) + dt
	var home := Vector2(H0.x, H0.z)
	var at_home := Vector2(gp.x, gp.z).distance_to(home) < ARRIVE * 0.6
	var def_spd := float(load("res://scripts/data/ref_data.gd").mob(kind).spd)
	var mx := 0.0
	var mz := 0.0
	var sp := 0.0
	match String(R.st):
		"rest":
			# en el suelo de su guarida; el daño que recibe lo despierta (mobs.gd lhit) y sana deprisa
			o.fh = 0.0
			R.rest = float(R.rest) - dt
			o.hp = minf(o.max, o.hp + o.max * 0.08 * dt)
			if float(R.rest) <= 0.0 or w.T - float(o.get("lhit", -1e9)) < 3.0:
				_next(w, o, R)
		"home":
			# de vuelta a la guarida: se acerca, baja y se posa
			var l := Vector2(gp.x, gp.z).distance_to(home)
			var hd := _steer(o, R, home, dt)
			mx = sin(hd)
			mz = cos(hd)
			sp = minf(def_spd * float(CRUISE_V[kind]), maxf(3.0, l * (0.08 if l < 100.0 else 0.9))) if l > 3.0 else 0.0
			o.fh = clampf((l - 10.0) * 0.5, 0.0, _cruise(o, t)) if l < 90.0 else _cruise(o, t)
			if at_home and float(o.y) < 1.0:
				R.st = "rest"
				R.rest = lerpf(REST[0], REST[1], w.r())
				o.vx = 0.0
				o.vz = 0.0
				sp = 0.0
		_:
			var wp: Vector2 = R.wp
			if Vector2(gp.x, gp.z).distance_to(wp) < float(R_MIN[kind]) * 1.3:
				_next(w, o, R)
				wp = R.wp
			var hd := _steer(o, R, wp, dt)
			mx = sin(hd)
			mz = cos(hd)
			var v := def_spd * float(CRUISE_V[kind])
			var climb := float(o.get("fh", 0.0)) - float(o.y)
			v *= 0.85 if climb > 6.0 else (1.18 if climb < -6.0 else 1.0) # sube despacio, planea en bajada
			sp = v
			o.fh = _fh_ahead(o, gp, hd, t)
			if float(R.t) > float(R.bout):
				R.st = "home"
	o.face = atan2(mx, mz) if sp > 0.5 else o.face
	# no se cura al instante: lo hace despacio en vuelo (y deprisa solo al descansar, arriba)
	if String(R.st) != "rest" and w.T - float(o.get("lhit", -1e9)) > 8.0:
		o.hp = minf(o.max, o.hp + o.max * 0.012 * dt)
	return [mx, mz, sp]


## Siguiente punto de ruta: cerca de un PNJ armado o un punto cualquiera del mapa.
static func _next(w, o: Dictionary, R: Dictionary) -> void:
	R.st = "cruise"
	if not R.has("bout") or float(R.t) > float(R.bout):
		R.t = 0.0
		R.bout = lerpf(BOUT[0], BOUT[1], w.r())
	var lim: float = minf(float(HOME_R[o.kind]) * 0.72, Terrain.S / 2.0 - EDGE - 40.0)
	var p := Vector2.ZERO
	var gp: Vector3 = o.pos
	var rmin := float(R_MIN[String(o.kind)])
	var hd0 := float(o.get("fh_h", float(o.get("rot_y", 0.0))))
	# un punto al que pueda llegar con su radio de giro: delante (no más de ~110° de rumbo) y a más de 3 radios
	for k in 10:
		var chosen := false
		if w.r() < HUNT_BIAS:
			var cand: Array = []
			for e in w.ents:
				if is_prey(w, e):
					cand.append(e)
			if not cand.is_empty():
				var e: Dictionary = cand[int(w.r() * cand.size()) % cand.size()]
				if _home_dist(o, e.pos) <= lim:
					p = Vector2(e.pos.x + (w.r() - 0.5) * 40.0, e.pos.z + (w.r() - 0.5) * 40.0)
					chosen = true
		if not chosen:
			var a: float = float(w.r()) * TAU
			var r: float = sqrt(float(w.r())) * lim
			p = Vector2(float(o.home.x) + sin(a) * r, float(o.home.z) + cos(a) * r)
		p.x = clampf(p.x, -Terrain.S / 2.0 + EDGE, Terrain.S / 2.0 - EDGE)
		p.y = clampf(p.y, -Terrain.S / 2.0 + EDGE, Terrain.S / 2.0 - EDGE)
		var dd := Vector2(p.x - gp.x, p.y - gp.z)
		if dd.length() > rmin * 3.0 and absf(wrapf(atan2(dd.x, dd.y) - hd0, -PI, PI)) < 1.9:
			break
	R.wp = p


## Rumbo deseado hacia `to` (rad, 0 = +Z). El giro real lo limita fly_vel (radio mínimo y aceleración angular).
static func _steer(o: Dictionary, R: Dictionary, to: Vector2, _dt: float) -> float:
	var gp: Vector3 = o.pos
	R.h = atan2(to.x - gp.x, to.y - gp.z)
	return float(R.h)


static func _cruise(o: Dictionary, t: float) -> float:
	return float(CRUISE_H[String(o.kind)]) + sin(t * 0.45 + float(o.wob)) * 3.0 # planea suavemente arriba y abajo


## Altura sobre el suelo para sobrevolar la cresta que tiene delante (vista adelantada) con holgura.
static func _fh_ahead(o: Dictionary, gp: Vector3, heading: float, t: float) -> float:
	var g0 := maxf(Terrain.ground(gp.x, gp.z), 0.0)
	var hm := g0
	for dist in LOOK:
		var x: float = gp.x + sin(heading) * float(dist)
		var z: float = gp.z + cos(heading) * float(dist)
		hm = maxf(hm, maxf(Terrain.ground(x, z), 0.0))
	return maxf(_cruise(o, t), hm - g0 + RIDGE_CLEAR)


## Limita la posición dentro del mapa; el resultado se reasigna porque Vector3 es un valor.
static func clamp_map(gp: Vector3) -> Vector3:
	var lim: float = Terrain.S / 2.0 - EDGE
	gp.x = clampf(gp.x, -lim, lim)
	gp.z = clampf(gp.z, -lim, lim)
	return gp


# ======================================================================= dinámica de vuelo
## Giro y aceleración limitados (petición del usuario: antes la velocidad seguía al deseo al instante y cambiaba de
## sentido en seco). El rumbo gira a lo sumo `rate` rad/s (menos a más velocidad: radios de giro amplios), la
## velocidad sube y baja con aceleraciones finitas, y se frena antes de un giro cerrado.
const ACC := {"wyvern": 9.0, "dragon_negro": 5.5} # m/s² de aceleración en crucero
const DEC := {"wyvern": 13.0, "dragon_negro": 8.0} # m/s² de frenada
const BURST_ACC := 32.0 # picados, pasadas y barridos de fuego
const R_MIN := {"wyvern": 30.0, "dragon_negro": 70.0} # m de radio de giro mínimo en crucero
const R_BURST := {"wyvern": 16.0, "dragon_negro": 38.0} # y en picados, pasadas y barridos
const TURN_ACC := {"wyvern": 1.5, "dragon_negro": 0.7} # rad/s² de aceleración angular del giro
const TURN_HOVER := 2.6 # rad/s casi parado
const FAST_ST := ["dive", "swoop", "strafe", "strafe_wind"]
const FACE_FREE := ["walk", "land_done"] # con estos estados el cuerpo mira hacia donde vuela
const CLIMB_UP := {"wyvern": 7.5, "dragon_negro": 5.5} # m/s máximos de subida
const CLIMB_DOWN := {"wyvern": 11.0, "dragon_negro": 8.0}
const BURST_V := 32.0 # m/s en picado


## Velocidad horizontal [x, z] tras un fotograma, yendo hacia (mx, mz) a velocidad `sp`.
## Vuelo con inercia: el radio de giro mínimo es R_MIN (rate = v / R, como un giro inclinado real; picados y barridos
## usan un radio menor) y el giro tiene aceleración angular finita (entra y sale de la curva suave, no en seco).
static func fly_vel(o: Dictionary, mx: float, mz: float, sp: float, dt: float) -> Vector2:
	var kind := String(o.kind)
	var cur := Vector2(float(o.vx), float(o.vz))
	var s := cur.length()
	var burst: bool = FAST_ST.has(String(o.st))
	var h: float = atan2(cur.x, cur.y) if s > 0.8 else float(o.get("fh_h", float(o.get("rot_y", 0.0))))
	var hw := h
	if sp > 0.3 and (absf(mx) + absf(mz)) > 0.001:
		hw = atan2(mx, mz)
	var err := wrapf(hw - h, -PI, PI)
	var rmin: float = float(R_BURST[kind]) if burst else float(R_MIN[kind])
	var rate: float = lerpf(TURN_HOVER, s / rmin, smoothstep(2.0, 9.0, s))
	if s < 0.8 and sp > 0.3:
		h = hw # arranca de parado ya mirando hacia donde va
		err = 0.0
	# giro con aceleración angular: se acerca al rumbo deseado y frena el giro antes de llegar
	var w_cur := float(o.get("fh_w", 0.0))
	var w_want := clampf(err * 2.2, -rate, rate)
	var wa := float(TURN_ACC[kind]) * (2.2 if burst else 1.0)
	w_cur += clampf(w_want - w_cur, -wa * dt, wa * dt)
	h += w_cur * dt
	o.fh_w = w_cur
	var a: float = BURST_ACC if burst else float(ACC[kind])
	var d: float = BURST_ACC if burst else float(DEC[kind])
	if not burst and float(o.get("fh", 0.0)) > float(o.y) + 1.0:
		sp = minf(sp, 3.0 + float(o.y) * 1.5) # al despegar gana altura antes de coger velocidad (cuesta arriba rozaba el suelo)
	elif not burst and float(o.get("fh", 0.0)) <= 0.5 and float(o.y) < 8.0:
		sp = minf(sp, 1.5 + float(o.y) * 1.5) # al posarse frena con la altura: toca el suelo despacio, sin patinar
	var ns := s + clampf(sp - s, -d * dt, a * dt)
	o.fh_h = h
	return Vector2(sin(h), cos(h)) * maxf(ns, 0.0)


const CRUISE_MIN := 4.0


## Altura sobre el suelo tras un fotograma. Se integra la altura en el MUNDO (o.wy), no sobre el suelo: antes la altura
## relativa copiaba cada bache del terreno y el cuerpo daba saltos verticales (y el cabeceo y el aleteo saltaban con él).
## El objetivo (o.fh, sobre el suelo de aquí) se suaviza con velocidad limitada (FH_RATE): la vista adelantada de las
## crestas podía subirlo 60 m de golpe. Velocidad vertical con aceleración finita; en picado (FAST_ST) cae casi libre.
const VACC := {"wyvern": 4.5, "dragon_negro": 3.0} # m/s² de aceleración vertical
const FH_RATE := 9.0 # m/s máximos de cambio del objetivo de altura (fuera de picados)
static func fly_y(o: Dictionary, dt: float, _climb: float, gp = null) -> float:
	var kind := String(o.kind)
	var g := 0.0
	if gp != null:
		g = maxf(Terrain.ground(gp.x, gp.z), 0.0)
	var wy := float(o.get("wy", g + float(o.y)))
	if absf(wy - (g + float(o.y))) > 30.0: # reaparición o teletransporte: sin arrastrar la altura vieja
		wy = g + float(o.y)
	var burst: bool = FAST_ST.has(String(o.st))
	var fh := float(o.get("fh", 0.0))
	var fs := float(o.get("fh_s", fh))
	fs = fh if burst or fh <= 0.0 else fs + clampf(fh - fs, -FH_RATE * dt, FH_RATE * dt)
	o.fh_s = fs
	# sigue al suelo suavizado (~0,5 s): acompaña valles y lomas sin copiar cada bache
	var gs := float(o.get("gs", g))
	gs = g if absf(gs - g) > 30.0 else lerpf(gs, g, 1.0 - exp(-2.0 * dt))
	o.gs = gs
	var want := gs + fs
	if fs <= 3.0 and gp != null: # a ras del suelo (posarse, pasadas): el suelo real y el de medio segundo más allá
		var gn := maxf(Terrain.ground(gp.x + float(o.get("vx", 0.0)) * 0.5, gp.z + float(o.get("vz", 0.0)) * 0.5), 0.0)
		want = maxf(maxf(gs, g), gn) + fs
	if not burst and fs > 3.0 and gp != null:
		# vista adelantada por la velocidad (1-3 s): sube antes de la loma en vez de rozarla al llegar (también en combate)
		for k in [1.0, 2.0, 3.0]:
			var ga := maxf(Terrain.ground(gp.x + float(o.get("vx", 0.0)) * k, gp.z + float(o.get("vz", 0.0)) * k), 0.0)
			want = maxf(want, ga + fs * 0.75)
	var up: float = BURST_V if burst else float(CLIMB_UP[kind])
	var down: float = BURST_V if burst else float(CLIMB_DOWN[kind])
	var vt := clampf((want - wy) * (1.6 if burst else 0.8), -down, up)
	var vy := float(o.get("fh_v", 0.0))
	var a: float = float(VACC[kind]) * (9.0 if burst else 1.0)
	vy += clampf(vt - vy, -a * dt, a * dt)
	wy += vy * dt
	if wy < g: # el suelo sube más deprisa de lo que sube él: se apoya sin hundirse
		wy = g
		vy = maxf(vy, 0.0)
	o.fh_v = vy
	o.wy = wy
	return wy - g
