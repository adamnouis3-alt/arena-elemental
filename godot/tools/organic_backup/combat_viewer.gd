## Banco de pruebas de tajos. Reutiliza el cuerpo articulado y los tiempos del combate.
## Ejecutar con Godot --path godot --script res://tools/organic_backup/combat_viewer.gd.
extends SceneTree

const Hero := preload("res://tools/organic_backup/combat_elf.gd")
const ArmoredElf := preload("res://scripts/game/elf_skin.gd")
const Melee := preload("res://scripts/sim/melee.gd")
const MOVES := [
	["Tajo de derecha a izquierda", "sl", 1], ["Tajo de izquierda a derecha", "sl", -1],
	["Golpe superior desde la derecha", "ov", 1], ["Golpe superior desde la izquierda", "ov", -1],
	["Estocada desde la derecha", "pk", 1], ["Estocada desde la izquierda", "pk", -1],
]
var hero = Hero.new()
var camera: Camera3D
var status: Label
var timeline: HSlider
var attack: Dictionary
var selected := 0
var held := false
var looping := false
var guard := false
var fake_move := Vector2(-9, -9) # pruebas automáticas: movimiento forzado (x < -5 = teclado real)
var speed := 1.0
var yaw := PI + 0.35
var pitch := 0.2
var distance := 4.8
var clock := 0.0
var rest := 0.0
var weapon := "elfica"
var updating := false
var captured := true
var queued := -1
var actor_at := Vector3.ZERO
var actor_velocity := Vector3.ZERO
var jogging := false
var resume_player := false
const WALK_PACE := 1.15 # velocidades del juego (WALK_SPD, trote, RUN_SPD)
const JOG_PACE := 5.2
const SPRINT_PACE := 10.3
const TARGET_PLAYER_CLEARANCE := .43
var panel: PanelContainer
var live_hint: Label
var actor_heading := 0.0
var view_choice: OptionButton
var grip_view := false
var stance_choice: OptionButton
var stance_index := 0
const STANCES := ["Guardia media", "Guardia alta", "Guardia baja"]
const VIEWS := ["Frente", "Espalda", "Lado derecho", "Lado izquierdo", "Empuñadura"]

const PREVIEW_GAITS := ["Andar", "Trotar", "Correr con espada"]
const PREVIEW_CLIPS := ["stride", "jog", "sprint_all"]
const PREVIEW_RATES := [1.1, 1.0, .85]
const PREVIEW_STYLES := ["Equilibrado", "Pasos cortos", "Zancada larga"]
var movement_open := false
var movement_panel: PanelContainer
var movement_gait: OptionButton
var movement_style: OptionButton
var preview_speed := .8
var preview_gait := 0
var reference_elf
var world: Node3D
var target_root: Node3D

const TARGET_AT := Vector3(-.06, 0, .80)
const TARGET_RADIUS := .19
# Centro de la hoja de cisne, desde la guarda hasta la punta curva.
const BLADE_POINTS := [Vector3(0, 0, .13), Vector3(.01,-.02,.37), Vector3(.11,-.09,.65), Vector3(.28,-.17,.88)]
var target_material := StandardMaterial3D.new()
var previous_blade := PackedVector3Array()
var target_hit := false
var flash := 0.0

func _initialize() -> void:
	root.title = "Arena Elemental · Laboratorio de espada"
	root.size = Vector2i(1280, 800)
	world = Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("202b38")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b8c5dd")
	env.ambient_light_energy = 0.7
	environment.environment = env
	world.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var floor_node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	floor_node.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("46505a")
	material.roughness = 1.0
	floor_node.material_override = material
	world.add_child(floor_node)
	target_root = Node3D.new()
	world.add_child(target_root)
	_make_target(target_root)
	world.add_child(hero)
	hero.build()
	camera = Camera3D.new()
	camera.fov = 42
	world.add_child(camera)
	_ui()
	_pick(0)
	attack.t = attack.dur
	_set_capture(false)
	_view(0)
	if DisplayServer.get_name() != "headless":
		_open_movement()
	root.focus_exited.connect(func():
		resume_player = captured
		if captured:
			_set_capture(false))
	root.focus_entered.connect(func():
		if resume_player:
			resume_player = false
			_set_capture(true))
	root.window_input.connect(_input_event)

