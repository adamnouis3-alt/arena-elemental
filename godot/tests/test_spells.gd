## Magia elemental nueva (spells.gd + magic_data.gd): 8 elementos, bola / poderoso / ulti y escudos.
## Costes con 100 de maná base (10 bolas, 3 poderosos, la ulti se lo lleva todo), carga (3 s / 10 s / 2 s),
## media velocidad al cargar, golpe que interrumpe y devuelve la mitad del maná, daño y estado de cada
## elemento sobre un oso delante del jugador, los 8 poderosos, la ulti y los 8 escudos.
## La IA está apagada (adm.noai) para que el objetivo no se mueva.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Spells := preload("res://scripts/sim/spells.gd")
const Magic := preload("res://scripts/data/magic_data.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 60.0


## Sitio llano y seco (x, z, rumbo) fuera de la plaza con 40 m de llano delante.
func flat_spot(h) -> Vector3:
	for i in 400:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 16:
			var px := x + sin(a) * k * 2.5
			var pz := z + cos(a) * k * 2.5
			if Terrain.slope_at(px, pz) > 0.35 or Terrain.ground(px, pz) < 1.0 or Terrain.biome(px, pz) != "pradera":
				good = false
		if good:
			return Vector3(x, z, a)
	h.ok(false, "found a flat spot")
	return Vector3(60, 0, 0)


func new_world(spot: Vector3) -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	w.P.adm.noai = true
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	w.P.yaw = spot.z
	w.P.face = spot.z
	w.P.hand = "baculo"
	load("res://scripts/sim/grimoire.gd").unlock_all(w.P) # estas pruebas usan los 32 hechizos (grimoire.gd)
	return w


func el_index(e: String) -> int:
	return Magic.ELEMS.find(e)


## Un oso a `dist` m delante y el pitch cuyo rayo de puntería pasa más cerca de él.
func target_ahead(w, dist: float, hp: float = -1.0) -> Dictionary:
	var P = w.P
	var f := Vector3(sin(P.yaw), 0, cos(P.yaw))
	var p: Vector3 = P.pos + f * dist
	var o: Dictionary = Mobs.mk_mob(w, "oso", p.x, p.z, null, {"lvl": 1, "rar": 0})
	if hp > 0:
		o.hp = hp
		o.max = hp
	var c := Combat.g_center(o)
	var best := 1e9
	var bp := 0.18
	for k in 121:
		P.pitch = -0.5 + k * 0.01
		var d := Spells.aim_point(w).distance_to(c)
		if d < best:
			best = d
			bp = P.pitch
	P.pitch = bp
	return o


func events_of(w, k: String, e: String = "") -> Array:
	var a: Array = []
	for ev in w.events:
		if ev.k == k and (e == "" or ev.get("e", "") == e):
			a.append(ev)
	return a


func run_for(w, secs: float) -> void:
	for i in int(round(secs * 60)):
		w.sim(DT)


## Avanza hasta que no queden efectos (como mucho `secs`).
func run_until_done(w, secs: float) -> void:
	for i in int(secs * 60):
		w.sim(DT)
		if Spells.active(w).is_empty() and w.P.chan == null:
			return


func area_dmg(base: float, c: Vector3, p: Vector3, r: float, orr: float, mul: float) -> float:
	var R := r + orr * 0.7
	var d := c.distance_to(p)
	if d >= R:
		return -1.0
	return JS.js_round(base * (1 - 0.35 * JS.clampf_js(d / R, 0, 1)) * mul)


func run(h) -> void:
	var spot := flat_spot(h)
	_test_data(h)
	_test_costs(h, spot)
	_test_refusals(h, spot)
	_test_set_el(h, spot)
	_test_charge(h, spot)
	_test_bolas(h, spot)
	_test_poderosos(h, spot)
	_test_ulti(h, spot)
	_test_shields(h, spot)
	_test_net(h, spot)
	h.finished = true


func _test_data(h) -> void:
	h.eq(Magic.ELEMS, ["fuego", "rayo", "hielo", "veneno", "oscuridad", "viento", "tierra", "luz"], "8 elementos en el orden de las teclas 1-8")
	h.eq(Magic.TIERS.map(func(t): return int(t.mp)), [10, 33, 100, 20], "maná: bola 10, poderoso 33, ulti 100, escudo 20")
	h.eq(Magic.TIERS.map(func(t): return float(t.carga)), [0.0, 3.0, 10.0, 2.0], "carga: bola al momento, 3 s, 10 s, 2 s")
	var all_ok := true
	for e in Magic.ELEMS:
		all_ok = all_ok and Magic.EL.has(e) and Magic.SHIELD.has(e) and Magic.spell_name(e, 3) != ""
	h.ok(all_ok, "cada elemento tiene nombres y escudo")
	h.eq(Magic.spell_name("rayo", 3), "Escudo arcano", "el rayo usa el Escudo arcano")
	h.eq(Magic.spell_name("veneno", 3), "Escudo de naturaleza", "el veneno usa el Escudo de naturaleza")
	h.eq(Ref.t("KEYS").size(), 6, "las tablas de la referencia (gólems) siguen igual")


func _test_costs(h, spot: Vector3) -> void:
	# bola: 10 de maná, 10 bolas con 100
	var w = new_world(spot)
	var n := 0
	for i in 12:
		w.P.cd.bola = 0.0
		var mp0: float = w.P.mp
		Spells.cast(w, Magic.BOLA)
		if w.P.mp < mp0:
			n += 1
	h.eq(n, 10, "100 de maná dan para 10 bolas")
	h.eq(w.last_msg(), "Te falta maná", "la 11.ª bola se rechaza")
	h.near(w.P.cd.bola, 0.0, 1e-9, "bola rechazada sin enfriamiento")
	# enfriamiento de la bola
	var w1 = new_world(spot)
	Spells.cast(w1, false)
	h.near(w1.P.mp, 90.0, 1e-9, "clic (false) = bola de 10")
	h.near(w1.P.cd.bola, 0.3, 1e-9, "enfriamiento de la bola .3 s")
	h.near(w1.P.cast_t, 0.32, 1e-9, "castT .32 al lanzar")
	Spells.cast(w1, false)
	h.near(w1.P.mp, 90.0, 1e-9, "sin segunda bola durante el enfriamiento")
	# poderoso: 33, 3 usos
	var w2 = new_world(spot)
	n = 0
	for i in 4:
		w2.P.chan = null
		w2.P.cd.poderoso = 0.0
		var mp0: float = w2.P.mp
		Spells.cast(w2, Magic.PODEROSO)
		if w2.P.mp < mp0:
			n += 1
	h.eq(n, 3, "100 de maná dan para 3 ataques poderosos")
	h.near(w2.P.mp, 1.0, 1e-9, "quedan 1 de maná tras 3 poderosos")
	# ulti: necesita 100 y lo gasta todo
	var w3 = new_world(spot)
	w3.P.mp = 99.0
	Spells.cast(w3, Magic.ULTI)
	h.eq(w3.last_msg(), "La ulti necesita 100 de maná", "ulti rechazada con 99")
	h.eq(w3.P.chan, null, "sin carga si se rechaza")
	w3.P.lvl = 10
	w3.P.mp = w3.P.mmp()
	Spells.cast(w3, Magic.ULTI)
	h.near(w3.P.mp, 0.0, 1e-9, "la ulti te deja sin maná")
	h.ok(w3.P.chan != null and int(w3.P.chan.tier) == Magic.ULTI, "la ulti empieza a cargar")
	h.near(float(w3.P.chan.mp), 145.0, 1e-9, "la ulti gasta todo el maná (145 a nivel 10)")
	# escudo: 20
	var w4 = new_world(spot)
	Spells.cast(w4, Magic.ESCUDO)
	h.near(w4.P.mp, 80.0, 1e-9, "escudo 20 de maná")
	h.near(float(w4.P.chan.dur), 2.0, 1e-9, "el escudo tarda 2 s")
	# báculo cetro (coste .85): round(10*.85)=9, round(33*.85)=28
	var w5 = new_world(spot)
	w5.P.eq.baculo = "cetro"
	h.eq(Spells.cost_of(w5.P, 0), 9, "bola con cetro 9")
	h.eq(Spells.cost_of(w5.P, 1), 28, "poderoso con cetro 28")


func _test_refusals(h, spot: Vector3) -> void:
	var w = new_world(spot)
	w.P.hand = "arma"
	Spells.cast(w, false)
	h.eq(w.last_msg(), "Pulsa X para empuñar tu báculo: solo puedes usar magia con él", "refusal: staff not in hand")
	h.near(w.P.mp, 100.0, 1e-9, "no mana spent without staff in hand")
	w.P.hand = "baculo"
	w.P.eq.baculo = null
	Spells.cast(w, false)
	h.eq(w.last_msg(), "Necesitas un báculo para usar magia", "refusal: no staff equipped")
	w.P.eq.baculo = "aprendiz"
	w.P.mp = 100.0
	w.ui_open = true
	Spells.cast(w, false)
	h.near(w.P.mp, 100.0, 1e-9, "no cast while a UI is open")
	w.ui_open = false
	w.attack(false)
	h.near(w.P.mp, 90.0, 1e-9, "world.attack con el báculo lanza la bola (10)")
	w.attack(true)
	h.ok(w.P.chan != null and int(w.P.chan.tier) == Magic.PODEROSO, "world.attack(true) carga el poderoso")
	var mp0: float = w.P.mp
	Spells.cast(w, Magic.ESCUDO)
	h.near(w.P.mp, mp0, 1e-9, "no se puede lanzar otro hechizo mientras cargas")


func _test_set_el(h, spot: Vector3) -> void:
	var w = new_world(spot)
	Spells.set_el(w, -1)
	h.eq(w.P.el, 7, "setEl(-1) da la vuelta a 7 (luz)")
	Spells.set_el(w, 8)
	h.eq(w.P.el, 0, "setEl(8) da la vuelta a 0 (fuego)")
	Spells.set_el(w, 3)
	h.eq(Magic.elem(w.P.el), "veneno", "setEl(3) es veneno")


func _test_charge(h, spot: Vector3) -> void:
	# el poderoso sale a los 3 s
	var w = new_world(spot)
	target_ahead(w, 9.0)
	Spells.set_el(w, el_index("luz"))
	Spells.cast(w, Magic.PODEROSO)
	run_for(w, 2.9)
	h.ok(w.P.chan != null, "a los 2,9 s sigue cargando")
	h.eq(Spells.active(w).size(), 0, "nada lanzado antes de 3 s")
	h.ok(w.P.cast_t > 0, "pose de lanzar mientras cargas (castT)")
	run_for(w, 0.2)
	h.eq(w.P.chan, null, "carga terminada a los 3 s")
	h.ok(Spells.active(w).size() > 0, "el pilar de luz sale al acabar la carga")
	h.ok(w.P.cd.poderoso > 0.8, "enfriamiento del poderoso tras lanzarlo")
	# media velocidad cargando
	var wa = new_world(spot)
	wa.input.fw = 1.0
	run_for(wa, 1.0)
	var v0 := Vector2(wa.P.vel.x, wa.P.vel.z).length()
	var wb = new_world(spot)
	wb.input.fw = 1.0
	wb.P.mp = 100.0
	Spells.cast(wb, Magic.ULTI)
	run_for(wb, 1.0)
	var v1 := Vector2(wb.P.vel.x, wb.P.vel.z).length()
	h.ok(v0 > 1.0 and absf(v1 / v0 - 0.5) < 0.05, "andas a media velocidad mientras cargas (%.2f / %.2f)" % [v1, v0])
	# un golpe interrumpe y devuelve la mitad del maná
	var w2 = new_world(spot)
	Spells.cast(w2, Magic.PODEROSO)
	h.near(w2.P.mp, 67.0, 1e-9, "poderoso gastado al empezar")
	PlayerSim.damage_player(w2, 10.0)
	h.eq(w2.P.chan, null, "el golpe cancela la carga")
	h.near(w2.P.mp, 67.0 + 16.5, 1e-9, "recuperas la mitad del maná (16,5)")
	h.eq(w2.last_msg(), "¡Hechizo interrumpido!", "mensaje de interrupción")
	# si el escudo absorbe todo el golpe, la carga sigue
	var w3 = new_world(spot)
	Spells.raise_shield(w3, "tierra")
	Spells.cast(w3, Magic.PODEROSO)
	PlayerSim.damage_player(w3, 10.0)
	h.ok(w3.P.chan != null, "el escudo protege la carga")
	# guardar el báculo cancela (con devolución)
	var w4 = new_world(spot)
	Spells.cast(w4, Magic.PODEROSO)
	w4.P.hand = "arma"
	run_for(w4, 0.05)
	h.eq(w4.P.chan, null, "cambiar al arma cancela la carga")


func _test_bolas(h, spot: Vector3) -> void:
	for e in Magic.ELEMS:
		var w = new_world(spot)
		var o := target_ahead(w, 8.0)
		var o2 = null
		if e == "rayo": # otra criatura cerca para el salto del rayo
			var c0: Vector3 = o.pos
			o2 = Mobs.mk_mob(w, "oso", c0.x + 3.0 * cos(w.P.yaw), c0.z - 3.0 * sin(w.P.yaw), null, {"lvl": 1, "rar": 0})
		w.P.hp = 50.0
		Spells.set_el(w, el_index(e))
		w.events.clear()
		Spells.cast(w, Magic.BOLA)
		h.ok(Spells.active(w).size() == 1 and Spells.active(w)[0].k == "bola", "bola de %s lanzada" % e)
		run_until_done(w, 3.0)
		var ex := events_of(w, "explode", e)
		var fl := events_of(w, "floater", e)
		h.eq(ex.size(), 1, "bola de %s estalla una vez" % e)
		if ex.size() == 0 or fl.size() == 0:
			h.ok(false, "bola de %s golpea" % e)
			continue
		var base := Magic.BOLA_DMG * (1.2 if e == "luz" else 1.0)
		h.near(fl[0].n, area_dmg(base, Combat.g_center(o), ex[0].p, Magic.BOLA_R, o.r, 1.0), 1e-9, "daño de la bola de %s (%d con caída)" % [e, int(base)])
		var d: float = fl[0].n
		match e:
			"fuego":
				h.ok(o.burn != null and float(o.burn.t) > 2.5, "la bola de fuego quema")
			"veneno":
				h.eq(int(o.poi), 1, "la bola de veneno envenena")
			"hielo":
				h.ok(float(o.slow) > 2.5, "la bola de hielo ralentiza")
			"oscuridad":
				h.ok(w.P.hp > 50.0 + d * 0.1 - 0.5, "la bola oscura roba vida")
			"viento":
				h.near(Vector2(o.kx, o.kz).length(), 10.0, 1e-6, "la bola de viento empuja 10")
			"tierra":
				h.near(o.vy, 5.0, 1e-9, "la bola de roca levanta 5")
			"rayo":
				h.ok(float(o2.hp) < float(o2.max), "la bola de rayo salta a otra criatura")
		if e != "fuego":
			h.eq(o.burn, null, "solo el fuego quema (%s)" % e)


func _test_poderosos(h, spot: Vector3) -> void:
	for e in Magic.ELEMS:
		var w = new_world(spot)
		var o := target_ahead(w, 8.0, 5000.0)
		Spells.set_el(w, el_index(e))
		w.events.clear()
		Spells.cast(w, Magic.PODEROSO)
		run_for(w, 3.05)
		h.ok(Spells.active(w).size() > 0, "poderoso de %s lanzado tras 3 s" % e)
		var tag := Magic.spell_name(e, 1)
		run_until_done(w, 8.0)
		h.eq(Spells.active(w).size(), 0, "%s termina" % tag)
		var fl := events_of(w, "floater", e)
		h.ok(fl.size() > 0 and float(o.hp) < 5000.0, "%s daña al oso (%d golpes)" % [tag, fl.size()])
		var tot := 5000.0 - float(o.hp)
		match e:
			"fuego":
				var ex := events_of(w, "explode", "fuego")
				if ex.size():
					h.near(fl[0].n, area_dmg(80.0, Combat.g_center(o), ex[0].p, 6.0, o.r, 1.0), 1e-9, "dragón de fuego 80 con caída")
			"rayo":
				h.eq(events_of(w, "strike").size(), 6, "descarga del cielo: 6 rayos")
			"hielo":
				h.ok(fl.size() == 1 and fl[0].n >= JS.js_round(75 * 0.65) and fl[0].n <= 75.0, "erupción de cristal 75 con caída")
				h.ok(float(o.slow) > 0, "la erupción ralentiza")
			"veneno":
				h.ok(fl.size() >= 10, "la nube tóxica daña cada .5 s (%d)" % fl.size())
				h.ok(int(o.poi) >= 5, "la nube acumula veneno")
			"oscuridad":
				h.ok(fl.size() >= 10, "el agujero negro daña cada .3 s (%d)" % fl.size())
				h.ok(fl[-1].n > 20.0, "el agujero negro estalla al final")
			"viento":
				h.ok(fl.size() >= 3, "el tornado golpea varias veces (%d)" % fl.size())
			"tierra":
				h.eq(events_of(w, "spike").size(), 48, "pinchos de roca: 16x3")
				h.eq(fl.size(), 1, "cada criatura recibe un solo pincho")
			"luz":
				h.ok(fl.size() == 1 and fl[0].n >= JS.js_round(90 * 0.65) and fl[0].n <= 90.0, "pilar de luz 90 con caída")
		h.ok(tot > Magic.BOLA_DMG, "%s hace más daño que una bola (%d)" % [tag, int(tot)])


func _test_ulti(h, spot: Vector3) -> void:
	for e in Magic.ELEMS:
		var w = new_world(spot)
		var o := target_ahead(w, 12.0, 100000.0)
		Spells.set_el(w, el_index(e))
		w.P.hp = 50.0
		w.events.clear()
		Spells.cast(w, Magic.ULTI)
		run_for(w, 9.9)
		h.eq(Spells.active(w).size(), 0, "ulti de %s: nada a los 9,9 s" % e)
		run_for(w, 0.2)
		var L: Array = Spells.active(w)
		h.ok(L.size() == 1 and L[0].k == "ulti", "ulti de %s lanzada a los 10 s" % e)
		run_until_done(w, 8.0)
		var fl := events_of(w, "floater", e)
		var dmg := 100000.0 - float(o.hp)
		h.ok(fl.size() >= 12, "%s golpea cada .5 s (%d)" % [Magic.spell_name(e, 2), fl.size()])
		h.ok(dmg > 150.0, "%s hace mucho daño (%d)" % [Magic.spell_name(e, 2), int(dmg)])
		if e == "rayo":
			h.ok(events_of(w, "strike").size() >= 11, "la tormenta eléctrica lanza rayos")
		if e == "luz":
			h.ok(w.P.hp > 60.0, "el juicio celestial te cura")
	# el centro de la ulti no pasa de 35 m
	var w2 = new_world(spot)
	w2.P.pitch = -0.2 # mirando al horizonte: el punto apuntado está a 80 m
	Spells.release(w2, Magic.ULTI, "fuego")
	var L2: Array = Spells.active(w2)
	h.ok(L2.size() == 1, "ulti creada")
	if L2.size():
		var s: Vector3 = L2[0].s
		h.ok(Vector2(s.x - w2.P.pos.x, s.z - w2.P.pos.z).length() <= Magic.ULTI_REACH + 1e-6, "el centro de la ulti a 35 m como mucho")


func _test_shields(h, spot: Vector3) -> void:
	for e in Magic.ELEMS:
		var w = new_world(spot)
		Spells.set_el(w, el_index(e))
		Spells.cast(w, Magic.ESCUDO)
		run_for(w, 2.05)
		var S = w.P.shield
		var A: float = Magic.SHIELD[e].abs
		h.ok(S != null and S.e == e and is_equal_approx(float(S.hp), A), "%s a los 2 s (absorbe %d)" % [Magic.spell_name(e, 3), int(A)])
		if S == null:
			continue
		var hp0: float = w.P.hp
		PlayerSim.damage_player(w, 30.0)
		h.near(w.P.hp, hp0, 1e-9, "el escudo de %s absorbe el golpe" % e)
		h.near(float(w.P.shield.hp), A - 30.0, 1e-9, "al escudo de %s le quedan %d" % [e, int(A - 30)])
		PlayerSim.damage_player(w, A) # rompe el escudo y pasan 30
		h.eq(w.P.shield, null, "el escudo de %s se rompe" % e)
		h.near(w.P.hp, hp0 - 30.0, 1e-6, "lo que sobra pasa al jugador (%s)" % e)
	# dura 15 s
	var wd = new_world(spot)
	Spells.raise_shield(wd, "fuego")
	run_for(wd, 14.9)
	h.ok(wd.P.shield != null, "el escudo sigue a los 14,9 s")
	run_for(wd, 0.2)
	h.eq(wd.P.shield, null, "el escudo se desvanece a los 15 s")
	# muro de piedra: no te empujan
	var wt = new_world(spot)
	Spells.raise_shield(wt, "tierra")
	PlayerSim.damage_player(wt, 5.0, 6.0, 6.0)
	h.near(Vector2(wt.P.vel.x, wt.P.vel.z).length(), 0.0, 1e-9, "muro de piedra: sin empujón")
	# barrera de sombra: oculto hasta que atacas
	var wo = new_world(spot)
	Spells.raise_shield(wo, "oscuridad")
	h.eq(wo.plist()[0].alive, false, "barrera de sombra: los enemigos no te ven")
	wo.P.mp = 100.0
	Spells.cast(wo, Magic.BOLA)
	h.eq(wo.plist()[0].alive, true, "atacar te descubre")
	# naturaleza: regenera
	var wn = new_world(spot)
	wn.P.hp = 50.0
	Spells.raise_shield(wn, "veneno")
	run_for(wn, 2.0)
	h.ok(wn.P.hp >= 57.9, "escudo de naturaleza regenera 4 por segundo (%.1f)" % wn.P.hp)
	# llamas, escarcha y luz afectan a quien está cerca
	for e in ["fuego", "hielo", "luz"]:
		var w = new_world(spot)
		var f := Vector3(sin(w.P.yaw), 0, cos(w.P.yaw))
		var p: Vector3 = w.P.pos + f * 2.0
		var o: Dictionary = Mobs.mk_mob(w, "oso", p.x, p.z, null, {"lvl": 1, "rar": 0})
		Spells.raise_shield(w, e)
		w.events.clear()
		run_for(w, 0.6)
		match e:
			"fuego": h.ok(o.burn != null, "escudo de llamas quema a quien se acerca")
			"hielo": h.ok(float(o.slow) > 0, "domo de escarcha ralentiza a quien se acerca")
			"luz": h.ok(events_of(w, "floater", "luz").size() >= 1 and Vector2(o.kx, o.kz).length() > 0, "escudo de luz daña y repele")
	# arcano y viento: disipan orbes
	for e in ["rayo", "viento"]:
		var w = new_world(spot)
		Spells.raise_shield(w, e)
		w.P.mp = 50.0
		w.orbs.append({"pos": w.P.pos + Vector3(3, 1.1, 0), "vel": Vector3.ZERO, "c": "#ff00ff", "dmg": 10.0, "t": 0.0})
		run_for(w, 0.1)
		h.eq(w.orbs.size(), 0, "%s disipa los orbes cercanos" % Magic.spell_name(e, 3))
		if e == "rayo":
			h.ok(w.P.mp >= 55.0, "el escudo arcano devuelve maná")


func _test_net(h, spot: Vector3) -> void:
	var c := Protocol.cast("luz", 2, Vector3(1, 2, 3), Vector3(0, 0, 1), Vector3(4, 5, 6), Vector3(7, 8, 9), 1.0)
	h.eq(c.tr, 2, "el mensaje cast lleva el tipo (tr)")
	h.eq(c.big, true, "big sigue siendo verdadero para poderoso/ulti")
	h.eq(Protocol.cast("fuego", false, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 1.0).tr, 0, "big=false es una bola")
	var w = new_world(spot)
	Spells.spawn_spell(w, "agua", w.P.pos, Vector3(0, 0, 1), w.P.pos, 1, w.P.pos, 1.0)
	h.eq(Spells.active(w).size(), 0, "un elemento desconocido por red no crea nada")
	Spells.spawn_spell(w, "oscuridad", w.P.pos, Vector3(0, 0, 1), w.P.pos + Vector3(0, 0, 10), 1, w.P.pos, 1.0)
	h.ok(Spells.active(w).size() == 1 and Spells.active(w)[0].k == "vortice", "un poderoso recibido por red crea el agujero negro")
