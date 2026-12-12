## Vida propia de los PNJ (petición del usuario; no está en la referencia): cada guerrero de un campamento, de
## una banda orca o un jinete enano tiene hambre, sed, cansancio y ambición, y elige qué hacer por utilidad
## (npc_needs.gd): beber en el agua (o del barril del campamento si no hay agua cerca), cazar ciervos y jabalíes
## de verdad (Wildlife.nat_hurt: sin XP para el jugador), despiezar la carroña y asar la carne en el fuego,
## descansar sentado junto al fuego, dormir de noche (pose AF_SLEEP de npc_ai.gd; un vigía de cada pocos queda
## despierto; dormidos ven mucho menos: npc_ai.gd sight), patrullar a pie, faenas en el campamento, volver a casa
## y unirse a las incursiones de su raza (race_wars.gd).
##
## CONTROL: mobs.gd update_mobs llama a ctl() para toda entidad con o.lf (o con m.ltie: monturas, o spy/emis/
## braid: agentes de spy_ops.gd). Mientras el PNJ está tranquilo (sin sospecha ni alerta de npc_ai.gd, sin ira,
## sin huir, sin pelea de race_wars) devuelve [mx, mz, velocidad, mirar] y su IA propia no corre; en cuanto algo
## le alarma, ctl() devuelve null (se despierta si dormía) y vuelven goblin_ai / npc_ai / duel_ai.
## DECISIONES: tick() (world.gd, cada paso, solo anfitrión) reparte las decisiones con presupuesto por fotograma
## (DECIDE_BUDGET decisiones y TIME_BUDGET_US µs): cada PNJ decide cada DECIDE_T s cuando acaba un objetivo.
## Las necesidades se ponen al día de golpe al decidir (npc_needs.gd decay), no cada fotograma.
## MONTURAS (mounts_common.gd): los jinetes se bajan para beber, descansar, dormir de noche junto a la montura
## atada, patrullar a pie llevándola de las riendas, pelear en sitios estrechos (el jabalí atascado o el enemigo
## entre paredes) y registrar los cuerpos tras una pelea; luego vuelven a subir.
## AMBICIÓN: VETERANOS con nombre (no tolkienianos: sílabas propias y lista negra) por campamento de cada raza;
## cuando el campamento está poblado uno de sus guerreros lleva el nombre y el nivel del veterano. Los fuertes
## salen a cazar jefes (Lobo Alfa, Titán de Magma, Wyvern de Tormenta) y osos: de cerca de verdad (golpes al
## jefe sin XP para el jugador; el jefe devuelve los golpes y no se cura mientras le cazan: hook en mobs.gd
## update_boss), de lejos en abstracto con una probabilidad (poder del grupo frente al jefe). Ganan XP y suben de
## nivel (Mobs.mob_stats), como mucho LVL_GAIN_MAX niveles y con XP creciente (npc_needs.gd xp_need). Noticias
## en el HUD (race_wars.gd news): «X ha cazado al Lobo Alfa y se ha vuelto más fuerte», «Ha caído X…».
## LEJOS de los jugadores (campamentos sin poblar) todo es abstracto a ritmo ABS_T: despensa de cada campamento,
## cacerías que dan comida, ambición de los veteranos y cacerías de jefes; spy_ops.gd (agenda espectral) también.
## GUARDADO (save_game.gd sección "life"): veteranos, despensas, cacerías de jefes y spy_ops; nada de las
## entidades. CO-OP: solo el anfitrión simula; las noticias llegan a los clientes por race_wars.gd.
## Azar: nunca w.rnd: todo hash de ids y contadores (npc_ai.gd hrand).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Needs := preload("res://scripts/sim/npc_needs.gd")
const Mounts := preload("res://scripts/sim/mounts_common.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")

const SPY := "res://scripts/sim/spy_ops.gd"
const RW := "res://scripts/sim/race_wars.gd"

# ---- ritmos y presupuesto
const DECIDE_T := 3.0
const DECIDE_BUDGET := 6
const TIME_BUDGET_US := 1200
const SLOW_T := 1.0
const ABS_T := 6.0
const MAX_FAIL := 3
# ---- movimiento
const WALK := 2.4
const ELF_STROLL := 0.9
const STROLL := 1.7
const STUCK_T := 7.0
const GOAL_MAX := {"drink": 90.0, "eat": 60.0, "hunt": 110.0, "rest": 80.0, "patrol": 150.0, "chore": 60.0, "home": 90.0,
	"remount": 40.0, "search": 40.0, "parley": 70.0}
# ---- agua, caza
const WATER_R := 150.0
const WATER_STEPS := 8 # muestras de terreno por llamada (búsqueda incremental)
const WATER_RADII := [14.0, 28.0, 42.0, 56.0, 72.0, 90.0, 110.0, 130.0, 150.0]
const WATER_DIRS := 16
const PREY_R := 85.0
const PREY := ["ciervo", "jabali"]
const STRIKE_CD := 1.2
# ---- jinetes
const FOOT_CD := 150.0 # s entre patrullas a pie (más un hash)
const FOOT_P := 0.45
const TIGHT_STUCK := 2.5
# ---- veteranos y jefes
const RACES := ["gob", "orco", "elfo", "delfo", "enano"]
const LVL_GAIN_MAX := 10
const LVL_MAX := 60
const VET_RESPAWN := 900.0
const BOSS_MIN_LVL := 10
const BOSS_R := 520.0
const HUNT_SPD := 2.4
const HUNT_CD := 900.0
const AMB_ABS := 1.0 / 700.0 # ambición por segundo (abstracta)
const HUNT_PARTY := 4
const HUNT_FIGHT_MAX := 150.0
const MAT_R := 110.0
const BOSS_POW := {"alfa": 5.0, "titan": 8.0, "wyvern": 9.0, "oso": 1.2}
const BOSS_XP := {"alfa": 260.0, "titan": 360.0, "wyvern": 420.0, "oso": 70.0}
const FLYERS := ["wyvern"]
const TITLE := {"orco": "el orco", "gob": "el goblin", "elfo": "el elfo", "delfo": "el elfo oscuro", "enano": "el enano"}
const NAME_A := {
	"orco": ["Kra", "Dru", "Vor", "Zug", "Bra", "Gro", "Tor", "Rak", "Ska", "Hur", "Mak", "Ruz"],
	"gob": ["Nik", "Snit", "Pok", "Zib", "Grik", "Muk", "Tez", "Lob"],
	"elfo": ["Ae", "Ila", "Sel", "Ny", "Ael", "Ira", "Vae", "Lio"],
	"delfo": ["Zy", "Vex", "Ilz", "Xa", "Ris", "Mal", "Vy", "Szi"],
	"enano": ["Bro", "Kor", "Thu", "Gar", "Bel", "Dag", "Hal", "Rud"]}
const NAME_B := {
	"orco": ["zak", "dok", "rash", "nak", "bur", "tuk", "gash", "rok", "zun", "mar"],
	"gob": ["rat", "kin", "zel", "bit", "nok", "gle", "pip", "rix"],
	"elfo": ["thir", "wen", "rion", "diel", "lan", "ssa", "mar", "neth"],
	"delfo": ["reth", "ssa", "zir", "thra", "lyn", "vex", "drea", "sith"],
	"enano": ["dek", "grim", "bek", "nar", "drim", "gund", "rak", "stan"]}
## nunca nombres de la Tierra Media (petición del usuario): si sale uno parecido se cambia
const NAME_BAN := ["gorb", "azog", "bolg", "shagr", "ugl", "snag", "grishn", "lugb", "gothm", "uruk", "morg", "nazg", "saur",
	"mord", "lurtz", "muzg", "radb", "lagd", "golf", "durin", "thor", "gimli", "balin", "dwal", "glo", "dain", "thra", "legol",
	"elrond", "galad", "arwen", "fean", "fingo", "frod", "bilb", "gand", "arag", "boro", "fara", "orthan"]


# ======================================================================= estado
static func st(w) -> Dictionary:
	if not w.has_meta("life"):
		w.set_meta("life", {"vets": {}, "vid": 0, "comm": {}, "hunts": [], "hid": 0, "abs": 0.0, "slow": 0.0,
			"water": {}, "rr": 0, "n": 0, "dec": 0, "dec_frame": 0, "us_frame": 0, "fail": 0, "busy": false, "off": false,
			"vref": {}, "abs_n": 0})
	return w.get_meta("life")


static func _h(key: String, salt: int) -> float:
	return NpcAI.hrand({"id": key}, salt)


static func _spy():
	return load(SPY)


static func _rw():
	return load(RW)


static var _c_mobs = null


static func _mobs():
	if _c_mobs == null:
		_c_mobs = load("res://scripts/sim/mobs.gd")
	return _c_mobs


## La vida corre con IA y aparición de criaturas (como orcs.gd, horses.gd, boar_riders.gd). Las pruebas que
## apagan w.spawning la encienden con w.set_meta("life_on", true).
static func enabled(w) -> bool:
	return bool(w.get_meta("life_on", w.spawning)) and not w.P.adm.noai


# ======================================================================= tick (world.gd)
static func safe_tick(w, dt: float) -> void:
	var s := st(w)
	if bool(s.off):
		return
	if bool(s.busy):
		s.fail = int(s.fail) + 1
		if int(s.fail) >= MAX_FAIL:
			s.off = true
			push_warning("npc_life: disabled after repeated errors")
			return
	s.busy = true
	tick(w, dt)
	s.busy = false


