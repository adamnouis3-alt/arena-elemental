## Air vs ground (user report: "invisible walls in the sky" over camps and the Salón de la Colina; "enemies hit
## me from the ground while I fly"). Colliders have a height span (collision.gd add_col: y0..y1): a flying
## player passes over camps, huts, palisades, settlements and the hill town, while walking still collides.
## Melee / bites / pounces / slams need vertical reach (reach.gd); archers still shoot; perception loses a
## high, far flyer (npc_ai.gd); tactics marks an unreachable flyer (tactics.gd).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const T := preload("res://scripts/world/terrain.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Tactics := preload("res://scripts/sim/tactics.gd")
const Reach := preload("res://scripts/sim/reach.gd")
const Aff := preload("res://scripts/sim/afflictions.gd")

const DT := 1.0 / 60.0

var w = null


func run(h) -> void:
	w = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w)
	Landmarks.place(w)
	w.spawning = false
	w.P.adm.noai = true
	_fly_over(h)
	_walk_into(h)
	_flat_spot(h)
	if spot != Vector2.INF:
		_reach_rules(h)
		_melee_vs_flyer(h)
		_archers(h)
		_perception(h)
		_tactics(h)
		_pounce_and_slam(h)
	h.finished = true


## Flies the player horizontally from `a` to `b` at `alt` metres above the highest ground on the way.
## Returns the fraction of the path covered after enough time to cross it twice.
func _fly(a: Vector2, b: Vector2, alt: float) -> float:
	var P = w.P
	var hi := -1e9
	for k in 41:
		var q := a.lerp(b, k / 40.0)
		hi = maxf(hi, w.ground_at(q.x, q.y, 1e4))
	var y := hi + alt
	PlayerSim._last_space = -1e9
	P.dead = 0.0
	P.mount = null
	P.mantle = null
	P.pos = Vector3(a.x, y, a.y)
	P.vel = Vector3.ZERO
	P.fly = true
	P.on_ground = false
	P.yaw = atan2(b.x - a.x, b.y - a.y)
	P.pitch = 0.18 # pitch - .18 = 0: level flight
	w.playing = true
	w.input.fw = 1.0
	var L := a.distance_to(b)
	var steps := int(L / 12.0 * 2.0 / DT) + 60
	for i in steps:
		P.mp = 100.0
		P.pos.y = y
		P.vel.y = 0.0
		PlayerSim.update_player(w, DT, w.T)
		if Vector2(P.pos.x, P.pos.z).distance_to(a) >= L:
			break
	w.input.fw = 0.0
	P.fly = false
	return clampf(Vector2(P.pos.x, P.pos.z).distance_to(a) / L, 0.0, 1.0)


func _sites() -> Array:
	var out: Array = []
	for c in w.camps:
		out.append({"n": String(c.n) + (" (" + String(c.civ) + ")" if c.has("civ") else ""), "x": float(c.x), "z": float(c.z), "r": float(c.R) + 12.0})
	var L: Dictionary = Landmarks.town(w)
	if not L.is_empty():
		out.append({"n": String(L.n), "x": float(L.x), "z": float(L.z), "r": float(L.r) + 15.0})
	var Tw: Dictionary = Landmarks.tower(w)
	if not Tw.is_empty():
		out.append({"n": String(Tw.n), "x": float(Tw.x), "z": float(Tw.z), "r": float(Tw.r) + 15.0, "tall": true})
	return out


func _fly_over(h) -> void:
	var sites := _sites()
	h.ok(sites.size() >= 5, "found camps, settlements and the town (%d)" % sites.size())
	var has_civ := false
	for c in w.camps:
		has_civ = has_civ or c.has("civ")
	h.ok(has_civ, "race settlements generated")
	for S in sites:
		if S.get("tall", false):
			continue # the Torre Oscura is a real 60 m+ mass; not part of the report
		var c := Vector2(S.x, S.z)
		for k in 4:
			var ang := k * PI / 4.0 + 0.3
			var d := Vector2(sin(ang), cos(ang)) * float(S.r)
			for alt in [30.0, 60.0]:
				var f := _fly(c - d, c + d, alt)
				h.ok(f > 0.99, "%s: flying at %d m across (heading %d) is not blocked (%.0f %%)" % [S.n, int(alt), k, f * 100.0])


