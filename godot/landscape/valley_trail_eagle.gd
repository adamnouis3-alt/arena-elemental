extends RefCounted
## Águila de la Umbría, posadero conservado más vuelo costero opcional de rollback.
const Land:=preload("res://landscape/valley_data.gd")
const Trail:=preload("res://landscape/valley_coast_trail.gd")
const TAG:=&"mirador_umbria_percha"
const Flight:=preload("res://landscape/valley_eagle_flight.gd")
const MODEL:="res://assets/fauna_valle/aguila.glb"
const SITE:=Vector2(2.35,.27)
const HEIGHT:=1.73
const TOE_Y:=.0017
const RANGE:=54.

static func install(shelter:Node3D, wood:ShaderMaterial, face:Callable)->void:
	if not ResourceLoader.exists(MODEL): return
	var packed:=load(MODEL) as PackedScene
	if packed==null: return
	var pos:=shelter.transform*Vector3(SITE.x,0.,SITE.y)
	var xz:=Vector2(pos.x,pos.z)
	var profile:=Trail.profile(xz)
	if profile.x-profile.z<3.25: return
	var raw_y:=Land.raw(xz.x,xz.y)
	var support:=Node3D.new()
	support.name="PerchaDeLaUmbria"
	support.position=Vector3(SITE.x,raw_y-shelter.position.y,SITE.y)
	shelter.add_child(support)
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sizes:=PackedFloat32Array([.258,.273,.257,.244,.267,.255,.273,.250,.241])
	var rings:Array[PackedVector3Array]=[]
	for ring in 3:
		var pts:=PackedVector3Array()
		for i in sizes.size():
			var a:=Vector2.from_angle(float(i)*TAU/float(sizes.size())+.204)
			var r:=sizes[i]*(1.08 if ring==0 else .98)
			var y:=HEIGHT if ring==2 else .29
			if ring==0:
				var p:=support.transform*Vector3(a.x*r,0.,a.y*r)
				var w:=shelter.transform*p
				y=Land.raw(w.x,w.z)-raw_y-.092
			pts.append(Vector3(a.x*r,y,a.y*r))
		rings.append(pts)
	for i in sizes.size():
		var j:=(i+1)%sizes.size()
		var tone:=Color("#91806c").darkened(.14+.049*float(i%3))
		for k in 2:
			var a:=rings[k][i]
			var b:=rings[k][j]
			var c:=rings[k+1][j]
			var d:=rings[k+1][i]
			var across:=(b-a).normalized()
			var normal:=Vector3(a.x+b.x,0.,a.z+b.z).normalized()
			face.call(mesh,a,b,c,normal,a,across,Vector3.UP,tone,float(i))
			face.call(mesh,a,c,d,normal,a,across,Vector3.UP,tone,float(i))
		var cap:=Vector3(0.,HEIGHT,0.)
		face.call(mesh,cap,rings[2][i],rings[2][j],Vector3.UP,cap,Vector3.RIGHT,Vector3.BACK,Color("#9a8974"),42.,1.)
	var pedestal:=MeshInstance3D.new()
	pedestal.name="ToconCurado"
	pedestal.mesh=mesh.commit()
	pedestal.material_override=wood
	_cull(pedestal)
	support.add_child(pedestal)
	var eagle:=packed.instantiate() as Node3D
	if eagle==null:
		support.queue_free()
		return
	eagle.name="AguilaRealPosada"
	eagle.position.y=HEIGHT-TOE_Y
	eagle.rotation.y=-.23
	support.add_child(eagle)
	for m:MeshInstance3D in eagle.find_children("*","MeshInstance3D",true,false): _cull(m)
	var cap_y:=raw_y-Land.WATER_LEVEL+HEIGHT
	var photo_offset:=Vector2(shelter.basis.z.x,shelter.basis.z.z)*4.65-Vector2(shelter.basis.x.x,shelter.basis.x.z)*2.2
	var photo_xz:=xz+photo_offset
	var eye:=Vector3(photo_xz.x,Land.ground(photo_xz.x,photo_xz.y)+2.13,photo_xz.y)
	shelter.set_meta("eagle",{"xz":xz,"cap_y":cap_y,"camera":eye,
		"target":Vector3(xz.x,cap_y+.61,xz.y),"path_gap":profile.x-profile.z,"perch_triangles":45})

	if not OS.get_cmdline_user_args().has(Flight.BASE_FLAG):
		var flight:=Flight.new()
		support.add_child(flight)
		flight.hide()
		flight.bind(eagle)
		shelter.set_meta("bird_flight",flight)

static func _cull(m:MeshInstance3D)->void:
	m.visibility_range_end=RANGE
	m.visibility_range_end_margin=4.
	m.set_meta("no_toon",true)

static func register(shelter:Node3D,world)->void:
	if not shelter.has_meta("eagle"): return
	var at:Vector2=shelter.get_meta("eagle").xz
	for col:Dictionary in world.cols.near_cols(at.x,at.y):
		if col.t==TAG and at.distance_squared_to(Vector2(col.x,col.z))<.000001: return
	world.cols.add_col_h(at.x,at.y,.179,HEIGHT,Land.ground(at.x,at.y),TAG)
