## Asesinatos sigilosos y ejecuciones (not in the reference; user request: "sneaky kills from behind and
## executions after combos").
##
## Asesinato sigiloso: behind a creature that has not noticed you (npc_ai.gd awareness o.aws < 2, not chasing
## you), within TK_R m and inside its back cone (TK_BACK), the attack click grabs it and stabs: a TK_DUR s move
## that holds you both in place and kills it at TK_KILL of the way, quietly (no alarm, no horn; a body that others
## see still makes them suspicious, npc_ai.gd on_death). Sneaking (Mayús) is not required, it only keeps you unseen.
## Ejecución: land EXEC_N blows in a row (each within COMBO_GAP s of the last, without being hit) and the next
## heavy attack (right click) on a creature in front of you (EXEC_R m, EXEC_CONE) is a finisher: EX_DUR s, a
## short slow motion around the blow (Engine.time_scale SLOW_K), the head comes off with a blade (dismember.gd).
## Not on: bosses, golems, tame / recruited / town-life creatures, flyers, big ones (vscale > MAX_SC), mounted
## or flying players, co-op clients (the host owns the creatures; a client's click stays a normal attack).
## State: P meta "tkd" {k: "sigilo" | "ejec", t, dur, id, kill, done}; P meta "tk_combo" {n, last}.
## Hooks: combat.gd attack() → press; combat.gd strike_now → on_hit; world.gd sim() → tick (after the mobs);
## hero_visual.gd state_of → st.tkd / st.tkp (pose: freerun_pose.gd); main.gd _prompt → prompt.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")

const TK_R := 2.0
const TK_BACK := -0.25 # cos of the angle between the creature's facing and the way to you: below this = behind
const TK_DUR := 1.05
const TK_KILL := 0.5
const EXEC_N := 4
const COMBO_GAP := 3.0
const EXEC_R := 3.0
const EXEC_CONE := 0.45 # cos: in front of you
const EX_DUR := 1.25
const EX_KILL := 0.55
const SLOW_K := 0.3
const SLOW_A := 0.42 # slow motion from / to this progress of the execution
const SLOW_B := 0.72
const MAX_SC := 1.7
const PROMPT_T := 0.15 # the HUD prompt is recomputed this often (s)
const NO_KINDS := ["golem", "dragon_negro", "wyvern", "titan", "alfa"]
const HEAD := 4 # dismember.gd HEAD


static var _c_coop = null


static func _coop():
	if _c_coop == null:
		_c_coop = load("res://scripts/net/coop.gd")
	return _c_coop


static var _c_combat = null


static func _combat():
	if _c_combat == null:
		_c_combat = load("res://scripts/sim/combat.gd")
	return _c_combat


static var _c_npc = null


static func _npc():
	if _c_npc == null:
		_c_npc = load("res://scripts/sim/npc_ai.gd")
	return _c_npc


## Can the player start one at all (not riding, flying, swimming, dead, already in one, or a co-op client).
static func _free(w) -> bool:
	var P = w.P
	if P.dead > 0 or P.mount != null or P.fly or P.swim or P.mantle != null or P.has_meta("tkd"):
		return false
	if String(P.cap) != "":
		return false
	var cn = _coop().of(w)
	return cn == null or _coop().auth(w)


static func _eligible(o: Dictionary) -> bool:
	if o.gone or float(o.get("dead", 0.0)) > 0 or float(o.hp) <= 0:
		return false
	if o.get("boss", false) or o.get("tame", false) or o.has("rec") or o.has("lf") or o.has("ltie"):
		return false
	if NO_KINDS.has(String(o.kind)) or float(o.get("vscale", 1.0)) > MAX_SC or bool(o.get("fly", false)):
		return false
	if String(o.get("cap", "")) != "":
		return false
	return true


static func _fwd(a: float) -> Vector2:
	return Vector2(sin(a), cos(a))


