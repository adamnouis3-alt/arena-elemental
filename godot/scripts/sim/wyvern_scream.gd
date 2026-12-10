## El chillido del wyvern (petición del usuario): de vez en cuando, volando o enfadado, chilla; quien esté cerca
## se asusta y se debilita. El jugador va más lento, ve la viñeta de miedo (shadow_riders.gd) y pega menos;
## las criaturas huyen del sitio y pegan menos. No afecta a jefes, espectros, mascotas ni vecinos, y el de una
## mascota no asusta a ningún jugador. Decide el anfitrión; los invitados reciben el aviso (coop.gd).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const KINDS := ["wyvern", "wyvern_gris"]
const SCARE_R := 45.0
const FEAR_T := 5.0 # s asustado (lento o huyendo)
const WEAK_T := 7.0 # s debilitado
const WEAK_K := 0.6 # daño que se hace estando débil
const SLOW_K := 0.65 # velocidad del jugador asustado
const MSG := "¡El chillido del wyvern te hiela la sangre! Estás débil."


## world.gd sim(): cada par, cada paso.
static func tick(w, dt: float) -> void:
	var P = w.P
	var pw := float(P.get_meta("scr_weak", 0.0))
	if pw > 0.0:
		P.set_meta("scr_weak", 0.0 if P.dead > 0 else maxf(0.0, pw - dt))
	if not Coop.auth(w):
		return
	var weak: Dictionary = w.get_meta("scr_remote", {}) # id del compañero -> segundos
	for id in weak.keys():
		weak[id] = float(weak[id]) - dt
		if weak[id] <= 0.0:
			weak.erase(id)
	for o in w.ents:
		if float(o.get("scr_weak", 0.0)) > 0.0:
			o.scr_fear = maxf(0.0, float(o.get("scr_fear", 0.0)) - dt)
			o.scr_weak = float(o.scr_weak) - dt
			if o.scr_weak <= 0.0:
				o.scr_weak = 0.0
				o.dm = float(o.dm) / WEAK_K
		if not KINDS.has(String(o.kind)) or o.dead or o.gone or P.adm.noai or w.get_meta("flyers_off", false):
			continue
		if o.pos.y < Terrain.ground(o.pos.x, o.pos.z) + 6.0 and float(o.get("angry", 0.0)) <= 0.0:
			continue
		var cd := float(o.get("scr_cd", randf_range(3.0, 8.0))) - dt
		if cd <= 0.0:
			cd = randf_range(11.0, 22.0)
			scream(w, o)
		o.scr_cd = cd


static func scream(w, src: Dictionary) -> void:
	var p: Vector3 = src.pos
	var pet: bool = src.get("tame", false)
	w.fx({"k": "wyvern_scream", "p": p, "x": p.x, "z": p.z, "kind": String(src.kind), "pet": pet})
	if not pet:
		if _near(w.P.pos, p):
			frighten(w)
		var cn = Coop.of(w)
		if cn != null:
			var weak: Dictionary = w.get_meta("scr_remote", {})
			for id in cn.remotes:
				if _near(cn.remotes[id].pos, p):
					weak[id] = WEAK_T
			w.set_meta("scr_remote", weak)
	for o in w.ents:
		if o != src and _near(o.pos, p):
			scare(w, o, p)


static func _near(a: Vector3, b: Vector3) -> bool:
	return JS.hypot(a.x - b.x, a.z - b.z) < SCARE_R


## El jugador local (el Yelmo del Heraldo protege, como contra el alarido de la sombra).
static func frighten(w) -> void:
	var P = w.P
	var SR = load("res://scripts/sim/shadow_riders.gd")
	if P.dead > 0 or not SR.frighten(P):
		return
	SR.apply_slow(P, FEAR_T, SLOW_K)
	P.set_meta("fear_t", FEAR_T)
	P.set_meta("scr_weak", WEAK_T)
	w.msg(MSG)


static func scare(w, o: Dictionary, from: Vector3) -> bool:
	if not o.has("dm"): # los gólems y demás cuerpos sin daño propio ni se inmutan
		return false
	var kind := String(o.kind)
	if o.dead or o.gone or o.boss or o.get("tame", false) or o.get("folk", false) or String(o.get("cap", "")) != "" \
			or KINDS.has(kind) or String(o.get("swr", "")) != "" or load("res://scripts/sim/shadow_riders.gd").is_shadow(kind):
		return false
	if float(o.get("scr_weak", 0.0)) <= 0.0:
		o.dm = float(o.dm) * WEAK_K
	o.scr_weak = WEAK_T
	o.scr_fear = FEAR_T
	o.scr_x = from.x
	o.scr_z = from.z
	o.press = false
	if o.has("ml"):
		load("res://scripts/sim/duel_ai.gd").interrupt(o)
	w.fx({"k": "floater", "p": Vector3(o.pos.x, o.pos.y + float(o.cy) * 2 + 0.3, o.pos.z), "n": "¡Miedo!", "e": ""})
	return true


## mobs.gd: hacia dónde huye una criatura asustada (Vector2.ZERO = no está asustada).
static func flee_dir(o: Dictionary) -> Vector2:
	if float(o.get("scr_fear", 0.0)) <= 0.0:
		return Vector2.ZERO
	var d := Vector2(o.pos.x - float(o.scr_x), o.pos.z - float(o.scr_z))
	return d.normalized() if d.length() > 0.01 else Vector2(0, 1)


## combat.gd hurt(): factor del daño según quién pega ("me", un id de compañero o una criatura).
static func dmg_k(w, source) -> float:
	if not (source is String) or source == "npc":
		return 1.0 # las criaturas asustadas ya pegan menos con su o.dm
	if source == "me" or source == "":
		return WEAK_K if float(w.P.get_meta("scr_weak", 0.0)) > 0.0 else 1.0
	return WEAK_K if (w.get_meta("scr_remote", {}) as Dictionary).has(source) else 1.0
