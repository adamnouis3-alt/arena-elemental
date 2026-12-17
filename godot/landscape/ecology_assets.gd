extends RefCounted
## Encina de copa lobulada: cada rama nace de un eje de madera y sostiene sus propios grupos de hojas.
const Land := preload("res://landscape/valley_data.gd")
const Ground := preload("res://landscape/foliage_ground.gd")
const MeshLod := preload("res://landscape/valley_mesh_lod.gd")
const YOUNG := Color("#4c642d")
const SHADE := Color("#303e25")
const SUN := Color("#728442")
const DRY := Color("#95613d")

static func mesh_surface() -> SurfaceTool:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	return st

static func oak(seed_value: int, spread: float, tall: float, elder: bool = false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var wood := mesh_surface()
	var foliage := mesh_surface()
	var far := mesh_surface()
	var fall_leaves := PackedVector3Array()
	var fall_axes := PackedVector3Array()
	var knee:=Vector3(.32,1.8,-.16)*tall
	var fork:=Vector3(-.25,3.55,.18)*tall
	var top:=Vector3(-.65,5.75,-.1)*tall
	tube(wood,[Vector3(0.,-.23,0.),knee,fork,top],[.66,.47,.28,.09] if elder else [.51,.32,.23,.074],rng,12)
	var heir:=Vector3(-1.45,3.8,.85)*tall
	var crown_two:=Vector3(-2.10,5.25,1.3)*tall
	if elder:
		tube(wood,[knee,knee.lerp(heir,.6)+Vector3(-.25,.04,.32),heir,crown_two],
			[.37,.28,.19,.076],rng,11)
	for j in range(11 if elder else 8):
		var angle := TAU*float(j)/(11. if elder else 8.)+rng.randf_range(-.23,.23)
		var d := Vector3(cos(angle),0.,sin(angle))
		var side := d.cross(Vector3.UP)
		var start := knee.lerp(fork,rng.randf_range(.35,.91)) if j<5 else fork.lerp(top,rng.randf_range(.13,.58))
		if elder and j%3==1:
			start = heir.lerp(crown_two,rng.randf_range(.15,.83))
		var lift := rng.randf_range(1.0,2.1)*tall
		var reach := rng.randf_range(2.1,3.5)*spread*(1.16 if j<5 else .84)
		var elbow := start+d*reach*.48+Vector3.UP*lift*.52
		var end := start+d*reach+Vector3.UP*lift
		tube(wood,[start,elbow,end],[rng.randf_range(.105,.18),.072,.020],rng,8)
		for k in range(4):
			var s := -1. if k%2==0 else 1.
			var anchor := elbow.lerp(end,.36+.17*k)
			var tip := end+side*s*rng.randf_range(.37,1.04)*spread+Vector3.UP*rng.randf_range(.28,1.01)*tall
			tube(wood,[anchor,anchor.lerp(tip,.53)+d*.10,tip],[.047,.031,.011],rng,6)
			var center := tip+d*.16+Vector3.UP*.15
			var radius := Vector3(1.10*spread,.83*tall,.90*spread)*rng.randf_range(.84,1.18)
			var twigs: Array[Vector3] = []
			for tw in range(5 if elder else 3):
				var twig_tip:=center+volume(rng)*radius*.76+d*.23
				twigs.append(twig_tip)
				if elder:
					var fork_mid:=tip.lerp(twig_tip,.57)+Vector3.UP*.058
					tube(wood,[tip,fork_mid,twig_tip],[.012,.007,.0026],rng,5)
			for i in range(145 if elder else 74):
				var u := volume(rng)
				var p := twigs[i%twigs.size()] + u*radius*(.54 if elder else .70)
				var tint := SHADE.lerp(YOUNG,clampf(.61+u.y*.41+rng.randf_range(-.19,.17),0.,1.))
				tint = tint.lerp(SUN,rng.randf_range(.15,.55)) if u.y>.08 else tint
				var axis := leaf_axis(rng,rng.randf_range(-.95,.95))
				var size := rng.randf_range(.087,.175) if elder else rng.randf_range(.13,.25)
				if i==0:
					fall_leaves.append(p)
					fall_axes.append(axis)
				if elder:
					oval_leaf(foliage,p,axis,size,tint)
				else:
					leaf(foliage,p,axis,size,tint)
				if i%(5 if elder else 3)==0:
					leaf(far,p,leaf_axis(rng,rng.randf_range(-.7,.7)),rng.randf_range(.30,.58),tint)

	return {"wood":MeshLod.commit(wood), "canopy":finish(foliage), "far":finish(far), "radius":.37, "fall_leaves":fall_leaves, "fall_axes":fall_axes}

static func tube(st: SurfaceTool, path: Array, widths: Array, rng: RandomNumberGenerator, sides: int) -> void:
	var rings: Array[PackedVector3Array] = []
	var tex_seed:=rng.randf()
	var knots := PackedFloat32Array()
	for i in range(sides): knots.append(rng.randf_range(.86,1.14))
	var length:=0.
	var distances:=PackedFloat32Array([0.])
	for j in range(path.size()):
		var p:Vector3=path[j]
		if j>0:
			length+=p.distance_to(path[j-1])
			distances.append(length)
		var f:Vector3=(path[mini(path.size()-1,j+1)]-path[maxi(0,j-1)]).normalized()
		var right:=f.cross(Vector3.FORWARD).normalized() if absf(f.z)<.88 else f.cross(Vector3.UP).normalized()
		var across:=f.cross(right).normalized()
		var row:=PackedVector3Array()
		for i in range(sides):
			var a:=TAU*float(i)/sides
			var fluting:=knots[i]* (1.11 if j==0 and i%3==0 else 1.)
			row.append(p+(right*cos(a)+across*sin(a))*float(widths[j])*fluting)
		rings.append(row)
	for j in range(path.size()-1):
		for i in range(sides):
			var n:=(i+1)%sides
			for c in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j),
					Vector2i(i+1,j),Vector2i(i,j+1),Vector2i(i+1,j+1)]:
				var p:=rings[c.y][i if c.x==i else n]
				var center:Vector3=path[c.y]
				st.set_normal((p-center).normalized())
				st.set_color(Color("#9b8872").lerp(Color.WHITE, knots[c.x%sides]-.8))
				st.set_uv(Vector2(tex_seed+float(c.x)/sides,distances[c.y]*.68))
				st.add_vertex(p)

