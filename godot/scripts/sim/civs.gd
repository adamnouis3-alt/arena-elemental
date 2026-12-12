## Territorios de las razas, mercados neutrales y comercio con monedas de oro (versión de navegador:
## site/mundo.html «territorios de las razas y mercados neutrales» y «comercio»; no están en la referencia original).
##
## generate(w): después de worldgen.gd (y antes de landmarks.gd), con su PROPIO generador
##   JS.mulberry(31337), como el navegador (rr), así que no gasta ni un número de w.rnd. Busca el sitio de los
##   cuatro territorios (orcos en el desierto, elfos en el bosque, elfos oscuros lejos y en la nieve, enanos en
##   alto) y de los dos mercados, lejos de ruinas, guaridas, aldea, campamentos goblin y entre sí.
##   Quita árboles, rocas y arbustos de dentro. Resultado en w.get_meta("civ_terr") y w.get_meta("markets").
##   Los territorios por ahora solo se reservan (sitio y nombre); sus habitantes llegan en otro paso.
## in_safe(w, x, z, m): dentro de un mercado (+ margen m). Ahí nadie ataca ni aparecen criaturas, no se
##   construye y las criaturas no entran (hooks en player_sim, mobs, orcs, building).
## Comercio: mercaderes en w.get_meta("markets")[i].mer; E junto a uno abre la pestaña «Comercio»
##   (meta "trade_m"). Compras a price(k) y vendes a sell_price(k) = 40 %. Monedas: COIN_DROPS al morir
##   (coin_drop, con su propio generador para no mover w.rnd), cofres, y /coins en la consola de admin.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const T := preload("res://scripts/world/terrain.gd")
const D := preload("res://scripts/data/civ_data.gd")
const Inv := preload("res://scripts/sim/inventory_ops.gd")

const SEED := 31337
const COIN_SEED := 424242
const MARKET_R := 18.0
const TRADE_R := 6.0 # el comercio se cierra al alejarte más de esto
const MER_R := 3.4 # distancia para hablar con un mercader

## Selección diaria por raza; todos los objetos existen y tienen precio en ITEMS/VAL o en equipo élfico.
const ROTATION := {
	"elfo": ["hoja_elfica", "arm_hojas", "hoja_alba", "cristal", "fhielo", "veneno", "botas", "pocion"],
	"orco": ["espada", "daga", "mandoble", "pocion", "bayas", "piedra", "madera"],
	"enano": ["hacha", "lanza", "armcuero", "quitina", "cristal", "granpocion", "baston"],
	"delfo": ["elixir", "pocion", "aprendiz", "baston", "botas", "armhierro", "hoja_alba"],
}


static func terr(w) -> Array:
	return w.get_meta("civ_terr", [])


static func markets(w) -> Array:
	return w.get_meta("markets", [])


## Artículos que rotan hoy. Día 0 conserva el puesto generado, incluido el equipo élfico fijo.
static func rotating_stock(w, v: Dictionary) -> Array:
	var day := maxi(0, floori(float(w.T) / float(Ref.t("DAY"))))
	if day == 0:
		return []
	var race := String(v.get("race", ""))
	var pool: Array = ROTATION.get(race, [])
	if pool.is_empty():
		return []
	var key := int(v.get("market", v.get("m", 0))) * 17
	var bytes := race.to_utf8_buffer()
	for i in bytes.size():
		key = (key * 31 + int(bytes[i])) % 2147483647
	var count := 2 + posmod(day + key, 3)
	var start := posmod(day * 3 + key, pool.size())
	var out: Array = []
	for i in pool.size():
		var k: String = pool[(start + i) % pool.size()]
		if v.get("stock", []).has(k):
			continue
		out.append(k)
		if out.size() >= count:
			break
	return out


## Stock visible y comprable; los artículos originales del puesto siempre permanecen.
static func stock_for(w, v: Dictionary) -> Array:
	var out: Array = v.get("stock", []).duplicate()
	for k in rotating_stock(w, v):
		if not out.has(k):
			out.append(k)
	return out


