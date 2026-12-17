extends RefCounted
## Pelo hebra a hebra sobre las tiras del GLB: de cada tira (3 puntos de ancho por 16 de largo) salen hebras finas con
## sus mismos huesos (así las mueve la misma física). Las tiras quedan debajo, de relleno.
## Uso: var mats := preload("elf_strands.gd").grow(modelo)  → materiales (tint, cut)

const SHADER := preload("res://assets/elf_hero/elf_strand.gdshader")
const PER_CARD := 42
const CROWN := 0.0065 # volumen de la coronilla: las hebras de arriba se separan del cráneo
const FRAME := 0.6 # parte de las tiras de delante que pasa por delante de la oreja y enmarca la cara
const SKIN_GAP := 0.004 # distancia mínima de las hebras movidas a la piel
const CLUMP := 0.72 # cuánto se juntan las hebras de un mechón hacia las puntas (objetivo de codex-face/pic2)
static var _cache := {} # malla ya crecida por malla de tiras


static func grow(model: Node3D) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in model.find_children("elf_hair*", "MeshInstance3D", true, false):
		if not _cache.has(mi.mesh):
			_cache[mi.mesh] = _build(mi.mesh, _head_grid(model, mi))
		var hair := MeshInstance3D.new()
		hair.name = "elf_strands"
		hair.mesh = _cache[mi.mesh]
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		hair.material_override = mat
		hair.skin = mi.skin
		for key in ["no_toon", "no_outline"]:
			hair.set_meta(key, true)
		mi.get_parent().add_child(hair)
		hair.transform = mi.transform
		hair.skeleton = mi.skeleton
		hair.custom_aabb = mi.get_aabb().grow(0.2)
		out.append(mat)
	return out


## La piel de la cabeza (sin orejas) en una rejilla de 1 cm, en el espacio de la malla del pelo: para que no la atraviesen.
static func _head_grid(model: Node3D, hair: MeshInstance3D) -> Dictionary:
	var g := {}
	for h: MeshInstance3D in model.find_children("elf_body_armored", "MeshInstance3D", true, false):
		var xf := hair.transform.affine_inverse() * h.transform
		var ar := h.mesh.surface_get_arrays(0)
		var hv: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var hn: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
		for i in hv.size():
			var q := xf * hv[i]
			if q.y < 1.58 or absf(q.x) > 0.084:
				continue
			var key := Vector3i((q / 0.01).floor())
			if not g.has(key):
				g[key] = []
			g[key].append([q, (xf.basis * hn[i]).normalized()])
	return g


