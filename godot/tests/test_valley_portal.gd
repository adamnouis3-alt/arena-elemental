extends SceneTree
## La Puerta del Valle (landscape/valley_portal.gd + plantas.gd). Uso:
## godot --headless --path . --script res://tests/test_valley_portal.gd -- --valle
const Gate := preload("res://landscape/valley_portal.gd")
const Plantas := preload("res://scripts/world/plantas.gd")
const Land := preload("res://landscape/valley_data.gd")
var bad := 0

func expect(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		push_error("PUERTA_TEST: " + what)
	else: print("PUERTA_TEST_PASS ", what)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	await process_frame
	game.ui.start_game()
	var w = game.world
	expect(Plantas.valley_on(), "la planta 1 es el valle")
	expect(Plantas.golem_at(1) == Gate.SITE, "el portal de la planta 1 está en La Puerta")
	var G: Dictionary = Plantas.golem(w)
	expect(not G.is_empty() and is_equal_approx(float(G.x), Gate.SITE.x) and int(G.to) == 2, "La Puerta lleva a la planta 2")
	expect(game.get_node_or_null("LaPuerta") != null or DisplayServer.get_name() == "headless", "La Puerta se dibuja con ventana")
	# estrado transitable y pilares sólidos
	var top: float = Gate.base_y() + Gate.DAIS_TOP
	expect(absf(w.ground_at(Gate.SITE.x + 1.8, Gate.SITE.y - 1.8, top + 1.0) - top) < 0.05, "se pisa el estrado")
	var fwd := Vector2(sin(Gate.YAW), cos(Gate.YAW))
	var side := Vector2(cos(Gate.YAW), -sin(Gate.YAW))
	var pil: Vector2 = Gate.SITE + fwd * Gate.ARCH_Z + side * (Gate.GAP * 0.5 + Gate.PIL.x * 0.5)
	var pushed: Vector2 = w.cols.push_out_xz(pil.x + 0.1, pil.y, 0.4, top)
	expect(pushed.distance_to(pil) > 0.9, "los pilares empujan al jugador")
	var gp: Vector2 = Gate.SITE + fwd * Gate.GOLEM_Z
	expect(w.cols.push_out_xz(gp.x, gp.y + 0.1, 0.4, top).distance_to(gp) > 1.2, "el gólem es sólido")
	# delante de La Puerta: aparece la indicación y [E] pide el viaje
	var P = w.P
	var near := Gate.SITE + fwd * 4.0
	P.pos = Vector3(near.x, top, near.y)
	expect(Plantas.near_golem(w) and Plantas.prompt(w).contains("Planta 2"), "indicación [E] junto a La Puerta")
	expect(Plantas.use(w) and int(w.get_meta("travel_to", 0)) == 2, "[E] pide el viaje a la planta 2")
	w.remove_meta("travel_to")
	var far := Gate.SITE + fwd * 12.0
	P.pos = Vector3(far.x, Land.ground(far.x, far.y), far.y)
	expect(Plantas.prompt(w) == "", "lejos no hay indicación")
	# al volver de la planta 2 se llega delante del estrado, no encima de los pilares ni del gólem
	var tmp := "user://test-puerta-llegada.json"
	var dst: Dictionary = Plantas.carry({"lvl": 3}, tmp)
	var arrive := Vector2(float(dst.pos[0]), float(dst.pos[2]))
	# (carry escribe en una ruta que no es de ninguna planta: _to_planta da 1)
	expect(arrive.distance_to(Gate.SITE) > Gate.DAIS_R + 1.0 and arrive.distance_to(Gate.SITE) < Plantas.USE_R + 4.0, "llegada delante de La Puerta")
	expect((arrive - Gate.SITE).dot(fwd) > 0.0, "la llegada queda del lado del inicio")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	# la hierba no crece en el estrado
	var Grass = load("res://landscape/valley_grassland.gd")
	expect(not Grass.tread_open(Gate.SITE) and Grass.tread_open(Gate.SITE + Vector2(20, 0)), "sin hierba encima de las losas")
	# la pose del gólem sube los puños por encima de la cabeza
	var rig = (load("res://assets/golem/golem.glb") as PackedScene).instantiate()
	root.add_child(rig)
	var sk: Skeleton3D = rig.find_children("*", "Skeleton3D", true, false)[0]
	Gate.atlas_pose(sk)
	var head_y: float = sk.get_bone_global_pose(sk.find_bone("head")).origin.y
	var hl: Vector3 = sk.get_bone_global_pose(sk.find_bone("hand_L")).origin
	var hr: Vector3 = sk.get_bone_global_pose(sk.find_bone("hand_R")).origin
	expect(hl.y > head_y + 0.5 and hr.y > head_y + 0.5, "los puños sostienen el mundo por encima de la cabeza")
	expect(absf(hl.y - Gate.HANDS_Y) < 0.08 and absf(hr.y - Gate.HANDS_Y) < 0.08, "el IK llega a la altura de las manos")
	rig.queue_free()
	print("PUERTA_TEST fallos=", bad)
	quit(1 if bad > 0 else 0)