# ---------------- generación ----------------
static func generate(w) -> void:
	var rr = JS.mulberry(SEED)
	_tree_grid = {}
	var T_: Array = []
	var M: Array = []
	w.set_meta("civ_terr", T_)
	w.set_meta("markets", M)
	for civ in D.CIVS:
		var S: Dictionary = D.TS[civ]
		var R: float = float(S.R)
		var c = _spot(w, rr, R, S.d0, S.d1, S.flat, String(S.sc), T_, M)
		if c == null:
			continue
		var ga := atan2(-float(c.x), -float(c.z))
		c.merge({"civ": civ, "n": S.n, "art": S.art, "lvl": int(S.lvl), "R": R, "ga": ga, "fc": S.fc, "tn": S.tn})
		_clear(w, c.x, c.z, R + (3.0 if civ == "elfo" else 7.0))
		# la muralla del navegador gasta rr en inclinaciones y alturas: se replican para que los mercados
		# queden en el mismo sitio que en la versión de navegador
		var step: float = float(D.WALL_STEP[civ]) / R
		var a := 0.0
		while a < 6.283:
			if absf(JS.wrap_a(a - ga)) > 2.6 / R:
				if civ == "orco":
					for k in 4:
						rr.next()
				elif civ == "delfo":
					for k in 3:
						rr.next()
			a += step
		T_.append(c)
	for mi in D.MARKETS.size():
		var spec: Array = D.MARKETS[mi]
		var m = _market_spot(w, rr, float(spec[1]), float(spec[2]), T_, M)
		if m == null:
			continue
		m.merge({"n": spec[0], "R": MARKET_R, "mer": [], "i": M.size()})
		_clear(w, m.x, m.z, MARKET_R + 3)
		var races := ["elfo", "orco", "enano", "delfo", "", ""]
		for k in races.size():
			var race: String = races[k]
			var a: float = k / 6.0 * 6.283 + 0.52
			if race == "":
				continue
			var vx: float = m.x + sin(a) * 9.6
			var vz: float = m.z + cos(a) * 9.6
			m.mer.append({"race": race, "n": "%s, %s" % [D.MNM[mi][race], D.MTIT[race]], "x": vx, "z": vz,
				"y": T.height(vx, vz), "ry": a + PI, "a": a, "stock": D.MST[race].duplicate(), "m": mi})
		M.append(m)
	_tree_grid = {}
	# colisiones: fuente central y mostradores (como addCol en el navegador)
	if w.cols != null:
		for m in M:
			w.cols.add_col_h(m.x, m.z, 2.2, 4.0) # heights: collision.gd set_h (flying over is free)
			for k in 6:
				var a: float = k / 6.0 * 6.283 + 0.52
				var cx: float = m.x + sin(a) * 7.9
				var cz: float = m.z + cos(a) * 7.9
				w.cols.add_col_h(cx, cz, 1.1, 3.2)
				w.cols.add_col_h(cx + cos(a), cz - sin(a), 0.8, 3.2)
				w.cols.add_col_h(cx - cos(a), cz + sin(a), 0.8, 3.2)
			for v in m.mer:
				w.cols.add_col_h(v.x, v.z, 0.5, 2.0)


static func _clear(w, x: float, z: float, r: float) -> void:
	load("res://scripts/world/worldgen.gd")._clear(w, x, z, r, r, r)


## far(x,z,R,f) del navegador
static func _far(w, x: float, z: float, R: float, f: float, T_: Array, M: Array) -> bool:
	for r in w.ruins:
		if JS.hypot(r.x - x, r.z - z) < (R + 28) * f:
			return true
	for l in w.lairs:
		if JS.hypot(l.x - x, l.z - z) < (R + 50) * f:
			return true
	if w.village != null and JS.hypot(w.village.x - x, w.village.z - z) < (R + 65) * f:
		return true
	for q in w.camps:
		if JS.hypot(q.x - x, q.z - z) < (float(q.R) + R + 45) * f:
			return true
	for q in T_:
		if JS.hypot(q.x - x, q.z - z) < (float(q.R) + R + 45) * f:
			return true
	for m in M:
		if JS.hypot(m.x - x, m.z - z) < (float(m.R) + R + 50) * f:
			return true
	return false


static var _tree_grid := {}


## forestN: árboles a menos de 38 m en x y en z (todos, como el navegador, también los quitados después)
static func _forest_n(w, x: float, z: float) -> int:
	if _tree_grid.is_empty():
		for t in w.trees:
			var key := Vector2i(int(floor(t.x / 38.0)), int(floor(t.z / 38.0)))
			if not _tree_grid.has(key):
				_tree_grid[key] = PackedVector2Array()
			_tree_grid[key].append(Vector2(t.x, t.z))
	var n := 0
	var cx := int(floor(x / 38.0))
	var cz := int(floor(z / 38.0))
	for i in range(cx - 1, cx + 2):
		for j in range(cz - 1, cz + 2):
			var arr = _tree_grid.get(Vector2i(i, j))
			if arr == null:
				continue
			for p in arr:
				if absf(p.x - x) < 38 and absf(p.y - z) < 38:
					n += 1
	return n


