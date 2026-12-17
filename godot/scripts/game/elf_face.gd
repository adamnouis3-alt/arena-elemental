## Retoque de forma de la cara del elfo (sobre la malla del GLB, sin tocar el archivo): nariz fina, mandíbula en V,
## pómulos marcados, ojos almendrados y ceja definida. Medidas en el espacio de la malla (metros, mira a +Z).
## [centro, radio, desplazamiento, estrechamiento en x]; los de |x| > 0 se aplican a los dos lados.
extends RefCounted

const PAINT := "res://assets/elf_hero/elfo_face_albedo.jpg"
const PAINT_EYES := "res://assets/elf_hero/elfo_eyes_albedo.jpg" # solo la zona de los ojos: para la cara sin retocar
const PAINT_N := "res://assets/elf_hero/elfo_face_normal.png" # el mapa de normales sin los párpados viejos
const EYE_SHADER := preload("res://assets/elf_hero/elf_eye.gdshader")
const MOUTH_SHADER := preload("res://assets/elf_hero/elf_mouth.gdshader")
const SKIN_SHADER := preload("res://assets/elf_hero/elf_face_skin.gdshader")
const LASH_SHADER := preload("res://assets/elf_hero/elf_lash.gdshader")
## abertura del ojo (malla original, |x|): lagrimales y cuánto suben y bajan los párpados desde la línea que los une.
## tools/paint_elf_face.py usa la misma fórmula para recortar la textura.
const E_IN := Vector2(0.0189, 1.7714)
const E_OUT := Vector2(0.0525, 1.7769)
## contornos calcados del retrato objetivo (media de los dos ojos), de lagrimal a rabillo: alturas a pasos iguales de x
const LID_UP: Array[float] = [1.7714, 1.7750, 1.7768, 1.7780, 1.7788, 1.7796, 1.7800, 1.7801, 1.7800, 1.7797, 1.7791, 1.7780, 1.7769]
const LID_DOWN: Array[float] = [1.7714, 1.7716, 1.7719, 1.7717, 1.7714, 1.7711, 1.7710, 1.7711, 1.7717, 1.7724, 1.7737, 1.7754, 1.7769]
const OPEN_UP := 0.0013 # ojos más abiertos que las tablas (como en el retrato objetivo): sube el borde de arriba
const OPEN_DOWN := 0.0003 # y baja algo el de abajo
const LID_CREASE: Array[float] = [1.7763, 1.7780, 1.7802, 1.7815, 1.7825, 1.7832, 1.7835, 1.7836, 1.7835, 1.7831, 1.7823, 1.7811, 1.7800] # el pliegue del párpado
const BALL := Vector3(0.0188, 0.0112, 0.0102) # radios del globo
const CORNEA := 0.0008 # cuánto abomba la córnea delante del globo (cabe bajo el párpado cerrado)
const CORNEA_R := 0.0058
const EYE_FWD := 0.0015 # (antes 0,0033: de perfil el globo asomaba por delante de los párpados) el globo va por delante de donde estaba el ojo pintado: si no, se queda hundido bajo la ceja

const EDITS := [
	# punta de la nariz: apenas más fina
	[Vector3(0.0, 1.733, 0.137), Vector3(0.022, 0.017, 0.032), Vector3(0.0, 0.0006, -0.0014), 0.10],
	# mandíbula marcada: ángulo bajo y ancho, filo limpio y hueco debajo; barbilla firme, no en punta
	[Vector3(0.062, 1.680, 0.040), Vector3(0.020, 0.018, 0.045), Vector3(0.0042, -0.0045, 0.0), 0.0],
	[Vector3(0.044, 1.664, 0.074), Vector3(0.022, 0.011, 0.040), Vector3(0.0016, -0.0030, 0.0008), 0.0],
	[Vector3(0.032, 1.640, 0.050), Vector3(0.036, 0.013, 0.045), Vector3(-0.0026, 0.0048, -0.0030), 0.0],
	[Vector3(0.019, 1.656, 0.110), Vector3(0.017, 0.014, 0.034), Vector3(0.0014, -0.0012, 0.0018), 0.0],
	# la cuenca y lo de debajo del ojo, hacia delante con el globo: sin esto queda una zanja oscura bajo el párpado
	[Vector3(0.036, 1.7585, 0.095), Vector3(0.024, 0.0140, 0.050), Vector3(0.0, 0.0, 0.0043), 0.0],
	# pómulos altos y mejilla algo hundida
	[Vector3(0.057, 1.748, 0.086), Vector3(0.020, 0.015, 0.032), Vector3(0.0040, 0.0010, 0.0022), 0.0],
	[Vector3(0.047, 1.708, 0.094), Vector3(0.024, 0.020, 0.034), Vector3(-0.0035, 0.0, -0.0048), 0.0],
]


## Cuánto baja el puente a cada altura: [y, z] (el caballete del GLB sobresalía unos 5 mm de la línea entrecejo-punta).
const BRIDGE := [Vector2(1.7340, 0.0), Vector2(1.7430, -0.0030), Vector2(1.7500, -0.0058), Vector2(1.7570, -0.0068),
	Vector2(1.7640, -0.0058), Vector2(1.7710, -0.0034), Vector2(1.7800, 0.0)]


static func _move(p: Vector3) -> Vector3:
	if p.y < 1.63 or p.y > 1.82 or p.z < 0.0 or absf(p.x) > 0.10:
		return p
	var out := p
	var sg := 1.0 if p.x >= 0.0 else -1.0
	for e in EDITS:
		var c: Vector3 = e[0]
		var d: Vector3 = (p - Vector3(c.x * sg, c.y, c.z)) / (e[1] as Vector3)
		var w := exp(-d.length_squared() * 1.4)
		if w < 0.01:
			continue
		var m: Vector3 = e[2]
		out += Vector3(m.x * sg, m.y, m.z) * w
		out.x -= p.x * float(e[3]) * w
	if p.z > 0.09 and p.y > BRIDGE[0].x and p.y < BRIDGE[BRIDGE.size() - 1].x:
		for i in BRIDGE.size() - 1:
			if p.y <= BRIDGE[i + 1].x:
				var side := exp(-pow(p.x / 0.0125, 4.0))
				out.z += lerpf(BRIDGE[i].y, BRIDGE[i + 1].y, smoothstep(BRIDGE[i].x, BRIDGE[i + 1].x, p.y)) * side
				out.x -= p.x * 0.10 * side
				break
	return out


## Normales geométricas por posición (los vértices repetidos en las costuras comparten la misma).
static func _normals(v: PackedVector3Array, ix: PackedInt32Array, same: PackedInt32Array) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(v.size())
	for t in range(0, ix.size(), 3):
		var f := (v[ix[t + 2]] - v[ix[t]]).cross(v[ix[t + 1]] - v[ix[t]])
		for k in 3:
			n[same[ix[t + k]]] += f
	return n


## Alisa la nariz (fuera bultos): cada punto hacia la media de sus vecinos, con peso según lo cerca que esté de ella.
static func _smooth(v: PackedVector3Array, ix: PackedInt32Array, same: PackedInt32Array) -> void:
	var near := {} # punto soldado -> {vecinos}
	for t in range(0, ix.size(), 3):
		for k in 3:
			var a := same[ix[t + k]]
			var p := v[a]
			if absf(p.x) > 0.030 or p.y < 1.708 or p.y > 1.775 or p.z < 0.095:
				continue
			if not near.has(a):
				near[a] = {}
			near[a][same[ix[t + (k + 1) % 3]]] = true
			near[a][same[ix[t + (k + 2) % 3]]] = true
	for pass_ in 10:
		var step := 0.55 if pass_ % 2 == 0 else -0.50 # ida y vuelta (Taubin): alisa sin encoger
		var next := {}
		for a in near:
			var p: Vector3 = v[a]
			var d := (p - Vector3(0.0, 1.742, 0.128)) / Vector3(0.020, 0.028, 0.035)
			var sum := Vector3.ZERO
			for b in near[a]:
				sum += v[b]
			next[a] = p.lerp(sum / near[a].size(), step * exp(-d.length_squared()))
		for a in next:
			v[a] = next[a]
	for i in v.size():
		v[i] = v[same[i]]


## Abre los ojos en `ar` y devuelve [punto soldado de cada vértice, posiciones nuevas].
static func _shape(ar: Array, face := true) -> Array:
	var balls := {} # centro de cada globo, medido antes de abrir el hueco
	for sg in [1.0, -1.0]:
		balls[sg] = _ball_center(ar[Mesh.ARRAY_VERTEX], ar[Mesh.ARRAY_INDEX], sg, face)
	_open_eyes(ar)
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	var same := PackedInt32Array()
	same.resize(v.size())
	var first := {}
	var moved := PackedVector3Array()
	moved.resize(v.size())
	for i in v.size():
		var key := Vector3i((v[i] * 20000.0).round())
		if not first.has(key):
			first[key] = i
		same[i] = first[key]
		moved[i] = _move(v[i]) if face else v[i]
	if face:
		_smooth(moved, ix, same)
	var lids := _smooth_lids(moved, ix, same, balls, face)
	return [same, moved, lids]


static func _ball_center(v: PackedVector3Array, ix: PackedInt32Array, sg: float, face: bool) -> Vector3:
	var mid := _lid(0.5, true).lerp(_lid(0.5, false), 0.5)
	var front := Vector3(mid.x * sg, mid.y, _front(v, ix, Vector2(mid.x * sg, mid.y)))
	if face:
		front = _move(front)
	return front + Vector3(0.0, 0.0, -BALL.z - 0.0010 + EYE_FWD)


## z de la cara delantera del globo en (x, y); -1 fuera de él.
static func _ball_z(c: Vector3, x: float, y: float) -> float:
	var q := 1.0 - pow((x - c.x) / BALL.x, 2.0) - pow((y - c.y) / BALL.y, 2.0)
	return c.z + BALL.z * sqrt(q) if q > 0.0 else -1.0


## Párpados lisos: alrededor de cada ojo se sustituye la profundidad por la de la capa de delante, muy suavizada (fuera
## pliegues y capas solapadas de la malla). Devuelve {punto soldado: [normal lisa, peso]}.
const LID_STEP := 0.0008
const LID_X0 := 0.006
const LID_Y0 := 1.752
const LID_NX := 77
const LID_NY := 61
const BROW_Y0 := 1.772
## boca que se abre: la mandíbula gira sobre esta bisagra; JAW es el giro con la boca abierta del todo
const HINGE := Vector3(0.0, 1.718, 0.020)
const JAW := 0.16
const TEETH_DIR := "res://assets/elf_hero/teeth/"
const TEETH := 0.101 # de las unidades de MakeHuman (dm) a metros
## pestañas medidas en el retrato: (sitio del lagrimal 0 al rabillo 1, mm hacia fuera, mm hacia arriba o abajo)
const LASH_UP := [Vector3(0.04, -0.2, 0.3), Vector3(0.12, -0.3, 0.8), Vector3(0.25, -0.2, 1.5), Vector3(0.38, 0.1, 2.0), Vector3(0.52, 0.5, 2.2),
	Vector3(0.66, 1.2, 2.3), Vector3(0.80, 2.0, 1.9), Vector3(0.92, 3.0, 0.9), Vector3(1.0, 3.4, -0.2)]
const LASH_DOWN := [Vector3(0.10, -0.2, 0.4), Vector3(0.25, -0.3, 1.5), Vector3(0.38, 0.0, 2.1), Vector3(0.52, 0.4, 2.4), Vector3(0.70, 1.0, 2.4),
	Vector3(0.85, 1.8, 1.8), Vector3(1.0, 2.3, 0.6)]
const LIP_END := 0.0315 # |x| de las comisuras


