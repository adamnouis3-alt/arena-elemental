extends Node3D
## La hierba vale para cualquier sector del valle, pero solo existen los sectores alrededor de la cámara.
const Land:=preload("res://landscape/valley_data.gd")
const Ground:=preload("res://landscape/foliage_ground.gd")
const Forest:=preload("res://landscape/forest_plan.gd")
const BearCave:=preload("res://landscape/bear_cave.gd")
const Ravine:=preload("res://landscape/ravine_plan.gd")
const CELL:=23.
const LOAD_RING:=3
const KEEP_RING:=4
const DRAW_DISTANCE:=76.
const DETAIL_DISTANCE:=31.
const DETAIL_MARGIN:=5.
const VARIETIES:=3
const HORSES_VADO:=Vector2(102.,385.)
const HORSES_ESTE:=Vector2(339.,376.)
const LOW:=Color("#515944")

var valley:Node3D
var mats:Array[ShaderMaterial]=[]
var meshes:Array[Mesh]=[]
var detail_meshes:Array[Mesh]=[]
var detailed:=true
var understory:Node3D
var sectors:Dictionary={}
var pending:Array[Vector2i]=[]
var last:=Vector2i(32000,32000)

func install(owner_valley:Node3D,wind) -> void:
	name="HierbaDelValle"
	valley=owner_valley
	if DisplayServer.get_name()=="headless":
		set_process(false)
		return
	detailed=not OS.get_cmdline_user_args().has("--hierba-estilo-base")
	if not detailed:
		meshes=[tuft(false),tuft(true)]
		mats=[wind.material(.86),wind.material(.66)]
		return
	for kind in VARIETIES:
		meshes.append(species(kind,false))
		detail_meshes.append(species(kind,true))
		var mat:ShaderMaterial=wind.material([.98,.83,.68][kind])
		mat.set_shader_parameter("grass_detail",1.0)
		mats.append(mat)
	if not OS.get_cmdline_user_args().has("--suelo-valle-base"):
		understory=preload("res://landscape/valley_understory.gd").new()
		add_child(understory)
		understory.install(valley,wind)

func _process(_dt:float) -> void:
	var cam:=get_viewport().get_camera_3d()
	if cam==null: return
	var eye:=to_local(cam.global_position)
	var center:=cell_of(Vector2(eye.x,eye.z))
	if center!=last: move_stream(center)
	if not pending.is_empty():
		build_cell(pending.pop_front())

func move_stream(center: Vector2i) -> void:
	last=center
	pending.clear()
	for key:Vector2i in sectors.keys():
		var delta:=key-center
		if maxi(absi(delta.x),absi(delta.y))>KEEP_RING or delta.length_squared()>27:
			sectors[key].queue_free()
			sectors.erase(key)
	for dz in range(-LOAD_RING,LOAD_RING+1):
		for dx in range(-LOAD_RING,LOAD_RING+1):
			var cell:=center+Vector2i(dx,dz)
			if Vector2i(dx,dz).length_squared()<=16 and not sectors.has(cell):
				pending.append(cell)
	pending.sort_custom(func(a:Vector2i,b:Vector2i): return a.distance_squared_to(center)<b.distance_squared_to(center))

static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x/CELL),floori(p.y/CELL))

static func pasture(p: Vector2) -> float:
	var a:=((p-HORSES_VADO)/Vector2(96.,67.)).length()
	var b:=((p-HORSES_ESTE)/Vector2(90.,73.)).length()
	return 1.-smoothstep(.57,1.10,minf(a,b))

static func stream_fast() -> bool:
	return not OS.get_cmdline_user_args().has("--hierba-stream-cpu-base")

static func point_cell(p:Vector2) -> Vector2i:
	return Vector2i(Land.lower_index(Land.x_axis,p.x),Land.lower_index(Land.z_axis,p.y))

