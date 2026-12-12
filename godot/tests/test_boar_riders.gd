## Caballería enana (boar_riders.gd, boar_kinds.gd, boar_visual.gd): tipos al final de KINDS, patrullas junto a
## las fortalezas enanas, carga con cornada y empujón y la vuelta para otra pasada, el jinete que desmonta al
## morir su jabalí, el jabalí suelto que se doma y se monta (velocidades), la embestida del jugador montado,
## guardado de la mascota, co-op (enlace deducido en el cliente, embestida de un remoto en el anfitrión) y el
## modelo (silla, patas por IK sin deslizar los pies en apoyo).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Horses := preload("res://scripts/sim/horses.gd")
const BR := preload("res://scripts/sim/boar_riders.gd")
const BV := preload("res://scripts/game/boar_visual.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const Coop := preload("res://scripts/net/coop.gd")
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")

const DT := 1.0 / 60.0


func run(h) -> void:
	_kinds(h)
	_spawn(h)
	_charge(h)
	_dismount(h)
	_free_tame_ride(h)
	_player_charge(h)
	_save(h)
	_coop(h)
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
		for k in 8: # open, gentle ground all around (the charge runs ~40 m)
			var px := x + sin(k * 0.785) * 30.0
			var pz := z + cos(k * 0.785) * 30.0
			ok = ok and Terrain.ground(px, pz) > 0.8 and Terrain.slope_at(px, pz) < 0.45
		if ok:
			w.P.pos = Vector3(x, Terrain.ground(x, z), z)
			return w
	return w


func _pair(w, dx: float, dz: float, lvl := 1) -> Array:
	var P = w.P
	return BR.spawn_rider(w, P.pos.x + dx, P.pos.z + dz, lvl)


# ---------------------------------------------------------------- tables
func _kinds(h) -> void:
	var K: Array = Ref.t("KINDS")
	h.ok(K.has(BR.BOAR) and K.has(BR.RIDER), "both kinds in KINDS")
	h.ok(K.find(BR.BOAR) > K.find("caballo") and K.find(BR.RIDER) == K.find(BR.BOAR) + 1, "appended at the END of KINDS, after the horse")
	h.eq(String(Ref.mob(BR.BOAR).n), "Jabalí acorazado", "Spanish name of the boar")
	h.eq(String(Ref.mob(BR.RIDER).n), "Jinete enano", "Spanish name of the rider")
	h.eq(NpcAI.faction(BR.RIDER), "enano", "the rider fights for the dwarves (npc_ai faction)")
	h.eq(NpcAI.role(BR.RIDER), "gue", "warrior role: duel, morale and horn rules on foot")
	var M: Dictionary = Ref.mount(BR.BOAR)
	h.ok(float(M.run) > float(M.spd), "charges faster than it trots (%s/%s)" % [M.spd, M.run]) # el caballo ya es más lento (petición del usuario)
	h.ok(float(M.run) > float(Ref.mount("jabali").run), "faster than a common boar")
	var T: Dictionary = Ref.tame(BR.BOAR)
	h.ok(float(T.hp) > float(Ref.tame("caballo").hp) and float(T.hp) > float(Ref.tame("oso").hp), "tougher than horse and bear as a mount (%s hp)" % T.hp)
	h.ok(float(Ref.mob(BR.BOAR).hp) > float(Ref.mob("jabali").hp) * 3, "the wild war boar is much tougher than a boar")


# ---------------------------------------------------------------- patrols near dwarf forts
func _spawn(h) -> void:
	var w = _world()
	var P = w.P
	var fx: float = P.pos.x + 110.0
	var fz: float = P.pos.z
	w.camps.append({"civ": "elfo", "x": P.pos.x - 60.0, "z": fz, "R": 24.0, "lvl": 20, "alarm": 0.0})
	w.camps.append({"civ": "enano", "x": fx, "z": fz, "R": 24.0, "lvl": 20, "alarm": 0.0})
	var made: Array = BR.try_patrols(w)
	h.ok(made.size() >= 2 and made.size() % 2 == 0, "a dwarf fort sends out a patrol (%d entities)" % made.size())
	var boars := made.filter(func(o): return o.kind == BR.BOAR)
	var riders := made.filter(func(o): return o.kind == BR.RIDER)
	h.eq(boars.size(), riders.size(), "one rider per boar")
	var linked := true
	for b in boars:
		var r = BR.rider_of(w, b)
		linked = linked and r != null and String(r.rides) == String(b.id) and int(b.fort) == 1 and b.get("home") != null
		if r != null:
			linked = linked and r.pos.y > b.pos.y + 0.4 and JS.hypot(r.pos.x - b.pos.x, r.pos.z - b.pos.z) < 0.3
	h.ok(linked, "riders sit in the saddle of their boars, patrols belong to the dwarf fort")
	var ring := JS.hypot(float(boars[0].pos.x) - fx, float(boars[0].pos.z) - fz)
	h.near(ring, 24.0 + BR.RING, 0.5, "patrol starts on the ring around the fort")
	h.ok(BR.try_patrols(w).is_empty(), "the fort waits before sending another patrol")
	h.ok(BR.fort_riders(w, 0) == 0, "nothing from the elven sanctuary")
	# far from every fort: nothing
	var w2 = _world()
	w2.camps.append({"civ": "enano", "x": w2.P.pos.x + 400.0, "z": w2.P.pos.z, "R": 24.0, "lvl": 20, "alarm": 0.0})
	h.ok(BR.try_patrols(w2).is_empty(), "no patrol when nobody is near the fort")
	# they ride the ring at a trot, still seated (player out of sight)
	var b0: Dictionary = boars[0]
	var a0 := atan2(b0.pos.x - fx, b0.pos.z - fz)
	var maxv := 0.0
	for i in 240:
		Mobs.update_mobs(w, DT, i * DT)
		BR.links(w)
		if i > 60:
			maxv = maxf(maxv, float(b0.mv))
	var a1 := atan2(b0.pos.x - fx, b0.pos.z - fz)
	h.ok(absf(JS.wrap_a(a1 - a0)) > 0.25, "patrol rides round the fort (%.2f rad)" % JS.wrap_a(a1 - a0))
	h.ok(maxv > 3.0 and maxv < BR.CANTER, "at a trot (%.1f m/s)" % maxv)
	h.ok(BR.rider_of(w, b0) != null, "rider still seated")
	var ring2 := JS.hypot(float(b0.pos.x) - fx, float(b0.pos.z) - fz)
	h.ok(absf(ring2 - (24.0 + BR.RING)) < 6.0, "keeps to the ring (%.1f m)" % ring2)


# ---------------------------------------------------------------- the charge
func _charge(h) -> void:
	var w = _world()
	var P = w.P
	var pr := _pair(w, 28.0, 0.0)
	var b: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	b.angry = 30.0
	r.aws = 2
	var starts := 0
	load("res://scripts/sim/neutrals.gd").anger(w, r, "me") # los enanos son neutrales: esta carga es por una ofensa previa
	b.nang = {"me": 1e9}
	var last := ""
	var gores := 0
	var dmg := 0.0
	var maxkb := 0.0
	var maxsp := 0.0
	var poses := {}
	var p0: Vector3 = P.pos
	for i in 60 * 14:
		var hp0: float = P.hp
		w.sim(DT)
		var st := String(b.get("bst", ""))
		if st == "charge" and last != "charge":
			starts += 1
		last = st
		poses[int(b.pose)] = true
		if P.hp < hp0:
			dmg += hp0 - P.hp
			if int(b.pose) == 1 and float(b.gore_t) > BR.GORE_T - 0.05:
				gores += 1
				maxkb = maxf(maxkb, Vector2(P.vel.x, P.vel.z).length())
		if st == "charge":
			maxsp = maxf(maxsp, float(b.mv))
		if P.hp < 45.0: # keep the player alive and in place for several passes
			P.hp = P.mhp()
		if P.pos.distance_to(p0) > 6.0:
			P.pos = p0
			P.vel = Vector3.ZERO
		if starts >= 3:
			break
	h.ok(starts >= 2, "charges, wheels round and charges again (%d passes)" % starts)
	h.ok(maxsp > BR.CHARGE_SPD * 0.85 * w.mob_pace, "charge speed (%.1f m/s)" % maxsp)
	h.ok(gores >= 1, "tusk gore lands on the player (%d)" % gores)
	h.ok(dmg >= float(b.dm) * BR.GORE_MUL * 0.9, "gore damage (%.0f)" % dmg)
	h.ok(maxkb > 8.0, "gore knockback throws the player (%.1f m/s)" % maxkb)
	h.ok(poses.has(2) and poses.has(1), "head-down charge pose and gore toss for the model")
	h.ok(BR.rider_of(w, b) != null, "rider stayed in the saddle through the passes")
	# the rider's axe from the saddle
	var w2 = _world()
	var pr2 := _pair(w2, 1.6, 0.0)
	var r2: Dictionary = pr2[1]
	r2.atk = 0.0
	var hp1: float = w2.P.hp
	var wound := false
	var swung := false
	for i in 60:
		BR.rider_tick(w2, r2, DT, i * DT)
		r2.atk = float(r2.atk) - DT
		wound = wound or (int(r2.af) & NpcAI.AF_WIND) != 0
		swung = swung or float(r2.get("sw", 0.0)) > 0.5
	h.ok(wound and swung, "axe: wind-up telegraph, then the swing")
	h.ok(w2.P.hp < hp1, "the rider's axe hurts from the saddle (%.0f)" % (hp1 - w2.P.hp))


# ---------------------------------------------------------------- boar dies → the dwarf fights on foot
func _dismount(h) -> void:
	var w = _world()
	var P = w.P
	var pr := _pair(w, 6.0, 0.0)
	var b: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	var seat_y: float = r.pos.y
	Combat.hurt(w, b, 1e6)
	h.ok(b.gone, "the boar can be killed with its rider alive")
	w.sim(DT)
	h.ok(not BR.seated(r) and not r.gone and r.hp > 0, "the rider dismounts and lives")
	h.ok(w.msgs.has(BR.MSG_DISMOUNT), "message: %s" % BR.MSG_DISMOUNT)
	for i in 60:
		w.sim(DT)
	var gy: float = w.ground_at(r.pos.x, r.pos.z, r.pos.y)
	h.ok(absf(r.pos.y - gy) < 0.15 and r.pos.y < seat_y - 0.4, "fell to the ground (%.2f above it)" % (r.pos.y - gy))
	h.ok(NpcAI.drives(r) and float(r.angry) > 0, "on foot the npc_ai layer drives him, angry")
	var d0 := JS.hypot(r.pos.x - P.pos.x, r.pos.z - P.pos.z)
	P.adm.god = true
	var hit := false
	var hp_seen: float = P.hp
	for i in 240:
		w.sim(DT)
		hit = hit or float(r.get("sw", 0.0)) > 0.3
	h.ok(JS.hypot(r.pos.x - P.pos.x, r.pos.z - P.pos.z) < maxf(d0, 3.0) + 0.5 or hit, "keeps fighting on foot")
	P.adm.god = false
	h.ok(hp_seen > 0, "player alive")
	# knocked out in the saddle: he falls off, the boar is loose
	var w2 = _world()
	var pr2 := _pair(w2, 8.0, 0.0)
	load("res://scripts/sim/capture.gd").knock_out(w2, "e", String(pr2[1].id), null, null, 25.0)
	BR.links(w2)
	h.ok(not BR.seated(pr2[1]) and pr2[0].get("bfree", false), "knocked out rider falls off, boar freed")
	h.ok(absf(float(pr2[1].pos.y) - w2.ground_at(pr2[1].pos.x, pr2[1].pos.z, pr2[1].pos.y)) < 0.1, "the body lies on the ground")


# ---------------------------------------------------------------- rider killed → tame and ride the boar
func _free_tame_ride(h) -> void:
	var w = _world()
	var P = w.P
	var pr := _pair(w, 2.5, 0.0)
	var b: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	b.hp = b.max * 0.2
	h.ok(Pets.find_tame_target(w) == null, "not tamable while its rider is on it, even badly hurt")
	b.hp = b.max
	Combat.hurt(w, r, 1e6)
	h.ok(r.gone, "the rider is killed")
	w.sim(DT)
	h.ok(b.get("bfree", false) and String(b.get("rider", "")) == "" and not b.gone, "the boar is loose")
	h.ok(w.msgs.has(BR.MSG_FREE), "message: %s" % BR.MSG_FREE)
	h.eq(float(b.angry), 0.0, "a loose boar that was not hurt is calm")
	b.pos = P.pos + Vector3(2.0, 0, 0)
	h.ok(Pets.find_tame_target(w) == b, "loose: tamable at full health")
	P.inv.bayas = 0
	P.inv.carne = 3
	w.interact()
	h.ok(b.tame and P.pets.any(func(p): return p.id == b.id and p.kind == BR.BOAR), "tamed with 3 carne, now a pet")
	h.eq(float(b.max), float(Ref.tame(BR.BOAR).hp), "tamed hp = TAME.hp")
	b.pos = P.pos + Vector3(1.0, 0, 0)
	w.mount_press()
	_settle_mount(w)
	h.ok(P.mount != null and P.mount.kind == BR.BOAR, "ride it with H")
	h.ok(b.ridden, "the boar is ridden")
	var spd := _ride_speed(w, false)
	h.near(spd, float(Ref.mount(BR.BOAR).spd), 0.8, "trot at MOUNT.spd (%.1f)" % spd)
	var run := _ride_speed(w, true)
	h.near(run, float(Ref.mount(BR.BOAR).run), 1.0, "Shift: charge at MOUNT.run (%.1f)" % run)
	# the charge hits what is in front of it, in the sim
	var wolf: Dictionary = Mobs.mk_mob(w, "lobo", P.pos.x + sin(P.face) * 9.0, P.pos.z + cos(P.face) * 9.0, null, {"lvl": 1, "rar": 0})
	var whp: float = wolf.hp
	w.input.fw = 1.0
	w.input.run = true
	for i in 60:
		P.yaw = atan2(wolf.pos.x - P.pos.x, wolf.pos.z - P.pos.z) if not wolf.gone else P.yaw
		w.sim(DT)
		if wolf.gone or wolf.hp < whp:
			break
	w.input.fw = 0.0
	w.input.run = false
	h.ok(wolf.gone or wolf.hp < whp, "riding at a charge rams the wolf ahead")
	w.mount_press()
	_settle_mount(w)
	h.ok(P.mount == null and not b.ridden, "H again: dismount")


func _ride_speed(w, run: bool) -> float:
	var P = w.P
	w.input.fw = 1.0
	w.input.run = run
	var acc := 0.0
	for i in 150:
		w.sim(DT)
		if i >= 90:
			acc += P.hs
	w.input.fw = 0.0
	w.input.run = false
	for i in 60:
		w.sim(DT)
	return acc / 60.0


# ---------------------------------------------------------------- the player's charge (unit)
func _player_charge(h) -> void:
	var w = _world()
	var P = w.P
	var ahead: Dictionary = Mobs.mk_mob(w, "lobo", P.pos.x, P.pos.z + 1.8, null, {"lvl": 1, "rar": 0})
	var behind: Dictionary = Mobs.mk_mob(w, "lobo", P.pos.x, P.pos.z - 2.0, null, {"lvl": 1, "rar": 0})
	var side: Dictionary = Mobs.mk_mob(w, "lobo", P.pos.x + 4.0, P.pos.z + 1.0, null, {"lvl": 1, "rar": 0})
	for o in [ahead, behind, side]:
		o.hp = 1000.0
		o.max = 1000.0
	var c := {"id": "me", "pos": P.pos, "f": 0.0, "hs": 20.0, "lv": 1, "mid": "", "local": true}
	h.eq(BR.charge_hits(w, c), 1, "the charge hits only what is in front")
	h.ok(ahead.hp < 1000.0 and behind.hp == 1000.0 and side.hp == 1000.0, "front wolf hurt, the others not")
	h.ok(float(ahead.kz) > 5.0, "thrown forward (kz %.1f)" % float(ahead.kz))
	h.eq(BR.charge_hits(w, c), 0, "once per pass (cooldown)")
	# trotting: no charge
	w.P.mount = {"id": "x", "kind": BR.BOAR}
	w.P.hs = float(Ref.mount(BR.BOAR).spd)
	w.T += 2.0
	var hp0: float = ahead.hp
	BR.player_charge(w)
	h.eq(float(ahead.hp), hp0, "no ram at a trot")
	w.P.hs = float(Ref.mount(BR.BOAR).run)
	w.P.face = 0.0
	BR.player_charge(w)
	h.ok(float(ahead.hp) < hp0, "ram at a charge (Shift)")
	w.P.mount = null


# ---------------------------------------------------------------- save
func _save(h) -> void:
	var path := "user://test_boar_save.json"
	var w = _world()
	var P = w.P
	var pr := _pair(w, 2.0, 0.0)
	var b: Dictionary = pr[0]
	Combat.hurt(w, pr[1], 1e6)
	w.sim(DT)
	b.pos = P.pos + Vector3(1.5, 0, 0)
	P.inv.bayas = 3
	w.interact()
	h.ok(b.tame, "tamed for the save test")
	h.ok(SaveGame.save(w, path), "saved")
	var txt := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(txt)
	h.ok(parsed is Dictionary and (parsed.pets as Array).any(func(p): return p.kind == BR.BOAR), "the boar is in the saved pets")
	var w2 = _world()
	h.ok(SaveGame.load_game(w2, path), "loaded")
	h.ok(w2.P.pets.any(func(p): return p.id == b.id and p.kind == BR.BOAR), "pet list round-trips")
	Pets.spawn_my_pets(w2)
	var b2 = w2.find_ent(String(b.id))
	h.ok(b2 != null and b2.tame and b2.kind == BR.BOAR and float(b2.max) == float(Ref.tame(BR.BOAR).hp), "the tamed armoured boar comes back")
	# an older save (no boar, extra unknown keys) still loads
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"lvl": 3, "pets": [{"id": "zz", "kind": "jabali_acorazado", "extra": 1}, {"id": "q", "kind": "nada"}], "brd": {"x": 1}}))
	f.close()
	var w3 = _world()
	h.ok(SaveGame.load_game(w3, path), "tolerant load")
	h.eq(w3.P.pets.size(), 1, "unknown pet kinds dropped, the boar kept")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# ---------------------------------------------------------------- co-op
