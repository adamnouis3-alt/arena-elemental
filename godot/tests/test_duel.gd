## Oathless-style duel layer (scripts/sim/duel.gd): guard/parry window, perfect parry, block, whiff lockout,
## guard break, riposte, kick, enemy posture/stun, sword-mob guard, wind-up telegraph, and that nothing
## changes when the player does not guard (damage, timing, w.rnd stream).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Gob := preload("res://scripts/sim/goblin_ai.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const HeroModel := preload("res://scripts/game/hero_model.gd")
const MobOverlay := preload("res://scripts/game/mob_overlay.gd")
const FxRoot := preload("res://scripts/game/fx_root.gd")

const DT := 1.0 / 60.0

var spot := Vector2.ZERO
var sdir := Vector2(0, 1)


func run(h) -> void:
	_find_flat(h)
	_guard_timing(h)
	_parry_and_block(h)
	_guard_break(h)
	_riposte(h)
	_mob_guard(h)
	_kick(h)
	_posture(h)
	_mob_parried(h)
	_telegraph(h)
	_unchanged(h)
	_visuals(h)
	_styles(h)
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


## Player on the flat spot looking along sdir (yaw), full stamina, no hp regen.
func fresh() -> Object:
	var w = World.new()
	w.spawning = false
	w.fauna = false # lobos con la IA de la referencia (las manadas nuevas: test_wildlife.gd)
	w.day_t = 0.3
	var P = w.P
	P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	P.food = 20.0
	P.yaw = atan2(sdir.x, sdir.y)
	P.face = P.yaw
	P.st = 100.0
	return w


## A creature d metres in front of the player (along sdir), turned to face the player.
func mob_front(w, kind: String, d: float) -> Dictionary:
	var p := spot + sdir * d
	var o := Mobs.mk_mob(w, kind, p.x, p.y, null, {"lvl": 1, "rar": 0})
	o.pos = Vector3(p.x, w.P.pos.y, p.y)
	o.rot_y = atan2(-sdir.x, -sdir.y)
	o.face = o.rot_y
	o.wt = 1000.0
	o.wmove = false
	o.atk = 50.0
	return o


func step(w, n: int) -> void:
	for i in n:
		w.sim(DT)


## damage_player as a creature in front of the player would call it (push away from the creature)
func hit_front(w, d: float) -> String:
	return PlayerSim.damage_player(w, d, -sdir.x * 6, -sdir.y * 6)


func has_floater(w, text: String) -> bool:
	for ev in w.events:
		if ev.k == "floater" and str(ev.n) == text:
			return true
	return false


func count_ev(w, k: String) -> int:
	var n := 0
	for ev in w.events:
		if ev.k == k:
			n += 1
	return n


func strike(w, big: bool, from := Vector3.INF, f := INF) -> Dictionary:
	var P = w.P
	return {"p": P.pos if from == Vector3.INF else from, "f": P.face if f == INF else f, "w": "katana", "big": big, "mu": 1.0, "sd": 1, "q": null}


# ---------------------------------------------------------------- guard timing / whiff
func _guard_timing(h) -> void:
	var w = fresh()
	var P = w.P
	w.input["guard"] = true
	step(w, 1)
	h.eq(P.grd, true, "pressing guard raises it")
	h.near(P.grd_t, 0.0, 1e-9, "guard age starts at 0")
	h.near(P.face, P.yaw, 1e-9, "guard turns the hero to the camera yaw")
	# tap: released at once, the parry window still lasts PARRY_WINDOW
	w.input["guard"] = false
	var frames := 0
	while P.grd and frames < 200:
		step(w, 1)
		frames += 1
	h.ok(frames >= 24 and frames <= 25, "tapped guard stays up for the .4 s parry window (%d frames)" % frames)
	h.near(Duel.PARRY_WINDOW, 0.4, 0, "parry window .4 s (Oathless)")
	h.near(P.grd_lock, Duel.WHIFF_LOCK, 1e-9, "whiffed parry: .55 s lockout")
	h.near(P.st, 100.0 - Duel.WHIFF_ST, 0.15, "whiffed parry costs 6 stamina")
	# a press during the lockout does not raise the guard (buffer .15 s < lockout)
	w.input["guard"] = true
	step(w, 1)
	h.eq(P.grd, false, "no guard during the whiff lockout")
	w.input["guard"] = false
	step(w, 40)
	h.near(P.grd_lock, 0.0, 1e-9, "lockout over after .55 s")
	w.input["guard"] = true
	step(w, 1)
	h.eq(P.grd, true, "fresh press after the lockout raises the guard")
	# hold: block phase drains 6/s and stamina does not regenerate
	var st0: float = P.st
	step(w, 59) # 1 s since raised
	h.eq(P.grd, true, "held guard stays up past the window (block)")
	h.near(P.st, st0 - Duel.BLOCK_HOLD_ST * (59 * DT - Duel.PARRY_WINDOW), 0.12, "holding the block drains 6 stamina/s, no regen")
	# held for BLOCK_MAX: drops, and having stopped nothing it is a whiff
	var n := 0
	while P.grd and n < 200:
		step(w, 1)
		n += 1
	h.ok(absf((60 + n) * DT - Duel.BLOCK_MAX) <= 2 * DT, "held guard drops after 2 s (%d frames)" % (60 + n))
	h.ok(P.grd_lock > 0.5, "a held guard that blocked nothing is a whiff too")
	# holding the key does not re-raise by itself (needs a new press)
	step(w, 40)
	h.eq(P.grd, false, "holding the key after a whiff does not re-raise")
	# guard is lowered by a swing
	w.input["guard"] = false
	step(w, 1)
	w.input["guard"] = true
	step(w, 1)
	h.eq(P.grd, true, "re-pressed")
	w.attack(false)
	h.eq(P.grd, false, "attacking lowers the guard")
	h.ok(P.atk != null, "the swing goes out")
	h.ok(P.grd_lock > 0, "lowering an unused guard by swinging is a whiff")
	# cannot guard while flying / swimming / mounted / attacking
	w = fresh()
	w.P.fly = true
	w.P.pos.y += 10.0 # airborne, so flight does not end on landing this frame
	w.input["guard"] = true
	step(w, 1)
	h.eq(w.P.grd, false, "no guard while flying")


