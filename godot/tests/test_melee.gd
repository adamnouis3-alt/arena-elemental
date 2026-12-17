## Chivalry 2 / Oathless melee (scripts/sim/melee.gd, duel.gd, duel_ai.gd): the player's attack types and their
## timings, slashes alternating sides, combos out of the release / recovery, Q feints and feints into the guard,
## morphs, the held heavy, parry → riposte → counter, chambers, being struck mid-windup, a swing parried by a
## swordsman; NPC swordsmen keeping distance, reading the windup and parrying, feinting, mixing attack types,
## riposting, backing off when tired and waiting their turn in a group; spectral knights that duel instead of
## pushing; NPC against NPC; profiles by level; co-op (mel / feint messages, the host seeing a remote's swing);
## the NPC poses.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const DuelAI := preload("res://scripts/sim/duel_ai.gd")
const Melee := preload("res://scripts/sim/melee.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const MeleePose := preload("res://scripts/game/melee_pose.gd")
const HeroModel := preload("res://scripts/game/hero_model.gd")

const DT := 1.0 / 60.0

var spot := Vector2.ZERO
var sdir := Vector2(0, 1)


func run(h) -> void:
	_find_flat(h)
	_types(h)
	_alternate(h)
	_combo(h)
	_feint(h)
	_morph(h)
	_heavy(h)
	_riposte_counter(h)
	_chamber_and_reel(h)
	_parried_by_npc(h)
	_npc_spacing_knight(h)
	_npc_reads_and_parries(h)
	_npc_tricks(h)
	_npc_tired_and_group(h)
	_npc_vs_npc(h)
	_hit_stop_player_only(h)
	_profiles(h)
	_coop(h)
	_poses(h)
	h.finished = true


# ---------------------------------------------------------------- helpers
func _find_flat(h) -> void:
	for i in 600:
		var a := i * 0.7
		var r := 60.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := true
		for k in 17:
			var px := x + sin(a) * (k - 8) * 2.5
			var pz := z + cos(a) * (k - 8) * 2.5
			if Terrain.slope_at(px, pz) > 0.3 or Terrain.ground(px, pz) < 1.0 or Terrain.biome(px, pz) != "pradera" or JS.hypot(px, pz) < 45:
				good = false
		if good:
			spot = Vector2(x, z)
			sdir = Vector2(sin(a), cos(a))
			return
	h.ok(false, "found a flat spot")


func fresh() -> Object:
	var w = World.new()
	w.spawning = false
	w.fauna = false
	w.mob_pace = 1.0
	w.day_t = 0.3
	var P = w.P
	P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	P.food = 20.0
	P.yaw = atan2(sdir.x, sdir.y)
	P.face = P.yaw
	P.st = 100.0
	return w


func mob_front(w, kind: String, d: float, lvl: int = 1) -> Dictionary:
	var p := spot + sdir * d
	var o := Mobs.mk_mob(w, kind, p.x, p.y, null, {"lvl": lvl, "rar": 0})
	o.pos = Vector3(p.x, w.P.pos.y, p.y)
	o.rot_y = atan2(-sdir.x, -sdir.y)
	o.face = o.rot_y
	o.wt = 1000.0
	o.wmove = false
	return o


func step(w, n: int) -> void:
	for i in n:
		w.sim(DT)


## Steps until the swing reaches phase ph (or ends); returns frames used.
func until_phase(w, ph: String, max_n: int = 200) -> int:
	for i in max_n:
		if w.P.atk == null or Melee.phase(w.P.atk) == ph:
			return i
		w.sim(DT)
	return max_n


func floaters(w, txt: String) -> int:
	var n := 0
	for ev in w.events:
		if ev.k == "floater" and str(ev.n) == txt:
			n += 1
	return n


func dist(w, o: Dictionary) -> float:
	return JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)


func alert(o: Dictionary) -> void:
	o.aw = 1.5
	o.aws = 2
	o.angry = 30.0


