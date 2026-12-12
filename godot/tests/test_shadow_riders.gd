## Jinetes de la Sombra (shadow_riders.gd, shadow_kinds.gd, shadow_rider_visual.gd, flail_chain.gd): tipos al final
## de KINDS, bandas de noche (con el Heraldo y su escolta), columna, carga de pasada con espada y la vuelta, el
## alarido y el miedo (jugador y criaturas), caída a pie al morir el corcel y la API de desmontar / montar, fases
## del Heraldo y sus golpes de mayal (barrido, golpe con mancha oscura, combo), su botín, la cadena del mayal
## (eslabones de longitud fija, se dobla, la bola va detrás del mango), el mayal del jugador, guardado y co-op.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Horses := preload("res://scripts/sim/horses.gd")
const SR := preload("res://scripts/sim/shadow_riders.gd")
const SK := preload("res://scripts/data/shadow_kinds.gd")
const SV := preload("res://scripts/game/shadow_rider_visual.gd")
const Chain := preload("res://scripts/game/flail_chain.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const DuelAI := preload("res://scripts/sim/duel_ai.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const Coop := preload("res://scripts/net/coop.gd")
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")

const DT := 1.0 / 60.0
const NIGHT := 0.8


func run(h) -> void:
	_kinds(h)
	_spawn(h)
	_column(h)
	_charge(h)
	_dismount(h)
	_api(h)
	_fear(h)
	_leader(h)
	_slam(h)
	_chain(h)
	_drop(h)
	_player_flail(h)
	_save(h)
	_coop(h)
	_visual(h)
	_sounds(h)
	_calm_steed(h)
	h.finished = true


func _world() -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = NIGHT
	for i in 400:
		var a := i * 0.7
		var r := 90.0 + i * 0.6
		var x := sin(a) * r
		var z := cos(a) * r
		var ok := Horses.grazing_ground(w, x, z)
		for k in 8:
			var px := x + sin(k * 0.785) * 40.0
			var pz := z + cos(k * 0.785) * 40.0
			ok = ok and Terrain.ground(px, pz) > 0.8 and Terrain.slope_at(px, pz) < 0.45
		if ok:
			w.P.pos = Vector3(x, Terrain.ground(x, z), z)
			return w
	return w


func _pair(w, dx: float, dz: float, leader := false) -> Array:
	var P = w.P
	return SR.spawn_pair(w, P.pos.x + dx, P.pos.z + dz, 10, leader)


func _step(w, n: int) -> void:
	for i in n:
		Mobs.update_mobs(w, DT, w.T)
		w.T += DT
		SR.tick(w, DT)


# ---------------------------------------------------------------- tables
func _kinds(h) -> void:
	var K: Array = Ref.t("KINDS")
	var i0 := K.find(SR.STEED)
	h.ok(i0 > K.find("enano_jinete") and i0 > K.find("caballo"), "appended after the older kinds (net index)")
	h.ok(K.find(SR.RIDER) == i0 + 1 and K.find(SR.LEADER) == i0 + 2, "steed, rider, leader appended in order")
	h.ok(K.slice(K.size() - 3) == SK.ORDER or K.find(SR.LEADER) >= K.size() - 3 - 8, "at the end of KINDS")
	h.eq(String(Ref.mob(SR.STEED).n), "Corcel sombrío", "Spanish name of the steed")
	h.eq(String(Ref.mob(SR.RIDER).n), "Jinete espectral", "Spanish name of the rider")
	h.eq(String(Ref.mob(SR.LEADER).n), "Heraldo de la Sombra", "Spanish name of the leader")
	var fac := true
	for k in SK.ORDER:
		fac = fac and String(Ref.mob(k).get("faction", "")) == "sombra"
	h.ok(fac, "all three tagged faction sombra")
	h.eq(NpcAI.faction(SR.RIDER), "sombra", "npc_ai faction of the rider")
	h.eq(NpcAI.role(SR.LEADER), "rey", "the leader is a leader (rey) on foot")
	h.ok(NpcAI.is_melee(SR.RIDER) and NpcAI.is_melee(SR.LEADER), "both duel on foot (duel_ai)")
	h.eq(String(Ref.mob(SR.RIDER).look), "caballero_espectral", "the rider wears the spectral knight's body")
	h.ok(float(Ref.mob(SR.STEED).sc) > 1.0 and float(Ref.mob(SR.STEED).hp) > float(Ref.mob("caballo").hp) * 3, "the steed is bigger and much tougher than a horse")
	h.ok(not Ref.tame(SR.STEED).is_empty() and not Ref.mount(SR.STEED).is_empty(), "the steed can be tamed and ridden")
	h.ok(Ref.t("ITEMS").has("mayal_sombrio") and Ref.t("ITEMS").has("yelmo_heraldo"), "unique items")
	h.eq(String(Ref.wpn("mayal_sombrio").t), "espada", "the flail swings with one-handed timings")


# ---------------------------------------------------------------- spawning
func _spawn(h) -> void:
	var w = _world()
	w.day_t = 0.3
	h.ok(SR.try_spawn(w).is_empty(), "no riders by day")
	w.day_t = NIGHT
	var got := {}
	var lead := {}
	for i in 80:
		var B: Dictionary = SR.try_spawn(w)
		if not B.is_empty():
			if got.is_empty():
				got = B
			if B.leader != null and lead.is_empty():
				lead = B
		for o in w.ents.duplicate():
			Mobs.remove_ent(w, o)
		if not got.is_empty() and not lead.is_empty():
			break
	h.ok(not got.is_empty(), "a band rides out at night")
	h.ok((got.get("steeds", []) as Array).size() >= 2, "a band is at least two riders")
	# the Heraldo's band, deterministic
	var w2 = _world()
	var P = w2.P
	var B2: Dictionary = SR.spawn_band(w2, P.pos.x + 80.0, P.pos.z, 4, true, [{"x": P.pos.x + 80.0, "z": P.pos.z + 60.0}], 0.0)
	SR.announce(w2, B2, true)
	h.ok(B2.leader != null and String(B2.leader.kind) == SR.LEADER, "the Heraldo leads it")
	h.eq((B2.steeds as Array).size(), 5, "Heraldo + escort of 4")
	h.ok(w2.msgs.has(SR.MSG_LEADER), "world event message")
	var linked := true
	for i in (B2.steeds as Array).size():
		var s: Dictionary = B2.steeds[i]
		var r: Dictionary = B2.riders[i]
		linked = linked and SR.rider_of(w2, s) == r and SR.steed_of(w2, r) == s and r.pos.y > s.pos.y + 0.2
		if i > 0:
			linked = linked and String(s.fol) == String(B2.steeds[i - 1].id)
	h.ok(linked, "every rider in his saddle, each steed following the one ahead")
	h.ok(float(B2.steeds[0].vscale) > float(B2.steeds[1].vscale), "the Heraldo's steed is bigger")
	if not lead.is_empty():
		var esc: int = (lead.steeds as Array).size() - 1
		h.ok(esc >= 3 and esc <= 5, "random leader band has an escort of 3-5 (%d)" % esc)
	else:
		h.ok(true, "no random leader within the tries (rare by design)")
	# near a haunt the route circles it
	var rt: Array = SR.route_around(w2, P.pos.x, P.pos.z, P.pos.x + 100.0, P.pos.z)
	h.eq(rt.size(), 4, "a route of four points round the haunt")


func _column(h) -> void:
	var w = _world()
	var P = w.P
	var x0: float = P.pos.x + 130.0
	var z0: float = P.pos.z
	var route := [{"x": x0, "z": z0 + 80.0}, {"x": x0 + 60.0, "z": z0 + 80.0}]
	var B: Dictionary = SR.spawn_band(w, x0, z0, 3, false, route, 0.0)
	_step(w, 300)
	var ok := true
	var gaps: Array = []
	for i in range(1, (B.steeds as Array).size()):
		var a: Dictionary = B.steeds[i - 1]
		var b: Dictionary = B.steeds[i]
		gaps.append(JS.hypot(a.pos.x - b.pos.x, a.pos.z - b.pos.z))
	for g in gaps:
		ok = ok and g > 2.5 and g < 10.0
	h.ok(ok, "riding in column, about GAP m apart %s" % str(gaps))
	var head: Dictionary = B.steeds[0]
	h.ok(head.pos.z > z0 + 10.0, "the head of the column follows its route (moved %.1f m)" % (head.pos.z - z0))
	h.ok(float(head.mv) <= SR.CANTER * w.mob_pace + 0.1, "column pace is a trot (w.mob_pace)")
	var seated := true
	for r in B.riders:
		seated = seated and SR.is_mounted(r)
	h.ok(seated, "all still seated")
	# dawn without a fight: they fade away
	w.day_t = 0.3
	_step(w, int((SR.FADE_T + 0.5) / DT))
	h.ok(w.find_ent(String(head.id)) == null and w.find_ent(String(B.riders[0].id)) == null, "they vanish at dawn")


# ---------------------------------------------------------------- charge-pass and wheel
func _charge(h) -> void:
	var w = _world()
	var P = w.P
	var pr := _pair(w, 0.0, 30.0)
	var s: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	r.aws = 2
	r.angry = 30.0
	s.hd = PI
	s.rot_y = PI
	P.hp = 1e5
	var hp0: float = P.hp
	var seen := {}
	var passed := false
	var min_ahead := 1e9
	var maxv := 0.0
	var feared := false
	var slow_seen := 1.0
	var base_spd: float = 1.0
	for i in 900:
		_step(w, 1)
		var st := String(s.get("sst", ""))
		seen[st] = true
		maxv = maxf(maxv, float(s.mv))
		if st == "charge":
			var dir := Vector2(sin(s.hd), cos(s.hd))
			var ah: float = (P.pos.x - s.pos.x) * dir.x + (P.pos.z - s.pos.z) * dir.y
			min_ahead = minf(min_ahead, ah)
			if ah < -2.0:
				passed = true
		if float(P.get_meta("fear_t", 0.0)) > 0.0:
			feared = true
			slow_seen = minf(slow_seen, float(P.get_meta("fear_spd", 1.0)))
		P.pos.y = Terrain.ground(P.pos.x, P.pos.z)
	h.ok(seen.has("shriek"), "rears and shrieks before a charge")
	h.ok(seen.has("charge"), "charges")
	h.ok(seen.has("wheel"), "wheels round for another pass")
	h.ok(passed, "the charge rides past the target (min ahead %.1f)" % min_ahead)
	h.ok(P.hp < hp0, "the sword (or the hooves) hit on the pass (%.0f dmg)" % (hp0 - P.hp))
	h.ok(maxv > SR.CANTER * w.mob_pace and maxv <= SR.CHARGE_SPD * w.mob_pace + 0.2, "charge is a burst within w.mob_pace (%.1f m/s)" % maxv)
	h.ok(feared and slow_seen < 0.7, "the shriek frightened the player (speed x%.2f)" % slow_seen)
	h.ok(SR.is_mounted(r), "still in the saddle after the passes")
	# the pass point is on the sword side (+X of the model)
	s.hd = 0.0
	var q := {"pos": s.pos + Vector3(0, 0, 20)}
	var pp := SR.pass_point(s, q)
	h.ok(pp.x < s.pos.x, "aims beside the target so it passes on the rider's sword side")


# ---------------------------------------------------------------- the horse dies
func _dismount(h) -> void:
	var w = _world()
	var pr := _pair(w, 0.0, 14.0)
	var s: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	Combat.hurt(w, s, 1e6)
	SR.links(w)
	h.ok(not SR.is_mounted(r), "the rider falls when his steed dies")
	h.ok(w.msgs.has(SR.MSG_FALL), "message")
	h.ok(NpcAI.drives(r) and DuelAI.owns(r), "on foot he fights with the duel AI")
	_step(w, 120)
	h.ok(absf(r.pos.y - Terrain.ground(r.pos.x, r.pos.z)) < 0.6, "he lands on the ground")
	h.ok(r.has("ml"), "duel_ai fighter state in use on foot")
	# rider dies: the steed is loose and tamable
	var pr2 := _pair(w, 6.0, -6.0)
	Combat.hurt(w, pr2[1], 1e6)
	SR.links(w)
	var s2: Dictionary = pr2[0]
	h.ok(s2.get("bfree", false) and String(s2.get("sst", "")) == "loose", "riderless steed is loose")
	s2.pos = w.P.pos + Vector3(1.5, 0, 0)
	w.P.inv.bayas = 3
	h.ok(Pets.find_tame_target(w) == s2, "and can be tamed at any hp")


func _api(h) -> void:
	var w = _world()
	var pr := _pair(w, 40.0, 0.0)
	var s: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	h.ok(SR.is_mounted(r) and SR.steed_of(w, r) == s, "is_mounted / steed_of")
	h.ok(SR.dismount(w, r), "dismount")
	h.ok(not SR.is_mounted(r) and SR.steed_of(w, r) == s and String(s.slead) == String(r.id), "the steed stays his")
	w.P.inv.bayas = 3
	s.pos = w.P.pos + Vector3(1.0, 0, 0)
	h.ok(Pets.find_tame_target(w) != s, "a led steed is not tamable")
	s.pos = r.pos + Vector3(0.0, 0, 2.0)
	# the rider walks his patrol; the steed follows
	r.pos = r.pos + Vector3(14.0, 0, 0)
	r.pos.y = Terrain.ground(r.pos.x, r.pos.z)
	var d0 := JS.hypot(r.pos.x - s.pos.x, r.pos.z - s.pos.z)
	for i in 240:
		Mobs.update_mobs(w, DT, w.T)
		r.pos = Vector3(r.pos.x, Terrain.ground(r.pos.x, r.pos.z), r.pos.z) # held in place (another system walks him)
		SR.links(w)
	var d1 := JS.hypot(r.pos.x - s.pos.x, r.pos.z - s.pos.z)
	h.ok(d1 < d0 - 5.0 and d1 < SR.FOLLOW_R + 1.5, "the steed follows its dismounted rider (%.1f → %.1f m)" % [d0, d1])
	SR.set_wait(s, true)
	var sp0: Vector3 = s.pos
	r.pos = r.pos + Vector3(12.0, 0, 0)
	for i in 120:
		Mobs.update_mobs(w, DT, w.T)
	h.ok(s.pos.distance_to(sp0) < 0.5, "set_wait: the steed waits")
	h.ok(not SR.remount(w, r, s), "too far to remount")
	r.pos = s.pos + Vector3(1.0, 0, 0)
	h.ok(SR.remount(w, r, s) and SR.is_mounted(r) and SR.rider_of(w, s) == r, "remount")


# ---------------------------------------------------------------- fear
func _fear(h) -> void:
	var w = _world()
	var P = w.P
	var base: float = P.spd_mul()
	var wolf: Dictionary = Mobs.mk_mob(w, "lobo", P.pos.x + 5.0, P.pos.z, null, {"lvl": 1, "rar": 0})
	var far: Dictionary = Mobs.mk_mob(w, "lobo", P.pos.x + 60.0, P.pos.z, null, {"lvl": 1, "rar": 0})
	var n: int = SR.shriek(w, P.pos + Vector3(8, 1.6, 0))
	h.ok(n >= 2, "player and creature frightened")
	h.near(P.spd_mul() / base, SR.FEAR_SPD, 0.01, "the player is slowed")
	h.ok(SR.fear_amount(w) > 0.9, "vignette strength at full")
	h.ok(float(wolf.slow) > 0.0 and float(far.slow) == 0.0, "NPCs within range are slowed too")
	for i in int((SR.FEAR_T + 0.2) / DT):
		SR.fear_tick(w, DT)
	h.near(P.spd_mul() / base, 1.0, 0.001, "the fear wears off")
	h.ok(SR.fear_amount(w) == 0.0, "vignette gone")
	P.eq.armadura = "yelmo_heraldo"
	SR.shriek(w, P.pos)
	h.near(P.spd_mul() / base, 1.0, 0.001, "the Heraldo's helm wards off the fear")
	P.eq.armadura = null


# ---------------------------------------------------------------- the Heraldo on foot
func _leader(h) -> void:
	var w = _world()
	var P = w.P
	var pr := _pair(w, 0.0, 3.0, true)
	var s: Dictionary = pr[0]
	var L: Dictionary = pr[1]
	Combat.hurt(w, s, 1e6)
	SR.links(w)
	h.ok(not SR.is_mounted(L), "Heraldo on foot")
	L.pos = P.pos + Vector3(0, 0, 2.6)
	L.aws = 2
	L.angry = 30.0
	L.flcd = 0.0
	P.hp = 1e5
	var hp0: float = P.hp
	var kinds := {}
	for i in 600:
		Mobs.update_mobs(w, DT, w.T)
		w.T += DT
		SR.leader_tick(w, L, DT)
		if L.get("fl") is Dictionary:
			kinds[String(L.fl.ty)] = true
		P.pos = Vector3(P.pos.x, Terrain.ground(P.pos.x, P.pos.z), P.pos.z)
		if L.pos.distance_to(P.pos) > 3.5:
			L.pos = P.pos + Vector3(0, 0, 2.6)
	h.ok(not kinds.is_empty(), "flail attacks between duel exchanges %s" % str(kinds.keys()))
	h.ok(P.hp < hp0, "they land")
	# phases
	h.ok(not L.get("ph2", false), "phase 1 above half hp")
	var spm0 := float(L.get("spm", 1.0))
	L.hp = L.max * 0.45
	SR.phase_check(w, L)
	h.ok(L.get("ph2", false) and float(L.spm) > spm0, "phase 2 under half: faster")
	# phase 2 flail is faster: the same sweep lands sooner
	L.hp = L.max
	var t1 := _time_to_hit(w, L, false)
	L.hp = L.max * 0.45
	var t2 := _time_to_hit(w, L, true)
	h.ok(t2 < t1 * 0.85, "phase 2 flail is faster (%.2f s vs %.2f s)" % [t2, t1])
	# sweep: wide, but not behind him
	L.pos = P.pos + Vector3(0, 0, 2.6)
	L.rot_y = PI # facing the player
	h.ok(SR.sweep_hits(w, L, 10.0) >= 1, "the sweep hits in front")
	var w3 = _world()
	var pr3 := _pair(w3, 0.0, 30.0, true)
	var L3: Dictionary = pr3[1]
	Combat.hurt(w3, pr3[0], 1e6)
	SR.links(w3)
	L3.pos = w3.P.pos - Vector3(sin(0.0), 0, cos(0.0)) * 2.0
	L3.rot_y = PI # facing away from the player
	h.eq(SR.sweep_hits(w3, L3, 10.0), 0, "but not behind his back")
	# combo: thrust then sweep
	L3.rot_y = 0.0
	w3.P.hp = 1e5
	var c0: float = w3.P.hp
	SR.start_flail(w3, L3, "combo", null)
	var poses := []
	for i in 120:
		SR.leader_tick(w3, L3, DT)
		if poses.is_empty() or poses[-1] != int(L3.pose):
			poses.append(int(L3.pose))
	h.ok(poses.has(SR.POSE_THRUST) and poses.has(SR.POSE_SWEEP) and poses.find(SR.POSE_THRUST) < poses.find(SR.POSE_SWEEP), "combo: thrust then sweep %s" % str(poses))
	h.ok(w3.P.hp < c0, "the combo lands")
	h.ok(not L3.has("fl") and float(L3.flcd) > 0.0, "then a cooldown")


func _time_to_hit(w, L: Dictionary, ph2: bool) -> float:
	L.ph2 = ph2
	SR.start_flail(w, L, "sweep", null)
	var t := 0.0
	while L.get("fl") is Dictionary and int(L.fl.hit) == 0 and t < 5.0:
		SR.leader_tick(w, L, DT)
		t += DT
	L.erase("fl")
	return t


func _slam(h) -> void:
	var w = _world()
	var P = w.P
	var pr := _pair(w, 0.0, -2.0, true)
	var L: Dictionary = pr[1]
	Combat.hurt(w, pr[0], 1e6)
	SR.links(w)
	L.pos = P.pos + Vector3(0, 0, -2.2)
	L.rot_y = 0.0
	var wolf: Dictionary = Mobs.mk_mob(w, "lobo", P.pos.x + 1.0, P.pos.z, null, {"lvl": 1, "rar": 0})
	wolf.hp = 1000.0
	wolf.max = 1000.0
	P.hp = 1e5
	var hp0: float = P.hp
	var n: int = SR.slam(w, L, 30.0)
	h.ok(n >= 2, "slam AoE hits the player and the creature")
	h.ok(P.hp < hp0, "player hurt")
	h.ok(wolf.hp < 1000.0 and (float(wolf.vy) > 0.0 or float(wolf.y) > 0.0 or JS.hypot(wolf.kx, wolf.kz) > 1.0), "creature knocked down / away")
	var Ps: Array = SR.patches(w)
	h.eq(Ps.size(), 1, "a dark patch lingers")
	var evs: Array = w.events.filter(func(e): return String(e.get("k", "")) == "sombra_slam")
	h.ok(not evs.is_empty(), "slam fx event")
	# the patch: damage and slow while standing in it, then gone
	var p: Dictionary = Ps[0]
	Mobs.remove_ent(w, L) # only the patch from here on
	P.pos = Vector3(float(p.x), float(p.y), float(p.z))
	P.hp = 1e5
	for i in 90:
		SR.tick(w, DT)
	h.ok(P.hp < 1e5, "the patch burns")
	h.ok(float(P.get_meta("fear_spd", 1.0)) < 0.8, "and slows")
	for i in int((SR.PATCH_T + 0.5) / DT):
		SR.tick(w, DT)
	h.ok(SR.patches(w).is_empty(), "the patch fades")


# ---------------------------------------------------------------- the flail chain
func _chain(h) -> void:
	var c = Chain.new()
	c.links = 5
	c.link_len = 0.17
	var a := Vector3(0, 2, 0)
	for i in 120:
		c.simulate(a, DT)
	var tip: Vector3 = c.tip()
	h.near(a.y - tip.y, 5 * 0.17, 0.02, "at rest the chain hangs straight down")
	var bounded := true
	var lengths_ok := true
	var bent := 0.0
	var lag := 0.0
	# a fast swing: the handle sweeps 2.4 m sideways in 0.2 s, then stops
	for i in 60:
		var k := minf(1.0, i * DT / 0.2)
		a = Vector3(2.4 * k, 2.0 + 0.3 * sin(k * PI), 0)
		c.simulate(a, DT)
		for l in c.link_lengths():
			lengths_ok = lengths_ok and absf(float(l) - 0.17) < 1e-4
		bounded = bounded and c.tip().distance_to(a) <= 5 * 0.17 + 1e-3
		bent = maxf(bent, c.bend())
		if i < 12:
			lag = maxf(lag, a.x - c.tip().x)
	h.ok(lengths_ok, "link lengths stay constant")
	h.ok(bounded, "the head never flies further than the chain allows")
	h.ok(bent > 0.25, "the chain bends (%.2f rad)" % bent)
	h.ok(lag > 0.3, "the head lags behind the handle (%.2f m)" % lag)
	# after the stop the head swings through and past the hand (the whip)
	var past := false
	for i in 90:
		c.simulate(a, DT)
		if c.tip().x > a.x + 0.2:
			past = true
	h.ok(past, "the head whips through past the handle after it stops")
	var c2 = Chain.new()
	c2.simulate(Vector3.ZERO, DT)
	c2.simulate(Vector3(100, 0, 0), DT)
	h.ok(c2.tip().distance_to(Vector3(100, 0, 0)) <= 5 * 0.17 + 1e-3, "a teleport resets it, never stretches it")
	c.free()
	c2.free()


# ---------------------------------------------------------------- drop
func _drop(h) -> void:
	var w = _world()
	var P = w.P
	var B: Dictionary = SR.spawn_band(w, P.pos.x + 20.0, P.pos.z, 3, true, [], 0.0)
	var L: Dictionary = B.leader
	var p: Vector3 = L.pos
	SR.drop_check(w)
	h.ok(SR.drop_check(w).is_empty(), "nothing while he lives")
	Combat.hurt(w, L, 1e7)
	var got: Array = SR.drop_check(w)
	h.eq(got.size(), 1, "the Heraldo drops one unique piece")
	var item := String(got[0]) if not got.is_empty() else ""
	h.ok(item == "mayal_sombrio" or item == "yelmo_heraldo", "the flail or the helm (%s)" % item)
	h.ok(w.loot.any(func(l): return String(l.item) == item and Vector2(l.x - p.x, l.z - p.z).length() < 6.0), "on the ground where he fell")
	h.eq(SR.drop_item(String(L.id)), item, "deterministic per Heraldo")
	var both := {}
	for i in 40:
		both[SR.drop_item("h%d" % i)] = true
	h.ok(both.has("mayal_sombrio") and both.has("yelmo_heraldo"), "either piece can drop")
	# a despawned Heraldo drops nothing
	var w2 = _world()
	var B2: Dictionary = SR.spawn_band(w2, w2.P.pos.x + 20.0, w2.P.pos.z, 3, true, [], 0.0)
	SR.drop_check(w2)
	Mobs.remove_ent(w2, B2.leader)
	h.ok(SR.drop_check(w2).is_empty(), "despawned: no drop")


# ---------------------------------------------------------------- the player's flail
func _player_flail(h) -> void:
	var W: Dictionary = Ref.wpn("mayal_sombrio")
	h.ok(int(W.get("flail", 0)) == 1 and float(W.dmg) > float(Ref.wpn("espada").dmg), "the flail is a strong weapon")
	h.eq(String(Ref.t("EQUIP").mayal_sombrio.s), "arma", "equips as a weapon")
	var w = _world()
	w.P.inv["mayal_sombrio"] = 1
	w.P.eq.arma = "mayal_sombrio"
	h.eq(w.P.held_w(), "mayal_sombrio", "held in hand")
	var mp: Dictionary = Combat.melee_params("mayal_sombrio", 1.0, false)
	h.ok(float(mp.get("dmg", 0.0)) >= float(W.dmg) * 0.9, "melee params use its damage")
	var g: Node3D = load("res://scripts/game/hero_model.gd").w_mesh("mayal_sombrio")
	var ch = g.find_child("FlailChain", true, false)
	h.ok(ch != null and g.has_meta("flail"), "the hand model carries a simulated chain")
	h.tree.root.add_child(g)
	g.global_position = Vector3(0, 5, 0)
	for i in 20:
		ch._process(DT)
	h.ok(ch.tip().y < g.global_position.y, "the head hangs from the haft in the scene")
	h.ok(ch.find_child("FlailHead", true, false) != null, "spiked head model")
	g.free()


# ---------------------------------------------------------------- save
func _save(h) -> void:
	var path := "user://test_shadow_save.json"
	var w = _world()
	var P = w.P
	P.inv["mayal_sombrio"] = 1
	P.inv["yelmo_heraldo"] = 1
	P.eq.arma = "mayal_sombrio"
	P.eq.armadura = "yelmo_heraldo"
	var pr := _pair(w, 2.0, 0.0)
	var s: Dictionary = pr[0]
	Combat.hurt(w, pr[1], 1e6)
	SR.links(w)
	s.pos = P.pos + Vector3(1.5, 0, 0)
	P.inv.bayas = 3
	w.interact()
	h.ok(s.tame, "steed tamed for the save test")
	h.ok(SaveGame.save(w, path), "saved")
	var w2 = _world()
	h.ok(SaveGame.load_game(w2, path), "loaded")
	h.eq(int(w2.P.inv.get("mayal_sombrio", 0)), 1, "flail kept in the inventory")
	h.eq(String(w2.P.eq.arma), "mayal_sombrio", "flail still equipped")
	h.eq(String(w2.P.eq.armadura), "yelmo_heraldo", "helm still worn")
	h.ok(w2.P.pets.any(func(p): return p.id == s.id and p.kind == SR.STEED), "the tamed steed is in the pets")
	Pets.spawn_my_pets(w2)
	var s2 = w2.find_ent(String(s.id))
	h.ok(s2 != null and s2.tame and float(s2.max) == float(Ref.tame(SR.STEED).hp), "and comes back tamed")
	# an older save still loads
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"lvl": 2, "pets": [{"id": "x", "kind": "caballo"}]}))
	f.close()
	var w3 = _world()
	h.ok(SaveGame.load_game(w3, path), "an older save loads")
	h.eq(int(w3.P.inv.get("mayal_sombrio", 0)), 0, "no flail in it")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# ---------------------------------------------------------------- co-op
