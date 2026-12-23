## Admin console: port of runCmd and its helpers (mundo.html ~1210-1258: ADM_HELP, norm, ITEM_ALIAS,
## findItem, GOBS, KALIAS, RALIAS, admSpawn, tpTo, runCmd). The console UI (openAdm/closeAdm/renderAdmB)
## is not here.
## run_cmd(w, text) returns the feedback lines (admLog without the "> cmd" echo) joined with "\n", and
## appends every admLog line {t, c} (echo included, colours as in the reference) to w meta "adm_log"
## (capped at 120 like #admlog).
## host() = coop auth(): spawn/clear/testarena/invasion are refused on a co-op client. Visual-only parts skipped: burst particles of
## tpTo and /fusion (they spend rnd in the reference; here they are w.fx events), refreshInv/renderHot.
## Civilisations (WIP site/mundo_razas_wip.html 1353-1392): race aliases (`/spawn orco|elfo|elfo_oscuro|enano`
## = random role of that race), race leaders as bosses, `/tp orcos|elfos|elfos_oscuros|enanos|mercado|mercado2`,
## `/coins N`. Not ported: `/skills` (the WIP's skill tree is a separate feature). "orco" now means the race
## (as in the WIP); the warband orc of orcs.gd is `/spawn orco_salvaje` (or `jefe` for orco_jefe).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const C_ECHO := "#c8a8ff"
const C_OK := "#9ae8a8"
const C_ERR := "#ff8a8a"

const ADM_HELP := ["/god · invulnerabilidad", "/level 200 · cambiar nivel (1-200)", "/give katana 3 · obtener objetos", "/giveall · todos los objetos", "/spell unlockall · todos los hechizos y esencias",
	"/spawn goblin 50 · crear criaturas (goblin, orco, elfo, elfo_oscuro, enano, guerrero, arquero, chaman, escudero, explorador, lobo, oso…)", "/spawn boss dragon · invocar jefe (dragon, alfa, titan, rey, caudillo, reina, matriarca, rey_enano, arana = Reina Araña)", "/moblevel 150 · nivel de las criaturas (0 = automático)",
	"/teleport goblin_city · ir a un lugar (goblin_camp, goblin_city, orcos, elfos, elfos_oscuros, enanos, mercado, mercado2, aldea, santuario, alfa, titan, wyvern, o x z)", "/coins 500 · monedas de oro", "/setrarity mitico · rareza de criaturas y fusiones (comun…unico, auto)", "/fusion test · fusiona tu arma con el siguiente elemento",
	"/build unlockall · construir y fabricar gratis", "/clear mobs · eliminar enemigos", "/testarena · arena de pruebas con goblins", "/ai on|off · IA de las criaturas", "/dmg 5 · multiplicador de tu daño",
	"/weather clear|drizzle|rain|storm|hail|tornado|sleet|fog|wind|heat|snow|blizzard|sand|aurora · clima", "/time day|night · hora", "/invasion · oleada goblin hacia ti", "/heal · curarte del todo", "/vaciar · vaciar la mochila (lo equipado se queda)",
	"/skills max|reset · árbol de habilidades al máximo o reiniciado", "/coins 500 · monedas de oro (comercio en los mercados: /teleport mercado o mercado2)",
	"/equip botas_lev · equiparte un objeto al momento (botas_lev = volar)",
	"/planta 2 · ir a otra planta del mundo (como el gólem del centro)",
	"/unlockall · código maestro: desbloquea TODO (dios, nivel 200, objetos, hechizos, vuelo, mascotas, construcción gratis)", "/spawn jinete_orco 3 · orcos montados en lobos corruptos", "/cuerno [goblin|orco|elfo|elfo_oscuro|enano|colina] · ver los cuernos de guerra", "/spawn caballero · caballero de la colina", "/batalla [orco|goblin|elfo|elfo_oscuro|enano] · la hueste humana contra una raza, delante de ti", "/spawn soldado 5 · soldados de la colina",
	"/diplomacia · relaciones, tratados y emisarios", "/purgar elfo|colina · purificar un grupo corrompido"]
