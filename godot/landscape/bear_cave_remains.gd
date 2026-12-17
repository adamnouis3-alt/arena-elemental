extends RefCounted
## Relato ambiental sin gore: rastros de expediciones, mineral húmedo y roca rota; no suma NPCs.
const Land:=preload("res://landscape/valley_data.gd")
const Plan:=preload("res://landscape/bear_cave_plan.gd")
const Bones:=preload("res://landscape/bear_cave_bones.gd")
const Approach:=preload("res://landscape/bear_cave_approach.gd")

static func decorate(root:Node3D,wall:Callable) -> Node3D:
	var group:=Node3D.new()
	group.name="EcosDeLosExploradores"
	root.add_child(group)
	var floor:=Approach.new(root.get_node_or_null("SueloNatural") as MeshInstance3D)
	var origin:=root.position
	var bone:=start()
	var leather:=start()
	var iron:=start()
	var bronze:=start()
	var chipped:=start()
	var rock:=start()
	var mineral:=start()
	var chipstone:=start()
	var calcite:=start()
	var mats:=[
		Bones.material(),mat("#302920",.91),aged_gear("#60463b",.95,0.,4.8),aged_gear("#55534e",.92,.26,2.4),
		aged_gear("#63543a",.95,.17,3.8),mat("#433c33",.99),textured_formation("#969389",.91),mat("#414f46",.90),
		mat("#514e45",.96),textured_formation("#a79d88",.88),
	]
	var glob:=SphereMesh.new()
	glob.radial_segments=9
	glob.rings=5
	var stave:=CylinderMesh.new()
	stave.radial_segments=7
	stave.rings=1
	stave.height=1.
	stave.top_radius=1.
	stave.bottom_radius=1.
	var shield:=CylinderMesh.new()
	shield.radial_segments=12
	shield.rings=1
	shield.height=1.
	shield.top_radius=1.
	shield.bottom_radius=.88
	var props:Array[Dictionary]=[
		{"x":-1.42,"s":10.86,"turn":.61,"taps":[.03,.12,.02],"fall":true,"shield":true},
		{"x":6.44,"s":15.16,"turn":-1.45,"taps":[.08,.14,.15],"fall":false,"shield":false},
		{"x":3.35,"s":20.64,"turn":2.42,"taps":[.11,.03,.13],"fall":false,"shield":true},
		{"x":11.19,"s":23.80,"turn":-.54,"taps":[.02,.08,.01],"fall":true,"shield":false},
		{"x":3.96,"s":37.86,"turn":1.11,"taps":[.06,.08,.11],"fall":false,"shield":false},
	]
	for i in props.size():
		var support:=Callable(floor,"height") if float(props[i].s)<-Plan.GATE_LOCAL.y else Callable()
		skeleton(bone,leather,iron,bronze,glob,stave,shield,origin,props[i],i,group,mats[0],support)
	for n in [
		[13.8,.17,.34],[17.8,.82,.39],[22.5,.16,.41],[26.8,.82,.35],[37.8,.17,.46],[48.5,.79,.53]
	]:
		claws(chipped,wall,float(n[0]),float(n[1]),float(n[2]))
	var rng:=RandomNumberGenerator.new()
	rng.seed=17738
	# Costras bajas y embebidas en los márgenes, en lugar de conos.
	for j in 24:
		var s:=11.+40.*rng.randf()
		var t:=rng.randf_range(.047,.094) if j%2==0 else rng.randf_range(.904,.951)
		var pin:Vector3=wall.call(s,t)
		var x:=pin.x+(.10 if t<.5 else -.10)
		var p:=on_ground(origin,Vector2(x,-s),-.065)
		var shape:=rng.randf_range(.22,.51)
		chip(rock,p,shape,rng)
		if j%4==0:
			ellipsoid(mineral,glob,p+Vector3(0.,.078,.03),Vector3(shape*.47,.081,shape*.35),Basis(Vector3.FORWARD,.11))
	# Los conos colgantes se sustituyen por coladas ancladas a la malla de techo.
	var shell:=root.get_node_or_null("MacizoKarstico") as MeshInstance3D
	var index:=ceiling_index(shell.mesh.get_faces()) if shell!=null and shell.mesh!=null else {}
	var curtains:=0
	var anchors:=0
	for p in [[17.1,.36,.91], [24.9,.61,1.09], [37.6,.38,1.31], [46.4,.64,1.42], [50.8,.51,.84]]:
		var nails:=drape(calcite,wall,index,float(p[0]),float(p[1]),float(p[2]),rng)
		if nails==0: continue
		curtains+=1
		anchors+=nails
	var flakes:=0
	for p in [[11.7,.11],[19.1,.89],[23.6,.12],[34.7,.89],[41.4,.108],[48.3,.91],[52.3,.13]]:
		var s:=float(p[0])
		var t:=float(p[1])
		for i in rng.randi_range(7,12):
			var u:=s+rng.randf_range(-1.04,1.28)
			var at:Vector3=wall.call(u,t)
			var side:=signf(.5-t)
			var q:=on_ground(origin,Vector2(at.x+side*rng.randf_range(.15,.55),-u),-.018)
			var r:=rng.randf_range(.08,.30)
			var clearance:Vector3=wall.call(u,.49)
			if absf(q.x-clearance.x)<r+1.65: continue
			chip(chipstone,q,r,rng)
			flakes+=1
	for pack in [
		[bone,"HuesosAntiguos",mats[0]],
		[leather,"PetatesYCueroSeco",mats[2]],[iron,"HierroAbandonado",mats[3]],
		[bronze,"BordesOxidados",mats[4]],[chipped,"ZarpazosEnLaCaliza",mats[5]],
		[rock,"DepositosDeCalcita",mats[6]],[mineral,"MineralHumedo",mats[7]],
		[chipstone,"EscamasDeCalizaEnLosMargenes",mats[8]],[calcite,"ColadasDeCalcita",mats[9]]
	]:
		var surf:SurfaceTool=pack[0]
		if pack[1]=="ColadasDeCalcita" and anchors==0: continue
		surf.index()
		var geo:=MeshInstance3D.new()
		geo.mesh=surf.commit()
		geo.name=pack[1]
		geo.material_override=pack[2]
		geo.set_meta("no_toon",true)
		group.add_child(geo)
	group.set_meta("remains_count",props.size())
	group.set_meta("claw_clusters",6)
	group.set_meta("fallen_flakes",flakes)
	group.set_meta("calcite_drapes",curtains)
	group.set_meta("calcite_anchors",anchors)
	diffuse_bounce(group,origin)
	dress_approach(group,floor,stave,mats[2],mats[4],mats[6])
	return group