# ---------------------------------------------------------------- parry / perfect / block / arc
func _parry_and_block(h) -> void:
	# normal parry (inside the window, not perfect)
	var w = fresh()
	var P = w.P
	w.input["guard"] = true
	step(w, 11) # raised on frame 1, 10 frames old
	h.ok(P.grd_t > Duel.PERFECT_WINDOW and P.grd_t <= Duel.PARRY_WINDOW, "guard is in the parry window, past the perfect instant")
	w.events.clear()
	var r := hit_front(w, 10)
	h.eq(r, "parry", "blow inside the window is parried")
	h.near(P.hp, 100.0, 1e-9, "a parry takes no damage")
	h.near(P.st, 100.0 - (Duel.PARRY_DRAIN_BASE + 10 * Duel.PARRY_DRAIN_PER_DMG), 1e-6, "parry drains 4 + .8 * dmg stamina")
	h.near(P.rip_t, Duel.RIPOSTE_WINDOW, 1e-9, "a parry opens the .45 s riposte window")
	h.ok(has_floater(w, "Parada"), "floater 'Parada'")
	h.eq(count_ev(w, "parry"), 1, "parry sparks event")
	h.eq(P.grd_ok, true, "guard worked")
	h.ok(P.hurt_t == 0.0, "no hurt flash on a parry")
	# releasing after a parry: no whiff penalty
	w.input["guard"] = false
	step(w, 30)
	h.eq(P.grd, false, "guard lowered")
	h.near(P.grd_lock, 0.0, 1e-9, "no lockout after a guard that worked")

	# perfect parry: blow lands within .09 s of raising
	w = fresh()
	P = w.P
	w.input["guard"] = true
	step(w, 3)
	h.ok(P.grd_t <= Duel.PERFECT_WINDOW, "guard raised in the last instant")
	w.events.clear()
	r = hit_front(w, 10)
	h.eq(r, "perfect", "perfect parry")
	h.near(P.hp, 100.0, 1e-9, "perfect parry: no damage")
	h.near(P.st, 100.0 - (Duel.PARRY_DRAIN_BASE + 10 * Duel.PARRY_DRAIN_PER_DMG) * 0.25, 1e-6, "perfect parry costs .25x stamina")
	h.ok(has_floater(w, "¡Parada perfecta!"), "floater '¡Parada perfecta!'")
	var pev = null
	for ev in w.events:
		if ev.k == "parry":
			pev = ev
	h.ok(pev != null and pev.perfect, "perfect parry sparks event")
	h.near(Vector2(P.vel.x, P.vel.z).length(), 0.0, 1e-9, "perfect parry: no knockback")

	# block (held past the window): 70 % less damage, more drain, no knock-up
	w = fresh()
	P = w.P
	w.input["guard"] = true
	step(w, 31) # .5 s old
	var st0: float = P.st
	w.events.clear()
	r = hit_front(w, 10)
	h.eq(r, "block", "held guard blocks")
	h.near(P.hp, 100.0 - 10 * Duel.BLOCK_DMG_MULT, 1e-9, "block: damage x.3")
	h.near(P.st, st0 - (Duel.PARRY_DRAIN_BASE + 10 * Duel.PARRY_DRAIN_PER_DMG) * Duel.HELD_BLOCK_DRAIN_MULT, 1e-6, "block drains 1.2x a parry")
	h.near(P.rip_t, 0.0, 1e-9, "a block opens no riposte")
	h.ok(has_floater(w, "Bloqueo"), "floater 'Bloqueo'")
	h.ok(P.vel.y < 2.5, "a block does not knock the player up")
	# armour still applies on top of the block
	w = fresh()
	P = w.P
	P.eq.armadura = "armhierro"
	w.input["guard"] = true
	step(w, 31)
	hit_front(w, 10)
	h.near(P.hp, 100.0 - 10 * 0.3 * 0.7, 1e-9, "block then iron armour")

	# blows from behind or the side are not guarded
	w = fresh()
	P = w.P
	w.input["guard"] = true
	step(w, 11)
	r = PlayerSim.damage_player(w, 10, sdir.x * 6, sdir.y * 6)
	h.eq(r, "hit", "a blow from behind is not parried")
	h.near(P.hp, 90.0, 1e-9, "full damage from behind")
	P.hp = 100.0
	var side := Vector2(sdir.y, -sdir.x) # 90 degrees: outside the 70 degree half arc
	r = PlayerSim.damage_player(w, 10, side.x * 6, side.y * 6)
	h.eq(r, "hit", "a blow from the side (90 deg) is not parried")
	var near_edge := -sdir.rotated(deg_to_rad(60)) # attacker 60 deg off the facing: inside the arc
	P.hp = 100.0
	r = PlayerSim.damage_player(w, 10, near_edge.x * 6, near_edge.y * 6)
	h.eq(r, "parry", "a blow 60 deg off the facing is still parried")
	# undirected damage (no push) is never guarded
	r = PlayerSim.damage_player(w, 10, 0, 0)
	h.eq(r, "hit", "undirected damage is not guarded")


