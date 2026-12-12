extends RefCounted

static func emit3(st: SurfaceTool,p:Vector3,c:Color,t:float) -> void:
	st.set_color(c)
	st.set_uv(Vector2(0.,t))
	st.add_vertex(p)

# Each blade or twig has a three-sided cross-section and a closed tip.
static func blade(st: SurfaceTool,p0:Vector3,p1:Vector3,p2:Vector3,w:float,c:Color) -> void:
	var direction := (p2-p0).normalized()
	var sideways := direction.cross(Vector3.UP).normalized()
	if sideways.length_squared()<.2: sideways = direction.cross(Vector3.RIGHT).normalized()
	var other := direction.cross(sideways).normalized()
	for k in range(3):
		var a := float(k)*TAU/3.
		var b := float(k+1)*TAU/3.
		var l := (cos(a)*sideways+sin(a)*other)*w
		var r := (cos(b)*sideways+sin(b)*other)*w
		emit3(st,p0+l,c,0.)
		emit3(st,p1+l*.65,c,.56)
		emit3(st,p0+r,c,0.)
		emit3(st,p0+r,c,0.)
		emit3(st,p1+l*.65,c,.56)
		emit3(st,p1+r*.65,c,.56)
		emit3(st,p1+l*.65,c,.56)
		emit3(st,p2,c,1.)
		emit3(st,p1+r*.65,c,.56)

static func layer_vertex(st: SurfaceTool,p:Vector3,c:Color,kind:float) -> void:
	st.set_color(c)
	st.set_uv(Vector2(kind,.55))
	st.add_vertex(p)

static func crown_piece(st: SurfaceTool,center:Vector3,out:Vector3,lateral:Vector3,rr:RandomNumberGenerator) -> void:
	var points: Array[Vector3] = []
	var sx := rr.randf_range(.39,.76)
	var sy := rr.randf_range(.30,.57)
	var sz := rr.randf_range(.44,.91)
	var n := 7
	for ring in range(3):
		var y := (float(ring)-1.)*.61
		var widen := float([.49,1.0,.62][ring])
		for k in range(n):
			var a := (float(k)+float(ring)*.32)*TAU/float(n)
			var jitter := rr.randf_range(.61,1.25)
			points.append(center+Vector3.UP*(y*sy+rr.randf_range(-.10,.10))+out*(cos(a)*sx*widen*jitter)+lateral*(sin(a)*sz*widen*jitter))
	var top := center+Vector3.UP*sy*.90+out*sx*.21
	var bottom := center-Vector3.UP*sy*.81-out*sx*.16
	var tint := Color("#3d5030").lerp(Color("#697448"),rr.randf())
	for k in range(n):
		var kn := (k+1)%n
		layer_vertex(st,bottom,tint,1.)
		layer_vertex(st,points[k],tint,1.)
		layer_vertex(st,points[kn],tint,1.)
		for j in range(2):
			var a := j*n+k
			var b := j*n+kn
			layer_vertex(st,points[a],tint,1.)
			layer_vertex(st,points[a+n],tint,1.)
			layer_vertex(st,points[b],tint,1.)
			layer_vertex(st,points[b],tint,1.)
			layer_vertex(st,points[a+n],tint,1.)
			layer_vertex(st,points[b+n],tint,1.)
		layer_vertex(st,top,tint,1.)
		layer_vertex(st,points[2*n+kn],tint,1.)
		layer_vertex(st,points[2*n+k],tint,1.)

static func tree(seed: int, sprigs: Array) -> Mesh:
	var rr := RandomNumberGenerator.new()
	rr.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var lean := rr.randf_range(-.48,.46)
	var trunk := Color("#514135")
	var stem: Array[Vector3] = []
	for row in range(10):
		var t := float(row)/9.
		var r := .040+.36*pow(1.-t,1.27)
		for j in range(8):
			var a := j*TAU/8.
			stem.append(Vector3(lean*t*t+r*cos(a),13.9*t,.16*sin(t*3.)+r*sin(a)))
	for row in range(9):
		for j in range(8):
			var a := row*8+j
			var b := row*8+(j+1)%8
			for ii in [a,b,a+8,b,b+8,a+8]:
				layer_vertex(st,stem[ii],trunk,0.)
	for j in range(72):
		var row: Array = sprigs[(seed*13+j*23)%sprigs.size()]
		var p := Vector3(row[0]*1.18,row[1]*.95,row[2]*1.16)
		var join := Vector3(row[3],row[4]*.95,row[5])
		var out := Vector3(p.x,0.,p.z).normalized()
		var lateral := Vector3(-out.z,0.,out.x)
		p += Vector3(lean*pow(p.y/14.,2.),0.,0.)
		blade(st,join,join.lerp(p,.60)-Vector3.UP*.11,p,.045,trunk)
		crown_piece(st,p,out,lateral,rr)
	st.generate_normals()
	return st.commit()

static func tuft(seed: int, dry: bool) -> Mesh:
	var rr := RandomNumberGenerator.new()
	rr.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var c0 := Color("#5d5834") if dry else Color("#40512a")
	var c1 := Color("#8b8047") if dry else Color("#747b42")
	for i in range(13):
		var a := rr.randf_range(0,TAU)
		var d := Vector3(cos(a),0,sin(a))
		var h := rr.randf_range(.085,.245)
		var root := d*rr.randf_range(.008,.08)
		var q := root+Vector3.UP*h*.61+d*h*.21
		var r := root+Vector3.UP*h+d*h*rr.randf_range(.56,.91)
		blade(st,root,q,r,rr.randf_range(.0034,.009),c0.lerp(c1,rr.randf()))
	st.generate_normals()
	return st.commit()
