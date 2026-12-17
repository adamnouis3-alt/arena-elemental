extends RefCounted
## Replace the flat card normals by a painted coat normal shared by the same species.
## All positions, triangle topology, rig channels and imported index LODs stay unchanged.
static var _cache:Dictionary={}

static func coat_mesh(source:ArrayMesh,body:ArrayMesh,coat_index:int,body_index:int,fit:float) -> ArrayMesh:
	if _cache.has(source): return _cache[source]
	if source.get_blend_shape_count()!=0: return source
	var b:=body.surface_get_arrays(body_index)
	var points:PackedVector3Array=b[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=b[Mesh.ARRAY_NORMAL]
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
			for i in verts.size():
				var p:=verts[i]
				var v:=shades[i]
				var cell:=Vector3i((p*22.).floor())
				var dist:=.055
				var found:=Vector3.ZERO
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
					if dist<.002: break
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
			a[Mesh.ARRAY_NORMAL]=shades
			a[Mesh.ARRAY_TANGENT]=tangents
		output.add_surface_from_arrays(source.surface_get_primitive_type(s),a,[],lods(source,s),source.surface_get_format(s)&Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		output.surface_set_material(s,source.surface_get_material(s))
		output.surface_set_name(s,source.surface_get_name(s))
	_cache[source]=output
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
