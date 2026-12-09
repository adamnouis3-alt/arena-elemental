## Cuernos de guerra: uno por raza, con mallas generadas aquí. Se ven en la mano y en la boca mientras el que lo
## lleva toca (o.af & 8; npc_ai.gd blow_horn, recruits.gd). El jinete espectral y las sombras no llevan.
## Marco del cuerno: boquilla en el origen, sale hacia +Z, arriba +Y y +X hacia el lado de la mano que lo sujeta.
extends RefCounted

const RACES := ["gob", "orco", "elfo", "delfo", "enano", "colina"]
const SEGS := 22
const SIDES := 10

## pts: curva de Bézier cúbica del eje · r0/r1: radio en la boquilla y en la campana · k: cómo se abre
## body/tip: color del cuerno y de la punta de la campana · metal: aros · bands: dónde van (0..1)
## grip: por dónde lo agarra la mano (0..1)
const LOOKS := {
	# hueso tosco, nudoso, con cuero
	"gob": {"pts": [Vector3(0, 0, 0), Vector3(0, -0.07, 0.10), Vector3(0.03, -0.08, 0.24), Vector3(0.05, 0.03, 0.33)],
		"r0": 0.016, "r1": 0.062, "k": 1.3, "lump": 0.16, "body": "#d8cba0", "tip": "#8a7448", "metal": "#5a3a22", "metallic": 0.0,
		"bands": [0.3, 0.46, 0.55], "grip": 0.5},
	# gran cuerno negro con zunchos de hierro y tachones
	"orco": {"pts": [Vector3(0, 0, 0), Vector3(0, -0.16, 0.18), Vector3(0.06, -0.20, 0.46), Vector3(0.12, 0.06, 0.64)],
		"r0": 0.028, "r1": 0.135, "k": 1.4, "lump": 0.03, "body": "#2a2422", "tip": "#0e0c0c", "metal": "#6a6864", "metallic": 0.85,
		"bands": [0.12, 0.45, 0.72, 0.97], "band_w": 1.5, "studs": [0.72, 0.97], "grip": 0.45},
	# marfil fino y largo, curva suave, plata
	"elfo": {"pts": [Vector3(0, 0, 0), Vector3(0, -0.10, 0.18), Vector3(0.02, -0.10, 0.50), Vector3(0.04, 0.09, 0.68)],
		"r0": 0.012, "r1": 0.058, "k": 2.4, "lump": 0.0, "body": "#f4ecd8", "tip": "#e6d8b4", "metal": "#d8e0ea", "metallic": 0.95,
		"bands": [0.04, 0.34, 0.40, 0.985], "band_w": 0.8, "grip": 0.37},
	# cuerno oscuro, quebrado, con púas y aros violeta
	"delfo": {"pts": [Vector3(0, 0, 0), Vector3(0, -0.15, 0.12), Vector3(0.05, -0.02, 0.36), Vector3(0.08, 0.05, 0.58)],
		"r0": 0.016, "r1": 0.085, "k": 1.5, "lump": 0.05, "body": "#251c33", "tip": "#09070f", "metal": "#6a3a8c", "metallic": 0.7,
		"bands": [0.2, 0.62, 0.975], "spikes": [0.28, 0.42, 0.56, 0.72, 0.86], "grip": 0.45},
	# cuerno de carnero macizo, enroscado, estriado, con bronce
	"enano": {"pts": [Vector3(0, 0, 0), Vector3(0.02, -0.34, 0.20), Vector3(0.14, -0.24, 0.50), Vector3(0.18, 0.01, 0.30)],
		"r0": 0.024, "r1": 0.115, "k": 1.2, "lump": 0.0, "ridge": 0.09, "body": "#b09468", "tip": "#5a4026", "metal": "#b87a34", "metallic": 0.85,
		"bands": [0.08, 0.5, 0.95], "band_w": 1.8, "grip": 0.42},
	# asta de vaca con latón (hombres de la colina)
	"colina": {"pts": [Vector3(0, 0, 0), Vector3(0, -0.10, 0.13), Vector3(0.03, -0.10, 0.34), Vector3(0.06, 0.04, 0.46)],
		"r0": 0.018, "r1": 0.078, "k": 1.4, "lump": 0.0, "body": "#e0d0a8", "tip": "#3a2c1c", "metal": "#c8a040", "metallic": 0.85,
		"bands": [0.1, 0.55, 0.975], "grip": 0.45},
}

static var _meshes := {} # raza -> [ArrayMesh cuerno, ArrayMesh metal]


static func has(race: String) -> bool:
	return LOOKS.has(race)


## Punto del eje del cuerno en `t` (0 = boquilla, 1 = campana).
static func point(race: String, t: float) -> Vector3:
	var p: Array = LOOKS[race].pts
	return (p[0] as Vector3).bezier_interpolate(p[1], p[2], p[3], t)


static func radius(race: String, t: float) -> float:
	var L: Dictionary = LOOKS[race]
	var r := lerpf(float(L.r0), float(L.r1), pow(t, float(L.k)))
	r *= 1.0 + float(L.lump) * sin(t * 37.0) * sin(t * 17.0 + 1.0)
	return r * (1.0 + float(L.get("ridge", 0.0)) * absf(sin(t * 45.0)))


