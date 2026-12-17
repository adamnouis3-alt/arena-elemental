extends RefCounted
## Playa de Levante, al este de la desembocadura. La tierra exterior al mapa es sólo visual.
const EDGE:=800.
const BOUNDS:=Rect2(718.,344.,82.001,310.)
const APRON:=[800.,802.5,805.,810.,816.,824.,836.,852.,878.,910.,950.,1002.,1060.]
const DRAW_END:=2540.
const SEA_SIDE:=2010.

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--costa-base")

static func shoreline(z:float) -> float:
	var inlet:=pow(maxf(0.,cos((z-493.)*.0127)),1.28)
	return 794.-inlet*34.+sin(z*.052)*3.1+sin(z*.086+.74)*1.8

static func band(z:float) -> float:
	return smoothstep(345.,409.,z)*(1.-smoothstep(583.,648.,z))

static func sculpt(xs:PackedFloat32Array,zs:PackedFloat32Array,source:PackedFloat32Array,datum:float) -> PackedFloat32Array:
	var grid:=source.duplicate()
	for j in zs.size():
		var z:=zs[j]
		var fan:=band(z)
		if fan<=0.: continue
		var line:=shoreline(z)
		for i in xs.size():
			var x:=xs[i]
			if x<BOUNDS.position.x: continue
			var k:=(j*xs.size()+i)*4
			# No reutilizamos las máscaras viejas de río: así se conserva el vado y su cauce.
			if source[k+1]>.024 or source[k+2]>.22: continue
			var cross:=x-line
			var weight:=smoothstep(-43.,-8.,cross)*fan
			if weight<=0.: continue
			var rise:=maxf(.0,-cross)
			var apron_depth:=minf(.50,maxf(.0,cross)*.048)+smoothstep(790.,801.,x)*1.11
			var dunes:=.31*sin(z*.098+x*.046)*sin(z*.049)+.19*sin(z*.15-x*.19)
			var level:=datum+rise*.144-apron_depth+dunes*smoothstep(0.,20.,rise)
			grid[k]=minf(source[k],lerpf(source[k],level,weight))
			if x<=790.:
				# Dentro de la zona jugable la costa es somera: no falseamos natación oceánica.
				grid[k]=minf(source[k],maxf(datum-.53,grid[k]))
			var damp:=weight*smoothstep(-13.,-2.,cross)
			grid[k+2]=maxf(source[k+2],damp*.65)
	return grid

# Perfil exterior arranca exactamente en la última columna verdadera.
static func apron_height(x:float,z:float,edge_y:float,datum:float) -> float:
	var extent:=x-EDGE
	var relief:=edge_y-datum
	var headland:=pow(maxf(.0,sin(z*.014+.7)),4.)*31.
	var width:=clampf(24.+maxf(relief,.0)*1.7+headland,19.,191.)
	var grade:=smoothstep(0.,width,extent)
	var irregular:=sin(z*.073+x*.052)*sin(x*.14)*minf(maxf(relief,0.)*.13,2.1)
	irregular*=smoothstep(0.,12.,extent)*(1.-smoothstep(.42*width,width,extent))
	var depth:=lerpf(9.5,15.3,smoothstep(118.,258.,extent))
	return lerpf(edge_y,datum-depth,grade)+irregular

static func install(parent:Node3D,xs:PackedFloat32Array,zs:PackedFloat32Array,grid:PackedFloat32Array,datum:float,ground_material:Material) -> Node3D:
	var coast:=Node3D.new()
	coast.name="CostaDeLevante"
	parent.add_child(coast)
	_build_apron(coast,xs,zs,grid,datum,ground_material)
	var geometry:=build_water(xs,zs,grid,datum)
	var water:=MeshInstance3D.new()
	water.name="MarDeLevante"
	water.mesh=geometry
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://landscape/valley_coast.gdshader")
	mat.set_shader_parameter("map_edge",EDGE)
	mat.set_shader_parameter("coastal_optics_v2",not OS.get_cmdline_user_args().has("--optica-litoral-base"))
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--hora-agua-litoral="):
			var fixed:=arg.get_slice("=",1)
			if fixed.is_valid_float() and float(fixed)>=0.:
				mat.set_shader_parameter("coastal_fixed_time",float(fixed))
	water.material_override=mat
	water.layers=2
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.set_meta("no_toon",true)
	coast.add_child(water)
	print("VALLE_COSTA mar_caras=",geometry.get_faces().size()/3," borde_este=",EDGE)
	return coast

