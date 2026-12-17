extends Node3D
## Golden eagle flyby at Mirador de la Umbría. Driven by the same world/view
## contract as other ambient wildlife; there is no autonomous per-frame loop.
const Land:=preload("res://landscape/valley_data.gd")
const FlightBody:=preload("res://landscape/valley_eagle_flight_body.gd")
const Wings:=preload("res://landscape/valley_eagle_wings.gd")
const Whole:=preload("res://landscape/avian_flight_model.gd")
const WHOLE_ART:="res://assets/fauna_valle/eagle_flight.glb"
const WHOLE_TOE:=-1.6e-05
const WHOLE_CHEST:=Vector3(0.,0.66,0.08)
const BASE_FLAG:="--aguila-vuelo-base"
const REACH:=9.6
const REARM:=18.
const PERCH_LOOK:=1.55
const DURATION:=24.8
const SHOULDER:=Vector3(0.,.61,-.028)
const POINTS:=[Vector4(0.,0.,0.,0.),Vector4(.85,3.7,2.55,.65),Vector4(1.9,10.5,6.6,2.1),
	Vector4(4.,26.,11.,7.),Vector4(7.,49.,14.,24.),Vector4(10.,46.,16.,51.),
	Vector4(13.,21.,14.,65.),Vector4(16.,-6.,12.,51.),Vector4(19.,-10.,9.,26.),
	Vector4(21.3,1.8,6.35,10.),Vector4(22.7,7.8,3.1,3.3),Vector4(23.8,3.2,1.23,.86),Vector4(DURATION,0.,0.,0.)]
var perch:Node3D
var avian:Node3D
var visible_body:Node3D
var torso_pivot:Node3D
var rig:Skeleton3D
var feather_mesh:MeshInstance3D
var body_morphs:Array[MeshInstance3D]=[]
var phase:float=-1.
var launched_count:=0
var landed_count:=0
var _ready_timer:=0.
var _armed:=true
var _start:=Vector3.ZERO
var _perch_basis:=Basis.IDENTITY
var _clear_route:=false

func bind(bird:Node3D)->void:
	name="VueloAguilaReal"
	perch=bird
	avian=Whole.create(WHOLE_ART,self,215.,14.,WHOLE_TOE)
	_start=perch.to_global(WHOLE_CHEST if avian!=null else SHOULDER)
	_perch_basis=perch.global_basis.orthonormalized()
	_clear_route=_valid_airspace()
	if avian!=null:
		avian.position=-WHOLE_CHEST
		global_transform=Transform3D(_perch_basis,_start)
		perch.hide()
		show()
	if not _clear_route: push_warning("Aguila real: ruta no despejada en esta configuración del valle")

func tick_view(player_position:Vector3, active:bool, dt:float)->void:
	if not active or not _clear_route or perch==null:return
	if phase>=0.:
		phase+=minf(dt,.10)
		if phase>=DURATION:
			_finish()
		else:
			_pose(phase)
		return
	var distance:=Vector2(player_position.x,player_position.z).distance_to(Vector2(_start.x,_start.z))
	if avian!=null: avian.rest_step(dt,distance<58.)
	if distance>REARM:
		_armed=true
	if distance>REACH or absf(player_position.y-_start.y)>3.6 or not _armed:
		_ready_timer=0.
		return
	_ready_timer+=minf(dt,.10)
	if _ready_timer>=PERCH_LOOK:_launch()

func camera_target()->Vector3:
	return global_position if phase>=0. else _start

func route_point(t:float)->Vector3:
	var h:=clampf(t,0.,DURATION)
	var i:=0
	while i<POINTS.size()-2 and POINTS[i+1].x<h:i+=1
	var a:Vector4=POINTS[i]
	var b:Vector4=POINTS[i+1]
	var pre:Vector4=POINTS[maxi(i-1,0)]
	var post:Vector4=POINTS[mini(i+2,POINTS.size()-1)]
	var av:=Vector3(a.y,a.z,a.w)
	var bv:=Vector3(b.y,b.z,b.w)
	var dt:=b.x-a.x
	var avd:=(bv-Vector3(pre.y,pre.z,pre.w))/(b.x-pre.x)*dt
	var bvd:=(Vector3(post.y,post.z,post.w)-av)/(post.x-a.x)*dt
	var u:=(h-a.x)/dt
	var u2:=u*u
	var u3:=u2*u
	return _start+av*(2.*u3-3.*u2+1.)+avd*(u3-2.*u2+u)+bv*(-2.*u3+3.*u2)+bvd*(u3-u2)

func _valid_airspace()->bool:
	for i in range(1,151):
		var t:=float(i)*DURATION/151.
		var p:=route_point(t)
		var floor:=maxf(0.,Land.ground(p.x,p.z))
		var margin:=1.80 if t>1. and t<DURATION-1. else 1.43
		if p.y-floor<margin:return false
	return true

