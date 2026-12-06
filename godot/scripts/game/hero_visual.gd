## Player body seen in the scene: mkHero('#a01828') + setGear + setEl + animHero (hero_model.gd, ports of
## mundo.html 583-712, 1818, 1944, 1993-1994). main.gd places this node at P.pos / P.vis_rot (and seats
## it on the mount); this node only builds the body and animates it from P every frame.
extends Node3D

const HeroModel := preload("res://scripts/game/hero_model.gd")
const Ref := preload("res://scripts/data/ref_data.gd")

var model # HeroModel
var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var _el := -1
var _prev_rot := INF # facing last frame (turn rate → banking)
var _turn := 0.0
var _stride := INF # gait phase, advanced by the distance walked (no foot sliding)
var _blk := 0.0 # block recoil (1 → 0 in BLK_T)
var _pry := 0.0 # parry deflection (1 → 0 in PRY_T)
const BLK_T := 0.28
const PRY_T := 0.22
## Hit-stop (main.gd slows the whole sim for this long after a connecting blow): seconds per event
const HS_HIT := 0.055
const HS_BIG := 0.085
const HS_PARRY := 0.07
const HS_PERFECT := 0.11
const HS_BREAK := 0.09
const HS_KICK := 0.06
const HS_BLOCK := 0.04
const HS_SCALE := 0.06 # sim speed during the hit-stop


## col: coat colour ("#a01828" for the local hero; co-op remotes use PAL[hashS(id)])
func _init(col: String = "#a01828") -> void:
	model = HeroModel.new()
	add_child(model.build(col))
	legs = [model.leg_l, model.leg_r]
	arms = [model.arm_l, model.arm_r]


## Builds animHero's state object from P like the reference (dead: {hs:0,ground:true,dead:true}).
static func state_of(P) -> Dictionary:
	var cap = P.get("cap")
	var pinned: bool = P is Object and P.has_meta("pin") and String(P.get_meta("pin")) != "grab" # under a creature (afflictions.gd)
	if P.dead > 0 or pinned or (cap != null and (String(cap) == "ko" or String(cap) == "drag")): # knocked out (capture.gd): lying
		var d := {"hs": 0.0, "ground": true, "dead": true}
		if P.dead > 0 and P.get("roll_t") != null: # the local hero falls (P.dead counts down from 4 s)
			d.dead_t = maxf(0.0, 4.0 - float(P.dead))
		return d
	var st := {"hs": P.hs, "ground": P.on_ground, "swim": P.swim, "fly": P.fly, "climb": P.climb, "cast": P.cast_t > 0,
		"ride": P.mount.kind if P.mount != null else "", "atk": P.atk, "drawn": P.draw_t > 0,
		"guard": P.grd, "kick": (1.0 - P.kick_t / 0.5) if P.kick_t > 0 else -1.0, "stun": P.stun > 0,
		"sneak": bool(P.get("sneak")) if P.get("sneak") != null else false}
	# mobility / feel (player_sim.gd; absent on co-op proxies)
	if P.get("roll_t") != null:
		const ROLL_T := 0.5 # player_sim.gd ROLL_T
		st.v2 = true
		if float(P.roll_t) > 0:
			st.roll = 1.0 - float(P.roll_t) / ROLL_T
		if P.mantle != null:
			st.mantle = clampf(float(P.mantle.t) / float(P.mantle.dur), 0.0, 1.0)
		st.slide = bool(P.slide)
		if float(P.land_t) > 0:
			st.land = float(P.land_k) * clampf(float(P.land_t) / 0.3, 0.0, 1.0)
		if float(P.hurt_t) > 0:
			st.hurt = clampf(float(P.hurt_t) / 0.6, 0.0, 1.0)
		st.sprint = float(P.hs) > 8.0 and (bool(P.run) or float(P.hs) > 9.5) and P.on_ground
		if not P.on_ground and not P.swim and not P.fly and not P.climb:
			st.vy = float(P.vel.y)
		if P.grd:
			st.grd_t = float(P.grd_t)
		if float(P.rip_t) > 0:
			st.rip = float(P.rip_t)
		if float(P.hurt_t) > 0 or float(P.stun) > 0: # knocked back: moving fast against the facing
			var fwd := Vector2(sin(float(P.vis_rot)), cos(float(P.vis_rot)))
			var back := -(fwd.dot(Vector2(P.vel.x, P.vel.z)))
			if back > 2.0:
				st.kb = clampf((back - 2.0) / 6.0, 0.0, 1.0)
	return st


