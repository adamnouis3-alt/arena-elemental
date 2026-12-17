extends SceneTree
## Arranque normal de Planta 1. Ejecutar con -- --valle --entrar-valle.
const Cave:=preload("res://landscape/bear_cave.gd")
const Plan:=preload("res://landscape/bear_cave_plan.gd")
const DT:=1./60.
var failures:=0
var floor_faces:=PackedVector3Array()

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if DisplayServer.get_name()!="headless" or not OS.get_cmdline_user_args().has("--entrar-valle"):
		push_error("Ejecutar sin ventana con -- --valle --entrar-valle y XDG aislado.")
		quit(1)
		return
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	var game:Node3D
	for i in 900:
		await process_frame
		if current_scene!=null and current_scene.scene_file_path=="res://scenes/main.tscn":
			game=current_scene
			if game.world.generated and game.ui.started: break
	check(game!=null and game.world.generated and game.ui.started and game.valley_enabled and not game.saves_enabled,
		"arranque de Planta 1 y entrada al juego con el perfil temporal")
	if failures>0:
		quit(1)
		return
	var cave:Node3D=game.bear_cave
	var encounter:Node3D=game.primordial_bear
	var route:=cave.get_node_or_null("EcosDeLosExploradores/AproximacionAUrkhan") if cave!=null else null
	check(route!=null and encounter!=null,"el juego monta el pase y el encuentro desde su arranque normal")
	if failures>0:
		quit(1)
		return
	var natural:=cave.get_node("SueloNatural") as MeshInstance3D
	floor_faces=natural.mesh.get_faces()
	for i in floor_faces.size():
		floor_faces[i]=natural.transform*floor_faces[i]
	var budget:=0
	var limits:Dictionary[String,Vector4]={
		"CostrasHumedas":Vector4(1.,8.7,1.32,.18),
		"DepositoDeFiltracion":Vector4(1.,8.7,1.32,.18),
		"LajasDelUmbral":Vector4(25.3,30.,1.50,.45),
		"AstaPartida":Vector4(15.7,17.3,1.75,.065),
		"FlejesDeLaAntorcha":Vector4(15.7,17.3,1.75,.065),
	}
	for label in limits:
		budget+=check_piece(route,label,limits[label])
	var tracks:=route.get_node_or_null("HuellasEnElLimo") as MeshInstance3D
	check(tracks!=null and tracks.get_meta("tracks_count",0)==7,"siete pisadas en dos tramos de limo")
	if tracks!=null:
		var faces:=tracks.mesh.get_faces()
		var fitted:=true
		for i in range(0,faces.size(),3):
			var a:=faces[i]
			var b:=faces[i+1]
			var c:=faces[i+2]
			for p:Vector3 in [a,b,c,a.lerp(b,.5),b.lerp(c,.5),c.lerp(a,.5),(a+b+c)/3.]:
				var gap:=p.y-floor_y(p)
				fitted=fitted and gap>.001 and gap<.005 and -p.z>12. and -p.z<21.
		check(fitted and faces.size()>21,"caras, aristas y centros siguen la malla visible a 3 mm")
		budget+=faces.size()/3
	var spill:=route.get_node_or_null("ReboteDeLaBoca") as OmniLight3D
	check(route.find_children("*","Light3D",true,false).size()==1 and spill!=null
		and not spill.shadow_enabled and spill.light_volumetric_fog_energy==0.
		and is_equal_approx(spill.position.y-floor_y(spill.position-Vector3.UP*1.42),1.42),
		"un rebote apoyado en la cota de la boca sin sombras ni niebla volumétrica")
	check(budget<1300 and route.find_children("*","CollisionObject3D",true,false).is_empty(),
		"presupuesto de %d triángulos, sin colisión añadida" % budget)
	check_views(cave)
	game.set_process(false)
	var w=game.world
	var quests:Dictionary=w.P.q.duplicate(true)
	w.P.adm.noai=true
	w.P.pos=Cave.world_point(-.66,6.1)
	w.P.vel=Vector3.ZERO
	w.P.on_ground=true
	var key:=InputEventKey.new()
	key.physical_keycode=KEY_W
	key.pressed=true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	var moving:=Input.is_physical_key_pressed(KEY_W)
	check(moving,"la tecla de avance llega al juego")
	if not moving:
		quit(1)
		return
	var walked:=true
	var gate:Vector2=Plan.GATE_LOCAL
	for p:Vector2 in Plan.WALK:
		if p.y<gate.y: break
		walked=walk(game,p) and walked
		if encounter.armed: walked=false
	check(walked and not encounter.stone.visible,"recorrido desde fuera hasta el umbral abierto")
	check(walk(game,gate+Vector2(.12,-3.9)) and encounter.armed
		and encounter.stone.visible and encounter.boss.get("name_custom","")=="Urkhan, el Oso Primero",
		"los controles habituales cruzan el umbral y activan a Urkhan")
	var released:=InputEventKey.new()
	released.physical_keycode=KEY_W
	Input.parse_input_event(released)
	Input.flush_buffered_events()
	check(w.P.q==quests,"las misiones conservan su estado al llegar")
	game.queue_free()
	await process_frame
	print("URKHAN_APROXIMACION_FALLOS ",failures)
	quit(0 if failures==0 else 1)