static func _smooth_lids(v: PackedVector3Array, ix: PackedInt32Array, same: PackedInt32Array, balls: Dictionary, face: bool) -> Dictionary:
	var out := {}
	for sg in [1.0, -1.0]:
		var raw := _depth(v, ix, LID_X0, LID_Y0, LID_NX, LID_NY, sg)
		var grid := _blur(raw, LID_NX, 12.0)
		var edges := _lid_edges(sg, face)
		var c: Vector3 = balls[sg]
		for j in LID_NY: # párpados de verdad: cerca de la abertura la piel cae sobre el globo, con su grosor
			var y := LID_Y0 + j * LID_STEP
			for i in LID_NX:
				var k := j * LID_NX + i
				var x := LID_X0 + i * LID_STEP
				var z := _ball_z(c, x * sg, y)
				if grid[k] < 0.0 or z < 0.0:
					continue
				var u := (x - E_IN.x) / (E_OUT.x - E_IN.x)
				var uu := clampf(u, 0.0, 1.0)
				var top := _edge_y(edges[0], uu)
				var bot := _edge_y(edges[1], uu)
				var away := maxf(maxf(y - top, bot - y), 0.0) + maxf(maxf(-u, u - 1.0), 0.0) * (E_OUT.x - E_IN.x)
				var upper := y > (top + bot) * 0.5
				var near := exp(-pow(away / (0.0042 if upper else 0.0030), 2.0))
				var want := z + 0.0012 + away * (0.20 if upper else 0.10) # el borde ciñe el globo; el párpado engorda al alejarse
				grid[k] = maxf(lerpf(grid[k], want, near * (1.0 - smoothstep(0.85, 1.1, absf(u - 0.5) * 2.0))), z + 0.0010)
		out["grid%d" % int(sg)] = grid
		out["ball%d" % int(sg)] = c
		for i in v.size():
			var p := v[i]
			if same[i] != i or p.x * sg < 0.0 or p.z < 0.065:
				continue
			var d := Vector2((absf(p.x) - 0.0365) / 0.026, (p.y - 1.7755) / 0.0160).length()
			if d >= 1.0:
				continue
			var z := _sample(grid, absf(p.x), p.y)
			var dx := _sample(grid, absf(p.x) + LID_STEP, p.y) - _sample(grid, absf(p.x) - LID_STEP, p.y)
			var dy := _sample(grid, absf(p.x), p.y + LID_STEP) - _sample(grid, absf(p.x), p.y - LID_STEP)
			if z < 0.0 or absf(dx) > 0.01 or absf(dy) > 0.01:
				continue
			var w := 1.0 - smoothstep(0.65, 1.0, d)
			var ci := clampi(roundi((absf(p.x) - LID_X0) / LID_STEP), 0, LID_NX - 1)
			var cj := clampi(roundi((p.y - LID_Y0) / LID_STEP), 0, LID_NY - 1)
			var under := smoothstep(0.0012, 0.0030, raw[cj * LID_NX + ci] - p.z) if raw[cj * LID_NX + ci] > 0.0 else 0.0
			v[i].z = lerpf(p.z, z - 0.0009 * under, w)
			out[i] = [Vector3(-dx * sg, -dy, 2.0 * LID_STEP).normalized(), w]
	for i in v.size():
		v[i] = v[same[i]]
	return out


static func _sample(grid: PackedFloat32Array, x: float, y: float, x0 := LID_X0, y0 := LID_Y0, nx := LID_NX, ny := LID_NY) -> float:
	var fx := clampf((x - x0) / LID_STEP, 0.0, nx - 1.001)
	var fy := clampf((y - y0) / LID_STEP, 0.0, ny - 1.001)
	var i := int(fx)
	var j := int(fy)
	var a := lerpf(grid[j * nx + i], grid[j * nx + i + 1], fx - i)
	var b := lerpf(grid[(j + 1) * nx + i], grid[(j + 1) * nx + i + 1], fx - i)
	return lerpf(a, b, fy - j)


## Profundidad de la capa de delante, vista de frente, en rejilla (x multiplicada por `sg`); -1 en los huecos.
static func _depth(v: PackedVector3Array, ix: PackedInt32Array, x0: float, y0: float, nx: int, ny: int, sg: float) -> PackedFloat32Array:
	var raw := PackedFloat32Array()
	raw.resize(nx * ny)
	raw.fill(-1.0)
	for t in range(0, ix.size(), 3):
		var a := v[ix[t]]
		if a.z < 0.065 or a.y < y0 - 0.012 or a.y > y0 + ny * LID_STEP + 0.012 or absf(a.x) > 0.09:
			continue
		var b := v[ix[t + 1]]
		var c := v[ix[t + 2]]
		var den := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
		if absf(den) < 1e-12:
			continue
		var xa := minf(a.x * sg, minf(b.x * sg, c.x * sg))
		var xb := maxf(a.x * sg, maxf(b.x * sg, c.x * sg))
		for j in range(maxi(0, ceili((minf(a.y, minf(b.y, c.y)) - y0) / LID_STEP)), mini(ny - 1, floori((maxf(a.y, maxf(b.y, c.y)) - y0) / LID_STEP)) + 1):
			var py := y0 + j * LID_STEP
			for i in range(maxi(0, ceili((xa - x0) / LID_STEP)), mini(nx - 1, floori((xb - x0) / LID_STEP)) + 1):
				var px: float = (x0 + i * LID_STEP) * sg
				var l0 := ((b.y - c.y) * (px - c.x) + (c.x - b.x) * (py - c.y)) / den
				var l1 := ((c.y - a.y) * (px - c.x) + (a.x - c.x) * (py - c.y)) / den
				var l2 := 1.0 - l0 - l1
				if l0 >= -0.001 and l1 >= -0.001 and l2 >= -0.001:
					raw[j * nx + i] = maxf(raw[j * nx + i], l0 * a.z + l1 * b.z + l2 * c.z)
	return raw


## Desenfoque gaussiano por filas y columnas, saltando los huecos.
static func _blur(grid: PackedFloat32Array, nx: int, spread: float) -> PackedFloat32Array:
	for axis in [1, nx]:
		var next := PackedFloat32Array()
		next.resize(grid.size())
		for k in grid.size():
			var sum := 0.0
			var total := 0.0
			for o in range(-5, 6):
				var m: int = k + o * axis
				if m < 0 or m >= grid.size() or (axis == 1 and m / nx != k / nx) or grid[m] < 0.0:
					continue
				var g := exp(-o * o / spread)
				sum += grid[m] * g
				total += g
			next[k] = sum / total if total > 0.0 else -1.0
		grid = next
	return grid


## Separa los labios (los triángulos que cruzan la raja se parten y cada lado se queda con sus puntos) y devuelve las
## posiciones con la boca abierta.
static func _split_mouth(ar: Array) -> Array:
	var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	var out := PackedInt32Array()
	var cuts := {} # arista -> [punto de arriba, punto de abajo]
	var edges: Array = [] # tramos del borde cortado: [a, b, es el de abajo]
	var lower := {}
	for t in range(0, ix.size(), 3):
		var c := [ix[t], ix[t + 1], ix[t + 2]]
		var p: Array = [ar[Mesh.ARRAY_VERTEX][c[0]], ar[Mesh.ARRAY_VERTEX][c[1]], ar[Mesh.ARRAY_VERTEX][c[2]]]
		var mid: Vector3 = (p[0] + p[1] + p[2]) / 3.0
		var f := [p[0].y - _lip_mid(absf(p[0].x)), p[1].y - _lip_mid(absf(p[1].x)), p[2].y - _lip_mid(absf(p[2].x))]
		var near: bool = mid.z > 0.080 and absf(mid.y - 1.6948) < 0.012 and minf(absf(p[0].x), minf(absf(p[1].x), absf(p[2].x))) < LIP_END
		if not near or (f[0] >= 0.0 and f[1] >= 0.0 and f[2] >= 0.0) or (f[0] < 0.0 and f[1] < 0.0 and f[2] < 0.0):
			out.append_array(c)
			continue
		var up: Array = []
		var down: Array = []
		for k in 3:
			var j := (k + 1) % 3
			(up if f[k] >= 0.0 else down).append(c[k])
			if (f[k] >= 0.0) != (f[j] >= 0.0):
				var key := Vector2i(mini(c[k], c[j]), maxi(c[k], c[j]))
				if not cuts.has(key):
					var a: float = f[k] if key.x == c[k] else f[j]
					var b: float = f[j] if key.x == c[k] else f[k]
					var at := a / (a - b)
					cuts[key] = [_mix(ar, key.x, key.y, at), _mix(ar, key.x, key.y, at)]
					lower[cuts[key][1]] = true
				up.append(cuts[key][0])
				down.append(cuts[key][1])
		var ends: Array = []
		for k in 3:
			var j := (k + 1) % 3
			if (f[k] >= 0.0) != (f[j] >= 0.0):
				ends.append(cuts[Vector2i(mini(c[k], c[j]), maxi(c[k], c[j]))])
		if ends.size() == 2:
			edges.append([ends[0][0], ends[1][0], false])
			edges.append([ends[0][1], ends[1][1], true])
		for poly in [up, down]:
			for k in range(1, poly.size() - 1):
				out.append_array([poly[0], poly[k], poly[k + 1]])
	ar[Mesh.ARRAY_INDEX] = out
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var open := v.duplicate()
	for i in v.size():
		var p := v[i]
		if p.y < 1.62 or p.y > 1.72 or p.z < 0.040:
			continue
		var ax := absf(p.x)
		var d := p.y - _lip_mid(ax)
		if lower.has(i) or d < -0.00002:
			var wx := lerpf(sqrt(maxf(0.0, 1.0 - pow(ax / LIP_END, 2.0))) * (1.0 - 0.25 * smoothstep(0.018, LIP_END, ax)), 1.0 - smoothstep(0.030, 0.064, ax), smoothstep(0.002, 0.022, -d))
			var w := wx * smoothstep(1.628, 1.655, p.y) * smoothstep(0.040, 0.085, p.z)
			open[i] = HINGE + (p - HINGE).rotated(Vector3.RIGHT, JAW * w)
		elif p.z > 0.095 and d < 0.012:
			open[i].y += 0.0015 * (1.0 - smoothstep(0.006, 0.024, ax)) * (1.0 - smoothstep(0.002, 0.012, d))
	for i in v.size(): # las comisuras: iguales arriba y abajo (no se separan), algo más bajas y hacia dentro
		var p := v[i]
		if p.z < 0.060 or absf(p.x) > 0.06 or p.y < 1.66 or p.y > 1.725:
			continue
		var c := exp(-pow((absf(p.x) - LIP_END) / 0.010, 2.0) - pow((p.y - 1.6942) / 0.012, 2.0))
		open[i] += Vector3(-p.x * 0.11 * c, -0.0024 * c, -0.0006 * c)
	# fuera las telillas: nada puede unir el labio de arriba con el de abajo (la malla traía capas por dentro)
	var kept := PackedInt32Array()
	for t in range(0, out.size(), 3):
		var mid := (v[out[t]] + v[out[t + 1]] + v[out[t + 2]]) / 3.0
		var high := 0.0
		var low := 0.0
		for k in 3:
			var p := v[out[t + k]]
			var moved_by := p.y - open[out[t + k]].y
			if lower.has(out[t + k]) or p.y < _lip_mid(absf(p.x)) - 0.00002:
				low = maxf(low, moved_by)
			else:
				high = 1.0
		if mid.z > 0.050 and absf(mid.x) < LIP_END - 0.002 and absf(mid.y - 1.6948) < 0.020 and high > 0.0 and low > 0.0012:
			continue
		kept.append_array([out[t], out[t + 1], out[t + 2]])
	ar[Mesh.ARRAY_INDEX] = kept
	return [open, lower, edges]


## Los músculos de la cara: abrir (boca), estirar (ancha: e, i), fruncir (redonda: o, u), apretar (m, b, p), morder el
## labio (labio: f, v), sonreír, subir las cejas, fruncir el ceño y cerrar los párpados.
const SHAPES := ["boca", "ancha", "redonda", "prieta", "labio", "sonrisa", "cejas", "ceno", "aletas", "parpadeo"]


static func _bump(p: Vector3, c: Vector3, r: Vector3) -> float:
	var d := (Vector3(absf(p.x), p.y, p.z) - c) / r
	return exp(-d.length_squared())


