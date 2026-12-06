## Mazmorras (dungeons.gd, dungeon_sim.gd, dungeon_data.gd, dungeon_visual.gd). The world is built as main.gd
## does (worldgen, civs_gen.gd, landmarks.gd, dragon_lair.gd, then Dungeons.place). Checks:
##  * placement: 4-6 dungeons, deterministic (same in a second world), no w.rnd draws, entrances clear of every
##    point of interest / landmark / the plaza, floor plans apart and inside the map, rock above every hall;
##  * layout: every floor cell reachable from the entrance stair with the sealed door open, the boss room only
##    through that door, key / chests / traps / torches / mobs / boss present;
##  * on foot (player_sim.gd update_player, real collisions): walk in through the entrance, then to every room
##    (boss room after opening the door); walls stop a straight walk; the camera is blocked by the rock;
##  * key and door, chests (boss chest sealed until the boss falls), spikes and pressure plates hurt;
##  * the boss: spawned by the host, its unique drop on the floor when it dies, dungeon marked as cleared;
##  * bounty board, compass marks, treasure maps, altars; unique items are real weapons / armour / staff;
##  * save/load round trip; co-op: a client's use request is applied by the host, host state reaches clients.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const Dg := preload("res://scripts/world/dungeons.gd")
const Sim := preload("res://scripts/sim/dungeon_sim.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const T := preload("res://scripts/world/terrain.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
const Inv := preload("res://scripts/sim/inventory_ops.gd")

const DT := 1.0 / 30.0


class FakeNet:
	var r := "host"
	var out: Array = []
	func role() -> String:
		return r
	func my_id() -> String:
		return r
	func send(m: Dictionary) -> void:
		out.append(m)
	func bcast(m: Dictionary, _e: String = "") -> void:
		out.append(m)
	func plist_remotes() -> Array:
		return []


static func _world():
	var w = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w)
	Landmarks.place(w)
	load("res://scripts/world/dragon_lair.gd").place(w)
	return w


static func _sig(L: Array) -> String:
	var s := ""
	for D in L:
		s += "%d|%s|%.3f|%.3f|%.3f|%.3f|%.3f|%d|%d|%d|%d|%d;" % [D.i, D.k, D.ex, D.ez, D.ox, D.oz, D.y0, D.rooms.size(), D.mobs.size(), D.traps.size(), D.chests.size(), hash(D.cell)]
	return s


func run(h) -> void:
	var w = _world()
	var s0: int = w.rnd.a
	var t0 := Time.get_ticks_msec()
	var L: Array = Dg.place(w)
	print("  Dungeons.place in %d ms" % (Time.get_ticks_msec() - t0))
	h.ok(L.size() >= 4 and L.size() <= 6, "4-6 dungeons placed (%d)" % L.size())
	h.eq(w.rnd.a, s0, "Dungeons.place spends no w.rnd draws")
	h.ok(is_same(Dg.place(w), L), "place() twice returns the same list")
	var w2 = _world()
	h.eq(_sig(Dg.place(w2)), _sig(L), "a second world gets the same dungeons")
	for D in L:
		print("  %d %s '%s' entrance (%.0f, %.0f) y=%.1f · hall level y0=%.1f · rooms %d mobs %d traps %d chests %d torches %d" % [
			D.i, D.k, D.n, D.ex, D.ez, D.ey, D.y0, D.rooms.size(), D.mobs.size(), D.traps.size(), D.chests.size(), D.torches.size()])
	_placement(h, w, L)
	for D in L:
		_layout(h, w, D)
	w.P.adm.god = true
	w.P.adm.noai = true
	_walk_in(h, w, L[0])
	for D in L:
		_walk_rooms(h, w, D)
	_traps(h, w, L[0])
	_boss(h, w, L[1] if L.size() > 1 else L[0])
	_extras(h, w, L)
	_save(h, w, L)
	_coop(h, w, L)
	h.finished = true


