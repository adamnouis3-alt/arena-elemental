extends Node3D
const Land:=preload("res://landscape/valley_data.gd")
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
	_build_pool(impact,water)
	_build_outlet()
	_build_spray()
	stats={"level":water,"impact":impact,"faces":int(data.pool_triangles),"spray":spray.amount,"mist":mist.amount}
	print("ELEMENTAL_PLUNGE_POOL ",stats)
	return stats

func _build_pool(impact:Vector2,water:float) -> void:
	var vertices:=FileAccess.get_file_as_bytes("res://landscape/data/poza.bin").to_float32_array()
	assert(vertices.size()%6==0)
	assert(vertices.size()/6==int(data.pool_triangles))
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0,vertices.size(),2):
		var x:=vertices[i]
		var z:=vertices[i+1]
		assert(float(sample.call(Vector2(x,z),0))<=water+.072)
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(x,water,z))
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

func _build_outlet() -> void:
	# Continue softly downhill from the small overflow notch.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(61):
		var u:=float(j)/60.
		var z:=lerpf(-315.7,-290.,u)
		var x:=-31.4+u*7.9+sin(u*3.9)*.92
		var width:=lerpf(1.05,2.52,u)*(1.+sin(u*14.)*.16)
		for f in [0.,.333,.667,1.]:
			var q:=Vector2(x+(f-.5)*width,z)
			st.set_uv(Vector2(f,z+315.7))
			st.add_vertex(Vector3(q.x,float(sample.call(q,0))+.062,q.y))
	for j in range(60):
		for k in range(3):
			var i:=j*4+k
			for ii in [i,i+1,i+4,i+1,i+5,i+4]: st.add_index(ii)
	st.generate_normals()
	var m:=ShaderMaterial.new()
	m.shader=preload("res://landscape/cascade_water.gdshader")
	m.set_shader_parameter("run_speed",1.24)
	m.set_shader_parameter("fade_from",15.0)
	m.set_shader_parameter("fade_at",25.7)
	m.set_shader_parameter("is_runoff",true)
	var node:=MeshInstance3D.new()
	node.mesh=st.commit()
	node.material_override=m
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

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
