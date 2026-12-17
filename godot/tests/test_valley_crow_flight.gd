extends SceneTree
## Native through the actual Floor 1 renderer bridge, with no saves.
const Crow:=preload("res://landscape/valley_woodland_crow.gd")
const Flight:=preload("res://landscape/valley_crow_flight.gd")
const Rig:=preload("res://landscape/valley_crow_flight_rig.gd")
const Land:=preload("res://landscape/valley_data.gd")
const Runner:=preload("res://scripts/sim/player_sim.gd")
const Player:=preload("res://scripts/sim/player_state.gd")
const DT:=1./60.
var fails:=0

func _initialize()->void:
	call_deferred("run")

func run()->void:
	if not Land.requested(): quit(2);return
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var valley:Node3D=game.valley_renderer
	var host:=valley.get_node_or_null(NodePath(Crow.NAME)) as Node3D
	if host==null: check(false,"percha por entrada de Planta 1");quit(fails);return
	var flight:=host.get_meta("bird_flight") as Flight if host.has_meta("bird_flight") else null
	var enabled:=not OS.get_cmdline_user_args().has("--corneja-vuelo-base")
	check((flight!=null)==enabled,"el módulo del sendero conserva su opción de vuelo")
	if not enabled:
		check(host.has_meta("corneja_anim") and host.has_node("CornejaPosada"),"el comparador mantiene la mirada sin vuelo")
		quit(fails);return
	check(flight in valley.bird_flights,"el renderizador real enlaza el controlador de la corneja")
	check(host.get_node("CornejaPosada").find_children("*","MeshInstance3D",true,false).size()==3 and host.has_meta("corneja_anim"),
		"el modelo original, sus dos ojos y la mirada siguen vivos")
	var skel:=flight.rig.rig
	var wing:=flight.rig.wings
	check(skel.get_bone_count()==4 and wing.skin.get_bind_count()==4 and wing.mesh.get_surface_count()==1
		and wing.mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS].size()>600,
		"dos alas reales con hombro/carpio, plumas y una sola superficie")
	check(flight.rig.foot_ids.size()==2,"el esqueleto original recibe solo dos tarsos compatibles para retraer garras")
	var w=game.world
	w.P=Player.new()
	w.P.pos=point(Vector2(-139.,151.),.065)
	w.input={"fw":1.,"st":0.,"run":false,"up":false,"down":false,"crouch":false,"guard":false,"use":false,"atk":false}
	check(walk(w,Vector2(-158.,150.5)) and walk(w,Crow.VIEWPOINT) and w.P.on_ground,
		"el jugador llega caminando por la senda real al punto de observación")
	var initial:=flight.bird.transform
	var eye:=point(Crow.VIEWPOINT,1.66)
	game.cam.global_position=eye
	for i in 35: valley._advance_bird_flights(DT)
	check(not flight.flying,"no despega hasta que el observador tiene tiempo de ver la percha")
	for i in range(35,57): valley._advance_bird_flights(DT)
	check(flight.flying and flight.flights==1 and flight.clear_to_fly,"la aproximación real lanza el vuelo y valida su corredor")
	if not flight.flying:
		print("CORNEJA_VUELO_ERROR ",flight.obstacle_report); quit(fails);return
	var max_dist:=0.
	var max_speed:=0.
	var max_root_speed:=0.
	var last_root:=flight.bird.global_position
	var max_speed_time:=0.
	var baked_real:=false
	var min_y:=INF
	var largest_bank:=0.
	var prev:=flight.camera_target()
	var go_up:=0
	var visibility:=0
	var ticks:=0
	var number_flaps:=0
	var prev_sign:=false
	var widest:=0.
	var tucked:=false
	var release:=false
	var seen_flare:=false
	var clear_trees:=INF
	var keep_shoulder:=0.
	var lean_ahead:=0.
	while flight.flying and ticks<900:
		valley._advance_bird_flights(DT)
		var world:=flight.camera_target()
		var lateral:=Vector2(world.x-host.global_position.x,world.z-host.global_position.z)
		max_dist=maxf(max_dist,lateral.length())
		for side in [-1.,1.]:
			var shoulder:=Vector3(side*Rig.SHOULDER.x,Rig.SHOULDER.y,Rig.SHOULDER.z)
			keep_shoulder=maxf(keep_shoulder,flight.bird.to_global(shoulder).distance_to(flight.rig.to_global(shoulder)))
		var tipped:Vector3=flight.rig.global_transform.basis.inverse()*(-flight.bird.global_transform.basis.z)
		lean_ahead=minf(lean_ahead,tipped.y)
		var camera_speed:=world.distance_to(prev)/DT
		if camera_speed>max_speed:
			max_speed=camera_speed
			max_speed_time=flight.age
		var root_here:=flight.bird.global_position
		max_root_speed=maxf(max_root_speed,root_here.distance_to(last_root)/DT)
		last_root=root_here
		min_y=minf(min_y,world.y-Land.ground(world.x,world.z))
		largest_bank=maxf(largest_bank,absf(flight.rig.rotation.z))
		if ticks<90 and visible_line(w,eye,world): visibility+=1
		prev=world
		if ticks%10==0 and valley.ecology!=null:
			for t:Dictionary in valley.ecology.tree_rows:
				var p:Vector3=t.pose.origin
				clear_trees=minf(clear_trees,Vector2(world.x-p.x,world.z-p.z).length())
		var sign:=skel.get_bone_global_pose(3).origin.y>skel.get_bone_global_pose(2).origin.y
		if sign and not prev_sign and ticks>8 and flight.age<Flight.DURATION-.65: number_flaps+=1
		prev_sign=sign
		widest=maxf(widest,flight.rig.span())
		if ticks==30:
			skel.force_update_all_bone_transforms()
			var actual:=native_skin_displacement(wing,skel)
			baked_real=actual>.14 and wing.get_skin_reference()!=null
			print("CORNEJA_VUELO_MALLA deformación_visible_m=",actual)
		if ticks>40 and ticks<120:
			tucked=tucked or absf(flight.rig.feet.get_bone_pose_rotation(flight.rig.foot_ids[0]).x)>.40
		if flight.age>Flight.DURATION-.48 and flight.flying:
			release=release or absf(flight.rig.feet.get_bone_pose_rotation(flight.rig.foot_ids[0]).x)<.10
			seen_flare=seen_flare or flight.warming_down
		ticks+=1
	check(max_dist>12. and max_dist<14. and max_root_speed<7.2 and max_speed<8.2 and min_y>1.17,"excursión real y acotada, suelo libre de la punta de alas")
	check(largest_bank>.21 and number_flaps>=35 and widest>.74 and baked_real,"aleteo rápido visible con carpos y alabeo en las curvas")
	check(keep_shoulder<.001 and lean_ahead<-.53,"el cuerpo se inclina hacia delante sin separar los hombros de las alas")
	check(tucked and release and seen_flare,"garras recogidas en vuelo y extendidas para frenar y posarse")
	check(visibility>70 and clear_trees>2.8,"despegue visible desde sendero, lejos de los troncos decorativos reales")
	check(not flight.flying and flight.bird.transform.is_equal_approx(initial) and not flight.rig.visible,
		"aterriza exactamente en la misma percha y recupera la silueta plegada")
	check(flight.gaze!=null and flight.gaze.active and flight.gaze.current_animation==Crow.GAZE,
		"reanuda la mirada original cuando vuelve a la percha")
	for i in 140: valley._advance_bird_flights(DT)
	check(flight.flights==1,"sin bucle de vuelos ante el mismo visitante")
	var here:Vector3=w.P.pos
	w.P.pos=here+Vector3(24.,0.,0.)
	valley._advance_bird_flights(DT)
	w.P.pos=here
	for i in 54: valley._advance_bird_flights(DT)
	check(flight.flights==2,"el visitante siguiente sí puede verlo volar")
	print("CORNEJA_VUELO_QA ruta=",flight.obstacle_report," duración=",ticks*DT," aleteos=",number_flaps,
		" span_m=",widest," raíz_m_s=",max_root_speed," cámara_m_s=",max_speed," pico_s=",max_speed_time," distancia_m=",max_dist," alabeo_rad=",largest_bank,
		" visión_inicial=",visibility," tronco_m=",clear_trees," contacto_hombro_m=",keep_shoulder," inclinación_cuerpo=",lean_ahead)
	game.queue_free()
	await process_frame
	quit(1 if fails else 0)