const ITEM_ALIAS := {"espada_legendaria": "vacio", "katana_legendaria": "carmesi", "hacha_legendaria": "escarcha", "baculo_legendario": "astral"}
const GOBS := ["gob_gue", "gob_arq", "gob_cha", "gob_esc", "gob_exp"]
const KALIAS := {"goblin": "*", "guerrero": "gob_gue", "arquero": "gob_arq", "chaman": "gob_cha", "escudero": "gob_esc", "explorador": "gob_exp", "asesino": "gob_exp", "rey": "gob_rey", "arana": "arana", "escorpion": "escorpion", "lobo": "lobo", "oso": "oso", "jabali": "jabali", "ciervo": "ciervo", "espectro": "espectro",
	"orco": "*orco", "orcos": "*orco", "elfo": "*elfo", "elfos": "*elfo", "elfo_oscuro": "*delfo", "elfos_oscuros": "*delfo", "enano": "*enano", "enanos": "*enano", # civilisations (WIP)
	"orco_salvaje": "orco", "orco_jefe": "orco_jefe", "jefe": "orco_jefe", "jefe_orco": "orco_jefe",
	"caballero": "caballero_colina", "soldado": "soldado_colina"} # caballero humano (knight_kinds.gd) # warband orcs: not in the reference (scripts/sim/orcs.gd)
const RALIAS := {"comun": 0, "common": 0, "pococomun": 1, "poco_comun": 1, "uncommon": 1, "raro": 2, "rare": 2, "epico": 3, "epic": 3, "legendario": 4, "legendary": 4, "mitico": 5, "mythical": 5, "mythic": 5, "unico": 6, "unique": 6}
const BOSS_ALIAS := {"zorro": "zorro_nueve_colas", "dragon_negro": "dragon_negro", "negro": "dragon_negro", "dragon": "wyvern", "wyvern": "wyvern", "alfa": "alfa", "lobo": "alfa", "titan": "titan", "golem": "titan", "rey": "gob_rey", "goblin": "gob_rey",
	"caudillo": "orco_rey", "orco": "orco_rey", "reina": "elfo_rey", "elfo": "elfo_rey", "matriarca": "delfo_rey", "elfo_oscuro": "delfo_rey", "rey_enano": "enano_rey", "enano": "enano_rey",
	"arana": "arana", "reina_arana": "arana", "aranareina": "arana"}
## roles of `*race` spawns: kind.slice(1)+'_'+['gue','arq','cha','esc','exp'][(rnd()*5)|0]
const CIV_ROLES := ["gue", "arq", "cha", "esc", "exp"]
const CIV_TP := {"orcos": "orco", "orco": "orco", "elfos": "elfo", "elfo": "elfo", "elfos_oscuros": "delfo", "elfo_oscuro": "delfo", "enanos": "enano", "enano": "enano"}
# NFD + strip combining marks, for the Latin letters that can appear in Spanish input
const _ACC := {"á": "a", "à": "a", "â": "a", "ä": "a", "ã": "a", "é": "e", "è": "e", "ê": "e", "ë": "e", "í": "i", "ì": "i", "î": "i", "ï": "i",
	"ó": "o", "ò": "o", "ô": "o", "ö": "o", "õ": "o", "ú": "u", "ù": "u", "û": "u", "ü": "u", "ñ": "n", "ç": "c", "ý": "y", "ÿ": "y"}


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


static var _c_pets = null


static func _pets():
	if _c_pets == null:
		_c_pets = load("res://scripts/sim/pets.gd")
	return _c_pets


static var _c_weather = null


static func _weather():
	if _c_weather == null:
		_c_weather = load("res://scripts/sim/weather.gd")
	return _c_weather


