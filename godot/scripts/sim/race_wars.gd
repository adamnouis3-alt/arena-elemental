## Guerras entre razas (not in the reference; user request): patrols that walk and talk, skirmishes between
## hostile races, raids on camps and forts, conquest, and strength that grows with holdings.
##
## FACTIONS: the five races of the camps (gob, orco, elfo, delfo, enano; npc_ai.gd faction()) plus "colina"
## (the men of the Salón de la Colina: recruits and the garrisons of the camps the player takes for them).
## HOSTILE is symmetric (tests/test_race_wars.gd checks it); only hostile factions ever fight each other.
##
## HOLDINGS: every w.camps entry (the two goblin camps of worldgen.gd and the four race settlements of
## civs_gen.gd) has an owner, at first its builder (c.civ, "gob" for goblin camps). A camp owned by someone
## else carries c.own, which camps.gd kind_for() reads, so its garrison respawns as the owner's kinds. The
## original architecture stays (c.civ never changes); race_wars_visual.gd plants the owner's banner.
##   power(race)        = 1 + 0.25·(holdings − 1)     (0.75 with none)
##   patrol size        = clamp(2 + holdings, 3, 6);  patrol level = camp lvl − 4 + 2·(holdings − 1)
##   raid size          = clamp(3 + 2·holdings, 4, 12)
##   raid interval      = clamp(720 / (0.5 + 0.5·holdings), 240, 1200) s
## A race left with no holdings takes its home back after REBUILD_T s ("reconstruyen").
## A camp taken in a real fight leaves survivors: one slave in the camp, one exile outside. They do not
## fight. When that race rebuilds its home, those people take up arms again.
##
## PATROLS: each camp of a race runs one patrol along route(w, i, k): out of the gate, a lobe towards a
## hostile neighbour (alternating between the two nearest each lap, so neighbours' patrols meet half way)
## and back. The patrol moves abstractly (a point on the route) and materialises as real mobs (o.rwp = id,
## leader o.hornb, wedge formation) only when a player comes within MAT_R m; mobs.gd's far despawn
## (140 m) dematerialises it again and the abstract point carries on from the leader's position. While near
## a player they talk (speech lines over their heads, SAY_T s; race_wars_visual.gd), halt now and then,
## spot hostile mobs within SPOT_R (shout, form a line and charge), fight (ai() below + npc_ai.gd steer:
## circling, guard, attack tokens, dodges, morale, flight, horns) and retreat when broken (≤ 40 % left and
## outnumbered): "¡Retirada!", flight, then home. A destroyed patrol comes back after PATROL_CD s.
##
## FIGHTS between mobs (never between friendly factions): enemy_for() picks the nearest hostile mob within
## ENGAGE_R, spreading attackers (score + 2.5 per attacker already on it) and preferring whoever attacks it.
## A hostile mob that is not driven by this module yet (a camp guard, an orc warband) is marked o.rwd and
## fights back. Swordsmen duel each other the Oathless way (duel_ai.gd: parries, chambers, ripostes); strike()
## lands a blow that got through (gob_esc's shield takes 70 %), else knockback; kill(): drops loot (players can
## loot after) but gives no XP.
## Players: a patrol that is not already fighting another race still attacks players it perceives
## (goblin_ai.gd). A side busy with a mob fight does not all turn: a player blow (phurt, hp lost
## outside strike()) peels the ones who were hit and the nearest others, about half, and the rest
## stay on the foe. Hurting a race's enemy still makes that other race an ally for ALLY_T s.
##
## RAIDS: every raid interval a race sends a war band from its holding nearest to the weakest hostile camp
## within RAID_RANGE m. The band marches abstractly and materialises near players like a patrol; at the
## target it assaults (garrison melee marked o.rwd) and takes the camp when no defender is left. Far from
## every player the raid is settled by resolve(): p = atk / (atk + def),
##   atk = n · UNIT[race] · power(race),  def = 0.6 · garrison · gs · UNIT[owner] · power(owner) · WALLS
## with ONE draw of the world RNG (w.r()); a failed raid weakens the garrison (gs −0.2), a won one flips
## the owner (gs 0.45); gs recovers GS_REGEN per second. Raids take minutes, conquest is slow and bounded.
## Conquest by the player: clearing a camp of a race hostile to la colina with ≥ 2 of your recruits near
## (recruits.gd) gives the camp to the hill town; its garrison then are hill guards (o.rwg) that fight the
## hill town's enemies and never the players.
##
## STATE: w meta "rw" (st()). Saved by save_data()/load_data() (save_game.gd "rw": owners, garrison strength,
## timers, raids, news). CO-OP: the host simulates; snapshot() is broadcast as {t:'rw'} on change (≤ 4 Hz)
## and every 2 s (owners, news, speech lines, raids for the map); clients apply it in on_msg().
## SAFETY: world.gd calls safe_tick(): if a tick ever dies half way (runtime error) the module stops after
## MAX_FAIL ticks instead of erroring every frame; mobs.gd only uses ai()'s result when it is an Array.
## Randomness: w.rnd only through Mobs.mk_mob (spawns), loot drops and resolve()'s single roll; every other
## choice hashes ids/counters (npc_ai.gd hrand), so the reference's stream is untouched otherwise.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Coop := preload("res://scripts/net/coop.gd")

const RACES := ["gob", "orco", "elfo", "delfo", "enano"]
const WAR_RACES := RACES + ["colina"]
const HOSTILE := {
	"gob": ["orco", "elfo", "enano", "colina", "hueste"],
	"orco": ["gob", "elfo", "enano", "colina", "hueste"],
	"elfo": ["gob", "orco", "delfo", "hueste"],
	"delfo": ["elfo", "enano", "colina", "hueste"],
	"enano": ["gob", "orco", "delfo", "hueste"],
	"hueste": ["gob", "orco", "elfo", "delfo", "enano"], # el ejército humano (human_army.gd)
	"colina": ["gob", "orco", "delfo"],
}
## plural names (for messages) and colours (map, banners, speech)
const PL := {"gob": "los goblins", "orco": "los orcos", "elfo": "los elfos", "delfo": "los elfos oscuros",
	"enano": "los enanos", "colina": "los hombres de la colina", "hueste": "los hombres"}
const SHORT := {"gob": "goblins", "orco": "orcos", "elfo": "elfos", "delfo": "elfos oscuros", "enano": "enanos", "colina": "la colina", "hueste": "hombres"}
const COL := {"gob": "#9adf3a", "orco": "#ff5a1a", "elfo": "#7affc0", "delfo": "#b060ff", "enano": "#6ac8ff", "colina": "#ffd24a", "hueste": "#e85a4a"}
## average worth of one warrior (hp × damage of the race multipliers, rounded)
const UNIT := {"gob": 1.0, "orco": 1.45, "elfo": 1.3, "delfo": 1.6, "enano": 1.45, "colina": 1.4, "hueste": 1.4}
const COLINA_KINDS := ["guardia_colina", "aldeano_colina", "aldeana_colina", "herrero_colina", "soldado_colina", "arquero_colina", "caballero_colina"]

const MAT_R := 115.0 # materialise a patrol / band within this distance of a player (< 140 m far despawn)
const KILLED_R := 132.0 # members vanished this close to a player were killed, not despawned
const ENGAGE_R := 24.0
const SPOT_R := 60.0
const TALK_R := 36.0
const HEAR_R := 14.0 # speech also goes to the message line
const SAY_T := 4.0
const WALK := 2.0
const RAID_WALK := 2.6
const CHARGE_K := 0.85
const PATROL_CD := 150.0
const PATROL_FIRST := 8.0
const RAID_FIRST := 360.0
const RAID_RANGE := 420.0
const RAID_SPD := 2.4
const MUSTER_T := 18.0
const MAX_RAIDS := 2
const GS_REGEN := 0.004
const WALLS := 1.3
const REBUILD_T := 600.0
const ALLY_T := 120.0
const PEEL_T := 15.0 # s a player blow keeps some of a busy side coming for the player
const PEEL_R := 70.0
const RETREAT_K := 0.4
const MAX_FAIL := 3
const ROLES := ["gue", "esc", "exp", "gue", "esc", "exp", "gue", "gue", "esc", "exp", "gue", "esc"]
## wedge (patrol) and line (charge) slots: [right, back] metres in the leader's frame
const WEDGE := [[0.0, 0.0], [-1.7, -1.8], [1.7, -1.8], [-3.4, -3.6], [3.4, -3.6], [0.0, -3.8], [-5.1, -5.4], [5.1, -5.4],
	[-1.7, -5.6], [1.7, -5.6], [-3.4, -7.4], [3.4, -7.4]]
const LINE := [[0.0, 0.0], [-2.2, -0.4], [2.2, -0.4], [-4.4, -0.8], [4.4, -0.8], [-6.6, -1.2], [6.6, -1.2], [-8.8, -1.6],
	[8.8, -1.6], [0.0, -2.6], [-3.3, -2.8], [3.3, -2.8]]

const LINES := {
	"gob": ["¡Huelo carne fresca!", "El jefe dice que no se come hasta encontrar algo brillante.", "Mis pies… ¿cuánto falta?",
		"Si vemos orcos, tú vas delante.", "¡Esa roca me ha mirado mal!", "Shh… algo se mueve entre los árboles.",
		"Botín, botín, botín…", "Los orcos huelen peor que nosotros. Bueno, casi.", "¿Y si nos volvemos y decimos que no había nadie?"],
	"orco": ["Marchad, gusanos.", "Hoy correrá sangre goblin.", "¡Por el caudillo!", "Mi hacha tiene hambre.",
		"Esos enanos se esconden bajo tierra como topos.", "No os separéis. Los elfos disparan desde los árboles.",
		"Al que se quede atrás, me lo como.", "Cuando caiga la fortaleza, el botín será nuestro.", "Mi lobo huele sangre.",
		"Los lobos no han comido hoy.", "Los goblins no montan. Se caen."],
	"elfo": ["El bosque está inquieto.", "Silencio. Escucha el viento.", "Los orcos han vuelto a talar los robles del norte.",
		"Mantened la formación.", "Huele a humo de forja orca.", "Las estrellas guían nuestros pasos.", "Que nadie pise los brotes."],
	"delfo": ["La luz del día quema.", "La Ciudadela exige tributo.", "Los enanos cavan demasiado hondo.", "Nadie nos verá llegar.",
		"Sombras, cubridnos.", "Que tiemblen los de la superficie."],
	"enano": ["¡Por la piedra y el martillo!", "Esta tierra es blanda, no me fío.", "Echo de menos mi forja.", "Barbas al viento, muchachos.",
		"Si veis elfos oscuros, cerrad filas.", "Una cerveza al volver, ¿eh?",
		"Cavamos hondo y golpeamos fuerte.", "En mi clan nadie retrocede.", "¿Cuánto oro dices que había?", "Las montañas guardan memoria.",
		"Me duelen las rodillas, no el brazo.", "Un buen filo no se presta. Ni a un primo.", "Mi abuelo decía: primero el escudo, luego la jarra.", "Huelo a orco. O es tu bota."],
	"colina": ["A tus órdenes.", "La colina no olvida.", "Detrás de ti.", "Mantengo la guardia.", "¡Por el Salón de la Colina!"],
	"hueste": ["¡Mantened la línea!", "Escudos juntos.", "¡Por los hombres!"],
}
const SHOUT := {"gob": "¡A por ellos!", "orco": "¡Aplastadlos!", "elfo": "¡Por el bosque!", "delfo": "¡Muerte desde la sombra!",
	"enano": "¡Cerrad filas!", "colina": "¡Por la colina!", "hueste": "¡Por los hombres! ¡Cargad!"}
