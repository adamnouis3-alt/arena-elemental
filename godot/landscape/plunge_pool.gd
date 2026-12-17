extends Node3D
const Land:=preload("res://landscape/valley_data.gd")
const WaterMotion:=preload("res://landscape/water_motion.gd")
var sample:Callable
var data:Dictionary
var mist:CPUParticles3D
var spray:CPUParticles3D
var p_impact:=Vector3.ZERO
var stats:Dictionary
var emitting_near:=false

func install(sampler:Callable) -> Dictionary:
	name="PozaDelBarranco"
	sample=sampler
	data=JSON.parse_string(FileAccess.get_file_as_string("res://landscape/data/poza.json"))
	var water:float=data.water_level
	var impact:=Vector2(float(data.impact[0]),float(data.impact[1]))
	p_impact=Vector3(impact.x,water+.22,impact.y)
	var faces:=_build_pool(impact,water)
	_build_outlet()
	_build_spray()
	if Land.ravine_polished():
		var dressing := preload("res://landscape/ravine_dressing.gd").new()
		add_child(dressing)
		dressing.install(sample,water,impact)
		var audio := preload("res://landscape/ravine_audio.gd").new()
		audio.position = p_impact
		add_child(audio)
	stats={"level":water,"impact":impact,"faces":faces,"spray":spray.amount,"mist":mist.amount}
	print("ELEMENTAL_PLUNGE_POOL ",stats)
	return stats

func _build_pool(impact:Vector2,water:float) -> int:
	var vertices:=FileAccess.get_file_as_bytes("res://landscape/data/poza.bin").to_float32_array()
	assert(vertices.size()%6==0)
	assert(vertices.size()/6==int(data.pool_triangles))
	var center:=Vector2(float(data.center[0]),float(data.center[1]))
	var connected:=WaterMotion.connected_pool(vertices,center)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in connected:
		assert(float(sample.call(p,0))<=water+.072)
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(p.x,water,p.y))
	var m:=ShaderMaterial.new()
	m.shader=preload("res://landscape/plunge_water.gdshader")
	m.set_shader_parameter("impact_xz",impact)
	m.render_priority=3
	var n:=MeshInstance3D.new()
	n.name="AguaHorizontal"
	n.mesh=st.commit()
	n.material_override=m
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return connected.size()/3

func _build_outlet() -> void:
	# El primer tramo nace dentro de la poza y cruza la muesca oriental del labio.
	var curve:=Curve2D.new()
	curve.bake_interval=.22
	curve.add_point(Vector2(-32.8,-318.1),Vector2.ZERO,Vector2(.55,.63))
	curve.add_point(Vector2(-30.12,-315.15),Vector2(-.34,-.36),Vector2(.34,.36))
	curve.add_point(Vector2(-29.93,-313.18),Vector2(.02,-.66),Vector2(-.02,.66))
	curve.add_point(Vector2(-28.7,-310.7),Vector2(-.70,-.76),Vector2(.70,.76))
	curve.add_point(Vector2(-26.75,-306.4),Vector2(-.24,-1.42),Vector2(.24,1.42))
	curve.add_point(Vector2(-27.16,-301.9),Vector2(-.04,-1.5),Vector2(.04,1.5))
	curve.add_point(Vector2(-25.65,-297.),Vector2(-.75,-1.6),Vector2(.75,1.6))
	curve.add_point(Vector2(-23.84,-289.25),Vector2(-.78,-2.08))
	var length:=curve.get_baked_length()
	var rows:=ceili(length/.26)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous:=PackedVector2Array()
	var before:=0.
	for j in range(rows+1):
		var distance:=length*float(j)/rows
		var center:=curve.sample_baked(distance,true)
		var tangent:=curve.sample_baked(minf(length,distance+.25),true)-curve.sample_baked(maxf(0.,distance-.25),true)
		var lateral:=Vector2(tangent.y,-tangent.x).normalized()
		var width:=lerpf(.63,1.47,smoothstep(5.,14.,distance))*(.89+.11*sin(distance*.96))
		width*=1.-.94*smoothstep(length-9.,length,distance)
		var edges:=PackedVector2Array([center-lateral*width*.46,center+lateral*width*.54])
		if j>0:
			_drape(st,PackedVector2Array([previous[0],previous[1],edges[0]]),
				PackedVector2Array([Vector2(0.,before),Vector2(1.,before),Vector2(0.,distance)]))
			_drape(st,PackedVector2Array([previous[1],edges[1],edges[0]]),
				PackedVector2Array([Vector2(1.,before),Vector2(1.,distance),Vector2(0.,distance)]))
		previous=edges
		before=distance
	st.generate_normals()
	var m:=ShaderMaterial.new()
	m.shader=preload("res://landscape/cascade_water.gdshader")
	m.set_shader_parameter("run_speed",1.24)
	m.set_shader_parameter("fade_from",length-10.)
	m.set_shader_parameter("fade_at",length)
	m.set_shader_parameter("is_runoff",true)
	m.set_shader_parameter("runoff_pool_y",float(data.water_level)-Land.WATER_LEVEL)
	m.render_priority=2
	var node:=MeshInstance3D.new()
	node.name="Rebosadero"
	node.mesh=st.commit()
	node.material_override=m
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _drape(st:SurfaceTool, triangle:PackedVector2Array, uv:PackedVector2Array) -> void:
	# Corta cada cara por la rejilla y sus diagonales para que el agua copie cada plano del suelo.
	var bounds:=Rect2(triangle[0],Vector2.ZERO).expand(triangle[1]).expand(triangle[2])
	var ix0:=Land.lower_index(Land.x_axis,bounds.position.x)
	var iz0:=Land.lower_index(Land.z_axis,bounds.position.y)
	var ix1:=Land.lower_index(Land.x_axis,bounds.end.x)
	var iz1:=Land.lower_index(Land.z_axis,bounds.end.y)
	var ab:=triangle[1]-triangle[0]
	var ac:=triangle[2]-triangle[0]
	var area:=ab.cross(ac)
	for iz in range(iz0,iz1+1):
		for ix in range(ix0,ix1+1):
			var a:=Vector2(Land.x_axis[ix],Land.z_axis[iz])
			var d:=Vector2(Land.x_axis[ix+1],Land.z_axis[iz+1])
			var b:=Vector2(d.x,a.y)
			var c:=Vector2(a.x,d.y)
			for terrain:PackedVector2Array in [PackedVector2Array([a,b,c]),PackedVector2Array([b,d,c])]:
				for part:PackedVector2Array in Geometry2D.intersect_polygons(triangle,terrain):
					if Geometry2D.is_polygon_clockwise(part): part.reverse()
					for i in range(1,part.size()-1):
						for p:Vector2 in [part[0],part[i],part[i+1]]:
							var v:=p-triangle[0]
							var tex:=uv[0]+(uv[1]-uv[0])*v.cross(ac)/area+(uv[2]-uv[0])*ab.cross(v)/area
							st.set_uv(tex)
							st.add_vertex(Vector3(p.x,float(sample.call(p,0))+.024,p.y))

