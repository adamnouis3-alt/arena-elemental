extends Node3D
## Encuentro de una sola arena. El estado no forma parte de las partidas guardadas.
const Mobs:=preload("res://scripts/sim/mobs.gd")
const PlayerSim:=preload("res://scripts/sim/player_sim.gd")
const Land:=preload("res://landscape/valley_data.gd")
const TITLE:="Urkhan, el Oso Primero"
const TAG:="oso_primordial"
const SCALE:=1.52
const HEALTH:=660.
const LEVEL:=7

var world
var threshold:=Vector3.ZERO
var safe_exit:=Vector3.ZERO
var spawn:=Vector3.ZERO
var width:=0.
var bounds:=Rect2()
var boss:Dictionary={}
var barriers:Array[Dictionary]=[]
var stone:Node3D
var raised:=0.
var won:=false
var armed:=false
var entered:=false
var stage:="intro"
var time_left:=0.
var cooldown:=0.
var enraged:=false
var rush:=Vector2.ZERO
var landed:=false
var pattern:=0

static func install(host:Node3D,cave:Node3D,w) -> Node3D:
	if cave==null or not cave.has_meta("boss_spawn") or not cave.has_meta("arena_threshold") or not cave.has_meta("arena_safe_exit"):
		return null
	var run:=new()
	run.name="OsoPrimordial"
	run.world=w
	run.threshold=cave.get_meta("arena_threshold")
	run.safe_exit=cave.get_meta("arena_safe_exit")
	run.spawn=cave.get_meta("boss_spawn")
	run.width=float(cave.get_meta("arena_gate_width",6.7))
	run.bounds=cave.get_meta("arena_bounds",Rect2(Vector2(run.spawn.x-6.5,run.spawn.z-6.),Vector2(13.,14.)))
	host.add_child(run)
	run.prepare_gate(cave)
	# Tras cargar se abre la guarida y se deja el control antes del umbral.
	if run.point_in_den(w.P.pos):
		w.P.pos=run.safe_exit
		w.P.vel=Vector3.ZERO
		w.msg("La roca se ha abierto. Estás a salvo antes del umbral.")
	print("OSO_PRIMORDIAL_READY sitio=",run.spawn," umbral=",run.threshold," ancho=",run.width)
	return run

func point_in_den(p:Vector3) -> bool:
	var xz:=Vector2(p.x,p.z)
	var within:bool=bounds.grow(.5).has_point(xz)
	if p.z<=threshold.z-.90 and p.z>=spawn.z-24. and absf(p.x-threshold.x)<width*.5+1.:
		within=true
	return within and absf(p.y-Land.ground(p.x,p.z))<4.2

func trigger(p:Vector3) -> bool:
	return p.z<threshold.z-2.85 and point_in_den(p)

func tick(dt:float,previous:Vector3) -> void:
	if not world.playing: return
	var coop = load("res://scripts/net/coop.gd").of(world)
	if (coop!=null and coop.role()!="solo") or world.P.dead>0:
		if armed: reset()
		entered=false
		return
	if won: return
	var p:Vector3=world.P.pos
	var grounded:bool=not world.P.fly and world.P.mount==null
	if not armed:
		# No activa al acercarse a la montaña por el exterior ni por encima de la bóveda.
		if grounded and previous.z>=threshold.z-1.6 and p.z<threshold.z-.1 and point_in_den(p+Vector3(0.,0.,-.95)):
			entered=true
		if not point_in_den(p) and p.z>=threshold.z+.2: entered=false
		if entered and grounded and trigger(p):
			begin()
		return
	if not alive():
		defeated()
		return
	if world.P.fly or p.z<threshold.z-49. or absf(p.x-threshold.x)>35.:
		reset()
		entered=false
		return
	# Segunda barrera contra atravesar la losa en un solo frame al hacer dash.
	if previous.z<threshold.z and p.z>threshold.z-.39 and absf(previous.x-threshold.x)<=width*.5+.9:
		world.P.pos=Vector3(previous.x,Land.ground(previous.x,threshold.z-.62)+.025,threshold.z-.62)
		world.P.vel.z=minf(0.,world.P.vel.z)
	raised=minf(1.,raised+dt*2.7)
	stone.position.y=threshold.y+lerpf(4.5,0.,smoothstep(0.,1.,raised))
	if world.P.adm.noai: return
	update_bear(dt)

func alive() -> bool:
	return not boss.is_empty() and not boss.get("gone",false) and not boss.get("dead",false) and float(boss.get("hp",0.))>0.