const SPOT := {"gob": "¡%s! ¡Que no escapen!", "orco": "¡%s a la vista!", "elfo": "%s. Preparad las armas.", "delfo": "%s… a por ellos.",
	"enano": "¡%s! ¡Escudos arriba!", "colina": "¡%s!", "hueste": "¡%s!"}
const WIN := ["¡Victoria!", "Registrad los cuerpos.", "¡Ja! Ni sudar me han hecho sudar."]
const FLEE := "¡Retirada!"
static var _dip_overrides: Dictionary = {}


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


static var _c_duel = null


static func _duel():
	if _c_duel == null:
		_c_duel = load("res://scripts/sim/duel.gd")
	return _c_duel


static var _c_camps = null


static func _camps():
	if _c_camps == null:
		_c_camps = load("res://scripts/sim/camps.gd")
	return _c_camps


static var _c_rec = null


static func _rec():
	if _c_rec == null:
		_c_rec = load("res://scripts/sim/recruits.gd")
	return _c_rec


# ======================================================================= factions
static func hostile(a: String, b: String) -> bool:
	if a == "" or b == "" or a == b:
		return false
	var k := (a + "|" + b) if a < b else (b + "|" + a)
	if _dip_overrides.has(k):
		return bool(_dip_overrides[k])
	return (HOSTILE.get(a, []) as Array).has(b)


static func bind_dip(overrides: Dictionary) -> void:
	_dip_overrides = overrides


## Faction of a mob: npc_ai.gd's for the races (orco / orco_jefe → orco), "colina" for recruits, hill guards
## and the hill town's garrisons, "" for animals and everything else.
static func fac_of(o: Dictionary) -> String:
	if o.has("army"):
		return "hueste"
	if o.has("rec") or o.has("rwg") or COLINA_KINDS.has(String(o.get("kind", ""))):
		return "colina"
	var f: String = _npc().faction(String(o.get("kind", "")))
	return f if HOSTILE.has(f) else ""


static func the_pl(race: String) -> String:
	return String(PL.get(race, race))


