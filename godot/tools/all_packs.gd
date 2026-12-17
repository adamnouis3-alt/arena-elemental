## Los clips de los otros paquetes (Mixamo, MoCap Online, Rokoko) a la vez, cada uno en su elfo, en bucle y con su nombre encima.
##   <godot> --path godot --script res://tools/all_packs.gd
## Ratón: botón derecho + arrastrar gira · rueda acerca/aleja · Espacio pausa.
extends SceneTree
const Hero := preload("res://tools/combat_elf.gd")
## [clip, modo, nombre]; modo: 2h espadón a dos manos, 1h espada a una mano, un sin arma. La duración es la natural de cada clip.
const CLIPS := [
	["g_sl", "2h", "Mixamo Great Sword: tajo"], ["g_pk", "2h", "Mixamo Great Sword: giro bajo"], ["g_sp", "2h", "Mixamo Great Sword: salto"], ["g_ov", "2h", "Mixamo Great Sword: vertical"],
	["c_g2slash", "2h", "Mixamo Great Sword: slash 1"], ["c_g2slash2", "2h", "Mixamo Great Sword: slash 2"], ["c_g2slash3", "2h", "Mixamo Great Sword: slash 3"], ["c_g2slash4", "2h", "Mixamo Great Sword: slash 4"],
	["m_combo", "2h", "MoCap Online: combo de 3 golpes"],
	["a_combo1", "2h", "Mixamo hacha: combo 1"], ["a_combo2", "2h", "Mixamo hacha: combo 2"], ["a_combo3", "2h", "Mixamo hacha: combo 3"], ["a_360h", "2h", "Mixamo hacha: 360 alto"], ["a_360l", "2h", "Mixamo hacha: 360 bajo"],
	["a_back", "2h", "Mixamo hacha: atrás"], ["a_down", "2h", "Mixamo hacha: abajo"], ["a_horiz", "2h", "Mixamo hacha: horizontal"],
	["s_sl", "1h", "Mixamo espada 1 mano: tajo"], ["s_sl2", "1h", "Mixamo espada 1 mano: tajo 2"], ["s_ov", "1h", "Mixamo espada 1 mano: vertical"], ["s_pk", "1h", "Mixamo espada 1 mano: estocada"], ["s_sp", "1h", "Mixamo espada 1 mano: especial"],
	["u_punch", "un", "Mixamo: puñetazo"], ["u_hook", "un", "Mixamo: gancho"], ["u_kick", "un", "Mixamo: patada"], ["u_kick2", "un", "Mixamo: patada 2"], ["u_kick3", "un", "Mixamo: patada 3"], ["u_jump", "un", "Mixamo: salto"],
	["r_bow", "un", "Rokoko: arco"], ["r_gren1", "un", "Rokoko: granada 1"], ["r_gren2", "un", "Rokoko: granada 2"], ["r_taunt1", "un", "Rokoko: burla 1"], ["r_taunt2", "un", "Rokoko: burla 2"],
	["r_stab1", "un", "Rokoko: puñalada 1"], ["r_stab2", "un", "Rokoko: puñalada 2"], ["r_load1", "un", "Rokoko: cargar pistola 1"], ["r_load2", "un", "Rokoko: cargar pistola 2"], ["r_rifle1", "un", "Rokoko: cargar fusil 1"], ["r_rifle2", "un", "Rokoko: cargar fusil 2"]]
const COLS := 8
const GAP := 2.0
var heroes: Array = []
var tt: Array = []
var cam: Camera3D
var yaw := 0.0
var dist := 13.0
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
	win.title = "Otros paquetes: Mixamo, MoCap Online y Rokoko"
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
		l.pixel_size = .0045
		l.pixel_size = .00455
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
			var tag: String = CLIPS[i][0]
			if not heroes[i].clips.has(tag): continue
			var dur := minf(float(heroes[i].clips[tag].len), 6.0)
			heroes[i].unarmed = CLIPS[i][1] == "un"
			heroes[i].two_hand = CLIPS[i][1] == "2h"
			heroes[i].mx_style = "un" if heroes[i].unarmed else ("2h" if heroes[i].two_hand else "1h")
			tt[i] = fmod(float(tt[i]) + dt, dur + .5)
			heroes[i].dt_ = dt
			heroes[i].animate({"t": minf(float(tt[i]), dur), "dur": dur, "ty": "x_" + tag, "side": 1}, false)
	var rows := int(ceil(float(CLIPS.size()) / COLS))
	var look := Vector3(0, .7, -(rows - 1) * GAP * .7)
	cam.position = look + Vector3(sin(yaw), .7, cos(yaw)) * dist
	cam.look_at(look)
	return false
