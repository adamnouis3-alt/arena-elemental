extends RefCounted
## Rebaja aristas de la rejilla y añade lomos suaves, con límite local y lejos del cauce.
const PATCHES:=[Vector4(-323.,-286.,55.,62.),Vector4(332.,-184.,53.,37.),
	Vector4(574.,-176.,47.,52.),Vector4(552.,109.,65.,57.)]

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--lomas-base")

static func sculpt(xs:PackedFloat32Array,zs:PackedFloat32Array,source:PackedFloat32Array,water:float) -> PackedFloat32Array:
	var out:=source.duplicate()
	var nx:=xs.size()
	var touched:=0
	var max_change:=0.
	for zone:Vector4 in PATCHES:
		var low_x:=maxi(1,xs.bsearch(zone.x-zone.z))
		var low_z:=maxi(1,zs.bsearch(zone.y-zone.w))
		var high_x:=mini(nx-1,xs.bsearch(zone.x+zone.z))
		var high_z:=mini(zs.size()-1,zs.bsearch(zone.y+zone.w))
		for j in range(low_z,high_z):
			var z:=zs[j]
			var v:=(z-zs[j-1])/(zs[j+1]-zs[j-1])
			for i in range(low_x,high_x):
				var x:=xs[i]
				var k:=(j*nx+i)*4
				if source[k]<water+10. or source[k+1]>.024 or source[k+2]>.18: continue
				var p:=Vector2((x-zone.x)/zone.z,(z-zone.y)/zone.w)
				var zone_falloff:=1.-smoothstep(.54,1.,p.length())
				if zone_falloff<=0.: continue
				var u:=(x-xs[i-1])/(xs[i+1]-xs[i-1])
				var surrounding:=(lerpf(source[k-4],source[k+4],u)+lerpf(source[k-4*nx],source[k+4*nx],v))*.5
				# Tres escalas suaves de erosión, sin sumar ruido vértice a vértice.
				var spur:=sin(x*.104+z*.064)+.53*sin(x*.081-z*.023)+.24*sin(x*.213+z*.127)
				var detail:=clampf((surrounding-source[k])*.58,-.59,.59)+spur*.43
				var change:=clampf(detail,-1.34,1.34)*zone_falloff
				out[k]=source[k]+change
				max_change=maxf(max_change,absf(change))
				touched+=1
	print("VALLE_LOMAS vértices=",touched," delta_m=",snappedf(max_change,.001))
	return out
