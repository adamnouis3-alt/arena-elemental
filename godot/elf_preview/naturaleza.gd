extends Node3D
var actor: Node3D
var sk: Skeleton3D
var sigil: ShaderMaterial
var motes: ShaderMaterial
var accent: GPUParticles3D
var spark: OmniLight3D
var hands: Array[OmniLight3D] = []
var hand_ids: Array[int] = []
var power_on := false
var time := 0.0
var cast_age := 10.0
var level := 0.0

func ready_for(root: Node3D) -> void:
	actor=root
	sk=root.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	var disk:=MeshInstance3D.new()
	var plane:=PlaneMesh.new(); plane.size=Vector2(3.2,3.2); disk.mesh=plane
	sigil=ShaderMaterial.new(); sigil.shader=preload("res://elf_preview/savia_sigil.gdshader")
	disk.material_override=sigil; disk.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disk); disk.position.y=.019
	var g:=MeshInstance3D.new()
	g.custom_aabb=AABB(Vector3(-3,-.12,-3),Vector3(6,4,6))
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 77:
		var seed:=float(i)/77.0
		var sz:=fposmod(float(i)*.61803,1.)
		for uv0 in [Vector2(0,0),Vector2(1,1),Vector2(1,0),Vector2(0,0),Vector2(0,1),Vector2(1,1)]:
			st.set_uv(uv0);st.set_uv2(Vector2(seed,sz));st.add_vertex(Vector3.ZERO)
	g.mesh=st.commit();motes=ShaderMaterial.new();motes.shader=preload("res://elf_preview/savia_leaf.gdshader")
	g.material_override=motes;g.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(g)
	spark=OmniLight3D.new();spark.light_color=Color("#72ffa8");spark.omni_range=2.2;spark.light_energy=0.
	add_child(spark);spark.position.y=.38
	for name0 in ["Hand.L","Hand.R"]:
		var o:=OmniLight3D.new();o.light_color=Color("#a1ff9b");o.omni_range=.64;o.light_energy=0.
		add_child(o);hands.append(o);hand_ids.append(sk.find_bone(name0))
	_add_spark_accent()
	visible=false

# Single small cast accent; the leaf cloud itself remains procedural.
func _add_spark_accent() -> void:
	var sprite := preload("res://elf_preview/packed_assets.gd").texture("res://elf_preview/third_party/kenney-spark-07.png")
	if sprite == null: return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture=sprite
	mat.albedo_color=Color("#baffd8")
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
	mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	var quad := QuadMesh.new()
	quad.size=Vector2(.115,.115)
	quad.material=mat
	var impulse := ParticleProcessMaterial.new()
	impulse.direction=Vector3.UP
	impulse.spread=72.
	impulse.initial_velocity_min=.4
	impulse.initial_velocity_max=1.6
	impulse.gravity=Vector3(0,-.7,0)
	impulse.scale_min=.45
	impulse.scale_max=1.1
	accent=GPUParticles3D.new()
	accent.name="KenneySparkAccent"
	accent.emitting=false
	accent.amount=24
	accent.one_shot=true
	accent.explosiveness=.77
	accent.lifetime=.9
	accent.draw_pass_1=quad
	accent.process_material=impulse
	accent.position=Vector3(0,.42,.18)
	accent.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(accent)

func cast() -> void:
	power_on=true
	cast_age=0.0
	if accent != null: accent.restart()

