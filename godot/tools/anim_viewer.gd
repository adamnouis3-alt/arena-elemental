## Visor de animaciones del elfo (no es parte del juego): botones para cada andar y carrera, suelo que avanza a la velocidad
## del clip (si el pie resbala se ve), arrastrar para girar la cámara, rueda para acercar, Espacio para pausar.
##   <godot> --path . --script res://tools/anim_viewer.gd
extends SceneTree

const ES := preload("res://scripts/game/elf_skin.gd")
const Run := preload("res://scripts/game/elf_run.gd")
const Joints := preload("res://scripts/game/elf_joints.gd")
## variantes de articulación (elf_joints.gd): cadera, brazos y cabeza, o todo
## [botón, clip, m/s a los que avanza a velocidad 1 (espacio del modelo), espada del revés]
## [botón, clip, m/s a velocidad 1, espada del revés, velocidad elegida, espada envainada]
const CLIPS := [
	["Run with sword (new)", "sprint_all", 12.5, true, 0.85, false],
	["Run without sword (new)", "sprint_free_all", 12.5, false, 0.85, true],
	["Run before", "run_all", 12.5, true, 0.85, false],
]
const RUN_BEFORE := {"tw": 8.0, "ctw": 9.0, "roll": 5.0, "sway": 0.025, "bob": 0.035, "armL": 15.0, "armR": 12.0, "elbow": 25.0, "nod": 5.0}
const TURNS := ["Off (treadmill)", "Natural: planted feet, real steps (now in game)", "Before: spins fast, feet drag"]
const Sim := preload("res://scripts/sim/player_sim.gd")
const Feet := preload("res://scripts/game/elf_feet.gd")
## recorrido de la prueba de giro: [segundos, rumbo en grados]
const PATH_ := [[2.0, 0.0], [2.0, 90.0], [2.0, 0.0], [2.5, 180.0], [2.5, 0.0], [1.0, -90.0], [1.0, 90.0], [2.0, 0.0]]

var s
var cam: Camera3D
var floor_mat: ShaderMaterial
var info: Label
var cur := 0
var speed := 1.0
var held := false
var yaw := PI * 0.5
var pitch := 0.12
var dist := 4.2
var off := 0.0
var _built := false
var turn := 0
var floor_node: MeshInstance3D
var at := Vector3.ZERO
var head_way := 0.0 # rumbo de la marcha
var yb := Vector2.ZERO # [rumbo, velocidad angular] de cuerpo, pecho y cabeza
var t_path := 0.0
var lean_st := {}
var turn_btn: Button
var slider: HSlider
var feet := Feet.new()
var lead := Vector2.ZERO # hombros y cabeza


func _initialize() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.45, 0.5, 0.56)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.72, 0.78)
	env.environment = e
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 0.7, 0)
	sun.shadow_enabled = true
	w.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	fl.mesh = pm
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nuniform vec2 off;\nvarying vec3 p;\nvoid vertex(){p = VERTEX;}\nvoid fragment(){vec2 c = floor((p.xz + off) * 2.0); float k = mod(c.x + c.y, 2.0); ALBEDO = mix(vec3(0.22), vec3(0.34), k); ROUGHNESS = 1.0;}"
	floor_mat = ShaderMaterial.new()
	floor_mat.shader = sh
	fl.material_override = floor_mat
	floor_node = fl
	w.add_child(fl)
	cam = Camera3D.new()
	cam.fov = 40
	w.add_child(cam)
	ES.choice() # tu yelmo, como en el juego
	s = ES.new()
	w.add_child(s)
	s.build("oro")
	s._show("elf_sword", false) # en el juego lleva la espada de cisne, no la del GLB
	s._show("elf_scabbard", false)
	Joints.make(s.ap, s.skel, "sprint", "run_all", RUN_BEFORE)
	s.skel.reset_bone_poses()
	_ui()


func _ui() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var box := VBoxContainer.new()
	box.position = Vector2(16, 16)
	layer.add_child(box)
	for i in CLIPS.size():
		var b := Button.new()
		b.text = "%d  %s" % [i + 1, CLIPS[i][0]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_pick.bind(i))
		box.add_child(b)
	turn_btn = Button.new()
	turn_btn.text = "T  Turning: " + TURNS[0]
	turn_btn.focus_mode = Control.FOCUS_NONE
	turn_btn.pressed.connect(_next_turn)
	box.add_child(turn_btn)
	var sl := HSlider.new()
	slider = sl
	sl.min_value = 0.2
	sl.max_value = 3.0
	sl.step = 0.05
	sl.value = 1.0
	sl.custom_minimum_size = Vector2(260, 24)
	sl.focus_mode = Control.FOCUS_NONE
	sl.value_changed.connect(func(v): speed = v)
	box.add_child(sl)
	info = Label.new()
	info.add_theme_constant_override("outline_size", 6)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	box.add_child(info)


func _pick(i: int) -> void:
	cur = i
	if slider:
		slider.value = CLIPS[i][4]
	s.ap.play(CLIPS[i][1], 0.2)


