extends SceneTree
const Coast:=preload("res://landscape/valley_coast.gd")
const Land:=preload("res://landscape/valley_data.gd")
const Hero:=preload("res://scripts/sim/player_state.gd")
const Runner:=preload("res://scripts/sim/player_sim.gd")
var bad:=0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var coast:Node3D=game.valley_renderer.east_coast
	var river:MeshInstance3D=game.valley_renderer.river_mesh
	if not Coast.enabled():
		ok(coast==null and river!=null,"--costa-base retira solo mar, playa y plataforma")
		quit(1 if bad>0 else 0)
		return
	ok(coast!=null,"costa presente en el juego sin alterar escenas originales")
	if coast==null:
		quit(1)
		return
	var sea:MeshInstance3D=coast.get_node("MarDeLevante")
	var optics:=sea.material_override as ShaderMaterial
	ok(optics!=null and optics.get_shader_parameter("coastal_optics_v2")==not OS.get_cmdline_user_args().has("--optica-litoral-base"),
		"interruptor A/B solo cambia la óptica, no la malla de costa")
	var geometry:=sea.mesh.get_faces()
	var ground_gap:=0.
	var highest:=0.
	var area:=0.
	for i in range(0,geometry.size(),3):
		var a:=geometry[i]
		var b:=geometry[i+1]
		var c:=geometry[i+2]
		var p:Vector3=(a+b+c)/3.
		highest=maxf(highest,p.x)
		if a.x<800. or b.x<800. or c.x<800.:
			area+=.5*(b-a).cross(c-a).length()
			ground_gap=maxf(ground_gap,Land.raw(p.x,p.z)-p.y)
	ok(area>2900. and ground_gap<.023,"lámina somera recortada contra el terreno real")
	ok(highest>1900. and absf(sea.global_position.y+geometry[0].y)<.003,"mar visible al horizonte sobre el mismo nivel que el río")
	var endpoints:=0
	var min_edge:=INF
	var max_edge:=-INF
	for v in river.mesh.get_faces():
		if absf(v.x-800.)<.003:
			min_edge=minf(min_edge,v.z)
			max_edge=maxf(max_edge,v.z)
			endpoints+=1
	ok(endpoints>35 and max_edge-min_edge>28. and absf(river.global_position.y-sea.global_position.y)<.003,
		"el río original toca el mar en la desembocadura sin salto de cota")
	var native_floor:=true
	var stride:=Land.x_axis.size()*4
	for j in Land.z_axis.size():
		var z:=Land.z_axis[j]
		for i in Coast.APRON.size():
			var x:float=Coast.APRON[i]
			var edge_y:=Land.samples[j*stride+stride-4]
			var h:=Coast.apron_height(x,z,edge_y,Land.WATER_LEVEL)
			if i==0: native_floor=native_floor and absf(h-edge_y)<.001
			if i==Coast.APRON.size()-1: native_floor=native_floor and h<Land.WATER_LEVEL-.5
	ok(native_floor,"la plataforma continúa la altura nativa y termina bajo el mar")
	var dry_shore:=0
	var wet_shore:=0
	var deep:=0.
	for z in range(350,651,2):
		for x in range(730,791,2):
			var ground:=Land.ground(x,z)
			if ground<0.:
				wet_shore+=1
				deep=maxf(deep,-ground)
			elif ground<.8: dry_shore+=1
	ok(dry_shore>150 and wet_shore>420 and deep<.56,"playa accesible con bajíos de menos de 0,56 m")
	var w=game.world
	w.P=Hero.new()
	w.P.pos=Vector3(730.,Land.ground(730.,493.)+.08,493.)
	w.P.yaw=PI*.5
	w.input.fw=1.
	w.input.st=0.
	var false_swim:=false
	for i in 1150:
		Runner.update_player(w,1./60.,w.T)
		false_swim=false_swim or w.P.swim
		w.events.clear()
	ok(w.P.pos.x>788. and w.P.pos.x<=790.005 and w.P.pos.y<-.15 and not false_swim,
		"recorrido nativo desde tierra seca, entrando al bajío hasta el límite del mapa")
	print("COSTA_TEST area_playa_agua_m2=",snappedf(area,.1)," orilla_sseca=",dry_shore," puntos_someros=",wet_shore,
		" profundidad_max=",snappedf(deep,.001)," contacto_terreno=",snappedf(ground_gap,.001)," boca_rio=",min_edge,"..",max_edge," paseo=",w.P.pos)
	if DisplayServer.get_name()!="headless":
		root.content_scale_size=Vector2i(1920,1080)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		game.hero.hide()
		game.hud.hide()
		game._apply_valley_light(0)
		if not OS.get_cmdline_user_args().has("--foto-costa-boca"):
			await _photo(game,"Playa-de-Levante",Vector3(751.,4.7,492.),Vector3(831.,-.35,548.))
			await _photo(game,"Mar-de-Levante",Vector3(771.,2.8,521.),Vector3(869.,-.20,471.))
		await _photo(game,"Desembocadura-al-mar",Vector3(771.,8.35,324.),Vector3(818.,-.25,296.))
	game.queue_free()
	await process_frame
	quit(1 if bad>0 else 0)

func _photo(game:Node3D,label:String,from:Vector3,target:Vector3) -> void:
	game.cam.look_at_from_position(from,target)
	game.cam.fov=65.
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	if game.valley_renderer.meadow_grass!=null:
		game.valley_renderer.meadow_grass.warm_view(game.cam)
	for i in 50:
		await process_frame
	await RenderingServer.frame_post_draw
	var filename:=ProjectSettings.globalize_path("user://"+label+".jpg")
	print("COSTA_FOTO ",root.get_texture().get_image().save_jpg(filename,.94)," ",filename)

func ok(value:bool,label:String) -> void:
	print("COSTA_QA ","OK " if value else "FALLO ",label)
	if not value: bad+=1
