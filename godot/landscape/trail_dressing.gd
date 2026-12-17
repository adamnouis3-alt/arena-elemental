extends Node3D
const Woods:=preload("res://landscape/woodland_module.gd")
const Trail:=preload("res://landscape/trail_plan.gd")
const Land:=preload("res://landscape/valley_data.gd")
var sample:Callable
var rng:=RandomNumberGenerator.new()
var solid_rocks:Array[Dictionary]=[]
var scree_reports:Dictionary={}
var prop_counts:Dictionary={}
var wood_resources:Array[Dictionary]=[]
var cascade_reports:Dictionary={}
var plunge_reports:Dictionary={}

func make(sampler:Callable,kit:GDScript) -> void:
	name="PasoDelPinar"
	sample=sampler
	rng.seed=18091
	if kit!=null: _build_props(kit)
	_build_understory()
	_build_cascade()
	if Land.plunge_pool:
		var pool:=preload("res://landscape/plunge_pool.gd").new()
		add_child(pool)
		plunge_reports=pool.install(sample)
	print("ELEMENTAL_TRAIL_PROPS ",prop_counts," wet_run=",cascade_reports)

func level(p:Vector2,ch:int=0) -> float:
	return float(sample.call(p,ch))

func pt(p:Vector2,dy:float=0.) -> Vector3:
	return Vector3(p.x,level(p)+dy,p.y)

func gradient(p:Vector2) -> float:
	return Vector2(level(p+Vector2(1,0))-level(p-Vector2(1,0)),level(p+Vector2(0,1))-level(p-Vector2(0,1))).length()*.5

func local_basis(p:Vector2,angle:float) -> Basis:
	var u := Vector2(cos(angle),sin(angle))
	var d := level(p+u*1.6)-level(p-u*1.6)
	var ax:=Vector3(u.x,d/3.2,u.y).normalized()
	var az:=ax.cross(Vector3.UP).normalized()
	var ay:=az.cross(ax).normalized()
	return Basis(ax,ay,az)

func scatter(mesh:Mesh,data:Array[Transform3D],mat:Material=null,radius:float=0.,shadow:bool=false) -> MultiMeshInstance3D:
	if data.is_empty(): return null
	var avg:=Vector3.ZERO
	for t in data: avg+=t.origin
	avg/=float(data.size())
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh
	mm.instance_count=data.size()
	for i in range(data.size()):
		var t:=data[i]
		t.origin-=avg
		mm.set_instance_transform(i,t)
	var n:=MultiMeshInstance3D.new()
	n.position=avg
	n.multimesh=mm
	n.material_override=mat
	n.visibility_range_end=radius
	if not shadow: n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n

