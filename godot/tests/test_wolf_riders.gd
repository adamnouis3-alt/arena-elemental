## Jinetes de lobo (wolf_riders.gd, wolf_kinds.gd, corrupted_wolf_rig.gd, wolf_rider_visual.gd): tipo al final de
## KINDS, patrullas solo en fortalezas orcas, el jinete en la silla, la pasada y el mordisco, la decapitación, el
## desmonte al morir el lobo y el modelo (diez clips, silla y jinete sentado).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Horses := preload("res://scripts/sim/horses.gd")
const WR := preload("res://scripts/sim/wolf_riders.gd")
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const Rig := preload("res://scripts/game/corrupted_wolf_rig.gd")
const Seat := preload("res://scripts/game/wolf_rider_visual.gd")
const Dismember := preload("res://scripts/sim/dismember.gd")

const DT := 1.0 / 60.0


class Stage extends Node3D:
	var visuals := {}


func run(h) -> void:
	_kinds(h)
	_patrols(h)
	_fight(h)
	_behead(h)
	_dismount(h)
	_visual(h)
	h.finished = true


func _world() -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	for i in 400:
		var a := i * 0.7
		var r := 80.0 + i * 0.6
		var x := sin(a) * r
		var z := cos(a) * r
		var ok := Horses.grazing_ground(w, x, z)
		for k in 8:
			var px := x + sin(k * 0.785) * 30.0
			var pz := z + cos(k * 0.785) * 30.0
			ok = ok and Terrain.ground(px, pz) > 0.8 and Terrain.slope_at(px, pz) < 0.45
		if ok:
			w.P.pos = Vector3(x, Terrain.ground(x, z), z)
			return w
	return w


func _kinds(h) -> void:
	var K: Array = Ref.t("KINDS")
	h.eq(K.find(WR.WOLF), K.size() - 1 - load("res://scripts/data/wyvern_kinds.gd").ORDER.size() - load("res://scripts/data/fox_kinds.gd").ORDER.size() - load("res://scripts/data/knight_kinds.gd").ORDER.size() - load("res://scripts/data/men_kinds.gd").ORDER.filter(func(k): return not load("res://scripts/data/knight_kinds.gd").ORDER.has(k)).size(), "lobo_corrupto is appended at the END of KINDS (before the later wyvern_gris)")
	h.eq(String(Ref.mob(WR.WOLF).n), "Lobo corrupto", "Spanish name")
	for race in WR.RIDERS:
		h.ok(K.has(WR.RIDERS[race]), "rider kind %s exists" % WR.RIDERS[race])


func _patrols(h) -> void:
	var w = _world()
	var P = w.P
	w.camps.clear()
	w.camps.append({"x": P.pos.x + 80.0, "z": P.pos.z, "R": 24.0, "lvl": 12, "alarm": 0.0})
	w.camps.append({"civ": "orco", "x": P.pos.x - 80.0, "z": P.pos.z, "R": 24.0, "lvl": 18, "alarm": 0.0})
	w.camps.append({"civ": "elfo", "x": P.pos.x, "z": P.pos.z + 80.0, "R": 24.0, "lvl": 18, "alarm": 0.0})
	var made: Array = WR.try_patrols(w)
	var wolves := made.filter(func(o): return o.kind == WR.WOLF)
	h.ok(wolves.size() == 2, "patrols come out (%d wolves)" % wolves.size())
	var kinds := {}
	var linked := true
	for m in wolves:
		var r = WR.rider_of(w, m)
		linked = linked and r != null and String(r.wrides) == String(m.id) and int(m.wcamp) == 1
		if r != null:
			kinds[r.kind] = true
	h.ok(linked, "every wolf carries its rider and comes from the orc fort")
	h.ok(kinds.keys() == ["orco"], "only orcs ride (%s)" % str(kinds.keys()))
	h.eq(WR.try_patrols(w).size(), 0, "no new patrol while the camps have theirs")


func _fight(h) -> void:
	var w = _world()
	var P = w.P
	var pr := WR.spawn_pair(w, P.pos.x + 16.0, P.pos.z, "orco", 1)
	var m: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	P.adm.god = true
	var closest := 1e9
	var bit := false
	var struck := false
	var off := 0.0
	var jump := 0.0
	var last_v := 0.0
	var passes := 0
	var behind := false
	for i in 900:
		WR.tick(w, DT)
		w.T += DT
		Mobs.update_mobs(w, DT, w.T)
		var d := JS.hypot(m.pos.x - P.pos.x, m.pos.z - P.pos.z)
		closest = minf(closest, d)
		bit = bit or int(m.pose) == 1
		struck = struck or float(r.get("sw", 0.0)) > 0.0
		off = maxf(off, JS.hypot(r.pos.x - m.pos.x, r.pos.z - m.pos.z))
		var v := float(m.get("wspd", 0.0))
		if float(m.get("lunge", 0.0)) <= 0.0 and d > float(m.r) + 1.3:
			jump = maxf(jump, v - last_v)
		last_v = v
		var b: bool = sin(m.rot_y) * (P.pos.x - m.pos.x) + cos(m.rot_y) * (P.pos.z - m.pos.z) < 0.0
		if b and not behind and d < 5.0:
			passes += 1
		behind = b
	h.ok(closest < 3.5, "the wolf charges the player (%.1f m)" % closest)
	h.ok(bit, "the wolf bites")
	h.ok(passes >= 1, "it rides past the enemy (%d passes)" % passes)
	h.ok(jump < 0.3, "it speeds up smoothly (largest step %.2f m/s)" % jump)
	h.ok(struck, "the rider strikes from the saddle")
	h.ok(off < 0.3 and r.pos.y > m.pos.y + 0.3, "the rider stays in the saddle (%.2f m off)" % off)


