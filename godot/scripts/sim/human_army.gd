## La hueste humana (petición del usuario): un ejército de hombres de la colina que libra batallas de verdad
## contra las cinco razas. Cada cierto tiempo, cerca del jugador, una compañía (el caballero de la colina como
## capitán y soldado_colina) se encuentra con una banda de guerra de orcos, goblins, elfos oscuros, enanos o elfos
## (por turnos). Las dos forman en línea, tocan el cuerno y cargan; el combate es el de race_wars.gd.
##
## Bandos: los soldados de la hueste llevan o.army y race_wars.gd fac_of() los pone en la facción "hueste",
## hostil a las cinco razas y a nadie más (no cambia las relaciones del Salón de la Colina ni de tus hombres).
## No atacan al jugador salvo que él les pegue. Los grupos viven en st(w).army para que march() los encuentre.
##
## Solo el anfitrión (o en solitario) y solo con w.armies (main.gd y /batalla): las pruebas no reciben batallas
## sin pedirlas. No usa w.rnd salvo el de mk_mob; el sitio y los turnos salen de un hash del número de batalla.
## No se guarda: si te alejas, la batalla se disuelve.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const Coop := preload("res://scripts/net/coop.gd")

const SOLDIER := "soldado_colina"
const CAPTAIN := "caballero_colina"
const MEN := 8 # capitán incluido
const FOES := ["orco", "enano", "elfo", "delfo", "gob"]
const FOE_N := {"orco": 8, "gob": 12, "delfo": 9, "enano": 9, "elfo": 7}
const FIRST := 20.0 # s hasta la primera batalla
const PAUSE := 100.0 # s entre batallas
const LIMIT := 200.0 # s como mucho
const AFTER := 60.0 # s que los vencedores siguen en el campo
const DIST := [80.0, 65.0, 100.0] # distancia al jugador del campo de batalla
const GAP := 18.0 # cada bando forma a GAP m del centro
const GONE_R := 135.0 # sin jugadores a esta distancia se disuelve (antes del despawn de mobs.gd, 140 m)
const LEASH := 40.0 # nadie persigue más allá: vuelve a la formación
const OUT_R := 55.0 # más lejos del centro (o huyendo) ya no cuenta
const COLS := 6 # soldados por fila al formar
## Caballería de cada bando: [parejas, montura]. Los goblins no montan.
const MOUNTED := {"hueste": [3, "caballo"], "orco": [3, "lobo_corrupto"], "enano": [3, "jabali_acorazado"],
	"elfo": [3, "caballo"], "delfo": [2, "corcel_sombrio"]}
## Tras la batalla, un superviviente lo dice por lo bajo (voice_lines.gd, "susurro"); a los AFTER_AT s.
const SOMBRIAS := ["Volverán."]
const AFTER_AT := [8.0]
const DIRS := ["norte", "noreste", "este", "sureste", "sur", "suroeste", "oeste", "noroeste"]


static var _c_rw = null


static func _rw():
	if _c_rw == null:
		_c_rw = load("res://scripts/sim/race_wars.gd")
	return _c_rw


static var _c_mobs = null


static func _mobs():
	if _c_mobs == null:
		_c_mobs = load("res://scripts/sim/mobs.gd")
	return _c_mobs


static func st(w) -> Dictionary:
	if not w.has_meta("army"):
		w.set_meta("army", {"cd": FIRST, "n": 0, "b": null})
	return w.get_meta("army")


static func battle(w):
	return st(w).b


static func tick(w, dt: float) -> void:
	if not Coop.auth(w) or w.P.adm.noai:
		return
	var s := st(w)
	if s.b != null:
		_battle_tick(w, s, dt)
		return
	s.cd = float(s.cd) - dt
	if s.cd > 0 or not w.spawning:
		return
	var at = find_site(w, int(s.n))
	if at == null:
		s.cd = 10.0
		return
	start(w, String(FOES[int(s.n) % FOES.size()]), at.x, at.y, at.z)


