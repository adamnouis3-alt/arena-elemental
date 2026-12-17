## Visor: el elfo en reposo (clip "idle") con la armadura nueva (elfo_hy.glb). No es parte del juego.
## Arrastrar con el ratón gira, rueda acerca, A cambia armadura nueva / vieja, Y quita o pone el yelmo, Espacio pausa.
##   <godot> --path . --script res://tools/visor_idle_hy.gd            (-- /ruta.png para una foto y salir)
extends SceneTree

const ElfSkin := preload("res://scripts/game/elf_skin.gd")
var elf
var cam: Camera3D
var label: Label
var yaw := 20.0
var pitch := -6.0
var dist := 3.6
var drag := false
var hy := true
var helm := true
var shot := ""
var _f := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		shot = args[0]
	root.title = "Elfo en reposo · armadura nueva"
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.21, 0.23)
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
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(8, 8)
	floor.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.32, 0.33, 0.35)
	floor.material_override = fm
	root.add_child(floor)
	cam = Camera3D.new()
	cam.fov = 35
	root.add_child(cam)
	var ui := CanvasLayer.new()
	root.add_child(ui)
	label = Label.new()
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 18)
	ui.add_child(label)
	_spawn()


func _spawn() -> void:
	if elf != null:
		elf.queue_free()
	ElfSkin.armor_hy = hy
	ElfSkin.helmet = helm
	elf = ElfSkin.new()
	root.add_child(elf)
	elf.build("")
	elf.ap.play("idle")
	label.text = "Reposo (idle) · armadura %s · yelmo %s\nArrastrar: girar · Rueda: zoom · A: armadura · Y: yelmo · Espacio: pausa" % [
		"NUEVA" if hy else "vieja", "sí" if helm else "no"]


func _place() -> void:
	var c := Vector3(0, 1.0, 0)
	var d := Vector3(sin(deg_to_rad(yaw)) * cos(deg_to_rad(pitch)), sin(deg_to_rad(-pitch)), cos(deg_to_rad(yaw)) * cos(deg_to_rad(pitch)))
	cam.position = c + d * dist
	cam.look_at(c)


func _input_event(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT or e.button_index == MOUSE_BUTTON_RIGHT:
			drag = e.pressed
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			dist = maxf(1.2, dist * 0.9)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			dist = minf(9.0, dist * 1.1)
	elif e is InputEventMouseMotion and drag:
		yaw -= e.relative.x * 0.4
		pitch = clampf(pitch + e.relative.y * 0.3, -60, 40)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_A:
				hy = not hy
				_spawn()
			KEY_Y:
				helm = not helm
				_spawn()
			KEY_SPACE:
				elf.ap.speed_scale = 0.0 if elf.ap.speed_scale > 0 else 1.0


func _process(_dt: float) -> bool:
	_f += 1
	if _f == 1:
		root.window_input.connect(_input_event)
	if elf.ap.current_animation != "idle":
		elf.ap.play("idle")
	_place()
	if shot != "" and _f == 90:
		root.get_viewport().get_texture().get_image().save_png(shot)
		return true
	return false