func _coop(h) -> void:
	var wh = _world()
	var pr := _pair(wh, 10.0, 4.0, true)
	var s: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	var wc = World.new()
	wc.day_t = NIGHT
	wc.P.pos = wh.P.pos
	var cc = Coop.new(wc)
	cc.net.role = "client"
	cc.apply_ents(Protocol.ents(wh))
	var cs = wc.find_ent(String(s.id))
	var cr = wc.find_ent(String(r.id))
	h.ok(cs != null and cr != null and cs.kind == SR.STEED and cr.kind == SR.LEADER, "client mirrors steed and Heraldo")
	SR.tick(wc, DT)
	h.ok(cr != null and SR.is_mounted(cr) and String(cs.get("srider", "")) == String(r.id), "client deduces the rider is seated")
	h.ok(not cs.get("bfree", false), "client: ridden steed not tamable")
	var p0: Vector3 = cs.pos
	wc.playing = true
	for i in 30:
		wc.sim(DT)
	h.ok(cs.pos.distance_to(p0) < 0.01, "host-authoritative: the client does not move it")
	# the shriek reaches the client's own player
	var base: float = wc.P.spd_mul()
	cc.boss_fx(Protocol.bfx({"k": "sombra_shriek", "x": wc.P.pos.x + 5.0, "z": wc.P.pos.z, "y": wc.P.pos.y}))
	h.ok(wc.P.spd_mul() < base * 0.8 and SR.fear_amount(wc) > 0.5, "client player frightened by the host's shriek")
	# the slam's dark patch appears on the client (cosmetic + its own slow), but never damages there
	cc.boss_fx(Protocol.bfx({"k": "sombra_slam", "x": wc.P.pos.x, "z": wc.P.pos.z, "y": wc.P.pos.y}))
	h.eq(SR.patches(wc).size(), 1, "client gets the dark patch")
	wc.P.hp = 100.0
	for i in 90:
		SR.tick(wc, DT)
	h.eq(float(wc.P.hp), 100.0, "the client never applies patch damage itself")
	cc.boss_fx(Protocol.bfx({"k": "sombra_msg", "n": SR.MSG_LEADER}))
	h.ok(wc.msgs.has(SR.MSG_LEADER), "the world event message reaches clients")
	# the flail pose is in the row the client gets
	r.pose = SR.POSE_SLAM
	cc.apply_ents(Protocol.ents(wh))
	h.eq(int(cr.pose), SR.POSE_SLAM, "flail pose mirrored (clients animate the chain locally)")
	cc.shutdown()