func _open_movement() -> void:
	if movement_open:
		return
	_set_capture(false)
	movement_open = true
	held = false
	panel.hide()
	target_root.hide()
	actor_velocity = Vector3.ZERO
	hero.foot_plant.reset()
	if reference_elf == null:
		reference_elf = ArmoredElf.new()
		world.add_child(reference_elf)
		reference_elf.build("oro")
		reference_elf._show("elf_sword", false)
		reference_elf._show("elf_scabbard", false)
	reference_elf.show()
	movement_panel.show()
	_select_preview_gait(preview_gait)
	yaw = .25
	pitch = .19
	distance = 5.7
	grip_view = false

func _leave_movement() -> void:
	if not movement_open:
		return
	movement_open = false
	movement_panel.hide()
	reference_elf.hide()
	target_root.show()
	hero.foot_plant.reset()
	hero.gait_speed = 0.0
	hero.gait_weight = 0.0
	_reset_player()

func _select_preview_gait(index: int) -> void:
	preview_gait = index
	movement_gait.select(index)
	movement_style.select(hero.gait_variants[index])
	hero.gait_phase = 0.0
	hero.gait_body_phase = 0.0
	hero.foot_plant.reset()
	if reference_elf != null:
		reference_elf.ap.play(PREVIEW_CLIPS[index])
		reference_elf.ap.seek(0.0, true)

func _movement_frame(dt: float) -> void:
	var step := 0.0 if held else dt * preview_speed
	var pace: float = [WALK_PACE, JOG_PACE, SPRINT_PACE][preview_gait]
	hero.position = Vector3(.92, 0, 0)
	hero.rotation.y = 0.0
	hero.update_gait(Vector3.BACK * pace, step)
	attack.t = attack.dur
	hero.animate(attack, false)
	reference_elf.position = Vector3(-.92, 0, 0)
	reference_elf.ap.advance(step * PREVIEW_RATES[preview_gait])
	var reverse := 0.0 if preview_gait > 0 else 1.0
	reference_elf._carry(false, reverse)
	reference_elf._sword_in_hand(1.0 - reverse)
	if reference_elf._swan:
		reference_elf._swan.show()
		reference_elf._swan_b.hide()
		reference_elf._swan_sc.show()
	var look := Vector3(-.24, 1.06, 0)
	camera.position = look + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	camera.look_at(look)

func _make_target(world: Node3D) -> void:
	var post := MeshInstance3D.new()
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = .065
	post_mesh.bottom_radius = .075
	post_mesh.height = 1.05
	post.mesh = post_mesh
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("443629")
	post.material_override = wood
	post.position = TARGET_AT + Vector3.UP * .525
	world.add_child(post)
	var pad := MeshInstance3D.new()
	var pad_mesh := CapsuleMesh.new()
	pad_mesh.height = 1.02
	pad_mesh.radius = TARGET_RADIUS
	pad.mesh = pad_mesh
	pad.position = TARGET_AT + Vector3.UP * 1.15
	pad.material_override = target_material
	world.add_child(pad)

