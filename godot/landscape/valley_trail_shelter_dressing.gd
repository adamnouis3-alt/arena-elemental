extends RefCounted
## La gramínea entra por los hombros y la grava se queda junto a las bases, nunca en el paso.
const Land:=preload("res://landscape/valley_data.gd")
const Trail:=preload("res://landscape/valley_coast_trail.gd")
const Botany:=preload("res://landscape/ecology_assets.gd")
const Shrub:=preload("res://landscape/valley_shrub_mesh.gd")
const Scree:=preload("res://landscape/scree_mesh.gd")
const Eagle:=preload("res://landscape/valley_trail_eagle.gd")
const TUFTS:=[
	[Vector2(-2.39,.06),Vector2(.42,.57),5],
	[Vector2(-2.52,-1.27),Vector2(.74,.50),6],
	[Vector2(-1.25,-2.62),Vector2(.86,.43),5],
	[Vector2(.46,-2.14),Vector2(.57,.53),4],
	[Vector2(2.42,-1.58),Vector2(.77,.44),7],
	[Vector2(3.21,-.91),Vector2(.56,.57),3],
]
const SHRUBS:=[Vector2(-2.51,-.94),Vector2(-1.24,-2.83),Vector2(1.82,-2.14),Vector2(3.06,-1.22)]
const STONE_GROUPS:=[
	[Vector2(-2.06,-.66),Vector2(.64,.36),5],
	[Vector2(-.84,-1.94),Vector2(.65,.39),3],
	[Vector2(1.53,-1.57),Vector2(.38,.39),4],
	[Vector2(2.91,-.97),Vector2(.42,.48),3],
]

static func enabled()->bool:
	return not OS.get_cmdline_user_args().has("--orla-mirador-base")

static func permitted(shelter:Node3D,p:Vector2,extent:float)->bool:
	# La huella entre el camino y el hueco del porche queda limpia.
	if absf(p.x)<1.86+extent and p.y>-.98-extent: return false
	if p.distance_to(Eagle.SITE)<1.06+extent: return false
	var w:=shelter.transform*Vector3(p.x,0.,p.y)
	var xz:=Vector2(w.x,w.z)
	var profile:=Trail.profile(xz)
	if profile.x-profile.z<4.+extent: return false
	if Land.ground(w.x,w.z)<1.2: return false
	return Land.raw(w.x,w.z,1)<.037 and Land.raw(w.x,w.z,3)<.54

