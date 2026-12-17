extends Node3D
## Tapiz de hierba fina: sólo cerca, bajo las matas altas. No modifica la colisión del suelo.
const Land:=preload("res://landscape/valley_data.gd")
const Forest:=preload("res://landscape/forest_plan.gd")
const Ground:=preload("res://landscape/foliage_ground.gd")
const GrassScript:="res://landscape/valley_grassland.gd"
const CELL:=11.5
const STEPS:=29
const RANGE:=23.
const FADE:=4.
const DENSE_STEPS:=38
const DENSE_CAP:=690
const DENSE_WORK:=220
const DENSE_RANGE:=22.
const DENSE_FADE:=0.
const Levante:=preload("res://landscape/valley_coast_trail.gd")
const Coast:=preload("res://landscape/valley_coast.gd")
var valley:Node3D
var scatter:GDScript
var mesh:Mesh
var dense_mesh:Mesh
var painted_floor:=false
var material:ShaderMaterial
var dense_material:ShaderMaterial
var forest_on:=true
var current:=Vector2i(32000,32000)
var pending:Array[Vector2i]=[]
var tiles:Dictionary={}
var near_pending:Array[Vector2i]=[]
var near_tiles:Dictionary={}
var next_near:=false
var active_dense:ForagePlan

class ForagePlan:
	var key:Vector2i
	var grass:GDScript
	var forest:bool
	var colony:bool
	var fast:bool
	var bottom:Vector2
	var offset:int
	var index:=0
	var rng:=RandomNumberGenerator.new()
	var taken:Dictionary={}
	var poses:Array[Transform3D]=[]

func install(parent_valley:Node3D,wind) -> void:
	name="TapizBajo"
	valley=parent_valley
	scatter=load(GrassScript)
	forest_on=Forest.enabled()
	mesh=small_grass()
	painted_floor=dense_enabled()
	material=wind.material(1.02)
	material.set_shader_parameter("grass_detail",1.0)
	if painted_floor:
		dense_mesh=forage_grass()
		dense_material=wind.material(1.02)
		dense_material.set_shader_parameter("grass_detail",1.0)
		dense_material.set_shader_parameter("dense_groundcover_fade",true)

static func key_at(p:Vector2) -> Vector2i:
	return Vector2i(floori(p.x/CELL),floori(p.y/CELL))

func _process(_dt:float) -> void:
	var cam:=get_viewport().get_camera_3d()
	if cam==null: return
	center_on(cam)
	if (active_dense!=null or not near_pending.is_empty()) and (next_near or pending.is_empty()):
		stream_dense()
	elif not pending.is_empty():
		build(pending.pop_front())
	next_near=not next_near

func center_on(cam:Camera3D) -> void:
	var p:=to_local(cam.global_position)
	var center:=key_at(Vector2(p.x,p.z))
	if center==current: return
	current=center
	pending.clear()
	near_pending.clear()
	if active_dense!=null and active_dense.key.distance_squared_to(center)>5.: active_dense=null
	for key:Vector2i in near_tiles.keys():
		var delta:=key-center
		if delta.length_squared()>8:
			if is_instance_valid(near_tiles[key]): near_tiles[key].queue_free()
			near_tiles.erase(key)
	for key:Vector2i in tiles.keys():
		var delta:=key-center
		if maxi(absi(delta.x),absi(delta.y))>4:
			if is_instance_valid(tiles[key]): tiles[key].queue_free()
			tiles.erase(key)
	for dz in range(-3,4):
		for dx in range(-3,4):
			if dx*dx+dz*dz>13: continue
			var key:=center+Vector2i(dx,dz)
			if not tiles.has(key): pending.append(key)
			if painted_floor and dx*dx+dz*dz<=5 and not near_tiles.has(key):
				if active_dense==null or active_dense.key!=key: near_pending.append(key)
	near_pending.sort_custom(func(a:Vector2i,b:Vector2i): return a.distance_squared_to(center)<b.distance_squared_to(center))
	pending.sort_custom(func(a:Vector2i,b:Vector2i): return a.distance_squared_to(center)<b.distance_squared_to(center))

func warm_view(cam:Camera3D) -> void:
	center_on(cam)
	while not pending.is_empty(): build(pending.pop_front())
	while active_dense!=null or not near_pending.is_empty(): stream_dense(true)

static func stream_fast() -> bool:
	return not OS.get_cmdline_user_args().has("--hierba-stream-cpu-base")

static func colony_enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--hierba-colonia-base")

static func dense_enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--hierba-densa-base")

static func interstitial() -> bool:
	return not OS.get_cmdline_user_args().has("--hierba-entrematas-base")

