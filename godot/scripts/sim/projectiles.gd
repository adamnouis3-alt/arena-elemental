## Armas lanzadas, flechas y jabalinas (petición del usuario; portado de su juego Oathless: thrown_weapon.gd,
## dropped_weapon.gd, weapon_data.gd throw_*). No está en la referencia. Sin nodos: main.gd / world.gd lo
## llaman con ganchos de una línea; lo dibuja scripts/game/projectile_visual.gd.
##
## Jugador:
##   throw_weapon(w[, o, d])  tecla J: lanza el arma de la mano (P.eq.arma queda vacío: peleas con los puños
##                            o el báculo hasta que la recoges o cambias). Dagas, hachas y lanzas vuelan bien
##                            (THROW por tipo: velocidad, daño, dispersión, giro o de punta, prob. de clavarse);
##                            las espadas vuelan mal (giran despacio, se desvían, rara vez se clavan).
##   throw_item(w[, o, d])    tecla U: lanza una arrojadiza del inventario (jabalina > hacha > cuchillo).
##   bow_press / bow_release  arco en la mano: mantener el clic tensa (P.bow_t), soltar dispara una flecha;
##                            la velocidad y el daño crecen con el tiempo tensado (draw_power, DRAW_T).
##   try_pickup(w) / prompt(w) E: recoge lo que está en el suelo (las flechas de alrededor de golpe); un arma
##                            vuelve a la mano si la tienes vacía, si no a la mochila.
## (o, d) = rayo de la cámara (main.gd lo pasa); sin él se reconstruye como la cámara en tercera persona.
## La puntería apunta al primer suelo / criatura del rayo y compensa la gravedad para ese punto
## (elevation_for, como Oathless); el arco bajo después cae (gravedad G real en el vuelo).
##
## Vuelo (tick, todos los pares): gravedad, giro, choque con criaturas (cápsula vertical pos..pos+2·cy),
## suelo/colisiones. Daño = base × velocidad de impacto / velocidad de salida (0.6..1.15); en humanoides,
## impacto en la cabeza ×HEAD_MULT; contra un humanoide que no te ha visto (npc_ai.gd unaware) ×SNEAK_MULT.
## Al dar: se clava en la criatura (sigue su cuerpo; cae al suelo cuando muere) o cae al lado; en el suelo:
## se clava de punta (lanzas, flechas, dagas que muerden) o queda tumbada. Las flechas se recuperan a veces
## (ARROW_KEEP_*). Las armas del jugador nunca desaparecen; lo demás a los DROP_LIFE s.
##
## Enemigos (anfitrión): algunos humanoides cuerpo a cuerpo (roles gue/exp, THROWER_P por mob) llevan
## JAV_N jabalinas y las lanzan entre JAV_MIN y JAV_MAX m (hit_player: guardia/parada como cualquier golpe).
## Las flechas de los arqueros (camps.gd w.arrows) que se clavan en el suelo se pueden recoger a veces, y
## los arqueros sueltan flechas (y a veces un arco) al morir.
##
## Co-op (coop.gd mensaje "prj", Protocol.prj): a=s salida de un proyectil (todos lo simulan), a=d dónde
## quedó (solo lo decide el anfitrión: daño y resultado son del anfitrión), a=p alguien lo recogió.
## Azar: hashes del id (h01), nunca w.rnd (la secuencia de la referencia no cambia).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Protocol := preload("res://scripts/net/protocol.gd")

const G := 9.8
# ---- arco ----
const DRAW_T := 0.9 # s hasta tensar del todo
const MIN_DRAW := 0.12 # soltar antes no dispara
const ARROW_SPD_MIN := 24.0
const ARROW_SPD_MAX := 58.0
const ARROW_DMG := 32.0
const ARROW_KEEP_BODY := 0.5 # flecha recuperable tras clavarse en una criatura
const ARROW_KEEP_GROUND := 0.7 # … o en el suelo
const BOW_ZOOM := 16.0 # grados de campo de visión menos con el arco tenso
# ---- golpes ----
const HEAD_MULT := 2.0
const HEAD_H := 0.32 # m bajo la coronilla que cuentan como cabeza (× escala)
const SNEAK_MULT := 2.0
const THROW_ANIM := 0.4
const PICK_R := 2.2
const DROP_LIFE := 300.0
const MAX_AIM := 90.0
## por tipo de arma (WPN.t): m/s, × daño del arma, dispersión (rad), prob. de clavarse, giro (rad/s, 0 = de punta)
const THROW := {
	"daga": {"spd": 22.0, "mul": 1.7, "spread": 0.012, "stick": 0.9, "spin": 15.0},
	"hacha": {"spd": 16.0, "mul": 1.35, "spread": 0.02, "stick": 0.8, "spin": 10.0},
	"lanza": {"spd": 24.0, "mul": 1.9, "spread": 0.006, "stick": 0.95, "spin": 0.0},
	"katana": {"spd": 14.0, "mul": 0.7, "spread": 0.07, "stick": 0.3, "spin": 12.0},
	"espada": {"spd": 13.0, "mul": 0.6, "spread": 0.08, "stick": 0.3, "spin": 10.0},
	"mandoble": {"spd": 10.5, "mul": 0.5, "spread": 0.1, "stick": 0.2, "spin": 7.0},
	"arco": {"spd": 11.0, "mul": 1.0, "spread": 0.1, "stick": 0.0, "spin": 6.0},
	"puno": {"spd": 11.0, "mul": 1.0, "spread": 0.1, "stick": 0.0, "spin": 6.0},
}
## arrojadizas del inventario (y la flecha): daño base, m/s, dispersión, prob. de clavarse, giro
const ITEM_THROW := {
	"jabalina": {"dmg": 34.0, "spd": 26.0, "spread": 0.006, "stick": 0.95, "spin": 0.0},
	"hacha_arrojadiza": {"dmg": 28.0, "spd": 18.0, "spread": 0.015, "stick": 0.85, "spin": 11.0},
	"cuchillo_arrojadizo": {"dmg": 18.0, "spd": 24.0, "spread": 0.01, "stick": 0.85, "spin": 16.0},
	"flechas": {"dmg": ARROW_DMG, "spd": ARROW_SPD_MAX, "spread": 0.0, "stick": 0.9, "spin": 0.0},
}
const THROWABLES := ["jabalina", "hacha_arrojadiza", "cuchillo_arrojadizo"]
# ---- enemigos ----
const THROWER_P := 0.3
const THROWER_ROLES := ["gue", "exp"]
const JAV_N := 2
const JAV_MIN := 7.0
const JAV_MAX := 20.0
const JAV_SPD := 22.0
const JAV_CD := 5.0
const JAV_P := 0.35 # prob. por comprobación (cada NPC_T s)
const NPC_T := 0.5
const ENEMY_ARROW_KEEP := 0.4
const ARCHER_ARROWS := [2, 5]
const ARCHER_BOW_P := 0.08


