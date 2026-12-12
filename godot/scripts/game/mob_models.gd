## Procedural creature models: port of mobMesh(kind,opt) (mundo.html 782-907) and of the practice golem
## built in the golem loop (mundo.html 729-745), plus the three.js geometry builders they need.
##
## build(kind, opt) returns a Node3D (the reference's `g`) whose metadata mirror mobMesh's return value:
##   "mats"  Array[StandardMaterial3D]  materials driven by the hit flash (reference `mats`)
##   "legs"  Array[Node3D]              leg pivots in reference order (animLegs)
##   "extra" Dictionary                 pivots/materials used by animEnt: tail, body, aL, aR, core, torso,
##                                       head, wL, wR, pL, pR, bow, cl (espectro cloth material),
##                                       ghost (goblin asesino), golem_mat
## Pivots are also named in the tree (Leg0.., Tail, Body, ArmL, ArmR, Core, Torso, Head, WingL, WingR,
## PincerL, PincerR, Bow, HandL, HandR, Weapon) so tests and tools can find them.
## opt: {lvl:int (goblin variants), col:String (golem element colour)}.
## Civilisation kinds `<race>_<role>` (races orco/elfo/delfo/enano, roles gue/exp/arq/cha/esc/rey and the
## merchant look 'mer', which is not a MOB kind) are built by _civ(), a port of the teammate's civBody
## (mundo_razas_wip.html 1111-1167). creature_visual.gd only uses it for dwarves (enano_*) and as the
## fallback when the orc/elf glTF models cannot be loaded; civ_hand_props() lends its weapon builders to
## the glTF models.
##
## Geometry follows three.js exactly (same vertex layout for cylinders/cones/spheres/tori/octahedra/
## planes/shapes, Y-up right-handed), emitted with Godot's clockwise front faces. `flatShading:true`
## materials (every mobMesh M()) get flat normals baked into the mesh, since Godot materials have no
## flat-shading switch. Capsules use Godot's CapsuleMesh (radius r, height len+2r) — tessellation
## differs slightly from three's LatheGeometry capsule. Sprites (glowTex) are additive billboard quads
## with the same radial gradient. Every node uses Euler order XYZ like three.js.
extends RefCounted

static var _cache := {}
static var _glow_tex: GradientTexture2D

var root: Node3D
var mats: Array = []
var legs: Array = []
var extra := {}


# =====================================================================================================
# geometry (three.js conventions)
# =====================================================================================================

## Emits an ArrayMesh from three.js-ordered (counter-clockwise) triangles. `flat` bakes face normals.
static func commit(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array, flat: bool,
		col := PackedColorArray(), xf := Basis.IDENTITY, uv := PackedVector2Array()) -> ArrayMesh:
	if xf != Basis.IDENTITY:
		for i in v.size():
			v[i] = xf * v[i]
			if i < n.size():
				n[i] = (xf * n[i]).normalized()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	if flat:
		var fv := PackedVector3Array()
		var fn := PackedVector3Array()
		var fc := PackedColorArray()
		var fu := PackedVector2Array()
		for i in range(0, idx.size(), 3):
			var a := idx[i]
			var b := idx[i + 1]
			var c := idx[i + 2]
			var nn := (v[b] - v[a]).cross(v[c] - v[a])
			if nn.length_squared() < 1e-24:
				continue
			nn = nn.normalized()
			for k in [a, c, b]:
				fv.append(v[k])
				fn.append(nn)
				if not col.is_empty():
					fc.append(col[k])
				if not uv.is_empty():
					fu.append(uv[k])
		arr[Mesh.ARRAY_VERTEX] = fv
		if not uv.is_empty():
			arr[Mesh.ARRAY_TEX_UV] = fu
		arr[Mesh.ARRAY_NORMAL] = fn
		if not col.is_empty():
			arr[Mesh.ARRAY_COLOR] = fc
	else:
		var ri := PackedInt32Array()
		ri.resize(idx.size())
		for i in range(0, idx.size(), 3):
			ri[i] = idx[i]
			ri[i + 1] = idx[i + 2]
			ri[i + 2] = idx[i + 1]
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_INDEX] = ri
		if not uv.is_empty():
			arr[Mesh.ARRAY_TEX_UV] = uv
		if not col.is_empty():
			arr[Mesh.ARRAY_COLOR] = col
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _cached(key: String) -> Mesh:
	return _cache.get(key)


static func _store(key: String, m: Mesh) -> Mesh:
	_cache[key] = m
	return m


## THREE.CylinderGeometry(rt, rb, h, seg, hseg, open, thetaStart, thetaLength); ConeGeometry = rt 0.
static func cyl(rt: float, rb: float, h: float, seg: int, open := false, ts := 0.0, tl := TAU, flat := true, hseg := 1) -> Mesh:
	var key := "cyl%s" % [[rt, rb, h, seg, open, ts, tl, flat, hseg]]
	if _cache.has(key):
		return _cache[key]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array() # u alrededor, v de arriba (0) a abajo (1): las texturas pintadas lo usan
	var idx := PackedInt32Array()
	var slope := (rb - rt) / h
	var grid: Array = []
	for y in hseg + 1:
		var row: Array = []
		var vv := float(y) / hseg
		var rad := vv * (rb - rt) + rt
		for x in seg + 1:
			var th := float(x) / seg * tl + ts
			row.append(v.size())
			uv.append(Vector2(float(x) / seg, vv))
			v.append(Vector3(rad * sin(th), -vv * h + h / 2.0, rad * cos(th)))
			n.append(Vector3(sin(th), slope, cos(th)).normalized())
		grid.append(row)
	for x in seg:
		for y in hseg:
			var a: int = grid[y][x]
			var b: int = grid[y + 1][x]
			var c: int = grid[y + 1][x + 1]
			var d: int = grid[y][x + 1]
			if rt > 0 or y != 0:
				idx.append_array([a, b, d])
			if rb > 0 or y != hseg - 1:
				idx.append_array([b, c, d])
	if not open:
		for top in [true, false]:
			var r := rt if top else rb
			if r <= 0:
				continue
			var sgn := 1.0 if top else -1.0
			var c0 := v.size()
			for x in range(1, seg + 1):
				v.append(Vector3(0, h / 2.0 * sgn, 0))
				uv.append(Vector2(0.5, 0.0 if top else 1.0))
				n.append(Vector3(0, sgn, 0))
			var e0 := v.size()
			for x in seg + 1:
				var th := float(x) / seg * tl + ts
				v.append(Vector3(r * sin(th), h / 2.0 * sgn, r * cos(th)))
				uv.append(Vector2(float(x) / seg, 0.0 if top else 1.0))
				n.append(Vector3(0, sgn, 0))
			for x in seg:
				var c := c0 + x
				var i := e0 + x
				if top:
					idx.append_array([i, i + 1, c])
				else:
					idx.append_array([i + 1, i, c])
	return _store(key, commit(v, n, idx, flat, PackedColorArray(), Basis.IDENTITY, uv))


static func cone(r: float, h: float, seg: int, open := false, flat := true) -> Mesh:
	return cyl(0.0, r, h, seg, open, 0.0, TAU, flat)


## THREE.SphereGeometry(r, ws, hs, phiStart, phiLength, thetaStart, thetaLength)
static func sphere(r: float, ws: int, hs: int, ps := 0.0, pl := TAU, ts := 0.0, tl := PI, flat := true) -> Mesh:
	var key := "sph%s" % [[r, ws, hs, ps, pl, ts, tl, flat]]
	if _cache.has(key):
		return _cache[key]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var te := minf(ts + tl, PI)
	var uv := PackedVector2Array()
	var grid: Array = []
	for iy in hs + 1:
		var row: Array = []
		var vv := float(iy) / hs
		for ix in ws + 1:
			var u := float(ix) / ws
			var p := Vector3(-r * cos(ps + u * pl) * sin(ts + vv * tl), r * cos(ts + vv * tl), r * sin(ps + u * pl) * sin(ts + vv * tl))
			row.append(v.size())
			uv.append(Vector2(u, vv))
			v.append(p)
			n.append(p.normalized() if p.length_squared() > 0 else Vector3.UP)
		grid.append(row)
	for iy in hs:
		for ix in ws:
			var a: int = grid[iy][ix + 1]
			var b: int = grid[iy][ix]
			var c: int = grid[iy + 1][ix]
			var d: int = grid[iy + 1][ix + 1]
			if iy != 0 or ts > 0:
				idx.append_array([a, b, d])
			if iy != hs - 1 or te < PI:
				idx.append_array([b, c, d])
	return _store(key, commit(v, n, idx, flat, PackedColorArray(), Basis.IDENTITY, uv))


## THREE.TorusGeometry(R, tube, radialSegments, tubularSegments, arc) — ring in the XY plane.
static func torus(rr: float, tube: float, rs: int, ts: int, arc := TAU, flat := true) -> Mesh:
	var key := "tor%s" % [[rr, tube, rs, ts, arc, flat]]
	if _cache.has(key):
		return _cache[key]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in rs + 1:
		for i in ts + 1:
			var u := float(i) / ts * arc
			var w := float(j) / rs * TAU
			var p := Vector3((rr + tube * cos(w)) * cos(u), (rr + tube * cos(w)) * sin(u), tube * sin(w))
			v.append(p)
			n.append((p - Vector3(rr * cos(u), rr * sin(u), 0)).normalized())
	for j in range(1, rs + 1):
		for i in range(1, ts + 1):
			var a := (ts + 1) * j + i - 1
			var b := (ts + 1) * (j - 1) + i - 1
			var c := (ts + 1) * (j - 1) + i
			var d := (ts + 1) * j + i
			idx.append_array([a, b, d, b, c, d])
	return _store(key, commit(v, n, idx, flat))


## THREE.OctahedronGeometry(r) (always flat in three.js: non-indexed polyhedron)
static func octa(r: float) -> Mesh:
	var key := "oct%s" % r
	if _cache.has(key):
		return _cache[key]
	var p := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
	var v := PackedVector3Array()
	for q in p:
		v.append(q * r)
	var idx := PackedInt32Array([0, 2, 4, 0, 4, 3, 0, 3, 5, 0, 5, 2, 1, 2, 5, 1, 5, 3, 1, 3, 4, 1, 4, 2])
	return _store(key, commit(v, PackedVector3Array(), idx, true))


static func box(w: float, h: float, d: float) -> Mesh:
	var key := "box%s" % [[w, h, d]]
	if _cache.has(key):
		return _cache[key]
	var b := BoxMesh.new()
	b.size = Vector3(w, h, d)
	return _store(key, b)


## THREE.CapsuleGeometry(r, len, capSegments, radialSegments) → Godot CapsuleMesh (height = len + 2r).
static func capsule(r: float, l: float, capseg: int, radseg: int, flat := true) -> Mesh:
	var key := "cap%s" % [[r, l, capseg, radseg, flat]]
	if _cache.has(key):
		return _cache[key]
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = l + 2 * r
	c.radial_segments = radseg
	c.rings = capseg
	if not flat:
		return _store(key, c)
	# flat normals: keep Godot's winding, orient each face normal like its vertex normals
	var a := c.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var cu: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var fu := PackedVector2Array()
	var fv := PackedVector3Array()
	var fn := PackedVector3Array()
	for i in range(0, idx.size(), 3):
		var i0 := idx[i]
		var i1 := idx[i + 1]
		var i2 := idx[i + 2]
		var f := (v[i1] - v[i0]).cross(v[i2] - v[i0])
		if f.length_squared() < 1e-24:
			continue
		f = f.normalized()
		if f.dot(nn[i0] + nn[i1] + nn[i2]) < 0:
			f = -f
		for k in [i0, i1, i2]:
			fv.append(v[k])
			fn.append(f)
			fu.append(cu[k])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = fv
	arr[Mesh.ARRAY_NORMAL] = fn
	arr[Mesh.ARRAY_TEX_UV] = fu
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _store(key, m)


## THREE.PlaneGeometry(w, h, ws, hs) raw data (vertices row by row from the top, normal +Z), so callers
## can deform it (hero cape). Returns [v, n, idx].
static func plane_data(w: float, h: float, ws := 1, hs := 1) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	for iy in hs + 1:
		var y := iy * h / hs - h / 2.0
		for ix in ws + 1:
			v.append(Vector3(ix * w / ws - w / 2.0, -y, 0))
			n.append(Vector3(0, 0, 1))
	for iy in hs:
		for ix in ws:
			var a := ix + (ws + 1) * iy
			var b := ix + (ws + 1) * (iy + 1)
			var c := ix + 1 + (ws + 1) * (iy + 1)
			var d := ix + 1 + (ws + 1) * iy
			idx.append_array([a, b, d, b, c, d])
	return [v, n, idx]


static func plane(w: float, h: float, ws := 1, hs := 1, flat := true) -> Mesh:
	var key := "pln%s" % [[w, h, ws, hs, flat]]
	if _cache.has(key):
		return _cache[key]
	var d := plane_data(w, h, ws, hs)
	return _store(key, commit(d[0], d[1], d[2], flat))


## Points of a three.js Shape built with moveTo/lineTo/quadraticCurveTo; `pts` items are [x,y] (line)
## or [cx,cy,x,y] (quadratic, curveSegments divisions). Consecutive duplicates removed, closed implicitly.
static func shape_points(pts: Array, divisions := 10) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cur := Vector2(pts[0][0], pts[0][1])
	out.append(cur)
	for i in range(1, pts.size()):
		var p: Array = pts[i]
		if p.size() == 4:
			var c := Vector2(p[0], p[1])
			var e := Vector2(p[2], p[3])
			for k in range(1, divisions + 1):
				var t := float(k) / divisions
				var q := cur * (1 - t) * (1 - t) + c * 2 * (1 - t) * t + e * t * t
				if not q.is_equal_approx(out[out.size() - 1]):
					out.append(q)
			cur = e
		else:
			cur = Vector2(p[0], p[1])
			if not cur.is_equal_approx(out[out.size() - 1]):
				out.append(cur)
	if out.size() > 1 and out[out.size() - 1].is_equal_approx(out[0]):
		out.remove_at(out.size() - 1)
	# three.js reverses clockwise outlines; keep them counter-clockwise
	var area := 0.0
	for i in out.size():
		var a := out[i]
		var b := out[(i + 1) % out.size()]
		area += a.x * b.y - b.x * a.y
	if area < 0:
		out.reverse()
	return out


static func _tris_ccw(pts: PackedVector2Array) -> PackedInt32Array:
	var tri := Geometry2D.triangulate_polygon(pts)
	for i in range(0, tri.size(), 3):
		var a := pts[tri[i]]
		var b := pts[tri[i + 1]]
		var c := pts[tri[i + 2]]
		if (b - a).cross(c - a) < 0:
			var t := tri[i + 1]
			tri[i + 1] = tri[i + 2]
			tri[i + 2] = t
	return tri


