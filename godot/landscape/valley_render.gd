extends Node3D
## Presentación del valle. El juego gestiona los controles, el personaje, el HUD y la simulación.
const Land:=preload("res://landscape/valley_data.gd")
const Tributary:=preload("res://landscape/valley_tributary.gd")
const Coast:=preload("res://landscape/valley_coast.gd")
const LevanteTrail:=preload("res://landscape/valley_coast_trail.gd")
const LevanteSigns:=preload("res://landscape/valley_coast_signs.gd")
const LevanteShelter:=preload("res://landscape/valley_trail_shelter.gd")
const WoodlandCrow:=preload("res://landscape/valley_woodland_crow.gd")
const CreekLandmark:=preload("res://landscape/valley_creek_landmark.gd")
const CreekEcology:=preload("res://landscape/valley_creek_ecology.gd")
const WestMark:=preload("res://landscape/valley_west_wayfinding.gd")
const HighlandIbex:=preload("res://landscape/valley_highland_ibex.gd")
const LevanteEstuary:=preload("res://landscape/valley_estuary_dressing.gd")
const Woods:=preload("res://landscape/woodland_module.gd")
const Pine:=preload("res://landscape/foliage_pine.gd")
const ForestPlan:=preload("res://landscape/forest_plan.gd")
const Flora:=preload("res://landscape/foliage_placement.gd")
var pines:=Pine.new()
var flora:Flora
var meadow_grass:Node3D
var ecology:Node3D
var flora_world:RefCounted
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
var tuned_canopy:MeshInstance3D
var river_mesh:MeshInstance3D
var tributary_mesh:MeshInstance3D
var lake_mesh:MeshInstance3D
var lake_banks:Node3D
var east_coast:Node3D
var coast_signs:Node3D
var trail_shelter:Node3D
var creek_landmark:Node3D
var creek_ecology:Node3D
var crow_animator:AnimationPlayer
var crow_near:=false
var bird_flights:Array[Node3D]=[]
var estuary_dressing:Node3D
var highland_dressing:Node3D
var ground_material:ShaderMaterial
var tributary_banks:Node3D
var den_pines:Array[Vector3]=[]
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
	if Tributary.enabled():
		tributary_mesh=Tributary.install(self,xs,zs,grid,Land.WATER_LEVEL)
	if Coast.enabled(): east_coast=Coast.install(self,xs,zs,grid,Land.WATER_LEVEL,ground_material)
	if Land.Lake.enabled(): lake_mesh=Land.Lake.install(self,xs,zs,grid)
	make_river_mist()
	build_pinewater_dressing()
	if not OS.get_cmdline_user_args().has("--cueva-oso-base"):
		build_den_edge()
	var baseline_flora:=OS.get_cmdline_user_args().has("--flora-base")
	if baseline_flora: build_meadow_grass()
	add_mature_pine()
	if not OS.get_cmdline_user_args().has("--senda-base"):
		trail_dressing=preload("res://landscape/trail_dressing.gd").new()
		add_child(trail_dressing)
		var kit: GDScript = load("res://landscape/trail_kit.gd") if ResourceLoader.exists("res://landscape/trail_kit.gd") else null
		trail_dressing.make(Callable(self,"height"),kit)
	if not baseline_flora:
		flora=Flora.new()
		add_child(flora)
		flora.install(pines,self)
		if not OS.get_cmdline_user_args().has("--hierba-base"):
			meadow_grass=preload("res://landscape/valley_grassland.gd").new()
			add_child(meadow_grass)
			meadow_grass.install(self,flora.wind)
		if not OS.get_cmdline_user_args().has("--cobertura-base"):
			ecology=preload("res://landscape/valley_ecology.gd").new()
			add_child(ecology)
			ecology.install(pines,self,flora)
	if tributary_mesh!=null and not baseline_flora and not OS.get_cmdline_user_args().has("--orillas-afluente-base"):
		tributary_banks=preload("res://landscape/valley_tributary_banks.gd").new()
		add_child(tributary_banks)
		tributary_banks.install(self,pines,flora.wind)
	if lake_mesh!=null and flora!=null:
		lake_banks=preload("res://landscape/valley_lake_banks.gd").new()
		add_child(lake_banks)
		lake_banks.install(self,pines,flora.wind)
	if east_coast!=null and LevanteTrail.enabled(): coast_signs=LevanteSigns.install(self)
	if east_coast!=null and flora!=null and LevanteEstuary.enabled():
		estuary_dressing=LevanteEstuary.new()
		add_child(estuary_dressing)
		estuary_dressing.install(self,flora.wind)
	if flora!=null and Land.Highland.enabled():
		highland_dressing=preload("res://landscape/valley_highland_dressing.gd").new()
		add_child(highland_dressing)
		highland_dressing.install(self,pines,flora.wind)
	HighlandIbex.install(self)
	if LevanteTrail.enabled():
		trail_shelter=LevanteShelter.install(self)
		_collect_bird_flight(trail_shelter)
	creek_landmark=CreekLandmark.install(self)
	creek_ecology=CreekEcology.install(self)
	if trail_dressing!=null:
		var crow:Node3D=WoodlandCrow.install(self)
		if crow!=null and crow.has_meta("corneja_anim"): crow_animator=crow.get_meta("corneja_anim")
		_collect_bird_flight(crow)
	update_tree_lod()
	print("ELEMENTAL_VALLEY_RENDER_READY span=",Land.SIZE," water_y=",river_mesh.global_position.y+Land.WATER_LEVEL)