static func dress_approach(parent:Node3D,floor:Approach,stave:CylinderMesh,wood:Material,
		binding:Material,calcite:Material) -> void:
	var group:=Node3D.new()
	group.name="AproximacionAUrkhan"
	parent.add_child(group)
	var rng:=RandomNumberGenerator.new()
	rng.seed=61937
	var damp:=start()
	var crust:=start()
	var edges:=start()
	# Filtraciones en dos pies de pared, a distinta profundidad, con residuo seco entre gotas.
	for spec:Vector4 in [Vector4(2.65,-.83,.30,.86),Vector4(5.45,.79,.38,1.17),Vector4(7.48,.87,.22,.68)]:
		for j in 5:
			var at:=edge_point(spec.x+rng.randf_range(-spec.w,spec.w),spec.y+rng.randf_range(-.06,.08))
			var size:=spec.z*rng.randf_range(.36,1.)
			grounded_chip(crust if j==2 else damp,floor,at,size,rng.randf_range(.88,1.65),.32,rng)
	# Dos derrubios bajos y desfasados dejan abierta la garganta y su línea de visión.
	var gate:=-Plan.GATE_LOCAL.y
	for spec:Vector4 in [Vector4(gate-2.92,-.83,.54,1.23),Vector4(gate-1.19,.86,.48,.72)]:
		for j in 7:
			var at:=edge_point(spec.x+rng.randf_range(-spec.w,spec.w),spec.y+rng.randf_range(-.11,.07))
			var size:=spec.z*(1. if j==0 else rng.randf_range(.19,.64))
			grounded_chip(edges,floor,at,size,rng.randf_range(1.12,1.58),rng.randf_range(.43,.78),rng)
	var wet:=textured_formation("#5e635d",.39)
	wet.metallic_specular=.36
	var limestone:=textured_formation("#7f7c70",.94)
	add_approach_mesh(group,damp,"CostrasHumedas",wet)
	add_approach_mesh(group,crust,"DepositoDeFiltracion",calcite)
	add_approach_mesh(group,edges,"LajasDelUmbral",limestone)
	# Una antorcha apagada, partida y desplazada del explorador del recodo.
	var splinters:=start()
	var straps:=start()
	var base:=edge_point(16.42,.78)
	var points:=PackedVector3Array()
	for offset:Vector2 in [Vector2(.13,-.04),Vector2(-.15,.12),Vector2(-.23,.17),Vector2(-.48,.31)]:
		var p:=base+offset
		var y:=floor.height(p)
		if not is_finite(y): break
		points.append(Vector3(p.x,y+.016,p.y))
	if points.size()==4:
		rod(splinters,stave,points[0],points[1],.028)
		rod(splinters,stave,points[2],points[3],.018)
		rod(straps,stave,points[0],points[0].lerp(points[1],.24),.036)
		rod(straps,stave,points[0].lerp(points[1],.37),points[0].lerp(points[1],.47),.031)
		add_approach_mesh(group,splinters,"AstaPartida",wood)
		add_approach_mesh(group,straps,"FlejesDeLaAntorcha",binding)
	floor.tracks(group)
	var spill:=Vector2(-.64,-2.28)
	var bed:=floor.height(spill)
	if is_finite(bed):
		var light:=OmniLight3D.new()
		light.name="ReboteDeLaBoca"
		light.position=Vector3(spill.x,bed+1.42,spill.y)
		light.light_color=Color(.77,.87,.92)
		light.light_energy=.51
		light.omni_range=5.40
		light.omni_attenuation=1.30
		light.light_specular=.43
		light.light_volumetric_fog_energy=0.
		light.shadow_enabled=false
		group.add_child(light)

