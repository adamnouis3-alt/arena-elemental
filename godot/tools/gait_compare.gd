## Comparación de andares del guerrero elfo (no es un test): a la izquierda los clips de antes (zancada procedural),
## a la derecha los de captura de movimiento (elf_run.gd, assets/anim/elf_gait.res). Los dos avanzan por el suelo a
## la velocidad del juego, así se ve si patinan los pies.
##   <godot> --path . --script res://tools/gait_compare.gd
## Teclas: 1 andar · 2 trotar · 3 carrera de los PNJ · 4 a tope con espada · 5 a tope sin espada · Espacio pausa ·
## +/- velocidad (cámara lenta) · arrastrar con el ratón gira la cámara · rueda acerca.
extends SceneTree

const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const Run := preload("res://scripts/game/elf_run.gd")
const Joints := preload("res://scripts/game/elf_joints.gd")
## [nombre, clip, m/s del juego, espada en la mano invertida]
const GAITS := [["Andar", "stride", 1.15, false], ["Trotar", "jog", 5.4, true], ["Carrera (PNJ)", "run", 8.0, true],
	["A tope con espada", "sprint_all", 12.5, true], ["A tope sin espada", "sprint_free_all", 12.5, false]]

var elves: Array = [] # [elfo, prefijo de clip]
var cam: Camera3D
var label: Label
var gait := 1
var rate := 1.0
var stopped := false
var dist := 0.0
var yaw := 0.8
var pitch := 0.12
var zoom := 6.5
var drag := false


func _initialize() -> void:
	root.size = Vector2i(1400, 820)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.58, 0.68)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 4000)
	floor_.mesh = pm
	var mat := StandardMaterial3D.new()
	var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	img.set_pixel(0, 0, Color(0.42, 0.46, 0.4)); img.set_pixel(1, 1, Color(0.42, 0.46, 0.4))
	img.set_pixel(1, 0, Color(0.55, 0.6, 0.52)); img.set_pixel(0, 1, Color(0.55, 0.6, 0.52))
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_scale = Vector3(6, 2000, 1) # casillas de 1 m
	floor_.material_override = mat
	floor_.position.z = 1900
	root.add_child(floor_)
	cam = Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.current = true
	# de antes: los clips sin captura, con otro nombre (el recurso de animación lo comparten todos los elfos)
	var e := ElfSkin.new()
	root.add_child(e)
	e.build("oro")
	var lib: AnimationLibrary = e.ap.get_animation_library(e.ap.get_animation_library_list()[0])
	Run.mocap_on = false
	for c in ["jog", "run", "sprint_armed", "sprint_free"]:
		lib.add_animation("old_" + c, Run.build(e.skel, e.ap, Run.STYLE.merged(Run.EXTRA)[c]))
	Run.mocap_on = true
	Joints.make(e.ap, e.skel, "walk_glb", "old_stride", Joints.WALK_ALL)
	Joints.make(e.ap, e.skel, "old_sprint_armed", "old_sprint_all", Joints.RUN_ARMED)
	Joints.make(e.ap, e.skel, "old_sprint_free", "old_sprint_free_all", Joints.RUN_FREE)
	for c in ["old_jog", "old_run", "old_stride", "old_sprint_all", "old_sprint_free_all"]:
		e.ap.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	elves.append([e, "old_"])
	var n := ElfSkin.new()
	root.add_child(n)
	n.build("oro")
	elves.append([n, ""])
	var ui := CanvasLayer.new()
	root.add_child(ui)
	label = Label.new()
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	ui.add_child(label)
	_select(1)
	root.window_input.connect(_input_event)


func _select(i: int) -> void:
	gait = i
	for pair in elves:
		var e = pair[0]
		var clip: String = pair[1] + String(GAITS[i][1])
		e.cur = clip
		e.ap.play(clip, 0.0)
		e.ap.seek(0.0, true)


## m/s a los que el clip avanza a velocidad 1, como elf_skin.gd anim
func _nat(clip: String) -> float:
	return {"stride": ElfSkin.WALK, "jog": ElfSkin.JOG, "run": ElfSkin.RUN, "sprint_all": ElfSkin.SPRINT, "sprint_free_all": ElfSkin.SPRINT}[clip]


func _process(dt: float) -> bool:
	var g: Array = GAITS[gait]
	var step := 0.0 if stopped else dt * rate
	var speed: float = g[2]
	dist += speed * step
	for i in elves.size():
		var e = elves[i][0]
		e.position = Vector3(-1.2 if i == 0 else 1.2, 0, dist)
		e.ap.speed_scale = speed / ElfSkin.SCALE / _nat(String(g[1]))
		e.ap.advance(step)
		var armed: bool = g[3]
		e._carry(false, 0.0 if armed else 1.0)
		if armed:
			e._sword_in_hand(1.0)
		if e._swan:
			e._swan.visible = armed
			e._swan_b.visible = not armed
			e._swan_sc.show()
	var look := Vector3(0, 1.0, dist)
	cam.position = look + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * zoom
	cam.look_at(look)
	label.text = "IZQUIERDA: antes (procedural)    DERECHA: captura de movimiento (Quaternius UAL, CC0)\n%s · %.1f m/s · velocidad %.2f×%s\n1 andar · 2 trotar · 3 carrera PNJ · 4 a tope con espada · 5 sin espada · Espacio pausa · +/- cámara lenta · arrastrar gira · rueda acerca" % [g[0], speed, rate, "  (PAUSA)" if stopped else ""]
	return false


func _input_event(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode >= KEY_1 and ev.keycode < KEY_1 + GAITS.size():
			_select(ev.keycode - KEY_1)
		elif ev.keycode == KEY_SPACE:
			stopped = not stopped
		elif ev.keycode == KEY_EQUAL or ev.keycode == KEY_KP_ADD or ev.keycode == KEY_PLUS:
			rate = minf(1.0, rate * 2.0)
		elif ev.keycode == KEY_MINUS or ev.keycode == KEY_KP_SUBTRACT:
			rate = maxf(0.0625, rate * 0.5)
		elif ev.keycode == KEY_ESCAPE:
			quit()
	elif ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_LEFT or ev.button_index == MOUSE_BUTTON_RIGHT:
			drag = ev.pressed
		elif ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
			zoom = maxf(2.0, zoom * 0.9)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
			zoom = minf(20.0, zoom * 1.1)
	elif ev is InputEventMouseMotion and drag:
		yaw -= ev.relative.x * 0.01
		pitch = clampf(pitch + ev.relative.y * 0.005, -0.3, 1.2)
