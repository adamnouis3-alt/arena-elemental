extends RefCounted
## Abrigo kárstico en la ladera oriental. Una sola malla geológica con garganta y cámara transitables.
## Se monta bajo el nodo de juego (en cotas del mundo), no bajo el renderizador de alturas brutas.
const Land:=preload("res://landscape/valley_data.gd")
const ROCK:=preload("res://landscape/scree_mesh.gd")
const Mountain:=preload("res://landscape/bear_mountain.gd")
const Skylight:=preload("res://landscape/bear_cave_skylight.gd")
const Plan:=preload("res://landscape/bear_cave_plan.gd")
const Remains:=preload("res://landscape/bear_cave_remains.gd")
const Geology:=preload("res://landscape/bear_cave_geology.gd")
const SITE:=Plan.SITE
const DEPTH:=Plan.DEPTH
const BOSS_SITE:=SITE+Plan.BOSS_LOCAL
const ARENA_ENTRY:=SITE+Plan.GATE_LOCAL
const PATH:=Plan.WALK
const SLICES:=141
const MOUTH:=57
const PROFILE: Array[Vector2]=[
	Vector2(-.99,-.10),Vector2(-1.07,.23),Vector2(-1.03,.47),Vector2(-.86,.68),
	Vector2(-.67,.88),Vector2(-.34,.97),Vector2(-.12,.92),Vector2(.16,1.02),
	Vector2(.39,.92),Vector2(.58,.93),Vector2(.81,.73),Vector2(.94,.49),
	Vector2(1.02,.27),Vector2(1.04,-.10),
]
static func world_point(x:float,z:float,height_above_ground:float=0.) -> Vector3:
	var gx:=SITE.x+x
	var gz:=SITE.y+z
	return Vector3(gx,Land.ground(gx,gz)+height_above_ground,gz)

static func install(parent:Node3D,w=null) -> Node3D:
	if not Land.init_grid(): return null
	var existing:=parent.get_node_or_null("CuevaDelOso")
	if existing!=null: return existing
	var root:=Node3D.new()
	root.name="CuevaDelOso"
	root.position=world_point(0.,0.)
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://landscape/bear_cave_stone.gdshader")
	preload("res://landscape/bear_cave_rock_finish.gd").bind_vault(mat)
	mat.set_shader_parameter("loam_tex",preload("res://landscape/assets/forest_ground_04_albedo.jpg"))
	mat.set_shader_parameter("site",SITE)
	var clay:=mesh_part(root,sculpt(),"MacizoKarstico",mat)
	# This is actual traversable 3D geometry. Native sliders additionally use registered finite-width wall outlines.
	clay.create_trimesh_collision()
	var body:=clay.get_child(0) as StaticBody3D
	if body!=null:
		body.name="CalizaSolida"
		body.collision_layer=1
		var shape:=body.get_child(0) as CollisionShape3D
		if shape!=null and shape.shape is ConcavePolygonShape3D: shape.shape.backface_collision=true
	mesh_part(root,floor_mesh(),"SueloNatural",mat).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preload("res://landscape/bear_cave_floor_finish.gd").install(root)
	finish_details(root,mat)
	Geology.install(root,inside)
	restore_mountain_cover(parent,root)
	Remains.decorate(root,inside)
	parent.add_child(root)
	if w!=null: register_solidity(w)
	root.set_meta("entrance",world_point(.05,.70))
	root.set_meta("skylight_xz",SITE+Skylight.CENTER)
	root.set_meta("chamber",world_point(Plan.ARENA_CENTER_LOCAL.x,Plan.ARENA_CENTER_LOCAL.y))
	root.set_meta("boss_spawn",world_point(Plan.BOSS_LOCAL.x,Plan.BOSS_LOCAL.y))
	root.set_meta("arena_threshold",world_point(Plan.GATE_LOCAL.x,Plan.GATE_LOCAL.y))
	root.set_meta("arena_gate_width",Plan.ARENA_WIDTH)
	root.set_meta("arena_safe_exit",world_point(Plan.SAFE_EXIT_LOCAL.x,Plan.SAFE_EXIT_LOCAL.y))
	root.set_meta("arena_center",world_point(Plan.ARENA_CENTER_LOCAL.x,Plan.ARENA_CENTER_LOCAL.y))
	root.set_meta("arena_bounds",Plan.ARENA_BOUNDS)
	print("CUEVA_OSO_READY ",{"site":SITE,"faces":clay.mesh.get_faces().size()/3,"depth":DEPTH})
	return root

