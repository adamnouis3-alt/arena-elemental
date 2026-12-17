extends Node3D
## An actual lower-clearing flight, with one composed excursion per player approach.
## Traffic never affects gameplay or saves. The valley renderer supplies actual player activity.
const Land:=preload("res://landscape/valley_data.gd")
const Rig:=preload("res://landscape/valley_crow_flight_rig.gd")
const Whole:=preload("res://landscape/avian_flight_model.gd")
const WHOLE_ART:="res://assets/fauna_valle/crow_flight.glb"
const WHOLE_TOE:=-0.0008
const WHOLE_TURN:=PI
const DURATION:=11.65
const OBSERVE_DELAY:=.84
const TRIGGER_RADIUS:=6.70
const REARM_RADIUS:=14.8
const BODY_RADIUS:=.51
const CRUISE_BODY_TIP:=-.69
const STEPS:=186
const WAY:=[Vector3(-.64,2.18,-1.64),Vector3(1.37,3.10,-4.45),Vector3(5.58,3.59,-6.69),
	Vector3(10.47,4.12,-4.77),Vector3(12.55,4.55,-.20),Vector3(10.32,4.40,4.16),
	Vector3(5.54,4.10,6.70),Vector3(1.03,3.24,6.49),Vector3(-.21,2.66,4.67),Vector3(.61,1.98,1.88)]
var bird:Node3D
var gaze:AnimationPlayer
var rig:Rig
var avian:Node3D
var perch:=Transform3D.IDENTITY
var track:=Curve3D.new()
var track_length:=0.
var age:=0.
var dwell:=0.
var flying:=false
var warming_down:=false
var armed:=true
var checked:=false
var clear_to_fly:=false
var phase:=0.
var cols:RefCounted
var flights:=0
var obstacle_report:Dictionary={}
var viewer_dist:=INF
var path_angles:=Vector3.ZERO

func install(parked_bird:Node3D, perched_gaze:AnimationPlayer, draw_end:float, margin:float)->void:
	name="CornejaCircuitoDelClaro"
	bird=parked_bird
	gaze=perched_gaze
	perch=bird.transform
	avian=Whole.create(WHOLE_ART,self,draw_end,margin,WHOLE_TOE)
	if avian!=null:
		_pose_whole(perch)
		bird.hide()
		if gaze!=null: gaze.active=false
		if get_parent().has_meta("corneja_anim"): get_parent().remove_meta("corneja_anim")
	else:
		rig=Rig.new()
		add_child(rig)
		rig.install(bird,draw_end,margin)
		rig.transform=perch
	make_track()

func _pose_whole(pose:Transform3D)->void:
	avian.transform=pose*Transform3D(Basis(Vector3.UP,WHOLE_TURN),Vector3.ZERO)

func bind_clearance(grid:RefCounted) -> void:
	cols=grid
	checked=false

func make_track()->void:
	var coords:Array[Vector3]=[perch.origin]
	var origin:=bird.get_parent_node_3d().global_position
	for waypoint:Vector3 in WAY:
		var px:=origin.x+waypoint.x
		var pz:=origin.z+waypoint.z
		coords.append(Vector3(waypoint.x,Land.ground(px,pz)-origin.y+waypoint.y,waypoint.z))
	coords.append(perch.origin)
	track.bake_interval=.093
	for i in coords.size():
		var p:=coords[i]
		var incoming:=coords[maxi(0,i-1)]
		var outgoing:=coords[mini(coords.size()-1,i+1)]
		var mid:Vector3=(outgoing-incoming)*.150
		if i==0: mid=-perch.basis.z*.27+Vector3.UP*.17
		if i==coords.size()-1: mid=-perch.basis.z*.29-Vector3.UP*.055
		track.add_point(p,-mid,mid)
	track_length=track.get_baked_length()

func camera_target()->Vector3:
	return bird.to_global(Vector3(0.,.207,-.038))

func tick_view(player_position:Vector3,active:bool,dt:float)->void:
	if not active or dt<=0. or bird==null: return
	var ah:=bird.get_parent_node_3d().global_position
	var distance:=Vector2(player_position.x-ah.x,player_position.z-ah.z).length()
	viewer_dist=distance
	if avian!=null and not flying: avian.rest_step(dt,distance<29.)
	if flying:
		advance(minf(.10,dt))
		return
	if distance>REARM_RADIUS:
		dwell=0.
		armed=true
	if not armed or distance>TRIGGER_RADIUS:
		dwell=0.
		return
	if absf(player_position.y-ah.y)>2.7 or cols==null:
		dwell=0.
		return
	if not checked:
		checked=true
		clear_to_fly=validate_course()
	if not clear_to_fly: return
	dwell+=dt
	if dwell>=OBSERVE_DELAY:
		armed=false
		flying=true
		warming_down=false
		age=0.
		phase=.05
		path_angles=perch.basis.get_euler()
		flights+=1
		if gaze!=null: gaze.active=false

func distance_at(time:float)->float:
	var x:=clampf(time/DURATION,0.,1.)
	const UP:=.115
	const DOWN:=.142
	const UNIT:=1.-(UP+DOWN)*.5
	if x<UP: return track_length*x*x/(2.*UP*UNIT)
	if x>1.-DOWN: return track_length*(1.-(1.-x)*(1.-x)/(2.*DOWN*UNIT))
	return track_length*(x-UP*.5)/UNIT