## The creature a stealth kill would take now, or null.
static func stealth_target(w):
	if not _free(w):
		return null
	var P = w.P
	var best = null
	var bd := TK_R
	for o in w.ents:
		var dx: float = P.pos.x - float(o.pos.x)
		var dz: float = P.pos.z - float(o.pos.z)
		if absf(dx) > TK_R or absf(dz) > TK_R or absf(P.pos.y - float(o.pos.y)) > 1.4:
			continue
		var d := JS.hypot(dx, dz)
		if d >= bd or d < 0.05 or not _eligible(o):
			continue
		if int(o.get("aws", 0)) >= 2 or (o.get("tgt") != null and o.get("tgt") == P and float(o.get("angry", 0.0)) > 0):
			continue
		if _fwd(float(o.rot_y)).dot(Vector2(dx, dz) / d) > TK_BACK:
			continue # it faces you
		best = o
		bd = d
	return best


static func combo(w) -> int:
	var P = w.P
	if not P.has_meta("tk_combo"):
		return 0
	var c: Dictionary = P.get_meta("tk_combo")
	if float(w.T) - float(c.last) > COMBO_GAP:
		return 0
	return int(c.n)


## The creature an execution would take now (combo ready), or null.
static func exec_target(w):
	if combo(w) < EXEC_N or not _free(w):
		return null
	var P = w.P
	var f := _fwd(float(P.face))
	var best = null
	var bd := EXEC_R
	for o in w.ents:
		var dx: float = float(o.pos.x) - P.pos.x
		var dz: float = float(o.pos.z) - P.pos.z
		if absf(dx) > EXEC_R or absf(dz) > EXEC_R or absf(P.pos.y - float(o.pos.y)) > 1.6:
			continue
		var d := JS.hypot(dx, dz)
		if d >= bd or d < 0.05 or not _eligible(o):
			continue
		if f.dot(Vector2(dx, dz) / d) < EXEC_CONE:
			continue
		best = o
		bd = d
	return best


## Attack press (combat.gd attack): true when it started a stealth kill (light click) or an execution (heavy).
static func press(w, big: bool) -> bool:
	if w.P.hand == "baculo":
		return false
	var o = exec_target(w) if big else null
	if o != null:
		_start(w, o, "ejec")
		return true
	o = stealth_target(w)
	if o != null:
		_start(w, o, "sigilo")
		return true
	return false


static func _start(w, o: Dictionary, k: String) -> void:
	var P = w.P
	var dx: float = float(o.pos.x) - P.pos.x
	var dz: float = float(o.pos.z) - P.pos.z
	var a := atan2(dx, dz)
	P.face = a
	P.vis_rot = a
	P.atk = null
	P.vel = Vector3.ZERO
	var dur := TK_DUR if k == "sigilo" else EX_DUR
	P.set_meta("tkd", {"k": k, "t": 0.0, "dur": dur, "id": o.id, "o": o, "kill": TK_KILL if k == "sigilo" else EX_KILL,
		"done": false, "at": P.pos, "d": clampf(JS.hypot(dx, dz), 0.75, 1.1), "a": a})
	load("res://scripts/sim/duel.gd").stun(o, dur + 0.5)
	if k == "sigilo":
		o.rot_y = a # the victim keeps its back to you
	else:
		o.rot_y = a + PI # it faces the blow
		P.remove_meta("tk_combo")
	w.fx({"k": "tkd", "s": k, "p": o.pos})


## Per frame after the mobs (world.gd sim): holds both bodies, lands the kill, ends the move, the slow motion.
static func tick(w, dt: float) -> void:
	var P = w.P
	if not P.has_meta("tkd"):
		return
	var M: Dictionary = P.get_meta("tkd")
	var o: Dictionary = M.o
	M.t = float(M.t) + dt
	var k := clampf(float(M.t) / float(M.dur), 0.0, 1.0)
	P.pos = M.at
	P.vel = Vector3.ZERO
	P.hs = 0.0
	P.face = float(M.a)
	P.vis_rot = float(M.a)
	if not M.done and not o.gone:
		# the victim stays in arm's reach in front of you
		var f := _fwd(float(M.a))
		var tgt := Vector3(P.pos.x + f.x * float(M.d), float(o.pos.y), P.pos.z + f.y * float(M.d))
		o.pos = tgt
		for key in ["vx", "vz", "kx", "kz"]:
			if o.has(key):
				o[key] = 0.0
		o.rot_y = float(M.a) if M.k == "sigilo" else float(M.a) + PI
	if M.k == "ejec" and _coop().of(w) == null:
		Engine.time_scale = SLOW_K if k >= SLOW_A and k < SLOW_B else 1.0
	if not M.done and k >= float(M.kill):
		M.done = true
		_kill(w, o, String(M.k))
	if k >= 1.0:
		Engine.time_scale = 1.0
		P.remove_meta("tkd")