static func edge_point(s:float,across:float) -> Vector2:
	return Vector2(Plan.section(s,1)+Plan.section(s,2)*across,-s)

static func add_approach_mesh(group:Node3D,st:SurfaceTool,label:String,look:Material) -> void:
	var mesh:=st.commit()
	if mesh==null or mesh.get_surface_count()==0: return
	var part:=MeshInstance3D.new()
	part.name=label
	part.mesh=mesh
	part.material_override=look
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.set_meta("no_toon",true)
	group.add_child(part)

static func grounded_chip(st:SurfaceTool,floor:Approach,p:Vector2,r:float,length:float,
		rise:float,rng:RandomNumberGenerator) -> void:
	var rim:=PackedVector3Array()
	var cap:=PackedVector3Array()
	var twist:=rng.randf_range(-.46,.36)
	var angle:=rng.randf()*TAU
	var lean:=Vector2(rng.randf_range(-.18,.16),rng.randf_range(-.24,.28))*r
	var crown:=r*rise
	for i in 7:
		var a:=angle+float(i)*TAU/7.
		var radial:=Vector2(cos(a)*rng.randf_range(.64,1.14),sin(a)*length*rng.randf_range(.74,1.13)).rotated(twist)*r
		var out:=p+radial
		var top:=p+lean+radial*rng.randf_range(.50,.81)
		var out_y:=floor.height(out)
		var top_y:=floor.height(top)
		var depth:=-out.y
		if not is_finite(out_y) or not is_finite(top_y) or depth>=-Plan.GATE_LOCAL.y: return
		if absf(out.x-Plan.section(depth,1))<maxf(1.42,Plan.section(depth,2)*.52): return
		rim.append(Vector3(out.x,out_y-.026,out.y))
		cap.append(Vector3(top.x,top_y+crown*rng.randf_range(.30,.86),top.y))
	var center:=p+lean
	var bed:=floor.height(center)
	if not is_finite(bed): return
	# Hunda también el canto largo cuando atraviese un quiebro de la malla del suelo.
	for i in rim.size():
		var j:=(i+1)%rim.size()
		for t:float in [.25,.5,.75]:
			var q:=rim[i].lerp(rim[j],t)
			var support:=floor.height(Vector2(q.x,q.z))
			if not is_finite(support): return
			var gap:=maxf(0.,q.y-support+.008)
			rim[i].y-=gap
			rim[j].y-=gap
	var peak:=Vector3(center.x,bed+crown,center.y)
	for i in rim.size():
		var j:=(i+1)%rim.size()
		put_tri(st,rim[i],rim[j],cap[i])
		put_tri(st,cap[i],rim[j],cap[j])
		put_tri(st,cap[i],cap[j],peak)

