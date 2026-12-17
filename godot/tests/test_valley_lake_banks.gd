extends SceneTree
const Banks:=preload("res://landscape/valley_lake_banks.gd")
const Land:=preload("res://landscape/valley_data.gd")
var failures:=0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var banks:Node3D=game.valley_renderer.lake_banks
	check(banks!=null and game.valley_renderer.lake_mesh!=null,"lago y ribera presentes en la entrada normal")
	if banks==null:
		quit(1)
		return
	if OS.get_cmdline_user_args().has("--aliso-sotobosque-base"):
		check(banks.mid_roots.is_empty() and banks.mid_stats.lotes==0 and banks.stats.juncos>0,
			"el modo base quita sólo el sotobosque del fondo, no la ribera")
		quit(1 if failures>0 else 0)
		return
	var ridge:=0
	var sides:=0
	var stable:=true
	var min_gap:=INF
	for root_position:Vector3 in banks.mid_roots:
		var point:=Vector2(root_position.x,root_position.z)
		var walk_gap:=Banks.approach_gap(point)
		stable=stable and absf(root_position.y-Land.raw(point.x,point.y)+.035)<.001 and Banks.hillside_ok(point,.44)
		min_gap=minf(min_gap,walk_gap)
		if point.x>-176. and point.x<-28. and point.y>296. and point.y<341.:
			ridge+=1
		else:
			sides+=1
	check(banks.mid_stats.arbustos>95 and banks.mid_stats.helechos>95 and banks.mid_stats.hierbas>330,
		"tres especies de cobertura visibles y suficientes")
	check(ridge>320 and sides>100,"los claros de fondo y los hombros laterales reciben cobertura")
	check(stable and min_gap>3.54,"raíces bien puestas, sin inundar, invadir el sendero ni el acceso")
	check(banks.mid_stats.lotes<=9 and banks.mid_stats["triángulos"]<280000,
		"coste acotado: hasta 9 lotes y sin sombras nuevas")
	print("LAGO_SOTOBOSQUE_QA_METRICAS ",banks.mid_stats," loma=",ridge," lados=",sides," paso_minimo=",snappedf(min_gap,.01))
	game.queue_free()
	await process_frame
	quit(1 if failures>0 else 0)

func check(ok:bool,label:String) -> void:
	print("LAGO_SOTOBOSQUE_QA ","OK " if ok else "FALLO ",label)
	if not ok: failures+=1
