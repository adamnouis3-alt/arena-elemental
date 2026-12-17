extends SceneTree
const Encounter:=preload("res://landscape/primordial_bear.gd")
const Land:=preload("res://landscape/valley_data.gd")
const Combat:=preload("res://scripts/sim/combat.gd")
const PlayerSim:=preload("res://scripts/sim/player_sim.gd")
const LegacyHud:=preload("res://scripts/game/hud.gd")
const SaveGame:=preload("res://scripts/sim/save_game.gd")
const DT:=1./60.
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
	var w=game.world
	var e:Node3D=game.primordial_bear
	check(e!=null,"la guarida se instala en el juego nativo")
	if e==null:
		quit(1)
		return
	var before:Dictionary=w.P.q.duplicate(true)
	var old_count:int=w.ents.size()
	var args:=OS.get_cmdline_user_args()
	var expected_actors:=8 if args.has("--fauna-valle-base") else (17 if args.has("--fauna-ampliada-base") else 26)
	w.P.adm.noai=true
	w.P.pos=e.safe_exit
	w.P.hp=w.P.mhp()
	w.P.on_ground=true
	w.P.face=PI
	w.P.yaw=PI
	step(game)
	check(not e.armed and not e.stone.visible and old_count==expected_actors,"el umbral está abierto sin jefe antes de entrar")
	w.P.fly=true
	w.P.pos=e.spawn+Vector3.UP*18.
	step(game)
	check(not e.armed,"pasar volando por la montaña no activa la guarida")
	w.P.fly=false
	w.P.pos=e.safe_exit
	w.P.vel=Vector3.ZERO
	w.P.on_ground=true
	check(walk(game,Vector2(e.threshold.x,e.threshold.z-4.1),155,.3) and e.armed and w.ents.size()==old_count+1,"cruzar el umbral a pie activa exactamente un oso legendario")
	if not e.armed:
		print("OSO_QA_ENTRADA player=",w.P.pos," umbral=",e.threshold," entered=",e.entered)
		quit(1)
		return
	var panel:Variant=LegacyHud.boss_info(w)
	check(panel!=null and panel.text==Encounter.TITLE and is_equal_approx(panel.pct,100.),"nombre y vida en el HUD nativo")
	check(e.stone.visible and absf(e.stone.position.y-e.threshold.y)<5. and w.cols.blocked(e.threshold.x,e.threshold.z,.34,e.threshold.y,1.8),"el derrumbe visible y la colisión coinciden")
	check(not walk(game,Vector2(e.safe_exit.x,e.safe_exit.z),170,.4) and w.P.pos.z<e.threshold.z-.35,"no se puede salir atravesando el derrumbe a pie")
	PlayerSim.set_fly(w,true)
	check(not w.P.fly,"la bóveda no se salta activando el vuelo")
	PlayerSim.die(w)
	step(game)
	check(not e.armed and not e.stone.visible and w.ents.size()==old_count and not w.cols.blocked(e.threshold.x,e.threshold.z,.3,e.threshold.y,1.8),"morir abre la garganta y retira al oso del intento")
	PlayerSim.respawn(w)
	w.P.pos=e.safe_exit
	w.P.vel=Vector3.ZERO
	w.P.on_ground=true
	check(walk(game,Vector2(e.threshold.x,e.threshold.z-4.1),155,.3) and e.armed,"se puede iniciar otro intento después de reaparecer")
	if not e.armed:
		quit(1)
		return
	w.P.adm.noai=false
	w.P.pos=Vector3(e.spawn.x,Land.ground(e.spawn.x,e.spawn.z+2.55),e.spawn.z+2.55)
	w.P.vel=Vector3.ZERO
	var hp:float=w.P.hp
	var told:=false
	for i in 200:
		e.tick(DT,w.P.pos)
		told=told or e.stage=="swipe_tell"
		if w.P.hp<hp: break
	check(told and w.P.hp<hp,"el ataque se anuncia antes de golpear con el daño nativo")
	w.P.adm.noai=true
	w.P.pos=Vector3(e.threshold.x,Land.ground(e.threshold.x,e.threshold.z-3.8),e.threshold.z-3.8)
	w.P.vel=Vector3.ZERO
	Combat.hurt(w,e.boss,10000.)
	e.tick(DT,w.P.pos)
	check(e.won and not e.stone.visible and e.boss.dead>0. and w.stats.kills.get("oso_primordial",0)==1,"derrotar al oso por el combate nativo abre la salida")
	check(w.loot.any(func(x):return x.item=="cristal" and x.n==4),"recompensa del encuentro")
	check(walk(game,Vector2(e.safe_exit.x,e.safe_exit.z),200,.45),"se puede salir a pie después de ganar")
	check(w.P.q==before and not w.has_meta("dungeons"),"no cambia la misión de Ilia ni activa la antigua mina")
	# Se reproduce una partida guardada dentro del recinto, sin tocar user:// de Yahya.
	w.P.pos=e.spawn
	var save_path:="user://oso-primordial-qa.json"
	check(SaveGame.save(w,save_path),"guarda la partida en el perfil de prueba aislado")
	w.P.pos=Land.ground(7.5,333.)*Vector3.UP+Vector3(7.5,0.,333.)
	check(SaveGame.load_game(w,save_path),"el formato actual sigue cargando")
	var from_saved_bed:bool=e.point_in_den(w.P.pos)
	var fresh_host:=Node3D.new()
	root.add_child(fresh_host)
	var resumed:=Encounter.install(fresh_host,game.bear_cave,w)
	check(resumed!=null and not resumed.stone.visible and not e.point_in_den(w.P.pos) and (not from_saved_bed or w.P.pos.distance_to(e.safe_exit)<.20),"reabrir una partida real nunca deja atrapado al jugador")
	w.P.pos=e.spawn
	var resume_host:=Node3D.new()
	root.add_child(resume_host)
	var inside_resume:=Encounter.install(resume_host,game.bear_cave,w)
	check(inside_resume!=null and not inside_resume.stone.visible and w.P.pos.distance_to(e.safe_exit)<.20,"un perfil cargado directamente dentro reaparece fuera del umbral abierto")
	print("OSO_PRIMORDIAL_QA_FINAL failures=",failures)
	quit(0 if failures==0 else 1)

func step(game:Node3D) -> void:
	var previous:Vector3=game.world.P.pos
	game.world.sim(DT)
	game.primordial_bear.tick(DT,previous)
	game.world.events.clear()

func walk(game:Node3D,where:Vector2,limit:int,tol:float) -> bool:
	var w=game.world
	for i in limit:
		var steer:=where-Vector2(w.P.pos.x,w.P.pos.z)
		if steer.length()<tol:
			w.input.fw=0.
			return true
		w.P.yaw=atan2(steer.x,steer.y)
		w.input.fw=1.
		w.input.run=false
		step(game)
	w.input.fw=0.
	return false

func check(ok:bool,label:String) -> void:
	print("OSO_PRIMORDIAL_QA ","OK " if ok else "FALLO ",label)
	if not ok: failures+=1