static func cap_first(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s


static func kind_for(race: String, role: String) -> String:
	if race == "colina":
		return {"cap": "caballero_colina", "rey": "caballero_colina", "arq": "arquero_colina", "esc": "guardia_colina"}.get(role, "soldado_colina")
	var c: Dictionary = Ref.civ(race)
	return String(c.get("k", {}).get(role, c.get("k", {}).get("gue", "gob_gue")))


# ======================================================================= state
static func st(w) -> Dictionary:
	if not w.has_meta("rw"):
		w.set_meta("rw", {"own": [], "gs": [], "home": {}, "lost": {}, "tribes": {}, "raid_cd": {}, "raids": [], "pat": {}, "ally": {},
			"news": [], "says": [], "nid": 0, "rev": 0, "clr": [], "kills": {}, "fail": 0, "busy": false, "off": false})
	var s: Dictionary = w.get_meta("rw")
	if not s.has("tribes"):
		s.tribes = {}
	if w.has_meta("dip"):
		bind_dip(w.get_meta("dip").get("ovr", {}))
	else:
		_dip_overrides = {}
	if (s.own as Array).size() != w.camps.size():
		_init_camps(w, s)
	return s


static func _init_camps(w, s: Dictionary) -> void:
	var own: Array = s.own
	while own.size() < w.camps.size():
		var c: Dictionary = w.camps[own.size()]
		var o0 := String(c.get("civ", ""))
		own.append(o0 if o0 != "" else "gob")
		s.gs.append(1.0)
		s.clr.append(bool(c.get("cleared", false)))
	if own.size() > w.camps.size():
		own.resize(w.camps.size())
		s.gs.resize(w.camps.size())
		s.clr.resize(w.camps.size())
	# home of every race: its own settlement; goblins: their biggest camp
	var home := {}
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		var r := String(c.get("civ", ""))
		r = r if r != "" else "gob"
		if not home.has(r) or int(c.lvl) > int(w.camps[int(home[r])].lvl):
			home[r] = i
	s.home = home
	for i in w.camps.size():
		_apply_own(w, i, String(own[i]))


static func _apply_own(w, i: int, race: String) -> void:
	var c: Dictionary = w.camps[i]
	var o0 := String(c.get("civ", ""))
	if race == (o0 if o0 != "" else "gob"):
		c.erase("own")
	else:
		c.own = race


static func _bump(s: Dictionary) -> void:
	s.rev = int(s.rev) + 1


static func owner(w, i: int) -> String:
	var a: Array = st(w).own
	return String(a[i]) if i >= 0 and i < a.size() else ""


static func holdings(w, race: String) -> int:
	if race == "colina":
		return 1 if not load("res://scripts/world/landmarks.gd").town(w).is_empty() else 0
	var n := 0
	for r in st(w).own:
		if String(r) == race:
			n += 1
	return n


static func power(w, race: String) -> float:
	var h := holdings(w, race)
	return 0.75 if h == 0 else 1.0 + 0.25 * float(h - 1)


static func patrol_size(w, race: String) -> int:
	return clampi(2 + holdings(w, race), 3, 6)


static func raid_size(w, race: String) -> int:
	return clampi(5 + 2 * holdings(w, race), 6, 16)


static func lvl_bonus(w, race: String) -> int:
	return 2 * maxi(0, holdings(w, race) - 1)


static func raid_interval(w, race: String) -> float:
	return clampf(720.0 / (0.5 + 0.5 * float(holdings(w, race))), 240.0, 1200.0)


static func camp_name(w, i: int) -> String:
	var c: Dictionary = w.camps[i]
	var art := String(c.get("art", ""))
	return ("%s %s" % [art if art != "" else "el", String(c.n).to_lower()])


## Changes the owner of camp i. `how`: "raid" / "colina" / "rebuild" / "" (silent, loads and tests).
static func set_owner(w, i: int, race: String, how: String = "raid") -> void:
	var s := st(w)
	if i < 0 or i >= (s.own as Array).size():
		return
	var was := String(s.own[i])
	var freed := 0
	if how == "rebuild":
		freed = _free_survivors(w, i, race)
	s.own[i] = race
	s.gs[i] = 0.45 if how != "" else float(s.gs[i])
	_apply_own(w, i, race)
	_bump(s)
	for r in [was, race]:
		if RACES.has(r) and s.home.has(r):
			if owner(w, int(s.home[r])) != r:
				_start_tribe(w, s, r)
			else:
				_end_tribe(w, s, r)
		if holdings(w, r) == 0:
			if not s.lost.has(r):
				s.lost[r] = w.T
		else:
			s.lost.erase(r)
	if how == "" or was == race:
		return
	if how == "raid" or how == "colina":
		load("res://scripts/sim/diplomacy.gd").on_conquest(w, race, was)
	var c: Dictionary = w.camps[i]
	var txt := ""
	if how == "rebuild":
		txt = "%s recuperan %s" % [cap_first(the_pl(race)), camp_name(w, i)]
		if freed > 0:
			txt += " y los exiliados vuelven a las armas"
	elif race == "colina":
		txt = "¡La colina ha conquistado %s!" % camp_name(w, i)
	else:
		txt = "%s han conquistado %s" % [cap_first(the_pl(race)), camp_name(w, i)] + (" a %s" % the_pl(was) if was != "" else "")
	news(w, txt, race, float(c.x), float(c.z))


static func news(w, txt: String, race: String, x: float, z: float) -> void:
	var s := st(w)
	var n: Array = s.news
	n.append({"n": txt, "c": String(COL.get(race, "#ffffff")), "t": w.T, "x": x, "z": z})
	if n.size() > 8:
		n.pop_front()
	_bump(s)
	w.msg(txt)
	w.fx({"k": "conquest", "x": x, "z": z, "n": txt, "c": String(COL.get(race, "#ffffff"))})


# ======================================================================= tick
## world.gd sim() entry: runs tick() unless the module has failed MAX_FAIL times (runtime error half way).
static func safe_tick(w, dt: float) -> void:
	if w.camps.is_empty():
		return
	var s := st(w)
	if bool(s.off):
		return
	if bool(s.busy):
		s.fail = int(s.fail) + 1
		if int(s.fail) >= MAX_FAIL:
			s.off = true
			push_warning("race_wars: disabled after repeated errors")
			return
	s.busy = true
	tick(w, dt)
	s.busy = false


static func tick(w, dt: float) -> void:
	var s := st(w)
	_says_tick(s, dt)
	if not Coop.auth(w):
		return
	load("res://scripts/sim/diplomacy.gd").tick(w, dt)
	if not w.P.adm.noai:
		for i in w.camps.size():
			s.gs[i] = minf(1.0, float(s.gs[i]) + GS_REGEN * dt)
		_patrols(w, s, dt)
		_tribes_tick(w, s, dt)
		_raids(w, s, dt)
		_holdings_tick(w, s)
		_ally_tick(w, s)
	net_tick(w, s)


static func _says_tick(s: Dictionary, dt: float) -> void:
	var a: Array = s.says
	for i in range(a.size() - 1, -1, -1):
		a[i].t = float(a[i].t) - dt
		if float(a[i].t) <= 0:
			a.remove_at(i)


static func near_player(w, x: float, z: float, r: float) -> bool:
	for q in w.plist():
		if JS.hypot(q.pos.x - x, q.pos.z - z) < r:
			return true
	return false


static func player_dist(w, x: float, z: float) -> float:
	var d := INF
	for q in w.plist():
		d = minf(d, JS.hypot(q.pos.x - x, q.pos.z - z))
	return d


# ======================================================================= routes
static func gate_out(w, i: int, k: float = 8.0) -> Vector2:
	var c: Dictionary = w.camps[i]
	var ctr := Vector2(float(c.x), float(c.z))
	var g := ctr + Vector2(sin(float(c.get("ga", 0.0))), cos(float(c.get("ga", 0.0)))) * float(c.get("R", 20.0))
	var gp = c.get("gate_pos")
	if gp is Dictionary:
		g = Vector2(float(gp.x), float(gp.z))
	var d := (g - ctr).normalized() if g.distance_to(ctr) > 0.1 else Vector2(0, 1)
	return g + d * k


## Hostile neighbours of camp i (by the current owners), nearest first; all other camps if none.
static func neighbours(w, i: int) -> Array:
	var me := owner(w, i)
	var c: Dictionary = w.camps[i]
	var a: Array = []
	var b: Array = []
	for j in w.camps.size():
		if j == i:
			continue
		var cj: Dictionary = w.camps[j]
		var d := JS.hypot(float(cj.x) - float(c.x), float(cj.z) - float(c.z))
		(a if hostile(me, owner(w, j)) else b).append([d, j])
	a.sort_custom(func(p, q): return p[0] < q[0])
	b.sort_custom(func(p, q): return p[0] < q[0])
	return (a if not a.is_empty() else b).map(func(p): return int(p[1]))


## Patrol route of camp i on lap k: gate (outside), a lobe towards a hostile neighbour (the nearest on even
## laps, the second on odd ones), back. Waypoints are pulled towards the gate until they are on dry, open,
## gentle ground inside the map.
static func route(w, i: int, k: int = 0) -> Array:
	var c: Dictionary = w.camps[i]
	var p0 := gate_out(w, i)
	var nb := neighbours(w, i)
	var tgt := p0 + (p0 - Vector2(float(c.x), float(c.z))).normalized() * 150.0
	if not nb.is_empty():
		var j: int = nb[k % mini(2, nb.size())]
		tgt = Vector2(float(w.camps[j].x), float(w.camps[j].z))
	var dir := (tgt - p0).normalized() if tgt.distance_to(p0) > 1 else Vector2(0, 1)
	var reach := minf(p0.distance_to(tgt) * 0.5, 120.0)
	var perp := Vector2(-dir.y, dir.x)
	var pts := [p0, p0 + dir * reach * 0.45 + perp * 16.0, p0 + dir * reach, p0 + dir * reach * 0.55 - perp * 18.0]
	for n in pts.size():
		pts[n] = _dry(w, pts[n], p0)
	return pts


static func _dry(w, p: Vector2, home: Vector2) -> Vector2:
	for t in 10:
		var ok: bool = absf(p.x) < Terrain.HALF - 20 and absf(p.y) < Terrain.HALF - 20 and Terrain.ground(p.x, p.y) > 0.6 \
				and Terrain.slope_at(p.x, p.y) < 0.75 and not w.cols.blocked(p.x, p.y, 1.2)
		if ok:
			return p
		p = p.lerp(home, 0.2)
	return p


static func route_len(pts: Array) -> float:
	var L := 0.0
	for n in pts.size():
		L += (pts[n] as Vector2).distance_to(pts[(n + 1) % pts.size()])
	return L


# ======================================================================= patrols
static func _pat(w, s: Dictionary, i: int) -> Dictionary:
	var key := str(i)
	if not s.pat.has(key):
		var r := route(w, i, 0)
		s.pat[key] = {"id": "rwp%d" % i, "ci": i, "k": 0, "pts": r, "wi": 1, "x": (r[0] as Vector2).x, "z": (r[0] as Vector2).y,
			"phys": false, "cd": PATROL_FIRST + i * 3.0, "n0": 0, "lx": 0.0, "lz": 0.0, "hd": 0.0, "talk": 3.0, "tk": 0, "halt": 0.0,
			"fight": -99.0, "ret": false, "con": null, "won": 0.0, "race": owner(w, i)}
	return s.pat[key]


static func _patrols(w, s: Dictionary, dt: float) -> void:
	for i in w.camps.size():
		var race := owner(w, i)
		var p := _pat(w, s, i)
		if race == "colina" or not RACES.has(race):
			if bool(p.phys):
				_disband(w, p)
			continue
		if String(p.race) != race: # the camp changed hands: a new patrol of the new owner
			_disband(w, p)
			s.pat.erase(str(i))
			p = _pat(w, s, i)
			p.cd = 30.0
		p.cd = float(p.cd) - dt
		if bool(p.phys):
			_patrol_phys(w, s, p, dt)
		else:
			if float(p.cd) > 0:
				continue
			_advance_abstract(p, WALK, dt, w, i)
			if w.spawning and near_player(w, float(p.x), float(p.z), MAT_R) and not _raided(s, i):
				materialize(w, p, race, patrol_size(w, race), maxi(1, int(w.camps[i].lvl) - 4 + lvl_bonus(w, race)), false)


static func _raided(s: Dictionary, i: int) -> bool:
	for r in s.raids:
		if int(r.to) == i and String(r.st) == "assault":
			return true
	return false


## Abstract walk along p.pts; a lap ends at the gate and the next lap takes the other neighbour.
static func _advance_abstract(p: Dictionary, spd: float, dt: float, w, i: int) -> void:
	var pts: Array = p.pts
	var tg: Vector2 = pts[int(p.wi) % pts.size()]
	var cur := Vector2(float(p.x), float(p.z))
	var d := cur.distance_to(tg)
	var step := spd * dt
	if d <= step:
		p.x = tg.x
		p.z = tg.y
		_next_wp(w, p, i)
	else:
		var v := (tg - cur) / d * step
		p.x = cur.x + v.x
		p.z = cur.y + v.y


static func _next_wp(w, p: Dictionary, i: int) -> void:
	p.wi = int(p.wi) + 1
	if int(p.wi) >= (p.pts as Array).size() + 1: # back at the gate: next lap
		p.k = int(p.k) + 1
		p.pts = route(w, i, int(p.k)) if i >= 0 else p.pts
		p.wi = 1
	p.tk = int(p.tk) + 1
	if i >= 0 and _h(String(p.id), int(p.tk) * 13 + 5) < 0.35:
		p.halt = 6.0


static func _h(id: String, salt: int) -> float:
	return _npc().hrand({"id": id}, salt)


## Spawns a group in formation at p.x,z facing its next waypoint. Returns the members.
static func materialize(w, p: Dictionary, race: String, n: int, lvl: int, raid: bool) -> Array:
	var Mobs = _mobs()
	var tg: Vector2 = (p.pts as Array)[int(p.wi) % (p.pts as Array).size()]
	var hd := atan2(tg.x - float(p.x), tg.y - float(p.z))
	p.hd = hd
	var out: Array = []
	for k in n:
		var sl: Array = WEDGE[k]
		var off := _rot(float(sl[0]), float(sl[1]), hd)
		var x := float(p.x) + off.x
		var z := float(p.z) + off.y
		var o: Dictionary = Mobs.mk_mob(w, kind_for(race, ROLES[k]), x, z, null, {"lvl": lvl, "rar": 1 if k == 0 else 0})
		o.rwp = String(p.id)
		o.rws = k
		o.guard = "rw" # outside the wild spawn cap, like the landmark guardians
		o.hornb = k == 0 # the leader carries the war horn (npc_ai.gd)
		o.sdir = -1.0 if k % 2 == 1 else 1.0 # flankers spread to both sides
		o.rot_y = hd
		o.face = hd
		o.wt = 99.0
		o.rwhp = float(o.hp)
		out.append(o)
	p.phys = true
	p.n0 = n
	p.ret = false
	p.con = null
	p.lx = float(p.x)
	p.lz = float(p.z)
	_bump(st(w))
	return out


static func members(w, id: String) -> Array:
	var a: Array = []
	for o in w.ents:
		if not o.gone and String(o.get("rwp", "")) == id:
			a.append(o)
	a.sort_custom(func(x, y): return int(x.rws) < int(y.rws))
	return a


static func leader(w, id: String):
	var m := members(w, id)
	return m[0] if not m.is_empty() else null


static func _disband(w, p: Dictionary) -> void:
	for o in members(w, String(p.id)):
		_mobs().remove_ent(w, o)
	p.phys = false


## Physical patrol bookkeeping: leader position, losses, retreat, spotting, talking, the end of a patrol.
static func _patrol_phys(w, s: Dictionary, p: Dictionary, dt: float) -> void:
	var m := members(w, String(p.id))
	if m.is_empty():
		p.phys = false
		if near_player(w, float(p.lx), float(p.lz), KILLED_R) or bool(p.ret):
			# destroyed (or back home after a retreat): a new patrol later, from the gate
			p.cd = PATROL_CD
			p.pts = route(w, int(p.ci), int(p.k))
			p.wi = 1
			var g: Vector2 = p.pts[0]
			p.x = g.x
			p.z = g.y
		return
	var L: Dictionary = m[0]
	p.x = L.pos.x
	p.z = L.pos.z
	p.lx = L.pos.x
	p.lz = L.pos.z
	p.halt = maxf(0.0, float(p.halt) - dt)
	p.won = maxf(0.0, float(p.won) - dt)
	var fighting := false
	var foe = null
	for o in m:
		var e = w.find_ent(String(o.get("rwe", "")))
		if e != null and not e.gone and not e.dead:
			fighting = true
			foe = e
	if fighting:
		if w.T - float(p.fight) > 6.0: # a new skirmish: the leader shouts
			say(w, L, String(SHOUT.get(String(p.race), "¡A por ellos!")))
		p.fight = w.T
		p.con = null
		p.halt = 0.0
	elif w.T - float(p.fight) < 1.0 and w.T - float(p.fight) > 0.5 and not bool(p.ret):
		p.won = 4.0 # the field is ours: a short pause
		say(w, L, WIN[int(_h(String(p.id), int(w.T)) * WIN.size())])
	# broken: retreat home
	if fighting and not bool(p.ret) and m.size() <= maxi(1, int(ceil(float(p.n0) * RETREAT_K))):
		var en := 0
		for e in w.ents:
			if not e.gone and not e.dead and hostile(String(p.race), fac_of(e)) and JS.hypot(e.pos.x - L.pos.x, e.pos.z - L.pos.z) < 25:
				en += 1
		if en >= m.size():
			p.ret = true
			say(w, L, FLEE)
			for o in m:
				var e = w.find_ent(String(o.get("rwe", "")))
				_npc().start_flee(w, o, e if e != null else foe)
			p.pts = [gate_out(w, int(p.ci)) if int(p.ci) >= 0 else Vector2(float(p.x), float(p.z))]
			p.wi = 0
	# spotting hostile mobs: shout, line up and charge
	var near_player := player_dist(w, L.pos.x, L.pos.z) <= 60.0
	if not fighting and not bool(p.ret) and (near_player or int(w.T * 2) != int((w.T - dt) * 2)):
		var best = null
		var bd := SPOT_R
		for e in w.ents:
			if e.gone or e.dead or String(e.get("cap", "")) != "" or not _target_ok(e) or not hostile(String(p.race), fac_of(e)):
				continue
			var d := JS.hypot(e.pos.x - L.pos.x, e.pos.z - L.pos.z)
			if d < bd and _npc().los(w, L.pos + Vector3(0, 1.6, 0), e.pos + Vector3(0, 1.2, 0)):
				bd = d
				best = e
		if best != null:
			if p.con == null:
				say(w, L, String(SPOT.get(String(p.race), "¡%s!")) % cap_first(String(SHORT.get(fac_of(best), "enemigos"))))
			for ally in m:
				ally.aw = 2.0
				ally.aws = 2
				ally.angry = maxf(float(ally.get("angry", 0.0)), 15.0)
				ally.pose = 2
			p.con = {"x": best.pos.x, "z": best.pos.z}
			p.halt = 0.0
		else:
			p.con = null
	# home after a retreat: they go back inside
	if bool(p.ret) and int(p.ci) >= 0:
		var g := gate_out(w, int(p.ci), 2.0)
		if JS.hypot(L.pos.x - g.x, L.pos.z - g.y) < 4.0:
			for o in m:
				_mobs().remove_ent(w, o)
	_talk(w, p, m, dt)


## Speech while marching or resting with a player near (and never in a fight).
static func _talk(w, p: Dictionary, m: Array, dt: float) -> void:
	if w.T - float(p.fight) < 8.0 or bool(p.ret) or p.con != null:
		return
	var L: Dictionary = m[0]
	if player_dist(w, L.pos.x, L.pos.z) > TALK_R:
		return
	p.talk = float(p.talk) - dt * (2.0 if float(p.halt) > 0 else 1.0)
	if float(p.talk) > 0:
		return
	p.tk = int(p.tk) + 1
	var id := String(p.id)
	p.talk = 4.5 + 4.0 * _h(id, int(p.tk) * 7 + 1)
	var who: Dictionary = m[int(_h(id, int(p.tk) * 7 + 2) * m.size()) % m.size()]
	var lines: Array = LINES.get(String(p.race), LINES.gob)
	say(w, who, lines[int(_h(id, int(p.tk) * 7 + 3) * lines.size()) % lines.size()])


## A speech line over o's head (race_wars_visual.gd); close players also get it in the message line.
static func say(w, o: Dictionary, text: String) -> void:
	var s := st(w)
	var a: Array = s.says
	for x in a:
		if String(x.id) == String(o.id):
			a.erase(x)
			break
	a.append({"id": String(o.id), "n": text, "t": SAY_T, "c": String(COL.get(fac_of(o), "#ffffff"))})
	if a.size() > 16:
		a.pop_front()
	_bump(s)
	if JS.hypot(w.P.pos.x - o.pos.x, w.P.pos.z - o.pos.z) < HEAR_R:
		w.msg("%s: «%s»" % [_combat().mob_name(o), text])


# ======================================================================= AI (mobs.gd hook)
## mobs.gd update_mobs, for o.rec / o.rwp / o.rwd / o.rwg mobs: [mx, mz, sp, tgt, face] or null (null: the
## mob's own AI runs). mobs.gd still applies npc_ai.gd steer for driven humanoids (rwp / rwd races).
const L_TACTICS := preload("res://scripts/sim/tactics.gd")


static func ai(w, o: Dictionary, dt: float, t: float, night: bool):
	if o.has("rec"):
		return _rec().ai(w, o, dt, t)
	# Already fighting another race: a player blow peels some of this side, not the whole group.
	if Ref.mob(o.kind).has("gob") and peeling(w, o):
		o.wt = 99.0
		var rp = load("res://scripts/sim/goblin_ai.gd").gob_ai(w, o, dt, t, night)
		if rp is Array and rp.size() >= 4 and rp[3] != null:
			o.pose = 1 if String(o.get("st", "")) == "slam" else (1 if float(o.get("sw", 0.0)) > 0.05 else (2 if o.get("aim", false) else 0))
			return [rp[0], rp[1], rp[2], rp[3], false]
	var e = enemy_for(w, o, dt)
	if e != null:
		if o.has("rwd"):
			o.rwd_t = w.T
		return fight(w, o, e, dt, t)
	o.rwe = ""
	if o.has("rwd"):
		if w.T - float(o.get("rwd_t", 0.0)) > 20.0:
			o.erase("rwd")
		return null
	if o.has("rwg"):
		return _hold(w, o, dt)
	if o.has("rwp"):
		if o.has("army") and float(o.angry) > 0:
			return null # el jugador le ha pegado a un soldado: su propia IA se defiende
		if Ref.mob(o.kind).has("gob") and not _ally_skip(w, o):
			o.wt = 99.0 # no wander draws from goblin_ai.gd
			var r = load("res://scripts/sim/goblin_ai.gd").gob_ai(w, o, dt, t, night)
			if r is Array and r.size() >= 4 and r[3] != null:
				o.pose = 1 if String(o.get("st", "")) == "slam" else (1 if float(o.get("sw", 0.0)) > 0.05 else (2 if o.get("aim", false) else 0))
				return [r[0], r[1], r[2], r[3], false]
		return march(w, o, dt)
	return null


## True when o should leave a mob fight and come for the player. The group stays on its foe
## until someone in it lost hp outside strike() (phurt). Then the victims and the nearest
## others, about half, peel. One blow does not turn the whole patrol.
static func peeling(w, o: Dictionary) -> bool:
	var grp := _peel_group(w, o)
	if grp.is_empty():
		return false
	var now: float = float(w.T)
	var fighting := false
	var hurt: Array = []
	for e in grp:
		if _peel_foe_live(w, e):
			fighting = true
		if now - float(e.get("phurt", -1e9)) < PEEL_T:
			hurt.append(e)
	if not fighting or hurt.is_empty():
		return false
	var q = _peel_player(w, o)
	if q == null:
		return false
	var cap: int = _peel_cap(grp.size(), hurt.size())
	var ids: Array = []
	for e in hurt:
		ids.append(String(e.id))
	if ids.size() < cap:
		var rest: Array = []
		for e in grp:
			if now - float(e.get("phurt", -1e9)) >= PEEL_T:
				rest.append(e)
		rest.sort_custom(func(a, b):
			var da: float = JS.hypot(a.pos.x - q.pos.x, a.pos.z - q.pos.z)
			var db: float = JS.hypot(b.pos.x - q.pos.x, b.pos.z - q.pos.z)
			return da < db
		)
		for e in rest:
			if ids.size() >= cap:
				break
			ids.append(String(e.id))
	var on: bool = ids.has(String(o.id))
	if on and now - float(o.get("phurt", -1e9)) >= PEEL_T and float(o.angry) < 8.0:
		o.angry = 8.0 # nearest ally, not the one who was struck
	return on


static func _peel_cap(n: int, hurt_n: int) -> int:
	if n <= 1:
		return 1
	var half: int = int(ceil(float(n) / 2.0))
	return maxi(hurt_n, mini(n, maxi(2, half)))


static func _peel_foe_live(w, e: Dictionary) -> bool:
	var id := String(e.get("rwe", ""))
	if id == "":
		return false
	var f = w.find_ent(id)
	return f != null and not f.gone and not f.dead


static func _peel_group(w, o: Dictionary) -> Array:
	if o.has("rwp"):
		return members(w, String(o.rwp))
	var fac := fac_of(o)
	var out: Array = [o]
	for e in w.ents:
		if e == o or e.gone or e.dead or fac_of(e) != fac:
			continue
		if not (e.has("rwd") or e.has("rwp")):
			continue
		if JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) > 22.0:
			continue
		out.append(e)
	return out