## const norm=s=>(s||'').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g,'').replace(/\s+/g,'_')
static func norm(s: String) -> String:
	var l := s.to_lower()
	var o := ""
	for ch in l:
		o += _ACC.get(ch, ch)
	var re := RegEx.create_from_string("\\s+")
	return re.sub(o, "_", true)


## parseInt(s) (base 10); null = NaN
static func parse_int(s: String):
	var m := RegEx.create_from_string("^\\s*([+-]?\\d+)").search(s)
	return int(m.get_string(1)) if m else null


## parseFloat(s); null = NaN
static func parse_float(s: String):
	var m := RegEx.create_from_string("^\\s*([+-]?(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?)").search(s)
	return float(m.get_string(1)) if m else null


## +s (Number(s)); null = NaN / not finite
static func to_number(s) -> Variant:
	if s == null:
		return null
	var t := String(s).strip_edges()
	if t == "":
		return 0.0
	if t.is_valid_float():
		var v := t.to_float()
		return v if is_finite(v) else null
	return null


## JS number → string ('×'+P.adm.dm)
static func js_num(v: float) -> String:
	if v == floor(v) and absf(v) < 1e15:
		return str(int(v))
	return str(v)


## findItem(s)
static func find_item(s: String):
	var ITEMS: Dictionary = Ref.t("ITEMS")
	var n := norm(s)
	if ITEMS.has(n):
		return n
	if ITEM_ALIAS.has(n):
		return ITEM_ALIAS[n]
	for k in ITEMS:
		if norm(ITEMS[k].n) == n:
			return k
	for k in ITEMS:
		# JS ''.includes('') is true (Godot's contains("") is false): an empty name matches the first item
		if n == "" or norm(ITEMS[k].n).contains(n):
			return k
	return null


static func log_lines(w) -> Array:
	if not w.has_meta("adm_log"):
		w.set_meta("adm_log", [])
	return w.get_meta("adm_log")


static func adm_log(w, t: String, col = null, out = null) -> void:
	var L := log_lines(w)
	L.append({"t": t, "c": col})
	while L.size() > 120:
		L.pop_front()
	if out != null:
		out.append(t)


## function admSpawn(kind,n,dist=10,opt={})
static func adm_spawn(w, kind: String, n: int, dist: float = 10.0, opt: Dictionary = {}) -> Array:
	var P = w.P
	var res: Array = []
	for i in n:
		var k: String = kind
		if kind == "*":
			k = GOBS[int(w.r() * GOBS.size())]
		elif kind.begins_with("*"):
			k = kind.substr(1) + "_" + CIV_ROLES[int(w.r() * 5)]
		var a: float = w.r() * 6.283
		var r: float = dist + w.r() * 5
		var x: float = P.pos.x + sin(a) * r
		var z: float = P.pos.z + cos(a) * r
		if opt.get("spider_queen", false):
			res.append(load("res://scripts/sim/dungeon_sim.gd").spawn_spider_queen(w, x, z))
			continue
		var mo := {"lvl": opt.get("lvl", 0)}
		if opt.get("rar") != null:
			mo.rar = opt.rar
		var o: Dictionary = _mobs().mk_mob(w, k, x, z, null, mo)
		if o.boss:
			o.tmp = true
			o.home = {"x": x, "z": z}
		else:
			o.angry = float(opt.get("angry", 0))
		res.append(o)
	return res


## function tpTo(x,z)
static func tp_to(w, x: float, z: float) -> void:
	var P = w.P
	if P.mount != null:
		_pets().dismount(w)
	P.pos = Vector3(x, w.ground_at(x, z, Terrain.ground(x, z) + 30) + 0.1, z)
	P.vel = Vector3.ZERO
	P.fly = false
	w.fx({"k": "burst", "p": P.pos + Vector3(0, 1, 0), "c": "#c8a8ff"})


