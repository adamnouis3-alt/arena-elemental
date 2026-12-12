extends SceneTree
## Capture the real integrated scene at fixed camera poses for baseline/after comparison.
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
	game.ui.visible=false
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=160
	var scout:=Camera3D.new()
	scout.far=2200.0
	scout.fov=61.0
	game.add_child(scout)
	scout.make_current()
	var tag:="mejorada" if Data.north_sculpted else "base"
	scout.look_at_from_position(Vector3(38.,38.,294.),Vector3(-109.,118.,-465.))
	for i in 80: await process_frame
	await shot("Ladera-valle-"+tag)
	scout.look_at_from_position(Vector3(163.,157.,-124.),Vector3(-125.,104.,-505.))
	var ms:Array[float]=[]
	var before:=Time.get_ticks_usec()
	for i in 312:
		await process_frame
		var now:=Time.get_ticks_usec()
		if i>50: ms.append(float(now-before)/1000.)
		before=now
	await shot("Ladera-vuelo-"+tag)
	ms.sort()
	print("ELEMENTAL_LADERA_BENCH tag=",tag," pixels=",root.get_texture().get_size()," p50=",ms[ms.size()/2]," p95=",ms[int(ms.size()*.95)]," n=",ms.size())
	quit()

func shot(label:String) -> void:
	await RenderingServer.frame_post_draw
	var p:=ProjectSettings.globalize_path("user://"+label+".jpg")
	var code:=root.get_texture().get_image().save_jpg(p,.93)
	print("ELEMENTAL_LADERA_CAPTURE ",code," ",p)