func _placement(h, w, L: Array) -> void:
	var pois: Array = Landmarks.pois(w)
	var names := {}
	var bad := 0
	for D in L:
		names[String(D.n)] = true
		for p in pois:
			if JS.hypot(float(p[0]) - float(D.ex), float(p[1]) - float(D.ez)) < float(p[2]) + 20.0:
				bad += 1
				print("    %s entrance near poi %s" % [D.n, str(p)])
		for M in Landmarks.list(w):
			if Dg._rect_dist(D.bb, float(M.x), float(M.z)) < float(M.r) + 10.0:
				bad += 1
				print("    %s under landmark at %.0f,%.0f" % [D.n, M.x, M.z])
		if JS.hypot(float(D.ex), float(D.ez)) < T.PLAZA + 30.0:
			bad += 1
		for m in w.get_meta("markets", []):
			if Dg._rect_dist(D.bb, float(m.x), float(m.z)) < float(m.get("R", 18.0)):
				bad += 1
	h.eq(bad, 0, "entrances clear of ruins, camps, village, markets, lairs, landmarks and the plaza")
	h.eq(names.size(), L.size(), "every dungeon has its own Spanish name")
	var over := 0
	for a in L.size():
		for b in range(a + 1, L.size()):
			if (L[a].bb as Rect2).intersects(L[b].bb):
				over += 1
	h.eq(over, 0, "floor plans do not overlap")
	var rock := 0
	var outside := 0
	for D in L:
		for c in Dg.floor_cells(D):
			var cc := Dg.cell_center(D, c.x, c.y)
			if Dg.ceil_y(D, c.x, c.y) > T.ground(cc.x, cc.y) - 3.0:
				rock += 1
			if absf(cc.x) > T.HALF - 10 or absf(cc.y) > T.HALF - 10:
				outside += 1
	h.eq(rock, 0, "at least 3 m of rock above every hall and corridor")
	h.eq(outside, 0, "every hall inside the map")


func _layout(h, w, D: Dictionary) -> void:
	var nm := String(D.n)
	var s := Dg.cell_of(D, float(D.spawn.x), float(D.spawn.z))
	var fl := Dg.floor_cells(D)
	var open := Dg.flood(D, s, true)
	var shut := Dg.flood(D, s, false)
	h.eq(open.size(), fl.size(), "%s: every floor cell reachable from the entrance (door open)" % nm)
	var boss_cells := 0
	var boss_shut := 0
	for c in fl:
		var k := Dg.idx(c.x, c.y)
		if int(D.rid[k]) == 1:
			boss_cells += 1
			if shut.has(k):
				boss_shut += 1
	h.ok(boss_cells >= 16, "%s: a big boss room (%d cells)" % [nm, boss_cells])
	h.eq(boss_shut, 0, "%s: the boss room is sealed until the door opens" % nm)
	h.ok(shut.size() >= fl.size() - boss_cells - 2, "%s: the rest is open with the door shut" % nm)
	h.ok(D.has("key") and shut.has(Dg.idx(Dg.cell_of(D, D.key.x, D.key.z).x, Dg.cell_of(D, D.key.x, D.key.z).y)), "%s: the key lies on the open side" % nm)
	h.ok(D.rooms.size() >= 5, "%s: at least 5 rooms (%d)" % [nm, D.rooms.size()])
	h.ok(D.st.size() >= 1, "%s: stairs between levels (%d)" % [nm, D.st.size()])
	var nsp := 0
	var npl := 0
	for t in D.traps:
		if t.k == "pinchos":
			nsp += 1
		else:
			npl += 1
	h.ok(nsp >= 1 and npl >= 1, "%s: spike traps (%d) and pressure plates (%d)" % [nm, nsp, npl])
	h.ok(D.torches.size() >= 8, "%s: torches (%d)" % [nm, D.torches.size()])
	h.ok(D.chests.size() >= 2, "%s: loot chests (%d)" % [nm, D.chests.size()])
	var bc := 0
	for c in D.chests:
		if c.boss:
			bc += 1
	h.eq(bc, 1, "%s: one guardian's chest" % nm)
	h.ok(D.mobs.size() >= 6, "%s: monsters (%d)" % [nm, D.mobs.size()])
	var kinds_ok := true
	for m in D.mobs:
		if Ref.mob(String(m.kind)).is_empty():
			kinds_ok = false
	h.ok(kinds_ok, "%s: monsters are existing kinds" % nm)
	h.ok(D.has("boss") and int(Dg.cell_of(D, D.boss.x, D.boss.z).x) >= 0 and int(D.rid[Dg.idx(Dg.cell_of(D, D.boss.x, D.boss.z).x, Dg.cell_of(D, D.boss.x, D.boss.z).y)]) == 1, "%s: the boss waits in the boss room" % nm)
	h.ok(Ref.t("ITEMS").has(String(D.th.drop)), "%s: unique drop '%s' is an item" % [nm, D.th.drop])
	# collision: the floor under the spawn, rock beside it
	var y: float = w.ground_at(float(D.spawn.x), float(D.spawn.z), float(D.spawn.y) + 1.0)
	h.near(y, Dg.floor_y(D, float(D.spawn.x), float(D.spawn.z)), 0.05, "%s: ground_at is the hall floor underground" % nm)
	h.ok(w.cols.cave_at(float(D.spawn.x), float(D.spawn.z), y + 1.0) != null, "%s: inside the collision cave" % nm)


