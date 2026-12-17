extends SceneTree
## Vaca domada y atada con cuerda. Uso: godot --path . --rendering-method forward_plus --script res://tests/capture_ganaderia.gd -- --valle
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
	game.hud.hide()
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var L: Node3D = game.valley_livestock
	var w = game.world
	var home: Vector2 = L.herd_home(0)
	w.P.pos = Vector3(home.x + 6, Land.ground(home.x + 6, home.y), home.y)
	for i in 400: L.update_view(w.P.pos, w.P.pos + Vector3(0, 2, 0), true, 1.0 / 30.0)
	var a: Dictionary = L._herds[0].animals[0]
	w.P.pos = a.pos + Vector3(2.0, 0, 0)
	a = L._nearest(w.P.pos, 3.4).a
	w.P.inv["bayas"] = 9; w.P.inv["cuerda"] = 1; w.P.inv["cubo"] = 1
	for i in 3: L.key(KEY_E)
	L.key(KEY_H)
	var dest: Vector3 = w.P.pos + Vector3(10, 0, -4)
	w.P.pos = Vector3(dest.x, Land.ground(dest.x, dest.z), dest.z)
	for i in 200: L.update_view(w.P.pos, w.P.pos + Vector3(0, 2, 0), true, 1.0 / 30.0)
	var cam: Camera3D = game.cam
	cam.far = 2500.0
	var mid: Vector3 = (a.pos + w.P.pos) * .5
	cam.look_at_from_position(mid + Vector3(1.0, 2.2, 7.5), mid + Vector3(0, 1.0, 0))
	game.valley_renderer.update_tree_lod()
	for q in 30:
		L.update_view(w.P.pos, cam.global_position, true, 1.0 / 30.0)
		await process_frame
	await RenderingServer.frame_post_draw
	var file := ProjectSettings.globalize_path("user://ganado-cuerda.jpg")
	print("GANADO_FOTO ", root.get_texture().get_image().save_jpg(file, .92), " ", file)
	quit(0)
