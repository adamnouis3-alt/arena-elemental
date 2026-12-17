extends SceneTree
const CV:=preload("res://scripts/game/creature_visual.gd")
const Deer:=preload("res://scripts/game/valley_deer_stride.gd")
const Pace:=preload("res://scripts/game/valley_animal_pace.gd")
var bad:=0

func _initialize()->void:
	call_deferred("run")

func specimen(kind:String,is_valley:bool)->Node3D:
	var c:=CV.new()
	if is_valley: c.set_meta("valley_natural_fauna",true)
	c.setup(kind)
	root.add_child(c)
	return c

func run()->void:
	var max_slip:=0.
	var swing_max:=0.
	for i in 60:
		var p:=float(i)*.01
		var point:=Deer.foot(p,.84,.69,.14)
		max_slip=maxf(max_slip,absf(point.x+.84*p-.84*.69*.5))
	for i in 30:
		var p:=.70+float(i)*.01
		swing_max=maxf(swing_max,Deer.foot(p,.84,.69,.14).y)
	check(max_slip<.0004,"stance hoof fixed while torso moves .50 m")
	check(absf(swing_max-.14)<.002,"hoof lifts just during return arc")
	check(Pace.wolf("walk",1.56)==0 and Pace.wolf("trot",1.56)==1 and Pace.wolf("run",3.9)==2,"wolf stable at walk/trot/run thresholds")
	check(Pace.bear("walk",1.31)==0 and Pace.bear("run",1.31)==1,"bear cannot chatter across walk/run threshold")
	var deer:=specimen("ciervo",true)
	var legacy:=specimen("ciervo",false)
	check(deer.head.find_child("AnimeEyeL",true,false)==null and legacy.head.find_child("AnimeEyeL",true,false)!=null,"only Valley deer disables added eye spheres")
	check(deer.head.find_child("Head, ears, eyes and antlers",true,false)!=null,"native deer head still contains sculpted eyes")
	var o:={"wob":.3,"pose":0,"hp":100.,"graze":false,"y":0.}
	var baseline:=OS.get_cmdline_user_args().has("--locomocion-fauna-base")
	for i in 180:
		deer.anim(o,1.3,float(i)/60.,1./60.)
		legacy.anim(o,1.3,float(i)/60.,1./60.)
	check(deer.has_meta("valley_deer_stride")!=baseline and not legacy.has_meta("valley_deer_stride"),"native visual gait switch and A/B isolation")
	if not baseline:
		var worst:=0.
		var samples:=0
		var sole:=Vector3(0.,-.9826,.05)
		for j in 108:
			var before_p:float=deer.get_meta("valley_deer_stride").phase
			var before:Vector3=deer.legs[0].global_transform*sole
			deer.position.z+=1.3/60.
			deer.anim(o,1.3,3.+float(j)/60.,1./60.)
			var after_p:float=deer.get_meta("valley_deer_stride").phase
			if after_p>before_p and after_p<.6 and before_p<.6:
				var after:Vector3=deer.legs[0].global_transform*sole
				worst=maxf(worst,before.distance_to(after))
				samples+=1
		check(samples>40 and worst<.002,"actual native deer translates with hoof drift <2 mm per planted frame")
		var last:float=deer.get_meta("valley_deer_stride").phase
		for i in 60: deer.anim(o,0.,3.+float(i)/60.,1./60.)
		check(absf(float(deer.get_meta("valley_deer_stride").phase)-last)<.00001,"phase stops when no ground distance travelled")
		o.graze=true
		for i in 60: deer.anim(o,0.,4.+float(i)/60.,1./60.)
		check(deer.head.rotation.x>.76 and absf(deer.legs[0].rotation.x)<.001,"graze lowers head with planted legs")
		o.flee_t=4.
		o.y=.39
		for i in 18: deer.anim(o,6.1,5.+float(i)/60.,1./60.)
		check(deer.head.rotation.x<.49 and deer.legs[1].rotation.x<-.39,"startled deer lifts gaze and tucks legs only in leap")
	var bear:=specimen("oso",true)
	var urkhan:=specimen("oso",true)
	var b:={"pose":0,"atk":0.,"hp":100.}
	var state:Dictionary=bear.get_meta("dragon_glb")
	var boss:Dictionary=urkhan.get_meta("dragon_glb")
	bear.anim(b,.16,0.,1./60.)
	urkhan.anim({"oso_primordial":true,"boss":true,"pose":0,"hp":100.},.16,0.,1./60.)
	check(String(boss.cur)=="walk" and String(state.cur)==("walk" if baseline else "idle"),"Urkhan keeps original cadence")
	b.pose=1
	bear.anim(b,4.,1.,1./60.)
	check(String(state.cur)=="swipe","native strike clips still override pacing")
	quit(1 if bad>0 else 0)

func check(ok:bool,label:String)->void:
	if not ok: bad+=1
	print(("PASS " if ok else "FAIL ")+label)
