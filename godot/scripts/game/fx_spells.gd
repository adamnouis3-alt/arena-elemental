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
	if _charge_in != null:
		_charge_in.free()
		_charge_in = null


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
			# anime: resplandor de fuego alrededor de la cabeza y ojos con destello
			rec.hglow = K.flare(node, K.hdr("#ff8a2a", 1.4), Vector3.ZERO, 3.2 * sc, 0.8, 0.0)
			var N := 24 if big else 16
			var segs := []
			for i in N:
				var k := float(i) / N
				var m := K.emissive(Color("#c8400c") if i % 2 else Color("#e8641a"), Color("#ff5a14") if i % 2 else Color("#ffa030"), 1.5 - 0.8 * k, 0.5)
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
		"bola": # anime: núcleo blanco, capa del color, halo y estrella de 4 puntas que gira
			var hex: String = Magic.color(f.e)
			var bc := Color(hex)
			var core := K.put(node, K.ball(1, 12, 10), K.basic(Color(2.2, 2.2, 2.2)), Vector3.ZERO, 0.0, false)
			core.scale = Vector3.ONE * 0.2
			var shell := K.put(node, K.ball(1, 12, 10), K.basic(K.hdr(hex, 1.6), 0.6, true), Vector3.ZERO, 0.0, false)
			shell.scale = Vector3.ONE * 0.36
			if f.e == "oscuridad": # la bola oscura: núcleo negro con borde violeta
				core.material_override = K.basic(Color(0.03, 0.0, 0.06))
				core.scale = Vector3.ONE * 0.3
				K.put(node, K.ball(1, 16, 12), K.shield_mat(K.hdr(hex, 1.5), 1.0, 0.0), Vector3.ZERO, 0.0, false).scale = Vector3.ONE * 0.4
			K.flare(node, K.hdr(hex, 1.2), Vector3.ZERO, 1.7, 0.75, 0.0)
			rec.star = K.flare(node, K.hdr(hex, 1.5), Vector3.ZERO, 1.5, 1.0, 2.0 if f.e == "luz" or f.e == "hielo" else 1.0)
			if f.e == "rayo" or f.e == "viento" or f.e == "fuego": # anillo que gira alrededor
				var tm := TorusMesh.new()
				tm.inner_radius = 0.42
				tm.outer_radius = 0.47
				tm.rings = 24
				tm.ring_segments = 4
				rec.orb = K.put(node, tm, K.basic(K.hdr(hex, 2.2), 0.8, true), Vector3.ZERO, 0.0, false)
			rec.light = fxr.hold(bc, 5.0)
		"cristal", "pilar", "nube", "vortice", "ulti":
			_create_point(rec, f)
		"tierra":
			rec.spikes = {}
			rec.mat = K.emissive(Color("#8a6a48"), Color("#3a1a00"), 0.35, 0.95)
		"tornado":
			# anime: aros de viento aditivos (blanco menta), embudo translúcido y una franja que sube en espiral
			for i in 8:
				var tm := TorusMesh.new()
				tm.inner_radius = 0.32 + i * 0.27 - 0.035
				tm.outer_radius = 0.32 + i * 0.27 + 0.035
				tm.rings = 30
				tm.ring_segments = 4
				var ring := K.put(node, tm, K.basic(Color(1.3, 1.9, 1.6) if i % 2 else Color(1.8, 2.0, 1.9), 0.75 - i * 0.06, true), Vector3(0, i * 0.5, 0), 0.0, false)
				ring.scale = Vector3(1.0, 1.0, 0.82) # aros algo ovalados: se nota el giro
				ring.set_meta("i", i)
			var fm := K.basic(Color(0.9, 1.4, 1.2), 0.22, true, true)
			K.put(node, funnel_g(), fm, Vector3.ZERO, 0.0, false)
		"rayo":
			var s: Vector3 = f.s
			var ring := _circle(node, "#7ab4ff", 3.2, 2.0, 8) # aviso: círculo mágico que se cierra
			ring.position = Vector3(s.x, s.y + 0.06, s.z)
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
	rec.ring = _circle(node, hex, R, 1.6, 12 if f.k == "cristal" else 16)
	rec.ring.rotation.y = r() * TAU
	match f.k:
		"cristal":
			rec.mat = K.emissive(Color("#8edcff"), Color("#2a9ad0"), 0.55, 0.05, 0.4)
			rec.glass = K.basic(K.hdr("#6ad8ff", 1.0), 0.16, true)
			rec.made = false
		"pilar": # columna: halo dorado ancho, núcleo blanco y aros que suben
			var pm := K.basic(K.hdr("#ffe08a", 1.6), 0.45, true, true)
			rec.beam = K.put(node, K.cyl(1.6, 1.6, 40, 20), pm, Vector3(0, 20, 0), 0.0, false)
			rec.beam_core = K.put(node, K.cyl(0.6, 0.6, 40, 12), K.basic(Color(2.4, 2.3, 2.0), 0.9, true, true), Vector3(0, 20, 0), 0.0, false)
			var rings := []
			for i in 3:
				var tm := TorusMesh.new()
				tm.inner_radius = 1.9
				tm.outer_radius = 2.05
				tm.rings = 32
				tm.ring_segments = 4
				rings.append(K.put(node, tm, K.basic(K.hdr("#fff0b0", 2.2), 0.8, true), Vector3(0, i * 3.0, 0), 0.0, false))
			rec.rings = rings
			rec.top = K.flare(node, K.hdr("#ffe08a", 1.6), Vector3(0, 0.6, 0), 5.0, 1.0, 2.0)
			rec.light = fxr.hold(c, 12.0)
		"nube": # nubes esponjosas (toon semitransparente) con burbujas que suben
			var nm := K.emissive(Color("#7ad84a"), Color("#2a6a10"), 0.6, 0.9)
			nm.albedo_color.a = 0.62
			nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var nm2 := K.emissive(Color("#a8e05a"), Color("#3a7a18"), 0.6, 0.9)
			nm2.albedo_color.a = 0.55
			nm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			for i in 7:
				var a := i * 0.9
				var d := 2.5 * (i % 3) / 2.0
				var b := K.put(node, K.ball(1, 14, 10), nm if i % 2 else nm2, Vector3(sin(a) * d, 1.0 + (i % 2) * 0.8, cos(a) * d), 0.0, false)
				b.scale = Vector3(2.2, 1.6, 2.2) * (0.85 + 0.1 * (i % 3))
				b.set_meta("no_outline", true)
		"vortice": # núcleo negro con borde fresnel, disco de acreción plano y aros cruzados
			var core := K.put(node, K.ball(1, 16, 12), K.basic(Color(0.02, 0, 0.04)), Vector3(0, 1.5, 0), 0.0, false)
			core.scale = Vector3.ONE * 1.1
			rec.core = core
			K.put(core, K.ball(1, 20, 14), K.shield_mat(K.hdr(hex, 1.6), 1.0, 0.0), Vector3.ZERO, 0.0, false).scale = Vector3.ONE * 1.12
			var tm := TorusMesh.new()
			tm.inner_radius = 1.5
			tm.outer_radius = 1.62
			tm.rings = 40
			tm.ring_segments = 4
			rec.torus = K.put(node, tm, K.basic(K.hdr(hex, 2.4), 0.9, true), Vector3(0, 1.5, 0), 0.0, false)
			rec.torus2 = K.put(node, tm, K.basic(K.hdr("#e0c8ff", 2.0), 0.7, true), Vector3(0, 1.5, 0), 0.0, false)
			var dm := K.basic(K.hdr(hex, 1.6), 0.55, true, true)
			if not _geo.has("disk"): # disco más brillante por dentro (color de vértice)
				_geo.disk = K.ring(0.45, 1.0, 48, 2, 0.0, TAU, func(x: float, y: float) -> float: return clampf(1.4 - sqrt(x * x + y * y) * 1.2, 0, 1), true)
			dm.vertex_color_use_as_albedo = true
			rec.disk = K.put(node, _geo.disk, dm, Vector3(0, 1.5, 0), 0.0, false)
			rec.disk.scale = Vector3.ONE * 3.4
		"ulti": # gran círculo mágico + otro interior que gira al revés
			rec.disc = _circle(node, hex, R * 0.55, 1.4, 10)
			rec.disc.position.y = 0.1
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
			rec.hglow.position = hp
			for k in (3 if big else 2):
				var q: Vector3 = hist[int(r() * rec.N * 2)]
				P.emit(Vector3(q.x + (r() - 0.5) * 0.3 * sc, q.y + (r() - 0.5) * 0.3 * sc, q.z + (r() - 0.5) * 0.3 * sc),
					Vector3(r() - 0.5, 1 + r(), r() - 0.5), 0.45, K.hdr("#ffd06a" if r() < 0.3 else ("#ff7a2a" if r() < 0.6 else "#ff4a14"), 1.3), 0.3 * sc, 2, 5 if k == 0 else 0)
		"bola":
			var pos: Vector3 = f.pos
			rec.node.position = pos
			if rec.light != null:
				rec.light.l.position = pos
			var t: float = f.t
			(rec.star.material_override as ShaderMaterial).set_shader_parameter("spin", t * 7.0)
			rec.star.scale = Vector3.ONE * (1.4 + 0.25 * sin(t * 40.0))
			if rec.has("orb"):
				rec.orb.basis = Basis(Vector3.UP, t * 11.0) * Basis(Vector3.RIGHT, 1.15) # aro inclinado que gira
			_trail(P, f.e, pos, 3)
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
				if h < 0.6: # polvo del suelo
					P.emit(Vector3(pos.x + cos(a) * rr, pos.y + h, pos.z + sin(a) * rr), Vector3(-sin(a) * 6, 2 + r() * 2, cos(a) * 6), 0.5,
						Color("#b8a582") * 0.7, 0.3 * sc, 0, 0)
				else: # hojas y pétalos que giran con el viento
					P.emit(Vector3(pos.x + cos(a) * rr, pos.y + h, pos.z + sin(a) * rr), Vector3(-sin(a) * 6, 2 + r() * 2, cos(a) * 6), 0.6,
						K.hdr("#eafff6" if r() < 0.5 else ("#9ee8a0" if r() < 0.6 else "#ffc8e0"), 1.1), 0.3 * sc, 0, 2)
		"rayo":
			var t: float = f.t
			if t < 0:
				return
			var ring: MeshInstance3D = rec.ring
			if t < 0.32:
				var rcm := ring.material_override as ShaderMaterial
				rcm.set_shader_parameter("alpha", 0.5 + 0.5 * absf(sin(t * 30)))
				rcm.set_shader_parameter("spin", t * 8.0)
				rcm.set_shader_parameter("fill", t / 0.32)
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
				# anime: rayo en zigzag con núcleo blanco fino y halo azul ancho (dos mallas del mismo trazo)
				var mid: Vector3 = pts[6 + int(r() * 5)]
				var end := mid + Vector3((r() - 0.5) * 10, -8 - r() * 8, (r() - 0.5) * 10)
				var bpts := bolt_pts(mid, end, 7, 2.5)
				var rad := 0.1 * (1.2 if big else 1.0)
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				bolt_mesh(st, pts, rad)
				bolt_mesh(st, bpts, rad * 0.5)
				var st2 := SurfaceTool.new()
				st2.begin(Mesh.PRIMITIVE_TRIANGLES)
				bolt_mesh(st2, pts, rad * 3.5)
				bolt_mesh(st2, bpts, rad * 2.0)
				var bm := MeshInstance3D.new()
				bm.mesh = st.commit()
				bm.material_override = _bolt_mat()
				bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var gm := MeshInstance3D.new()
				gm.mesh = st2.commit()
				gm.material_override = _bolt_glow()
				gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				bm.add_child(gm)
				K.flare(bm, K.hdr("#7ab4ff", 1.6), f.s + Vector3(0, 0.4, 0), 6.0, 1.0, 1.0)
				rec.node.add_child(bm)
				rec.bolt = bm
			rec.jt -= dt


