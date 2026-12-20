extends RefCounted
## Replace the flat card normals by a painted coat normal shared by the same species.
## All positions, triangle topology, rig channels and imported index LODs stay unchanged.
static var _cache:Dictionary={}

static func coat_mesh(source:ArrayMesh,body:ArrayMesh,coat_index:int,body_index:int,fit:float, closer_wolf_groom:=false) -> ArrayMesh:
	var key_cache := [source,closer_wolf_groom]
	if _cache.has(key_cache): return _cache[key_cache]
	if source.get_blend_shape_count()!=0: return source
	var b:=body.surface_get_arrays(body_index)
	var points:PackedVector3Array=b[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=b[Mesh.ARRAY_NORMAL]
	var base_uv:PackedVector2Array=b[Mesh.ARRAY_TEX_UV]
	var bins:Dictionary={}
	for i in points.size():
		var key:=Vector3i((points[i]*22.).floor())
		if not bins.has(key): bins[key]=PackedInt32Array()
		var ids:PackedInt32Array=bins[key]
		ids.append(i)
		bins[key]=ids
	var output:=ArrayMesh.new()
	output.resource_name=source.resource_name
	for s in source.get_surface_count():
		var a:=source.surface_get_arrays(s)
		if s==coat_index:
			var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var shades:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
			var tangents:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
			var skin_uv:=PackedVector2Array()
			if closer_wolf_groom: skin_uv.resize(verts.size())
			for i in verts.size():
				var p:=verts[i]
				var v:=shades[i]
				var cell:=Vector3i((p*22.).floor())
				var dist:=.055
				var found:=Vector3.ZERO
				var nearest:=-1
				for ring in range(1,3):
					for z in range(-ring,ring+1):
						for y in range(-ring,ring+1):
							for x in range(-ring,ring+1):
								if ring==2 and maxi(absi(x),maxi(absi(y),absi(z)))<2: continue
								var key:=cell+Vector3i(x,y,z)
								if not bins.has(key): continue
								for j in bins[key]:
									var d:float=p.distance_squared_to(points[j])
									if d<dist:
										dist=d
										found=normals[j]
										nearest=j
					if dist<.002: break
				if closer_wolf_groom and nearest>=0 and nearest<base_uv.size(): skin_uv[i]=base_uv[nearest]
				if found.length_squared()<.3: continue
				if v.dot(found)<0.: v=-v
				var n:=found.lerp(v,fit).normalized()
				shades[i]=n
				if tangents.size()!=verts.size()*4: continue
				var k:=i*4
				var t:=Vector3(tangents[k],tangents[k+1],tangents[k+2])
				t=(t-n*n.dot(t)).normalized()
				if t.length_squared()<.4: continue
				tangents[k]=t.x
				tangents[k+1]=t.y
				tangents[k+2]=t.z
			if closer_wolf_groom:
				a[Mesh.ARRAY_VERTEX]=_settle_wolf(verts,a[Mesh.ARRAY_TEX_UV],skin_uv)
				a[Mesh.ARRAY_TEX_UV2]=skin_uv
			a[Mesh.ARRAY_NORMAL]=shades
			a[Mesh.ARRAY_TANGENT]=tangents
		output.add_surface_from_arrays(source.surface_get_primitive_type(s),a,[],lods(source,s),source.surface_get_format(s)&Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		output.surface_set_material(s,source.surface_get_material(s))
		output.surface_set_name(s,source.surface_get_name(s))
	_cache[key_cache]=output
	return output


static func lods(source:ArrayMesh,s:int) -> Dictionary:
	var surface:=RenderingServer.mesh_get_surface(source.get_rid(),s)
	var output:Dictionary={}
	for l in surface.get("lods",[]):
		var raw:PackedByteArray=l.index_data
		var bytes:=2 if int(surface.vertex_count)<=65536 else 4
		var arr:=PackedInt32Array()
		arr.resize(raw.size()/bytes)
		for j in arr.size():
			arr[j]=raw.decode_u16(j*bytes) if bytes==2 else raw.decode_u32(j*bytes)
		output[float(l.edge_length)]=arr
	return output

## Each wolf lock occupies one atlas cell and all its vertices share weights.
## Settle the longer plume cards toward their roots without moving roots or whiskers.
static func _settle_wolf(verts:PackedVector3Array, uv:PackedVector2Array, skin_uv:PackedVector2Array) -> PackedVector3Array:
	if verts.size()!=uv.size(): return verts
	var roots:Dictionary={}
	var root_uv:Dictionary={}
	for i in uv.size():
		var raw := Vector2(uv[i].x,1.-uv[i].y)*2048./Vector2(24.,48.)
		var cell := Vector2i(raw.floor())
		if cell.y>=40 or fposmod(raw.y,1.)>.075: continue
		var rank := absf(fposmod(raw.x,1.)-.5)
		var old:Vector3=root_uv.get(cell,Vector3(0.,0.,1.))
		if rank<old.z: root_uv[cell]=Vector3(skin_uv[i].x,skin_uv[i].y,rank)
		var acc:Vector4 = roots.get(cell,Vector4.ZERO)
		roots[cell] = acc + Vector4(verts[i].x,verts[i].y,verts[i].z,1.)
	for i in uv.size():
		var raw := Vector2(uv[i].x,1.-uv[i].y)*2048./Vector2(24.,48.)
		var cell := Vector2i(raw.floor())
		var along := fposmod(raw.y,1.)
		if not roots.has(cell): continue
		var sample_uv:Vector3=root_uv[cell]
		skin_uv[i]=Vector2(sample_uv.x,sample_uv.y)
		if along<.075: continue
		var acc:Vector4=roots[cell]
		var anchor:=Vector3(acc.x,acc.y,acc.z)/acc.w
		var delta:=verts[i]-anchor
		var tuft:=delta.length()/maxf(along,.25)
		var settle:=lerpf(.16,.42,smoothstep(.04,.21,tuft))
		verts[i]=anchor+delta*(1.-settle*smoothstep(.04,.92,along))
	return verts