static func restore_mountain_cover(host:Node3D,root:Node3D) -> void:
	var render:Node3D=host.get("valley_renderer")
	if render==null: return
	var landscape:Material
	for node in render.get_children():
		if node is MeshInstance3D and node.material_override is ShaderMaterial and node.material_override.shader.resource_path=="res://landscape/terrain.gdshader":
			landscape=node.material_override
			break
	if landscape==null: return
	var cover:=Mountain.restore_skin(Land.samples,Land.WATER_LEVEL,root.position.y)
	if cover!=null and cover.get_surface_count()>0:
		var tile:=mesh_part(root,cover,"LaderaExteriorIntegra",landscape)
		tile.create_trimesh_collision()
		var body:=tile.get_child(0) as StaticBody3D
		if body!=null:
			body.name="LaderaSolidaConTragaluz"
			body.collision_layer=1

## Native camera uses point probes instead of physics rays. Only the local rock mass is tested.
static func camera_blocked(x:float,y:float,z:float) -> bool:
	var relative_x:=x-SITE.x
	if Skylight.contains(Vector2(relative_x,z-SITE.y),.16): return false
	var s:=SITE.y-z
	if absf(relative_x-5.)>25. or s<-.74 or s>Plan.COVER_DEPTH: return false
	var depth:=maxf(0.,s)
	var width:=Plan.cover_width(depth)
	var center:=section(depth,1)
	var q:=(relative_x-center)/width
	if q< -1.11 or q>.96: return false
	var h:=y-Land.ground(x,z)
	var t:=inverse_lerp(-1.11,.96,q)
	var top:=maxf(pow(maxf(0.,sin(t*PI)),.62)*section(depth,5)-.28,
		(Mountain.uncut(x,z)-Land.WATER_LEVEL-Land.ground(x,z))*.91)
	if h<-.11 or h>top+.13: return false
	var inner_width:=section(depth,2)
	if inner_width<.30 or depth>DEPTH-.72:
		return true
	var across:=(relative_x-center)/inner_width
	var roof:=0.
	for i in range(1,PROFILE.size()):
		var a:=PROFILE[i-1]
		var b:=PROFILE[i]
		var lo:=minf(a.x,b.x)
		var hi:=maxf(a.x,b.x)
		if across>=lo and across<=hi:
			roof=maxf(roof,lerpf(a.y,b.y,inverse_lerp(a.x,b.x,across)))
	return h+.18>roof*section(depth,3)

static func floor_height(x:float,z:float) -> float:
	return Land.ground(SITE.x+x,SITE.y+z)-Land.ground(SITE.x,SITE.y)

static func section(s:float,attribute:int) -> float:
	return Plan.section(s,attribute)

static func rise(x:float,s:float,t:float) -> float:
	var a:=sin(x*1.74+s*1.19+t*6.37)*cos(s*1.51-x*.57)
	var b:=sin(x*5.22+s*2.85+t*8.15)*.29
	return a+b

static func arch(t:float) -> Vector2:
	var scaled:=t*float(PROFILE.size()-1)
	var i:=clampi(floori(scaled),0,PROFILE.size()-2)
	var f:=clampf(scaled-float(i),0.,1.)
	return PROFILE[i].cubic_interpolate(PROFILE[i+1],PROFILE[maxi(i-1,0)],PROFILE[mini(i+2,PROFILE.size()-1)],f)

