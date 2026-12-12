## Sieges between races (not in the reference; user request: "when a race attacks another, they look dumb. Make
## it able to breach walls, form ranks and formations with shields, spears, archers etc. Build ramps to assault.
## When they go out from their base, they dont go all, some stay to defend, included the king").
## A layer over race_wars.gd raids: race_wars.gd still decides who raids whom, settles far raids abstractly
## (resolve(), one world-RNG draw) and flips owners; this file runs the war band and the defence as a real
## siege when a player is near (the band is physical, i.e. within ~115-150 m of a player).
##
## ARMY AND GARRISON. A race that sends a band splits its forces: the home camp keeps a garrison (home_comp():
## the leader always, every shaman, half the archers, two shield-bearers, two swordsmen, a scout; never under
## GARRISON_MIN of the full roster) and defends at home_factor() strength in the abstract fight. The band that
## marches (army_comp()) is built from the race's own kinds (Ref.civ(race).k): shield-bearers (esc), spearmen
## and swordsmen (gue), archers (arq), javelin skirmishers (exp), siege engineers (exp) for the ram / the ramp,
## a battle mage (cha) for the magic races, and a captain with the war horn. Physical bands are
## clamp(2·n, 10, MAX_SIDE) men (n = race_wars raid size); each counts n / men in the abstract (r.wk).
## SIEGE FLOW (op.ph): march (column, two abreast, formations.gd column()) → deploy (formation DEPLOY_D m out
## from the gate, facing it: shields front, spears behind, swords, archers ARC_BACK m back, skirmishers on the
## flanks) → advance (in step to STAND m from the wall; archers loose volleys in arcs) → siege (archer
## exchange; the ram is pushed to the gate by its crew and swings; engineers raise the ramp under shield cover;
## axes on wooden palisades; explosive pots / spells; a scout may force the gate) → storm (a breach, a broken or
## forced gate or a finished ramp: shields lead to the entry, then everyone fights through it; the archers keep
## shooting) → conquest (race_wars.gd conquer(): the band becomes the garrison) or rout ("¡Retirada!": the band
## flees and the raid fails; or the defenders break and run).
## DEFENCE (camp populated): archers and javelins behind the wall facing the attack, tower archers loose too,
## shield-bearers and swordsmen form a shield line inside the gate (moved to the breach when there is one),
## the leader and the shamans hold the hall. Defenders shoot the ram crew, the ramp builders, axe-men and the
## gate-forcer first. Melee starts when an enemy comes within reach of the line.
## WALLS (persistent, saved): every camp ring has NSEG segments (segment 0 holds the gate) with hp by material
## (MAT, the builder race) and a gate. Damage stages: intact > 66 %, damaged, crumbling < 33 %, breached at 0:
## the wall colliders of the segment go `off` (walkable gap) and the nav grids around the camp are rebuilt
## (nav_grid.gd). A broken / forced gate stays open (camps.gd camp_vis reads c.gbrk). After the fighting the
## owner repairs (REPAIR_DELAY, then REPAIR_RATE of the max per second; a gap closes again at half hp; assault
## ramps are torn down after RAMP_CLEAR s).
## RAMPS: an earthen ramp with a timber frame raised against a wall segment by engineers (builders.gd style:
## work over time, RAMP_WORK man-seconds). When done it is a walkable landmark surface (collision.gd surfs,
## "lm": "ramp", so ledges / nav grids treat it like a terrace), climbing outside, a plateau over the wall,
## down inside; the wall colliders under it go off. Anyone can use it, players too.
## PLAYERS: recruits and players who fight one side are its allies (race_wars.gd ally rules); a player's melee
## damages the ram and the ramps (player_melee(): combat.gd melee_hit hook): break the ram, knock the ramp down.
## PERFORMANCE: ≤ MAX_SIDE men a side; formations are slot targets recomputed once per tick per band (no per-unit
## pathfinding except in the storm, where tactics.gd / nav_grid.gd budget it); projectiles are a short list.
## CO-OP: host-authoritative. snapshot() {t:'sg'}: damaged walls / gates, ramps, the ram, new projectiles
## (visual only on clients), ≤ 4 Hz on change and every 2 s while anything is damaged.
## STATE: w meta "sg" (walls, ramps, ops, flights); collider caches in w meta "sg_cc" (runtime only).
## Randomness: no w.rnd draws except through Mobs.mk_mob (spawns); every choice hashes ids (npc_ai.gd hrand).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Fm := preload("res://scripts/sim/formations.gd")

const NSEG := 12
const MAX_SIDE := 24
const GARRISON_MIN := 0.35
const DEPLOY_D := 36.0 # formation centre this far out from the wall when it deploys
const STAND := 15.0 # siege line, metres out from the wall
const MARCH_SPD := 1.9
const ADV_SPD := 1.25
const DEPLOY_T := 14.0
const SIEGE_MAX := 200.0
const VOLLEY_T := 4.2
const DVOLLEY_T := 3.4
const RANGE := 48.0
const JAV_RANGE := 24.0
const POT_T := 6.0
const MAG_T := 5.0
const G := 9.8
const RAM_SPD := 1.3
const RAM_CYCLE := 2.4
const RAM_DMG := 70.0
const RAM_HP := 420.0
const RAM_LEN := 4.6
const RAMP_WORK := 66.0
const RAMP_HP := 260.0
const RAMP_DONE_HP := 600.0
const RAMP_W := 3.2
const AXE_T := 1.3
const SNEAK_T := 7.0
const SNEAK_AFTER := 25.0
const REPAIR_DELAY := 30.0
const REPAIR_RATE := 0.006
const RAMP_CLEAR := 90.0
const POKE_R := 3.7
const BASH_R := 2.1
const RELEASE_R := 5.0
const MAX_FAIL := 3
## builder race → [material, segment hp, gate hp, wall height (m)]
const MAT := {"gob": ["wood", 260.0, 420.0, 3.6], "orco": ["wood", 380.0, 520.0, 4.4], "elfo": ["stone", 620.0, 600.0, 2.7],
	"delfo": ["stone", 560.0, 600.0, 4.2], "enano": ["stone", 820.0, 900.0, 4.0]}
## how each race takes walls
const PLAN := {
	"gob": {"ram": true, "ramp": false, "axes": true, "pots": true, "magic": false, "sneak": true},
	"orco": {"ram": true, "ramp": true, "axes": true, "pots": false, "magic": false, "sneak": false},
	"elfo": {"ram": false, "ramp": true, "axes": false, "pots": false, "magic": true, "sneak": true},
	"delfo": {"ram": false, "ramp": true, "axes": false, "pots": false, "magic": true, "sneak": true},
	"enano": {"ram": true, "ramp": true, "axes": false, "pots": true, "magic": false, "sneak": false},
	"colina": {"ram": true, "ramp": true, "axes": true, "pots": false, "magic": false, "sneak": false},
}
## sgr role → race role (Ref.civ(race).k)
const KIND_ROLE := {"cap": "gue", "shd": "esc", "spr": "gue", "swd": "gue", "arc": "arq", "jav": "exp", "eng": "exp", "mag": "cha"}
const MSG_DEPLOY := "¡Formad! ¡Escudos al frente!"
const MSG_VOLLEY := "¡Arqueros! ¡Soltad!"
const MSG_STORM := "¡Al asalto! ¡Por la brecha!"
const MSG_RETREAT := "¡Retirada!"
const MSG_WALLS := "¡A las murallas!"


static var _c_rw = null


static func _rw():
	if _c_rw == null:
		_c_rw = load("res://scripts/sim/race_wars.gd")
	return _c_rw


static var _c_mobs = null


static func _mobs():
	if _c_mobs == null:
		_c_mobs = load("res://scripts/sim/mobs.gd")
	return _c_mobs


static var _c_npc = null


static func _npc():
	if _c_npc == null:
		_c_npc = load("res://scripts/sim/npc_ai.gd")
	return _c_npc


static var _c_da = null


static func _da():
	if _c_da == null:
		_c_da = load("res://scripts/sim/duel_ai.gd")
	return _c_da


static var _c_nav = null


static func _nav():
	if _c_nav == null:
		_c_nav = load("res://scripts/sim/nav_grid.gd")
	return _c_nav


# ======================================================================= state
static func st(w) -> Dictionary:
	if not w.has_meta("sg"):
		w.set_meta("sg", {"walls": {}, "ramps": [], "ops": {}, "fly": [], "nv": [], "rev": 0, "nid": 0, "fail": 0,
			"busy": false, "off": false, "calm": {}})
	return w.get_meta("sg")


static func _bump(S: Dictionary) -> void:
	S.rev = int(S.rev) + 1


static func _h(id: String, salt: int) -> float:
	return _npc().hrand({"id": id}, salt)


static func _pace(w) -> float:
	var p := float(w.mob_pace) if "mob_pace" in w else 1.0
	return p if p > 0.05 else 1.0


static func _alive(o) -> bool:
	return o != null and not o.gone and not o.dead and String(o.get("cap", "")) == ""


static func builder(c: Dictionary) -> String:
	var b := String(c.get("civ", ""))
	return b if b != "" else "gob"


static func mat(c: Dictionary) -> Array:
	return MAT.get(builder(c), MAT.gob)


static func plan(race: String) -> Dictionary:
	return PLAN.get(race, PLAN.gob)


static func center(c: Dictionary) -> Vector2:
	return Vector2(float(c.x), float(c.z))


## Unit vector out of the camp through its gate.
static func gate_dir(c: Dictionary) -> Vector2:
	var ga := float(c.get("ga", 0.0))
	return Vector2(sin(ga), cos(ga))


static func gate_point(c: Dictionary) -> Vector2:
	var gp = c.get("gate_pos")
	if gp is Dictionary:
		return Vector2(float(gp.x), float(gp.z))
	return center(c) + gate_dir(c) * float(c.get("R", 20.0))


static func seg_angle(c: Dictionary, k: int) -> float:
	return float(c.get("ga", 0.0)) + float(k) * TAU / NSEG


static func seg_of(c: Dictionary, a: float) -> int:
	var d := wrapf(a - float(c.get("ga", 0.0)), 0.0, TAU)
	return int(roundf(d / (TAU / NSEG))) % NSEG


static func seg_point(c: Dictionary, k: int, off: float = 0.0) -> Vector2:
	var a := seg_angle(c, k)
	return center(c) + Vector2(sin(a), cos(a)) * (float(c.get("R", 20.0)) + off)


# ======================================================================= walls and gates
## The damage record of camp i (created at full health).
static func wall(w, i: int) -> Dictionary:
	var S := st(w)
	var key := str(i)
	if not S.walls.has(key):
		var c: Dictionary = w.camps[i]
		var m := mat(c)
		var s: Array = []
		for k in NSEG:
			s.append(float(m[1]))
		S.walls[key] = {"s": s, "g": float(m[2]), "open": false, "q": -1e9, "br": []}
	return S.walls[key]


static func seg_hp(w, i: int, k: int) -> float:
	var rec = st(w).walls.get(str(i))
	if rec == null:
		return float(mat(w.camps[i])[1])
	return float(rec.s[k])


static func gate_hp(w, i: int) -> float:
	var rec = st(w).walls.get(str(i))
	if rec == null:
		return float(mat(w.camps[i])[2])
	return float(rec.g)


## 0 intact, 1 damaged, 2 crumbling, 3 breached.
static func stage(hp: float, mx: float) -> int:
	if hp <= 0.0:
		return 3
	if hp < mx * 0.33:
		return 2
	if hp < mx * 0.66:
		return 1
	return 0


static func breached(w, i: int, k: int) -> bool:
	var rec = st(w).walls.get(str(i))
	return rec != null and (rec.br as Array).has(k)


static func gate_broken(w, i: int) -> bool:
	var c: Dictionary = w.camps[i]
	return bool(c.get("gbrk", false))


## Wall colliders of camp i by segment (cached per world; never saved).
static func wall_cols(w, i: int) -> Array:
	if not w.has_meta("sg_cc"):
		w.set_meta("sg_cc", {})
	var cc: Dictionary = w.get_meta("sg_cc")
	if cc.has(i):
		return cc[i]
	var c: Dictionary = w.camps[i]
	var R := float(c.get("R", 20.0))
	var cx := float(c.x)
	var cz := float(c.z)
	var out: Array = []
	for k in NSEG:
		out.append([])
	if w.cols != null:
		var gates: Array = c.get("gcols", [])
		for gi in range(int(floorf((cx - R - 3.0) / 8.0)), int(floorf((cx + R + 3.0) / 8.0)) + 1):
			for gj in range(int(floorf((cz - R - 3.0) / 8.0)), int(floorf((cz + R + 3.0) / 8.0)) + 1):
				for o in w.cols.grid.get(str(gi) + "," + str(gj), []):
					if bool(o.get("nb", false)) or float(o.r) > 1.35:
						continue
					var d := JS.hypot(float(o.x) - cx, float(o.z) - cz)
					if absf(d - R) > 0.4:
						continue
					var gate := false
					for g in gates:
						if is_same(g, o):
							gate = true
							break
					if gate:
						continue
					out[seg_of(c, atan2(float(o.x) - cx, float(o.z) - cz))].append(o)
	cc[i] = out
	return out


