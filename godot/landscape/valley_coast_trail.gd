extends RefCounted
## Sendero de Levante: enlaza el circuito de los pastos con la playa sin puentes ni cruces nuevos.
const Coast:=preload("res://landscape/valley_coast.gd")
const KEY:=[Vector2(375.83,359.89),Vector2(395.1,361.8),Vector2(428.1,365.5),
	Vector2(463.,373.6),Vector2(496.1,366.4),Vector2(533.,351.9),
	Vector2(566.,346.2),Vector2(580.,351.),Vector2(589.,367.),
	Vector2(593.,387.),Vector2(603.,407.),Vector2(621.,420.),
	Vector2(650.,425.),Vector2(680.,447.),Vector2(714.,461.),
	Vector2(736.,481.),Vector2(750.,489.),Vector2(758.,501.)]
const RECT:=Rect2(367.,334.,400.,177.)
const MESH_SHOULDER:=5.7
const PIXELS_PER_M:=1.6
static var _line:=PackedVector2Array()
static var _arc:=PackedFloat32Array()
static var _mask:ImageTexture
static var _buckets:Dictionary={}
const CELL:=14.

static func enabled() -> bool:
	return Coast.enabled() and not OS.get_cmdline_user_args().has("--senda-levante-base")

static func centerline() -> PackedVector2Array:
	if not _line.is_empty(): return _line
	for i in KEY.size()-1:
		var b:Vector2=KEY[i]
		var c:Vector2=KEY[i+1]
		var a:Vector2=KEY[maxi(0,i-1)]
		var d:Vector2=KEY[mini(KEY.size()-1,i+2)]
		var steps:=maxi(3,ceili(b.distance_to(c)/2.8))
		for k in steps:
			var u:=float(k)/steps
			_line.append(b.cubic_interpolate(c,a,d,u))
	_line.append(KEY[-1])
	_arc.resize(_line.size())
	for i in range(1,_line.size()):
		_arc[i]=_arc[i-1]+_line[i].distance_to(_line[i-1])
	for i in _line.size()-1:
		var lo:=_cell(_line[i].min(_line[i+1])-Vector2.ONE*9.)
		var hi:=_cell(_line[i].max(_line[i+1])+Vector2.ONE*9.)
		for z in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var tile:=Vector2i(x,z)
				if not _buckets.has(tile): _buckets[tile]=[]
				_buckets[tile].append(i)
	return _line

static func _cell(p:Vector2) -> Vector2i:
	return Vector2i(floori(p.x/CELL),floori(p.y/CELL))

static func total_length() -> float:
	centerline()
	return _arc[-1]

static func width(m:float) -> float:
	return 1.53 + .20*sin(.075*m+.5) + .11*sin(.19*m+1.6)

# Distancia, metros recorridos, semiancho, índice+fracción de tramo.
static func profile(p:Vector2) -> Vector4:
	var route:=centerline()
	var nearest:=INF
	var found:=Vector4(INF,0.,0.,0.)
	var indices:Array=_buckets.get(_cell(p),[])
	if indices.is_empty(): return found
	for index:int in indices:
		var a:=route[index]
		var d:=route[index+1]-a
		var t:=clampf((p-a).dot(d)/d.length_squared(),0.,1.)
		var dist:=p.distance_squared_to(a+d*t)
		if dist>=nearest: continue
		nearest=dist
		var m:=lerpf(_arc[index],_arc[index+1],t)
		found=Vector4(dist,m,width(m),float(index)+t)
	found.x=sqrt(found.x)
	return found

static func _read(xs:PackedFloat32Array,zs:PackedFloat32Array,grid:PackedFloat32Array,p:Vector2) -> float:
	var i:=clampi(xs.bsearch(p.x,false)-1,0,xs.size()-2)
	var j:=clampi(zs.bsearch(p.y,false)-1,0,zs.size()-2)
	var u:=clampf(inverse_lerp(xs[i],xs[i+1],p.x),0.,1.)
	var v:=clampf(inverse_lerp(zs[j],zs[j+1],p.y),0.,1.)
	var stride:=xs.size()*4
	var k:=(j*xs.size()+i)*4
	if u+v<=1.:
		return grid[k]*(1.-u-v)+grid[k+4]*u+grid[k+stride]*v
	return grid[k+4]*(1.-v)+grid[k+stride]*(1.-u)+grid[k+stride+4]*(u+v-1.)

