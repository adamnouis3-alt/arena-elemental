extends SceneTree
const Cave:=preload("res://landscape/bear_cave.gd")
const Land:=preload("res://landscape/valley_data.gd")
const PlayerSim:=preload("res://scripts/sim/player_sim.gd")
const Combat:=preload("res://scripts/sim/combat.gd")
const DT:=1./60.
var fails:=0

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
	var w=game.world
	var quests:Dictionary=w.P.q.duplicate(true)
	var title:Variant=Combat.cur_quest(w).t
	# Both pre-integration and integrated play use exactly the same install function.
	var geo:=Cave.install(game,w)
	var chamber:Vector3=geo.get_meta("boss_spawn") if geo!=null else Vector3.ZERO
	var outside:=Cave.world_point(-.66,6.1)
	check(geo!=null and absf(geo.position.y-Land.ground(Cave.SITE.x,Cave.SITE.y))<1e-4,"anclaje a la cota real")
	if geo==null:
		quit(1)
		return
	var lore:=geo.get_node_or_null("EcosDeLosExploradores")
	check(lore!=null and int(lore.get_meta("remains_count",0))==5 and int(lore.get_meta("claw_clusters",0))==6,"cinco restos no gráficos y seis rastros de zarpas distribuidos")
	var shell:=geo.get_node("MacizoKarstico") as MeshInstance3D
	check(shell.mesh.get_faces().size()/3>5000 and shell.get_node_or_null("CalizaSolida")!=null,"malla esculpida y colisionador real")
	check(not Cave.camera_blocked(chamber.x,chamber.y+1.6,chamber.z) and Cave.camera_blocked(chamber.x,chamber.y+8.45,chamber.z),"la cámara cabe en la cámara y no atraviesa el techo")
	check(w.cols.caves.is_empty() and not w.has_meta("dungeons"),"sin minas antiguas, cajas de cueva o teletransporte")
	check(w.ents.size()>=17,"se conservan los 17 animales existentes")
	var threshold:Vector3=geo.get_meta("arena_threshold")
	var safe_exit:Vector3=geo.get_meta("arena_safe_exit")
	check(is_equal_approx(chamber.x,Cave.BOSS_SITE.x) and is_equal_approx(threshold.z,Cave.ARENA_ENTRY.y) and safe_exit.z>threshold.z,"arena: umbral, posición del oso y salida segura en el lado correcto")
	check(Cave.section(42.,2)*2.>16. and Cave.section(42.,3)>7. and Cave.section(30.,2)<4.,"la garganta se abre a una sala de más de 16 metros de ancho")
	var hillside_before:=Cave.Mountain.uncut(Cave.SITE.x,Cave.SITE.y)
	check(Cave.Mountain.uncut(Cave.SITE.x,Cave.SITE.y-60.)-hillside_before>40.,"la boca está al pie de una montaña existente")
	var uncut_inside:=Cave.Mountain.uncut(chamber.x,chamber.z)-Land.WATER_LEVEL
	check(uncut_inside-chamber.y>8.2,"la cámara está excavada bajo el perfil original")
	var upper_support:float=w.ground_at(chamber.x,chamber.z,uncut_inside+.6)
	var below_support:float=w.ground_at(chamber.x,chamber.z,chamber.y+.20)
	check(absf(upper_support-uncut_inside)<.55 and absf(below_support-chamber.y)<.06,"montaña sólida por arriba y dos cotas independientes para caminar")
	var p=w.P
	p.vel=Vector3.ZERO
	p.fly=false
	p.dead=0
	p.hp=p.mhp()
	p.food=100
	p.water=100
	w.playing=true
	w.ui_open=false
	p.on_ground=true
	p.pos=outside
	var path:=0.
	var moved:=true
	for point:Vector2 in Cave.PATH:
		var step_start:Vector3=p.pos
		var ok:=walk(w,point)
		if not ok: print("CUEVA_OSO_CERRADA_POINT ",point," stopped_at=",p.pos)
		moved=moved and ok
		path+=step_start.distance_to(p.pos)
	check(moved and p.pos.distance_to(chamber)<.72 and path>50.,"entrada y más de 50 metros continuos con simulación del jugador")
	print("CUEVA_OSO_POS chamber=",p.pos," expected=",chamber," walk=",path)
	var before:Vector3=p.pos
	var wall:Vector3=Cave.world_point(24.1,-46.0)
	check(not walk(w,Vector2(24.1,-46.0),.2,165) and p.pos.distance_to(wall)>2.0,"muro lateral bloquea el paso en simulación")
	check(p.pos.x>before.x+4.,"el jugador alcanza la pared, no un muro invisible de entrada")
	check(walk(w,Cave.Plan.BOSS_LOCAL) and not walk(w,Vector2(9.4,-59.2),.2,210),"no atraviesa el fondo de la cueva")
	var return_path:Array[Vector2]=[]
	return_path.assign(Cave.PATH)
	return_path.reverse()
	var returned:=true
	for point in return_path:
		returned=walk(w,point) and returned
	check(returned and walk(w,Vector2(-.66,6.1)) and p.pos.z>Cave.SITE.y+5.5,"sin encuentro activo, la geometría permite regreso a pie")
	check(w.P.q==quests and Combat.cur_quest(w).t==title,"misión de Ilia intacta")
	await physics_frame
	await physics_frame
	var space:=geo.get_world_3d().direct_space_state
	var ray_from:=chamber+Vector3.UP*.90
	var ray_to:=ray_from+Vector3.UP*11.
	var query:=PhysicsRayQueryParameters3D.create(ray_from,ray_to)
	query.hit_back_faces=true
	var ceiling:=space.intersect_ray(query)
	check(not ceiling.is_empty() and str(ceiling.collider.name)=="CalizaSolida","la bóveda colisiona sobre la cámara")
	print("CUEVA_OSO_RAY ",ceiling.get("position",Vector3.ZERO)," sobre la sala Y=",chamber.y)
	var xz:Vector2=geo.get_meta("skylight_xz")
	var summit:=Cave.Mountain.uncut(xz.x,xz.y)-Land.WATER_LEVEL
	var base:=Cave.world_point(Cave.Skylight.CENTER.x-.46,Cave.Skylight.CENTER.y+.24,1.58)
	var sky:=Vector3(xz.x+.27,summit+10.,xz.y-.22)
	var sky_query:=PhysicsRayQueryParameters3D.create(base,sky)
	sky_query.hit_back_faces=true
	check(space.intersect_ray(sky_query).is_empty(),"rayo inclinado desde suelo de gruta al cielo libre, con bóveda física conservada a los lados")
	var restored:=geo.get_node_or_null("LaderaExteriorIntegra") as MeshInstance3D
	check(restored!=null and not mesh_ray(restored,base,sky),"la ladera visual tiene la misma abertura que la colisión, sin tapa falsa")
	var side:=Vector2(xz.x+2.18,xz.y+.23)
	var closed_from:=Vector3(side.x,summit+8.,side.y)
	var outside_query:=PhysicsRayQueryParameters3D.create(closed_from,closed_from-Vector3.UP*18.)
	outside_query.exclude=[(shell.get_node("CalizaSolida") as StaticBody3D).get_rid()]
	var exterior_hit:=space.intersect_ray(outside_query)
	check(not exterior_hit.is_empty() and str(exterior_hit.collider.name)=="LaderaSolidaConTragaluz",
		"colisionador exterior perforado y lateral físicamente sólido")
	check(restored!=null and mesh_ray(restored,closed_from,closed_from-Vector3.UP*18.) and
		Cave.mountain_surface(side.x,side.y)>summit-3. and Cave.mountain_surface(xz.x,xz.y)<-1e8,
		"montaña sólida junto al tragaluz, sin plataforma ni placa de colisión sobre la abertura")
	check(not Cave.camera_blocked(xz.x,summit-7.,xz.y) and Cave.camera_blocked(side.x,summit-7.,side.y),
		"sondas de cámara sólo permiten la columna de aire real")
	var eye_view:=SubViewport.new()
	eye_view.size=Vector2i(1920,1080)
	root.add_child(eye_view)
	var sky_cam:=Camera3D.new()
	eye_view.add_child(sky_cam)
	sky_cam.fov=56.
	sky_cam.look_at_from_position(base,sky)
	var leak_rays:=0
	for px in [Vector2(1248.,581.),Vector2(1254.,574.),Vector2(1260.,592.)]:
		var edge_target:=base+sky_cam.project_ray_normal(px)*70.
		if mesh_ray(shell,base,edge_target) or (restored!=null and mesh_ray(restored,base,edge_target)):
			leak_rays+=1
	check(leak_rays==3,"borde irregular solapado: no quedan pasos de luz fuera del tragaluz")
	eye_view.queue_free()
	print("CUEVA_TRAGALUZ ",xz," cota=",summit," vista_interior=",base," mira=",sky)
	if DisplayServer.get_name()!="headless":
		root.content_scale_size=Vector2i(1920,1080)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		game.hud.hide()
		game.hero.hide()
		game._apply_valley_light(0)
		if OS.get_cmdline_user_args().has("--foto-restos-esculpidos"):
			await shot(game,"Galeria-caliza-y-restos",Cave.world_point(2.62,-10.90,1.02),Cave.world_point(5.43,-20.4,1.20),67.)
			await shot(game,"Restos-del-explorador",Cave.world_point(4.21,-14.46,.82),Cave.world_point(6.26,-15.55,.29),49.)
			await shot(game,"Huesos-entre-caliza",Cave.world_point(.23,-8.48,.78),Cave.world_point(-1.07,-10.77,.16),55.)
			await shot(game,"Camara-karstica",Cave.world_point(4.61,-38.7,1.39),Cave.world_point(10.3,-49.0,2.38),69.)
			await boss_shot(game)
			await shot(game,"Tragaluz-desde-debajo",base,sky,56.)
			await shot(game,"Tragaluz-en-la-superficie",Vector3(xz.x+4.0,summit+5.9,xz.y+4.4),Vector3(xz.x,summit-.15,xz.y),54.)
			game.queue_free()
			await process_frame
			await process_frame
			quit(1 if fails>0 else 0)
			return
		await shot(game,"Cueva-en-la-montana",Cave.world_point(-19.1,34.8,5.1),Cave.world_point(.1,-10.,13.4))
		await shot(game,"Entrada-en-la-caliza",Cave.world_point(-1.6,4.7,1.53),Cave.world_point(.78,-7.2,1.46))
		await shot(game,"Galeria-de-los-perdidos",Cave.world_point(3.35,-12.40,1.57),Cave.world_point(5.60,-19.35,.82))
		await shot(game,"Umbral-primordial",Cave.world_point(8.76,-25.1,1.57),Cave.world_point(9.91,-36.8,1.66))
		await shot(game,"Camara-del-oso-primordial",Cave.world_point(4.61,-38.7,1.94),Cave.world_point(10.3,-49.0,1.93))
		if OS.get_cmdline_user_args().has("--foto-oso"):
			await boss_shot(game)
	quit(1 if fails>0 else 0)