## The same obstacles still block on foot: every palisade / hut / wall circle stops a walker at its base.
func _walk_into(h) -> void:
	var cols = w.cols
	var tested := 0
	var still := 0
	var over := 0
	for S in _sites():
		var c := Vector2(S.x, S.z)
		for o in cols.near_cols(c.x, c.y) + cols.near_cols(c.x + 8, c.y) + cols.near_cols(c.x - 8, c.y) + cols.near_cols(c.x, c.y + 8) + cols.near_cols(c.x, c.y - 8):
			if o.off or o.nb:
				continue
			tested += 1
			var top: float = cols.col_top(o)
			# feet on the ground (or on the floor it stands by), walking in: blocked as before
			var px := float(o.x) + float(o.r) * 0.5
			var g: float = T.ground(px, float(o.z))
			var fl: float = w.ground_at(px, float(o.z), top)
			if cols.blocked(px, float(o.z), 0.38, g, 1.8) and cols.blocked(px, float(o.z), 0.38, minf(fl, top - 0.5), 1.8):
				still += 1
			if not cols.spans(o, top + 30.0, 1.8) and not cols.spans(o, maxf(top, g) + 30.0, 1.8):
				over += 1
	h.ok(tested > 50, "collider sample around the sites (%d)" % tested)
	h.eq(still, tested, "on foot every collider still pushes the walker out")
	h.eq(over, tested, "30 m above its top no collider pushes")
	# a real walk: from outside a goblin camp's palisade straight at it
	var C = null
	for c in w.camps:
		if not c.has("civ"):
			C = c
			break
	if C != null:
		var ga: float = float(C.ga) + PI * 0.5 # away from the gate
		var cc := Vector2(float(C.x), float(C.z))
		var dir := Vector2(sin(ga), cos(ga))
		var a: Vector2 = cc + dir * (float(C.R) + 6.0)
		var P = w.P
		P.fly = false
		P.pos = Vector3(a.x, w.ground_at(a.x, a.y, 1e4), a.y)
		P.vel = Vector3.ZERO
		P.on_ground = true
		P.yaw = atan2(-dir.x, -dir.y)
		w.input.fw = 1.0
		for i in 240:
			P.st = 100.0
			PlayerSim.update_player(w, DT, w.T)
		w.input.fw = 0.0
		var d := Vector2(P.pos.x, P.pos.z).distance_to(cc)
		h.ok(d > float(C.R) - 0.3, "walking into the goblin palisade is still blocked (%.1f m from the centre, R %.0f)" % [d, float(C.R)])


# ======================================================================= combat vs a flyer
var spot := Vector2.INF


func _flat_spot(h) -> void:
	for i in 4000:
		var a := i * 0.37
		var r := 60.0 + i * 0.35
		var x := sin(a) * r
		var z := cos(a) * r
		if absf(x) > T.HALF - 80 or absf(z) > T.HALF - 80:
			continue
		if T.biome(x, z) != "pradera" or T.slope_at(x, z) > 0.2 or T.ground(x, z) < 1.0:
			continue
		var ok := true
		for k in 12:
			var px := x + sin(k * 0.524) * 22
			var pz := z + cos(k * 0.524) * 22
			if T.slope_at(px, pz) > 0.3 or T.ground(px, pz) < 1.0 or absf(T.ground(px, pz) - T.ground(x, z)) > 3.0:
				ok = false
		if ok:
			spot = Vector2(x, z)
			return
	h.ok(false, "found a flat meadow spot")


func _world() -> Object:
	var cw = World.new()
	cw.spawning = false
	cw.day_t = 0.5
	cw.mob_pace = 1.0
	cw.P.pos = Vector3(spot.x, T.ground(spot.x, spot.y), spot.y)
	cw.P.food = 80.0
	cw.P.water = 80.0
	cw.set("_camps", null)
	return cw


func _mob(cw, kind: String, d: float, a: float = 0.0) -> Dictionary:
	var x: float = cw.P.pos.x + sin(a) * d
	var z: float = cw.P.pos.z + cos(a) * d
	var o: Dictionary = Mobs.mk_mob(cw, kind, x, z, null, {"lvl": 5, "rar": 0})
	o.rot_y = atan2(cw.P.pos.x - x, cw.P.pos.z - z)
	o.wt = 1000.0
	o.wmove = false
	return o