func _build_props(kit:GDScript) -> void:
	var timber_logs:Array[Transform3D]=[]
	var stumps:Array[Transform3D]=[]
	for i in range(Trail.DEADWOOD.size()):
		var pp:Vector2=Trail.DEADWOOD[i]
		if level(pp,1)>.036 or gradient(pp)>.77: continue
		var b:=local_basis(pp,rng.randf()*TAU)
		var sz:=rng.randf_range(.72,1.46)
		timber_logs.append(Transform3D(b.scaled_local(Vector3(sz,sz,sz)),pt(pp,-.015)))
		var off:=Vector2(rng.randf_range(4.5,7.8),rng.randf_range(-6.,-2.8))
		var clear:=pp+off
		if level(clear,1)<.06: stumps.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*sz),pt(clear,-.055)))
	for v in range(3):
		var log_set:Array[Transform3D]=[];var stump_set:Array[Transform3D]=[]
		for i in range(v,timber_logs.size(),3): log_set.append(timber_logs[i])
		for i in range(v,stumps.size(),3): stump_set.append(stumps[i])
		scatter(kit.fallen_log(v),log_set,null,165.,true)
		scatter(kit.stump(v),stump_set,null,130.,true)
	prop_counts["logs"]=timber_logs.size()
	prop_counts["stumps"]=stumps.size()
	var stone_mat:=ShaderMaterial.new()
	stone_mat.shader=preload("res://landscape/trail_stone.gdshader")
	stone_mat.set_shader_parameter("stone_tex",preload("res://landscape/assets/cliff.jpg"))
	stone_mat.set_shader_parameter("plunge_wet",Land.plunge_pool)
	var baseline := OS.get_cmdline_user_args().has("--pedrera-base")
	var counts:=0
	for v in range(3):
		var small:=kit.shale(v) as Mesh
		for i in range(v,Trail.SCREE.size(),3):
			var mark:Vector3=Trail.SCREE[i]
			var data:Array[Transform3D]=[]
			for j in range(30):
				var az:=rng.randf()*TAU
				var distance:=sqrt(rng.randf())*mark.z
				var p:=Vector2(mark.x,mark.y)+Vector2(cos(az),sin(az))*distance
				if level(p,1)>.045 or level(p)<4.58 or gradient(p)>1.65: continue
				var sz:=rng.randf_range(.095,.58) if j>=4 else rng.randf_range(1.10,2.33)
				var scale:=Vector3(sz*rng.randf_range(.83,1.3),sz*rng.randf_range(.41,.89),sz*rng.randf_range(.67,1.17))
				var xf:=Transform3D(Basis(Vector3.UP,az).scaled_local(scale),pt(p,-.16*sz))
				var solid := j<2 and level(p,1)<.012 and gradient(p)<.98
				if baseline or solid: data.append(xf)
				if solid: solid_rocks.append({"p":p,"r":sz*.39,"height":sz*.36})
			counts+=data.size()
			scatter(small,data,stone_mat,195.,false)
	# Consume los mismos valores aleatorios para conservar la vegetación posterior.
	var slabs:Array[Transform3D]=[]
	for i in range(1,Trail.CASCADE_LINE.size()-1):
		var q:Vector2=Trail.CASCADE_LINE[i]
		for s in [-1.,1.]:
			var p:=q+Vector2(s*(3.25+float(i%3)*.52),float(i%2)*2.1-.7)
			var d:=rng.randf_range(3.55,5.75)
			if baseline:
				var b:=local_basis(p,.24*s)
				slabs.append(Transform3D(b.scaled_local(Vector3(d,d*.47,d*.79)),pt(p,-.60)))
	if Land.plunge_pool:
		var keep_original_rim:=not Land.ravine_polished()
		for i in range(13):
			var phi:=float(i)*TAU/13.+.22
			if phi>.69 and phi<1.35: continue # Deja abierta la salida de la poza.
			var q:=Vector2(-34.+cos(phi)*(8.8+1.1*cos(phi*3.)), -324.+sin(phi)*9.4)
			var sc:=rng.randf_range(1.05,2.50)
			if keep_original_rim and baseline:
				slabs.append(Transform3D(Basis(Vector3.UP,phi+.6).scaled_local(Vector3(sc,sc*.54,sc*.86)),pt(q,-.13)))
	if baseline:
		scatter(kit.shale(2),slabs,stone_mat,350.,true)
		prop_counts["chute_slabs"]=slabs.size()
	else:
		var scree:=preload("res://landscape/scree_dressing.gd").new()
		add_child(scree)
		scree_reports=scree.install(sample)
		counts+=int(scree_reports.shelves)+int(scree_reports.blocks)+int(scree_reports.gravel)
		prop_counts["chute_slabs"]=scree_reports.chute_slabs
	prop_counts["stones"]=counts
	prop_counts["solid_stones"]=solid_rocks.size()

func _build_understory() -> void:
	var grass:=ShaderMaterial.new()
	grass.shader=preload("res://landscape/woodland.gdshader")
	grass.set_shader_parameter("wind_strength",.13)
	var high_count:=0
	for i in range(0,Trail.SCREE.size(),2):
		var a:Vector3=Trail.SCREE[i]
		var poses:Array[Transform3D]=[]
		for j in range(92):
			var p:=Vector2(a.x+rng.randf_range(-22.,22.),a.y+rng.randf_range(-17.,17.))
			var patch:=sin(p.x*.22+cos(p.y*.35))*cos(p.y*.34)
			if patch<-.05 or level(p,1)>.027 or level(p)<4.7 or gradient(p)>.92: continue
			var sz:=rng.randf_range(.67,1.54)
			poses.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(sz,sz*rng.randf_range(.7,1.8),sz)),pt(p,-.036)))
		high_count+=poses.size()
		scatter(Woods.tuft(481+i,false),poses,grass,102.,false)
	var shrub_m:=_shrub(742)
	var materials:=StandardMaterial3D.new()
	materials.vertex_color_use_as_albedo=true
	materials.vertex_color_is_srgb=true
	materials.roughness=.91
	materials.cull_mode=BaseMaterial3D.CULL_DISABLED
	var shrubs:=0
	for i in range(1,Trail.SCREE.size(),2):
		var a:Vector3=Trail.SCREE[i]
		var poses:Array[Transform3D]=[]
		for j in range(14):
			var p:=Vector2(a.x+rng.randf_range(-29.,29.),a.y+rng.randf_range(-27.,27.))
			if level(p,1)>.05 or level(p)<6. or gradient(p)>.77 or level(p,3)>.62: continue
			var sz:=rng.randf_range(.59,1.64)
			poses.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(sz,sz,sz)),pt(p,-.025)))
		shrubs+=poses.size()
		scatter(shrub_m,poses,materials,145.,true)
	prop_counts["tufts"]=high_count
	prop_counts["shrubs"]=shrubs

