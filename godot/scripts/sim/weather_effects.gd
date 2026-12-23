## Lo que el clima le hace a jugadores, criaturas y al mundo (weather.gd decide el tiempo; esto aplica sus
## efectos). Solo en la partida de verdad (meta "wx_hazards", main.gd): las pruebas y el mundo sin ventana no
## lo sufren. A las criaturas y al mundo solo los toca el anfitrión (Coop.auth); el jugador local, cada uno.
##
##   frío (< 0 °C)       pierdes vida poco a poco lejos de un fuego; muy frío en ventisca te congela (lento)
##   nieve en el suelo   andas más despacio cuanto más alta está
##   ventisca            lentos jugador y criaturas; a veces se congelan del todo un rato
##   calor extremo       la sed sube mucho más rápido
##   tormenta de arena   lentos, y la arena raspa (algo de daño)
##   granizo             golpea a todo lo que está a cielo abierto
##   lluvia fuerte       barro: algo más lentos
##   viento fuerte       te empuja en la dirección en que sopla
##   rayo                daña a quien pille cerca, parte el árbol más alto de la zona, lo incendia y rompe las
##                       piezas de madera de las construcciones
##   tornado             arrastra y levanta a criaturas, arranca árboles y destroza las construcciones de madera
##   hielo grueso        se anda por encima (weather.gd / collision.gd)
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const TICK := 0.5 # los efectos de vida y estado se aplican cada medio segundo
const MOB_R := 140.0 # criaturas afectadas: las que están alrededor del jugador
const WOOD := ["suelo", "pared", "rampa"] # piezas de madera (building PIECES): las rompen rayos y tornados
const TREE_PULL := 12.0 # un rayo busca el árbol más cercano en este radio (los rayos caen en lo alto)


static func _sim(w) -> bool:
	return w.has_meta("wx_hazards")


static func _auth(w) -> bool:
	return load("res://scripts/net/coop.gd").auth(w)


static func _player_ok(w) -> bool:
	return w.playing and w.P.dead <= 0 and not w.P.fly


static func _ps():
	return load("res://scripts/sim/player_sim.gd")


static func _mob_ok(o: Dictionary) -> bool:
	return not (o.dead or o.gone or o.boss or o.tame or o.get("folk", false))


## Daño del clima a una criatura (como el fuego del suelo: wildlife.gd nat_hurt).
static func hurt_mob(w, o: Dictionary, d: float, kx: float = 0.0, kz: float = 0.0) -> void:
	load("res://scripts/sim/wildlife.gd").nat_hurt(w, o, d, kx, kz)


## Cada frame, desde weather.gd update().
static func tick(w, wx: Dictionary, o: Dictionary, dt: float) -> void:
	if not _sim(w):
		return
	var P = w.P
	# bajo tierra (mazmorras) no hay clima: se mira cada medio segundo
	if float(wx.get("fx_t", 0.0)) <= dt:
		var Dg = load("res://scripts/world/dungeons.gd")
		var D: Dictionary = Dg.at(w, P.pos) if w.generated else {}
		w.set_meta("wx_under", not D.is_empty() and Dg.inside(D, P.pos))
	if bool(w.get_meta("wx_under", false)):
		P.set_meta("wx_spd", 1.0)
		return
	# ---- velocidad del jugador (player_state.gd spd_mul lee la meta) ----
	var spd := 1.0
	spd *= 1.0 - 0.3 * float(o.blizzard)
	spd *= 1.0 - 0.25 * float(o.sand)
	spd *= 1.0 - 0.22 * float(o.get("snow_ground", 0.0)) # nieve profunda
	spd *= 1.0 - 0.08 * clampf(float(o.wet) * float(o.rain_k), 0.0, 1.0) # barro
	if float(wx.get("frz_t", 0.0)) > 0.0:
		wx.frz_t = float(wx.frz_t) - dt
		spd *= 0.35 # congelado
	P.set_meta("wx_spd", spd)
	# ---- viento fuerte: empuja ----
	var wind: float = o.wind
	if wind > 0.55 and _player_ok(w) and not P.swim:
		var wd: Vector2 = o.wind_dir
		var f := (wind - 0.55) * 7.0 * dt
		P.vel.x += wd.x * f
		P.vel.z += wd.y * f
	wx.fx_t = float(wx.get("fx_t", 0.0)) - dt
	if float(wx.fx_t) > 0.0:
		return
	wx.fx_t = TICK
	_player_tick(w, wx, o)
	if _auth(w):
		_mobs_tick(w, wx, o)


