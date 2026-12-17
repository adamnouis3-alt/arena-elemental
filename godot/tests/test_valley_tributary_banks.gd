extends SceneTree
const Banks:=preload("res://landscape/valley_tributary_banks.gd")
const River:=preload("res://landscape/valley_tributary.gd")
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
	var banks:Node3D=game.valley_renderer.tributary_banks
	var water:MeshInstance3D=game.valley_renderer.tributary_mesh
	check(water!=null and water.mesh.get_faces().size()==2890*3,"inalterada la lámina del afluente")
	if Banks.enabled():
		check(banks!=null,"la escena normal instala las orillas")
		if is_instance_valid(banks): _check_dressing(banks,game)
	else:
		check(banks==null,"el modo A/B desactiva solo la orilla nueva")
	if DisplayServer.get_name()!="headless":
		root.content_scale_size=Vector2i(1920,1080)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		game.hero.hide()
		game.hud.hide()
		game._apply_valley_light(1)
		await _photo(game,"Orilla-de-la-Umbria",Vector2(611.1,354.1),Vector2(605.4,333.4),.84)
		await _photo(game,"Afluente-entre-pinos",Vector2(614.5,367.4),Vector2(609.,337.),1.8)
		await _photo(game,"Orilla-del-manantial",Vector2(609.7,384.3),Vector2(603.,366.),.85)
	game.queue_free()
	await process_frame
	quit(1 if failures>0 else 0)

func _check_dressing(banks:Node3D,game:Node3D) -> void:
	var w=game.world
	var rocks:Array[Dictionary]=[]
	var pines:Array[Dictionary]=[]
	var route_clear:=true
	for row in River.sections():
		# Jugador de pie y nadador, sin solapes nuevos en el eje y sus dos flancos interiores.
		var p:=Vector2(row.x,row.y)
		for dx:float in [-.95,0.,.95]:
			var q:=p+Vector2(dx,0.)
			var y:=Land.ground(q.x,q.y)
			route_clear=route_clear and not w.cols.blocked(q.x,q.y,.37,y)
	for rock:Dictionary in banks.large:
		var p:Vector2=rock.p
		for col:Dictionary in w.cols.near_cols(p.x,p.y):
			if col.t==&"roca_afluente" and absf(col.x-p.x)<.001 and absf(col.z-p.y)<.001:
				if absf(col.r-rock.r)<.001 and absf(col.y0-rock.y0)<.001 and absf(col.y1-rock.y1)<.001:
					rocks.append(col)
				break
	for tree:Vector3 in banks.trees:
		for col:Dictionary in w.cols.near_cols(tree.x,tree.y):
			if col.t=="pino_afluente" and absf(col.x-tree.x)<.001 and absf(col.z-tree.y)<.001:
				pines.append(col)
				break
	var dry:=true
	var roots_fitted:=true
	for mark:Dictionary in banks.marks:
		var p:Vector2=mark.p
		dry=dry and Land.raw(p.x,p.y,1)<.021 and Banks.ground_margin(p)>-.16
		roots_fitted=roots_fitted and absf(Land.raw(p.x,p.y)-float(mark.y))<=.026
	check(banks.stats.bloques>=10 and banks.stats.bloques==rocks.size(),"más de 10 rocas grandes con colisión ajustada a sus mallas")
	check(banks.stats.grava>=200 and banks.stats.cantos>=105,"cantos rodados y grava fina distinguen la ribera")
	check(banks.stats.pinos>=6 and banks.stats.pinos==pines.size(),"pinos 3D con tronco sólido")
	check(banks.stats.juncos>=30 and banks.stats.helechos>=18 and banks.stats.hierbas>=100,"tres estratos de vegetación presentes")
	check(route_clear,"eje del afluente y paso interior siguen libres")
	check(dry and roots_fitted and banks.max_gap<=.005,"raíces y base de piedras apoyadas; cauce profundo y caminos despejados")
	print("AFLUENTE_ORILLAS_TEST cotas=",banks.stats," rocas_colision=",rocks.size()," pinos_colision=",pines.size()," max_gap=",banks.max_gap)

func _photo(game:Node3D,label:String,from:Vector2,target:Vector2,h:float) -> void:
	var level:=River.profile(from).x
	var eye:=Vector3(from.x,maxf(Land.ground(from.x,from.y)+h,level+.76),from.y)
	var aim:=Vector3(target.x,River.profile(target).x+.25,target.y)
	game.cam.look_at_from_position(eye,aim)
	game.cam.fov=65.
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	if game.valley_renderer.meadow_grass!=null:
		game.valley_renderer.meadow_grass.warm_view(game.cam)
	for i in 45:
		game._sync_creatures(.017)
		await process_frame
	await RenderingServer.frame_post_draw
	var filename:=ProjectSettings.globalize_path("user://"+label+".jpg")
	print("AFLUENTE_ORILLAS_FOTO ",root.get_texture().get_image().save_jpg(filename,.94)," ",filename)

func check(ok:bool,label:String) -> void:
	print("AFLUENTE_ORILLAS_QA ","OK " if ok else "FALLO ",label)
	if not ok: failures+=1
