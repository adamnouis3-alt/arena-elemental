## Oathless-style duel rules around the player (scripts/sim/duel.gd): guard / parry window, perfect parry,
## block, whiff lockout, guard break, riposte, kick, how creatures that are not swordsmen (wolves...) are
## staggered and telegraph their blows, and that nothing changes when the player does not guard. The swings
## themselves and the NPC swordsmen are tests/test_melee.gd.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Melee := preload("res://scripts/sim/melee.gd")
const DuelAI := preload("res://scripts/sim/duel_ai.gd")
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
	_kick(h)
	_mob_parried(h)
	_telegraph(h)
	_unchanged(h)
	_visuals(h)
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
	w.mob_pace = 1.0 # reference speeds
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

	# block (held past the window): the blow is stopped (Oathless), more drain, no riposte, no knock-up
	w = fresh()
	P = w.P
	w.input["guard"] = true
	step(w, 31) # .5 s old
	var st0: float = P.st
	w.events.clear()
	r = hit_front(w, 10)
	h.eq(r, "block", "held guard blocks")
	h.near(P.hp, 100.0, 1e-9, "block: no damage")
	h.near(P.st, st0 - (Duel.PARRY_DRAIN_BASE + 10 * Duel.PARRY_DRAIN_PER_DMG) * Duel.HELD_BLOCK_DRAIN_MULT, 1e-6, "block drains 1.2x a parry")
	h.near(P.rip_t, 0.0, 1e-9, "a block opens no riposte")
	h.ok(has_floater(w, "Bloqueo"), "floater 'Bloqueo'")
	h.ok(P.vel.y < 2.5, "a block does not knock the player up")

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
	var wu: float = Melee.times("katana", "sl")[0]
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
	h.near(float(P.atk.wu), wu * Duel.RIPOSTE_WINDUP_MULT, 1e-9, "riposte winds up .75x faster")
	h.ok(has_floater(w, "Contraataque"), "floater 'Contraataque'")
	h.near(P.rip_t, 0.0, 1e-9, "riposte window used up")
	var frames := 0
	while P.atk != null and frames < 120:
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
	w.attack(false)
	h.ok(P.atk != null and not P.atk.get("rip", false), "late swing is not a riposte")
	h.near(float(P.atk.wu), wu, 1e-9, "late swing keeps the normal windup")
	frames = 0
	while P.atk != null and frames < 120:
		step(w, 1)
		frames += 1
	h.near(o.hp, hp0 - 20, 1e-9, "late swing: normal damage")


# ---------------------------------------------------------------- kick
func _kick(h) -> void:
	var w = fresh()
	var P = w.P
	P.adm.noai = true
	var o := mob_front(w, "gob_gue", 1.5)
	h.ok(DuelAI.owns(o), "goblin warrior is a swordsman")
	var m := DuelAI.st(o)
	m.g = true # its guard is up
	m.gt = 0.5
	var hp0: float = o.hp
	w.events.clear()
	Duel.kick(w)
	h.near(P.st, 100.0 - Duel.KICK_ST, 1e-9, "kick costs 10 stamina")
	h.near(P.kick_t, Duel.KICK_DUR, 1e-9, "kick started")
	var n := 0
	while not P.kick_done and n < 60:
		Duel.tick_player(w, DT)
		n += 1
	h.ok(absf(n * DT - Duel.KICK_HIT_T) <= DT, "kick lands after its .3 s wind-up (%d frames)" % n)
	h.near(o.hp, hp0 - Duel.KICK_DMG, 1e-9, "kick goes through the guard: 6 damage")
	h.ok(has_floater(w, "¡Patada!"), "floater '¡Patada!'")
	h.ok(has_floater(w, "¡Guardia rota!"), "kick smashes the raised guard")
	h.near(float(o.stun), Duel.KICK_GUARD_STUN, 1e-9, "a kicked guard reels .7 s")
	h.eq(bool(m.g), false, "its guard is down")
	h.ok(float(m.st) <= 100.0 - Duel.KICK_GUARD_DRAIN + 1e-6, "kicked guard loses 20 stamina")
	h.eq(count_ev(w, "kick"), 1, "kick effect")
	# an open swordsman is only knocked back a little
	w = fresh()
	P = w.P
	P.adm.noai = true
	o = mob_front(w, "gob_gue", 1.5)
	Duel.kick(w)
	for i in 25:
		Duel.tick_player(w, DT)
	h.near(float(o.stun), Duel.KICK_STUN, 1e-9, "kick on an open fighter: .35 s")
	# a kick breaks off a windup
	w = fresh()
	P = w.P
	P.adm.noai = true
	o = mob_front(w, "gob_gue", 1.5)
	m = DuelAI.st(o)
	m.ph = "wind"
	m.wu = 1.0
	Duel.kick(w)
	for i in 25:
		Duel.tick_player(w, DT)
	h.eq(String(m.ph), "", "kick breaks off the windup")
	h.near(float(o.stun), Duel.KICK_GUARD_STUN, 1e-9, "kicked out of a windup: .7 s")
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
	# no kick during a swing
	w = fresh()
	w.attack(false)
	Duel.kick(w)
	h.near(w.P.kick_t, 0.0, 1e-9, "no kick in the middle of a swing")
	# kick a boss: damage, no stun
	w = fresh()
	o = mob_front(w, "alfa", 2.6)
	Duel.kick(w)
	for i in 25:
		Duel.tick_player(w, DT)
	h.near(float(o.get("stun", 0.0)), 0.0, 1e-9, "bosses are not stunned by kicks")


