## Scene-level smoke test (headless, so it cannot judge visuals): instantiates scenes/main.tscn, waits for
## the threaded terrain mesh, spawns a wolf and a boar, and checks that the GLB wildlife pivots are bound,
## that visuals follow the sim, and that riding creates the mount visual. Drives main._process directly.
extends RefCounted

const Mobs := preload("res://scripts/sim/mobs.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")


func run(h) -> void:
	# GLB structure (the wolf has its own skeleton and clips now: test_wolf_rig.gd)
	for k in ["jabali"]:
		var cv = CreatureVisual.new()
		cv.setup(k)
		h.ok(cv.wild, k + ": GLB model bound (not the placeholder)")
		h.eq(cv.legs.size(), 4, k + ": 4 leg pivots")
		h.ok(cv.head != null and cv.jaw != null and cv.torso != null and cv.tail != null, k + ": head/jaw/torso/tail pivots")
		if cv.legs.size() == 4:
			h.eq(String(cv.legs[0].name), k + "LegRearL", k + ": leg order matches reference [RearL, FrontL, RearR, FrontR]")
			h.eq(String(cv.legs[1].name), k + "LegFrontL", k + ": leg 1 FrontL")
		h.ok(cv.jaw != null and cv.jaw.get_parent() == cv.head, k + ": jaw is a child of head")
		var o := {"wob": 0.3, "pose": 1}
		var jaw0: float = cv.jaw.rotation.x if cv.jaw else 0.0
		for i in 30:
			cv.anim(o, 8.0, i / 60.0, 1 / 60.0)
		h.ok(cv.jaw != null and cv.jaw.rotation.x > jaw0, k + ": bite opens the jaw")
		h.ok(absf(cv.legs[0].rotation.x) > 0.0, k + ": legs swing when moving")
		cv.free()
	var tree: SceneTree = h.tree
	var main = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(main)
	h.ok(main.world != null, "main scene created the world")
	h.ok(not main.world.generated, "sim world waits for the threaded generation")
	main.finish_terrain(true)
	main.finish_world(true)
	h.ok(main.world.generated, "generated world swapped in")
	if not main.FLORA: # petición del usuario, «de momento»: sin árboles, cactus ni rocas (main.gd FLORA)
		h.eq(main.world.trees.size() + main.world.rocks.size() + main.world.cacti.size(), 0, "FLORA off: no trees, rocks or cacti")
	else:
		h.eq(main.world.trees.size(), 1500, "scene world has the reference's 1500 trees")
		h.ok(main.props != null and main.props.trees_mm.size() >= 3, "tree multimeshes built")
		if main.props != null and main.props.trees_mm.size() >= 3:
			h.eq(main.props.trees_mm[0].instance_count, 1500, "one trunk instance per tree")
			var tot := 0
			for k in range(1, main.props.trees_mm.size()):
				tot += main.props.trees_mm[k].instance_count
			h.eq(tot, 1500, "tree variants = trees")
			h.eq(main.props.trees_mm.size(), 5, "glTF trees: pino, roble, cipres, olivo")
			h.ok(main.props.trees_mm[1].mesh is ArrayMesh and main.props.trees_mm[1].mesh.get_faces().size() > 900, "pino comes from arboles.glb")
			var t0: Dictionary = main.world.trees[0]
			h.ok(main.props.tree_shown[0].origin.distance_to(Vector3(t0.x, t0.h - 0.2, t0.z)) < 1e-3, "tree 0 at (x, h-.2, z)")
			t0.removed = true
			main.props.sync_removed(main.world)
			h.ok(main.props.tree_shown[0].basis.determinant() == 0.0, "felled tree hidden (headless: checks the transform handed to the MultiMesh)")
			t0.removed = false
			main.props.sync_removed(main.world)
			h.ok(main.props.tree_shown[0].origin.distance_to(Vector3(t0.x, t0.h - 0.2, t0.z)) < 1e-3, "regrown tree shown again")
	h.ok(main.terrain_node != null, "terrain mesh built and added")
	if main.terrain_node:
		var arr: Array = main.terrain_node.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		h.ok(verts.size() >= 257 * 257 and verts.size() < 257 * 257 + 80000, "terrain has the (SEG+1)^2 grid + the refined ridges")
		var v: Vector3 = verts[257 * 100 + 37]
		h.near(v.y, Terrain.height(v.x, v.z), 1e-3, "terrain vertex height = H(x,z)")
	var w = main.world
	w.spawning = false
	var P = w.P
	P.pos = Vector3(60, Terrain.ground(60, 0), 0)
	var wolf: Dictionary = Mobs.mk_mob(w, "lobo", 64, 0, null, {"lvl": 1, "rar": 0})
	var boar: Dictionary = Mobs.mk_mob(w, "jabali", 56, 3, null, {"lvl": 1, "rar": 0})
	for i in 60:
		main._process(1 / 60.0)
	h.ok(main.visuals.has(wolf.id) and main.visuals.has(boar.id), "visuals created for wolf and boar")
	if main.visuals.has(wolf.id):
		h.ok(main.visuals[wolf.id].position.distance_to(wolf.pos) < 1e-3, "wolf visual follows sim position")
		h.ok(main.visuals[wolf.id].has_meta("wolf_glb"), "scene wolf uses the new GLB wolf (wolf_rig.gd)")
	load("res://scripts/game/settings.gd").show_texts = true # estas comprobaciones miran los rótulos (Opciones → Mostrar nombres y diálogos)
	main._process(1 / 60.0)
	# mob overlay: mobLabel / drawBar / visibility rules (mundo.html 963-966, 2001-2002)
	var ov = main.overlays.get(wolf.id)
	h.ok(ov != null, "wolf has an overlay (bar + label)")
	if ov != null:
		h.eq(ov.lbl1.text, "Nv 1 · Lobo", "mobLabel line 1")
		h.eq(ov.lbl2.text, "Común · Principiante", "mobLabel line 2 (rarity · tier)")
		h.ok(ov.lbl1.visible, "label visible up close (< 12 m)")
		ov.update(wolf, wolf.pos + Vector3(20, 0, 0)) # player 20 m away: no world tick
		h.ok(not ov.lbl1.visible and not ov.lbl2.visible, "label hidden at 20 m (only shown near)")
		ov.update(wolf, P.pos)
		h.ok(not ov.bar.visible, "bar hidden at full hp")
		load("res://scripts/sim/combat.gd").hurt(w, wolf, 5.0)
		main._process(1 / 60.0)
		h.ok(ov.bar.visible, "bar shown after a hit (barT>0, hp<max)")
		h.near(ov._bar_frac, wolf.hp / wolf.max, 0.003, "bar fill = hp/max")
	Pets.tame_ent(w, wolf, "host")
	Pets.add_pet(w, wolf.id, wolf.kind)
	wolf.pos = P.pos + Vector3(1, 0, 0)
	w.mount_press()
	for i in 200: # walking up to the stirrup and climbing on (pets.gd mount_tick)
		main._process(1 / 60.0)
	h.ok(P.mount != null, "mounted from the scene")
	h.ok(main.mount_vis != null and main.mount_vis.has_meta("wolf_glb"), "mount visual uses the new GLB wolf")
	h.ok(not main.visuals[wolf.id].visible, "ridden pet's own visual hidden")
	h.ok(main.hero.position.y > P.pos.y + 1.0, "hero seated on the mount (MOUNT.lobo.seat)")
	h.eq(main._prompt(), "[H] Bajar de tu lobo", "dismount prompt")
	if ov != null:
		h.ok(not ov.visible, "ridden pet's overlay hidden")
		w.mount_press() # dismount: pet on foot shows 'Tu lobo', no mob label
		for i in 80:
			main._process(1 / 60.0)
		h.ok(ov.visible and not ov.lbl1.visible, "mob label hidden once tame")
		h.ok(ov.pet_lbl.visible and ov.pet_lbl.text == "Tu lobo", "pet label 'Tu lobo'")
		load("res://scripts/game/settings.gd").show_texts = false
		w.mount_press()
		for i in 200:
			main._process(1 / 60.0)
	# a killed enemy leaves its body: it falls over, lies there, then sinks and goes (main.gd _sync_corpses)
	var bv = main.visuals.get(boar.id)
	load("res://scripts/sim/combat.gd").hurt(w, boar, 99999.0)
	main._process(1 / 60.0)
	h.ok(not main.visuals.has(boar.id) and main.corpses.size() == 1 and is_instance_valid(bv), "killed boar: visual kept as a corpse")
	for i in 60:
		main._process(1 / 60.0)
	if main.corpses.size() == 1:
		h.ok(absf(bv.rotation.z) > 1.3, "corpse lies on its side after the fall")
		main.corpses[0].t = main.CORPSE_LIE + main.CORPSE_SINK
		main._process(1 / 60.0)
		h.eq(main.corpses.size(), 0, "corpse removed after lying and sinking")
	P.atk = null
	main.swap_hand()
	h.eq(P.hand, "baculo", "X swaps to the staff")
	h.eq(w.last_msg(), "Empuñas: " + load("res://scripts/data/ref_data.gd").item_name(P.eq.baculo), "swapHand message")
	main.swap_hand()
	h.eq(P.hand, "arma", "X swaps back to the weapon")
	# build mode in the scene: a floor placed through building.gd gets a node; removing it frees the node
	if P.mount != null:
		w.mount_press()
		for i in 80:
			main._process(1 / 60.0)
	load("res://scripts/sim/building.gd").toggle_build(w)
	h.ok(w.bm.on, "B turns build mode on")
	load("res://scripts/sim/building.gd").select_piece(w, 1) # 2 = suelo (PIECES[1])
	w.P.inv["madera"] = 20
	var hit: Vector3 = P.pos + Vector3(0, 0, 4)
	hit.y = Terrain.ground(hit.x, hit.z)
	var placed = load("res://scripts/sim/building.gd").place_build(w, hit)
	h.ok(placed != null, "floor placed (last msg: %s)" % w.last_msg())
	main._process(1 / 60.0)
	h.eq(main.piece_nodes.size(), 1 if placed != null else 0, "piece node created")
	h.eq(main._prompt(), "", "no interact prompt in build mode")
	if placed != null:
		load("res://scripts/sim/building.gd").remove_piece(w, placed.id)
		main._process(1 / 60.0)
		h.eq(main.piece_nodes.size(), 0, "piece node freed after removal")
	load("res://scripts/sim/building.gd").toggle_build(w)
	# V: first-person camera (eye at pos + 1.62 + .15 forward, viewmodel: arms + weapon only), then back
	main.toggle_cam()
	main._process(1 / 60.0)
	h.eq(P.cam, "1p", "V switches to first person")
	h.ok(main.hero.visible and main.hero.model.first_person, "first person: own arms and weapon drawn, head hidden (viewmodel)")
	h.ok(absf(main.cam.position.y - (P.pos.y + 1.62)) < 0.05, "1p eye height 1.62")
	main.toggle_cam()
	main._process(1 / 60.0)
	h.ok(main.hero.visible and P.cam == "3p", "V back to third person")
	main.queue_free()
	h.finished = true
