extends SceneTree
const Layer:=preload("res://landscape/valley_understory.gd")
const Grass:=preload("res://landscape/valley_grassland.gd")
const Land:=preload("res://landscape/valley_data.gd")
var failures:=0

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
	var safe:=true
	for p:Vector2 in [Vector2(102,385),Vector2(339,376),Vector2(-345,126),Vector2(-279,146),Vector2(-260,185)]:
		var plan:=Layer.plan(Layer.key_at(p),Grass,true)
		counts.append(plan.size())
		for pose in plan:
			var root_pos:=pose.origin
			safe=safe and Grass.eligible(Vector2(root_pos.x,root_pos.z))
			safe=safe and absf(root_pos.y-Land.raw(root_pos.x,root_pos.z)+.016)<.002
	check(safe,"raíces ancladas: sin senderos, agua ni pendientes abruptas")
	check(counts[0]>500 and counts[1]>500,"el tapiz rellena las dos praderas")
	check(counts[2]>counts[3],"el interior del bosque conserva suelo visible")
	var starter:=Layer.key_at(Vector2(102,385))
	check(Layer.plan(starter,Grass,true)==Layer.plan(starter,Grass,true),"regeneración determinista")
	check(preload("res://landscape/valley_fauna.gd").baseline_intact(game.world) and game.world.cols.caves.is_empty(),"tapiz no altera la población aprobada ni las cuevas")
	print("SUELO_CONTEO ",counts)
	if DisplayServer.get_name()!="headless":
		root.content_scale_size=Vector2i(1920,1080)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		game.hud.hide()
		game.hero.hide()
		game._apply_valley_light(0)
		await shot(game,"Pradera-suelo-nuevo",Vector2(97,395),Vector2(102,380),1.27,1.21)
		await shot(game,"Borde-del-bosque",Vector2(-334,162),Vector2(-311,151),1.48,1.05)
	quit(1 if failures>0 else 0)

func shot(game:Node3D,label:String,from:Vector2,to:Vector2,h:float,aim:float) -> void:
	game.cam.look_at_from_position(point(from,h),point(to,aim))
	game.cam.fov=65.
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	var grass:Node3D=game.valley_renderer.meadow_grass
	grass.warm_view(game.cam)
	if grass.understory!=null:
		check(grass.understory.tiles.size()<=81,"sectores próximos acotados")
	for i in 35:
		game._sync_creatures(.017)
		await process_frame
	await RenderingServer.frame_post_draw
	var filename:=ProjectSettings.globalize_path("user://"+label+".jpg")
	print("SUELO_FOTO ",root.get_texture().get_image().save_jpg(filename,.94)," ",filename)

func point(p:Vector2,h:float) -> Vector3:
	return Vector3(p.x,Land.ground(p.x,p.y)+h,p.y)

func check(ok:bool,label:String) -> void:
	print("SUELO_QA ","OK " if ok else "FALLO ",label)
	if not ok: failures+=1