static func _peel_player(w, o: Dictionary):
	var best = null
	var bd := PEEL_R
	for q in w.targets():
		if not q.alive:
			continue
		var d: float = JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
		if d < bd:
			bd = d
			best = q
	return best


static func _ally_skip(w, o: Dictionary) -> bool:
	var a: Dictionary = st(w).ally
	return float(a.get(fac_of(o), -1e9)) > w.T and w.T - float(o.get("phurt", -1e9)) > 15.0


static func _target_ok(e: Dictionary) -> bool:
	if e.get("folk", false) or e.get("boss", false) or e.kind == "golem":
		return false
	if String(e.get("bond", "")) == "esclavo" or String(e.get("bond", "")) == "peon" or String(e.get("exile", "")) != "":
		return false # slaves, camp workers and exiles are not fighters
	if e.tame and not e.has("rec"):
		return false # players' pets stay out of race wars
	if e.has("hill_guard") and not e.has("rwg"):
		return false # the town's own guards keep to the town
	return true


## The hostile mob o fights now (or null): sticky, spread over targets, attackers first. Re-chosen every .25 s.
static func enemy_for(w, o: Dictionary, dt: float, r: float = ENGAGE_R, anchor = null):
	var fac := fac_of(o)
	if fac == "":
		return null
	o.rwet = float(o.get("rwet", 0.0)) - dt
	var cur = w.find_ent(String(o.get("rwe", ""))) if String(o.get("rwe", "")) != "" else null
	if cur != null and (cur.gone or cur.dead or String(cur.get("cap", "")) != ""):
		cur = null
	var ap: Vector3 = o.pos if anchor == null else anchor
	if float(o.rwet) > 0 and (cur != null or String(o.get("rwe", "")) == ""):
		if cur == null:
			return null
		if JS.hypot(cur.pos.x - ap.x, cur.pos.z - ap.z) < r + 6:
			return cur
	o.rwet = 0.25
	var best = null
	var bs := INF
	for e in w.ents:
		if e == o or e.gone or e.dead or String(e.get("cap", "")) != "" or not _target_ok(e):
			continue
		if not hostile(fac, fac_of(e)):
			continue
		var d := JS.hypot(e.pos.x - ap.x, e.pos.z - ap.z)
		if d > (r + 6.0 if e == cur else r) or absf(e.pos.y - o.pos.y) > 4.0:
			continue
		var sc := JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z)
		if String(e.get("rwe", "")) == String(o.id):
			sc -= 4.0
		if e == cur:
			sc -= 3.0
		if sc < bs + 2.5: # only count attackers for the close candidates
			var att := 0
			for x in w.ents:
				if x != o and not x.gone and String(x.get("rwe", "")) == String(e.id):
					att += 1
			sc += 2.5 * float(att)
		if sc < bs:
			bs = sc
			best = e
	o.rwe = String(best.id) if best != null else ""
	if best != null and not best.tame and not (best.has("rwp") or best.has("rwd") or best.has("rwg") or best.has("rec")):
		var role: String = _npc().role(String(best.kind))
		if best.get("perch") == null and role != "arq" and role != "cha":
			best.rwd = "x" # it fights back (camp guard, warband...)
			best.rwd_t = w.T
			best.rwhp = float(best.hp)
	return best


## Melee against a mob: approach, telegraphed blow when in reach and the attack timer runs out (npc_ai.gd
## steer holds it while circling), strike(). Returns [mx, mz, sp, e, false]. Mobs npc_ai.gd does not drive
## (recruits, hill-town garrisons) get the duel steering here.
static func fight(w, o: Dictionary, e: Dictionary, dt: float, t: float) -> Array:
	var def: Dictionary = Ref.mob(o.kind)
	o.sw = maxf(0.0, float(o.get("sw", 0.0)) - dt * 2.2)
	var dx: float = e.pos.x - o.pos.x
	var dz: float = e.pos.z - o.pos.z
	var l := JS.hypot(dx, dz)
	if l < 0.01:
		l = 0.01
	o.face = atan2(dx, dz)
	var reach: float = float(o.r) + 1.35 + float(e.r) * 0.3
	var spd: float = float(def.get("spd", 5.0))
	var mx := dx / l
	var mz := dz / l
	var sp := spd if l > reach - 0.2 else 0.0
	var D = _duel()
	var duelist: bool = load("res://scripts/sim/duel_ai.gd").owns(o) # swordsmen duel (duel_ai.gd via npc_ai.gd steer)
	if duelist:
		pass
	elif float(o.atk) > 0 and float(o.atk) <= float(D.WINDUP) and l < reach + float(D.WIND_SLACK):
		o.wind = float(o.atk)
	elif o.get("tame", false):
		o.wind = 0.0
	var arm_ok: bool = (int(o.get("parts", 0)) & 2) == 0
	if not duelist and l < reach and float(o.atk) <= 0 and absf(e.pos.y - o.pos.y) < 2.2 and arm_ok and float(o.get("flee", 0.0)) <= 0:
		o.atk = float(def.get("cd", 1.2)) * (1.4 if float(o.get("slow", 0.0)) > 0 else 1.0)
		o.sw = 1.0
		o.pose = 1
		o.wind = 0.0
		strike(w, o, e, float(o.get("dm", def.get("dmg", 8.0))), dx / l, dz / l)
		o.kx = float(o.kx) - dx / l * 1.5
		o.kz = float(o.kz) - dz / l * 1.5
	elif not duelist:
		o.pose = 1 if float(o.sw) > 0.05 else 0
	var N = _npc()
	if not N.drives(o):
		var s2 = N.steer(w, o, e, mx, mz, sp, dt, t)
		if s2 is Array and s2.size() >= 3:
			mx = s2[0]
			mz = s2[1]
			sp = s2[2]
	return [mx, mz, sp, e, false]


