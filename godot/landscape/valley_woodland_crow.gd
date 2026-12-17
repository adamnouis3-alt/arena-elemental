extends RefCounted
## Corneja solitaria en el borde del Pinar de la Ribera.
const Land := preload("res://landscape/valley_data.gd")
const Flight := preload("res://landscape/valley_crow_flight.gd")
const Wood := preload("res://landscape/valley_crow_end_grain.gdshader")
const BARK_COLOR := preload("res://landscape/assets/mature-pine-mid_bark-color.jpg")
const BARK_NORMAL := preload("res://landscape/assets/mature-pine-mid_bark-normal.jpg")
const MODEL := "res://assets/fauna_valle/corneja-posada-godot-v3.glb"
const LIVE_MODEL := "res://assets/fauna_valle/corneja-posada-godot-v3-mirada.glb"
const GAZE := &"mirada_posada"
const SITE := Vector2(-171.,156.4)
const VIEWPOINT := Vector2(-167.5,153.5)
const NAME := &"MiradorDeLaCorneja"
const TAG := &"tocon_corneja"
const PERCH_HEIGHT := 1.38
const TRUNK_RADIUS := .24
const CROW_RANGE := 31.
const CROW_MARGIN := 2.5
const FOOT_INSET := .0008
const OUTLINE_COUNT := 32

static func install(valley: Node3D) -> Node3D:
	if OS.get_cmdline_user_args().has("--corneja-base"): return null
	var installed := valley.get_node_or_null(NodePath(NAME)) as Node3D
	if installed != null: return installed
	var pose_base := OS.get_cmdline_user_args().has("--corneja-mirada-base")
	var model: String = LIVE_MODEL if not pose_base and ResourceLoader.exists(LIVE_MODEL,"PackedScene") else MODEL
	var packed := load(model) as PackedScene if ResourceLoader.exists(model,"PackedScene") else null
	if packed == null:
		push_warning("Corneja: falta importar " + MODEL)
		return null
	var bird := packed.instantiate() as Node3D
	var raw_y := Land.raw(SITE.x,SITE.y)
	var vista := Node3D.new()
	vista.name = NAME
	vista.position = Vector3(SITE.x,raw_y,SITE.y)

	var stump := MeshInstance3D.new()
	stump.name = "ToconDePino"
	stump.mesh = _deadwood(raw_y)
	stump.visibility_range_end = 76.
	stump.visibility_range_end_margin = 4.
	stump.set_meta("no_toon",true)
	vista.add_child(stump)

	bird.name = "CornejaPosada"
	# El -Z del modelo lleva los dedos hacia delante. Centra ambos pies sobre la testa.
	bird.rotation.y = .32
	bird.position = Vector3(.019,PERCH_HEIGHT-FOOT_INSET,.057)
	vista.add_child(bird)
	for mesh: MeshInstance3D in bird.find_children("*","MeshInstance3D",true,false):
		mesh.visibility_range_end = CROW_RANGE
		mesh.visibility_range_end_margin = CROW_MARGIN
		mesh.set_meta("no_toon",true)
	valley.add_child(vista)
	var player := bird.find_child("AnimationPlayer",true,false) as AnimationPlayer
	if player != null and player.has_animation(GAZE):
		player.play(GAZE)
		player.active = false
		vista.set_meta("corneja_anim",player)
	# A missing articulated asset degrades to the original static perch, never unrigged flight.
	if model==LIVE_MODEL and not OS.get_cmdline_user_args().has("--corneja-vuelo-base"):
		var flight:=Flight.new()
		vista.add_child(flight)
		flight.install(bird,player,CROW_RANGE,CROW_MARGIN)
		vista.set_meta("bird_flight",flight)
	return vista


static func register(valley: Node3D, world) -> void:
	var vista:=valley.get_node_or_null(NodePath(NAME))
	if vista==null: return
	if vista.has_meta("bird_flight"):
		var flight:=vista.get_meta("bird_flight") as Flight
		if flight!=null: flight.bind_clearance(world.cols)
	for col: Dictionary in world.cols.near_cols(SITE.x,SITE.y):
		if col.t == TAG and Vector2(col.x,col.z).distance_squared_to(SITE) < .000001: return
	var base := Land.ground(SITE.x,SITE.y)-.08
	world.cols.add_col_h(SITE.x,SITE.y,TRUNK_RADIUS,PERCH_HEIGHT+.045,base,TAG)