## Path over passable cells (BFS) from a to b, as world waypoints (cell centres moved off props).
static func _path(D: Dictionary, a: Vector2i, b: Vector2i) -> Array:
	var was: bool = D.open
	var prev := {Dg.idx(a.x, a.y): -1}
	var q: Array = [a]
	while not q.is_empty():
		var p: Vector2i = q.pop_front()
		if p == b:
			break
		for d in 4:
			if Dg.passable(D, p.x, p.y, d):
				var n := Vector2i(p.x + Dg.DI[d], p.y + Dg.DJ[d])
				var k := Dg.idx(n.x, n.y)
				if not prev.has(k):
					prev[k] = Dg.idx(p.x, p.y)
					q.append(n)
	D.open = was
	var kb := Dg.idx(b.x, b.y)
	if not prev.has(kb):
		return []
	var cells: Array = []
	var k := kb
	while k != -1:
		cells.push_front(k)
		k = prev[k]
	var out: Array = []
	for c in cells:
		var cc := Dg.cell_center(D, c % Dg.N, c / Dg.N)
		for o in D.cols:
			var v := cc - Vector2(float(o.x), float(o.z))
			if v.length() < float(o.r) + 0.9:
				cc = Vector2(float(o.x), float(o.z)) + (v.normalized() if v.length() > 0.01 else Vector2(1, 0)) * (float(o.r) + 0.9)
		out.append(cc)
	return out


## Walks towards to; when a prop (pedestal, pillar) holds the player head-on, sidesteps like a player would.
static func _go(w, to: Vector2, tol: float = 0.7, max_steps: int = 500) -> bool:
	var P = w.P
	var last := Vector2(P.pos.x, P.pos.z)
	var side := 0
	for s in max_steps:
		var d := to - Vector2(P.pos.x, P.pos.z)
		if d.length() < tol:
			w.input.fw = 0.0
			return true
		if s % 15 == 14:
			var now := Vector2(P.pos.x, P.pos.z)
			if now.distance_to(last) < 0.3:
				side = 12
			last = now
		if side > 0:
			side -= 1
			d = Vector2(d.y, -d.x) + d * 0.3
		P.yaw = atan2(d.x, d.y)
		w.input.fw = 1.0
		w.input.run = false
		PlayerSim.update_player(w, DT, s * DT)
	w.input.fw = 0.0
	return false


static func _put(w, x: float, z: float, y: float) -> void:
	var P = w.P
	P.vel = Vector3.ZERO
	P.fly = false
	P.dead = 0
	P.hp = P.mhp()
	P.food = 100
	P.water = 100
	P.pos = Vector3(x, w.ground_at(x, z, y), z)
	P.on_ground = true
	w.playing = true
	w.ui_open = false