## A mob's blow on a mob. Tame targets (recruits) go through pets.gd pet_hurt (recruits.gd mitigates there).
static func strike(w, o: Dictionary, e: Dictionary, dmg: float, nx: float, nz: float) -> void:
	if e.gone or e.dead:
		return
	if e.tame:
		if Coop.auth(w):
			e.kx = float(e.kx) + nx * 2.0
			e.kz = float(e.kz) + nz * 2.0
			e.rwby = String(o.id)
			load("res://scripts/sim/pets.gd").pet_hurt(w, e, dmg, o)
		return
	var D = _duel()
	var from: Vector3 = o.pos
	var near_p := JS.hypot(w.P.pos.x - e.pos.x, w.P.pos.z - e.pos.z) < 45
	var c := Vector3(e.pos.x, e.pos.y + float(e.cy), e.pos.z)
	if D.shield_up(e, from): # gob_esc's shield (a swordsman's own guard was already checked: duel_ai.gd receive)
		dmg *= 0.3
		if near_p:
			w.fx({"k": "block", "p": c})
	else:
		e.kx = float(e.kx) + nx * 2.5
		e.kz = float(e.kz) + nz * 2.5
	dmg = maxf(1.0, JS.js_round(dmg))
	e.hp = maxf(0.0, float(e.hp) - dmg)
	load("res://scripts/sim/retaliation.gd").mark(w, e, o)
	e.flash = 0.18
	e.bar_t = 5.0
	e.rwhp = float(e.hp)
	e.eng = true
	if String(e.get("rwe", "")) == "":
		e.rwe = String(o.id)
	if near_p:
		w.fx({"k": "floater", "p": c, "n": dmg, "e": ""})
	if e.hp <= 0:
		kill(w, e, o)


## Death of a mob at another mob's hand: body, loot (no XP), camp conquest check.
static func kill(w, e: Dictionary, killer: Dictionary) -> void:
	var C = _combat()
	var c: Vector3 = C.g_center(e)
	_npc().on_death(w, e)
	w.fx({"k": "die", "p": c, "c": e.col})
	var def: Dictionary = Ref.mob(e.kind)
	var k := 0
	for dr in def.get("drops", []):
		if w.r() < float(dr[3]) * 0.6:
			var a := int(dr[1])
			C.drop_loot(w, String(dr[0]), a + int(w.r() * (int(dr[2]) - a + 1)), Vector3(c.x + sin(k * 2.1) * 1.1, c.y, c.z + cos(k * 2.1) * 1.1))
		k += 1
	load("res://scripts/sim/civs.gd").coin_drop(w, e, c)
	var camp = e.get("camp")
	var kf := fac_of(killer)
	load("res://scripts/sim/diplomacy.gd").on_kill(w, e, "jugador" if killer.get("player", false) else kf)
	var s := st(w)
	s.kills[kf] = int(s.kills.get(kf, 0)) + 1
	var nm: String = C.mob_name(e)
	if camp != null:
		_camps().on_leader_down(w, e) # leader's death weakens the camp before the body is removed (camps.gd)
	_mobs().remove_ent(w, e)
	if JS.hypot(w.P.pos.x - c.x, w.P.pos.z - c.z) < 60 and w.T - float(w.get_meta("rw_kmsg", -9.0)) > 1.5:
		w.set_meta("rw_kmsg", w.T)
		w.msg("%s cae ante %s" % [nm, the_pl(kf)])
	if killer.has("rec"):
		_rec().on_kill(w, killer, e)
	if camp != null:
		_defender_lost(w, int(camp), kf)


## Marching in formation along the route (patrols) or to the target (raids); followers keep their slot.
static func march(w, o: Dictionary, dt: float) -> Array:
	var s := st(w)
	var g = _group(s, String(o.rwp))
	if g != null and String(g.get("st", "")) == "muster":
		return [0.0, 0.0, 0.0, null, true]
	o.sw = maxf(0.0, float(o.get("sw", 0.0)) - dt * 2.2)
	o.pose = 0
	if g == null:
		return [0.0, 0.0, 0.0, null, false]
	var m := members(w, String(o.rwp))
	if m.is_empty():
		return [0.0, 0.0, 0.0, null, false]
	var L: Dictionary = m[0]
	var raid: bool = g.has("to")
	var base: float = RAID_WALK if raid else WALK
	var spd: float = float(Ref.mob(o.kind).get("spd", 5.0))
	var con = g.get("con")
	if L == o:
		if bool(g.get("ret", false)):
			base = spd * 0.9
		var tx := 0.0
		var tz := 0.0
		if con != null:
			tx = float(con.x)
			tz = float(con.z)
			base = spd * CHARGE_K
		else:
			var pts: Array = g.pts
			if raid and int(g.wi) >= pts.size():
				return [0.0, 0.0, 0.0, null, true]
			var wp: Vector2 = pts[int(g.wi) if raid else int(g.wi) % pts.size()]
			tx = wp.x
			tz = wp.y
			if JS.hypot(tx - o.pos.x, tz - o.pos.z) < 2.5:
				if raid:
					g.wi = mini(int(g.wi) + 1, pts.size())
				elif not bool(g.get("ret", false)):
					_next_wp(w, g, int(g.ci))
				return [0.0, 0.0, 0.0, null, false]
		if (float(g.get("halt", 0.0)) > 0 or float(g.get("won", 0.0)) > 0) and con == null and not raid:
			return [0.0, 0.0, 0.0, null, false]
		# a leader that cannot get through (wall, tree line) gives up on that waypoint
		if float(o.get("mv", 0.0)) < 0.3:
			o.rwst = float(o.get("rwst", 0.0)) + dt
			if o.rwst > 3.0 and con == null:
				o.rwst = 0.0
				if raid:
					g.wi = mini(int(g.wi) + 1, (g.pts as Array).size())
				elif not bool(g.get("ret", false)):
					_next_wp(w, g, int(g.ci))
		else:
			o.rwst = 0.0
		var dx: float = tx - o.pos.x
		var dz: float = tz - o.pos.z
		var l := maxf(0.01, JS.hypot(dx, dz))
		g.hd = JS.lerp_js(float(g.hd), float(g.hd) + JS.wrap_a(atan2(dx, dz) - float(g.hd)), minf(1.0, dt * 2.0))
		# wait for stragglers
		var lag := 0.0
		for f in m:
			lag = maxf(lag, JS.hypot(f.pos.x - o.pos.x, f.pos.z - o.pos.z) - 8.0)
		var k := clampf(1.0 - lag / 10.0, 0.35, 1.0) if con == null else 1.0
		var via = L_TACTICS.go_to(w, o, Vector3(tx, o.pos.y, tz), base * k, dt) # muralla en medio: por la puerta (tactics.gd)
		if via is Array:
			return [via[0], via[1], base * k, null, false]
		return [dx / l, dz / l, base * k, null, false]
	# follower: slot in the leader's frame (wedge, or a line when charging)
	var slots: Array = LINE if con != null else WEDGE
	var idx := m.find(o)
	var sl: Array = slots[mini(idx, slots.size() - 1)]
	var hd: float = float(g.hd)
	var off := _rot(float(sl[0]), float(sl[1]), hd)
	var tx2: float = L.pos.x + off.x
	var tz2: float = L.pos.z + off.y
	var dx2: float = tx2 - o.pos.x
	var dz2: float = tz2 - o.pos.z
	var d := JS.hypot(dx2, dz2)
	var lv := Vector2(float(L.vx), float(L.vz))
	if d < 0.45:
		if lv.length() < 0.3:
			o.face = float(L.rot_y) if float(g.get("halt", 0.0)) <= 0 else atan2(L.pos.x - o.pos.x, L.pos.z - o.pos.z)
			return [0.0, 0.0, 0.0, null, true]
		return [lv.x / lv.length(), lv.y / lv.length(), lv.length(), null, false]
	# steer to the slot, matching the leader's pace plus a catch-up term
	var want := Vector2(dx2, dz2) / d * minf(spd * 0.9, lv.length() + d * 1.4) + lv * 0.5
	var wl := want.length()
	if wl < 0.05:
		return [0.0, 0.0, 0.0, null, false]
	return [want.x / wl, want.y / wl, minf(wl, spd * 0.9), null, false]


static func _rot(rx: float, back: float, hd: float) -> Vector2:
	# leader frame: forward (sin hd, cos hd), right (cos hd, -sin hd); back is negative-forward
	return Vector2(sin(hd) * back + cos(hd) * rx, cos(hd) * back - sin(hd) * rx)


static func _group(s: Dictionary, id: String):
	for p in s.pat.values():
		if String(p.id) == id:
			return p
	for r in s.raids:
		if String(r.id) == id:
			return r
	return s.get("army", {}).get(id) # compañías de la hueste (human_army.gd)


## Hill-town garrison idle: back to its post, facing out of the camp.
static func _hold(w, o: Dictionary, dt: float) -> Array:
	o.sw = maxf(0.0, float(o.get("sw", 0.0)) - dt * 2.2)
	o.pose = 0
	var h = o.get("home")
	if h is Dictionary:
		var dx: float = float(h.x) - o.pos.x
		var dz: float = float(h.z) - o.pos.z
		var l := JS.hypot(dx, dz)
		if l > 1.5:
			o.face = atan2(dx, dz)
			return [dx / l, dz / l, 2.2, null, false]
	var c = w.camps[int(o.camp)] if o.get("camp") != null and int(o.camp) < w.camps.size() else null
	if c != null:
		o.face = atan2(o.pos.x - float(c.x), o.pos.z - float(c.z))
	return [0.0, 0.0, 0.0, null, true]


## npc_ai.gd _decide hook: [allies, enemies, near allies, pressing] seen by o (race-war mobs and recruits).
static func morale(w, o: Dictionary) -> Array:
	var fac := fac_of(o)
	var allies := 1
	var enemies := 0
	var near: Array = []
	var pressing := 0
	for e in w.ents:
		if e == o or e.gone or e.dead or String(e.get("cap", "")) != "" or e.get("folk", false):
			continue
		var dd := JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z)
		if dd > 20.0:
			continue
		var ef := fac_of(e)
		if ef == fac:
			allies += 1
			if dd < 4.0:
				near.append(e)
			if bool(e.get("press", false)):
				pressing += 1
		elif hostile(fac, ef) and _target_ok(e):
			enemies += 1
		elif e.tame and fac != "colina" and fac != "hueste":
			enemies += 1 # players' pets
	for q in w.plist():
		if q.alive and JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z) < 20.0:
			if fac == "colina" or fac == "hueste":
				allies += 1
			elif not _ally_skip(w, o):
				enemies += 1
	return [allies, enemies, near, pressing]


