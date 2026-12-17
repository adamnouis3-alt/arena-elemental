extends SceneTree
const Land := preload("res://landscape/valley_data.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	game._apply_valley_light(0)
	game.hud.hide()
	game.hero.hide()
	var valley: Node3D = game.valley_renderer
	var ecology: Node3D = valley.ecology
	if ecology == null or ecology.landmark_count < 8 or ecology.collision_count != ecology.tree_rows.size():
		push_error("Cobertura o colisiones de arboleda incompletas.")
		quit(1)
		return
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.far = 1500.
	camera.fov = 63.
	camera.make_current()
	if DisplayServer.get_name() == "headless":
		print("ECO_QA ", ecology.tree_rows.size(), " troncos sólidos y ", ecology.landmark_count, " árboles veteranos")
		quit()
		return
	root.content_scale_size = Vector2i(1280,720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	await shoot(game,camera,"Pinar-y-ribera",Vector2(-118.,157.),Vector2(-112.,181.),2.15,4.1)
	var oak := landmark(ecology,Vector2(-103.,179.),true)
	await shoot(game,camera,"Encina-veterana",oak+Vector2(7.5,-11.),oak,1.9,5.4)
	var cloud: MultiMeshInstance3D = ecology.leaf_cloud
	var previous := cloud.multimesh.get_instance_transform(1).origin
	for i in range(13):
		await create_timer(.030).timeout
	var current := cloud.multimesh.get_instance_transform(1).origin
	if not cloud.visible or current.distance_to(previous)<.10:
		push_error("Las hojas no se mueven en la encina cercana.")
		quit(1)
		return
	print("ECO_HOJAS movimiento_m=",previous.distance_to(current))
	var pine := landmark(ecology,Vector2(-144.,199.),false)
	await shoot(game,camera,"Pino-dominante",pine+Vector2(14.,-16.),pine,2.1,7.8)
	quit()

func shoot(game: Node3D, cam: Camera3D, filename: String, from: Vector2, target: Vector2, offset: float, aim: float) -> void:
	cam.look_at_from_position(point(from,offset),point(target,aim))
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	for i in range(22):
		await process_frame
	await RenderingServer.frame_post_draw
	var p := ProjectSettings.globalize_path("user://"+filename+".jpg")
	print("ECO_FOTO ",root.get_texture().get_image().save_jpg(p,.94)," ",p)

func landmark(ecology: Node3D, target: Vector2, oak: bool) -> Vector2:
	var chosen := target
	var closest := INF
	for row in ecology.tree_rows:
		if not row.get("veterano",false) or (int(row.kind)<3)!=oak:
			continue
		var point_3d: Vector3 = row.pose.origin
		var p := Vector2(point_3d.x,point_3d.z)
		var d := p.distance_squared_to(target)
		if d<closest:
			chosen = p
			closest = d
	return chosen

func point(p: Vector2, height: float) -> Vector3:
	return Vector3(p.x,Land.ground(p.x,p.y)+height,p.y)
