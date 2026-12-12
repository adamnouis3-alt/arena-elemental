extends SceneTree
const Terrain:=preload("res://scripts/world/terrain.gd")
const Trail:=preload("res://landscape/trail_plan.gd")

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
	scout.fov=65.
	game.add_child(scout)
	scout.make_current()
	var tag:="antes" if OS.get_cmdline_user_args().has("--senda-base") else "nueva"
	var near:=Vector2(-113.,178.)
	var view:=Vector2(-132.,162.)
	scout.look_at_from_position(Vector3(near.x,Terrain.ground(near.x,near.y)+2.22,near.y),Vector3(view.x,Terrain.ground(view.x,view.y)+1.08,view.y))
	game._apply_valley_light(0)
	for i in 58: await process_frame
	await shot("Senda-dia-"+tag)
	if tag=="antes": quit(); return
	game._apply_valley_light(1)
	for i in 60: await process_frame
	await shot("Senda-oro-"+tag)
	var wood:=Vector2(-124.,168.)
	var close:=Vector2(-120.,173.6)
	scout.look_at_from_position(Vector3(close.x,Terrain.ground(close.x,close.y)+1.62,close.y),Vector3(wood.x,Terrain.ground(wood.x,wood.y)+.65,wood.y))
	for i in 55: await process_frame
	await shot("Madera-del-Pinar")

	# Scale check from an elevated but walkable shelf just off the north-west trail.
	var p:=Trail.OVERLOOK
	scout.look_at_from_position(Vector3(p.x,Terrain.ground(p.x,p.y)+2.36,p.y),Vector3(45.,25.,268.))
	for i in 75: await process_frame
	await shot("Mirador-del-Pinar")
	scout.look_at_from_position(Vector3(16.,110.,-294.),Vector3(-39.,130.,-367.))
	var ms:Array[float]=[]
	var before:=Time.get_ticks_usec()
	for i in 271:
		await process_frame
		var now:=Time.get_ticks_usec()
		if i>49: ms.append(float(now-before)/1000.)
		before=now
	await shot("Barranco-del-Agua")
	ms.sort()
	print("ELEMENTAL_TRAIL_BENCH 1080p pixels=",root.get_texture().get_size()," p95=",ms[int(ms.size()*.95)]," frames=",ms.size())
	quit()

func shot(label:String) -> void:
	await RenderingServer.frame_post_draw
	var p:=ProjectSettings.globalize_path("user://"+label+".jpg")
	print("ELEMENTAL_TRAIL_CAPTURE ",root.get_texture().get_image().save_jpg(p,.93)," ",p)
