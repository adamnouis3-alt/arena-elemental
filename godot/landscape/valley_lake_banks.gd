extends Node3D
const Land:=preload("res://landscape/valley_data.gd")
const Lake:=preload("res://landscape/valley_lake.gd")
const Flora:=preload("res://landscape/foliage_ground.gd")
const Stone:=preload("res://landscape/scree_mesh.gd")
const Solid:=preload("res://landscape/solidity_rocks.gd")
# Tres bandas irregulares visibles tras el agua y por los hombros laterales.
# x, z, longitud de la mancha, humedad.
const THICKETS:=[
	Vector4(-189.,349.,15.,.41),Vector4(-173.,335.,16.,.56),
	Vector4(-160.,323.,18.,.38),Vector4(-141.,319.,15.,.64),
	Vector4(-123.,307.,14.,.52),Vector4(-112.,324.,15.,.71),
	Vector4(-94.,316.,13.,.58),Vector4(-80.,327.,17.,.49),
	Vector4(-67.,315.,15.,.42),Vector4(-47.,325.,13.,.55),
	Vector4(-28.,317.,10.,.39),Vector4(-184.,377.,15.,.54),
	Vector4(-172.,389.,12.,.62),Vector4(-52.,393.,15.,.58),
	Vector4(-36.,382.,16.,.45),Vector4(-125.,406.,11.,.62)
]
const CLEAR_APPROACH:=[
	Vector2(7.5,333.),Vector2(-20.,338.),Vector2(-43.,352.),
	Vector2(-58.,363.),Vector2(-76.,363.)]
var mid_stats:Dictionary={"arbustos":0,"helechos":0,"hierbas":0,"lotes":0,"triángulos":0}
var mid_roots:=PackedVector3Array()

var rocks:Array[MeshInstance3D]=[]
var trees:Array[Vector3]=[]
var stats:Dictionary={"juncos":0,"helechos":0,"hierba":0,"cantos":0,"bloques":0,"pinos":0}
var rng:=RandomNumberGenerator.new()
var sample:Callable
var material_stone:ShaderMaterial

func install(valley:Node3D,pines,wind) -> void:
	name="RiberaDelAliso"
	rng.seed=40123
	sample=Callable(valley,"height")
	material_stone=ShaderMaterial.new()
	material_stone.shader=preload("res://landscape/scree_stone.gdshader")
	material_stone.set_shader_parameter("cliff_color",preload("res://landscape/assets/cliff.jpg"))
	material_stone.set_shader_parameter("gravel_color",preload("res://landscape/assets/ground/bank-color.jpg"))
	var greenery:=[Flora.reeds(),Flora.fern(),Flora.grass()]
	var leaves:=[wind.material(.71),wind.material(1.05),wind.material(.95)]
	for i in 16:
		var old:=Lake.classic_outline()
		var jitter:=.13 if old else .16
		var theta:=float(i)*TAU/16.+rng.randf_range(-jitter,jitter)
		# Humedales en grandes manchas: unos sectores quedan desnudos, otros unen juncos y helechos.
		var strength:float=[.47,1.26,1.60,1.29,.50,.92,1.48,1.36,.62,.49,1.15,.98,.44,1.40,1.14,.63][i]
		if old: strength=1.
		var heading:=Vector2.from_angle(theta)
		var side:=Vector2(-heading.y,heading.x)
		var edge:=_edge_at(heading,.05)
		var origin:=Vector3(edge.x,Land.raw(edge.x,edge.y),edge.y)
		var stones:=SurfaceTool.new()
		stones.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n:=0
		for j in roundi(17.*strength):
			var p:=edge+side*rng.randf_range(-3.3,3.3)+heading*rng.randf_range(-.6,2.7)
			if not _safe(p,-.13): continue
			var s:=rng.randf_range(.12,.62)
			var rim:=Stone.outline(rng,p,Vector3(s,s*.48,s*.78),rng.randf()*TAU,2,true)
			Stone.write(stones,origin,p,rim,s*.48,2,true,sample,rng)
			n+=1
		if n>0:
			stones.index()
			_mesh(stones.commit(),origin,78.,false)
			stats.cantos+=n
		if i in [3,5,7,9,10,11,13,14]:
			_boulder(heading,side)
		for kind in 3:
			var poses:Array[Transform3D]=[]
			var span:float=[1.43,3.62,5.1][kind]
			var off:float=[.19,2.45,3.2][kind]
			var span_bias:=2.2 if old else 2.7
			var bias:=rng.randf_range(-span_bias,span_bias)
			if not old and strength<.69 and kind!=2: continue
			for j in roundi(float([15,8,19][kind])*strength):
				var p:=edge+side*(bias+rng.randf_range(-span,span))+heading*(off+rng.randf_range(-.4,.86))
				var minimum:float=[-.19,.20,.25][kind]
				var maximum:float=[.51,2.35,3.0][kind]
				if not _safe(p,minimum) or Land.raw(p.x,p.y)>Lake.LEVEL+maximum: continue
				var covered:=false
				for rock in rocks:
					var v:=Vector2(rock.position.x,rock.position.z)
					if v.distance_to(p)<.77:
						covered=true
						break
				if covered: continue
				var size:=rng.randf_range(.65,1.34)
				var pose:=Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(size*.94,size,size*.94))
				poses.append(Transform3D(pose,Vector3(p.x,Land.raw(p.x,p.y)-.025,p.y)))
			if poses.is_empty(): continue
			var plant:MultiMeshInstance3D=valley.multimesh(greenery[kind],poses,leaves[kind],false,0.,89.,self)
			plant.name=["Juncos","Helechos","MatasDeRibera"][kind]
			plant.visibility_range_end_margin=8.
			plant.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			plant.set_meta("no_toon",true)
			stats[["juncos","helechos","hierba"][kind]]+=poses.size()
	for theta:float in [1.32,1.65,2.45,3.80,4.19,4.90]:
		var d:=Vector2.from_angle(theta)
		var p:=_edge_at(d,.93)+d*rng.randf_range(3.4,6.7)
		if not _safe(p,.70): continue
		var sz:=rng.randf_range(.64,1.12)
		var t:=Node3D.new()
		t.name="PinoDeRibera"
		add_child(t)
		t.position=Vector3(p.x,Land.raw(p.x,p.y),p.y)
		t.rotation.y=rng.randf()*TAU
		t.scale=Vector3.ONE*sz
		pines.add_wood(t,pines.mid_wood,true,t.transform)
		pines.mesh_part(t,pines.mid_crown,pines.needles)
		pines.crown_shadow(t)
		pines.add_ground_contact(self,t.transform)
		for visual:GeometryInstance3D in t.find_children("*","GeometryInstance3D",true,false):
			visual.visibility_range_end=146.
			visual.visibility_range_end_margin=9.
			visual.set_meta("no_toon",true)
		trees.append(Vector3(p.x,p.y,sz))
		stats.pinos+=1
	print("VALLE_LAGO_RIBERA ",stats)
	if not OS.get_cmdline_user_args().has("--aliso-sotobosque-base"):
		_hillside_flora(valley,wind)

