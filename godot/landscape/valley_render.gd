extends Node3D
## Presentation of the approved valley. The real game still owns controls, player, HUD and sim.
const Land:=preload("res://landscape/valley_data.gd")
const Woods:=preload("res://landscape/woodland_module.gd")
const TAU_F:=TAU
var rr:=RandomNumberGenerator.new()
var G:int
var K:int
var grid:PackedFloat32Array
var xs:PackedFloat32Array
var zs:PackedFloat32Array
var spawn:=Vector2(142.,528.)
var tree_origin:=Vector3.ZERO
var tree_near:Node3D
var tree_mid:Node3D
var tree_far_active:=false
var baseline_pine:=false
var pine_shadow:Node3D
var tuned_roots:MeshInstance3D
var branch_focus:=Vector3.ZERO
var river_mesh:MeshInstance3D
var river_pine:ShaderMaterial
var river_probes:Array[ReflectionProbe]=[]
var fog_bands:Array[FogVolume]=[]
var cam:Camera3D
var gather_trees:Dictionary={}
var trail_dressing:Node3D

func install(camera:Camera3D) -> void:
	name="PaisajePlantaUno"
	position.y=-Land.WATER_LEVEL
	cam=camera
	rr.seed=925041
	xs=Land.x_axis
	zs=Land.z_axis
	grid=Land.samples
	G=xs.size()
	K=zs.size()
	build_ground()
	build_river()
	make_river_mist()
	build_pinewater_dressing()
	build_forest()
	if Land.north_sculpted and ResourceLoader.exists("res://landscape/north_grove.gd"):
		var kit: GDScript = load("res://landscape/north_grove.gd")
		if kit!=null: print("ELEMENTAL_NORTH_GROVES ",kit.build(self,Callable(self,"height")))
	add_mature_pine()
	if not OS.get_cmdline_user_args().has("--senda-base"):
		trail_dressing=preload("res://landscape/trail_dressing.gd").new()
		add_child(trail_dressing)
		var kit: GDScript = load("res://landscape/trail_kit.gd") if ResourceLoader.exists("res://landscape/trail_kit.gd") else null
		trail_dressing.make(Callable(self,"height"),kit)
		_build_trail_pines()
	update_tree_lod()
	print("ELEMENTAL_VALLEY_RENDER_READY span=",Land.SIZE," water_y=",river_mesh.global_position.y+Land.WATER_LEVEL)

func _build_trail_pines() -> void:
	var packs_near := [preload("res://landscape/assets/pine-1-near.glb"),preload("res://landscape/assets/pine-2-near.glb"),preload("res://landscape/assets/pine-3-near.glb")]
	var packs_mid := [preload("res://landscape/assets/pine-1-mid.glb"),preload("res://landscape/assets/pine-2-mid.glb"),preload("res://landscape/assets/pine-3-mid.glb")]
	var slots:=preload("res://landscape/trail_plan.gd").TRAIL_PINES
	var count:=0
	for n in range(slots.size()):
		var q:Vector2=slots[n]
		if height(q,1)>.055 or height(q)<5.0: continue
		var h:=3.6+float((n*17)%10)*.19
		var t:=Transform3D(Basis(Vector3.UP,float(n)*.92).scaled_local(Vector3(h*.93,h,h)),at(q,-.22))
		var pose:Array[Transform3D]=[t]
		# Each tree needs its own LOD center; a single center would hide close trees across a long trail.
		mesh_kit(packs_near[n%3],pose,0.,44.)
		mesh_kit(packs_mid[n%3],pose,44.,165.)
		count+=1
	print("ELEMENTAL_TRAIL_CLOSE_PINES ",count)

func apply_atmosphere(preset:int) -> void:
	for band in fog_bands: band.visible=preset==2
	for probe in river_probes: probe.size.x=124.02 if is_equal_approx(probe.size.x,124.0) else 124.0

func height(pt:Vector2, channel:int=0) -> float:
	return Land.raw(pt.x,pt.y,channel)

func at(pt:Vector2,dy:float=0.) -> Vector3:
	return Vector3(pt.x,height(pt)+dy,pt.y)

func _process(_dt:float) -> void:
	update_tree_lod()

func mesh_add(mesh:Mesh,basis:Transform3D,material:Material=null) -> MeshInstance3D:
	var i:=MeshInstance3D.new()
	i.mesh=mesh
	i.transform=basis
	i.material_override=material
	add_child(i)
	return i