static var _c_npc_ai = null


static func _npc_ai():
	if _c_npc_ai == null:
		_c_npc_ai = load("res://scripts/sim/npc_ai.gd")
	return _c_npc_ai


static var _c_combat = null


static func _combat():
	if _c_combat == null:
		_c_combat = load("res://scripts/sim/combat.gd")
	return _c_combat


## Estado en el World (meta): vuelos, objetos caídos, contador de ids.
static func st(w) -> Dictionary:
	if not w.has_meta("prj"):
		w.set_meta("prj", {"fly": [], "drops": [], "n": 0, "arw": [], "roll": 0, "nt": 0.0, "arq": {}, "kc": {}, "last_hit": {}})
	return w.get_meta("prj")


static func flights(w) -> Array:
	return st(w).fly


static func drops(w) -> Array:
	return st(w).drops


## [0, 1) determinista a partir de un texto (ids de proyectil, de criatura…).
## (hash() de un texto apenas cambia en los bits bajos entre "host:1" y "host:2": se mezcla como murmur3.)
static func h01(key: String, salt: int = 0) -> float:
	var x: int = hash(key + "#" + str(salt)) & 0xFFFFFFFF
	x ^= x >> 16
	x = (x * 0x85ebca6b) & 0xFFFFFFFF
	x ^= x >> 13
	x = (x * 0xc2b2ae35) & 0xFFFFFFFF
	x ^= x >> 16
	return float(x & 0xFFFFFF) / 16777216.0


static func _new_id(w) -> String:
	var S := st(w)
	S.n = int(S.n) + 1
	return "%s:%d" % [Coop.my_net_id(w), int(S.n)]


static func is_weapon(item: String) -> bool:
	return (Ref.t("WPN") as Dictionary).has(item)


static func item_label(item: String) -> String:
	return Ref.item_name(item)


# ======================================================================= física
## La elevación (rad) con la que un tiro a `speed` m/s, con gravedad `g`, sube `rise` m (negativo: baja) en
## `distance` m de suelo: el más plano de los dos arcos (ThrownWeapon.elevation_for de Oathless). Fuera de
## alcance devuelve NAN.
static func elevation_for(distance: float, rise: float, speed: float, g: float = G) -> float:
	if distance < 0.01 or speed < 0.01:
		return 0.0
	var v2 := speed * speed
	var root := v2 * v2 - g * (g * distance * distance + 2.0 * rise * v2)
	if root < 0.0:
		return NAN
	return atan((v2 - sqrt(root)) / (g * distance))


## Velocidad de salida desde `from` para pasar por `target` a `speed` m/s (fuera de alcance: hacia arriba
## de la línea, como mucho 45°).
static func launch_vel(from: Vector3, target: Vector3, speed: float) -> Vector3:
	var dx := target - from
	var hd := Vector2(dx.x, dx.z)
	var dist := hd.length()
	if dist < 0.01:
		return Vector3(0, 1, 0) * speed if dx.y >= 0 else Vector3(0, -1, 0) * speed
	var el := elevation_for(dist, dx.y, speed)
	if is_nan(el):
		el = minf(atan2(dx.y, dist) + 0.25, PI * 0.25)
	var hn := hd / dist
	return Vector3(hn.x * cos(el), sin(el), hn.y * cos(el)) * speed


