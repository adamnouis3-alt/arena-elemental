## Seeded world generation. Replays, in the reference's order, every top-level use of the world RNG
## `rnd = mulberry(20261204)` in mundo.html (lines ~377-1150 and ~1523), including the draws that only
## feed visuals (stars, clouds, flower colours, stone/wood canvas noise, instance rotations/colours), so the
## layout of ruins, golems, trees, cacti, rocks/ores, bushes, boss lairs, the village, chests, goblin
## camps, tunnels and traps — and the RNG state afterwards — match the browser exactly.
## Collision circles are added exactly where the reference calls addCol (bushes/chests use `blocked`).
## Verified by tests/test_worldgen.gd against data/world_fixture.json (tools/extract_world.mjs).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const T := preload("res://scripts/world/terrain.gd")
const Ref := preload("res://scripts/data/ref_data.gd")

const PLAZA := T.PLAZA


static func _hyp(x: float, z: float) -> float:
	return JS.hypot(x, z)


static func _burn(w, n: int) -> void:
	for i in n:
		w.r()


static func _near_any(arr: Array, x: float, z: float, d: float) -> bool:
	for o in arr:
		if _hyp(o.x - x, o.z - z) < d:
			return true
	return false


## Clears resources in a radius (setRes(kind,i,false) during generation = removed for good).
static func _clear(w, x: float, z: float, r_tree: float, r_rock: float, r_bush: float) -> void:
	for t in w.trees:
		if _hyp(t.x - x, t.z - z) < r_tree:
			t.removed = true
			t.col.off = true
	for q in w.rocks:
		if _hyp(q.x - x, q.z - z) < r_rock:
			q.removed = true
			if q.col != null:
				q.col.off = true
	for b in w.bushes:
		if _hyp(b.x - x, b.z - z) < r_bush:
			b.removed = true
			b.col.off = true