func apply_atmosphere(preset:int) -> void:
	for band in fog_bands: band.visible=preset==2
	for probe in river_probes: probe.size.x=124.02 if is_equal_approx(probe.size.x,124.0) else 124.0

func height(pt:Vector2, channel:int=0) -> float:
	return Land.raw(pt.x,pt.y,channel)

func at(pt:Vector2,dy:float=0.) -> Vector3:
	return Vector3(pt.x,height(pt)+dy,pt.y)

func _collect_bird_flight(host:Node3D) -> void:
	if host==null or not host.has_meta("bird_flight"): return
	var flight:=host.get_meta("bird_flight") as Node3D
	if flight!=null and flight.has_method(&"tick_view") and flight not in bird_flights:
		bird_flights.append(flight)

func _advance_bird_flights(dt:float) -> void:
	if bird_flights.is_empty(): return
	var active:=false
	var player_at:=Vector3.ZERO
	if flora_world!=null and flora_world.P!=null:
		var actor=flora_world.P
		active=is_visible_in_tree() and flora_world.playing and actor.dead<=0.
		player_at=actor.pos
	for flight:Node3D in bird_flights:
		if is_instance_valid(flight): flight.call(&"tick_view",player_at,active,dt)

func _process(dt:float) -> void:
	_advance_bird_flights(dt)
	if crow_animator!=null and cam!=null:
		var range_m:=33.5 if crow_near else 27.5
		var pt:=Vector2(cam.global_position.x,cam.global_position.z)
		var close:=visible and pt.distance_squared_to(WoodlandCrow.SITE)<range_m*range_m
		if close!=crow_near:
			crow_animator.active=close
			crow_near=close
	update_tree_lod()
	if flora!=null:
		flora.update_lod()
		if flora_world==null:
			flora.wind.advance(dt,Vector3.ZERO,false)
		else:
			var p=flora_world.P
			flora.wind.advance(dt,p.pos,flora_world.playing and p.on_ground and not p.fly and not p.swim and p.dead<=0.)

func mesh_add(mesh:Mesh,basis:Transform3D,material:Material=null) -> MeshInstance3D:
	var i:=MeshInstance3D.new()
	i.mesh=mesh
	i.transform=basis
	i.material_override=material
	add_child(i)
	return i


