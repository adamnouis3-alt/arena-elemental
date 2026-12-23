extends SceneTree
const Fall := preload("res://landscape/valley_leaf_fall.gd")
const Assets := preload("res://landscape/ecology_assets.gd")
const Land := preload("res://landscape/valley_data.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var ecology: Node3D = game.valley_renderer.ecology
	var fall: Fall = ecology.leaf_fall
	if OS.get_cmdline_user_args().has("--hojas-caida-base"):
		check(fall==null and not ecology.leaf_sites.is_empty(),"comparador sin hojas dinámicas; mantillo original conservado")
		quit(failures)
		return
	fall.set_process(false)
	var found: Dictionary = {}
	var delta := INF
	var valid_oaks := true
	var core := 0
	for row: Dictionary in ecology.leaf_sources:
		var pose: Transform3D = row.pose
		var d := Vector2(pose.origin.x,pose.origin.z).distance_to(Vector2(-39.,328.))
		if d<delta:
			delta=d
			found=row
		valid_oaks=valid_oaks and row.tree.kind<3 and row.points.size()>=32 and row.axes.size()==row.points.size()
		if row.tree.has("bosque"): core+=1
	check(valid_oaks and ecology.leaf_sources.size()>90 and core>0,"sólo encinas y modelos reales de los bosques y arboledas")
	var original := Assets.oak(13601,1.37,1.05,true)
	var vertices: PackedVector3Array = original.canopy.get_faces()
	var ok := true
	for p: Vector3 in original.fall_leaves:
		var exact := false
		for vertex: Vector3 in vertices:
			# The oval mesh adds its hub .056 times the leaf length above this origin.
			if vertex.distance_squared_to(p)<.000101:
				exact=true
				break
		ok=ok and exact
	check(found.tree.has("veterano") and original.fall_leaves==found.points and ok,
		"anclas derivadas de la encina tallada, a <1cm de sus vértices")
	check(fall.multimesh.instance_count==Fall.GALE_LIMIT and fall.render.cast_shadow==0 and fall.get_child_count()==1,
		"un solo lote multimesh sin sombras individuales")
	var leaf := fall.attach(found,0)
	var tree_pose: Transform3D = found.pose
	var point: Vector3 = found.points[0]
	check(leaf!=null and leaf.pos.is_equal_approx(tree_pose*point),"la primera posición es exactamente la hoja original transformada")
	for i in range(19): fall.simulate(leaf,Fall.STEP,Vector2(.8,.3),true)
	check(leaf.phase==Fall.Phase.HELD and leaf.pos.is_equal_approx(leaf.anchor),"sujeta y en orientación variable antes de soltarse")
	while leaf.phase==Fall.Phase.HELD: fall.simulate(leaf,Fall.STEP,Vector2(.8,.3),true)
	var first_y := leaf.vel.y
	for i in range(8): fall.simulate(leaf,Fall.STEP,Vector2(.8,.3),true)
	var fast_y := leaf.vel.y
	check(first_y>fast_y and fast_y<-.9 and leaf.pos.y<leaf.anchor.y-.04,"aceleración gravitatoria medible tras soltar")
	var air_ticks := 8
	var clear := true
	while leaf.phase==Fall.Phase.AIR and air_ticks<900:
		clear=clear and leaf.pos.y>Land.raw(leaf.pos.x,leaf.pos.z)
		fall.simulate(leaf,Fall.STEP,Vector2(.8,.3),true)
		air_ticks+=1
	var rest := leaf.pos
	var second_test := Vector3(rest.x-.033,0.,rest.z)
	var first_test := Vector3(rest.x+.033,0.,rest.z)
	first_test.y=Land.raw(first_test.x,first_test.z)
	second_test.y=Land.raw(second_test.x,second_test.z)
	check(clear and leaf.phase==Fall.Phase.REST and absf(rest.y-Land.raw(rest.x,rest.z)-Fall.FLOOR_OFFSET)<.0001
		and absf(leaf.basis.y.dot((first_test-second_test).normalized()))<.08,
		"colisión con el suelo original e inclinación tangente a la pendiente")
	for i in 145: fall.simulate(leaf,Fall.STEP,Vector2(.8,.3),false)
	check(leaf.pos==rest and leaf.vel==Vector3.ZERO and leaf.alpha==1. and leaf.age>2.,
		"permanece inmóvil y visible sin desvanecerse los primeros 2.4 segundos")
	var survives := true
	for i in 60:
		survives=fall.simulate(leaf,Fall.STEP,Vector2(.8,.3),false)
		if not survives: break
	check(not survives and leaf.age>=Fall.REST_MIN,"se retira fuera de cámara sólo después de reposar")
	leaf.age=Fall.REST_MAX-.40
	check(fall.simulate(leaf,Fall.STEP,Vector2(.8,.3),true) and leaf.alpha>0. and leaf.alpha<1.,
		"desvanecimiento por tiempo incluso si sigue dentro de cámara")
	for i in range(95): fall.attach(found,i%found.points.size())
	check(fall.leaves.size()==Fall.LIMIT,"límite estricto de 32 hojas")
	fall.gale=1.
	for i in range(40): fall.attach(found,i%found.points.size())
	check(fall.limit()==Fall.GALE_LIMIT and fall.leaves.size()>=Fall.LIMIT,"con temporal caben más hojas")
	fall.gale=0.
	fall.advance(Fall.STEP,Vector3(1200.,500.,1200.),Vector2.RIGHT)
	check(fall.leaves.is_empty() and fall.candidates.is_empty(),"desactivación lejos de encinas")
	var eye := Vector3(tree_pose.origin.x+7.5,tree_pose.origin.y+4.,tree_pose.origin.z+7.5)
	print("HOJAS_QA DATOS encinas=",ecology.leaf_sources.size()," bosque=",core," árbol=",tree_pose.origin,
		" ancla=",leaf.anchor," suelo=",rest," duración aire=",float(air_ticks)/60.," velocidad inicial=",first_y,
		" velocidad tras .133s=",fast_y," cámara_juego=",eye-Vector3.UP*Land.WATER_LEVEL)
	if DisplayServer.get_name()!="headless" and OS.get_cmdline_user_args().has("--foto-hojas"):
		await capture_fall(game,fall,found)
	quit(failures)

func capture_fall(game: Node3D, fall: Fall, source: Dictionary) -> void:
	root.content_scale_size=Vector2i(1280,720)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	game.hud.hide()
	game.hero.hide()
	fall.leaves.clear()
	fall.rng.seed=618315
	var central := fall.attach(source,0)
	var pos := central.anchor-float(Land.WATER_LEVEL)*Vector3.UP
	var aim := pos-Vector3.UP*2.7
	var eye := aim+Vector3(4.0,-.8,6.6)
	game.cam.fov=52.
	game.cam.look_at_from_position(eye,aim)
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	game.valley_renderer.meadow_grass.warm_view(game.cam)
	var path := ProjectSettings.globalize_path("user://Hojas")
	DirAccess.make_dir_recursive_absolute(path)
	# Real source and simulation, fixed-clock exposure for a reproducible 30 fps sequence.
	for frame in range(150):
		for tick in range(2):
			fall.simulate(central,Fall.STEP,Vector2(.8,.3),true)
		fall.present(fall.to_local(eye))
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(path+"/%04d.jpg"%frame,.94)
	print("HOJAS_CAPTURA ",path)

func check(ok: bool, label: String) -> void:
	print("HOJAS_QA ","OK " if ok else "FALLO ",label)
	if not ok: failures+=1
