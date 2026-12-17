## Player body seen in the scene: mkHero('#a01828') + setGear + setEl + animHero (hero_model.gd, ports of
## mundo.html 583-712, 1818, 1944, 1993-1994). main.gd places this node at P.pos / P.vis_rot (and seats
## it on the mount); this node only builds the body and animates it from P every frame.
extends Node3D

const HeroModel := preload("res://scripts/game/hero_model.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Freerun := preload("res://scripts/sim/freerun.gd")
const ElfSkin := preload("res://scripts/game/elf_skin.gd") # F6: jugar como elfo
const MoveFeel := preload("res://scripts/game/move_feel.gd") # inclinación, escalones y mirada (héroe y elfo)

var model # HeroModel
var _clips = preload("res://scripts/game/hero_clips.gd").new() # idle / run / crouch / jump / roll clips (CC0 pack)
var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var _el := -1
var _prev_rot := INF # facing last frame (turn rate → banking)
var _turn := 0.0
var _mf := MoveFeel.new() # capa de cuerpo: inclinación al acelerar y girar, escalones suaves, cabeza hacia la curva
var _stride := INF # gait phase, advanced by the distance walked (no foot sliding)
var _blk := 0.0 # block recoil (1 → 0 in BLK_T)
var _pry := 0.0 # parry deflection (1 → 0 in PRY_T)
const BLK_T := 0.28
const PRY_T := 0.22
## Hit-stop (only the local player's own swing clock and pose slow down for this long, melee.gd tick; the world
## sim and the player's movement keep full speed): seconds per event
const HS_HIT := 0.055
const HS_BIG := 0.085
const HS_PARRY := 0.07
const HS_PERFECT := 0.11
const HS_BREAK := 0.09
const HS_KICK := 0.06
const HS_BLOCK := 0.04
const HS_SCALE := 0.06 # speed of the player's swing clock during the hit-stop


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
		"guard": P.grd, "kick": (1.0 - P.kick_t / 0.7) if P.kick_t > 0 else -1.0, # duel.gd KICK_DUR
		"stun": P.stun > 0 or float(P.get("stg") if P.get("stg") != null else 0.0) > 0, # guard broken / reeling (melee.gd)
		"feint": float(P.get("fnt_t")) / 0.3 if P.get("fnt_t") != null and float(P.get("fnt_t")) > 0 else -1.0, # Q feint (melee.gd)
		"sneak": bool(P.get("sneak")) if P.get("sneak") != null else false,
		"sheath": bool(P.get("sheath")) if P.get("sheath") != null else false} # báculo a la espalda (sheath.gd)
	if held_drawn(P):
		st.drawn = true
	var tk: Array = load("res://scripts/sim/takedowns.gd").pose_state(P) # stealth kill / execution pose (freerun_pose.gd)
	if tk[0] != "":
		st.tkd = tk[0]
		st.tkp = tk[1]
	# mobility / feel (player_sim.gd; absent on co-op proxies)
	if P.get("roll_t") != null:
		const ROLL_T := 0.5 # player_sim.gd ROLL_T
		st.v2 = true
		if float(P.roll_t) > 0:
			st.roll = 1.0 - float(P.roll_t) / ROLL_T
		elif float(P.fr_roll) > 0: # free-run drop roll (freerun.gd): same somersault
			st.roll = 1.0 - float(P.fr_roll) / ROLL_T
		if P.mantle != null:
			st.mantle = clampf(float(P.mantle.t) / float(P.mantle.dur), 0.0, 1.0)
			if P.mantle.has("k"): # free-run move: vault / mantle / climb pose (freerun_pose.gd)
				st.fr = String(P.mantle.k)
		if float(P.leap_t) > 0 and not P.on_ground:
			st.leap = true
		if float(P.adash_t) > 0: # Anime Dash (player_sim.gd): progreso 0..1
			st.adash = 1.0 - float(P.adash_t) / 0.2 # player_sim.gd DASH_T
			st.adash_air = bool(P.adash_air)
		if String(P.trick) != "" and not P.on_ground and float(P.trick_dur) > 0:
			st.trick = String(P.trick)
			st.trick_k = clampf(float(P.trick_t) / float(P.trick_dur), 0.0, 1.0)
		st.air_t = float(P.air_t)
		if P.fly: # vuelo anime (hero_clips.gd fly_clip): despegue, frenada, altura, acrobacia de vuelo
			st.fto = float(P.fly_t) / 0.6 # player_sim.gd FLY_TAKEOFF
			st.fbrk = float(P.fbrk)
			st.fh = float(P.fly_h)
			st.fvy = float(P.vel.y)
			if String(P.ftrick) != "" and float(P.ftrick_dur) > 0:
				st.ftrick = String(P.ftrick)
				st.ftk = clampf(float(P.ftrick_t) / float(P.ftrick_dur), 0.0, 1.0)
		if not P.on_ground and not P.fly and not P.swim and not P.climb and float(P.vel.y) < -9.0 and float(P.air_t) > 0.6 				and not st.has("trick") and not st.has("adash") and P.atk == null:
			st.ffall = true # caída libre larga: brazos abiertos (hero_model.gd)
		st.slide = bool(P.slide)
		if float(P.land_t) > 0:
			st.land = float(P.land_k) * clampf(float(P.land_t) / 0.3, 0.0, 1.0)
		if float(P.hurt_t) > 0:
			st.hurt = clampf(float(P.hurt_t) / 0.6, 0.0, 1.0)
			st.hurt_head = int(P.hp) % 2 == 1 # chest or head reaction, varies hit to hit
		if float(P.thr_t) > 0:
			st.thr = 1.0 - float(P.thr_t) / 0.4 # projectiles.gd THROW_ANIM
		if float(P.cast_t) > 0:
			st.castp = 1.0 - clampf(float(P.cast_t) / 0.32, 0.0, 1.0) # spells.gd: the longest cast_t
		st.sprint = float(P.hs) > 8.0 and (bool(P.run) or float(P.fr_t) > 0.0 or float(P.hs) > 9.5) and P.on_ground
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
	elif P is Dictionary and int(P.get("fr", 0)) > 0: # co-op proxy: the remote's free-run move (main.gd _sync_remotes)
		Freerun.pose_keys(int(P.fr), float(P.get("fk", 0.0)), st)
	return st