# ======================================================================= campo de batalla
static func _ok_ground(w, x: float, z: float) -> bool:
	if absf(x) > Terrain.HALF - 40 or absf(z) > Terrain.HALF - 40 or JS.hypot(x, z) < Terrain.PLAZA + 34:
		return false
	if load("res://scripts/sim/civs.gd").in_safe(w, x, z, GAP + 20) or w.near_fire(x, z, 40):
		return false
	for c in w.camps:
		if JS.hypot(float(c.x) - x, float(c.z) - z) < float(c.get("R", 20.0)) + 45:
			return false
	for L in Landmarks.list(w):
		if JS.hypot(float(L.x) - x, float(L.z) - z) < float(L.get("out", 80.0)) + GAP + 6:
			return false
	for i in 9:
		var r := 0.0 if i == 0 else GAP
		var px := x + sin(i * 0.785) * r
		var pz := z + cos(i * 0.785) * r
		if Terrain.ground(px, pz) < 0.8 or Terrain.slope_at(px, pz) > 0.55:
			return false
	return true


## Sitio llano y seco a ~80 m del primer jugador: Vector3(x, z, rumbo de las líneas) o null.
static func find_site(w, n: int):
	var ps: Array = w.plist()
	if ps.is_empty():
		return null
	var p: Vector3 = ps[0].pos
	if w.cols.cave_at(p.x, p.z, p.y) != null:
		return null # bajo tierra
	var a0 := float((n * 97) % 360) * PI / 180.0
	for d in DIST:
		for k in 16:
			var a := a0 + TAU * k / 16.0
			var x: float = p.x + sin(a) * float(d)
			var z: float = p.z + cos(a) * float(d)
			if _ok_ground(w, x, z):
				return Vector3(x, z, a + PI * 0.5) # líneas de lado, para verlas las dos
	return null


static func _group(w, id: String, race: String, x: float, z: float, hd: float) -> Dictionary:
	var g := {"id": id, "race": race, "pts": [Vector2(x, z)], "wi": 0, "to": -1, "con": null, "ret": false,
		"halt": 0.0, "won": 0.0, "hd": hd, "n0": 0}
	_rw().st(w).get_or_add("army", {})[id] = g
	return g


static func _line(w, g: Dictionary, kinds: Array, cx: float, cz: float, lvl: int) -> void:
	var hd: float = g.hd
	for k in kinds.size():
		var col := k % COLS
		var side := float((col + 1) / 2) * (1.0 if col % 2 == 1 else -1.0) * 2.4
		var back := float(k / COLS) * 2.6
		var x := cx + cos(hd) * side - sin(hd) * back
		var z := cz - sin(hd) * side - cos(hd) * back
		var o: Dictionary = _mobs().mk_mob(w, String(kinds[k]), x, z, null, {"lvl": lvl, "rar": 1 if k == 0 else 0})
		o.rwp = String(g.id)
		o.rws = k
		o.guard = "rw" # fuera del cupo de criaturas salvajes
		o.hornb = k == 0
		o.sdir = -1.0 if k % 2 == 1 else 1.0
		o.rot_y = hd
		o.face = hd
		o.wt = 99.0
		o.rwhp = float(o.hp)
		o.nofl = 60.0 # nadie huye en el primer minuto
		o.warb = true # en batalla: sin objetivo obedece a la marcha, no a la vida suelta de npc_ai.gd
		if String(g.race) == "hueste":
			o.army = true
		g.n0 = int(g.n0) + 1


## La caballería forma en los flancos: hombres y elfos a caballo, orcos en lobo, enanos en jabalí (horse_riders.gd,
## wolf_riders.gd, boar_riders.gd). Jinete y montura llevan bm = compañía; la montura, goto (a dónde va).
static func _cavalry(w, g: Dictionary, cx: float, cz: float, lvl: int) -> void:
	var race := String(g.race)
	if not MOUNTED.has(race):
		return
	var hd: float = g.hd
	for k in int(MOUNTED[race][0]):
		var side := (1.0 if k % 2 == 0 else -1.0) * (10.0 + float(k / 2) * 4.0)
		var x := cx + cos(hd) * side
		var z := cz - sin(hd) * side
		var pr: Array
		match race:
			"orco":
				pr = load("res://scripts/sim/wolf_riders.gd").spawn_pair(w, x, z, "orco", lvl)
			"enano":
				pr = load("res://scripts/sim/boar_riders.gd").spawn_rider(w, x, z, lvl)
			_:
				pr = load("res://scripts/sim/horse_riders.gd").spawn_pair(w, "colina" if race == "hueste" else race, x, z, lvl,
					SOLDIER if race == "hueste" else "")
		if pr.size() < 2:
			continue
		var m: Dictionary = pr[0]
		var r: Dictionary = pr[1]
		m.bm = String(g.id)
		m.goto = Vector2(x, z)
		m.rot_y = hd
		m.hd = hd
		r.bm = String(g.id)
		r.rwp = String(g.id)
		r.rws = 100 + k # nunca de jefe de la compañía
		r.guard = "rw"
		r.warb = true
		r.nofl = 60.0
		r.rwhp = float(r.hp)
		if race == "hueste":
			r.army = true
		g.n0 = int(g.n0) + 1


