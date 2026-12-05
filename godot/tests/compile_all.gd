## Compile every script under res://scripts and res://tests:  ./godot-check --script res://tests/compile_all.gd
extends SceneTree


func _init() -> void:
	var bad := 0
	var n := 0
	for root in ["res://scripts", "res://tests"]:
		for path in _walk(root):
			n += 1
			var s = load(path)
			if s == null or not s.can_instantiate():
				bad += 1
				printerr("COMPILE FAIL: ", path)
	print("compiled %d scripts, %d failed" % [n, bad])
	quit(1 if bad else 0)


func _walk(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_walk(dir + "/" + d))
	return out