# ---------------------------------------------------------------- attack types
func _types(h) -> void:
	var W: Dictionary = Ref.wpn("katana")
	var costs := {}
	for ty in ["sl", "ov", "pk"]:
		var w = fresh()
		var P = w.P
		Combat.melee(w, false, ty if ty != "sl" else "")
		var A = P.atk
		h.ok(A != null and String(A.ty) == ty, "%s: the swing starts" % ty)
		var tm: Array = Melee.times("katana", ty)
		h.near(float(A.wu), float(tm[0]), 1e-9, "%s: windup %.3f s (Oathless × Chivalry tempo)" % [ty, float(tm[0])])
		h.near(float(A.dur), float(tm[0]) + float(tm[1]) + float(tm[2]), 1e-9, "%s: windup + release + recovery" % ty)
		h.eq(Melee.phase(A), "wind", "%s: starts in the windup" % ty)
		costs[ty] = 100.0 - P.st
		# the blow lands HIT_AT into the release
		var hit_t: float = float(A.hits[0]) * float(A.dur)
		h.near(hit_t, float(tm[0]) + float(tm[1]) * float(Melee.HIT_AT[ty]), 1e-9, "%s: blow lands mid-release" % ty)
	h.near(float(costs.sl), float(W.st), 1e-6, "slash costs the weapon's stamina")
	h.ok(float(costs.ov) > float(costs.sl) and float(costs.sl) > float(costs.pk), "overhead tires most, stab least (%.1f / %.1f / %.1f)" % [costs.ov, costs.sl, costs.pk])
	var t_ov: Array = Melee.times("katana", "ov")
	var t_pk: Array = Melee.times("katana", "pk")
	var t_sl: Array = Melee.times("katana", "sl")
	h.ok(float(t_ov[0]) > float(t_sl[0]) and float(t_sl[0]) > float(t_pk[0]), "overhead winds up slowest, stab fastest")
	h.ok(float(Melee.times("mandoble", "sl")[0]) > float(Melee.times("daga", "sl")[0]) * 1.8, "a greatsword winds up far longer than a dagger")
	# damage and reach of each type on a dummy (combat.gd STYLES)
	var dealt := {}
	for ty in ["sl", "ov", "pk"]:
		var wx = fresh()
		var o := mob_front(wx, "lobo", 1.2)
		o.hp = 1e6
		o.mhp = 1e6
		var m := {"p": wx.P.pos, "f": wx.P.face, "w": "katana", "big": false, "mu": 1.0, "sd": 1, "q": null, "ty": ty}
		if ty != "sl":
			m.st = ty
		Combat.melee_hit(wx, m)
		dealt[ty] = 1e6 - float(o.hp)
	h.ok(float(dealt.ov) > float(dealt.sl) * 1.2, "overhead hits harder (%.1f vs %.1f)" % [dealt.ov, dealt.sl])
	h.ok(float(dealt.pk) < float(dealt.sl), "stab hits a little softer (%.1f)" % dealt.pk)
	var reach: float = float(Combat.melee_params("katana", 1.0, false).reach)
	for ty in ["sl", "pk"]:
		var wy = fresh()
		var o2 := mob_front(wy, "lobo", 1.0)
		o2.hp = 1e6
		o2.mhp = 1e6
		var d: float = reach + 0.45 + float(o2.r) * 0.7
		o2.pos = Vector3(spot.x + sdir.x * d, wy.P.pos.y, spot.y + sdir.y * d)
		var m2 := {"p": wy.P.pos, "f": wy.P.face, "w": "katana", "big": false, "mu": 1.0, "sd": 1, "q": null, "ty": ty}
		if ty != "sl":
			m2.st = ty
		Combat.melee_hit(wy, m2)
		h.eq(float(o2.hp) < 1e6, ty == "pk", "just out of slash reach: only the stab lands (%s)" % ty)
	# hero pose differs for slash / overhead / stab windups
	var hm = HeroModel.new()
	var g: Node3D = hm.build("#a01828")
	var poses := []
	for ty in ["sl", "ov", "pk"]:
		var A := Melee.remote_atk("katana", false, 1, ty if ty != "sl" else "")
		A.t = float(A.wu) * 0.9
		A.p = Melee.pose_p(A)
		hm.anim({"hs": 0.0, "ground": true, "atk": A}, 1.0)
		poses.append(hm.arm_r.rotation)
	h.ok(poses[0] != poses[1] and poses[1] != poses[2] and poses[0] != poses[2], "slash, overhead and stab windups look different")
	g.free()


func _alternate(h) -> void:
	var w = fresh()
	var P = w.P
	Combat.melee(w, false)
	var s1: int = int(P.atk.side)
	step(w, int(float(P.atk.dur) / DT) + 40)
	h.ok(P.atk == null, "the swing ends")
	Combat.melee(w, false)
	h.eq(int(P.atk.side), -s1, "the next slash comes from the other side")
	P.atk = null
	Combat.melee(w, false, "ov")
	h.eq(int(P.atk.side), 1, "an overhead has no side")


# ---------------------------------------------------------------- combos
func _combo(h) -> void:
	var w = fresh()
	var P = w.P
	Combat.melee(w, false)
	var A1 = P.atk
	until_phase(w, "rel")
	h.eq(Melee.phase(P.atk), "rel", "release reached")
	Combat.melee(w, false, "ov") # pressed during the release: queued
	h.ok(P.atk == A1 and A1.nx != null, "a press during the release is queued")
	until_phase(w, "rec")
	step(w, 1)
	h.ok(P.atk != null and P.atk != A1, "the queued attack chains out of the recovery")
	h.ok(bool(P.atk.cb) and String(P.atk.ty) == "ov", "a combo overhead")
	h.near(float(P.atk.wu), float(Melee.times("katana", "ov")[0]) * Melee.COMBO_MISS_WINDUP_MULT, 1e-9, "after a miss the combo winds up ×1.2")
	# pressed during the recovery: chains at once, costs COMBO_ST more
	w = fresh()
	P = w.P
	Combat.melee(w, false)
	until_phase(w, "rec")
	var st0: float = P.st
	var A2 = P.atk
	Combat.melee(w, false, "pk")
	h.ok(P.atk != A2 and bool(P.atk.cb), "a press in the recovery starts the combo straight away")
	h.near(st0 - P.st, float(Ref.wpn("katana").st) * Melee.TYPE_ST.pk + Melee.COMBO_ST, 1e-6, "combo costs the swing + 4")
	# after a hit: ×1 but never under COMBO_MIN_WINDUP
	w = fresh()
	P = w.P
	P.adm.noai = true
	var o := mob_front(w, "lobo", 1.6)
	o.hp = 1e6
	o.mhp = 1e6
	Combat.melee(w, false)
	until_phase(w, "rec")
	h.ok(bool(P.atk.hit), "first blow lands")
	Combat.melee(w, false, "pk")
	h.near(float(P.atk.wu), maxf(float(Melee.times("katana", "pk")[0]), Melee.COMBO_MIN_WINDUP), 1e-9, "after a hit: normal windup, at least .6 s")
	# a press during the windup of a slash does not queue anything (it would morph)
	w = fresh()
	Combat.melee(w, false)
	Combat.melee(w, false)
	h.ok(w.P.atk.nx == null, "pressing the same attack in the windup changes nothing")
	# whiffed swing recovers longer
	w = fresh()
	P = w.P
	Combat.melee(w, false)
	var rc0: float = float(P.atk.rc)
	until_phase(w, "rec")
	h.near(float(P.atk.rc), rc0 * Melee.WHIFF_RECOVERY_MULT, 1e-9, "a whiff recovers ×1.3")