static func _score(w, sc: String, x: float, z: float, h: float) -> float:
	match sc:
		"des":
			return T.des_w(x, z) * 14
		"forest":
			return _forest_n(w, x, z) * 0.2 - (T.des_w(x, z) + T.sno_w(x, z)) * 20
		"snow":
			return T.sno_w(x, z) * 8 + JS.hypot(x, z) / 60
		_:
			return minf(h, 45) / 4


## spot(R,d0,d1,flat,score): el sitio más llano y con mejor puntuación
static func _spot(w, rr, R: float, d0: float, d1: float, flat: float, sc: String, T_: Array, M: Array):
	var best = null
	var bs := -1e9
	for ps in 2:
		if best != null:
			break
		for t in 2200:
			var a: float = rr.next() * 6.283
			var d: float = d0 + rr.next() * (d1 - d0)
			var x := sin(a) * d
			var z := cos(a) * d
			# mismas condiciones que el navegador; primero las baratas (no gastan rr: el resultado no cambia)
			if absf(x) > T.HALF - R - 22 or absf(z) > T.HALF - R - 22 or _far(w, x, z, R, 0.75 if ps else 1.0, T_, M):
				continue
			var h := T.height(x, z)
			if h < 2:
				continue
			var mn := 1e9
			var mx := -1e9
			for k in 12:
				var hh := T.height(x + sin(k * 0.524) * (R + 4), z + cos(k * 0.524) * (R + 4))
				mn = minf(mn, hh)
				mx = maxf(mx, hh)
			if mn < 1.4 or mx - mn > flat * (1 + ps * 0.8):
				continue
			var s := _score(w, sc, x, z, h) - (mx - mn) * 0.3
			if s > bs:
				bs = s
				best = {"x": x, "z": z, "h": h}
	return best


static func _market_spot(w, rr, d0: float, d1: float, T_: Array, M: Array):
	var R := MARKET_R
	var m = null
	var bs := -1e9
	for ps in 2:
		if m != null:
			break
		for t in 2000:
			var a: float = rr.next() * 6.283
			var d: float = d0 + rr.next() * (d1 - d0)
			var x := sin(a) * d
			var z := cos(a) * d
			if absf(x) > T.HALF - 50 or absf(z) > T.HALF - 50 or _far(w, x, z, R, 0.75 if ps else 1.0, T_, M):
				continue
			var h := T.height(x, z)
			if h < 2 or h > 32:
				continue
			var mn := 1e9
			var mx := -1e9
			for k in 10:
				var hh := T.height(x + sin(k * 0.628) * (R + 2), z + cos(k * 0.628) * (R + 2))
				mn = minf(mn, hh)
				mx = maxf(mx, hh)
			if mn < 1.5 or mx - mn > 5 * (1 + ps):
				continue
			var s := -(mx - mn) - T.slope_at(x, z) * 4
			if s > bs:
				bs = s
				m = {"x": x, "z": z, "h": h}
	return m


# ---------------- zona segura ----------------
## inSafe=(x,z,m=0)=>MARKETS.some(k=>hypot(k.x-x,k.z-z)<k.R+m)
static func in_safe(w, x: float, z: float, m: float = 0.0) -> bool:
	for k in markets(w):
		if JS.hypot(k.x - x, k.z - z) < float(k.R) + m:
			return true
	return false


## Empuja fuera de los mercados a una criatura salvaje (las criaturas no entran en zona neutral).
static func push_out(w, o: Dictionary) -> void:
	if o.get("tame", false):
		return
	for m in markets(w):
		var mx: float = o.pos.x - m.x
		var mz: float = o.pos.z - m.z
		var md: float = JS.hypot(mx, mz)
		if md < float(m.R) + 3:
			if md == 0:
				md = 1.0
				mx = 1.0
			o.pos.x = m.x + mx / md * (float(m.R) + 3)
			o.pos.z = m.z + mz / md * (float(m.R) + 3)