func anim(P, t: float, _dt: float) -> void:
	if P.el != _el:
		_el = P.el
		var Magic = load("res://scripts/data/magic_data.gd")
		model.set_el(Magic.color(Magic.elem(P.el)))
	if P.dead <= 0:
		model.set_gear(P.eq.arma, P.eq.baculo, P.hand)
		load("res://scripts/game/elf_gear_models.gd").dress_hero(model, P.eq.get("armadura")) # armadura élfica
	var st := state_of(P)
	var vr = P.get("vis_rot")
	if vr != null and _dt > 0:
		if _prev_rot != INF:
			_turn = lerpf(_turn, wrapf(float(vr) - _prev_rot, -PI, PI) / _dt, minf(1.0, _dt * 10.0))
		_prev_rot = float(vr)
		st.turn = _turn
	if st.get("v2", false):
		var hs := float(P.hs)
		if P.on_ground and hs > 0.6 and String(st.ride) == "":
			if _stride == INF: # first step: the reference phase, then distance-driven
				_stride = t * (16.0 if hs > 7 else 11.0)
			else:
				_stride += _dt * HeroModel.stride_rate(hs)
			_stride = fmod(_stride, TAU * 1000.0)
			st.stride = _stride
		_blk = maxf(0.0, _blk - _dt / BLK_T)
		_pry = maxf(0.0, _pry - _dt / PRY_T)
		if _blk > 0:
			st.blk = _blk
		if _pry > 0:
			st.pry = _pry
	model.anim(st, t)


## Reacts to this frame's sim events (main.gd, before they are cleared): a blow stopped on the hero's
## guard rocks the arms back, a parry sweeps the blade.
func feel(events: Array, P) -> void:
	if not P.grd:
		return
	for ev in events:
		if ev.get("_net", false) or not ev.has("p"):
			continue
		if (ev.p as Vector3).distance_to(P.pos) > 2.5:
			continue
		if ev.k == "parry":
			_pry = 1.0
		elif ev.k == "block":
			_blk = 1.0


## Hit-stop length for this frame's events (0 = none): a melee swing of the hero that connects (a damage
## number in the same frame), a parry or block on the hero's guard, a guard break, a kick that lands.
static func hit_stop_for(events: Array, P) -> float:
	var slash := false
	var big := false
	var dmg := false
	var hs := 0.0
	for ev in events:
		if ev.get("_net", false):
			continue
		match String(ev.k):
			"slash":
				slash = true
				big = big or bool(ev.get("big", false))
			"floater":
				var n = ev.get("n")
				if (typeof(n) == TYPE_INT or typeof(n) == TYPE_FLOAT) and float(n) > 0:
					dmg = true
			"parry":
				if P.grd:
					hs = maxf(hs, HS_PERFECT if bool(ev.get("perfect", false)) else HS_PARRY)
			"gbreak":
				hs = maxf(hs, HS_BREAK)
			"kick":
				if bool(ev.get("hit", false)):
					hs = maxf(hs, HS_KICK)
			"block":
				if P.grd and ev.has("p") and (ev.p as Vector3).distance_to(P.pos) < 2.5:
					hs = maxf(hs, HS_BLOCK)
	if slash and dmg:
		hs = maxf(hs, HS_BIG if big else HS_HIT)
	return hs
