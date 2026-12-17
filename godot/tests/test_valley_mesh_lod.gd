extends SceneTree
## LOD de mallas procedurales, sombra de copas de las arboledas y carga temprana de la fauna de la pradera.
## Sin ventana: ./godot-check --script res://tests/test_valley_mesh_lod.gd -- --valle
const MeshLod := preload("res://landscape/valley_mesh_lod.gd")
const Land := preload("res://landscape/valley_data.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print(("OK   " if ok else "FALLO ") + label)
	if not ok: failures += 1

func run() -> void:
	# 1) El cálculo en segundo plano da niveles más ligeros con índices válidos.
	var sphere := SphereMesh.new()
	sphere.radial_segments = 96
	sphere.rings = 48
	var arrays := sphere.get_mesh_arrays()
	var full: int = (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
	var job := {"surfaces": [arrays], "formats": [0], "out": []}
	MeshLod._build(job)
	check(job.out.size() == 1, "una superficie de salida por superficie de entrada")
	var lods: Dictionary = job.out[0].lods if job.out.size() == 1 else {}
	var verts: int = (job.out[0].arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() if job.out.size() == 1 else 0
	var smallest := full
	var valid := true
	for k in lods:
		var idx: PackedInt32Array = lods[k]
		smallest = mini(smallest, idx.size())
		valid = valid and idx.size() % 3 == 0 and idx.size() > 0
		for i in idx: valid = valid and i >= 0 and i < verts
	check(not lods.is_empty(), "genera niveles de detalle (%d)" % lods.size())
	check(valid, "índices de LOD dentro de la malla y en triángulos")
	check(smallest * 2 < full, "el nivel más ligero baja a menos de la mitad (%d de %d índices)" % [smallest, full])
	# 2) Sin ventana no se registra nada (las pruebas no pagan el cálculo).
	var before := MeshLod.jobs.size()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	MeshLod.remember(m, [arrays])
	check(MeshLod.jobs.size() == before, "sin ventana, remember no lanza trabajos")
	if not Land.requested():
		quit(failures)
		return
	# 3) Valle: copas con capa de solo sombra y fauna pedida durante la carga.
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var ecology: Node3D = game.valley_renderer.ecology
	var proxies := 0
	for g in ecology.get_children():
		if g is MultiMeshInstance3D and g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and g.visibility_range_end == 96.:
			proxies += 1
	if OS.get_cmdline_user_args().has("--sombra-copas-base"):
		check(proxies == 0, "comparador: sin capas de sombra de copa")
	else:
		check(proxies > 20, "las arboledas proyectan sombra de copa (%d capas)" % proxies)
	var fauna = game.valley_ambient_fauna
	if fauna != null and not OS.get_cmdline_user_args().has("--pradera-carga-base"):
		check(fauna._scenes.has("bruna"), "la vaca de la pradera se pide durante la carga, no al acercarse")
	quit(failures)