## Rayo de la cámara reconstruido desde P (main.gd _update_cam sin la colisión con el terreno).
static func default_aim(P) -> Array:
	var f := Vector3(sin(P.yaw), 0, cos(P.yaw))
	var r := Vector3(-f.z, 0, f.x)
	var cp := cos(P.pitch)
	var spp := sin(P.pitch)
	if P.cam == "1p":
		return [P.pos + Vector3(0, 1.62, 0) + f * 0.15, Vector3(f.x * cp, -spp, f.z * cp).normalized()]
	var piv: Vector3 = P.pos + Vector3(0, 1.75, 0) - r * 0.55
	var dist := 4.3
	var cam := Vector3(piv.x - f.x * dist * cp, piv.y + dist * spp, piv.z - f.z * dist * cp)
	var look := piv + f * 2.5 + Vector3(0, -0.25, 0)
	return [cam, (look - cam).normalized()]


## Primer punto del rayo que toca el suelo o una criatura, por delante de `from` (o el final del rayo).
static func aim_point(w, o: Vector3, d: Vector3, from: Vector3) -> Vector3:
	var s := 0.5
	while s < MAX_AIM:
		var p := o + d * s
		s += 0.6
		if (p - from).dot(d) < 1.5:
			continue
		if p.y < Terrain.ground(p.x, p.z):
			return p
		for e in w.ents:
			if e.dead or e.gone or e.tame or e.get("ridden", false):
				continue
			if JS.hypot(p.x - e.pos.x, p.z - e.pos.z) < float(e.r) * 0.8 and p.y > e.pos.y and p.y < e.pos.y + float(e.cy) * 2.0:
				return p
	return o + d * MAX_AIM


static func _launch_from(P, bow: bool) -> Vector3:
	var f := Vector3(sin(P.yaw), 0, cos(P.yaw))
	var r := Vector3(-f.z, 0, f.x)
	var seat := 1.0 if P.mount != null else 0.0
	return P.pos + Vector3(0, (1.55 if bow else 1.5) + seat, 0) + f * 0.5 - r * (0.0 if bow else 0.2) # weapon hand: hero_model arm_r (+X)


# ======================================================================= acciones del jugador
static func can_act(w) -> bool:
	var P = w.P
	return w.playing and not w.ui_open and not w.bm.on and P.dead <= 0 and String(P.cap) == "" and P.stun <= 0 \
		and not P.swim and P.kick_t <= 0


static func bow_in_hand(P) -> bool:
	return P.hand == "arma" and P.eq.arma == "arco"


## 0..1 según el tiempo tensado.
static func draw_power(t: float) -> float:
	return clampf(t / DRAW_T, 0.0, 1.0)


## Cuánto se ha tensado (0..1, suavizado) para el modelo del arco y la retícula; -1 si no se tensa.
static func pull(P) -> float:
	var t: float = P.bow_t
	if t < 0:
		return -1.0
	var k := draw_power(t)
	return 1.0 - (1.0 - k) * (1.0 - k)


## Grados de campo de visión que quita el arco tenso (main.gd _update_cam).
static func aim_zoom(w) -> float:
	if w == null:
		return 0.0
	var k := pull(w.P)
	return BOW_ZOOM * k if k > 0 else 0.0


## Clic izquierdo con el arco en la mano: empieza a tensar. true si el arco se encargó del clic.
static func bow_press(w) -> bool:
	var P = w.P
	if not bow_in_hand(P):
		return false
	if not can_act(w) or P.atk != null or P.atk_cd > 0:
		return true
	if int(P.inv.get("flechas", 0)) <= 0:
		w.msg("No tienes flechas: fabrícalas con madera y piedra")
		return true
	P.bow_t = 0.0
	P.draw_t = 3.0
	if P.grd:
		load("res://scripts/sim/duel.gd").end_guard(w)
	return true


## Soltar el clic: dispara si se tensó lo bastante. true si había un arco tenso (el clic no es un golpe).
static func bow_release(w, o = null, d = null) -> bool:
	var P = w.P
	if P.bow_t < 0:
		return false
	var t: float = P.bow_t
	P.bow_t = -1.0
	if t < MIN_DRAW or not bow_in_hand(P) or not can_act(w):
		return true
	if int(P.inv.get("flechas", 0)) <= 0:
		w.msg("No tienes flechas")
		return true
	P.inv["flechas"] = int(P.inv.flechas) - 1
	var pw := draw_power(t)
	var spd := lerpf(ARROW_SPD_MIN, ARROW_SPD_MAX, pw)
	var dmg: float = ARROW_DMG * (0.35 + 0.65 * pw) * P.lv_mul()
	_launch(w, "flechas", spd, dmg, 0.004 * (1.0 - pw), ITEM_THROW.flechas.stick, 0.0, o, d, "", true, pw)
	P.atk_cd = 0.25
	P.face = P.yaw
	P.face_t = 0.4
	if int(P.inv.flechas) == 0:
		w.msg("Te has quedado sin flechas")
	return true