func _walk_in(h, w, D: Dictionary) -> void:
	var o := Dg.outside_spot(D)
	_put(w, o.x, o.z, o.y + 2.0)
	var tg = Sim.find_target(w)
	h.ok(tg != null and String(tg.o.a) == "entrar", "outside the entrance: E offers to go in")
	# walk into the mouth: the walk-in trigger takes the player down
	var e := Vector2(float(D.ex), float(D.ez)) + Dg.front(D) * 0.5
	var inside := false
	for s in 240:
		var d := e - Vector2(w.P.pos.x, w.P.pos.z)
		w.P.yaw = atan2(d.x, d.y)
		w.input.fw = 1.0
		PlayerSim.update_player(w, DT, s * DT)
		Sim.tick(w, DT)
		if Dg.inside(D, w.P.pos):
			inside = true
			break
	w.input.fw = 0.0
	h.ok(inside, "%s: walking into the mouth takes the player inside" % D.n)
	h.ok(Sim.found(w, int(D.i)), "%s: discovered" % D.n)
	h.near(w.P.pos.y, Dg.floor_y(D, w.P.pos.x, w.P.pos.z), 0.3, "standing on the hall floor")
	for s in 30:
		PlayerSim.update_player(w, DT, s * DT)
	h.ok(Dg.inside(D, w.P.pos) and absf(w.P.pos.y - Dg.floor_y(D, w.P.pos.x, w.P.pos.z)) < 0.3, "stays on the floor (no fall through)")
	# the exit stair takes the player back up
	_put(w, float(D.exit.x), float(D.exit.z), float(D.exit.y) + 1.0)
	tg = Sim.find_target(w)
	h.ok(tg != null and String(tg.o.a) == "salir", "at the stair: E goes back up")
	if tg != null:
		Sim.use(w, tg.o)
	h.ok(not Dg.inside(D, w.P.pos) and absf(w.P.pos.y - T.ground(w.P.pos.x, w.P.pos.z)) < 0.5, "back on the surface")
	# camera: blocked by rock inside walls, free in a hall
	var c := Dg.cell_center(D, Dg.cell_of(D, float(D.spawn.x), float(D.spawn.z)).x, Dg.cell_of(D, float(D.spawn.x), float(D.spawn.z)).y)
	h.ok(not Dg.cam_blocked(D, c.x, Dg.floor_y(D, c.x, c.y) + 1.6, c.y), "camera free inside a hall")
	var solid := Vector2i(-1, -1)
	for j in Dg.N:
		for i in Dg.N:
			if not Dg.is_floor(D, i, j) and solid.x < 0:
				solid = Vector2i(i, j)
	var sc := Dg.cell_center(D, solid.x, solid.y)
	h.ok(Dg.cam_blocked(D, sc.x, float(D.y0) + 1.6, sc.y), "camera blocked inside the rock")