static func plan(key:Vector2i,grass:GDScript,use_forest:bool,intermix:bool=interstitial(),fast:bool=stream_fast()) -> Array[Transform3D]:
	var rng:=RandomNumberGenerator.new()
	rng.seed=absi(hash(["tapiz-de-valle",key.x,key.y]))
	var bottom:=Vector2(key)*CELL
	var poses:Array[Transform3D]=[]
	var donors:=PackedInt32Array()
	var spaces:=PackedVector3Array()
	for z in STEPS:
		for x in STEPS:
			var p:=bottom+(Vector2(x,z)+Vector2(rng.randf(),rng.randf()))*(CELL/float(STEPS))
			var fold:=.52*sin(p.x*1.13+p.y*.67)+.48*cos(p.x*.62-p.y*.99)
			var spread:=.57*sin(p.x*.24-p.y*.21)+.43*cos(p.x*.19+p.y*.14)
			var fringe:=Forest.cover(p) if use_forest else 0.
			var pasture:float=grass.pasture(p)
			# Cuñas de hierba bajo el borde del bosque, suelo y hojas en el interior.
			var canopy:=smoothstep(.42,.92,fringe)
			var fill:=clampf(.41+pasture*.41+spread*.21+fold*.14+fringe*.28-canopy*.62,.05,.97)
			var chosen:=rng.randf()<=fill
			if not chosen:
				# Openings still need enough moisture and edge protection; don't fill every bare patch.
				if intermix and fill>.27 and fill<.73 and canopy<.64 and spread>-.40 and fold>-.72:
					spaces.append(Vector3(p.x,fill+.17*spread,p.y))
				continue
			var height:float=root_height(p,grass,fast)
			if not is_finite(height): continue
			var h:=rng.randf_range(.62,1.66)*lerpf(.84,1.17,pasture)
			var w:=rng.randf_range(.66,1.42)
			var form:=Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(w,h,w))
			poses.append(Transform3D(form,Vector3(p.x,height-.016,p.y)))
			if intermix and fill>.53 and (fold>.05 or h>1.17): donors.append(poses.size()-1)
	if intermix and not donors.is_empty():
		# Spare slots are sampled using another seed so the base distribution stays identical.
		var secondary:=RandomNumberGenerator.new()
		secondary.seed=absi(hash(["intersticio",key.x,key.y]))
		var replacements:=mini(donors.size(),floori(poses.size()*.21))
		for q in range(spaces.size()):
			var r:=secondary.randi_range(q,spaces.size()-1)
			var slot:=spaces[r]
			spaces[r]=spaces[q]
			spaces[q]=slot
		for i in range(replacements):
			var r:=secondary.randi_range(i,donors.size()-1)
			var slot:=donors[r]
			donors[r]=donors[i]
			donors[i]=slot
		var inserted:=0
		for slot in spaces:
			if inserted>=replacements: break
			var p:=Vector2(slot.x,slot.z)
			var height:float=root_height(p,grass,fast,.012)
			if not is_finite(height): continue
			var low:=secondary.randf_range(.27,.65)*lerpf(.87,1.12,slot.y)
			var width:=secondary.randf_range(.80,1.17)
			var thallus:=Basis(Vector3.UP,secondary.randf()*TAU).scaled_local(Vector3(width,low,width))
			poses[donors[inserted]]=Transform3D(thallus,Vector3(p.x,height-.016,p.y))
			inserted+=1
	return poses

static func root_height(p:Vector2,grass:GDScript,fast:bool,road_limit:float=.019) -> float:
	if not fast:
		if grass.eligible(p) and (road_limit==.019 or Land.raw(p.x,p.y,1)<=road_limit): return Land.raw(p.x,p.y)
		return INF
	if not grass.site_open(p): return INF
	var index:Vector2i=grass.point_cell(p)
	var masks:Vector4=grass.masks_at(p,index)
	if masks.y>road_limit or not grass.eligible_in(p,index,masks): return INF
	return grass.height_in(p.x,p.y,index.x,index.y)

# Grass and bare soil meet in recurring natural shapes, not a random scatter across the full cell.
# Macro band is sampled at world positions so a patch continues over a streamed cell boundary.
static func forage_field(p:Vector2) -> Vector2:
	var wrinkle:=.12*sin(p.x*.27+p.y*.41)+.09*sin(p.x*.44-p.y*.17)
	var band:=.55*sin(p.x*.143+p.y*.28+wrinkle*3.)+.45*cos(p.x*.291-p.y*.102+wrinkle)
	var clumps:=.57*sin(p.x*.61+p.y*.76)+.43*cos(p.x*1.10-p.y*.33+wrinkle)
	return Vector2(band,clumps)

