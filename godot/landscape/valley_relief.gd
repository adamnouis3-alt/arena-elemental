extends RefCounted
## Cordilleras en los bordes oeste, sur y noreste, y lomas suaves en la pradera. Se suma a la altura que ya
## hay (conserva el detalle) y se aparta de agua, sendas, parajes y el inicio. Sin `--relieve-base` queda el terreno anterior.
const SEED:=4417
const KEEP_R:=[[142.,528.,60.],[339.,379.,60.],[26.,270.,60.],[-380.,76.,70.],[-410.,-252.,60.],[-268.,-425.,60.],
	[241.,-82.,80.],[497.,-112.,70.],[15.,-495.,60.],[-120.,-625.,70.],[7.5,333.,70.]]

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--relieve-base")

static func _dist(a:PackedFloat32Array,nx:int,nz:int,step:float) -> PackedFloat32Array:
	# Distancia en metros a la celda marcada más cercana (chaflán 3-4, dos pasadas).
	var d:=PackedFloat32Array();d.resize(a.size())
	for n in a.size(): d[n]=0. if a[n]>.5 else 1e6
	var s1:=step;var s2:=step*1.4142
	for j in nz:
		for i in nx:
			var n:=j*nx+i;var v:=d[n]
			if i>0: v=minf(v,d[n-1]+s1)
			if j>0:
				v=minf(v,d[n-nx]+s1)
				if i>0: v=minf(v,d[n-nx-1]+s2)
				if i<nx-1: v=minf(v,d[n-nx+1]+s2)
			d[n]=v
	for j in range(nz-1,-1,-1):
		for i in range(nx-1,-1,-1):
			var n:=j*nx+i;var v:=d[n]
			if i<nx-1: v=minf(v,d[n+1]+s1)
			if j<nz-1:
				v=minf(v,d[n+nx]+s1)
				if i<nx-1: v=minf(v,d[n+nx+1]+s2)
				if i>0: v=minf(v,d[n+nx-1]+s2)
			d[n]=v
	return d

static func _blur(a:PackedFloat32Array,nx:int,nz:int,r:int) -> PackedFloat32Array:
	# Desenfoque de caja separable (dos pasadas): da a la máscara de protección un borde ancho y suave.
	var t:=PackedFloat32Array();t.resize(a.size())
	var o:=PackedFloat32Array();o.resize(a.size())
	for j in nz:
		var acc:=0.;var base:=j*nx
		for i in range(-r,r+1): acc+=a[base+clampi(i,0,nx-1)]
		for i in nx:
			t[base+i]=acc/(2*r+1)
			acc+=a[base+clampi(i+r+1,0,nx-1)]-a[base+clampi(i-r,0,nx-1)]
	for i in nx:
		var acc:=0.
		for j in range(-r,r+1): acc+=t[clampi(j,0,nz-1)*nx+i]
		for j in nz:
			o[j*nx+i]=acc/(2*r+1)
			acc+=t[clampi(j+r+1,0,nz-1)*nx+i]-t[clampi(j-r,0,nz-1)*nx+i]
	return o

static func _water_mask(xs:PackedFloat32Array,zs:PackedFloat32Array,src:PackedFloat32Array,water:float) -> PackedFloat32Array:
	# Agua y cauces con un borde de ~170 m: los montes se separan del río con una falda ancha, no con un muro.
	var nx:=xs.size();var nz:=zs.size()
	var p:=PackedFloat32Array();p.resize(nx*nz)
	for j in nz:
		for i in nx:
			var k:=(j*nx+i)*4
			if src[k]<water+3.5 or src[k+1]>.024 or src[k+2]>.18: p[j*nx+i]=1.
	return _dist(p,nx,nz,xs[1]-xs[0])

