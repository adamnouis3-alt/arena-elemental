## Grimorio: la magia ya no viene entera de primeras (petición del dueño, no está en la referencia).
##   - Hechizos: cada uno de los 32 (8 elementos × bola, poderoso, ulti y escudo) se aprende leyendo su tomo
##     (tomo_<elemento>_<tipo>). Se empieza sabiendo solo la Bola de fuego. Bola y escudo se fabrican en la mesa
##     arcana con esencias; el poderoso cae de criaturas fuertes (legendarias, míticas, únicas) o se fabrica con
##     muchos recursos; la ulti solo la sueltan los jefes o se fabrica con un trofeo de jefe.
##   - Báculos con núcleos: un báculo solo lanza los elementos de los núcleos engarzados (nuc_<elemento>). Cada
##     báculo tiene huecos según su rareza, como las espadas (weapon_tiers.gd): aprendiz 1 … abismo 4. El báculo
##     de aprendiz empieza con el núcleo de fuego. Engarzar en un báculo lleno cambia el último núcleo (vuelve a
##     la bolsa).
##   - Esencias nuevas para los elementos que no tenían: viento (eviento), tierra (etierra) y luz (eluz).
## Estado: P.spl {elemento: [tipos sabidos]} y P.nuc {báculo: [elementos]} (se guardan en save_game.gd).
## Botín: drop(w, o, c) con su propio generador (no mueve w.rnd ni w.r()).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Magic := preload("res://scripts/data/magic_data.gd")

## Esencia de cada elemento (las 5 de la referencia y 3 nuevas)
const ESS := {"fuego": "chispa", "rayo": "nrayo", "hielo": "fhielo", "veneno": "veneno", "oscuridad": "oscura",
	"viento": "eviento", "tierra": "etierra", "luz": "eluz"}
const NEW_ESS := {
	"eviento": {"n": "Esencia de viento", "c": "#d6efe9", "rar": 1, "d": "Esencia de viento. La sueltan el Wyvern de Tormenta, los elfos y, rara vez, los ciervos."},
	"etierra": {"n": "Esencia de tierra", "c": "#c08a4a", "rar": 1, "d": "Esencia de tierra. La sueltan los gólems, los enanos, los escorpiones y algún jabalí."},
	"eluz": {"n": "Esencia de luz", "c": "#ffd98a", "rar": 2, "d": "Esencia de luz. La sueltan los elfos, los espectros al disiparse y los jefes."},
}
## Báculos por rareza (0 Normal … 5 Mítico) y huecos para núcleos
const STAFF_TIER := {"aprendiz": 0, "baston": 1, "cetro": 2, "baculo_glicinia": 3, "astral": 4, "baculo_abismo": 5}
const SLOTS := [1, 1, 2, 2, 3, 4]
const NEW_STF := {
	"baculo_glicinia": {"mul": 1.52, "cost": 0.82, "glow": "#b866ff"},
	"baculo_abismo": {"mul": 2.0, "cost": 0.7, "glow": "#ff3248"},
}
const NEW_STAFF_ITEMS := {
	"baculo_glicinia": {"n": "Báculo de glicinia", "c": "#b866ff", "rar": 3,
		"d": "Báculo épico de madera de glicinia con flores de cristal. 2 huecos para núcleos."},
	"baculo_abismo": {"n": "Báculo del abismo carmesí", "c": "#ff3248", "rar": 5,
		"d": "Báculo mítico tallado en hueso de dragón. 4 huecos para núcleos. Solo lo sueltan los jefes y las criaturas míticas."},
}
## Tipos: 0 bola, 1 poderoso, 2 ulti, 3 escudo
const TIER_ID := ["bola", "poderoso", "ulti", "escudo"]
const TOME_RAR := [1, 3, 4, 2]
const TROPHIES := ["nucleo", "colmillo", "pluma"]
const SEED := 55127


static func tome_id(e: String, tier: int) -> String:
	return "tomo_%s_%s" % [e, TIER_ID[tier]]


static func core_id(e: String) -> String:
	return "nuc_" + e


## Elemento y tipo de un tomo ("tomo_fuego_ulti" → ["fuego", 2]) o [] si no lo es.
static func parse_tome(k: String) -> Array:
	if not k.begins_with("tomo_"):
		return []
	for e in Magic.ELEMS:
		for t in 4:
			if k == tome_id(e, t):
				return [e, t]
	return []


