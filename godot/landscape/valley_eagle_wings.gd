extends RefCounted
## A golden eagle's seven-bone, skinned broad wing rig. +Z points toward the bill.
## The existing sculpt supplies the body, tail and feet; only open flight feathers are authored here.

const ELBOW := .43
const WRIST := .77
const ROOT_X := .14
const SPAN := 2.24
const BROWN := Color("#291c18")
const COVERT := Color("#533b30")
const PALE := Color("#8b684e")
const RUST := Color("#422b22")

static func build(root:Node3D) -> Skeleton3D:
	var sk:=Skeleton3D.new()
	sk.name="EagleWingSkeleton"
	root.add_child(sk)
	_bone(sk,"thorax",-1,Vector3.ZERO)
	for side:int in [1,-1]:
		var tag:="R" if side==1 else "L"
		var j:=sk.get_bone_count()
		_bone(sk,"shoulder_"+tag,0,Vector3(ROOT_X*side,.026,.13))
		_bone(sk,"elbow_"+tag,j,Vector3((ELBOW-ROOT_X)*side,.0,-.055))
		_bone(sk,"wrist_"+tag,j+1,Vector3((WRIST-ELBOW)*side,.0,-.049))
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side:int in [1,-1]:
		var start:=1 if side==1 else 4
		_membrane(st,side,start)
		# Swept, separated outer primaries. Secondaries overlap toward the chest.
		for i in 11:
			var u:=float(i)/10.
			var a:=Vector3(lerpf(.18,.81,u),.008,lerpf(-.015,-.055,u)-.047*sin(PI*u))
			var b:=Vector3(lerpf(.19,1.04,u),-.007,lerpf(-.38,-.465,u)-.018*sin(PI*u))
			_feather(st,side,start,a,b,lerpf(.126,.108,u),i,BROWN.lerp(RUST,.34))
		for i in 8:
			var u:=float(i)/7.
			var a:=Vector3(lerpf(.55,.88,u),.014,lerpf(.035,-.028,u))
			var b:=Vector3(lerpf(.84,1.12,u),-.025,lerpf(-.508,-.115,u)-.023*sin(PI*u))
			_feather(st,side,start,a,b,lerpf(.102,.063,u),17+i,BROWN)
		for row in 2:
			for i in 12:
				var u:=float(i)/11.
				var a:=Vector3(lerpf(.16,.88,u),.047-row*.012,lerpf(.155,.012,u)-row*.096)
				var b:=Vector3(lerpf(.21,1.00,u),.018-row*.008,lerpf(.02,-.16,u)-row*.12)
				_feather(st,side,start,a,b,lerpf(.096,.055,u),30+row*12+i,COVERT.lerp(RUST,row*.38))
	st.generate_normals()
	st.index()
	var material:=StandardMaterial3D.new()
	material.resource_name="Águila real · plumas de vuelo"
	material.vertex_color_use_as_albedo=true
	material.vertex_color_is_srgb=true
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	material.roughness=.91
	st.set_material(material)
	var m:=MeshInstance3D.new()
	m.name="GoldenEagleFlightFeathers"
	m.mesh=st.commit()
	m.skin=sk.create_skin_from_rest_transforms()
	m.skeleton=NodePath("..")
	m.custom_aabb=AABB(Vector3(-1.6,-1.7,-1.15),Vector3(3.2,3.3,2.4))
	m.visibility_range_end=215.
	m.visibility_range_end_margin=14.
	m.set_meta("no_toon",true)
	sk.add_child(m)
	return sk

static func pose(sk:Skeleton3D, t:float, spread:float, effort:float, brake:float) -> void:
	var cycle:=t*TAU*1.88
	var beat:=sin(cycle)
	for side:int in [1,-1]:
		var p:=1 if side==1 else 4
		# Medium upstroke, powerful downstroke, plus wrist lag and elbow feather pitch.
		var shoulder_z:=(.115+effort*beat*.79)*side
		var elbow_z:=effort*sin(cycle-.58)*.27*side
		var wrist_z:=(.045+effort*sin(cycle-1.11)*.31)*side
		var folding:=(1.-spread)
		sk.set_bone_pose_rotation(p,Quaternion.from_euler(Vector3(brake*.28,side*(folding*.80+.06),shoulder_z*spread)))
		sk.set_bone_pose_rotation(p+1,Quaternion.from_euler(Vector3(-.06*effort,side*(folding*.59+brake*.15),elbow_z*spread)))
		sk.set_bone_pose_rotation(p+2,Quaternion.from_euler(Vector3(-.13*effort,side*(folding*.40+brake*.13),wrist_z*spread)))