## Structure damage on segment k of camp i (any source). Returns true when it broke through now.
static func damage_seg(w, i: int, k: int, dmg: float) -> bool:
	if not Coop.auth(w) or i < 0 or i >= w.camps.size():
		return false
	var rec := wall(w, i)
	k = posmod(k, NSEG)
	if (rec.br as Array).has(k):
		return false
	var mx := float(mat(w.camps[i])[1])
	var st0 := stage(float(rec.s[k]), mx)
	rec.s[k] = maxf(0.0, float(rec.s[k]) - dmg)
	rec.q = w.T
	var S := st(w)
	if stage(float(rec.s[k]), mx) != st0:
		_bump(S)
	if float(rec.s[k]) <= 0.0:
		breach(w, i, k)
		return true
	return false


## Segment k of camp i falls: its colliders go off (a walkable gap), nav grids around the camp are rebuilt.
static func breach(w, i: int, k: int) -> void:
	var rec := wall(w, i)
	if not (rec.br as Array).has(k):
		rec.br.append(k)
	rec.s[k] = 0.0
	_apply_cols(w, i)
	var c: Dictionary = w.camps[i]
	var p := seg_point(c, k)
	w.fx({"k": "burst", "p": Vector3(p.x, Terrain.ground(p.x, p.y) + 1.2, p.y), "c": "#9a938a"})
	w.fx({"k": "die", "p": Vector3(p.x, Terrain.ground(p.x, p.y) + 1.0, p.y), "c": "#8a7a5a"})
	load("res://scripts/audio/sfx.gd").play(w, "rock_fall", Vector3(p.x, Terrain.ground(p.x, p.y) + 1.0, p.y), {})
	if _rw().near_player(w, p.x, p.y, 120.0):
		w.fx({"k": "shake", "a": 0.4})
		w.msg("¡Brecha en la muralla de %s!" % _rw().camp_name(w, i))
	_bump(st(w))


static func damage_gate(w, i: int, dmg: float) -> bool:
	if not Coop.auth(w) or i < 0 or i >= w.camps.size():
		return false
	var c: Dictionary = w.camps[i]
	if bool(c.get("gbrk", false)) and float(gate_hp(w, i)) <= 0.0:
		return false
	var rec := wall(w, i)
	var mx := float(mat(c)[2])
	var st0 := stage(float(rec.g), mx)
	rec.g = maxf(0.0, float(rec.g) - dmg)
	rec.q = w.T
	if stage(float(rec.g), mx) != st0:
		_bump(st(w))
	if float(rec.g) <= 0.0:
		break_gate(w, i, false)
		return true
	return false


## The gate gives way (rammed) or is forced open from within (`forced`): it stays open until repaired.
static func break_gate(w, i: int, forced: bool) -> void:
	var c: Dictionary = w.camps[i]
	var rec := wall(w, i)
	if not forced:
		rec.g = 0.0
	rec.open = forced
	c.gbrk = true
	c.gate = 0.0
	for g in c.get("gcols", []):
		g.off = true
	rec.q = w.T
	var gp := gate_point(c)
	var y := Terrain.ground(gp.x, gp.y) + 1.5
	if forced:
		w.fx({"k": "burst", "p": Vector3(gp.x, y, gp.y), "c": "#c8a878"})
	else:
		w.fx({"k": "die", "p": Vector3(gp.x, y, gp.y), "c": "#6a4a2a"})
		w.fx({"k": "burst", "p": Vector3(gp.x, y, gp.y), "c": "#9a938a"})
		load("res://scripts/audio/sfx.gd").play(w, "boom", Vector3(gp.x, y, gp.y), {})
	if _rw().near_player(w, gp.x, gp.y, 120.0):
		w.fx({"k": "shake", "a": 0.5})
		w.msg(("¡Han forzado la puerta de %s!" if forced else "¡La puerta de %s cede!") % _rw().camp_name(w, i))
	_bump(st(w))


## Colliders follow the record: breached segments and ramps off, the rest on. Rebuilds nav grids if changed.
static func _apply_cols(w, i: int) -> void:
	var rec = st(w).walls.get(str(i))
	var cols := wall_cols(w, i)
	var under := _ramp_cols(w, i)
	var changed := false
	for k in NSEG:
		var off: bool = rec != null and (rec.br as Array).has(k)
		for o in cols[k]:
			var want := off or under.has(o)
			if bool(o.off) != want:
				o.off = want
				changed = true
	if changed:
		nav_dirty(w, i)


## Wall colliders of camp i that lie under a finished ramp.
static func _ramp_cols(w, i: int) -> Array:
	var out: Array = []
	var c: Dictionary = w.camps[i]
	for rp in st(w).ramps:
		if int(rp.ci) != i or not bool(rp.done):
			continue
		var k := seg_of(c, float(rp.a))
		var W := _ramp_wall_point(c, rp)
		for kk in [k - 1, k, k + 1]:
			for o in wall_cols(w, i)[posmod(kk, NSEG)]:
				if Vector2(float(o.x), float(o.z)).distance_to(W) < RAMP_W * 0.5 + float(o.r) + 0.5:
					out.append(o)
	return out


## The nav grids that overlap camp i are dropped: tactics.gd rebuilds them (within its frame budget).
static func nav_dirty(w, i: int) -> void:
	if not w.has_meta("nav"):
		return
	var N = _nav()
	var S: Dictionary = N.st(w)
	var c: Dictionary = w.camps[i]
	var R := float(c.get("R", 20.0)) + 4.0
	for key in (S.grids.keys() as Array).duplicate():
		var G: Dictionary = S.grids[key]
		var e: float = float(G.n) * float(N.CELL)
		if float(c.x) + R >= float(G.x0) and float(c.x) - R <= float(G.x0) + e and float(c.z) + R >= float(G.z0) and float(c.z) - R <= float(G.z0) + e:
			N._drop_grid(w, key)


# ======================================================================= ramps
static func ramp_top(c: Dictionary) -> float:
	return float(mat(c)[3]) + 0.3


static func ramp_len(c: Dictionary) -> Vector2: # (outside run, inside run)
	var H := ramp_top(c)
	return Vector2(H / 0.3, H / 0.36)


static func _ramp_wall_point(c: Dictionary, rp: Dictionary) -> Vector2:
	var a := float(rp.a)
	return center(c) + Vector2(sin(a), cos(a)) * float(c.get("R", 20.0))


## Height of ramp rp at (x, z), -1e9 off it. Outside it climbs from the ground to the top, crosses the wall flat
## (±0.9 m) and comes down inside; heights are blended from the local ground at the feet to the top.
static func ramp_h(c: Dictionary, rp: Dictionary, x: float, z: float) -> float:
	var a := float(rp.a)
	var u := Vector2(sin(a), cos(a))
	var v := Vector2(-u.y, u.x)
	var W := _ramp_wall_point(c, rp)
	var d := Vector2(x, z) - W
	var s := d.dot(u)
	var t := d.dot(v)
	if absf(t) > RAMP_W * 0.5:
		return -1e9
	var L := ramp_len(c)
	var top := Terrain.ground(W.x, W.y) + ramp_top(c)
	var f := 0.0
	if s >= -0.9 and s <= 0.9:
		f = 1.0
	elif s > 0.9 and s <= 0.9 + L.x:
		f = 1.0 - (s - 0.9) / L.x
	elif s < -0.9 and s >= -0.9 - L.y:
		f = 1.0 - (-0.9 - s) / L.y
	else:
		return -1e9
	var g := Terrain.ground(x, z)
	return g + (top - g) * f


static func ramp_foot(c: Dictionary, rp: Dictionary, inside: bool, extra: float = 0.0) -> Vector2:
	var a := float(rp.a)
	var u := Vector2(sin(a), cos(a))
	var L := ramp_len(c)
	var W := _ramp_wall_point(c, rp)
	return W - u * (0.9 + L.y + extra) if inside else W + u * (0.9 + L.x + extra)


static func ramp_of(w, i: int):
	for rp in st(w).ramps:
		if int(rp.ci) == i:
			return rp
	return null


static func new_ramp(w, i: int, a: float) -> Dictionary:
	var S := st(w)
	var old = ramp_of(w, i)
	if old != null:
		return old
	S.nid = int(S.nid) + 1
	var rp := {"id": "rp%d" % int(S.nid), "ci": i, "a": a, "prog": 0.0, "hp": RAMP_HP, "done": false, "t": w.T}
	S.ramps.append(rp)
	_bump(S)
	return rp


## Work on a ramp (man-seconds). Returns true when it is finished now.
static func ramp_work(w, rp: Dictionary, units: float) -> bool:
	if bool(rp.done):
		return false
	var p0 := float(rp.prog)
	rp.prog = minf(1.0, p0 + units / RAMP_WORK)
	rp.t = w.T
	if int(p0 * 10) != int(float(rp.prog) * 10):
		_bump(st(w))
	if float(rp.prog) >= 1.0:
		finish_ramp(w, rp)
		return true
	return false


## The ramp is done: a walkable surface over the wall, the colliders under it off, nav grids rebuilt.
static func finish_ramp(w, rp: Dictionary) -> void:
	rp.prog = 1.0
	rp.done = true
	rp.hp = maxf(float(rp.hp), RAMP_DONE_HP)
	_ramp_surf(w, rp, true)
	_apply_cols(w, int(rp.ci))
	nav_dirty(w, int(rp.ci))
	var c: Dictionary = w.camps[int(rp.ci)]
	var W := _ramp_wall_point(c, rp)
	if _rw().near_player(w, W.x, W.y, 120.0):
		w.msg("¡La rampa de asalto ya llega a lo alto de la muralla de %s!" % _rw().camp_name(w, int(rp.ci)))
	_bump(st(w))


static func _ramp_surf(w, rp: Dictionary, on: bool) -> void:
	if w.cols == null:
		return
	if rp.has("surf"):
		w.cols.surfs.erase(rp.surf)
		rp.erase("surf")
	if not on:
		return
	var c: Dictionary = w.camps[int(rp.ci)]
	var a := float(rp.a)
	var u := Vector2(sin(a), cos(a))
	var v := Vector2(-u.y, u.x)
	var p0 := ramp_foot(c, rp, false, 0.2)
	var p1 := ramp_foot(c, rp, true, 0.2)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in [p0 + v * RAMP_W * 0.5, p0 - v * RAMP_W * 0.5, p1 + v * RAMP_W * 0.5, p1 - v * RAMP_W * 0.5]:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var rr := rp
	var cc := c
	var surf := {"x0": lo.x, "x1": hi.x, "z0": lo.y, "z1": hi.y, "lm": "ramp", "sg": String(rp.id),
		"h": func(x: float, z: float) -> float: return ramp_h(cc, rr, x, z)}
	rp.surf = surf
	w.cols.surfs.append(surf)


## Removes ramp rp (destroyed, or torn down by the owner).
static func remove_ramp(w, rp: Dictionary, how: String = "") -> void:
	var S := st(w)
	_ramp_surf(w, rp, false)
	S.ramps.erase(rp)
	var i := int(rp.ci)
	if i >= 0 and i < w.camps.size():
		_apply_cols(w, i)
		nav_dirty(w, i)
		if how != "":
			var c: Dictionary = w.camps[i]
			var W := _ramp_wall_point(c, rp)
			w.fx({"k": "die", "p": Vector3(W.x, Terrain.ground(W.x, W.y) + 1.0, W.y), "c": "#7a5a3a"})
			if _rw().near_player(w, W.x, W.y, 100.0):
				w.msg(how)
	_bump(S)


static func damage_ramp(w, rp: Dictionary, dmg: float) -> void:
	if not Coop.auth(w):
		return
	rp.hp = float(rp.hp) - dmg
	rp.t = w.T
	if not bool(rp.done):
		rp.prog = maxf(0.0, float(rp.prog) - dmg / RAMP_HP * 0.35)
	_bump(st(w))
	if float(rp.hp) <= 0:
		remove_ramp(w, rp, "¡Rampa derribada!")


# ======================================================================= army and garrison
## Roles (sgr) of a band of n men of `race`: captain first, then shields, spears, swords, archers, skirmishers,
## engineers, the mage.
static func army_comp(race: String, n: int) -> Array:
	var P := plan(race)
	n = clampi(n, 4, MAX_SIDE)
	var eng := (4 if bool(P.ram) else 0) + (3 if bool(P.ramp) else 0)
	eng = mini(eng, int(floor(n * 0.3)))
	var mag := 1 if bool(P.magic) and n >= 8 else 0
	var rest := n - 1 - eng - mag
	var shd := maxi(1, int(roundf(rest * 0.28)))
	var spr := maxi(1, int(roundf(rest * 0.2)))
	var arc := maxi(1, int(roundf(rest * 0.24)))
	var jav := int(roundf(rest * 0.12))
	var swd := maxi(0, rest - shd - spr - arc - jav)
	var out: Array = ["cap"]
	for pair in [["shd", shd], ["spr", spr], ["swd", swd], ["arc", arc], ["jav", jav], ["eng", eng], ["mag", mag]]:
		for k in int(pair[1]):
			out.append(pair[0])
	return out.slice(0, n)


## The garrison that stays home while the camp's band is out: the leader (spawned by camps.gd anyway), every
## shaman, half the archers, two shield-bearers, two swordsmen, one scout; never under GARRISON_MIN of the roster.
static func garrison_roles(comp: Array) -> Array:
	var keep := {"cha": 99, "arq": maxi(1, int(ceil(comp.count("arq") * 0.5))), "esc": 2, "gue": 2, "exp": 1}
	var out: Array = []
	var left := comp.duplicate()
	for r in comp:
		if int(keep.get(r, 0)) > 0:
			keep[r] = int(keep[r]) - 1
			out.append(r)
			left.erase(r)
	# never under GARRISON_MIN of the full roster (comp + the leader)
	while float(out.size() + 1) < GARRISON_MIN * float(comp.size() + 1) and not left.is_empty():
		out.append(left.pop_front())
	return out


