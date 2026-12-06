## Necesidades de los PNJ (petición del usuario; no está en la referencia): hambre, sed, cansancio y ambición,
## y la elección de objetivo por utilidad. Funciones puras (sin mundo): npc_life.gd las llama con un contexto.
##
## o.lf (diccionario pequeño en la entidad, solo en el anfitrión; nunca se guarda):
##   hu hambre 0..1, th sed 0..1, fa cansancio 0..1, am ambición 0..1, g objetivo, gt s en el objetivo,
##   t0 instante de la última actualización (las necesidades se ponen al día de golpe al decidir: decay()).
## Ritmos (s de juego; un día dura 480 s, la noche ~230 s): sed llena en ~1/TH_RATE s, hambre en ~1/HU_RATE s,
## cansancio sube despierto (más rápido trabajando o cazando) y baja durmiendo / descansando junto al fuego.
## Objetivos: idle (la IA propia del PNJ), sleep, drink, eat, hunt, rest, patrol, chore, home.
## utilities() da una puntuación por objetivo; pick() elige el mayor con histéresis (el objetivo actual +HYST)
## y desempate por un número fijo del PNJ (sin tiradas de w.rnd).
extends RefCounted

const TH_RATE := 1.0 / 330.0
const HU_RATE := 1.0 / 460.0
const FA_RATE := 1.0 / 620.0
const FA_BUSY := 1.8 # × cansancio cazando / patrullando
const FA_SLEEP := 1.0 / 90.0 # recuperación durmiendo
const FA_REST := 1.0 / 60.0 # recuperación sentado junto al fuego
const AM_RATE := 1.0 / 900.0 # la ambición crece despacio en los fuertes
const HYST := 0.15
const GOALS := ["idle", "sleep", "drink", "eat", "hunt", "rest", "patrol", "chore", "home"]
## objetivos que alejan del hogar (limitados por hogar para que el campamento no se vacíe)
const AWAY := ["hunt", "patrol"]


## Estado inicial (desfasado por PNJ con h0..h2 en [0, 1), números fijos del PNJ). `food` 0..10: despensa del hogar.
static func init(h0: float, h1: float, h2: float, food: float = 5.0) -> Dictionary:
	var hungry := clampf(0.55 - food * 0.05, 0.0, 0.55)
	return {"hu": clampf(h0 * 0.45 + hungry, 0.0, 0.95), "th": h1 * 0.6, "fa": h2 * 0.4, "am": h0 * 0.3,
		"g": "", "gt": 0.0, "t0": -1.0, "nd": h2 * 2.0}


## Pone al día las necesidades tras `el` s en el objetivo actual (sleep / rest recuperan, hunt / patrol cansan).
static func decay(lf: Dictionary, el: float, strong: bool = false) -> void:
	if el <= 0.0:
		return
	var g := String(lf.get("g", ""))
	lf.th = clampf(float(lf.th) + TH_RATE * el * (0.35 if g == "sleep" else 1.0), 0.0, 1.0)
	lf.hu = clampf(float(lf.hu) + HU_RATE * el * (0.35 if g == "sleep" else 1.0), 0.0, 1.0)
	if g == "sleep":
		lf.fa = clampf(float(lf.fa) - FA_SLEEP * el, 0.0, 1.0)
	elif g == "rest" and bool(lf.get("sit", false)):
		lf.fa = clampf(float(lf.fa) - FA_REST * el, 0.0, 1.0)
	else:
		lf.fa = clampf(float(lf.fa) + FA_RATE * el * (FA_BUSY if AWAY.has(g) else 1.0), 0.0, 1.0)
	if strong:
		lf.am = clampf(float(lf.get("am", 0.0)) + AM_RATE * el, 0.0, 1.0)


## Puntuación de cada objetivo. ctx: night, sentry (vigía: no duerme), hunter (rol cazador), water (hay agua o
## barril), prey (presa conocida), food (despensa 0..10), far (m al hogar), n_away {objetivo: cuántos ya},
## max_away, mounted (va montado), day_k (0..1 lo avanzado del día).
static func utilities(lf: Dictionary, ctx: Dictionary) -> Dictionary:
	var u := {}
	var night := bool(ctx.get("night", false))
	var hu := float(lf.hu)
	var th := float(lf.th)
	var fa := float(lf.fa)
	var food := float(ctx.get("food", 5.0))
	u.idle = 0.22
	u.sleep = 0.0
	if not bool(ctx.get("sentry", false)):
		if night:
			u.sleep = 0.9 + fa * 0.2
		elif fa > 0.85:
			u.sleep = fa * 0.9
	u.drink = th * th * 1.25 if th > 0.35 and bool(ctx.get("water", true)) else 0.0
	u.eat = hu * hu * 1.15 if hu > 0.45 and food >= 1.0 else 0.0
	u.hunt = 0.0
	if not night and bool(ctx.get("prey", false)):
		var need := hu * hu * 1.05 + (0.25 if bool(ctx.get("hunter", false)) else 0.0)
		if food < 3.0:
			need += (3.0 - food) * 0.12 # despensa vacía: los cazadores salen aunque no tengan hambre
		u.hunt = need
	u.rest = fa * 0.75 if not night and fa > 0.4 else 0.0
	u.patrol = (0.34 if bool(ctx.get("patroller", false)) else 0.12) if not night else 0.05
	u.chore = 0.0 if night else 0.28
	var far := float(ctx.get("far", 0.0))
	u.home = 0.55 + (far - 45.0) / 90.0 if far > 45.0 else 0.0
	if night and far > 25.0:
		u.home = maxf(float(u.home), 0.95) # a casa a dormir
	# límite de cuántos del mismo hogar se alejan a la vez
	var na: Dictionary = ctx.get("n_away", {})
	var mx := int(ctx.get("max_away", 2))
	for g in AWAY:
		if int(na.get(g, 0)) >= mx and String(lf.get("g", "")) != g:
			u[g] = 0.0
	return u


## Objetivo con mayor utilidad; el actual gana HYST; desempate estable con `tie` (0..1).
static func pick(u: Dictionary, cur: String, tie: float = 0.0) -> String:
	var best := "idle"
	var bs := -1.0
	var i := 0
	for g in GOALS:
		var s := float(u.get(g, 0.0))
		if g == cur and s > 0.0:
			s += HYST
		s += fposmod(tie * 7.0 + i * 0.37, 1.0) * 0.001
		if s > bs:
			bs = s
			best = g
		i += 1
	return best


## XP que hace falta para el siguiente nivel tras `gained` niveles ganados (crece: el progreso es lento).
static func xp_need(gained: int) -> float:
	return 120.0 * (1.0 + 0.6 * float(gained))