static func start() -> SurfaceTool:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func mat(hex:String,rough:float,metal:float=0.) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color(hex)
	m.roughness=rough
	m.metallic=metal
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

static func textured_formation(tint:String,roughness:float) -> StandardMaterial3D:
	var finish:=mat(tint,roughness)
	finish.albedo_texture=preload("res://landscape/assets/cliff.jpg")
	finish.uv1_triplanar=true
	finish.uv1_scale=Vector3.ONE*1.95
	finish.metallic_specular=.18
	return finish

static func aged_gear(tint:String,roughness:float,metal:float,repeat:float) -> StandardMaterial3D:
	var finish:=textured_formation(tint,roughness)
	finish.uv1_scale=Vector3.ONE*repeat
	finish.metallic=metal
	finish.metallic_specular=.13
	return finish

static func on_ground(origin:Vector3,xz:Vector2,h:float=0.) -> Vector3:
	return Vector3(xz.x,Land.ground(Plan.SITE.x+xz.x,Plan.SITE.y+xz.y)-origin.y+h,xz.y)

static func skeleton(bone:SurfaceTool,leather:SurfaceTool,iron:SurfaceTool,bronze:SurfaceTool,
		glob:SphereMesh,stave:CylinderMesh,disc:CylinderMesh,origin:Vector3,e:Dictionary,n:int,group:Node3D,
		finish:Material,support:Callable) -> void:
	var at:=Vector2(float(e.x),-float(e.s))
	var rot:=float(e.turn)
	var cross:=Vector2(cos(rot),-sin(rot))
	var ahead:=Vector2(sin(rot),cos(rot))
	var turn:=Basis(Vector3.UP,rot)
	var fallen:=bool(e.fall)
	var height:=func(x:float,z:float,h:float=0.) -> Vector3:
		var p:=at+cross*x+ahead*z
		if support.is_valid():
			var y:float=support.call(p)
			if is_finite(y): return Vector3(p.x,y+h,p.y)
		return on_ground(origin,p,h)
	var slant:Vector3=Vector3(float(e.taps[0]),float(e.taps[1]),float(e.taps[2]))
	var eye_dir:=Vector3(ahead.x,0.,ahead.y)
	var across:=Vector3(cross.x,0.,cross.y)
	var head_at:=.60 if fallen else .39
	var tilt:=.49 if fallen else -.13
	var roll:=[-.74,.16,1.10,-1.06,.24]
	var head:Vector3=height.call(-.055 if fallen else .03,head_at,.063 if fallen else .465)
	if n!=2:
		var skull_basis:=turn*Basis(Vector3.RIGHT,tilt)*Basis(Vector3.BACK,float(roll[n]))
		Bones.skull(bone,group,finish,head,skull_basis.scaled_local(Vector3.ONE*(1.12-.035*n)),n)
	var hips:Vector3=height.call(.037,-.59,.094)
	for side in [-1.,1.]:
		var pelvis:=PackedVector3Array()
		var thick:=PackedVector2Array()
		for i in 11:
			var a:=float(i)*TAU/10.
			pelvis.append(hips+across*side*(.080+.068*cos(a))+eye_dir*.111*sin(a)+Vector3.UP*(.023+.022*cos(a)))
			thick.append(Vector2(.025+.011*cos(a+side),.016+.009*sin(a+side)))
		Bones.tube(bone,pelvis,thick,8,n+side)
	var spine:=PackedVector3Array()
	for i in 8:
		var t:=float(i)/7.
		var q:Vector3=height.call(.038*sin(t*4.),lerpf(-.53,.39,t),.105+(.26*t if not fallen else .04*sin(t*PI)))
		spine.append(q)
		# Keep this batch entirely procedural: appending indexed primitive meshes omits direct vertices at commit.
		var profile:=PackedVector3Array([q-eye_dir*.043,q-eye_dir*.028,q+eye_dir*.024,q+eye_dir*.043])
		Bones.tube(bone,profile,PackedVector2Array([Vector2(.029,.028),Vector2(.044,.032),Vector2(.037,.035),Vector2(.028,.026)]),9,i+n)
		Bones.shaft(bone,q+Vector3.UP*.009,q-Vector3.UP*.040,.014,i+n*.5)
	for i in range(1,8):
		var rib_t:=float(i)/8.
		var p:=spine[i]
		var w:=.102+.087*sin(rib_t*PI)
		for j in [-1.,1.]:
			if (n*5+i*7+int(j+1.))%13<3: continue
			var snapped:=(n*17+i*3+int(j+1.))%11<3
			Bones.rib(bone,p,across,eye_dir,w,(.076 if fallen else .115)*sin(rib_t*PI),j,i+n*.9,snapped)
	if n%2==0:
		for i in 4:
			var shaft_a:Vector3=height.call(.33+float(i)*.07,-.32+sin(i*7.9)*.26,.012)
			var shaft_b:Vector3=height.call(.39+float(i)*.09,-.27+sin(i*7.9)*.18,.029)
			Bones.shaft(bone,shaft_a,shaft_b,.012+float(i)*.001,i+n,true)
	for j in [-1.,1.]:
		var shoulder:Vector3=spine[6]+across*j*.163
		var elbow:Vector3=height.call(j*.35+slant.x,.01+slant.y*.24,.071)
		var hand:Vector3=height.call(j*.40+slant.x,-.20+slant.y*(1.9 if j<0. else -.51),.052)
		Bones.shaft(bone,shoulder,elbow,.026,n+j,n==2 and j<0.)
		Bones.shaft(bone,elbow,hand,.020,n+j*2.)
		Bones.shaft(bone,elbow+across*.023,hand+across*.010,.012,n-j)
		var knee:Vector3=height.call(j*.17+slant.z,-.94,.075)
		var ankle:Vector3=height.call(j*(.24+slant.x),-1.34,.052)
		Bones.shaft(bone,hips+across*j*.11,knee,.033,n+j*3.)
		Bones.shaft(bone,knee,ankle,.026,n+j*4.,n==3 and j>0.)
		if n!=2:
			for toe in 4:
				var spread:=(float(toe)-1.5)*.021
				var toe_end:Vector3=height.call(j*(.24+slant.x)+spread,-1.12-.013*toe,.022)
				Bones.shaft(bone,ankle+across*spread*.38,toe_end,.009,toe+n)
	var satchel:Vector3=height.call(-.42,-.50,.066)
	ellipsoid(leather,glob,satchel,Vector3(.39,.17,.28),turn*Basis(Vector3.UP,-.27))
	ellipsoid(bronze,glob,satchel+Vector3.UP*.086,Vector3(.088,.037,.06),turn)
	if bool(e.shield):
		var left:Vector3=height.call(.62,-.13,.102)
		var face:=turn*Basis(Vector3.RIGHT,.32+slant.x)
		ellipsoid(bronze,disc,left,Vector3(.280,.057,.280),face)
		ellipsoid(leather,disc,left+face.y*.047,Vector3(.251,.039,.251),face)
		ellipsoid(iron,glob,left+face.y*.075,Vector3(.119,.067,.119),face)
		for i in 6:
			var m:=Vector2.from_angle(float(i)*TAU/6.)*.233
			ellipsoid(iron,glob,left+face*Vector3(m.x,.075,m.y),Vector3.ONE*.030,face)
	else:
		var first:Vector3=height.call(.52,.37,.069)
		var end:Vector3=height.call(.28,-.38,.074)
		rod(leather,stave,first,first.lerp(end,.23),.033)
		var edge:=Basis.looking_at((end-first).normalized(),Vector3.UP)
		ellipsoid(iron,glob,first.lerp(end,.61),Vector3(.085,.021,.62),edge)
		var guard:=across*.102
		rod(bronze,stave,first.lerp(end,.26)-guard,first.lerp(end,.26)+guard,.023)