## A raid of race_wars.gd is out from camp i (its band left home).
static func army_out(w, i: int) -> bool:
	for r in _rw().st(w).raids:
		if int(r.get("fr", -1)) == i and String(r.get("st", "")) != "net":
			return true
	return false


## race_wars.gd win_chance hook: a camp whose band is out defends with its garrison only.
static func home_factor(w, i: int) -> float:
	return 0.65 if army_out(w, i) else 1.0


## camps.gd populate_camp hook: the roster of camp c (its band may be out).
static func home_comp(w, c: Dictionary, comp: Array) -> Array:
	if c.get("i") == null or not army_out(w, int(c.i)):
		return comp
	return garrison_roles(comp)


# ======================================================================= band spawn (race_wars.gd materialize hook)
## Spawns a raid band in column order at p.x,z: the race's kinds by army_comp(). Returns the members.
static func materialize(w, p: Dictionary, race: String, n: int, lvl: int) -> Array:
	var Mobs = _mobs()
	var RW = _rw()
	var tg: Vector2 = (p.pts as Array)[clampi(int(p.wi), 0, (p.pts as Array).size() - 1)]
	var hd := atan2(tg.x - float(p.x), tg.y - float(p.z))
	var nn := clampi(n * 2, 10, MAX_SIDE)
	var comp := army_comp(race, nn)
	var F := Fm.make(float(p.x), float(p.z), hd)
	var men: Array = []
	var ids: Array = []
	for k in comp.size():
		ids.append("%s_%d" % [String(p.id), k])
		men.append({"id": ids[k], "r": comp[k]})
	Fm.deal(F, men)
	var col := Fm.column(F)
	var out: Array = []
	for k in comp.size():
		var role: String = comp[k]
		var sl: Vector2 = col.get(ids[k], Vector2(float(p.x), float(p.z)))
		var kind: String = RW.kind_for(race, "cap" if role == "cap" else String(KIND_ROLE[role]))
		var o: Dictionary = Mobs.mk_mob(w, kind, sl.x, sl.y, null, {"lvl": lvl, "rar": 1 if k == 0 else 0})
		o.rwp = String(p.id)
		o.rws = k
		o.guard = "rw"
		o.hornb = k == 0
		o.sdir = -1.0 if k % 2 == 1 else 1.0
		o.rot_y = hd
		o.face = hd
		o.wt = 99.0
		o.rwhp = float(o.hp)
		o.sg = String(p.id)
		o.sgr = role
		o.sgs = ""
		if role == "jav":
			o.sgj = 3
		out.append(o)
	p.phys = true
	p.n0 = out.size()
	p.ret = false
	p.con = null
	p.lx = float(p.x)
	p.lz = float(p.z)
	p.sg = true
	p.wk = float(n) / float(maxi(out.size(), 1))
	var S := st(w)
	S.ops[String(p.id)] = _new_op(w, p, race, F)
	RW._bump(RW.st(w))
	return out


static func _new_op(w, r: Dictionary, race: String, F: Dictionary) -> Dictionary:
	var to := int(r.get("to", -1))
	var op := {"id": String(r.id), "race": race, "to": to, "ph": "march", "t": 0.0, "F": F, "slots": {}, "ram": null, "rp": "",
		"axe": -1, "vol": VOLLEY_T * 0.5, "dvol": DVOLLEY_T, "vn": 0, "pot": POT_T, "mag": MAG_T, "snk": "", "snt": 0.0,
		"def": {}, "dF": null, "d0": 0, "a0": 0, "entry": [], "lt": [], "ldt": [], "said": {}, "end": "", "rout_t": 0.0,
		"dslots": {}, "pause": 0.0, "dbrk": 0.0}
	if to >= 0 and to < w.camps.size():
		var c: Dictionary = w.camps[to]
		op.u = gate_dir(c)
	else:
		op.u = Vector2(0, 1)
	return op


# ======================================================================= op tick (race_wars.gd _raid_tick hook)
## Physical raid r with members m (race_wars.gd sorted them by rws). Returns true when this module runs it.
static func raid_phys(w, s: Dictionary, r: Dictionary, m: Array, dt: float) -> bool:
	if not bool(r.get("sg", false)):
		return false
	if String(r.get("st", "")) == "muster":
		return true
	var S := st(w)
	var op = S.ops.get(String(r.id))
	if op == null:
		var F := Fm.make(float(r.x), float(r.z), float(r.get("hd", 0.0)))
		op = _new_op(w, r, String(r.race), F)
		S.ops[String(r.id)] = op
	r.n = maxi(1, int(ceil(float(m.size()) * float(r.get("wk", 1.0)))))
	_op_tick(w, s, r, op, m, dt)
	return true


static func _op_tick(w, s: Dictionary, r: Dictionary, op: Dictionary, m: Array, dt: float) -> void:
	var RW = _rw()
	var to := int(r.to)
	var c: Dictionary = w.camps[to]
	var F: Dictionary = op.F
	op.t = float(op.t) + dt
	var live: Array = []
	for o in m:
		if _alive(o):
			live.append(o)
	op.mi = {}
	for o in live:
		op.mi[String(o.id)] = o
	if int(op.a0) == 0:
		op.a0 = live.size()
	# the map follows the band's centre
	r.x = float(F.cx)
	r.z = float(F.cz)
	var ph := String(op.ph)
	if ph == "rout":
		_rout_tick(w, op, live, dt)
		return
	# formation men (no special job, not fleeing)
	var men: Array = []
	for o in live:
		if String(o.get("sgs", "")) == "" and float(o.get("flee", 0.0)) <= 0:
			men.append({"id": String(o.id), "r": String(o.get("sgr", "swd"))})
	Fm.deal(F, men)
	var ctr := center(c)
	var R := float(c.get("R", 20.0))
	var u: Vector2 = op.u
	var face := atan2(-u.x, -u.y) # towards the camp
	match ph:
		"march":
			var dep := ctr + u * (R + DEPLOY_D)
			var pts: Array = r.pts
			var tg := dep
			var wi := int(r.get("wi", 1))
			# follow race_wars.gd's route up to the last waypoint before the camp, then the deployment point
			while wi < pts.size() - 2 and Vector2(float(F.cx), float(F.cz)).distance_to(pts[wi]) < 4.0:
				wi += 1
			r.wi = wi
			if wi < pts.size() - 2:
				tg = pts[wi]
			var hd := atan2(tg.x - float(F.cx), tg.y - float(F.cz))
			Fm.rotate_towards(F, hd, dt * 2.0)
			op.slots = Fm.column(F)
			var left := Fm.step(F, tg.x, tg.y, MARCH_SPD, _lag(op, live), dt)
			if (left < 3.0 and tg == dep) or Vector2(float(F.cx), float(F.cz)).distance_to(ctr) < R + DEPLOY_D + 2.0:
				_deploy(w, r, op, live)
		"deploy":
			Fm.rotate_towards(F, face, dt)
			op.slots = Fm.slots(F)
			if not bool(c.get("pop", false)):
				if float(op.t) > 20.0:
					_drop(w, op)
					RW.resolve(w, r)
				return
			_defence(w, op, c, dt)
			var inplace := _in_place(op, live)
			if (inplace >= 0.85 and float(op.t) > 3.0) or float(op.t) > DEPLOY_T:
				_phase(w, op, "advance")
		"advance":
			Fm.rotate_towards(F, face, dt)
			var sp := ctr + u * (R + STAND)
			op.slots = Fm.slots(F)
			var left2 := Fm.step(F, sp.x, sp.y, ADV_SPD, _lag(op, live), dt)
			_defence(w, op, c, dt)
			_volleys(w, op, c, live, dt)
			if left2 < 0.5:
				_phase(w, op, "siege")
				_start_works(w, op, c, live)
		"siege":
			Fm.rotate_towards(F, face, dt)
			op.slots = Fm.slots(F)
			_defence(w, op, c, dt)
			_volleys(w, op, c, live, dt)
			_works(w, op, c, live, dt)
			if _entries(w, op, c).size() > 0:
				_phase(w, op, "storm")
				_say(w, op, live, MSG_STORM)
			elif float(op.t) > SIEGE_MAX or _stalled(w, op, c):
				_rout(w, s, r, op, live)
				return
		"storm":
			op.slots = Fm.slots(F)
			_entries(w, op, c)
			if not (op.entry as Array).is_empty():
				var e0: Vector2 = op.entry[0]
				var f2 := atan2(e0.x - float(F.cx), e0.y - float(F.cz))
				Fm.rotate_towards(F, f2, dt)
				Fm.step(F, e0.x, e0.y, ADV_SPD * 1.4, _lag(op, live), dt)
			_defence(w, op, c, dt)
			_volleys(w, op, c, live, dt)
			_works(w, op, c, live, dt)
	# A killing blow during the volley already conquered (race_wars.gd _defender_lost ends the raid).
	if not _raid_on(w, r):
		_drop(w, op)
		return
	# outcome
	var dl := _def_list(w, to)
	var en := 0
	for d in dl:
		if Vector2(d.pos.x, d.pos.z).distance_to(Vector2(float(F.cx), float(F.cz))) < 60.0:
			en += 1
	if ph != "march" and ph != "deploy" and Fm.broken(F, live.size(), en) and live.size() < dl.size():
		_rout(w, s, r, op, live)
		return
	if ph == "storm" or ph == "siege":
		if dl.is_empty() and bool(c.get("pop", false)):
			_conquer(w, r, op)
			return
		# the defenders break when few are left and the walls are open
		if ph == "storm" and int(op.d0) > 0 and dl.size() <= maxi(1, int(ceil(float(op.d0) * 0.25))) and live.size() >= 2 * dl.size():
			if float(op.dbrk) <= 0.0:
				op.dbrk = w.T
				for d in dl:
					if not bool(d.get("king", false)) and d.get("perch") == null:
						_npc().start_flee(w, d, live[0] if not live.is_empty() else null)
				var g := gate_point(c)
				if RW.near_player(w, g.x, g.y, 150.0):
					w.msg("¡Los defensores de %s huyen!" % RW.camp_name(w, to))
			elif w.T - float(op.dbrk) > 6.0:
				_conquer(w, r, op)


static func _phase(w, op: Dictionary, ph: String) -> void:
	op.ph = ph
	op.t = 0.0
	_bump(st(w))


static func _say(w, op: Dictionary, live: Array, txt: String) -> void:
	if live.is_empty():
		return
	var key := txt
	if float(op.said.get(key, -1e9)) > w.T - 8.0:
		return
	op.said[key] = w.T
	_rw().say(w, live[0], txt)


static func _lag(op: Dictionary, live: Array) -> float:
	var lag := 0.0
	for o in live:
		var sl = op.slots.get(String(o.id))
		if sl == null or String(o.get("sgs", "")) != "" or float(o.get("flee", 0.0)) > 0:
			continue
		var d := Vector2(o.pos.x, o.pos.z).distance_to(sl)
		if d < 14.0:
			lag = maxf(lag, d)
	return lag


static func _in_place(op: Dictionary, live: Array) -> float:
	var n := 0
	var k := 0
	for o in live:
		var sl = op.slots.get(String(o.id))
		if sl == null:
			continue
		n += 1
		if Vector2(o.pos.x, o.pos.z).distance_to(sl) < 1.3:
			k += 1
	return float(k) / float(maxi(n, 1))


static func _deploy(w, r: Dictionary, op: Dictionary, live: Array) -> void:
	var c: Dictionary = w.camps[int(r.to)]
	var u: Vector2 = op.u
	var dep := center(c) + u * (float(c.get("R", 20.0)) + DEPLOY_D)
	var F: Dictionary = op.F
	F.cx = dep.x
	F.cz = dep.y
	_phase(w, op, "deploy")
	r.st = "assault"
	_say(w, op, live, MSG_DEPLOY)
	if _rw().near_player(w, float(c.x), float(c.z), 200.0):
		w.msg("¡%s forman ante %s!" % [_rw().cap_first(_rw().the_pl(String(op.race))), _rw().camp_name(w, int(r.to))])
	if bool(plan(String(op.race)).ram) and not gate_broken(w, int(r.to)):
		var back := dep + u * 9.0
		op.ram = {"x": back.x, "z": back.y, "hd": atan2(-u.x, -u.y), "hp": RAM_HP, "st": "move", "t": 0.0, "crew": [], "esc": [], "hit": 0}
		var crew := 0
		for o in live:
			if String(o.get("sgr", "")) == "eng" and crew < 4:
				o.sgs = "ram"
				crew += 1
				op.ram.crew.append(String(o.id))
		if crew < 2: # nobody to push: two swordsmen do
			for o in live:
				if crew >= 2:
					break
				if String(o.get("sgr", "")) == "swd" and String(o.get("sgs", "")) == "":
					o.sgs = "ram"
					crew += 1
					op.ram.crew.append(String(o.id))
	# The garrison stands the moment the army deploys. An empty camp falls then, not a minute later.
	_defence(w, op, c, 0.0)
	if bool(c.get("pop", false)) and _rw()._defenders(w, int(c.i)) == 0:
		_conquer(w, r, op)


