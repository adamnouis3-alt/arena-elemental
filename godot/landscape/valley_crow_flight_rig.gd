extends Node3D
## Corvid wing rig. A single skinned PBR mesh makes both wings and articulated flight feathers.
const SHOULDER := Vector3(.048,.241,-.016)
const WRIST := Vector3(.196,.235,.026)
const WING_SPAN := .914
const PRIMARY_COUNT := 9
const SECONDARY_COUNT := 7
const SHAFT := Color("#34313b")
const BASE := Color("#2a2931")
const DARK := Color("#201f26")
const EDGE := Color("#37323e")
var rig: Skeleton3D
var wings: MeshInstance3D
var left_index := 0
var right_index := 2
var feet: Skeleton3D
var foot_ids := PackedInt32Array()
static var wings_mesh: ArrayMesh
static var wings_mat: StandardMaterial3D
static var _feet_meshes: Dictionary = {}

func install(bird:Node3D, draw_end:float, margin:float) -> void:
	name="CornejaRigDeVuelo"
	rig=Skeleton3D.new()
	add_child(rig)
	for side in [-1.,1.]:
		var suffix:="I" if side<0. else "D"
		var pos:=Vector3(SHOULDER.x*side,SHOULDER.y,SHOULDER.z)
		var wrist:=Vector3(WRIST.x*side,WRIST.y,WRIST.z)
		var parent:=rig.get_bone_count()
		rig.add_bone("Hombro"+suffix)
		rig.set_bone_rest(parent,Transform3D(Basis.IDENTITY,pos))
		rig.add_bone("Carpo"+suffix)
		rig.set_bone_parent(parent+1,parent)
		rig.set_bone_rest(parent+1,Transform3D(Basis.IDENTITY,wrist-pos))
	rig.reset_bone_poses()
	if wings_mesh==null: wings_mesh=make_wings()
	wings=MeshInstance3D.new()
	wings.name="RemigesDeCorneja"
	wings.mesh=wings_mesh
	wings.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wings.visibility_range_end=draw_end
	wings.visibility_range_end_margin=margin
	wings.set_meta("no_toon",true)
	rig.add_child(wings)
	wings.skeleton=wings.get_path_to(rig)
	wings.skin=rig.create_skin_from_rest_transforms()
	feet=bird.find_child("Skeleton3D",true,false) as Skeleton3D
	if feet!=null: install_foot_pose(bird)
	hide()

func pose(spread:float, flap:float, bank:float, extension:float, phase:float, tuck:float) -> void:
	visible=spread>.035
	for i in 2:
		var side:=-1. if i==0 else 1.
		var a:=i*2
		var up:=flap*spread*.89 + .08*spread - side*bank*.14
		var sweep:=lerpf(1.37,.06,spread)+.11*maxf(0.,-flap)*spread
		var feather_lag:=sin(phase-.54)-sin(phase)
		var pinch:=lerpf(1.14,.08,spread)+maxf(0.,flap)*.17*spread
		rig.set_bone_pose_rotation(a,Basis.from_euler(Vector3(.10*spread*extension,-side*sweep,side*up)).get_rotation_quaternion())
		rig.set_bone_pose_rotation(a+1,Basis.from_euler(Vector3(-.14*spread*extension,-side*pinch,side*feather_lag*.35*spread)).get_rotation_quaternion())
	for k in foot_ids.size():
		var toe:=Basis(Vector3.RIGHT,-1.03*tuck)
		feet.set_bone_pose_rotation(foot_ids[k],toe.get_rotation_quaternion())

func span() -> float:
	var a:=rig.get_bone_global_pose(1) * Vector3(-.235,.008,.155)
	var b:=rig.get_bone_global_pose(3) * Vector3(.235,.008,.155)
	return a.distance_to(b)

