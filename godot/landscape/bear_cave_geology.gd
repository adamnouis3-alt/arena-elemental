extends RefCounted
## Modelado geológico a partir de la propia pared de la cueva; no son rocas aisladas ni una nueva zona jugable.
const Land:=preload("res://landscape/valley_data.gd")
const Plan:=preload("res://landscape/bear_cave_plan.gd")
const Skylight:=preload("res://landscape/bear_cave_skylight.gd")

# Profundidad, lado, longitud, arco bajo/alto y proyección máxima. Dejamos el paso central libre.
const FACETS: Array=[
	[11.7,-1.,2.7,.105,.313,.44],[14.5,1.,2.8,.135,.335,.47],
	[16.8,-1.,3.7,.096,.337,.62],[20.7,1.,3.3,.142,.355,.61],
	[22.8,-1.,2.8,.117,.319,.55],[25.15,1.,2.9,.127,.326,.56],
	[35.3,-1.,3.4,.102,.370,.72],[38.7,1.,4.7,.139,.387,.91],
	[41.2,-1.,4.8,.135,.396,.82],[45.5,1.,4.9,.136,.395,1.05],
	[48.35,-1.,4.5,.117,.359,.87],[51.8,1.,3.0,.141,.373,.65],
]
const LEDGES: Array=[
	[13.3,-1.,3.0,.231,.354,.59],[17.5,1.,2.5,.199,.307,.48],
	[21.25,-1.,3.8,.238,.376,.66],[24.35,1.,2.9,.212,.384,.58],
	[36.5,-1.,3.9,.236,.387,.83],[39.9,1.,5.3,.225,.422,1.03],
	[44.0,-1.,4.1,.237,.415,.90],[47.1,1.,5.2,.254,.421,1.11],
	[51.0,-1.,4.6,.231,.395,.87],
]
const BEDS: Array=[
	[12.7,-1.,Vector3(1.0,.77,1.3)],[15.4,-1.,Vector3(1.03,.68,1.33)],
	[18.0,1.,Vector3(.96,.64,1.21)],[22.75,1.,Vector3(.81,.71,1.29)],
	[24.7,-1.,Vector3(.86,.61,1.26)],[34.3,1.,Vector3(1.24,.92,1.57)],
	[38.5,-1.,Vector3(1.44,.91,1.57)],[42.15,1.,Vector3(1.21,.85,1.53)],
	[47.1,-1.,Vector3(1.44,.89,1.85)],[50.3,1.,Vector3(1.30,.93,1.58)],
]

# Purposefully irregular crowns and talus. The visual inward tip never reaches the central passage.
const FRAME: Array=[
	[11.85,-1.,Vector3(1.59,1.35,2.0),.21,-.19],[14.25,1.,Vector3(1.79,1.76,2.28),.32,.19],
	[16.65,-1.,Vector3(1.54,1.42,1.8),-.54,.27],[18.2,1.,Vector3(1.64,1.25,2.19),.54,-.26],
	[36.42,-1.,Vector3(3.19,3.01,2.54),.24,-.26],[40.13,1.,Vector3(3.25,2.62,3.05),.28,-.38],[39.24,-1.,Vector3(2.07,1.74,2.54),.45,-.28],[42.15,1.,Vector3(2.42,1.47,2.76),.19,.31],[49.8,1.,Vector3(2.29,1.93,2.64),-.45,.22],
]