static func tick(w, dt: float) -> void:
	if not Coop.auth(w) or not enabled(w):
		return
	var s := st(w)
	var t0 := Time.get_ticks_usec()
	_hunts_tick(w, s, dt)
	_riders_tick(w, s, dt)
	_spy().tick(w, dt)
	s.slow = float(s.slow) - dt
	if float(s.slow) <= 0.0:
		s.slow = SLOW_T
		_slow_tick(w, s)
	s.abs = float(s.abs) - dt
	if float(s.abs) <= 0.0:
		s.abs = ABS_T
		abstract_tick(w, ABS_T)
	_decisions(w, s, t0)
	s.us_frame = Time.get_ticks_usec() - t0


## Reparte las decisiones: como mucho DECIDE_BUDGET por fotograma y TIME_BUDGET_US µs (round robin).
static func _decisions(w, s: Dictionary, t0: int) -> void:
	var n: int = w.ents.size()
	s.dec_frame = 0
	if n == 0:
		return
	var i: int = int(s.rr) % n
	var seen := 0
	while seen < n and int(s.dec_frame) < DECIDE_BUDGET:
		var o: Dictionary = w.ents[i]
		i = (i + 1) % n
		seen += 1
		if o.gone:
			continue
		if not o.has("lf"):
			if eligible(o):
				enroll(w, o)
			continue
		var lf: Dictionary = o.lf
		if float(lf.get("nd", 0.0)) > w.T or lf.has("ext"):
			continue
		decide(w, o)
		s.dec_frame = int(s.dec_frame) + 1
		s.dec = int(s.dec) + 1
		if Time.get_ticks_usec() - t0 > TIME_BUDGET_US:
			break
	s.rr = i


# ======================================================================= quién tiene vida
static func eligible(o: Dictionary) -> bool:
	if o.gone or o.dead or o.get("tame", false) or o.get("folk", false) or o.get("boss", false):
		return false
	for k in ["dg", "rec", "rwp", "rwg", "spy", "emis", "braid", "lhb", "guard"]:
		if o.has(k):
			return false
	if o.get("perch") != null or String(o.get("cap", "")) != "":
		return false
	var kind := String(o.kind)
	if not NpcAI.is_humanoid(kind):
		return false
	var fac := NpcAI.faction(kind)
	if fac == "sombra": # jinetes de la sombra (shadow_riders.gd): sin hambre ni sueño, solo bajar / subir del corcel
		return Mounts.seated(o) or String(o.get("steed", "")) != ""
	return fac != "torre" and fac != "colina"


## No come, ni bebe, ni duerme (espectros, jinetes de la sombra).
static func undead(o: Dictionary) -> bool:
	var fac := NpcAI.faction(String(o.kind))
	return fac == "sombra" or fac == "torre"


static func enroll(w, o: Dictionary) -> void:
	var s := st(w)
	var id := String(o.id)
	var hm := _home_of(w, o)
	o.lhx = hm.x
	o.lhz = hm.y
	var key := _comm_key(w, o)
	var cm := comm(w, key)
	var lf := Needs.init(_h(id, 1), _h(id, 2), _h(id, 3), float(cm.food))
	lf.t0 = w.T
	lf.nd = w.T + 0.5 + _h(id, 4) * DECIDE_T
	lf.k = key
	lf.fp = w.T + FOOT_CD * (0.3 + _h(id, 5))
	o.lf = lf
	s.n = int(s.n) + 1


static func _home_of(w, o: Dictionary) -> Vector2:
	var c = _camp(w, o)
	if c != null:
		var f = c.get("fire")
		if f is Dictionary:
			return Vector2(float(f.x), float(f.z))
		return Vector2(float(c.x), float(c.z))
	var m = Mounts.mount_of(w, o)
	if m != null and m.get("home") is Dictionary:
		return Vector2(float(m.home.x), float(m.home.z))
	if o.get("home") is Dictionary:
		return Vector2(float(o.home.x), float(o.home.z))
	return Vector2(o.pos.x, o.pos.z)


static func _camp(w, o: Dictionary):
	if o.get("camp") != null and int(o.camp) >= 0 and int(o.camp) < w.camps.size():
		return w.camps[int(o.camp)]
	return null


static func _comm_key(w, o: Dictionary) -> String:
	if _camp(w, o) != null:
		return "c%d" % int(o.camp)
	return "x%d_%d" % [int(floor(float(o.lhx) / 60.0)), int(floor(float(o.lhz) / 60.0))]


## Despensa y datos abstractos de un hogar (campamento "c<i>" o celda "x<i>_<j>"). food 0..10.
static func comm(w, key: String) -> Dictionary:
	var s := st(w)
	if not s.comm.has(key):
		s.comm[key] = {"food": 3.0 + 4.0 * _h(key, 9)}
	return s.comm[key]


static func home(o: Dictionary) -> Vector2:
	return Vector2(float(o.get("lhx", o.pos.x)), float(o.get("lhz", o.pos.z)))


# ======================================================================= tranquilo
## Sin nada que le alarme: la vida manda. Con sospecha, alerta, ira, huida, pelea → su IA propia.
static func calm(o: Dictionary) -> bool:
	if int(o.get("aws", 0)) >= 1 or float(o.get("angry", 0.0)) > 0.05 or float(o.get("flee", 0.0)) > 0.0:
		return false
	if o.get("carry") != null or String(o.get("cap", "")) != "" or o.has("rwd") or String(o.get("rwe", "")) != "":
		return false
	if o.get("help") != null and float(o.get("help_t", 0.0)) > 0.0:
		return false
	return true


# ======================================================================= control por fotograma (mobs.gd)
## [mx, mz, velocidad, mirar_a_o.face] o null (su IA propia).
static func ctl(w, o: Dictionary, dt: float, t: float):
	if o.has("ltie"):
		return Mounts.mount_ai(w, o, dt)
	if o.has("spy") or o.has("emis") or o.has("braid"):
		return _spy().ctl(w, o, dt, t)
	var lf = o.get("lf")
	if not (lf is Dictionary) or not enabled(w):
		return null
	var g := String(lf.g)
	if g == "boss":
		if int(o.get("aws", 0)) >= 2 or float(o.get("flee", 0.0)) > 0.0:
			return null
		return _boss_goal(w, o, lf, dt)
	if not calm(o):
		if bool(lf.get("sl", false)) or int(o.get("lpose", 0)) != 0:
			wake(w, o)
		lf.fought = true
		if g != "":
			_end(w, o, lf, 1.5)
		return null
	if g == "" or g == "idle":
		return null
	lf.gt = float(lf.gt) + dt
	if float(lf.gt) > float(GOAL_MAX.get(g, 120.0)):
		_end(w, o, lf)
		return null
	var r = null
	match g:
		"sleep":
			r = _sleep_goal(w, o, lf, dt)
		"drink", "eat", "chore", "search":
			r = _spot_goal(w, o, lf, dt)
		"rest":
			r = _rest_goal(w, o, lf, dt)
		"patrol":
			r = _patrol_goal(w, o, lf, dt)
		"home":
			r = _go(w, o, lf, float(lf.tx), float(lf.tz), WALK, 4.0, dt)
			if r == null:
				_end(w, o, lf)
		"hunt":
			r = _hunt_goal(w, o, lf, dt)
		"remount":
			r = _remount_goal(w, o, lf, dt)
		"parley":
			r = _parley_goal(w, o, lf, dt)
	if r == null:
		return [0.0, 0.0, 0.0, true]
	if float(lf.get("bt", 0.0)) > STUCK_T: # no avanza: lo deja
		_end(w, o, lf)
	return r


## Hacia (x, z): [mx, mz, velocidad, false] o null al llegar (a `arrive` m). Lleva la cuenta del progreso (atasco).
static func _go(w, o: Dictionary, lf: Dictionary, x: float, z: float, spd: float, arrive: float, dt: float):
	if spd <= WALK * 1.3 and String(o.get("kind", "")).begins_with("elfo_"):
		spd = ELF_STROLL # el elfo de la luz pasea despacio y erguido (elf_walk.gd); huir o correr no cambia
	var via := _via_gate(w, o, x, z)
	if via != Vector2.INF:
		if JS.hypot(x - o.pos.x, z - o.pos.z) < arrive:
			lf.bt = 0.0
			return null
		x = via.x
		z = via.y
		arrive = 0.0
	var dx: float = x - o.pos.x
	var dz: float = z - o.pos.z
	var l := JS.hypot(dx, dz)
	if l < arrive:
		lf.bt = 0.0
		return null
	if via != Vector2.INF: # rodeando la empalizada (el punto se mueve): atasco = casi sin moverse
		lf.bd = INF
		if float(o.get("mv", 1.0)) < 0.35:
			lf.bt = float(lf.get("bt", 0.0)) + dt
		else:
			lf.bt = maxf(0.0, float(lf.get("bt", 0.0)) - dt * 0.5)
	elif l < float(lf.get("bd", INF)) - 0.4:
		lf.bd = l
		lf.bt = 0.0
	else:
		lf.bt = float(lf.get("bt", 0.0)) + dt
	o.lpose = 0
	var d := Mounts._clear_dir(w, o, dx / l, dz / l)
	return [d.x, d.y, spd, false]