static func dense_ground_ok(p:Vector2,grass:GDScript) -> bool:
	if not grass.eligible(p): return false
	return dense_site_open(p,Land.raw(p.x,p.y),Land.raw(p.x,p.y,2),Land.raw(p.x,p.y,3))

static func dense_site_open(p:Vector2,h:float,shingle:float,stone:float) -> bool:
	if p.distance_squared_to(Forest.GLADE)<27.*27.: return false
	if shingle>.41 or stone>.46: return false
	if Land.Lake.enabled() and Land.Lake.BOUNDS.has_point(p):
		if h<Land.Lake.LEVEL+.48 and Land.Lake.shape(p)<1.17: return false
	if Coast.enabled() and Coast.BOUNDS.has_point(p):
		if p.x>Coast.shoreline(p.y)-17.: return false
	if Levante.enabled() and Levante.RECT.has_point(p):
		var lane:=Levante.profile(p)
		if lane.x<lane.z+.68: return false
	return true

static func dense_plan(key:Vector2i,grass:GDScript,use_forest:bool,existing:Array[Transform3D],fast:bool=stream_fast()) -> Array[Transform3D]:
	var roots:=PackedVector3Array()
	for pose in existing: roots.append(pose.origin)
	var job:=create_dense_plan(key,grass,use_forest,roots,fast)
	advance_dense(job,DENSE_STEPS*DENSE_STEPS)
	return job.poses

static func create_dense_plan(key:Vector2i,grass:GDScript,use_forest:bool,existing:PackedVector3Array,fast:bool=stream_fast()) -> ForagePlan:
	var job:=ForagePlan.new()
	job.key=key
	job.grass=grass
	job.forest=use_forest
	job.colony=colony_enabled()
	job.fast=fast
	job.bottom=Vector2(key)*CELL
	# Spatial hash: don't plant straight through the roots of the existing taller layer.
	for pos in existing:
		var root:=Vector2(pos.x,pos.z)
		var cell:=Vector2i((root/.29).floor())
		if not job.taken.has(cell): job.taken[cell]=PackedVector2Array()
		var points:PackedVector2Array=job.taken[cell]
		points.append(root)
		job.taken[cell]=points
	job.rng.seed=absi(hash(["pasto-corto-271",key.x,key.y]))
	job.offset=job.rng.randi_range(0,DENSE_STEPS*DENSE_STEPS-1)
	return job

static func advance_dense(job:ForagePlan,work:int) -> bool:
	var grass:=job.grass
	var rng:=job.rng
	var taken:=job.taken
	var stride:=CELL/float(DENSE_STEPS)
	# Symmetric ordering: never exhaust the cap at one side of the tile.
	var until:=mini(job.index+work,DENSE_STEPS*DENSE_STEPS)
	for i in range(job.index,until):
		if job.poses.size()>=DENSE_CAP: return true
		var ix:=(job.offset+i*487)%(DENSE_STEPS*DENSE_STEPS)
		var p:=job.bottom+(Vector2(ix%DENSE_STEPS,floori(float(ix)/DENSE_STEPS))+
			Vector2(rng.randf_range(.13,.87),rng.randf_range(.13,.87)))*stride
		var field:=forage_field(p)
		var pasture:float=grass.pasture(p)
		var shade:=Forest.cover(p) if job.forest else 0.
		# In deep shade keep stronger gaps; meadow growth is fuller but retains lower tracks.
		var woodland:=smoothstep(.41,.90,shade)
		var gate:=.49+pasture*.28+(shade-woodland)*.19+field.x*.39+field.y*.20
		if field.x+field.y*.43<(-.71+woodland*.21-pasture*.10): continue
		if rng.randf()>clampf(gate,.10,.95): continue
		var cell:=Vector2i((p/.29).floor())
		var close:=false
		if not taken.is_empty():
			var first:=Vector2i(((p-Vector2.ONE*.12)/.29).floor())-cell
			var last:=Vector2i(((p+Vector2.ONE*.12)/.29).floor())-cell
			for z in range(first.y,last.y+1):
				for x in range(first.x,last.x+1):
					for root:Vector2 in taken.get(cell+Vector2i(x,z),[]):
						if root.distance_squared_to(p)<.12*.12:
							close=true
							break
		if close: continue
		var index:=Vector2i.ZERO
		var height:float
		if job.fast:
			if not grass.site_open(p): continue
			index=grass.point_cell(p)
			var masks:Vector4=grass.masks_at(p,index)
			if not dense_site_open(p,masks.x,masks.z,masks.w) or not grass.eligible_in(p,index,masks): continue
			height=grass.height_in(p.x,p.y,index.x,index.y)
		else:
			if not dense_ground_ok(p,grass): continue
			height=Land.raw(p.x,p.y)
		var island:=smoothstep(.28,.91,field.y*.56+field.x*.44)
		var h:=rng.randf_range(.46,.79)+island*.64
		var w:=rng.randf_range(.82,1.43) * (1.-.12*woodland)
		var yaw:=rng.randf()*TAU
		var form:=Basis(Vector3.UP,yaw).scaled_local(Vector3(w,h,w))
		if job.colony:
			var base_spread:=lerpf(1.03,1.14,smoothstep(-.25,.78,field.y*.65+field.x*.35))
			var b:Basis
			if job.fast:
				var slope:Vector2=grass.slope_in(p,.31,index)
				b=colony_along(Vector3(-slope.x,.62,-slope.y).normalized(),yaw)
			else:
				b=colony_basis(p,yaw)
			form=b.scaled_local(Vector3(w*base_spread,h,w*base_spread))
		job.poses.append(Transform3D(form,Vector3(p.x,height-.018,p.y)))
	job.index=until
	return job.index>=DENSE_STEPS*DENSE_STEPS