func _process(dt: float) -> void:
	if not is_instance_valid(actor):return
	time+=dt; cast_age+=dt
	level=lerpf(level,1.0 if power_on else 0.0,1.0-exp(-dt*7.2))
	visible=level>.003
	if not visible:return
	global_position=(get_parent() as Node3D).global_position;rotation=Vector3.ZERO
	var wave:=smoothstep(.31,.98,cast_age)*(1.-smoothstep(1.48,2.62,cast_age))
	var gather:=smoothstep(0.,.39,cast_age)*(1.-smoothstep(.77,1.59,cast_age))
	sigil.set_shader_parameter("charge",level*(.65+.35*wave))
	sigil.set_shader_parameter("surge",wave)
	sigil.set_shader_parameter("age",cast_age if cast_age<3.0 else time)
	motes.set_shader_parameter("power",level*(.69+.31*wave))
	motes.set_shader_parameter("age",time);motes.set_shader_parameter("surge",wave)
	spark.light_energy=level*(.15+.72*wave)
	for i in hands.size():
		if hand_ids[i]>=0:
			hands[i].global_position=sk.global_transform*sk.get_bone_global_pose(hand_ids[i]).origin
		hands[i].light_energy=level*(.032+gather*.42+wave*.21)

static func add_cast(player: AnimationPlayer, skeleton: Skeleton3D) -> void:
	var lib:=player.get_animation_library("")
	if not lib.has_animation("Idle_Vestido"):return
	var idle:=lib.get_animation("Idle_Vestido")
	var a:=idle.duplicate() as Animation
	a.length=2.75; a.loop_mode=Animation.LOOP_NONE
	for ti in a.get_track_count():
		var path:=a.track_get_path(ti)
		var bn:=str(path).get_slice(":",1)
		var ty:=a.track_get_type(ti)
		if a.track_get_key_count(ti)==0:continue
		if ty!=Animation.TYPE_ROTATION_3D and ty!=Animation.TYPE_POSITION_3D and ty!=Animation.TYPE_SCALE_3D:continue
		var base=a.track_get_key_value(ti,0)
		var bi:=skeleton.find_bone(bn)
		while a.track_get_key_count(ti)>0:a.track_remove_key(ti,0)
		if ty!=Animation.TYPE_ROTATION_3D or bi<0:
			a.track_insert_key(ti,0.,base);a.track_insert_key(ti,2.75,base);continue
		var rest:=skeleton.get_bone_rest(bi).basis
		var sign_lr:float=1.0 if bn.ends_with(".L") else -1.0
		var cast_q:Quaternion=base
		if bn.begins_with("UpperArm"):
			var parent_b:=skeleton.get_bone_parent(bi)
			var p_basis:=skeleton.get_bone_global_rest(parent_b).basis
			var target:Vector3=p_basis.inverse()*Vector3(sign_lr*.66,-.48,.57).normalized()
			cast_q=Quaternion(rest.y.normalized(),target.normalized())*rest.get_rotation_quaternion()
		elif bn.begins_with("Forearm"):
			var arm:=skeleton.get_bone_parent(bi)
			var parent_b:=skeleton.get_bone_parent(arm)
			var p_basis:=skeleton.get_bone_global_rest(parent_b).basis
			var ur:=skeleton.get_bone_rest(arm).basis
			var target:Vector3=p_basis.inverse()*Vector3(sign_lr*.66,-.48,.57).normalized()
			var arm_pose:=p_basis*Basis(Quaternion(ur.y.normalized(),target.normalized())*ur.get_rotation_quaternion())
			var toward:=arm_pose.inverse()*Vector3(-sign_lr*.25,.83,.50).normalized()
			cast_q=Quaternion(rest.y.normalized(),toward.normalized())*rest.get_rotation_quaternion()
		elif bn.begins_with("Hand"):
			cast_q=(base as Quaternion)*Quaternion(Vector3(0,1,0),sign_lr*.52)
		elif bn=="Chest" or bn=="Neck":
			cast_q=(base as Quaternion)*Quaternion(Vector3(1,0,0),-.075 if bn=="Chest" else .082)
		for p in [[0.,0.],[.28,.21],[.70,.96],[1.12,1.],[1.49,.89],[1.90,.44],[2.43,.05],[2.75,0.]]:
			a.track_insert_key(ti,p[0],(base as Quaternion).slerp(cast_q,p[1]))
	lib.add_animation("Poder_Naturaleza",a)
