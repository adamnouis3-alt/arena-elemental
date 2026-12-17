extends RefCounted
## Señales pequeñas de madera lavada. Se plantan fuera del paso y de la línea de temporales.
const Land:=preload("res://landscape/valley_data.gd")
const RoutePath:="res://landscape/valley_coast_trail.gd"
const Coast:=preload("res://landscape/valley_coast.gd")
const BLOCK_Y:=.95
const RANGE:=94.
const SIGNS:=[
	{"id":"CruceDeLevante","at":Vector2(385.,362.),"side":1.,"target":Vector2(451.,373.),"dest":"Playa de Levante","angle":.58},
	{"id":"DesvioDelAfluente","at":Vector2(590.,369.),"side":-1.,"target":Vector2(611.,351.),"dest":"Afluente de la Umbría","angle":-.38},
	{"id":"AccesoALaPlaya","at":Vector2(739.,483.),"side":-1.,"target":Vector2(758.,501.),"dest":"Playa de Levante","angle":.59},
]
const CAIRNS:=[
	Vector3(461.,374.,-1.),Vector3(537.,352.,1.),
	Vector3(649.,426.,-1.),Vector3(712.,459.,1.)
]
const FALLBACK:= [
	Vector2(375.83,359.89),Vector2(392.,363.),Vector2(428.,365.),Vector2(463.,374.),
	Vector2(496.,366.),Vector2(533.,352.),Vector2(566.,346.),Vector2(580.,351.),
	Vector2(589.,367.),Vector2(593.,387.),Vector2(603.,407.),Vector2(621.,420.),
	Vector2(650.,425.),Vector2(680.,447.),Vector2(714.,461.),Vector2(736.,481.),
	Vector2(750.,489.),Vector2(758.,501.),
]

static func route() -> PackedVector2Array:
	var planned:GDScript=load(RoutePath) if ResourceLoader.exists(RoutePath) else null
	if planned!=null and planned.has_method("centerline"):
		return planned.centerline()
	return PackedVector2Array(FALLBACK)

static func nearest(p:Vector2,line:PackedVector2Array) -> Dictionary:
	var d2:=INF
	var found:=Vector2.ZERO
	var forward:=Vector2.RIGHT
	for i in line.size()-1:
		var v:=line[i+1]-line[i]
		var l:=v.length_squared()
		if l<.0001: continue
		var q:=line[i]+v*clampf((p-line[i]).dot(v)/l,0.,1.)
		var d:=p.distance_squared_to(q)
		if d>=d2: continue
		d2=d
		found=q
		forward=v.normalized()
	return {"distance":sqrt(d2),"at":found,"dir":forward}

static func spot(mark:Vector2,bias:float,line:PackedVector2Array,is_sign:bool) -> Vector2:
	var chosen:=nearest(mark,line)
	var a:Vector2=chosen.at
	var tangent:Vector2=chosen.dir
	var normal:=Vector2(-tangent.y,tangent.x)
	var margin:=3.65 if is_sign else 3.05
	# Busca solo a pocos metros de la referencia, nunca en el propio camino o en un sitio inundado.
	for side:float in [bias,-bias]:
		for longitudinal:float in [0.,1.5,-1.5,3.8,-3.8,6.2,-6.2]:
			for offset:float in [margin,margin+.72,margin+1.5,margin+2.35]:
				var p:=a+normal*side*offset+tangent*longitudinal
				if nearest(p,line).distance<margin-.34: continue
				if absf(p.x)>Land.HALF_X-2. or absf(p.y)>Land.HALF_Z-2.: continue
				if Land.raw(p.x,p.y)<Land.WATER_LEVEL+BLOCK_Y or Land.raw(p.x,p.y,2)>.28: continue
				if p.x>=718. and Coast.band(p.y)>.25 and p.x>Coast.shoreline(p.y)-5.:
					continue
				var dx:=Land.raw(p.x+.65,p.y)-Land.raw(p.x-.65,p.y)
				var dz:=Land.raw(p.x,p.y+.65)-Land.raw(p.x,p.y-.65)
				if Vector2(dx,dz).length()>(.52 if is_sign else .40): continue
				return p
	return Vector2.INF