static func core_elem(k: String) -> String:
	if k.begins_with("nuc_") and Magic.ELEMS.has(k.substr(4)):
		return k.substr(4)
	return ""


static func install(t: Dictionary) -> void:
	if not t.has("ITEMS") or t.ITEMS.has("tomo_fuego_bola"):
		return
	for k in NEW_ESS:
		t.ITEMS[k] = NEW_ESS[k].duplicate()
		if t.has("ESS") and not (t.ESS as Array).has(k):
			t.ESS.append(k)
	if t.has("STF"):
		for k in NEW_STF:
			t.STF[k] = NEW_STF[k].duplicate()
			t.ITEMS[k] = NEW_STAFF_ITEMS[k].duplicate()
			t.EQUIP[k] = {"s": "baculo", "d": "Magia · +%d %% de daño y −%d %% de maná · %d huecos para núcleos" % [
				int(round((NEW_STF[k].mul - 1.0) * 100)), int(round((1.0 - NEW_STF[k].cost) * 100)), SLOTS[STAFF_TIER[k]]]}
	for k in STAFF_TIER: # descripción de los báculos de siempre con sus huecos
		if t.EQUIP.has(k) and String(t.EQUIP[k].d).find("huecos") < 0 and String(t.EQUIP[k].d).find("hueco") < 0:
			var n: int = SLOTS[STAFF_TIER[k]]
			t.EQUIP[k].d = String(t.EQUIP[k].d) + (" · %d hueco para núcleos" % n if n == 1 else " · %d huecos para núcleos" % n)
	for e in Magic.ELEMS:
		var EL: Dictionary = Magic.EL[e]
		t.ITEMS[core_id(e)] = {"n": "Núcleo de %s" % String(EL.n).to_lower(), "c": EL.c, "rar": 2,
			"d": "Cristal con el poder del %s. Engárzalo en tu báculo para poder lanzar sus hechizos." % String(EL.n).to_lower()}
		t.USE[core_id(e)] = {"b": "Engarzar", "m": ""}
		t.RECIPES.append({"k": core_id(e), "st": "arcana", "need": {ESS[e]: 5, "cristal": 4, "oro": 2},
			"d": "Núcleo de %s para engarzar en el báculo" % String(EL.n).to_lower()})
		for ti in 4:
			var id := tome_id(e, ti)
			var sn := Magic.spell_name(e, ti)
			t.ITEMS[id] = {"n": "Tomo: " + sn, "c": EL.c, "rar": TOME_RAR[ti], "d": _tome_desc(e, ti)}
			t.USE[id] = {"b": "Aprender", "m": ""}
			var need := {}
			match ti:
				0: need = {ESS[e]: 3, "cristal": 2}
				3: need = {ESS[e]: 4, "cristal": 3, "oro": 1}
				1: need = {ESS[e]: 8, "cristal": 6, "oro": 5}
				2: need = {ESS[e]: 12, "cristal": 10, "oro": 8, TROPHIES[Magic.ELEMS.find(e) % 3]: 1}
			t.RECIPES.append({"k": id, "st": "arcana", "need": need, "d": "Aprende %s (%s)" % [sn, ["bola", "ataque poderoso", "ulti", "escudo"][ti]]})
	t.RECIPES.append({"k": "baculo_glicinia", "st": "forja", "need": {"cetro": 1, "oro": 6, "cristal": 6, "oscura": 3, "eluz": 2},
		"d": "Báculo épico: +52 % de daño, −18 % de maná, 2 huecos"})


static func _tome_desc(e: String, ti: int) -> String:
	var how: String = ["Se fabrica en la mesa arcana con esencias.", "Lo sueltan las criaturas legendarias, míticas y únicas, o se fabrica con muchos recursos.",
		"Solo lo sueltan los jefes, o se fabrica con un trofeo de jefe.", "Se fabrica en la mesa arcana con esencias y oro."][ti]
	return "Léelo para aprender %s. Necesitas un báculo con núcleo de %s. %s" % [Magic.spell_name(e, ti), String(Magic.EL[e].n).to_lower(), how]


