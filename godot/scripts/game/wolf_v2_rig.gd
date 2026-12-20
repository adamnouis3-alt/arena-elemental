extends RefCounted
## Only the Planta Uno natural wild lobo. Animation follows the simulation state.
const MODEL_PATH := "res://assets/lobo_v2/wolf_v2.glb"
const LINK_PATH := "res://assets/lobo_v2/gait_links.json"
const SCALE := 1.2 # match the established wolf footprint and shoulder height
const WALK := .76/1.08 # stance-travel m / clip seconds, in model coordinates
const RUN := 1.90/.455
const STALK_SPEED := .61
const COAT_SHADER := preload("res://assets/lobo_v2/wolf_coat.gdshader")
const TURN_RATE := deg_to_rad(50.)
const WALK_TO_RUN := 1.50
const RUN_TO_WALK := 1.29
const BITE_FROM := .18
const HIT_T := .38
const REQUIRED := ["idle","walk","run","turn_left","turn_right","bite","hit","howl","death"]
static var _scene: PackedScene
static var _phase_links: Dictionary = {}
static var _probed:=false

static func build(cv:Node3D)->Node3D:
	if not _probed:
		_probed=true
		_scene=load(MODEL_PATH) as PackedScene if ResourceLoader.exists(MODEL_PATH,"PackedScene") else null
		if FileAccess.file_exists(LINK_PATH):
			var data=JSON.parse_string(FileAccess.get_file_as_string(LINK_PATH))
			if data is Dictionary:_phase_links=data
	if _scene==null:return null
	var root:=_scene.instantiate() as Node3D
	var ap:=root.find_child("AnimationPlayer",true,false) as AnimationPlayer
	if ap==null:
		root.free();return null
	for clip in REQUIRED:
		if not ap.has_animation(clip):
			root.free();return null
	root.name="LoboNaturalV2"
	root.scale=Vector3.ONE*SCALE
	var mats:Array=cv.get("mats")
	var blink_shapes:Array=[]
	var fur_map:=load("res://assets/lobo_v2/fur_response.png") as Texture2D
	var fur_structure:=load("res://assets/lobo_v2/fur_structure.png") as Texture2D
	for node in root.find_children("*","MeshInstance3D",true,false):
		var g:=node as MeshInstance3D
		if g.mesh==null:continue
		var bi:=g.find_blend_shape_by_name(&"Blink")
		if bi>=0:blink_shapes.append([g,bi])
		g.set_meta("no_toon",true)
		var groom:=String(g.name).begins_with("WolfGuardHair")
		if groom:
			g.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.visibility_range_end=30.
			g.visibility_range_end_margin=5.
		for i in g.mesh.get_surface_count():
			var base:=g.get_active_material(i) as StandardMaterial3D
			if base==null:continue
			if String(g.name)=="WolfV2" and fur_map!=null and not _is_optic(base.resource_name):
				var coat:=ShaderMaterial.new()
				coat.shader=COAT_SHADER
				coat.set_shader_parameter("fur_response",fur_map)
				if fur_structure!=null:
					coat.set_shader_parameter("fur_structure",fur_structure)
				else:
					coat.set_shader_parameter("finish_revision",0.)
				coat.set_meta("wolf_v2_detail",true)
				g.set_surface_override_material(i,coat)
				mats.append(coat)
				continue
			var mat:=base.duplicate() as StandardMaterial3D
			var arrays:=g.mesh.surface_get_arrays(i)
			if arrays[Mesh.ARRAY_COLOR] is PackedColorArray and not arrays[Mesh.ARRAY_COLOR].is_empty():
				mat.vertex_color_use_as_albedo=true
				mat.vertex_color_is_srgb=false
			mat.emission_enabled=false
			# This glTF importer brings in the iris map but not the KHR
			# clearcoat flag. Restore the thin, non-emissive cornea here.
			var optical_surface:=String(base.resource_name).to_lower()
			var cornea:=optical_surface.contains("cornea") or (String(g.name).begins_with("Wolf_Optic_") and base.albedo_texture!=null)
			var tear:=optical_surface.contains("tear margin")
			if cornea or tear:
				mat.clearcoat_enabled=true
				mat.clearcoat=.92 if cornea else .60
				mat.clearcoat_roughness=.17 if cornea else .25
				mat.roughness=.64 if cornea else .46
				mat.metallic_specular=.48 if cornea else .41
				mat.set_meta("wolf_physical_eye","cornea" if cornea else "tear")
			if groom:
				mat.alpha_scissor_threshold=.34
				mat.alpha_antialiasing_mode=BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
				mat.alpha_antialiasing_edge=.22
				mat.roughness=.91
				mat.metallic_specular=.22
				mat.albedo_color*=Color(.945,.951,.962,1.)
			var optic:=_is_optic(String(g.name)) or _is_optic(base.resource_name)
			if not optic and (String(g.name)=="WolfV2" or groom):
				mat.metallic=0.
				mat.set_meta("wolf_v2_base",mat.albedo_color)
			g.set_surface_override_material(i,mat)
			mats.append(mat)
	# Build a per-instance library and filter out trot even if present in the temporary source GLB.
	var source:=ap.get_animation_library("")
	var lib:=AnimationLibrary.new()
	var keep:=REQUIRED.duplicate()
	for clip in ["stalk","stalk_hold","pounce","pounce_recover"]:
		if ap.has_animation(clip):keep.append(clip)
	for clip in keep:
		var anim:=source.get_animation(clip).duplicate() as Animation
		anim.loop_mode=Animation.LOOP_LINEAR if clip in ["idle","walk","run","turn_left","turn_right","stalk","stalk_hold"] else Animation.LOOP_NONE
		lib.add_animation(clip,anim)
	ap.remove_animation_library("")
	ap.add_animation_library("",lib)
	ap.callback_mode_process=AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("idle")
	ap.seek(randf()*ap.get_animation("idle").length,true)
	var sk:=root.find_child("Skeleton3D",true,false) as Skeleton3D
	var look_parts:Dictionary={}
	if sk!=null:
		for bone in ["ear_l_01","ear_r_01","eye_l","eye_r","head","neck_03","tail_01","tail_02","tail_03"]:
			var n:=sk.find_bone(bone)
			if n>=0:look_parts[bone]=n
	cv.set_meta("wolf_glb",{"sk":sk,"look_parts":look_parts,"look_prior":{},"blink_shapes":blink_shapes,"blink_clock":2.35+randf()*3.05,"blink_ordinal":0,"look_time":0.0,"look_seed":randf()*20.0,"look_yaw":0.0,"head_yaw":0.0,"head_pitch":0.0,"tail_yaw":0.0,"v2":true,"root":root,"ap":ap,"cur":"idle","dead":false,"k":"lobo","yaw":INF,"display_yaw":INF,"turn":0.0,"spd":0.0,"rate":1.0,"bite":0.0,"hit":0.0,"flash":0.0,"pose":0,"atk":0.0,"gait":"idle","behavior":""})
	return root

