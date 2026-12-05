## Civilisations: territories (settlements) of the four races and the neutral markets.
## Port of the WIP site/mundo_razas_wip.html, "territorios de las razas y mercados neutrales" (~1175-1286).
## "Territorios y mercados usan su propio generador aleatorio (rr) para no mover el resto del mundo":
## everything here draws from rr = mulberry(31337), never from w.rnd (asserted by tests/test_civs.gd), and
## the draws that only feed visuals (wall tilt / height of the orc and dark-elf palisades) are kept, so
## the markets land where the browser puts them. Verified against data/civ_fixture.json
## (tools/extract_civs.mjs runs the WIP's own generation under node).
## Call generate(w) ONCE after worldgen.gd (and after Landmarks.place(w): the settlements keep clear of the
## Sant Ferran castle and of the plaza, which the browser does not have to). Pure data, no nodes, no w.rnd.
##
## Settlements are appended to w.camps (goblin camp fields + civ fields, see FIELDS below), so camps.gd /
## goblin_ai.gd run them exactly like goblin camps; their tunnels go to w.tunnels and traps to w.traps.
## Markets live in w.get_meta("markets") (Markets.list(w), scripts/sim/markets.gd).
## Removed resources (trees/rocks/bushes cleared by `clr`) are flagged removed + collider off, like worldgen.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const T := preload("res://scripts/world/terrain.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")

const SEED := 31337
const HALF := T.HALF
const RACES := ["orco", "elfo", "delfo", "enano"]

## const TS={...} (sim fields; colours kept as strings for the visual layer: tc torch, fc/fg fire, ban banner)
const TS := {
	"orco": {"n": "Fortaleza orca", "art": "la", "lvl": 32, "R": 25, "d0": 120.0, "d1": 275.0, "flat": 11.0, "tc": "#ff6a30", "fc": "#ff7a3a", "fg": "#ff7a3a", "ban": "#8a1a14", "tn": "Túnel orco"},
	"elfo": {"n": "Santuario élfico", "art": "el", "lvl": 40, "R": 24, "d0": 110.0, "d1": 270.0, "flat": 10.0, "tc": "#9affc8", "fc": "#9affe0", "fg": "#7affd0", "ban": "#2a7a4a", "tn": "Túnel élfico"},
	"delfo": {"n": "Ciudadela oscura", "art": "la", "lvl": 58, "R": 25, "d0": 170.0, "d1": 285.0, "flat": 12.0, "tc": "#b060ff", "fc": "#c080ff", "fg": "#a050ff", "ban": "#5a1a8a", "tn": "Túnel oscuro"},
	"enano": {"n": "Fortaleza enana", "art": "la", "lvl": 48, "R": 24, "d0": 110.0, "d1": 285.0, "flat": 16.0, "tc": "#ffb060", "fc": "#ffa040", "fg": "#ff9a40", "ban": "#1a3a7a", "tn": "Túnel enano"},
}
## wall segment spacing (metres along the ring) and collider radius per race
const WALL_STEP := {"orco": 1.0, "elfo": 2.0, "delfo": 1.25, "enano": 2.2}
const WALL_COL := {"orco": 0.55, "elfo": 1.15, "delfo": 0.75, "enano": 1.25}
## leader's hall radius (orc great house 3.8, elven tree 2.4, dark pyramid 2.8, dwarven hall 3.25)
const HALL_RAD := {"orco": 3.8, "elfo": 2.4, "delfo": 2.8, "enano": 3.25}
const TOWER_H := 6.0
## centre piece glow height above ground (fy): orc bonfire 1, moon fountain .8, obelisk 4.8, brazier 1.2
const FIRE_DY := {"orco": 1.0, "elfo": 0.8, "delfo": 4.8, "enano": 1.2}

