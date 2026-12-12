## Writes what tools/blender/horse_paint.py paints the horse's coats from: the baked hide (positions, normals,
## UVs, region tags), every coat's colours and markings (oath_horse.gd scheme()) and the head's landmarks.
##   ./godot-check --script res://tools/dump_horse_paint.gd -- /path/to/horse.json
extends SceneTree
const HM := preload("res://scripts/game/horse_mesh.gd")
const OH := preload("res://scripts/game/oath_horse.gd")
func _init() -> void:
	var a := (load(HM.BODY) as ArrayMesh).surface_get_arrays(0)
	var out := {"v": [], "n": [], "uv": [], "tag": [], "idx": Array(a[Mesh.ARRAY_INDEX])}
	for p in a[Mesh.ARRAY_VERTEX]: out.v.append([p.x, p.y, p.z])
	for p in a[Mesh.ARRAY_NORMAL]: out.n.append([p.x, p.y, p.z])
	for p in a[Mesh.ARRAY_TEX_UV]: out.uv.append([p.x, p.y])
	for c in a[Mesh.ARRAY_COLOR]: out.tag.append([c.r, c.g, c.b])
	var coats := {}
	for name in OH.COATS + ["sombra"]:
		var s: Dictionary = OH.scheme(name)
		var d := {}
		for k in s:
			var val = s[k]
			d[k] = [val.r, val.g, val.b] if val is Color else val
		coats[name] = d
	out["coats"] = coats
	out["order"] = OH.COATS + ["sombra"] # the atlas tiles (horse_mesh.gd coat_mesh())
	out["white_hair"] = [OH.WHITE_HAIR.r, OH.WHITE_HAIR.g, OH.WHITE_HAIR.b]
	var lm := {}
	var pts := {"MUZZLE": HM.MUZZLE, "EYE": HM.EYE, "FOREHEAD": HM.FOREHEAD, "POLL": HM.POLL, "NECK_BASE": HM.NECK_BASE, "DOCK": HM.DOCK, "TAIL_END": HM.TAIL_END}
	for k in pts:
		var p: Vector3 = pts[k]
		lm[k] = [p.x, p.y, p.z]
	out["lm"] = lm
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit(0)