func _behead(h) -> void:
	var w = _world()
	var P = w.P
	P.pos += Vector3(0, 0, 200) # lejos: la pelea es entre razas
	var at: Vector3 = P.pos - Vector3(0, 0, 200)
	var pr := WR.spawn_pair(w, at.x + 14.0, at.z, "orco", 20)
	var e: Dictionary = Mobs.mk_mob(w, "elfo_gue", at.x, at.z, null, {"lvl": 1})
	var was := Dismember.enabled
	Dismember.enabled = true
	for i in 1200:
		WR.tick(w, DT)
		w.T += DT
		Mobs.update_mobs(w, DT, w.T)
		if e.gone:
			break
	h.ok(e.gone and float(e.hp) <= 0.0, "the orc rider cuts down an elf (%.0f hp left)" % float(e.hp))
	h.ok((int(e.get("parts", 0)) & Dismember.HEAD) != 0, "and takes its head off")
	h.ok(Dismember.gibs(w).any(func(g): return int(g.part) == Dismember.HEAD), "the head falls on the ground")
	var f: Dictionary = Mobs.mk_mob(w, "enano_gue", at.x, at.z, null, {"lvl": 1})
	Dismember.enabled = false
	WR.cleave(w, pr[1], f, 99999.0, 1.0, 0.0)
	h.ok((int(f.get("parts", 0)) & Dismember.HEAD) == 0, "no beheading with Desmembramiento off")
	Dismember.enabled = was


func _dismount(h) -> void:
	var w = _world()
	var P = w.P
	var pr := WR.spawn_pair(w, P.pos.x + 20.0, P.pos.z, "orco", 1)
	var m: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	Mobs.remove_ent(w, m)
	WR.links(w)
	h.ok(not WR.seated(r), "the orc gets off when its wolf is gone")
	h.ok(float(r.angry) > 0, "and fights on foot")
	var pr2 := WR.spawn_pair(w, P.pos.x - 20.0, P.pos.z, "orco", 1)
	Mobs.remove_ent(w, pr2[1])
	WR.links(w)
	h.ok(not pr2[0].has("wrider"), "a wolf that loses its rider is loose")


func _visual(h) -> void:
	h.ok(Rig.available(), "corrupted wolf model present")
	if not Rig.available():
		return
	var stage := Stage.new()
	h.tree.root.add_child(stage)
	var mv = CreatureVisual.new()
	mv.setup(WR.WOLF)
	stage.add_child(mv)
	h.ok(mv.has_meta("wolf_glb"), "wolf visual uses the new model")
	var ap: AnimationPlayer = mv.get_meta("wolf_glb").ap
	var missing: Array = []
	for nm in ["idle", "walk", "trot", "run", "turn_left", "turn_right", "bite", "hit", "howl", "death"]:
		if ap == null or not ap.has_animation(nm):
			missing.append(nm)
	h.ok(missing.is_empty(), "ten clips (missing %s)" % str(missing))
	var model := mv.get_node_or_null("LoboCorruptoGLB") as Node3D
	h.ok(model != null and model.has_meta("seat"), "saddle on its back")
	stage.visuals["m1"] = mv
	for kind in ["orco"]:
		var rv = CreatureVisual.new()
		rv.setup(kind)
		stage.add_child(rv)
		var d: Dictionary = Seat.rider_data(rv)
		h.ok(not d.is_empty() and float(d.get("hip", 0.0)) > 0.3, "%s has legs to straddle with (hip %.2f)" % [kind, float(d.get("hip", 0.0))])
		Seat.seat_rider(rv, {"wrides": "m1"}, DT)
		var mod = d.get("mod")
		h.ok(mod != null and (mod.blade as Vector3).length() > 0.9, "the rider knows where its blade points")
		var rest_blade: Vector3 = mod.pose()[2]
		Seat.seat_rider(rv, {"wrides": "m1", "af": 2, "atk": 0.0}, 0.3)
		var wound: Vector3 = mod.pose()[2]
		Seat.seat_rider(rv, {"wrides": "m1", "af": 0, "atk": 1.4}, DT)
		Seat.seat_rider(rv, {"wrides": "m1", "af": 0, "atk": 1.3}, 0.1)
		var cutting: Vector3 = mod.pose()[2]
		h.ok(rest_blade.y > 0.7 and wound.z < -0.5 and cutting.x < -0.5, "sword up, drawn back, then swept out to the right")
		var y: float = rv.global_position.y + float(d.get("hip", 0.0)) * rv.scale.y
		h.ok(y > 1.2 and y < 2.0, "%s sits at saddle height (%.2f m)" % [kind, y])
	h.tree.root.remove_child(stage)
	stage.free()
