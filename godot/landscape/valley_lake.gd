extends RefCounted
## Lago del Aliso: una depresión ya presente en los pastos oeste, con manantial de ladera.
## No se comunica con Pinewater a través del collado, ni altera su agua ni sus vados.
const CENTER:=Vector2(-104.,363.)
const LEVEL:=5.05
const BOUNDS:=Rect2(-171.,320.,128.,89.)
const FEED:=[
	Vector4(-154.,339.,8.48,3.19),Vector4(-147.,342.,7.67,3.24),
	Vector4(-144.,349.,6.92,3.28),Vector4(-139.,354.,6.11,3.27),
	Vector4(-134.,356.,5.42,3.62),Vector4(-129.,358.,5.05,3.87),
	Vector4(-124.,359.,5.05,3.57)
]
const PENINSULA_ANGLE:=.89
const EAST_COVE_ANGLE:=-.38
const SOUTH_COVE_ANGLE:=1.52
static var _old_outline:=OS.get_cmdline_user_args().has("--forma-lago-base")

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--lago-base")

static func classic_outline() -> bool:
	return _old_outline

static func _lobe(a:float,aim:float,span:float) -> float:
	var d:=wrapf(a-aim,-PI,PI)/span
	return exp(-1.25*d*d)

static func shape(p:Vector2) -> float:
	var local:=(p-CENTER).rotated(-.24)/Vector2(43.,29.)
	if _old_outline:
		var old:=local.angle()
		var old_outline:=1.00+.121*sin(3.*old+.49)+.084*cos(5.*old-.63)+.037*sin(8.*old-1.6)
		return local.length()/old_outline
	# El vaso se curva en planta; una lengua de tierra redondeada separa dos calas.
	local.y+=.112*(local.x*local.x-.33)
	var a:=local.angle()
	var outline:=1.015+.084*sin(3.*a+.52)+.051*cos(5.*a-.50)+.019*sin(8.*a-1.2)
	outline+=.187*_lobe(a,EAST_COVE_ANGLE,.41)+.182*_lobe(a,SOUTH_COVE_ANGLE,.36)
	outline-=.385*_lobe(a,PENINSULA_ANGLE,.365)
	return local.length()/outline

static func shore_patches(p:Vector2) -> float:
	# Los parches no siguen exactamente la curva del agua ni forman otra línea.
	return clampf(.49+.236*sin(p.x*.39+p.y*.212)+.174*cos(p.y*.59-p.x*.238)+.10*sin(p.x*.855+p.y*.523),.03,.96)

# Altura, anchura, distancia al centro y recorrido paramétrico del manantial.
static func feed_profile(p:Vector2) -> Vector4:
	var nearest:=INF
	var found:=Vector4.ZERO
	for i in FEED.size()-1:
		var a:Vector4=FEED[i]
		var b:Vector4=FEED[i+1]
		var from:=Vector2(a.x,a.y)
		var d:=Vector2(b.x,b.y)-from
		var t:=clampf((p-from).dot(d)/d.length_squared(),0.,1.)
		var dist:=p.distance_squared_to(from+d*t)
		if dist>=nearest: continue
		nearest=dist
		found=Vector4(lerpf(a.z,b.z,t),lerpf(a.w,b.w,t),dist,float(i)+t)
	found.z=sqrt(found.z)
	return found