## Rodeo por la puerta de la empalizada de su campamento: si el PNJ y el destino están a distinto lado del
## muro, el punto intermedio (dentro / fuera de la puerta, o a lo largo del muro hacia ella); si no, Vector2.INF.
static func _via_gate(w, o: Dictionary, x: float, z: float) -> Vector2:
	var c = _camp(w, o)
	if c == null or not (c.get("gate_pos") is Dictionary):
		return Vector2.INF
	var ctr := Vector2(float(c.x), float(c.z))
	var R := float(c.get("R", 20.0))
	var me := Vector2(o.pos.x, o.pos.z)
	var dm := me.distance_to(ctr)
	var tin := Vector2(x, z).distance_to(ctr) < R - 0.3
	var gp: Dictionary = c.gate_pos
	var g := Vector2(float(gp.x), float(gp.z))
	var gd := (g - ctr).normalized() if g.distance_to(ctr) > 0.1 else Vector2(0, 1)
	var g_in := g - gd * 3.5
	var g_out := g + gd * 4.5
	var ax := (me - g).dot(gd)
	var lat := (me - g) - gd * ax
	if lat.length() < 2.3 and ax > -3.0 and ax < 4.0 and (dm < R - 0.3 or absf(ax) < 1.2 or tin):
		# en el vano (o delante de él): cruzarlo por su eje hasta el otro lado (sin dudar en el umbral)
		if lat.length() > 0.35 and absf(ax) < 2.0:
			return g + gd * (ax + (-0.6 if tin else 0.6))
		if (not tin and ax < 3.6) or (tin and ax > -2.6):
			return g_in if tin else g_out
	var inside := dm < R - 0.3
	if inside == tin:
		if inside or Geometry2D.get_closest_point_to_segment(ctr, me, Vector2(x, z)).distance_to(ctr) > R + 0.8:
			return Vector2.INF
		# los dos fuera pero la recta corta el campamento: rodearlo por fuera hacia el destino
		var dta := wrapf((Vector2(x, z) - ctr).angle() - (me - ctr).angle(), -PI, PI)
		var a3 := (me - ctr).angle() + clampf(dta, -0.6, 0.6)
		return ctr + Vector2(cos(a3), sin(a3)) * maxf(R + 4.5, minf(dm, R + 8.0))
	var near := g_in if inside else g_out
	if me.distance_to(near) < 1.6:
		return g
	var ra := R - 4.0 if inside else R + 4.5
	var am := (me - ctr).angle()
	var ag := gd.angle()
	var da := wrapf(ag - am, -PI, PI)
	if absf(da) < 0.7: # ya cerca de la puerta: directo
		return near
	var a2 := am + clampf(da, -0.6, 0.6) # a lo largo del muro hacia la puerta
	return ctr + Vector2(cos(a2), sin(a2)) * ra


static func _face(o: Dictionary, x: float, z: float) -> void:
	o.face = atan2(x - o.pos.x, z - o.pos.z)


static func _start(w, o: Dictionary, lf: Dictionary, g: String) -> void:
	lf.g = g
	lf.gt = 0.0
	lf.sub = ""
	lf.tt = 0.0
	lf.bd = INF
	lf.bt = 0.0
	lf.sit = false
	o.lpose = 0
	var hm := home(o)
	var id := String(o.id)
	var c = _camp(w, o)
	var R: float = float(c.get("R", 20.0)) if c != null else 14.0
	match g:
		"sleep":
			var m = Mounts.left_mount(w, o)
			var a := _h(id, 21) * TAU
			var rr := 3.5 + 3.0 * _h(id, 22)
			if m != null:
				lf.tx = m.pos.x + sin(a) * 1.8
				lf.tz = m.pos.z + cos(a) * 1.8
			else:
				lf.tx = hm.x + sin(a) * rr
				lf.tz = hm.y + cos(a) * rr
		"drink":
			var wp = water_spot(w, hm.x, hm.y)
			if wp is Vector3:
				lf.tx = wp.x
				lf.tz = wp.z
				lf.fx = wp.x + sin(float(wp.y))
				lf.fz = wp.z + cos(float(wp.y))
			else: # el barril del campamento
				lf.tx = hm.x + 2.2
				lf.tz = hm.y + 0.6
				lf.fx = hm.x + 3.0
				lf.fz = hm.y + 0.6
			lf.dur = 4.5
		"eat":
			var a2 := _h(id, 23) * TAU
			lf.tx = hm.x + sin(a2) * 2.4
			lf.tz = hm.y + cos(a2) * 2.4
			lf.fx = hm.x
			lf.fz = hm.y
			lf.dur = 5.0
		"rest":
			var a3 := _h(id, 24 + int(w.T / 60.0)) * TAU
			lf.tx = hm.x + sin(a3) * 3.0
			lf.tz = hm.y + cos(a3) * 3.0
			lf.fx = hm.x
			lf.fz = hm.y
			lf.dur = 20.0 + 15.0 * _h(id, 25)
		"chore":
			var k := int(w.T / 30.0)
			var a4 := _h(id, 30 + k) * TAU
			var r4 := R * (0.25 + 0.35 * _h(id, 31 + k))
			lf.tx = hm.x + sin(a4) * r4
			lf.tz = hm.y + cos(a4) * r4
			lf.fx = lf.tx + sin(a4)
			lf.fz = lf.tz + cos(a4)
			lf.dur = 6.0
			lf.n = 2
		"patrol":
			lf.wp = 0
			lf.pr = (R + 10.0) if c != null else 20.0
			lf.pa = _h(id, 40 + int(w.T / 90.0)) * TAU
			lf.pd = 1.0 if _h(id, 41) < 0.5 else -1.0
			if Mounts.left_mount(w, o) != null: # a pie con la montura de las riendas: patrulla corta donde está
				lf.pr = 14.0
				o.lhpx = o.pos.x
				o.lhpz = o.pos.z
		"home":
			lf.tx = hm.x
			lf.tz = hm.y
		"hunt":
			lf.sub = "seek"
			lf.cd = 0.0
		"remount":
			pass
		"search":
			var b = _body_near(w, o, 25.0)
			if b == null:
				lf.g = ""
				return
			lf.tx = float(b.x)
			lf.tz = float(b.z)
			lf.fx = float(b.x)
			lf.fz = float(b.z) + 1.0
			lf.dur = 3.0
			lf.n = 1


static func _end(w, o: Dictionary, lf: Dictionary, wait: float = 0.0) -> void:
	_needs(w, o)
	if bool(lf.get("sl", false)):
		wake(w, o)
	lf.g = ""
	lf.sit = false
	lf.sub = ""
	o.lpose = 0
	lf.nd = w.T + wait


static func _needs(w, o: Dictionary) -> void:
	var lf: Dictionary = o.lf
	var el: float = w.T - float(lf.get("t0", w.T))
	lf.t0 = w.T
	Needs.decay(lf, el, int(o.get("lvl", 1)) >= BOSS_MIN_LVL or o.has("vet"))


static func wake(w, o: Dictionary) -> void:
	var lf = o.get("lf")
	if lf is Dictionary:
		if bool(lf.get("sl", false)):
			var el: float = w.T - float(lf.get("t0", w.T))
			lf.t0 = w.T
			Needs.decay(lf, el)
		lf.sl = false
	o.erase("lsl")
	o.lpose = 0
	o.af = int(o.get("af", 0)) & ~NpcAI.AF_SLEEP


# ---------------------------------------------------------------- objetivos
static func _sleep_goal(w, o: Dictionary, lf: Dictionary, dt: float):
	if not bool(lf.get("sl", false)):
		var r = _go(w, o, lf, float(lf.tx), float(lf.tz), STROLL, 1.0, dt)
		if r != null:
			return r
		lf.sl = true
		o.lsl = true
		_needs(w, o)
		lf.g = "sleep"
	if not w.is_night(): # de día: se levanta en cuanto ha descansado
		_needs(w, o)
		if float(lf.fa) < 0.4:
			_end(w, o, lf, 0.5)
			return [0.0, 0.0, 0.0, false]
	o.af = (int(o.get("af", 0)) & NpcAI.AF_SLEEP) | NpcAI.AF_SLEEP
	o.lpose = 0
	return [0.0, 0.0, 0.0, false]


## Ir a un sitio y agacharse un rato (beber, comer, faenas, registrar un cuerpo).
static func _spot_goal(w, o: Dictionary, lf: Dictionary, dt: float):
	var r = _go(w, o, lf, float(lf.tx), float(lf.tz), WALK, 1.2, dt)
	if r != null:
		return r
	_face(o, float(lf.get("fx", lf.tx)), float(lf.get("fz", lf.tz)))
	o.lpose = 1
	lf.tt = float(lf.tt) + dt
	if float(lf.tt) < float(lf.get("dur", 4.0)):
		return [0.0, 0.0, 0.0, true]
	var g := String(lf.g)
	_needs(w, o)
	if g == "drink":
		lf.th = 0.0
		load("res://scripts/audio/sfx.gd").play(w, "eat", o.pos)
	elif g == "eat":
		lf.hu = 0.0
		var cm := comm(w, String(lf.get("k", "")))
		cm.food = maxf(0.0, float(cm.food) - 1.0)
		load("res://scripts/audio/sfx.gd").play(w, "eat", o.pos)
	elif g == "chore" and int(lf.get("n", 1)) > 1:
		lf.n = int(lf.n) - 1
		var hm := home(o)
		var a := _h(String(o.id), 50 + int(lf.n) + int(w.T)) * TAU
		var c = _camp(w, o)
		var R: float = float(c.get("R", 20.0)) if c != null else 14.0
		lf.tx = hm.x + sin(a) * R * 0.4
		lf.tz = hm.y + cos(a) * R * 0.4
		lf.fx = lf.tx + sin(a)
		lf.fz = lf.tz + cos(a)
		lf.tt = 0.0
		lf.bd = INF
		o.lpose = 0
		return [0.0, 0.0, 0.0, true]
	elif g == "search":
		lf.fought = false
	_end(w, o, lf, 0.5)
	return [0.0, 0.0, 0.0, true]