# ======================================================================= raids
## Supervivientes que pasan a bandas dispersas: patrullan alrededor de su antigua fortaleza y reúnen fuerza.
static func _start_tribe(w, s: Dictionary, race: String) -> void:
	if s.tribes.has(race):
		return
	var i := int(s.home[race])
	var c: Dictionary = w.camps[i]
	s.tribes[race] = {"race": race, "home": i, "x": float(c.x), "z": float(c.z), "age": 0.0, "strength": 4.0, "phase": 0, "cd": 0.0, "retry": 0.0}
	news(w, "%s se dispersan en tribus y vagan cerca de su antigua fortaleza" % cap_first(the_pl(race)), race, float(c.x), float(c.z))


static func _end_tribe(w, s: Dictionary, race: String) -> void:
	var key := "tribe_" + race
	if s.pat.has(key):
		_disband(w, s.pat[key])
		s.pat.erase(key)
	s.tribes.erase(race)


static func _tribes_tick(w, s: Dictionary, dt: float) -> void:
	for race in RACES:
		if not s.home.has(race) or owner(w, int(s.home[race])) == race:
			_end_tribe(w, s, race)
			continue
		if not s.tribes.has(race):
			_start_tribe(w, s, race)
		var t: Dictionary = s.tribes[race]
		t.age = float(t.age) + dt
		t.strength = minf(10.0, float(t.strength) + dt / 150.0) # caza y saqueo abstractos, lejos del jugador
		t.cd = maxf(0.0, float(t.cd) - dt)
		t.retry = maxf(0.0, float(t.get("retry", 0.0)) - dt)
		var c: Dictionary = w.camps[int(t.home)]
		var phase := int(floorf(float(t.age) / 45.0))
		if phase != int(t.phase):
			t.phase = phase
		var a := float(phase) * 1.571
		var goal := Vector2(float(c.x) + cos(a) * 85.0, float(c.z) + sin(a) * 85.0)
		var cur := Vector2(float(t.x), float(t.z))
		var d := cur.distance_to(goal)
		if d > 0.1:
			var step := minf(d, 1.0 * dt)
			cur = cur.move_toward(goal, step)
			t.x = cur.x
			t.z = cur.y
		var key: String = "tribe_" + String(race)
		var p: Dictionary = s.pat.get(key, {})
		if not p.is_empty() and bool(p.phys):
			_patrol_phys(w, s, p, dt)
		else:
			if not p.is_empty():
				p.cd = maxf(0.0, float(p.get("cd", 0.0)) - dt)
		if (p.is_empty() or not bool(p.get("phys", false))) and w.spawning and float(t.cd) <= 0.0 and float(p.get("cd", 0.0)) <= 0.0 and near_player(w, cur.x, cur.y, MAT_R):
			p = {"id": key, "ci": int(t.home), "k": phase, "pts": route(w, int(t.home), phase), "wi": 1,
				"x": cur.x, "z": cur.y, "phys": false, "cd": 0.0, "n0": 0, "lx": cur.x, "lz": cur.y, "hd": 0.0,
				"talk": 3.0, "tk": 0, "halt": 0.0, "fight": -99.0, "ret": false, "con": null, "won": 0.0, "race": race}
			s.pat[key] = p
			materialize(w, p, race, clampi(roundi(float(t.strength)), 3, 10), maxi(1, int(c.lvl) - 2), false)
			t.cd = 120.0
		if float(t.age) >= REBUILD_T and float(t.strength) >= 8.0 and float(t.retry) <= 0.0 and not _race_raid(s, race):
			launch_raid(w, race, true)


static func _race_raid(s: Dictionary, race: String) -> bool:
	for r in s.raids:
		if String(r.race) == race:
			return true
	return false


static func _raids(w, s: Dictionary, dt: float) -> void:
	var ri := 0
	for race in WAR_RACES:
		ri += 1
		if holdings(w, race) == 0:
			continue
		if not s.raid_cd.has(race):
			s.raid_cd[race] = RAID_FIRST + ri * 60.0
		s.raid_cd[race] = float(s.raid_cd[race]) - dt
		if float(s.raid_cd[race]) <= 0:
			s.raid_cd[race] = raid_interval(w, race)
			launch_raid(w, race)
	for r in (s.raids as Array).duplicate():
		_raid_tick(w, s, r, dt)


## Picks the weakest hostile camp within RAID_RANGE of the race's holdings and sends a band. Returns it or null.
static func launch_raid(w, race: String, retake: bool = false):
	var s := st(w)
	if not WAR_RACES.has(race):
		return null
	if retake and (not RACES.has(race) or not s.home.has(race) or not s.tribes.has(race)):
		return null
	if holdings(w, race) == 0 and not retake:
		return null
	if (s.raids as Array).size() >= MAX_RAIDS:
		return null
	for r in s.raids:
		if String(r.race) == race:
			return null
	var best = null
	var bs := INF
	var base := Vector2.ZERO
	if race == "colina":
		var L: Dictionary = load("res://scripts/world/landmarks.gd").town(w)
		if L.is_empty():
			return null
		base = load("res://scripts/world/landmarks.gd").to_world(L, 2.0, 126.0)
	elif retake and s.tribes.has(race):
		var tribe: Dictionary = s.tribes[race]
		base = Vector2(float(tribe.x), float(tribe.z))
	for j in w.camps.size():
		if retake and j != int(s.home.get(race, -2)):
			continue
		if not hostile(race, owner(w, j)):
			continue
		var cj: Dictionary = w.camps[j]
		var sources: Array = []
		if race == "colina" or retake:
			sources.append([-1, base])
		else:
			for i in w.camps.size():
				if owner(w, i) == race:
					sources.append([i, gate_out(w, i)])
		for src in sources:
			var d: float = (src[1] as Vector2).distance_to(Vector2(float(cj.x), float(cj.z)))
			if d > (RAID_RANGE * 1.6 if race == "colina" or retake else RAID_RANGE):
				continue
			var sc := d * (0.6 + 0.4 * float(s.gs[j]))
			if sc < bs:
				bs = sc
				best = [int(src[0]), j, src[1]]
	if best == null:
		return null
	var fr: int = best[0]
	var to: int = best[1]
	s.nid = int(s.nid) + 1
	var a: Vector2 = best[2]
	var b := gate_out(w, to, 10.0)
	var ct := Vector2(float(w.camps[to].x), float(w.camps[to].z))
	var mid := _dry(w, a.lerp(b, 0.5), a)
	var n := roundi(float(s.tribes[race].strength)) if retake and s.tribes.has(race) else raid_size(w, race)
	n += load("res://scripts/sim/diplomacy.gd").raid_help(w, race, owner(w, to))
	load("res://scripts/sim/diplomacy.gd").on_raid(w, race, owner(w, to))
	var r := {"id": "rwr%d" % int(s.nid), "race": race, "fr": fr, "to": to, "n": n, "n0": n,
		"lvl": maxi(1, (30 if race == "colina" or retake else int(w.camps[fr].lvl)) - 2 + lvl_bonus(w, race)), "pts": [a, mid, b, ct], "wi": 1, "x": a.x, "z": a.y,
		"phys": false, "st": "muster", "mt": MUSTER_T, "hd": 0.0, "lx": a.x, "lz": a.y, "t0": w.T, "fight": -99.0}
	r.retake = retake
	if retake:
		s.tribes[race].retry = 300.0
	s.raids.append(r)
	_bump(s)
	var txt := ("Los hombres de la colina reúnen una hueste en el Salón y marchan contra %s" % camp_name(w, to)) if race == "colina" else ("Los exiliados de %s reúnen fuerza para recuperar %s" % [String(w.camps[int(s.home[race])].n), camp_name(w, to)] if retake else "%s reúnen una hueste y marchan contra %s" % [cap_first(the_pl(race)), camp_name(w, to)])
	if near_player(w, a.x, a.y, 300.0) or near_player(w, ct.x, ct.y, 300.0):
		w.msg(txt)
	return r


static func _raid_tick(w, s: Dictionary, r: Dictionary, dt: float) -> void:
	var to: int = int(r.to)
	var race := String(r.race)
	if not hostile(race, owner(w, to)): # someone else took it, or it is already ours
		_end_raid(w, s, r, "")
		return
	var c: Dictionary = w.camps[to]
	if String(r.get("st", "")) == "muster":
		r.mt = float(r.get("mt", MUSTER_T)) - dt
		if not bool(r.phys) and w.spawning and near_player(w, float(r.x), float(r.z), MAT_R):
			load("res://scripts/sim/siege.gd").materialize(w, r, race, int(r.n), int(r.lvl))
		if float(r.mt) > 0.0:
			return
		r.st = "march"
		_bump(s)
	if bool(r.phys):
		var m := members(w, String(r.id))
		if m.is_empty():
			r.phys = false
			if near_player(w, float(r.lx), float(r.lz), KILLED_R):
				_end_raid(w, s, r, "%s: el ataque de %s ha fracasado" % [cap_first(camp_name(w, to)), the_pl(race)])
				s.gs[to] = maxf(0.25, float(s.gs[to]) - 0.2)
			return
		# A siege band (siege.gd, r.sg) marches, deploys and breaches. Anything else keeps the old assault.
		if load("res://scripts/sim/siege.gd").raid_phys(w, s, r, m, dt):
			return
		r.n = m.size()
		var L: Dictionary = m[0]
		r.x = L.pos.x
		r.z = L.pos.z
		r.lx = L.pos.x
		r.lz = L.pos.z
		var dc := JS.hypot(L.pos.x - float(c.x), L.pos.z - float(c.z))
		if String(r.st) == "march" and dc < float(c.get("R", 20.0)) + 30.0:
			r.st = "assault"
			say(w, L, String(SHOUT.get(race, "¡Al asalto!")))
			if near_player(w, float(c.x), float(c.z), 200.0):
				w.msg("¡%s asaltan %s!" % [cap_first(the_pl(race)), camp_name(w, to)])
		if String(r.st) == "assault":
			if not bool(c.pop):
				resolve(w, r) # the garrison is not there (nobody near the camp): settle it
				return
			for e in w.ents: # the garrison comes out to fight
				if not e.gone and e.get("camp") != null and int(e.camp) == to and not e.has("rwd") and e.get("perch") == null:
					var role: String = _npc().role(String(e.kind))
					if role != "arq" and role != "cha" and fac_of(e) != race:
						e.rwd = String(r.id)
						e.rwd_t = w.T
						e.rwhp = float(e.hp)
			if _defenders(w, to) == 0:
				conquer(w, r)
		return
	# abstract
	if String(r.st) == "march":
		_advance_raid(r, dt)
		if int(r.wi) >= (r.pts as Array).size():
			if bool(c.pop) and near_player(w, float(c.x), float(c.z), 130.0):
				# players at the camp: the band arrives for real
				r.wi = (r.pts as Array).size() - 1
				load("res://scripts/sim/siege.gd").materialize(w, r, race, int(r.n), int(r.lvl))
				r.st = "assault"
			else:
				resolve(w, r)
			return
		if w.spawning and near_player(w, float(r.x), float(r.z), MAT_R):
			load("res://scripts/sim/siege.gd").materialize(w, r, race, int(r.n), int(r.lvl))


