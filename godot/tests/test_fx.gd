## Visual layer (fx_root.gd, fx_spells.gd, camp_visual.gd, world_props.gd extras) on the seeded world.
## Headless: asserts structure, bookkeeping and that the visual layer never draws from w.rnd. It cannot
## assert the look (colours on screen, sizes, light intensities, shaders) — nothing here was seen.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Spells := preload("res://scripts/sim/spells.gd")
const Magic := preload("res://scripts/data/magic_data.gd")
const Camps := preload("res://scripts/sim/camps.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const FxRoot := preload("res://scripts/game/fx_root.gd")
const CampVisual := preload("res://scripts/game/camp_visual.gd")
const WorldProps := preload("res://scripts/game/world_props.gd")
const Replay := preload("res://scripts/game/fx_replay.gd")

const DT := 1.0 / 60.0


func rnd_state(w) -> int:
	return w.rnd.a


## fx.update + "no rnd draw" check, then clear events like main.gd does.
func frame(h, w, fx, dt: float, tag: String) -> void:
	var s0 := rnd_state(w)
	fx.update(w, dt, w.events)
	if rnd_state(w) != s0:
		h.ok(false, "fx.update drew from w.rnd (" + tag + ")")
	w.events.clear()


func run(h) -> void:
	var t0 := Time.get_ticks_msec()
	var w = World.new(World.WORLD_SEED, true)
	print("  seeded world generated in %d ms" % (Time.get_ticks_msec() - t0))
	w.spawning = false
	w.P.adm.noai = true
	var root := Node3D.new()
	h.tree.root.add_child(root)
	var fx = FxRoot.new()
	root.add_child(fx)
	fx.setup(null)
	_test_props(h, w, root)
	_test_camps(h, w, fx)
	_test_spells(h, w, fx)
	_test_projectiles(h, w, fx)
	_test_events(h, w, fx)
	root.free()
	_test_main_smoke(h)
	h.finished = true


## setup(main) against the real main scene: sky shader + water material are installed, a few frames of
## main._process + fx.update run without errors and without touching w.rnd.
func _test_main_smoke(h) -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	h.tree.root.add_child(main)
	main.finish_terrain(true)
	main.finish_world(true)
	var fx = FxRoot.new()
	main.add_child(fx)
	fx.setup(main)
	h.ok(main.env.sky.sky_material is ShaderMaterial, "main sky uses the reference sky shader")
	h.ok(fx.sky.water_node != null, "main water mesh found and re-materialed")
	var w = main.world
	for k in 30:
		main._process(1 / 60.0)
		frame(h, w, fx, 1 / 60.0, "main smoke")
	h.ok(fx.camp_vis != null and fx.camp_vis.camps.size() == w.camps.size(), "camps built inside the main scene")
	main.free()


func _test_props(h, w, root: Node3D) -> void:
	var s0 := rnd_state(w)
	var t0 := Time.get_ticks_msec()
	var props = WorldProps.new()
	root.add_child(props)
	props.build(w)
	print("  world_props.build in %d ms" % (Time.get_ticks_msec() - t0))
	h.eq(rnd_state(w), s0, "world_props.build does not touch w.rnd")
	var L: Dictionary = Replay.get_layout(World.WORLD_SEED)
	h.eq(L.flowers.size(), int(w.flower_count), "replayed flower count == worldgen's flower_count")
	h.eq(props.flower_count, int(w.flower_count), "one flower instance per generated flower")
	h.eq(L.ruins.size(), w.ruins.size(), "replayed ruin count")
	h.ok(props.ruins_exact, "replayed ruin centres == w.ruins (exact reference layout)")
	h.ok(props.ruin_nodes >= w.ruins.size() * 9, "ruins have >= 4 pillars + 5 blocks each")
	var low := 0
	for sp in L.stars:
		if sp.y < 0.02 * 850 - 1e-3:
			low += 1
	h.ok(L.stars.size() > 700 and L.stars.size() < 900, "1600 star draws, u<.02 rejected (~half): %d" % L.stars.size())
	h.eq(low, 0, "every star above u=.02")
	h.eq(L.clouds.size(), 46, "46 clouds")
	h.eq(props.lair_obelisks, 10 * w.lairs.size(), "10 obelisks per lair")
	h.ok(props.village_built and props.npc != null, "village + Maestra Ilia stand-in built")
	var ores := 0
	for q in w.rocks:
		if q.ore != null:
			ores += 1
	h.eq(props.sparkle_count, ores * 4, "4 sparkles per ore rock")
	h.ok(not props.grass_enabled, "grass is off headless (needs a GPU)")
	props.animate(w, DT, 1.0)
	h.eq(rnd_state(w), s0, "props.animate does not touch w.rnd")


func _test_camps(h, w, fx) -> void:
	fx.update(w, DT, [])
	var cv = fx.camp_vis
	h.ok(cv != null, "camp visual built from w.camps on the first update")
	if cv == null:
		return
	h.eq(cv.camps.size(), w.camps.size(), "one camp visual per camp")
	h.eq(cv.traps.size(), w.traps.size(), "one trap visual per trap")
	h.eq(cv.tunnels.size(), w.tunnels.size(), "one mound per tunnel")
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		var rec: Dictionary = cv.camps[i]
		# worldgen added one .5 collider per stake exactly on the ring of radius R
		var n_cols := 0
		var seen := {}
		for k in w.cols.grid:
			for o in w.cols.grid[k]:
				if absf(float(o.r) - 0.5) < 1e-9 and absf(sqrt((float(o.x) - float(c.x)) ** 2 + (float(o.z) - float(c.z)) ** 2) - float(c.R)) < 1e-6:
					n_cols += 1
		h.eq(rec.stakes, n_cols, "camp %d: stakes == worldgen stake colliders" % i)
		h.eq(rec.stake_mm.instance_count, n_cols, "camp %d: stake MultiMesh instance count" % i)
		h.ok(n_cols > 100, "camp %d: palisade has >100 stakes (%d)" % [i, n_cols])
		# stakes stand on the ring at H-.3
		var xf: Transform3D = rec.stake_xf[0]
		h.near(Vector2(xf.origin.x - c.x, xf.origin.z - c.z).length(), float(c.R), 1e-4, "camp %d: stake 0 on the ring (float32 transform)" % i)
		h.near(xf.origin.y, Terrain.height(xf.origin.x, xf.origin.z) - 0.3, 1e-4, "camp %d: stake 0 at H-.3" % i)
		# door follows c.gate: y = gy+1.7+3.6*(1-gate), scale.y = .3+.7*gate
		for g in [0.0, 0.5, 1.0]:
			c.gate = g
			fx.update(w, DT, [])
			h.near(rec.door.position.y, float(c.gy) + 1.7 + 3.6 * (1 - g), 1e-5, "camp %d: door y at gate %.1f" % [i, g])
			h.near(rec.door.scale.y, 0.3 + 0.7 * g, 1e-5, "camp %d: door scale at gate %.1f" % [i, g])
		# torches: 0xffa050 idle, 0xff3020 while alarm > 0
		c.alarm = 0.0
		fx.update(w, DT, [])
		h.ok(cv.torch_color(i).is_equal_approx(Color("#ffa050", 0.85)), "camp %d: torches orange without alarm" % i)
		h.eq(rec.torches.size(), 7, "camp %d: 7 torches" % i)
		c.alarm = 3.0
		fx.update(w, DT, [])
		h.ok(cv.torch_color(i).is_equal_approx(Color("#ff3020", 0.85)), "camp %d: torches red with alarm" % i)
		c.alarm = 0.0
		c.gate = 0.0
	# the sim's gate (camps.gd camp_vis) drives the door: alarm 50 → gate → 1 → door down to gy+1.7
	var c0: Dictionary = w.camps[0]
	c0.alarm = 50.0
	for k in 240:
		Camps.camp_vis(w, DT)
		c0.alarm = 50.0
		frame(h, w, fx, DT, "gate")
	h.ok(float(c0.gate) > 0.99, "sim gate closed under alarm")
	h.near(cv.camps[0].door.position.y, float(c0.gy) + 1.7 + 3.6 * (1 - float(c0.gate)), 1e-5, "door lowered with the sim gate")
	c0.alarm = 0.0
	c0.gate = 0.0
	# trap spikes: up (.05) while t > 0, down (-.32) otherwise
	var tp: Dictionary = w.traps[0]
	tp.t = 1.0
	fx.update(w, DT, [])
	h.near(cv.traps[0].sp.position.y, 0.05, 1e-6, "trap spikes up while t>0")
	tp.t = 0.0
	fx.update(w, DT, [])
	h.near(cv.traps[0].sp.position.y, -0.32, 1e-6, "trap spikes down when t=0")


func _flat_spot() -> Vector3:
	for i in 400:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 16:
			var px := x + sin(a) * k * 2.5
			var pz := z + cos(a) * k * 2.5
			if Terrain.slope_at(px, pz) > 0.35 or Terrain.ground(px, pz) < 1.0:
				good = false
		if good:
			return Vector3(x, z, a)
	return Vector3(60, 0, 0)


func _test_spells(h, w, fx) -> void:
	var spot := _flat_spot()
	var P = w.P
	P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	P.yaw = spot.z
	P.face = spot.z
	P.pitch = 0.15
	P.hand = "baculo"
	P.eq.baculo = "aprendiz"
	# magia nueva (magic_data.gd): 8 elementos × bola / poderoso / ulti, lanzados sin esperar la carga
	var keys: Array = Magic.ELEMS
	for e in keys:
		for big in [0, 1, 2]:
			var tag := "%s %s" % [e, ["bola", "poderoso", "ulti"][big]]
			P.mp = 100.0
			Spells.set_el(w, keys.find(e))
			var s0 := rnd_state(w)
			Spells.release(w, big, e)
			var drew := rnd_state(w) != s0
			h.ok(Spells.active(w).size() > 0, "spawned " + tag)
			frame(h, w, fx, DT, tag)
			h.eq(fx.spells.count(), Spells.active(w).size(), "one visual per live effect " + tag)
			var nodes: Array = []
			for rec in fx.spells.recs:
				nodes.append(rec.node)
				h.ok(is_instance_valid(rec.node) and rec.node.is_inside_tree(), "visual node in tree " + tag)
			var kids := 0
			for n in nodes:
				kids += n.get_child_count()
			if e != "tierra": # tierra spikes appear as items rise
				h.ok(kids > 0, "visual has meshes " + tag)
			var max_vis := 0
			var max_parts := 0
			for k in 600:
				w.sim(DT)
				frame(h, w, fx, DT, tag)
				var nv := 0
				for rec in fx.spells.recs:
					nv += rec.node.get_child_count()
				max_vis = maxi(max_vis, nv)
				max_parts = maxi(max_parts, fx.parts.parts.size())
				if Spells.active(w).is_empty():
					break
			h.ok(max_vis > 0, "meshes shown during the effect " + tag)
			h.ok(max_parts > 0, "particles emitted during the effect " + tag)
			h.ok(Spells.active(w).is_empty(), "effect finished " + tag)
			h.eq(fx.spells.count(), 0, "visual records dropped " + tag)
			var alive := 0
			for n in nodes:
				if is_instance_valid(n):
					alive += 1
			h.eq(alive, 0, "visual nodes freed " + tag)
			if e == "fuego":
				h.ok(fx.stats.shockwaves > 0, "fuego explosion made a shockwave")
			h.ok(not drew, "cast of %s drew no rnd" % tag)
	# escudo (burbuja) y carga (círculo a los pies) del jugador local
	P.mp = 100.0
	P.cd.poderoso = 0.0
	load("res://scripts/sim/grimoire.gd").unlock_all(P) # el poderoso necesita su tomo y su núcleo (grimoire.gd)
	Spells.cast(w, 1)
	frame(h, w, fx, DT, "carga")
	h.ok(fx.spells._charge_node != null and fx.spells._charge_node.is_inside_tree(), "círculo de carga visible")
	Spells.cancel(w, false)
	frame(h, w, fx, DT, "carga cancelada")
	h.eq(fx.spells._charge_node, null, "círculo de carga quitado")
	Spells.raise_shield(w, "luz")
	frame(h, w, fx, DT, "escudo")
	h.ok(fx.spells._shield_node != null and fx.spells._shield_node.is_inside_tree(), "burbuja del escudo visible")
	P.shield = null
	frame(h, w, fx, DT, "sin escudo")
	h.eq(fx.spells._shield_node, null, "burbuja quitada")
	# lights are released after held effects (fuego) end
	var held := 0
	for o in fx.lights:
		if o.held:
			held += 1
	h.eq(held, 0, "no spell light left held")


func _test_projectiles(h, w, fx) -> void:
	var p: Vector3 = w.P.pos + Vector3(10, 3, 0)
	Combat.shoot_orb(w, p, Vector3(0, 0, 1), "#ff7a2a", 12.0)
	Combat.shoot_orb(w, p + Vector3(0, 0, 3), Vector3(0, 0, 1), "#b07aff", 8.0)
	frame(h, w, fx, DT, "orbs")
	var vis := 0
	for m in fx.orb_nodes:
		if m.visible:
			vis += 1
	h.eq(vis, 2, "two orb meshes visible")
	h.ok(fx.orb_nodes[0].position.is_equal_approx(w.orbs[0].pos), "orb mesh at orb position")
	h.near(fx.orb_nodes[0].scale.x, 1.8, 1e-6, "dmg>10 orb drawn 1.8x")
	h.near(fx.orb_nodes[1].scale.x, 1.0, 1e-6, "small orb 1x")
	w.orbs.clear()
	frame(h, w, fx, DT, "orbs gone")
	vis = 0
	for m in fx.orb_nodes:
		if m.visible:
			vis += 1
	h.eq(vis, 0, "orb meshes hidden when orbs end")
	w.arrows.append({"pos": p, "vel": Vector3(30, 0, 0), "dmg": 5, "t": 0.0})
	frame(h, w, fx, DT, "arrow")
	h.ok(fx.arrow_nodes.size() >= 1 and fx.arrow_nodes[0].visible, "arrow mesh visible")
	h.ok(fx.arrow_nodes[0].position.is_equal_approx(p), "arrow mesh at arrow position")
	var fwd: Vector3 = fx.arrow_nodes[0].basis.z
	h.ok(fwd.normalized().dot(Vector3.RIGHT) > 0.99, "arrow points along its velocity")
	w.arrows.clear()
	frame(h, w, fx, DT, "arrow gone")
	h.ok(not fx.arrow_nodes[0].visible, "arrow mesh hidden when the arrow ends")


func _test_events(h, w, fx) -> void:
	var c: Vector3 = w.P.pos + Vector3(2, 1, 0)
	var f0: int = fx.stats.floaters
	var Sets = load("res://scripts/game/settings.gd")
	var shown0: bool = Sets.show_texts
	Sets.show_texts = true # los números de daño solo se dibujan con la opción «Mostrar … textos de combate» (apagada por defecto)
	w.fx({"k": "floater", "p": c, "n": 22.0, "e": "agua"})
	frame(h, w, fx, DT, "floater")
	Sets.show_texts = shown0
	h.eq(fx.stats.floaters, f0 + 1, "damage number spawned")
	var lb = null
	for e in fx.trans:
		if e.k == "floater":
			lb = e.node
	h.ok(lb is Label3D and lb.text == "22", "damage number text '22'")
	if lb is Label3D:
		var ec := Color(Ref.t("EL").agua.c)
		h.ok(Color(lb.modulate.r, lb.modulate.g, lb.modulate.b).is_equal_approx(ec), "damage number coloured like EL.agua")
	for k in 70:
		frame(h, w, fx, DT, "floater fade")
	h.eq(fx.count_trans("floater"), 0, "damage number removed after 1 s")
	var s0: int = fx.stats.slashes
	w.fx({"k": "slash", "p": w.P.pos, "f": 0.0, "w": "mandoble", "big": true, "sd": 1, "glow": ""})
	frame(h, w, fx, DT, "slash")
	h.eq(fx.stats.slashes, s0 + 1, "slash arc spawned")
	h.ok(fx.take_shake() >= 0.45, "mandoble potente asks for shake .45")
	for k in 30:
		frame(h, w, fx, DT, "slash fade")
	h.eq(fx.count_trans("slash"), 0, "slash arc removed after .32 s")
	w.fx({"k": "tele", "x": w.P.pos.x, "z": w.P.pos.z, "r": 5.0, "d": 0.5, "c": "#ffe14a"})
	frame(h, w, fx, DT, "tele")
	h.eq(fx.count_trans("tele"), 1, "boss telegraph ring")
	for k in 40:
		frame(h, w, fx, DT, "tele fade")
	h.eq(fx.count_trans("tele"), 0, "telegraph removed after d")
	var l0: int = fx.stats.levelups
	w.P.lvl += 1
	frame(h, w, fx, DT, "levelup")
	h.eq(fx.stats.levelups, l0 + 1, "level-up burst")
	var p0: int = fx.stats.pickups
	w.loot.append({"id": "lt1", "item": "cristal", "n": 1, "x": w.P.pos.x + 1, "y": w.P.pos.y + 0.5, "z": w.P.pos.z, "t": 0.0})
	frame(h, w, fx, DT, "loot")
	w.loot.clear()
	frame(h, w, fx, DT, "loot picked")
	h.eq(fx.stats.pickups, p0 + 1, "loot pickup sparkle")
	var n0: int = fx.parts.parts.size()
	w.fx({"k": "die", "p": c, "c": "#ff0000"})
	w.fx({"k": "burst", "p": c, "c": "#c8302a"})
	frame(h, w, fx, 0.0, "die")
	h.eq(fx.parts.parts.size(), n0 + 16 + 20, "die (16 dust: the body stays, main.gd corpses) + trap burst (20) particles")
	w.fx({"k": "win", "n": "Lobo Alfa"})
	frame(h, w, fx, DT, "win")
	h.eq(w.last_msg(), "¡Lobo Alfa derrotado!", "bossFx win message")
