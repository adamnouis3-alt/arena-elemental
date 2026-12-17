## Equipo élfico (petición del usuario; no está en la referencia): dos espadas élficas de hoja curva y una
## armadura ligera de escamas en forma de hoja. Todo lo nuevo vive aquí (datos + reglas); los archivos
## compartidos solo llaman a estas funciones:
##   - ref_data.gd → install(t): ITEMS / WPN / EQUIP / ATK / WDESC / RECIPES (al final; el índice de las
##     recetas de la referencia no cambia). Claves nuevas solamente: las partidas viejas cargan igual
##     (save_game.gd recorre P.inv, que nace de ITEMS, y descarta equipo desconocido).
##   - Tipo de arma "elfica" (WPN.t): golpes propios (ATK.elfica: arcos rápidos y fluidos; potente: estocada
##     con zancada), recuperación más corta que la katana, daño por golpe ×0,9 de la katana y multiplicador del
##     golpe potente "bigm" 1,5 (1,7 el resto, combat.gd melee_params). "parry": la ventana de parada del jugador
##     se multiplica por este valor (duel.gd parry_window) con la espada en la mano.
##   - Armadura: "ak" (reducción de daño, player_state.gd armor_k) y "res" {elemento: fracción}: resistencia a
##     golpes elementales (player_sim.gd damage_player(e): "magia" = orbes de chamanes y magos, "fuego" =
##     aliento del Dragón Negro). Peso del valor por defecto (attributes.gd, 0,2): ni frena ni cansa.
##   - Banco élfico (crafting.gd st "elfica"): dentro del santuario élfico o junto a un mercader élfico.
##   - Mercados: stock_markets(w) añade el equipo a los mercaderes élficos tras civs_gen.gd (main.gd), sin
##     tocar el stock del navegador que comparan las pruebas de paridad. Precios propios (PRICE).
##   - Botín: guard_drop() al morir un elfo con equipo (combat.gd kill), con su propio generador (no mueve w.rnd).
##   - Los elfos de la civilización llevan su equipo (NPC_GEAR; se ve el modelo de elf_rig.gd, con su propia espada y armadura).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")

const TYPE := "elfica"
const SWORDS := ["hoja_elfica", "hoja_alba", "hoja_guardiana"]
const ARMOR := "arm_hojas"
const KEYS := ["hoja_elfica", "hoja_alba", "arm_hojas", "hoja_guardiana", "arm_guardiana", "g_yelmo", "g_hombreras", "g_brazales", "g_guantes", "g_quijotes", "g_grebas", "g_botas"]
## piezas sueltas de la armadura de la Guardiana: ranura -> objeto
const PARTS := {"armadura": "arm_guardiana", "yelmo": "g_yelmo", "hombreras": "g_hombreras", "brazales": "g_brazales", "guantes": "g_guantes", "quijotes": "g_quijotes", "grebas": "g_grebas", "botas": "g_botas"}
const DROP_SEED := 515151
const BENCH_R := 4.5 # distancia a un mercader élfico que cuenta como banco