static func _rest_goal(w, o: Dictionary, lf: Dictionary, dt: float):
	if not bool(lf.get("sit", false)):
		var r = _go(w, o, lf, float(lf.tx), float(lf.tz), STROLL, 1.0, dt)
		if r != null:
			return r
		_needs(w, o)
		lf.sit = true
	_face(o, float(lf.fx), float(lf.fz))
	o.lpose = 2
	lf.tt = float(lf.tt) + dt
	if float(lf.tt) >= float(lf.dur):
		_end(w, o, lf, 0.5)
	return [0.0, 0.0, 0.0, true]


static func _patrol_goal(w, o: Dictionary, lf: Dictionary, dt: float):
	var hm := home(o)
	if Mounts.left_mount(w, o) != null and o.has("lhpx"):
		hm = Vector2(float(o.lhpx), float(o.lhpz))
	var k := int(lf.wp)
	if k >= 4:
		_end(w, o, lf, 0.5)
		return [0.0, 0.0, 0.0, true]
	var a: float = float(lf.pa) + float(lf.pd) * k * TAU / 6.0 # medio anillo: 4 puntos a 60°, las cuerdas no cortan la empalizada
	var tx: float = hm.x + sin(a) * float(lf.pr)
	var tz: float = hm.y + cos(a) * float(lf.pr)
	if String(lf.sub) == "look":
		lf.tt = float(lf.tt) + dt
		o.face = a
		if float(lf.tt) > 2.5:
			lf.sub = ""
			lf.tt = 0.0
			lf.wp = k + 1
			lf.bd = INF
		return [0.0, 0.0, 0.0, true]
	var r = _go(w, o, lf, tx, tz, STROLL + 0.3, 1.6, dt)
	if r == null:
		lf.sub = "look"
		lf.tt = 0.0
		return [0.0, 0.0, 0.0, true]
	if float(lf.get("bt", 0.0)) > 4.0: # punto inalcanzable: el siguiente
		lf.wp = k + 1
		lf.bd = INF
		lf.bt = 0.0
	return r


## Caza: buscar la presa, acercarse (los ciervos no temen a los PNJ hasta el primer golpe), golpear, perseguir
## si huye, despiezar la carroña (se llevan la carne) y asarla en el fuego de casa.
static func _hunt_goal(w, o: Dictionary, lf: Dictionary, dt: float):
	lf.cd = maxf(0.0, float(lf.get("cd", 0.0)) - dt)
	var sub := String(lf.sub)
	var def: Dictionary = Ref.mob(String(o.kind))
	var spd: float = float(def.get("spd", 5.0))
	if sub == "seek":
		var p = w.find_ent(String(lf.get("prey", "")))
		if p == null or p.gone or p.dead or float(p.hp) <= 0.0:
			var car = _carcass_near(w, float(lf.get("px", o.pos.x)), float(lf.get("pz", o.pos.z)), 8.0)
			if car != null:
				lf.sub = "butcher"
				lf.car = String(car.id)
				lf.tx = float(car.x)
				lf.tz = float(car.z)
				lf.tt = 0.0
				lf.bd = INF
				return [0.0, 0.0, 0.0, false]
			_end(w, o, lf, 2.0)
			return [0.0, 0.0, 0.0, false]
		lf.px = p.pos.x
		lf.pz = p.pos.z
		var dx: float = p.pos.x - o.pos.x
		var dz: float = p.pos.z - o.pos.z
		var l := JS.hypot(dx, dz)
		var reach: float = float(o.r) + float(p.r) + 0.9
		if l < reach:
			o.face = atan2(dx, dz)
			if float(lf.cd) <= 0.0:
				lf.cd = STRIKE_CD
				var first: bool = float(p.hp) >= float(p.max) - 0.5
				var dmg: float = float(o.get("dm", def.get("dmg", 10.0))) * (3.0 if first else 1.6)
				dmg = maxf(dmg, float(p.max) * (0.6 if first else 0.35))
				o.sw = 1.0
				o.pose = 1
				o.pose_t = 0.3
				load("res://scripts/sim/wildlife.gd").nat_hurt(w, p, dmg, dx / maxf(0.01, l) * 2.0, dz / maxf(0.01, l) * 2.0, o)
			return [0.0, 0.0, 0.0, true]
		var fleeing: bool = float(p.get("flee_t", 0.0)) > 0.0 or float(p.get("mv", 0.0)) > 4.0
		var sp := spd if fleeing or l < 14.0 else WALK * 1.25
		if fleeing:
			lf.bt = 0.0 # perseguir no es atascarse
			lf.bd = INF
		var r = _go(w, o, lf, p.pos.x, p.pos.z, sp, 0.1, dt)
		return r if r != null else [0.0, 0.0, 0.0, true]
	if sub == "butcher":
		var r2 = _go(w, o, lf, float(lf.tx), float(lf.tz), WALK, 1.6, dt)
		if r2 != null:
			return r2
		_face(o, float(lf.tx), float(lf.tz) + 0.01)
		o.lpose = 1
		lf.tt = float(lf.tt) + dt
		if float(lf.tt) < 3.0:
			return [0.0, 0.0, 0.0, true]
		_take_meat(w, String(lf.get("car", "")), float(lf.tx), float(lf.tz))
		gain_xp(w, o, 8.0, "")
		lf.meat = true
		lf.sub = "cook"
		var hm := home(o)
		lf.tx = hm.x + 1.8
		lf.tz = hm.y - 1.2
		lf.tt = 0.0
		lf.bd = INF
		o.lpose = 0
		return [0.0, 0.0, 0.0, true]
	if sub == "cook":
		var r3 = _go(w, o, lf, float(lf.tx), float(lf.tz), WALK, 1.4, dt)
		if r3 != null:
			return r3
		var hm2 := home(o)
		_face(o, hm2.x, hm2.y)
		o.lpose = 1
		lf.tt = float(lf.tt) + dt
		if float(lf.tt) < 5.0:
			return [0.0, 0.0, 0.0, true]
		_needs(w, o)
		lf.hu = 0.0
		lf.meat = false
		var cm := comm(w, String(lf.get("k", "")))
		cm.food = minf(10.0, float(cm.food) + 2.0)
		load("res://scripts/audio/sfx.gd").play(w, "eat", o.pos)
		_end(w, o, lf, 1.0)
		return [0.0, 0.0, 0.0, true]
	_end(w, o, lf)
	return [0.0, 0.0, 0.0, false]


static func _carcass_near(w, x: float, z: float, r: float):
	for c in w.carcasses:
		if JS.hypot(float(c.x) - x, float(c.z) - z) < r:
			return c
	return null


## Se llevan la carroña y la carne que soltó (no queda botín para el jugador).
static func _take_meat(w, car_id: String, x: float, z: float) -> void:
	for i in range(w.carcasses.size() - 1, -1, -1):
		var c: Dictionary = w.carcasses[i]
		if String(c.get("id", "")) == car_id or JS.hypot(float(c.x) - x, float(c.z) - z) < 1.5:
			w.carcasses.remove_at(i)
	for i in range(w.loot.size() - 1, -1, -1):
		var L: Dictionary = w.loot[i]
		if String(L.get("item", "")) == "carne" and JS.hypot(float(L.x) - x, float(L.z) - z) < 4.0:
			w.loot.remove_at(i)


static func _body_near(w, o: Dictionary, r: float):
	for b in w.get_meta("bodies", []):
		if w.T - float(b.t) < 60.0 and JS.hypot(float(b.x) - o.pos.x, float(b.z) - o.pos.z) < r:
			return b
	return null


static func _remount_goal(w, o: Dictionary, lf: Dictionary, dt: float):
	var m = Mounts.left_mount(w, o)
	if m == null:
		o.erase("lmnt")
		_end(w, o, lf, 0.5)
		return [0.0, 0.0, 0.0, false]
	var r = _go(w, o, lf, m.pos.x, m.pos.z, WALK, Mounts.REACH - 0.6, dt)
	if r != null:
		return r
	Mounts.remount(w, o)
	_end(w, o, lf, 2.0)
	return [0.0, 0.0, 0.0, false]


## Un emisario espectral habla con el campamento (spy_ops.gd): salen a su encuentro y escuchan.
static func _parley_goal(w, o: Dictionary, lf: Dictionary, dt: float):
	var e = w.find_ent(String(lf.get("ew", "")))
	if e == null or e.gone or e.dead or not e.has("emis"):
		_end(w, o, lf, 0.5)
		return [0.0, 0.0, 0.0, false]
	var a := _h(String(o.id), 61) * TAU
	var r = _go(w, o, lf, e.pos.x + sin(a) * 3.2, e.pos.z + cos(a) * 3.2, WALK, 1.0, dt)
	if r != null:
		return r
	_face(o, e.pos.x, e.pos.z)
	return [0.0, 0.0, 0.0, true]


