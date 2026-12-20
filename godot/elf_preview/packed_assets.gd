extends RefCounted
## Editor previews import the source GLB exactly as authored; the local
## installed game reads the equivalent imported resources inside its pack.
static func scene(path: String) -> Node3D:
	if not OS.has_feature("editor") and ResourceLoader.exists(path, "PackedScene"):
		var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
		if packed != null: return packed.instantiate() as Node3D
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path),state) != OK: return null
	return doc.generate_scene(state) as Node3D

static func texture(path: String, mipmaps: bool = true) -> Texture2D:
	if not OS.has_feature("editor") and ResourceLoader.exists(path, "Texture2D"):
		return ResourceLoader.load(path, "Texture2D") as Texture2D
	var im := Image.load_from_file(ProjectSettings.globalize_path(path))
	if im == null or im.is_empty():
		push_error("Missing elf texture: " + path)
		return null
	if mipmaps and not im.has_mipmaps(): im.generate_mipmaps()
	return ImageTexture.create_from_image(im)
