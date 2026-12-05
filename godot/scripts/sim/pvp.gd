## Friendly damage ("daño entre amigos", not in the reference): optional co-op setting chosen by the host on
## the start card (coop.gd `friendly_fire`, sent to clients in the welcome `ff` field, default off).
##
## When on, the attacker's game detects its own hits on remote players and asks for the damage:
##   - melee: the same reach/arc/height/dash-path rules as meleeHit against creatures (combat.gd melee_params),
##     each hit frame of a swing counts, like against creatures. Called from coop.send_melee_hit, which
##     combat.gd update_atk calls for every local hit frame (so combat.gd needs no hook).
##   - spells: the caster's own live effects (spells.gd active(w), entries without `_remote`) are tested
##     against remote players every co-op tick with each shape's hit test (scan_spells), once per effect
##     and player (the tornado every .22 s).
## Route: client → host {t:'pvp',to,...}; the host applies it to itself or forwards {t:'pvp',id,...} to the
## target client; the host's own hits go straight to the target. The target runs player_sim.damage_player,
## so armour, god mode, dodge i-frames (dash_t) and anything else damage_player checks apply there.
## Nobody hits himself (targets are remotes only); dead players are skipped by the attacker and ignored by
## damage_player; enemy orbs/arrows are not player attacks and are not involved.
## Admin damage multiplier (P.adm.dm) is not applied, as for remote melee hits on creatures (fxLoc=false).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Protocol := preload("res://scripts/net/protocol.gd")

## Player hit volume as a creature-like target: centre pos.y+CY, radius R (meleeHit uses e.r*.7).
const PLAYER_R := 0.5
const PLAYER_CY := 1.0
## Host sanity check: attacker and target farther apart than this → request dropped (spells reach ~80 m).
const MAX_DIST := 95.0
## Seconds between two "¡X te ha golpeado!" lines from the same attacker.
const MSG_GAP := 1.5


static func _coop(w):
	return w.get_meta("coop") if w.has_meta("coop") else null


## Friendly damage is active: in a room (host or welcomed client) whose setting is on.
static func enabled(w) -> bool:
	var cn = _coop(w)
	return cn != null and cn.role() != "solo" and bool(cn.friendly_fire)


static func center(pos: Vector3) -> Vector3:
	return Vector3(pos.x, pos.y + PLAYER_CY, pos.z)


## Remote players that can be hit: [{id, pos}] (alive only; never the local player).
static func _remote_targets(w) -> Array:
	var cn = _coop(w)
	if cn == null:
		return []
	var a: Array = []
	for q in cn.plist_remotes():
		if q.alive and not q.local:
			a.append({"id": String(q.id), "pos": q.pos})
	return a


# ---------------- melee ----------------
## Remote players inside a melee hit `m` (combat.gd update_atk dict: p, f, w, big, mu, q?) with meleeHit's
## geometry. Returns [{id, pos, d, kx, kz, e}] (d already rounded). `targets` defaults to the live remotes.
static func targets_in_arc(w, m: Dictionary, targets = null) -> Array:
	var Combat = load("res://scripts/sim/combat.gd")
	var W: Dictionary = Ref.wpn(String(m.get("w", "")))
	if W.is_empty():
		W = Ref.wpn("puno")
	var big := bool(m.get("big", false))
	var mp: Dictionary = Combat.melee_params(String(m.get("w", "puno")), float(m.get("mu", 1.0)), big)
	var reach: float = mp.reach
	var arc: float = mp.arc
	var push: float = mp.push
	var f := float(m.get("f", 0.0))
	var o: Vector3 = m.p
	var q = m.get("q")
	var out: Array = []
	for t in (targets if targets != null else _remote_targets(w)):
		var v := center(t.pos)
		var dx := v.x - o.x
		var dz := v.z - o.z
		var d: float = JS.hypot(dx, dz) - PLAYER_R * 0.7
		var in_path := false
		if q is Vector3:
			var ax: float = q.x
			var az: float = q.z
			var sx := o.x - ax
			var sz := o.z - az
			var L2 := sx * sx + sz * sz
			if L2 == 0:
				L2 = 1
			var u := JS.clampf_js(((v.x - ax) * sx + (v.z - az) * sz) / L2, 0, 1)
			in_path = JS.hypot(v.x - ax - sx * u, v.z - az - sz * u) - PLAYER_R * 0.7 < 1.6
		if absf(v.y - (o.y + 1)) > 2.6 + PLAYER_CY:
			continue
		if not in_path:
			if d > reach:
				continue
			if JS.hypot(dx, dz) > 0.6 and absf(JS.wrap_a(atan2(dx, dz) - f)) > arc:
				continue
		var l := JS.hypot(dx, dz)
		if l == 0:
			l = 1
		out.append({"id": t.id, "pos": t.pos, "d": JS.js_round(float(mp.dmg)), "kx": dx / l * push, "kz": dz / l * push,
			"e": String(W.get("el", ""))})
	return out