static func _expressions(v: PackedVector3Array, open: PackedVector3Array, lower: Dictionary) -> Dictionary:
	var out := {"boca": open}
	for key in SHAPES:
		if key != "boca":
			out[key] = v.duplicate()
	for i in v.size():
		var p := v[i]
		if p.z < 0.05 or p.y < 1.62 or p.y > 1.84:
			continue
		var ax := absf(p.x)
		var sg := 1.0 if p.x >= 0.0 else -1.0
		var d := p.y - _lip_mid(ax)
		var low := lower.has(i) or d < -0.00002
		var front := smoothstep(0.075, 0.095, p.z)
		# labios: cerca de la raja y entre las comisuras; comisura: alrededor de cada una
		var lip := exp(-pow(d / 0.0085, 2.0)) * (1.0 - smoothstep(0.022, 0.040, ax)) * front
		var corner := _bump(p, Vector3(0.029, 1.6930, 0.108), Vector3(0.014, 0.011, 0.030))
		var cheek := _bump(p, Vector3(0.043, 1.722, 0.095), Vector3(0.020, 0.018, 0.035))
		var side := -1.0 if low else 1.0
		out.ancha[i] += Vector3(sg * 0.0040 * corner, side * -0.0006 * lip * (1.0 - smoothstep(0.022, 0.030, ax)), -0.0022 * corner - 0.0006 * lip)
		var mid_ := maxf(0.0, 1.0 - pow(ax / 0.020, 2.0))
		out.redonda[i] += Vector3(-sg * 0.0024 * corner - p.x * 0.20 * lip, side * 0.0030 * mid_ * lip, 0.0050 * lip + 0.0012 * corner)
		out.prieta[i] += Vector3(0.0, -side * 0.0007 * lip * (1.0 - smoothstep(0.022, 0.030, ax)), -0.0010 * lip)
		if low:
			out.labio[i] += Vector3(0.0, 0.0024 * lip, -0.0030 * lip)
		out.sonrisa[i] += Vector3(sg * (0.0028 * corner), 0.0036 * corner + 0.0018 * cheek, -0.0018 * corner + 0.0012 * cheek)
		var brow := _brow_move(p)
		out.cejas[i] += brow[0]
		out.ceno[i] += brow[1]
		var wing := _bump(p, Vector3(0.0135, 1.7270, 0.122), Vector3(0.008, 0.008, 0.022))
		out.aletas[i] += Vector3(sg * 0.0016 * wing, 0.0008 * wing, 0.0)
	return out


## Los músculos de la ceja: [al levantarlas, al fruncir]. Un solo campo, ancho y suave, para la piel y sus pelos.
## Fruncir baja sobre todo la cabeza de la ceja y la junta un poco; la cola apenas se mueve (si acaso, sube).
static func _brow_move(p: Vector3) -> Array:
	var ax := absf(p.x)
	var sg := 1.0 if p.x >= 0.0 else -1.0
	var tall := smoothstep(1.7770, 1.7890, p.y) * (1.0 - smoothstep(1.7990, 1.8240, p.y)) * smoothstep(0.065, 0.088, p.z)
	var wide := tall * (1.0 - smoothstep(0.056, 0.074, ax))
	var up := wide * lerpf(lerpf(0.65, 1.0, smoothstep(0.004, 0.028, ax)), 0.4, smoothstep(0.034, 0.062, ax))
	var down := wide * (lerpf(0.55, 1.0, smoothstep(0.002, 0.013, ax)) - 1.15 * smoothstep(0.016, 0.052, ax))
	var pull := wide * exp(-pow((ax - 0.017) / 0.012, 2.0))
	return [Vector3(0.0, 0.0032 * up, 0.0004 * up), Vector3(-sg * 0.0016 * pull, -0.0034 * down, 0.0008 * pull)]


## Altura de cada borde de la abertura (arriba y abajo) en 33 puntos, ya con la cara retocada.
static func _lid_edges(sg: float, face_edits: bool) -> Array:
	var out: Array = []
	for up in [true, false]:
		var row := PackedFloat32Array()
		for i in 33:
			var q := _lid(i / 32.0, up)
			var p := Vector3(q.x * sg, q.y, 0.09)
			if face_edits:
				p = _move(p)
			row.append(p.y)
		out.append(row)
	return out


static func _edge_y(row: PackedFloat32Array, u: float) -> float:
	var f := clampf(u, 0.0, 1.0) * 32.0
	var i := mini(int(f), 31)
	return lerpf(row[i], row[i + 1], f - i)


## Rellena los huecos de una rejilla desde sus bordes.
static func _fill(grid: PackedFloat32Array, nx: int) -> PackedFloat32Array:
	var g := grid.duplicate()
	for pass_ in 40:
		var next := g.duplicate()
		var left := false
		for k in g.size():
			if g[k] >= 0.0:
				continue
			var sum := 0.0
			var n := 0
			for m in [k - 1, k + 1, k - nx, k + nx]:
				if m >= 0 and m < g.size() and g[m] >= 0.0:
					sum += g[m]
					n += 1
			if n > 0:
				next[k] = sum / n
			else:
				left = true
		g = next
		if not left:
			break
	return g