# ---------------------------------------------------------------- a creature's blow guarded
func _mob_parried(h) -> void:
	# wolf bite perfectly parried through the real update
	var w2 = fresh()
	var o2 := mob_front(w2, "lobo", 1.5)
	o2.atk = 0.0
	Duel.raise_guard(w2)
	w2.input["guard"] = true
	w2.P.grd_prev = true
	step(w2, 1)
	h.near(w2.P.hp, 100.0, 1e-9, "wolf bite perfectly parried")
	h.near(float(o2.stun), Duel.PARRIED_STAGGER * Duel.PERFECT_RECOIL_MULT, 1e-9, "wolf staggered 1.6x")
	h.ok(float(o2.atk) >= float(o2.stun) + Duel.WINDUP, "staggered wolf cannot bite before a new wind-up")
	h.near(Duel.PARRIED_STAGGER, 0.3, 0, "parried recoil .3 s (Oathless)")
	# a held block stops the bite and staggers too
	var w3 = fresh()
	var o3 := mob_front(w3, "lobo", 1.5)
	o3.atk = 0.0
	Duel.raise_guard(w3)
	w3.input["guard"] = true
	w3.P.grd_prev = true
	w3.P.grd_t = 1.0
	step(w3, 1)
	h.near(w3.P.hp, 100.0, 1e-9, "blocked wolf bite: no damage")
	h.near(float(o3.get("stun", 0.0)), Duel.PARRIED_STAGGER, 1e-9, "a block staggers the attacker as well")


# ---------------------------------------------------------------- wind-up telegraph (creatures that are not swordsmen)
func _telegraph(h) -> void:
	var w = fresh()
	var P = w.P
	var o := mob_front(w, "lobo", 1.5)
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
	h.ok(hit_frame >= 0, "the bite still lands")
	h.ok(absf((hit_frame - wind_frame) * DT - Duel.WINDUP) <= 2 * DT, "telegraph starts .45 s before the bite (%d frames)" % (hit_frame - wind_frame))
	# archers do not telegraph a melee blow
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
	# wolf bite through the real update (as tests/test_ai.gd)
	w = fresh()
	var o := mob_front(w, "lobo", 1.5)
	o.atk = 0.0
	step(w, 1)
	h.near(w.P.hp, 92.0, 1e-9, "wolf bite 8")
	h.near(float(o.atk), 1.1, 1e-9, "wolf atk = cd")
	h.ok(not o.has("stun"), "no stun key when not guarded")
	# stamina regen and walking speed unchanged
	w = fresh()
	w.P.st = 50.0
	step(w, 60)
	h.near(w.P.st, 50.0 + 22.0, 1e-6, "stamina regen 22/s without guard")
	h.near(Duel.move_mul(w.P), 1.0, 0, "no speed change without guard/kick")
	# the duel layer never draws from w.rnd
	var a = fresh()
	var b = fresh()
	var oa := mob_front(a, "gob_gue", 1.5)
	mob_front(b, "gob_gue", 1.5)
	a.input["guard"] = true
	var me: Dictionary = a.plist()[0]
	for i in 40:
		Duel.tick_player(a, DT)
		DuelAI.fight(a, oa, me, DT)
	PlayerSim.damage_player(a, 10, -sdir.x, -sdir.y)
	Duel.after_mob_hit(a, oa, "perfect", -sdir.x, -sdir.y)
	Duel.player_strike(a, oa, strike(a, true))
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
	# swordsman stamina bar + wind-up mark
	var w = fresh()
	var o := mob_front(w, "gob_gue", 3.0)
	var ov = MobOverlay.new()
	ov.setup(o)
	ov.update(o, w.P.pos)
	h.eq(ov.post.visible, false, "no stamina bar while fresh")
	h.eq(ov.warn.visible, false, "no wind-up mark")
	DuelAI.st(o).st = 40.0
	o.wind = 0.3
	ov.update(o, w.P.pos)
	h.eq(ov.post.visible, true, "stamina bar shown once spent")
	h.near(ov.post.position.y, ov.bar.position.y - 0.19, 1e-6, "stamina bar under the health bar")
	h.eq(ov.post_img.get_pixel(2 + int(124 * 0.4) - 1, 5), Color("#ffd23a"), "stamina bar is yellow up to 40 %")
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
		{"k": "wind", "id": "x", "p": p, "d": 0.45, "x": p.x, "z": p.z, "r": 1.0}, {"k": "feint", "p": p}]
	fx.update(w, DT, evs)
	h.eq(fx.stats.duel, 7, "every duel event spawns its effect")
	h.eq(fx.stats.tele, 1, "wind-up draws a ring for its duration")
	root.free()