static func generate(w) -> void:
	var K := T.map_k() # 1 en la planta 1: su generación no cambia
	var cols = w.cols
	# --- cielo: estrellas (1600 x 2) y nubes (46 x 5) — visual only
	_burn(w, 1600 * 2)
	_burn(w, 46 * 5)
	# --- flores (hierba): placement loop + one colour draw each
	var fl := 0
	var t := 0
	while fl < int(2600 * K * K) and t < int(40000 * K * K):
		t += 1
		var x: float = (w.r() - 0.5) * (T.S - 60)
		var z: float = (w.r() - 0.5) * (T.S - 60)
		var h := T.height(x, z)
		if h < 1.4 or h > 30 or _hyp(x, z) < PLAZA + 3 or T.des_w(x, z) > 0.3 or T.sno_w(x, z) > 0.3 or T.slope_at(x, z) > 0.5 or T.reserved(x, z, 1):
			continue
		if T.fbm(x / 40 + 9, z / 40, 2) < 0.05:
			continue
		fl += 1
	w.flower_count = fl
	_burn(w, fl)
	# --- santuario: textura de piedra (9000 x 5), pilares de los elementos
	_burn(w, 9000 * 5)
	for i in 6:
		var a := i / 6.0 * PI * 2 + PI / 6
		cols.add_col_h(sin(a) * 21, cos(a) * 21, 1, 10.0) # pillar + cap + crystal (world_props.gd: up to PLAZA_Y + 9.6)
	# --- ruinas antiguas
	var n := 0
	t = 0
	while n < 7 and t < 400:
		t += 1
		var a: float = w.r() * 6.283
		var d: float = (90 + w.r() * 150) * K
		var x := sin(a) * d
		var z := cos(a) * d
		var h := T.height(x, z)
		if h < 1.5 or h > 30 or T.slope_at(x, z) > 0.35 or _near_any(w.ruins, x, z, 60) or T.reserved(x, z, 18):
			continue
		w.ruins.append({"x": x, "z": z})
		n += 1
		var cnt := 4 + int(w.r() * 4)
		for i in cnt:
			var aa := i / float(cnt) * 6.283
			var px := x + sin(aa) * 7
			var pz := z + cos(aa) * 7
			var ph: float = 1.5 + w.r() * 6 # ph (world_props.gd: pillar ph - .3 above the ground)
			w.r() # rotation.z
			cols.add_col(px, pz, 0.9).h = ph - 0.3 # free-run (freerun.gd): height to get over
		for i in 5:
			var bx: float = x + (w.r() - 0.5) * 14
			var bz: float = z + (w.r() - 0.5) * 14
			var s: float = 0.8 + w.r() * 1.2
			_burn(w, 3) # rotation
			cols.add_col(bx, bz, s * 0.8).h = s * 0.8 # fallen block: top .8·s above the ground (freerun.gd vaults it)
	# --- gólems de práctica: sitios
	var spots: Array = []
	t = 0
	while spots.size() < 12 and t < 2000:
		t += 1
		var a: float = w.r() * 6.283
		var d: float = 34 + w.r() * 70
		var x := sin(a) * d
		var z := cos(a) * d
		var h := T.height(x, z)
		if h < 1.2 or h > 22 or T.slope_at(x, z) > 0.4 or _near_any(spots, x, z, 9) or T.reserved(x, z, 3):
			continue
		spots.append({"x": x, "z": z})
	for r in w.ruins:
		spots.append({"x": r.x + 3, "z": r.z - 2})
	w.golem_spots = spots
	# --- árboles y cactus
	t = 0
	while w.trees.size() < int(1500 * K * K) and t < int(60000 * K * K):
		t += 1
		var x: float = (w.r() - 0.5) * (T.S - 50)
		var z: float = (w.r() - 0.5) * (T.S - 50)
		var h := T.height(x, z)
		if h < 1.6 or h > 42 or _hyp(x, z) < 36 or T.slope_at(x, z) > 0.65 or T.reserved(x, z, 3):
			continue
		if T.des_w(x, z) > 0.45:
			if w.r() < 0.05 and w.cacti.size() < 260:
				w.cacti.append({"x": x, "z": z, "h": h})
			continue
		if T.fbm(x / 90 + 40, z / 90, 3) < -0.02 and w.r() < 0.85:
			continue
		if _near_any(spots, x, z, 5) or _near_any(w.ruins, x, z, 12):
			continue
		var s: float = 0.75 + w.r() * 0.7
		var sn := T.sno_w(x, z)
		var k := 0 if (h > 24 or sn > 0.3 or w.r() < 0.5) else 1
		w.trees.append({"x": x, "z": z, "h": h, "s": s, "k": k, "sn": sn, "removed": false, "hp": 4, "rot": 0.0, "sy": 1.0, "c": Color.WHITE})
	for i in w.trees.size():
		var tr: Dictionary = w.trees[i]
		tr.rot = w.r() * 6.28
		tr.sy = tr.s * (0.9 + w.r() * 0.3)
		tr.col = cols.set_h(cols.add_col(tr.x, tr.z, 0.35 * tr.s, "tree", i), 7.4 * tr.sy, tr.h - 0.2) # crown top (world_props.gd)
		if not tr.k:
			var c := Color(0.11 + w.r() * 0.05, 0.26 + w.r() * 0.08, 0.13).srgb_to_linear()
			if tr.sn > 0.3:
				c = c.lerp(Color(0.85, 0.9, 0.95), 0.55 * tr.sn)
			tr.c = c
		else:
			var au: float = w.r()
			tr.c = Color(0.22 + w.r() * 0.1 + (0.35 if au < 0.12 else 0.0), 0.42 + w.r() * 0.12 - (0.1 if au < 0.12 else 0.0), 0.13).srgb_to_linear()
	for i in w.cacti.size():
		var c: Dictionary = w.cacti[i]
		c.rot = w.r() * 6.28
		c.s = 0.8 + w.r() * 0.6
		cols.set_h(cols.add_col(c.x, c.z, 0.4 * c.s, "cactus", i), 3.0 * c.s)
	# --- rocas y vetas
	var i_r := 0
	t = 0
	while i_r < int(380 * K * K) and t < int(20000 * K * K):
		t += 1
		var x: float = (w.r() - 0.5) * (T.S - 40)
		var z: float = (w.r() - 0.5) * (T.S - 40)
		var h := T.height(x, z)
		if _hyp(x, z) < 34 or h < -0.5 or T.reserved(x, z, 4):
			continue
		var s: float = 0.4 + w.r() * w.r() * 2.6
		var rot := Vector3(w.r() * 3, w.r() * 3, w.r() * 3)
		var scl := Vector3(s * (1 + w.r() * 0.6), s * (0.6 + w.r() * 0.5), s)
		var g: float = 0.42 + w.r() * 0.15
		w.rocks.append({"x": x, "z": z, "h": h, "s": s, "rot": rot, "scl": scl, "g": g, "ore": null, "removed": false, "hp": 4,
			"col": cols.add_col(x, z, s * 0.9, "rock", i_r) if s > 0.8 else null})
		if s > 0.8: # free-run (freerun.gd): the rock's top above the ground (world_props.gd: centre .1·s up, scl.y radius)
			w.rocks[-1].col.h = s * 0.1 + scl.y
		i_r += 1
	for i in w.rocks.size():
		var q: Dictionary = w.rocks[i]
		var h := T.height(q.x, q.z)
		var u: float = w.r()
		var pg := 2 if h > 16 else 1
		if u < 0.035 * pg:
			q.ore = "oro"
		elif u < 0.16 * pg:
			q.ore = "hierro"
		else:
			continue
		q.s = maxf(q.s, 0.9)
		if q.col == null:
			q.col = cols.add_col(q.x, q.z, q.s * 0.9, "rock", i)
			q.col.h = q.s * 0.1 + float(q.scl.y)
	for q in w.rocks:
		if q.ore != null:
			_burn(w, 4 * 3) # sparkles
	# --- arbustos con bayas
	t = 0
	while w.bushes.size() < int(420 * K * K) and t < int(30000 * K * K):
		t += 1
		var x: float = (w.r() - 0.5) * (T.S - 60)
		var z: float = (w.r() - 0.5) * (T.S - 60)
		var h := T.height(x, z)
		if h < 1.4 or h > 26 or _hyp(x, z) < 32 or T.slope_at(x, z) > 0.5 or cols.blocked(x, z, 1) or T.reserved(x, z, 2):
			continue
		w.bushes.append({"x": x, "z": z, "h": h, "removed": false})
	for i in w.bushes.size():
		var b: Dictionary = w.bushes[i]
		b.rot = w.r() * 6
		b.c = Color(0.2 + w.r() * 0.06, 0.36 + w.r() * 0.08, 0.14).srgb_to_linear()
		var berries: Array = []
		for k in 5:
			var a: float = w.r() * 6.28
			var u: float = 0.25 + w.r() * 0.6
			berries.append(Vector3(b.x + cos(a) * 0.66 * cos(u), b.h + 0.35 + sin(u) * 0.5, b.z + sin(a) * 0.66 * cos(u)))
		b.berries = berries
		b.col = cols.add_col(b.x, b.z, 0.7, "bush", i, true)
	# --- gólems
	var keys: Array = Ref.t("KEYS")
	for i in spots.size():
		var sp: Dictionary = spots[i]
		var e: String = keys[int(w.r() * 6)]
		var rot: float = w.r() * 6.28
		var o := {"id": "g%d" % i, "kind": "golem", "pos": Vector3(sp.x, T.ground(sp.x, sp.z), sp.z), "rot_y": rot, "vscale": 1.0,
			"col": Ref.t("EL")[e].c, "el": e, "home": {"x": sp.x, "z": sp.z}, "hp": 140.0, "max": 140.0, "dead": 0.0, "flash": 0.0,
			"kx": 0.0, "kz": 0.0, "vx": 0.0, "vz": 0.0, "vy": 0.0, "y": 0.0, "slow": 0.0, "bar_t": 0.0, "wob": w.r() * 6, "cy": 1.5, "r": 1.26, "mv": 0.0,
			"tame": false, "gone": false, "boss": false, "camp": null, "perch": null, "ridden": false, "owner": null, "angry": 0.0, "xpv": 0,
			"burn": null, "poi": 0, "poi_t": 0.0, "poi_d": 0.0, "b_acc": 0.0, "pose": 0, "lvl": 1, "rar": 0, "gob": false, "sc": 1.0}
		w.ents.append(o)
	# --- guaridas de jefes
	for wd in [{"k": "alfa", "d0": 120.0, "d1": 210.0}, {"k": "titan", "d0": 150.0, "d1": 240.0}]:
		var ok := false
		var pass_ := 0
		while pass_ < 3 and not ok:
			t = 0
			while t < 3000 and not ok:
				t += 1
				var a: float = w.r() * 6.283
				var d: float = (wd.d0 + w.r() * (wd.d1 - wd.d0)) * K
				var x := sin(a) * d
				var z := cos(a) * d
				var h := T.height(x, z)
				if h < 2 or h > 28 + pass_ * 8 or T.slope_at(x, z) > 0.3 + pass_ * 0.1:
					continue
				var flat := true
				for k in 8:
					if not flat:
						break
					var hh := T.height(x + sin(k * 0.785) * 16, z + cos(k * 0.785) * 16)
					if hh < 1 or absf(hh - h) > 6 + pass_ * 3:
						flat = false
				if not flat or _near_any(w.ruins, x, z, 45) or _near_any(w.lairs, x, z, 110) or T.reserved(x, z, 34):
					continue
				w.lairs.append({"k": wd.k, "x": x, "z": z, "h": h})
				ok = true
			pass_ += 1
	var best = null
	var bs := -1.0
	for tt in 4000:
		var a: float = w.r() * 6.283
		var d: float = (150 + w.r() * 110) * K
		var x := sin(a) * d
		var z := cos(a) * d
		var h := T.height(x, z)
		if h < 1.5 or h > 40 or _near_any(w.lairs, x, z, 90) or _near_any(w.ruins, x, z, 40) or T.reserved(x, z, 34):
			continue
		var s := T.sno_w(x, z) - T.slope_at(x, z) * 0.3
		if s > bs:
			bs = s
			best = {"k": "wyvern", "x": x, "z": z, "h": h}
		if s > 0.7:
			break
	if best != null:
		w.lairs.append(best)
	var Mobs = load("res://scripts/sim/mobs.gd")
	for L in w.lairs:
		_clear(w, L.x, L.z, 30, 30, 30)
		var stones: Array = []
		for i in 10:
			var a := i / 10.0 * 6.283
			stones.append(cols.add_col_h(L.x + sin(a) * 27, L.z + cos(a) * 27, 1, 5.0)) # lair stones
		w.set_meta("lair_stones_" + String(L.k), stones) # dragon_lair.gd place_wyvern los quita al mover la guarida
		Mobs.mk_mob(w, L.k, L.x, L.z, L.k)
	# --- aldea de Ilia
	var V = null
	t = 0
	while t < 3000 and V == null:
		t += 1
		var a: float = w.r() * 6.283
		var d: float = 45 + w.r() * 30
		var x := sin(a) * d
		var z := cos(a) * d
		var h := T.height(x, z)
		if h < 1.5 or h > 20 or T.slope_at(x, z) > 0.3 or T.des_w(x, z) > 0.3 or T.sno_w(x, z) > 0.3:
			continue
		var flat := true
		for k in 8:
			if not flat:
				break
			var hh := T.height(x + sin(k * 0.785) * 14, z + cos(k * 0.785) * 14)
			if hh < 1 or absf(hh - h) > 3:
				flat = false
		if not flat or _near_any(w.ruins, x, z, 35) or _near_any(w.lairs, x, z, 60) or T.reserved(x, z, 18):
			continue
		V = {"x": x, "z": z, "h": h}
	if V == null:
		V = {"x": 0.0, "z": 55.0, "h": T.height(0, 55)}
	w.village = V
	_clear(w, V.x, V.z, 20, 20, 16)
	for i in 4:
		var a := i / 4.0 * 6.283 + 0.4
		cols.add_col_h(V.x + sin(a) * 11, V.z + cos(a) * 11, 2.6, 6.0) # houses
	cols.add_col_h(V.x, V.z, 1.4, 3.0) # well
	V.fx = V.x + sin(2.4) * 6
	V.fz = V.z + cos(2.4) * 6
	cols.add_col_h(V.fx, V.fz, 1.3, 2.0)
	V.nx = V.x + 3
	V.nz = V.z + 2
	cols.add_col_h(V.nx, V.nz, 0.45, 2.5)
	# --- cofres
	var cspots: Array = []
	for r in w.ruins:
		cspots.append([r.x + 3.5, r.z + 3])
	for L in w.lairs:
		cspots.append([L.x + 20, L.z + 6])
	cspots.append([V.x - 5, V.z + 7])
	n = 0
	t = 0
	while n < 7 and t < 2000:
		t += 1
		var x: float = (w.r() - 0.5) * (T.S - 80)
		var z: float = (w.r() - 0.5) * (T.S - 80)
		var h := T.height(x, z)
		if h < 1.5 or h > 36 or T.slope_at(x, z) > 0.4 or _hyp(x, z) < 60 or cols.blocked(x, z, 1.5) or T.reserved(x, z, 3):
			continue
		cspots.append([x, z])
		n += 1
	for i in cspots.size():
		var x: float = cspots[i][0]
		var z: float = cspots[i][1]
		var rot: float = w.r() * 6.28
		cols.add_col_h(x, z, 0.6, 1.0)
		w.chests.append({"i": i, "x": x, "z": z, "y": T.height(x, z), "rot": rot})
	# --- campamentos goblin, túneles y trampas
	for D in [{"lvl": 8, "d0": 95.0, "d1": 160.0, "n": "Campamento goblin"}, {"lvl": 22, "d0": 175.0, "d1": 260.0, "n": "Ciudad goblin"}]:
		var c = null
		var pass_ := 0
		while pass_ < 3 and c == null:
			t = 0
			while t < 3000 and c == null:
				t += 1
				var a: float = w.r() * 6.283
				var d: float = (D.d0 + w.r() * (D.d1 - D.d0)) * K
				var x := sin(a) * d
				var z := cos(a) * d
				var h := T.height(x, z)
				if h < 2 or h > 26 + pass_ * 8 or T.slope_at(x, z) > 0.3 + pass_ * 0.08 or absf(x) > T.HALF - 45 or absf(z) > T.HALF - 45:
					continue
				var flat := true
				for k in 10:
					if not flat:
						break
					var hh := T.height(x + sin(k * 0.628) * 24, z + cos(k * 0.628) * 24)
					if hh < 1.2 or absf(hh - h) > 5 + pass_ * 2:
						flat = false
				if not flat or _near_any(w.ruins, x, z, 50) or _near_any(w.lairs, x, z, 80) or _hyp(V.x - x, V.z - z) < 80 or _near_any(w.camps, x, z, 120) or T.reserved(x, z, 36):
					continue
				c = {"x": x, "z": z, "h": h}
			pass_ += 1
		if c == null:
			continue
		_build_camp(w, c, D)
	n = 0
	t = 0
	while n < 2 and t < 3000:
		t += 1
		var a: float = w.r() * 6.283
		var d: float = (70 + w.r() * 160) * K
		var x := sin(a) * d
		var z := cos(a) * d
		var h := T.height(x, z)
		if h < 2 or h > 24 or T.slope_at(x, z) > 0.35 or T.reserved(x, z, 8):
			continue
		if _near_any(w.camps, x, z, 70) or _hyp(V.x - x, V.z - z) < 50 or _near_any(w.lairs, x, z, 50) or _near_any(w.tunnels, x, z, 80):
			continue
		_clear(w, x, z, 5, 5, 5)
		var ry := atan2(-x, -z)
		cols.add_col_h(x, z, 1.9, 2.4) # mound
		w.tunnels.append({"x": x, "z": z, "y": T.height(x, z), "ex": x + sin(ry) * 3.4, "ez": z + cos(ry) * 3.4, "n": "Túnel oculto", "camp": null})
		n += 1
	# --- mesa arcana de la aldea
	V.ax = V.x + sin(-2.2) * 6.5
	V.az = V.z + cos(-2.2) * 6.5
	cols.add_col_h(V.ax, V.az, 1, 1.6)
	# --- construcción: textura de madera (2500 x 5) — visual only
	_burn(w, 2500 * 5)