# ---------------------------------------------------------------- estado del jugador
## Lo que sabe un jugador nuevo: la Bola de fuego, y el báculo de aprendiz con núcleo de fuego.
static func defaults(P) -> void:
	P.spl = {"fuego": [0]}
	P.nuc = {"aprendiz": ["fuego"]}


static func knows(P, e: String, tier: int) -> bool:
	return (P.spl.get(e, []) as Array).has(tier)


static func slots_of(staff) -> int:
	if staff == null:
		return 0
	return SLOTS[int(STAFF_TIER.get(String(staff), 0))]


static func cores_of(P, staff = null) -> Array:
	var s = staff if staff != null else P.eq.baculo
	if s == null:
		return []
	return P.nuc.get(String(s), [])


static func staff_has(P, e: String) -> bool:
	return cores_of(P).has(e)


## Lee P.spl / P.nuc de una partida guardada: solo elementos, tipos y báculos conocidos, y nunca más núcleos
## que huecos. Sin datos (partida de antes del grimorio): lo de un jugador nuevo.
static func load_from(P, spl, nuc) -> void:
	defaults(P)
	if typeof(spl) == TYPE_DICTIONARY:
		var o := {}
		for e in spl:
			if Magic.ELEMS.has(str(e)) and typeof(spl[e]) == TYPE_ARRAY:
				var a: Array = []
				for t in spl[e]:
					if (typeof(t) == TYPE_INT or typeof(t) == TYPE_FLOAT) and int(t) >= 0 and int(t) <= 3 and not a.has(int(t)):
						a.append(int(t))
				a.sort()
				if not a.is_empty():
					o[str(e)] = a
		P.spl = o
	if typeof(nuc) == TYPE_DICTIONARY:
		var o := {}
		for s in nuc:
			if STAFF_TIER.has(str(s)) and typeof(nuc[s]) == TYPE_ARRAY:
				var a: Array = []
				for e in nuc[s]:
					if Magic.ELEMS.has(str(e)) and not a.has(str(e)) and a.size() < slots_of(str(s)):
						a.append(str(e))
				o[str(s)] = a
		P.nuc = o


## Todo desbloqueado (consola /unlockall y pruebas).
static func unlock_all(P) -> void:
	for e in Magic.ELEMS:
		P.spl[e] = [0, 1, 2, 3]
	for s in STAFF_TIER:
		P.nuc[s] = Magic.ELEMS.duplicate()


## Puede lanzar el tipo `tier` del elemento `e` ahora mismo. Devuelve "" o el motivo.
static func why_not(P, e: String, tier: int) -> String:
	if not staff_has(P, e):
		return "Tu báculo no tiene núcleo de %s: engarza uno (Núcleo de %s)" % [String(Magic.EL[e].n).to_lower(), String(Magic.EL[e].n).to_lower()]
	if not knows(P, e, tier):
		return "No conoces %s: consigue su tomo" % Magic.spell_name(e, tier)
	return ""


## Leer un tomo (inventory_ops.gd _apply). Devuelve el mensaje; si ya lo sabías, el tomo vuelve a la bolsa.
static func learn(w, k: String) -> String:
	var P = w.P
	var pt := parse_tome(k)
	if pt.is_empty():
		return ""
	var e: String = pt[0]
	var ti: int = pt[1]
	if knows(P, e, ti):
		P.inv[k] = int(P.inv.get(k, 0)) + 1
		return "Ya conoces %s" % Magic.spell_name(e, ti)
	var a: Array = (P.spl.get(e, []) as Array).duplicate()
	a.append(ti)
	a.sort()
	P.spl[e] = a
	w.fx({"k": "learn", "e": e, "p": P.pos + Vector3(0, 1.2, 0)})
	var tip := "" if staff_has(P, e) else " (necesitas un núcleo de %s en el báculo)" % String(Magic.EL[e].n).to_lower()
	return "¡Has aprendido %s!%s" % [Magic.spell_name(e, ti), tip]


