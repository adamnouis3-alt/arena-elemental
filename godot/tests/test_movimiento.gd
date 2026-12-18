## Movimiento del jugador (move_feel.gd + hero_visual / elf_skin / cámara): pies, continuidad de velocidad, escalones, coyote,
## salto con memoria y cámara sin tirones. La simulación (player_sim.gd) no se toca; aquí se mide.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const MoveFeel := preload("res://scripts/game/move_feel.gd")
const DT := 1.0 / 60.0
const SC := 0.97 # ElfSkin.SCALE
var spot := Vector2.ZERO
var sdir := Vector2.ZERO


func run(h) -> void:
	_find_flat(h)
	_gait(h)
	_continuity(h)
	_coyote_buffer(h)
	_steps(h)
	_visual_step(h)
	_camera(h)
	h.finished = true


func _find_flat(h) -> void:
	for i in 400:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 17:
			var px := x + sin(a) * k * 2.5
			var pz := z + cos(a) * k * 2.5
			if Terrain.slope_at(px, pz) > 0.3 or Terrain.ground(px, pz) < 1.0 or Terrain.biome(px, pz) != "pradera":
				good = false
		if good:
			spot = Vector2(x, z)
			sdir = Vector2(sin(a), cos(a))
			return
	h.ok(false, "found a flat spot")


func fresh() -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	PlayerSim._last_space = -1e9
	MoveFeel.clear_buffer()
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	w.P.yaw = atan2(sdir.x, sdir.y)
	w.P.adm.god = true
	return w


# ---------------------------------------------------------------- clips: pies contra suelo
func _gait(h) -> void:
	var worst_lo := 9.0
	var worst_hi := 0.0
	var prev := "idle"
	var flips := 0
	var hs := 0.4
	while hs <= 13.0:
		var k := hs / SC
		var g: Array = MoveFeel.gait(prev, k, 1.25, 2.7, 4.3)
		var ratio: float = g[2] # velocidad del pie apoyado / velocidad del suelo
		if hs >= 1.0 and hs <= 7.0:
			worst_lo = minf(worst_lo, ratio)
			worst_hi = maxf(worst_hi, ratio)
		h.ok(float(g[1]) <= MoveFeel.MAX_PLAY + 1e-6, "cadencia acotada a %.1f× en hs %.1f" % [MoveFeel.MAX_PLAY, hs])
		prev = g[0]
		hs += 0.25
	h.ok(worst_lo > 0.72 and worst_hi < 1.35, "andar y trotar (1-7 m/s): el pie no patina más de ~30 %%, medido %.2f..%.2f" % [worst_lo, worst_hi])
	var sprint: Array = MoveFeel.gait("run", 12.5 / SC, 1.25, 2.7, 4.3)
	h.ok(float(sprint[2]) > 0.85, "esprint a 12,5 m/s: pie/suelo %.2f (> 0,85)" % float(sprint[2]))
	h.near(float(MoveFeel.gait("run", 5.4 / SC, 1.25, 2.7, 4.3)[2]), 1.0, 0.08, "andar a 5,4 m/s: pie sobre el suelo")
	# histéresis: una velocidad que baila alrededor del umbral no cambia de clip cada fotograma
	prev = "jog"
	flips = 0
	for i in 120:
		var k2 := 3.5 + sin(i * 0.9) * 0.18
		var c := String(MoveFeel.gait(prev, k2, 1.25, 2.7, 4.3)[0])
		if c != prev:
			flips += 1
		prev = c
	h.ok(flips <= 1, "sin parpadeo de clip junto al umbral (%d cambios)" % flips)
	h.near(MoveFeel.fov_burst(0.0), 0.0, 1e-9, "sin esprint, sin empujón de FOV")
	h.ok(MoveFeel.fov_burst(0.25) > 2.0 and MoveFeel.fov_burst(1.3) < 0.3 and MoveFeel.fov_burst(2.0) == 0.0, "empujón de FOV: sube rápido y se desvanece")