func _walk_rooms(h, w, D: Dictionary) -> void:
	var S := Sim.st(w, int(D.i))
	S.door = false
	S.key = false
	D.open = false
	Sim.enter(w, D)
	w.P.hp = w.P.mhp()
	var start := Dg.cell_of(D, w.P.pos.x, w.P.pos.z)
	var reached := 0
	var fail := ""
	var order: Array = []
	for r in D.rooms.size():
		if r != 1:
			order.append(r)
	# a straight walk into the rock is stopped by a wall
	var p0: Vector3 = w.P.pos
	var dirs := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
	var stopped := false
	for dv in dirs:
		var c := Dg.cell_of(D, p0.x, p0.z)
		var k := 0
		var cc := c
		while Dg.is_floor(D, cc.x, cc.y) and k < 20:
			cc += Vector2i(int(dv.x), int(dv.y))
			k += 1
		var wall := Dg.cell_center(D, cc.x, cc.y)
		if Dg.is_floor(D, cc.x, cc.y):
			continue
		_go(w, wall, 0.4, 200)
		var now := Dg.cell_of(D, w.P.pos.x, w.P.pos.z)
		stopped = Dg.is_floor(D, now.x, now.y) and Dg.inside(D, w.P.pos)
		break
	h.ok(stopped, "%s: walls stop a straight walk into the rock" % D.n)
	Sim.enter(w, D)
	# boss room shut: no path through the door
	var R1: Dictionary = D.rooms[1]
	var bc := Dg.cell_of(D, float(R1.cx), float(R1.cz))
	h.eq(_path(D, start, bc).size(), 0, "%s: no path to the boss room while the door is shut" % D.n)
	for r in order:
		var R: Dictionary = D.rooms[r]
		var tc := Dg.cell_of(D, float(R.cx), float(R.cz))
		if not Dg.is_floor(D, tc.x, tc.y) or int(D.rid[Dg.idx(tc.x, tc.y)]) != r:
			for c in Dg.floor_cells(D):
				if int(D.rid[Dg.idx(c.x, c.y)]) == r:
					tc = c
					break
		var here := Dg.cell_of(D, w.P.pos.x, w.P.pos.z)
		var pts := _path(D, here, tc)
		var ok := not pts.is_empty()
		for i in pts.size():
			if not ok:
				break
			if not _go(w, pts[i], 0.8 if i < pts.size() - 1 else 0.9):
				ok = false
				fail = "room %d stuck at %s (y %.2f) before %s" % [r, str(w.P.pos), w.P.pos.y, str(pts[i])]
		if ok and int(D.rid[Dg.idx(Dg.cell_of(D, w.P.pos.x, w.P.pos.z).x, Dg.cell_of(D, w.P.pos.x, w.P.pos.z).y)]) == r:
			reached += 1
	h.eq(reached, order.size(), "%s: walked to every room (%d/%d)%s" % [D.n, reached, order.size(), (" · " + fail) if fail != "" else ""])
	# key -> door -> boss room
	_put(w, float(D.key.x) + 1.3, float(D.key.z), float(D.key.y) + 1.0)
	var tg = Sim.find_target(w)
	h.ok(tg != null and String(tg.o.a) == "llave", "%s: E picks up the key" % D.n)
	var dpos := Vector2(float(D.door.x), float(D.door.z))
	_put(w, dpos.x, dpos.y, float(D.door.y) + 1.0)
	Sim.apply_use(w, int(D.i), "puerta", -1, true)
	h.ok(not S.door, "%s: the sealed door stays shut without the key" % D.n)
	if tg != null:
		_put(w, float(D.key.x) + 1.3, float(D.key.z), float(D.key.y) + 1.0)
		Sim.use(w, tg.o)
	h.ok(S.key, "%s: key taken" % D.n)
	Sim.apply_use(w, int(D.i), "puerta", -1, true)
	h.ok(S.door and D.open, "%s: the key opens the door" % D.n)
	Sim.tick(w, DT)
	h.ok(D.open, "%s: the door stays open after a tick" % D.n)
	var here := Dg.cell_of(D, w.P.pos.x, w.P.pos.z)
	var pts := _path(D, here, bc)
	var ok := not pts.is_empty()
	for i in pts.size():
		if ok and not _go(w, pts[i], 0.8 if i < pts.size() - 1 else 0.9):
			ok = false
			print("    boss walk stuck at %s before %s" % [str(w.P.pos), str(pts[i])])
	h.ok(ok and int(D.rid[Dg.idx(Dg.cell_of(D, w.P.pos.x, w.P.pos.z).x, Dg.cell_of(D, w.P.pos.x, w.P.pos.z).y)]) == 1, "%s: walked through the open door into the boss room" % D.n)