static func _advance_raid(r: Dictionary, dt: float) -> void:
	var pts: Array = r.pts
	if int(r.wi) >= pts.size():
		return
	var tg: Vector2 = pts[int(r.wi)]
	var cur := Vector2(float(r.x), float(r.z))
	var d := cur.distance_to(tg)
	var step := RAID_SPD * dt
	if d <= step:
		r.x = tg.x
		r.z = tg.y
		r.wi = int(r.wi) + 1
	else:
		var v := (tg - cur) / d * step
		r.x = cur.x + v.x
		r.z = cur.y + v.y


## Alive defenders of camp i (any mob of the camp still standing).
static func _defenders(w, i: int) -> int:
	var n := 0
	for e in w.ents:
		if not e.gone and not e.dead and e.get("camp") != null and int(e.camp) == i and String(e.get("cap", "")) == "" and not e.has("rwp") and String(e.get("bond", "")) != "esclavo" and String(e.get("bond", "")) != "peon":
			n += 1
	return n


## kill() hook: the last defender of a camp under a physical assault fell → the attackers take it now
## (before camps.gd sees an empty camp and razes it).
static func _defender_lost(w, i: int, _kf: String) -> void:
	var s := st(w)
	for r in s.raids:
		if int(r.to) == i and bool(r.phys) and String(r.st) == "assault" and _defenders(w, i) == 0:
			conquer(w, r)
			return


## Physical conquest: the band becomes the garrison. One survivor of the old race stays as a slave,
## another leaves in exile. Both take up arms again if that race rebuilds this home.
static func conquer(w, r: Dictionary) -> void:
	var s := st(w)
	var to: int = int(r.to)
	var was := owner(w, to)
	var c: Dictionary = w.camps[to]
	for e in w.ents.duplicate():
		if not e.gone and e.get("camp") != null and int(e.camp) == to:
			w.fx({"k": "die", "p": _combat().g_center(e), "c": e.col})
			_mobs().remove_ent(w, e)
	for o in members(w, String(r.id)):
		o.erase("rwp")
		o.erase("guard")
		o.camp = to
		o.home = {"x": o.pos.x, "z": o.pos.z}
		o.angry = 0.0
	c.alarm = 0.0
	c.king_out = false
	c.lead_dead = false # the fear belonged to the garrison that just lost; the new owners are not broken
	c.cleared = false
	set_owner(w, to, String(r.race), "rebuild" if bool(r.get("retake", false)) else "raid")
	_end_raid(w, s, r, "")
	_survivors(w, to, was, String(r.race))


## One slave inside the camp and one exile outside. Only a physical conquer calls this, so
## resolve() keeps its single world-RNG draw. mk_mob still rolls facing and swing timing.
static func _survivors(w, i: int, was: String, now: String) -> void:
	if was == "" or was == now or not RACES.has(was):
		return
	for e in w.ents:
		if not e.gone and String(e.get("bond", "")) == "esclavo" and String(e.get("bond_race", "")) == was and e.get("camp") != null and int(e.camp) == i:
			return
	var c: Dictionary = w.camps[i]
	var kind := kind_for(was, "gue")
	var lvl := maxi(1, int(c.lvl))
	var M = _mobs()
	var hx := float(c.hall.x)
	var hz := float(c.hall.z)
	var slave: Dictionary = M.mk_mob(w, kind, hx, hz, null, {"lvl": lvl, "rar": 0})
	slave.bond = "esclavo"
	slave.bond_race = was
	slave.camp = i
	slave.angry = 0.0
	slave.home = {"x": hx, "z": hz}
	slave.hp = slave.max
	var gx := float(c.x)
	var gz := float(c.z)
	var gp = c.get("gate_pos")
	if gp is Vector3:
		gx = gp.x
		gz = gp.z
	elif gp is Dictionary:
		gx = float(gp.get("x", c.x))
		gz = float(gp.get("z", c.z))
	var dx := gx - float(c.x)
	var dz := gz - float(c.z)
	var gl := JS.hypot(dx, dz)
	if gl < 0.5:
		dx = 1.0
		dz = 0.0
		gl = 1.0
	var exile: Dictionary = M.mk_mob(w, kind, gx + dx / gl * 10.0, gz + dz / gl * 10.0, null, {"lvl": lvl, "rar": 0})
	exile.exile = was
	exile.exil = {"x": float(c.x), "z": float(c.z)}
	exile.angry = 0.0
	exile.camp = null
	if JS.hypot(w.P.pos.x - float(c.x), w.P.pos.z - float(c.z)) < 90.0:
		w.msg("Algunos de %s quedan como esclavos. Otros huyen al exilio." % the_pl(was))


## Rebuild: slaves and exiles of this race at the retaken home become fighters again. Returns how many.
static func _free_survivors(w, i: int, race: String) -> int:
	var c: Dictionary = w.camps[i]
	var home := {"x": float(c.x), "z": float(c.z)}
	var n := 0
	for e in w.ents:
		if e.gone or e.dead:
			continue
		var back := false
		if String(e.get("exile", "")) == race:
			e.erase("exile")
			e.erase("exil")
			back = true
		elif String(e.get("bond", "")) == "esclavo" and String(e.get("bond_race", "")) == race:
			e.erase("bond")
			e.erase("bond_race")
			back = true
		if back:
			e.camp = i
			e.home = home
			e.angry = 0.0
			e.rwe = ""
			e.erase("rwd")
			e.erase("rwp")
			n += 1
	return n


## Slave stands in the camp. Exile walks away from it, then stops. Neither attacks.
static func survivor_steer(w, o: Dictionary, _dt: float) -> Array:
	o.angry = 0.0
	o.atk = maxf(float(o.get("atk", 0.0)), 1.0)
	o.sw = 0.0
	if String(o.get("exile", "")) != "":
		var fr = o.get("exil")
		var fx: float = float(o.pos.x) + 1.0
		var fz: float = float(o.pos.z)
		if fr is Dictionary:
			fx = float(fr.x)
			fz = float(fr.z)
		var dx: float = float(o.pos.x) - fx
		var dz: float = float(o.pos.z) - fz
		var l := JS.hypot(dx, dz)
		if l > 80.0 or l < 0.05:
			return [0.0, 0.0, 0.0, null, true]
		o.face = atan2(dx, dz)
		return [dx / l, dz / l, 3.2, null, false]
	var h = o.get("home")
	if h is Dictionary:
		var dx2: float = float(h.x) - float(o.pos.x)
		var dz2: float = float(h.z) - float(o.pos.z)
		var l2 := JS.hypot(dx2, dz2)
		if l2 > 2.2:
			o.face = atan2(dx2, dz2)
			return [dx2 / l2, dz2 / l2, 2.0, null, false]
	return [0.0, 0.0, 0.0, null, true]


## Abstract settlement of a raid with ONE world-RNG draw. Returns {win, p, roll}.
static func resolve(w, r: Dictionary) -> Dictionary:
	var to: int = int(r.to)
	var race := String(r.race)
	var p := win_chance(w, race, int(r.n), to)
	var roll: float = w.r()
	var win := roll < p
	var s := st(w)
	if win:
		var c: Dictionary = w.camps[to]
		if bool(c.get("pop", false)):
			_camps().depop_camp(w, c)
			c.cd = 0.0
		for o in members(w, String(r.id)):
			_mobs().remove_ent(w, o)
		set_owner(w, to, race, "rebuild" if bool(r.get("retake", false)) else "raid")
		_end_raid(w, s, r, "")
	else:
		s.gs[to] = maxf(0.25, float(s.gs[to]) - 0.2)
		for o in members(w, String(r.id)):
			_mobs().remove_ent(w, o)
		_end_raid(w, s, r, "%s resiste el ataque de %s" % [cap_first(camp_name(w, to)), the_pl(race)])
	# The wall shows the fight. No extra world-RNG draw (siege.gd hashes the raid id).
	load("res://scripts/sim/siege.gd").on_resolve(w, r, win)
	return {"win": win, "p": p, "roll": roll}


static func win_chance(w, race: String, n: int, to: int) -> float:
	var c: Dictionary = w.camps[to]
	var gar := (15.0 if int(c.lvl) > 15 else 10.0) * 0.6
	var own := owner(w, to)
	var atk := float(n) * float(UNIT.get(race, 1.0)) * power(w, race)
	var dfn := gar * float(st(w).gs[to]) * float(UNIT.get(own, 1.0)) * power(w, own) * WALLS
	dfn *= load("res://scripts/sim/siege.gd").home_factor(w, to) # garrison only, while that camp's band is away
	return atk / maxf(0.01, atk + dfn)


static func _end_raid(w, s: Dictionary, r: Dictionary, txt: String) -> void:
	s.raids.erase(r)
	_bump(s)
	if txt != "":
		var c: Dictionary = w.camps[int(r.to)]
		news(w, txt, owner(w, int(r.to)), float(c.x), float(c.z))


# ======================================================================= holdings: hill town, garrisons
static func _holdings_tick(w, s: Dictionary) -> void:
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		var cl := bool(c.get("cleared", false))
		if cl and not bool(s.clr[i]) and hostile("colina", owner(w, i)):
			var men: int = int(_rec().count_near(w, float(c.x), float(c.z), 90.0))
			if men >= 2:
				set_owner(w, i, "colina", "colina")
				c.cd = 20.0
				_rec().add_rep(w, 10.0)
			elif near_player(w, float(c.x), float(c.z), 150.0):
				w.msg("Con al menos 2 hombres de la colina contigo podrías tomar este lugar para la colina")
		s.clr[i] = cl
		if owner(w, i) == "colina" and bool(c.get("pop", false)):
			for e in w.ents:
				if not e.gone and e.get("camp") != null and int(e.camp) == i and not e.has("rwg"):
					e.rwg = true
					e.angry = 0.0


## A player hurting a race's mob while that race fights another one: the other race lets the player be.
static func _ally_tick(w, s: Dictionary) -> void:
	for o in w.ents:
		if o.gone or o.dead or not (o.has("rwp") or o.has("rwd")):
			continue
		var hp0 := float(o.get("rwhp", o.hp))
		if float(o.hp) < hp0 - 0.5:
			o.phurt = w.T
			var fe = w.find_ent(String(o.get("rwe", "")))
			if fe != null:
				var ef := fac_of(fe)
				if RACES.has(ef) and float(s.ally.get(ef, -1e9)) < w.T:
					w.msg("%s te ven luchar contra %s: no te atacarán en esta batalla" % [cap_first(the_pl(ef)), the_pl(fac_of(o))])
				s.ally[ef] = w.T + ALLY_T
		o.rwhp = float(o.hp)


