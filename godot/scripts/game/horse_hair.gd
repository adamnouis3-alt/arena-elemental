## Pelo del caballo: mechones de crin, tupé, cola y cernejas sobre la malla de horse_mesh.gd, colgados de los mismos
## huesos que la malla (copian los pesos del vértice más cercano), con vaivén en el shader. También los ollares y la
## boca. Todo en el marco del caballo: -Z adelante, suelo y = 0.
extends RefCounted

const OH := preload("res://scripts/game/oath_horse.gd")
const OK := preload("res://scripts/game/oath_kit.gd")
const ToonKit := preload("res://scripts/game/toon_kit.gd")
const STRANDS := "res://assets/caballo/caballo_pelo.png"
## La cadena de la cola (las mismas articulaciones que horse_mesh.gd DOCK, TAIL_MID, TAIL_LOW).
const TAIL_JOINTS := [Vector3(0.0, 1.28, 0.78), Vector3(0.0, 0.95, 0.9), Vector3(0.0, 0.55, 0.93)]
const TAIL_RADII := [0.04, 0.14, 0.18]
const TAIL_CHAIN := [OH.HIND, OH.TAIL1, OH.TAIL2, OH.TAIL3]

## UV.y es 0 en la raíz del mechón y 1 en la punta: la punta es la que se mueve.
const SWAY := """	{
		float flex = UV.y * UV.y;
		float id = COLOR.a * 40.0;
		float gust = 0.65 + 0.35 * sin(TIME * 0.6 - VERTEX.z * 1.4 + VERTEX.x);
		float a = TIME * 1.9 - VERTEX.z * 2.4 + VERTEX.y * 1.5 + id;
		VERTEX += flex * gust * vec3(0.034 * sin(a), 0.012 * sin(a * 1.31 + 1.0), 0.030 * cos(a * 0.77));
	}
"""


## Añade al `mesh` del pelaje `coat_name` los mechones y el morro. `arrays` es la superficie de la malla original.
static func dress(mesh: ArrayMesh, arrays: Array, coat_name: String, valley_natural := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4107
	var colours := OH.scheme(coat_name)
	var hide := Hide.new(arrays)
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hair := _lifted(colours.hair) if not valley_natural else _natural_hair(colours.hair)
	_mane(st, hide, rng, hair, valley_natural)
	_forelock(st, hide, rng, hair)
	_tail(st, hide, rng, hair, valley_natural)
	_feathers(st, hide, rng, colours,valley_natural)
	_back(st, hide, rng, colours,valley_natural)
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material(valley_natural))
	_muzzle(mesh, hide, colours,valley_natural)


## Las crines negras salían como una mancha: se aclaran lo justo para que se lean los mechones.
static func _lifted(c: Color) -> Color:
	var k := clampf(1.0 - c.get_luminance() * 3.0, 0.0, 1.0)
	return c.lerp(Color(0.34, 0.25, 0.20), 0.78 * k)


static func _natural_hair(c: Color) -> Color:
	var dark := 1.0-smoothstep(.065,.34,c.get_luminance())
	return c.lerp(Color(.215,.173,.138),dark*.46)


static func material(valley_natural := false) -> Material:
	if valley_natural:
		return OK.shared("horse/valley/locks", func() -> Material:
			var m := ShaderMaterial.new()
			m.shader = preload("res://scripts/game/horse_valley_hair.gdshader")
			m.set_shader_parameter("locks",load(STRANDS))
			return m)
	return OK.shared("horse/ai/locks", func() -> Material:
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(STRANDS)
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.7
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.42
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.set_meta("toon", {"spec_k": 0.0, "rim_k": 0.0, "backlight_k": 0.2})
		if not ToonKit.active():
			return m
		var t := ToonKit.from_standard(m, false)
		var sh := Shader.new()
		sh.code = ToonKit.shader_code("sd").replace("void vertex() {\n", "void vertex() {\n" + SWAY)
		t.shader = sh
		return t)


