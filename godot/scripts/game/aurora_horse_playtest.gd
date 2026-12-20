extends Node3D
## Single-player, opt-in Planta 1 visual bridge. The game retains input,
## movement, terrain and pet state. Reuses the approved preview poses.
const ROOT := "res://assets/aurora_horse_playtest/"
const TEST_ID := "horse4_aurora_playtest"
const Mobs := preload("res://scripts/sim/mobs.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Coop := preload("res://scripts/net/coop.gd")
const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const Horse4 := preload("res://scripts/game/horse4_runtime.gd")
const ArmoredGround := preload("res://scripts/game/aurora_armored_ground.gd")
const ValleyNight := preload("res://landscape/valley_night.gd")
const PORTRAIT_LAYER := 1 << 18
var stage:Node3D
var ar:Skeleton3D
var hr:Skeleton3D
var rider:Node3D
var avatar:Node3D
var canonical_data:Dictionary={}
var fit:Dictionary={}
var canonical_ids:Dictionary={}
var old_ar:=Transform3D.IDENTITY
var rider_scale:=1.
var spawned:=false
var active:=false
var carrier:Node3D
var tack_template:PackedScene
var tack_records:Dictionary={}
var tack_current:Dictionary={}
var rein_material:ShaderMaterial
var _ready_printed:=false
var registered:=false
var am_root:Node3D
var am_skin:Skeleton3D
var am_map:Array[int]=[]
var am_waist:Array=[]
var am_shoulders:Array=[]
var am_old_rest:Array[Transform3D]=[]
var am_new_rest:Array[Transform3D]=[]
var am_mount_hinge:=0.
var am_neck_drift:=0.
var am_brace_error:=0.
var am_lift_frame:=0
var am_collar_error:=0.
var am_step_toe_error:=0.
var am_step_knee_move:=0.
var cg_rope_error:=0.
var cg_tilt:=0.
var cg_sway:=Vector3.ZERO
var pose_state:="ground"
var am_idle_weight:=0.
var am_idle_cuisses:MeshInstance3D
var am_hip_liner:MeshInstance3D
var am_idle_skirt:Array=[]
var ride_clip_prev:=""
var rider_sit:Transform3D
var rider_pose_max:=0.
var phase_count:=0
var portrait_key:OmniLight3D
var phase_markers:Dictionary={}

# Contact windows measured from the approved clips in their normalized cycle.
# The runway sprint rolls over its toes, so anchor the toe rather than the ankle.
const FOOT_CONTACT := {
	"mujer_andar_fem": [Vector2(.124, .52), Vector2(.625, 1.02)],
	"mujer_andar_normal": [Vector2(.235, .425), Vector2(.480, .668), Vector2(.735, .920), Vector2(.985, 1.167)],
	"ArmorStudio_Sprint": [Vector2(.108, .222), Vector2(.618, .719)],
}
var foot_clip := ""
var foot_blend := 0.0
var foot_anchors := [Vector3.INF, Vector3.INF]
var foot_bones: Array[PackedInt32Array] = []

func setup(game:Node3D,a:Node3D)->bool:
	stage=game
	avatar=a
	if not avatar.loaded:return false
	rider=avatar.raiz
	ar=rider.find_children("*","Skeleton3D",true,false)[0]
	old_ar=ar.transform
	rider_scale=ar.global_basis.get_scale().y
	canonical_data=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"mount-pose.json"))
	fit=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"mount-fit.json"))
	if canonical_data.is_empty() or canonical_data.frames.size()!=144:return false
	for i in canonical_data.names.size():
		var j:=ar.find_bone(String(canonical_data.names[i]))
		if j>=0:canonical_ids[j]=i
	if canonical_ids.size()<100:return false
	tack_template=raw_scene(ROOT+"Horse4-Elvish-Tack.glb")
	if tack_template==null:return false
	if not am_add(ROOT+"AuroraBlueSilverArmorKit.scn"):return false
	for geo:GeometryInstance3D in am_root.find_children("*","GeometryInstance3D",true,false):
		geo.set_meta("no_toon",true)
		geo.set_meta("no_outline",true)
	rider_sit=tf(canonical_data.rig)
	if not ArmoredGround.install(avatar,ar,ROOT+"approved-ground-motion.json"):
		push_warning("Armored Aurora: approved on-foot clips unavailable")
	for side in [".L", ".R"]:
		foot_bones.append(PackedInt32Array([ar.find_bone("Thigh" + side), ar.find_bone("Shin" + side), ar.find_bone("Foot" + side), ar.find_bone("Toe" + side)]))
	install_portrait_key()
	registered=true
	print("PLANTA_ARMORED_AURORA_READY ",canonical_ids.size()," photographed pose bones, ", am_skin.get_child_count()," armor pieces")
	return true

func raw_scene(path:String)->PackedScene:
	if ResourceLoader.exists(path,"PackedScene"):
		var packed:=load(path) as PackedScene
		if packed!=null:return packed
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	if doc.append_from_file(path,state)!=OK:return null
	var root0:=doc.generate_scene(state,60.,false,false) as Node3D
	if root0==null:return null
	var out:=PackedScene.new()
	var ok:=out.pack(root0)
	root0.free()
	return out if ok==OK else null

func spawn(world)->void:
	if spawned or not registered or not world.playing or world.ui_open or not Coop.auth(world):return
	spawned=true
	var p:Vector3=world.P.pos
	var a:float=world.P.yaw
	var side:=Vector3(cos(a),0.,-sin(a))
	var forward:=Vector3(sin(a),0.,cos(a))
	var q:=p-side*1.40+forward*1.65
	var horse:=Mobs.mk_mob(world,"caballo",q.x,q.z,TEST_ID,{"rar":0,"lvl":1})
	Pets.tame_ent(world,horse,Coop.my_net_id(world))
	horse.rot_y=a+PI
	Horse4.selection[TEST_ID]=0
	world.P.cam="3p"
	world.msg("Aurora · Horse4 equipado cerca de ti · H para montar")
	print("PLANTA_TEST_HORSE_READY ",TEST_ID," distance ",p.distance_to(horse.pos))