func _check_target(dt: float) -> void:
	var blade := PackedVector3Array()
	for point in BLADE_POINTS:
		blade.append(hero.sword.to_global(point))
	if not held and not guard and not target_hit and Melee.phase(attack) == "rel":
		var old := previous_blade if not previous_blade.is_empty() else blade
		if String(attack.ty) == "pk" and int(attack.side) < 0:
			# La estocada desde la izquierda toca solo con la punta.
			var points := Geometry3D.get_closest_points_between_segments(old[-1], blade[-1],
				TARGET_AT + Vector3.UP * .83, TARGET_AT + Vector3.UP * 1.47)
			if points[0].distance_squared_to(points[1]) <= TARGET_RADIUS * TARGET_RADIUS:
				target_hit = true
				flash = .20
			previous_blade = blade
			_update_target_flash(dt)
			return
		for step in range(7):
			var t := float(step) / 6.0
			for i in blade.size() - 1:
				var from := old[i].lerp(blade[i], t)
				var to := old[i + 1].lerp(blade[i + 1], t)
				var points := Geometry3D.get_closest_points_between_segments(from, to,
					TARGET_AT + Vector3.UP * .83, TARGET_AT + Vector3.UP * 1.47)
				if points[0].distance_squared_to(points[1]) <= TARGET_RADIUS * TARGET_RADIUS:
					target_hit = true
					flash = .20
					break
			if target_hit:
				break
	previous_blade = blade
	_update_target_flash(dt)

func _update_target_flash(dt: float) -> void:
	flash = maxf(0.0, flash - dt)
	target_material.albedo_color = Color("bc865a").lerp(Color("fff1a7"), flash / .20)

func _button(box: Container, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	box.add_child(button)

func _ui() -> void:
	var canvas := CanvasLayer.new()
	root.add_child(canvas)
	panel = PanelContainer.new()
	panel.position = Vector2(20, 20)
	panel.custom_minimum_size = Vector2(325, 0)
	canvas.add_child(panel)
	_movement_ui(canvas)
	live_hint = Label.new()
	live_hint.position = Vector2(20, 20)
	live_hint.add_theme_constant_override("outline_size", 6)
	live_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	canvas.add_child(live_hint)
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 16)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	var title := Label.new()
	title.text = "LABORATORIO DE ESPADA"
	box.add_child(title)
	_button(box, "F2 · Modo jugador", func(): _set_capture(true))
	_button(box, "F3 · Elegir movimiento", _open_movement)
	view_choice = OptionButton.new()
	view_choice.focus_mode = Control.FOCUS_NONE
	for view_name in VIEWS:
		view_choice.add_item(view_name)
	view_choice.item_selected.connect(_view)
	box.add_child(view_choice)
	stance_choice = OptionButton.new()
	stance_choice.focus_mode = Control.FOCUS_NONE
	for stance in STANCES:
		stance_choice.add_item(stance)
	stance_choice.item_selected.connect(_select_stance)
	box.add_child(stance_choice)
	_button(box, "Postura inicial", _reset_stance)
	for i in MOVES.size():
		_button(box, "%d · %s" % [i + 1, MOVES[i][0]], _pick.bind(i))
	_button(box, "Espacio · Pausar / continuar", func(): held = not held)
	_button(box, "R · Repetir golpe", func(): _pick(selected))
	var loop_button := CheckButton.new()
	loop_button.text = "Repetición automática"
	loop_button.button_pressed = false
	loop_button.toggled.connect(func(on): looping = on)
	box.add_child(loop_button)
	var guard_button := CheckButton.new()
	guard_button.text = "Mostrar guardia"
	guard_button.toggled.connect(func(on): guard = on)
	box.add_child(guard_button)
	var speed_label := Label.new()
	speed_label.text = "Velocidad · 1.00×"
	box.add_child(speed_label)
	var slider := HSlider.new()
	slider.min_value = 0.1
	slider.max_value = 1.5
	slider.step = 0.05
	slider.value = 1.0
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(func(value):
		speed = value
		speed_label.text = "Velocidad · %.2f×" % value)
	box.add_child(slider)
	timeline = HSlider.new()
	timeline.step = 0.001
	timeline.focus_mode = Control.FOCUS_NONE
	timeline.value_changed.connect(func(value):
		if not updating:
			attack.t = value
			held = true)
	box.add_child(timeline)
	status = Label.new()
	box.add_child(status)
	var help := Label.new()
	help.text = "Visor · arrastrar botón derecho para girar\nRueda · zoom / V · cambiar vista\nJugador · WASD / Mayús / ratón\nClic · tajo / Der. · guardia\nRueda ↓ · superior / ↑ · estocada / Alt · izquierda\nQ · finta / G · cambiar guardia / J · trotar\nF1 · visor / F2 · jugador / Tab · alternar"
	box.add_child(help)

