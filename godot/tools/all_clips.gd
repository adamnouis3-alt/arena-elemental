## Todos los clips de espada de Quaternius (CC0) a la vez, cada uno en su elfo, en bucle y con su nombre encima.
##   <godot> --path godot --script res://tools/all_clips.gd
## Ratón: botón derecho + arrastrar gira · rueda acerca/aleja · Espacio pausa.
extends SceneTree
const Hero := preload("res://tools/combat_elf.gd")
const CLIPS := [
	["w_att", 1.5, "Sword_Attack"], ["w_attrm", 1.5, "Sword_Attack_RM"], ["w_a", 0.45, "Regular_A"], ["w_b", 0.55, "Regular_B"],
	["w_sl_a", 1.4, "Regular_A + rec"], ["w_sl_b", 1.4, "Regular_B + rec"], ["w_c", 2.0, "Regular_C"], ["w_combo", 3.0, "Regular_Combo"],
	["w_c1", 0.9, "combo: golpe 1"], ["w_c2", 0.8, "combo: golpe 2 (estocada)"], ["w_c3", 0.9, "combo: golpe 3 (tajo)"], ["w_c4", 1.4, "combo: golpe 4 (arriba)"],
	["w_dash", 1.5, "Dash"], ["w_hook2", 1.4, "Melee_Hook + rec"], ["w_block", 1.2, "Block"], ["w_heavy4", 3.2, "Heavy_Combo (4 golpes)"],
	["w_h1", 1.0, "heavy: golpe 1"], ["w_h2", 0.7, "heavy: golpe 2"], ["w_h3", 1.1, "heavy: golpe 3"], ["w_h4", 0.9, "heavy: golpe 4"], ["w_h5", 1.2, "heavy: golpe 5"]]
const COLS := 7
const GAP := 1.7
var heroes: Array = []
var tt: Array = []
var cam: Camera3D
var yaw := 0.0
var dist := 9.0
var halt := false
var drag := false

class Ctl extends Node:
	var owner_: Object
	func _unhandled_input(e: InputEvent) -> void:
		owner_.call("_inp", e)

func _inp(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_RIGHT: drag = e.pressed
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: dist = maxf(3.0, dist - .5)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: dist = minf(20.0, dist + .5)
	elif e is InputEventMouseMotion and drag: yaw -= e.relative.x * .005
	elif e is InputEventKey and e.pressed and e.keycode == KEY_SPACE: halt = not halt

func _initialize() -> void:
	Hero.share_clips = true
	var win := root
	win.size = Vector2i(1700, 950)
	win.title = "Quaternius: todos los clips de espada"
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.12, .15, .2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.7, .75, .85)
	win.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	win.add_child(sun)
	var rows := int(ceil(float(CLIPS.size()) / COLS))
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(COLS * GAP + 2, rows * GAP * 1.4 + 2)
	floor_.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(.3, .36, .46)
	floor_.material_override = fm
	floor_.position = Vector3(0, 0, -(rows - 1) * GAP * .7)
	win.add_child(floor_)
	for i in CLIPS.size():
		var h = Hero.new()
		win.add_child(h)
		h.build()
		h.two_hand = true
		h.position = Vector3((i % COLS - (COLS - 1) * .5) * GAP, 0, -(i / COLS) * GAP * 1.4)
		for _k in 20:
			h.dt_ = 1.0 / 60.0
			h.animate({"t": 0.0, "dur": 1.0}, true)
		heroes.append(h)
		tt.append(0.0)
		var l := Label3D.new()
		l.text = String(CLIPS[i][2])
		l.pixel_size = .0035
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.position = h.position + Vector3(0, 2.15, 0)
		win.add_child(l)
	cam = Camera3D.new()
	win.add_child(cam)
	var c := Ctl.new(); c.owner_ = self; win.add_child(c)

var nframe := 0
func _process(dt: float) -> bool:
	nframe += 1
	if OS.has_environment("AC_SHOT") and nframe == 90:
		root.get_viewport().get_texture().get_image().save_png(OS.get_environment("AC_SHOT"))
		quit()
	if not halt:
		for i in heroes.size():
			var dur := float(CLIPS[i][1])
			tt[i] = fmod(float(tt[i]) + dt, dur + .5)
			heroes[i].dt_ = dt
			heroes[i].animate({"t": minf(float(tt[i]), dur), "dur": dur, "ty": "x_" + String(CLIPS[i][0]), "side": 1}, false)
	var rows := int(ceil(float(CLIPS.size()) / COLS))
	var look := Vector3(0, .7, -(rows - 1) * GAP * .7)
	cam.position = look + Vector3(sin(yaw), .7, cos(yaw)) * dist
	cam.look_at(look)
	return false