static func _is_optic(label:String)->bool:
	var text:=label.to_lower()
	for token in ["eye","optic","cornea","iris","pupil","sclera","oculo","oculus","ojo"]:
		if text.contains(token):return true
	return false

static func _tint(cv:Node3D,o:Dictionary)->void:
	var v:Array=load("res://scripts/data/creature_profiles.gd").skin("lobo",o.get("id",""))
	var tag:=String(v[0]) if not v.is_empty() else ""
	cv.set_meta("skin",tag)
	var pigment:Color={"negro":Color(.73,.76,.76),"blanco":Color(1.09,1.08,1.06),"rojizo":Color(1.10,.96,.85)}.get(tag,Color.WHITE)
	for m in cv.get("mats"):
		if m is ShaderMaterial and m.has_meta("wolf_v2_detail"):
			m.set_shader_parameter("coat_tint",Vector4(pigment.r,pigment.g,pigment.b,1.))
		elif m is StandardMaterial3D and m.has_meta("wolf_v2_base"):
			m.albedo_color=(m.get_meta("wolf_v2_base") as Color)*pigment

static func _play(ap:AnimationPlayer,s:Dictionary,clip:String,blend:float,rate:float,start:float=-1.)->void:
	var old:=String(s.cur)
	if old!=clip or start>=0.:
		var phase:=start
		if old!=clip and phase<0. and ap.has_animation(old):
			var values:Array=_phase_links.get(old+":"+clip,[])
			if not values.is_empty():
				var u:=fposmod(ap.current_animation_position/maxf(.001,ap.get_animation(old).length),1.)
				phase=float(values[roundi(u*float(values.size()))%values.size()])*ap.get_animation(clip).length
		ap.play(clip,blend)
		if phase>=0.:ap.seek(phase,false)
		s.cur=clip
		s.rate=rate
	ap.speed_scale=rate