func _traps(h, w, D: Dictionary) -> void:
	w.P.adm.god = false
	var sp: Dictionary = {}
	var pl: Dictionary = {}
	for t in D.traps:
		if t.k == "pinchos" and sp.is_empty():
			sp = t
		elif t.k == "placa" and pl.is_empty():
			pl = t
	# spikes: wait until they are up, then stand on them
	_put(w, float(sp.x), float(sp.z), float(sp.y) + 1.0)
	var hp0: float = w.P.hp
	while not Sim.spikes_up(w, sp):
		w.T += 0.05
	Sim.rt(w, int(D.i)).spk = 0.0
	Sim.tick(w, DT)
	h.ok(w.P.hp < hp0, "spikes hurt (%.0f -> %.0f)" % [hp0, w.P.hp])
	while Sim.spikes_up(w, sp):
		w.T += 0.05
	hp0 = w.P.hp
	Sim.rt(w, int(D.i)).spk = 0.0
	Sim.tick(w, DT)
	h.eq(w.P.hp, hp0, "lowered spikes are harmless")
	# pressure plate: rocks fall a moment later
	_put(w, float(pl.x), float(pl.z), float(pl.y) + 1.0)
	hp0 = w.P.hp
	Sim.tick(w, DT)
	var R := Sim.rt(w, int(D.i))
	h.ok(R.rocks.size() == 3, "the pressure plate drops rocks (%d)" % R.rocks.size())
	h.eq(w.P.hp, hp0, "no damage before they land")
	for s in 60:
		Sim.tick(w, DT)
	h.ok(w.P.hp < hp0, "falling rocks hurt (%.0f -> %.0f)" % [hp0, w.P.hp])
	w.P.adm.god = true


func _boss(h, w, D: Dictionary) -> void:
	var S := Sim.st(w, int(D.i))
	S.key = true
	S.door = true
	w.P.adm.noai = false
	var R1: Dictionary = D.rooms[1]
	_put(w, float(R1.cx) + 7.0, float(R1.cz) + 1.0, float(D.y0) + float(R1.lvl) + 1.0)
	Sim.tick(w, DT)
	var B = null
	for o in w.ents:
		if String(o.id) == Sim.boss_id(D):
			B = o
	h.ok(B != null, "%s: the host wakes the boss" % D.n)
	if B == null:
		w.P.adm.noai = true
		return
	h.ok(float(B.max) >= 520.0, "boss has boss health (%.0f)" % float(B.max))
	h.eq(Sim.ent_name(B), String(D.th.bn), "boss name '%s'" % D.th.bn)
	var nmobs := 0
	for o in w.ents:
		if String(o.id).begins_with("dg%d_" % int(D.i)):
			nmobs += 1
	h.ok(nmobs >= D.mobs.size(), "every monster of the dungeon is awake (%d)" % nmobs)
	var bch := -1
	for j in D.chests.size():
		if D.chests[j].boss:
			bch = j
	Sim.apply_use(w, int(D.i), "cofre", bch, true)
	h.ok(not S.ch.has(bch), "the guardian's chest is sealed while the boss lives")
	# the boss chases the player (AI with line of sight)
	var d0 := JS.hypot(float(B.pos.x) - w.P.pos.x, float(B.pos.z) - w.P.pos.z)
	for s in 45:
		w.T += DT
		Sim.tick(w, DT)
	var d1 := JS.hypot(float(B.pos.x) - w.P.pos.x, float(B.pos.z) - w.P.pos.z)
	h.ok(d1 < d0 or d0 < 2.5, "the boss comes for the player (%.1f -> %.1f m)" % [d0, d1])
	var nl: int = w.loot.size()
	B.hp = 0.0
	B.dead = 1.0
	Sim.tick(w, DT)
	h.ok(S.boss and Sim.done(w, int(D.i)), "boss down: dungeon cleared")
	var got := false
	for l in w.loot.slice(nl):
		if String(l.item) == String(D.th.drop):
			got = true
			h.near(float(l.y), Dg.floor_y(D, float(l.x), float(l.z)) + 0.5, 0.6, "the trophy lies on the dungeon floor")
	h.ok(got, "the boss drops its unique item '%s'" % D.th.drop)
	Sim.apply_use(w, int(D.i), "cofre", bch, true)
	h.ok(S.ch.has(bch), "the guardian's chest opens after the boss falls")
	Sim.apply_use(w, int(D.i), "cofre", bch, true)
	h.eq(S.ch.size(), 1, "a chest opens once")
	# the dead boss does not come back
	Sim.rt(w, int(D.i)).awake = false
	Sim.tick(w, DT)
	var again := false
	for o in w.ents:
		if String(o.id) == Sim.boss_id(D) and not o.gone and not o.dead:
			again = true
	h.ok(not again, "a defeated boss stays dead")
	w.P.adm.noai = true
	# the unique items work as gear
	var drop := String(D.th.drop)
	var eqd: Dictionary = Ref.t("EQUIP").get(drop, {})
	h.ok(not eqd.is_empty(), "'%s' is equipment (%s)" % [drop, eqd.get("s", "?")])
	for k in ["baculo_eco", "hacha_capataz", "colmillo_reina", "hoja_olvido", "coraza_ceniza"]:
		h.ok(Ref.t("ITEMS").has(k) and Ref.t("EQUIP").has(k) and (Ref.t("WPN").has(k) or Ref.t("STF").has(k) or float(Ref.t("EQUIP")[k].get("ak", 0.0)) > 0.0), "unique item %s: weapon, staff or armour" % k)
	w.P.eq.armadura = "coraza_ceniza"
	h.near(w.P.armor_k(), 0.4 + w.P.skv("pie") * 0.04, 0.001, "Coraza de Ceniza: 40 % less damage")
	w.P.eq.armadura = null