## La malla original, para apoyar raíces y copiar pesos.
class Hide:
	var v: PackedVector3Array
	var tags: PackedColorArray
	var bones: PackedInt32Array
	var weights: PackedFloat32Array
	var per := 4
	var idx: PackedInt32Array
	var mane := PackedInt32Array()
	var tail := PackedInt32Array()
	## Triángulos por franjas de altura: todos los rayos son casi horizontales (sin esto, medio segundo de tirón).
	const SLAB := 0.04
	var slabs := {}
	var top := PackedVector3Array() # lo alto del cuello y la cabeza, para la cresta
	var _body_near := {}
	var _near := {} # celda de 5 cm de la cola -> vértice más cercano

	func _init(arrays: Array) -> void:
		v = arrays[Mesh.ARRAY_VERTEX]
		tags = arrays[Mesh.ARRAY_COLOR]
		bones = arrays[Mesh.ARRAY_BONES]
		weights = arrays[Mesh.ARRAY_WEIGHTS]
		idx = arrays[Mesh.ARRAY_INDEX]
		per = bones.size() / v.size()
		for i in v.size():
			if tags[i].r > 0.5 and i % 3 == 0: # uno de cada tres basta para copiar pesos
				(mane if v[i].z < 0.0 else tail).append(i)
		for p in v:
			if p.y > 1.3 and p.z < 0.0 and absf(p.x) < 0.13:
				top.append(p)
		for t in range(0, idx.size(), 3):
			var lo := minf(v[idx[t]].y, minf(v[idx[t + 1]].y, v[idx[t + 2]].y))
			var hi := maxf(v[idx[t]].y, maxf(v[idx[t + 1]].y, v[idx[t + 2]].y))
			for k in range(floori((lo - 0.015) / SLAB), floori((hi + 0.015) / SLAB) + 1):
				if not slabs.has(k):
					slabs[k] = PackedInt32Array()
				slabs[k].append(t)

	func nearest(p: Vector3, among := PackedInt32Array()) -> int:
		var best := 0
		var d := INF
		for k in (among.size() if among.size() > 0 else v.size()):
			var i: int = among[k] if among.size() > 0 else k
			var e := v[i].distance_squared_to(p)
			if e < d:
				d = e
				best = i
		return best

	## El vértice del cuerpo más cercano (una muestra de uno de cada cinco, con una caché por celdas de 6 cm).
	func body_near(p: Vector3) -> int:
		var cell := Vector3i((p / 0.06).floor())
		if not _body_near.has(cell):
			var best := 0
			var d := INF
			for i in range(0, v.size(), 5):
				var e := v[i].distance_squared_to(p)
				if e < d:
					d = e
					best = i
			_body_near[cell] = best
		return _body_near[cell]

	func tail_near(p: Vector3) -> int:
		var cell := Vector3i((p / 0.05).floor())
		if not _near.has(cell):
			_near[cell] = nearest(p, tail)
		return _near[cell]

	## El punto más alto de la malla (sin crin) cerca del plano z.
	func crest(z: float, half := 0.13) -> Vector3:
		var best := Vector3(0, -1, z)
		for p in top:
			if absf(p.z - z) < 0.035 and absf(p.x) < half and p.y > best.y:
				best = p
		return Vector3(best.x, best.y, z)

	## Primer choque de un rayo con la malla (INF si no toca).
	func ray(from: Vector3, dir: Vector3) -> Vector3:
		var best := INF
		for t: int in slabs.get(floori(from.y / SLAB), PackedInt32Array()):
			var hit = Geometry3D.ray_intersects_triangle(from, dir, v[idx[t]], v[idx[t + 1]], v[idx[t + 2]])
			if hit != null:
				best = minf(best, from.distance_to(hit))
		return from + dir * best if best < INF else Vector3.INF