func get_horse(v:Node3D):
	if not is_instance_valid(v) or not v.has_meta("mm_extra"):return null
	return (v.get_meta("mm_extra") as Dictionary).get("horse")

func tack_for(v:Node3D):
	var native=get_horse(v)
	if native==null or not is_instance_valid(native.horse4.skin) or not is_instance_valid(native.horse4.actor):return null
	hr=native.horse4.skin
	var h:=native.horse4.actor as Node3D
	var g:=h.global_transform
	# Match the preview proportions to the real player's standing scale.
	g.basis=g.basis.orthonormalized().scaled(Vector3.ONE*(rider_scale/.6752137))
	h.global_transform=g
	h.force_update_transform();hr.force_update_transform()
	native.tack.hide()
	var key:=hr.get_instance_id()
	if not tack_records.has(key):
		for stale in tack_records.keys():
			if not is_instance_valid(tack_records[stale]["skin"]):tack_records.erase(stale)
		var t:=tack_template.instantiate() as Node3D
		hr.add_child(t)
		rein_material=null
		if not socket(t,"seat") or not socket(t,"head") or not socket(t,"rein"):
			t.queue_free()
			return null
		ready_reins(t)
		var parts:Dictionary={}
		for n in hr.find_children("*","MeshInstance3D",true,false):
			var nm:=String(n.name).to_lower().replace("_"," ").replace("-"," ")
			if nm.begins_with("r ") and ("stirrup" in nm or "tread grip" in nm) and not ("gilt" in nm or "anchor" in nm or "strap punch" in nm):parts[n]=n.transform
		for geo:GeometryInstance3D in hr.find_children("*","GeometryInstance3D",true,false):
			geo.set_meta("no_toon",true)
			geo.set_meta("no_outline",true)
		tack_records[key]={"skin":hr,"parts":parts,"rein":rein_material}
		print("PLANTA_ELVISH_TACK_READY ",parts.size()," stirrup components")
	tack_current=tack_records[key]
	rein_material=tack_current.rein
	return native.horse4

func ride_state(game:Node3D,dt:float)->void:
	if not registered:return
	var w=game.world
	var p=w.P
	var pet=w.find_ent(TEST_ID)
	var near:Node3D=game.visuals.get(TEST_ID)
	var mounting:Dictionary=p.get_meta("mnt",{})
	var test_mount:bool=p.mount!=null and p.mount.id==TEST_ID
	var mounting_test:=String(mounting.get("id",""))==TEST_ID
	var target:Node3D=game.mount_vis if test_mount else near
	var h4=tack_for(target)
	if not test_mount and not mounting_test and pet!=null and h4!=null:
		var frame:Dictionary=canonical_data.frames[0]
		var l:=ar.find_bone("Foot.L")
		var r:=ar.find_bone("Foot.R")
		var a:=tf(frame.bones[canonical_ids[l]])*ar.get_bone_global_rest(l)
		var b:=tf(frame.bones[canonical_ids[r]])*ar.get_bone_global_rest(r)
		var point:=hr.global_transform*((a.origin+b.origin)*.5)
		pet["aurora_stirrup"]=Vector3(point.x,pet.pos.y,point.z)
	if not avatar.selected or p.cam=="1p" or p.dead>0 or p.swim or p.fly or (p.mount!=null and not test_mount):
		if active:exit_ride()
		foot_clip = ""
		am_root.visible=avatar.selected
		portrait_key.hide()
		if game.aurora_duel != null:
			game.aurora_duel.sword.hide()
		return
	if h4==null or not (test_mount or (mounting_test and float(mounting.get("pk",-1.))>=0.)):
		if active:exit_ride()
		if avatar.visible:
			if avatar.armored_ground_motion:
				if game.aurora_duel != null:
					game.aurora_duel.restore_base()
				avatar.ap.advance(dt)
				plant_ground_feet(p, dt)
				if game.aurora_duel != null:
					game.aurora_duel.pose(p, dt)
			avatar.retrato.hair_motion_active=avatar.locomotion_speed>.23
			am_update(dt)
		update_portrait_key(game)
		if h4!=null:
			reins_rest()
			apply_tread(1)
		return
	foot_clip = ""
	active=true
	avatar.visible=true
	game.hero.visible=false
	avatar.ap.pause()
	if test_mount:
		pose_state="ride"
		var seat_id:=hr.find_bone("spine_02")
		var head_id:=hr.find_bone("head")
		var seat:=hr.get_bone_global_pose(seat_id)*hr.get_bone_global_rest(seat_id).affine_inverse()
		var head:=hr.get_bone_global_pose(head_id)*hr.get_bone_global_rest(head_id).affine_inverse()
		relocate(hr.global_transform*seat*rider_sit)
		apply_pose(144)
		pose_ride(h4,seat,dt)
		if rein_material!=null:rein_material.set_shader_parameter("bridle_local",seat.affine_inverse()*head)
		apply_tread(144)
		if not _ready_printed:
			_ready_printed=true
			print("PLANTA_ARMORED_RIDING_ACTIVE ",TEST_ID," gait ",h4.player.current_animation)
	else:
		var q:=clampf(float(mounting.pk),0.,1.)
		var frame:=clampi(1+roundi(143.*(q if bool(mounting.up) else 1.-q)),1,144)
		pose_state="mount" if bool(mounting.up) else "dismount"
		relocate(hr.global_transform*rider_sit)
		apply_pose(frame)
		am_lift_frame=frame
		am_first_left_step(frame)
		am_arm_coord(true)
		apply_tread(frame)
		reins_rest()
		if rein_material!=null:rein_material.set_shader_parameter("held",smoothstep(114.,126.,float(frame)))
		cg_reins_close(smoothstep(115.,135.,float(frame)),Transform3D.IDENTITY)
		phase_count+=1
	am_update()
	update_portrait_key(game)