func mesh_ray(part:MeshInstance3D,a:Vector3,b:Vector3) -> bool:
	var inverse:=part.global_transform.affine_inverse()
	var from:=inverse*a
	var to:=inverse*b
	var faces:=part.mesh.get_faces()
	for i in range(0,faces.size(),3):
		if Geometry3D.segment_intersects_triangle(from,to,faces[i],faces[i+1],faces[i+2])!=null: return true
	return false

func boss_shot(game:Node3D) -> void:
	var encounter:Node3D=game.get("primordial_bear")
	if encounter==null:
		check(false,"--foto-oso requiere el encuentro primordial")
		return
	encounter.begin()
	encounter.set_process(false)
	if encounter.boss.is_empty():
		check(false,"modelo nativo del oso disponible para la foto")
		return
	var spawn:Vector3=encounter.spawn
	var local:=Vector2(spawn.x,spawn.z)-Cave.SITE
	var eye:=Cave.world_point(local.x-4.20,local.y+13.20,1.47)
	encounter.boss.rot_y=atan2(eye.x-spawn.x,eye.z-spawn.z)+.43
	game.world.P.pos=eye-Vector3.UP*1.72
	await shot(game,"Urkhan-Oso-Primordial",eye,spawn+Vector3(-.50,1.72,0.),53.)
	var id:String=encounter.boss.id
	check(game.visuals.has(id) and game.visuals[id].visible,"modelo nativo de Urkhan visible en la cámara")
	print("CUEVA_OSO_BOSS_FOTO ",spawn)

