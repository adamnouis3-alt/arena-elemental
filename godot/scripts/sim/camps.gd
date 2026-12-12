## Goblin camps, alarm, reinforcements, gate, spike traps, tunnels and goblin arrows
## (mundo.html ~1061-1066 gobShoot/shootArrow, ~1147-1175 campN/raiseAlarm/populateCamp/depopCamp/
## updateCamps/campVis/useTunnel). Camp dictionaries are built by scripts/world/worldgen.gd _build_camp
## (keys: i, lvl, n, R, ga, alarm, seen, pop, cd, rt, king_out, gate, found, towers, gcols, cleared,
## gy, gate_pos, hall, fire, x, z, h). This file adds the runtime keys `spot` (detection level set by
## gobAI this frame), `gate_hold` (capture.gd, while a captive is dragged home), `lead_dead` (the
## leader was killed while the camp still had fighters: cautious morale, half the reinforcements) and `gbrk`
## (siege.gd broke or forced the gate, so it stays open) and keeps `gate`
## (0 open .. 1 shut) and `alarm` (0..100) for the scene to draw. A same-faction carrier inside the
## ring also holds the gate open, so a co-op client that only has the replicated carry flag matches.
## Visual parts of campVis (door mesh, torch colour/scale, fire particles, `found` from the camera) are
## not simulated here; trap spikes expose `t` (> 0 = spikes up) for the scene.
## Co-op is out of scope: auth()/host() are treated as true and bfx(...) is local only.
## Civilisations (WIP site/mundo_razas_wip.html ~1290-1316): settlements of the four races are camps with
## `c.civ` (scripts/world/civs_gen.gd); every goblin kind below goes through CIV[c.civ||'gob'].k[role]
## (Ref.civ), and the alarm / cleared / tunnel messages use the race's article and leader.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

## The reference runs the gate/trap part (campVis) every frame even with /ai off, while updateCamps
## is skipped by `if(!P.adm.noai)`. world.gd currently only calls update_camps (and only with AI on),
## so update_camps also runs camp_vis + update_arrows. If world.gd starts calling camp_vis(w, dt)
## and update_arrows(w, dt) on its own, set this to false.
const RUN_VIS_IN_UPDATE := false

## roles (CIV[race].k[role] gives the kind: gob_gue, orco_gue, …)
const REINF := ["gue", "exp", "arq", "esc"]
const COMP_SMALL := ["gue", "gue", "gue", "esc", "esc", "cha", "exp", "exp", "arq"]
const COMP_BIG := ["gue", "gue", "gue", "gue", "esc", "esc", "esc", "cha", "cha", "exp", "exp", "exp", "arq", "arq"]


## CIV[c.civ||'gob'].k[role]
## A camp taken by another race (race_wars.gd c.own) is garrisoned by the owner's kinds.
static func kind_for(c: Dictionary, role: String) -> String:
	if c.has("own"):
		return load("res://scripts/sim/race_wars.gd").kind_for(String(c.own), role)
	return String(Ref.civ(String(c.get("civ", ""))).k[role])


static var _c_mobs = null


static func _mobs():
	if _c_mobs == null:
		_c_mobs = load("res://scripts/sim/mobs.gd")
	return _c_mobs


static var _c_combat = null


static func _combat():
	if _c_combat == null:
		_c_combat = load("res://scripts/sim/combat.gd")
	return _c_combat


static var _c_psim = null


static func _psim():
	if _c_psim == null:
		_c_psim = load("res://scripts/sim/player_sim.gd")
	return _c_psim


## bfx({k:'msg',x,z,n,sh}) → bossFx: shown only when the local player is within 90 m of (x,z).
static func bmsg(w, x: float, z: float, n: String, sh: float = 0.0) -> void:
	if JS.hypot(w.P.pos.x - x, w.P.pos.z - z) < 90:
		w.msg(n)
		if sh:
			w.fx({"k": "shake", "a": sh})
	var cn = load("res://scripts/net/coop.gd").of(w)
	if cn:
		cn.send_bfx({"k": "msg", "x": x, "z": z, "n": n, "sh": sh})


## r3 component: +v.toFixed(2)
static func r2(v: float) -> float:
	return JS.js_round(v * 100.0) / 100.0


static func r3(v: Vector3) -> Vector3:
	return Vector3(r2(v.x), r2(v.y), r2(v.z))


## const campN=c=>ents.reduce((n,o)=>n+(o.camp===c.i&&!o.gone?1:0),0)
static func camp_n(w, c: Dictionary) -> int:
	var n := 0
	for o in w.ents:
		if o.get("camp") != null and int(o.camp) == int(c.i) and not o.gone:
			n += 1
	return n


