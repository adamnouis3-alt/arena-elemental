extends SceneTree
## Nieve y ventisca en las cumbres del valle. Uso: godot --path . --rendering-method forward_plus --script res://tests/capture_valley_blizzard.gd -- --valle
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
	game.hero.hide()
	var valley: Node3D = game.valley_renderer
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	# cumbres: los 3 puntos más altos separados entre sí (fuera del paso norte)
	var peaks: Array = []
	for xi in range(-780, 780, 12):
		for zi in range(-680, 680, 12):
			var g := Land.ground(float(xi), float(zi))
			if g > 112.0 and zi > -200: peaks.append([g, Vector2(xi, zi)])
	peaks.sort_custom(func(a, b): return a[0] > b[0])
	var chosen: Array = []
	for p in peaks:
		var ok := true
		for c in chosen: if (c[1] as Vector2).distance_to(p[1]) < 260.0: ok = false
		if ok: chosen.append(p)
		if chosen.size() >= 3: break
	print("VENTISCA_CUMBRES ", chosen.size(), " de ", peaks.size(), " puntos >112 m: ", chosen)
	var bl = game.get_node_or_null("ValleyBlizzard")
	print("VENTISCA_NODO ", bl != null)
	var cam: Camera3D = game.cam
	cam.far = 2500.0
	var i := 0
	for c in chosen:
		var v: Vector2 = c[1]
		var top := Vector3(v.x, Land.ground(v.x, v.y), v.y)
		game.world.P.pos = top
		# desde media ladera, mirando a la cumbre: nieve vista de lejos y ya en la ventisca
		var dir := (Vector2(0, 0) - v).normalized()
		var back := Vector3(v.x + dir.x * 140.0, 0, v.y + dir.y * 140.0)
		back.y = Land.ground(back.x, back.z) + 30.0
		for shot in [["nieve", back, top], ["ventisca", top + Vector3(0, 2.2, 0), top + Vector3(-30, 6, 4)]]:
			cam.look_at_from_position(shot[1], shot[2])
			if bl != null: bl.k = 1.0 if shot[0] == "ventisca" else 0.0
			valley.update_tree_lod()
			valley.flora.update_lod()
			for q in range(40): await process_frame
			await RenderingServer.frame_post_draw
			var file := ProjectSettings.globalize_path("user://vent-%d-%s.jpg" % [i, shot[0]])
			print("VENTISCA_FOTO ", root.get_texture().get_image().save_jpg(file, .92), " ", file)
		i += 1
	quit(0)
