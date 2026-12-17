extends SceneTree
## Vistas del relieve y el arbolado del valle (aéreas y a pie). Uso: godot --path . --script res://tests/capture_valley_relief.gd -- --valle
const Land := preload("res://landscape/valley_data.gd")

func _initialize() -> void:
	call_deferred("run")

func pt(x:float,z:float,up:float) -> Vector3:
	return Vector3(x,Land.ground(x,z)+up,z)

func run() -> void:
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	game.hud.hide()
	game.hero.hide()
	var valley: Node3D=game.valley_renderer
	var cam:=Camera3D.new()
	game.add_child(cam)
	cam.fov=65.
	cam.far=2500.
	cam.make_current()
	root.content_scale_size=Vector2i(1280,720)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	for view in [
		["rel-aerea-oeste",Vector3(120,330,120),Vector3(-500,40,-60)],
		["rel-aerea-sur",Vector3(-200,300,-250),Vector3(100,20,560)],
		["rel-aerea-este",Vector3(-50,320,-300),Vector3(700,40,-120)],
		["rel-pie-sur",pt(60,330,3.),pt(60,620,60.)],
		["rel-pie-oeste",pt(-300,40,3.),pt(-700,60,50.)],
		["rel-pie-falda",pt(-560,300,3.),pt(-700,260,40.)],
		["rel-pie-pradera",pt(150,380,2.5),pt(330,300,10.)],
	]:
		cam.look_at_from_position(view[1],view[2])
		valley.update_tree_lod()
		valley.flora.update_lod()
		for q in range(19): await process_frame
		await RenderingServer.frame_post_draw
		var file := ProjectSettings.globalize_path("user://"+view[0]+".jpg")
		print("RELIEVE_FOTO ",root.get_texture().get_image().save_jpg(file,.92)," ",file)
	quit(0)
