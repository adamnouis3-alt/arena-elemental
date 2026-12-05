## Visuals of the shaped spells (mundo.html SPELL.* ~1317-1425): fire dragon head + segmented trail,
## water wave, earth spikes, tornado rings + funnel, lightning mark + jagged bolt, ice spears.
## Mirrors Spells.active(w): one visual record per live effect dictionary (matched by identity with
## is_same, the sim dictionaries are never modified). A record is freed the frame its effect is gone.
## Cosmetic randomness (trail sparks, bolt jitter, spike tilt) uses the particle system's local RNG.
extends Node3D

const Terrain := preload("res://scripts/world/terrain.gd")
const K := preload("res://scripts/game/fx_kit.gd")
const Spells := preload("res://scripts/sim/spells.gd")
const JS := preload("res://scripts/core/jsmath.gd")

var fxr # fx_root.gd (particles, lights, shake)
## {e: effect dict, node: Node3D, ...}
var recs: Array = []

static var _geo := {}


func r() -> float:
	return fxr.parts.r()


# ---------------- shared geometry ----------------
static func cone_head() -> ArrayMesh:
	if not _geo.has("head"):
		_geo.head = K.merge([[K.cone(0.34, 1.1, 10), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)]])
	return _geo.head


## waveG: open CylinderGeometry(4,4,2.4,40,6,true,-.85,1.7) translated (0,1.2,-4), bent.
static func wave_g() -> ArrayMesh:
	if _geo.has("wave"):
		return _geo.wave
	var cols := 40
	var rows := 6
	var grid := []
	for j in rows + 1:
		var y := 1.2 - 2.4 * j / rows # three: top row first
		var row := []
		for i in cols + 1:
			var th := -0.85 + 1.7 * i / cols
			var x := 4 * sin(th)
			var z := 4 * cos(th)
			var yy := y + 1.2
			var edge := absf(x) / 3.1
			var ny := yy * (1 - edge * edge * 0.65)
			var nz := z - 4 + pow(yy / 2.4, 2) * 1.1
			row.append(Vector3(x, ny, nz))
		grid.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows:
		for i in cols:
			for p in [grid[j][i], grid[j + 1][i], grid[j][i + 1], grid[j + 1][i], grid[j + 1][i + 1], grid[j][i + 1]]:
				st.add_vertex(p)
	st.generate_normals()
	_geo.wave = st.commit()
	return _geo.wave


## funnelG: LatheGeometry([(.15+i²*.055, i*.62) i=0..6], 24)
static func funnel_g() -> ArrayMesh:
	if _geo.has("funnel"):
		return _geo.funnel
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 24
	for i in 6:
		var r0 := 0.15 + i * i * 0.055
		var r1 := 0.15 + (i + 1) * (i + 1) * 0.055
		var y0 := i * 0.62
		var y1 := (i + 1) * 0.62
		for k in seg:
			var a0 := TAU * k / seg
			var a1 := TAU * (k + 1) / seg
			var p := [Vector3(sin(a0) * r0, y0, cos(a0) * r0), Vector3(sin(a1) * r0, y0, cos(a1) * r0),
				Vector3(sin(a1) * r1, y1, cos(a1) * r1), Vector3(sin(a0) * r1, y1, cos(a0) * r1)]
			for q in [p[0], p[1], p[2], p[0], p[2], p[3]]:
				st.add_vertex(q)
	st.generate_normals()
	_geo.funnel = st.commit()
	return _geo.funnel


static func spike_g() -> ArrayMesh:
	if not _geo.has("spike"):
		_geo.spike = K.merge([[K.cone(0.55, 2.6, 6), Transform3D(Basis(), Vector3(0, 1.3, 0))]])
	return _geo.spike


## boltPts(a,b,n,jit)
func bolt_pts(a: Vector3, b: Vector3, n: int, jit: float) -> Array:
	var pts := [a]
	for i in range(1, n):
		var k := float(i) / n
		var p := a.lerp(b, k)
		var j := jit * sin(k * PI)
		p.x += (r() - 0.5) * j
		p.z += (r() - 0.5) * j
		p.y += (r() - 0.5) * j * 0.3
		pts.append(p)
	pts.append(b)
	return pts