func _movement_ui(canvas: CanvasLayer) -> void:
	movement_panel = PanelContainer.new()
	movement_panel.position = Vector2(16, 16)
	movement_panel.custom_minimum_size = Vector2(240, 0)
	canvas.add_child(movement_panel)
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 12)
	movement_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	var label := Label.new()
	label.text = "ELEGIR MOVIMIENTO\nElfo acorazado · referencia\nElfo sin armadura · prueba"
	box.add_child(label)
	movement_gait = OptionButton.new()
	movement_gait.focus_mode = Control.FOCUS_NONE
	for name_ in PREVIEW_GAITS:
		movement_gait.add_item(name_)
	movement_gait.item_selected.connect(_select_preview_gait)
	box.add_child(movement_gait)
	movement_style = OptionButton.new()
	movement_style.focus_mode = Control.FOCUS_NONE
	for name_ in PREVIEW_STYLES:
		movement_style.add_item(name_)
	movement_style.item_selected.connect(func(index):
		var choices: Vector3i = hero.gait_variants
		choices[preview_gait] = index
		hero.gait_variants = choices
		hero.foot_plant.reset())
	box.add_child(movement_style)
	var slider := HSlider.new()
	slider.min_value = .25
	slider.max_value = 1.0
	slider.step = .05
	slider.value = preview_speed
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(func(value): preview_speed = value)
	box.add_child(slider)
	_button(box, "Espacio · Pausar / continuar", func(): held = not held)
	_button(box, "F2 · Jugar con esta selección", func(): _set_capture(true))
	var help := Label.new()
	help.text = "Botón derecho · girar cámara\nRueda · zoom / F1 · visor de espada"
	box.add_child(help)
	movement_panel.hide()

func _select_stance(index: int) -> void:
	stance_index = index
	stance_choice.select(index)
	if not captured:
		_reset_stance()

func _reset_stance() -> void:
	attack.t = attack.dur
	queued = -1
	rest = 0.0
	held = true

func _pick(index: int) -> void:
	target_hit = false
	previous_blade.clear()
	selected = index
	held = false
	var move: Array = MOVES[index]
	attack = Melee.remote_atk(weapon, false, int(move[2]), "" if move[1] == "sl" else move[1])
	updating = true
	timeline.max_value = attack.dur
	timeline.value = 0.0
	updating = false
	rest = 0.0

func _process(dt: float) -> bool:
	if movement_open:
		_movement_frame(dt)
		return false
	live_hint.text = "PAUSA · Espacio para continuar" if held else "WASD · mover   Clic · atacar   Der. · guardia   Rueda ↓ superior / ↑ estocada   Alt · izquierda