# ---------------------------------------------------------------- guard break
func _guard_break(h) -> void:
	var w = fresh()
	var P = w.P
	w.input["guard"] = true
	step(w, 11)
	P.st = 5.0
	w.events.clear()
	var r := hit_front(w, 10)
	h.eq(r, "break", "stamina emptied by a blow breaks the guard")
	h.near(P.hp, 90.0, 1e-9, "the blow lands in full")
	h.eq(P.grd, false, "guard is down")
	h.near(P.stun, Duel.GUARD_BREAK_STUN, 1e-9, "guard break stuns 1 s")
	h.eq(w.last_msg(), "¡Guardia rota!", "message '¡Guardia rota!'")
	h.eq(count_ev(w, "gbreak"), 1, "guard break effect")
	# stunned: no attack, no guard, no kick, no movement input
	w.attack(false)
	h.ok(P.atk == null, "no attack while reeling")
	Duel.kick(w)
	h.near(P.kick_t, 0.0, 1e-9, "no kick while reeling")
	h.eq(PlayerSim.wish_dir(w), [0.0, 0.0], "no movement while reeling")
	w.input["guard"] = false
	step(w, 1)
	w.input["guard"] = true
	step(w, 1)
	h.eq(P.grd, false, "no guard while reeling")
	w.input["guard"] = false
	step(w, 60)
	h.near(P.stun, 0.0, 1e-9, "stun over after 1 s")
	w.attack(false)
	h.ok(P.atk != null, "can attack again")


# ---------------------------------------------------------------- riposte
func _riposte(h) -> void:
	var w = fresh()
	var P = w.P
	P.adm.noai = true
	var o := mob_front(w, "lobo", 1.8)
	var hp0: float = o.hp
	w.input["guard"] = true
	step(w, 11)
	hit_front(w, 8)
	w.input["guard"] = false
	w.events.clear()
	w.attack(false)
	h.ok(P.atk != null and P.atk.get("rip", false), "a swing in the riposte window is a riposte")
	h.near(float(P.atk.dur), 0.42 * Duel.RIPOSTE_WINDUP_MULT, 1e-9, "riposte winds up .75x faster (katana .42 s → .315 s)")
	h.ok(has_floater(w, "Contraataque"), "floater 'Contraataque'")
	h.near(P.rip_t, 0.0, 1e-9, "riposte window used up")
	var frames := 0
	while P.atk != null and frames < 60:
		step(w, 1)
		frames += 1
	h.near(o.hp, hp0 - JS.js_round(20 * Duel.RIPOSTE_DMG_MULT), 1e-9, "riposte hits 1.5x (katana 20 → 30)")
	# outside the window: an ordinary swing
	w = fresh()
	P = w.P
	P.adm.noai = true
	o = mob_front(w, "lobo", 1.8)
	hp0 = o.hp
	w.input["guard"] = true
	step(w, 11)
	hit_front(w, 8)
	w.input["guard"] = false
	step(w, 30) # .5 s > .45
	h.near(P.rip_t, 0.0, 1e-9, "riposte window closed")
	P.atk_cd = 0.0
	w.attack(false)
	h.ok(not P.atk.get("rip", false), "late swing is not a riposte")
	h.near(float(P.atk.dur), 0.42, 1e-9, "late swing keeps the normal timing")
	while P.atk != null:
		step(w, 1)
	h.near(o.hp, hp0 - 20, 1e-9, "late swing: normal damage")