static func _player_tick(w, wx: Dictionary, o: Dictionary) -> void:
	if not _player_ok(w):
		return
	var P = w.P
	var tc: float = o.temp
	var warm: bool = w.near_fire(P.pos.x, P.pos.z, 7.0)
	# frío: bajo 0 °C, lejos del fuego, pierdes vida (más cuanto más frío)
	if tc < -2.0 and not warm:
		var d := clampf(-tc / 12.0, 0.15, 1.5) * 0.5 * (1.0 + float(o.blizzard))
		if P.eq.armadura != null:
			d *= 0.4 # abrigado: la armadura protege del frío
		hurt_player(w, d)
		_warn(w, wx, "cold", "Tienes frío: busca un fuego o abrígate")
		# ventisca muy fría: te congelas un momento
		if float(o.blizzard) > 0.5 and tc < -6.0 and float(wx.get("frz_t", 0.0)) <= 0.0 and randf() < 0.06:
			wx.frz_t = 2.5
			w.msg("¡Te estás congelando!")
	# calor extremo: la sed se dispara (fuera del agua)
	if float(o.heat) > 0.3 and not P.swim:
		var hk: float = o.heat
		P.water = maxf(0.0, P.water - hk * 1.4) # sudas: bebes mucho más
		P.st = maxf(0.0, P.st - hk * 4.0) # fatiga: te cansas antes
		# golpe de calor: quita vida, mucho más si estás deshidratado
		hurt_player(w, hk * (0.35 + (1.6 if P.water < 25.0 else 0.0)))
		_warn(w, wx, "heat", "Golpe de calor: pierdes vida por fatiga, bebe agua o métete en el agua")
	# tormenta de arena: raspa
	if float(o.sand) > 0.4:
		hurt_player(w, 0.6 * float(o.sand))
		_warn(w, wx, "sand", "La arena te golpea: busca refugio")
	# granizo: pedradas
	if float(o.hail) > 0.4 and randf() < 0.5:
		hurt_player(w, 1.5 * float(o.hail))
		_warn(w, wx, "hail", "¡Graniza! Ponte a cubierto")


## Aviso en pantalla, como mucho una vez cada 40 s por tipo.
static func _warn(w, wx: Dictionary, k: String, text: String) -> void:
	if not wx.has("warn"):
		wx.warn = {}
	var now: float = w.T
	if now - float(wx.warn.get(k, -999.0)) > 40.0:
		wx.warn[k] = now
		w.msg(text)


static func _mobs_tick(w, wx: Dictionary, o: Dictionary) -> void:
	var p: Vector3 = w.P.pos
	var bz: float = o.blizzard
	var sand: float = o.sand
	var hail: float = o.hail
	var deep: float = o.get("snow_ground", 0.0)
	var tc: float = o.temp
	var heat: float = o.get("heat", 0.0)
	if bz < 0.3 and sand < 0.3 and hail < 0.4 and deep < 0.5 and tc > -4.0 and heat < 0.3:
		return
	for e in w.ents:
		if not _mob_ok(e) or absf(e.pos.x - p.x) > MOB_R or absf(e.pos.z - p.z) > MOB_R:
			continue
		# ventisca, arena y nieve profunda: más lentas (o.slow reduce su paso en mobs.gd)
		if bz > 0.3 or sand > 0.3 or deep > 0.5:
			e.slow = maxf(float(e.slow), TICK + 0.1)
		# mucho frío en la ventisca: alguna se queda congelada unos segundos
		if (bz > 0.5 or tc < -8.0) and randf() < 0.08:
			e.slow = 4.0
			e.flash = 0.5
			w.fx({"k": "burst", "p": e.pos + Vector3(0, 1, 0), "c": "#bfe8ff"}) # escarcha
		if tc < -4.0 and randf() < 0.3: # el frío también las va desgastando
			hurt_mob(w, e, 0.6)
		# calor extremo: agotadas (lentas) y, las que no son del desierto, pierden vida
		if heat > 0.3:
			e.slow = maxf(float(e.slow), TICK + 0.1)
			if randf() < 0.4 and not String(e.kind) in ["escorpion", "gusano", "lagarto"]:
				hurt_mob(w, e, 0.8 * heat)
		if sand > 0.4 and randf() < 0.5:
			hurt_mob(w, e, 1.0)
		if hail > 0.4 and randf() < 0.5:
			hurt_mob(w, e, 2.0 * hail)