# ======================================================================= decisiones
static func decide(w, o: Dictionary) -> void:
	var lf: Dictionary = o.lf
	lf.nd = w.T + DECIDE_T * (0.8 + 0.4 * _h(String(o.id), int(w.T)))
	if Mounts.seated(o):
		_needs(w, o)
		_decide_rider(w, o, lf)
		return
	if String(lf.g) != "" and String(lf.g) != "idle":
		return
	_needs(w, o)
	if not calm(o):
		return
	var m = Mounts.left_mount(w, o)
	if m != null: # a pie con su montura esperando: registrar, dormir junto a ella, o volver a subir
		if bool(lf.get("fought", false)) and _body_near(w, o, 25.0) != null:
			_start(w, o, lf, "search")
			if String(lf.g) == "search":
				return
		lf.fought = false
		if undead(o):
			_start(w, o, lf, "remount")
			return
		if w.is_night():
			_start(w, o, lf, "sleep")
			return
		if float(lf.th) > 0.5 and JS.hypot(m.pos.x - o.pos.x, m.pos.z - o.pos.z) < 30.0 and water_spot(w, o.pos.x, o.pos.z) is Vector3:
			_start(w, o, lf, "drink")
			return
		_start(w, o, lf, "remount")
		return
	if undead(o):
		lf.g = "idle"
		return
	# ¿se une a una incursión de su campamento?
	if _try_join_raid(w, o, lf):
		return
	var ctx := _ctx(w, o, lf)
	var u := Needs.utilities(lf, ctx)
	var g := Needs.pick(u, String(lf.g), _h(String(o.id), 7))
	if g == "hunt":
		var p = _find_prey(w, o)
		if p == null:
			g = "idle"
		else:
			lf.prey = String(p.id)
			lf.px = p.pos.x
			lf.pz = p.pos.z
	if g == "idle":
		lf.g = "idle"
		return
	_start(w, o, lf, g)


static func _ctx(w, o: Dictionary, lf: Dictionary) -> Dictionary:
	var hm := home(o)
	var key := String(lf.get("k", ""))
	var role := NpcAI.role(String(o.kind))
	var king: bool = bool(o.get("king", false)) or role == "rey"
	var n_away := {}
	for e in w.ents:
		if e == o or e.gone or not e.has("lf"):
			continue
		var el: Dictionary = e.lf
		if String(el.get("k", "")) == key and Needs.AWAY.has(String(el.g)):
			n_away[String(el.g)] = int(n_away.get(String(el.g), 0)) + 1
	var wp = water_spot(w, hm.x, hm.y)
	var camp := _camp(w, o) != null
	var ctx := {"night": w.is_night(), "sentry": _h(String(o.id), 91) < 0.2 and camp and not king,
		"hunter": role == "exp" or role == "arq" or (role == "gue" and _h(String(o.id), 92) < 0.3),
		"patroller": role == "exp" or role == "gue" or role == "esc",
		"water": wp is Vector3 or camp, "prey": false, "food": float(comm(w, key).food),
		"far": JS.hypot(o.pos.x - hm.x, o.pos.z - hm.y), "n_away": n_away, "max_away": 2}
	if king: # el jefe no se aleja de su sala
		ctx.hunter = false
		ctx.patroller = false
		ctx.max_away = 0
	elif not w.is_night() and (bool(ctx.hunter) and (float(lf.hu) > 0.3 or float(ctx.food) < 3.0) or float(lf.hu) > 0.75 and float(ctx.food) < 1.0):
		# los cazadores salen con hambre o despensa baja; cualquiera sale si pasa hambre y no queda nada
		ctx.prey = _find_prey(w, o) != null
	return ctx


static func _find_prey(w, o: Dictionary):
	var hm := home(o)
	var best = null
	var bd := PREY_R
	for e in w.ents:
		if e.gone or e.dead or e.get("tame", false) or not PREY.has(String(e.kind)) or String(e.get("cap", "")) != "":
			continue
		if JS.hypot(e.pos.x - hm.x, e.pos.z - hm.y) > PREY_R:
			continue
		var d := JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z)
		if d < bd:
			bd = d
			best = e
	return best


## Un guerrero ambicioso del campamento de origen se une a la incursión de su raza que sale de allí.
static func _try_join_raid(w, o: Dictionary, lf: Dictionary) -> bool:
	if o.get("camp") == null or bool(o.get("king", false)) or float(lf.get("am", 0.0)) < 0.5:
		return false
	var RWm = _rw()
	if w.camps.is_empty():
		return false
	var s: Dictionary = RWm.st(w)
	for r in s.raids:
		if int(r.fr) != int(o.camp) or not bool(r.get("phys", false)):
			continue
		var L = RWm.leader(w, String(r.id))
		if L == null or JS.hypot(L.pos.x - o.pos.x, L.pos.z - o.pos.z) > 60.0:
			continue
		if RWm.fac_of(o) != String(r.race):
			continue
		var m: Array = RWm.members(w, String(r.id))
		o.camp = null
		o.rwp = String(r.id)
		o.rws = m.size() + 1
		o.guard = "rw"
		o.wt = 99.0
		o.rwhp = float(o.hp)
		o.erase("lf")
		o.lpose = 0
		RWm.say(w, o, "¡Voy con vosotros!")
		return true
	return false


# ======================================================================= jinetes
static func _riders_tick(w, s: Dictionary, dt: float) -> void:
	for r in w.ents:
		if r.gone or not r.has("lf"):
			continue
		var lf: Dictionary = r.lf
		if not Mounts.seated(r):
			continue
		var m = Mounts.mount_of(w, r)
		if m == null:
			continue
		if String(lf.g) == "ride":
			if not calm(r) or float(m.get("angry", 0.0)) > 0.5:
				m.erase("ltie")
				lf.g = ""
				continue
			var lt = m.get("ltie")
			if not (lt is Dictionary):
				lf.g = ""
				continue
			lf.gt = float(lf.gt) + dt
			if bool(lt.get("arr", false)) or float(lf.gt) > 120.0:
				var then := String(lf.get("then", ""))
				Mounts.dismount_soft(w, r, "wait")
				_start(w, r, lf, then if then != "" else "remount")
			continue
		# pelea en un sitio estrecho: abajo y a pie
		var bst := String(m.get("bst", ""))
		if bst == "charge" or bst == "wheel" or int(r.get("aws", 0)) >= 2:
			if float(m.get("mv", 0.0)) < 1.5:
				lf.stk = float(lf.get("stk", 0.0)) + dt
			else:
				lf.stk = 0.0
			if float(lf.stk) > TIGHT_STUCK or _tight(w, r):
				lf.stk = 0.0
				Mounts.dismount_soft(w, r, "fight")
				r.angry = maxf(float(r.angry), 15.0)
				r.aws = 2
				lf.fought = true
				lf.g = ""
				lf.nd = w.T + 4.0
		else:
			lf.stk = 0.0


## El enemigo más cercano está entre paredes o mucho más alto: el jabalí no puede cargar allí.
static func _tight(w, r: Dictionary) -> bool:
	var tf: Array = _mobs().target_for(w, r)
	var q = tf[0]
	if q == null or float(tf[1]) > 18.0:
		return false
	if absf(q.pos.y - r.pos.y) > 3.0:
		return true
	var n := 0
	for a in 6:
		var an := a * TAU / 6.0
		if w.cols.blocked(q.pos.x + sin(an) * 2.2, q.pos.z + cos(an) * 2.2, 0.5):
			n += 1
	return n >= 3


static func _decide_rider(w, r: Dictionary, lf: Dictionary) -> void:
	if String(lf.g) == "ride" or not calm(r):
		return
	var m = Mounts.mount_of(w, r)
	if m == null or float(m.get("angry", 0.0)) > 0.5:
		return
	var hm := home(r)
	var id := String(r.id)
	if undead(r): # jinete de la sombra: a ratos baja y lleva el corcel de las riendas
		if w.T >= float(lf.get("fp", 0.0)):
			lf.fp = w.T + FOOT_CD * (0.7 + 0.6 * _h(id, int(w.T)))
			if _h(id, int(w.T) + 3) < FOOT_P * 0.6 and Mounts.dismount_soft(w, r, "lead"):
				o_patrol_here(w, r, lf)
		return
	if w.is_night(): # a casa, abajo, montura atada y a dormir
		var a := _h(id, 71) * TAU
		var gx: float = hm.x + sin(a) * 34.0
		var gz: float = hm.y + cos(a) * 34.0
		_ride_to(w, r, m, lf, gx, gz, "sleep")
		return
	if float(lf.th) > 0.55:
		var wp = water_spot(w, hm.x, hm.y)
		if wp is Vector3:
			_ride_to(w, r, m, lf, wp.x, wp.z, "drink")
			return
	if float(lf.fa) > 0.7 and Mounts.dismount_soft(w, r, "wait"):
		_start(w, r, lf, "rest")
		lf.tx = m.pos.x + 2.0
		lf.tz = m.pos.z
		lf.fx = m.pos.x
		lf.fz = m.pos.z
		return
	if w.T >= float(lf.get("fp", 0.0)):
		lf.fp = w.T + FOOT_CD * (0.7 + 0.6 * _h(id, int(w.T)))
		if _h(id, int(w.T) + 3) < FOOT_P and Mounts.dismount_soft(w, r, "lead"):
			o_patrol_here(w, r, lf)


## Patrulla corta a pie donde está, con la montura de las riendas.
static func o_patrol_here(w, r: Dictionary, lf: Dictionary) -> void:
	_start(w, r, lf, "patrol")
	lf.pr = 14.0
	r.lhpx = r.pos.x
	r.lhpz = r.pos.z


static func _ride_to(w, r: Dictionary, m: Dictionary, lf: Dictionary, x: float, z: float, then: String) -> void:
	lf.g = "ride"
	lf.gt = 0.0
	lf.then = then
	m.ltie = {"r": String(r.id), "m": "carry", "x": x, "z": z, "t": w.T}