## Siege works start at the siege line: the ram moves, engineers raise a ramp, axes on wooden walls.
static func _start_works(w, op: Dictionary, c: Dictionary, live: Array) -> void:
	var i := int(c.i)
	var P := plan(String(op.race))
	var side := 1 if _h(String(op.id), 3) < 0.5 else -1
	if bool(P.ramp):
		var k := posmod(2 * side, NSEG)
		var rp := new_ramp(w, i, seg_angle(c, k))
		op.rp = String(rp.id)
		var n := 0
		for o in live:
			if String(o.get("sgr", "")) == "eng" and String(o.get("sgs", "")) == "" and n < 3:
				o.sgs = "ramp"
				n += 1
		var sh := 0
		for o in live:
			if String(o.get("sgr", "")) == "shd" and String(o.get("sgs", "")) == "" and sh < 1 and n > 0:
				o.sgs = "rsh" # shield cover at the ramp foot
				sh += 1
	if op.ram != null:
		var esc := 0
		for o in live:
			if String(o.get("sgr", "")) == "shd" and String(o.get("sgs", "")) == "" and esc < 2:
				o.sgs = "msh" # shields at the ram's head
				esc += 1
				op.ram.esc.append(String(o.id))
	if bool(P.axes) and mat(c)[0] == "wood":
		op.axe = posmod(-2 * side if bool(P.ramp) else 1 * side, NSEG)
		var n2 := 0
		for o in live:
			if String(o.get("sgr", "")) == "swd" and String(o.get("sgs", "")) == "" and n2 < 3:
				o.sgs = "axe"
				n2 += 1


static func _works(w, op: Dictionary, c: Dictionary, live: Array, dt: float) -> void:
	var i := int(c.i)
	# ram
	var ram = op.ram
	if ram != null and String(ram.st) != "wreck" and String(ram.st) != "done":
		_ram_tick(w, op, c, ram, live, dt)
	# ramp builders
	var rp = null
	if String(op.rp) != "":
		for x in st(w).ramps:
			if String(x.id) == String(op.rp):
				rp = x
	if rp == null and String(op.rp) != "":
		op.rp = "" # knocked down: the builders join the line
		for o in live:
			if String(o.get("sgs", "")) == "ramp" or String(o.get("sgs", "")) == "rsh":
				o.sgs = ""
	if rp != null and not bool(rp.done):
		var units := 0.0
		for o in live:
			if String(o.get("sgs", "")) != "ramp":
				continue
			var sl := _ramp_slot(c, rp, o)
			if Vector2(o.pos.x, o.pos.z).distance_to(sl) < 1.6:
				units += dt
		if units > 0:
			ramp_work(w, rp, units)
	if rp != null and bool(rp.done):
		for o in live:
			if String(o.get("sgs", "")) == "ramp" or String(o.get("sgs", "")) == "rsh":
				o.sgs = ""
	# axes on the palisade
	if int(op.axe) >= 0:
		if breached(w, i, int(op.axe)):
			op.axe = -1
			for o in live:
				if String(o.get("sgs", "")) == "axe":
					o.sgs = ""
		else:
			for o in live:
				if String(o.get("sgs", "")) != "axe":
					continue
				var hp := _axe_slot(c, op, o)
				if Vector2(o.pos.x, o.pos.z).distance_to(hp) < 1.4:
					o.sga = float(o.get("sga", AXE_T * _h(String(o.id), 9))) - dt
					if float(o.sga) <= 0:
						o.sga = AXE_T
						o.sw = 1.0
						o.pose = 1
						var dmg := float(o.dm) * (0.6 if mat(c)[0] == "wood" else 0.12)
						damage_seg(w, i, int(op.axe), dmg)
						if _rw().near_player(w, hp.x, hp.y, 60.0):
							w.fx({"k": "burst", "p": Vector3(hp.x, o.pos.y + 1.2, hp.y), "c": "#8a6a4a"})
	# sneak: a scout forces the gate
	var P := plan(String(op.race))
	if bool(P.sneak) and not gate_broken(w, i) and float(op.t) > SNEAK_AFTER and String(op.snk) == "" and String(op.ph) == "siege":
		for o in live:
			var rr := String(o.get("sgr", ""))
			if (rr == "jav" or rr == "eng") and String(o.get("sgs", "")) == "":
				o.sgs = "snk"
				op.snk = String(o.id)
				break
	if String(op.snk) != "":
		var sk = op.mi.get(String(op.snk))
		if sk == null or gate_broken(w, i):
			if sk != null:
				sk.sgs = ""
			op.snk = "-" if sk == null else ""
		else:
			var gp := gate_point(c) + (op.u as Vector2) * 0.9
			if Vector2(sk.pos.x, sk.pos.z).distance_to(gp) < 1.8:
				op.snt = float(op.snt) + dt
				sk.sw = 1.0 if fmod(float(op.snt), 0.8) < 0.1 else float(sk.get("sw", 0.0))
				if float(op.snt) >= SNEAK_T:
					break_gate(w, i, true)
					sk.sgs = ""
					op.snk = "-"


static func _stalled(w, op: Dictionary, c: Dictionary) -> bool:
	if float(op.t) < 45.0:
		return false
	var ram_ok: bool = op.ram != null and String(op.ram.st) != "wreck" and String(op.ram.st) != "done"
	var rp_ok := String(op.rp) != ""
	var P := plan(String(op.race))
	var other: bool = int(op.axe) >= 0 or bool(P.pots) or bool(P.magic) or (bool(P.sneak) and String(op.snk) != "-")
	return not ram_ok and not rp_ok and not other


static func _ram_tick(w, op: Dictionary, c: Dictionary, ram: Dictionary, live: Array, dt: float) -> void:
	var i := int(c.i)
	if gate_broken(w, i):
		ram.st = "done"
		for o in live:
			if String(o.get("sgs", "")) in ["ram", "msh"]:
				o.sgs = ""
		return
	var crew: Array = []
	for id in ram.crew:
		var o = op.mi.get(String(id))
		if o != null:
			crew.append(o)
	# a lost pusher is replaced by a swordsman or a spearman
	if crew.size() < 2:
		for o in live:
			if crew.size() >= 2:
				break
			if String(o.get("sgs", "")) == "" and String(o.get("sgr", "")) in ["swd", "spr", "eng"]:
				o.sgs = "ram"
				ram.crew.append(String(o.id))
				crew.append(o)
	ram.crew = crew.map(func(o): return String(o.id))
	var u: Vector2 = op.u
	var goal := gate_point(c) + u * (RAM_LEN * 0.5 + 0.4)
	var pos := Vector2(float(ram.x), float(ram.z))
	var inplace := 0
	for o in crew:
		if Vector2(o.pos.x, o.pos.z).distance_to(ram_slot(ram, crew.find(o))) < 1.7:
			inplace += 1
	var push := minf(1.0, float(inplace) / 3.0) if inplace >= 2 else 0.0
	if String(ram.st) == "move":
		var d := pos.distance_to(goal)
		if d < 0.3:
			ram.st = "hit"
			ram.t = 0.0
		elif push > 0:
			var stp := minf(d, RAM_SPD * push * dt)
			pos += (goal - pos) / d * stp
			ram.x = pos.x
			ram.z = pos.y
			ram.hd = JS.lerp_js(float(ram.hd), float(ram.hd) + JS.wrap_a(atan2(goal.x - pos.x, goal.y - pos.y) - float(ram.hd)), minf(1.0, dt * 2.0))
	elif String(ram.st) == "hit":
		if push <= 0:
			return
		var t0 := float(ram.t)
		ram.t = t0 + dt * push
		var a := fmod(t0, RAM_CYCLE) / RAM_CYCLE
		var b := fmod(float(ram.t), RAM_CYCLE) / RAM_CYCLE
		if (a < 0.78 and b >= 0.78) or (b < a and a < 0.78):
			ram.hit = int(ram.hit) + 1
			var g := gate_point(c)
			var y := Terrain.ground(g.x, g.y) + 1.3
			w.fx({"k": "burst", "p": Vector3(g.x, y, g.y), "c": "#8a6a4a"})
			load("res://scripts/audio/sfx.gd").play(w, "thunk", Vector3(g.x, y, g.y), {"pitch": 0.5})
			if _rw().near_player(w, g.x, g.y, 40.0):
				w.fx({"k": "shake", "a": 0.18})
			for o in crew:
				o.sw = 1.0
			damage_gate(w, i, RAM_DMG * minf(1.0, float(crew.size()) / 4.0 + 0.25))


## Crew slot k of the ram: two each side, then behind.
static func ram_slot(ram: Dictionary, k: int) -> Vector2:
	var hd := float(ram.hd)
	var rows := [[-1.05, 0.7], [1.05, 0.7], [-1.05, -0.9], [1.05, -0.9], [-0.5, -2.6], [0.5, -2.6]]
	var sl: Array = rows[clampi(k, 0, rows.size() - 1)]
	var o := Fm.rot(float(sl[0]), float(sl[1]), hd)
	return Vector2(float(ram.x), float(ram.z)) + o


## The ram's swing (0 rest … pulled back … strike at 0.78), for the visual.
static func ram_swing(ram: Dictionary) -> float:
	if String(ram.get("st", "")) != "hit":
		return 0.0
	return fmod(float(ram.t), RAM_CYCLE) / RAM_CYCLE


static func _ramp_slot(c: Dictionary, rp: Dictionary, o: Dictionary) -> Vector2:
	var a := float(rp.a)
	var u := Vector2(sin(a), cos(a))
	var v := Vector2(-u.y, u.x)
	var L := ramp_len(c)
	var W := _ramp_wall_point(c, rp)
	var k := int(_h(String(o.id), 21) * 3.0)
	var prog := float(rp.prog)
	# they work at the growing front of the earth: from the foot towards the wall
	return W + u * (0.9 + L.x * (1.0 - prog * 0.7) + 0.8) + v * (float(k) - 1.0) * 1.1


static func _axe_slot(c: Dictionary, op: Dictionary, o: Dictionary) -> Vector2:
	var a := seg_angle(c, int(op.axe)) + (_h(String(o.id), 23) - 0.5) * 0.12
	return center(c) + Vector2(sin(a), cos(a)) * (float(c.get("R", 20.0)) + 1.3)


## Ways in: inside points of the broken gate, breached segments on the front and finished ramps.
static func _entries(w, op: Dictionary, c: Dictionary) -> Array:
	var i := int(c.i)
	var out: Array = []
	var R := float(c.get("R", 20.0))
	var u: Vector2 = op.u
	if gate_broken(w, i):
		out.append(gate_point(c) - u * 2.5)
	var rec = st(w).walls.get(str(i))
	if rec != null:
		for k in rec.br:
			out.append(seg_point(c, int(k), -2.5))
	for rp in st(w).ramps:
		if int(rp.ci) == i and bool(rp.done):
			out.append(ramp_foot(c, rp, false, 0.0))
	# the nearest to the band first
	var F: Dictionary = op.F
	var f := Vector2(float(F.cx), float(F.cz))
	out.sort_custom(func(a, b): return a.distance_to(f) < b.distance_to(f))
	op.entry = out
	return out


static func _drop(w, op: Dictionary) -> void:
	st(w).ops.erase(String(op.id))
	for o in w.ents:
		if String(o.get("sg", "")) == String(op.id):
			_clear_unit(o)


static func _clear_unit(o: Dictionary) -> void:
	for k in ["sg", "sgr", "sgs", "sgx", "sgd", "sga", "sgp", "sgw", "sgj"]:
		o.erase(k)
	if String(o.get("rwd", "")) != "" and String(o.get("rwd", "")).begins_with("rwr"):
		o.erase("rwd")


static func _raid_on(w, r: Dictionary) -> bool:
	var id := String(r.get("id", ""))
	for q in _rw().st(w).raids:
		if String(q.get("id", "")) == id:
			return true
	return false


static func _conquer(w, r: Dictionary, op: Dictionary) -> void:
	# conquer() already ran this raid (the last defender fell). A second call would leave another exile.
	if not _raid_on(w, r):
		_drop(w, op)
		return
	_drop(w, op)
	_rw().conquer(w, r)


static func _rout(w, s: Dictionary, r: Dictionary, op: Dictionary, live: Array) -> void:
	if not _raid_on(w, r):
		_drop(w, op)
		return
	_say(w, op, live, MSG_RETREAT)
	op.ph = "rout"
	op.t = 0.0
	var to := int(r.to)
	var c: Dictionary = w.camps[to]
	for o in live:
		o.sgs = ""
		o.sgx = false
		o.sgf = true
		_npc().start_flee(w, o, null)
		o.fth = {"x": float(c.x), "z": float(c.z)}
	s.gs[to] = maxf(0.25, float(s.gs[to]) - 0.2)
	_rw()._end_raid(w, s, r, "%s: el asedio de %s ha fracasado" % [_rw().cap_first(_rw().camp_name(w, to)), _rw().the_pl(String(op.race))])
	_release_defenders(w, op)
	st(w).ops.erase(String(op.id))
	_bump(st(w))


static func _rout_tick(_w, _op: Dictionary, _live: Array, _dt: float) -> void:
	pass


# ======================================================================= defence
static func _def_list(w, i: int) -> Array:
	var out: Array = []
	for e in w.ents:
		if _alive(e) and e.get("camp") != null and int(e.camp) == i and not e.has("rwp"):
			out.append(e)
	return out