# ---------------------------------------------------------------- sword-mob guard
func _mob_guard(h) -> void:
	var w = fresh()
	var P = w.P
	var o := mob_front(w, "gob_gue", 1.5)
	o.eng = true
	o.atk = 1.0
	o.sw = 0.0
	h.eq(Duel.mob_guarding(o, P.pos), true, "engaged warrior in its cooldown guards a frontal blow")
	var hp0: float = o.hp
	w.events.clear()
	Combat.melee_hit(w, strike(w, false))
	h.near(o.hp, hp0 - JS.js_round(20 * Duel.MOB_BLOCK_MULT), 1e-9, "guarded: katana 20 → 4")
	h.ok(has_floater(w, "Bloquea"), "floater 'Bloquea'")
	h.near(float(o.posture), Duel.POSTURE_BLOCKED, 1e-9, "a blocked blow fills a little posture")
	# conditions: from behind, during its wind-up, just after its swing, unaware, stunned
	var behind: Vector3 = o.pos + Vector3(sdir.x, 0, sdir.y) * 1.5
	h.eq(Duel.mob_guarding(o, behind), false, "no guard against a blow from behind")
	o.atk = 0.3
	h.eq(Duel.mob_guarding(o, P.pos), false, "no guard while winding up")
	o.atk = 1.0
	o.sw = 0.8
	h.eq(Duel.mob_guarding(o, P.pos), false, "no guard right after its own swing")
	o.sw = 0.0
	o.eng = false
	o.angry = 0.0
	h.eq(Duel.mob_guarding(o, P.pos), false, "an unaware warrior is caught off guard")
	o.angry = 5.0
	h.eq(Duel.mob_guarding(o, P.pos), true, "an angry (hurt) warrior guards")
	for k in ["lobo", "gob_arq", "gob_exp", "gob_esc"]:
		var x := mob_front(w, k, 3.0)
		x.eng = true
		x.atk = 1.0
		h.eq(Duel.mob_guarding(x, P.pos), false, "%s has no sword guard" % k)
		Mobs.remove_ent(w, x)
	var orco := {"kind": "orco", "pos": o.pos, "rot_y": o.rot_y, "dead": 0.0, "tame": false, "boss": false, "atk": 1.0, "eng": true}
	h.eq(Duel.mob_guarding(orco, P.pos), true, "'orco' counts as a sword mob")
	# heavy attack breaks the guard and lands in full
	w = fresh()
	P = w.P
	o = mob_front(w, "gob_gue", 1.5)
	o.eng = true
	o.atk = 1.0
	hp0 = o.hp
	w.events.clear()
	Combat.melee_hit(w, strike(w, true))
	h.near(o.hp, hp0 - JS.js_round(20 * 1.7), 1e-9, "heavy goes through the guard (34)")
	h.ok(Duel.guard_broken(o), "heavy breaks the guard")
	h.ok(has_floater(w, "¡Guardia rota!"), "floater '¡Guardia rota!' on the mob")
	h.near(float(o.posture), Duel.POSTURE_HEAVY + Duel.POSTURE_GUARD_BREAK, 1e-9, "heavy through a guard: posture 30 + 15")
	hp0 = o.hp
	Combat.melee_hit(w, strike(w, false))
	h.near(o.hp, hp0 - 20, 1e-9, "while the guard is broken a light blow lands in full")
	# escudero: its existing shield stops light blows, a heavy knocks it aside
	w = fresh()
	o = mob_front(w, "gob_esc", 1.5)
	hp0 = o.hp
	Combat.melee_hit(w, strike(w, false))
	h.near(o.hp, hp0 - maxf(1, JS.js_round(20 * 0.3)), 1e-9, "escudero shield: x.3 (unchanged)")
	hp0 = o.hp
	Combat.melee_hit(w, strike(w, true))
	h.near(o.hp, hp0 - 34, 1e-9, "heavy knocks the escudero's shield aside")
	h.ok(Duel.guard_broken(o), "escudero guard broken")