const ITEMS := {
	"g_yelmo": {"n": "Yelmo de la Guardiana", "c": "#e6d28a", "rar": 3, "d": "Yelmo de plata con visera de hoja y huecos para las orejas."},
	"g_hombreras": {"n": "Hombreras de la Guardiana", "c": "#e6d28a", "rar": 3, "d": "Hombreras de plata en forma de hoja, con ribete dorado."},
	"g_brazales": {"n": "Brazales y codales de la Guardiana", "c": "#e6d28a", "rar": 3, "d": "Brazales de plata con codales en hoja y enredaderas doradas."},
	"g_guantes": {"n": "Guanteletes de la Guardiana", "c": "#e6d28a", "rar": 3, "d": "Guanteletes ligeros de plata articulada."},
	"g_quijotes": {"n": "Quijotes y rodilleras de la Guardiana", "c": "#e6d28a", "rar": 3, "d": "Placas de muslo y rodilleras de plata con hojas grabadas."},
	"g_grebas": {"n": "Grebas de la Guardiana", "c": "#e6d28a", "rar": 3, "d": "Grebas de plata que cubren la espinilla, con ribete dorado."},
	"g_botas": {"n": "Escarpes de la Guardiana", "c": "#e6d28a", "rar": 3, "d": "Botas de plata con punta de hoja. Dan la misma ligereza que unas botas."},
	"hoja_guardiana": {"n": "Hoja de la Guardiana", "c": "#e6d28a", "rar": 3,
		"d": "La espada élfica de la Guardiana de las Hojas: hoja curva de plata grabada y guarda de hojas doradas. La más rápida y certera de las hojas élficas."},
	"arm_guardiana": {"n": "Armadura de la Guardiana", "c": "#e6d28a", "rar": 3,
		"d": "Armadura completa de plata pulida con hojas y enredaderas doradas: yelmo, peto, hombreras, brazales, quijotes y grebas. Pesa poco y desvía magia y elementos."},
	"hoja_elfica": {"n": "Hoja élfica", "c": "#c8eedc", "rar": 1,
		"d": "Espada élfica ligera, de hoja curva en forma de hoja de árbol. Golpes rápidos y fluidos; su equilibrio alarga la ventana de parada."},
	"hoja_alba": {"n": "Hoja del alba", "c": "#9affd8", "rar": 2,
		"d": "La espada de los capitanes élficos: plata clara que brilla como el primer sol. Rápida, precisa y muy fácil de parar con ella."},
	"arm_hojas": {"n": "Armadura de hojas de plata", "c": "#d6ece0", "rar": 2,
		"d": "Escamas de plata en forma de hoja cosidas sobre seda. Tan ligera que ni frena ni cansa, y desvía parte de la magia y los elementos."},
}

const WPN := {
	"hoja_guardiana": {"t": "elfica", "dmg": 38, "reach": 3.1, "cd": 0.27, "st": 5, "parry": 1.7, "bigm": 1.6, "glow": "#d9c37a"},
	"hoja_elfica": {"t": "elfica", "dmg": 18, "reach": 2.9, "cd": 0.3, "st": 5, "parry": 1.5, "bigm": 1.5},
	"hoja_alba": {"t": "elfica", "dmg": 31, "reach": 3.0, "cd": 0.28, "st": 5, "parry": 1.6, "bigm": 1.5, "glow": "#9affd8"},
}

## light: arco fluido (el lado alterna con P.combo) · potente: estocada con zancada
const ATK := [{"d": 0.34, "h": [0.42]}, {"d": 0.5, "h": [0.5]}]
const DESC := "Arcos rápidos y fluidos · potente: estocada élfica · parada más fácil"
const RES := {"magia": 0.3, "fuego": 0.2, "hielo": 0.25, "rayo": 0.2, "veneno": 0.3}

const EQUIP := {
	"g_yelmo": {"s": "yelmo", "d": "−4 % de daño recibido · pieza de la armadura de la Guardiana", "ak": 0.04},
	"g_hombreras": {"s": "hombreras", "d": "−4 % de daño recibido · pieza de la armadura de la Guardiana", "ak": 0.04},
	"g_brazales": {"s": "brazales", "d": "−3 % de daño recibido · pieza de la armadura de la Guardiana", "ak": 0.03},
	"g_guantes": {"s": "guantes", "d": "−2 % de daño recibido · pieza de la armadura de la Guardiana", "ak": 0.02},
	"g_quijotes": {"s": "quijotes", "d": "−4 % de daño recibido · pieza de la armadura de la Guardiana", "ak": 0.04},
	"g_grebas": {"s": "grebas", "d": "−3 % de daño recibido · pieza de la armadura de la Guardiana", "ak": 0.03},
	"g_botas": {"s": "botas", "d": "−2 % de daño recibido · pieza de la armadura de la Guardiana", "ak": 0.02},
	"hoja_guardiana": {"s": "arma", "d": "38 de daño · " + DESC},
	"arm_guardiana": {"s": "armadura", "d": "−30 % de daño recibido · ligera · resiste magia y elementos", "ak": 0.3, "res": {"magia": 0.4, "fuego": 0.3, "hielo": 0.35, "rayo": 0.3, "veneno": 0.4}},
	"hoja_elfica": {"s": "arma", "d": "18 de daño · " + DESC},
	"hoja_alba": {"s": "arma", "d": "31 de daño · " + DESC},
	"arm_hojas": {"s": "armadura", "d": "−20 % de daño recibido · ligera · resiste magia y elementos", "ak": 0.2, "res": RES},
}