# ---------------------------------------------------------------- feints
func _feint(h) -> void:
	var w = fresh()
	var P = w.P
	Combat.melee(w, false)
	step(w, 6)
	var st0: float = P.st
	w.events.clear()
	h.ok(Melee.feint(w), "Q in the windup feints")
	h.ok(P.atk == null, "the swing is gone")
	h.near(st0 - P.st, Melee.FEINT_ST, 1e-6, "a feint costs 12 stamina")
	h.near(float(P.fnt_t), Melee.FEINT_POSE_T, 1e-9, "feint pose")
	h.eq(floaters(w, "Finta"), 1, "floater 'Finta'")
	var fe := false
	for ev in w.events:
		fe = fe or ev.k == "feint"
	h.ok(fe, "feint effect")
	Combat.melee(w, false)
	h.ok(P.atk == null and P.mbuf != null, "an attack pressed in the feint's .1 s recovery is buffered")
	step(w, 8)
	h.ok(P.atk != null, "and comes out once it is over")
	# no feint in the release, or of a riposte
	w = fresh()
	P = w.P
	Combat.melee(w, false)
	until_phase(w, "rel")
	h.ok(not Melee.feint(w), "the release is committed")
	w = fresh()
	P = w.P
	P.rip_t = 0.3
	Combat.melee(w, false)
	h.ok(P.atk.rip and not Melee.feint(w), "a riposte cannot be feinted")
	# the guard asked for during the windup: a feint into a parry
	w = fresh()
	P = w.P
	Combat.melee(w, false)
	step(w, 5)
	st0 = P.st
	w.input["guard"] = true
	step(w, 1)
	h.ok(P.atk == null and P.grd, "guard during the windup: feint into the guard")
	h.ok(st0 - P.st >= Melee.FEINT_ST - 0.5, "it costs a feint")
	h.ok(P.grd_t <= DT, "the parry window is fresh")
	# the guard asked for in the recovery drops the follow-through
	w = fresh()
	P = w.P
	Combat.melee(w, false)
	until_phase(w, "rec")
	w.input["guard"] = true
	step(w, 1)
	h.ok(P.atk == null and P.grd, "guard in the recovery cuts it short")
	# guard during the release waits (committed)
	w = fresh()
	P = w.P
	Combat.melee(w, false)
	until_phase(w, "rel")
	w.input["guard"] = true
	step(w, 1)
	h.ok(P.atk != null and not P.grd, "no guard during the release")


# ---------------------------------------------------------------- morph
func _morph(h) -> void:
	var w = fresh()
	var P = w.P
	Combat.melee(w, false)
	step(w, 6)
	var st0: float = P.st
	var t0: float = float(P.atk.t)
	Combat.melee(w, false, "ov")
	h.eq(String(P.atk.ty), "ov", "another attack in the windup morphs into it")
	h.ok(bool(P.atk.mph), "morphed")
	h.near(st0 - P.st, Melee.MORPH_ST, 1e-6, "a morph costs 8 stamina")
	h.near(float(P.atk.wu), maxf(float(Melee.times("katana", "ov")[0]) + Melee.MORPH_DELAY, t0 + Melee.MORPH_DELAY), 1e-9, "the new windup (+.08 s)")
	Combat.melee(w, false, "pk")
	h.eq(String(P.atk.ty), "ov", "only one morph per swing")
	# too late
	w = fresh()
	P = w.P
	Combat.melee(w, false)
	while float(P.atk.t) <= float(P.atk.wu) * Melee.MORPH_CUTOFF:
		step(w, 1)
	Combat.melee(w, false, "pk")
	h.eq(String(P.atk.ty), "sl", "past 60 % of the windup: no morph")


# ---------------------------------------------------------------- heavy
func _heavy(h) -> void:
	var w = fresh()
	var P = w.P
	w.input["atk"] = true
	Combat.melee(w, false)
	var wu0: float = float(P.atk.wu)
	step(w, int(Melee.HEAVY_HOLD / DT) + 2)
	h.ok(bool(P.atk.big), "held through .18 s of the windup: heavy")
	h.ok(float(P.atk.wu) > wu0 * 1.4, "the heavy winds up ×1.5")
	w.input["atk"] = false
	w = fresh()
	Combat.melee(w, false)
	step(w, 20)
	h.ok(not bool(w.P.atk.big), "a tap stays a light slash")
	w = fresh()
	Combat.melee(w, true)
	h.ok(bool(w.P.atk.big), "F: heavy at once")