## mercados
const MARKET_DEFS := [["Bazar de los Cuatro Caminos", 95.0, 165.0], ["Mercado del Paso", 170.0, 255.0]]
const MARKET_R := 18.0
const MST := {
	"elfo": ["bayas", "madera", "pocion", "elixir", "seda", "botas", "aprendiz", "baston"],
	"orco": ["carne", "asado", "cuero", "quitina", "lanza", "hacha", "armcuero", "granpocion"],
	"enano": ["piedra", "hierro", "oro", "daga", "katana", "espada", "mandoble", "armhierro"],
	"delfo": ["cristal", "chispa", "veneno", "fhielo", "oscura", "nrayo", "cetro", "h_fuego", "h_hielo", "h_veneno", "h_rayo", "h_oscuro"],
}
const MNM := [{"elfo": "Ithrael", "orco": "Grokka", "enano": "Borgra", "delfo": "Zyreth"}, {"elfo": "Sylwen", "orco": "Urzag", "enano": "Thrumbek", "delfo": "Nyssara"}]
const MTIT := {"elfo": "mercader élfico", "orco": "mercader orco", "enano": "herrero enano", "delfo": "mercader de las sombras"}
## stall roof colour per race (RC); stalls 4 and 5 have no merchant (gold / cream roofs, barrels)
const RC := {"elfo": "#2a8a4a", "orco": "#9a2a1a", "enano": "#2a4a9a", "delfo": "#6a2a9a"}
const STALLS := ["elfo", "orco", "enano", "delfo", "", ""]

## Godot-only keep-out (the browser has neither): castle footprint radius + margin, plaza + margin.
const CASTLE_MARGIN := 12.0
const PLAZA_MARGIN := 30.0


## Generates the settlements and markets once (a second call does nothing). Returns the markets.
static func generate(w) -> Array:
	if w.has_meta("markets"):
		return w.get_meta("markets")
	var rr = JS.mulberry(SEED)
	var markets: Array = []
	w.set_meta("markets", markets)
	var ctx := {"w": w, "rr": rr, "markets": markets, "castles": Landmarks.list(w), "forest": _tree_grid(w)}
	for civ in RACES:
		var D: Dictionary = TS[civ]
		var R: float = float(D.R)
		var c = _spot(ctx, R, D.d0, D.d1, D.flat, civ)
		if c == null:
			continue
		_build_settlement(w, rr, c, civ, D)
	for mi in MARKET_DEFS.size():
		_build_market(ctx, mi)
	w.set_meta("civ_rr", rr) # the territory generator after generation (tests compare its next draws)
	return markets


## Settlement of a race (w.camps entry with c.civ == race), or null.
static func settlement(w, race: String):
	for c in w.camps:
		if String(c.get("civ", "")) == race:
			return c
	return null


# ---------------- helpers ----------------
static func _H(x: float, z: float) -> float:
	return T.height(x, z)


## trees bucketed on a 16 m grid (forestN counts every tree, removed or not, like the browser)
static func _tree_grid(w) -> Dictionary:
	var g := {}
	for t in w.trees:
		var k := Vector2i(int(floorf(float(t.x) / 16.0)), int(floorf(float(t.z) / 16.0)))
		if not g.has(k):
			g[k] = []
		g[k].append(t)
	return g


## const forestN=(x,z)=>{let n=0;for(const t of trees)if(Math.abs(t.x-x)<38&&Math.abs(t.z-z)<38)n++;return n}
static func _forest_n(ctx: Dictionary, x: float, z: float) -> int:
	var g: Dictionary = ctx.forest
	var n := 0
	for i in range(int(floorf((x - 38) / 16.0)), int(floorf((x + 38) / 16.0)) + 1):
		for j in range(int(floorf((z - 38) / 16.0)), int(floorf((z + 38) / 16.0)) + 1):
			for t in g.get(Vector2i(i, j), []):
				if absf(float(t.x) - x) < 38 and absf(float(t.z) - z) < 38:
					n += 1
	return n


## const far=(x,z,R,f)=>ruins|LAIRS|VILLAGE|CAMPS|MARKETS too close (+ Godot-only castle and plaza)
static func _far(ctx: Dictionary, x: float, z: float, R: float, f: float) -> bool:
	var w = ctx.w
	for r in w.ruins:
		if JS.hypot(r.x - x, r.z - z) < (R + 28) * f:
			return true
	for l in w.lairs:
		if JS.hypot(l.x - x, l.z - z) < (R + 50) * f:
			return true
	var V = w.village
	if V != null and JS.hypot(V.x - x, V.z - z) < (R + 65) * f:
		return true
	for q in w.camps:
		if JS.hypot(q.x - x, q.z - z) < (float(q.R) + R + 45) * f:
			return true
	for m in ctx.markets:
		if JS.hypot(m.x - x, m.z - z) < (float(m.R) + R + 50) * f:
			return true
	# Godot-only: never on the Sant Ferran castle (landmarks.gd) nor next to the plaza
	for L in ctx.castles:
		if JS.hypot(float(L.x) - x, float(L.z) - z) < float(L.r) + R + CASTLE_MARGIN and _on_castle(L, x, z, R):
			return true
	if JS.hypot(x, z) < T.PLAZA + R + PLAZA_MARGIN:
		return true
	return false


