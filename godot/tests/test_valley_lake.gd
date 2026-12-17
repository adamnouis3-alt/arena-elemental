extends SceneTree
const Lake:=preload("res://landscape/valley_lake.gd")
const Land:=preload("res://landscape/valley_data.gd")
const Motion:=preload("res://landscape/water_motion.gd")
const Player:=preload("res://scripts/sim/player_state.gd")
const Walk:=preload("res://scripts/sim/player_sim.gd")
const DT:=1./60.
var fails:=0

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
	var node:MeshInstance3D=game.valley_renderer.lake_mesh
	var world=game.world
	var water:Motion=world.get_meta("valley_water")
	if not Lake.enabled():
		ok(node==null and water.surface_at(Lake.CENTER,Land.ground(Lake.CENTER.x,Lake.CENTER.y))==INF,
			"--lago-base deja sólo el agua preexistente")
		quit(1 if fails>0 else 0)
		return
	ok(node!=null and node.mesh!=null,"lago integrado por la entrada normal de Planta 1")
	if node==null: 
		quit(1)
		return
	var surface_index:=Lake.Surface.new(node)
	var faces:PackedVector3Array=node.mesh.get_faces()
	var area:=0.
	var boundary:Dictionary={}
	var lookup:Dictionary={}
	var highest_ground_gap:=0.
	for i in range(0,faces.size(),3):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		var mid:Vector3=(a+b+c)/3.
		area+=absf((Vector2(b.x-a.x,b.z-a.z)).cross(Vector2(c.x-a.x,c.z-a.z)))*.5
		highest_ground_gap=maxf(highest_ground_gap,Land.raw(mid.x,mid.z)-mid.y)
		for j in 3:
			var u:=faces[i+j]
			var v:=faces[i+(j+1)%3]
			var k:=_edge(u,v)
			boundary[k]=int(boundary.get(k,0))+1
			lookup[k]=(u+v)*.5
	var perimeter:=0
	var water_gap:=0.
	for k in boundary:
		if int(boundary[k])!=1: continue
		var m:Vector3=lookup[k]
		var p:=Vector2(m.x,m.z)
		# Ignorar las aristas degeneradas por la cuantización de un mismo vértice.
		if k.x==k.z and k.y==k.w: continue
		perimeter+=1
		water_gap=maxf(water_gap,m.y-Land.raw(p.x,p.y))
		if m.y-Land.raw(p.x,p.y)>.105:
			print("LAGO_BORDES ",p," gap=",snappedf(m.y-Land.raw(p.x,p.y),.001)," forma=",snappedf(Lake.shape(p),.001)," fuente=",Lake.feed_profile(p))
	var core:=Lake.CENTER
	var raw_ground:=Land.ground(core.x,core.y)
	var level:=water.surface_at(core,raw_ground)
	ok(area>2850. and area<5450. and faces.size()>4100,"vaso con miles de metros cuadrados, no un plano circular")
	if not Lake.classic_outline():
		var coves:=Vector2(_shore_radius(surface_index,Lake.EAST_COVE_ANGLE),_shore_radius(surface_index,Lake.SOUTH_COVE_ANGLE))
		var tongue:=_shore_radius(surface_index,Lake.PENINSULA_ANGLE)
		ok(minf(coves.x,coves.y)>tongue+.16,"las dos calas se hunden a ambos lados de una península real")
		print("LAGO_FORMA calas=",coves," lengua=",tongue," (radios normalizados de la lámina real)")
	ok(highest_ground_gap<.032 and water_gap<.105 and perimeter>100,"orilla recortada contra las caras reales del terreno")
	ok(absf(level-(Lake.LEVEL-Land.WATER_LEVEL))<.016 and level-raw_ground>2.3,"nivel de natación coincide con la lámina y el fondo profundo")
	var advances:=0
	var len:=0.
	var prev:=INF
	var from_source:=0.
	for i in Lake.FEED.size()-1:
		var a:Vector4=Lake.FEED[i]
		var b:Vector4=Lake.FEED[i+1]
		var az:=Vector2(a.x,a.y)
		var bz:=Vector2(b.x,b.y)
		len+=az.distance_to(bz)
		for j in 8:
			var p:=az.lerp(bz,float(j)/8.)
			var h:=surface_index.height_at(p,Land.ground(p.x,p.y))
			if i==0 and j==0: from_source=h
			if not is_finite(h): print("LAGO_FUENTE_SECA ",p," terreno=",Land.raw(p.x,p.y)," prevista=",Lake.feed_profile(p).x)
			if is_finite(h) and h<=prev+.08:
				advances+=1
				prev=h
	ok(advances>=44 and prev<.82 and is_finite(from_source) and from_source>3.76,"manantial visible y continuo en descenso hasta el lago")
	print("LAGO_TEST area=",snappedf(area,.1)," orilla_aristas=",perimeter," holgura=",snappedf(water_gap,.001),
		" suelo=",snappedf(highest_ground_gap,.001)," nivel=",level," profundidad=",snappedf(level-raw_ground,.01),
		" manantial_m=",snappedf(len,.1)," cadena=",advances,"/48 nivel_fuente=",from_source," desemboca=",prev)

	var from:=Vector2(Land.START.x,Land.START.y)
	world.P=Player.new()
	world.P.pos=Vector3(from.x,Land.ground(from.x,from.y)+.08,from.y)
	world.input.fw=1.
	world.input.st=0.
	var points:=0
	var steps:=0
	var wet:=false
	var swim:=false
	var splash:=0
	for goal:Vector2 in [Vector2(-20.,338.),Vector2(-43.,352.),Vector2(-58.,363.),Vector2(-76.,363.),core]:
		for i in 1560:
			var p:Vector3=world.P.pos
			var dir:=goal-Vector2(p.x,p.z)
			if dir.length()<.8:
				points+=1
				break
			world.P.yaw=atan2(dir.x,dir.y)
			Walk.update_player(world,DT,world.T)
			steps+=1
			for ev:Dictionary in world.events:
				if ev.k=="water_entry": splash+=1
			world.events.clear()
			var lake:=surface_index.height_at(Vector2(p.x,p.z),Land.ground(p.x,p.z))
			wet=wet or (is_finite(lake) and p.y<lake and not world.P.swim)
			swim=swim or (world.P.swim and is_finite(lake))
	ok(points==5 and steps>680,"paseo continuo desde el inicio hasta el corazón del lago")
	ok(wet and swim and splash==1,"entrada somera, natación real y una sola salpicadura")
	world.input.fw=0.
	for i in 160: Walk.update_player(world,DT,world.T)
	ok(world.P.swim and absf(world.P.pos.y-(level-.76))<.08,"flotación de lago sin empuje artificial de río")
	print("LAGO_NATIVO puntos=",points," pasos=",steps," orilla=",wet," nado=",swim," entrada=",splash," final=",world.P.pos)
	if DisplayServer.get_name()!="headless":
		root.content_scale_size=Vector2i(1920,1080)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		game.hero.hide()
		game.hud.hide()
		game._apply_valley_light(1)
		if OS.get_cmdline_user_args().has("--foto-forma-lago"):
			await _photo(game,"Calas-y-peninsula-del-Aliso",Vector2(-80.,408.),Vector2(-104.,360.),10.0,.73)
			await _photo(game,"Ribera-remodelada-del-Aliso",Vector2(-146.,389.),Vector2(-101.,358.),3.11,.75)
			game.queue_free()
			await process_frame
			quit(1 if fails>0 else 0)
			return
		await _photo(game,"Lago-del-Aliso",Vector2(-51.,379.),Vector2(-108.,358.),3.2,1.1)
		await _photo(game,"Lago-y-manantial",Vector2(-144.,390.),Vector2(-108.,351.),2.9,1.05)
		await _photo(game,"Manantial-del-Aliso",Vector2(-157.,340.),Vector2(-130.,357.),2.2,1.50)
	game.queue_free()
	await process_frame
	quit(1 if fails>0 else 0)