func advance(dt:float)->void:
	age=minf(age+dt,DURATION)
	if age>=DURATION:
		flying=false
		warming_down=false
		bird.transform=perch
		if avian!=null:
			_pose_whole(perch)
			avian.reset_perch()
		else:
			rig.transform=perch
			rig.pose(0.,0.,0.,0.,0.,0.)
			if gaze!=null: gaze.active=viewer_dist<27.5
		return
	var d:=distance_at(age)
	var earlier:=track.sample_baked(maxf(0.,d-.21),true)
	var point:=track.sample_baked(d,true)
	var later:=track.sample_baked(minf(track_length,d+.21),true)
	var dir:=(later-earlier).normalized()
	var early:=track.sample_baked(maxf(0.,d-.90),true)
	var late:=track.sample_baked(minf(track_length,d+.90),true)
	var angle_before:=atan2(earlier.x-early.x,earlier.z-early.z)
	var angle_after:=atan2(late.x-later.x,late.z-later.z)
	var turn:=wrapf(angle_after-angle_before,-PI,PI)
	var bank:=clampf(turn*1.72,-.63,.63)
	var tail:=DURATION-age
	var ramp:=smoothstep(.0,.56,age)*smoothstep(.0,.88,tail)
	var yaw:=lerp_angle(perch.basis.get_euler().y,atan2(-dir.x,-dir.z),ramp)
	var flare:=smoothstep(.19,1.14,tail)*(1.-smoothstep(.90,1.76,tail))
	var pitch:=clampf(atan2(dir.y,Vector2(dir.x,dir.z).length())*.72,-.33,.41)*ramp
	pitch+=.23*flare
	# Banks and trajectory pitch belong to the flight rig, not to the evolving body tuck.
	var follow:=1.-exp(-dt*18.)
	path_angles=Vector3(lerpf(path_angles.x,pitch,follow),lerp_angle(path_angles.y,yaw,follow),
		lerpf(path_angles.z,bank*ramp,follow))
	var flight:=Transform3D(Basis.from_euler(path_angles),point)
	if avian!=null:
		# The baked rig already supplies the chest and limb motion; only trajectory tilt.
		bird.transform=flight
		_pose_whole(flight)
		avian.flight_step(age,DURATION,not (4.38<age and age<4.96),1.10-.16*smoothstep(.35,2.1,age))
		warming_down=tail<1.46
		return
	# Roll the original perched torso forward around both actual wing sockets. Since
	# the axis is X, both shoulders remain perfectly coincident with the independent wing rig.
	var airborne_lean:=smoothstep(.10,.76,age)*smoothstep(.26,1.47,tail)
	var lean:=Basis(Vector3.RIGHT,CRUISE_BODY_TIP*airborne_lean)
	var center:=Vector3(0.,Rig.SHOULDER.y,Rig.SHOULDER.z)
	bird.transform=flight*Transform3D(lean,center-lean*center)
	warming_down=tail<1.46
	var glide:=smoothstep(4.20,4.42,age)*(1.-smoothstep(4.83,5.04,age))
	var freq:=lerpf(5.45,4.40,smoothstep(.35,2.1,age)) + .61*flare
	phase+=TAU*freq*dt
	var flap:=sin(phase)+.12*sin(phase*2.-.74)
	flap=flap*.88*(1.-glide*.74)+glide*.085
	var spread:=smoothstep(.03,.31,age)*smoothstep(.02,.53,tail)
	var tuck:=smoothstep(.19,.62,age)*smoothstep(.29,1.26,tail)
	rig.transform=flight
	rig.pose(spread,flap,bank,.26+flare*.55,phase,tuck)
	if gaze!=null: gaze.active=false

func validate_course()->bool:
	var least_ground:=INF
	var closest:=INF
	var block := Vector3.INF
	var host:=bird.get_parent_node_3d()
	var origin:=host.global_position
	for n in range(STEPS+1):
		var raw:=track.sample_baked(track_length*float(n)/STEPS,true)
		var at:=host.to_global(raw)
		var ground:=Land.ground(at.x,at.z)
		least_ground=minf(least_ground,at.y-ground)
		if at.y-ground<1.08: block=at
		if cols==null: continue
		var y0:=at.y-.25
		var y1:=at.y+.76
		for row:Dictionary in cols.call(&"near_cols",at.x,at.z):
			if row.get("off",false) or str(row.get("t",""))=="tocon_corneja": continue
			if y1<float(row.get("y0",-INF)) or y0>float(row.get("y1",INF)): continue
			var sep:=Vector2(at.x-float(row.x),at.z-float(row.z)).length()-float(row.r)-BODY_RADIUS
			closest=minf(closest,sep)
			if sep<0.: block=at
	obstacle_report={"clear":block==Vector3.INF,"ground_m":least_ground,"solid_m":closest,"block":block,"track_m":track_length,"sample_n":STEPS+1}
	print("CORNEJA_VUELO_RUTA ",obstacle_report)
	return block==Vector3.INF
