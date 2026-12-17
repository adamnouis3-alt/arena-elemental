## Plantas del mundo (plantas.gd, plantas/planta2.gd): terreno propio por planta, la planta 1 intacta,
## generación y simulación de la planta 2, gólem del portal ([E], aviso, colisión), paso del jugador de una
## partida a otra y la escena principal arrancando en la planta 2. Deja siempre Terrain.planta = 1.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Plantas := preload("res://scripts/world/plantas.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Admin := preload("res://scripts/sim/admin.gd")

const PTS := [Vector2(80, 40), Vector2(-150, 90), Vector2(200, -210), Vector2(-60, -260), Vector2(10, 120)]


func run(h) -> void:
	Terrain.planta = 1
	_terrain(h)
	_world2(h)
	_golem(h)
	_carry(h)
	_admin(h)
	_scene(h)
	Terrain.planta = 1
	Plantas.arriving = 0
	h.finished = true


func _terrain(h) -> void:
	var h1: Array = PTS.map(func(p): return Terrain.height(p.x, p.y))
	Terrain.planta = 2
	var h2: Array = PTS.map(func(p): return Terrain.height(p.x, p.y))
	var diff := 0
	for i in PTS.size():
		if absf(float(h1[i]) - float(h2[i])) > 0.5:
			diff += 1
	h.ok(diff >= 4, "la planta 2 tiene otro terreno (%d de %d puntos distintos)" % [diff, PTS.size()])
	h.near(Terrain.ground(3, 4), Terrain.PLAZA_Y, 1e-6, "planta 2: plaza plana en el centro")
	var P2 = Terrain.Planta2
	h.eq(Terrain.S, 640.0, "planta 2: el mapa mide 640 m, como la planta 1")
	h.ok(Terrain.height(300, -300) > 20 and Terrain.height(-300, 300) > 20, "planta 2: el borde del mapa sube (no hay mar)")
	for c in P2.CITIES:
		h.near(Terrain.height(float(c.x), float(c.z)), float(c.y), 1e-6, "planta 2: ciudad %s llana" % c.clan)
	h.eq(P2.region_name(180, 70), "Ciudad del Clan del Este", "planta 2: ciudad del este")
	h.eq(P2.region_name(-180, 70), "Ciudad del Clan del Oeste", "planta 2: ciudad del oeste")
	h.eq(P2.region_name(0, -170), "Ciudad del Clan del Norte", "planta 2: ciudad del norte")
	h.eq(P2.region_name(0, 100), "", "planta 2: fuera de las murallas no hay región")
	var odd := 0
	for i in 400:
		var x := -300.0 + (i % 20) * 30.0
		var z := -300.0 + int(i / 20) * 30.0
		odd += 1 if Terrain.biome(x, z) != "pradera" else 0
	h.eq(odd, 0, "planta 2: solo pradera, sin tundra ni desierto")
	Terrain.planta = 1
	for i in PTS.size():
		h.near(Terrain.height(PTS[i].x, PTS[i].y), float(h1[i]), 1e-9, "volver a la planta 1 deja su terreno igual (%d)" % i)


func _world2(h) -> void:
	Terrain.planta = 2
	var w = World.new(Plantas.seed_of(2), true)
	load("res://scripts/world/plantas/planta2.gd").strip(w) # sin criaturas ni estructuras de la planta 1
	load("res://scripts/world/plantas/planta2.gd").place(w)
	Plantas.place(w)
	h.ok(w.trees.size() > 400, "planta 2: árboles generados (%d)" % w.trees.size())
	h.eq(w.ents.size(), 0, "planta 2: sin criaturas")
	h.ok(w.camps.is_empty() and w.lairs.is_empty() and w.ruins.is_empty() and w.chests.is_empty() and w.village == null, "planta 2: sin campamentos, guaridas, ruinas, cofres ni aldea")
	h.ok(not Plantas.golem(w).is_empty(), "planta 2: portal colocado")
	h.eq(int(Plantas.golem(w).to), 1, "desde la última planta el portal lleva a la 1")
	# un rato de simulación: no aparece ninguna criatura
	w.P.pos = Vector3(60, w.ground_at(60, 30, 50), 30)
	for i in 600:
		w.sim(1.0 / 60.0)
	h.eq(w.ents.size(), 0, "planta 2: la simulación corre y no aparece ninguna criatura")
	Terrain.planta = 1