func begin() -> void:
	if armed or won: return
	boss=Mobs.mk_mob(world,"oso",spawn.x,spawn.z,null,{"lvl":LEVEL,"rar":0})
	boss[TAG]=true
	boss.name_custom=TITLE
	boss.boss=true
	boss.fight=true
	boss.home={"x":spawn.x,"z":spawn.z}
	boss.lvl=LEVEL
	boss.hp=HEALTH
	boss.max=HEALTH
	boss.xpv=275
	boss.vscale*=SCALE
	boss.cy*=SCALE
	boss.r*=SCALE
	boss.sc*=SCALE
	boss.pos=spawn
	boss.atk=0.
	boss.rot_y=0.
	boss.pose=3
	boss.st="walk"
	stage="intro"
	time_left=1.38
	cooldown=1.0
	pattern=0
	enraged=false
	landed=false
	armed=true
	raised=0.
	gate(true)
	world.msg("La piedra sella la garganta. "+TITLE+" despierta.")
	roar(.46)

func reset() -> void:
	if not boss.is_empty():
		Mobs.remove_ent(world,boss)
	boss={}
	armed=false
	gate(false)

func defeated() -> void:
	gate(false)
	won=true
	armed=false
	world.msg("Ha caído "+TITLE+". La garganta vuelve a abrirse.")
	world.fx({"k":"shake","a":.15})

func gate(closed:bool) -> void:
	world.set_meta("oso_primordial_sellado",closed)
	for col in barriers: col.off=not closed
	if stone!=null:
		stone.visible=closed
		stone.position.y=threshold.y+(4.5 if closed else 0.)

func prepare_gate(cave:Node3D) -> void:
	# La simulación nativa usa una hilera de pilares finitos; los bordes se embeben en la caliza.
	var count:=maxi(2,ceili(width/.46))
	for i in range(count+1):
		var x:=threshold.x+lerpf(-width*.55,width*.55,float(i)/float(count))
		var y:=Land.ground(x,threshold.z)
		var c:Dictionary=world.cols.add_col_h(x,threshold.z,.46,5.9,y,"cueva_sello")
		c.off=true
		barriers.append(c)
	stone=Node3D.new()
	stone.name="DerrumbeDelUmbral"
	add_child(stone)
	stone.global_position=threshold
	var rng:=RandomNumberGenerator.new()
	rng.seed=401837
	var source:=cave.get_node_or_null("MacizoKarstico") as MeshInstance3D
	for j in 4:
		for i in range(7 if j<2 else 6):
			var brock:=MeshInstance3D.new()
			brock.mesh=angular_stone(rng)
			brock.name="DienteCalizo"
			var row_count:=7 if j<2 else 6
			var x:=lerpf(-width*.5,width*.5,float(i)/float(row_count-1))*lerpf(1.,.87,float(j)/3.)
			var world_y:=Land.ground(threshold.x+x,threshold.z)-threshold.y
			brock.position=Vector3(x,world_y+float(j)*.87+rng.randf_range(.15,.43),rng.randf_range(-.27,.35))
			brock.scale=Vector3(rng.randf_range(.65,1.02),rng.randf_range(.56,.82),rng.randf_range(.67,.94))
			brock.rotation=Vector3(rng.randf_range(-.55,.55),rng.randf_range(0.,TAU),rng.randf_range(-.41,.4))
			if source!=null: brock.material_override=source.material_override
			brock.set_meta("no_toon",true)
			stone.add_child(brock)
	gate(false)

static func angular_stone(rng:RandomNumberGenerator) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var v:Array[Vector3]=[]
	for j in 3:
		for i in 7:
			var a:=float(i)*TAU/7.+float(j)*.26
			var r:=rng.randf_range(.70,1.18)*([.67,1.,.73][j] as float)
			v.append(Vector3(cos(a)*r,float(j-1)*.84+rng.randf_range(-.17,.17),sin(a)*r))
	for j in 2:
		for i in 7:
			var a:=j*7+i
			var b:=j*7+(i+1)%7
			face(st,v[a],v[b],v[b+7])
			face(st,v[a],v[b+7],v[a+7])
	for i in 7:
		face(st,v[i],Vector3(0.,-.98,0.),v[(i+1)%7])
		face(st,v[i+14],v[(i+1)%7+14],Vector3(0.,1.02,0.))
	st.generate_normals()
	return st.commit()

static func face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3) -> void:
	var color:=Color(.53,.48,.0,0.)
	for q:Vector3 in [a,b,c]:
		st.set_color(color)
		st.add_vertex(q)

func roar(amplitude:float) -> void:
	var at:Vector3=boss.pos
	world.fx({"k":"roar","n":TITLE,"x":at.x,"z":at.z})
	world.fx({"k":"shake","a":amplitude})