func build_ground() -> void:
	var m:=ShaderMaterial.new()
	m.shader=preload("res://landscape/terrain.gdshader")
	m.set_shader_parameter("north_sculpted", Land.north_sculpted)
	m.set_shader_parameter("plunge_wet", Land.plunge_pool)
	m.set_shader_parameter("ground_tex",preload("res://landscape/assets/forest_ground_04_albedo.jpg"))
	m.set_shader_parameter("rock_tex",preload("res://landscape/assets/cliff.jpg"))
	m.set_shader_parameter("path_tex",preload("res://landscape/assets/path.jpg"))
	m.set_shader_parameter("ground_n",preload("res://landscape/assets/forest_ground_04_normal.jpg"))
	m.set_shader_parameter("path_n",preload("res://landscape/assets/ground/path-normal.jpg"))
	m.set_shader_parameter("bank_c",preload("res://landscape/assets/ground/bank-color.jpg"))
	m.set_shader_parameter("bank_n",preload("res://landscape/assets/ground/bank-normal.jpg"))
	m.set_shader_parameter("bank_arm",preload("res://landscape/assets/ground/bank-arm.jpg"))

	var chunk_count:=0
	# Smaller draw and collision AABBs; shared seams keep the exact grid positions.
	for z0 in range(0,K-1,36):
		for x0 in range(0,G-1,36):
			var z1:=mini(K-1,z0+36);var x1:=mini(G-1,x0+36)
			var st:=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for z in range(z0,z1+1):
				for x in range(x0,x1+1):
					var idx:=(z*G+x)*4
					var xl:=maxi(0,x-1); var xh:=mini(G-1,x+1)
					var zl:=maxi(0,z-1); var zh:=mini(K-1,z+1)
					var dx:=(grid[(z*G+xl)*4]-grid[(z*G+xh)*4])/(xs[xh]-xs[xl])
					var dz:=(grid[(zl*G+x)*4]-grid[(zh*G+x)*4])/(zs[zh]-zs[zl])
					st.set_normal(Vector3(dx,1.,dz).normalized())
					st.set_color(Color(grid[idx+1],grid[idx+2],grid[idx+3],1))
					st.set_uv(Vector2(xs[x],zs[z]))
					st.add_vertex(Vector3(xs[x],grid[idx],zs[z]))
			var row:=x1-x0+1
			for j in range(z1-z0):
				for i in range(x1-x0):
					var k:=j*row+i
					for q in [k,k+1,k+row,k+1,k+row+1,k+row]: st.add_index(q)
			st.generate_tangents()
			var land:=st.commit()
			mesh_add(land,Transform3D.IDENTITY,m)

			chunk_count+=1
	print("FLOOR1_GROUND tiles=",chunk_count," triangles=",(K-1)*(G-1)*2)


func river_z(x:float) -> float:
	return 275.0+21.0*sin(x*.009)+12.0*cos(x*.016)+2.5*sin(x*.058)+1.4*sin(x*.123)


func build_river() -> void:
	var w:=SurfaceTool.new()
	w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wet:=FileAccess.get_file_as_bytes("res://landscape/data/river.bin").to_float32_array()
	assert(wet.size()>100 and wet.size()%6==0)
	var level:float=Land.WATER_LEVEL
	var dry_errors:=0
	for i in range(0,wet.size(),2):
		var pt:=Vector2(wet[i],wet[i+1])
		if height(pt)>level+.096: dry_errors+=1
		w.set_normal(Vector3.UP)
		w.set_uv(pt*.032)
		w.add_vertex(Vector3(pt.x,level,pt.y))
	assert(dry_errors==0)
	print("FLOOR1_RIVER clipped_faces=",wet.size()/6," detached_edges=",dry_errors)
	river_pine=ShaderMaterial.new()
	river_pine.shader=preload("res://landscape/pinewater_water.gdshader")
	river_mesh=mesh_add(w.commit(),Transform3D.IDENTITY,river_pine)
	river_mesh.layers=2
	river_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x in [25.,382.]:
		var probe:=ReflectionProbe.new()
		probe.position=Vector3(x,7.2,river_z(x))
		probe.size=Vector3(124,15,51)
		probe.blend_distance=7.
		probe.reflection_mask=2
		probe.cull_mask=1
		probe.ambient_mode=ReflectionProbe.AMBIENT_DISABLED
		probe.max_distance=210.
		probe.intensity=.69
		add_child(probe)
		river_probes.append(probe)


