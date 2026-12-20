extends RefCounted

## Lift the exposed upper face of each original cuisse into the waist overlap.
## Only the skin-weighted upper thigh caps change; no changes to UVs,
## indices, skinning, torso/skirt, knees, lower leg armor or boots.
static func build(armor:Skeleton3D)->MeshInstance3D:
	var piece:=armor.get_node_or_null("piernas") as MeshInstance3D
	if piece==null or piece.skin==null:return null
	var source:=piece.mesh as ArrayMesh
	if source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0:return null
	var arrays:=source.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var tangents:PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
	var bones:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
	var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
	var stride:=weights.size()/vertices.size()
	var thigh_binds:Dictionary={}
	for i in piece.skin.get_bind_count():
		var n:=String(piece.skin.get_bind_name(i))
		var j:=piece.skin.get_bind_bone(i)
		if n.is_empty() and j>=0:n=String(armor.get_bone_name(j))
		if n in ["Thigh.L","Thigh.R"]:thigh_binds[i]=true
	var changed:=0
	var largest:=0.
	for i in vertices.size():
		var v:=vertices[i]
		var amount:=0.
		for k in stride:
			var idx:=i*stride+k
			if thigh_binds.has(bones[idx]):amount+=weights[idx]
		if amount<.001:continue
		# Lift the visible thigh plate face, not just its highest point
		# (which is buried beneath the skirt). Taper towards the knees
		# and the inner edge; leave the skirt and its hinges untouched.
		var u:=clampf((v.y+1.245)/.235,0.,1.)
		var envelope:=u*u*(3.-2.*u)
		var lift:=.139*amount*smoothstep(.047,.105,absf(v.x))
		# Cancel the plate-socket lift at the lower hem so it still overlaps
		# the blue knee cup. Vertices weighted to shin never enter this pass.
		var keep := clampf((v.y+1.190)/.145,0.,1.)
		var hold := 1.-keep*keep*(3.-2.*keep)
		var dy:=lift*envelope-.086*amount*hold
		var slope:=lift*6.*u*(1.-u)/.235+.086*amount*6.*keep*(1.-keep)/.145
		var dz:=.008*amount*envelope
		var dz_slope:=.008*amount*6.*u*(1.-u)/.235
		vertices[i]=v+Vector3(0.,dy,dz)
		var normal:=normals[i]
		normals[i]=Vector3(normal.x,(normal.y-dz_slope*normal.z)/(1.+slope),normal.z).normalized()
		var t:=Vector3(tangents[4*i],tangents[4*i+1],tangents[4*i+2])
		t=Vector3(t.x,t.y*(1.+slope),t.z+dz_slope*t.y)
		t=(t-normals[i]*t.dot(normals[i])).normalized()
		tangents[4*i]=t.x
		tangents[4*i+1]=t.y
		tangents[4*i+2]=t.z
		changed+=1
		largest=maxf(largest,dy)
	if changed==0:return null
	var morph:Array=[]
	morph.resize(Mesh.ARRAY_MAX)
	morph[Mesh.ARRAY_VERTEX]=vertices
	morph[Mesh.ARRAY_NORMAL]=normals
	morph[Mesh.ARRAY_TANGENT]=tangents
	var mesh:=ArrayMesh.new()
	mesh.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_blend_shape("IdleCuissesUnderWaist")
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,source.surface_get_arrays(0),[morph],{},source.surface_get_format(0) & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_CUSTOM1 | Mesh.ARRAY_FORMAT_CUSTOM2 | Mesh.ARRAY_FORMAT_CUSTOM3 | (0xfff << Mesh.ARRAY_FORMAT_CUSTOM_BASE)))
	if mesh.get_surface_count()!=1:return null
	mesh.surface_set_material(0,source.surface_get_material(0))
	piece.mesh=mesh
	print("PLANTA_THIGH_COVERAGE_READY ",changed," vertices, max rise ",largest)
	return piece