# ---------------------------------------------------------------- parry → riposte → counter
func _riposte_counter(h) -> void:
	var w = fresh()
	var P = w.P
	w.input["guard"] = true
	step(w, 11)
	P.inc = {"t": w.T, "ty": "ov", "sd": 1.0, "hv": false}
	h.eq(PlayerSim.damage_player(w, 10, -sdir.x * 6, -sdir.y * 6), "parry", "an overhead parried")
	h.eq(String(P.rip_ty), "ov", "the parried direction is remembered")
	w.input["guard"] = false
	Combat.melee(w, false, "ov")
	h.ok(bool(P.atk.rip) and bool(P.atk.ctr), "riposting the same way: a counter")
	h.near(float(P.atk.wu), float(Melee.times("katana", "ov")[0]) * Melee.COUNTER_WINDUP_MULT, 1e-9, "counter winds up ×.6")
	# a counter's windup turns a blow aside
	var hp0: float = P.hp
	h.eq(PlayerSim.damage_player(w, 10, -sdir.x * 6, -sdir.y * 6), "parry", "a blow into a counter's windup is turned aside")
	h.near(P.hp, hp0, 1e-9, "no damage")
	h.ok(P.atk != null and Melee.phase(P.atk) == "wind", "the counter goes on")
	# another type: an ordinary riposte (×.75)
	w = fresh()
	P = w.P
	w.input["guard"] = true
	step(w, 11)
	P.inc = {"t": w.T, "ty": "ov", "sd": 1.0, "hv": false}
	PlayerSim.damage_player(w, 10, -sdir.x * 6, -sdir.y * 6)
	w.input["guard"] = false
	Combat.melee(w, false, "pk")
	h.ok(bool(P.atk.rip) and not bool(P.atk.ctr), "a riposte the other way is not a counter")
	h.near(float(P.atk.wu), float(Melee.times("katana", "pk")[0]) * Melee.RIPOSTE_WINDUP_MULT, 1e-9, "riposte winds up ×.75")
	# a heavy blow drains more stamina from the guard
	w = fresh()
	P = w.P
	w.input["guard"] = true
	step(w, 11)
	P.inc = {"t": w.T, "ty": "sl", "sd": 1.0, "hv": true}
	PlayerSim.damage_player(w, 10, -sdir.x * 6, -sdir.y * 6)
	h.near(100.0 - P.st, (Duel.PARRY_DRAIN_BASE + 10 * Duel.PARRY_DRAIN_PER_DMG) * Melee.HEAVY_DRAIN_MULT, 1e-6, "a parried heavy drains ×1.5")


# ---------------------------------------------------------------- chamber / struck mid-windup
func _chamber_and_reel(h) -> void:
	var w = fresh()
	var P = w.P
	P.combo = 0
	Combat.melee(w, false) # slash from side 1
	step(w, 6)
	var sd: int = int(P.atk.side)
	var st0: float = P.st
	P.inc = {"t": w.T, "ty": "sl", "sd": float(-sd), "hv": false}
	w.events.clear()
	h.eq(PlayerSim.damage_player(w, 10, -sdir.x * 6, -sdir.y * 6), "parry", "a mirrored slash just started: chamber")
	h.near(P.hp, 100.0, 1e-9, "no damage")
	h.ok(bool(P.atk.rip), "the chamber's swing is a riposte")
	h.ok(float(P.atk.wu) <= float(P.atk.t) + Melee.CHAMBER_FOLLOWUP + 1e-9, "and lands .15 s later")
	h.near(st0 - P.st, Melee.CHAMBER_ST, 1e-6, "a chamber costs 15 stamina")
	h.eq(floaters(w, "¡Contragolpe en espejo!"), 1, "floater '¡Contragolpe en espejo!'")
	# the same side is not a mirror: struck, the windup is broken off
	w = fresh()
	P = w.P
	P.combo = 0
	Combat.melee(w, false)
	step(w, 6)
	P.inc = {"t": w.T, "ty": "sl", "sd": float(P.atk.side), "hv": false}
	h.eq(PlayerSim.damage_player(w, 10, -sdir.x * 6, -sdir.y * 6), "hit", "not mirrored: the blow lands")
	h.ok(P.atk == null, "the windup is broken off")
	h.near(float(P.stg), Melee.HIT_STUN, 1e-9, "the player reels .35 s")
	while float(P.stg) > Melee.INPUT_BUFFER * 0.5:
		step(w, 1)
	Combat.melee(w, false)
	h.ok(P.atk == null and P.mbuf != null, "a press while reeling is buffered")
	step(w, int(Melee.INPUT_BUFFER * 0.5 / DT) + 2)
	h.ok(P.atk != null, "and comes out when the reeling ends")
	# too late for a chamber
	w = fresh()
	P = w.P
	P.combo = 0
	Combat.melee(w, false)
	step(w, int(Melee.CHAMBER_WINDOW / DT) + 3)
	P.inc = {"t": w.T, "ty": "sl", "sd": float(-int(P.atk.side)), "hv": false}
	h.eq(PlayerSim.damage_player(w, 10, -sdir.x * 6, -sdir.y * 6), "hit", "a mirror started too early is no chamber")
	# a live swing (release) is not broken off: a trade
	w = fresh()
	P = w.P
	Combat.melee(w, false)
	until_phase(w, "rel")
	PlayerSim.damage_player(w, 10, -sdir.x * 6, -sdir.y * 6)
	h.ok(P.atk != null and Melee.phase(P.atk) == "rel", "struck during the release: the swing goes on (trade)")


