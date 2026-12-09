## Frame profiler (performance work, not a test). Runs the real game scene with rendering, puts the player at a few
## busy spots and times every step of main._process and of World.sim, plus the renderer's CPU/GPU time.
## Usage (needs a GPU window):
##   <godot> --path . --resolution 1280x720 --script res://tools/prof_frame.gd [-- spot=orcos frames=600]
## Prints one table per spot: average and 95th-percentile milliseconds per step, entities, draw calls.
extends SceneTree

const Terrain := preload("res://scripts/world/terrain.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Capture := preload("res://scripts/sim/capture.gd")
const Dismember := preload("res://scripts/sim/dismember.gd")
const Orcs := preload("res://scripts/sim/orcs.gd")
const TowerGuard := preload("res://scripts/sim/tower_guard.gd")
const TownFolk := preload("res://scripts/sim/town_folk.gd")
const Wildlife := preload("res://scripts/sim/wildlife.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Projectiles := preload("res://scripts/sim/projectiles.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const WARM := 120

var main
var w
var n := 0
var spots: Array = []
var si := -1
var f_in := 0
var frames := 600
var acc := {} # step -> Array[usec]
var t_prev := 0
var split := false # split: tras cada sitio, oculta cada hijo de main (y las sombras del sol) y mide cuánto baja
var sp_list: Array = []
var sp_i := -1
var sp_f := 0
var sp_gpu: Array = []
var sp_base := [0.0, 0]


func _initialize() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("spot="):
			only = a.substr(5)
		elif a == "split":
			split = true
		elif a.begins_with("frames="):
			frames = int(a.substr(7))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED) # uncapped: frame times under 16.7 ms count
	Engine.max_fps = 0
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	spots = [["orcos", only], ["goblin_city", only], ["plains", only], ["santuario", only],
		["fox_guardian", only], ["orco_fortress", only], ["elf_area", only], ["wyvern", only], ["dragon_negro", only],
		["aldea", only], ["muestra", only], ["muestra_atras", only], ["muestra_lejos", only]]
	if only != "":
		spots = spots.filter(func(s): return only.split(",").has(s[0]))


func _process(_d: float) -> bool:
	n += 1
	if n == 5:
		main.finish_terrain(true)
		main.finish_world(true)
		w = main.world
	if n == 8:
		main.ui.start_game()
		main.set_process(false) # this script drives the frame and times each step
		RenderingServer.viewport_set_measure_render_time(root.get_viewport().get_viewport_rid(), true)
		_next_spot()
	_last_delta = _d
	if n > 8 and si < spots.size():
		_frame(minf(0.05, _d))
		f_in += 1
		if f_in == WARM + frames:
			_report()
			if not split:
				_next_spot()
		elif split and f_in > WARM + frames:
			_split_step()
	return si >= spots.size()


func _next_spot() -> void:
	si += 1
	f_in = 0
	acc = {}
	if si >= spots.size():
		return
	var s: String = spots[si][0]
	if s == "plains":
		_put(60.0, 120.0)
	elif s == "santuario" or s == "fox_guardian":
		_put(0.0, 8.0)
	elif s == "orco_fortress":
		var camp = w.camps.filter(func(c): return String(c.get("civ", "")) == "orco")[0]
		_put(float(camp.x + sin(camp.ga) * (camp.R + 12)), float(camp.z + cos(camp.ga) * (camp.R + 12)))
	elif s == "muestra": # F8: las criaturas nuevas delante, en la aldea (showcase.gd)
		load("res://scripts/sim/admin.gd").run_cmd(w, "/tp aldea")
		w.P.yaw = 0.0
		load("res://scripts/sim/showcase.gd").run(w)
		# showcase.gd se para en "golem" (no está en MOB): pon a mano los que faltan detrás
		var Fo: Array = load("res://scripts/sim/showcase.gd").FOOT
		var have := {}
		for o in w.ents:
			have[o.kind] = true
		for e in Fo:
			if not have.has(e[0]) and Ref.t("MOB").has(e[0]):
				var o = Mobs.mk_mob(w, String(e[0]), w.P.pos.x + float(e[2]), w.P.pos.z + float(e[1]), null, {"rar": 0})
				if o is Dictionary and not o.is_empty():
					o.rot_y = PI
					o.angry = 0.0
					if o.boss:
						o.tmp = true
						o.home = {"x": o.pos.x, "z": o.pos.z}
	elif s == "muestra_atras": # las mismas, a tu espalda (fuera de cámara)
		w.P.yaw = PI
		return
	elif s == "muestra_lejos": # las mismas, a 130 m
		w.P.yaw = 0.0
		_put(w.P.pos.x - 0.0, w.P.pos.z - 130.0)
		return
	elif s == "elf_area":
		load("res://scripts/sim/admin.gd").run_cmd(w, "/tp elfos")
	else:
		load("res://scripts/sim/admin.gd").run_cmd(w, "/tp " + s)
	w.P.yaw = 0.0


func _put(x: float, z: float) -> void:
	w.P.pos = Vector3(x, Terrain.ground(x, z), z)


func _t(k: String) -> void:
	var now := Time.get_ticks_usec()
	if f_in >= WARM:
		if not acc.has(k):
			acc[k] = []
		acc[k].append(now - t_prev)
	t_prev = now


## main._process, step by step (keep in step with scripts/game/main.gd).
func _frame(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	t_prev = t0
	main._read_keys()
	if not main._warm_wait.is_empty() and main.frames % 15 == 0:
		main._warm_poll()
	w.set_meta("hs_k", 1.0)
	_sim(dt)
	if main.frames % 20 == 0:
		main.props.sync_removed(w)
	main.frames += 1
	_t("props.sync_removed")
	main.fx.update(w, dt, w.events)
	_t("fx.update")
	main.sfx.update(w, dt, w.events)
	_t("sfx.update")
	if main.hero:
		main.hero.feel(w.events, w.P)
	w.events.clear()
	var fresh: Array = [] # criaturas sin visual todavía: si este paso tarda, ¿cuáles lo causan?
	for o in w.ents:
		if not main.visuals.has(o.id):
			fresh.append(o.kind)
	var t_sc := Time.get_ticks_usec()
	main._sync_creatures(dt)
	t_sc = Time.get_ticks_usec() - t_sc
	if t_sc > 30000:
		print("   tirón _sync_creatures %.0f ms · nuevas: %s" % [t_sc / 1000.0, fresh])
	_t("_sync_creatures")
	main._sync_corpses(dt)
	main._sync_loot()
	main._sync_cells()
	main._sync_gibs()
	_t("_sync_corpses/loot/cells/gibs")
	main._sync_hero(dt)
	_t("_sync_hero")
	main._sync_build()
	main._sync_remotes()
	main._update_sky()
	main._update_cam(dt)
	_t("build/remotes/sky/cam")
	main.ui.refresh(w, main._prompt(), dt)
	_t("ui.refresh")
	if f_in >= WARM:
		acc.get_or_add("TOTAL script", []).append(Time.get_ticks_usec() - t0)
		var vp: RID = root.get_viewport().get_viewport_rid()
		acc.get_or_add("render cpu (prev frame)", []).append(int(RenderingServer.viewport_get_measured_render_time_cpu(vp) * 1000.0))
		acc.get_or_add("render gpu (prev frame)", []).append(int(RenderingServer.viewport_get_measured_render_time_gpu(vp) * 1000.0))
		acc.get_or_add("frame (engine delta)", []).append(int(_last_delta * 1e6))


var _last_delta := 0.0


func _physics_process(_d: float) -> bool:
	return false


## World.sim, step by step (keep in step with scripts/sim/world.gd).
func _sim(dt: float) -> void:
	var W = w
	if not W.playing:
		w.sim(dt)
		_t("sim.total")
		return
	W.T += dt
	PlayerSim.update_player(W, dt, W.T)
	_t("sim.player")
	var host: bool = load("res://scripts/net/coop.gd").auth(W)
	if host:
		Mobs.update_golems(W, dt, W.T)
		Mobs.update_mobs(W, dt, W.T)
	_t("sim.mobs")
	var Tk = load("res://scripts/sim/takedowns.gd")
	Tk.hurt_check(W)
	Tk.tick(W, dt)
	var cps = W.get("_camps")
	if host and cps != null and not W.P.adm.noai:
		cps.update_camps(W, dt)
	_t("sim.camps")
	if host and W.spawning and not W.P.adm.noai:
		W.spawn_t -= dt
		if W.spawn_t <= 0:
			W.spawn_t = 1.5
			Mobs.spawn_tick(W)
	_t("sim.spawn_tick")
	Capture.tick(W, dt)
	load("res://scripts/sim/captive_econ.gd").tick(W, dt)
	Dismember.update(W, dt)
	_t("sim.capture/dismember")
	Orcs.spawn_tick(W, dt)
	TowerGuard.tick(W, dt)
	TownFolk.tick(W, dt)
	_t("sim.orcs/tower/town")
	load("res://scripts/sim/dungeon_sim.gd").tick(W, dt)
	Wildlife.tick(W, dt)
	_t("sim.dungeon/wildlife")
	load("res://scripts/sim/horses.gd").tick(W, dt)
	load("res://scripts/sim/boar_riders.gd").tick(W, dt)
	load("res://scripts/sim/wolf_riders.gd").tick(W, dt)
	load("res://scripts/sim/shadow_riders.gd").tick(W, dt)
	_t("sim.horses/riders")
	load("res://scripts/sim/builders.gd").tick(W, dt)
	load("res://scripts/sim/race_wars.gd").safe_tick(W, dt)
	_t("sim.race_wars")
	load("res://scripts/sim/siege.gd").safe_tick(W, dt)
	load("res://scripts/sim/recruits.gd").safe_tick(W, dt)
	_t("sim.siege/recruits")
	load("res://scripts/sim/npc_life.gd").safe_tick(W, dt)
	_t("sim.npc_life")
	Combat.update_orbs(W, dt)
	Projectiles.tick(W, dt)
	if cps != null:
		cps.camp_vis(W, dt)
		cps.update_arrows(W, dt)
	var sp = W.get("_spells")
	if sp != null:
		sp.update(W, dt)
	Combat.update_loot(W, dt, W.T)
	Interact.update(W, dt)
	_t("sim.orbs/proj/spells/loot")
	var cn = load("res://scripts/net/coop.gd").of(W)
	if cn:
		cn.tick(dt)
	Weather.update(W, dt)
	W.day_t = fmod(W.day_t + dt / float(Ref.t("DAY")), 1.0)
	_t("sim.weather/net")


func _report() -> void:
	var live := 0
	for o in w.ents:
		if not o.dead:
			live += 1
	print("\n=== %s · ents %d (live %d) · nodes %d · draw calls %d · objects %d · primitives %d · fps %d ===" % [spots[si][0], w.ents.size(), live,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		int(Performance.get_monitor(Performance.TIME_FPS))])
	var rows: Array = []
	for k in acc:
		var a: Array = acc[k].duplicate()
		a.sort()
		var s := 0.0
		for v in a:
			s += v
		rows.append([k, s / a.size() / 1000.0, a[int(a.size() * 0.95)] / 1000.0, a[-1] / 1000.0])
	rows.sort_custom(func(x, y): return x[1] > y[1])
	for r in rows:
		print("%-34s avg %7.2f ms   p95 %7.2f   max %7.2f" % r)
	for sc in [Mobs, load("res://scripts/game/main.gd"), load("res://scripts/game/hud.gd")]:
		_pt_dump(sc)


func _pt_dump(sc) -> void:
	var ptd = (sc as Script).get("PT") # optional inner timings (temporary instrumentation in mobs.gd)
	if ptd is Dictionary and not ptd.is_empty():
		var ks: Array = ptd.keys()
		ks.sort_custom(func(a, b): return ptd[a] > ptd[b])
		for k in ks:
			print("   %-30s %7.3f ms/frame" % [k, ptd[k] / 1000.0 / float(frames + WARM)])
		ptd.clear()


## Desglose: cada hijo visible de main oculto 50 fotogramas (y luego las sombras del sol); GPU y primitivas que ahorra.
func _split_step() -> void:
	if sp_i == -1:
		sp_list = []
		for c in main.get_children():
			if c is Node3D and (c as Node3D).visible:
				sp_list.append(c)
		sp_list.append("sombras")
		sp_i = 0
		sp_f = 0
		sp_gpu = []
		sp_base = [_avg(acc.get("render gpu (prev frame)", [0])) / 1000.0, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))]
	if sp_i >= sp_list.size():
		sp_i = -1
		_next_spot()
		return
	var it = sp_list[sp_i]
	if sp_f == 0:
		if it is String:
			main.sun.shadow_enabled = false
		else:
			it.visible = false
	sp_f += 1
	if sp_f > 20:
		var vp: RID = root.get_viewport().get_viewport_rid()
		sp_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	if sp_f == 50:
		var prim := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var g := _avg(sp_gpu)
		print("   sin %-34s gpu %6.2f ms (ahorra %5.2f) · primitivas %8d (ahorra %8d) · llamadas %d" % [
			("sombras del sol" if it is String else "%s (%s)" % [it.name, it.get_class()]), g, sp_base[0] - g, prim, sp_base[1] - prim,
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
		if it is String:
			main.sun.shadow_enabled = true
		else:
			it.visible = true
		sp_i += 1
		sp_f = 0
		sp_gpu = []


func _avg(a: Array) -> float:
	var t := 0.0
	for v in a:
		t += float(v)
	return t / maxf(1.0, a.size())
