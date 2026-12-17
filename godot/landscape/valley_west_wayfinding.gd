extends RefCounted
## Una sola placa de entrada en la ruta real al oeste. No indica bifurcaciones ni fauna.
const Land:=preload("res://landscape/valley_data.gd")
const Forest:=preload("res://landscape/forest_plan.gd")
const Timber:=preload("res://landscape/valley_trail_shelter.gd")
const Grain:=preload("res://landscape/valley_trail_shelter_wood.gdshader")
const NAME:=&"UmbralPinarDeLaRibera"
const FLAG:="--umbral-pinar-base"
const TITLE:="Pinar de la Ribera"
const START_INDEX:=10
const END_INDEX:=17
const HALF_BOARD:=.814
const RANGE:=68.

static func enabled()->bool:
	return Forest.enabled() and not OS.get_cmdline_user_args().has(FLAG)

static func route()->PackedVector2Array:
	var layout:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://landscape/data/layout.json"))
	var out:=PackedVector2Array()
	for p:Array in layout.lanes.west:
		out.append(Vector2(float(p[0]),float(p[1])))
	return out

static func _height(p:Vector2)->float:
	return Land.ground(p.x,p.y)

static func _slope(at:Vector2)->float:
	return Vector2(_height(at+Vector2(.5,0.))-_height(at-Vector2(.5,0.)),
		_height(at+Vector2(0.,.5))-_height(at-Vector2(0.,.5))).length()

static func _tree_clear(world,at:Vector2)->float:
	var separation:=INF
	for col:Dictionary in world.cols.near_cols(at.x,at.y):
		if not bool(col.get("off",false)):
			separation=minf(separation,at.distance_to(Vector2(col.x,col.z))-float(col.r))
	return separation

static func site(world)->Dictionary:
	var path:=route()
	for i:int in [14,13,9,10,12,15]:
		var on_path:=path[i]
		var forward:=(path[i+1]-path[i-1]).normalized()
		var outward:=Vector2(forward.y,-forward.x)
		var along:=outward.rotated(-.24)
		for ds:float in [7.6,8.35,9.25,10.05]:
			var p:=on_path+outward*ds
			var h:=_height(p)
			var cover:=Forest.zone_cover(p,Forest.WOODS[0])
			if h<=3. or cover<.14 or _slope(p)>.23: continue
			if _tree_clear(world,p)<2.5: continue
			var road_clear:=true
			var profile_edge:=0.
			for k in range(32):
				var t:=float(k)*.25
				var sample:=on_path+outward*t
				if Land.raw(sample.x,sample.y,1)>.14: profile_edge=t
			for dx:float in [-HALF_BOARD,-.42,0.,.40,HALF_BOARD]:
				var foot:=p+along*dx
				if Land.raw(foot.x,foot.y,1)>.028 or _height(foot)<3.: road_clear=false
			var margin:=ds-profile_edge-HALF_BOARD
			if not road_clear or margin<1.6: continue
			return {"point":p,"y":h,"index":i,"tread":on_path,"margin":margin,"forest":cover,
				"forward":forward,"along":along,"obstacle_gap":_tree_clear(world,p)}
	return {}

