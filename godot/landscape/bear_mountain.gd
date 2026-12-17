extends RefCounted
## Corte local en una montaña existente, no elevación artificial del mapa.
const Plan:=preload("res://landscape/bear_cave_plan.gd")
const SITE:=Plan.SITE
const Skylight:=preload("res://landscape/bear_cave_skylight.gd")
static var _original:=PackedFloat32Array()
static var _xs:=PackedFloat32Array()
static var _zs:=PackedFloat32Array()

static func lower(axis:PackedFloat32Array,v:float) -> int:
	var lo:=0
	var hi:=axis.size()-1
	while hi-lo>1:
		var mid:=(lo+hi)>>1
		if axis[mid]<=v: lo=mid
		else: hi=mid
	return lo

static func uncut(x:float,z:float) -> float:
	var i:=lower(_xs,x)
	var j:=lower(_zs,z)
	var u:=clampf(inverse_lerp(_xs[i],_xs[i+1],x),0.,1.)
	var v:=clampf(inverse_lerp(_zs[j],_zs[j+1],z),0.,1.)
	var stride:=_xs.size()*4
	var k:=i*4+j*stride
	var a:=_original[k]
	var b:=_original[k+4]
	var c:=_original[k+stride]
	var d:=_original[k+stride+4]
	if u+v<=1.: return a*(1.-u-v)+b*u+c*v
	return b*(1.-v)+c*(1.-u)+d*(u+v-1.)

## Exact mesh of the original ridge over the affected grid cells. Matching the
## neighboring triangles avoids a long discolored shell or a crack in the hillside.
static func restore_skin(carved:PackedFloat32Array,datum:float,local_base:float) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx:=_xs.size()
	for iz in range(lower(_zs,SITE.y-63.7),lower(_zs,SITE.y-12.0)+1):
		var s:=SITE.y-_zs[iz]
		var lo:=lower(_xs,SITE.x+Plan.section(s,1)-Plan.cover_width(s)-5.)
		var hi:=lower(_xs,SITE.x+Plan.section(s,1)+Plan.cover_width(s)+5.)
		for ix in range(lo,hi+1):
			for turn in 2:
				var found:=false
				var offsets:Array=[Vector2i(0,0),Vector2i(1,0),Vector2i(0,1)] if turn==0 else [Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]
				for q:Vector2i in offsets:
					var v:=((iz+q.y)*nx+ix+q.x)*4
					found=found or _original[v]-carved[v]>.038
				if not found: continue
				var ps:=PackedVector3Array()
				var ns:=PackedVector3Array()
				var cs:=PackedColorArray()
				for q:Vector2i in offsets:
					var x:=ix+q.x
					var z:=iz+q.y
					var k:=(z*nx+x)*4
					var a:=maxi(0,x-1); var b:=mini(nx-1,x+1)
					var c:=maxi(0,z-1); var e:=mini(_zs.size()-1,z+1)
					var dx:=(_original[(z*nx+a)*4]-_original[(z*nx+b)*4])/(_xs[b]-_xs[a])
					var dz:=(_original[(c*nx+x)*4]-_original[(e*nx+x)*4])/(_zs[e]-_zs[c])
					ns.append(Vector3(dx,1.,dz).normalized())
					cs.append(Color(_original[k+1],_original[k+2],_original[k+3],0.))
					ps.append(Vector3(_xs[x]-SITE.x,_original[k]-datum-local_base,_zs[z]-SITE.y))
				if not Skylight.may_cut(ps[0],ps[1],ps[2]):
					for k in 3: write_skin(st,ps[k],ns[k],cs[k])
				else:
					var keep:=Skylight.outside(ps[0],ps[1],ps[2])
					for p in keep:
						var d0:=Vector2(ps[1].x-ps[0].x,ps[1].z-ps[0].z)
						var d1:=Vector2(ps[2].x-ps[0].x,ps[2].z-ps[0].z)
						var d2:=Vector2(p.x-ps[0].x,p.z-ps[0].z)
						var det:=d0.cross(d1)
						var u:=d2.cross(d1)/det
						var v:=d0.cross(d2)/det
						var w:=Vector3(1.-u-v,u,v)
						var n:Vector3=ns[0]*w.x+ns[1]*w.y+ns[2]*w.z
						var color:Color=cs[0]*w.x+cs[1]*w.y+cs[2]*w.z
						write_skin(st,p,n.normalized(),color)

	st.generate_tangents()
	st.index()
	return st.commit()

static func write_skin(st:SurfaceTool,p:Vector3,n:Vector3,c:Color) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.set_uv(Vector2(p.x,p.z)+SITE)
	st.add_vertex(p)

static func sculpt(xs:PackedFloat32Array,zs:PackedFloat32Array,grid:PackedFloat32Array) -> PackedFloat32Array:
	_original=grid
	_xs=xs
	_zs=zs
	var out:=grid.duplicate()
	var y0:=uncut(SITE.x,SITE.y)
	for j in range(lower(zs,SITE.y-Plan.COVER_DEPTH),lower(zs,SITE.y+7.)+2):
		var s:=SITE.y-zs[j]
		var center:=Plan.section(s,1)
		var width:=Plan.cut_width(s)
		for i in range(lower(xs,SITE.x+center-width-8.),lower(xs,SITE.x+center+width+8.)+2):
			var x:=xs[i]-SITE.x
			var k:=(j*xs.size()+i)*4
			if grid[k+1]>.024 or grid[k+2]>.5: continue
			var fade_back:=1.-smoothstep(56.7,62.2,s)
			var cut:=(1.-smoothstep(width,width+6.8,absf(x-center)))*smoothstep(-2.2,3.8,s)*fade_back
			if cut<=0.: continue
			out[k]=lerpf(grid[k],minf(grid[k],Plan.raw_floor(y0,x,s)),cut)
			# La cicatriz recupera la misma caliza del acantilado.
			out[k+3]=maxf(grid[k+3],.47*cut)
	# Afloramientos en la propia ladera: el terreno y la colisión comparten este relieve.
	# La cámara, su aproximación y el borde que cose la bóveda no se mueven.
	for j in range(lower(zs,SITE.y-66.),lower(zs,SITE.y-9.)+2):
		var s:=SITE.y-zs[j]
		for i in range(lower(xs,SITE.x-37.),lower(xs,SITE.x+37.)+2):
			var x:=xs[i]-SITE.x
			var k:=(j*xs.size()+i)*4
			if grid[k+1]>.024 or grid[k+2]>.5: continue
			var rim:=maxf(smoothstep(Plan.cut_width(s)+5.7,Plan.cover_width(s)+4.,absf(x-Plan.section(s,1))),smoothstep(61.5,65.,s))
			var band:=(1.-smoothstep(.59,1.14,Vector2((x-3.)/36.,(s-31.)/34.).length()))
			var strata:=sin((s-x*.18)*.28+.48*sin(x*.106))
			var joints:=sin(x*.29+s*.089)*cos(x*.14-s*.089)
			var rock:=clampf(.23+strata*.51+joints*.47,0.,1.)
			var weight:=rim*band*smoothstep(8.,16.,s)
			out[k]+=weight*rock*3.35
			out[k+3]=maxf(out[k+3],weight*rock*.77)
	return out
