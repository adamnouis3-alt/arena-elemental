extends Node3D
## Afloramientos, guijarros y vegetación por estratos, sin mover el terreno del afluente.
const Land:=preload("res://landscape/valley_data.gd")
const River:=preload("res://landscape/valley_tributary.gd")
const Rock:=preload("res://landscape/scree_mesh.gd")
const SolidRock:=preload("res://landscape/solidity_rocks.gd")
const Foliage:=preload("res://landscape/foliage_ground.gd")
const SPOTS:=[Vector2(3,1),Vector2(7,-1),Vector2(11,-1),Vector2(14,1),
	Vector2(19,-1),Vector2(23,1),Vector2(26,1),Vector2(29,-1),
	Vector2(32,-1),Vector2(35,1),Vector2(37,-1),Vector2(39,1)]
const TREE_SPOTS:=[Vector2(3,-1),Vector2(8,1),Vector2(11,-1),Vector2(13,1),
	Vector2(16,-1),Vector2(21,1),Vector2(25,-1),Vector2(28,1),Vector2(31,-1),Vector2(35,1)]

var large:Array[Dictionary]=[]
var trees:Array[Vector3]=[]
var marks:Array[Dictionary]=[]
var stats:Dictionary={"bloques":0,"cantos":0,"grava":0,"juncos":0,"helechos":0,"hierbas":0,"pinos":0}
var max_gap:=-INF
var rng:=RandomNumberGenerator.new()
var _river:=PackedVector4Array()
var _stone:ShaderMaterial
var _terrain:Callable
var _batches:Dictionary={}
var _plants:Dictionary={}
var _layout_id:=0

static func enabled() -> bool:
	return River.enabled() and not OS.get_cmdline_user_args().has("--orillas-afluente-base")

func install(valley:Node3D,pines,wind) -> void:
	name="OrillasDeLaUmbria"
	_terrain=Callable(valley,"height")
	_river=River.sections()
	rng.seed=739201
	_stone=ShaderMaterial.new()
	_stone.shader=preload("res://landscape/scree_stone.gdshader")
	_stone.set_shader_parameter("cliff_color",preload("res://landscape/assets/cliff.jpg"))
	_stone.set_shader_parameter("gravel_color",preload("res://landscape/assets/ground/bank-color.jpg"))
	for i in SPOTS.size():
		_layout_id=i
		_deposit(SPOTS[i])
	for key:Vector2i in _batches.keys():
		var item:Dictionary=_batches[key]
		var st:SurfaceTool=item.st
		st.index()
		var mesh:=_visual_mesh(st.commit(),item.origin,key.y==0,75. if key.y==0 else 126.)
		mesh.name="GravaDeCauce" if key.y==0 else "CantosAluviales"
	if wind!=null:
		var mats:=[wind.material(.54),wind.material(1.05),wind.material(.90)]
		var prototypes:=[Foliage.reeds(),Foliage.fern(),Foliage.grass()]
		for key:Vector2i in _plants:
			var poses:Array[Transform3D]=[]
			poses.assign(_plants[key])
			var end:float=[104.,75.,77.][key.y]
			var batch:MultiMeshInstance3D=valley.multimesh(prototypes[key.y],poses,mats[key.y],false,0.,end,self)
			batch.name=["Juncales","HelechosDeOrilla","HierbaEntreCantos"][key.y]
			batch.visibility_range_end_margin=7.
			batch.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			batch.set_meta("no_toon",true)
	_pine_groups(pines)
	print("VALLE_ORILLAS ",stats," apoyo_max=",snappedf(max_gap,.001))

func _visual_mesh(geometry:Mesh,origin:Vector3,fine:bool,distance:float) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=geometry
	node.material_override=_stone
	node.position=origin
	node.visibility_range_end=distance
	node.visibility_range_end_margin=8.
	node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if fine: node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("no_toon",true)
	add_child(node)
	return node

func _center(i:int) -> Vector2:
	return Vector2(_river[i].x,_river[i].y)

func _tangent(i:int) -> Vector2:
	return (_center(mini(i+1,_river.size()-1))-_center(maxi(0,i-1))).normalized()

static func shore_height(p:Vector2) -> float:
	var q:=River.profile(p)
	return q.x+Land.WATER_LEVEL

static func ground_margin(p:Vector2) -> float:
	return Land.raw(p.x,p.y)-shore_height(p)

static func _grade(p:Vector2,d:float) -> float:
	var a:=Land.raw(p.x-d,p.y)-Land.raw(p.x+d,p.y)
	var b:=Land.raw(p.x,p.y-d)-Land.raw(p.x,p.y+d)
	return Vector2(a,b).length()/(d*2.)