static func inside(s:float,t:float) -> Vector3:
	var a:=arch(t)
	var mouth_break:=1.-smoothstep(.20,3.65,s)
	var x:=section(s,1)+section(s,2)*a.x
	var scale_clear:=smoothstep(.15,.80,section(s,2))
	x+=rise(x,s,t)*.115*scale_clear
	# Rock folds are biased to alternating sides; the crown remains clear for a standing player.
	var plane:=smoothstep(.43,.88,sin(s*.73+t*7.6)*.5+.5)
	var slope:=smoothstep(.12,.49,a.y)*(1.-smoothstep(.64,.97,a.y))
	x+=plane*slope*signf(a.x)*(.32+.20*sin(s*2.7+t))*scale_clear
	# Lift alternate faults off the plane of the vault; hide changes below knee height.
	var relief_gate:=smoothstep(8.9,14.4,s)*(1.-smoothstep(54.2,56.2,s))
	var broad_lobe:=sin(s*.56+t*4.21)+.53*cos(s*.76-t*10.4)
	var joints:=sin(s*1.89-t*13.2+broad_lobe*.39)*cos(t*26.7+s*.51)
	var wear:=sin(s*3.68+t*18.2)*cos(s*1.41-t*24.7)
	x+=signf(a.x)*relief_gate*smoothstep(.23,.72,a.y)*smoothstep(.27,.75,absf(a.x))*(broad_lobe*.31+joints*.22+wear*.07)
	var z:=-s+mouth_break*(.22+.48*sin(t*7.9+.3)+.21*cos(t*22.2)+.18*a.y)
	var floor_y:=floor_height(x,z)
	var h:=a.y*section(s,3)
	var jag:=rise(x,s,t)+.48*cos(s*.94-t*18.6)*cos(t*14.1+s*.53)
	var teeth:=(.131+.145*mouth_break)*jag*smoothstep(.03,.31,a.y)*smoothstep(.18,.85,section(s,3))
	teeth+=relief_gate*smoothstep(.42,.89,a.y)*(.24*broad_lobe+.18*joints+.062*wear)
	return Geology.sculpt_relief(s,t,Vector3(x,floor_y+h+teeth,z))

static func outside(s:float,t:float) -> Vector3:
	var a:=maxf(0.,sin(t*PI))
	var ridge:=pow(a,.62)
	var skew:=lerpf(-1.11,.96,t)
	var hillside_width:=Plan.cover_width(s)
	var x:=section(s,1)+hillside_width*skew
	# Capas oblicuas de caliza con salientes cincelados, no un anillo circular.
	var seam:=smoothstep(.50,.73,sin((ridge*4.05+s*.27+x*.17)*1.75))
	x+=ridge*(.28*sin(s*.98+t*15.)+seam*.38*cos(t*13.4+s*.325))
	var front:=1.-smoothstep(0.,3.5,s)
	# El borde de la bóveda se hunde en la ladera original, no termina en una tapa.
	var scarp:=2.9*pow(maxf(0.,sin(t*PI)),.81)
	var z:=-s-front*scarp+front*(.46+.76*sin(t*8.45-.53)+.31*sin(t*19.7+.3)+.29*cos(t*28.5))
	var y:=floor_height(x,z)-.35
	if a>.005:
		y+=ridge*(section(s,5)+.46*sin(t*8.1+s*.45)+.29*cos(t*15.3-s*.58))
		y+=ridge*seam*.49*smoothstep(.6,4.1,section(s,5))
		y+=ridge*rise(x,s,t)*minf(.30,section(s,5)*.11)
		var parent_y:=Mountain.uncut(SITE.x+x,SITE.y+z)-Land.WATER_LEVEL-Land.ground(SITE.x,SITE.y)
		var lift:=smoothstep(.0,.60,ridge)
		y=maxf(y,lerpf(floor_height(x,z)-.35,parent_y-.18,lift))
		# Deep cover reconstructs the original mountain, not a separate rock cap.
		var buried:=smoothstep(11.,20.,s)
		var tiled:=smoothstep(.0,.44,ridge)
		y=lerpf(y,parent_y-.20+.26*ridge*sin(x*.31+s*.63)*sin(s*.35-x*.45),buried*tiled)
	return Vector3(x,y,z)

static func rock_color(p:Vector3,inner:bool,floor_piece:bool=false) -> Color:
	var occlusion:=smoothstep(.5,11.3,-p.z) if inner else 0.
	var wet:=.50+.32*sin(p.x*1.36+p.z*.54)+.18*sin(p.y*.93-p.x*.88)
	var mineral:=.51+.26*cos(p.x*.62-p.z*.41)+.17*sin(p.x*2.66+p.y*1.16)
	return Color(clampf(mineral,0.,1.),clampf(wet,0.,1.),occlusion,1. if floor_piece else 0.)