## true when a site of radius R (plus its tunnel/traps ring and a margin) touches the castle's works.
static func _on_castle(L: Dictionary, x: float, z: float, R: float) -> bool:
	if Landmarks.covers(L, x, z, R + CASTLE_MARGIN):
		return true
	for ring in [R * 0.5, R, R + CASTLE_MARGIN]:
		for k in 16:
			var a := k * TAU / 16.0
			if Landmarks.covers(L, x + sin(a) * ring, z + cos(a) * ring, 4.0):
				return true
	return false


static func _score(ctx: Dictionary, civ: String, x: float, z: float, h: float) -> float:
	match civ:
		"orco":
			return T.des_w(x, z) * 14
		"elfo":
			return _forest_n(ctx, x, z) * 0.2 - (T.des_w(x, z) + T.sno_w(x, z)) * 20
		"delfo":
			return T.sno_w(x, z) * 8 + JS.hypot(x, z) / 60
	return minf(h, 45) / 4


## const spot=(R,d0,d1,flat,score)=>… the flattest, best-scoring site (2 passes × 2200 tries, 2 rr each)
static func _spot(ctx: Dictionary, R: float, d0: float, d1: float, flat: float, civ: String):
	var rr = ctx.rr
	var best = null
	var bs := -1e9
	var pass_ := 0
	while pass_ < 2 and best == null:
		for t in 2200:
			var a: float = rr.next() * 6.283
			var d: float = d0 + rr.next() * (d1 - d0)
			var x := sin(a) * d
			var z := cos(a) * d
			var h := _H(x, z)
			if h < 2 or absf(x) > HALF - R - 22 or absf(z) > HALF - R - 22 or _far(ctx, x, z, R, 0.75 if pass_ else 1.0):
				continue
			var mn := 1e9
			var mx := -1e9
			for k in 12:
				var hh := _H(x + sin(k * 0.524) * (R + 4), z + cos(k * 0.524) * (R + 4))
				mn = minf(mn, hh)
				mx = maxf(mx, hh)
			if mn < 1.4 or mx - mn > flat * (1 + pass_ * 0.8):
				continue
			var s := _score(ctx, civ, x, z, h) - (mx - mn) * 0.3
			if s > bs:
				bs = s
				best = {"x": x, "z": z, "h": h}
		pass_ += 1
	return best


## const clr=(x,z,r)=>… setRes(tree|rock|bush,i,false) inside r (removed for good)
static func _clr(w, x: float, z: float, r: float) -> void:
	for arr in [w.trees, w.rocks, w.bushes]:
		for o in arr:
			if JS.hypot(o.x - x, o.z - z) < r:
				o.removed = true
				if o.get("col") != null:
					o.col.off = true