func _bank(i:int,side:float,along:float,rise:float) -> Vector2:
	var here:=_center(i)
	var f:=_tangent(i)
	var normal:=Vector2(-f.y,f.x)*side
	var base:=here+f*along
	# El semiancho del diseño es aproximado; buscamos la orilla en la malla final.
	for j in 35:
		var p:=base+normal*(.36*j)
		if ground_margin(p)>rise: return p
	return base+normal*12.6

func _deposit(spot:Vector2) -> void:
	var i:=int(spot.x)
	var side:=spot.y
	var f:=_tangent(i)
	var n:=Vector2(-f.y,f.x)*side
	var rim:=_bank(i,side,0.,.07)
	var shelf:=_bank(i,side,0.,.88)
	# Repisas de 2 a 3,6 m, más esquirlas desplazadas en el sentido de la corriente.
	for j in range(2 if i%3==0 else 1):
		for probe in 10:
			var along:float=(float(j)*2.-.8)+rng.randf_range(-4.2,4.2)
			var p:=shelf+f*along+n*rng.randf_range(.15,2.50)
			var length:=rng.randf_range(1.75,3.8) if j==0 else rng.randf_range(1.35,2.35)
			var shape:=Vector3(length,length*rng.randf_range(.42,.59),length*rng.randf_range(.54,.91))
			if _rock(p,shape,f.angle()+rng.randf_range(-.65,.65),0 if j%2==0 else 1,false): break
	for k in 27:
		var a:=rng.randf_range(-7.3,7.3)
		var d:=rng.randf_range(-1.16,4.35)
		var p:=rim+f*a+n*d
		var sz:=rng.randf_range(.12,.78)
		if k%4==0: sz=rng.randf_range(.51,.91)
		_rock(p,Vector3(sz,sz*rng.randf_range(.38,.72),sz*rng.randf_range(.63,1.05)),f.angle()+rng.randf_range(-1.05,1.05),1,true)
	for k in 35:
		var p:=rim+f*rng.randf_range(-6.55,7.5)+n*rng.randf_range(-.71,5.23)
		var sz:=rng.randf_range(.062,.21)
		_rock(p,Vector3(sz,sz*.52,sz*.77),rng.randf()*TAU,2,true)
	# Tres niveles de humedad. Los huecos se conservan para ver el cauce y las rocas.
	_plant_patch(rim+n*rng.randf_range(.08,.55)+f*rng.randf_range(-2.2,2.2),f,n,0,10 if i>5 else 5,2.6,.68)
	_plant_patch(rim+n*2.35+f*rng.randf_range(-3.2,3.2),f,n,1,6,2.3,.96)
	for k in 3:
		_plant_patch(rim+n*rng.randf_range(.95,5.2)+f*rng.randf_range(-6.5,6.5),f,n,2,11,2.0,1.16)

func _rock(p:Vector2,size:Vector3,angle:float,kind:int,rounded:bool) -> bool:
	var big:=not rounded
	var rim:=Rock.outline(rng,p,size,angle,kind,rounded)
	var min_margin:=.17 if big else -.16
	var max_grade:=.69 if big else .94
	if _grade(p,.52)>max_grade or Land.raw(p.x,p.y,1)>.021: return false
	var radius:=0.
	for point in rim:
		radius=maxf(radius,p.distance_to(point))
		if Land.raw(point.x,point.y,1)>.021 or ground_margin(point)<min_margin: return false
	for hit in large:
		if p.distance_to(hit.p)<(radius+float(hit.visual_radius))*(.78 if big else .60): return false
	var origin:=Vector3(p.x,Land.raw(p.x,p.y),p.y)
	if big:
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var gap:=Rock.write(st,origin,p,rim,size.y,kind,false,_terrain,rng)
		st.index()
		var geo:=st.commit()
		var shape:=_collider(geo,origin,minf(size.x,size.z),p)
		if shape.is_empty(): return false
		shape.p=p
		shape.visual_radius=radius
		large.append(shape)
		var node:=_visual_mesh(geo,origin,false,195.)
		node.name="BloqueDeOrilla"
		max_gap=maxf(max_gap,gap)
		stats.bloques+=1
	else:
		var key:=Vector2i(_layout_id,0 if kind==2 else 1)
		if not _batches.has(key):
			var st:=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_batches[key]={"st":st,"origin":origin}
		var item:Dictionary=_batches[key]
		max_gap=maxf(max_gap,Rock.write(item.st,item.origin,p,rim,size.y,kind,true,_terrain,rng))
		stats["grava" if kind==2 else "cantos"]+=1
	marks.append({"p":p,"y":origin.y,"kind":3 if big else (4 if kind==2 else 5),"radius":radius})
	return true

