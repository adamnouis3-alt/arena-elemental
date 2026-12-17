extends RefCounted
## Acabado del suelo visible y grava encajada en sus triángulos.
const Plan:=preload("res://landscape/bear_cave_plan.gd")
const Rock:=preload("res://landscape/scree_mesh.gd")
const SHADER:=preload("res://landscape/bear_cave_floor_finish.gdshader")
const GRAVEL_NAME:=&"GravaCalizaDelSuelo"
const EXTRA_TRIANGLE_LIMIT:=15000
const SLAB_LEVELS:=[0.,.32,.43,.52,.81,1.]
const SLAB_WIDTHS:=[1.,1.,.98,1.,.91,.58]
const SLAB_SILT:=[1.,.56,.38,.32,.12,.08]
const TEXTURES:={
	"cliff_tex":preload("res://landscape/assets/cliff.jpg"),
	"grit_tex":preload("res://landscape/assets/ground/bank-color.jpg"),
	"soil_tex":preload("res://landscape/assets/forest_ground_04_albedo.jpg"),
	"soil_normal":preload("res://landscape/assets/forest_ground_04_normal.jpg"),
	"grit_normal":preload("res://landscape/assets/ground/bank-normal.jpg"),
}

static func install(root:Node3D) -> void:
	var floor_part:=root.get_node_or_null("SueloNatural") as MeshInstance3D
	if floor_part==null or floor_part.mesh==null or root.has_node(NodePath(GRAVEL_NAME)): return
	var material:=ShaderMaterial.new()
	material.shader=SHADER
	for parameter: String in TEXTURES:
		material.set_shader_parameter(parameter, _mipped(TEXTURES[parameter], parameter.ends_with("_normal")))
	material.set_shader_parameter("floor_to_cave",floor_part.transform)
	floor_part.material_override=material
	floor_part.set_meta("no_toon",true)

	var faces:=floor_part.mesh.get_faces()
	for i in faces.size(): faces[i]=floor_part.transform*faces[i]
	var cells:=_index_floor(faces)
	var mesh:=_scatter(faces,cells)
	if mesh==null: return
	var gravel:=MeshInstance3D.new()
	gravel.name=GRAVEL_NAME
	gravel.mesh=mesh
	gravel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var limestone:=material.duplicate() as ShaderMaterial
	limestone.set_shader_parameter("gravel",true)
	limestone.set_shader_parameter("floor_to_cave",Transform3D.IDENTITY)
	gravel.material_override=limestone
	gravel.set_meta("no_toon",true)
	root.add_child(gravel)

