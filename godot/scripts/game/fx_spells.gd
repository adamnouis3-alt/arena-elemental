## Visuals of the spells (spells.gd): from the reference (SPELL.* ~1317-1425) the fire dragon head + segmented
## trail, earth spikes, tornado rings + funnel and lightning mark + jagged bolt; new: elemental balls, ice
## crystals, light pillar, toxic cloud, black hole, the ulti zones, the local player's shield bubble and the
## magic circle while charging (Magic: magic_data.gd).
## Mirrors Spells.active(w): one visual record per live effect dictionary (matched by identity with
## is_same, the sim dictionaries are never modified). A record is freed the frame its effect is gone.
## Cosmetic randomness (trail sparks, bolt jitter, spike tilt) uses the particle system's local RNG.
extends Node3D

const Terrain := preload("res://scripts/world/terrain.gd")
const K := preload("res://scripts/game/fx_kit.gd")
const Spells := preload("res://scripts/sim/spells.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Magic := preload("res://scripts/data/magic_data.gd")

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
	_sync_player(w, dt)


func count() -> int:
	return recs.size()


func clear() -> void:
	for rec in recs:
		_dispose(rec)
	recs.clear()
	if _shield_node != null:
		_shield_node.free()
		_shield_node = null
		_shield_e = ""
	if _charge_node != null:
		_charge_node.free()
		_charge_node = null


func _dispose(rec: Dictionary) -> void:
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
		"bola":
			var bc := Color(Magic.color(f.e))
			var core := K.put(node, K.ball(1, 12, 10), K.emissive(bc, bc, 2.2, 0.3), Vector3.ZERO, 0.0, false)
			core.scale = Vector3.ONE * 0.38
			var halo := K.put(node, K.ball(1, 10, 8), K.basic(K.hdr(Magic.color(f.e), 1.4), 0.35, true), Vector3.ZERO, 0.0, false)
			halo.scale = Vector3.ONE * 0.7
			rec.light = fxr.hold(bc, 5.0)
		"cristal", "pilar", "nube", "vortice", "ulti":
			_create_point(rec, f)
		"tierra":
			rec.spikes = {}
			rec.mat = K.emissive(Color("#8a6a48"), Color("#3a1a00"), 0.35, 0.95)
		"tornado":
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
	return rec


## Efectos que nacen en un punto: un aro en el suelo del color del elemento y lo propio de cada uno.
func _create_point(rec: Dictionary, f: Dictionary) -> void:
	var node: Node3D = rec.node
	var hex: String = Magic.color(f.e)
	var c := Color(hex)
	node.position = f.s
	var R: float = float(f.get("R", 4.5 if f.k == "cristal" else 5.0))
	var rm := K.basic(K.hdr(hex, 1.6), 0.9, true, true)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var ring := K.put(node, K.ring_g(), rm, Vector3(0, 0.08, 0), 0.0, false)
	ring.scale = Vector3.ONE * R
	rec.ring = ring
	match f.k:
		"cristal":
			rec.mat = K.emissive(Color("#9ef0ff"), Color("#35b8e0"), 1.4, 0.05, 0.4)
			rec.made = false
		"pilar":
			var pm := K.basic(K.hdr("#fff0b0", 2.0), 0.55, true, true)
			rec.beam = K.put(node, K.cyl(1.6, 1.6, 40, 20), pm, Vector3(0, 20, 0), 0.0, false)
			rec.light = fxr.hold(c, 12.0)
		"nube":
			var nm := K.basic(Color(c.r * 0.6, c.g, c.b * 0.4), 0.28, false, true)
			for i in 7:
				var a := i * 0.9
				var d := 2.5 * (i % 3) / 2.0
				var b := K.put(node, K.ball(1, 10, 8), nm, Vector3(sin(a) * d, 1.0 + (i % 2) * 0.8, cos(a) * d), 0.0, false)
				b.scale = Vector3.ONE * 2.2
		"vortice":
			var core := K.put(node, K.ball(1, 16, 12), K.basic(Color(0.02, 0, 0.04)), Vector3(0, 1.5, 0), 0.0, false)
			core.scale = Vector3.ONE * 1.1
			rec.core = core
			var tm := TorusMesh.new()
			tm.inner_radius = 1.4
			tm.outer_radius = 1.8
			rec.torus = K.put(node, tm, K.basic(K.hdr(hex, 2.0), 0.8, true), Vector3(0, 1.5, 0), 0.0, false)
		"ulti":
			var dm := K.basic(K.hdr(hex, 1.2), 0.16, true, true)
			dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			dm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			var disc := K.put(node, K.flat_disc(), dm, Vector3(0, 0.12, 0), 0.0, false)
			disc.scale = Vector3.ONE * R
			rec.disc = disc
			rec.light = fxr.hold(c, 16.0)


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
		"bola":
			var pos: Vector3 = f.pos
			rec.node.position = pos
			if rec.light != null:
				rec.light.l.position = pos
			for k in 2:
				P.emit(pos + Vector3((r() - 0.5) * 0.3, (r() - 0.5) * 0.3, (r() - 0.5) * 0.3), Vector3(r() - 0.5, r() - 0.5, r() - 0.5),
					0.35, K.hdr(Magic.color(f.e), 1.2), 0.25, 0)
		"cristal", "pilar", "nube", "vortice", "ulti":
			_update_point(rec, f, dt)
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
		"tornado":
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


func _update_point(rec: Dictionary, f: Dictionary, dt: float) -> void:
	var P = fxr.parts
	var t: float = f.t
	var dur: float = f.dur
	var s: Vector3 = f.s
	var hex: String = Magic.color(f.e)
	var ring: MeshInstance3D = rec.ring
	var R: float = float(f.get("R", 4.5 if f.k == "cristal" else 5.0))
	ring.rotation.y += dt * 1.5
	var fade := 1.0 - JS.smooth(dur - 0.4, dur, t)
	ring.material_override.albedo_color.a = (0.5 + 0.4 * absf(sin(t * 8))) * fade
	if rec.get("light") != null: # solo pilar y ulti tienen luz
		rec.light.l.position = s + Vector3(0, 3, 0)
	match f.k:
		"cristal": # aro que avisa y, al estallar, cristales de hielo
			if f.done and not rec.made:
				rec.made = true
				for i in 9:
					var a := i * TAU / 9
					var d := 0.0 if i == 0 else 1.6 + (i % 2) * 1.2
					var m := K.put(rec.node, spike_g(), rec.mat, Vector3(sin(a) * d, -0.2, cos(a) * d))
					m.basis = K.euler_xyz((r() - 0.5) * 0.6, r() * 6, (r() - 0.5) * 0.6) * Basis.from_scale(Vector3(0.8, 1.7 if i == 0 else 1.0, 0.8))
				P.burst(s + Vector3(0, 1, 0), K.hdr("#bff6ff", 1.5), 40, 8, 0.35, 0.7, -8)
				fxr.add_shake(0.3)
			rec.node.scale = Vector3.ONE * maxf(0.01, fade)
		"pilar": # rayo de luz fino mientras se forma; ancho al caer; se apaga
			var on := t >= 0.5
			var k := (0.12 + 0.06 * sin(t * 30)) if not on else maxf(0.01, 1.0 - (t - 0.5) / 0.9)
			rec.beam.scale = Vector3(k, 1, k)
			for i in (4 if on else 1):
				P.emit(s + Vector3((r() - 0.5) * 3, r() * 2, (r() - 0.5) * 3), Vector3(0, 6 + r() * 6, 0), 0.8, K.hdr("#fff0b0", 1.6), 0.3, 0)
		"nube":
			var k := minf(1, t / 0.4) * minf(1, (dur - t) / 0.5)
			for c in rec.node.get_children():
				if c != ring:
					c.rotation.y += dt * 0.6
			rec.node.scale = Vector3.ONE * maxf(0.01, k)
			for i in 3:
				var a := r() * TAU
				var rr := sqrt(r()) * R
				P.emit(s + Vector3(cos(a) * rr, 0.3 + r() * 2, sin(a) * rr), Vector3(0, 0.6 + r(), 0), 1.0, K.hdr(hex, 0.9), 0.45, 0)
		"vortice": # núcleo negro, anillo que gira y partículas que caen hacia dentro
			rec.torus.rotation = Vector3(0.5, t * 5, 0)
			rec.core.scale = Vector3.ONE * (1.1 + 0.15 * sin(t * 12))
			for i in 4:
				var a := r() * TAU
				var rr := 1.5 + r() * 5
				var p := s + Vector3(cos(a) * rr, 0.3 + r() * 2.5, sin(a) * rr)
				P.emit(p, Vector3(-cos(a) * rr * 1.2 - sin(a) * 4, 0.5, -sin(a) * rr * 1.2 + cos(a) * 4), 0.6, K.hdr(hex, 1.3), 0.3, 0)
		"ulti": # zona enorme: cada elemento con sus partículas
			rec.disc.material_override.albedo_color.a = 0.16 * fade
			var e: String = f.e
			for i in 10:
				var a := r() * TAU
				var rr := sqrt(r()) * R
				var p := s + Vector3(cos(a) * rr, 0.2, sin(a) * rr)
				var v := Vector3(0, 4 + r() * 4, 0)
				var g := 0.0
				match e:
					"hielo":
						p.y += 8 + r() * 4
						v = Vector3(1.5, -10, 0.5)
					"oscuridad":
						v = Vector3(-cos(a) * 4, 1, -sin(a) * 4)
					"viento":
						v = Vector3(-sin(a) * 9, 2 + r() * 3, cos(a) * 9)
					"tierra":
						v = Vector3((r() - 0.5) * 3, 6 + r() * 6, (r() - 0.5) * 3)
						g = -14
					"rayo":
						v = Vector3((r() - 0.5) * 6, r() * 6, (r() - 0.5) * 6)
					"luz":
						v = Vector3(0, 9 + r() * 6, 0)
				P.emit(p, v, 0.9, K.hdr(hex, 1.4), 0.4, g)
			if int(floor(t * 30)) % 4 == 0 and t < dur:
				fxr.add_shake(0.15)


# ---------------- escudo y carga del jugador local ----------------
var _shield_node: MeshInstance3D = null
var _shield_e := ""
var _charge_node: MeshInstance3D = null
var _pt := 0.0


func _sync_player(w, dt: float) -> void:
	var Pl = w.P
	var P = fxr.parts
	_pt += dt
	var S = Pl.shield
	if S != null and Pl.dead <= 0:
		if _shield_node == null or _shield_e != String(S.e):
			if _shield_node != null:
				_shield_node.free()
			_shield_e = S.e
			var sm := K.basic(K.hdr(Magic.color(_shield_e), 1.3), 0.22, true, true)
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			_shield_node = K.put(self, K.ball(1, 24, 16), sm, Vector3.ZERO, 0.0, false)
		_shield_node.position = Pl.pos + Vector3(0, 1.0, 0)
		var k := (0.85 + 0.15 * float(S.hp) / maxf(1.0, float(S.max))) * (1.0 + 0.03 * sin(_pt * 6)) * 1.6
		_shield_node.scale = Vector3.ONE * k
		if r() < 0.4:
			var a := r() * TAU
			var u := r() * 2 - 1
			var q := sqrt(1 - u * u)
			P.emit(_shield_node.position + Vector3(cos(a) * q, u, sin(a) * q) * k, Vector3.ZERO, 0.5, K.hdr(Magic.color(_shield_e), 1.3), 0.2, 0)
	elif _shield_node != null:
		_shield_node.free()
		_shield_node = null
		_shield_e = ""
	if Pl.chan != null and Pl.dead <= 0: # círculo mágico a los pies mientras cargas
		var hex: String = Magic.color(String(Pl.chan.e))
		if _charge_node == null:
			var cm := K.basic(K.hdr(hex, 1.8), 0.9, true, true)
			cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			cm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			_charge_node = K.put(self, K.ring_g(), cm, Vector3.ZERO, 0.0, false)
		var fr: float = Spells.charge_frac(Pl)
		_charge_node.position = Pl.pos + Vector3(0, 0.06, 0)
		_charge_node.rotation.y = _pt * 3
		_charge_node.scale = Vector3.ONE * (0.8 + fr * 1.4)
		var hand: Vector3 = Spells.hand_pos(Pl)
		P.emit(hand + Vector3((r() - 0.5) * 0.6, (r() - 0.5) * 0.6, (r() - 0.5) * 0.6), (hand - Pl.pos).normalized() * -0.5 + Vector3(0, 0.8, 0),
			0.4, K.hdr(hex, 1.2 + fr), 0.18 + fr * 0.2, 0)
	elif _charge_node != null:
		_charge_node.free()
		_charge_node = null


func _bolt_mat() -> StandardMaterial3D:
	if not _geo.has("boltM"):
		_geo.boltM = K.basic(Color(6, 5.4, 2.4), 1.0, false, true)
	return _geo.boltM