# Same interpolation and diagonal as Land.raw, but one search decodes the four native channels.
static func masks_at(p:Vector2,index:Vector2i) -> Vector4:
	var u:=clampf(inverse_lerp(Land.x_axis[index.x],Land.x_axis[index.x+1],p.x),0.,1.)
	var v:=clampf(inverse_lerp(Land.z_axis[index.y],Land.z_axis[index.y+1],p.y),0.,1.)
	var stride:=Land.x_axis.size()*4
	var k:=index.x*4+index.y*stride
	var a:=Vector4(Land.samples[k],Land.samples[k+1],Land.samples[k+2],Land.samples[k+3])
	k+=4
	var b:=Vector4(Land.samples[k],Land.samples[k+1],Land.samples[k+2],Land.samples[k+3])
	k+=stride-4
	var c:=Vector4(Land.samples[k],Land.samples[k+1],Land.samples[k+2],Land.samples[k+3])
	if u+v<=1.:
		return a*(1.-u-v)+b*u+c*v
	k+=4
	var d:=Vector4(Land.samples[k],Land.samples[k+1],Land.samples[k+2],Land.samples[k+3])
	return b*(1.-v)+c*(1.-u)+d*(u+v-1.)

static func height_in(x:float,z:float,i:int,j:int) -> float:
	var u:=clampf(inverse_lerp(Land.x_axis[i],Land.x_axis[i+1],x),0.,1.)
	var v:=clampf(inverse_lerp(Land.z_axis[j],Land.z_axis[j+1],z),0.,1.)
	var stride:=Land.x_axis.size()*4
	var k:=i*4+j*stride
	if u+v<=1.: return Land.samples[k]*(1.-u-v)+Land.samples[k+4]*u+Land.samples[k+stride]*v
	return Land.samples[k+4]*(1.-v)+Land.samples[k+stride]*(1.-u)+Land.samples[k+stride+4]*(u+v-1.)

static func slope_in(p:Vector2,radius:float,index:Vector2i) -> Vector2:
	# The stencil usually stays in the same quad; at its boundary walk only nearby axis entries.
	var xl:=p.x-radius
	var xr:=p.x+radius
	var zl:=p.y-radius
	var zr:=p.y+radius
	var li:=index.x
	var ri:=index.x
	var lj:=index.y
	var rj:=index.y
	while li>0 and Land.x_axis[li]>xl: li-=1
	while ri<Land.x_axis.size()-2 and Land.x_axis[ri+1]<=xr: ri+=1
	while lj>0 and Land.z_axis[lj]>zl: lj-=1
	while rj<Land.z_axis.size()-2 and Land.z_axis[rj+1]<=zr: rj+=1
	return Vector2(height_in(xr,p.y,ri,index.y)-height_in(xl,p.y,li,index.y),
		height_in(p.x,zr,index.x,rj)-height_in(p.x,zl,index.x,lj))

static func site_open(p:Vector2) -> bool:
	if absf(p.x)>Land.HALF_X-3. or absf(p.y)>Land.HALF_Z-3.: return false
	var den:=p-BearCave.SITE
	var depth:=-den.y
	if absf(den.x)<23. and depth>.8 and depth<BearCave.DEPTH and not OS.get_cmdline_user_args().has("--cueva-oso-base"):
		var spine:=BearCave.Plan.section(depth,1)
		if absf(den.x-spine)<BearCave.Plan.section(depth,2)+.55:
			return false
	return true

static func tread_open(p:Vector2) -> bool:
	# Estrado de La Puerta (valley_portal.gd): sin hierba encima de las losas.
	if p.distance_squared_to(Vector2(7.5,380.))<5.2*5.2 and not OS.get_cmdline_user_args().has("--sin-puerta"): return false
	# El interior de la poza y el cauce de la cascada tienen su propia vegetación mojada.
	if p.x>-160. and p.x<-20. and p.y>-420. and p.y<-278.:
		if p.distance_to(Vector2(-34.,-324.))<18. or Ravine.distance_to_tread(p)<1.9: return false
	return true

static func eligible_in(p:Vector2,index:Vector2i,masks:Vector4) -> bool:
	if masks.x<Land.WATER_LEVEL+.31 or masks.y>.019 or masks.z>.60 or masks.w>.62: return false
	if not tread_open(p): return false
	return slope_in(p,1.6,index).length_squared()<pow(3.2*.73,2.)