func _extras(h, w, L: Array) -> void:
	# compass: discovered dungeons, cleared ones with a tick
	var mk: Array = Sim.marks(w)
	var syms := {}
	for m in mk:
		syms[String(m[2])] = true
	h.ok(syms.has("⛫") and syms.has("✔"), "compass marks discovered (⛫) and cleared (✔) dungeons")
	h.eq(Sim.place_name(w, Vector3(float(L[0].spawn.x), float(L[0].spawn.y), float(L[0].spawn.z))), String(L[0].n), "place name underground")
	# bounty board
	var B := Sim.board(w)
	h.ok(not B.is_empty(), "the bounty board stands in town")
	_put(w, float(B.x) + 1.2, float(B.z), float(B.y) + 2.0)
	var tg = Sim.find_target(w)
	h.ok(tg != null and String(tg.o.a) == "tablon", "E reads the board")
	var Q: Array = Sim.bounties(w)
	h.eq(Q.size(), L.size() + 2, "bounties: explore, one per dungeon, all")
	var p := Sim.pst(w)
	p.bq = 0
	for D in L:
		p.found[int(D.i)] = true
	var v := Sim.board_view(w)
	h.eq(String(v.who), "Tablón de encargos", "board title")
	h.ok(bool(v.can_turn_in), "exploration bounty complete")
	var xp0: int = w.P.xp + w.P.lvl * 100000
	var mon0 := int(w.P.inv.get("moneda", 0))
	Sim.board_turn_in(w)
	h.eq(int(p.bq), 1, "next bounty")
	h.ok(int(w.P.inv.get("moneda", 0)) > mon0 and w.P.xp + w.P.lvl * 100000 > xp0, "bounty pays coins and XP")
	# treasure map: read, dig
	var M: Array = Sim.map_spots(w)
	h.ok(M.size() >= 8, "treasure spots (%d)" % M.size())
	w.P.inv.mapa_tesoro = 1
	p.map = -1
	var msg := Sim.read_map(w)
	h.ok(int(p.map) >= 0 and msg.contains("tesoro"), "reading a map marks a buried treasure")
	var spot: Dictionary = M[int(p.map)]
	_put(w, float(spot.x) + 0.5, float(spot.z), T.ground(float(spot.x), float(spot.z)) + 2.0)
	tg = Sim.find_target(w)
	h.ok(tg != null and String(tg.o.a) == "cavar", "E digs at the cross")
	mon0 = int(w.P.inv.get("moneda", 0))
	if tg != null:
		Sim.use(w, tg.o)
	h.ok(int(w.P.inv.get("moneda", 0)) > mon0 and int(p.map) == -1, "treasure dug up")
	# altars
	var A: Array = Sim.altars(w)
	h.eq(A.size(), 3, "three altars")
	_put(w, float(A[2].x) + 1.4, float(A[2].z), float(A[2].y) + 2.0)
	tg = Sim.find_target(w)
	h.ok(tg != null and String(tg.o.a) == "altar", "E prays at an altar")
	var sp0: float = w.P.spd_mul()
	if tg != null:
		Sim.use(w, tg.o)
	Sim.tick(w, DT)
	h.ok(w.P.spd_mul() > sp0 * 1.2, "Altar del Viento: faster (%.2f -> %.2f)" % [sp0, w.P.spd_mul()])
	for s in 4:
		Sim.tick(w, 30.0)
	h.near(w.P.spd_mul(), sp0, 0.001, "the blessing fades")