static func ellipsoid(st:SurfaceTool,mesh:PrimitiveMesh,at:Vector3,scale:Vector3,basis:Basis) -> void:
	st.append_from(mesh,0,Transform3D(basis.scaled_local(scale),at))

static func rod(st:SurfaceTool,mesh:CylinderMesh,a:Vector3,b:Vector3,w:float) -> void:
	var y:=(b-a).normalized()
	var x:=y.cross(Vector3.RIGHT if absf(y.dot(Vector3.RIGHT))<.91 else Vector3.FORWARD).normalized()
	var z:=x.cross(y)
	ellipsoid(st,mesh,a.lerp(b,.5),Vector3(w,a.distance_to(b),w),Basis(x,y,z))

static func claws(st:SurfaceTool,wall:Callable,s:float,t:float,width:float) -> void:
	var side:=1. if t<.5 else -1.
	for j in 4:
		var depth:=s+float(j)*width*.59
		var arch:=t+float(j)*.007*side
		var previous:Vector3=wall.call(depth,arch)
		previous.x+=side*.062
		for i in range(1,9):
			var f:=float(i)/8.
			var p:Vector3=wall.call(depth+f*width*.15,arch+side*f*(.105-.004*j)+sin(f*3.2)*.012)
			p.x+=side*(.064+.019*sin(f*PI))
			var w:=width*(.026+.045*sin(f*PI))
			var shift:=Vector3(side*.006,0.,w)
			put_tri(st,previous-shift,previous+shift,p+shift)
			put_tri(st,previous-shift,p+shift,p-shift)
			previous=p