func _shrub(seed:int) -> Mesh:
	var r:=RandomNumberGenerator.new()
	r.seed=seed
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(19):
		var az:=r.randf()*TAU
		var axis:=Vector3(cos(az),0,sin(az))
		var reach:=r.randf_range(.23,.71)
		var start:=axis*r.randf_range(.01,.13)
		var tip:=axis*reach+Vector3.UP*r.randf_range(.42,.93)
		Woods.blade(st,start,start.lerp(tip,.54),tip,.018,Color("#64523b"))
		for j in range(7):
			var q:float=(float(j)+2.)/9.
			var stem:=start.lerp(tip,q)
			var spread:=axis.rotated(Vector3.UP,1.12*float(1 if j%2==0 else -1))
			var len0:=r.randf_range(.11,.23)*(1.-q*.48)
			var leaf_tip:=stem+spread*len0+Vector3.UP*r.randf_range(.03,.11)
			var tint:=Color("#484f26").lerp(Color("#72804c"),r.randf())
			Woods.blade(st,stem,stem.lerp(leaf_tip,.42)+Vector3.UP*.021,leaf_tip,len0*.34,tint)
	st.generate_normals()
	return st.commit()

func _build_cascade() -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wet: Array[Vector2]=[]
	var line:=Trail.CASCADE_LINE
	for i in range(line.size()-1):
		var a:Vector2=line[i]
		var b:Vector2=line[i+1]
		var q:=maxi(1,ceili(a.distance_to(b)/.63))
		for j in range(q): wet.append(a.lerp(b,float(j)/q))
	wet.append(line.back())
	const ACROSS:=10
	var travel:=0.
	var max_gap:=0.
	var up_count:=0
	for i in range(wet.size()):
		var p:=wet[i]
		if i>0:
			travel+=p.distance_to(wet[i-1])
			if level(p)>level(wet[i-1])+.11: up_count+=1
		var a:=wet[maxi(0,i-1)];var b:=wet[mini(wet.size()-1,i+1)]
		var axis:=(b-a).normalized()
		var lateral:=Vector2(-axis.y,axis.x)
		var width:=lerpf(2.45,5.78,smoothstep(5.,27.,travel))*(.91+.13*sin(travel*.41))*(1.-.39*smoothstep(48.,65.,travel))
		for j in range(ACROSS):
			var f:=float(j)/(ACROSS-1)
			var p1:=p+lateral*width*(f-.5)
			var gap:=.062+sin(f*PI)*.035
			st.set_uv(Vector2(f,travel))
			st.add_vertex(pt(p1,gap))
			max_gap=maxf(max_gap,gap)
	for i in range(wet.size()-1):
		for j in range(ACROSS-1):
			var a:=i*ACROSS+j
			for ii in [a,a+1,a+ACROSS,a+1,a+ACROSS+1,a+ACROSS]: st.add_index(ii)
	st.generate_normals()
	var m:=ShaderMaterial.new()
	m.shader=preload("res://landscape/cascade_water.gdshader")
	if Land.plunge_pool:
		var shape:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://landscape/data/poza.json"))
		m.set_shader_parameter("pool_cut_y",float(shape.water_level)-Land.WATER_LEVEL-.025)
		m.set_shader_parameter("fade_from",56.)
		m.set_shader_parameter("fade_at",68.)
		m.set_shader_parameter("polished",true)
	var n:=MeshInstance3D.new()
	n.name="CascadaBarranco"
	n.mesh=st.commit()
	n.material_override=m
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visibility_range_end=430.
	add_child(n)
	cascade_reports={"plan_m":travel,"drop_m":level(wet[0])-level(wet[-1]),"gap_m":max_gap,"up_steps":up_count}

func register_stones(world) -> void:
	for data:Dictionary in solid_rocks:
		var p:Vector2=data.p
		world.cols.add_col_h(p.x,p.y,data.r,data.height,level(p)-Land.WATER_LEVEL)