func _save(h, w, L: Array) -> void:
	var path := "user://test_dungeons_save.json"
	var S0 := Sim.st(w, int(L[0].i))
	S0.key = true
	S0.door = true
	S0.ch = {0: true}
	var p := Sim.pst(w)
	var found: int = p.found.size()
	var bq := int(p.bq)
	var done1 := Sim.done(w, int(L[1].i))
	h.ok(SaveGame.save(w, path), "game saved")
	w.remove_meta("dng_state")
	p.found = {}
	p.bq = 0
	h.ok(not Sim.st(w, int(L[0].i)).key, "state cleared")
	h.ok(SaveGame.load_game(w, path), "game loaded")
	var S1 := Sim.st(w, int(L[0].i))
	h.ok(S1.key and S1.door and S1.ch.has(0), "key, door and opened chest restored")
	h.eq(Sim.done(w, int(L[1].i)), done1, "cleared dungeon restored")
	h.eq(Sim.pst(w).found.size(), found, "discovered dungeons restored")
	h.eq(int(Sim.pst(w).bq), bq, "bounty progress restored")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _coop(h, w, L: Array) -> void:
	var D: Dictionary = L[2] if L.size() > 2 else L[0]
	var i := int(D.i)
	var S := Sim.st(w, i)
	S.key = false
	S.door = false
	# client: E on the key sends a request, changes nothing locally
	var nc := FakeNet.new()
	nc.r = "client"
	w.set_meta("coop", nc)
	Sim.use(w, {"a": "llave", "d": i, "j": -1})
	h.ok(not S.key, "client: the key is not taken locally")
	h.ok(nc.out.size() == 1 and String(nc.out[0].t) == "dng" and String(nc.out[0].a) == "use", "client: use request sent to the host")
	var req: Dictionary = nc.out[0]
	# host applies it and broadcasts the state
	var nh := FakeNet.new()
	w.set_meta("coop", nh)
	Sim.on_net(w, JSON.parse_string(JSON.stringify(req)), "c1", true)
	h.ok(S.key, "host: a client's request takes the key")
	Sim.tick(w, DT)
	var st_msg = null
	for m in nh.out:
		if String(m.t) == "dng" and String(m.a) == "st":
			st_msg = m
	h.ok(st_msg != null, "host broadcasts the dungeon state")
	# a client world receives it (JSON round trip, as on the wire)
	S.key = false
	w.set_meta("coop", nc)
	if st_msg != null:
		Sim.on_net(w, JSON.parse_string(JSON.stringify(st_msg)), "host", false)
	h.ok(S.key, "client: host state applied")
	# ids are stable so the ents snapshot matches on every peer
	h.eq(Sim.mob_id(D, 3), "dg%d_3" % i, "stable monster ids")
	w.remove_meta("coop")