func install_foot_pose(bird:Node3D)->void:
	var body:MeshInstance3D
	for child in bird.find_children("*","MeshInstance3D",true,false):
		if child.skin!=null:
			body=child
			break
	if body==null or not body.mesh is ArrayMesh: return
	var original:=body.mesh as ArrayMesh
	var posed:Skin=body.skin.duplicate() as Skin
	var first_bind:=posed.get_bind_count()
	var parent:=feet.find_bone("Percha")
	if parent<0: return
	for side in [-1.,1.]:
		var bone:=feet.get_bone_count()
		var label:="TarsoI" if side<0. else "TarsoD"
		feet.add_bone(label)
		feet.set_bone_parent(bone,parent)
		feet.set_bone_rest(bone,Transform3D(Basis.IDENTITY,Vector3(side*.030,.097,-.037)))
		feet.reset_bone_pose(bone)
		posed.add_named_bind(label,feet.get_bone_global_rest(bone).affine_inverse())
		foot_ids.append(bone)
	if not _feet_meshes.has(original):
		var updated:=ArrayMesh.new()
		for s in original.get_surface_count():
			var a:=original.surface_get_arrays(s)
			var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var bones:PackedInt32Array=a[Mesh.ARRAY_BONES]
			var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
			if bones.size()==vertices.size()*4:
				for i in vertices.size():
					var at:=vertices[i]
					if at.y>=.115 or absf(at.x)>.070 or at.z>.045: continue
					var influence:float=(1.-smoothstep(.056,.116,at.y))*smoothstep(.006,.019,absf(at.x))
					if influence<=.00001: continue
					var offset:=i*4
					# The original foot is on Percha. Keep its residual at the top of the shin.
					bones[offset+1]=first_bind+int(at.x>0.)
					weights[offset]=1.-influence
					weights[offset+1]=influence
					weights[offset+2]=0.
					weights[offset+3]=0.
			a[Mesh.ARRAY_BONES]=bones
			a[Mesh.ARRAY_WEIGHTS]=weights
			var lods:Dictionary={}
			var read:=RenderingServer.mesh_get_surface(original.get_rid(),s)
			for lod:Dictionary in read.get("lods",[]):
				var data:PackedByteArray=lod.index_data
				var ids:=PackedInt32Array()
				var short:=vertices.size()<=65536
				ids.resize(data.size()/(2 if short else 4))
				for i in ids.size(): ids[i]=data.decode_u16(i*2) if short else data.decode_u32(i*4)
				lods[float(lod.edge_length)]=ids
			updated.add_surface_from_arrays(original.surface_get_primitive_type(s),a,[],lods)
			updated.surface_set_material(s,original.surface_get_material(s))
		updated.custom_aabb=original.get_aabb().grow(.035)
		_feet_meshes[original]=updated
	body.skin=posed
	body.mesh=_feet_meshes[original]

