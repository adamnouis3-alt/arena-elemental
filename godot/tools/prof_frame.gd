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


func _initialize() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("spot="):
			only = a.substr(5)
		elif a.begins_with("frames="):
			frames = int(a.substr(7))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED) # uncapped: frame times under 16.7 ms count
	Engine.max_fps = 0
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)
	spots = [["orcos", only], ["goblin_city", only], ["plains", only], ["santuario", only]]
	if only != "":
		spots = spots.filter(func(s): return s[0] == only)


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
			_next_spot()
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
	elif s == "santuario":
		_put(0.0, 8.0)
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
	main._sync_creatures(dt)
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
	w.T += dt
	var T: float = w.T
	PlayerSim.update_player(w, dt, T)
	_t("sim.player")
	Mobs.update_golems(w, dt, T)
	Mobs.update_mobs(w, dt, T)
	_t("sim.mobs")
	if w._camps != null:
		w._camps.update_camps(w, dt)
	_t("sim.camps")
	w.spawn_t -= dt
	if w.spawn_t <= 0:
		w.spawn_t = 1.5
		Mobs.spawn_tick(w)
	_t("sim.spawn")
	Capture.tick(w, dt)
	load("res://scripts/sim/captive_econ.gd").tick(w, dt)
	_t("sim.capture+captives")
	Dismember.update(w, dt)
	Orcs.spawn_tick(w, dt)
	TowerGuard.tick(w, dt)
	TownFolk.tick(w, dt)
	_t("sim.orcs/tower/townfolk")
	load("res://scripts/sim/dungeon_sim.gd").tick(w, dt)
	_t("sim.dungeons")
	Wildlife.tick(w, dt)
	_t("sim.wildlife")
	load("res://scripts/sim/horses.gd").tick(w, dt)
	load("res://scripts/sim/boar_riders.gd").tick(w, dt)
	load("res://scripts/sim/shadow_riders.gd").tick(w, dt)
	_t("sim.horses/boars/shadows")
	load("res://scripts/sim/builders.gd").tick(w, dt)
	_t("sim.builders")
	load("res://scripts/sim/race_wars.gd").safe_tick(w, dt)
	_t("sim.race_wars")
	load("res://scripts/sim/siege.gd").safe_tick(w, dt)
	_t("sim.siege")
	load("res://scripts/sim/recruits.gd").safe_tick(w, dt)
	_t("sim.recruits")
	load("res://scripts/sim/npc_life.gd").safe_tick(w, dt)
	_t("sim.npc_life")
	Combat.update_orbs(w, dt)
	Projectiles.tick(w, dt)
	if w._camps != null:
		w._camps.camp_vis(w, dt)
		w._camps.update_arrows(w, dt)
	_t("sim.orbs/proj/campvis/arrows")
	if w._spells != null:
		w._spells.update(w, dt)
	Combat.update_loot(w, dt, T)
	Interact.update(w, dt)
	_t("sim.spells/loot/interact")
	Weather.update(w, dt)
	w.day_t = fmod(w.day_t + dt / float(Ref.t("DAY")), 1.0)
	_t("sim.weather")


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