func install_portrait_key()->void:
	var face:=rider.find_child("low",true,false) as GeometryInstance3D
	face.layers|=PORTRAIT_LAYER
	portrait_key=OmniLight3D.new()
	portrait_key.name="ArmoredAuroraPortraitBounce"
	portrait_key.light_cull_mask=PORTRAIT_LAYER
	portrait_key.light_color=Color(1.,.94,.88)
	portrait_key.light_specular=.13
	portrait_key.omni_range=1.65
	portrait_key.omni_attenuation=1.25
	portrait_key.shadow_enabled=false
	portrait_key.hide()
	add_child(portrait_key)

func update_portrait_key(game:Node3D)->void:
	portrait_key.visible=avatar.visible
	if not portrait_key.visible:return
	var head:=ar.get_bone_global_pose(ar.find_bone("Head"))
	var at:=ar.to_global(head.origin)
	var forward:=avatar.global_basis.z.normalized()
	var side:=avatar.global_basis.x.normalized()
	portrait_key.global_position=at+forward*.62+side*.23+Vector3.UP*.28
	var darkness:=ValleyNight.night_k(game.world) if ValleyNight.enabled() else 0.
	portrait_key.light_energy=lerpf(.18,.045,darkness)

func relocate(t:Transform3D)->void:
	# Keep the visual node where the game placed it; only its own skeleton
	# is positioned against the real Horse4 anchor for this transition.
	ar.global_transform=t
	ar.force_update_transform()

func exit_ride()->void:
	active=false
	pose_state="ground"
	cg_tilt=0.
	cg_sway=Vector3.ZERO
	am_lift_frame=0
	ar.transform=old_ar
	ar.force_update_transform()
	avatar.ap.stop()
	avatar.ap.play(avatar.standing_clip())
	avatar.ap.advance(0.)

func apply_pose(frame0:int)->void:
	var data:Dictionary=canonical_data.frames[frame0-1]
	var poses:Array[Transform3D]=[]
	for i in ar.get_bone_count():
		var parent:=ar.get_bone_parent(i)
		var inherited:=poses[parent] if parent>=0 else Transform3D.IDENTITY
		if canonical_ids.has(i):
			# Exported transforms are already in the horse frame. Undo the
			# rider rig's placement before writing skeleton-local bones so
			# its saddle-height translation isn't applied a second time.
			var want:=rider_sit.affine_inverse()*tf(data.bones[canonical_ids[i]])*ar.get_bone_global_rest(i)
			ar.set_bone_pose(i,inherited.affine_inverse()*want)
			poses.append(want)
		else:poses.append(inherited*ar.get_bone_pose(i))
	ar.force_update_all_bone_transforms()

func apply_tread(frame0:int)->void:
	if tack_current.is_empty():return
	var data:Dictionary=canonical_data.frames[frame0-1]
	var fold:=hr.global_transform*tf(data.tread)*tf(canonical_data.frames[0].tread).affine_inverse()*hr.global_transform.affine_inverse()
	for part in tack_current.parts:
		var parent:Transform3D=(part.get_parent() as Node3D).global_transform
		part.transform=parent.affine_inverse()*fold*parent*tack_current.parts[part]

func reins_rest()->void:
	if rein_material==null:return
	rein_material.set_shader_parameter("held",0.)
	rein_material.set_shader_parameter("tug_positive",Vector3.ZERO)
	rein_material.set_shader_parameter("tug_negative",Vector3.ZERO)
	rein_material.set_shader_parameter("bridle_local",Transform3D.IDENTITY)

func pose_ride(h4,seat:Transform3D,dt:float)->void:
	var clip:=String(h4.player.current_animation)
	var phase:=0.
	if not clip.is_empty() and h4.player.current_animation_length>.001:
		phase=h4.player.current_animation_position/h4.player.current_animation_length*TAU
	var gain:=0. if clip in ["","idle"] else (.30 if clip=="walk" else .62 if clip in ["trot","canter"] else 1.)
	var lean:=deg_to_rad(0. if gain<=0. else 2. if gain<.4 else 9. if gain<.9 else 22.)
	var up:=seat.basis.orthonormalized().y
	var pitch:=clampf(atan2(up.z,up.y),-.18,.18)
	var roll:=clampf(atan2(up.x,up.y),-.15,.15)
	var target:=lean+gain*(.058*sin(phase-.4)-.43*pitch)
	cg_tilt=lerpf(cg_tilt,target,1.-exp(-8.*dt))
	var shift:=Vector3(.010*gain*sin(phase+.7),gain*.026*cos(phase+.25)+(.028 if gain>.9 else 0.),.020*gain*sin(phase-.4))
	cg_sway=cg_sway.lerp(shift,1.-exp(-11.*dt))
	var wrists:Array=[]
	var feet:Array=[]
	for side in ["L","R"]:
		for data in [["UpperArm","Forearm","Hand"],["Thigh","Shin","Foot"]]:
			var ids:Array=[ar.find_bone(data[0]+"."+side),ar.find_bone(data[1]+"."+side),ar.find_bone(data[2]+"."+side)]
			if min(ids[0],ids[1],ids[2])<0:continue
			var row:Array=[ids,skel_point(ids[1]),ar.get_bone_global_pose(ids[2])]
			if data[2]=="Hand":wrists.append(row)
			else:feet.append(row)
	var hip:=ar.find_bone("Hips")
	var hp:=ar.get_bone_global_pose(hip)
	hp.origin+=ar.global_transform.basis.inverse()*(hr.global_transform*seat).basis*cg_sway
	ar.set_bone_global_pose(hip,hp)
	ar.force_update_all_bone_transforms()
	ride_balance_bone("Spine",cg_tilt*.69-.33*pitch,Vector3.RIGHT)
	ride_balance_bone("Chest",cg_tilt*.31-.21*pitch,Vector3.RIGHT)
	ride_balance_bone("Chest",.34*roll+.024*sin(phase+.5)*gain,Vector3.BACK)
	ride_balance_bone("Neck",-.35*cg_tilt-.29*pitch,Vector3.RIGHT)
	ride_balance_bone("Head",-.21*cg_tilt-.25*pitch,Vector3.RIGHT)
	am_arm_coord(false)
	var local_to_stage:=stage.global_transform.affine_inverse()*ar.global_transform
	for row in wrists+feet:
		var ids:Array=row[0]
		var original:Transform3D=row[2]
		solve_limb(ids,local_to_stage*original.origin,local_to_stage*Vector3(row[1]),1.,true)
		var now:=ar.get_bone_global_pose(ids[2])
		rider_pose_max=maxf(rider_pose_max,now.origin.distance_to(original.origin))
		now.basis=original.basis
		ar.set_bone_global_pose(ids[2],now)
	ar.force_update_all_bone_transforms()
	if rein_material!=null:rein_material.set_shader_parameter("held",1.)
	cg_reins_close(1.,seat,true)
	if clip!=ride_clip_prev:
		ride_clip_prev=clip
		phase_markers[clip]=true
		print("PLANTA_ARMORED_GAIT ",clip," max contact drift ",rider_pose_max)