# ---------------------------------------------------------------- continuidad de velocidad e inclinación
func _continuity(h) -> void:
	var w = fresh()
	var P = w.P
	var mf = MoveFeel.new()
	var pv := Vector3.ZERO
	var max_dv := 0.0
	var max_dl := 0.0
	var max_db := 0.0
	var prev_lf := 0.0
	var prev_bk := 0.0
	var turn := 0.0
	var prev_rot: float = P.vis_rot
	var peak_lean := 0.0
	var peak_bank := 0.0
	var lean_back := 0.0
	for i in 480:
		w.input.fw = 1.0 if i < 300 else 0.0
		w.input.run = i >= 60 and i < 300
		if i >= 200 and i < 300:
			P.yaw += 2.2 * DT # curva sostenida a toda velocidad
		w.sim(DT)
		turn = lerpf(turn, wrapf(P.vis_rot - prev_rot, -PI, PI) / DT, minf(1.0, DT * 10.0))
		prev_rot = P.vis_rot
		var st := {"hs": P.hs, "ground": P.on_ground, "turn": turn}
		mf.update(P.pos.y, st, DT)
		if i > 3:
			max_dv = maxf(max_dv, (P.vel - pv).length())
		max_dl = maxf(max_dl, absf(mf.lean_f - prev_lf))
		max_db = maxf(max_db, absf(mf.bank - prev_bk))
		prev_lf = mf.lean_f
		prev_bk = mf.bank
		pv = P.vel
		peak_lean = maxf(peak_lean, mf.lean_f)
		peak_bank = maxf(peak_bank, absf(mf.bank))
		if i > 300:
			lean_back = minf(lean_back, mf.lean_f)
	h.ok(max_dv < 2.6, "ninguna velocidad salta más de 2,6 m/s en un fotograma tras el arranque (%.2f)" % max_dv)
	h.ok(max_dl < 0.02, "la inclinación adelante no da latigazos (%.4f rad/fotograma)" % max_dl)
	h.ok(max_db < 0.02, "la inclinación de curva no da latigazos (%.4f)" % max_db)
	h.ok(peak_lean > 0.10 and peak_lean <= 0.30, "al esprintar se inclina hacia delante (%.2f rad)" % peak_lean)
	h.ok(peak_bank > 0.02, "se ladea en la curva (%.3f rad)" % peak_bank)
	h.ok(lean_back < -0.0, "al frenar se echa hacia atrás un momento (%.3f)" % lean_back)
	h.ok(absf(mf.lean_f) < 0.02, "parado, vuelve a la vertical")


# ---------------------------------------------------------------- coyote y salto con memoria
func _coyote_buffer(h) -> void:
	var w = fresh()
	var P = w.P
	# coyote: se cae de un borde caminando y aún se puede saltar durante 0,12 s
	P.on_ground = false
	P.coyote = 0.1
	P.vel.y = -1.0
	w.jump_press()
	h.ok(P.vel.y > 7.0, "coyote: salta 0,1 s después de dejar el borde")
	w = fresh()
	P = w.P
	P.on_ground = false
	P.coyote = 0.0
	P.vel.y = -1.0
	w.jump_press()
	h.ok(P.vel.y < 7.0 or P.jumps == 1, "sin coyote la pulsación en el aire es el doble salto, no un salto")
	# salto con memoria: cae a 0,3 m del suelo a 8 m/s y se pulsa Espacio
	w = fresh()
	P = w.P
	P.pos.y += 0.3
	P.vel.y = -8.0
	P.on_ground = false
	h.ok(MoveFeel.buffer_jump(w), "pulsar justo antes de tocar suelo se guarda")
	var jumped := false
	for i in 30:
		w.sim(DT)
		if MoveFeel.tick_buffer(w, DT):
			jumped = true
			break
	h.ok(jumped and P.vel.y > 7.0, "el salto guardado sale al aterrizar (vy %.1f)" % P.vel.y)
	# demasiado pronto: no se guarda (sería doble salto o vuelo)
	w = fresh()
	w.P.pos.y += 3.0
	w.P.vel.y = -4.0
	w.P.on_ground = false
	h.ok(not MoveFeel.buffer_jump(w), "a 3 m de altura la pulsación no se guarda")
	# caduca si no se llega a tiempo
	MoveFeel.clear_buffer()
	w = fresh()
	w.P.pos.y += 0.2
	w.P.vel.y = -6.0
	w.P.on_ground = false
	MoveFeel.buffer_jump(w)
	w.P.vel.y = 20.0 # sale disparado hacia arriba: no aterriza
	for i in 30:
		MoveFeel.tick_buffer(w, DT)
	h.ok(float(MoveFeel._buf.t) == 0.0, "el salto guardado caduca")
	# arco del salto
	w = fresh()
	P = w.P
	w.jump_press()
	var peak := 0.0
	var air := 0.0
	var y0: float = P.pos.y
	for i in 120:
		w.sim(DT)
		peak = maxf(peak, P.pos.y - y0)
		if not P.on_ground:
			air += DT
	h.ok(peak > 1.2 and peak < 1.7 and air > 0.55 and air < 0.85, "arco del salto: %.2f m de alto, %.2f s en el aire" % [peak, air])


