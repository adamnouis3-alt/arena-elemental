## Vídeo corto del movimiento (no es un test): andar, esprintar, girar, saltar y aterrizar, de lado y desde atrás, con el héroe y con
## el elfo. Pensado para --write-movie (fotogramas fijos):
##   <godot> --path . --resolution 960x540 --fixed-fps 30 --write-movie /ruta/mov.avi --script res://tools/shot_movimiento.gd
extends SceneTree

const Terrain := preload("res://scripts/world/terrain.gd")
const ElfSkin := preload("res://scripts/game/elf_skin.gd")
## [aspecto, vista] por tramo; cada tramo dura SEG s
const PARTS := [["", "back"], ["", "side"], ["oro", "back"], ["oro", "side"]]
const SEG := 10.0
var main
var side: Camera3D
var _f := 0
var _ready_f := -1
var _spot := Vector2.ZERO
var _dir := Vector2.ZERO
var _last := -1


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	side = Camera3D.new()
	side.fov = 55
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
			if main.ui.start.visible:
				main.ui.start_game()
			var w = main.world
			w.P.adm.god = true
			w.P.adm.noai = true
			load("res://scripts/sim/admin.gd").run_cmd(w, "/time day")
			load("res://scripts/sim/admin.gd").run_cmd(w, "/clear mobs")
			_find_flat()
			_clear_route(w)
			w.spawning = false
			print("MOV: empieza en el fotograma ", _f)
		_f += 1
		return false
	var t := float(_f - _ready_f) / 30.0
	var part := int(t / SEG)
	if part >= PARTS.size():
		for k in [KEY_W, KEY_SPACE]:
			_key(k, false)
		print("MOV: hecho")
		return true
	var lt := t - part * SEG
	for c in main.ui.get_children(): # sin HUD en el vídeo
		if c is CanvasItem:
			c.visible = false
	var w = main.world
	var P = w.P
	if part != _last:
		_last = part
		ElfSkin.set_choice(PARTS[part][0], false)
		P.pos = Vector3(_spot.x, Terrain.ground(_spot.x, _spot.y), _spot.y)
		P.vel = Vector3.ZERO
		P.yaw = atan2(_dir.x, _dir.y)
		main._cam_body = Vector3.INF
	# guion: 0-1 quieto · 1-3,5 andar · 3,5-6 esprint · 6-7,5 curva · 7,5-8,5 esprint recto · 8,5 salto · 10 parar
	_key(KEY_W, lt >= 1.0 and lt < 10.0)
	_key(KEY_SPACE, lt >= 3.5 and lt < 8.6)
	if lt >= 6.0 and lt < 7.5:
		P.yaw += 0.6 / 30.0
	if absf(lt - 8.6) < 0.017:
		w.jump_press()
	if PARTS[part][1] == "side":
		var c: Vector3 = P.pos
		var r := Vector3(cos(P.yaw), 0, -sin(P.yaw))
		side.global_position = c + r * 5.0 + Vector3(0, 1.3, 0)
		side.look_at(c + Vector3(0, 1.0, 0), Vector3.UP)
		side.make_current()
	else:
		main.cam.make_current()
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


## Quita árboles y rocas de la ruta (80 m hacia delante y 12 m a cada lado) para ver el cuerpo sin ramas delante.
func _clear_route(w) -> void:
	for t in w.trees:
		var d := Vector2(float(t.x) - _spot.x, float(t.z) - _spot.y)
		var along := d.dot(_dir)
		if along > -25.0 and along < 150.0 and absf(d.dot(Vector2(-_dir.y, _dir.x))) < 40.0:
			t.removed = true
			if t.get("col") != null:
				t.col.off = true
	for q in w.rocks:
		var d2 := Vector2(float(q.x) - _spot.x, float(q.z) - _spot.y)
		if d2.dot(_dir) > -25.0 and d2.dot(_dir) < 150.0 and absf(d2.dot(Vector2(-_dir.y, _dir.x))) < 40.0 and q.get("col") != null:
			q.col.off = true
	main.props.sync_removed(w)