# ---------------------------------------------------------------- the player's swing parried by a swordsman
func _parried_by_npc(h) -> void:
	var w = fresh()
	var P = w.P
	P.adm.noai = true
	var o := mob_front(w, "gob_gue", 1.5)
	var m := DuelAI.st(o)
	m.g = true
	m.gt = 0.2
	var hp0: float = o.hp
	w.events.clear()
	Combat.melee(w, false)
	var n := 0
	while P.atk != null and n < 120:
		step(w, 1)
		n += 1
		if float(P.stg) > 0:
			break
	h.near(float(o.hp), hp0, 1e-9, "the swordsman's guard stops the blow")
	h.ok(P.atk == null, "the player's swing stops on the guard")
	h.near(float(P.stg), Melee.PARRIED_RECOIL - DT * 0, DT + 1e-9, "the player reels .3 s")
	h.ok(float(m.rp) > 0, "the swordsman's riposte window opens")
	h.ok(floaters(w, "Para") >= 1, "floater 'Para'")
	# perfect: longer recoil
	w = fresh()
	P = w.P
	P.adm.noai = true
	o = mob_front(w, "gob_gue", 1.5)
	m = DuelAI.st(o)
	Combat.melee(w, false)
	var hit_t: float = float(P.atk.hits[0]) * float(P.atk.dur)
	while float(P.atk.t) + DT < hit_t - 0.05:
		step(w, 1)
	m.g = true
	m.gt = 0.0
	step(w, 8)
	h.ok(float(P.stg) > Melee.PARRIED_RECOIL, "a perfect parry staggers the player longer (%.2f)" % float(P.stg))
	# held block: no riposte for it
	w = fresh()
	P = w.P
	P.adm.noai = true
	o = mob_front(w, "gob_gue", 1.5)
	m = DuelAI.st(o)
	m.g = true
	m.gt = 0.6
	Combat.melee(w, false)
	step(w, 80)
	h.near(float(m.rp), 0.0, 1e-9, "a held block opens no riposte")
	h.ok(float(m.st) < 100.0, "blocking cost it stamina")
	# a hit breaks its windup off
	w = fresh()
	P = w.P
	P.adm.noai = true
	o = mob_front(w, "gob_gue", 1.5)
	m = DuelAI.st(o)
	m.ph = "wind"
	m.t = 0.4
	m.wu = 5.0
	Combat.melee(w, false)
	step(w, 80)
	h.ok(float(o.hp) < float(o.max), "the blow lands on a winding-up swordsman")
	h.eq(String(m.ph), "", "its windup is broken off")
	# heavy through an empty-stamina guard: broken
	w = fresh()
	P = w.P
	P.adm.noai = true
	o = mob_front(w, "gob_gue", 1.5)
	m = DuelAI.st(o)
	m.g = true
	m.gt = 0.2
	m.st = 3.0
	hp0 = o.hp
	w.events.clear()
	Combat.melee(w, false)
	step(w, 80)
	h.ok(float(o.hp) < hp0, "no stamina: the guard breaks and the blow lands")
	h.ok(floaters(w, "¡Guardia rota!") >= 1, "floater '¡Guardia rota!'")


# ---------------------------------------------------------------- spectral knight: duels, does not push
func _npc_spacing_knight(h) -> void:
	for kind in ["caballero_espectral", "orco"]:
		var w = fresh()
		var P = w.P
		var o := mob_front(w, kind, 6.0, 12)
		alert(o)
		h.ok(DuelAI.owns(o), "%s duels (duel_ai.gd)" % kind)
		var dmin := 99.0
		var wind_first := false
		var hit_first := -1.0
		var saw_wind := false
		var swings0 := 0
		for i in 600:
			P.hp = 100.0
			var hp_b: float = P.hp
			w.sim(DT)
			if i > 120:
				dmin = minf(dmin, dist(w, o))
			if float(o.get("wind", 0.0)) > 0:
				saw_wind = true
			if P.hp < hp_b and hit_first < 0:
				hit_first = i
				wind_first = saw_wind
		var min_d: float = float(o.r) * 0.7 + 0.45 + 0.55
		h.ok(dmin > min_d - 0.25, "%s keeps a sword's distance, no bumping (closest %.2f m, bodies %.2f m)" % [kind, dmin, min_d])
		h.ok(dmin < DuelAI.reach_of(o) + 1.5, "%s still comes into reach (closest %.2f m)" % [kind, dmin])
		h.ok(int(o.ml.get("swings", 0)) >= 1, "%s swings (%d)" % [kind, int(o.ml.get("swings", 0))])
		h.ok(hit_first >= 0 and wind_first, "%s's first blow came after a visible windup" % kind)
		h.ok(float(o.atk) >= 0.5, "the old timer blow never fires")
	h.eq(DuelAI.npc_weapon("caballero_espectral"), "mandoble", "the knight swings a greatsword (slow, readable windups)")
	var kp: Dictionary = DuelAI.profile({"kind": "caballero_espectral", "lvl": 1})
	h.ok(int(kp.tier) >= 2, "the knight fights at least as a veteran")
	# dungeon boss version (dungeon_sim.gd): also a duelist when not flagged boss
	h.ok(DuelAI.owns({"kind": "caballero_espectral", "lvl": 20}), "the dungeon knight is driven by the duel AI")