func build_pinewater_dressing() -> void:
	var rock_shader:=ShaderMaterial.new()
	rock_shader.shader=preload("res://landscape/floor_rock.gdshader")
	rock_shader.set_shader_parameter("scan_color",preload("res://landscape/assets/hero-hd/color.jpg"))
	rock_shader.set_shader_parameter("sculpt_normal",preload("res://landscape/assets/hero-hd/sculpt.png"))
	rock_shader.set_shader_parameter("scan_detail_normal",preload("res://landscape/assets/hero-hd/normal.png"))
	rock_shader.set_shader_parameter("scan_rough",preload("res://landscape/assets/hero-hd/rough.jpg"))
	rock_shader.set_shader_parameter("mineral_color",preload("res://landscape/assets/cliff.jpg"))
	rock_shader.set_shader_parameter("mineral_height",preload("res://landscape/assets/rock-micro-height.jpg"))
	var rock_pack:=preload("res://landscape/assets/hero-rock-baked.glb").instantiate()
	var primary: Array[Transform3D]=[]
	for q in [Vector2(-7,13),Vector2(12,21),Vector2(56,-15),Vector2(-40,-20),Vector2(95,21)]:
		var pt:=Vector2(q.x,river_z(q.x)+q.y)
		primary.append(tran(pt,Vector3(rr.randf_range(1.9,3.8),rr.randf_range(1.5,2.4),rr.randf_range(1.9,3.4)),-.36))
	for child in rock_pack.find_children("*","MeshInstance3D",true,false):
		multimesh((child as MeshInstance3D).mesh,primary,rock_shader,true)
	rock_pack.free()
	var scans:=preload("res://landscape/assets/rock_moss_set_02/rock_moss_set_02_1k.gltf").instantiate()
	var variants := scans.find_children("*","MeshInstance3D",true,false)
	var claystone:=StandardMaterial3D.new()
	claystone.albedo_texture=preload("res://landscape/assets/cliff.jpg")
	claystone.albedo_color=Color("#b2ad91")
	claystone.uv1_triplanar=true
	claystone.uv1_world_triplanar=true
	claystone.uv1_scale=Vector3.ONE*.41
	claystone.roughness=.91
	for i in range(variants.size()):
		var placements: Array[Transform3D]=[]
		for j in range(28):
			var x:=rr.randf_range(-66.,94.)
			var side:=1. if j%2==0 else -1.
			var pt:=Vector2(x,river_z(x)+side*rr.randf_range(7.5,35.))
			if height(pt,1)>.05: continue
			var scale:=rr.randf_range(.36,1.31)
			placements.append(tran(pt,Vector3(scale*rr.randf_range(1.,1.4),scale*.86,scale),-.12))
		var scanned := variants[i] as MeshInstance3D
		var surface: Material = scanned.get_active_material(0)
		if not (surface is StandardMaterial3D) or (surface as StandardMaterial3D).albedo_texture==null: surface = claystone
		var slope_rocks:Array[Transform3D]=[]
		var anchors: Array[Vector2]=[Vector2(-166,-557),Vector2(-320,-425),Vector2(152,-327),Vector2(368,-246),Vector2(-182,207),Vector2(93,200)]
		for j in range(anchors.size()*3):
			var cluster:=anchors[(j+i)%anchors.size()]
			var p0:=cluster+Vector2(rr.randf_range(-26.,26.),rr.randf_range(-15.,16.))
			if height(p0,1)>.05: continue
			var sz:=rr.randf_range(1.6,4.0)
			slope_rocks.append(tran(p0,Vector3(sz*1.72,sz*.95,sz*1.32),-.65))
		multimesh(scanned.mesh,slope_rocks,surface,false)
		multimesh(scanned.mesh,placements,surface,true)
	scans.free()

	var plants:=ShaderMaterial.new()
	plants.shader=preload("res://landscape/woodland.gdshader")
	plants.set_shader_parameter("wind_strength",.16)
	var tufts: Array[Transform3D]=[]
	for i in range(2050):
		var x:=rr.randf_range(-78.,113.)
		var side:=1. if i%2==0 else -1.
		var pt:=Vector2(x,river_z(x)+side*rr.randf_range(9.,31.))
		if height(pt)<4.44 or height(pt,1)>.03: continue
		var patch:=sin(x*.14+sin(pt.y*.18))*sin(pt.y*.12-x*.033)
		if patch<rr.randf_range(-.52,.29): continue
		var v:=rr.randf_range(.62,1.54)
		tufts.append(tran(pt,Vector3(v,v*rr.randf_range(.8,1.5),v),-.03))
	multimesh(Woods.tuft(165,false),tufts,plants,false)
	var woods_mat:=ShaderMaterial.new()
	woods_mat.shader=preload("res://landscape/woodland.gdshader")
	var sprigs: Array=JSON.parse_string(FileAccess.get_file_as_string("res://landscape/assets/pine-crown-anchored.json"))
	for variant in [19,41,122]:
		var trees: Array[Transform3D]=[]
		for j in range(13):
			var x:=rr.randf_range(-100.,123.)
			var side:=1. if j%3==0 else -1.
			var pt:=Vector2(x,river_z(x)+side*rr.randf_range(47.,95.))
			if height(pt,1)>.015 or pt.distance_to(spawn)<60.: continue
			var sc:=rr.randf_range(.58,1.26)
			trees.append(tran(pt,Vector3(sc,sc*rr.randf_range(.79,1.34),sc),-.21))
		multimesh(Woods.tree(variant,sprigs),trees,woods_mat,true)
	var young_a: Array[Transform3D]=[]
	var young_b: Array[Transform3D]=[]
	var young_c: Array[Transform3D]=[]
	for q in [Vector2(-12,69),Vector2(-20,63),Vector2(29,65),Vector2(39,58),Vector2(-13,26),Vector2(-24,20),Vector2(-29,27),Vector2(-37,33),Vector2(-16,-23),Vector2(-21,-29),Vector2(-27,-24),Vector2(7,-24),Vector2(15,-38),Vector2(34,-28),Vector2(40,28),Vector2(51,26)]:
		var position2:=Vector2(q.x,river_z(q.x)+q.y)
		if height(position2,1)>.05: continue
		var sc:=rr.randf_range(3.2,5.9)
		var t:=tran(position2,Vector3(sc*.98,sc,sc*.98),-.27)
		if young_a.size()<=mini(young_b.size(),young_c.size()): young_a.append(t)
		elif young_b.size()<=young_c.size(): young_b.append(t)
		else: young_c.append(t)
	mesh_kit(preload("res://landscape/assets/pine-1-near.glb"),young_a,0.,45.)
	mesh_kit(preload("res://landscape/assets/pine-2-near.glb"),young_b,0.,45.)
	mesh_kit(preload("res://landscape/assets/pine-3-near.glb"),young_c,0.,45.)
	mesh_kit(preload("res://landscape/assets/pine-1-mid.glb"),young_a,45.,190.)
	mesh_kit(preload("res://landscape/assets/pine-2-mid.glb"),young_b,45.,190.)
	mesh_kit(preload("res://landscape/assets/pine-3-mid.glb"),young_c,45.,190.)
	print("FLOOR1_RIVER_DRESS grass=",tufts.size()," rock_shapes=",variants.size()+1)