## function runCmd(s)
static func run_cmd(w, text: String) -> String:
	var s := text.strip_edges()
	if s == "":
		return ""
	if s[0] != "/":
		s = "/" + s
	var out: Array = []
	adm_log(w, "> " + s, C_ECHO)
	var parts := RegEx.create_from_string("\\s+").sub(s.substr(1), " ", true).split(" ")
	var c := norm(parts[0])
	var a: Array = []
	for i in range(1, parts.size()):
		a.append(parts[i])
	var A: Array = a.map(func(x): return norm(x))
	var a0: String = a[0] if a.size() > 0 else ""
	var a1: String = a[1] if a.size() > 1 else ""
	var A0: String = A[0] if A.size() > 0 else ""
	var A1: String = A[1] if A.size() > 1 else ""
	var P = w.P
	var ITEMS: Dictionary = Ref.t("ITEMS")
	var RARS: Array = Ref.t("RARS")
	# const host=()=>{if(auth())return true;admLog('En una sala solo el anfitrión puede hacer esto',...)}
	if c in ["spawn", "clear", "testarena", "invasion", "cuerno", "batalla"] and not load("res://scripts/net/coop.gd").auth(w):
		adm_log(w, "En una sala solo el anfitrión puede hacer esto", C_ERR, out)
		return "\n".join(PackedStringArray(out))
	match c:
		"cuerno", "cuernos":
			var race: String = {"goblin": "gob", "elfo_oscuro": "delfo", "orcos": "orco", "elfos": "elfo", "enanos": "enano", "humano": "colina"}.get(A0, A0)
			var n: int = load("res://scripts/sim/showcase.gd").horns(w, race)
			adm_log(w, "%d tocando el cuerno. /ai on para soltarlos" % n, C_OK, out)
		"batalla": # la hueste humana (human_army.gd): 35 m delante, las dos líneas de lado
			var race: String = {"": "orco", "goblin": "gob", "goblins": "gob", "elfo_oscuro": "delfo", "elfos_oscuros": "delfo", "orcos": "orco", "elfos": "elfo", "enanos": "enano"}.get(A0, A0)
			var HA = load("res://scripts/sim/human_army.gd")
			if not HA.FOES.has(race):
				adm_log(w, "Razas: orco, goblin, elfo, elfo_oscuro, enano", C_ERR, out)
			else:
				w.armies = true
				HA.start(w, race, P.pos.x + sin(P.face) * 35.0, P.pos.z + cos(P.face) * 35.0, P.face + PI * 0.5)
				adm_log(w, "Batalla delante de ti", C_OK, out)
		"help", "ayuda":
			for l in ADM_HELP:
				adm_log(w, l, null, out)
		"admin":
			adm_log(w, "La consola ya está abierta", C_OK, out)
		"equip", "equipar", "ponte": # equipar un objeto al momento (si no lo tienes, te lo da)
			var id = find_item(a0)
			var Inv = load("res://scripts/sim/inventory_ops.gd")
			if id == null or not Inv.is_equip(id):
				adm_log(w, "No es un objeto que se pueda equipar. Ejemplo: /equip botas_lev", C_ERR, out)
			else:
				if Inv.count(P, id) < 1:
					Inv.add(P, id, 1)
				Inv.equip(w, id)
				adm_log(w, "Equipado: " + String(ITEMS[id].n), C_OK, out)
		"planta", "piso": # plantas.gd: ir a otra planta (como el gólem del portal)
			var PL = load("res://scripts/world/plantas.gd")
			var pn = parse_int(a0)
			if pn == null or not PL.LIST.has(pn):
				adm_log(w, "Plantas: " + ", ".join(PackedStringArray(PL.LIST.keys().map(func(k): return str(k)))) + " (estás en la %d)" % PL.cur(), C_ERR, out)
			elif load("res://scripts/net/coop.gd").is_online(w):
				adm_log(w, "En una sala cooperativa todavía no se puede cambiar de planta", C_ERR, out)
			else:
				w.set_meta("travel_to", int(pn))
				adm_log(w, "Viajando a la " + PL.name_of(pn), C_OK, out)
		"god":
			P.adm.god = true if A0 == "on" else (false if A0 == "off" else not P.adm.god)
			adm_log(w, "Invulnerabilidad " + ("activada" if P.adm.god else "desactivada"), C_OK, out)
		"level", "nivel":
			var pi = parse_int(a0)
			var n := clampi(pi if pi else 1, 1, 200)
			P.lvl = n
			P.xp = 0
			P.hp = P.mhp()
			P.mp = P.mmp()
			adm_log(w, "Nivel %d" % n, C_OK, out)
		"give":
			var id = find_item(a0)
			var pi = parse_int(a1)
			var n := clampi(pi if pi else 1, 1, 999)
			if id == null:
				adm_log(w, "No existe ese objeto. Ejemplos: " + ", ".join(PackedStringArray(ITEMS.keys().slice(0, 40))), C_ERR, out)
			else:
				P.inv[id] += n
				adm_log(w, "+%d %s" % [n, ITEMS[id].n], C_OK, out)
		"unlockall", "todo", "everything":
			# Admin master code (not in the reference): every unlock at once.
			var EQUIP: Dictionary = Ref.t("EQUIP")
			var FUSE: Dictionary = Ref.t("FUSE")
			for k in ITEMS:
				var want: int = 1 if EQUIP.has(k) else (5 if FUSE.has(k) else 99)
				P.inv[k] = maxi(int(P.inv[k]), want)
			P.adm.god = true
			P.adm.free = true
			P.lvl = 200
			P.xp = 0
			P.bonus.fly = 1
			load("res://scripts/sim/grimoire.gd").unlock_all(P) # todos los hechizos y núcleos en todos los báculos
			P.bonus.pet = maxi(int(P.bonus.pet), 3)
			P.hp = P.mhp()
			P.mp = P.mmp()
			P.st = P.mst()
			P.food = 100.0
			P.water = 100.0
			adm_log(w, "Código maestro: todo desbloqueado (invulnerable, nivel 200, todos los objetos, hechizos y esencias, vuelo, 4 mascotas, construcción y fabricación gratis)", C_OK, out)
			w.fx({"k": "burst", "p": P.pos + Vector3(0, 1, 0), "c": C_ECHO})
		"giveall":
			var EQUIP: Dictionary = Ref.t("EQUIP")
			var FUSE: Dictionary = Ref.t("FUSE")
			for k in ITEMS:
				P.inv[k] += 1 if (EQUIP.has(k) or FUSE.has(k)) else 25
			adm_log(w, "Todos los objetos añadidos", C_OK, out)
		"spell":
			if A0 == "unlockall":
				for k in Ref.t("FUSE"):
					P.inv[k] += 5
				for k in Ref.t("ESS"):
					P.inv[k] += 10
				adm_log(w, "Todos los hechizos (×5) y esencias (×10) añadidos", C_OK, out)
			else:
				adm_log(w, "Uso: /spell unlockall", null, out)
		"diplomacia":
			var lines: Array = load("res://scripts/sim/diplomacy.gd").status_lines(w)
			adm_log(w, "Relaciones y tratados:", C_OK, out)
			for line in lines:
				adm_log(w, String(line), null, out)
		"purgar":
			var race := String(A0).to_lower()
			var aliases := {"humanos": "colina", "hombres": "colina", "colina": "colina", "elfos": "elfo", "elfo": "elfo"}
			race = String(aliases.get(race, race))
			if not load("res://scripts/net/coop.gd").auth(w):
				adm_log(w, "Solo el anfitrión puede purificar un grupo", C_ERR, out)
			else:
				var ok: bool = load("res://scripts/sim/corruption.gd").cleanse(w, race)
				adm_log(w, "El grupo queda purificado" if ok else "Ese grupo no está corrompido", C_OK if ok else C_ERR, out)
		"spawn":
			_cmd_spawn(w, A0, A1, a1, out)
		"coins", "monedas":
			var pc = parse_int(a0)
			var nc := clampi(pc if pc else 100, 1, 99999)
			P.inv.moneda = int(P.inv.get("moneda", 0)) + nc
			adm_log(w, "+%d monedas de oro" % nc, C_OK, out)
		"moblevel":
			var pi = parse_int(a0)
			P.adm.ml = clampi(pi if pi else 0, 0, 300)
			adm_log(w, ("Las nuevas criaturas tendrán nivel %d" % P.adm.ml) if P.adm.ml else "Nivel de criaturas automático según la zona", C_OK, out)
		"teleport", "tp":
			_cmd_tp(w, A0, a0, a1, a.size(), out)
		"setrarity":
			if A0 == "auto" or A0 == "":
				P.adm.rar = -1
				adm_log(w, "Rareza aleatoria", C_OK, out)
			elif not RALIAS.has(A0):
				adm_log(w, "Rarezas: comun, poco_comun, raro, epico, legendario, mitico, unico, auto", C_ERR, out)
			else:
				var i: int = RALIAS[A0]
				P.adm.rar = i
				adm_log(w, "Rareza fijada: " + RARS[i].n, C_OK, out)
		"fusion":
			var slot: String = "baculo" if P.hand == "baculo" and P.eq.baculo != null else "arma"
			var wid = P.eq[slot]
			if wid == null:
				adm_log(w, "Equipa un arma primero", C_ERR, out)
			else:
				var FEL: Dictionary = Ref.t("FEL")
				var els: Array = FEL.keys()
				var cur = P.fus.get(wid)
				var idx: int = els.find(cur.get("e")) if cur != null else -1
				var nx: String = els[(idx + 1) % els.size()]
				P.fus[wid] = {"e": nx, "r": mini(5, int(P.adm.rar)) if P.adm.rar >= 0 else 3, "lv": 3}
				adm_log(w, "%s + %s (%s, nv 3): %s" % [ITEMS[wid].n, FEL[nx].n, RARS[P.fus[wid].r].n, FEL[nx].d], C_OK, out)
				w.fx({"k": "burst", "p": P.pos + Vector3(0, 1, 0), "c": FEL[nx].c})
		"build":
			if A0 == "unlockall":
				P.adm.free = not P.adm.free
				adm_log(w, "Construcción y fabricación gratis activadas" if P.adm.free else "Construcción gratis desactivada", C_OK, out)
			else:
				adm_log(w, "Uso: /build unlockall", null, out)
		"clear":
			var n := 0
			for o in w.ents.duplicate():
				if not Ref.mob(o.kind).is_empty() and not o.tame and (not o.boss or o.get("tmp", false)):
					_mobs().remove_ent(w, o)
					n += 1
			for q in w.camps:
				q.pop = false
				q.cd = 60.0
				q.alarm = 0.0
			adm_log(w, "%d criaturas eliminadas (los campamentos vuelven en 1 min)" % n, C_OK, out)
		"vaciar", "emptyinv":
			# empties the backpack (coins included); equipped weapons and armour stay on
			var nk := 0
			for k in P.inv.keys(): # every item keeps its key at 0 (code reads P.inv[k] directly)
				if P.inv[k] is int or P.inv[k] is float:
					nk += int(P.inv[k])
					P.inv[k] = 0
			adm_log(w, "Mochila vaciada (%d objetos). Lo que llevas equipado se queda" % nk, C_OK, out)
		"testarena":
			tp_to(w, 0, Terrain.PLAZA + 22)
			var lv: int = int(P.adm.ml) if P.adm.ml else maxi(1, P.lvl)
			adm_spawn(w, "*", 6, 14, {"lvl": lv})
			P.hp = P.mhp()
			P.mp = P.mmp()
			adm_log(w, "Arena de pruebas: 6 goblins de nivel %d a tu alrededor" % lv, C_OK, out)
		"ai", "ia":
			P.adm.noai = true if A0 == "off" else (false if A0 == "on" else not P.adm.noai)
			adm_log(w, "IA de criaturas " + ("desactivada" if P.adm.noai else "activada"), C_OK, out)
		"dmg", "damage":
			var pf = parse_float(a0)
			P.adm.dm = clampf(pf if pf else 1.0, 0.1, 100.0)
			adm_log(w, "Multiplicador de daño ×" + js_num(P.adm.dm), C_OK, out)
		"weather", "clima":
			adm_log(w, "Clima: " + String(_weather().force(w, A0)), C_OK, out)
		"time", "hora":
			var night := A0 == "night" or A0 == "noche"
			w.day_t = 0.85 if night else 0.38
			adm_log(w, "Es de noche" if night else "Es de día", C_OK, out)
		"invasion":
			var lv: int = int(P.adm.ml) if P.adm.ml else maxi(1, P.lvl)
			adm_spawn(w, "*", 8, 32, {"lvl": lv, "angry": 60})
			load("res://scripts/sim/camps.gd").bmsg(w, P.pos.x, P.pos.z, "¡Invasión goblin!", 0.4)
			adm_log(w, "Oleada de 8 goblins de nivel %d" % lv, C_OK, out)
		"heal", "curar":
			P.hp = P.mhp()
			P.mp = P.mmp()
			P.st = P.mst()
			P.food = 100.0
			P.water = 100.0
			adm_log(w, "Curado", C_OK, out)
		"coins", "monedas":
			var pc = parse_int(a0)
			var nc := clampi(pc if pc else 100, 1, 99999)
			P.inv.moneda += nc
			adm_log(w, "+%d monedas de oro" % nc, C_OK, out)
		"skills", "habilidades":
			# árbol de habilidades (skills.gd): /skills max | reset
			var Sk = load("res://scripts/sim/skills.gd")
			if A0 == "reset" or A0 == "reiniciar":
				Sk.reset(w)
				adm_log(w, "Habilidades reiniciadas", C_OK, out)
			else:
				Sk.max_all(w)
				P.hp = P.mhp()
				P.mp = P.mmp()
				adm_log(w, "Todas las habilidades a rango 5", C_OK, out)
		_:
			adm_log(w, "Comando desconocido. Escribe /help", C_ERR, out)
	return "\n".join(PackedStringArray(out))