func _golem(h) -> void:
	var w = World.new(Plantas.seed_of(1), false)
	Plantas.place(w)
	var G := Plantas.golem(w)
	h.eq(int(G.to), 2, "planta 1: el gólem lleva a la 2")
	var gp := Plantas.golem_at(1) # planta 1: al norte del monumento de la plaza
	h.ok(gp != Vector2.ZERO and gp.length() > 4.6 + Plantas.GOLEM_R + 1.0, "planta 1: el gólem no pisa el monumento del centro")
	h.ok(w.cols.blocked(gp.x, gp.y, 0.5), "el gólem tiene colisión")
	w.P.pos = Vector3(gp.x, Terrain.PLAZA_Y, gp.y + 20)
	h.eq(Plantas.prompt(w), "", "lejos del gólem no hay aviso")
	w.interact()
	h.ok(not w.has_meta("travel_to"), "lejos, [E] no viaja")
	w.P.pos = Vector3(gp.x, Terrain.PLAZA_Y, gp.y + 3.5)
	h.ok(Plantas.prompt(w).contains("Planta 2"), "cerca: «%s»" % Plantas.prompt(w))
	w.interact()
	h.eq(int(w.get_meta("travel_to", 0)), 2, "[E] junto al gólem pide ir a la planta 2")


func _carry(h) -> void:
	var path := "user://test-planta-carry.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"builds": [{"k": 1}], "lvl": 3, "pos": [100, 5, 100], "chest": {"2": 1}}))
	f.close()
	var from := {"lvl": 40, "xp": 12, "inv": {"madera": 7}, "eq": {"arma": "katana"}, "builds": [], "pos": [9, 9, 9], "spawn": [1, 2, 3]}
	var d: Dictionary = Plantas.carry(from, path)
	h.eq(int(d.lvl), 40, "el nivel viaja contigo")
	h.eq(int(d.inv.madera), 7, "el inventario viaja contigo")
	h.eq(String(d.eq.arma), "katana", "el equipo viaja contigo")
	h.eq(d.builds.size(), 1, "las construcciones se quedan en su planta")
	h.ok(d.has("chest") and not d.has("spawn"), "cofres y cama no viajan")
	h.near(float(d.pos[2]), Plantas.golem_at(1).y + 8.0, 1e-6, "llegas junto al gólem")
	var back = JSON.parse_string(FileAccess.get_file_as_string(path))
	h.eq(int(back.lvl), 40, "la partida de llegada queda escrita")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	h.eq(Plantas.save_path(1), "user://mundo-save-v2.json", "la planta 1 sigue en la partida de siempre")
	h.eq(Plantas.save_path(2), "user://mundo-save-v2-planta2.json", "la planta 2 tiene su propia partida")


func _admin(h) -> void:
	var w = World.new(Plantas.seed_of(1), false)
	Admin.run_cmd(w, "/planta 7")
	h.ok(not w.has_meta("travel_to"), "/planta con una planta que no existe no viaja")
	Admin.run_cmd(w, "/planta 2")
	h.eq(int(w.get_meta("travel_to", 0)), 2, "/planta 2 pide el viaje")


func _scene(h) -> void:
	Plantas.arriving = 2
	var main = load("res://scenes/main.tscn").instantiate()
	h.tree.root.add_child(main)
	h.eq(Terrain.planta, 2, "la escena arranca en la planta de llegada")
	main.finish_terrain(true)
	main.finish_world(true)
	h.ok(main.world.generated, "planta 2: mundo generado en la escena")
	h.eq(Plantas.arriving, 0, "la llegada se consume")
	h.ok(main.ui.started, "al llegar por el gólem se juega sin pasar por el menú")
	h.ok(main.get_node_or_null("TeleportPortal") != null, "el teletransporte está en la escena")
	if main.terrain_node:
		var verts: PackedVector3Array = main.terrain_node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var v: Vector3 = verts[257 * 60 + 200]
		h.near(v.y, Terrain.height(v.x, v.z), 1e-3, "la malla del terreno es la de la planta 2")
	for i in 30:
		main._process(1.0 / 60.0)
	h.ok(main.world.T > 0.0, "planta 2: la escena simula")
	# jugando solo la escena tiene coop.gd creado (sin sala): el gólem tiene que funcionar igual
	main.world.P.pos = Vector3(0, Terrain.PLAZA_Y, 3.5)
	main.world.interact()
	h.eq(int(main.world.get_meta("travel_to", 0)), 1, "jugando solo, [E] junto al gólem viaja (no es una sala)")
	main.world.remove_meta("travel_to")
	main.queue_free()
	Terrain.planta = 1
