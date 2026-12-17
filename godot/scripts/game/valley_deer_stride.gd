extends RefCounted
## Local pose only: displacement drives stride phase. The original herd/flee/avoidance AI owns world movement.
const WALK_OFF:=[0.,.21,.50,.71]
const BOUND_OFF:=[0.,.44,.14,.56]

static func foot(phase:float,stride_m:float,duty:float,lift_m:float) -> Vector2:
	var s:=fposmod(phase,1.)
	var edge:=stride_m*duty*.5
	if s<duty:
		return Vector2(edge-stride_m*s,0.)
	var u:=(s-duty)/(1.-duty)
	var end_tangent:=-stride_m*(1.-duty)
	var h00:=2.*u*u*u-3.*u*u+1.
	var h10:=u*u*u-2.*u*u+u
	var h01:=-2.*u*u*u+3.*u*u
	var h11:=u*u*u-u*u
	return Vector2(-edge*h00+end_tangent*h10+edge*h01+end_tangent*h11,lift_m*pow(sin(u*PI),1.6))

static func animate(cv:Node3D,o:Dictionary,sp:float,t:float,dt:float) -> void:
	var state:Dictionary=cv.get_meta("valley_deer_stride",{})
	var wob:=float(o.get("wob",0.))
	var sc:=maxf(.42,absf(cv.scale.x))
	var speed:=maxf(0.,sp/sc)
	var going:=smoothstep(.10,.43,speed)
	var bound:=smoothstep(2.4,6.1,speed)
	var lateral:=smoothstep(1.2,2.4,speed)*(1.-bound)
	var duty:=lerpf(lerpf(.72,.58,lateral),.41,bound)
	var stride_m:=lerpf(lerpf(.69,1.05,smoothstep(.35,2.6,speed)),1.83,bound)
	var last:=float(state.get("phase",fposmod(wob,TAU)/TAU))
	var phase:=fposmod(last+speed*dt/maxf(.25,stride_m),1.)
	var amt:=1.-exp(-dt*11.)
	var movement:=lerpf(float(state.get("move",0.)),going,amt)
	var airborne:=smoothstep(.025,.25,float(o.get("y",0.)))
	var vigilance:=smoothstep(0.,.5,float(o.get("flee_t",0.)))
	var graze:=lerpf(float(state.get("graze",0.)),1. if o.get("graze",false) and going<.05 and vigilance<.02 else 0.,1.-exp(-dt*3.2))
	for i in cv.legs.size():
		var length:=maxf(.12,float(cv.hip_y[i]))
		var phase_offset:=lerpf(WALK_OFF[i],BOUND_OFF[i],bound)
		var point:=foot(phase+phase_offset,stride_m,duty,lerpf(.095,.29,bound))
		# The GLB sole rests +5/+7 cm forward of the leg pivot.
		var sole_z:=.05 if i%2==0 else .07
		var sole_y:=length+.0026
		var reach:=clampf((sole_z+point.x*movement)/Vector2(sole_y,sole_z).length(),-.75,.75)
		var knee:=atan2(sole_z,sole_y)-asin(reach)
		var tuck:=[.28,-.45,.38,-.50]
		var leg:Node3D=cv.legs[i]
		var angle:=lerpf(knee,float(tuck[i]),airborne)
		leg.rotation.x=angle
		leg.position.y=float(cv.hip_y[i])+sole_y*(cos(angle)-1.)+sole_z*sin(angle)+lerpf(point.y*movement,.12,airborne)
	var head:Node3D=cv.head
	var jaw:Node3D=cv.jaw
	var tail:Node3D=cv.tail
	var torso:Node3D=cv.torso
	var energy:=float(state.get("energy",0.))
	energy=lerpf(energy,bound*movement,amt)
	head.rotation.x=.14*movement+.06*sin(phase*TAU*2.)*movement-.19*vigilance+.92*graze
	head.rotation.y=(.08*sin(t*1.14+wob)+.035*sin(t*2.7-wob))*(1.-movement)*(1.-graze*.72)
	jaw.rotation.x=lerpf(jaw.rotation.x,.025+.095*graze*pow(maxf(0.,sin(t*5.2+wob)),2.),amt)
	tail.rotation.x=-.11*movement-.15*energy
	tail.rotation.y=.07*sin(t*3.1+wob)+.09*sin(phase*TAU)*movement
	torso.scale.y=1.+.009*sin(t*2.+wob)*(1.-movement)
	cv.set_meta("valley_deer_stride",{"phase":phase,"move":movement,"graze":graze,"energy":energy})
