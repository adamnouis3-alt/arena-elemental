extends RefCounted
## Consultas sobre el suelo visible y huellas encajadas en sus triángulos.
const Plan:=preload("res://landscape/bear_cave_plan.gd")
const TRACK_LIFT:=.003
const STAMP_SIZE:=96

var faces:=PackedVector3Array()
var bands:Dictionary[int, Array]={}

func _init(floor_part:MeshInstance3D) -> void:
	if floor_part==null or floor_part.mesh==null: return
	faces=floor_part.mesh.get_faces()
	for i in faces.size():
		faces[i]=floor_part.transform*faces[i]
	for i in range(0,faces.size(),3):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		for z in range(floori(minf(a.z,minf(b.z,c.z))),floori(maxf(a.z,maxf(b.z,c.z)))+1):
			if not bands.has(z): bands[z]=[]
			bands[z].append(i)

func height(p:Vector2) -> float:
	var top:=-INF
	for i:int in bands.get(floori(p.y),[]):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		if p.x<minf(a.x,minf(b.x,c.x)) or p.x>maxf(a.x,maxf(b.x,c.x)): continue
		var hit:Variant=Geometry3D.segment_intersects_triangle(
			Vector3(p.x,maxf(a.y,maxf(b.y,c.y))+.1,p.y),Vector3(p.x,minf(a.y,minf(b.y,c.y))-.1,p.y),a,b,c)
		if hit!=null: top=maxf(top,hit.y)
	return top

func tracks(group:Node3D) -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Improntas parciales en dos lenguas de limo; las traseras adelantan a las delanteras.
	var strides:Array[Vector4]=[
		Vector4(12.50,-.39,-.16,.83),Vector4(12.94,-.44,.02,.96),
		Vector4(13.56,.46,.09,.69),Vector4(14.02,.37,-.08,.85),
		Vector4(19.50,-.49,-.23,.74),Vector4(19.93,-.36,-.07,.92),
		Vector4(20.65,.41,.13,.76),
	]
	var count:=0
	for i in strides.size():
		var step:=strides[i]
		var hind:=i%2==1
		var s:=step.x
		var center:=Vector2(Plan.section(s,1)+step.y,-s)
		var forward:=Vector2(Plan.section(s+.4,1)-Plan.section(s-.4,1),-.8).normalized().rotated(step.z)
		var size:=Vector2(.43,.49) if hind else Vector2(.46,.36)
		if stamp(st,center,forward,size,hind,step.y<0.,step.w): count+=1
	if count==0: return
	var look:=StandardMaterial3D.new()
	look.albedo_texture=track_atlas()
	look.vertex_color_use_as_albedo=true
	look.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	look.roughness=.92
	look.metallic_specular=.12
	look.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	look.texture_repeat=false
	var part:=MeshInstance3D.new()
	part.name="HuellasEnElLimo"
	part.mesh=st.commit()
	part.material_override=look
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.set_meta("no_toon",true)
	part.set_meta("tracks_count",count)
	group.add_child(part)

