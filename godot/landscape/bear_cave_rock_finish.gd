extends RefCounted
## Local copy-on-first-use mipmaps: importing these broadly changes the valley's
## existing terrain materials. Native cave keeps its own modest working set.
static var _mips:Dictionary={}

static func texture_mips(source:Texture2D,cap:int=1024)->Texture2D:
	if source==null: return source
	var key:=source.get_instance_id()
	if _mips.has(key): return _mips[key]
	var img:=source.get_image()
	if img==null or img.is_empty(): return source
	if img.is_compressed() and img.decompress()!=OK: return source
	if img.has_mipmaps():
		_mips[key]=source
		return source
	if maxi(img.get_width(),img.get_height())>cap:
		var ratio:=float(cap)/float(maxi(img.get_width(),img.get_height()))
		img.resize(maxi(1,roundi(img.get_width()*ratio)),maxi(1,roundi(img.get_height()*ratio)),Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	var local:=ImageTexture.create_from_image(img)
	_mips[key]=local
	return local

static func detail()->Texture2D:
	return texture_mips(preload("res://landscape/assets/rock-micro-height.jpg"))

static func bind_vault(mat:ShaderMaterial)->void:
	mat.set_shader_parameter("stone_tex",texture_mips(preload("res://landscape/assets/cliff.jpg")))
	mat.set_shader_parameter("lichen_tex",texture_mips(preload("res://landscape/assets/hero-rock-baked_rock_moss_set_02_diff_1k.jpg")))
	mat.set_shader_parameter("stones_tex",texture_mips(preload("res://landscape/assets/ground/bank-color.jpg"),1536))
	mat.set_shader_parameter("mineral_height",detail())

static func scans(base:StandardMaterial3D)->ShaderMaterial:
	var look:=ShaderMaterial.new()
	look.shader=preload("res://landscape/bear_cave_scan.gdshader")
	var diffuse:=base.albedo_texture if base!=null else null
	var normal:=base.normal_texture if base!=null else null
	var rough:=base.roughness_texture if base!=null else null
	look.set_shader_parameter("scan_color",texture_mips(diffuse if diffuse!=null else preload("res://landscape/assets/hero-rock-baked_rock_moss_set_02_diff_1k.jpg")))
	look.set_shader_parameter("scan_normal",normal if normal!=null else preload("res://landscape/assets/hero-rock-baked_hero-rock-game-normal.png"))
	look.set_shader_parameter("scan_rough",texture_mips(rough if rough!=null else preload("res://landscape/assets/hero-rock-baked_rock_moss_set_02_rough_1k.png")))
	look.set_shader_parameter("limestone_color",texture_mips(preload("res://landscape/assets/cliff.jpg")))
	look.set_shader_parameter("mineral_height",detail())
	return look
