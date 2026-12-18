extends SceneTree
## Capturas del gólem que sostiene el valle (landscape/valley_atlas.gd). Uso:
## godot --path . --script res://tests/capture_valley_atlas.gd -- --valle [bordes]
## Con «bordes»: vistas desde las cumbres de cada borde hacia fuera y una vista lejana del valle entero.
const Land := preload("res://landscape/valley_data.gd")

func _initialize() -> void:
	call_deferred("run")

func _peak_near(edge: Vector2) -> Vector3:
	var best := Vector3(edge.x, -1e9, edge.y)
	for dx in range(-160, 161, 16):
		for dz in range(-160, 161, 16):
			var x := clampf(edge.x + dx, -Land.HALF_X + 8.0, Land.HALF_X - 8.0)
			var z := clampf(edge.y + dz, -Land.HALF_Z + 8.0, Land.HALF_Z - 8.0)
			var g := Land.ground(x, z)
			if g > best.y: best = Vector3(x, g, z)
	return best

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
	var valley: Node3D = game.valley_renderer
	var bl = game.get_node_or_null("ValleyBlizzard")
	if bl != null: bl.set_process(false)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var cam: Camera3D = game.cam
	cam.far = 9000.0
	var env: Environment = game.env if "env" in game else null
	if env != null: env.fog_enabled = false
	var shots: Array = []
	# desde el borde, mirando fuera y abajo (los puños están cerca de poniente y levante, en z ≈ 50)
	for e in [["borde_oeste", Vector3(-788, 0, 20), Vector3(-1200, -420, 60)], ["borde_este", Vector3(788, 0, 20), Vector3(1200, -420, 60)],
			["borde_sur", Vector3(0, 0, 688), Vector3(0, -600, 1150)], ["borde_norte", Vector3(-100, 0, -688), Vector3(-60, -650, -1100)]]:
		var eye: Vector3 = e[1]
		eye.y = Land.ground(eye.x, eye.z) + 6.0
		shots.append([e[0], eye, e[2]])
	if OS.get_cmdline_user_args().has("abajo"): # solo vistas desde debajo del mapa
		shots.clear()
		shots.append(["abajo_centro", Vector3(-300, -700, 900), Vector3(0, -150, 0)])
		shots.append(["abajo_este", Vector3(1400, -500, 900), Vector3(1100, 0, 450)])
		shots.append(["abajo_oeste", Vector3(-1500, -300, -400), Vector3(-700, 0, 0)])
		shots.append(["abajo_norte", Vector3(200, -250, -1500), Vector3(0, 50, -600)])
		shots.append(["abajo_sur", Vector3(-200, -150, 1500), Vector3(0, 40, 650)])
		shots.append(["abajo_mar", Vector3(2100, -300, 1300), Vector3(1800, 0, 500)])
	if not OS.get_cmdline_user_args().has("abajo"):
		shots.append(["lejos", Vector3(-2300, -350, 2300), Vector3(0, -380, 0)])
		shots.append(["lejos_frente", Vector3(300, -450, 2900), Vector3(0, -420, 0)])
		shots.append(["vuelo", Vector3(-1150, 260, 700), Vector3(-300, -250, 0)])
	for shot in shots:
		game.world.P.pos = shot[1]
		cam.look_at_from_position(shot[1], shot[2])
		valley.update_tree_lod()
		valley.flora.update_lod()
		for q in range(30): await process_frame
		await RenderingServer.frame_post_draw
		var file := ProjectSettings.globalize_path("user://atlas-%s.jpg" % shot[0])
		print("ATLAS_FOTO ", root.get_texture().get_image().save_jpg(file, .9), " ", file)
	quit(0)
