## Capturas de la elfa jugable: godot --path . --script res://tools/shot_elfa.gd -- <carpeta> [clip:armada ...]
extends SceneTree
func _initialize() -> void:
	await process_frame
	var out := OS.get_cmdline_user_args()[0]
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.35, 0.45, 0.55)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.8, 0.82, 0.9); e.ambient_light_energy = 0.8; env.environment = e; root.add_child(env)
	var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-35, 30, 0); root.add_child(l)
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(20, 20); fl.mesh = pm; root.add_child(fl)
	var cam := Camera3D.new(); cam.fov = 35; root.add_child(cam); cam.position = Vector3(0, 1.0, 4.2); 
	cam.look_at_from_position(Vector3(0, 1.0, 4.2), Vector3(0, 0.9, 0))
	var s = load("res://scripts/game/elfa_skin.gd").new(); root.add_child(s); s.build("elfa")
	print("escala ", s._k, " y ", s.holder.position.y)
	for c in ["Idle", "Jog_Fwd", "esp_idle", "c_attack", "c_guard", "c_death", "Crouch_Idle"]:
		print(c, " ", s.ap.has_animation(c))
	var plan := [["Idle", 0.3], ["Jog_Fwd", 0.3], ["esp_run", 0.2], ["c_attack", 0.25], ["c_guard", 0.5], ["c_death", 1.2]]
	var i := 0
	for p in plan:
		s._play(p[0], 0.0); s.ap.seek(p[1], true); s.ap.advance(0.0)
		s.sword.visible = String(p[0]).begins_with("esp") or String(p[0]).begins_with("c_")
		for k in 4: await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/elfa_%d.png" % [out, i]); i += 1
	quit()
