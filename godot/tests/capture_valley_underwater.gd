extends SceneTree
## Vista bajo el agua. Uso: godot --path . --rendering-method forward_plus --script res://tests/capture_valley_underwater.gd -- --valle
const Land := preload("res://landscape/valley_data.gd")
const WaterMotion := preload("res://landscape/water_motion.gd")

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
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var water: WaterMotion = game.world.get_meta("valley_water")
	# punto con agua profunda: se busca en una rejilla del valle
	var best := Vector3.ZERO
	var best_d := 0.0
	for xi in range(-780, 780, 10):
		for zi in range(-680, 680, 10):
			var g := Land.ground(float(xi), float(zi))
			var sy := water.surface_at(Vector2(xi, zi), g)
			if sy != WaterMotion.NO_SURFACE and sy - g > best_d and sy - g < 6.0:
				best_d = sy - g; best = Vector3(xi, sy, zi)
	print("SUBACUATICO profundidad=", best_d, " en ", best)
	var cam: Camera3D = game.cam
	cam.far = 2500.0
	var under = game.get_node_or_null("ValleyUnderwater")
	print("SUBACUATICO nodo=", under != null)
	var shots := [
		["horizonte", Vector3(0, -1.4, 0), Vector3(14, -1.9, 3)],
		["arriba", Vector3(0, -1.6, 0), Vector3(2, 6.0, 1)],
		["oblicuo", Vector3(0, -1.2, 0), Vector3(10, 3.5, 6)],
	]
	for s in shots:
		game.world.P.pos = best + Vector3(0, -best_d + .1, 0)
		cam.look_at_from_position(best + s[1], best + s[2])
		for q in 40: await process_frame
		await RenderingServer.frame_post_draw
		var file := ProjectSettings.globalize_path("user://sub-%s.jpg" % s[0])
		print("SUBACUATICO_FOTO ", root.get_texture().get_image().save_jpg(file, .92), " ", file)
	quit(0)