## Tecla J: lanza el arma de la mano.
static func throw_weapon(w, o = null, d = null) -> bool:
	var P = w.P
	if not can_act(w) or P.atk != null or P.thr_t > 0:
		return false
	if P.hand != "arma" or P.eq.arma == null or not is_weapon(String(P.eq.arma)):
		w.msg("No tienes un arma en la mano para lanzar")
		return false
	var id := String(P.eq.arma)
	if id == "arco":
		w.msg("El arco no se lanza: mantén el clic para disparar flechas")
		return false
	var W: Dictionary = Ref.wpn(id)
	var T: Dictionary = THROW.get(String(W.t), THROW.espada)
	var cost := float(W.st) * 1.5
	if P.st < cost:
		w.msg("Te falta estamina")
		return false
	P.st -= cost
	P.eq.arma = null
	P.bow_t = -1.0
	if P.grd:
		load("res://scripts/sim/duel.gd").end_guard(w)
	var dmg: float = float(W.dmg) * float(T.mul) * P.lv_mul()
	_launch(w, id, float(T.spd), dmg, float(T.spread), float(T.stick), float(T.spin), o, d, String(W.get("el", "")), false, 1.0)
	_throw_pose(P)
	w.msg("Lanzas: " + item_label(id))
	return true


## Tecla U: lanza una arrojadiza del inventario (jabalina > hacha arrojadiza > cuchillo arrojadizo).
static func throw_item(w, o = null, d = null, which: String = "") -> bool:
	var P = w.P
	if not can_act(w) or P.atk != null or P.thr_t > 0:
		return false
	var k := which
	if k == "":
		for c in THROWABLES:
			if int(P.inv.get(c, 0)) > 0:
				k = c
				break
	if k == "" or int(P.inv.get(k, 0)) <= 0:
		w.msg("No tienes armas arrojadizas: fabrica jabalinas, hachas o cuchillos en la forja")
		return false
	if P.st < 6:
		w.msg("Te falta estamina")
		return false
	P.st -= 6
	P.inv[k] = int(P.inv[k]) - 1
	var T: Dictionary = ITEM_THROW[k]
	_launch(w, k, float(T.spd), float(T.dmg) * P.lv_mul(), float(T.spread), float(T.stick), float(T.spin), o, d, "", false, 1.0)
	_throw_pose(P)
	return true


static func _throw_pose(P) -> void:
	P.thr_t = THROW_ANIM
	P.face = P.yaw
	P.face_t = 0.45
	P.atk_cd = maxf(P.atk_cd, 0.35)


## Crea el vuelo del jugador local hacia el punto apuntado.
static func _launch(w, item: String, spd: float, dmg: float, spread: float, stick: float, spin: float, o, d,
		el: String, arrow: bool, pw: float) -> Dictionary:
	var P = w.P
	if o == null or d == null:
		var a := default_aim(P)
		o = a[0]
		d = a[1]
	var from := _launch_from(P, arrow)
	var target := aim_point(w, o, (d as Vector3).normalized(), from)
	var vel := launch_vel(from, target, spd)
	var id := _new_id(w)
	if spread > 0:
		var yaw_off := (h01(id, 1) - 0.5) * 2.0 * spread
		var up_off := (h01(id, 2) - 0.5) * 2.0 * spread
		vel = vel.rotated(Vector3.UP, yaw_off)
		var side := vel.cross(Vector3.UP).normalized()
		if side.length() > 0.5:
			vel = vel.rotated(side, up_off)
	var f := spawn(w, {"id": id, "item": item, "pos": from, "vel": vel, "dmg": dmg, "spin": spin, "stick": stick,
		"own": Coop.my_net_id(w), "el": el, "arrow": arrow, "pw": pw})
	w.fx({"k": "prj_shot", "p": from, "item": item, "arrow": arrow})
	return f


## Añade un vuelo (local o llegado por la red) y lo anuncia si es nuestro.
static func spawn(w, q: Dictionary, announce: bool = true) -> Dictionary:
	var vel: Vector3 = q.vel
	var f := {"id": String(q.id), "item": String(q.item), "pos": q.pos, "vel": vel, "t": 0.0, "ang": 0.0,
		"spin": float(q.get("spin", 0.0)), "dmg": float(q.get("dmg", 10.0)), "spd0": maxf(vel.length(), 0.1),
		"stick": float(q.get("stick", 0.5)), "own": String(q.get("own", "host")), "el": String(q.get("el", "")),
		"arrow": bool(q.get("arrow", false)), "pw": float(q.get("pw", 1.0)), "ent": String(q.get("ent", "")),
		"from": q.pos}
	flights(w).append(f)
	if announce:
		_send(w, {"t": "prj", "a": "s", "i": f.id, "k": f.item, "o": Protocol.r3(f.pos), "v": Protocol.r3(f.vel),
			"d": snappedf(f.dmg, 0.01), "sp": f.spin, "st": f.stick, "ow": f.own, "e": f.el, "ar": 1 if f.arrow else 0,
			"pw": snappedf(f.pw, 0.01)})
	return f


# ======================================================================= tick
static func tick(w, dt: float) -> void:
	var S := st(w)
	var P = w.P
	P.thr_t = maxf(0.0, P.thr_t - dt)
	if P.bow_t >= 0:
		if not bow_in_hand(P) or not can_act(w) or P.atk != null or bool(w.input.get("guard", false)):
			P.bow_t = -1.0
		else:
			P.bow_t += dt
			P.face = P.yaw
			P.face_t = maxf(P.face_t, 0.15)
			P.draw_t = maxf(P.draw_t, 1.0)
	for f in (S.fly as Array).duplicate():
		_step(w, S, f, dt)
	_update_drops(w, S, dt)
	if Coop.auth(w):
		_npc_throwers(w, S, dt)
		_enemy_arrows(w, S)
		_archer_loot(w, S)