static func colony_basis(p:Vector2,yaw:float) -> Basis:
	# Spread along the ground plane so the bent ends do not sink into uphill terrain.
	var radius:=.31
	var dx:=Land.raw(p.x-radius,p.y)-Land.raw(p.x+radius,p.y)
	var dz:=Land.raw(p.x,p.y-radius)-Land.raw(p.x,p.y+radius)
	return colony_along(Vector3(dx,radius*2.,dz).normalized(),yaw)

static func colony_along(normal:Vector3,yaw:float) -> Basis:
	var along:=Vector3(cos(yaw),0.,-sin(yaw))
	along=(along-normal*normal.dot(along)).normalized()
	return Basis(along,normal,along.cross(normal))

func build(key:Vector2i) -> void:
	var poses:=plan(key,scatter,forest_on)
	tiles[key]=add_carpet(mesh,poses,RANGE,FADE,self)
	if is_instance_valid(tiles[key]):
		# Used by the near tile when it streams. Retains only compact root positions.
		var roots:=PackedVector3Array()
		for pose in poses: roots.append(pose.origin)
		tiles[key].set_meta("grass_roots",roots)

func stream_dense(all_at_once:bool=false) -> void:
	if active_dense==null:
		if near_pending.is_empty(): return
		var key:Vector2i=near_pending.pop_front()
		if not tiles.has(key):
			# A nearby starter tile can share roots without calculating its base plan twice.
			pending.erase(key)
			build(key)
		var roots:=PackedVector3Array()
		if is_instance_valid(tiles[key]): roots=tiles[key].get_meta("grass_roots")
		active_dense=create_dense_plan(key,scatter,forest_on,roots)
		if not all_at_once: return
	if not advance_dense(active_dense,DENSE_STEPS*DENSE_STEPS if all_at_once else DENSE_WORK): return
	var key:Vector2i=active_dense.key
	var render:=add_carpet(dense_mesh,active_dense.poses,DENSE_RANGE,DENSE_FADE,self,dense_material)
	if render!=null: render.name="Forraje_%s_%s" % [key.x,key.y]
	near_tiles[key]=render
	active_dense=null

func add_carpet(model:Mesh,poses:Array[Transform3D],distance:float,margin_m:float,anchor:Node3D,override_material:ShaderMaterial=null) -> MultiMeshInstance3D:
	if poses.is_empty(): return null
	var batch:MultiMeshInstance3D=valley.multimesh(model,poses,material if override_material==null else override_material,false,0.,distance,anchor)
	batch.visibility_range_end_margin=margin_m
	if margin_m>0.:
		batch.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	batch.multimesh.custom_aabb=batch.multimesh.get_aabb().grow(.36)
	return batch

static func forage_grass(colony:bool=colony_enabled()) -> Mesh:
	if colony: return forage_colony()
	return forage_old()

static func forage_old() -> Mesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=79321
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var angle:=float(i)*2.399963+rng.randf_range(-.27,.30)
		var d:=Vector3(cos(angle),0.,sin(angle))
		var across:=d.cross(Vector3.UP)
		var foot:=d*rng.randf_range(.016,.095)
		var h:=rng.randf_range(.087,.245) if i<4 else rng.randf_range(.07,.12)
		var reach:=rng.randf_range(.084,.243)
		var knee:=foot+d*reach*.46+Vector3.UP*h*.71
		var end:=foot+d*reach+Vector3.UP*h+across*rng.randf_range(-.028,.028)
		var color:=Color("#56693b").lerp(Color("#9a9d57"),rng.randf_range(.14,.66))
		if i==4: color=color.lerp(Color("#b29c65"),.54)
		Ground.folded(st,foot,knee,end,across,rng.randf_range(.005,.0105),Color("#3b462f"),color,.0028)
	st.generate_normals()
	st.index()
	return st.commit()