static func install(landscape:Node3D) -> Node3D:
	var markers:=Node3D.new()
	markers.name="SenalesDeLevante"
	landscape.add_child(markers)
	if not Coast.enabled() or OS.get_cmdline_user_args().has("--senales-levante-base"): return markers
	var line:=route()
	var sample:=Callable(landscape,"height")
	var wood:=StandardMaterial3D.new()
	wood.albedo_texture=preload("res://landscape/assets/mature-pine-near_bark-color.jpg")
	wood.albedo_color=Color("#b09e86")
	wood.roughness=.94
	wood.metallic_specular=.18
	wood.vertex_color_use_as_albedo=true
	wood.vertex_color_is_srgb=true
	var pin:=StandardMaterial3D.new()
	pin.albedo_color=Color("#493932")
	pin.roughness=.84
	pin.metallic=.55
	pin.metallic_specular=.26
	var stone:=StandardMaterial3D.new()
	stone.albedo_texture=preload("res://landscape/assets/cliff.jpg")
	stone.roughness=.95
	stone.vertex_color_use_as_albedo=true
	stone.vertex_color_is_srgb=true
	var placements:Array[Dictionary]=[]
	var rng:=RandomNumberGenerator.new()
	rng.seed=591997
	for entry:Dictionary in SIGNS:
		var p:=spot(entry.at,entry.side,line,true)
		if p==Vector2.INF: continue
		var direction:Vector2=(entry.target as Vector2)-p
		var axis:=direction.normalized().rotated(entry.angle)
		mark_sign(markers,p,float(sample.call(p)),axis,entry,wood,pin,rng)
		placements.append({"kind":"senal","xz":p,"distance":float(nearest(p,line).distance)})
	for entry:Vector3 in CAIRNS:
		var p:=spot(Vector2(entry.x,entry.y),entry.z,line,false)
		if p==Vector2.INF: continue
		var slope:=Vector2((float(sample.call(p+Vector2(.6,0.)))-float(sample.call(p-Vector2(.6,0.))))/1.2,
			(float(sample.call(p+Vector2(0.,.6)))-float(sample.call(p-Vector2(0.,.6))))/1.2)
		mark_cairn(markers,p,float(sample.call(p))-.055,slope,stone,rng)
		placements.append({"kind":"hito","xz":p,"distance":float(nearest(p,line).distance)})
	markers.set_meta("placements",placements)
	print("VALLE_SENALES ",placements.size()," referencias fuera del paso ",placements)
	return markers

static func mark_sign(parent:Node3D,p:Vector2,y:float,axis:Vector2,entry:Dictionary,wood:Material,pin:Material,rng:RandomNumberGenerator) -> void:
	var support:=Node3D.new()
	support.name=entry.id
	parent.add_child(support)
	support.position=Vector3(p.x,y,p.y)
	# El eje local X marca el destino, pero el giro hace las dos caras legibles desde el sendero.
	support.rotation.y=atan2(-axis.y,axis.x)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	faceted_block(st,Vector3(-.333,-.28,0.),Vector3(.145,1.98,.14),.036,rng,true)
	var board:=PackedVector2Array([Vector2(-.76,1.31),Vector2(.69,1.33),Vector2(.68,1.26),
		Vector2(.98,1.46),Vector2(.67,1.66),Vector2(.69,1.58),Vector2(-.75,1.60)])
	panel(st,board,.052,rng)
	var small:=PackedVector2Array([Vector2(-.40,1.047),Vector2(.29,1.056),Vector2(.28,1.19),Vector2(-.408,1.18)])
	panel(st,small,.036,rng)
	var timber:=node_mesh(support,"TablaDePinoCurtida",st.commit(),wood,true)
	timber.set_meta("landscape_prop","wayfinding")
	var pinst:=SurfaceTool.new()
	pinst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in [-.058,.058]:
		for x in [-.39,.60]:
			faceted_block(pinst,Vector3(x,1.399,z),Vector3(.025,.027,.016),.0025,rng,false)
	node_mesh(support,"PasadoresOxidados",pinst.commit(),pin,false)
	for side:float in [-1.,1.]:
		var letters:=Label3D.new()
		letters.name="LetrasTalladasFrente" if side>0. else "LetrasTalladasDorso"
		letters.text=String(entry.dest).to_upper()
		letters.modulate=Color("#d0bfa1")
		letters.outline_size=0
		letters.font_size=28
		letters.pixel_size=.00213
		letters.shaded=true
		letters.double_sided=false
		letters.alpha_cut=Label3D.ALPHA_CUT_DISCARD
		letters.position=Vector3(-.035,1.458,side*.055)
		letters.rotation.y=0. if side>0. else PI
		letters.visibility_range_end=56.
		letters.visibility_range_end_margin=3.
		letters.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		support.add_child(letters)
		var dash:=Label3D.new()
		dash.name="MarcaDeRutaFrente" if side>0. else "MarcaDeRutaDorso"
		dash.text="LEVANTE"
		dash.modulate=Color("#c1a77b")
		dash.outline_size=0
		dash.font_size=25
		dash.pixel_size=.00188
		dash.shaded=true
		dash.double_sided=false
		dash.alpha_cut=Label3D.ALPHA_CUT_DISCARD
		dash.position=Vector3(-.06,1.121,side*.038)
		dash.rotation.y=letters.rotation.y
		dash.visibility_range_end=38.
		dash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		support.add_child(dash)