static func _bone(s:Skeleton3D,n:String,p:int,o:Vector3)->void:
	var i:=s.get_bone_count()
	s.add_bone(n)
	s.set_bone_parent(i,p)
	s.set_bone_rest(i,Transform3D(Basis.IDENTITY,o))
	s.set_bone_pose_position(i,o)

static func _membrane(st:SurfaceTool,side:int,base:int)->void:
	var leading:=[Vector3(.09,.008,.15),Vector3(.34,.048,.193),Vector3(.63,.04,.147),Vector3(.88,.02,.061),Vector3(1.034,.003,-.06)]
	var trailing:=[Vector3(.10,.005,-.19),Vector3(.34,.009,-.224),Vector3(.63,.004,-.242),Vector3(.89,.0,-.215),Vector3(1.047,-.013,-.106)]
	for j in 4:
		var col:=RUST.lerp(COVERT,.35+float(j)*.09)
		_tri(st,side,base,leading[j],trailing[j],leading[j+1],col,col.darkened(.13),col)
		_tri(st,side,base,leading[j+1],trailing[j],trailing[j+1],col,col.darkened(.13),col.darkened(.13))

static func _feather(st:SurfaceTool,side:int,base:int,a:Vector3,b:Vector3,width:float,index:int,c:Color)->void:
	var long:=b-a
	var across:=Vector3(long.z,0.,-long.x).normalized()
	var color:=c.lerp(PALE,.08*(.5+.5*sin(index*3.41))).darkened(.13*(.5+.5*cos(index*5.27)))
	var previous:=PackedVector3Array()
	var colors:=PackedColorArray()
	for step in range(7):
		var u:=float(step)/6.
		var shape:=maxf(.045,pow(sin(PI*u),.55))*(1.13-.27*u)
		var center:=a.lerp(b,u)+Vector3.UP*(.023*sin(PI*u)-.007*u*u)
		var row:=PackedVector3Array()
		var tint:=PackedColorArray()
		for chord in 5:
			var v:=float(chord)/4.*2.-1.
			row.append(center+across*(v*width*.5*shape)+Vector3.UP*(.009*shape*(1.-v*v)+.004*v))
			var band:=smoothstep(.25,.79,sin(u*TAU*3.5+float(index)*.38))
			var shaft:=.16 if chord==2 else 0.
			tint.append(color.lightened(shaft*.19+band*.054).darkened(.28*pow(absf(v),2.)+.13*u))
		if step>0:
			for j in 4:
				_tri(st,side,base,previous[j],row[j],previous[j+1],colors[j],tint[j],colors[j+1])
				_tri(st,side,base,previous[j+1],row[j],row[j+1],colors[j+1],tint[j],tint[j+1])
		previous=row
		colors=tint

static func _tri(st:SurfaceTool,side:int,base:int,a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color)->void:
	_vertex(st,side,base,a,ca)
	if side==1:
		_vertex(st,side,base,b,cb)
		_vertex(st,side,base,c,cc)
	else:
		_vertex(st,side,base,c,cc)
		_vertex(st,side,base,b,cb)

static func _vertex(st:SurfaceTool,side:int,base:int,p:Vector3,c:Color)->void:
	var j:=base
	var w:=smoothstep(ELBOW-.10,ELBOW+.10,p.x)
	if p.x>WRIST-.10:
		j+=1
		w=smoothstep(WRIST-.10,WRIST+.11,p.x)
	st.set_bones(PackedInt32Array([j,j+1,0,0]))
	st.set_weights(PackedFloat32Array([1.-w,w,0.,0.]))
	st.set_color(c)
	st.add_vertex(Vector3(p.x*side,p.y,p.z))
