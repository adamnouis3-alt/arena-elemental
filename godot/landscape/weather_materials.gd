extends RefCounted
## Pasa los StandardMaterial3D quietos del valle (robles, troncos, rocas escaneadas, tejado…) a un shader igual
## que además se moja y se nieva (weather_surface.gdshaderinc). Solo los sencillos: los transparentes, los que
## brillan y los de bichos y personas se quedan como están. Lo llama valley_weather.gd una vez, al empezar.

static var _shaders := {}
static var _done := {}


static func cover(root: Node, only: PackedStringArray = []) -> int:
	var n := 0
	for g in root.find_children("*", "GeometryInstance3D", true, false):
		if not only.is_empty() and not String(g.name).left(2) in only: continue
		if g.has_meta("wx_skip") or g.get_parent() is Skeleton3D: continue
		if g.material_override is StandardMaterial3D:
			var m := _to(g.material_override)
			if m != null: g.material_override = m; n += 1
			continue
		if g.material_override != null: continue
		if g is MeshInstance3D and g.mesh != null and g.skin == null:
			for i in g.mesh.get_surface_count():
				var m := _to(g.get_active_material(i))
				if m != null: g.set_surface_override_material(i, m); n += 1
		elif g is MultiMeshInstance3D and g.multimesh != null and g.multimesh.mesh is ArrayMesh:
			for i in g.multimesh.mesh.get_surface_count():
				var m := _to(g.multimesh.mesh.surface_get_material(i))
				if m != null: g.multimesh.mesh.surface_set_material(i, m); n += 1
	return n


static func _to(src: Material) -> ShaderMaterial:
	var b := src as StandardMaterial3D
	if b == null: return null
	if _done.has(b): return _done[b]
	_done[b] = null
	if b.next_pass != null or b.emission_enabled or b.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL: return null
	if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR: return null
	if b.uv1_triplanar or b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or b.grow or b.detail_enabled or b.heightmap_enabled: return null
	if b.rim_enabled or b.clearcoat_enabled or b.anisotropy_enabled or b.subsurf_scatter_enabled or b.backlight_enabled or b.refraction_enabled: return null
	if b.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED or b.no_depth_test or b.metallic > .5: return null
	var key := [b.cull_mode, b.vertex_color_use_as_albedo, b.vertex_color_is_srgb, b.albedo_texture != null, b.normal_enabled and b.normal_texture != null,
		b.roughness_texture != null, b.ao_enabled and b.ao_texture != null, b.metallic_texture != null, b.transparency, b.texture_filter, b.has_meta("wx_sway")]
	if not _shaders.has(key):
		var s := Shader.new()
		s.code = _code(b)
		_shaders[key] = s
	var m := ShaderMaterial.new()
	m.shader = _shaders[key]
	m.set_shader_parameter("tint", b.albedo_color)
	m.set_shader_parameter("tex", b.albedo_texture)
	m.set_shader_parameter("nor", b.normal_texture)
	m.set_shader_parameter("nor_k", b.normal_scale)
	m.set_shader_parameter("rou", b.roughness_texture)
	m.set_shader_parameter("rou_ch", _ch(b.roughness_texture_channel))
	m.set_shader_parameter("met", b.metallic_texture)
	m.set_shader_parameter("met_ch", _ch(b.metallic_texture_channel))
	m.set_shader_parameter("ao", b.ao_texture)
	m.set_shader_parameter("ao_ch", _ch(b.ao_texture_channel))
	m.set_shader_parameter("ao_k", b.ao_light_affect)
	m.set_shader_parameter("rough", b.roughness)
	m.set_shader_parameter("metal", b.metallic)
	m.set_shader_parameter("spec", b.metallic_specular)
	m.set_shader_parameter("cut", b.alpha_scissor_threshold)
	m.set_shader_parameter("uv_k", b.uv1_scale)
	m.set_shader_parameter("uv_o", b.uv1_offset)
	_done[b] = m
	return m


static func _ch(c: int) -> Vector4:
	return [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(.333, .333, .333, 0)][c]


static func _code(b: StandardMaterial3D) -> String:
	var cull: String = ["cull_back", "cull_front", "cull_disabled"][b.cull_mode]
	var flt: String = ["filter_nearest", "filter_linear", "filter_nearest_mipmap", "filter_linear_mipmap", "filter_nearest_mipmap_anisotropic", "filter_linear_mipmap_anisotropic"][b.texture_filter]
	var c := "shader_type spatial;\nrender_mode %s;\n#include \"res://landscape/weather_surface.gdshaderinc\"\n" % cull
	c += "uniform vec4 tint : source_color; uniform vec3 uv_k; uniform vec3 uv_o; uniform float rough; uniform float metal; uniform float spec; uniform float cut; uniform float nor_k; uniform float ao_k;\nuniform vec4 rou_ch; uniform vec4 met_ch; uniform vec4 ao_ch;\n"
	c += "uniform sampler2D tex : source_color, %s, repeat_enable; uniform sampler2D nor : hint_normal, %s, repeat_enable; uniform sampler2D rou : %s, repeat_enable; uniform sampler2D met : %s, repeat_enable; uniform sampler2D ao : %s, repeat_enable;\n" % [flt, flt, flt, flt, flt]
	c += "void vertex() { UV = UV * uv_k.xy + uv_o.xy;"
	if b.vertex_color_use_as_albedo and b.vertex_color_is_srgb:
		c += " if (!OUTPUT_IS_SRGB) COLOR.rgb = mix(pow((COLOR.rgb + .055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(.04045)));"
	if b.has_meta("wx_sway"): # copa de roble: va con su tronco (pine_branch_bark) y además se le sacuden las ramas
		c += " if (wx_wind.z > .05) { vec3 sw = wx_sway(MODEL_MATRIX[3].xyz, VERTEX.y); sw += vec3(.6, .4, .6) * sin(wx_wind.w * 4.7 + dot(VERTEX, vec3(1.3, .9, 1.7))) * .035 * wx_wind.z * wx_wind.z * smoothstep(1.5, 5., VERTEX.y); VERTEX += inverse(mat3(MODEL_MATRIX)) * sw; }"
	c += " }\nvoid fragment() {\n\tvec4 a = tint;\n"
	if b.albedo_texture != null: c += "\ta *= texture(tex, UV);\n"
	if b.vertex_color_use_as_albedo: c += "\ta *= COLOR;\n"
	c += "\tALBEDO = a.rgb; ROUGHNESS = rough; METALLIC = metal; SPECULAR = spec;\n"
	if b.roughness_texture != null: c += "\tROUGHNESS *= dot(texture(rou, UV), rou_ch);\n"
	if b.metallic_texture != null: c += "\tMETALLIC *= dot(texture(met, UV), met_ch);\n"
	if b.normal_enabled and b.normal_texture != null: c += "\tNORMAL_MAP = texture(nor, UV).rgb; NORMAL_MAP_DEPTH = nor_k;\n"
	if b.ao_enabled and b.ao_texture != null: c += "\tAO = dot(texture(ao, UV), ao_ch); AO_LIGHT_AFFECT = ao_k;\n"
	if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR: c += "\tALPHA = a.a; ALPHA_SCISSOR_THRESHOLD = cut;\n"
	# las copas van con color de vértice: verde es hoja, pardo es corteza
	if b.vertex_color_use_as_albedo and b.cull_mode == BaseMaterial3D.CULL_DISABLED:
		return c + "\tif (a.g > a.r * 1.04) WX_LEAF(.7, .85) else WX_COVER(.62, .92)\n}\n"
	return c + "\tWX_COVER(.62, .92)\n}\n"
