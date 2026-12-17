extends SceneTree
const Horse:=preload("res://scripts/game/oath_horse.gd")
const Foot:=preload("res://scripts/game/horse_footing.gd")
const Land:=preload("res://landscape/valley_data.gd")
const Visual:=preload("res://scripts/game/creature_visual.gd")
const Ride:=preload("res://scripts/game/ride_motion.gd")
const DT:=1./60.
var bad:=0

func _initialize()->void:
	call_deferred("run")

func make(ridden:bool,finish:bool)->Visual:
	var v:=Visual.new()
	v.set_meta("coat_id","hoof_qa")
	v.set_meta("valley_natural_fauna",true)
	v.setup("caballo")
	root.add_child(v)
	v.scale=Vector3.ONE*(1.3 if ridden else 1.)
	var g:Horse.Gait=v.get_meta("mm_extra").horse
	g._motion_finish=finish
	if finish and g._footing==null: g._footing=Foot.new()
	return v

func sole(g:Horse.Gait,leg:int)->Vector3:
	var t:=g.skel.get_bone_pose(Horse.LEG0+leg*5+4)
	var length:=Horse.FRONT_FOOT.length() if leg<2 else Horse.HIND_FOOT.length()
	return g.root.global_transform*(t.origin+t.basis.y*length)

func measure(v:Visual,pace:float,ridden:bool,anchor:Vector2,motion:Vector2)->Dictionary:
	var g:Horse.Gait=v.get_meta("mm_extra").horse
	v.rotation.y=atan2(motion.x,motion.y)
	var prev:=PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO])
	var was:=PackedByteArray([0,0,0,0])
	var n:=0
	var drift:=0.
	var contact:=0.
	var max_drift:=0.
	var heel_high:=0.
	var previous_phase:=[0.,0.,0.,0.]
	var previous_duty:=0.
	var lift_off:Array[float]=[]
	var touchdown:Array[float]=[]
	var swing_floor:=INF
	var state:Dictionary={}
	for i in range(270):
		var p:=anchor+motion*pace*i*DT
		v.position=Vector3(p.x,Land.ground(p.x,p.y),p.y)
		v.anim({"id":"hoof_qa","tame":ridden,"wob":.3},pace,i*DT,DT)
		if ridden: state=Ride.horse(v)
		var gait:Dictionary=Horse.GAITS[g.gait]
		var local:=pace/g.root.global_transform.basis.get_scale().x
		var freq0:=.55+local*.2 if g.gait=="walk" else 1.25+local*.06
		var freq:=clampf(local*float(gait.duty)/float(gait.span),freq0,maxf(freq0,float(gait.hz)))
		var duty:=clampf(float(gait.span)*freq/local,Horse.DUTY_MIN[g.gait],float(gait.duty))
		for leg in 4:
			var at:=sole(g,leg)
			var phase:=fposmod(g.phase+float(gait.offs[leg]),1.)
			if i>25:
				var step:=1000.*Vector2(at.x-prev[leg].x,at.z-prev[leg].z).length()
				if phase<duty and previous_phase[leg]>=previous_duty:
					touchdown.append(step)
				elif phase>=duty and previous_phase[leg]<previous_duty:
					lift_off.append(step)
				var swing:=(phase-duty)/(1.-duty)
				if swing>.25 and swing<.75:
					swing_floor=minf(swing_floor,at.y-Land.ground(at.x,at.z))
			var supported:=phase>duty*.13 and phase<duty*.87
			if i>25 and supported and was[leg]!=0:
				n+=1
				var slide:=Vector2(at.x-prev[leg].x,at.z-prev[leg].z).length()
				drift+=slide
				var gap:=absf(at.y-Land.ground(at.x,at.z))
				contact+=gap
				heel_high=maxf(heel_high,gap)
				max_drift=maxf(max_drift,slide)
			was[leg]=int(supported)
			previous_phase[leg]=phase
			prev[leg]=at
		previous_duty=duty
	return {"gait":g.gait,"ticks":n,"step_mm":1000.*drift/n,"max_mm":1000.*max_drift,
		"floor_mm":1000.*contact/n,"max_floor_mm":1000.*heel_high,"seat":state,
		"lift_pairs":lift_off.size(),"land_pairs":touchdown.size(),
		"lift_mean_mm":mean(lift_off),"land_mean_mm":mean(touchdown),
		"lift_max_mm":lift_off.max(),"land_max_mm":touchdown.max(),
		"swing_min_mm":1000.*swing_floor}

func mean(values:Array[float])->float:
	var sum:=0.
	for value in values:
		sum+=value
	return sum/maxi(1,values.size())