static func make_wings()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if wings_mat==null:
		wings_mat=StandardMaterial3D.new()
		wings_mat.resource_name="Corneja · remiges y cobertoras"
		wings_mat.vertex_color_use_as_albedo=true
		wings_mat.vertex_color_is_srgb=true
		wings_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		wings_mat.roughness=.91
		wings_mat.metallic_specular=.22
	st.set_material(wings_mat)
	for i in 2:
		var s:=-1. if i==0 else 1.
		var bone:=i*2
		var leading:=PackedVector3Array([Vector3(.040,.244,-.034),Vector3(.105,.257,-.058),Vector3(.204,.238,-.028),
			Vector3(.293,.228,.024),Vector3(.342,.217,.078)])
		var trailing:=PackedVector3Array([Vector3(.039,.234,.078),Vector3(.105,.226,.139),Vector3(.192,.212,.159),
			Vector3(.270,.207,.140),Vector3(.309,.210,.145)])
		for j in range(leading.size()-1):
			face(st,s,bone,leading[j],trailing[j],leading[j+1],BASE,DARK,BASE)
			face(st,s,bone,trailing[j],trailing[j+1],leading[j+1],DARK,BASE,BASE)
		for j in SECONDARY_COUNT:
			var u:=float(j)/(SECONDARY_COUNT-1)
			var root:=Vector3(lerpf(.061,.201,u),lerpf(.239,.228,u),lerpf(.051,.051,u))
			var tip:=Vector3(root.x+.039+u*.026,root.y-.034,.179+.047*sin(u*PI*.72))
			feather(st,s,bone,root,tip,.017+u*.004,lerpf(.58,.68,u),BASE.lerp(DARK,u*.23),false)
		for j in range(PRIMARY_COUNT-1,-1,-1):
			var u:=float(j)/(PRIMARY_COUNT-1)
			var root:=Vector3(lerpf(.217,.323,u),lerpf(.230,.211,u),lerpf(.057,.104,u))
			var tip:=Vector3(.309+.151*sin((.23+.72*u)*PI*.56),.193-.021*u,lerpf(.291,.177,u))
			feather(st,s,bone,root,tip,lerpf(.021,.013,u),lerpf(.65,.70,u),BASE.lerp(DARK,u*.41),true)
		for row in 2:
			for j in 8:
				var u:=float(j)/7.
				var root:=Vector3(.065+.220*u,.256-.024*u-row*.008,-.020+.057*u+row*.046)
				var tip:=root+Vector3(.047+u*.006,-.013,.064+row*.009)
				feather(st,s,bone,root,tip,.012+row*.002,.54,BASE.lerp(EDGE,.1+.32*sin(u*2.7+row)),false)
	var mesh:=st.commit()
	mesh.custom_aabb=AABB(Vector3(-.57,-.28,-.16),Vector3(1.14,.97,.74))
	return mesh

static func feather(st:SurfaceTool,s:float,bone:int,a:Vector3,d:Vector3,w:float,full:float,tone:Color,shaft:bool)->void:
	var along:=d-a
	var side:=Vector3(-along.z,0.,along.x).normalized()*w
	var p:=a.lerp(d,.28)+Vector3.UP*.009
	var q:=a.lerp(d,full)+Vector3.UP*.008
	var r:=a.lerp(d,.85)+Vector3.UP*.003
	var upper:=tone.lerp(EDGE,.26)
	var lower:=tone.lerp(DARK,.31)
	var rim:=tone.lightened(.042)
	face(st,s,bone,a,p+side*.68,p,lower,rim,upper)
	face(st,s,bone,a,p,p-side*.86,lower,upper,lower)
	face(st,s,bone,p,p+side*.68,q+side*.92,upper,rim,rim)
	face(st,s,bone,p,q+side*.92,q,upper,rim,upper)
	face(st,s,bone,p,p-side*.86,q-side,upper,lower,lower)
	face(st,s,bone,p,q-side,q,upper,lower,upper)
	face(st,s,bone,q,q+side*.92,r+side*.52,upper,rim,rim)
	face(st,s,bone,q,r+side*.52,r,upper,rim,upper)
	face(st,s,bone,q,q-side,r-side*.61,upper,lower,lower)
	face(st,s,bone,q,r-side*.61,r,upper,lower,upper)
	face(st,s,bone,r,r+side*.52,d,upper,rim,rim)
	face(st,s,bone,r,d,r-side*.61,upper,rim,lower)
	if shaft:
		var lift:=Vector3.UP*.0019
		face(st,s,bone,a+lift,p+side*.044+lift,q+lift,lower,SHAFT,upper)
		face(st,s,bone,p-side*.036+lift,q+side*.037+lift,d+lift,upper,SHAFT,rim)

static func face(st:SurfaceTool,s:float,bone:int,a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color)->void:
	var n:=(c-a).cross(b-a).normalized()
	if n.y<0.: n=-n
	n.x*=s
	for pair:Array in [[a,ca],[b,cb],[c,cc]]:
		var v:Vector3=pair[0]
		var child:=smoothstep(.148,.285,v.x)
		st.set_bones(PackedInt32Array([bone,bone+1,0,0]))
		st.set_weights(PackedFloat32Array([1.-child,child,0.,0.]))
		st.set_normal(n)
		st.set_color(pair[1])
		st.add_vertex(Vector3(v.x*s,v.y,v.z))