static func _protect(xs:PackedFloat32Array,zs:PackedFloat32Array,src:PackedFloat32Array,plan:Dictionary,water:float) -> PackedFloat32Array:
	var nx:=xs.size();var nz:=zs.size()
	var p:=PackedFloat32Array();p.resize(nx*nz)
	for j in nz:
		for i in nx:
			var k:=(j*nx+i)*4
			if src[k]<water+3.5 or src[k+1]>.024 or src[k+2]>.18: p[j*nx+i]=1.
	var step:=xs[1]-xs[0]
	# Sendas: se marca cada punto y su entorno de ~12 m.
	for lane in (plan.get("lanes",{}) as Dictionary).values():
		for pt in lane:
			_stamp(p,xs,zs,nx,nz,float(pt[0]),float(pt[1]),12.,step)
	for kp in KEEP_R: _stamp(p,xs,zs,nx,nz,kp[0],kp[1],kp[2],step)
	return _dist(p,nx,nz,xs[1]-xs[0])

static func _stamp(p:PackedFloat32Array,xs:PackedFloat32Array,zs:PackedFloat32Array,nx:int,nz:int,cx:float,cz:float,r:float,step:float) -> void:
	var i0:=maxi(0,int((cx-r-xs[0])/step));var i1:=mini(nx-1,int((cx+r-xs[0])/step)+1)
	var j0:=maxi(0,int((cz-r-zs[0])/step));var j1:=mini(nz-1,int((cz+r-zs[0])/step)+1)
	for j in range(j0,j1+1):
		for i in range(i0,i1+1):
			if Vector2(xs[i]-cx,zs[j]-cz).length()<=r: p[j*nx+i]=1.

static func sculpt(xs:PackedFloat32Array,zs:PackedFloat32Array,source:PackedFloat32Array,plan:Dictionary,water:float) -> PackedFloat32Array:
	var out:=source.duplicate()
	var nx:=xs.size();var nz:=zs.size()
	var prot:=_protect(xs,zs,source,plan,water)
	var wet:=_water_mask(xs,zs,source,water)
	var ridge:=FastNoiseLite.new();ridge.seed=SEED;ridge.frequency=1./210.
	ridge.fractal_type=FastNoiseLite.FRACTAL_RIDGED;ridge.fractal_octaves=3;ridge.fractal_gain=.5
	var mass:=FastNoiseLite.new();mass.seed=SEED+1;mass.frequency=1./520.;mass.fractal_octaves=3
	var hills:=FastNoiseLite.new();hills.seed=SEED+2;hills.frequency=1./120.;hills.fractal_octaves=4
	var knolls:=FastNoiseLite.new();knolls.seed=SEED+3;knolls.frequency=1./300.;knolls.fractal_octaves=2
	var top:=0.;var touched:=0
	for j in nz:
		var z:=zs[j]
		for i in nx:
			var x:=xs[i]
			var free:=smoothstep(10.,70.,prot[j*nx+i])*smoothstep(15.,190.,wet[j*nx+i])
			if free<=0.: continue
			# Cordillera: crece hacia el borde, con macizos grandes y crestas afiladas encima.
			var west:=1.-smoothstep(40.,440.,x+800.)
			var south:=1.-smoothstep(40.,420.,700.-z)
			var east:=(1.-smoothstep(40.,420.,800.-x))*(1.-smoothstep(250.,340.,z))
			var band:=maxf(west,maxf(south,east))
			var m:=.5+.5*mass.get_noise_2d(x,z)
			var r:=.5+.5*ridge.get_noise_2d(x,z)
			var range_h:=pow(band,1.5)*(20.+m*58.+r*72.)
			# Lomas de la pradera: ondulaciones largas y colinas medianas, sin tocar lo llano de las sendas.
			var rolling:=(knolls.get_noise_2d(x,z)*7.5+hills.get_noise_2d(x,z)*3.4)*(1.-band*.6)
			var add:=(range_h+rolling)*free
			var k:=(j*nx+i)*4
			out[k]=source[k]+add
			top=maxf(top,add);touched+=1
	print("VALLE_RELIEVE vértices=",touched," máx_m=",snappedf(top,.1))
	return out