# ---------------------------------------------------------------- reads the windup and parries
func _npc_reads_and_parries(h) -> void:
	var guarded := 0
	var swings := 0
	var ripostes := 0
	for trial in 3:
		var w = fresh()
		var P = w.P
		var o := mob_front(w, "orco", 2.2, 30)
		o.id = "lector%d" % trial
		alert(o)
		var m := DuelAI.st(o)
		var was := ""
		for i in 900:
			P.hp = 100.0
			P.st = 100.0
			P.yaw = atan2(o.pos.x - P.pos.x, o.pos.z - P.pos.z)
			if P.atk == null and float(P.stg) <= 0 and dist(w, o) < 3.0:
				Combat.melee(w, false, ["", "ov", "pk"][(i / 40) % 3])
				swings += 1
			w.events.clear()
			w.sim(DT)
			guarded += floaters(w, "Para") + floaters(w, "¡Parada perfecta!") + floaters(w, "Bloquea")
			if String(m.ph) == "wind" and was != "wind" and bool(m.rip):
				ripostes += 1
			was = String(m.ph)
	h.ok(swings >= 6, "the player kept swinging (%d)" % swings)
	h.ok(guarded >= 3, "a champion orc reads the windups and parries (%d of %d)" % [guarded, swings])
	h.ok(ripostes >= 1, "and ripostes after a parry (%d)" % ripostes)


# ---------------------------------------------------------------- feints, morphs, mixed attacks
func _npc_tricks(h) -> void:
	var types := {}
	var feints := 0
	var morphs := 0
	var combos := 0
	for trial in 5:
		var w = fresh()
		var P = w.P
		var o := mob_front(w, "orco", 2.4, 30)
		o.id = "duelo%d" % trial # its own rolls (NpcAI.hrand hashes the id)
		alert(o)
		var m := DuelAI.st(o)
		var was := ""
		for i in 1500:
			P.hp = 100.0
			P.yaw = atan2(o.pos.x - P.pos.x, o.pos.z - P.pos.z)
			# the player parries now and then (the AI fakes those who guard)
			w.input["guard"] = float(o.get("wind", 0.0)) > 0 and float(o.wind) < 0.3 and i % 3 == 0
			w.sim(DT)
			if String(m.ph) == "wind" and was != "wind":
				types[String(m.ty)] = true
				if bool(m.cb):
					combos += 1
			was = String(m.ph)
		feints += int(m.get("feints", 0))
		morphs += int(m.get("morphs", 0))
	h.ok(types.size() == 3, "it mixes slash, overhead and stab (%s)" % str(types.keys()))
	h.ok(feints >= 1, "a champion feints (%d)" % feints)
	h.ok(morphs >= 1, "and morphs its swing (%d)" % morphs)
	h.ok(combos >= 1, "and chains combos (%d)" % combos)
	# low level: plainer
	var p0: Dictionary = DuelAI.profile({"kind": "orco", "lvl": 1})
	h.near(float(p0.morph), 0.0, 1e-9, "a recruit never morphs")


# ---------------------------------------------------------------- tired, groups
func _npc_tired_and_group(h) -> void:
	var w = fresh()
	var P = w.P
	var o := mob_front(w, "orco", 2.2, 10)
	alert(o)
	var m := DuelAI.st(o)
	step(w, 30)
	for i in 150:
		P.hp = 100.0
		m.st = 5.0
		w.sim(DT)
	var v := DuelAI.view(w, o, w.plist()[0])
	h.ok(dist(w, o) > float(v.reach) + 0.4, "out of stamina it backs out of reach (%.2f m > %.2f)" % [dist(w, o), float(v.reach)])
	h.eq(String(m.ph), "", "and does not swing")
	# four at once: at most two press, the others wait further out
	w = fresh()
	P = w.P
	var g: Array = []
	for i in 4:
		var e := mob_front(w, "orco", 4.0 + i * 0.6, 10)
		e.pos.x += (i - 1.5) * 1.2
		alert(e)
		g.append(e)
	var waiting := 0
	for i in 300:
		P.hp = 100.0
		w.sim(DT)
		if i > 120:
			for e in g:
				if e.has("ml") and bool(e.ml.wait):
					waiting += 1
					break
	h.ok(waiting > 60, "with four on one, some wait their turn (%d frames)" % waiting)


# ---------------------------------------------------------------- NPC against NPC
func _npc_vs_npc(h) -> void:
	var w = fresh()
	var a := mob_front(w, "orco", 4.0, 12)
	var b := mob_front(w, "gob_gue", 6.0, 12)
	b.rot_y = atan2(a.pos.x - b.pos.x, a.pos.z - b.pos.z)
	a.rot_y = b.rot_y + PI
	var hp0: float = float(a.hp) + float(b.hp)
	var guards := 0
	w.events.clear()
	for i in 1200:
		for pr in [[a, b], [b, a]]:
			var me: Dictionary = pr[0]
			var foe: Dictionary = pr[1]
			if me.dead or foe.dead or me.gone or foe.gone:
				continue
			if Duel.is_stunned(me):
				me.stun = maxf(0.0, float(me.stun) - DT)
				continue
			var mv: Array = DuelAI.fight(w, me, foe, DT)
			me.rot_y = float(me.face)
			me.pos.x += float(mv[0]) * float(mv[2]) * DT
			me.pos.z += float(mv[1]) * float(mv[2]) * DT
		w.T += DT
		guards += floaters(w, "Para") + floaters(w, "¡Parada perfecta!") + floaters(w, "Bloquea")
		w.events.clear()
	var hp1: float = float(a.hp) + float(b.hp)
	h.ok(hp1 < hp0 or a.dead or b.dead or a.gone or b.gone, "NPC against NPC: blows land (%d → %d)" % [int(hp0), int(hp1)])
	h.ok(int(a.ml.get("swings", 0)) + int(b.ml.get("swings", 0)) >= 4, "both swing")
	h.ok(JS.hypot(a.pos.x - b.pos.x, a.pos.z - b.pos.z) > 0.9, "they do not merge into each other")
	print("  npc vs npc: %d swings, %d guarded, hp %d → %d" % [int(a.ml.get("swings", 0)) + int(b.ml.get("swings", 0)), guards, int(hp0), int(hp1)])