# ======================================================================= persistence / co-op / HUD
static func save_data(w) -> Dictionary:
	var s := st(w)
	var raids: Array = []
	for r in s.raids:
		raids.append({"id": r.id, "race": r.race, "fr": int(r.fr), "to": int(r.to), "n": int(r.n), "n0": int(r.n0), "lvl": int(r.lvl), "retake": bool(r.get("retake", false)),
			"x": snappedf(float(r.x), 0.01), "z": snappedf(float(r.z), 0.01), "wi": int(r.wi), "st": String(r.get("st", "march")), "mt": float(r.get("mt", 0.0))})
	var gs: Array = []
	for g in s.gs:
		gs.append(snappedf(float(g), 0.001))
	var news_: Array = []
	for n in s.news:
		news_.append({"n": String(n.n), "c": String(n.c), "x": float(n.x), "z": float(n.z)})
	var tribes: Array = []
	for race in s.tribes:
		var t: Dictionary = s.tribes[race]
		tribes.append({"race": race, "home": int(t.home), "x": float(t.x), "z": float(t.z), "age": float(t.age), "strength": float(t.strength), "phase": int(t.phase), "cd": float(t.cd), "retry": float(t.get("retry", 0.0))})
	return {"v": 1, "own": (s.own as Array).duplicate(), "gs": gs, "lost": (s.lost as Dictionary).duplicate(),
		"cd": (s.raid_cd as Dictionary).duplicate(), "raids": raids, "tribes": tribes, "nid": int(s.nid), "news": news_, "dip": load("res://scripts/sim/diplomacy.gd").save_data(w)}


## Tolerant: unknown races, wrong sizes or types are skipped; camps keep their builders then.
static func load_data(w, d) -> void:
	if not (d is Dictionary):
		return
	var s := st(w)
	var own = d.get("own")
	if own is Array:
		for i in mini(own.size(), w.camps.size()):
			if own[i] is String and (RACES.has(own[i]) or own[i] == "colina"):
				s.own[i] = own[i]
				_apply_own(w, i, own[i])
	var gs = d.get("gs")
	if gs is Array:
		for i in mini(gs.size(), w.camps.size()):
			if (gs[i] is float or gs[i] is int) and is_finite(float(gs[i])):
				s.gs[i] = clampf(float(gs[i]), 0.25, 1.0)
	var lost = d.get("lost")
	s.lost = {}
	if lost is Dictionary:
		for k in lost:
			if RACES.has(String(k)) and (lost[k] is float or lost[k] is int):
				s.lost[String(k)] = minf(float(lost[k]) - w.T, 0.0) + w.T # time already spent waiting is kept
	s.tribes = {}
	var tribes = d.get("tribes")
	if tribes is Array:
		for t in tribes:
			if not (t is Dictionary) or not RACES.has(String(t.get("race", ""))):
				continue
			var race := String(t.race)
			var home := int(t.get("home", -1)) if t.get("home") is int else -1
			if home < 0 or home >= w.camps.size() or not s.home.has(race) or home != int(s.home[race]):
				continue
			var x := float(t.get("x", w.camps[home].x))
			var z := float(t.get("z", w.camps[home].z))
			if not is_finite(x) or not is_finite(z):
				continue
			s.tribes[race] = {"race": race, "home": home, "x": clampf(x, -Terrain.HALF, Terrain.HALF), "z": clampf(z, -Terrain.HALF, Terrain.HALF),
				"age": clampf(float(t.get("age", 0.0)), 0.0, 10000000.0), "strength": clampf(float(t.get("strength", 4.0)), 2.0, 10.0),
				"phase": clampi(int(t.get("phase", 0)), 0, 100000), "cd": clampf(float(t.get("cd", 0.0)), 0.0, 300.0), "retry": clampf(float(t.get("retry", 0.0)), 0.0, 600.0)}
	var cd = d.get("cd")
	if cd is Dictionary:
		for k in cd:
			if WAR_RACES.has(String(k)) and (cd[k] is float or cd[k] is int):
				s.raid_cd[String(k)] = clampf(float(cd[k]), 0.0, 2000.0)
	s.nid = maxi(int(s.nid), int(d.get("nid", 0)) if (d.get("nid") is float or d.get("nid") is int) else 0)
	s.raids = []
	var rs = d.get("raids")
	if rs is Array:
		for x in rs:
			if not (x is Dictionary) or not WAR_RACES.has(String(x.get("race", ""))):
				continue
			var fr := int(x.get("fr", -1)) if (x.get("fr") is float or x.get("fr") is int) else -1
			var to := int(x.get("to", -1)) if (x.get("to") is float or x.get("to") is int) else -1
			var race := String(x.race)
			if (fr < 0 and not (race == "colina" and fr == -1)) or to < 0 or to >= w.camps.size() or fr >= w.camps.size():
				continue
			var town: Dictionary = load("res://scripts/world/landmarks.gd").town(w)
			if fr == -1 and town.is_empty():
				continue
			var a: Vector2 = gate_out(w, fr) if fr >= 0 else load("res://scripts/world/landmarks.gd").to_world(town, 2.0, 126.0)
			var b := gate_out(w, to, 10.0)
			var ct := Vector2(float(w.camps[to].x), float(w.camps[to].z))
			var n := clampi(int(x.get("n", 4)), 1, 12)
			var st0 := String(x.get("st", "march"))
			if not ["muster", "march"].has(st0):
				st0 = "march"
			s.raids.append({"id": String(x.get("id", "rwr%d" % (int(s.nid) + 1))), "race": race, "fr": fr, "to": to, "n": n,
				"n0": maxi(n, int(x.get("n0", n))), "lvl": clampi(int(x.get("lvl", 10)), 1, 200), "pts": [a, _dry(w, a.lerp(b, 0.5), a), b, ct],
				"wi": clampi(int(x.get("wi", 1)), 1, 4), "x": float(x.get("x", a.x)), "z": float(x.get("z", a.y)), "phys": false, "st": st0, "mt": clampf(float(x.get("mt", 0.0)), 0.0, MUSTER_T), "retake": bool(x.get("retake", false)),
				"hd": 0.0, "lx": a.x, "lz": a.y, "t0": w.T, "fight": -99.0})
	var nw = d.get("news")
	if nw is Array:
		s.news = []
		for n in nw:
			if n is Dictionary and n.get("n") is String:
				s.news.append({"n": String(n.n), "c": String(n.get("c", "#ffffff")), "t": -1.0, "x": float(n.get("x", 0.0)), "z": float(n.get("z", 0.0))})
	_bump(s)
	load("res://scripts/sim/diplomacy.gd").load_data(w, d.get("dip"))


## What clients need: owners, news, speech lines and raids (for the map).
static func snapshot(w) -> Dictionary:
	var s := st(w)
	var raids: Array = []
	for r in s.raids:
		raids.append([String(r.race), int(r.to), snappedf(float(r.x), 0.1), snappedf(float(r.z), 0.1), int(r.n)])
	var says: Array = []
	for x in s.says:
		says.append([String(x.id), String(x.n), snappedf(float(x.t), 0.1), String(x.c)])
	var news_: Array = []
	for n in s.news:
		news_.append([String(n.n), String(n.c), float(n.x), float(n.z)])
	return {"t": "rw", "own": (s.own as Array).duplicate(), "raids": raids, "says": says, "news": news_, "dip": load("res://scripts/sim/diplomacy.gd").snapshot(w)}


static func net_tick(w, s: Dictionary) -> void:
	var cn = Coop.of(w)
	if cn == null or cn.role() != "host":
		return
	var now := float(Time.get_ticks_msec())
	var last: float = float(w.get_meta("rw_sent_t", -1e9))
	var changed: bool = int(s.rev) != int(w.get_meta("rw_sent_rev", -1))
	if (changed and now - last >= 250.0) or now - last >= 2000.0:
		w.set_meta("rw_sent_t", now)
		w.set_meta("rw_sent_rev", int(s.rev))
		cn.bcast(snapshot(w))


## coop.gd _on_msg 't':'rw' (host → clients). Malformed parts are ignored.
static func on_msg(w, m: Dictionary, _from: String, cn) -> void:
	if cn != null and cn.role() == "host":
		return
	var s := st(w)
	var own = m.get("own")
	if own is Array:
		for i in mini(own.size(), w.camps.size()):
			if own[i] is String and (RACES.has(own[i]) or own[i] == "colina"):
				s.own[i] = own[i]
				_apply_own(w, i, own[i])
	var says = m.get("says")
	if says is Array:
		s.says = []
		for x in says:
			if x is Array and x.size() >= 4:
				s.says.append({"id": str(x[0]), "n": str(x[1]), "t": float(x[2]), "c": str(x[3])})
	var raids = m.get("raids")
	if raids is Array:
		s.raids = []
		for x in raids:
			if x is Array and x.size() >= 5 and RACES.has(str(x[0])):
				s.raids.append({"id": "net", "race": str(x[0]), "to": int(x[1]), "x": float(x[2]), "z": float(x[3]), "n": int(x[4]),
					"phys": true, "st": "net", "pts": [], "wi": 0})
	var nw = m.get("news")
	if nw is Array:
		var known := {}
		for n in s.news:
			known[String(n.n)] = true
		var fresh: Array = []
		for x in nw:
			if x is Array and x.size() >= 4:
				fresh.append({"n": str(x[0]), "c": str(x[1]), "t": w.T, "x": float(x[2]), "z": float(x[3])})
				if not known.has(str(x[0])) and bool(s.get("synced", false)):
					w.msg(str(x[0]))
		s.news = fresh
		s.synced = true
	_bump(s)
	load("res://scripts/sim/diplomacy.gd").apply_snapshot(w, m.get("dip"))


## Compass tag of camp i: [" · orcos", colour] ("" for its builders).
static func owner_tag(w, i: int) -> Array:
	var c: Dictionary = w.camps[i]
	var o := owner(w, i)
	var b := String(c.get("civ", ""))
	return [(" · " + String(SHORT.get(o, o))) if o != (b if b != "" else "gob") else "", String(COL.get(o, "#9adf3a"))]


## API de diplomacia para asedios, cautivos y comercio; los sistemas nuevos llaman estos puentes.
static func dip_slaves(w, holder: String, victim: String, n: int = 1) -> void:
	load("res://scripts/sim/diplomacy.gd").on_slaves(w, holder, victim, n)


static func dip_freed(w, liberator: String, victim: String, n: int = 1) -> void:
	load("res://scripts/sim/diplomacy.gd").on_freed(w, liberator, victim, n)


static func dip_help(w, helper: String, helped: String, n: int = 1) -> void:
	load("res://scripts/sim/diplomacy.gd").on_help(w, helper, helped, n)


static func dip_gift(w, giver: String, receiver: String, coins: int) -> void:
	load("res://scripts/sim/diplomacy.gd").on_gift(w, giver, receiver, coins)


static func dip_break(w, a: String, b: String, by: String = "", why: String = "") -> void:
	load("res://scripts/sim/diplomacy.gd").break_pact(w, a, b, by, why)


## Map rows for race_wars_visual.gd: camps [x, z, owner, name, gs], raids, news, holdings per faction.
static func map_data(w) -> Dictionary:
	var s := st(w)
	var camps: Array = []
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		camps.append({"x": float(c.x), "z": float(c.z), "own": owner(w, i), "n": String(c.n), "gs": float(s.gs[i])})
	var hold := {}
	for f in RACES + ["colina"]:
		hold[f] = holdings(w, f)
	return {"camps": camps, "raids": s.raids, "news": s.news, "hold": hold}