static func ceiling_index(faces:PackedVector3Array) -> Dictionary:
	var spans:Dictionary={}
	for i in range(0,faces.size(),3):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		var n:=(c-a).cross(b-a).normalized()
		if n.y>-.21: continue
		var first:=floori(minf(a.z,minf(b.z,c.z))*.5)
		var last:=floori(maxf(a.z,maxf(b.z,c.z))*.5)
		for j in range(first,last+1):
			if not spans.has(j): spans[j]=PackedVector3Array()
			var row:PackedVector3Array=spans[j]
			row.append(a)
			row.append(b)
			row.append(c)
			spans[j]=row
	return spans

static func roof_at(index:Dictionary,p:Vector3) -> Vector3:
	var row:PackedVector3Array=index.get(floori(p.z*.5),PackedVector3Array())
	var best:=Vector3.INF
	var error:=.52
	for i in range(0,row.size(),3):
		var hit:Variant=Geometry3D.segment_intersects_triangle(p+Vector3.DOWN*.64,p+Vector3.UP*.62,row[i],row[i+1],row[i+2])
		if hit==null: continue
		var q:Vector3=hit
		var mismatch:=absf(q.y-p.y)
		if mismatch>=error: continue
		error=mismatch
		best=q
	return best

static func drape(st:SurfaceTool,wall:Callable,index:Dictionary,s:float,t:float,width:float,rng:RandomNumberGenerator) -> int:
	# Los dos labios entran 12,8 cm en la roca. Se omite la colada si algún anclaje no toca la bóveda.
	var rows:Array[PackedVector3Array]=[]
	for i in 12:
		var f:=float(i)/11.
		var at:Vector3=wall.call(s+width*(f-.5),t+(f-.5)*.043)
		var floor:=Land.ground(Plan.SITE.x+at.x,Plan.SITE.y+at.z)-Land.ground(Plan.SITE.x,Plan.SITE.y)
		var left:=roof_at(index,at+Vector3.LEFT*(.046+.044*sin(f*PI)))
		var right:=roof_at(index,at+Vector3.RIGHT*(.064+.052*sin(f*PI)))
		if not left.is_finite() or not right.is_finite() or minf(left.y,right.y)-floor<2.58: return 0
		var neck:=left.lerp(right,.52)
		var drip:=.042+.23*pow(maxf(0.,sin(f*PI)),.71)+.106*sin(f*22.)*sin(f*PI)
		var drop:=neck-Vector3.UP*maxf(.04,drip)
		drop.x+=.052*cos(f*8.83)+rng.randf_range(-.017,.017)
		rows.append(PackedVector3Array([left+Vector3.UP*.128,left.lerp(drop,.63),drop,right.lerp(drop,.57),right+Vector3.UP*.128]))
	for i in range(rows.size()-1):
		for j in 4:
			put_tri(st,rows[i][j],rows[i+1][j],rows[i+1][j+1])
			put_tri(st,rows[i][j],rows[i+1][j+1],rows[i][j+1])
	for i in [0,rows.size()-1]:
		var row:=rows[i]
		put_tri(st,row[0],row[1],row[2])
		put_tri(st,row[0],row[2],row[4])
		put_tri(st,row[4],row[2],row[3])
	return rows.size()*2

