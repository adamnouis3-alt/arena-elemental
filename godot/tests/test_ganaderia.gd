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
	print("GANADO_FALLOS ", fails)
	quit(1 if fails > 0 else 0)