func tf(x: Array) -> Transform3D:
	return Transform3D(Vector3(x[0],x[1],x[2]),Vector3(x[3],x[4],x[5]),Vector3(x[6],x[7],x[8]),Vector3(x[9],x[10],x[11]))

func v3(x: Array) -> Vector3:
	return Vector3(x[0],x[1],x[2])

func socket(node: Node3D, key: String) -> bool:
	var name0:="Tack_"+key
	var part: Node3D=node.find_child(name0,true,false)
	if part==null: return false
	var bone:="head" if key=="head" else "spine_02"
	var id:=hr.find_bone(bone)
	if id<0:return false
	var at:=BoneAttachment3D.new()
	at.name="Elvish tack "+key
	at.bone_name=bone
	hr.add_child(at)
	part.reparent(at,false)
	part.transform=hr.get_bone_global_rest(id).affine_inverse()
	return true

func ready_reins(tack: Node3D) -> void:
	var strap: Node3D=tack.find_child("Tack_rein",true,false)
	if strap==null:strap=hr.find_child("Tack_rein",true,false)
	if strap==null:return
	var sh:=Shader.new()
	sh.code="""
shader_type spatial;
render_mode cull_disabled;
uniform float held = 1.0;
uniform mat4 bridle_local = mat4(1.0);
uniform vec4 leather : source_color = vec4(.125,.051,.035,1.);
uniform float sheen = .52;
uniform vec3 tug_positive = vec3(0.);
uniform vec3 tug_negative = vec3(0.);
uniform vec2 rein_slack=vec2(0.);
void vertex(){
	float drape = smoothstep(.95,1.38,VERTEX.y) * (1.-smoothstep(.355,.595,VERTEX.z));
	VERTEX.y -= .118*drape*(1.-held);
	VERTEX.z -= .145*drape*(1.-held);
	// Pull around the actual fitted grip, tapering to zero at the bit and at the rear rein.
	float grip_window=(1.-smoothstep(.020,.120,abs(VERTEX.z-.2554)))*(1.-smoothstep(.043,.13,abs(VERTEX.y-1.3936)));
	float mirrored=smoothstep(-.028,.028,VERTEX.x);
	float to_bit=smoothstep(.35,.76,VERTEX.z);
	VERTEX+=mix(tug_negative,tug_positive,mirrored)*grip_window*held;
	float slack_u=clamp((VERTEX.z-.333)/.416,0.,1.);
	float sling=sin(3.14159265*slack_u);
	float gravity_slack=mix(rein_slack.x,rein_slack.y,mirrored)*sling*sling*held;
	vec3 on_bit=(bridle_local*vec4(VERTEX,1.)).xyz;
	VERTEX=mix(VERTEX,on_bit,to_bit);
	VERTEX.y-=gravity_slack;
}
void fragment(){ ALBEDO=leather.rgb; ROUGHNESS=sheen; SPECULAR=.27; }
"""
	for o in strap.find_children("*","MeshInstance3D",true,false):
		var m:=o.get_active_material(0) as StandardMaterial3D
		rein_material=ShaderMaterial.new();rein_material.shader=sh
		if m!=null:
			rein_material.set_shader_parameter("leather",m.albedo_color)
			rein_material.set_shader_parameter("sheen",m.roughness)
		o.material_override=rein_material

func skel_point(i: int) -> Vector3:
	return ar.get_bone_global_pose(i).origin