## function raiseAlarm(c,amt)
static func raise_alarm(w, c, amt: float) -> void:
	if c == null or not c.pop:
		return
	var was: float = c.alarm
	c.alarm = minf(100, was + amt)
	c.seen = 0.0
	var civ: String = String(c.get("civ", ""))
	var art: String = String(c.get("art", "")) if c.get("art") else "el"
	if was < 1 and c.alarm >= 1:
		bmsg(w, c.x, c.z, "¡Te han descubierto! Suena la alarma en %s %s" % [art, String(c.n).to_lower()], 0.3)
	if was < 40 and c.alarm >= 40:
		bmsg(w, c.x, c.z, ("¡Cierran las puertas de %s %s!" % [art, String(c.n).to_lower()]) if civ != "" else "¡Cierran las puertas del campamento!")
	if was < 100 and c.alarm >= 100 and not c.king_out:
		c.king_out = true
		var R := Ref.civ(civ)
		bmsg(w, c.x, c.z, "¡%s%s sale a combatir!" % [R.the, String(R.lead).to_lower()], 0.6)


## mk inside populateCamp: {lvl:opt.lvl||L(),rar:opt.rar} — L() draws rnd before mkMob does.
static func _camp_mk(w, c: Dictionary, kind: String, x: float, z: float, lvl: int = 0, rar = null, perch = null) -> Dictionary:
	var L := lvl
	if not L:
		L = maxi(1, int(c.lvl) + int(w.r() * 7) - 3)
	var o: Dictionary = _mobs().mk_mob(w, kind, x, z, null, {"lvl": L, "rar": rar})
	o.camp = c.i
	o.home = {"x": x, "z": z}
	if perch != null:
		o.perch = perch
	return o


## function populateCamp(c)
static func populate_camp(w, c: Dictionary) -> void:
	c.pop = true
	c.alarm = 0.0
	c.king_out = false
	c.lead_dead = false
	c.cleared = false
	for p in c.towers:
		_camp_mk(w, c, kind_for(c, "arq"), p.x, p.z, 0, null, p)
	var comp: Array = COMP_BIG if c.lvl > 15 else COMP_SMALL
	# While this camp's own band is away, leave a garrison (siege.gd). No war map yet: the roster is unchanged.
	if w.has_meta("rw"):
		comp = load("res://scripts/sim/siege.gd").home_comp(w, c, comp)
	for role in comp:
		var k := kind_for(c, role)
		var x: float = c.x
		var z: float = c.z
		for t in 25:
			var a: float = w.r() * 6.283
			var r: float = 4 + w.r() * (float(c.R) - 7)
			x = c.x + sin(a) * r
			z = c.z + cos(a) * r
			if not w.cols.blocked(x, z, 0.9):
				break
		_camp_mk(w, c, k, x, z)
	var kg := _camp_mk(w, c, kind_for(c, "rey"), c.hall.x, c.hall.z, int(c.lvl) + 12, 6)
	kg.king = true


## The camp's leader just died and fighters are still standing. Morale breaks (npc_ai.gd treats them as
## cautious), the war-map garrison drops, and reinforcements shrink until the camp is repopulated.
static func on_leader_down(w, o: Dictionary) -> void:
	if o.get("camp") == null:
		return
	var rey := bool(o.get("king", false))
	if not rey:
		rey = load("res://scripts/sim/npc_ai.gd").role(String(o.kind)) == "rey"
	if not rey:
		return
	var i := int(o.camp)
	if i < 0 or i >= w.camps.size():
		return
	var c: Dictionary = w.camps[i]
	if bool(c.get("lead_dead", false)) or not bool(c.get("pop", false)):
		return
	var id := String(o.get("id", ""))
	var others := 0
	for e in w.ents:
		if e.gone or e.dead or String(e.get("id", "")) == id:
			continue
		if e.get("camp") != null and int(e.camp) == i:
			others += 1
	if others <= 0:
		return
	c.lead_dead = true
	var art: String = String(c.get("art", "")) if String(c.get("art", "")) != "" else "el"
	var nm := "%s %s" % [art, String(c.n).to_lower()]
	bmsg(w, float(c.x), float(c.z), "¡Ha caído el líder de %s! La moral se hunde y acudirán menos guerreros." % nm)
	for e in w.ents:
		if e.gone or e.dead or String(e.get("id", "")) == id:
			continue
		if e.get("camp") != null and int(e.camp) == i:
			e.stance = "cau"
			e.press = false
	var s = load("res://scripts/sim/race_wars.gd").st(w)
	if i < (s.gs as Array).size():
		s.gs[i] = maxf(0.25, float(s.gs[i]) - 0.35)


## function depopCamp(c)
static func depop_camp(w, c: Dictionary) -> void:
	for o in w.ents.duplicate():
		if o.get("camp") != null and int(o.camp) == int(c.i):
			_mobs().remove_ent(w, o)
	c.pop = false
	c.alarm = 0.0
	c.king_out = false
	c.lead_dead = false