func mesh_kit(pack:PackedScene,placements:Array[Transform3D],beg:float=0.,end:float=0.) -> void:
	var model:=pack.instantiate()
	var sets:Array[MultiMeshInstance3D]=[]
	for child in model.find_children("*","MeshInstance3D",true,false):
		var g:=child as MeshInstance3D
		var m:=multimesh(g.mesh,placements,null,true,beg,end)
		if m!=null: sets.append(m)
	model.free()
	for i in range(placements.size()):
		var pt:=Vector2(placements[i].origin.x,placements[i].origin.z)
		if not gather_trees.has(pt): gather_trees[pt]={"slots":[],"index":-1,"removed":false}
		var item:Dictionary=gather_trees[pt]
		for set in sets:
			var local:=placements[i]
			local.origin-=set.position
			item.slots.append([set.multimesh,i,local])

func register_gatherables(world) -> void:
	for pt:Vector2 in gather_trees:
		var y:=Land.ground(pt.x,pt.y)
		var data:Dictionary=gather_trees[pt]
		var i:int=world.trees.size()
		data.index=i
		var body:Dictionary=world.cols.add_col_h(pt.x,pt.y,.41,5.75,y,"tree",i)
		world.trees.append({"x":pt.x,"z":pt.y,"h":y,"s":1.0,"hp":4,"removed":false,
			"col":body,"k":0,"sy":1.0,"rot":0.0,"sn":0.0,"c":Color.WHITE})

	if trail_dressing!=null: trail_dressing.register_stones(world)

