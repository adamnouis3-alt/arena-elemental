## Captura la hechicera sola (frente, perfil y espalda) con luz de estudio: <godot> --path . --script res://tools/shot_sorc.gd -- out=/ruta [coat=nombre]
extends SceneTree
var out := "/tmp"
var coat := ""
var _t := 0
var cam: Camera3D
var m: Node3D
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.substr(4)
		elif a.begins_with("coat="): coat = a.substr(5)
	root.size = Vector2i(1200, 900)
	var we := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.32, 0.34, 0.38)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.7, 0.7, 0.75); e.ambient_light_energy = 0.7
	we.environment = e; root.add_child(we)
	var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-35, 35, 0); l.light_energy = 1.4; root.add_child(l)
	m = (load("res://assets/elf_sorc/sorceress.glb") as PackedScene).instantiate(); root.add_child(m)
	if coat != "":
		var C = load("res://scripts/game/elf_coats.gd"); C.apply(m, coat)
	cam = Camera3D.new(); root.add_child(cam); cam.fov = 35
func _process(_d: float) -> bool:
	_t += 1
	var views := [[PI, "front"], [PI * 0.5, "side"], [0.0, "back"]]
	var idx := (_t - 1) / 12
	if idx < views.size() and (_t % 12 == 0 or _t == 1):
		var a: float = views[idx][0]
		cam.position = Vector3(sin(a), 1.05, cos(a)) * 4.2
		cam.look_at(Vector3(0, 0.95, 0))
	if _t % 12 == 8 and idx < views.size():
		root.get_texture().get_image().save_png("%s/sorc_%s%s.png" % [out, coat, views[idx][1]])
	if idx >= views.size(): quit()
	return false