func plant_ground_feet(p, dt: float) -> void:
	var clip := String(avatar.ap.current_animation)
	if not p.on_ground or p.slide or p.dash_t > 0.0 or not FOOT_CONTACT.has(clip):
		foot_clip = ""
		return
	if clip != foot_clip:
		foot_clip = clip
		foot_blend = 0.0
		foot_anchors.fill(Vector3.INF)
	foot_blend = minf(1., foot_blend + dt / .13)
	var phase: float = avatar.ap.current_animation_position / avatar.ap.current_animation_length
	var windows: Array = FOOT_CONTACT[clip]
	for side in 2:
		var strength := 0.0
		for i in range(side, windows.size(), 2):
			var window: Vector2 = windows[i]
			var since := fposmod(phase - window.x, 1.)
			var remaining := window.y - window.x - since
			strength = maxf(strength, smoothstep(0., .035, since) * smoothstep(0., .045, remaining))
		if strength <= 0.0:
			foot_anchors[side] = Vector3.INF
			continue
		var bones := foot_bones[side]
		var toe := ar.to_global(skel_point(bones[3]))
		if foot_anchors[side] == Vector3.INF or toe.distance_to(foot_anchors[side]) > .45:
			foot_anchors[side] = toe
		var correction: Vector3 = foot_anchors[side] - toe
		correction.y = 0.0 # retain the clip's heel roll and stair clearance
		correction = correction.limit_length(.20) * strength * foot_blend
		if correction.length_squared() < .000001:
			continue
		var ankle := skel_point(bones[2])
		var target := ar.to_local(ar.to_global(ankle) + correction)
		solve_limb_pose(bones[0], bones[1], bones[2], target, skel_point(bones[1]), true)


func look_swing(b: Basis,old: Vector3,next: Vector3)->Basis:
	if old.length()<.001 or next.length()<.001:return b
	return Basis(Quaternion(old.normalized(),next.normalized()))*b

func accurate_swing(b:Basis,old:Vector3,next:Vector3)->Basis:
	var from:=old.normalized()
	var toward:=next.normalized()
	var axis:=from.cross(toward)
	var sinw:=axis.length()
	var cosw:=from.dot(toward)
	if sinw>.00000001:return Basis(axis/sinw,atan2(sinw,cosw))*b
	return b if cosw>=0. else look_swing(b,old,next)

func solve_limb(j: Array, target_stage: Vector3, pole_stage: Vector3, blend:float, precise:bool=false) -> void:
	var aim:=ar.global_transform.affine_inverse()*(stage.global_transform*target_stage)
	var pole:=ar.global_transform.affine_inverse()*(stage.global_transform*pole_stage)
	var ankle := int(j[2])
	solve_limb_pose(int(j[0]), int(j[1]), ankle, skel_point(ankle).lerp(aim, blend), pole, precise)


func solve_limb_pose(parent: int, knee: int, ankle: int, aim: Vector3, pole: Vector3, precise: bool) -> void:
	var p:=skel_point(parent)
	var q:=skel_point(knee)
	var r:=skel_point(ankle)
	var l1:=p.distance_to(q);var l2:=q.distance_to(r)
	if l1<.01 or l2<.01:return
	var ray:=aim-p;var dir:=ray.normalized()
	if dir.is_zero_approx():return
	var len:=clampf(ray.length(),absf(l1-l2)+.002,l1+l2-.003)
	var along:=(l1*l1-l2*l2+len*len)/(2.*len)
	var up:=pole-p;up=(up-dir*up.dot(dir)).normalized()
	if up.is_zero_approx():up=(q-p-dir*(q-p).dot(dir)).normalized()
	var wanted:=p+dir*along+up*sqrt(maxf(0.,l1*l1-along*along))
	var foot_rot:=ar.get_bone_global_pose(ankle).basis
	var first:=ar.get_bone_global_pose(parent);first.basis=accurate_swing(first.basis,q-p,wanted-p) if precise else look_swing(first.basis,q-p,wanted-p)
	ar.set_bone_global_pose(parent,first);ar.force_update_all_bone_transforms()
	var second:=ar.get_bone_global_pose(knee)
	second.basis=accurate_swing(second.basis,skel_point(ankle)-second.origin,(p+dir*len)-second.origin) if precise else look_swing(second.basis,skel_point(ankle)-second.origin,(p+dir*len)-second.origin)
	ar.set_bone_global_pose(knee,second);ar.force_update_all_bone_transforms()
	ar.set_bone_global_pose(ankle,Transform3D(foot_rot,skel_point(ankle)))
	ar.force_update_all_bone_transforms()

func ride_balance_bone(key:String,angle:float,axis:Vector3) -> void:
	var i:=ar.find_bone(key)
	if i<0:return
	var p:=ar.get_bone_global_pose(i)
	var ax:=(ar.global_transform.basis.inverse()*stage.global_transform.basis*axis).normalized()
	p.basis=Basis(ax,angle)*p.basis
	ar.set_bone_global_pose(i,p)
	ar.force_update_all_bone_transforms()

func cg_grip_center(side:String)->Vector3:
	var h:=ar.get_bone_global_pose(ar.find_bone("Hand."+side))
	var a:=skel_point(ar.find_bone("Middle1."+side))
	var b:=skel_point(ar.find_bone("Middle2."+side))
	var c:=skel_point(ar.find_bone("Middle3."+side))
	return a*.23+b*.42+c*.35-h.basis.z.normalized()*.006

func cg_close_fingers(side:String,amount:float)->void:
	if amount<.001:return
	for finger in ["Index","Middle","Ring","Little"]:
		var id0:=ar.find_bone(finger+"1."+side)
		var id1:=ar.find_bone(finger+"2."+side)
		var id2:=ar.find_bone(finger+"3."+side)
		if min(id0,id1,id2)<0:continue
		var axis:=(skel_point(id1)-skel_point(id0)).cross(skel_point(id2)-skel_point(id1))
		if axis.length_squared()<.00000001:continue
		axis=axis.normalized()
		for row in [[id0,9.0],[id1,6.0],[id2,16.0]]:
			var j:int=row[0]
			var p:=ar.get_bone_global_pose(j)
			p.basis=Basis(axis,deg_to_rad(float(row[1]))*amount)*p.basis
			ar.set_bone_global_pose(j,p)
			ar.force_update_all_bone_transforms()
	var thumb:=ar.find_bone("Thumb1."+side)
	var thumb_tip:=ar.find_bone("Thumb3."+side)
	var index:=ar.find_bone("Index2."+side)
	if min(thumb,thumb_tip,index)>=0:
		var p:=ar.get_bone_global_pose(thumb)
		var t:=skel_point(thumb_tip)
		var target:=skel_point(index)+(t-skel_point(index)).normalized()*.014
		var from:=(t-p.origin).normalized()
		var to:=(target-p.origin).normalized()
		var q:=Quaternion(from,to)
		p.basis=Basis(Quaternion.IDENTITY.slerp(q,.65*amount))*p.basis
		ar.set_bone_global_pose(thumb,p)
		ar.force_update_all_bone_transforms()