static func sculpt() -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var ribs:Array[PackedVector3Array]=[]
	var shell:Array[PackedVector3Array]=[]
	for i in range(SLICES+1):
		var rib:=PackedVector3Array()
		var outer:=PackedVector3Array()
		var s:=DEPTH*float(i)/SLICES
		for j in range(MOUTH+1):
			rib.append(inside(s,float(j)/MOUTH))
			outer.append(outside(Plan.COVER_DEPTH*float(i)/SLICES,float(j)/MOUTH))
		ribs.append(rib)
		shell.append(outer)
	for i in SLICES:
		for j in MOUTH:
			var t:=(float(j)+.5)/MOUTH
			var want:=Vector3(cos(t*PI),-sin(t*PI),0.)
			if i>SLICES-7: want.z+=lerpf(.30,1.,float(i-SLICES+7)/7.)
			vault_quad(st,ribs[i][j],ribs[i][j+1],ribs[i+1][j+1],ribs[i+1][j],want)
			if i<=ceili(SLICES*18.6/Plan.COVER_DEPTH):
				var out:=Vector3(-cos(t*PI),sin(t*PI),-.13)
				quad(st,shell[i][j],shell[i][j+1],shell[i+1][j+1],shell[i+1][j],out,false)
	st.set_smooth_group(1)
	var layers:Array[PackedVector3Array]=[ribs[0]]
	for i in range(1,8):
		var band:=PackedVector3Array()
		var s:=float(i)/8.
		for j in range(MOUTH+1):
			var t:=float(j)/MOUTH
			var a:=ribs[0][j]
			var b:=shell[0][j]
			var f:=s+sin(t*14.+s*2.7)*.055*sin(s*PI)
			var p:=a.lerp(b,f)
			var grain:=rise(p.x,s*3.,t)
			var strata:=sin(f*21.+t*9.5+grain*.42)
			var mask:=sin(s*PI)*sin(t*PI)
			p.z+=mask*(.46*strata+.36*grain+.62*sin(t*9.*s))
			p.y+=mask*(.14*sin(grain*4.+t*11.)+.23*strata)
			if j==0 or j==MOUTH: p.y=floor_height(p.x,p.z)-.23
			band.append(p)
		layers.append(band)
	layers.append(shell[0])
	for i in range(layers.size()-1):
		for j in MOUTH:
			quad(st,layers[i][j],layers[i][j+1],layers[i+1][j+1],layers[i+1][j],Vector3.BACK,false)
	st.set_smooth_group(2)
	var last:=ribs[-1]
	var end:=Vector3(section(DEPTH,1),floor_height(section(DEPTH,1),-DEPTH-.1)-.10,-DEPTH-.1)
	for j in MOUTH:
		tri(st,last[j],last[j+1],end,Vector3.BACK,true,false)
	stone_throat(st,ribs)
	st.generate_normals()
	st.index()
	return st.commit()

static func vault_quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3) -> void:
	for face in [[a,b,c],[a,c,d]]:
		if not Skylight.may_cut(face[0],face[1],face[2]):
			tri(st,face[0],face[1],face[2],n,true,false)
		else:
			var kept:=Skylight.outside(face[0],face[1],face[2])
			for i in range(0,kept.size(),3):
				tri(st,kept[i],kept[i+1],kept[i+2],n,true,false)

static func vault_y(ribs:Array[PackedVector3Array],p:Vector2) -> float:
	var o:=Vector3(p.x,50.,p.y)
	var selected:float=-INF
	for i in range(ceili(SLICES*46./DEPTH),mini(SLICES,ceili(SLICES*52./DEPTH))):
		for j in range(23,47):
			for face in [[ribs[i][j],ribs[i][j+1],ribs[i+1][j+1]],[ribs[i][j],ribs[i+1][j+1],ribs[i+1][j]]]:
				var hit:Variant=Geometry3D.ray_intersects_triangle(o,Vector3.DOWN,face[0],face[1],face[2])
				if hit!=null: selected=maxf(selected,float(hit.y))
	return selected if is_finite(selected) else floor_height(p.x,p.y)+6.52