# ---------------------------------------------------------------- kick
func _kick(h) -> void:
	var w = fresh()
	var P = w.P
	var o := mob_front(w, "gob_gue", 1.5)
	o.eng = true
	o.atk = 1.0
	var hp0: float = o.hp
	w.events.clear()
	Duel.kick(w)
	h.near(P.st, 100.0 - Duel.KICK_ST, 1e-9, "kick costs 10 stamina")
	h.near(P.kick_t, Duel.KICK_DUR, 1e-9, "kick started")
	var n := 0
	while not P.kick_done and n < 60:
		Duel.tick_player(w, DT)
		n += 1
	h.ok(absf(n * DT - Duel.KICK_HIT_T) <= DT, "kick lands after its .18 s wind-up (%d frames)" % n)
	h.near(o.hp, hp0 - Duel.KICK_DMG, 1e-9, "kick goes through the guard: 6 damage")
	h.ok(has_floater(w, "¡Patada!"), "floater '¡Patada!'")
	h.ok(has_floater(w, "¡Guardia rota!"), "kick breaks the raised guard")
	h.near(float(o.stun), Duel.KICK_STUN, 1e-9, "kick stuns .7 s")
	h.ok(Duel.guard_broken(o), "guard broken by the kick")
	h.near(float(o.posture), Duel.POSTURE_KICK + Duel.POSTURE_GUARD_BREAK, 1e-9, "kick through a guard: posture 45")
	h.ok(float(o.atk) >= Duel.KICK_STUN + Duel.WINDUP, "kicked mob's next attack comes after the stun + a wind-up")
	h.eq(count_ev(w, "kick"), 1, "kick effect")
	# cooldown, stamina, nothing in front
	Duel.kick(w)
	h.ok(P.kick_t < Duel.KICK_DUR, "no second kick during the first")
	w = fresh()
	P = w.P
	P.st = 5.0
	Duel.kick(w)
	h.eq(w.last_msg(), "Te falta estamina", "kick needs 10 stamina")
	h.near(P.kick_t, 0.0, 1e-9, "no kick without stamina")
	P.st = 100.0
	Duel.kick(w)
	for i in 30:
		Duel.tick_player(w, DT)
	h.ok(P.kick_done, "a kick at nothing whiffs")
	# kick from guard: lowers it without whiff penalty
	w = fresh()
	P = w.P
	w.input["guard"] = true
	step(w, 2)
	Duel.kick(w)
	h.eq(P.grd, false, "kicking lowers the guard")
	h.near(P.grd_lock, 0.0, 1e-9, "kicking out of a guard is not a whiff")
	# kick a boss: damage, no stun
	w = fresh()
	o = mob_front(w, "alfa", 2.6)
	Duel.kick(w)
	for i in 15:
		Duel.tick_player(w, DT)
	h.near(float(o.get("stun", 0.0)), 0.0, 1e-9, "bosses are not stunned by kicks")


# ---------------------------------------------------------------- posture
func _posture(h) -> void:
	var w = fresh()
	var o := mob_front(w, "gob_gue", 1.5)
	Duel.add_posture(w, o, 50)
	h.near(float(o.posture), 50, 1e-9, "posture fills")
	for i in 60: # 1 s: inside the 1.5 s delay
		Duel.tick_mob(w, o, DT)
	h.near(float(o.posture), 50, 1e-9, "posture holds for 1.5 s")
	for i in 60: # .5 s more → .5 s of decay at 15/s
		Duel.tick_mob(w, o, DT)
	h.near(float(o.posture), 50 - 0.5 * Duel.POSTURE_DECAY, 0.3, "then decays 15/s")
	w.events.clear()
	Duel.add_posture(w, o, 100)
	h.near(float(o.posture), 0, 1e-9, "full posture resets")
	h.near(float(o.pbrk), Duel.POSTURE_STUN, 1e-9, "posture broken for 2 s")
	h.ok(Duel.is_stunned(o), "posture break stuns")
	h.ok(has_floater(w, "¡Aturdido!"), "floater '¡Aturdido!'")
	h.eq(count_ev(w, "stun"), 1, "stun effect")
	var hp0: float = o.hp
	Combat.melee_hit(w, strike(w, false))
	h.near(o.hp, hp0 - 30, 1e-9, "a posture-broken mob takes 1.5x (katana 30)")
	# a stunned mob neither moves nor attacks (driven by the real update)
	w = fresh()
	var P = w.P
	o = mob_front(w, "lobo", 1.5)
	o.atk = 0.0
	Duel.stun(o, 0.5)
	h.near(float(o.atk), 0.5 + Duel.WINDUP + 0.05, 1e-9, "stun delays the next attack past a wind-up")
	step(w, 58) # .97 s: still before the attack (1.0 s)
	h.near(P.hp, 100.0, 1e-9, "no bite while stunned / winding up again")
	step(w, 6)
	h.near(P.hp, 92.0, 1e-9, "bites after stun + wind-up")
	w = fresh()
	o = mob_front(w, "lobo", 6.0)
	o.angry = 10.0
	Duel.stun(o, 1.0)
	step(w, 20)
	h.near(JS.hypot(o.vx, o.vz), 0.0, 1e-9, "a stunned creature does not chase")
	step(w, 50)
	h.ok(JS.hypot(o.vx, o.vz) > 1.0, "it chases again once the stun is over")
	# bosses and golems have no posture
	var boss := mob_front(w, "titan", 8.0)
	Duel.add_posture(w, boss, 500)
	h.ok(not boss.has("posture"), "bosses have no posture")


