extends SceneTree
## Capturas del portal del valle (planta 1). Uso:
## godot --path . --rendering-method forward_plus --script res://tests/capture_valley_portal.gd -- --valle [sitio] [noche]
## Sin el portal colocado (sitio): vistas alrededor del inicio para elegir dónde ponerlo.
const Land := preload("res://landscape/valley_data.gd")
const Plantas := preload("res://scripts/world/plantas.gd")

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
	game.hud.hide()
	game.hero.hide()
	var valley: Node3D = game.valley_renderer
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var args := OS.get_cmdline_user_args()
	var cam: Camera3D = game.cam
	cam.far = 2500.0
	var shots: Array = []
	if args.has("sitio"):
		var s := Land.START
		var g := Land.ground(s.x, s.y)
		var eye := Vector3(s.x, g + 1.7, s.y)
		for a in [0, 90, 180, 270]:
			var d := Vector3(sin(deg_to_rad(a)), 0, cos(deg_to_rad(a)))
			shots.append(["inicio_%d" % a, eye, eye + d * 30.0 + Vector3(0, -1.0, 0)])
		shots.append(["aire", Vector3(s.x, g + 120.0, s.y + 90.0), Vector3(s.x, g, s.y - 30.0)])
	else:
		var G: Dictionary = Plantas.golem(game.world)
		print("PORTAL_VALLE ", G)
		if G.is_empty():
			push_error("PORTAL_VALLE sin colocar")
			quit(1)
			return
		var p := Vector3(float(G.x), float(G.y), float(G.z))
		var f: float = preload("res://landscape/valley_portal.gd").YAW
		var fwd := Vector3(sin(f), 0, cos(f))
		var side := Vector3(fwd.z, 0, -fwd.x)
		var near := p + fwd * 11.0 + side * 3.0
		near.y = Land.ground(near.x, near.z) + 1.7
		shots.append(["cerca", near, p + Vector3(0, 2.6, 0)])
		var mid := p + fwd * 24.0 - side * 9.0
		mid.y = Land.ground(mid.x, mid.z) + 2.5
		shots.append(["medio", mid, p + Vector3(0, 2.2, 0)])
		var s := Land.START
		shots.append(["desde_inicio", Vector3(s.x, Land.ground(s.x, s.y) + 1.7, s.y), p + Vector3(0, 2.5, 0)])
		var det := p + fwd * 4.5 - side * 1.5
		det.y = Land.ground(det.x, det.z) + 1.2
		shots.append(["detalle", det, p + Vector3(0, 1.2, 0)])
	if args.has("noche"):
		game.world.P.dayT = 0.0
	for shot in shots:
		game.world.P.pos = shot[1]
		cam.look_at_from_position(shot[1], shot[2])
		valley.update_tree_lod()
		valley.flora.update_lod()
		for q in range(40): await process_frame
		await RenderingServer.frame_post_draw
		var file := ProjectSettings.globalize_path("user://portal-%s%s.jpg" % [shot[0], "-noche" if args.has("noche") else ""])
		print("PORTAL_FOTO ", root.get_texture().get_image().save_jpg(file, .9), " ", file)
	quit(0)