static func stone_throat(st:SurfaceTool,ribs:Array[PackedVector3Array]) -> void:
	var rings:Array[PackedVector3Array]=[]
	var steps:=18
	var spans:=Skylight.EDGE.size()*2
	var endpoints:=PackedVector3Array()
	var bed:=PackedVector3Array()
	var peak:=PackedVector3Array()
	for i in spans:
		var j:=i>>1
		var p:Vector2=Skylight.EDGE[j].lerp(Skylight.EDGE[(j+1)%Skylight.EDGE.size()],float(i%2)*.5)
		var a:=atan2(p.y-Skylight.CENTER.y,p.x-Skylight.CENTER.x)
		var lower_lip:=Skylight.CENTER+(p-Skylight.CENTER)*(1.27+.067*cos(a*3.0)+.034*sin(a*7.0))
		bed.append(Vector3(lower_lip.x,vault_y(ribs,lower_lip)-.16,lower_lip.y))
		endpoints.append(Vector3(p.x,vault_y(ribs,p)+.29,p.y))
		var y:=Mountain.uncut(SITE.x+p.x,SITE.y+p.y)-Land.WATER_LEVEL-Land.ground(SITE.x,SITE.y)
		peak.append(Vector3(p.x,y+.045,p.y))
	st.set_smooth_group(3)
	for j in range(steps+1):
		var f:=float(j)/float(steps)
		var ring:=PackedVector3Array()
		for i in spans:
			var p:=endpoints[i].lerp(peak[i],f)
			var radial:=Vector2(p.x,p.z)-Skylight.CENTER
			var a:=atan2(radial.y,radial.x)
			var lip:=pow(sin(f*PI),.64)
			var eroded:=.10+.15*sin(a*3.+f*17.)+.066*cos(a*8.-f*21.)+.062*sin(f*38.+a*5.)
			p.x+=radial.x*(.085+eroded)*lip
			p.z+=radial.y*(.085+eroded)*lip
			p.y+=lip*(.37*cos(a*2.-f*14.)+.17*sin(a*7.+f*29.))
			ring.append(p)
		rings.append(ring)
	for i in spans:
		var k:=(i+1)%spans
		var point:=bed[i]
		var normal:=Vector3(Skylight.CENTER.x-point.x,-.82,Skylight.CENTER.y-point.z)
		quad(st,point,bed[k],rings[0][k],rings[0][i],normal,true)
	for j in steps:
		for i in spans:
			var k:=(i+1)%spans
			var a:=rings[j][i]
			var b:=rings[j][k]
			var n:=Vector3(Skylight.CENTER.x-a.x,0.,Skylight.CENTER.y-a.z)
			quad(st,a,b,rings[j+1][k],rings[j+1][i],n,true)
	# Fissure lip broken into natural low shoulders, tapered into the mountain.
	# There is no uniform raised rim or cap above the hole.
	var crown:=PackedVector3Array()
	var join:=PackedVector3Array()
	var bank:=PackedVector3Array()
	for i in spans:
		var p:=peak[i]
		var radial:=Vector2(p.x,p.z)-Skylight.CENTER
		var a:=atan2(radial.y,radial.x)
		var lobe:=maxf(0.,cos(a*3.-.77)+.31*cos(a*5.+1.4))
		var h:=.13+.40*pow(lobe,1.30)+.07*sin(a*9.1)+.042*cos(a*17.4)
		var lean:=.16+.047*cos(a*7.)+.035*cos(a*13.+.39)
		var q:=p+Vector3(radial.x*lean,h,radial.y*lean)
		crown.append(q)
		var spread:=.77+.39*lobe+.18*sin(a*4.+.55)+.12*sin(a*9.8-.4)
		var belt:=p+Vector3(radial.x*spread,0.,radial.y*spread)
		belt.y=Mountain.uncut(SITE.x+belt.x,SITE.y+belt.z)-Land.WATER_LEVEL-Land.ground(SITE.x,SITE.y)+h*.52
		join.append(belt)
		var edge_out:=spread+.63+.23*cos(a*6.2)
		var w:=p+Vector3(radial.x*edge_out,0.,radial.y*edge_out)
		w.y=Mountain.uncut(SITE.x+w.x,SITE.y+w.z)-Land.WATER_LEVEL-Land.ground(SITE.x,SITE.y)-.18
		bank.append(w)
	for i in spans:
		var k:=(i+1)%spans
		var p:=peak[i]
		var n:=Vector3(Skylight.CENTER.x-p.x,0.,Skylight.CENTER.y-p.z)
		quad(st,peak[i],peak[k],crown[k],crown[i],n,false)
		quad(st,crown[i],crown[k],join[k],join[i],Vector3.UP,false)
		quad(st,join[i],join[k],bank[k],bank[i],Vector3.UP,false)