## The weapon stays in the hand while it is the one in use (user choice 2026-12-07); M sheathes it on the back
## (P meta "sheathed", main.gd) until the next swing or guard. Looks only: the sim's draw_t is untouched.
static func held_drawn(P) -> bool:
	if not (P is Object) or P.get("eq") == null or String(P.get("hand")) != "arma" or P.eq.get("arma") == null:
		return false
	return not bool(P.get_meta("sheathed", false))


func anim(P, t: float, _dt: float) -> void:
	if P is Object and P.has_meta("sheathed") and (P.atk != null or P.grd):
		P.remove_meta("sheathed") # a swing or the guard draws it again
	if P.el != _el:
		_el = P.el
		var Magic = load("res://scripts/data/magic_data.gd")
		model.set_el(Magic.color(Magic.elem(P.el)))
	if P.dead <= 0:
		model.set_gear(P.eq.arma, P.eq.baculo, P.hand)
		if P.get("nuc") != null and P.eq.baculo != null: # gemas de los núcleos (grimoire.gd)
			model.set_cores(P.nuc.get(String(P.eq.baculo), []))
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
	if _sh_k > 0.0: # gesto de envainar / desenvainar (sheath.gd): la mano va al hombro y vuelve
		st.sheath_k = 1.0 - _sh_k
		st.sheath_out = _sh_out # true = desenvaina (hero_clips.gd elige la animación)
		_sh_k = maxf(0.0, _sh_k - _dt / SHEATH_T)
	if P is Object and not model.first_person: # inclinación, escalón y mirada: para el héroe y el elfo (move_feel.gd)
		_mf.update(float(P.pos.y), st, _dt)
		var elf := ElfSkin.choice() != "" # el elfo ya se inclina solo (elf_run.gd Run.lean): no doblar
		# dash: el elfo no tiene pose de dash propia (toda la inclinación va al nodo); el héroe ya se lanza en
		# hero_model.gd y aquí solo recibe parte. El asentamiento al terminar es para los dos.
		rotation.x = (0.0 if elf else _mf.lean_f) + _mf.dash_lean * (1.0 if elf else 0.45) + _mf.settle_lean
		rotation.z = 0.0 if elf else -_mf.bank
		position.y += _mf.step_dy + _mf.settle_dy
		st.lean_f = _mf.lean_f
		st.look_h = _mf.head_yaw
	else:
		rotation.x = 0.0
		rotation.z = 0.0
	if model.first_person:
		_fp_calm(st) # primera persona: correr, volar, rodar… no mueven el cuerpo ante la cámara
	var had_vrm: bool = model.get("vrm") != null
	model.anim(st, t)
	if not had_vrm and model.get("vrm") != null and P.dead <= 0:
		# the anime model hides every mkHero mesh when it mounts on the first anim (hero_vrm.gd attach), the
		# weapons already in hand included: build the gear again so they show
		model.gear_k = ""
		model.set_gear(P.eq.arma, P.eq.baculo, P.hand)
	var v = P.get("vel")
	if v is Vector3 and vr != null: # duel footwork (hero_clips.gd): velocity in the hero's frame [forward, to its left]
		var fr := float(vr)
		st.mv = Vector2(v.x * sin(fr) + v.z * cos(fr), v.x * cos(fr) - v.z * sin(fr))
	st.gw = load("res://scripts/data/ref_data.gd").wpn(P.held_w()).get("t", "") if P.hand == "arma" else "" # guard clip (hero_clips.gd)
	if model.get("vrm") == null or model.vrm.clips == null: # el joven de la catana lleva sus propios clips (catana_clips.gd)
		_clips.update(model, st, _dt) # keyframed clips on the anime hero (hero_clips.gd)
	_clips.back_gear(model, global_transform.basis if is_inside_tree() else transform.basis) # back weapons against the back (hero_clips.gd)
	if model.first_person and P.atk == null and String(st.get("ride", "")) == "" and not P.swim:
		_fp_guard(_dt) # first person at rest: hold the weapon up in view, like a duelling guard
	if model.get("vrm") != null:
		if _fpv == null:
			_fpv = load("res://scripts/game/fp_vrm.gd").new()
		_fpv.set_active(model, model.first_person)
		if model.first_person and P is Object and P.get("pitch") != null and String(st.get("ride", "")) == "":
			_fpv.update(self, P, _dt) # primera persona: sus brazos y manos reales, el arma en la mano (fp_vrm.gd)
	if P is Object: # tu aspecto de elfo (elf_skin.gd); los compañeros del cooperativo se ven como siempre
		ElfSkin.sync(self, P, st, _dt)


