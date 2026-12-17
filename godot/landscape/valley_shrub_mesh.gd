extends RefCounted
## Cada mata es madera afilada, ramillas secundarias y hojas plegadas en volumen.
## No hay esferas de relleno, planos cruzados ni atlas de impostores.
const BARK := Color("#645541")
const DEEP := [Color("#5e6143"),Color("#425433"),Color("#3a5239")]
const NEW := [Color("#8b9162"),Color("#667849"),Color("#6f844a")]

static func build(habit:int, seed_id:int, detailed:bool)->ArrayMesh:
	if habit==1: return _woodland(seed_id,detailed)
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id
	var m:=SurfaceTool.new()
	m.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stems:=[9,7,10][habit] as int
	var tall:=[.58,.88,1.05][habit] as float
	var broad:=[.72,.79,.64][habit] as float
	var twist:=rng.randf_range(-PI,PI)
	for s in stems:
		var az:=twist+float(s)*2.39996+rng.randf_range(-.29,.29)
		var heading:=Vector3(cos(az),0.,sin(az))
		var hidden:=rng.randf_range(.33,1.)
		var root:=heading*rng.randf_range(.022,.11)+Vector3.DOWN*.06
		var knee:=heading*broad*hidden*.38+Vector3.UP*tall*rng.randf_range(.19,.42)
		var tip:=heading*broad*hidden*rng.randf_range(.84,1.20)+Vector3.UP*tall*rng.randf_range(.54,1.14)*(1.14-hidden*.22)
		if habit==2: knee.y*=.71
		var bark:=BARK.darkened(rng.randf_range(0.,.20))
		if detailed:
			_branch(m,root,knee,.026 if habit==2 else .021,.012,bark,5)
			_branch(m,knee,tip,.012,.002,bark.lightened(.11),5)
		else:
			_branch(m,root,tip,.017,.002,bark,3)
		var n:=4
		for j in n:
			var t:=lerpf(.18,.95,float(j)/float(n-1))
			var attach:=knee.lerp(tip,t)
			var sideways:=heading.cross(Vector3.UP)*(1. if j%2==0 else -1.)
			var growth:=(sideways*.66+heading*.55+Vector3.UP*(.62 if habit==1 else .27)).normalized()
			var end:=attach+growth*rng.randf_range(.10,.24)*lerpf(1.05,.68,t)
			if detailed: _branch(m,attach,end,.006,.001,bark,4)
			var leaf_count:=5
			for i in leaf_count:
				var pos:=attach.lerp(end,(float(i)+1.)/float(leaf_count))
				var axis:=(growth*.65+sideways.cross(Vector3.UP)*(-1. if i%2==0 else 1.)*.58+Vector3.UP*rng.randf_range(-.19,.47)).normalized()
				var len:=rng.randf_range(.051,.101)*([.94,1.28,1.10][habit] as float)*(1.32 if not detailed else 1.)
				var wide:=len*([.21,.35,.47][habit] as float)
				var tint:Color=DEEP[habit].lerp(NEW[habit],rng.randf_range(.12,.77)*lerpf(.72,1.16,t))
				if detailed or (j+i)%2==0: _leaf(m,pos,axis,len,wide,tint,detailed,habit)
		if habit==0 and s%3==0:
			# Solo unas pocas puntas secas/florales cambian la silueta y rompen el verde.
			var flower:=tip+Vector3.UP*rng.randf_range(.06,.13)
			_branch(m,tip,flower,.004,.001,Color("#817152"),3)
			for k in (3 if detailed else 2):
				var az_b:=float(k)*2.39+az
				_leaf(m,flower-Vector3.UP*float(k)*.014,Vector3(cos(az_b),.5,sin(az_b)).normalized(),.044,.015,Color("#817383"),false,0)
	m.generate_normals()
	return m.commit()