func check_piece(route:Node3D,label:String,limits:Vector4) -> int:
	var part:=route.get_node_or_null(NodePath(label)) as MeshInstance3D
	if part==null:
		check(false,label)
		return 0
	var faces:=part.mesh.get_faces()
	var clear:=true
	var low:=INF
	var high:=-INF
	for p in faces:
		var gap:=p.y-floor_y(p)
		var side:=absf(p.x-Plan.section(-p.z,1))
		clear=clear and -p.z>limits.x and -p.z<limits.y and side>limits.z and gap<limits.w
		low=minf(low,gap)
		high=maxf(high,gap)
	check(clear and low<.001 and high>.014 and part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"%s apoyado y fuera del paso (altura visible %.3f m)" % [label,high])
	return faces.size()/3

func floor_y(p:Vector3) -> float:
	var top:=-INF
	for i in range(0,floor_faces.size(),3):
		var a:=floor_faces[i]
		var b:=floor_faces[i+1]
		var c:=floor_faces[i+2]
		if p.z<minf(a.z,minf(b.z,c.z))-.00001 or p.z>maxf(a.z,maxf(b.z,c.z))+.00001: continue
		var hit:Variant=Geometry3D.segment_intersects_triangle(p+Vector3.UP*.6,p-Vector3.UP*.6,a,b,c)
		if hit!=null: top=maxf(top,hit.y)
	return top

func check_views(cave:Node3D) -> void:
	var shell:=cave.get_node("MacizoKarstico") as MeshInstance3D
	var faces:=shell.mesh.get_faces()
	for spec:Array in [
		[Vector3(-.27,1.38,.30),Vector3(.39,.56,-5.70),Vector3(-1.86,.12,-2.90),Vector3(2.60,.13,-5.55)],
		[Vector3(4.87,1.44,-17.26),Vector3(9.34,.94,-29.30),Vector3(5.48,.10,-19.70),Vector3(9.35,1.22,-30.)],
	]:
		var eye:=cave.to_local(Cave.world_point(spec[0].x,spec[0].z,spec[0].y))
		var aim:=cave.to_local(Cave.world_point(spec[1].x,spec[1].z,spec[1].y))
		var clear:=true
		for point:Vector3 in spec.slice(2):
			var probe:=cave.to_local(Cave.world_point(point.x,point.z,point.y))
			clear=clear and (probe-eye).angle_to(aim-eye)<deg_to_rad(45.)
			for i in range(0,faces.size(),3):
				if Geometry3D.segment_intersects_triangle(eye,probe,faces[i],faces[i+1],faces[i+2])!=null:
					clear=false
					break
		check(clear,"líneas de cámara libres desde %s hacia %s" % [spec[0],spec[1]])

func walk(game:Node3D,target:Vector2) -> bool:
	var player=game.world.P
	var world_target:=Plan.SITE+target
	for i in 270:
		var steering:=world_target-Vector2(player.pos.x,player.pos.z)
		if steering.length()<.38: return true
		player.yaw=atan2(steering.x,steering.y)
		game._process(DT)
	print("URKHAN_RUTA_DETENIDA ",target," pos=",player.pos)
	return false

func check(ok:bool,label:String) -> void:
	print("URKHAN_APROXIMACION ", "OK " if ok else "FALLO ",label)
	if not ok: failures+=1