static func _end(S: Dictionary, f: Dictionary) -> void:
	(S.fly as Array).erase(f)


static func _step(w, S: Dictionary, f: Dictionary, dt: float) -> void:
	var a: Vector3 = f.pos
	f.t = float(f.t) + dt
	f.vel = (f.vel as Vector3) + Vector3(0, -G * dt, 0)
	var b: Vector3 = a + (f.vel as Vector3) * dt
	f.pos = b
	f.ang = float(f.ang) + float(f.spin) * dt
	if f.own != "npc":
		var hit := _hit_ent(w, a, b)
		if not hit.is_empty():
			_on_hit_ent(w, S, f, hit)
			return
	else:
		for q in w.plist():
			if not q.alive:
				continue
			var p = _seg_capsule(a, b, q.pos, 0.45, 1.85)
			if p != null:
				if Coop.auth(w):
					var v: Vector3 = f.vel
					var hl := maxf(0.01, Vector2(v.x, v.z).length())
					_combat().hit_player_ranged(w, q, float(f.dmg), v.x / hl * 0.5, v.z / hl * 0.5)
				w.fx({"k": "burst", "p": p, "c": "#c8a878"})
				_end(S, f)
				if Coop.auth(w): # cae a los pies de quien recibió el golpe
					var back: Vector3 = (f.vel as Vector3).normalized() * 0.6
					_land(w, S, f, Vector3(p.x - back.x, Terrain.ground(p.x - back.x, p.z - back.z), p.z - back.z), true)
				return
	var g: float = w.ground_at(b.x, b.z, a.y + 0.5)
	if b.y <= g:
		_end(S, f)
		_land(w, S, f, Vector3(b.x, g, b.z), false)
		return
	if w.cols.blocked(b.x, b.z, 0.05) and b.y < g + 3.3:
		_end(S, f)
		_land(w, S, f, Vector3(a.x, w.ground_at(a.x, a.z, a.y + 0.5), a.z), true)
		return
	if float(f.t) > 12.0 or b.y < -60.0:
		_end(S, f)
		_land(w, S, f, Vector3(b.x, Terrain.ground(b.x, b.z), b.z), true)


## Punto donde el segmento a→b entra en la cápsula vertical de radio r sobre `base` (alto h), o null.
static func _seg_capsule(a: Vector3, b: Vector3, base: Vector3, r: float, h: float):
	var d2 := Vector2(b.x - a.x, b.z - a.z)
	var c2 := Vector2(base.x - a.x, base.z - a.z)
	var l2 := d2.length_squared()
	var s := clampf(c2.dot(d2) / l2, 0.0, 1.0) if l2 > 1e-8 else 0.0
	var p := a.lerp(b, s)
	if Vector2(p.x - base.x, p.z - base.z).length() > r:
		return null
	if p.y < base.y - 0.1 or p.y > base.y + h:
		return null
	return p


## Primera criatura que cruza el segmento: {o, p} o {}.
static func _hit_ent(w, a: Vector3, b: Vector3) -> Dictionary:
	var best := {}
	var bd := INF
	for o in w.ents:
		if o.dead or o.gone or o.tame or o.get("ridden", false) or o.get("folk", false) or String(o.get("cap", "")) != "":
			continue
		var p = _seg_capsule(a, b, o.pos, float(o.r) * 0.75 + 0.08, float(o.cy) * 2.0)
		if p == null:
			continue
		var dd := a.distance_squared_to(p)
		if dd < bd:
			bd = dd
			best = {"o": o, "p": p}
	return best


static func humanoid(o: Dictionary) -> bool:
	return _npc_ai().is_humanoid(String(o.kind)) or Ref.mob(String(o.kind)).has("human")


## Sin alerta (npc_ai.gd percepción: o.aws < 2 y sin furia). Gancho por si mobs.gd define o.aware /
## o.awareness: se usan si existen.
static func unaware(o: Dictionary) -> bool:
	if o.has("aware"):
		return not bool(o.aware)
	if o.has("awareness"):
		return float(o.awareness) < 1.0
	var N = _npc_ai()
	if N.has_method("drives") and N.has_method("unaware"):
		return N.drives(o) and N.unaware(o)
	return false


static func is_headshot(o: Dictionary, p: Vector3) -> bool:
	var sc := float(o.get("sc", 1.0))
	if sc <= 0:
		sc = 1.0
	return humanoid(o) and p.y > o.pos.y + float(o.cy) * 2.0 - HEAD_H * sc