## Assigns the camp's defenders (once, and again when the entry changes): wall archers, shield line, the hall.
static func _defence(w, op: Dictionary, c: Dictionary, dt: float) -> void:
	if not bool(c.get("pop", false)):
		return
	var i := int(c.i)
	var dl := _def_list(w, i)
	if int(op.d0) == 0 and not dl.is_empty():
		op.d0 = dl.size()
		var k = null
		for d in dl:
			if bool(d.get("king", false)):
				k = d
		var who = k if k != null else dl[0]
		if _npc().can_horn(w, who):
			_npc().blow_horn(w, who)
		_rw().say(w, who, MSG_WALLS)
	var R := float(c.get("R", 20.0))
	var ctr := center(c)
	var u: Vector2 = op.u
	var front := gate_point(c) - u * 4.5
	var fhd := atan2(u.x, u.y)
	var ent: Array = op.entry
	if not ent.is_empty():
		var e0: Vector2 = ent[0]
		var dirv := (e0 - ctr).normalized() if e0.distance_to(ctr) > 0.5 else u
		front = ctr + dirv * maxf(4.0, e0.distance_to(ctr) - 2.5)
		fhd = atan2(dirv.x, dirv.y)
	if op.dF == null:
		op.dF = Fm.make(front.x, front.y, fhd)
	var dF: Dictionary = op.dF
	Fm.rotate_towards(dF, fhd, dt)
	Fm.step(dF, front.x, front.y, 2.5, 0.0, dt)
	var men: Array = []
	var wall_n := 0
	var arch: Array = []
	var a0 := atan2(u.x, u.y)
	for d in dl:
		d.sg = String(op.id)
		d.sgd = true
		if String(d.get("rwd", "")) == "" or String(d.get("rwd", "")) == "x":
			d.rwd = String(op.id)
		d.rwd_t = w.T
		d.rwhp = float(d.get("rwhp", d.hp))
		var role: String = _npc().role(String(d.kind))
		if d.get("perch") != null:
			d.sgr = "twr"
		elif bool(d.get("king", false)) or role == "rey" or role == "cha":
			d.sgr = "hall"
		elif role == "arq":
			d.sgr = "wall"
			arch.append(d)
		elif role == "esc":
			d.sgr = "shd"
			men.append({"id": String(d.id), "r": "shd"})
		elif role == "gue":
			d.sgr = "spr"
			men.append({"id": String(d.id), "r": "spr"})
		else:
			d.sgr = "swd"
			men.append({"id": String(d.id), "r": "swd"})
	Fm.deal(dF, men)
	var sl := Fm.slots(dF)
	# wall archers: spread behind the wall facing the attack
	var aa := a0
	if not ent.is_empty():
		aa = atan2((ent[0] as Vector2).x - ctr.x, (ent[0] as Vector2).y - ctr.y)
	arch.sort_custom(func(a, b): return String(a.id) < String(b.id))
	for k in arch.size():
		var off := float((k + 1) / 2) * (1.0 if k % 2 == 1 else -1.0) * 0.16 + 0.22 * (1.0 if k % 2 == 1 else -1.0)
		var ang := aa + off
		sl[String(arch[k].id)] = ctr + Vector2(sin(ang), cos(ang)) * (R - 2.3)
	var hall = c.get("hall")
	var hp := ctr if hall == null else Vector2(float(hall.x), float(hall.z))
	var kk := 0
	for d in dl:
		if String(d.get("sgr", "")) == "hall":
			if bool(d.get("king", false)):
				sl[String(d.id)] = hp
			else:
				kk += 1
				var side := 1.0 if kk % 2 == 1 else -1.0
				var dirh := (ctr - hp).normalized() if ctr.distance_to(hp) > 0.5 else Vector2(0, 1)
				sl[String(d.id)] = hp + dirh * 1.8 + Vector2(-dirh.y, dirh.x) * side * (1.4 + 0.8 * float((kk - 1) / 2))
	op.dslots = sl


# ======================================================================= volleys and projectiles
## Archer volleys (both sides), skirmishers' javelins, pots and spells.
static func _volleys(w, op: Dictionary, c: Dictionary, live: Array, dt: float) -> void:
	var race := String(op.race)
	var i := int(c.i)
	var dl := _def_list(w, i)
	# attackers
	op.vol = float(op.vol) - dt
	if float(op.vol) <= 0:
		op.vol = VOLLEY_T
		var tg := _atk_targets(w, op, dl)
		op.lt = []
		var n := 0
		for o in live:
			if String(o.get("sgr", "")) != "arc" or String(o.get("sgs", "")) != "" or float(o.get("flee", 0.0)) > 0:
				continue
			if tg.is_empty():
				break
			var e: Dictionary = tg[(n + int(op.vn)) % tg.size()]
			if Vector2(o.pos.x, o.pos.z).distance_to(Vector2(e.pos.x, e.pos.z)) > RANGE:
				continue
			_shoot(w, o, e.pos + Vector3(0, 1.0, 0), "arw", float(o.dm), n)
			op.lt.append(String(e.id))
			n += 1
		if n > 0:
			op.vn = int(op.vn) + 1
			_say(w, op, live, MSG_VOLLEY)
	# skirmishers: javelins at whoever comes near, pots at the walls; the mage's spells
	var P := plan(race)
	op.pot = float(op.pot) - dt
	op.mag = float(op.mag) - dt
	var pot_now: bool = float(op.pot) <= 0
	var mag_now: bool = float(op.mag) <= 0
	if pot_now:
		op.pot = POT_T
	if mag_now:
		op.mag = MAG_T
	var aim = _struct_target(w, op, c)
	for o in live:
		var rr := String(o.get("sgr", ""))
		if String(o.get("sgs", "")) != "" or float(o.get("flee", 0.0)) > 0:
			continue
		if rr == "jav":
			if pot_now and bool(P.pots) and String(op.ph) == "siege" and aim != null:
				if Vector2(o.pos.x, o.pos.z).distance_to(aim) < 30.0:
					_shoot(w, o, Vector3(aim.x, Terrain.ground(aim.x, aim.y) + 1.5, aim.y), "pot", 45.0, 0)
			elif int(o.get("sgj", 0)) > 0:
				o.sgjc = float(o.get("sgjc", 0.0)) - dt
				if float(o.sgjc) <= 0:
					var e = _nearest(o, dl, JAV_RANGE)
					if e != null:
						o.sgjc = 4.5
						o.sgj = int(o.sgj) - 1
						_shoot(w, o, e.pos + Vector3(0, 1.1, 0), "jav", float(o.dm) * 1.5, 0)
		elif rr == "mag" and mag_now and aim != null:
			if Vector2(o.pos.x, o.pos.z).distance_to(aim) < 40.0:
				_shoot(w, o, Vector3(aim.x, Terrain.ground(aim.x, aim.y) + 1.8, aim.y), "mag", 40.0, 0)
	# defenders: wall and tower archers shoot the workers first
	op.dvol = float(op.dvol) - dt
	if float(op.dvol) <= 0:
		op.dvol = DVOLLEY_T
		var tg2 := _def_targets(w, op, live)
		op.ldt = []
		var n2 := 0
		for d in dl:
			var r2 := String(d.get("sgr", ""))
			if (r2 != "wall" and r2 != "twr") or float(d.get("flee", 0.0)) > 0 or tg2.is_empty():
				continue
			var e2: Dictionary = tg2[n2 % mini(tg2.size(), 3)]
			if Vector2(d.pos.x, d.pos.z).distance_to(Vector2(e2.pos.x, e2.pos.z)) > RANGE:
				continue
			_shoot(w, d, e2.pos + Vector3(0, 1.0, 0), "arw", float(d.dm), n2)
			op.ldt.append(String(e2.id))
			n2 += 1


## Attackers' archers: the wall archers and towers first, then whoever is in range.
static func _atk_targets(_w, op: Dictionary, dl: Array) -> Array:
	var F: Dictionary = op.F
	var f := Vector2(float(F.cx), float(F.cz))
	var a: Array = []
	var b: Array = []
	for d in dl:
		if float(d.get("flee", 0.0)) > 0:
			continue
		var dd := Vector2(d.pos.x, d.pos.z).distance_to(f)
		if dd > RANGE + 8.0:
			continue
		var rr := String(d.get("sgr", ""))
		(a if (rr == "wall" or rr == "twr") else b).append([dd, d])
	a.sort_custom(func(p, q): return p[0] < q[0])
	b.sort_custom(func(p, q): return p[0] < q[0])
	return (a + b).map(func(p): return p[1])


## Defenders: the ram crew, the ramp builders, axe-men and the gate-forcer first, then the nearest.
static func _def_targets(w, op: Dictionary, live: Array) -> Array:
	var c: Dictionary = w.camps[int(op.to)]
	var g := gate_point(c)
	var a: Array = []
	var b: Array = []
	for o in live:
		var dd := Vector2(o.pos.x, o.pos.z).distance_to(g)
		if dd > RANGE + 10.0:
			continue
		(a if String(o.get("sgs", "")) in ["ram", "ramp", "axe", "snk"] else b).append([dd, o])
	a.sort_custom(func(p, q): return p[0] < q[0])
	b.sort_custom(func(p, q): return p[0] < q[0])
	return (a + b).map(func(p): return p[1])


## What the pots / spells aim at: the gate while it stands (and no ram is at it), else the axe / front segment.
static func _struct_target(w, op: Dictionary, c: Dictionary):
	var i := int(c.i)
	if not gate_broken(w, i):
		return gate_point(c)
	if int(op.axe) >= 0:
		return seg_point(c, int(op.axe))
	for k in [1, NSEG - 1, 2, NSEG - 2]:
		if not breached(w, i, k):
			return seg_point(c, k)
	return null


static func _nearest(o: Dictionary, list: Array, r: float):
	var best = null
	var bd := r
	for e in list:
		var d := JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z)
		if d < bd:
			bd = d
			best = e
	return best


## A projectile from o to `to`: arrows / spells in a high arc, javelins and pots flatter. Spread by id hash.
static func _shoot(w, o: Dictionary, to: Vector3, k: String, dmg: float, n: int) -> Dictionary:
	var S := st(w)
	S.nid = int(S.nid) + 1
	var sc := float(o.get("sc", 1.0))
	var from: Vector3 = o.pos + Vector3(0, 1.4 * (sc if sc > 0 else 1.0), 0)
	var d := JS.hypot(to.x - from.x, to.z - from.z)
	var id := "%s:%d" % [String(o.id), int(S.nid)]
	var spread := 0.4 + d * (0.045 if k == "arw" else 0.03)
	to += Vector3((_h(id, 1) - 0.5) * spread, 0, (_h(id, 2) - 0.5) * spread)
	var tt := clampf(d / (17.0 if k == "arw" else (14.0 if k == "mag" else 13.0)), 0.6, 2.6)
	if k == "mag":
		tt = clampf(d / 22.0, 0.4, 2.0)
	var v := Vector3((to.x - from.x) / tt, (to.y - from.y + 0.5 * G * tt * tt) / tt, (to.z - from.z) / tt)
	var f := {"id": id, "k": k, "p": from, "v": v, "dmg": dmg, "fac": _rw().fac_of(o), "own": String(o.id), "kind": String(o.kind), "t": 0.0}
	S.fly.append(f)
	S.nv.append([k, snappedf(from.x, 0.01), snappedf(from.y, 0.01), snappedf(from.z, 0.01), snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)])
	if S.nv.size() > 40:
		S.nv.pop_front()
	o.face = atan2(to.x - o.pos.x, to.z - o.pos.z)
	o.sw = 1.0
	o.aim = true
	o.pose = 2 if k == "arw" else 1
	if n == 0 and JS.hypot(w.P.pos.x - from.x, w.P.pos.z - from.z) < 60:
		load("res://scripts/audio/sfx.gd").play(w, "nock" if k == "arw" else "thunk", from, {})
	return f


static func _fly_tick(w, S: Dictionary, dt: float) -> void:
	var host := Coop.auth(w)
	for f in (S.fly as Array).duplicate():
		var a: Vector3 = f.p
		f.t = float(f.t) + dt
		f.v = (f.v as Vector3) + Vector3(0, -G * dt, 0)
		var b: Vector3 = a + (f.v as Vector3) * dt
		f.p = b
		if bool(f.get("vis", false)) or not host:
			if b.y < Terrain.ground(b.x, b.z) or float(f.t) > 6.0:
				S.fly.erase(f)
			continue
		var done := false
		if String(f.k) == "arw" or String(f.k) == "jav":
			done = _fly_hit(w, f, a, b)
		if not done:
			var g: float = w.ground_at(b.x, b.z, a.y + 0.5)
			if b.y <= g:
				done = true
				if String(f.k) == "pot" or String(f.k) == "mag":
					_explode(w, f, Vector3(b.x, g, b.z))
			elif w.cols != null and w.cols.blocked(b.x, b.z, 0.05) and b.y < g + 4.6:
				done = true
				if String(f.k) == "pot" or String(f.k) == "mag":
					_explode(w, f, a)
		if done or float(f.t) > 6.0:
			S.fly.erase(f)