func sync_gatherables(world) -> void:
	for data:Dictionary in gather_trees.values():
		var i:int=data.index
		if i<0: continue
		var removed:bool=world.trees[i].removed
		if removed==bool(data.removed): continue
		data.removed=removed
		for row:Array in data.slots:
			var mm:MultiMesh=row[0]
			var t:Transform3D=row[2]
			if removed: t.basis=Basis.IDENTITY.scaled(Vector3.ZERO)
			mm.set_instance_transform(row[1],t)

func far_tree(seed:int) -> ArrayMesh:
	# Two swept irregular rings per branch tier, rather than cones/cards.
	var r:=RandomNumberGenerator.new()
	r.seed=seed
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(5):
		var base:=3.6+float(row)*1.95
		var radius:=lerpf(2.42,.61,float(row)/4.)
		var offset:=Vector2(r.randf_range(-.41,.41),r.randf_range(-.41,.41))
		var low:Array[Vector3]=[]
		var mid:Array[Vector3]=[]
		var top:=Vector3(offset.x,base+3.46,offset.y)
		for j in range(8):
			var angle:=(float(j)+row*.31)*TAU/8.
			var xy:=Vector2(cos(angle),sin(angle))
			var outer:=radius*r.randf_range(.62,1.35)
			var inner:=radius*r.randf_range(.51,.85)
			low.append(Vector3(offset.x+xy.x*outer,base+r.randf_range(-.55,.22),offset.y+xy.y*outer))
			mid.append(Vector3(offset.x+xy.x*inner,base+1.70+r.randf_range(-.23,.33),offset.y+xy.y*inner))
		for j in range(8):
			var k:=(j+1)%8
			for v in [low[j],mid[j],low[k],low[k],mid[j],mid[k],mid[j],top,mid[k],low[k],Vector3(offset.x,base+.24,offset.y),low[j]]:
				st.set_uv(Vector2(1.,.55))
				st.add_vertex(v)
	var radius0:=.23
	for j in range(6):
		var q:=Vector3(cos(j*TAU/6.)*radius0,0.,sin(j*TAU/6.)*radius0)
		var d:=Vector3(cos((j+1)*TAU/6.)*radius0,0.,sin((j+1)*TAU/6.)*radius0)
		for v in [q,Vector3(.1,10.5,0.),d]:
			st.set_uv(Vector2(0.,.55))
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func multimesh(m:Mesh,transforms:Array[Transform3D],material:Material,shadows:bool,beg:float=0.,end:float=0.) -> MultiMeshInstance3D:
	if transforms.is_empty(): return null
	var n:=MultiMeshInstance3D.new()
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=m
	mm.instance_count=transforms.size()
	var anchor:=Vector3.ZERO
	for t in transforms: anchor+=t.origin
	anchor/=float(transforms.size())
	for i in range(transforms.size()):
		var t:=transforms[i]
		t.origin-=anchor
		mm.set_instance_transform(i,t)
	n.position=anchor
	n.visibility_range_begin=beg
	n.visibility_range_end=end
	n.multimesh=mm
	n.material_override=material
	if not shadows: n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n


func tran(pt:Vector2,s:Vector3,dy:float=0.) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,rr.randf()*TAU).scaled(s),at(pt,dy))