static func _cmd_spawn(w, A0: String, A1: String, a1: String, out: Array) -> void:
	var P = w.P
	if A0 == "boss":
		var key := A1 if A1 != "" else "dragon"
		if not BOSS_ALIAS.has(key):
			adm_log(w, "Jefes: dragon, alfa, titan, rey, caudillo, reina, matriarca, rey_enano, arana (Reina Araña)", C_ERR, out)
			return
		var b: String = BOSS_ALIAS[key]
		if b == "arana":
			var o: Dictionary = adm_spawn(w, b, 1, 16, {"spider_queen": true})[0]
			var nombre: String = load("res://scripts/sim/dungeon_sim.gd").ent_name(o)
			adm_log(w, "Jefe invocado: " + nombre, C_OK, out)
			return
		var kb: bool = Ref.mob(b).has("gob") # const kb=!!MOB[b].gob
		var opt := {"lvl": int(P.adm.ml) if P.adm.ml else (30 if kb else 0)}
		if kb:
			opt.rar = 6
		var o: Dictionary = adm_spawn(w, b, 1, 16, opt)[0]
		if kb:
			o.angry = 60.0
		adm_log(w, "Jefe invocado: " + (String(Ref.mob(b).n) if o.boss else _combat().mob_name(o)), C_OK, out)
		return
	if A0 == "wyvern_gris":
		var og: Dictionary = adm_spawn(w, "wyvern_gris", 1, 14.0)[0]
		adm_log(w, "Invocado: " + String(Ref.mob(og.kind).n), C_OK, out)
		return
	if A0 == "jinete_orco": # jinetes de lobo (wolf_riders.gd)
		var nj := clampi(parse_int(a1) if parse_int(a1) else 1, 1, 20)
		for i in nj:
			var x: float = P.pos.x + sin(P.face) * (11.0 + i * 2.5) + cos(P.face) * (i % 3 - 1) * 3.0
			var z: float = P.pos.z + cos(P.face) * (11.0 + i * 2.5) - sin(P.face) * (i % 3 - 1) * 3.0
			load("res://scripts/sim/wolf_riders.gd").spawn_pair(w, x, z, "orco", int(P.adm.ml))
		adm_log(w, "%d jinete%s de lobo" % [nj, "s" if nj > 1 else ""], C_OK, out)
		return
	var k = null
	if KALIAS.has(A0):
		k = KALIAS[A0]
	else:
		var d: Dictionary = Ref.mob(A0)
		if not d.is_empty() and not d.get("boss", false):
			k = A0
	var pi = parse_int(a1)
	var n := clampi(pi if pi else 1, 1, 60)
	if k == null:
		adm_log(w, "Criaturas: " + ", ".join(PackedStringArray(KALIAS.keys())), C_ERR, out)
		return
	var opt := {}
	if A0 == "asesino":
		opt.lvl = maxi(15, int(P.adm.ml) if P.adm.ml else 15)
	adm_spawn(w, k, n, 10, opt)
	adm_log(w, "%d criatura%s creada%s" % [n, "s" if n > 1 else "", "s" if n > 1 else ""], C_OK, out)