# ======================================================================= agua
## Sitio para beber cerca de (x, z): Vector3(x, ángulo hacia el agua, z) en la orilla seca, o null. La búsqueda
## es incremental (WATER_STEPS muestras por llamada) y queda en caché por celda de 40 m.
static func water_spot(w, x: float, z: float):
	var s := st(w)
	var key := "%d_%d" % [int(floor(x / 40.0)), int(floor(z / 40.0))]
	var e = s.water.get(key)
	if e == null:
		e = {"i": 0, "p": null, "done": false, "x": x, "z": z}
		s.water[key] = e
	if bool(e.done):
		return e.p
	var total: int = WATER_RADII.size() * WATER_DIRS
	var cx := float(e.x)
	var cz := float(e.z)
	for _k in WATER_STEPS:
		var i := int(e.i)
		if i >= total:
			e.done = true
			return null
		e.i = i + 1
		var rad: float = WATER_RADII[i / WATER_DIRS]
		var a := float(i % WATER_DIRS) / WATER_DIRS * TAU + 0.13 * float(i / WATER_DIRS)
		var px := cx + sin(a) * rad
		var pz := cz + cos(a) * rad
		if Terrain.ground(px, pz) >= -0.3:
			continue
		# orilla: hacia casa hasta pisar seco
		var dx := -sin(a)
		var dz := -cos(a)
		for st2 in 20:
			px += dx * 1.5
			pz += dz * 1.5
			if Terrain.ground(px, pz) > 0.08:
				e.p = Vector3(px, atan2(-dx, -dz), pz)
				e.done = true
				return e.p
	return null


# ======================================================================= veteranos, XP, niveles
static func vet_name(race: String, seed: String) -> String:
	var A: Array = NAME_A.get(race, NAME_A.orco)
	var B: Array = NAME_B.get(race, NAME_B.orco)
	for k in 12:
		var nm: String = String(A[int(_h(seed, 101 + k) * A.size()) % A.size()]) + String(B[int(_h(seed, 201 + k) * B.size()) % B.size()])
		if not banned(nm):
			return nm
	return "Vharok"


static func banned(nm: String) -> bool:
	var l := nm.to_lower()
	for b in NAME_BAN:
		if l.find(b) >= 0:
			return true
	return false


static func vet_full(v: Dictionary) -> String:
	return "%s %s" % [String(v.n), String(TITLE.get(String(v.race), "el guerrero"))]


static func new_vet(w, race: String, camp: int, lvl: int) -> Dictionary:
	var s := st(w)
	s.vid = int(s.vid) + 1
	var id := "v%d" % int(s.vid)
	var v := {"id": id, "n": vet_name(race, id + str(camp)), "race": race, "camp": camp, "lvl": lvl, "base": lvl, "xp": 0.0,
		"alive": true, "am": 0.0, "hcd": 0.0, "deeds": 0, "eid": ""}
	s.vets[id] = v
	return v


## Sube el nivel de una entidad con la fórmula de mobs.gd (mob_stats), conservando la fracción de vida.
static func set_level(o: Dictionary, L: int) -> void:
	var def: Dictionary = Ref.mob(String(o.kind))
	if def.is_empty() or o.get("boss", false):
		return
	var RR: Dictionary = Ref.t("RARS")[clampi(int(o.get("rar", 0)), 0, 6)]
	var s: Dictionary = load("res://scripts/sim/mobs.gd").mob_stats(def, L, RR)
	var f: float = clampf(float(o.hp) / maxf(1.0, float(o.max)), 0.05, 1.0)
	o.lvl = L
	o.max = float(s.hp)
	o.hp = maxf(1.0, round(float(s.hp) * f))
	o.dm = float(s.dm)
	o.xpv = int(s.xpv)


## XP para un PNJ (o su veterano). Sube de nivel acotado (LVL_GAIN_MAX sobre su nivel base, LVL_MAX).
## Devuelve cuántos niveles ha subido.
static func gain_xp(w, o, n: float, _why: String) -> int:
	if o == null:
		return 0
	var s := st(w)
	if o.has("vet") and s.vets.has(String(o.vet)):
		var v: Dictionary = s.vets[String(o.vet)]
		var up := vet_xp(w, v, n)
		if up > 0:
			set_level(o, int(v.lvl))
		return up
	var lf = o.get("lf")
	if not (lf is Dictionary):
		return 0
	lf.xp = float(lf.get("xp", 0.0)) + n
	if float(lf.xp) >= 150.0 and o.get("camp") != null: # se ha hecho notar: veterano con nombre
		var race: String = _rw().fac_of(o)
		if RACES.has(race):
			var v2 := new_vet(w, race, int(o.camp), int(o.get("lvl", 1)))
			v2.xp = float(lf.xp) - 150.0
			bind_vet(w, v2, o)
	return 0


static func vet_xp(w, v: Dictionary, n: float) -> int:
	v.xp = float(v.xp) + n
	var up := 0
	while true:
		var gained := int(v.lvl) - int(v.base)
		if gained >= LVL_GAIN_MAX or int(v.lvl) >= LVL_MAX:
			v.xp = minf(float(v.xp), Needs.xp_need(gained))
			break
		var need := Needs.xp_need(gained)
		if float(v.xp) < need:
			break
		v.xp = float(v.xp) - need
		v.lvl = int(v.lvl) + 1
		up += 1
	return up


static func bind_vet(w, v: Dictionary, o: Dictionary) -> void:
	o.vet = String(v.id)
	o.vn = vet_full(v)
	v.eid = String(o.id)
	st(w).vref[String(v.id)] = o
	if int(v.lvl) > int(o.get("lvl", 1)):
		set_level(o, int(v.lvl))
	else:
		v.lvl = int(o.get("lvl", 1))
		v.base = mini(int(v.base), int(v.lvl))
	if o.get("lf") is Dictionary:
		o.lf.am = maxf(float(o.lf.get("am", 0.0)), float(v.get("am", 0.0)))


## Veteranos: muertes (noticia), unión a un guerrero del campamento cuando está poblado.
static func _vets_tick(w, s: Dictionary) -> void:
	var vref: Dictionary = s.vref
	for vid in vref.keys():
		var o: Dictionary = vref[vid]
		var v = s.vets.get(vid)
		if v == null:
			vref.erase(vid)
			continue
		if o.gone or o.dead:
			vref.erase(vid)
			v.eid = ""
			if float(o.hp) <= 0.0:
				v.alive = false
				v.dt = w.T
				var c = w.camps[int(v.camp)] if int(v.camp) >= 0 and int(v.camp) < w.camps.size() else null
				var where: String = (" de %s" % _rw().camp_name(w, int(v.camp))) if c != null else ""
				news(w, "Ha caído %s, veterano%s" % [vet_full(v), where], String(v.race), o.pos.x, o.pos.z)
		else:
			v.lvl = int(o.get("lvl", v.lvl))
	# unir veteranos vivos a su campamento poblado
	for v in s.vets.values():
		if not bool(v.alive) or String(v.eid) != "" or int(v.camp) < 0 or int(v.camp) >= w.camps.size():
			continue
		var c: Dictionary = w.camps[int(v.camp)]
		if not bool(c.get("pop", false)) or _camp_race(w, int(v.camp)) != String(v.race):
			continue
		var best = null
		var bl := -1
		for o in w.ents:
			if o.gone or o.dead or o.get("camp") == null or int(o.camp) != int(v.camp) or o.has("vet") or o.get("perch") != null or o.get("king", false):
				continue
			if not ["gue", "esc", "exp"].has(NpcAI.role(String(o.kind))):
				continue
			if int(o.get("lvl", 1)) > bl:
				bl = int(o.get("lvl", 1))
				best = o
		if best != null:
			bind_vet(w, v, best)


static func _camp_race(w, i: int) -> String:
	if w.camps.is_empty():
		return ""
	return String(_rw().owner(w, i))


static func news(w, txt: String, race: String, x: float, z: float) -> void:
	if w.camps.is_empty():
		w.msg(txt)
		return
	_rw().news(w, txt, race, x, z)


# ======================================================================= abstracto (lejos de los jugadores)
static func abstract_tick(w, dt: float) -> void:
	var s := st(w)
	s.abs_n = int(s.abs_n) + 1
	var n: int = int(s.abs_n)
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		var key := "c%d" % i
		var cm := comm(w, key)
		var race := _camp_race(w, i)
		if not RACES.has(race):
			continue
		_ensure_vets(w, s, i, race)
		if bool(c.get("pop", false)) or bool(c.get("cleared", false)):
			continue
		# despensa: comen, los cazadores traen algo de vez en cuando
		cm.food = maxf(0.0, float(cm.food) - 0.05 * dt / ABS_T)
		if _h(key, n * 3 + 1) < 0.22 * dt / ABS_T:
			cm.food = minf(10.0, float(cm.food) + 1.2)
	# ambición de los veteranos → cacerías de jefes
	for v in s.vets.values():
		if not bool(v.alive) or int(v.camp) < 0:
			continue
		v.am = minf(1.0, float(v.get("am", 0.0)) + AMB_ABS * dt)
		if float(v.am) >= 1.0 and w.T >= float(v.get("hcd", 0.0)) and int(v.lvl) >= BOSS_MIN_LVL and (s.hunts as Array).is_empty():
			launch_hunt(w, v)
	# vuelven los veteranos caídos (un nuevo guerrero se hace un nombre)
	_spy().abstract(w, dt)


