## Civilisations (orcos, elfos, elfos oscuros, enanos) from the WIP site/mundo_razas_wip.html:
## tables (24 kinds at the END of KINDS, CIV, moneda), territory/market generation against the WIP's own
## output (data/civ_fixture.json, tools/extract_civs.mjs), its own RNG (w.rnd untouched), no overlap with
## the landmarks (tower, hill town) / plaza / lairs / camps, AI by role per race, camps of the races, drops with
## 'moneda', markets (buy/sell), the market window, admin commands, save/load of the coins.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Camps := preload("res://scripts/sim/camps.gd")
const Gob := preload("res://scripts/sim/goblin_ai.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const Markets := preload("res://scripts/sim/markets.gd")
const Admin := preload("res://scripts/sim/admin.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Kit := preload("res://scripts/game/ui_kit.gd")

const RACES := ["orco", "elfo", "delfo", "enano"]
const ROLES := ["gue", "exp", "arq", "cha", "esc", "rey"]
const SAVE_PATH := "user://test_civs_save.json"

var fx: Dictionary = {}


func run(h) -> void:
	var f := FileAccess.open("res://data/civ_fixture.json", FileAccess.READ)
	h.ok(f != null, "data/civ_fixture.json present")
	if f == null:
		h.finished = true
		return
	fx = JSON.parse_string(f.get_as_text())
	table_tests(h)
	gen_parity_tests(h)
	landmark_tests(h)
	ai_tests(h)
	camp_tests(h)
	drop_tests(h)
	save_tests(h)
	Kit.flush()
	Kit.clear_cache()
	h.finished = true


static func _ncols(w) -> int:
	var n := 0
	for k in w.cols.grid:
		n += w.cols.grid[k].size()
	return n


# ---------------- tables ----------------
func table_tests(h) -> void:
	var kinds: Array = Ref.t("KINDS")
	h.eq(kinds.size(), 17 + 2 + 24 + 1 + 1 + load("res://scripts/data/oath_kinds.gd").ORDER.size() + load("res://scripts/data/boar_kinds.gd").ORDER.size() + load("res://scripts/data/shadow_kinds.gd").ORDER.size() + load("res://scripts/data/wolf_kinds.gd").ORDER.size() + load("res://scripts/data/wyvern_kinds.gd").ORDER.size() + load("res://scripts/data/fox_kinds.gd").ORDER.size() + load("res://scripts/data/knight_kinds.gd").ORDER.size() + 1, "KINDS: (+1 arquero_colina, men_kinds.gd) 17 reference + orco/orco_jefe + 24 civ kinds + caballero_espectral")
	h.eq(kinds.slice(17, 19), ["orco", "orco_jefe"], "Godot-only orco/orco_jefe kept at 17-18")
	var want: Array = []
	for c in RACES:
		for r in ROLES:
			want.append(c + "_" + r)
	h.eq(kinds.slice(19, 43), want, "civ kinds appended at the END of KINDS in the WIP order (network index)")
	var fk: Array = fx.KINDS
	h.eq(kinds.slice(19, 43), fk.slice(17), "same order as the WIP's KINDS.push")
	var bad := 0
	for k in want:
		var a: Dictionary = Ref.mob(k)
		var b: Dictionary = fx.MOB[k]
		for key in b:
			var va = a.get(key)
			var vb = b[key]
			if typeof(vb) == TYPE_FLOAT:
				if va == null or absf(float(va) - float(vb)) > 1e-9:
					bad += 1
					print("  mismatch ", k, ".", key, " ", va, " vs ", vb)
			elif str(va) != str(vb):
				bad += 1
				print("  mismatch ", k, ".", key, " ", va, " vs ", vb)
		if a.size() != b.size():
			bad += 1
	h.eq(bad, 0, "24 civ MOB entries equal the WIP's (n, hp, col, cy, r, spd, dmg, cd, xp, gob, civ, oc, sc, drops)")
	# formula, independently of the fixture: MOB[k]={hp:round(b.hp*R.hp), spd:+(b.spd*R.spd).toFixed(2), …}
	var fbad := 0
	for c in RACES:
		var R := Ref.civ(c)
		for r in ROLES:
			var b: Dictionary = Ref.mob("gob_" + r)
			var m: Dictionary = Ref.mob(c + "_" + r)
			if float(m.hp) != JS.js_round(float(b.hp) * float(R.hp)) or absf(float(m.spd) - float(b.spd) * float(R.spd)) > 0.0051 \
					or absf(float(m.dmg) - float(b.dmg) * float(R.dmg)) > 0.051 or float(m.xp) != JS.js_round(float(b.xp) * float(R.xp)) \
					or float(m.cd) != float(b.cd) or m.gob != r or m.civ != c or float(m.sc) != (1.3 if r == "rey" else 1.0) \
					or m.col != (R.oc if r == "cha" else R.col) or m.n != R.n[r] or float(m.cy) != float(R.cy) or float(m.r) != float(R.r):
				fbad += 1
			var last: Array = m.drops[-1]
			if last[0] != "moneda" or int(last[1]) != (30 if r == "rey" else 2) or int(last[2]) != (50 if r == "rey" else 6) or float(last[3]) != (1.0 if r == "rey" else 0.75):
				fbad += 1
	h.eq(fbad, 0, "civ stats follow the WIP formula from gob_* × CIV multipliers; last drop is moneda")
	h.eq(Ref.mob("orco_gue").hp, 120.0, "orco_gue hp = round(75*1.6)")
	h.near(float(Ref.mob("elfo_exp").spd), 9.66, 1e-9, "elfo_exp spd = +(8.4*1.15).toFixed(2)")
	h.eq(Ref.mob("enano_rey").n, "Rey enano", "enano_rey name")
	h.eq(Ref.mob("delfo_rey").n, "Matriarca oscura", "delfo_rey name")
	for r in ["gue", "exp", "arq", "cha", "esc"]:
		var d: Array = Ref.mob("gob_" + r).drops[-1]
		h.ok(d == ["moneda", 1.0, 3.0, 0.6] or d == ["moneda", 1, 3, 0.6], "gob_%s drops moneda 1-3 p.6" % r)
	var dr: Array = Ref.mob("gob_rey").drops[-1]
	h.ok(dr[0] == "moneda" and int(dr[1]) == 15 and int(dr[2]) == 25 and float(dr[3]) == 1.0, "gob_rey drops moneda 15-25")
	h.eq(Ref.t("ITEMS").moneda.n, "Moneda de oro", "ITEMS.moneda name")
	h.eq(Ref.t("ITEMS").moneda.c, "#ffd24a", "ITEMS.moneda colour")
	h.eq(Ref.civ("").lead, "Rey goblin", "CIV.gob lead")
	h.eq(Ref.civ("elfo").lead, "Reina élfica", "CIV.elfo lead = n.rey")
	h.eq(Ref.civ("delfo").k.arq, "delfo_arq", "CIV.delfo.k maps roles to kinds")
	h.eq(Ref.civ_of("enano_cha"), "enano", "civ_of")
	h.eq(Ref.civ_of("gob_cha"), "", "goblins have no civ")
	var w = World.new(1, false)
	var o: Dictionary = Mobs.mk_mob(w, "orco_gue", 200, 0, null, {"lvl": 40, "rar": 0})
	h.eq(Combat.mob_name(o), "Orco guerrero", "mobName of a civ kind is MOB.n (no goblin level titles)")
	var g: Dictionary = Mobs.mk_mob(w, "gob_gue", 200, 0, null, {"lvl": 40, "rar": 0})
	h.eq(Combat.mob_name(g), "Goblin campeón", "goblin level titles unchanged")
	h.ok(o.gob, "civ kinds are goblin-AI creatures (o.gob)")
	h.eq(int(w.P.inv.get("moneda", -1)), 0, "P.inv.moneda starts at 0")


# ---------------- generation vs the WIP ----------------
func gen_parity_tests(h) -> void:
	var w = World.new(World.WORLD_SEED, true)
	var before := _ncols(w)
	var rnd_a: int = w.rnd.a
	var n_camps: int = w.camps.size()
	var n_tun: int = w.tunnels.size()
	var n_traps: int = w.traps.size()
	var t0 := Time.get_ticks_msec()
	CivsGen.generate(w) # no landmarks yet: must be exactly the browser's result
	print("  civs_gen.generate: %d ms" % (Time.get_ticks_msec() - t0))
	h.eq(w.rnd.a, rnd_a, "civ generation does not draw from w.rnd")
	var rr = w.get_meta("civ_rr")
	h.eq(rr.next() * 4294967296.0, float(fx.rr_next[0]), "rr=mulberry(31337) is at the WIP's position after generation (%d draws)" % int(fx.rr_draws))
	var wc: Array = fx.camps
	h.eq(w.camps.size(), wc.size(), "camps: 2 goblin + 4 race settlements")
	h.eq(n_camps, 2, "worldgen made the 2 goblin camps")
	for i in range(n_camps, mini(w.camps.size(), wc.size())):
		var c: Dictionary = w.camps[i]
		var e: Dictionary = wc[i]
		h.eq(String(c.civ), String(e.civ), "camp %d race" % i)
		h.near(c.x, e.x, 1e-6, "%s x" % e.civ)
		h.near(c.z, e.z, 1e-6, "%s z" % e.civ)
		h.near(c.h, e.h, 1e-6, "%s h" % e.civ)
		h.near(c.ga, e.ga, 1e-9, "%s ga" % e.civ)
		h.near(c.gy, e.gy, 1e-6, "%s gy" % e.civ)
		h.eq([int(c.i), str(c.n), str(c.art), int(c.lvl), float(c.R), c.gcols.size(), Color(str(c.tc)).to_rgba32() >> 8, str(c.fc)],
			[int(e.i), str(e.n), str(e.art), int(e.lvl), float(e.R), int(e.gcols), int(e.tc), str(e.fc)], "%s i/n/art/lvl/R/gcols/colours" % e.civ)
		h.near(c.hall.x, e.hall.x, 1e-6, "%s hall x" % e.civ)
		h.near(c.hall.z, e.hall.z, 1e-6, "%s hall z" % e.civ)
		h.near(c.fire.y, e.fire.y, 1e-6, "%s fire y" % e.civ)
		var tok: bool = c.towers.size() == e.towers.size()
		for j in mini(c.towers.size(), e.towers.size()):
			tok = tok and absf(c.towers[j].x - e.towers[j].x) < 1e-6 and absf(c.towers[j].y - e.towers[j].y) < 1e-6 and absf(c.towers[j].z - e.towers[j].z) < 1e-6
		h.ok(tok, "%s towers" % e.civ)
	var ft: Array = fx.tunnels
	h.eq(w.tunnels.size(), ft.size(), "tunnels: goblin + hidden + 4 race tunnels")
	var tbad := 0
	for i in range(n_tun, mini(w.tunnels.size(), ft.size())):
		var a: Dictionary = w.tunnels[i]
		var b: Dictionary = ft[i]
		if absf(a.x - b.x) > 1e-6 or absf(a.z - b.z) > 1e-6 or absf(a.ex - b.ex) > 1e-6 or absf(a.ez - b.ez) > 1e-6 or a.n != b.n or int(a.camp) != int(b.camp):
			tbad += 1
	h.eq(tbad, 0, "race tunnels match (x, z, exit, name, camp)")
	var fp: Array = fx.traps
	h.eq(w.traps.size(), fp.size(), "traps: goblin + 5 per settlement")
	var pbad := 0
	for i in range(n_traps, mini(w.traps.size(), fp.size())):
		if absf(w.traps[i].x - fp[i].x) > 1e-6 or absf(w.traps[i].z - fp[i].z) > 1e-6 or int(w.traps[i].lvl) != int(fp[i].lvl):
			pbad += 1
	h.eq(pbad, 0, "race traps match")
	var ms: Array = Markets.list(w)
	var fm: Array = fx.markets
	h.eq(ms.size(), fm.size(), "2 markets")
	for i in mini(ms.size(), fm.size()):
		var m: Dictionary = ms[i]
		var e: Dictionary = fm[i]
		h.eq(m.n, e.n, "market %d name" % i)
		h.near(m.x, e.x, 1e-6, "%s x" % e.n)
		h.near(m.z, e.z, 1e-6, "%s z" % e.n)
		h.eq(m.mer.size(), e.mer.size(), "%s: 4 merchants" % e.n)
		var mbad := 0
		for j in mini(m.mer.size(), e.mer.size()):
			var q: Dictionary = m.mer[j]
			var p: Dictionary = e.mer[j]
			if q.race != p.race or q.n != p.n or absf(q.x - p.x) > 1e-6 or absf(q.z - p.z) > 1e-6 or absf(q.ry - p.ry) > 1e-9 or str(q.stock) != str(p.stock):
				mbad += 1
		h.eq(mbad, 0, "%s merchants (race, name, position, facing, stock)" % e.n)
	h.eq(_ncols(w) - before, int(fx.cols) - int(_world_fixture_cols()), "same number of new collision circles as the WIP")
	h.ok(Markets.in_safe(w, ms[0].x, ms[0].z) and not Markets.in_safe(w, 0, 0), "inSafe: inside a market, not at the plaza")
	h.eq(fx.inSafe, [false, true], "fixture agrees on inSafe")
	# cleared resources: nothing left standing inside a settlement
	var standing := 0
	for c in w.camps:
		if c.get("civ") == null:
			continue
		for t in w.trees:
			if not t.removed and JS.hypot(t.x - c.x, t.z - c.z) < float(c.R) + 2.5:
				standing += 1
	h.eq(standing, 0, "trees inside the settlements are cleared")
	var again: Array = CivsGen.generate(w)
	h.eq(w.camps.size(), wc.size(), "generate() twice does not add settlements")
	h.ok(again == ms, "generate() twice returns the same markets")


func _world_fixture_cols() -> int:
	var f := FileAccess.open("res://data/world_fixture.json", FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	return int(d.cols)


# ---------------- with the landmarks (as main.gd builds the world: civs first, then landmarks.gd) ----------------
func landmark_tests(h) -> void:
	var w = World.new(World.WORLD_SEED, true)
	var rnd_a: int = w.rnd.a
	CivsGen.generate(w)
	Landmarks.place(w)
	h.eq(w.rnd.a, rnd_a, "w.rnd untouched by civs + landmarks")
	var lms: Array = Landmarks.list(w)
	h.eq(lms.size(), 1, "hill town placed")
	h.eq(w.camps.size(), 6, "4 settlements + 2 goblin camps")
	var sites: Array = []
	for c in w.camps:
		if c.get("civ") != null:
			sites.append([c.x, c.z, float(c.R), String(c.civ)])
	for m in Markets.list(w):
		sites.append([m.x, m.z, float(m.R), String(m.n)])
	h.eq(sites.size(), 6, "4 settlements + 2 markets")
	var on_lm := 0
	var near_poi := 0
	for s in sites:
		var x: float = s[0]
		var z: float = s[1]
		var R: float = s[2]
		for L in lms:
			for ring in [0.0, R * 0.5, R, R + 7]:
				for k in 24:
					var a := k * TAU / 24.0
					if Landmarks.covers(L, x + sin(a) * ring, z + cos(a) * ring, 2.0):
						on_lm += 1
		if JS.hypot(x, z) < Terrain.PLAZA + R + 30:
			near_poi += 1
		for l in w.lairs:
			if JS.hypot(l.x - x, l.z - z) < R + 30:
				near_poi += 1
		for c in w.camps:
			if JS.hypot(c.x - x, c.z - z) > 1e-6 and JS.hypot(c.x - x, c.z - z) < float(c.R) + R + 20:
				near_poi += 1
		if JS.hypot(w.village.x - x, w.village.z - z) < R + 40:
			near_poi += 1
		for r in w.ruins:
			if JS.hypot(r.x - x, r.z - z) < R + 15:
				near_poi += 1
	h.eq(on_lm, 0, "no settlement / market (wall ring + tunnel ring) under the tower or the hill town")
	h.eq(near_poi, 0, "settlements / markets keep clear of plaza, lairs, goblin camps, village, ruins")
	for s in sites:
		var mm: Array = []
		for t in sites:
			if t != s and JS.hypot(float(t[0]) - float(s[0]), float(t[1]) - float(s[1])) < float(t[2]) + float(s[2]) + 20:
				mm.append(t[3])
		h.ok(mm.is_empty(), "%s does not overlap another settlement/market %s" % [s[3], str(mm)])
	market_tests(h, w)
	admin_tests(h, w)


# ---------------- markets ----------------
func market_tests(h, w) -> void:
	var P = w.P
	var m: Dictionary = Markets.list(w)[0]
	var mer: Dictionary = m.mer[0]
	h.eq(mer.race, "elfo", "first stall is the elven merchant")
	h.eq(mer.n, "Ithrael, mercader élfico", "merchant name from MNM/MTIT")
	var dx: float = m.x - mer.x
	var dz: float = m.z - mer.z
	var l := JS.hypot(dx, dz)
	P.pos = Vector3(mer.x + dx / l * 1.8, mer.y, mer.z + dz / l * 1.8)
	w.playing = true
	w.ui_open = false
	h.eq(Interact.prompt_for(w), "[E] Comerciar con Ithrael, mercader élfico", "E prompt near a merchant")
	Interact.interact_other(w)
	h.eq(Interact.ui(w), "inv", "E opens the inventory on the «Comercio» tab (teammate's civs.gd)")
	h.eq(String(w.get_meta("iv_tab", "")), "trade", "trade tab")
	h.ok(load("res://scripts/sim/civs.gd").trade_m(w) == mer, "trading with that merchant")
	Interact.close_ui(w)
	P.inv.moneda = 0
	var pots: int = P.inv.pocion
	h.ok(not Markets.buy(w, mer, "pocion"), "cannot buy without coins")
	h.eq(w.last_msg(), "No tienes suficientes monedas (0 de 12)", "no-coins message")
	P.inv.moneda = 100
	h.ok(Markets.buy(w, mer, "pocion"), "buy a potion")
	h.eq(int(P.inv.moneda), 88, "paid 12 coins")
	h.eq(int(P.inv.pocion), pots + 1, "potion in the bag")
	h.eq(w.last_msg(), "Compras Poción de vida por 12 monedas", "buy message")
	h.ok(Markets.buy(w, mer, "bayas", 5), "buy 5 berries")
	h.eq(int(P.inv.moneda), 78, "5 × 2 coins")
	h.ok(not Markets.buy(w, mer, "katana"), "the elf does not sell katanas (stock = MST.elfo)")
	h.ok(Markets.sell(w, "pocion"), "sell a potion")
	h.eq(int(P.inv.moneda), 82, "sold for floor(12*.4) = 4")
	h.ok(not Markets.sell(w, "moneda"), "coins cannot be sold")
	P.inv.cetro = 0
	h.ok(not Markets.sell(w, "cetro"), "cannot sell what you do not have")
	var vw: Dictionary = Markets.view(w, mer)
	h.eq(vw.buy.size(), 8, "8 items in the elf's stock")
	h.eq(int(vw.coins), 82, "view shows the purse")
	# second market: other merchant names
	if Markets.list(w).size() > 1:
		var m2: Dictionary = Markets.list(w)[1]
		h.eq(m2.mer[2].n, "Thrumbek, herrero enano", "second market: MNM[1]")


# ---------------- admin ----------------
func admin_tests(h, w) -> void:
	var P = w.P
	P.inv.moneda = 0
	h.eq(Admin.run_cmd(w, "/coins 500"), "+500 monedas de oro", "/coins 500")
	h.eq(Admin.run_cmd(w, "/monedas"), "+100 monedas de oro", "/monedas → 100")
	h.eq(int(P.inv.moneda), 600, "coins added")
	var ne: int = w.ents.size()
	P.pos = Vector3(250, Terrain.ground(250, 0), 0)
	Admin.run_cmd(w, "/spawn orco 6")
	var okk: bool = w.ents.size() == ne + 6
	for i in range(ne, w.ents.size()):
		var k: String = w.ents[i].kind
		okk = okk and k.begins_with("orco_") and ["gue", "arq", "cha", "esc", "exp"].has(k.substr(5))
	h.ok(okk, "/spawn orco 6 → random orc roles (never the leader)")
	Admin.run_cmd(w, "/spawn elfos_oscuros 2")
	h.ok(String(w.ents[-1].kind).begins_with("delfo_"), "/spawn elfos_oscuros → delfo_*")
	Admin.run_cmd(w, "/spawn orco_salvaje")
	h.eq(String(w.ents[-1].kind), "orco", "warband orc still spawnable as orco_salvaje")
	var out: String = Admin.run_cmd(w, "/spawn boss reina")
	var o: Dictionary = w.ents[-1]
	h.eq(o.kind, "elfo_rey", "/spawn boss reina → elfo_rey")
	h.ok(int(o.lvl) == 30 and int(o.rar) == 6 and float(o.angry) == 60.0, "leader boss: lvl 30, rar 6, angry 60")
	h.eq(out, "Jefe invocado: Reina élfica", "boss message")
	h.eq(Admin.run_cmd(w, "/spawn boss pato"), "Jefes: dragon, alfa, titan, rey, caudillo, reina, matriarca, rey_enano, arana (Reina Araña)", "Lista de jefes")
	Admin.run_cmd(w, "/tp mercado2")
	var m2: Dictionary = Markets.list(w)[1]
	h.near(P.pos.x, m2.x + 3, 1e-3, "/tp mercado2 x")
	h.near(P.pos.z, m2.z + m2.R - 4, 1e-3, "/tp mercado2 z")
	Admin.run_cmd(w, "/tp enanos")
	var ce = CivsGen.settlement(w, "enano")
	h.near(P.pos.x, ce.x + sin(ce.ga) * (ce.R + 12), 1e-3, "/tp enanos → in front of the dwarven gate")
	h.ok(Admin.run_cmd(w, "/tp nada").begins_with("Lugares: goblin_camp, goblin_city, orcos, elfos"), "places list")
	for e in w.ents.duplicate():
		Mobs.remove_ent(w, e)


# ---------------- AI by role ----------------
func _ai_world():
	var w = World.new(7, false)
	w.spawning = false
	w.day_t = 0.3
	w.P.pos = Vector3(200, Terrain.ground(200, 0), 0)
	w.P.hs = 5.0 # walking: visibility factor 1
	return w


func _mk(w, kind: String, d: float, lvl: int = 10) -> Dictionary:
	var x: float = 200 + d
	var o: Dictionary = Mobs.mk_mob(w, kind, x, 0, null, {"lvl": lvl, "rar": 0})
	o.atk = 0.0
	return o


func ai_tests(h) -> void:
	var w = _ai_world()
	# sight: base 20 (gue); elves ×1.25
	var g := _mk(w, "gob_gue", 22)
	var e := _mk(w, "elfo_gue", 22)
	h.ok(Gob.gob_ai(w, g, 0.016, 1.0, false)[3] == null, "goblin warrior does not see at 22 m (20 m)")
	h.ok(Gob.gob_ai(w, e, 0.016, 1.0, false)[3] != null, "elf warrior sees at 22 m (25 m)")
	# night: dark elves are not hindered
	var w2 = _ai_world()
	var g2 := _mk(w2, "gob_gue", 16)
	var d2 := _mk(w2, "delfo_gue", 16)
	h.ok(Gob.gob_ai(w2, g2, 0.016, 1.0, true)[3] == null, "goblin at night: 20*.6 = 12 m < 16 m")
	h.ok(Gob.gob_ai(w2, d2, 0.016, 1.0, true)[3] != null, "dark elf at night still sees 20 m")
	# shaman heals only its own race
	var w3 = _ai_world()
	var sh := _mk(w3, "delfo_cha", 40)
	var same := _mk(w3, "delfo_gue", 43)
	var other := _mk(w3, "orco_gue", 44)
	var gob := _mk(w3, "gob_gue", 42)
	for q in [same, other, gob]:
		q.hp = q.max * 0.5
	Gob.gob_ai(w3, sh, 0.016, 1.0, false)
	h.ok(same.hp > same.max * 0.5, "dark-elf shaman heals a dark elf")
	h.ok(other.hp == other.max * 0.5 and gob.hp == gob.max * 0.5, "…but not an orc nor a goblin")
	var w3b = _ai_world()
	var gsh := _mk(w3b, "gob_cha", 40)
	var gg := _mk(w3b, "gob_gue", 42)
	var oo := _mk(w3b, "orco_gue", 43)
	gg.hp = gg.max * 0.5
	oo.hp = oo.max * 0.5
	Gob.gob_ai(w3b, gsh, 0.016, 1.0, false)
	h.ok(gg.hp > gg.max * 0.5 and oo.hp == oo.max * 0.5, "goblin shaman heals goblins only")
	# archer shoots arrows; shaman orbs use MOB.oc
	var w4 = _ai_world()
	var ar := _mk(w4, "elfo_arq", 15)
	Gob.gob_ai(w4, ar, 0.016, 1.0, false)
	h.eq(Camps.arrows(w4).size(), 1, "elf archer shoots an arrow at 15 m")
	var ch := _mk(w4, "orco_cha", 12)
	Gob.gob_ai(w4, ch, 0.016, 1.0, false)
	h.ok(w4.orbs.size() == 1 and String(w4.orbs[-1].c) == "#ff5a1a", "orc warlock orb colour = CIV.orco.oc")
	# leader: guard of its own race + slam colour CV.mc
	var w5 = _ai_world()
	var k := _mk(w5, "orco_rey", 5, 40)
	k.angry = 10.0
	k.sk = 0.0
	k.hp = k.max * 0.4
	var ne: int = w5.ents.size()
	w5.P.pos = Vector3(200, Terrain.ground(200, 0), 0)
	Gob.gob_ai(w5, k, 0.016, 1.0, false)
	var guard: Array = []
	for i in range(ne, w5.ents.size()):
		guard.append(w5.ents[i].kind)
	h.eq(guard, ["orco_exp", "orco_gue", "orco_gue"], "Caudillo orco summons CV.k[exp], CV.k[gue] ×2")
	h.ok(w5.msgs.has("¡Caudillo orco llama a su guardia!"), "summon message uses mobName")
	var tele := false
	for ev in w5.events:
		if ev.k == "tele" and ev.c == "#ff8a4a":
			tele = true
	h.ok(tele, "slam telegraph in CIV.orco.mc")
	k.st_t = 0.0
	Gob.gob_ai(w5, k, 0.016, 1.0, false)
	var boom := false
	for ev in w5.events:
		if ev.k == "boom" and ev.c == "#ff8a4a":
			boom = true
	h.ok(boom, "slam boom in CIV.orco.mc")
	# goblin king: guard and colours of CIV.gob
	var w6 = _ai_world()
	var gk := _mk(w6, "gob_rey", 5, 40)
	gk.angry = 10.0
	gk.sk = 0.0
	gk.hp = gk.max * 0.4
	Gob.gob_ai(w6, gk, 0.016, 1.0, false)
	h.ok(w6.msgs.has("¡Rey goblin llama a su guardia!"), "goblin king summon message")
	var gt := false
	for ev in w6.events:
		if ev.k == "tele" and ev.c == "#9adf3a":
			gt = true
	h.ok(gt, "goblin king telegraph in CIV.gob.mc (#9adf3a, as in the WIP)")
	# races only hunt players/pets, never each other (targetFor)
	var w7 = _ai_world()
	w7.P.pos = Vector3(-200, Terrain.ground(-200, 0), 0)
	var a1 := _mk(w7, "orco_gue", 0)
	var a2 := _mk(w7, "elfo_gue", 3)
	a1.angry = 30.0
	h.ok(Gob.gob_ai(w7, a1, 0.016, 1.0, false)[3] == null, "an angry orc next to an elf does not target it")
	h.ok(a2.hp == a2.max, "elf untouched")


# ---------------- settlements behave like camps ----------------
func _civ_camp(w, civ: String) -> Dictionary:
	var D: Dictionary = CivsGen.TS[civ]
	var x := 230.0
	var z := 0.0
	var c := {"i": w.camps.size(), "civ": civ, "art": D.art, "lvl": D.lvl, "n": D.n, "R": float(D.R), "ga": 0.0, "alarm": 0.0, "seen": 99.0,
		"pop": false, "cd": 0.0, "rt": 0.0, "king_out": false, "gate": 0.0, "found": false, "gcols": [], "cleared": false,
		"x": x, "z": z, "h": Terrain.height(x, z), "hall": {"x": x - 8, "z": z}, "fire": {"x": x, "y": 0.0, "z": z},
		"towers": [{"x": x + 10, "y": 6.0, "z": z + 20}, {"x": x - 10, "y": 6.0, "z": z + 20}]}
	w.camps.append(c)
	return c


func camp_tests(h) -> void:
	var w = World.new(3, false)
	w.spawning = false
	w.P.pos = Vector3(200, Terrain.ground(200, 0), 0)
	var c := _civ_camp(w, "enano")
	Camps.populate_camp(w, c)
	var kinds := {}
	var king = null
	var perched := 0
	for o in w.ents:
		kinds[o.kind] = int(kinds.get(o.kind, 0)) + 1
		if o.get("king", false):
			king = o
		if o.get("perch") != null:
			perched += 1
	h.eq(w.ents.size(), 2 + 14 + 1, "lvl 48 settlement: 2 tower archers + 14 + leader")
	var all_dwarf := true
	for k in kinds:
		all_dwarf = all_dwarf and String(k).begins_with("enano_")
	h.ok(all_dwarf, "every inhabitant is a dwarf kind")
	h.eq(int(kinds.get("enano_arq", 0)), 2 + 2, "2 perched + 2 crossbowmen")
	h.eq(perched, 2, "tower archers are perched")
	h.ok(king != null and king.kind == "enano_rey" and int(king.lvl) == 60 and int(king.rar) == 6, "Rey enano at lvl+12, rar 6")
	Camps.raise_alarm(w, c, 1)
	h.eq(w.last_msg(), "¡Te han descubierto! Suena la alarma en la fortaleza enana", "alarm 1 message with the article")
	Camps.raise_alarm(w, c, 40)
	h.eq(w.last_msg(), "¡Cierran las puertas de la fortaleza enana!", "alarm 40 message")
	Camps.raise_alarm(w, c, 60)
	h.eq(w.last_msg(), "¡El rey enano sale a combatir!", "alarm 100 message: CIV.the + lead")
	h.ok(c.king_out, "leader out")
	# reinforcements of the race
	c.rt = 0.0
	var ne: int = w.ents.size()
	Camps.update_camps(w, 0.016)
	var rk := true
	for i in range(ne, w.ents.size()):
		rk = rk and String(w.ents[i].kind).begins_with("enano_") and ["enano_gue", "enano_exp", "enano_arq", "enano_esc"].has(w.ents[i].kind)
	h.ok(w.ents.size() == ne + 2 and rk, "alarm ≥ 60: 2 reinforcements of the race (gue/exp/arq/esc)")
	# cleared: 'arrasada' for 'la'
	for o in w.ents.duplicate():
		Mobs.remove_ent(w, o)
	Camps.update_camps(w, 0.016)
	h.ok(w.msgs.has("¡Fortaleza enana arrasada!"), "cleared message (la → arrasada)")
	var c2 := _civ_camp(w, "elfo")
	c2.pop = true
	Camps.update_camps(w, 0.016)
	h.ok(w.msgs.has("¡Santuario élfico arrasado!"), "cleared message (el → arrasado)")
	# goblin camp messages (WIP strings)
	var gc := {"i": w.camps.size(), "lvl": 8, "n": "Campamento goblin", "R": 20.0, "alarm": 0.0, "seen": 99.0, "pop": true, "king_out": false, "x": 210.0, "z": 0.0}
	w.camps.append(gc)
	Camps.raise_alarm(w, gc, 100)
	h.ok(w.msgs.has("¡Te han descubierto! Suena la alarma en el campamento goblin"), "goblin alarm message unchanged")
	h.ok(w.msgs.has("¡Cierran las puertas del campamento!"), "goblin gate message unchanged")
	h.eq(w.last_msg(), "¡El rey goblin sale a combatir!", "goblin king message (WIP)")
	# tunnels
	w.tunnels = [{"x": 0.0, "z": 50.0, "y": 0.0, "ex": 0.0, "ez": 53.0, "n": "Túnel enano", "camp": 0}, {"x": 100.0, "z": 50.0, "y": 0.0, "ex": 100.0, "ez": 53.0, "n": "Túnel orco", "camp": null}]
	Camps.use_tunnel(w, w.tunnels[0])
	h.eq(w.last_msg(), "Sales por el túnel orco: tus perseguidores te pierden el rastro", "tunnel message (WIP)")


# ---------------- drops ----------------
func drop_tests(h) -> void:
	var w = World.new(11, false)
	w.P.pos = Vector3(200, Terrain.ground(200, 0), 0)
	var o: Dictionary = Mobs.mk_mob(w, "orco_rey", 205, 0, null, {"lvl": 40, "rar": 6})
	Combat.kill(w, o)
	var got := {}
	for l in w.loot:
		got[l.item] = int(got.get(l.item, 0)) + int(l.n)
	h.ok(got.has("moneda") and got.moneda >= 31 and got.moneda <= 51, "Caudillo orco drops 30-50 (+1 rarity) coins: %s" % str(got.get("moneda")))
	h.ok(got.has("oro") and got.has("granpocion"), "…and the race's leader drops")
	h.ok(w.msgs.has("Caudillo orco derrotado"), "kill message uses the race name")
	w.loot.clear()
	var g: Dictionary = Mobs.mk_mob(w, "gob_esc", 205, 0, null, {"lvl": 5, "rar": 6})
	Combat.kill(w, g)
	var gm := 0
	for l in w.loot:
		if l.item == "moneda":
			gm += int(l.n)
	h.ok(gm >= 2 and gm <= 4, "goblins drop 1-3 (+1) coins: %d" % gm)
	# picking up loot adds to P.inv.moneda
	w.P.inv.moneda = 0
	for l in w.loot:
		l.x = w.P.pos.x
		l.z = w.P.pos.z
		l.y = w.P.pos.y
		l.t = 5.0
	for i in 5:
		Combat.update_loot(w, 0.1, 1.0)
	h.eq(int(w.P.inv.moneda), gm, "coins picked up into P.inv.moneda")


# ---------------- save / load ----------------
func save_tests(h) -> void:
	var w = World.new(5, false)
	w.P.inv.moneda = 321
	h.ok(SaveGame.save(w, SAVE_PATH), "save with coins")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	h.eq(int(raw.inv.moneda), 321, "coins stored in inv.moneda")
	var w2 = World.new(5, false)
	h.ok(SaveGame.load_game(w2, SAVE_PATH), "load")
	h.eq(int(w2.P.inv.moneda), 321, "coins restored")
	raw.inv.erase("moneda")
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	var w3 = World.new(5, false)
	SaveGame.load_game(w3, SAVE_PATH)
	h.eq(int(w3.P.inv.moneda), 0, "an old save without coins loads with 0")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	h.ok(not FileAccess.file_exists(SAVE_PATH), "test save deleted")