# ---------------------------------------------------------------- creature blow parried
func _mob_parried(h) -> void:
	for perfect in [true, false]:
		var w = fresh()
		var P = w.P
		var o := mob_front(w, "gob_gue", 1.5)
		o.atk = 0.0
		Duel.raise_guard(w)
		if not perfect:
			P.grd_t = 0.25
		w.events.clear()
		var r: Array = Gob.gob_ai(w, o, DT, 0.0, false)
		h.ok(r[3] != null, "warrior attacks")
		h.near(P.hp, 100.0, 1e-9, "warrior blow parried (%s)" % ("perfect" if perfect else "normal"))
		var stg := Duel.PARRIED_STAGGER * (Duel.PERFECT_RECOIL_MULT if perfect else 1.0)
		h.near(float(o.stun), stg, 1e-9, "attacker staggered %.2f s" % stg)
		h.near(float(o.posture), Duel.POSTURE_PERFECT if perfect else Duel.POSTURE_PARRY, 1e-9, "parry fills the attacker's posture")
		h.ok(float(o.atk) >= stg + Duel.WINDUP, "staggered attacker cannot strike before a new wind-up")
	h.near(Duel.PARRIED_STAGGER * Duel.PERFECT_RECOIL_MULT / Duel.PARRIED_STAGGER, 1.6, 1e-9, "perfect stagger is 1.6x")
	# creature (non-goblin) bite parried through the real update
	var w2 = fresh()
	var o2 := mob_front(w2, "lobo", 1.5)
	o2.atk = 0.0
	Duel.raise_guard(w2)
	w2.input["guard"] = true
	w2.P.grd_prev = true
	step(w2, 1)
	h.near(w2.P.hp, 100.0, 1e-9, "wolf bite perfectly parried")
	h.near(float(o2.stun), Duel.PARRIED_STAGGER * 1.6 - DT * 0, 1e-9, "wolf staggered")
	# a block does not stagger
	var w3 = fresh()
	var o3 := mob_front(w3, "gob_gue", 1.5)
	o3.atk = 0.0
	Duel.raise_guard(w3)
	w3.P.grd_t = 1.0
	Gob.gob_ai(w3, o3, DT, 0.0, false)
	h.near(w3.P.hp, 100.0 - o3.dm * 0.3, 1e-9, "blocked warrior blow: x.3")
	h.near(float(o3.get("stun", 0.0)), 0.0, 1e-9, "a block does not stagger the attacker")


# ---------------------------------------------------------------- wind-up telegraph
func _telegraph(h) -> void:
	var w = fresh()
	var P = w.P
	var o := mob_front(w, "gob_gue", 1.5)
	o.angry = 10.0
	o.atk = 0.6
	var hit_frame := -1
	var wind_frame := -1
	for f in 60:
		w.events.clear()
		step(w, 1)
		if wind_frame < 0 and count_ev(w, "wind") > 0:
			wind_frame = f
		if hit_frame < 0 and P.hp < 100:
			hit_frame = f
	h.ok(wind_frame >= 0, "wind-up telegraph emitted")
	h.ok(hit_frame >= 0, "the blow still lands")
	h.ok(absf((hit_frame - wind_frame) * DT - Duel.WINDUP) <= 2 * DT, "telegraph starts .45 s before the blow (%d frames)" % (hit_frame - wind_frame))
	h.ok(absf((hit_frame + 1) * DT - 0.6) <= 2 * DT, "blow lands when the existing attack timer runs out (frame %d)" % hit_frame)
	# out of reach: no telegraph
	w = fresh()
	o = mob_front(w, "gob_arq", 1.5)
	o.atk = 0.3
	step(w, 1)
	h.near(float(o.get("wind", 0.0)), 0.0, 1e-9, "archers do not telegraph a melee blow")