func build_ground() -> void:
	var m:=ShaderMaterial.new()
	ground_material=m
	m.shader=preload("res://landscape/terrain.gdshader")
	LevanteTrail.bind(m)
	m.set_shader_parameter("grassy_valley",not OS.get_cmdline_user_args().has("--hierba-base") and not OS.get_cmdline_user_args().has("--flora-base"))
	var args:=OS.get_cmdline_user_args()
	m.set_shader_parameter("meadow_floor_detail",not args.has("--suelo-valle-base") and not args.has("--hierba-base") and not args.has("--hierba-estilo-base") and not args.has("--flora-base"))
	m.set_shader_parameter("forage_moss_layer",not args.has("--hierba-densa-base"))
	m.set_shader_parameter("bear_den_blend",not args.has("--cueva-oso-base"))
	m.set_shader_parameter("bear_den_site",Land.DenMountain.SITE)
	m.set_shader_parameter("east_coast",Coast.enabled())
	m.set_shader_parameter("north_sculpted", Land.north_sculpted)
	m.set_shader_parameter("far_mountains", not args.has("--montes-base")) # montañas de lejos (terrain.gdshader)
	m.set_shader_parameter("plunge_wet", Land.plunge_pool)
	if Land.ravine_polished():
		m.set_shader_parameter("ravine_polished",true)
		m.set_shader_parameter("ravine_route",PackedVector2Array(preload("res://landscape/ravine_plan.gd").ROUTE))
	m.set_shader_parameter("ground_tex",preload("res://landscape/assets/forest_ground_04_albedo.jpg"))
	m.set_shader_parameter("rock_tex",preload("res://landscape/assets/cliff.jpg"))
	m.set_shader_parameter("path_tex",preload("res://landscape/assets/path.jpg"))
	m.set_shader_parameter("ground_n",preload("res://landscape/assets/forest_ground_04_normal.jpg"))
	m.set_shader_parameter("path_n",preload("res://landscape/assets/ground/path-normal.jpg"))
	m.set_shader_parameter("bank_c",preload("res://landscape/assets/ground/bank-color.jpg"))
	m.set_shader_parameter("bank_n",preload("res://landscape/assets/ground/bank-normal.jpg"))
	m.set_shader_parameter("bank_arm",preload("res://landscape/assets/ground/bank-arm.jpg"))

	var chunk_count:=0
	var forest_mask := ForestPlan.enabled()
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
					var canopy_ground := 0.
					if forest_mask and grid[idx]>Land.WATER_LEVEL+.35:
						canopy_ground = ForestPlan.cover(Vector2(xs[x],zs[z]))*(1.-smoothstep(.15,.55,grid[idx+2]))
					st.set_color(Color(grid[idx+1],grid[idx+2],grid[idx+3],canopy_ground))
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
		var scan_regions:=PackedInt32Array()
		var slope:=preload("res://landscape/valley_slope_scans.gd")
		for j in range(slope.ANCHORS.size()*3):
			var region:int=(j+i)%slope.ANCHORS.size()
			var cluster:Vector2=slope.ANCHORS[region]
			var p0:=cluster+Vector2(rr.randf_range(-26.,26.),rr.randf_range(-15.,16.))
			if height(p0,1)>.05: continue
			var sz:=rr.randf_range(1.6,4.0)
			slope_rocks.append(tran(p0,Vector3(sz*1.72,sz*.95,sz*1.32),-.65))
			scan_regions.append(region)
		slope.add(self,scanned.mesh,slope_rocks,scan_regions,surface,i)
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
	print("FLOOR1_RIVER_DRESS grass=",tufts.size()," rock_shapes=",variants.size()+1)



func build_den_edge() -> void:
	for marks:Vector3 in [Vector3(366.9,-268.4,1.21),Vector3(412.6,-281.4,.94),Vector3(405.3,-306.5,1.15)]:
		var tree:=Node3D.new()
		tree.name="PinoDeLaUmbria"
		add_child(tree)
		tree.position=at(Vector2(marks.x,marks.y),-.04)
		tree.rotation.y=marks.z*2.7
		tree.scale=Vector3.ONE*marks.z
		pines.add_wood(tree,pines.close_wood,true,tree.transform)
		pines.mesh_part(tree,pines.close_crown,pines.needles)
		pines.crown_shadow(tree)
		pines.add_ground_contact(self,tree.transform)
		for mesh:GeometryInstance3D in tree.find_children("*","GeometryInstance3D",true,false):
			mesh.visibility_range_end=145.
			mesh.visibility_range_end_margin=12.
			mesh.set_meta("no_toon",true)
		den_pines.append(marks)