const RECIPES := [
	{"k": "g_yelmo", "st": "elfica", "d": "pieza de la armadura de la Guardiana", "need": {"hierro": 2, "oro": 1, "seda": 1}},
	{"k": "g_hombreras", "st": "elfica", "d": "pieza de la armadura de la Guardiana", "need": {"hierro": 2, "oro": 1, "seda": 1}},
	{"k": "g_brazales", "st": "elfica", "d": "pieza de la armadura de la Guardiana", "need": {"hierro": 2, "oro": 1, "seda": 1}},
	{"k": "g_guantes", "st": "elfica", "d": "pieza de la armadura de la Guardiana", "need": {"hierro": 2, "oro": 1, "seda": 1}},
	{"k": "g_quijotes", "st": "elfica", "d": "pieza de la armadura de la Guardiana", "need": {"hierro": 2, "oro": 1, "seda": 1}},
	{"k": "g_grebas", "st": "elfica", "d": "pieza de la armadura de la Guardiana", "need": {"hierro": 2, "oro": 1, "seda": 1}},
	{"k": "g_botas", "st": "elfica", "d": "pieza de la armadura de la Guardiana", "need": {"hierro": 2, "oro": 1, "seda": 1}},
	{"k": "hoja_guardiana", "st": "elfica", "d": "38 de daño · " + DESC, "need": {"hierro": 5, "oro": 3, "cristal": 3, "seda": 2}},
	{"k": "arm_guardiana", "st": "elfica", "d": "−30 % de daño · ligera · resiste magia y elementos", "need": {"hierro": 6, "oro": 3, "seda": 4, "cuero": 3}},
	{"k": "hoja_elfica", "st": "elfica", "d": "18 de daño · " + DESC, "need": {"hierro": 3, "seda": 2, "madera": 1}},
	{"k": "arm_hojas", "st": "elfica", "d": "−20 % de daño · ligera · resiste magia y elementos", "need": {"hierro": 4, "seda": 4, "cuero": 2}},
	{"k": "hoja_alba", "st": "elfica", "d": "31 de daño · " + DESC, "need": {"hierro": 4, "oro": 2, "cristal": 3, "seda": 2}},
]

## precio de compra en monedas (se vende al 40 %, como todo)
const PRICE := {"g_yelmo": 60, "g_hombreras": 70, "g_brazales": 70, "g_guantes": 50, "g_quijotes": 80, "g_grebas": 70, "g_botas": 60, "hoja_guardiana": 640, "arm_guardiana": 720, "hoja_elfica": 150, "arm_hojas": 260, "hoja_alba": 420}
## lo que añade cada mercader élfico a su puesto
const MARKET := ["hoja_elfica", "arm_hojas", "hoja_alba", "hoja_guardiana", "arm_guardiana", "g_yelmo", "g_hombreras", "g_brazales", "g_guantes", "g_quijotes", "g_grebas", "g_botas"]

## lo que llevan los elfos de la civilización: [arma, armadura]
const NPC_GEAR := {
	"elfo_gue": ["hoja_elfica", "arm_hojas"],
	"elfo_esc": ["hoja_elfica", "arm_hojas"],
	"elfo_rey": ["hoja_alba", "arm_hojas"],
}
## botín: [objeto, probabilidad]
const DROPS := {
	"elfo_gue": [["hoja_elfica", 0.12], ["arm_hojas", 0.06]],
	"elfo_esc": [["arm_hojas", 0.14], ["hoja_elfica", 0.06]],
	"elfo_rey": [["hoja_alba", 1.0], ["arm_hojas", 0.5], ["hoja_guardiana", 0.25], ["arm_guardiana", 0.2]],
}