## boltMesh(pts,r): open 5-sided cylinders between consecutive points, merged into one mesh.
static func bolt_mesh(st: SurfaceTool, pts: Array, rad: float) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var d := b - a
		var l := d.length()
		if l < 1e-5:
			continue
		var up := d / l
		var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
		var side2 := up.cross(side)
		for k in 5:
			var a0 := TAU * k / 5
			var a1 := TAU * (k + 1) / 5
			var o0 := (side * cos(a0) + side2 * sin(a0)) * rad
			var o1 := (side * cos(a1) + side2 * sin(a1)) * rad
			for q in [a + o0, a + o1, b + o1, a + o0, b + o1, b + o0]:
				st.add_vertex(q)


# ---------------- records ----------------
func _find(f: Dictionary) -> int:
	for i in recs.size():
		if is_same(recs[i].e, f):
			return i
	return -1


func sync(w, dt: float) -> void:
	var L: Array = Spells.active(w)
	# drop records whose effect is gone (dispose)
	var i := recs.size() - 1
	while i >= 0:
		var rec: Dictionary = recs[i]
		var alive := false
		for f in L:
			if is_same(f, rec.e):
				alive = true
				break
		if not alive:
			_dispose(rec)
			recs.remove_at(i)
		i -= 1
	for f in L:
		var k := _find(f)
		var rec: Dictionary
		if k < 0:
			rec = _create(w, f)
			recs.append(rec)
		else:
			rec = recs[k]
		_update(w, rec, dt)


func count() -> int:
	return recs.size()


func clear() -> void:
	for rec in recs:
		_dispose(rec)
	recs.clear()


func _dispose(rec: Dictionary) -> void:
	var f: Dictionary = rec.e
	if f.k == "hielo" and not float(f.stuck) and float(f.t) < 2.2 and rec.has("last"):
		# hit a creature: burst(pos,C('#bff6ff').multiplyScalar(2),20,6,.3,.5,-8)
		fxr.parts.burst(rec.last, K.hdr("#bff6ff", 2), 20, 6, 0.3, 0.5, -8)
	if rec.has("light"):
		fxr.release(rec.light)
	if is_instance_valid(rec.node):
		rec.node.free()


func _create(w, f: Dictionary) -> Dictionary:
	var node := Node3D.new()
	add_child(node)
	var rec := {"e": f, "node": node}
	var big: bool = f.big
	match f.k:
		"fuego":
			var sc: float = f.sc
			var hm := K.emissive(Color("#b8380c"), Color("#ff5a14"), 1.2, 0.45)
			var head := MeshInstance3D.new()
			head.mesh = cone_head()
			head.material_override = hm
			node.add_child(head)
			var eye_m := K.basic(Color(6, 6, 3))
			for s in [-1, 1]:
				var h := K.put(head, K.cone(0.07, 0.5, 5), hm, Vector3(s * 0.16, 0.22, -0.25))
				h.basis = K.euler_xyz(-2.3, 0, s * 0.3)
				var ey := K.put(head, K.ball(1, 8, 6), eye_m, Vector3(s * 0.14, 0.12, 0.05))
				ey.scale = Vector3.ONE * 0.06
			rec.head = head
			var N := 24 if big else 16
			var segs := []
			for i in N:
				var k := float(i) / N
				var m := K.emissive(Color("#7a1a08") if i % 2 else Color("#a8320c"), Color("#ff4a10") if i % 2 else Color("#ff7a20"), 1.1 - 0.7 * k, 0.5)
				var s := MeshInstance3D.new()
				s.mesh = K.ball(1, 12, 10)
				s.material_override = m
				s.set_meta("scl", Vector3((0.3 - 0.2 * k) * sc, (0.3 - 0.2 * k) * sc, (0.42 - 0.25 * k) * sc))
				node.add_child(s)
				segs.append(s)
			rec.segs = segs
			rec.N = N
			var hist := []
			for i in 60:
				hist.append(f.hp)
			rec.hist = hist
			rec.light = fxr.hold(Color("#ff7a2a"), 14.0 if big else 9.0)
		"agua":
			var mat := K.emissive(Color("#2f8cff"), Color("#0b4fb0"), 0.9, 0.12, 0.1)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color.a = 0.82
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			var m := MeshInstance3D.new()
			m.mesh = wave_g()
			m.material_override = mat
			node.add_child(m)
			var d2: Vector3 = f.d2
			node.rotation.y = atan2(d2.x, d2.z)
		"tierra":
			rec.spikes = {}
			rec.mat = K.emissive(Color("#8a6a48"), Color("#3a1a00"), 0.35, 0.95)
		"aire":
			for i in 8:
				var tm := TorusMesh.new()
				tm.inner_radius = 0.32 + i * 0.27 - 0.05
				tm.outer_radius = 0.32 + i * 0.27 + 0.05
				tm.rings = 30
				tm.ring_segments = 6
				var ring := K.put(node, tm, K.basic(Color(1.5, 1.8, 1.7), 0.6 - i * 0.05), Vector3(0, i * 0.5, 0), 0.0, false)
				ring.set_meta("i", i)
			var fm := K.basic(Color(1.2, 1.4, 1.4), 0.14, false, true)
			K.put(node, funnel_g(), fm, Vector3.ZERO, 0.0, false)
		"rayo":
			var s: Vector3 = f.s
			var rm := K.basic(Color(3, 2.7, 1), 1.0, false, true)
			rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			rm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			var ring := K.put(node, K.ring_g(), rm, Vector3(s.x, s.y + 0.06, s.z), 0.0, false)
			ring.scale = Vector3.ONE * 3.2
			rec.ring = ring
			rec.bolt = null
			rec.jt = 0.0
		"hielo":
			var im := K.emissive(Color("#9ef0ff"), Color("#35b8e0"), 1.3, 0.05, 0.4)
			var m := K.put(node, K.octa(1), im, Vector3.ZERO)
			rec.spear = m
			rec.stuck_seen = false
	return rec