## Un mechón: cinta de tres vértices de ancho (filo, lomo, filo) a lo largo de `path` (Catmull-Rom), acabada en punta.
static func _lock(st: SurfaceTool, hide: Hide, path: PackedVector3Array, width: float, out: Vector3,
		colour: Color, tip: float, flex_id: float, among: PackedInt32Array, whole := true, any_body := false) -> void:
	const STEPS := 7
	var pts := PackedVector3Array()
	for s in STEPS + 1:
		var f := float(s) / STEPS * (path.size() - 1)
		var k := mini(int(f), path.size() - 2)
		var a := path[maxi(k - 1, 0)]
		var b := path[k]
		var c := path[k + 1]
		var d := path[mini(k + 2, path.size() - 1)]
		pts.append(b.cubic_interpolate(c, a, d, f - k))
	var rows := []
	var root_i := hide.body_near(path[0]) if any_body else hide.nearest(path[0], among)
	for s in STEPS + 1:
		var t := float(s) / STEPS
		var dir := (pts[mini(s + 1, STEPS)] - pts[maxi(s - 1, 0)]).normalized()
		var side := dir.cross(out).normalized()
		var n := side.cross(dir).normalized()
		if n.dot(out) < 0.0:
			n = -n
		var w := width * 0.5 * sin(PI * (0.30 + 0.68 * t)) * (1.0 if t < 1.0 else 0.12)
		var c := colour * lerpf(0.70, tip, t)
		c.a = flex_id
		var src: int = root_i if whole else 0
		# la cola cuelga de la cadena de huesos del maslo (el cuerpo no tiene cola: va recortada): pesos por el punto del mechón
		var pairs: Array = [] if whole else OK.SkinKit.chain_weights(pts[s], TAIL_JOINTS, TAIL_CHAIN, TAIL_RADII)
		rows.append([[pts[s] - side * w, (n - side * 0.6).normalized(), c, 0.0, t, src, pairs],
				[pts[s] + n * w * 0.45, n, c * 1.08, 0.5, t, src, pairs],
				[pts[s] + side * w, (n + side * 0.6).normalized(), c, 1.0, t, src, pairs]])
	for s in STEPS:
		for q in 2:
			for p: Array in [rows[s][q], rows[s][q + 1], rows[s + 1][q + 1], rows[s][q], rows[s + 1][q + 1], rows[s + 1][q]]:
				var i: int = p[5]
				var b := PackedInt32Array([0, 0, 0, 0])
				var wt := PackedFloat32Array([0, 0, 0, 0])
				var pw: Array = p[6]
				if pw.is_empty():
					for j in mini(hide.per, 4):
						b[j] = hide.bones[i * hide.per + j]
						wt[j] = hide.weights[i * hide.per + j]
				else:
					pw = pw.duplicate(true)
					pw.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
					for j in mini(pw.size(), 4):
						b[j] = pw[j][0]
						wt[j] = pw[j][1]
				var col: Color = p[2]
				col.a = flex_id
				st.set_normal(p[1])
				st.set_color(col)
				st.set_uv(Vector2(p[3], p[4]))
				st.set_bones(b)
				st.set_weights(wt)
				st.add_vertex(p[0])


## Crin: sale de la cresta del cuello, de la nuca a la cruz, y cae sobre todo hacia la izquierda.
static func _mane(st: SurfaceTool, hide: Hide, rng: RandomNumberGenerator, hair: Color, natural := false) -> void:
	for i in 150:
		var u := (i + rng.randf_range(-0.4, 0.4)) / 149.0
		var side := -1.0 if i % 3 != 0 else 1.0
		var z := lerpf(-1.12, -0.30, clampf(u, 0.0, 1.0))
		var root := hide.crest(z) + Vector3(side * 0.012, -0.012, 0.0)
		var length := rng.randf_range(0.30, 0.50) * (1.0 if side < 0.0 else 0.72) * (0.78 + 0.5 * sin(PI * clampf(u, 0.05, 0.95)))
		var back := rng.randf_range(0.05, 0.17)
		var path := PackedVector3Array([root])
		var x := root.x
		for k: int in [1, 2, 3]:
			var f := k / 3.0
			var y := root.y - length * f * (0.55 + 0.45 * f) + 0.03 * (1.0 - f)
			# fuera de la piel del cuello a esa altura
			var skin := hide.ray(Vector3(side * 0.6, y, z + back * f * f), Vector3(-side, 0, 0))
			var want := side * (0.05 + 0.07 * f)
			if skin != Vector3.INF:
				want = skin.x + side * (0.022 + 0.030 * f + rng.randf_range(0.0, 0.02))
			x = want
			path.append(Vector3(x, y, z + back * f * f))
		var width := rng.randf_range(0.055, 0.10)
		# El brillo del pelo se reparte entre fibras; nunca una cinta dorada completa.
		var strand := rng.randf_range(.82, 1.13) if natural else (1.7 if i % 7 == 0 else rng.randf_range(.65, 1.3))
		var tip := rng.randf_range(.98, 1.17) if natural else rng.randf_range(1.2, 1.9)
		_lock(st, hide, path, width, Vector3(side, .35, 0.), hair * strand, tip, rng.randf(), hide.mane)


