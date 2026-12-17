extends RefCounted
## Afluente de la Umbría: una primavera de ladera baja al río grande del este.
## Las mismas cotas talladas alimentan terreno, lámina visual y simulación.
const REACH := Rect2(574.,250.,132.,171.)
# Cadena X, Z, altura respecto a la lámina del río principal y semiancho mojado.
const CONTROL := [
	Vector4(614.,392.,3.10,4.0), Vector4(607.,379.,2.55,4.7),
	Vector4(603.,365.,1.62,5.5), Vector4(609.,350.,.90,6.6),
	Vector4(605.,334.,.61,8.0), Vector4(609.,320.,.46,7.3),
	Vector4(624.,310.,.34,6.5), Vector4(639.,304.,.25,8.0),
	Vector4(653.,299.,.16,7.5), Vector4(665.,291.,.080,7.5),
	Vector4(675.,282.,.018,8.5), Vector4(681.,275.,.0,9.0)
]
static var _sections := PackedVector4Array()
static var _arcs := PackedFloat32Array()

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--afluente-base")

static func _smooth(a:Vector4,b:Vector4,c:Vector4,d:Vector4,t:float) -> Vector4:
	var t2 := t*t
	return .5*((2.*b)+(-a+c)*t+(2.*a-5.*b+4.*c-d)*t2+(-a+3.*b-3.*c+d)*t2*t)

static func sections() -> PackedVector4Array:
	if not _sections.is_empty(): return _sections
	for i in CONTROL.size()-1:
		var b:Vector4=CONTROL[i]
		var c:Vector4=CONTROL[i+1]
		var a:Vector4=CONTROL[maxi(0,i-1)]
		var d:Vector4=CONTROL[mini(CONTROL.size()-1,i+2)]
		for j in 4:
			var u:=float(j)*.25
			var q:=_smooth(a,b,c,d,u)
			q.z=lerpf(b.z,c.z,u)
			q.w=lerpf(b.w,c.w,u)
			_sections.append(q)
	_sections.append(CONTROL.back())
	_arcs.resize(_sections.size())
	for i in range(1,_sections.size()):
		_arcs[i]=_arcs[i-1]+_pt(_sections[i]).distance_to(_pt(_sections[i-1]))
	return _sections

static func _pt(q:Vector4) -> Vector2:
	return Vector2(q.x,q.y)

# surface, half width, absolute distance to center, distance along the stream.
static func profile(p:Vector2) -> Vector4:
	var data:=sections()
	var nearest:=INF
	var found:=Vector4.ZERO
	for i in data.size()-1:
		var from:=_pt(data[i])
		var to:=_pt(data[i+1])
		var seg:=to-from
		var t:=clampf((p-from).dot(seg)/seg.length_squared(),0.,1.)
		var dist:=p.distance_squared_to(from+seg*t)
		if dist>=nearest: continue
		nearest=dist
		found=Vector4(lerpf(data[i].z,data[i+1].z,t),lerpf(data[i].w,data[i+1].w,t),dist,
			lerpf(_arcs[i],_arcs[i+1],t))
	found.z=sqrt(found.z)
	return found

static func _width(q:Vector4,p:Vector2) -> float:
	var variation:=.53*sin(q.w*.19)+.30*sin(p.x*.43+p.y*.23)
	return q.y+variation

static func sculpt(xs:PackedFloat32Array,zs:PackedFloat32Array,original:PackedFloat32Array,datum:float) -> PackedFloat32Array:
	var grid:=original.duplicate()
	for j in zs.size():
		if zs[j]<REACH.position.y or zs[j]>REACH.end.y: continue
		for i in xs.size():
			var p:=Vector2(xs[i],zs[j])
			if not REACH.has_point(p): continue
			var k:=(j*xs.size()+i)*4
			if original[k+1]>.024: continue # No tocar camino alguno.
			var q:=profile(p)
			var ratio:=q.z/_width(q,p)
			if ratio>2.65: continue
			var deep:=lerpf(.82,1.68,smoothstep(12.,70.,q.w))
			var bed:=datum+q.x+lerpf(-deep,.16,smoothstep(.10,.99,ratio))
			bed+=maxf(ratio-1.,0.)*1.67
			var weight:=1.-smoothstep(.88,2.65,ratio)
			grid[k]=minf(original[k],lerpf(original[k],bed,weight))
			var damp:=(1.-smoothstep(.74,1.28,ratio))*.83
			grid[k+2]=maxf(original[k+2],damp)
			grid[k+3]=maxf(original[k+3],(1.-smoothstep(.89,2.04,ratio))*.19)
	return grid

static func surface_at(p:Vector2,ground:float) -> float:
	if not enabled() or not REACH.has_point(p): return INF
	var q:=profile(p)
	if q.z>_width(q,p)*1.13 or q.x-ground<.90: return INF
	return q.x

