extends RefCounted
## Suavizado local sobre el Poza original, en la rejilla irregular del valle.

const Trail:=preload("res://landscape/trail_plan.gd")
const Ravine:=preload("res://landscape/ravine_plan.gd")
const FEATHER:=17.
const PASSES:=3

static func apply(xs:PackedFloat32Array,zs:PackedFloat32Array,original:PackedFloat32Array,
		layout:Dictionary,water:float) -> PackedFloat32Array:
	var mask:=_mask(xs,zs,original,layout,water)
	var detail:=PackedFloat32Array()
	detail.resize(xs.size()*zs.size())
	var result:=original
	for step in range(PASSES):
		result=_smooth_pass(xs,zs,original,result,mask,detail,step==0)
	return result

static func _smooth_pass(xs:PackedFloat32Array,zs:PackedFloat32Array,original:PackedFloat32Array,
		source:PackedFloat32Array,mask:PackedFloat32Array,detail:PackedFloat32Array,first:bool) -> PackedFloat32Array:
	var nx:=xs.size()
	var result:=source.duplicate()
	var curvature:=PackedFloat32Array()
	curvature.resize(nx*zs.size())
	for j in range(1,zs.size()-1):
		var vz:=(zs[j]-zs[j-1])/(zs[j+1]-zs[j-1])
		for i in range(1,nx-1):
			var k:=(j*nx+i)*4
			var vx:=(xs[i]-xs[i-1])/(xs[i+1]-xs[i-1])
			var x_at:=lerpf(source[k-4],source[k+4],vx)
			var z_at:=lerpf(source[k-nx*4],source[k+nx*4],vz)
			curvature[j*nx+i]=(x_at+z_at)*.5-source[k]
	for j in range(2,zs.size()-2):
		var span_z:=zs[j+1]-zs[j-1]
		var vz:=(zs[j]-zs[j-1])/span_z
		for i in range(2,nx-2):
			var vertex:=j*nx+i
			var blend:=mask[vertex]
			if blend==0.: continue
			var k:=vertex*4
			var span_x:=xs[i+1]-xs[i-1]
			var x_at:=lerpf(curvature[vertex-1],curvature[vertex+1],(xs[i]-xs[i-1])/span_x)
			var z_at:=lerpf(curvature[vertex-nx],curvature[vertex+nx],vz)
			# Se corrigen los cambios bruscos de curvatura, no la curvatura de toda la ladera.
			var residue:=curvature[vertex]-(x_at+z_at)*.5
			if first: detail[vertex]=smoothstep(.002,.028,absf(residue))
			var slope:=Vector2((source[k+4]-source[k-4])/span_x,(source[k+nx*4]-source[k-nx*4])/span_z).length()
			var gain:=lerpf(.40,.20,smoothstep(.56,1.32,slope))*detail[vertex]
			var anchor:=original[k]
			var limit:=lerpf(.56,.86,smoothstep(27.,90.,anchor))*blend
			result[k]=anchor+clampf(source[k]-anchor+residue*gain*blend,-limit,limit)
	return result

static func _mask(xs:PackedFloat32Array,zs:PackedFloat32Array,source:PackedFloat32Array,
		layout:Dictionary,water:float) -> PackedFloat32Array:
	var nx:=xs.size()
	var dx:=_max_step(xs)
	var dz:=_max_step(zs)
	# Un vértice puede sostener cualquiera de las celdas adyacentes. Se añade
	# también el mayor paso que usan las normales en el borde de esos triángulos.
	var support:=Vector2(dx,dz).length()+maxf(dx,dz)
	var mask:=PackedFloat32Array()
	mask.resize(nx*zs.size())
	var banks:=_banks(xs,zs,source)
	for i in range(nx):
		var x:=xs[i]
		var river:=275.+21.*sin(x*.009)+12.*cos(x*.016)+2.5*sin(x*.058)+1.4*sin(x*.123)
		var lo:=river-60.; var hi:=river+38.
		for column in range(maxi(0,i-2),mini(nx,i+3)):
			lo=minf(lo,banks[column].x)
			hi=maxf(hi,banks[column].y)
		for j in range(zs.size()):
			var z:=zs[j]
			var k:=j*nx+i
			var edge:=minf(minf(x-xs[0],xs[-1]-x),minf(z-zs[0],zs[-1]-z))
			# La banda cubre el recorte de river.bin y las orillas marcadas en verde.
			var bank:=maxf(lo-z,z-hi)
			var shore:=smoothstep(water+.80,water+1.90,source[k*4])
			mask[k]=smoothstep(FEATHER,FEATHER*2.,edge)*smoothstep(support,support+FEATHER,bank)*shore
	for lane:Array in layout.lanes.values():
		for i in range(1,lane.size()):
			var a:Array=lane[i-1]; var b:Array=lane[i]
			_protect(mask,xs,zs,Vector2(a[0],a[1]),Vector2(b[0],b[1]),8.+support)
	_protect_line(mask,xs,zs,Ravine.ROUTE,3.4+support)
	_protect_line(mask,xs,zs,Trail.CASCADE_LINE,6.+support)
	_protect(mask,xs,zs,Vector2(26.,252.),Vector2(26.,338.),4.+support)
	_protect(mask,xs,zs,Vector2(-34.,-324.),Vector2(-34.,-324.),26.+support)
	_protect(mask,xs,zs,Vector2(-32.8,-318.1),Vector2(-23.84,-289.25),5.+support)
	_protect(mask,xs,zs,Vector2(-71.,-405.),Vector2(-71.,-405.),5.+support)
	return mask

static func _banks(xs:PackedFloat32Array,zs:PackedFloat32Array,source:PackedFloat32Array) -> PackedVector2Array:
	var banks:=PackedVector2Array()
	banks.resize(xs.size())
	# El canal verde ya contiene las prolongaciones irregulares de la ribera.
	for i in range(xs.size()):
		var lo:=INF; var hi:=-INF
		for j in range(zs.bsearch(180.),zs.size()):
			if source[(j*xs.size()+i)*4+2]<=.01: continue
			lo=minf(lo,zs[j])
			hi=maxf(hi,zs[j])
		banks[i]=Vector2(lo,hi)
	return banks

static func _max_step(axis:PackedFloat32Array) -> float:
	var step:=0.
	for i in range(1,axis.size()): step=maxf(step,axis[i]-axis[i-1])
	return step

static func _protect_line(mask:PackedFloat32Array,xs:PackedFloat32Array,zs:PackedFloat32Array,
		points:Array,radius:float) -> void:
	for i in range(1,points.size()):
		_protect(mask,xs,zs,points[i-1],points[i],radius)

static func _protect(mask:PackedFloat32Array,xs:PackedFloat32Array,zs:PackedFloat32Array,
		a:Vector2,b:Vector2,radius:float) -> void:
	var reach:=radius+FEATHER
	var x0:=xs.bsearch(minf(a.x,b.x)-reach)
	var x1:=xs.bsearch(maxf(a.x,b.x)+reach)
	var z0:=zs.bsearch(minf(a.y,b.y)-reach)
	var z1:=zs.bsearch(maxf(a.y,b.y)+reach)
	var axis:=b-a
	var inv_length_sq:=1./maxf(axis.length_squared(),.001)
	for j in range(z0,z1):
		for i in range(x0,x1):
			var k:=j*xs.size()+i
			if mask[k]==0.: continue
			var local:=Vector2(xs[i],zs[j])-a
			var offset:=local-axis*clampf(local.dot(axis)*inv_length_sq,0.,1.)
			mask[k]=minf(mask[k],smoothstep(radius,reach,offset.length()))
