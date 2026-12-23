extends SceneTree
## Fotos de cada clima del valle. Uso: godot --rendering-method forward_plus --rendering-driver vulkan --path . \
##   --script res://tests/capture_valley_clima.gd -- --valle [climas=storm,rain] [vista=inicio|lago|rio] [hora=0.5] [salida=/ruta]
const Land := preload("res://landscape/valley_data.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const VIEWS := {"inicio": [Vector2(7.5, 333), Vector3(-45, 22, 180), 1.8], "lago": [Vector2(0, 0), Vector3.ZERO, 2.2], "rio": [Vector2(-22, 250), Vector3(20, -1, 285), 3.0],
	"suelo": [Vector2(7.5, 333), Vector3(2, 4.6, 325), 1.6], "casa": [Vector2(7.5, 333), Vector3(22, 8, 348), 1.7]}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var kinds := ["clear", "drizzle", "rain", "storm", "hail", "tornado", "fog", "wind", "heat", "snow", "blizzard", "sand", "aurora"]
	var views := ["inicio"]
	var out := "user://"
	var hour := 0.5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("climas="): kinds = Array(a.trim_prefix("climas=").split(","))
		if a.begins_with("vista="): views = Array(a.trim_prefix("vista=").split(","))
		if a.begins_with("salida="): out = a.trim_prefix("salida=")
		if a.begins_with("hora="): hour = float(a.trim_prefix("hora="))
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	game.hud.hide()
	game.hero.hide()
	var w = game.world
	w.P.adm.god = true
	w.set_meta("wx_fixed", true)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var cam: Camera3D = game.cam
	var vw = game.valley_weather
	print("CLIMA método=", RenderingServer.get_current_rendering_method(), " clima=", vw != null)
	var L = Land.Lake
	for q in 14:
		var at := Vector2(L.CENTER.x + 34 + q, L.CENTER.y + 14)
		print("CLIMA_LAGO ", at, " g=", Land.ground(at.x, at.y), " s=", w.get_meta("valley_water").surface_at(at, Land.ground(at.x, at.y) - .9))
	for q in 60:
		await process_frame # texturas de ruido y materiales
		if q % 20 == 0: print("CLIMA_T ", q, " ", Time.get_ticks_msec())
	for k in kinds:
		Weather.reset(w)
		w.day_t = hour
		Weather.force(w, "storm" if k == "rayo" else k)
		w.day_t = hour if k != "aurora" else 0.0
		var wx: Dictionary = Weather.state(w)
		if k in ["drizzle", "rain", "snow", "sleet"]: wx.w = 1.0
		if k in ["drizzle"]: wx.wet_acc = .35
		if k in ["rain", "storm", "rayo", "hail", "tornado"]: wx.wet_acc = 1.0
		if k in ["snow", "blizzard"]:
			wx.snow_acc = 1.0; wx.ice = 1.0
		if k == "fog": wx.mist = 1.0
		if k == "wind": wx.wind = .95
		for v in views:
			var e: Array = VIEWS[v]
			var p: Vector2 = e[0]
			var tgt: Vector3 = e[1]
			if v == "lago":
				p = L.CENTER + Vector2(44, 12)
				tgt = Vector3(L.CENTER.x - 10, -1.5, L.CENTER.y - 6)
			var eye := Vector3(p.x, maxf(Land.ground(p.x, p.y), 0) + float(e[2]), p.y)
			w.P.pos = eye
			cam.look_at_from_position(eye, tgt)
			game.valley_renderer.update_tree_lod()
			game.valley_renderer.flora.update_lod()
			if vw != null: vw.instant = true
			if k == "tornado" and wx.tor != null:
				var fw := -cam.global_basis.z
				wx.tor.x = eye.x + fw.x * 105.0; wx.tor.z = eye.z + fw.z * 105.0; wx.tor.a = 1.0
			for q in 50:
				w.set_meta("wx_rng_", 0)
				if k != "tornado": Weather.update(w, 1.0 / 60.0)
				else: w.set_meta("wx_out", Weather.info(w))
				if k == "rayo" and q == 47:
					var f2 := -cam.global_basis.z
					var at := eye + Vector3(f2.x, 0, f2.z).normalized() * 85.0 + cam.global_basis.x * 14.0
					at.y = Land.ground(at.x, at.z)
					w.get_meta("wx_out").strike = at
					w.get_meta("wx_out").strike_t = .3
				game._update_sky()
				await process_frame
			await RenderingServer.frame_post_draw
			var file := out.path_join("clima-%s-%s.jpg" % [k, v])
			print("CLIMA_FOTO ", root.get_texture().get_image().save_jpg(file, .9), " ", file)
	quit(0)