static func leaf_axis(rng: RandomNumberGenerator, tilt: float) -> Vector3:
	var t:=rng.randf()*TAU
	return Vector3(cos(t),tilt,sin(t)).normalized()

# Lámina con nervio central en relieve, hombros asimétricos y extremos afilados.
static func leaf(st: SurfaceTool, at: Vector3, direction: Vector3, size: float, col: Color) -> void:
	var side := direction.cross(Vector3.UP).normalized()*size
	var stem := at-direction*size*.48
	var tip := at+direction*size*.50+Vector3.UP*size*.07
	var left := at-side*.25-direction*size*.08
	var right := at+side*.31+direction*size*.02
	var vein := at+Vector3.UP*size*.14
	for tri in [[stem,vein,left],[left,vein,tip],[stem,right,vein],[vein,right,tip]]:
		for i in range(3):
			st.set_color(col.lightened(.14) if tri[i]==vein else (col.darkened(.13) if tri[i]==stem else col))
			st.add_vertex(tri[i])

# Hoja acanalada con contorno ovalado y brillo a lo largo del nervio.
static func oval_leaf(st: SurfaceTool, at: Vector3, direction: Vector3, size: float, col: Color) -> void:
	var a:=direction*size
	var across:=direction.cross(Vector3.UP).normalized()*size
	var normal:=across.cross(direction).normalized()
	var hub:=at+normal*size*.056
	var rim: Array[Vector3] = [
		at-a*.52, at-a*.35+across*.16, at-a*.06+across*.25,
		at+a*.26+across*.18, at+a*.51+normal*size*.028,
		at+a*.25-across*.19, at-a*.06-across*.24, at-a*.34-across*.14,
	]
	for e in range(rim.size()):
		var first:=rim[e]
		var second:=rim[(e+1)%rim.size()]
		st.set_color(col.lightened(.11))
		st.add_vertex(hub)
		st.set_color(col.darkened(.05+.03*(e%3)))
		st.add_vertex(first)
		st.add_vertex(second)

static func volume(rng: RandomNumberGenerator) -> Vector3:
	var az:=rng.randf()*TAU
	var y:=rng.randf_range(-1.,1.)
	var w:=sqrt(1.-y*y)
	return Vector3(cos(az)*w,y,sin(az)*w)*pow(rng.randf(),.34)