## function updateCamps(dt) (+ campVis sim part and goblin arrows, see RUN_VIS_IN_UPDATE)
static func update_camps(w, dt: float) -> void:
	var ps: Array = w.plist()
	for c in w.camps:
		var near := INF
		for q in ps:
			near = minf(near, JS.hypot(q.pos.x - c.x, q.pos.z - c.z))
		c.cd = maxf(0, c.cd - dt)
		if not c.pop:
			if near < 130 and c.cd <= 0:
				populate_camp(w, c)
			continue
		if near > 175:
			depop_camp(w, c)
			continue
		var n := camp_n(w, c)
		if n == 0:
			if not c.cleared:
				c.cleared = true
				bmsg(w, c.x, c.z, "¡%s %s!" % [c.n, "arrasada" if c.get("art") == "la" else "arrasado"], 0.4)
				_combat().award_xp(w, 150 + int(c.lvl) * 25, Vector3(c.x, c.h, c.z), "campamento")
			c.pop = false
			c.cd = 240.0
			c.alarm = 0.0
			c.lead_dead = false
			continue
		var spot: float = c.get("spot", 0.0)
		if spot:
			raise_alarm(w, c, dt * 8 * spot)
			c.spot = 0.0
		c.seen += dt
		if c.seen > 3:
			c.alarm = maxf(0, c.alarm - dt * (2.5 if c.alarm >= 100 else 6.0))
		if c.alarm <= 0 and c.king_out:
			c.king_out = false
		# Leader dead: the garrison is scared and thin. Alive leader keeps 2 every 9 s, cap 16 / 22.
		var cap_n := 22 if int(c.lvl) > 15 else 16
		var wave := 2
		var every := 9.0
		if bool(c.get("lead_dead", false)):
			cap_n = 11 if int(c.lvl) > 15 else 8
			wave = 1
			every = 18.0
		if c.alarm >= 60:
			c.rt -= dt
			if c.rt <= 0 and n < cap_n:
				c.rt = every
				for i in wave:
					var k := kind_for(c, REINF[int(w.r() * 4)])
					var x: float = c.hall.x + (w.r() - 0.5) * 3
					var z: float = c.hall.z + (w.r() - 0.5) * 3
					var L := maxi(1, int(c.lvl) + int(w.r() * 5) - 2)
					var o: Dictionary = _mobs().mk_mob(w, k, x, z, null, {"lvl": L})
					o.camp = c.i
					o.home = {"x": o.pos.x, "z": o.pos.z}
					o.angry = 20.0
	if RUN_VIS_IN_UPDATE:
		camp_vis(w, dt)
		update_arrows(w, dt)


## campVis(dt,t) — simulation part only: gate value + gate colliders, spike traps.
static func camp_vis(w, dt: float) -> void:
	for c in w.camps:
		# a sally (npc_brains.gd) holds the gate open too
		var hold: bool = bool(c.get("gate_hold", false)) or _faction_carrying(w, c) or float(c.get("sally_t", -1e9)) > float(w.T)
		if c.has("gate_hold"):
			c.erase("gate_hold")
		# A drag, or a gate siege.gd already broke, must not wait on the shut lerp.
		if hold or bool(c.get("gbrk", false)):
			c.gate = 0.0
		else:
			var shut := 1.0 if float(c.alarm) >= 40.0 else 0.0
			c.gate += (shut - c.gate) * minf(1, dt * (2.2 if shut else 0.8))
		for o in c.gcols:
			o.off = c.gate < 0.6
	var P = w.P
	for tp in w.traps:
		tp.cd = maxf(0, tp.cd - dt)
		tp.t = maxf(0, tp.t - dt)
		if tp.cd <= 0 and P.dead <= 0 and not P.fly and JS.hypot(P.pos.x - tp.x, P.pos.z - tp.z) < 0.95 and P.pos.y - tp.y < 0.6:
			tp.cd = 3.0
			tp.t = 1.2
			_psim().damage_player(w, 12 + float(tp.lvl) * 0.9, 0, 0)
			P.vel.x *= 0.2
			P.vel.z *= 0.2
			w.msg("¡Trampa de pinchos!")
			w.fx({"k": "burst", "p": Vector3(tp.x, tp.y + 0.4, tp.z), "c": "#c8302a"})


## True when a mob of this camp's faction is dragging someone within the ring (host `carry`, or the
## replicated AF_CARRY bit on a co-op client). Their gate stays passable until the drag ends.
static func _faction_carrying(w, c: Dictionary) -> bool:
	var fac := String(c.get("civ", ""))
	if fac == "":
		fac = "gob"
	var Npc = load("res://scripts/sim/npc_ai.gd")
	var reach: float = float(c.get("R", 20.0)) + 12.0
	for e in w.ents:
		if e.gone or e.dead:
			continue
		var carrying: bool = e.get("carry") != null or (int(e.get("af", 0)) & int(Npc.AF_CARRY)) != 0
		if not carrying:
			continue
		if Npc.faction(String(e.kind)) != fac:
			continue
		if JS.hypot(float(e.pos.x) - float(c.x), float(e.pos.z) - float(c.z)) <= reach:
			return true
	return false