# ---------------------------------------------------------------- escalones
func _steps(h) -> void:
	# un escalón de 0,4 m se sube andando sin parar (la simulación sube hasta STEP_UP = 0,6 m)
	var w = fresh()
	var P = w.P
	var g0: float = P.pos.y
	var ex: float = P.pos.x + sdir.x * 3.0
	var ez: float = P.pos.z + sdir.y * 3.0
	var top := g0 + 0.4
	w.cols.surfs.append({"x0": ex - 40.0, "x1": ex + 40.0, "z0": ez - 40.0, "z1": ez + 40.0, "lm": "test", "h": func(x, z): return top if (x - ex) * sdir.x + (z - ez) * sdir.y > 0.0 else -1e9})
	w.input.fw = 1.0
	var t_stop := 0.0
	var maxy := 0.0
	for i in 240: # andando (1,15 m/s): el escalón está a 3 m
		w.sim(DT)
		maxy = maxf(maxy, P.pos.y - g0)
		if P.hs < PlayerSim.WALK_SPD * 0.5 and i > 30:
			t_stop += DT
	h.ok(maxy > 0.35 and P.pos.y - g0 > 0.3, "escalón de 0,4 m: se sube andando (altura alcanzada %.2f)" % (P.pos.y - g0))
	h.ok(t_stop < 0.05, "y sin pararse en el escalón (%.2f s lento)" % t_stop)
	# un muro de 1,0 m no se sube andando, pero saltando se trepa
	w = fresh()
	P = w.P
	g0 = P.pos.y
	ex = P.pos.x + sdir.x * 3.0
	ez = P.pos.z + sdir.y * 3.0
	top = g0 + 1.0
	w.cols.surfs.append({"x0": ex - 40.0, "x1": ex + 40.0, "z0": ez - 40.0, "z1": ez + 40.0, "lm": "test", "h": func(x, z): return top if (x - ex) * sdir.x + (z - ez) * sdir.y > 0.0 else -1e9})
	w.input.fw = 1.0
	for i in 240:
		w.sim(DT)
	h.ok(P.pos.y - g0 < 0.2, "un muro de 1 m no se sube andando")
	var climbed := false
	for i in 200:
		if i % 20 == 0:
			w.jump_press()
		w.sim(DT)
		if P.pos.y - g0 > 0.9:
			climbed = true
			break
	h.ok(climbed, "saltando contra un muro de 1 m se trepa (existente: _try_mantle)")