## Engarzar un núcleo en el báculo equipado (inventory_ops.gd _apply).
static func socket(w, k: String) -> String:
	var P = w.P
	var e := core_elem(k)
	var s = P.eq.baculo
	if s == null:
		P.inv[k] = int(P.inv.get(k, 0)) + 1
		return "Equipa un báculo para engarzar el núcleo"
	var cur: Array = (P.nuc.get(String(s), []) as Array).duplicate()
	if cur.has(e):
		P.inv[k] = int(P.inv.get(k, 0)) + 1
		return "Tu báculo ya tiene ese núcleo"
	var n := slots_of(s)
	var out := ""
	if cur.size() >= n: # lleno: cambia el último
		var old: String = cur.pop_back()
		P.inv[core_id(old)] = int(P.inv.get(core_id(old), 0)) + 1
		out = " (sacas el núcleo de %s)" % String(Magic.EL[old].n).to_lower()
	cur.append(e)
	P.nuc[String(s)] = cur
	P.el = Magic.ELEMS.find(e)
	w.fx({"k": "set_el", "e": e})
	return "Núcleo de %s engarzado en %s%s" % [String(Magic.EL[e].n).to_lower(), load("res://scripts/data/ref_data.gd").item_name(String(s)), out]


## Siguiente elemento del báculo en la dirección `dir` (Q / rueda). Devuelve el índice en Magic.ELEMS o -1.
static func next_el(P, dir: int) -> int:
	var c := cores_of(P)
	if c.is_empty():
		return -1
	var n := Magic.ELEMS.size()
	for i in range(1, n + 1):
		var j := posmod(int(P.el) + dir * i, n)
		if c.has(Magic.ELEMS[j]):
			return j
	return -1


# ---------------------------------------------------------------- botín
static func _rng(w):
	if not w.has_meta("grim_rng"):
		w.set_meta("grim_rng", JS.mulberry(SEED))
	return w.get_meta("grim_rng")


## Botín de magia al morir `o`: esencias nuevas, núcleos, tomos y báculos. Devuelve los ids soltados.
static func drop(w, o: Dictionary, c: Vector3) -> Array:
	var out: Array = []
	if o.get("tame", false) or o.get("folk", false):
		return out
	var rng = _rng(w)
	var kind := String(o.get("kind", ""))
	var ri: int = clampi(int(o.get("rar", 0)), 0, 6)
	var boss: bool = o.get("boss", false)
	var Combat = load("res://scripts/sim/combat.gd")
	var put := func(id: String, n: int) -> void:
		var a := float(out.size()) * 1.7 + 0.6
		Combat.drop_loot(w, id, n, Vector3(c.x + sin(a) * 1.3, c.y, c.z + cos(a) * 1.3))
		out.append(id)
	# esencias nuevas
	var ess := {}
	if kind == "wyvern":
		ess["eviento"] = [3, 1.0]
	if kind.begins_with("elfo_"):
		ess["eviento"] = [1, 0.15]
		ess["eluz"] = [1, 0.15]
	if kind == "ciervo":
		ess["eviento"] = [1, 0.1]
	if kind == "golem":
		ess["etierra"] = [2, 0.4]
	if kind.begins_with("enano_"):
		ess["etierra"] = [1, 0.15]
	if kind == "escorpion":
		ess["etierra"] = [1, 0.15]
	if kind == "jabali":
		ess["etierra"] = [1, 0.08]
	if kind == "espectro":
		ess["eluz"] = [1, 0.1]
	if boss:
		ess["eluz"] = [2, 1.0]
	for k in ess:
		if rng.next() < float(ess[k][1]) * (1.0 + ri * 0.3):
			put.call(k, int(ess[k][0]))
	# núcleos: criaturas épicas o mejores (10 % … 40 %), jefes siempre
	if boss or (ri >= 3 and rng.next() < 0.1 * (ri - 2)):
		put.call(core_id(Magic.ELEMS[int(rng.next() * 8) % 8]), 1)
	# tomos: poderoso de criaturas fuertes (legendaria o mejor) y de jefes; ulti solo de jefes
	if boss:
		var e: String = Magic.ELEMS[int(rng.next() * 8) % 8]
		put.call(tome_id(e, 2 if rng.next() < 0.5 else 1), 1)
	elif ri >= 4 and rng.next() < 0.12 * (ri - 3):
		put.call(tome_id(Magic.ELEMS[int(rng.next() * 8) % 8], 1), 1)
	# báculo mítico: jefes (15 %) y criaturas míticas o únicas (4 %)
	if (boss and rng.next() < 0.15) or (not boss and ri >= 5 and rng.next() < 0.04):
		put.call("baculo_abismo", 1)
		w.msg("¡Báculo mítico: Báculo del abismo carmesí!")
	return out
