extends RefCounted
## Frente irregular de estratos. El umbral es jugable; no se añade construcción al exterior.
const Land := preload("res://landscape/valley_data.gd")
const Dg := preload("res://scripts/world/dungeons.gd")
const Rocks := preload("res://landscape/scree_mesh.gd")
const INTERIOR := [
	Vector2(-1.69,-.34),Vector2(-1.75,.65),Vector2(-1.64,1.56),Vector2(-1.17,2.38),
	Vector2(-.61,2.85),Vector2(.16,2.98),Vector2(.93,2.81),Vector2(1.40,2.29),
	Vector2(1.70,1.40),Vector2(1.60,.53),Vector2(1.61,-.37),
]
const OUTER := [
	Vector2(-4.3,-.54),Vector2(-3.55,.47),Vector2(-3.12,1.62),Vector2(-3.07,2.63),
	Vector2(-2.39,3.54),Vector2(-.85,4.15),Vector2(.70,4.03),Vector2(2.02,3.30),
	Vector2(2.95,2.67),Vector2(3.64,1.13),Vector2(4.05,-.56),
]

static func build(D: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name="BocaDeLaMinaDelPinar"
	root.position=Vector3(float(D.ex),float(D.ey),float(D.ez))
	root.rotation.y=float(D.rot)
	var f:=Dg.front(D)
	var r:=Vector2(f.y,-f.x)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var ribs: Array[PackedVector3Array] = []
	for row in range(4):
		var rib := PackedVector3Array()
		for j in range(INTERIOR.size()):
			var a:Vector2=INTERIOR[j]
			var b:Vector2=OUTER[j]
			var v:=a.lerp(b,[0.,.39,1.,1.][row])
			var z:float=[.17,.54,-.58,-3.3][row]
			var wav:=sin(float(j)*1.76+row*.43)
			z += wav*.23 if row>0 else wav*.12
			var xz:=Vector2(float(D.ex),float(D.ez))+r*v.x+f*z
			var gy:=Land.ground(xz.x,xz.y)-float(D.ey)
			var y:=v.y
			if j==0 or j==INTERIOR.size()-1: y=minf(y,gy-.15)
			elif row==3: y=maxf(gy-.10,y*.81)
			rib.append(Vector3(v.x+wav*.09,y,z))
		ribs.append(rib)
	var look:=make_stone()
	for row in range(3):
		for j in range(INTERIOR.size()-1):
			var a:=ribs[row][j]
			var b:=ribs[row+1][j]
			var c:=ribs[row][j+1]
			var e:=ribs[row+1][j+1]
			emit(st,a,b,c,row,j)
			emit(st,b,e,c,row,j+9)
	st.generate_normals()
	part(root,st.commit(),look,"EstratosDeLaBoca")
	add_outcrop(root,D,look)
	var throat:=SurfaceTool.new()
	throat.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center:=Vector3(0.,1.30,-.10)
	for j in range(INTERIOR.size()):
		var a:=ribs[0][j]
		var b:=ribs[0][(j+1)%INTERIOR.size()]
		# La cara interior coincide con la boca; no ocupa el suelo fuera del umbral.
		for v in [center,a-Vector3.FORWARD*.026,b-Vector3.FORWARD*.026]: throat.add_vertex(v)
	throat.generate_normals()
	var dark:=StandardMaterial3D.new()
	dark.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.cull_mode=BaseMaterial3D.CULL_DISABLED
	dark.albedo_color=Color("#101311")
	var mouth:=part(root,throat.commit(),dark,"GargantaEnSombra")
	mouth.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root

# El arco queda entre bloques asentados en la ladera y no como un objeto aislado.
static func add_outcrop(root: Node3D,D: Dictionary,material: Material) -> void:
	var f:=Dg.front(D)
	var right:=Vector2(f.y,-f.x)
	var mouth:=Vector2(float(D.ex),float(D.ez))
	var origin:=Vector3(float(D.ex),float(D.ey),float(D.ez))
	var rng:=RandomNumberGenerator.new()
	rng.seed=451871
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sample:=func(p:Vector2,_channel:int=0) -> float: return Land.ground(p.x,p.y)
	# Espalda y flancos, fuera del acceso y del retorno de la escalera.
	for row in [
		[-3.4,-1.15,3.8,2.4,3.0],[-4.7,-2.5,4.4,2.2,3.5],
		[3.5,-1.58,4.0,2.2,3.2],[4.4,-3.15,3.6,2.3,4.2],
		[-1.60,-4.0,5.1,3.3,4.5],[1.68,-4.5,4.4,3.2,5.1],
		[.34,-5.7,4.9,2.46,4.3],[-5.7,-.90,2.9,1.3,2.9],
	]:
		var at:=mouth+right*float(row[0])+f*float(row[1])
		var scale_m:=Vector3(row[2],row[3],row[4])
		var rim:=Rocks.outline(rng,at,scale_m,right.angle()+rng.randf_range(-.71,.69),0,false)
		Rocks.write(st,origin,at,rim,scale_m.y,0,false,sample,rng)
	for j in range(82):
		var side := -1. if j%2==0 else 1.
		var at:=mouth+right*side*rng.randf_range(3.07,6.1)+f*rng.randf_range(-2.8,1.55)
		var size_m:=rng.randf_range(.15,.83)
		var s:=Vector3(size_m,size_m*.43,size_m*rng.randf_range(.71,1.24))
		var rim:=Rocks.outline(rng,at,s,rng.randf()*TAU,2,j%3==0)
		Rocks.write(st,origin,at,rim,s.y,2,j%3==0,sample,rng)
	var geo:=part(root,st.commit(),material,"AfloramientoEncajado")
	geo.rotation.y=-float(D.rot)

static func emit(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,row: int,j: int) -> void:
	st.set_smooth_group(-1)
	var s:=.60+.25*sin(float(j)*2.12+float(row)*.6)
	for v in [a,b,c]:
		st.set_color(Color(s,.10 if row==0 else .19,.47+.24*sin(j*1.1),.18))
		st.add_vertex(v)

static func make_stone() -> Material:
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://landscape/scree_stone.gdshader")
	mat.set_shader_parameter("cliff_color",preload("res://landscape/assets/cliff.jpg"))
	mat.set_shader_parameter("gravel_color",preload("res://landscape/assets/ground/bank-color.jpg"))
	return mat

static func part(root: Node3D,mesh: Mesh,material: Material,label: String) -> MeshInstance3D:
	var m:=MeshInstance3D.new()
	m.name=label
	m.mesh=mesh
	m.material_override=material
	m.set_meta("no_toon",true)
	root.add_child(m)
	return m