func stamp(st:SurfaceTool,center:Vector2,forward:Vector2,size:Vector2,hind:bool,
		left:bool,strength:float) -> bool:
	var cross:=Vector2(-forward.y,forward.x)
	var corners:=PackedVector2Array()
	var min_x:=INF
	var max_x:=-INF
	var min_z:=INF
	var max_z:=-INF
	for uv:Vector2 in [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,.5)]:
		var p:=center+cross*size.x*uv.x-forward*size.y*uv.y
		if not is_finite(height(p)): return false
		corners.append(p)
		min_x=minf(min_x,p.x)
		max_x=maxf(max_x,p.x)
		min_z=minf(min_z,p.y)
		max_z=maxf(max_z,p.y)
	var triangles:=PackedVector3Array()
	var covered:=0.
	# Se corta la silueta de proyección por cada cara para conservar sus quiebros.
	for z in range(floori(min_z),floori(max_z)+1):
		for i:int in bands.get(z,[]):
			var a:=faces[i]
			var b:=faces[i+1]
			var c:=faces[i+2]
			if z!=maxi(floori(min_z),floori(minf(a.z,minf(b.z,c.z)))): continue
			if max_x<minf(a.x,minf(b.x,c.x)) or min_x>maxf(a.x,maxf(b.x,c.x)): continue
			var normal:=(c-a).cross(b-a).normalized()
			var plane_xz:=PackedVector2Array([Vector2(a.x,a.z),Vector2(b.x,b.z),Vector2(c.x,c.z)])
			if normal.y<.89: continue
			for poly:PackedVector2Array in Geometry2D.intersect_polygons(corners,plane_xz):
				var ids:=Geometry2D.triangulate_polygon(poly)
				for j in range(0,ids.size(),3):
					var p:=poly[ids[j]]
					var q:=poly[ids[j+1]]
					var r:=poly[ids[j+2]]
					var area:=(q-p).cross(r-p)
					covered+=absf(area)*.5
					if area<0.:
						var swap:=q
						q=r
						r=swap
					for v:Vector2 in [p,q,r]:
						var dy:=(normal.x*(v.x-a.x)+normal.z*(v.y-a.z))/normal.y
						triangles.append(Vector3(v.x,a.y-dy+TRACK_LIFT,v.y))
	# Se descarta la pisada completa si hay un corte, una pendiente o un hueco.
	if absf(covered/(size.x*size.y)-1.)>.004: return false
	for i in range(0,triangles.size(),3):
		var normal:=(triangles[i+2]-triangles[i]).cross(triangles[i+1]-triangles[i]).normalized()
		for j in 3:
			var p:=triangles[i+j]
			var delta:=Vector2(p.x,p.z)-center
			var u:=delta.dot(cross)/size.x+.5
			if not left: u=1.-u
			# Los cuatro píxeles del borde quedan transparentes también al generar mipmaps.
			var v:=.5-delta.dot(forward)/size.y
			st.set_uv(Vector2((u+float(hind))*.5,v))
			st.set_normal(normal)
			st.set_color(Color(1.,1.,1.,strength))
			st.add_vertex(p)
	return true

static func track_atlas() -> ImageTexture:
	var image:=Image.create_empty(STAMP_SIZE*2,STAMP_SIZE,false,Image.FORMAT_RGBA8)
	var grain:=FastNoiseLite.new()
	grain.seed=17328
	grain.frequency=.19
	var toes:=PackedVector2Array([
		Vector2(.174,.375),Vector2(.332,.307),Vector2(.490,.283),Vector2(.655,.267),Vector2(.817,.279),
	])
	for y in STAMP_SIZE:
		for x in STAMP_SIZE*2:
			var hind:=x>=STAMP_SIZE
			var p:=Vector2(x%STAMP_SIZE+.5,y+.5)/float(STAMP_SIZE)
			var d:=oval(p,Vector2(.512,.613),Vector2(.374,.192),-.09)
			if hind:
				d=minf(oval(p,Vector2(.512,.555),Vector2(.322,.163),-.04),
					oval(p,Vector2(.465,.689),Vector2(.213,.228),.29))
			for i in toes.size():
				var toe:=toes[i]+Vector2(0.,.026 if hind else 0.)
				var t:=float(i)/4.
				d=minf(d,oval(p,toe,Vector2(lerpf(.064,.082,t),lerpf(.059,.075,t)),lerpf(-.34,.21,t)))
				var claw:=toe+Vector2(lerpf(-.018,.027,t),-.109 if hind else -.142)
				d=minf(d,oval(p,claw,Vector2(.015+t*.010,.024 if hind else .034),lerpf(-.42,.28,t)))
			var n:=grain.get_noise_2d(x,y)
			var grit:=grain.get_noise_2d(x*3.73+6.,y*3.73)
			var edge:=d+n*.15+grit*.12
			var dark:=1.-smoothstep(.73,1.06,edge)
			# El reborde comprimido conserva algo de limo claro y se deshace entre granos.
			var lip:=(1.-smoothstep(1.02,1.18,edge))*smoothstep(.78,1.01,edge)
			lip*=smoothstep(-.52,.60,n-(p.y-.5)*.63)
			var tone:=Color("#322c26").lerp(Color("#8c7c65"),lip)
			tone=tone.lightened(maxf(0.,grit)*.11)
			tone.a=clampf((dark*.86+lip*.48)*(.83+grit*.25+n*.19),0.,1.)
			image.set_pixel(x,y,tone)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

static func oval(p:Vector2,center:Vector2,radius:Vector2,angle:float) -> float:
	return ((p-center).rotated(angle)/radius).length()