static func _deadwood(raw_y: float) -> ArrayMesh:
	var sides := SurfaceTool.new()
	sides.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark_material := StandardMaterial3D.new()
	bark_material.albedo_color = Color("#bdb7a9")
	bark_material.albedo_texture = BARK_COLOR
	bark_material.normal_enabled = true
	bark_material.normal_texture = BARK_NORMAL
	bark_material.normal_scale = .72
	bark_material.roughness = .94
	sides.set_material(bark_material)

	var cap := SurfaceTool.new()
	cap.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := ShaderMaterial.new()
	wood.shader = Wood
	cap.set_material(wood)
	var rings: Array[PackedVector3Array] = []
	var radii := [.30,.283,.26,.242,.242,.143]
	var heights := [0.,.23,.69,1.10,PERCH_HEIGHT,PERCH_HEIGHT]
	var root_flare := [.40,.16,.026,0.,0.,0.]
	var drift := [Vector2.ZERO,Vector2(-.028,.014),Vector2(-.052,-.016),
		Vector2(-.022,-.018),Vector2.ZERO,Vector2.ZERO]
	var cap_start := radii.size()-2
	for row in radii.size():
		var ring := PackedVector3Array()
		for i in OUTLINE_COUNT:
			var angle := TAU*float(i)/OUTLINE_COUNT
			var az := Vector2.from_angle(angle+.024*sin(angle*11.))
			var ridges := 1. + .11*cos(angle*3.+.65) + .072*sin(angle*5.) + .055*cos(angle*11.)
			var root := pow(maxf(0.,cos(angle*4.+.85)),6.)
			var r: float = radii[row]*ridges + root*root_flare[row]
			var offset: Vector2 = az*r+drift[row]
			var height: float = heights[row]
			if row == 0:
				height = Land.raw(SITE.x+offset.x,SITE.y+offset.y)-raw_y-.135
			elif row == cap_start:
				# Rebaja el borde astillado sin modificar el asiento plano de los dedos.
				height += .030*pow(maxf(0.,cos(angle-2.27)),10.)
				height -= .032*pow(maxf(0.,cos(angle-.52)),15.)
				height += .009*sin(angle*7.+.9)+.004*cos(angle*13.)
			elif row < cap_start:
				height += .055*sin(angle*4.+row)
			ring.append(Vector3(offset.x,height,offset.y))
		rings.append(ring)

	for i in OUTLINE_COUNT:
		var j := (i+1)%OUTLINE_COUNT
		var bark := Color("#786758").lerp(Color("#484338"),.5+.5*sin(float(i)*1.68))
		for row in cap_start:
			var a := rings[row][i]
			var b := rings[row][j]
			var c := rings[row+1][j]
			var d := rings[row+1][i]
			var u := float(i)*.0613
			var v := float(i+1)*.0613
			_face(sides,a,b,c,Vector2(u,a.y),Vector2(v,b.y),Vector2(v,c.y),bark,0.)
			_face(sides,a,c,d,Vector2(u,a.y),Vector2(v,c.y),Vector2(u,d.y),bark,0.)
		var rim := bark.lerp(Color("#8b7960"),.68)
		var heart := Color("#88755c").darkened(.09)
		var edge := rings[cap_start]
		var seat := rings[cap_start+1]
		_cut(cap,edge[i],edge[j],seat[j],rim)
		_cut(cap,edge[i],seat[j],seat[i],rim)
		_cut(cap,seat[i],seat[j],Vector3(0.,PERCH_HEIGHT,0.),heart)
	sides.generate_tangents()
	return cap.commit(sides.commit())


static func _cut(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tone: Color) -> void:
	_face(st,a,b,c,Vector2(a.x,a.z),Vector2(b.x,b.z),Vector2(c.x,c.z),tone,1.)


static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		uv_a: Vector2, uv_b: Vector2, uv_c: Vector2, tone: Color, cut: float) -> void:
	st.set_normal((c-a).cross(b-a).normalized())
	st.set_color(tone)
	st.set_uv2(Vector2(cut,4.))
	st.set_uv(uv_a)
	st.add_vertex(a)
	st.set_uv(uv_b)
	st.add_vertex(b)
	st.set_uv(uv_c)
	st.add_vertex(c)