## Tupé: entre las orejas, cayendo sobre la frente sin tapar los ojos.
static func _forelock(st: SurfaceTool, hide: Hide, rng: RandomNumberGenerator, hair: Color) -> void:
	for i in 16:
		var x := rng.randf_range(-0.045, 0.045)
		var root := hide.crest(-1.24, 0.03) + Vector3(x * 0.6, -0.008, rng.randf_range(-0.02, 0.02))
		var length := rng.randf_range(0.12, 0.23)
		var path := PackedVector3Array([root])
		for k: int in [1, 2, 3]:
			var f := k / 3.0
			var y := root.y - length * f * 0.9 + 0.035 * sin(PI * f * 0.8)
			var px := x * (0.6 + 1.2 * f) - 0.015 * f
			var skin := hide.ray(Vector3(px, y, -1.8), Vector3(0, 0, 1))
			var z := root.z - 0.07 * f
			if skin != Vector3.INF:
				z = skin.z - 0.020 - 0.012 * f
			path.append(Vector3(px, y, z))
		_lock(st, hide, path, rng.randf_range(0.03, 0.05), Vector3(x * 4.0, 0.4, -1.0), hair * rng.randf_range(0.9, 1.25),
				rng.randf_range(1.1, 1.5), rng.randf(), hide.mane)


## Cola: del maslo hasta casi el suelo, en capas.
static func _tail(st: SurfaceTool, hide: Hide, rng: RandomNumberGenerator, hair: Color, natural := false) -> void:
	for i in 190:
		var a := rng.randf_range(-PI, PI) # alrededor del maslo
		var u := rng.randf()
		var root := Vector3(sin(a) * 0.05, lerpf(1.26, 1.06, u), lerpf(0.74, 0.86, u) + cos(a) * 0.04)
		var end_y := rng.randf_range(0.10, 0.62) if i % 3 else rng.randf_range(0.55, 0.9)
		var spread := Vector3(sin(a) * rng.randf_range(0.08, 0.19), 0.0, cos(a) * rng.randf_range(0.03, 0.12))
		var mid := Vector3(root.x * 0.5, lerpf(root.y, end_y, 0.34), 0.90) + spread * 0.9
		var low := Vector3(0.0, lerpf(root.y, end_y, 0.70), 0.92) + spread * 1.05
		var end := Vector3(0.0, end_y, 0.88 + rng.randf_range(-0.04, 0.09)) + spread * rng.randf_range(0.45, 0.9)
		var width := rng.randf_range(.07, .125)
		var strand := rng.randf_range(.78, 1.10) if natural else (1.65 if i % 8 == 0 else rng.randf_range(.7, 1.25))
		var tip := rng.randf_range(.94, 1.12) if natural else rng.randf_range(1.05, 1.45)
		_lock(st, hide, PackedVector3Array([root, mid, low, end]), width, Vector3(sin(a), .15, .4 + cos(a) * .6),
				hair * strand, tip, rng.randf(), hide.tail, false)


