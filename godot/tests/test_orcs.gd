## Orco / Orco jefe (not in the reference): table entries and KINDS order, mk_mob, the generic mobs.gd
## chase/melee driving them (with scripts/sim/orcs.gd's aggro, called after w.sim like world.gd's hook),
## warband spawning (biomes, plaza/fire/camp distances, global cap, host-only, timer, rnd untouched when
## nothing can spawn), the admin aliases, and the glTF visual (model, Hand.R sword, clip per state).
## Headless: nothing here can judge how the model or its animations look.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Orcs := preload("res://scripts/sim/orcs.gd")
const Adm := preload("res://scripts/sim/admin.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const MM := preload("res://scripts/game/mob_models.gd")

const DT := 1.0 / 60.0
const DAY_T := 0.5
const NIGHT_T := 0.0

const REF_KINDS := ["golem", "lobo", "jabali", "espectro", "titan", "alfa", "ciervo", "oso", "arana", "escorpion",
	"wyvern", "gob_gue", "gob_exp", "gob_arq", "gob_cha", "gob_esc", "gob_rey"]


class FakeClient extends RefCounted:
	func role() -> String:
		return "client"

	func plist_remotes() -> Array:
		return []


func run(h) -> void:
	_table(h)
	_mk_mob(h)
	_ai(h)
	_spots(h)
	_spawning(h)
	_admin(h)
	_assets(h)
	_visual(h)
	_fallback(h)
	h.finished = true


# ---------------------------------------------------------------- helpers
func _flat(biome: String, min_d: float) -> Vector2:
	for i in 4000:
		var a := i * 0.37
		var r := min_d + i * 0.35
		var x := sin(a) * r
		var z := cos(a) * r
		if absf(x) > Terrain.HALF - 60 or absf(z) > Terrain.HALF - 60:
			continue
		if Terrain.biome(x, z) != biome or Terrain.slope_at(x, z) > 0.25 or Terrain.ground(x, z) < 1.0:
			continue
		var ok := true
		for k in 8:
			var px := x + sin(k * 0.785) * 12
			var pz := z + cos(k * 0.785) * 12
			if Terrain.biome(px, pz) != biome or Terrain.slope_at(px, pz) > 0.3 or Terrain.ground(px, pz) < 1.0:
				ok = false
		if ok:
			return Vector2(x, z)
	return Vector2.INF


func _world(night: bool, at: Vector2) -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = NIGHT_T if night else DAY_T
	w.P.pos = Vector3(at.x, Terrain.ground(at.x, at.y), at.y)
	w.P.food = 20.0
	return w


# ---------------------------------------------------------------- table
func _table(h) -> void:
	var kinds: Array = Ref.t("KINDS")
	h.eq(kinds.slice(0, 17), REF_KINDS, "KINDS keeps the reference's 17 kinds in order (network index)")
	h.eq(kinds.size(), 45 + load("res://scripts/data/oath_kinds.gd").ORDER.size() + load("res://scripts/data/boar_kinds.gd").ORDER.size() + load("res://scripts/data/shadow_kinds.gd").ORDER.size() + load("res://scripts/data/wolf_kinds.gd").ORDER.size() + load("res://scripts/data/wyvern_kinds.gd").ORDER.size() + load("res://scripts/data/fox_kinds.gd").ORDER.size() + load("res://scripts/data/knight_kinds.gd").ORDER.size() + load("res://scripts/data/men_kinds.gd").ORDER.filter(func(k): return not load("res://scripts/data/knight_kinds.gd").ORDER.has(k)).size(), "KINDS has 19 entries + 24 civ kinds + caballero_espectral + dragon_negro")
	h.eq(kinds.find("orco"), 17, "orco appended at index 17")
	h.eq(kinds.find("orco_jefe"), 18, "orco_jefe appended at index 18 (end)")
	var o: Dictionary = Ref.mob("orco")
	var j: Dictionary = Ref.mob("orco_jefe")
	var gob: Dictionary = Ref.mob("gob_gue")
	var oso: Dictionary = Ref.mob("oso")
	h.eq(String(o.n), "Orco", "MOB.orco.n")
	h.eq(String(j.n), "Orco jefe", "MOB.orco_jefe.n")
	for k in ["hp", "dmg", "xp"]:
		h.ok(float(o[k]) > float(gob[k]) and float(o[k]) < float(oso[k]), "orco %s between goblin guerrero and oso" % k)
	h.ok(float(o.cd) >= float(gob.cd) and float(o.cd) <= float(oso.cd), "orco cd between goblin guerrero and oso")
	h.ok(float(o.spd) > 5.0 and float(o.spd) < float(gob.spd), "orco a bit slower than a goblin guerrero")
	h.ok(float(j.hp) > float(o.hp) and float(j.dmg) > float(o.dmg) and float(j.xp) > float(o.xp), "orco jefe stronger than orco")
	h.ok(not o.has("gob") and not o.has("boss") and not j.has("gob") and not j.has("boss"), "orcs use the generic melee path (no gob/boss)")
	var items: Dictionary = Ref.t("ITEMS")
	for d in [o, j]:
		h.ok(items.has(d.loot) and items.has(d.loot2), "%s loot items exist" % d.n)
		for dr in d.get("drops", []):
			h.ok(items.has(dr[0]), "%s drop %s exists" % [d.n, dr[0]])
	h.ok(Ref.tame("orco").is_empty() and Ref.mount("orco").is_empty(), "orcs are not tameable/mountable")


func _mk_mob(h) -> void:
	var w = World.new()
	var o: Dictionary = Mobs.mk_mob(w, "orco", 300, 300, null, {"lvl": 1, "rar": 0})
	h.eq(o.kind, "orco", "mk_mob orco: kind")
	h.eq(float(o.hp), 110.0, "mk_mob orco: hp L1 common")
	h.near(float(o.dm), 14.0, 1e-9, "mk_mob orco: dm L1 common")
	h.near(float(o.vscale), 1.1, 1e-9, "mk_mob orco: scale MOB.sc")
	h.ok(not o.gob and not o.boss and w.ents.has(o), "mk_mob orco: wild, in w.ents")
	var j: Dictionary = Mobs.mk_mob(w, "orco_jefe", 300, 305, null, {"lvl": 10, "rar": 2})
	var s := Mobs.mob_stats(Ref.mob("orco_jefe"), 10, Ref.t("RARS")[2])
	h.eq(float(j.hp), float(s.hp), "mk_mob orco_jefe: reference stat formula")
	h.eq(Combat.mob_name(o), "Orco", "mob_name orco")
	h.eq(Combat.mob_name(j), "Orco jefe", "mob_name orco_jefe")
	var ov = load("res://scripts/game/mob_overlay.gd")
	h.eq(ov.mob_name(j), "Orco jefe", "mob_overlay label Orco jefe")


# ---------------------------------------------------------------- AI
func _ai(h) -> void:
	var spot := _flat("pradera", 50)
	h.ok(spot != Vector2.INF, "found a flat meadow spot")
	if spot == Vector2.INF:
		return
	var dir := spot.normalized()
	# chase: orc 12 m away
	var w = _world(false, spot + dir * 12)
	var o: Dictionary = Mobs.mk_mob(w, "orco", spot.x, spot.y, null, {"lvl": 1, "rar": 0})
	o.wt = 1000.0
	o.wmove = false
	o.atk = 50.0
	o.rot_y = atan2(dir.x, dir.y) # npc_ai.gd perception: orcs must see you (it faces the player)
	for i in 90: # npc_ai.gd: it takes about a second to notice you ("?" then "!")
		w.sim(DT)
		Orcs.spawn_tick(w, DT)
		if int(o.get("aws", 0)) >= 2:
			break
	o.pos = Vector3(spot.x, o.pos.y, spot.y) # measure the chase from the same 12 m
	var d0 := JS.hypot(w.P.pos.x - o.pos.x, w.P.pos.z - o.pos.z)
	for i in 30:
		w.sim(DT)
		Orcs.spawn_tick(w, DT)
	var d1 := JS.hypot(w.P.pos.x - o.pos.x, w.P.pos.z - o.pos.z)
	h.ok(o.angry > 0, "orc within AGGRO is kept angry by orcs.gd")
	h.ok(d1 < d0 - 1.0, "orc chases the player (%.2f → %.2f m)" % [d0, d1])
	h.ok(o.mv > 3.0, "orc runs at speed (mv %.2f)" % o.mv)
	# attack: once in reach it duels (duel_ai.gd) and lands a blow after a readable windup
	o.atk = 0.0
	var hp0: float = w.P.hp
	var hit := false
	for i in 240:
		w.sim(DT)
		Orcs.spawn_tick(w, DT)
		if w.P.hp < hp0:
			hit = true
			break
	h.ok(hit, "orc reaches and hits the player (hp %.1f → %.1f)" % [hp0, w.P.hp])
	h.ok(o.has("ml") and int(o.ml.get("swings", 0)) >= 1, "the blow came out of a duel swing (windup, release)")
	# out of range (40 m) and not angry: no chase
	var w2 = _world(false, spot + dir * 40)
	var o2: Dictionary = Mobs.mk_mob(w2, "orco", spot.x, spot.y, null, {"lvl": 1, "rar": 0})
	o2.wt = 1000.0
	o2.wmove = false
	for i in 30:
		w2.sim(DT)
		Orcs.spawn_tick(w2, DT)
	h.ok(o2.angry == 0.0 and o2.mv < 0.1, "orc 40 m away stays put")
	# /ai off: aggro helper does nothing
	var w3 = _world(false, spot + dir * 10)
	var o3: Dictionary = Mobs.mk_mob(w3, "orco", spot.x, spot.y, null, {"lvl": 1, "rar": 0})
	w3.P.adm.noai = true
	Orcs.spawn_tick(w3, DT)
	h.eq(o3.angry, 0.0, "/ai off: no orc aggro")


# ---------------------------------------------------------------- spawn rules
func _spots(h) -> void:
	var w = World.new()
	var tun := _flat("tundra", 120)
	var des := _flat("desierto", 120)
	var mea := _flat("pradera", 120)
	h.ok(tun != Vector2.INF and des != Vector2.INF and mea != Vector2.INF, "found tundra/desert/meadow spots")
	h.ok(Orcs.spot_ok(w, tun.x, tun.y), "tundra spot allowed")
	h.ok(not Orcs.spot_ok(w, des.x, des.y), "desert refused")
	h.ok(not Orcs.spot_ok(w, mea.x, mea.y), "open meadow (no trees) refused")
	h.ok(not Orcs.spot_ok(w, 0, Terrain.PLAZA + 30), "near the plaza refused")
	# forest: same meadow point with trees around
	for i in 6:
		w.trees.append({"x": mea.x + sin(i) * 6, "z": mea.y + cos(i) * 6, "removed": false})
	h.ok(Orcs.is_forest(w, mea.x, mea.y), "meadow with >= 4 trees within 14 m is forest")
	h.ok(Orcs.spot_ok(w, mea.x, mea.y), "forest spot allowed")
	for t in w.trees:
		t.removed = true
	h.ok(not Orcs.is_forest(w, mea.x, mea.y), "felled trees do not count")
	w.fires.append({"x": tun.x + 10, "y": 0.0, "z": tun.y})
	h.ok(not Orcs.spot_ok(w, tun.x, tun.y), "near a fire refused")
	w.fires.clear()
	w.camps.append({"x": tun.x + 30, "z": tun.y, "R": 20.0})
	h.ok(not Orcs.spot_ok(w, tun.x, tun.y), "near a goblin camp refused")


func _rnd_same(a, b) -> bool:
	return a.r() == b.r()


func _spawning(h) -> void:
	var tun := _flat("tundra", 160)
	if tun == Vector2.INF:
		h.ok(false, "tundra spot for spawning")
		return
	# warbands only in allowed spots, 2-4 orcos + at most one jefe, one band id
	var bands := 0
	var jefes := 0
	var sizes := {}
	for seed in 40:
		var w = _world(true, tun)
		w.rnd = JS.mulberry(1000 + seed)
		var got: Array = Orcs.try_band(w, true)
		if got.is_empty():
			continue
		bands += 1
		var nj := 0
		var no := 0
		var c: Vector3 = got[0].pos
		for o in got:
			if o.kind == "orco_jefe":
				nj += 1
			elif o.kind == "orco":
				no += 1
			h.ok(o.band == got[0].band, "band id shared")
			h.ok(JS.hypot(o.pos.x - c.x, o.pos.z - c.z) < 5, "band members close together")
		h.ok(Orcs.spot_ok(w, c.x, c.z), "band leader on an allowed spot (seed %d)" % seed)
		var dp := JS.hypot(c.x - w.P.pos.x, c.z - w.P.pos.z)
		h.ok(dp >= 49 and dp <= 86, "band 50-85 m from the player (%.1f)" % dp)
		h.ok(no >= 2 and no <= 4 and nj <= 1, "2-4 orcos + at most 1 jefe (%d + %d)" % [no, nj])
		jefes += nj
		sizes[no] = true
	h.ok(bands >= 10, "night attempts in tundra spawn bands (%d/40)" % bands)
	h.ok(jefes >= 1, "an orco jefe appears sometimes (%d)" % jefes)
	h.ok(sizes.size() >= 2, "band size varies (%s)" % str(sizes.keys()))
	# desert player: bands never land in the desert
	var des := _flat("desierto", 400)
	if des != Vector2.INF:
		for seed in 20:
			var wd = _world(true, des)
			wd.rnd = JS.mulberry(2000 + seed)
			for o in Orcs.try_band(wd, true):
				h.ok(Terrain.biome(o.pos.x, o.pos.z) != "desierto", "no orc spawned in the desert")
	# global cap: full → no spawn and no rnd draw
	var wf = _world(true, tun)
	var twin = _world(true, tun)
	var cap: int = Orcs.cap(wf)
	h.eq(cap, 14, "night cap 14 (single player)")
	for i in cap - 1:
		Mobs.mk_mob(wf, "lobo", tun.x + 30 + i, tun.y, null, {"lvl": 1, "rar": 0})
		Mobs.mk_mob(twin, "lobo", tun.x + 30 + i, tun.y, null, {"lvl": 1, "rar": 0})
	h.ok(Orcs.try_band(wf, true).is_empty(), "no band when the cap leaves room for < 2")
	h.ok(_rnd_same(wf, twin), "no rnd drawn when the cap is full")
	# room for 3 → band trimmed to 3
	var wt = _world(true, tun)
	for i in cap - 3:
		Mobs.mk_mob(wt, "lobo", tun.x + 30 + i, tun.y, null, {"lvl": 1, "rar": 0})
	var trimmed := 0
	for k in 20:
		var got: Array = Orcs.try_band(wt, true)
		if not got.is_empty():
			trimmed = got.size()
			break
	h.ok(trimmed >= 2 and trimmed <= 3, "band trimmed to the room left under the cap (%d)" % trimmed)
	h.ok(Orcs.capped_count(wt) <= cap, "cap respected after spawning (%d <= %d)" % [Orcs.capped_count(wt), cap])
	# tamed / camp / boss creatures do not count
	var wc = _world(false, tun)
	var pet := Mobs.mk_mob(wc, "lobo", tun.x, tun.y, null, {"lvl": 1, "rar": 0})
	pet.tame = true
	h.eq(Orcs.capped_count(wc), 0, "tamed creatures do not count toward the cap")
	# timer: no attempts (no rnd) before SPAWN_FIRST, one attempt after; host-only; spawning flag
	var wa = _world(true, tun)
	var wb = _world(true, tun)
	wa.spawning = true
	for i in 19:
		Orcs.spawn_tick(wa, 1.0)
	h.ok(_rnd_same(wa, wb), "spawn_tick draws nothing before its first timer")
	var wn = _world(true, tun)
	wn.spawning = true
	var n_before: int = wn.ents.size()
	var spawned := false
	for i in 400:
		Orcs.spawn_tick(wn, 1.0)
		if Orcs.orc_count(wn) > 0:
			spawned = true
			break
	h.ok(spawned, "spawn_tick eventually spawns a warband at night")
	h.ok(Orcs.orc_count(wn) <= Orcs.MAX_ORCS and Orcs.capped_count(wn) <= Orcs.cap(wn), "MAX_ORCS and cap hold")
	var wcl = _world(true, tun)
	wcl.spawning = true
	wcl.set_meta("coop", FakeClient.new())
	for i in 200:
		Orcs.spawn_tick(wcl, 1.0)
	h.eq(Orcs.orc_count(wcl), 0, "co-op client never spawns orcs")
	wcl.remove_meta("coop")
	var woff = _world(true, tun)
	for i in 200:
		Orcs.spawn_tick(woff, 1.0) # spawning == false
	h.eq(Orcs.orc_count(woff), 0, "w.spawning false: no warbands")
	h.ok(n_before == 0, "fresh world starts without creatures")


# ---------------------------------------------------------------- admin
func _admin(h) -> void:
	var w = World.new()
	w.P.pos = Vector3(200, Terrain.ground(200, 200), 200)
	var out: String = Adm.run_cmd(w, "/spawn orco_salvaje 3")
	h.eq(out, "3 criaturas creadas", "/spawn orco_salvaje 3 (orco = race now) feedback")
	h.eq(Orcs.orc_count(w), 3, "/spawn orco_salvaje 3 (orco = race now) → 3 orcs")
	Adm.run_cmd(w, "/spawn orco_jefe")
	Adm.run_cmd(w, "/spawn jefe 2")
	var nj := 0
	for o in w.ents:
		if o.kind == "orco_jefe":
			nj += 1
	h.eq(nj, 3, "/spawn orco_jefe and /spawn jefe 2 → 3 jefes")
	h.ok(Adm.run_cmd(w, "/spawn nada").contains("orco"), "creature list names orco")


# ---------------------------------------------------------------- assets / visual
func _assets(h) -> void:
	var total := 0
	for f in ["orco.gltf", "orco.bin", "orco_jefe.gltf", "orco_jefe.bin"]:
		var p: String = "res://assets/orc/" + f
		h.ok(FileAccess.file_exists(p), "asset " + f)
		var fa := FileAccess.open(p, FileAccess.READ)
		if fa:
			total += fa.get_length()
			if f.ends_with(".gltf"):
				var txt := fa.get_as_text().to_lower()
				h.ok(not txt.contains("uruk") and not txt.contains("mordor"), f + ": no setting-specific names")
	h.ok(total > 0 and total < 20 * 1024 * 1024, "orc assets < 20 MB (%d bytes)" % total)


func _visual(h) -> void:
	# orco y orco_jefe llevan ahora el orco con esqueleto (orc_rig.gd, sus pruebas en test_orc_rig.gd); aquí, el modelo de
	# antes, que sigue siendo la alternativa si falta el GLB
	var OrcRig = load("res://scripts/game/orc_rig.gd")
	for k in ["orco", "orco_jefe"]:
		var nv = CreatureVisual.new()
		nv.setup(k)
		h.ok(nv.has_meta("orc_glb") == OrcRig.available(), "%s: the rigged orc when its GLB is there" % k)
		nv.free()
	OrcRig.off = true
	_visual_old(h)
	OrcRig.off = false


func _visual_old(h) -> void:
	for k in ["orco", "orco_jefe"]:
		var cv = CreatureVisual.new()
		cv.setup(k)
		h.tree.root.add_child(cv)
		h.ok(cv.orc and not cv.wild, "%s: glTF model bound" % k)
		h.ok(cv.get_node_or_null("OrcModel") != null and not cv.has_meta("mm_model"), "%s: OrcModel, not the procedural fallback" % k)
		var ap: AnimationPlayer = cv.anim_player
		h.ok(ap != null, "%s: AnimationPlayer" % k)
		if ap == null:
			cv.free()
			continue
		for nm in ["Idle", "March", "Attack"]:
			h.ok(ap.has_animation(nm), "%s: clip %s" % [k, nm])
		h.eq(ap.get_animation("Idle").loop_mode, Animation.LOOP_LINEAR, "%s: Idle loops" % k)
		h.eq(ap.get_animation("March").loop_mode, Animation.LOOP_LINEAR, "%s: March loops" % k)
		var skel := cv.find_child("Skeleton3D", true, false) as Skeleton3D
		h.ok(skel != null and skel.get_bone_count() == 17 and skel.find_bone("Hand.R") >= 0, "%s: 17-bone skeleton with Hand.R" % k)
		var sw: Node3D = cv.sword
		h.ok(sw != null, "%s: sword node" % k)
		if sw:
			var ba := sw.get_parent() as BoneAttachment3D
			h.ok(ba != null and ba.bone_name == "Hand.R", "%s: sword on the Hand.R bone attachment" % k)
			h.ok(sw.has_meta("orc_sword"), "%s: sword tagged" % k)
			h.ok(sw is MeshInstance3D and (sw as MeshInstance3D).mesh != null, "%s: sword has a mesh" % k)
		if k == "orco_jefe":
			h.ok(sw != null and sw.name == "High_Orc_Cleaver", "orco_jefe: the boss carries its modeled cleaver")
		# per-instance materials (hit flash)
		var surface_count := 0
		for mesh_node in cv.find_children("*", "MeshInstance3D", true, false):
			var inst := mesh_node as MeshInstance3D
			if inst.mesh:
				surface_count += inst.mesh.get_surface_count()
		h.ok(surface_count > 0 and cv.mats.size() == surface_count, "%s: flash covers every mesh surface (%d)" % [k, surface_count])
		var other = CreatureVisual.new()
		other.setup(k)
		h.ok(other.mats.size() == cv.mats.size() and other.mats[0] != cv.mats[0], "%s: materials are per instance" % k)
		cv.set_flash(1.0, "#ff0000")
		h.ok((cv.mats[0] as StandardMaterial3D).emission_enabled and not (other.mats[0] as StandardMaterial3D).emission_enabled, "%s: flash stays on this orc" % k)
		cv.set_flash(0.0, "#ff0000")
		other.free()
		# clip by state
		h.eq(CreatureVisual.orc_anim_for(false, false), "Idle", "orc_anim_for idle")
		h.eq(CreatureVisual.orc_anim_for(true, false), "March", "orc_anim_for moving")
		h.eq(CreatureVisual.orc_anim_for(true, true), "Attack", "orc_anim_for attacking (moving)")
		h.eq(CreatureVisual.orc_anim_for(false, true), "Attack", "orc_anim_for attacking")
		var cd := float(Ref.mob(k).cd)
		var o := {"wob": 0.3, "pose": 0, "atk": 0.5}
		cv.anim(o, 0.0, 0.0, DT)
		h.eq(cv.orc_anim, "Idle", "%s: standing → Idle" % k)
		h.eq(String(ap.current_animation), "ual/idle", "%s: player on the pack idle (elf_motion.gd)" % k)
		cv.anim(o, 6.0, DT, DT)
		h.eq(cv.orc_anim, "March", "%s: moving → March" % k)
		h.ok(String(ap.current_animation) in ["ual/jog", "ual/sprint"], "%s: player on a running gait (%s)" % [k, ap.current_animation])
		o.atk = cd # the sim just landed a hit (atk reset to MOB.cd)
		cv.anim(o, 6.0, 2 * DT, DT)
		h.eq(cv.orc_anim, "Attack", "%s: hit → Attack" % k)
		h.ok(String(ap.current_animation).begins_with("ual/sword"), "%s: player on a sword swing (%s)" % [k, ap.current_animation])
		for i in 60:
			o.atk = cd - (i + 1) * DT
			cv.anim(o, 0.0, (3 + i) * DT, DT)
		h.eq(cv.orc_anim, "Idle", "%s: back to Idle after the swing" % k)
		# co-op client: only pose is synced
		o.pose = 1
		cv.anim(o, 0.0, 1.0, DT)
		h.eq(cv.orc_anim, "Attack", "%s: pose 1 (client) → Attack" % k)
		cv.free()


func _fallback(h) -> void:
	# procedural sword on an empty right hand
	var skel := Skeleton3D.new()
	skel.add_bone("Root")
	skel.add_bone("Hand.R")
	skel.set_bone_parent(1, 0)
	var sw: Node3D = CreatureVisual.attach_sword(skel)
	h.ok(sw != null and sw.name == "Sword", "attach_sword builds a procedural sword on an empty hand")
	if sw:
		var ba := sw.get_parent() as BoneAttachment3D
		h.ok(ba != null and ba.bone_name == "Hand.R", "procedural sword under a Hand.R BoneAttachment3D")
		h.ok(sw.find_children("*", "MeshInstance3D", true, false).size() == 3, "procedural sword: grip, guard, blade")
	skel.free()
	# procedural model (used when the glTF cannot load)
	for k in ["orco", "orco_jefe"]:
		var m: Node3D = MM.build(k)
		var ex: Dictionary = m.get_meta("extra")
		h.eq((m.get_meta("legs") as Array).size(), 2, "%s fallback: 2 legs" % k)
		h.ok(ex.get("aL") != null and ex.get("aR") != null and ex.get("torso") != null and ex.get("head") != null, "%s fallback: pivots" % k)
		h.ok(ex.get("sword") != null and m.find_child("HandR", true, false).is_ancestor_of(ex.sword), "%s fallback: sword in HandR" % k)
		h.ok((m.get_meta("mats") as Array).size() > 0, "%s fallback: flash materials" % k)
		var empty := 0
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or mi.mesh.get_surface_count() == 0:
				empty += 1
		h.eq(empty, 0, "%s fallback: no empty meshes" % k)
		m.free()
