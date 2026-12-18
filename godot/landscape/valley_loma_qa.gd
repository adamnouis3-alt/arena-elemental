extends RefCounted
const Move := preload("res://scripts/sim/player_sim.gd")
static func require(ok:bool,msg:String)->bool:
	if not ok: push_error("LOMA_TEST_FAIL "+msg)
	return ok

static func run(game)->bool:
	var house=game.valley_loma
	var w=game.world
	var p=w.P
	var spawn:Vector3=p.pos
	var ang:float=p.yaw
	w.playing=true
	w.ui_open=false
	var local0:Vector3=house.to_local(p.pos)
	var ok:=require(local0.z>6.5 and local0.z<7.5,"porch spawn")
	w.input={"fw":1.0,"st":0.0,"run":false,"up":false,"down":false,"crouch":false,"guard":false,"use":false,"elf_stride":1.088}
	for i in 440: Move.update_player(w,1.0/60.0,0.)
	var reached:Vector3=house.to_local(p.pos)
	print("LOMA_TEST_ENTRY ",local0," -> ",reached)
	ok=require(reached.z<2.1 and reached.z>.15 and absf(reached.y-.281)<.06,"W crosses door and reaches room floor") and ok
	p.pos=house.to_global(Vector3(1.,.04,5.25));p.vel=Vector3.ZERO;p.yaw=PI*.5
	for i in 100: Move.update_player(w,1.0/60.0,0.)
	ok=require(house.to_local(p.pos).z>3.91,"facade stops player outside doorway") and ok
	p.pos=house.to_global(Vector3(-.79,.281,-1.34));p.vel=Vector3.ZERO;p.on_ground=true;p.yaw=PI*.5
	ok=require(house.begin_ladder(),"bottom ladder grab") and ok
	var max_step:=0.
	for i in 340:
		var prev:Vector3=p.pos
		if not house.ladder_active():break
		Move.update_player(w,1.0/60.0,0.)
		max_step=maxf(max_step,p.pos.distance_to(prev))
	var up:Vector3=house.to_local(p.pos)
	print("LOMA_TEST_LADDER_TOP ",up," max_step=",max_step)
	ok=require(not house.ladder_active() and absf(up.y-3.313)<.04 and max_step<.08,"continuous ascent, no teleport") and ok
	w.input.fw=0.
	for i in 20: Move.update_player(w,1.0/60.0,0.)
	ok=require(absf(house.to_local(p.pos).y-3.313)<.06 and p.on_ground,"loft supports feet") and ok
	ok=require(house.begin_ladder(),"top ladder grab") and ok
	w.input.fw=1.
	for i in 340:
		if not house.ladder_active():break
		Move.update_player(w,1.0/60.0,0.)
	var down:Vector3=house.to_local(p.pos)
	ok=require(not house.ladder_active() and absf(down.y-.281)<.06 and down.z<-.9 and down.z>-1.9,"continuous descent") and ok
	for r in [["bench",house.BENCH_EXIT],["bed",house.BED_EXIT]]:
		p.pos=house.to_global(r[1]);p.on_ground=true;p.vel=Vector3.ZERO
		ok=require(house.interact_rest() and house.rest_mode()==r[0],"begin rest "+r[0]) and ok
		var held:Vector3=p.pos
		for i in 12: Move.update_player(w,1.0/60.0,0.)
		ok=require(p.pos.distance_to(held)<.001 and p.vel.length()<.001,"physical rest holds even while walking") and ok
		game._sync_hero(0.)
		if r[0]=="bed" and is_instance_valid(game.planta_elf) and game.planta_elf.visible:
			ok=require(absf(game.planta_elf.global_transform.basis.y.y)<.03,"elf reclines at actual bed") and ok
		ok=require(house.interact_rest() and house.rest_mode()=="" and p.pos.distance_to(house.to_global(r[1]))<.001,"stand back up at safe floor") and ok
	Move.respawn(w)
	ok=require(house.to_local(p.pos).z>6.5,"default respawn stays at house") and ok
	p.pos=spawn;p.vel=Vector3.ZERO;p.yaw=ang;p.face=ang;p.vis_rot=ang
	w.input.fw=0.
	if ok: print("LOMA_NAV_QA_PASS")
	return ok