func _build_spray() -> void:
	var scale:=Curve.new()
	scale.add_point(Vector2(0.,.50));scale.add_point(Vector2(.43,1.))
	scale.add_point(Vector2(1.,.04))
	var ramp:=Gradient.new()
	ramp.set_color(0,Color(1.,1.,1.,.64))
	ramp.set_color(1,Color(.86,.95,.98,0.))
	var mm:=StandardMaterial3D.new()
	mm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color=Color("#cee2e0")
	mm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.vertex_color_use_as_albedo=true
	var drop:=SphereMesh.new()
	drop.radius=.07
	drop.height=.14
	drop.radial_segments=5
	drop.rings=2
	drop.material=mm
	spray=CPUParticles3D.new()
	spray.name="Salpicaduras"
	spray.position=p_impact
	spray.mesh=drop
	spray.emitting=false
	spray.amount=58
	spray.lifetime=1.05
	spray.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
	spray.emission_sphere_radius=.90
	spray.direction=Vector3(.1,1.,.21)
	spray.spread=78.
	spray.gravity=Vector3(0,-8.7,0)
	spray.initial_velocity_min=2.3
	spray.initial_velocity_max=6.9
	spray.scale_amount_min=.41
	spray.scale_amount_max=1.40
	spray.scale_amount_curve=scale
	spray.color_ramp=ramp
	spray.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spray)

	var puff:=QuadMesh.new()
	puff.size=Vector2(3.2,2.0)
	var fogmat:=StandardMaterial3D.new()
	fogmat.albedo_color=Color(.87,.94,.96,.20)
	fogmat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	fogmat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	fogmat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	fogmat.vertex_color_use_as_albedo=true
	fogmat.albedo_texture=_gradient()
	puff.material=fogmat
	mist=CPUParticles3D.new()
	mist.name="VaporAlPie"
	mist.position=p_impact+Vector3(.2,.6,1.05)
	mist.mesh=puff
	mist.emitting=false
	mist.amount=28
	mist.lifetime=3.10
	mist.preprocess=2.0
	mist.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
	mist.emission_sphere_radius=1.1
	mist.direction=Vector3(.37,.45,.87)
	mist.spread=58.
	mist.gravity=Vector3(.27,-.11,.22)
	mist.initial_velocity_min=.56
	mist.initial_velocity_max=1.73
	mist.scale_amount_min=.73
	mist.scale_amount_max=1.59
	mist.color_ramp=ramp
	mist.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mist)

func _gradient() -> ImageTexture:
	var im:=Image.create(48,48,false,Image.FORMAT_RGBA8)
	for y in range(48):
		for x in range(48):
			var q:=Vector2((x-23.5)/24.,(y-23.5)/24.)
			var base:=maxf(0.,1.-pow(q.length(),1.4))
			var a:=base*base*(.78+.22*sin(float(x)*.25+float(y)*.13)*cos(float(y)*.32))
			im.set_pixel(x,y,Color(1.,1.,1.,a))
	return ImageTexture.create_from_image(im)

func _process(_delta:float) -> void:
	if spray==null or DisplayServer.get_name()=="headless": return
	var camera:=get_viewport().get_camera_3d()
	if camera==null: return
	var here:=to_global(p_impact)
	var near:=camera.global_position.distance_squared_to(here)<128.*128.
	if near==emitting_near: return
	emitting_near=near
	spray.emitting=near
	mist.emitting=near
