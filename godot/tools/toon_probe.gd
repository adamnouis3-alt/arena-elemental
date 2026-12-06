## Banco de pruebas visual del toon (no es un test): fila de arriba StandardMaterial3D, fila de abajo convertida.
## Uso: Godot --path . --rendering-driver opengl3 --script res://tools/toon_probe.gd -- out=C:/ruta/probe.png
extends SceneTree

const Toon := preload("res://scripts/game/toon_kit.gd")
var out := "user://probe.png"
var _f := 0
var conv


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	root.size = Vector2i(1200, 600)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#9fd2ff")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b8d8ff")
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.5, 9), Vector3(0, 0.6, 0))
	var top := Node3D.new()
	var bot := Node3D.new()
	root.add_child(top)
	root.add_child(bot)
	for row in [[top, 2.0], [bot, -0.6]]:
		var par: Node3D = row[0]
		var y: float = row[1]
		# 1 caja roja
		var b := MeshInstance3D.new()
		b.mesh = BoxMesh.new()
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("#d84a4a")
		b.material_override = m
		b.position = Vector3(-4, y, 0)
		par.add_child(b)
		# 2 esfera piel
		var s := MeshInstance3D.new()
		s.mesh = SphereMesh.new()
		var m2 := StandardMaterial3D.new()
		m2.albedo_color = Color("#f2d6c0")
		s.material_override = m2
		s.position = Vector3(-1.6, y, 0)
		par.add_child(s)
		# 3 multimesh con color por instancia (como los árboles)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = SphereMesh.new()
		mm.instance_count = 2
		mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.6), Vector3(0, 0, 0)))
		mm.set_instance_transform(1, Transform3D(Basis.from_scale(Vector3.ONE * 0.6), Vector3(0.9, 0, 0)))
		mm.set_instance_color(0, Color("#3a9a3a"))
		mm.set_instance_color(1, Color("#2a6a2a"))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var m3 := StandardMaterial3D.new()
		m3.vertex_color_use_as_albedo = true
		mmi.material_override = m3
		mmi.position = Vector3(0.6, y, 0)
		par.add_child(mmi)
		# 4 cápsula oscura (abrigo)
		var c := MeshInstance3D.new()
		c.mesh = CapsuleMesh.new()
		var m4 := StandardMaterial3D.new()
		m4.albedo_color = Color("#232838")
		c.material_override = m4
		c.position = Vector3(3.6, y, 0)
		par.add_child(c)
	conv = Toon.Converter.new()
	root.add_child(conv)
	conv.convert_tree(bot)


func _process(_dt: float) -> bool:
	_f += 1
	if _f == 20:
		root.get_texture().get_image().save_png(out)
		print("PROBE: ", out)
		return true
	return false