static func _cmd_tp(w, wh: String, a0: String, a1: String, na: int, out: Array) -> void:
	var x = null
	var z = null
	var half := Terrain.HALF
	var ci := -1
	if wh == "goblin_city" or wh == "ciudad_goblin":
		ci = 1
	elif wh == "goblin_camp" or wh == "goblin" or wh == "campamento":
		ci = 0
	if ci >= 0:
		var q = w.camps[ci] if w.camps.size() > ci else (w.camps[0] if w.camps.size() else null)
		if q != null:
			x = q.x + sin(q.ga) * (q.R + 12)
			z = q.z + cos(q.ga) * (q.R + 12)
	elif CIV_TP.has(wh):
		for q in w.camps:
			if String(q.get("civ", "")) == CIV_TP[wh]:
				x = q.x + sin(q.ga) * (q.R + 12)
				z = q.z + cos(q.ga) * (q.R + 12)
				break
	elif wh == "mercado" or wh == "mercado2" or wh == "market":
		var ms: Array = w.get_meta("markets", [])
		if not ms.is_empty():
			var m: Dictionary = ms[1] if wh == "mercado2" and ms.size() > 1 else ms[0]
			x = m.x + 3
			z = m.z + m.R - 4
	elif wh == "aldea" or wh == "village":
		if w.village != null:
			x = w.village.x + 4
			z = w.village.z + 5
	elif wh == "mercado" or wh == "mercado2" or wh == "market":
		# mercados neutrales (civs.gd)
		var MK: Array = load("res://scripts/sim/civs.gd").markets(w)
		if MK.size():
			var m = MK[1] if wh == "mercado2" and MK.size() > 1 else MK[0]
			x = m.x + 3
			z = m.z + float(m.R) - 4
	elif wh == "santuario" or wh == "home" or wh == "spawn":
		x = 0.0
		z = 8.0
	else:
		var L = null
		for l in w.lairs:
			if l.k == wh or (wh == "dragon" and l.k == "wyvern"):
				L = l
				break
		if L != null:
			x = L.x + 36
			z = L.z
		else:
			var nx = to_number(a0) if na > 0 else null
			var nz = to_number(a1) if na > 1 else null
			if nx != null and nz != null:
				x = clampf(nx, -half + 15, half - 15)
				z = clampf(nz, -half + 15, half - 15)
	if x == null:
		adm_log(w, "Lugares: goblin_camp, goblin_city, orcos, elfos, elfos_oscuros, enanos, mercado, mercado2, aldea, santuario, alfa, titan, wyvern, o coordenadas x z", C_ERR, out)
		return
	tp_to(w, float(x), float(z))
	adm_log(w, "Teletransportado", C_OK, out)