static func install(t: Dictionary) -> void:
	if t.has("ITEMS"):
		for k in ITEMS:
			if not t.ITEMS.has(k):
				t.ITEMS[k] = ITEMS[k].duplicate(true)
	for pair in [["WPN", WPN], ["EQUIP", EQUIP]]:
		if not t.has(pair[0]):
			continue
		var dst: Dictionary = t[pair[0]]
		for k in pair[1]:
			if not dst.has(k):
				dst[k] = pair[1][k].duplicate(true)
	if t.has("ATK") and not t.ATK.has(TYPE):
		t.ATK[TYPE] = ATK.duplicate(true)
	if t.has("WDESC") and not t.WDESC.has(TYPE):
		t.WDESC[TYPE] = DESC
	if t.has("RECIPES"):
		for r in RECIPES:
			var have := false
			for q in t.RECIPES:
				if q.k == r.k:
					have = true
					break
			if not have:
				t.RECIPES.append(r.duplicate(true))


static var _c_ref = null


static func _ref():
	if _c_ref == null:
		_c_ref = load("res://scripts/data/ref_data.gd")
	return _c_ref


static func is_elven(id) -> bool:
	return id != null and KEYS.has(String(id))


# ---------------- combate ----------------
## Multiplicador de la ventana de parada del arma en la mano (1 = normal).
static func parry_mul(P) -> float:
	if P.eq.arma == null or String(P.hand) != "arma":
		return 1.0
	return float(_ref().wpn(String(P.eq.arma)).get("parry", 1.0))


## Fracción de un golpe del elemento e que para la armadura puesta (0..0,9).
static func resist(P, e: String) -> float:
	if e == "" or P.eq.armadura == null:
		return 0.0
	var r = _ref().t("EQUIP").get(String(P.eq.armadura), {}).get("res", {})
	return clampf(float(r.get(e, 0.0)), 0.0, 0.9) if typeof(r) == TYPE_DICTIONARY else 0.0


# ---------------- fabricación ----------------
## Banco élfico: dentro del santuario élfico o junto a un mercader élfico de un mercado.
static func near_bench(w) -> bool:
	var P = w.P
	for c in w.camps:
		if String(c.get("civ", "")) == "elfo" and JS.hypot(float(c.x) - P.pos.x, float(c.z) - P.pos.z) < float(c.get("R", 24.0)):
			return true
	for m in w.get_meta("markets", []):
		for v in m.get("mer", []):
			if String(v.get("race", "")) == "elfo" and JS.hypot(float(v.x) - P.pos.x, float(v.z) - P.pos.z) < BENCH_R:
				return true
	return false


# ---------------- comercio ----------------
## Precio propio (0 = no es equipo élfico).
static func price(k: String) -> int:
	return int(PRICE.get(k, 0))


## Añade el equipo élfico a los puestos élficos de los mercados (idempotente). main.gd lo llama después de
## civs_gen.gd; la generación (y su stock del navegador) no cambia.
static func stock_markets(w) -> void:
	for m in w.get_meta("markets", []):
		for v in m.get("mer", []):
			if String(v.get("race", "")) != "elfo" or typeof(v.get("stock")) != TYPE_ARRAY:
				continue
			for k in MARKET:
				if not v.stock.has(k):
					v.stock.append(k)


# ---------------- botín y PNJ ----------------
## [arma, armadura] de un elfo de la civilización, o [] si no lleva equipo élfico.
static func npc_gear(kind: String) -> Array:
	return NPC_GEAR.get(kind, [])


## Al morir un elfo con equipo (combat.gd kill): puede soltar su espada o su armadura. Generador propio.
static func guard_drop(w, o: Dictionary, c: Vector3) -> Array:
	var dr: Array = DROPS.get(String(o.get("kind", "")), [])
	var out: Array = []
	if dr.is_empty() or o.get("tame", false):
		return out
	var rng = w.get_meta("elf_rng") if w.has_meta("elf_rng") else null
	if rng == null:
		rng = JS.mulberry(DROP_SEED)
		w.set_meta("elf_rng", rng)
	var ri: int = int(o.get("rar", 0))
	var i := 0
	for d in dr:
		if rng.next() < minf(1.0, float(d[1]) * (1.0 + ri * 0.3)):
			load("res://scripts/sim/combat.gd").drop_loot(w, d[0], 1, Vector3(c.x + 0.7 * cos(i * 2.4), c.y, c.z - 0.7 * sin(i * 2.4)))
			out.append(d[0])
		i += 1
	return out