func _collider(mesh:Mesh,origin:Vector3,width:float,p:Vector2) -> Dictionary:
	var faces:=mesh.get_faces()
	for i in faces.size(): faces[i]+=origin-Vector3.UP*Land.WATER_LEVEL
	var bounds:=mesh.get_aabb()
	bounds.position+=origin-Vector3.UP*Land.WATER_LEVEL
	var g:=Land.ground(p.x,p.y)
	for m:float in [.26,.19,.13]:
		var radius:=width*m
		if radius<.18: continue
		var top:=INF
		var bottom:=INF
		var fit:=true
		for i in 12:
			var q:=p+Vector2.from_angle(float(i)*TAU/12.)*radius
			var h:=Land.ground(q.x,q.y)
			var cap:=SolidRock._mesh_top(faces,q,bounds)
			bottom=minf(bottom,h)
			top=minf(top,cap)
			if not is_finite(cap) or cap<h+.21 or ground_margin(q)<.11:
				fit=false
				break
		if fit and top>g+.23: return {"r":radius,"y0":bottom-.12,"y1":top-.035}
	return {}

func _plant_patch(hub:Vector2,f:Vector2,n:Vector2,kind:int,count:int,dx:float,dz:float) -> void:
	var key:=Vector2i(_layout_id,kind)
	for j in count:
		var angle:=rng.randf()*TAU
		var r:=sqrt(rng.randf())
		var p:=hub+f*cos(angle)*r*dx+n*sin(angle)*r*dz
		var damp:=ground_margin(p)
		var min_margin:float=[-.13,.12,.08][kind]
		var max_margin:float=[.65,2.15,3.6][kind]
		if damp<min_margin or damp>max_margin or Land.raw(p.x,p.y,1)>.021 or _grade(p,.4)>.96: continue
		var crowded:=false
		for rock in large:
			if p.distance_to(rock.p)<float(rock.visual_radius)*.84:
				crowded=true
				break
		if crowded: continue
		var size:=rng.randf_range(.59,1.27)
		var basis:=Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(size*.94,size,size*.94))
		var y:=Land.raw(p.x,p.y)-.025
		var pose:=Transform3D(basis,Vector3(p.x,y,p.y))
		if not _plants.has(key): _plants[key]=[]
		_plants[key].append(pose)
		marks.append({"p":p,"y":y,"kind":kind})
		stats[["juncos","helechos","hierbas"][kind]]+=1

func _pine_groups(pines) -> void:
	for spot:Vector2 in TREE_SPOTS:
		var i:=int(spot.x)
		var side:=spot.y
		var n:=Vector2(-_tangent(i).y,_tangent(i).x)*side
		var f:=_tangent(i)
		for trial in 14:
			var p:=_bank(i,side,rng.randf_range(-3.1,3.1),1.25)+n*rng.randf_range(2.0,9.3)+f*rng.randf_range(-2.8,2.8)
			if _grade(p,.72)>.46 or ground_margin(p)<1.17 or Land.raw(p.x,p.y,1)>.021: continue
			var clear:=true
			for t:Vector3 in trees:
				if Vector2(t.x,t.y).distance_to(p)<6.6: clear=false
			for rock in large:
				if p.distance_to(rock.p)<float(rock.visual_radius)+.80: clear=false
			if not clear: continue
			var size:=rng.randf_range(.61,1.19)
			var tree:=Node3D.new()
			tree.name="PinoDeLaUmbria"
			add_child(tree)
			tree.position=Vector3(p.x,Land.raw(p.x,p.y),p.y)
			tree.rotation.y=rng.randf()*TAU
			tree.scale=Vector3.ONE*size
			pines.add_wood(tree,pines.mid_wood,true,tree.transform)
			pines.mesh_part(tree,pines.mid_crown,pines.needles)
			pines.crown_shadow(tree)
			pines.add_ground_contact(self,tree.transform)
			for mesh:GeometryInstance3D in tree.find_children("*","GeometryInstance3D",true,false):
				mesh.visibility_range_end=164.
				mesh.visibility_range_end_margin=11.
				mesh.set_meta("no_toon",true)
			trees.append(Vector3(p.x,p.y,size))
			stats.pinos+=1
			break

func register(world) -> void:
	for rock in large:
		var p:Vector2=rock.p
		var col:Dictionary=world.cols.add_col(p.x,p.y,rock.r,&"roca_afluente")
		world.cols.set_span(col,rock.y0,rock.y1)
	for tree in trees:
		world.cols.add_col_h(tree.x,tree.y,.49*tree.z,6.5*tree.z,Land.ground(tree.x,tree.y),"pino_afluente")
