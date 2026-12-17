## Vuelca la malla de la cara para tools/paint_elf_face.py.
##   <godot> --headless --path . --script res://tools/dump_elf_face.gd
extends SceneTree
func _initialize():
	var m = load("res://assets/elf_hero/elfo.glb").instantiate()
	var mi = m.find_child("elf_body_armored", true, false)
	var ar = mi.mesh.surface_get_arrays(0)
	var mat = mi.mesh.surface_get_material(0)
	var d := {"v": [], "uv": [], "ix": Array(ar[Mesh.ARRAY_INDEX]), "tex": mat.albedo_texture.resource_path, "size": [mat.albedo_texture.get_width(), mat.albedo_texture.get_height()], "color": str(mat.albedo_color)}
	for p in ar[Mesh.ARRAY_VERTEX]:
		d.v.append([p.x, p.y, p.z])
	for p in ar[Mesh.ARRAY_TEX_UV]:
		d.uv.append([p.x, p.y])
	FileAccess.open("user://face_mesh.json", FileAccess.WRITE).store_string(JSON.stringify(d))
	print("MALLA ", ProjectSettings.globalize_path("user://face_mesh.json"))
	quit()