## Forma de partícula de cada elemento (fx_particles: 0 redonda, 1 estrella, 2 pétalo, 3 esquirla).
static func el_shape(e: String) -> int:
	return {"rayo": 1, "luz": 1, "hielo": 1, "viento": 2, "tierra": 3}.get(e, 0)


## Estela de una bola: chispas con la forma y el comportamiento de cada elemento.
func _trail(P, e: String, pos: Vector3, n: int) -> void:
	for k in n:
		var p := pos + Vector3((r() - 0.5) * 0.35, (r() - 0.5) * 0.35, (r() - 0.5) * 0.35)
		var v := Vector3(r() - 0.5, r() - 0.5, r() - 0.5)
		match e:
			"fuego":
				if r() < 0.25: # humo anaranjado de bordes nítidos
					P.emit(p, v + Vector3(0, 1.0, 0), 0.5, K.hdr("#ff7a2a", 0.5), 0.45, 2, 5)
				else:
					P.emit(p, v + Vector3(0, 1.5, 0), 0.4, K.hdr("#ffd06a" if r() < 0.4 else "#ff7a2a", 1.5), 0.34, 3, 0)
			"rayo":
				P.emit(p, v * 9, 0.18, K.hdr("#d8ecff" if r() < 0.5 else "#7ab4ff", 2.2), 0.24, 0, 4 if r() < 0.6 else 1)
			"hielo":
				P.emit(p, v, 0.6, K.hdr("#e6fbff" if r() < 0.5 else "#8ee8ff", 1.6), 0.24, -3, 1 if r() < 0.5 else 3)
			"veneno":
				P.emit(p, v + Vector3(0, 0.8, 0), 0.5, K.hdr("#b4ff6a" if r() < 0.5 else "#7ad84a", 1.3), 0.26, 1.5, 0)
			"oscuridad":
				P.emit(p, -v * 2, 0.4, K.hdr("#c89aff" if r() < 0.3 else "#7a3aff", 1.5), 0.3, 0, 0)
			"viento":
				P.emit(p, v * 2, 0.5, K.hdr("#eafff6" if r() < 0.5 else "#9ee8c0", 1.3), 0.3, 0, 2)
			"tierra":
				P.emit(p, v * 2, 0.45, Color("#c89a5a") if r() < 0.5 else Color("#8a6a48"), 0.26, -9, 3)
			_:
				P.emit(p, v, 0.4, K.hdr("#fff4c8" if r() < 0.5 else "#ffd98a", 1.8), 0.26, 0, 1)