func _coop(h) -> void:
	var wh = _world()
	var pr := _pair(wh, 10.0, 4.0)
	var b: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	var m: Dictionary = Protocol.ents(wh)
	var wc = World.new()
	var cc = Coop.new(wc)
	cc.net.role = "client"
	h.ok(not Coop.auth(wc), "client world is not authoritative")
	cc.apply_ents(m)
	var cb = wc.find_ent(String(b.id))
	var crd = wc.find_ent(String(r.id))
	h.ok(cb != null and crd != null and cb.kind == BR.BOAR and crd.kind == BR.RIDER, "client mirrors boar and rider")
	BR.tick(wc, DT)
	h.ok(crd != null and String(crd.get("rides", "")) == String(b.id) and String(cb.get("rider", "")) == String(r.id), "client deduces the rider is in the saddle")
	h.ok(not cb.get("bfree", false), "client: ridden boar not tamable")
	# the client never simulates them
	var p0: Vector3 = cb.pos
	wc.playing = true
	for i in 30:
		wc.sim(DT)
	h.ok(cb.pos.distance_to(p0) < 0.01, "host-authoritative: the client does not move the boar")
	# rider dies on the host → client sees a loose boar
	Combat.hurt(wh, r, 1e6)
	BR.links(wh)
	cc.apply_ents(Protocol.ents(wh))
	BR.tick(wc, DT)
	h.ok(wc.find_ent(String(r.id)) == null and cb.get("bfree", false), "client: rider gone, boar loose (tame prompt)")
	cc.shutdown()
	# host: a remote player riding an armoured boar at a charge rams creatures in front of them
	var ch = Coop.new(wh)
	ch.net.role = "host"
	var rm: Dictionary = ch.add_remote("p7", "Ana")
	var P = wh.P
	rm.pos = Vector3(P.pos.x - 20.0, Terrain.ground(P.pos.x - 20.0, P.pos.z - 20.0), P.pos.z - 20.0)
	rm.mk = Protocol.kind_index(BR.BOAR)
	rm.hs = float(Ref.mount(BR.BOAR).run)
	rm.tf = 0.0
	var wolf: Dictionary = Mobs.mk_mob(wh, "lobo", rm.pos.x, rm.pos.z + 1.5, null, {"lvl": 1, "rar": 0})
	wolf.hp = 500.0
	wolf.max = 500.0
	BR.player_charge(wh)
	h.ok(wolf.hp < 500.0, "host applies a remote rider's charge")
	var st: Dictionary = Protocol.st(P, "Anfitrión", true)
	h.eq(int(st.mk), -1, "st mk stays -1 on foot")
	ch.shutdown()


