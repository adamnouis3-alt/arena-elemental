extends RefCounted
## Flight-only deformation of copies of the imported eagle mesh. The original source,
## perched contacts, UVs and material assignments are never changed.

const TUCK := "TuckInFlight"
const TARSUS := Vector3(0.,.212,.017)
const ANKLE_TURN := 1.28

static func variant(source:ArrayMesh, feet:bool)->ArrayMesh:
	var mesh:=ArrayMesh.new()
	mesh.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_blend_shape(TUCK)
	for i in source.get_surface_count():
		var base:=source.surface_get_arrays(i)
		var changed:=base[Mesh.ARRAY_VERTEX].duplicate() as PackedVector3Array
		var norms:=base[Mesh.ARRAY_NORMAL].duplicate() as PackedVector3Array
		for j in changed.size():
			var v:=changed[j]
			if feet:
				var turn:=ANKLE_TURN*(1.-smoothstep(.085,.244,v.y))
				var pivot:=Vector3(v.x*.92,TARSUS.y,TARSUS.z)
				changed[j]=(v-pivot).rotated(Vector3.RIGHT,turn)+pivot
				norms[j]=norms[j].rotated(Vector3.RIGHT,turn)
			else:
				# Sweep folded rear feathers into the body contour, keeping the
				# tail and original silhouette around head, chest, and shoulders.
				var fold:=(1.-smoothstep(-.49,-.13,v.z))*(1.-smoothstep(.40,.63,v.y))
				var leg:=(1.-smoothstep(.133,.29,v.y))*smoothstep(-.13,-.028,v.z)
				changed[j]=Vector3(v.x*(1.-.19*fold),v.y-.061*fold+.042*leg,v.z+.160*fold-.104*leg)
		var blend:=[]
		blend.resize(Mesh.ARRAY_MAX)
		blend[Mesh.ARRAY_VERTEX]=changed
		blend[Mesh.ARRAY_NORMAL]=norms
		blend[Mesh.ARRAY_TANGENT]=base[Mesh.ARRAY_TANGENT]
		var shapes:Array[Array]=[blend]
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(i),base,shapes)
		mesh.surface_set_material(i,source.surface_get_material(i))
	return mesh
