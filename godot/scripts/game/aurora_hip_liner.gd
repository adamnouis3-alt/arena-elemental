extends RefCounted

## Fitted backing only beneath the waist and upper cuisses. Reuses the
## avatar's original pelvis and leg weights, not the skirt's plate bones.
static func attach(rider:Node3D)->MeshInstance3D:
	var source:=rider.find_child("cuerpo",true,false) as MeshInstance3D
	if source==null or source.skin==null or source.mesh.get_surface_count()!=1:return null
	var a:=source.mesh.surface_get_arrays(0)
	var src_v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var src_n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var src_b:PackedInt32Array=a[Mesh.ARRAY_BONES]
	var src_w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
	var src_i:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	if src_v.is_empty() or src_i.is_empty():return null
	var stride:=src_w.size()/src_v.size()
	if stride!=4 and stride!=8:return null
	var v:=PackedVector3Array()
	var n:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var b:=PackedInt32Array()
	var w:=PackedFloat32Array()
	var index:=PackedInt32Array()
	var remap:=PackedInt32Array()
	remap.resize(src_v.size())
	remap.fill(-1)
	for i in range(0,src_i.size(),3):
		var inside:=true
		for k in 3:
			var p:=src_v[src_i[i+k]]
			if p.y< -1.16 or p.y>-.62 or absf(p.x)>.30:
				inside=false
				break
		if not inside:continue
		for k in 3:
			var j:=src_i[i+k]
			if remap[j]<0:
				remap[j]=v.size()
				var p:=src_v[j]
				# Keep the padding below the shell without stretching the
				# crotch across the independent left and right leg meshes.
				p.x=lerpf(p.x,clampf(p.x,-.075,.075),.035)
				p.z=.02+(p.z-.02)*.95
				v.append(p)
				n.append(src_n[j])
				uv.append(Vector2(p.x*8.,p.y*8.))
				for s in stride:
					b.append(src_b[j*stride+s])
					w.append(src_w[j*stride+s])
			index.append(remap[j])
	if index.is_empty():return null
	var arrays:Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_NORMAL]=n
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_BONES]=b
	arrays[Mesh.ARRAY_WEIGHTS]=w
	arrays[Mesh.ARRAY_INDEX]=index
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if stride==8 else 0)
	if mesh.get_surface_count()!=1:return null
	var material := textile()
	mesh.surface_set_material(0,material)
	var lining:=MeshInstance3D.new()
	lining.name="ArmoredHipLining"
	lining.mesh=mesh
	lining.skin=source.skin
	lining.skeleton=source.skeleton
	lining.transform=source.transform
	lining.set_meta("no_toon",true)
	lining.set_meta("no_outline",true)
	source.get_parent().add_child(lining)
	print("PLANTA_HIP_LINING_READY ",v.size()," fitted vertices, ",index.size()/3," triangles")
	return lining


static func textile() -> StandardMaterial3D:
	# A readable dyed fabric under the bright armor instead of near-black
	# padding. No geometry change or blocking plate across the two legs.
	var material := StandardMaterial3D.new()
	material.resource_name = "Aurora · slate-blue underarmor"
	material.albedo_color = Color("#3d4c61")
	material.roughness = .94
	material.metallic = 0.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material