func jitter(v:Visual)->int:
	var count:=0
	var g:Horse.Gait=v.get_meta("mm_extra").horse
	var p:=Vector2(7.5,333.)
	var label:=""
	for i in 65:
		var local:=3.2+(.082 if i%2==0 else -.082)
		p.y+=local*Horse.SCALE*DT
		v.position=Vector3(p.x,Land.ground(p.x,p.y),p.y)
		v.anim({"id":"hoof_qa","tame":false},local*Horse.SCALE,DT*i,DT)
		if label!="" and label!=g.gait: count+=1
		label=g.gait
	return count

func transition(v:Visual)->Vector3:
	var g:Horse.Gait=v.get_meta("mm_extra").horse
	var mounted:=true
	var p:=Vector2(90,401.)
	var result:=Vector3.ZERO
	var last:=Vector3.ZERO
	for i in range(250):
		var local:=2.05 if i<55 else lerpf(2.05,4.1,smoothstep(56.,112.,float(i)))
		if i>=165: local*=1.-smoothstep(165.,208.,float(i))
		var pace:=local*Horse.SCALE*1.3
		p.y+=pace*DT
		v.position=Vector3(p.x,Land.ground(p.x,p.y),p.y)
		v.anim({"id":"hoof_qa","tame":mounted},pace,float(i)*DT,DT)
		var heading:=g.seat_xf.basis.get_euler()
		var value:=Vector3(g.seat_xf.origin.y,g.nod_now,heading.x)
		if i>25:
			var change:=(value-last).abs()
			result=Vector3(maxf(result.x,change.x),maxf(result.y,change.y),maxf(result.z,change.z))
		last=value
	return result

func run()->void:
	check(Land.init_grid(),"suelo nativo")
	var parked:=make(false,Foot.enabled())
	var orig:Horse.Gait=parked.get_meta("mm_extra").horse
	check(orig._motion_finish==Foot.enabled(),"comparador mantiene el acabado sin cambiar el rig")
	var walk:=make(false,true)
	var old_walk:=make(false,false)
	var trot:=make(true,true)
	var old_trot:=make(true,false)
	var w:=measure(walk,1.65,false,Vector2(-330,166),Vector2(.94,-.342).normalized())
	var w0:=measure(old_walk,1.65,false,Vector2(-330,166),Vector2(.94,-.342).normalized())
	var t:=measure(trot,4.90,true,Vector2(86,399),Vector2(.91,-.415).normalized())
	var t0:=measure(old_trot,4.90,true,Vector2(86,399),Vector2(.91,-.415).normalized())
	print("PISADA_QA caminata antes=",w0," después=",w)
	print("PISADA_QA trote antes=",t0," después=",t)
	check(w.gait=="walk" and w.ticks>350 and w.step_mm<w0.step_mm*.45 and w.floor_mm<w0.floor_mm*.58,
		"caballo silvestre al paso: menor arrastre y apoyo local real")
	check(t.gait=="trot" and t.ticks>220 and t.step_mm<t0.step_mm*.60 and t.floor_mm<t0.floor_mm*.74,
		"caballo montado al trote: menor arrastre y apoyo local real")
	for sample:Dictionary in [w,t]:
		check(sample.lift_pairs>12 and sample.land_pairs>12 and
			sample.lift_mean_mm<10. and sample.land_mean_mm<10. and
			sample.lift_max_mm<30. and sample.land_max_mm<25. and sample.swing_min_mm>30.,
			"vuelo de casco sin tirón al despegar o aterrizar, con espacio sobre el suelo: "+sample.gait)
	check(not t.seat.is_empty() and t.seat.gait=="trot" and t.seat.off.is_finite(),
		"el jinete sigue leyendo la silla, balanceo y riendas")
	var smoother:=transition(make(true,true))
	var previous:=transition(make(true,false))
	check(smoother.x<.014 and smoother.y<.024 and smoother.z<.012,"silla y cuello sin salto al acelerar y detenerse")
	print("PISADA_QA transición máximos por cuadro (silla_m,nuca_rad,cabeceo_rad) antes=",previous," después=",smoother)
	var j0:=jitter(make(false,false))
	var j:=jitter(make(false,true))
	check(j0>30 and j<3,"umbrales con histéresis mantienen paso/trote sin alternar cada cuadro")
	var g:Horse.Gait=trot.get_meta("mm_extra").horse
	check(g.tack.visible,"silla montada permanece visible")
	trot.anim({"id":"hoof_qa","tame":true,"air":true},0.,6.,DT)
	check(g._footing.planted.count(1)==0 and g.gait=="stand" and sole(g,0).y>trot.position.y+.11,
		"salto recoge las manos y suelta todos los apoyos")
	for i in range(24):
		trot.anim({"id":"hoof_qa","tame":true},12.,6.1+DT*i,DT)
	check(g.gait=="gallop" and g._footing.planted.count(1)==0,"el galope usa su trayectoria anterior")
	print("PISADA_QA jitter_gait cambios_original=",j0," cambios_nuevo=",j)
	quit(bad)

func check(ok:bool,label:String)->void:
	print("PISADA_QA ","OK " if ok else "FALLO ",label)
	if not ok: bad+=1