func _alert(o: Dictionary) -> void:
	o.aw = 1.5
	o.aws = 2
	o.angry = 5.0


## Simulates n frames with the player hovering `alt` m over the ground at its spot (alt 0: standing).
## Returns the damage taken (hp refilled every frame).
func _hover(cw, n: int, alt: float) -> float:
	var P = cw.P
	var lost := 0.0
	for i in n:
		if alt > 0:
			P.fly = true
			P.on_ground = false
			P.mp = 100.0
			P.pos.y = T.ground(P.pos.x, P.pos.z) + alt
			P.vel = Vector3.ZERO
		P.hp = P.mhp()
		cw.sim(DT)
		lost += maxf(0.0, float(P.mhp()) - float(P.hp))
		P.hp = P.mhp()
		P.dead = 0.0
	return lost


func _reach_rules(h) -> void:
	var g := T.ground(spot.x, spot.y)
	var wolf := {"pos": Vector3(0, g, 0), "cy": 0.5, "kind": "lobo"}
	var man := {"pos": Vector3(0, g, 0), "cy": 1.0, "kind": "orco"}
	var titan := {"pos": Vector3(0, g, 0), "cy": 4.6, "kind": "titan"}
	for a in [wolf, man]:
		h.ok(Reach.vertical_ok(a, Vector3(0, g + 1.0, 0)), "%s reaches a jumping player (1 m)" % a.kind)
		h.ok(not Reach.vertical_ok(a, Vector3(0, g + 6.0, 0)), "%s cannot reach a player 6 m up" % a.kind)
	h.ok(Reach.vertical_ok(titan, Vector3(0, g + 6.0, 0)), "a titan reaches 6 m up")
	h.ok(not Reach.vertical_ok(titan, Vector3(0, g + 20.0, 0)), "but not 20 m up")
	h.ok(Reach.aoe_ok(Vector3(0, g, 0), Vector3(0, g + 0.5, 0)), "a slam hits someone on the ground")
	h.ok(not Reach.aoe_ok(Vector3(0, g, 0), Vector3(0, g + 20.0, 0)), "a slam does not hit someone 20 m up")
	h.ok(Reach.sight_dist(Vector3.ZERO, Vector3(0, 30, 10)) > 60.0, "a flyer 30 m up and 10 m away is out of sight range")
	h.ok(Reach.sight_dist(Vector3.ZERO, Vector3(0, 4, 6)) < 20.0, "a flyer 4 m up and 6 m away is in sight range")


## Swordsmen (duel_ai.gd), wolves (wildlife.gd) and plain bites (mobs.gd) on a flyer 6.5 m up: no damage.
## The same creature on the ground does hurt (control).
func _melee_vs_flyer(h) -> void:
	for kind in ["orco", "lobo", "arana"]:
		for alt in [0.0, 3.6, 6.5]:
			var cw = _world()
			cw.P.hp = 1e6
			var o := _mob(cw, kind, 1.6)
			_alert(o)
			if kind != "orco":
				o.erase("aws")
				o.erase("aw")
			var lost := _hover(cw, 600, alt)
			if alt == 0.0:
				h.ok(lost > 0.0, "%s on the ground: hits the player (%.0f)" % [kind, lost])
			else:
				h.eq(lost, 0.0, "%s cannot hit a player flying %.1f m up" % [kind, alt])
				h.ok(Vector2(o.pos.x, o.pos.z).distance_to(Vector2(cw.P.pos.x, cw.P.pos.z)) < 40.0, "%s stays around (no crash)" % kind)


## Archers still shoot a flyer within range (3D): hovering 8 m up, 10 m away.
func _archers(h) -> void:
	var cw = _world()
	cw.set("_camps", load("res://scripts/sim/camps.gd")) # arrows fly (camps.gd update_arrows)
	cw.P.hp = 1e6
	var o := _mob(cw, "gob_arq", 10.0)
	_alert(o)
	o.erase("aws")
	var lost := _hover(cw, 600, 8.0)
	h.ok(lost > 0.0, "an archer shoots a flyer 8 m up within range (%.0f)" % lost)


