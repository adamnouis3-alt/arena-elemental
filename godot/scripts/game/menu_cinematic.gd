## Cinemática al pulsar Jugar (main_menu.gd play_pressed), de 5 a 8 s:
##  0.0 s  los paneles laterales, el perfil y la barra inferior se desvanecen; 0.2 s los botones; 0.9 s el logotipo
##  0.3 s  los ojos del dragón se encienden más (eye_k)
##  0.8 s  la cámara 3D (menu_stage.gd, `dive`) avanza hacia el altar, se pone encima y baja en espiral hasta
##         dentro del círculo; sube una columna de luz, tres anillos de runas se elevan y el altar se enciende
##         (circle_k); el cielo pintado se acerca un poco (zoom)
##  3.0 s  un poco de energía elemental en los bordes de la pantalla (energy)
##  4.6 s  destello: un velo violeta cubre la pantalla; debajo se ve el progreso REAL de la carga (main.gd
##         load_progress: terreno, mundo, decorado y modelos en segundo plano). Sin barra falsa: si ya ha cargado no
##         hay nada que esperar.
##  ≥ MIN_TIME y carga terminada → ui_root.start_game(), main.gd play_arrival() (la cámara del juego baja desde el
##         cielo hasta el héroe y aparece un círculo de runas a sus pies) y el velo se funde (1 s) sobre el mundo.
## Una vez cargado, cualquier tecla o clic la salta (va directo al fundido final). El velo vive en ui_root (fuera de
## `start`) para seguir a la vista cuando el menú se oculta.
extends Control

signal finished

const St := preload("res://scripts/game/menu_style.gd")
const MIN_TIME := 6.0
const FLASH_AT := 5.0
const REVEAL := 1.0

var menu # main_menu.gd
var t := 0.0
var veil: ColorRect
var veil_k := 0.0
var status: Label
var hint: Label
var ring: Control
var progress := 0.0
var _ending := false
var _done := false


func run(m) -> void:
	menu = m
	name = "cinematica"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP # el menú ya no recibe clics
	var host: Node = m.ui if m.ui != null else m
	host.add_child(self)
	veil = ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.color = Color(0.86, 0.8, 1.0, 0.0)
	add_child(veil)
	ring = Control.new()
	ring.set_anchors_preset(Control.PRESET_CENTER)
	ring.custom_minimum_size = Vector2(64, 64)
	ring.position = Vector2(-32, 40)
	ring.size = Vector2(64, 64)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.modulate.a = 0.0
	ring.draw.connect(_draw_ring)
	add_child(ring)
	status = St.label("", 18, St.TXT, true)
	status.set_anchors_preset(Control.PRESET_CENTER)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.position = Vector2(-300, 116)
	status.size = Vector2(600, 30)
	status.modulate.a = 0.0
	add_child(status)
	hint = St.label("Pulsa cualquier tecla para entrar", 14, St.TXT2)
	hint.set_anchors_preset(Control.PRESET_CENTER)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(-300, 150)
	hint.size = Vector2(600, 24)
	hint.modulate.a = 0.0
	add_child(hint)
	_start_tweens()
	var S = load("res://scripts/audio/sfx.gd")
	S.ui("portal" if S.has_clip("portal") else "ui_open") # el círculo de runas se abre


func _start_tweens() -> void:
	var bd = menu.backdrop
	var tw := create_tween().set_parallel(true)
	for n in [menu.news, menu.mail, menu.profile, menu.quick, menu.bottom]:
		tw.tween_property(n, "modulate:a", 0.0, 0.6).set_trans(Tween.TRANS_SINE)
	var nav: Control = menu.center_col.get_node("nav")
	tw.tween_property(nav, "modulate:a", 0.0, 0.5).set_delay(0.2)
	tw.tween_property(nav, "position:y", nav.position.y + 24.0, 0.6).set_delay(0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(menu.emblem, "modulate:a", 0.0, 0.9).set_delay(0.9)
	tw.tween_method(bd.set_k.bind("eye_k"), 1.0, 1.9, 1.4).set_delay(0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_method(bd.set_k.bind("circle_k"), 1.0, 2.6, 3.0).set_delay(0.8)
	tw.tween_method(bd.set_k.bind("dive"), 0.0, 1.0, FLASH_AT - 0.6).set_delay(0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(bd.set_k.bind("zoom"), 1.0, 1.6, 4.0).set_delay(0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(bd.set_k.bind("energy"), 0.0, 0.18, 2.0).set_delay(3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func _process(dt: float) -> void:
	if _done:
		return
	t += dt
	progress = _progress()
	# destello y velo
	if t >= FLASH_AT and not _ending:
		veil_k = minf(1.0, veil_k + dt / 0.6)
		veil.color = Color(0.86, 0.8, 1.0, 0.0).lerp(Color(0.16, 0.1, 0.32, 1.0), smoothstep(0.3, 1.0, veil_k))
		veil.color.a = minf(1.0, veil_k * 1.6)
		var ui_k := clampf((t - FLASH_AT - 0.4) / 0.5, 0.0, 1.0)
		status.modulate.a = ui_k
		ring.modulate.a = ui_k
		status.text = "Entrando en el mundo… %d%%" % int(round(progress * 100.0)) if progress < 1.0 else "Mundo listo"
		ring.queue_redraw()
	hint.modulate.a = 0.6 + 0.4 * sin(t * 3.0) if (progress >= 1.0 and t > 1.5 and not _ending) else 0.0
	if not _ending and progress >= 1.0 and t >= MIN_TIME:
		_finish()


## Carga real: main.gd load_progress() (0..1); sin main (pruebas), el mundo generado o no.
func _progress() -> float:
	var ui = menu.ui
	var m = ui.main if ui != null else null
	if m != null and m.has_method("load_progress"):
		return clampf(float(m.load_progress()), 0.0, 1.0)
	return 1.0 if (ui != null and ui.w != null and bool(ui.w.generated)) else 0.0


func _input(e: InputEvent) -> void:
	if _ending or progress < 1.0 or t < 1.5:
		return
	if (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed) or (e is InputEventJoypadButton and e.pressed):
		get_viewport().set_input_as_handled()
		_finish()


func skip() -> void:
	if progress >= 1.0:
		_finish()


func _finish() -> void:
	if _ending:
		return
	_ending = true
	veil.color = Color(0.16, 0.1, 0.32, 1.0)
	status.modulate.a = 0.0
	ring.modulate.a = 0.0
	hint.modulate.a = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu._set_low3d(false) # el mundo vuelve a su resolución antes de verse
	menu.ui.start_game()
	if menu.ui.main != null and menu.ui.main.has_method("play_arrival"):
		menu.ui.main.play_arrival()
	menu.reset_after_cinematic()
	var tw := create_tween()
	tw.tween_property(veil, "color:a", 0.0, REVEAL).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		_done = true
		finished.emit()
		queue_free())


func _draw_ring() -> void:
	var c := ring.size * 0.5
	ring.draw_arc(c, 26.0, 0, TAU, 48, Color(St.TXT2, 0.25), 3.0, true)
	ring.draw_arc(c, 26.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 48, St.VIO_L, 3.0, true)
	var a := t * 2.0
	for i in 6: # orbes de los elementos girando
		var ang := a + TAU * i / 6.0
		ring.draw_circle(c + Vector2(cos(ang), sin(ang)) * 14.0, 2.5, Color(St.GOLD, 0.8))