func update_bear(dt:float) -> void:
	var p:Vector3=world.P.pos
	var at:Vector3=boss.pos
	var delta:=Vector2(p.x-at.x,p.z-at.z)
	var distance:=delta.length()
	var aim:=delta.normalized()
	cooldown=maxf(0.,cooldown-dt)
	boss.flash=maxf(0.,float(boss.flash)-dt)
	boss.slow=maxf(0.,float(boss.slow)-dt)
	boss.bar_t=5.
	boss.mv=0.
	boss.vx=0.
	boss.vz=0.
	time_left-=dt
	if not enraged and float(boss.hp)<=HEALTH*.44 and stage in ["hunt","recover"]:
		enraged=true
		stage="intro"
		time_left=1.02
		cooldown=.78
		boss.pose=3
		roar(.62)
		world.msg("Urkhan se alza. La montaña tiembla.")
		return
	match stage:
		"intro":
			face_target(aim,dt,4.0)
			if time_left<=0.:
				stage="hunt"
				boss.pose=0
		"hunt":
			face_target(aim,dt,7.0)
			if cooldown<=0. and distance<14. and absf(p.y-at.y)<2.9:
				pattern+=1
				if distance<=3.35:
					stage="swipe_tell"
					time_left=.57 if enraged else .76
					boss.pose=1
					return
				if distance>=4.0 and (pattern%2==0 or enraged):
					stage="rush_tell"
					time_left=.57 if enraged else .83
					boss.pose=3
					rush=aim
					roar(.22)
					return
			if distance>2.65: stride(aim,5.8 if enraged else 4.65,dt)
		"swipe_tell":
			face_target(aim,dt,3.8)
			if time_left<=0.:
				if distance<3.36 and absf(p.y-at.y)<2.1: hit(36. if enraged else 27.,aim,5.)
				stage="recover"
				time_left=.72 if enraged else 1.03
				cooldown=.89 if enraged else 1.34
				boss.pose=0
		"rush_tell":
			if time_left<=0.:
				stage="rush"
				time_left=.70
				landed=false
				boss.pose=0
		"rush":
			face_target(rush,dt,11.)
			stride(rush,13.4 if enraged else 11.6,dt)
			if not landed and distance<2.8 and absf(p.y-at.y)<2.1:
				landed=true
				hit(43. if enraged else 32.,rush,7.)
			if time_left<=0. or boss.mv<1.:
				stage="recover"
				time_left=1.03
				cooldown=1.52
				boss.pose=0
		"recover":
			if time_left<=0.:
				stage="hunt"

func face_target(dir:Vector2,dt:float,speed:float) -> void:
	if dir.length_squared()>.01:
		boss.rot_y=lerp_angle(float(boss.rot_y),atan2(dir.x,dir.y),minf(1.,dt*speed))

func stride(dir:Vector2,speed:float,dt:float) -> void:
	var pos:Vector3=boss.pos
	var from:=Vector2(pos.x,pos.z)
	var target:=from+dir*speed*dt
	target.x=clampf(target.x,bounds.position.x+.8,bounds.end.x-.8)
	target.y=clampf(target.y,bounds.position.y+.7,minf(threshold.z-2.0,bounds.end.y-.7))
	var after:Vector2=world.cols.push_out_xz(target.x,target.y,minf(1.48,float(boss.r)*.79),pos.y,3.)
	if not bounds.has_point(after): return
	var g:=Land.ground(after.x,after.y)
	# Evita ascender por encima de la bóveda o atravesar un escalón de la pared.
	if absf(g-pos.y)>.58: return
	boss.mv=after.distance_to(from)/maxf(.001,dt)
	boss.pos=Vector3(after.x,g,after.y)

func hit(amount:float,dir:Vector2,push:float) -> void:
	var result:=PlayerSim.damage_player(world,amount,dir.x*push,dir.y*push)
	if result=="parry" or result=="perfect":
		time_left=.92
		landed=true
	else:
		world.fx({"k":"shake","a":.40})

static func aging(visual:Node3D) -> void:
	# BearRig gives each visual its own palette, so other bears are not recolored.
	for item in visual.get("mats"):
		if item is ShaderMaterial and item.get_meta("valley_bear_coat",false):
			item.set_shader_parameter("coat_tint",Color("#ada59c"))
			item.set_shader_parameter("primordial",true)
			continue
		var mat:=item as StandardMaterial3D
		if mat==null: continue
		var nm:=String(mat.resource_name).to_lower()
		if "eye" in nm:
			mat.albedo_color=mat.albedo_color.lerp(Color("#b59a6b"),.32)
		elif not ("mouth" in nm or "claw" in nm or "tooth" in nm):
			mat.albedo_color*=Color(.67,.74,.81,1.)
			mat.roughness=maxf(.86,mat.roughness)
