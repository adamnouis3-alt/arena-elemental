extends SceneTree
## Domar, ordeñar y atar al ganado del valle. Uso: godot --headless --path . --script res://tests/test_ganaderia.gd -- --valle
const Land := preload("res://landscape/valley_data.gd")
var fails := 0

func check(name: String, ok: bool) -> void:
	print(("GANADO_OK " if ok else "GANADO_FAIL ") + name)
	if not ok: fails += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	var L: Node3D = game.valley_livestock
	check("hay ganado", L != null)
	var w = game.world
	var home: Vector2 = L.herd_home(0)
	w.P.pos = Vector3(home.x + 6, Land.ground(home.x + 6, home.y), home.y)
	for i in 400:
		L.update_view(w.P.pos, w.P.pos + Vector3(0, 2, 0), true, 1.0 / 30.0)
	var a: Dictionary = L._herds[0].animals[0]
	check("la vaca está cargada", a != null)
	w.P.pos = a.pos + Vector3(1.5, 0, 0)
	a = L._nearest(w.P.pos, 3.4).a # la más cercana (el ganado se mueve)
	w.P.inv["bayas"] = 5
	check("aviso de doma", L.prompt().contains("Dar bayas"))
	for i in 3: L.key(KEY_E)
	check("vaca domada tras 3 bayas", a.tamed and L._own.has(a))
	check("bayas gastadas", int(w.P.inv.get("bayas", 0)) == 2)
	check("sin cubo no ordeña", not L.prompt().contains("[E] Ordeñar"))
	w.P.inv["cubo"] = 1
	check("con cubo se puede ordeñar", L.prompt().contains("[E] Ordeñar"))
	L.key(KEY_E)
	check("leche en el cubo", int(w.P.inv.get("cubo_leche", 0)) == 1 and int(w.P.inv.get("cubo", 0)) == 0)
	w.P.inv["cuerda"] = 1
	check("aviso de cuerda", L.prompt().contains("[H] Atar"))
	L.key(KEY_H)
	check("atada", a.leash and a.rope != null)
	var start: Vector3 = a.pos
	w.P.pos += Vector3(12, 0, 0)
	for i in 300:
		L.update_view(w.P.pos, w.P.pos + Vector3(0, 2, 0), true, 1.0 / 30.0)
	check("la vaca sigue al jugador", Vector2(a.pos.x - w.P.pos.x, a.pos.z - w.P.pos.z).length() < 6.5 and a.pos.distance_to(start) > 5.0)
	L.key(KEY_H)
	check("suelta", not a.leash and a.rope == null)
	# ---- lobo pastor y guardián
	var Mobs = load("res://scripts/sim/mobs.gd")
	var Pets = load("res://scripts/sim/pets.gd")
	var Coop = load("res://scripts/net/coop.gd")
	check("sin lobo no pastorea", L.key(KEY_COMMA) and L._herding == 0.0)
	w.P.pos = Vector3(home.x, Land.ground(home.x, home.y), home.y)
	var wolf: Dictionary = Mobs.mk_mob(w, "lobo", w.P.pos.x + 3, w.P.pos.z, null, {"lvl": 1, "rar": 0})
	Pets.tame_ent(w, wolf, Coop.my_net_id(w))
	Pets.add_pet(w, String(wolf.id), "lobo")
	check("hay un lobo domado", L._my_wolves().size() == 1)
	var far: Vector3 = w.P.pos
	for ang in range(0, 360, 20): # un punto a 40 m con todo el camino transitable
		var dv := Vector2.from_angle(deg_to_rad(float(ang))) * 40.0
		var okp := true
		for st in range(1, 9):
			var q := Vector2(w.P.pos.x, w.P.pos.z) + dv * (float(st) / 8.0)
			if not L.walkable(q, false): okp = false
		if okp:
			far = Vector3(w.P.pos.x + dv.x, Land.ground(w.P.pos.x + dv.x, w.P.pos.z + dv.y), w.P.pos.z + dv.y)
			break
	a.pos = far
	a.home = Vector2(far.x, far.z)
	var d0 := Vector2(a.pos.x - w.P.pos.x, a.pos.z - w.P.pos.z).length()
	L.key(KEY_COMMA)
	check("pastoreo activado", L._herding > 0.0)
	for i in 900:
		w.sim(1.0 / 30.0)
		L.update_view(w.P.pos, w.P.pos + Vector3(0, 2, 0), true, 1.0 / 30.0)
	var d1 := Vector2(a.pos.x - w.P.pos.x, a.pos.z - w.P.pos.z).length()
	print("GANADO_PASTOREO ", d0, " -> ", d1, " lobo=", wolf.pos, " pord=", wolf.get("pord"), " vaca=", a.pos, " ", a.state, " driven=", a.driven, " herding=", L._herding, " jugador=", w.P.pos)
	check("el lobo lleva al animal hacia el jugador", d1 < d0 - 10.0)
	var bear: Dictionary = Mobs.mk_mob(w, "oso", a.pos.x + 12, a.pos.z, null, {"lvl": 1, "rar": 0})
	for i in 20:
		L.update_view(w.P.pos, w.P.pos + Vector3(0, 2, 0), true, 0.1)
	check("el lobo defiende al ganado (ataca al oso)", String(wolf.get("pord", {}).get("o", "")) == "atq" and String(wolf.pord.tid) == String(bear.id))
	check("el animal huye del oso", float(a.scared) > 0.0 or a.state == "flee")
	var elf = game.planta_elf
	if elf != null and elf.loaded:
		elf.selected = true
		elf.visible = true
		var hp: Vector3 = L._hand_point(w.P.pos)
		var foot: Vector3 = elf.global_position # el modelo cuelga de este nodo; se compara con él, no con el jugador
		var dh := Vector2(hp.x - foot.x, hp.z - foot.z).length()
		check("la cuerda sale de la mano de la elfa (a %.2f m del cuerpo, %.2f m sobre el pie)" % [dh, hp.y - foot.y], dh < 1.2 and hp.y - foot.y > .3 and hp.y - foot.y < 1.8)
	else:
		print("GANADO_OMITIDO sin elfa cargada")
	print("GANADO_FALLOS ", fails)
	quit(1 if fails > 0 else 0)