# Secondary reaction is applied after the authored pose. The last additive
# offsets are removed before the next animation step, so paused poses never drift.
static func _reset_look(s:Dictionary)->void:
	var sk:Skeleton3D=s.get("sk")
	if sk==null:return
	for i in s.look_prior:
		sk.set_bone_pose_rotation(i,s.look_prior[i])
	s.look_prior.clear()

# Rest axes in skeletal space, so flavor rotations follow the neck and tail
# even on rigs where bone-local Y doesn't point up.
static func _axis(sk:Skeleton3D,i:int,axis:Vector3)->Vector3:
	return sk.get_bone_global_rest(i).basis.orthonormalized().transposed()*axis

static func _animal_attention(s:Dictionary,dt:float,behavior:String)->void:
	var sk:Skeleton3D=s.get("sk")
	if sk==null:return
	var time:=float(s.look_time)+dt
	s.look_time=time
	var seed:=float(s.look_seed)
	var clip:=String(s.cur)
	var idleish:=clip=="idle" or clip=="stalk_hold"
	var active_action:=clip in ["bite","howl","hit","pounce","pounce_recover","death"]
	var turn:=float(s.turn)
	var turning:=clampf(turn*.10,-.27,.27)
	# Wait, investigate once, then relax. Between gestures the head is still.
	var cycle:=6.2+fposmod(seed,4.0)
	var lap:=floorf((time+seed)/cycle)
	var phase:=fposmod(time+seed,cycle)
	var opposite:=-1.0 if fposmod(lap+floorf(seed),2.0)>.5 else 1.0
	var listen:=smoothstep(.75,1.08,phase)*(1.-smoothstep(1.48,2.38,phase))
	var sniff:=smoothstep(3.28,3.55,phase)*(1.-smoothstep(4.10,4.46,phase))
	var inhale:=sniff*(.87+.13*sin((phase-3.20)*26.))
	var quiet:=(.47 if clip=="stalk_hold" else 1.0) if idleish and behavior!="recover" else 0.0
	var settle:=1.-smoothstep(.10,.44,float(s.get("recovery_time",.44))) if behavior=="recover" else 0.0
	var gaze_goal:=turning*.49+quiet*opposite*listen*.087
	var gaze:=lerpf(float(s.look_yaw),gaze_goal if not active_action else 0.,1.-exp(-dt*13.))
	s.look_yaw=gaze
	var head_goal:=quiet*opposite*(listen*.155+sniff*.053)+turning*.23
	var pitch_goal:=quiet*(inhale*.145-listen*.030)+settle*.063
	s.head_yaw=lerpf(float(s.head_yaw),head_goal if not active_action else 0.,1.-exp(-dt*7.7))
	s.head_pitch=lerpf(float(s.head_pitch),pitch_goal if not active_action else 0.,1.-exp(-dt*8.6))
	var tail_goal:=-clampf(turn*.037,-.20,.20)
	s.tail_yaw=lerpf(float(s.tail_yaw),tail_goal if not active_action else 0.,1.-exp(-dt*5.2))
	for label in s.look_parts:
		var i:=int(s.look_parts[label])
		var q:=sk.get_bone_pose_rotation(i)
		s.look_prior[i]=q
		var add:=Quaternion.IDENTITY
		if String(label).begins_with("ear"):
			var left:=String(label).contains("_l_")
			var side:=1.0 if left else -1.0
			var period:=4.17 if left else 5.29
			var ep:=fposmod(time+seed+1.46*side,period)
			var flick:=exp(-pow((ep-.34)/.16,2.0))*.13
			var focus:=.065 if behavior=="stalk" else .040*quiet*listen
			add=Quaternion(Vector3.UP,gaze*.66+side*flick)*Quaternion(Vector3.RIGHT,focus + flick*.34)
		elif String(label).begins_with("eye"):
			add=Quaternion(Vector3.UP,clampf(gaze,-.084,.084))*Quaternion(Vector3.RIGHT,quiet*inhale*.027)
		elif not active_action and (label=="head" or label=="neck_03"):
			var portion:=.69 if label=="head" else .31
			add=Quaternion(_axis(sk,i,Vector3.UP),float(s.head_yaw)*portion)*Quaternion(_axis(sk,i,Vector3.RIGHT),float(s.head_pitch)*portion)
		elif not active_action and String(label).begins_with("tail"):
			var portion:float={"tail_01":.43,"tail_02":.38,"tail_03":.19}.get(label,0.)
			var drop:=.092 if behavior=="stalk" else settle*.075
			add=Quaternion(_axis(sk,i,Vector3.UP),float(s.tail_yaw)*portion)*Quaternion(_axis(sk,i,Vector3.RIGHT),-drop*portion)
		sk.set_bone_pose_rotation(i,q*add)