## Local melee hit frame: sends a damage request for every remote player inside it. Returns the hit count.
static func try_hit_players(w, m: Dictionary) -> int:
	if not enabled(w):
		return 0
	var hits := targets_in_arc(w, m)
	for t in hits:
		hit_remote(w, t.id, t.pos, t.d, t.kx, t.kz, t.e)
	return hits.size()


# ---------------- spells ----------------
static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var L2 := ab.length_squared()
	if L2 < 1e-9:
		return p.distance_to(a)
	var u := clampf((p - a).dot(ab) / L2, 0, 1)
	return p.distance_to(a + ab * u)


## Area hit with hurtArea's falloff: d*(1-.35*clamp(dist/R)) and push along the horizontal direction.
static func _area(w, t: Dictionary, c: Vector3, r: float, dmg: float, push: float, e: String) -> bool:
	var v := center(t.pos)
	var dist := v.distance_to(c)
	var R := r + PLAYER_R * 0.7
	if dist >= R:
		return false
	var dx := v.x - c.x
	var dz := v.z - c.z
	var l := JS.hypot(dx, dz)
	if l == 0:
		l = 1
	hit_remote(w, t.id, t.pos, JS.js_round(dmg * (1 - 0.35 * JS.clampf_js(dist / R, 0, 1))), dx / l * push, dz / l * push, e)
	return true


## Tests the local player's live spell effects against remote players (call after spells.update each
## frame: coop.tick does). Each effect remembers whom it hit in `_pvp` and its previous point in `_pp`.
static func scan_spells(w) -> int:
	if not enabled(w) or not w.has_meta("spells"):
		return 0
	var targets := _remote_targets(w)
	if targets.is_empty():
		return 0
	var n := 0
	for f in w.get_meta("spells"):
		if f.get("_remote", false):
			continue
		if not f.has("_pvp"):
			f._pvp = {}
		var hit: Dictionary = f._pvp
		var lv := float(f.get("lv", 1.0))
		var big := bool(f.get("big", false))
		var e: String = String(f.get("e", ""))
		match String(f.get("k", "")):
			"fuego":
				var hp: Vector3 = f.get("hp", f.get("pos", Vector3.ZERO))
				var prev: Vector3 = f.get("_pp", hp)
				f._pp = hp
				for t in targets:
					if not hit.has(t.id) and _seg_dist(center(t.pos), prev, hp) < PLAYER_R + 0.6 * float(f.get("sc", 1.0)):
						hit[t.id] = true
						# the fireball bursts on creatures/ground only; a player it passes through takes the burst's
						# full damage and push (explode(): 26/55, push 8/14) once
						var fd: Vector3 = f.get("dir", Vector3.ZERO)
						var pk := 14.0 if big else 8.0
						hit_remote(w, t.id, t.pos, JS.js_round((55.0 if big else 26.0) * lv), fd.x * pk, fd.z * pk, e)
						n += 1
			"agua":
				var pos: Vector3 = f.pos
				var d2: Vector3 = f.d2
				var sc := float(f.get("sc", 1.0))
				for t in targets:
					if hit.has(t.id):
						continue
					var v: Vector3 = center(t.pos) - pos
					var fw := v.x * d2.x + v.z * d2.z
					var l := absf(v.x * d2.z - v.z * d2.x)
					if fw > -1.5 and fw < 1.8 * sc and l < 3.6 * sc and v.y < 4 * sc:
						hit[t.id] = true
						var kb := 20.0 if big else 13.0
						hit_remote(w, t.id, t.pos, JS.js_round((42.0 if big else 22.0) * lv), d2.x * kb, d2.z * kb, e)
						n += 1
			"tierra":
				for it in f.get("items", []):
					if not it.get("up", false) or it.get("_pvp", false):
						continue
					it._pvp = true
					var p := Vector3(it.x, w.ground(it.x, it.z) + 1.3, it.z)
					for t in targets:
						if not hit.has(t.id) and _area(w, t, p, 1.9 * float(it.s), (40.0 if big else 24.0) * lv, 3, e):
							hit[t.id] = true
							n += 1
			"aire":
				var pos2: Vector3 = f.pos
				var sc2 := float(f.get("sc", 1.0))
				var tt := float(f.get("t", 0.0))
				for t in targets:
					if tt < float(hit.get(t.id, -1.0)):
						continue
					var v2 := center(t.pos)
					var dx := pos2.x - v2.x
					var dz := pos2.z - v2.z
					var d := JS.hypot(dx, dz)
					if d < 3 * sc2 and v2.y - pos2.y < 5 * sc2:
						hit[t.id] = tt + 0.22
						var dd := d if d else 1.0
						hit_remote(w, t.id, t.pos, JS.js_round((8.0 if big else 5.0) * lv), dx / dd * 4, dz / dd * 4, e)
						n += 1
			"rayo":
				if f.get("done", false) and not f.get("_pvp_done", false):
					f._pvp_done = true
					var s: Vector3 = f.s
					for t in targets:
						if _area(w, t, s + Vector3(0, 1.5, 0), 3.4 if big else 3.6, (30.0 if big else 34.0) * lv, 6, e):
							n += 1
			"hielo":
				if f.get("stuck", 0.0) or hit.size():
					continue
				var pos3: Vector3 = f.pos
				var prev3: Vector3 = f.get("_pp", pos3)
				f._pp = pos3
				for t in targets:
					if _seg_dist(center(t.pos), prev3, pos3) < PLAYER_R + 0.15:
						hit[t.id] = true
						var vel: Vector3 = f.vel
						hit_remote(w, t.id, t.pos, JS.js_round((15.0 if big else 13.0) * lv), vel.x * 0.08, vel.z * 0.08, e)
						n += 1
						break
	return n