func _process(dt: float) -> bool:
	if not _built:
		_built = true
		_pick(0)
		root.window_input.connect(_on_input)
	var c: Array = CLIPS[cur]
	var step := 0.0 if held else dt * speed
	s.ap.speed_scale = 1.0
	s.ap.advance(step)
	# la espada, en la mano como en el juego
	var turnw := 0.0 if c[3] else 1.0
	if not bool(c[5]): # sin espada la mano queda como en el clip
		s._carry(false, turnw)
		s._sword_in_hand(1.0 - turnw)
	var stowed: bool = c[5]
	if s._swan:
		s._swan.visible = not stowed
		if s._swan_b:
			s._swan_b.visible = stowed
			s._swan_sc.visible = true
	var mps: float = float(c[2]) * ES.SCALE # por velocidad 1: step ya lleva la del deslizador
	if turn == 0:
		off = fposmod(off + mps * step, 1.0)
		floor_mat.set_shader_parameter("off", Vector2(0.0, off))
		s.transform = Transform3D.IDENTITY
		floor_node.position = Vector3.ZERO
		at = Vector3.ZERO
	else:
		_turning(mps, step)
	info.text = "speed x%.2f  =  %.1f m/s%s\ndrag: turn camera · wheel: zoom · Space: pause · 1-3: pick · T: turning" % [speed, mps * speed, "  (paused)" if held else ""]
	var look := at + Vector3(0, 0.95, 0)
	cam.position = look + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.look_at(look, Vector3.UP)
	return false


func _next_turn() -> void:
	turn = (turn + 1) % TURNS.size()
	turn_btn.text = "T  Turning: " + TURNS[turn]
	at = Vector3.ZERO
	t_path = 0.0
	head_way = 0.0
	yb = Vector2.ZERO
	lead = Vector2.ZERO
	feet.reset()
	if turn != 0:
		pitch = 0.45
		dist = 6.0
		yaw = PI * 0.8


## Muelle crítico sobre un ángulo: x = [ángulo, velocidad].
func _spring(x: Vector2, to: float, k: float, dt: float) -> Vector2:
	var d := wrapf(x.x - to, -PI, PI)
	var tmp := (x.y + k * d) * dt
	var e := exp(-k * dt)
	return Vector2(to + (d + tmp) * e, (x.y - k * tmp) * e)


## Recorre el camino de prueba: el rumbo gira hacia donde toca, y cuerpo, pecho y cabeza lo siguen según el estilo.
func _turning(mps: float, dt: float) -> void:
	if dt <= 0.0:
		return
	t_path += dt
	var total := 0.0
	for p in PATH_:
		total += float(p[0])
	var t := fmod(t_path, total)
	var want := 0.0
	for p in PATH_:
		if t < float(p[0]):
			want = deg_to_rad(float(p[1]))
			break
		t -= float(p[0])
	var fast := mps > 5.0
	var new := turn == 1
	var rate := (Sim.TURN_RATE_RUN if fast else Sim.TURN_RATE) if new else (5.5 if fast else 8.0)
	var d := wrapf(want - head_way, -PI, PI)
	var turned := clampf(d, -rate * dt, rate * dt)
	head_way += turned
	var v := mps * (1.0 - (Sim.TURN_SLOW if new else 0.55) * smoothstep(PI / 3.0, PI, absf(wrapf(want - yb.x, -PI, PI))))
	at += Vector3(sin(head_way), 0, cos(head_way)) * v * dt
	yb = _spring(yb, head_way, Sim.BODY_SPRING if new else 7.0, dt)
	var tilt: Vector2 = Run.lean(lean_st, v, yb.y, dt, true)
	s.transform = Transform3D(Basis(Vector3.UP, yb.x) * Basis.from_euler(Vector3(tilt.x, 0.0, tilt.y)), at)
	var k := minf(1.0, dt * 11.0) # como en el juego: la cabeza mira a donde va, luego los hombros
	lead.x = lerpf(lead.x, clampf(wrapf(head_way - yb.x, -PI, PI), -0.6, 0.6), k)
	lead.y = lerpf(lead.y, clampf(wrapf(want - head_way, -PI, PI), -0.8, 0.8), k)
	s._turn_bone("Chest", Vector3.UP, lead.x)
	s._turn_bone("Neck", Vector3.UP, lead.y * 0.45)
	s._turn_bone("Head", Vector3.UP, lead.y * 0.55)
	if new:
		feet.apply(s.skel, dt)
	floor_node.position = Vector3(at.x, 0, at.z)
	floor_mat.set_shader_parameter("off", Vector2(fposmod(at.x, 1.0), fposmod(at.z, 1.0)))


func _on_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and e.position.x > 340:
		yaw -= e.relative.x * 0.008
		pitch = clampf(pitch + e.relative.y * 0.006, -0.05, 1.2)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
		dist = maxf(1.5, dist * 0.9)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		dist = minf(12.0, dist * 1.1)
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_T:
			_next_turn()
			return
		if e.keycode == KEY_SPACE:
			held = not held
		elif e.keycode >= KEY_1 and e.keycode < KEY_1 + CLIPS.size():
			_pick(e.keycode - KEY_1)
