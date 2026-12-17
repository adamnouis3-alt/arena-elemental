extends Node3D
## Parches de ladera: el afloramiento manda, los pies de matorral se agrupan en las umbrías.
const Land:=preload("res://landscape/valley_data.gd")
const Rock:=preload("res://landscape/scree_mesh.gd")
const RockFit:=preload("res://landscape/solidity_rocks.gd")
const Foliage:=preload("res://landscape/foliage_ground.gd")
const Sculpt:=preload("res://landscape/valley_highland_sculpt.gd")
const Pine:=preload("res://landscape/foliage_pine.gd")
var rocks:Array[Dictionary]=[]
var trees:Array[Vector3]=[]
var stats:Dictionary={"crestas":0,"afloramientos":0,"cascajo":0,"arbustos":0,"helechos":0,"gramineas":0,"pinos":0}
var rng:=RandomNumberGenerator.new()
var _valley:Node3D
var _stone:ShaderMaterial

func install(valley:Node3D,pines:Pine,wind) -> void:
	name="LaderasDePiedraYPinar"
	_valley=valley
	rng.seed=4519701
	_stone=ShaderMaterial.new()
	_stone.shader=preload("res://landscape/scree_stone.gdshader")
	_stone.set_shader_parameter("cliff_color",preload("res://landscape/assets/cliff.jpg"))
	_stone.set_shader_parameter("gravel_color",preload("res://landscape/assets/ground/bank-color.jpg"))
	var plants:Array[Mesh]=[Foliage.shrub(),Foliage.fern(),Foliage.grass(true)]
	var mats:Array[Material]=[wind.material(.56),wind.material(.87),wind.material(1.0)]
	for i in Sculpt.PATCHES.size():
		var zone:Vector4=Sculpt.PATCHES[i]
		var hub:=Vector2(zone.x,zone.y)
		var heading:float=[.34,-.88,1.01,-.23][i]
		var strike:=Vector2.from_angle(heading)
		var across:=Vector2(-strike.y,strike.x)
		var pile_center:=Vector3(hub.x,valley.height(hub),hub.y)
		var rubble:=SurfaceTool.new()
		rubble.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rubble_count:=0
		# La veta aparece, se corta y vuelve a salir. Los cantos siguen el pie de la repisa, no una retícula.
		for shelf in range(5):
			var at:=hub+strike*(shelf-2.)*9.+across*(sin(shelf*1.62)*3.3-.9)
			var size:=Vector3(rng.randf_range(7.7,13.),rng.randf_range(1.5,3.8),rng.randf_range(3.9,7.2))
			_make_outcrop(at,size,heading+rng.randf_range(-.31,.28),1 if (shelf+i)%3==0 else 0)
			for j in 17:
				var p:=at+strike*rng.randf_range(-6.,6.)+across*rng.randf_range(3.8,12.)
				if not _safe(p,.63,1.08) or not _apart(p,.55): continue
				var scale:=rng.randf_range(.27,1.10)
				var shape:=Vector3(scale*1.36,scale*.46,scale*.92)
				var rounded:=j%3!=0
				var rim:=Rock.outline(rng,p,shape,rng.randf()*TAU,2,rounded)
				Rock.write(rubble,pile_center,p,rim,shape.y,2,rounded,Callable(_valley,"height"),rng)
				rubble_count+=1
		if rubble_count>0:
			rubble.index()
			_place_rock(rubble.commit(),pile_center,88.,false)
			stats.cascajo+=rubble_count
		var families:Array[Array]=[[],[],[]]
		for pocket in range(19):
			var side:=1. if pocket%4>0 else -1.
			var at:=hub+strike*rng.randf_range(-33.,33.)+across*side*rng.randf_range(11.,33.)
			for k in range(41):
				var p:=at+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*rng.randf_range(3.2,9.)
				if not _safe(p,.4,.69) or not _apart(p,.68): continue
				var kind:=2 if k%4==0 else (1 if side<0. and k%3==0 else 0)
				var s:=rng.randf_range(.48,1.22) if kind==0 else rng.randf_range(.46,1.08)
				families[kind].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(s,s*rng.randf_range(.76,1.24),s)),_valley.at(p,-.04)))
				stats[["arbustos","helechos","gramineas"][kind]]+=1
		for k in 3:
			var poses:Array[Transform3D]=[]
			poses.assign(families[k])
			var batch:MultiMeshInstance3D=_valley.multimesh(plants[k],poses,mats[k],false,0.,[145.,96.,102.][k],self)
			if batch!=null:
				batch.name=["MatorralDeLadera","HelechosDeUmbria","GramineasDeCresta"][k]
				batch.visibility_range_end_margin=11.
				batch.set_meta("no_toon",true)
		for j in range(8):
			for attempt in 14:
				var p:=hub+strike*rng.randf_range(-33.,33.)-across*rng.randf_range(14.,33.)
				if not _safe(p,1.9,.61) or not _apart(p,2.4) or not _clear_tree(p): continue
				_pine(p,pines,(i+j)%3,rng.randf_range(.59,1.05))
				break
		stats.crestas+=1
	print("VALLE_AFLORAMIENTOS ",stats)