func _create_meshes()->void:
	torso_pivot=Node3D.new()
	torso_pivot.name="EagleFlightBodyPitch"
	add_child(torso_pivot)
	visible_body=perch.duplicate(0) as Node3D
	visible_body.name="GoldenEagleFlightBody"
	torso_pivot.add_child(visible_body)
	visible_body.transform=Transform3D(Basis.IDENTITY,-SHOULDER)
	for mesh:MeshInstance3D in visible_body.find_children("*","MeshInstance3D",true,false):
		mesh.visibility_range_end=215.
		mesh.visibility_range_end_margin=14.
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var source:=mesh.mesh as ArrayMesh
		if source!=null:
			var feet:=String(mesh.name).to_lower().contains("garras")
			mesh.mesh=FlightBody.variant(source,feet)
			body_morphs.append(mesh)
	rig=Wings.build(self)
	feather_mesh=rig.get_node("GoldenEagleFlightFeathers") as MeshInstance3D

func _launch()->void:
	if avian==null and rig==null:_create_meshes()
	_ready_timer=0.
	_armed=false
	phase=0.
	launched_count+=1
	_pose(phase)
	perch.hide()
	show()

func _finish()->void:
	phase=-1.
	landed_count+=1
	if avian==null:
		hide()
		perch.show()
	else:
		global_transform=Transform3D(_perch_basis,_start)
		avian.reset_perch()

# The authored leg push starts before translating the flight path. A
# Hermite remap holds the perch through preload and decelerates at contact.
func _motion_time(t:float)->float:
	const PUSH:=.24
	const CATCH:=1.10
	const BRAKE:=.90
	const PLANT:=.11
	if t<PUSH: return 0.
	if t<CATCH:
		var u:float=(t-PUSH)/(CATCH-PUSH)
		return CATCH*u*u*(3.-2.*u)+(CATCH-PUSH)*u*u*(u-1.)
	if t>=DURATION-PLANT: return DURATION
	if t>DURATION-BRAKE:
		var u:float=(t-(DURATION-BRAKE))/(BRAKE-PLANT)
		return DURATION-BRAKE+BRAKE*u*u*(3.-2.*u)+(BRAKE-PLANT)*u*(1.-u)*(1.-u)
	return t

func _pose(t:float)->void:
	var course:=_motion_time(t) if avian!=null else t
	var p:=route_point(course)
	var past:=route_point(course-.072)
	var next:=route_point(course+.072)
	var v:=next-past
	var dir:=Vector3(v.x,0.,v.z).normalized()
	var farther:=route_point(course+.56)-next
	var far_dir:=Vector3(farther.x,0.,farther.z).normalized()
	var yaw_change:=atan2(dir.cross(far_dir).y,dir.dot(far_dir))
	var travel_basis:=Basis.looking_at(dir,Vector3.UP,true)
	var depart:=smoothstep(0.,.73,course)
	var settle:=1.-smoothstep(DURATION-.84,DURATION,course)
	var in_air:=depart*settle
	var bank:=clampf(yaw_change*1.35,-.67,.67)*in_air
	# The body feathers settle back; wings remain in the flight plane, not the perched spine plane.
	global_transform=Transform3D(_perch_basis.slerp(travel_basis,in_air)*Basis(Vector3.BACK,bank),p)
	if avian!=null:
		var flap:=t<4.9 or (9.6<t and t<11.4) or t>DURATION-3.0
		avian.flight_step(t,DURATION,flap,.94)
		return
	var brake:=smoothstep(DURATION-3.15,DURATION-.95,t)*(1.-smoothstep(DURATION-.64,DURATION,t))
	torso_pivot.rotation.x=(.96-clampf(v.y/maxf(Vector2(v.x,v.z).length(),.04),-.48,.55)*.32-brake*.52)*in_air
	var takeoff:=(1.-smoothstep(3.,5.,t))*smoothstep(0.,.34,t)
	var pulse:=smoothstep(9.55,10.12,t)*(1.-smoothstep(11.,11.75,t))*.40
	var effort:=maxf(maxf(takeoff,brake*.77),pulse)
	var spread:=smoothstep(.06,.48,t)*(1.-smoothstep(DURATION-.77,DURATION-.05,t))
	# Visible talons push off and extend before contact; in cruise the
	# ankle folds backwards under the belly and the redundant folded wing mass seats down.
	var tuck:=smoothstep(.55,1.90,t)*(1.-smoothstep(DURATION-2.0,DURATION-.66,t))
	for mesh in body_morphs: mesh.set_blend_shape_value(0,tuck)
	Wings.pose(rig,t,spread,effort,brake)
	feather_mesh.visible=spread>.21