## Pone un gesto: pesos por nombre (SHAPES) en la malla y la mandíbula (dientes de abajo y lengua).
static func set_face(model: Node, w: Dictionary) -> void:
	for name_ in ["elf_body_armored", "elf_body_helm"]:
		var mi := model.find_child(name_, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for key in w:
			var i := mi.find_blend_shape_by_name(key)
			if i >= 0:
				mi.set_blend_shape_value(i, float(w[key]))
		var skin := mi.mesh.surface_get_material(0) as ShaderMaterial # las arrugas no mueven malla: las pinta la piel
		if skin != null:
			skin.set_shader_parameter("frown", float(w.get("ceno", 0.0)))
			skin.set_shader_parameter("raised", float(w.get("cejas", 0.0)))
			skin.set_shader_parameter("parted", clampf(float(w.get("boca", 0.0)) * 4.0, 0.0, 1.0))
	var skel := model.find_child("Skeleton3D", true, false)
	if skel != null:
		for n in skel.find_children("*", "MeshInstance3D", true, false):
			if n.has_meta("cejas_malla"):
				(n as MeshInstance3D).set_blend_shape_value(0, float(w.get("cejas", 0.0)))
				(n as MeshInstance3D).set_blend_shape_value(1, float(w.get("ceno", 0.0)))
			if n.has_meta("pestanas"):
				(n as MeshInstance3D).set_blend_shape_value(0, float(w.get("parpadeo", 0.0)))
	if skel != null and skel.has_meta("mandibula"):
		var open := float(w.get("boca", 0.0))
		var round_ := float(w.get("redonda", 0.0))
		var teeth := open + float(w.get("ancha", 0.0)) * 0.25 + round_ * 0.3 > 0.04 # cerrada del todo no se ven
		for n in skel.get_meta("dientes"):
			(n as MeshInstance3D).visible = teeth
			var lower_ := String(n.name) == "DientesBajos" # al fruncir (o, u) se recogen tras los labios
			(n as MeshInstance3D).position = Vector3(0.0, (-0.0024 if lower_ else 0.0034) * round_, -0.0040 * round_)
			(n as MeshInstance3D).scale = Vector3(1.0 - 0.22 * round_, 1.0, 1.0)
		var jaw: Node3D = skel.get_meta("mandibula")
		jaw.transform = (jaw.get_meta("rest") as Transform3D) * Transform3D(Basis(), HINGE) * Transform3D(Basis(Vector3.RIGHT, JAW * open), Vector3.ZERO) * Transform3D(Basis(), -HINGE)


static func _lip_mid(ax: float) -> float: # la raja de la boca, calcada de la del modelo (la misma que en la piel)
	var at := [1.6946, 1.6950, 1.6956, 1.6952, 1.6945, 1.6940]
	var s := clampf(ax / 0.006, 0.0, 4.999)
	return lerpf(at[int(s)], at[int(s) + 1], s - int(s))


## Párpados limpios: la piel de alrededor del ojo del GLB viene en capas enredadas que al cerrar se rompen. Se quita y en
## su lugar va un aro de piel ordenado que ciñe el globo, con los colores de su propia pintura. t = 0 es el borde de la
## abertura y t = 1 la costura con la cara.
const PATCH_C := Vector2(0.0370, 1.7755)
const PATCH_R := Vector2(0.0225, 0.0134)
const AROUND := 48 # puntos por párpado
const RINGS := 22


static func _eyelid_patches(ar: Array, lids: Dictionary, face_edits: bool, paint: String) -> Array:
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	var uv: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV]
	var face_nm: PackedVector3Array = ar[Mesh.ARRAY_NORMAL] # las normales con que se dibuja la cara
	var img := (load(paint) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var bins := {} # triángulos de delante por casilla de 2 mm, para saber el color de cada punto
	for t in range(0, ix.size(), 3):
		var a := v[ix[t]]
		if a.z < 0.065 or absf(a.y - PATCH_C.y) > 0.03 or absf(absf(a.x) - PATCH_C.x) > 0.04:
			continue
		var b := v[ix[t + 1]]
		var c := v[ix[t + 2]]
		for i in range(floori(minf(a.x, minf(b.x, c.x)) / 0.002), floori(maxf(a.x, maxf(b.x, c.x)) / 0.002) + 1):
			for j in range(floori(minf(a.y, minf(b.y, c.y)) / 0.002), floori(maxf(a.y, maxf(b.y, c.y)) / 0.002) + 1):
				var key := Vector2i(i, j)
				if not bins.has(key):
					bins[key] = PackedInt32Array()
				bins[key].append(t)
	var out: Array = []
	for sg in [1.0, -1.0]:
		var c: Vector3 = lids["ball%d" % int(sg)]
		var smooth := _fill(lids["grid%d" % int(sg)], LID_NX)
		var outer := _fill(_depth(v, ix, LID_X0, LID_Y0, LID_NX, LID_NY, sg), LID_NX)
		var edges := _lid_edges(sg, face_edits)
		var p := {"sg": sg, "open": PackedVector3Array(), "shut": PackedVector3Array(), "col": PackedColorArray(),
			"src": PackedInt32Array(), "uv": PackedVector2Array(), "fz": PackedFloat32Array(), "fn": PackedVector3Array(), "n_open": PackedVector3Array(), "n_shut": PackedVector3Array(), "ix": PackedInt32Array()}
		var around := AROUND * 2
		for ring in RINGS + 1:
			var t := pow(ring / float(RINGS), 1.35)
			for k in around:
				var upper := k <= AROUND
				var u := k / float(AROUND) if upper else (around - k) / float(AROUND)
				var top := _edge_y(edges[0], u)
				var bot := _edge_y(edges[1], u)
				var shut_y := bot + (top - bot) * 0.14 # el de abajo sube un poco a su encuentro
				var a := PI * (1.0 - u)
				var inner := Vector2(lerpf(E_IN.x, E_OUT.x, u), top if upper else bot)
				var rim := PATCH_C + Vector2(cos(a), sin(a) * (1.0 if upper else -1.0)) * PATCH_R
				var at := inner.lerp(rim, t)
				var away := at.distance_to(inner)
				var move := (shut_y - inner.y) * (1.0 - smoothstep(0.0, 0.82 if upper else 0.55, t))
				var to := Vector2(at.x, at.y + move)
				# abierto: ceñido al globo en el borde, después la piel de la cara
				var base := lerpf(_sample(smooth, at.x, at.y), _sample(outer, at.x, at.y), smoothstep(0.55, 1.0, t))
				var z := base + lerpf(0.00030, 0.00006, smoothstep(0.6, 1.0, t)) # en la costura, a ras de la cara: sin escalón
				var ball := _ball_z(c, at.x * sg, at.y)
				if ball > 0.0:
					var hug := ball + (0.0019 if upper else 0.0007) + away * (0.30 if upper else 0.10)
					z = maxf(lerpf(hug, z, smoothstep(0.0, 0.55 if upper else 0.45, t)), ball + 0.0008)
				# cerrado: la forma del globo, con el abultamiento de la córnea
				var zs := z
				var under := _ball_z(c, to.x * sg, to.y)
				if under > 0.0:
					var cornea := exp(-(pow((to.x * sg - c.x) / 0.0062, 2.0) + pow((to.y - c.y - 0.0010) / 0.0062, 2.0)))
					var dome := under + 0.0011 + 0.0009 * cornea
					zs = lerpf(dome, z, smoothstep(0.30, 0.92 if upper else 0.65, t))
					zs = maxf(zs, under + 0.0009)
				p.open.append(Vector3(at.x * sg, at.y, z))
				p.shut.append(Vector3(to.x * sg, to.y, zs))
				var s := _skin_at(bins, v, ix, uv, img, Vector2(at.x * sg, at.y + (0.00035 if upper else -0.00035) * float(ring == 0)), face_nm)
				p.col.append(s[0])
				p.src.append(s[1])
				p.uv.append(s[2])
				p.fz.append(s[3])
				p.fn.append(s[4])
		_even_tone(p.col, around)
		for k in around: # la línea de agua: rosada abajo, en sombra arriba
			var tone := Color8(112, 76, 68) if k <= AROUND else Color8(168, 124, 112)
			for ring in 6:
				var i: int = ring * around + k
				var tinted: Color = (p.col[i] as Color).lerp(tone, [0.95, 0.95, 0.85, 0.65, 0.4, 0.2][ring] * (1.0 if k > AROUND else 0.7))
				tinted.a = 1.0 - [1.0, 0.9, 0.6, 0.25, 0.0, 0.0][ring] # alfa bajo = mojado (lo lee la piel)
				p.col[i] = tinted
		for ring in range(3, RINGS): # el rabillo, del color de la piel de al lado (la pintura vieja dejaba una mancha morada)
			var ref: Color = (p.col[ring * around + AROUND - 10] as Color).lerp(p.col[ring * around + AROUND + 10], 0.5)
			for o in range(-9, 10):
				var i: int = ring * around + posmod(AROUND + o, around)
				var keep: float = (p.col[i] as Color).a
				var mixed: Color = (p.col[i] as Color).lerp(ref, (1.0 - smoothstep(5.0, 10.0, absf(o))) * smoothstep(3.0, 6.0, float(ring)))
				mixed.a = keep
				p.col[i] = mixed
		for pose in ["open", "shut"]:
			_drape(p[pose], around, c, 0.0 if pose == "open" else 0.0009, outer, sg)
			_soften_corner(p[pose], around)
			_meet_face(p[pose], around, p.fz)
		# normales de la propia rejilla; en la costura, las de la cara
		for pose in ["open", "shut"]:
			var pts: PackedVector3Array = p[pose]
			for ring in RINGS + 1:
				for k in around:
					var d_a := pts[ring * around + (k + 1) % around] - pts[ring * around + (k + around - 1) % around]
					var d_r := pts[mini(ring + 1, RINGS) * around + k] - pts[maxi(ring - 1, 0) * around + k]
					var n := d_a.cross(d_r).normalized()
					if n.z < 0.0:
						n = -n
					var q := pts[ring * around + k]
					var x := absf(q.x)
					var face_n := Vector3(-(_sample(outer, x + LID_STEP, q.y) - _sample(outer, x - LID_STEP, q.y)) * sg,
						-(_sample(outer, x, q.y + LID_STEP) - _sample(outer, x, q.y - LID_STEP)), 2.0 * LID_STEP).normalized()
					var real_n: Vector3 = p.fn[ring * around + k] if ring * around + k < p.fn.size() else face_n
					if real_n == Vector3.ZERO:
						real_n = face_n
					n = n.slerp(real_n, smoothstep(0.62, 1.0, pow(ring / float(RINGS), 1.35))) # en la costura, la normal de la propia cara
					# junto al rabillo, la luz de la cara: si no, la junta de arriba y abajo se ve como una raya hacia la sien
					var wide := 0.003 # la inclinación de la cara en grande, sin el hoyito que dejó el ojo viejo en el rabillo
					var calm_n := Vector3(-(_sample(outer, x + wide, q.y) - _sample(outer, x - wide, q.y)) * sg,
						-(_sample(outer, x, q.y + wide) - _sample(outer, x, q.y - wide)), 2.0 * wide).normalized()
					n = n.slerp(calm_n, (1.0 - smoothstep(5.0, 15.0, absf(k - AROUND))) * smoothstep(1.0, 4.0, float(ring)))
					if k > around / 2: # abajo, junto al lagrimal: sus pliegues menudos salían como motas negras
						var u := (around - k) / float(AROUND)
						var calm := (1.0 - smoothstep(0.22, 0.40, u)) * (1.0 - smoothstep(5.0, 11.0, float(ring)))
						n = n.slerp(Vector3(-0.15 * sg, 0.2, 1.0).normalized(), calm)
					p["n_" + pose].append(n)
		for ring in RINGS:
			for k in around:
				var a := ring * around + k
				var b := ring * around + (k + 1) % around
				for tri in [[a, b, b + around], [a, b + around, a + around]]:
					_tri(p, tri, Vector3(0, 0, 1))
		# el canto: dos vueltas hacia dentro hasta el globo
		for upper in [true, false]:
			var line: Array = range(0, AROUND + 1) if upper else range(AROUND, around + 1)
			var d := -1.0 if upper else 1.0 # hacia la abertura
			var wet := Color8(124, 84, 72) if upper else Color8(188, 128, 116)
			var first: int = p.open.size()
			for step in [[Vector3.ZERO, 0.0], [Vector3(0.0, d * (0.00012 if upper else 0.00048), -0.0003), 0.8], [Vector3(0.0, d * (0.00016 if upper else 0.00055), -0.0018), 1.0]]:
				for k in line:
					var j: int = k % around
					p.open.append(p.open[j] + step[0])
					p.shut.append(p.shut[j] + step[0])
					p.col.append((p.col[j] as Color).lerp(wet, step[1]))
					p.src.append(p.src[j])
					p.uv.append(p.uv[j])
					var n := Vector3(0.0, d, 0.7).normalized()
					p.n_open.append((p.n_open[j] as Vector3).slerp(n, step[1]))
					p.n_shut.append((p.n_shut[j] as Vector3).slerp(n, step[1]))
			var len_: int = line.size()
			for row in 2:
				for i in len_ - 1:
					var a := first + row * len_ + i
					for tri in [[a, a + 1, a + len_ + 1], [a, a + len_ + 1, a + len_]]:
						_tri(p, tri, Vector3(0.0, d, 0.7))
		out.append(p)
	# fuera la piel enredada de debajo del aro
	ar[Mesh.ARRAY_INDEX] = _clip(ar, ix, func(p: Vector3) -> float: return 1.0 if p.z <= 0.055 else _patch_d(p) - 0.995) # hasta el borde del aro: si no, cara y aro se pisaban en una franja ovalada
	return out


static func _patch_d(p: Vector3) -> float:
	return Vector2((absf(p.x) - PATCH_C.x) / PATCH_R.x, (p.y - PATCH_C.y) / PATCH_R.y).length()


## Tensa la piel entre el borde y la costura por encima del globo (como una tela sobre una bola): sin pliegues
## heredados de la cuenca vieja y, cerrado, con la forma del ojo debajo.
static func _drape(pts: PackedVector3Array, around: int, c: Vector3, bulge: float, outer: PackedFloat32Array, sg: float) -> void:
	var floor_ := PackedFloat32Array()
	for q in pts:
		var z := _ball_z(c, q.x, q.y)
		var cornea := exp(-(pow((q.x - c.x) / 0.0062, 2.0) + pow((q.y - c.y - 0.0010) / 0.0062, 2.0)))
		var low := z + 0.0009 + bulge * cornea if z > 0.0 else -1.0
		if floor_.size() / around >= RINGS - 5:
			low = maxf(low, _sample(outer, q.x * sg, q.y) + 0.00012)
		floor_.append(low)
	var out_ring := RINGS * around
	var rim := PackedFloat32Array() # la costura, sin dientes
	for k in around:
		var sum := 0.0
		for o in range(-3, 4):
			sum += pts[out_ring + posmod(k + o, around)].z
		rim.append(sum / 7.0)
	for k in around:
		pts[out_ring + k].z = lerpf(pts[out_ring + k].z, rim[k], 0.3) # la costura sigue a la cara (casi sin promediar)
	for it in 160:
		for ring in range(1, RINGS):
			for k in around:
				var i := ring * around + k
				var z := (pts[i - around].z + pts[i + around].z) * 0.35 + (pts[ring * around + (k + 1) % around].z + pts[ring * around + (k + around - 1) % around].z) * 0.15
				pts[i].z = maxf(z, floor_[i])


## Rabillo sin raya: arriba y abajo el párpado se separa distinto del globo y, donde se juntan, quedaba un pliegue que
## salía del rabillo hacia la sien. Se suaviza la altura a lo largo del aro cerca del rabillo (fuera del borde).
static func _soften_corner(pts: PackedVector3Array, around: int) -> void:
	for it in 6:
		for ring in range(2, RINGS):
			var row := PackedFloat32Array()
			for k in around:
				row.append(pts[ring * around + k].z)
			for o in range(-14, 15):
				var k := AROUND + o
				var near := 1.0 - absf(o) / 15.0 # más cuanto más cerca del rabillo
				var sum := 0.0
				var wsum := 0.0
				for d in range(-3, 4):
					var w := exp(-d * d / 4.0)
					sum += row[posmod(k + d, around)] * w
					wsum += w
				var fade := smoothstep(1.0, 4.0, float(ring)) # el borde de la abertura se queda como está
				pts[ring * around + posmod(k, around)].z = lerpf(row[posmod(k, around)], sum / wsum, near * fade)


## La mitad de fuera del aro va a la superficie de la malla de la cara (no a la rejilla, que no coincide del todo): así
## en la costura altura y luz son las mismas a los dos lados y no se ve el óvalo.
static func _meet_face(pts: PackedVector3Array, around: int, fz: PackedFloat32Array) -> void:
	for ring in range(1, RINGS + 1):
		var w := smoothstep(0.40, 1.0, pow(ring / float(RINGS), 1.35))
		for k in around:
			var i := ring * around + k
			if fz[i] > 0.0:
				pts[i].z = lerpf(pts[i].z, fz[i] + 0.00004 * (1.0 - w * 0.5), w)


## Tono parejo: fuera las manchas oscuras de la pintura vieja del ojo. La costura conserva (suavizado) su color y la
## abertura el suyo; en medio, un paso suave de uno a otro.
static func _even_tone(col: PackedColorArray, around: int) -> void:
	var edge: Array = []
	for ring in [1, RINGS]:
		var row := col.slice(ring * around, (ring + 1) * around)
		var out := PackedColorArray()
		for k in around: # la mediana de sus vecinos no deja pasar las manchas sueltas
			var near: Array = []
			for o in range(-9, 10):
				near.append(row[posmod(k + o, around)])
			near.sort_custom(func(a: Color, b: Color): return a.get_luminance() < b.get_luminance())
			var sum := Color(0, 0, 0)
			for i in range(8, 15):
				sum += near[i]
			out.append(Color(sum.r / 7.0, sum.g / 7.0, sum.b / 7.0))
		edge.append(out)
	for ring in RINGS + 1:
		var t := smoothstep(0.0, 1.0, pow(ring / float(RINGS), 1.35))
		for k in around:
			var i := ring * around + k
			var even: Color = (edge[0][k] as Color).lerp(edge[1][k], t)
			col[i] = col[i].lerp(even, 1.0 - smoothstep(0.86, 1.0, ring / float(RINGS)))


## Triángulo mirando hacia `out` (en Godot, la cara de delante va en el sentido de las agujas).
static func _tri(p: Dictionary, tri: Array, out: Vector3) -> void:
	var pts: PackedVector3Array = p.open
	var n: Vector3 = (pts[tri[1]] - pts[tri[0]]).cross(pts[tri[2]] - pts[tri[0]])
	if n.dot(out) > 0.0:
		p.ix.append_array([tri[0], tri[2], tri[1]])
	else:
		p.ix.append_array([tri[0], tri[1], tri[2]])


## [color pintado, vértice más cercano] de la capa de delante en `at`.
static func _skin_at(bins: Dictionary, v: PackedVector3Array, ix: PackedInt32Array, uv: PackedVector2Array, img: Image, at: Vector2, nm: PackedVector3Array) -> Array:
	var best := -1.0
	var tx := Vector2.ZERO
	var src := 0
	var nn := Vector3.ZERO
	for reach in 3:
		for dx in range(-reach, reach + 1):
			for dy in range(-reach, reach + 1):
				for t in bins.get(Vector2i(floori(at.x / 0.002) + dx, floori(at.y / 0.002) + dy), PackedInt32Array()):
					var a := v[ix[t]]
					var b := v[ix[t + 1]]
					var c := v[ix[t + 2]]
					var den := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
					if absf(den) < 1e-12:
						continue
					var l0 := ((b.y - c.y) * (at.x - c.x) + (c.x - b.x) * (at.y - c.y)) / den
					var l1 := ((c.y - a.y) * (at.x - c.x) + (a.x - c.x) * (at.y - c.y)) / den
					var l2 := 1.0 - l0 - l1
					if l0 < -0.01 or l1 < -0.01 or l2 < -0.01:
						continue
					var z := l0 * a.z + l1 * b.z + l2 * c.z
					if z > best:
						best = z
						tx = uv[ix[t]] * l0 + uv[ix[t + 1]] * l1 + uv[ix[t + 2]] * l2
						src = ix[t]
						nn = (nm[ix[t]] * l0 + nm[ix[t + 1]] * l1 + nm[ix[t + 2]] * l2).normalized()
		if best > 0.0:
			break
		if reach > 0:
			at.y += 0.0006 if at.y > PATCH_C.y else -0.0006
	var px := Vector2i(clampi(int(tx.x * img.get_width()), 0, img.get_width() - 1), clampi(int(tx.y * img.get_height()), 0, img.get_height() - 1))
	return [img.get_pixelv(px), src, tx, best, nn] # tx: la misma pintura; best y nn: altura y normal de la cara ahí


## Añade los párpados a la malla con los mismos gestos que la cara y devuelve sus bordes para las pestañas:
## por ojo, [arriba, abajo] como [u, punto abierto, punto cerrado].
static func _add_eyelids(am: ArrayMesh, patches: Array, lids: Dictionary, face_edits: bool, flags: int, skin: ShaderMaterial) -> Dictionary:
	var out := {}
	var mat := skin.duplicate() as ShaderMaterial
	mat.set_shader_parameter("use_color", true)
	for p in patches:
		var open: PackedVector3Array = p.open
		var shapes := _expressions(open, open.duplicate(), {})
		shapes["parpadeo"] = p.shut
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = open
		arr[Mesh.ARRAY_NORMAL] = p.n_open
		arr[Mesh.ARRAY_COLOR] = p.col
		arr[Mesh.ARRAY_INDEX] = p.ix
		arr[Mesh.ARRAY_TEX_UV] = p.uv
		var rest := PackedFloat32Array()
		for q in open:
			rest.append_array([q.x, q.y, q.z])
		arr[Mesh.ARRAY_CUSTOM0] = rest
		_copy_weights(arr, am, p.src)
		var targets: Array = []
		for key in SHAPES:
			var target := []
			target.resize(Mesh.ARRAY_MAX)
			target[Mesh.ARRAY_VERTEX] = shapes[key]
			target[Mesh.ARRAY_NORMAL] = p.n_shut if key == "parpadeo" else p.n_open
			targets.append(target)
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, targets, {}, flags)
		am.surface_set_material(am.get_surface_count() - 1, mat)
		var sides: Array = []
		for upper in [true, false]:
			var side: Array = []
			for i in range(0, AROUND + 1, 2):
				var j: int = i if upper else (AROUND * 2 - i) % (AROUND * 2)
				side.append([i / float(AROUND), open[j], p.shut[j]])
			sides.append(side)
		out[p.sg] = sides
	return out


