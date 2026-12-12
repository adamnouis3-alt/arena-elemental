extends SceneTree
const Data:=preload("res://landscape/valley_data.gd")

func _initialize() -> void:
	call_deferred("run_test")

func run_test() -> void:
	var game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	await process_frame
	game.ui.start_game()
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=160
	var scout:=Camera3D.new()
	scout.far=1950.
	scout.fov=61.
	game.add_child(scout)
	scout.make_current()
	var tag:="poza" if Data.plunge_pool else "base"
	scout.look_at_from_position(Vector3(-11.,107.8,-304.),Vector3(-36.0,98.8,-329.))
	game._apply_valley_light(1)
	for i in 117: await process_frame
	await shot("Elemental-Barranco-cerca-"+tag)
	if not Data.plunge_pool: quit(); return
	var pool=game.valley_renderer.trail_dressing.get_node("PozaDelBarranco")
	print("ELEMENTAL_PLUNGE_PARTICLES spray=",pool.spray.emitting," mist=",pool.mist.emitting)
	scout.look_at_from_position(Vector3(0.,128.,-271.),Vector3(-41.,126.,-358.))
	var ms:Array[float]=[]
	var before:=Time.get_ticks_usec()
	for i in 238:
		await process_frame
		var now:=Time.get_ticks_usec()
		if i>48: ms.append(float(now-before)/1000.)
		before=now
	await shot("Elemental-Barranco-abierto")
	ms.sort()
	print("ELEMENTAL_PLUNGE_BENCH px=",root.get_texture().get_size()," p95=",ms[int(ms.size()*.95)]," frames=",ms.size())
	quit()

func shot(label:String) -> void:
	await RenderingServer.frame_post_draw
	var p:=ProjectSettings.globalize_path("user://"+label+".jpg")
	print("ELEMENTAL_PLUNGE_CAPTURE ",root.get_texture().get_image().save_jpg(p,.93)," ",p)