func _shore_radius(surface:Lake.Surface,angle:float) -> float:
	var dir:=(Vector2.from_angle(angle)*Vector2(43.,29.)).rotated(.24)
	for i in range(20,160):
		var r:=float(i)*.01
		var p:=Lake.CENTER+dir*r
		if surface.height_at(p,Land.ground(p.x,p.y))==INF: return r
	return 1.60

func _photo(game:Node3D,label:String,from:Vector2,to:Vector2,h:float,aim:float) -> void:
	game.cam.look_at_from_position(Vector3(from.x,Land.ground(from.x,from.y)+h,from.y),Vector3(to.x,aim,to.y))
	game.cam.fov=65.
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	if game.valley_renderer.meadow_grass!=null: game.valley_renderer.meadow_grass.warm_view(game.cam)
	for i in 40: await process_frame
	await RenderingServer.frame_post_draw
	var filename:=ProjectSettings.globalize_path("user://"+label+".jpg")
	print("LAGO_FOTO ",root.get_texture().get_image().save_jpg(filename,.94)," ",filename)

func _edge(a:Vector3,b:Vector3) -> Vector4i:
	var p:=Vector2i(roundi(a.x*100.),roundi(a.z*100.))
	var q:=Vector2i(roundi(b.x*100.),roundi(b.z*100.))
	if p.x<q.x or (p.x==q.x and p.y<q.y): return Vector4i(p.x,p.y,q.x,q.y)
	return Vector4i(q.x,q.y,p.x,p.y)

func ok(value:bool,label:String) -> void:
	print("LAGO_QA ","OK " if value else "FALLO ",label)
	if not value: fails+=1
