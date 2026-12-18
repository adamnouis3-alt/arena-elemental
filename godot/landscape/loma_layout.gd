extends RefCounted
## Site plan shared by the terrain mesh, foliage and the real PlayerSim surfaces.
const SITE := Vector2(22.0,348.0)
const EIN := Vector2(-.69,7.16)
const BASE := 5.83
const TURN := -PI*.5
const SCALE := 1.35

static func local(x:float,z:float) -> Vector2:
	return Vector2(z-SITE.y,SITE.x-x)/SCALE # en metros del modelo (la casa se escala: valley_loma.gd SCALE)

static func clear_site(x:float,z:float, margin:float=0.) -> bool:
	var q:=local(x,z)
	return q.x > -5.05-margin and q.x < 8.15+margin and q.y > -4.5-margin and q.y < 8.10+margin

static func shape(xs:PackedFloat32Array,zs:PackedFloat32Array,src:PackedFloat32Array,datum:float) -> void:
	var stride:=xs.size()*4
	for j in zs.size():
		if absf(zs[j]-SITE.y)>13.: continue
		for i in xs.size():
			if absf(xs[i]-SITE.x)>17.: continue
			var q:=local(xs[i],zs[j])
			var d:=Vector2(maxf(maxf(-4.75-q.x,q.x-7.95),0.),maxf(maxf(-4.25-q.y,q.y-6.55),0.)).length()
			var near_path:=1.-smoothstep(.85,2.1,absf(q.x+.69))
			var walk:=near_path*smoothstep(5.6,6.6,q.y)*(1.-smoothstep(12.9,14.4,q.y))
			var blend:=maxf(1.-smoothstep(.06,3.8,d),walk*.63)
			var k:=j*stride+i*4
			src[k]=lerpf(src[k],BASE+datum-.024,blend)
			src[k+1]=maxf(src[k+1],walk*.89)