## Segment a→b against hostile creatures and players. Shields facing the shot block it. Returns true on a hit.
static func _fly_hit(w, f: Dictionary, a: Vector3, b: Vector3) -> bool:
	var RW = _rw()
	var fac := String(f.fac)
	var Prj = load("res://scripts/sim/projectiles.gd")
	for e in w.ents:
		if not _alive(e) or String(e.id) == String(f.own):
			continue
		if absf(e.pos.x - b.x) > 3.0 or absf(e.pos.z - b.z) > 3.0:
			continue
		if not RW.hostile(fac, RW.fac_of(e)) or not RW._target_ok(e):
			continue
		var p = Prj._seg_capsule(a, b, e.pos, float(e.r) * 0.75 + 0.1, float(e.cy) * 2.0)
		if p == null:
			continue
		var v: Vector3 = f.v
		var hl := maxf(0.01, Vector2(v.x, v.z).length())
		if shield_blocks(e, e.pos - Vector3(v.x, 0, v.z) / hl * 3.0):
			e.sgbl = int(e.get("sgbl", 0)) + 1
			if JS.hypot(w.P.pos.x - e.pos.x, w.P.pos.z - e.pos.z) < 45:
				w.fx({"k": "block", "p": p})
			return true
		var shooter = w.find_ent(String(f.own))
		if shooter == null:
			shooter = {"id": String(f.own), "kind": String(f.kind), "pos": a}
		RW.strike(w, shooter, e, float(f.dmg), v.x / hl, v.z / hl)
		w.fx({"k": "burst", "p": p, "c": "#d8c8a8"})
		return true
	for q in w.plist():
		if not q.alive or fac == "colina" or fac == "elfo" or fac == "enano" or float(RW.st(w).ally.get(fac, -1e9)) > w.T:
			continue
		var p2 = Prj._seg_capsule(a, b, q.pos, 0.45, 1.85)
		if p2 != null:
			var v2: Vector3 = f.v
			var hl2 := maxf(0.01, Vector2(v2.x, v2.z).length())
			load("res://scripts/sim/combat.gd").hit_player_ranged(w, q, float(f.dmg), v2.x / hl2 * 0.5, v2.z / hl2 * 0.5)
			w.fx({"k": "burst", "p": p2, "c": "#c8a878"})
			return true
	return false


## A shield-bearer with the guard up (or holding the shield wall) facing `from`.
static func shield_blocks(e: Dictionary, from: Vector3) -> bool:
	if int(e.get("parts", 0)) & 1:
		return false
	var dx: float = from.x - e.pos.x
	var dz: float = from.z - e.pos.z
	var front: bool = absf(JS.wrap_a(atan2(dx, dz) - float(e.rot_y))) < 1.25
	if not front:
		return false
	if load("res://scripts/sim/duel.gd").shield_up(e, from):
		return true
	var role: String = _npc().role(String(e.kind))
	if role != "esc":
		return false
	return (e.has("ml") and bool(e.ml.g)) or (String(e.get("sgr", "")) == "shd" and bool(e.get("sgx", false))) or String(e.get("sgs", "")) in ["msh", "rsh"]


## Pots and spells burst: the gate or the nearest wall segment takes the blow, hostile creatures near get hurt.
static func _explode(w, f: Dictionary, p: Vector3) -> void:
	var near_i := -1
	var bd := 1e9
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		var d := JS.hypot(p.x - float(c.x), p.z - float(c.z))
		if absf(d - float(c.get("R", 20.0))) < 4.0 and d < bd:
			bd = d
			near_i = i
	if near_i >= 0:
		var c2: Dictionary = w.camps[near_i]
		var dmg := float(f.dmg)
		if Vector2(p.x, p.z).distance_to(gate_point(c2)) < 4.0 and not gate_broken(w, near_i):
			damage_gate(w, near_i, dmg)
		else:
			damage_seg(w, near_i, seg_of(c2, atan2(p.x - float(c2.x), p.z - float(c2.z))), dmg)
	w.fx({"k": "explode", "p": p, "r": 1.6, "e": "fuego" if String(f.k) == "pot" else "oscura"})
	load("res://scripts/audio/sfx.gd").play(w, "boom", p, {})
	var RW = _rw()
	for e in w.ents.duplicate():
		if not _alive(e) or not RW.hostile(String(f.fac), RW.fac_of(e)) or not RW._target_ok(e):
			continue
		var dd := JS.hypot(e.pos.x - p.x, e.pos.z - p.z)
		if dd < 2.6:
			var shooter = w.find_ent(String(f.own))
			if shooter == null:
				shooter = {"id": String(f.own), "kind": String(f.kind), "pos": p}
			var nx: float = (e.pos.x - p.x) / maxf(dd, 0.1)
			var nz: float = (e.pos.z - p.z) / maxf(dd, 0.1)
			RW.strike(w, shooter, e, float(f.dmg) * 0.5, nx, nz)


# ======================================================================= per unit AI (race_wars.gd ai hook)
## [mx, mz, sp, tgt, face] or null (race_wars.gd / the mob's own AI then). o.sgx = true: this module steers
## alone (mobs.gd skips npc_ai.gd steer / tactics.gd for it).
static func ai(w, o: Dictionary, dt: float, t: float):
	o.sgx = false
	if o.has("sgh"):
		return _home_ai(w, o, dt)
	var op = st(w).ops.get(String(o.get("sg", "")))
	if op == null:
		if bool(o.get("sgf", false)):
			return _flee_ai(w, o, dt)
		_clear_unit(o)
		return null
	if float(o.get("flee", 0.0)) > 0:
		return null
	if bool(o.get("sgd", false)):
		return _def_ai(w, op, o, dt, t)
	return _atk_ai(w, op, o, dt, t)


static func _flee_ai(w, o: Dictionary, _dt: float):
	o.sgfl = float(o.get("sgfl", 0.0)) + _dt
	if float(o.sgfl) > 25.0 or float(o.get("flee", 0.0)) <= 0.0:
		var near := false
		for q in w.plist():
			if JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z) < 35.0:
				near = true
		if not near or float(o.sgfl) > 40.0:
			_mobs().remove_ent(w, o)
			return [0.0, 0.0, 0.0, null, false]
		o.flee = 3.0
	return null


static func _enemies_near(w, o: Dictionary, r: float) -> Array:
	var RW = _rw()
	var fac: String = RW.fac_of(o)
	var out: Array = []
	for e in w.ents:
		if e == o or not _alive(e) or absf(e.pos.x - o.pos.x) > r or absf(e.pos.z - o.pos.z) > r:
			continue
		if not RW.hostile(fac, RW.fac_of(e)) or not RW._target_ok(e):
			continue
		if JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) < r:
			out.append(e)
	return out


## A player that threatens o (hostile and close, not an ally of its race).
static func _player_threat(w, o: Dictionary, r: float):
	var RW = _rw()
	var fac: String = RW.fac_of(o)
	if fac == "colina" or RW._ally_skip(w, o):
		return null
	for q in w.plist():
		if q.alive and JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z) < r:
			return q
	return null


## Melee against creature e (race_wars.gd fight: the duel layer of npc_ai.gd takes it from there).
static func _melee(w, o: Dictionary, e: Dictionary, dt: float, t: float) -> Array:
	o.sgx = false
	return _rw().fight(w, o, e, dt, t)


## Melee against a player: the race's own AI (goblin_ai.gd), as race_wars.gd does for patrols.
static func _vs_player(w, o: Dictionary, dt: float, t: float):
	o.sgx = false
	if Ref.mob(o.kind).has("gob"):
		o.angry = maxf(float(o.angry), 5.0)
		var r = load("res://scripts/sim/goblin_ai.gd").gob_ai(w, o, dt, t, w.is_night())
		if r is Array and r.size() >= 4 and r[3] != null:
			o.pose = 1 if String(o.get("st", "")) == "slam" else (1 if float(o.get("sw", 0.0)) > 0.05 else 0)
			return [r[0], r[1], r[2], r[3], false]
	return null


## Walks o to slot `sl` and then stands facing `hd` (moving with the formation at `fspd`).
static func _to_slot(w, o: Dictionary, sl: Vector2, hd: float, fspd: float, dt: float) -> Array:
	o.sgx = true
	o.sw = maxf(0.0, float(o.get("sw", 0.0)) - dt * 2.2)
	if float(o.sw) <= 0.05:
		o.pose = 2 if bool(o.get("aim", false)) and String(o.get("sgr", "")) in ["arc", "wall", "twr"] else 0
	var pace := _pace(w)
	var spd := float(Ref.mob(o.kind).get("spd", 5.0))
	var v := Vector2(sl.x - o.pos.x, sl.y - o.pos.z)
	var d := v.length()
	_npc()._flags(o)
	if d < 0.35:
		o.face = hd
		if fspd > 0.05:
			return [sin(hd), cos(hd), fspd / pace, null, true]
		return [0.0, 0.0, 0.0, null, true]
	var want := minf(spd * 0.9, fspd / pace + d * 1.6)
	if d < 1.2:
		o.face = hd
	# stuck against a tree or a house: side-step for a moment
	if float(o.get("mv", 0.0)) < 0.25 and d > 1.0:
		o.sgk = float(o.get("sgk", 0.0)) + dt
	else:
		o.sgk = maxf(0.0, float(o.get("sgk", 0.0)) - dt)
	var dir := v / d
	if float(o.get("sgk", 0.0)) > 0.8:
		var s := float(o.get("sdir", 1.0))
		dir = dir.rotated(1.2 * s)
		if float(o.sgk) > 2.2:
			o.sgk = 0.0
			o.sdir = -s
	return [dir.x, dir.y, want, null, d < 1.2]


## Shield-bearer holding the wall: guard up against a near enemy, a shield bash when one is at the shield.
static func _shield_hold(w, o: Dictionary, sl: Vector2, hd: float, fspd: float, dt: float) -> Array:
	var res := _to_slot(w, o, sl, hd, fspd, dt)
	var en := _enemies_near(w, o, 9.0)
	var DA = _da()
	if en.is_empty() and _player_threat(w, o, 9.0) == null:
		DA.idle(o, dt)
		_npc()._flags(o)
		return res
	var m: Dictionary = DA.st(o)
	if not bool(m.g):
		m.g = true
		m.gt = 0.0
	m.gt = float(m.gt) + dt
	m.gh = 99.0
	o.face = hd
	var e = _nearest(o, en, BASH_R + float(o.r))
	o.sgp = float(o.get("sgp", 1.0 + _h(String(o.id), 31))) - dt
	if e != null and float(o.sgp) <= 0:
		o.sgp = 2.2
		_jab(w, o, e, float(o.dm) * 0.6, "sl", 2.0)
	_npc()._flags(o)
	return res


## Spear: pokes over the shields at an enemy in front within POKE_R.
static func _spear_hold(w, o: Dictionary, sl: Vector2, hd: float, fspd: float, dt: float) -> Array:
	var res := _to_slot(w, o, sl, hd, fspd, dt)
	o.sgp = float(o.get("sgp", 0.6 + _h(String(o.id), 33))) - dt
	if float(o.get("wind", 0.0)) > 0:
		o.wind = maxf(0.0, float(o.wind) - dt)
	var best = null
	var bd := POKE_R + float(o.r)
	for e in _enemies_near(w, o, POKE_R + 2.0):
		var dx: float = e.pos.x - o.pos.x
		var dz: float = e.pos.z - o.pos.z
		var d := JS.hypot(dx, dz)
		if d < bd and absf(JS.wrap_a(atan2(dx, dz) - hd)) < 0.8:
			bd = d
			best = e
	if best != null:
		o.face = atan2(best.pos.x - o.pos.x, best.pos.z - o.pos.z)
		if float(o.sgp) <= 0.35 and float(o.get("wind", 0.0)) <= 0 and float(o.sgp) > 0:
			o.wind = float(o.sgp) # telegraph
		if float(o.sgp) <= 0:
			o.sgp = 1.6 + 0.4 * _h(String(o.id), int(w.T * 10))
			_jab(w, o, best, float(o.dm) * 0.95, "pk", 1.2)
	return res


## A thrust / bash from o at e through the target's guard (duel_ai.gd receive for swordsmen).
static func _jab(w, o: Dictionary, e: Dictionary, dmg: float, ty: String, push: float) -> void:
	var DA = _da()
	o.sw = 1.0
	o.pose = 1
	o.wind = 0.0
	var dx: float = e.pos.x - o.pos.x
	var dz: float = e.pos.z - o.pos.z
	var l := maxf(0.01, JS.hypot(dx, dz))
	var res := "hit"
	if DA.owns(e) and not e.get("tame", false):
		res = String(DA.receive(w, e, {"pos": o.pos, "ty": ty, "sd": 1.0, "dmg": dmg}).get("res", "hit"))
	if res == "hit" or res == "break":
		_rw().strike(w, o, e, dmg, dx / l, dz / l)
		e.kx = float(e.kx) + dx / l * push
		e.kz = float(e.kz) + dz / l * push