# El lentisco de pinar abunda primero a ras de suelo: ramas arqueadas y
# coronas lobuladas, con follaje también en el centro y bajo las puntas.
static func _woodland(seed_id:int,detailed:bool)->ArrayMesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id
	var m:=SurfaceTool.new()
	m.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rotation:=rng.randf_range(-PI,PI)
	for s in 11:
		var az:=rotation+2.39996*float(s)+rng.randf_range(-.24,.24)
		var heading:=Vector3(cos(az),0.,sin(az))
		var tangent:=heading.cross(Vector3.UP)
		var tier:=s%3
		var reach:=[.58,.44,.28][tier] as float
		var height:=[.29,.50,.66][tier] as float
		reach*=rng.randf_range(.85,1.08)
		height*=rng.randf_range(.83,1.12)
		var start:=heading*rng.randf_range(.055,.218)+Vector3.DOWN*.062
		var fork:=heading*reach*.51+Vector3.UP*height*.42+tangent*rng.randf_range(-.051,.051)
		var end:=heading*reach+Vector3.UP*height+tangent*rng.randf_range(-.081,.081)
		if detailed:
			_branch(m,start,fork,.019,.009,BARK.darkened(.13),4)
			_branch(m,fork,end,.009,.001,BARK.darkened(.07),4)
		elif s%2==0:
			_branch(m,start,end,.013,.002,BARK.darkened(.09),3)
		for j in 5:
			var t:=lerpf(.18,1.,float(j)/4.)
			var attach:=fork.lerp(end,t)
			var side:=1. if j%2==0 else -1.
			var axis:=(heading*lerpf(.44,.94,t)+tangent*side*lerpf(.92,.34,t)+Vector3.UP*(.40-.26*t)).normalized()
			var twig:=rng.randf_range(.14,.226)*lerpf(1.,.72,t)
			var tip:=attach+axis*twig
			if detailed and j%2==0: _branch(m,attach,tip,.004,.001,BARK.lightened(.09),3)
			for k in 6:
				# Pares de foliolos opuestos. Alternar ángulo y brillo mantiene los
				# claros pequeños y evita una forma esférica o un abanico plano.
				var f:float=(float(k/2)+.55)/2.8
				var inline_sign:=1. if k%2==0 else -1.
				var placement:=attach.lerp(tip,f)
				var lateral:=axis.cross(Vector3.UP).normalized()
				var d:=(axis*.51+lateral*inline_sign*rng.randf_range(.52,.90)+Vector3.UP*rng.randf_range(-.52,.40)).normalized()
				var len:=rng.randf_range(.115,.183)*lerpf(1.05,.88,f)
				var width:=len*rng.randf_range(.30,.39)
				var shade:=clampf(rng.randf_range(.01,.66)+t*.13+float(tier)*.056,0.,.9)
				var tint:=Color("#263b27").lerp(Color("#596d38"),shade)
				if detailed:
					_woodland_leaf(m,placement,d,len,width,tint,true)
				elif (j+k+s)%3==0:
					_woodland_leaf(m,placement,d,len*1.22,width*1.34,tint,false)
	m.generate_normals()
	return m.commit()

static func _woodland_leaf(m:SurfaceTool,a:Vector3,d:Vector3,span:float,half:float,tint:Color,detail:bool)->void:
	var right:=d.cross(Vector3.UP).normalized()
	var normal:=right.cross(d)
	var center:=a+d*span*.44
	var ridge:=center+normal*half*.31
	var l:=center+right*half
	var r:=center-right*half
	var top:=a+d*span-normal*half*.11
	if detail:
		_tri(m,l,ridge,top,tint.lightened(.045))
		_tri(m,r,top,ridge,tint.darkened(.11))
		_tri(m,a,ridge,l,tint.darkened(.035))
		_tri(m,a,r,ridge,tint.darkened(.12))
	else:
		_tri(m,a,l,top,tint)
		_tri(m,a,top,r,tint.darkened(.09))

static func _pt(m:SurfaceTool,v:Vector3,c:Color)->void:
	m.set_color(c)
	m.add_vertex(v)

static func _tri(m:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,tint:Color)->void:
	_pt(m,a,tint)
	_pt(m,b,tint)
	_pt(m,c,tint)

static func _branch(m:SurfaceTool,a:Vector3,b:Vector3,r0:float,r1:float,tint:Color,sides:int)->void:
	var axis:=(b-a).normalized()
	var right:=axis.cross(Vector3.RIGHT if absf(axis.x)<.8 else Vector3.FORWARD).normalized()
	var depth:=axis.cross(right)
	for i in sides:
		var p0:=Vector2.from_angle(float(i)*TAU/float(sides))
		var p1:=Vector2.from_angle(float(i+1)*TAU/float(sides))
		var v0:=right*p0.x+depth*p0.y
		var v1:=right*p1.x+depth*p1.y
		var c:=tint.lightened(.095) if i%3==0 else tint.darkened(.07)
		_tri(m,a+v0*r0,b+v0*r1,a+v1*r0,c)
		_tri(m,a+v1*r0,b+v0*r1,b+v1*r1,c)

static func _leaf(m:SurfaceTool,a:Vector3,d:Vector3,span:float,half:float,tint:Color,detail:bool,habit:int)->void:
	var right:=d.cross(Vector3.UP).normalized()
	var normal:=right.cross(d)
	var center:=a+d*span*(.52 if habit==2 else .43)
	var ridge:=center+normal*half*.31
	var top:=a+d*span+normal*half*(.25 if habit==1 else -.22)
	var l:=center+right*half
	var r:=center-right*half
	if detail:
		_tri(m,a,ridge,l,tint)
		_tri(m,l,ridge,top,tint.lightened(.07))
		_tri(m,a,r,ridge,tint.darkened(.13))
		_tri(m,r,top,ridge,tint.darkened(.05))
	else:
		_tri(m,a,ridge,l,tint)
		_tri(m,l,r,top,tint)