# ---------------------------------------------------------------- hit-stop: the player's own fights only
## Walking past an NPC fight while bleeding: no hit-stop ever (hero_visual.gd hit_stop_for); the player's own
## blow that connects does get one, and it only slows the swing's clock, never the walk.
func _hit_stop_player_only(h) -> void:
	var HeroVisual = load("res://scripts/game/hero_visual.gd")
	var Aff = load("res://scripts/sim/afflictions.gd")
	var w = fresh()
	var a := mob_front(w, "orco", 6.0, 12)
	var b := mob_front(w, "gob_gue", 8.0, 12)
	b.rot_y = atan2(a.pos.x - b.pos.x, a.pos.z - b.pos.z)
	a.rot_y = b.rot_y + PI
	Aff.add_status(w, "me", "p", "bleed", 4.0, 30.0)
	w.input.st = 1.0 # strafe past the fight
	var hs := 0.0
	var npc_blows := 0
	var hp0: float = float(w.P.hp)
	for i in 600:
		for pr in [[a, b], [b, a]]:
			var me: Dictionary = pr[0]
			var foe: Dictionary = pr[1]
			if me.dead or foe.dead or me.gone or foe.gone or Duel.is_stunned(me):
				continue
			DuelAI.fight(w, me, foe, DT)
			me.rot_y = float(me.face)
		w.sim(DT)
		for ev in w.events:
			if ev.k == "slash" or ev.k == "gbreak" or ev.k == "parry" or ev.k == "block":
				npc_blows += 1
		hs = maxf(hs, HeroVisual.hit_stop_for(w.events, w.P))
		w.events.clear()
	h.ok(float(w.P.hp) < hp0, "the bleed ticked (%d → %d)" % [int(hp0), int(w.P.hp)])
	h.ok(int(a.ml.get("swings", 0)) + int(b.ml.get("swings", 0)) >= 2, "the NPCs fought next to the player")
	h.eq(hs, 0.0, "walking near an NPC fight while bleeding: no hit-stop")
	# the player's own blow: hit-stop, and the slowdown only touches the swing
	var w2 = fresh()
	var o := mob_front(w2, "lobo", 1.6)
	o.hp = 500.0
	o.max = 500.0
	w2.P.eq.arma = "espada"
	w2.P.hand = "arma"
	w2.events.clear()
	Combat.attack(w2, false)
	var got := 0.0
	for i in 120:
		w2.sim(DT)
		got = maxf(got, HeroVisual.hit_stop_for(w2.events, w2.P))
		w2.events.clear()
		if got > 0.0 or w2.P.atk == null:
			break
	h.ok(got > 0.0, "own blow that connects: hit-stop (%.3f s)" % got)
	var w3 = fresh()
	w3.input.fw = 1.0
	var p0: Vector3 = w3.P.pos
	w3.set_meta("hs_k", HeroVisual.HS_SCALE)
	step(w3, 30)
	h.ok(JS.hypot(w3.P.pos.x - p0.x, w3.P.pos.z - p0.z) > preload("res://scripts/sim/player_sim.gd").WALK_SPD * 0.35, "hit-stop never slows the player's walk")


# ---------------------------------------------------------------- profiles
func _profiles(h) -> void:
	var lo: Dictionary = DuelAI.profile({"kind": "orco", "lvl": 1})
	var mid: Dictionary = DuelAI.profile({"kind": "orco", "lvl": 15})
	var hi: Dictionary = DuelAI.profile({"kind": "orco", "lvl": 30})
	h.eq([int(lo.tier), int(mid.tier), int(hi.tier)], [0, 2, 3], "tiers by level: recruit / veteran / champion")
	h.ok(float(lo.react) > float(hi.react), "higher levels react faster")
	h.ok(float(lo.parry) < float(mid.parry) and float(mid.parry) < float(hi.parry), "and parry more")
	h.ok(float(lo.feint) < float(hi.feint), "and feint more")
	var esc: Dictionary = DuelAI.profile({"kind": "gob_esc", "lvl": 1})
	var gue: Dictionary = DuelAI.profile({"kind": "gob_gue", "lvl": 1})
	h.ok(float(esc.parry) > float(gue.parry), "shield-bearers guard more")
	h.eq(DuelAI.npc_weapon("gob_exp"), "daga", "scouts: dagger")
	h.eq(DuelAI.npc_weapon("orco"), "hacha", "orcs: axe")
	for k in ["lobo", "oso", "gob_arq", "elfo_arq"]:
		h.ok(not DuelAI.owns({"kind": k}), "%s does not duel" % k)
	h.ok(not DuelAI.owns({"kind": "orco", "parts": 2}), "no weapon arm: no duel")


