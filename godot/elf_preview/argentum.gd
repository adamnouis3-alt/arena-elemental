extends RefCounted

static func _tex(path: String) -> ImageTexture:
	var im := Image.load_from_file(ProjectSettings.globalize_path("res://elf_preview/materiales/" + path))
	if im == null or im.is_empty():
		push_error("Argentum: falta " + path)
		return null
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

static func _material(kind: String, sheer: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "Argentum " + kind
	m.albedo_texture = _tex(kind + "_albedo.png")
	m.normal_texture = _tex(kind + "_normal.png")
	m.normal_enabled = m.normal_texture != null
	m.normal_scale = 0.57
	m.roughness_texture = _tex(kind + "_orm.png")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic_texture = m.roughness_texture
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.metallic = 1.0
	m.roughness = 1.0
	m.emission_enabled = true
	m.emission = Color("#82dc65")
	m.emission_texture = _tex(kind + "_glow.png")
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	m.emission_energy_multiplier = .23
	m.metallic_specular = 0.26
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if sheer:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	else:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	return m

static func _skirt() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://elf_preview/tela_suelo.gdshader")
	mat.set_shader_parameter("silk", _tex("vestido_albedo.png"))
	mat.set_shader_parameter("relief_map", _tex("vestido_normal.png"))
	mat.set_shader_parameter("orm", _tex("vestido_orm.png"))
	mat.set_shader_parameter("leaf_glow", _tex("vestido_glow.png"))
	return mat

static func _metallic(c: Color, rough: float, metallic: float, hem_y: float, glow: float = 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://elf_preview/aplique_suelo.gdshader")
	mat.set_shader_parameter("metal_tint", c)
	mat.set_shader_parameter("sheer_roughness", rough)
	mat.set_shader_parameter("metalness", metallic)
	mat.set_shader_parameter("hem_y", hem_y)
	mat.set_shader_parameter("glow",glow)
	return mat

static func aplicar(raiz: Node) -> void:
	var falda := _skirt()
	var mangas := _material("manga", true)
	var flounce := _material("manga", true)
	var exterior := ShaderMaterial.new()
	exterior.shader = preload("res://elf_preview/bosque_exterior.gdshader")
	exterior.set_shader_parameter("silk",_tex("vestido_albedo.png"))
	exterior.set_shader_parameter("leaf_glow",_tex("vestido_glow.png"))
	var nocturne := exterior.duplicate() as ShaderMaterial
	nocturne.set_shader_parameter("tone",.71)
	var drape := ShaderMaterial.new()
	drape.shader = preload("res://elf_preview/velo_savia.gdshader")
	flounce.albedo_color = Color(0.695, 0.845, 0.72, 0.75)
	var leaves := _metallic(Color("#587e43"), 0.32, 0.36, 0.013, 0.15)
	var thread := _metallic(Color("#9fb87c"), 0.28, 0.38, 0.015, 0.34)
	var binding := _metallic(Color("#cfad72"), 0.43, 0.34, 0.011)
	var count := 0
	var extras := 0
	for child in raiz.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.name == "vestido":
			mi.material_override = falda
			count += 1
		elif mi.name == "manga_L" or mi.name == "manga_R":
			mi.material_override = mangas
			count += 1
		elif String(mi.name).begins_with("volante_"):
			mi.material_override = flounce
			extras += 1
		elif String(mi.name).begins_with("vestido_exterior_"):
			mi.material_override = nocturne if String(mi.name).begins_with("vestido_exterior_3") else exterior
			extras += 1
		elif String(mi.name).begins_with("velo_savia_"):
			mi.material_override = drape
			extras += 1
		elif mi.name == "bordado_hojas":
			mi.material_override = leaves
			extras += 1
		elif mi.name == "bordado_nervios":
			mi.material_override = thread
			extras += 1
		elif mi.name == "canto_escote":
			mi.material_override = binding
			extras += 1
	assert(extras == 15, "Argentum III: no se encontraron los apliques y volantes")
	assert(count == 3, "Argentum: no se encontraron el vestido y las dos mangas")
	print("ARGENTUM: materiales en ", count, " piezas; armadura no cargada.")

static func capa_exterior(raiz: Node, index: int, activa: bool) -> void:
	for look in [2,3]:
		for side in ["L","R"]:
			var n:=raiz.find_child("vestido_exterior_%d_%s" % [look,side],true,false) as MeshInstance3D
			var tab:=raiz.find_child("vestido_exterior_%d_%s_tirante" % [look,side],true,false) as MeshInstance3D
			if n!=null: n.visible= (activa and index+1==look)
			if tab!=null: tab.visible=(activa and index+1==look)


static func estilo(raiz: Node, index: int) -> void:
	var local_look := clampi(index,0,2)
	var panel := raiz.find_child("velo_savia_L",true,false) as MeshInstance3D
	var chiffon := raiz.find_child("volante_L",true,false) as MeshInstance3D
	var trim := raiz.find_child("canto_escote",true,false) as MeshInstance3D
	capa_exterior(raiz,local_look,true)
	if panel != null:
		var pm := panel.material_override as ShaderMaterial
		pm.set_shader_parameter("sage",[Color("#9eb49c"),Color("#6b8c6b"),Color("#3a6c4a")][local_look])
		pm.set_shader_parameter("inner_sage",[Color("#c1cdb3"),Color("#92ad87"),Color("#6b976e")][local_look])
		pm.set_shader_parameter("depth_tint",[1.08,1.0,.73][local_look])
	if chiffon != null: (chiffon.material_override as StandardMaterial3D).albedo_color = [Color("#daeedac0"),Color("#b1d8b8bf"),Color("#77ae83c4")][local_look]
	if trim != null: (trim.material_override as ShaderMaterial).set_shader_parameter("metal_tint",[Color("#e4d7b6"),Color("#cfad72"),Color("#dbb66a")][local_look])
	print("ARGENTUM XXIV look: ",["Pearl & Sage","Ivory & Forest","Deep Forest"][local_look])


# Only the gown skin uses this body visibility mask. It leaves the imported rig and
# original meshes on disk untouched. Ankle/foot geometry hidden under the long hem
# is excluded from drawing so it cannot poke through when the cloth settles.
static func ocultar_pies(raiz: Node) -> void:
	var mi := raiz.find_child("cuerpo", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null or mi.mesh.get_blend_shape_count() != 0:
		return
	var src := mi.mesh
	var dst := ArrayMesh.new()
	var removed := 0
	for k in src.get_surface_count():
		var a := src.surface_get_arrays(k)
		var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for q in range(0, ix.size(), 3):
			var tri_center := (pts[ix[q]] + pts[ix[q+1]] + pts[ix[q+2]]) / 3.0
			if tri_center.y < -1.766 and absf(tri_center.x) < 0.32:
				removed += 1
			else:
				keep.append(ix[q]); keep.append(ix[q+1]); keep.append(ix[q+2])
		if not keep.is_empty():
			a[Mesh.ARRAY_INDEX] = keep
			dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, src.surface_get_format(k) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
			dst.surface_set_material(dst.get_surface_count()-1, src.surface_get_material(k))
	if removed > 0 and dst.get_surface_count() == src.get_surface_count():
		mi.mesh = dst
		print("ARGENTUM: ocultadas ", removed, " caras bajo el dobladillo.")