# Common weight closes both raised lid meshes around the recessed iris.
# Each individual has its own cadence, and sustained action stays attentive.
static func _blink(s:Dictionary,dt:float)->void:
	var refs:Array=s.get("blink_shapes",[])
	if refs.is_empty():return
	var c:=float(s.blink_clock)-dt
	var busy:=String(s.cur) in ["bite","pounce","pounce_recover","howl","hit"]
	var weight:=0.0
	if not busy and c<0.:
		var t:=-c
		weight=smoothstep(0.,.061,t)*(1.-smoothstep(.075,.178,t))
		if t>.20:
			s.blink_ordinal=int(s.blink_ordinal)+1
			c=2.8+3.5*absf(sin(float(s.look_seed)*1.17+float(s.blink_ordinal)*3.11))
	elif busy and c<.22:
		c=.22
	s.blink_clock=c
	for item in refs:
		var mi:MeshInstance3D=item[0]
		mi.set_blend_shape_value(int(item[1]),weight)

static func animate(cv:Node3D,o:Dictionary,sp:float,dt:float)->void:
	var s:Dictionary=cv.get_meta("wolf_glb")
	var ap:AnimationPlayer=s.ap
	if not cv.has_meta("skin"):_tint(cv,o)
	_reset_look(s)
	if bool(s.dead):
		ap.advance(maxf(0.,dt));return
	dt=maxf(0.,dt)
	var yaw:=cv.rotation.y
	if float(s.yaw)==INF or dt<=0.:
		s.yaw=yaw
		s.display_yaw=yaw
	var yaw_delta:=angle_difference(float(s.yaw),yaw)
	s.yaw=yaw
	var d:=angle_difference(float(s.display_yaw),yaw)
	s.display_yaw=yaw-clampf(d*exp(-dt*20.),-.14,.14)
	(s.root as Node3D).rotation.y=angle_difference(yaw,float(s.display_yaw))
	var raw_turn:=yaw_delta/maxf(dt,.001)
	s.turn=lerpf(float(s.turn),clampf(raw_turn,-7.,7.),1.-exp(-dt*13.))
	var sc:=maxf(.1,absf(cv.scale.x)*SCALE)
	var speed:=maxf(0.,sp/sc)
	s.spd=lerpf(float(s.spd),speed,1.-exp(-dt*17.))
	var pose:=int(o.get("pose",0));var atk:=float(o.get("atk",0.))
	var fl:=float(o.get("flash",0.0))
	var behavior:=String(o.get("wolf_behavior",""))
	var phase:=float(o.get("wolf_behavior_t",0.))
	var beh_before:=String(s.get("behavior",""))
	s.behavior=behavior
	if behavior!="pounce" and behavior!="recover" and ((pose==1 and int(s.pose)!=1) or atk>float(s.atk)+.2):
		s.bite=maxf(.01,ap.get_animation("bite").length-BITE_FROM)
		_play(ap,s,"bite",.09,1.,BITE_FROM)
	s.pose=pose;s.atk=atk
	var was_hit:=fl>float(s.flash)+.05
	s.flash=fl
	s.bite=maxf(0.,float(s.bite)-dt);s.hit=maxf(0.,float(s.hit)-dt)
	if behavior=="pounce" and ap.has_animation("pounce"):
		s.bite=0.
		s.hit=0.
		if behavior!=beh_before or String(s.cur)!="pounce":_play(ap,s,"pounce",.08,1.,maxf(0.,phase-dt))
		ap.speed_scale=1.
	elif behavior=="recover" and ap.has_animation("pounce"):
		# The body keeps settling after forepaw contact; don't freeze the last
		# frame of the pounce until the AI cooldown ends.
		s.recovery_time=maxf(0.,phase-.94)
		if ap.has_animation("pounce_recover"):
			_play(ap,s,"pounce_recover",.05,1.,minf(.30,s.recovery_time) if beh_before!="recover" else -1.)
		else:
			_play(ap,s,"idle",.30,.84,.12 if beh_before!="recover" else -1.)
		s.gait="idle"
	elif float(s.bite)>0.:
		ap.speed_scale=1.
	elif was_hit:
		s.hit=HIT_T
		_play(ap,s,"hit",.055,1.,0.)
	elif float(s.hit)>0.:
		pass
	elif behavior=="stalk" and ap.has_animation("stalk"):
		var in_motion:=float(s.spd)>.08
		var hold:=not in_motion and ap.has_animation("stalk_hold")
		var stalking_rate:=clampf(float(s.spd)/STALK_SPEED,.15,1.8) if in_motion else (1.0 if hold else 0.0)
		var clip:="stalk_hold" if hold else "stalk"
		_play(ap,s,clip,.18,stalking_rate)
		s.gait=clip
	elif pose==4:
		if String(s.cur)!="howl":_play(ap,s,"howl",.22,1.,0.)
	elif bool(o.get("eat",false)) and speed<.20:
		_play(ap,s,"bite",.22,0.)
		ap.seek(.24+.05*sin(float(Time.get_ticks_msec())*.009),true)
	else:
		var moving:=float(s.spd)> (.085 if String(s.gait) in ["walk","run"] else .14)
		var next:="idle"
		var rate:=1.
		if moving:
			var run_k:=RUN_TO_WALK if String(s.gait)=="run" else WALK_TO_RUN
			next="run" if float(s.spd)>=run_k else "walk"
			rate=clampf(float(s.spd)/(RUN if next=="run" else WALK),.12,2.25)
		elif absf(float(s.turn))>(.35 if String(s.gait).begins_with("turn_") else .68):
			next="turn_left" if float(s.turn)>0. else "turn_right"
			rate=clampf(absf(float(s.turn))/TURN_RATE,.42,2.10)
		var old:=String(s.cur)
		var blend:=.17 if old in ["idle","walk","run"] and next in ["idle","walk","run"] else .15
		if next=="idle":blend=.33 if old=="pounce_recover" else .22
		rate=lerpf(float(s.rate),rate,1.-exp(-dt*14.)) if old==next else rate
		_play(ap,s,next,blend,rate)
		s.gait=next
		s.rate=rate
	ap.advance(dt)
	_animal_attention(s,dt,behavior)
	_blink(s,dt)
