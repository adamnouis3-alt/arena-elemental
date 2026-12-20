extends RefCounted
## Studio sprint plus an idle sampled directly from the equipped game walk.
const IDLE := "ArmorStudio_Idle"
const SPRINT := "ArmorStudio_Sprint"
const IDLE_NORMAL := "ArmorStudio_IdleNormal"
const WALK_KEYS := ["mujer_andar_fem","mujer_andar_normal"]

static func install(a:Node3D,sk:Skeleton3D,path:String)->bool:
	var capture:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not capture is Dictionary or capture.get("version")!=1:return false
	var index:Dictionary={}
	for i in capture.names.size():index[String(capture.names[i])]=i
	for n in ["Hips","Head","Chest","Hand.L","Hand.R","Thigh.R","Foot.L","Foot.R"]:
		if not index.has(n) or sk.find_bone(n)<0:return false
	# Frame coordinates are meters, looking along gameplay +Z. Strip the
	# studio carrier and map into this avatar's actual skeleton once.
	var body_to_skin:Transform3D=(a.global_transform.affine_inverse()*sk.global_transform).affine_inverse()
	var lib:AnimationLibrary=a.ap.get_animation_library("")
	var bone_path:NodePath=a.raiz.get_path_to(sk)
	var reset:=Animation.new()
	reset.length=.01
	for j in sk.get_bone_count():
		if not index.has(String(sk.get_bone_name(j))):continue
		var track:=NodePath(str(bone_path)+":"+String(sk.get_bone_name(j)))
		var rest:=sk.get_bone_rest(j)
		var rp:=reset.add_track(Animation.TYPE_POSITION_3D)
		var rr:=reset.add_track(Animation.TYPE_ROTATION_3D)
		reset.track_set_path(rp,track)
		reset.track_set_path(rr,track)
		reset.position_track_insert_key(rp,0.,rest.origin)
		reset.rotation_track_insert_key(rr,0.,rest.basis.orthonormalized().get_rotation_quaternion())
	if not lib.has_animation("RESET"):lib.add_animation("RESET",reset)
	a.ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for i in WALK_KEYS.size():
		var label:=IDLE if i==0 else IDLE_NORMAL
		if not make_walk_idle(a,sk,lib,bone_path,index,WALK_KEYS[i],label):return false
	a.ap.stop()
	sk.reset_bone_poses()
	a.ap.play(IDLE)
	a.ap.advance(0.)
	sk.force_update_all_bone_transforms()
	var dimensions:Array[Transform3D]=[]
	for j in sk.get_bone_count():dimensions.append(sk.get_bone_global_pose(j))
	var retarget=preload("res://scripts/game/aurora_sprint_retarget.gd")
	for key:String in ["sprint"]:
		var sample:Dictionary=capture.clips[key]
		var rows:Array=sample.frames
		if rows.is_empty():return false
		var animation:=Animation.new()
		animation.length=float(sample.length)
		animation.loop_mode=Animation.LOOP_LINEAR
		var local_frames:Array=[]
		for frame:Array in rows:
			var local:Array[Transform3D]=[]
			var global_pose:Array[Transform3D]=[]
			for j in sk.get_bone_count():
				var parent:=sk.get_bone_parent(j)
				var up:=global_pose[parent] if parent>=0 else Transform3D.IDENTITY
				var name:=String(sk.get_bone_name(j))
				var p:=up*sk.get_bone_rest(j)
				if index.has(name):
					p=bone_frame(frame[int(index[name])],body_to_skin)
				global_pose.append(p)
			var fitted:Array[Transform3D]=retarget.fit(sk,global_pose,dimensions,index,body_to_skin)
			for j in sk.get_bone_count():
				var parent:=sk.get_bone_parent(j)
				var up:=fitted[parent] if parent>=0 else Transform3D.IDENTITY
				local.append(up.affine_inverse()*fitted[j])
			local_frames.append(local)
		for j in sk.get_bone_count():
			if not index.has(String(sk.get_bone_name(j))):continue
			var track:=NodePath(str(bone_path)+":"+String(sk.get_bone_name(j)))
			var p:=animation.add_track(Animation.TYPE_POSITION_3D)
			var r:=animation.add_track(Animation.TYPE_ROTATION_3D)
			animation.track_set_path(p,track)
			animation.track_set_path(r,track)
			for i in rows.size()+1:
				var pos:Transform3D=local_frames[i%rows.size()][j]
				var time:=float(i)/float(rows.size())*animation.length
				animation.position_track_insert_key(p,time,pos.origin)
				animation.rotation_track_insert_key(r,time,pos.basis.orthonormalized().get_rotation_quaternion())
		var label:=SPRINT
		if lib.add_animation(label,animation)!=OK:return false
		print("PLANTA_ARMOR_GROUND_CLIP ",label," duration ",animation.length," studio samples ",rows.size()," tracks ",animation.get_track_count())
	a.armored_ground_motion=true
	return true