%s · J andar/trotar / G cambia guardia / B arco / M golpes: %s / X sin arma / C dos manos / T pasos: %s / Inicio reinicia / F3 movimiento" % [STANCES[stance_index], "Mixamo" if hero.mx_attacks else "manuales", "dos manos" if hero.mx_style == "2h" else "una mano"]
	clock += dt * speed if not held else 0.0
	if float(attack.t) >= float(attack.dur) or guard:
		hero.update_stance(stance_index, 1.0 - exp(-13.0 * dt))
	if not held and not guard:
		attack.t = minf(float(attack.dur), float(attack.t) + dt * speed)
		if float(attack.t) >= float(attack.dur) and looping:
			rest += dt * speed
			if rest > 0.5:
				_pick(selected)
	if queued >= 0 and Melee.phase(attack) == "rec":
		var next := queued
		queued = -1
		_pick(next)
	var move := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))) if captured else Vector2.ZERO
	if fake_move.x > -5.0:
		move = fake_move
	_step_player(move, Input.is_physical_key_pressed(KEY_SHIFT), dt)
	attack.p = Melee.pose_p(attack)
	hero.animate(attack, guard)
	_check_target(dt)
	updating = true
	timeline.value = attack.t
	updating = false
	var phase_name := {"wind": "PREPARACIÓN", "rel": "CORTE ACTIVO", "rec": "RECUPERACIÓN"}
	status.text = "%s\n%s · %.3f / %.3f s\nPreparación %.3f · Corte %.3f\nRecuperación %.3f" % [MOVES[selected][0], "PAUSA" if held else ("GUARDIA" if guard else ("LISTO" if attack.t >= attack.dur else phase_name[Melee.phase(attack)])), attack.t, attack.dur, attack.wu, attack.rl, attack.rc]
	if target_hit:
		status.text += "\nImpacto en el blanco"
	status.modulate = Color("ffc56e") if Melee.phase(attack) == "rel" and not guard else Color.WHITE
	var look := actor_at + Vector3(0, 1.05, 0)
	if captured:
		look += Vector3(cos(yaw), 0, -sin(yaw)) * .39
	if grip_view and not captured:
		look = hero.skeleton.to_global(hero.skeleton.get_bone_global_pose(hero.skeleton.find_bone("Hand.R")).origin)
	camera.position = look + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	camera.look_at(look)
	return false

func _step_player(move: Vector2, sprint: bool, dt: float) -> void:
	var previous_heading := actor_heading
	if captured:
		var facing := wrapf(yaw + PI, -PI, PI)
		var error := wrapf(facing - actor_heading, -PI, PI)
		# Sigue a la cámara sin dejar que la espada apunte lejos de donde mira el jugador.
		actor_heading = facing - clampf(error * exp(-20.0 * dt), -.26, .26)
		var pace := SPRINT_PACE if sprint and move.y > 0 else (JOG_PACE if jogging else WALK_PACE)
		if move.y < 0:
			pace = minf(pace, WALK_PACE) * .83
		if guard or float(attack.t) < float(attack.dur):
			pace = minf(pace, WALK_PACE) * (.64 if guard else .92)
		var forward := Vector3(-sin(yaw), 0, -cos(yaw))
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		var desired := (forward * move.y + right * move.x).limit_length() * pace
		var braking := desired.length_squared() < actor_velocity.length_squared() or actor_velocity.dot(desired) < 0.0
		actor_velocity = actor_velocity.move_toward(desired, (36.0 if braking else 26.0) * dt)
		var proposed := actor_at + actor_velocity * dt
		var from_target := proposed - TARGET_AT
		if from_target.length_squared() < TARGET_PLAYER_CLEARANCE * TARGET_PLAYER_CLEARANCE:
			var outward := from_target.normalized() if from_target.length_squared() > .00001 else (actor_at - TARGET_AT).normalized()
			proposed = TARGET_AT + outward * TARGET_PLAYER_CLEARANCE
			actor_velocity -= outward * minf(0.0, actor_velocity.dot(outward))
		actor_at = Vector3(clampf(proposed.x, -13.5, 13.5), 0, clampf(proposed.z, -13.5, 13.5))
	else:
		actor_velocity = Vector3.ZERO
	hero.position = actor_at
	hero.rotation.y = actor_heading
	hero.update_gait(Basis(Vector3.UP, -actor_heading) * actor_velocity, dt, wrapf(actor_heading - previous_heading, -PI, PI) / maxf(.001, dt))

func _reset_player() -> void:
	actor_at = Vector3.ZERO
	actor_velocity = Vector3.ZERO
	actor_heading = 0.0
	yaw = PI
	hero.foot_plant.reset()
	attack.t = attack.dur
	guard = false
	held = false
	queued = -1
	target_hit = false
	previous_blade.clear()

