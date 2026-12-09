## Árbol de habilidades (mundo.html SK, skFree, skUp; no está en la referencia original).
## Tres ramas de cinco habilidades con hasta 5 rangos cada una. Se gana 1 punto por nivel (P.lvl-1 en total)
## y reiniciar es gratis. Para subir una habilidad hace falta al menos 1 rango en la anterior de su rama.
## Los rangos viven en P.sk (player_state.gd) y los efectos se leen con P.skv("clave") en:
##   player_state.gd  vit (vida máx.), men (maná máx.), pie (armadura), agi (velocidad), arc (daño mágico)
##   combat.gd        fue (daño cuerpo a cuerpo), agu (coste de golpes), eje (ejecutor), fus (fusión)
##   spells.gd        tor (coste de hechizos), fus
##   player_sim.gd    agu (regeneración de estamina), reg (vida), flu (maná), ala (maná al volar)
##   goblin_ai.gd     sig (sigilo)
##   interact.gd      rec (recolección doble)
extends RefCounted

const MAX_RANK := 5

const SK := [
	{"n": "Guerrero", "c": "#ff8a5a", "s": [
		{"k": "fue", "n": "Fuerza", "d": "+6 % daño cuerpo a cuerpo"},
		{"k": "vit", "n": "Vitalidad", "d": "+12 de vida máxima"},
		{"k": "agu", "n": "Aguante", "d": "+15 % estamina y −8 % coste de golpes"},
		{"k": "pie", "n": "Piel de hierro", "d": "−4 % daño recibido"},
		{"k": "eje", "n": "Ejecutor", "d": "+10 % daño a enemigos con menos del 35 % de vida"}]},
	{"n": "Arcano", "c": "#a07aff", "s": [
		{"k": "arc", "n": "Poder arcano", "d": "+7 % daño mágico"},
		{"k": "men", "n": "Mente amplia", "d": "+10 de maná máximo"},
		{"k": "flu", "n": "Flujo", "d": "+12 % regeneración de maná"},
		{"k": "fus", "n": "Maestro de fusión", "d": "+10 % bonus de fusión"},
		{"k": "tor", "n": "Torrente", "d": "−6 % coste de hechizos"}]},
	{"n": "Explorador", "c": "#7ad88a", "s": [
		{"k": "sig", "n": "Sigilo", "d": "−8 % distancia a la que te detectan"},
		{"k": "agi", "n": "Agilidad", "d": "+4 % velocidad"},
		{"k": "rec", "n": "Recolector", "d": "15 % de recoger el doble"},
		{"k": "ala", "n": "Alas ligeras", "d": "−8 % maná al volar"},
		{"k": "reg", "n": "Regeneración", "d": "+0,6 de vida por segundo"},
		{"k": "dom", "n": "Doma", "d": "+8 % de probabilidad al domar por rango"}]},
]


## Todas las claves válidas, en orden.
static func keys() -> Array:
	var a: Array = []
	for b in SK:
		for s in b.s:
			a.append(s.k)
	return a


## Rama e índice de una clave: [rama, índice] o [null, -1].
static func find(k: String) -> Array:
	for b in SK:
		for i in b.s.size():
			if b.s[i].k == k:
				return [b, i]
	return [null, -1]


static func spent(P) -> int:
	var n := 0
	for k in P.sk:
		n += int(P.sk[k])
	return n


## skFree=()=>Math.max(0,P.lvl-1-Σ P.sk)
static func free_points(P) -> int:
	return maxi(0, int(P.lvl) - 1 - spent(P))


## Motivo por el que no se puede subir (texto vacío si se puede).
static func why_not(P, k: String) -> String:
	var f := find(k)
	if f[0] == null:
		return "Habilidad desconocida"
	if P.skv(k) >= MAX_RANK:
		return "Rango máximo"
	if free_points(P) <= 0:
		return "Sin puntos libres"
	var i: int = f[1]
	if i > 0 and P.skv(f[0].s[i - 1].k) < 1:
		return "Necesitas " + str(f[0].s[i - 1].n)
	return ""


## skUp(k): sube un rango si se puede. Devuelve true si subió.
static func up(w, k: String) -> bool:
	var P = w.P
	if why_not(P, k) != "":
		return false
	P.sk[k] = P.skv(k) + 1
	var f := find(k)
	w.msg("%s · rango %d" % [f[0].s[f[1]].n, P.sk[k]])
	_clamp_pools(P)
	return true


## Reiniciar es gratis: devuelve todos los puntos.
static func reset(w) -> void:
	w.P.sk = {}
	_clamp_pools(w.P)
	w.msg("Habilidades reiniciadas")


## /skills max: todo a rango 5 (consola de admin; sube de nivel si no hay puntos suficientes).
static func max_all(w) -> void:
	var P = w.P
	var need: int = keys().size() * MAX_RANK + 1
	if P.lvl < need:
		P.lvl = need
	for k in keys():
		P.sk[k] = MAX_RANK


## Limpia lo leído de un guardado o de la red: solo claves conocidas, rangos enteros 0..5.
static func sanitize(v) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in keys():
		if v.has(k):
			var n := clampi(int(v[k]) if typeof(v[k]) in [TYPE_INT, TYPE_FLOAT] else 0, 0, MAX_RANK)
			if n > 0:
				out[k] = n
	return out


static func _clamp_pools(P) -> void:
	P.hp = minf(P.hp, P.mhp())
	P.mp = minf(P.mp, P.mmp())
