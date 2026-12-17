extends SceneTree
## Hoja de poses de los rigs horneados (tools/bake_livestock_rigs.gd): una fila por especie,
## una columna por clip, vista lateral. Guarda res://_claude_review/capturas/rigs_poses.jpg
const SPECIES := ["vaca", "oveja", "carnero", "cabra"]
const CLIPS := ["idle", "graze", "walk", "run", "alert"]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.62, .7, .78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.75, .78, .8)
	env.ambient_light_energy = .6
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, -30, 0); sun.shadow_enabled = true; root.add_child(sun)
	var ground := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 60); ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(.35, .42, .25); ground.material_override = gm; root.add_child(ground)
	var phase := float(OS.get_environment("RIG_FASE")) if OS.get_environment("RIG_FASE") != "" else .3
	for r in SPECIES.size():
		var packed: PackedScene = load("res://assets/fauna_valle/rig/%s.scn" % SPECIES[r])
		for c in CLIPS.size():
			var a: Node3D = packed.instantiate()
			a.position = Vector3(c * 3.0, 0, r * 2.6)
			a.rotation.y = -PI * .5 # de perfil: frente hacia -X
			root.add_child(a)
			var ap: AnimationPlayer = a.get_node("AnimationPlayer")
			ap.play(CLIPS[c])
			ap.seek(ap.current_animation_length * phase, true)
			ap.pause()
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.look_at_from_position(Vector3(6, 6.5, 17.5), Vector3(6, .6, 4.), Vector3.UP)
	cam.make_current()
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	var p := ProjectSettings.globalize_path("res://_claude_review/capturas/rigs_poses%s.jpg" % OS.get_environment("RIG_TAG"))
	root.get_texture().get_image().save_jpg(p, .9)
	print("CAPTURA ", p)
	quit()