func build_forest() -> void:
	var m:=ShaderMaterial.new()
	m.shader=preload("res://landscape/woodland.gdshader")
	var distant:=[far_tree(891),far_tree(751),far_tree(694)]
	var sprigs: Array=JSON.parse_string(FileAccess.get_file_as_string("res://landscape/assets/pine-crown-anchored.json"))
	var groups: Array[Vector3]=[Vector3(-405,59,138),Vector3(-530,108,155),Vector3(-642,-70,135),Vector3(-455,-205,101),Vector3(-278,120,110),Vector3(-143,220,90),Vector3(-210,353,128),Vector3(121,228,108),Vector3(332,136,135),Vector3(619,3,155),Vector3(608,-248,94),Vector3(225,-244,98),Vector3(-115,-278,95),Vector3(80,-115,144),Vector3(-264,-379,90),Vector3(71,-382,102),Vector3(262,-260,92),Vector3(-80,365,73)]
	var near: Array[Transform3D]=[]
	for a in groups:
		var batch_a: Array[Transform3D]=[]
		var batch_b: Array[Transform3D]=[]
		var batch_c: Array[Transform3D]=[]
		for j in range(84):
			var r:=sqrt(rr.randf())*a.z
			var angle:=rr.randf()*TAU
			var pt:=Vector2(a.x+cos(angle)*r,a.y+sin(angle)*r)
			if height(pt)<7.2 or height(pt,1)>.05: continue
			if not OS.get_cmdline_user_args().has("--senda-base"):
				var protected:=false
				for p0:Vector2 in preload("res://landscape/trail_plan.gd").TRAIL_PINES:
					if p0.distance_squared_to(pt)<24.*24.:
						protected=true
						break
				if protected: continue
			if Land.north_sculpted and ResourceLoader.exists("res://landscape/north_grove.gd") and pt.x > -440. and pt.x < 430. and pt.y > -545. and pt.y < -130.: continue
			if pt.distance_to(spawn)<37 or pt.distance_to(Vector2(339,379))<46: continue
			if height(pt,3)>.91: continue
			# Leave recognizable crags and open gullies instead of a uniform scatter.
			var patch:=sin(pt.x*.043+sin(pt.y*.036))*sin(pt.y*.029-pt.x*.017)
			if patch<-.42 and j%5!=0: continue
			var sc:=rr.randf_range(.47,1.12)
			var t:=tran(pt,Vector3(sc,sc*rr.randf_range(.72,1.34),sc),-.30)
			if j%14==0 and near.size()<78: near.append(t)
			elif j%3==0: batch_a.append(t)
			elif j%3==1: batch_b.append(t)
			else: batch_c.append(t)
		multimesh(distant[0],batch_a,m,false)
		multimesh(distant[1],batch_b,m,false)
		multimesh(distant[2],batch_c,m,false)
	multimesh(Woods.tree(14,sprigs),near,m,true)
	var blades:=ShaderMaterial.new()
	blades.shader=preload("res://landscape/woodland.gdshader")
	blades.set_shader_parameter("wind_strength",.16)
	var tufts: Array[Transform3D]=[]
	for j in range(1250):
		var pt:=Vector2(rr.randf_range(89,188),rr.randf_range(446,565))
		if height(pt,1)>.016 or pt.distance_to(spawn)<12: continue
		var sc:=rr.randf_range(.68,1.7)
		tufts.append(tran(pt,Vector3.ONE*sc,-.036))
	multimesh(Woods.tuft(81,false),tufts,blades,false)


func add_mature_pine() -> void:
	tree_origin = at(Vector2(-23.,river_z(-23.)+29.),-.06)
	tree_near = preload("res://landscape/assets/mature-pine-near.glb").instantiate() as Node3D
	tree_mid = preload("res://landscape/assets/mature-pine-mid.glb").instantiate() as Node3D
	tree_near.name = "MaturePine_Close"
	tree_mid.name = "MaturePine_Distance"
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://landscape/pine_branch_bark.gdshader")
	wood.set_shader_parameter("bark_color",preload("res://landscape/assets/mature-pine-near_bark-color.jpg"))
	wood.set_shader_parameter("bark_rough",preload("res://landscape/assets/mature-pine-near_bark-rough.png"))
	for tree in [tree_near,tree_mid]:
		add_child(tree)
		tree.position = tree_origin
		tree.rotation.y = .64
		if not baseline_pine:
			tree.position.y -= .13
			for m in tree.find_children("*","MeshInstance3D",true,false):
				var geo := m as MeshInstance3D
				if String(geo.name).to_lower().replace("_","").replace(" ","").contains("visibleroot"):
					print("SOURCE_ROOT_HIDDEN ",geo.name)
					geo.hide()
				if geo.mesh != null and geo.mesh.get_surface_count()>0:
					var authored_material := geo.mesh.surface_get_material(0)
					if authored_material != null and "pine_tree_01_twig" in authored_material.resource_name:
						geo.hide()
						print("PINE_FLAT_SOURCE_REPLACED ",geo.name)
					elif tree == tree_near and authored_material != null and ("pine_tree_01_bark" in authored_material.resource_name or "dead_branches" in authored_material.resource_name):
						geo.material_override = wood
						print("PINE_BARK_NO_STRETCH ",geo.name)
				geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not baseline_pine:
		add_grounded_roots()
		add_shadow_proxy()
	force_tree_lod(false)
	add_canopy_detail()
	print("PINE_VARIANT ", "V8" if baseline_pine else "V9")


func root_vertex(st: SurfaceTool,p: Vector3,u: float,v: float,tint: Color) -> void:
	st.set_uv(Vector2(u,v))
	st.set_color(tint)
	st.add_vertex(p)