static func _atk_ai(w, op: Dictionary, o: Dictionary, dt: float, t: float):
	var ph := String(op.ph)
	var F: Dictionary = op.F
	var role := String(o.get("sgr", "swd"))
	var job := String(o.get("sgs", ""))
	var c: Dictionary = w.camps[int(op.to)]
	var hd := float(F.hd)
	var fspd := float(F.spd)
	# a player on top of it: fight him
	var pq = _player_threat(w, o, 3.2 if ph != "march" else 6.0)
	if pq != null and (float(o.get("angry", 0.0)) > 0 or int(o.get("aws", 0)) >= 2) and job != "ram":
		var pr = _vs_player(w, o, dt, t)
		if pr != null:
			return pr
	var sl = op.slots.get(String(o.id))
	if ph == "march" or ph == "deploy":
		if sl == null:
			sl = Vector2(float(F.cx), float(F.cz))
		if job == "ram" and op.ram != null:
			return _ram_ai(w, op, o, dt)
		if ph == "deploy" and role == "shd":
			return _shield_hold(w, o, sl, hd, fspd, dt)
		return _to_slot(w, o, sl, hd, fspd, dt)
	# jobs
	match job:
		"ram":
			if op.ram != null:
				return _ram_ai(w, op, o, dt)
		"msh":
			if op.ram != null:
				var ram: Dictionary = op.ram
				var k := (ram.esc as Array).find(String(o.id))
				var p := Vector2(float(ram.x), float(ram.z)) + Fm.rot(-1.7 if k == 0 else 1.7, RAM_LEN * 0.5 + 0.2, float(ram.hd))
				return _shield_hold(w, o, p, float(ram.hd), 0.0, dt)
		"ramp", "rsh":
			var rp = _ramp_by(w, String(op.rp))
			if rp != null:
				var a := float(rp.a)
				var face := atan2(-sin(a), -cos(a))
				if job == "rsh":
					var p2 := ramp_foot(c, rp, false, -ramp_len(c).x * float(rp.prog) * 0.7 - 0.4)
					return _shield_hold(w, o, p2, face, 0.0, dt)
				var res := _to_slot(w, o, _ramp_slot(c, rp, o), face, 0.0, dt)
				if Vector2(o.pos.x, o.pos.z).distance_to(_ramp_slot(c, rp, o)) < 1.6:
					o.face = face
					if fmod(w.T + _h(String(o.id), 5), 0.9) < dt:
						o.sw = 1.0
						o.pose = 1
						if _rw().near_player(w, o.pos.x, o.pos.z, 50.0):
							w.fx({"k": "burst", "p": o.pos + Vector3(sin(face) * 0.8, 0.2, cos(face) * 0.8), "c": "#7a6a4a"})
				return res
		"axe":
			if int(op.axe) >= 0:
				var hp := _axe_slot(c, op, o)
				var a2 := seg_angle(c, int(op.axe))
				var res2 := _to_slot(w, o, hp, atan2(-sin(a2), -cos(a2)), 0.0, dt)
				return res2
		"snk":
			var gp := gate_point(c) + (op.u as Vector2) * 0.9
			var res3 := _to_slot(w, o, gp, atan2(-(op.u as Vector2).x, -(op.u as Vector2).y), 0.0, dt)
			if Vector2(o.pos.x, o.pos.z).distance_to(gp) > 1.8:
				res3[2] = float(res3[2]) * 1.15 # a quick, low run
			return res3
	if sl == null:
		sl = Vector2(float(F.cx), float(F.cz))
	if ph == "storm" and role != "arc" and role != "mag":
		# release: through the entry and into the defenders
		var e = _rw().enemy_for(w, o, dt, 70.0, Vector3(float(c.x), o.pos.y, float(c.z)))
		if e != null:
			var dd := JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z)
			if role == "shd" and dd > 6.0 and not (op.entry as Array).is_empty():
				var e0: Vector2 = op.entry[0]
				if Vector2(o.pos.x, o.pos.z).distance_to(e0) > 3.0 and float(op.t) < 10.0:
					return _shield_hold(w, o, sl, hd, fspd, dt)
			return _melee(w, o, e, dt, t)
		if not (op.entry as Array).is_empty():
			var e1: Vector2 = op.entry[0]
			return _to_slot(w, o, e1 + Vector2(sin(hd), cos(hd)) * 6.0, hd, 0.0, dt)
		return _to_slot(w, o, Vector2(float(c.x), float(c.z)), hd, 0.0, dt)
	# holding the line (advance / siege) and the archers in the storm
	var en := _enemies_near(w, o, RELEASE_R + 2.0)
	if role in ["swd", "cap", "eng", "jav"]:
		var e2 = _nearest(o, en, RELEASE_R)
		if e2 != null:
			return _melee(w, o, e2, dt, t)
	elif role in ["arc", "mag"]:
		var e3 = _nearest(o, en, 2.2)
		if e3 != null:
			return _melee(w, o, e3, dt, t)
	if role == "shd":
		return _shield_hold(w, o, sl, hd, fspd, dt)
	if role == "spr":
		return _spear_hold(w, o, sl, hd, fspd, dt)
	if role == "arc":
		var res4 := _to_slot(w, o, sl, hd, fspd, dt)
		if (op.lt as Array).size() > 0 and float(o.get("sw", 0.0)) > 0.3:
			res4[4] = true
		return res4
	return _to_slot(w, o, sl, hd, fspd, dt)


static func _ramp_by(w, id: String):
	if id == "":
		return null
	for rp in st(w).ramps:
		if String(rp.id) == id:
			return rp
	return null


static func _ram_ai(w, op: Dictionary, o: Dictionary, dt: float) -> Array:
	var ram: Dictionary = op.ram
	var k := (ram.crew as Array).find(String(o.id))
	if k < 0:
		o.sgs = ""
		return _to_slot(w, o, Vector2(o.pos.x, o.pos.z), float(op.F.hd), 0.0, dt)
	var sl := ram_slot(ram, k)
	var hd := float(ram.hd)
	var moving: bool = String(ram.st) == "move" and String(op.ph) in ["siege", "storm"]
	var res := _to_slot(w, o, sl, hd, RAM_SPD * _pace(w) if moving else 0.0, dt)
	o.face = hd + (0.5 if k % 2 == 0 else -0.5) * 0.0
	if String(ram.st) == "hit":
		var sw := ram_swing(ram)
		o.pose = 1 if sw > 0.62 and sw < 0.86 else 0
	return res


static func _def_ai(w, op: Dictionary, o: Dictionary, dt: float, t: float):
	var role := String(o.get("sgr", ""))
	var sl = op.dslots.get(String(o.id))
	if role == "twr": # tower archers stay perched; their shots are the volleys
		o.sgx = true
		_npc()._flags(o)
		return [0.0, 0.0, 0.0, null, (op.ldt as Array).size() > 0]
	var dF = op.dF
	var hd := float(dF.hd) if dF != null else 0.0
	var en := _enemies_near(w, o, 8.0)
	var rel := 4.5 if role in ["shd", "spr"] else (2.4 if role in ["wall", "hall"] else RELEASE_R)
	var e = _nearest(o, en, rel)
	if e != null and not (role == "hall" and bool(o.get("king", false)) and JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) > 3.0):
		return _melee(w, o, e, dt, t)
	var pq = _player_threat(w, o, 3.0)
	if pq != null and (float(o.get("angry", 0.0)) > 0 or int(o.get("aws", 0)) >= 2):
		var pr = _vs_player(w, o, dt, t)
		if pr != null:
			return pr
	if sl == null:
		return null
	var c: Dictionary = w.camps[int(op.to)]
	match role:
		"shd":
			return _shield_hold(w, o, sl, hd, 0.0, dt)
		"spr":
			return _spear_hold(w, o, sl, hd, 0.0, dt)
		"wall":
			var out := atan2(sl.x - float(c.x), sl.y - float(c.z))
			var res := _to_slot(w, o, sl, out, 0.0, dt)
			return res
		"hall":
			var ctr := center(c)
			return _to_slot(w, o, sl, atan2(ctr.x - sl.x, ctr.y - sl.y), 0.0, dt)
	return _to_slot(w, o, sl, hd, 0.0, dt)


static func _release_defenders(w, op: Dictionary) -> void:
	for e in w.ents:
		if String(e.get("sg", "")) == String(op.id) and bool(e.get("sgd", false)):
			_clear_unit(e)
			e.erase("sgd")


# ======================================================================= home garrison while the band is out
## Posture of a calm home garrison whose band is out: shields and swords in a line inside the gate, archers
## behind the wall near it, the leader at his hall with the shamans beside him.
static func _home_tick(w, S: Dictionary) -> void:
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		if not bool(c.get("pop", false)) or not army_out(w, i) or _op_on(w, i) != null:
			continue
		var calm := float(c.get("alarm", 0.0)) < 1.0
		for e in w.ents:
			if not _alive(e) or e.get("camp") == null or int(e.camp) != i or e.has("rwp") or e.has("sg"):
				continue
			if e.get("perch") != null:
				continue
			if not calm or float(e.get("sghc", -1e9)) > w.T:
				if e.has("sgh"):
					e.erase("sgh")
					if String(e.get("rwd", "")) == "sgh":
						e.erase("rwd")
				continue
			if not e.has("sgh"):
				e.sgh = i
				if not e.has("rwd"):
					e.rwd = "sgh"
	# leave the posture where the band came back (or the camp emptied)
	for e in w.ents:
		if e.has("sgh"):
			var i2 := int(e.sgh)
			if i2 < 0 or i2 >= w.camps.size() or not army_out(w, i2) or _op_on(w, i2) != null:
				e.erase("sgh")
				if String(e.get("rwd", "")) == "sgh":
					e.erase("rwd")


static func _op_on(w, i: int):
	for op in st(w).ops.values():
		if int(op.to) == i:
			return op
	return null


static func home_slot(w, o: Dictionary) -> Array:
	var i := int(o.sgh)
	var c: Dictionary = w.camps[i]
	var ctr := center(c)
	var u := gate_dir(c)
	var R := float(c.get("R", 20.0))
	var role: String = _npc().role(String(o.kind))
	var k := int(_h(String(o.id), 41) * 8.0)
	var v := Vector2(-u.y, u.x)
	if bool(o.get("king", false)):
		var hall = c.get("hall")
		var hp := ctr if hall == null else Vector2(float(hall.x), float(hall.z))
		return [hp, atan2(ctr.x - hp.x, ctr.y - hp.y)]
	if role == "cha":
		var hall2 = c.get("hall")
		var hp2 := ctr if hall2 == null else Vector2(float(hall2.x), float(hall2.z))
		var dirh := (ctr - hp2).normalized() if ctr.distance_to(hp2) > 0.5 else Vector2(0, 1)
		var side := 1.0 if k % 2 == 0 else -1.0
		return [hp2 + dirh * 1.8 + Vector2(-dirh.y, dirh.x) * side * 1.6, atan2(dirh.x, dirh.y)]
	if role == "arq":
		var ang := float(c.get("ga", 0.0)) + (0.3 if k % 2 == 0 else -0.3) + 0.08 * float(k / 2)
		var p := ctr + Vector2(sin(ang), cos(ang)) * (R - 2.3)
		return [p, ang]
	if role == "esc":
		return [gate_point(c) - u * 4.0 + v * (float(k % 4) - 1.5) * 1.5, atan2(u.x, u.y)]
	return [gate_point(c) - u * 5.6 + v * (float(k % 4) - 1.5) * 1.5, atan2(u.x, u.y)]


static func _home_ai(w, o: Dictionary, dt: float):
	var i := int(o.sgh)
	if i < 0 or i >= w.camps.size():
		o.erase("sgh")
		return null
	var c: Dictionary = w.camps[i]
	var threat: bool = float(o.get("angry", 0.0)) > 0.5 or int(o.get("aws", 0)) >= 2 or float(c.get("alarm", 0.0)) >= 1.0 \
		or not _enemies_near(w, o, 25.0).is_empty()
	if threat:
		o.erase("sgh")
		if String(o.get("rwd", "")) == "sgh":
			o.erase("rwd")
		o.sghc = w.T + 20.0
		return null
	var hs := home_slot(w, o)
	var res := _to_slot(w, o, hs[0], float(hs[1]), 0.0, dt)
	res[2] = minf(float(res[2]), 2.6)
	if _npc().role(String(o.kind)) == "esc":
		_da().idle(o, dt)
	return res


# ======================================================================= tick (world.gd)
static func safe_tick(w, dt: float) -> void:
	if w.camps.is_empty():
		return
	var S := st(w)
	if bool(S.off):
		return
	if bool(S.busy):
		S.fail = int(S.fail) + 1
		if int(S.fail) >= MAX_FAIL:
			S.off = true
			push_warning("siege: disabled after repeated errors")
			return
	S.busy = true
	tick(w, dt)
	S.busy = false


static func tick(w, dt: float) -> void:
	var S := st(w)
	_fly_tick(w, S, dt)
	if not Coop.auth(w):
		return
	# ops whose raid is gone (conquered, resolved far away, dematerialised)
	var raids := {}
	for r in _rw().st(w).raids:
		raids[String(r.id)] = r
	for id in (S.ops.keys() as Array).duplicate():
		var r = raids.get(id)
		if r == null or not bool(r.get("phys", false)):
			var op: Dictionary = S.ops[id]
			if op.ram != null and String(op.ph) != "rout":
				pass
			_release_defenders(w, op)
			_drop(w, op)
	if not w.P.adm.noai:
		_home_tick(w, S)
	_repairs(w, S, dt)
	net_tick(w, S)