# ---------------------------------------------------------------- nothing changes without guarding
func _unchanged(h) -> void:
	var w = fresh()
	var P = w.P
	h.eq(PlayerSim.damage_player(w, 10, 1, 0), "hit", "unguarded blow is a plain hit")
	h.near(P.hp, 90.0, 1e-9, "unguarded: full damage")
	h.ok(P.vel.y >= 2.5, "unguarded: knocked up")
	h.near(P.hurt_t, 0.6, 1e-9, "unguarded: hurt flash .6")
	# goblin warrior (as tests/test_camps.gd)
	w = fresh()
	P = w.P
	var o := mob_front(w, "gob_gue", 1.5)
	o.atk = 0.0
	Gob.gob_ai(w, o, DT, 0.0, false)
	h.near(P.hp, 100.0 - o.dm, 1e-9, "warrior melee hits for o.dm")
	h.near(o.atk, float(Ref.mob("gob_gue").cd), 1e-12, "warrior cooldown = def.cd (no stagger)")
	h.ok(not o.has("stun"), "no stun key when not parried")
	# wolf bite through the real update (as tests/test_ai.gd)
	w = fresh()
	o = mob_front(w, "lobo", 1.5)
	o.atk = 0.0
	step(w, 1)
	h.near(w.P.hp, 92.0, 1e-9, "wolf bite 8")
	h.near(float(o.atk), 1.1, 1e-9, "wolf atk = cd")
	# stamina regen and walking speed unchanged
	w = fresh()
	w.P.st = 50.0
	step(w, 60)
	h.near(w.P.st, 50.0 + 22.0, 1e-6, "stamina regen 22/s without guard")
	h.near(Duel.move_mul(w.P), 1.0, 0, "no speed change without guard/kick")
	# normal swing: timing and mu unchanged
	w = fresh()
	w.attack(false)
	h.near(float(w.P.atk.dur), 0.42, 1e-12, "katana swing .42 s")
	# the duel layer never draws from w.rnd
	var a = fresh()
	var b = fresh()
	var oa := mob_front(a, "gob_gue", 1.5)
	mob_front(b, "gob_gue", 1.5)
	oa.eng = true
	oa.atk = 1.0
	a.input["guard"] = true
	for i in 3:
		Duel.tick_player(a, DT)
		Duel.tick_mob(a, oa, DT)
	PlayerSim.damage_player(a, 10, -sdir.x, -sdir.y)
	Duel.after_mob_hit(a, oa, "perfect", -sdir.x, -sdir.y)
	Duel.player_strike(a, oa, strike(a, true))
	Duel.add_posture(a, oa, 200)
	Duel.kick(a)
	for i in 20:
		Duel.tick_player(a, DT)
	var same := true
	for i in 8:
		same = same and a.r() == b.r()
	h.ok(same, "duel functions draw nothing from w.rnd")


# ---------------------------------------------------------------- visuals (headless: nodes and values only)
func _visuals(h) -> void:
	var hm = HeroModel.new()
	var g: Node3D = hm.build("#a01828")
	hm.set_gear("katana", null, "arma")
	hm.anim({"hs": 0.0, "ground": true, "guard": true}, 2.0)
	h.near(hm.arm_r.rotation.z, 0.75, 1e-6, "guard pose: weapon arm across the body")
	h.near(hm.arm_r.rotation.x, -1.35, 1e-6, "guard pose: weapon arm raised")
	h.ok(hm.w_hand.visible and not hm.w_back.visible, "guard draws the weapon")
	hm.anim({"hs": 0.0, "ground": true, "kick": 0.5}, 2.0)
	h.near(hm.leg_r.rotation.x, -1.55, 1e-6, "kick pose: leg out at mid-kick")
	hm.anim({"hs": 0.0, "ground": true, "stun": true}, 2.0)
	h.near(hm.body.position.y, 0.46, 1e-6, "guard-broken pose slumps")
	hm.anim({"hs": 0.0, "ground": true}, 2.0)
	h.near(hm.leg_r.rotation.x, 0.0, 1e-6, "no duel keys: idle pose unchanged")
	h.ok(not hm.w_hand.visible, "no duel keys: weapon sheathed")
	g.free()
	# posture bar + wind-up mark
	var w = fresh()
	var o := mob_front(w, "gob_gue", 3.0)
	var ov = MobOverlay.new()
	ov.setup(o)
	ov.update(o, w.P.pos)
	h.eq(ov.post.visible, false, "no posture bar at 0")
	h.eq(ov.warn.visible, false, "no wind-up mark")
	o.posture = 40.0
	o.wind = 0.3
	ov.update(o, w.P.pos)
	h.eq(ov.post.visible, true, "posture bar shown")
	h.near(ov.post.position.y, ov.bar.position.y - 0.19, 1e-6, "posture bar under the health bar")
	h.eq(ov.post_img.get_pixel(2 + int(124 * 0.4) - 1, 5), Color("#ffd23a"), "posture bar is yellow up to 40 %")
	h.eq(ov.warn.visible, true, "wind-up mark shown")
	o.wind = 0.05
	ov.update(o, w.P.pos)
	h.eq(ov.warn.modulate, Color("#fff6d0"), "mark turns white in the perfect-parry instant")
	ov.free()
	# effects for the new events
	var root := Node3D.new()
	h.tree.root.add_child(root)
	var fx = FxRoot.new()
	root.add_child(fx)
	var p: Vector3 = w.P.pos + Vector3(0, 1, 0)
	var evs := [{"k": "parry", "p": p, "perfect": true}, {"k": "parry", "p": p, "perfect": false}, {"k": "gbreak", "p": p},
		{"k": "kick", "p": p, "hit": true}, {"k": "stun", "p": p},
		{"k": "wind", "id": "x", "p": p, "d": 0.45, "x": p.x, "z": p.z, "r": 1.0}]
	fx.update(w, DT, evs)
	h.eq(fx.stats.duel, 6, "every duel event spawns its effect")
	h.eq(fx.stats.tele, 1, "wind-up draws a ring for its duration")
	root.free()