func native_skin_displacement(wing:MeshInstance3D,skel:Skeleton3D)->float:
	# The dummy headless renderer does not expose a server skeleton for bake_mesh.
	# Compute its exact native skin equation over the actual indexed surface here.
	var arrays:=wing.mesh.surface_get_arrays(0)
	var positions:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var bonds:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
	var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
	var parts:Array[Transform3D]=[]
	for i in wing.skin.get_bind_count():
		parts.append(skel.get_bone_global_pose(wing.skin.get_bind_bone(i))*wing.skin.get_bind_pose(i))
	var far:=0.
	for j in positions.size():
		var vertex:=Vector3.ZERO
		for i in 4:
			var k:=j*4+i
			vertex+=(parts[bonds[k]]*positions[j])*weights[k]
		far=maxf(far,vertex.distance_to(positions[j]))
	return far

func point(p:Vector2,dy:float)->Vector3:
	return Vector3(p.x,Land.ground(p.x,p.y)+dy,p.y)

func walk(w,end:Vector2)->bool:
	for i in 570:
		var at:=Vector2(w.P.pos.x,w.P.pos.z)
		var to:=end-at
		if to.length()<.27:return true
		w.P.yaw=atan2(to.x,to.y)
		Runner.update_player(w,DT,w.T)
		w.events.clear()
		if w.P.fly or w.P.swim or w.P.climb or Land.raw(at.x,at.y,1)<.25:return false
	return false

func visible_line(w,eye:Vector3,to:Vector3)->bool:
	for j in range(1,11):
		var p:=eye.lerp(to,float(j)/13.)
		if p.y<Land.ground(p.x,p.z)+.05 or w.cols.blocked(p.x,p.z,.026,p.y,.045):return false
	return true

func check(ok:bool,msg:String)->void:
	print("CORNEJA_VUELO_QA ","OK " if ok else "FALLO ",msg)
	if not ok:fails+=1