static func mark_cairn(parent:Node3D,p:Vector2,y:float,slope:Vector2,stone:Material,rng:RandomNumberGenerator) -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h:=0.
	var step_sizes:=[Vector3(.62,.17,.50),Vector3(.47,.135,.39),Vector3(.32,.107,.28),Vector3(.20,.089,.16)]
	if rng.randf()<.32: step_sizes.pop_back()
	for i in step_sizes.size():
		var a:=rng.randf_range(-.4,.4)
		var dim:Vector3=step_sizes[i]*rng.randf_range(.89,1.15)
		var ring:Array[PackedVector3Array]=[]
		for layer in 3:
			var row:=PackedVector3Array()
			for k in 9:
				var arc:=float(k)*TAU/9.+a+float(layer)*.14
				var outer:float=[.78,1.,.61][layer]
				var q:=Vector2(cos(arc),sin(arc))*Vector2(dim.x,dim.z)*(.50*outer*rng.randf_range(.82,1.12))
				var wiggle:=rng.randf_range(-.11,.12)*dim.y
				row.append(Vector3(q.x+float(i)*.016,h+float(layer)*dim.y*.46+wiggle+(slope.dot(q) if i==0 else .30*slope.dot(q)),q.y-float(i)*.011))
			ring.append(row)
		for j in 2:
			for k in 9:
				var next:=(k+1)%9
				var normal:=Vector3(ring[j][k].x,0.,ring[j][k].z)
				var col:=Color("#aeac9a").lerp(Color("#847f6a"),rng.randf())
				quad(st,ring[j][k],ring[j][next],ring[j+1][next],ring[j+1][k],normal,col,true)
		for k in 9:
			face(st,ring[2][k],ring[2][(k+1)%9],Vector3(float(i)*.016,h+dim.y,-float(i)*.011),Vector3.UP,Color("#b9b29f"),true)
		h+=dim.y*.89
	var node:=node_mesh(parent,"HitoDeCaliza",st.commit(),stone,false)
	node.position=Vector3(p.x,y,p.y)
	node.set_meta("landscape_prop","cairn")

static func node_mesh(parent:Node3D,label:String,m:Mesh,mat:Material,shadow:bool) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=label
	node.mesh=m
	node.material_override=mat
	node.set_meta("no_toon",true)
	node.visibility_range_end=RANGE
	node.visibility_range_end_margin=7.
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

static func faceted_block(st:SurfaceTool,base:Vector3,size:Vector3,split:float,rng:RandomNumberGenerator,wood_axis:bool) -> void:
	var h:=size*.5
	var cross:=PackedVector2Array([Vector2(-h.x+split,-h.z),Vector2(h.x-split,-h.z),
		Vector2(h.x,-h.z+split),Vector2(h.x,h.z-split),Vector2(h.x-split,h.z),
		Vector2(-h.x+split,h.z),Vector2(-h.x,h.z-split),Vector2(-h.x,-h.z+split)])
	var a:=PackedVector3Array()
	var b:=PackedVector3Array()
	for q in cross:
		a.append(base+Vector3(q.x,0.,q.y))
		b.append(base+Vector3(q.x+.026*size.y,size.y+rng.randf_range(-split,split),q.y-.019*size.y))
	for i in cross.size():
		var n:=(i+1)%cross.size()
		var outward:=Vector3(cross[i].x+cross[n].x,0.,cross[i].y+cross[n].y)
		var tone:=Color("#e2d5be").lerp(Color("#a69d8f"),rng.randf())
		quad(st,a[i],a[n],b[n],b[i],outward,tone,not wood_axis)
		face(st,b[i],b[n],base+Vector3(.018*size.y,size.y,0.),Vector3.UP,Color("#d2bda0"),true)
		face(st,a[i],a[n],base,Vector3.DOWN,Color("#9a8d7b"),true)

static func panel(st:SurfaceTool,outline:PackedVector2Array,depth:float,rng:RandomNumberGenerator) -> void:
	var front:=PackedVector3Array()
	var back:=PackedVector3Array()
	for p in outline:
		front.append(Vector3(p.x,p.y,depth+rng.randf_range(-.001,.001)))
		back.append(Vector3(p.x,p.y,-depth+rng.randf_range(-.001,.001)))
	var tris:=Geometry2D.triangulate_polygon(outline)
	for i in range(0,tris.size(),3):
		face(st,front[tris[i]],front[tris[i+1]],front[tris[i+2]],Vector3.BACK,Color("#d6c6b0"),true)
		face(st,back[tris[i]],back[tris[i+1]],back[tris[i+2]],Vector3.FORWARD,Color("#cbbda7"),true)
	for i in outline.size():
		var j:=(i+1)%outline.size()
		var delta:=outline[j]-outline[i]
		quad(st,front[i],front[j],back[j],back[i],Vector3(delta.y,-delta.x,0.),Color("#ad9b7f"),true)

static func quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3,col:Color,flat:bool) -> void:
	face(st,a,b,c,n,col,flat)
	face(st,a,c,d,n,col,flat)

static func face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,goal:Vector3,col:Color,flat:bool) -> void:
	var normal:Vector3=(c-a).cross(b-a).normalized()
	if normal.length_squared()<.001: return
	var same:=normal.dot(goal)>=.0
	if not same: normal=-normal
	for p:Vector3 in ([a,b,c] if same else [a,c,b]):
		st.set_normal(normal)
		st.set_color(col)
		# La veta longitudinal sigue el poste o las tablas horizontales.
		st.set_uv(Vector2(p.y*2.7,p.x*.8+p.z*.66) if flat else Vector2((p.x+p.z)*2.1,p.y*.68))
		st.add_vertex(p)