static func sculpt(xs:PackedFloat32Array,zs:PackedFloat32Array,source:PackedFloat32Array,datum:float) -> PackedFloat32Array:
	var grid:=source.duplicate()
	for j in zs.size():
		if zs[j]<BOUNDS.position.y or zs[j]>BOUNDS.end.y: continue
		for i in xs.size():
			var p:=Vector2(xs[i],zs[j])
			if not BOUNDS.has_point(p): continue
			var k:=(j*xs.size()+i)*4
			if source[k+1]>.024 or source[k+2]>.22: continue
			var r:=shape(p)
			var q:=feed_profile(p)
			var inlet_ratio:=q.z/q.y
			var y:=source[k]
			if r<1.46:
				var center_deep:=2.46*(1.-smoothstep(.15,.83,r))
				var shallows:=.28*(1.-smoothstep(.57,.98,r))
				var silt:=.10*sin(p.x*.31+p.y*.24)*sin(p.y*.35)*smoothstep(.23,.82,r)
				var lakebed:=LEVEL-center_deep-shallows+silt
				var patches:=shore_patches(p)
				var a:=(p-CENTER).rotated(-.24).angle()
				var tip:=_lobe(a,PENINSULA_ANGLE+.18,.51)
				var shelf_height:=.58 if _old_outline else lerpf(.76,.39,tip)+.23*(patches-.5)
				var shelf:=LEVEL+shelf_height+.85*smoothstep(1.02,1.37,r)
				var bank:=smoothstep(.82,1.13,r)
				y=lerpf(source[k],lerpf(lakebed,shelf,bank),1.-smoothstep(1.0,1.46,r))
				# Serpentea la orilla y el pequeño reborde: no hay plataforma plana ni corona de grava.
				if r>1.07:
					var contact:=LEVEL+(.23 if _old_outline else .17+.14*patches)
					y=maxf(y,lerpf(contact,source[k],smoothstep(1.36,1.46,r)))
				if _old_outline:
					grid[k+2]=maxf(grid[k+2],.93*(1.-smoothstep(.89,1.22,r)))
				else:
					var height_to_water:=y-LEVEL
					var sediment:=.86*(1.-smoothstep(-.17,.085,height_to_water))
					var pocket:=smoothstep(.37,.84,patches)*(1.-smoothstep(.16,.81,absf(height_to_water)))
					var ground_cover:=maxf(sediment,.57*pocket)
					grid[k+2]=maxf(grid[k+2],ground_cover*(1.-smoothstep(1.06,1.33,r)))
			if inlet_ratio<2.53:
				var width_weight:=1.-smoothstep(.78,2.53,inlet_ratio)
				var depth:=lerpf(.78,.58,smoothstep(.8,2.85,q.w))
				var channel_y:=q.x+lerpf(-depth,.18,smoothstep(.13,1.05,inlet_ratio))
				channel_y+=maxf(inlet_ratio-1.,0.)*1.35
				y=minf(y,lerpf(y,channel_y,width_weight))
				grid[k+2]=maxf(grid[k+2],.90*(1.-smoothstep(.61,1.38,inlet_ratio)))
			grid[k]=y
	return grid

static func install(parent:Node3D,xs:PackedFloat32Array,zs:PackedFloat32Array,grid:PackedFloat32Array) -> MeshInstance3D:
	var mesh:=build_surface(xs,zs,grid)
	if mesh==null: return null
	var node:=MeshInstance3D.new()
	node.name="LagoDelAliso"
	node.mesh=mesh
	node.layers=2
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://landscape/valley_lake.gdshader")
	mat.set_shader_parameter("lake_middle",CENTER)
	mat.set_shader_parameter("inlet",Vector2(FEED[-2].x,FEED[-2].y))
	node.material_override=mat
	node.set_meta("no_toon",true)
	parent.add_child(node)
	print("VALLE_LAGO nivel=",LEVEL," caras=",mesh.get_faces().size()/3)
	return node

static func _film(p:Vector2) -> Vector3:
	var r:=shape(p)
	var q:=feed_profile(p)
	var inlet_width:=q.y*(1.37-.13*smoothstep(4.0,6.0,q.w))
	var i_edge:=inlet_width-q.z
	var l_edge:=(1.34-r)*27.
	var field:=maxf(l_edge,i_edge)
	var inflow:=smoothstep(-.30,1.18,i_edge)
	return Vector3(lerpf(LEVEL,maxf(q.x,LEVEL),inflow),field,inflow*(1.-smoothstep(4.65,5.95,q.w)))

static func build_surface(xs:PackedFloat32Array,zs:PackedFloat32Array,grid:PackedFloat32Array) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var query:Dictionary={}
	var stride:=xs.size()*4
	var count:=0
	var scope:=BOUNDS.grow(6.)
	for j in zs.size()-1:
		if zs[j]<scope.position.y or zs[j]>scope.end.y: continue
		for i in xs.size()-1:
			if xs[i]<scope.position.x or xs[i]>scope.end.x: continue
			var k:=(j*xs.size()+i)*4
			var a:=Vector3(xs[i],grid[k],zs[j])
			var b:=Vector3(xs[i+1],grid[k+4],zs[j])
			var c:=Vector3(xs[i],grid[k+stride],zs[j+1])
			var d:=Vector3(xs[i+1],grid[k+stride+4],zs[j+1])
			count+=_subdivide(st,a,b,c,query)
			count+=_subdivide(st,b,d,c,query)
	if count==0: return null
	return st.commit()

static func _v(p:Vector3,query:Dictionary) -> Vector4:
	var xz:=Vector2(p.x,p.z)
	if not query.has(xz): query[xz]=_film(xz)
	var f:Vector3=query[xz]
	return Vector4(p.x,f.x+.006,p.z,f.x+.006-p.y)