# ---------------- routing ----------------
## The local player hit remote player `id`: floater on the target here, then the request to the host
## (client) or the 'pvp' message straight to the target client (host).
static func hit_remote(w, id: String, pos: Vector3, d: float, kx: float, kz: float, e: String = "") -> void:
	var cn = _coop(w)
	if cn == null or d <= 0:
		return
	w.fx({"k": "floater", "p": center(pos), "n": d, "e": e})
	if cn.role() == "host":
		cn.send_to(id, Protocol.pvp(d, kx, kz, "", "host", e))
	elif cn.role() == "client":
		cn.send(Protocol.pvp(d, kx, kz, id, "", e))


## onMsg 'pvp'. Host: from a client → applies to itself (to=="host") or forwards to the target client.
## Client: from the host → applies to the local player (attacker = m.id).
static func on_msg(w, m: Dictionary, from: String) -> void:
	var cn = _coop(w)
	if cn == null or not enabled(w):
		return
	var p := Protocol.decode_pvp(m)
	if p.is_empty():
		return
	if cn.role() == "host":
		var to: String = p.to
		var ra = cn.remotes.get(from)
		if ra == null or (int(ra.flags) & Protocol.F_DEAD) or to == "" or to == from:
			return
		var tpos: Vector3
		if to == "host":
			tpos = w.P.pos
		elif cn.remotes.has(to):
			tpos = cn.remotes[to].pos
		else:
			return
		if (ra.pos as Vector3).distance_to(tpos) > MAX_DIST:
			return
		if to == "host":
			apply_hit(w, from, p.d, p.kx, p.kz, p.e)
		else:
			cn.send_to(to, Protocol.pvp(p.d, p.kx, p.kz, "", from, p.e))
	elif from == "host" and p.id != "":
		apply_hit(w, p.id, p.d, p.kx, p.kz, p.e)


## The local player is hit by player `attacker`: damage_player (armour, god mode, i-frames...), and when it
## took damage, the floater and "¡X te ha golpeado!". Returns the hp lost.
static func apply_hit(w, attacker: String, d: float, kx: float, kz: float, e: String = "") -> float:
	var P = w.P
	if P.dead > 0:
		return 0.0
	var hp0: float = P.hp
	load("res://scripts/sim/player_sim.gd").damage_player(w, d, kx, kz)
	var lost: float = hp0 - float(P.hp)
	if lost <= 0:
		return 0.0
	w.fx({"k": "floater", "p": center(P.pos), "n": JS.js_round(lost), "e": e})
	var cn = _coop(w)
	var r = cn.remotes.get(attacker) if cn != null else null
	var nm: String = String(r.name) if r != null else "Un aliado"
	var last: Dictionary = w.get_meta("pvp_msg_t") if w.has_meta("pvp_msg_t") else {}
	var now := float(w.T)
	if not last.has(attacker) or now - float(last[attacker]) >= MSG_GAP or now < float(last[attacker]):
		last[attacker] = now
		w.set_meta("pvp_msg_t", last)
		w.msg("¡%s te ha golpeado!" % nm)
	return lost