func _safe(pt:Vector2,radius:float,max_slope:float) -> bool:
	if _valley.height(pt)<Land.WATER_LEVEL+12. or _valley.height(pt,1)>.021 or _valley.height(pt,2)>.14: return false
	var dx:float=_valley.height(pt-Vector2(radius,0.))-_valley.height(pt+Vector2(radius,0.))
	var dy:float=_valley.height(pt-Vector2(0.,radius))-_valley.height(pt+Vector2(0.,radius))
	return Vector2(dx,dy).length()/(2.*radius)<max_slope

func _apart(pt:Vector2,padding:float) -> bool:
	for hit in rocks:
		if pt.distance_squared_to(hit.p)<pow(float(hit.visual)+padding,2.): return false
	return true

func _clear_tree(pt:Vector2) -> bool:
	for t in trees:
		if pt.distance_squared_to(Vector2(t.x,t.y))<34.: return false
	if _valley.ecology!=null:
		for q:Vector2 in _valley.ecology.tree_map:
			if pt.distance_squared_to(q)<38.: return false
	return true

func _make_outcrop(p:Vector2,size:Vector3,angle:float,stratum:int) -> void:
	if not _safe(p,2.,.84): return
	var rim:=Rock.outline(rng,p,size,angle,stratum,false)
	var r:=0.
	for pt in rim:
		r=maxf(r,p.distance_to(pt))
		if _valley.height(pt,1)>.025: return
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var origin:Vector3=_valley.at(p)
	var gap:=Rock.write(st,origin,p,rim,size.y,stratum,false,Callable(_valley,"height"),rng)
	st.index()
	var mesh:=st.commit()
	if mesh==null or gap>.004: return
	var ground_faces:=mesh.get_faces()
	var world_origin:=origin-Vector3.UP*Land.WATER_LEVEL
	for i in ground_faces.size(): ground_faces[i]+=world_origin
	var bounds:=mesh.get_aabb()
	bounds.position+=world_origin
	for collider_r in [size.z*.19,size.z*.14,.25]:
		var cap:=INF
		var floor:=INF
		for j in 9:
			var q:Vector2=p+Vector2.from_angle(float(j)*TAU/9.)*float(collider_r)
			cap=minf(cap,RockFit._mesh_top(ground_faces,q,bounds))
			floor=minf(floor,Land.ground(q.x,q.y))
		if is_finite(cap) and cap>Land.ground(p.x,p.y)+.24:
			rocks.append({"p":p,"r":collider_r,"lo":floor-.12,"hi":cap-.04,"visual":r,"gap":gap})
			_place_rock(mesh,origin,505.,true)
			stats.afloramientos+=1
			break

func _place_rock(mesh:Mesh,p:Vector3,dist:float,shadow:bool) -> void:
	var mi:=MeshInstance3D.new()
	mi.name="EstratoDelAfloramiento" if shadow else "CascajoDePendiente"
	mi.mesh=mesh
	mi.material_override=_stone
	mi.position=p
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end=dist
	mi.visibility_range_end_margin=12.
	mi.set_meta("no_toon",true)
	add_child(mi)

func _pine(p:Vector2,pines:Pine,form:int,scale:float) -> void:
	var size:=Vector3(scale*.88,scale,scale*rng.randf_range(.75,1.0))
	var pose:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(size),_valley.at(p,-.12))
	var tree:=Node3D.new()
	tree.name="PinoRetorcidoDeLadera"
	add_child(tree)
	tree.transform=pose
	var meshes:=pines.form_meshes(form)
	pines.add_wood(tree,meshes.mid_wood,true,pose)
	var crown:=pines.mesh_part(tree,meshes.mid_crown,pines.needles)
	crown.visibility_range_end=565.
	pines.crown_shadow(tree,meshes.mid_crown)
	for g:MeshInstance3D in tree.find_children("*","MeshInstance3D",true,false):
		g.set_meta("no_toon",true)
		if g.visibility_range_end<=0.: g.visibility_range_end=565.
		g.visibility_range_end_margin=10.
	trees.append(Vector3(p.x,p.y,scale))
	stats.pinos+=1

func register(world) -> void:
	for row in rocks:
		var p:Vector2=row.p
		var body:Dictionary=world.cols.add_col(p.x,p.y,row.r,&"valle_estrato")
		world.cols.set_span(body,row.lo,row.hi)
	for mark in trees:
		world.cols.add_col_h(mark.x,mark.y,.40*mark.z,4.9*mark.z,Land.ground(mark.x,mark.y),&"valle_pino_ladera")