## Tunnel exit the player can use (findTarget: `hypot(tn.ex-P.x, tn.ez-P.z) < 2.6`), or null.
## In the reference this check comes after tame/npc/forja/arcana and before chests.
static func find_tunnel(w):
	for tn in w.tunnels:
		if JS.hypot(tn.ex - w.P.pos.x, tn.ez - w.P.pos.z) < 2.6:
			return tn
	return null


## function useTunnel(tn)
static func use_tunnel(w, tn: Dictionary) -> void:
	var i: int = w.tunnels.find(tn)
	if w.tunnels.is_empty():
		return
	var nx: Dictionary = w.tunnels[(i + 1) % w.tunnels.size()]
	if nx == tn:
		return
	var P = w.P
	if P.mount != null:
		load("res://scripts/sim/pets.gd").dismount(w)
	P.pos = Vector3(nx.ex, w.ground_at(nx.ex, nx.ez, nx.y + 2) + 0.05, nx.ez)
	P.vel = Vector3.ZERO
	P.fly = false
	P.yaw = atan2(nx.ex - nx.x, nx.ez - nx.z) + PI
	w.fx({"k": "burst", "p": P.pos + Vector3(0, 1, 0), "c": "#6a5a48"})
	w.msg("Sales por el %s: tus perseguidores te pierden el rastro" % String(nx.n).to_lower())
	for c in w.camps:
		c.alarm = minf(c.alarm, 5)
		for o in w.ents:
			if o.get("camp") != null and int(o.camp) == int(c.i):
				o.angry = 0.0
				o.lk = null


# ---------------- goblin projectiles (gobShoot / shootArrow) ----------------
## Arrows have gravity, a .9 m hit radius, stop on colliders and only hit players (plist), so they do
## not fit combat.gd's orbs; they live in `w.arrows` if world.gd declares it, else in a meta list.
static func arrows(w) -> Array:
	if "arrows" in w:
		return w.arrows
	if not w.has_meta("gob_arrows"):
		w.set_meta("gob_arrows", [])
	return w.get_meta("gob_arrows")


## function gobShoot(o,tgt,kind): 'arw' → arrow, anything else → orb of colour MOB[kind].oc||'#ff7a2a' (combat.gd orbs)
static func gob_shoot(w, o: Dictionary, tgt: Dictionary, kind: String) -> void:
	var gp: Vector3 = o.pos
	var sc: float = o.get("sc", 1.0)
	if not sc:
		sc = 1.0
	var from := Vector3(gp.x, gp.y + 1.25 * sc, gp.z)
	var d := JS.hypot(tgt.pos.x - gp.x, tgt.pos.z - gp.z)
	var dm := JS.js_round(o.dm)
	if kind == "arw":
		var tt := d / 30.0
		var v: Vector3 = (Vector3(tgt.pos.x, tgt.pos.y + 1, tgt.pos.z) - from) / maxf(tt, 0.05)
		v.y += 3 * tt
		arrows(w).append({"pos": r3(from), "vel": r3(v), "dmg": dm, "t": 0.0})
	else:
		var v2: Vector3 = (Vector3(tgt.pos.x, tgt.pos.y + 1.1, tgt.pos.z) - from).normalized() * 16
		_combat().shoot_orb(w, r3(from), r3(v2), String(Ref.mob(o.kind).get("oc", "#ff7a2a")), dm)


## shootArrow fx update
static func update_arrows(w, dt: float) -> void:
	var list := arrows(w)
	for ar in list.duplicate():
		ar.t += dt
		ar.vel.y -= 6 * dt
		ar.pos += ar.vel * dt
		var hit := false
		for q in w.plist():
			if not q.alive:
				continue
			if Vector3(q.pos.x, q.pos.y + 1.1, q.pos.z).distance_to(ar.pos) < 0.9:
				if load("res://scripts/net/coop.gd").auth(w):
					_combat().hit_player_ranged(w, q, ar.dmg, ar.vel.x / 30, ar.vel.z / 30)
				w.fx({"k": "burst", "p": ar.pos, "c": "#c8a878"})
				hit = true
				break
		var g := Terrain.ground(ar.pos.x, ar.pos.z)
		if hit or not (ar.pos.y > g and not (w.cols.blocked(ar.pos.x, ar.pos.z, 0.05) and ar.pos.y < g + 3.3) and ar.t < 3):
			list.erase(ar)