static func approach_gap(p:Vector2) -> float:
	var d:=INF
	for i in CLEAR_APPROACH.size()-1:
		d=minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,CLEAR_APPROACH[i],CLEAR_APPROACH[i+1])))
	return d

static func hillside_ok(p:Vector2,footprint:float) -> bool:
	if Lake.shape(p)<1.17 or approach_gap(p)<3.15+footprint:
		return false
	var q:=Lake.feed_profile(p)
	if q.w<5.2 and q.z<q.y*1.49+footprint: return false
	for offset:Vector2 in [Vector2.ZERO,Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		var probe:=p+offset*footprint
		if Land.raw(probe.x,probe.y)<Lake.LEVEL+.30 or Land.raw(probe.x,probe.y,1)>.021 or Land.raw(probe.x,probe.y,2)>.41:
			return false
	var dx:=Land.raw(p.x+1.,p.y)-Land.raw(p.x-1.,p.y)
	var dz:=Land.raw(p.x,p.y+1.)-Land.raw(p.x,p.y-1.)
	return Vector2(dx,dz).length_squared()<pow(1.63,2.)

func _hillside_flora(valley:Node3D,wind) -> void:
	var local:=RandomNumberGenerator.new()
	local.seed=704115
	var prototypes:Array[Mesh]=[Flora.shrub(),Flora.fern(),Flora.grass()]
	var leaves:Array[ShaderMaterial]=[wind.material(.29),wind.material(.85),wind.material(1.05)]
	leaves[2].set_shader_parameter("grass_detail",1.0)
	var types:=[ "arbustos","helechos","hierbas" ]
	var heights:=PackedFloat32Array([1.13,.77,.69])
	var by:Dictionary={}
	for mark:Vector4 in THICKETS:
		var hub:=Vector2(mark.x,mark.y)
		var belt:=0 if hub.x<-132. else (1 if hub.x<-83. else 2)
		var heading:=Vector2.from_angle(local.randf_range(-.68,.37))
		var across:=Vector2(-heading.y,heading.x)
		# Los núcleos tenues y densos se solapan irregularmente sin cerrar claros.
		for kind in 3:
			var id:=Vector2i(belt,kind)
			if not by.has(id): by[id]=[]
			var attempts:=[14,17,46]
			for i in int(attempts[kind]):
				var angle:=local.randf()*TAU
				var range_factor:=pow(local.randf(),.72) if kind==0 else sqrt(local.randf())
				var span:float=[.66,.86,1.14][kind]
				var p:=hub+heading*cos(angle)*mark.z*range_factor*span+across*sin(angle)*mark.z*.67*range_factor
				var grain:=.54*sin(p.x*.357+p.y*.41)+.46*cos(p.y*.518-p.x*.183)
				var density:=clampf(.62+grain*.25+mark.w*.24,.18,.98)
				if local.randf()>=density or not hillside_ok(p,.73 if kind==0 else .44): continue
				var size:=local.randf_range(.60,1.48)
				var zscale:=size*local.randf_range(.82,1.19)
				var yscale:=heights[kind]*size*local.randf_range(.69,1.39)
				var basis:=Basis(Vector3.UP,local.randf()*TAU).scaled_local(Vector3(size,yscale,zscale))
				var root_y:=Land.raw(p.x,p.y)-.035
				by[id].append(Transform3D(basis,Vector3(p.x,root_y,p.y)))
				mid_roots.append(Vector3(p.x,root_y,p.y))
				mid_stats[types[kind]]+=1
	for id:Vector2i in by:
		var poses:Array[Transform3D]=[]
		poses.assign(by[id])
		if poses.is_empty(): continue
		var distance:float=[183.,151.,148.][id.y]
		var patch:MultiMeshInstance3D=valley.multimesh(prototypes[id.y],poses,leaves[id.y],false,0.,distance,self)
		patch.name=["MatorralDeLaVaguada","HelechosDeLaVaguada","HierbasDeLaVaguada"][id.y]
		patch.visibility_range_end_margin=11.
		patch.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		patch.multimesh.custom_aabb=patch.multimesh.get_aabb().grow(.31)
		patch.set_meta("no_toon",true)
		mid_stats.lotes+=1
		mid_stats["triángulos"]+=poses.size()*(prototypes[id.y].get_faces().size()/3)
	print("VALLE_LAGO_SOTOBOSQUE ",mid_stats)


func _edge_at(d:Vector2,lift:float) -> Vector2:
	for i in range(20,114):
		var p:=Lake.CENTER+d*(float(i)*.56)
		if Land.raw(p.x,p.y)>Lake.LEVEL+lift:
			return p
	return Lake.CENTER+d*61.

func _safe(p:Vector2,lift:float) -> bool:
	if Lake.shape(p)>1.70 or Land.raw(p.x,p.y,1)>.021 or Land.raw(p.x,p.y)<Lake.LEVEL+lift: return false
	var q:=Lake.feed_profile(p)
	if q.w<4.7 and q.z<q.y*1.1: return false
	return true

func _boulder(outward:Vector2,tangent:Vector2) -> void:
	var origin:=_edge_at(outward,.44)
	for i in 7:
		var p:=origin+outward*rng.randf_range(.65,2.13)+tangent*rng.randf_range(-2.35,2.35)
		var length:=rng.randf_range(1.3,2.79)
		var size:=Vector3(length,length*rng.randf_range(.36,.60),length*rng.randf_range(.58,.89))
		var rim:=Stone.outline(rng,p,size,tangent.angle()+rng.randf_range(-.46,.46),1,true)
		var legal:=true
		for q in rim:
			if not _safe(q,.15): legal=false
		if not legal: continue
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var where:=Vector3(p.x,Land.raw(p.x,p.y),p.y)
		Stone.write(st,where,p,rim,size.y,1,true,sample,rng)
		st.index()
		rocks.append(_mesh(st.commit(),where,146.,true))
		stats.bloques+=1
		break

func _mesh(mesh:Mesh,pos:Vector3,distance:float,shadow:bool) -> MeshInstance3D:
	var i:=MeshInstance3D.new()
	i.name="CantosDeLago"
	i.mesh=mesh
	i.position=pos
	i.material_override=material_stone
	i.visibility_range_end=distance
	i.visibility_range_end_margin=8.
	i.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	i.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	i.set_meta("no_toon",true)
	add_child(i)
	return i

func register(world) -> void:
	var solid:=0
	for rock in rocks:
		var faces:=rock.mesh.get_faces()
		for i in faces.size(): faces[i]=rock.to_global(faces[i])
		solid+=int(Solid._install_piece(world,faces,PackedVector3Array(),Lake.LEVEL-Land.WATER_LEVEL))
	for t in trees:
		world.cols.add_col_h(t.x,t.y,.49*t.z,6.5*t.z,Land.ground(t.x,t.y),"pino_aliso")
	print("VALLE_LAGO_COL rocas=",solid," pinos=",trees.size())