## Nombre del lugar para el reloj del HUD («Bazar de los Cuatro Caminos · zona neutral»), o "".
static func place_name(w, x: float, z: float) -> String:
	for m in markets(w):
		if JS.hypot(m.x - x, m.z - z) < float(m.R) + 4:
			return String(m.n) + " · zona neutral"
	for c in terr(w):
		if JS.hypot(c.x - x, c.z - z) < float(c.R) + 6:
			return String(c.n)
	return ""


# ---------------- comercio ----------------
static func price(k: String) -> int:
	var ep: int = load("res://scripts/sim/elf_gear.gd").price(k) # equipo élfico (elf_gear.gd)
	if ep > 0:
		return ep
	var WT = load("res://scripts/data/weapon_tiers.gd")
	if WT.tier(k) > 0 and D.VAL.has(WT.base_of(k)): # armas con rareza: precio de la básica × rareza
		return WT.price(k, int(D.VAL[WT.base_of(k)]))
	if D.VAL.has(k):
		return int(D.VAL[k])
	return int(D.PRICE_BY_RAR[mini(5, Inv.rar(k))])


static func sell_price(k: String) -> int:
	return maxi(1, int(floor(price(k) * 0.4)))


## Mercader al alcance (findTarget: k='mer'), o null.
static func merchant_near(w):
	var P = w.P
	for m in markets(w):
		for v in m.mer:
			if JS.hypot(v.x - P.pos.x, v.z - P.pos.z) < MER_R:
				return v
	return null


static func trade_m(w):
	return w.get_meta("trade_m") if w.has_meta("trade_m") else null


## E junto a un mercader: abre el inventario en la pestaña «Comercio».
static func open_trade(w, v: Dictionary) -> void:
	w.set_meta("trade_m", v)
	w.set_meta("iv_tab", "trade")
	load("res://scripts/sim/interact.gd").open_inv(w)


## Cierra el comercio al alejarte (mundo.html 2073). Llamar cada frame o al refrescar el panel.
static func check_trade(w) -> void:
	var v = trade_m(w)
	if v != null and JS.hypot(v.x - w.P.pos.x, v.z - w.P.pos.z) > TRADE_R:
		w.set_meta("trade_m", null)
		if String(w.get_meta("iv_tab", "")) == "trade":
			w.set_meta("iv_tab", "bag")


## trade(k,buy): compra o vende una unidad. Devuelve true si se hizo.
static func trade(w, k: String, buy: bool) -> bool:
	var P = w.P
	if trade_m(w) == null or not Ref.t("ITEMS").has(k) or k == "moneda":
		return false
	if buy:
		if not stock_for(w, trade_m(w)).has(k):
			return false
		var p := price(k)
		if int(P.inv.moneda) < p:
			w.msg("No tienes monedas suficientes")
			return false
		P.inv.moneda -= p
		P.inv[k] += 1
		w.msg("Compras %s por %d monedas" % [Ref.item_name(k), p])
		return true
	if int(P.inv.get(k, 0)) <= 0:
		return false
	if P.eq.values().has(k) and int(P.inv[k]) <= 1:
		w.msg("No puedes vender lo que llevas equipado")
		return false
	P.inv[k] -= 1
	P.inv.moneda += sell_price(k)
	w.msg("Vendes %s por %d monedas" % [Ref.item_name(k), sell_price(k)])
	return true


## Lo que el jugador puede vender (todo lo que tiene menos las monedas).
static func sellable(w) -> Array:
	var out: Array = []
	for k in Ref.t("ITEMS"):
		if k != "moneda" and int(w.P.inv.get(k, 0)) > 0:
			out.append(k)
	return out


# ---------------- monedas ----------------
## Monedas al morir una criatura (COIN_DROPS). Usa su propio generador: no mueve w.rnd.
static func coin_drop(w, o: Dictionary, c: Vector3) -> void:
	var dr = D.COIN_DROPS.get(o.get("kind", ""))
	if dr == null or o.get("tame", false):
		return
	var rng = w.get_meta("coin_rng") if w.has_meta("coin_rng") else null
	if rng == null:
		rng = JS.mulberry(COIN_SEED)
		w.set_meta("coin_rng", rng)
	if rng.next() >= float(dr[2]):
		return
	var n: int = int(dr[0]) + int(rng.next() * (int(dr[1]) - int(dr[0]) + 1))
	load("res://scripts/sim/combat.gd").drop_loot(w, "moneda", n, Vector3(c.x - 0.6, c.y, c.z + 0.8))