# ---------------- rayos ----------------
## Los rayos buscan lo alto: si cerca del punto hay un árbol, cae en él.
static func strike_target(w, x: float, z: float) -> Vector2:
	# una criatura a cielo abierto cerca atrae el rayo (es lo más alto del prado)
	for e in w.ents:
		if _mob_ok(e) and JS.hypot(e.pos.x - x, e.pos.z - z) < 10.0:
			return Vector2(e.pos.x, e.pos.z)
	# las construcciones también atraen el rayo (lo alto y lo metálico)
	var Pc: Dictionary = load("res://scripts/sim/building.gd").pieces(w)
	var bp = null
	var bdd := 15.0
	for id in Pc:
		var c = Pc[id].c
		var dd := JS.hypot(float(c.x) - x, float(c.z) - z)
		if dd < bdd:
			bdd = dd
			bp = Vector2(float(c.x), float(c.z))
	if bp != null:
		return bp
	var best := -1
	var bd := TREE_PULL
	for i in w.trees.size():
		var t: Dictionary = w.trees[i]
		if t.get("removed", false):
			continue
		var d := JS.hypot(float(t.x) - x, float(t.z) - z)
		if d < bd:
			bd = d
			best = i
	if best < 0:
		return Vector2(x, z)
	return Vector2(float(w.trees[best].x), float(w.trees[best].z))


## Donde cae el rayo: daño a criaturas cerca, árbol partido y ardiendo, madera de las construcciones rota.
static func strike(w, at: Vector3, raining: float) -> void:
	if not _sim(w) or not _auth(w):
		return
	for e in w.ents.duplicate():
		if not _mob_ok(e):
			continue
		var d := JS.hypot(e.pos.x - at.x, e.pos.z - at.z)
		if d < 7.0:
			var k := 1.0 - d / 7.0
			hurt_mob(w, e, 30.0 + 70.0 * k,(e.pos.x - at.x) / maxf(d, 0.5) * 8.0, (e.pos.z - at.z) / maxf(d, 0.5) * 8.0)
			e.slow = maxf(float(e.slow), 2.0) # aturdida
	w.fx({"k": "burst", "p": at + Vector3(0, 0.5, 0), "c": "#e8f4ff"}) # chispazo donde cae
	if JS.hypot(w.P.pos.x - at.x, w.P.pos.z - at.z) < 45.0:
		w.fx({"k": "shake", "a": 0.25})
	var Ia = load("res://scripts/sim/interact.gd")
	for i in w.trees.size():
		var t: Dictionary = w.trees[i]
		if not t.get("removed", false) and JS.hypot(float(t.x) - at.x, float(t.z) - at.z) < 2.5:
			Ia.deplete(w, "tree", i)
			w.fx({"k": "shake", "a": 0.15})
			if raining < 0.85: # con diluvio el fuego no prende
				load("res://scripts/sim/dragon_fire.gd").add_patch(w, at.x, at.z)
			break
	_break_wood(w, at, 6.0) # la madera salta en astillas alrededor
	_break_wood(w, at, 3.5, true) # donde cae, ni la piedra aguanta