static func sculpt(xs:PackedFloat32Array,zs:PackedFloat32Array,source:PackedFloat32Array,datum:float) -> PackedFloat32Array:
	var grid:=source.duplicate()
	var route:=centerline()
	var section:=PackedFloat32Array()
	section.resize(route.size())
	for i in route.size():
		section[i]=_read(xs,zs,source,route[i])
	for pass_id in 3:
		var previous:=section.duplicate()
		for i in range(1,route.size()-1):
			section[i]=previous[i]*.52+.24*(previous[i-1]+previous[i+1])
	var counts:=0
	var change:=0.
	for j in zs.size():
		if zs[j]<RECT.position.y or zs[j]>RECT.end.y: continue
		for i in xs.size():
			var p:=Vector2(xs[i],zs[j])
			if not RECT.has_point(p): continue
			var k:=(j*xs.size()+i)*4
			if source[k]<datum+.26 or source[k+2]>.22 or source[k+1]>.61: continue
			var r:=profile(p)
			if r.x>MESH_SHOULDER: continue
			var n:=mini(floori(r.w),section.size()-2)
			var at:=lerpf(section[n],section[n+1],r.w-float(n))
			var fade:=smoothstep(0.,13.,r.y)*(1.-smoothstep(total_length()-10.,total_length(),r.y))
			var shoulder:=(1.-smoothstep(r.z*.83,MESH_SHOULDER,r.x))*fade
			var delta:=clampf(at-source[k],-.64,.54)*shoulder
			var top:=maxf(datum+.24,source[k]+delta-.055*shoulder)
			grid[k]=top
			# Sólo máscara de paso libre para capas de flora. El borde visible usa textura precisa.
			grid[k+1]=maxf(source[k+1],.17*shoulder)
			counts+=1
			change=maxf(change,absf(top-source[k]))
	print("SENDA_LEVANTE metros=",snappedf(total_length(),.1)," suelo_local=",counts," perfil_ajuste_max=",snappedf(change,.01))
	return grid

static func _mask_texture() -> ImageTexture:
	if _mask!=null: return _mask
	var size:=Vector2i(roundi(RECT.size.x*PIXELS_PER_M),roundi(RECT.size.y*PIXELS_PER_M))
	var bytes:=PackedByteArray()
	bytes.resize(size.x*size.y)
	var line:=centerline()
	var last:=total_length()
	# Raster local por rectángulos de cada tramo: no tomamos distancias globales por píxel.
	for i in line.size()-1:
		var a:=line[i]
		var b:=line[i+1]
		var d:=b-a
		var low:=(a.min(b)-Vector2.ONE*3.4-RECT.position)*PIXELS_PER_M
		var high:=(a.max(b)+Vector2.ONE*3.4-RECT.position)*PIXELS_PER_M
		for z in range(maxi(0,floori(low.y)),mini(size.y,ceili(high.y)+1)):
			for x in range(maxi(0,floori(low.x)),mini(size.x,ceili(high.x)+1)):
				var p:=RECT.position+(Vector2(x,z)+Vector2.ONE*.5)/Vector2(size)*RECT.size
				var t:=clampf((p-a).dot(d)/d.length_squared(),0.,1.)
				var dist:=p.distance_to(a+d*t)
				var m:=lerpf(_arc[i],_arc[i+1],t)
				var radius:=width(m)
				var verge:=.14*sin(p.x*3.2+p.y*.47)+.10*sin(p.x*1.1-p.y*1.6)
				var strength:=1.-smoothstep(radius*.54,radius+1.05,dist+verge)
				strength*=1.-smoothstep(last-6.,last+.03,m)
				var k:=z*size.x+x
				bytes[k]=maxi(int(bytes[k]),roundi(strength*255.))
	var backing:=Image.create_from_data(size.x,size.y,false,Image.FORMAT_R8,bytes)
	backing.generate_mipmaps()
	_mask=ImageTexture.create_from_image(backing)
	return _mask

static func bind(mat:ShaderMaterial) -> void:
	mat.set_shader_parameter("levante_trail_enabled",enabled())
	if not enabled(): return
	mat.set_shader_parameter("levante_trail_map",_mask_texture())
	mat.set_shader_parameter("levante_trail_rect",Vector4(RECT.position.x,RECT.position.y,RECT.size.x,RECT.size.y))