static func eligible(p: Vector2) -> bool:
	if absf(p.x)>Land.HALF_X-3. or absf(p.y)>Land.HALF_Z-3.: return false
	var den:=p-BearCave.SITE
	var depth:=-den.y
	if absf(den.x)<23. and depth>.8 and depth<BearCave.DEPTH and not OS.get_cmdline_user_args().has("--cueva-oso-base"):
		var spine:=BearCave.Plan.section(depth,1)
		if absf(den.x-spine)<BearCave.Plan.section(depth,2)+.55:
			return false
	var y:=Land.raw(p.x,p.y)
	if y<Land.WATER_LEVEL+.31 or Land.raw(p.x,p.y,1)>.019 or Land.raw(p.x,p.y,2)>.60: return false
	if Land.raw(p.x,p.y,3)>.62: return false
	# El interior de la poza y el cauce de la cascada tienen su propia vegetación mojada.
	if p.x>-160. and p.x<-20. and p.y>-420. and p.y<-278.:
		if p.distance_to(Vector2(-34.,-324.))<18. or Ravine.distance_to_tread(p)<1.9: return false
	var dx:=Land.raw(p.x+1.6,p.y)-Land.raw(p.x-1.6,p.y)
	var dz:=Land.raw(p.x,p.y+1.6)-Land.raw(p.x,p.y-1.6)
	return Vector2(dx,dz).length_squared() < pow(3.2*.73,2.)

static func plan_cell(cell: Vector2i,real:bool=true,fast:bool=stream_fast()) -> Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=absi(hash(["hierba_1549",cell.x,cell.y]))+71261
	var bottom:=Vector2(cell)*CELL
	var center:=bottom+Vector2.ONE*CELL*.5
	var richer:=pasture(center)
	var woods:=Forest.cover(center)
	var by_type: Array = [[],[],[]] if real else [[],[]]
	var candidates:=int(lerpf(401.,1280.,richer)*(1.-woods*.23)) if real else int(lerpf(290.,891.,richer)*(1.-woods*.30))
	for j in range(candidates):
		var p := bottom+Vector2(rng.randf(),rng.randf())*CELL
		var clump:=.54*sin(p.x*.231+p.y*.121)+.46*cos(p.x*.19-p.y*.277)
		var channels:=.58*sin(p.x*.050+p.y*.084)+.42*cos(p.y*.067-p.x*.035)
		var density:=clampf(.62+clump*.43+channels*.28+pasture(p)*.20,.12,.98)
		if rng.randf()>density: continue
		var y:float
		if fast:
			if not site_open(p): continue
			var index:=point_cell(p)
			var masks:=masks_at(p,index)
			if not eligible_in(p,index,masks): continue
			y=height_in(p.x,p.y,index.x,index.y)
		else:
			if not eligible(p): continue
			y=Land.raw(p.x,p.y)
		var dry:=channels+clump*.18>.33 and (y>Land.WATER_LEVEL+2.7 or richer>.45)
		var base:=rng.randf_range(.60,1.43)
		var blade_h:=base*rng.randf_range(.42,.82)
		var form:=Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(base,blade_h,base))
		var kind:=1 if dry else 0
		if real:
			var patch:=clampf(.48+.33*channels+.21*clump,.09,.91)
			var seedhead:=dry and rng.randf()<.17+.28*patch
			kind=2 if seedhead else (1 if patch>.60 or dry else 0)
			blade_h*=lerpf(.84,1.30,patch) * (1.18 if kind==2 else 1.)
			form=Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(base*.94,blade_h,base*.94))
		by_type[kind].append(Transform3D(form,Vector3(p.x,y-.026,p.y)))
	return by_type

func build_cell(key: Vector2i) -> void:
	var anchor:=Node3D.new()
	anchor.name="SectorHierba_%s_%s" % [key.x,key.y]
	add_child(anchor)
	sectors[key]=anchor
	var planned:=plan_cell(key,detailed)
	for kind in planned.size():
		var poses:Array[Transform3D]=[]
		poses.assign(planned[kind])
		if poses.is_empty(): continue
		var distance:=DRAW_DISTANCE if detailed else 71.
		if detailed:
			var near:=add_batch(detail_meshes[kind],poses,mats[kind],0.,DETAIL_DISTANCE,anchor)
			var far:=add_batch(meshes[kind],poses,mats[kind],DETAIL_DISTANCE,distance,anchor)
			near.visibility_range_end_margin=DETAIL_MARGIN
			far.visibility_range_begin_margin=DETAIL_MARGIN
		else:
			add_batch(meshes[kind],poses,mats[kind],0.,distance,anchor)

func add_batch(m:Mesh,poses:Array[Transform3D],mat:Material,begin:float,end:float,anchor:Node3D) -> MultiMeshInstance3D:
	var batch:MultiMeshInstance3D=valley.multimesh(m,poses,mat,false,begin,end,anchor)
	batch.visibility_range_end_margin=7.
	batch.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	batch.multimesh.custom_aabb=batch.multimesh.get_aabb().grow(.65)
	return batch