## Primera persona: quita de `st` todo lo que sea locomoción (andar, esprintar, volar, rodar, saltar, deslizar,
## trepar, acrobacias, retroceso…) para que el torso y los brazos queden en una postura estable y la cámara,
## dentro de la cabeza, no se llene de cuerpo. Se conservan golpes, guardia, bloqueo, parada, lanzar y conjuros.
const FP_DROP := ["roll", "mantle", "fr", "leap", "adash", "adash_air", "trick", "trick_k", "fto", "fbrk", "fh", "fvy",
	"ftrick", "ftk", "ffall", "slide", "land", "hurt", "hurt_head", "kb", "vy", "air_t", "sprint", "lean_f", "look_h",
	"lead_c", "lead_h", "tkd", "tkp", "turn", "mv", "stun", "rip"]
static func _fp_calm(st: Dictionary) -> void:
	if String(st.get("ride", "")) != "" or bool(st.get("dead", false)):
		return
	for k in FP_DROP:
		st.erase(k)
	st.hs = 0.0
	st.fly = false
	st.swim = false # de pie aunque nade: la cámara y los hombros bajan juntos (main.gd _sync_hero)
	st.climb = false
	st.ground = true
	st.stride = 0.0


## First-person idle guard (main.gd 1p viewmodel): the weapon arm comes forward and up so the blade
## stays on screen between swings; blocks, swings and parries keep their own poses (model.anim above).
const FP_GUARD := Vector3(-1.05, 0.0, 0.32)
var _fp_k := 0.0
var _fpv # fp_vrm.gd
func _fp_guard(dt: float) -> void:
	_fp_k = minf(1.0, _fp_k + dt * 6.0)
	var a: Node3D = model.arm_r
	a.rotation = a.rotation.lerp(FP_GUARD, _fp_k)


## Reacts to this frame's sim events (main.gd, before they are cleared): a blow stopped on the hero's
## guard rocks the arms back, a parry sweeps the blade.
const SHEATH_T := 0.35
var _sh_k := 0.0
var _sh_out := false
func feel(events: Array, P) -> void:
	for ev in events:
		if not ev.get("_net", false) and (ev.k == "sheathe" or ev.k == "unsheathe"):
			_sh_k = 1.0
			_sh_out = ev.k == "unsheathe"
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


## Hit-stop length for this frame's events (0 = none). Only explicit "hstop" events count, and only those whose
## attacker ("by") or victim ("to") is the local player "P": the player's own blow connecting (melee.gd /
## combat.gd strike_now), a kick landing, a sword blow on the player or the player's parry / block / broken guard
## (duel.gd guard_hit). NPC-vs-NPC fights, bleed / burn ticks and remote players' swings never freeze anything.
static func hit_stop_for(events: Array, _P = null) -> float:
	var hs := 0.0
	for ev in events:
		if ev.get("_net", false) or String(ev.get("k", "")) != "hstop":
			continue
		if String(ev.get("by", "")) != "P" and String(ev.get("to", "")) != "P":
			continue
		hs = maxf(hs, float(HS_OF.get(String(ev.get("s", "")), 0.0)))
	return hs


const HS_OF := {"hit": HS_HIT, "big": HS_BIG, "parry": HS_PARRY, "perfect": HS_PERFECT, "break": HS_BREAK,
	"kick": HS_KICK, "block": HS_BLOCK, "hurt": HS_HIT}
## At most HS_BUDGET s of hit-stop in any HS_WINDOW s (25 %): a long exchange never turns into a slideshow.
const HS_BUDGET := 0.25
const HS_WINDOW := 1.0


## Grants a requested hit-stop against the rolling budget. `hist` holds [time, granted] pairs (kept by the
## caller, main.gd); returns the seconds actually granted (0..req).
static func hs_grant(hist: Array, now: float, req: float) -> float:
	while not hist.is_empty() and now - float(hist[0][0]) >= HS_WINDOW:
		hist.pop_front()
	var used := 0.0
	for e in hist:
		used += float(e[1])
	var g := clampf(minf(req, HS_BUDGET - used), 0.0, req)
	if g > 0.0:
		hist.append([now, g])
	return g