func walk(w,local:Vector2,tol:float=.50,max_steps:int=400) -> bool:
	var p=w.P
	var t:=Cave.SITE+local
	for i in max_steps:
		var steering:=t-Vector2(p.pos.x,p.pos.z)
		if steering.length()<tol:
			w.input.fw=0.
			return true
		p.yaw=atan2(steering.x,steering.y)
		w.input.fw=1.
		w.input.run=false
		PlayerSim.update_player(w,DT,float(i)*DT)
	w.input.fw=0.
	return false

func shot(game:Node3D,label:String,at:Vector3,to:Vector3,fov:float=65.) -> void:
	game.cam.look_at_from_position(at,to)
	game.cam.fov=fov
	game.valley_renderer.update_tree_lod()
	game.valley_renderer.flora.update_lod()
	game.valley_renderer.meadow_grass.warm_view(game.cam)
	for i in 28:
		game._sync_creatures(.017)
		await process_frame
	await RenderingServer.frame_post_draw
	var filename:=ProjectSettings.globalize_path("user://"+label+".jpg")
	print("CUEVA_OSO_FOTO ",root.get_texture().get_image().save_jpg(filename,.94)," ",filename)

func check(ok:bool,label:String) -> void:
	print("CUEVA_OSO_QA ","OK " if ok else "FALLO ",label)
	if not ok: fails+=1