# ---------------------------------------------------------------- the model
func _visual(h) -> void:
	var root: Node = h.tree.root
	var cv = CreatureVisual.new()
	root.add_child(cv)
	cv.setup(SR.STEED)
	var ex: Dictionary = cv.get_meta("mm_extra", {})
	h.ok(ex.has("steed") and ex.get("seat") is Node3D, "steed model with a seat")
	var eyes := cv.find_children("Eye?", "MeshInstance3D", true, false)
	var emissive := not eyes.is_empty()
	for e in eyes:
		var m := (e as MeshInstance3D).material_override as StandardMaterial3D
		emissive = emissive and m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and m.albedo_color.r > 1.0 and m.albedo_color.g < 0.5
	h.ok(eyes.size() == 2 and emissive, "two glowing red eyes")
	h.ok(cv.find_children("Plate*", "MeshInstance3D", true, false).size() >= 5, "armour plates (chanfron, breastplate, saddle pad)")
	h.ok(cv.find_child("HoofMist", true, false) is CPUParticles3D, "dark mist from the hooves")
	var bulk: Node3D = ex.steed.bulk
	h.ok(bulk.scale.x > bulk.scale.y and bulk.scale.y > 1.0, "bulkier than the horse")
	var o := {"id": "v1", "pose": 0, "wob": 0.3}
	for i in 30:
		cv.anim(o, 12.0, i * DT, DT)
	h.eq(String(ex.steed.g.gait), "gallop", "gallops at speed")
	cv.anim(o, 4.0, 1.0, DT)
	h.eq(String(ex.steed.g.gait), "trot", "trots slower")
	o.pose = SR.POSE_REAR
	for i in 60:
		cv.anim(o, 0.0, 1.0 + i * DT, DT)
	var seat: Node3D = ex.seat
	var front := bulk.transform * Vector3(0, 1.2, 0.6)
	h.ok(front.y > 1.2 + 0.4, "rearing lifts the forehand (%.2f)" % front.y)
	h.ok(float(ex.steed.rear) > 0.95, "rear fully")
	o.pose = 0
	for i in 60:
		cv.anim(o, 0.0, 2.0 + i * DT, DT)
	h.ok(float(ex.steed.rear) < 0.05, "and comes down")
	# seat matches the sim's SEAT_Y at scale 1 (standing)
	var sy: float = seat.global_position.y - cv.global_position.y
	h.near(sy, SR.SEAT_Y, 0.08, "seat height = shadow_riders.SEAT_Y")
	# the Heraldo: new body, flail with chain
	var lv = CreatureVisual.new()
	root.add_child(lv)
	lv.setup(SR.LEADER)
	var lo := {"id": "v2", "kind": SR.LEADER, "pose": SR.POSE_SWEEP, "hp": 100.0, "max": 100.0, "af": 0, "mv": 0.0, "wob": 0.1}
	var tips: Array = []
	for i in 40:
		lv.anim(lo, 0.0, i * DT, DT)
		var sk: Skeleton3D = lv.get_meta("wraith_glb").skel
		sk.force_update_all_bone_transforms() # sin pintar, el hueso de la mano no avisa a lo que cuelga
		sk.skeleton_updated.emit()
		var ch = lv.find_child("FlailChain", true, false)
		if ch != null:
			ch._process(DT)
			tips.append(ch.tip())
	h.ok(lv.has_meta("wraith_glb"), "the Heraldo wears the new shadow body")
	h.ok(lv.find_child("Flail", true, false) != null and lv.find_child("FlailChain", true, false) != null, "flail in hand")
	var moved := tips.size() > 2 and (tips[-1] as Vector3).distance_to(tips[0]) > 0.1
	h.ok(moved, "the swing moves the flail head")
	# el jinete: modelo propio (shadow_rig.gd)
	var rv = CreatureVisual.new()
	root.add_child(rv)
	rv.setup(SR.RIDER)
	h.ok(rv.has_meta("wraith_glb") and rv.sword != null, "jinete: modelo con esqueleto y mandoble")
	var W = load("res://scripts/game/shadow_rig.gd")
	if rv.has_meta("wraith_glb"):
		var g: Dictionary = rv.get_meta("wraith_glb")
		var ap: AnimationPlayer = g.ap
		for clip in ["idle", "walk", "jog", "run", "turn_l", "turn_r", "guard", "attack", "attack2", "attack3", "hit",
				"screech", "search", "death", "ride", "ride_gallop", "ride_slash", "ride_screech"]:
			h.ok(ap.has_animation(clip), "jinete: clip %s" % clip)
		h.eq((g.sim as SpringBoneSimulator3D).get_setting_count(), W.CHAINS, "jinete: capa con física")
		var ro := {"id": "v3", "kind": SR.RIDER, "pose": 0, "af": 0, "hp": 220.0, "atk": 0.0}
		rv.anim(ro, 6.0, 0.0, DT)
		h.eq(String(g.cur), "run", "jinete: corre")
		ro.af = 2
		rv.anim(ro, 0.0, 0.1, DT)
		h.eq(String(g.cur), "attack", "jinete: carga el mandoble")
		ro.af = 0
		rv.anim(ro, 0.0, 0.2, DT)
		h.ok(String(g.cur) == "attack" and ap.speed_scale > 0.0, "jinete: descarga el golpe")
		ro.pose = SR.POSE_SHRIEK
		rv.anim(ro, 0.0, 0.3, DT)
		h.eq(String(g.cur), "screech", "jinete: chilla")
		ro.srd = "v1"
		ro.pose = 0
		for i in 150:
			rv.anim(ro, 0.0, 0.4 + i * DT, DT)
		h.eq(String(g.cur), "ride", "jinete: sentado en la silla")
		ro.pose = SR.POSE_SWORD
		ro.af = 2
		rv.anim(ro, 0.0, 3.0, DT)
		h.eq(String(g.cur), "ride_slash", "jinete: alza la hoja desde la silla")
		ro.hp = 0.0
		for i in 150:
			rv.anim(ro, 0.0, 3.1 + i * DT, DT)
		h.ok(g.dead and String(g.cur) == "death" and g.dropped, "jinete: se desploma y suelta la espada")
		h.ok(float((g.mats[0] as ShaderMaterial).get_shader_parameter("dissolve")) > 0.3, "jinete: se deshace")
		h.ok(rv.find_child("Sword", false, false) != null, "jinete: la espada queda suelta")
	h.eq(W.gait_for(0.0, 1.05), "idle", "jinete: parado")
	h.eq(W.gait_for(0.8, 1.05), "walk", "jinete: acecha andando")
	W.off = true # sin el GLB sigue el jinete de siempre
	var old = CreatureVisual.new()
	root.add_child(old)
	old.setup(SR.RIDER)
	old.anim({"id": "v4", "kind": SR.RIDER, "pose": 0, "af": 0, "mv": 6.0}, 6.0, 0.0, DT)
	h.ok(old.find_child("Cloak0", true, false) != null and old.find_child("Breastplate", true, false) != null, "jinete sin GLB: capa y armadura")
	W.off = false
	for n in [cv, lv, rv, old]:
		n.free()