func cg_reins_close(amount:float,seat:Transform3D,animate_fingers:bool=true)->void:
	if rein_material==null:return
	for side in ["L","R"]:
		if animate_fingers:cg_close_fingers(side,amount)
		var key:="R · REIN GRIP" if side=="L" else "L · REIN GRIP"
		var anchor:=v3(fit.markers[key])
		var grip:=(hr.global_transform*seat).affine_inverse()*ar.global_transform*cg_grip_center(side)
		var pull:=(grip-anchor).limit_length(.21)
		var uniform_name:="tug_positive" if side=="L" else "tug_negative"
		rein_material.set_shader_parameter(uniform_name,pull*amount)
		if amount>.995:
			cg_rope_error=maxf(cg_rope_error,(anchor+pull).distance_to(grip))

func am_add(path:String)->bool:
	var packet:=load(path) as PackedScene
	if packet==null:return false
	am_root=packet.instantiate()
	ar.add_child(am_root)
	am_skin=am_root.get_node("PlateMounts") as Skeleton3D
	am_waist=am_root.get_meta("armor_waist_hinges",[])
	am_shoulders=am_root.get_meta("armor_shoulders",[])
	var fallback:=StandardMaterial3D.new()
	fallback.albedo_color=Color("#282a2d")
	fallback.roughness=.92
	for piece in am_skin.get_children():
		for i in piece.mesh.get_surface_count():
			var m:Material=piece.get_active_material(i)
			if m is ShaderMaterial and m.shader==null:piece.material_override=fallback
	if not OS.get_cmdline_user_args().has("--aurora-original-paint"):
		preload("res://scripts/game/aurora_sapphire_finish.gd").apply(am_skin)
	am_idle_cuisses=preload("res://scripts/game/aurora_thigh_coverage.gd").build(am_skin)
	if OS.get_cmdline_user_args().has("--aurora-cuisse-overlap"):
		preload("res://scripts/game/aurora_upper_cuisses.gd").add_pair(am_skin)
	var kept:=0
	var gone:=0
	for mesh in rider.find_children("*","MeshInstance3D",true,false):
		if am_root.is_ancestor_of(mesh):continue
		var nm:=String(mesh.name).to_lower()
		# Preserve the exact face, eyes, hair, crown and jewelry. Hide
		# only the original gown layers and the body under the fitted liner.
		if nm=="cuerpo" or nm.begins_with("vestido") or nm.begins_with("bordado") or nm.begins_with("manga") or nm.begins_with("volante") or nm.begins_with("velo") or nm.begins_with("canto_escote"):
			mesh.hide()
			gone+=1
		elif mesh.visible:kept+=1
	for i in am_skin.get_bone_count():
		var n:=am_skin.get_bone_name(i)
		var j:=ar.find_bone(n)
		am_map.append(j)
		am_old_rest.append(am_skin.get_bone_global_rest(i))
		am_new_rest.append(ar.get_bone_global_rest(j) if j>=0 else Transform3D.IDENTITY)
		if j>=0 and String(n) in ["Hips","Head","Chest","Foot.L","Hand.L","UpperArm.L"]:
			print("MOUNT_ARMOR_REST ",n," ",am_old_rest.back().origin," / ",am_new_rest.back().origin)
	am_hip_liner=preload("res://scripts/game/aurora_hip_liner.gd").attach(rider)
	var under := am_skin.get_node_or_null("PaddedUndersuit") as MeshInstance3D
	if under != null:
		under.material_override = preload("res://scripts/game/aurora_hip_liner.gd").textile()
	var face:=rider.find_child("low",true,false) as MeshInstance3D
	assert(face!=null and face.visible and face.get_active_material(0)!=null)
	print("MOUNT_ORIGINAL_FACE_VISIBLE ",face.name)
	print("MOUNT_ARMOR_FITTED rig ",am_skin.get_bone_count()," shell parts ",am_skin.get_child_count()," hidden dress meshes ",gone," original retained ",kept," hinged panels ",am_waist.size())
	return am_skin.get_child_count()>20

