## Fotos del elfo con la armadura nueva (elfo_hy.glb) junto a la de antes, en reposo y en varios clips. No es un test.
##   <godot> --path . --rendering-driver opengl3 --resolution 1600x900 --script res://tools/shot_armadura_hy.gd -- /ruta/salida
extends SceneTree

const ElfSkin := preload("res://scripts/game/elf_skin.gd")
var out := "/tmp"
var elves: Array = []
var cam: Camera3D
var _f := 0
var _shots := []  # [fotograma, clip o "", ángulo de cámara, nombre]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.22, 0.23, 0.25)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.57, 0.6)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 200, 0)
	fill.light_energy = 0.6
	root.add_child(fill)
	for i in 2:
		ElfSkin.armor_hy = i == 1
		var e = ElfSkin.new()
		root.add_child(e)
		e.build("")
		e.position = Vector3(-0.6 + 1.2 * i, 0, 0)
		elves.append(e)
	cam = Camera3D.new()
	cam.fov = 30
	root.add_child(cam)
	_shots = [[20, "", 0.0, "frente"], [40, "", 180.0, "espalda"], [60, "", 35.0, "tresc"]]
	var names: PackedStringArray = elves[1].ap.get_animation_list()
	print("CLIPS ", names)
	var k := 80
	for want in ["attack", "slash", "guard", "run", "sprint", "walk"]:
		for n in names:
			if String(n).to_lower().contains(want):
				_shots.append([k, String(n), 30.0, String(n).replace("/", "_")])
				k += 25
				break


func _place(deg: float) -> void:
	var d := Vector3(sin(deg_to_rad(deg)), 0, cos(deg_to_rad(deg)))
	cam.position = Vector3(0, 1.05, 0) + d * 6.2
	cam.look_at(Vector3(0, 0.95, 0))


func _process(_dt: float) -> bool:
	_f += 1
	for s in _shots:
		if _f == s[0] - 12 and s[1] != "":
			for e in elves:
				e.ap.play(s[1])
				e.ap.seek(0.35, true)
				e.ap.pause()
		if _f == s[0] - 2:
			_place(s[2])
		if _f == s[0]:
			var img := root.get_viewport().get_texture().get_image()
			img.save_png("%s/hy_%s.png" % [out, s[3]])
			print("FOTO ", s[3])
	return _f > (_shots[-1][0] as int) + 2
