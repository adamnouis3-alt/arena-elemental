extends RefCounted
## Local rest-space sculpt. Reuses all skin weights, UVs and index LODs.
const Fur := preload("res://scripts/game/valley_fur_cards.gd")
const ORBITS: Array[Vector3] = [Vector3(.0755,.8406,.8386),Vector3(-.047,.8375,.8417)]
const GAZE: Array[Vector3] = [Vector3(.460,-.265,.847),Vector3(-.386,-.311,.869)]
static var _meshes:Dictionary={}
static func _form(p:Vector3)->Vector3:
	var d:=Vector3.ZERO
	var cheek:=smoothstep(.59,.71,p.z)*(1.-smoothstep(.805,.887,p.z))
	cheek*=smoothstep(.67,.743,p.y)*(1.-smoothstep(.814,.918,p.y))
	var muzzle:=smoothstep(.758,.848,p.z)*smoothstep(.69,.748,p.y)*(1.-smoothstep(.797,.86,p.y))
	var nose:=smoothstep(.897,.942,p.z)
	d.x=(p.x-.0145)*(.153*cheek+.19*muzzle*(1.-nose))
	d.z=lerpf(-.015*muzzle*smoothstep(.807,.895,p.z),-.009,nose)
	var lower_lip:=smoothstep(.765,.844,p.z)*smoothstep(.628,.685,p.y)*(1.-smoothstep(.714,.736,p.y))
	d.y=.007*cheek+(-.003*muzzle+.010*lower_lip)*(1.-nose)
	var i:=0 if p.x>.0135 else 1
	var q:=p-ORBITS[i]
	var g:=GAZE[i]
	var brow:=exp(-pow(q.x/.053,2.)-pow(q.z/.050,2.)-pow((q.y-.025)/.023,2.))
	var inner:=exp(-pow(q.x/.045,2.)-pow(q.z/.037,2.)-pow(q.y/.021,2.))
	# Upper eye sits in shade under a rounded brow; corners and muzzle follow the same field.
	d.y+=-.0045*brow-q.y*.075*inner
	d+=g*(.009*brow-.007*inner)
	return p+d

static func apply(source:ArrayMesh)->ArrayMesh:
	if _meshes.has(source): return _meshes[source]
	if source.get_blend_shape_count()!=0: return source
	var result:=ArrayMesh.new()
	result.resource_name=source.resource_name
	for s in source.get_surface_count():
		var a:=source.surface_get_arrays(s)
		var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		var t:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
		var eps:=.0005
		for i in v.size():
			var p:=v[i]
			if p.z<.48 or p.y<.56: continue
			var fixed:=_form(p)
			if p.distance_squared_to(fixed)<1e-10: continue
			v[i]=fixed
			var jac:=Basis((_form(p+Vector3(eps,0,0))-fixed)/eps,(_form(p+Vector3(0,eps,0))-fixed)/eps,(_form(p+Vector3(0,0,eps))-fixed)/eps)
			if jac.determinant()<.25: continue
			n[i]=(jac.inverse().transposed()*n[i]).normalized()
			if t.size()!=v.size()*4: continue
			var k:=i*4
			var vt:=jac*Vector3(t[k],t[k+1],t[k+2])
			vt=(vt-n[i]*n[i].dot(vt)).normalized()
			t[k]=vt.x;t[k+1]=vt.y;t[k+2]=vt.z
		a[Mesh.ARRAY_VERTEX]=v
		a[Mesh.ARRAY_NORMAL]=n
		a[Mesh.ARRAY_TANGENT]=t
		result.add_surface_from_arrays(source.surface_get_primitive_type(s),a,[],Fur.lods(source,s),source.surface_get_format(s)&Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		result.surface_set_material(s,source.surface_get_material(s))
		result.surface_set_name(s,source.surface_get_name(s))
	_meshes[source]=result
	return result