# ---------------- settlements ----------------
static func _build_settlement(w, rr, c: Dictionary, civ: String, D: Dictionary) -> void:
	var cols = w.cols
	var R: float = float(D.R)
	var ga := atan2(-float(c.x), -float(c.z))
	var cx: float = c.x
	var cz: float = c.z
	c.merge({"i": w.camps.size(), "civ": civ, "art": D.art, "lvl": D.lvl, "n": D.n, "R": R, "ga": ga, "alarm": 0.0, "seen": 99.0,
		"pop": false, "cd": 0.0, "rt": 0.0, "king_out": false, "gate": 0.0, "found": false, "towers": [], "torches": [], "gcols": [],
		"cleared": false, "tc": D.tc, "fc": D.fc, "fg": D.fg, "ban": D.ban,
		"wall": [], "gate_posts": [], "houses": [], "torch_pos": [], "trap_list": []})
	_clr(w, cx, cz, R + (3.0 if civ == "elfo" else 7.0))
	# muralla: segments every WALL_STEP m, a gap of 2.6/R rad each side of the gate; tilt/height draws
	var step: float = float(WALL_STEP[civ]) / R
	var segs: Array = []
	var a := 0.0
	while a < 6.283:
		if absf(JS.wrap_a(a - ga)) > 2.6 / R:
			segs.append(a)
		a += step
	var tilt := civ == "orco" or civ == "delfo"
	for sa in segs:
		var px: float = cx + sin(sa) * R
		var pz: float = cz + cos(sa) * R
		# eu.set(tilt?(rr()-.5)*.16:0, civ==='orco'?rr()*6:a, tilt?(rr()-.5)*.16:0) — argument order
		var rx: float = (rr.next() - 0.5) * 0.16 if tilt else 0.0
		var ry: float = rr.next() * 6 if civ == "orco" else float(sa)
		var rz: float = (rr.next() - 0.5) * 0.16 if tilt else 0.0
		var sy := 1.0
		if civ == "delfo":
			sy = 0.8 + rr.next() * 0.5
		elif civ == "orco":
			sy = 0.85 + rr.next() * 0.3
		c.wall.append({"a": sa, "x": px, "z": pz, "y": _H(px, pz) - 0.3, "rx": rx, "ry": ry, "rz": rz, "sy": sy})
		cols.add_col(px, pz, WALL_COL[civ])
	# puerta (se cierra con la alarma: gcols, same as goblin camps)
	var gx: float = cx + sin(ga) * R
	var gz: float = cz + cos(ga) * R
	var gy := _H(gx, gz)
	var tx := cos(ga)
	var tz := -sin(ga)
	for s in [-1, 1]:
		var px: float = gx + tx * s * 2.8
		var pz: float = gz + tz * s * 2.8
		c.gate_posts.append({"x": px, "z": pz, "y": _H(px, pz)})
		cols.add_col(px, pz, 0.85)
	c.gy = gy
	c.gate_pos = {"x": gx, "z": gz}
	var k := -1.5
	while k <= 1.5:
		var o: Dictionary = cols.add_col(gx + tx * k * 1.25, gz + tz * k * 1.25, 0.75)
		o.off = true
		c.gcols.append(o)
		k += 1
	# torres con arqueros
	for s in [-1, 1]:
		var ta: float = ga + s * 0.62
		var x: float = cx + sin(ta) * (R - 2.6)
		var z: float = cz + cos(ta) * (R - 2.6)
		var y := _H(x, z)
		cols.add_col(x, z, 1.45)
		c.towers.append({"x": x, "y": y + TOWER_H + 0.12, "z": z, "a": ta, "gy": y})
	# casas
	for i in 6:
		var ha: float = ga + 1.15 + i * (6.283 - 2.3) / 5
		var r: float = R * (0.5 + (i % 2) * 0.18)
		var x: float = cx + sin(ha) * r
		var z: float = cz + cos(ha) * r
		if absf(JS.wrap_a(ha - (ga + PI))) < 0.5:
			continue
		c.houses.append({"x": x, "z": z, "y": _H(x, z), "a": ha})
		cols.add_col(x, z, 2)
	# salón del líder
	var ah: float = ga + PI
	var hx: float = cx + sin(ah) * R * 0.52
	var hz: float = cz + cos(ah) * R * 0.52
	var rad: float = HALL_RAD[civ]
	cols.add_col(hx, hz, rad)
	c.hall = {"x": hx - sin(ah) * (rad + 1.8), "z": hz - cos(ah) * (rad + 1.8)}
	c.hall_b = {"x": hx, "z": hz, "y": _H(hx, hz), "a": ah, "rad": rad}
	# centro: hoguera orca, fuente lunar élfica, obelisco oscuro o brasero enano (fy = glow height)
	var y0 := _H(cx, cz)
	var fy: float = y0 + float(FIRE_DY[civ])
	c.fire = {"x": cx, "y": fy - 0.6, "z": cz}
	cols.add_col(cx, cz, 2.0 if civ == "elfo" else 1.2)
	# antorchas (visual only: positions for the scene)
	for kk in 7:
		var ta2: float = ga + 0.35 + kk * (6.283 - 0.7) / 6
		var x: float = cx + sin(ta2) * (R - 1.8)
		var z: float = cz + cos(ta2) * (R - 1.8)
		c.torch_pos.append({"x": x, "z": z, "y": _H(x, z) + 2.75})
	# túnel (montículo detrás del salón)
	var tx3: float = cx + sin(ah) * (R + 7)
	var tz3: float = cz + cos(ah) * (R + 7)
	cols.add_col(tx3, tz3, 1.9)
	w.tunnels.append({"x": tx3, "z": tz3, "y": _H(tx3, tz3), "ex": tx3 + sin(ah) * 3.4, "ez": tz3 + cos(ah) * 3.4, "n": D.tn, "camp": c.i, "civ": civ, "ry": ah})
	# trampas de pinchos delante de la puerta
	for kk in 5:
		var pa: float = ga + (1 if kk % 2 else -1) * (0.08 + 0.06 * kk)
		var r: float = R + 3 + kk * 1.3
		var x: float = cx + sin(pa) * r
		var z: float = cz + cos(pa) * r
		var tp := {"x": x, "z": z, "y": _H(x, z), "cd": 0.0, "t": 0.0, "lvl": D.lvl, "civ": civ}
		w.traps.append(tp)
		c.trap_list.append(tp)
	w.camps.append(c)