## Owners mend walls and gates after the fighting; assault ramps are torn down.
static func _repairs(w, S: Dictionary, dt: float) -> void:
	for key in (S.walls.keys() as Array).duplicate():
		var i := int(key)
		if i < 0 or i >= w.camps.size():
			S.walls.erase(key)
			continue
		if _op_on(w, i) != null:
			continue
		var rec: Dictionary = S.walls[key]
		if w.T - float(rec.q) < REPAIR_DELAY:
			continue
		var c: Dictionary = w.camps[i]
		var m := mat(c)
		var full := true
		var changed := false
		for k in NSEG:
			var hp := float(rec.s[k])
			if hp < float(m[1]):
				full = false
				var nh := minf(float(m[1]), hp + float(m[1]) * REPAIR_RATE * dt)
				if stage(hp, float(m[1])) != stage(nh, float(m[1])):
					changed = true
				rec.s[k] = nh
				if (rec.br as Array).has(k) and nh >= float(m[1]) * 0.5:
					rec.br.erase(k)
					_apply_cols(w, i)
					changed = true
		if float(rec.g) < float(m[2]):
			full = false
			var ng := minf(float(m[2]), float(rec.g) + float(m[2]) * REPAIR_RATE * dt)
			if stage(float(rec.g), float(m[2])) != stage(ng, float(m[2])):
				changed = true
			rec.g = ng
		if bool(c.get("gbrk", false)) and (float(rec.g) >= float(m[2]) * 0.5 or bool(rec.open)):
			c.gbrk = false
			rec.open = false
			changed = true
		if changed:
			_bump(S)
		if full and not bool(c.get("gbrk", false)):
			S.walls.erase(key)
			_bump(S)
	for rp in (S.ramps as Array).duplicate():
		var i2 := int(rp.ci)
		if _op_on(w, i2) == null and w.T - float(rp.t) > RAMP_CLEAR:
			remove_ramp(w, rp, "")


# ======================================================================= players (combat.gd melee_hit hook)
## A player's blow from `o` facing `f` with reach / arc: the ram and the ramps take it. Returns how many works
## it reached (host applies the damage; clients only see the sparks).
static func player_melee(w, o: Vector3, f: float, reach: float, arc: float, dmg: float) -> int:
	var S := st(w)
	var n := 0
	var hit := func(p: Vector2, r: float) -> bool:
		var dx := p.x - o.x
		var dz := p.y - o.z
		var d := JS.hypot(dx, dz) - r
		if d > reach:
			return false
		return JS.hypot(dx, dz) < 0.8 + r or absf(JS.wrap_a(atan2(dx, dz) - f)) <= arc + 0.3
	for op in S.ops.values():
		var ram = op.ram
		if ram == null or String(ram.st) == "wreck" or String(ram.st) == "done":
			continue
		var hd := float(ram.hd)
		var best := false
		for k in [-1.6, 0.0, 1.6]:
			if hit.call(Vector2(float(ram.x), float(ram.z)) + Vector2(sin(hd), cos(hd)) * k, 0.8):
				best = true
		if best:
			n += 1
			var y := Terrain.ground(float(ram.x), float(ram.z)) + 1.0
			w.fx({"k": "burst", "p": Vector3(float(ram.x), y, float(ram.z)), "c": "#8a6a4a"})
			if Coop.auth(w):
				ram.hp = float(ram.hp) - dmg
				_bump(S)
				if float(ram.hp) <= 0:
					ram.st = "wreck"
					w.fx({"k": "die", "p": Vector3(float(ram.x), y, float(ram.z)), "c": "#6a4a2a"})
					w.msg("¡Has destrozado el ariete!")
					for o2 in w.ents:
						if String(o2.get("sg", "")) == String(op.id) and String(o2.get("sgs", "")) in ["ram", "msh"]:
							o2.sgs = ""
	for rp in (S.ramps as Array).duplicate():
		if int(rp.ci) < 0 or int(rp.ci) >= w.camps.size():
			continue
		var c: Dictionary = w.camps[int(rp.ci)]
		var a := float(rp.a)
		var u := Vector2(sin(a), cos(a))
		var L := ramp_len(c)
		var W := _ramp_wall_point(c, rp)
		var reached := false
		var steps := 5
		for s in steps:
			var p := W + u * (0.9 + L.x * float(rp.prog) * (float(s) / float(steps - 1)))
			if hit.call(p, RAMP_W * 0.5):
				reached = true
		if reached:
			n += 1
			if Coop.auth(w):
				damage_ramp(w, rp, dmg * (1.0 if not bool(rp.done) else 0.5))
	for i in w.camps.size():
		var c: Dictionary = w.camps[i]
		for k in NSEG:
			if breached(w, i, k):
				continue
			var p := seg_point(c, k)
			if not hit.call(p, 1.2):
				continue
			n += 1
			var y := Terrain.ground(p.x, p.y) + 1.2
			w.fx({"k": "burst", "p": Vector3(p.x, y, p.y), "c": "#b0a08a"})
			if Coop.auth(w):
				damage_seg(w, i, k, dmg)
	return n


# ======================================================================= abstract hook (race_wars.gd resolve)
## A far raid was settled: the gate and one wall segment show it (no breach unless it was won). No RNG draws.
static func on_resolve(w, r: Dictionary, win: bool) -> void:
	var i := int(r.get("to", -1))
	if i < 0 or i >= w.camps.size():
		return
	var c: Dictionary = w.camps[i]
	var m := mat(c)
	var rec := wall(w, i)
	rec.q = w.T
	var k := 1 + int(_h(String(r.get("id", "r")), 77) * float(NSEG - 1))
	rec.s[k] = maxf(1.0, float(rec.s[k]) - float(m[1]) * 0.5)
	if win:
		rec.g = 0.0
		c.gbrk = true
		rec.open = false
		for g in c.get("gcols", []):
			g.off = true
	else:
		rec.g = maxf(1.0, float(rec.g) - float(m[2]) * 0.6)
	_bump(st(w))


# ======================================================================= saves / co-op
## Only damaged walls and standing ramps ({} when there is nothing: the save stays as before).
static func save_data(w):
	var S := st(w)
	var walls := {}
	for key in S.walls:
		var rec: Dictionary = S.walls[key]
		var s: Array = []
		for v in rec.s:
			s.append(snappedf(float(v), 0.1))
		walls[key] = {"s": s, "g": snappedf(float(rec.g), 0.1), "o": bool(rec.open), "br": (rec.br as Array).duplicate()}
	var ramps: Array = []
	for rp in S.ramps:
		ramps.append({"ci": int(rp.ci), "a": snappedf(float(rp.a), 0.0001), "p": snappedf(float(rp.prog), 0.001), "hp": snappedf(float(rp.hp), 0.1),
			"d": bool(rp.done)})
	if walls.is_empty() and ramps.is_empty():
		return null
	return {"v": 1, "walls": walls, "ramps": ramps}


## Tolerant: bad camps, sizes and types are skipped.
static func load_data(w, d) -> void:
	if not (d is Dictionary):
		return
	var S := st(w)
	var ws = d.get("walls")
	if ws is Dictionary:
		for key in ws:
			var i := int(key) if String(key).is_valid_int() else -1
			var x = ws[key]
			if i < 0 or i >= w.camps.size() or not (x is Dictionary):
				continue
			var c: Dictionary = w.camps[i]
			var m := mat(c)
			var rec := wall(w, i)
			var s = x.get("s")
			if s is Array:
				for k in mini(s.size(), NSEG):
					if s[k] is float or s[k] is int:
						rec.s[k] = clampf(float(s[k]), 0.0, float(m[1]))
			if x.get("g") is float or x.get("g") is int:
				rec.g = clampf(float(x.g), 0.0, float(m[2]))
			rec.open = bool(x.get("o", false))
			rec.q = w.T
			rec.br = []
			for k in NSEG:
				if float(rec.s[k]) <= 0.0:
					rec.br.append(k)
			if float(rec.g) <= 0.0 or bool(rec.open):
				c.gbrk = true
				for g in c.get("gcols", []):
					g.off = true
			_apply_cols(w, i)
	var rs = d.get("ramps")
	if rs is Array:
		for x in rs:
			if not (x is Dictionary):
				continue
			var i2 := int(x.get("ci", -1)) if (x.get("ci") is float or x.get("ci") is int) else -1
			if i2 < 0 or i2 >= w.camps.size() or not (x.get("a") is float or x.get("a") is int):
				continue
			var rp := new_ramp(w, i2, float(x.a))
			rp.prog = clampf(float(x.get("p", 0.0)) if (x.get("p") is float or x.get("p") is int) else 0.0, 0.0, 1.0)
			rp.hp = clampf(float(x.get("hp", RAMP_HP)) if (x.get("hp") is float or x.get("hp") is int) else RAMP_HP, 1.0, RAMP_DONE_HP)
			rp.t = w.T
			if bool(x.get("d", false)) or float(rp.prog) >= 1.0:
				finish_ramp(w, rp)
	_bump(S)


## Clients: damaged walls [segments…, gate, open], ramps [ci, a, prog, hp, done], rams [x, z, hd, hp, st, swing],
## new projectiles since the last message (drawn, never hit anything on a client).
static func snapshot(w) -> Dictionary:
	var S := st(w)
	var walls := {}
	for key in S.walls:
		var rec: Dictionary = S.walls[key]
		var a: Array = []
		for v in rec.s:
			a.append(roundi(float(v)))
		a.append(roundi(float(rec.g)))
		a.append(1 if bool(rec.open) else 0)
		walls[key] = a
	var ramps: Array = []
	for rp in S.ramps:
		ramps.append([int(rp.ci), snappedf(float(rp.a), 0.0001), snappedf(float(rp.prog), 0.01), roundi(float(rp.hp)), 1 if bool(rp.done) else 0])
	var rams: Array = []
	for op in S.ops.values():
		var ram = op.ram
		if ram != null:
			rams.append([snappedf(float(ram.x), 0.01), snappedf(float(ram.z), 0.01), snappedf(float(ram.hd), 0.001), roundi(float(ram.hp)),
				String(ram.st), snappedf(ram_swing(ram), 0.01), int(op.to)])
	var nv: Array = (S.nv as Array).duplicate()
	S.nv = []
	return {"t": "sg", "w": walls, "rp": ramps, "ram": rams, "nv": nv}


static func net_tick(w, S: Dictionary) -> void:
	var cn = Coop.of(w)
	if cn == null or cn.role() != "host":
		S.nv = []
		return
	var now := float(Time.get_ticks_msec())
	var last: float = float(w.get_meta("sg_sent_t", -1e9))
	var changed: bool = int(S.rev) != int(w.get_meta("sg_sent_rev", -1)) or not (S.nv as Array).is_empty() or not S.ops.is_empty()
	var any: bool = not S.walls.is_empty() or not S.ramps.is_empty() or not S.ops.is_empty()
	if (changed and now - last >= 250.0) or (any and now - last >= 2000.0):
		w.set_meta("sg_sent_t", now)
		w.set_meta("sg_sent_rev", int(S.rev))
		cn.bcast(snapshot(w))


## coop.gd 't':'sg' (host → clients). Collision follows (breaches, ramps), so client players can use them.
static func on_msg(w, m: Dictionary, _from: String, cn) -> void:
	if cn != null and cn.role() == "host":
		return
	var S := st(w)
	var ws = m.get("w")
	var seen := {}
	if ws is Dictionary:
		for key in ws:
			var i := int(key) if String(key).is_valid_int() else -1
			var a = ws[key]
			if i < 0 or i >= w.camps.size() or not (a is Array) or a.size() < NSEG + 2:
				continue
			seen[str(i)] = true
			var rec := wall(w, i)
			var br: Array = []
			for k in NSEG:
				rec.s[k] = float(a[k])
				if float(a[k]) <= 0.0:
					br.append(k)
			rec.br = br
			rec.g = float(a[NSEG])
			rec.open = int(a[NSEG + 1]) == 1
			var c: Dictionary = w.camps[i]
			c.gbrk = float(rec.g) <= 0.0 or bool(rec.open)
			_apply_cols(w, i)
	for key in (S.walls.keys() as Array).duplicate():
		if not seen.has(key):
			S.walls.erase(key)
			var i3 := int(key)
			if i3 >= 0 and i3 < w.camps.size():
				w.camps[i3].gbrk = false
				_apply_cols(w, i3)
	var rs = m.get("rp")
	if rs is Array:
		var keep: Array = []
		for x in rs:
			if not (x is Array) or x.size() < 5:
				continue
			var i2 := int(x[0])
			if i2 < 0 or i2 >= w.camps.size():
				continue
			var rp = ramp_of(w, i2)
			if rp == null:
				rp = new_ramp(w, i2, float(x[1]))
			rp.prog = float(x[2])
			rp.hp = float(x[3])
			if int(x[4]) == 1 and not bool(rp.done):
				finish_ramp(w, rp)
			keep.append(rp)
		for rp2 in (S.ramps as Array).duplicate():
			if not keep.has(rp2):
				remove_ramp(w, rp2, "")
	var rams = m.get("ram")
	S.net_rams = rams if rams is Array else []
	var nv = m.get("nv")
	if nv is Array:
		for x in nv:
			if x is Array and x.size() >= 7:
				S.fly.append({"id": "net", "k": str(x[0]), "p": Vector3(float(x[1]), float(x[2]), float(x[3])),
					"v": Vector3(float(x[4]), float(x[5]), float(x[6])), "t": 0.0, "vis": true, "dmg": 0.0, "fac": "", "own": ""})
	_bump(S)


## Rams to draw: the host's ops, or the last snapshot on a client. [{x, z, hd, hp, st, sw}]
static func rams(w) -> Array:
	var S := st(w)
	var out: Array = []
	if Coop.auth(w):
		for op in S.ops.values():
			var ram = op.ram
			if ram != null:
				out.append({"x": float(ram.x), "z": float(ram.z), "hd": float(ram.hd), "hp": float(ram.hp), "st": String(ram.st), "sw": ram_swing(ram)})
	else:
		for x in S.get("net_rams", []):
			if x is Array and x.size() >= 6:
				out.append({"x": float(x[0]), "z": float(x[1]), "hd": float(x[2]), "hp": float(x[3]), "st": str(x[4]), "sw": float(x[5])})
	return out