## Los huesos y pesos de cada vértice nuevo: los del vértice de la cara del que sale.
static func _copy_weights(arr: Array, am: ArrayMesh, src: PackedInt32Array) -> void:
	var ar := am.surface_get_arrays(0)
	if ar[Mesh.ARRAY_BONES] == null:
		return
	var per: int = ar[Mesh.ARRAY_BONES].size() / ar[Mesh.ARRAY_VERTEX].size()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in src:
		for k in per:
			bones.append(ar[Mesh.ARRAY_BONES][i * per + k])
			weights.append(ar[Mesh.ARRAY_WEIGHTS][i * per + k])
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights


## El grosor de los labios: una tira que dobla hacia dentro desde cada borde cortado y sigue los mismos gestos.
static func _lip_inside(am: ArrayMesh, ar: Array, edges: Array, shapes: Dictionary, flags: int, paint: String) -> void:
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var strips: Array = []
	for lower_ in [false, true]:
		var d := -1.0 if lower_ else 1.0 # el labio de arriba dobla hacia arriba
		strips.append([_lip_edge(v, edges, lower_), d, [[Vector3(0.0, 0.0, -0.0001 if lower_ else -0.0012), 0.0], [Vector3(0.0, -d * 0.00030, -0.0011), 0.35], [Vector3(0.0, d * 0.00025, -0.0026), 0.65], [Vector3(0.0, d * 0.0022, -0.0046), 1.0]]])
	_skin_strips(am, ar, strips, shapes, flags, paint, Color(0.78, 0.62, 0.62), Color8(92, 38, 42), Color8(52, 17, 21))


## Tiras que doblan hacia dentro desde un borde de la malla: [vértices del borde, hacia dónde, [[desplazamiento, fondo]]].
static func _skin_strips(am: ArrayMesh, ar: Array, strips: Array, shapes: Dictionary, flags: int, paint: String, tint: Color, wet: Color, deep: Color) -> void:
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV]
	var per: int = ar[Mesh.ARRAY_BONES].size() / v.size() if ar[Mesh.ARRAY_BONES] != null else 0
	var src := PackedInt32Array() # vértice de la cara del que sale cada uno
	var off := PackedVector3Array()
	var nm := PackedVector3Array()
	var depth := PackedVector2Array()
	for strip in strips:
		var line: Array = strip[0]
		var d: float = strip[1]
		var ring: Array = strip[2]
		for i in line.size() - 1:
			for k in ring.size() - 1:
				for c in [[line[i], k], [line[i + 1], k], [line[i + 1], k + 1], [line[i], k], [line[i + 1], k + 1], [line[i], k + 1]]:
					var r: Array = ring[c[1]]
					src.append(c[0])
					off.append(r[0])
					nm.append(Vector3(0.0, -d, 0.75).normalized())
					depth.append(Vector2(r[1], 0.0))
	if src.is_empty():
		return
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tans := PackedFloat32Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in src.size():
		var j := src[i]
		verts.append(v[j] + off[i])
		uvs.append(uv[j])
		tans.append_array([1.0, 0.0, 0.0, 1.0])
		for k in per:
			bones.append(ar[Mesh.ARRAY_BONES][j * per + k])
			weights.append(ar[Mesh.ARRAY_WEIGHTS][j * per + k])
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = nm
	out[Mesh.ARRAY_TANGENT] = tans
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_TEX_UV2] = depth
	if per > 0:
		out[Mesh.ARRAY_BONES] = bones
		out[Mesh.ARRAY_WEIGHTS] = weights
	var targets: Array = []
	for key in SHAPES:
		var moved := PackedVector3Array()
		for i in src.size():
			moved.append((shapes[key] as PackedVector3Array)[src[i]] + off[i])
		var target := []
		target.resize(Mesh.ARRAY_MAX)
		target[Mesh.ARRAY_VERTEX] = moved
		target[Mesh.ARRAY_NORMAL] = nm
		target[Mesh.ARRAY_TANGENT] = tans
		targets.append(target)
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, targets, {}, flags)
	var mat := ShaderMaterial.new()
	mat.shader = MOUTH_SHADER
	mat.set_shader_parameter("albedo_tex", load(paint))
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("wet_col", wet)
	mat.set_shader_parameter("deep_col", deep)
	am.surface_set_material(am.get_surface_count() - 1, mat)


## El borde de un labio de comisura a comisura: de cada franja, el vértice cortado de más adelante (la malla trae capas
## por dentro, que no cuentan).
static func _lip_edge(v: PackedVector3Array, edges: Array, lower_: bool) -> Array:
	var best := {}
	for e in edges:
		if e[2] != lower_:
			continue
		for i in [e[0], e[1]]:
			var bin := roundi(v[i].x / 0.0016)
			if absf(v[i].x) < LIP_END - 0.0085 and (not best.has(bin) or v[i].z > v[best[bin]].z):
				best[bin] = i
	var bins := best.keys()
	bins.sort()
	return bins.map(func(b): return best[b])


## Una pieza de dentro de la boca con el color en los vértices.
static func _part(parent: Node3D, mesh: Mesh, rough: float, label := "", paint := "") -> void:
	var mat := StandardMaterial3D.new()
	if paint != "":
		mat.albedo_texture = load(paint)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = rough
	mat.metallic_specular = 0.45 if label != "Hueco" else 0.0
	if label == "Hueco": # sin luz: sus paredes no deben verse como una chapa
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	if label != "":
		mi.name = label
	for key in ["no_toon", "no_outline"]:
		mi.set_meta(key, true)
	parent.add_child(mi)


## Une una rejilla de puntos (filas de `n`) en triángulos, con color por punto.
static func _grid(st: SurfaceTool, pts: Array, cols: Array, n: int, loop := false) -> void:
	var rows := pts.size() / n
	for j in rows - 1:
		for i in (n if loop else n - 1):
			var i2 := (i + 1) % n
			for k in [j * n + i, j * n + i2, (j + 1) * n + i2, j * n + i, (j + 1) * n + i2, (j + 1) * n + i]:
				st.set_color(cols[k])
				st.add_vertex(pts[k])


static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.index()
	st.generate_normals()
	return st.commit()