# ---------------------------------------------------------------- the model
func _visual(h) -> void:
	var v = CreatureVisual.new()
	h.tree.root.add_child(v)
	v.setup(BR.BOAR)
	var ex: Dictionary = v.get_meta("mm_extra", {})
	h.ok(ex.get("seat") is Node3D and ex.get("boar") != null, "boar model: seat and gait rig")
	h.eq((ex.boar.legs as Array).size(), 4, "four legs")
	for nm in ["jabaliTorso", "jabaliHead", "jabaliHeadJaw", "jabaliTail", "Chanfron", "Peytral", "Crupper", "Flank", "Crinet", "Saddle", "Stirrup", "Caparison"]:
		h.ok(v.find_child(nm + "*", true, false) != null, "model has %s" % nm)
	h.ok(v.find_child("WarBoar", true, false) != null and (ex.boar.src as Node3D).name == "jabali", "built on the production GLB boar (jabali node)")
	h.ok(BV.GLB_SC > float(Ref.mob("jabali").sc) and BV.WIDE > 1.0, "bigger and stockier than the wild boar")
	h.ok((ex.boar.head as Node3D).get_parent() == ex.boar.body and (ex.boar.legs[0][0] as Node3D).name == "jabaliLegFrontL", "head on the body pivot, gait on the GLB legs")
	h.near((ex.seat as Node3D).global_position.y, BR.SEAT_Y, 0.03, "saddle height matches boar_riders.gd SEAT_Y")
	# no foot sliding: a planted hoof stays put in the world while the boar moves (trot and charge)
	for spd in [5.0, 16.0]:
		var slip := 0.0
		var planted := 0
		var prev := {}
		var minh := 9.0
		for i in 240:
			v.position.z += spd * DT
			BV.animate(v, {"pose": 0, "wob": 0.0}, spd, i * DT, DT)
			for k in 4:
				var hf: Node3D = ex.boar.legs[k][2]
				var gp := hf.global_position
				minh = minf(minh, gp.y)
				if gp.y < 0.015 and prev.has(k) and float(prev[k].y) < 0.015:
					slip = maxf(slip, Vector2(gp.x - prev[k].x, gp.z - prev[k].z).length())
					planted += 1
				prev[k] = gp
		h.ok(planted > 60, "hooves plant at %.0f m/s (%d planted frames)" % [spd, planted])
		h.ok(slip < 0.02, "no foot sliding at %.0f m/s (max %.3f m/frame vs %.3f moved)" % [spd, slip, spd * DT])
		h.ok(minh > -0.03, "hooves never sink into the ground (%.3f)" % minh)
	# body bob at the charge
	var ys: Array = []
	for i in 60:
		v.position.z += 16.0 * DT
		BV.animate(v, {"pose": 2}, 16.0, i * DT, DT)
		ys.append((ex.boar.body as Node3D).position.y)
	h.ok(ys.max() - ys.min() > 0.06, "the body heaves at the gallop (%.3f m)" % (ys.max() - ys.min()))
	# a rider seated on it
	var rv = CreatureVisual.new()
	h.tree.root.add_child(rv)
	rv.setup(BR.RIDER)
	h.eq(String(rv.civ_race), "enano", "the rider wears the dwarf body")
	rv.free()
	v.free()


## Getting on / off takes a moment now (pets.gd mount_tick): step the world until it is done.
func _settle_mount(w) -> void:
	for i in 300:
		if not w.P.has_meta("mnt"):
			return
		w.sim(1.0 / 60.0)