# Tiered karstic shelves. One folded watertight vault forms both the projecting
# lip and the shaded cavity above it. Coordinates intentionally do not repeat.
const KARST_BAYS: Array=[
	[18.4,-1.,4.7,.177,.339,.40],[23.85,1.,3.8,.164,.337,.50],
	[36.9,-1.,4.9,.151,.333,.86],[40.6,1.,6.2,.194,.363,1.14],
	[44.0,-1.,6.8,.153,.391,1.28],[48.5,1.,7.1,.182,.401,1.30],
	[52.5,-1.,5.6,.147,.355,.94],[53.15,1.,3.6,.168,.337,.82],
]
# Shoulder and crown silhouettes are very high in the playable chamber; no
# displacement against the vault near ground/player height, entrance or gate.
const CROWNS: Array=[
	[15.8,.72,2.4,.15,.28],[20.6,.33,3.8,.13,.45],
	[36.5,.36,4.7,.18,.89],[39.1,.64,4.4,.15,1.26],
	[44.7,.24,5.3,.14,.95],[50.6,.74,6.1,.15,1.19],[53.2,.47,4.6,.19,1.02],
]
static func install(root:Node3D,wall:Callable) -> void:
	add_scree(root,wall)
	add_lighting(root,wall)
	print("GUARIDA_GEOLOGIA contrafuertes=",FACETS.size()," repisas=",LEDGES.size()," bloques_fotogrametría=",BEDS.size()+FRAME.size()," integrados_en_boveda=true")

## Apply the accretions to the existent watertight vault, not a second near-coplanar sheet.
## The two sets of off-axis forms never contribute to the traversable middle of an arch.
static func sculpt_relief(s:float,t:float,p:Vector3) -> Vector3:
	p+=karst_shape(s,t)
	if s<9.5 or s>54.4 or absf(t-.5)<.055: return p
	var side:=signf(t-.5)
	var v_wall:=t if side<0. else 1.-t
	if v_wall<.082 or v_wall>.427: return p
	var inset:=0.
	var dominant:=Vector3.ZERO
	for family in 2:
		var specs:=FACETS if family==0 else LEDGES
		for i in specs.size():
			var r:Array=specs[i]
			if float(r[1])!=side or absf(s-float(r[0]))>float(r[2])*.5: continue
			var a:=float(r[3])
			var b:=float(r[4])
			if v_wall<a or v_wall>b: continue
			var u:float=(s-float(r[0]))/float(r[2])+.5
			var v:=inverse_lerp(a,b,v_wall)
			var seed:=float(i)*2.399+float(family)*3.11
			var envelope:=pow(maxf(.0,sin(u*PI)),1.28)*pow(maxf(.0,sin(v*PI)),1.14)
			var folds:=.67+.27*sin(u*PI*5.7+seed+v*.54)+.13*sin(u*PI*11.3+v*.59+seed*.47)
			var lip:=exp(-pow((v-.67)/.16,2.0))*(.80+.20*sin(u*9.6+seed))
			var field:=folds*smoothstep(.22,.60,v) if family==0 else .19+.72*lip+.13*folds
			var bulge:=float(r[5])*envelope*field
			# Closest cell joins adjacent folds through smooth maximum, never duplicate faces.
			inset=maxf(inset,bulge)+minf(inset,bulge)*.13
			var dx:float=-side*bulge
			var dy:float=envelope*(.081*sin(seed+u*24.0+v*5.7)+(.22*lip-.13*folds) if family!=0 else .11*sin(seed+u*27.7+v*8.4))
			var dz:float=envelope*(.14*cos(u*18.6+v*12.5+seed))
			var displacement:=Vector3(dx,dy,dz)
			if displacement.length_squared()>dominant.length_squared(): dominant=displacement
	return p+Vector3(-side*minf(inset,1.04),dominant.y,dominant.z)