## Sounds go through scripts/audio/sfx.gd (Sfx.play -> w meta "sfx_sink" in tests).
func _sounds(h) -> void:
	if not ResourceLoader.exists("res://scripts/audio/sfx.gd"):
		h.ok(true, "no sound system: skipped")
		return
	var w = _world()
	var heard: Array = []
	w.set_meta("sfx_sink", func(n, _p, _o): heard.append(String(n)))
	var fxr := Node3D.new()
	h.tree.root.add_child(fxr)
	var p: Vector3 = w.P.pos + Vector3(6, 0, 0)
	SV.fx_update(fxr, w, DT, [{"k": "sombra_shriek", "p": p}])
	h.ok("spectral_wail" in heard, "the shriek wails")
	heard.clear()
	SV.fx_update(fxr, w, DT, [{"k": "sombra_slam", "p": p, "r": SR.SLAM_R}])
	h.ok("boom" in heard and "fire_burst" in heard, "the slam booms and burns")
	heard.clear()
	SV.fx_update(fxr, w, DT, [{"k": "sombra_sweep", "p": p, "f": 0.0}])
	h.ok("swing_heavy" in heard, "the sweep swishes")
	var pair: Array = SR.spawn_pair(w, p.x, p.z, 1, false)
	pair[0].mv = 14.0
	heard.clear()
	for i in 60:
		SV.fx_update(fxr, w, DT, [])
	var hooves := heard.count("hoof")
	h.ok(hooves >= 3 and hooves <= 12, "a galloping steed drums its hooves (%d in 1 s)" % hooves)
	var b: Dictionary = SR.spawn_band(w, p.x + 10, p.z, 0, true, [], 0.0, 1)
	var L: Dictionary = b.leader
	L.pose = SR.POSE_FLAIL
	heard.clear()
	for i in 60:
		SV.fx_update(fxr, w, DT, [])
	h.ok(heard.count("whoosh_air") >= 2, "the whirling flail hums")
	fxr.free()


# a tamed steed follows and carries you, it never goes hunting on its own (mobs.gd CALM_PETS)
func _calm_steed(h) -> void:
	var w = _world()
	var P = w.P
	var st: Dictionary = Mobs.mk_mob(w, "corcel_sombrio", P.pos.x + 3.0, P.pos.z, null, {"lvl": 5, "rar": 0})
	Pets.tame_ent(w, st, "host")
	Pets.add_pet(w, st.id, st.kind)
	var wolf: Dictionary = Mobs.mk_mob(w, "lobo", P.pos.x + 9.0, P.pos.z + 4.0, null, {"lvl": 1, "rar": 0})
	wolf.angry = 30.0
	var hp0: float = wolf.hp
	for i in 240:
		Mobs.update_mobs(w, DT, w.T)
		w.T += DT
		wolf.pos = Vector3(P.pos.x + 9.0, wolf.pos.y, P.pos.z + 4.0)
	h.ok(float(wolf.hp) >= hp0, "tamed steed does not attack an angry wolf nearby")
	h.ok(JS.hypot(st.pos.x - P.pos.x, st.pos.z - P.pos.z) < 8.0, "tamed steed stays with you")
