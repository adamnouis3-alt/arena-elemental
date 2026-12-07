## Bakes the AI horse (a fitted GLB from Blender, see scripts/game/horse_mesh.gd) into
## res://assets/caballo/caballo_body.res: skinned to oath_horse.gd's bones, region tags in COLOR.
##   ./godot-check --script res://tools/bake_horse_mesh.gd -- /path/to/horse_fit.glb
extends SceneTree

const HM := preload("res://scripts/game/horse_mesh.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("usage: -- <fitted horse .glb>")
		quit(1)
		return
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(args[0], state) != OK:
		printerr("cannot read ", args[0])
		quit(1)
		return
	var scene := doc.generate_scene(state)
	var found: Array = scene.find_children("*", "MeshInstance3D", true, false)
	var mi := found[0] as MeshInstance3D
	if mi.transform != Transform3D.IDENTITY:
		print("note: node transform ", mi.transform)
	var st := SurfaceTool.new()
	st.create_from(mi.mesh, 0)
	st.index() # the glTF import leaves every triangle's corners apart
	var mesh := st.commit()
	var t0 := Time.get_ticks_msec()
	var baked := HM.bake(mesh)
	print("baked %d verts, %d triangles (of %d) in %d ms, aabb %s" % [baked.surface_get_array_len(0), baked.surface_get_array_index_len(0) / 3, mesh.surface_get_array_index_len(0) / 3, Time.get_ticks_msec() - t0, baked.get_aabb()])
	var err := ResourceSaver.save(baked, HM.BODY, ResourceSaver.FLAG_COMPRESS)
	print("saved ", HM.BODY, " err ", err)
	scene.free()
	quit(0 if err == OK else 1)