# ---------------------------------------------------------------- strike styles (mouse wheel, combat.gd STYLES)
func _styles(h) -> void:
	var w = fresh()
	w.playing = true
	var P = w.P
	var W: Dictionary = Ref.wpn(P.held_w())
	var sp: Dictionary = Ref.t("ATK")[W.t][0]
	P.st = 100.0
	Combat.melee(w, false, "ov")
	h.ok(P.atk != null and P.atk.get("st") == "ov", "wheel up: overhead strike")
	h.near(float(P.atk.dur), float(sp.d) * 1.25, 1e-6, "overhead is slower")
	h.near(100.0 - P.st, float(W.st) * 1.8 * (1.0 - P.skv("agu") * 0.08), 1e-4, "overhead costs more stamina")
	var w2 = fresh()
	w2.playing = true
	Combat.melee(w2, false, "pk")
	h.ok(w2.P.atk.get("st") == "pk" and float(w2.P.atk.dur) < float(sp.d), "wheel down: quick stab")
	var w3 = fresh()
	w3.playing = true
	Combat.melee(w3, true, "ov")
	h.ok(not w3.P.atk.has("st"), "a heavy attack ignores the style")
	# damage / reach: a dummy straight ahead
	var base: float
	for st in ["", "ov"]:
		var wx = fresh()
		var o := mob_front(wx, "lobo", 1.2)
		o.hp = 1e6
		o.mhp = 1e6
		var m := strike(wx, false)
		if st != "":
			m.st = st
		Combat.melee_hit(wx, m)
		var dealt: float = 1e6 - float(o.hp)
		if st == "":
			base = dealt
		else:
			h.ok(dealt > base * 1.3, "overhead hits harder (%.1f vs %.1f)" % [dealt, base])
	var reach: float = float(Combat.melee_params("katana", 1.0, false).reach)
	for st in ["", "pk"]:
		var wy = fresh()
		var o2 := mob_front(wy, "lobo", reach + 0.45)
		o2.hp = 1e6
		o2.mhp = 1e6
		o2.pos = Vector3(spot.x + sdir.x * (reach + 0.45 + o2.r * 0.7), wy.P.pos.y, spot.y + sdir.y * (reach + 0.45 + o2.r * 0.7))
		var m2 := strike(wy, false)
		if st != "":
			m2.st = st
		Combat.melee_hit(wy, m2)
		h.eq(float(o2.hp) < 1e6, st == "pk", "just out of slash reach: only the stab lands (%s)" % (st if st != "" else "slash"))
	# network: style survives mh / mel encoding
	var Protocol = load("res://scripts/net/protocol.gd")
	var mm := strike(w, false)
	mm.st = "pk"
	h.eq(Protocol.decode_mh(Protocol.unpack(Protocol.pack(Protocol.mh(mm)))).get("st"), "pk", "mh keeps the style")
	h.eq(Protocol.mel("katana", false, 1, "ov").st, "ov", "mel carries the style for the remote animation")
	# hero pose differs for overhead / stab
	var hm = HeroModel.new()
	hm.build("#a01828")
	var poses := []
	for st in ["", "ov", "pk"]:
		var A := {"w": "katana", "p": 0.55, "big": false, "side": 1}
		if st != "":
			A.st = st
		hm.anim({"hs": 0.0, "ground": true, "atk": A}, 1.0)
		poses.append(hm.arm_r.rotation)
	h.ok(poses[0] != poses[1] and poses[1] != poses[2], "slash, overhead and stab poses differ")