static func _kill(w, o: Dictionary, k: String) -> void:
	if o.gone or float(o.hp) <= 0:
		return
	if k == "ejec":
		var Dis = load("res://scripts/sim/dismember.gd")
		var W: Dictionary = load("res://scripts/data/ref_data.gd").wpn(w.P.held_w())
		if not W.is_empty() and Dis.can_sever(o, String(W.get("t", "")), {"big": true}):
			Dis.sever(w, o, HEAD, w.P.pos)
	o.hp = 0
	w.fx({"k": "tkd_kill", "s": k, "p": o.pos + Vector3(0, 1.2, 0)})
	w.fx({"k": "hstop", "by": "P", "s": "big"})
	_combat().kill(w, o)
	w.msg("Asesinato sigiloso" if k == "sigilo" else "¡Ejecución!")


## A blow of the player's swing landed on `n` creatures (combat.gd strike_now): the combo grows.
static func on_hit(w, n: int) -> void:
	if n <= 0:
		return
	var P = w.P
	var c: Dictionary = P.get_meta("tk_combo") if P.has_meta("tk_combo") else {"n": 0, "last": -99.0}
	if float(w.T) - float(c.last) > COMBO_GAP:
		c.n = 0
	c.n = int(c.n) + 1
	c.last = float(w.T)
	P.set_meta("tk_combo", c)
	if int(c.n) == EXEC_N:
		w.fx({"k": "exec_ready", "p": P.pos})


## Being hurt breaks the combo (world.gd sim, every frame; P.hurt_t is set by the damage code).
static func hurt_check(w) -> void:
	var P = w.P
	if P.has_meta("tk_combo") and P.get("hurt_t") != null and float(P.hurt_t) > 0.0:
		P.remove_meta("tk_combo")


## HUD prompt (main.gd _prompt), "" when there is nothing to offer. Cheap: called a few times per second.
static func prompt(w) -> String:
	if w.P.hand == "baculo" or w.P.has_meta("tkd"):
		return ""
	var c: Array = w.get_meta("tk_pr", [-1.0, ""])
	if float(w.T) - float(c[0]) < PROMPT_T and float(w.T) >= float(c[0]):
		return String(c[1])
	var s := _prompt_now(w)
	w.set_meta("tk_pr", [float(w.T), s])
	return s


static func _prompt_now(w) -> String:
	if exec_target(w) != null:
		return "[Clic derecho] ¡Ejecución!"
	if stealth_target(w) != null:
		return "[Clic] Asesinato sigiloso"
	if combo(w) > 0:
		return "Combo %d / %d" % [combo(w), EXEC_N] if combo(w) < EXEC_N else ""
	return ""


## Pose state for the hero (hero_visual.gd state_of): ["sigilo" | "ejec" | "", progress 0..1].
static func pose_state(P) -> Array:
	if P is Object and P.has_meta("mnt"): # getting on or off a mount (pets.gd mount_tick): same pose hook
		var N: Dictionary = P.get_meta("mnt")
		if float(N.get("pk", -1.0)) >= 0.0:
			return ["montar" if bool(N.up) else "desmontar", float(N.pk)]
	if not (P is Object) or not P.has_meta("tkd"):
		return ["", 0.0]
	var M: Dictionary = P.get_meta("tkd")
	return [String(M.k), clampf(float(M.t) / float(M.dur), 0.0, 1.0)]
