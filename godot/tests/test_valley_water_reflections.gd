extends SceneTree
const Land:=preload("res://landscape/valley_data.gd")
const River:=preload("res://landscape/valley_tributary.gd")
var failures:=0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var river: ShaderMaterial = game.valley_renderer.river_pine
	var feeder: ShaderMaterial = game.valley_renderer.tributary_mesh.material_override
	var pool: ShaderMaterial = game.valley_renderer.trail_dressing.get_node("PozaDelBarranco/AguaHorizontal").material_override
	var water: Array[ShaderMaterial] = [river,feeder,pool]
	for mat in water:
		check("water_reflection.gdshaderinc" in mat.shader.code,"material de agua usa reflejos acotados")
		check("water_ripples.gdshaderinc" in mat.shader.code,"mantiene la interacción del agua")
	if DisplayServer.get_name()!="headless":
		root.content_scale_size=Vector2i(1920,1080)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		game.hud.hide()
		game.hero.hide()
		game._apply_valley_light(1)
		var primary := Vector2(32., game.valley_renderer.river_z(32.) + 2.6)
		var aim := Vector2(48., game.valley_renderer.river_z(48.) - 6.5)
		await shot(game,water,primary,Vector3(aim.x,1.3,aim.y),1.0,"Rio-del-valle")
		var pos:=Vector2(611.1,354.1)
		var target:=Vector2(605.4,333.4)
		await shot(game,water,pos,Vector3(target.x,River.profile(target).x+.25,target.y),River.profile(pos).x+.84,"Afluente-del-valle")
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures>0 else 0)

func shot(game:Node3D,water:Array[ShaderMaterial],p:Vector2,aim:Vector3,y:float,label:String) -> void:
	var eye:=Vector3(p.x,maxf(y,Land.ground(p.x,p.y)+.65),p.y)
	game.cam.look_at_from_position(eye,aim)
	game.cam.fov=65.
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	game.valley_renderer.meadow_grass.warm_view(game.cam)
	for mat in water: mat.set_shader_parameter("water_fixed_time",0.0)
	for state in [0.,1.]:
		for mat in water: mat.set_shader_parameter("reflection_gain",state)
		for i in 45: await process_frame
		await RenderingServer.frame_post_draw
		var dest:=ProjectSettings.globalize_path("user://%s-%s.png" % [label,"reflejos" if state>0. else "base"])
		check(root.get_texture().get_image().save_png(dest)==OK,"captura "+dest)
	for mat in water: mat.set_shader_parameter("water_fixed_time",-1.0)

func check(ok:bool,label:String) -> void:
	print("REFLEJO_QA ","OK " if ok else "FALLO ",label)
	if not ok: failures+=1
