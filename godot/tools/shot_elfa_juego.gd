## Capturas de la elfa jugable dentro del juego: quieta, anda, corre, saca la espada, tajo, salta, rueda.
##   <godot> --path . --resolution 960x540 --script res://tools/shot_elfa_juego.gd -- <carpeta> --valle
extends SceneTree

const Terrain := preload("res://scripts/world/terrain.gd")
const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const PS := preload("res://scripts/sim/player_sim.gd")
const DUR := 17.0
var out := ""
var _shots := {1.0: "idle", 3.0: "corre", 5.2: "espada", 7.0: "tajo", 7.4: "tajo2", 9.0: "salto", 11.0: "rueda", 13.5: "agachada", 15.5: "arbusto"}
var _done := {}
var main
var side: Camera3D
var _f := 0
var _ready_f := -1
var _spot := Vector2.ZERO
var _dir := Vector2.ZERO
var _orig := ""
var _placed := false
var _t := 0.0


func _initialize() -> void:
	for u in OS.get_cmdline_user_args():
		if not u.begins_with("--"):
			out = u
	_orig = ElfSkin.choice()
	ElfSkin.set_choice("elfa", false)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	side = Camera3D.new()
	side.fov = 42
	root.add_child(side)


func _key(k: int, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _process(_dt: float) -> bool:
	if _ready_f < 0:
		if _f == 3:
			main.finish_world(true)
			main.ui.start_game()
			_ready_f = _f
			var w = main.world
			w.P.adm.god = true
			w.P.adm.noai = true
			load("res://scripts/sim/admin.gd").run_cmd(w, "/time day")
			w.spawning = false
			print("ELFO: el guion empieza en el fotograma ", _f)
		_f += 1
		return false
	var dtf: float = _dt if _dt > 0.0 else 1.0 / 30.0
	_t += dtf
	var t := _t
	var w = main.world
	var P = w.P
	if t >= DUR:
		for k in [KEY_W, KEY_SHIFT]:
			_key(k, false)
		ElfSkin.set_choice(_orig, false)
		return true
	for c in main.ui.get_children(): # sin HUD en el vídeo
		if c is CanvasItem:
			c.visible = false
	for cl in root.find_children("*", "CanvasLayer", true, false):
		cl.visible = false
	if not _placed:
		_placed = true
		_dir = Vector2(sin(P.yaw), cos(P.yaw))
	P.mp = 100.0
	_key(KEY_W, (t >= 2.0 and t < 4.5) or (t >= 12.8 and t < 14.5))
	_key(KEY_SHIFT, t >= 3.4 and t < 4.5)
	_key(KEY_C, false)
	if absf(t - 4.6) < 0.017:
		_key(KEY_M, true)
		_key(KEY_M, false)
	if absf(t - 6.9) < 0.017 or absf(t - 7.5) < 0.017:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		e = e.duplicate()
		e.pressed = false
		Input.parse_input_event(e)
	if absf(t - 8.7) < 0.017:
		w.jump_press()
	if absf(t - 10.6) < 0.017:
		_key(KEY_Q, true)
		_key(KEY_Q, false)
	if absf(t - 12.7) < 0.017:
		_key(KEY_C, true)
		_key(KEY_C, false)
	for k in _shots:
		if t >= float(k) and not _done.has(k):
			_done[k] = true
			root.get_viewport().get_texture().get_image().save_png("%s/juego_%s.png" % [out, _shots[k]])
	var n = main.hero.get_node_or_null("ElfSkin")
	if _f % 6 == 0 and n != null:
		print("T %.1f suelo=%s vuelo=%s hs=%.1f clip=%s land=%.2f" % [t, P.on_ground, P.fly, P.hs, n.cur, P.land_t])
	var c: Vector3 = P.pos
	if t >= 14.5:
		var bu = w.bushes[0]
		c = Vector3(bu.x, bu.h, bu.z)
		P.pos = c + Vector3(0.0, 0.5, 5.0)
		P.yaw = PI
	var r := Vector3(cos(P.yaw), 0, -sin(P.yaw))
	side.global_position = c + r * 6.5 + Vector3(0, 1.6, 0)
	side.look_at(c + Vector3(0, 1.0, 0), Vector3.UP)
	side.make_current()
	_f += 1
	return false


func _find_flat() -> void:
	for i in 400:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 30:
			var px := x + sin(a) * k * 2.5
			var pz := z + cos(a) * k * 2.5
			if Terrain.slope_at(px, pz) > 0.3 or Terrain.ground(px, pz) < 1.0 or Terrain.biome(px, pz) != "pradera":
				good = false
		if good:
			_spot = Vector2(x, z)
			_dir = Vector2(sin(a), cos(a))
			return


func _clear_route(w) -> void:
	for tr in w.trees:
		var d := Vector2(float(tr.x) - _spot.x, float(tr.z) - _spot.y)
		if d.dot(_dir) > -25.0 and d.dot(_dir) < 200.0 and absf(d.dot(Vector2(-_dir.y, _dir.x))) < 40.0:
			tr.removed = true
			if tr.get("col") != null:
				tr.col.off = true
	for q in w.rocks:
		var d2 := Vector2(float(q.x) - _spot.x, float(q.z) - _spot.y)
		if d2.dot(_dir) > -25.0 and d2.dot(_dir) < 200.0 and absf(d2.dot(Vector2(-_dir.y, _dir.x))) < 40.0 and q.get("col") != null:
			q.col.off = true
	main.props.sync_removed(w)