func register_gatherables(world) -> void:
	flora_world=world
	CreekLandmark.register(creek_landmark,world)
	WoodlandCrow.register(self,world)
	if trail_shelter!=null: LevanteShelter.register(trail_shelter,world)
	if lake_banks!=null: lake_banks.register(world)
	if tributary_banks!=null: tributary_banks.register(world)
	if highland_dressing!=null: highland_dressing.register(world)
	if estuary_dressing!=null: estuary_dressing.register_solids(world)
	for marks:Vector3 in den_pines:
		var y:=Land.ground(marks.x,marks.y)
		world.cols.add_col_h(marks.x,marks.y,.55*marks.z,8.*marks.z,y,"valley_den_tree")
	for pt:Vector2 in gather_trees:
		var y:=Land.ground(pt.x,pt.y)
		var data:Dictionary=gather_trees[pt]
		var i:int=world.trees.size()
		data.index=i
		var body:Dictionary=world.cols.add_col_h(pt.x,pt.y,.41,5.75,y,"tree",i)
		world.trees.append({"x":pt.x,"z":pt.y,"h":y,"s":1.0,"hp":4,"removed":false,
			"col":body,"k":0,"sy":1.0,"rot":0.0,"sn":0.0,"c":Color.WHITE})

	if trail_dressing!=null: trail_dressing.register_stones(world)
	if flora!=null:
		flora.register_trunks(world)
	WestMark.install(self, world)

func sync_gatherables(world) -> void:
	for data:Dictionary in gather_trees.values():
		var i:int=data.index
		if i<0: continue
		var removed:bool=world.trees[i].removed
		if removed==bool(data.removed): continue
		data.removed=removed
		for node:Node3D in data.nodes:
			node.visible=not removed
		force_tree_lod(tree_far_active)


func multimesh(m:Mesh,transforms:Array[Transform3D],material:Material,shadows:bool,beg:float=0.,end:float=0.,parent:Node3D=self) -> MultiMeshInstance3D:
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
	parent.add_child(n)
	return n


func tran(pt:Vector2,s:Vector3,dy:float=0.) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,rr.randf()*TAU).scaled(s),at(pt,dy))


func build_meadow_grass() -> void:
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
	tree_origin=at(Vector2(-23.,river_z(-23.)+29.),-.06)
	tree_near=Node3D.new()
	tree_mid=Node3D.new()
	tree_near.name="MaturePine_Close"
	tree_mid.name="MaturePine_Distance"
	for tree in [tree_near,tree_mid]:
		add_child(tree)
		tree.position=tree_origin
		tree.rotation.y=.64
	var pose:=tree_near.transform
	pines.add_wood(tree_near,pines.close_wood,true,pose)
	pines.add_wood(tree_mid,pines.mid_wood,false,pose)
	pines.mesh_part(tree_mid,pines.mid_crown,pines.needles)
	tuned_canopy=pines.mesh_part(tree_near,pines.close_crown,pines.needles)
	tuned_canopy.name="CopaAgujasVolumetricas"
	var contact:=pines.add_ground_contact(self,pose)
	var shadow:=pines.crown_shadow(tree_near)
	var coordinate:=Vector2(tree_origin.x,tree_origin.z)
	var nodes:Array[Node3D]=[tuned_canopy,contact,shadow]
	gather_trees[coordinate]={"nodes":nodes,"index":-1,"removed":false}
	force_tree_lod(false)


func force_tree_lod(far:bool) -> void:
	tree_far_active=far
	var entry:Dictionary=gather_trees.get(Vector2(tree_origin.x,tree_origin.z),{})
	var removed:bool=entry.get("removed",false)
	tree_near.visible=not far and not removed
	tree_mid.visible=far and not removed


func update_tree_lod() -> void:
	if cam==null: return
	var active:=get_viewport().get_camera_3d()
	if active==null: active=cam
	var range_m:=to_local(active.global_position).distance_to(tree_origin+Vector3.UP*5.)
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