func am_update(dt:float=-1.)->void:
	if am_skin==null:return
	am_seat_head_on_collar()
	var chest:=ar.get_bone_global_pose(ar.find_bone("Chest"))
	var hip:=ar.get_bone_global_pose(ar.find_bone("Hips"))
	var poses:Array[Transform3D]=[]
	var hip_side:=ar.get_bone_global_pose(ar.find_bone("Thigh.L")).origin-ar.get_bone_global_pose(ar.find_bone("Thigh.R")).origin
	hip_side=hip_side.normalized()
	var up:=(ar.global_transform.basis.inverse()*(hr.global_transform.basis.y if is_instance_valid(hr) else Vector3.UP)).normalized()
	var target_skirt:Array=avatar.armored_idle_skirt.get(avatar.ap.current_animation,[]) if pose_state=="ground" else []
	var target_weight:=0. if target_skirt.is_empty() else 1.
	if not target_skirt.is_empty():
		am_idle_skirt=target_skirt
	am_idle_weight=target_weight if dt<0. or pose_state!="ground" else move_toward(am_idle_weight,target_weight,dt/.145)
	var standing_weight:=smoothstep(0.,1.,am_idle_weight)
	var walk_skirt:=am_idle_skirt if standing_weight>0. else []
	var walking: bool = pose_state=="ground" and avatar.ap.current_animation in ["mujer_andar_fem","mujer_andar_normal"]
	if am_idle_cuisses!=null:
		am_idle_cuisses.set_blend_shape_value(0,lerpf(.33 if walking else 0.,1.,standing_weight))
	if not walk_skirt.is_empty():
		hip_side=hip_side.lerp(walk_skirt[0],standing_weight).normalized()
	var chest_socket:=am_skin.find_bone("Chest")
	var shoulder_map:Dictionary={}
	for h in am_shoulders:shoulder_map[String(h.name)]=h
	var panels:Dictionary={}
	for h in am_waist:panels[String(h.name)]=h
	for i in am_skin.get_bone_count():
		var name0:=String(am_skin.get_bone_name(i))
		var j:=am_map[i]
		var parent:=am_skin.get_bone_parent(i)
		var inherited:=poses[parent] if parent>=0 else Transform3D.IDENTITY
		var out:=inherited*am_skin.get_bone_rest(i)
		if j>=0:
			var native:=ar.get_bone_global_pose(j)
			# Match rotation axes without forcing a different body rest pose.
			out=Transform3D(native.basis*am_new_rest[i].basis.inverse()*am_old_rest[i].basis,native.origin)
		elif name0=="WalkRightGreaveOnly":
			var j0:=ar.find_bone("Shin.R")
			var old0:=am_skin.find_bone("Shin.R")
			var q:=ar.get_bone_global_pose(j0)
			out=Transform3D(q.basis*ar.get_bone_global_rest(j0).basis.inverse()*am_old_rest[old0].basis,q.origin)*(am_old_rest[old0].affine_inverse()*am_old_rest[i])
		if shoulder_map.has(name0) and chest_socket>=0:
			var h:Dictionary=shoulder_map[name0]
			var c:Transform3D=poses[chest_socket]
			var side:=String(h.arm).right(2)
			var arm:=ar.get_bone_global_pose(ar.find_bone(h.arm)).origin
			var elbow:=ar.get_bone_global_pose(ar.find_bone("Forearm"+side)).origin
			var direction:Vector3=(c.basis.inverse()*(elbow-arm)).normalized()
			var arc:=Quaternion(Vector3(h.reference),direction)
			var qt:=arc.get_angle()
			var hcap:=deg_to_rad(13.)
			var follow:=Basis(Quaternion.IDENTITY.slerp(arc,hcap*tanh(.28*qt/hcap)/maxf(qt,.0001)))
			var fixed:Transform3D=h.home
			var pv:Vector3=h.pivot
			fixed.origin=pv+follow*(fixed.origin-pv)
			fixed.basis=follow*fixed.basis
			out=c*fixed
		if panels.has(name0) and chest_socket>=0:
			var h:Dictionary=panels[name0]
			var c:Transform3D=poses[chest_socket]
			var left:=name0.ends_with("L") or name0.ends_with("_l")
			var side:="L" if left else "R"
			var th:=ar.get_bone_global_pose(ar.find_bone("Thigh."+side)).origin
			var knee:=ar.get_bone_global_pose(ar.find_bone("Shin."+side)).origin
			var dir:=(knee-th).normalized()
			if not walk_skirt.is_empty():
				dir=dir.lerp(walk_skirt[1 if left else 2],standing_weight).normalized()
			var open:=smoothstep(-.77,.04,dir.dot(up))
			var initial_step:=smoothstep(10.,19.,float(am_lift_frame))*(1.-smoothstep(41.,55.,float(am_lift_frame)))
			var flare:=deg_to_rad(29.)*open*(1.-initial_step)
			am_mount_hinge=maxf(am_mount_hinge,rad_to_deg(flare))
			var local:=am_old_rest[chest_socket].affine_inverse()*am_old_rest[i]
			var axis:Vector3=h.axis
			var pivot:Vector3=h.pivot
			var b:=Basis(axis.normalized(),flare)
			out=c*local*Transform3D(b,pivot-b*pivot)
			out.origin+=hip_side*(.035*open*(1.-initial_step)*(1. if left else -1.))
		# Seat the rigid cuisses higher under the skirt in this standing
		# fit. Shin/boot sockets continue to use their unchanged body bones.
		if (standing_weight>0. or walking) and (name0=="Thigh.L" or name0=="Thigh.R"):
			var knee:=ar.get_bone_global_pose(ar.find_bone("Shin"+name0.right(2))).origin
			out.origin+=(out.origin-knee).normalized()*lerpf(.046 if walking else 0.,.094,standing_weight)
		am_skin.set_bone_pose(i,inherited.affine_inverse()*out)
		poses.append(out)
	am_skin.force_update_all_bone_transforms()

func am_collar_anchors(chest_delta: Transform3D) -> PackedVector3Array:
	# Measured centers of two cross-sections of the throat opening.
	var lower := chest_delta * Vector3(0., -.170, -.035)
	var rim := chest_delta * Vector3(0., -.055, -.016)
	var axis := (rim - lower).normalized()
	return PackedVector3Array([lower - axis * .062, rim])