# Para la prueba visual: se usa exactamente el plan del juego, sin esperar al streaming.
func warm_view(cam:Camera3D) -> void:
	var eye:=to_local(cam.global_position)
	move_stream(cell_of(Vector2(eye.x,eye.z)))
	while not pending.is_empty(): build_cell(pending.pop_front())
	if understory!=null: understory.warm_view(cam)

static func tuft(dry:bool) -> Mesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=28614 if dry else 8632
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(7 if dry else 9):
		var a:=TAU*float(i)/9.+rng.randf_range(-.37,.37)
		var dir:=Vector3(cos(a),0.,sin(a))
		var foot:=dir*rng.randf_range(.015,.16)
		var tip:=foot+dir*rng.randf_range(.11,.35)+Vector3.UP*rng.randf_range(.22,.62)
		if dry: tip.y*=.79
		var elbow:=foot.lerp(tip,.52)+Vector3.UP*.046
		var c:=Color("#898354").lerp(Color("#b1a478"),rng.randf()) if dry else Color("#768254").lerp(Color("#a5aa70"),rng.randf())
		Ground.folded(st,foot,elbow,tip,dir.cross(Vector3.UP),rng.randf_range(.009,.028),LOW,c,.0035)
	st.generate_normals()
	return st.commit()


# Tres perfiles de hoja, de finas y erguidas a arqueadas y con espiga.
# Los perfiles de cerca conservan nervio y curvatura; no usan tarjetas ni alfa.
static func species(kind:int,near:bool) -> Mesh:
	var rng:=RandomNumberGenerator.new()
	var natural:=Ground.natural_finish()
	var meadow:=near and natural and Ground.meadow_finish()
	rng.seed=[73961,86951,71851][kind]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(9 if near else 6):
		var angle:=TAU*float(i)/9.+rng.randf_range(-.51,.51)
		var d:=Vector3(cos(angle),0.,sin(angle))
		var side:=Vector3(-d.z,0.,d.x)
		var foot:=d*rng.randf_range(.017,.19)
		var h:=rng.randf_range(.29,.72)
		var reach:=rng.randf_range(.09,.47)
		var w:=rng.randf_range(.008,.020)
		if kind==0: reach*=.71
		if kind==1: reach*=1.22; w*=1.15
		if kind==2: h*=.86; w*=.74
		var color:=Color(["#4f6339","#5d7140","#716947"][kind]).lerp(Color(["#819355","#899154","#a59564"][kind]),rng.randf())
		var bend:=foot+d*reach*.38+Vector3.UP*h*.61+side*rng.randf_range(-.045,.045)
		var tip:=foot+d*reach+Vector3.UP*h
		if kind==1: tip.y-=h*.25
		if natural:
			# Hojas en abanico con puntas arqueadas y sin cambiar el número de caras.
			var rooted:Vector3=foot
			foot=rooted+d*(.025+.055*float(i%3)/2.)
			var twist:=.042*sin(angle*2.7+float(kind))
			bend=foot+d*reach*(.48 if kind!=1 else .55)+Vector3.UP*h*.61+side*twist
			tip=foot+d*reach*(1.20 if kind!=2 else 1.05)+Vector3.UP*h*(.89 if kind==0 else .60 if kind==1 else .92)+side*twist*1.77
			var broaden:float=[1.53,1.37,1.14][kind]
			# Las hojas se solapan mucho más en el fondo del bosque. Conserva toda
			# la anchura del abanico cerca; a distancia basta su silueta y postura.
			w*=broaden if near else lerpf(1.,broaden,.31)
			color=color.lerp(Color(["#698047","#748655","#928260"][kind]),.29)
		if near:
			var shoulder:=bend.lerp(tip,.56)+Vector3.UP*h*.13
			if meadow:
				# La mata reúne hojas erguidas y caídas a distintas alturas.
				var arch:=.24+.28*float(i%3)
				var sweep:=.038*sin(angle*2.7+float(kind))
				var rise:=h*lerpf(.79,1.03,arch)
				bend=foot+d*reach*.24+Vector3.UP*rise*.46+side*sweep*.35
				shoulder=foot+d*reach*.62+Vector3.UP*rise*.86+side*sweep
				tip=foot+d*reach*lerpf(.88,1.25,arch)+Vector3.UP*rise*lerpf(1.06,.80,arch)+side*sweep*1.95
				side=side.rotated(d,.31*sin(angle+float(kind)))
				w*=lerpf(.55,.74,arch)
				color=color.lerp(Color(["#65754c","#727b53","#858064"][kind]),.57)
			curved_blade(st,foot,bend,shoulder,tip,side,w,color,meadow)
		else:
			Ground.folded(st,foot,bend,tip,side,w,LOW,color,.004)
	if near:
		# La hierba nueva corta rellena debajo del estrato alto, sin otra llamada de dibujo.
		for i in range(7):
			var a:=TAU*float(i)/7.+rng.randf_range(-.37,.37)
			var d:=Vector3(cos(a),0.,sin(a))
			var side:=Vector3(-d.z,0.,d.x)
			var foot:=d*rng.randf_range(.19,.42)
			var tip:=foot+d*rng.randf_range(.08,.27)+Vector3.UP*rng.randf_range(.12,.33)
			var leaf:=Color("#566841").lerp(Color("#81915b"),rng.randf())
			var width:=rng.randf_range(.005,.014)
			if natural:
				tip=Vector3(tip.x*1.17,tip.y*.79,tip.z*1.17)
				leaf=leaf.lerp(Color("#718451"),.32)
				width*=1.44
			if meadow:
				var knee:=foot.lerp(tip,.40)+Vector3.UP*.053
				tip=foot+(tip-foot)*1.07-Vector3.UP*.028
				Ground.tapered_grass(st,foot,knee,tip,side,width*.83,leaf.lerp(Color("#6e7853"),.55))
			else:
				Ground.folded(st,foot,foot.lerp(tip,.53)+Vector3.UP*.03,tip,side,width,LOW,leaf,.003)
	if kind==2:
		for i in range(3 if near else 2):
			var a:=rng.randf()*TAU
			var d:=Vector3(cos(a),0.,sin(a))
			var side:=Vector3(-d.z,0.,d.x)
			var base:=d*rng.randf_range(.03,.17)
			var h:=rng.randf_range(.67,.97)
			var stem:=base+d*.11+Vector3.UP*h
			var neck:=base+d*.07+Vector3.UP*h*.67
			var stem_color:=Color("#85815d") if meadow else Color("#9f9a62")
			Ground.folded(st,base,neck,stem,side,.006,LOW,stem_color,.002)
			for j in range(4 if near else 2):
				var root:=stem-Vector3.UP*(.16-float(j)*.032)
				var axis:=side*(1. if j%2==0 else -1.)*.046+d*.017
				var seed_color:=Color("#a49368") if meadow else Color("#cdb478")
				Ground.folded(st,root,root+axis*.57+Vector3.UP*.028,root+axis+Vector3.UP*.052,d,.009 if meadow else .012,Color("#97814e"),seed_color,.004)
	st.generate_normals()
	st.index()
	return st.commit()