func root_section(t:float,j:int,k:int,a:float,len_m:float,girth:float) -> Vector3:
	var d := Vector3(cos(a),0,sin(a))
	var u := Vector3(-d.z,0,d.x)
	var pt := tree_origin+d*(.18+len_m*t)+u*sin(t*3.1)*(.13+.05*(j%3))
	var surface := height(Vector2(pt.x,pt.z))
	var h_start := tree_origin.y+.47+float(j%3)*.035
	var upper := surface+maxf(.11,h_start-surface)*pow(1.-t,4.4)-.075*smoothstep(.18,.84,t)
	var r := .012+girth*pow(1.-t,1.67)
	var theta := float(k)*TAU_F/10.0
	pt.y = upper+sin(theta)*r*.62
	return pt+u*cos(theta)*r*(.94+.10*cos(theta*3.+t*4.+j))


func add_grounded_roots() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var angles := [.16,1.07,1.97,2.77,3.54,4.27,5.17,5.81]
	var spans := [1.32,1.12,1.42,.77,1.68,.90,1.33,.79]
	for j in range(angles.size()):
		var len_m := float(spans[j])
		var a := float(angles[j])
		var r := .082+.032*float(j%3)
		for i in range(12):
			var t0 := float(i)/12.
			var t1 := float(i+1)/12.
			var col0 := Color("#d0c0a9").lerp(Color("#806e56"),smoothstep(.21,1.,t0)*.62)
			var col1 := Color("#d0c0a9").lerp(Color("#806e56"),smoothstep(.21,1.,t1)*.62)
			for k in range(10):
				var u0 := float(k)/10.
				var u1 := float(k+1)/10.
				var p0 := root_section(t0,j,k,a,len_m,r)
				var p1 := root_section(t0,j,k+1,a,len_m,r)
				var p2 := root_section(t1,j,k,a,len_m,r)
				var p3 := root_section(t1,j,k+1,a,len_m,r)
				root_vertex(st,p0,u0,t0*len_m*1.8,col0)
				root_vertex(st,p1,u1,t0*len_m*1.8,col0)
				root_vertex(st,p2,u0,t1*len_m*1.8,col1)
				root_vertex(st,p1,u1,t0*len_m*1.8,col0)
				root_vertex(st,p3,u1,t1*len_m*1.8,col1)
				root_vertex(st,p2,u0,t1*len_m*1.8,col1)
	st.index()
	st.generate_normals()
	st.generate_tangents()
	var bark := StandardMaterial3D.new()
	bark.albedo_texture = preload("res://landscape/assets/mature-pine-near_bark-color.jpg")
	bark.normal_enabled = true
	bark.normal_texture = preload("res://landscape/assets/mature-pine-near_bark-normal.jpg")
	bark.normal_scale = .68
	bark.roughness = .86
	bark.albedo_color = Color("#c1b6a2")
	bark.cull_mode = BaseMaterial3D.CULL_DISABLED
	bark.vertex_color_use_as_albedo = true
	tuned_roots = mesh_add(st.commit(),Transform3D.IDENTITY,bark)
	tuned_roots.name = "Raices_encajadas"
	tuned_roots.visibility_range_end = 62.0
	print("PINE_ROOTS_GROUNDED ",angles.size())


func add_shadow_proxy() -> void:
	pine_shadow = preload("res://landscape/assets/mature-pine-mid.glb").instantiate() as Node3D
	add_child(pine_shadow)
	pine_shadow.name = "Pine_shadow_only"
	pine_shadow.position = tree_origin-Vector3.UP*.13
	pine_shadow.rotation.y = .64
	for m in pine_shadow.find_children("*","MeshInstance3D",true,false):
		var g := m as MeshInstance3D
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if String(g.name).to_lower().replace("_","").replace(" ","").contains("visibleroot"): g.hide()


func pine_needle_vertex(st: SurfaceTool, pos: Vector3, uv: Vector2, c: Color) -> void:
	st.set_uv(uv)
	st.set_color(c)
	st.add_vertex(pos)