static func current_at(p:Vector2,depth:float) -> Vector2:
	if not REACH.has_point(p): return Vector2.ZERO
	var data:=sections()
	var q:=profile(p)
	if q.z>_width(q,p)*1.13: return Vector2.ZERO
	var i:=0
	while i+1<data.size()-1 and _arcs[i+1]<q.w:
		i+=1
	var dir:=(_pt(data[i+1])-_pt(data[i])).normalized()
	return dir*lerpf(.55,.95,1.-smoothstep(27.,110.,q.w))*smoothstep(.90,1.55,depth)

static func install(parent:Node3D,xs:PackedFloat32Array,zs:PackedFloat32Array,grid:PackedFloat32Array,datum:float) -> MeshInstance3D:
	var mesh:=build_surface(xs,zs,grid,datum)
	if mesh==null: return null
	var node:=MeshInstance3D.new()
	node.name="AfluenteDeLaUmbria"
	node.mesh=mesh
	node.layers=2
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://landscape/valley_tributary.gdshader")
	node.material_override=mat
	parent.add_child(node)
	print("VALLE_AFLUENTE caras=",mesh.get_faces().size()/3," longitud_m=",snappedf(_arcs[-1],.1))
	return node

static func build_surface(xs:PackedFloat32Array,zs:PackedFloat32Array,grid:PackedFloat32Array,datum:float) -> ArrayMesh:
	# La rejilla es irregular. Subdividimos la misma diagonal que usa el terreno,
	# recortando luego cada triángulo entre el lecho exacto y el agua inclinada.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vertices:=0
	var query:={}
	var strip:=REACH.grow(6.)
	for j in zs.size()-1:
		if zs[j]<strip.position.y or zs[j]>strip.end.y: continue
		for i in xs.size()-1:
			if xs[i]<strip.position.x or xs[i]>strip.end.x: continue
			var a:=Vector2(xs[i],zs[j])
			var b:=Vector2(xs[i+1],zs[j])
			var c:=Vector2(xs[i],zs[j+1])
			var d:=Vector2(xs[i+1],zs[j+1])
			var k:=(j*xs.size()+i)*4
			var stride:=xs.size()*4
			var pa:=Vector3(a.x,grid[k],a.y)
			var pb:=Vector3(b.x,grid[k+4],b.y)
			var pc:=Vector3(c.x,grid[k+stride],c.y)
			var pd:=Vector3(d.x,grid[k+stride+4],d.y)
			vertices+=_subtriangle(st,pa,pb,pc,datum,query)
			vertices+=_subtriangle(st,pb,pd,pc,datum,query)
	if vertices==0: return null
	return st.commit()

static func _vertex(v:Vector3,datum:float,query:Dictionary) -> Vector4:
	var p:=Vector2(v.x,v.z)
	if not query.has(p): query[p]=profile(p)
	var q:Vector4=query[p]
	# At the junction the two sheets overlap by only one centimetre.
	var y:=datum+q.x+.011
	return Vector4(v.x,y,v.z,y-v.y)

static func _subtriangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,datum:float,query:Dictionary) -> int:
	var ab:=(a+b)*.5
	var bc:=(b+c)*.5
	var ca:=(c+a)*.5
	var va:=_vertex(a,datum,query)
	var vb:=_vertex(b,datum,query)
	var vc:=_vertex(c,datum,query)
	var vab:=_vertex(ab,datum,query)
	var vbc:=_vertex(bc,datum,query)
	var vca:=_vertex(ca,datum,query)
	return _clip(st,va,vab,vca,query)+_clip(st,vab,vb,vbc,query)+_clip(st,vca,vbc,vc,query)+_clip(st,vab,vbc,vca,query)

static func _film_mask(v:Vector4,query:Dictionary) -> float:
	var p:=Vector2(v.x,v.z)
	if not query.has(p): query[p]=profile(p)
	var q:Vector4=query[p]
	return _width(q,p)*1.31-q.z

static func _clip_plane(input:PackedVector4Array,land:bool,query:Dictionary) -> PackedVector4Array:
	var out:=PackedVector4Array()
	if input.size()<3: return out
	var previous:=input[-1]
	var prev_d:=previous.w if land else _film_mask(previous,query)
	for q in input:
		var d:=q.w if land else _film_mask(q,query)
		if (prev_d>0.)!=(d>0.):
			out.append(previous.lerp(q,prev_d/(prev_d-d)))
		if d>0.: out.append(q)
		previous=q
		prev_d=d
	return out

static func _clip(st:SurfaceTool,a:Vector4,b:Vector4,c:Vector4,query:Dictionary) -> int:
	# Two independent cuts. Taking min(depth, mask) at the vertices before
	# interpolating would move the shore inward, leaving an exposed suspended lip.
	var wet:=_clip_plane(PackedVector4Array([a,b,c]),true,query)
	var poly:=_clip_plane(wet,false,query)
	for i in range(1,poly.size()-1):
		for q:Vector4 in [poly[0],poly[i],poly[i+1]]:
			st.set_normal(Vector3.UP)
			var p:=Vector2(q.x,q.z)
			if not query.has(p): query[p]=profile(p)
			var route:Vector4=query[p]
			st.set_uv(Vector2(route.z,route.w))
			st.add_vertex(Vector3(q.x,q.y,q.z))
	return maxi(0,poly.size()-2)*3
