## Atributos y clases (diseño del dueño del repositorio, no está en la referencia mundo.html).
## - Atributos: 3 puntos por nivel (P.lvl-1 niveles), aparte del árbol de habilidades. Reiniciar es gratis.
##   vida, resistencia (estamina), maná, velocidad, peso (carga máxima) y daño cuerpo a cuerpo.
## - Clase: se elige una vez al empezar y es definitiva. Bonus de +25 % en lo suyo (espadachín +12,5 % a magia
##   y a cuerpo a cuerpo).
## - Peso: cada objeto de la mochila pesa; por encima de la carga máxima vas más lento (hasta el 40 %).
## Los valores viven en P.at (clave -> puntos) y P.cls (clave de CLASSES o ""). Se leen en:
##   player_state.gd  mhp, mmp, mst (estamina máx.), spd_mul (velocidad, asesino y carga), max_pets (domador)
##   combat.gd        daño cuerpo a cuerpo (guerrero, espadachín, «dano»)
##   spells.gd        daño mágico (mago, espadachín)
##   pets.gd          domador: doma con más vida y mascotas más fuertes
extends RefCounted

const PER_LEVEL := 3
const MAX_PTS := 50

const AT := [
	{"k": "vida", "n": "Vida", "d": "+10 de vida máxima", "c": "#ff5a5a"},
	{"k": "res", "n": "Resistencia", "d": "+10 de estamina máxima", "c": "#7ad88a"},
	{"k": "mana", "n": "Maná", "d": "+8 de maná máximo", "c": "#6a9aff"},
	{"k": "vel", "n": "Velocidad", "d": "+2 % de velocidad", "c": "#8ae8ff"},
	{"k": "peso", "n": "Peso", "d": "+15 de carga máxima", "c": "#c08a4a"},
	{"k": "dano", "n": "Daño cuerpo a cuerpo", "d": "+3 % de daño con armas", "c": "#ff8a5a"},
]

const BONUS := 0.25
const CLASS_ORDER := ["mago", "guerrero", "espadachin", "domador", "asesino"]
const CLASSES := {
	"mago": {"n": "Mago", "c": "#a07aff", "d": "+25 % de daño mágico"},
	"guerrero": {"n": "Guerrero", "c": "#ff8a5a", "d": "+25 % de daño cuerpo a cuerpo"},
	"espadachin": {"n": "Espadachín", "c": "#ffd24a", "d": "+12,5 % de daño mágico y cuerpo a cuerpo"},
	"domador": {"n": "Domador", "c": "#7ad88a", "d": "Doma con el 50 % de vida (no el 40 %), mascotas con +25 % de vida y una mascota más"},
	"asesino": {"n": "Asesino", "c": "#8ab8ff", "d": "+25 % de velocidad"},
}

## Carga máxima base y peso de los objetos (lo que no está aquí pesa 0,2 por unidad)
const BASE_CARRY := 120.0
const CARRY_MIN_SPEED := 0.4
const WEIGHT := {"madera": 0.5, "piedra": 0.8, "hierro": 1.0, "oro": 1.0, "cristal": 0.5, "cuero": 0.3, "seda": 0.2,
	"quitina": 0.4, "carne": 0.3, "asado": 0.3, "bayas": 0.05, "moneda": 0.01, "pocion": 0.3, "elixir": 0.3, "granpocion": 0.4,
	"armcuero": 4.0, "armhierro": 8.0, "botas": 1.5}
const WEAPON_W := 3.0
const STAFF_W := 2.0


static func keys() -> Array:
	return AT.map(func(a): return a.k)


static func val(P, k: String) -> int:
	return int(P.at.get(k, 0))


static func spent(P) -> int:
	var n := 0
	for k in P.at:
		n += int(P.at[k])
	return n


static func free_points(P) -> int:
	return maxi(0, (int(P.lvl) - 1) * PER_LEVEL - spent(P))


static func why_not(P, k: String) -> String:
	if not keys().has(k):
		return "Atributo desconocido"
	if val(P, k) >= MAX_PTS:
		return "Máximo"
	if free_points(P) <= 0:
		return "Sin puntos libres"
	return ""


static func up(w, k: String) -> bool:
	var P = w.P
	if why_not(P, k) != "":
		return false
	P.at[k] = val(P, k) + 1
	w.msg("%s · %d" % [name_of(k), P.at[k]])
	return true


static func reset(w) -> void:
	w.P.at = {}
	_clamp_pools(w.P)
	w.msg("Atributos reiniciados")


static func name_of(k: String) -> String:
	for a in AT:
		if a.k == k:
			return a.n
	return k


## Elige la clase (solo si aún no tiene una: es definitiva)
static func choose_class(w, c: String) -> bool:
	var P = w.P
	if P.cls != "" or not CLASSES.has(c):
		return false
	P.cls = c
	w.msg("Ahora eres %s: %s" % [CLASSES[c].n.to_lower(), CLASSES[c].d])
	return true


# ---------------- efectos ----------------
static func class_mul(P, kind: String) -> float:
	match P.cls:
		"mago":
			return 1.0 + (BONUS if kind == "magia" else 0.0)
		"guerrero":
			return 1.0 + (BONUS if kind == "fisico" else 0.0)
		"espadachin":
			return 1.0 + (BONUS * 0.5 if kind == "magia" or kind == "fisico" else 0.0)
		"asesino":
			return 1.0 + (BONUS if kind == "velocidad" else 0.0)
		"domador":
			return 1.0 + (BONUS if kind == "doma" else 0.0)
	return 1.0


static func magic_mul(P) -> float:
	return class_mul(P, "magia")


static func melee_mul(P) -> float:
	return class_mul(P, "fisico") * (1.0 + val(P, "dano") * 0.03)


static func carry(P) -> float:
	return BASE_CARRY + val(P, "peso") * 15.0


static func item_weight(k: String) -> float:
	if WEIGHT.has(k):
		return WEIGHT[k]
	var R = load("res://scripts/data/ref_data.gd")
	if R.t("WPN").has(k):
		return WEAPON_W
	if R.t("STF").has(k):
		return STAFF_W
	return 0.2


static func load_of(P) -> float:
	var n := 0.0
	for k in P.inv:
		var c := float(P.inv[k])
		if c > 0:
			n += c * item_weight(k)
	return n


## Velocidad por la carga: 1 hasta la carga máxima; luego baja hasta CARRY_MIN_SPEED al llevar el doble.
static func carry_mul(P) -> float:
	var cap := carry(P)
	var l := load_of(P)
	if l <= cap:
		return 1.0
	return maxf(CARRY_MIN_SPEED, 1.0 - (l - cap) / cap)


static func speed_mul(P) -> float:
	return (1.0 + val(P, "vel") * 0.02) * class_mul(P, "velocidad") * carry_mul(P)


## Domador: fracción de vida a la que se puede domar (0,4 → 0,5)
static func tame_frac(P, base: float) -> float:
	return base * class_mul(P, "doma")


# ---------------- guardado ----------------
static func sanitize(v) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in keys():
		if v.has(k):
			var n := clampi(int(v[k]) if typeof(v[k]) in [TYPE_INT, TYPE_FLOAT] else 0, 0, MAX_PTS)
			if n > 0:
				out[k] = n
	return out


static func sanitize_class(v) -> String:
	return v if v is String and CLASSES.has(v) else ""


static func _clamp_pools(P) -> void:
	P.hp = minf(P.hp, P.mhp())
	P.mp = minf(P.mp, P.mmp())
	P.st = minf(P.st, P.mst())