func needle_frustum(st: SurfaceTool, start: Vector3, bend: Vector3, tip: Vector3, radius: float, color: Color) -> void:
	var axis := (tip-start).normalized()
	var along := axis.cross(Vector3.UP).normalized()
	if along.length_squared()<.2: along = axis.cross(Vector3.RIGHT).normalized()
	var outward := axis.cross(along).normalized()
	var r0: Array[Vector3] = []
	var r1: Array[Vector3] = []
	for k in range(3):
		var theta := float(k)*TAU_F/3.
		var r := along*cos(theta)+outward*sin(theta)
		r0.append(start+r*radius)
		r1.append(bend+r*radius*.68)
	var root_uv := Vector2(0,0)
	var mid_uv := Vector2(0,.52)
	var tip_uv := Vector2(0,1)
	for k in range(3):
		var next := (k+1)%3
		pine_needle_vertex(st,r0[k],root_uv,color)
		pine_needle_vertex(st,r1[k],mid_uv,color)
		pine_needle_vertex(st,r0[next],root_uv,color)
		pine_needle_vertex(st,r0[next],root_uv,color)
		pine_needle_vertex(st,r1[k],mid_uv,color)
		pine_needle_vertex(st,r1[next],mid_uv,color)
		pine_needle_vertex(st,r1[k],mid_uv,color)
		pine_needle_vertex(st,tip,tip_uv,color)
		pine_needle_vertex(st,r1[next],mid_uv,color)
	for k in range(3): pine_needle_vertex(st,r0[2-k],root_uv,color)


func add_canopy_detail() -> void:
	var points: Array = JSON.parse_string(FileAccess.get_file_as_string("res://landscape/assets/pine-crown-anchored.json"))
	var rr := RandomNumberGenerator.new()
	rr.seed = 493957
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var focus_error := INF
	var needle_count := 0
	var twig_count := 0
	for row in points:
		var center_pt := Vector3(row[0],row[1],row[2])
		var branch_start := Vector3(row[3],row[4],row[5])
		var out := Vector3(center_pt.x,0,center_pt.z).normalized()
		var lateral := Vector3(-out.z,0,out.x)
		var focus_cost := center_pt.distance_squared_to(Vector3(1.7,8.0,1.05))
		if focus_cost < focus_error:
			branch_focus = center_pt
			focus_error = focus_cost
		for j in range(7):
			var root := center_pt+out*rr.randf_range(-.19,.23)+lateral*rr.randf_range(-.13,.14)+Vector3.UP*rr.randf_range(-.12,.13)
			var shoot_end := root+out*rr.randf_range(.15,.26)+Vector3.UP*rr.randf_range(.033,.13)
			var shoot_axis := (shoot_end-root).normalized()
			var twig_knee := branch_start.lerp(root,.72)-Vector3.UP*.018
			needle_frustum(st,branch_start,twig_knee,shoot_end,.006,Color("#6b5940"))
			twig_count += 1
			for k in range(7):
				var t := float(k)/6.
				var direction := -1. if k%2==0 else 1.
				var attach := root.lerp(shoot_end,t*.92)
				var d := (shoot_axis*.57+lateral*(direction*rr.randf_range(.48,.83))+Vector3.UP*rr.randf_range(.12,.77)).normalized()
				var lng := rr.randf_range(.08,.188)
				var tint := Color("#334326").lerp(Color("#5d6941"),rr.randf())
				needle_frustum(st,attach,attach+d*lng*.53,attach+d*lng+Vector3.UP*lng*.17,rr.randf_range(.0020,.0044),tint)
				needle_count += 1
	st.index()
	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://landscape/pine_needles.gdshader")
	var n := mesh_add(st.commit(),Transform3D.IDENTITY,mat)
	n.name = "CopaAgujasVolumetricas"
	n.position = tree_origin
	n.rotation.y = .64
	n.visibility_range_end = 145.0
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("PINE_SOLID_NEEDLES ",needle_count," TWIGS ",twig_count," TRIANGLES ",(needle_count+twig_count)*10)



func force_tree_lod(far:bool) -> void:
	tree_far_active=far
	tree_near.visible=not far
	tree_mid.visible=far


func update_tree_lod() -> void:
	if cam==null: return
	var range_m:=to_local(cam.global_position).distance_to(tree_origin+Vector3.UP*5.)
	if tree_far_active and range_m<42.: force_tree_lod(false)
	if not tree_far_active and range_m>49.: force_tree_lod(true)


func make_river_mist() -> void:
	for x in [-88.,-57.,-25.,8.,42.,75.,106.]:
		var f:=FogVolume.new()
		f.shape=RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		f.position=Vector3(x,5.1,river_z(x))
		f.size=Vector3(40.,4.7,23.2)
		var m:=FogMaterial.new()
		m.density=.019
		m.albedo=Color("#c8c0ad")
		m.edge_fade=.62
		f.material=m
		add_child(f)
		fog_bands.append(f)