static func _subdivide(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,query:Dictionary) -> int:
	var a0:=_v(a,query)
	var b0:=_v(b,query)
	var c0:=_v(c,query)
	var ab:=_v((a+b)*.5,query)
	var bc:=_v((b+c)*.5,query)
	var ca:=_v((c+a)*.5,query)
	return _triangle(st,a0,ab,ca,query)+_triangle(st,ab,b0,bc,query)+_triangle(st,ca,bc,c0,query)+_triangle(st,ab,bc,ca,query)

static func _distance(v:Vector4,terrain:bool,query:Dictionary) -> float:
	if terrain: return v.w
	var p:=Vector2(v.x,v.z)
	if not query.has(p): query[p]=_film(p)
	var f:Vector3=query[p]
	return f.y

static func _cut(poly:PackedVector4Array,terrain:bool,query:Dictionary) -> PackedVector4Array:
	var out:=PackedVector4Array()
	if poly.size()<3: return out
	var previous:=poly[-1]
	var prev_d:=_distance(previous,terrain,query)
	for p in poly:
		var d:=_distance(p,terrain,query)
		if (prev_d>0.)!=(d>0.):
			out.append(previous.lerp(p,prev_d/(prev_d-d)))
		if d>0.: out.append(p)
		previous=p
		prev_d=d
	return out

static func _triangle(st:SurfaceTool,a:Vector4,b:Vector4,c:Vector4,query:Dictionary) -> int:
	var below:=_cut(PackedVector4Array([a,b,c]),true,query)
	if below.size()<3: return 0
	var final:=_cut(below,false,query)
	for i in range(1,final.size()-1):
		for q:Vector4 in [final[0],final[i],final[i+1]]:
			var p:=Vector2(q.x,q.z)
			if not query.has(p): query[p]=_film(p)
			var prop:Vector3=query[p]
			st.set_uv(Vector2(prop.z,p.distance_to(CENTER)))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(q.x,q.y,q.z))
	return maxi(0,final.size()-2)*3

# Consulta exacta de altura; la geometría dibujada es la única fuente de agua física.
class Surface extends RefCounted:
	const CELL:=6.
	var bounds:=Rect2()
	var cells:Dictionary={}
	func _init(node:MeshInstance3D) -> void:
		if node==null: return
		var faces:PackedVector3Array=node.mesh.get_faces()
		if faces.is_empty(): return
		var p:=node.to_global(faces[0])
		bounds=Rect2(Vector2(p.x,p.z),Vector2.ZERO)
		var insert:Dictionary={}
		for i in range(0,faces.size(),3):
			var a:=node.to_global(faces[i])
			var b:=node.to_global(faces[i+1])
			var c:=node.to_global(faces[i+2])
			var av:=Vector2(a.x,a.z)
			var bv:=Vector2(b.x,b.z)
			var cv:=Vector2(c.x,c.z)
			bounds=bounds.expand(av).expand(bv).expand(cv)
			var lo:=_cell(av.min(bv).min(cv))
			var hi:=_cell(av.max(bv).max(cv))
			for z in range(lo.y,hi.y+1):
				for x in range(lo.x,hi.x+1):
					var key:=Vector2i(x,z)
					if not insert.has(key): insert[key]=[]
					insert[key].append(a)
					insert[key].append(b)
					insert[key].append(c)
		for key:Vector2i in insert:
			cells[key]=PackedVector3Array(insert[key])

	func height_at(p:Vector2,ground:float) -> float:
		if not bounds.has_point(p): return INF
		var list:PackedVector3Array=cells.get(_cell(p),PackedVector3Array())
		var highest:=-INF
		for i in range(0,list.size(),3):
			var a:=list[i]
			var b:=list[i+1]
			var c:=list[i+2]
			var av:=Vector2(a.x,a.z)
			var u:=Vector2(b.x,b.z)-av
			var v:=Vector2(c.x,c.z)-av
			var w:=p-av
			var area:=u.cross(v)
			if absf(area)<.00001: continue
			var ub:=w.cross(v)/area
			var vc:=u.cross(w)/area
			if ub>=-.0001 and vc>=-.0001 and ub+vc<=1.0001:
				highest=maxf(highest,a.y+(b.y-a.y)*ub+(c.y-a.y)*vc)
		if highest-ground<.048: return INF
		return highest

	static func _cell(p:Vector2) -> Vector2i:
		return Vector2i(floori(p.x/CELL),floori(p.y/CELL))