func _set_capture(on: bool) -> void:
	if on:
		_leave_movement()
	if on and not captured:
		yaw = actor_heading + PI
		pitch = .2
		distance = 3.6
		grip_view = false
	captured = on
	guard = false
	panel.visible = not on
	live_hint.visible = on
	if on:
		held = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE

func _view(index: int) -> void:
	grip_view = index == 4
	view_choice.select(index)
	yaw = actor_heading + [.42, PI, -PI/2, PI/2, -.8][index]
	pitch = .20 if not grip_view else .12
	distance = 4.8 if not grip_view else .65

## Entradas del juego para ensayar golpes, cambios y cadenas sin salir del visor.
func _attack_input(index: int, heavy := false) -> void:
	if not captured or hero.unarmed:
		return
	guard = false
	if Melee.phase(attack) == "rel":
		queued = index
		return
	if Melee.phase(attack) == "wind" and index == selected:
		return
	_pick(index)
	held = false
	if heavy:
		attack.big = true
		attack.wu *= Melee.HEAVY_WINDUP_MULT
		Melee.layout(attack)
		timeline.max_value = attack.dur

func _input_event(event: InputEvent) -> void:
	if event is InputEventMouseMotion and captured:
		yaw -= event.relative.x * .004
		pitch = clampf(pitch + event.relative.y * .003, -.12, .95)
	elif event is InputEventMouseMotion and not captured and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		if not (movement_panel if movement_open else panel).get_global_rect().has_point(event.position):
			yaw -= event.relative.x * .006
			pitch = clampf(pitch + event.relative.y * .004, -1.2, 1.3)
	elif event is InputEventMouseButton and not captured and event.pressed:
		if not (movement_panel if movement_open else panel).get_global_rect().has_point(event.position):
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				distance = maxf(.25, distance * .9)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				distance = minf(12.0, distance * 1.1)
	elif event is InputEventMouseButton and captured and hero.bow_mode:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed: hero.bow_held = true
			else: hero.bow_release()
	elif event is InputEventMouseButton and captured:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_attack_input(1 if event.alt_pressed else 0)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if not event.pressed:
				guard = false
			elif Melee.phase(attack) != "rel":
				guard = true
				attack.t = attack.dur
				queued = -1
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_attack_input(5 if event.alt_pressed else 4)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_attack_input(3 if event.alt_pressed else 2)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_HOME and captured:
			_reset_player()
		elif event.keycode == KEY_F1:
			_leave_movement()
			_set_capture(false)
			_view(0)
		elif event.keycode == KEY_F3:
			_open_movement()
		elif event.keycode == KEY_F2:
			_set_capture(true)
		elif event.keycode == KEY_M:
			hero.toggle_mx_attacks()
		elif event.keycode == KEY_B:
			hero.toggle_bow()
		elif event.keycode == KEY_C:
			hero.toggle_two_hand()
		elif event.keycode == KEY_X:
			hero.toggle_unarmed()
		elif event.keycode == KEY_T:
			hero.toggle_mx_style()
		elif event.keycode == KEY_J and captured:
			jogging = not jogging
		elif event.keycode == KEY_G:
			_select_stance((stance_index + 1) % STANCES.size())
		elif event.keycode == KEY_V and not captured:
			_view((view_choice.selected + 1) % VIEWS.size())
		elif event.keycode == KEY_TAB or event.keycode == KEY_ESCAPE:
			if movement_open:
				_leave_movement()
				_set_capture(false)
			else:
				_set_capture(not captured)
		elif event.keycode == KEY_Q and Melee.phase(attack) == "wind":
			attack.t = attack.dur
			queued = -1
		elif event.keycode == KEY_F:
			_attack_input(0, true)
		elif event.keycode >= KEY_1 and event.keycode < KEY_1 + MOVES.size():
			_pick(event.keycode - KEY_1)
		elif event.keycode == KEY_SPACE:
			held = not held
		elif event.keycode == KEY_R:
			_pick(selected)
