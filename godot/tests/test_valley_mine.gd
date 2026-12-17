extends SceneTree
const Dg := preload("res://scripts/world/dungeons.gd")
const Sim := preload("res://scripts/sim/dungeon_sim.gd")
const Land := preload("res://landscape/valley_data.gd")
const Mine := preload("res://landscape/valley_mine.gd")
const NativeWalk := preload("res://tests/test_dungeons.gd")
const Player := preload("res://scripts/sim/player_sim.gd")
const Combat := preload("res://scripts/sim/combat.gd")
var bad := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if not OS.get_cmdline_user_args().has("--valle-mina-prototipo"):
		push_error("Prueba archivada: requiere -- --valle --valle-mina-prototipo.")
		quit(2)
		return
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var w = game.world
	var d:=Dg.by_id(w,Mine.MINE_ID)
	if not check(not d.is_empty() and Dg.list(w).size()==1,"solo la Mina del Pinar"):
		quit(1)
		return
	var before:Dictionary = w.P.q.duplicate(true)
	var title:Variant=Combat.cur_quest(w).t
	var outdoor:=Dg.outside_spot(d)
	var front:=Dg.front(d)
	var camera:=Camera3D.new()
	game.add_child(camera)
	camera.fov=65.
	camera.far=1500.
	camera.make_current()
	game._apply_valley_light(0)
	if DisplayServer.get_name()!="headless":
		root.content_scale_size=Vector2i(1280,720)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		var eye:=Vector2(d.ex,d.ez)+front*9.0+front.orthogonal()*2.6
		await shot(game,camera,"Boca-de-la-mina",at(eye,1.9),Vector3(d.ex,d.ey+2.05,d.ez))
	NativeWalk._put(w,Mine.TURN.x,Mine.TURN.y,Land.ground(Mine.TURN.x,Mine.TURN.y)+2.)
	check(NativeWalk._go(w,Vector2(outdoor.x,outdoor.z)),"se llega a pie desde el desvío de la senda oeste")
	var bound:=Dg.flood(d,Dg.cell_of(d,d.spawn.x,d.spawn.z),false)
	var boss_cell:=Dg.cell_of(d,d.boss.x,d.boss.z)
	check(not bound.has(Dg.idx(boss_cell.x,boss_cell.y)),"la sala del Capataz no es accesible sin la llave")
	var mouth:=Vector2(d.ex,d.ez)+front*.55
	var enter:=false
	for i in range(210):
		var aim:=mouth-Vector2(w.P.pos.x,w.P.pos.z)
		w.P.yaw=atan2(aim.x,aim.y)
		w.input.fw=1.
		Player.update_player(w,1./30.,float(i)/30.)
		Sim.tick(w,1./30.)
		if Dg.inside(d,w.P.pos):
			enter=true
			break
	w.input.fw=0.
	if not check(enter and Sim.found(w,Mine.MINE_ID),"la entrada real lleva al interior de la mina"):
		quit(1)
		return
	game._update_sky()
	check(not game.valley_renderer.visible and not game.sun.shadow_enabled,"la luz del valle no se filtra dentro")
	var view:Node3D=game.get_node("DungeonVisual")
	var cave:Node3D=view.force_build(d)
	check(is_instance_valid(cave),"interior visible con el sistema nativo")
	if DisplayServer.get_name()!="headless":
		var hall:Vector3=w.P.pos+Vector3.UP*1.65
		var aim:=Vector3(sin(w.P.yaw),0.,cos(w.P.yaw))
		await shot(game,camera,"Galeria-del-pinar",hall,hall+aim*4.-Vector3.UP*.28)
	var paths := 0
	for room:Dictionary in d.rooms:
		if int(room.i)==1: continue
		var goal:=Dg.cell_of(d,room.cx,room.cz)
		if follow(w,d,goal): paths+=1
	check(paths==d.rooms.size()-1,"se recorren a pie las salas iniciales y la galería de la llave")
	Sim.apply_use(w,Mine.MINE_ID,"puerta",-1,true)
	check(not d.open,"la puerta sigue cerrada antes de recoger la llave")
	NativeWalk._put(w,float(d.key.x)+1.2,d.key.z,float(d.key.y)+1.0)
	var option=Sim.find_target(w)
	if check(option!=null and option.o.a=="llave","la interacción local recoge la llave"):
		Sim.use(w,option.o)
	Sim.apply_use(w,Mine.MINE_ID,"puerta",-1,true)
	check(d.open and follow(w,d,boss_cell),"la llave abre el acceso y se llega al jefe")
	Sim.tick(w,.033)
	var boss:Dictionary=Sim.rt(w,Mine.MINE_ID).live.get("b",{})
	if check(not boss.is_empty() and int(boss.lvl)==5,"el Capataz aparece con dificultad inicial"):
		boss.hp=0.0
		Combat.kill(w,boss)
		Sim.tick(w,.033)
		var trophy:=false
		for drop in w.loot: trophy=trophy or String(drop.item)=="hacha_capataz"
		check(Sim.done(w,Mine.MINE_ID) and trophy,"la derrota del jefe registra la mina y deja botín")
	NativeWalk._put(w,d.exit.x,d.exit.z,float(d.exit.y)+1.)
	option=Sim.find_target(w)
	if check(option!=null and option.o.a=="salir","la escalera ofrece volver a la superficie"):
		Sim.use(w,option.o)
	game._update_sky()
	check(not Dg.inside(d,w.P.pos) and game.valley_renderer.visible and game.env.sky==game.valley_sky.sky_day,"regreso al valle y restauración del cielo")
	check(w.P.q==before and Combat.cur_quest(w).t==title,"misión de Ilia sin cambios")
	quit(1 if bad>0 else 0)

func follow(w,d:Dictionary,c:Vector2i) -> bool:
	var start:=Dg.cell_of(d,w.P.pos.x,w.P.pos.z)
	var route:=NativeWalk._path(d,start,c)
	if route.is_empty(): return false
	for point:Vector2 in route:
		if not NativeWalk._go(w,point,.82): return false
	return true

func shot(game: Node3D,camera: Camera3D,name: String,eye: Vector3,target: Vector3) -> void:
	camera.look_at_from_position(eye,target)
	game.hud.hide()
	game.hero.hide()
	for i in range(22): await process_frame
	await RenderingServer.frame_post_draw
	var filename:=ProjectSettings.globalize_path("user://"+name+".jpg")
	print("MINA_FOTO ",root.get_texture().get_image().save_jpg(filename,.94)," ",filename)
	if name=="Boca-de-la-mina": game.hero.show()

func at(p:Vector2,h:float) -> Vector3:
	return Vector3(p.x,Land.ground(p.x,p.y)+h,p.y)

func check(ok:bool,label:String) -> bool:
	print("MINA_QA ", "OK " if ok else "FALLO ",label)
	if not ok: bad+=1
	return ok