static func _on_hit_ent(w, S: Dictionary, f: Dictionary, hit: Dictionary) -> void:
	var o: Dictionary = hit.o
	var p: Vector3 = hit.p
	var v: Vector3 = f.vel
	var sf := clampf(v.length() / float(f.spd0), 0.6, 1.15)
	var dmg := float(f.dmg) * sf
	var head := is_headshot(o, p)
	var sneak := unaware(o)
	var c := Vector3(o.pos.x, o.pos.y + float(o.cy), o.pos.z)
	if head:
		dmg *= HEAD_MULT
		w.fx({"k": "floater", "p": c + Vector3(0, 0.9, 0), "n": "¡En la cabeza!", "e": ""})
	if sneak:
		dmg *= SNEAK_MULT
		w.fx({"k": "floater", "p": c + Vector3(0, 0.6, 0), "n": "¡Disparo furtivo!", "e": ""})
	var hl := maxf(0.01, Vector2(v.x, v.z).length())
	var push := 2.5 if f.arrow else 4.0
	S.last_hit = {"o": String(o.id), "head": head, "sneak": sneak, "dmg": dmg, "item": f.item}
	var source = w.get_meta("damage_source", "")
	w.set_meta("damage_source", String(f.get("own", "npc")))
	_combat().hurt(w, o, dmg, String(f.el), v.x / hl * push, v.z / hl * push)
	if source == "":
		w.remove_meta("damage_source")
	else:
		w.set_meta("damage_source", source)
	w.fx({"k": "burst", "p": p, "c": "#d8c8a8"})
	_end(S, f)
	if not Coop.auth(w):
		return # el anfitrión decide dónde queda (mensaje a=d)
	var stick := h01(String(f.id), 7) < float(f.stick)
	if f.arrow and h01(String(f.id), 8) >= ARROW_KEEP_BODY:
		w.fx({"k": "burst", "p": p, "c": "#8a6a4a"}) # astillas: se pierde
		return
	var gone: bool = o.dead or o.gone or float(o.hp) <= 0
	if stick and not gone:
		var rot := float(o.get("rot_y", 0.0))
		var lp: Vector3 = (p - o.pos).rotated(Vector3.UP, -rot)
		add_drop(w, {"id": f.id, "item": f.item, "pos": p, "ang": atan2(v.x, v.z) - rot, "tilt": atan2(-v.y, hl),
			"mode": "ent", "ent": String(o.id), "lp": lp, "own": f.own})
	else:
		var q := Vector3(p.x - v.x / hl * 0.5, 0, p.z - v.z / hl * 0.5)
		_land(w, S, f, Vector3(q.x, Terrain.ground(q.x, q.z), q.z), true)


## Dónde queda un vuelo que tocó el suelo (o una pared, `flat`): clavado o tumbado. Solo el anfitrión.
static func _land(w, _S: Dictionary, f: Dictionary, p: Vector3, flat: bool) -> void:
	load("res://scripts/audio/sfx.gd").play(w, "thunk" if (bool(f.arrow) or not flat) else "clatter", p + Vector3(0, 0.2, 0), {"pitch": 1.4 if bool(f.arrow) else 1.0}) # scripts/audio/sfx.gd
	if not Coop.auth(w):
		return
	var v: Vector3 = f.vel
	var hl := maxf(0.01, Vector2(v.x, v.z).length())
	var tilt := atan2(-v.y, hl)
	var r := h01(String(f.id), 7)
	if f.arrow and h01(String(f.id), 9) >= ARROW_KEEP_GROUND:
		w.fx({"k": "burst", "p": p, "c": "#8a6a4a"})
		return
	var stick := not flat and r < float(f.stick) and (tilt > 0.2 if float(f.spin) == 0.0 else true)
	add_drop(w, {"id": f.id, "item": f.item, "pos": Vector3(p.x, p.y, p.z), "ang": atan2(v.x, v.z),
		"tilt": clampf(tilt, 0.35, 1.45) if stick else 0.0, "mode": "ground" if stick else "flat", "own": f.own})
	w.fx({"k": "burst", "p": p + Vector3(0, 0.1, 0), "c": "#8a7a5a"})


static func add_drop(w, q: Dictionary, announce: bool = true) -> Dictionary:
	var d := {"id": String(q.id), "item": String(q.item), "n": int(q.get("n", 1)), "pos": q.pos,
		"ang": float(q.get("ang", 0.0)), "tilt": float(q.get("tilt", 0.0)), "mode": String(q.get("mode", "flat")),
		"ent": String(q.get("ent", "")), "lp": q.get("lp", Vector3.ZERO), "own": String(q.get("own", "host")), "t": 0.0}
	for e in drops(w):
		if e.id == d.id:
			return e
	drops(w).append(d)
	if announce and Coop.auth(w):
		_send(w, {"t": "prj", "a": "d", "i": d.id, "k": d.item, "n": d.n, "p": Protocol.r3(d.pos), "g": snappedf(d.ang, 0.001),
			"l": snappedf(d.tilt, 0.001), "m": d.mode, "e": d.ent, "lp": Protocol.r3(d.lp), "ow": d.own})
	return d


static func _update_drops(w, _S: Dictionary, dt: float) -> void:
	var L := drops(w)
	for d in L.duplicate():
		d.t = float(d.t) + dt
		if d.mode == "ent":
			var o = w.find_ent(String(d.ent))
			if o == null or o.dead or o.gone:
				d.mode = "flat"
				d.tilt = 0.0
				var p: Vector3 = d.pos
				d.pos = Vector3(p.x, Terrain.ground(p.x, p.z), p.z)
			else:
				d.pos = o.pos + (d.lp as Vector3).rotated(Vector3.UP, float(o.get("rot_y", 0.0)))
		if not is_weapon(String(d.item)) and float(d.t) > DROP_LIFE and Coop.auth(w):
			L.erase(d)
			_send(w, {"t": "prj", "a": "p", "i": d.id})


