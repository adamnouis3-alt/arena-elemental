extends RefCounted
## Purely visual walk/trot contact; keeps the original simulator and analytic leg solve.
const Land:=preload("res://landscape/valley_data.gd")
const MAX_OFFSET:=.32
var anchors:=PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO])
var takeoff:=PackedVector3Array([Vector3.INF,Vector3.INF,Vector3.INF,Vector3.INF])
var planted:=PackedByteArray([0,0,0,0])
var prior:=Vector3.INF
var velocity:=Vector3.ZERO
var local_to_world:=Transform3D.IDENTITY
var world_to_local:=Transform3D.IDENTITY
var on_natural_ground:=false
var fore_grade:=0.

static func enabled()->bool:
	return not OS.get_cmdline_user_args().has("--caballo-pisada-base")

func clear()->void:
	if prior==Vector3.INF: return
	reset_contacts()
	prior=Vector3.INF
	velocity=Vector3.ZERO
	fore_grade=0.

func reset_contacts()->void:
	planted.fill(0)
	takeoff.fill(Vector3.INF)

func begin_frame(xf:Transform3D,dt:float)->void:
	var at:=xf.origin
	if prior!=Vector3.INF and at.distance_squared_to(prior)>maxf(.95,dt*11.)**2: clear()
	if prior!=Vector3.INF:
		var travel:=at-prior
		travel.y=0.
		velocity=velocity.lerp(travel/dt,1.-exp(-dt*24.))
	prior=at
	local_to_world=xf
	world_to_local=xf.affine_inverse()
	on_natural_ground=not Land.samples.is_empty() and absf(at.x)<Land.HALF_X and absf(at.z)<Land.HALF_Z
	if on_natural_ground: on_natural_ground=absf(at.y-Land.ground(at.x,at.z))<.24
	var grade_to:=0.
	if on_natural_ground:
		var forward:=-Vector2(xf.basis.z.x,xf.basis.z.z).normalized()*.54
		var head:=Vector2(at.x,at.z)+forward
		var tail:=Vector2(at.x,at.z)-forward
		grade_to=clampf(atan2(Land.ground(head.x,head.y)-Land.ground(tail.x,tail.y),1.08),-.26,.26)
	fore_grade=lerpf(fore_grade,grade_to,1.-exp(-dt*11.))

func adjust(leg:int,nominal:Vector3,landing:Vector3,phase:float,duty:float,freq:float)->Vector3:
	if phase<duty:
		if planted[leg]==0:
			# Anchor at the fractional frame when the hoof struck, matching the swing's endpoint.
			var contact:=local_to_world*nominal
			if takeoff[leg].is_finite():
				contact=local_to_world*landing-velocity*phase/freq
			anchors[leg]=_ground_point(contact)
			planted[leg]=1
		var target:=world_to_local*anchors[leg]
		var offset:=target-nominal
		# A turn, steep grade, or abbreviated animation tick must not overextend the leg.
		var lateral:=Vector2(offset.x,offset.z).limit_length(MAX_OFFSET)
		offset.x=lateral.x
		offset.z=lateral.y
		return nominal+offset
	planted[leg]=0
	if not takeoff[leg].is_finite(): return nominal
	var swing:=(phase-duty)/(1.-duty)
	var contact:=_ground_point(local_to_world*landing+velocity*(1.-phase)/freq)
	# Ease horizontal motion out of the last rendered stance and into the next contact.
	# Keep the gait's existing lift, measured above the local grade.
	var arc:=takeoff[leg].lerp(contact,smoothstep(0.,1.,swing))
	arc.y=maxf(arc.y,_ground_point(arc).y)
	return world_to_local*arc+Vector3.UP*nominal.y

func record_support(leg:int,sole:Vector3)->void:
	takeoff[leg]=local_to_world*sole

func _ground_point(point:Vector3)->Vector3:
	var height:=local_to_world.origin.y
	point.y=height
	if on_natural_ground:
		point.y=clampf(Land.ground(point.x,point.z),height-.23,height+.23)
	return point