func _perception(h) -> void:
	var cw = _world()
	var o := _mob(cw, "orco", 18.0)
	var P = cw.P
	P.fly = true
	P.hs = 3.0
	P.pos.y = T.ground(P.pos.x, P.pos.z) + 45.0
	var q: Dictionary = cw.plist()[0]
	h.eq(NpcAI.sense(cw, o, q), 0.0, "a flyer 45 m up and 18 m away: unseen")
	_alert(o)
	h.eq(NpcAI.sense(cw, o, q), 0.0, "even an alert orc loses a flyer 45 m up")
	var o2 := _mob(cw, "orco", 6.0, 1.0)
	P.pos = Vector3(o2.pos.x + (cw.P.pos.x - o2.pos.x) * 0.0 + 5.0 * sin(atan2(spot.x - o2.pos.x, spot.y - o2.pos.z)), T.ground(o2.pos.x, o2.pos.z) + 4.0, o2.pos.z + 5.0 * cos(atan2(spot.x - o2.pos.x, spot.y - o2.pos.z)))
	o2.rot_y = atan2(P.pos.x - o2.pos.x, P.pos.z - o2.pos.z)
	q = cw.plist()[0]
	h.ok(NpcAI.sense(cw, o2, q) >= 1.0, "a flyer hovering 4 m up and 5 m away: seen")
	var gob := _mob(cw, "gob_arq", 12.0, 2.0)
	gob.erase("aws")
	gob.angry = 0.0
	P.pos = Vector3(gob.pos.x + 3.0, T.ground(gob.pos.x, gob.pos.z) + 40.0, gob.pos.z)
	var r: Array = load("res://scripts/sim/goblin_ai.gd").gob_ai(cw, gob, DT, 0.0, false)
	h.ok(r[3] == null, "a goblin does not spot a flyer 40 m overhead")


## Tactics: a ground swordsman under a flyer it cannot reach holds (takes cover) instead of chasing below.
func _tactics(h) -> void:
	var cw = _world()
	cw.P.hp = 1e6
	var o := _mob(cw, "orco", 4.0)
	_alert(o)
	var held := false
	var circling := 0.0
	var prev := Vector2(o.pos.x, o.pos.z)
	for i in 480:
		_hover(cw, 1, 8.0)
		o.angry = maxf(float(o.angry), 5.0)
		if Tactics.mode(o) == "hold":
			held = true
		if i > 240:
			var p := Vector2(o.pos.x, o.pos.z)
			circling += p.distance_to(prev)
		prev = Vector2(o.pos.x, o.pos.z)
	h.ok(held, "a flyer out of reach: the swordsman holds (tactics.gd)")
	h.ok(o.has("tq") and bool(o.tq.get("air", false)), "tactics marks the flyer unreachable (air)")
	h.ok(circling < 40.0, "no running in circles under the flyer (%.1f m in 4 s)" % circling)
	# it comes down: they charge again
	cw.P.fly = false
	_hover(cw, 240, 0.0)
	h.ok(not bool(o.tq.get("air", true)), "landed: reachable again")


func _pounce_and_slam(h) -> void:
	var cw = _world()
	var P = cw.P
	P.hp = 1e6
	var o := _mob(cw, "arana", 1.0)
	P.fly = true
	P.pos.y = T.ground(P.pos.x, P.pos.z) + 6.0
	var q: Dictionary = cw.plist()[0]
	var hp0: float = P.hp
	h.eq(Aff.pounce_hit(cw, o, q), "miss", "a pounce does not grab a flyer")
	h.eq(float(P.hp), hp0, "no damage from the pounce")
	P.fly = false
	P.pos.y = T.ground(P.pos.x, P.pos.z)
	q = cw.plist()[0]
	h.ok(Aff.pounce_hit(cw, o, q) != "miss", "a pounce on the ground still lands")
	# goblin king slam on a flyer 20 m up / on the ground
	for alt in [20.0, 0.0]:
		var w2 = _world()
		w2.P.hp = 1e6
		var k := _mob(w2, "gob_rey", 2.0)
		k.erase("aws")
		k.angry = 5.0
		k.st = "slam"
		k.st_t = 0.01
		k.sx = w2.P.pos.x
		k.sz = w2.P.pos.z
		var lost := _hover(w2, 2, alt)
		if alt > 0:
			h.eq(lost, 0.0, "a ground slam does not hit a flyer 20 m up")
		else:
			h.ok(lost > 0.0, "a ground slam hits a player on the ground")