## Saca el punto fuera de la piel (a SKIN_GAP) si está dentro o demasiado cerca.
static func _off_skin(p: Vector3, g: Dictionary) -> Vector3:
	var best := 1e9
	var hit: Array = []
	var c := Vector3i((p / 0.01).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				for e in g.get(c + Vector3i(x, y, z), []):
					var d: float = p.distance_squared_to(e[0])
					if d < best:
						best = d
						hit = e
	if hit.is_empty():
		return p
	var depth: float = (p - hit[0]).dot(hit[1])
	return p + hit[1] * (SKIN_GAP - depth) if depth < SKIN_GAP else p


static func _build(src: Mesh, head: Dictionary = {}) -> ArrayMesh:
	var ar := src.surface_get_arrays(0)
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var nm: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV]
	var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	var bones = ar[Mesh.ARRAY_BONES]
	var weights = ar[Mesh.ARRAY_WEIGHTS]
	var per: int = bones.size() / v.size() if bones != null else 0
	# las tiras: trozos sueltos de la malla
	var root := PackedInt32Array()
	root.resize(v.size())
	for i in v.size():
		root[i] = i
	var find := func(x: int) -> int:
		while root[x] != x:
			root[x] = root[root[x]]
			x = root[x]
		return x
	for t in range(0, ix.size(), 3):
		for k in [1, 2]:
			var a: int = find.call(ix[t + k])
			var b: int = find.call(ix[t])
			root[a] = b
	var cards := {}
	for i in v.size():
		var r: int = find.call(i)
		if not cards.has(r):
			cards[r] = []
		cards[r].append(i)

	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var T := PackedFloat32Array()
	var U := PackedVector2Array()
	var U2 := PackedVector2Array()
	var B := PackedInt32Array()
	var W := PackedFloat32Array()
	var I := PackedInt32Array()
	for key in cards:
		var ids: Array = cards[key]
		if ids.size() < 6 or ids.size() % 3 != 0:
			continue
		ids.sort_custom(func(a: int, b: int): return uv[a].y < uv[b].y if absf(uv[a].y - uv[b].y) > 0.002 else uv[a].x < uv[b].x)
		var rows := ids.size() / 3
		var top := uv[ids[0]].y
		var low: float = uv[ids[ids.size() - 1]].y
		# mechones: cada tira se parte en 2-4, de anchos distintos, para que no salgan rayas paralelas
		var r0 := (v[ids[0]] + v[ids[1]] + v[ids[2]]) / 3.0
		var framing := r0.z > 0.055 and r0.y < 1.90 and rng.randf() < FRAME # tiras de delante: pasan por delante de la oreja
		var nc := rng.randi_range(2, 4)
		var centers: Array[float] = []
		var cseed: Array[float] = []
		for c in nc:
			centers.append(clampf((c + 0.5 + rng.randf_range(-0.3, 0.3)) / nc, 0.05, 0.95))
			cseed.append(rng.randf())
		for s in PER_CARD:
			var across := (s + rng.randf()) / PER_CARD # 0..1 a lo ancho de la tira
			across = (across - 0.5) * 1.12 + 0.5
			var ci := 0
			for c in nc:
				if absf(centers[c] - across) < absf(centers[ci] - across):
					ci = c
			var lift := rng.randf_range(-0.0008, 0.0042) # cada una a su altura sobre la tira: volumen
			var phase := rng.randf() * TAU
			var wave := rng.randf_range(0.00005, 0.00025) # liso: casi sin ondas
			var drift := rng.randf_range(-0.05, 0.05)
			var seed_ := clampf(cseed[ci] + rng.randf_range(-0.12, 0.12), 0.0, 1.0) # tono y largo por mechón
			var width := rng.randf_range(0.00009, 0.00017)
			var stray := rng.randf() < 0.015 # pocos pelos sueltos
			var spread := rng.randf() # en la sien: de la oreja (0) al nacimiento (1)
			var pts: Array[Vector3] = []
			var norms: Array[Vector3] = []
			var near: Array[int] = []
			for r in rows:
				var f := float(r) / (rows - 1)
				var x := clampf(lerpf(across, centers[ci], CLUMP * smoothstep(0.05, 0.75, f)) + drift * f * f, -0.12, 1.12)
				var a: int = ids[r * 3]
				var m: int = ids[r * 3 + 1]
				var c: int = ids[r * 3 + 2]
				# curva suave por los tres puntos de la fila
				var p := v[a] * (2.0 * (x - 0.5) * (x - 1.0)) + v[m] * (-4.0 * x * (x - 1.0)) + v[c] * (2.0 * x * (x - 0.5))
				var n := (nm[a].lerp(nm[m], minf(x * 2.0, 1.0)).lerp(nm[c], clampf(x * 2.0 - 1.0, 0.0, 1.0))).normalized()
				var across_dir := (v[c] - v[a]).normalized()
				p += n * lift * smoothstep(0.0, 0.18, f) + across_dir * wave * sin(f * 6.0 + phase) * f
				if p.y > 1.82 and absf(p.x) < 0.03: # la raya: sin esto quedaba un surco ancho y pelado
					p.x -= signf(p.x) * minf(absf(p.x), 0.0046) * exp(-pow(p.x / 0.013, 2.0))
				if stray:
					p += n * 0.012 * f * sin(PI * f) + across_dir * 0.004 * sin(f * 9.0 + phase)
				# coronilla con volumen; la raya y el nacimiento de delante quedan pegados
				p += n * CROWN * smoothstep(1.80, 1.89, p.y) * (1.0 - smoothstep(0.02, 0.065, p.z)) * smoothstep(0.0, 0.12, f) * (0.7 + 0.6 * seed_)
				if framing: # baja por la sien y por delante de la oreja en vez de irse detrás
					var w := (1.0 - smoothstep(1.815, 1.855, p.y)) * smoothstep(1.56, 1.62, p.y)
					var zf := lerpf(lerpf(-0.004, 0.058, spread), 0.025, 1.0 - smoothstep(1.66, 1.80, p.y))
					p.z = lerpf(p.z, zf if zf > p.z else lerpf(p.z, zf, 0.5), w)
					var xt := lerpf(clampf(absf(p.x), 0.078, 0.092), lerpf(0.080, 0.063, smoothstep(1.74, 1.83, p.y)), spread * spread) # las de delante tapan la esquina de la frente
					p.x = signf(p.x) * lerpf(absf(p.x), xt, w)
				if not head.is_empty() and p.y < 1.88:
					p = _off_skin(p, head)
				pts.append(p)
				norms.append(n)
				near.append(a if x < 0.25 else (m if x < 0.75 else c))
			var first := P.size()
			for r in rows:
				var dir := (pts[mini(r + 1, rows - 1)] - pts[maxi(r - 1, 0)]).normalized()
				var along: float = (uv[ids[r * 3]].y - top) / maxf(low - top, 0.001)
				for side in [-1.0, 1.0]:
					P.append(pts[r])
					N.append(norms[r])
					T.append_array([dir.x, dir.y, dir.z, 1.0])
					U.append(Vector2(seed_, along))
					U2.append(Vector2(width * side, 0.0))
					for k in per:
						B.append(bones[near[r] * per + k])
						W.append(weights[near[r] * per + k])
			for r in rows - 1:
				var q := first + r * 2
				I.append_array([q, q + 1, q + 3, q, q + 3, q + 2])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = P
	out[Mesh.ARRAY_NORMAL] = N
	out[Mesh.ARRAY_TANGENT] = T
	out[Mesh.ARRAY_TEX_UV] = U
	out[Mesh.ARRAY_TEX_UV2] = U2
	if per > 0:
		out[Mesh.ARRAY_BONES] = B
		out[Mesh.ARRAY_WEIGHTS] = W
	out[Mesh.ARRAY_INDEX] = I
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
	return am
