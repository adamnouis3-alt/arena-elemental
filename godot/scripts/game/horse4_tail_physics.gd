## Visual tail only. The dock uses the existing animation; six free sections solve
## gravity, turn/brake inertia and drag after the gait playback. No motion is
## applied to the skin anchors, croup, hoof or rider bones.
extends SkeletonModifier3D

const CHAIN := ["tail_02","tail_03","tail_04","tail_05","tail_hair_tip_1","tail_hair_tip_2"]
const FREQ := [19.,16.,14.,12.5,10.5,8.8]
const SWAY := [.09,.13,.18,.23,.29,.37]
const AUTHORED := [.57,.48,.37,.31,.25,.19]
var speed_mps := 0.0
var terrain_y := 0.0
var jumping := false
var track_terrain := false
var _bones: Array[int] = []
var _dir: Array[Vector3] = []
var _vel: Array[Vector3] = []
var _old_pin := Vector3.ZERO
var _v := Vector3.ZERO
var _a := Vector3.ZERO
var _inited := false
var qa_extent := Vector3.ZERO
var qa_pin := Vector3.ZERO

func configure(sk: Skeleton3D) -> void:
	for name0: String in CHAIN:
		var j := sk.find_bone(name0)
		if j < 0:
			_bones.clear()
			active = false
			return
		_bones.append(j)
		_dir.append(Vector3.DOWN)
		_vel.append(Vector3.ZERO)

func set_visible_motion(enabled: bool) -> void:
	if not enabled: _inited = false
	active = enabled and _bones.size() == CHAIN.size()

func _process_modification_with_delta(delta: float) -> void:
	if _bones.size() != CHAIN.size(): return
	var sk := get_skeleton()
	if sk == null or not sk.is_visible_in_tree(): return
	var h := minf(delta,.044)
	var xform := sk.global_transform
	var inv := xform.affine_inverse()
	var r := xform.basis.orthonormalized()
	var ri := r.transposed()
	# glTF horse faces +Z. Constrain the free length behind the leg silhouette.
	var back := -r.z
	var lateral := r.x
	var dock_bone := sk.get_bone_parent(_bones[0])
	var follow := sk.get_bone_global_pose(dock_bone)
	var pin := xform * follow.origin
	var reset: bool = not _inited or (pin-_old_pin).length() > .52
	if reset:
		_v=Vector3.ZERO
		_a=Vector3.ZERO
	elif h > .0001:
		var v0 := ((pin-_old_pin)/h).limit_length(22.)
		var v1 := _v.lerp(v0,1.0-exp(-h*12.))
		_a=_a.lerp(((v1-_v)/h).limit_length(16.),1.0-exp(-h*7.5))
		_v=v1
	_old_pin=pin
	qa_pin=pin
	var forward_drag := clampf(speed_mps*.018,0.,.26)
	var scale0 := xform.basis.get_scale().y
	var end_world := pin
	var middle := Vector3.DOWN
	for k in _bones.size():
		var j: int = _bones[k]
		var local := sk.get_bone_pose(j)
		var cur := follow * local
		var axis := sk.get_bone_pose_position(_bones[k+1]).normalized() if k+1<_bones.size() else Vector3.UP
		if axis.length_squared()<.5: axis=Vector3.UP
		var base := (r * (cur.basis * axis)).normalized()
		var weight: float = AUTHORED[k] + (.14 if jumping and k<3 else 0.)
		var away: float = .17 - .017*float(k) + forward_drag
		var fall := (Vector3.DOWN + back*away - _a*float(SWAY[k])*.105).normalized()
		var goal := (base*weight + fall*(1.-weight)).normalized()
		if k>0: goal=(goal*.91 + middle*.09).normalized()
		if reset: _dir[k]=goal; _vel[k]=Vector3.ZERO
		elif h>.0001:
			var parts := clampi(ceili(h/.0083),1,6)
			var dt := h/float(parts)
			var freq: float = FREQ[k]
			for i in parts:
				var dv := (goal-_dir[k])*freq*freq
				dv -= _dir[k]*dv.dot(_dir[k])
				_vel[k] = (_vel[k]+dv*dt)*exp(-dt*1.72*freq)
				_dir[k] = (_dir[k]+_vel[k]*dt).normalized()
				_vel[k]-=_dir[k]*_vel[k].dot(_dir[k])
		var d := _dir[k]
		var away_min := .038 if k>0 else .094
		var lateral_max := .43 if k>1 else .27
		var x := clampf(d.dot(lateral),-lateral_max,lateral_max)
		var z := maxf(d.dot(back),away_min)
		d=(lateral*x+back*z+Vector3.UP*minf(-.09,d.y)).normalized()
		var sv := xform * cur.origin
		var s1 := sk.get_bone_pose_position(_bones[k+1]).length() if k+1<_bones.size() else .118
		var ds := maxf(.001,s1*scale0)
		if track_terrain and d.y<0.:
			var min_y := clampf((terrain_y+(.047 if k+1==_bones.size() else .022)*scale0-sv.y)/ds,-1.,-.08)
			if d.y<min_y:
				var flat := (d-Vector3.UP*d.y).normalized()
				d=flat*sqrt(maxf(0.,1.-min_y*min_y))+Vector3.UP*min_y
		var goal_sk := (ri * d).normalized()
		var current_sk := (cur.basis*axis).normalized()
		var qfix := Quaternion(current_sk,goal_sk)
		var corrected := Basis(qfix)*cur.basis
		var newlocal := (follow.basis.inverse()*corrected).orthonormalized().get_rotation_quaternion()
		sk.set_bone_pose_rotation(j,newlocal)
		follow=Transform3D(corrected,cur.origin)
		end_world=sv+d*ds
		middle=d
	qa_extent=end_world
	_inited = true