static func floor_mesh() -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows:Array[PackedVector3Array]=[]
	for row in range(116):
		var s:float=lerpf(-1.7,DEPTH,float(row)/115.)
		var section_at:=maxf(0.,s)
		var rib:=PackedVector3Array()
		for q in range(24):
			var u:=float(q)/23.*2.-1.
			var x:=section(section_at,1)+u*(section(section_at,2)+.28)
			var z:=-s+.12*sin(x*2.1)*maxf(0.,1.-maxf(.0,s)*.6)
			var y:=floor_height(x,z)+.041+.029*sin(x*.93+z*2.2)*cos(z*2.11-x)
			if row<4 or q==0 or q==23:
				y-=.065*(1.-clampf(float(row)/4.,0.,1.)) if row<4 else .012
			rib.append(Vector3(x,y,z))
		rows.append(rib)
	for row in range(rows.size()-1):
		for i in range(23):
			quad(st,rows[row][i],rows[row][i+1],rows[row+1][i+1],rows[row+1][i],Vector3.UP,true,true)
	st.generate_normals()
	st.index()
	return st.commit()

static func finish_details(root:Node3D,mat:ShaderMaterial) -> void:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng:=RandomNumberGenerator.new()
	rng.seed=121984
	var sample:=func(p:Vector2,_channel:int=0) -> float: return Land.ground(p.x,p.y)
	# Broken slabs shoulder the roof and irregular scree scatters beneath the exposed layers.
	for row in [
		[-6.3,1.12,3.65,1.32,3.6],[-7.6,-2.98,5.1,2.90,6.0],[-8.3,-7.3,4.8,2.5,4.8],
		[-6.5,-11.8,4.0,2.1,5.2],[6.0,1.12,4.5,1.76,3.3],[7.9,-1.62,5.9,3.5,5.5],[8.95,-6.25,4.7,2.76,5.6],
		[7.25,-11.4,5.8,2.0,4.1],[4.4,-16.2,4.4,1.7,4.85],[-3.9,-17.8,5.2,1.5,3.9],
		[-6.84,-.38,4.87,2.90,6.1],[-8.9,-4.66,6.2,3.10,7.7],[-8.4,-9.6,5.8,2.35,7.1],
		[5.85,-.80,4.1,2.54,4.0],[8.65,-4.30,6.4,2.93,6.2],[11.27,-7.3,4.0,1.15,5.2],
	]:
		var shape:=Vector3(row[2],row[3],row[4])
		var sign_x:=signf(float(row[0]))
		var x:=float(row[0])
		# Exterior ledges must not poke through the newly curved inner gallery.
		for support in [-.48,0.,.48]:
			var s:=maxf(0.,-float(row[1])+shape.z*float(support))
			if s<3.1: continue
			var edge:=section(s,1)+sign_x*(section(s,2)*.97+shape.x*.58+.43)
			x=minf(x,edge) if sign_x<0. else maxf(x,edge)
		var at:=SITE+Vector2(x,row[1])
		var rim:=ROCK.outline(rng,at,shape,rng.randf_range(-.65,.90),0,false)
		ROCK.write(tool,root.position,at,rim,shape.y,0,false,sample,rng)
	for j in range(79):
		var side:float=-1. if j%2==0 else 1.
		var at:=SITE+Vector2(rng.randf_range(3.55,10.3)*side,rng.randf_range(-8.5,4.5))
		var scale_m:=rng.randf_range(.14,.83)*(1.60 if j%14==0 else 1.)
		var s:=Vector3(scale_m,scale_m*rng.randf_range(.24,.56),scale_m*rng.randf_range(.63,1.4))
		var rim:=ROCK.outline(rng,at,s,rng.randf()*TAU,2,j%3==0)
		ROCK.write(tool,root.position,at,rim,s.y,2,j%3==0,sample,rng)
	# Loose fragments collect against the inside walls, not across the traversable spine.
	for j in 123:
		var s:=rng.randf_range(.65,53.0)
		var side:float=-1. if j%2==0 else 1.
		var at:=SITE+Vector2(section(s,1)+side*(section(s,2)*.87-rng.randf_range(.03,.72)),-s)
		var scale_m:=rng.randf_range(.08,.39)*(1.76 if j%9==0 else 1.)
		var shape:=Vector3(scale_m,scale_m*rng.randf_range(.27,.58),scale_m*rng.randf_range(.79,1.66))
		var rim:=ROCK.outline(rng,at,shape,rng.randf()*TAU,2,j%6==0)
		ROCK.write(tool,root.position,at,rim,shape.y,2,j%6==0,sample,rng)
	var look:=mat.duplicate() as ShaderMaterial
	look.set_shader_parameter("loose_scree",true)
	mesh_part(root,tool.commit(),"EstratosYPedrera",look)