## Empieza una batalla de la hueste contra `race` centrada en (x, z); a = rumbo de la hueste hacia el enemigo.
static func start(w, race: String, x: float, z: float, a: float) -> Dictionary:
	var s := st(w)
	end(w, true)
	s.n = int(s.n) + 1
	var P = w.P
	var lvl: int = int(P.adm.ml) if P.adm.ml else _mobs().zone_lvl(w, x, z)
	var dir := Vector2(sin(a), cos(a))
	var men: Array = [CAPTAIN]
	for i in MEN - 1:
		men.append(SOLDIER)
	var foes: Array = []
	for i in int(FOE_N.get(race, 8)):
		foes.append(_rw().kind_for(race, _rw().ROLES[i % _rw().ROLES.size()]))
	var gm := _group(w, "hu%d" % s.n, "hueste", x, z, a)
	var ge := _group(w, "en%d" % s.n, race, x, z, a + PI)
	_line(w, gm, men, x - dir.x * GAP, z - dir.y * GAP, lvl)
	_line(w, ge, foes, x + dir.x * GAP, z + dir.y * GAP, lvl)
	_cavalry(w, gm, x - dir.x * GAP, z - dir.y * GAP, lvl)
	_cavalry(w, ge, x + dir.x * GAP, z + dir.y * GAP, lvl)
	s.b = {"race": race, "x": x, "z": z, "t": 0.0, "men": gm.id, "foe": ge.id, "over": 0.0, "won": ""}
	for g in [gm, ge]:
		var L = _rw().leader(w, String(g.id))
		_rw().say(w, L, String(_rw().SHOUT.get(String(g.race), "¡A por ellos!")))
		load("res://scripts/sim/npc_ai.gd").blow_horn(w, L)
	var d := Vector2(x - P.pos.x, z - P.pos.z)
	# norte = -z, este = +x (como la brújula del HUD)
	var dn: String = DIRS[posmod(roundi(atan2(d.x, -d.y) / (TAU / 8.0)), 8)]
	_rw().news(w, "Batalla al %s (%d m): la hueste humana contra %s" % [dn, roundi(d.length()), _rw().the_pl(race)], "hueste", x, z)
	return s.b


