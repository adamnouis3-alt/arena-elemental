## Mercados neutrales, territorios reservados y comercio con monedas (civs.gd, civ_data.gd; versión de navegador
## site/mundo.html). Genera el mundo con semilla una vez, civs.gd y después los hitos (landmarks.gd, como main.gd).
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Civs := preload("res://scripts/sim/civs.gd")
const D := preload("res://scripts/data/civ_data.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Admin := preload("res://scripts/sim/admin.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Building := preload("res://scripts/sim/building.gd")


func run(h) -> void:
	data(h)
	var w0 = World.new()
	w0.spawning = false
	w0.generate()
	var a0: int = w0.rnd.a
	var t0 := Time.get_ticks_msec()
	Civs.generate(w0)
	print("  civs.generate in %d ms" % (Time.get_ticks_msec() - t0))
	h.eq(w0.rnd.a, a0, "civs.gd no gasta números de w.rnd")
	load("res://scripts/world/landmarks.gd").place(w0)
	h.eq(w0.rnd.a, a0, "landmarks.gd no gasta números de w.rnd")
	gen(h, w0)
	rotation(h, w0)
	safe(h, w0)
	trade(h, w0)
	coins(h)
	admin(h, w0)
	h.finished = true


func data(h) -> void:
	h.ok(Ref.t("ITEMS").has("moneda"), "ITEMS.moneda instalada")
	h.eq(Ref.item_name("moneda"), "Moneda de oro", "nombre de la moneda")
	h.eq(String(Ref.t("LABEL").mer), "Comerciar", "etiqueta mer")
	var w = World.new()
	h.eq(int(w.P.inv.moneda), 0, "el jugador empieza sin monedas")
	h.eq(Civs.price("espada"), 110, "precio VAL espada")
	h.eq(Civs.sell_price("espada"), 44, "vender al 40 %")
	h.eq(Civs.price("nucleo"), 400, "sin VAL: precio por rareza (legendario, 6 rarezas)")
	h.eq(Civs.sell_price("madera"), 1, "venta mínima 1")
	h.eq(Interact.CHEST_POOL[0], ["moneda", 8, 20], "los cofres dan monedas")


func gen(h, w) -> void:
	var M: Array = Civs.markets(w)
	var TT: Array = Civs.terr(w)
	h.eq(M.size(), 2, "dos mercados")
	h.eq(TT.size(), 4, "cuatro territorios")
	var names := TT.map(func(c): return c.civ)
	h.eq(names, ["orco", "elfo", "delfo", "enano"], "orden de las razas")
	for m in M:
		h.eq(m.mer.size(), 4, "%s: cuatro mercaderes" % m.n)
		var d := JS.hypot(m.x, m.z)
		var spec: Array = D.MARKETS[int(m.i)]
		h.ok(d >= float(spec[1]) - 1e-6 and d <= float(spec[2]) + 1e-6, "%s a %d m del centro" % [m.n, int(d)])
		for v in m.mer:
			h.ok(Civs.in_safe(w, v.x, v.z), "mercader dentro de la zona neutral")
			h.ok(v.stock.size() >= 8, "puesto con mercancía")
	h.ok(M[0].mer[0].n.begins_with("Ithrael"), "Ithrael, mercader élfico")
	var all: Array = TT + M
	for i in all.size():
		for j in range(i + 1, all.size()):
			var a = all[i]
			var b = all[j]
			h.ok(JS.hypot(a.x - b.x, a.z - b.z) > float(a.R) + float(b.R) + 20, "%s lejos de %s" % [a.n, b.n])
	for c in w.camps:
		for a in all:
			h.ok(JS.hypot(a.x - c.x, a.z - c.z) > float(a.R) + float(c.R) + 20, "%s lejos del campamento %s" % [a.n, c.n])
	for L in load("res://scripts/world/landmarks.gd").list(w):
		for a in all:
			h.ok(JS.hypot(a.x - float(L.x), a.z - float(L.z)) > float(L.r) + float(a.R), "%s lejos de %s" % [a.n, L.n])
	var standing := 0
	for t in w.trees:
		if not t.removed and JS.hypot(t.x - M[0].x, t.z - M[0].z) < Civs.MARKET_R:
			standing += 1
	h.eq(standing, 0, "sin árboles dentro del mercado")
	h.eq(Civs.place_name(w, M[0].x, M[0].z), String(M[0].n) + " · zona neutral", "nombre del lugar")
	h.eq(Civs.place_name(w, TT[0].x, TT[0].z), "Fortaleza orca", "nombre del territorio")


func rotation(h, w) -> void:
	var M: Array = Civs.markets(w)
	var day_len := float(Ref.t("DAY"))
	for m in M:
		for v in m.mer:
			var base: Array = v.stock.duplicate()
			w.T = 0.0
			h.eq(Civs.stock_for(w, v), base, "%s día 0 conserva el stock original" % v.race)
			w.T = day_len * 1.1
			var extras: Array = Civs.rotating_stock(w, v)
			h.ok(extras.size() >= 2 and extras.size() <= 4, "%s: 2-4 artículos rotativos" % v.race)
			h.eq(Civs.rotating_stock(w, v), extras, "%s: stock estable durante el día" % v.race)
			for k in extras:
				h.ok(Civs.stock_for(w, v).has(k), "%s: extra disponible para comprar" % v.race)
			w.T = day_len * 2.1
			h.ok(Civs.rotating_stock(w, v) != extras, "%s: los extras cambian al día siguiente" % v.race)
			for k in extras:
				h.ok(not base.has(k), "%s: extra distinto de la mercancía base" % v.race)
				h.ok(Ref.t("ITEMS").has(k) and Civs.price(k) > 0, "%s: %s existe y tiene precio" % [v.race, k])
			for k in base:
				h.ok(Civs.stock_for(w, v).has(k), "%s: conserva %s" % [v.race, k])
	w.T = 0.0


func safe(h, w) -> void:
	var m = Civs.markets(w)[0]
	var P = w.P
	P.pos = Vector3(m.x + 3, w.ground(m.x + 3, m.z + 5), m.z + 5)
	P.hp = 80.0
	PlayerSim.damage_player(w, 30)
	h.eq(P.hp, 80.0, "en el mercado nadie te hace daño")
	P.pos = Vector3(m.x + 60, w.ground(m.x + 60, m.z), m.z)
	PlayerSim.damage_player(w, 30)
	h.ok(P.hp < 80.0, "fuera del mercado sí")
	# una criatura no te elige como objetivo dentro del mercado y no puede entrar
	P.pos = Vector3(m.x, w.ground(m.x, m.z), m.z + 4)
	var o: Dictionary = Mobs.mk_mob(w, "lobo", m.x + 10, m.z + 4, null, {"lvl": 1})
	var tf: Array = Mobs.target_for(w, o)
	h.eq(tf[0], null, "sin objetivo dentro del mercado")
	Civs.push_out(w, o)
	h.ok(JS.hypot(o.pos.x - m.x, o.pos.z - m.z) >= float(m.R) + 3 - 1e-4, "el lobo queda fuera") # o.pos is a float32 Vector3
	Mobs.remove_ent(w, o)
	# no se construye dentro
	h.ok(Civs.in_safe(w, m.x + 5, m.z, 4), "zona de no construir")


func trade(h, w) -> void:
	var m = Civs.markets(w)[0]
	var v = m.mer[2] # enano
	var P = w.P
	P.pos = Vector3(v.x + 1, v.y, v.z)
	var tg = Interact.find_target(w, false)
	h.ok(tg != null and tg.k == "mer", "E junto al mercader: comerciar")
	h.eq(Interact.prompt_for(w), "[E] Comerciar con " + String(v.n), "texto de la acción")
	P.gather_cd = 0.0
	w.playing = true
	Interact.interact_other(w)
	h.eq(Interact.ui(w), "inv", "abre el inventario")
	h.eq(String(w.get_meta("iv_tab")), "trade", "en la pestaña Comercio")
	h.ok(Civs.trade_m(w) == v, "mercader activo")
	h.ok(not Civs.trade(w, "espada", true), "sin monedas no compras")
	h.eq(w.last_msg(), "No tienes monedas suficientes", "mensaje sin monedas")
	P.inv.moneda = 200
	h.ok(Civs.trade(w, "espada", true), "compra")
	h.eq(int(P.inv.moneda), 90, "200 − 110")
	h.eq(int(P.inv.espada), 1, "+1 espada")
	h.ok(not Civs.trade(w, "baston", true), "no vende lo que no tiene en su puesto")
	h.ok(Civs.trade(w, "espada", false), "venta")
	h.eq(int(P.inv.moneda), 134, "90 + 44")
	h.ok(not Civs.trade(w, "moneda", false), "las monedas no se venden")
	P.inv.katana = 1
	P.eq.arma = "katana"
	h.ok(not Civs.trade(w, "katana", false), "lo equipado no se vende")
	h.ok(not Civs.sellable(w).has("moneda"), "lista de venta sin monedas")
	# interfaz: pestaña y botones
	var UiRoot = load("res://scripts/game/ui_root.gd")
	var ui = UiRoot.new()
	h.tree.root.add_child(ui)
	ui.setup(null, false)
	ui.w = w
	w.T = float(Ref.t("DAY")) * 1.1
	ui.refresh(w, "", 0.016)
	h.ok(ui.find_child("tab_trade", true, false) != null, "pestaña Comercio visible")
	h.ok(_has_text(ui, "Género nuevo cada amanecer"), "aviso de reposición diaria")
	h.ok(_has_text(ui, "Hoy · Precio"), "los extras aparecen marcados como Hoy")
	var b = ui.find_child("buy_hierro", true, false)
	h.ok(b != null and not b.disabled, "botón comprar hierro")
	var before: int = int(P.inv.hierro)
	if b != null:
		b.pressed.emit()
	h.eq(int(P.inv.hierro), before + 1, "comprar desde el panel")
	# alejarse cierra el comercio
	P.pos = Vector3(v.x + 20, v.y, v.z)
	ui.refresh(w, "", 0.016)
	h.eq(Civs.trade_m(w), null, "al alejarte se cierra el comercio")
	h.ok(ui.find_child("tab_trade", true, false) == null, "la pestaña desaparece")
	ui.queue_free()
	Interact.close_ui(w)
	w.T = 0.0


func _has_text(node: Node, part: String) -> bool:
	if node is Label and (node as Label).text.contains(part):
		return true
	for child in node.get_children():
		if _has_text(child, part):
			return true
	return false


func coins(h) -> void:
	var w = World.new()
	w.spawning = false
	var n := 0
	var got := 0
	for i in 40:
		var o: Dictionary = Mobs.mk_mob(w, "gob_gue", 300 + i, 300, null, {"lvl": 1})
		var before: int = w.loot.size()
		Civs.coin_drop(w, o, o.pos)
		for l in w.loot.slice(before):
			if l.item == "moneda":
				n += 1
				got += int(l.n)
				h.ok(int(l.n) >= 1 and int(l.n) <= 3, "goblin: 1-3 monedas")
		Mobs.remove_ent(w, o)
	h.ok(n > 10 and n < 40, "los goblins sueltan monedas a veces (%d/40)" % n)
	var lobo: Dictionary = Mobs.mk_mob(w, "lobo", 0, 300, null, {"lvl": 1})
	var b2: int = w.loot.size()
	Civs.coin_drop(w, lobo, lobo.pos)
	h.eq(w.loot.size(), b2, "los lobos no llevan monedas")
	var rey: Dictionary = Mobs.mk_mob(w, "gob_rey", 0, 320, null, {"lvl": 1})
	var b3: int = w.loot.size()
	Civs.coin_drop(w, rey, rey.pos)
	h.ok(w.loot.size() == b3 + 1 and int(w.loot[-1].n) >= 15, "el rey goblin suelta 15-25")


func admin(h, w) -> void:
	var c0: int = int(w.P.inv.moneda)
	Admin.run_cmd(w, "/coins 500")
	h.eq(int(w.P.inv.moneda), c0 + 500, "/coins 500")
	Admin.run_cmd(w, "/teleport mercado2")
	var m = Civs.markets(w)[1]
	h.ok(JS.hypot(w.P.pos.x - m.x, w.P.pos.z - m.z) < float(m.R), "/teleport mercado2")
	h.ok(Admin.ADM_HELP.any(func(l): return l.begins_with("/coins")), "ayuda de /coins")