# ======================================================================= recoger
## Lo recogible más cercano (no lo que sigue clavado en una criatura viva).
static func near_drop(w):
	var P = w.P
	var best = null
	var bd := PICK_R
	for d in drops(w):
		if d.mode == "ent":
			continue
		var p: Vector3 = d.pos
		var dd := JS.hypot(p.x - P.pos.x, p.z - P.pos.z)
		if dd < bd and absf(p.y - P.pos.y) < 2.5:
			bd = dd
			best = d
	return best


static func prompt(w) -> String:
	if w == null or w.P.dead > 0 or w.bm.on:
		return ""
	var d = near_drop(w)
	if d == null:
		return ""
	if d.item == "flechas":
		var n := _arrows_near(w).size()
		return "[E] Recoger %d flecha%s" % [n, "s" if n != 1 else ""]
	return "[E] Recoger: " + item_label(String(d.item))


static func _arrows_near(w) -> Array:
	var P = w.P
	var out: Array = []
	for d in drops(w):
		var p: Vector3 = d.pos
		if d.item == "flechas" and d.mode != "ent" and JS.hypot(p.x - P.pos.x, p.z - P.pos.z) < PICK_R + 0.6 and absf(p.y - P.pos.y) < 2.5:
			out.append(d)
	return out


## E junto a algo caído: true si recogió algo (world.interact no sigue).
static func try_pickup(w) -> bool:
	var P = w.P
	if not w.playing or w.ui_open or P.dead > 0:
		return false
	var d = near_drop(w)
	if d == null:
		return false
	var take: Array = _arrows_near(w) if d.item == "flechas" else [d]
	var n := 0
	for e in take:
		drops(w).erase(e)
		n += int(e.n)
		_send(w, {"t": "prj", "a": "p", "i": e.id})
	give(w, String(d.item), n)
	P.cast_t = 0.2
	return true


## Lo recogido: un arma vuelve a la mano vacía, lo demás a la mochila.
static func give(w, item: String, n: int) -> void:
	var P = w.P
	if is_weapon(item) and P.eq.arma == null and n == 1:
		P.eq.arma = item
		P.hand = "arma"
		w.msg("Recuperas: %s (en la mano)" % item_label(item))
		return
	P.inv[item] = int(P.inv.get(item, 0)) + n
	if n > 1:
		w.msg("+%d %s" % [n, item_label(item)])
	else:
		w.msg("Recoges: " + item_label(item))


## Inventario para guardar: con las armas propias que siguen en el aire o en el suelo (no se pierden al salir).
static func inv_for_save(w) -> Dictionary:
	var inv: Dictionary = w.P.inv.duplicate()
	if not w.has_meta("prj"):
		return inv
	var me := Coop.my_net_id(w)
	var S := st(w)
	for L in [S.fly, S.drops]:
		for e in L:
			if e.own == me and is_weapon(String(e.item)):
				inv[e.item] = int(inv.get(e.item, 0)) + 1
	return inv


# ======================================================================= enemigos
static func is_thrower(o: Dictionary) -> bool:
	var N = _npc_ai()
	return N.drives(o) and THROWER_ROLES.has(N.role(String(o.kind))) and h01(String(o.id), 4711) < THROWER_P


static func _npc_throwers(w, S: Dictionary, dt: float) -> void:
	if w.P.adm.noai:
		return
	S.nt = float(S.nt) - dt
	if S.nt > 0:
		return
	S.nt = NPC_T
	for o in w.ents:
		if o.dead or o.gone or o.tame or o.get("folk", false) or String(o.get("cap", "")) != "":
			continue
		if not is_thrower(o):
			continue
		if not o.has("jav"):
			o.jav = JAV_N
			o.jav_cd = 0.0
		o.jav_cd = float(o.jav_cd) - NPC_T
		if int(o.jav) <= 0 or float(o.jav_cd) > 0 or float(o.angry) <= 0:
			continue
		var tgt = null
		var td := JAV_MAX
		for q in w.plist():
			if not q.alive:
				continue
			var d := JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
			if d >= JAV_MIN and d < td:
				td = d
				tgt = q
		if tgt == null:
			continue
		S.roll = int(S.roll) + 1
		if h01(String(o.id), int(S.roll)) >= JAV_P:
			continue
		npc_throw(w, o, tgt.pos + Vector3(0, 1.1, 0))


## Un enemigo lanza una jabalina a `target` (anfitrión).
static func npc_throw(w, o: Dictionary, target: Vector3) -> Dictionary:
	var sc := float(o.get("sc", 1.0))
	var dir := Vector3(target.x - o.pos.x, 0, target.z - o.pos.z).normalized()
	var from: Vector3 = o.pos + Vector3(0, 1.5 * (sc if sc > 0 else 1.0), 0) + dir * 0.4
	o.face = atan2(dir.x, dir.z)
	o.sw = 1.0
	o.jav = int(o.get("jav", JAV_N)) - 1
	o.jav_cd = JAV_CD
	var vel := launch_vel(from, target, JAV_SPD)
	var dmg := float(Ref.mob(String(o.kind)).get("dmg", 10)) * 1.5
	return spawn(w, {"id": _new_id(w), "item": "jabalina", "pos": from, "vel": vel, "dmg": dmg, "spin": 0.0, "stick": 0.9,
		"own": "npc", "ent": String(o.id)})