## THREE.ShapeGeometry (flat polygon in XY, normal +Z), optionally transformed (e.g. rotateX).
static func shape_mesh(key: String, pts: PackedVector2Array, xf := Basis.IDENTITY) -> Mesh:
	if _cache.has(key):
		return _cache[key]
	var v := PackedVector3Array()
	for p in pts:
		v.append(Vector3(p.x, p.y, 0))
	return _store(key, commit(v, PackedVector3Array(), _tris_ccw(pts), true, PackedColorArray(), xf))


## THREE.ExtrudeGeometry(shape,{depth:d, bevelEnabled, bevelThickness:d*.4, bevelSize:d*.35,
## bevelSegments:1}) then translate(0,0,-d/2): caps at z = d/2±.4d with the plain outline and the
## outline grown by .35d (per-vertex miter) at z = ±d/2.
static func extrude(key: String, pts: PackedVector2Array, d: float) -> Mesh:
	if _cache.has(key):
		return _cache[key]
	var cnt := pts.size()
	var grown := PackedVector2Array()
	for i in cnt:
		var p0 := pts[(i - 1 + cnt) % cnt]
		var p1 := pts[i]
		var p2 := pts[(i + 1) % cnt]
		var e0 := (p1 - p0).normalized()
		var e1 := (p2 - p1).normalized()
		var n0 := Vector2(e0.y, -e0.x)
		var n1 := Vector2(e1.y, -e1.x)
		var m := (n0 + n1)
		var s := m.length()
		m = n1 if s < 1e-6 else m / s
		# three.js getBevelVec caps the miter at sqrt(2)·bevelSize on sharp corners
		var k := minf(1.0 / maxf(1e-3, m.dot(n1)), sqrt(2.0))
		grown.append(p1 + m * d * 0.35 * k)
	var zs := [d * 0.9, d * 0.5, -d * 0.5, -d * 0.9]
	var rings := [pts, grown, grown, pts]
	var v := PackedVector3Array()
	for r in 4:
		var ring: PackedVector2Array = rings[r]
		for p in ring:
			v.append(Vector3(p.x, p.y, zs[r]))
	var idx := PackedInt32Array()
	var tri := _tris_ccw(pts)
	for i in range(0, tri.size(), 3):
		idx.append_array([tri[i], tri[i + 1], tri[i + 2]]) # front cap (+Z)
		var o := 3 * cnt
		idx.append_array([o + tri[i], o + tri[i + 2], o + tri[i + 1]]) # back cap
	for r in 3:
		for i in cnt:
			var j := (i + 1) % cnt
			var a := r * cnt + i
			var b := r * cnt + j
			var c := (r + 1) * cnt + j
			var e := (r + 1) * cnt + i
			idx.append_array([a, e, b, b, e, c])
	return _store(key, commit(v, PackedVector3Array(), idx, true))


# =====================================================================================================
# materials
# =====================================================================================================

## three.js hex colour (sRGB) → Color
static func hexc(h: int) -> Color:
	return Color.hex((h << 8) | 0xff)


