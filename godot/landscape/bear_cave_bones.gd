extends RefCounted
## Original anatomical props. +Z anterior, native scale in metres.
const CRANIUM:=preload("res://landscape/assets/cave/cranium.obj")
const FINISH:=preload("res://landscape/bear_cave_bone.gdshader")

static func material() -> ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=FINISH
	return m

static func skull(st:SurfaceTool,group:Node3D,finish:Material,at:Vector3,pre:Basis,n:int) -> void:
	var vault:=MeshInstance3D.new()
	vault.name="CraneoEsculpido_%d"%n
	vault.mesh=CRANIUM
	vault.material_override=finish
	vault.transform=Transform3D(pre,at)
	vault.set_meta("no_toon",true)
	group.add_child(vault)
	var jaw:=pre*Basis(Vector3.RIGHT,.15+float(n%4)*.12)
	var jaw_p:=at+pre*Vector3(0.,-.017,-.021)
	var jaw_curve:=PackedVector3Array()
	var dims:=PackedVector2Array()
	for i in 17:
		var t:=float(i)/16.
		var a:=lerpf(-1.75,1.75,t)
		var x:=sin(a)*.045
		var z:=cos(a)*.118-.007
		var y:=-.050+.024*pow(absf(x)/.045,2.)
		jaw_curve.append(jaw_p+jaw*Vector3(x,y,z))
		dims.append(Vector2(.007+.004*sin(t*PI),.010+.005*pow(absf(t-.5)*2.,2.)))
	tube(st,jaw_curve,dims,9,n*.7)
	for side in [-1.,1.]:
		var a:=jaw_p+jaw*Vector3(side*.044,-.026,-.028)
		var b:=at+pre*Vector3(side*.050,-.005,-.017)
		tube(st,PackedVector3Array([a,a.lerp(b,.55)+jaw*Vector3(0.,-.006,.007),b]),PackedVector2Array([Vector2(.013,.012),Vector2(.010,.012),Vector2(.007,.009)]),8,n*.4)
	for row in 2:
		var basis:=pre if row==0 else jaw
		var base:=at if row==0 else jaw_p
		var y:=-.036 if row==0 else -.045
		for i in 12:
			if (n*7+i*19+row*11)%23<3: continue
			var a:=lerpf(-1.33,1.33,float(i)/11.)
			var p:=base+basis*Vector3(sin(a)*(.034 if row==0 else .037),y,cos(a)*(.034 if row==0 else .032)+(.075 if row==0 else .079))
			var d:=basis.y*(-1. if row==0 else 1.)
			var r:=.0038+.0018*absf(sin(a))
			tube(st,PackedVector3Array([p,p+d*.006,p+d*(.010+float((i+n)%3)*.0009)]),PackedVector2Array([Vector2(r,r*.85),Vector2(r*.94,r*.82),Vector2(r*.62,r*.51)]),7,a)

static func shaft(st:SurfaceTool,a:Vector3,b:Vector3,r:float,seed:float,broken:bool=false) -> void:
	var direction:=(b-a).normalized()
	var curve:=PackedVector3Array()
	var sizes:=PackedVector2Array()
	var bend:=direction.cross(Vector3.UP).normalized()*.015
	for i in 9:
		var t:=float(i)/8.
		var bulge:=.55+.47*pow(absf(t-.5)*2.,3.)
		if broken: bulge*=1.-.27*t*t*t
		curve.append(a.lerp(b,t)+bend*sin(t*PI)*sin(seed))
		sizes.append(Vector2(r*bulge,r*bulge*(.73+.16*sin(t*7.+seed))))
	tube(st,curve,sizes,10,seed,broken)

static func rib(st:SurfaceTool,p:Vector3,across:Vector3,front:Vector3,w:float,h:float,side:float,seed:float,broken:bool) -> void:
	var curve:=PackedVector3Array()
	var dims:=PackedVector2Array()
	for i in 11:
		var t:=float(i)/10.
		var a:=t*(1.68 if broken else 2.46)
		curve.append(p+across*side*sin(a)*w+Vector3.UP*(.023*t+sin(a*.88)*h)+front*(t*.139+w*t*t*.20))
		dims.append(Vector2(lerpf(.015,.006,t),lerpf(.0095,.0044,t)))
	tube(st,curve,dims,8,seed,broken)

static func tube(st:SurfaceTool,points:PackedVector3Array,dimensions:PackedVector2Array,sides:int,seed:float,broken:bool=false) -> void:
	var verts:=PackedVector3Array()
	var norms:=PackedVector3Array()
	for i in points.size():
		var axis:=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		var tx:=axis.cross(Vector3.UP if absf(axis.y)<.92 else Vector3.FORWARD).normalized()
		var ty:=axis.cross(tx)
		for j in sides:
			var a:=float(j)*TAU/float(sides)
			var radial:=tx*cos(a)+ty*sin(a)
			var size:=dimensions[i]
			var noisy:=1.+.11*sin(a*3.+seed)+.067*cos(a*5.+float(i)*.67)
			var edge:=0.
			if broken and i==points.size()-1: edge=.009*sin(seed+float(j)*4.3)
			verts.append(points[i]+(tx*cos(a)*size.x+ty*sin(a)*size.y)*noisy+axis*edge)
			norms.append(radial)
	for i in points.size()-1:
		for j in sides:
			var a:=i*sides+j
			var b:=i*sides+(j+1)%sides
			var c:=a+sides
			var d:=b+sides
			emit(st,verts,norms,a,c,b)
			emit(st,verts,norms,b,c,d)
	for j in sides:
		var z:=(points.size()-1)*sides
		var k:=(j+1)%sides
		cap(st,points[0],verts[j],verts[k])
		cap(st,points[-1],verts[z+k],verts[z+j])

static func emit(st:SurfaceTool,verts:PackedVector3Array,norms:PackedVector3Array,a:int,b:int,c:int) -> void:
	var winding:=(verts[c]-verts[a]).cross(verts[b]-verts[a])
	if winding.dot(norms[a])<0.:
		var temp:=b
		b=c
		c=temp
	for i in [a,b,c]:
		st.set_normal(norms[i])
		st.set_uv(Vector2(verts[i].x,verts[i].z))
		st.add_vertex(verts[i])

static func cap(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3) -> void:
	var n:=(c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		st.set_normal(n)
		st.set_uv(Vector2(p.x,p.z))
		st.add_vertex(p)