## Flechas de los arqueros (camps.gd) que acaban en el suelo: a veces quedan clavadas y se recogen.
static func _enemy_arrows(w, S: Dictionary) -> void:
	var cur: Array = load("res://scripts/sim/camps.gd").arrows(w)
	for e in S.arw:
		var ar: Dictionary = e[0]
		if cur.has(ar):
			continue
		var p: Vector3 = ar.pos
		var g := Terrain.ground(p.x, p.z)
		if p.y - g > 1.5:
			continue
		var near_player := false
		for q in w.plist():
			if Vector3(q.pos.x, q.pos.y + 1.1, q.pos.z).distance_to(p) < 1.6:
				near_player = true
		if near_player:
			continue
		S.roll = int(S.roll) + 1
		if h01("arw", int(S.roll)) >= ENEMY_ARROW_KEEP:
			continue
		var v: Vector3 = ar.vel
		var hl := maxf(0.01, Vector2(v.x, v.z).length())
		add_drop(w, {"id": _new_id(w), "item": "flechas", "pos": Vector3(p.x, g, p.z), "ang": atan2(v.x, v.z),
			"tilt": clampf(atan2(-v.y, hl), 0.35, 1.3), "mode": "ground", "own": "npc"})
	var nxt: Array = []
	for ar in cur:
		nxt.append([ar])
	S.arw = nxt


## Arqueros muertos: flechas y, a veces, su arco.
static func _archer_loot(w, S: Dictionary) -> void:
	var N = _npc_ai()
	var kills: Dictionary = w.stats.kills
	var seen := {}
	for o in w.ents:
		if not o.dead and not o.gone and not o.tame and N.drives(o) and N.role(String(o.kind)) == "arq":
			seen[o.id] = true
			S.arq[o.id] = {"k": String(o.kind), "p": o.pos}
	for id in (S.arq as Dictionary).keys():
		if seen.has(id):
			continue
		var a: Dictionary = S.arq[id]
		S.arq.erase(id)
		var k: String = a.k
		if int(kills.get(k, 0)) > int(S.kc.get(k, 0)):
			S.kc[k] = int(S.kc.get(k, 0)) + 1
			var p: Vector3 = a.p
			var n := ARCHER_ARROWS[0] + int(h01(String(id), 3) * (ARCHER_ARROWS[1] - ARCHER_ARROWS[0] + 1))
			_combat().drop_loot(w, "flechas", n, p + Vector3(0.6, 1.0, -0.4))
			if h01(String(id), 4) < ARCHER_BOW_P:
				_combat().drop_loot(w, "arco", 1, p + Vector3(-0.6, 1.0, 0.4))
	for k in kills:
		S.kc[k] = int(kills[k])


# ======================================================================= red
static func _send(w, m: Dictionary) -> void:
	var cn = Coop.of(w)
	if cn != null and cn.role() != "solo":
		cn.send(Protocol.prj(m))


## coop.gd _on_msg "prj" (H: somos el anfitrión; reenvía a los demás).
static func on_net(w, m: Dictionary, from: String, H: bool) -> void:
	var a := String(m.get("a", ""))
	var id := String(m.get("i", ""))
	if id == "":
		return
	match a:
		"s":
			var item := String(m.get("k", ""))
			if not (Ref.t("ITEMS") as Dictionary).has(item):
				return
			for f in flights(w):
				if f.id == id:
					return
			spawn(w, {"id": id, "item": item, "pos": Protocol.v3(m.get("o")), "vel": Protocol.v3(m.get("v")),
				"dmg": clampf(Protocol.num(m.get("d"), 10.0), 0.0, 2000.0), "spin": Protocol.num(m.get("sp")),
				"stick": Protocol.num(m.get("st"), 0.5), "own": from if H else String(m.get("ow", from)), "el": String(m.get("e", "")),
				"arrow": Protocol.truthy(m.get("ar")), "pw": Protocol.num(m.get("pw"), 1.0)}, false)
		"d":
			if H:
				return # solo el anfitrión decide dónde queda
			for f in flights(w).duplicate():
				if f.id == id:
					flights(w).erase(f)
			add_drop(w, {"id": id, "item": String(m.get("k", "")), "n": maxi(1, Protocol.ival(m.get("n"), 1)), "pos": Protocol.v3(m.get("p")),
				"ang": Protocol.num(m.get("g")), "tilt": Protocol.num(m.get("l")), "mode": String(m.get("m", "flat")),
				"ent": String(m.get("e", "")), "lp": Protocol.v3(m.get("lp")), "own": String(m.get("ow", ""))}, false)
		"p":
			for d in drops(w).duplicate():
				if d.id == id:
					drops(w).erase(d)
		_:
			return
	if H:
		var cn = Coop.of(w)
		if cn != null:
			cn.bcast(m, from)
