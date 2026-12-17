## Galería de golpes: reproduce uno a uno TODOS los clips de ataque (dos manos, una mano y puños, más las trayectorias propias "PROC")
## con el cuerpo del banco de combate, para elegir los que mejor se ven.
##   <godot> --path godot --script res://tools/clip_gallery.gd
## Teclas: ←/→ (o ↑/↓) anterior/siguiente · AvPág/RePág ±10 · Intro repite · S cámara lenta · V cambia de vista · M marca ★ el clip (se guarda en
## ~/models/pipeline/mixamo_packs/elegidos.txt) · Espacio pausa · rueda del ratón acerca · botón derecho + arrastrar gira la cámara.
extends "res://tools/combat_viewer.gd"

const PICKS := "/home/yss/models/pipeline/mixamo_packs/elegidos.txt"
var entries: Array = [] # {n: nombre, tag, mode: "2h"|"1h"|"un", proc: bool}
var cur := 0
var gal_rest := 0.0
var slow := false
var stars := {}
var list_label: Label
var shot_dir := OS.get_environment("GAL_SHOT")
var shot_idx: Array = []

func _initialize() -> void:
	super._initialize()
	_leave_movement()
	_set_capture(false)
	_view(0)
	panel.hide()
	target_root.hide()
	live_hint.hide()
	var tags := []
	for tag in hero.clips:
		if String(hero.clips[tag].kind) == "atk" and not String(tag).begins_with("c_g2idle") and not String(tag).begins_with("c_g2run") and not String(tag).begins_with("c_g2walk") and not String(tag).begins_with("c_gc") and not String(tag).begins_with("c_sc") and not String(tag).begins_with("b_") and tag != "u_jump":
			tags.append(String(tag))
	tags.sort()
	for tag in tags:
		var mode := "un" if tag.begins_with("u_") else ("2h" if tag.begins_with("g_") or tag.begins_with("c_g") or tag.begins_with("a_") else "1h")
		var len_s := float(hero.clips[tag].len)
		entries.append({"n": "%s · clip %s (%.2f s)" % [{"2h": "2 manos", "1h": "1 mano", "un": "sin arma"}[mode], tag, len_s], "tag": tag, "mode": mode, "proc": false})
	entries.sort_custom(func(a, b): return String(a.mode) + ("0" if a.proc else "1") + String(a.tag) < String(b.mode) + ("0" if b.proc else "1") + String(b.tag))
	if FileAccess.file_exists(PICKS):
		for l in FileAccess.get_file_as_string(PICKS).split("\n"):
			if l.strip_edges() != "": stars[l.strip_edges()] = true
	list_label = Label.new()
	list_label.position = Vector2(14, 10)
	list_label.add_theme_font_size_override("font_size", 15)
	list_label.add_theme_color_override("font_outline_color", Color.BLACK)
	list_label.add_theme_constant_override("outline_size", 4)
	root.add_child(list_label)
	distance = 3.8
	if shot_dir != "":
		DirAccess.make_dir_recursive_absolute(shot_dir)
		for i in OS.get_environment("GAL_IDX").split(","):
			shot_idx.append(int(i))
		_shoot()
		return
	_play(0)

func _key(e: Dictionary) -> String:
	return ("PROC:" if e.proc else "") + String(e.tag)

func _play(i: int) -> void:
	cur = posmod(i, entries.size())
	var e: Dictionary = entries[cur]
	hero.bow_mode = false
	hero.unarmed = e.mode == "un"
	hero.two_hand = e.mode == "2h"
	hero.mx_style = "un" if hero.unarmed else ("2h" if hero.two_hand else "1h")
	hero.proc_on = bool(e.proc)
	guard = false
	held = false
	_pick(0)
	attack.ty = "x_" + String(e.tag)
	var ln := float(hero.clips[String(e.tag)].len) # a la duración natural del clip (en el juego van al tiempo de cada arma)
	attack.wu = ln * .35
	attack.rl = ln * .3
	attack.rc = ln * .35
	Melee.layout(attack)
	timeline.max_value = attack.dur
	gal_rest = 0.0
	_label()

func _label() -> void:
	var t := "GALERÍA DE GOLPES  %d / %d     ←→ cambia · Intro repite · S lenta · V vista · M ★ marca · Espacio pausa\n\n" % [cur + 1, entries.size()]
	for i in range(maxi(0, cur - 6), mini(entries.size(), cur + 9)):
		t += ("▶ " if i == cur else "   ") + ("★ " if stars.has(_key(entries[i])) else "  ") + String(entries[i].n) + "\n"
	list_label.text = t

func _process(dt: float) -> bool:
	if shot_dir != "":
		return super._process(dt)
	var r := super._process(dt)
	if float(attack.t) >= float(attack.dur) and not held:
		gal_rest += dt
		if gal_rest > 1.0:
			_play(cur)
	return r

func _input_event(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_RIGHT, KEY_DOWN: _play(cur + 1); return
			KEY_LEFT, KEY_UP: _play(cur - 1); return
			KEY_PAGEDOWN: _play(cur + 10); return
			KEY_PAGEUP: _play(cur - 10); return
			KEY_ENTER, KEY_KP_ENTER: _play(cur); return
			KEY_S:
				slow = not slow
				speed = .3 if slow else 1.0
				return
			KEY_M:
				var k := _key(entries[cur])
				if stars.has(k): stars.erase(k)
				else: stars[k] = true
				var f := FileAccess.open(PICKS, FileAccess.WRITE)
				if f != null: f.store_string("\n".join(stars.keys()) + "\n")
				_label()
				return
			KEY_C, KEY_X, KEY_B, KEY_T, KEY_F, KEY_Z, KEY_TAB, KEY_ESCAPE, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_Q, KEY_R, KEY_J, KEY_G, KEY_F2, KEY_F3: return
	elif event is InputEventKey:
		return
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return
	super._input_event(event)

## Pruebas: GAL_SHOT=<carpeta> GAL_IDX=0,5,… guarda tres fotogramas del golpe de cada entrada.
func _shoot() -> void:
	for i in shot_idx:
		_play(i)
		var d := float(attack.dur)
		for k in 6:
			var until: float = d * float([.1, .25, .4, .55, .7, .85][k])
			while float(attack.t) < until:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png("%s/%02d_%d.png" % [shot_dir, i, k])
	print("ENTRADAS ", entries.size())
	quit()