static func finish(st: SurfaceTool) -> Mesh:
	st.generate_normals()
	return MeshLod.commit(st)

static func scrub(seed_value: int, tall: bool) -> Mesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	var st:=mesh_surface()
	for j in range(9 if tall else 7):
		var d:=leaf_axis(rng,0.)
		var h:=rng.randf_range(.39,.92) if tall else rng.randf_range(.19,.57)
		var e:=d*rng.randf_range(.23,.66)+Vector3.UP*h
		var m:=e*.54+Vector3.UP*.068
		tube(st,[Vector3.ZERO,m,e],[.017,.010,.0035],rng,5)
		for i in range(11):
			var t:=float(i)/10.
			var p:=m.lerp(e,t)+leaf_axis(rng,rng.randf_range(.06,.68))*rng.randf_range(.028,.22)*(1.-t*.32)
			var tint:=SHADE.lerp(YOUNG,.38+rng.randf()*.57)
			leaf(st,p,leaf_axis(rng,.21),rng.randf_range(.105,.23)*(1.-t*.35),tint)
			if tall and i%3==0:
				leaf(st,p+Vector3.UP*.017,leaf_axis(rng,.36),.055,Color("#87452b"))
	return finish(st)

static func meadow(seed_value: int, dry: bool) -> Mesh:
	var st:=mesh_surface()
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	for i in range(9 if dry else 15):
		var d:=leaf_axis(rng,0.)
		var foot:=d*rng.randf_range(.03,.24)
		var tip:=foot+d*rng.randf_range(.19,.48)+Vector3.UP*rng.randf_range(.24,.74)
		var knee:=foot.lerp(tip,.54)+Vector3.UP*.11
		var base:=Color("#485333") if not dry else Color("#675b37")
		var edge:=Color("#859855").lerp(Color("#b5bf74"),rng.randf()*.56) if not dry else Color("#b2a46d")
		Ground.folded(st,foot,knee,tip,d.cross(Vector3.UP),rng.randf_range(.011,.026),base,edge,.007)
		if i%3==0 and dry:
			leaf(st,tip,Vector3.UP*.89+d*.25,.11,Color("#b8aa73"))
	return finish(st)

static func leaf_carpet(pose: Transform3D, rng: RandomNumberGenerator) -> Mesh:
	var st:=mesh_surface()
	var o:=pose.origin
	for i in range(132):
		var angle:=rng.randf()*TAU
		var reach:=sqrt(rng.randf())*4.8*pose.basis.x.length()
		var p:=Vector2(o.x,o.z)+Vector2.from_angle(angle)*reach
		if Land.raw(p.x,p.y,1)>.035 or Land.raw(p.x,p.y)<Land.WATER_LEVEL+.12: continue
		var floor_y:=Land.raw(p.x,p.y)
		var dir:=Vector2.from_angle(rng.randf()*TAU)
		var slope:=(Land.raw(p.x+dir.x*.29,p.y+dir.y*.29)-floor_y)/.29
		var q:=Vector3(p.x,floor_y+.032,p.y)-o
		leaf(st,q,Vector3(dir.x,slope,dir.y).normalized(),rng.randf_range(.044,.113),DRY.lerp(Color("#b29253"),rng.randf()))
	return finish(st)

# Flared roots are bent into the same sampled ground the character walks on.
static func oak_roots(pose: Transform3D, rng: RandomNumberGenerator) -> Mesh:
	var st:=mesh_surface()
	var o:=pose.origin
	for j in range(5):
		var angle := TAU*float(j)/5.+rng.randf_range(-.32,.37)
		var d:=Vector2.from_angle(angle)
		var reach:=rng.randf_range(1.05,2.5)*pose.basis.x.length()
		var path: Array[Vector3] = []
		for step in range(4):
			var t:=float(step)/3.
			var xy:=Vector2(o.x,o.z)+d*reach*t+d.orthogonal()*sin(t*3.)*reach*.17
			var y:=Land.raw(xy.x,xy.y)+lerpf(.47,-.15,pow(t,.51))*pose.basis.y.length()
			path.append(Vector3(xy.x,y,xy.y)-o)
		var w:=rng.randf_range(.19,.28)*pose.basis.x.length()
		tube(st,path,[w,w*.7,w*.34,w*.085],rng,9)
	return st.commit()