static func bone_frame(r:Array,to_skin:Transform3D)->Transform3D:
	var q:=Quaternion(r[3],r[4],r[5],r[6]).normalized()
	return Transform3D((to_skin.basis*Basis(q)).orthonormalized(),to_skin*Vector3(r[0],r[1],r[2]))

# Sample a supported frame of the real walk. Chest, limbs and armor then
# share the same source pose; it is not leveled against the bind pose.
static func make_walk_idle(a:Node3D,sk:Skeleton3D,lib:AnimationLibrary,bone_path:NodePath,keep:Dictionary,walk:String,label:String)->bool:
	var ap:AnimationPlayer=a.ap
	if not ap.has_animation(walk):return false
	var source:=ap.get_animation(walk)
	var duration:=source.length
	var tracked:Dictionary=keep.duplicate()
	for t in source.get_track_count():
		var type:=source.track_get_type(t)
		var track:=source.track_get_path(t)
		if type in [Animation.TYPE_POSITION_3D,Animation.TYPE_ROTATION_3D,Animation.TYPE_SCALE_3D] and track.get_concatenated_names()==bone_path.get_concatenated_names() and track.get_subname_count()==1:
			tracked[String(track.get_subname(0))]=true
	var to_body:=a.global_transform.affine_inverse()*sk.global_transform
	var ids:Array[int]=[]
	for name:String in ["Foot.L","Foot.R","Toe.L","Toe.R","Thigh.L","Thigh.R","Shin.L","Shin.R","Hand.L","Hand.R"]:
		var id:=sk.find_bone(name)
		if id<0:return false
		ids.append(id)
	const COUNT:=120
	var samples:Array=[]
	var floors:=PackedFloat32Array([INF,INF,INF,INF])
	ap.stop()
	sk.reset_bone_poses()
	ap.play(walk,0.)
	ap.advance(0.)
	for i in COUNT:
		ap.seek(duration*float(i)/COUNT,true)
		sk.force_update_all_bone_transforms()
		var pt:Array[Vector3]=[]
		for j in ids.size():
			var p:=to_body*sk.get_bone_global_pose(ids[j]).origin
			pt.append(p)
			if j<4:floors[j]=minf(floors[j],p.y)
		samples.append(pt)
	var winner:=0
	var score:=INF
	for i in COUNT:
		var pt:Array=samples[i]
		var l:Vector3=pt[0]
		var r:Vector3=pt[1]
		var lt:Vector3=pt[2]
		var rt:Vector3=pt[3]
		var clear_l:=maxf(l.y-floors[0],lt.y-floors[2])
		var clear_r:=maxf(r.y-floors[1],rt.y-floors[3])
		var thigh_l:Vector3=(pt[6]-pt[4]).normalized()
		var thigh_r:Vector3=(pt[7]-pt[5]).normalized()
		var hand_l:Vector3=pt[8]
		var hand_r:Vector3=pt[9]
		var width:=l.x-r.x
		var toe_width:=lt.x-rt.x
		var knee_width:float=pt[6].x-pt[7].x
		var crossing:=maxf(0.,.20-width)+maxf(0.,.20-toe_width)+maxf(0.,.18-knee_width)
		var support:=4.0*(clear_l+clear_r)+1.4*absf(lt.y-rt.y)
		var cost:=support+5.0*crossing+.38*absf(l.z-r.z)+.90*absf(thigh_l.y-thigh_r.y)+.35*absf(hand_l.z-hand_r.z)
		if cost<score:
			score=cost
			winner=i
	# Take the relaxed hand/finger curl from the game's real resting idle,
	# not from a combat pose. Select the moment with the most even arms.
	ap.stop()
	sk.reset_bone_poses()
	ap.play("Idle_Vestido",0.)
	ap.advance(0.)
	var quiet_time:=0.
	var quiet_cost:=INF
	for i in 25:
		var t:=ap.current_animation_length*float(i)/25.
		ap.seek(t,true)
		sk.force_update_all_bone_transforms()
		var l:=to_body*sk.get_bone_global_pose(ids[8]).origin
		var r:=to_body*sk.get_bone_global_pose(ids[9]).origin
		var cost:=absf(l.y-r.y)+.65*absf(l.z-r.z)+.60*(absf(l.x-.325)+absf(r.x+.325))
		if cost<quiet_cost:
			quiet_cost=cost
			quiet_time=t
	ap.seek(quiet_time,true)
	sk.force_update_all_bone_transforms()
	var quiet:Array[Transform3D]=[]
	for j in sk.get_bone_count():quiet.append(sk.get_bone_global_pose(j))
	var phase:=float(winner)/COUNT
	ap.stop()
	sk.reset_bone_poses()
	ap.play(walk,0.)
	ap.advance(0.)
	ap.seek(phase*duration,true)
	sk.force_update_all_bone_transforms()
	var thigh_l:=sk.get_bone_global_pose(ids[4]).origin
	var thigh_r:=sk.get_bone_global_pose(ids[5]).origin
	a.armored_idle_skirt[label]=[(thigh_l-thigh_r).normalized(),(sk.get_bone_global_pose(ids[6]).origin-thigh_l).normalized(),(sk.get_bone_global_pose(ids[7]).origin-thigh_r).normalized()]
	var standing_branch:Dictionary={}
	var arm_branch:Dictionary={}
	var transforms:Array[Transform3D]=[]
	var hip:=sk.find_bone("Hips")
	var spine:=sk.find_bone("Spine")
	var chest:=sk.find_bone("Chest")
	var arm_l:=sk.find_bone("UpperArm.L")
	var arm_r:=sk.find_bone("UpperArm.R")
	var arms_to_chest:=sk.get_bone_global_pose(chest)*quiet[chest].affine_inverse()
	var to_skin:=to_body.affine_inverse()
	var arm_adjust:Dictionary={}
	for k in 2:
		var side:=[".L",".R"][k] as String
		var arm_id:=arm_l if k==0 else arm_r
		var forearm_id:=sk.find_bone("Forearm"+side)
		var hand:=ids[8+k]
		var knuckle:=sk.find_bone("Middle1"+side)
		var shoulder:=arms_to_chest*quiet[arm_id].origin
		var elbow:=arms_to_chest*quiet[forearm_id].origin
		var wrist:=arms_to_chest*quiet[hand].origin
		var upper_len:=shoulder.distance_to(elbow)
		var fore_len:=elbow.distance_to(wrist)
		var goal:=to_skin*Vector3(.391 if k==0 else -.391,.905,.065)
		var axis:=(goal-shoulder).normalized()
		var reach:=minf(goal.distance_to(shoulder),(upper_len+fore_len)*.992)
		var along:=(upper_len*upper_len-fore_len*fore_len+reach*reach)/(2.*reach)
		var bend:=to_skin.basis*Vector3(.16 if k==0 else -.16,0.,-1.)
		bend=(bend-axis*axis.dot(bend)).normalized()
		var target_elbow:=shoulder+axis*along+bend*sqrt(maxf(0.,upper_len*upper_len-along*along))
		var target_wrist:=shoulder+axis*reach
		var upper_rot:=Basis(Quaternion((elbow-shoulder).normalized(),(target_elbow-shoulder).normalized()))
		var fore_rot:=Basis(Quaternion((wrist-elbow).normalized(),(target_wrist-target_elbow).normalized()))
		var finger_axis:=(arms_to_chest*quiet[knuckle].origin-wrist).normalized()
		var hand_rot:=Basis(Quaternion(finger_axis,(target_wrist-target_elbow).normalized()))
		arm_adjust[arm_id]=Transform3D(upper_rot,shoulder-upper_rot*shoulder)*arms_to_chest
		arm_adjust[forearm_id]=Transform3D(fore_rot,target_elbow-fore_rot*elbow)*arms_to_chest
		arm_adjust[hand]=Transform3D(hand_rot,target_wrist-hand_rot*wrist)*arms_to_chest
	var idle:=Animation.new()
	idle.length=1.
	idle.loop_mode=Animation.LOOP_LINEAR
	for j in sk.get_bone_count():
		var name:=String(sk.get_bone_name(j))
		var parent:=sk.get_bone_parent(j)
		var parent_pose:=transforms[parent] if parent>=0 else Transform3D.IDENTITY
		var local:=sk.get_bone_pose(j)
		var lower:=j==hip or j==ids[4] or j==ids[5] or (j!=spine and bool(standing_branch.get(parent,false)))
		standing_branch[j]=lower
		var arm_root:int=j if arm_adjust.has(j) else arm_branch.get(parent,-1)
		arm_branch[j]=arm_root
		if lower:
			local=parent_pose.affine_inverse()*sk.get_bone_global_rest(j)
		elif arm_root>=0:
			local=parent_pose.affine_inverse()*arm_adjust[arm_root]*quiet[j]
		elif j==spine:
			local=parent_pose.affine_inverse()*sk.get_bone_global_pose(j)
		transforms.append(parent_pose*local)
		if not tracked.has(name):continue
		var track:=NodePath(str(bone_path)+":"+name)
		var pos:=idle.add_track(Animation.TYPE_POSITION_3D)
		var rot:=idle.add_track(Animation.TYPE_ROTATION_3D)
		var scale:=idle.add_track(Animation.TYPE_SCALE_3D)
		idle.track_set_path(pos,track)
		idle.track_set_path(rot,track)
		idle.track_set_path(scale,track)
		idle.position_track_insert_key(pos,0.,local.origin)
		idle.rotation_track_insert_key(rot,0.,local.basis.orthonormalized().get_rotation_quaternion())
		idle.scale_track_insert_key(scale,0.,local.basis.get_scale())
	a.armored_idle_walk_phases[walk]=phase
	print("PLANTA_ARMOR_WALK_IDLE ", label, " source ",walk," phase ",phase," foot and toe heights ",samples[winner].slice(0,4))
	return lib.add_animation(label,idle)==OK

