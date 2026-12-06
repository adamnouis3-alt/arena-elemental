## projectiles.gd (armas lanzadas, arco, jabalinas; no está en la referencia) + ranged_data.gd + ranged_models.gd:
## datos instalados y recetas, lanzar el arma de la mano (vuelo, impacto, clavado, recogida que vuelve a la mano),
## arrojadizas, arco (tensado → velocidad/daño, munición, tiro mínimo), gravedad y puntería balística, disparo a
## la cabeza y furtivo, jabalinas de enemigos contra el jugador, guardado de armas tiradas, flechas enemigas
## recuperables, co-op (mensaje "prj": salida, resultado del anfitrión, recogida) y los modelos (arco que se tensa).
extends RefCounted

const Ref := preload("res://scripts/data/ref_data.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Prj := preload("res://scripts/sim/projectiles.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const Crafting := preload("res://scripts/sim/crafting.gd")
const RM := preload("res://scripts/game/ranged_models.gd")
const DT := 1.0 / 60.0


class FakeCoop:
	extends RefCounted
	var r := "host"
	var id := "host"
	var sent: Array = []

	func role() -> String:
		return r

	func my_id() -> String:
		return id

	func send(m: Dictionary) -> void:
		sent.append(m)

	func bcast(m: Dictionary, _except: String = "") -> void:
		sent.append(m)

	func send_dmg(_q, _d, _kx, _kz) -> void:
		pass

	func plist_remotes() -> Array:
		return []

	func tick(_dt: float) -> void:
		pass


func run(h) -> void:
	data_tests(h)
	throw_tests(h)
	item_throw_tests(h)
	bow_tests(h)
	physics_tests(h)
	headshot_sneak_tests(h)
	npc_tests(h)
	enemy_arrow_tests(h)
	coop_tests(h)
	model_tests(h)
	h.finished = true


func new_world() -> Object:
	var w = World.new()
	w.spawning = false
	w.P.adm.noai = false
	var P = w.P
	P.pos = Vector3(40, 0, 40)
	P.pos.y = Terrain.ground(P.pos.x, P.pos.z)
	P.st = 100.0
	return w


func run_until(w, sec: float, stop: Callable = Callable()) -> void:
	var t := 0.0
	while t < sec:
		Prj.tick(w, DT)
		t += DT
		if stop.is_valid() and stop.call():
			return


func mob_at(w, kind: String, dz: float, id = null) -> Dictionary:
	var P = w.P
	var x: float = P.pos.x
	var z: float = P.pos.z + dz
	var o: Dictionary = Mobs.mk_mob(w, kind, x, z, id)
	o.pos = Vector3(x, Terrain.ground(x, z), z)
	o.angry = 15.0 # alerta: sin bonificación furtiva salvo que el test la quiera
	o.aws = 2
	return o


## rayo de puntería desde los ojos del jugador hacia el centro de una criatura
func ray_to(w, o: Dictionary) -> Array:
	var eye: Vector3 = w.P.pos + Vector3(0, 1.6, 0)
	var c: Vector3 = o.pos + Vector3(0, float(o.cy), 0)
	return [eye, (c - eye).normalized()]


# ---------------------------------------------------------------- data
func data_tests(h) -> void:
	var IT: Dictionary = Ref.t("ITEMS")
	for k in ["arco", "flechas", "jabalina", "hacha_arrojadiza", "cuchillo_arrojadizo"]:
		h.ok(IT.has(k), "ITEMS.%s instalado" % k)
	h.eq(String(IT.arco.n), "Arco", "nombre: Arco")
	h.eq(String(IT.flechas.n), "Flechas", "nombre: Flechas")
	h.eq(String(Ref.wpn("arco").t), "arco", "WPN.arco tipo arco")
	h.eq(String(Ref.t("EQUIP").arco.s), "arma", "el arco va en el espacio del arma")
	h.ok(Ref.t("ATK").has("arco") and Ref.t("WDESC").has("arco"), "ATK / WDESC del arco")
	h.ok(Crafting.recipe_index("arco") >= 24 and Crafting.recipe_index("flechas") >= 24, "recetas añadidas al final")
	var w = new_world()
	w.P.inv.madera = 2
	w.P.inv.piedra = 1
	h.ok(Crafting.craft(w, "flechas"), "fabricar flechas")
	h.eq(int(w.P.inv.flechas), 10, "una receta da 10 flechas")
	h.ok(w.last_msg().contains("×10"), "mensaje con ×10")
	h.eq(w.P.inv.size(), IT.size(), "un contador por objeto (también los nuevos)")


# ---------------------------------------------------------------- throw
func throw_tests(h) -> void:
	var w = new_world()
	var P = w.P
	P.eq.arma = "daga"
	P.hand = "arma"
	var o := mob_at(w, "gob_gue", 9.0, "m1")
	var hp0: float = o.hp
	var r := ray_to(w, o)
	h.ok(Prj.throw_weapon(w, r[0], r[1]), "J lanza la daga")
	h.eq(P.eq.arma, null, "la mano queda vacía (puños)")
	h.eq(P.held_w(), "puno", "peleas con los puños")
	h.eq(Prj.flights(w).size(), 1, "un vuelo")
	var f: Dictionary = Prj.flights(w)[0]
	h.near((f.vel as Vector3).length(), Prj.THROW.daga.spd, 0.01, "la daga sale a su velocidad")
	h.ok(float(f.spin) > 0, "la daga gira")
	h.ok(P.thr_t > 0, "animación de lanzar")
	h.ok(not Prj.throw_weapon(w, r[0], r[1]), "no puedes lanzar sin arma")
	run_until(w, 2.0, func() -> bool: return Prj.flights(w).is_empty())
	h.eq(Prj.flights(w).size(), 0, "el vuelo termina")
	h.ok(float(o.hp) < hp0, "la daga hiere (%.1f → %.1f)" % [hp0, o.hp])
	h.eq(String(Prj.st(w).last_hit.get("o", "")), "m1", "golpe registrado en la criatura")
	h.eq(Prj.drops(w).size(), 1, "la daga queda en el mundo (nunca se pierde)")
	var d: Dictionary = Prj.drops(w)[0]
	h.eq(String(d.item), "daga", "lo caído es la daga")
	h.ok(d.mode in ["ent", "flat"], "clavada en la criatura o caída a su lado (%s)" % d.mode)
	# clavada en un cuerpo: no se recoge hasta que cae
	o.dead = 1.0
	o.gone = true
	Prj.tick(w, DT)
	h.eq(String(d.mode), "flat", "al morir la criatura, la daga cae al suelo")
	# guardar: el arma tirada cuenta en la mochila
	h.eq(int(Prj.inv_for_save(w).get("daga", 0)), int(P.inv.get("daga", 0)) + 1, "guardar con el arma en el suelo la conserva")
	# recoger
	P.pos = Vector3(d.pos.x + 0.5, d.pos.y, d.pos.z)
	h.ok(Prj.prompt(w).contains("Recoger") and Prj.prompt(w).contains("Dagas"), "aviso [E] Recoger: %s" % Prj.prompt(w))
	h.ok(Prj.try_pickup(w), "E recoge la daga")
	h.eq(P.eq.arma, "daga", "vuelve a la mano vacía")
	h.eq(Prj.drops(w).size(), 0, "ya no está en el suelo")
	h.ok(not Prj.try_pickup(w), "nada más que recoger")
	# con otra arma en la mano, lo recogido va a la mochila
	Prj.add_drop(w, {"id": "x1", "item": "espada", "pos": P.pos, "mode": "flat"})
	var n0 := int(P.inv.get("espada", 0))
	w.interact()
	h.eq(int(P.inv.espada), n0 + 1, "E (world.interact) recoge y va a la mochila si la mano está ocupada")
	# lanzar al suelo: se clava de punta o queda tumbada
	var w2 = new_world()
	w2.P.eq.arma = "lanza"
	var eye: Vector3 = w2.P.pos + Vector3(0, 1.6, 0)
	Prj.throw_weapon(w2, eye, Vector3(0, -0.35, 1).normalized())
	var lf: Dictionary = Prj.flights(w2)[0]
	h.eq(float(lf.spin), 0.0, "la lanza vuela de punta")
	run_until(w2, 4.0, func() -> bool: return Prj.flights(w2).is_empty())
	h.eq(Prj.drops(w2).size(), 1, "la lanza cae")
	var ld: Dictionary = Prj.drops(w2)[0]
	h.ok(ld.mode in ["ground", "flat"], "en el suelo (%s)" % ld.mode)
	h.near(float(ld.pos.y), Terrain.ground(ld.pos.x, ld.pos.z), 0.6, "a ras de suelo")
	# las espadas vuelan peor que las dagas
	h.ok(Prj.THROW.espada.spd < Prj.THROW.daga.spd and Prj.THROW.espada.mul < Prj.THROW.daga.mul and Prj.THROW.espada.spread > Prj.THROW.daga.spread
		and Prj.THROW.espada.stick < Prj.THROW.daga.stick, "espada: más lenta, menos daño, más desviada, rara vez se clava")
	var w3 = new_world()
	w3.P.eq.arma = "arco"
	h.ok(not Prj.throw_weapon(w3), "el arco no se lanza")
	w3.P.eq.arma = "katana"
	w3.P.hand = "baculo"
	h.ok(not Prj.throw_weapon(w3), "con el báculo en la mano no se lanza el arma")
	w3.P.hand = "arma"
	w3.P.st = 1.0
	h.ok(not Prj.throw_weapon(w3) and w3.last_msg() == "Te falta estamina", "lanzar gasta estamina")


func item_throw_tests(h) -> void:
	var w = new_world()
	var P = w.P
	h.ok(not Prj.throw_item(w), "sin arrojadizas no lanza")
	P.inv.cuchillo_arrojadizo = 2
	P.inv.jabalina = 1
	var o := mob_at(w, "lobo", 8.0)
	var r := ray_to(w, o)
	h.ok(Prj.throw_item(w, r[0], r[1]), "U lanza una arrojadiza")
	h.eq(int(P.inv.jabalina), 0, "primero la jabalina")
	h.eq(String(Prj.flights(w)[0].item), "jabalina", "vuela una jabalina")
	h.eq(P.eq.arma, "katana", "el arma de la mano no cambia")
	P.thr_t = 0.0
	P.atk_cd = 0.0
	h.ok(Prj.throw_item(w, r[0], r[1]), "luego un cuchillo")
	h.eq(int(P.inv.cuchillo_arrojadizo), 1, "gasta un cuchillo")


# ---------------------------------------------------------------- bow
func bow_tests(h) -> void:
	var w = new_world()
	var P = w.P
	P.eq.arma = "arco"
	P.hand = "arma"
	P.inv.flechas = 0
	h.ok(Prj.bow_press(w), "el arco se encarga del clic")
	h.eq(P.bow_t, -1.0, "sin flechas no tensa")
	h.ok(w.last_msg().begins_with("No tienes flechas"), "aviso: no tienes flechas")
	P.inv.flechas = 5
	# soltar enseguida no dispara ni gasta
	Prj.bow_press(w)
	Prj.tick(w, DT)
	h.ok(Prj.bow_release(w), "soltar con el arco tenso")
	h.eq(Prj.flights(w).size(), 0, "un tirón no dispara")
	h.eq(int(P.inv.flechas), 5, "ni gasta flecha")
	# medio tensado
	var ray := [P.pos + Vector3(0, 1.6, 0), Vector3(0, 0.05, 1).normalized()]
	Prj.bow_press(w)
	for i in 27: # 0.45 s
		Prj.tick(w, DT)
	h.near(P.bow_t, 0.45, 0.02, "tensa mientras se mantiene")
	h.ok(Prj.pull(P) > 0.5 and Prj.aim_zoom(w) > 0, "el arco se dobla y la cámara acerca")
	Prj.bow_release(w, ray[0], ray[1])
	h.eq(int(P.inv.flechas), 4, "gasta una flecha")
	var f1: Dictionary = Prj.flights(w)[0]
	var pw1 := Prj.draw_power(0.45)
	h.near((f1.vel as Vector3).length(), lerpf(Prj.ARROW_SPD_MIN, Prj.ARROW_SPD_MAX, pw1), 0.05, "velocidad según el tensado")
	h.ok(bool(f1.arrow) and float(f1.spin) == 0.0, "la flecha vuela de punta")
	# tensado completo
	P.atk_cd = 0.0
	Prj.bow_press(w)
	for i in 90:
		Prj.tick(w, DT)
	Prj.bow_release(w, ray[0], ray[1])
	var f2: Dictionary = Prj.flights(w)[-1]
	h.near((f2.vel as Vector3).length(), Prj.ARROW_SPD_MAX, 0.05, "tensado completo: velocidad máxima")
	h.ok(float(f2.dmg) > float(f1.dmg) * 1.2, "más tensado, más daño (%.1f > %.1f)" % [f2.dmg, f1.dmg])
	h.near(float(f2.dmg), Prj.ARROW_DMG * P.lv_mul(), 0.01, "daño completo")
	# el clic derecho (guardia) destensa
	P.atk_cd = 0.0
	Prj.bow_press(w)
	w.input.guard = true
	Prj.tick(w, DT)
	h.eq(P.bow_t, -1.0, "la guardia destensa el arco")
	w.input.guard = false
	# cambiar de arma destensa
	Prj.bow_press(w)
	P.eq.arma = "katana"
	Prj.tick(w, DT)
	h.eq(P.bow_t, -1.0, "sin arco en la mano no se tensa")
	# las flechas se clavan y a veces se recuperan
	var w2 = new_world()
	w2.P.eq.arma = "arco"
	w2.P.inv.flechas = 30
	var kept := 0
	for i in 30:
		w2.P.atk_cd = 0.0
		Prj.bow_press(w2)
		for k in 40:
			Prj.tick(w2, DT)
		var a := 0.3 * i
		Prj.bow_release(w2, w2.P.pos + Vector3(0, 1.6, 0), Vector3(sin(a), -0.3, cos(a)).normalized())
	run_until(w2, 4.0, func() -> bool: return Prj.flights(w2).is_empty())
	for d in Prj.drops(w2):
		if d.item == "flechas":
			kept += 1
	h.ok(kept > 5 and kept < 30, "se recuperan algunas flechas (%d de 30)" % kept)
	if kept > 0:
		var d0: Dictionary = Prj.drops(w2)[0]
		w2.P.pos = d0.pos
		var n0 := int(w2.P.inv.flechas)
		var near := Prj._arrows_near(w2).size()
		h.ok(Prj.try_pickup(w2), "E recoge flechas")
		h.eq(int(w2.P.inv.flechas), n0 + near, "todas las flechas de alrededor de golpe (%d)" % near)


# ---------------------------------------------------------------- physics
func physics_tests(h) -> void:
	var w = new_world()
	var p0: Vector3 = w.P.pos + Vector3(0, 120, 0)
	var f := Prj.spawn(w, {"id": "g1", "item": "flechas", "pos": p0, "vel": Vector3(10, 0, 0), "dmg": 1.0, "arrow": true}, false)
	for i in 60:
		Prj.tick(w, DT)
	h.near(float(f.vel.y), -Prj.G, 0.01, "gravedad: vy = -g·t tras 1 s")
	h.near(float(f.pos.y), p0.y - 0.5 * Prj.G * 61.0 / 60.0, 0.1, "cae ½·g·t² (Euler semi-implícito)")
	h.near(float(f.pos.x), p0.x + 10.0, 0.01, "avanza en horizontal sin frenarse")
	var el := Prj.elevation_for(30.0, 0.0, 40.0)
	h.near(40.0 * 40.0 * sin(2.0 * el) / Prj.G, 30.0, 0.01, "elevation_for: alcance exacto")
	h.ok(is_nan(Prj.elevation_for(500.0, 0.0, 20.0)), "fuera de alcance → NAN")
	# la puntería compensa la caída: la flecha pasa por el punto apuntado
	var from := Vector3(0, 100, 0)
	var target := Vector3(0, 99, 40)
	var v := Prj.launch_vel(from, target, 50.0)
	h.near(v.length(), 50.0, 0.001, "launch_vel a la velocidad pedida")
	h.ok(v.y > 0, "apunta algo por encima para compensar la gravedad")
	var t := 40.0 / v.z
	h.near(from.y + v.y * t - 0.5 * Prj.G * t * t, target.y, 0.01, "y llega a la altura del blanco")


# ---------------------------------------------------------------- headshot / sneak
func _shot(w, o: Dictionary, y: float, id: String) -> Dictionary:
	var p := Vector3(o.pos.x, y, o.pos.z - 2.5)
	Prj.spawn(w, {"id": id, "item": "flechas", "pos": p, "vel": Vector3(0, 0, 60), "dmg": 20.0, "arrow": true, "stick": 0.9}, false)
	run_until(w, 0.5, func() -> bool: return Prj.flights(w).is_empty())
	return Prj.st(w).last_hit


func headshot_sneak_tests(h) -> void:
	var w = new_world()
	var o := mob_at(w, "orco_gue", 6.0)
	o.hp = 5000.0
	o.max = 5000.0
	var top: float = o.pos.y + float(o.cy) * 2.0
	var hp0: float = o.hp
	var body := _shot(w, o, o.pos.y + float(o.cy), "b1")
	var d_body := hp0 - float(o.hp)
	h.ok(not body.get("head", true), "tiro al cuerpo: no es a la cabeza")
	h.ok(Prj.is_headshot(o, Vector3(0, top - 0.1, 0)) and not Prj.is_headshot(o, Vector3(0, o.pos.y + float(o.cy), 0)), "is_headshot por altura")
	var hp1: float = o.hp
	var head := _shot(w, o, top - 0.1, "h1")
	var d_head := hp1 - float(o.hp)
	h.ok(bool(head.get("head", false)), "tiro a la cabeza en un humanoide")
	h.near(d_head / maxf(d_body, 0.01), Prj.HEAD_MULT, 0.15, "a la cabeza ×%.1f (%.1f / %.1f)" % [Prj.HEAD_MULT, d_head, d_body])
	var wolf := mob_at(w, "lobo", -6.0)
	h.ok(not Prj.is_headshot(wolf, Vector3(0, wolf.pos.y + float(wolf.cy) * 2.0 - 0.05, 0)), "sin cabeza que valga en un animal")
	# furtivo: un humanoide que no te ha visto
	var w2 = new_world()
	var g := mob_at(w2, "gob_gue", 6.0)
	g.hp = 5000.0
	g.max = 5000.0
	g.angry = 0.0
	g.aws = 0
	h.ok(Prj.unaware(g), "desprevenido (npc_ai.gd)")
	var s1 := _shot(w2, g, g.pos.y + float(g.cy) * 0.8, "s1")
	h.ok(bool(s1.get("sneak", false)), "disparo furtivo")
	h.ok(float(g.angry) > 0, "el golpe lo alerta")
	var s2 := _shot(w2, g, g.pos.y + float(g.cy) * 0.8, "s2")
	h.ok(not bool(s2.get("sneak", true)), "ya alerta: sin bonificación")
	h.near(float(s1.dmg) / float(s2.dmg), Prj.SNEAK_MULT, 0.15, "furtivo ×%.1f" % Prj.SNEAK_MULT)
	var hook := {"kind": "lobo", "aware": false}
	h.ok(Prj.unaware(hook), "gancho o.aware (si mobs.gd lo define)")


# ---------------------------------------------------------------- npc
func npc_tests(h) -> void:
	var w = new_world()
	var P = w.P
	var thrower = null
	for i in 60:
		var o := mob_at(w, "orco_gue", 12.0, "t%d" % i)
		if Prj.is_thrower(o):
			thrower = o
			break
	h.ok(thrower != null, "algunos guerreros llevan jabalinas")
	var noth := 0
	for o in w.ents:
		if not Prj.is_thrower(o):
			noth += 1
	h.ok(noth > 0, "no todos")
	if thrower == null:
		return
	for o in w.ents.duplicate():
		if o != thrower:
			w.ents.erase(o)
	var hp0: float = P.hp
	Prj.npc_throw(w, thrower, P.pos + Vector3(0, 1.1, 0))
	h.eq(String(Prj.flights(w)[0].own), "npc", "jabalina enemiga")
	h.eq(int(thrower.jav), Prj.JAV_N - 1, "le queda una jabalina menos")
	run_until(w, 3.0, func() -> bool: return Prj.flights(w).is_empty())
	h.ok(P.hp < hp0, "la jabalina hiere al jugador (%.0f → %.0f)" % [hp0, P.hp])
	h.eq(Prj.drops(w).size(), 1, "y queda en el suelo para recogerla")
	# el tick decide lanzar solo con furia, a distancia media y con jabalinas
	var w2 = new_world()
	var o2 := mob_at(w2, "orco_gue", 12.0, String(thrower.id))
	o2.angry = 10.0
	var thrown := false
	for i in 200:
		Prj.tick(w2, 0.05)
		if not Prj.flights(w2).is_empty():
			thrown = true
			break
	h.ok(thrown, "un lanzador enfadado a 12 m lanza")
	var w3 = new_world()
	var o3 := mob_at(w3, "orco_gue", 3.0, String(thrower.id))
	o3.angry = 10.0
	for i in 100:
		Prj.tick(w3, 0.05)
	h.eq(Prj.flights(w3).size(), 0, "cuerpo a cuerpo no lanza")


func enemy_arrow_tests(h) -> void:
	var w = new_world()
	var made := 0
	for i in 20:
		var p: Vector3 = w.P.pos + Vector3(8 + i, 0, 8)
		p.y = Terrain.ground(p.x, p.z) + 0.3
		var ar := {"pos": p, "vel": Vector3(20, -5, 0), "dmg": 5, "t": 0.0}
		w.arrows.append(ar)
		Prj.tick(w, DT)
		w.arrows.erase(ar)
		var n0 := Prj.drops(w).size()
		Prj.tick(w, DT)
		made += Prj.drops(w).size() - n0
	h.ok(made > 0 and made < 20, "algunas flechas enemigas quedan clavadas (%d de 20)" % made)
	if made > 0:
		h.eq(String(Prj.drops(w)[0].item), "flechas", "y son flechas")
	# arqueros muertos sueltan flechas
	var w2 = new_world()
	var a := mob_at(w2, "elfo_arq", 5.0, "arq1")
	Prj.tick(w2, DT)
	load("res://scripts/sim/combat.gd").kill(w2, a)
	var l0: int = w2.loot.size()
	Prj.tick(w2, DT)
	var got := false
	for l in w2.loot:
		if l.item == "flechas":
			got = true
	h.ok(got and w2.loot.size() > l0, "un arquero muerto suelta flechas")


# ---------------------------------------------------------------- co-op
func coop_tests(h) -> void:
	var wh = new_world()
	var wc = new_world()
	var ch := FakeCoop.new()
	var cc := FakeCoop.new()
	cc.r = "client"
	cc.id = "c1"
	wh.set_meta("coop", ch)
	wh.P.adm.noai = true # sin jabalinas enemigas espontáneas en esta parte
	wc.set_meta("coop", cc)
	wc.P.pos = wh.P.pos
	var oh := mob_at(wh, "gob_gue", 8.0, "m7")
	var oc := mob_at(wc, "gob_gue", 8.0, "m7")
	oh.hp = 500.0
	oc.hp = 500.0
	wc.P.eq.arma = "lanza"
	var r := ray_to(wc, oc)
	h.ok(Prj.throw_weapon(wc, r[0], r[1]), "el cliente lanza")
	h.eq(cc.sent.size(), 1, "anuncia la salida")
	var m: Dictionary = cc.sent[0]
	h.eq(String(m.t), "prj", "mensaje prj")
	h.eq(String(m.a), "s", "a=s (salida)")
	h.ok(String(m.i).begins_with("c1:"), "id con el del cliente")
	h.eq(Protocol.unpack(Protocol.pack(m)), m, "prj sobrevive pack/unpack")
	h.ok(Protocol.TYPES.has("prj"), "prj es un tipo conocido")
	Prj.on_net(wh, Protocol.unpack(Protocol.pack(m)), "c1", true)
	h.eq(Prj.flights(wh).size(), 1, "el anfitrión simula el vuelo del cliente")
	h.eq(ch.sent.size(), 1, "y lo reenvía a los demás")
	run_until(wc, 2.0, func() -> bool: return Prj.flights(wc).is_empty())
	run_until(wh, 2.0, func() -> bool: return Prj.flights(wh).is_empty())
	h.eq(float(oc.hp), 500.0, "en el cliente el golpe no baja la vida (manda el anfitrión)")
	h.ok(float(oh.hp) < 500.0, "el anfitrión aplica el daño")
	h.eq(Prj.drops(wc).size(), 0, "el cliente no decide dónde queda")
	h.eq(Prj.drops(wh).size(), 1, "el anfitrión sí")
	var dm: Dictionary = ch.sent[-1]
	h.eq(String(dm.a), "d", "el anfitrión anuncia el resultado (a=d)")
	Prj.on_net(wc, Protocol.unpack(Protocol.pack(dm)), "host", false)
	h.eq(Prj.drops(wc).size(), 1, "el cliente recibe dónde quedó")
	var dc: Dictionary = Prj.drops(wc)[0]
	h.eq(String(dc.item), "lanza", "su lanza")
	h.eq(String(dc.mode), String(Prj.drops(wh)[0].mode), "igual que en el anfitrión")
	# recoger en el cliente (cuando ya está en el suelo)
	dc.mode = "flat"
	wc.P.pos = dc.pos
	cc.sent.clear()
	h.ok(Prj.try_pickup(wc), "el cliente la recoge")
	h.eq(wc.P.eq.arma, "lanza", "vuelve a su mano")
	h.eq(String(cc.sent[0].a), "p", "anuncia la recogida (a=p)")
	Prj.on_net(wh, cc.sent[0], "c1", true)
	h.eq(Prj.drops(wh).size(), 0, "desaparece también en el anfitrión")
	# jabalina enemiga en el anfitrión: el cliente la ve volar
	ch.sent.clear()
	Prj.npc_throw(wh, oh, wh.P.pos + Vector3(0, 1.1, 0))
	h.eq(String(ch.sent[0].ow), "npc", "salida de una jabalina enemiga")
	Prj.on_net(wc, ch.sent[0], "host", false)
	h.eq(String(Prj.flights(wc)[0].own), "npc", "el cliente la simula")
	Prj.on_net(wc, {"t": "prj", "a": "s", "i": "z", "k": "no_existe"}, "host", false) # objeto desconocido: ignorado
	h.eq(Prj.flights(wc).size(), 1, "sin vuelos de objetos desconocidos")
	wh.remove_meta("coop")
	wc.remove_meta("coop")


# ---------------------------------------------------------------- models
func model_tests(h) -> void:
	var b := RM.bow()
	h.eq(b.get_child_count(), 6, "arco: empuñadura, 2 palas, 2 cuerdas, flecha")
	RM.bend_bow(b, RM.BOW_FULL_DRAW, true)
	var arrow: Node3D = b.get_child(5)
	h.ok(arrow.visible, "flecha en la cuerda al tensar")
	h.near(arrow.position.x, -RM.BOW_FULL_DRAW, 0.001, "culatín a la distancia tensada")
	var inner: Node3D = b.get_child(1)
	var tip_drawn: Vector3 = inner.transform * (inner.get_child(0) as Node3D).transform * Vector3(0, 0.3, 0)
	RM.bend_bow(b, 0.0, false)
	var tip_rest: Vector3 = inner.transform * (inner.get_child(0) as Node3D).transform * Vector3(0, 0.3, 0)
	h.ok(tip_drawn.x < tip_rest.x - 0.05, "las palas se doblan hacia atrás al tensar")
	h.ok(not arrow.visible, "en reposo sin flecha")
	b.free()
	for k in ["flechas", "jabalina", "hacha_arrojadiza", "cuchillo_arrojadizo", "daga", "lanza", "katana", "arco"]:
		var n := RM.build(k)
		h.ok(n != null and n.find_children("*", "MeshInstance3D", true, false).size() > 0, "modelo de %s" % k)
		n.free()
	h.ok(RM.flies_point_first("lanza") and RM.flies_point_first("flechas") and not RM.flies_point_first("hacha_arrojadiza"), "de punta / girando")
	h.eq(RM.bite("hacha"), Vector3.RIGHT, "el hacha muerde con el filo")
	h.ok(RM.point("lanza").y > 1.0 and RM.balance("lanza") < RM.point("lanza").y, "punta y equilibrio de la lanza")
	var V = load("res://scripts/game/projectile_visual.gd")
	var t: Transform3D = V.strike("flechas", Vector3(1, 2, 3), Vector3(0, -1, 0), Vector3.RIGHT, Vector3.UP)
	h.ok((t * RM.point("flechas")).is_equal_approx(Vector3(1, 2, 3)), "strike: la punta en el sitio")
	h.ok((t.basis * Vector3.UP).normalized().is_equal_approx(Vector3(0, -1, 0)), "strike: entrando por la punta")
	var ft: Transform3D = V.flight_transform({"vel": Vector3(0, 0, 5), "pos": Vector3.ZERO, "spin": 0.0, "ang": 0.0, "item": "flechas"})
	h.ok((ft.basis * Vector3.UP).is_equal_approx(Vector3(0, 0, 1)), "en vuelo apunta a lo largo de la velocidad")