## Native custom movement uses height-aware surfaces; the cover is solid from above
## but does not replace the walking floor below the vault.
static func mountain_surface(x:float,z:float) -> float:
	if Skylight.contains(Vector2(x,z)-SITE): return -1e9
	var s:=SITE.y-z
	if s<3.80 or s>62.8: return -1e9
	var width:=Plan.cover_width(s)
	var q:=(x-SITE.x-section(s,1))/width
	if q < -1.08 or q>.94: return -1e9
	var t:=inverse_lerp(-1.11,.96,q)
	var real:=Land.ground(x,z)
	var absolute:=Mountain.uncut(x,z)-Land.WATER_LEVEL
	var skin:=absolute-.20+sin(t*PI)*.18*sin((x-SITE.x)*.31+s*.63)*sin(s*.35-(x-SITE.x)*.45)
	if s<20.: skin=outside(s,t).y+Land.ground(SITE.x,SITE.y)
	return skin if skin-real>2.55 else -1e9

static func register_solidity(w) -> void:
	if w.has_meta("cueva_oso_natural"): return
	w.set_meta("cueva_oso_natural",SITE)
	w.cols.surfs.append({"x0":SITE.x-19.,"x1":SITE.x+35.0,"z0":SITE.y-62.8,"z1":SITE.y-3.8,"h":mountain_surface,"bear_cave_roof":true})
	for i in range(114):
		var s:float=lerpf(.05,DEPTH-1.42,float(i)/113.)
		var center:=section(s,1)
		var width:=section(s,2)
		for side in [-1.,1.]:
			var x:float=center+side*(width*.97+.47)
			var p:=world_point(x,-s)
			w.cols.add_col_h(p.x,p.z,.48,section(s,3)+.52,p.y,"cueva_caliza")
			# Fill out the actual side buttress without encroaching on the throat.
			for n in range(1,4):
				var r:=.79
				var offset:float=1.16+1.23*float(n-1)
				if absf(x+side*offset-center)>Plan.cover_width(s)*.66: continue
				var shoulder:=world_point(x+side*offset,-s)
				var shoulder_height:=maxf(1.1,section(s,5)*(1.-absf(x+side*offset-center)/Plan.cover_width(s))*.85)
				w.cols.add_col_h(shoulder.x,shoulder.z,r,shoulder_height,shoulder.y,"cueva_caliza")
	# Height-filtered native colliders only on the visible outer rock collar.
	# There is no collision lid: walking/flying above the rim reveals the opening.
	for i in Skylight.EDGE.size():
		var a:Vector2=Skylight.EDGE[i]
		var b:Vector2=Skylight.EDGE[(i+1)%Skylight.EDGE.size()]
		var count:=maxi(1,ceili(a.distance_to(b)/.38))
		for step in count:
			var p:=a.lerp(b,float(step)/float(count))
			var motion:Vector2=p-Skylight.CENTER
			p=SITE+Skylight.CENTER+motion*1.35
			var y:=Mountain.uncut(p.x,p.y)-Land.WATER_LEVEL
			w.cols.add_col_h(p.x,p.y,.50,1.13,y-.24,"borde_tragaluz_caliza")
	# The chamber tapers to a solid naturally buried end.
	for k in range(-5,6):
		var x:=section(DEPTH-1.3,1)+float(k)*.49
		var p:=world_point(x,-DEPTH+.92+absf(float(k))*.095)
		w.cols.add_col_h(p.x,p.z,.51,3.2,p.y,"cueva_caliza")

static func mesh_part(parent:Node3D,mesh:Mesh,label:String,mat:Material) -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.name=label
	part.mesh=mesh
	part.material_override=mat
	part.set_meta("no_toon",true)
	parent.add_child(part)
	return part

static func quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,normal:Vector3,inner:bool,floor_piece:bool=false) -> void:
	tri(st,a,b,c,normal,inner,floor_piece)
	tri(st,a,c,d,normal,inner,floor_piece)

static func tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,normal:Vector3,inner:bool,floor_piece:bool) -> void:
	var test:=(c-a).cross(b-a)
	if test.length_squared()<.00000001: return
	var vertices:=PackedVector3Array([a,b,c]) if test.dot(normal)>=0. else PackedVector3Array([a,c,b])
	for p in vertices:
		st.set_color(rock_color(p,inner,floor_piece))
		st.add_vertex(p)