## Círculo mágico en el suelo (efectos de punto, ulti, aviso del rayo, carga).
func _circle(parent: Node3D, hex: String, R: float, k: float = 1.6, runes: int = 16) -> MeshInstance3D:
	var c := K.put(parent, K.circle_mesh(), K.circle_mat(K.hdr(hex, 0.45 + k * 0.45), 0.9, runes), Vector3(0, 0.08, 0), 0.0, false)
	c.scale = Vector3.ONE * R
	return c


func _update_point(rec: Dictionary, f: Dictionary, dt: float) -> void:
	var P = fxr.parts
	var t: float = f.t
	var dur: float = f.dur
	var s: Vector3 = f.s
	var hex: String = Magic.color(f.e)
	var ring: MeshInstance3D = rec.ring
	var R: float = float(f.get("R", 4.5 if f.k == "cristal" else 5.0))
	var fade := 1.0 - JS.smooth(dur - 0.4, dur, t)
	var cm := ring.material_override as ShaderMaterial
	cm.set_shader_parameter("spin", t * 1.5)
	cm.set_shader_parameter("fill", minf(1.0, t / 0.35))
	cm.set_shader_parameter("alpha", (0.75 + 0.25 * absf(sin(t * 8))) * fade)
	ring.scale = Vector3.ONE * R * (0.6 + 0.4 * minf(1.0, t / 0.2))
	if rec.get("light") != null: # solo pilar y ulti tienen luz
		rec.light.l.position = s + Vector3(0, 3, 0)
	match f.k:
		"cristal": # círculo que avisa y, al estallar, cristales de hielo facetados con destello
			if f.done and not rec.made:
				rec.made = true
				for i in 9:
					var a := i * TAU / 9
					var d := 0.0 if i == 0 else 1.6 + (i % 2) * 1.2
					var m := K.put(rec.node, K.crystal(0.55, 2.8), rec.mat, Vector3(sin(a) * d, -0.2, cos(a) * d))
					m.basis = K.euler_xyz((r() - 0.5) * 0.6, r() * 6, (r() - 0.5) * 0.6) * Basis.from_scale(Vector3(0.8, 1.7 if i == 0 else 1.0, 0.8))
					var gl := K.put(m, K.crystal(0.55, 2.8), rec.glass, Vector3.ZERO, 0.0, false)
					gl.scale = Vector3.ONE * 1.12
				rec.flash = K.flare(rec.node, K.hdr("#bff6ff", 1.6), Vector3(0, 2.2, 0), 7.0, 1.0, 2.0)
				P.burst(s + Vector3(0, 1, 0), K.hdr("#dffaff", 1.6), 40, 8, 0.35, 0.7, -8, 1)
				P.burst(s + Vector3(0, 0.5, 0), K.hdr("#8ee8ff", 1.2), 20, 6, 0.3, 0.6, -10, 3)
				fxr.add_shake(0.3)
			if rec.has("flash"):
				var k := clampf((t - 0.3) / 0.35, 0, 1)
				rec.flash.scale = Vector3.ONE * (4.0 + 6.0 * k)
				(rec.flash.material_override as ShaderMaterial).set_shader_parameter("alpha", 1.0 - k)
			elif r() < 0.5: # escarcha que se junta en el centro
				var a := r() * TAU
				P.emit(s + Vector3(cos(a) * R, 0.3, sin(a) * R), Vector3(-cos(a) * R * 3, 1, -sin(a) * R * 3), 0.3, K.hdr("#dffaff", 1.6), 0.25, 0, 1)
			rec.node.scale = Vector3.ONE * maxf(0.01, fade)
		"pilar": # rayo de luz fino mientras se forma; ancho al caer; se apaga
			var on := t >= 0.5
			var k := (0.12 + 0.06 * sin(t * 30)) if not on else maxf(0.01, 1.0 - (t - 0.5) / 0.9)
			if on: # al caer se abre un instante más ancho
				k *= 1.0 + 0.5 * maxf(0.0, 1.0 - (t - 0.5) / 0.15)
			rec.beam.scale = Vector3(k, 1, k)
			rec.beam_core.scale = Vector3(k, 1, k)
			for i in rec.rings.size():
				var rg: MeshInstance3D = rec.rings[i]
				rg.position.y = fmod(t * 9.0 + i * 3.0, 9.0)
				rg.scale = Vector3.ONE * maxf(0.05, k * (1.2 - rg.position.y / 12.0))
			rec.top.scale = Vector3.ONE * (2.5 if not on else 9.0 * k)
			(rec.top.material_override as ShaderMaterial).set_shader_parameter("spin", t * 2.0)
			for i in (4 if on else 1):
				P.emit(s + Vector3((r() - 0.5) * 3, r() * 2, (r() - 0.5) * 3), Vector3(0, 6 + r() * 6, 0), 0.8, K.hdr("#fff0b0", 1.8), 0.3, 0, 1 if r() < 0.4 else 0)
		"nube":
			var k := minf(1, t / 0.4) * minf(1, (dur - t) / 0.5)
			for c in rec.node.get_children():
				if c != ring:
					c.rotation.y += dt * 0.6
			rec.node.scale = Vector3.ONE * maxf(0.01, k)
			for i in 3:
				var a := r() * TAU
				var rr := sqrt(r()) * R
				P.emit(s + Vector3(cos(a) * rr, 0.3 + r() * 2, sin(a) * rr), Vector3(0, 0.6 + r(), 0), 1.0, K.hdr("#b4ff6a" if i == 0 else hex, 1.1), 0.4 if i else 0.28, 0, 0)
		"vortice": # núcleo negro, aros que giran y partículas que caen en espiral hacia dentro
			rec.torus.rotation = Vector3(0.5, t * 5, 0)
			rec.torus2.rotation = Vector3(-0.7, -t * 4, 0.4)
			rec.disk.rotation = Vector3(0.25, -t * 3, 0.1)
			rec.core.scale = Vector3.ONE * (1.1 + 0.15 * sin(t * 12))
			for i in 4:
				var a := r() * TAU
				var rr := 1.5 + r() * 5
				var p := s + Vector3(cos(a) * rr, 0.3 + r() * 2.5, sin(a) * rr)
				P.emit(p, Vector3(-cos(a) * rr * 1.2 - sin(a) * 4, 0.5, -sin(a) * rr * 1.2 + cos(a) * 4), 0.6, K.hdr("#c89aff" if i == 0 else hex, 1.5), 0.3, 0, 0)
		"ulti": # zona enorme: cada elemento con sus partículas
			var dm := rec.disc.material_override as ShaderMaterial
			dm.set_shader_parameter("spin", -t * 2.2)
			dm.set_shader_parameter("alpha", 0.8 * fade)
			dm.set_shader_parameter("fill", minf(1.0, t / dur))
			var e: String = f.e
			var sh := el_shape(e)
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
				P.emit(p, v, 0.9, K.hdr(hex, 1.4) if e != "tierra" else Color("#c89a5a"), 0.4, g, sh if i % 3 else 1)
			if int(floor(t * 30)) % 4 == 0 and t < dur:
				fxr.add_shake(0.15)