static func install(shelter:Node3D,wind)->void:
	if not enabled(): return
	var woods:=Node3D.new()
	woods.name="OrlaSecaDelMirador"
	shelter.add_child(woods)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grass:=[Botany.meadow(4272,true),Botany.meadow(91231,true),Botany.meadow(61201,false)]
	var herbs:=[Shrub.build(0,2037,true),Shrub.build(0,2501,true)]
	var rng:=RandomNumberGenerator.new()
	rng.seed=739218
	var rows:Array[Dictionary]=[]
	var grass_count:=0
	var scrub_count:=0
	for k in TUFTS.size():
		var z:Array=TUFTS[k]
		for i:int in z[2]:
			var p:Vector2=z[0]+Vector2.from_angle(2.39996*i+rng.randf_range(-.26,.26))*z[1]*rng.randf_range(.27,.97)
			var sc:=rng.randf_range(.32,.68)
			var extent:=.47*sc
			if not permitted(shelter,p,extent) or not _spaced(rows,p,.17): continue
			var pose:=_pose(shelter,p,Vector3(sc,sc*rng.randf_range(.75,1.05),sc),rng)
			_merge(st,grass[2 if k==2 and i%3==0 else i%2],pose)
			rows.append({"kind":"hierba","p":p,"y":pose.origin.y,"extent":extent})
			grass_count+=1
	for i in SHRUBS.size():
		var p:Vector2=SHRUBS[i]
		var sc:=rng.randf_range(.36,.56)
		var extent:=.76*sc
		if not permitted(shelter,p,extent): continue
		var pose:=_pose(shelter,p,Vector3(sc,sc*.90,sc),rng)
		_merge(st,herbs[i%2],pose)
		rows.append({"kind":"mata","p":p,"y":pose.origin.y,"extent":extent})
		scrub_count+=1
	var plant_tri:=0
	if grass_count+scrub_count>0:
		st.index()
		var plant:Mesh=st.commit()
		plant_tri=plant.surface_get_array_index_len(0)/3
		var mat:Material
		if wind!=null: mat=wind.material(.29)
		else:
			var solid:=StandardMaterial3D.new()
			solid.vertex_color_use_as_albedo=true
			solid.vertex_color_is_srgb=true
			solid.cull_mode=BaseMaterial3D.CULL_DISABLED
			solid.roughness=.92
			mat=solid
		_batch(woods,"HierbasYMatas",plant,mat,64.)
	var stone:=SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center:Vector3=shelter.transform.origin
	var stone_count:=0
	var stone_tri:=0
	var max_gap:=-INF
	for k in STONE_GROUPS.size():
		var z:Array=STONE_GROUPS[k]
		for i:int in z[2]:
			var p:Vector2=z[0]+Vector2.from_angle(2.39996*i+rng.randf_range(-.44,.44))*z[1]*rng.randf_range(.32,.97)
			var d:=rng.randf_range(.14,.37) if i!=0 else rng.randf_range(.29,.50)
			var extent:=d*.62
			if not permitted(shelter,p,extent) or not _spaced(rows,p,.14): continue
			var loc:=shelter.transform*Vector3(p.x,0.,p.y)
			var xz:=Vector2(loc.x,loc.z)
			var sz:=Vector3(d,rng.randf_range(.32,.52)*d,d*rng.randf_range(.61,.97))
			var rounded:bool=(i+k)%3!=0
			var rim:=Scree.outline(rng,xz,sz,rng.randf()*TAU,2,rounded)
			max_gap=maxf(max_gap,Scree.write(stone,center,xz,rim,sz.y,2,rounded,_height,rng))
			rows.append({"kind":"canto","p":p,"y":Land.raw(loc.x,loc.z)-center.y,"extent":extent})
			stone_count+=1
	if stone_count>0:
		stone.index()
		var finish:Mesh=stone.commit()
		stone_tri=finish.surface_get_array_index_len(0)/3
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://landscape/scree_stone.gdshader")
		mat.set_shader_parameter("cliff_color",preload("res://landscape/assets/cliff.jpg"))
		mat.set_shader_parameter("gravel_color",preload("res://landscape/assets/ground/bank-color.jpg"))
		var rocks:=_batch(woods,"CantosSemienterrados",finish,mat,64.)
		rocks.transform=shelter.transform.affine_inverse()*Transform3D(Basis.IDENTITY,center)
	shelter.set_meta("edge_dressing",{"rows":rows,"grass":grass_count,"shrubs":scrub_count,"stones":stone_count,
		"batches":woods.get_child_count(),"triangles":plant_tri+stone_tri,"stone_gap":max_gap})

static func _spaced(rows:Array[Dictionary],p:Vector2,d:float)->bool:
	for o:Dictionary in rows:
		if p.distance_squared_to(o.p)<d*d: return false
	return true

static func _pose(shelter:Node3D,p:Vector2,scale_m:Vector3,rng:RandomNumberGenerator)->Transform3D:
	var q:=shelter.transform*Vector3(p.x,0.,p.y)
	var y:=Land.raw(q.x,q.z)-shelter.position.y-.035
	return Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(scale_m),Vector3(p.x,y,p.y))

static func _merge(st:SurfaceTool,src:Mesh,pose:Transform3D)->void:
	var rows:=src.surface_get_arrays(0)
	var pos:PackedVector3Array=rows[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=rows[Mesh.ARRAY_NORMAL]
	var colors:PackedColorArray=rows[Mesh.ARRAY_COLOR]
	var ids:Variant=rows[Mesh.ARRAY_INDEX]
	var inverse:=pose.basis.inverse().transposed()
	var n:int=ids.size() if ids!=null and not ids.is_empty() else pos.size()
	for j in n:
		var i:int=ids[j] if ids!=null and not ids.is_empty() else j
		st.set_normal((inverse*normals[i]).normalized())
		st.set_color(colors[i])
		st.add_vertex(pose*pos[i])

static func _batch(parent:Node3D,label:String, mesh:Mesh,mat:Material, cutoff:float)->MeshInstance3D:
	var item:=MeshInstance3D.new()
	item.name=label
	item.mesh=mesh
	item.material_override=mat
	item.visibility_range_end=cutoff
	item.visibility_range_end_margin=6.
	item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

static func _height(p:Vector2, channel:int=0)->float:
	return Land.raw(p.x,p.y,channel)
