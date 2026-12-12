## Performance levels of detail (headless): mobs.gd AI LOD tiers (_lod_k, busy creatures keep the fine grain and
## the dt they skipped), creature_visual.gd set_flash settling once cleared, and main.gd _trim_shadows hiding
## small creature parts at a distance (also on a model rebuilt after setup).
extends RefCounted

const Terrain := preload("res://scripts/world/terrain.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const BrainsT := preload("res://tests/test_npc_brains.gd")


func run(h) -> void:
	_lod_tiers(h)
	_lod_tick(h)
	_flash(h)
	_detail(h)
	_offscreen(h)
	h.finished = true


func _lod_tiers(h) -> void:
	var w = World.new()
	w.spawning = false
	var o: Dictionary = Mobs.mk_mob(w, "lobo", 0.0, 0.0, null, {"lvl": 3, "rar": 0})
	var at := func(d: float) -> int:
		o.pos = Vector3(d, 0.0, 0.0)
		return Mobs._lod_k(o, [Vector3.ZERO])
	o.angry = 0.0
	h.eq(at.call(20.0), 1, "idle at 20 m: every frame")
	h.eq(at.call(40.0), 2, "idle at 40 m: every 2nd frame")
	h.eq(at.call(70.0), 3, "idle at 70 m: every 3rd frame")
	h.eq(at.call(120.0), 5, "idle at 120 m: every 5th frame")
	h.eq(at.call(200.0), 8, "idle at 200 m: every 8th frame")
	o.angry = 3.0
	h.eq(at.call(40.0), 1, "angry at 40 m: every frame")
	h.eq(at.call(100.0), 2, "angry at 100 m: every 2nd frame (as before)")
	h.eq(at.call(200.0), 4, "angry at 200 m: every 4th frame (as before)")
	o.angry = 0.0
	o.flash = 0.2
	h.eq(at.call(40.0), 1, "just hit at 40 m: every frame")
	o.flash = 0.0
	o.aws = 1
	h.eq(at.call(40.0), 1, "suspicious at 40 m: every frame")
	o.aws = 0
	o.tame = true
	h.eq(at.call(200.0), 1, "a pet: always every frame")


## With w.ai_lod an idle creature 40 m away skips frames and banks the dt (o.ldt); an engaged one does not.
func _lod_tick(h) -> void:
	var spot: Vector2 = BrainsT.new()._flat(70)
	var w = World.new()
	w.spawning = false
	w.ai_lod = true
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	var idle: Dictionary = Mobs.mk_mob(w, "ciervo", spot.x + 40.0, spot.y, null, {"lvl": 1, "rar": 0})
	var busy: Dictionary = Mobs.mk_mob(w, "ciervo", spot.x - 40.0, spot.y, null, {"lvl": 1, "rar": 0})
	w.ents.append(idle)
	w.ents.append(busy)
	var skipped := 0
	var busy_skipped := 0
	for i in 8:
		busy.angry = 5.0
		Mobs.update_mobs(w, 1.0 / 60.0, float(i) / 60.0)
		if float(idle.get("ldt", 0.0)) > 0:
			skipped += 1
		if float(busy.get("ldt", 0.0)) > 0:
			busy_skipped += 1
	h.eq(skipped, 4, "idle creature at 40 m skipped every other frame")
	h.eq(busy_skipped, 0, "angry creature at 40 m ran every frame")


func _flash(h) -> void:
	load("res://scripts/game/bear_rig.gd").off = true # el oso de pivotes pasa por la puerta del destello de mats
	var cv = CreatureVisual.new()
	cv.setup("oso")
	load("res://scripts/game/bear_rig.gd").off = false
	var sm: StandardMaterial3D = null
	for m in cv.mats:
		if m is StandardMaterial3D:
			sm = m
			break
	h.ok(sm != null, "oso has a StandardMaterial3D to flash")
	if sm != null:
		cv.set_flash(0.5, "#ff0000")
		h.ok(sm.emission_enabled, "flash on: emission enabled")
		cv.set_flash(0.0, "#ff0000")
		cv.set_flash(0.0, "#ff0000")
		h.ok(not sm.emission_enabled, "flash off: emission disabled")
		h.eq(cv._flash_clear_n, cv.mats.size(), "a clear pass that changed nothing settles the gate")
		cv.set_flash(0.3, "#00ff00")
		h.ok(sm.emission_enabled and sm.emission.g > 0.5, "a new flash after settling still shows")
		cv.set_flash(0.0, "#00ff00")
		cv.set_flash(0.0, "#00ff00")
		h.ok(not sm.emission_enabled, "and clears again")
	cv.free()


func _detail(h) -> void:
	var main = load("res://scripts/game/main.gd").new()
	var v = CreatureVisual.new()
	h.tree.root.add_child(v)
	v.setup("jabali_acorazado")
	h.ok(v.has_meta("retrim"), "a procedural model asks main.gd to trim its parts")
	v.remove_meta("retrim")
	main._trim_shadows(v, 1.0)
	var small_ok := true
	var big_ok := true
	var n_small := 0
	for g in v.find_children("*", "MeshInstance3D", true, false):
		var mi := g as MeshInstance3D
		if mi.mesh == null:
			continue
		var ab: AABB = mi.get_aabb()
		var s: Vector3 = mi.global_transform.basis.get_scale()
		var big: float = maxf(ab.size.x * absf(s.x), maxf(ab.size.y * absf(s.y), ab.size.z * absf(s.z)))
		if big < main.DETAIL_MAX:
			n_small += 1
			small_ok = small_ok and mi.visibility_range_end >= main.DETAIL_MIN_RANGE
		else:
			big_ok = big_ok and mi.visibility_range_end == 0.0
	h.ok(n_small > 0, "a dwarf has small parts (%d)" % n_small)
	h.ok(small_ok, "small parts end at a distance")
	h.ok(big_ok, "large parts are always drawn")
	v.free()
	main.free()


## main.gd _anim_lod fuera del encuadre: una criatura fuera de cámara se posa cada OFF_LOD fotogramas; un jefe cada 2
## (y cada uno echando fuego); mascotas, monturas y jinetes siempre. _vis_rad mide la esfera del modelo una vez.
func _offscreen(h) -> void:
	var main = load("res://scripts/game/main.gd").new()
	var fr := [Plane(Vector3.RIGHT, 10.0)] # fuera: x > 10 + radio
	var o := {"pos": Vector3(0, 0, 0), "boss": false, "tame": false, "ridden": false}
	h.eq(main._anim_lod(o, Vector3.ZERO, fr, 2.0), 1, "on screen, close: every frame")
	h.eq(main._anim_lod(o, Vector3.ZERO, [], 2.0), 1, "no camera planes: every frame")
	o.pos = Vector3(11.5, 0, 0)
	h.eq(main._anim_lod(o, Vector3.ZERO, fr, 2.0), 1, "sphere still touching the view: every frame")
	o.pos = Vector3(30, 0, 0)
	h.eq(main._anim_lod(o, Vector3.ZERO, fr, 2.0), main.OFF_LOD, "off screen: every OFF_LOD frames")
	o.pos = Vector3(30, 0, 100)
	h.eq(main._anim_lod(o, Vector3.ZERO, fr, 2.0), main.OFF_LOD, "off screen and far: OFF_LOD (not slower)")
	o.boss = true
	h.eq(main._anim_lod(o, Vector3.ZERO, fr, 2.0), 2, "boss off screen: every 2nd frame")
	o.br = {"on": true}
	h.eq(main._anim_lod(o, Vector3.ZERO, fr, 2.0), 1, "boss breathing fire: every frame")
	o.pos = Vector3(0, 0, 0)
	o.erase("br")
	h.eq(main._anim_lod(o, Vector3.ZERO, fr, 2.0), 1, "boss on screen: every frame")
	o.boss = false
	o.tame = true
	o.pos = Vector3(30, 0, 0)
	h.eq(main._anim_lod(o, Vector3.ZERO, fr, 2.0), 1, "pet off screen: every frame")
	var v = CreatureVisual.new()
	h.tree.root.add_child(v)
	v.setup("lobo")
	var r: float = main._vis_rad(v)
	h.ok(r > 1.5 and r < 8.0, "wolf bounding radius %.2f" % r)
	v.scale = Vector3.ONE * 2.0
	h.ok(absf(main._vis_rad(v) - r * 2.0) < 0.01, "radius follows the creature's scale")
	v.free()
	main.free()