static func _build_apron(parent:Node3D,xs:PackedFloat32Array,zs:PackedFloat32Array,grid:PackedFloat32Array,datum:float,material:Material) -> void:
	var stride:=xs.size()*4
	var last:=(xs.size()-1)*4
	for z0 in range(0,zs.size()-1,42):
		var z1:=mini(zs.size()-1,z0+42)
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in range(z0,z1+1):
			var z:=zs[j]
			var edge_y:=grid[j*stride+last]
			for i in APRON.size():
				var x:float=APRON[i]
				var y:=apron_height(x,z,edge_y,datum)
				var dx:=(apron_height(x-.35,z,edge_y,datum)-apron_height(x+.35,z,edge_y,datum))/.70
				var jl:=maxi(0,j-1)
				var jh:=mini(zs.size()-1,j+1)
				var dz:=(apron_height(x,zs[jl],grid[jl*stride+last],datum)-apron_height(x,zs[jh],grid[jh*stride+last],datum))/(zs[jh]-zs[jl])
				st.set_normal(Vector3(dx,1.,dz).normalized())
				var rocky:=smoothstep(7.,21.,edge_y-datum)*smoothstep(2.,21.,x-EDGE)
				var beach:=(1.-smoothstep(.7,3.8,absf(y-datum)))*.56
				st.set_color(Color(0.,beach,rocky,0.))
				st.set_uv(Vector2(x,z))
				st.add_vertex(Vector3(x,y,z))
		for j in range(z1-z0):
			for i in APRON.size()-1:
				var k:=j*APRON.size()+i
				for v:int in [k,k+1,k+APRON.size(),k+1,k+APRON.size()+1,k+APRON.size()]: st.add_index(v)
		st.generate_tangents()
		var tile:=MeshInstance3D.new()
		tile.name="PlataformaCostera"
		tile.mesh=st.commit()
		tile.material_override=material
		tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.set_meta("no_toon",true)
		parent.add_child(tile)

static func build_water(xs:PackedFloat32Array,zs:PackedFloat32Array,grid:PackedFloat32Array,datum:float) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stride:=xs.size()*4
	for j in zs.size()-1:
		if zs[j]<BOUNDS.position.y-10. or zs[j]>BOUNDS.end.y: continue
		for i in xs.size()-1:
			if xs[i]<BOUNDS.position.x-10.: continue
			var k:=(j*xs.size()+i)*4
			var a:=Vector3(xs[i],grid[k],zs[j])
			var b:=Vector3(xs[i+1],grid[k+4],zs[j])
			var c:=Vector3(xs[i],grid[k+stride],zs[j+1])
			var d:=Vector3(xs[i+1],grid[k+stride+4],zs[j+1])
			_clip(st,PackedVector3Array([a,b,c]),datum)
			_clip(st,PackedVector3Array([b,d,c]),datum)
	# Exact same datum, stitching along x=800; land geometry occludes the sheet where dry.
	# Near coast uses subdivided geometry for clean interpolation, distant plane is just two triangles.
	for i in 12:
		var low_z:=lerpf(-SEA_SIDE,SEA_SIDE,float(i)/12.)
		var high_z:=lerpf(-SEA_SIDE,SEA_SIDE,float(i+1)/12.)
		_quad(st,EDGE,1080.,low_z,high_z,datum)
	_quad(st,1080.,DRAW_END,-SEA_SIDE,SEA_SIDE,datum)
	return st.commit()

static func _vertex(st:SurfaceTool,p:Vector3) -> void:
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(p.x,p.z)*.025)
	st.add_vertex(p)

static func _quad(st:SurfaceTool,x0:float,x1:float,z0:float,z1:float,y:float) -> void:
	var a:=Vector3(x0,y,z0)
	var b:=Vector3(x1,y,z0)
	var c:=Vector3(x0,y,z1)
	var d:=Vector3(x1,y,z1)
	for p in [a,b,c,b,d,c]: _vertex(st,p)

static func _clip(st:SurfaceTool,poly:PackedVector3Array,level:float) -> void:
	var wet:=PackedVector3Array()
	var last:=poly[-1]
	for p in poly:
		if (p.y<level)!=(last.y<level):
			var v:=last.lerp(p,(level-last.y)/(p.y-last.y))
			v.y=level
			wet.append(v)
		if p.y<level:
			wet.append(Vector3(p.x,level,p.z))
		last=p
	for j in range(1,wet.size()-1):
		for p in [wet[0],wet[j],wet[j+1]]: _vertex(st,p)