static func forage_colony() -> Mesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=79321
	var meadow:=Ground.meadow_finish()
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var low:=i%2==1
		var angle:=float(i)*2.399963+rng.randf_range(-.25,.27)
		var d:=Vector3(cos(angle),0.,sin(angle))
		var across:=d.cross(Vector3.UP)
		var foot:=d*rng.randf_range(.020,.093)
		var h:=rng.randf_range(.079,.132) if low else rng.randf_range(.142,.224)
		var reach:=rng.randf_range(.235,.301) if low else rng.randf_range(.225,.335)
		var elbow:=foot+d*reach*.33+Vector3.UP*h*.79-across*.009
		var crest:=foot+d*reach*.69+Vector3.UP*h+across*rng.randf_range(-.012,.025)
		var endpoint:=foot+d*reach+Vector3.UP*h*(.56 if low else .72)+across*rng.randf_range(-.038,.052)
		var green:=Color("#56683c").lerp(Color("#939b59"),rng.randf_range(.14,.66))
		if i==4: green=green.lerp(Color("#a49566"),.42)
		var hw:=rng.randf_range(.021,.028) if low else rng.randf_range(.010,.017)
		var edge:=across.rotated(d,.14 if i%2==0 else -.19)
		var root_color:=Color("#3b462f")
		if meadow:
			# Las hojas bajas cubren los huecos y las más altas rompen el contorno de la colonia.
			elbow=foot.lerp(elbow,.79)
			crest.y+=h*(.03 if low else .07)*sin(float(i)*2.4)
			endpoint.y-=h*(.04+.09*float(i%3))
			hw*=.84 if low else .91
			green=green.lerp(Color("#69744e"),.52)
			root_color=Color("#465039")
		var a:=elbow+edge*hw*.81
		var b:=elbow-edge*hw
		var c:=crest+edge*hw*(.81 if meadow else .62)
		var e:=crest-edge*hw*(.72 if meadow else .54)
		# Four triangles per blade: a narrow root, a brow, a folded waist and a pointed drooping tip.
		var flank:=green.lightened(.02 if meadow else .05)
		var tip:=green.lerp(Color("#777657"),.16) if meadow else green.lightened(.07)
		grass_face(st,foot,a,b,root_color,green.darkened(.15),green.darkened(.11))
		grass_face(st,a,c,b,green.darkened(.15),green,green.darkened(.11))
		grass_face(st,b,c,e,green.darkened(.11),green,flank)
		grass_face(st,c,endpoint,e,green,tip,flank)
	st.generate_normals()
	st.index()
	return st.commit()

static func grass_face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color) -> void:
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)

static func small_grass(intermix:bool=interstitial()) -> Mesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=41692
	var meadow:=intermix and Ground.meadow_finish()
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var a:=TAU*float(i)*.25+rng.randf_range(-.32,.32)
		var d:=Vector3(cos(a),0.,sin(a))
		var foot:=d*rng.randf_range(.009,.058)
		var tip:=foot+d*rng.randf_range(.035,.12)+Vector3.UP*rng.randf_range(.073,.191)
		var green:=Color("#485c33").lerp(Color("#899259"),rng.randf())
		var width:=rng.randf_range(.005,.011)
		var bent:=foot.lerp(tip,.60)+Vector3.UP*.021
		if intermix:
			# One blade rises with young growth; the shorter leaves fan against the soil.
			tip=Vector3(tip.x*(1.16+.10*i),tip.y*(1.01-.11*i),tip.z*(1.16+.10*i))
			bent=foot.lerp(tip,.55)+Vector3.UP*(.023+.008*float(i%2))
			width*=1.08+.07*float(i%2)
			green=green.lerp(Color("#77824e") if i!=1 else Color("#a49b64"),.27)
		var across:=d.cross(Vector3.UP)
		if meadow:
			bent=foot.lerp(tip,.43)+Vector3.UP*.033
			tip.y*=.89
			Ground.tapered_grass(st,foot,bent,tip,across,width*.87,green.lerp(Color("#697451"),.38))
		else:
			Ground.folded(st,foot,bent,tip,across,width,Color("#454a32"),green,.002)
	st.generate_normals()
	st.index()
	return st.commit()
