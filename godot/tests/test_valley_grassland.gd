extends SceneTree
const Grass:=preload("res://landscape/valley_grassland.gd")
const Land:=preload("res://landscape/valley_data.gd")
var bad:=0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var counts:=PackedInt32Array()
	var before:=PackedInt32Array()
	var by_kind:=PackedInt32Array([0,0,0])
	var safe:=true
	var locations: Array[Vector2] = [Grass.HORSES_VADO,Grass.HORSES_ESTE,Vector2(-515,168),
		Vector2(-210,182),Vector2(423,110),Vector2(-501,-179),Vector2(113,-372)]
	for place in locations:
		var plan:=Grass.plan_cell(Grass.cell_of(place))
		var count:=0
		var old_count:=0
		for batch in Grass.plan_cell(Grass.cell_of(place),false):
			old_count+=batch.size()
		before.append(old_count)
		for kind in plan.size():
			by_kind[kind]+=plan[kind].size()
			for pose:Transform3D in plan[kind]:
				count+=1
				var p:=pose.origin
				safe=safe and Grass.eligible(Vector2(p.x,p.z))
				safe=safe and absf(p.y-(Land.raw(p.x,p.z)-.026))<.002
		counts.append(count)
	var n:=Grass.cell_of(Grass.HORSES_VADO)
	check(Grass.plan_cell(n)==Grass.plan_cell(n),"cada sector vuelve a crecer en el mismo sitio")
	check(safe,"raíces asentadas; no se siembra en agua, caminos o roca expuesta")
	check(counts[0]>420 and counts[1]>420,"densidad prioritaria en las dos praderas")
	check(counts[0]>before[0]*1.3 and counts[1]>before[1]*1.3,"las dos praderas ganan más de un 30% de matas")
	var grown:=0
	for i in range(2,counts.size()):
		if counts[i]>before[i]*1.2: grown+=1
	check(grown>=4 and by_kind[0]>0 and by_kind[1]>0 and by_kind[2]>0,"más densidad en distintos paisajes y las tres coberturas aparecen")
	var simplified:=true
	for kind in Grass.VARIETIES:
		var near:=Grass.species(kind,true).surface_get_arrays(0)
		var far:=Grass.species(kind,false).surface_get_arrays(0)
		simplified=simplified and near[Mesh.ARRAY_INDEX].size()>far[Mesh.ARRAY_INDEX].size() and far[Mesh.ARRAY_INDEX].size()>=72
	check(simplified,"cada variedad es geometría 3D con malla más ligera en distancia")
	var distributed:=0
	for i in range(2,counts.size()):
		if counts[i]>=40: distributed+=1
	check(distributed>=4,"hay hierba en laderas, claros y rincones separados del mapa")
	check(preload("res://landscape/valley_fauna.gd").baseline_intact(game.world) and game.world.cols.caves.is_empty(),"hierba no altera la población aprobada ni las cuevas")
	print("HIERBA_SECTORES ",counts," antes=",before," por_variedad=",by_kind)
	if DisplayServer.get_name()!="headless":
		root.content_scale_size=Vector2i(1920,1080) if OS.get_cmdline_user_args().has("--foto-hierba-hd") else Vector2i(1280,720)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		game.hud.hide()
		game.hero.hide()
		game._apply_valley_light(0)
		var fauna:Array=game.world.ents.filter(func(o): return o.get("herd","")=="valle_pradera_del_vado")
		var center:=Vector2.ZERO
		for o in fauna: center+=Vector2(o.pos.x,o.pos.z)
		center/=float(fauna.size())
		await photo(game,"Pradera-del-vado",center+Vector2(-5.4,11.0),center,1.63,1.22,false)
		if OS.get_cmdline_user_args().has("--foto-hierba-hd"):
			await photo(game,"Hierba-a-ras-del-suelo",center+Vector2(-7.3,12.8),center,0.52,1.08,false)
		var far:Array=game.world.ents.filter(func(o): return o.get("herd","")=="valle_pradera")
		center=Vector2.ZERO
		for o in far: center+=Vector2(o.pos.x,o.pos.z)
		center/=float(far.size())
		await photo(game,"Pastos-del-este",center+Vector2(-10.5,8.5),center,1.7,1.20,false)
		await photo(game,"Claro-occidental",Vector2(-264,121),Vector2(-252,100),1.74,2.25,false)
	quit(1 if bad>0 else 0)

func photo(game:Node3D,label:String,from:Vector2,target:Vector2,eye:float,aim:float,pair:bool) -> void:
	var meadow:Node3D=game.valley_renderer.meadow_grass
	game.cam.look_at_from_position(point(from,eye),point(target,aim))
	game.cam.fov=65.
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	meadow.warm_view(game.cam)
	check(meadow.sectors.size()<=80,"los sectores de hierba cercanos tienen un límite")
	for i in range(24):
		game._sync_creatures(.017)
		await process_frame
	await save(label)
	if pair:
		meadow.hide()
		await save(label+"-sin-hierba-nueva")
		meadow.show()

func save(label:String) -> void:
	for i in range(14): await process_frame
	await RenderingServer.frame_post_draw
	var filename:=ProjectSettings.globalize_path("user://"+label+".jpg")
	print("HIERBA_FOTO ",root.get_texture().get_image().save_jpg(filename,.94)," ",filename)

func point(p:Vector2,h:float) -> Vector3:
	return Vector3(p.x,Land.ground(p.x,p.y)+h,p.y)

func check(ok:bool,label:String) -> void:
	print("HIERBA_QA ","OK " if ok else "FALLO ",label)
	if not ok: bad+=1