static func _build_camp(w, c: Dictionary, D: Dictionary) -> void:
	var cols = w.cols
	var R := 24.0 if D.lvl > 15 else 20.0
	var ga := atan2(-c.x, -c.z)
	c.merge({"i": w.camps.size(), "lvl": D.lvl, "n": D.n, "R": R, "ga": ga, "alarm": 0.0, "seen": 99.0, "pop": false, "cd": 0.0, "rt": 0.0,
		"king_out": false, "gate": 0.0, "found": false, "towers": [], "gcols": [], "cleared": false})
	_clear(w, c.x, c.z, R + 7, R + 7, R + 7)
	var gw := 4.8 / R
	var a := 0.0
	while a < 6.283:
		if absf(JS.wrap_a(a - ga)) >= gw / 2:
			var px: float = c.x + sin(a) * R
			var pz: float = c.z + cos(a) * R
			_burn(w, 4)
			cols.add_col_h(px, pz, 0.5, 3.8) # palisade stake (camp_visual.gd: 3.2 + .55 tip)
		a += 1.05 / R
	var gx: float = c.x + sin(ga) * R
	var gz: float = c.z + cos(ga) * R
	var tx := cos(ga)
	var tz := -sin(ga)
	for s in [-1, 1]:
		cols.add_col_h(gx + tx * s * 2.6, gz + tz * s * 2.6, 0.55, 5.0) # gate posts
	c.gy = T.height(gx, gz)
	c.gate_pos = {"x": gx, "z": gz}
	var k := -1.5
	while k <= 1.5:
		var o: Dictionary = cols.add_col_h(gx + tx * k * 1.25, gz + tz * k * 1.25, 0.75, 4.6) # closed gate: door + beam
		o.off = true
		c.gcols.append(o)
		k += 1
	for s in [-1, 1]:
		var aa: float = ga + s * 0.62
		var tr := R - 2.4
		var x: float = c.x + sin(aa) * tr
		var z: float = c.z + cos(aa) * tr
		cols.add_col_h(x, z, 1.35, 9.5) # watchtower: platform 5.4 + roof
		c.towers.append({"x": x, "y": T.height(x, z) + 5.4 + 0.12, "z": z})
	var nH := 7 if D.lvl > 15 else 5
	for i in nH:
		var aa: float = ga + 1.15 + i * (6.283 - 2.3) / (nH - 1)
		var r: float = R * (0.5 + (i % 2) * 0.18)
		var x: float = c.x + sin(aa) * r
		var z: float = c.z + cos(aa) * r
		if absf(JS.wrap_a(aa - (ga + PI))) < 0.5:
			continue
		cols.add_col_h(x, z, 1.9, 3.2) # hut
	var ah: float = ga + PI
	var rh := R * 0.52
	var hx: float = c.x + sin(ah) * rh
	var hz: float = c.z + cos(ah) * rh
	var sc := 1.25 if D.lvl > 15 else 1.0
	cols.add_col_h(hx, hz, 3.5 * sc, 6.2 * sc) # hall
	c.hall = {"x": hx - sin(ah) * (3.55 * sc + 1.6), "z": hz - cos(ah) * (3.55 * sc + 1.6)}
	c.fire = {"x": c.x, "y": T.height(c.x, c.z), "z": c.z}
	cols.add_col_h(c.x, c.z, 1, 1.2) # fire
	cols.add_col_h(c.x + sin(ga) * 4, c.z + cos(ga) * 4, 0.5, 5.2) # totem
	var tx3: float = c.x + sin(ah) * (R + 7)
	var tz3: float = c.z + cos(ah) * (R + 7)
	cols.add_col_h(tx3, tz3, 1.9, 2.4) # tunnel mound
	w.tunnels.append({"x": tx3, "z": tz3, "y": T.height(tx3, tz3), "ex": tx3 + sin(ah) * 3.4, "ez": tz3 + cos(ah) * 3.4, "n": "Túnel goblin", "camp": c.i})
	for kk in (6 if D.lvl > 15 else 4):
		var aa: float = ga + (1 if kk % 2 else -1) * (0.08 + 0.06 * kk)
		var r: float = R + 3 + kk * 1.3
		var x: float = c.x + sin(aa) * r
		var z: float = c.z + cos(aa) * r
		w.traps.append({"x": x, "z": z, "y": T.height(x, z), "cd": 0.0, "t": 0.0, "lvl": D.lvl})
	w.camps.append(c)
