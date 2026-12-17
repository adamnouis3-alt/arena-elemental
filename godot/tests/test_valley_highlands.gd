extends SceneTree
const Land:=preload("res://landscape/valley_data.gd")
const Highland:=preload("res://landscape/valley_highland_sculpt.gd")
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
	var terrain:Node3D=game.valley_renderer
	var dressed:Node3D=terrain.highland_dressing
	check((dressed!=null)==Highland.enabled(),"la ladera se puede comparar sin cambiar la ruta base")
	if dressed!=null:
		var s:Dictionary=dressed.stats
		check(s.crestas==4 and s.afloramientos>=15 and s.cascajo>=180,"cuatro laderas con afloramientos y cascajo")
		check(s.pinos>=15 and s.arbustos+s.helechos+s.gramineas>=800,"pinos de distintas formas y cuatro laderas con flora")
		var n:=0
		for row:Dictionary in dressed.rocks:
			var p:Vector2=row.p
			for c:Dictionary in game.world.cols.near_cols(p.x,p.y):
				if c.t==&"valle_estrato" and c.x==p.x and c.z==p.y and c.y1>c.y0 and row.gap<=.004:
					n+=1
					break
		check(n==s.afloramientos,"colisiones bajo la roca real y bases enterradas")
		check(preload("res://landscape/valley_fauna.gd").baseline_intact(game.world),"población y arranque nativo intactos")
	if DisplayServer.get_name()!="headless":
		root.content_scale_size=Vector2i(1920,1080)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		game.hud.hide()
		game.hero.hide()
		game._apply_valley_light(1)
		await shot(game,Vector2(359.,-151.),Vector2(330.,-183.),2.7,"Ladera-oriental-del-valle")
		game._apply_valley_light(0)
		await shot(game,Vector2(570.,137.),Vector2(548.,107.),2.9,"Pinar-y-estratos-de-la-cresta")
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures>0 else 0)

func shot(game:Node3D,p:Vector2,at:Vector2,h:float,label:String) -> void:
	game.cam.fov=65.
	game.cam.look_at_from_position(Vector3(p.x,Land.ground(p.x,p.y)+h,p.y),Vector3(at.x,Land.ground(at.x,at.y)+1.4,at.y))
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	game.valley_renderer.meadow_grass.warm_view(game.cam)
	for j in 35: await process_frame
	await RenderingServer.frame_post_draw
	var dest:=ProjectSettings.globalize_path("user://"+label+".jpg")
	check(root.get_texture().get_image().save_jpg(dest,.94)==OK,"captura "+dest)

func check(ok:bool,label:String) -> void:
	print("LADERAS_QA ","OK " if ok else "FALLO ",label)
	if not ok: failures+=1