## El fondo de la boca: un hueco cóncavo, rojizo en la entrada y negro en la garganta, siempre detrás de la piel.
static func _cavity() -> ArrayMesh:
	var pts: Array = []
	var cols: Array = []
	for j in 13:
		for i in 25:
			var x := -0.050 + 0.100 * i / 24.0
			var y := 1.672 + 0.033 * j / 12.0
			var bowl := maxf(0.0, 1.0 - pow(x / 0.034, 2.0)) * maxf(0.0, 1.0 - pow((y - 1.6885) / 0.0180, 2.0))
			pts.append(Vector3(x, y, 0.0985 - 18.0 * x * x - 0.016 * sqrt(bowl)))
			cols.append(Color8(44, 17, 19).lerp(Color8(18, 7, 9), smoothstep(0.15, 0.85, bowl)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_grid(st, pts, cols, 25)
	return _finish(st)


## Una dentadura (MakeHuman, CC0): `from` es su filo delantero en el archivo (altura, fondo) y `to` dónde va en la cara.
## Se oscurece hacia las comisuras y bajo el labio.
static func _teeth(path: String, from: Vector2, to: Vector2, dir: float) -> ArrayMesh:
	var ar := (load(path) as Mesh).surface_get_arrays(0)
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var cols := PackedColorArray()
	cols.resize(v.size())
	for i in v.size():
		var depth := (v[i].z - from.y) * TEETH
		var level := (from.y - v[i].z) * 0.23 # el plano de mordida del archivo sube hacia las muelas: se allana
		v[i] = Vector3(v[i].x * TEETH, to.x + (v[i].y - from.x - level) * TEETH, to.y + depth)
		var along := clampf(1.0 - (v[i].y - to.x) / 0.0095, 0.0, 1.0) # 1 en el filo, 0 hacia la encía de arriba
		cols[i] = Color(1.14, 1.07, 1.04).darkened(maxf(_shade(v[i].x, along, dir), 0.55 * smoothstep(0.004, 0.022, -depth)))
	ar[Mesh.ARRAY_VERTEX] = v
	ar[Mesh.ARRAY_COLOR] = cols
	ar[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
	return am


## Cuánta sombra de la boca cae sobre un diente: hacia las comisuras, hacia la encía de arriba y en toda la fila de abajo.
static func _shade(x: float, along: float, dir: float) -> float:
	var side := 0.72 * smoothstep(0.007, 0.022, absf(x))
	var under := 0.35 * (1.0 - smoothstep(0.25, 0.85, along)) if dir < 0.0 else 0.28
	return 1.0 - (1.0 - side) * (1.0 - under)


## Lengua: plana y ancha, de punta redonda y con el surco del medio.
static func _tongue() -> ArrayMesh:
	var pts: Array = []
	var cols: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for j in 17:
		var t := j / 16.0 # de la garganta a la punta
		var half := 0.0150 * sqrt(maxf(0.0, 1.0 - pow(t, 4.0))) * (0.75 + 0.25 * sin(PI * minf(1.0, t * 1.2)))
		var z := lerpf(0.0830, 0.1068, t)
		for i in 21:
			var u := -1.0 + i / 10.0
			var y := 1.6905 + 0.0040 * sqrt(maxf(0.0, 1.0 - u * u)) * (1.0 - 0.55 * t * t) - 0.0008 * exp(-pow(u / 0.12, 2.0)) * (1.0 - t * t) - 0.0016 * (1.0 - t) * (1.0 - t)
			pts.append(Vector3(u * half, y + rng.randf_range(-0.00008, 0.00008), z - 3.0 * pow(u * half, 2.0)))
			cols.append(Color8(136, 62, 68).lerp(Color8(72, 26, 30), smoothstep(0.55, 1.0, 1.0 - t)).darkened(0.18 * absf(u) + rng.randf_range(0.0, 0.07)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_grid(st, pts, cols, 21)
	return _finish(st)


## Lo de dentro de la boca: el hueco y los dientes de arriba van con la cabeza; los de abajo y la lengua, con la mandíbula.
static func _mouth_inside(skel: Skeleton3D, at: Node3D, rest: Transform3D) -> void:
	var head := Node3D.new()
	head.transform = rest
	at.add_child(head)
	_part(head, _cavity(), 1.0, "Hueco")
	_part(head, _teeth(TEETH_DIR + "upper.obj", Vector2(6.209, 1.319), Vector2(1.6906, 0.1096), -1.0), 0.3, "Dientes", TEETH_DIR + "teeth.jpg")
	var jaw := Node3D.new()
	jaw.set_meta("rest", rest)
	jaw.transform = rest
	at.add_child(jaw)
	_part(jaw, _teeth(TEETH_DIR + "lower.obj", Vector2(6.228, 1.298), Vector2(1.6916, 0.1090), 1.0), 0.36, "DientesBajos", TEETH_DIR + "teeth.jpg")
	_part(jaw, _tongue(), 0.32)
	skel.set_meta("mandibula", jaw)
	skel.set_meta("dientes", [head.get_node("Dientes"), jaw.get_node("DientesBajos")])


static func _skin_material(paint: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SKIN_SHADER
	mat.set_shader_parameter("albedo_tex", load(paint))
	return mat


## Cara y nariz sin facetas: las normales salen de la forma, promediadas con las vecinas (las originales y su mapa
## traían los bultos de la malla generada).
static func _soften(nm: PackedVector3Array, tg, v: PackedVector3Array, ix: PackedInt32Array, same: PackedInt32Array) -> void:
	var smooth := _normals(v, ix, same)
	for i in smooth.size():
		smooth[i] = smooth[i].normalized()
	for pass_ in 3:
		var sum := smooth.duplicate()
		for t in range(0, ix.size(), 3):
			for k in 3:
				var a := same[ix[t + k]]
				for o in [1, 2]:
					var b := same[ix[t + (k + o) % 3]]
					if smooth[a].dot(smooth[b]) > 0.35: # los pliegues de verdad (aletas, orejas) se respetan
						sum[a] += smooth[b] * 0.5
		for i in sum.size():
			smooth[i] = sum[i].normalized()
	for i in v.size():
		var p := v[i]
		var w := smoothstep(1.625, 1.650, p.y) * (1.0 - smoothstep(1.835, 1.860, p.y)) * smoothstep(0.045, 0.075, p.z)
		w *= smoothstep(0.85, 1.35, Vector2(p.x / 0.036, (p.y - 1.692) / 0.015).length())
		var n := smooth[same[i]]
		if w <= 0.0 or n.is_zero_approx() or n.dot(nm[i]) < 0.2:
			continue
		nm[i] = nm[i].slerp(n, w * 0.85).normalized()
		if tg != null:
			var t := Vector3(tg[i * 4], tg[i * 4 + 1], tg[i * 4 + 2])
			t = (t - nm[i] * t.dot(nm[i])).normalized()
			tg[i * 4] = t.x
			tg[i * 4 + 1] = t.y
			tg[i * 4 + 2] = t.z


## `face` = false deja la forma y los rasgos originales y solo abre los ojos.
static func reshape(model: Node, face := true) -> void:
	for name_ in ["elf_body_armored", "elf_body_helm"]:
		var mi := model.find_child(name_, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null or mi.mesh.get_surface_count() != 1:
			continue
		var ar := mi.mesh.surface_get_arrays(0)
		var shape := _shape(ar, face)
		var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
		var same: PackedInt32Array = shape[0]
		var moved: PackedVector3Array = shape[1]
		var was := _normals(v, ix, same)
		var now := _normals(moved, ix, same)
		var nm: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
		var tg = ar[Mesh.ARRAY_TANGENT]
		for i in v.size():
			var a := was[same[i]].normalized()
			var b := now[same[i]].normalized()
			if a.is_zero_approx() or b.is_zero_approx() or a.dot(b) > 0.99999:
				continue
			var q := Quaternion(a, b)
			nm[i] = q * nm[i]
			if tg != null:
				var t := q * Vector3(tg[i * 4], tg[i * 4 + 1], tg[i * 4 + 2])
				tg[i * 4] = t.x
				tg[i * 4 + 1] = t.y
				tg[i * 4 + 2] = t.z
		var lids: Dictionary = shape[2] # alrededor de los ojos, las normales de la superficie lisa
		for i in v.size():
			if lids.has(same[i]):
				var l: Array = lids[same[i]]
				nm[i] = nm[i].slerp(l[0], l[1]).normalized()
				if tg != null:
					var t := Vector3(tg[i * 4], tg[i * 4 + 1], tg[i * 4 + 2])
					t = (t - nm[i] * t.dot(nm[i])).normalized()
					tg[i * 4] = t.x
					tg[i * 4 + 1] = t.y
					tg[i * 4 + 2] = t.z
		ar[Mesh.ARRAY_TANGENT] = tg
		ar[Mesh.ARRAY_VERTEX] = moved
		ar[Mesh.ARRAY_NORMAL] = nm
		ar[Mesh.ARRAY_TANGENT] = tg
		_soften(nm, tg, moved, ix, same)
		ar[Mesh.ARRAY_NORMAL] = nm
		ar[Mesh.ARRAY_TANGENT] = tg
		var patches := _eyelid_patches(ar, lids, face, PAINT if face else PAINT_EYES) # quita la piel enredada del ojo
		var mouth := _split_mouth(ar) # corta por la raja de los labios
		var verts: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var rest := PackedFloat32Array()
		for p in verts:
			rest.append_array([p.x, p.y, p.z])
		ar[Mesh.ARRAY_CUSTOM0] = rest
		var flags := Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		if ar[Mesh.ARRAY_BONES] != null and ar[Mesh.ARRAY_BONES].size() == verts.size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		var am := ArrayMesh.new()
		var shapes := _expressions(verts, mouth[0], mouth[1])
		var targets: Array = []
		for key in SHAPES:
			var target := []
			target.resize(Mesh.ARRAY_MAX)
			target[Mesh.ARRAY_VERTEX] = shapes[key]
			target[Mesh.ARRAY_NORMAL] = _turned(ar, verts, shapes[key]) if key == "parpadeo" else ar[Mesh.ARRAY_NORMAL]
			target[Mesh.ARRAY_TANGENT] = ar[Mesh.ARRAY_TANGENT]
			targets.append(target)
			am.add_blend_shape(key)
		am.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar, targets, {}, flags)
		var skin := _skin_material(PAINT if face else PAINT_EYES)
		skin.set_shader_parameter("lid_top", _lid_edges(1.0, face)[0])
		skin.set_shader_parameter("lid_x", Vector2(E_IN.x, E_OUT.x))
		var crease := PackedFloat32Array(LID_CREASE)
		for i in crease.size(): # el pliegue sube con el párpado
			crease[i] += OPEN_UP * sin(PI * i / (crease.size() - 1.0))
		skin.set_shader_parameter("lid_crease", crease)
		skin.set_shader_parameter("bag_tone", load("res://assets/elf_hero/ojera_tono.png"))
		skin.set_shader_parameter("mouth_tone", load("res://assets/elf_hero/boca_tono.png"))
		am.surface_set_material(0, skin)
		var rim := _add_eyelids(am, patches, lids, face, flags, skin)
		if name_ == "elf_body_armored":
			model.set_meta("lids", rim)
		_lip_inside(am, ar, mouth[2], shapes, flags & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS, PAINT if face else PAINT_EYES)
		mi.mesh = am


## Las normales de una forma: las de reposo giradas lo que gira la superficie.
static func _turned(ar: Array, from: PackedVector3Array, to: PackedVector3Array) -> PackedVector3Array:
	var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	var same := PackedInt32Array()
	same.resize(from.size())
	var first := {}
	for i in from.size():
		var key := Vector3i((from[i] * 20000.0).round())
		if not first.has(key):
			first[key] = i
		same[i] = first[key]
	var was := _normals(from, ix, same)
	var now := _normals(to, ix, same)
	var out: PackedVector3Array = (ar[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
	for i in from.size():
		var a := was[same[i]].normalized()
		var b := now[same[i]].normalized()
		if a.is_zero_approx() or b.is_zero_approx() or a.dot(b) > 0.9999 or a.dot(b) < 0.0:
			continue
		out[i] = Quaternion(a, b) * out[i]
	return out


static func _lid(u: float, up: bool) -> Vector2:
	var wider := sin(PI * clampf(u, 0.0, 1.0)) # más abierto en medio; los rabillos no se mueven
	return Vector2(lerpf(E_IN.x, E_OUT.x, u), _curve(LID_UP, u) + OPEN_UP * wider if up else _curve(LID_DOWN, u) - OPEN_DOWN * wider)


## Curva suave por los puntos calcados.
static func _curve(ys: Array[float], u: float) -> float:
	var f := clampf(u, 0.0, 1.0) * (ys.size() - 1)
	var i := mini(int(f), ys.size() - 2)
	return cubic_interpolate(ys[i], ys[i + 1], ys[maxi(i - 1, 0)], ys[mini(i + 2, ys.size() - 1)], f - i)


## < 0 dentro de la abertura de un ojo.
static func _outside(p: Vector3) -> float:
	if p.z < 0.07:
		return 1.0
	var u := (absf(p.x) - E_IN.x) / (E_OUT.x - E_IN.x)
	var k := clampf(u, 0.0, 1.0)
	var top := _lid(k, true).y
	var bot := _lid(k, false).y
	return maxf(maxf(p.y - top, bot - p.y), maxf(-u, u - 1.0) * (E_OUT.x - E_IN.x))


static func _in_zone(p: Vector3) -> bool:
	if p.z > 0.085 and absf(p.x) < 0.038 and absf(p.y - 1.6935) < 0.010:
		return true
	return p.z > 0.065 and absf(absf(p.x) - 0.0365) < 0.021 and absf(p.y - 1.7738) < 0.012


## Vértice nuevo entre `a` y `b` (en `t`): mezcla todos los atributos; huesos y pesos, del más cercano.
static func _mix(ar: Array, a: int, b: int, t: float) -> int:
	var n: int = ar[Mesh.ARRAY_VERTEX].size()
	ar[Mesh.ARRAY_VERTEX].append((ar[Mesh.ARRAY_VERTEX][a] as Vector3).lerp(ar[Mesh.ARRAY_VERTEX][b], t))
	ar[Mesh.ARRAY_NORMAL].append((ar[Mesh.ARRAY_NORMAL][a] as Vector3).lerp(ar[Mesh.ARRAY_NORMAL][b], t).normalized())
	ar[Mesh.ARRAY_TEX_UV].append((ar[Mesh.ARRAY_TEX_UV][a] as Vector2).lerp(ar[Mesh.ARRAY_TEX_UV][b], t))
	var near := a if t < 0.5 else b
	for key in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		if ar[key] == null:
			continue
		var per: int = ar[key].size() / n
		for i in per:
			ar[key].append(ar[key][near * per + i])
	return n


## Abre los ojos en la malla: afina los triángulos de alrededor (sin dejar grietas) y recorta lo que cae dentro.
static func _open_eyes(ar: Array) -> void:
	for key in [Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
		ar[key] = null
	var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	for pass_ in 3:
		var cache := {}
		var next := PackedInt32Array()
		for t in range(0, ix.size(), 3):
			var c := [ix[t], ix[t + 1], ix[t + 2]]
			var m := [-1, -1, -1] # punto medio del lado k (de c[k] a c[k+1])
			for k in 3:
				var a: int = c[k]
				var b: int = c[(k + 1) % 3]
				var pa: Vector3 = ar[Mesh.ARRAY_VERTEX][a]
				var pb: Vector3 = ar[Mesh.ARRAY_VERTEX][b]
				if pa.distance_to(pb) > 0.0016 and _in_zone((pa + pb) * 0.5):
					var key := Vector2i(mini(a, b), maxi(a, b))
					if not cache.has(key):
						cache[key] = _mix(ar, key.x, key.y, 0.5)
					m[k] = cache[key]
			var n := int(m[0] >= 0) + int(m[1] >= 0) + int(m[2] >= 0)
			if n == 0:
				next.append_array(c)
			elif n == 3:
				next.append_array([c[0], m[0], m[2], m[0], c[1], m[1], m[2], m[1], c[2], m[0], m[1], m[2]])
			else:
				var r := 0 # girar hasta que el lado 0 esté partido y (con uno solo) los otros no, o (con dos) el 2 no
				while not (m[r] >= 0 and (n == 1 or m[(r + 1) % 3] >= 0)):
					r += 1
				var a2: int = c[r]
				var b2: int = c[(r + 1) % 3]
				var c2: int = c[(r + 2) % 3]
				var ab: int = m[r]
				if n == 1:
					next.append_array([a2, ab, c2, ab, b2, c2])
				else:
					var bc: int = m[(r + 1) % 3]
					next.append_array([ab, b2, bc, a2, ab, bc, a2, bc, c2])
		ix = next
	ar[Mesh.ARRAY_INDEX] = _clip(ar, ix, _outside)


## Recorta de los triángulos lo que cae donde `side` es negativo.
static func _clip(ar: Array, ix: PackedInt32Array, side: Callable) -> PackedInt32Array:
	var kept := PackedInt32Array()
	var cuts := {}
	for t in range(0, ix.size(), 3):
		var c := [ix[t], ix[t + 1], ix[t + 2]]
		var f := [side.call(ar[Mesh.ARRAY_VERTEX][c[0]]), side.call(ar[Mesh.ARRAY_VERTEX][c[1]]), side.call(ar[Mesh.ARRAY_VERTEX][c[2]])]
		if f[0] >= 0.0 and f[1] >= 0.0 and f[2] >= 0.0:
			kept.append_array(c)
			continue
		var poly: Array = []
		for k in 3:
			var j := (k + 1) % 3
			if f[k] >= 0.0:
				poly.append(c[k])
			if (f[k] >= 0.0) != (f[j] >= 0.0):
				var key := Vector2i(mini(c[k], c[j]), maxi(c[k], c[j]))
				if not cuts.has(key):
					var pa: Vector3 = ar[Mesh.ARRAY_VERTEX][key.x]
					var pb: Vector3 = ar[Mesh.ARRAY_VERTEX][key.y]
					var lo := 0.0
					var hi := 1.0
					var start: bool = side.call(pa) >= 0.0
					for it in 12:
						var mid := (lo + hi) * 0.5
						if (side.call(pa.lerp(pb, mid)) >= 0.0) == start:
							lo = mid
						else:
							hi = mid
					cuts[key] = _mix(ar, key.x, key.y, (lo + hi) * 0.5)
				poly.append(cuts[key])
		for k in range(1, poly.size() - 1):
			kept.append_array([poly[0], poly[k], poly[k + 1]])
	return kept


## z de la superficie de la cara en (x, y), mirando desde delante.
static func _front(v: PackedVector3Array, ix: PackedInt32Array, at: Vector2) -> float:
	var best := -1.0
	for t in range(0, ix.size(), 3):
		var a := v[ix[t]]
		if absf(a.y - at.y) > 0.03 or a.z < 0.06:
			continue
		var b := v[ix[t + 1]]
		var c := v[ix[t + 2]]
		var den := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
		if absf(den) < 1e-12:
			continue
		var l0 := ((b.y - c.y) * (at.x - c.x) + (c.x - b.x) * (at.y - c.y)) / den
		var l1 := ((c.y - a.y) * (at.x - c.x) + (a.x - c.x) * (at.y - c.y)) / den
		var l2 := 1.0 - l0 - l1
		if l0 >= -0.001 and l1 >= -0.001 and l2 >= -0.001:
			best = maxf(best, l0 * a.z + l1 * b.z + l2 * c.z)
	return best


## Ojos de verdad: globo húmedo detrás de cada abertura y el canto de los párpados. Devuelve sus materiales (gaze, blink).
## Llamar con la malla original antes o después de reshape(): mide sobre el GLB y mueve los puntos igual que la cara.
static func add_eyes(model: Node, skel: Skeleton3D, skin: Color, face_edits := true) -> Array:
	var head := skel.find_bone("Head")
	var src := (load("res://assets/elf_hero/elfo.glb") as PackedScene).instantiate()
	var face := src.find_child("elf_body_armored", true, false) as MeshInstance3D
	var ar := face.mesh.surface_get_arrays(0)
	var face_mat := face.mesh.surface_get_material(0)
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	src.free()
	var rest := skel.get_bone_global_rest(head).affine_inverse()
	var cut := ar.duplicate()
	var shape := _shape(cut, face_edits) # la misma forma que la cara: de sus bordes salen el canto y las pestañas
	var cv: PackedVector3Array = cut[Mesh.ARRAY_VERTEX]
	var cm: PackedVector3Array = shape[1]
	var ci: PackedInt32Array = cut[Mesh.ARRAY_INDEX]
	var lids: Dictionary = shape[2]
	var cuv: PackedVector2Array = cut[Mesh.ARRAY_TEX_UV]
	var paint := PAINT if face_edits else PAINT_EYES
	var out: Array = []
	for sg in [1.0, -1.0]:
		var at := BoneAttachment3D.new()
		at.bone_name = skel.get_bone_name(head)
		skel.add_child(at)
		var tops := PackedFloat32Array()
		var bots := PackedFloat32Array()
		var edges := _lid_edges(sg, face_edits)
		for i in 9:
			tops.append(_edge_y(edges[0], i / 8.0))
			bots.append(_edge_y(edges[1], i / 8.0))
		var grid: PackedFloat32Array = lids["grid%d" % int(sg)]
		var line: Array = model.get_meta("lids")[sg] # el borde de su párpado de verdad
		var full := _fill(grid, LID_NX)
		var fur := ShaderMaterial.new()
		fur.shader = LASH_SHADER
		fur.set_shader_parameter("root_col", Color(0.33, 0.24, 0.19))
		fur.set_shader_parameter("tip_col", Color(0.50, 0.40, 0.32))
		var brow := MeshInstance3D.new()
		brow.mesh = _brow(_blur(_depth(cm, ci, 0.0, BROW_Y0, LID_NX, LID_NY, sg), LID_NX, 5.0), sg, face_edits)
		brow.material_override = fur
		brow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		brow.set_meta("cejas_malla", true)
		for key in ["no_toon", "no_outline"]:
			brow.set_meta(key, true)
		at.add_child(brow)
		brow.transform = rest
		out.append(fur)
		var hair := ShaderMaterial.new()
		hair.shader = LASH_SHADER
		var lashes := MeshInstance3D.new()
		lashes.mesh = _lash_mesh(line, sg)
		lashes.set_meta("pestanas", true)
		hair.set_shader_parameter("root_col", Color8(78, 54, 40))
		hair.set_shader_parameter("tip_col", Color8(124, 94, 74))
		lashes.material_override = hair
		lashes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for key in ["no_toon", "no_outline"]:
			lashes.set_meta(key, true)
		at.add_child(lashes)
		lashes.transform = rest
		out.append(hair)
		if sg > 0.0:
			_mouth_inside(skel, at, rest)
		_caruncle(at, rest, line)
		var c: Vector3 = lids["ball%d" % int(sg)]
		var sp := SphereMesh.new()
		sp.radius = 1.0
		sp.height = 2.0
		sp.radial_segments = 48
		sp.rings = 32
		var sa := sp.get_mesh_arrays()
		var pv: PackedVector3Array = sa[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = sa[Mesh.ARRAY_NORMAL]
		for i in pv.size():
			pn[i] = (pn[i] / BALL).normalized()
			pv[i] = pv[i] * BALL + c
			var lim := _sample(full, absf(pv[i].x), pv[i].y) # nunca por delante de la piel (asomaba por el rabillo)
			if lim > 0.0:
				pv[i].z = minf(pv[i].z, lim - 0.0011)
			if pn[i].z > 0.0: # la córnea abomba delante del iris: de perfil el ojo asoma entre los párpados y no es una raya
				var d := Vector2(pv[i].x - c.x, pv[i].y - c.y - 0.0006)
				var dome := CORNEA * exp(-d.length_squared() / (CORNEA_R * CORNEA_R))
				pv[i].z += dome
				var slope := -2.0 * dome / (CORNEA_R * CORNEA_R) * d
				pn[i] = (pn[i] - Vector3(slope.x, slope.y, 0.0) * pn[i].z).normalized()
		sa[Mesh.ARRAY_VERTEX] = pv
		sa[Mesh.ARRAY_NORMAL] = pn
		sa[Mesh.ARRAY_TANGENT] = null
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sa)
		var mat := ShaderMaterial.new()
		mat.shader = EYE_SHADER
		mat.set_shader_parameter("center", c + Vector3(0.0, 0.0006, 0.0))
		mat.set_shader_parameter("x0", E_IN.x)
		mat.set_shader_parameter("x1", E_OUT.x)
		mat.set_shader_parameter("detail", load("res://assets/elf_hero/iris_detalle.png"))
		mat.set_shader_parameter("top_y", tops)
		mat.set_shader_parameter("bot_y", bots)
		var ball := MeshInstance3D.new()
		ball.mesh = am
		ball.material_override = mat
		for key in ["no_toon", "no_outline"]:
			ball.set_meta(key, true)
		at.add_child(ball)
		ball.transform = rest
		out.append(mat)
	return out


## El lagrimal: la carne rosada y húmeda del rincón de dentro y su pliegue pálido, entre los dos bordes del párpado.
static func _caruncle(at: Node3D, rest: Transform3D, line: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var pts: Array = []
	var cols: Array = []
	const N := 49
	for j in 37:
		var v := -0.45 + 1.71 * j / 36.0 # de abajo arriba; empieza y acaba bajo los cantos, sin rendijas
		for i in N:
			var u := 0.006 + 0.174 * i / (N - 1.0)
			var low := _along(line[1], clampf(u, 0.0, 1.0))
			var high := _along(line[0], clampf(u, 0.0, 1.0))
			var q := low.lerp(high, v)
			var h := clampf(v, 0.0, 1.0)
			var mound := exp(-(pow((u - 0.075) / 0.055, 2.0) + pow((v - 0.45) / 0.34, 2.0)))
			var edge := 0.152 - 0.082 * h + 0.016 * sin(PI * h) # al sesgo: triángulo, más ancho abajo
			# bombeado en medio y metido bajo los párpados por sus bordes: sin cantos sueltos
			var tuck := 1.0 - smoothstep(-0.02, 0.16, v)
			q.z += -0.0004 + 0.00028 * mound + 0.0002 * tuck - 0.0032 * smoothstep(edge - 0.030, 0.19, u)
			pts.append(q)
			var col := Color8(172, 110, 100).lerp(Color8(208, 144, 132), mound) # rosa claro, como en el retrato
			col = col.lerp(Color8(170, 120, 112), smoothstep(0.060, edge, u))
			col = col.lerp(Color8(160, 112, 106), smoothstep(edge - 0.030, edge, u))
			col = col.darkened(0.17 * smoothstep(0.62, 1.0, v)) # la sombra del párpado de arriba
			col = col.darkened(rng.randf_range(0.0, 0.07) * mound)
			# dos chispas de humedad, a ras (sin bolitas que sobresalgan)
			var glint := exp(-(pow((u - 0.064) / 0.0050, 2.0) + pow((v - 0.50) / 0.085, 2.0))) + 0.7 * exp(-(pow((u - 0.096) / 0.0042, 2.0) + pow((v - 0.36) / 0.075, 2.0)))
			col = col.lerp(Color8(244, 228, 226), clampf(glint, 0.0, 1.0))
			cols.append(col)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_grid(st, pts, cols, N)
	var holder := Node3D.new()
	holder.transform = rest
	at.add_child(holder)
	var am := _finish(st) # las caras de abajo miraban al suelo y salían moradas: normales casi de frente
	var arr := am.surface_get_arrays(0)
	var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in nm.size():
		nm[i] = nm[i].slerp(Vector3(0.0, 0.22, 1.0).normalized() * (1.0 if nm[i].z >= 0.0 else -1.0), 0.65) # sin cambiarles el lado
	arr[Mesh.ARRAY_NORMAL] = nm
	var soft := ArrayMesh.new()
	soft.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_part(holder, soft, 0.42, "Lagrimal") # el brillo va pintado: con la superficie pulida salía una raya


## UV de la capa de delante en (x, y).
static func _uv_at(v: PackedVector3Array, ix: PackedInt32Array, uv: PackedVector2Array, at: Vector2) -> Vector2:
	var best := -1.0
	var out := Vector2.ZERO
	var near := 1e9
	var fallback := Vector2.ZERO
	for t in range(0, ix.size(), 3):
		var a := v[ix[t]]
		if absf(a.y - at.y) > 0.012 or absf(a.x - at.x) > 0.012 or a.z < 0.06:
			continue
		var b := v[ix[t + 1]]
		var c := v[ix[t + 2]]
		var d := Vector2(a.x, a.y).distance_squared_to(at)
		if d < near:
			near = d
			fallback = uv[ix[t]]
		var den := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
		if absf(den) < 1e-12:
			continue
		var l0 := ((b.y - c.y) * (at.x - c.x) + (c.x - b.x) * (at.y - c.y)) / den
		var l1 := ((c.y - a.y) * (at.x - c.x) + (a.x - c.x) * (at.y - c.y)) / den
		var l2 := 1.0 - l0 - l1
		if l0 >= -0.001 and l1 >= -0.001 and l2 >= -0.001 and l0 * a.z + l1 * b.z + l2 * c.z > best:
			best = l0 * a.z + l1 * b.z + l2 * c.z
			out = uv[ix[t]] * l0 + uv[ix[t + 1]] * l1 + uv[ix[t + 2]] * l2
	return out if best > 0.0 else fallback


## Punto del borde en `u` (0 lagrimal, 1 rabillo).
static func _along(side: Array, u: float) -> Vector3:
	if u <= side[0][0]:
		return side[0][1]
	for i in range(1, side.size()):
		if side[i][0] >= u:
			var k := inverse_lerp(side[i - 1][0], side[i][0], u) if side[i][0] > side[i - 1][0] else 0.0
			return (side[i - 1][1] as Vector3).lerp(side[i][1], k)
	return side[side.size() - 1][1]


## Una hebra que afina, siguiendo los puntos `pts`.
static func _strand(st: SurfaceTool, pts: Array[Vector3], width: float, shut: Vector2, inner := -1.0) -> void:
	var n := pts.size() - 1
	for k in n:
		var f0 := k / float(n)
		var f1 := (k + 1) / float(n)
		var wide := (pts[k + 1] - pts[k]).cross(Vector3(0.0, 0.35, 1.0)).normalized()
		var a := wide * width * (1.0 - pow(f0, 1.5) * 0.92)
		var b := wide * width * (1.0 - pow(f1, 1.5) * 0.92)
		for c in [[pts[k] - a, f0], [pts[k] + a, f0], [pts[k + 1] + b, f1], [pts[k] - a, f0], [pts[k + 1] + b, f1], [pts[k + 1] - b, f1]]:
			st.set_uv(Vector2(inner if inner >= 0.0 else (c[0] as Vector3).y - pts[0].y, c[1])) # pelo de ceja: peso de dentro
			st.set_uv2(shut)
			st.set_normal(Vector3(0.0, 0.3, 1.0).normalized())
			st.add_vertex(c[0])


## Pestañas rizadas: salen hacia delante y se curvan hacia arriba (abajo, al revés y muy cortas), más largas hacia el
## rabillo, agrupadas en mechoncitos. Arriba, además, la raya oscura de la raíz.
static func _lash_mesh(line: Array, sg: float) -> ArrayMesh:
	var open_ := _lashes(_pick(line, 1), sg, false).surface_get_arrays(0)
	var shut := _lashes(_pick(line, 2), sg, true).surface_get_arrays(0)
	var target := []
	target.resize(Mesh.ARRAY_MAX)
	target[Mesh.ARRAY_VERTEX] = shut[Mesh.ARRAY_VERTEX]
	target[Mesh.ARRAY_NORMAL] = shut[Mesh.ARRAY_NORMAL]
	var am := ArrayMesh.new()
	am.add_blend_shape("parpadeo")
	am.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, open_, [target])
	return am


static func _pick(line: Array, which: int) -> Array:
	return line.map(func(side): return side.map(func(e): return [e[0], e[which]]))


static func _lashes(line: Array, sg: float, closed: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for row in 2:
		var up := row == 0
		var table: Array = LASH_UP if up else LASH_DOWN
		var count := 160 if up else 64 # abajo, pocas y finas, como en el retrato
		for i in count:
			var u := clampf((i + rng.randf_range(-0.7, 0.7)) / (count - 1), 0.0, 1.0)
			var k := 0
			while k < table.size() - 2 and u > table[k + 1].x:
				k += 1
			var span := clampf((u - table[k].x) / (table[k + 1].x - table[k].x), 0.0, 1.0)
			var reach: Vector2 = Vector2(table[k].y, table[k].z).lerp(Vector2(table[k + 1].y, table[k + 1].z), span)
			var long := rng.randf_range(0.45, 0.7) if rng.randf() < 0.3 else rng.randf_range(0.85, 1.15)
			reach = (reach * (0.00088 if up else 0.00072) * long * lerpf(0.35, 1.0, smoothstep(0.04, 0.26, u))).rotated(rng.randf_range(-0.13, 0.13))
			var out := reach.x
			var rise := reach.y if up else -reach.y
			var fwd := reach.length() * (0.75 if up else 0.55)
			if closed and up: # cerrado, las de arriba caen sobre las de abajo
				rise = -0.35 * rise - 0.0005
				fwd *= 1.2
			var root := _along(line[row], clampf(u, 0.01, 0.995)) + Vector3(0.0, 0.00012 if up else -0.00038, 0.0006 if up else 0.0004)
			var sway := rng.randf_range(-0.12, 0.12) * reach.length() # cada una, con su comba
			var pts: Array[Vector3] = [root]
			for j in range(1, 8):
				var s := j / 7.0
				var bend := pow(s, 1.5 if up else 1.2) # sale hacia delante y luego se riza
				pts.append(root + Vector3(sg * (out * s + sway * sin(PI * s)), rise * bend, fwd * (1.5 * s - 0.5 * s * s)))
			_strand(st, pts, (0.000062 if up else 0.000038) * rng.randf_range(0.8, 1.25), Vector2.ZERO, 0.0)
	for i in 40: # raíz: una raya oscura y continua, algo más gruesa hacia el rabillo
		var u0 := i / 40.0
		var u1 := (i + 1) / 40.0
		var p0 := _along(line[0], u0) + Vector3(0.0, -0.0001, 0.0005)
		var p1 := _along(line[0], u1) + Vector3(0.0, -0.0001, 0.0005)
		var h0 := Vector3(0.0, 0.00006 + 0.00014 * sin(PI * minf(u0, 0.92) * 0.75), 0.0)
		var h1 := Vector3(0.0, 0.00006 + 0.00014 * sin(PI * minf(u1, 0.92) * 0.75), 0.0)
		var d0 := Vector2.ZERO
		var d1 := Vector2.ZERO
		for c in [[p0, d0], [p0 + h0, d0], [p1 + h1, d1], [p0, d0], [p1 + h1, d1], [p1, d1]]:
			st.set_uv(Vector2.ZERO)
			st.set_uv2(c[1])
			st.set_normal(Vector3(0.0, 0.3, 1.0).normalized())
			st.add_vertex(c[0])
	return st.commit()


## Cejas pelo a pelo sobre las del modelo (su misma forma): de dentro (hacia arriba) a la cola (casi tumbados, hacia abajo).
const BROW := [Vector2(0.0100, 1.7895), Vector2(0.0225, 1.7929), Vector2(0.0360, 1.7962), Vector2(0.0500, 1.7995), Vector2(0.0615, 1.7984)]
const BROW_HALF := [0.0024, 0.0026, 0.0025, 0.0021, 0.0008] # algo más finas que las del modelo, como en el retrato


static func _brow(skin: PackedFloat32Array, sg: float, face_edits: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for i in 360:
		var u := (i + rng.randf()) / 360.0
		var k := mini(int(u * 4.0), 3)
		var f := u * 4.0 - k
		var mid: Vector2 = (BROW[k] as Vector2).lerp(BROW[k + 1], f)
		var half: float = lerpf(BROW_HALF[k], BROW_HALF[k + 1], f)
		var off := rng.randf_range(-1.0, 1.0)
		var p := mid + Vector2(rng.randf_range(-0.0008, 0.0008), off * half)
		var angle := deg_to_rad(lerpf(78.0, 22.0, smoothstep(0.0, 0.32, u)) - 40.0 * smoothstep(0.45, 1.0, u) - off * 16.0 + rng.randf_range(-7.0, 7.0))
		var length := rng.randf_range(0.0036, 0.0058) * (1.0 - 0.35 * smoothstep(0.75, 1.0, u))
		var pts: Array[Vector3] = []
		for j in 4:
			var a := angle - j * 0.12
			var q := p + Vector2(cos(a) * sg, sin(a)) * 0.0 # el primer punto es la raíz
			if j > 0:
				p += Vector2(cos(a), sin(a)) * length / 3.0
				q = p
			var at := Vector3(q.x * sg, q.y, 0.09)
			if face_edits:
				at = _move(at)
			at.z = _sample(skin, absf(at.x), at.y, 0.0, BROW_Y0) + 0.00025 + 0.00035 * sin(PI * j / 3.0)
			pts.append(at)
		_strand(st, pts, 0.00015 * rng.randf_range(0.75, 1.2), Vector2.ZERO, 1.0 - smoothstep(0.05, 0.55, u))
	# cada pelo va con el trozo de piel que tiene debajo
	var ar := st.commit_to_arrays()
	var rest_v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var am := ArrayMesh.new()
	var targets: Array = []
	for pose in 2:
		am.add_blend_shape(["cejas", "ceno"][pose])
		var moved := rest_v.duplicate()
		for i in moved.size():
			var shift: Vector3 = _brow_move(rest_v[i])[pose]
			moved[i] += shift + Vector3(0.0, 0.0, 0.0002 if shift.length() > 0.0002 else 0.0)
		var target := []
		target.resize(Mesh.ARRAY_MAX)
		target[Mesh.ARRAY_VERTEX] = moved
		target[Mesh.ARRAY_NORMAL] = ar[Mesh.ARRAY_NORMAL]
		targets.append(target)
	am.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar, targets)
	return am