# Developer-only renders: actual map, house, poses and real renderer at defined positions.
static func capture(game) -> void:
	var house=game.valley_loma
	var w=game.world
	var p=w.P
	var n:=int(game.get_meta("loma_proof_frame",0))+1
	game.set_meta("loma_proof_frame",n)
	if "--loma-capture-sleep" in OS.get_cmdline_user_args():
		if n >= 29 and n <= 43:
			p.pos = house.to_global(Vector3(-.7,.281,.95))
			p.yaw = house.rotation.y
			p.on_ground = true
			p.sneak = false
			p.land_t = 0.
			p.face = p.yaw
			p.vis_rot = p.yaw
			p.vel = Vector3.ZERO
			game._sync_hero(0.)
			game.cam.position = house.to_global(Vector3(-.68,.64,2.25))
			game.cam.look_at(house.to_global(Vector3(-.70,.43,.95)))
			if n == 43: _save_frame.call_deferred(game,"Loma-Elfa-Pies")
		if n == 44:
			p.pos = house.to_global(house.BED_EXIT)
			p.on_ground = true
			house.interact_rest()
		if n == 78: _save_frame.call_deferred(game,"Loma-Elfa-Dormir")
		if n == 82:
			game.cam.position = house.to_global(Vector3(1.37, 4.77, -.19))
			game.cam.look_at(house.to_global(Vector3(1.4, 4.16, -.92))
			)
			game.cam.fov = 48.0
			_save_frame.call_deferred(game,"Loma-Elfa-Dedos")
		if n == 84: game.get_tree().quit()
		return
	if "--loma-capture-sit" in OS.get_cmdline_user_args():
		if n == 30:
			p.pos = house.to_global(house.BENCH_EXIT);p.on_ground = true
			house.interact_rest()
		if n >= 30:
			game._sync_hero(0.)
			var views:=[Vector3(-2.2,1.0,3.4),Vector3(-5.2,.95,1.03),Vector3(-3.4,1.6,-1.0)]
			var k:=clampi((n-60)/25,0,2)
			game.cam.position = house.to_global(views[k])
			game.cam.look_at(house.to_global(house.BENCH+Vector3(0,.45,0)))
			game.cam.fov = 50.0
			if n in [80,105,130]: _save_frame.call_deferred(game,"Loma-Sentada-%d" % n)
		if n == 135: game.get_tree().quit()
		return
	if n<55:return
	var shot:=""
	var eye:Vector3
	var look:Vector3
	if n <= 80:
		p.pos=house.to_global(Vector3(-.69,.035,7.16))
		p.yaw=PI*.5
		eye=Vector3(8.35,4.0,12.7); look=Vector3(.05,2.1,1.9)
		if n==80:shot="Loma-Planta-1-porche"
	elif n <= 112:
		p.pos=house.to_global(Vector3(-.68,.281,.95));p.yaw=PI*.34
		eye=Vector3(2.94,1.88,2.88);look=Vector3(-1.28,1.12,-.90)
		if n==112:shot="Loma-Planta-1-sala"
	elif n <= 144:
		p.pos=house.to_global(Vector3(-.56,3.313,-1.16));p.yaw=PI
		eye=Vector3(-1.18,4.97,-3.15);look=Vector3(.72,4.07,-1.17)
		if n==144:shot="Loma-Planta-1-desvan"
	elif n <= 191:
		p.pos=house.to_global(Vector3(2.07,.281,-.62));p.yaw=PI
		eye=Vector3(1.47,1.50,-2.62);look=Vector3(3.00,.68,-1.45)
		if game.loma_chest != null:
			if n==145:game.loma_chest.chest.set_open(false,true)
			if n==165:game.loma_chest.chest.set_open(true)
		if n==164:shot="Loma-Planta-1-cofre-cerrado"
		if n==191:shot="Loma-Planta-1-cofre-abierto"
	elif n <= 217:
		if n==192:
			p.pos=house.to_global(house.BENCH_EXIT);p.on_ground=true
			house.interact_rest()
		eye=Vector3(-.69,1.52,2.50);look=Vector3(-3.13,.99,.87)
		if n==217:shot="Loma-Planta-1-banco"
	elif n <= 243:
		if n==218:
			house.interact_rest()
			p.pos=house.to_global(house.BED_EXIT);p.on_ground=true
			house.interact_rest()
		eye=Vector3(.34,4.78,-.62);look=Vector3(1.48,4.05,-1.80)
		if n==243:shot="Loma-Planta-1-cama"
	else:
		game.get_tree().quit()
		return
	p.vel=Vector3.ZERO
	p.face=p.yaw;p.vis_rot=p.yaw
	game._sync_hero(0.)
	game.cam.position=house.to_global(eye)
	game.cam.look_at(house.to_global(look))
	game.cam.fov=65 if n<=80 else 68
	if not shot.is_empty(): _save_frame.call_deferred(game,shot)

static func _save_frame(game,shot:String) -> void:
	await RenderingServer.frame_post_draw
	var filename:=ProjectSettings.globalize_path("user://"+shot+".png")
	var result:int=game.get_viewport().get_texture().get_image().save_png(filename)
	print("LOMA_GPU_PROOF ",result," ",filename)