func _update(w, rec: Dictionary, dt: float) -> void:
	var f: Dictionary = rec.e
	var P = fxr.parts
	var big: bool = f.big
	match f.k:
		"fuego":
			var sc: float = f.sc
			var hp: Vector3 = f.hp
			var dir: Vector3 = f.dir
			var hist: Array = rec.hist
			hist.push_front(hp)
			hist.pop_back()
			rec.head.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT, true).scaled(Vector3.ONE * sc)
			rec.head.position = hp
			var segs: Array = rec.segs
			for i in segs.size():
				var j := mini(hist.size() - 2, (i + 1) * 2)
				var s: MeshInstance3D = segs[i]
				var a: Vector3 = hist[j]
				var b: Vector3 = hist[j - 1]
				var bs := Basis()
				if b.distance_to(a) > 1e-4:
					var dd := (b - a).normalized()
					bs = Basis.looking_at(dd, Vector3.UP if absf(dd.y) < 0.99 else Vector3.RIGHT, true)
				s.transform = Transform3D(bs.scaled(s.get_meta("scl")), a)
			if rec.light != null:
				rec.light.l.position = hp
			for k in (2 if big else 1):
				var q: Vector3 = hist[int(r() * rec.N * 2)]
				P.emit(Vector3(q.x + (r() - 0.5) * 0.3 * sc, q.y + (r() - 0.5) * 0.3 * sc, q.z + (r() - 0.5) * 0.3 * sc),
					Vector3(r() - 0.5, 1 + r(), r() - 0.5), 0.4, K.hdr("#ff5a1a" if r() < 0.5 else "#ff9a2a", 0.55), 0.26 * sc, 2)
		"agua":
			var sc: float = f.sc
			var t: float = f.t
			var dur: float = f.dur
			var pos: Vector3 = f.pos
			var d2: Vector3 = f.d2
			rec.node.position = pos
			var s := minf(1, t / 0.15) * minf(1, (dur - t) / 0.35)
			rec.node.scale = Vector3(sc, sc * maxf(0.01, s), sc)
			for k in (6 if big else 4):
				var a := (r() - 0.5) * 1.7
				var lx := sin(a) * 4 * sc
				var lz := (cos(a) * 4 - 4 + 1.1) * sc
				var rr := Vector3(d2.z, 0, -d2.x)
				P.emit(Vector3(pos.x + rr.x * -lx + d2.x * lz, pos.y + 2.3 * sc * s, pos.z + rr.z * -lx + d2.z * lz),
					Vector3(d2.x * 6 + (r() - 0.5) * 2, 2 + r() * 3, d2.z * 6 + (r() - 0.5) * 2), 0.6, K.hdr("#dff3ff" if r() < 0.5 else "#6fb8ff", 1.1), 0.35 * sc, -9)
		"tierra":
			var items: Array = f.items
			var spikes: Dictionary = rec.spikes
			for i in items.size():
				var it: Dictionary = items[i]
				if not it.up:
					continue
				var m: MeshInstance3D = spikes.get(i)
				if m == null:
					m = K.put(rec.node, spike_g(), rec.mat, Vector3(it.x, Terrain.ground(it.x, it.z) - 0.2, it.z))
					m.set_meta("rot", K.euler_xyz((r() - 0.5) * 0.5, r() * 6, (r() - 0.5) * 0.5))
					spikes[i] = m
					P.burst(Vector3(it.x, Terrain.ground(it.x, it.z) + 0.3, it.z), Color("#9c7a52"), 10, 5, 0.35, 0.6, -12)
				var s: float = it.s
				var k: float = it.k
				m.basis = (m.get_meta("rot") as Basis) * Basis.from_scale(Vector3(s, maxf(0.001, s * k), s))
			if int(floor(float(f.t) * 30)) % 3 == 0:
				fxr.add_shake(0.12)
		"aire":
			var sc: float = f.sc
			var t: float = f.t
			var dur: float = f.dur
			var pos: Vector3 = f.pos
			rec.node.position = pos
			var s := minf(1, t / 0.3) * minf(1, (dur - t) / 0.4)
			rec.node.scale = Vector3(sc * s, sc * maxf(0.01, s), sc * s)
			var ci := 0
			for c in rec.node.get_children():
				c.rotation.y += dt * (7 + ci * 1.3)
				c.position.x = sin(t * 5 + ci * 0.8) * 0.18 * ci * 0.3
				ci += 1
			for k in (6 if big else 4):
				var a := r() * 6.283
				var rr := (0.5 + r() * 2.2) * sc
				var h := r() * 3.5 * sc
				P.emit(Vector3(pos.x + cos(a) * rr, pos.y + h, pos.z + sin(a) * rr), Vector3(-sin(a) * 6, 2 + r() * 2, cos(a) * 6), 0.5,
					K.hdr("#b8a582" if h < 0.6 else "#e6fff8", 0.55), 0.26 * sc, 0)
		"rayo":
			var t: float = f.t
			if t < 0:
				return
			var ring: MeshInstance3D = rec.ring
			if t < 0.32:
				ring.material_override.albedo_color.a = 0.4 + 0.6 * absf(sin(t * 30))
				ring.scale = Vector3.ONE * (3.2 * (1 - t * 1.5) + 0.6)
				return
			ring.visible = false
			if rec.bolt == null or float(rec.jt) <= 0:
				if rec.bolt != null:
					rec.bolt.free()
				rec.jt = 0.05
				var s: Vector3 = f.s
				var top := s + Vector3((r() - 0.5) * 6, 45, (r() - 0.5) * 6)
				var pts := bolt_pts(top, s, 16, 5)
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				bolt_mesh(st, pts, 0.12 * (1.2 if big else 1.0))
				var mid: Vector3 = pts[6 + int(r() * 5)]
				var end := mid + Vector3((r() - 0.5) * 10, -8 - r() * 8, (r() - 0.5) * 10)
				bolt_mesh(st, bolt_pts(mid, end, 7, 2.5), 0.06)
				var bm := MeshInstance3D.new()
				bm.mesh = st.commit()
				bm.material_override = _bolt_mat()
				bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				rec.node.add_child(bm)
				rec.bolt = bm
			rec.jt -= dt
		"hielo":
			var m: MeshInstance3D = rec.spear
			var stuck: float = f.stuck
			if stuck:
				if not rec.stuck_seen:
					rec.stuck_seen = true
					P.burst(f.pos, K.hdr("#bff6ff", 1.5), 14, 4, 0.28, 0.5, -8)
				var s := 1 - JS.smooth(2.2, 2.8, stuck)
				m.basis = m.basis.orthonormalized() * Basis.from_scale(Vector3(0.13 * s, 0.13 * s, 1 * s))
				return
			var pos: Vector3 = f.pos
			var vel: Vector3 = f.vel
			rec.last = pos
			m.position = pos
			if vel.length() > 1e-4:
				var vd := vel.normalized()
				m.basis = Basis.looking_at(vd, Vector3.UP if absf(vd.y) < 0.99 else Vector3.RIGHT, true) * Basis.from_scale(Vector3(0.13, 0.13, 1))
			if r() < 0.7:
				P.emit(pos, Vector3(r() - 0.5, r() - 0.5, r() - 0.5), 0.35, K.hdr("#bff6ff", 1.5), 0.22, 0)


func _bolt_mat() -> StandardMaterial3D:
	if not _geo.has("boltM"):
		_geo.boltM = K.basic(Color(6, 5.4, 2.4), 1.0, false, true)
	return _geo.boltM