static func grip(race: String) -> Vector3:
	var t := float(LOOKS[race].grip)
	return point(race, t) + Vector3(0, -radius(race, t), 0)


## El cuerno entero (dos mallas: cuerpo y herrajes). El que llama decide dónde va.
static func build(race: String) -> Node3D:
	var L: Dictionary = LOOKS[race]
	if not _meshes.has(race):
		_meshes[race] = [_body(race), _fittings(race)]
	var root := Node3D.new()
	root.name = "WarHorn"
	root.set_meta("race", race)
	var body := MeshInstance3D.new()
	body.name = "Cuerno"
	body.mesh = _meshes[race][0]
	var mb := StandardMaterial3D.new()
	mb.vertex_color_use_as_albedo = true
	mb.roughness = 0.55
	mb.cull_mode = BaseMaterial3D.CULL_DISABLED # la campana está abierta
	body.material_override = mb
	root.add_child(body)
	var fit := MeshInstance3D.new()
	fit.name = "Herrajes"
	fit.mesh = _meshes[race][1]
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(L.metal)
	mm.metallic = float(L.metallic)
	mm.roughness = 0.38 if float(L.metallic) > 0 else 0.9
	fit.material_override = mm
	root.add_child(fit)
	return root


## Ejes perpendiculares a la curva en `t`.
static func _frame(race: String, t: float) -> Array:
	var tan := (point(race, minf(1.0, t + 0.01)) - point(race, maxf(0.0, t - 0.01))).normalized()
	var a := tan.cross(Vector3.RIGHT).normalized()
	return [tan, a, tan.cross(a)]


## Tubo a lo largo de la curva entre t0 y t1, con radio radius·mul + add.
static func _tube(st: SurfaceTool, race: String, t0: float, t1: float, n: int, mul: float, add: float, col: Callable) -> void:
	var rings := []
	for i in n + 1:
		var t := lerpf(t0, t1, float(i) / n)
		var f := _frame(race, t)
		var c := point(race, t)
		var r := radius(race, t) * mul + add
		var ring := []
		for j in SIDES:
			var a := TAU * j / SIDES
			var d: Vector3 = (f[1] as Vector3) * cos(a) + (f[2] as Vector3) * sin(a)
			ring.append([c + d * r, d])
		rings.append([ring, col.call(t) if col.is_valid() else Color.WHITE])
	for i in n:
		for j in SIDES:
			var k := (j + 1) % SIDES
			for v in [[i, j], [i + 1, j], [i + 1, k], [i, j], [i + 1, k], [i, k]]:
				var ring: Array = rings[v[0]]
				st.set_color(ring[1])
				st.set_normal(ring[0][v[1]][1])
				st.add_vertex(ring[0][v[1]][0])


static func _body(race: String) -> ArrayMesh:
	var L: Dictionary = LOOKS[race]
	var c0 := Color(L.body)
	var c1 := Color(L.tip)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(st, race, 0.0, 1.0, SEGS, 1.0, 0.0, func(t): return c0.lerp(c1, smoothstep(0.55, 1.0, t)))
	_tube(st, race, 0.8, 1.0, 5, 0.82, 0.0, func(_t): return c1.darkened(0.6)) # interior de la campana
	return st.commit()


static func _fittings(race: String) -> ArrayMesh:
	var L: Dictionary = LOOKS[race]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.022 * float(L.get("band_w", 1.0))
	for t in L.bands:
		_tube(st, race, float(t) - w, minf(1.0, float(t) + w), 2, 1.0, 0.006 * float(L.get("band_w", 1.0)), Callable())
	_tube(st, race, 0.0, 0.05, 2, 1.25, 0.004, Callable()) # boquilla
	for t in L.get("studs", []):
		var f := _frame(race, float(t))
		for j in 6:
			var d: Vector3 = (f[1] as Vector3) * cos(TAU * j / 6) + (f[2] as Vector3) * sin(TAU * j / 6)
			_cone(st, point(race, float(t)) + d * radius(race, float(t)), d, 0.016, 0.03)
	for t in L.get("spikes", []):
		var f := _frame(race, float(t))
		var r := radius(race, float(t))
		for a in [-0.7, 0.0, 0.7]: # en el lomo y los costados, curvadas hacia la campana
			var d: Vector3 = (Basis(f[0] as Vector3, a) * Vector3.UP).slide(f[0]).normalized()
			_cone(st, point(race, float(t)) + d * r * 0.9, (d + (f[0] as Vector3) * 0.8).normalized(), r * 0.3, r * (1.5 if a == 0.0 else 1.0))
	return st.commit()


static func _cone(st: SurfaceTool, at: Vector3, dir: Vector3, r: float, h: float) -> void:
	var a := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.UP).normalized()
	var b := dir.cross(a)
	for j in 6:
		var p0 := at + (a * cos(TAU * j / 6) + b * sin(TAU * j / 6)) * r
		var p1 := at + (a * cos(TAU * (j + 1) / 6) + b * sin(TAU * (j + 1) / 6)) * r
		var n := ((p0 + p1) * 0.5 - at).normalized()
		for p in [p0, at + dir * h, p1]:
			st.set_normal(n)
			st.add_vertex(p)