# The throat opening is a fixed part of the breastplate. Resolve this
# after locomotion, combat or riding has produced its full pose, so neither
# a clip's neck translation nor a blend can pull the face off the collar.
func am_seat_head_on_collar() -> void:
	var chest_id := ar.find_bone("Chest")
	var neck := ar.find_bone("Neck")
	var head := ar.find_bone("Head")
	if min(chest_id, neck, head) < 0: return
	var chest_delta := ar.get_bone_global_pose(chest_id) * ar.get_bone_global_rest(chest_id).affine_inverse()
	var anchors := am_collar_anchors(chest_delta)
	var base := anchors[0]
	var rim := anchors[1]
	var axis := (rim - base).normalized()
	var neck_now := ar.get_bone_global_pose(neck)
	var head_now := ar.get_bone_global_pose(head)
	var head_rest := ar.get_bone_global_rest(head)
	var cervical := head_rest.origin - ar.get_bone_global_rest(neck).origin
	var tip := base + axis * cervical.length()
	var from := (head_now.origin - neck_now.origin).normalized()
	if from.length_squared() < .9: from = (chest_delta.basis * cervical).normalized()
	neck_now.basis = Basis(Quaternion(from, axis)) * neck_now.basis
	ar.set_bone_global_pose(neck, Transform3D(neck_now.basis, base))
	# Keep authored gaze inside a normal range relative to the moving collar.
	# In particular, do not counter-rotate the entire head in world space
	# while the rider folds over the saddle.
	var neutral := (chest_delta.basis * head_rest.basis).orthonormalized().get_rotation_quaternion()
	var authored := head_now.basis.orthonormalized().get_rotation_quaternion()
	var bend := neutral.angle_to(authored)
	var gaze := neutral.slerp(authored, minf(1., deg_to_rad(42.) / maxf(.001, bend)))
	var basis := Basis(gaze).scaled_local(head_now.basis.get_scale())
	ar.set_bone_global_pose(head, Transform3D(basis, tip))
	ar.force_update_all_bone_transforms()
	var off := ar.get_bone_global_pose(head).origin - rim
	am_collar_error = maxf(am_collar_error, (off - axis * off.dot(axis)).length())
	am_neck_drift = maxf(am_neck_drift, absf(ar.get_bone_global_pose(head).origin.distance_to(ar.get_bone_global_pose(neck).origin) - cervical.length()))

func am_arm_coord(keep_hand:bool)->void:
	var c:=ar.find_bone("Chest")
	var c_now:=ar.get_bone_global_pose(c)
	var c_inv:=ar.get_bone_global_rest(c).affine_inverse()
	var to_stage:=stage.global_transform.affine_inverse()*ar.global_transform
	for side in ["L","R"]:
		var ids:Array=[ar.find_bone("UpperArm."+side),ar.find_bone("Forearm."+side),ar.find_bone("Hand."+side)]
		var cl:=ar.find_bone("Clavicle."+side)
		if min(ids[0],ids[1],ids[2],cl)<0:continue
		var hand:=ar.get_bone_global_pose(ids[2])
		var elbow:=skel_point(ids[1])
		var l1:=skel_point(ids[0]).distance_to(elbow)
		var l2:=elbow.distance_to(hand.origin)
		# The top of the pauldron is carried by the chest, while the
		# clavicle contributes at the armhole and the elbow bends to reach.
		var ref:=c_inv*ar.get_bone_global_rest(cl)
		var prev:=ar.get_bone_global_pose(cl)
		prev.origin+=(c_now*ref.origin-prev.origin).limit_length(.042)*.80
		ar.set_bone_global_pose(cl,prev)
		ar.force_update_all_bone_transforms()
		var upper:=ar.get_bone_global_pose(ids[0])
		var socket:=c_now*(c_inv*ar.get_bone_global_rest(ids[0]).origin)
		var offset:=(socket-upper.origin).limit_length(.057)
		upper.origin+=offset*.64
		if keep_hand:
			var ray:=hand.origin-upper.origin
			var reach:=clampf(ray.length(),absf(l1-l2)+.003,l1+l2-.0035)
			if not ray.is_zero_approx():upper.origin+=ray.normalized()*(ray.length()-reach)
		ar.set_bone_global_pose(ids[0],upper)
		ar.force_update_all_bone_transforms()
		if keep_hand:
			solve_limb(ids,to_stage*hand.origin,to_stage*elbow,1.,true)
			var after:=ar.get_bone_global_pose(ids[2])
			am_brace_error=maxf(am_brace_error,after.origin.distance_to(hand.origin))
			after.basis=hand.basis
			ar.set_bone_global_pose(ids[2],after)
	ar.force_update_all_bone_transforms()

func am_first_left_step(frame0:int)->void:
	var f:=float(frame0)
	var gain:=smoothstep(20.,30.,f)*(1.-smoothstep(40.,52.,f))
	if gain<.0001:return
	var ids:Array=[ar.find_bone("Thigh.L"),ar.find_bone("Shin.L"),ar.find_bone("Foot.L")]
	var foot:=ar.get_bone_global_pose(ids[2])
	var before_knee:=skel_point(ids[1])
	var toe:=ar.find_bone("Toe.L")
	var before_toe:=skel_point(toe)
	var horse_to_rider:=ar.global_transform.affine_inverse()*hr.global_transform
	var foot_stage:=horse_to_rider.affine_inverse()*foot.origin
	var hip_stage:=horse_to_rider.affine_inverse()*skel_point(ids[0])
	var raw:=horse_to_rider.affine_inverse()*before_knee
	# Keep the boot's original arc and contact. Bring the knee forward
	# above it instead of letting the upper leg flare out to the side.
	var lane:=hip_stage.lerp(foot_stage,.48)+Vector3(-.055,.33,.030)
	var pole:=raw.lerp(lane,.55*gain)
	var to_stage:=stage.global_transform.affine_inverse()*ar.global_transform
	solve_limb(ids,to_stage*foot.origin,to_stage*(horse_to_rider*pole),1.,true)
	var placed:=ar.get_bone_global_pose(ids[2])
	placed.basis=foot.basis
	ar.set_bone_global_pose(ids[2],placed)
	ar.force_update_all_bone_transforms()
	am_step_toe_error=maxf(am_step_toe_error,skel_point(toe).distance_to(before_toe))
	am_step_knee_move=maxf(am_step_knee_move,skel_point(ids[1]).distance_to(before_knee))