static func _battle_tick(w, s: Dictionary, dt: float) -> void:
	var b: Dictionary = s.b
	b.t = float(b.t) + dt
	if not _rw().near_player(w, float(b.x), float(b.z), GONE_R):
		end(w, true)
		return
	var groups: Dictionary = _rw().st(w).get("army", {})
	var c := Vector2(float(b.x), float(b.z))
	var m := _active(w, String(b.men), c)
	var e := _active(w, String(b.foe), c)
	for pair in [[b.men, e], [b.foe, m]]:
		var g = groups.get(String(pair[0]))
		var mine: Array = _rw().members(w, String(pair[0]))
		if g == null or mine.is_empty():
			continue
		for o in mine:
			if JS.hypot(o.pos.x - c.x, o.pos.z - c.y) > LEASH and float(o.get("flee", 0.0)) <= 0:
				o.rwe = "" # no persigue: enemy_for() devuelve null y marcha() lo trae
				o.rwet = 1.0
		# sin enemigo a mano, el jefe marcha hacia el enemigo más cercano (o al centro si se ha alejado)
		var L: Dictionary = mine[0]
		var to := c
		var bd := INF
		for f in pair[1]:
			var d := JS.hypot(f.pos.x - L.pos.x, f.pos.z - L.pos.z)
			if d < bd and JS.hypot(L.pos.x - c.x, L.pos.z - c.y) <= LEASH:
				bd = d
				to = Vector2(f.pos.x, f.pos.z)
		g.con = null if b.won != "" else {"x": to.x, "z": to.y}
		for mt in w.ents: # las monturas de la compañía van hacia el enemigo más cercano
			if not mt.gone and mt.has("goto") and String(mt.get("bm", "")) == String(pair[0]):
				var near := c
				var nd := INF
				for f in pair[1]:
					var fd := JS.hypot(f.pos.x - mt.pos.x, f.pos.z - mt.pos.z)
					if fd < nd:
						nd = fd
						near = Vector2(f.pos.x, f.pos.z)
				mt.goto = near
	if b.won == "":
		# un bando roto (quedan dos o menos contra el triple) huye; al cabo de LIMIT gana el que más aguanta
		var routed: Array = []
		if e.size() <= 2 and m.size() >= maxi(1, e.size() * 3):
			b.won = "hueste"
			routed = e
		elif m.size() <= 2 and e.size() >= maxi(1, m.size() * 3):
			b.won = String(b.race)
			routed = m
		elif b.t > LIMIT:
			b.won = "hueste" if _life(m) >= _life(e) and not m.is_empty() else (String(b.race) if not e.is_empty() else "nadie")
			routed = e if b.won == "hueste" else m
		if b.won != "":
			var win: Array = m if b.won == "hueste" else e
			for o in routed:
				if not win.is_empty():
					load("res://scripts/sim/npc_ai.gd").start_flee(w, o, win[0])
			var txt := "La batalla acaba sin vencedor"
			if b.won == "hueste":
				txt = "La hueste humana ha vencido a %s" % _rw().the_pl(String(b.race))
				if not m.is_empty():
					_rw().say(w, m[0], "¡Victoria!")
			elif b.won != "nadie":
				txt = "%s han arrollado a la hueste humana" % _rw().cap_first(_rw().the_pl(String(b.race)))
			_rw().news(w, txt, String(b.won) if b.won != "nadie" else "hueste", float(b.x), float(b.z))
		return
	var was := float(b.over)
	b.over = was + dt
	for i in AFTER_AT.size():
		if was < float(AFTER_AT[i]) and float(b.over) >= float(AFTER_AT[i]):
			_whisper(w, b, int(s.n) * AFTER_AT.size() + i)
	if b.over > AFTER:
		end(w, false)


## Un soldado que quede (el capitán es el rey y tiene otra voz) murmura la frase k.
static func _whisper(w, b: Dictionary, k: int) -> void:
	var left: Array = _rw().members(w, String(b.men)).filter(func(o): return String(o.kind) == SOLDIER)
	if not left.is_empty():
		_rw().say(w, left[k % left.size()], String(SOMBRIAS[k % SOMBRIAS.size()]))


## Los que siguen luchando: en el campo y sin huir.
static func _active(w, id: String, c: Vector2) -> Array:
	return _rw().members(w, id).filter(func(o): return float(o.get("flee", 0.0)) <= 0 and JS.hypot(o.pos.x - c.x, o.pos.z - c.y) <= OUT_R)


static func _life(a: Array) -> float:
	var t := 0.0
	for o in a:
		t += float(o.hp)
	return t


## Cierra la batalla y retira a los que queden. `now`: sin esperar a que el jugador no mire.
static func end(w, now: bool) -> void:
	var s := st(w)
	if s.b == null:
		return
	var b: Dictionary = s.b
	if not now and float(b.over) < AFTER * 2 and _rw().near_player(w, float(b.x), float(b.z), 45.0):
		return # no desaparecen delante de ti
	var groups: Dictionary = _rw().st(w).get("army", {})
	for id in [b.men, b.foe]:
		for o in _rw().members(w, String(id)):
			_mobs().remove_ent(w, o)
		groups.erase(String(id))
	for o in w.ents.duplicate(): # las monturas (con o sin jinete) se van con su compañía; las domadas se quedan
		if not o.gone and not o.tame and (String(o.get("bm", "")) == String(b.men) or String(o.get("bm", "")) == String(b.foe)):
			_mobs().remove_ent(w, o)
	s.b = null
	s.cd = PAUSE