func _visual_step(h) -> void:
	# el suelo salta 0,3 m de golpe: el cuerpo dibujado nunca salta más de 0,1 m por fotograma y recupera su sitio
	var mf = MoveFeel.new()
	var y := 0.0
	var prev_vis := 0.0
	var max_jump := 0.0
	for i in 90:
		if i == 30:
			y += 0.3
		mf.update(y, {"hs": 5.4, "ground": true}, DT)
		var vis: float = y + mf.step_dy
		if i > 0:
			max_jump = maxf(max_jump, absf(vis - prev_vis))
		prev_vis = vis
	h.ok(max_jump < 0.1, "escalón de 0,3 m suavizado (mayor salto visible %.3f m)" % max_jump)
	h.near(mf.step_dy, 0.0, 0.005, "tras un instante el cuerpo vuelve a su sitio")
	# un teletransporte (salto de 5 m) no se suaviza
	mf = MoveFeel.new()
	mf.update(0.0, {"hs": 0.0, "ground": true}, DT)
	mf.update(5.0, {"hs": 0.0, "ground": true}, DT)
	h.eq(mf.step_dy, 0.0, "un teletransporte no se trata como escalón")
	# pendiente suave andando: no hay suavizado que desfase el cuerpo
	mf = MoveFeel.new()
	var yy := 0.0
	var worst := 0.0
	for i in 120:
		yy += 5.4 * DT * 0.5 # pendiente del 50 % a paso de marcha
		mf.update(yy, {"hs": 5.4, "ground": true}, DT)
		worst = maxf(worst, absf(mf.step_dy))
	h.ok(worst < 0.001, "una cuesta empinada no se confunde con escalones (%.4f)" % worst)


# ---------------------------------------------------------------- cámara sin tirones
func _key(k: int, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _camera(h) -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	h.tree.root.add_child(main)
	main.finish_terrain(true)
	main.finish_world(true)
	if main.ui.start.visible:
		main.ui.start_game()
	var w = main.world
	var P = w.P
	w.spawning = false
	w.day_t = 0.3
	P.adm.god = true
	P.cam = "3p"
	P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	P.yaw = atan2(sdir.x, sdir.y)
	main.shake_a = 0.0
	for i in 20:
		main._process(DT)
	var last: Vector3 = main.cam.global_position
	var lastv := Vector3.ZERO
	var worst := 0.0
	var worst_fov := 0.0
	var worst_i := 0
	var fov_prev: float = main.cam.fov
	var fov_max := 0.0
	var n := 0
	for i in 330:
		_key(KEY_W, i < 270) # main._read_keys lee el teclado cada fotograma: se pulsan teclas de verdad
		_key(KEY_SHIFT, i >= 50 and i < 200) # Mayús mantenida = esprintar
		if i >= 130 and i < 190:
			P.yaw += 0.8 * DT
		if i == 215:
			w.jump_press()
		main.shake_a = 0.0
		main._process(DT)
		var pos: Vector3 = main.cam.global_position
		var v := (pos - last) / DT
		if i > 2:
			var ac := (v - lastv).length() / DT # aceleración de la cámara (m/s²)
			if ac > worst:
				worst_i = i
			worst = maxf(worst, ac)
		worst_fov = maxf(worst_fov, absf(main.cam.fov - fov_prev) / DT)
		fov_max = maxf(fov_max, main.cam.fov)
		fov_prev = main.cam.fov
		last = pos
		lastv = v
		n += 1
	print("  cámara (fotograma %d): aceleración máxima %.0f m/s², cambio de FOV máximo %.0f °/s, FOV máx %.1f" % [worst_i, worst, worst_fov, fov_max])
	h.ok(n == 330 and worst < 450.0, "la cámara no da tirones (aceleración máx. %.0f m/s²)" % worst)
	h.ok(worst_fov < 60.0, "el FOV cambia con suavidad (%.0f °/s)" % worst_fov)
	h.ok(fov_max > float(main.ui.settings.fov) + 3.0, "al esprintar el FOV se abre (%.1f)" % fov_max)
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)
	h.tree.root.remove_child(main)
	main.queue_free()