static func _ensure_vets(w, s: Dictionary, i: int, race: String) -> void:
	var c: Dictionary = w.camps[i]
	var want := 2 if int(c.get("lvl", 1)) > 15 else 1
	var have := 0
	var last_dead := -INF
	for v in s.vets.values():
		if int(v.camp) != i or String(v.race) != race:
			continue
		if bool(v.alive):
			have += 1
		else:
			last_dead = maxf(last_dead, float(v.get("dt", -INF)))
	if have >= want or w.T - last_dead < VET_RESPAWN:
		return
	new_vet(w, race, i, maxi(1, int(c.get("lvl", 5)) + 2))


# ======================================================================= cacerías de jefes
## El jefe (o gran criatura) más asequible a BOSS_R m del campamento del veterano, o null.
static func boss_for(w, x: float, z: float):
	var best = null
	var bs := INF
	for e in w.ents:
		if e.gone or not BOSS_POW.has(String(e.kind)) or float(e.get("dead", 0.0)) > 0.0 or e.get("tame", false):
			continue
		if not e.get("boss", false) and String(e.kind) != "oso":
			continue
		var d := JS.hypot(e.pos.x - x, e.pos.z - z)
		if d > BOSS_R:
			continue
		var sc := d * 0.01 + float(BOSS_POW[String(e.kind)])
		if sc < bs:
			bs = sc
			best = e
	return best


static func launch_hunt(w, v: Dictionary):
	var s := st(w)
	var i := int(v.camp)
	if i < 0 or i >= w.camps.size():
		return null
	var c: Dictionary = w.camps[i]
	var b = boss_for(w, float(c.x), float(c.z))
	if b == null:
		v.hcd = w.T + HUNT_CD * 0.5
		return null
	s.hid = int(s.hid) + 1
	var hp: Vector2 = _rw().gate_out(w, i, 10.0)
	var h := {"id": "lh%d" % int(s.hid), "camp": i, "race": String(v.race), "vet": String(v.id), "n": HUNT_PARTY,
		"boss": String(b.id), "bk": String(b.kind), "x": hp.x, "z": hp.y, "bx": b.pos.x, "bz": b.pos.z, "st": "go",
		"t": 0.0, "phys": false, "ids": [], "ft": 0.0}
	s.hunts.append(h)
	v.am = 0.0
	v.hcd = w.T + HUNT_CD
	# campamento poblado: salen de verdad el veterano y los más fuertes
	if bool(c.get("pop", false)):
		var party: Array = []
		var vo = s.vref.get(String(v.id))
		if vo != null and not vo.gone:
			party.append(vo)
		var cand: Array = []
		for o in w.ents:
			if o.gone or o.dead or o.get("camp") == null or int(o.camp) != i or o == vo or o.get("perch") != null or o.get("king", false):
				continue
			if ["gue", "esc"].has(NpcAI.role(String(o.kind))):
				cand.append(o)
		cand.sort_custom(func(a, bb): return int(a.lvl) > int(bb.lvl))
		for o in cand:
			if party.size() >= HUNT_PARTY:
				break
			party.append(o)
		if not party.is_empty():
			_join_party(w, h, party)
	if _near_player(w, float(c.x), float(c.z), 200.0):
		w.msg("%s sale a cazar %s" % [vet_full(v), _al(String(b.kind))])
	return h


static func _al(kind: String) -> String:
	return "al %s" % String(Ref.mob(kind).get("n", kind))


static func _join_party(w, h: Dictionary, party: Array) -> void:
	h.phys = true
	h.ids = []
	for o in party:
		(h.ids as Array).append(String(o.id))
		o.lhunt = String(h.id)
		if not (o.get("lf") is Dictionary):
			o.lf = Needs.init(0.2, 0.2, 0.1)
			o.lf.t0 = w.T
		var lf: Dictionary = o.lf
		if bool(lf.get("sl", false)):
			wake(w, o)
		lf.g = "boss"
		lf.gt = 0.0
		lf.bd = INF
		lf.bt = 0.0
		lf.cd = 0.0
		o.lpose = 0


static func _near_player(w, x: float, z: float, r: float) -> bool:
	for q in w.plist():
		if JS.hypot(q.pos.x - x, q.pos.z - z) < r:
			return true
	return false


static func _hunt_of(w, id: String):
	for h in st(w).hunts:
		if String(h.id) == id:
			return h
	return null


static func _hunts_tick(w, s: Dictionary, dt: float) -> void:
	for h in (s.hunts as Array).duplicate():
		_hunt_step(w, s, h, dt)


static func _party(w, h: Dictionary) -> Array:
	var a: Array = []
	for id in h.ids:
		var o = w.find_ent(String(id))
		if o != null and not o.gone and not o.dead:
			a.append(o)
	return a


static func _hunt_step(w, s: Dictionary, h: Dictionary, dt: float) -> void:
	var b = w.find_ent(String(h.boss))
	h.t = float(h.t) + dt
	if b == null or float(b.get("dead", 0.0)) > 0.0 or b.gone:
		_end_hunt(w, s, h, "") # otro lo ha matado (o no está): vuelven
		return
	h.bx = b.pos.x
	h.bz = b.pos.z
	if bool(h.phys):
		var m := _party(w, h)
		if m.is_empty():
			h.phys = false
			if _near_player(w, float(h.x), float(h.z), 140.0):
				_end_hunt(w, s, h, "") # muertos a la vista: la cacería ha fracasado (la muerte del veterano: _vets_tick)
			return
		h.x = m[0].pos.x
		h.z = m[0].pos.z
		if JS.hypot(float(h.x) - b.pos.x, float(h.z) - b.pos.z) < 40.0:
			h.st = "fight"
		if String(h.st) == "fight":
			h.ft = float(h.ft) + dt
			_boss_strikes(w, b, m, dt)
			if float(b.hp) <= 0.0:
				_hunt_result(w, s, h, true, b)
				return
			if float(h.ft) > HUNT_FIGHT_MAX:
				_hunt_result(w, s, h, _roll_hunt(w, h, b), b)
		return
	# abstracto: marchan hacia el jefe
	var dx: float = float(h.bx) - float(h.x)
	var dz: float = float(h.bz) - float(h.z)
	var l := JS.hypot(dx, dz)
	if l > 30.0:
		var k := minf(l, HUNT_SPD * dt) / l
		h.x = float(h.x) + dx * k
		h.z = float(h.z) + dz * k
		if _near_player(w, float(h.x), float(h.z), MAT_R) and enabled(w) and w.spawning:
			_materialize_party(w, h)
		return
	if _near_player(w, b.pos.x, b.pos.z, 150.0) and not FLYERS.has(String(b.kind)) and w.spawning:
		_materialize_party(w, h) # que el jugador lo vea
		return
	_hunt_result(w, s, h, _roll_hunt(w, h, b), b)


static func _materialize_party(w, h: Dictionary) -> void:
	var race := String(h.race)
	var i := int(h.camp)
	var lvl: int = int(w.camps[i].get("lvl", 10)) if i >= 0 and i < w.camps.size() else 10
	var v = st(w).vets.get(String(h.vet))
	var party: Array = []
	for k in int(h.n):
		var role: String = ["gue", "esc", "gue", "exp"][k % 4]
		var kind: String = _rw().kind_for(race, role)
		var a := k * 2.2
		var o: Dictionary = _mobs().mk_mob(w, kind, float(h.x) + sin(a) * 2.0, float(h.z) + cos(a) * 2.0, null, {"lvl": lvl, "rar": 0})
		o.lhb = String(h.id)
		o.guard = "life"
		o.lhx = w.camps[i].x if i >= 0 and i < w.camps.size() else float(h.x)
		o.lhz = w.camps[i].z if i >= 0 and i < w.camps.size() else float(h.z)
		if k == 0 and v != null and bool(v.alive):
			bind_vet(w, v, o)
		party.append(o)
	_join_party(w, h, party)


static func _roll_hunt(w, h: Dictionary, b: Dictionary) -> bool:
	var s := st(w)
	var v = s.vets.get(String(h.vet))
	var lvl: float = float(v.lvl) if v != null else 10.0
	var unit: float = float(_rw().UNIT.get(String(h.race), 1.0))
	var pw: float = float(h.n) * unit * (1.0 + 0.06 * lvl) * 0.55
	var bp: float = float(BOSS_POW.get(String(b.kind), 5.0))
	var p := pw / (pw + bp)
	return _h(String(h.id), int(float(h.t) * 10.0) + 77) < p


## El jefe devuelve los golpes a los cazadores cercanos (no se cura mientras le cazan: mobs.gd update_boss).
static func _boss_strikes(w, b: Dictionary, m: Array, dt: float) -> void:
	b.lhit = w.T
	b.lbt = float(b.get("lbt", 1.0)) - dt
	if float(b.lbt) > 0.0:
		return
	var best = null
	var bd := float(b.r) + 3.2
	for o in m:
		var d := JS.hypot(o.pos.x - b.pos.x, o.pos.z - b.pos.z)
		if d < bd:
			bd = d
			best = o
	if best == null:
		b.lbt = 0.3
		return
	var def: Dictionary = Ref.mob(String(b.kind))
	b.lbt = 1.5
	var dx: float = best.pos.x - b.pos.x
	var dz: float = best.pos.z - b.pos.z
	var l := maxf(0.01, JS.hypot(dx, dz))
	b.face = atan2(dx, dz)
	b.pose = 1
	b.pose_t = 0.4
	_rw().strike(w, b, best, float(def.get("dmg", 16.0)) * 0.9, dx / l, dz / l)
	best.rwe = ""