## Cernejas: el pelo largo del menudillo, que tapa la corona del casco. Blancas sobre una media.
static func _feathers(st: SurfaceTool, hide: Hide, rng: RandomNumberGenerator, colours: Dictionary, valley_natural := false) -> void:
	for leg in 4:
		var sum := Vector3.ZERO
		var n := 0
		var own := PackedInt32Array()
		for i in hide.v.size():
			var tag := hide.tags[i]
			if tag.g > 0.5 and tag.r < 0.5 and roundi(tag.b * 4.0) == leg and hide.v[i].y < 0.36:
				own.append(i)
				if hide.v[i].y > 0.14 and hide.v[i].y < 0.24:
					sum += hide.v[i]
					n += 1
		if n == 0:
			continue
		var mid := sum / n
		var base: Color = colours.points if colours.points != null else colours.coat
		var c := _natural_hair(base) if valley_natural else _lifted(base)
		if leg in colours.socks:
			c = OH.WHITE_HAIR
		for i in 20:
			var a := (i + rng.randf_range(-0.3, 0.3)) / 20.0 * TAU
			var out := Vector3(sin(a), 0.0, cos(a))
			var back := maxf(out.z, 0.0)
			var y := rng.randf_range(0.17, 0.23) + 0.04 * back
			var skin := hide.ray(Vector3(mid.x, y, mid.z) + out * 0.3, -out)
			if skin == Vector3.INF:
				continue
			var root := skin + out * 0.004
			var end_y := rng.randf_range(0.055, 0.095)
			var half := root.lerp(Vector3(root.x, end_y, root.z), 0.5) + out * (0.012 + 0.010 * back)
			var end := Vector3(root.x, end_y, root.z) + out * (0.016 + 0.014 * back)
			_lock(st, hide, PackedVector3Array([root, half, end]), rng.randf_range(0.02, 0.034), out,
					c * rng.randf_range(0.9, 1.2), rng.randf_range(1.05, 1.35), 0.0, own)


## Pelo corto del lomo: de la cruz a la grupa, mechones cortos peinados hacia atrás que ondean con el viento.
static func _back(st: SurfaceTool, hide: Hide, rng: RandomNumberGenerator, colours: Dictionary, valley_natural := false) -> void:
	var base: Color = colours.coat
	var lift := base.lerp(_natural_hair(base),.32) if valley_natural else _lifted(base).lerp(base * 1.7, 0.6)
	if colours.coat.get_luminance() > 0.5:
		lift = base * 0.92 # el blanco y el tordo: no más claro
	for zi in 30:
		var z := lerpf(-0.62, 0.66, zi / 29.0)
		for xi in 9:
			var x := lerpf(-0.17, 0.17, xi / 8.0) + rng.randf_range(-0.012, 0.012)
			var from := Vector3(x, 2.4, z + rng.randf_range(-0.012, 0.012))
			var root := hide.ray(from, Vector3.DOWN)
			if root == Vector3.INF or root.y < 1.1:
				continue
			var sidefall := signf(x) * smoothstep(0.03, 0.17, absf(x))
			var out := Vector3(sidefall * 0.55, 1.0, 0.0).normalized()
			var len := rng.randf_range(0.085, 0.14)
			var path := PackedVector3Array([root + out * 0.002, root + out * 0.014 + Vector3(sidefall * 0.012, 0, 0.35 * len),
					root + out * 0.022 + Vector3(sidefall * 0.03, -0.012, 0.85 * len), root + out * 0.014 + Vector3(sidefall * 0.05, -0.03, 1.15 * len)])
			_lock(st, hide, path, rng.randf_range(0.04, 0.06), out, lift * rng.randf_range(0.75, 1.5), rng.randf_range(1.0, 1.3),
					rng.randf(), PackedInt32Array(), true, true)