## Rompe las piezas de madera de las construcciones en un radio.
static func _break_wood(w, at: Vector3, r: float, any := false) -> int:
	var B = load("res://scripts/sim/building.gd")
	var P_: Dictionary = B.pieces(w)
	var gone := []
	for id in P_:
		var q: Dictionary = P_[id]
		if (any or WOOD.has(String(q.type))) and JS.hypot(float(q.c.x) - at.x, float(q.c.z) - at.z) < r:
			gone.append(id)
	for id in gone:
		B.remove_piece(w, id)
	if not gone.is_empty():
		w.msg("El clima ha destrozado parte de tu construcción")
	return gone.size()


# ---------------- tornado ----------------
static func tornado_tick(w, tor: Dictionary, dt: float) -> void:
	if not _sim(w) or not _auth(w):
		return
	var a: float = tor.a
	if a < 0.3:
		return
	var at := Vector3(float(tor.x), 0, float(tor.z))
	# criaturas: espiral hacia dentro, las del centro vuelan y se hacen daño
	for e in w.ents:
		if not _mob_ok(e):
			continue
		var dx: float = at.x - e.pos.x
		var dz: float = at.z - e.pos.z
		var d := maxf(0.5, sqrt(dx * dx + dz * dz))
		if d > 30.0:
			continue
		var k := (1.0 - d / 30.0) * a
		var ix := dx / d
		var iz := dz / d
		e.kx += (ix * 14.0 - iz * 20.0) * k * dt
		e.kz += (iz * 14.0 + ix * 20.0) * k * dt
		if d < 8.0:
			e.vy = maxf(float(e.vy), 10.0 * k)
	tor.brk = float(tor.get("brk", 0.0)) - dt
	if float(tor.brk) > 0.0:
		return
	tor.brk = 0.5
	for e in w.ents.duplicate():
		if _mob_ok(e) and JS.hypot(e.pos.x - at.x, e.pos.z - at.z) < 8.0:
			hurt_mob(w, e, 8.0)
	# arranca árboles y destroza la madera por donde pasa
	var Ia = load("res://scripts/sim/interact.gd")
	for i in w.trees.size():
		var t: Dictionary = w.trees[i]
		if not t.get("removed", false) and JS.hypot(float(t.x) - at.x, float(t.z) - at.z) < 9.0:
			Ia.deplete(w, "tree", i)
	_break_wood(w, at, 9.0)
	_break_wood(w, at, 5.0, true) # en el centro del embudo se lo lleva todo


## Multiplicador de daño por elemento según el tiempo (combat/spells): bajo la lluvia el fuego quema menos y el
## rayo pega más; con frío el hielo pega más; con calor, el fuego.
static func elem_mul(w, e: String) -> float:
	if not _sim(w) or not w.has_meta("wx_out") or bool(w.get_meta("wx_under", false)):
		return 1.0
	var o: Dictionary = w.get_meta("wx_out")
	var wet := clampf(float(o.get("wet", 0.0)) * float(o.get("rain_k", 1.0)), 0.0, 1.0)
	match e:
		"fuego":
			return (1.0 - 0.35 * wet) * (1.0 + 0.2 * float(o.get("heat", 0.0)))
		"rayo":
			return 1.0 + 0.3 * wet
		"hielo":
			return 1.0 + 0.25 * clampf(-float(o.get("temp", 10.0)) / 10.0, 0.0, 1.0)
	return 1.0


## Daño del clima al jugador: directo (sin bloqueo, sin sacudir la pantalla), respetando el modo dios y los
## mercados (zona segura).
static func hurt_player(w, d: float) -> void:
	var P = w.P
	if P.adm.god and w.has_meta("wx_hazards") and w.T - float(w.get_meta("wx_god_t", -999.0)) > 60.0:
		w.set_meta("wx_god_t", w.T) # si no, parece que el clima no hace nada
		w.msg("Modo dios activo: el clima no te quita vida (pon «Invulnerable: no» en la consola para notarlo)")
	if P.adm.god or P.dead > 0 or load("res://scripts/sim/civs.gd").in_safe(w, P.pos.x, P.pos.z):
		return
	P.hp = maxf(0.0, P.hp - d)
	if P.hp <= 0.0:
		_ps().die(w)