# ---------------------------------------------------------------- co-op
func _coop(h) -> void:
	var m := Protocol.mel("katana", false, -1, "fe")
	h.eq(String(Protocol.unpack(Protocol.pack(m)).st), "fe", "a feint travels as mel st 'fe'")
	var A := Melee.remote_atk("katana", false, -1, "ov")
	h.eq(String(A.ty), "ov", "remote swing type")
	h.near(float(A.wu), float(Melee.times("katana", "ov")[0]), 1e-9, "remote swing timing = the local one")
	h.eq(A.hits.size(), 0, "a remote swing lands nothing on this side (its mh does)")
	var w = fresh()
	var c = Coop.new(w)
	var rr: Dictionary = c.add_remote("p2", "Ana")
	rr.pos = w.P.pos + Vector3(sdir.x, 0, sdir.y) * 1.5
	c._on_msg({"t": "mel", "id": "p2", "w": "katana", "big": false, "sd": 1, "st": "pk"}, "host")
	h.ok(rr.atk != null and String(rr.atk.ty) == "pk", "mel: the remote's stab starts")
	c.update_remotes(0.1)
	h.near(float(rr.atk.t), 0.1, 1e-9, "the remote swing runs")
	# the host's swordsmen see it
	var o := mob_front(w, "orco", 3.0, 10)
	var v := DuelAI.view(w, o, {"id": "p2", "pos": rr.pos})
	h.eq(String(v.ph), "wind", "a host NPC sees the remote's windup")
	h.eq(String(v.ty), "pk", "and its type")
	c._on_msg({"t": "mel", "id": "p2", "w": "katana", "big": false, "sd": 1, "st": "fe"}, "host")
	h.ok(rr.atk == null, "mel 'fe': the remote feinted")
	h.eq(String(DuelAI.view(w, o, {"id": "p2", "pos": rr.pos}).ph), "", "the NPC sees the feint")
	c.shutdown()
	# fighter state goes to clients as af bits
	var o2 := {"kind": "orco", "pos": Vector3.ZERO, "rot_y": 0.0}
	var ms := DuelAI.st(o2)
	ms.ph = "wind"
	ms.ty = "ov"
	ms.sd = -1.0
	ms.rip = true
	var af := DuelAI.af_bits(o2)
	h.ok(af & DuelAI.AF_WIND and af & DuelAI.AF_OV and af & DuelAI.AF_LEFT and af & DuelAI.AF_RIP, "af bits: windup, overhead, left, riposte")
	var row: Array = Protocol.ent_row({"id": "x", "kind": "orco", "pos": Vector3.ZERO, "rot_y": 0.0, "hp": 10.0, "max": 10.0, "af": af})
	h.eq(int(Protocol.decode_ent_row(row).get("af", 0)), af, "ent rows carry the high af bits")


# ---------------------------------------------------------------- NPC poses (creature_visual.gd via melee_pose.gd)
func _poses(h) -> void:
	var wind_ov: Dictionary = MeleePose.target(MeleePose.AF_WIND | MeleePose.AF_OV)
	var wind_pk: Dictionary = MeleePose.target(MeleePose.AF_WIND | MeleePose.AF_PK)
	var wind_sl: Dictionary = MeleePose.target(MeleePose.AF_WIND)
	var wind_sl_l: Dictionary = MeleePose.target(MeleePose.AF_WIND | MeleePose.AF_LEFT)
	h.ok(float(wind_ov.aR.x) < -2.8, "overhead windup: blade raised high")
	h.ok(float(wind_pk.tw) > 0.4, "stab windup: shoulder turned away")
	h.ok(signf(float(wind_sl.tw)) == -signf(float(wind_sl_l.tw)), "slash windup cocked to its side")
	h.ok(absf(float(wind_sl.tw)) <= 1.15, "torso twist stays under ~66 degrees")
	h.ok(float(MeleePose.target(MeleePose.AF_REL).rate) > float(wind_sl.rate) * 3, "the release is fast, the windup readable")
	h.ok(not MeleePose.target(MeleePose.AF_STAG).is_empty() and not MeleePose.target(MeleePose.AF_FEINT).is_empty(), "stagger and feint poses")
	h.ok(MeleePose.target(0).is_empty(), "no state: the body animation is left alone")
	h.ok(MeleePose.hold_for(MeleePose.AF_WIND | MeleePose.AF_OV) > 0, "rigs hold their attack clip in the windup")
	# applied on nodes: converges to the target
	var aR := Node3D.new()
	var aL := Node3D.new()
	var torso := Node3D.new()
	for i in 120:
		MeleePose.apply({"aR": aR, "aL": aL}, torso, MeleePose.AF_WIND | MeleePose.AF_OV, DT)
	h.near(aR.rotation.x, float(wind_ov.aR.x), 0.05, "the arm reaches the overhead windup")
	MeleePose.apply({"aR": aR, "aL": aL}, torso, 0, DT)
	h.ok(not aR.has_meta("ml_pose"), "state cleared when the swing is over")
	aR.free()
	aL.free()
	torso.free()
	# the hero's feint pose
	var hm = HeroModel.new()
	var g: Node3D = hm.build("#a01828")
	hm.set_gear("katana", null, "arma")
	hm.anim({"hs": 0.0, "ground": true}, 2.0)
	var idle: Vector3 = hm.arm_r.rotation
	hm.anim({"hs": 0.0, "ground": true, "feint": 0.8}, 2.0)
	h.ok(hm.arm_r.rotation != idle, "the hero's feint pose")
	g.free()
