extends RefCounted

static func _metal(tone: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tone
	m.metallic = metallic
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _model(parent: Node3D, verts: PackedVector3Array, m: Material, facet: bool = false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if facet: st.set_smooth_group(-1)
	for p in verts: st.add_vertex(p)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	parent.add_child(mi)

static func _wire(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var length := a.distance_to(b)
	if length < 0.00001: return
	var mesh := CylinderMesh.new()
	mesh.top_radius = r * 0.82
	mesh.bottom_radius = r
	mesh.height = length
	mesh.radial_segments = 8
	mesh.rings = 0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	parent.add_child(mi)
	mi.position = (a+b)*0.5
	mi.basis = Basis(Quaternion(Vector3.UP, (b-a).normalized()))

static func _line(parent: Node3D, pts: PackedVector3Array, width: float, m: Material) -> void:
	for i in range(1,pts.size()):
		_wire(parent,pts[i-1],pts[i],width,m)

static func _sphere(parent: Node3D, at: Vector3, r: float, m: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = r; mesh.height = r*2.0
	mesh.radial_segments = 10; mesh.rings = 5
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = m
	parent.add_child(mi); mi.position = at

static func _curve(p: PackedVector3Array) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in range(p.size()-1):
		var a := p[maxi(0,i-1)]; var b := p[i]; var c := p[i+1]; var d := p[mini(p.size()-1,i+2)]
		for j in 6:
			var t := float(j)/6.0
			pts.append(.5*(2.0*b+(-a+c)*t+(2.0*a-5.0*b+4.0*c-d)*t*t+(-a+3.0*b-3.0*c+d)*t*t*t))
	pts.append(p[-1])
	return pts

static func _leaf_p(a: Vector3,b: Vector3,side: Vector3,w: float,t: float,k: float,phase: float) -> Vector3:
	var h := maxf(0.0,sin(PI*t))
	var l := pow(h,.74)*(1.13-.36*t)*(1.0+.10*sin(15.0*t+phase+2.7*k))
	var cross := side*w*(k*l + .14*sin(PI*t*1.25+phase)*h)
	return a.lerp(b,t)+cross+Vector3(0,0,w*h*(.62-.38*absf(k))+.0012*t*t)

static func _leaf(parent: Node3D, a: Vector3, b: Vector3, width: float, silver: Material, highlight: Material) -> void:
	var d := (b-a).normalized()
	var n := Vector3(-d.y,d.x,0).normalized()
	var phase := a.x*92.0+a.y*41.0
	var g := PackedVector3Array()
	for i in 12:
		var t0 := float(i)/12.0; var t1 := float(i+1)/12.0
		for j in 4:
			var k0 := float(j)*.5-1.0; var k1 := k0+.5
			var p0 := _leaf_p(a,b,n,width,t0,k0,phase); var p1 := _leaf_p(a,b,n,width,t0,k1,phase)
			var p2 := _leaf_p(a,b,n,width,t1,k0,phase); var p3 := _leaf_p(a,b,n,width,t1,k1,phase)
			if p0.distance_squared_to(p1)>1.e-11: g.append_array(PackedVector3Array([p0,p1,p2]))
			if p2.distance_squared_to(p3)>1.e-11: g.append_array(PackedVector3Array([p1,p3,p2]))
	_model(parent,g,silver)
	var off := Vector3(0,0,.00025)
	var v := PackedVector3Array()
	for i in 12: v.append(_leaf_p(a,b,n,width,float(i)/12.0,0.0,phase)+off)
	_line(parent,v,.000205,highlight)
	for j in 4:
		var t := .19+float(j)*.15
		for k in [-1.0,1.0]:
			_line(parent,PackedVector3Array([
				_leaf_p(a,b,n,width,t,0.00,phase)+off,
				_leaf_p(a,b,n,width,t+.070,k*.47,phase)+off,
				_leaf_p(a,b,n,width,t+.150,k*.85,phase)+off*.60
			]),.000089,highlight)

static func _drop(parent: Node3D, c: Vector3, size: float, green: Material, gold: Material) -> void:
	var outline := PackedVector3Array(); var table := PackedVector3Array()
	var stars := PackedVector3Array(); var back := PackedVector3Array()
	const N := 12
	for i in N:
		var t := TAU*float(i)/N
		var widen := .77-.24*cos(t)
		var dy := cos(t)*1.23
		var xy := Vector3(sin(t)*widen,dy,0)*size
		outline.append(c + xy)
		back.append(c + xy*.93 - Vector3(0,0,size*.20))
		table.append(c + xy*.46 + Vector3(0,size*.045,size*.56))
		var ts := t+PI/float(N)
		var ws := .77-.24*cos(ts)
		stars.append(c+Vector3(sin(ts)*ws*.74,cos(ts)*.90,size*.001)*size+Vector3(0,0,size*.32))
	var face := PackedVector3Array()
	var table_ctr := c+Vector3(0,size*.045,size*.56)
	var basket := PackedVector3Array()
	for i in N:
		var k := (i+1)%N
		face.append_array(PackedVector3Array([outline[i],outline[k],stars[i],outline[i],stars[i],table[i],stars[i],outline[k],table[k],stars[i],table[k],table[i],table[i],table[k],table_ctr]))
		basket.append_array(PackedVector3Array([back[i],back[k],outline[k],back[i],outline[k],outline[i],back[i],c-Vector3(0,0,size*.20),back[k]]))
		_wire(parent,outline[i],outline[k],size*.067,gold)
		if size>.003 and i in [1,4,8,11]:
			var a := outline[i]*.80+table[i]*.20
			_wire(parent,outline[i]-Vector3(0,0,size*.092),a+Vector3(0,0,size*.043),size*.059,gold)
			_sphere(parent,a+Vector3(0,0,size*.073),size*.075,gold)
	_model(parent,basket,gold,true)
	_model(parent,face,green,true)

static func _scroll(parent: Node3D, c: Vector3, side: float, scale: float, gold: Material) -> void:
	var pts := PackedVector3Array()
	for i in 27:
		var t := float(i)/26.0
		var r := scale*lerpf(1.0,.20,t)
		var a := -.78+t*TAU*.87
		pts.append(c+Vector3(side*cos(a)*r,sin(a)*r,.00043*sin(PI*t)))
	_line(parent,pts,scale*.066,gold)
	_sphere(parent,pts[-1],scale*.10,gold)

static func _arm_cuff(sk: Skeleton3D, key: String, antique: Material, highlight: Material, leaf_mat: Material, jade: Material, master: Node3D) -> void:
	var bi := sk.find_bone("UpperArm."+key)
	if bi < 0: return
	var dir := sk.get_bone_global_rest(bi).basis.inverse()*Vector3(0,0,1)
	var facing := atan2(dir.x,dir.z)
	var bind := BoneAttachment3D.new()
	bind.name = "Savia_Branch_Cuff_"+key
	bind.bone_name = "UpperArm."+key
	sk.add_child(bind)
	master.visibility_changed.connect(func(): bind.visible = master.visible)
	var c := Node3D.new(); bind.add_child(c)
	var sign_x := -1.0 if key=="L" else 1.0
	for rail in 2:
		var pts := PackedVector3Array()
		for q in 48:
			var t := float(q)/47.0
			var theta := facing+(t-.5)*5.50
			var spiral := .0087*sin(theta*2.25+float(rail)*2.34)
			var x := .063*sin(theta)+.004*sign_x
			var z := .071*cos(theta)+.004
			var y := .122+float(rail)*.017+spiral
			pts.append(Vector3(x,y,z))
		_line(c,pts,.0010 if rail==0 else .00072,antique if rail==0 else highlight)
		for j in [5,13,22,32,41]:
			var q := float(j)/47.0
			var t := facing+(q-.5)*5.50
			var p := Node3D.new(); c.add_child(p)
			p.position=pts[j]
			p.basis=Basis(Vector3.UP,t)
			var sw := -1.0 if (j+rail)%2==0 else 1.0
			_leaf(p,Vector3.ZERO,Vector3(sw*.010,-.014 if rail==0 else .013,.003),.0032,leaf_mat,highlight)
			if rail==0 and j==22: _drop(p,Vector3(0,.009,.002),.0040,jade,highlight)


static func _cap_route(root: Node, which: int) -> PackedVector3Array:
	var cap := root.find_child("coronilla_raya",true,false) as MeshInstance3D
	if cap == null:
		var old := PackedVector3Array([Vector3(0,.102,.105),Vector3(.020,.112,.103),Vector3(.043,.124,.090),Vector3(.062,.134,.069),Vector3(.078,.132,.047),Vector3(.084,.123,.023)])
		for i in old.size(): old[i].x*=which
		return old
	var geom := cap.mesh.surface_get_arrays(0)
	var pts: PackedVector3Array=geom[Mesh.ARRAY_VERTEX]
	var norm: PackedVector3Array=geom[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array=geom[Mesh.ARRAY_TEX_UV]
	var start := 0 if which<0 else pts.size()/2
	var end := start+pts.size()/2
	# Trace the actual groom in the crown's UV space, then sit the circlet a
	# few millimeters above it instead of hovering over the forehead.
	var plan := [Vector2(.046,.00),Vector2(.050,.19),Vector2(.062,.37),Vector2(.087,.54),Vector2(.135,.67),Vector2(.223,.77),Vector2(.328,.84),Vector2(.435,.85),Vector2(.533,.83)]
	var out := PackedVector3Array()
	for target in plan:
		var best := start
		var distance := 4.0
		for i in range(start,end):
			var q: float = uv[i].distance_squared_to(target)
			if q<distance: best=i; distance=q
		out.append(pts[best]+norm[best]*.0045)
	return out

static func _shoulder_clasp(sk: Skeleton3D, face: Node3D, master: Node3D, key: String, antique: Material, highlight: Material, leaf_mat: Material, gem: Material) -> void:
	var bi := sk.find_bone("Clavicle."+key)
	if bi < 0: return
	var sign_x := 1.0 if key=="L" else -1.0
	var bind := BoneAttachment3D.new()
	bind.name = "Savia_Lapel_Clasp_"+key
	bind.bone_name = "Clavicle."+key
	sk.add_child(bind)
	master.visibility_changed.connect(func(): bind.visible = master.visible)
	var m := Node3D.new(); bind.add_child(m)
	var rest := sk.get_bone_global_rest(bi).affine_inverse()*sk.global_transform.affine_inverse()*face.global_transform
	m.transform = rest*Transform3D(Basis(Vector3.UP,-.22*sign_x),Vector3(sign_x*.136,-.205,.086))
	var pins := PackedVector3Array([Vector3(-sign_x*.009,-.010,-.001),Vector3.ZERO,Vector3(sign_x*.009,.011,-.002),Vector3(sign_x*.018,.016,-.006)])
	_line(m,_curve(pins),.00087,antique)
	for i in range(1,4):
		var q := pins[i-1].lerp(pins[i],.45)
		_leaf(m,q,q+Vector3(sign_x*.002,.011,.000),.0028,leaf_mat,highlight)
		_leaf(m,q,q+Vector3(sign_x*.010,-.006,.000),.0025,antique,highlight)
	_scroll(m,Vector3(-sign_x*.007,-.009,.000),sign_x,.0035,highlight)
	# Metal loop sits over the cloth tab, visibly fixing it to the clasp.
	var loop := PackedVector3Array()
	for i in range(25):
		var th := TAU*float(i)/24.0
		loop.append(Vector3(sin(th)*.009,-.007+cos(th)*.0057,.0010+.0008*sin(th)*sign_x))
	_line(m,loop,.00073,highlight)
	_drop(m,Vector3(0,-.001,.0035),.0042,gem,highlight)
	_sphere(m,pins[-1],.00133,highlight)

static func _braid_pin(jewelry: Node3D, antique: Material, highlight: Material, leaf_mat: Material, gem: Material) -> void:
	var pin := Node3D.new()
	pin.name="Savia_Braid_Comb"
	jewelry.add_child(pin)
	pin.transform=Transform3D(Basis(Vector3.UP,PI),Vector3(0,.039,-.149))
	for sg in [-1.0,1.0]:
		var stem := PackedVector3Array([Vector3.ZERO,Vector3(sg*.018,.005,-.002),Vector3(sg*.034,.017,-.008),Vector3(sg*.044,.021,-.014)])
		_line(pin,_curve(stem),.00095,antique)
		for k in range(1,4):
			var p := stem[k-1].lerp(stem[k],.50)
			var q := p+Vector3(sg*.009,.011,-.002)
			_leaf(pin,p,q,.0031,leaf_mat,highlight)
			_leaf(pin,p+Vector3(sg*.005,.001,0),p+Vector3(sg*.015,-.004,-.003),.0027,antique,highlight)
		_scroll(pin,Vector3(sg*.006,.006,.001),sg,.0036,highlight)
	_drop(pin,Vector3(0,.001,.005),.0061,gem,highlight)
	_line(pin,PackedVector3Array([Vector3(0,-.006,.002),Vector3(0,-.012,.003),Vector3(0,-.019,.003)]),.00049,highlight)
	_sphere(pin,Vector3(0,-.011,.003),.00127,antique)
	_drop(pin,Vector3(0,-.020,.005),.0033,gem,highlight)


static func colocar(raiz: Node) -> void:
	var sk := raiz.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	var hi := sk.find_bone("Head")
	var face := raiz.find_child("low",true,false) as Node3D
	if hi < 0 or face == null: return
	var attach := BoneAttachment3D.new()
	attach.name = "Argentum_Circlet_and_Earrings"
	attach.bone_name = "Head"
	sk.add_child(attach)
	var jewelry := Node3D.new()
	attach.add_child(jewelry)
	jewelry.transform = sk.get_bone_global_rest(hi).affine_inverse() * sk.global_transform.affine_inverse() * face.global_transform
	var pewter := _metal(Color("#b39668"),0.70,0.28)
	var bright := _metal(Color("#f4d8a2"),0.68,0.20)
	var sage := _metal(Color("#88a271"),0.49,0.27)
	var jade := ShaderMaterial.new()
	jade.shader = preload("res://elf_preview/aguamarina.gdshader")
	var point_center := (_cap_route(raiz,-1)[0]+_cap_route(raiz,1)[0])*.5
	for side in [-1,1]:
		var pts := _cap_route(raiz,side)
		var smoothed := _curve(pts)
		_line(jewelry,smoothed,.00105,pewter)
		for j in smoothed.size(): smoothed[j] += Vector3(0,-.0020,.00062)
		_line(jewelry,smoothed,.00036,bright)
		_scroll(jewelry,point_center+Vector3(float(side)*.008,.004,.002),float(side),.0042,bright)
		for i in range(1,pts.size()):
			var a := pts[i-1]
			var b := pts[i]
			var m := a.lerp(b,.49)
			var s := float(side)
			_leaf(jewelry,m,m+Vector3(s*.008,.012,-.003),.0036,sage,bright)
			_leaf(jewelry,m+Vector3(s*.004,.001,.001),m+Vector3(s*.014,-.006,-.001),.0030,pewter,bright)
			if i in [1,3,4]:
				_drop(jewelry,m + Vector3(0,.001,.0024),.0014,jade,bright)
		var pin := Vector3(side*.100,.012,-.0180)
		_sphere(jewelry,pin,.00165,bright)
		var chain := pin+Vector3(side*.0045,-.016,.008)
		var end := chain+Vector3(side*.0025,-.019,.005)
		_wire(jewelry,pin,chain,.00057,bright)
		for j in range(1,7):
			_sphere(jewelry,pin.lerp(chain,float(j)/7.0)+Vector3(0,0,.00038),.00054,pewter)
		_scroll(jewelry,chain+Vector3(float(side)*.0032,-.0012,.0012),float(side),.0029,bright)
		_wire(jewelry,chain,end,.0007,bright)
		_leaf(jewelry,chain,chain+Vector3(side*.009,-.010,.000),.0025,pewter,bright)
		_leaf(jewelry,chain+Vector3(0,-.007,0),chain+Vector3(-side*.007,-.021,.001),.0023,sage,bright)
		_drop(jewelry,end+Vector3(0,-.007,.002),.0057,jade,bright)
		_drop(jewelry,chain+Vector3(0,-.001,.002),.0017,jade,bright)
	var drop := Vector3(0,point_center.y-.030,maxf(.100,point_center.z+.002))
	_wire(jewelry,point_center,drop+Vector3(0,.0057,-.001),.00076,bright)
	_sphere(jewelry,point_center,.00153,bright)
	_drop(jewelry,drop,.0067,jade,bright)
	_wire(jewelry,drop+Vector3(0,-.0079,0),drop+Vector3(0,-.013,0),.00046,bright)
	_drop(jewelry,drop+Vector3(0,-.016,0),.0023,jade,bright)

	# The reference's open botanical collar: tied to the neck, not the head.
	var ni := sk.find_bone("Neck")
	if ni >= 0:
		var bind_neck := BoneAttachment3D.new()
		bind_neck.name = "Savia_Botanical_Necklace"
		bind_neck.bone_name = "Neck"
		sk.add_child(bind_neck)
		# Nest the new attachment under the same toggle group by sharing its
		# visibility, without changing either attachment's bone transforms.
		var collar := Node3D.new()
		bind_neck.add_child(collar)
		collar.transform = sk.get_bone_global_rest(ni).affine_inverse()*sk.global_transform.affine_inverse()*face.global_transform
		attach.visibility_changed.connect(func(): bind_neck.visible = attach.visible)
		for sg in [-1.0,1.0]:
			var stops := PackedVector3Array()
			for i in 28:
				var u := float(i)/27.0
				var a := lerpf(.13,2.95,u)
				var xx := float(sg)*sin(a)*.060
				var yy := -.139+.025*smoothstep(.03,.78,u)
				var zz := -.033+cos(a)*.065
				stops.append(Vector3(xx,yy,zz))
			_line(collar,stops,.00075,pewter)
			for i in [3,6,9,12]:
				var s0 := stops[i]
				var bend := Vector3(sg*.005,.016,-.007)
				_leaf(collar,s0,s0+bend,.0039,sage,bright)
				_leaf(collar,s0,s0+Vector3(sg*.010,-.007,-.009),.0032,pewter,bright)
			_scroll(collar,Vector3(sg*.014,-.135,.031),sg,.0032,bright)
		_wire(collar,Vector3(-.009,-.138,.032),Vector3(0,-.153,.038),.00068,bright)
		_wire(collar,Vector3(.009,-.138,.032),Vector3(0,-.153,.038),.00068,bright)
		_drop(collar,Vector3(0,-.158,.041),.0044,jade,bright)

	_arm_cuff(sk,"L",pewter,bright,sage,jade,attach)
	_arm_cuff(sk,"R",pewter,bright,sage,jade,attach)
	_shoulder_clasp(sk,face,attach,"L",pewter,bright,sage,jade)
	_shoulder_clasp(sk,face,attach,"R",pewter,bright,sage,jade)
	_braid_pin(jewelry,pewter,bright,sage,jade)
	print("ARGENTUM XXV: engraved leaf filigree and faceted emeralds bound to Head.")