static func _mipped(texture:Texture2D,normal_map:bool) -> Texture2D:
	var image:=texture.get_image()
	if image==null or image.is_empty() or image.has_mipmaps(): return texture
	# Copias en memoria para filtrar el grano a ras del suelo, sin cambiar las importaciones.
	image.resize(512,512,Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps(normal_map)
	return ImageTexture.create_from_image(image)

static func _index_floor(faces:PackedVector3Array) -> Dictionary:
	var cells: Dictionary[Vector2i, Array]={}
	for i in range(0,faces.size(),3):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		for z in range(floori(minf(a.z,minf(b.z,c.z))),floori(maxf(a.z,maxf(b.z,c.z)))+1):
			for x in range(floori(minf(a.x,minf(b.x,c.x))),floori(maxf(a.x,maxf(b.x,c.x)))+1):
				var cell:=Vector2i(x,z)
				if not cells.has(cell): cells[cell]=[]
				cells[cell].append(i)
	return cells

static func _support(faces:PackedVector3Array,cells:Dictionary,p:Vector2) -> float:
	var top:=-INF
	for i:int in cells.get(Vector2i(floori(p.x),floori(p.y)),[]):
		var a:=faces[i]
		var b:=faces[i+1]-a
		var c:=faces[i+2]-a
		var offset:=p-Vector2(a.x,a.z)
		var ab:=Vector2(b.x,b.z)
		var ac:=Vector2(c.x,c.z)
		var area:=ab.cross(ac)
		if absf(area)<.000001: continue
		var u:=offset.cross(ac)/area
		var v:=ab.cross(offset)/area
		if u>=-.00001 and v>=-.00001 and u+v<=1.00001:
			top=maxf(top,a.y+u*b.y+v*c.y)
	return top

static func _scatter(faces:PackedVector3Array,cells:Dictionary) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng:=RandomNumberGenerator.new()
	rng.seed=420571
	# Ondas de derrubios al pie de ambas paredes, con huecos entre acumulaciones.
	for side:float in [-1.,1.]:
		var depth:=rng.randf_range(.8,1.8)
		while depth<Plan.DEPTH-2.1:
			var band:=rng.randf_range(.73,.94)
			var span:=rng.randf_range(.38,1.2)
			for j in rng.randi_range(12,24):
				var s:=clampf(depth+rng.randfn(0.,span),.45,Plan.DEPTH-1.8)
				var width:=Plan.section(s,2)
				var across:=clampf(width*band+rng.randfn(0.,.28),maxf(width*.55,1.25),width*.96)
				var point:=Vector2(Plan.section(s,1)+side*across,-s)
				var size:=lerpf(.025,.28,pow(rng.randf(),2.9))
				_chip(st,faces,cells,point,size,rng)
			depth+=rng.randf_range(1.7,4.25)
	# En la senda solo quedan motas de grava de pocos centímetros.
	for j in 185:
		var s:=rng.randf_range(.25,Plan.DEPTH-2.4)
		var x:=Plan.section(s,1)+rng.randf_range(-.76,.76)*Plan.section(s,2)
		_chip(st,faces,cells,Vector2(x,-s),rng.randf_range(.018,.059),rng)
	# Derrumbe estratificado de la cámara: lenguas de lajas, no guijarros espaciados
	# al azar. Las piezas grandes quedan fuera del corredor que usa el combate.
	var extra_left:=EXTRA_TRIANGLE_LIMIT
	for fan:Vector4 in [Vector4(32.4,-1.,.72,1.8),Vector4(36.8,-1.,.63,2.1),
			Vector4(40.9,1.,.77,2.8),Vector4(44.2,-1.,.75,2.4),Vector4(50.4,1.,.80,2.3)]:
		for j in 59:
			var along:=clampf(rng.randfn(0.,.86),-1.6,1.65)
			var s:=clampf(fan.x+along*fan.w,29.,Plan.DEPTH-2.0)
			var width:=Plan.section(s,2)
			var cross:=clampf(fan.z+rng.randfn(0.,.079)+along*.07,.52,.954)
			var where:=Vector2(Plan.section(s,1)+fan.y*cross*width,-s)
			var size:=lerpf(.035,.48,pow(rng.randf(),2.3))
			if j%14==0: size=rng.randf_range(.27,.53)
			var bedding_angle:=atan2(-fan.w,fan.y*width*.07)
			extra_left-=_chip(st,faces,cells,where,size,rng,Vector2(.23,.39),bedding_angle,extra_left)
	# Los fragmentos centrales no sobresalen lo bastante para leerse como obstáculos.
	for j in 160:
		var s:=rng.randf_range(31.3,51.2)
		var where:=Vector2(Plan.section(s,1)+clampf(rng.randfn(0.,.24),-.49,.49)*Plan.section(s,2),-s)
		_chip(st,faces,cells,where,rng.randf_range(.019,.059),rng,Vector2(.18,.42))
	return st.commit()

static func _chip(st:SurfaceTool,faces:PackedVector3Array,cells:Dictionary,point:Vector2,size:float,
		rng:RandomNumberGenerator,profile:Vector2=Vector2(.25,.50),bedding_angle:float=0.,extra_left:int=0) -> int:
	var height:=size*rng.randf_range(profile.x,profile.y)
	var shape:=Vector3(size,height,size*rng.randf_range(.58,1.13))
	var angle:=rng.randf()*TAU
	var rim:=Rock.outline(rng,point,shape,angle,2,rng.randf()<.33)
	var cap_center:=point+(rim[0]-point)*rng.randf_range(.05,.38)
	var center_y:=_support(faces,cells,cap_center)
	if not is_finite(center_y): return 0
	var bottom:=PackedVector3Array()
	var shoulder:=PackedVector3Array()
	var cap:=PackedVector3Array()
	for p:Vector2 in rim:
		var inner:=cap_center.lerp(p,rng.randf_range(.51,.78))
		var y:=_support(faces,cells,p)
		var inner_y:=_support(faces,cells,inner)
		if not is_finite(y) or not is_finite(inner_y): return 0
		bottom.append(Vector3(p.x,y-maxf(.003,height*.36),p.y))
		shoulder.append(Vector3(p.x,y+height*rng.randf_range(.10,.44),p.y))
		cap.append(Vector3(inner.x,inner_y+height*rng.randf_range(.66,1.0),inner.y))
	var crown:=Vector3(cap_center.x,center_y+height,cap_center.y)
	var tone:=Color(.78,.70,.57).lerp(Color(.50,.515,.49),rng.randf())*rng.randf_range(.67,1.05)
	tone.a=0.
	# Dos puntos por canto de la laja, dos triángulos por pareja de anillos y una tapa.
	var extra:=rim.size()*(2*(2*(SLAB_LEVELS.size()-1)+1)-5)
	if size>=.235 and extra<=extra_left:
		# La talla no consume el estado que coloca el resto de los fragmentos.
		var carving:=RandomNumberGenerator.new()
		carving.seed=rng.state
		if _slab(st,faces,cells,point,rim,size,height,angle,bedding_angle,tone,carving): return extra
	var foot:=Color(tone.r,tone.g,tone.b,1.)
	var edge:=Color(tone.r,tone.g,tone.b,.27)
	for i in rim.size():
		var j:=(i+1)%rim.size()
		_face(st,bottom[i],bottom[j],shoulder[j],foot,foot,edge)
		_face(st,bottom[i],shoulder[j],shoulder[i],foot,edge,edge)
		_face(st,shoulder[i],shoulder[j],cap[j],edge,edge,tone)
		_face(st,shoulder[i],cap[j],cap[i],edge,tone,tone)
		_face(st,cap[i],cap[j],crown,tone,tone,tone)
	return 0

static func _slab(st:SurfaceTool,faces:PackedVector3Array,cells:Dictionary,point:Vector2,
		rim:PackedVector2Array,size:float,height:float,old_angle:float,bedding_angle:float,
		tone:Color,rng:RandomNumberGenerator) -> bool:
	var kind:=rng.randi_range(0,2)
	var axis:=Vector2.from_angle(bedding_angle+rng.randf_range(-.77,.77))
	var across:=Vector2(-axis.y,axis.x)
	var width:float=[.67,.91,1.][kind]
	var crown_height:=height*float([.78,.88,1.][kind])
	var wedge:float=[.12,.38,.19][kind]
	var slope:=axis*rng.randf_range(-.18,.18)+across*rng.randf_range(-.28,.28)
	var break_axis:=axis.rotated(rng.randf_range(.6,2.9))
	var phase:=rng.randf_range(-.06,.06)
	var bed:=_support(faces,cells,point)
	if not is_finite(bed): return false
	var outline:=PackedVector2Array()
	var cuts:=PackedFloat32Array()
	for i in rim.size():
		var a:=(rim[i]-point).rotated(-old_angle)
		var b:=(rim[(i+1)%rim.size()]-point).rotated(-old_angle)
		# Cada fractura corta una arista a distinta profundidad; el bloque ancho
		# conserva cantos más abruptos que la laja o la cuña.
		var chip:=a.lerp(b,rng.randf_range(.26,.73))*rng.randf_range(.72,.99)
		for p:Vector2 in [a,chip]:
			outline.append(axis*p.x+across*p.y*width)
			cuts.append(rng.randf_range(-.09,.09))
	var rings:Array[PackedVector3Array]=[]
	for row in SLAB_LEVELS.size():
		var level:float=SLAB_LEVELS[row]
		var ledge:float=SLAB_WIDTHS[row]
		var shift:=axis*(crown_height*.29*level)
		var ring:=PackedVector3Array()
		for i in outline.size():
			var radial:=outline[i]
			var dip:=radial.dot(slope)
			var taper:=1.+wedge*radial.dot(axis)/size*2.
			var recess:=0.
			if row==2: recess=.19*smoothstep(-.17,.29,radial.dot(break_axis)/size+cuts[i])
			var p:=point+radial*(ledge+cuts[i]*level-recess)+shift
			var ground:=_support(faces,cells,p)
			var depth:=-p.y
			if not is_finite(ground) or absf(p.x-Plan.section(depth,1))<Plan.section(depth,2)*.50:
				return false
			var y:=bed+dip+crown_height*(level*taper+cuts[i])
			y=clampf(y,ground+crown_height*level*.32,ground+height)
			if row==0:
				# Comprueba también la arista entre apoyos cuando cruza una cara del suelo.
				var next:=point+outline[(i+1)%outline.size()]
				var prev:=point+outline[posmod(i-1,outline.size())]
				y=ground
				for neighbor:Vector2 in [prev,next]:
					for t:float in [.25,.5,.75]:
						y=minf(y,_support(faces,cells,p.lerp(neighbor,t)))
				if not is_finite(y): return false
				y-=maxf(.009,height*.19)
			ring.append(Vector3(p.x,y,p.y))
		rings.append(ring)
	var top_y:=bed+crown_height
	var center:=Vector3(point.x,top_y,point.y)
	var top_normal:=Vector3(-slope.x,1.,-slope.y).normalized()
	for i in outline.size():
		var j:=(i+1)%outline.size()
		for row in range(1,rings.size()):
			var a:=rings[row-1][i]
			var b:=rings[row-1][j]
			var c:=rings[row][j]
			var d:=rings[row][i]
			var n:=((c-a).cross(b-a)+(d-a).cross(c-a)).normalized()
			if row==rings.size()-1: n=n.lerp(top_normal,.62).normalized()
			var lower:=Color(tone.r,tone.g,tone.b,SLAB_SILT[row-1])
			var upper:=Color(tone.r,tone.g,tone.b,SLAB_SILT[row])
			_face(st,a,b,c,lower,lower,upper,n,slope,phase)
			_face(st,a,c,d,lower,upper,upper,n,slope,phase)
		var a:=rings[-1][i]
		var b:=rings[-1][j]
		var n:=(center-a).cross(b-a).normalized().lerp(top_normal,.68).normalized()
		_face(st,a,b,center,tone,tone,tone,n,slope,phase)
	return true

static func _face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color,
		normal:Vector3=Vector3.ZERO,slope:Vector2=Vector2.ZERO,phase:float=0.) -> void:
	st.set_normal((c-a).cross(b-a).normalized() if normal==Vector3.ZERO else normal)
	st.set_color(ca)
	st.set_uv(Vector2(a.y-slope.dot(Vector2(a.x,a.z))+phase,0.))
	st.add_vertex(a)
	st.set_color(cb)
	st.set_uv(Vector2(b.y-slope.dot(Vector2(b.x,b.z))+phase,0.))
	st.add_vertex(b)
	st.set_color(cc)
	st.set_uv(Vector2(c.y-slope.dot(Vector2(c.x,c.z))+phase,0.))
	st.add_vertex(c)