static func _boss_goal(w, o: Dictionary, lf: Dictionary, dt: float):
	var h = _hunt_of(w, String(o.get("lhunt", o.get("lhb", ""))))
	if h == null:
		o.erase("lhunt")
		lf.g = ""
		_start(w, o, lf, "home")
		return null
	var b = w.find_ent(String(h.boss))
	if b == null or float(b.get("dead", 0.0)) > 0.0:
		return [0.0, 0.0, 0.0, false]
	lf.cd = maxf(0.0, float(lf.get("cd", 0.0)) - dt)
	o.rwe = ""
	var def: Dictionary = Ref.mob(String(o.kind))
	var dx: float = b.pos.x - o.pos.x
	var dz: float = b.pos.z - o.pos.z
	var l := JS.hypot(dx, dz)
	var reach: float = float(o.r) + float(b.r) + 1.0
	if l < reach:
		o.face = atan2(dx, dz)
		o.lpose = 0
		if float(lf.cd) <= 0.0:
			lf.cd = float(def.get("cd", 1.2))
			var dmg: float = float(o.get("dm", def.get("dmg", 10.0)))
			b.hp = maxf(0.0, float(b.hp) - dmg)
			b.lhit = w.T
			b.flash = 0.18
			b.bar_t = 5.0
			o.sw = 1.0
			o.pose = 1
			o.pose_t = 0.3
			if _near_player(w, b.pos.x, b.pos.z, 60.0):
				w.fx({"k": "floater", "p": Vector3(b.pos.x, b.pos.y + float(b.cy), b.pos.z), "n": int(dmg), "e": ""})
		return [0.0, 0.0, 0.0, true]
	var a := _h(String(o.id), 81) * TAU
	var tx: float = b.pos.x + sin(a) * reach * 0.8
	var tz: float = b.pos.z + cos(a) * reach * 0.8
	var sp: float = WALK * 1.3 if l > 45.0 else float(def.get("spd", 5.0))
	lf.bt = 0.0
	var r = _go(w, o, lf, tx, tz, sp, 0.3, dt)
	return r if r != null else [0.0, 0.0, 0.0, true]


static func _hunt_result(w, s: Dictionary, h: Dictionary, won: bool, b) -> void:
	var v = s.vets.get(String(h.vet))
	var bname: String = String(Ref.mob(String(h.bk)).get("n", h.bk))
	var bx: float = float(h.bx)
	var bz: float = float(h.bz)
	if won:
		if b != null and not b.gone:
			if b.get("boss", false):
				b.dead = 600.0
				b.hp = 0.0
				b.fight = false
				b.st = "walk"
				b.pose = 0
				if _near_player(w, b.pos.x, b.pos.z, 120.0):
					w.fx({"k": "die", "p": Vector3(b.pos.x, b.pos.y + float(b.cy), b.pos.z), "c": b.col})
			else:
				load("res://scripts/sim/wildlife.gd").nat_die(w, b, null)
				_mobs().remove_ent(w, b)
		var xp: float = float(BOSS_XP.get(String(h.bk), 100.0))
		if v != null and bool(v.alive):
			var vo = s.vref.get(String(v.id))
			if vo != null and not vo.gone:
				gain_xp(w, vo, xp, "boss")
			else:
				vet_xp(w, v, xp)
			v.deeds = int(v.get("deeds", 0)) + 1
			news(w, "%s ha cazado %s y se ha vuelto más fuerte" % [vet_full(v), _al(String(h.bk))], String(v.race), bx, bz)
		else:
			news(w, "%s han cazado %s" % [_rw().cap_first(_rw().the_pl(String(h.race))), _al(String(h.bk))], String(h.race), bx, bz)
		var key := "c%d" % int(h.camp)
		var cm := comm(w, key)
		cm.food = minf(10.0, float(cm.food) + 3.0)
	else:
		if v != null and bool(v.alive) and not bool(h.phys):
			v.alive = false
			v.dt = w.T
			v.eid = ""
			news(w, "%s ha caído ante el %s" % [vet_full(v), bname], String(v.race), bx, bz)
		elif v != null and bool(v.alive):
			v.am = 0.0
	_end_hunt(w, s, h, "")


static func _end_hunt(w, s: Dictionary, h: Dictionary, _txt: String) -> void:
	s.hunts.erase(h)
	for o in _party(w, h):
		o.erase("lhunt")
		var lf = o.get("lf")
		if lf is Dictionary:
			lf.g = ""
			_start(w, o, lf, "home")


# ======================================================================= ritmo lento (1 Hz)
static func _slow_tick(w, s: Dictionary) -> void:
	Mounts.check(w)
	_vets_tick(w, s)
	_spy().slow(w)
	# los grupos de caza materializados (lhb) que vuelven a casa desaparecen lejos de los jugadores
	for o in w.ents.duplicate():
		if o.gone or not o.has("lhb") or o.has("lhunt"):
			continue
		if not _near_player(w, o.pos.x, o.pos.z, MAT_R + 20.0):
			_mobs().remove_ent(w, o)


# ======================================================================= guardado / carga
static func save_data(w) -> Dictionary:
	var s := st(w)
	var vets: Array = []
	for v in s.vets.values():
		if int(v.camp) < 0:
			continue
		if not bool(v.alive) and w.T - float(v.get("dt", 0.0)) > VET_RESPAWN:
			continue
		vets.append({"id": String(v.id), "n": String(v.n), "race": String(v.race), "camp": int(v.camp), "lvl": int(v.lvl),
			"base": int(v.base), "xp": snappedf(float(v.xp), 0.1), "alive": bool(v.alive), "am": snappedf(float(v.get("am", 0.0)), 0.001),
			"deeds": int(v.get("deeds", 0)), "hcd": snappedf(float(v.get("hcd", 0.0)) - w.T, 0.1),
			"dt": snappedf(float(v.get("dt", 0.0)) - w.T, 0.1)})
	var cm := {}
	for k in s.comm:
		if String(k).begins_with("c"):
			cm[String(k)] = snappedf(float(s.comm[k].food), 0.01)
	var hunts: Array = []
	for h in s.hunts:
		hunts.append({"id": String(h.id), "camp": int(h.camp), "race": String(h.race), "vet": String(h.vet), "n": int(h.n),
			"boss": String(h.boss), "bk": String(h.bk), "x": snappedf(float(h.x), 0.01), "z": snappedf(float(h.z), 0.01), "t": snappedf(float(h.t), 0.1)})
	return {"v": 1, "vid": int(s.vid), "hid": int(s.hid), "vets": vets, "comm": cm, "hunts": hunts, "spy": _spy().save_data(w)}


## Tolerante: tipos raros, razas desconocidas o campamentos fuera de rango se ignoran.
static func load_data(w, d) -> void:
	if not (d is Dictionary):
		return
	var s := st(w)
	s.vets = {}
	s.vref = {}
	s.hunts = []
	if _num(d.get("vid")):
		s.vid = int(d.vid)
	if _num(d.get("hid")):
		s.hid = int(d.hid)
	var vets = d.get("vets")
	if vets is Array:
		for x in vets:
			if not (x is Dictionary) or not (x.get("id") is String) or not RACES.has(String(x.get("race", ""))):
				continue
			if not _num(x.get("camp")) or int(x.camp) < 0 or int(x.camp) >= maxi(1, w.camps.size()):
				continue
			var nm := String(x.get("n", ""))
			if nm == "" or banned(nm):
				nm = vet_name(String(x.race), String(x.id))
			var lvl := clampi(int(x.get("lvl", 1)) if _num(x.get("lvl")) else 1, 1, LVL_MAX)
			var base := clampi(int(x.get("base", lvl)) if _num(x.get("base")) else lvl, maxi(1, lvl - LVL_GAIN_MAX), lvl)
			s.vets[String(x.id)] = {"id": String(x.id), "n": nm, "race": String(x.race), "camp": int(x.camp), "lvl": lvl, "base": base,
				"xp": maxf(0.0, float(x.get("xp", 0.0)) if _num(x.get("xp")) else 0.0), "alive": bool(x.get("alive", true)),
				"am": clampf(float(x.get("am", 0.0)) if _num(x.get("am")) else 0.0, 0.0, 1.0), "deeds": int(x.get("deeds", 0)) if _num(x.get("deeds")) else 0,
				"hcd": w.T + (float(x.hcd) if _num(x.get("hcd")) else 0.0), "dt": w.T + (float(x.dt) if _num(x.get("dt")) else 0.0), "eid": ""}
	var cm = d.get("comm")
	if cm is Dictionary:
		for k in cm:
			if String(k).begins_with("c") and _num(cm[k]):
				comm(w, String(k)).food = clampf(float(cm[k]), 0.0, 10.0)
	var hs = d.get("hunts")
	if hs is Array:
		for x in hs:
			if not (x is Dictionary) or not (x.get("id") is String) or not BOSS_POW.has(String(x.get("bk", ""))):
				continue
			if not _num(x.get("x")) or not _num(x.get("z")) or not _num(x.get("camp")):
				continue
			s.hunts.append({"id": String(x.id), "camp": int(x.camp), "race": String(x.get("race", "orco")), "vet": String(x.get("vet", "")),
				"n": clampi(int(x.get("n", HUNT_PARTY)) if _num(x.get("n")) else HUNT_PARTY, 1, 6), "boss": String(x.get("boss", x.bk)),
				"bk": String(x.bk), "x": float(x.x), "z": float(x.z), "bx": float(x.x), "bz": float(x.z), "st": "go",
				"t": float(x.get("t", 0.0)) if _num(x.get("t")) else 0.0, "phys": false, "ids": [], "ft": 0.0})
	if d.get("spy") is Dictionary:
		_spy().load_data(w, d.spy)


static func _num(v) -> bool:
	return (v is float or v is int) and is_finite(float(v))