## MeshStandardMaterial
static func std(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


## MeshBasicMaterial with a LINEAR colour (may exceed 1, e.g. new THREE.Color(3,.5,.3)): unshaded,
## stored sRGB-encoded without clamping so values > 1 still feed glow/bloom.
static func basic_lin(lin: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(lin.r, lin.g, lin.b).linear_to_srgb()
	return m


## MeshBasicMaterial with an sRGB hex colour
static func basic_hex(h: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = hexc(h)
	return m


# -----------------------------------------------------------------------------------------------------
# texturas pintadas (estilo anime): se generan por código una sola vez y se comparten. Son claras (≤ 1)
# y multiplican el albedo_color del material, así el color base de cada pieza sigue mandando (y los
# tests que miran albedo_color no cambian). u = alrededor de la pieza, v = de arriba (0) a abajo (1).
# -----------------------------------------------------------------------------------------------------

static var _ptex := {}


static func _h2(x: int, y: int, s: int) -> float:
	var n := (x * 374761393 + y * 668265263 + s * 982451653) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0


## Ruido de valor que se repite cada `px` celdas en u (las piezas dan la vuelta sin costura).
static func _vn(u: float, v: float, fx: int, fy: float, s: int) -> float:
	var x := u * fx
	var y := v * fy
	var ix := int(floor(x))
	var iy := int(floor(y))
	var tx := x - ix
	var ty := y - iy
	tx = tx * tx * (3 - 2 * tx)
	ty = ty * ty * (3 - 2 * ty)
	var a := _h2(posmod(ix, fx), iy, s)
	var b := _h2(posmod(ix + 1, fx), iy, s)
	var c := _h2(posmod(ix, fx), iy + 1, s)
	var d := _h2(posmod(ix + 1, fx), iy + 1, s)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


## Posteriza en pocas bandas, como una pincelada plana.
static func _band(x: float, n: int) -> float:
	return floorf(clampf(x, 0.0, 0.999) * n) / maxf(1.0, n - 1.0)


## Textura pintada por tipo: fur (lomo oscuro → vientre claro con mechones), skin (piel con matices),
## scale (escamas), cloth (tela con bordado en el borde), metal, horn (degradado a la punta), wood, leather,
## stone (grietas), iris (ojo anime con alfa), rune (runas brillantes con alfa).
static func ptex(kind: String) -> ImageTexture:
	if _ptex.has(kind):
		return _ptex[kind]
	var W := 64
	var H := 64 if kind != "fur" else 128
	var img := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	for j in H:
		for i in W:
			var u := (i + 0.5) / W
			var v := (j + 0.5) / H
			var c := Color(1, 1, 1, 1)
			match kind:
				"fur":
					# mechones: trazos verticales con la punta clara, en 3 tonos planos
					var lane := _h2(int(u * 24), 0, 7)
					var t := fposmod(v * 9.0 + lane, 1.0)
					var tuft := 1.0 - t
					var sh := lerpf(0.72, 1.0, smoothstep(0.3, 0.78, v)) # lomo oscuro, vientre claro
					var k := sh * (0.86 + 0.14 * _band(tuft * 0.8 + _vn(u, v, 24, 9, 3) * 0.4, 3))
					var warm := smoothstep(0.55, 0.9, v)
					c = Color(k, k * (1.0 - 0.02 * warm), k * (1.0 - 0.07 * warm))
				"skin":
					var n := _vn(u, v, 6, 6, 11) * 0.6 + _vn(u, v, 16, 16, 12) * 0.4
					var k := 0.8 + 0.2 * _band(n, 4)
					if _vn(u, v, 28, 28, 13) > 0.8:
						k *= 0.9 # pecas
					k *= lerpf(1.0, 0.93, v)
					c = Color(k, k * 1.01, k * 0.98)
				"scale":
					var row := floorf(v * 10.0)
					var su := u * 12.0 + (0.5 if int(row) % 2 else 0.0)
					var cu := fposmod(su, 1.0) - 0.5
					var cv := fposmod(v * 10.0, 1.0)
					var d := Vector2(cu, cv * 0.9).length()
					var k := lerpf(1.0, 0.78, smoothstep(0.1, 0.5, d))
					if d > 0.5 and d < 0.6:
						k = 0.6 # borde de cada escama
					c = Color(k, k, k)
				"cloth":
					var weave := 0.96 if (i + j) % 2 == 0 else 1.0
					var k := 0.8 * weave
					if v > 0.84 and v < 0.96: # ribete bordado junto al borde
						var dm := absf(fposmod(u * 16.0, 1.0) - 0.5) + absf((v - 0.9) / 0.06) * 0.5
						k = 1.0 if dm < 0.32 else 0.9
					if absf(v - 0.84) < 0.012 or absf(v - 0.96) < 0.012:
						k = 0.42
					c = Color(k, k, k)
				"metal":
					var k := lerpf(1.0, 0.72, smoothstep(0.0, 0.55, v))
					if v > 0.22 and v < 0.3:
						k = 1.0 # banda de brillo
					k *= 0.96 + 0.04 * _h2(0, j, 21)
					c = Color(k, k, k * 1.0)
				"horn":
					var k := lerpf(1.0, 0.62, v)
					if fposmod(v * 7.0, 1.0) < 0.12:
						k *= 0.88 # anillos
					c = Color(k, k * 0.98, k * 0.94)
				"wood":
					var g := sin((u * 3.0 + _vn(u, v, 4, 3, 31) * 0.8) * TAU * 3.0)
					var k := 0.8 + 0.2 * _band(0.5 + 0.5 * g, 3)
					c = Color(k, k * 0.97, k * 0.93)
				"leather":
					var k := 0.78 + 0.22 * _band(_vn(u, v, 8, 8, 41), 3)
					if v < 0.05 or v > 0.95 or (fposmod(u * 20.0, 1.0) < 0.5 and absf(v - 0.12) < 0.015):
						k = 0.62 # costuras
					c = Color(k, k, k)
				"stone":
					var n := _vn(u, v, 5, 5, 51)
					var k := 0.8 + 0.2 * _band(n, 3)
					var cr := absf(_vn(u, v, 7, 7, 52) - 0.5)
					if cr < 0.025:
						k = 0.5 # grietas
					c = Color(k, k, k * 1.02)
				"iris":
					var p := Vector2(u - 0.5, v - 0.5) * 2.0
					var r := p.length()
					var k := lerpf(0.55, 1.0, smoothstep(-0.7, 0.8, p.y)) # más claro abajo, sombra del párpado arriba
					if r < 0.34:
						k = 0.07 # pupila
					elif r > 0.84:
						k = 0.18 # anillo oscuro
					c = Color(k, k, k, 1.0 if r < 1.0 else 0.0)
				"rune":
					# tres trazos de runa angulosos sobre un círculo
					var p := Vector2(u - 0.5, v - 0.5) * 2.0
					var r := p.length()
					var a := 0.0
					if absf(r - 0.86) < 0.07:
						a = 1.0
					if absf(p.x) < 0.07 and absf(p.y) < 0.6:
						a = 1.0
					if absf(p.y - p.x * 0.9 + 0.1) < 0.08 and absf(p.x) < 0.45:
						a = 1.0
					if absf(p.y + p.x * 0.9 - 0.35) < 0.08 and p.x > -0.05 and p.x < 0.45:
						a = 1.0
					c = Color(1, 1, 1, a)
			img.set_pixel(i, j, c)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_ptex[kind] = t
	return t


## Pone una textura pintada a un material (uv1_scale repite el dibujo en u).
static func tx(m: StandardMaterial3D, kind: String, rep := Vector2.ONE) -> StandardMaterial3D:
	m.albedo_texture = ptex(kind)
	m.uv1_scale = Vector3(rep.x, rep.y, 1)
	return m


## glowTex (mundo.html 348): 64² radial gradient, alpha 1 → .45 at .3 → 0.
static func glow_tex() -> GradientTexture2D:
	if _glow_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = g
		_glow_tex.width = 64
		_glow_tex.height = 64
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
	return _glow_tex


## THREE.Sprite(SpriteMaterial{map:glowTex,color,opacity,AdditiveBlending,depthWrite:false}) scaled `s`.
static func glow_sprite(c: Color, opacity: float, s: float, pos: Vector3, parent: Node3D, nm := "Glow") -> MeshInstance3D:
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	gm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	gm.albedo_texture = glow_tex()
	gm.albedo_color = Color(c.r, c.g, c.b, opacity)
	var q := QuadMesh.new()
	q.size = Vector2(s, s)
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = q
	mi.material_override = gm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	parent.add_child(mi)
	return mi


# =====================================================================================================
# builder helpers (mobMesh's M/add/leg/cap/sph)
# =====================================================================================================

## M=c=>MeshStandardMaterial({color:c,roughness:.85,flatShading:true}), pushed to mats
func M(h: int) -> StandardMaterial3D:
	var m := std(hexc(h), 0.85)
	mats.append(m)
	return m


func node(nm: String, pos: Vector3, parent: Node3D, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.rotation_order = EULER_ORDER_XYZ
	n.position = pos
	n.rotation = rot
	parent.add_child(n)
	return n


func add(mesh: Mesh, m: Material, pos: Vector3, parent: Node3D = null, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.rotation_order = EULER_ORDER_XYZ
	o.mesh = mesh
	o.material_override = m
	o.position = pos
	o.rotation = rot
	o.scale = scl
	(parent if parent else root).add_child(o)
	return o


## leg(px,py,pz,w,h,m,p): pivot at the hip with Capsule(w*.55, max(.01,h-w)) hanging h/2 below
func leg(px: float, py: float, pz: float, w: float, h: float, m: Material, p: Node3D = null) -> Node3D:
	var L := node("Leg%d" % legs.size(), Vector3(px, py, pz), p if p else root)
	add(capsule(w * 0.55, maxf(0.01, h - w), 3, 7), m, Vector3(0, -h / 2, 0), L)
	legs.append(L)
	return L


## cap(r,l,m,px,py,pz,rx=PI/2,p): Capsule(r,l,4,10) rotated rx
func cap(r: float, l: float, m: Material, pos: Vector3, rx := PI / 2, p: Node3D = null) -> MeshInstance3D:
	return add(capsule(r, l, 4, 10), m, pos, p, Vector3(rx, 0, 0))


## sph(r,m,px,py,pz,sx,sy,sz,p): Sphere(r,14,10) scaled
func sph(r: float, m: Material, pos: Vector3, scl := Vector3.ONE, p: Node3D = null) -> MeshInstance3D:
	return add(sphere(r, 14, 10), m, pos, p, Vector3.ZERO, scl)


static var _glint: StandardMaterial3D


## Brillo blanco de los ojos (estilo anime): sin sombrear, compartido por todas las criaturas.
static func glint_mat() -> StandardMaterial3D:
	if _glint == null:
		_glint = StandardMaterial3D.new()
		_glint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glint.albedo_color = Color(1, 1, 1)
	return _glint


## Ojo anime: globo grande algo aplanado hacia delante (+z del padre) y un punto de brillo blanco arriba,
## hacia fuera. `side` -1/1 para reflejar el brillo. Devuelve el globo.
func anime_eye(r: float, m: Material, pos: Vector3, p: Node3D, side := 1.0, flat := 0.7, new_part := false) -> MeshInstance3D:
	var e := add(sphere(r, 10, 8, 0.0, TAU, 0.0, PI, false), m, pos, p, Vector3.ZERO, Vector3(1, 1.08, flat))
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if new_part:
		e.set_meta("deco", true)
	# iris pintado (pupila, degradado y anillo) delante del globo
	var im := StandardMaterial3D.new()
	im.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	im.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	im.alpha_scissor_threshold = 0.5
	im.albedo_texture = ptex("iris")
	var ic: Color = (m as StandardMaterial3D).albedo_color if m is StandardMaterial3D else Color.WHITE
	im.albedo_color = Color(minf(ic.r, 1.0), minf(ic.g, 1.0), minf(ic.b, 1.0)).lerp(Color.WHITE, 0.15)
	var q := QuadMesh.new()
	q.size = Vector2(r * 1.7, r * 1.85)
	var d := add(q, im, pos + Vector3(0, 0, r * flat + 0.002), p)
	d.name = "EyeIris"
	d.set_meta("deco", true)
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := add(sphere(r * 0.3, 6, 5), glint_mat(), pos + Vector3(side * r * 0.3, r * 0.4, r * flat + 0.006), p, Vector3.ZERO, Vector3(1, 1, 0.3))
	g.name = "EyeGlint"
	g.set_meta("deco", true)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return e


## Runa brillante (aditiva, sin sombrear) pegada a una superficie que mira a +z del padre.
func rune(sz: float, col: Color, pos: Vector3, p: Node3D, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = ptex("rune")
	m.albedo_color = col.lerp(Color.WHITE, 0.25)
	var q := QuadMesh.new()
	q.size = Vector2(sz, sz)
	var r := add(q, m, pos, p, rot)
	r.name = "Rune"
	r.set_meta("deco", true)
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return r


func _finish(kind: String, opt: Dictionary) -> Node3D:
	root.set_meta("kind", kind)
	root.set_meta("opt", opt)
	root.set_meta("mats", mats)
	root.set_meta("legs", legs)
	root.set_meta("extra", extra)
	return root


## Number of geometry parts (MeshInstance3D minus glow sprites) under `n`.
static func part_count(n: Node) -> int:
	var c := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		if not String(mi.name).begins_with("Glow") and not mi.has_meta("deco"): # deco: adornos anime (ojos, runas)
			c += 1
	return c


# =====================================================================================================
# models
# =====================================================================================================

static func build(kind: String, opt := {}) -> Node3D:
	var b = load("res://scripts/game/mob_models.gd").new()
	return b._build(kind, opt)


func _build(kind: String, opt: Dictionary) -> Node3D:
	root = Node3D.new()
	root.name = kind
	root.rotation_order = EULER_ORDER_XYZ
	var mob: Dictionary = load("res://scripts/data/ref_data.gd").mob(kind)
	if kind == "golem":
		_golem(str(opt.get("col", "#3a9bff")))
	elif kind == "lobo":
		extra.tail = _wolf(root, M(0x6e7074), M(0x3e3f42), Color(3, 0.5, 0.3))
	elif kind == "alfa":
		_alfa()
	elif kind == "titan":
		_titan()
	elif kind == "jabali":
		_jabali()
	elif kind == "ciervo":
		_ciervo()
	elif kind == "oso":
		_oso()
	elif kind == "arana":
		_arana()
	elif kind == "escorpion":
		_escorpion()
	elif kind == "orco" or kind == "orco_jefe":
		_orco(kind == "orco_jefe")
	elif kind == "caballero_espectral":
		_caballero_espectral()
	elif load("res://scripts/game/oath_skins.gd").is_human(kind): # humans of the Salón de la Colina (Oathless)
		load("res://scripts/game/oath_skins.gd").build_into(self, kind)
	elif kind == "caballo": # horse (Oathless horse, oath_horse.gd)
		load("res://scripts/game/oath_horse.gd").build_into(self, opt)
	elif kind == "corcel_sombrio": # shadow steed of the spectral riders (shadow_rider_visual.gd)
		load("res://scripts/game/shadow_rider_visual.gd").build_steed(self, opt)
	elif kind == "jabali_acorazado": # armoured war boar of the dwarf cavalry (boar_visual.gd)
		load("res://scripts/game/boar_visual.gd").build_into(self, opt)
	elif not civ_parse(kind).is_empty():
		var cp := civ_parse(kind)
		_civ(cp[0], cp[1], int(opt.get("lvl", 1)))
	elif mob.has("gob"):
		_goblin(str(mob.gob), int(opt.get("lvl", 1)))
	elif kind == "wyvern" or kind == "dragon_negro":
		_wyvern()
	else:
		_espectro()
	return _finish(kind, opt)


## Practice golem (mundo.html 729-745): gGeo boxes, element core + eyes (MeshBasic EL colour ×2.5).
func _golem(col: String) -> void:
	var mat := tx(std(hexc(0x8d877d), 0.95), "stone")
	mats.append(mat)
	extra.golem_mat = mat
	add(box(0.38, 0.82, 0.4), mat, Vector3(-0.3, 0.41, 0))
	add(box(0.38, 0.82, 0.4), mat, Vector3(0.3, 0.41, 0))
	add(box(1.15, 1.25, 0.78), mat, Vector3(0, 1.45, 0))
	add(box(0.64, 0.55, 0.62), mat, Vector3(0, 2.38, 0))
	# arm geometry is BoxGeometry(.34,1.05,.34).translate(0,-.45,0); the mesh itself is the pivot
	for s in [-1, 1]:
		var A := node("ArmL" if s < 0 else "ArmR", Vector3(s * 0.78, 1.95, 0), root)
		add(box(0.34, 1.05, 0.34), mat, Vector3(0, -0.45, 0), A)
		extra["aL" if s < 0 else "aR"] = A
	var cm := basic_lin(Color(col).srgb_to_linear() * 2.5)
	var core := add(octa(0.22), cm, Vector3(0, 1.5, 0.42))
	core.name = "Core"
	extra.core = core
	for ex in [-0.15, 0.15]:
		add(box(0.12, 0.06, 0.04), cm, Vector3(ex, 2.42, 0.32))


## wolf(p,fur,dark,eyeC) helper of mobMesh (procedural lobo / alfa); returns the tail.
func _wolf(p: Node3D, fur: Material, dark: Material, eye_c: Color) -> MeshInstance3D:
	var eye := basic_lin(eye_c)
	cap(0.26, 0.62, fur, Vector3(0, 0.8, -0.05), PI / 2, p)
	sph(0.33, fur, Vector3(0, 0.86, 0.36), Vector3(1, 1, 1.1), p)
	sph(0.22, fur, Vector3(0, 1.02, 0.74), Vector3(1, 0.95, 1.15), p)
	cap(0.09, 0.16, dark, Vector3(0, 0.95, 1.0), PI / 2, p)
	for s in [-1, 1]:
		add(cone(0.07, 0.2, 6), dark, Vector3(s * 0.11, 1.24, 0.7), p)
		add(sphere(0.03, 6, 5), eye, Vector3(s * 0.09, 1.06, 0.93), p)
	var tail := cap(0.07, 0.45, dark, Vector3(0, 0.9, -0.72), 2.2, p)
	tail.name = "Tail"
	for sx in [-0.17, 0.17]:
		for sz in [-0.4, 0.38]:
			leg(sx, 0.56, sz, 0.12, 0.56, dark, p)
	return tail


func _alfa() -> void:
	var b := node("Body", Vector3.ZERO, root)
	b.scale = Vector3.ONE * 2.6
	extra.body = b
	extra.tail = _wolf(b, M(0xdde6ee), M(0x6a7c90), Color(1, 2.6, 3.6))
	var ice := std(hexc(0x9ef0ff), 0.1)
	ice.emission_enabled = true
	ice.emission = hexc(0x35b8e0)
	ice.emission_energy_multiplier = 1.2
	for i in 5:
		add(cone(0.07, 0.34, 5), ice, Vector3(0, 1.1 - i * 0.03, 0.32 - i * 0.17), b, Vector3(-0.5, 0, 0))
	glow_sprite(hexc(0x8ee8ff), 0.35, 2.2, Vector3(0, 1, 0.9), b)


func _titan() -> void:
	var b := node("Body", Vector3.ZERO, root)
	b.scale = Vector3.ONE * 3.1
	extra.body = b
	var rock := tx(M(0x5a4a46), "stone")
	var lava := basic_lin(Color(4.0, 1.6, 0.4))
	leg(-0.3, 0.82, 0, 0.38, 0.82, rock, b)
	leg(0.3, 0.82, 0, 0.38, 0.82, rock, b)
	add(box(1.15, 1.25, 0.78), rock, Vector3(0, 1.45, 0), b)
	add(box(0.64, 0.55, 0.62), rock, Vector3(0, 2.38, 0), b)
	for x in [-0.8, 0.8]:
		var A := node("ArmL" if x < 0 else "ArmR", Vector3(x, 1.95, 0), b)
		add(box(0.36, 1.1, 0.36), rock, Vector3(0, -0.5, 0), A)
		add(box(0.48, 0.42, 0.48), rock, Vector3(0, -1.08, 0), A)
		extra["aL" if x < 0 else "aR"] = A
	var core := add(octa(0.28), lava, Vector3(0, 1.5, 0.42), b)
	core.name = "Core"
	extra.core = core
	for ex in [-0.15, 0.15]:
		add(box(0.12, 0.06, 0.04), lava, Vector3(ex, 2.42, 0.32), b)
	for xy in [[-0.3, 1.2], [0.32, 1.7], [0.1, 1.05], [-0.2, 1.85]]:
		add(box(0.04, 0.35, 0.02), lava, Vector3(xy[0], xy[1], 0.4), b)
	for s in [-1, 1]:
		add(cone(0.14, 0.45, 5), rock, Vector3(s * 0.62, 2.3, 0), b, Vector3(0, 0, -s * 0.4))
	glow_sprite(hexc(0xff6a2b), 0.5, 2.4, Vector3(0, 1.5, 0.55), b)


func _jabali() -> void:
	var hide := M(0x5a3a26)
	var dark := M(0x3a2618)
	var snout := M(0x8a5a48)
	var tusk := M(0xeae2cf)
	var eye := basic_hex(0x110a06)
	sph(0.42, hide, Vector3(0, 0.68, 0), Vector3(0.9, 0.85, 1.4))
	add(box(0.1, 0.14, 0.85), dark, Vector3(0, 1.04, 0))
	sph(0.27, hide, Vector3(0, 0.66, 0.66), Vector3(1, 0.95, 1.1))
	cap(0.12, 0.08, snout, Vector3(0, 0.58, 0.95))
	for s in [-1, 1]:
		add(cone(0.035, 0.18, 5), tusk, Vector3(s * 0.12, 0.56, 1.04), null, Vector3(-1.1, 0, 0))
		add(sphere(0.03, 6, 5), eye, Vector3(s * 0.13, 0.74, 0.86))
	for sx in [-0.22, 0.22]:
		for sz in [-0.35, 0.35]:
			leg(sx, 0.38, sz, 0.15, 0.38, dark)


func _ciervo() -> void:
	var fur := M(0x9a6a3e)
	var pale := M(0xe8d8c0)
	var dark := M(0x3a2818)
	var eye := basic_hex(0x080604)
	var ant := M(0xd8c8a0)
	cap(0.26, 0.75, fur, Vector3(0, 1.15, 0))
	sph(0.2, pale, Vector3(0, 1.1, -0.55))
	var nk := cap(0.12, 0.4, fur, Vector3(0, 1.45, 0.48), -0.5)
	nk.rotation.x = 0.6
	var hd := sph(0.17, fur, Vector3(0, 1.75, 0.62), Vector3(0.9, 0.9, 1.4))
	hd.name = "Head"
	sph(0.07, dark, Vector3(0, 1.72, 0.84))
	for s in [-1, 1]:
		add(sphere(0.03, 6, 5), eye, Vector3(s * 0.1, 1.8, 0.72))
		add(cone(0.05, 0.18, 5), fur, Vector3(s * 0.12, 1.9, 0.56), null, Vector3(0, 0, -s * 0.9))
		add(cyl(0.02, 0.03, 0.55, 5), ant, Vector3(s * 0.15, 2.1, 0.55), null, Vector3(0, 0, -s * 0.45))
		for k in [0, 1]:
			add(cyl(0.015, 0.02, 0.22, 4), ant, Vector3(s * (0.22 + k * 0.06), 2.15 + k * 0.14, 0.55 + (0.05 if k else -0.05)),
				null, Vector3(0.6 if k else -0.6, 0, -s * 0.2))
	for sx in [-0.16, 0.16]:
		for sz in [-0.4, 0.4]:
			leg(sx, 0.95, sz, 0.1, 0.95, dark)


func _oso() -> void:
	var fur := M(0x5a3a24)
	var dark := M(0x2e1e12)
	var snout := M(0x8a6a4a)
	var eye := basic_hex(0x050302)
	sph(0.62, fur, Vector3(0, 1.15, -0.1), Vector3(1, 0.9, 1.45))
	sph(0.5, fur, Vector3(0, 1.25, 0.55), Vector3(1.05, 1, 1))
	var hd := sph(0.34, fur, Vector3(0, 1.38, 1.05))
	hd.name = "Head"
	cap(0.14, 0.1, snout, Vector3(0, 1.28, 1.36))
	sph(0.06, dark, Vector3(0, 1.32, 1.48))
	for s in [-1, 1]:
		sph(0.1, fur, Vector3(s * 0.22, 1.68, 1.0))
		add(sphere(0.035, 6, 5), eye, Vector3(s * 0.13, 1.45, 1.3))
	for sx in [-0.32, 0.32]:
		for sz in [-0.55, 0.6]:
			leg(sx, 0.72, sz, 0.26, 0.72, dark)


func _arana() -> void:
	var ch := M(0x3a2456)
	var ab := M(0x7a2a9a)
	var mk := basic_lin(Color(3.0, 0.5, 0.9))
	tx(ch, "scale", Vector2(2, 1))
	tx(ab, "scale", Vector2(3, 2))
	sph(0.5, ab, Vector3(0, 0.75, -0.55), Vector3(1, 0.85, 1.2))
	sph(0.3, ch, Vector3(0, 0.6, 0.2), Vector3(1, 0.8, 1.1))
	add(sphere(0.12, 8, 6), mk, Vector3(0, 1.1, -0.6), null, Vector3.ZERO, Vector3(1, 0.4, 1.4))
	for s in [-1, 1]:
		for k in [0, 1]:
			if k == 0: # par grande de ojos brillantes con su brillo blanco
				anime_eye(0.06, mk, Vector3(s * 0.08, 0.72, 0.49), null, s)
			else:
				add(sphere(0.04, 6, 5), mk, Vector3(s * 0.15, 0.78, 0.44))
	for i in 8:
		var s := -1 if i < 4 else 1
		var k := i % 4
		var L := node("Leg%d" % legs.size(), Vector3(s * 0.25, 0.65, 0.32 - k * 0.2), root, Vector3(0, s * (-0.5 + k * 0.35), 0))
		add(cyl(0.035, 0.045, 0.75, 5), ch, Vector3(s * 0.3, 0.2, 0), L, Vector3(0, 0, s * -1.0))
		add(cyl(0.025, 0.035, 0.9, 5), ch, Vector3(s * 0.78, -0.2, 0), L, Vector3(0, 0, s * 0.45))
		legs.append(L)


func _escorpion() -> void:
	var sh := M(0xe0a030)
	var dk := M(0x8a4a1a)
	var st := std(hexc(0x2a1a0a), 0.85)
	st.roughness = 1.0 # MeshStandardMaterial default roughness
	st.emission_enabled = true
	st.emission = hexc(0x6a2000)
	st.emission_energy_multiplier = 1.0
	mats.append(st)
	sph(0.45, sh, Vector3(0, 0.5, 0), Vector3(1, 0.5, 1.4))
	sph(0.25, sh, Vector3(0, 0.5, 0.6), Vector3(1.1, 0.55, 0.9))
	var sey := basic_lin(Color(2.8, 0.9, 0.2))
	for s in [-1, 1]: # ojos anime sobre el caparazón
		anime_eye(0.045, sey, Vector3(s * 0.09, 0.62, 0.78), null, s, 0.8, true)
	tx(sh, "scale", Vector2(2, 1))
	tx(dk, "scale", Vector2(2, 1))
	tx(st, "horn")
	var tail := node("Tail", Vector3(0, 0.55, -0.55), root)
	var p: Node3D = tail
	for i in 5:
		var sg := node("TailSeg%d" % i, Vector3(0, 0.26 if i else 0.0, -0.02 if i else 0.0), p, Vector3(-0.55 if i else -0.9, 0, 0))
		sph(0.14 - i * 0.012, dk if i % 2 else sh, Vector3(0, 0.13, 0), Vector3(1, 1.1, 1), sg)
		p = sg
	add(cone(0.07, 0.3, 6), st, Vector3(0, 0.32, 0.1), p, Vector3(1.2, 0, 0))
	extra.tail = tail
	for s in [-1, 1]:
		var A := node("PincerL" if s < 0 else "PincerR", Vector3(s * 0.28, 0.5, 0.75), root, Vector3(0, s * 0.35, 0))
		cap(0.07, 0.35, sh, Vector3(0, 0, 0.2), PI / 2, A)
		var cl := node("Claw", Vector3(0, 0, 0.5), A)
		sph(0.15, sh, Vector3(0, 0, 0.1), Vector3(0.9, 0.6, 1.3), cl)
		add(cone(0.05, 0.3, 5), dk, Vector3(s * 0.08, 0, 0.33), cl, Vector3(PI / 2, 0, 0))
		extra["pL" if s < 0 else "pR"] = A
	for i in 6:
		var s := -1 if i < 3 else 1
		var k := i % 3
		var L := node("Leg%d" % legs.size(), Vector3(s * 0.3, 0.45, 0.25 - k * 0.28), root)
		add(cyl(0.025, 0.035, 0.7, 5), dk, Vector3(s * 0.25, -0.15, 0), L, Vector3(0, 0, s * -0.9))
		legs.append(L)


## Goblins by role (gue, exp, arq, cha, esc, rey); vet = gue lvl>=15 or rey, ase = exp lvl>=15.
func _goblin(role: String, L: int) -> void:
	var vet := (role == "gue" and L >= 15) or role == "rey"
	var ase := role == "exp" and L >= 15
	# paleta anime: piel verde lima con contraste, cuero cálido, trapos de color vivo por rol
	var skin := M(0x6a9a34 if role == "rey" else (0x7a9a50 if role == "cha" else 0x82b440))
	var dsk := M(0x5a8030)
	var lea := M(0x6a4228)
	var rag := M(0x6a3aa8 if role == "cha" else (0x2a2440 if ase else 0xc0382a))
	var met := M(0x8a94a4)
	var bone := M(0xf0e4c4)
	var wood := M(0x8a5a32)
	tx(skin, "skin")
	tx(dsk, "skin")
	tx(lea, "leather")
	tx(rag, "cloth")
	tx(met, "metal")
	tx(bone, "horn")
	tx(wood, "wood")
	var eye := basic_lin(Color(1.2, 2.6, 0.6) if role == "cha" else Color(2.6, 2, 0.4))
	for s in [-1, 1]:
		var Lg := leg(s * 0.13, 0.62, 0, 0.1, 0.62, dsk)
		add(box(0.15, 0.18, 0.24), lea, Vector3(0, -0.6, 0.04), Lg)
	add(box(0.42, 0.2, 0.27), lea, Vector3(0, 0.66, 0))
	add(box(0.24, 0.34, 0.03), rag, Vector3(0, 0.46, 0.15))
	add(box(0.2, 0.3, 0.03), rag, Vector3(0, 0.48, -0.15))
	sph(0.065, bone, Vector3(0, 0.68, 0.155), Vector3(1, 1, 0.8))
	var T := node("Torso", Vector3(0, 0.74, 0), root, Vector3(0.25, 0, 0))
	extra.torso = T
	add(preload("res://assets/goblin/jerkin_body.obj"), skin, Vector3.ZERO, T)
	add(box(0.07, 0.62, 0.34), lea, Vector3(0, 0.3, 0), T, Vector3(0, 0, 0.65))
	add(box(0.5, 0.1, 0.36), lea, Vector3(0, 0.08, 0), T)
	for s in [-1, 1]:
		sph(0.13, met if (role == "esc" or vet) else lea, Vector3(s * 0.27, 0.52, 0), Vector3(1.1, 0.75, 1), T)
		if vet or role == "esc":
			for k in (3 if vet else 2):
				add(cone(0.04, 0.22, 5), bone, Vector3(s * (0.3 + k * 0.04), 0.62, -0.06 + k * 0.06), T, Vector3(0, 0, -s * 0.5))
	if role == "arq":
		cap(0.08, 0.5, lea, Vector3(0.12, 0.4, -0.2), 0.2, T)
		for k in 4:
			add(cyl(0.01, 0.01, 0.5, 4), wood, Vector3(0.08 + k * 0.03, 0.78, -0.24), T, Vector3(0, 0, 0.15))
	if role == "cha":
		add(cone(0.42, 0.9, 8, true), rag, Vector3(0, 0.15, 0), T)
		rag.cull_mode = BaseMaterial3D.CULL_DISABLED
		for k in 4:
			sph(0.04, bone, Vector3(-0.18 + k * 0.12, 0.5, 0.2), Vector3.ONE, T)
	var Hd := node("Head", Vector3(0, 0.68, 0.06), T)
	Hd.scale = Vector3.ONE * 1.15 # cabeza algo mayor (proporción anime)
	extra.head = Hd
	add(preload("res://assets/goblin/cranium.obj"), skin, Vector3.ZERO, Hd)
	add(preload("res://assets/goblin/muzzle.obj"), skin, Vector3.ZERO, Hd)
	add(preload("res://assets/goblin/hooked_nose.obj"), skin, Vector3.ZERO, Hd)
	for s in [-1, 1]:
		add(preload("res://assets/goblin/leaf_ear.obj"), skin, Vector3(0, 0.035, 0), Hd, Vector3.ZERO, Vector3(s, 1, 1))
		anime_eye(0.05, eye, Vector3(s * 0.078, 0.035, 0.175), Hd, s, 0.75)
		add(box(0.1, 0.025, 0.04), dsk, Vector3(s * 0.08, 0.08, 0.17), Hd, Vector3(0, 0, s * 0.35))
		add(cone(0.018, 0.07, 4), bone, Vector3(s * 0.09, -0.083, 0.202), Hd)
	if role == "gue" or role == "rey":
		for k in 5:
			add(cone(0.045, 0.2, 4), lea, Vector3(0, 0.17 + sin(k) * 0.01, 0.1 - k * 0.07), Hd, Vector3(-0.4, 0, 0))
	if role == "cha":
		add(cone(0.27, 0.42, 8), rag, Vector3(0, 0.16, -0.04), Hd, Vector3(-0.25, 0, 0))
		sph(0.09, bone, Vector3(0, 0.12, 0.16), Vector3(1, 0.9, 0.8), Hd)
		for s in [-1, 1]:
			add(cone(0.04, 0.3, 5), bone, Vector3(s * 0.16, 0.3, 0), Hd, Vector3(0, 0, -s * 0.5))
	if role == "esc" or (vet and role != "rey"):
		sph(0.21, met, Vector3(0, 0.07, -0.01), Vector3(1.02, 0.75, 1.08), Hd)
	if ase:
		add(box(0.3, 0.08, 0.05), rag, Vector3(0, -0.06, 0.17), Hd)
	if role == "rey":
		var gold := M(0xe0b030)
		gold.metallic = 0.8
		gold.roughness = 0.3
		add(cyl(0.2, 0.21, 0.1, 10, true), gold, Vector3(0, 0.17, 0), Hd)
		gold.cull_mode = BaseMaterial3D.CULL_DISABLED
		for k in 6:
			var a := k / 6.0 * 6.283
			add(cone(0.04, 0.16, 4), gold, Vector3(sin(a) * 0.19, 0.28, cos(a) * 0.19), Hd)
		var cm := M(0x6a1010)
		cm.cull_mode = BaseMaterial3D.CULL_DISABLED
		add(plane(0.8, 1.1, 1, 3), cm, Vector3(0, -0.05, -0.26), T, Vector3(0.15, 0, 0))
	var hands := []
	for s in [-1, 1]:
		var A := node("ArmL" if s < 0 else "ArmR", Vector3(s * 0.32, 0.5, 0), T)
		add(capsule(0.065, 0.34, 3, 6), skin, Vector3(0, -0.24, 0), A)
		add(cyl(0.08, 0.075, 0.14, 6), lea, Vector3(0, -0.36, 0), A)
		sph(0.07, skin, Vector3(0, -0.5, 0.01), Vector3.ONE, A)
		hands.append(node("HandL" if s < 0 else "HandR", Vector3(0, -0.5, 0.02), A))
		extra["aL" if s < 0 else "aR"] = A
	var hL: Node3D = hands[0]
	var hR: Node3D = hands[1]
	var W := node("Weapon", Vector3.ZERO, hR, Vector3(PI / 2, 0, 0))
	if role == "gue":
		if vet:
			_gob_blade(W, lea, met, 0.62, 0.11)
		else:
			_gob_blade(W, lea, met, 0.5, 0.07)
	elif role == "exp":
		_gob_blade(W, lea, met, 0.3, 0.05)
		var W2 := node("Weapon2", Vector3.ZERO, hL, Vector3(PI / 2, 0, 0))
		add(box(0.04, 0.3, 0.016), met, Vector3(0, 0.22, 0), W2)
		add(box(0.05, 0.12, 0.05), lea, Vector3.ZERO, W2)
	elif role == "esc":
		add(cyl(0.03, 0.03, 0.5, 5), wood, Vector3(0, 0.18, 0), W)
		add(box(0.22, 0.18, 0.03), met, Vector3(0.07, 0.4, 0), W)
		var shn := node("Shield", Vector3(0, 0.02, 0.12), hL)
		add(cyl(0.32, 0.32, 0.05, 14), wood, Vector3.ZERO, shn, Vector3(PI / 2, 0, 0))
		add(torus(0.32, 0.025, 5, 16), met, Vector3(0, 0, 0.02), shn)
		add(sphere(0.07, 8, 6), met, Vector3(0, 0, 0.05), shn)
		sph(0.06, bone, Vector3(0, 0.15, 0.05), Vector3(1, 1, 0.6), shn)
	elif role == "arq":
		var bw := node("Bow", Vector3(0, 0, 0.04), hL, Vector3(0, PI / 2, 0))
		var arc := add(torus(0.48, 0.02, 4, 18, PI * 1.15), wood, Vector3(-0.2, 0, 0), bw, Vector3(0, 0, PI / 2 - PI * 1.15 / 2))
		arc.name = "BowArc"
		add(cyl(0.004, 0.004, 0.9, 3), M(0xd8d0c0), Vector3(0.18, 0, 0), bw)
		extra.bow = bw
	elif role == "cha":
		add(cyl(0.03, 0.035, 1.5, 6), wood, Vector3(0, 0.35, 0), W)
		sph(0.1, bone, Vector3(0, 1.12, 0.02), Vector3(1, 0.9, 1.1), W)
		for s in [-1, 1]:
			add(cone(0.03, 0.24, 5), bone, Vector3(s * 0.1, 1.18, 0), W, Vector3(0, 0, -s * 0.6))
		glow_sprite(hexc(0x9aff4a), 0.8, 0.5, Vector3(0, 1.3, 0), W)
	elif role == "rey":
		add(cyl(0.04, 0.04, 0.6, 6), wood, Vector3(0, 0.1, 0), W)
		add(box(0.32, 0.75, 0.04), met, Vector3(0.08, 0.75, 0), W)
		add(box(0.06, 0.75, 0.05), M(0x8a2a1a), Vector3(0.22, 0.75, 0), W)
	if ase:
		extra.ghost = true
		for m in mats:
			(m as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


## Orco / Orco jefe (not in the reference). Fallback only: creature_visual.gd uses the user's glTF models
## (assets/orc/) and builds this only when they cannot be loaded. A ~1.7 m (jefe ~1.9 m) hunched
## humanoid in leather and iron, two leg pivots, arm pivots aL/aR (ArmL/ArmR), Torso, Head and a
## notched sword on HandR (Weapon/Sword); the jefe adds pauldrons, a helmet crest and a tower shield.
func _orco(jefe: bool) -> void:
	var k := 1.12 if jefe else 1.0
	var skin := M(0x55603e if jefe else 0x6b7458)
	var dsk := M(0x3e472c)
	var lea := M(0x3a2418)
	var cloth := M(0x4a1c1a if jefe else 0x2a2226)
	var iron := M(0x3c4248)
	iron.metallic = 0.6
	iron.roughness = 0.5
	var steel := M(0x8c9694)
	steel.metallic = 0.8
	steel.roughness = 0.35
	var tusk := M(0xd8c8a0)
	var eye := basic_lin(Color(2.6, 1.4, 0.3))
	for s in [-1, 1]:
		var Lg := leg(s * 0.14 * k, 0.8 * k, 0, 0.16 * k, 0.8 * k, dsk)
		add(box(0.18 * k, 0.14 * k, 0.3 * k), lea, Vector3(0, -0.78 * k, 0.05 * k), Lg)
	add(box(0.5 * k, 0.24 * k, 0.32 * k), lea, Vector3(0, 0.86 * k, 0))
	add(box(0.3 * k, 0.4 * k, 0.03), cloth, Vector3(0, 0.62 * k, 0.17 * k))
	var T := node("Torso", Vector3(0, 0.95 * k, 0), root, Vector3(0.3, 0, 0))
	extra.torso = T
	sph(0.3 * k, skin, Vector3(0, 0.32 * k, 0), Vector3(1.25, 1.25, 0.9), T)
	add(box(0.62 * k, 0.36 * k, 0.42 * k), iron if jefe else lea, Vector3(0, 0.3 * k, 0), T)
	add(box(0.08 * k, 0.7 * k, 0.44 * k), lea, Vector3(0, 0.32 * k, 0), T, Vector3(0, 0, 0.7))
	for s in [-1, 1]:
		sph(0.15 * k, iron if jefe else lea, Vector3(s * 0.36 * k, 0.56 * k, 0), Vector3(1.2, 0.8, 1.1), T)
		if jefe:
			for j in 3:
				add(cone(0.04, 0.2, 5), steel, Vector3(s * (0.36 + j * 0.05) * k, 0.68 * k, -0.06 + j * 0.06), T, Vector3(0, 0, -s * 0.5))
	var Hd := node("Head", Vector3(0, 0.74 * k, 0.12 * k), T, Vector3(-0.3, 0, 0))
	extra.head = Hd
	sph(0.2 * k, skin, Vector3.ZERO, Vector3(1.05, 0.95, 1.05), Hd)
	sph(0.15 * k, skin, Vector3(0, -0.1 * k, 0.07 * k), Vector3(1.15, 0.75, 1), Hd)
	add(box(0.3 * k, 0.05 * k, 0.08 * k), dsk, Vector3(0, 0.07 * k, 0.16 * k), Hd)
	for s in [-1, 1]:
		add(cone(0.06, 0.24, 5), skin, Vector3(s * 0.21 * k, 0.04 * k, -0.02), Hd, Vector3(-0.2, 0, -s * (PI / 2 - 0.5)))
		add(sphere(0.03, 6, 5), eye, Vector3(s * 0.075 * k, 0.03 * k, 0.18 * k), Hd)
		add(cone(0.025, 0.1, 4), tusk, Vector3(s * 0.07 * k, -0.1 * k, 0.2 * k), Hd)
	if jefe:
		sph(0.22 * k, iron, Vector3(0, 0.06 * k, -0.01), Vector3(1.02, 0.7, 1.08), Hd)
		for j in 5:
			add(cone(0.035, 0.18, 4), cloth, Vector3(0, 0.2 * k, 0.12 - j * 0.07), Hd, Vector3(-0.4, 0, 0))
	var hands := []
	for s in [-1, 1]:
		var A := node("ArmL" if s < 0 else "ArmR", Vector3(s * 0.42 * k, 0.52 * k, 0), T)
		add(capsule(0.08 * k, 0.4 * k, 3, 6), skin, Vector3(0, -0.28 * k, 0), A)
		add(cyl(0.1 * k, 0.09 * k, 0.16 * k, 6), iron if jefe else lea, Vector3(0, -0.42 * k, 0), A)
		sph(0.08 * k, skin, Vector3(0, -0.58 * k, 0.01), Vector3.ONE, A)
		hands.append(node("HandL" if s < 0 else "HandR", Vector3(0, -0.58 * k, 0.03), A))
		extra["aL" if s < 0 else "aR"] = A
	var W := node("Weapon", Vector3.ZERO, hands[1], Vector3(PI / 2, 0, 0))
	var sw := node("Sword", Vector3.ZERO, W)
	extra.sword = sw
	if not _oath_w(sw, "Falchion", 0.85 if jefe else 0.7): # Oathless model (oath_weapons.gd); old blade = fallback
		_orco_sword(sw, jefe, lea, iron, steel)
	if jefe:
		var shn := node("Shield", Vector3(0, 0.0, 0.14), hands[0])
		add(box(0.55, 0.85, 0.05), iron, Vector3.ZERO, shn)
		add(box(0.08, 0.85, 0.06), cloth, Vector3(0, 0, 0.01), shn)


func _orco_sword(sw: Node3D, jefe: bool, lea: Material, iron: Material, steel: Material) -> void:
	add(cyl(0.035, 0.035, 0.22, 6), lea, Vector3.ZERO, sw)
	add(box(0.24, 0.05, 0.06), iron, Vector3(0, 0.13, 0), sw)
	var ln := 0.85 if jefe else 0.7
	add(box(0.12 if jefe else 0.09, ln, 0.02), steel, Vector3(0, 0.15 + ln / 2, 0), sw)
	add(box(0.04, ln * 0.5, 0.022), iron, Vector3(0.05, 0.15 + ln * 0.35, 0), sw) # notched back edge


## blade(len,w,m=met) of the goblin builder
func _gob_blade(W: Node3D, lea: Material, met: Material, ln: float, w: float) -> void:
	if _oath_w(W, "Dagger" if ln < 0.4 else "Falchion", 0.28 if ln < 0.4 else ln): # Oathless model (oath_weapons.gd)
		return
	add(box(0.05, 0.16, 0.05), lea, Vector3.ZERO, W)
	add(box(0.16, 0.035, 0.05), met, Vector3(0, 0.09, 0), W)
	add(box(w, ln, 0.018), met, Vector3(0, 0.1 + ln / 2, 0), W)
	add(cone(w * 0.7, 0.12, 4), met, Vector3(0, 0.1 + ln + 0.05, 0), W, Vector3.ZERO, Vector3(1, 1, 0.3))


func _wyvern() -> void:
	var b := node("Body", Vector3.ZERO, root)
	b.scale = Vector3.ONE * 2.2
	extra.body = b
	var sc := M(0x3a5a7a)
	var bel := M(0x9ab8c8)
	var mem := std(hexc(0x4a7aa0), 0.6)
	mem.cull_mode = BaseMaterial3D.CULL_DISABLED
	mem.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mem.albedo_color.a = 0.92
	var eye := basic_lin(Color(3, 2.6, 0.6))
	var zap := basic_lin(Color(2.2, 2, 0.6))
	mats.append(mem)
	sph(0.5, sc, Vector3(0, 1.1, 0), Vector3(0.85, 0.8, 1.5), b)
	sph(0.36, bel, Vector3(0, 0.95, 0.15), Vector3(0.9, 0.7, 1.3), b)
	cap(0.17, 0.6, sc, Vector3(0, 1.5, 0.85), -0.7, b)
	sph(0.26, sc, Vector3(0, 1.85, 1.25), Vector3(0.85, 0.75, 1.4), b)
	cap(0.12, 0.25, sc, Vector3(0, 1.78, 1.55), PI / 2, b)
	for s in [-1, 1]:
		add(sphere(0.05, 6, 5), eye, Vector3(s * 0.15, 1.92, 1.42), b)
		add(cone(0.05, 0.4, 6), bel, Vector3(s * 0.13, 2.05, 1.0), b, Vector3(-1.1, 0, 0))
	for i in 5:
		add(cone(0.08, 0.25, 4), zap, Vector3(0, 1.45 - i * 0.06, 0.55 - i * 0.35), b, Vector3(-0.3, 0, 0))
	var tl := cap(0.15, 1.4, sc, Vector3(0, 1.0, -1.35), 1.75, b)
	tl.name = "Tail"
	add(cone(0.2, 0.4, 4), zap, Vector3(0, 0.85, -2.15), b, Vector3(-1.6, 0, 0))
	for s in [-1, 1]:
		var W := node("WingL" if s < 0 else "WingR", Vector3(s * 0.35, 1.35, 0.25), b)
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(s * 2.6, 0.5), Vector2(s * 3.2, -0.2), Vector2(s * 2.2, -0.9),
			Vector2(s * 1.4, -0.6), Vector2(s * 0.8, -1.1), Vector2(0, -0.7)])
		var area := 0.0
		for i in pts.size():
			area += pts[i].x * pts[(i + 1) % pts.size()].y - pts[(i + 1) % pts.size()].x * pts[i].y
		if area < 0:
			pts.reverse()
		# mg.rotateX(-PI/2)
		add(shape_mesh("wing%d" % s, pts, Basis(Vector3.RIGHT, -PI / 2)), mem, Vector3.ZERO, W)
		add(capsule(0.05, 2.4, 4, 10), sc, Vector3(s * 1.4, 0.02, -0.2), W, Vector3(0, s * 0.18, PI / 2))
		extra["wL" if s < 0 else "wR"] = W
	for s in [-1, 1]:
		leg(s * 0.28, 0.75, -0.1, 0.14, 0.7, sc, b)
	glow_sprite(hexc(0x9ad8ff), 0.35, 3, Vector3(0, 1.2, 0), b)


## Caballero espectral (not in the reference; user request): the hooded spectral knight of the user's
## Oathless prototype (roadmap repo, scripts/presentation/wraith_look.gd): an empty deep hood with two
## cold blue eyes, a tattered near-black robe that hides the feet, a cloak of rags, spiked blackened iron
## pauldrons, clawed gauntlets and a long dark sword. Colours are WraithLook's (ROBE, RAG, IRON, RIM, EYES);
## the faint cold rim light becomes a weak blue emission on cloth and iron.
func _caballero_espectral() -> void:
	var k := 1.18
	var robe := std(Color(0.03, 0.03, 0.036), 0.95)
	robe.emission_enabled = true
	robe.emission = Color(0.32, 0.46, 0.72)
	robe.emission_energy_multiplier = 0.05
	robe.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rag := tx(std(Color(0.055, 0.052, 0.06), 0.95), "cloth")
	rag.cull_mode = BaseMaterial3D.CULL_DISABLED
	var iron := tx(std(Color(0.07, 0.07, 0.078), 0.42, 0.75), "metal")
	iron.emission_enabled = true
	iron.emission = Color(0.32, 0.46, 0.72)
	iron.emission_energy_multiplier = 0.12
	var blade := std(Color(0.16, 0.18, 0.22), 0.3, 0.9)
	blade.emission_enabled = true
	blade.emission = Color(0.4, 0.6, 1.0)
	blade.emission_energy_multiplier = 0.35
	var voidm := basic_lin(Color(0.0, 0.0, 0.0))
	var eye := basic_lin(Color(0.62 * 2.6, 0.86 * 2.6, 1.0 * 2.6))
	mats.append_array([robe, rag, iron])
	# legs under the robe (animLegs swings them; only the hem shows it)
	for s in [-1, 1]:
		var Lg := leg(s * 0.13 * k, 0.86 * k, 0, 0.14 * k, 0.86 * k, robe)
		add(cone(0.16 * k, 0.5 * k, 7, true), rag, Vector3(0, -0.55 * k, 0), Lg)
	# skirt of the robe and its ragged hem
	var sk := add(cyl(0.26 * k, 0.5 * k, 0.95 * k, 9, true), robe, Vector3(0, 0.5 * k, 0))
	sk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for i in 9:
		var a := TAU * i / 9.0
		var ln := (0.22 + 0.12 * ((i * 7) % 3)) * k
		add(box(0.16 * k, ln, 0.015), rag, Vector3(sin(a) * 0.48 * k, 0.05 * k - ln * 0.3, cos(a) * 0.48 * k), null, Vector3(0, a, 0))
	var T := node("Torso", Vector3(0, 0.98 * k, 0), root, Vector3(0.12, 0, 0))
	extra.torso = T
	add(cyl(0.3 * k, 0.24 * k, 0.6 * k, 8), robe, Vector3(0, 0.3 * k, 0), T)
	# mantle over the shoulders + spiked pauldrons
	add(cone(0.5 * k, 0.32 * k, 9, true), rag, Vector3(0, 0.6 * k, 0), T)
	for s in [-1, 1]:
		sph(0.14 * k, iron, Vector3(s * 0.34 * k, 0.56 * k, 0), Vector3(1.2, 0.75, 1.1), T)
		for j in 3:
			add(cone(0.035, 0.2, 4), iron, Vector3(s * (0.3 + j * 0.06) * k, 0.68 * k, -0.04 + j * 0.04), T, Vector3(0, 0, -s * 0.45))
	# cloak of rags down the back
	for c in [[-0.13, 0.17, 1.28], [0.0, 0.18, 1.36], [0.13, 0.17, 1.3]]:
		var st := add(box(c[1] * k, c[2] * k, 0.02), rag, Vector3(c[0] * k, 0.62 * k - c[2] * k * 0.5, -0.27 * k), T, Vector3(-0.12, 0, 0))
		st.name = "Cloak"
	# hood: deep cowl, black void inside, two cold eyes
	var Hd := node("Head", Vector3(0, 0.82 * k, 0.04 * k), T, Vector3(-0.12, 0, 0))
	extra.head = Hd
	sph(0.2 * k, robe, Vector3(0, 0.02 * k, -0.03 * k), Vector3(1.0, 1.15, 1.2), Hd)
	add(cone(0.2 * k, 0.16 * k, 8, true), rag, Vector3(0, 0.03 * k, 0.15 * k), Hd, Vector3(-PI / 2, 0, 0))
	sph(0.15 * k, voidm, Vector3(0, -0.01 * k, 0.07 * k), Vector3(0.9, 1.0, 0.8), Hd)
	for s in [-1, 1]:
		var e := add(sphere(0.026, 6, 5), eye, Vector3(s * 0.055 * k, 0.0, 0.17 * k), Hd)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow_sprite(Color(0.62, 0.86, 1.0), 0.35, 0.5, Vector3(0, 0.0, 0.2 * k), Hd, "EyeGlow")
	# arms: wide ragged sleeves, clawed gauntlets
	var hands := []
	for s in [-1, 1]:
		var A := node("ArmL" if s < 0 else "ArmR", Vector3(s * 0.38 * k, 0.5 * k, 0), T)
		add(cyl(0.08 * k, 0.15 * k, 0.5 * k, 7, true), robe, Vector3(0, -0.25 * k, 0), A)
		add(box(0.16 * k, 0.18 * k, 0.015), rag, Vector3(0, -0.52 * k, -0.06 * k), A)
		add(box(0.1 * k, 0.12 * k, 0.1 * k), iron, Vector3(0, -0.56 * k, 0.01), A)
		for j in 3:
			add(cone(0.015, 0.08, 4), iron, Vector3((j - 1) * 0.03 * k, -0.64 * k, 0.04), A, Vector3(PI, 0, 0))
		hands.append(node("HandL" if s < 0 else "HandR", Vector3(0, -0.6 * k, 0.03), A))
		extra["aL" if s < 0 else "aR"] = A
	var W := node("Weapon", Vector3.ZERO, hands[1], Vector3(PI / 2, 0, 0))
	var sw := node("Sword", Vector3.ZERO, W)
	if not _oath_w(sw, "Greatsword", 1.1, Color(0.4, 0.6, 1.0)): # Oathless greatsword, cold glow
		add(cyl(0.03, 0.03, 0.26, 6), iron, Vector3.ZERO, sw)
		add(box(0.3, 0.045, 0.06), iron, Vector3(0, 0.15, 0), sw)
		add(box(0.085, 1.05, 0.018), blade, Vector3(0, 0.17 + 0.525, 0), sw)
		add(cone(0.06, 0.14, 4), blade, Vector3(0, 0.17 + 1.12, 0), sw, Vector3.ZERO, Vector3(1, 1, 0.3))
	extra.sword = sw
	glow_sprite(Color(0.32, 0.46, 0.72), 0.25, 2.4, Vector3(0, 1.1 * k, 0), root)


## Final `else` of mobMesh: the espectro (also any unknown kind).
func _espectro() -> void:
	var cl := std(hexc(0x221433), 0.6)
	cl.emission_enabled = true
	cl.emission = hexc(0x2a0a48)
	cl.emission_energy_multiplier = 0.8
	cl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cl.albedo_color.a = 0.88
	cl.cull_mode = BaseMaterial3D.CULL_DISABLED
	var robe := add(cone(0.6, 1.7, 9, true), cl, Vector3(0, 0.85, 0))
	robe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add(sphere(0.32, 10, 8), cl, Vector3(0, 1.82, 0))
	var eye := basic_lin(Color(2.2, 1.2, 3.4))
	for s in [-1, 1]:
		add(sphere(0.05, 6, 5), eye, Vector3(s * 0.1, 1.84, 0.27))
	for s in [-1, 1]:
		var a := add(cone(0.12, 0.8, 6, true), cl, Vector3(s * 0.48, 1.25, 0.1), null, Vector3(0, 0, s * 0.7))
		a.name = "Leg%d" % legs.size()
		legs.append(a)
	glow_sprite(hexc(0xa070ff), 0.55, 3, Vector3(0, 1.3, 0), root)
	extra.cl = cl


# =====================================================================================================
# civilisations (mundo_razas_wip.html: CIV, RLOOK, civBody 1086-1167)
# =====================================================================================================

const CIV_RACES := ["orco", "elfo", "delfo", "enano"]
const CIV_ROLES := ["gue", "exp", "arq", "cha", "esc", "rey", "mer"]
## CIV[race].oc (staff/crown glow, cha colour) and CIV[race].col (MOB col of every other role)
const CIV_OC := {"orco": "#ff5a1a", "elfo": "#7aff9a", "delfo": "#b060ff", "enano": "#6ac8ff"}
const CIV_COL := {"orco": "#7a9a3a", "elfo": "#d8e8c0", "delfo": "#8a6aa8", "enano": "#c89a6a"}
## RLOOK: colours, leg height, torso length, width, head radius, arm length, torso lean
const RLOOK := {
	"orco": {"skin": 0x6e9a40, "dsk": 0x507a30, "cl": 0x8a2a22, "ar": 0x6a6e78, "lea": 0x6a4228, "hair": 0x2a1a14, "acc": 0xc02a1a, "eye": [2.6, 0.8, 0.3], "leg": 0.86, "tl": 0.64, "w": 1.3, "hd": 0.22, "arm": 0.42, "tb": 0.14},
	"elfo": {"skin": 0xf6dcc0, "dsk": 0xe0b898, "cl": 0x2f9a55, "ar": 0xdfe6d8, "lea": 0x8a6038, "hair": 0xf6d870, "acc": 0xd8b050, "eye": [0.5, 2, 1.3], "leg": 0.92, "tl": 0.6, "w": 0.9, "hd": 0.18, "arm": 0.42, "tb": 0.02},
	"delfo": {"skin": 0x6a5880, "dsk": 0x52446a, "cl": 0x3a2a5a, "ar": 0x4a3a60, "lea": 0x1e1a24, "hair": 0xeae6f4, "acc": 0xa040e0, "eye": [3, 0.35, 0.5], "leg": 0.92, "tl": 0.6, "w": 0.92, "hd": 0.18, "arm": 0.42, "tb": 0.04},
	"enano": {"skin": 0xf2c4a4, "dsk": 0xdca88a, "cl": 0x3a62c8, "ar": 0xa8b0bc, "lea": 0x7a4a26, "hair": 0xc8642a, "acc": 0xf0c040, "eye": [0.25, 0.55, 1.0], "leg": 0.5, "tl": 0.56, "w": 1.35, "hd": 0.21, "arm": 0.34, "tb": 0.06},
}


## [race, role] of a civilisation kind ("elfo_arq" → ["elfo", "arq"]; "enano_mer" → merchant), else [].
static func civ_parse(kind: String) -> Array:
	var i := kind.find("_")
	if i <= 0:
		return []
	var race := kind.substr(0, i)
	var role := kind.substr(i + 1)
	if race in CIV_RACES and role in CIV_ROLES:
		return [race, role]
	return []


## civBody's M(c, mt): MeshStandardMaterial roughness .85 (.4 if metal), flat shading, pushed to mats.
func CM(h: int, mt := 0.0) -> StandardMaterial3D:
	var m := std(hexc(h), 0.4 if mt > 0 else 0.85, mt)
	mats.append(m)
	return m


func _S(r: float, m: Material, pos: Vector3, scl: Vector3, p: Node3D) -> MeshInstance3D:
	return add(sphere(r, 12, 9), m, pos, p, Vector3.ZERO, scl)


func _K(r: float, h: float, m: Material, pos: Vector3, rx: float, rz: float, p: Node3D, n := 6) -> MeshInstance3D:
	return add(cone(r, h, n), m, pos, p, Vector3(rx, 0, rz))


func _Y(r1: float, r2: float, h: float, m: Material, pos: Vector3, p: Node3D, n := 7) -> MeshInstance3D:
	return add(cyl(r1, r2, h, n), m, pos, p)


## Materials shared by the weapon builders (civBody's wood/met/gold/lea/acc/bone for this race).
func _civ_kit(race: String) -> Dictionary:
	var R: Dictionary = RLOOK[race]
	return {
		"lea": tx(CM(R.lea), "leather"), "acc": tx(CM(R.acc, 0.35), "metal"), "cl": tx(CM(R.cl), "cloth"),
		"wood": tx(CM(0xc8b080 if race == "elfo" else 0x5a3e26), "wood"),
		"met": tx(CM(0x4a4058 if race == "delfo" else 0x9a9ca4, 0.75), "metal"),
		"bone": tx(CM(0xe8dcc0), "horn"), "gold": tx(CM(0xe0b030, 0.8), "metal"),
	}


## civBody: humanoid of a race in a role. Pivots: Leg0/Leg1, Torso (extra.torso, leaning R.tb), Head
## (extra.head), ArmL/ArmR (extra.aL/aR) with HandL/HandR, Weapon (rotated x PI/2 on HandR), Shield/Bow on
## HandL. extra.race/role/tb; extra.ghost for the dark-elf assassin (exp).
func _civ(race: String, role: String, L: int) -> void:
	if race == "enano":
		_civ_dwarf(role, L)
		return
	var R: Dictionary = RLOOK[race]
	extra.tb = R.tb
	extra.race = race
	extra.role = role
	var skin := tx(CM(R.skin), "skin")
	var dsk := tx(CM(R.dsk), "skin")
	var ar := tx(CM(R.ar, 0.55), "metal")
	var hair := tx(CM(R.hair), "fur", Vector2(2, 1))
	var k := _civ_kit(race)
	var cl: StandardMaterial3D = k.cl
	var lea: StandardMaterial3D = k.lea
	var acc: StandardMaterial3D = k.acc
	var wood: StandardMaterial3D = k.wood
	var met: StandardMaterial3D = k.met
	var bone: StandardMaterial3D = k.bone
	var gold: StandardMaterial3D = k.gold
	var ec: Array = R.eye
	var eye := basic_lin(Color(ec[0], ec[1], ec[2]))
	var W: float = R.w
	var lh: float = R.leg
	var tl: float = R.tl
	var hd: float = R.hd * 1.12 # cabeza algo mayor (proporción anime)
	var heavy := role == "esc" or role == "rey" or (role == "gue" and L >= 30) or (race == "enano" and role != "mer" and role != "cha")
	for s in [-1, 1]:
		var Lg := node("Leg%d" % legs.size(), Vector3(s * 0.13 * W, lh, 0), root)
		add(capsule(0.075 * W, maxf(0.05, lh - 0.22), 3, 7), ar if heavy else cl, Vector3(0, -lh / 2 + 0.05, 0), Lg)
		add(box(0.16 * W, 0.15, 0.28), lea, Vector3(0, -lh + 0.075, 0.04), Lg)
		legs.append(Lg)
	add(box(0.4 * W, 0.2, 0.27), lea, Vector3(0, lh + 0.02, 0))
	var T := node("Torso", Vector3(0, lh + 0.06, 0), root, Vector3(R.tb, 0, 0))
	extra.torso = T
	_S(0.25, ar if heavy else cl, Vector3(0, tl * 0.5, 0), Vector3(1.1 * W, tl * 1.9, 0.72), T)
	add(box(0.46 * W, 0.08, 0.3), lea, Vector3(0, 0.06, 0), T)
	add(box(0.1, 0.07, 0.04), gold, Vector3(0, 0.06, 0.16), T)
	if role == "cha" or role == "mer" or (role == "rey" and race != "enano"):
		var rm: StandardMaterial3D = acc if role == "rey" else cl
		rm.cull_mode = BaseMaterial3D.CULL_DISABLED
		_K(0.36 * W, tl * 1.45, rm, Vector3(0, tl * 0.3, 0), 0, 0, T, 10).name = "Robe"
	for s in [-1, 1]:
		_S(0.12, ar if heavy else lea, Vector3(s * 0.28 * W, tl - 0.04, 0), Vector3(1.15, 0.75, 1.05), T)
		if heavy and race == "orco":
			for j in 3:
				_K(0.035, 0.2, bone, Vector3(s * (0.3 * W + j * 0.03), tl + 0.07, -0.06 + j * 0.06), 0, -s * 0.5, T)
	if role == "rey" or (race == "delfo" and role != "mer"):
		var ch := tl + lh * 0.75
		var capc := 0x1a1424
		if role == "rey":
			capc = {"elfo": 0x2a7a4a, "delfo": 0x3a1050, "orco": 0x6a1010, "enano": 0x1a3a7a}[race]
		var cm := CM(capc)
		cm.cull_mode = BaseMaterial3D.CULL_DISABLED
		var cp := add(plane(0.7 * W, ch, 1, 3), cm, Vector3(0, tl - ch / 2, -0.2), T, Vector3(0.12, 0, 0))
		cp.name = "Cape"
	if role == "arq":
		_Y(0.07, 0.07, 0.5, lea, Vector3(0.12, tl * 0.75, -0.2), T).rotation.z = 0.25
		for j in 4:
			_Y(0.01, 0.01, 0.5, wood, Vector3(0.07 + j * 0.03, tl * 0.95, -0.22), T, 4).rotation.z = 0.15
	if role == "mer":
		add(box(0.36, 0.4, 0.18), lea, Vector3(0, tl * 0.55, -0.24), T).name = "Pack"
	# cabeza y rasgos de raza
	var Hd := node("Head", Vector3(0, tl + 0.03, 0.02), T)
	extra.head = Hd
	_S(hd, skin, Vector3(0, hd, 0), Vector3(1, 1.08, 1.04), Hd)
	for s in [-1, 1]:
		anime_eye(0.036, eye, Vector3(s * hd * 0.38, hd * 1.08, hd * 0.9), Hd, s)
	if race == "orco":
		_S(hd * 0.78, skin, Vector3(0, hd * 0.52, 0.05), Vector3(1.25, 0.7, 1), Hd)
		add(box(hd * 1.5, 0.05, 0.07), dsk, Vector3(0, hd * 1.3, hd * 0.82), Hd)
		for s in [-1, 1]:
			_K(0.028, 0.14, bone, Vector3(s * hd * 0.42, hd * 0.62, hd * 0.85), 0, 0, Hd)
			_K(0.045, 0.16, skin, Vector3(s * hd * 0.98, hd * 1.1, 0), 0, -s * 1.3, Hd)
		_K(0.06, 0.3, hair, Vector3(0, hd * 2.15, -0.04), -0.3, 0, Hd)
		if role == "esc" or (role == "gue" and L >= 15):
			_S(hd * 1.05, met, Vector3(0, hd * 1.18, -0.01), Vector3(1, 0.72, 1.05), Hd)
	elif race == "elfo" or race == "delfo":
		for s in [-1, 1]:
			_K(0.035, 0.34, skin, Vector3(s * hd * 0.98, hd * 1.12, -0.03), -0.35, -s * 1.2, Hd)
		_S(hd * 1.05, hair, Vector3(0, hd * 1.12, -0.03), Vector3(1, 0.8, 1.05), Hd)
		add(box(hd * 1.7, hd * 2.4, 0.1), hair, Vector3(0, hd * 0.4, -hd * 0.8), Hd)
		if role == "exp" or role == "arq":
			cl.cull_mode = BaseMaterial3D.CULL_DISABLED
			_K(hd * 1.3, hd * 2.1, cl, Vector3(0, hd * 1.45, -0.04), -0.2, 0, Hd, 9).name = "Hood"
		elif role != "rey" and role != "mer":
			add(torus(hd * 1.02, 0.012, 5, 16), gold, Vector3(0, hd * 1.25, 0), Hd, Vector3(PI / 2, 0, 0)).name = "Circlet"
	else:
		_S(0.05, dsk, Vector3(0, hd * 0.95, hd * 1.02), Vector3.ONE, Hd)
		_K(hd * 0.8, hd * 2.0, hair, Vector3(0, -hd * 0.42, hd * 0.6), PI + 0.3, 0, Hd, 8).name = "Beard" # bajo la boca: deja ver los ojos
		add(box(hd * 1.2, 0.05, 0.06), hair, Vector3(0, hd * 0.75, hd * 0.98), Hd)
		for s in [-1, 1]:
			add(box(0.09, 0.04, 0.05), hair, Vector3(s * hd * 0.42, hd * 1.33, hd * 0.86), Hd)
		if role != "rey" and role != "mer" and role != "cha":
			add(sphere(hd * 1.12, 12, 8, 0.0, TAU, 0.0, PI / 2), met, Vector3(0, hd * 1.08, 0), Hd).name = "Helmet"
			if role == "gue":
				for s in [-1, 1]:
					_K(0.04, 0.24, bone, Vector3(s * hd * 1.05, hd * 1.55, 0), 0, -s * 0.6, Hd)
			if role == "exp":
				glow_sprite(hexc(0xfff0a0), 0.85, 0.35, Vector3(0, hd * 1.5, hd * 1.05), Hd)
		elif role == "cha":
			_K(hd * 1.1, hd * 1.6, cl, Vector3(0, hd * 1.6, -0.02), -0.15, 0, Hd, 8)
	if role == "rey":
		_civ_crown(race, hd, Hd, gold)
	if role == "mer":
		_K(hd * 1.4, hd * 0.9, acc, Vector3(0, hd * 1.85, 0), 0, 0, Hd, 10).name = "Hat"
	# brazos y armas
	var hands := []
	for s in [-1, 1]:
		var A := node("ArmL" if s < 0 else "ArmR", Vector3(s * 0.3 * W, tl - 0.08, 0), T)
		var arm: float = R.arm
		add(capsule(0.065 * W, arm, 3, 6), ar if heavy else skin, Vector3(0, -arm / 2 - 0.04, 0), A)
		_Y(0.08 * W, 0.075 * W, 0.14, met if heavy else lea, Vector3(0, -arm - 0.02, 0), A)
		_S(0.07 * W, skin, Vector3(0, -arm - 0.15, 0.01), Vector3.ONE, A)
		hands.append(node("HandL" if s < 0 else "HandR", Vector3(0, -arm - 0.15, 0.02), A))
		extra["aL" if s < 0 else "aR"] = A
	_civ_weapons(race, role, hands[0], hands[1], k)
	if race == "enano" and role != "mer": # runas enanas que brillan en el pecho y en el casco
		rune(0.15, Color(CIV_OC.enano), Vector3(0, tl * 0.62, 0.19), T)
		if Hd.find_child("Helmet", false, false) != null:
			rune(hd * 0.55, Color(CIV_OC.enano), Vector3(0, hd * 1.45, hd * 1.0), Hd, Vector3(-0.55, 0, 0))
	if race == "delfo" and role == "exp":
		extra.ghost = true
		for m in mats:
			(m as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


## Leader's crown: open gold band, 6 points (8 tall ones for the dark matriarch, green leaves for the
## elven queen) and, except for orcs, a glow of CIV.oc over the brow.
func _civ_crown(race: String, hd: float, Hd: Node3D, gold: StandardMaterial3D) -> void:
	var n := 8 if race == "delfo" else 6
	var band := add(cyl(hd * 0.95, hd * 1.02, 0.09, 10, true), gold, Vector3(0, hd * 1.75, 0), Hd)
	band.name = "Crown"
	gold.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pm: StandardMaterial3D = CM(0x5ad86a) if race == "elfo" else gold
	for j in n:
		var a := j / float(n) * 6.283
		_K(0.035, 0.26 if race == "delfo" else 0.15, pm, Vector3(sin(a) * hd * 0.95, hd * 1.88, cos(a) * hd * 0.95), 0, 0, Hd, 4)
	if race != "orco":
		glow_sprite(Color(CIV_OC[race]), 0.85, 0.4, Vector3(0, hd * 1.9, hd * 0.9), Hd, "GlowCrown")


## civBody's weapon block: right hand Weapon group (rotated x PI/2), shield / bow / second blade on HandL.
func _civ_weapons(race: String, role: String, hL: Node3D, hR: Node3D, k: Dictionary) -> void:
	var met: StandardMaterial3D = k.met
	var wood: StandardMaterial3D = k.wood
	var Wp := node("Weapon", Vector3.ZERO, hR, Vector3(PI / 2, 0, 0))
	if role == "gue":
		if race == "orco":
			_civ_blade(race, Wp, 0.7, 0.17, met, k)
		elif race == "enano":
			_civ_axe(Wp, 0.75, 0.32, k)
		else:
			_civ_blade(race, Wp, 0.85, 0.05, CM(0x5a3a7a, 0.7) if race == "delfo" else met, k)
	elif role == "exp":
		if race == "enano":
			_Y(0.03, 0.03, 0.7, wood, Vector3(0, 0.25, 0), Wp)
			_K(0.05, 0.6, met, Vector3(0, 0.58, 0), 0, PI / 2, Wp, 5).name = "Pick"
		else:
			_civ_blade(race, Wp, 0.32, 0.05, met, k)
			_civ_dagger(race, hL, k)
	elif role == "arq":
		_civ_bow(race, hL, k)
	elif role == "cha":
		_civ_staff(race, Wp, k)
	elif role == "esc":
		if race == "enano":
			_civ_hammer(Wp, 0.55, 0.16, k)
		else:
			_civ_blade(race, Wp, 0.45, 0.07, met, k)
		_civ_shield(race, hL, k)
	elif role == "rey":
		if race == "orco":
			_civ_axe(Wp, 1.1, 0.55, k)
		elif race == "enano":
			_civ_hammer(Wp, 1, 0.3, k)
		else:
			_Y(0.025, 0.025, 1.6, k.gold if race == "elfo" else met, Vector3(0, 0.6, 0), Wp)
			_K(0.06, 0.4, CM(0xd8f0ff, 0.6) if race == "elfo" else CM(0x6a3a9a, 0.7), Vector3(0, 1.55, 0), 0, 0, Wp, 4)
			glow_sprite(Color(CIV_OC[race]), 0.85, 0.6, Vector3(0, 1.5, 0), Wp, "GlowSpear")


func _civ_blade(race: String, P0: Node3D, ln: float, w: float, m: Material, k: Dictionary) -> void:
	# Oathless models (oath_weapons.gd): dagger, falchion (orc cleavers), arming sword, longsword
	var om := "Dagger" if ln < 0.4 else ("Falchion" if race == "orco" else ("Arming sword" if ln < 0.6 else "Longsword"))
	if _oath_w(P0, om, 0.28 if ln < 0.4 else maxf(ln, 0.5)):
		return
	add(box(0.05, 0.16, 0.05), k.lea, Vector3.ZERO, P0)
	add(box(0.18, 0.035, 0.05), k.gold if race == "elfo" else k.met, Vector3(0, 0.09, 0), P0)
	add(box(w, ln, 0.02), m, Vector3(0, 0.1 + ln / 2, 0), P0).name = "Blade"
	_K(w * 0.7, 0.14, m, Vector3(0, 0.1 + ln + 0.06, 0), 0, 0, P0, 4).scale = Vector3(1, 1, 0.3)


func _civ_dagger(race: String, hL: Node3D, k: Dictionary) -> void:
	var W2 := node("Weapon2", Vector3.ZERO, hL, Vector3(PI / 2, 0, 0))
	_civ_blade(race, W2, 0.32, 0.05, k.met, k)


func _civ_axe(Wp: Node3D, ln: float, hw: float, k: Dictionary) -> void:
	# Oathless war axe / poleaxe (oath_weapons.gd), head at the old head height (ln - .2)
	if _oath_w(Wp, "War axe" if ln < 1.0 else "Poleaxe", ln + 0.31 if ln < 1.0 else ln + 0.52):
		return
	_Y(0.03, 0.03, ln, k.wood, Vector3(0, ln / 2 - 0.1, 0), Wp)
	add(box(0.05, hw, hw * 0.9), k.met, Vector3(hw * 0.45, ln - 0.2, 0), Wp).name = "AxeHead"


func _civ_hammer(Wp: Node3D, ln: float, hs: float, k: Dictionary) -> void:
	if _oath_w(Wp, "War hammer" if ln < 0.8 else "Mace", ln - 0.05): # Oathless models (oath_weapons.gd)
		return
	_Y(0.03, 0.03, ln, k.wood, Vector3(0, ln / 2 - 0.1, 0), Wp)
	add(box(hs * 1.5, hs, hs), k.met, Vector3(0, ln - 0.15, 0), Wp).name = "HammerHead"


## staff(len,top): shaft, race ornament (orc skull, elven leaves, dark ring, dwarf rune block), CIV.oc glow.
func _civ_staff(race: String, Wp: Node3D, k: Dictionary) -> void:
	var ln := 1.1 if race == "enano" else 1.5
	var sh := _Y(0.025, 0.032, ln, k.wood, Vector3(0, ln * 0.3, 0), Wp)
	sh.name = "Staff"
	var t := ln * 0.78
	if race == "orco":
		_S(0.1, k.bone, Vector3(0, t, 0), Vector3(1, 0.9, 1.1), Wp)
	elif race == "elfo":
		var lf := CM(0x4aa04a)
		for j in 4:
			_K(0.05, 0.2, lf, Vector3(sin(j * 1.6) * 0.08, t - 0.06, cos(j * 1.6) * 0.08), 0.6 * cos(j * 1.6), 0.6 * sin(j * 1.6), Wp, 4)
	elif race == "delfo":
		add(torus(0.12, 0.02, 5, 12), k.met, Vector3(0, t, 0), Wp)
	else:
		add(box(0.3, 0.18, 0.18), k.met, Vector3(0, t, 0), Wp)
	glow_sprite(Color(CIV_OC[race]), 0.85, 0.55, Vector3(0, ln * 0.8 + 0.05, 0), Wp, "GlowStaff")


## shield(r,m,kite): kite shield for elves / dark elves, round (bone studs for orcs) otherwise.
func _civ_shield(race: String, hL: Node3D, k: Dictionary) -> void:
	var r := 0.4 if race == "enano" else 0.34
	var m: StandardMaterial3D
	if race == "elfo":
		m = CM(0xd8e0c8, 0.3)
	elif race == "delfo":
		m = CM(0x2a2236, 0.5)
	elif race == "enano":
		m = k.met
	else:
		m = k.wood
	var G := node("Shield", Vector3(0, 0.02, 0.12), hL)
	if race == "elfo" or race == "delfo":
		add(box(r * 1.2, r * 2, 0.06), m, Vector3.ZERO, G)
		add(box(r * 0.3, r * 2, 0.08), k.acc, Vector3(0, 0, 0.02), G)
	else:
		add(cyl(r, r, 0.06, 14), m, Vector3.ZERO, G, Vector3(PI / 2, 0, 0))
		add(torus(r, 0.03, 5, 16), k.met, Vector3(0, 0, 0.03), G)
		_S(0.07, k.met, Vector3(0, 0, 0.05), Vector3.ONE, G)
		if race == "orco":
			for j in 5:
				var a := j / 5.0 * 6.283
				_K(0.035, 0.14, k.bone, Vector3(sin(a) * r * 0.6, cos(a) * r * 0.6, 0.06), PI / 2, 0, G, 4)


## bow(sz,m): arc of 1.15π on a group turned y PI/2 in the left hand, with its string.
func _civ_bow(race: String, hL: Node3D, k: Dictionary) -> void:
	var sz: float = {"elfo": 0.55, "enano": 0.36}.get(race, 0.48)
	var m: StandardMaterial3D
	if race == "elfo":
		m = k.gold
	elif race == "delfo":
		m = CM(0x2a1e34)
	else:
		m = k.wood
	var bw := node("Bow", Vector3(0, 0, 0.04), hL, Vector3(0, PI / 2, 0))
	var arc := add(torus(sz, 0.02, 4, 18, PI * 1.15), m, Vector3(-sz * 0.42, 0, 0), bw, Vector3(0, 0, PI / 2 - PI * 1.15 / 2))
	arc.name = "BowArc"
	_Y(0.004, 0.004, sz * 1.85, CM(0xd8d0c0), Vector3(sz * 0.37, 0, 0), bw, 3)
	extra.bow = bw


## Props for the glTF humanoids (orc / elf models), built with civBody's own builders in civBody's hand
## frame (HandR/HandL: arm along -Y, forward +Z; Head: base of the head, `hd` = head radius).
## `which`: any of "staff", "bow", "shield", "dagger", "hat", "pack", "crown_glow".
## Returns {"HandR": Node3D, "HandL": Node3D, "Head": Node3D, "Chest": Node3D (each may be absent),
## "mats": Array (flash materials), "extra": Dictionary}.
static func civ_hand_props(race: String, which: Array, hd := 0.16) -> Dictionary:
	var b = load("res://scripts/game/mob_models.gd").new()
	return b._hand_props(race, which, hd)


func _hand_props(race: String, which: Array, hd: float) -> Dictionary:
	root = Node3D.new()
	var k := _civ_kit(race)
	var out := {}
	var need_r := "staff" in which
	var need_l := "bow" in which or "shield" in which or "dagger" in which
	if need_r:
		var hR := node("HandR", Vector3.ZERO, root)
		var Wp := node("Weapon", Vector3.ZERO, hR, Vector3(PI / 2, 0, 0))
		_civ_staff(race, Wp, k)
		out.HandR = hR
	if need_l:
		var hL := node("HandL", Vector3.ZERO, root)
		if "bow" in which:
			_civ_bow(race, hL, k)
		if "shield" in which:
			_civ_shield(race, hL, k)
		if "dagger" in which:
			_civ_dagger(race, hL, k)
		out.HandL = hL
	if "hat" in which or "crown_glow" in which:
		var Hd := node("Head", Vector3.ZERO, root)
		if "hat" in which:
			_K(hd * 1.4, hd * 0.9, k.acc, Vector3(0, hd * 1.85, 0), 0, 0, Hd, 10).name = "Hat"
		if "crown_glow" in which:
			glow_sprite(Color(CIV_OC[race]), 0.85, 0.4, Vector3(0, hd * 1.9, hd * 0.9), Hd, "GlowCrown")
		out.Head = Hd
	if "pack" in which:
		var Ch := node("Chest", Vector3.ZERO, root)
		add(box(0.36, 0.4, 0.18), k.lea, Vector3.ZERO, Ch).name = "Pack"
		out.Chest = Ch
	for key in out.keys():
		(out[key] as Node3D).get_parent().remove_child(out[key])
	root.free()
	out.mats = mats
	out.extra = extra
	return out


## Oathless weapon model (oath_weapons.gd) added to a weapon group (grip at the origin, +Y); false when
## the models are disabled (OathWeapons.enabled = false), so the caller builds its old mesh. Its shared
## materials are not added to `mats` (the hit flash would light every copy).
func _oath_w(P0: Node3D, model: String, ln: float, glow := Color(0, 0, 0, 0)) -> bool:
	var ow: Node3D = load("res://scripts/game/oath_weapons.gd").build(model, ln, glow)
	if ow == null:
		return false
	P0.add_child(ow)
	return true



# =====================================================================================================
# dwarves (not in the reference: a fuller civBody for enano_*; same pivots / names / extra keys)
# =====================================================================================================

## Beard / hair colour per role (elders grey-white, warriors red, miners ginger...).
const DWARF_HAIR := {"gue": 0xa8441c, "exp": 0xc8782e, "arq": 0x7a3418, "cha": 0xa8a49c, "esc": 0x4a2a16, "rey": 0xe2ded4, "mer": 0xb0844a}
## Tunic / tabard colour per role (clan blue for the guard, earthy for the others).
const DWARF_CLOTH := {"gue": 0x2e4a86, "exp": 0x6a5230, "arq": 0x3a5a3a, "cha": 0x4a3a7a, "esc": 0x2a3e72, "rey": 0x1e3a8a, "mer": 0x8a4a22}


## Stocky dwarf: short thick legs in heavy boots, wide hips and belt, barrel chest with a tabard,
## broad pauldrons, thick arms with bracers and gauntlets, a round head with a bulbous nose, bushy
## brows and a big braided beard; headgear by role (horned helm, great helm with cheek guards, miner's
## cap with a lamp, hood, rune hood, crown, merchant hat). Pivots and extra keys as civBody.
func _civ_dwarf(role: String, L: int) -> void:
	extra.tb = 0.05
	extra.race = "enano"
	extra.role = role
	var skin := CM(0xe2a284)
	var dsk := CM(0xc8785e)
	var hc: int = DWARF_HAIR.get(role, 0xa8582a)
	var hair := CM(hc)
	var hcol := hexc(hc)
	var hair2 := CM(int(hcol.darkened(0.25).to_rgba32() >> 8))
	var k := _civ_kit("enano")
	var cl := CM(DWARF_CLOTH.get(role, 0x3a4a7a))
	k.cl = cl
	var lea: StandardMaterial3D = k.lea
	var met: StandardMaterial3D = k.met
	var gold: StandardMaterial3D = k.gold
	var bone: StandardMaterial3D = k.bone
	var iron := CM(0x55575f, 0.7)
	var boot := CM(0x3a2616)
	var eye := basic_lin(Color(0.03, 0.025, 0.03))
	var heavy := role == "gue" or role == "esc" or role == "rey" or (role == "exp" and L >= 30)
	var arm_m: StandardMaterial3D = met if heavy else lea
	var W := 1.35
	var lh := 0.5
	var tl := 0.56
	var hd := 0.2
	# piernas: cortas y gruesas, botas pesadas con puntera de metal
	for s in [-1, 1]:
		var Lg := node("Leg%d" % legs.size(), Vector3(s * 0.15 * W, lh, 0), root)
		add(capsule(0.1, lh - 0.26, 4, 9), cl, Vector3(0, -lh / 2 + 0.07, 0), Lg)
		if heavy:
			add(cyl(0.108, 0.098, 0.16, 9), met, Vector3(0, -lh + 0.24, 0.005), Lg)
			_S(0.06, met, Vector3(0, -lh + 0.33, 0.07), Vector3(1.1, 0.8, 0.7), Lg) # rodillera
		add(cyl(0.115, 0.112, 0.08, 9), boot, Vector3(0, -lh + 0.15, 0), Lg) # caña
		add(torus(0.113, 0.016, 4, 12), lea, Vector3(0, -lh + 0.19, 0), Lg, Vector3(PI / 2, 0, 0))
		add(box(0.21, 0.12, 0.32), boot, Vector3(0, -lh + 0.06, 0.05), Lg)
		add(box(0.215, 0.07, 0.08), met if heavy else lea, Vector3(0, -lh + 0.045, 0.18), Lg) # puntera
		legs.append(Lg)
	# caderas: faldón de malla o túnica bajo un cinturón ancho
	add(cyl(0.22 * W, 0.27 * W, 0.22, 12), iron if heavy else cl, Vector3(0, lh - 0.03, 0)).name = "Skirt"
	add(box(0.44 * W, 0.16, 0.3), lea, Vector3(0, lh + 0.06, 0))
	var T := node("Torso", Vector3(0, lh + 0.06, 0), root, Vector3(extra.tb, 0, 0))
	extra.torso = T
	# torso en barril, peto, tabardo del clan
	_S(0.25, iron if heavy else cl, Vector3(0, tl * 0.5, 0), Vector3(1.22 * W, tl * 1.85, 0.82), T).name = "Chest"
	if heavy:
		add(sphere(0.25, 14, 9, -PI * 0.42, PI * 0.84, 0.12, PI * 0.62), met, Vector3(0, tl * 0.56, 0.03), T, Vector3.ZERO, Vector3(1.12 * W, tl * 1.7, 0.9)).name = "Breastplate"
		add(torus(0.075, 0.012, 4, 12), gold, Vector3(0, tl * 0.62, 0.205), T) # emblema
		_S(0.035, gold, Vector3(0, tl * 0.62, 0.21), Vector3(1, 1, 0.5), T)
	else:
		add(box(0.3 * W, tl * 0.75, 0.05), lea, Vector3(0, tl * 0.55, 0.19), T, Vector3(-0.12, 0, 0)) # jubón
	var tab := add(box(0.24, tl * 0.95, 0.03), cl, Vector3(0, tl * 0.12, 0.215), T, Vector3(-0.08, 0, 0))
	tab.name = "Tabard"
	add(box(0.26, 0.03, 0.035), gold, Vector3(0, tl * 0.12 - tl * 0.47, 0.22), T, Vector3(-0.08, 0, 0))
	add(box(0.5 * W, 0.1, 0.36), lea, Vector3(0, 0.05, 0), T) # cinturón
	add(box(0.13, 0.11, 0.05), gold, Vector3(0, 0.05, 0.19), T).name = "Buckle"
	add(box(0.07, 0.05, 0.06), dsk if not heavy else iron, Vector3(0, 0.05, 0.2), T)
	add(cyl(0.13, 0.17, 0.08, 10), arm_m, Vector3(0, tl + 0.01, 0), T) # gola
	if role == "cha" or role == "mer":
		var rm: StandardMaterial3D = cl
		rm.cull_mode = BaseMaterial3D.CULL_DISABLED
		_K(0.38 * W, tl * 1.4, rm, Vector3(0, tl * 0.28, 0), 0, 0, T, 12).name = "Robe"
	# hombreras anchas
	for s in [-1, 1]:
		if role == "cha" or role == "mer":
			break # robed: no pauldrons
		var pv := node("Shoulder", Vector3(s * 0.34 * W, tl - 0.03, 0), T, Vector3(0, 0, -s * 0.35))
		var sh := add(sphere(0.15, 12, 7, 0.0, TAU, 0.0, PI * 0.55), arm_m, Vector3.ZERO, pv, Vector3.ZERO, Vector3(1.25, 0.95, 1.15) * (1.0 if heavy else 0.78))
		sh.name = "Pauldron"
		if heavy:
			add(torus(0.15, 0.016, 4, 14), gold, Vector3(0, 0.022, 0), pv, Vector3(PI / 2, 0, 0), Vector3(1.25, 1.15, 1))
	if role == "rey":
		var cm := CM(0x1a3a7a)
		cm.cull_mode = BaseMaterial3D.CULL_DISABLED
		var ch := tl + lh * 0.75
		add(plane(0.85 * W, ch, 1, 3), cm, Vector3(0, tl - ch / 2, -0.24), T, Vector3(0.1, 0, 0)).name = "Cape"
		var fur := CM(0x5a3c24)
		add(torus(0.22, 0.06, 6, 14), fur, Vector3(0, tl + 0.02, -0.02), T, Vector3(PI / 2, 0, 0), Vector3(1.25, 1, 0.9))
	if role == "arq":
		_Y(0.075, 0.075, 0.46, lea, Vector3(0.14, tl * 0.75, -0.24), T).rotation.z = 0.25
		for j in 4:
			_Y(0.01, 0.01, 0.46, k.wood, Vector3(0.09 + j * 0.03, tl * 0.95, -0.26), T, 4).rotation.z = 0.15
	if role == "mer":
		add(box(0.4, 0.42, 0.2), lea, Vector3(0, tl * 0.55, -0.27), T).name = "Pack"
		add(cyl(0.07, 0.07, 0.44, 8), cl, Vector3(0, tl * 0.82, -0.27), T, Vector3(0, 0, PI / 2)) # manta enrollada
	# cabeza: redonda, nariz bulbosa, mejillas, cejas pobladas y gran barba trenzada
	var Hd := node("Head", Vector3(0, tl + 0.09, 0.045), T)
	extra.head = Hd
	add(sphere(hd, 16, 12, 0.0, TAU, 0.0, PI, false), skin, Vector3(0, hd, 0), Hd, Vector3.ZERO, Vector3(1.06, 1.0, 1.0)).name = "Skull"
	add(sphere(0.058, 10, 8, 0.0, TAU, 0.0, PI, false), dsk, Vector3(0, hd * 0.92, hd * 1.0), Hd, Vector3.ZERO, Vector3(0.95, 1.0, 0.95)).name = "Nose"
	for s in [-1, 1]:
		add(sphere(0.05, 8, 6, 0.0, TAU, 0.0, PI, false), dsk, Vector3(s * hd * 0.5, hd * 0.86, hd * 0.74), Hd)
		add(sphere(0.024, 8, 6, 0.0, TAU, 0.0, PI, false), eye, Vector3(s * hd * 0.36, hd * 1.12, hd * 0.9), Hd)
		add(box(0.11, 0.045, 0.06), hair, Vector3(s * hd * 0.4, hd * 1.3, hd * 0.86), Hd, Vector3(0.1, 0, s * 0.22)) # ceja
		add(sphere(0.045, 8, 6, 0.0, TAU, 0.0, PI, false), skin, Vector3(s * hd * 1.02, hd * 1.02, 0.0), Hd, Vector3.ZERO, Vector3(0.5, 1, 0.8)) # oreja
		_K(0.04, 0.15, hair, Vector3(s * 0.075, hd * 0.66, hd * 0.98), 0.2, s * (PI * 0.76), Hd) # bigote caído
	add(sphere(hd * 1.03, 14, 10, 0.0, TAU, 0.0, PI * 0.62, false), hair, Vector3(0, hd * 1.06, -0.035), Hd, Vector3(-0.35, 0, 0)).name = "Hair"
	add(sphere(hd * 0.95, 12, 9, 0.0, TAU, 0.0, PI, false), hair, Vector3(0, hd * 0.42, hd * 0.5), Hd, Vector3.ZERO, Vector3(1.12, 1.15, 0.72)).name = "BeardTop"
	_K(hd * 0.9, hd * 1.8, hair, Vector3(0, -hd * 0.5, hd * 0.62), PI + 0.2, 0, Hd, 9).name = "Beard"
	for s in [-1, 0, 1]: # trenzas con anillas
		var bx: float = s * hd * 0.5
		var by := -hd * 0.05 if s != 0 else -hd * 1.25
		var bz := hd * 0.72 if s != 0 else hd * 0.88
		var n := 3 if s != 0 else 2
		for j in n:
			add(sphere(0.034 - j * 0.004, 8, 6, 0.0, TAU, 0.0, PI, false), hair2 if j % 2 else hair, Vector3(bx, by - j * 0.055, bz + j * 0.012), Hd, Vector3.ZERO, Vector3(1, 1.3, 1))
		var ry := by - n * 0.055 + 0.01
		add(cyl(0.026, 0.026, 0.035, 8), gold, Vector3(bx, ry, bz + n * 0.012), Hd).name = "BeardRing"
		_K(0.024, 0.07, hair, Vector3(bx, ry - 0.045, bz + n * 0.012), PI, 0, Hd, 6)
	# tocado por oficio
	if role == "gue" or role == "esc" or role == "exp":
		var hm: StandardMaterial3D = lea if role == "exp" and not heavy else met
		add(sphere(hd * 1.1, 14, 8, 0.0, TAU, 0.0, PI / 2), hm, Vector3(0, hd * 1.3, -0.01), Hd).name = "Helmet"
		add(torus(hd * 1.1, 0.022, 4, 16), gold if role != "exp" else lea, Vector3(0, hd * 1.3, -0.01), Hd, Vector3(PI / 2, 0, 0))
		if role == "gue":
			add(box(0.035, hd * 0.45, 0.03), met, Vector3(0, hd * 1.15, hd * 1.08), Hd) # nasal
			for s in [-1, 1]:
				var hr := node("Horn", Vector3(s * hd * 1.0, hd * 1.6, 0), Hd, Vector3(0, 0, -s * 0.85))
				_K(0.05, 0.2, bone, Vector3(0, 0.08, 0), 0, 0, hr)
				_K(0.03, 0.14, bone, Vector3(-s * 0.025, 0.21, 0), 0, s * 0.6, hr)
		elif role == "esc":
			add(box(0.035, hd * 0.45, 0.03), met, Vector3(0, hd * 1.15, hd * 1.08), Hd)
			for s in [-1, 1]:
				add(box(0.03, hd * 0.8, hd * 0.7), met, Vector3(s * hd * 1.06, hd * 1.0, hd * 0.25), Hd, Vector3(0, 0, s * 0.1)) # carrilleras
			add(box(0.04, 0.09, hd * 1.7), gold, Vector3(0, hd * 2.4, -0.01), Hd).name = "Crest"
		else:
			add(torus(hd * 1.2, 0.025, 4, 16), lea, Vector3(0, hd * 1.32, -0.01), Hd, Vector3(PI / 2, 0, 0)) # ala
			add(cyl(0.04, 0.05, 0.06, 8), gold, Vector3(0, hd * 1.62, hd * 0.98), Hd, Vector3(PI / 2, 0, 0)) # lámpara
			glow_sprite(hexc(0xfff0a0), 0.85, 0.35, Vector3(0, hd * 1.62, hd * 1.08), Hd)
	elif role == "arq" or role == "cha":
		# capucha: cúpula que cae sobre la nuca con la punta doblada hacia atrás
		add(sphere(hd * 1.16, 14, 9, 0.0, TAU, 0.0, PI * 0.62), cl, Vector3(0, hd * 1.12, -0.02), Hd, Vector3(-0.3, 0, 0)).name = "Hood"
		_K(hd * 0.55, hd * 0.9, cl, Vector3(0, hd * 2.05, -hd * 0.45), -0.9, 0, Hd, 8)
		add(torus(hd * 1.02, 0.03, 5, 16), lea if role == "arq" else k.acc, Vector3(0, hd * 1.32, 0.03), Hd, Vector3(PI / 2 - 0.3, 0, 0))
	if role == "cha":
		glow_sprite(Color(CIV_OC.enano), 0.85, 0.22, Vector3(0, hd * 1.42, hd * 1.02), Hd, "GlowRune")
	if role == "rey":
		_civ_crown("enano", hd, Hd, gold)
	if role == "mer":
		_K(hd * 1.4, hd * 0.9, k.acc, Vector3(0, hd * 1.85, 0), 0, 0, Hd, 12).name = "Hat"
	# brazos gruesos con brazales y guanteletes
	var hands := []
	for s in [-1, 1]:
		var A := node("ArmL" if s < 0 else "ArmR", Vector3(s * 0.37 * W, tl - 0.07, 0), T)
		var arm := 0.32
		add(capsule(0.088, arm - 0.04, 4, 8), arm_m if heavy else cl, Vector3(0, -arm / 2 - 0.02, 0), A)
		add(cyl(0.1, 0.09, 0.15, 9), met if heavy else lea, Vector3(0, -arm + 0.0, 0), A).name = "Bracer"
		add(sphere(0.082, 9, 7, 0.0, TAU, 0.0, PI, false), lea if heavy else skin, Vector3(0, -arm - 0.13, 0.01), A, Vector3.ZERO, Vector3(1, 0.9, 1.05))
		hands.append(node("HandL" if s < 0 else "HandR", Vector3(0, -arm - 0.13, 0.02), A))
		extra["aL" if s < 0 else "aR"] = A
	_civ_weapons("enano", role, hands[0], hands[1], k)
