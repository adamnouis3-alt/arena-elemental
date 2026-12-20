extends RefCounted
## Material-only repaint. Existing UVs, skins and collision meshes are reused.
const ROOT := "res://assets/aurora_horse_playtest/cc0_steel/"
const ZONES := ["torso", "brazos", "piernas", "botas"]

static func maps(path: String, normal := false) -> Texture2D:
	if ResourceLoader.exists(path, "Texture2D"):
		var imported := load(path) as Texture2D
		if imported != null: return imported
	if not FileAccess.file_exists(path): return null
	var pixels := Image.load_from_file(path)
	if pixels == null or pixels.is_empty(): return null
	pixels.generate_mipmaps(normal)
	# Keep this optional overlay compact in GPU memory on a clean checkout.
	if DisplayServer.get_name() != "headless":
		pixels.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_NORMAL if normal else Image.COMPRESS_SOURCE_GENERIC)
	return ImageTexture.create_from_image(pixels)

static func apply(skin: Skeleton3D) -> int:
	var materials := {}
	# Do not leave a partly painted outfit if a texture is unavailable.
	for key in ZONES:
		var color_map := maps(ROOT + key + "_color.webp")
		var orm := maps(ROOT + key + "_orm.webp")
		var grain := maps(ROOT + key + "_normal.webp", true)
		if color_map == null or orm == null or grain == null:
			push_warning("Aurora’s CC0 satin steel maps are incomplete: using the original finish.")
			return 0
		var m := ORMMaterial3D.new()
		m.resource_name = "Aurora · CC0 satin sapphire / " + key
		m.albedo_texture = color_map
		m.orm_texture = orm
		m.normal_enabled = true
		m.normal_texture = grain
		m.normal_scale = .68
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.anisotropy_enabled = true
		m.anisotropy = .21
		materials[key] = m
	var fingers: Array[StandardMaterial3D] = []
	var grain_small := maps(ROOT + "source/Metal032_1K-JPG_NormalGL.jpg", true)
	for tone in [Color("#567aa6"), Color("#7794b7"), Color("#a6b8cd")]:
		var m := StandardMaterial3D.new()
		m.resource_name = "Aurora · satin articulated knuckle"
		m.albedo_color = tone
		m.metallic = .80
		m.roughness = .42
		m.normal_enabled = grain_small != null
		m.normal_texture = grain_small
		m.normal_scale = .12
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 18.
		fingers.append(m)
	var changed := 0
	for piece in skin.get_children():
		var mesh := piece as MeshInstance3D
		if mesh == null: continue
		var key := String(mesh.name)
		if materials.has(key):
			var old := mesh.get_active_material(0) as BaseMaterial3D
			if old != null: materials[key].cull_mode = old.cull_mode
			mesh.material_override = materials[key]
			changed += 1
		elif key.begins_with("placa_"):
			var old := mesh.get_active_material(0)
			var order := clampi(String(old.resource_name).get_slice(" / ", 2).to_int(), 0, 2) if old != null else 0
			mesh.material_override = fingers[order]
			changed += 1
	print("AURORA_SAPPHIRE_CC0 ", changed, " shells and finger plates")
	return changed