static func chip(st:SurfaceTool,base:Vector3,r:float,rng:RandomNumberGenerator) -> void:
	var rim:=PackedVector3Array()
	var crest:=PackedVector3Array()
	var slant:=Vector3(rng.randf_range(-.2,.2),rng.randf_range(.13,.5),rng.randf_range(-.2,.2))*r
	var a:=rng.randf()*TAU
	for i in 7:
		var theta:=a+float(i)*TAU/7.
		var v:=Vector3(cos(theta)*rng.randf_range(.63,1.16),0.,sin(theta)*rng.randf_range(.57,1.02))
		v*=r
		rim.append(base+v)
		crest.append(base+slant+v*rng.randf_range(.61,.86))
	for i in 7:
		var n:=(i+1)%7
		put_tri(st,rim[i],rim[n],crest[i])
		put_tri(st,crest[i],rim[n],crest[n])
		put_tri(st,crest[i],crest[n],base+slant+Vector3.UP*r*.05)

static func put_tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3) -> void:
	var n:=(c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		st.set_normal(n)
		st.set_uv(Vector2(p.x,p.z))
		st.add_vertex(p)

static func diffuse_bounce(group:Node3D,origin:Vector3) -> void:
	# La cámara debe seguir leyéndose a la altura de los ojos, sin focos de teatro ni luz frontal plana.
	for spec in [
		[2.4,-12.1,2.7,Vector3(.69,.82,.86),7.20,.69],
		[6.1,-15.8,1.14,Vector3(.88,.73,.60),4.35,.38],
		[8.75,-19.7,1.12,Vector3(.56,.67,.67),5.0,.33],
		[9.35,-31.0,3.55,Vector3(.62,.73,.81),6.7,.48],
		[5.6,-40.7,2.5,Vector3(.51,.68,.85),10.9,.77],
		[14.9,-48.9,3.5,Vector3(.86,.74,.56),9.2,.61]
	]:
		var light:=OmniLight3D.new()
		light.position=on_ground(origin,Vector2(spec[0],spec[1]),spec[2])
		var col:Vector3=spec[3]
		light.light_color=Color(col.x,col.y,col.z)
		light.omni_range=float(spec[4])
		light.light_energy=float(spec[5])
		light.light_specular=.28
		light.light_volumetric_fog_energy=.19
		light.shadow_enabled=false
		group.add_child(light)