static func install(valley:Node3D,world)->Node3D:
	if not enabled(): return null
	var existing:=valley.get_node_or_null(NodePath(NAME)) as Node3D
	if existing!=null: return existing
	var found:=site(world)
	if found.is_empty(): return null
	var p:Vector2=found.point
	var along:Vector2=found.along
	var sign_node:=Node3D.new()
	sign_node.name=NAME
	valley.add_child(sign_node)
	sign_node.position=Vector3(p.x,Land.raw(p.x,p.y)-.025,p.y)
	sign_node.rotation.y=atan2(-along.y,along.x)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng:=RandomNumberGenerator.new()
	rng.seed=401662
	Timber._beam(st,Vector3(-.25,-.27,.01),Vector3(-.226,1.154,-.014),
		Vector2(.182,.155),Vector3.RIGHT,Color("#776149"),rng,true)
	_panel(st)
	var mesh:=MeshInstance3D.new()
	mesh.name="RobleCurtidoTallado"
	mesh.mesh=st.commit()
	var mat:=ShaderMaterial.new()
	mat.shader=Grain
	mesh.material_override=mat
	mesh.visibility_range_end=RANGE
	mesh.visibility_range_end_margin=4.
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.set_meta("no_toon",true)
	sign_node.add_child(mesh)
	for side:float in [-1.,1.]:
		var title:=Label3D.new()
		title.name="NombreCaraPositiva" if side>0. else "NombreCaraNegativa"
		title.text=TITLE
		title.modulate=Color("#dac199")
		title.font_size=40
		title.pixel_size=.00298
		title.outline_size=0
		title.shaded=true
		title.double_sided=false
		title.alpha_cut=Label3D.ALPHA_CUT_DISCARD
		title.position=Vector3(.082*side,1.259,side*.0398)
		title.rotation.y=0. if side>0. else PI
		title.visibility_range_end=38.
		title.visibility_range_end_margin=4.
		title.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_node.add_child(title)
	var route_points:=route()
	var view:Vector2=route_points[found.index]-Vector2(found.forward)*4.3
	found["camera"]=Vector3(view.x,_height(view)+1.62,view.y)
	found["aim"]=Vector3(p.x,_height(p)+1.25,p.y)
	found["faces"]=1
	found["triangles"]=mesh.mesh.surface_get_array_len(0)/3
	sign_node.set_meta("rastro",found)
	return sign_node

static func _panel(st:SurfaceTool)->void:
	var outline:=PackedVector2Array([
		Vector2(-.805,1.112),Vector2(.787,1.120),Vector2(.814,1.151),Vector2(.799,1.369),
		Vector2(.759,1.406),Vector2(.368,1.403),Vector2(.31,1.415),Vector2(-.781,1.417),Vector2(-.809,1.367),
	])
	var indices:=Geometry2D.triangulate_polygon(outline)
	var age:=Color("#77604b")
	for side:float in [-1.,1.]:
		for t in range(0,indices.size(),3):
			var a:=outline[indices[t]]
			var b:=outline[indices[t+1]]
			var c:=outline[indices[t+2]]
			_face(st,a,b,c,.037*side,side,age,32.4)
		# La silueta incisa del pino aparece a la izquierda según se mira cada cara.
		var left:=-.624*side
		var stain:=Color("#3c3429")
		_face(st,Vector2(left-.017,1.166),Vector2(left+.016,1.166),Vector2(left,1.304),.0384*side,side,stain,32.)
		for i in 3:
			var y:=1.211+float(i)*.047
			var w:=.081-float(i)*.014
			_face(st,Vector2(left-w,y-.004),Vector2(left+w,y+.001),Vector2(left+.014,y+.068),.0384*side,side,stain,32.)
	for i in outline.size():
		var a:=outline[i]
		var b:=outline[(i+1)%outline.size()]
		var outward:=Vector3(b.y-a.y,a.x-b.x,0.)
		var u:=Vector3.UP
		var v:=Vector3.RIGHT
		Timber._wood_face(st,Vector3(a.x,a.y,-.037),Vector3(b.x,b.y,-.037),Vector3(b.x,b.y,.037),
			outward,Vector3.ZERO,u,v,age.darkened(.16),.25)
		Timber._wood_face(st,Vector3(a.x,a.y,-.037),Vector3(b.x,b.y,.037),Vector3(a.x,a.y,.037),
			outward,Vector3.ZERO,u,v,age.darkened(.16),.25)

static func _face(st:SurfaceTool,a:Vector2,b:Vector2,c:Vector2,z:float,sign_f:float,tint:Color,seed:float)->void:
	Timber._wood_face(st,Vector3(a.x,a.y,z),Vector3(b.x,b.y,z),Vector3(c.x,c.y,z),
		Vector3(0.,0.,sign_f),Vector3.ZERO,Vector3.UP,Vector3.RIGHT,tint,seed)