static func curved_blade(st:SurfaceTool,foot:Vector3,bend:Vector3,shoulder:Vector3,tip:Vector3,side:Vector3,w:float,c:Color,meadow:bool=false) -> void:
	var lift:=Vector3.UP*w*(.20 if meadow else .35)
	var left:=bend+side*w
	var mid:=bend+lift
	var right:=bend-side*w
	var taper:=.46 if meadow else .58
	var left2:=shoulder+side*w*taper
	var mid2:=shoulder+lift*.42
	var right2:=shoulder-side*w*taper
	var dark:=LOW.lerp(c,.61)
	var vein:=c.lerp(Color("#aab578"),.18)
	var lit:=c.lerp(Color("#a9ac76"),.13)
	var tip_color:=lit
	if meadow:
		vein=c.lerp(dark,.23)
		lit=c.lerp(Color("#828468"),.10)
		tip_color=c.lerp(Color("#817e60"),.20)
	face(st,foot,left,mid,LOW,dark,vein)
	face(st,foot,mid,right,LOW,vein,c)
	face(st,left,left2,mid,dark,c,vein)
	face(st,mid,left2,mid2,vein,c,lit)
	face(st,mid,mid2,right,vein,lit,c)
	face(st,right,mid2,right2,c,lit,c)
	face(st,left2,tip,mid2,c,tip_color,lit)
	face(st,mid2,tip,right2,lit,tip_color,c)

static func face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color) -> void:
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)
