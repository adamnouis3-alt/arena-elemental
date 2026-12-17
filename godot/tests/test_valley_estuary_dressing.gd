extends SceneTree
const D:=preload("res://landscape/valley_estuary_dressing.gd")
const Land:=preload("res://landscape/valley_data.gd")
var bad:=0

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
	var valley:Node3D=game.valley_renderer
	var dressing:Node3D=valley.get_node_or_null("OrillaSalina")
	if dressing==null:
		dressing=D.new()
		valley.add_child(dressing)
		dressing.install(valley,valley.flora.wind)
	var stat:Dictionary=dressing.stats
	check(stat.estratos>=13 and stat.escaneadas>=3,"promontorios con estratos y rocas escaneadas")
	check(stat.cantos>120 and stat.grava>200 and dressing.max_gap<=.005,"cantos rodados y grava apoyados en la arena")
	check(stat.barrones>300 and stat.verdolagas>110 and stat.matas>40,"tres formas de flora litoral, en grupos")
	var clear:=true
	var sea_gap:=true
	var on_dry:=true
	var north:=0
	var south:=0
	for mark:Dictionary in dressing.stamps:
		var p:Vector2=mark.point
		clear=clear and (p.y<442. or p.y>522. or D.path_clearance(p)>5.2+float(mark.r)-.001)
		sea_gap=sea_gap and (p.x+float(mark.r)<=752. or absf(p.y-501.)>=11.5+float(mark.r)-.001)
		on_dry=on_dry and float(mark.y)>=.02 and Land.raw(p.x,p.y,1)<.0211
		if mark.kind in ["estratos","escaneadas"]:
			if p.y<456.: north+=1
			elif p.y>541.: south+=1
	check(clear and sea_gap and on_dry,"camino, vista abierta y lámina de mar sin decoración")
	check(north>=7 and south>=7,"rocas grandes en los dos extremos, ensenada central libre")
	var w=game.world
	dressing.register_solids(w)
	var supported:=0
	for mark:Dictionary in dressing.solid_footprints:
		var p:Vector2=mark.point
		var floor:=Land.ground(p.x,p.y)
		for col:Dictionary in w.cols.near_cols(p.x,p.y):
			if col.t=="canto_costero" and absf(col.x-p.x)<.001 and absf(col.z-p.y)<.001 and mark.top>floor+.22:
				supported+=1
				break
	check(supported>=8 and supported==dressing.solid_footprints.size(),"solo colisionan afloramientos con volumen comprobado")
	var wear:Node3D=dressing.get_node_or_null("BarronCostero")
	var batch:MultiMeshInstance3D=wear as MultiMeshInstance3D
	check(batch!=null and batch.material_override is ShaderMaterial and batch.material_override.shader.resource_path.ends_with("foliage_wind.gdshader"),"barrón 3D con ráfagas nativas")
	if DisplayServer.get_name()!="headless":
		root.content_scale_size=Vector2i(1920,1080)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		game.hud.hide()
		game.hero.hide()
		game._apply_valley_light(0)
		await photo(game,"Costa-de-Levante-Abierta",Vector2(736.,474.),Vector2(788.,520.),4.20,2.1)
		await photo(game,"Litoral-Caliza-y-Barron",Vector2(752.1,557.5),Vector2(771,569.),1.79,1.05)
		await photo(game,"Cantos-y-Sal-al-Agua",Vector2(773.5,403.5),Vector2(788,418.),1.54,.41)
	print("ORILLA_QA_RESUMEN ",stat," norte=",north," sur=",south," solids=",supported," apoyo=",dressing.max_gap)
	quit(1 if bad>0 else 0)

func photo(game:Node3D,label:String,from:Vector2,to:Vector2,h:float,aim:float) -> void:
	game.cam.look_at_from_position(point(from,h),point(to,aim))
	game.cam.fov=65.
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	if game.valley_renderer.meadow_grass!=null: game.valley_renderer.meadow_grass.warm_view(game.cam)
	for i in 28:
		game._sync_creatures(.017)
		await process_frame
	await RenderingServer.frame_post_draw
	var filename:=ProjectSettings.globalize_path("user://"+label+".jpg")
	print("ORILLA_FOTO ",root.get_texture().get_image().save_jpg(filename,.94)," ",filename)

func point(p:Vector2,h:float) -> Vector3:
	return Vector3(p.x,Land.ground(p.x,p.y)+h,p.y)

func check(ok:bool,label:String) -> void:
	print("ORILLA_QA ","OK " if ok else "FALLO ",label)
	if not ok: bad+=1