static func karst_shape(s:float,t:float) -> Vector3:
	var d:=Vector3.ZERO
	var side:=signf(t-.5)
	var v:=minf(t,1.-t)
	for i in KARST_BAYS.size():
		var bay:Array=KARST_BAYS[i]
		var radius:=float(bay[2])*.5
		if side!=float(bay[1]) or absf(s-float(bay[0]))>=radius: continue
		var longitudinal:float=(s-float(bay[0]))/radius
		var low:=float(bay[3])
		var high:=float(bay[4])
		var range_mask:=1.-smoothstep(.48,1.,absf(longitudinal))
		var signed_height:=inverse_lerp(low,high,v)
		var wrinkle:=.11*sin(longitudinal*7.7+float(i)*.83)+.044*cos(longitudinal*18.7)
		var shelf:=exp(-pow((signed_height-.42+wrinkle)/.195,2.))
		var overhang:=exp(-pow((signed_height-.87+wrinkle*.68)/.25,2.))
		var undermined:=exp(-pow((signed_height-.12+wrinkle*.42)/.26,2.))
		var contour:=range_mask*smoothstep(.096,.168,v)*(1.-smoothstep(.39,.473,v))
		var intensity:=float(bay[5])*contour
		d.x+=-side*intensity*(.90*shelf-.68*overhang-.30*undermined)
		d.y-=intensity*(.22*shelf+.17*overhang)
		d.z+=roof_joint(longitudinal,float(i))*.26*intensity*shelf
	for i in CROWNS.size():
		var crown:Array=CROWNS[i]
		var u:float=(s-float(crown[0]))/(float(crown[2])*.5)
		var v_shoulder:float=(t-float(crown[1]))/float(crown[3])
		if absf(u)>=1. or absf(v_shoulder)>=1.: continue
		var taper:float=(1.-smoothstep(.16,1.,absf(u)))*(1.-smoothstep(.18,1.,absf(v_shoulder)))
		var fold:=.76+.24*roof_joint(u+v_shoulder*.53,float(i)+.9)
		d.y-=float(crown[4])*taper*fold
		d.z+=.24*taper*sin(v_shoulder*7.5+u*.44+float(i))
	return d

static func roof_joint(a:float,seed:float) -> float:
	return .62*sin(a*7.35+seed*3.1)+.27*cos(a*14.15-seed*.87)+.11*sin(a*25.6+seed)

static func add_scree(root:Node3D,wall:Callable) -> void:
	var source:=preload("res://landscape/assets/hero-rock-baked.glb").instantiate()
	var pieces:=source.find_children("*","MeshInstance3D",true,false)
	if pieces.is_empty():
		source.free()
		return
	var m:Mesh=(pieces[0] as MeshInstance3D).mesh
	var bounds:=m.get_aabb()
	var initial:=m.surface_get_material(0) as StandardMaterial3D
	var look:=preload("res://landscape/bear_cave_rock_finish.gd").scans(initial)
	for i in BEDS.size():
		var r:Array=BEDS[i]
		var depth:=float(r[0])
		var side:=float(r[1])
		var size:Vector3=r[2]
		var at:Vector3=wall.call(depth,.039 if side<0. else .948)
		# Wedge each contact into its wall. Its inner edge stays out of the walking spine.
		var px:=at.x+side*size.x*.16
		var y:=Land.ground(Plan.SITE.x+px,Plan.SITE.y-depth)-root.position.y-size.y*.17
		var turn:=i*2.399+side*.38
		var axes:=Basis(Vector3.UP,turn).scaled_local(size/bounds.size)
		var origin:=Vector3(px,y,-depth)-axes*Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
		var body:=MeshInstance3D.new()
		body.name="BloqueFotogrametricoInterior"
		body.mesh=m
		body.material_override=look
		body.transform=Transform3D(axes,origin)
		body.set_meta("no_toon",true)
		root.add_child(body)
	for i in FRAME.size():
		var r:Array=FRAME[i]
		var side:=float(r[1])
		var size:Vector3=r[2]
		var depth:=float(r[0])
		# The whole transformed lower half is buried into the measured floor.
		# Each rock also sinks into the arch foot, so no high standalone pieces.
		var edge:Vector3=wall.call(depth,.055 if side<0. else .945)
		var orientation:=Basis.from_euler(Vector3(float(r[3]),float(i)*2.399,float(r[4])))
		var axes:=orientation.scaled_local(size/bounds.size)
		# Taller shoulder blocks stay against their respective wall; their
		# widest section extends less than a metre into the playable margin.
		var px:=edge.x-side*size.x*(.039 if size.y>2.55 else .095)
		var floor:=INF
		for delta in [-.42,0.,.42]:
			for shoulder in [-.32,0.,.32]:
				floor=minf(floor,Land.ground(Plan.SITE.x+px+size.x*float(shoulder),Plan.SITE.y-depth+size.z*float(delta))-root.position.y)
		var height:float=absf(axes.x.y)*bounds.size.x+absf(axes.y.y)*bounds.size.y+absf(axes.z.y)*bounds.size.z
		var center:=Vector3(px,floor+height*(.18 if size.y>2.55 else .13),-depth)
		var body:=MeshInstance3D.new()
		body.name="SalienteCalizoEscaneado"
		body.mesh=m
		body.material_override=look
		body.transform=Transform3D(axes,center-axes*bounds.get_center())
		body.set_meta("no_toon",true)
		root.add_child(body)
	source.free()

