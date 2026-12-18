extends SceneTree
## Vistas de las montañas desde el fondo del valle, con la niebla y la distancia de dibujo del juego. Uso:
## godot --path . --script res://tests/capture_valley_montes.gd -- --valle [etiqueta]
## Guarda user://montes-<etiqueta>-<vista>.jpg (etiqueta por defecto «ahora») para comparar antes y después.
const Land := preload("res://landscape/valley_data.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var tag := "ahora"
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--") and a != "sin-niebla" and a != "noche" and not "=" in a: tag = a
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	game.hud.hide()
	game.hero.hide()
	var valley: Node3D = game.valley_renderer
	var bl = game.get_node_or_null("ValleyBlizzard")
	if bl != null: bl.set_process(false)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var cam: Camera3D = game.cam
	print("MONTES cam.far=", cam.far)
	var env: Environment = game.env if "env" in game else null
	if env != null: print("MONTES niebla modo=", env.fog_mode, " densidad=", env.fog_density, " desde=", env.fog_depth_begin, " hasta=", env.fog_depth_end, " color=", env.fog_light_color, " curva=", env.fog_depth_curve)
	if env != null and OS.get_cmdline_user_args().has("sin-niebla"): env.fog_enabled = false
	for a in OS.get_cmdline_user_args(): # pruebas: niebla=<densidad> aerea=<0..1> sol=<dispersión> alto=<densidad en altura>
		if env == null or not "=" in a: continue
		var kv := a.split("=")
		match kv[0]:
			"niebla": env.fog_density = float(kv[1])
			"aerea": env.fog_aerial_perspective = float(kv[1])
			"sol": env.fog_sun_scatter = float(kv[1])
			"alto": env.fog_height_density = float(kv[1])
			"hora": game.world.day_t = float(kv[1]) # 0 medianoche, .25 amanecer, .5 mediodía, .75 ocaso
			"preset": game._apply_valley_light(int(kv[1])) # 0 día, 1 dorada, 2 bruma
	if env != null: print("MONTES niebla altura=", env.fog_height, " dens_altura=", env.fog_height_density, " aerea=", env.fog_aerial_perspective, " sol=", env.fog_sun_scatter, " energia=", env.fog_light_energy, " cielo=", env.fog_sky_affect)
	var shots := [
		["inicio_norte", Vector2(7.5, 333), Vector3(40, 140, -400)],
		["inicio_oeste", Vector2(7.5, 333), Vector3(-500, 90, 150)],
		["inicio_este", Vector2(7.5, 333), Vector3(500, 90, 100)],
		["prado_norte", Vector2(102, 385), Vector3(-150, 150, -350)],
		["centro", Vector2(-120, 40), Vector3(250, 120, -400)],
		["alto", Vector2(220, 260), Vector3(-300, 60, -300)],
	]
	if OS.get_cmdline_user_args().has("noche"): # medianoche; sin _process de main hay que pasar el cielo a mano
		game.world.day_t = 0.0
		shots.append(["portal", Vector2(7.5, 333), Vector3(7.5, 6, 380)])
		shots.append(["titan", Vector2(-1150, 700), Vector3(-300, -250, 0)])
		shots.append(["luna", Vector2(7.5, 333), Vector3.ZERO])
		shots.append(["luciernagas", Vector2(60, 300), Vector3.ZERO])
	for shot in shots:
		var p: Vector2 = shot[1]
		var eye := Vector3(p.x, Land.ground(p.x, p.y) + 1.7, p.y)
		if shot[0] == "alto": eye.y += 60.0
		if shot[0] == "titan": eye = Vector3(-1150, 260, 700)
		if shot[0] == "luna": shot[2] = eye + game.sun.global_transform.basis.z * 100.0
		if shot[0] == "luciernagas": # a unos metros de una luciérnaga ya colocada
			var ff = game.get_node_or_null("Luciernagas")
			if ff != null and ff.mm.visible_instance_count > 0:
				ff.k = 1.0
				var tgt: Vector3 = ff.mm.get_instance_transform(0).origin
				eye = tgt + Vector3(3.0, 0.6, 3.0)
				eye.y = maxf(eye.y, Land.ground(eye.x, eye.z) + 1.2)
				shot[2] = tgt
		game.world.P.pos = eye
		cam.look_at_from_position(eye, shot[2])
		valley.update_tree_lod()
		valley.flora.update_lod()
		for q in range(30):
			game._update_sky()
			await process_frame
		await RenderingServer.frame_post_draw
		var ffn = game.get_node_or_null("Luciernagas")
		if ffn != null:
			var inf := 0
			for i in ffn.mm.visible_instance_count:
				if cam.is_position_in_frustum(ffn.mm.get_instance_transform(i).origin): inf += 1
			var first: Vector3 = ffn.mm.get_instance_transform(0).origin if ffn.mm.visible_instance_count > 0 else Vector3.ZERO
			print("MONTES luciernagas=", ffn.mm.visible_instance_count, " en_vista=", inf, " k=", ffn.k, " cam=", cam.global_position, " primera=", first, " color0=", ffn.mm.get_instance_color(0) if ffn.mm.visible_instance_count > 0 else Color(), " vis=", ffn.is_visible_in_tree())
		var file := ProjectSettings.globalize_path("user://montes-%s-%s.jpg" % [tag, shot[0]])
		print("MONTES_FOTO ", root.get_texture().get_image().save_jpg(file, .9), " ", file)
	quit(0)
