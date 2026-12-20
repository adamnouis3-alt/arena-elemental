## Planta 1 wild Wolf V2, host simulation only. The visual reads wolf_behavior
## and wolf_behavior_t. The pounce skill never writes position directly.
extends RefCounted

const Terrain := preload("res://scripts/world/terrain.gd")
const Reach := preload("res://scripts/sim/reach.gd")
const Npc := preload("res://scripts/sim/npc_ai.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const START := .20
const STRIKE := .52
const BRAKE := .58
const END := .94
const RECOVERY := .34
const COOLDOWN := 11.0
const STALK_MPS := .74
const LIMIT_MPS := 11.4
const STEP_HEIGHT := .75
const MAX_COMMIT := 3.75
const RECOVER_MV := [0.,0.,0.,true]

static func enabled(w, o: Dictionary) -> bool:
	return o.kind=="lobo" and w.has_meta("elemental_valley") and bool(w.get_meta("elemental_valley",false)) \
		and w.fauna and not o.tame and not o.ridden and not o.boss and o.get("owner")==null and o.get("camp")==null \
		and not o.has("wrider") and not o.has("wrides") and not o.has("pinning") and o.get("perch")==null \
		and not OS.get_cmdline_user_args().has("--lobo-v2-base") and not OS.get_cmdline_user_args().has("--locomocion-fauna-base")

static func committed(o: Dictionary) -> bool:
	return o.has("wolf_lunge")

static func cancel(o: Dictionary) -> void:
	if int(o.get("pose",0))==8: o.pose=0
	o.erase("wolf_lunge")
	o.erase("wolf_behavior")
	o.erase("wolf_behavior_t")

static func _pace(w, o: Dictionary) -> float:
	var reacting := String(o.get("retaliate",""))!="" and float(o.get("retaliate_t",0.0))>=float(w.T)
	return maxf(.2, float(o.get("spm",1.))*(maxf(float(w.mob_pace),.75) if reacting else float(w.mob_pace)))

static func stalk(w, o: Dictionary, mv: Array, face: bool=true) -> Array:
	o.wolf_behavior="stalk"
	o.pose=8
	return [mv[0],mv[1],minf(float(mv[2]),STALK_MPS*float(o.vscale)/_pace(w,o)),face]

static func _xy(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

static func _target(w, a: Dictionary):
	if bool(a.is_mob):
		return w.find_ent(a.id)
	for q in w.targets():
		if String(q.id)==String(a.id):
			return q
	return null

static func _live(q) -> bool:
	return q is Dictionary and not q.get("gone",false) and not q.get("dead",false) \
		and bool(q.get("alive",true)) and float(q.get("hp",1.))>0.

static func _reachable(w,o: Dictionary,q) -> bool:
	return _live(q) and absf(Reach.dy(o,q))<=1.05 and Reach.vertical_ok(o,q) and not Reach.airborne(w,q) \
		and not load("res://scripts/sim/civs.gd").in_safe(w,q.pos.x,q.pos.z,3.)

## Sample the *same* colliders as creature motion, including box walls and steps.
## Full path check occurs only at commitment and launch; current step and the
## tooth-to-target line are rechecked while moving/at contact.
static func _clear(w, a: Vector3, b: Vector3, r: float) -> bool:
	var steps:=maxi(1,ceili(_xy(a).distance_to(_xy(b))/.24))
	var y_ref:=a.y
	for i in range(1,steps+1):
		var p:=a.lerp(b,float(i)/steps)
		var y: float=w.ground_at(p.x,p.z,y_ref)
		if absf(y-y_ref)>STEP_HEIGHT or absf(y-a.y)>1.12 or Terrain.ground(p.x,p.z)<-.20:
			return false
		if _xy(p).length()<Terrain.PLAZA+6. or load("res://scripts/sim/civs.gd").in_safe(w,p.x,p.z,3.):
			return false
		for f in w.fires:
			if Vector2(f.x,f.z).distance_squared_to(_xy(p))<25.0:
				return false
		if w.cols!=null:
			if w.cols.ledge_blocked(p.x,p.z,y_ref) or w.cols.blocked(p.x,p.z,r,y,1.0):
				return false
			if w.cols.push_boxes_xz(p.x,p.z,r,y,1.0).distance_squared_to(_xy(p))>.000025:
				return false
		y_ref=y
	return true

static func _spacing(o: Dictionary,q: Dictionary) -> float:
	# The actor's center isn't its nose; leave room for the visible muzzle
	# while the target remains in the same one-frame bite contact window.
	var muzzle:=1.00*float(o.vscale)
	var target_space:=.25 if not q.has("kind") else clampf(float(q.get("r",.6))*.47,.22,.52)
	return maxf(muzzle+target_space,float(o.r)*.55+target_space)

static func _landing(o: Dictionary,q: Dictionary) -> Vector3:
	var d:=_xy(o.pos).direction_to(_xy(q.pos))
	var p:=_xy(q.pos)-d*_spacing(o,q)
	return Vector3(p.x,q.pos.y,p.y)

static func begin(w,o: Dictionary,q,dt: float) -> bool:
	if not enabled(w,o) or committed(o) or float(o.get("wolf_lunge_ready",0.))>float(w.T) \
			or float(o.atk)>.001 or float(o.y)>.05 or bool(o.get("swim",false)) or not _reachable(w,o,q):
		return false
	var d:=_xy(o.pos).distance_to(_xy(q.pos))
	if d<_spacing(o,q)+.26 or d>MAX_COMMIT or not _clear(w,o.pos,_landing(o,q),float(o.r)*.73):
		return false
	# One committed lunge at a time near the same target, even in a pack.
	for e in w.ents:
		if e!=o and e.has("wolf_lunge") and String(e.wolf_lunge.id)==String(q.id):
			return false
	o.pose=0
	o.pose_t=0.
	o.wolf_behavior="pounce"
	o.wolf_behavior_t=0.
	o.wolf_lunge_ready=float(w.T)+COOLDOWN
	o.wolf_lunge={"id":String(q.id),"is_mob":q.has("kind"),"t":-dt,"launched":false,"spent":false,"blocked":false,"goal":_landing(o,q),"facing":float(o.face)}
	o.face=atan2(q.pos.x-o.pos.x,q.pos.z-o.pos.z)
	# Reuse the game's positional leaf rustle/attack tell, in sync with crouching.
	w.fx({"k":"pounce","p":o.pos,"id":o.id})
	return true

static func _strike(w,o: Dictionary,q: Dictionary) -> void:
	var a: Vector3=o.pos
	var b: Vector3=q.pos
	var v:=_xy(a).direction_to(_xy(b))
	if _xy(a).distance_to(_xy(b))>_spacing(o,q)+.30:
		return
	if v.dot(Vector2(sin(float(o.face)),cos(float(o.face))))<.65:
		return
	var nose:=a+Vector3(v.x,0.,v.y)*.18
	if not _clear(w,nose,b,.095) or not Npc.los(w,a+Vector3(0,.70,0),b+Vector3(0,.85,0)):
		return
	var hd: float=(float(o.dm) if float(o.get("dm",0.))>0. else float(Ref.mob("lobo").dmg))*(.75 if o.poi else 1.)
	var sfx=load("res://scripts/audio/sfx.gd")
	sfx.play(w,"creature",a+Vector3(0,float(o.cy),0),{"kind":"lobo","what":"bite"})
	if q.has("kind"):
		if q.kind=="ciervo":
			q.slow=maxf(float(q.slow),.58)
		load("res://scripts/sim/wildlife.gd").nat_hurt(w,q,hd,v.x*1.2,v.y*1.2,o)
	else:
		var result: String=load("res://scripts/sim/capture.gd").mob_strike(w,o,q,hd,v.x,v.y)
		load("res://scripts/sim/duel.gd").after_mob_hit(w,o,result,v.x,v.y)
	# Use the common attack cooldown but don't trigger a second bite animation.
	o.atk=maxf(float(o.atk),1.25)

static func step(w,o: Dictionary,dt: float) -> Array:
	var a: Dictionary=o.wolf_lunge
	a.t=float(a.t)+dt
	var t:=float(a.t)
	var q=_target(w,a)
	if t>=END+RECOVERY:
		cancel(o)
		o.dart=0.
		o.atk=maxf(float(o.atk),.42)
		if String(o.get("role","")) in ["stalker","ambusher"]:
			o.amb_cd=maxf(float(o.get("amb_cd",0.)),COOLDOWN)
			if o.has("amb"):o.amb.st="done"
			o.angry=maxf(float(o.angry),6.)
		return RECOVER_MV
	o.wolf_behavior="recover" if t>=END else "pounce"
	o.wolf_behavior_t=maxf(0.,t)
	o.pose=0
	var l:=Vector2.ZERO
	if t<START:
		if _live(q):
			o.face=atan2(q.pos.x-o.pos.x,q.pos.z-o.pos.z)
	elif not bool(a.launched):
		a.launched=true
		a.blocked=not _reachable(w,o,q)
		if not bool(a.blocked):
			a.goal=_landing(o,q)
			a.blocked=not _clear(w,o.pos,a.goal,float(o.r)*.73)
			l=_xy(o.pos).direction_to(_xy(a.goal))
			if not bool(a.blocked) and l.length_squared()>.01:
				a.facing=atan2(l.x,l.y)
	if bool(a.launched):
		o.face=float(a.facing)
	if t>=STRIKE and not bool(a.spent):
		a.spent=true
		if not bool(a.blocked) and _reachable(w,o,q):
			_strike(w,o,q)
	if t<START or t>=BRAKE or bool(a.blocked):
		return RECOVER_MV
	var dvec:=_xy(a.goal)-_xy(o.pos)
	var launch:=Vector2(sin(float(a.facing)),cos(float(a.facing)))
	var remaining:=dvec.dot(launch)
	if remaining<.055:
		return RECOVER_MV
	var intended:=minf(LIMIT_MPS,remaining/maxf(.058,STRIKE-t+.029))
	if not _clear(w,o.pos,o.pos+Vector3(launch.x,0.,launch.y)*minf(.45,intended*dt),float(o.r)*.73):
		a.blocked=true
		return RECOVER_MV
	return [launch.x,launch.y,intended/_pace(w,o),true]
