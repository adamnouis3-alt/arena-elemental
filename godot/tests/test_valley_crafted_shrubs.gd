extends SceneTree
const Shrubs:=preload("res://landscape/valley_crafted_shrubs.gd")
const Land:=preload("res://landscape/valley_data.gd")
var failures:=0
func _initialize()->void:
	call_deferred("_test")
func _test()->void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var ecology=game.valley_renderer.ecology
	var data:Dictionary=ecology.crafted_shrubs
	if not Shrubs.enabled():
		ok(data.is_empty(),"A/B quita solo arbustos labrados")
		quit(failures)
		return
	ok(not data.is_empty(),"ecología nativa invoca el nuevo pase")
	if data.is_empty():
		quit(failures)
		return
	var plants:Array=data.entries
	var habits:PackedInt32Array=data.habits
	var sites:PackedInt32Array=data.sites
	ok(plants.size()>=85 and plants.size()<=Shrubs.CAP and habits.count(0)==0 and sites[0]>=6 and sites.count(0)<=1,
		"tres hábitos y un tapiz discontinuo, con foco cerca de la cámara del pinar")
	var safe:=true
	var closest:=INF
	for a:Dictionary in plants:
		var p:Vector2=a.point
		var m:Transform3D=a.pose
		safe=safe and Shrubs.permitted(ecology,p,a.scale) and absf(m.origin.y-Land.ground(p.x,p.y)-Land.WATER_LEVEL+.026)<.001
		if p.distance_to(Vector2(-326.7,161.3))<closest: closest=p.distance_to(Vector2(-326.7,161.3))
		for b:Dictionary in plants:
			if p==b.point: continue
			safe=safe and p.distance_squared_to(b.point)>=pow(maxf(1.08,(float(a.scale)+float(b.scale))*.67),2.)-.00001
	ok(safe and closest<=3.,"raíces bien puestas, sin choque entre matas ni extensión al agua o camino")
	var near:=0
	var far:=0
	var batches_ok:=true
	for item:Node in ecology.get_children():
		if not item.has_meta("arbusto_labrado"): continue
		var b:=item as MultiMeshInstance3D
		batches_ok=batches_ok and b!=null and b.material_override is ShaderMaterial and b.cast_shadow==0
		if int(item.get_meta("arbusto_labrado"))==0: near+=1
		else: far+=1
	ok(batches_ok and near==far and near*2==data.layers and data.layers<87 and data.far_triangles<data.near_triangles*.48,
		"lotes de viento sin sombras y LOD lejano más barato")
	print("VALLE_ARBUSTOS_QA ",plants.size()," cerca_camara=",closest," lotes=",data.layers," tri=",data.near_triangles,"/",data.far_triangles," hábitos=",habits," zonas=",sites)
	quit(failures)

func ok(value:bool,message:String)->void:
	print("PASS " if value else "FAIL ",message)
	if not value: failures+=1
