## Armas por rareza (6 categorías): Normal, Poco común, Raro, Épico, Legendario y Mítico.
## Cada arma básica (dagas, katana, espada, lanza, hacha y mandoble) tiene una versión por rareza con id
## "<base>_r<rareza>" (katana_r3 = katana épica). La Normal es el arma de siempre (katana, daga…).
## Cuanto mejor es la rareza: más daño (MUL), más difícil de conseguir (recetas de mejora en la forja que
## piden la versión anterior; la mítica solo cae de criaturas míticas/únicas y de jefes) y mejor modelo
## (scripts/game/weapon_look.gd). ref_data.gd llama a install(t) al leer las tablas: añade ITEMS, WPN, EQUIP
## y RECIPES sin tocar data/reference_tables.json. Los ids nuevos van al final de cada tabla.
## Botín: drop(w, o, c) usa su propio generador (no mueve w.rnd ni w.r()).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")

const BASES := ["daga", "katana", "espada", "lanza", "hacha", "mandoble"]
const NAMES := ["Normal", "Poco común", "Raro", "Épico", "Legendario", "Mítico"]
## color de cada rareza (texto, iconos, brillo del arma)
const COLORS := ["#c4c8d4", "#4ade6a", "#4aa8ff", "#b866ff", "#ffb22e", "#ff3248"]
## daño respecto a la Normal
const MUL := [1.0, 1.2, 1.45, 1.75, 2.1, 2.6]
## coletilla del nombre ("Katana de jade")
const SUFFIX := ["", "de jade", "de la marea", "de glicinia", "del sol naciente", "del abismo carmesí"]
## precio respecto a la Normal (comercio)
const PRICE_MUL := [1, 2, 5, 12, 30, 80]
## trofeo que pide la legendaria
const TROPHY := {"daga": "nucleo", "katana": "nucleo", "hacha": "colmillo", "lanza": "colmillo", "espada": "pluma", "mandoble": "pluma"}
## armas de jefe (ya existían): cuentan como legendarias
const BOSS := {"carmesi": 4, "escarcha": 4, "vacio": 4}

## Botín al morir una criatura: probabilidad de soltar un arma según su rareza (RARS 0..6) …
const DROP_P := [0.03, 0.05, 0.08, 0.12, 0.18, 0.3, 0.5]
## … y pesos de la rareza del arma [Normal, Poco común, Raro, Épico, Legendario, Mítico]
const DROP_W := [
	[70, 25, 5, 0, 0, 0],
	[45, 38, 14, 3, 0, 0],
	[25, 38, 27, 9, 1, 0],
	[10, 28, 35, 22, 4.5, 0.5],
	[0, 15, 33, 35, 15, 2],
	[0, 0, 20, 40, 32, 8],
	[0, 0, 0, 35, 45, 20],
]
## los jefes siempre sueltan un arma
const BOSS_W := [0, 0, 0, 50, 42, 8]
const SEED := 77031


static func id_of(base: String, tier: int) -> String:
	return base if tier <= 0 else "%s_r%d" % [base, tier]


## Rareza de un arma (0..5) o -1 si no es un arma con rareza.
static func tier(k) -> int:
	if typeof(k) != TYPE_STRING and typeof(k) != TYPE_STRING_NAME:
		return -1
	var s := String(k)
	if BOSS.has(s):
		return BOSS[s]
	if BASES.has(s):
		return 0
	var i := s.rfind("_r")
	if i > 0 and BASES.has(s.substr(0, i)):
		var n := s.substr(i + 2)
		if n.is_valid_int() and int(n) >= 1 and int(n) <= 5:
			return int(n)
	return -1


## Arma básica de la que sale (katana_r3 → katana).
static func base_of(k: String) -> String:
	var i := k.rfind("_r")
	return k.substr(0, i) if i > 0 and tier(k) > 0 and not BOSS.has(k) else k


static func install(t: Dictionary) -> void:
	if not t.has("WPN") or t.WPN.has("katana_r1"):
		return
	var rec_need := func(b: String, r: int) -> Dictionary:
		var prev := id_of(b, r - 1)
		match r:
			1: return {prev: 1, "hierro": 4, "cuero": 2}
			2: return {prev: 1, "hierro": 6, "oro": 2, "cristal": 1}
			3: return {prev: 1, "oro": 5, "cristal": 3, "oscura": 2}
			4: return {prev: 1, "oro": 8, "cristal": 5, TROPHY[b]: 1}
		return {}
	for r in range(1, 6):
		for b in BASES:
			var id := id_of(b, r)
			var W: Dictionary = t.WPN[b].duplicate()
			W.dmg = int(round(float(W.dmg) * MUL[r]))
			W.tier = r
			W.base = b
			if r >= 2:
				W.glow = COLORS[r]
			t.WPN[id] = W
			var bn: String = String(t.ITEMS[b].n)
			t.ITEMS[id] = {"n": "%s %s" % [bn, SUFFIX[r]], "c": COLORS[r]}
			var bd: String = String(t.EQUIP[b].d)
			var rest := bd.substr(bd.find("·")) if bd.find("·") >= 0 else ""
			var how := "se forja mejorando la de rareza anterior" if r < 5 else "solo la sueltan criaturas míticas, únicas y jefes"
			t.EQUIP[id] = {"s": "arma", "d": "%d de daño %s · %s · %s" % [W.dmg, rest, NAMES[r], how]}
			if r < 5:
				t.RECIPES.append({"k": id, "st": "forja", "up": true, "need": rec_need.call(b, r),
					"d": "%d de daño · %s · mejora de: %s" % [W.dmg, NAMES[r], String(t.ITEMS[id_of(b, r - 1)].n)]})


static func price(k: String, base_price: int) -> int:
	return base_price * PRICE_MUL[clampi(tier(k), 0, 5)]


## Rareza del arma que cae: índice según pesos (rng con next() en [0,1)).
static func roll(rng, weights: Array) -> int:
	var tot := 0.0
	for x in weights:
		tot += float(x)
	var v: float = rng.next() * tot
	for i in weights.size():
		v -= float(weights[i])
		if v < 0:
			return i
	return weights.size() - 1


## Arma de botín al morir `o` (solo el anfitrión/solitario llama a kill). Devuelve el id soltado o "".
static func drop(w, o: Dictionary, c: Vector3) -> String:
	if o.get("tame", false) or o.get("folk", false) or o.get("kind", "") == "golem":
		return ""
	var rng = w.get_meta("wpn_rng") if w.has_meta("wpn_rng") else null
	if rng == null:
		rng = JS.mulberry(SEED)
		w.set_meta("wpn_rng", rng)
	var ri: int = clampi(int(o.get("rar", 0)), 0, 6)
	var boss: bool = o.get("boss", false)
	if not boss and rng.next() >= DROP_P[ri]:
		return ""
	var r := roll(rng, BOSS_W if boss else DROP_W[ri])
	var b: String = BASES[mini(BASES.size() - 1, int(rng.next() * BASES.size()))]
	var id := id_of(b, r)
	load("res://scripts/sim/combat.gd").drop_loot(w, id, 1, Vector3(c.x + 0.7, c.y, c.z - 0.9))
	if r >= 3:
		w.msg("¡Arma %s: %s!" % [NAMES[r].to_lower(), load("res://scripts/data/ref_data.gd").item_name(id)])
	return id