# ---------------- escudo y carga del jugador local ----------------
var _shield_node: MeshInstance3D = null
var _shield_e := ""
var _charge_node: MeshInstance3D = null
var _charge_in: MeshInstance3D = null # segundo círculo, pequeño, flotando a la altura de la mano
var _pt := 0.0
var _shield_hit := 0.0
var _shield_pop := 0.0


## fx_root: el escudo recibe un golpe (destello del panal) o se levanta (crece de golpe).
func shield_hit() -> void:
	_shield_hit = 1.0


func shield_pop() -> void:
	_shield_pop = 1.0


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
			_shield_node = K.put(self, K.ball(1, 32, 20), K.shield_mat(K.hdr(Magic.color(_shield_e), 1.1), 1.0, 1.0), Vector3.ZERO, 0.0, false)
		_shield_hit = maxf(0.0, _shield_hit - dt * 4.0)
		_shield_pop = maxf(0.0, _shield_pop - dt * 3.0)
		var sm := _shield_node.material_override as ShaderMaterial
		sm.set_shader_parameter("hit", _shield_hit)
		var left := float(S.t) if S.has("t") else 99.0
		sm.set_shader_parameter("alpha", (0.55 + 0.45 * float(S.hp) / maxf(1.0, float(S.max))) * (0.5 + 0.5 * absf(sin(_pt * 12)) if left < 2.0 else 1.0))
		_shield_node.position = Pl.pos + Vector3(0, 1.0, 0)
		var k := (0.85 + 0.15 * float(S.hp) / maxf(1.0, float(S.max))) * (1.0 + 0.03 * sin(_pt * 6)) * 1.6 * (1.0 + 0.25 * _shield_pop * _shield_pop)
		_shield_node.scale = Vector3.ONE * k
		_shield_node.rotation.y = _pt * 0.4
		if r() < 0.5: # chispas que recorren la superficie
			var a := r() * TAU
			var u := r() * 2 - 1
			var q := sqrt(1 - u * u)
			P.emit(_shield_node.position + Vector3(cos(a) * q, u, sin(a) * q) * k, Vector3(0, 0.4, 0), 0.5, K.hdr(Magic.color(_shield_e), 1.6), 0.2, 0, el_shape(_shield_e) if r() < 0.5 else 1)
	elif _shield_node != null:
		_shield_node.free()
		_shield_node = null
		_shield_e = ""
	if Pl.chan != null and Pl.dead <= 0: # círculo mágico a los pies mientras cargas: las runas giran y el arco se llena
		var hex: String = Magic.color(String(Pl.chan.e))
		var tier: int = int(Pl.chan.get("tier", 1))
		if _charge_node == null:
			_charge_node = K.put(self, K.circle_mesh(), K.circle_mat(K.hdr(hex, 1.25), 1.0, 12 if tier == 3 else 16), Vector3.ZERO, 0.0, false)
			_charge_in = K.put(self, K.circle_mesh(), K.circle_mat(K.hdr(hex, 1.2), 0.8, 8), Vector3.ZERO, 0.0, false)
		var fr: float = Spells.charge_frac(Pl)
		var R0 := 2.6 if tier == 2 else (1.3 if tier == 3 else 1.7)
		var cm := _charge_node.material_override as ShaderMaterial
		cm.set_shader_parameter("fill", fr)
		cm.set_shader_parameter("spin", _pt * (1.5 + fr * 3.0))
		cm.set_shader_parameter("alpha", 0.7 + 0.3 * fr + (0.3 * absf(sin(_pt * 20)) if fr >= 0.95 else 0.0))
		_charge_node.position = Pl.pos + Vector3(0, 0.06, 0)
		_charge_node.scale = Vector3.ONE * R0 * (0.75 + 0.25 * minf(1.0, fr * 4.0))
		var hand: Vector3 = Spells.hand_pos(Pl)
		# círculo pequeño delante de la mano, vertical y mirando hacia delante
		var im := _charge_in.material_override as ShaderMaterial
		im.set_shader_parameter("fill", fr)
		im.set_shader_parameter("spin", -_pt * 4.0)
		var fwd := Vector3(sin(Pl.face), 0, cos(Pl.face))
		_charge_in.position = hand + fwd * 0.35
		_charge_in.basis = Basis.looking_at(fwd, Vector3.UP) * Basis(Vector3.RIGHT, PI / 2) * Basis.from_scale(Vector3.ONE * (0.25 + 0.35 * fr))
		# partículas que suben del círculo en espiral y se juntan en la mano
		var a := _pt * 7.0 + r() * 0.6
		var rr: float = _charge_node.scale.x * 0.95
		P.emit(Pl.pos + Vector3(cos(a) * rr, 0.1, sin(a) * rr), Vector3(-sin(a) * 1.5, 1.6 + fr * 2.0, cos(a) * 1.5), 0.6, K.hdr(hex, 1.4), 0.18 + fr * 0.12, 0, 1 if r() < 0.3 else 0)
		var sp := hand + Vector3((r() - 0.5) * 1.4, (r() - 0.5) * 1.4, (r() - 0.5) * 1.4)
		P.emit(sp, (hand - sp) * 3.0, 0.3, K.hdr(hex, 1.4 + fr), 0.16 + fr * 0.18, 0, el_shape(String(Pl.chan.e)) if r() < 0.5 else 0)
	elif _charge_node != null:
		_charge_node.free()
		_charge_node = null
		if _charge_in != null:
			_charge_in.free()
			_charge_in = null

func _bolt_mat() -> StandardMaterial3D:
	if not _geo.has("boltM"):
		_geo.boltM = K.basic(Color(5, 5.4, 6), 1.0, false, true)
	return _geo.boltM


func _bolt_glow() -> StandardMaterial3D:
	if not _geo.has("boltG"):
		_geo.boltG = K.basic(K.hdr("#5a9aff", 1.2), 0.45, false, true) # halo con alfa: se ve azul también contra el cielo claro
	return _geo.boltG