# ---------------- markets ----------------
static func _build_market(ctx: Dictionary, mi: int) -> void:
	var w = ctx.w
	var rr = ctx.rr
	var nm: String = MARKET_DEFS[mi][0]
	var d0: float = MARKET_DEFS[mi][1]
	var d1: float = MARKET_DEFS[mi][2]
	var R := MARKET_R
	var m = null
	var bs := -1e9
	var pass_ := 0
	while pass_ < 2 and m == null:
		for t in 2000:
			var a: float = rr.next() * 6.283
			var d: float = d0 + rr.next() * (d1 - d0)
			var x := sin(a) * d
			var z := cos(a) * d
			var h := _H(x, z)
			if h < 2 or h > 32 or absf(x) > HALF - 50 or absf(z) > HALF - 50 or _far(ctx, x, z, R, 0.75 if pass_ else 1.0):
				continue
			var mn := 1e9
			var mx := -1e9
			for k in 10:
				var hh := _H(x + sin(k * 0.628) * (R + 2), z + cos(k * 0.628) * (R + 2))
				mn = minf(mn, hh)
				mx = maxf(mx, hh)
			if mn < 1.5 or mx - mn > 5 * (1 + pass_):
				continue
			var s := -(mx - mn) - T.slope_at(x, z) * 4
			if s > bs:
				bs = s
				m = {"x": x, "z": z, "h": h}
		pass_ += 1
	if m == null:
		return
	m.merge({"i": ctx.markets.size(), "n": nm, "R": R, "mer": [], "stalls": []})
	_clr(w, m.x, m.z, R + 3)
	var cols = w.cols
	cols.add_col(m.x, m.z, 2.2) # fuente con cristal
	for k in STALLS.size():
		var race: String = STALLS[k]
		var a: float = k / 6.0 * 6.283 + 0.52
		var sx: float = m.x + sin(a) * 9
		var sz: float = m.z + cos(a) * 9
		var ccx: float = m.x + sin(a) * 7.9
		var ccz: float = m.z + cos(a) * 7.9
		cols.add_col(ccx, ccz, 1.1)
		cols.add_col(ccx + cos(a), ccz - sin(a), 0.8)
		cols.add_col(ccx - cos(a), ccz + sin(a), 0.8)
		m.stalls.append({"race": race, "a": a, "x": sx, "z": sz, "y": _H(sx, sz), "cx": ccx, "cz": ccz, "cy": _H(ccx, ccz)})
		if race == "":
			continue
		var vx: float = m.x + sin(a) * 9.6
		var vz: float = m.z + cos(a) * 9.6
		cols.add_col(vx, vz, 0.5)
		m.mer.append({"race": race, "n": "%s, %s" % [MNM[mi][race], MTIT[race]], "x": vx, "z": vz, "y": _H(vx, vz), "ry": a + PI,
			"stock": MST[race].duplicate(), "market": m.i, "i": m.mer.size()})
	ctx.markets.append(m)