static func at(root:Node3D,x:float,z:float,h:float) -> Vector3:
	return Vector3(x,Land.ground(Plan.SITE.x+x,Plan.SITE.y+z)-root.position.y+h,z)

static func add_lighting(root:Node3D,wall:Callable) -> void:
	# Two directional pools break the flat ambient: the gallery gets grazing blue light,
	# and the wider chamber receives a high cool key from a crack in the vault.
	var rack:=Node3D.new()
	rack.name="RefraccionBajoLaBoveda"
	root.add_child(rack)
	var p:=Skylight.CENTER
	var seam:Vector3=wall.call(-p.y,.663)
	seam.x=p.x
	seam.z=p.y
	for s in [
		[Vector3(4.29,3.91,-17.20),Vector3(6.6,.24,-19.1),Color("#c1d9e8"),2.90,9.5,33.],
		[Vector3(13.45,7.19,-49.0),Vector3(9.72,.35,-46.25),Color("#a8cee9"),4.78,12.8,24.],
		[Vector3(3.12,2.19,-21.5),Vector3(7.10,.65,-18.95),Color("#e6bc8e"),1.12,7.7,46.],
		[Vector3(7.4,2.80,-42.25),Vector3(10.0,1.62,-46.25),Color("#dfb78c"),1.41,8.35,31.],
	]:
		var a:Vector3=s[0]
		var b:Vector3=s[1]
		var o:=at(root,a.x,a.z,a.y)
		var d:=at(root,b.x,b.z,b.y)
		var light:=SpotLight3D.new()
		light.name="LuzRasanteDeLaRoca"
		light.position=o
		light.basis=Basis.looking_at(d-o)
		light.light_color=s[2]
		light.light_energy=float(s[3])
		light.spot_range=float(s[4])
		light.spot_angle=float(s[5])
		light.spot_angle_attenuation=1.09
		light.light_specular=.52
		light.light_volumetric_fog_energy=.18
		light.shadow_enabled=true
		light.shadow_bias=.145
		light.shadow_normal_bias=.86
		light.distance_fade_enabled=true
		light.distance_fade_begin=23.
		light.distance_fade_shadow=19.
		light.distance_fade_length=11.
		rack.add_child(light)
		if a.y>6.0:
			add_shaft(rack,seam+Vector3(.0,.11,.0),d,Vector2(.94,1.05))
			var bounce:=SpotLight3D.new()
			bounce.name="ReflejoFrioEnLaFisura"
			bounce.position=seam-Vector3(.19,1.11,.01)
			bounce.basis=Basis.looking_at(Vector3(.19,1.11,.01))
			bounce.light_color=Color("#b7dbf2")
			bounce.light_energy=2.1
			bounce.spot_range=3.10
			bounce.spot_angle=48.0
			bounce.light_specular=.42
			rack.add_child(bounce)

static func add_shaft(parent:Node3D,o:Vector3,d:Vector3,width:Vector2) -> void:
	var beam:=MeshInstance3D.new()
	beam.name="PolvoIluminadoSobreUrkhan"
	var box:=BoxMesh.new()
	box.size=Vector3(2.05,2.05,2.05)
	beam.mesh=box
	beam.transform=Transform3D(Basis.looking_at(d-o).scaled_local(Vector3(width.x,width.y,o.distance_to(d)*.53)),o.lerp(d,.51))
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://landscape/bear_cave_shaft.gdshader")
	mat.set_shader_parameter("tint",Color("#94bfdc"))
	mat.set_shader_parameter("intensity",.144)
	beam.material_override=mat
	beam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.set_meta("no_toon",true)
	parent.add_child(beam)
