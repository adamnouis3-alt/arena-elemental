extends RefCounted
## Third-person camera state. The player's input angles are never overwritten.
var anchor:=Vector3.INF
var yaw:=0.0
var pitch:=0.0
var boom:=-1.0
var shoulder:=-1.0
var phase:=0.0
var initialized:=false

static func response(dt:float, hz:float)->float:
	return 1.0-exp(-maxf(0.,dt)*hz)

func invalidate()->void:
	initialized=false

func step(target:Vector3,wanted_yaw:float,wanted_pitch:float,dt:float,mounted:bool,grounded:bool,dash:bool,follow_xy:float,follow_y:float,lag_m:float, steady_orbit := false)->void:
	if not initialized or anchor.distance_to(target)>6.0:
		anchor=target;yaw=wanted_yaw;pitch=wanted_pitch;boom=-1.;shoulder=-1.;initialized=true
		return
	var xy_hz:=follow_xy*(.60 if mounted else .74)*(.66 if dash else 1.)
	var h_y:=follow_y*(.75 if mounted else (1.15 if grounded else .74))
	var lateral:=Vector2(anchor.x,anchor.z).lerp(Vector2(target.x,target.z),response(dt,xy_hz))
	var lag:=maxf(.08,lag_m*(.85 if dash else (.63 if mounted else .42)))
	var away:=lateral-Vector2(target.x,target.z)
	if away.length()>lag:lateral=Vector2(target.x,target.z)+away.limit_length(lag)
	var y:=lerpf(anchor.y,target.y,response(dt,h_y))
	var v_lag:=.44 if mounted else (.52 if grounded else .64)
	anchor=Vector3(lateral.x,clampf(y,target.y-v_lag,target.y+v_lag),lateral.y)
	# Limit the physical orbit rate for the on-foot playtest so a mouse flick
	# cannot send the boom straight across the character in a single frame.
	if steady_orbit:
		var turn := angle_difference(yaw, wanted_yaw) * response(dt, 31.)
		yaw += clampf(turn, -6.5 * dt, 6.5 * dt)
		var tilt := (wanted_pitch - pitch) * response(dt, 32.)
		pitch += clampf(tilt, -6.0 * dt, 6.0 * dt)
	else:
		yaw += angle_difference(yaw,wanted_yaw)*response(dt,27. if mounted else 31.)
		yaw = wanted_yaw-clampf(angle_difference(yaw,wanted_yaw),-.155,.155)
		pitch=lerpf(pitch,wanted_pitch,response(dt,32.))
		pitch=clampf(pitch,wanted_pitch-.085,wanted_pitch+.085)

func sway(intensity:float,dt:float)->Vector2:
	phase=fposmod(phase+dt*TAU*7.0,TAU*8.0)
	var a:=minf(.060,maxf(0.,intensity)*.055)
	return Vector2(sin(phase)*a,cos(phase*.75)*a*.6)

# Distances are checked from the final smoothed pivot, after orbit/shake offsets.
# Detect the first obstruction, refine its edge, and leave visual near-plane clearance.
static func limit(pivot:Vector3,ray:Vector3,extent:float,blocked:Callable)->float:
	var low:=0.0
	var d:=minf(.14,extent)
	while d>low+.0001:
		if blocked.call(pivot+ray*d):
			var high:=d
			for i in 4:
				var mid:=.5*(low+high)
				if blocked.call(pivot+ray*mid):high=mid
				else:low=mid
			return maxf(0.0,low-.14)
		low=d
		d=minf(extent,d+.20)
	return extent

func distance(preferred:float,safe_limit:float,dt:float,contract_rate := 10.5)->float:
	var target:=minf(preferred,safe_limit)
	if boom<0.:boom=target
	else:
		var candidate:=lerpf(boom,target,response(dt,contract_rate if target<boom else 5.2))
		boom=move_toward(boom,candidate,4.0*maxf(0.,dt)) if target>boom else candidate
	# Shorten immediately only if the previous frame would be behind solid geometry.
	boom=maxf(0.,minf(boom,safe_limit))
	return boom

func shoulder_offset(preferred:float,safe_limit:float,dt:float)->float:
	var target:=minf(preferred,safe_limit)
	if shoulder<0.:shoulder=target
	else:shoulder=lerpf(shoulder,target,response(dt,12.))
	shoulder=maxf(0.,minf(shoulder,safe_limit))
	return shoulder
