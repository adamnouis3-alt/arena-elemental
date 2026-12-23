## Clima en la escena (sin ventana): tormenta con rayo visible, tornado, granizo, arena, ventisca y aurora
## pasan por main._update_sky / fx_sky sin errores y encienden sus nodos.
extends RefCounted

const Wx := preload("res://scripts/sim/weather.gd")


func run(h) -> void:
	var tree: SceneTree = h.tree
	var main = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(main)
	main.finish_terrain(true)
	main.finish_world(true)
	var w = main.world
	h.ok(w.has_meta("wx_hazards"), "the real game turns weather hazards on")
	w.P.adm.god = true # que los rayos y el tornado no maten al jugador de la prueba
	w.P.pos = Vector3(0, 3, 8)
	Wx.force(w, "tornado")
	var wx := Wx.state(w)
	wx.tor.a = 1.0
	wx.strike = w.P.pos + Vector3(30, 0, 0)
	wx.strike_t = 0.3
	for i in 5:
		main._process(1.0 / 60.0)
	wx.strike_t = 0.3 # el bucle ya lo gastó; lo pinta en el siguiente frame
	Wx.update(w, 0.0)
	main._update_sky()
	h.ok(main.tornado.visible, "tornado funnel shown")
	h.ok(main.bolt_mesh.get_surface_count() > 0, "lightning bolt mesh built")
	h.ok(not main.dust.emitting, "no hail with the tornado (one weather at a time)")
	Wx.force(w, "hail")
	Wx.update(w, 0.0)
	main._update_sky()
	h.ok(main.dust.emitting, "hail particles on")
	h.ok(not main.tornado.visible, "the tornado is gone when the weather changes")
	for kind in ["sand", "blizzard", "aurora", "heat", "sleet", "fog", "clear"]:
		Wx.force(w, kind)
		for i in 3:
			main._process(1.0 / 60.0)
	w.day_t = 0.0
	Wx.force(w, "aurora")
	wx.w = 0.0 # la aurora espera a que deje de llover
	main._process(1.0 / 60.0)
	var sm = main.fx.sky.sky_mat if main.fx != null and main.fx.sky != null else null
	h.ok(sm != null, "sky shader present")
	if sm != null:
		h.ok(float(sm.get_shader_parameter("aurora")) > 0.5, "aurora sent to the sky shader")
	# nieve cuajada, charcos y hielo pasan al terreno y al agua
	Wx.force(w, "nieve")
	wx.snow_acc = 1.0
	wx.wet_acc = 1.0
	wx.ice = 1.0
	wx.w = 1.0
	main._process(1.0 / 60.0)
	var tm: Material = main.terrain_node.get_active_material(0)
	h.ok(tm != null and tm.next_pass == main.ground_mat, "snow/puddle pass on the terrain")
	h.ok(main.rain.mesh == main.flake, "snowflakes instead of rain streaks")
	if sm != null:
		h.ok(float(main.fx.sky.water_mat.get_shader_parameter("ice")) > 0.5, "frozen water")
	main.queue_free()
	h.finished = true