## Ollares (hueco oscuro con su reborde) y la raya de la boca, sobre la piel del morro y con la cabeza.
static func _muzzle(mesh: ArrayMesh, hide: Hide, colours: Dictionary, valley_natural := false) -> void:
	if valley_natural:
		_vibrissae(mesh, hide)
		return
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skin: Color = _natural_hair(colours.muzzle).lightened(.035) if valley_natural else _lifted(colours.muzzle).lightened(0.10)
	for side: float in [-1.0, 1.0]:
		var centre := hide.ray(Vector3(side * 0.5, 1.325, -1.55), Vector3(-side, 0, 0))
		if centre != Vector3.INF:
			var up := Vector3(0.0, 0.80, -0.60) # la coma del ollar, de abajo-delante hacia arriba-atrás
			var fwd := Vector3(0.0, -0.60, -0.80)
			var look := Vector3(side, 0.05, -0.35).normalized()
			var rings := [[0.0, -0.004, Color(0.015, 0.008, 0.008)], [0.55, -0.001, Color(0.06, 0.03, 0.03)],
					[0.85, 0.008, skin.lightened(0.12)], [1.15, 0.007, skin], [1.45, 0.0, skin.darkened(0.08)]]
			var grid := []
			for r: Array in rings:
				var row := []
				for k in 17:
					var t := TAU * k / 16.0
					var p := centre + up * cos(t) * 0.040 * float(r[0]) + fwd * sin(t) * 0.023 * float(r[0])
					var on := hide.ray(p + look * 0.2, -look)
					if on != Vector3.INF:
						p = on
					row.append([p + look * (0.003 + float(r[1])), r[2]])
				grid.append(row)
			for j in rings.size() - 1:
				for k in 16:
					for q: Array in [grid[j][k], grid[j + 1][k], grid[j + 1][k + 1], grid[j][k], grid[j + 1][k + 1], grid[j][k + 1]]:
						_head_vertex(st, q[0], look, q[1])
		# la boca: de la punta del morro hacia atrás
		var line := PackedVector3Array()
		for k in 9:
			var f := k / 8.0
			var p := Vector3(side * 0.5, lerpf(1.252, 1.290, f) - 0.006 * sin(PI * f), lerpf(-1.583, -1.465, f))
			var on := hide.ray(p, Vector3(-side, 0, 0))
			if on != Vector3.INF:
				line.append(on + Vector3(side * 0.0025, 0, 0))
		for k in line.size() - 1:
			var h0 := 0.0075 * sin(PI * (0.15 + 0.75 * k / 8.0))
			var h1 := 0.0075 * sin(PI * (0.15 + 0.75 * (k + 1) / 8.0))
			for q: Vector3 in [line[k] - Vector3(0, h0, 0), line[k + 1] - Vector3(0, h1, 0), line[k + 1] + Vector3(0, h1, 0),
					line[k] - Vector3(0, h0, 0), line[k + 1] + Vector3(0, h1, 0), line[k] + Vector3(0, h0, 0)]:
				_head_vertex(st, q, Vector3(side, 0, 0), Color(0.045, 0.022, 0.022))
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, OK.shared("horse/ai/muzzle/%s" % valley_natural, func() -> Material:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = .62 if valley_natural else .5
		m.metallic_specular = .32 if valley_natural else .5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.set_meta("toon", {"spec_k": 0.0, "rim_k": 0.05, "no_outline": true})
		return m))


## Vibrisas escasas y cónicas que salen del morro, ponderadas al hueso de la cabeza.
static func _vibrissae(mesh: ArrayMesh, hide: Hide) -> void:
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		for i in 12:
			var row := i / 6
			var column := i % 6
			var z := -1.588 + .013 * column + .004 * row
			var y := 1.243 + .027 * row + .0041 * sin(i * 2.4 + side)
			var n := Vector3(side, -.22 + .29 * row, -.40 + .073 * column).normalized()
			var on := hide.ray(Vector3(side * .37, y, z), Vector3(-side, 0., 0.))
			if on == Vector3.INF: continue
			var root := on + n * .001
			var len := .022 + .011 * (.5 + .5 * sin(i * 1.69 + side))
			var mid := root + n * len * .54
			var tip := root + n * len + Vector3(0., -.012 - .005 * (1.-row), -.003)
			var shade := Color(.115,.086,.068).lerp(Color(.30,.26,.23),.5+.5*sin(i*1.41))
			for tangent in [n.cross(Vector3.UP).normalized(), n.cross(Vector3.FORWARD).normalized()]:
				for p: Vector3 in [root - tangent * .00078, root + tangent * .00078, mid + tangent * .00043,
						root - tangent * .00078, mid + tangent * .00043, mid - tangent * .00043,
						mid - tangent * .00043, mid + tangent * .00043, tip]:
					_head_vertex(st, p, tangent.cross(n).normalized(), shade)
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, OK.shared("horse/valley/vibrissae", func() -> Material:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = .92
		m.metallic_specular = .10
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.set_meta("toon", {"spec_k": 0.0, "rim_k": 0.0, "no_outline": true})
		return m))


static func _head_vertex(st: SurfaceTool, p: Vector3, n: Vector3, c: Color) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.set_uv(Vector2.ZERO)
	st.set_bones(PackedInt32Array([OH.HEAD, 0, 0, 0]))
	st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
	st.add_vertex(p)
