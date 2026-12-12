## Vídeo del elfo del jugador con la animación compartida (shared_anim.gd): quieto → trota → salta → aterriza quieto
## → despega → vuela girando → baja → aterriza. Vista lateral que sigue al cuerpo. No es un test.
##   <godot> --path . --resolution 960x540 --fixed-fps 30 --write-movie <ruta.avi> --script res://tools/shot_elfo_aire.gd
extends SceneTree

const Terrain := preload("res://scripts/world/terrain.gd")
const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const PS := preload("res://scripts/sim/player_sim.gd")
const DUR := 16.0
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
	_orig = ElfSkin.choice()
	ElfSkin.set_choice("oro", false)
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
		if main.world != null and main.world.generated and main.terrain_node != null and main.props != null:
			_ready_f = _f
			print("ELFO: el guion empieza en el fotograma ", _f)
			if main.ui.start.visible:
				main.ui.start_game()
			var w = main.world
			w.P.adm.god = true
			w.P.adm.noai = true
			var A = load("res://scripts/sim/admin.gd")
			A.run_cmd(w, "/time day")
			A.run_cmd(w, "/clear mobs")
			_find_flat()
			_clear_route(w)
			w.spawning = false
		_f += 1
		return false
	var dtf: float = _dt if _dt > 0.0 else 1.0 / 30.0
	_t += dtf
	var t := _t
	var w = main.world
	var P = w.P
	if t >= DUR:
		for k in [KEY_W, KEY_SPACE, KEY_A]:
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
		P.pos = Vector3(_spot.x, Terrain.ground(_spot.x, _spot.y), _spot.y)
		P.vel = Vector3.ZERO
		P.yaw = atan2(_dir.x, _dir.y)
		main._cam_body = Vector3.INF
	P.mp = 100.0
	_key(KEY_W, (t >= 1.0 and t < 2.6) or (t >= 6.0 and t < 12.5))
	if absf(t - 1.8) < 0.017:
		w.jump_press()
	if absf(t - 4.8) < 0.017:
		PS.set_fly(w, true)
	if absf(t - 3.4) < 0.017:
		w.jump_press() # salto parado: aterriza quieto
	if t >= 8.5 and t < 10.5: # gira en vuelo
		P.yaw += 0.9 * dtf
	if absf(t - 12.6) < 0.017:
		P.pos.y = maxf(P.pos.y, Terrain.ground(P.pos.x, P.pos.z) + 7.0) # desde arriba: el aterrizaje hunde el cuerpo
		PS.set_fly(w, false) # cae y aterriza
	var n = main.hero.get_node_or_null("ElfSkin")
	if _f % 6 == 0 and n != null:
		print("T %.1f suelo=%s vuelo=%s hs=%.1f clip=%s land=%.2f" % [t, P.on_ground, P.fly, P.hs, n.cur, P.land_t])
	var c: Vector3 = P.pos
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
